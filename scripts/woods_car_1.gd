extends "res://scripts/car_base.gd"
## Woods Car (the hunting car): a big open forest valley. Eight robot animals live in it, two bears, two coyotes, two
## rabbits and two deer, each pair in its own part of the woods. The EXIT gate at the far end stays locked until all
## eight are hunted; the last one down drops the Hunting Totem (deer antlers: regain Over Charge whenever you take
## damage).
## The forest itself is built by woods_forest_builder.gd, the animals by woods_animal.gd / woods_animal_model.gd.
## The layout below is written in shares of the map (x: -1 west .. 1 east, y: 0 south .. 1 north), so the size exports
## stretch the whole valley.

const Forest := preload("res://scripts/woods_forest_builder.gd")
const Animal := preload("res://scripts/woods_animal.gd")
const Model := preload("res://scripts/woods_animal_model.gd")
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")

@export_group("Woods: Map")
@export var forest_seed: int = 20261223
## Half the width of the walkable valley (east to west), in metres.
@export var forest_half_width: float = 80.0
## South (entrance) and north (EXIT) ends of the walkable valley.
@export var forest_south_z: float = 24.0
@export var forest_north_z: float = -170.0
@export var ridge_height: float = 13.0
@export var ridge_width: float = 34.0
@export var tree_count: int = 620
@export var ridge_tree_count: int = 440
@export var young_fir_count: int = 260
@export var forest_grass_count: int = 4200
@export var fern_count: int = 1400
@export var bush_count: int = 420
@export var boulder_count: int = 110
@export var stone_count: int = 520
@export var log_count: int = 42
@export var stump_count: int = 55
@export var flower_count: int = 520
@export var mushroom_count: int = 220
## How far away grass, ferns and flowers are still drawn.
@export var undergrowth_distance: float = 75.0
## How far away whole trees are still drawn.
@export var tree_distance: float = 175.0
@export var wind_strength: float = 0.16

@export_group("Woods: Light")
@export var sun_pitch_degrees: float = -44.0
@export var sun_yaw_degrees: float = 34.0
@export var sun_energy: float = 1.3
@export var sun_color: Color = Color(1.0, 0.93, 0.78)
## Light from the open sky. Most of the forest floor is in tree shade, so this, not the sun, sets how readable it is.
@export var sky_light: float = 1.8
@export var woods_fog_density: float = 0.0085
@export var woods_fog_color: Color = Color(0.5, 0.62, 0.56)
@export var shadow_distance: float = 85.0
@export var sun_shaft_count: int = 16
@export var pollen_count: int = 90
@export var falling_leaf_count: int = 16
@export var ambient_occlusion: bool = true

@export_group("Woods: Hunt")
@export_range(0, 4) var bear_count: int = 2
@export_range(0, 4) var coyote_count: int = 2
@export_range(0, 4) var rabbit_count: int = 2
@export_range(0, 4) var deer_count: int = 2
@export var animal_scale: float = 1.0
@export var bear_hp: float = 12.0
@export var coyote_hp: float = 4.0
@export var rabbit_hp: float = 2.0
@export var deer_hp: float = 4.0
@export var bear_speed: float = 6.2
@export var coyote_speed: float = 7.4
@export var rabbit_speed: float = 9.5
@export var deer_speed: float = 10.0
@export var bear_swipe_damage: float = 14.0
@export var bear_slam_damage: float = 20.0
@export var bear_slam_radius: float = 4.4
@export var bear_slam_cooldown: float = 6.5
@export var coyote_bite_damage: float = 8.0
## Hunters come for you inside this distance, and give up when you are this far from their home.
@export var bear_aggro_radius: float = 17.0
@export var coyote_aggro_radius: float = 20.0
@export var hunter_give_up_radius: float = 42.0
## Prey look up at the notice distance and bolt at the flee distance (both shrink when you creep or come from behind).
@export var rabbit_notice_radius: float = 12.0
@export var rabbit_flee_radius: float = 7.0
@export var deer_notice_radius: float = 17.0
@export var deer_flee_radius: float = 11.0
## How far prey will run from the middle of their patch.
@export var rabbit_leash_radius: float = 19.0
@export var deer_leash_radius: float = 27.0
## Seconds prey can sprint before they overheat, and seconds they then need to cool down.
@export var prey_sprint_time: float = 5.0
@export var prey_rest_time: float = 3.0
@export var prey_stagger_time: float = 0.7
@export var prey_behind_scale: float = 0.6
@export var prey_sneak_scale: float = 0.75
@export var prey_sneak_speed: float = 2.6

