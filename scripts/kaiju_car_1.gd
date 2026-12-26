extends "res://scripts/car_base.gd"
## KAIJU CAR: a boss car. A rain-soaked night avenue in a Tokyo-style city (neon signs, an elevated train line,
## a footbridge, police cars and tanks) and IKAZURON, a thirty-metre dinosaur-like monster that walks out of the
## cross street. Every step it takes shakes the towers, and what it walks or swings its tail through crumbles.
## Three minutes into the fight its dorsal plates light from the tail to the head and it fires the Hyper Beam.
## Cut its feet, shins and low tail to bring it down; the EXIT stands at the north end of the avenue.
##
## The city is scripts/kaiju_city.gd (+ kaiju_building.gd), the monster scripts/kaiju_boss.gd (+ kaiju_model.gd),
## dust / debris / beam scripts/kaiju_fx.gd.

const City := preload("res://scripts/kaiju_city.gd")
const Fx := preload("res://scripts/kaiju_fx.gd")
const BossScript := preload("res://scripts/kaiju_boss.gd")
const GraphicsPass := preload("res://scripts/kaiju_graphics.gd")

enum Phase { ARRIVE, APPROACH, CUTSCENE, FIGHT, WON }

@export_group("Kaiju: Fight")
@export var boss_name_text: String = "IKAZURON"
@export var boss_subtitle_text: String = "THE STORM THAT WALKS"
## Before the game-wide enemy health multiplier.
@export var boss_hp: float = 80.0
@export var boss_chip_reward_min: int = 50
@export var boss_chip_reward_max: int = 65
## The Hyper Beam comes after a random wait between these two times (seconds of fighting): every 3 to 5 minutes.
@export var hyper_beam_min_time: float = 180.0
@export var hyper_beam_max_time: float = 300.0
## Fires again and again while the fight lasts, each time after a new random wait between the two times above.
@export var hyper_beam_repeats: bool = true
## The monster walks out when the player passes this z, or after entrance_max_wait seconds.
@export var entrance_trigger_z: float = -6.0
@export var entrance_max_wait: float = 12.0
## Where it stops and roars.
@export var entrance_stand: Vector3 = Vector3(-4.0, 0.0, -80.0)
@export var roar_cutscene_seconds: float = 4.2
## Where the cutscene camera stands, measured from entrance_stand (low on the street, north of the footbridge).
@export var roar_camera_offset: Vector3 = Vector3(11.0, 1.4, 29.0)
@export var roar_camera_fov: float = 66.0
## The height the cutscene camera looks at, as a share of the kaiju's height: x at the start, y at the end of the roar.
@export var roar_camera_aim: Vector2 = Vector2(0.68, 0.74)
## How far the camera creeps toward it during the roar (metres).
@export var roar_camera_push: float = 3.5
@export var camera_shake_scale: float = 1.0
## Hurt by a collapsing tower or a falling viaduct span when this close to its edge.
@export var rubble_hit_margin: float = 0.5

@export_group("Kaiju: Body")
@export var kaiju_height: float = 32.0
@export var enrage_hp_threshold: float = 0.5
@export var enrage_speed_multiplier: float = 1.22
@export var walk_speed: float = 4.6
@export var step_seconds: float = 0.95
@export var turn_rate: float = 0.42
@export var hold_distance: float = 13.0
@export var step_crush_radius: float = 4.3
@export var step_damage: float = 20.0
@export var step_quake_radius: float = 34.0
@export var attack_cooldown: float = 3.2

@export_group("Kaiju: Stomp")
@export var stomp_range: float = 19.0
@export var stomp_windup: float = 1.25
@export var stomp_lock_lead: float = 0.38
@export var stomp_crush_radius: float = 5.4
@export var stomp_damage: float = 30.0
@export var stomp_ring_radius: float = 18.0
@export var stomp_ring_damage: float = 14.0
@export var stomp_crumble_radius: float = 9.0

@export_group("Kaiju: Tail Sweep")
@export var tail_range: float = 34.0
@export var tail_windup: float = 1.3
@export var tail_strike_seconds: float = 0.8
@export var tail_damage: float = 24.0
@export var tail_knockback: float = 16.0

