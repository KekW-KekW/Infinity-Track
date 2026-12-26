extends RefCounted
## Biodome Forest ground (jungle_car_1): the forest floor inside the dome as one sculpted mesh with matching collision, the brook as a
## flowing water ribbon with its waterfalls, the pond, and the meadow outside the glass. Heights come from biodome_layout.gd.

const Mats := preload("res://scripts/biodome_materials.gd")
const Layout := preload("res://scripts/biodome_layout.gd")
const STEP := 0.36

var L: Layout
var falls: Array[Vector3] = [] ## foot of each waterfall (for splash mist)

func _init(layout: Layout) -> void:
	L = layout

func build(parent: Node3D) -> void:
	_build_floor(parent)
	_build_stream(parent)
	_build_pond(parent)
	_build_outside(parent)

# ---------------------------------------------------------------- forest floor

func _build_floor(parent: Node3D) -> void:
	var x0 := -L.a() - 1.0
	var x1 := L.a() + 1.0
	var z0 := L.zc() + L.b() + 1.0
	var z1 := L.zc() - L.b() - 1.0
	var nx := int(ceil((x1 - x0) / STEP)) + 1
	var nz := int(ceil((z0 - z1) / STEP)) + 1
	var hs := PackedFloat32Array()
	hs.resize(nx * nz)
	var inside := PackedByteArray()
	inside.resize(nx * nz)
	for j in nz:
		var z := z0 - j * STEP
		for i in nx:
			var x := x0 + i * STEP
			hs[j * nx + i] = L.height(x, z)
			inside[j * nx + i] = 1 if L.dome_r(x, z) < 1.03 else 0
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uv2 := PackedVector2Array()
	verts.resize(nx * nz)
	norms.resize(nx * nz)
	cols.resize(nx * nz)
	uv2.resize(nx * nz)
	var zcliff := Layout.EXIT_CLIFF_Z * L.s
	for j in nz:
		var z := z0 - j * STEP
		for i in nx:
			var x := x0 + i * STEP
			var k := j * nx + i
			var h := hs[k]
			verts[k] = Vector3(x, h, z)
			var hl := hs[j * nx + maxi(i - 1, 0)]
			var hr := hs[j * nx + mini(i + 1, nx - 1)]
			var hu := hs[maxi(j - 1, 0) * nx + i]
			var hd := hs[mini(j + 1, nz - 1) * nx + i]
			norms[k] = Vector3(hl - hr, 2.0 * STEP, hd - hu).normalized()
			var r := L.dome_r(x, z)
			var trail := L.trail_w(x, z)
			var rocky := smoothstep(zcliff + 0.6, zcliff - 1.2, z) * 0.8
			var sp: Array = Layout.SPRING
			var spc := L.w(sp[0], sp[1])
			rocky = maxf(rocky, (1.0 - smoothstep(1.2, 3.4, Vector2(x - spc.x, (z - spc.z) * 0.8).length())) * 0.85)
			var ao := 1.0 - 0.35 * smoothstep(0.8, 1.0, r)
			var wt := L.wet(x, z)
			ao *= 1.0 - 0.2 * wt
			cols[k] = Color(1.0, rocky, trail * (1.0 - wt), ao)
			uv2[k] = Vector2(wt, 0.0)
	var idx := PackedInt32Array()
	var faces := PackedVector3Array()
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			var b := a + 1
			var c := a + nx
			var d := c + 1
			if inside[a] == 0 and inside[b] == 0 and inside[c] == 0 and inside[d] == 0:
				continue
			idx.append_array([a, c, b, b, c, d]) # clockwise from above = front face
			faces.append_array([verts[a], verts[b], verts[c], verts[b], verts[d], verts[c]])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, Mats.ground())
	var mi := MeshInstance3D.new()
	mi.name = "ForestFloor"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var body := StaticBody3D.new()
	body.name = "Ground"
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)

# ---------------------------------------------------------------- the brook

