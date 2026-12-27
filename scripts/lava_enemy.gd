extends "res://scripts/car_enemy_base.gd"
## Volcanic enemies for lava_car_1 (one script, three original creatures picked by `kind`, pushed in by the car):
##   "frog"  - Magma Frog: squat hopper with a magma-cracked hide. Telegraph: crouches and its throat sac swells and glows,
##             then leaps onto the player's spot (landing hits). Jump away or roll out of the landing.
##   "brute" - Magma Brute: hulking golem of basalt plates around a molten core. Telegraph: lifts both fists and a red ring
##             fills on the ground, then slams. Leave the ring or jump as it lands.
##   "fiend" - Cinder Fiend: wiry flame-crowned imp. Telegraph: a fireball grows in its raised hand, then it lobs it at where
##             the player is heading; claws anyone who gets close (short wind-up).
## Built on car_enemy_base.gd: blade_target / take_hit / hit flash / defeat / Data Chips hooks / enemy-to-enemy body collision.
## Every enemy is clamped to its own safe platform (`bounds`) and stands at the platform's top (its spawn y).

const LavaMaterials := preload("res://scripts/lava_materials.gd")
const Kit := preload("res://scripts/lava_cavern_builder.gd")

var kind: String = "frog"
## Distance (m) at which it notices Space Nomad. Fiends throw from aggro_range + 5.
var aggro_range: float = 10.0
var move_speed: float = 2.2
var frog_leap_damage: float = 12.0
var brute_slam_damage: float = 20.0
var brute_slam_radius: float = 2.6
var fiend_fireball_damage: float = 12.0
var fiend_claw_damage: float = 10.0
var touch_damage: float = 6.0

var _state: String = "idle"
var _st: float = 0.0
var _cd: float = 0.0
var _touch_cd: float = 0.0
var _hold: Node3D
var _body: Node3D
var _parts: Dictionary = {}
var _glow: Array = [] # [{mat, base}] emissive parts that brighten during wind-ups
var _rng := RandomNumberGenerator.new()
var _leap_from: Vector3
var _leap_to: Vector3
var _ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _slam_center: Vector3
var _fireballs: Array = []
var _held_ball: Node3D
var _strafe: float = 1.0

func _ready() -> void:
	_rng.randomize()
	match kind:
		"brute":
			body_radius = 0.95
			body_height = 2.4
			_hit_offset = Vector3(0.0, 1.4, 0.0)
		"fiend":
			body_radius = 0.42
			body_height = 1.85
			_hit_offset = Vector3(0.0, 1.15, 0.0)
		_:
			body_radius = 0.62
			body_height = 1.0
			_hit_offset = Vector3(0.0, 0.55, 0.0)
	contact_damage = touch_damage
	spark_color = Color(2.4, 0.9, 0.2)
	hp = maxf(hp, 1.0)
	_time = randf() * 6.0
	_cd = randf_range(0.8, 1.8)
	_strafe = 1.0 if randf() < 0.5 else -1.0
	super._ready()

func _build_placeholder() -> void:
	_hold = Node3D.new()
	_rig.add_child(_hold)
	_body = Node3D.new()
	_hold.add_child(_body)
	match kind:
		"brute":
			_build_brute()
		"fiend":
			_build_fiend()
		_:
			_build_frog()

func _on_ready_done() -> void:
	if kind == "brute":
		_ring = MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2.ONE * brute_slam_radius * 2.0
		_ring.mesh = qm
		_ring_mat = LavaMaterials.ring_material()
		_ring.material_override = _ring_mat
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.top_level = true
		_ring.visible = false
		add_child(_ring)

# ---------------------------------------------------------------- materials / shape helpers

func _crust(vein_energy: float, uv_scale: float = 1.6) -> StandardMaterial3D:
	var m := _mat(Color(1, 1, 1), 0.85, 0.05, Color(0, 0, 0), vein_energy)
	LavaMaterials.dress_crust(m, vein_energy, uv_scale)
	return m

func _glow_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := _mat(Color(col.r * 0.4, col.g * 0.4, col.b * 0.4).clamp(), 0.35, 0.0, col, energy)
	_glow.append({"mat": m, "base": energy})
	return m

