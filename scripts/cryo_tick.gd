extends "res://scripts/car_enemy_base.gd"
## Cryo-Tick (cryo_car_1): an armoured frost-blue spider-tick with a glowing liquid-nitrogen canister on its back. It sleeps clinging to
## the inside of a cryo-tank until the tank shatters, scrambles out over the broken glass, then scuttles at Space Nomad fast, weaving,
## and leaps to bite. On black ice it keeps its speed but slides through its turns. Defeated, its canister bursts in a chilling mist
## (Chill stacks on Space Nomad if he stands in it).

enum State { DORMANT, EMERGE, HUNT, CROUCH, LEAP, RECOVER }

const Models := preload("res://scripts/cryo_models.gd")
const Builder := preload("res://scripts/cryo_car_builder.gd")
const Look := preload("res://scripts/frozen_look.gd")
## Hip mounts: z along the body, base spread angle (front legs reach forward).
const HIPS := [[0.26, 0.75], [0.12, 0.28], [-0.04, -0.2], [-0.2, -0.65]]

var move_speed: float = 5.0
var tick_scale: float = 1.0
## Chill stacks the death mist puts on Space Nomad (0 = none) and its radius.
var mist_chill_stacks: int = 1
var mist_radius: float = 2.4
## Callable(pos: Vector3) -> bool, true on black ice (pushed by the car).
var ice_check: Callable
## Grip on black ice (the car's ice_friction_multiplier).
var ice_grip: float = 0.2

var state: int = State.DORMANT
var _vel := Vector3.ZERO
var _legs: Array[Dictionary] = []
var _body: Node3D
var _gait: float = 0.0
var _weave: float = 0.0
var _from: Transform3D
var _to: Vector3
var _leap_dir := Vector3.ZERO
var _bit: bool = false
var _mats: Dictionary = {}

func _ready() -> void:
	contact_damage = 7.0
	spark_color = Look.ICE_SPARK
	_hit_offset = Vector3(0.0, 0.45, 0.0) * tick_scale
	_weave = randf() * TAU
	super._ready()
	remove_from_group("blade_target") # asleep in its tank: not a target, no health bar yet

func _attach_model() -> bool:
	var parts := Models.tick()
	_mats = {
		"shell": _mat(Color(0.56, 0.74, 0.88), 0.32, 0.45, Color(0.1, 0.3, 0.45), 0.25),
		"plate": _mat(Color(0.82, 0.9, 0.97), 0.25, 0.55),
		"joint": _mat(Color(0.12, 0.14, 0.18), 0.5, 0.4),
		"steel": _mat(Color(0.62, 0.7, 0.78), 0.3, 0.85),
		"eye": _mat(Color(0.2, 0.9, 1.0), 0.2, 0.0, Color(0.35, 1.5, 2.2), 3.0),
		"nitro": _mat(Color(0.25, 0.75, 1.0), 0.1, 0.0, Color(0.3, 1.1, 1.9), 2.4),
		"cap": _mat(Color(0.5, 0.55, 0.6), 0.35, 0.8),
	}
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.85, 0.95, 1.0, 0.28)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.metallic_specular = 0.9
	_mats["glass"] = glass
	_body = Node3D.new()
	_body.scale = Vector3.ONE * tick_scale
	_rig.add_child(_body)
	var b := MeshInstance3D.new()
	b.mesh = parts["body"]
	Models.dress(b, _mats)
	_body.add_child(b)
	for s: float in [-1.0, 1.0]:
		for k in HIPS.size():
			var q: Array = HIPS[k]
			var hip := Node3D.new()
			hip.position = Vector3(s * 0.17, 0.42, q[0])
			var yaw: float = -q[1] if s > 0.0 else PI + q[1]
			hip.rotation.y = yaw
			_body.add_child(hip)
			var up := MeshInstance3D.new()
			up.mesh = parts["upper"]
			Models.dress(up, _mats)
			hip.add_child(up)
			var knee := Node3D.new()
			knee.position = Vector3(0.4, 0.2, 0.0)
			hip.add_child(knee)
			var lo := MeshInstance3D.new()
			lo.mesh = parts["lower"]
			Models.dress(lo, _mats)
			knee.add_child(lo)
			_legs.append({"hip": hip, "knee": knee, "yaw": yaw, "group": (k + (0 if s > 0.0 else 1)) % 2, "side": s})
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.35, 0.8, 1.0)
	glow.light_energy = 0.7
	glow.omni_range = 2.2
	glow.position = Vector3(0.0, 0.8, -0.25) * tick_scale
	add_child(glow)
	return true