@export_group("Kaiju: Hyper Beam")
## It stands still this long gathering the light (jaws open, the blue ball growing), then burns one random section.
@export var beam_charge_seconds: float = 20.0
@export var beam_fire_seconds: float = 6.5
## The ball of light in its jaws: radius when full (metres) and how far in front of the teeth it hangs.
@export var beam_orb_radius: float = 2.7
@export var beam_orb_forward: float = 0.6
## How far below the snout the middle of the open jaws is (metres).
@export var beam_jaw_drop: float = 2.9
@export var beam_sweep_speed: float = 8.6
@export var beam_turn_rate: float = 1.35
@export var beam_hit_radius: float = 3.4
@export var beam_damage: float = 18.0
@export var beam_hit_interval: float = 0.5

@export_group("Kaiju: Telegraphs")
@export var telegraph_effects_enabled: bool = true
## Kept false: no landing circles or lines on the floor.
@export var show_exact_target_markers: bool = false
@export var telegraph_effect_intensity: float = 1.0
@export var windup_charge_duration_multiplier: float = 1.0

@export_group("Kaiju: City")
@export var city_seed: int = 20261223
@export var rain_enabled: bool = true
@export var rain_amount: int = 2600
## Screen-space reflections on the wet street (the costliest effect here).
@export var reflections_enabled: bool = true
@export var neon_signs_enabled: bool = true
@export var helicopter_count: int = 3
@export var lightning_min_gap: float = 7.0
@export var lightning_max_gap: float = 16.0
@export var street_lamp_energy: float = 1.7
@export var city_sound_volume_db: float = -4.0
@export var building_slam_damage: float = 14.0
## Its footsteps loosen the towers they shake: at this much tremor the top floors break off (0 = never).
@export var tower_crumble_stress: float = 2.0
## How much each tremor counts toward that.
@export var tremor_stress: float = 1.0
## The city is cut into eight sections, west and east of the avenue in four bands. These are the three lines (z)
## between the bands, from the south end to the north. The hyper beam levels one whole section each time.
@export var section_lines: PackedFloat32Array = [-28.0, -80.0, -125.0]
## How much rubble a fallen tower leaves (1 = a low heap).
@export var rubble_amount: float = 1.5
## A tower hit by the beam bursts into wall panels about this wide (metres), thrown about this fast, and this share
## of them stays lying where it lands (the rest shatter into lumps).
@export var break_panel_width: float = 7.0
@export var break_throw_speed: float = 15.0
@export var break_keep_share: float = 0.65
@export var max_debris_chunks: int = 1100
## Lumps of concrete that stay on the street for good.
@export var max_rubble_lumps: int = 1800
@export var max_dust_puffs: int = 380

const BOSS_VARS: PackedStringArray = ["kaiju_height", "enrage_hp_threshold", "enrage_speed_multiplier", "walk_speed",
	"step_seconds", "turn_rate", "hold_distance", "step_crush_radius", "step_damage", "step_quake_radius", "attack_cooldown",
	"stomp_range", "stomp_windup", "stomp_lock_lead", "stomp_crush_radius", "stomp_damage", "stomp_ring_radius",
	"stomp_ring_damage", "stomp_crumble_radius", "tail_range", "tail_windup", "tail_strike_seconds", "tail_damage",
	"tail_knockback", "beam_charge_seconds", "beam_fire_seconds", "beam_orb_radius", "beam_orb_forward", "beam_jaw_drop", "beam_sweep_speed", "beam_turn_rate", "beam_hit_radius",
	"beam_damage", "beam_hit_interval", "telegraph_effects_enabled", "show_exact_target_markers",
	"telegraph_effect_intensity", "windup_charge_duration_multiplier"]
const CITY_VARS := {"seed_value": "city_seed", "rain_enabled": "rain_enabled", "rain_amount": "rain_amount",
	"reflections_enabled": "reflections_enabled", "signs_enabled": "neon_signs_enabled",
	"helicopter_count": "helicopter_count", "lightning_min_gap": "lightning_min_gap",
	"lightning_max_gap": "lightning_max_gap", "street_lamp_energy": "street_lamp_energy",
	"sound_volume_db": "city_sound_volume_db", "building_slam_damage": "building_slam_damage",
	"tower_stress_limit": "tower_crumble_stress", "tremor_stress": "tremor_stress", "section_lines": "section_lines",
	"rubble_amount": "rubble_amount", "break_panel_width": "break_panel_width", "break_throw_speed": "break_throw_speed",
	"break_keep_share": "break_keep_share"}
const EXIT_AT_Z := -171.0
const BLUE := Color(0.45, 0.8, 1.0)