func _limb(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material, r_end: float = -1.0) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.bottom_radius = r
	cm.top_radius = r if r_end < 0.0 else r_end
	cm.height = maxf(a.distance_to(b), 0.01)
	cm.radial_segments = 8
	cm.rings = 1
	var mi := _mesh(parent, cm, mat, (a + b) * 0.5)
	mi.basis = Kit.basis_y_along(b - a)
	return mi

func _cone(parent: Node3D, base: Vector3, tip: Vector3, r: float, mat: Material) -> MeshInstance3D:
	return _limb(parent, base, tip, r, mat, 0.0)

## Faceted basalt chunk (jittered prism) centred at `pos`, randomly turned.
func _chunk(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, tilt: float = 0.35) -> MeshInstance3D:
	var ol := Kit.rock_outline(size.x * 0.5, size.z * 0.5, 2.4, 7, _rng, 0.18)
	var data := Kit.rock_prism(ol, size.y, _rng, 1.12, 2, minf(size.x, size.z) * 0.18, 0.12)
	var b := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, _rng.randf_range(-tilt, tilt)) * Basis(Vector3.FORWARD, _rng.randf_range(-tilt, tilt))
	var mi := _mesh(parent, data["mesh"], mat, pos + b * Vector3(0.0, size.y * 0.5, 0.0))
	mi.basis = b
	return mi

func _set_glow(mult: float) -> void:
	for g in _glow:
		var m := g["mat"] as StandardMaterial3D
		m.emission_energy_multiplier = float(g["base"]) * mult

# ---------------------------------------------------------------- Magma Frog

func _build_frog() -> void:
	var crust := _crust(0.9, 1.1)
	var glow := _glow_mat(Color(2.6, 0.8, 0.12), 1.6)
	var eye := _glow_mat(Color(2.6, 1.7, 0.3), 1.6)
	var dark := _mat(Color(0.03, 0.025, 0.02), 0.5, 0.0)
	_hold.scale = Vector3.ONE * 1.3
	var torso := _sphere(_body, 0.5, crust, Vector3(0.0, 0.42, -0.05), 0.62)
	torso.scale = Vector3(1.15, 1.0, 1.05)
	var head := _sphere(_body, 0.36, crust, Vector3(0.0, 0.5, 0.36), 0.72)
	head.scale = Vector3(1.25, 1.0, 1.0)
	var lip := _cyl(_body, 0.4, 0.016, glow, Vector3(0.0, 0.47, 0.37))
	lip.scale = Vector3(1.22, 1.0, 1.02)
	for sd in [-1.0, 1.0]:
		var s: float = sd
		_sphere(_body, 0.12, crust, Vector3(0.2 * s, 0.69, 0.42))
		_sphere(_body, 0.075, eye, Vector3(0.22 * s, 0.72, 0.5))
		_box(_body, Vector3(0.022, 0.075, 0.02), dark, Vector3(0.232 * s, 0.72, 0.572))
		# front legs
		var shoulder := Vector3(0.3 * s, 0.36, 0.26)
		var elbow := Vector3(0.45 * s, 0.2, 0.36)
		var hand := Vector3(0.42 * s, 0.03, 0.52)
		_limb(_body, shoulder, elbow, 0.085, crust, 0.07)
		_limb(_body, elbow, hand, 0.068, crust, 0.055)
		_sphere(_body, 0.09, crust, hand, 0.4)
		for k in 3:
			var a := (float(k) - 1.0) * 0.55
			_sphere(_body, 0.035, glow, hand + Vector3(sin(a) * 0.11 * s, 0.0, cos(a) * 0.11))
		# hind legs
		var thigh := _sphere(_body, 0.24, crust, Vector3(0.42 * s, 0.28, -0.3))
		thigh.scale = Vector3(0.8, 1.0, 1.3)
		_limb(_body, Vector3(0.56 * s, 0.2, -0.06), Vector3(0.5 * s, 0.06, -0.42), 0.075, crust, 0.06)
		var foot := _sphere(_body, 0.12, crust, Vector3(0.5 * s, 0.03, -0.16), 0.35)
		foot.scale = Vector3(0.9, 1.0, 1.9)
	var sac := _sphere(_body, 0.19, glow, Vector3(0.0, 0.33, 0.56), 0.8)
	_parts["sac"] = sac
	for i in 8:
		var a2 := _rng.randf_range(-1.2, 1.2)
		var z := _rng.randf_range(-0.45, 0.15)
		_sphere(_body, _rng.randf_range(0.05, 0.1), crust, Vector3(sin(a2) * 0.42, 0.62 + cos(a2) * 0.06, z))

