extends "res://scripts/car_base.gd"
## Wildgrass Car (wildgrass_car_1): an overgrown train hangar where five wild creatures bar the path, one per element,
## drawn each visit from the ten kinds in wildgrass_creature.gd.
## On entry Space Nomad is handed the Master Star, a single-use capture item: a small black hole carried in the free
## hand (the model is master_star_model.gd). Walking up to a creature starts a
## turn-based battle (wildgrass_battle.gd). Wear one down below the gold mark and the Master Star can hold it: the catch
## becomes a totem (boss rack sets "wildgrass" and "wildgrass_2" in relic_defs.gd), every creature still loose leaves the meadow and the
## EXIT opens. Knock all five out without a catch and the EXIT opens too, so the car can never lock a run.
## The hangar is built by wildgrass_hangar_builder.gd, the creatures by wildgrass_creature.gd.

const Hangar := preload("res://scripts/wildgrass_hangar_builder.gd")
const Creature := preload("res://scripts/wildgrass_creature.gd")
const Battle := preload("res://scripts/wildgrass_battle.gd")
const Star := preload("res://scripts/master_star_model.gd")
const CharacterRoster := preload("res://scripts/character_roster.gd")
const STAR_ICON := "res://assets/wildgrass_car/master_star_icon.png"
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")

@export_group("Gauntlet")
## How many creatures bar the path (at most five).
@export_range(1, 5) var creature_count: int = 5
## On: each element steps out once per visit (a random kind of that element). Off: any five of the ten kinds.
@export var one_per_element: bool = true
## On: a kind Space Nomad has not caught yet is picked ahead of one already owned.
@export var prefer_uncaught: bool = true
## A wild creature steps out when Space Nomad comes this close (or tries to walk past it).
@export var encounter_radius: float = 5.5
@export var creature_scale: float = 1.5
## Creature HP in Laser Light Blade hits (a plain hit deals 1). The game's global enemy HP multiplier is applied on top.
@export var creature_base_hp: float = 4.0
@export var apply_global_enemy_hp_multiplier: bool = true
@export var creature_chip_reward_min: int = 3
@export var creature_chip_reward_max: int = 6
## Data Chips for a catch.
@export var capture_chip_reward: int = 10
@export_group("Meadow")
## Grass clumps per square metre (ten blades each). Lower it on a slow machine.
@export var grass_density: float = 4.5
@export var firefly_count: int = 130
## How far the grass leans away from Space Nomad and the creatures.
@export var grass_push_radius: float = 1.4
@export_group("Master Star")
@export var master_star_enabled: bool = true
## Seconds after entering before the Master Star arrives.
@export var master_star_grant_delay: float = 1.6
## The Master Star can be thrown once the creature is at or below this share of its HP.
@export_range(0.05, 1.0, 0.01) var capture_hp_threshold: float = 0.35
## Catch chance right at the threshold, rising to capture_chance_at_one_hp as the creature nears 0 HP.
@export_range(0.0, 1.0, 0.01) var capture_chance_at_threshold: float = 0.6
@export_range(0.0, 1.0, 0.01) var capture_chance_at_one_hp: float = 0.95
## true = a failed throw hands the star back (it is spent only by a catch). false = one throw, hit or miss.
@export var failed_capture_keeps_star: bool = true
## Where the Master Star plate sits, from the bottom-left corner of the screen.
@export var master_star_hud_offset: Vector2 = Vector2(30.0, -112.0)
## The Master Star is a small black hole that sits in Space Nomad's left hand (the right holds the Laser Light Blade).
## Radius of its glowing disk while it is in the hand, in metres (its black core is about a third of that).
@export var hand_star_size: float = 0.13
## Where it sits: this far past the knuckles, on the line from the wrist through the hand (so it hangs just under the
## closed fist while the arm is down, and rides on the end of the fist when the arm swings), plus this far straight up.
@export var hand_star_reach: float = 0.075
@export var hand_star_lift: float = 0.0
## Turns per second of the black hole in the hand.
@export var hand_star_turn_speed: float = 0.25
## Brightness of the glow the black hole in the hand throws on Space Nomad (0 = none).
@export var hand_star_light: float = 0.8
## How hard the black hole bends the scene behind it (0 = off), how fast its disk swirls, and how bright it burns.
@export_range(0.0, 3.0, 0.05) var black_hole_bend: float = 1.0
@export var black_hole_swirl_speed: float = 0.5
@export var black_hole_glow: float = 1.0
@export_group("Turn Battle")
@export var strike_damage_multiplier: float = 1.0
## OVER CHARGE: the whole bar for one slash of this many times the damage, then overcharge_recharge_turns turns to rebuild.
@export var overcharge_strike_multiplier: float = 2.2
@export var overcharge_recharge_turns: int = 2
## BRACE: share of the damage that still gets through this turn.
@export_range(0.0, 1.0, 0.05) var brace_damage_taken: float = 0.4
## Bracing a charged signature move stuns the creature for its next turn.
@export var brace_parry_stuns: bool = true
@export var creature_basic_damage: float = 4.0
@export var creature_signature_damage: float = 11.0
## Chance per turn that a creature starts charging its signature move (never twice in a row).
@export_range(0.0, 1.0, 0.01) var creature_signature_chance: float = 0.34
## A Poison weapon poisons the creature: this share of the hit, every turn, for poison_turns turns.
@export var poison_turn_fraction: float = 0.25
@export var poison_turns: int = 3
## A Frozen weapon freezes the creature solid (it loses a turn) after this many hits.
@export var frozen_hits_to_freeze: int = 3
@export var battle_distance: float = 4.6
@export var message_seconds: float = 0.9
@export var battle_text_speed: float = 70.0
@export var battle_camera_height: float = 1.75
@export var battle_camera_back: float = 2.7
@export var battle_camera_side: float = 2.1
@export var battle_camera_fov: float = 46.0
## How close the camera comes to the Master Star while it decides.
@export var capture_camera_distance: float = 3.3
@export var battle_sfx_db: float = -8.0

