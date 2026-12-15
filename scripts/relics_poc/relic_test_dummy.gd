extends "res://scripts/car_enemy_base.gd"
## Sparring Drone for the relics_poc sandbox (relics_poc_test.tscn only; it is in no live car). A hovering training bot with
## plenty of HP so damage-over-time, slows, pulls and freezes can be watched. It drifts toward Space Nomad inside
## `chase_range`, holds at arm's length and gives a light tap on contact. Built on car_enemy_base.gd, so it obeys the same
## contract as every live enemy: blade_target group, take_hit, get_hit_center, Data Chips on death, enemy-to-enemy collision.

var move_speed: float = 1.3
var chase_range: float = 14.0
var hold_distance: float = 1.6
var max_hp: float = 40.0

var _touch_cd: float = 0.0
var _ring: MeshInstance3D
var _core_mat: StandardMaterial3D

func _ready() -> void:
	hp = max_hp
	_hit_offset = Vector3(0.0, 1.15, 0.0)
	_time = randf() * 6.0
	super._ready()

func _build_placeholder() -> void:
	var accent: Color = Elements.element_color(enemy_element) if enemy_element != "" else Color(0.3, 0.9, 1.0)
	spark_color = Color(accent.r * 2.0, accent.g * 2.0, accent.b * 2.0)
	var hull := _mat(Color(0.2, 0.23, 0.28), 0.35, 0.85)
	var dark := _mat(Color(0.07, 0.08, 0.1), 0.5, 0.7)
	var plate := _mat(Color(0.42, 0.45, 0.5), 0.3, 0.9)
	_core_mat = _mat(Color(0.05, 0.05, 0.06), 0.3, 0.2, accent, 2.4)
	var glow := _neon_mat(Color(accent.r * 1.8, accent.g * 1.8, accent.b * 1.8))
	# thruster skirt and exhaust
	_cyl(_rig, 0.32, 0.18, dark, Vector3(0.0, 0.42, 0.0), 0.2)
	_cyl(_rig, 0.17, 0.03, glow, Vector3(0.0, 0.32, 0.0))
	for i in 4:
		var a := TAU * float(i) / 4.0 + PI * 0.25
		var fin := _box(_rig, Vector3(0.05, 0.2, 0.16), hull, Vector3(cos(a) * 0.3, 0.44, sin(a) * 0.3))
		fin.rotation.y = -a
	# armoured torso
	var torso := CapsuleMesh.new()
	torso.radius = 0.29
	torso.height = 0.92
	_mesh(_rig, torso, hull, Vector3(0.0, 0.98, 0.0))
	_box(_rig, Vector3(0.44, 0.36, 0.12), plate, Vector3(0.0, 1.08, 0.23)) # chest plate
	_box(_rig, Vector3(0.3, 0.05, 0.13), dark, Vector3(0.0, 0.86, 0.24))
	_sphere(_rig, 0.1, _core_mat, Vector3(0.0, 1.1, 0.3)) # element core
	var core_ring := TorusMesh.new()
	core_ring.inner_radius = 0.1
	core_ring.outer_radius = 0.135
	var cr := _mesh(_rig, core_ring, dark, Vector3(0.0, 1.1, 0.295))
	cr.rotation.x = PI * 0.5
	_box(_rig, Vector3(0.1, 0.5, 0.2), dark, Vector3(0.0, 1.05, -0.3)) # spine pack
	_box(_rig, Vector3(0.03, 0.34, 0.03), glow, Vector3(0.0, 1.05, -0.41))
	# shoulders, arms, forearm baffles
	for side in [-1.0, 1.0]:
		var s: float = side
		_sphere(_rig, 0.16, plate, Vector3(0.42 * s, 1.28, 0.0), 0.8)
		_cyl(_rig, 0.065, 0.42, dark, Vector3(0.46 * s, 0.98, 0.0))
		_sphere(_rig, 0.08, hull, Vector3(0.46 * s, 0.76, 0.0))
		var fore := _box(_rig, Vector3(0.09, 0.36, 0.16), hull, Vector3(0.47 * s, 0.6, 0.06))
		fore.rotation.x = -0.35
		_box(_rig, Vector3(0.02, 0.26, 0.02), glow, Vector3(0.52 * s, 0.6, 0.1))
	# head: sensor dome, visor, antenna
	_cyl(_rig, 0.1, 0.1, dark, Vector3(0.0, 1.5, 0.0))
	_sphere(_rig, 0.2, hull, Vector3(0.0, 1.66, 0.0), 0.9)
	_box(_rig, Vector3(0.3, 0.065, 0.1), glow, Vector3(0.0, 1.67, 0.14))
	_box(_rig, Vector3(0.34, 0.03, 0.14), dark, Vector3(0.0, 1.73, 0.13))
	_cyl(_rig, 0.012, 0.26, plate, Vector3(0.12, 1.92, -0.05))
	_sphere(_rig, 0.028, glow, Vector3(0.12, 2.06, -0.05))
	# gyro ring round the waist
	var ring := TorusMesh.new()
	ring.inner_radius = 0.4
	ring.outer_radius = 0.44
	_ring = _mesh(_rig, ring, glow, Vector3(0.0, 0.62, 0.0))

func _update_enemy(delta: float) -> void:
	_touch_cd = maxf(_touch_cd - delta, 0.0)
	_rig.position.y = 0.12 + sin(_time * 2.4) * 0.07
	if _ring != null:
		_ring.rotation = Vector3(sin(_time * 1.3) * 0.25, _time * 1.6, cos(_time * 1.1) * 0.25)
	if not _targetable():
		return
	var to := _flat_to_player()
	var dist := to.length()
	if dist > chase_range:
		return
	_face(to, 6.0, delta)
	if dist > hold_distance:
		position += to.normalized() * move_speed * delta
		_clamp_field()
	if _touch_cd <= 0.0 and dist < 1.0 and absf(_player_pos().y - global_position.y) < 1.5:
		_touch_cd = 1.6
		hit_player.emit(self)