func _update_frog(delta: float) -> void:
	var to := _player_pos() - global_position
	var flat := Vector3(to.x, 0.0, to.z)
	var aware := _targetable() and to.length() < aggro_range and absf(to.y) < 3.0
	var sac := _parts["sac"] as Node3D
	match _state:
		"idle":
			_body.scale = Vector3.ONE.lerp(Vector3(1.0, 1.0 + sin(_time * 2.4) * 0.03, 1.0), 1.0)
			_body.rotation.x = 0.0
			sac.scale = Vector3.ONE * (1.0 + sin(_time * 3.1) * 0.08)
			_set_glow(1.0)
			_rig.position.y = 0.0
			if aware:
				_face(flat, 6.0, delta)
				if _cd <= 0.0:
					_enter("windup")
		"windup":
			var k := clampf(_st / 0.55, 0.0, 1.0)
			_face(flat, 8.0, delta)
			_body.scale = Vector3(1.0 + 0.12 * k, 1.0 - 0.24 * k, 1.0 + 0.12 * k)
			sac.scale = Vector3.ONE * (1.0 + 0.8 * k + sin(_time * 30.0) * 0.05 * k)
			_set_glow(1.0 + 2.6 * k)
			if _st >= 0.55:
				_leap_from = position
				var target := position + flat
				var reach := flat.length()
				if reach > 5.5:
					target = position + flat.normalized() * 5.5
				target.x = clampf(target.x, bounds.position.x, bounds.end.x)
				target.z = clampf(target.z, bounds.position.y, bounds.end.y)
				target.y = position.y
				_leap_to = target
				_enter("leap")
		"leap":
			var t := clampf(_st / 0.6, 0.0, 1.0)
			position = _leap_from.lerp(_leap_to, t)
			_rig.position.y = 4.0 * 1.5 * t * (1.0 - t)
			_body.rotation.x = lerpf(-0.45, 0.3, t)
			_body.scale = Vector3(0.9, 1.15, 0.9)
			sac.scale = Vector3.ONE
			_set_glow(1.6)
			if t >= 1.0:
				_rig.position.y = 0.0
				_body.rotation.x = 0.0
				_body.scale = Vector3(1.15, 0.8, 1.15)
				Kit.burst(get_parent(), global_position + Vector3(0.0, 0.1, 0.0), Color(1.0, 0.4, 0.08), 22, 3.5)
				var pp := _player_pos()
				var d := Vector2(pp.x - global_position.x, pp.z - global_position.z).length()
				if _targetable() and d < 1.7 and absf(pp.y - global_position.y) < 1.3:
					_hit(frog_leap_damage)
				_enter("recover")
		"recover":
			_body.scale = _body.scale.lerp(Vector3.ONE, clampf(delta * 6.0, 0.0, 1.0))
			_set_glow(1.0)
			if _st >= 0.9:
				_cd = _rng.randf_range(1.2, 2.0)
				_enter("idle")

# ---------------------------------------------------------------- Magma Brute

