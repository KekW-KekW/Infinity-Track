extends RefCounted
## Cat Tree Car (cat_car_1): builds one cat out of sculpted meshes onto a rig of Node3D joints, after the breeds in the reference
## picture. Cat space: the cat faces +Z, paws on y = 0 when standing, metres before the cat's size scale.
##   body (pivot at the hips) -> lofted torso with chest / waist / rump, haunches on the thighs, a ruff on long-haired breeds
##   neck -> head: a sculpted skull (cheeks, muzzle, chin; flat face for the Persian, wedge for the Siamese), ears with pink
##           insides (lynx tips on the Maine Coon), slit-pupil eyes with eyelids, nose leather, mouth, whiskers
##   4 legs (2 joints + paw at the front, 3 at the back) and a 10-joint tail
## Every fur vertex carries its rest position and part-local coordinates (CUSTOM0 / CUSTOM1) so the coat pattern
## (cat_fur.gdshaderinc) and the fur shells stay glued to the body while the joints move.

const SH := "res://assets/cat_car/shaders/"
const TAIL_SEGS := 10

# rig
var body: Node3D
var neck: Node3D
var head: Node3D
var tail: Array[Node3D] = []
## legs[i] = [upper, lower, (meta), paw-holder]; 0 = front left, 1 = front right, 2 = back left, 3 = back right
var legs: Array = []
var ears: Array[Node3D] = []
var eyes: Array[MeshInstance3D] = []
var lids: Array[MeshInstance3D] = []
var eye_mats: Array[ShaderMaterial] = []
var fur_mats: Array[ShaderMaterial] = []
var hip_y: float = 0.62
var shoulder_y: float = 0.57
var spec: Dictionary

var _fur: ShaderMaterial
var _rest: Dictionary = {} # node -> cat-space Transform3D at rest
var _sections: Array = []

# leg geometry (metres, before size)
var f_up := 0.27
var f_lo := 0.27
var b_th := 0.25
var b_sh := 0.26
var b_mt := 0.2
const FRONT_REST := [0.25, -0.25]
const BACK_REST := [-0.5, 1.3, -0.8]

func build(rig: Node3D, sp: Dictionary) -> void:
	spec = sp
	var lf: float = sp.get("legs", 1.0)
	f_up *= lf
	f_lo *= lf
	b_th *= lf
	b_sh *= lf
	b_mt *= lf
	_make_materials()
	# standing heights from the rest angles
	var a0: float = BACK_REST[0]
	var a1: float = a0 + float(BACK_REST[1])
	var a2: float = a1 + float(BACK_REST[2])
	hip_y = b_th * cos(a0) + b_sh * cos(a1) + b_mt * cos(a2) + 0.035
	var f0: float = FRONT_REST[0]
	var f1: float = f0 + float(FRONT_REST[1])
	shoulder_y = f_up * cos(f0) + f_lo * cos(f1) + 0.035
	_build_sections()
	body = _joint(rig, Vector3(0.0, hip_y, -0.4), Vector3.ZERO, "Body")
	neck = _joint(body, _to_local(body, Vector3(0.0, _sec_cy(0.58) + 0.02, 0.58)), Vector3.ZERO, "Neck")
	head = _joint(neck, Vector3(0.0, 0.1, 0.15), Vector3.ZERO, "Head")
	_torso()
	_head()
	_legs()
	_tail()
	if float(sp.get("ruff", 0.0)) > 0.0:
		var r: float = sp["ruff"]
		var f: float = sp.get("fluff", 1.0)
		_blob(body, Vector3(0.0, _sec_cy(0.46) - 0.02, 0.46), Vector3(0.2, 0.21, 0.15) * f * r, 6)

# ---------------------------------------------------------------- materials

func _make_materials() -> void:
	_fur = ShaderMaterial.new()
	_fur.shader = load(SH + "cat_fur.gdshader") as Shader
	_set_pattern(_fur)
	fur_mats.append(_fur)
	var shells: int = spec.get("shells", 4)
	var prev: ShaderMaterial = _fur
	var shell_shader := load(SH + "cat_fur_shell.gdshader") as Shader
	for i in shells:
		var m := ShaderMaterial.new()
		m.shader = shell_shader
		_set_pattern(m)
		m.set_shader_parameter("layer", float(i + 1) / float(shells))
		m.set_shader_parameter("density", spec.get("density", 150.0))
		prev.next_pass = m
		prev = m
		fur_mats.append(m)

