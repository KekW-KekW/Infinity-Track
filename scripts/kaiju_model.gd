extends Node3D
## The kaiju of the Kaiju Car (kaiju_car_1): IKAZURON, an original giant dinosaur-like monster, built in code.
## Charcoal armoured hide, three rows of jagged dorsal plates that burn blue, lightning crawling over the back,
## a glowing mouth and gill slits, a long heavy tail.
##
## One skinned body (kaiju_hide.gdshader) and one skinned plate mesh (kaiju_plate.gdshader) on a 39-bone skeleton.
## kaiju_boss.gd drives it every frame: it sets the pose inputs below (hips, spine, head aim, jaw, arms, the two
## ankle targets, the tail command) and calls apply(delta). The model solves the leg IK, swings the tail on
## springs, places the lights and redraws the lightning.
##
## Design units: the model is drawn 10 units tall and scaled to `height` metres. Model space: +Z is forward,
## +X is its left, feet on y = 0.

const Tools := preload("res://scripts/kaiju_mesh_tools.gd")
const HIDE_SHADER := "res://assets/kaiju_car/shaders/kaiju_hide.gdshader"
const PLATE_SHADER := "res://assets/kaiju_car/shaders/kaiju_plate.gdshader"

const TAIL_N := 12
## Joint by joint, in degrees: the pose of the tail lying on the street (tail_drop = 1).
const TAIL_DROP_DEG: Array[float] = [13.7, 4.3, 4.8, -6.9, -12.5, -11.5, 3.6, 7.9, 6.0, 3.0, 0.2, -1.8]
## Degrees the first tail joint turns at tail_swing = 1 (each joint after it turns a little less).
const TAIL_SWING_ROOT_DEG := 24.0
## The underside of the tail is kept this far above the street (metres).
const TAIL_GROUND_CLEARANCE := 0.2
const TAIL_LEN := 11.6
const GLOW := Color(0.08, 0.5, 1.0)
const HOT := Color(0.66, 0.92, 1.0)

# ---------------------------------------------------------------- set before build()
## Metres from the ground to the top of the head.
var height: float = 32.0
var plate_scale: float = 1.0
var hide_scale_size: float = 0.62
var seed_value: int = 7741
## Light thrown by the plates, the mouth and the tail.
var light_energy: float = 1.0
var lights_enabled: bool = true
var arcs_enabled: bool = true

# ---------------------------------------------------------------- pose inputs (model space, metres / radians)
var hips_offset := Vector3.ZERO
var hips_pitch: float = 0.0
var hips_yaw: float = 0.0
var hips_roll: float = 0.0
var spine_pitch: float = 0.0
var spine_yaw: float = 0.0
var spine_roll: float = 0.0
## Where the head looks, relative to the chest: + yaw = to its left, + pitch = up.
var head_yaw: float = 0.0
var head_pitch: float = 0.0
## 0 = shut, 1 = wide open.
var jaw_open: float = 0.12
## Per arm (0 = left, 1 = right): raise (+ forward and up), spread (+ away from the body), elbow bend, claw curl.
var arm_raise := PackedFloat32Array([0.0, 0.0])
var arm_spread := PackedFloat32Array([0.0, 0.0])
var arm_bend := PackedFloat32Array([0.0, 0.0])
var claw_curl := PackedFloat32Array([0.0, 0.0])
## Ankle targets (model space), foot heading (+ = toes to its left), toe-down pitch and toe bend, per foot.
var foot_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var foot_yaw := PackedFloat32Array([0.0, 0.0])
var foot_pitch := PackedFloat32Array([0.0, 0.0])
var toe_bend := PackedFloat32Array([0.0, 0.0])
## Tail command: curl -1 .. 1 (+ = toward its left), drop 0 .. 1 (lowers it to sweep the ground), lift 0 .. 1 (raised
## stiff as a counterweight), stiffness multiplies the springs (a strike is stiff), sway scales the idle wave.
var tail_curl: float = 0.0
## -1..1: the whole tail swung to one side from its root (+ = toward its left), staying long: the sweep.
var tail_swing: float = 0.0
var tail_drop: float = 0.0
var tail_lift: float = 0.0
var tail_stiffness: float = 1.0
var tail_sway: float = 1.0
## Turn rate of the whole body (rad/s, + = to its left): the tail trails behind a turn.
var body_turn_rate: float = 0.0
## 0 = calm, 1 = the whole back crackles.
var arc_intensity: float = 0.15

# ---------------------------------------------------------------- built
var S: float = 3.2
var sk: Skeleton3D
var body_mi: MeshInstance3D
var plates_mi: MeshInstance3D
var hide_mat: ShaderMaterial
var plate_mat: ShaderMaterial
var bone: Dictionary = {}
var rest: Array[Vector3] = []
var par := PackedInt32Array()
var g: Array[Transform3D] = []
## Rest ankle and hip socket positions (model space, metres) and the full reach of a leg.
var ankle_rest: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var hip_rest: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var leg_reach: float = 1.0
var hips_rest_height: float = 1.0
## Height of the ankle joint above the sole.
var ankle_height: float = 1.0
## Collision / hit samples: {bone, off, r, part}. part: "foot", "leg", "body", "arm", "head", "tail".
var samples: Array = []
## Dorsal plate points for the lightning: {bone, off, h, place}.
var plate_tips: Array = []

var _time: float = 0.0
var _tail_rest_dir: Array[Vector3] = []
var _tail_yaw := PackedFloat32Array()
var _tail_yaw_v := PackedFloat32Array()
var _tail_pitch := PackedFloat32Array()
var _tail_pitch_v := PackedFloat32Array()
var _head_yaw_now: float = 0.0
var _head_pitch_now: float = 0.0
var _jaw_now: float = 0.12
var _thigh_len: float = 1.0
var _shin_len: float = 1.0
var _body_rings: Array = []
var _noise: FastNoiseLite
var _rng := RandomNumberGenerator.new()
var _back_light: OmniLight3D
var _tail_light: OmniLight3D
var _mouth_light: OmniLight3D
var _arc_mi: MeshInstance3D
var _arc_mesh: ImmediateMesh
var _arc_t: float = 0.0
var _arcs: Array = []
var _glow_level: float = 0.55
var _charge: float = 0.0
var _mouth_glow: float = 0.45
var _flash: float = 0.0

# ---------------------------------------------------------------- build

func build() -> void:
	S = height / 10.0
	_rng.seed = seed_value
	_noise = FastNoiseLite.new()
	_noise.seed = seed_value
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0
	_build_skeleton()
	_build_meshes()
	_build_samples()
	_build_lights()
	_build_arcs()
	for i in 2:
		foot_pos[i] = ankle_rest[i]
	_tail_yaw.resize(TAIL_N)
	_tail_yaw_v.resize(TAIL_N)
	_tail_pitch.resize(TAIL_N)
	_tail_pitch_v.resize(TAIL_N)
	apply(0.0)

func _u(x: float, y: float, z: float) -> Vector3:
	return Vector3(x, y, z) * S

func _add_bone(nm: String, parent_name: String, pos_units: Vector3) -> int:
	var i := sk.get_bone_count()
	sk.add_bone(nm)
	var p := -1
	if parent_name != "":
		p = int(bone[parent_name])
		sk.set_bone_parent(i, p)
	bone[nm] = i
	rest.append(pos_units * S)
	par.append(p)
	g.append(Transform3D(Basis.IDENTITY, pos_units * S))
	var local := rest[i] - (rest[p] if p >= 0 else Vector3.ZERO)
	sk.set_bone_rest(i, Transform3D(Basis.IDENTITY, local))
	sk.set_bone_pose_position(i, local)
	return i

func _tail_joints() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	var p := Vector3(0.0, 4.2, -1.45)
	pts.append(p)
	var seg := TAIL_LEN / float(TAIL_N)
	for i in TAIL_N:
		var s := (float(i) + 0.5) / float(TAIL_N)
		var pitch := deg_to_rad(40.0 - 66.0 * pow(s, 1.15))
		p += Vector3(0.0, -sin(pitch), -cos(pitch)) * seg
		pts.append(p)
	return pts