func _build_brute() -> void:
	var crust := _crust(0.9, 0.8)
	var core := _glow_mat(Color(2.6, 0.7, 0.1), 1.05)
	var eye := _glow_mat(Color(3.0, 1.4, 0.25), 1.8)
	_body.rotation.x = 0.14
	var c := _sphere(_body, 0.42, core, Vector3(0.0, 1.35, 0.0))
	c.scale = Vector3(1.0, 1.15, 0.85)
	for i in 24:
		var a := _rng.randf() * TAU
		var y := _rng.randf_range(-0.85, 0.95)
		var r := sqrt(maxf(1.0 - y * y, 0.0))
		var dir := Vector3(cos(a) * r, y, sin(a) * r)
		_chunk(_body, Vector3(0.0, 1.35, 0.0) + dir * Vector3(0.62, 0.7, 0.5), Vector3(_rng.randf_range(0.36, 0.56), _rng.randf_range(0.3, 0.48), _rng.randf_range(0.3, 0.45)), crust)
	_chunk(_body, Vector3(0.0, 0.92, 0.0), Vector3(0.78, 0.34, 0.52), crust, 0.1)
	# head
	_chunk(_body, Vector3(0.0, 1.98, 0.3), Vector3(0.52, 0.4, 0.5), crust, 0.12)
	_chunk(_body, Vector3(0.0, 2.12, 0.42), Vector3(0.56, 0.14, 0.24), crust, 0.08)
	for sd in [-1.0, 1.0]:
		_box(_body, Vector3(0.11, 0.05, 0.05), eye, Vector3(0.13 * float(sd), 2.02, 0.56))
	_box(_body, Vector3(0.26, 0.08, 0.05), core, Vector3(0.0, 1.86, 0.55))
	for sd in [-1.0, 1.0]:
		var s: float = sd
		_chunk(_body, Vector3(0.74 * s, 1.78, 0.0), Vector3(0.62, 0.42, 0.6), crust, 0.2)
		# arm (pivot at the shoulder; rotation.x lifts it)
		var arm := Node3D.new()
		arm.position = Vector3(0.86 * s, 1.72, 0.0)
		_body.add_child(arm)
		_parts["arm_%d" % int(s)] = arm
		_chunk(arm, Vector3(0.12 * s, -0.36, 0.0), Vector3(0.38, 0.55, 0.38), crust, 0.15)
		_sphere(arm, 0.12, core, Vector3(0.15 * s, -0.68, 0.05))
		_chunk(arm, Vector3(0.18 * s, -1.0, 0.08), Vector3(0.46, 0.6, 0.46), crust, 0.15)
		for k in 3:
			_chunk(arm, Vector3(0.2 * s + _rng.randf_range(-0.1, 0.1), -1.42 + _rng.randf_range(-0.06, 0.06), 0.12 + _rng.randf_range(-0.1, 0.1)), Vector3(0.34, 0.32, 0.34), crust, 0.5)
		for k in 3:
			_sphere(arm, 0.05, core, Vector3(0.2 * s + (float(k) - 1.0) * 0.1, -1.38, 0.32))
		# leg (pivot at the hip)
		var leg := Node3D.new()
		leg.position = Vector3(0.36 * s, 0.86, 0.0)
		_body.add_child(leg)
		_parts["leg_%d" % int(s)] = leg
		_chunk(leg, Vector3(0.0, -0.26, 0.0), Vector3(0.46, 0.5, 0.46), crust, 0.1)
		_chunk(leg, Vector3(0.0, -0.6, 0.03), Vector3(0.42, 0.4, 0.42), crust, 0.1)
		_chunk(leg, Vector3(0.0, -0.8, 0.12), Vector3(0.5, 0.18, 0.64), crust, 0.05)

