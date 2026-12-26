extends "res://scripts/car_base.gd"
## Kart Car (kart_car_1) -- an ORIGINAL go-kart circuit at dusk: seven bends, a chicane, a tunnel and a long start straight, with the Space
## Nomad racing seven rivals (eight karts on the grid) for `laps_to_win` laps. Element: Fire. No real racing series' names or logos.
## Flow: the Nomad sits in a kart on the last grid slot (normal movement is switched off while driving), five red lamps count down, then the
## race runs. When the Nomad crosses the line for the last time, Data Chips are paid for the place, the EXIT unlocks, the results show and the
## Nomad climbs out in the pit lane, a short walk from the EXIT gate. Every place finishes the car; only the podium pays (60 / 40 / 20).
## Drive: W / Up = gas, S / Down = brake (then reverse), A D / Left Right = steer, SHIFT = boost (spends OVER CHARGE).
## NO TRACK ASSIST: the Nomad's kart is steered freely. A / D turn the kart itself, nothing follows the bends for you; miss one and the kart
## runs into the barrier. While the Nomad leads the race every rival drives at `rival_first_place_speed_mult` times its pace.
## Files: kart_track.gd (the lap), kart_world.gd + kart_props.gd (the circuit), kart_models.gd (karts and drivers), kart_materials.gd.
## The karts are kinematic and live in track coordinates (s along the lap, d across it). The rivals follow the road; the Nomad's kart keeps
## its own world heading (`Racer.hd`) and is only held in by the barriers. A race plays out the same headless; see the Testing exports.

enum Phase { COUNTDOWN, RACING, RESULT, ON_FOOT }

const KartTrack := preload("res://scripts/kart_track.gd")
const KartWorld := preload("res://scripts/kart_world.gd")
const KartModels := preload("res://scripts/kart_models.gd")
const DetailKit := preload("res://scripts/surface_detail_kit.gd")

const KART_LENGTH := 3.1
const KART_WIDTH := 1.75
const ROAD_LIMIT := 7.1 # furthest a kart's centre gets from the middle of the road
const CHECKPOINTS := 12
## Things on the road to steer around: [s, d, kind]. Tyre bales cost speed, oil takes the steering away for a moment.
## These six are the base set; `obstacle_count_multiplier` adds more in the widest gaps between them (see _plan_hazards).
const HAZARDS := [[168.0, -4.6, "bale"], [268.0, 4.9, "bale"], [342.0, -5.2, "oil"], [412.0, 4.6, "bale"], [514.0, 4.4, "oil"], [628.0, 5.0, "bale"]]

## Where extra obstacles sit across the road and what they are, taken in turn.
const EXTRA_HAZARD_D := [-2.6, 4.8, 2.4, -5.0, 5.1, -3.4, 3.0, -4.6]
const EXTRA_HAZARD_KIND := ["bale", "oil", "bale"]
## No obstacles this close after / before the start line (the grid, and where finished karts park).
const HAZARD_CLEAR_AFTER_START := 110.0
const HAZARD_CLEAR_BEFORE_START := 45.0

class Racer:
	var rig: KartModels.Rig
	var style: Dictionary
	var node: Node3D
	var is_player: bool = false
	var racer_name: String = ""
	var s: float = 0.0        # metres driven from the start line; negative = behind it on the grid
	var d: float = 0.0        # metres across the road, + = left
	var speed: float = 0.0
	var lat_vel: float = 0.0
	var accel: float = 0.0    # last step's acceleration, for the body and the brake lights
	var steer: float = 0.0
	var slip: float = 0.0
	var skill: float = 1.0
	var charge: float = 1.0   # the rivals' own boost tank
	var boosting: bool = false
	var boost_wait: float = 0.0
	var lane: float = 0.0     # where the rival wants to be across the road
	var lane_t: float = 0.0
	var wander: float = 0.0
	var spin: float = 0.0     # seconds of oil slide left
	var hit_t: float = 0.0
	var look: float = 0.0
	var checkpoint: int = 0
	var lap_start: float = 0.0
	var best_lap: float = 0.0
	var finished: bool = false
	var finish_time: float = 0.0
	var park_s: float = 0.0
	var park_d: float = 0.0
	var hd: Vector2 = Vector2.ZERO # which way the kart points in the world (x, z); the Nomad steers this directly
	var along: float = 1.0    # share of the speed that runs down the road (1 = pointing straight along it, below 0 = facing backwards)
	var steer_in: float = 0.0 # the Nomad's steering wheel, eased