@export_group("Woods: Hunting Totem")
@export var hunting_totem_id: String = "hunting_totem"
## The totem lands this far in front of you when the last animal falls.
@export var totem_drop_distance: float = 3.0
## Data Chips dropped instead when you already carry the totem (or it cannot be installed).
@export var chips_when_totem_owned: int = 12
@export var totem_antler_size: float = 0.7

@export_group("Woods: Challenge Timer")
## Seconds the player has to hunt all the animals. When it runs out the player is teleported to the EXIT door,
## CHALLENGE FAILED shows in red, the animals still standing lose interest and the door opens. 0 switches the timer off.
@export var challenge_time_limit: float = 300.0
@export var challenge_failed_text: String = "CHALLENGE FAILED"
@export var challenge_failed_color: Color = Color(1.0, 0.1, 0.08)
@export var challenge_failed_text_size: int = 64
## Seconds the red text stays on screen, and how long it then takes to fade.
@export var challenge_failed_hold: float = 3.5
@export var challenge_failed_fade: float = 1.0
## How far in front of the EXIT door the player is put down, in metres.
@export var challenge_fail_door_distance: float = 5.0
## A failed hunt gives no Hunting Totem, even if the rest of the animals are hunted afterwards.
@export var challenge_fail_forfeits_totem: bool = true
## The countdown at the top of the screen: its colour, its size, and the last seconds in which it turns red and pulses.
@export var challenge_timer_color: Color = Color(1.0, 0.9, 0.68)
@export var challenge_timer_text_size: int = 34
@export var challenge_warn_time: float = 30.0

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
## Thin volumetric haze between the trees (Forward+ only, 0 = off). Kept low so the animals and trails stay clear.
@export_range(0.0, 0.05, 0.001) var gp_haze_density: float = 0.004

var forest: RefCounted
var _left: Dictionary = {"bear": 0, "coyote": 0, "rabbit": 0, "deer": 0}
var _homes: Dictionary = {}
var _exit_pos: Vector3 = Vector3.ZERO
var _chest_pos: Vector3 = Vector3.ZERO
var _motes: CPUParticles3D
var _leaves: CPUParticles3D
var _totem_done: bool = false

func _init_theme() -> void:
	car_title = "WOODS"
	car_display_name = "WOODS CAR"
	car_element = "Earth"
	accent = Color(2.3, 1.5, 0.45)
	sky_top = Color(0.26, 0.46, 0.72)
	sky_horizon = Color(0.72, 0.8, 0.76)
	fog_color = woods_fog_color
	fog_density = woods_fog_density
	light_color = sun_color
	light_energy = sun_energy
	ambient_energy = sky_light
	has_ceiling = false

func _w(u: float, v: float) -> Vector2:
	return Vector2(u * forest_half_width, forest_south_z + (forest_north_z - forest_south_z) * v)

func _w3(u: float, v: float) -> Vector3:
	var p := _w(u, v)
	return Vector3(p.x, 0.0, p.y)

## A smooth trail through the given map points.
func _trail(points: Array) -> PackedVector2Array:
	var w: Array = []
	for p: Vector2 in points:
		w.append(_w(p.x, p.y))
	var out := PackedVector2Array()
	for i in w.size() - 1:
		var p0: Vector2 = w[maxi(i - 1, 0)]
		var p1: Vector2 = w[i]
		var p2: Vector2 = w[i + 1]
		var p3: Vector2 = w[mini(i + 2, w.size() - 1)]
		var steps := maxi(int(p1.distance_to(p2) / 3.0), 2)
		for s in steps:
			var t := float(s) / float(steps)
			out.append(0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t))
	out.append(w[w.size() - 1])
	return out