## Called by the car when the tank it sleeps in shatters: climb out to `landing` after `delay` s.
func emerge(landing: Vector3, delay: float = 0.0) -> void:
	if state != State.DORMANT:
		return
	_from = global_transform
	_to = landing
	_t = -delay
	state = State.EMERGE

func _can_be_hit() -> bool:
	return state != State.DORMANT and state != State.EMERGE

## Body collision (enemy_body.gd): no body while clinging inside its tank; solid but unpushable while scrambling out.
func _body_active() -> bool:
	return state != State.DORMANT

func _body_pinned() -> bool:
	return state == State.EMERGE

func _update_enemy(delta: float) -> void:
	match state:
		State.DORMANT:
			# twitches now and then in the ice
			var tw := maxf(sin(_time * 1.3 + _weave * 3.0), 0.0)
			_animate_legs(delta, 0.15 * tw * tw * tw, 6.0, true)
			return
		State.EMERGE:
			if _t < 0.0:
				_animate_legs(delta, 0.4, 9.0, true)
				return
			var u := clampf(_t / 0.9, 0.0, 1.0)
			var e := u * u * (3.0 - 2.0 * u)
			var p := _from.origin.lerp(_to, e) + Vector3(0.0, sin(u * PI) * 0.55, 0.0)
			var yaw := atan2(_to.x - _from.origin.x, _to.z - _from.origin.z)
			var s0 := _from.basis.get_scale().x
			var b := _from.basis.orthonormalized().slerp(Basis(Vector3.UP, yaw), e).scaled(Vector3.ONE * lerpf(s0, 1.0, e))
			global_transform = Transform3D(b, p)
			_animate_legs(delta, 1.0, 16.0, false)
			if u >= 1.0:
				global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(_to.x, 0.0, _to.z))
				state = State.HUNT
				_t = 0.0
				add_to_group("blade_target")
				Look.burst(get_parent(), global_position + Vector3(0.0, 0.2, 0.0), false)
			return
		State.HUNT:
			var to := _flat_to_player()
			var d := to.length()
			var want := Vector3.ZERO
			if _targetable():
				var side := Vector3(-to.z, 0.0, to.x).normalized() * sin(_time * 2.6 + _weave) * clampf((d - 2.0) / 5.0, 0.0, 0.9)
				want = (to.normalized() + side).normalized() * move_speed
				if d < 2.3 and _t > 0.5:
					state = State.CROUCH
					_t = 0.0
			_steer(want, delta)
		State.CROUCH:
			_steer(Vector3.ZERO, delta)
			_face(_flat_to_player(), 10.0, delta)
			_body.position.y = -0.12 * clampf(_t / 0.25, 0.0, 1.0)
			if _t >= 0.28:
				state = State.LEAP
				_t = 0.0
				_bit = false
				_leap_dir = _flat_to_player().normalized()
		State.LEAP:
			var u := clampf(_t / 0.32, 0.0, 1.0)
			position += _leap_dir * move_speed * 2.3 * delta
			_body.position.y = sin(u * PI) * 0.45
			_clamp_field()
			if not _bit and _targetable():
				var pp := _player_pos()
				if Vector2(pp.x - global_position.x, pp.z - global_position.z).length() < 1.0 and pp.y < 1.4:
					_bit = true
					hit_player.emit(self)
			if u >= 1.0:
				state = State.RECOVER
				_t = 0.0
				_vel = _leap_dir * move_speed * 0.6
				_body.position.y = 0.0
		State.RECOVER:
			_steer(Vector3.ZERO, delta)
			if _t >= 0.55:
				state = State.HUNT
				_t = 0.0
	_animate_legs(delta, clampf(_vel.length() / maxf(move_speed, 0.1), 0.0, 1.2), 15.0 * clampf(_vel.length() / 3.0, 0.4, 1.6), false)