@export_group("Kart Race")
## Rivals on the grid beside the Space Nomad (7 = eight karts in the race).
@export_range(1, 8) var opponent_racer_count: int = 7
## Top speed (m/s) on the straights without boost, for the Nomad and the rivals.
@export var kart_base_speed: float = 34.0
## Top speed (m/s) while boosting.
@export var kart_boost_speed: float = 44.0
## +/- fraction of random pace per rival, re-rolled every race (0 = all equally quick).
@export_range(0.0, 0.3, 0.005) var rival_skill_variance: float = 0.05
@export_range(1, 12) var laps_to_win: int = 3
## Data Chips ("credits") paid for the Nomad's finishing place.
@export var kart_first_place_chips: int = 60
@export var kart_second_place_chips: int = 40
@export var kart_third_place_chips: int = 20
## 4th place and lower.
@export var kart_other_place_chips: int = 0
@export_group("Obstacles")
## 1 = the six base obstacles, 2 = twice as many (twelve), 0 = a clear road.
@export_range(0.0, 4.0, 0.25) var obstacle_count_multiplier: float = 2.0
## Speed a kart keeps after running into a tyre bale (0.62 = loses 38%).
@export_range(0.1, 1.0, 0.01) var bale_speed_keep: float = 0.62
## Seconds an oil slick takes the steering away.
@export var oil_spin_seconds: float = 0.7
@export_group("Driving")
@export var player_accel: float = 17.0
@export var player_brake: float = 36.0
@export var player_coast_drag: float = 5.0
## Fastest the kart can turn (radians per second), reached from `player_turn_full_speed` m/s up.
@export var player_turn_rate: float = 2.3
@export var player_turn_full_speed: float = 7.0
## Tyre grip (m/s2 sideways): the faster the kart goes, the wider the tightest turn it can make. Banked bends add grip.
@export var player_grip: float = 14.0
## How quickly the steering follows A / D (1 / seconds to full lock).
@export var player_steer_response: float = 7.0
## Speed lost per second in a turn taken at the limit of the tyres.
@export var player_corner_scrub: float = 3.5
## Top speed in reverse (hold S / Down when stopped).
@export var player_reverse_speed: float = 8.0
## Radians per second a scraped barrier turns the kart's nose back along the road. 0 = no help at all (track assist off).
@export var wall_glance_turn: float = 0.0
## OVER CHARGE used per second of boost, before `boost_overcharge_cost_mult`.
@export var boost_drain_rate: float = 28.0
## Multiplies the OVER CHARGE cost of boosting (3 = boost uses three times as much).
@export var boost_overcharge_cost_mult: float = 3.0
## Speed lost per second while scraping a barrier.
@export var wall_scrub: float = 16.0
@export_group("Rivals")
@export var rival_accel: float = 16.5
## How much a rival far behind the Nomad speeds up, and one far ahead eases off (0.08 = 8%).
@export_range(0.0, 0.4, 0.01) var rubber_band: float = 0.08
## Gap (m) at which the full rubber band applies.
@export var rubber_band_gap: float = 90.0
## Pace of every rival for as long as the Space Nomad is in 1st place (2 = double speed). Back to normal the moment the Nomad is passed.
@export var rival_first_place_speed_mult: float = 2.0
## How fast the rivals swing between normal and first-place pace (multiplier units per second).
@export var rival_speed_change_rate: float = 4.0
@export_group("Start / Result")
@export var pre_countdown_delay: float = 1.5
@export_range(1, 9) var countdown_seconds: int = 3
@export var go_text_seconds: float = 0.9
## Seconds the results show before the Space Nomad climbs out (Enter skips).
@export var result_hold_seconds: float = 6.0
@export_group("Camera")
@export var chase_distance: float = 6.6
@export var chase_height: float = 2.9
## How much of the train's wobble reaches the kart camera.
@export_range(0.0, 3.0, 0.05) var kart_camera_wobble: float = 1.0
## Strength of the drawn ink outlines (0 = off).
@export_range(0.0, 1.0, 0.05) var ink_outline_strength: float = 0.8
@export_group("Surface Detail")
## Material / lighting pass from surface_detail_kit.gd (visual only). Master switch.
@export var surface_detail_enabled: bool = true
## 0 = off, 1 = low, 2 = high.
@export_range(0, 2) var detail_quality_tier: int = 2
@export var noise_scale: float = 1.0
@export_range(1, 6) var noise_octaves: int = 4
@export var noise_seed: int = 1337
@export_range(0.0, 1.0, 0.01) var albedo_variation_strength: float = 0.25
@export var normal_bump_strength: float = 1.0
@export_range(0.0, 1.0, 0.01) var roughness_base: float = 0.6
@export_range(0.0, 1.0, 0.01) var roughness_variation: float = 0.25
## Clear-coat roughness of the kart bodywork (the gloss shader).
@export_range(0.0, 1.0, 0.01) var kart_paint_roughness: float = 0.3
@export_range(0.0, 1.0, 0.01) var ao_texture_strength: float = 0.6
@export var ssao_enabled: bool = true
@export var ssao_radius: float = 1.2
## The circuit's own SSAO was 2.0, kept here.
@export var ssao_intensity: float = 2.0
@export var sun_shadow_enabled: bool = true
## The circuit's own shadow reach was 130 m, kept here.
@export var shadow_max_distance: float = 130.0
@export var shadow_blur: float = 1.5
@export var sun_angular_distance: float = 0.6
@export_range(1, 4) var shadow_split_count: int = 4
## The circuit has no water or puddles, so these only matter if a pond is added later.
@export var caustics_enabled: bool = true
@export var caustics_speed: float = 0.15
@export var caustics_strength: float = 0.5
@export var caustics_scale: float = 1.0
@export var rim_enabled: bool = true
@export var rim_power: float = 3.0
@export_range(0.0, 1.0, 0.01) var rim_strength: float = 0.6
@export var emission_energy_scale: float = 1.5
@export var glow_enabled: bool = true
@export var glow_intensity: float = 0.8
@export var glow_bloom: float = 0.15
@export var glow_hdr_threshold: float = 1.0
@export var tonemap_aces_enabled: bool = true
## Multiplier on the circuit's own exposure (1.2), so 1.0 keeps the grade it already had.
@export var tonemap_exposure: float = 1.0
@export var tonemap_white: float = 6.0
@export var sss_enabled: bool = true
@export_range(0.0, 1.0, 0.01) var sss_strength: float = 0.35
@export_range(0.0, 1.0, 0.01) var sss_transmittance_boost: float = 0.25
@export_range(0.0, 1.0, 0.01) var horse_coat_dapple_strength: float = 0.3
@export_range(0.0, 1.0, 0.01) var track_rut_depth: float = 0.6
## How much of the kart bodywork is scuffed (duller, paler patches).
@export_range(0.0, 1.0, 0.01) var kart_scuff_amount: float = 0.4
@export_group("Testing")
## When true the player's kart is driven by the AI on rails (headless tests); player_autopilot_speed_scale multiplies its pace.
@export var autopilot_player: bool = false
@export var player_autopilot_speed_scale: float = 1.0
## When true a test driver works the Nomad's real controls (gas, brake, free steering) instead of the keyboard.
@export var test_driver: bool = false
## Fraction of the rivals' cornering speed the test driver aims for.
@export var test_driver_pace: float = 1.0

var phase: Phase = Phase.COUNTDOWN
var track: KartTrack
var circuit: KartWorld
var racers: Array[Racer] = []
var order: Array[Racer] = []
var player_racer: Racer
var race_time: float = 0.0
var final_place: int = 0
var chips_won: int = 0
var result_age: float = 0.0
var pre_delay_left: float = 0.0
var countdown_left: float = 0.0
var go_left: float = 0.0
var driving: bool = false
var chase_cam: Camera3D
var lap_label: Label
var pos_label: Label
var of_label: Label
var countdown_label: Label
var result_root: Control
var result_title: Label
var result_sub: Label
var result_rows: Array = []
var _rng := RandomNumberGenerator.new()
var _arm: Node3D
var _cam_look: Vector3
var _cam_pos: Vector3
var _cam_yaw: float = 0.0
var _cheer: float = 0.2
var _shown_place: int = 0
var _tower_t: float = 0.0
var _leaving: bool = false
var hazards: Array = []      # [s, d, kind] actually on the road this race
var rival_rush: float = 1.0  # current pace multiplier of the rivals (rival_first_place_speed_mult while the Nomad leads)
var _cam_dir := Vector2.ZERO
var _wrong_way: bool = false
var _kit = null  ## DetailKit (surface_detail_kit.gd)

func _init() -> void:
	car_element = "Fire"
	car_display_name = "ENTERING: KART CAR"
	player_start = KartWorld.FOOT_SPOT

func _init_theme() -> void:
	car_title = "KART CAR"
	accent = Color(2.4, 0.62, 0.22)
	hit_text_color = Color(1.0, 0.8, 0.3)
	has_ceiling = false
	_kit = DetailKit.new()
	_kit.configure_from(self)
	KartWorld.Mats.set_kit(_kit)
	track = KartTrack.new()
	_plan_hazards()

func _start_prompt() -> String:
	return "W GAS // S BRAKE // A D STEER // SHIFT BOOST"

func _counter_text() -> String:
	return _helper("EXIT LOCKED // FINISH THE RACE", "EXIT LOCKED")

# ---------------------------------------------------------------- world

func _build_environment() -> void:
	super._build_environment()
	var env: Environment
	var sun: DirectionalLight3D
	for c in get_children():
		if c is WorldEnvironment:
			env = (c as WorldEnvironment).environment
		elif c is DirectionalLight3D:
			sun = c as DirectionalLight3D
	if env != null:
		KartWorld.dress_environment(env, sun)
		if _kit != null:
			_kit.tune_environment(env, sun)

func _build_world() -> void:
	circuit = KartWorld.new(track, world_root, project_font)
	circuit.build()
	_build_hazards()

## The base obstacles first, then extras dropped one at a time into the middle of the widest empty stretch of road.
func _plan_hazards() -> void:
	hazards.clear()
	var want := int(round(HAZARDS.size() * obstacle_count_multiplier))
	for k in mini(want, HAZARDS.size()):
		hazards.append((HAZARDS[k] as Array).duplicate())
	var extra := 0
	while hazards.size() < want:
		var marks: Array[float] = [HAZARD_CLEAR_AFTER_START, track.length - HAZARD_CLEAR_BEFORE_START]
		for h: Array in hazards:
			marks.append(float(h[0]))
		marks.sort()
		var at := 0.0
		var widest := 0.0
		for k in marks.size() - 1:
			if marks[k + 1] - marks[k] > widest:
				widest = marks[k + 1] - marks[k]
				at = (marks[k] + marks[k + 1]) * 0.5
		if widest < 24.0:
			break # the road is full
		hazards.append([at, EXTRA_HAZARD_D[extra % EXTRA_HAZARD_D.size()], EXTRA_HAZARD_KIND[extra % EXTRA_HAZARD_KIND.size()]])
		extra += 1