func _set_pattern(m: ShaderMaterial) -> void:
	for k in ["pattern", "base_col", "under_col", "dark_col", "alt_col", "white_col", "stripe_freq", "patch_seed", "fur_len"]:
		if spec.has(k):
			var v = spec[k]
			m.set_shader_parameter(k, v)

func set_flash(v: float) -> void:
	for m in fur_mats:
		m.set_shader_parameter("flash", v)

func set_eyes(pupil: float, glow: float) -> void:
	for m in eye_mats:
		m.set_shader_parameter("pupil", pupil)
		m.set_shader_parameter("glow", glow)

# ---------------------------------------------------------------- rig helpers

func _joint(parent: Node3D, pos: Vector3, rot: Vector3, nm: String) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	n.position = pos
	n.rotation = rot
	parent.add_child(n)
	var pr: Transform3D = _rest.get(parent, Transform3D.IDENTITY)
	_rest[n] = pr * n.transform
	return n

func _to_local(n: Node3D, cat_p: Vector3) -> Vector3:
	return (_rest[n] as Transform3D).affine_inverse() * cat_p

# ---------------------------------------------------------------- mesh data

class MeshData:
	var v := PackedVector3Array()
	var c0 := PackedColorArray()
	var c1 := PackedColorArray()
	var idx := PackedInt32Array()
	var ref := PackedVector3Array() # outward reference point per vertex (winding)

	func add(p: Vector3, cp: Vector3, part: float, lc: Color, refp: Vector3) -> int:
		v.append(p)
		c0.append(Color(cp.x, cp.y, cp.z, part))
		c1.append(lc)
		ref.append(refp)
		return v.size() - 1

	func tri(a: int, b: int, c: int) -> void:
		var n := (v[b] - v[a]).cross(v[c] - v[a])
		var cen := (v[a] + v[b] + v[c]) / 3.0
		var out := cen - (ref[a] + ref[b] + ref[c]) / 3.0
		if n.dot(out) >= 0.0:
			idx.append_array([a, c, b])
		else:
			idx.append_array([a, b, c])

	func quad(a: int, b: int, c: int, d: int) -> void:
		tri(a, b, c)
		tri(a, c, d)

	func to_mesh(mat: Material) -> ArrayMesh:
		var nrm := PackedVector3Array()
		nrm.resize(v.size())
		for i in range(0, idx.size(), 3):
			var a := idx[i]
			var b := idx[i + 1]
			var c := idx[i + 2]
			var fn := (v[c] - v[a]).cross(v[b] - v[a])
			nrm[a] += fn
			nrm[b] += fn
			nrm[c] += fn
		for i in nrm.size():
			nrm[i] = nrm[i].normalized() if nrm[i].length_squared() > 1e-12 else Vector3.UP
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nrm
		var f0 := PackedFloat32Array()
		var f1 := PackedFloat32Array()
		for i in v.size():
			f0.append_array([c0[i].r, c0[i].g, c0[i].b, c0[i].a])
			f1.append_array([c1[i].r, c1[i].g, c1[i].b, c1[i].a])
		arr[Mesh.ARRAY_CUSTOM0] = f0
		arr[Mesh.ARRAY_CUSTOM1] = f1
		arr[Mesh.ARRAY_INDEX] = idx
		var fmt := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt)
		m.surface_set_material(0, mat)
		return m