func _build_world() -> void:
	var sun: DirectionalLight3D = null
	var env: Environment = null
	for c in get_children():
		if c is DirectionalLight3D:
			sun = c
		elif c is WorldEnvironment:
			env = (c as WorldEnvironment).environment
	if sun != null:
		sun.rotation_degrees = Vector3(sun_pitch_degrees, sun_yaw_degrees, 0.0)
		sun.directional_shadow_max_distance = shadow_distance
		sun.directional_shadow_blend_splits = true
		sun.shadow_bias = 0.06
		sun.shadow_normal_bias = 1.6
		sun.light_angular_distance = 0.8
	if env != null:
		env.fog_sun_scatter = 0.18
		env.fog_sky_affect = 0.35
		env.fog_aerial_perspective = 0.4
		env.ssao_enabled = ambient_occlusion
		env.ssao_radius = 1.6
		env.ssao_intensity = 1.6
	forest = Forest.new()
	forest.seed_value = forest_seed
	forest.half_width = forest_half_width
	forest.south_z = forest_south_z
	forest.north_z = forest_north_z
	forest.ridge_height = ridge_height
	forest.ridge_width = ridge_width
	forest.tree_count = tree_count
	forest.border_tree_count = ridge_tree_count
	forest.young_fir_count = young_fir_count
	forest.grass_count = forest_grass_count
	forest.fern_count = fern_count
	forest.bush_count = bush_count
	forest.boulder_count = boulder_count
	forest.stone_count = stone_count
	forest.log_count = log_count
	forest.stump_count = stump_count
	forest.flower_count = flower_count
	forest.mushroom_count = mushroom_count
	forest.shaft_count = sun_shaft_count
	forest.wind_strength = wind_strength
	forest.undergrowth_distance = undergrowth_distance
	forest.tree_distance = tree_distance
	if sun != null:
		forest.sun_dir = -sun.global_transform.basis.z
	_layout()
	forest.build(world_root)
	forest.dress_exit(_exit_pos)

## Where everything is: clearings, trails, rock knolls, the pond, and the home of each animal.
func _layout() -> void:
	var start := _w(0.0, 0.055)
	var rabbit_a := _w(-0.38, 0.23)
	var deer_a := _w(0.48, 0.38)
	var coyote := _w(-0.58, 0.47)
	var bear_a := _w(0.62, 0.62)
	var deer_b := _w(-0.52, 0.72)
	var rabbit_b := _w(0.36, 0.79)
	var bear_b := _w(-0.1, 0.875)
	var exit_c := _w(0.0, 0.965)
	forest.clearings = [
		{"c": start, "r": 9.0, "kind": "glade"},
		{"c": rabbit_a, "r": 10.0, "kind": "meadow"},
		{"c": deer_a, "r": 16.0, "kind": "meadow"},
		{"c": coyote, "r": 13.0, "kind": "glade"},
		{"c": bear_a, "r": 11.0, "kind": "glade"},
		{"c": deer_b, "r": 13.0, "kind": "fern"},
		{"c": rabbit_b, "r": 9.0, "kind": "meadow"},
		{"c": bear_b, "r": 10.0, "kind": "glade"},
		{"c": exit_c, "r": 8.0, "kind": "glade"},
	]
	forest.trails = [
		_trail([Vector2(0.0, 0.055), Vector2(-0.1, 0.14), Vector2(-0.38, 0.23), Vector2(-0.3, 0.36), Vector2(-0.58, 0.47), Vector2(-0.45, 0.6),
			Vector2(-0.52, 0.72), Vector2(-0.3, 0.82), Vector2(-0.1, 0.875), Vector2(0.0, 0.965)]),
		_trail([Vector2(0.0, 0.055), Vector2(0.2, 0.16), Vector2(0.4, 0.26), Vector2(0.48, 0.38), Vector2(0.6, 0.5), Vector2(0.62, 0.62),
			Vector2(0.5, 0.71), Vector2(0.36, 0.79), Vector2(0.14, 0.88), Vector2(0.0, 0.965)]),
		_trail([Vector2(-0.3, 0.36), Vector2(0.0, 0.44), Vector2(0.3, 0.42), Vector2(0.48, 0.38)]),
		_trail([Vector2(-0.45, 0.6), Vector2(-0.05, 0.66), Vector2(0.3, 0.68), Vector2(0.5, 0.71)]),
	]
	var den_knoll := _w(0.82, 0.64)
	forest.knolls = [
		{"c": _w(0.14, 0.33), "r": 8.0, "h": 6.0},
		{"c": _w(-0.82, 0.3), "r": 9.0, "h": 7.0},
		{"c": _w(0.8, 0.14), "r": 8.0, "h": 5.0},
		{"c": _w(-0.2, 0.56), "r": 9.0, "h": 7.0},
		{"c": _w(0.84, 0.86), "r": 8.0, "h": 6.0},
		{"c": _w(-0.84, 0.9), "r": 8.0, "h": 6.0},
		{"c": _w(0.26, 0.6), "r": 6.0, "h": 4.0},
		{"c": den_knoll, "r": 10.0, "h": 7.5, "den": (bear_a - den_knoll).normalized()},
		{"c": _w(-0.78, 0.6), "r": 6.0, "h": 5.0},
		{"c": _w(-0.45, 0.08), "r": 7.0, "h": 5.0},
		{"c": _w(0.42, 0.93), "r": 6.0, "h": 4.0},
	]
	var pond := _w(0.64, 0.415)
	forest.pond = Vector3(pond.x, pond.y, 5.0)
	_exit_pos = Vector3(0.0, 0.0, forest_north_z + 3.2)
	_chest_pos = Vector3(-forest_half_width + 6.0, 0.0, forest_north_z + 6.0)
	var to_den := (den_knoll - bear_a).normalized()
	_homes = {
		"bear": [Vector3(bear_a.x + to_den.x * 3.5, 0, bear_a.y + to_den.y * 3.5), Vector3(bear_b.x, 0, bear_b.y)],
		"coyote": [Vector3(coyote.x - 3.5, 0, coyote.y + 2.0), Vector3(coyote.x + 4.0, 0, coyote.y - 3.0)],
		"rabbit": [Vector3(rabbit_a.x, 0, rabbit_a.y), Vector3(rabbit_b.x, 0, rabbit_b.y)],
		"deer": [Vector3(deer_a.x - 3.0, 0, deer_a.y), Vector3(deer_b.x, 0, deer_b.y)],
	}
	forest.keep_out = [Vector3(player_start.x, player_start.z, 4.5), Vector3(_exit_pos.x, _exit_pos.z + 3.0, 7.0), Vector3(_chest_pos.x, _chest_pos.z, 2.6)]
	for k: String in _homes:
		for h: Vector3 in _homes[k]:
			forest.keep_out.append(Vector3(h.x, h.z, 2.6))

