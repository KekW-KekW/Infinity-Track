extends "res://scripts/car_enemy_base.gd"
## Doom Car enemies (doom_car_1), code-built placeholders. Original Fire fiends (no copied designs).
##   Kind.CINDER (enemy_doom_cinder): lean horned fiend, fast, claw swipe after a glowing-eye wind-up, short lunge.
##   Kind.HOUND (enemy_doom_hound): low molten hound, very fast, charges in a straight line after a bright telegraph.
##   Kind.BRUTE (enemy_doom_brute): hulking slag-armoured brute, slow, raises both fists (telegraph), then ground slam.
## `enemy_element` is pushed in by the car (doom_car_element, default Fire). Optional models (front +Z, feet y=0):
##   res://assets/enemies/doom_cinder.glb, doom_hound.glb, doom_brute.glb

enum Kind { CINDER, HOUND, BRUTE }
enum State { CHASE, WINDUP, STRIKE, RECOVER }

const MODEL_PATHS := ["res://assets/enemies/doom_cinder.glb", "res://assets/enemies/doom_hound.glb", "res://assets/enemies/doom_brute.glb"]
const EMBER := Color(2.4, 0.5, 0.1)

var kind: int = Kind.CINDER
var move_speed: float = 3.0
var windup_time: float = 0.45
var strike_range: float = 2.3
var recover_time: float = 0.9
var lunge_speed: float = 0.0

var state: int = State.CHASE
var _struck: bool = false
var _arm_r: Node3D
var _arm_l: Node3D
var _eye_mat: StandardMaterial3D

func _ready() -> void:
	model_path = MODEL_PATHS[kind]
	spark_color = Color(2.4, 0.8, 0.2)
	match kind:
		Kind.HOUND:
			model_height = 1.0
			contact_damage = 10.0
			move_speed *= 1.9
			windup_time = 0.4
			strike_range = 4.0
			recover_time = 1.0
			lunge_speed = 14.0
		Kind.BRUTE:
			model_height = 2.5
			contact_damage = 26.0
			move_speed *= 0.5
			windup_time = 1.1
			strike_range = 3.4
			recover_time = 1.8
		_:
			model_height = 1.9
			contact_damage = 12.0
			move_speed *= 1.0
			windup_time = 0.4
			strike_range = 2.4
			recover_time = 0.8
			lunge_speed = 8.0
	_hit_offset = Vector3(0.0, 0.5 if kind == Kind.HOUND else 1.1, 0.0)
	_time = randf() * 3.0
	super._ready()

func _build_placeholder() -> void:
	var hound := kind == Kind.HOUND
	var brute := kind == Kind.BRUTE
	var skin := _mat(Color(0.25, 0.05, 0.04), 0.7, 0.1)
	var plate := _mat(Color(0.12, 0.12, 0.13), 0.4, 0.9)
	var glow := _mat(Color(0.3, 0.05, 0.0), 0.5, 0.0, EMBER, 1.0)
	_eye_mat = _mat(Color(0.2, 0.05, 0.0), 0.5, 0.0, Color(3.0, 1.2, 0.2), 1.5)
	if hound:
		_box(_rig, Vector3(0.5, 0.45, 1.1), skin, Vector3(0.0, 0.55, 0.0))
		_box(_rig, Vector3(0.3, 0.3, 0.4), plate, Vector3(0.0, 0.65, 0.65))
		_box(_rig, Vector3(0.08, 0.06, 0.06), _eye_mat, Vector3(0.0, 0.72, 0.86))
		_box(_rig, Vector3(0.3, 0.1, 0.8), glow, Vector3(0.0, 0.8, -0.05))
		for lx in [-0.2, 0.2]:
			for lz in [-0.4, 0.4]:
				_box(_rig, Vector3(0.1, 0.4, 0.1), plate, Vector3(lx, 0.2, lz))
		return
	var s := 1.4 if brute else 1.0
	_rig.scale = Vector3.ONE * s
	_box(_rig, Vector3(0.6, 0.8, 0.34), skin, Vector3(0.0, 1.1, 0.0))
	_box(_rig, Vector3(0.36, 0.3, 0.3), plate, Vector3(0.0, 0.62, 0.0))
	_box(_rig, Vector3(0.3, 0.3, 0.08), glow, Vector3(0.0, 1.15, 0.2)) # chest furnace
	_sphere(_rig, 0.2, skin, Vector3(0.0, 1.68, 0.05))
	_box(_rig, Vector3(0.28, 0.05, 0.05), _eye_mat, Vector3(0.0, 1.7, 0.22))
	for hx in [-0.13, 0.13]:
		_cyl(_rig, 0.04, 0.3, plate, Vector3(hx, 1.95, 0.0), 0.0) # horns
	if brute:
		_box(_rig, Vector3(1.0, 0.24, 0.6), plate, Vector3(0.0, 1.5, 0.0))
	for side in [-1.0, 1.0]:
		var sd: float = side
		var arm := Node3D.new()
		arm.position = Vector3(0.38 * sd * (1.4 if brute else 1.0), 1.4, 0.0)
		_rig.add_child(arm)
		_box(arm, Vector3(0.16, 0.7, 0.16) if not brute else Vector3(0.3, 0.75, 0.3), skin, Vector3(0.0, -0.32, 0.0))
		_box(arm, Vector3(0.2, 0.12, 0.2), glow, Vector3(0.0, -0.72, 0.04))
		var leg := Node3D.new()
		leg.position = Vector3(0.16 * sd, 0.6, 0.0)
		_rig.add_child(leg)
		_box(leg, Vector3(0.2, 0.6, 0.2), plate, Vector3(0.0, -0.3, 0.0))
		if sd < 0.0:
			_arm_l = arm
		else:
			_arm_r = arm
	_arm_l.rotation.x = -0.8
	_arm_r.rotation.x = -0.8

