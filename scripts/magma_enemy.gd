extends "res://scripts/car_enemy_base.gd"
## Magma Crawler (enemy_magma_crawler) for lava_car_1 -- an original molten rock beetle. Element: Fire (pushed in by the car).
## Idles by wandering, chases Space Nomad inside `chase_range`, and lunges in short bursts. Touching it hurts (cooldown).
## Optional model (front +Z, feet at y=0): res://assets/enemies/magma_crawler.glb

var move_speed: float = 2.8
var chase_range: float = 11.0

var _touch_cd: float = 0.0
var _wander: Vector3 = Vector3.ZERO
var _wander_t: float = 0.0
var _core_mat: StandardMaterial3D

func _ready() -> void:
	model_path = "res://assets/enemies/magma_crawler.glb"
	model_height = 1.1
	contact_damage = 10.0
	spark_color = Color(2.4, 1.0, 0.2)
	_hit_offset = Vector3(0.0, 0.6, 0.0)
	hp = maxf(hp, 1.0)
	_time = randf() * 6.0
	super._ready()

func _build_placeholder() -> void:
	var rock := _mat(Color(0.14, 0.1, 0.09), 0.9, 0.05)
	var magma := _mat(Color(1.0, 0.35, 0.05), 0.4, 0.0, Color(2.6, 0.8, 0.12), 1.6)
	_core_mat = magma
	_box(_rig, Vector3(1.0, 0.55, 1.3), rock, Vector3(0.0, 0.5, 0.0))
	_box(_rig, Vector3(0.7, 0.2, 0.9), magma, Vector3(0.0, 0.82, 0.0))
	_sphere(_rig, 0.3, rock, Vector3(0.0, 0.6, 0.75))
	for side in [-1.0, 1.0]:
		var s: float = side
		_box(_rig, Vector3(0.12, 0.12, 0.06), magma, Vector3(0.12 * s, 0.68, 1.02))
		for k in 3:
			_box(_rig, Vector3(0.14, 0.4, 0.14), rock, Vector3(0.58 * s, 0.2, -0.4 + 0.4 * k))

func _update_enemy(delta: float) -> void:
	_touch_cd = maxf(_touch_cd - delta, 0.0)
	var dir := Vector3.ZERO
	var speed := move_speed
	if _targetable() and _flat_to_player().length() <= chase_range:
		dir = _flat_to_player().normalized()
		speed *= 1.7 if fmod(_time, 1.6) < 0.4 else 0.7
	else:
		_wander_t -= delta
		if _wander_t <= 0.0:
			var a := randf() * TAU
			_wander = Vector3(cos(a), 0.0, sin(a))
			_wander_t = randf_range(1.2, 2.8)
		dir = _wander * 0.5
	position += dir * speed * delta
	_clamp_field()
	if dir.length_squared() > 0.01:
		_face(dir, 8.0, delta)
	_rig.position.y = absf(sin(_time * 6.0)) * 0.05
	if _touch_cd <= 0.0 and _targetable():
		var pp := _player_pos()
		if _flat_to_player().length() < 1.1 and absf(pp.y - global_position.y) < 1.5:
			_touch_cd = 1.0
			hit_player.emit(self)