func _build_hazards() -> void:
	for h: Array in hazards:
		if h[2] == "bale":
			var p := KartWorld.Props.new(KartWorld.Kit.new(int(h[0])))
			for q: Vector2 in [Vector2(-0.36, 0.2), Vector2(0.36, 0.2), Vector2(0.0, -0.42)]:
				p.m.at(Vector3(q.x, 0, q.y))
				p.tyre_stack(Color(0.95, 0.62, 0.08), 3)
				p.m.pop()
			p.cone(Vector3(0.9, 0.0, 1.0), 1.15)
			p.cone(Vector3(-0.9, 0.0, 1.0), 1.15)
			var mi := MeshInstance3D.new()
			mi.name = "TyreBale"
			mi.mesh = p.m.commit("main", KartWorld.Mats.all())
			mi.transform = track.frame(h[0], h[1], 0.0)
			world_root.add_child(mi)
		else:
			var oil := MeshInstance3D.new()
			oil.name = "OilSlick"
			var kit := KartWorld.Kit.new(int(h[0]))
			kit.use("oil", Color(0.012, 0.010, 0.016))
			var ring := PackedVector3Array()
			for k in 26:
				var a := TAU * k / 26.0
				var r := 1.0 + 0.16 * sin(a * 3.0 + float(h[0])) + 0.09 * sin(a * 7.0)
				ring.append(Vector3(cos(a) * 1.25 * r, 0.0, sin(a) * 2.2 * r))
			for k in 26:
				kit.tri(Vector3.ZERO, ring[(k + 1) % 26], ring[k])
			var om := StandardMaterial3D.new()
			om.vertex_color_use_as_albedo = true
			om.roughness = 0.04
			om.metallic = 0.5
			om.metallic_specular = 0.9
			om.rim_enabled = true
			om.rim = 0.7
			om.clearcoat_enabled = true
			oil.mesh = kit.commit("main", {"oil": om})
			oil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			oil.transform = track.frame(h[0], h[1], 0.02)
			world_root.add_child(oil)

## The EXIT portal stands under its own gate at the end of the pit lane.
func _build_exit() -> void:
	super._build_exit()
	var delta := KartWorld.EXIT_POS - Vector3(0.0, 0.0, EXIT_Z + 1.2)
	var portal := get_node_or_null("ExitPortal") as Node3D
	if portal != null:
		for c in portal.get_children():
			if not c is Label3D:
				c.queue_free()
		portal.position += delta
		circuit.exit_gate(portal)
		for c in portal.get_children():
			if c is Label3D:
				var l := c as Label3D
				var is_sub := l == exit_sub_label
				l.position = Vector3(0.0, 5.92 if is_sub else 6.42, 0.3)
				l.pixel_size = 0.0046 if is_sub else 0.0064
				l.double_sided = false
	if exit_trigger != null:
		exit_trigger.position += delta
	if exit_blocker != null:
		exit_blocker.position += delta

func _hidden_chest_pos() -> Vector3:
	return Vector3(46.0, 0.0, KartWorld.PIT_Z + 25.6)

## The hidden chest tucks away in one of the garages or along the pit lane.
func _spawn_hidden_chest() -> void:
	HiddenChest.spawn(self, _hidden_chest_pos(), 0.6, Rect2(45.0, KartWorld.PIT_Z - 28.0, 13.5, 56.0))

func _add_ink(cam: Camera3D) -> void:
	if cam == null or ink_outline_strength <= 0.0:
		return
	var q := MeshInstance3D.new()
	q.name = "InkOutline"
	var qm := QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	q.mesh = qm
	var sm := ShaderMaterial.new()
	sm.shader = load("res://assets/hivemind/shaders/ink_outline.gdshader")
	sm.set_shader_parameter("strength", ink_outline_strength)
	sm.set_shader_parameter("reach", 40.0)
	sm.render_priority = -100
	q.material_override = sm
	q.extra_cull_margin = 16384.0
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position.z = -1.0
	cam.add_child(q)

# ---------------------------------------------------------------- grid

func _post_build() -> void:
	_rng.randomize()
	_build_race_ui()
	chase_cam = Camera3D.new()
	chase_cam.name = "KartCamera"
	chase_cam.fov = 70.0
	chase_cam.far = 1600.0
	add_child(chase_cam)
	_add_ink(chase_cam)
	if player != null:
		_arm = player.get_node_or_null("CameraPivot/SpringArm3D") as Node3D
		var cam := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
		if cam != null:
			cam.far = 1600.0
			_add_ink(cam)
	racers.clear()
	for i in opponent_racer_count:
		_add_racer(KartModels.RIVALS[i % KartModels.RIVALS.size()], false)
	_add_racer(KartModels.NOMAD, true)
	_begin_driving()
	_start_race()

func _add_racer(style: Dictionary, is_player: bool) -> void:
	var r := Racer.new()
	r.style = style
	r.is_player = is_player
	r.racer_name = style.name
	r.rig = KartModels.build(style, project_font, not is_player)
	r.node = r.rig.root
	world_root.add_child(r.node)
	if is_player:
		player_racer = r
		var model := player.get_node_or_null("Visual/SpacemanModel") as Node3D if player != null else null
		if model != null:
			KartModels.seat_nomad(r.rig, model.duplicate() as Node3D)
	else:
		# Name over the kart, only readable up close.
		var tag := _add_label3d(r.node, r.racer_name, Vector3(0.0, 2.05, 0.2), (style.glow as Color).lightened(0.25), 64, 0.0052)
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.outline_modulate = Color(0.03, 0.02, 0.04)
		tag.visibility_range_end = 34.0
		tag.visibility_range_end_margin = 8.0
		tag.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		r.rig.tag = tag
	racers.append(r)

# ---------------------------------------------------------------- driving on / off

## Normal movement OFF: the Nomad's own controls, physics and model are parked while the kart is driven.
func _begin_driving() -> void:
	driving = true
	_place_prompt(-128.0) # under the kart, not over it
	if player != null:
		player.global_position = KartWorld.FOOT_SPOT
		player.velocity = Vector3.ZERO
		if player.has_method("set_controls_enabled"):
			player.call("set_controls_enabled", false, false)
		player.visible = false
		player.process_mode = Node.PROCESS_MODE_DISABLED
	if chase_cam != null:
		chase_cam.make_current()

## Movement restored: the Nomad climbs out in the pit lane with full normal controls.
func _end_driving() -> void:
	driving = false
	_place_prompt(-230.0)
	phase = Phase.ON_FOOT
	if player != null:
		player.process_mode = Node.PROCESS_MODE_INHERIT
		player.visible = true
		player.global_position = KartWorld.FOOT_SPOT
		player.velocity = Vector3.ZERO
		var pivot := player.get_node_or_null("CameraPivot") as Node3D
		if pivot != null:
			pivot.rotation = Vector3(deg_to_rad(-10.0), 0.0, 0.0) # looking down the pit lane at the EXIT
		if player.has_method("set_controls_enabled"):
			player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
		var pc := player.get("player_camera") as Camera3D
		if pc == null:
			pc = player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
		if pc != null:
			pc.make_current()
	if player_racer != null and player_racer.rig.torso != null:
		player_racer.rig.torso.visible = false # the seat is empty now
	for l in [lap_label, pos_label, of_label, countdown_label]:
		if l != null:
			(l as Label).visible = false
	if result_root != null:
		result_root.visible = false
	_set_prompt("WALK INTO THE EXIT PORTAL")

func _place_prompt(top: float) -> void:
	if prompt_label != null:
		prompt_label.offset_top = top
		prompt_label.offset_bottom = top + 60.0

