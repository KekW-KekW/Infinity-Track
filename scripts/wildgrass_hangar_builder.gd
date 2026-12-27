extends "res://scripts/fishing_hangar_builder.gd"
## Builds the overgrown train hangar of the Wildgrass Car (wildgrass_car_1): the same riveted truss vault, plated walls,
## catwalks and pipe runs as the flooded hangar (this script reuses that builder's structure code), but dry: a glazed
## skylight grid over the vault, a meadow of real grass blades that parts round whoever walks through it, a winding dirt
## path with stake lanterns, mossy boulders, hanging moss under the catwalks, drifting fireflies and a stepped bulkhead
## door round the EXIT. The car hands in `clearings` (where the creatures wait) before build() so the grass stays short there.

const WSH := "res://assets/wildgrass_car/shaders/"
## Front face of the innermost bulkhead frame; car_base stands the EXIT portal just in front of it.
const DOOR_Z := -69.45
const PATH_HALF := 1.25

## Spots (Vector3) where the grass is kept short so a creature standing there can be seen.
var clearings: Array = []
var clearing_radius: float = 4.2
## Grass clumps per square metre (each clump is ten blades).
var grass_density: float = 4.5
var firefly_count: int = 130
## Length (m) of each grass slice that is culled on its own.
var cull_slice_length: float = 14.0
var grass_mat: ShaderMaterial
var lantern_lights: Array[OmniLight3D] = []
var _lantern_spots: Array = []

## Centre line of the dirt path at depth z (it straightens into the EXIT door).
static func path_x(z: float) -> float:
	return (3.1 * sin(z * 0.082 + 0.5) + 1.3 * sin(z * 0.19 + 1.7)) * smoothstep(-67.0, -54.0, z)

func build(parent: Node3D, world_env: WorldEnvironment, key_light: DirectionalLight3D, seed_v: int = 5521) -> void:
	rng.seed = seed_v
	root = Node3D.new()
	root.name = "WildgrassHangar"
	parent.add_child(root)
	body = StaticBody3D.new()
	body.name = "HangarSolids"
	root.add_child(body)
	env = world_env.environment if world_env != null else null
	moon = key_light
	_sky()
	_meadow_light()
	_ribs()
	_roof()
	var skin := root.get_node_or_null("RoofSkin") as MeshInstance3D
	if skin != null: # moonlight falls through the whole vault; ribs, catwalks and creatures still throw shadows
		skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_walls()
	_catwalks()
	_pipes()
	_far_end()
	_back_wall()
	_skylight_frames()
	_rocks()
	_lantern_posts()
	_commit_all()
	_wall_lamps()
	for l in wall_lights:
		l.light_energy = 1.15
	_lantern_glow()
	_skylight_glass()
	_ground()
	_grass()
	_hanging_moss()
	_mist()
	_fireflies()
	_bounds()
	_solid_box(Vector3(0.0, -0.5, (ZB + ZF) * 0.5), Vector3(HW * 2.0, 1.0, ZB - ZF))

func _meadow_light() -> void:
	if env != null:
		env.ambient_light_color = Color(0.3, 0.42, 0.5)
		env.ambient_light_energy = 2.9
		env.fog_light_color = Color(0.07, 0.13, 0.15)
		env.fog_density = 0.008
	if moon != null:
		moon.light_color = Color(0.68, 0.8, 1.0)
		moon.light_energy = 1.1
	# soft cool fill under the vault so the steel reads (the hangar has no bounce light)
	var z := 12.0
	while z > ZF:
		var l := OmniLight3D.new()
		l.position = Vector3(0.0, 11.0, z)
		l.light_color = Color(0.55, 0.72, 1.0)
		l.light_energy = 2.3
		l.omni_range = 28.0
		l.omni_attenuation = 0.8
		l.shadow_enabled = false
		root.add_child(l)
		z -= 20.0

# ---------------------------------------------------------------- far end: stepped bulkhead door

