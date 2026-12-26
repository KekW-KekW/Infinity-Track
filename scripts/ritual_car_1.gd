extends "res://scripts/car_base.gd"
## Ritual Room (ritual_car_1): a red vault where a stone idol waits to be fed. A Mystery room that the route map only
## offers after the Wildgrass Car has been entered (route_map.gd).
##
## The creatures Space Nomad caught there walk in behind them. At the altar the idol asks for one of them:
##   - SACRIFICE: the creature climbs onto the platform, chains of red light bind it, and the player has to cut it
##     apart with the sacrificial cleaver, a click for every cut, the head last (ritual_rite.gd). The idol pays with a
##     Blood Pact (ritual_blessing.gd): +40% to every stat for the rest of the run and +1 to a specialty of the
##     player's choice. The creature's totem is gone for good.
##   - REFUSE: nothing is taken and nothing is given.
## Either answer opens the EXIT, the gate between the idol's shins. The offer can be read again until a creature has
## been given.
##
## The chamber is built by ritual_chamber_builder.gd (+ ritual_chamber_props.gd, ritual_idol_builder.gd), the blood by
## ritual_gore.gd, the sounds by ritual_audio.gd.

const Chamber := preload("res://scripts/ritual_chamber_builder.gd")
const Creature := preload("res://scripts/wildgrass_creature.gd")
const Rite := preload("res://scripts/ritual_rite.gd")
const Gore := preload("res://scripts/ritual_gore.gd")
const RitualAudio := preload("res://scripts/ritual_audio.gd")
const Blessing := preload("res://scripts/ritual_blessing.gd")
const BloodStain := preload("res://scripts/ritual_blood_stain.gd")
const CharacterRoster := preload("res://scripts/character_roster.gd")
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")

@export_group("Offering")
@export var creature_scale: float = 1.3
## The offer can be read from this far from the middle of the altar (the foot of the dais is 6 m out).
@export var offer_radius: float = 6.2
## How fast the creatures keep up with Space Nomad on the way in.
@export var creature_follow_speed: float = 5.5
## How far ahead of Space Nomad the creatures walk up the hall (m).
@export var creature_lead: float = 5.5
## Creatures that stand in when the room is opened with none owned (the TP ROOM cheat, or the scene on its own), so the
## rite can be tried. Empty = the altar stays cold and the EXIT is open.
@export var preview_creatures: PackedStringArray = PackedStringArray(["cindrake"])
@export_group("Blood Pact")
## Every stat rises by this share of its class base for each creature given (max HP, max Over Charge, Over Charge
## regen, damage).
@export var stat_bonus_percent: float = 40.0
## What one specialty level is worth: Over Charge taken off each attack with that weapon family, and extra damage.
@export var specialty_overcharge_cut: float = 1.0
@export var specialty_damage_percent: float = 15.0
@export_group("Room")
@export var volumetric_fog: bool = true
@export var ember_count: int = 220
@export var gate_open_seconds: float = 2.4
@export var heartbeat_db: float = -8.0
@export var panel_font_size: int = 24
## The prompt line ("PRESS E TO ANSWER THE IDOL", "LEFT CLICK: SEVER ..."): pale, so it reads against the red hall.
@export var prompt_color: Color = Color(1.0, 0.88, 0.74)
@export var prompt_outline_color: Color = Color(0.1, 0.0, 0.0)
@export var prompt_font_size: int = 30

@export_group("Graphics Pass")
## Master switch and quality tier (0 off, 1 low, 2 medium, 3 high) for the whole Graphics Pass on this car (graphics_kit.gd).
@export var graphics_pass_enabled: bool = true
@export_range(0, 3) var graphics_quality_tier: int = 2
@export_range(0.0, 1.0, 0.01) var color_grade_strength: float = 0.7
## Scales the hall's existing volumetric haze (it already breathes with the idol's heartbeat). 1 = as before.
@export_range(0.0, 3.0, 0.05) var volumetric_fog_scale: float = 1.0
@export_range(0.0, 2.0, 0.05) var foliage_density: float = 1.0
@export_range(0.0, 2.0, 0.05) var procedural_detail_density: float = 1.0
@export_range(0, 99999) var procedural_seed: int = 1337
@export_range(0.0, 2.0, 0.05) var ambient_particle_amount: float = 1.0
@export_range(0.0, 2.0, 0.05) var emissive_fake_light_strength: float = 0.5
@export_range(0.0, 1.0, 0.01) var enemy_rim_strength: float = 0.5
@export_range(0.0, 1.0, 0.01) var enemy_sss_strength: float = 0.3
@export_range(0.5, 3.0, 0.05) var enemy_emissive_scale: float = 1.3
@export_range(0.0, 1.0, 0.01) var enemy_particle_amount: float = 0.5
@export_range(0.0, 1.5, 0.05) var bloom_cap_on_telegraphs: float = 0.4