func _build_skeleton() -> void:
	sk = Skeleton3D.new()
	sk.name = "Skeleton"
	add_child(sk)
	_add_bone("hips", "", Vector3(0.0, 4.5, -0.5))
	_add_bone("spine1", "hips", Vector3(0.0, 5.55, 0.12))
	_add_bone("spine2", "spine1", Vector3(0.0, 6.75, 0.68))
	_add_bone("neck1", "spine2", Vector3(0.0, 8.0, 1.28))
	_add_bone("neck2", "neck1", Vector3(0.0, 8.65, 1.7))
	_add_bone("head", "neck2", Vector3(0.0, 9.22, 2.2))
	_add_bone("jaw", "head", _hp(Vector3(0.0, 8.98, 2.5)))
	var tj := _tail_joints()
	for i in TAIL_N:
		_add_bone("tail%d" % (i + 1), "hips" if i == 0 else "tail%d" % i, tj[i])
		_tail_rest_dir.append((tj[i + 1] - tj[i]).normalized())
	for side in 2:
		var sx := 1.0 if side == 0 else -1.0
		var tag := "_l" if side == 0 else "_r"
		_add_bone("thigh" + tag, "hips", Vector3(1.3 * sx, 4.45, -0.35))
		_add_bone("shin" + tag, "thigh" + tag, Vector3(1.75 * sx, 2.55, 0.8))
		_add_bone("foot" + tag, "shin" + tag, Vector3(1.75 * sx, 0.95, -0.25))
		_add_bone("toe" + tag, "foot" + tag, Vector3(1.78 * sx, 0.36, 1.0))
		hip_rest[side] = rest[int(bone["thigh" + tag])]
		ankle_rest[side] = rest[int(bone["foot" + tag])]
	for side in 2:
		var sx := 1.0 if side == 0 else -1.0
		var tag := "_l" if side == 0 else "_r"
		_add_bone("uarm" + tag, "spine2", Vector3(1.42 * sx, 7.3, 0.92))
		_add_bone("farm" + tag, "uarm" + tag, Vector3(1.96 * sx, 6.15, 1.42))
		_add_bone("hand" + tag, "farm" + tag, Vector3(1.75 * sx, 5.72, 2.4))
	_thigh_len = rest[int(bone["shin_l"])].distance_to(rest[int(bone["thigh_l"])])
	_shin_len = rest[int(bone["foot_l"])].distance_to(rest[int(bone["shin_l"])])
	leg_reach = _thigh_len + _shin_len
	hips_rest_height = rest[int(bone["hips"])].y
	ankle_height = ankle_rest[0].y

func _b(nm: String) -> int:
	return int(bone[nm])

# ---------------------------------------------------------------- meshes

func _bump(x: float, c: float, w: float) -> float:
	var d := (x - c) / w
	return exp(-d * d)

func _ad(theta: float, c: float) -> float:
	return absf(wrapf(theta - c, -PI, PI))

func _key(p: Vector3, rx: float, rd: float, rv: float, b: int, ex: float = 2.0, up: Variant = null) -> Dictionary:
	var k := {"p": p * S, "rx": rx * S, "rd": rd * S, "rv": rv * S, "bone": b, "ex": ex}
	if up != null:
		k["up"] = up
	return k

func _n3(p: Vector3, freq: float) -> float:
	return _noise.get_noise_3dv(p * (freq / S))

func _build_meshes() -> void:
	var buf := Tools.SkinBuf.new()
	var plates := Tools.SkinBuf.new()
	_build_body(buf)
	for side in 2:
		_build_leg(buf, side)
		_build_arm(buf, side)
	_build_head(buf)
	_build_plates(plates)
	hide_mat = ShaderMaterial.new()
	hide_mat.shader = load(HIDE_SHADER)
	hide_mat.set_shader_parameter("scale_size", hide_scale_size * S / 3.2)
	hide_mat.set_shader_parameter("bump_height", 0.17 * S / 3.2)
	plate_mat = ShaderMaterial.new()
	plate_mat.shader = load(PLATE_SHADER)
	body_mi = MeshInstance3D.new()
	body_mi.name = "Body"
	body_mi.mesh = buf.mesh()
	body_mi.material_override = hide_mat
	body_mi.extra_cull_margin = height * 2.0
	sk.add_child(body_mi)
	body_mi.skeleton = NodePath("..")
	plates_mi = MeshInstance3D.new()
	plates_mi.name = "DorsalPlates"
	plates_mi.mesh = plates.mesh()
	plates_mi.material_override = plate_mat
	plates_mi.extra_cull_margin = height * 2.0
	sk.add_child(plates_mi)
	plates_mi.skeleton = NodePath("..")

## Tail tip -> pelvis -> chest -> neck: one tube.
func _build_body(buf: Tools.SkinBuf) -> void:
	var keys: Array = []
	var tj := _tail_joints()
	var tip := tj[TAIL_N]
	keys.append(_key(tip, 0.085, 0.09, 0.08, _b("tail%d" % TAIL_N)))
	for i in range(TAIL_N, 0, -1):
		var mid := (tj[i - 1] + tj[i]) * 0.5
		var s := (float(i) - 0.5) / float(TAIL_N)
		var r := lerpf(1.2, 0.11, pow(s, 0.85))
		keys.append(_key(mid, r, r * 1.06, r * 0.94, _b("tail%d" % i), 2.2))
	keys.append(_key(Vector3(0.0, 4.34, -1.15), 1.4, 1.3, 1.32, _b("hips"), 2.25))
	keys.append(_key(Vector3(0.0, 4.62, -0.42), 1.62, 1.3, 1.42, _b("hips"), 2.3))
	keys.append(_key(Vector3(0.0, 5.6, 0.18), 1.6, 1.32, 1.4, _b("spine1"), 2.3))
	keys.append(_key(Vector3(0.0, 6.9, 0.76), 1.82, 1.58, 1.5, _b("spine2"), 2.35))
	keys.append(_key(Vector3(0.0, 7.72, 1.08), 1.62, 1.5, 1.3, _b("spine2"), 2.3))
	keys.append(_key(Vector3(0.0, 8.36, 1.46), 1.24, 1.14, 1.06, _b("neck1"), 2.2))
	keys.append(_key(Vector3(0.0, 8.92, 1.88), 1.04, 0.92, 0.92, _b("neck2"), 2.2))
	keys.append(_key(Vector3(0.0, 9.3, 2.3), 0.9, 0.76, 0.8, _b("head"), 2.2))
	_body_rings = Tools.rings_from_keys(keys, 7, Vector3.UP, 0.12 * S, 0.3 * S, 4)
	var tail_share := 0.0
	for r: Tools.Ring in _body_rings:
		if r.c.z < -1.15 * S and r.cap == 0.0:
			tail_share = maxf(tail_share, r.f)
	var shape := func(r: Tools.Ring, th: float, p: Vector3) -> float:
		var y := r.c.y / S
		var z := r.c.z / S
		var body_w := smoothstep(-1.6, -0.6, z) # 0 on the tail, 1 on the trunk
		var d := _n3(p, 0.55) * 0.085 + _n3(p + Vector3(31.0, 0.0, 0.0), 1.5) * 0.05 + (0.5 - absf(_n3(p + Vector3(0.0, 13.0, 5.0), 1.1))) * 0.05
		d *= lerpf(0.35 + 0.65 * (r.rx / (1.2 * S)), 1.0, body_w)
		# keel of the back under the plates
		d += 0.1 * _bump(_ad(th, 0.0), 0.0, 0.3) * lerpf(0.5, 1.0, body_w) * (r.rx / (1.2 * S))
		# hips swell out to meet the thighs, shoulders to meet the arms
		d += 0.2 * _bump(y, 4.55, 0.6) * (_bump(_ad(th, 1.75), 0.0, 0.55) + _bump(_ad(th, -1.75), 0.0, 0.55)) * body_w
		d += 0.3 * _bump(y, 7.35, 0.55) * (_bump(_ad(th, 1.5), 0.0, 0.5) + _bump(_ad(th, -1.5), 0.0, 0.5))
		# chest: two heavy slabs with a groove down the middle
		d += 0.14 * _bump(y, 6.95, 0.7) * (_bump(_ad(th, PI - 0.42), 0.0, 0.33) + _bump(_ad(th, PI + 0.42), 0.0, 0.33))
		d -= 0.06 * _bump(y, 6.9, 0.8) * _bump(_ad(th, PI), 0.0, 0.1)
		# paunch
		d += 0.03 * _bump(y, 5.55, 0.6) * _bump(_ad(th, PI), 0.0, 0.7)
		# ribs showing through the flanks
		d += 0.035 * _bump(y, 6.2, 0.9) * sin(y * 7.5) * (_bump(_ad(th, 2.2), 0.0, 0.4) + _bump(_ad(th, -2.2), 0.0, 0.4))
		# throat sinews
		d += 0.04 * smoothstep(7.9, 8.4, y) * (0.5 + 0.5 * cos(th * 9.0)) * _bump(_ad(th, PI), 0.0, 1.1)
		return d * S * (1.0 - r.cap)
	var paint := func(r: Tools.Ring, th: float) -> Array:
		var y := r.c.y / S
		var z := r.c.z / S
		var body_w := smoothstep(-1.6, -0.6, z)
		var under := smoothstep(lerpf(0.72, 0.52, body_w), 0.93, -cos(th))
		var kind := 0.5 * under * lerpf(0.75, 1.0, body_w) * smoothstep(0.02, 0.1, r.f)
		var spine := pow(maxf(cos(th), 0.0), 1.4)
		var gill := smoothstep(8.1, 8.32, y) * smoothstep(9.02, 8.8, y) * (_bump(_ad(th, 1.78), 0.0, 0.42) + _bump(_ad(th, -1.78), 0.0, 0.42))
		return [Color(0.0, kind, spine, r.f * 0.93), Vector2(0.0, clampf(gill, 0.0, 1.0))]
	Tools.loft(buf, _body_rings, 76, shape, paint)
	_body_scutes(buf)