func _attach(n: Node3D, md: MeshData, mat: Material, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = md.to_mesh(mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	return mi

# ---------------------------------------------------------------- torso

func _build_sections() -> void:
	var g: float = spec.get("girth", 1.0)
	var f: float = spec.get("fluff", 1.0)
	var ln: float = spec.get("length", 1.0)
	# z, half width, top, bottom, centre height (cat space, standing)
	var raw := [
		[-0.6, 0.05, 0.05, 0.05, 0.66], [-0.55, 0.14, 0.13, 0.13, 0.65], [-0.44, 0.2, 0.18, 0.2, 0.64],
		[-0.26, 0.21, 0.18, 0.19, 0.64], [-0.04, 0.19, 0.17, 0.16, 0.65], [0.16, 0.2, 0.18, 0.19, 0.66],
		[0.33, 0.19, 0.19, 0.21, 0.68], [0.46, 0.16, 0.17, 0.19, 0.71], [0.56, 0.11, 0.13, 0.13, 0.77], [0.63, 0.07, 0.08, 0.08, 0.81]]
	var hs := shoulder_y - 0.57
	for r in raw:
		var z: float = float(r[0]) * ln
		var t := clampf((float(r[0]) + 0.6) / 1.23, 0.0, 1.0)
		var cy: float = float(r[4]) + lerpf(hip_y - 0.62, hs, t)
		_sections.append([z, float(r[1]) * g * f, float(r[2]) * f, float(r[3]) * g * f, cy])

func _sec_at(z: float) -> Array:
	var n := _sections.size()
	if z <= float(_sections[0][0]):
		return _sections[0]
	for i in n - 1:
		var a: Array = _sections[i]
		var b: Array = _sections[i + 1]
		if z <= float(b[0]):
			var t := (z - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)
			return [z, lerpf(a[1], b[1], t), lerpf(a[2], b[2], t), lerpf(a[3], b[3], t), lerpf(a[4], b[4], t)]
	return _sections[n - 1]

func _sec_cy(z: float) -> float:
	return float(_sec_at(z)[4])

## Pattern coordinates for torso-like parts from a cat-space point.
func _torso_lc(p: Vector3) -> Color:
	var s := _sec_at(p.z)
	var z0: float = _sections[0][0]
	var z1: float = _sections[_sections.size() - 1][0]
	var dy := p.y - float(s[4])
	var vert := dy / maxf(float(s[2]) if dy > 0.0 else float(s[3]), 0.01)
	return Color(clampf(p.x / maxf(float(s[1]), 0.01), -1.5, 1.5), clampf(vert, -1.5, 1.5), clampf((p.z - z0) / (z1 - z0), 0.0, 1.0), 0.0)

func _torso() -> void:
	var md := MeshData.new()
	var m := 22
	var rows: Array = []
	# densify the sections along z
	var zs: Array = []
	for i in _sections.size() - 1:
		var za: float = _sections[i][0]
		var zb: float = _sections[i + 1][0]
		for k in 3:
			zs.append(lerpf(za, zb, float(k) / 3.0))
	zs.append(_sections[_sections.size() - 1][0])
	for z in zs:
		var s := _sec_at(float(z))
		var row := []
		var cen := Vector3(0.0, float(s[4]), float(z))
		for j in m:
			var a := TAU * float(j) / m
			var ry: float = float(s[2]) if sin(a) > 0.0 else float(s[3])
			var p := Vector3(cos(a) * float(s[1]), float(s[4]) + sin(a) * ry, float(z))
			row.append(md.add(_to_local(body, p), p, 0.0, _torso_lc(p), _to_local(body, cen)))
		rows.append(row)
	for i in rows.size() - 1:
		for j in m:
			md.quad(rows[i][j], rows[i][(j + 1) % m], rows[i + 1][(j + 1) % m], rows[i + 1][j])
	for end in [0, rows.size() - 1]:
		var s := _sec_at(float(zs[end]))
		var cp := Vector3(0.0, float(s[4]), float(zs[end]) + (-0.03 if end == 0 else 0.02))
		var refp := Vector3(0.0, float(s[4]), float(zs[end]) + (0.2 if end == 0 else -0.2))
		var c := md.add(_to_local(body, cp), cp, 0.0, _torso_lc(cp), _to_local(body, refp))
		for j in m:
			md.tri(c, rows[end][j], rows[end][(j + 1) % m])
	_attach(body, md, _fur)

## Ellipsoid blob of torso-like fur on node n (cat-space centre / radii).
func _blob(n: Node3D, c: Vector3, r: Vector3, part: int) -> void:
	var md := MeshData.new()
	var rings := 9
	var segs := 16
	var grid: Array = []
	for i in rings + 1:
		var th := PI * float(i) / rings
		var row := []
		for j in segs:
			var ph := TAU * float(j) / segs
			var d := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph))
			var p := c + d * r
			row.append(md.add(_to_local(n, p), p, float(part), _torso_lc(p), _to_local(n, c)))
		grid.append(row)
	for i in rings:
		for j in segs:
			md.quad(grid[i][j], grid[i][(j + 1) % segs], grid[i + 1][(j + 1) % segs], grid[i + 1][j])
	_attach(n, md, _fur)

