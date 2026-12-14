extends "res://scripts/zone_enemy_base.gd"
## Gravity Car enemy (gravity_car_1): Cyber Eye -- a floating mechanical eyeball that always hovers, tracks the player with its
## iris and fires tiny stars (gravity_star.gd) every `star_fire_interval` s. A star reaches the spot the player stood on at fire
## time after `star_flight_time` s. In zero G it floats at hover height; when gravity is normal it falls to the floor in a shower of sparks and
## stays where it is (it still turns and shoots, but cannot move) until zero G returns. `is_big` makes the large Cyber Eye boss (bigger, tougher, fires a
## fan of `star_count` stars). Element tag from the car (`gravity_enemy_element`, default Earth).
## Optional model: res://assets/enemies/cyber_eye.glb (replaces the code-built eye). Tunables are pushed in by gravity_car_1.gd.

const GravityStar := preload("res://scripts/gravity_star.gd")
## Reused only for the hivemind car's yellow stun-star mesh.
const StarSource := preload("res://scripts/hivemind_enemy.gd")

var star_fire_interval: float = 1.5
var star_flight_time: float = 1.0
var star_damage: float = 6.0
var star_range: float = 60.0
var star_size: float = 0.12
## Stars per volley (the fan is spread sideways by `star_spread` metres at the player's position).
var star_count: int = 1
var star_spread: float = 2.5
## Large Cyber Eye variant.
var is_big: bool = false
var eye_scale: float = 1.0
var iris_color: Color = Color(0.2, 1.6, 2.4)
## Set every frame by gravity_car_1.gd: true during the normal-gravity phase, so the eye drops to the floor.
var gravity_normal: bool = false
const FALL_ACCEL := 9.8
const RISE_SPEED := 3.0
## Seconds an eye is stunned (yellow stars, no shooting, no contact damage) after it hits the floor. 0 = no stun.
var fall_stun_seconds: float = 1.0
var stun_left: float = 0.0
var _stars: Node3D

var _height: float = -1.0
var _fall_speed: float = 0.0

var _fire_t: float = 0.0
var _iris_mat: StandardMaterial3D

func _configure() -> void:
	model_path = "res://assets/enemies/cyber_eye.glb"
	model_height = 1.0 * eye_scale
	contact_damage = 14.0 if is_big else 9.0
	spark_color = iris_color
	if hover_height <= 0.0:
		hover_height = 2.5
	hover_bob = 0.5
	lunge_period = 0.0
	touch_radius = 1.1 * eye_scale
	_hit_offset = Vector3(0.0, 0.5 * eye_scale, 0.0)
	_fire_t = randf_range(0.4, maxf(star_fire_interval, 0.5))

func _on_ready_done() -> void:
	_rig.scale = Vector3.ONE * eye_scale

func _build_placeholder() -> void:
	var shell := _mat(Color(0.22, 0.24, 0.32), 0.35, 0.8)
	var sclera := _mat(Color(0.82, 0.86, 0.95), 0.25, 0.1, Color(0.3, 0.35, 0.5), 0.35)
	var iris := _mat(iris_color * 0.5, 0.2, 0.0, iris_color, 2.2)
	var pupil := _mat(Color(0.01, 0.01, 0.03), 0.2, 0.0)
	# Eyeball (sclera) with the iris disc and pupil on the +Z front, so the eye looks at what it faces.
	_sphere(_rig, 0.45, sclera, Vector3(0.0, 0.5, 0.0))
	var iris_disc := _cyl(_rig, 0.27, 0.06, iris, Vector3(0.0, 0.5, 0.41))
	iris_disc.rotation.x = PI * 0.5
	var pupil_disc := _cyl(_rig, 0.12, 0.07, pupil, Vector3(0.0, 0.5, 0.43))
	pupil_disc.rotation.x = PI * 0.5
	_iris_mat = iris
	# Metal ring around the eye plus three tech fins / sensors.
	var ring := TorusMesh.new()
	ring.inner_radius = 0.47
	ring.outer_radius = 0.56
	var rm := _mesh(_rig, ring, shell, Vector3(0.0, 0.5, 0.0))
	rm.rotation.x = PI * 0.5
	for k in 3:
		var a := TAU * float(k) / 3.0 + PI * 0.5
		var fin := _box(_rig, Vector3(0.06, 0.2, 0.3), shell, Vector3(cos(a) * 0.55, 0.5 + sin(a) * 0.55, -0.1))
		fin.rotation.z = a - PI * 0.5
	var back := _sphere(_rig, 0.22, shell, Vector3(0.0, 0.5, -0.42))
	back.scale = Vector3(1.0, 1.0, 0.7)