func _update_brute(delta: float) -> void:
	var to := _player_pos() - global_position
	var flat := Vector3(to.x, 0.0, to.z)
	var aware := _targetable() and to.length() < aggro_range and absf(to.y) < 3.0
	var al := _parts["arm_-1"] as Node3D
	var ar := _parts["arm_1"] as Node3D
	var ll := _parts["leg_-1"] as Node3D
	var lr := _parts["leg_1"] as Node3D
	match _state:
		"idle":
			_set_glow(1.0 + sin(_time * 2.0) * 0.15)
			var walking := false
			if aware:
				_face(flat, 3.5, delta)
				if flat.length() > brute_slam_radius * 0.75:
					position += flat.normalized() * move_speed * 0.55 * delta
					_clamp_field()
					walking = true
				if _cd <= 0.0 and flat.length() < brute_slam_radius * 0.95:
					_slam_center = global_position + Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * 1.1
					_enter("windup")
			var sw := sin(_time * 4.2) * (0.45 if walking else 0.0)
			ll.rotation.x = sw
			lr.rotation.x = -sw
			al.rotation.x = lerpf(al.rotation.x, -sw * 0.4, clampf(delta * 6.0, 0.0, 1.0))
			ar.rotation.x = lerpf(ar.rotation.x, sw * 0.4, clampf(delta * 6.0, 0.0, 1.0))
			_rig.position.y = absf(sin(_time * 4.2)) * (0.06 if walking else 0.015)
		"windup":
			var k := clampf(_st / 0.95, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - k, 3.0)
			al.rotation.x = lerpf(0.0, -2.6, e)
			ar.rotation.x = lerpf(0.0, -2.6, e)
			_body.rotation.x = lerpf(0.14, -0.12, e)
			_set_glow(1.0 + 2.4 * k)
			_show_ring(k, 0.0)
			if _st >= 0.95:
				_enter("slam")
		"slam":
			var k2 := clampf(_st / 0.12, 0.0, 1.0)
			al.rotation.x = lerpf(-2.6, -0.7, k2)
			ar.rotation.x = lerpf(-2.6, -0.7, k2)
			_body.rotation.x = lerpf(-0.12, 0.35, k2)
			if _st >= 0.12:
				_show_ring(1.0, 1.0)
				Kit.burst(get_parent(), _slam_center + Vector3(0.0, 0.1, 0.0), Color(1.0, 0.38, 0.06), 46, 5.5, 0.14)
				var pp := _player_pos()
				var d := Vector2(pp.x - _slam_center.x, pp.z - _slam_center.z).length()
				var dy := pp.y - global_position.y
				if _targetable() and d < brute_slam_radius and dy < 0.9 and dy > -1.2:
					_hit(brute_slam_damage)
				_enter("recover")
		"recover":
			var k3 := clampf(_st / 1.1, 0.0, 1.0)
			al.rotation.x = lerpf(-0.7, 0.0, k3)
			ar.rotation.x = lerpf(-0.7, 0.0, k3)
			_body.rotation.x = lerpf(0.35, 0.14, k3)
			_set_glow(lerpf(2.0, 1.0, k3))
			if _ring != null:
				_ring_mat.set_shader_parameter("flash", maxf(1.0 - _st * 4.0, 0.0))
				if _st > 0.35:
					_ring.visible = false
			if _st >= 1.1:
				_cd = _rng.randf_range(1.6, 2.4)
				_enter("idle")

func _show_ring(progress: float, flash: float) -> void:
	if _ring == null:
		return
	_ring.visible = true
	_ring.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), _slam_center + Vector3(0.0, 0.04, 0.0))
	_ring_mat.set_shader_parameter("progress", progress)
	_ring_mat.set_shader_parameter("flash", flash)

# ---------------------------------------------------------------- Cinder Fiend