# ---------------------------------------------------------------- head

func _skull(d: Vector3) -> Vector3:
	var hw: float = spec.get("head_w", 0.155)
	var hh: float = spec.get("head_h", 0.14)
	var hd: float = spec.get("head_d", 0.15)
	var hs: float = spec.get("head", 1.0)
	var cheek: float = spec.get("cheek", 0.12)
	var muz: float = spec.get("muzzle", 0.04)
	var p := Vector3(d.x * hw, d.y * hh, d.z * hd)
	p.x *= 1.0 + cheek * smoothstep(0.25, -0.45, d.y) * (1.0 - absf(d.z) * 0.4)
	if d.y > 0.45:
		p.y *= 1.0 - 0.14 * (d.y - 0.45) / 0.55
	var mdir := Vector3(0.0, -0.42, 1.0).normalized()
	var f := exp(-(d - mdir).length_squared() / 0.1)
	p += mdir * muz * f
	p.x *= 1.0 + 0.12 * f
	var cdir := Vector3(0.0, -0.85, 0.5).normalized()
	p += d * 0.012 * exp(-(d - cdir).length_squared() / 0.05)
	var flat: float = spec.get("flat", 0.0)
	if flat > 0.0 and p.z > hd * 0.72:
		p.z = lerpf(p.z, hd * 0.72, flat)
	return p * hs