func _update_enemy(delta: float) -> void:
	var held := position
	super._update_enemy(delta)
	if gravity_normal: # fallen: no chasing or wandering
		position.x = held.x
		position.z = held.z
	_apply_gravity(delta)
	if stun_left > 0.0:
		_update_stunned(delta)
		return
	if _targetable():
		_face(_flat_to_player(), 10.0, delta)
		if _iris_mat != null:
			_iris_mat.emission_energy_multiplier = 2.2 + 1.2 * clampf(1.0 - _fire_t / maxf(star_fire_interval, 0.1), 0.0, 1.0)
	_fire_t -= delta
	if _fire_t <= 0.0 and _targetable():
		_fire_t = maxf(star_fire_interval, 0.1)
		_fire_volley()

## Body collision (enemy_body.gd): a fallen eye stays put in normal gravity, so it blocks but is never shoved along the floor.
func _body_pinned() -> bool:
	return gravity_normal

## The base class holds the eye at hover height; this overrides it with a fall (normal gravity) or a float back up (zero G).
func _apply_gravity(delta: float) -> void:
	if _height < 0.0:
		_height = position.y
	var was_up := _height > 0.0
	if gravity_normal:
		var starting := was_up and _fall_speed <= 0.0
		_fall_speed += FALL_ACCEL * delta
		_height = maxf(_height - _fall_speed * delta, 0.0)
		if starting:
			position.y = _height
			_spark_burst(false) # sparks as the fall starts
		if _height <= 0.0:
			_fall_speed = 0.0
			if was_up:
				position.y = 0.0
				_spark_burst(true) # and the big burst on impact
				_stun(fall_stun_seconds)
	else:
		_fall_speed = 0.0
		_height = move_toward(_height, position.y, RISE_SPEED * delta)
	position.y = _height

# ---------------------------------------------------------------- stunned

func _stun(seconds: float) -> void:
	if not alive or seconds <= 0.0:
		return
	stun_left = seconds
	_touch_cd = maxf(_touch_cd, seconds)
	if _iris_mat != null:
		_iris_mat.emission_energy_multiplier = 0.4
	if _stars != null:
		return
	if StarSource._star_mesh == null:
		StarSource._make_star()
	_stars = Node3D.new()
	_stars.name = "StunStars"
	_stars.position.y = 1.25 * eye_scale
	add_child(_stars)
	for i in 4:
		var a := TAU * i / 4.0
		var s := _mesh(_stars, StarSource._star_mesh, StarSource._star_mat, Vector3(cos(a), 0.0, sin(a)) * 0.6 * eye_scale)
		s.rotation.y = a
		s.scale = Vector3.ONE * 0.05

## Same motion as the hivemind stars: the ring spins, each star spins and bobs, and they shrink as the stun ends.
func _update_stunned(delta: float) -> void:
	stun_left = maxf(stun_left - delta, 0.0)
	_stars.rotation.y += delta * 3.4
	var fade := clampf(stun_left / 0.35, 0.05, 1.0)
	for i in _stars.get_child_count():
		var s := _stars.get_child(i) as Node3D
		s.rotation.y += delta * 4.5
		s.position.y = sin(_time * 4.0 + i * 2.1) * 0.07
		s.scale = Vector3.ONE * move_toward(s.scale.x, fade, delta * 7.0)
	if stun_left <= 0.0:
		_stars.queue_free()
		_stars = null

func _fire_volley() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var start := global_position + Vector3(0.0, 0.5 * eye_scale, 0.0)
	var target := _player_pos() + Vector3(0.0, 0.9, 0.0)
	if start.distance_to(target) > star_range:
		return
	var flat := target - start
	flat.y = 0.0
	var side := Vector3(-flat.z, 0.0, flat.x).normalized() if flat.length_squared() > 0.0001 else Vector3.RIGHT
	var n := maxi(star_count, 1)
	for i in n:
		var off := (float(i) - float(n - 1) * 0.5) * star_spread
		_spawn_star(parent, start, target + side * off)

func _spawn_star(parent: Node, start: Vector3, target: Vector3) -> void:
	var flight := maxf(star_flight_time, 0.05)
	var s := GravityStar.new()
	s.set("velocity", (target - start) / flight)
	s.set("flight_time", flight)
	s.set("contact_damage", star_damage)
	s.set("star_size", star_size)
	s.set("star_color", iris_color)
	s.set("player", player)
	s.set("shooter", self)
	parent.add_child(s)
	s.global_position = start