@export_group("Graphics Pass")
## Master switch and quality tier (0 off, 1 low, 2 medium, 3 high) for the whole Graphics Pass on this car (graphics_kit.gd).
@export var graphics_pass_enabled: bool = true
@export_range(0, 3) var graphics_quality_tier: int = 2
@export_range(0.0, 1.0, 0.01) var color_grade_strength: float = 0.7
@export_range(0.0, 1.5, 0.05) var god_ray_strength: float = 0.6
@export_range(0.0, 2.0, 0.05) var foliage_density: float = 1.0
@export_range(0.0, 1.0, 0.01) var foliage_wind_strength: float = 0.4
@export_range(0.0, 2.0, 0.05) var ambient_particle_amount: float = 1.0
@export_range(0.0, 1.0, 0.01) var enemy_rim_strength: float = 0.5
@export_range(0.0, 1.0, 0.01) var enemy_sss_strength: float = 0.3
@export_range(0.5, 3.0, 0.05) var enemy_emissive_scale: float = 1.3
@export_range(0.0, 1.0, 0.01) var enemy_particle_amount: float = 0.5
@export_range(0.0, 1.5, 0.05) var bloom_cap_on_telegraphs: float = 0.4
## Thin volumetric moon haze (Forward+ only, 0 = off). Kept low so creatures and the path stay clear.
@export_range(0.0, 0.05, 0.001) var gp_haze_density: float = 0.005
## Lifts the picture back up after the ACES tonemapper (1 = as the kit leaves it).
@export_range(0.5, 2.0, 0.05) var gp_exposure: float = 1.3

const BATTLE_VARS: Array[String] = ["strike_damage_multiplier", "overcharge_strike_multiplier", "overcharge_recharge_turns",
	"brace_damage_taken", "brace_parry_stuns", "creature_basic_damage", "creature_signature_damage", "creature_signature_chance",
	"capture_hp_threshold", "capture_chance_at_threshold", "capture_chance_at_one_hp", "failed_capture_keeps_star",
	"poison_turn_fraction", "poison_turns", "frozen_hits_to_freeze", "battle_distance", "message_seconds", "battle_text_speed",
	"battle_camera_height", "battle_camera_back", "battle_camera_side", "battle_camera_fov", "capture_camera_distance", "battle_sfx_db"]

var hangar: RefCounted
var battle: Node
## One entry per creature: {node, kind, spot, hp, state} with state "wild" / "down" / "caught" / "gone".
var creatures: Array = []
var star_held: bool = false
var star_spent: bool = false
var captured_kind: String = ""
var _spots: Array = []
var _t: float = 0.0
var _granting: bool = false
var _star_plate: PanelContainer
var _star_state: Label
var _star_icon: TextureRect
var _hand_star: Node3D
var _hand_skel: Skeleton3D
var _hand_bone: int = -1
var _hand_tip: int = -1
var _hand_retry_at: float = 0.0
var _hop_at: float = 3.0