## Fades to black, swaps the kart for the pit lane, fades back in.
func _climb_out() -> void:
	if _leaving:
		return
	_leaving = true
	var tw := create_tween()
	tw.tween_property(entry_flash, "color", Color(0, 0, 0, 1), 0.3)
	tw.tween_callback(_end_driving)
	tw.tween_property(entry_flash, "color", Color(0, 0, 0, 0), 0.5)

# ---------------------------------------------------------------- race flow

func _start_race() -> void:
	race_time = 0.0
	result_age = 0.0
	go_left = 0.0
	final_place = 0
	pre_delay_left = pre_countdown_delay
	countdown_left = float(countdown_seconds)
	phase = Phase.COUNTDOWN
	circuit.set_start_lamps(0)
	# Rivals line up in a shuffled order, quicker karts tend to sit further up; the Nomad starts from the last slot.
	var grid: Array[Racer] = []
	for r in racers:
		if not r.is_player:
			r.skill = 1.0 + _rng.randf_range(-rival_skill_variance, rival_skill_variance)
			r.lap_start = r.skill + _rng.randf_range(-0.04, 0.04)
			grid.append(r)
	grid.sort_custom(func(a: Racer, b: Racer) -> bool: return a.lap_start > b.lap_start)
	grid.append(player_racer)
	for i in grid.size():
		var r := grid[i]
		r.s = -5.0 - float(i / 2) * 6.0 - (3.0 if i % 2 == 1 else 0.0)
		r.d = -3.0 if i % 2 == 0 else 3.0
		r.lane = r.d
		r.speed = 0.0
		r.lat_vel = 0.0
		r.charge = _rng.randf_range(0.5, 1.0)
		r.boost_wait = _rng.randf_range(0.5, 6.0)
		r.wander = _rng.randf_range(-0.6, 0.6)
		r.finished = false
		r.finish_time = 0.0
		r.checkpoint = 0
		r.lap_start = 0.0
		r.best_lap = 0.0
		r.hd = track.forward(r.s)
		r.along = 1.0
		r.steer_in = 0.0
		r.spin = 0.0
	rival_rush = 1.0
	_wrong_way = false
	order = grid.duplicate()
	_shown_place = grid.size()
	for l in [lap_label, pos_label, of_label]:
		(l as Label).visible = true
	countdown_label.text = ""
	countdown_label.visible = true
	_set_prompt(_start_prompt())
	_update_nodes(0.0)
	_snap_camera()
	_update_hud()

func _process_car(delta: float) -> void:
	var dt := minf(delta, 0.1)
	match phase:
		Phase.COUNTDOWN:
			_tick_countdown(dt)
		Phase.RACING:
			race_time += dt
			if go_left > 0.0:
				go_left -= dt
				if go_left <= 0.0:
					countdown_label.visible = false
					_set_prompt("")
			_run_race(dt)
			_check_wrong_way()
		Phase.RESULT:
			race_time += dt
			result_age += dt
			_run_race(dt)
			_fill_results()
			if not _leaving and (result_age >= result_hold_seconds or (result_age > 1.0 and (Input.is_key_pressed(KEY_ENTER) or Input.is_key_pressed(KEY_KP_ENTER)))):
				_climb_out()
		Phase.ON_FOOT:
			race_time += dt
			_run_race(dt)
	_update_nodes(dt)
	if driving:
		PlayerOvercharge.apply_regen_multiplier(0.45, 0.5) # the kart's turbo refills slower than tired legs
		_update_camera(dt)
		_update_hud()
	_cheer = move_toward(_cheer, 0.9 if phase == Phase.RESULT else (0.45 if phase == Phase.RACING else 0.2), dt * 0.5)
	circuit.animate(pulse_time, _cheer)
	_tower_t -= dt
	if _tower_t <= 0.0:
		_tower_t = 0.5
		var names := PackedStringArray()
		var cols := PackedColorArray()
		for r in order:
			names.append(r.racer_name)
			cols.append((r.style.glow as Color).lightened(0.2))
		circuit.set_tower(names, cols)

func _check_wrong_way() -> void:
	var wrong := _free(player_racer) and player_racer.along < -0.3 and absf(player_racer.speed) > 2.0
	if wrong == _wrong_way or go_left > 0.0:
		return
	_wrong_way = wrong
	_set_key_prompt("WRONG WAY" if wrong else "")

func _tick_countdown(dt: float) -> void:
	if pre_delay_left > 0.0:
		pre_delay_left -= dt
		return
	countdown_left -= dt
	if countdown_left > 0.0:
		countdown_label.text = str(ceili(countdown_left))
		var t := 1.0 - countdown_left / maxf(float(countdown_seconds), 0.1)
		circuit.set_start_lamps(clampi(int(t * 5.0) + 1, 1, 5))
		var f := fposmod(countdown_left, 1.0)
		countdown_label.pivot_offset = countdown_label.size * 0.5
		countdown_label.scale = Vector2.ONE * (1.0 + 0.35 * pow(f, 4.0))
	else:
		countdown_label.text = "GO!"
		countdown_label.scale = Vector2.ONE
		circuit.set_start_lamps(5, true)
		go_left = go_text_seconds
		phase = Phase.RACING

# ---------------------------------------------------------------- simulation

func _run_race(dt: float) -> void:
	var left := dt
	while left > 0.0001: # small steps, so a slow frame cannot push karts through each other
		var h := minf(left, 1.0 / 60.0)
		_step_race(h)
		left -= h

## True while this kart is steered freely (the Nomad, racing, not on the rails autopilot).
func _free(r: Racer) -> bool:
	return r != null and r.is_player and not r.finished and not autopilot_player

## Speed down the road, whichever way the kart points.
func _road_speed(r: Racer) -> float:
	return r.speed * r.along

## Speed across the road (+ = left).
func _side_speed(r: Racer) -> float:
	if _free(r):
		var f := track.forward(r.s)
		return r.lat_vel + r.speed * r.hd.dot(Vector2(f.y, -f.x))
	return r.lat_vel

func _step_race(h: float) -> void:
	# The rivals double their pace for as long as the Nomad holds 1st place.
	var leading := phase == Phase.RACING and not player_racer.finished and not order.is_empty() and order[0] == player_racer and player_racer.s > 0.0
	rival_rush = move_toward(rival_rush, maxf(rival_first_place_speed_mult, 0.1) if leading else 1.0, rival_speed_change_rate * h)
	for r in racers:
		var v0 := r.speed
		if r.finished:
			if r.is_player and r.along != 1.0: # the flag is out: the kart rolls on along the road by itself
				var f := track.forward(r.s)
				r.lat_vel += r.speed * r.hd.dot(Vector2(f.y, -f.x))
				r.speed *= maxf(r.along, 0.0)
				r.along = 1.0
			_cool_down(r, h)
		elif r.is_player and not autopilot_player:
			if test_driver:
				_test_drive(r, h)
			else:
				_player_control(r, h)
		else:
			_ai_control(r, h)
		_advance(r, h)
		r.accel = lerpf(r.accel, (r.speed - v0) / h, 1.0 - exp(-14.0 * h))
	_resolve_contacts()
	for r in racers:
		_track_progress(r)
	order.sort_custom(_ahead)