enum Phase { ARRIVE, OFFER, RITE, CHOICE, DONE }

## Where the creatures walk: ahead of Space Nomad up the nave, in two wings well out to either side (metres to the
## side, metres back from the front of the group). The middle of the hall, where the camera travels, stays clear.
const LEAD_SLOTS: Array[Vector3] = [Vector3(-4.4, 0, 0.0), Vector3(4.4, 0, 0.0), Vector3(-6.1, 0, 0.9), Vector3(6.1, 0, 0.9),
	Vector3(-5.2, 0, 2.6), Vector3(5.2, 0, 2.6), Vector3(-4.4, 0, 4.4), Vector3(4.4, 0, 4.4), Vector3(-6.1, 0, 5.0), Vector3(6.1, 0, 5.0)]
## They keep to the open floor of the nave, and the ring of standing stones is as far as they will go.
const NAVE_Z_NORTH := -4.4
const NAVE_Z_SOUTH := 16.2
## How near a creature may come to Space Nomad, and to the camera.
const KEEP_OFF_PLAYER := 1.3
const KEEP_OFF_LENS := 2.6
const CREATURE_TINT := Color(0.96, 0.72, 0.68)

var hall: Chamber
var gore: Gore
var audio: RitualAudio
var rite: Rite
## One entry per creature in the room: {node, kind, slot, hop}.
var pals: Array = []
var phase: int = Phase.ARRIVE
var sacrificed: bool = false
var refused: bool = false
var _panel: CanvasLayer
var _prev_mouse: int = Input.MOUSE_MODE_CAPTURED
var _heart: AudioStreamPlayer
var _near_altar: bool = false
var _prompt_now: String = ""
var _lead_z: float = 0.0 # front line of the creatures (they only ever go on toward the altar)
var _song_db: float = -4.0

func _init_theme() -> void:
	car_title = "RITUAL ROOM"
	car_display_name = "RITUAL ROOM"
	car_element = "None"
	accent = Color(2.3, 0.2, 0.14)
	sky_top = Color(0.02, 0.0, 0.0)
	sky_horizon = Color(0.08, 0.0, 0.01)
	fog_color = Color(0.16, 0.02, 0.025)
	fog_density = 0.006
	light_color = Color(1.0, 0.45, 0.35)
	light_energy = 0.0
	ambient_energy = 0.5
	hit_text_color = Color(1.0, 0.45, 0.3)
	player_start = Vector3(0.0, 0.05, 14.5)
	Blessing.stat_bonus_per_sacrifice = stat_bonus_percent / 100.0
	Blessing.specialty_stamina_cut_per_level = specialty_overcharge_cut
	Blessing.specialty_damage_per_level = specialty_damage_percent / 100.0
	# the creatures are in the room themselves here: no totem summons
	var totems := get_node_or_null("/root/Relics/WildgrassCreatureTotems")
	if totems != null and totems.get("summon_skip_scenes") != null:
		var skip: PackedStringArray = totems.get("summon_skip_scenes")
		var me := scene_file_path.get_file().get_basename()
		if me != "" and not skip.has(me):
			skip.append(me)
			totems.set("summon_skip_scenes", skip)

func _counter_text() -> String:
	return "EXIT LOCKED // ANSWER THE IDOL AT THE ALTAR"

func _start_prompt() -> String:
	return ""

# ---------------------------------------------------------------------------------------------------- world

func _build_world() -> void:
	var we: WorldEnvironment = null
	var key: DirectionalLight3D = null
	for c in get_children():
		if c is WorldEnvironment:
			we = c
		elif c is DirectionalLight3D:
			key = c
	hall = Chamber.new()
	hall.volumetric = volumetric_fog
	hall.ember_count = ember_count
	hall.build(world_root, we, key)
	mobs_total = 0