func _build_leg(buf: Tools.SkinBuf, side: int) -> void:
	var sx := 1.0 if side == 0 else -1.0
	var tag := "_l" if side == 0 else "_r"
	var thigh := _b("thigh" + tag)
	var shin := _b("shin" + tag)
	var foot := _b("foot" + tag)
	var toe := _b("toe" + tag)
	var fwd := Vector3(0, 0, 1)
	var keys: Array = [
		_key(Vector3(1.0 * sx, 4.85, -0.38), 0.98, 1.2, 1.12, thigh, 2.2, fwd),
		_key(Vector3(1.36 * sx, 4.05, -0.12), 1.04, 1.3, 1.12, thigh, 2.2, fwd),
		_key(Vector3(1.6 * sx, 3.3, 0.32), 0.94, 1.08, 0.96, thigh, 2.2, fwd),
		_key(Vector3(1.72 * sx, 2.82, 0.66), 0.78, 0.84, 0.78, thigh, 2.2, fwd),
		_key(Vector3(1.77 * sx, 2.3, 0.7), 0.72, 0.7, 0.8, shin, 2.2, fwd),
		_key(Vector3(1.77 * sx, 1.78, 0.3), 0.68, 0.6, 0.86, shin, 2.2, fwd),
		_key(Vector3(1.76 * sx, 1.2, -0.08), 0.56, 0.55, 0.62, shin, 2.2, fwd),
		_key(Vector3(1.75 * sx, 0.8, -0.24), 0.6, 0.62, 0.64, foot, 2.2, fwd),
	]
	var rings := Tools.rings_from_keys(keys, 5, fwd, 0.5 * S, 0.45 * S, 4)
	var shape := func(r: Tools.Ring, th: float, p: Vector3) -> float:
		var y := r.c.y / S
		var d := _n3(p, 0.7) * 0.07 + _n3(p + Vector3(17.0, 5.0, 0.0), 1.8) * 0.025
		# thigh muscle on the outside, kneecap in front
		d += 0.12 * _bump(y, 3.8, 0.7) * _bump(_ad(th, sx * 1.35), 0.0, 0.7)
		d += 0.12 * _bump(y, 2.6, 0.26) * _bump(_ad(th, 0.0), 0.0, 0.55)
		# ankle bones
		d += 0.06 * _bump(y, 0.98, 0.16) * (_bump(_ad(th, 1.57), 0.0, 0.4) + _bump(_ad(th, -1.57), 0.0, 0.4))
		return d * S * (1.0 - r.cap)
	var paint := func(_r: Tools.Ring, _th: float) -> Array:
		return [Color(0.0, 0.0, 0.0, 0.62), Vector2.ZERO]
	Tools.loft(buf, rings, 36, shape, paint)
	_ring_scutes(buf, rings, [sx * 0.9, sx * 1.5, sx * 2.1, -sx * 0.2, sx * 0.35], 3, 0.24, 0.62)
	# the foot: heel to the ball
	var up := Vector3.UP
	var fkeys: Array = [
		_key(Vector3(1.75 * sx, 0.5, -0.98), 0.5, 0.45, 0.45, foot, 2.5, up),
		_key(Vector3(1.75 * sx, 0.6, -0.38), 0.7, 0.78, 0.57, foot, 2.5, up),
		_key(Vector3(1.78 * sx, 0.5, 0.38), 0.88, 0.56, 0.48, foot, 2.6, up),
		_key(Vector3(1.8 * sx, 0.4, 0.98), 1.0, 0.42, 0.38, toe, 2.7, up),
		_key(Vector3(1.8 * sx, 0.34, 1.34), 0.96, 0.32, 0.31, toe, 2.7, up),
	]
	var frings := Tools.rings_from_keys(fkeys, 4, up, 0.3 * S, 0.22 * S, 4)
	var fshape := func(r: Tools.Ring, _th: float, p: Vector3) -> float:
		return (_n3(p, 1.1) * 0.045) * S * (1.0 - r.cap)
	Tools.loft(buf, frings, 26, fshape, paint)
	# three heavy toes and an inner spur, each ending in a claw
	var toes := [[-0.62, -0.3, 0.74, 0.27], [0.0, 0.0, 0.86, 0.3], [0.62, 0.3, 0.74, 0.27], [-0.95, -0.85, 0.46, 0.2]]
	for tdef: Array in toes:
		var off: float = float(tdef[0]) * sx
		var ang: float = float(tdef[1]) * sx
		var ln: float = tdef[2]
		var rad: float = tdef[3]
		var spur := absf(float(tdef[1])) > 0.6
		var base := Vector3(1.8 * sx + off, 0.3, 0.72 if spur else 1.3)
		var dir := Vector3(sin(ang), -0.05, cos(ang)).normalized()
		var tk: Array = [
			_key(base - dir * 0.2, rad * 1.05, rad * 1.02, rad * 0.9, toe, 2.4, up),
			_key(base + dir * ln * 0.5, rad * 1.08, rad * 1.1, rad * 0.9, toe, 2.4, up),
			_key(base + dir * ln, rad * 0.86, rad * 0.86, rad * 0.78, toe, 2.4, up),
		]
		var tr := Tools.rings_from_keys(tk, 3, up, 0.1 * S, rad * 0.6 * S, 3)
		Tools.loft(buf, tr, 12, Callable(), paint)
		var claw_base := (base + dir * (ln + rad * 0.15) + Vector3(0, 0.03, 0)) * S
		Tools.spike(buf, claw_base, Vector3(dir.x, -0.16, dir.z), (0.56 if not spur else 0.36) * S, rad * 0.92 * S, toe,
			Color(0.0, 1.0, 0.0, 0.62), Vector2(0.0, 0.0), 8, Vector3(0, -1, 0), 0.2, 0.82)