func _init_theme() -> void:
	car_title = "WILDGRASS CAR"
	car_display_name = "WILDGRASS CAR"
	car_element = "None"
	accent = Color(0.35, 1.9, 0.85)
	sky_top = Color(0.01, 0.02, 0.06)
	sky_horizon = Color(0.05, 0.1, 0.16)
	fog_color = Color(0.07, 0.13, 0.15)
	fog_density = 0.008
	light_color = Color(0.68, 0.8, 1.0)
	light_energy = 0.6
	ambient_energy = 1.0
	has_ceiling = false
	player_start = Vector3(Hangar.path_x(14.0), 0.05, 14.0)

func _left() -> int:
	var n := 0
	for e in creatures:
		if str(e["state"]) == "wild":
			n += 1
	return n

func _counter_text() -> String:
	var n := _left()
	return "EXIT LOCKED // %d WILD CREATURE%s ON THE PATH" % [n, "" if n == 1 else "S"]

func _start_prompt() -> String:
	return ""

# ---------------------------------------------------------------- world

func _build_world() -> void:
	var we: WorldEnvironment = null
	var key: DirectionalLight3D = null
	for c in get_children():
		if c is WorldEnvironment:
			we = c
		elif c is DirectionalLight3D:
			key = c
	var n := clampi(creature_count, 1, mini(Creature.KINDS.size(), 5))
	for i in n: # spread down the path, the first a short walk from the door
		var z := lerpf(3.0, -53.0, float(i) / maxf(float(n - 1), 1.0)) if n > 1 else -20.0
		_spots.append(Vector3(Hangar.path_x(z), 0.0, z))
	hangar = Hangar.new()
	hangar.set("clearings", _spots)
	hangar.set("grass_density", grass_density)
	hangar.set("firefly_count", firefly_count)
	hangar.call("build", world_root, we, key)
	mobs_total = n

func _post_build() -> void:
	var kinds := _pick_kinds(_spots.size())
	var hp_mult := 1.0
	var rm := get_node_or_null("/root/RunManager")
	if apply_global_enemy_hp_multiplier and rm != null and rm.get("enemy_hp_multiplier") != null:
		hp_mult = maxf(float(rm.get("enemy_hp_multiplier")), 0.1)
	for i in _spots.size():
		var c := Creature.new()
		c.name = "Creature_%s" % kinds[i]
		add_child(c)
		c.call("setup", kinds[i])
		c.scale = Vector3.ONE * creature_scale
		c.global_position = _spots[i]
		c.call("set_ambient", Color(0.86, 0.92, 1.0))
		creatures.append({"node": c, "kind": kinds[i], "spot": _spots[i], "hp": creature_base_hp * hp_mult, "state": "wild"})
	battle = Battle.new()
	battle.name = "TurnBattle"
	battle.set("car", self)
	battle.set("player", player)
	for v in BATTLE_VARS:
		battle.set(v, get(v))
	add_child(battle)
	battle.connect("finished", _on_battle_finished)
	Star.bend_strength = black_hole_bend
	Star.disk_spin = black_hole_swirl_speed
	Star.disk_energy = black_hole_glow
	_build_star_plate()
	_graphics_pass.call_deferred()

## The kinds that step out this visit, in path order.
func _pick_kinds(count: int) -> Array[String]:
	var pool: Array[String] = Creature.KINDS.duplicate()
	pool.shuffle()
	if prefer_uncaught:
		var fresh: Array[String] = []
		var owned: Array[String] = []
		for k in pool:
			if owns_creature(k):
				owned.append(k)
			else:
				fresh.append(k)
		fresh.append_array(owned)
		pool = fresh
	var out: Array[String] = []
	if one_per_element:
		var seen: Dictionary = {}
		for k in pool:
			var el := str(Creature.info(k)["element"])
			if out.size() < count and not seen.has(el):
				seen[el] = true
				out.append(k)
	for k in pool: # no element rule, or fewer elements than places: fill up with the rest
		if out.size() < count and not out.has(k):
			out.append(k)
	out.shuffle()
	return out