var city: Node3D
var fx: Node3D
var boss: Node3D
var boss_bar: Control
var phase: Phase = Phase.ARRIVE
## Seconds of the fight since the last Hyper Beam.
var beam_clock: float = 0.0
## The wait rolled for the next beam (seconds).
var beam_wait: float = 180.0

var _wait: float = 0.0
var _cut_t: float = 0.0
var _cut_cam: Camera3D
var _cut_from := Vector3.ZERO
var _bars: Array[ColorRect] = []
var _name_card: Control
var _boss_fill: ColorRect
@export_group("Graphics Pass")
@export var graphics_pass_enabled: bool = true
## 0 off, 1 low, 2 medium, 3 high.
@export_range(0, 3) var graphics_quality_tier: int = 2
@export var volumetric_fog_density: float = 0.004
@export var god_ray_strength: float = 0.6
@export var color_grade_strength: float = 0.7
@export var foliage_density: float = 1.0
@export var ambient_particle_amount: float = 1.0
@export var enemy_rim_strength: float = 0.5

var _boss_trail: ColorRect
var _boss_flash: ColorRect
var _boss_hp_f: float = 1.0
var _shake_tween: Tween
var _shake_now: float = 0.0
var _rewarded: bool = false
var _card_shown: bool = false

func _init_theme() -> void:
	car_title = "KAIJU CAR"
	car_display_name = "KAIJU CAR"
	car_element = "None"
	accent = Color(0.3, 1.5, 2.3)
	sky_top = Color(0.012, 0.014, 0.03)
	sky_horizon = Color(0.07, 0.06, 0.1)
	fog_color = Color(0.09, 0.1, 0.15)
	fog_density = 0.0032
	light_color = Color(0.6, 0.7, 1.0)
	light_energy = 0.5
	ambient_energy = 0.62
	has_ceiling = false
	player_start = Vector3(0.0, 0.05, 14.0)

func _counter_text() -> String:
	if phase == Phase.ARRIVE or phase == Phase.APPROACH:
		return "EXIT LOCKED // THE CITY IS HOLDING ITS BREATH"
	return "EXIT LOCKED // BRING DOWN %s" % boss_name_text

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
	fx = Fx.new()
	fx.name = "KaijuFx"
	fx.set("max_chunks", max_debris_chunks)
	fx.set("max_rubble", max_rubble_lumps)
	fx.set("max_puffs", max_dust_puffs)
	world_root.add_child(fx)
	city = City.new()
	city.name = "KaijuCity"
	for k in CITY_VARS:
		city.set(k, get(CITY_VARS[k]))
	city.set("fx", fx)
	city.set("player", player)
	world_root.add_child(city)
	city.call("build", we, key)
	city.connect("quake", _shake)
	city.connect("crush", _on_city_crush)
	mobs_total = 1

## The EXIT gate stands at the far (north) end of the avenue.
func _build_exit() -> void:
	super._build_exit()
	var shift := Vector3(0.0, 0.0, EXIT_AT_Z - (EXIT_Z + 1.2))
	var ex := get_node_or_null("ExitPortal") as Node3D
	if ex != null:
		ex.position += shift
	if exit_trigger != null:
		exit_trigger.position += shift
	if exit_blocker != null:
		exit_blocker.position += shift

func _post_build() -> void:
	_build_boss_bar()
	_build_cutscene_ui()
	_spawn_boss()
	GraphicsPass.apply(self, city, boss)

func _hidden_chest_pos() -> Vector3:
	return Vector3(49.0, 0.05, 12.0)

func _spawn_hidden_chest() -> void:
	HiddenChest.spawn(self, _hidden_chest_pos(), 0.6, Rect2(47.0, 5.0, 4.0, 16.0)) # the alley east of the first block

func _spawn_boss() -> void:
	boss = BossScript.new()
	boss.name = "Ikazuron"
	for v in BOSS_VARS:
		boss.set(v, get(v))
	boss.set("max_hp", maxf(boss_hp, 1.0))
	boss.set("player", player)
	boss.set("city", city)
	boss.set("fx", fx)
	boss.set("bounds", Rect2(-74.0, -166.0, 148.0, 176.0))
	boss.set("roar_seconds", roar_cutscene_seconds + 0.4)
	add_child(boss)
	var spawn: Vector3 = city.get("kaiju_spawn")
	boss.call("place", spawn, PI * 0.5) # facing east, down the cross street
	enemies.append(boss)
	boss.connect("hit_player", _on_boss_hit_player)
	boss.connect("impact", _shake)
	boss.connect("hp_changed", _on_boss_hp_changed)
	boss.connect("attack_started", _on_boss_attack_started)
	boss.connect("enraged_started", _on_boss_enraged)
	boss.connect("defeated", _on_boss_defeated)