func _build_arm(buf: Tools.SkinBuf, side: int) -> void:
	var sx := 1.0 if side == 0 else -1.0
	var tag := "_l" if side == 0 else "_r"
	var uarm := _b("uarm" + tag)
	var farm := _b("farm" + tag)
	var hand := _b("hand" + tag)
	var fwd := Vector3(0, 0, 1)
	var up := Vector3.UP
	var keys: Array = [
		_key(Vector3(1.2 * sx, 7.45, 0.82), 0.750, 0.831, 0.750, uarm, 2.1, fwd),
		_key(Vector3(1.6 * sx, 7.02, 0.98), 0.777, 0.844, 0.764, uarm, 2.1, fwd),
		_key(Vector3(1.86 * sx, 6.52, 1.2), 0.643, 0.697, 0.670, uarm, 2.1, fwd),
		_key(Vector3(1.97 * sx, 6.24, 1.36), 0.576, 0.603, 0.603, uarm, 2.1, fwd),
		_key(Vector3(1.95 * sx, 6.05, 1.62), 0.563, 0.563, 0.603, farm, 2.1, up),
		_key(Vector3(1.88 * sx, 5.9, 2.0), 0.536, 0.563, 0.590, farm, 2.1, up),
		_key(Vector3(1.76 * sx, 5.73, 2.38), 0.402, 0.402, 0.402, farm, 2.1, up),
		_key(Vector3(1.73 * sx, 5.64, 2.7), 0.549, 0.335, 0.335, hand, 2.4, up),
		_key(Vector3(1.71 * sx, 5.55, 2.94), 0.536, 0.268, 0.268, hand, 2.4, up),
	]
	var rings := Tools.rings_from_keys(keys, 4, fwd, 0.4 * S, 0.12 * S, 4)
	var shape := func(r: Tools.Ring, th: float, p: Vector3) -> float:
		var d := _n3(p, 1.0) * 0.05 + _n3(p + Vector3(9.0, 0.0, 3.0), 2.4) * 0.018
		d += 0.05 * _bump(r.c.y / S, 6.0, 0.2) * _bump(_ad(th, PI), 0.0, 0.7) # elbow
		return d * S * (1.0 - r.cap)
	var paint := func(_r: Tools.Ring, _th: float) -> Array:
		return [Color(0.0, 0.0, 0.0, 0.86), Vector2.ZERO]
	Tools.loft(buf, rings, 26, shape, paint)
	_ring_scutes(buf, rings, [sx * 1.2, sx * 1.9, sx * 0.5], 3, 0.3, 0.86)
	# four clawed fingers: three ahead, a thumb inside
	var fingers := [[-0.36, -0.34, 0.5], [-0.04, -0.06, 0.56], [0.3, 0.24, 0.52], [-0.5, -1.05, 0.4]]
	for fd: Array in fingers:
		var off: float = float(fd[0]) * sx
		var ang: float = float(fd[1]) * sx
		var ln: float = fd[2]
		var thumb := absf(float(fd[1])) > 0.8
		var base := Vector3(1.71 * sx + off, 5.56, 2.62 if thumb else 2.98)
		var dir := Vector3(sin(ang), -0.42, cos(ang)).normalized()
		var fk: Array = [
			_key(base - dir * 0.12, 0.17, 0.17, 0.155, hand, 2.2, up),
			_key(base + dir * ln * 0.5, 0.165, 0.175, 0.15, hand, 2.2, up),
			_key(base + dir * ln, 0.13, 0.13, 0.12, hand, 2.2, up),
		]
		var fr := Tools.rings_from_keys(fk, 3, up, 0.06 * S, 0.06 * S, 3)
		Tools.loft(buf, fr, 10, Callable(), paint)
		Tools.spike(buf, (base + dir * (ln + 0.03)) * S, Vector3(dir.x, dir.y - 0.25, dir.z), 0.46 * S, 0.135 * S, hand,
			Color(0.0, 1.0, 0.0, 0.86), Vector2(0.0, 0.0), 7, Vector3(0, -1, 0), 0.32, 0.8)

const HEAD_SCALE := 1.32
const HEAD_PIVOT := Vector3(0.0, 9.2, 2.0)

## The head is drawn in its own design units and enlarged about the back of the skull.
func _hp(p: Vector3) -> Vector3:
	return HEAD_PIVOT + (p - HEAD_PIVOT) * HEAD_SCALE

func _hkey(p: Vector3, rx: float, rd: float, rv: float, b: int, ex: float, up: Vector3) -> Dictionary:
	return _key(_hp(p), rx * HEAD_SCALE, rd * HEAD_SCALE, rv * HEAD_SCALE, b, ex, up)

func _hz(r: Tools.Ring) -> float:
	return (r.c.z / S - HEAD_PIVOT.z) / HEAD_SCALE + HEAD_PIVOT.z

## A keeled armour scute half sunk into the skin.
func _scute(buf: Tools.SkinBuf, at: Vector3, out: Vector3, along: Vector3, size: float, b: int, place: float, spine: float = 0.0) -> void:
	var y := out.normalized()
	var z := (along - y * along.dot(y)).normalized()
	var x := y.cross(z).normalized()
	var k := 0.8 + 0.5 * _rng.randf()
	Tools.blob(buf, at - y * size * 0.18, Vector3(size * 0.62, size * 0.5 * k, size * (0.95 + 0.3 * _rng.randf())), Basis(x, y, z), b,
		Color(0.0, 0.0, spine, place), Vector2.ZERO, 8, 5)

## Rows of scutes along a lofted limb.
func _ring_scutes(buf: Tools.SkinBuf, rings: Array, thetas: Array, every: int, size_k: float, place: float) -> void:
	var row := 0
	for th_v: Variant in thetas:
		var th: float = th_v
		var i := 1 + (row % every)
		while i < rings.size() - 1:
			var r: Tools.Ring = rings[i]
			if r.cap == 0.0:
				var off := Tools.section(r, th + _rng.randf_range(-0.08, 0.08))
				var b := r.bone_a if r.wb < 0.5 else r.bone_b
				_scute(buf, r.c + off, off, r.t, r.rx * size_k * (0.8 + 0.4 * _rng.randf()), b, place)
			i += every
		row += 1

## Armour down the back, the flanks and the tail.
func _body_scutes(buf: Tools.SkinBuf) -> void:
	var rows := [[0.82, 0.2, 3], [-0.82, 0.2, 3], [1.18, 0.17, 3], [-1.18, 0.17, 3], [1.55, 0.14, 4], [-1.55, 0.14, 4]]
	var k := 0
	for rd: Array in rows:
		var th: float = rd[0]
		var every: int = rd[2]
		var i := 3 + (k % every)
		while i < _body_rings.size() - 2:
			var r: Tools.Ring = _body_rings[i]
			if r.cap == 0.0 and r.rx > 0.2 * S:
				var off := Tools.section(r, th + _rng.randf_range(-0.05, 0.05))
				var b := r.bone_a if r.wb < 0.5 else r.bone_b
				var sz := minf(r.rx * float(rd[1]), 0.3 * S) * (0.8 + 0.4 * _rng.randf())
				_scute(buf, r.c + off * 1.03, off, r.t, sz, b, r.f * 0.93, pow(maxf(cos(th), 0.0), 1.4))
			i += every
		k += 1