func _hidden_chest_pos() -> Vector3:
	return Vector3(-14.5, 0.0, 19.5)

func _spawn_hidden_chest() -> void:
	HiddenChest.spawn(self, _hidden_chest_pos(), 0.6, Rect2(-15.5, 17.5, 31.0, 4.0))

# ---------------------------------------------------------------- Master Star

func star_ready() -> bool:
	return star_held and not star_spent

func spend_star() -> void:
	star_held = false
	star_spent = true
	show_hand_star(false)
	_refresh_star_plate()

## Where the Master Star sits in the world: in Space Nomad's left hand.
func hand_star_position() -> Vector3:
	if not is_instance_valid(player):
		return global_position
	if not is_instance_valid(_hand_skel) and _t >= _hand_retry_at:
		_find_hand()
	if is_instance_valid(_hand_skel) and _hand_bone >= 0:
		var wrist := (_hand_skel.global_transform * _hand_skel.get_bone_global_pose(_hand_bone)).origin
		if _hand_tip < 0:
			return wrist + Vector3(0.0, hand_star_lift, 0.0)
		var knuckle := (_hand_skel.global_transform * _hand_skel.get_bone_global_pose(_hand_tip)).origin
		return knuckle + (knuckle - wrist).normalized() * hand_star_reach + Vector3(0.0, hand_star_lift, 0.0)
	# a body without a hand bone: beside the left hip
	var f: Vector3 = player.call("get_facing_direction")
	return player.global_position + Vector3(0.0, 0.95, 0.0) - f.cross(Vector3.UP) * 0.4 + f * 0.12

## Looks up the left hand of Space Nomad's skeleton, and its middle finger (which shows where the hand points).
func _find_hand() -> void:
	_hand_retry_at = _t + 1.0
	_hand_skel = null
	_hand_bone = -1
	_hand_tip = -1
	var visual := player.get_node_or_null("Visual")
	if visual == null:
		return
	var skel := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	for i in skel.get_bone_count():
		var low := skel.get_bone_name(i).to_lower()
		if low.ends_with("lefthand") or low.ends_with("hand_l") or low.ends_with("hand.l") or low.ends_with("l_hand"):
			_hand_bone = i
			break
	if _hand_bone < 0:
		return
	_hand_skel = skel
	for c in skel.get_bone_children(_hand_bone):
		if _hand_tip < 0 or "middle" in skel.get_bone_name(c).to_lower():
			_hand_tip = c

## Puts the Master Star in Space Nomad's hand, or takes it away (the battle hides it while the star is in the air).
## It only shows while the star is held and unspent. `at_once` skips the short swell as it appears.
func show_hand_star(on: bool, at_once: bool = false) -> void:
	if not on or not star_ready():
		if is_instance_valid(_hand_star):
			_hand_star.queue_free()
		_hand_star = null
		return
	if is_instance_valid(_hand_star):
		return
	_hand_star = Star.build(hand_star_size, hand_star_light > 0.0)
	_hand_star.name = "MasterStarInHand"
	add_child(_hand_star)
	var glow := _hand_star.get_node_or_null("Glow") as OmniLight3D
	if glow != null:
		glow.light_energy = hand_star_light
	_hand_star.global_position = hand_star_position()
	if not at_once:
		_hand_star.scale = Vector3.ONE * 0.05
		create_tween().tween_property(_hand_star, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## True when that creature's totem already travels with Space Nomad (caught on an earlier visit this run).
func owns_creature(kind: String) -> bool:
	var relics := get_node_or_null("/root/Relics")
	return relics != null and relics.has_method("has_relic") and bool(relics.call("has_relic", str(Creature.info(kind)["totem"])))

func _build_star_plate() -> void:
	_star_plate = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.07, 0.08, 0.86)
	sb.border_color = Color(1.0, 0.8, 0.28, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(5)
	sb.set_content_margin_all(8)
	_star_plate.add_theme_stylebox_override("panel", sb)
	_star_plate.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_star_plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_star_plate.offset_left = master_star_hud_offset.x
	_star_plate.offset_bottom = master_star_hud_offset.y
	_star_plate.offset_top = master_star_hud_offset.y - 56.0
	_star_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_star_plate)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_star_plate.add_child(row)
	_star_icon = TextureRect.new()
	_star_icon.custom_minimum_size = Vector2(40, 40)
	_star_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_star_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_star_icon.texture = CharacterRoster.load_texture(STAR_ICON)
	row.add_child(_star_icon)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	var title := Label.new()
	title.text = "MASTER STAR"
	_style_label(title, 18, Color(1.0, 0.88, 0.5), Color(0.1, 0.06, 0.0))
	col.add_child(title)
	_star_state = Label.new()
	_style_label(_star_state, 14, Color(0.8, 0.95, 0.9), Color(0.0, 0.05, 0.05))
	col.add_child(_star_state)
	_star_plate.visible = false