func _build_fiend() -> void:
	var crust := _crust(0.8, 1.3)
	var glow := _glow_mat(Color(2.8, 0.9, 0.15), 1.8)
	var flame := _glow_mat(Color(3.2, 1.1, 0.2), 2.4)
	var eye := _glow_mat(Color(3.0, 2.0, 0.45), 1.9)
	_body.rotation.x = 0.1
	_chunk(_body, Vector3(0.0, 0.94, 0.0), Vector3(0.36, 0.2, 0.26), crust, 0.05)
	_limb(_body, Vector3(0.0, 1.0, 0.0), Vector3(0.0, 1.55, 0.02), 0.16, crust, 0.25)
	_chunk(_body, Vector3(0.11, 1.36, 0.12), Vector3(0.2, 0.26, 0.12), crust, 0.2)
	_chunk(_body, Vector3(-0.11, 1.36, 0.12), Vector3(0.2, 0.26, 0.12), crust, 0.2)
	_sphere(_body, 0.09, glow, Vector3(0.0, 1.3, 0.16))
	_limb(_body, Vector3(0.0, 1.55, 0.02), Vector3(0.0, 1.66, 0.04), 0.07, crust)
	var head := _sphere(_body, 0.17, crust, Vector3(0.0, 1.76, 0.05), 1.1)
	head.scale = Vector3(1.0, 1.0, 1.1)
	_box(_body, Vector3(0.16, 0.035, 0.04), glow, Vector3(0.0, 1.7, 0.21))
	var flames: Array = []
	for sd in [-1.0, 1.0]:
		var s: float = sd
		_sphere(_body, 0.035, eye, Vector3(0.065 * s, 1.79, 0.2))
		_cone(_body, Vector3(0.1 * s, 1.86, 0.0), Vector3(0.22 * s, 2.02, -0.12), 0.045, crust)
		# arm
		var arm := Node3D.new()
		arm.position = Vector3(0.28 * s, 1.5, 0.0)
		_body.add_child(arm)
		_parts["arm_%d" % int(s)] = arm
		_sphere(arm, 0.08, crust, Vector3.ZERO)
		_limb(arm, Vector3.ZERO, Vector3(0.05 * s, -0.32, 0.02), 0.055, crust, 0.045)
		_limb(arm, Vector3(0.05 * s, -0.32, 0.02), Vector3(0.07 * s, -0.6, 0.12), 0.048, crust, 0.04)
		_sphere(arm, 0.065, crust, Vector3(0.07 * s, -0.64, 0.14))
		for k in 3:
			_cone(arm, Vector3(0.07 * s + (float(k) - 1.0) * 0.03, -0.66, 0.17), Vector3(0.07 * s + (float(k) - 1.0) * 0.045, -0.76, 0.25), 0.014, glow)
		# leg
		_limb(_body, Vector3(0.12 * s, 0.92, 0.0), Vector3(0.15 * s, 0.5, 0.13), 0.07, crust, 0.055)
		_limb(_body, Vector3(0.15 * s, 0.5, 0.13), Vector3(0.14 * s, 0.12, -0.08), 0.05, crust, 0.04)
		_chunk(_body, Vector3(0.14 * s, 0.0, 0.06), Vector3(0.12, 0.1, 0.3), crust, 0.03)
		# shoulder flames
		var sf := _cone(_body, Vector3(0.28 * s, 1.56, -0.02), Vector3(0.32 * s, 1.86, -0.08), 0.06, flame)
		flames.append(sf)
	for i in 5:
		var a := (float(i) - 2.0) * 0.35
		var fl := _cone(_body, Vector3(sin(a) * 0.1, 1.88, -0.02 + cos(a) * 0.02 - 0.04), Vector3(sin(a) * 0.18, 2.2 + _rng.randf_range(0.0, 0.12), -0.12), 0.05, flame)
		flames.append(fl)
	_parts["flames"] = flames
	var hand := Node3D.new()
	hand.position = Vector3(0.07, -0.68, 0.18)
	(_parts["arm_1"] as Node3D).add_child(hand)
	_parts["hand"] = hand