func _post_build() -> void:
	# the standard EXIT gate, moved to the far end of the valley
	var gate := get_node_or_null("ExitPortal") as Node3D
	if gate != null:
		gate.position = _exit_pos
	if exit_trigger != null:
		exit_trigger.position = _exit_pos + Vector3(0, 1.9, 0)
	if exit_blocker != null:
		exit_blocker.position = _exit_pos + Vector3(0, 2.1, 1.2)
	_spawn_animals()
	_build_air()
	_setup_challenge_timer()
	_graphics_pass.call_deferred()

func _spawn_animals() -> void:
	var counts := {"bear": bear_count, "coyote": coyote_count, "rabbit": rabbit_count, "deer": deer_count}
	var field := Rect2(-forest_half_width + 2.0, forest_north_z + 2.0, forest_half_width * 2.0 - 4.0, absf(forest_north_z - forest_south_z) - 4.0)
	var pack: Array = []
	for kind: String in ["rabbit", "deer", "coyote", "bear"]:
		var homes: Array = _homes[kind]
		for i in int(counts[kind]):
			var home: Vector3 = homes[i % homes.size()]
			if i >= homes.size(): # more than two of a kind share the two patches
				home += Vector3(randf_range(-4.0, 4.0), 0, randf_range(-4.0, 4.0))
			var props := {"kind": kind, "variant": i, "home": home, "forest": forest, "bounds": field, "model_scale": animal_scale,
				"enemy_element": "Earth", "give_up_radius": hunter_give_up_radius, "stagger_time": prey_stagger_time}
			match kind:
				"bear":
					props.merge({"hp": bear_hp, "walk_speed": 1.5, "run_speed": bear_speed, "wander_radius": 6.0, "aggro_radius": bear_aggro_radius,
						"attack_damage": bear_swipe_damage, "slam_damage": bear_slam_damage, "slam_radius": bear_slam_radius, "slam_cooldown": bear_slam_cooldown})
				"coyote":
					props.merge({"hp": coyote_hp, "walk_speed": 1.8, "run_speed": coyote_speed, "wander_radius": 9.0, "aggro_radius": coyote_aggro_radius,
						"attack_damage": coyote_bite_damage})
				"rabbit":
					props.merge({"hp": rabbit_hp, "walk_speed": 1.3, "run_speed": rabbit_speed, "wander_radius": 5.0, "notice_radius": rabbit_notice_radius,
						"flee_radius": rabbit_flee_radius, "leash_radius": rabbit_leash_radius})
				"deer":
					props.merge({"hp": deer_hp, "walk_speed": 1.4, "run_speed": deer_speed, "wander_radius": 8.0, "notice_radius": deer_notice_radius,
						"flee_radius": deer_flee_radius, "leash_radius": deer_leash_radius})
			if kind == "rabbit" or kind == "deer":
				props.merge({"sprint_time": prey_sprint_time, "rest_time": prey_rest_time, "behind_scale": prey_behind_scale, "sneak_scale": prey_sneak_scale,
					"sneak_speed": prey_sneak_speed, "aggro_on_hit": true})
			var e := _spawn_enemy(Animal, props, home, randf() * TAU, "%s%d" % [kind.capitalize(), i + 1])
			_left[kind] = int(_left[kind]) + 1
			if kind == "coyote":
				pack.append(e)
	for i in pack.size(): # coyotes work in pairs
		(pack[i] as Node3D).set("partner", pack[i ^ 1] if (i ^ 1) < pack.size() else null)