## Checkpoints and laps. Karts cannot skip any part of the road, so passing them in order is just a matter of distance.
func _track_progress(r: Racer) -> void:
	var cp := int(floor(r.s / track.length * CHECKPOINTS))
	if cp <= r.checkpoint and not (cp == 0 and r.checkpoint == 0):
		return
	if r.s < 0.0 or r.finished:
		return
	if cp / CHECKPOINTS > r.checkpoint / CHECKPOINTS:
		var lap_time := race_time - r.lap_start
		r.best_lap = lap_time if r.best_lap <= 0.0 else minf(r.best_lap, lap_time)
		r.lap_start = race_time
		if r.is_player and lap_of(r) == laps_to_win and laps_to_win > 1 and r.s < laps_to_win * track.length:
			_show_banner("FINAL LAP")
	r.checkpoint = cp
	if r.s >= float(laps_to_win) * track.length:
		r.finished = true
		r.boosting = false
		r.finish_time = race_time - (r.s - laps_to_win * track.length) / maxf(r.speed, 1.0)
		var k := 0
		for o in racers:
			if o.finished and o != r:
				k += 1
		r.park_s = laps_to_win * track.length + 90.0 - k * 5.5
		r.park_d = -5.3
		if r.is_player:
			order.sort_custom(_ahead)
			_on_player_finished()

static func _ahead(a: Racer, b: Racer) -> bool:
	if a.finished and b.finished:
		return a.finish_time < b.finish_time
	if a.finished != b.finished:
		return a.finished
	return a.s > b.s

## Grip used up by the bend at this speed: above 1 the kart washes wide.
func _corner_load(r: Racer, grip: float) -> float:
	var k := track.curvature(r.s)
	return r.speed * r.speed * absf(k) / (grip * (1.0 + 2.0 * absf(track.bank_at(r.s))))

func _player_control(r: Racer, h: float) -> void:
	var gas := Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	var brake := Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	var left := Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	var right := Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	_drive_player(r, h, gas, brake, (1.0 if left else 0.0) - (1.0 if right else 0.0), Input.is_key_pressed(KEY_SHIFT))

## The Nomad's kart, steered freely: A / D turn the kart itself (`hd`), W / S work the speed. Nothing here looks at where the road goes.
func _drive_player(r: Racer, h: float, gas: bool, brake: bool, steer: float, boost: bool) -> void:
	r.boosting = boost and gas and not brake and r.speed > 4.0 and r.spin <= 0.0 and PlayerOvercharge.can_boost()
	if r.boosting:
		PlayerOvercharge.drain(boost_drain_rate * boost_overcharge_cost_mult * h)
	var top := kart_boost_speed if r.boosting else kart_base_speed
	if brake:
		if r.speed > 0.3:
			r.speed = move_toward(r.speed, 0.0, player_brake * h)
		else: # stopped: back up
			r.speed = move_toward(r.speed, -player_reverse_speed, player_accel * 0.6 * h)
	elif gas:
		if r.speed < 0.0:
			r.speed = move_toward(r.speed, 0.0, player_brake * h)
		elif r.speed < top:
			r.speed = minf(r.speed + _thrust(player_accel, r.speed, top, r.boosting) * h, top)
		else:
			r.speed = move_toward(r.speed, top, 9.0 * h)
	else:
		r.speed = move_toward(r.speed, 0.0, player_coast_drag * h)
	# Steering: full lock turns the kart at player_turn_rate, or as tight as the tyres hold at this speed.
	r.steer_in = move_toward(r.steer_in, clampf(steer, -1.0, 1.0), player_steer_response * h)
	var v := absf(r.speed)
	var grip := player_grip * (1.0 + 2.0 * absf(track.bank_at(r.s)))
	var by_grip := grip / maxf(v, 0.1)
	var rate := r.steer_in * minf(player_turn_rate * clampf(v / maxf(player_turn_full_speed, 0.1), 0.0, 1.0), by_grip)
	var load_ := absf(rate) * v / grip # 1 = the tyres are at their limit
	if r.speed < 0.0:
		rate = -rate
	if load_ > 0.5 and r.speed > 0.0:
		r.speed = maxf(r.speed - player_corner_scrub * load_ * load_ * h, 0.0)
	if r.spin > 0.0: # on oil: the wheel barely answers and the tail swings
		r.spin -= h
		rate = rate * 0.25 + sin(race_time * 9.0) * 1.3 * clampf(v / 12.0, 0.0, 1.0)
	r.hd = r.hd.rotated(-rate * h).normalized() # + = left, and left is a negative turn in (x, z)
	r.along = r.hd.dot(track.forward(r.s))
	r.lat_vel = move_toward(r.lat_vel, 0.0, 14.0 * h) # knocks from karts, bales and barriers die away
	r.steer = r.steer_in
	r.slip = maxf(clampf((load_ - 0.82) / 0.18, 0.0, 1.0) * clampf((v - 12.0) / 8.0, 0.0, 1.0) * 1.4, 1.0 if r.spin > 0.0 else 0.0)
	r.look = 0.0

## Test driver: works the same controls a person would (gas, brake, steering wheel), aiming at the racing line a little way ahead.
func _test_drive(r: Racer, h: float) -> void:
	var ahead := r.s + 7.0 + maxf(r.speed, 0.0) * 0.45
	var lane := clampf(track.line_at(ahead), -5.0, 5.0)
	for z: Array in hazards: # steer round what is on the road
		var g := fposmod(float(z[0]) - r.s, track.length)
		if g < 12.0 + r.speed * 0.8 and absf(lane - float(z[1])) < 2.6:
			lane = float(z[1]) + (2.9 if float(z[1]) < 0.0 else -2.9)
	var aim := track.point(ahead, lane)
	var here := track.point(r.s, r.d)
	var to := Vector2(aim.x - here.x, aim.z - here.z).normalized()
	var turn := -r.hd.angle_to(to) # + = the aim point is to the left
	var limit := track.limit_at(r.s + r.speed * 0.05) * test_driver_pace
	_drive_player(r, h, r.speed < limit, r.speed > limit + 1.5, clampf(turn * 3.2, -1.0, 1.0), false)

func _thrust(power: float, v: float, top: float, boosted: bool) -> float:
	return power * (1.5 if boosted else 1.0) * clampf(1.15 - 0.85 * v / maxf(top, 1.0), 0.15, 1.0)

