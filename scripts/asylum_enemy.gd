extends "res://scripts/car_enemy_base.gd"
## Undead Asylum Car enemies (asylum_car_1), code-built placeholders. Original grim-asylum design.
##   Kind.HOLLOW (enemy_asylum_hollow): shackled, hunched inmate with a rusted cleaver. Slow, wide overhead chop after a long wind-up.
##   Kind.KNIGHT (enemy_asylum_knight): armoured warden with a great blade. Slower still, much heavier hit, longer wind-up.
## Every hit also drains OVER CHARGE (the car script applies `stamina_drain`), so trading blows with them is punishing.
## Elements are pushed in by the car (Hollow: Earth, Knight: Fire). Optional models (front +Z, feet at y=0):
##   res://assets/enemies/asylum_hollow.glb, res://assets/enemies/asylum_knight.glb

enum Kind { HOLLOW, KNIGHT }
enum State { WALK, TELEGRAPH, STRIKE, RECOVER }

const MODEL_PATHS := ["res://assets/enemies/asylum_hollow.glb", "res://assets/enemies/asylum_knight.glb"]
const EMBER := Color(2.4, 0.9, 0.3)

var kind: int = Kind.HOLLOW
var move_speed: float = 2.2
var telegraph_time: float = 0.9
var strike_range: float = 2.9
var recover_time: float = 1.5

var state: int = State.WALK
var _struck: bool = false
var _arm_r: Node3D
var _arm_l: Node3D
var _eye_mat: StandardMaterial3D
var _weapon_mat: StandardMaterial3D

func _ready() -> void:
	model_path = MODEL_PATHS[kind]
	model_height = 1.7 if kind == Kind.HOLLOW else 2.1
	spark_color = Color(2.2, 1.2, 0.5)
	if kind == Kind.KNIGHT:
		contact_damage = 24.0
		move_speed *= 0.8
		telegraph_time = 1.25
		strike_range = 3.4
		recover_time = 1.9
	else:
		contact_damage = 14.0
	_hit_offset = Vector3(0.0, 1.0, 0.0)
	super._ready()

func _build_placeholder() -> void:
	var knight := kind == Kind.KNIGHT
	var skin := _mat(Color(0.5, 0.5, 0.45) if not knight else Color(0.28, 0.29, 0.32), 0.7, 0.1 if not knight else 0.8)
	var rag := _mat(Color(0.22, 0.2, 0.17), 0.9, 0.0)
	var iron := _mat(Color(0.18, 0.17, 0.17), 0.5, 0.9)
	_eye_mat = _mat(Color(0.05, 0.02, 0.0), 0.5, 0.0, EMBER, 1.0)
	_weapon_mat = _mat(Color(0.32, 0.28, 0.25), 0.4, 0.9, EMBER, 0.0)
	var scale_k := 1.0 if not knight else 1.2
	_rig.scale = Vector3.ONE * scale_k
	_box(_rig, Vector3(0.52, 0.66, 0.3), skin, Vector3(0.0, 1.1, 0.04)) # torso (hunched forward for the hollow)
	_box(_rig, Vector3(0.44, 0.3, 0.28), rag, Vector3(0.0, 0.72, 0.0)) # hips / tattered cloth
	_box(_rig, Vector3(0.5, 0.5, 0.05), rag, Vector3(0.0, 0.36, 0.1)) # loincloth strip
	var head := _sphere(_rig, 0.19, skin, Vector3(0.0, 1.62, 0.1) if not knight else Vector3(0.0, 1.66, 0.04))
	if knight:
		_box(_rig, Vector3(0.42, 0.34, 0.4), skin, Vector3(0.0, 1.66, 0.04)) # closed great helm
		head.visible = false
		_box(_rig, Vector3(0.7, 0.2, 0.34), iron, Vector3(0.0, 1.45, 0.0)) # pauldrons
		_box(_rig, Vector3(0.26, 0.05, 0.1), _eye_mat, Vector3(0.0, 1.68, 0.25)) # visor slit
	else:
		_box(_rig, Vector3(0.24, 0.04, 0.05), _eye_mat, Vector3(0.0, 1.64, 0.28)) # sunken glow eyes
	for side in [-1.0, 1.0]:
		var s: float = side
		var arm := Node3D.new()
		arm.position = Vector3(0.34 * s, 1.36, 0.0)
		_rig.add_child(arm)
		_box(arm, Vector3(0.14, 0.62, 0.14), skin, Vector3(0.0, -0.28, 0.0))
		_box(arm, Vector3(0.18, 0.08, 0.18), iron, Vector3(0.0, -0.58, 0.0)) # shackle
		var leg := Node3D.new()
		leg.position = Vector3(0.14 * s, 0.62, 0.0)
		_rig.add_child(leg)
		_box(leg, Vector3(0.17, 0.62, 0.17), rag, Vector3(0.0, -0.31, 0.0))
		if s < 0.0:
			_arm_l = arm
		else:
			_arm_r = arm
	# weapon in the right hand
	if knight:
		_box(_arm_r, Vector3(0.1, 0.1, 1.5), _weapon_mat, Vector3(0.0, -0.6, 0.7))
		_box(_arm_l, Vector3(0.1, 0.8, 0.5), iron, Vector3(-0.1, -0.35, 0.2)) # shield slab
	else:
		_box(_arm_r, Vector3(0.08, 0.1, 0.9), _weapon_mat, Vector3(0.0, -0.6, 0.45))
		_box(_arm_r, Vector3(0.1, 0.3, 0.2), iron, Vector3(0.0, -0.6, 0.85)) # cleaver head

func _update_enemy(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	match state:
		State.WALK:
			var sw := sin(_time * 5.0) * 0.4
			_arm_l.rotation.x = sw
			_arm_r.rotation.x = -0.3
			_face(to_p, 3.0, delta)
			if _targetable() and dist > strike_range * 0.75:
				position += to_p.normalized() * move_speed * delta
				_clamp_field()
			if _targetable() and dist <= strike_range:
				state = State.TELEGRAPH
				_t = 0.0
		State.TELEGRAPH:
			_face(to_p, 2.5, delta)
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -2.9, clampf(5.0 * delta, 0.0, 1.0))
			_eye_mat.emission_energy_multiplier = 1.0 + 4.0 * absf(sin(_t * 12.0))
			_weapon_mat.emission_enabled = true
			_weapon_mat.emission_energy_multiplier = 3.0 * minf(_t / telegraph_time, 1.0)
			if _t >= telegraph_time:
				state = State.STRIKE
				_t = 0.0
				_struck = false
		State.STRIKE:
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, 0.5, clampf(30.0 * delta, 0.0, 1.0))
			if not _struck and _t >= 0.08:
				_struck = true
				var fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
				var now := _flat_to_player()
				if _targetable() and now.length() <= strike_range + 0.3 and (now.length() < 1.3 or now.normalized().dot(fwd) > 0.2) and _player_pos().y < 1.8:
					hit_player.emit(self)
			if _t >= 0.3:
				state = State.RECOVER
				_t = 0.0
				_eye_mat.emission_energy_multiplier = 1.0
				_weapon_mat.emission_energy_multiplier = 0.0
		State.RECOVER:
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -0.3, clampf(3.0 * delta, 0.0, 1.0))
			if _t >= recover_time:
				state = State.WALK
				_t = 0.0

func reset_to_idle() -> void:
	super.reset_to_idle()
	state = State.WALK