func _build_head(buf: Tools.SkinBuf) -> void:
	var head := _b("head")
	var jaw := _b("jaw")
	var up := Vector3.UP
	var hs := HEAD_SCALE
	var keys: Array = [
		_hkey(Vector3(0.0, 9.3, 2.02), 0.64, 0.56, 0.52, head, 2.3, up),
		_hkey(Vector3(0.0, 9.4, 2.45), 0.8, 0.63, 0.54, head, 2.5, up),
		_hkey(Vector3(0.0, 9.44, 2.95), 0.82, 0.63, 0.42, head, 2.7, up),
		_hkey(Vector3(0.0, 9.41, 3.4), 0.72, 0.54, 0.34, head, 2.8, up),
		_hkey(Vector3(0.0, 9.36, 3.8), 0.62, 0.47, 0.3, head, 2.9, up),
		_hkey(Vector3(0.0, 9.3, 4.08), 0.52, 0.4, 0.26, head, 2.9, up),
	]
	var rings := Tools.rings_from_keys(keys, 7, up, 0.3 * S, 0.16 * S * hs, 5)
	var shape := func(r: Tools.Ring, th: float, p: Vector3) -> float:
		var z := _hz(r)
		var d := _n3(p, 1.4) * 0.04 + _n3(p + Vector3(3.0, 7.0, 0.0), 3.2) * 0.018
		# heavy brows with the eye sockets cut under them
		d += 0.2 * _bump(z, 3.02, 0.3) * (_bump(_ad(th, 0.72), 0.0, 0.3) + _bump(_ad(th, -0.72), 0.0, 0.3))
		d -= 0.08 * _bump(z, 3.26, 0.18) * (_bump(_ad(th, 1.24), 0.0, 0.24) + _bump(_ad(th, -1.24), 0.0, 0.24))
		# ridge down the snout, a step at the bridge of the nose, nostril mounds, jaw muscle
		d += 0.05 * smoothstep(3.15, 3.5, z) * _bump(_ad(th, 0.0), 0.0, 0.3)
		d -= 0.04 * _bump(z, 3.3, 0.14) * _bump(_ad(th, 0.0), 0.0, 0.5)
		d += 0.07 * _bump(z, 3.92, 0.14) * (_bump(_ad(th, 0.6), 0.0, 0.3) + _bump(_ad(th, -0.6), 0.0, 0.3))
		d += 0.14 * _bump(z, 2.55, 0.36) * (_bump(_ad(th, 1.7), 0.0, 0.5) + _bump(_ad(th, -1.7), 0.0, 0.5))
		# cheek ridge running back from under the eye
		d += 0.05 * smoothstep(3.3, 2.9, z) * (_bump(_ad(th, 1.45), 0.0, 0.16) + _bump(_ad(th, -1.45), 0.0, 0.16))
		# lip line: the upper jaw overhangs a little
		d += 0.04 * smoothstep(2.9, 3.2, z) * (_bump(_ad(th, 2.02), 0.0, 0.2) + _bump(_ad(th, -2.02), 0.0, 0.2))
		return d * S * hs * (1.0 - r.cap * 0.7)
	var paint := func(r: Tools.Ring, th: float) -> Array:
		var z := _hz(r)
		var mouth := smoothstep(0.52, 0.86, -cos(th)) * smoothstep(2.62, 2.85, z) * lerpf(1.0, 0.3, smoothstep(2.8, 3.9, z)) * smoothstep(4.0, 3.72, z)
		return [Color(mouth, 0.0, 0.3 * maxf(cos(th), 0.0), 0.97), Vector2.ZERO]
	Tools.loft(buf, rings, 40, shape, paint)
	# lower jaw
	var jkeys: Array = [
		_hkey(Vector3(0.0, 8.94, 2.42), 0.62, 0.15, 0.4, jaw, 2.5, up),
		_hkey(Vector3(0.0, 8.9, 3.0), 0.68, 0.1, 0.44, jaw, 2.6, up),
		_hkey(Vector3(0.0, 8.89, 3.5), 0.58, 0.085, 0.38, jaw, 2.7, up),
		_hkey(Vector3(0.0, 8.93, 3.93), 0.44, 0.075, 0.28, jaw, 2.7, up),
	]
	var jrings := Tools.rings_from_keys(jkeys, 7, up, 0.25 * S, 0.14 * S * hs, 4)
	var jshape := func(r: Tools.Ring, th: float, p: Vector3) -> float:
		var d := _n3(p, 1.4) * 0.035
		d += 0.06 * _bump(_hz(r), 2.75, 0.3) * (_bump(_ad(th, 1.9), 0.0, 0.45) + _bump(_ad(th, -1.9), 0.0, 0.45))
		return d * S * hs * (1.0 - r.cap * 0.7)
	var jpaint := func(r: Tools.Ring, th: float) -> Array:
		var z := _hz(r)
		var mouth := smoothstep(0.45, 0.8, cos(th)) * smoothstep(2.5, 2.75, z) * lerpf(1.0, 0.3, smoothstep(2.8, 3.8, z)) * smoothstep(3.86, 3.6, z)
		var under := smoothstep(0.6, 0.92, -cos(th)) * 0.5
		return [Color(mouth, under * (0.0 if mouth > 0.01 else 1.0), 0.0, 0.97), Vector2.ZERO]
	Tools.loft(buf, jrings, 30, jshape, jpaint)
	# tongue
	var tkeys: Array = [
		_hkey(Vector3(0.0, 8.98, 2.6), 0.36, 0.1, 0.08, jaw, 2.0, up),
		_hkey(Vector3(0.0, 9.0, 3.1), 0.34, 0.11, 0.08, jaw, 2.0, up),
		_hkey(Vector3(0.0, 8.98, 3.6), 0.22, 0.07, 0.06, jaw, 2.0, up),
	]
	var trings := Tools.rings_from_keys(tkeys, 4, up, 0.1 * S, 0.12 * S, 3)
	var tpaint := func(r: Tools.Ring, _th: float) -> Array:
		return [Color(lerpf(0.8, 0.28, smoothstep(2.7, 3.6, _hz(r))), 0.0, 0.0, 0.97), Vector2.ZERO]
	Tools.loft(buf, trings, 12, Callable(), tpaint)
	# teeth: an uneven row each side of both jaws, larger toward the front
	var horn := Color(0.0, 1.0, 0.0, 0.97)
	var n_r := 0
	for r: Tools.Ring in rings:
		n_r += 1
		if r.cap > 0.0 or _hz(r) < 2.98:
			continue
		for sgn: float in [-1.0, 1.0]:
			var th: float = PI + sgn * 0.95
			var base: Vector3 = r.c + Tools.section(r, th) + r.up * 0.03 * S
			var front := smoothstep(2.9, 4.0, _hz(r))
			var ln := lerpf(0.075, 0.13, front) * (0.6 + 0.7 * _rng.randf()) * hs
			Tools.spike(buf, base, Vector3(sgn * 0.1, -1.0, 0.06 + _rng.randf_range(-0.12, 0.12)), ln * S, 0.04 * hs * S, head, horn, Vector2(1.0, 0.0), 6)
	n_r = 0
	for r: Tools.Ring in jrings:
		n_r += 1
		if r.cap > 0.0 or _hz(r) < 2.95:
			continue
		for sgn: float in [-1.0, 1.0]:
			var th: float = sgn * 1.06
			var base: Vector3 = r.c + Tools.section(r, th) - r.up * 0.03 * S
			var front := smoothstep(2.9, 3.9, _hz(r))
			var ln := lerpf(0.07, 0.115, front) * (0.6 + 0.7 * _rng.randf()) * hs
			Tools.spike(buf, base, Vector3(sgn * 0.08, 1.0, 0.05 + _rng.randf_range(-0.12, 0.12)), ln * S, 0.038 * hs * S, jaw, horn, Vector2(1.0, 0.0), 6)
	# front fangs
	for i in 5:
		var a := (float(i) - 2.0) * 0.36
		var e: Tools.Ring = rings[rings.size() - 6]
		Tools.spike(buf, e.c + Tools.section(e, PI + a * 1.6) + e.t * (0.14 * S * hs * cos(a)), Vector3(0, -1, 0.12), 0.13 * S * hs, 0.045 * S * hs, head, horn, Vector2(1.0, 0.0), 6)
		var je: Tools.Ring = jrings[jrings.size() - 5]
		Tools.spike(buf, je.c + Tools.section(je, a * 1.5) + je.t * (0.09 * S * hs * cos(a)), Vector3(0, 1, 0.1), 0.11 * S * hs, 0.04 * S * hs, jaw, horn, Vector2(1.0, 0.0), 6)
	# eyes, deep under the brows
	for sgn: float in [-1.0, 1.0]:
		var eye := _hp(Vector3(0.67 * sgn, 9.5, 3.27)) * S
		var bas := Basis(Vector3.UP, sgn * 0.5)
		Tools.blob(buf, eye, Vector3(0.05, 0.045, 0.085) * S * hs, bas, head, Color(0.0, 1.0, 0.0, 0.97), Vector2(1.0, 1.0), 10, 6, 1.0)
	# armour over the skull: rows of keeled scutes from the brows back to the nape
	for i in 7:
		var z := 2.1 + float(i) * 0.22
		for row in 3:
			for sgn: float in [-1.0, 1.0]:
				if row == 0 and sgn < 0.0:
					continue
				var xx := sgn * float(row) * 0.27
				var at := _hp(Vector3(xx, 9.99 - 0.05 * float(row * row) - 0.012 * float(i), z + 0.1 * float(row % 2))) * S
				_scute(buf, at, Vector3(xx * 0.9, 1.0, -0.15), Vector3(0, 0, 1), (0.2 - 0.012 * float(i)) * S * hs, head, 0.97, 0.3)

const PLATE_OUTLINE: Array[Vector2] = [
	Vector2(0.44, -0.2), Vector2(0.47, 0.05), Vector2(0.58, 0.25), Vector2(0.36, 0.33), Vector2(0.45, 0.61),
	Vector2(0.2, 0.64), Vector2(0.05, 1.0), Vector2(-0.17, 0.68), Vector2(-0.46, 0.75), Vector2(-0.32, 0.42),
	Vector2(-0.62, 0.35), Vector2(-0.46, 0.08), Vector2(-0.44, -0.2)]

func _plate_height(f: float) -> float:
	# along the back: f = 0 tail tip .. 1 nape
	var pts := [[0.0, 0.16], [0.12, 0.42], [0.3, 0.78], [0.5, 1.25], [0.62, 1.75], [0.7, 2.2], [0.78, 2.6], [0.85, 2.2], [0.91, 1.3], [0.96, 0.62], [1.0, 0.3]]
	for i in pts.size() - 1:
		var a: Array = pts[i]
		var b: Array = pts[i + 1]
		if f <= float(b[0]):
			var t := (f - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)
			return lerpf(float(a[1]), float(b[1]), t * t * (3.0 - 2.0 * t))
	return 0.3

func _ring_at(s: float) -> Tools.Ring:
	var best: Tools.Ring = _body_rings[0]
	for r: Tools.Ring in _body_rings:
		if r.cap == 0.0 and absf(r.s - s) < absf(best.s - s):
			best = r
	return best