func _update_fiend(delta: float) -> void:
	var to := _player_pos() - global_position
	var flat := Vector3(to.x, 0.0, to.z)
	var dist := flat.length()
	var aware := _targetable() and to.length() < aggro_range + 5.0 and absf(to.y) < 5.0
	var arm := _parts["arm_1"] as Node3D
	var arm_l := _parts["arm_-1"] as Node3D
	for f in _parts["flames"]:
		var fm := f as Node3D
		fm.scale = Vector3(1.0, 0.85 + 0.3 * absf(sin(_time * 9.0 + fm.position.x * 20.0)), 1.0)
	match _state:
		"idle":
			_set_glow(1.0 + sin(_time * 5.0) * 0.1)
			arm.rotation.x = lerpf(arm.rotation.x, 0.0, clampf(delta * 6.0, 0.0, 1.0))
			arm_l.rotation.x = lerpf(arm_l.rotation.x, 0.0, clampf(delta * 6.0, 0.0, 1.0))
			_rig.position.y = sin(_time * 3.0) * 0.02
			if not aware:
				return
			_face(flat, 7.0, delta)
			var dir := flat.normalized()
			var mv := Vector3.ZERO
			if dist < 3.2:
				mv = -dir
			elif dist > 9.0:
				mv = dir * 0.6
			else:
				mv = Vector3(-dir.z, 0.0, dir.x) * _strafe * 0.45
			if fmod(_time, 3.5) < 0.05:
				_strafe = -_strafe
			position += mv * move_speed * delta
			_clamp_field()
			if _cd <= 0.0:
				if dist < 1.8 and absf(to.y) < 1.4:
					_enter("claw_windup")
				else:
					_enter("throw_windup")
		"claw_windup":
			_face(flat, 10.0, delta)
			var k := clampf(_st / 0.42, 0.0, 1.0)
			arm_l.rotation.x = lerpf(0.0, -1.9, k)
			_set_glow(1.0 + 1.5 * k)
			if _st >= 0.42:
				arm_l.rotation.x = 0.6
				if _targetable() and dist < 2.0 and absf(to.y) < 1.4:
					_hit(fiend_claw_damage)
				_cd = 1.4
				_enter("recover")
		"throw_windup":
			_face(flat, 8.0, delta)
			var k2 := clampf(_st / 0.8, 0.0, 1.0)
			arm.rotation.x = lerpf(0.0, -2.4, k2)
			_set_glow(1.0 + 1.2 * k2)
			if _held_ball == null:
				_held_ball = _make_fireball()
			var hand := _parts["hand"] as Node3D
			_held_ball.global_position = hand.global_position
			_held_ball.scale = Vector3.ONE * lerpf(0.2, 1.0, k2)
			if _st >= 0.8:
				_throw()
				_cd = _rng.randf_range(2.2, 3.0)
				_enter("recover")
		"recover":
			arm.rotation.x = lerpf(arm.rotation.x, 0.5, clampf(delta * 10.0, 0.0, 1.0))
			_set_glow(1.0)
			if _st >= 0.5:
				_enter("idle")

## Fireball resources are built once and shared by every fireball (a throw used to allocate a new mesh, material, gradient and curve).
static var _fb_mesh: SphereMesh
static var _fb_mat: StandardMaterial3D
static var _fb_trail_mesh: QuadMesh
static var _fb_ramp: Gradient
static var _fb_curve: Curve

static func _fb_shared() -> void:
	if _fb_mesh != null:
		return
	_fb_mesh = SphereMesh.new()
	_fb_mesh.radius = 0.2
	_fb_mesh.height = 0.4
	_fb_mat = StandardMaterial3D.new()
	_fb_mat.albedo_color = Color(1.0, 0.6, 0.15)
	_fb_mat.emission_enabled = true
	_fb_mat.emission = Color(1.0, 0.55, 0.12)
	_fb_mat.emission_energy_multiplier = 6.0
	_fb_mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	_fb_mat.emission_texture = LavaMaterials.vein_tex()
	_fb_mat.uv1_triplanar = true
	_fb_mat.uv1_scale = Vector3.ONE * 3.0
	_fb_curve = Curve.new()
	_fb_curve.add_point(Vector2(0.0, 1.0))
	_fb_curve.add_point(Vector2(1.0, 0.0))
	_fb_ramp = Gradient.new()
	_fb_ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	_fb_ramp.colors = PackedColorArray([Color(1.0, 0.85, 0.4, 1.0), Color(1.0, 0.4, 0.08, 0.8), Color(0.3, 0.05, 0.02, 0.0)])
	_fb_trail_mesh = QuadMesh.new()
	_fb_trail_mesh.size = Vector2(0.22, 0.22)
	_fb_trail_mesh.material = LavaMaterials.particle_material(Color(2.0, 1.0, 0.35), true)

func _make_fireball() -> Node3D:
	_fb_shared()
	var root := Node3D.new()
	root.top_level = true
	add_child(root)
	var core := MeshInstance3D.new()
	core.mesh = _fb_mesh
	core.material_override = _fb_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.5, 0.15)
	l.light_energy = 2.2
	l.omni_range = 3.2
	root.add_child(l)
	var trail := CPUParticles3D.new()
	trail.amount = 30
	trail.lifetime = 0.45
	trail.local_coords = false
	trail.direction = Vector3.UP
	trail.spread = 180.0
	trail.initial_velocity_min = 0.2
	trail.initial_velocity_max = 0.8
	trail.gravity = Vector3(0.0, 1.0, 0.0)
	trail.scale_amount_curve = _fb_curve
	trail.color_ramp = _fb_ramp
	trail.mesh = _fb_trail_mesh
	root.add_child(trail)
	return root

