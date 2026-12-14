extends "res://scripts/car_base.gd"
## Gravity Car (gravity_car_1) -- cargo / observation train car with low and shifting gravity. Element tag: Earth (`gravity_element`).
## While Space Nomad is inside, the player's gravity is `low_gravity_scale` x normal (floaty jumps, slow falls). Every
## `gravity_cycle_interval` seconds it shifts between zero-G and normal gravity (smoothly, with a warning banner) when
## `gravity_cycle_enabled` is on. Only the player's `gravity` is touched, and it is restored when the car is left.
## The Cyber Eyes fall to the floor during the normal phase and float back up in zero G.
## Movement (move_accel / move_decel / speed cheat), OVER CHARGE, and train_car_wobble are untouched.
## Defeat every Cyber Eye incl. the big one (gravity_enemy.gd) to unlock EXIT. Stacked cargo gives high ledges that only low gravity reaches.

const GravityEnemy := preload("res://scripts/gravity_enemy.gd")

## Solid cargo blocks [x, z, w, h, d].
const CARGO := [
	[-9.0, 8.0, 3.0, 1.2, 3.0], [9.0, 3.0, 3.0, 2.4, 3.0], [-10.0, -8.0, 2.6, 3.6, 2.6],
	[8.0, -16.0, 3.0, 1.4, 3.0], [9.0, -16.0, 2.0, 3.0, 2.0], [-8.0, -24.0, 3.2, 2.0, 3.2],
	[0.0, -32.0, 4.0, 1.0, 4.0], [0.0, -32.0, 2.0, 3.2, 2.0], [10.0, -42.0, 2.8, 2.6, 2.8],
	[-10.0, -48.0, 3.0, 1.6, 3.0], [-4.0, -56.0, 3.0, 3.4, 3.0], [8.0, -62.0, 3.2, 1.8, 3.2],
]

@export_group("Gravity")
@export_enum("None", "Fire", "Water", "Earth") var gravity_element: String = "Earth"
## Player gravity multiplier while gravity is "zero G" (1.0 = normal).
@export_range(0.05, 1.0, 0.01) var low_gravity_scale: float = 0.35
## Seconds between gravity shifts (low <-> normal).
@export_range(1.0, 60.0, 0.5) var gravity_cycle_interval: float = 5.0
## Off = gravity stays low for the whole car.
@export var gravity_cycle_enabled: bool = true
## Gravity multiplier of the "normal" phase of the cycle.
@export_range(0.05, 3.0, 0.05) var normal_gravity_scale: float = 1.0
## How fast the scale blends between phases (per second).
@export var gravity_blend_speed: float = 2.5
## Car height multiplier (2.0 = twice as tall as the standard car; walls, ceiling, lights and windows scale with it).
@export_range(1.0, 4.0, 0.1) var car_height_scale: float = 2.0
@export_group("Cyber Eyes")
@export_range(1, 14) var drift_drone_count: int = 8
@export var drift_drone_hp: float = 2.0
@export var drift_drone_speed: float = 3.2
## Height the small eyes float at (m); the car is tall, so they stay up in the air.
@export var eye_hover_height: float = 3.5
## Number of big Cyber Eyes (the heavy ones).
@export_range(0, 3) var big_eye_count: int = 1
@export var big_eye_hp: float = 12.0
@export var big_eye_scale: float = 2.8
@export var big_eye_speed: float = 2.2
@export var big_eye_hover_height: float = 5.5
## Stars per volley from a big eye (fanned sideways).
@export_range(1, 7) var big_eye_star_count: int = 3
@export var big_eye_star_damage: float = 9.0
@export var big_eye_chips: int = 6
@export_enum("Fire", "Water", "Earth") var gravity_enemy_element: String = "Earth"
@export var enemy_bonus_chips: int = 1
@export_group("Drone Stars")
## Seconds between each drone's tiny star shots.
@export_range(0.2, 10.0, 0.1) var star_fire_interval: float = 1.5
## Seconds a star takes to reach where the player stood when it was fired (speed = distance / this).
@export_range(0.2, 5.0, 0.1) var star_flight_time: float = 1.0
@export var star_damage: float = 6.0
## Drones only fire when the player is within this distance (m).
@export var star_range: float = 60.0
@export_range(0.04, 0.5, 0.01) var star_size: float = 0.12
@export_group("Space")
## Number of background stars seen through the glass walls and roof.
@export_range(0, 4000) var star_field_count: int = 1800
## Slow drift rotation of the starfield (radians per second).
@export var star_field_drift: float = 0.02