func _build_plates(buf: Tools.SkinBuf) -> void:
	var total := 0.0
	for r: Tools.Ring in _body_rings:
		if r.cap == 0.0:
			total = maxf(total, r.s)
	var s := 0.35 * S
	var idx := 0
	while s < total - 0.15 * S:
		var r := _ring_at(s)
		var f := s / total
		var h := _plate_height(f) * plate_scale * S * (0.9 + 0.2 * _rng.randf())
		var w := h * 0.74
		var b := r.bone_a if r.wb < 0.5 else r.bone_b
		var keel := 0.08 * S * (r.rx / (1.2 * S))
		_plate(buf, r.c + r.up * (r.rd + keel), r.t, r.up, r.side, h, w, b, f, 0.0)
		# the two flanking rows: smaller, leaning outward, half a step along
		if f > 0.1 and f < 0.985:
			var r2 := _ring_at(s + w * 0.42)
			var b2 := r2.bone_a if r2.wb < 0.5 else r2.bone_b
			for sgn: float in [-1.0, 1.0]:
				var th: float = sgn * lerpf(0.5, 0.62, f)
				var off := Tools.section(r2, th)
				var lean := sgn * 0.62
				var upv := (r2.up * cos(lean) + r2.side * sin(lean)).normalized()
				var nrm := upv.cross(r2.t).normalized()
				_plate(buf, r2.c + off, r2.t, upv, nrm, h * 0.56, w * 0.6, b2, f, 1.0)
		s += w * lerpf(0.8, 0.7, f)
		idx += 1

func _plate(buf: Tools.SkinBuf, base: Vector3, along: Vector3, upv: Vector3, nrm: Vector3, h: float, w: float, b: int, place: float, row: float) -> void:
	var rnd := _rng.randf()
	var flip := -1.0 if _rng.randf() < 0.35 else 1.0
	var rake := 0.2 + 0.12 * _rng.randf()
	var core := Vector2(0.0, 0.3)
	var n := PLATE_OUTLINE.size()
	var outline: Array[Vector2] = []
	for k in n:
		var q := PLATE_OUTLINE[k]
		if k > 0 and k < n - 1:
			q += Vector2(_rng.randf_range(-0.05, 0.05), _rng.randf_range(-0.05, 0.05))
		q.x *= flip
		outline.append(q)
	var col := Color(rnd, row, 0.0, 1.0)
	var to3 := func(q: Vector2, t: float) -> Vector3:
		return base + along * ((q.x - rake * maxf(q.y, 0.0)) * w / 0.74) + upv * (q.y * h) + nrm * t
	for sgn: float in [-1.0, 1.0]:
		var o_idx := PackedInt32Array()
		var i_idx := PackedInt32Array()
		for k in n:
			var q := outline[k]
			var out2 := (q - core).normalized()
			var out3 := (along * out2.x + upv * out2.y).normalized()
			o_idx.append(buf.add(to3.call(q, 0.0), (nrm * sgn * 0.45 + out3 * 0.9).normalized(), Vector2(q.x, q.y), Vector2(1.0, 0.0), col, place, b))
			var qi := core.lerp(q, 0.52)
			var thick := h * 0.075 * (1.0 - 0.45 * clampf(qi.y, 0.0, 1.0))
			i_idx.append(buf.add(to3.call(qi, thick * sgn), (nrm * sgn * 0.92 + out3 * 0.35).normalized(), Vector2(qi.x, qi.y), Vector2(0.45, 0.0), col, place, b))
		var c_i := buf.add(to3.call(core, h * 0.1 * sgn), nrm * sgn, core, Vector2.ZERO, col, place, b)
		for k in n - 1:
			buf.tri(o_idx[k], o_idx[k + 1], i_idx[k + 1], nrm * sgn)
			buf.tri(o_idx[k], i_idx[k + 1], i_idx[k], nrm * sgn)
			buf.tri(i_idx[k], i_idx[k + 1], c_i, nrm * sgn)
	var tip: Vector3 = to3.call(outline[6], 0.0)
	var mid: Vector3 = to3.call(Vector2(0.0, 0.45), 0.0)
	plate_tips.append({"bone": b, "off": tip - rest[b], "mid": mid - rest[b], "h": h, "place": place, "row": row})

# ---------------------------------------------------------------- samples, lights, lightning

func _sample(part: String, bone_name: String, at_units: Vector3, radius_units: float) -> void:
	var b := _b(bone_name)
	samples.append({"bone": b, "off": at_units * S - rest[b], "r": radius_units * S, "part": part})

func _build_samples() -> void:
	for side in 2:
		var sx := 1.0 if side == 0 else -1.0
		var tag := "_l" if side == 0 else "_r"
		_sample("foot", "foot" + tag, Vector3(1.78 * sx, 0.5, 0.3), 1.1)
		_sample("leg", "shin" + tag, Vector3(1.76 * sx, 1.9, 0.3), 0.85)
		_sample("leg", "thigh" + tag, Vector3(1.5 * sx, 3.5, 0.2), 1.15)
		_sample("arm", "farm" + tag, Vector3(1.85 * sx, 5.9, 2.1), 0.6)
		_sample("arm", "hand" + tag, Vector3(1.7 * sx, 5.5, 3.0), 0.5)
	_sample("body", "hips", Vector3(0.0, 4.7, -0.4), 1.7)
	_sample("body", "spine1", Vector3(0.0, 5.7, 0.2), 1.75)
	_sample("body", "spine2", Vector3(0.0, 7.0, 0.8), 1.7)
	_sample("head", "neck2", Vector3(0.0, 8.8, 1.8), 0.95)
	_sample("head", "head", _hp(Vector3(0.0, 9.35, 3.2)), 0.9 * HEAD_SCALE)
	var tj := _tail_joints()
	for i in TAIL_N:
		var s := (float(i) + 0.5) / float(TAIL_N)
		_sample("tail", "tail%d" % (i + 1), (tj[i] + tj[i + 1]) * 0.5, lerpf(1.2, 0.11, pow(s, 0.85)) + 0.12)

func _build_lights() -> void:
	if not lights_enabled:
		return
	_back_light = OmniLight3D.new()
	_back_light.name = "PlateGlow"
	_back_light.light_color = GLOW.lerp(HOT, 0.25)
	_back_light.omni_range = 7.5 * S
	_back_light.omni_attenuation = 1.3
	_back_light.shadow_enabled = false
	add_child(_back_light)
	_tail_light = OmniLight3D.new()
	_tail_light.name = "TailGlow"
	_tail_light.light_color = GLOW
	_tail_light.omni_range = 6.0 * S
	_tail_light.omni_attenuation = 1.3
	_tail_light.shadow_enabled = false
	add_child(_tail_light)
	_mouth_light = OmniLight3D.new()
	_mouth_light.name = "MouthGlow"
	_mouth_light.light_color = HOT
	_mouth_light.omni_range = 4.5 * S
	_mouth_light.omni_attenuation = 1.5
	_mouth_light.shadow_enabled = false
	add_child(_mouth_light)

func _build_arcs() -> void:
	if not arcs_enabled:
		return
	_arc_mesh = ImmediateMesh.new()
	_arc_mi = MeshInstance3D.new()
	_arc_mi.name = "Lightning"
	_arc_mi.mesh = _arc_mesh
	_arc_mi.top_level = true
	_arc_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arc_mi.extra_cull_margin = 16000.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	_arc_mi.material_override = m
	add_child(_arc_mi)

# ---------------------------------------------------------------- queries

## Model-space position of a bone-relative point.
func point(b: int, off: Vector3) -> Vector3:
	return g[b] * off

func sample_world(i: int) -> Vector3:
	var sm: Dictionary = samples[i]
	return global_transform * (g[int(sm["bone"])] * (sm["off"] as Vector3))

func mouth_world() -> Vector3:
	return global_transform * (g[_b("head")] * (_hp(Vector3(0.0, 9.08, 3.9)) * S - rest[_b("head")]))

func throat_world() -> Vector3:
	return global_transform * (g[_b("head")] * (_hp(Vector3(0.0, 9.1, 3.0)) * S - rest[_b("head")]))

## Which way the snout points (world).
func mouth_dir_world() -> Vector3:
	return (global_transform.basis * (g[_b("head")].basis * Vector3(0.0, -0.06, 1.0))).normalized()

func head_world() -> Vector3:
	return global_transform * g[_b("head")].origin

func chest_world() -> Vector3:
	return global_transform * g[_b("spine2")].origin

func foot_world(side: int) -> Vector3:
	return global_transform * g[_b("foot_l" if side == 0 else "foot_r")].origin

func tail_world(i: int) -> Vector3:
	return global_transform * g[_b("tail%d" % clampi(i, 1, TAIL_N))].origin