func _far_end() -> void:
	var wall := []
	_end_wall(ZF, 1.0, false, wall)
	var wm := Mats.concrete()
	wm.albedo_color = Color(0.3, 0.34, 0.38)
	_mi("FarWall", wall, wm, false)
	# three frames stepping out of the wall, each one smaller, the last one holding the EXIT
	var steps := [[-72.2, 12.4, 8.6], [-70.8, 9.4, 7.2], [DOOR_Z, 7.0, 5.9]] # front z, width, height
	var open_w := 4.7
	var open_h := 4.55
	var back := ZF
	for i in steps.size():
		var zf: float = steps[i][0]
		var w: float = steps[i][1]
		var h: float = steps[i][2]
		var iw: float = open_w if i == steps.size() - 1 else float(steps[i + 1][1]) - 0.5
		var ih: float = open_h if i == steps.size() - 1 else float(steps[i + 1][2]) - 0.3
		var depth := zf - back
		var zc := (zf + back) * 0.5
		var into: Array = _dark if i != 1 else _rust
		var pier := (w - iw) * 0.5
		for s in [-1.0, 1.0]:
			box(into, Vector3(pier, h, depth), Vector3(s * (iw * 0.5 + pier * 0.5), h * 0.5, zc), 0.07)
			_solid_box(Vector3(s * (iw * 0.5 + pier * 0.5), h * 0.5, zc), Vector3(pier, h, depth))
			# bolted edge strip and bolt heads down the inner edge of every pier
			box(_steel, Vector3(0.14, ih - 0.3, 0.08), Vector3(s * (iw * 0.5 + 0.22), ih * 0.5, zf + 0.03), 0.02)
			var nb := 7
			for b in nb:
				collar(_steel, Vector3(s * (iw * 0.5 + 0.22), 0.5 + (ih - 1.0) * float(b) / (nb - 1), zf + 0.07), Vector3(0, 0, 1), 0.05, 0.06)
		box(into, Vector3(iw + 0.02, h - ih, depth), Vector3(0.0, ih + (h - ih) * 0.5, zc), 0.07)
		box(_steel, Vector3(iw - 0.2, 0.12, 0.08), Vector3(0.0, ih + 0.2, zf + 0.03), 0.02)
		back = zf
	# the sealed door leaf behind the portal: two panelled halves with a centre seam and stiffeners
	var leaf_z := DOOR_Z - 1.15
	for s in [-1.0, 1.0]:
		box(_dark, Vector3(open_w * 0.5 - 0.04, open_h, 0.3), Vector3(s * open_w * 0.25, open_h * 0.5, leaf_z), 0.05)
		for k in 3:
			box(_steel, Vector3(open_w * 0.5 - 0.5, 0.9, 0.08), Vector3(s * open_w * 0.25, 0.85 + k * 1.35, leaf_z + 0.17), 0.04)
		box(_steel, Vector3(0.12, open_h - 0.2, 0.1), Vector3(s * 0.1, open_h * 0.5, leaf_z + 0.18), 0.02)
	_solid_box(Vector3(0.0, open_h * 0.5, leaf_z - 0.3), Vector3(open_w + 0.4, open_h, 0.9))
	# sign housing over the door and a threshold plate
	box(_steel, Vector3(3.3, 0.95, 0.16), Vector3(0.0, 5.02, DOOR_Z + 0.06), 0.04)
	box(_steel, Vector3(open_w + 0.6, 0.1, 2.2), Vector3(0.0, 0.03, DOOR_Z + 0.4), 0.02)
	# small status lamps beside the door, as on the reference
	var lamp_cols := [Color(1.0, 0.25, 0.2), AMBER, Color(0.3, 1.0, 0.5)]
	for s in [-1.0, 1.0]:
		for k in 3:
			var dot := MeshInstance3D.new()
			var dm := SphereMesh.new()
			dm.radius = 0.07
			dm.height = 0.14
			dot.mesh = dm
			dot.position = Vector3(s * 3.0, 2.2 + k * 0.42, DOOR_Z + 0.05)
			dot.material_override = Mats.neon(lamp_cols[k] if s < 0.0 else lamp_cols[2 - k], 2.6)
			dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(dot)
	var gl := OmniLight3D.new()
	gl.position = Vector3(0.0, 4.4, DOOR_Z + 1.6)
	gl.light_color = Color(0.3, 1.0, 0.55)
	gl.light_energy = 1.6
	gl.omni_range = 9.0
	gl.shadow_enabled = false
	root.add_child(gl)

# ---------------------------------------------------------------- skylight