## A rival: follows the racing line, brakes for what is coming, picks the lane that costs least, and spends its boost to pass or catch up.
func _ai_control(r: Racer, h: float) -> void:
	var st := r.style
	var nerve: float = st.nerve
	var pace := r.skill
	if r.is_player:
		pace = player_autopilot_speed_scale
	else:
		var gap := player_racer.s - r.s # + = the Nomad is ahead
		if not player_racer.finished:
			pace *= 1.0 + rubber_band * clampf(gap / maxf(rubber_band_gap, 1.0), -1.0, 1.0)
		pace *= rival_rush # double speed while the Nomad leads
	var here := r.s + r.speed * 0.05
	var corner := track.limit_at(here) * (0.945 + 0.05 * nerve) * pace
	# Boost: on the way out of bends and down the straights, when there is somebody to catch or a place to hold.
	r.boost_wait -= h
	var clear := track.limit_at(r.s + 14.0) > kart_base_speed * 0.98 and track.limit_at(r.s + 40.0) > kart_base_speed * 0.9
	if r.boosting:
		r.charge -= 0.30 * h
		if r.charge <= 0.02 or not clear:
			r.boosting = false
			r.boost_wait = lerpf(4.5, 1.2, float(st.punch)) * _rng.randf_range(0.7, 1.4)
	else:
		r.charge = minf(r.charge + 0.085 * h, 1.0)
		if clear and r.boost_wait <= 0.0 and r.charge > 0.3 and r.spin <= 0.0 and r.speed > 8.0:
			var prey := _nearest(r, 1.0, 30.0)
			var chaser := _nearest(r, -1.0, 9.0)
			var late := r.s > (laps_to_win - 1) * track.length
			r.boosting = prey != null or chaser != null or late or (player_racer.s > r.s + 12.0 and not r.is_player) or r.charge > 0.95
			if not r.boosting:
				r.boost_wait = 0.4
	var top := (kart_boost_speed if r.boosting else kart_base_speed) * pace
	# Lane choice, a few times a second.
	r.lane_t -= h
	if r.lane_t <= 0.0:
		r.lane_t = _rng.randf_range(0.10, 0.18)
		r.lane = _pick_lane(r)
	var want := minf(top, corner)
	var ahead := _blocker(r)
	if ahead != null:
		var room := ahead.s - r.s
		room = fposmod(room, track.length) - KART_LENGTH
		want = minf(want, maxf(_road_speed(ahead), 0.0) + maxf(room - 0.6, -0.5) * 2.2)
	if r.hit_t > 0.0:
		r.hit_t -= h
	if r.spin > 0.0:
		r.spin -= h
		want = minf(want, r.speed)
	if want > r.speed:
		r.speed = minf(r.speed + _thrust(rival_accel * pace, r.speed, maxf(top, r.speed + 1.0), r.boosting) * h, want)
	else:
		r.speed = move_toward(r.speed, want, (22.0 + 6.0 * nerve) * maxf(pace * pace, 1.0) * h)
	var reach := clampf(r.speed / 9.0, 0.0, 1.0)
	var target_vel := clampf((r.lane - r.d) * 2.6, -7.5, 7.5) * reach
	if r.spin > 0.0:
		target_vel = sin(race_time * 9.0 + r.wander * 9.0) * 3.0
	var old := r.lat_vel
	r.lat_vel = move_toward(r.lat_vel, target_vel, 30.0 * h)
	var turn := track.curvature(r.s) * 14.0 + (r.lat_vel - old) / h * 0.012 + r.lat_vel * 0.05
	r.steer = lerpf(r.steer, clampf(turn, -1.0, 1.0), 1.0 - exp(-9.0 * h))
	r.slip = maxf(clampf(_corner_load(r, 12.0 * maxf(pace * pace, 1.0)) - 1.12, 0.0, 1.0) * 1.5, 1.0 if r.spin > 0.0 else 0.0)
	# Glance at whoever is alongside.
	var side := 0.0
	for o in racers:
		if o != r and absf(_gap(r, o)) < 3.5 and absf(o.d - r.d) < 4.0:
			side = signf(o.d - r.d)
	r.look = lerpf(r.look, side * 0.75, 1.0 - exp(-5.0 * h))

## Signed distance from a to b along the lap, the short way round (+ = b is ahead), lapped karts included.
func _gap(a: Racer, b: Racer) -> float:
	var g := fposmod(b.s - a.s, track.length)
	return g - track.length if g > track.length * 0.5 else g

func _nearest(r: Racer, way: float, reach: float) -> Racer:
	var best: Racer = null
	var bg := reach
	for o in racers:
		if o == r or o.finished:
			continue
		var g := _gap(r, o) * way
		if g > 0.0 and g < bg:
			bg = g
			best = o
	return best

## The kart this one would run into next if it kept its lane.
func _blocker(r: Racer) -> Racer:
	var best: Racer = null
	var bg := 9.0 + maxf(r.speed * 0.22, 0.0)
	for o in racers:
		if o == r:
			continue
		var g := _gap(r, o)
		if g > 0.0 and g < bg and absf(o.d - r.d) < KART_WIDTH + 0.1 and _road_speed(o) < r.speed + 2.0:
			bg = g
			best = o
	return best

func _pick_lane(r: Racer) -> float:
	var look := r.s + maxf(r.speed * 0.5, 4.0)
	var ideal := clampf(track.line_at(look) + r.wander, -5.6, 5.6)
	if r.s < 30.0 and race_time < 4.0: # keep to the grid column until the field has strung out
		ideal = lerpf(r.d, ideal, clampf((race_time - 1.5) / 2.5, 0.0, 1.0))
	var best := ideal
	var best_cost := INF
	var duel: float = r.style.duel
	var defend := _nearest(r, -1.0, 9.0)
	for k in 11:
		var lane := ideal if k == 10 else -5.85 + 1.3 * k
		var cost := absf(lane - ideal) * 0.55 + absf(lane - r.d) * 0.30
		for o in racers:
			if o == r:
				continue
			var g := _gap(r, o)
			var close := r.speed - _road_speed(o)
			var apart := absf(lane - o.d)
			if g > 0.0 and g < 10.0 + maxf(close, 0.0) * 1.6 + r.speed * 0.25:
				if apart < KART_WIDTH + 0.45:
					cost += 9.0 * (1.0 - apart / (KART_WIDTH + 2.4)) * clampf(1.2 - g / 34.0, 0.2, 1.0) * (1.0 if close > -3.0 else 0.3)
			if absf(g) < KART_LENGTH + 0.9: # no diving through a kart alongside
				if apart < KART_WIDTH + 0.15:
					cost += 14.0
				elif signf(lane - o.d) != signf(r.d - o.d):
					cost += 22.0
		for z: Array in hazards:
			var g := fposmod(float(z[0]) - r.s, track.length)
			if g < 30.0 + r.speed * 0.5 and absf(lane - float(z[1])) < 2.3:
				cost += 16.0 * (1.0 - absf(lane - float(z[1])) / 3.4)
		# Contest the place: cover the lane of whoever is about to come past.
		if defend != null and defend.speed > r.speed - 1.0 and absf(_gap(r, defend)) > KART_LENGTH + 0.4:
			cost += minf(absf(lane - defend.d), 3.0) * 0.45 * duel
		if cost < best_cost:
			best_cost = cost
			best = lane
	return best

## After the flag: roll on and pull up in finishing order beside the start straight.
func _cool_down(r: Racer, h: float) -> void:
	var left := maxf(r.park_s - r.s, 0.0)
	var want := minf(sqrt(2.0 * 11.0 * left), 26.0)
	if left < 0.3:
		want = 0.0
	r.boosting = false
	r.speed = move_toward(r.speed, want, (14.0 if want > r.speed else 24.0) * h)
	var lane := r.park_d if left < 42.0 else track.line_at(r.s + 10.0)
	r.lat_vel = move_toward(r.lat_vel, clampf((lane - r.d) * 1.6, -5.0, 5.0) * clampf(r.speed / 9.0, 0.0, 1.0), 20.0 * h)
	r.steer = lerpf(r.steer, clampf(r.lat_vel * 0.12, -1.0, 1.0), 1.0 - exp(-8.0 * h))
	r.slip = 0.0

func _advance(r: Racer, h: float) -> void:
	var free := _free(r)
	var side_v := _side_speed(r)
	r.d += side_v * h
	if absf(r.d) > ROAD_LIMIT:
		var side := signf(r.d)
		r.d = ROAD_LIMIT * side
		if side_v * side > 0.0:
			var push := absf(side_v)
			# Scraping costs speed; a kart driven nose-first into the barrier stops against it.
			var floor_v := minf(r.speed, 7.0 * (maxf(r.along, 0.0) if free else 1.0))
			if r.speed > 0.0:
				r.speed = maxf(r.speed - wall_scrub * clampf(push / 5.0, 0.35, 1.5) * h, floor_v)
			else:
				r.speed = move_toward(r.speed, 0.0, wall_scrub * h)
			if push > 6.0 and r.hit_t <= 0.0: # a real knock bounces the kart back
				r.lat_vel = -side * 3.0
				r.speed *= 0.92
				r.hit_t = 0.4
			elif r.lat_vel * side > 0.0:
				r.lat_vel = 0.0
			if free and wall_glance_turn > 0.0:
				var f := track.forward(r.s)
				r.hd = r.hd.rotated(clampf(r.hd.angle_to(f), -wall_glance_turn * h, wall_glance_turn * h)).normalized()
	if r.is_player and r.hit_t > 0.0:
		r.hit_t -= h
	# Inside of a bend = shorter way round.
	var rate := 1.0 / clampf(1.0 - track.curvature(r.s) * r.d, 0.6, 1.5)
	var s0 := r.s
	r.s += _road_speed(r) * rate * h
	if free:
		r.along = r.hd.dot(track.forward(r.s))
	for z: Array in hazards:
		var zs: float = z[0]
		var a := fposmod(s0 - zs + 60.0, track.length) - 60.0
		var b := fposmod(r.s - zs + 60.0, track.length) - 60.0
		if z[2] == "oil":
			if b > -2.2 and b < 2.2 and absf(r.d - float(z[1])) < 1.7 and r.spin <= 0.0 and absf(r.speed) > 10.0:
				r.spin = oil_spin_seconds
				r.boosting = false
		elif a < -1.9 and b >= -1.9 or (b > -1.9 and b < 1.6):
			var off := r.d - float(z[1])
			if absf(off) < KART_WIDTH * 0.5 + 0.75:
				if a < -1.9:
					r.speed *= bale_speed_keep
					r.hit_t = 0.4
				r.lat_vel = (1.0 if off >= 0.0 else -1.0) * 6.0