func tail_tip_world() -> Vector3:
	var b := _b("tail%d" % TAIL_N)
	return global_transform * (g[b] * (_tail_rest_dir[TAIL_N - 1] * (TAIL_LEN / float(TAIL_N)) * S))

func plate_tip_world(i: int) -> Vector3:
	var pt: Dictionary = plate_tips[i]
	return global_transform * (g[int(pt["bone"])] * (pt["off"] as Vector3))

# ---------------------------------------------------------------- shader state

## Resting glow of the plates (0.55 is the calm look).
func set_idle_glow(v: float) -> void:
	_glow_level = v
	plate_mat.set_shader_parameter("idle_glow", v)

## Hyper beam charge: level 0..1, front = how far up the back it has climbed (0 tail tip .. 1 head).
func set_charge(level: float, front: float) -> void:
	_charge = level
	plate_mat.set_shader_parameter("charge", level * 1.6)
	plate_mat.set_shader_parameter("charge_front", front)
	hide_mat.set_shader_parameter("charge", level)
	hide_mat.set_shader_parameter("charge_front", front)

func set_mouth_glow(v: float) -> void:
	_mouth_glow = v
	hide_mat.set_shader_parameter("mouth_glow", v)
	hide_mat.set_shader_parameter("gill_glow", 0.55 + v * 0.6)

## Lightning flash over the plates / hit flash on the hide.
func set_flash(plates: float, hide: float) -> void:
	_flash = plates
	plate_mat.set_shader_parameter("flash", plates)
	hide_mat.set_shader_parameter("flash", hide)

func set_dissolve(v: float) -> void:
	hide_mat.set_shader_parameter("dissolve", v)
	plate_mat.set_shader_parameter("dissolve", v)

# ---------------------------------------------------------------- pose

## + pitch = nose up, + yaw = to its left, + roll = left side down.
func _rot(pitch_up: float, yaw_left: float, roll: float = 0.0) -> Basis:
	return Basis(Vector3.UP, yaw_left) * Basis(Vector3.RIGHT, -pitch_up) * Basis(Vector3.BACK, roll)

func _fk(b: int, local_rot: Basis) -> void:
	var p := par[b]
	g[b] = g[p] * Transform3D(local_rot, rest[b] - rest[p])

func _frame(d: Vector3, hint: Vector3) -> Basis:
	var y := hint - d * hint.dot(d)
	if y.length_squared() < 1.0e-6:
		y = Vector3.UP - d * d.y
	y = y.normalized()
	return Basis(d, y, d.cross(y))

func apply(delta: float) -> void:
	_time += delta
	var hips := _b("hips")
	g[hips] = Transform3D(_rot(hips_pitch, hips_yaw, hips_roll), rest[hips] + hips_offset)
	# breathing rides on the chest
	var breath := sin(_time * 1.15) * 0.012
	_fk(_b("spine1"), _rot(spine_pitch * 0.45 + breath, spine_yaw * 0.45, spine_roll * 0.45))
	_fk(_b("spine2"), _rot(spine_pitch * 0.55 - breath * 0.5, spine_yaw * 0.55, spine_roll * 0.55))
	var k := 1.0 - exp(-delta * 5.0) if delta > 0.0 else 1.0
	_head_yaw_now = lerpf(_head_yaw_now, head_yaw, k)
	_head_pitch_now = lerpf(_head_pitch_now, head_pitch, k)
	_jaw_now = lerpf(_jaw_now, jaw_open, 1.0 - exp(-delta * 9.0) if delta > 0.0 else 1.0)
	_fk(_b("neck1"), _rot(_head_pitch_now * 0.25, _head_yaw_now * 0.25))
	_fk(_b("neck2"), _rot(_head_pitch_now * 0.3, _head_yaw_now * 0.3))
	_fk(_b("head"), _rot(_head_pitch_now * 0.45, _head_yaw_now * 0.45, -_head_yaw_now * 0.08))
	_fk(_b("jaw"), Basis(Vector3.RIGHT, _jaw_now * 0.62))
	_pose_tail(delta)
	for side in 2:
		_pose_arm(side)
		_pose_leg(side)
	for b in sk.get_bone_count():
		var p := par[b]
		var local := g[b] if p < 0 else g[p].affine_inverse() * g[b]
		sk.set_bone_pose_position(b, local.origin)
		sk.set_bone_pose_rotation(b, local.basis.orthonormalized().get_rotation_quaternion())
	_place_lights()
	_update_arcs(delta)

func _pose_tail(delta: float) -> void:
	for i in TAIL_N:
		var s := float(i) / float(TAIL_N - 1)
		# how much of the curl each joint takes: stiff at the root, loose toward the tip
		var share := deg_to_rad(lerpf(5.0, 19.0, pow(s, 0.8)))
		var want_yaw := -tail_curl * share
		# the swing bends most at the root and less and less toward the tip, so the tail stays long
		want_yaw -= tail_swing * deg_to_rad(TAIL_SWING_ROOT_DEG * exp(-float(i) * 0.27))
		want_yaw += sin(_time * 0.62 - float(i) * 0.46) * deg_to_rad(lerpf(1.2, 4.6, s)) * tail_sway
		want_yaw += clampf(body_turn_rate, -1.6, 1.6) * lerpf(0.02, 0.11, s)
		var want_pitch := sin(_time * 0.47 - float(i) * 0.4 + 1.3) * deg_to_rad(lerpf(0.4, 1.8, s)) * tail_sway
		# (the tail points backward, so a positive pitch here tips it DOWN)
		# drop: the root tips down, the tail bends where it meets the street and lies along it
		want_pitch += tail_drop * deg_to_rad(TAIL_DROP_DEG[i])
		# lift: held up and straighter
		want_pitch -= tail_lift * deg_to_rad(4.0 * _bump(float(i), 1.5, 2.2) + 1.2)
		if delta <= 0.0:
			_tail_yaw[i] = want_yaw
			_tail_pitch[i] = want_pitch
		else:
			var w := lerpf(11.0, 6.0, s) * tail_stiffness
			var damp := 2.0 * 0.62 * w
			var steps := maxi(int(ceil(delta / 0.02)), 1)
			var dt := delta / float(steps)
			for _n in steps:
				_tail_yaw_v[i] += (w * w * (want_yaw - _tail_yaw[i]) - damp * _tail_yaw_v[i]) * dt
				_tail_yaw[i] += _tail_yaw_v[i] * dt
				_tail_pitch_v[i] += (w * w * (want_pitch - _tail_pitch[i]) - damp * _tail_pitch_v[i]) * dt
				_tail_pitch[i] += _tail_pitch_v[i] * dt
	# Sideways bends turn about the body's upright axis, whatever the pitch of the joint before, so a swing stays
	# level with the street. If the tail would sink into the street, the root lifts it clear.
	var root_fix := 0.0
	for attempt in 3:
		var lowest := 1.0e9
		var lowest_reach := 1.0
		var root_at := Vector3.ZERO
		for i in TAIL_N:
			var b := _b("tail%d" % (i + 1))
			var axis := (g[par[b]].basis.inverse() * Vector3.UP).normalized()
			_fk(b, Basis(axis, _tail_yaw[i]) * _rot(_tail_pitch[i] - (root_fix if i == 0 else 0.0), 0.0))
			if i == 0:
				root_at = g[b].origin
			var mid := g[b] * (_tail_rest_dir[i] * (TAIL_LEN / float(TAIL_N)) * S * 0.5)
			var bottom := mid.y - _tail_radius(i)
			if bottom < lowest:
				lowest = bottom
				lowest_reach = maxf(Vector2(mid.x - root_at.x, mid.z - root_at.z).length(), 1.0)
		if lowest >= TAIL_GROUND_CLEARANCE - 0.02:
			break
		root_fix += atan((TAIL_GROUND_CLEARANCE - lowest) / lowest_reach)

## Radius (metres) of the tail around the middle of its i-th segment.
func _tail_radius(i: int) -> float:
	var s := (float(i) + 0.5) / float(TAIL_N)
	return (lerpf(1.2, 0.11, pow(s, 0.85)) + 0.12) * S

func _pose_arm(side: int) -> void:
	var sx := 1.0 if side == 0 else -1.0
	var tag := "_l" if side == 0 else "_r"
	var sway := sin(_time * 0.9 + float(side) * 2.1) * 0.03
	_fk(_b("uarm" + tag), _rot(arm_raise[side] + sway, 0.0, -arm_spread[side] * sx))
	_fk(_b("farm" + tag), _rot(arm_bend[side] + sway * 0.6, 0.0, 0.0))
	_fk(_b("hand" + tag), _rot(-claw_curl[side], 0.0, 0.0))