func _skylight_frames() -> void:
	# glazing bars along the vault and across it: panes of roughly 2.5 m, as on the reference
	for x in [-5.0, -2.5, 0.0, 2.5, 5.0]:
		var y := roof_y(x) - 0.12
		var t := clampf(absf(x) / HW, 0.0, 1.0)
		var up := Vector3(x / HW, sqrt(maxf(1.0 - t * t, 0.0)), 0.0).normalized()
		beam(_steel, Vector3(x, y, OPEN_Z0), Vector3(x, y, OPEN_Z1), 0.12, 0.2, up)
	var z := OPEN_Z1 - 2.45
	while z > OPEN_Z0 + 0.5:
		var pts := PackedVector3Array()
		for i in 13:
			var x := lerpf(-OPEN_HALF, OPEN_HALF, float(i) / 12.0)
			pts.append(Vector3(x, roof_y(x) - 0.12, z))
		var ups := PackedVector3Array()
		ups.resize(pts.size())
		ups.fill(Vector3(0, 0, 1))
		MeshKit.merge(_steel, MeshKit.sweep(pts, rect(0.16, 0.1, 0.02), ups))
		z -= 2.45

func _skylight_glass() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 12
	for i in n:
		var x0 := lerpf(-OPEN_HALF, OPEN_HALF, float(i) / n)
		var x1 := lerpf(-OPEN_HALF, OPEN_HALF, float(i + 1) / n)
		var q := [Vector3(x0, roof_y(x0) + 0.02, OPEN_Z1), Vector3(x1, roof_y(x1) + 0.02, OPEN_Z1),
			Vector3(x1, roof_y(x1) + 0.02, OPEN_Z0), Vector3(x0, roof_y(x0) + 0.02, OPEN_Z0)]
		for v in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.DOWN)
			st.set_uv(Vector2(q[v].x, q[v].z) * 0.2)
			st.add_vertex(q[v])
	var mi := MeshInstance3D.new()
	mi.name = "SkylightGlass"
	mi.mesh = st.commit()
	var gm := StandardMaterial3D.new()
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	gm.albedo_color = Color(0.45, 0.62, 0.78, 0.1)
	gm.roughness = 0.08
	gm.metallic = 0.2
	gm.albedo_texture = Mats.tex("foam.png")
	gm.uv1_scale = Vector3(0.35, 0.35, 0.35)
	mi.material_override = gm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

# ---------------------------------------------------------------- meadow floor

func _clear_dist(x: float, z: float) -> float:
	var best := 999.0
	for c in clearings:
		best = minf(best, Vector2(x - (c as Vector3).x, z - (c as Vector3).z).length())
	return best

func _ground() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 0.7
	var nx := int(ceil(HW * 2.0 / step))
	var nz := int(ceil((ZB - ZF) / step))
	for iz in nz + 1:
		var z := minf(ZF + iz * step, ZB)
		for ix in nx + 1:
			var x := minf(-HW + ix * step, HW)
			var d := absf(x - path_x(z)) + sin(z * 1.7 + x * 0.6) * 0.22 + sin(z * 0.53) * 0.15
			var turf := smoothstep(PATH_HALF * 0.55, PATH_HALF * 1.5, d)
			turf = minf(turf, 0.35 + 0.65 * smoothstep(0.8, 2.4, _clear_dist(x, z))) # trampled earth where a creature waits
			st.set_color(Color(0.0, 0.0, 1.0 - turf, 1.0)) # blue = bare earth in the Biodome ground shader
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(x, z) * 0.25)
			st.add_vertex(Vector3(x, 0.0, z))
	for iz in nz:
		for ix in nx:
			var a := iz * (nx + 1) + ix
			var b := a + 1
			var c := a + nx + 1
			var d2 := c + 1
			for idx in [a, b, d2, a, d2, c]:
				st.add_index(idx)
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = "MeadowGround"
	mi.mesh = st.commit()
	var gm := Mats.ground()
	gm.set_shader_parameter("dirt_tint", Color(0.66, 0.4, 0.2))
	gm.set_shader_parameter("moss_tint", Color(0.5, 0.74, 0.36))
	mi.material_override = gm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