## The EXIT is the gate between the idol's shins: bars that slide apart, and the door of red light at the end of the
## passage behind them.
func _build_exit() -> void:
	var title := _add_label3d(self, "EXIT", hall.exit_label_pos, accent, 124, 0.0062)
	title.outline_modulate = Color(0.25, 0.0, 0.0)
	title.outline_size = 14
	exit_sub_label = _add_label3d(self, "LOCKED", hall.exit_label_pos + Vector3(0.0, -0.58, 0.0), accent, 44, 0.0042)
	exit_sub_label.outline_size = 8
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	exit_trigger.position = Vector3(0.0, 1.9, Chamber.Z_N - 1.1)
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(3.6, 3.8, 2.2)
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = StaticBody3D.new()
	exit_blocker.name = "ExitBlocker"
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(4.4, 5.0, 0.7)
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = Vector3(0.0, 2.5, Chamber.GATE_Z - 0.45)
	add_child(exit_blocker)

func _unlock_exit() -> void:
	if not exit_locked:
		return
	# the bars take a moment to clear the way: the base would let the player through at once
	var blocker := exit_blocker
	exit_blocker = null
	super._unlock_exit()
	_open_gate(gate_open_seconds)
	if blocker != null:
		var tw := create_tween()
		tw.tween_interval(gate_open_seconds * 0.6)
		tw.tween_callback(blocker.queue_free)
	_play("gate", -2.0)