func _refresh_star_plate() -> void:
	if _star_plate == null:
		return
	_star_plate.visible = star_held or star_spent
	_star_state.text = "SPENT" if star_spent else "ONE CATCH"
	_star_plate.modulate = Color(0.6, 0.6, 0.62, 0.8) if star_spent else Color(1, 1, 1, 1)

## The star comes down through the skylight, turns in front of Space Nomad and settles into the free hand.
func _grant_star() -> void:
	_granting = true
	var star := Star.build(0.3)
	add_child(star)
	var from := player.global_position + Vector3(0.0, 9.0, -3.0)
	star.global_position = from
	var spin := create_tween().set_loops()
	spin.tween_property(star, "rotation:y", TAU, 1.6).from(0.0)
	var fall := create_tween()
	fall.tween_method(func(u: float) -> void:
		if is_instance_valid(star) and is_instance_valid(player):
			var f: Vector3 = player.call("get_facing_direction")
			star.global_position = from.lerp(player.global_position + f * 1.3 + Vector3(0, 1.55, 0), u), 0.0, 1.0, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	fall.tween_callback(func() -> void:
		if is_instance_valid(star):
			Star.dust(self, star.global_position, Star.GOLD, 30, 3.0))
	fall.tween_interval(0.7)
	fall.tween_method(func(u: float) -> void:
		if is_instance_valid(star) and is_instance_valid(player):
			star.global_position = star.global_position.lerp(hand_star_position(), u)
			star.scale = Vector3.ONE * lerpf(1.0, hand_star_size / 0.3, u), 0.0, 1.0, 0.45)
	fall.tween_callback(func() -> void:
		spin.kill()
		if is_instance_valid(star):
			star.queue_free()
		star_held = true
		_granting = false
		show_hand_star(true, true)
		_refresh_star_plate()
		var toast := get_node_or_null("/root/ItemPickupPopup")
		if toast != null and toast.has_method("show_item"):
			toast.call("show_item", {"name": "MASTER STAR // ONE CATCH", "icon_path": STAR_ICON}))

# ---------------------------------------------------------------- per frame

func _process_car(delta: float) -> void:
	_t += delta
	if is_instance_valid(_hand_star): # the black hole rides in the hand
		_hand_star.global_position = hand_star_position()
		_hand_star.rotation.y = wrapf(_hand_star.rotation.y + delta * TAU * hand_star_turn_speed, 0.0, TAU)
	var push: Array = [[player.global_position, grass_push_radius]]
	for e in creatures:
		var n := e["node"] as Node3D
		if is_instance_valid(n) and n.visible:
			push.append([n.global_position, grass_push_radius * 0.85])
	hangar.call("set_pushers", push)
	if master_star_enabled and not star_held and not star_spent and not _granting and _t >= master_star_grant_delay:
		_grant_star()
	var fighting := bool(battle.get("active"))
	var next: Dictionary = {}
	for e in creatures:
		if str(e["state"]) != "wild":
			continue
		var n := e["node"] as Node3D
		if next.is_empty():
			next = e
		if fighting:
			continue
		var to := player.global_position - n.global_position
		to.y = 0.0
		if to.length() < 18.0 and to.length() > 0.3: # they watch whoever walks the path
			n.rotation.y = lerp_angle(n.rotation.y, atan2(to.x, to.z), clampf(delta * 3.0, 0.0, 1.0))
	if fighting or next.is_empty():
		return
	if _t > _hop_at: # a little life while they wait
		_hop_at = _t + randf_range(2.5, 5.5)
		var wild: Array = creatures.filter(func(e: Dictionary) -> bool: return str(e["state"]) == "wild")
		if not wild.is_empty():
			(wild.pick_random()["node"] as Node3D).call("hop", 0.22, 0.4)
	if _granting or (master_star_enabled and not star_held and not star_spent):
		return
	var spot: Vector3 = (next["node"] as Node3D).global_position
	var flat := Vector2(player.global_position.x - spot.x, player.global_position.z - spot.z).length()
	if flat < encounter_radius or player.global_position.z < spot.z + 1.2:
		battle.call("start", next)

# ---------------------------------------------------------------- battle results

func _on_battle_finished(result: String, e: Dictionary) -> void:
	var n := e["node"] as Node3D
	if result != "caught":
		show_hand_star(true) # still unspent: back in the hand, however the battle ended
	match result:
		"ko":
			e["state"] = "down"
			mobs_defeated += 1
			if is_instance_valid(n):
				_spawn_chip_burst(n.global_position + Vector3(0, 0.4, 0), randi_range(mini(creature_chip_reward_min, creature_chip_reward_max), maxi(creature_chip_reward_min, creature_chip_reward_max)))
			_update_counter()
			_try_unlock()
		"caught":
			e["state"] = "caught"
			captured_kind = str(e["kind"])
			spend_star()
			var relics := get_node_or_null("/root/Relics")
			if relics != null and relics.has_method("grant"):
				relics.call("grant", str(Creature.info(captured_kind)["totem"]))
			if capture_chip_reward > 0:
				_spawn_chip_burst(player.global_position + Vector3(0, 0.6, 0), capture_chip_reward)
			# one catch per car: everything still loose slips back into the grass
			for o in creatures:
				if str(o["state"]) != "wild":
					continue
				o["state"] = "gone"
				var on := o["node"] as Node3D
				if is_instance_valid(on):
					Star.dust(self, on.global_position + Vector3(0, 0.6, 0), Star.GOLD, 20, 2.4)
					on.call("vanish", 0.7)
			mobs_defeated = mobs_total
			_update_counter()
			_unlock_exit()

# ---------------------------------------------------------------- graphics pass (visual only)

## Moonlit-meadow look: teal-green grade, thin haze, PBR upgrade of the hangar's plain materials, spores and pollen round the
## player, instanced path pebbles / glow reeds / wall mounds on the real floor, a few pulsing glow lights, and shadows plus an
## element-coloured accent on every creature. The creatures keep their hand-drawn toon + outline look (an unshaded shader), so
## they get no PBR / SSS: that would change the style the user approved.
func _graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c) or not is_inside_tree() or hangar == null:
		return
	var we: WorldEnvironment = null
	var key: DirectionalLight3D = null
	for ch in get_children():
		if ch is WorldEnvironment:
			we = ch
		elif ch is DirectionalLight3D:
			key = ch
	var env: Environment = we.environment if we != null else null
	if env != null and gp_haze_density > 0.0 and GKit.SDK.forward_plus() and int(c["graphics_quality_tier"]) >= 2 and not env.volumetric_fog_enabled:
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = gp_haze_density
		env.volumetric_fog_albedo = Color(0.5, 0.7, 0.78)
		env.volumetric_fog_anisotropy = 0.35
	GKit.apply_world(self, c, env, key, {
		"brightness": 1.2, "contrast": 1.04, "saturation": 1.06, "shadow": Color(0.92, 1.0, 1.0), "high": Color(1.02, 1.04, 0.94),
		"god_ray": 1.2, "glow_cap": 6.0, "fog_mul": 1.0, "fog_emission": Color(0.05, 0.16, 0.14), "fog_emission_energy": 0.25})
	if env != null and GKit.enabled(c):
		env.tonemap_exposure *= gp_exposure
	var hroot := hangar.get("root") as Node3D
	if hroot == null:
		return
	GKit.dress_meshes(self, c, hroot, PackedStringArray(["MeadowGrass", "MeadowSeedStalks", "Fireflies", "Skylight", "LanternGlass"]))
	GKit.cap_shadowed_lights(c, self)
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPSpores", "amount": 130, "extents": Vector3(10, 3.0, 10), "size": 0.06, "lifetime": 9.0,
			"color": Color(0.5, 1.0, 0.85, 0.3), "velocity": Vector3(0.04, 0.05, 0.02), "turbulence": 0.6})
		GKit.ambient_particles(player, c, {"name": "GPPollen", "amount": 60, "extents": Vector3(9, 2.5, 9), "size": 0.045, "lifetime": 7.0,
			"color": Color(1.0, 0.86, 0.5, 0.26), "velocity": Vector3(-0.03, 0.02, 0.03), "turbulence": 0.4})
	for p in [Vector3(-11.0, 0.5, -14.0), Vector3(12.0, 0.5, -26.0), Vector3(-12.5, 0.5, -38.0), Vector3(11.5, 0.5, -50.0)]:
		GKit.fake_glow(hroot, c, p, Color(0.3, 1.0, 0.82), 0.7, 5.5, 0.35)
	for e in creatures:
		var n := e["node"] as Node3D
		if is_instance_valid(n):
			var acc := _gp_accent(str(Creature.info(str(e["kind"]))["element"]))
			acc["height"] = float(Creature.info(str(e["kind"]))["height"]) * 0.55
			GKit.apply_enemy_look(n, c, "enemy_slime", acc["color"], acc)
	# ground detail needs the floor collision in the physics space
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree() or hroot == null or not is_instance_valid(hroot):
		return
	var seed_ := int(c["procedural_seed"])
	var spots := _spots
	var near_clearing := func(lp: Vector3, r: float) -> bool:
		for s: Vector3 in spots:
			if Vector2(lp.x - s.x, lp.z - s.z).length() < r:
				return true
		return false
	var area := Rect2(-17.0, -66.0, 34.0, 88.0)
	var on_path := func(lp: Vector3) -> bool:
		return absf(lp.x - Hangar.path_x(lp.z)) < Hangar.PATH_HALF * 1.25 and not (lp.z < Hangar.DOOR_Z + 3.0)
	var in_meadow := func(lp: Vector3) -> bool:
		if lp.z < Hangar.DOOR_Z + 4.0 and absf(lp.x) < 7.5:
			return false
		return absf(lp.x - Hangar.path_x(lp.z)) > Hangar.PATH_HALF + 0.7 and not near_clearing.call(lp, 3.0) and absf(lp.x) < 17.0
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.36, 0.38, 0.36)
	rock_mat.roughness = 0.92
	GKit.make_sdk(self, c).apply_pbr_detail(rock_mat, "grandstand_concrete", GKit.PBR["stone"][1])
	GKit.scatter(hroot, c, GKit.blob_mesh(seed_ + 21, 0.07, 0.4, 0.55), rock_mat, area, 520, seed_ + 22, 4.0, 8.0, Vector2(0.5, 1.5), on_path, true, 0.3)
	var reed_mat := GKit.sway_material(c, Color(0.03, 0.16, 0.12), Color(0.25, 1.0, 0.8), 1.2, 1.5)
	GKit.scatter(hroot, c, GKit.grass_mesh(seed_ + 23, 4, 0.85, 0.03), reed_mat, area, 170, seed_ + 24, 4.0, 8.0, Vector2(0.7, 1.4), in_meadow)
	var mound_mat := StandardMaterial3D.new()
	mound_mat.albedo_color = Color(0.22, 0.3, 0.17)
	mound_mat.roughness = 0.95
	GKit.make_sdk(self, c).apply_pbr_detail(mound_mat, "grass_infield", GKit.PBR["mud"][1])
	var near_wall := func(lp: Vector3) -> bool:
		return absf(lp.x) > 14.5 and absf(lp.x) < 17.5 and not (lp.z < Hangar.DOOR_Z + 4.0)
	GKit.scatter(hroot, c, GKit.blob_mesh(seed_ + 25, 0.45, 0.5, 0.45, 9, 12), mound_mat, area, 36, seed_ + 26, 4.0, 8.0, Vector2(0.5, 1.2), near_wall, true, 0.05)

## Element colour and accent kind of a creature: fire embers, water drips, earth spores (dark green), frost sparks, poison spores (neon green).
func _gp_accent(element: String) -> Dictionary:
	match element:
		"Fire":
			return {"kind": "embers", "color": Color(1.0, 0.55, 0.2, 0.8)}
		"Water":
			return {"kind": "drips", "color": Color(0.4, 0.8, 1.0, 0.7)}
		"Earth":
			return {"kind": "spores", "color": Color(0.1, 0.45, 0.15, 0.7)}
		"Frozen":
			return {"kind": "sparks", "color": Color(0.7, 0.95, 1.0, 0.8)}
	return {"kind": "spores", "color": Color(0.55, 1.0, 0.1, 0.8)}
