extends Node3D
## Techno Horse: a code-built, articulated cybernetic race horse (no imported model), with an optional android jockey.
## Made for the Horse Car (horse_car_1.gd). Set the exported values BEFORE add_child (the model is built in _ready),
## then call pose(phase, intensity) every frame. Forward is -Z and the hooves rest on local y = 0.
## Anatomy: segmented neck armor on an articulated neck chain, cyan eyes + forehead core, cyan rib-cage gills,
## exposed dark hydraulics, magenta joint hinges, hoof sparks and a flowing cyan-to-magenta energy mane and tail.

@export_group("Look")
## Gunmetal-silver armor plates.
@export var armor_color: Color = Color(0.62, 0.66, 0.72)
## Dark under-frame and hydraulics seen between the plates.
@export var chassis_color: Color = Color(0.06, 0.07, 0.09)
## Eyes, forehead core, rib gills, mane roots (cyan on the player's horse).
@export var glow_a: Color = Color(0.08, 0.92, 1.0)
## Joint hinges, hoof bands, mane and tail tips (magenta on the player's horse).
@export var glow_b: Color = Color(1.0, 0.1, 0.82)
@export var glow_energy: float = 3.0
@export var mane_energy: float = 1.9
## Overall size multiplier (1.0 = about 1.65 m at the withers).
@export var horse_scale: float = 1.15
@export var saddle_cloth_color: Color = Color(0.1, 0.12, 0.2)
@export var saddle_number: int = 1
@export var number_color: Color = Color(1.0, 1.0, 1.0)
@export_group("Jockey")
## Builds an android jockey in the saddle (rivals). The player's horse leaves this off.
@export var with_jockey: bool = false
@export var jockey_primary: Color = Color(0.9, 0.15, 0.2)
@export var jockey_secondary: Color = Color(1.0, 0.9, 0.2)
@export_group("Gallop")
## Metres a hoof sweeps along the ground during one stance at full gallop.
@export var stride_reach: float = 1.05
## Share of the stride each hoof spends on the ground.
@export_range(0.1, 0.6, 0.01) var stance_fraction: float = 0.27
## How high a hoof lifts while swinging forward.
@export var hoof_lift: float = 0.4
## How far the body sinks into the gallop.
@export var gallop_crouch: float = 0.11
@export var body_heave: float = 0.055
@export var body_pitch_deg: float = 4.2
@export var neck_bob_deg: float = 7.0
## How far the neck stretches forward and down at full gallop.
@export var neck_stretch_deg: float = 17.0
## Footfall order within one stride: hind left, hind right, fore left, fore right (0..1).
@export var leg_phase: PackedFloat32Array = PackedFloat32Array([0.0, 0.12, 0.47, 0.6])
@export_group("Hoof Sparks & Dust")
@export var sparks_enabled: bool = true
@export var sparks_per_strike: int = 9
@export var spark_size: float = 0.07
@export var spark_speed: float = 6.0
@export var dust_enabled: bool = true
@export var dust_color: Color = Color(0.76, 0.62, 0.48, 0.3)
@export_group("Mane & Tail")
@export var mane_wave_amount: float = 0.07
@export var mane_wave_speed: float = 9.0
@export var mane_length: float = 0.74
@export var tail_length: float = 1.35

const DetailKit := preload("res://scripts/surface_detail_kit.gd")
## Shared surface-detail helper. horse_car_1.gd hands its own kit over before add_child (so the car's exported values apply);
## a horse placed on its own gets a default kit.
var detail_kit = null

const SEG_NECK := 5
const NECK_LEN := 0.19
const FRONT_UPPER := 0.56
const FRONT_LOWER := 0.5
const HIND_THIGH := 0.44
const HIND_GASKIN := 0.5
const HIND_CANNON := 0.44
## The body rides this much higher than its build coordinates (long legs under a lean barrel).
const BODY_RAISE := 0.1
const FETLOCK_H := 0.195
const FETLOCK_BACK := 0.06
const GLOW_SHADER := "shader_type spatial;\nrender_mode unshaded;\nuniform vec4 col : source_color = vec4(0.1, 0.9, 1.0, 1.0);\nuniform float energy = 3.0;\nuniform float boost = 0.0;\nuniform float pulse = 0.14;\nuniform float speed = 3.0;\nvoid fragment() {\n\tfloat p = 1.0 + pulse * sin(TIME * speed + UV.y * 6.0);\n\tALBEDO = col.rgb * energy * p * (1.0 + boost * 1.6);\n}\n"
const MANE_SHADER := "shader_type spatial;\nrender_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;\nuniform vec4 col_a : source_color = vec4(0.1, 0.9, 1.0, 1.0);\nuniform vec4 col_b : source_color = vec4(1.0, 0.1, 0.8, 1.0);\nuniform float energy = 2.4;\nuniform float boost = 0.0;\nuniform float wave_amp = 0.07;\nuniform float wave_speed = 9.0;\nuniform float flow = 1.0;\nvarying float v_t;\nvarying float v_ph;\nvoid vertex() {\n\tfloat t = UV.x;\n\tfloat ph = COLOR.r * 6.2831;\n\tfloat k = wave_amp * (0.35 + 0.65 * flow) * t;\n\tfloat w1 = sin(TIME * wave_speed + t * 7.0 + ph) * k;\n\tfloat w2 = cos(TIME * wave_speed * 1.31 + t * 5.0 + ph * 1.7) * k * 0.7;\n\tVERTEX += NORMAL * w1;\n\tVERTEX.x += w2;\n\tv_t = t;\n\tv_ph = ph;\n}\nvoid fragment() {\n\tfloat edge = 1.0 - abs(UV.y * 2.0 - 1.0);\n\tfloat core = pow(clamp(edge, 0.0, 1.0), 1.4);\n\tvec3 c = mix(col_a.rgb, col_b.rgb, smoothstep(0.12, 0.82, v_t));\n\tfloat streak = 0.72 + 0.28 * sin(v_t * 36.0 - TIME * 13.0 + v_ph * 3.0);\n\tALBEDO = c * energy * streak * (0.4 + 0.6 * core) * (1.0 + boost * 1.4);\n\tALPHA = core * (1.0 - smoothstep(0.62, 1.0, v_t)) * smoothstep(0.0, 0.16, v_t);\n}\n"

static var _glow_shader: Shader
static var _mane_shader: Shader
static var _noise_rough: NoiseTexture2D
static var _noise_normal: NoiseTexture2D
static var _soft_dot: GradientTexture2D

var _rig: Node3D
var _body: Node3D
var _neck: Array[Node3D] = []
var _head: Node3D
var _jaw: Node3D
var _ears: Array[Node3D] = []
var _tail: Node3D
var _jockey: Node3D
var _seat: Node3D
var _legs: Array[Dictionary] = []
var _rein_nodes: Array[Node3D] = []
var _rein_hands: Array[Node3D] = []
var _rein_bits: Array[Node3D] = []
var _sparks: Array[CPUParticles3D] = []
var _dust: CPUParticles3D
var _prev_leg_p: PackedFloat32Array = PackedFloat32Array([0.5, 0.5, 0.5, 0.5])
var _m_armor: StandardMaterial3D
var _m_chassis: StandardMaterial3D
var _m_chrome: StandardMaterial3D
var _m_glow_a: ShaderMaterial
var _m_glow_b: ShaderMaterial
var _m_mane: ShaderMaterial
var _boost: float = 0.0
var _last_msec: int = 0
var _seed: float = 0.0
var _body_pivot := Vector3(0.0, 1.2, 0.05)
var _barrel: Array = []

# ---------------------------------------------------------------- public

