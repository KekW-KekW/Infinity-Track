extends "res://scripts/car_enemy_base.gd"
## Cryo-Drone (cryo_car_1): a frost-coated hover drone parked up among the ceiling pipes. When its bay wakes (a tank breaks nearby or
## Space Nomad walks under it) it shakes the ice off, drops to blade height and circles him, then its eye flares and it rams.
## It hovers low enough that the Laser Light Blade reaches it.

enum State { DOCKED, DEPLOY, CIRCLE, WINDUP, DIVE, RECOIL }

const Models := preload("res://scripts/cryo_models.gd")
const Builder := preload("res://scripts/cryo_car_builder.gd")
const Look := preload("res://scripts/frozen_look.gd")
const HOVER_Y := 1.9

var move_speed: float = 3.4
var wake_range: float = 8.5
var drone_scale: float = 1.0

var state: int = State.DOCKED
var _base := Vector3.ZERO
var _orbit: float = 1.0
var _phase: float = 0.0
var _dive_dir := Vector3.ZERO
var _hit_done: bool = false
var _body: Node3D
var _eye: StandardMaterial3D
var _coat: ShaderMaterial
var _light: OmniLight3D
var _jet: CPUParticles3D
var _fuse: float = -1.0
var _wait: float = 2.4

func _ready() -> void:
	contact_damage = 9.0
	spark_color = Look.ICE_SPARK
	_hit_offset = Vector3.ZERO
	_phase = randf() * TAU
	_orbit = 1.0 if randf() < 0.5 else -1.0
	super._ready()
	remove_from_group("blade_target")
	_base = position

func _attach_model() -> bool:
	var parts := Models.drone()
	_body = Node3D.new()
	_body.scale = Vector3.ONE * drone_scale
	_rig.add_child(_body)
	_eye = _mat(Color(0.2, 0.85, 1.0), 0.2, 0.0, Color(0.3, 1.3, 2.2), 1.2)
	var mats := {
		"shell": _mat(Color(0.82, 0.88, 0.94), 0.3, 0.55),
		"plate": _mat(Color(0.5, 0.6, 0.7), 0.35, 0.7),
		"joint": _mat(Color(0.1, 0.12, 0.15), 0.5, 0.4),
		"steel": _mat(Color(0.6, 0.65, 0.72), 0.3, 0.85),
		"eye": _eye,
	}
	var b := MeshInstance3D.new()
	b.mesh = parts["body"]
	Models.dress(b, mats)
	_body.add_child(b)
	var ex := MeshInstance3D.new()
	ex.mesh = parts["exhaust"]
	ex.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(ex)
	_coat = Look.coat(_body, 0.85, 2.0)
	# frost jet out of the nozzle
	_jet = CPUParticles3D.new()
	_jet.amount = 14
	_jet.lifetime = 0.5
	_jet.local_coords = false
	_jet.direction = Vector3(0.0, 0.0, -1.0)
	_jet.spread = 12.0
	_jet.initial_velocity_min = 1.6
	_jet.initial_velocity_max = 2.6
	_jet.gravity = Vector3.ZERO
	_jet.scale_amount_min = 0.3
	_jet.scale_amount_max = 0.8
	_jet.color_ramp = Look.fade(0.45)
	var q := QuadMesh.new()
	q.size = Vector2(0.22, 0.22)
	q.material = Look.puff_material(Color(0.7, 0.92, 1.0))
	_jet.mesh = q
	_jet.position = Vector3(0.0, 0.0, -0.72) * drone_scale
	_jet.emitting = false
	_body.add_child(_jet)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.4, 0.85, 1.0)
	_light.light_energy = 0.25
	_light.omni_range = 3.0
	_light.position = Vector3(0.0, 0.0, 0.6)
	add_child(_light)
	return true

## Wakes the drone (after `delay` s) if it is still parked.
func deploy(delay: float = 0.0) -> void:
	if state == State.DOCKED and _fuse < 0.0:
		_fuse = maxf(delay, 0.0)

func _can_be_hit() -> bool:
	return state != State.DOCKED and state != State.DEPLOY

## Body collision (enemy_body.gd): no body while docked; solid but unpushable while it lifts off.
func _body_active() -> bool:
	return state != State.DOCKED

func _body_pinned() -> bool:
	return state == State.DEPLOY

