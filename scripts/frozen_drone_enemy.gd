extends "res://scripts/car_enemy_base.gd"
## Frozen sentry drone (Broken Car): the tutorial's `drone enemy`, iced over. It drops out of a roof vent or flies in through the breach
## when Space Nomad comes near, hovers and sways like in the tutorial, then drifts at him; touching it hurts, as in the tutorial.

enum State { STOWED, DEPLOY, HOVER, RECOIL }

const Look := preload("res://scripts/frozen_look.gd")
const Floor := preload("res://scripts/broken_car_builder.gd")
const DRONE_MODEL := "res://assets/hub/drone_enemy.glb"
const TOUCH_RADIUS := 1.15

var drone_scale: float = 0.9
var move_speed: float = 2.6
var aggro_range: float = 18.0
var tint_strength: float = 0.75
## Where it waits (inside a vent or out in the storm) and where it comes to a stop.
var hatch: Vector3 = Vector3.ZERO
var post: Vector3 = Vector3.ZERO
var deploy_range: float = 11.5
var wreckage: Array = []

var state: int = State.STOWED
var _coat: ShaderMaterial
var _body: Node3D
var _base: Vector3
var _phase: float = 0.0
var _fuse: float = -1.0
var _away := Vector3.ZERO
var _side: float = 1.0
var _blocked: float = 0.0

func _ready() -> void:
	contact_damage = 10.0
	spark_color = Look.ICE_SPARK
	_hit_offset = Vector3.ZERO
	_phase = randf() * TAU
	_side = 1.0 if randf() < 0.5 else -1.0
	super._ready()
	position = hatch
	_base = hatch
	visible = false

func _attach_model() -> bool:
	var ps := load(DRONE_MODEL) as PackedScene if ResourceLoader.exists(DRONE_MODEL) else null
	if ps == null:
		return false
	_body = Node3D.new()
	_body.scale = Vector3.ONE * drone_scale
	_rig.add_child(_body)
	var inst := ps.instantiate() as Node3D
	_body.add_child(inst)
	for ap: AnimationPlayer in inst.find_children("*", "AnimationPlayer", true, false):
		if ap.get_animation_list().size() > 0:
			var clip := ap.get_animation_list()[0]
			ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			ap.play(clip)
	_dress()
	return true

func _build_placeholder() -> void:
	_body = Node3D.new()
	_rig.add_child(_body)
	_sphere(_body, 0.42, _mat(Color(0.1, 0.12, 0.16), 0.35, 0.75), Vector3.ZERO)
	_dress()

func _dress() -> void:
	_coat = Look.coat(_body, tint_strength, 2.0)
	if tint_strength > 0.0:
		var f := 0.7 + 0.4 * tint_strength
		for q: Array in [[Vector3(0.1, 0.3, 0.05), Vector3(0.15, 0, -0.2), 0.34, 0], [Vector3(-0.24, 0.2, -0.16), Vector3(-0.5, 0, 0.8), 0.24, 1], [Vector3(0.26, 0.12, -0.2), Vector3(-0.8, 0, -0.9), 0.22, 2]]:
			Look.add_crystals(_body, q[0], q[1], float(q[2]) * f, q[3])
		for k in 5: # icicles off the belly
			var a := TAU * k / 5.0
			Look.add_crystals(_body, Vector3(cos(a) * 0.2, -0.28, sin(a) * 0.2), Vector3(PI + 0.1 * cos(a), 0, 0.1 * sin(a)), (0.2 + 0.1 * (k % 2)) * f, 2)
	Look.mist(self, Vector3(0, -0.2, 0), 0.4, int(14.0 * tint_strength) + 2)
	var l := OmniLight3D.new()
	l.light_color = Color(0.4, 0.85, 1.0)
	l.light_energy = 1.1
	l.omni_range = 3.4
	add_child(l)

func _can_be_hit() -> bool:
	return state != State.STOWED

## Leaves its vent after `delay` seconds.
func deploy(delay: float = 0.0) -> void:
	if state == State.STOWED and _fuse < 0.0:
		_fuse = delay