var _base_gravity: float = 9.8
var _saved: bool = false
var _phase_low: bool = true
var _phase_t: float = 0.0
var _scale_now: float = 1.0
var _warned: bool = false
var _status_label: Label3D
var _starfield: Node3D

func _init() -> void:
	car_element = "Earth"
	car_display_name = "GRAVITY CAR"

func _init_theme() -> void:
	car_element = gravity_element
	car_title = "GRAVITY CAR"
	accent = Color(1.4, 0.8, 2.4)
	sky_top = Color(0.0, 0.0, 0.02)
	sky_horizon = Color(0.04, 0.03, 0.1)
	fog_color = Color(0.04, 0.03, 0.1)
	fog_density = 0.0015
	light_color = Color(0.85, 0.8, 1.0)
	light_energy = 0.7
	ambient_energy = 0.7
	wall_color = Color(0.2, 0.2, 0.3)
	floor_color = Color(0.1, 0.1, 0.15)
	hit_text_color = Color(0.8, 0.7, 1.0)
	has_ceiling = true

func _start_prompt() -> String:
	return "GRAVITY SHIFTS // JUMP HIGH // DEFEAT THE CYBER EYES"

func _counter_text() -> String:
	var g := "ZERO G" if _phase_low else "NORMAL"
	return "EXIT LOCKED // EYES LEFT %d // %s" % [_mobs_left(), g]

func _hidden_chest_pos() -> Vector3:
	return Vector3(-CORRIDOR_HALF_WIDTH + 2.0, 0.0, Z_MIN + 2.0)

func _build_world() -> void:
	_build_tall_shell(true)
	var crate := _std(Color(0.3, 0.3, 0.42), 0.6, 0.5)
	var trim := _neon(Color(1.4, 0.8, 2.4))
	for c in CARGO:
		var h: float = c[3]
		_add_box(world_root, Vector3(c[0], h * 0.5, c[1]), Vector3(c[2], h, c[4]), crate, true)
		_add_box(world_root, Vector3(c[0], h + 0.02, c[1]), Vector3(float(c[2]) - 0.2, 0.04, float(c[4]) - 0.2), trim, false)
	# Roof trim + lights along the glass hull.
	var k := maxf(car_height_scale, 1.0)
	var z := Z_MAX - 6.0
	while z > Z_MIN:
		_add_box(world_root, Vector3(0.0, WALL_H * k - 0.05, z), Vector3(CORRIDOR_HALF_WIDTH * 1.2, 0.08, 0.3), trim, false)
		_add_light(world_root, Vector3(0.0, 4.5 * k, z), Color(0.7, 0.6, 1.0), 1.4, 14.0 * k)
		z -= 12.0
	# Floating decorative cargo (visual only, bobs in _process_car).
	for i in 8:
		var f := _add_box(world_root, Vector3(randf_range(-10.0, 10.0), randf_range(4.0, 6.0) * k, lerpf(8.0, -66.0, float(i) / 7.0)), Vector3(0.8, 0.8, 0.8), crate, false)
		f.set_meta("bob_phase", randf() * TAU)
		f.set_meta("bob_y", f.position.y)
		f.add_to_group("gravity_float_decor")
	_status_label = _add_label3d(world_root, "", Vector3(0.0, 5.2 * k, Z_MAX - 4.0), Color(1.0, 0.9, 1.0), 48, 0.02)