func _open_gate(seconds: float) -> void:
	for leaf in hall.gate_leaves:
		var side := 1.0 if leaf.name.ends_with("E") else -1.0
		if seconds <= 0.0:
			leaf.position.x = side * 2.05
		else:
			var tw := create_tween()
			tw.tween_property(leaf, "position:x", side * 2.05, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _hidden_chest_pos() -> Vector3:
	return Vector3(-9.6, 0.0, 15.6)

func _spawn_hidden_chest() -> void:
	# somewhere along one of the side aisles, behind the statues and the braziers
	var side := -1.0 if randf() < 0.5 else 1.0
	HiddenChest.spawn(self, _hidden_chest_pos(), 2.4, Rect2(side * 8.9 - 1.3, -30.0, 2.6, 32.0))

func _post_build() -> void:
	if prompt_label != null:
		prompt_label.add_theme_color_override("font_color", prompt_color)
		prompt_label.add_theme_color_override("font_outline_color", prompt_outline_color)
		prompt_label.add_theme_font_size_override("font_size", prompt_font_size)
		prompt_label.add_theme_constant_override("outline_size", 10)
	gore = Gore.new()
	gore.name = "Gore"
	add_child(gore)
	gore.setup(hud)
	audio = RitualAudio.new()
	audio.build_room(1300)
	_heart = AudioStreamPlayer.new()
	_heart.name = "IdolHeart"
	_heart.bus = &"SFX" if AudioServer.get_bus_index("SFX") != -1 else &"Master"
	add_child(_heart)
	var kinds := _owned_kinds()
	_lead_z = clampf(player_start.z - creature_lead, NAVE_Z_NORTH, NAVE_Z_SOUTH)
	for i in kinds.size():
		var c := Creature.new()
		c.name = "Creature_%s" % kinds[i]
		add_child(c)
		c.call("setup", kinds[i])
		c.scale = Vector3.ONE * creature_scale
		var slot: Vector3 = LEAD_SLOTS[i % LEAD_SLOTS.size()]
		c.global_position = _slot_pos(slot)
		c.rotation.y = atan2(player_start.x - c.global_position.x, player_start.z - c.global_position.z) # looking back at its master
		c.call("set_ambient", CREATURE_TINT)
		pals.append({"node": c, "kind": kinds[i], "slot": slot, "hop": 0.0, "moving": false})
	rite = Rite.new()
	rite.name = "Rite"
	rite.creature_scale = creature_scale
	rite.creature_tint = CREATURE_TINT
	add_child(rite)
	rite.setup(self, hall, gore, audio)
	rite.finished.connect(_on_rite_finished)
	_set_prompt("THE IDOL WAITS AT THE ALTAR")
	_graphics_pass()
	if pals.is_empty():
		# nothing to ask for: the way on is open
		exit_locked = false
		if exit_blocker != null:
			exit_blocker.queue_free()
			exit_blocker = null
		_open_gate(0.0)
		phase = Phase.DONE

# ---------------------------------------------------------------------------------------------------- graphics pass

## Visual only. Blood-vault look: deeper crimson shadows with warm candle highs, PBR noise on the plain stone / iron surfaces
## (textured and emissive ones are left as built), drifting ash and blood-dust, scattered chips and bone grit on the floor, a
## faint glow in the gate passage, and shadow / rim on the creatures. Never touches collision, the rite, the gate or the prompts.
@export_group("Graphics Pass")
## Multiplies the hall environment exposure after the grade so the crimson floor stays readable.
@export var graphics_exposure_lift: float = 1.6

func _graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c) or not is_inside_tree() or hall == null:
		return
	GKit.apply_world(self, c, hall.env, null, {
		"brightness": 1.14, "contrast": 1.03, "saturation": 1.08, "shadow": Color(1.04, 0.93, 0.94), "high": Color(1.08, 0.98, 0.88),
		"glow_cap": 9.0, "fog_mul": 1.0})
	hall.env.tonemap_exposure *= graphics_exposure_lift
	for n in world_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.get_surface_override_material(i)
			if m == null:
				m = mi.material_override if mi.material_override != null else mi.mesh.surface_get_material(i)
			if m is StandardMaterial3D and ((m as StandardMaterial3D).emission_enabled or (m as StandardMaterial3D).albedo_texture != null):
				m.set_meta("sdk_done", true)
	GKit.dress_meshes(self, c, world_root, PackedStringArray(), 120)
	GKit.cap_shadowed_lights(c, self)
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPAsh", "amount": 130, "extents": Vector3(9.0, 4.0, 10.0), "size": 0.05, "lifetime": 9.0,
			"color": Color(0.8, 0.62, 0.58, 0.28), "velocity": Vector3(0.02, -0.03, 0.0), "turbulence": 0.45})
		GKit.ambient_particles(player, c, {"name": "GPBloodDust", "amount": 40, "extents": Vector3(9.0, 3.0, 10.0), "size": 0.08, "lifetime": 7.0,
			"color": Color(1.0, 0.16, 0.1, 0.5), "velocity": Vector3(0.0, 0.04, 0.0), "turbulence": 0.6})
	GKit.fake_glow(world_root, c, Vector3(0.0, 2.2, Chamber.GATE_Z + 2.5), Color(1.0, 0.2, 0.12), 1.0, 7.0, 0.5)
	for pal: Dictionary in pals:
		var cn: Node3D = pal["node"]
		if is_instance_valid(cn):
			GKit.apply_enemy_look(cn, c, "enemy_flesh", Color(1.0, 0.4, 0.3), {"kind": "embers", "color": Color(1.0, 0.45, 0.2, 0.6), "height": 1.0, "amount": 0.5})
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree() or world_root == null:
		return
	var seed_: int = int(c["procedural_seed"])
	var chips := StandardMaterial3D.new()
	chips.albedo_color = Color(0.5, 0.36, 0.34)
	chips.roughness = 0.92
	GKit.make_sdk(self, c).apply_pbr_detail(chips, "grandstand_concrete", GKit.PBR["stone"][1])
	var bone := StandardMaterial3D.new()
	bone.albedo_color = Color(0.62, 0.55, 0.46)
	bone.roughness = 0.75
	GKit.make_sdk(self, c).apply_pbr_detail(bone, "rider_skin", {"bump": 0.5, "sss": 0.0, "rim": 0.0})
	var area := Rect2(-Chamber.HALF_W + 0.6, Chamber.Z_N + 3.0, Chamber.HALF_W * 2.0 - 1.2, Chamber.Z_S - Chamber.Z_N - 4.0)
	var clear := func(lp: Vector3) -> bool:
		return Vector2(lp.x, lp.z).distance_to(Vector2(Chamber.ALTAR.x, Chamber.ALTAR.z)) > 6.6 and lp.z > Chamber.GATE_Z + 1.5
	GKit.scatter(world_root, c, GKit.blob_mesh(seed_ + 4, 0.09, 0.45, 0.55, 6, 8), chips, area, 340, seed_ + 1, 3.0, 8.0, Vector2(0.6, 2.0), clear, true, 0.25)
	GKit.scatter(world_root, c, GKit.blob_mesh(seed_ + 12, 0.035, 0.5, 1.4, 5, 6), bone, area, 90, seed_ + 2, 3.0, 8.0, Vector2(0.6, 1.4), clear, false, 0.4)