# ---------------------------------------------------------------- boss bar and cutscene dressing

func _build_boss_bar() -> void:
	boss_bar = Control.new()
	boss_bar.name = "BossBar"
	boss_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_bar.offset_left = -300.0
	boss_bar.offset_right = 300.0
	boss_bar.offset_top = -60.0
	boss_bar.offset_bottom = 2.0
	boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar.modulate.a = 0.0
	boss_bar.visible = false
	hud.add_child(boss_bar)
	var title := Label.new()
	title.text = boss_name_text
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_bottom = 34.0
	_style_label(title, 28, Color(0.6, 0.88, 1.0), Color(0.02, 0.05, 0.12))
	boss_bar.add_child(title)
	var frame := _bar_rect(boss_bar, Color(0.02, 0.025, 0.035, 0.95))
	frame.offset_top = 37.0
	var rim := _bar_rect(frame, Color(0.24, 0.27, 0.32))
	_inset(rim)
	var back := _bar_rect(rim, Color(0.035, 0.04, 0.05))
	_inset(back)
	_boss_trail = _bar_rect(back, Color(0.9, 0.96, 1.0))
	_boss_fill = _bar_rect(back, Color(0.12, 0.5, 0.95))
	var shine := _bar_rect(_boss_fill, Color(0.6, 0.9, 1.0, 0.45))
	shine.anchor_bottom = 0.35
	_boss_flash = _bar_rect(back, Color(1.0, 1.0, 1.0, 0.0))
	for k in range(1, 4):
		var tick := _bar_rect(back, Color(0.02, 0.025, 0.035, 0.8))
		tick.anchor_left = k * 0.25
		tick.anchor_right = k * 0.25
		tick.offset_left = -1.0
		tick.offset_right = 1.0

func _inset(r: ColorRect) -> void:
	r.offset_left = 2.0
	r.offset_right = -2.0
	r.offset_top = 2.0
	r.offset_bottom = -2.0