func _throw() -> void:
	if _held_ball == null:
		return
	var from := _held_ball.global_position
	var target := _player_pos() + Vector3(0.0, 0.5, 0.0)
	var pv = player.get("velocity") if player != null and is_instance_valid(player) else null
	if pv is Vector3:
		target += Vector3((pv as Vector3).x, 0.0, (pv as Vector3).z) * 0.35
	var dist := from.distance_to(target)
	_fireballs.append({"node": _held_ball, "from": from, "to": target, "t": 0.0, "dur": clampf(dist / 11.0, 0.55, 1.2), "arc": 1.2 + dist * 0.08})
	_held_ball.scale = Vector3.ONE
	_held_ball = null

func _update_fireballs(delta: float) -> void:
	var i := _fireballs.size() - 1
	while i >= 0:
		var fb: Dictionary = _fireballs[i]
		var node := fb["node"] as Node3D
		if node == null or not is_instance_valid(node):
			_fireballs.remove_at(i)
			i -= 1
			continue
		fb["t"] = float(fb["t"]) + delta / float(fb["dur"])
		var t := minf(float(fb["t"]), 1.0)
		var p: Vector3 = (fb["from"] as Vector3).lerp(fb["to"], t)
		p.y += float(fb["arc"]) * 4.0 * t * (1.0 - t)
		node.global_position = p
		var pc := _player_pos() + Vector3(0.0, 0.9, 0.0)
		var hit_now := _targetable() and p.distance_to(pc) < 0.75
		if hit_now or t >= 1.0:
			Kit.burst(get_parent(), p, Color(1.0, 0.42, 0.08), 30, 4.0, 0.14)
			if _targetable() and (hit_now or p.distance_to(pc) < 1.4):
				_hit(fiend_fireball_damage)
			node.queue_free()
			_fireballs.remove_at(i)
		i -= 1

# ---------------------------------------------------------------- shared update

func _enter(s: String) -> void:
	_state = s
	_st = 0.0

func _hit(dmg: float) -> void:
	contact_damage = dmg
	hit_player.emit(self)
	contact_damage = touch_damage

func _body_active() -> bool:
	return _state != "leap"

func _update_enemy(delta: float) -> void:
	_st += delta
	_cd = maxf(_cd - delta, 0.0)
	_touch_cd = maxf(_touch_cd - delta, 0.0)
	match kind:
		"brute":
			_update_brute(delta)
		"fiend":
			_update_fiend(delta)
			_update_fireballs(delta)
		_:
			_update_frog(delta)
	# Bumping into one hurts a little (cooldown), so standing inside an enemy is never safe.
	if _touch_cd <= 0.0 and _targetable() and _state != "leap":
		var pp := _player_pos()
		var d := Vector2(pp.x - global_position.x, pp.z - global_position.z).length()
		if d < body_radius + 0.35 and absf(pp.y - global_position.y) < 1.2:
			_touch_cd = 1.0
			_hit(touch_damage)

## Car calls this after a lava respawn: nothing stays mid-attack.
func reset_to_idle() -> void:
	super.reset_to_idle()
	if _state == "leap":
		position = _leap_to
	_enter("idle")
	_cd = maxf(_cd, 1.0)
	_rig.position.y = 0.0
	if _body != null:
		_body.scale = Vector3.ONE
	if _ring != null:
		_ring.visible = false
	if _held_ball != null:
		_held_ball.queue_free()
		_held_ball = null

func _die() -> void:
	if get_parent() != null:
		Kit.burst(get_parent(), get_hit_center(), Color(1.0, 0.4, 0.08), 48 if kind == "brute" else 30, 5.0, 0.14)
	if _ring != null:
		_ring.visible = false
	if _held_ball != null:
		_held_ball.queue_free()
		_held_ball = null
	super._die()