## One clump: `blades` curved, tapering blades fanned round the origin, 1 m tall (the MultiMesh scales it).
func _clump_mesh(blades: int, wide: float, seed_v: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in blades:
		var a := TAU * float(b) / blades + r.randf_range(-0.5, 0.5)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var base := dir * r.randf_range(0.03, 0.34) + side * r.randf_range(-0.12, 0.12)
		var hh := r.randf_range(0.5, 1.0)
		var lean := r.randf_range(0.15, 0.6)
		var w := wide * r.randf_range(0.7, 1.2)
		var rows: Array = []
		for k in 4:
			var t := float(k) / 3.0
			rows.append([base + dir * hh * lean * t * t + Vector3(0, hh * t, 0), w * (1.0 - t * 0.9), t])
		var nrm := dir.lerp(Vector3.UP, 0.4).normalized()
		for k in 3:
			var p0: Vector3 = rows[k][0]
			var p1: Vector3 = rows[k + 1][0]
			var w0: float = rows[k][1]
			var w1: float = rows[k + 1][1]
			var q := [p0 - side * w0, p0 + side * w0, p1 + side * w1, p1 - side * w1]
			var ts := [rows[k][2], rows[k][2], rows[k + 1][2], rows[k + 1][2]]
			for v in ([0, 1, 2, 0, 2, 3] if k < 2 else [0, 1, 2]):
				st.set_normal(nrm)
				st.set_color(Color(1, 1, 1, 1))
				st.set_uv(Vector2(0.5, ts[v]))
				st.add_vertex(q[v])
	return st.commit()

## A seed stalk: one thin stem with a tan, feathered head (vertex alpha 0 = the shader uses the vertex colour as it is).
func _stalk_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stem := Color(0.2, 0.3, 0.12, 0.0)
	var tan_c := Color(0.5, 0.42, 0.22, 0.0)
	for face in 2:
		var side := Vector3(1, 0, 0) if face == 0 else Vector3(0, 0, 1)
		var pts := [Vector3(0, 0, 0), Vector3(0.03, 0.45, 0.01), Vector3(0.09, 0.82, 0.03)]
		for k in 2:
			var q := [pts[k] - side * 0.012, pts[k] + side * 0.012, pts[k + 1] + side * 0.01, pts[k + 1] - side * 0.01]
			for v in [0, 1, 2, 0, 2, 3]:
				st.set_normal(Vector3.UP)
				st.set_color(stem)
				st.set_uv(Vector2(0.5, float(k + (1 if v >= 2 else 0)) * 0.4))
				st.add_vertex(q[v])
		# the head: a column of small pointed grains leaning off the stem
		for g in 7:
			var t := float(g) / 6.0
			var c := Vector3(0.09 + 0.05 * t, 0.82 + 0.2 * t, 0.03)
			var out := side * (0.05 - 0.02 * t) * (1.0 if g % 2 == 0 else -1.0)
			var tri := [c - Vector3(0, 0.035, 0), c + out + Vector3(0, 0.03, 0), c + Vector3(0.005, 0.075, 0)]
			for v in 3:
				st.set_normal(Vector3.UP)
				st.set_color(tan_c.lightened(0.12 * t))
				st.set_uv(Vector2(0.5, 0.85 + 0.15 * t))
				st.add_vertex(tri[v])
	return st.commit()

func _grass() -> void:
	grass_mat = ShaderMaterial.new()
	grass_mat.shader = load(WSH + "meadow_grass.gdshader")
	var pushers: Array = []
	for i in 8:
		pushers.append(Vector4(0, 0, 0, 0))
	grass_mat.set_shader_parameter("pushers", pushers)
	var spots: Array = [] # [Transform3D, Color]
	var stalks: Array = []
	var tries := int((HW * 2.0 - 2.0) * (ZB - ZF) * maxf(grass_density, 0.0))
	for i in tries:
		var x := rng.randf_range(-HW + 1.0, HW - 1.0)
		var z := rng.randf_range(ZF + 0.3, ZB - 0.3)
		if z < DOOR_Z + 0.3 and absf(x) < 6.4:
			continue
		var d := absf(x - path_x(z)) + sin(z * 1.7 + x * 0.6) * 0.22
		if d < PATH_HALF + rng.randf_range(-0.15, 0.25):
			continue
		var c := _clear_dist(x, z)
		if c < 1.3:
			continue
		var f := smoothstep(PATH_HALF, 4.6, d) * smoothstep(clearing_radius * 0.4, clearing_radius * 1.2, c)
		var wall := smoothstep(HW - 6.0, HW - 2.0, absf(x))
		var hgt := lerpf(0.3, 1.05, f) * rng.randf_range(0.75, 1.3) + wall * 0.35
		var wd := rng.randf_range(0.8, 1.25) * (0.75 + 0.45 * f)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(wd, hgt, wd))
		var patch := 0.5 + 0.5 * sin(x * 0.31 + 1.3) * cos(z * 0.23 + 0.4)
		var col := Color(lerpf(0.85, 1.15, patch) * rng.randf_range(0.9, 1.1), rng.randf_range(0.88, 1.1), lerpf(1.1, 0.75, patch), 1.0)
		spots.append([Transform3D(basis, Vector3(x, 0.0, z)), col])
		if f > 0.55 and rng.randf() < 0.014:
			var sh := hgt * rng.randf_range(1.0, 1.3)
			stalks.append([Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sh, sh, sh)), Vector3(x, 0.0, z)), Color(1, 1, 1, 1)])
	_multi("MeadowGrass", _clump_mesh(10, 0.027, 77), spots)
	_multi("MeadowSeedStalks", _stalk_mesh(), stalks)