## Moves toward `want` (m/s). On black ice the tick loses grip: it keeps sliding and turns wide.
func _steer(want: Vector3, delta: float) -> void:
	var on_ice := ice_check.is_valid() and bool(ice_check.call(global_position))
	var accel := 22.0 * (clampf(ice_grip, 0.05, 1.0) if on_ice else 1.0)
	_vel = _vel.move_toward(want * (1.25 if on_ice else 1.0), accel * delta)
	position += _vel * delta
	_clamp_field()
	if _vel.length_squared() > 0.05:
		_face(want if want.length_squared() > 0.01 else _vel, 9.0 if not on_ice else 3.5, delta)
	_body.rotation.z = lerpf(_body.rotation.z, (0.12 if on_ice else 0.0) * sin(_time * 5.0), clampf(4.0 * delta, 0.0, 1.0))

func _animate_legs(delta: float, amount: float, speed: float, curled: bool) -> void:
	_gait += delta * speed
	for l: Dictionary in _legs:
		var ph := _gait + (PI if l.group == 1 else 0.0)
		var hip: Node3D = l.hip
		var knee: Node3D = l.knee
		var swing := sin(ph) * 0.32 * amount
		var lift := maxf(cos(ph), 0.0) * 0.45 * amount
		hip.rotation.y = l.yaw + swing
		if curled: # legs folded in against the body
			hip.rotation.z = 0.55 + lift * 0.3
			knee.rotation.z = -0.9
		else:
			hip.rotation.z = lift
			knee.rotation.z = -lift * 0.6
	if not curled and state == State.HUNT:
		_body.position.y = absf(sin(_gait)) * 0.03

func _clamp_field() -> void:
	var y := position.y
	position = Builder.keep_out(position, 0.45 * tick_scale)
	position.y = y if state == State.EMERGE else 0.0

func _on_hit() -> void:
	_vel += -_flat_to_player().normalized() * 3.0
	if state == State.CROUCH:
		state = State.RECOVER
		_t = 0.0

func _spark_burst(big: bool) -> void:
	super._spark_burst(big)
	Look.burst(get_parent(), get_hit_center(), big)

## The canister bursts: a cloud of chilling mist that puts Chill on Space Nomad if he is in it.
func _die() -> void:
	_chill_cloud()
	super._die()

func _chill_cloud() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.85
	p.amount = 26
	p.lifetime = 1.6
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.3
	p.spread = 180.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.6
	p.damping_min = 2.0
	p.damping_max = 3.0
	p.gravity = Vector3(0.0, -0.4, 0.0)
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.4
	p.color_ramp = Look.fade(0.55)
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	q.material = Look.puff_material(Color(0.55, 0.88, 1.0))
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = global_position + Vector3(0.0, 0.5, 0.0)
	p.emitting = true
	parent.get_tree().create_timer(2.0).timeout.connect(p.queue_free)
	if mist_chill_stacks > 0 and _targetable():
		var d := _player_pos() - global_position
		if Vector2(d.x, d.z).length() <= mist_radius and absf(d.y) < 2.0:
			var el := get_node_or_null("/root/Elements")
			if el != null:
				el.call("chill_player", player, mist_chill_stacks)

func reset_to_idle() -> void:
	super.reset_to_idle()
	if state in [State.CROUCH, State.LEAP, State.RECOVER]:
		state = State.HUNT
		_body.position.y = 0.0
