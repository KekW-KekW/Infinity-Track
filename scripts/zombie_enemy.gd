extends "res://scripts/car_enemy_base.gd"
## Zombie Car enemies (zombie_car_1), code-built placeholders. Original design: infected passengers of a sealed cyber-train.
##   Kind.SHAMBLER (enemy_zombie_shambler): slow, lurching passenger. Short swipe after a brief wind-up.
##   Kind.RUNNER (enemy_zombie_runner): fast, fragile "sprinter". Lunges at Space Nomad from a distance.
##   Kind.BRUTE (enemy_zombie_brute): bloated, armoured conductor. Slow, tanky, one heavy overhead slam.
## Elements are pushed in by the car (Earth). Looks: four Mixamo zombie characters, varied across the car. Their
## clips ("run", "idle", "attack") are built by scripts/tools/build_zombie_models.gd into assets/enemies/zombie/.
## Without those files the code-built placeholder is used.

enum Kind { SHAMBLER, RUNNER, BRUTE }
enum State { CHASE, WINDUP, STRIKE, RECOVER }

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const ANIM_DIR := "res://assets/enemies/zombie/"
## 0 Zombiegirl, 1 Yaku, 2 Copzombie, 3 Warzombie. Shamblers cycle through all four.
const RUNNER_LOOKS := [0, 1]
const BRUTE_LOOKS := [3, 2]
## Ground speed (m/s) at which the Running clip plays at normal speed.
const RUN_CLIP_SPEED := 3.6
const TOXIC := Color(0.6, 2.2, 0.5)

var kind: int = Kind.SHAMBLER
var move_speed: float = 1.7
var windup_time: float = 0.5
var strike_range: float = 2.0
var recover_time: float = 1.0
var lunge_speed: float = 0.0

var state: int = State.CHASE
var _struck: bool = false
var _arm_r: Node3D
var _arm_l: Node3D
var _eye_mat: StandardMaterial3D
var _anim: AnimationPlayer
var _body_mats: Array[StandardMaterial3D] = []
var _attack_hit_time: float = 0.6
var _anim_state: int = -1

func _ready() -> void:
	spark_color = Color(0.7, 2.0, 0.5)
	match kind:
		Kind.RUNNER:
			model_height = 1.6
			contact_damage = 8.0
			move_speed *= 2.4
			windup_time = 0.28
			strike_range = 2.6
			recover_time = 0.9
			lunge_speed = 9.0
		Kind.BRUTE:
			model_height = 2.3
			contact_damage = 22.0
			move_speed *= 0.7
			windup_time = 1.0
			strike_range = 3.0
			recover_time = 1.7
		_:
			model_height = 1.75
			contact_damage = 11.0
	_hit_offset = Vector3(0.0, 1.0, 0.0)
	_time = randf() * 3.0
	super._ready()

func _attach_model() -> bool:
	var index := int(String(name).get_slice("_", String(name).get_slice_count("_") - 1))
	var look := index % 4
	if kind == Kind.RUNNER:
		look = RUNNER_LOOKS[index % RUNNER_LOOKS.size()]
	elif kind == Kind.BRUTE:
		look = BRUTE_LOOKS[index % BRUTE_LOOKS.size()]
	var lib_path := ANIM_DIR + "zombie_%d.res" % look
	if not ResourceLoader.exists(lib_path):
		return false
	var lib := load(lib_path) as AnimationLibrary
	var model := String(lib.get_meta("model", ""))
	if not ResourceLoader.exists(model):
		return false
	var inst := (load(model) as PackedScene).instantiate() as Node3D
	_rig.add_child(MixamoModel.fit(inst, model_height))
	if kind == Kind.BRUTE:
		_rig.scale = Vector3(1.15, 1.0, 1.15) # bloated
	for old in inst.find_children("*", "AnimationPlayer", true, false):
		old.free()
	_anim = AnimationPlayer.new()
	inst.add_child(_anim)
	_anim.add_animation_library(&"", lib)
	_anim.playback_default_blend_time = 0.15
	_attack_hit_time = float(lib.get_meta("attack_hit_time", 0.6))
	_body_mats = MixamoModel.own_materials(inst)
	for m in _body_mats:
		_flash_entries.append({"mat": m, "color": Color(0, 0, 0), "energy": 0.0})
	# Stand-ins so the attack code below can keep posing "arms" and flaring "eyes".
	_arm_l = Node3D.new()
	_arm_r = Node3D.new()
	_rig.add_child(_arm_l)
	_rig.add_child(_arm_r)
	_eye_mat = StandardMaterial3D.new()
	_anim.play(&"idle")
	_anim.seek(randf() * _anim.current_animation_length, true)
	return true

## Plays the clip that matches the AI state; the AI itself does not depend on it.
func _animate(running: bool) -> void:
	if _anim == null:
		return
	match state:
		State.CHASE:
			if running:
				if _anim.current_animation != "run":
					_anim.play(&"run")
				_anim.speed_scale = clampf(move_speed / RUN_CLIP_SPEED, 0.55, 1.3)
			elif _anim.current_animation != "idle":
				_anim.speed_scale = 1.0
				_anim.play(&"idle")
		State.WINDUP:
			if _anim_state != State.WINDUP:
				# Timed so the claw lands on the frame the damage is dealt.
				_anim.stop()
				_anim.speed_scale = _attack_hit_time / (windup_time + 0.08)
				_anim.play(&"attack")
			MixamoModel.glow(_body_mats, TOXIC, 0.035 * absf(sin(_t * 14.0)))
		State.RECOVER:
			if _anim.current_animation == "":
				_anim.speed_scale = 1.0
				_anim.play(&"idle")
	if _anim_state == State.WINDUP and state != State.WINDUP:
		MixamoModel.glow(_body_mats, TOXIC, 0.0)
	_anim_state = state

