extends "res://scripts/zombie_enemy.gd"
## Defrosted specimen (cryo_car_1): a passenger frozen in a cryo-tank. It hangs still in the glowing fluid, coated in ice, until its tank
## shatters; then it steps down out of the pod, stiff and slow, and thaws as it walks (speed comes back over a few seconds, the ice coat
## thins). After that it fights like the zombie it is (Kind.SHAMBLER or Kind.RUNNER). Not a blade target while still inside the tank.

const Look := preload("res://scripts/frozen_look.gd")
const Builder := preload("res://scripts/cryo_car_builder.gd")
const CHILL := Color(0.35, 0.85, 1.0)
const STEP_TIME := 1.4
const THAW_TIME := 3.0

enum Phase { FROZEN, WAKING, STEPPING, THAWING, ACTIVE }

var phase: int = Phase.FROZEN
var _coat: ShaderMaterial
var _full_speed: float = 1.7
var _from: Transform3D
var _to: Vector3
var _yaw: float = 0.0
var _last_pos := Vector3.ZERO
var _side: float = 1.0
var _stuck: float = 0.0

func _ready() -> void:
	super._ready()
	spark_color = Look.ICE_SPARK
	_full_speed = move_speed
	_side = 1.0 if randf() < 0.5 else -1.0
	_coat = Look.coat(_rig, 0.95, 2.2)
	remove_from_group("blade_target") # asleep in its tank
	if _anim != null:
		_anim.pause()

## Called by the car when this specimen's tank shatters: wakes after `delay` s and steps out to `landing`, facing `yaw`.
func emerge(landing: Vector3, delay: float = 0.0, yaw: float = 0.0) -> void:
	if phase != Phase.FROZEN:
		return
	_to = Vector3(landing.x, 0.0, landing.z)
	_yaw = yaw
	_t = -maxf(delay, 0.0)
	phase = Phase.WAKING

func _can_be_hit() -> bool:
	return phase >= Phase.THAWING

## Body collision (enemy_body.gd): no body while sealed in its tank; solid but unpushable while stepping out over the glass.
func _body_active() -> bool:
	return phase != Phase.FROZEN

func _body_pinned() -> bool:
	return phase < Phase.THAWING

func _update_enemy(delta: float) -> void:
	match phase:
		Phase.FROZEN:
			return
		Phase.WAKING:
			if _t < 0.0:
				return
			# a shudder as the ice lets go
			_rig.rotation.z = sin(_t * 45.0) * 0.03 * clampf(1.0 - _t / 0.45, 0.0, 1.0)
			if _t >= 0.45:
				_rig.rotation.z = 0.0
				_from = global_transform
				phase = Phase.STEPPING
				_t = 0.0
				if _anim != null:
					_anim.play(&"run")
					_anim.speed_scale = 0.35
		Phase.STEPPING:
			var u := clampf(_t / STEP_TIME, 0.0, 1.0)
			var e := u * u * (3.0 - 2.0 * u)
			var p := _from.origin.lerp(_to, e)
			p.y = lerpf(_from.origin.y, 0.0, e) + sin(u * PI) * 0.18
			var b := _from.basis.orthonormalized().slerp(Basis(Vector3.UP, _yaw), e)
			global_transform = Transform3D(b, p)
			if u >= 1.0:
				global_transform = Transform3D(Basis(Vector3.UP, _yaw), _to)
				_last_pos = position
				phase = Phase.THAWING
				_t = 0.0
				state = State.CHASE
				add_to_group("blade_target")
				Look.burst(get_parent(), global_position + Vector3(0.0, 0.3, 0.0), false)
				Look.mist(self, Vector3(0.0, 0.8, 0.0), 0.45, 10)
		Phase.THAWING:
			var k := clampf(_t / THAW_TIME, 0.0, 1.0)
			move_speed = _full_speed * lerpf(0.3, 1.0, k)
			if _coat != null:
				_coat.set_shader_parameter("strength", lerpf(0.95, 0.55, k))
			super._update_enemy(delta)
			if k >= 1.0:
				move_speed = _full_speed
				phase = Phase.ACTIVE
		_:
			super._update_enemy(delta)

func _animate(running: bool) -> void:
	super._animate(running)
	if state == State.WINDUP: # the raised claw flares cold instead of toxic
		MixamoModel.glow(_body_mats, CHILL, 0.06 * absf(sin(_t * 14.0)))

func _apply_flash(v: float) -> void:
	super._apply_flash(v * 0.35)
	if _coat != null:
		_coat.set_shader_parameter("flash", v * 0.85)

func _spark_burst(big: bool) -> void:
	super._spark_burst(big)
	Look.burst(get_parent(), get_hit_center(), big)

## Walks round the tanks, dividers and crates; slides sideways along them, and after a while without headway tries the other way.
func _clamp_field() -> void:
	if phase < Phase.THAWING:
		return
	var want := position - _last_pos
	want.y = 0.0
	position = Builder.keep_out(position, 0.42)
	var got := position - _last_pos
	got.y = 0.0
	if want.length() > 0.0005 and got.length() < want.length() * 0.7:
		position += Vector3(-want.z, 0.0, want.x) * _side
		position = Builder.keep_out(position, 0.42)
		_stuck += get_process_delta_time()
		if _stuck > 1.6:
			_stuck = 0.0
			_side = -_side
	position.y = 0.0
	_last_pos = position

func reset_to_idle() -> void:
	if phase < Phase.THAWING:
		return
	super.reset_to_idle()
