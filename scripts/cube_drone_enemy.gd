extends "res://scripts/car_enemy_base.gd"
## Cube Drone (enemy_cube_drone) for blocky_car_1 -- an original floating neon cube with orbiting mini-cubes (no licensed design).
## Hovers on a bobbing cycle, drifts toward Space Nomad inside `chase_range` (else wanders between its patrol corners), then
## dashes at them in short stepped bursts. Touching it hurts (cooldown). Defeating it drops Data Chips (DataChips + the car's bonus).
## Element: Earth (pushed in by the car). Optional model (front +Z, feet at y=0): res://assets/enemies/cube_drone.glb

var move_speed: float = 2.6
var chase_range: float = 9.0
var hover_height: float = 0.55

var _touch_cd: float = 0.0
var _wander: Vector3 = Vector3.ZERO
var _wander_t: float = 0.0
var _orbiters: Array = []
var _core: Node3D

func _ready() -> void:
	model_path = "res://assets/enemies/cube_drone.glb"
	model_height = 1.0
	contact_damage = 8.0
	spark_color = Color(1.0, 2.2, 1.2)
	_hit_offset = Vector3(0.0, 0.9, 0.0)
	hp = maxf(hp, 1.0)
	_time = randf() * 6.0
	super._ready()

func _build_placeholder() -> void:
	var shell := _mat(Color(0.18, 0.5, 0.2), 0.7, 0.1, Color(0.1, 0.9, 0.3), 0.25)
	var plate := _mat(Color(0.35, 0.26, 0.16), 0.8, 0.0)
	var eye := _mat(Color(1.0, 0.3, 1.0), 0.3, 0.0, Color(2.6, 0.4, 2.4), 1.4)
	var mini := _mat(Color(0.1, 0.9, 1.0), 0.4, 0.2, Color(0.2, 1.8, 2.2), 0.9)
	_core = Node3D.new()
	_rig.add_child(_core)
	_box(_core, Vector3(0.7, 0.7, 0.7), shell, Vector3(0.0, 0.0, 0.0))
	_box(_core, Vector3(0.72, 0.16, 0.72), plate, Vector3(0.0, 0.2, 0.0))
	_box(_core, Vector3(0.72, 0.16, 0.72), plate, Vector3(0.0, -0.2, 0.0))
	for side in [-1.0, 1.0]:
		var s: float = side
		_box(_core, Vector3(0.14, 0.14, 0.05), eye, Vector3(0.17 * s, 0.02, 0.36))
	for i in 3:
		var o := Node3D.new()
		_core.add_child(o)
		_box(o, Vector3(0.16, 0.16, 0.16), mini, Vector3(0.62, 0.0, 0.0))
		o.rotation.y = TAU * float(i) / 3.0
		_orbiters.append(o)

func _update_enemy(delta: float) -> void:
	_touch_cd = maxf(_touch_cd - delta, 0.0)
	var dir := Vector3.ZERO
	var speed := move_speed
	if _targetable() and _flat_to_player().length() <= chase_range:
		dir = _flat_to_player().normalized()
		# stepped dash: surges in blocky pulses instead of smooth glide
		speed *= 1.6 if fmod(_time, 1.2) < 0.35 else 0.55
	else:
		_wander_t -= delta
		if _wander_t <= 0.0:
			var a := randf() * TAU
			_wander = Vector3(cos(a), 0.0, sin(a))
			_wander_t = randf_range(1.2, 2.6)
		dir = _wander * 0.5
	position += dir * speed * delta
	_clamp_field()
	if dir.length_squared() > 0.01:
		_face(dir, 8.0, delta)
	_rig.position.y = hover_height + sin(_time * 3.0) * 0.12
	_hit_offset = Vector3(0.0, _rig.position.y + 0.1, 0.0)
	if _core != null:
		_core.rotation.y += delta * 1.2
	for i in _orbiters.size():
		var o: Node3D = _orbiters[i]
		o.rotation.y += delta * 3.5
	if _touch_cd <= 0.0 and _targetable():
		var pp := _player_pos()
		if _flat_to_player().length() < 0.95 and absf(pp.y - global_position.y) < 1.5:
			_touch_cd = 1.0
			hit_player.emit(self)