func _build_placeholder() -> void:
	var runner := kind == Kind.RUNNER
	var brute := kind == Kind.BRUTE
	var skin := _mat(Color(0.42, 0.55, 0.38) if not brute else Color(0.36, 0.45, 0.3), 0.8, 0.0)
	var cloth := _mat(Color(0.18, 0.2, 0.26) if not brute else Color(0.2, 0.17, 0.12), 0.9, 0.0)
	var plate := _mat(Color(0.2, 0.2, 0.22), 0.5, 0.8)
	_eye_mat = _mat(Color(0.03, 0.08, 0.02), 0.5, 0.0, TOXIC, 1.2)
	var wound := _mat(Color(0.3, 0.05, 0.05), 0.6, 0.0, Color(1.2, 0.1, 0.1), 0.4)
	_rig.scale = Vector3.ONE * (1.35 if brute else (0.92 if runner else 1.0))
	var lean := 0.25 if runner else 0.12
	_rig.rotation.x = lean
	_box(_rig, Vector3(0.5, 0.64, 0.28) if not brute else Vector3(0.72, 0.8, 0.4), cloth, Vector3(0.0, 1.1, 0.0))
	_box(_rig, Vector3(0.2, 0.2, 0.05), wound, Vector3(0.1, 1.15, 0.15))
	_box(_rig, Vector3(0.42, 0.28, 0.26), cloth, Vector3(0.0, 0.7, 0.0))
	_sphere(_rig, 0.19, skin, Vector3(0.0, 1.6, 0.08))
	_box(_rig, Vector3(0.26, 0.05, 0.05), _eye_mat, Vector3(0.0, 1.64, 0.25))
	if brute:
		_box(_rig, Vector3(0.9, 0.2, 0.5), plate, Vector3(0.0, 1.5, 0.0)) # welded shoulder armour
		_box(_rig, Vector3(0.5, 0.5, 0.1), plate, Vector3(0.0, 1.05, 0.22)) # chest plate
	for side in [-1.0, 1.0]:
		var s: float = side
		var arm := Node3D.new()
		arm.position = Vector3(0.33 * s * (1.5 if brute else 1.0), 1.36, 0.0)
		_rig.add_child(arm)
		_box(arm, Vector3(0.14, 0.6, 0.14) if not brute else Vector3(0.26, 0.7, 0.26), skin, Vector3(0.0, -0.28, 0.0))
		_box(arm, Vector3(0.12, 0.1, 0.1), skin, Vector3(0.0, -0.62, 0.05))
		var leg := Node3D.new()
		leg.position = Vector3(0.14 * s, 0.6, 0.0)
		_rig.add_child(leg)
		_box(leg, Vector3(0.17, 0.6, 0.17), cloth, Vector3(0.0, -0.3, 0.0))
		if s < 0.0:
			_arm_l = arm
		else:
			_arm_r = arm
	_arm_l.rotation.x = -1.2
	_arm_r.rotation.x = -1.2

func _update_enemy(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	match state:
		State.CHASE:
			var sw := sin(_time * (12.0 if kind == Kind.RUNNER else 5.0)) * 0.25
			_arm_l.rotation.x = -1.2 + sw
			_arm_r.rotation.x = -1.2 - sw
			_face(to_p, 4.0, delta)
			if _targetable() and dist > strike_range * 0.7:
				position += to_p.normalized() * move_speed * delta
				_clamp_field()
			if _targetable() and dist <= strike_range:
				state = State.WINDUP
				_t = 0.0
			_animate(_targetable() and dist > strike_range * 0.7)
			return
		State.WINDUP:
			_face(to_p, 4.0, delta)
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -2.6, clampf(8.0 * delta, 0.0, 1.0))
			_eye_mat.emission_energy_multiplier = 1.2 + 4.0 * absf(sin(_t * 14.0))
			if _t >= windup_time:
				state = State.STRIKE
				_t = 0.0
				_struck = false
		State.STRIKE:
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, 0.4, clampf(30.0 * delta, 0.0, 1.0))
			if lunge_speed > 0.0 and _t < 0.2:
				position += Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * lunge_speed * delta
				_clamp_field()
			if not _struck and _t >= 0.08:
				_struck = true
				var fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
				var now := _flat_to_player()
				if _targetable() and now.length() <= strike_range + 0.4 and (now.length() < 1.3 or now.normalized().dot(fwd) > 0.2) and _player_pos().y < 1.8:
					hit_player.emit(self)
			if _t >= 0.3:
				state = State.RECOVER
				_t = 0.0
				_eye_mat.emission_energy_multiplier = 1.2
		State.RECOVER:
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -1.2, clampf(3.0 * delta, 0.0, 1.0))
			if _t >= recover_time:
				state = State.CHASE
				_t = 0.0
	_animate(false)

func reset_to_idle() -> void:
	super.reset_to_idle()
	state = State.CHASE
	_animate(false)