## Drifting pollen in the light and the odd falling leaf, kept round the player.
func _build_air() -> void:
	if pollen_count > 0:
		_motes = CPUParticles3D.new()
		_motes.amount = pollen_count
		_motes.lifetime = 8.0
		_motes.preprocess = 8.0
		_motes.local_coords = false
		_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_motes.emission_box_extents = Vector3(18.0, 3.5, 18.0)
		_motes.direction = Vector3(1, 0.2, 0.3)
		_motes.spread = 180.0
		_motes.gravity = Vector3(0.05, -0.015, 0.02)
		_motes.initial_velocity_min = 0.05
		_motes.initial_velocity_max = 0.3
		var qm := QuadMesh.new()
		qm.size = Vector2(0.045, 0.045)
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		sm.albedo_color = Color(1.0, 0.92, 0.62, 0.55)
		qm.material = sm
		_motes.mesh = qm
		add_child(_motes)
	if falling_leaf_count > 0:
		_leaves = CPUParticles3D.new()
		_leaves.amount = falling_leaf_count
		_leaves.lifetime = 9.0
		_leaves.preprocess = 9.0
		_leaves.local_coords = false
		_leaves.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_leaves.emission_box_extents = Vector3(16.0, 0.6, 16.0)
		_leaves.direction = Vector3(1, 0, 0.4)
		_leaves.spread = 60.0
		_leaves.gravity = Vector3(0.12, -0.9, 0.05)
		_leaves.initial_velocity_min = 0.2
		_leaves.initial_velocity_max = 0.8
		_leaves.angle_min = 0.0
		_leaves.angle_max = 360.0
		_leaves.angular_velocity_min = -160.0
		_leaves.angular_velocity_max = 160.0
		_leaves.damping_min = 0.6
		_leaves.damping_max = 1.0
		var lq := QuadMesh.new()
		lq.size = Vector2(0.11, 0.17)
		var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		lm.albedo_color = Color(0.62, 0.5, 0.16)
		lq.material = lm
		_leaves.mesh = lq
		add_child(_leaves)

func _process_car(delta: float) -> void:
	if player == null:
		return
	var p := player.global_position
	if _motes != null:
		_motes.global_position = p + Vector3(0, 3.0, 0)
	if _leaves != null:
		_leaves.global_position = p + Vector3(0, 8.5, 0)
	_update_challenge_timer(delta)

# ---------------------------------------------------------------- challenge timer

var _challenge_left: float = 0.0
var _challenge_shown: int = -1 # whole seconds on the label, so the text is only rebuilt when it changes
var _challenge_over: bool = false
var _challenge_failed: bool = false
var _challenge_label: Label
var _challenge_fail_label: Label