func _update_enemy(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	match state:
		State.CHASE:
			_face(to_p, 6.0, delta)
			if _arm_l != null:
				var sw := sin(_time * 9.0) * 0.3
				_arm_l.rotation.x = -0.8 + sw
				_arm_r.rotation.x = -0.8 - sw
			if _targetable() and dist > strike_range * 0.7:
				position += to_p.normalized() * move_speed * delta
				_clamp_field()
			if _targetable() and dist <= strike_range:
				state = State.WINDUP
				_t = 0.0
		State.WINDUP:
			_face(to_p, 3.0 if kind != Kind.HOUND else 8.0, delta)
			if _arm_r != null:
				var raise := -3.0 if kind == Kind.BRUTE else -2.4
				_arm_r.rotation.x = lerpf(_arm_r.rotation.x, raise, clampf(8.0 * delta, 0.0, 1.0))
				if kind == Kind.BRUTE:
					_arm_l.rotation.x = lerpf(_arm_l.rotation.x, raise, clampf(8.0 * delta, 0.0, 1.0))
			_eye_mat.emission_energy_multiplier = 1.5 + 6.0 * absf(sin(_t * 16.0))
			if _t >= windup_time:
				state = State.STRIKE
				_t = 0.0
				_struck = false
		State.STRIKE:
			if _arm_r != null:
				_arm_r.rotation.x = lerpf(_arm_r.rotation.x, 0.5, clampf(30.0 * delta, 0.0, 1.0))
				if kind == Kind.BRUTE:
					_arm_l.rotation.x = lerpf(_arm_l.rotation.x, 0.5, clampf(30.0 * delta, 0.0, 1.0))
			if lunge_speed > 0.0 and _t < (0.3 if kind == Kind.HOUND else 0.2):
				position += Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * lunge_speed * delta
				_clamp_field()
			if not _struck and _t >= 0.08:
				_struck = true
				var fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
				var now := _flat_to_player()
				var arc_ok := kind == Kind.BRUTE or now.length() < 1.3 or now.normalized().dot(fwd) > 0.2
				if _targetable() and now.length() <= strike_range + 0.4 and arc_ok and _player_pos().y < 1.8:
					hit_player.emit(self)
			if _t >= 0.35:
				state = State.RECOVER
				_t = 0.0
				_eye_mat.emission_energy_multiplier = 1.5
		State.RECOVER:
			if _arm_r != null:
				_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -0.8, clampf(3.0 * delta, 0.0, 1.0))
				if kind == Kind.BRUTE:
					_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -0.8, clampf(3.0 * delta, 0.0, 1.0))
			if _t >= recover_time:
				state = State.CHASE
				_t = 0.0

func reset_to_idle() -> void:
	super.reset_to_idle()
	state = State.CHASE