func _head() -> void:
	var md := MeshData.new()
	var rings := 16
	var segs := 24
	var grid: Array = []
	var hc: Vector3 = (_rest[head] as Transform3D).origin
	for i in rings + 1:
		var th := PI * float(i) / rings
		var row := []
		for j in segs:
			var ph := TAU * float(j) / segs
			var d := Vector3(sin(th) * sin(ph), cos(th), sin(th) * cos(ph))
			var lp := _skull(d)
			var cp := hc + lp
			row.append(md.add(lp, cp, 1.0, Color(d.x, d.y, d.z, 0.0), Vector3.ZERO))
		grid.append(row)
	for i in rings:
		for j in segs:
			md.quad(grid[i][j], grid[i][(j + 1) % segs], grid[i + 1][(j + 1) % segs], grid[i + 1][j])
	_attach(head, md, _fur)
	# ears
	for s in [-1.0, 1.0]:
		var d := Vector3(float(s) * 0.52, 0.8, -0.05).normalized()
		var base := _skull(d) * 0.9
		var e := _joint(head, base, Vector3(-0.18, 0.0, -float(s) * float(spec.get("ear_tilt", 0.32))), "Ear")
		_ear(e, float(s))
		ears.append(e)
	# eyes, lids
	var eye_r: float = 0.034 * float(spec.get("eye", 1.0)) * float(spec.get("head", 1.0))
	var lid_mat := StandardMaterial3D.new()
	lid_mat.albedo_color = spec.get("lid", spec.get("base_col", Color(0.5, 0.5, 0.5)))
	lid_mat.roughness = 0.9
	for s in [-1.0, 1.0]:
		var d := Vector3(float(s) * 0.42, 0.2, 0.88).normalized()
		var p := _skull(d) * 0.94
		var out := Vector3(float(s) * 0.35, 0.05, 1.0).normalized()
		var em := ShaderMaterial.new()
		em.shader = load(SH + "cat_eye.gdshader") as Shader
		var ic: Color = spec.get("iris", Color(0.85, 0.75, 0.2))
		var ii: Color = spec.get("iris_in", ic.darkened(0.3))
		em.set_shader_parameter("iris", ic)
		em.set_shader_parameter("iris_inner", ii)
		eye_mats.append(em)
		var sm := SphereMesh.new()
		sm.radius = eye_r
		sm.height = eye_r * 2.0
		sm.radial_segments = 16
		sm.rings = 10
		var eye := MeshInstance3D.new()
		eye.mesh = sm
		eye.material_override = em
		eye.basis = Basis.looking_at(-out, Vector3.UP)
		eye.scale = Vector3(1.0, 0.78, 0.6)
		eye.position = p
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.add_child(eye)
		eyes.append(eye)
		var lm := SphereMesh.new()
		lm.radius = eye_r * 1.12
		lm.height = eye_r * 2.24
		lm.radial_segments = 12
		lm.rings = 6
		var lid := MeshInstance3D.new()
		lid.mesh = lm
		lid.material_override = lid_mat
		lid.position = p + out * 0.003
		lid.basis = Basis.looking_at(-out, Vector3.UP)
		lid.scale = Vector3(1.0, 0.01, 0.62)
		lid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.add_child(lid)
		lids.append(lid)
	# nose leather, mouth, whiskers
	var nose_m := StandardMaterial3D.new()
	nose_m.albedo_color = spec.get("nose", Color(0.85, 0.52, 0.52))
	nose_m.roughness = 0.45
	var nd := Vector3(0.0, -0.12, 1.0).normalized()
	var np := _skull(nd)
	var tip := _skull(Vector3(0.0, -0.3, 1.0).normalized())
	var nose_p := Vector3(0.0, lerpf(np.y, tip.y, 0.5), maxf(np.z, tip.z) - 0.004)
	var nsm := SphereMesh.new()
	nsm.radius = 0.024 * float(spec.get("head", 1.0))
	nsm.height = nsm.radius * 1.4
	nsm.radial_segments = 10
	nsm.rings = 5
	var nose := MeshInstance3D.new()
	nose.mesh = nsm
	nose.material_override = nose_m
	nose.position = nose_p
	nose.scale = Vector3(1.15, 0.8, 0.7)
	head.add_child(nose)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.12, 0.07, 0.06)
	var mouth := MeshInstance3D.new()
	var mb := BoxMesh.new()
	mb.size = Vector3(0.004, 0.03, 0.004)
	mouth.mesh = mb
	mouth.material_override = dark
	mouth.position = nose_p + Vector3(0.0, -0.028, -0.004)
	head.add_child(mouth)
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.95, 0.95, 0.92, 0.85)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.4
	var wl: float = 0.26 * float(spec.get("head", 1.0))
	for s in [-1.0, 1.0]:
		var root := _skull(Vector3(float(s) * 0.32, -0.32, 0.9).normalized())
		for k in 3:
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0015
			cm.bottom_radius = 0.003
			cm.height = wl
			cm.radial_segments = 3
			cm.rings = 1
			var w := MeshInstance3D.new()
			w.mesh = cm
			w.material_override = wm
			var dir := Vector3(float(s) * 1.0, 0.12 - 0.13 * k, -0.25 - 0.1 * k).normalized()
			w.basis = _basis_y(dir)
			w.position = root + dir * wl * 0.5 + Vector3(0.0, -0.008 * k, 0.0)
			w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			head.add_child(w)