func _setup_challenge_timer() -> void:
	_challenge_left = challenge_time_limit
	_challenge_over = challenge_time_limit <= 0.0
	if _challenge_over or hud == null:
		return
	_challenge_label = _make_label(6.0, 48.0, challenge_timer_text_size, challenge_timer_color, Color(0.12, 0.05, 0.02), Control.PRESET_CENTER_TOP)
	_challenge_label.text = _clock_text(_challenge_left)
	_challenge_fail_label = _make_label(-184.0, -100.0, challenge_failed_text_size, challenge_failed_color, Color(0.16, 0.0, 0.0), Control.PRESET_CENTER)
	_challenge_fail_label.add_theme_constant_override("outline_size", 12)
	_challenge_fail_label.text = challenge_failed_text
	_challenge_fail_label.modulate.a = 0.0

func _clock_text(seconds: float) -> String:
	var whole := int(ceil(maxf(seconds, 0.0)))
	return "%d:%02d" % [floori(float(whole) / 60.0), whole % 60]

func _update_challenge_timer(delta: float) -> void:
	if _challenge_over:
		return
	if not exit_locked: # every animal is hunted in time: the challenge is passed
		_challenge_over = true
		if _challenge_label != null:
			_challenge_label.visible = false
		return
	_challenge_left -= delta
	if _challenge_label != null:
		var whole := int(ceil(maxf(_challenge_left, 0.0)))
		if whole != _challenge_shown:
			_challenge_shown = whole
			_challenge_label.text = _clock_text(_challenge_left)
		if _challenge_left <= challenge_warn_time:
			var pulse := 0.5 + 0.5 * sin(pulse_time * 9.0)
			_challenge_label.add_theme_color_override("font_color", challenge_failed_color.lerp(Color(1.0, 0.75, 0.6), pulse * 0.45))
	if _challenge_left <= 0.0:
		_fail_challenge()

## Time is up: the player is put in front of the EXIT door, the red text shows, the animals still standing lose
## interest and the door opens (without the EXIT UNLOCKED text), so the run goes on. The Hunting Totem is forfeited.
func _fail_challenge() -> void:
	_challenge_over = true
	_challenge_failed = true
	if challenge_fail_forfeits_totem:
		_totem_done = true
	if _challenge_label != null:
		_challenge_label.visible = false
	for e in enemies:
		if is_instance_valid(e):
			e.set("player", null) # nobody to chase or run from: they go back to roaming
	if player != null and is_instance_valid(player):
		var at := _exit_pos + Vector3(0.0, 0.0, maxf(challenge_fail_door_distance, 3.0))
		if forest != null:
			at = forest.push_out(at, 0.8)
		at.y = 0.2
		player.global_position = at
		player.velocity = Vector3.ZERO
		var pivot := player.get_node_or_null("CameraPivot") as Node3D
		if pivot != null:
			pivot.rotation.y = 0.0 # look at the door
	exit_locked = false
	if exit_blocker != null and is_instance_valid(exit_blocker):
		exit_blocker.queue_free()
	exit_blocker = null
	_update_counter()
	if banner_tween != null and banner_tween.is_valid():
		banner_tween.kill()
	if banner_label != null:
		banner_label.modulate.a = 0.0 # nothing else on screen behind the red text
	if _challenge_fail_label != null:
		_challenge_fail_label.text = challenge_failed_text
		_challenge_fail_label.modulate.a = 1.0
		var tw := create_tween()
		tw.tween_interval(maxf(challenge_failed_hold, 0.1))
		tw.tween_property(_challenge_fail_label, "modulate:a", 0.0, maxf(challenge_failed_fade, 0.05))

func _counter_text() -> String:
	var parts: Array[String] = []
	for kind: String in ["bear", "coyote", "rabbit", "deer"]:
		var n := int(_left[kind])
		if n > 0:
			parts.append("%d %s" % [n, kind.to_upper()])
	return "EXIT LOCKED // STILL TO HUNT: %s" % ", ".join(parts)

func _on_enemy_defeated(e: Node3D) -> void:
	var kind := str(e.get("kind"))
	if _left.has(kind):
		_left[kind] = maxi(int(_left[kind]) - 1, 0)
	var name_text := Model.coat_name(kind, int(e.get("variant")))
	super._on_enemy_defeated(e)
	if _mobs_left() > 0:
		_show_banner("%s DOWN // %d TO GO" % [name_text, _mobs_left()])
	else:
		_award_totem()