func _bar_rect(parent: Control, col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r

func _build_cutscene_ui() -> void:
	for top: bool in [true, false]:
		var b := ColorRect.new()
		b.color = Color(0, 0, 0, 1)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		b.offset_top = 0.0
		b.offset_bottom = 0.0
		b.set_meta("top", top)
		hud.add_child(b)
		_bars.append(b)
	_name_card = Control.new()
	_name_card.name = "BossNameCard"
	_name_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_name_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_card.modulate.a = 0.0
	hud.add_child(_name_card)
	var nm := Label.new()
	nm.text = boss_name_text
	nm.set_anchors_preset(Control.PRESET_CENTER)
	nm.offset_left = -600.0
	nm.offset_right = 600.0
	nm.offset_top = 96.0
	nm.offset_bottom = 176.0
	_style_label(nm, 64, Color(0.72, 0.92, 1.0), Color(0.02, 0.05, 0.14))
	_name_card.add_child(nm)
	var rule := ColorRect.new()
	rule.color = Color(0.4, 0.75, 1.0, 0.85)
	rule.set_anchors_preset(Control.PRESET_CENTER)
	rule.offset_left = -230.0
	rule.offset_right = 230.0
	rule.offset_top = 180.0
	rule.offset_bottom = 182.0
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_card.add_child(rule)
	var sub := Label.new()
	sub.text = boss_subtitle_text
	sub.set_anchors_preset(Control.PRESET_CENTER)
	sub.offset_left = -600.0
	sub.offset_right = 600.0
	sub.offset_top = 188.0
	sub.offset_bottom = 226.0
	_style_label(sub, 24, Color(1.0, 0.72, 0.5), Color(0.12, 0.04, 0.02))
	_name_card.add_child(sub)

func _letterbox(on: bool, dur: float = 0.35) -> void:
	for b in _bars:
		var h := 86.0 if on else 0.0
		var tw := create_tween()
		if bool(b.get_meta("top")):
			tw.tween_property(b, "offset_bottom", h, dur)
		else:
			tw.tween_property(b, "offset_top", -h, dur)

# ---------------------------------------------------------------- frame

func _process_car(delta: float) -> void:
	match phase:
		Phase.ARRIVE:
			_wait += delta
			if player.global_position.z < entrance_trigger_z or _wait >= entrance_max_wait:
				phase = Phase.APPROACH
				boss.call("begin_entrance", entrance_stand)
				_update_counter()
		Phase.APPROACH:
			# it is still behind the towers: only the tremors and the swaying lamps say so, until it roars
			if int(boss.get("state")) == BossScript.St.ROAR:
				_start_cutscene()
		Phase.CUTSCENE:
			_cutscene_tick(delta)
		Phase.FIGHT:
			_beam_clock_tick(delta)

func _beam_clock_tick(delta: float) -> void:
	if boss == null or not is_instance_valid(boss) or not bool(boss.get("alive")):
		return
	if bool(boss.call("is_beaming")):
		boss.set("beam_progress", 0.0)
		return
	if beam_clock < 0.0: # fired once and not set to repeat
		return
	beam_clock += delta
	var total := maxf(beam_wait, 1.0)
	# the plates only start to burn brighter in the last minute
	boss.set("beam_progress", clampf((beam_clock - (total - 60.0)) / 60.0, 0.0, 1.0))
	if beam_clock >= total:
		boss.call("start_hyper_beam")
		beam_clock = 0.0 if hyper_beam_repeats else -1.0
		_roll_beam_wait()

func _roll_beam_wait() -> void:
	beam_wait = randf_range(minf(hyper_beam_min_time, hyper_beam_max_time), maxf(hyper_beam_min_time, hyper_beam_max_time))

func _start_cutscene() -> void:
	phase = Phase.CUTSCENE
	_cut_t = 0.0
	_card_shown = false
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	player.velocity = Vector3.ZERO
	_letterbox(true)
	if health_hud != null:
		health_hud.visible = false
	_cut_cam = Camera3D.new()
	_cut_cam.name = "RoarCam"
	_cut_cam.fov = 52.0
	_cut_cam.far = 900.0
	add_child(_cut_cam)
	var bp := boss.global_position
	_cut_from = Vector3(entrance_stand.x, 0.0, entrance_stand.z) + roar_camera_offset
	_cut_cam.fov = roar_camera_fov
	_cut_cam.global_position = _cut_from
	_cut_cam.look_at(bp + Vector3(0.0, kaiju_height * roar_camera_aim.x, 0.0), Vector3.UP)
	_cut_cam.make_current()

func _cutscene_tick(delta: float) -> void:
	_cut_t += delta
	var total := maxf(roar_cutscene_seconds, 2.0)
	if _cut_cam != null:
		var bp := boss.global_position
		var f := clampf(_cut_t / total, 0.0, 1.0)
		var push := (bp - _cut_from)
		push.y = 0.0
		_cut_cam.global_position = _cut_from + push.normalized() * roar_camera_push * f * (2.0 - f) + Vector3(sin(_cut_t * 39.0), sin(_cut_t * 31.0 + 1.0), 0.0) * 0.05 * (1.0 - f)
		_cut_cam.look_at(bp + Vector3(0.0, kaiju_height * lerpf(roar_camera_aim.x, roar_camera_aim.y, f), 0.0), Vector3.UP)
	if not _card_shown and _cut_t >= total * 0.3:
		_card_shown = true
		var tw := create_tween()
		tw.tween_property(_name_card, "modulate:a", 1.0, 0.35)
		tw.tween_interval(maxf(total * 0.7 - 1.1, 0.5))
		tw.tween_property(_name_card, "modulate:a", 0.0, 0.7)
	if _cut_t >= total:
		_end_cutscene()

func _end_cutscene() -> void:
	phase = Phase.FIGHT
	beam_clock = 0.0
	_roll_beam_wait()
	_letterbox(false, 0.5)
	if _cut_cam != null:
		_cut_cam.queue_free()
		_cut_cam = null
	var cam := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if cam != null:
		cam.far = maxf(cam.far, 900.0)
		cam.make_current()
	if health_hud != null:
		health_hud.visible = true
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	BossMusic.play()
	boss_bar.visible = true
	var tw := create_tween().set_parallel(true)
	tw.tween_property(boss_bar, "modulate:a", 1.0, 0.6)
	tw.tween_property(boss_bar, "offset_top", 12.0, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(boss_bar, "offset_bottom", 74.0, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	create_tween().tween_property(counter_label, "position:y", 78.0, 0.5)
	_update_counter()

# ---------------------------------------------------------------- damage, rewards

func _hurt(damage: float, from: Vector3, knockback: float) -> void:
	if is_exiting or player == null or PlayerHealth.is_dead or phase == Phase.CUTSCENE:
		return
	var dmg := damage
	if car_element != "None" and car_element != "":
		dmg *= Elements.get_multiplier(car_element, Elements.starting_weapon_element)
	if not PlayerHealth.damage(dmg):
		return
	_show_banner("HIT // -%d HP" % int(round(dmg)))
	var away := player.global_position - from
	away.y = 0.0
	if away.length_squared() > 0.0001 and knockback > 0.0:
		player.velocity += away.normalized() * knockback
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)

func _on_boss_hit_player(src: Node3D, damage: float) -> void:
	var kb := float(src.get("last_hit_knockback")) if src.get("last_hit_knockback") != null else 6.0
	var from := src.global_position
	if src.has_method("get_hit_center"):
		from = src.call("get_hit_center")
	_hurt(damage, from, kb)

## A tower came down or a viaduct span dropped: standing under it hurts.
func _on_city_crush(at: Vector3, radius: float, damage: float) -> void:
	if player == null:
		return
	var off := player.global_position - at
	off.y = 0.0
	if off.length() <= radius + rubble_hit_margin:
		_hurt(damage, at, 8.0)

func _on_boss_attack_started(attack: String) -> void:
	if _HelperCheats.show_attack_hints(): # boss attack captions: tutorial only unless the ATTACK HINTS cheat is on
		match attack:
			"STOMP":
				_set_prompt("STOMP // GET OUT FROM UNDER, JUMP THE RING")
			"HYPER BEAM":
				_set_prompt("HYPER BEAM // RUN ACROSS IT, PUT RUBBLE BEHIND YOU")
			_:
				_set_prompt("%s // ROLL CLEAR" % attack)

func _on_boss_hp_changed(hp: float, max_hp: float) -> void:
	if _boss_fill == null:
		return
	var f := clampf(hp / maxf(max_hp, 0.01), 0.0, 1.0)
	_boss_fill.anchor_right = f
	if f < _boss_hp_f:
		_boss_flash.color.a = 0.6
		create_tween().tween_property(_boss_flash, "color:a", 0.0, 0.2)
		var tw := create_tween()
		tw.tween_interval(0.25)
		tw.tween_property(_boss_trail, "anchor_right", f, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_boss_trail.anchor_right = f
	_boss_hp_f = f

func _on_boss_enraged() -> void:
	if _boss_fill != null:
		_boss_fill.color = Color(0.5, 0.85, 1.0)

func _on_boss_defeated(_b: Node3D) -> void:
	if _rewarded:
		return
	_rewarded = true
	phase = Phase.WON
	BossMusic.stop()
	mobs_defeated += 1
	var n := randi_range(mini(boss_chip_reward_min, boss_chip_reward_max), maxi(boss_chip_reward_min, boss_chip_reward_max))
	var at: Vector3 = player.global_position if player != null else boss.global_position
	var bp := boss.global_position
	var mid := Vector3(lerpf(bp.x, at.x, 0.7), 1.2, lerpf(bp.z, at.z, 0.7))
	_spawn_chip_burst(mid, n)
	create_tween().tween_property(boss_bar, "modulate:a", 0.0, 1.2)
	_show_banner("%s HAS FALLEN" % boss_name_text)
	_update_counter()
	_try_unlock()

## Shakes only the camera's lens offset, so it adds to the train wobble instead of fighting it.
## A weaker shake never cuts a stronger one short.
func _shake(strength: float, seconds: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var s := strength * camera_shake_scale
	if _shake_tween != null and _shake_tween.is_valid():
		if s < _shake_now:
			return
		_shake_tween.kill()
	_shake_now = s
	_shake_tween = create_tween()
	_shake_tween.tween_method(func(left: float) -> void:
		_shake_now = s * left * left
		var c := get_viewport().get_camera_3d() # asked for each time: the cutscene camera comes and goes
		if c == null:
			return
		var t := Time.get_ticks_msec() * 0.001
		c.h_offset = sin(t * 61.0) * s * left * left
		c.v_offset = sin(t * 47.0 + 1.3) * s * left * left, 1.0, 0.0, maxf(seconds, 0.05))

func _exit_tree() -> void:
	if phase == Phase.FIGHT:
		BossMusic.stop(0.0)