## Like car_base._build_shell, but `car_height_scale` times taller and open to space: the side walls above a low solid skirt and the
## roof are see-through glass (still solid, so nothing can leave the car), with opaque ribs. A small floor replaces the wide base ground.
func _build_tall_shell(_with_ground: bool) -> void:
	var wall := _std(wall_color, 0.7, 0.2)
	var wall_h := WALL_H * maxf(car_height_scale, 1.0)
	var length := Z_MAX - Z_MIN
	var zc := (Z_MAX + Z_MIN) * 0.5
	var trim := _neon(accent * 0.9)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.7, 0.8, 1.0, 0.07)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	# Floor, exactly the car's footprint (nothing extends out into space).
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var gmi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, length + 0.6)
	gmi.mesh = pm
	gmi.material_override = _std(floor_color, 0.4, 0.3)
	ground.add_child(gmi)
	var gcs := CollisionShape3D.new()
	var gshape := BoxShape3D.new()
	gshape.size = Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, 0.4, length + 0.6)
	gcs.shape = gshape
	gcs.position = Vector3(0.0, -0.2, 0.0)
	ground.add_child(gcs)
	ground.position = Vector3(0.0, 0.0, zc)
	world_root.add_child(ground)
	var skirt := 1.2
	for side in [-1.0, 1.0]:
		var s: float = side
		var wx := s * (CORRIDOR_HALF_WIDTH + 0.15)
		_add_box(world_root, Vector3(wx, skirt * 0.5, zc), Vector3(0.3, skirt, length), wall, true)
		var pane := _add_box(world_root, Vector3(wx, (skirt + wall_h) * 0.5, zc), Vector3(0.1, wall_h - skirt, length), glass, true)
		for ch in pane.get_children():
			if ch is MeshInstance3D:
				(ch as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add_box(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.03), 0.4, zc), Vector3(0.05, 0.08, length), trim, false)
		_add_box(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.03), wall_h - 0.4, zc), Vector3(0.05, 0.08, length), trim, false)
		var rz := Z_MAX
		while rz > Z_MIN:
			_add_box(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.1), wall_h * 0.5, rz), Vector3(0.3, wall_h, 0.4), wall, false)
			rz -= 12.0
	_add_box(world_root, Vector3(0.0, wall_h * 0.5, Z_MAX + 0.15), Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, wall_h, 0.3), wall, true)
	_add_box(world_root, Vector3(0.0, wall_h * 0.5, Z_MIN - 0.15), Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, wall_h, 0.3), wall, true)
	# Glass roof: open to the stars (non-solid, same as the other cars' ceilings).
	var roof := _add_box(world_root, Vector3(0.0, wall_h + 0.15, zc), Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, 0.1, length + 0.6), glass, false)
	for rz2 in [Z_MAX - 6.0, zc, Z_MIN + 6.0]:
		_add_box(roof, Vector3(0.0, 0.0, float(rz2) - zc), Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, 0.12, 0.4), wall, false)
	_build_starfield()

## Starfield on a huge sphere around the player (billboard quads, unshaded, ignores fog). Slowly drifts to feel like deep space.
func _build_starfield() -> void:
	if star_field_count <= 0:
		return
	_starfield = Node3D.new()
	_starfield.name = "Starfield"
	add_child(_starfield)
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.disable_fog = true
	mat.albedo_color = Color(1.0, 1.0, 1.0)
	qm.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = qm
	mm.instance_count = star_field_count
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	for i in star_field_count:
		var dir := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var sz := rng.randf_range(0.8, 2.6) if rng.randf() > 0.06 else rng.randf_range(3.0, 4.5)
		var b := Basis.IDENTITY.scaled(Vector3(sz, sz, sz))
		mm.set_instance_transform(i, Transform3D(b, dir * 380.0))
		var tint := rng.randf()
		var c := Color(0.85, 0.9, 1.0) if tint < 0.6 else (Color(1.0, 0.9, 0.7) if tint < 0.85 else Color(0.8, 0.7, 1.0))
		mm.set_instance_color(i, c * rng.randf_range(0.6, 1.4))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 1000.0
	_starfield.add_child(mmi)