func _resolve_contacts() -> void:
	for i in racers.size():
		for j in range(i + 1, racers.size()):
			var a := racers[i]
			var b := racers[j]
			var g := _gap(a, b)
			var x := b.d - a.d
			var os := KART_LENGTH - absf(g)
			var ox := KART_WIDTH - absf(x)
			if os <= 0.0 or ox <= 0.0:
				continue
			if os / KART_LENGTH < ox / KART_WIDTH: # nose to tail: the one behind gives way, the one in front gets a nudge
				var front := b if g > 0.0 else a
				var rear := a if g > 0.0 else b
				var front_v := _road_speed(front)
				var dv := _road_speed(rear) - front_v
				rear.s -= os
				if dv > 0.0:
					if rear.along >= 0.999:
						rear.speed = maxf(front_v - 0.4, 0.0)
					elif rear.along > 0.2: # the Nomad at an angle: only the part of the speed that runs into the kart ahead is lost
						rear.speed = minf(rear.speed, maxf(front_v - 0.4, 0.0) / rear.along)
					if front.along > 0.2:
						front.speed += minf(dv * 0.25, 2.0)
			else: # wheel to wheel: both are pushed off their lane
				var side := signf(x) if x != 0.0 else 1.0
				a.d -= side * ox * 0.5
				b.d += side * ox * 0.5
				var rel := (_side_speed(a) - _side_speed(b)) * side
				if rel > 0.0:
					a.lat_vel -= side * rel * 0.75
					b.lat_vel += side * rel * 0.75
			a.d = clampf(a.d, -ROAD_LIMIT, ROAD_LIMIT)
			b.d = clampf(b.d, -ROAD_LIMIT, ROAD_LIMIT)

func place_of(r: Racer) -> int:
	return order.find(r) + 1

func lap_of(r: Racer) -> int:
	return clampi(int(floor(r.s / track.length)) + 1, 1, laps_to_win)

static func ordinal(n: int) -> String:
	var suffix := "TH"
	if n % 100 < 11 or n % 100 > 13:
		match n % 10:
			1: suffix = "ST"
			2: suffix = "ND"
			3: suffix = "RD"
	return "%d%s" % [n, suffix]

## Data Chips for a finishing place.
func chips_for_place(place: int) -> int:
	match place:
		1: return maxi(kart_first_place_chips, 0)
		2: return maxi(kart_second_place_chips, 0)
		3: return maxi(kart_third_place_chips, 0)
	return maxi(kart_other_place_chips, 0)

func _on_player_finished() -> void:
	phase = Phase.RESULT
	result_age = 0.0
	final_place = place_of(player_racer)
	chips_won = chips_for_place(final_place)
	if chips_won > 0:
		DataChips.add(chips_won)
	_wrong_way = false
	_unlock_exit()
	if banner_tween != null and banner_tween.is_valid():
		banner_tween.kill()
	banner_label.modulate.a = 0.0 # the results say it
	countdown_label.visible = false
	result_title.text = "%s PLACE%s" % [ordinal(final_place), " // YOU WIN" if final_place == 1 else (" // PODIUM" if final_place <= 3 else "")]
	result_sub.text = ("+%d DATA CHIPS // EXIT UNLOCKED" % chips_won) if chips_won > 0 else "NO DATA CHIPS // EXIT UNLOCKED"
	_fill_results()
	result_root.modulate.a = 0.0
	result_root.visible = true
	create_tween().tween_property(result_root, "modulate:a", 1.0, 0.35)
	_set_prompt("")

# ---------------------------------------------------------------- scene sync / camera / HUD

func on_curb(r: Racer) -> float:
	if absf(r.d) < 5.9 or r.speed < 3.0:
		return 0.0
	var u := fposmod(r.s, track.length)
	for c: Array in _curb_list():
		if signf(r.d) == float(c[2]) and fposmod(u - float(c[0]), track.length) < float(c[1]) - float(c[0]):
			return clampf(r.speed / 22.0, 0.0, 1.0)
	return 0.0

var _curbs_cache: Array = []

func _curb_list() -> Array:
	if _curbs_cache.is_empty():
		_curbs_cache = circuit.curb_spans()
	return _curbs_cache

func _update_nodes(dt: float) -> void:
	for r in racers:
		if _free(r) and r.hd != Vector2.ZERO: # the Nomad's kart sits on the road but points wherever it has been steered
			var up := track.normal(r.s)
			var fwd := Vector3(r.hd.x, 0.0, r.hd.y)
			var back := -(fwd - up * fwd.dot(up)).normalized()
			var x := up.cross(back).normalized()
			var free_xf := Transform3D(Basis(x, up, x.cross(up).normalized()), track.point(r.s, r.d, 0.012))
			r.node.global_transform = free_xf.rotated_local(Vector3.UP, r.steer_in * clampf(r.slip, 0.0, 1.0) * 0.14)
			if dt > 0.0:
				r.rig.pose(dt, r.speed, r.steer, r.accel, 1.0 if r.boosting else 0.0, r.slip, on_curb(r), r.look, pulse_time)
			continue
		var xf := track.frame(r.s, r.d, 0.012)
		var yaw := atan2(r.lat_vel, maxf(r.speed, 4.0)) * 0.75
		if r.is_player and not r.finished:
			yaw += signf(track.curvature(r.s)) * clampf(r.slip, 0.0, 1.0) * 0.16
		if r.spin > 0.0:
			yaw += sin(race_time * 9.0) * 0.35
		r.node.global_transform = xf.rotated_local(Vector3.UP, yaw)
		if r.is_player: # on rails (autopilot, or rolling to a stop after the flag): the heading follows the kart
			var nose := -r.node.global_transform.basis.z
			r.hd = Vector2(nose.x, nose.z).normalized()
		if dt > 0.0:
			r.rig.pose(dt, r.speed, r.steer + track.curvature(r.s) * (6.0 if r.is_player else 0.0), r.accel, 1.0 if r.boosting else 0.0, r.slip, on_curb(r), r.look, pulse_time)