func _update_enemy(delta: float) -> void:
	match state:
		State.DOCKED:
			_rig.rotation.z = sin(_time * 0.6 + _phase) * 0.03
			if _fuse < 0.0:
				if _targetable() and _flat_to_player().length() < wake_range:
					deploy(randf_range(0.0, 0.4))
				return
			_fuse -= delta
			_rig.rotation.z = sin(_time * 40.0) * 0.08 # rattles the ice loose
			if _fuse <= 0.0:
				state = State.DEPLOY
				_t = 0.0
				Look.burst(get_parent(), global_position + Vector3(0.0, 0.2, 0.0), true)
				_jet.emitting = true
				var tw := create_tween()
				tw.tween_property(_coat, "shader_parameter/strength", 0.35, 0.8)
				tw.parallel().tween_property(_light, "light_energy", 1.2, 0.6)
			return
		State.DEPLOY:
			var u := clampf(_t / 1.2, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - u, 3.0)
			position.y = lerpf(_base.y, HOVER_Y, e)
			_rig.rotation.x = sin(u * PI) * 0.6
			_face(_flat_to_player(), 3.0, delta)
			if u >= 1.0:
				state = State.CIRCLE
				_t = 0.0
				add_to_group("blade_target")
			return
		State.CIRCLE:
			var to := _flat_to_player()
			var d := to.length()
			var want := Vector3.ZERO
			if _targetable():
				var tangent := Vector3(-to.z, 0.0, to.x).normalized() * _orbit
				var radial := to.normalized() * clampf(d - 3.6, -1.0, 1.0)
				want = (tangent * 0.8 + radial).normalized() * move_speed
				_face(to, 6.0, delta)
				if _t > _wait and d < 6.0:
					state = State.WINDUP
					_t = 0.0
			position += want * delta
			position.y = lerpf(position.y, HOVER_Y + sin(_time * 2.3 + _phase) * 0.15, clampf(3.0 * delta, 0.0, 1.0))
			_rig.rotation.z = lerpf(_rig.rotation.z, -want.dot(global_basis.x) * 0.08, clampf(4.0 * delta, 0.0, 1.0))
		State.WINDUP:
			_face(_flat_to_player(), 10.0, delta)
			var f := clampf(_t / 0.6, 0.0, 1.0)
			_eye.emission_energy_multiplier = 1.2 + 6.0 * f * absf(sin(_t * 30.0))
			position -= _flat_to_player().normalized() * 0.8 * delta
			position.y = lerpf(position.y, 1.5, clampf(3.0 * delta, 0.0, 1.0))
			if _t >= 0.6:
				state = State.DIVE
				_t = 0.0
				_hit_done = false
				var aim := _player_pos() + Vector3(0.0, 1.0, 0.0) - global_position
				_dive_dir = aim.normalized()
		State.DIVE:
			position += _dive_dir * move_speed * 3.2 * delta
			position.y = maxf(position.y, 0.8)
			if not _hit_done and _targetable():
				var pp := _player_pos() + Vector3(0.0, 1.0, 0.0)
				if pp.distance_to(global_position) < 1.15:
					_hit_done = true
					hit_player.emit(self)
			if _t >= 0.55 or _hit_done:
				state = State.RECOIL
				_t = 0.0
				_eye.emission_energy_multiplier = 1.2
		State.RECOIL:
			position -= _dive_dir * move_speed * 1.2 * maxf(1.0 - _t * 1.5, 0.0) * delta
			position.y = lerpf(position.y, HOVER_Y, clampf(2.5 * delta, 0.0, 1.0))
			if _t >= 1.1:
				state = State.CIRCLE
				_t = 0.0
				_wait = randf_range(1.6, 3.0)
				_orbit = -_orbit if randf() < 0.4 else _orbit
	_clamp_field()

func _clamp_field() -> void:
	var y := position.y
	position = Builder.keep_out(position, 0.55 * drone_scale)
	position.y = y

func _on_hit() -> void:
	position -= _flat_to_player().normalized() * 0.4
	if state == State.WINDUP:
		state = State.RECOIL
		_t = 0.0
		_eye.emission_energy_multiplier = 1.2

func _apply_flash(v: float) -> void:
	super._apply_flash(v)
	if _coat != null:
		_coat.set_shader_parameter("flash", v * 0.85)

func _spark_burst(big: bool) -> void:
	super._spark_burst(big)
	Look.burst(get_parent(), get_hit_center(), big)

## Drops to the deck before dying so its Data Chips land on the floor.
func _die() -> void:
	position.y = 0.4
	_jet.emitting = false
	super._die()

func reset_to_idle() -> void:
	super.reset_to_idle()
	if state in [State.WINDUP, State.DIVE, State.RECOIL]:
		state = State.CIRCLE
		_eye.emission_energy_multiplier = 1.2