## The kinds Space Nomad owns as totems, in the order of the creature list.
func _owned_kinds() -> Array[String]:
	var out: Array[String] = []
	var relics := get_node_or_null("/root/Relics")
	if relics != null and relics.has_method("has_relic"):
		for k in Creature.KINDS:
			if bool(relics.call("has_relic", str(Creature.info(k)["totem"]))):
				out.append(k)
	if out.is_empty():
		for k in preview_creatures:
			if Creature.KINDS.has(k) and not out.has(k):
				out.append(k)
	return out

func _play(sound: String, db: float) -> void:
	var s := audio.stream(sound) if audio != null else null
	if s == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = _heart.bus
	p.volume_db = db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

# ---------------------------------------------------------------------------------------------------- frame

func _process(delta: float) -> void:
	if hall != null: # the fires and the idol's heart keep going whatever the player is doing
		hall.update(delta)
		if hall.beat_started and _heart != null and not _heart.playing:
			var s := audio.stream("heart")
			if s != null:
				_heart.stream = s
				_heart.volume_db = lerpf(-24.0, heartbeat_db, clampf(hall.power * 1.3, 0.0, 1.0))
				_heart.play()
	super._process(delta)

func _process_car(delta: float) -> void:
	_step_pals(delta)
	var near := phase != Phase.RITE and phase != Phase.CHOICE and _panel == null \
			and Vector2(player.global_position.x - Chamber.ALTAR.x, player.global_position.z - Chamber.ALTAR.z).length() <= offer_radius
	var text := ""
	if near:
		if sacrificed:
			text = "THE IDOL IS SATED"
		elif pals.is_empty():
			text = "THE ALTAR IS COLD. YOU HAVE NOTHING TO OFFER."
		else:
			text = "PRESS E TO ANSWER THE IDOL"
	_near_altar = near
	if phase != Phase.RITE and phase != Phase.CHOICE and text != _prompt_now:
		_prompt_now = text
		_set_key_prompt(text)

## Where the creature of `slot` wants to be while Space Nomad is at `around`. The whole group keeps its shape and
## stays on the open floor.
func _slot_pos(slot: Vector3) -> Vector3:
	return Vector3(slot.x, 0.0, minf(_lead_z + slot.z, NAVE_Z_SOUTH))

## The creatures go ahead of Space Nomad up the nave and stop at the standing stones.
func _step_pals(delta: float) -> void:
	if phase == Phase.RITE or phase == Phase.CHOICE:
		return
	var pp := player.global_position
	var cam := get_viewport().get_camera_3d()
	if not sacrificed: # afterwards the ones that are left stay where they stood (and still step out of the camera's way)
		_lead_z = clampf(minf(_lead_z, pp.z - creature_lead), NAVE_Z_NORTH, NAVE_Z_SOUTH)
	for pal: Dictionary in pals:
		var node := pal["node"] as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var want := _slot_pos(pal["slot"])
		# never in Space Nomad's way, never in front of the lens
		var gap := want - Vector3(pp.x, 0.0, pp.z)
		if gap.length() < KEEP_OFF_PLAYER:
			want += (gap.normalized() if gap.length() > 0.01 else Vector3.RIGHT) * (KEEP_OFF_PLAYER - gap.length())
		if cam != null:
			gap = want - Vector3(cam.global_position.x, 0.0, cam.global_position.z)
			if gap.length() < KEEP_OFF_LENS:
				want += (gap.normalized() if gap.length() > 0.01 else Vector3.RIGHT) * (KEEP_OFF_LENS - gap.length())
		var pos := node.global_position
		var d := want - pos
		d.y = 0.0
		var dist := d.length()
		var moving: bool = pal["moving"]
		moving = dist > (0.25 if moving else 0.9)
		pal["moving"] = moving
		var yaw := node.rotation.y
		if moving:
			var speed := clampf(dist * 3.0, 2.0, creature_follow_speed * 1.6)
			pos += d / dist * minf(speed * delta, dist)
			yaw = atan2(d.x, d.z)
			pal["hop"] = float(pal["hop"]) - delta
			if float(pal["hop"]) <= 0.0:
				pal["hop"] = 0.32
				node.call("hop", 0.2, 0.32)
		else:
			yaw = atan2(pp.x - pos.x, pp.z - pos.z) # it watches its master
		node.global_position = Vector3(pos.x, 0.0, pos.z)
		node.rotation.y = lerp_angle(node.rotation.y, yaw, minf(delta * 9.0, 1.0))