func _build_stream(parent: Node3D) -> void:
	var pts := L.stream_pts
	var n := pts.size()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var across := 5
	var foam_left := 0.0
	for i in n:
		var p := pts[i]
		var t := pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]
		var flat := Vector3(t.x, 0.0, t.z).normalized()
		var side := Vector3(-flat.z, 0.0, flat.x)
		var hw := L.stream_hw[i] * 1.04
		# white water for a stretch below every fall
		if i < n - 1 and pts[i].y - pts[i + 1].y > 0.12:
			foam_left = 1.6
		var boost := clampf(foam_left / 1.6, 0.0, 1.0)
		if i > 0:
			foam_left = maxf(foam_left - Vector2(p.x - pts[i - 1].x, p.z - pts[i - 1].z).length(), 0.0)
		for k in across:
			var u := float(k) / (across - 1)
			var q := p + side * (u * 2.0 - 1.0) * hw
			verts.append(q)
			var slope := (pts[mini(i + 1, n - 1)].y - pts[maxi(i - 1, 0)].y)
			var dl := maxf(Vector2(t.x, t.z).length(), 0.01)
			norms.append(Vector3(flat.x * -slope / dl, 1.0, flat.z * -slope / dl).normalized())
			uvs.append(Vector2(u, L.stream_s[i]))
			var edge := 1.0 - smoothstep(0.82, 1.0, absf(u * 2.0 - 1.0))
			if i == 0 or i == n - 1:
				edge = 0.0
			cols.append(Color(boost, 0.0, 0.0, edge))
	for i in n - 1:
		for k in across - 1:
			var a := i * across + k
			var b := a + across
			idx.append_array([a, b, a + 1, a + 1, b, b + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, Mats.water())
	var mi := MeshInstance3D.new()
	mi.name = "Brook"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	# waterfalls: a curtain of falling water at each lip and a mist of spray at its foot
	var st: Array = Layout.STREAM
	for k in st.size() - 1:
		var drop: float = float(st[k][2]) - float(st[k + 1][2])
		if drop < 0.18:
			continue
		var a0 := L.w(st[k][0], st[k][1], st[k][2])
		var a1 := L.w(st[k + 1][0], st[k + 1][1], st[k + 1][2])
		var foot := a0.lerp(a1, 0.74)
		foot.y = float(st[k + 1][2])
		falls.append(foot)
		_splash(parent, foot, a1 - a0, float(st[k + 1][3]) * L.s, drop)

func _splash(parent: Node3D, foot: Vector3, dir: Vector3, hw: float, drop: float) -> void:
	var g := GPUParticles3D.new()
	g.name = "FallSpray"
	g.amount = int(26 + drop * 30.0)
	g.lifetime = 1.4
	g.preprocess = 1.4
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.position = foot + Vector3(0.0, 0.05, 0.0)
	g.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 4, 6))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	pm.emission_box_extents = Vector3(absf(d.z) * hw * 0.7 + 0.15, 0.05, absf(d.x) * hw * 0.7 + 0.15)
	pm.direction = Vector3(d.x, 1.4, d.z)
	pm.spread = 35.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 1.2
	pm.gravity = Vector3(0.0, -0.6, 0.0)
	pm.damping_min = 0.6
	pm.damping_max = 1.0
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.0))
	ramp.set_color(1, Color(1, 1, 1, 0.0))
	ramp.add_point(0.2, Color(1, 1, 1, 0.32))
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	g.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.7, 0.7)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _puff_tex()
	m.albedo_color = Color(0.92, 0.97, 1.0)
	q.material = m
	g.draw_pass_1 = q
	parent.add_child(g)

static var _puff: Texture2D
static func _puff_tex() -> Texture2D:
	if _puff != null:
		return _puff
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 1))
	gr.set_color(1, Color(1, 1, 1, 0))
	gt.gradient = gr
	gt.width = 64
	gt.height = 64
	_puff = gt
	return gt

# ---------------------------------------------------------------- pond

func _build_pond(parent: Node3D) -> void:
	var c := L.pond_center()
	var r := L.pond_radius() * 1.08
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 40
	var y := -0.14
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var ring := [Vector3(0, 0, 0), Vector3(cos(a0) * r.x, 0, sin(a0) * r.y), Vector3(cos(a1) * r.x, 0, sin(a1) * r.y)]
		for v in [0, 2, 1]:
			var p: Vector3 = ring[v]
			st.set_normal(Vector3.UP)
			st.set_color(Color(0, 0, 0, 1.0 if v == 0 else 0.0))
			st.set_uv(Vector2(0.5 + p.x * 0.3, p.z * 0.3))
			st.add_vertex(c + p + Vector3(0, y, 0))
	var mi := MeshInstance3D.new()
	mi.name = "Pond"
	mi.mesh = st.commit()
	var m := Mats.water()
	m.set_shader_parameter("flow_speed", 0.08)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

# ---------------------------------------------------------------- outside the glass

func _build_outside(parent: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 160
	var rings := [1.0, 1.08, 1.25, 1.6, 2.4, 4.0, 8.0, 14.0]
	for k in seg:
		var t0 := TAU * k / seg
		var t1 := TAU * (k + 1) / seg
		for r in rings.size() - 1:
			var f0: float = rings[r]
			var f1: float = rings[r + 1]
			var q := [_out_pt(t0, f0), _out_pt(t1, f0), _out_pt(t1, f1), _out_pt(t0, f1)]
			for v in [0, 2, 1, 0, 3, 2]:
				var p: Vector3 = q[v]
				st.set_normal(Vector3.UP)
				st.set_color(Color(1.0, 0.0, 0.0, 1.0))
				st.add_vertex(p)
	var mi := MeshInstance3D.new()
	mi.name = "OutsideMeadow"
	mi.mesh = st.commit()
	mi.material_override = Mats.ground()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

func _out_pt(th: float, f: float) -> Vector3:
	var p := L.outline(th, 1.0)
	var c := Vector3(0.0, 0.0, L.zc())
	var d := p - c
	var q := c + d * f
	q.y = 0.32 - (f - 1.0) * 0.12 + L.noise2(q.x * 0.2, q.z * 0.2) * minf(f - 1.0, 1.0) * 1.2
	return q
