extends "res://scripts/car_enemy_base.gd"
## Shroom Walker (enemy_shroom_walker) for mario_car_1 -- an original teal-capped mushroom critter (no licensed character).
## Marches up and down its lane (z axis) in little hops. If Space Nomad comes within `chase_range` it drifts across lanes toward them
## and keeps marching their way; touching it hurts (short cooldown). Defeating it drops Data Chips (DataChips system + the car's bonus).
## `move_speed` is the car's `shroom_move_speed`. Element: Earth (pushed in by the car).
## Optional model (front +Z, feet at y=0): res://assets/enemies/shroom_walker.glb

var move_speed: float = 2.4
var hop_height: float = 0.35
var hop_rate: float = 2.2
var chase_range: float = 4.5
var march_dir: float = 1.0

var _touch_cd: float = 0.0
var _body: Node3D

func _ready() -> void:
	model_path = "res://assets/enemies/shroom_walker.glb"
	model_height = 0.9
	contact_damage = 8.0
	spark_color = Color(1.0, 2.0, 1.6)
	_hit_offset = Vector3(0.0, 0.45, 0.0)
	hp = maxf(hp, 1.0)
	march_dir = 1.0 if randf() < 0.5 else -1.0
	_time = randf() * 3.0
	super._ready()

func _build_placeholder() -> void:
	var cap := _mat(Color(0.1, 0.72, 0.78), 0.45, 0.05, Color(0.2, 1.4, 1.5), 0.15)
	var spot := _mat(Color(1.0, 0.92, 0.55), 0.5, 0.0)
	var stem := _mat(Color(0.95, 0.88, 0.74), 0.7, 0.0)
	var eye := _mat(Color(1.0, 0.95, 0.4), 0.3, 0.0, Color(2.4, 1.8, 0.4), 1.2)
	var dark := _mat(Color(0.15, 0.1, 0.1), 0.8, 0.0)
	_body = Node3D.new()
	_rig.add_child(_body)
	_cyl(_body, 0.22, 0.42, stem, Vector3(0.0, 0.3, 0.0), 0.28)
	_sphere(_body, 0.5, cap, Vector3(0.0, 0.62, 0.0), 0.62)
	for p in [Vector3(0.0, 0.93, 0.0), Vector3(0.3, 0.8, 0.18), Vector3(-0.3, 0.8, 0.18), Vector3(0.1, 0.78, -0.3)]:
		_sphere(_body, 0.1, spot, p, 0.5)
	for side in [-1.0, 1.0]:
		var s: float = side
		_sphere(_body, 0.06, eye, Vector3(0.1 * s, 0.4, 0.23))
		var brow := _box(_body, Vector3(0.14, 0.03, 0.03), dark, Vector3(0.1 * s, 0.48, 0.24))
		brow.rotation.z = 0.5 * s
		_box(_rig, Vector3(0.2, 0.1, 0.3), dark, Vector3(0.14 * s, 0.05, 0.05)) # feet

func _update_enemy(delta: float) -> void:
	_touch_cd = maxf(_touch_cd - delta, 0.0)
	var cur_speed := move_speed
	var vx := 0.0
	if _targetable() and _flat_to_player().length() <= chase_range:
		var to_p := _flat_to_player()
		vx = clampf(to_p.x, -1.0, 1.0) * move_speed * 0.5
		march_dir = 1.0 if to_p.z >= 0.0 else -1.0
		cur_speed = move_speed * 1.15
	position.x += vx * delta
	position.z += march_dir * cur_speed * delta
	if position.z >= bounds.end.y:
		march_dir = -1.0
	elif position.z <= bounds.position.y:
		march_dir = 1.0
	_clamp_field()
	rotation.y = lerp_angle(rotation.y, atan2(vx * 0.6, march_dir), clampf(8.0 * delta, 0.0, 1.0))
	var hop := absf(sin(_time * hop_rate * PI)) * hop_height
	_rig.position.y = hop
	_hit_offset = Vector3(0.0, 0.45 + hop, 0.0)
	if _body != null:
		var squash := 1.0 - 0.12 * (1.0 - hop / maxf(hop_height, 0.01))
		_body.scale = Vector3(1.0 / squash, squash, 1.0 / squash)
	if _touch_cd <= 0.0 and _targetable():
		var pp := _player_pos()
		if _flat_to_player().length() < 0.95 and absf(pp.y - global_position.y) < 1.3:
			_touch_cd = 1.0
			hit_player.emit(self)