func _basis_y(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var x := y.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	return Basis(x, y, x.cross(y).normalized())

func _ear(e: Node3D, side: float) -> void:
	var md := MeshData.new()
	var es: float = float(spec.get("ear", 1.0)) * float(spec.get("head", 1.0))
	var w := 0.11 * es
	var h := 0.13 * es
	var dp := 0.035 * es
	var round_tip: float = spec.get("ear_round", 0.0)
	var rows := 7
	var cols := 8
	var grid: Array = []
	for i in rows + 1:
		var v := float(i) / rows
		var row := []
		var half := w * 0.5 * pow(1.0 - v, 0.85 - round_tip * 0.4) + 0.004
		for j in cols * 2:
			var front := j < cols
			var u := -1.0 + 2.0 * float(j % cols) / float(cols - 1)
			if not front:
				u = -u
			var x := u * half
			var z: float
			if front:
				z = -0.006 * (1.0 - u * u) * (1.0 - v)
			else:
				z = -dp * (1.0 - u * u * 0.7) * (1.0 - v * 0.8) - 0.004
			var lp := Vector3(x, v * h, z + dp * 0.4)
			var cp: Vector3 = (_rest[e] as Transform3D) * lp
			var refp := Vector3(0.0, v * h, -dp * 0.35 + dp * 0.4)
			row.append(md.add(lp, cp, 2.0, Color(side, 0.0, v, 1.0 if front else 0.0), refp))
		grid.append(row)
	var n := cols * 2
	for i in rows:
		for j in n:
			md.quad(grid[i][j], grid[i][(j + 1) % n], grid[i + 1][(j + 1) % n], grid[i + 1][j])
	_attach(e, md, _fur, false)
	if spec.get("tufts", false):
		var tm := StandardMaterial3D.new()
		tm.albedo_color = spec.get("dark_col", Color(0.1, 0.08, 0.06))
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.012
		cm.height = 0.07 * es
		cm.radial_segments = 5
		var t := MeshInstance3D.new()
		t.mesh = cm
		t.material_override = tm
		t.position = Vector3(0.0, h + cm.height * 0.4, 0.0)
		e.add_child(t)

# ---------------------------------------------------------------- legs and tail

## Capsule along the joint's -Y (down = true) or +Y, from 0 to len, radius r0 at the joint to r1 at the far end.
func _capsule(n: Node3D, length: float, r0: float, r1: float, part: int, t0: float, t1: float, side: float, down: bool = true, paw: bool = false) -> void:
	var md := MeshData.new()
	var segs := 12
	var prof: Array = [] # [axial (0 at joint, + toward far end), radius]
	for k in 3:
		var a := PI * 0.5 * (1.0 - float(k) / 3.0)
		prof.append([-sin(a) * r0 * 0.9, cos(a) * r0])
	for k in 5:
		var t := float(k) / 4.0
		prof.append([length * t, lerpf(r0, r1, t)])
	for k in range(1, 4):
		var a := PI * 0.5 * float(k) / 3.0
		prof.append([length + sin(a) * r1 * 0.9, cos(a) * r1 + 0.001])
	var sgn := -1.0 if down else 1.0
	var rows: Array = []
	var rest: Transform3D = _rest[n]
	for k in prof.size():
		var ax: float = prof[k][0]
		var r: float = prof[k][1]
		var row := []
		var cen := Vector3(0.0, sgn * ax, 0.0)
		var tt := lerpf(t0, t1, clampf(ax / maxf(length, 0.001), 0.0, 1.0))
		for j in segs:
			var a := TAU * float(j) / segs
			var lp := Vector3(cos(a) * r, sgn * ax, sin(a) * r)
			var outer := clampf(cos(a) * side, -1.0, 1.0)
			row.append(md.add(lp, rest * lp, float(part), Color(outer, 0.0, tt, 0.0), cen))
		rows.append(row)
	for k in rows.size() - 1:
		for j in segs:
			md.quad(rows[k][j], rows[k][(j + 1) % segs], rows[k + 1][(j + 1) % segs], rows[k + 1][j])
	for end in [0, rows.size() - 1]:
		var ax2: float = prof[end][0] + (-0.002 if end == 0 else 0.002)
		var lp2 := Vector3(0.0, sgn * ax2, 0.0)
		var c := md.add(lp2, rest * lp2, float(part), Color(0.0, 0.0, t0 if end == 0 else t1, 0.0), Vector3(0.0, sgn * (ax2 + (0.05 if end == 0 else -0.05)), 0.0))
		for j in segs:
			md.tri(c, rows[end][j], rows[end][(j + 1) % segs])
	_attach(n, md, _fur)
	if paw:
		_paw(n, length, part, side, sgn)

func _paw(n: Node3D, length: float, part: int, side: float, sgn: float) -> void:
	var md := MeshData.new()
	var rest: Transform3D = _rest[n]
	var c := Vector3(0.0, sgn * (length + 0.005), 0.035)
	var r := Vector3(0.055, 0.035, 0.08) * float(spec.get("paw", 1.0))
	var rings := 6
	var segs := 12
	var grid: Array = []
	for i in rings + 1:
		var th := PI * float(i) / rings
		var row := []
		for j in segs:
			var ph := TAU * float(j) / segs
			var d := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph))
			var lp := c + d * r
			lp.y = maxf(lp.y, c.y - r.y * 0.6)
			row.append(md.add(lp, rest * lp, float(part), Color(side, 0.0, 0.95, 0.0), c))
		grid.append(row)
	for i in rings:
		for j in segs:
			md.quad(grid[i][j], grid[i][(j + 1) % segs], grid[i + 1][(j + 1) % segs], grid[i + 1][j])
	_attach(n, md, _fur)