## All eight hunted: the Hunting Totem drops in front of the player (Data Chips instead if they already carry it).
func _award_totem() -> void:
	if _totem_done or player == null:
		return
	_totem_done = true
	var facing := Vector3.FORWARD
	if player.has_method("get_facing_direction"):
		facing = player.call("get_facing_direction")
	facing.y = 0.0
	var at := player.global_position + (facing.normalized() if facing.length() > 0.01 else Vector3.FORWARD) * totem_drop_distance
	at.x = clampf(at.x, -forest_half_width + 2.0, forest_half_width - 2.0)
	at.z = clampf(at.z, forest_north_z + 2.0, forest_south_z - 2.0)
	if forest != null:
		at = forest.push_out(at, 0.8)
	at.y = 0.0
	var relics := get_node_or_null("/root/Relics")
	var mgr: Variant = relics.get("manager") if relics != null else null
	var pickup: Node3D = null
	if mgr != null and is_instance_valid(mgr) and mgr.has_method("spawn_pickup") and mgr.has_method("has_relic") and not bool(mgr.call("has_relic", hunting_totem_id)):
		pickup = mgr.call("spawn_pickup", hunting_totem_id, to_local(at)) as Node3D
	if pickup == null:
		_spawn_chip_burst(at + Vector3(0, 1.0, 0), chips_when_totem_owned)
		return
	pickup.add_child(antler_trophy(totem_antler_size))

## The antlers shown over the totem pickup: the same build as a deer's, on a small skull plate, slowly turning.
static func antler_trophy(size: float) -> Node3D:
	var m := Model.Mech.new()
	var bone := Color(0.86, 0.79, 0.62, Model.PAINT)
	var glow := Color(0.4, 1.0, 0.75)
	Model.antlers(m, Vector3(0, 0.06 * size, 0), 0.11 * size, size, bone, glow, 4)
	# skull plate and mount
	var steel := Color(0.42, 0.43, 0.46, Model.METAL)
	m.ball(Vector3(0, 0.02 * size, 0.02 * size), Vector3(0.21, 0.1, 0.17) * size, bone, 10, 6)
	m.ball(Vector3(0, 0.0, 0.13 * size), Vector3(0.12, 0.075, 0.12) * size, bone.darkened(0.08), 8, 5) # the brow of the skull plate
	# steel band round the plate, the mount under it and the lit core in the brow
	m.cyl(Vector3(0, -0.035 * size, 0.02 * size), Vector3(0, -0.005 * size, 0.02 * size), 0.2 * size, 0.2 * size, steel, 14)
	m.cyl(Vector3(0, -0.16 * size, 0), Vector3(0, -0.03 * size, 0), 0.05 * size, 0.1 * size, steel, 10)
	m.cyl(Vector3(0, -0.2 * size, 0), Vector3(0, -0.16 * size, 0), 0.085 * size, 0.085 * size, steel, 10)
	m.ball(Vector3(0, 0.005 * size, 0.24 * size), Vector3(0.04, 0.04, 0.022) * size, Color(glow.r, glow.g, glow.b, Model.GLOW), 8, 5)
	var mi := MeshInstance3D.new()
	mi.name = "HuntingTotemAntlers"
	mi.mesh = m.mesh()
	var mat := ShaderMaterial.new()
	mat.shader = load(Model.PLATING) as Shader
	mat.set_shader_parameter("wear_amount", 0.25)
	mat.set_shader_parameter("grime_amount", 0.2)
	mi.material_override = mat
	mi.position = Vector3(0, 1.75, 0)
	mi.tree_entered.connect(func() -> void:
		var tw := mi.create_tween().set_loops()
		tw.tween_property(mi, "rotation:y", TAU, 6.0).from(0.0), CONNECT_ONE_SHOT)
	return mi

func _hidden_chest_pos() -> Vector3:
	return _chest_pos

func _spawn_hidden_chest() -> void:
	HiddenChest.spawn(self, _chest_pos, 0.6, Rect2(_chest_pos.x - 3.0, _chest_pos.z - 3.0, 6.0, 6.0))

# ---------------------------------------------------------------- graphics pass (visual only)