func _update_enemy(delta: float) -> void:
	_body.rotation.y += delta * 1.1
	match state:
		State.STOWED:
			if _fuse < 0.0:
				var d := _player_pos() - post
				if _targetable() and Vector2(d.x, d.z).length() < deploy_range:
					deploy(randf_range(0.1, 0.7))
				return
			_fuse -= delta
			if _fuse <= 0.0:
				state = State.DEPLOY
				_t = 0.0
				visible = true
				Look.burst(get_parent(), hatch, true)
		State.DEPLOY:
			var u := clampf(_t / 1.15, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - u, 3.0)
			_base = hatch.lerp(post, e)
			if absf(hatch.x - post.x) > 4.0: # in through the breach: a swoop instead of a drop
				_base.y += sin(u * PI) * 0.9
			_rig.rotation.z = sin(u * PI * 3.0) * 0.5 * (1.0 - u)
			if u >= 1.0:
				state = State.HOVER
				_t = 0.0
		State.HOVER:
			var to := _flat_to_player()
			var d := to.length()
			if _targetable() and d < aggro_range and _t > 0.4:
				var from := _base
				var go := to.normalized() * move_speed * delta
				_base += go
				_stay_inside()
				if Vector2(_base.x - from.x, _base.z - from.z).length() < go.length() * 0.7: # drift round whatever is in the way
					_base += Vector3(-go.z, 0.0, go.x) * _side
					_blocked += delta
					if _blocked > 1.8:
						_blocked = 0.0
						_side = -_side
				_base.y = lerpf(_base.y, 1.05, clampf(1.5 * delta, 0.0, 1.0))
				if d < TOUCH_RADIUS and _player_pos().y < 1.6:
					hit_player.emit(self)
					_away = -to.normalized() if d > 0.01 else Vector3.BACK
					state = State.RECOIL
					_t = 0.0
			else: # patrol sway, as in the tutorial
				_base.x += cos(_time * 0.8 + _phase) * 1.1 * delta
			_stay_inside()
		State.RECOIL:
			_base += _away * 5.0 * maxf(1.0 - _t * 1.6, 0.0) * delta
			_stay_inside()
			if _t > 1.3:
				state = State.HOVER
				_t = 0.0
	position = _base + Vector3(0, sin(_time * 2.4 + _phase) * 0.12, 0)
	if state != State.DEPLOY:
		_rig.rotation.z = lerpf(_rig.rotation.z, sin(_time * 1.7 + _phase) * 0.08, clampf(5.0 * delta, 0.0, 1.0))

## Body collision (enemy_body.gd): stowed drones are hidden (no body); while swooping out of the hatch they cannot be shoved.
func _body_pinned() -> bool:
	return state != State.HOVER and state != State.RECOIL

## The drone's position is rebuilt from _base every frame, so a push moves _base.
func _body_push(offset: Vector3) -> void:
	var par := get_parent() as Node3D
	var off := par.global_basis.inverse() * offset if par != null else offset
	_base += Vector3(off.x, 0.0, off.z)
	_stay_inside()
	position = Vector3(_base.x, position.y, _base.z)

func _stay_inside() -> void:
	var y := _base.y
	_base = Floor.keep_on_floor(_base, 0.5, wreckage)
	_base.y = y

func _on_hit() -> void:
	_base += -_flat_to_player().normalized() * 0.35
	_stay_inside()

func _apply_flash(v: float) -> void:
	super._apply_flash(v)
	if _coat != null:
		_coat.set_shader_parameter("flash", v * 0.85)
	if _body != null:
		_body.scale = Vector3.ONE * drone_scale * (1.0 + 0.2 * v)

func _spark_burst(big: bool) -> void:
	super._spark_burst(big)
	Look.burst(get_parent(), get_hit_center(), big)

func reset_to_idle() -> void:
	super.reset_to_idle()
	if state == State.RECOIL:
		state = State.HOVER