## Where the chase camera wants to be: [position, look at, up].
func _chase_target() -> Array:
	var r := player_racer
	var base := track.point(r.s, r.d)
	# The camera sits behind the kart itself (its own heading), not behind the direction of the road.
	var dir := Vector3(_cam_dir.x, 0.0, _cam_dir.y)
	if phase == Phase.RESULT: # swing round to the front of the kart for the results
		dir = dir.rotated(Vector3.UP, _cam_yaw)
	var ahead := base + dir * 7.0
	ahead.y = track.height(r.s + 7.0 * r.along, r.d)
	if phase == Phase.RESULT:
		ahead = base
	var boost := clampf((r.speed - kart_base_speed) / maxf(kart_boost_speed - kart_base_speed, 1.0), 0.0, 1.0)
	var pos := base - dir * (chase_distance + boost * 0.9) + Vector3.UP * chase_height
	var up := Vector3.UP.lerp(track.normal(r.s), 0.45).normalized()
	return [pos, ahead + Vector3.UP * 1.05, up]

func _snap_camera() -> void:
	if chase_cam == null or player_racer == null or not chase_cam.is_inside_tree():
		return
	_cam_yaw = 0.0
	_cam_dir = player_racer.hd if player_racer.hd != Vector2.ZERO else track.forward(player_racer.s)
	var t := _chase_target()
	_cam_pos = t[0]
	_cam_look = t[1]
	chase_cam.global_position = _cam_pos
	chase_cam.look_at(_cam_look, t[2])

func _update_camera(dt: float) -> void:
	if chase_cam == null or player_racer == null or not chase_cam.is_inside_tree():
		return
	if phase == Phase.RESULT:
		_cam_yaw = move_toward(_cam_yaw, 2.5, dt * 0.75)
	# Follow in the kart's own frame: position trails a little sideways, never lengthways, so speed cannot leave the camera behind.
	var r := player_racer
	if r.hd != Vector2.ZERO:
		_cam_dir = _cam_dir.slerp(r.hd, 1.0 - exp(-7.0 * dt)).normalized() if _cam_dir.dot(r.hd) > -0.999 else r.hd
	var t := _chase_target()
	var goal: Vector3 = t[0]
	var move := Vector3(r.hd.x, 0.0, r.hd.y) * r.speed * dt
	_cam_pos = (_cam_pos + move).lerp(goal, 1.0 - exp(-9.0 * dt))
	_cam_look = (_cam_look + move).lerp(t[1], 1.0 - exp(-12.0 * dt))
	if _cam_pos.distance_to(goal) > 12.0:
		_cam_pos = goal
		_cam_look = t[1]
	chase_cam.global_position = _cam_pos
	chase_cam.look_at(_cam_look, t[2])
	var rush := clampf(r.speed / maxf(kart_base_speed, 1.0), 0.0, 1.4)
	chase_cam.fov = lerpf(chase_cam.fov, 64.0 + 8.0 * rush * rush + (7.0 if r.boosting else 0.0), 1.0 - exp(-4.0 * dt))
	# The train still rocks under the race track (TrainCarWobble drives the Nomad's own camera arm).
	if _arm != null and kart_camera_wobble > 0.0:
		chase_cam.translate_object_local(_arm.position * 2.0 * kart_camera_wobble)
		chase_cam.rotate_object_local(Vector3.BACK, _arm.rotation.z * kart_camera_wobble)
		chase_cam.rotate_object_local(Vector3.RIGHT, _arm.rotation.x * kart_camera_wobble)
	var shake := on_curb(r) * 0.018 + (0.03 if r.hit_t > 0.0 else 0.0) + (0.008 if r.boosting else 0.0)
	if shake > 0.0:
		chase_cam.translate_object_local(Vector3(sin(pulse_time * 73.0), sin(pulse_time * 91.0 + 1.0), 0.0) * shake)

func _update_hud() -> void:
	if lap_label == null or player_racer == null:
		return
	var place := place_of(player_racer) if final_place == 0 else final_place
	lap_label.text = "LAP %d / %d" % [lap_of(player_racer), laps_to_win]
	pos_label.text = ordinal(place)
	of_label.text = "/ %d" % racers.size()
	if place != _shown_place:
		pos_label.pivot_offset = Vector2(0.0, pos_label.size.y * 0.5)
		pos_label.scale = Vector2.ONE * 1.22
		pos_label.modulate = Color(0.55, 1.0, 0.65) if place < _shown_place else Color(1.0, 0.55, 0.45)
		_shown_place = place
		var tw := create_tween().set_parallel()
		tw.tween_property(pos_label, "scale", Vector2.ONE, 0.25)
		tw.tween_property(pos_label, "modulate", Color.WHITE, 0.7)
	of_label.offset_left = pos_label.offset_left + pos_label.get_minimum_size().x + 14.0

func _corner_label(left: float, top: float, size: int, col: Color) -> Label:
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_TOP_LEFT)
	l.offset_left = left
	l.offset_right = left + 400.0
	l.offset_top = top
	l.offset_bottom = top + size * 1.25
	_style_label(l, size, col, Color(0.10, 0.03, 0.02))
	l.add_theme_constant_override("outline_size", maxi(size / 6, 8))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hud.add_child(l)
	return l

func _build_race_ui() -> void:
	pos_label = _corner_label(30.0, 18.0, 78, Color(1.0, 0.93, 0.80))
	of_label = _corner_label(170.0, 46.0, 38, Color(1.0, 0.72, 0.42))
	lap_label = _corner_label(32.0, 112.0, 36, Color(1.0, 0.80, 0.55))
	countdown_label = Label.new()
	countdown_label.set_anchors_preset(Control.PRESET_CENTER)
	countdown_label.offset_left = -300.0
	countdown_label.offset_right = 300.0
	countdown_label.offset_top = -220.0
	countdown_label.offset_bottom = -50.0
	_style_label(countdown_label, 150, Color(1.0, 0.95, 0.6), Color(0.35, 0.08, 0.02))
	countdown_label.add_theme_constant_override("outline_size", 20)
	hud.add_child(countdown_label)
	# Results board.
	result_root = Control.new()
	result_root.set_anchors_preset(Control.PRESET_CENTER)
	result_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_root.visible = false
	hud.add_child(result_root)
	var panel := Panel.new()
	panel.position = Vector2(-330.0, -270.0)
	panel.size = Vector2(660.0, 560.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.03, 0.07, 0.80)
	box.set_border_width_all(3)
	box.border_color = Color(1.0, 0.52, 0.2)
	box.set_corner_radius_all(10)
	panel.add_theme_stylebox_override("panel", box)
	result_root.add_child(panel)
	result_title = _board_label(Vector2(-320.0, -260.0), 640.0, 46, Color(1.0, 0.93, 0.80), HORIZONTAL_ALIGNMENT_CENTER)
	result_sub = _board_label(Vector2(-320.0, -200.0), 640.0, 24, Color(0.45, 0.95, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	result_rows.clear()
	for k in opponent_racer_count + 1:
		var y := -154.0 + k * 47.0
		result_rows.append([
			_board_label(Vector2(-300.0, y), 80.0, 28, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT),
			_board_label(Vector2(-205.0, y), 250.0, 28, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT),
			_board_label(Vector2(60.0, y), 235.0, 28, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT),
		])

func _board_label(pos: Vector2, w: float, size: int, col: Color, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = Vector2(w, size * 1.4)
	_style_label(l, size, col, Color(0.05, 0.02, 0.04))
	l.horizontal_alignment = align
	result_root.add_child(l)
	return l

func _fill_results() -> void:
	for k in result_rows.size():
		var row: Array = result_rows[k]
		if k >= order.size():
			continue
		var r := order[k]
		var col: Color = (r.style.glow as Color).lightened(0.35)
		if r.is_player:
			col = Color(0.45, 1.0, 1.0)
		(row[0] as Label).text = ordinal(k + 1)
		(row[1] as Label).text = r.racer_name
		(row[2] as Label).text = "%d:%05.2f" % [int(r.finish_time) / 60, fmod(r.finish_time, 60.0)] if r.finished else "ON TRACK"
		for l: Label in row:
			l.add_theme_color_override("font_color", col)