# ---------------------------------------------------------------------------------------------------- input

func _strike_pressed(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed:
		var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
		return event.button_index == (MOUSE_BUTTON_RIGHT if click_scheme else MOUSE_BUTTON_LEFT)
	if event is InputEventKey and event.pressed and not event.echo:
		return event.keycode == KEY_E or event.keycode == KEY_SPACE or event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER
	if event is InputEventJoypadButton and event.pressed:
		return event.button_index == JOY_BUTTON_A or event.button_index == JOY_BUTTON_X
	return false

func _unhandled_input(event: InputEvent) -> void:
	if rite != null and rite.active:
		if phase == Phase.RITE and _strike_pressed(event):
			rite.press()
			get_viewport().set_input_as_handled()
		return
	if _panel != null:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E and _near_altar and not sacrificed \
			and not pals.is_empty() and not is_exiting and not PlayerHealth.is_dead and bool(player.get("controls_enabled")):
		_open_offer()
		get_viewport().set_input_as_handled()
		return
	super._unhandled_input(event)

# ---------------------------------------------------------------------------------------------------- panels

func _box_style(fill: Color, border: Color, width: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 9.0
	sb.content_margin_bottom = 9.0
	return sb

func _panel_label(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	if project_font != null:
		l.add_theme_font_override("font", project_font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
	l.add_theme_constant_override("outline_size", 6)
	return l

func _panel_button(text: String, col: Color, min_size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_ALL
	if project_font != null:
		b.add_theme_font_override("font", project_font)
	b.add_theme_font_size_override("font_size", panel_font_size)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, col if state == "font_color" else col.lightened(0.35))
	b.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
	b.add_theme_constant_override("outline_size", 5)
	var brass := Color(0.62, 0.42, 0.18)
	b.add_theme_stylebox_override("normal", _box_style(Color(0.1, 0.012, 0.016, 0.92), brass.darkened(0.45), 1))
	b.add_theme_stylebox_override("hover", _box_style(Color(0.3, 0.02, 0.025, 0.96), brass.lightened(0.25), 2))
	b.add_theme_stylebox_override("pressed", _box_style(Color(0.5, 0.03, 0.03, 1.0), Color(1.0, 0.78, 0.4), 2))
	b.add_theme_stylebox_override("focus", _box_style(Color(0.0, 0.0, 0.0, 0.0), Color(1.0, 0.78, 0.4, 0.9), 2))
	return b

## A button with a title and a smaller line of small print under it.
func _panel_choice(title: String, note: String, col: Color, min_size: Vector2) -> Button:
	var b := _panel_button("", col, min_size)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 14.0
	box.offset_right = -14.0
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 1)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(box)
	var head := _panel_label(title, panel_font_size - 2, col)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(head)
	var small := _panel_label(note, panel_font_size - 9, Color(0.84, 0.7, 0.62))
	small.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	small.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(small)
	return b

## Opens a panel in the room's own dress and returns the column its buttons go in.
func _open_panel(title: String, lines: Array) -> VBoxContainer:
	_panel = CanvasLayer.new()
	_panel.name = "PactPanel"
	_panel.layer = 60
	add_child(_panel)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.0, 0.0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(centre)
	var frame := PanelContainer.new()
	var sb := _box_style(Color(0.05, 0.006, 0.01, 0.95), Color(0.62, 0.42, 0.18), 2)
	sb.content_margin_left = 34.0
	sb.content_margin_right = 34.0
	sb.content_margin_top = 24.0
	sb.content_margin_bottom = 26.0
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.6)
	sb.shadow_size = 18
	frame.add_theme_stylebox_override("panel", sb)
	centre.add_child(frame)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	frame.add_child(col)
	col.add_child(_panel_label(title, panel_font_size + 16, Color(1.0, 0.16, 0.1)))
	var rule := ColorRect.new()
	rule.color = Color(0.62, 0.42, 0.18)
	rule.custom_minimum_size = Vector2(560.0, 2.0)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(rule)
	for i in lines.size():
		col.add_child(_panel_label(str(lines[i]), panel_font_size - 4, Color(0.96, 0.84, 0.74) if i == 0 else Color(0.78, 0.6, 0.52)))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0.0, 6.0)
	col.add_child(gap)
	_prev_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	return col

func _close_panel() -> void:
	if _panel != null:
		_panel.queue_free()
		_panel = null
	Input.mouse_mode = _prev_mouse as Input.MouseMode

func _percent(v: float) -> String:
	return str(int(round(v)))

# ---------------------------------------------------------------------------------------------------- the offer

func _open_offer() -> void:
	if _panel != null or pals.is_empty() or sacrificed:
		return
	phase = Phase.OFFER
	player.call("set_controls_enabled", false, false)
	_set_key_prompt("")
	_prompt_now = ""
	var col := _open_panel("THE IDOL HUNGERS", [
		"LAY ONE OF YOUR CREATURES ON THE ALTAR AND TAKE IT APART.",
		"+%s%% MAX HP, OVER CHARGE AND DAMAGE  //  +1 TO A SPECIALTY OF YOUR CHOICE" % _percent(stat_bonus_percent),
		"WHAT IS GIVEN DOES NOT COME BACK."])
	var grid := GridContainer.new()
	grid.columns = 1 if pals.size() <= 4 else 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(grid)
	var first: Button = null
	for pal: Dictionary in pals:
		var info: Dictionary = Creature.info(str(pal["kind"]))
		var b := _panel_button("SACRIFICE %s  //  %s" % [str(info["name"]), str(info["element"]).to_upper()], (info["color"] as Color).lerp(Color(1.0, 0.9, 0.85), 0.25),
			Vector2(620.0 if grid.columns == 1 else 420.0, 58.0))
		b.pressed.connect(_choose_sacrifice.bind(str(pal["kind"])))
		grid.add_child(b)
		if first == null:
			first = b
	var keep := _panel_button("REFUSE  //  KEEP %s" % ("IT" if pals.size() == 1 else "THEM ALL"), Color(0.86, 0.86, 0.9), Vector2(620.0, 58.0))
	keep.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	keep.pressed.connect(_choose_refuse)
	col.add_child(keep)
	keep.grab_focus.call_deferred() # the answer under the cursor's default is the one that harms nothing

func _choose_refuse() -> void:
	if _panel == null:
		return
	_close_panel()
	phase = Phase.ARRIVE
	refused = true
	player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	for pal: Dictionary in pals: # they do not know what was asked, only that it is over
		if is_instance_valid(pal["node"]):
			(pal["node"] as Node3D).call("hop", 0.45, 0.4)
	if exit_locked:
		_show_banner("YOU KEEP WHAT IS YOURS")
		var tw := create_tween()
		tw.tween_interval(1.7)
		tw.tween_callback(_unlock_exit)

func _choose_sacrifice(kind: String) -> void:
	if _panel == null:
		return
	_close_panel()
	var chosen: Node3D = null
	var others: Array = []
	for pal: Dictionary in pals:
		if str(pal["kind"]) == kind and chosen == null:
			chosen = pal["node"] as Node3D
		elif is_instance_valid(pal["node"]):
			others.append(pal["node"])
	if chosen == null:
		_choose_refuse()
		return
	phase = Phase.RITE
	_duck_music(true)
	for o in others: # the rest turn to the altar and stay where they are
		var n := o as Node3D
		n.rotation.y = atan2(Chamber.ALTAR.x - n.global_position.x, Chamber.ALTAR.z - n.global_position.z)
	rite.begin(chosen, others)

## The game's ambient car song is turned right down while the rite runs (car_ambient_music.gd keeps its player in
## the car), and comes back slowly afterwards.
func _duck_music(down: bool) -> void:
	var song := get_node_or_null("AmbientCarMusic") as AudioStreamPlayer
	if song == null:
		return
	if down:
		_song_db = song.volume_db
	var tw := create_tween()
	tw.tween_property(song, "volume_db", -60.0 if down else _song_db, 1.2 if down else 5.0)

# ---------------------------------------------------------------------------------------------------- the pact

func _on_rite_finished(kind: String) -> void:
	phase = Phase.CHOICE
	var prof: Dictionary = CharacterRoster.get_selected_character()
	var spec: Dictionary = prof.get("specialization", {})
	var class_id := str(spec.get("id", ""))
	var class_level := int(round(float(spec.get("stamina_reduction", 0.0))))
	var col := _open_panel("THE IDOL PAYS ITS DEBT", [
		"+%s%% MAX HP, OVER CHARGE AND DAMAGE ARE YOURS UNTIL THE RUN ENDS." % _percent(stat_bonus_percent),
		"NOW NAME THE SPECIALTY IT SHARPENS:  +1  (-%s OVER CHARGE PER ATTACK, +%s%% DAMAGE)" % [_percent(specialty_overcharge_cut), _percent(specialty_damage_percent)]])
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(grid)
	var first: Button = null
	for s: Dictionary in Blessing.SPECIALTIES:
		var id := str(s["id"])
		var now := Blessing.level(id) + (class_level if class_id == id else 0)
		var b := _panel_choice("%s   +%d  >  +%d" % [str(s["title"]), now, now + 1], str(s["note"]), Color(1.0, 0.82, 0.45), Vector2(440.0, 92.0))
		b.pressed.connect(_choose_specialty.bind(kind, id))
		grid.add_child(b)
		if first == null or class_id == id:
			first = b
	if first != null:
		first.grab_focus.call_deferred()

func _choose_specialty(kind: String, specialty_id: String) -> void:
	if _panel == null:
		return
	_close_panel()
	var before := Blessing.stat_multiplier()
	Blessing.add_sacrifice(specialty_id)
	BloodStain.ensure(get_tree()) # the blood stays on Space Nomad until the run ends
	var gain := Blessing.stat_multiplier() / maxf(before, 0.01) - 1.0
	# the pools grow at once and the new part comes filled
	var hp := PlayerHealth.max_health * gain
	PlayerHealth.max_health += hp
	PlayerHealth.heal(hp)
	var oc := PlayerOvercharge.overcharge_max * gain
	PlayerOvercharge.overcharge_max += oc
	PlayerOvercharge.restore(oc)
	if health_hud != null and health_hud.get("blade_attack_stamina_cost") != null: # SMALL WEAPONS: the Laser Light Blade costs less at once
		PlayerOvercharge.blade_attack_stamina_cost = Blessing.blade_cost(float(health_hud.get("blade_attack_stamina_cost")))
	# the creature is gone from the totem rack for good
	var totem := str(Creature.info(kind)["totem"])
	var relics := get_node_or_null("/root/Relics")
	if relics != null:
		var mgr = relics.get("manager")
		if mgr != null and is_instance_valid(mgr) and (mgr as Node).has_method("remove_relic"):
			(mgr as Node).call("remove_relic", totem)
		var owned = relics.get("owned")
		if owned is Array:
			(owned as Array).erase(totem)
	for i in range(pals.size() - 1, -1, -1):
		if str((pals[i] as Dictionary)["kind"]) == kind:
			pals.remove_at(i)
			break
	sacrificed = true
	phase = Phase.DONE
	rite.release()
	_duck_music(false)
	var prof: Dictionary = CharacterRoster.get_selected_character()
	var spec: Dictionary = prof.get("specialization", {})
	_show_banner("BLOOD PACT  //  +%s%% ALL STATS  //  %s" % [_percent(stat_bonus_percent * float(Blessing.sacrifices)),
		Blessing.label_for(specialty_id, str(spec.get("id", "")), int(round(float(spec.get("stamina_reduction", 0.0)))))])
	if exit_locked:
		var tw := create_tween()
		tw.tween_interval(2.0)
		tw.tween_callback(_unlock_exit)