func _legs() -> void:
	var g: float = spec.get("girth", 1.0)
	var f: float = spec.get("fluff", 1.0)
	var lr: float = spec.get("leg_r", 1.0)
	for i in 4:
		var front := i < 2
		var s := -1.0 if i % 2 == 0 else 1.0
		if front:
			var sh := Vector3(s * 0.1 * g, shoulder_y, 0.37 * float(spec.get("length", 1.0)))
			var up := _joint(body, _to_local(body, sh), Vector3(FRONT_REST[0], 0.0, 0.0), "FrontUpper")
			var lo := _joint(up, Vector3(0.0, -f_up, 0.0), Vector3(FRONT_REST[1], 0.0, 0.0), "FrontLower")
			_capsule(up, f_up, 0.075 * lr * f, 0.055 * lr, 3, 0.0, 0.48, s)
			_capsule(lo, f_lo, 0.052 * lr, 0.043 * lr, 3, 0.48, 0.86, s, true, true)
			legs.append([up, lo, lo])
		else:
			var hp := Vector3(s * 0.11 * g, hip_y, -0.4 * float(spec.get("length", 1.0)))
			var th := _joint(body, _to_local(body, hp), Vector3(BACK_REST[0], 0.0, 0.0), "Thigh")
			var sh2 := _joint(th, Vector3(0.0, -b_th, 0.0), Vector3(BACK_REST[1], 0.0, 0.0), "Shin")
			var mt := _joint(sh2, Vector3(0.0, -b_sh, 0.0), Vector3(BACK_REST[2], 0.0, 0.0), "Meta")
			_capsule(th, b_th, 0.08 * lr * f, 0.062 * lr, 4, 0.0, 0.4, s)
			_capsule(sh2, b_sh, 0.056 * lr, 0.042 * lr, 4, 0.4, 0.72, s)
			_capsule(mt, b_mt, 0.042 * lr, 0.04 * lr, 4, 0.72, 0.88, s, true, true)
			# haunch: the big thigh muscle, fused into the hips
			var hc := hp + Vector3(s * 0.015, -0.06, 0.03)
			_blob(th, hc, Vector3(0.105 * g, 0.17, 0.165) * f, 6)
			legs.append([th, sh2, mt])

func _tail() -> void:
	var tr: float = spec.get("tail_r", 0.045)
	var f: float = spec.get("tail_fluff", 1.0)
	var seg_len: float = 0.072 * float(spec.get("tail_len", 1.0))
	var base := Vector3(0.0, _sec_cy(-0.58) + 0.02, -0.58 * float(spec.get("length", 1.0)))
	var root := _joint(body, _to_local(body, base), Vector3(-PI * 0.5 + 0.7, 0.0, 0.0), "Tail")
	var prev := root
	for i in TAIL_SEGS:
		var t0 := float(i) / TAIL_SEGS
		var t1 := float(i + 1) / TAIL_SEGS
		var n := prev if i == 0 else _joint(prev, Vector3(0.0, seg_len, 0.0), Vector3.ZERO, "T%d" % i)
		var r0 := tr * f * lerpf(1.15, 0.75, t0)
		var r1 := tr * f * lerpf(1.15, 0.75, t1)
		if f > 1.2:
			r0 *= 1.0 + 0.35 * sin(PI * t0)
			r1 *= 1.0 + 0.35 * sin(PI * t1)
		_capsule(n, seg_len, r0, r1, 5, t0, t1, 1.0, false)
		tail.append(n)
		prev = n