func _eye_props(big: bool) -> Dictionary:
	return {
		"hp": big_eye_hp if big else drift_drone_hp, "enemy_element": gravity_enemy_element,
		"move_speed": big_eye_speed if big else drift_drone_speed, "bounds": _enemy_bounds(),
		"star_fire_interval": star_fire_interval, "star_flight_time": star_flight_time,
		"star_damage": big_eye_star_damage if big else star_damage, "star_range": star_range,
		"star_size": star_size * (1.8 if big else 1.0), "star_count": big_eye_star_count if big else 1,
		"hover_height": big_eye_hover_height if big else eye_hover_height,
		"is_big": big, "eye_scale": big_eye_scale if big else 1.0,
		"iris_color": Color(2.4, 0.5, 0.35) if big else Color(0.2, 1.6, 2.4),
	}

func _post_build() -> void:
	var n := clampi(drift_drone_count, 1, 14)
	for i in n:
		var t := float(i) / float(maxi(n - 1, 1))
		var p := Vector3(randf_range(-11.0, 11.0), 0.0, lerpf(0.0, -66.0, t) + randf_range(-3.0, 3.0))
		_spawn_enemy(GravityEnemy, _eye_props(false), p, 0.0, "enemy_cyber_eye")
	for i in big_eye_count:
		var bp := Vector3(randf_range(-6.0, 6.0), 0.0, lerpf(-40.0, -62.0, float(i) / float(maxi(big_eye_count - 1, 1))))
		var be := _spawn_enemy(GravityEnemy, _eye_props(true), bp, 0.0, "enemy_big_cyber_eye")
		be.set_meta(&"big_eye", true)

func _on_enemy_defeated(e: Node3D) -> void:
	if is_instance_valid(e):
		var chips := big_eye_chips if e.has_meta(&"big_eye") else enemy_bonus_chips
		if chips > 0:
			_spawn_chip_burst(e.global_position + Vector3(0.0, 0.5, 0.0), chips)
	super._on_enemy_defeated(e)

func _exit_tree() -> void:
	if _saved and player != null and is_instance_valid(player):
		player.set("gravity", _base_gravity)

func _target_scale() -> float:
	if not gravity_cycle_enabled:
		return low_gravity_scale
	return low_gravity_scale if _phase_low else normal_gravity_scale

func _process_car(delta: float) -> void:
	if not _saved:
		_base_gravity = float(player.get("gravity"))
		_scale_now = low_gravity_scale
		_saved = true
	if gravity_cycle_enabled:
		_phase_t += delta
		if not _warned and _phase_t >= gravity_cycle_interval - 1.5:
			_warned = true
			_show_banner("GRAVITY SHIFT INCOMING")
		if _phase_t >= gravity_cycle_interval:
			_phase_t = 0.0
			_warned = false
			_phase_low = not _phase_low
			_show_banner("ZERO G" if _phase_low else "GRAVITY: NORMAL")
			_update_counter()
	for e in enemies:
		if is_instance_valid(e):
			e.set("gravity_normal", gravity_cycle_enabled and not _phase_low)
	if _starfield != null:
		_starfield.global_position = player.global_position
		_starfield.rotation.y += star_field_drift * delta
		_starfield.rotation.x += star_field_drift * 0.4 * delta
	_scale_now = move_toward(_scale_now, _target_scale(), gravity_blend_speed * delta)
	player.set("gravity", _base_gravity * _scale_now)
	if _status_label != null:
		_status_label.text = ("ZERO G" if _phase_low else "GRAVITY") + " x%.2f" % _scale_now
	for f in get_tree().get_nodes_in_group("gravity_float_decor"):
		var n := f as Node3D
		n.position.y = float(n.get_meta("bob_y")) + sin(pulse_time * 0.8 + float(n.get_meta("bob_phase"))) * 0.4
		n.rotation.y += delta * 0.2