func _multi(nm: String, mesh: ArrayMesh, items: Array) -> void:
	if items.is_empty():
		return
	# One MultiMesh per slice of the hall, so the camera can cull the slices behind it and far off (same picture, fewer blades drawn).
	var slices: Dictionary = {}
	for it in items:
		var key := int(floor(((it[0] as Transform3D).origin.z - ZF) / maxf(cull_slice_length, 2.0)))
		if not slices.has(key):
			slices[key] = []
		(slices[key] as Array).append(it)
	for key in slices:
		var part: Array = slices[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = part.size()
		for i in part.size():
			mm.set_instance_transform(i, part[i][0])
			mm.set_instance_color(i, part[i][1])
		var mi := MultiMeshInstance3D.new()
		mi.name = "%s_%d" % [nm, key] if slices.size() > 1 else nm
		mi.multimesh = mm
		mi.material_override = grass_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 1.5 # the wind bends blades past the resting bounds
		root.add_child(mi)

## Hands the grass shader who is standing in it: an array of up to eight [position, radius] pairs.
func set_pushers(list: Array) -> void:
	if grass_mat == null:
		return
	var out: Array = []
	for i in 8:
		if i < list.size():
			var p: Vector3 = list[i][0]
			out.append(Vector4(p.x, p.y, p.z, float(list[i][1])))
		else:
			out.append(Vector4(0, 0, 0, 0))
	grass_mat.set_shader_parameter("pushers", out)

# ---------------------------------------------------------------- dressing

func _rocks() -> void:
	for i in 15:
		var z := lerpf(11.0, -63.0, float(i) / 14.0) + rng.randf_range(-1.5, 1.5)
		var s := -1.0 if i % 2 == 0 else 1.0
		var r := rng.randf_range(0.45, 1.25)
		var x := clampf(path_x(z) + s * rng.randf_range(2.9, 7.5), -HW + 3.0, HW - 3.0)
		if _clear_dist(x, z) < r + 2.6:
			x = clampf(x + s * 3.0, -HW + 3.0, HW - 3.0)
		MeshKit.merge(_rock, MeshKit.boulder(1200 + i, Vector3(r, r * rng.randf_range(0.55, 0.85), r * rng.randf_range(0.75, 1.1)), 3 if r > 0.8 else 2, 0.26, 0.3),
			Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(x, 0.05, z)))
		if rng.randf() < 0.6: # a smaller stone leaning on it
			var r2 := r * rng.randf_range(0.3, 0.5)
			MeshKit.merge(_rock, MeshKit.boulder(1300 + i, Vector3(r2, r2 * 0.7, r2), 2, 0.3, 0.3),
				Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(x + r * 0.9, 0.03, z + rng.randf_range(-0.5, 0.5))))
		if r > 0.7:
			_solid_cyl(Vector3(x, 0.0, z), r * 0.72, r * 0.8)

func _lantern_posts() -> void:
	var k := 0
	var z := 8.5
	while z > -64.0:
		var s := -1.0 if k % 2 == 0 else 1.0
		var p := Vector3(path_x(z) + s * (PATH_HALF + 0.45), 0.0, z)
		if _clear_dist(p.x, p.z) < 2.2:
			p.x += s * 0.9
		var lean := Basis(Vector3(0, 0, 1), s * rng.randf_range(0.02, 0.09)) * Basis(Vector3.UP, rng.randf() * TAU)
		var xf := Transform3D(lean, p)
		# stake, collar, cage base, four cage bars, cap and carrying ring
		MeshKit.merge(_dark, MeshKit.tube(PackedVector3Array([Vector3(0, -0.1, 0), Vector3(0, 0.3, 0), Vector3(0, 0.58, 0)]), 0.035, 0.028, 7), xf)
		lathe_into(_brass, [Vector2(0.0, 0.58), Vector2(0.1, 0.58), Vector2(0.11, 0.6), Vector2(0.1, 0.63), Vector2(0.0, 0.63)], 12, xf)
		for b in 4:
			var a := TAU * float(b) / 4.0 + 0.4
			var o := Vector3(cos(a) * 0.085, 0.0, sin(a) * 0.085)
			MeshKit.merge(_dark, MeshKit.tube(PackedVector3Array([o + Vector3(0, 0.63, 0), o + Vector3(0, 0.86, 0)]), 0.008, 0.008, 4), xf)
		lathe_into(_brass, [Vector2(0.12, 0.86), Vector2(0.125, 0.88), Vector2(0.07, 0.95), Vector2(0.02, 0.99), Vector2(0.0, 0.99)], 12, xf)
		var ring := PackedVector3Array()
		for i in 9:
			var a := PI * float(i) / 8.0
			ring.append(Vector3(cos(a) * 0.05, 0.99 + sin(a) * 0.06, 0.0))
		MeshKit.merge(_dark, MeshKit.tube(ring, 0.007, 0.007, 4), xf)
		_lantern_spots.append(xf * Vector3(0.0, 0.745, 0.0))
		z -= 8.2
		k += 1