## Sun-dappled forest look: warm-green grade with thin volumetric haze (the existing sun shafts keep doing the god rays), drifting
## seeds, pond gnats, leaf litter and pebbles along the trails (instanced on the collision floor), a warm glow at the EXIT, and
## shadows plus a themed accent on every robot animal. The valley, its trees, grass, pond and the animals' plating shader already
## carry their own PBR-style detail, so those are tuned, not replaced.
func _graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c) or not is_inside_tree() or forest == null:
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
		env.volumetric_fog_albedo = Color(0.72, 0.8, 0.7)
		env.volumetric_fog_anisotropy = 0.5
		env.volumetric_fog_length = 90.0
	GKit.apply_world(self, c, env, key, {
		"brightness": 1.02, "contrast": 1.07, "saturation": 1.1, "shadow": Color(0.9, 1.0, 0.96), "high": Color(1.06, 1.0, 0.86),
		"god_ray": 1.3, "glow_cap": 7.0, "fog_mul": 1.0})
	GKit.cap_shadowed_lights(c, self)
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPSeeds", "amount": 50, "extents": Vector3(14, 4.0, 14), "size": 0.06, "lifetime": 10.0,
			"color": Color(1.0, 1.0, 0.92, 0.35), "velocity": Vector3(0.12, 0.03, 0.05), "turbulence": 0.7})
	var pond_fx := Node3D.new()
	pond_fx.name = "GPPondFX"
	pond_fx.position = Vector3(forest.pond.x, 0.9, forest.pond.y)
	add_child(pond_fx)
	GKit.ambient_particles(pond_fx, c, {"name": "GPGnats", "amount": 70, "extents": Vector3(forest.pond.z, 0.7, forest.pond.z), "size": 0.04, "lifetime": 5.0,
		"color": Color(1.0, 0.95, 0.7, 0.5), "velocity": Vector3(0.02, 0.0, 0.03), "turbulence": 1.2, "range": 45.0})
	GKit.fake_glow(self, c, _exit_pos + Vector3(0.0, 2.6, 3.0), Color(1.0, 0.72, 0.36), 0.9, 10.0, 0.3)
	for ch in get_children():
		if ch.get_script() == Animal:
			var kd := str(ch.get("kind"))
			var rim := Color(1.0, 0.7, 0.3) if kd == "bear" or kd == "deer" else Color(0.5, 0.9, 1.0)
			GKit.apply_enemy_look(ch as Node3D, c, "enemy_armor", rim, {"kind": "steam" if kd == "bear" else "sparks", "color": Color(0.9, 0.9, 0.85, 0.4) if kd == "bear" else Color(1.0, 0.8, 0.4, 0.7),
				"height": 0.9 if kd == "bear" else 0.6, "amount": 0.6})
	# ground detail needs the floor collision in the physics space
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree() or world_root == null:
		return
	var seed_ := int(c["procedural_seed"])
	var area := Rect2(-forest_half_width + 3.0, forest_north_z + 4.0, forest_half_width * 2.0 - 6.0, absf(forest_north_z - forest_south_z) - 8.0)
	var pond_c := Vector2(forest.pond.x, forest.pond.y)
	var pond_r: float = float(forest.pond.z) + 2.0
	var trail_edge := func(lp: Vector3) -> bool:
		if forest.pond.z > 0.0 and Vector2(lp.x, lp.z).distance_to(pond_c) < pond_r:
			return false
		return forest.trail_dist(lp.x, lp.z) < 3.4
	var litter_mat := StandardMaterial3D.new()
	litter_mat.albedo_color = Color(0.5, 0.34, 0.14)
	litter_mat.roughness = 0.9
	litter_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	GKit.make_sdk(self, c).apply_pbr_detail(litter_mat, "dirt_track", GKit.PBR["mud"][1])
	GKit.scatter(world_root, c, GKit.blob_mesh(seed_ + 31, 0.09, 0.3, 0.14, 6, 8), litter_mat, area, 1600, seed_ + 32, 30.0, 60.0, Vector2(0.6, 1.6), trail_edge)
	var pebble_mat := StandardMaterial3D.new()
	pebble_mat.albedo_color = Color(0.42, 0.4, 0.36)
	pebble_mat.roughness = 0.9
	GKit.make_sdk(self, c).apply_pbr_detail(pebble_mat, "grandstand_concrete", GKit.PBR["stone"][1])
	GKit.scatter(world_root, c, GKit.blob_mesh(seed_ + 33, 0.08, 0.4, 0.55), pebble_mat, area, 700, seed_ + 34, 30.0, 60.0, Vector2(0.5, 1.5), trail_edge, true, 0.3)