## Poses the whole horse. phase = stride counter (1.0 per full gallop stride), intensity 0 = standing .. 1 = full gallop.
func pose(phase: float, intensity: float) -> void:
	if _rig == null:
		return
	var now := Time.get_ticks_msec()
	var dt := clampf(float(now - _last_msec) / 1000.0, 0.0, 0.1)
	_last_msec = now
	var t := float(now) / 1000.0 + _seed
	var k := clampf(intensity, 0.0, 1.0)
	var ph := fposmod(phase, 1.0)
	var idle := 1.0 - k
	# body: sink into the gallop, heave highest in the airborne moment, rock nose-up while the hinds push
	var by := -gallop_crouch * k + body_heave * k * cos(TAU * (ph - 0.86)) + sin(t * 1.7) * 0.006 * idle
	var pitch := deg_to_rad(body_pitch_deg) * k * cos(TAU * (ph - 0.1))
	var bb := Basis(Vector3.RIGHT, pitch)
	_body.transform = Transform3D(bb, _body_pivot + Vector3(0.0, by + BODY_RAISE, 0.0) - bb * _body_pivot)
	var inv := _body.transform.affine_inverse()
	# legs
	for i in 4:
		var leg: Dictionary = _legs[i]
		var p := fposmod(ph - leg_phase[i], 1.0)
		var off := 0.0
		var lift := 0.0
		var hoof_ang := 0.0
		if p < stance_fraction:
			var u := p / stance_fraction
			off = stride_reach * (0.5 - u)
			hoof_ang = lerpf(0.12, -0.3, u)
		else:
			var u2 := (p - stance_fraction) / (1.0 - stance_fraction)
			var e := u2 * u2 * (3.0 - 2.0 * u2)
			off = stride_reach * (-0.5 + e)
			lift = hoof_lift * pow(sin(PI * u2), 0.8)
			hoof_ang = -1.15 * sin(PI * minf(u2 * 1.25, 1.0)) + 0.25 * smoothstep(0.75, 1.0, u2)
		off *= k
		lift *= k
		hoof_ang *= k
		var front: bool = leg["front"]
		var rest_f: float = leg["rest_f"]
		var foot_f := rest_f + off + (0.14 * k if not front else -0.04 * k)
		if k < 0.02:
			# standing: a slow weight shift so the horse never looks frozen
			lift = maxf(0.0, sin(t * 0.55 + float(i) * 1.9) - 0.94) * 0.5
			hoof_ang = -lift * 4.0
		var side: float = leg["side"]
		var fet := inv * Vector3(side, FETLOCK_H + lift, -(foot_f - FETLOCK_BACK))
		var tf := -fet.z
		var ty := fet.y
		var root: Vector3 = leg["root"]
		if front:
			var sol := _ik2(-root.z, root.y, tf, ty, FRONT_UPPER, FRONT_LOWER, 1.0)
			(leg["upper"] as Node3D).rotation.x = sol.x
			(leg["lower"] as Node3D).rotation.x = sol.y - sol.x
			(leg["hoof"] as Node3D).rotation.x = (hoof_ang - pitch) - sol.y
		else:
			var th := 0.42 + 0.42 * clampf((foot_f - rest_f) / maxf(stride_reach, 0.01), -0.6, 0.6) * k + 0.1 * k
			var sf := -root.z + HIND_THIGH * sin(th)
			var sy := root.y - HIND_THIGH * cos(th)
			var sol2 := _ik2(sf, sy, tf, ty, HIND_GASKIN, HIND_CANNON, -1.0)
			(leg["thigh"] as Node3D).rotation.x = th
			(leg["upper"] as Node3D).rotation.x = sol2.x - th
			(leg["lower"] as Node3D).rotation.x = sol2.y - sol2.x
			(leg["hoof"] as Node3D).rotation.x = (hoof_ang - pitch) - sol2.y
		# hoof strike: sparks where the hoof lands
		if sparks_enabled and k > 0.35 and p < _prev_leg_p[i] and i < _sparks.size():
			var sp := _sparks[i]
			sp.position = Vector3(side, 0.03, -foot_f)
			sp.restart()
			sp.emitting = true
		_prev_leg_p[i] = p
	# neck chain: stretch out and bob with the stride
	var base := 1.1 - deg_to_rad(neck_stretch_deg) * k - deg_to_rad(neck_bob_deg) * k * 0.5 * cos(TAU * (ph - 0.12)) + sin(t * 0.8) * 0.035 * idle
	_neck[0].rotation.x = base
	var arch := -0.105 + 0.045 * k - 0.012 * k * cos(TAU * (ph - 0.2)) + sin(t * 0.8 + 1.0) * 0.006 * idle
	for i in range(1, _neck.size()):
		_neck[i].rotation.x = arch
		_neck[i].rotation.y = sin(t * 0.6 + float(i)) * 0.012 * idle
	_head.rotation.x = lerpf(-1.32, -1.04, k) + deg_to_rad(neck_bob_deg) * k * 0.35 * cos(TAU * (ph - 0.3)) + sin(t * 1.1) * 0.03 * idle
	_jaw.rotation.x = -0.05 - 0.07 * k * (0.5 + 0.5 * sin(TAU * ph)) - _boost * 0.12
	for e in _ears.size():
		_ears[e].rotation.x = lerpf(-0.15, 0.55, k) + sin(t * 2.3 + float(e) * 2.0) * 0.08 * idle
	# tail streams out behind at speed, hangs when standing
	_tail.rotation.x = lerpf(0.9, 0.14, k) + 0.07 * k * sin(TAU * (ph + 0.35)) + sin(t * 1.3) * 0.04 * idle
	_tail.rotation.y = sin(t * 0.9) * 0.08 * idle
	if _jockey != null:
		# the jockey floats over the saddle, soaking up the heave
		_jockey.position.y = -body_heave * k * 0.7 * cos(TAU * (ph - 0.86)) + 0.02 * k
		_jockey.rotation.x = -pitch * 0.6 - 0.04 * k * sin(TAU * (ph - 0.1))
	if _dust != null:
		_dust.visible = dust_enabled and k > 0.45
	_m_mane.set_shader_parameter("flow", k)
	if _boost > 0.0:
		_boost = maxf(_boost - dt * 1.6, 0.0)
		_m_glow_a.set_shader_parameter("boost", _boost)
		_m_glow_b.set_shader_parameter("boost", _boost)
		_m_mane.set_shader_parameter("boost", _boost)
	_update_reins()

## A kick landed: every light on the horse flares and all four hooves throw sparks.
func kick_flash() -> void:
	_boost = 1.0
	if not sparks_enabled:
		return
	for i in _sparks.size():
		var leg: Dictionary = _legs[i]
		_sparks[i].position = Vector3(float(leg["side"]), 0.05, -float(leg["rest_f"]))
		_sparks[i].restart()
		_sparks[i].emitting = true

## World transform of the saddle (where a rider's seat goes); it follows the gallop.
func seat_global() -> Transform3D:
	return _seat.global_transform

## Height of the saddle top above the ground at rest, after horse_scale.
func seat_height() -> float:
	return (_seat.position.y + BODY_RAISE) * horse_scale

# ---------------------------------------------------------------- build

func _ready() -> void:
	_seed = float(hash(get_instance_id()) % 1000) * 0.013
	_last_msec = Time.get_ticks_msec()
	_make_materials()
	_rig = Node3D.new()
	_rig.name = "Rig"
	_rig.scale = Vector3.ONE * horse_scale
	add_child(_rig)
	_body = Node3D.new()
	_body.name = "Body"
	_rig.add_child(_body)
	_build_barrel()
	_build_saddle()
	_build_neck_and_head()
	_build_tail()
	_legs = [_build_leg(false, -1.0), _build_leg(false, 1.0), _build_leg(true, -1.0), _build_leg(true, 1.0)]
	if with_jockey:
		_build_jockey()
	_build_reins()
	_merge_all()
	_build_particles()
	pose(0.0, 0.0)

static func P(f: float, y: float, x: float = 0.0) -> Vector3:
	return Vector3(x, y, -f)

func _make_materials() -> void:
	if detail_kit == null:
		detail_kit = DetailKit.new()
	if _glow_shader == null:
		_glow_shader = Shader.new()
		_glow_shader.code = GLOW_SHADER
		_mane_shader = Shader.new()
		_mane_shader.code = MANE_SHADER
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.035
		n.fractal_octaves = 4
		_noise_rough = NoiseTexture2D.new()
		_noise_rough.width = 256
		_noise_rough.height = 256
		_noise_rough.seamless = true
		_noise_rough.noise = n
		_noise_normal = NoiseTexture2D.new()
		_noise_normal.width = 256
		_noise_normal.height = 256
		_noise_normal.seamless = true
		_noise_normal.as_normal_map = true
		_noise_normal.bump_strength = 3.0
		_noise_normal.noise = n
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_soft_dot = GradientTexture2D.new()
		_soft_dot.gradient = g
		_soft_dot.fill = GradientTexture2D.FILL_RADIAL
		_soft_dot.fill_from = Vector2(0.5, 0.5)
		_soft_dot.fill_to = Vector2(0.5, 0.0)
		_soft_dot.width = 64
		_soft_dot.height = 64
	_m_armor = StandardMaterial3D.new()
	_m_armor.albedo_color = armor_color
	_m_armor.metallic = 0.8
	_m_armor.roughness = 0.4
	_m_armor.roughness_texture = _noise_rough
	_m_armor.normal_enabled = true
	_m_armor.normal_texture = _noise_normal
	_m_armor.normal_scale = 0.22
	_m_armor.uv1_triplanar = true
	_m_armor.uv1_scale = Vector3(2.2, 2.2, 2.2)
	_m_armor.clearcoat_enabled = true
	_m_armor.clearcoat = 0.35
	_m_armor.clearcoat_roughness = 0.25
	_m_armor.rim_enabled = true
	_m_armor.rim = 0.25
	_m_armor.rim_tint = 0.4
	detail_kit.apply_pbr_detail(_m_armor, "horse_coat")
	_m_chassis = StandardMaterial3D.new()
	_m_chassis.albedo_color = chassis_color
	_m_chassis.metallic = 0.75
	_m_chassis.roughness = 0.48
	_m_chassis.roughness_texture = _noise_rough
	_m_chassis.uv1_triplanar = true
	_m_chassis.uv1_scale = Vector3(4.0, 4.0, 4.0)
	detail_kit.apply_pbr_detail(_m_chassis, "rail_painted_metal")
	_m_chrome = StandardMaterial3D.new()
	_m_chrome.albedo_color = Color(0.86, 0.88, 0.92)
	_m_chrome.metallic = 1.0
	_m_chrome.roughness = 0.14
	detail_kit.apply_pbr_detail(_m_chrome, "rail_painted_metal", {"alb": 0.0, "bump": 0.4})
	_m_glow_a = _glow_mat(glow_a)
	_m_glow_b = _glow_mat(glow_b)
	_m_mane = ShaderMaterial.new()
	_m_mane.shader = _mane_shader
	_m_mane.set_shader_parameter("col_a", glow_a)
	_m_mane.set_shader_parameter("col_b", glow_b)
	_m_mane.set_shader_parameter("energy", mane_energy * detail_kit.emission_scale())
	_m_mane.set_shader_parameter("wave_amp", mane_wave_amount)
	_m_mane.set_shader_parameter("wave_speed", mane_wave_speed)