func _lantern_glow() -> void:
	for i in _lantern_spots.size():
		var p: Vector3 = _lantern_spots[i]
		var g := MeshInstance3D.new()
		g.name = "LanternGlass"
		var cm := CylinderMesh.new()
		cm.top_radius = 0.07
		cm.bottom_radius = 0.07
		cm.height = 0.22
		cm.radial_segments = 10
		g.mesh = cm
		g.position = p
		g.material_override = Mats.neon(Color(1.0, 0.7, 0.3), 3.4)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(g)
		var l := OmniLight3D.new()
		l.position = p + Vector3(0.0, 0.25, 0.0)
		l.light_color = Color(1.0, 0.72, 0.36)
		l.light_energy = 1.5
		l.omni_range = 6.0
		l.omni_attenuation = 1.3
		l.shadow_enabled = false
		root.add_child(l)
		lantern_lights.append(l)

func _hanging_moss() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 110:
		var s := -1.0 if i % 2 == 0 else 1.0
		var top := Vector3(s * (HW - 2.0 + rng.randf_range(-0.05, 0.5)), 7.12, rng.randf_range(ZF + 4.0, ZB - 1.0))
		var ln := rng.randf_range(0.5, 2.4)
		var w := rng.randf_range(0.05, 0.14)
		var side := Vector3(0, 0, 1) if rng.randf() < 0.6 else Vector3(1, 0, 0)
		var col := Color(0.2, 0.42, 0.16).lerp(Color(0.36, 0.52, 0.2), rng.randf())
		var segs := 4
		for k in segs:
			var t0 := float(k) / segs
			var t1 := float(k + 1) / segs
			var p0 := top - Vector3(0, ln * t0, 0)
			var p1 := top - Vector3(0, ln * t1, 0)
			var w0 := w * (1.0 - t0 * 0.7)
			var w1 := w * (1.0 - t1 * 0.7)
			var q := [p0 - side * w0, p0 + side * w0, p1 + side * w1, p1 - side * w1]
			var aa := [t0, t0, t1, t1]
			for v in [0, 1, 2, 0, 2, 3]:
				var cc := col * (1.0 - 0.3 * float(aa[v]))
				cc.a = float(aa[v])
				st.set_color(cc)
				st.set_normal(Vector3(-s, 0.2, 0).normalized())
				st.set_uv(Vector2(0.0 if v == 0 or v == 3 or v == 5 else 1.0, aa[v]))
				st.add_vertex(q[v])
	var mi := MeshInstance3D.new()
	mi.name = "HangingMoss"
	mi.mesh = st.commit()
	var pm := Mats.plant(0.0, Color(0.3, 0.9, 1.0), 0.6)
	pm.set_shader_parameter("fringe", 0.6)
	mi.material_override = pm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

func _fireflies() -> void:
	if firefly_count <= 0:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	mm.mesh = q
	mm.instance_count = firefly_count
	for i in firefly_count:
		var p := Vector3(rng.randf_range(-HW + 2.0, HW - 2.0), 0.35 + pow(rng.randf(), 2.0) * 3.6, rng.randf_range(ZF + 3.0, ZB - 2.0))
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
		var c := Color(0.35, 1.0, 0.92) if rng.randf() < 0.55 else Color(1.0, 0.82, 0.34)
		c.a = rng.randf()
		mm.set_instance_color(i, c)
	var mi := MultiMeshInstance3D.new()
	mi.name = "Fireflies"
	mi.multimesh = mm
	var fm := ShaderMaterial.new()
	fm.shader = load(WSH + "firefly.gdshader")
	mi.material_override = fm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-HW, -1.0, ZF), Vector3(HW * 2.0, 12.0, ZB - ZF))
	root.add_child(mi)