func _pose_leg(side: int) -> void:
	var sx := 1.0 if side == 0 else -1.0
	var tag := "_l" if side == 0 else "_r"
	var thigh := _b("thigh" + tag)
	var shin := _b("shin" + tag)
	var foot := _b("foot" + tag)
	var toe := _b("toe" + tag)
	var hip_p := g[_b("hips")] * (rest[thigh] - rest[_b("hips")])
	var target := foot_pos[side]
	var to := target - hip_p
	var dist := to.length()
	var max_d := leg_reach * 0.985
	if dist > max_d:
		to = to / dist * max_d
		dist = max_d
		target = hip_p + to
	dist = maxf(dist, absf(_thigh_len - _shin_len) + 0.01)
	var yaw := foot_yaw[side]
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var pole := (fwd + Vector3(sx * 0.22, 0.0, 0.0)).normalized()
	var dn := to / dist
	var cos_a := clampf((_thigh_len * _thigh_len + dist * dist - _shin_len * _shin_len) / (2.0 * _thigh_len * dist), -1.0, 1.0)
	var sin_a := sqrt(1.0 - cos_a * cos_a)
	var side_dir := pole - dn * pole.dot(dn)
	if side_dir.length_squared() < 1.0e-6:
		side_dir = Vector3(0, 0, 1)
	side_dir = side_dir.normalized()
	var knee := hip_p + dn * (_thigh_len * cos_a) + side_dir * (_thigh_len * sin_a)
	var d0 := (rest[shin] - rest[thigh]).normalized()
	var d1 := (rest[foot] - rest[shin]).normalized()
	var rest_pole := Vector3(sx * 0.22, 0.0, 1.0).normalized()
	g[thigh] = Transform3D(_frame((knee - hip_p).normalized(), pole) * _frame(d0, rest_pole).inverse(), hip_p)
	g[shin] = Transform3D(_frame((target - knee).normalized(), pole) * _frame(d1, rest_pole).inverse(), knee)
	g[foot] = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, foot_pitch[side]), target)
	g[toe] = g[foot] * Transform3D(Basis(Vector3.RIGHT, -toe_bend[side]), rest[toe] - rest[foot])

# ---------------------------------------------------------------- lights and lightning

func _place_lights() -> void:
	if _back_light == null:
		return
	var flick := 0.88 + 0.12 * sin(_time * 11.0) * sin(_time * 7.3)
	var glow := (_glow_level + _charge * 2.2 + _flash * 1.5) * light_energy
	_back_light.position = g[_b("spine2")] * (Vector3(0.0, 8.4, -1.6) * S - rest[_b("spine2")])
	_back_light.light_energy = 3.2 * glow * flick
	_tail_light.position = g[_b("tail4")] * (Vector3(0.0, 1.0, 0.0) * S)
	_tail_light.light_energy = 2.0 * glow * flick
	# between the jaws, so it lights the teeth and the roof of the mouth and not the tip of the snout
	_mouth_light.position = g[_b("head")] * (_hp(Vector3(0.0, 9.0, 3.7)) * S - rest[_b("head")])
	_mouth_light.light_energy = 1.7 * _mouth_glow * (0.2 + _jaw_now) * light_energy

func _update_arcs(delta: float) -> void:
	if _arc_mesh == null:
		return
	_arc_t -= delta
	if _arc_t <= 0.0:
		_arc_t = 0.045
		_reroll_arcs()
	_arc_mesh.clear_surfaces()
	if _arcs.is_empty() or not is_inside_tree():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cam_p := cam.global_position
	_arc_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := Color(0, 0, 0, 1)
	for arc: Dictionary in _arcs:
		var pts: PackedVector3Array = arc["pts"]
		var w: float = arc["w"]
		var col: Color = arc["col"]
		var n := pts.size()
		for i in n - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var view := (cam_p - (a + b) * 0.5)
			# a bolt right in front of the lens is drawn thinner, so it never reads as a flat white band
			var near := clampf(view.length() / 45.0, 0.3, 1.0)
			var sidev := (b - a).cross(view).normalized() * w * near
			var ta := 1.0 - 0.6 * float(i) / float(n)
			var tb := 1.0 - 0.6 * float(i + 1) / float(n)
			# a soft blue sheath: full colour down the middle, nothing at the edges
			_arc_strip(a, b, sidev * 2.6 * ta, sidev * 2.6 * tb, col * 0.55, dark)
			# and a thin white-hot thread
			_arc_strip(a, b, sidev * 0.55 * ta, sidev * 0.55 * tb, Color(col.r * 0.5 + 0.6, col.g * 0.5 + 0.6, col.b * 0.5 + 0.6), col * 0.3)
	_arc_mesh.surface_end()

## One segment of a bolt: bright along its middle line, fading to `rim` at both edges.
func _arc_strip(a: Vector3, b: Vector3, sa: Vector3, sb: Vector3, mid: Color, rim: Color) -> void:
	for sgn: float in [-1.0, 1.0]:
		_arc_mesh.surface_set_color(mid)
		_arc_mesh.surface_add_vertex(a)
		_arc_mesh.surface_set_color(rim)
		_arc_mesh.surface_add_vertex(a + sa * sgn)
		_arc_mesh.surface_set_color(rim)
		_arc_mesh.surface_add_vertex(b + sb * sgn)
		_arc_mesh.surface_set_color(mid)
		_arc_mesh.surface_add_vertex(a)
		_arc_mesh.surface_set_color(rim)
		_arc_mesh.surface_add_vertex(b + sb * sgn)
		_arc_mesh.surface_set_color(mid)
		_arc_mesh.surface_add_vertex(b)

func _bolt(a: Vector3, b: Vector3, jag: float, depth: int) -> PackedVector3Array:
	var pts := PackedVector3Array([a, b])
	for _d in depth:
		var next := PackedVector3Array()
		for i in pts.size() - 1:
			var p0 := pts[i]
			var p1 := pts[i + 1]
			var mid := (p0 + p1) * 0.5
			var ln := p0.distance_to(p1)
			mid += Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * ln * jag
			next.append(p0)
			next.append(mid)
		next.append(pts[pts.size() - 1])
		pts = next
	return pts

func _reroll_arcs() -> void:
	_arcs.clear()
	var n_tips := plate_tips.size()
	if n_tips < 4:
		return
	var level := clampf(arc_intensity, 0.0, 1.5)
	var count := int(level * 9.0 + (1.0 if _rng.randf() < level * 2.0 + 0.12 else 0.0))
	for _i in count:
		var ia := _rng.randi() % n_tips
		var a := plate_tip_world(ia)
		var kind := _rng.randf()
		var b: Vector3
		var w := 0.035 * S
		if kind < 0.6:
			# plate to a neighbouring plate
			var ib := clampi(ia + _rng.randi_range(-7, 7), 0, n_tips - 1)
			if ib == ia:
				continue
			b = plate_tip_world(ib)
			if _rng.randf() < 0.5:
				var pm: Dictionary = plate_tips[ib]
				b = global_transform * (g[int(pm["bone"])] * (pm["mid"] as Vector3))
		elif kind < 0.85 or level < 0.5:
			# a short fork into the air
			b = a + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.2, 1.2), _rng.randf_range(-1, 1)).normalized() * _rng.randf_range(0.8, 2.4) * S * (0.6 + level)
			w *= 0.8
		else:
			# a long strike off the back, down toward the ground
			b = a + Vector3(_rng.randf_range(-1, 1), 0.0, _rng.randf_range(-1, 1)).normalized() * _rng.randf_range(2.0, 5.0) * S
			b.y = maxf(a.y - _rng.randf_range(2.0, 7.0) * S, 0.0)
			w *= 1.5
		var hot := _rng.randf()
		var col := Color(0.25 + 0.6 * hot, 0.6 + 0.35 * hot, 1.0) * (2.2 + 2.2 * level)
		col.a = 1.0
		var pts := _bolt(a, b, 0.2, 4)
		_arcs.append({"pts": pts, "w": w * (0.7 + 0.6 * _rng.randf()), "col": col})
		if _rng.randf() < 0.45 and pts.size() > 6:
			var from := pts[_rng.randi_range(3, pts.size() - 3)]
			var fork := from + (b - a).normalized().rotated(Vector3.UP, _rng.randf_range(-1.0, 1.0)) * a.distance_to(b) * 0.4
			_arcs.append({"pts": _bolt(from, fork, 0.24, 3), "w": w * 0.5, "col": col * 0.7})