func _glow_mat(c: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _glow_shader
	m.set_shader_parameter("col", c)
	m.set_shader_parameter("energy", glow_energy * detail_kit.emission_scale())
	return m

func _flat(c: Color, rough: float, metal: float = 0.0, preset: String = "") -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if preset != "" and detail_kit != null:
		detail_kit.apply_pbr_detail(m, preset)
	return m

func _mi(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	if not shadow:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m

func _node(parent: Node3D, pos: Vector3, node_name: String = "") -> Node3D:
	var n := Node3D.new()
	if node_name != "":
		n.name = node_name
	n.position = pos
	parent.add_child(n)
	return n

func _cyl(parent: Node3D, r_top: float, r_bot: float, h: float, mat: Material, pos: Vector3, sides: int = 12, shadow: bool = false) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	return _mi(parent, c, mat, pos, shadow)

func _ball(parent: Node3D, r: float, mat: Material, pos: Vector3, squash: Vector3 = Vector3.ONE, shadow: bool = false) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 14
	s.rings = 8
	var m := _mi(parent, s, mat, pos, shadow)
	m.scale = squash
	return m

func _torus(parent: Node3D, r_in: float, r_out: float, mat: Material, pos: Vector3, shadow: bool = false) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = r_in
	t.outer_radius = r_out
	t.rings = 18
	t.ring_segments = 8
	return _mi(parent, t, mat, pos, shadow)

## Hydraulic ram between two points: dark sleeve, chrome rod, collar and end knuckles.
func _strut(parent: Node3D, a: Vector3, b: Vector3, r: float) -> void:
	var d := b - a
	var ln := d.length()
	var n := _node(parent, a)
	n.basis = _basis_y_to(d)
	_cyl(n, r, r * 1.1, ln * 0.58, _m_chassis, Vector3(0.0, ln * 0.29, 0.0), 10)
	_cyl(n, r * 0.52, r * 0.52, ln * 0.5, _m_chrome, Vector3(0.0, ln * 0.74, 0.0), 8)
	_cyl(n, r * 1.3, r * 1.3, r * 0.9, _m_chassis, Vector3(0.0, ln * 0.58, 0.0), 10)
	_ball(n, r * 1.2, _m_chassis, Vector3.ZERO)
	_ball(n, r * 1.05, _m_chassis, Vector3(0.0, ln, 0.0))

## Joint hinge across the leg (axis = X): dark drum, glowing magenta caps, chrome pin.
func _hinge(parent: Node3D, r: float, w: float) -> void:
	var n := _node(parent, Vector3.ZERO)
	n.rotation.z = PI * 0.5
	_cyl(n, r, r, w, _m_chassis, Vector3.ZERO, 14, true)
	_cyl(n, r * 0.7, r * 0.7, w + 0.018, _m_glow_b, Vector3.ZERO, 14)
	_cyl(n, r * 0.3, r * 0.3, w + 0.034, _m_chrome, Vector3.ZERO, 8)

static func _basis_y_to(d: Vector3) -> Basis:
	var y := d.normalized()
	var x := y.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	return Basis(x, y, x.cross(y))

## Two-bone IK in the forward/up plane. Angles are measured from straight down, positive = forward.
## bend +1 puts the middle joint in front of the root-to-target line (a foreleg's knee), -1 behind it (a hock).
static func _ik2(rf: float, ry: float, tf: float, ty: float, l1: float, l2: float, bend: float) -> Vector2:
	var dx := tf - rf
	var dy := ty - ry
	var d := clampf(sqrt(dx * dx + dy * dy), absf(l1 - l2) + 0.01, l1 + l2 - 0.004)
	var base := atan2(dx, -dy)
	var a1 := base + bend * acos(clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0))
	var kf := rf + l1 * sin(a1)
	var ky := ry - l1 * cos(a1)
	# aim the lower bone at the (reach-limited) target
	var ex := rf + sin(base) * d
	var ey := ry - cos(base) * d
	return Vector2(a1, atan2(ex - kf, -(ey - ky)))

# ---- lofted surfaces ----

static func ring_at(rings: Array, u: float) -> Array:
	var n: int = rings.size()
	var x: float = clampf(u, 0.0, 1.0) * float(n - 1)
	var i: int = mini(int(floor(x)), n - 2)
	var t: float = x - float(i)
	var r0: Array = rings[maxi(i - 1, 0)]
	var r1: Array = rings[i]
	var r2: Array = rings[i + 1]
	var r3: Array = rings[mini(i + 2, n - 1)]
	var c: Vector3 = (r1[0] as Vector3).cubic_interpolate(r2[0] as Vector3, r0[0] as Vector3, r3[0] as Vector3, t)
	var rx: float = cubic_interpolate(float(r1[1]), float(r2[1]), float(r0[1]), float(r3[1]), t)
	var ry: float = cubic_interpolate(float(r1[2]), float(r2[2]), float(r0[2]), float(r3[2]), t)
	return [c, maxf(rx, 0.0008), maxf(ry, 0.0008)]

## [centre, side axis, up axis, rx, ry] of the tube at u. `up` fixes the roll (must not be parallel to the tube).
static func frame_at(rings: Array, u: float, up: Vector3) -> Array:
	var r: Array = ring_at(rings, u)
	var d: float = 0.12 / float(maxi(rings.size() - 1, 1))
	var a: Vector3 = ring_at(rings, u - d)[0]
	var b: Vector3 = ring_at(rings, u + d)[0]
	var t: Vector3 = b - a
	if t.length() < 0.00001:
		t = Vector3.FORWARD
	t = t.normalized()
	var side: Vector3 = t.cross(up)
	if side.length() < 0.001:
		side = t.cross(Vector3.RIGHT)
	side = side.normalized()
	return [r[0], side, side.cross(t).normalized(), r[1], r[2]]

## Point on the tube surface: a = 0 on the `up` side, PI/2 on the side axis. grow pushes it outward.
static func surf(rings: Array, u: float, a: float, grow: float, up: Vector3 = Vector3.UP) -> Vector3:
	var fr: Array = frame_at(rings, u, up)
	return (fr[0] as Vector3) + (fr[1] as Vector3) * (sin(a) * (float(fr[3]) + grow)) + (fr[2] as Vector3) * (cos(a) * (float(fr[4]) + grow))

## Fraction u along the rings where the tube centre reaches forward distance f (rings must run steadily along Z).
static func u_at_f(rings: Array, f: float) -> float:
	var lo := 0.0
	var hi := 1.0
	var rising: bool = (ring_at(rings, 1.0)[0] as Vector3).z < (ring_at(rings, 0.0)[0] as Vector3).z
	for i in 22:
		var mid := (lo + hi) * 0.5
		var mf: float = -(ring_at(rings, mid)[0] as Vector3).z
		if (mf < f) == rising:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5

## Smooth tube / armor plate through elliptical rings [centre, rx, ry]. Options: up, a0, a1 (arc), u0, u1 (span),
## grow / grow_end (offset outward), lip (plate edges curl in by this much), rows, cap.
static func loft(rings: Array, segs: int, o: Dictionary = {}) -> ArrayMesh:
	var up: Vector3 = o.get("up", Vector3.UP)
	var a0: float = o.get("a0", 0.0)
	var a1: float = o.get("a1", TAU)
	var u0: float = o.get("u0", 0.0)
	var u1: float = o.get("u1", 1.0)
	var grow: float = o.get("grow", 0.0)
	var grow_end: float = o.get("grow_end", grow)
	var lip: float = o.get("lip", 0.0)
	var rows: int = o.get("rows", maxi(int(ceil((u1 - u0) * float(rings.size() - 1) * 4.0)), 2))
	var us: Array[float] = []
	var ud: Array[float] = []
	for i in rows + 1:
		us.append(lerpf(u0, u1, float(i) / float(rows)))
		ud.append(0.0)
	var angs: Array[float] = []
	var ad: Array[float] = []
	for j in segs + 1:
		angs.append(lerpf(a0, a1, float(j) / float(segs)))
		ad.append(0.0)
	if lip > 0.0:
		var eu: float = (u1 - u0) / float(rows) * 0.35
		us.insert(1, u0 + eu)
		ud.insert(1, 0.0)
		ud[0] = lip
		us.insert(us.size() - 1, u1 - eu)
		ud.insert(ud.size() - 1, 0.0)
		ud[ud.size() - 1] = lip
		if absf((a1 - a0) - TAU) > 0.01:
			var ea: float = (a1 - a0) / float(segs) * 0.35
			angs.insert(1, a0 + ea)
			ad.insert(1, 0.0)
			ad[0] = lip
			angs.insert(angs.size() - 1, a1 - ea)
			ad.insert(ad.size() - 1, 0.0)
			ad[ad.size() - 1] = lip
	var grid: Array[PackedVector3Array] = []
	var centres: PackedVector3Array = PackedVector3Array()
	for i in us.size():
		var fr: Array = frame_at(rings, us[i], up)
		var c: Vector3 = fr[0]
		var side: Vector3 = fr[1]
		var upv: Vector3 = fr[2]
		var g: float = lerpf(grow, grow_end, (us[i] - u0) / maxf(u1 - u0, 0.0001))
		var row := PackedVector3Array()
		for j in angs.size():
			var drop: float = maxf(ud[i], ad[j])
			row.append(c + side * (sin(angs[j]) * maxf(float(fr[3]) + g - drop, 0.0006)) + upv * (cos(angs[j]) * maxf(float(fr[4]) + g - drop, 0.0006)))
		grid.append(row)
		centres.append(c)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nu: int = us.size()
	var na: int = angs.size()
	for i in nu - 1:
		var r0: PackedVector3Array = grid[i]
		var r1: PackedVector3Array = grid[i + 1]
		var v0 := float(i) / float(nu - 1)
		var v1 := float(i + 1) / float(nu - 1)
		for j in na - 1:
			var h0 := float(j) / float(na - 1)
			var h1 := float(j + 1) / float(na - 1)
			st.set_uv(Vector2(h0, v0))
			st.add_vertex(r0[j])
			st.set_uv(Vector2(h0, v1))
			st.add_vertex(r1[j])
			st.set_uv(Vector2(h1, v0))
			st.add_vertex(r0[j + 1])
			st.set_uv(Vector2(h1, v0))
			st.add_vertex(r0[j + 1])
			st.set_uv(Vector2(h0, v1))
			st.add_vertex(r1[j])
			st.set_uv(Vector2(h1, v1))
			st.add_vertex(r1[j + 1])
	if bool(o.get("cap", false)):
		var first: PackedVector3Array = grid[0]
		var last: PackedVector3Array = grid[nu - 1]
		for j in na - 1:
			st.set_uv(Vector2(0.5, 0.0))
			st.add_vertex(centres[0])
			st.add_vertex(first[j])
			st.add_vertex(first[j + 1])
			st.set_uv(Vector2(0.5, 1.0))
			st.add_vertex(centres[nu - 1])
			st.add_vertex(last[j + 1])
			st.add_vertex(last[j])
	st.generate_normals()
	return st.commit()

## Thin glowing strip that hugs a tube: from (u_a, ang_a) to (u_b, ang_b), `width_u` wide along the tube
## (for a strip that runs round it) and/or `width_a` radians wide round it (for a strip that runs along it).
static func strip_on(rings: Array, ua: float, aa: float, ub: float, ab: float, width_u: float, grow: float, up: Vector3 = Vector3.UP, width_a: float = 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 8
	for i in steps:
		var t0 := float(i) / float(steps)
		var t1 := float(i + 1) / float(steps)
		var w0 := width_u * (0.45 + 0.55 * sin(PI * clampf(t0, 0.06, 0.94)))
		var w1 := width_u * (0.45 + 0.55 * sin(PI * clampf(t1, 0.06, 0.94)))
		var h0 := width_a * (0.45 + 0.55 * sin(PI * clampf(t0, 0.06, 0.94)))
		var h1 := width_a * (0.45 + 0.55 * sin(PI * clampf(t1, 0.06, 0.94)))
		var p00 := surf(rings, lerpf(ua, ub, t0) - w0, lerpf(aa, ab, t0) - h0, grow, up)
		var p01 := surf(rings, lerpf(ua, ub, t0) + w0, lerpf(aa, ab, t0) + h0, grow, up)
		var p10 := surf(rings, lerpf(ua, ub, t1) - w1, lerpf(aa, ab, t1) - h1, grow, up)
		var p11 := surf(rings, lerpf(ua, ub, t1) + w1, lerpf(aa, ab, t1) + h1, grow, up)
		for tri: Array in [[p00, t0, p10, t1, p01, t0], [p01, t0, p10, t1, p11, t1], [p00, t0, p01, t0, p10, t1], [p01, t0, p11, t1, p10, t1]]:
			st.set_uv(Vector2(0.5, float(tri[1])))
			st.add_vertex(tri[0])
			st.set_uv(Vector2(0.5, float(tri[3])))
			st.add_vertex(tri[2])
			st.set_uv(Vector2(0.5, float(tri[5])))
			st.add_vertex(tri[4])
	st.generate_normals()
	return st.commit()

# ---- body ----

func _build_barrel() -> void:
	# rings run tail -> chest: round hindquarters, tucked flank, deep girth, narrow chest
	_barrel = [
		[P(-1.06, 1.36), 0.05, 0.07],
		[P(-0.98, 1.37), 0.19, 0.22],
		[P(-0.8, 1.36), 0.285, 0.33],
		[P(-0.56, 1.335), 0.3, 0.355],
		[P(-0.28, 1.3), 0.262, 0.3],
		[P(0.05, 1.265), 0.275, 0.345],
		[P(0.36, 1.25), 0.285, 0.41],
		[P(0.62, 1.275), 0.262, 0.395],
		[P(0.8, 1.31), 0.19, 0.3],
		[P(0.9, 1.34), 0.07, 0.1],
	]
	var b := _barrel
	_mi(_body, loft(b, 22, {"cap": true}), _m_chassis)
	# armor plates with dark seams between them: croup, loin, back, girth, chest, belly keel
	_mi(_body, loft(b, 20, {"u0": u_at_f(b, -1.01), "u1": u_at_f(b, -0.63), "a0": -2.0, "a1": 2.0, "grow": 0.024, "lip": 0.022}), _m_armor)
	_mi(_body, loft(b, 16, {"u0": u_at_f(b, -0.59), "u1": u_at_f(b, -0.4), "a0": -1.5, "a1": 1.5, "grow": 0.022, "lip": 0.02}), _m_armor)
	_mi(_body, loft(b, 14, {"u0": u_at_f(b, -0.36), "u1": u_at_f(b, 0.22), "a0": -1.1, "a1": 1.1, "grow": 0.022, "lip": 0.02}), _m_armor)
	_mi(_body, loft(b, 20, {"u0": u_at_f(b, 0.27), "u1": u_at_f(b, 0.55), "a0": -2.3, "a1": 2.3, "grow": 0.026, "lip": 0.024}), _m_armor)
	_mi(_body, loft(b, 20, {"u0": u_at_f(b, 0.6), "u1": u_at_f(b, 0.87), "a0": -2.45, "a1": 2.45, "grow": 0.028, "lip": 0.024}), _m_armor)
	_mi(_body, loft(b, 8, {"u0": u_at_f(b, -0.5), "u1": u_at_f(b, 0.62), "a0": 2.6, "a1": TAU - 2.6, "grow": 0.02, "lip": 0.018}), _m_armor)
	for s: float in [-1.0, 1.0]:
		# flank guards behind the gills
		_mi(_body, loft(b, 6, {"u0": u_at_f(b, -0.36), "u1": u_at_f(b, -0.3), "a0": s * 1.2 if s > 0.0 else -2.4, "a1": 2.4 if s > 0.0 else -1.2, "grow": 0.02, "lip": 0.016, "rows": 2}), _m_armor)
		# light seams set down between the plates: magenta at the shoulder, cyan at the hip
		_mi(_body, strip_on(b, u_at_f(b, 0.575), s * 0.25, u_at_f(b, 0.575), s * 2.25, 0.0045, 0.013), _m_glow_b, Vector3.ZERO, false)
		_mi(_body, strip_on(b, u_at_f(b, -0.61), s * 0.2, u_at_f(b, -0.61), s * 1.45, 0.004, 0.011), _m_glow_a, Vector3.ZERO, false)
		# raised edge lights on the girth and croup plates
		_mi(_body, strip_on(b, u_at_f(b, 0.3), s * 1.2, u_at_f(b, 0.3), s * 2.2, 0.005, 0.03), _m_glow_b, Vector3.ZERO, false)
		_mi(_body, strip_on(b, u_at_f(b, -0.66), s * 1.25, u_at_f(b, -0.84), s * 1.95, 0.005, 0.028), _m_glow_a, Vector3.ZERO, false)
		# panel lines scored into the croup and chest plates
		_mi(_body, strip_on(b, u_at_f(b, -0.99), s * 0.8, u_at_f(b, -0.65), s * 0.8, 0.0, 0.0262, Vector3.UP, 0.014), _m_chassis, Vector3.ZERO, false)
		_mi(_body, strip_on(b, u_at_f(b, 0.62), s * 1.15, u_at_f(b, 0.85), s * 1.15, 0.0, 0.0302, Vector3.UP, 0.014), _m_chassis, Vector3.ZERO, false)
		_mi(_body, strip_on(b, u_at_f(b, 0.73), s * 1.2, u_at_f(b, 0.73), s * 2.35, 0.0022, 0.0302), _m_chassis, Vector3.ZERO, false)
		# chest chevron light
		_mi(_body, strip_on(b, u_at_f(b, 0.79), s * 0.22, u_at_f(b, 0.845), s * 1.0, 0.0045, 0.034), _m_glow_a, Vector3.ZERO, false)
	# rib-cage gills: slanted glowing slits set in bright frames on both flanks
	for s2: float in [-1.0, 1.0]:
		for g in 5:
			var fc := -0.2 + float(g) * 0.105
			var u_top := u_at_f(b, fc + 0.055)
			var u_bot := u_at_f(b, fc - 0.06)
			var wu := 0.0072
			_mi(_body, strip_on(b, u_top, s2 * 1.24, u_bot, s2 * 2.18, wu * 1.8, 0.007), _m_chrome, Vector3.ZERO, false)
			_mi(_body, strip_on(b, u_top, s2 * 1.27, u_bot, s2 * 2.14, wu, 0.012), _m_glow_a, Vector3.ZERO, false)
	# spine ridge
	var spine: Array = []
	for i in 7:
		var f := lerpf(-0.98, -0.44, float(i) / 6.0)
		spine.append([surf(b, u_at_f(b, f), 0.0, 0.03), 0.022, 0.012])
	_mi(_body, loft(spine, 6, {"cap": true}), _m_chrome, Vector3.ZERO, false)
	# exposed hydraulics under the flanks, between the plates
	for s3: float in [-1.0, 1.0]:
		_strut(_body, surf(b, u_at_f(b, -0.42), s3 * 2.3, 0.012), surf(b, u_at_f(b, 0.2), s3 * 2.42, 0.012), 0.02)
		_strut(_body, surf(b, u_at_f(b, 0.22), s3 * 1.75, 0.01), surf(b, u_at_f(b, -0.3), s3 * 2.0, 0.006), 0.014)

func _build_saddle() -> void:
	var b := _barrel
	var cloth := _flat(saddle_cloth_color, 0.82, 0.0, "rider_cloth")
	var trim := _flat(saddle_cloth_color.lightened(0.55), 0.6, 0.3, "rider_cloth")
	var leather := _flat(Color(0.07, 0.06, 0.07), 0.5, 0.1, "leather_tack")
	leather.clearcoat_enabled = true
	leather.clearcoat = 0.4
	_mi(_body, loft(b, 14, {"u0": u_at_f(b, -0.32), "u1": u_at_f(b, 0.44), "a0": -1.16, "a1": 1.16, "grow": 0.03, "lip": 0.012}), cloth)
	_mi(_body, loft(b, 14, {"u0": u_at_f(b, -0.34), "u1": u_at_f(b, -0.3), "a0": -1.18, "a1": 1.18, "grow": 0.034, "rows": 1}), trim, Vector3.ZERO, false)
	_mi(_body, loft(b, 14, {"u0": u_at_f(b, 0.42), "u1": u_at_f(b, 0.46), "a0": -1.18, "a1": 1.18, "grow": 0.034, "rows": 1}), trim, Vector3.ZERO, false)
	# seat with a raised pommel and cantle
	_mi(_body, loft(b, 12, {"u0": u_at_f(b, -0.12), "u1": u_at_f(b, 0.38), "a0": -0.8, "a1": 0.8, "grow": 0.046, "lip": 0.02}), leather)
	for f: float in [-0.12, 0.38]:
		var bump: Array = []
		for i in 7:
			var a := lerpf(-0.62, 0.62, float(i) / 6.0)
			var r := 0.034 * sin(PI * (float(i) + 0.6) / 7.2)
			bump.append([surf(b, u_at_f(b, f), a, 0.05), maxf(r, 0.008), maxf(r * 1.5, 0.01)])
		_mi(_body, loft(bump, 8, {"up": Vector3.FORWARD, "cap": true}), leather, Vector3.ZERO, false)
	# girth strap, stirrup leathers and irons
	_mi(_body, loft(b, 22, {"u0": u_at_f(b, 0.26), "u1": u_at_f(b, 0.32), "grow": 0.03, "rows": 1}), leather, Vector3.ZERO, false)
	for s: float in [-1.0, 1.0]:
		var top := surf(b, u_at_f(b, 0.2), s * 1.0, 0.04)
		var iron := Vector3(s * 0.36, 1.0, -0.2)
		_mi(_body, loft([[top, 0.006, 0.02], [top.lerp(iron, 0.5) + Vector3(s * 0.03, 0.0, 0.0), 0.006, 0.02], [iron + Vector3(0.0, 0.06, 0.0), 0.006, 0.018]], 6, {"up": Vector3.FORWARD}), leather, Vector3.ZERO, false)
		var ring := _torus(_body, 0.045, 0.062, _m_chrome, iron)
		ring.rotation = Vector3(0.0, 0.0, PI * 0.5)
		# saddle-cloth number, readable from each side
		var lp := surf(b, u_at_f(b, -0.2), s * 0.9, 0.036)
		var nrm := (lp - (ring_at(b, u_at_f(b, -0.2))[0] as Vector3)).normalized()
		var lbl := Label3D.new()
		lbl.text = str(saddle_number)
		lbl.font_size = 96
		lbl.pixel_size = 0.0018
		lbl.modulate = number_color
		lbl.outline_modulate = Color(0.0, 0.0, 0.0, 0.9)
		lbl.outline_size = 14
		lbl.double_sided = false
		if ResourceLoader.exists("res://fonts/frosty_ui.tres"):
			lbl.font = load("res://fonts/frosty_ui.tres") as Font
		var xr := Vector3(0.0, 0.0, -s)
		var yr := nrm.cross(xr).normalized()
		lbl.transform = Transform3D(Basis(yr.cross(nrm).normalized(), yr, nrm), lp)
		_body.add_child(lbl)
	_seat = _node(_body, P(0.12, 1.66), "Seat")

func _build_neck_and_head() -> void:
	var parent: Node3D = _body
	var pos := P(0.6, 1.4)
	# gorget: a fixed collar that covers the joint where the neck leaves the chest and withers
	var crest_up := Vector3(0.0, 0.5, 0.86)
	var collar: Array = [[P(0.47, 1.33), 0.215, 0.36], [P(0.58, 1.47), 0.21, 0.335], [P(0.66, 1.6), 0.2, 0.3]]
	_mi(_body, loft(collar, 18, {"up": crest_up, "a0": -2.55, "a1": 2.55, "grow": 0.0, "lip": 0.02, "rows": 5}), _m_armor)
	for sc: float in [-1.0, 1.0]:
		_mi(_body, strip_on(collar, 0.5, sc * 0.5, 0.5, sc * 2.3, 0.05, 0.006, crest_up), _m_glow_a, Vector3.ZERO, false)
	var mane_specs_all: Array = []
	for i in SEG_NECK:
		var n := _node(parent, pos, "Neck%d" % i)
		_neck.append(n)
		var t0 := float(i) / float(SEG_NECK)
		var t1 := float(i + 1) / float(SEG_NECK)
		var rx0 := lerpf(0.182, 0.116, t0)
		var ry0 := lerpf(0.305, 0.16, t0)
		var rx1 := lerpf(0.182, 0.116, t1)
		var ry1 := lerpf(0.305, 0.16, t1)
		var core: Array = [[Vector3(0.0, 0.0, 0.05), rx0 * 0.9, ry0 * 0.9], [Vector3(0.0, 0.0, -NECK_LEN * 0.5), (rx0 + rx1) * 0.45, (ry0 + ry1) * 0.45], [Vector3(0.0, 0.0, -NECK_LEN - 0.05), rx1 * 0.9, ry1 * 0.9]]
		_mi(n, loft(core, 14, {"rows": 4}), _m_chassis)
		# overlapping armor lame: flared at the back edge, tucked under the next one
		var lame: Array = [[Vector3(0.0, 0.0, 0.045), rx0, ry0], [Vector3(0.0, 0.0, -NECK_LEN + 0.012), rx1, ry1]]
		_mi(n, loft(lame, 16, {"a0": -2.5, "a1": 2.5, "grow": 0.034, "grow_end": 0.006, "lip": 0.016, "rows": 4}), _m_armor)
		# throat line and a small ram between the lames
		_mi(n, strip_on(lame, 0.1, PI, 0.9, PI, 0.0, 0.004, Vector3.UP, 0.13), _m_glow_a, Vector3.ZERO, false)
		# a magenta slash on each side of every lame
		for sl: float in [-1.0, 1.0]:
			_mi(n, strip_on(lame, 0.42, sl * 0.95, 0.62, sl * 2.15, 0.07, 0.024), _m_glow_b, Vector3.ZERO, false)
		for s: float in [-1.0, 1.0]:
			_strut(n, Vector3(s * rx0 * 0.62, -ry0 * 0.78, 0.01), Vector3(s * rx1 * 0.62, -ry1 * 0.8, -NECK_LEN), 0.011)
		# glowing crest rail the mane burns out of
		_mi(n, loft([[Vector3(0.0, ry0 + 0.03, 0.03), 0.014, 0.012], [Vector3(0.0, ry1 + 0.012, -NECK_LEN + 0.02), 0.012, 0.01]], 6, {"cap": true, "rows": 2}), _m_glow_a, Vector3.ZERO, false)
		var specs: Array = []
		for m in 3:
			var z := lerpf(0.02, -NECK_LEN + 0.03, (float(m) + 0.5) / 3.0)
			var y := lerpf(ry0 + 0.03, ry1 + 0.012, (float(m) + 0.5) / 3.0)
			var rnd := _rand(float(i * 7 + m * 3))
			var ln := mane_length * lerpf(1.12, 0.8, t0) * lerpf(0.82, 1.2, rnd)
			specs.append([Vector3(0.0, y, z), Vector3((rnd - 0.5) * 0.5, 0.56, 0.84), ln, 0.08, rnd, 0.4, 0.075])
			specs.append([Vector3(0.0, y - 0.01, z), Vector3((0.5 - rnd) * 0.85, 0.36, 0.95), ln * 0.78, 0.055, fposmod(rnd + 0.37, 1.0), 0.5, 0.11])
		_mi(n, _strand_mesh(specs), _m_mane, Vector3.ZERO, false)
		parent = n
		pos = Vector3(0.0, 0.0, -NECK_LEN)
	# ---- head ----
	_head = _node(parent, pos, "Head")
	var h: Array = [
		[Vector3(0.0, 0.02, 0.1), 0.07, 0.08],
		[Vector3(0.0, 0.03, 0.0), 0.125, 0.145],
		[Vector3(0.0, 0.02, -0.14), 0.13, 0.15],
		[Vector3(0.0, -0.005, -0.3), 0.105, 0.125],
		[Vector3(0.0, -0.03, -0.46), 0.078, 0.095],
		[Vector3(0.0, -0.045, -0.58), 0.072, 0.085],
		[Vector3(0.0, -0.05, -0.66), 0.062, 0.07],
		[Vector3(0.0, -0.055, -0.705), 0.03, 0.035],
	]
	_mi(_head, loft(h, 16, {"cap": true}), _m_chassis)
	# face plate (chanfron), cheek plates, muzzle cap
	_mi(_head, loft(h, 14, {"u0": 0.1, "u1": 0.9, "a0": -1.22, "a1": 1.22, "grow": 0.014, "lip": 0.014}), _m_armor)
	_mi(_head, loft(h, 6, {"u0": 0.14, "u1": 0.52, "a0": 1.5, "a1": 2.5, "grow": 0.012, "lip": 0.012}), _m_armor)
	_mi(_head, loft(h, 6, {"u0": 0.14, "u1": 0.52, "a0": -2.5, "a1": -1.5, "grow": 0.012, "lip": 0.012}), _m_armor)
	_mi(_head, loft(h, 14, {"u0": 0.86, "u1": 0.985, "grow": 0.008, "lip": 0.006}), _m_armor, Vector3.ZERO, false)
	# nasal ridge and glowing nostril vents
	_mi(_head, strip_on(h, 0.36, 0.0, 0.84, 0.0, 0.0, 0.024, Vector3.UP, 0.1), _m_chrome, Vector3.ZERO, false)
	for s2: float in [-1.0, 1.0]:
		_ball(_head, 0.02, _m_glow_a, surf(h, 0.93, s2 * 0.75, 0.004), Vector3(0.8, 0.7, 1.7))
		# eyes: slanted cyan lenses in dark sockets under a brow ridge
		var eye_pos := surf(h, 0.3, s2 * 1.25, 0.004)
		var socket := _ball(_head, 0.05, _m_chassis, eye_pos - Vector3(s2 * 0.012, 0.0, 0.0), Vector3(0.6, 0.85, 1.35))
		socket.rotation.x = 0.3
		var lens := _ball(_head, 0.036, _m_glow_a, eye_pos + Vector3(s2 * 0.004, 0.0, 0.0), Vector3(0.55, 0.62, 1.5))
		lens.rotation.x = 0.3
		_mi(_head, loft([[surf(h, 0.22, s2 * 0.98, 0.014), 0.02, 0.012], [surf(h, 0.3, s2 * 0.95, 0.03), 0.026, 0.014], [surf(h, 0.39, s2 * 1.02, 0.016), 0.016, 0.01]], 6, {"cap": true}), _m_armor, Vector3.ZERO, false)
		# jowl disc with a magenta ring
		var jd := _node(_head, surf(h, 0.2, s2 * 1.9, 0.006))
		jd.rotation.z = PI * 0.5
		_cyl(jd, 0.058, 0.066, 0.02, _m_armor, Vector3.ZERO, 16)
		_cyl(jd, 0.03, 0.03, 0.026, _m_glow_b, Vector3.ZERO, 12)
		# ears
		var ear := _node(_head, Vector3(s2 * 0.078, 0.15, 0.035), "Ear")
		ear.rotation.z = -s2 * 0.28
		_mi(ear, loft([[Vector3.ZERO, 0.036, 0.024], [Vector3(0.0, 0.08, 0.0), 0.033, 0.018], [Vector3(0.0, 0.15, -0.012), 0.014, 0.009], [Vector3(0.0, 0.178, -0.018), 0.003, 0.003]], 8, {"up": Vector3.FORWARD}), _m_armor, Vector3.ZERO, false)
		_mi(ear, strip_on([[Vector3.ZERO, 0.036, 0.024], [Vector3(0.0, 0.08, 0.0), 0.033, 0.018], [Vector3(0.0, 0.15, -0.012), 0.014, 0.009]], 0.15, 0.0, 0.85, 0.0, 0.0, 0.003, Vector3.FORWARD, 0.32), _m_glow_a, Vector3.ZERO, false)
		_ears.append(ear)
		# bit ring at the corner of the mouth
		var bit := _node(_head, Vector3(s2 * 0.076, -0.095, -0.53), "Bit")
		var br := _torus(bit, 0.018, 0.027, _m_chrome, Vector3.ZERO)
		br.rotation.z = PI * 0.5
		_rein_bits.append(bit)
	# forehead core: a hex gem in a dark bezel
	var core_n := _node(_head, surf(h, 0.3, 0.0, 0.012), "ForeheadCore")
	core_n.rotation.x = -0.12
	_cyl(core_n, 0.03, 0.044, 0.024, _m_glow_a, Vector3(0.0, 0.006, 0.0), 6)
	_torus(core_n, 0.042, 0.06, _m_chassis, Vector3.ZERO)
	_torus(core_n, 0.058, 0.066, _m_chrome, Vector3(0.0, -0.004, 0.0))
	# noseband
	_mi(_head, loft(h, 14, {"u0": 0.7, "u1": 0.735, "grow": 0.011, "rows": 1}), _m_chassis, Vector3.ZERO, false)
	# forelock
	var fl: Array = []
	for m2 in 3:
		var rr := _rand(40.0 + float(m2))
		fl.append([Vector3((rr - 0.5) * 0.06, 0.17, 0.02), Vector3((rr - 0.5) * 0.4, 0.75, 0.6), mane_length * 0.6, 0.065, rr, 0.45, 0.09])
	_mi(_head, _strand_mesh(fl), _m_mane, Vector3.ZERO, false)
	# hinged lower jaw
	_jaw = _node(_head, Vector3(0.0, -0.1, -0.03), "Jaw")
	var jw: Array = [[Vector3(0.0, 0.0, 0.0), 0.085, 0.055], [Vector3(0.0, -0.02, -0.2), 0.07, 0.045], [Vector3(0.0, -0.025, -0.45), 0.05, 0.032], [Vector3(0.0, -0.02, -0.62), 0.045, 0.028], [Vector3(0.0, -0.015, -0.655), 0.02, 0.014]]
	_mi(_jaw, loft(jw, 12, {"cap": true}), _m_chassis)
	_mi(_jaw, loft(jw, 8, {"u0": 0.3, "u1": 0.96, "a0": 2.0, "a1": TAU - 2.0, "grow": 0.008, "lip": 0.008}), _m_armor, Vector3.ZERO, false)

func _build_tail() -> void:
	var dock: Array = [[P(-0.98, 1.4), 0.075, 0.075], [P(-1.1, 1.41), 0.06, 0.06], [P(-1.21, 1.39), 0.045, 0.045], [P(-1.29, 1.35), 0.03, 0.03]]
	_mi(_body, loft(dock, 10, {"cap": true}), _m_armor, Vector3.ZERO, false)
	_mi(_body, loft(dock, 10, {"u0": 0.3, "u1": 0.36, "grow": 0.008, "rows": 1}), _m_glow_b, Vector3.ZERO, false)
	_mi(_body, loft(dock, 10, {"u0": 0.62, "u1": 0.68, "grow": 0.008, "rows": 1}), _m_glow_b, Vector3.ZERO, false)
	_tail = _node(_body, P(-1.26, 1.36), "Tail")
	# a spray of long strands that arc out of the dock and fall away, each with its own length, sag and curl
	var specs: Array = []
	for i in 15:
		var r := _rand(70.0 + float(i) * 1.7)
		var r2 := _rand(90.0 + float(i) * 2.3)
		var r3 := _rand(31.0 + float(i) * 3.1)
		specs.append([Vector3((r - 0.5) * 0.06, (r2 - 0.5) * 0.06, 0.0), Vector3((r - 0.5) * 0.46, (r2 - 0.5) * 0.34 - 0.04, 1.0), tail_length * lerpf(0.6, 1.05, r2), lerpf(0.055, 0.095, r3), r, lerpf(0.26, 0.5, r3), lerpf(0.05, 0.12, r)])
	_mi(_tail, _strand_mesh(specs), _m_mane, Vector3.ZERO, false)

## Energy strands as crossed ribbons. spec = [origin, direction, length, width, phase 0..1, sag, curl] (sag and curl optional).
func _strand_mesh(specs: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 12
	for sp: Array in specs:
		var o: Vector3 = sp[0]
		var d: Vector3 = (sp[1] as Vector3).normalized()
		var ln: float = sp[2]
		var w: float = sp[3]
		var ph: float = sp[4]
		var sag: float = sp[5] if sp.size() > 5 else 0.16
		var curl: float = sp[6] if sp.size() > 6 else 0.0
		var sx: Vector3 = d.cross(Vector3.UP)
		if sx.length() < 0.01:
			sx = d.cross(Vector3.RIGHT)
		sx = sx.normalized()
		var sy: Vector3 = sx.cross(d).normalized()
		# centre line: out along d, sagging away from sy, with a sideways S-curl that grows toward the tip
		var pts := PackedVector3Array()
		for i in n + 1:
			var t := float(i) / float(n)
			pts.append(o + d * (ln * t) - sy * (ln * sag * t * t) + sx * (ln * curl * t * sin(t * 5.2 + ph * TAU)) + sy * (ln * curl * 0.6 * t * sin(t * 4.1 + ph * 9.0)))
		st.set_color(Color(ph, 0.0, 0.0, 1.0))
		for blade in 2:
			var across: Vector3 = sx if blade == 0 else sy
			var perp: Vector3 = sy if blade == 0 else sx
			st.set_normal(perp)
			for i2 in n:
				var t0 := float(i2) / float(n)
				var t1 := float(i2 + 1) / float(n)
				var w0 := w * lerpf(1.0, 0.18, t0) * 0.5
				var w1 := w * lerpf(1.0, 0.18, t1) * 0.5
				var c0 := pts[i2]
				var c1 := pts[i2 + 1]
				for v: Array in [[c0 - across * w0, t0, 0.0], [c1 - across * w1, t1, 0.0], [c0 + across * w0, t0, 1.0], [c0 + across * w0, t0, 1.0], [c1 - across * w1, t1, 0.0], [c1 + across * w1, t1, 1.0]]:
					st.set_uv(Vector2(float(v[1]), float(v[2])))
					st.add_vertex(v[0])
	return st.commit()

static func _rand(x: float) -> float:
	return fposmod(sin(x * 12.9898 + 4.1414) * 43758.5453, 1.0)

# ---- legs ----

func _build_leg(front: bool, side: float) -> Dictionary:
	var x := side * (0.2 if front else 0.21)
	var root := P(0.56, 1.13, x) if front else P(-0.6, 1.25, x)
	var fwd := Vector3.FORWARD
	var d: Dictionary = {"front": front, "side": x, "root": root, "rest_f": 0.58 if front else -0.76}
	var top: Node3D = _node(_body, root, ("Fore" if front else "Hind") + ("L" if side < 0.0 else "R"))
	var upper: Node3D
	# on a tube that hangs down the leg, angle 0 faces forward and +PI/2 the horse's right: this is the outer half
	var o0 := -0.3 if side > 0.0 else -PI - 0.3
	var o1 := PI + 0.3 if side > 0.0 else 0.3
	var out := side * PI * 0.5
	if front:
		upper = top
		# shoulder blade: a broad armor shell over the top of the leg with a glowing pivot, then the forearm
		var sh: Array = [[Vector3(0.0, 0.31, 0.07), 0.06, 0.15], [Vector3(side * 0.03, 0.13, 0.035), 0.122, 0.24], [Vector3(side * 0.032, -0.07, 0.0), 0.118, 0.205], [Vector3(side * 0.015, -0.25, 0.0), 0.086, 0.13]]
		_mi(upper, loft(sh, 14, {"up": fwd, "a0": o0, "a1": o1, "grow": 0.012, "lip": 0.016, "rows": 8}), _m_armor)
		_mi(upper, strip_on(sh, 0.8, out - 1.1, 0.8, out + 1.1, 0.022, 0.0165, fwd), _m_glow_b, Vector3.ZERO, false)
		_mi(upper, strip_on(sh, 0.12, out, 0.55, out + side * 0.9, 0.0, 0.0145, fwd, 0.035), _m_chassis, Vector3.ZERO, false)
		_pivot_disc(upper, Vector3(side * 0.158, 0.07, 0.02), side, 0.072, _m_glow_b)
		_mi(upper, loft([[Vector3(0.0, 0.08, 0.0), 0.09, 0.125], [Vector3(0.0, -0.1, 0.0), 0.098, 0.142], [Vector3(0.0, -0.3, 0.0), 0.078, 0.102], [Vector3(0.0, -0.47, 0.0), 0.058, 0.068], [Vector3(0.0, -FRONT_UPPER, 0.0), 0.054, 0.06]], 12, {"up": fwd}), _m_chassis)
		var fa: Array = [[Vector3(0.0, -0.16, 0.0), 0.094, 0.134], [Vector3(0.0, -0.32, 0.0), 0.076, 0.098], [Vector3(0.0, -0.51, 0.0), 0.057, 0.065]]
		_mi(upper, loft(fa, 10, {"up": fwd, "a0": -1.95, "a1": 1.95, "grow": 0.013, "lip": 0.012, "rows": 6}), _m_armor)
		_mi(upper, strip_on(fa, 0.12, out, 0.92, out, 0.0, 0.0175, fwd, 0.13), _m_glow_a, Vector3.ZERO, false)
		_strut(upper, Vector3(0.0, -0.05, 0.135), Vector3(0.0, -0.52, 0.068), 0.02)
	else:
		d["thigh"] = top
		# haunch: the biggest plate on the horse, with a cyan hip pivot, over a dark thigh
		var hp: Array = [[Vector3(0.0, 0.25, 0.07), 0.07, 0.17], [Vector3(side * 0.035, 0.07, 0.04), 0.148, 0.28], [Vector3(side * 0.038, -0.15, 0.01), 0.134, 0.225], [Vector3(side * 0.018, -0.33, 0.0), 0.092, 0.128], [Vector3(0.0, -0.43, 0.0), 0.076, 0.096]]
		_mi(top, loft(hp, 14, {"up": fwd, "a0": o0, "a1": o1, "grow": 0.012, "lip": 0.016, "rows": 9}), _m_armor)
		_mi(top, strip_on(hp, 0.16, out + side * 1.15, 0.78, out + side * 0.55, 0.0, 0.0165, fwd, 0.035), _m_glow_b, Vector3.ZERO, false)
		_mi(top, strip_on(hp, 0.2, out - side * 0.95, 0.86, out - side * 0.5, 0.0, 0.0145, fwd, 0.03), _m_chassis, Vector3.ZERO, false)
		_pivot_disc(top, Vector3(side * 0.19, 0.06, 0.03), side, 0.088, _m_glow_a)
		_mi(top, loft([[Vector3(0.0, 0.1, 0.0), 0.1, 0.17], [Vector3(0.0, -0.07, 0.0), 0.12, 0.2], [Vector3(0.0, -0.27, 0.0), 0.095, 0.145], [Vector3(0.0, -HIND_THIGH, 0.0), 0.07, 0.086]], 12, {"up": fwd}), _m_chassis)
		upper = _node(top, Vector3(0.0, -HIND_THIGH, 0.0), "Gaskin")
		_hinge(upper, 0.075, 0.17)
		_mi(upper, loft([[Vector3(0.0, 0.04, 0.0), 0.079, 0.102], [Vector3(0.0, -0.13, 0.0), 0.077, 0.11], [Vector3(0.0, -0.37, 0.0), 0.052, 0.067], [Vector3(0.0, -HIND_GASKIN, 0.0), 0.048, 0.058]], 12, {"up": fwd}), _m_chassis)
		var gk: Array = [[Vector3(0.0, -0.03, 0.0), 0.079, 0.108], [Vector3(0.0, -0.22, 0.0), 0.07, 0.096], [Vector3(0.0, -0.46, 0.0), 0.05, 0.06]]
		_mi(upper, loft(gk, 10, {"up": fwd, "a0": -1.8, "a1": 1.8, "grow": 0.013, "lip": 0.012, "rows": 6}), _m_armor)
		_mi(upper, strip_on(gk, 0.12, out, 0.92, out, 0.0, 0.0175, fwd, 0.13), _m_glow_a, Vector3.ZERO, false)
		_strut(upper, Vector3(0.0, -0.02, 0.118), Vector3(0.0, -0.47, 0.07), 0.02)
	d["upper"] = upper
	var l1 := FRONT_UPPER if front else HIND_GASKIN
	var l2 := FRONT_LOWER if front else HIND_CANNON
	var lower := _node(upper, Vector3(0.0, -l1, 0.0), "Cannon")
	d["lower"] = lower
	_hinge(lower, 0.068, 0.15)
	# cannon: dark core, silver shin plate in front, twin tendon rams exposed behind
	_mi(lower, loft([[Vector3(0.0, 0.03, 0.0), 0.056, 0.064], [Vector3(0.0, -0.1, 0.0), 0.048, 0.058], [Vector3(0.0, -l2 + 0.1, 0.0), 0.043, 0.053], [Vector3(0.0, -l2, 0.0), 0.052, 0.062]], 10, {"up": fwd}), _m_chassis)
	var cn: Array = [[Vector3(0.0, -0.06, 0.0), 0.052, 0.062], [Vector3(0.0, -l2 * 0.5, 0.0), 0.046, 0.056], [Vector3(0.0, -l2 + 0.06, 0.0), 0.048, 0.058]]
	_mi(lower, loft(cn, 8, {"up": fwd, "a0": -1.4, "a1": 1.4, "grow": 0.012, "lip": 0.01, "rows": 6}), _m_armor)
	for s: float in [-1.0, 1.0]:
		_strut(lower, Vector3(s * 0.024, -0.05, 0.07), Vector3(s * 0.022, -l2 + 0.04, 0.062), 0.011)
	_mi(lower, strip_on(cn, 0.1, 0.0, 0.9, 0.0, 0.0, 0.0165, fwd, 0.17), _m_glow_a, Vector3.ZERO, false)
	# fetlock, pastern and hoof
	var hoof := _node(lower, Vector3(0.0, -l2, 0.0), "Hoof")
	d["hoof"] = hoof
	_hinge(hoof, 0.056, 0.125)
	_mi(hoof, loft([[Vector3(0.0, 0.0, 0.0), 0.048, 0.053], [Vector3(0.0, -0.06, -0.025), 0.048, 0.054], [Vector3(0.0, -0.105, -0.045), 0.06, 0.067]], 10, {"up": fwd}), _m_chassis, Vector3.ZERO, false)
	var hf: Array = [[Vector3(0.0, -0.098, -0.044), 0.06, 0.067], [Vector3(0.0, -0.145, -0.058), 0.075, 0.09], [Vector3(0.0, -FETLOCK_H, -0.068), 0.088, 0.108]]
	_mi(hoof, loft(hf, 12, {"up": fwd, "cap": true}), _m_chassis)
	_mi(hoof, loft(hf, 12, {"up": fwd, "u0": 0.04, "u1": 0.22, "grow": 0.005, "rows": 1}), _m_glow_b, Vector3.ZERO, false)
	_mi(hoof, loft(hf, 12, {"up": fwd, "u0": 0.88, "u1": 0.99, "grow": 0.004, "rows": 1}), _m_chrome, Vector3.ZERO, false)
	return d

## Round pivot on the outside of a shoulder or hip: armor rim, glowing ring, dark hub, chrome pin.
func _pivot_disc(parent: Node3D, pos: Vector3, side: float, r: float, glow: Material) -> void:
	var n := _node(parent, pos)
	n.rotation.z = -side * PI * 0.5
	_cyl(n, r, r * 1.12, 0.03, _m_armor, Vector3.ZERO, 20, true)
	_cyl(n, r * 0.78, r * 0.78, 0.04, glow, Vector3.ZERO, 20)
	_cyl(n, r * 0.56, r * 0.6, 0.05, _m_chassis, Vector3.ZERO, 16)
	_cyl(n, r * 0.2, r * 0.2, 0.066, _m_chrome, Vector3.ZERO, 8)

# ---- jockey ----

func _limb(parent: Node3D, a: Vector3, b: Vector3, r0: float, r1: float, mat: Material) -> void:
	var up := Vector3.UP if absf((b - a).normalized().y) < 0.9 else Vector3.FORWARD
	_mi(parent, loft([[a, r0 * 0.7, r0 * 0.7], [a.lerp(b, 0.12), r0, r0], [a.lerp(b, 0.55), (r0 + r1) * 0.52, (r0 + r1) * 0.52], [a.lerp(b, 0.92), r1, r1], [b, r1 * 0.75, r1 * 0.75]], 8, {"up": up, "cap": true}), mat, Vector3.ZERO, false)

func _build_jockey() -> void:
	_jockey = _node(_body, Vector3.ZERO, "Jockey")
	var silk := _flat(jockey_primary, 0.42, 0.15, "rider_cloth")
	silk.clearcoat_enabled = true
	silk.clearcoat = 0.3
	var silk2 := _flat(jockey_secondary, 0.42, 0.15, "rider_cloth")
	var white := _flat(Color(0.9, 0.9, 0.93), 0.6, 0.0, "rider_cloth")
	var boot := _flat(Color(0.04, 0.04, 0.05), 0.35, 0.3, "leather_tack")
	var pelvis := P(0.02, 1.86)
	var chest := P(0.4, 2.1)
	# torso crouched low over the withers
	_mi(_jockey, loft([[pelvis + P(-0.06, -0.04), 0.1, 0.08], [pelvis, 0.15, 0.115], [pelvis.lerp(chest, 0.5), 0.15, 0.11], [chest, 0.17, 0.115], [chest + P(0.07, 0.035), 0.1, 0.075]], 12, {"cap": true}), silk)
	_mi(_jockey, loft([[pelvis.lerp(chest, 0.3), 0.153, 0.113], [pelvis.lerp(chest, 0.48), 0.152, 0.112]], 12, {"grow": 0.004, "rows": 1}), silk2, Vector3.ZERO, false)
	# helmet, visor strip and cap peak
	var head_c := P(0.56, 2.26)
	_ball(_jockey, 0.118, silk, head_c, Vector3(1.0, 0.98, 1.1), true)
	_ball(_jockey, 0.11, _flat(Color(0.02, 0.02, 0.03), 0.12, 0.9), head_c + P(0.03, -0.02), Vector3(0.96, 0.62, 1.08))
	_ball(_jockey, 0.1, _m_glow_a, head_c + P(0.052, -0.02), Vector3(0.8, 0.16, 1.0))
	_mi(_jockey, loft([[head_c + P(0.06, 0.045), 0.1, 0.012], [head_c + P(0.15, 0.03), 0.08, 0.008], [head_c + P(0.2, 0.018), 0.03, 0.004]], 8, {"cap": true}), silk2, Vector3.ZERO, false)
	_mi(_jockey, loft([[head_c + P(-0.1, 0.02), 0.02, 0.1], [head_c + P(0.0, 0.085), 0.022, 0.06], [head_c + P(0.09, 0.05), 0.02, 0.07]], 6, {"cap": true}), silk2, Vector3.ZERO, false)
	_limb(_jockey, chest + P(0.05, 0.03), head_c + P(-0.03, -0.07), 0.05, 0.045, boot)
	for s: float in [-1.0, 1.0]:
		var sh := chest + Vector3(s * 0.17, 0.0, 0.0)
		var el := P(0.52, 1.9, s * 0.22)
		var hand := P(0.72, 1.82, s * 0.1)
		_limb(_jockey, sh, el, 0.055, 0.045, silk2)
		_limb(_jockey, el, hand, 0.043, 0.035, silk2)
		_ball(_jockey, 0.042, boot, hand, Vector3(1.0, 0.85, 1.2))
		var hip := pelvis + Vector3(s * 0.11, -0.03, 0.0)
		var knee := P(0.4, 1.72, s * 0.3)
		var ankle := P(0.14, 1.2, s * 0.36)
		_limb(_jockey, hip, knee, 0.085, 0.065, white)
		_limb(_jockey, knee, ankle, 0.06, 0.045, boot)
		_mi(_jockey, loft([[ankle + P(-0.06, -0.01), 0.04, 0.04], [ankle + P(0.04, -0.07), 0.045, 0.04], [ankle + P(0.16, -0.09), 0.04, 0.03], [ankle + P(0.2, -0.09), 0.02, 0.016]], 8, {"cap": true}), boot, Vector3.ZERO, false)
		var hn := _node(_jockey, hand, "ReinHand")
		_rein_hands.append(hn)

# ---- draw-call diet ----

## Folds the static meshes of every moving part into one mesh per material (about 320 pieces become about 100).
func _merge_all() -> void:
	var moving: Array[Node3D] = [_body, _head, _jaw, _tail]
	moving.append_array(_neck)
	moving.append_array(_ears)
	moving.append_array(_rein_nodes)
	if _jockey != null:
		moving.append(_jockey)
	for leg: Dictionary in _legs:
		for key: String in ["thigh", "upper", "lower", "hoof"]:
			if leg.has(key):
				moving.append(leg[key] as Node3D)
	var keep: Array[Node3D] = [_seat]
	keep.append_array(_rein_hands)
	keep.append_array(_rein_bits)
	for root: Node3D in moving:
		_merge_under(root, moving, keep)

func _merge_under(root: Node3D, moving: Array[Node3D], keep: Array[Node3D]) -> void:
	var groups: Dictionary = {}
	var holders: Array[Node] = []
	var stack: Array[Node] = []
	for c in root.get_children():
		stack.append(c)
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if moving.has(n) or not (n is Node3D) or n is Label3D or n is CPUParticles3D:
			continue
		for c2 in n.get_children():
			stack.append(c2)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh == null or mi.material_override == null or mi.material_override == _m_mane:
				continue
			var key := str(mi.material_override.get_instance_id())
			if not groups.has(key):
				groups[key] = []
			(groups[key] as Array).append(mi)
		elif not keep.has(n):
			holders.append(n)
	var inv := root.global_transform.affine_inverse()
	for key2: String in groups.keys():
		var list: Array = groups[key2]
		if list.size() < 2:
			continue
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var uvs := PackedVector2Array()
		var idx := PackedInt32Array()
		var first: MeshInstance3D = list[0]
		var shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for mi2: MeshInstance3D in list:
			if mi2.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			var xf: Transform3D = inv * mi2.global_transform
			var nb: Basis = xf.basis.inverse().transposed()
			for s in mi2.mesh.get_surface_count():
				var arr: Array = mi2.mesh.surface_get_arrays(s)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var nn: Variant = arr[Mesh.ARRAY_NORMAL]
				var uu: Variant = arr[Mesh.ARRAY_TEX_UV]
				var ii: Variant = arr[Mesh.ARRAY_INDEX]
				var base := verts.size()
				for k in v.size():
					verts.append(xf * v[k])
					norms.append((nb * (nn as PackedVector3Array)[k]).normalized() if nn != null else Vector3.UP)
					uvs.append((uu as PackedVector2Array)[k] if uu != null else Vector2.ZERO)
				if ii != null and (ii as PackedInt32Array).size() > 0:
					for k2: int in (ii as PackedInt32Array):
						idx.append(base + k2)
				else:
					for k3 in v.size():
						idx.append(base + k3)
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = idx
		var merged := ArrayMesh.new()
		merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var out := MeshInstance3D.new()
		out.mesh = merged
		out.material_override = first.material_override
		out.cast_shadow = shadow
		root.add_child(out)
		for mi3: MeshInstance3D in list:
			mi3.get_parent().remove_child(mi3)
			mi3.free()
	# drop the helper nodes that are empty now (deepest first)
	holders.reverse()
	for hnode: Node in holders:
		if hnode.get_child_count() == 0:
			hnode.get_parent().remove_child(hnode)
			hnode.free()

# ---- reins ----

func _build_reins() -> void:
	if _rein_hands.is_empty():
		# riderless (the player's horse): the reins run back to where a rider's hands sit
		for s: float in [-1.0, 1.0]:
			_rein_hands.append(_node(_body, P(0.5, 1.84, s * 0.1), "ReinHand"))
	var strap := _flat(Color(0.05, 0.05, 0.06), 0.5, 0.2, "leather_tack")
	for i in 2:
		var r := _node(_rig, Vector3.ZERO, "Rein")
		var c := _cyl(r, 0.008, 0.008, 1.0, strap, Vector3(0.0, 0.0, -0.5), 6)
		c.rotation.x = PI * 0.5
		_rein_nodes.append(r)

func _update_reins() -> void:
	if _rein_nodes.size() < 2 or _rein_bits.size() < 2:
		return
	var inv := _rig.global_transform.affine_inverse()
	for i in 2:
		var a: Vector3 = inv * _rein_hands[i].global_position
		var b: Vector3 = inv * _rein_bits[i].global_position
		var d := b - a
		var ln := d.length()
		if ln < 0.01:
			continue
		var up := Vector3.UP if absf(d.normalized().y) < 0.98 else Vector3.RIGHT
		_rein_nodes[i].transform = Transform3D(Basis.looking_at(d, up).scaled_local(Vector3(1.0, 1.0, ln)), a)

# ---- particles ----

func _build_particles() -> void:
	var spark_mat := StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_mat.vertex_color_use_as_albedo = true
	spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	spark_mat.billboard_keep_scale = true
	spark_mat.albedo_texture = _soft_dot
	spark_mat.albedo_color = Color(2.2, 2.2, 2.2, 1.0)
	var quad := QuadMesh.new()
	quad.size = Vector2(spark_size, spark_size)
	quad.material = spark_mat
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	ramp.add_point(0.25, glow_a.lightened(0.3))
	ramp.add_point(0.7, glow_b)
	ramp.set_color(ramp.get_point_count() - 1, Color(glow_b.r, glow_b.g, glow_b.b, 0.0))
	for i in 4:
		var p := CPUParticles3D.new()
		p.name = "HoofSparks%d" % i
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 0.92
		p.amount = maxi(sparks_per_strike, 1)
		p.lifetime = 0.42
		p.local_coords = false
		p.mesh = quad
		p.direction = Vector3(0.0, 0.7, 1.0)
		p.spread = 40.0
		p.initial_velocity_min = spark_speed * 0.35
		p.initial_velocity_max = spark_speed
		p.gravity = Vector3(0.0, -13.0, 0.0)
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.3
		p.color_ramp = ramp
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rig.add_child(p)
		_sparks.append(p)
	var dust_mat := StandardMaterial3D.new()
	dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_mat.vertex_color_use_as_albedo = true
	# plain billboards that keep the particle scale: the particle-billboard mode normalises the axes of parked
	# (zero-size) particles, which can draw as a dark smear on some renderers
	dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dust_mat.billboard_keep_scale = true
	dust_mat.albedo_texture = _soft_dot
	var dq := QuadMesh.new()
	dq.size = Vector2(0.9, 0.9)
	dq.material = dust_mat
	var dramp := Gradient.new()
	dramp.set_color(0, Color(dust_color.r, dust_color.g, dust_color.b, 0.0))
	dramp.add_point(0.15, dust_color)
	dramp.set_color(dramp.get_point_count() - 1, Color(dust_color.r, dust_color.g, dust_color.b, 0.0))
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.0))
	_dust = CPUParticles3D.new()
	_dust.name = "Dust"
	# always running but hidden until the horse is at speed: switching emission on shows a dark first-frame puff
	_dust.emitting = dust_enabled
	_dust.visible = false
	_dust.amount = 14
	_dust.lifetime = 0.9
	_dust.local_coords = false
	_dust.mesh = dq
	_dust.position = Vector3(0.0, 0.15, 0.9)
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(0.3, 0.05, 0.5)
	_dust.direction = Vector3(0.0, 0.5, 1.0)
	_dust.spread = 30.0
	_dust.initial_velocity_min = 0.8
	_dust.initial_velocity_max = 2.4
	_dust.gravity = Vector3(0.0, 0.5, 0.0)
	_dust.scale_amount_min = 0.7
	_dust.scale_amount_max = 1.6
	_dust.scale_amount_curve = grow
	_dust.color_ramp = dramp
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rig.add_child(_dust)
