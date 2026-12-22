extends RefCounted
## Builds the flooded vaulted train hangar of the Fishing Car (fishing_car_1): rusted truss ribs, plated walls with pipe runs,
## catwalks, cross bridges, an open roof strip with the night sky, the twin tunnel arches at the far end, rocky pine islands,
## reeds, lily pads, mist sheets and the walkable water. Everything is code-built from swept / lofted meshes (biodome_mesh.gd)
## with the Biodome's layered materials; the pines are the project's own Quaternius trees (assets/biodome/trees).
## The car reads the outputs below (islands, lights, materials) and calls set_storm() / set_underglow() during the fight.

const MeshKit := preload("res://scripts/biodome_mesh.gd")
const Mats := preload("res://scripts/biodome_materials.gd")
const SH := "res://assets/fishing_car/shaders/"
const TREE_DIR := "res://assets/biodome/trees/"

const HW := 19.0 ## half width of the hangar floor
const ZB := 24.0 ## back wall (behind the dock)
const ZF := -74.0 ## far wall with the tunnel arches
const SPRING := 9.0 ## height where the vault starts
const APEX := 19.5 ## top of the vault
const BANK_Z := 19.4 ## water side of the grassy bank
const BANK_Y := 0.55 ## walking height of the bank and the dock deck
const RIB_STEP := 9.8
const ARCH_X := 9.6 ## centre of each tunnel arch
const ARCH_HALF := 4.7
const ARCH_LEG := 4.6
const OPEN_HALF := 7.5 ## half width of the open roof strip
const OPEN_Z0 := -58.0
const OPEN_Z1 := 2.0
const CYAN := Color(0.25, 0.92, 1.0)
const AMBER := Color(1.0, 0.62, 0.22)
const MAGENTA := Color(1.0, 0.3, 0.85)

var rng := RandomNumberGenerator.new()
var root: Node3D
var body: StaticBody3D
## [centre: Vector3, radius: float] of every island (the boss steers round them, the car scatters wildlife off them).
var islands: Array = []
var wall_lights: Array[OmniLight3D] = []
var wall_light_base: PackedFloat32Array = PackedFloat32Array()
var water_mat: ShaderMaterial
var sky_mat: ShaderMaterial
var mist_mats: Array[ShaderMaterial] = []
var env: Environment
var moon: DirectionalLight3D
var storm_lights: Array[OmniLight3D] = []
var water_walk: bool = true

var _steel := []
var _rust := []
var _dark := []
var _conc := []
var _brass := []
var _rock := []
var _timber := []
var _tree_cache: Dictionary = {}
var _calm := {}

func build(parent: Node3D, world_env: WorldEnvironment, key_light: DirectionalLight3D, seed_v: int = 4107) -> void:
	rng.seed = seed_v
	root = Node3D.new()
	root.name = "FloodedHangar"
	parent.add_child(root)
	body = StaticBody3D.new()
	body.name = "HangarSolids"
	root.add_child(body)
	env = world_env.environment if world_env != null else null
	moon = key_light
	_sky()
	_ribs()
	_roof()
	_walls()
	_catwalks()
	_pipes()
	_bridges()
	_far_wall()
	_back_wall()
	_bank()
	_islands()
	_commit_all()
	_wall_lamps()
	_water()
	_mist()
	_flora()
	_bounds()

# ---------------------------------------------------------------- small mesh helpers

## Biodome steel, less mirror-like: the hangar has no reflection probes, so highly metallic paint would read black.
static func steel(col: Color, rusty: bool = false, metal: float = 0.3) -> StandardMaterial3D:
	var m := Mats.steel(col, rusty)
	m.metallic = metal
	m.roughness = 0.62
	return m

static func rect(w: float, h: float, b: float = 0.015) -> PackedVector2Array:
	var x := w * 0.5
	var y := h * 0.5
	return PackedVector2Array([Vector2(x - b, -y), Vector2(x, -y + b), Vector2(x, y - b), Vector2(x - b, y),
		Vector2(-x + b, y), Vector2(-x, y - b), Vector2(-x, -y + b), Vector2(-x + b, -y)])

## Straight beam from a to b; `up` fixes its roll (the profile's second axis).
static func beam(into: Array, a: Vector3, b: Vector3, w: float, h: float, up: Vector3 = Vector3.UP) -> void:
	if a.distance_squared_to(b) < 1e-6:
		return
	MeshKit.merge(into, MeshKit.sweep(PackedVector3Array([a, b]), rect(w, h), PackedVector3Array([up, up])))

static func box(into: Array, size: Vector3, c: Vector3, bevel: float = 0.03, xf: Transform3D = Transform3D.IDENTITY) -> void:
	MeshKit.merge(into, MeshKit.chamfer_box(size, bevel, c, xf))

static func pipe(into: Array, pts: PackedVector3Array, r: float, sides: int = 10) -> void:
	var sc := PackedFloat32Array()
	sc.resize(pts.size())
	sc.fill(r)
	MeshKit.merge(into, MeshKit.sweep(pts, MeshKit.circle(sides), PackedVector3Array(), sc, true))

## Flange / collar ring around a pipe running along `axis` at p.
static func collar(into: Array, p: Vector3, axis: Vector3, r: float, len: float) -> void:
	var a := p - axis * len * 0.5
	var b := p + axis * len * 0.5
	pipe(into, PackedVector3Array([a, b]), r, 12)

func _mi(nm: String, arr: Array, mat: Material, shadows: bool = true) -> MeshInstance3D:
	if arr.is_empty():
		return null
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = MeshKit.commit(arr, mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi

func _solid_box(c: Vector3, size: Vector3, rot_x: float = 0.0) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = c
	cs.rotation.x = rot_x
	body.add_child(cs)

func _solid_cyl(c: Vector3, r: float, h: float) -> void:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	cs.position = c + Vector3(0.0, h * 0.5, 0.0)
	body.add_child(cs)

## Vault height above the floor at x (the inner face of the roof skin).
static func roof_y(x: float) -> float:
	var t := clampf(absf(x) / HW, 0.0, 1.0)
	return SPRING + (APEX - SPRING) * sqrt(maxf(1.0 - t * t, 0.0))

## Points of one rib in the XY plane: up the left wall, over the vault, down the right wall.
static func rib_path(inset: float) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var hw := HW - inset
	pts.append(Vector3(-hw, 0.0, 0.0))
	pts.append(Vector3(-hw, SPRING * 0.5, 0.0))
	var n := 40
	for i in n + 1:
		var a := PI - PI * float(i) / n
		pts.append(Vector3(cos(a) * hw, SPRING + sin(a) * (APEX - SPRING - inset), 0.0))
	pts.append(Vector3(hw, SPRING * 0.5, 0.0))
	pts.append(Vector3(hw, 0.0, 0.0))
	return pts

# ---------------------------------------------------------------- structure

func _sky() -> void:
	if env == null:
		return
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load(SH + "hangar_sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.2, 0.31, 0.46)
	env.ambient_light_energy = 1.6
	env.fog_enabled = true
	env.fog_light_color = Color(0.07, 0.13, 0.2)
	env.fog_density = 0.011
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_bloom = 0.16
	env.glow_intensity = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_calm = {"ambient": env.ambient_light_color, "ambient_e": env.ambient_light_energy, "fog": env.fog_light_color, "fog_d": env.fog_density}
	if moon != null:
		moon.rotation_degrees = Vector3(-52.0, 152.0, 0.0)
		moon.light_color = Color(0.62, 0.74, 1.0)
		moon.light_energy = 0.8
		_calm["moon"] = moon.light_color
		_calm["moon_e"] = moon.light_energy

func _rib_zs() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var z := ZB - 0.6
	while z > ZF - 0.1:
		out.append(z)
		z -= RIB_STEP
	return out

func _ribs() -> void:
	var one_steel := []
	var one_rust := []
	var outer := rib_path(0.25)
	var inner := rib_path(1.55)
	var ups := PackedVector3Array()
	ups.resize(outer.size())
	ups.fill(Vector3(0, 0, 1))
	MeshKit.merge(one_rust, MeshKit.sweep(outer, rect(0.42, 0.62, 0.03), ups))
	MeshKit.merge(one_rust, MeshKit.sweep(inner, rect(0.26, 0.46, 0.03), ups))
	# web: verticals and diagonals between the two chords, gusset plates at every other node
	for i in range(1, outer.size() - 1):
		beam(one_steel, outer[i], inner[i], 0.1, 0.3, Vector3(0, 0, 1))
		if i < outer.size() - 2:
			var a := outer[i] if i % 2 == 0 else inner[i]
			var b := inner[i + 1] if i % 2 == 0 else outer[i + 1]
			beam(one_steel, a, b, 0.09, 0.22, Vector3(0, 0, 1))
		if i % 4 == 0:
			var mid := (outer[i] + inner[i]) * 0.5
			var dir := (outer[i] - inner[i]).normalized()
			var xf := Transform3D(Basis(Vector3(0, 0, 1), atan2(dir.y, dir.x)), mid)
			MeshKit.merge(one_steel, MeshKit.chamfer_box(Vector3(0.9, 0.55, 0.52), 0.03, Vector3.ZERO, xf))
	# footing blocks where the rib meets the water
	for s in [-1.0, 1.0]:
		box(one_rust, Vector3(1.9, 1.5, 1.5), Vector3(s * (HW - 0.9), 0.55, 0.0), 0.12)
		box(one_steel, Vector3(1.5, 0.22, 1.2), Vector3(s * (HW - 0.9), 1.4, 0.0), 0.04)
	var m_rust := MeshKit.commit(one_rust, steel(Color(0.62, 0.45, 0.36), true))
	MeshKit.commit(one_steel, steel(Color(0.42, 0.47, 0.52)), m_rust)
	for z in _rib_zs():
		var mi := MeshInstance3D.new()
		mi.name = "Rib"
		mi.mesh = m_rust
		mi.position.z = z
		root.add_child(mi)

## Roof skin (inner face) with the long open strip, purlins and the heavy edge beams round the opening.
func _roof() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var na := 36
	var zs := _rib_zs()
	for zi in zs.size() - 1:
		var z0: float = zs[zi]
		var z1: float = zs[zi + 1]
		var zm := (z0 + z1) * 0.5
		for k in na:
			var a0 := PI * float(k) / na
			var a1 := PI * float(k + 1) / na
			var x0 := cos(a0) * (HW + 0.05)
			var x1 := cos(a1) * (HW + 0.05)
			if zm < OPEN_Z1 and zm > OPEN_Z0 and absf((x0 + x1) * 0.5) < OPEN_HALF:
				continue
			var y0 := SPRING + sin(a0) * (APEX - SPRING)
			var y1 := SPRING + sin(a1) * (APEX - SPRING)
			var q := [Vector3(x0, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y0, z1)]
			var n0 := -Vector3(cos(a0), sin(a0), 0.0)
			var n1 := -Vector3(cos(a1), sin(a1), 0.0)
			var ns := [n0, n1, n1, n0]
			var tint := 0.82 + 0.18 * rng.randf()
			for v in [0, 1, 2, 0, 2, 3]:
				st.set_normal(ns[v])
				st.set_color(Color(tint, tint, tint))
				st.set_uv(Vector2(q[v].z * 0.25, float(k + (1 if v == 1 or v == 2 else 0)) * 0.5))
				st.add_vertex(q[v])
	var mi := MeshInstance3D.new()
	mi.name = "RoofSkin"
	mi.mesh = st.commit()
	var m := steel(Color(0.3, 0.35, 0.41), true)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	mi.material_override = m
	root.add_child(mi)
	# purlins along the vault
	for k in [3, 7, 11, 15, 21, 25, 29, 33]:
		var a := PI * float(k) / na
		var p := Vector3(cos(a) * (HW - 0.35), SPRING + sin(a) * (APEX - SPRING - 0.35), 0.0)
		var up := Vector3(cos(a), sin(a), 0.0)
		if absf(p.x) < OPEN_HALF:
			beam(_steel, p + Vector3(0, 0, ZB), p + Vector3(0, 0, OPEN_Z1), 0.22, 0.3, up)
			beam(_steel, p + Vector3(0, 0, OPEN_Z0), p + Vector3(0, 0, ZF), 0.22, 0.3, up)
		else:
			beam(_steel, p + Vector3(0, 0, ZB), p + Vector3(0, 0, ZF), 0.22, 0.3, up)
	# coaming round the opening
	for s in [-1.0, 1.0]:
		var ex: float = s * OPEN_HALF
		var ey := roof_y(ex) - 0.1
		beam(_rust, Vector3(ex, ey, OPEN_Z0), Vector3(ex, ey, OPEN_Z1), 0.5, 0.7)
	for z in [OPEN_Z0, OPEN_Z1]:
		var pts := PackedVector3Array()
		for i in 13:
			var x := lerpf(-OPEN_HALF, OPEN_HALF, float(i) / 12.0)
			pts.append(Vector3(x, roof_y(x) - 0.1, z))
		var ups := PackedVector3Array()
		ups.resize(pts.size())
		ups.fill(Vector3(0, 0, 1))
		MeshKit.merge(_rust, MeshKit.sweep(pts, rect(0.7, 0.5, 0.03), ups))

func _walls() -> void:
	var zs := _rib_zs()
	for s in [-1.0, 1.0]:
		var x: float = s * (HW + 0.25)
		# plate wall in bays, each bay split into three courses with a slightly proud middle course
		for zi in zs.size() - 1:
			var zc: float = (zs[zi] + zs[zi + 1]) * 0.5
			var ln: float = absf(zs[zi] - zs[zi + 1])
			box(_dark, Vector3(0.4, 3.0, ln - 0.1), Vector3(x, 1.5, zc), 0.04)
			box(_dark, Vector3(0.5, 2.9, ln - 0.7), Vector3(x - s * 0.02, 4.5, zc), 0.05)
			box(_dark, Vector3(0.4, 3.1, ln - 0.1), Vector3(x, 7.5, zc), 0.04)
			# recessed service doors / hatches on some bays
			if zi % 3 == 1:
				box(_steel, Vector3(0.16, 2.3, 1.5), Vector3(x - s * 0.3, 8.25, zc + 1.4), 0.05)
				box(_rust, Vector3(0.1, 2.05, 1.25), Vector3(x - s * 0.37, 8.25, zc + 1.4), 0.03)
			# seam strips with bolt heads
			for y in [3.0, 6.0]:
				box(_steel, Vector3(0.1, 0.16, ln - 0.5), Vector3(x - s * 0.24, y, zc), 0.02)
				var nb := 9
				for b in nb:
					var bz := zc - ln * 0.5 + 0.6 + (ln - 1.2) * float(b) / (nb - 1)
					collar(_steel, Vector3(x - s * 0.3, y, bz), Vector3(s, 0, 0), 0.045, 0.06)
		# concrete plinth at the waterline with a sloped shoulder
		box(_conc, Vector3(1.1, 1.3, ZB - ZF), Vector3(s * (HW - 0.3), 0.45, (ZB + ZF) * 0.5), 0.18)
		box(_conc, Vector3(0.6, 0.5, ZB - ZF), Vector3(s * (HW - 0.05), 1.25, (ZB + ZF) * 0.5), 0.2)

func _catwalks() -> void:
	var y := 7.3
	var zs := _rib_zs()
	for s in [-1.0, 1.0]:
		var x0: float = s * (HW - 0.2)
		var x1: float = s * (HW - 2.0)
		box(_steel, Vector3(1.9, 0.12, ZB - ZF - 0.6), Vector3((x0 + x1) * 0.5, y, (ZB + ZF) * 0.5), 0.03)
		beam(_rust, Vector3(x1, y - 0.16, ZB - 0.3), Vector3(x1, y - 0.16, ZF + 0.3), 0.14, 0.26)
		# brackets under the deck at every rib, and a mid bracket
		var z := ZB - 0.6
		while z > ZF:
			beam(_rust, Vector3(x0, y - 1.5, z), Vector3(x1 + s * 0.15, y - 0.2, z), 0.12, 0.16, Vector3(0, 0, 1))
			beam(_rust, Vector3(x0, y - 0.25, z), Vector3(x1, y - 0.25, z), 0.12, 0.16, Vector3(0, 0, 1))
			z -= RIB_STEP * 0.5
		# railing: posts, two rails, kick plate
		z = ZB - 0.8
		while z > ZF + 0.5:
			beam(_steel, Vector3(x1, y + 0.05, z), Vector3(x1, y + 1.15, z), 0.07, 0.07, Vector3(0, 0, 1))
			z -= 2.45
		for h in [0.6, 1.15]:
			pipe(_steel, PackedVector3Array([Vector3(x1, y + h, ZB - 0.5), Vector3(x1, y + h, ZF + 0.5)]), 0.035, 6)
		box(_rust, Vector3(0.03, 0.16, ZB - ZF - 1.0), Vector3(x1, y + 0.14, (ZB + ZF) * 0.5), 0.005)
		# ladders down to the plinth on two bays
		for zi in [2, 6]:
			if zi >= zs.size():
				continue
			var lz: float = zs[zi] - RIB_STEP * 0.5
			for o in [-0.24, 0.24]:
				beam(_steel, Vector3(s * (HW - 0.12), 1.5, lz + o), Vector3(s * (HW - 0.12), y, lz + o), 0.05, 0.05, Vector3(0, 0, 1))
			var ry := 1.75
			while ry < y:
				pipe(_steel, PackedVector3Array([Vector3(s * (HW - 0.12), ry, lz - 0.24), Vector3(s * (HW - 0.12), ry, lz + 0.24)]), 0.02, 5)
				ry += 0.32

func _pipes() -> void:
	for s in [-1.0, 1.0]:
		var runs := [[2.2, 0.24, _rust, 0.62], [2.9, 0.13, _brass, 0.44], [5.3, 0.3, _rust, 0.7], [5.95, 0.09, _steel, 0.4]]
		for run in runs:
			var y: float = run[0]
			var r: float = run[1]
			var x: float = s * (HW - float(run[3]))
			var arr: Array = run[2]
			pipe(arr, PackedVector3Array([Vector3(x, y, ZB - 0.2), Vector3(x, y, ZF + 0.2)]), r, 12)
			var z := ZB - 2.0
			while z > ZF + 1.0:
				collar(_steel, Vector3(x, y, z), Vector3(0, 0, 1), r + 0.06, 0.14)
				collar(_steel, Vector3(x, y, z - 0.2), Vector3(0, 0, 1), r + 0.06, 0.05)
				# wall bracket
				beam(_steel, Vector3(x, y - r - 0.04, z + 0.5), Vector3(s * (HW + 0.05), y - r - 0.04, z + 0.5), 0.07, 0.07, Vector3(0, 0, 1))
				z -= RIB_STEP * 0.5
		# a few droppers and valve wheels on the big pipe
		for k in 5:
			var vz: float = lerpf(ZB - 6.0, ZF + 8.0, float(k) / 4.0) + float(s) * 1.3
			var bx: float = s * (HW - 0.7)
			var bend := MeshKit.smooth(PackedVector3Array([Vector3(bx, 5.3, vz), Vector3(bx - s * 0.05, 4.6, vz), Vector3(bx - s * 0.02, 3.6, vz + 0.15), Vector3(bx + s * 0.06, 2.2, vz + 0.2)]), 5)
			pipe(_brass, bend, 0.07, 8)
			var wheel := PackedVector3Array()
			for i in 13:
				var a := TAU * float(i) / 12.0
				wheel.append(Vector3(bx - s * 0.42, 5.3 + sin(a) * 0.24, vz + 1.0 + cos(a) * 0.24))
			pipe(_brass, wheel, 0.025, 6)
			pipe(_steel, PackedVector3Array([Vector3(bx, 5.3, vz + 1.0), Vector3(bx - s * 0.44, 5.3, vz + 1.0)]), 0.035, 6)
			for a2 in [0.0, PI * 0.5]:
				pipe(_brass, PackedVector3Array([Vector3(bx - s * 0.42, 5.3 - sin(a2) * 0.24, vz + 1.0 - cos(a2) * 0.24), Vector3(bx - s * 0.42, 5.3 + sin(a2) * 0.24, vz + 1.0 + cos(a2) * 0.24)]), 0.018, 5)

## Two truss bridges across the hangar under the vault.
func _bridges() -> void:
	for z in [-17.0, -46.4]:
		var y := 11.2
		var half := HW - 2.6
		for o in [-0.95, 0.95]:
			beam(_rust, Vector3(-half - 2.0, y, z + o), Vector3(half + 2.0, y, z + o), 0.26, 0.36)
			beam(_rust, Vector3(-half, y + 2.1, z + o), Vector3(half, y + 2.1, z + o), 0.22, 0.3)
			var n := 14
			for i in n + 1:
				var x := lerpf(-half, half, float(i) / n)
				beam(_steel, Vector3(x, y, z + o), Vector3(x, y + 2.1, z + o), 0.1, 0.16, Vector3(0, 0, 1))
				if i < n:
					var x2 := lerpf(-half, half, float(i + 1) / n)
					if i % 2 == 0:
						beam(_steel, Vector3(x, y, z + o), Vector3(x2, y + 2.1, z + o), 0.08, 0.14, Vector3(0, 0, 1))
					else:
						beam(_steel, Vector3(x, y + 2.1, z + o), Vector3(x2, y, z + o), 0.08, 0.14, Vector3(0, 0, 1))
			# sloped end struts down to the wall
			for s in [-1.0, 1.0]:
				beam(_rust, Vector3(s * half, y + 2.1, z + o), Vector3(s * (half + 2.0), y, z + o), 0.2, 0.26, Vector3(0, 0, 1))
		# deck and cross ties
		box(_steel, Vector3(half * 2.0 + 3.6, 0.08, 1.7), Vector3(0.0, y + 0.2, z), 0.02)
		var n2 := 14
		for i in n2 + 1:
			var x := lerpf(-half, half, float(i) / n2)
			beam(_steel, Vector3(x, y - 0.05, z - 0.95), Vector3(x, y - 0.05, z + 0.95), 0.1, 0.14)
			beam(_steel, Vector3(x, y + 2.1, z - 0.95), Vector3(x, y + 2.1, z + 0.95), 0.08, 0.1)
		# hanging work lamps under the bridge
		for hx in [-8.0, 0.0, 8.0]:
			pipe(_dark, PackedVector3Array([Vector3(hx, y - 0.1, z), Vector3(hx, y - 1.1, z)]), 0.02, 5)
			var prof := [Vector2(0.03, 0.0), Vector2(0.05, -0.08), Vector2(0.2, -0.22), Vector2(0.23, -0.3)]
			lathe_into(_dark, prof, 10, Transform3D(Basis.IDENTITY, Vector3(hx, y - 1.1, z)))
			_lamp_bulb(Vector3(hx, y - 1.42, z), AMBER if hx != 0.0 else CYAN, 0.9, 9.0, true)

static func lathe_into(into: Array, prof: Array, sides: int, xf: Transform3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := prof.size()
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		for i in n - 1:
			var p0: Vector2 = prof[i]
			var p1: Vector2 = prof[i + 1]
			var q := [Vector3(cos(a0) * p0.x, p0.y, sin(a0) * p0.x), Vector3(cos(a1) * p0.x, p0.y, sin(a1) * p0.x),
				Vector3(cos(a1) * p1.x, p1.y, sin(a1) * p1.x), Vector3(cos(a0) * p1.x, p1.y, sin(a0) * p1.x)]
			for v in [0, 1, 2, 0, 2, 3]:
				st.set_uv(Vector2(float(k) / sides, float(i) / n))
				st.set_color(Color(1, 1, 1))
				st.add_vertex(xf * (q[v] as Vector3))
	st.generate_normals()
	MeshKit.merge(into, st.commit_to_arrays())

## Wall of column strips from y0(x) to the vault, facing `face` (+1 looks toward +z).
func _end_wall(z: float, face: float, arches: bool, into: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 0.4
	var x := -HW
	while x < HW - 0.001:
		var xa := x
		var xb := minf(x + step, HW)
		var q := [Vector3(xa, _arch_y(xa) if arches else 0.0, z), Vector3(xb, _arch_y(xb) if arches else 0.0, z),
			Vector3(xb, roof_y(xb) + 0.3, z), Vector3(xa, roof_y(xa) + 0.3, z)]
		var order := [0, 1, 2, 0, 2, 3] if face < 0.0 else [0, 2, 1, 0, 3, 2]
		for v in order:
			st.set_normal(Vector3(0, 0, face))
			st.set_uv(Vector2(q[v].x, q[v].y) * 0.3)
			st.set_color(Color(1, 1, 1))
			st.add_vertex(q[v])
		x += step
	MeshKit.merge(into, st.commit_to_arrays())

## Underside of the tunnel openings at x (0 where the wall is solid).
func _arch_y(x: float) -> float:
	var d := absf(absf(x) - ARCH_X)
	if d >= ARCH_HALF:
		return 0.0
	return ARCH_LEG + sqrt(maxf(ARCH_HALF * ARCH_HALF - d * d, 0.0))

func _arch_path(cx: float, z: float, grow: float = 0.0) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var r := ARCH_HALF + grow
	pts.append(Vector3(cx - r, 0.0, z))
	var n := 20
	for i in n + 1:
		var a := PI - PI * float(i) / n
		pts.append(Vector3(cx + cos(a) * r, ARCH_LEG + sin(a) * r, z))
	pts.append(Vector3(cx + r, 0.0, z))
	return pts

func _far_wall() -> void:
	var wall := []
	_end_wall(ZF, 1.0, true, wall)
	var wm := Mats.concrete()
	wm.albedo_color = Color(0.5, 0.55, 0.6)
	_mi("FarWall", wall, wm, false)
	for s in [-1.0, 1.0]:
		var cx: float = s * ARCH_X
		# heavy riveted arch frames, two steps deep
		var path := _arch_path(cx, ZF + 0.25, 0.25)
		var ups := PackedVector3Array()
		ups.resize(path.size())
		ups.fill(Vector3(0, 0, 1))
		MeshKit.merge(_rust, MeshKit.sweep(path, rect(0.7, 0.7, 0.05), ups))
		var path2 := _arch_path(cx, ZF + 0.6, 0.75)
		MeshKit.merge(_steel, MeshKit.sweep(path2, rect(0.35, 0.3, 0.03), ups))
		for i in range(1, path.size() - 1, 2):
			collar(_steel, path[i] + Vector3(0, 0, 0.36), Vector3(0, 0, 1), 0.07, 0.06)
		# tunnel barrel going away behind the wall (inner face), with a rail bed just under the water
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var ring := _arch_path(cx, 0.0)
		var depth := 26.0
		var segs := 6
		for j in segs:
			var z0 := ZF - depth * float(j) / segs
			var z1 := ZF - depth * float(j + 1) / segs
			for i in ring.size() - 1:
				var q := [ring[i] + Vector3(0, 0, z0), ring[i + 1] + Vector3(0, 0, z0), ring[i + 1] + Vector3(0, 0, z1), ring[i] + Vector3(0, 0, z1)]
				var cc := 1.0 - float(j) / segs * 0.75
				for v in [0, 2, 1, 0, 3, 2]:
					st.set_color(Color(cc, cc, cc))
					st.set_uv(Vector2(float(i) * 0.5, q[v].z * 0.25))
					st.add_vertex(q[v])
		st.generate_normals()
		var tm := Mats.concrete()
		tm.albedo_color = Color(0.2, 0.24, 0.28)
		tm.vertex_color_use_as_albedo = true
		tm.cull_mode = BaseMaterial3D.CULL_DISABLED
		var tmi := MeshInstance3D.new()
		tmi.name = "TunnelBarrel"
		tmi.mesh = st.commit()
		tmi.material_override = tm
		root.add_child(tmi)
		# ribs inside the tunnel and a string of dim lamps fading into the fog
		for j in range(1, 5):
			var rz := ZF - 5.0 * j
			var rp := _arch_path(cx, rz, -0.12)
			MeshKit.merge(_dark, MeshKit.sweep(rp, rect(0.3, 0.4, 0.03), ups))
			_lamp_bulb(Vector3(cx, ARCH_LEG + ARCH_HALF - 0.6, rz + 0.3), CYAN if j % 2 == 0 else AMBER, 0.5 / j, 6.0, j == 1)
		# fog cards: soft blue sheets stacked into the tunnel
		for j in 5:
			var fq := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(ARCH_HALF * 2.0 + 1.0, ARCH_LEG + ARCH_HALF + 1.0)
			fq.mesh = qm
			fq.position = Vector3(cx, (ARCH_LEG + ARCH_HALF) * 0.5, ZF - 1.5 - 4.5 * j)
			var fm := StandardMaterial3D.new()
			fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			fm.albedo_color = Color(0.32, 0.5, 0.66, 0.2 + 0.1 * j)
			fm.albedo_texture = _fog_tex()
			fm.cull_mode = BaseMaterial3D.CULL_DISABLED
			fm.disable_receive_shadows = true
			fq.material_override = fm
			fq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(fq)
		# signal gantry over each arch
		box(_rust, Vector3(ARCH_HALF * 2.0 + 2.4, 0.5, 0.5), Vector3(cx, ARCH_LEG + ARCH_HALF + 1.5, ZF + 0.55), 0.05)
		for k in 3:
			var lx := cx + (k - 1) * 2.4
			box(_dark, Vector3(0.5, 0.36, 0.3), Vector3(lx, ARCH_LEG + ARCH_HALF + 1.05, ZF + 0.75), 0.05)
			_lamp_bulb(Vector3(lx, ARCH_LEG + ARCH_HALF + 1.05, ZF + 0.95), AMBER, 0.7 if k == 1 else 0.0, 8.0, false)
	# centre pier (the EXIT stands in front of it) and a low landing slab
	box(_conc, Vector3(6.4, 12.0, 1.4), Vector3(0.0, 6.0, ZF + 0.7), 0.2)
	box(_rust, Vector3(6.9, 0.5, 1.7), Vector3(0.0, 11.9, ZF + 0.75), 0.06)
	box(_conc, Vector3(8.6, 0.5, 9.0), Vector3(0.0, -0.2, ZF + 4.5), 0.12)
	for s in [-1.0, 1.0]:
		for k in 4:
			beam(_steel, Vector3(s * 4.1, 0.05, ZF + 1.2 + k * 2.4), Vector3(s * 4.1, 0.95, ZF + 1.2 + k * 2.4), 0.09, 0.09, Vector3(0, 0, 1))
		pipe(_steel, PackedVector3Array([Vector3(s * 4.1, 0.95, ZF + 1.0), Vector3(s * 4.1, 0.95, ZF + 8.6)]), 0.04, 6)

var _fog_texture: GradientTexture2D
func _fog_tex() -> GradientTexture2D:
	if _fog_texture == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_fog_texture = GradientTexture2D.new()
		_fog_texture.gradient = g
		_fog_texture.fill = GradientTexture2D.FILL_RADIAL
		_fog_texture.fill_from = Vector2(0.5, 0.62)
		_fog_texture.fill_to = Vector2(0.5, 0.0)
		_fog_texture.width = 64
		_fog_texture.height = 64
	return _fog_texture

func _back_wall() -> void:
	var wall := []
	_end_wall(ZB, -1.0, false, wall)
	var wm := Mats.concrete()
	wm.albedo_color = Color(0.3, 0.34, 0.38)
	_mi("BackWall", wall, wm, false)
	# a sealed freight door behind the dock, with stiffeners
	box(_rust, Vector3(9.0, 7.5, 0.4), Vector3(0.0, 4.2, ZB - 0.25), 0.08)
	for k in 6:
		box(_steel, Vector3(0.22, 7.2, 0.2), Vector3(-3.75 + k * 1.5, 4.2, ZB - 0.5), 0.03)
	box(_steel, Vector3(9.6, 0.5, 0.6), Vector3(0.0, 8.1, ZB - 0.3), 0.06)
	for s in [-1.0, 1.0]:
		box(_steel, Vector3(0.5, 8.0, 0.6), Vector3(s * 4.8, 4.2, ZB - 0.3), 0.06)

## Grassy bank along the back wall that the dock starts from.
func _bank() -> void:
	var arr := MeshKit.boulder(771, Vector3(HW + 1.0, 0.85, 3.4), 3, 0.16, 0.2)
	MeshKit.merge(_rock, arr, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.12, ZB - 2.2)))
	for i in 16:
		var x := rng.randf_range(-HW + 1.0, HW - 1.0)
		if absf(x) < 3.4:
			continue
		var r := rng.randf_range(0.4, 1.1)
		MeshKit.merge(_rock, MeshKit.boulder(800 + i, Vector3(r, r * 0.7, r * 0.9), 2, 0.3, 0.3),
			Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(x, 0.1, BANK_Z + rng.randf_range(-0.6, 0.5))))
	_solid_box(Vector3(0.0, BANK_Y * 0.5 - 0.2, (ZB + BANK_Z) * 0.5), Vector3(HW * 2.0, BANK_Y + 0.4, ZB - BANK_Z))

func _islands() -> void:
	var spots := [[Vector3(-10.5, 0.0, -13.0), 3.3], [Vector3(11.0, 0.0, -33.0), 3.9], [Vector3(-8.0, 0.0, -55.0), 3.0]]
	for si in spots.size():
		var c: Vector3 = spots[si][0]
		var r: float = spots[si][1]
		islands.append([c, r])
		MeshKit.merge(_rock, MeshKit.boulder(900 + si, Vector3(r * 0.95, 1.0, r * 0.85), 3, 0.2, 0.25), Transform3D(Basis(Vector3.UP, rng.randf() * TAU), c + Vector3(0, 0.25, 0)))
		for i in 9:
			var a := TAU * float(i) / 9.0 + rng.randf_range(-0.3, 0.3)
			var d := r * rng.randf_range(0.7, 1.05)
			var br := rng.randf_range(0.45, 1.05)
			MeshKit.merge(_rock, MeshKit.boulder(950 + si * 20 + i, Vector3(br, br * rng.randf_range(0.6, 1.0), br * rng.randf_range(0.7, 1.1)), 2, 0.32, 0.3),
				Transform3D(Basis(Vector3.UP, rng.randf() * TAU), c + Vector3(cos(a) * d, 0.12, sin(a) * d)))
		_solid_cyl(c + Vector3(0, -0.2, 0), r * 0.88, 1.5)

func _commit_all() -> void:
	_mi("HangarRust", _rust, steel(Color(0.64, 0.46, 0.37), true))
	_mi("HangarSteel", _steel, steel(Color(0.45, 0.5, 0.55)))
	var dm := steel(Color(0.27, 0.31, 0.36), true)
	_mi("HangarPlates", _dark, dm)
	var cm := Mats.concrete()
	cm.albedo_color = Color(0.4, 0.43, 0.44)
	_mi("HangarConcrete", _conc, cm)
	var bm := steel(Color(0.9, 0.64, 0.3), false, 0.5)
	bm.roughness = 0.42
	_mi("HangarBrass", _brass, bm)
	_mi("HangarRock", _rock, Mats.rock(1.5))

# ---------------------------------------------------------------- lights

func _lamp_bulb(p: Vector3, col: Color, energy: float, rng_m: float, with_light: bool) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	sm.radial_segments = 10
	sm.rings = 5
	mi.mesh = sm
	mi.material_override = Mats.neon(col, 4.0 if energy > 0.0 else 0.6)
	mi.position = p
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	if with_light and energy > 0.0:
		var l := OmniLight3D.new()
		l.position = p
		l.light_color = col
		l.light_energy = energy
		l.omni_range = rng_m
		l.shadow_enabled = false
		root.add_child(l)
		wall_lights.append(l)
		wall_light_base.append(energy)

## Small caged wall lamps in cyan, amber and magenta: one under the catwalk in every bay, a second low row every other bay.
func _wall_lamps() -> void:
	var cage := []
	var cols := [CYAN, AMBER, AMBER, MAGENTA, CYAN, AMBER]
	var zs := _rib_zs()
	var idx := 0
	for zi in zs.size() - 1:
		var zc: float = (zs[zi] + zs[zi + 1]) * 0.5
		for s in [-1.0, 1.0]:
			var col: Color = cols[idx % cols.size()]
			idx += 1
			var p := Vector3(s * (HW - 0.32), 6.35, zc + s * 1.1)
			box(cage, Vector3(0.24, 0.3, 0.72), p + Vector3(s * 0.1, 0.0, 0.0), 0.04)
			for k in 4:
				pipe(cage, PackedVector3Array([p + Vector3(-s * 0.2, -0.14, -0.3 + k * 0.2), p + Vector3(-s * 0.2, 0.14, -0.3 + k * 0.2)]), 0.012, 4)
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.1, 0.16, 0.56)
			bar.mesh = bm
			bar.position = p + Vector3(-s * 0.08, 0.0, 0.0)
			bar.material_override = Mats.neon(col, 3.2)
			bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(bar)
			if (zi + (0 if s < 0.0 else 1)) % 2 == 0:
				var l := OmniLight3D.new()
				l.position = p + Vector3(-s * 0.7, -0.3, 0.0)
				l.light_color = col
				l.light_energy = 1.9
				l.omni_range = 12.0
				l.omni_attenuation = 1.4
				l.shadow_enabled = false
				root.add_child(l)
				wall_lights.append(l)
				wall_light_base.append(1.9)
			if zi % 2 == 1:
				var p2 := Vector3(s * (HW - 0.25), 3.6, zc - s * 2.0)
				var dot := MeshInstance3D.new()
				var dm := BoxMesh.new()
				dm.size = Vector3(0.08, 0.1, 0.3)
				dot.mesh = dm
				dot.position = p2
				dot.material_override = Mats.neon(cols[(idx + 2) % cols.size()], 2.4)
				dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(dot)
	_mi("LampCages", cage, steel(Color(0.2, 0.22, 0.25)), false)
	# storm lights: off until the eruption, then they wash the vault in cyan and magenta
	for k in 4:
		var l := OmniLight3D.new()
		l.position = Vector3(-9.0 if k % 2 == 0 else 9.0, 10.0, -8.0 - 16.0 * k)
		l.light_color = CYAN if k % 2 == 0 else MAGENTA
		l.light_energy = 0.0
		l.omni_range = 30.0
		l.shadow_enabled = false
		root.add_child(l)
		storm_lights.append(l)

# ---------------------------------------------------------------- water, mist, plants

func _dist_to_solid(x: float, z: float) -> float:
	var d := minf(HW - 0.85 - absf(x), BANK_Z - 0.3 - z)
	# far wall, open at the tunnels
	if absf(absf(x) - ARCH_X) >= ARCH_HALF:
		d = minf(d, z - ZF)
	# exit landing
	d = minf(d, maxf(absf(x) - 4.3, z - (ZF + 9.0)))
	# dock (kept in step with flooded_hangar_dock_mood.gd's default deck: 4.6 m wide, BANK_Z down to z = 7.4)
	d = minf(d, maxf(absf(x) - 2.3, maxf(7.4 - z, z - BANK_Z)))
	for isl in islands:
		var c: Vector3 = isl[0]
		d = minf(d, Vector2(x - c.x, z - c.z).length() - float(isl[1]))
	return d

func _water() -> void:
	var x0 := -HW - 1.0
	var z0 := ZF - 28.0
	var w := HW * 2.0 + 2.0
	var dp := (ZB - z0)
	var iw := 160
	var ih := 420
	var img := Image.create(iw, ih, false, Image.FORMAT_L8)
	for py in ih:
		var z := z0 + dp * (float(py) + 0.5) / ih
		for px in iw:
			var x := x0 + w * (float(px) + 0.5) / iw
			var d := _dist_to_solid(x, z)
			var v := clampf(1.0 - d / 1.5, 0.0, 1.0)
			img.set_pixel(px, py, Color(v, v, v))
	var mask := ImageTexture.create_from_image(img)
	water_mat = ShaderMaterial.new()
	water_mat.shader = load(SH + "hangar_water.gdshader")
	water_mat.set_shader_parameter("noise_tex", Mats.tex("foam.png"))
	water_mat.set_shader_parameter("shore_mask", mask)
	water_mat.set_shader_parameter("area", Vector4(x0, z0, w, dp))
	var mi := MeshInstance3D.new()
	mi.name = "Water"
	var pm := PlaneMesh.new()
	pm.size = Vector2(w, dp)
	pm.subdivide_width = 40
	pm.subdivide_depth = 110
	mi.mesh = pm
	mi.material_override = water_mat
	mi.position = Vector3(x0 + w * 0.5, -0.03, z0 + dp * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	# dark bed under the surface so nothing shows through at glancing angles
	var bed := MeshInstance3D.new()
	var bm := PlaneMesh.new()
	bm.size = Vector2(w, dp)
	bed.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.01, 0.03, 0.045)
	bmat.roughness = 1.0
	bed.material_override = bmat
	bed.position = mi.position + Vector3(0, -1.3, 0)
	root.add_child(bed)
	# the walk plane at the waterline (or a wading depth below it when water_walk is off)
	var top := 0.0 if water_walk else -0.85
	_solid_box(Vector3(0.0, top - 0.5, (ZB + ZF) * 0.5), Vector3(HW * 2.0 + 4.0, 1.0, ZB - ZF + 4.0))

func _mist() -> void:
	var heights := [0.22, 0.62, 1.15]
	for k in heights.size():
		var m := ShaderMaterial.new()
		m.shader = load(SH + "hangar_mist.gdshader")
		m.set_shader_parameter("noise_tex", Mats.tex("foam.png"))
		m.set_shader_parameter("density", [0.3, 0.26, 0.2][k])
		m.set_shader_parameter("speed", 0.009 + 0.006 * k)
		m.render_priority = 2 + k
		var mi := MeshInstance3D.new()
		mi.name = "Mist%d" % k
		var pm := PlaneMesh.new()
		pm.size = Vector2(HW * 2.0, ZB - ZF + 30.0)
		mi.mesh = pm
		mi.material_override = m
		mi.position = Vector3(0.0, heights[k], (ZB + ZF) * 0.5 - 15.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		mist_mats.append(m)

func tree_mesh(nm: String) -> ArrayMesh:
	if _tree_cache.has(nm):
		return _tree_cache[nm]
	var path := TREE_DIR + nm + ".fbx"
	var out: ArrayMesh = null
	if ResourceLoader.exists(path):
		var ps := load(path) as PackedScene
		if ps != null:
			var inst := ps.instantiate()
			var found := _find_mesh(inst, Transform3D.IDENTITY)
			inst.free()
			if not found.is_empty():
				var src: Mesh = found[0]
				out = ArrayMesh.new()
				for s in src.get_surface_count():
					var sname: String = (src as ArrayMesh).surface_get_name(s) if src is ArrayMesh else ""
					var om := src.surface_get_material(s)
					var tag: String = sname + (om.resource_name if om != null else "")
					var arr := MeshKit.merge([], src.surface_get_arrays(s), found[1])
					var mat: Material = Mats.tree_bark(false) if tag.contains("Bark") else Mats.leaf_card("Pine_Leaves.png", Color(0.62, 0.8, 0.7))
					MeshKit.commit(arr, mat, out)
	_tree_cache[nm] = out
	return out

func _find_mesh(n: Node, xf: Transform3D) -> Array:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return [(n as MeshInstance3D).mesh, t]
	for c in n.get_children():
		var r := _find_mesh(c, t)
		if not r.is_empty():
			return r
	return []

func _blade_tuft(st: SurfaceTool, at: Vector3, blades: int, h: float, wide: float, col_a: Color, col_b: Color) -> void:
	for b in blades:
		var a := rng.randf() * TAU
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var base := at + dir * rng.randf_range(0.0, 0.16)
		var hh := h * rng.randf_range(0.6, 1.2)
		var lean := rng.randf_range(0.08, 0.4)
		var pts: Array[Vector3] = []
		for k in 5:
			var t := float(k) / 4.0
			pts.append(base + dir * hh * lean * t * t + Vector3(0, hh * t, 0))
		var c := col_a.lerp(col_b, rng.randf())
		for k in 4:
			var t0 := float(k) / 4.0
			var t1 := float(k + 1) / 4.0
			var w0 := wide * (1.0 - t0 * 0.85)
			var w1 := wide * (1.0 - t1 * 0.85)
			var q := [pts[k] - side * w0, pts[k] + side * w0, pts[k + 1] + side * w1, pts[k + 1] - side * w1]
			var aa := [t0, t0, t1, t1]
			for v in [0, 1, 2, 0, 2, 3]:
				var cc: Color = c * (0.7 + 0.4 * float(aa[v]))
				cc.a = aa[v]
				st.set_color(cc)
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(0.0 if v == 0 or v == 3 else 1.0, aa[v]))
				st.add_vertex(q[v])

func _flora() -> void:
	# pines on the islands and at the ends of the bank
	var pine_spots: Array = []
	for isl in islands:
		var c: Vector3 = isl[0]
		var r: float = isl[1]
		var n := 3 if r > 3.2 else 2
		for i in n:
			var a := rng.randf() * TAU
			pine_spots.append([c + Vector3(cos(a) * r * 0.35, 0.95, sin(a) * r * 0.35), rng.randf_range(1.15, 1.75)])
	for x in [-16.0, -13.2, -10.6, 12.4, 15.8]:
		pine_spots.append([Vector3(x + rng.randf_range(-0.4, 0.4), 0.6, ZB - 1.6 + rng.randf_range(-0.5, 0.6)), rng.randf_range(1.2, 1.9)])
	var names := ["Pine_1", "Pine_2", "Pine_3", "Pine_4", "Pine_5"]
	for i in pine_spots.size():
		var m := tree_mesh(names[i % names.size()])
		if m == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Pine"
		mi.mesh = m
		var sc: float = pine_spots[i][1]
		mi.transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), pine_spots[i][0])
		root.add_child(mi)
	# grass on the islands and bank, reeds and cattails at every waterline
	var grass := SurfaceTool.new()
	grass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var reed := SurfaceTool.new()
	reed.begin(Mesh.PRIMITIVE_TRIANGLES)
	var heads := []
	var stalks := []
	var reed_spots: Array[Vector3] = []
	for isl in islands:
		var c: Vector3 = isl[0]
		var r: float = isl[1]
		for i in 26:
			var a := rng.randf() * TAU
			var d := r * sqrt(rng.randf()) * 0.8
			_blade_tuft(grass, c + Vector3(cos(a) * d, 0.75 + (1.0 - d / r) * 0.35, sin(a) * d), 9, 0.5, 0.03, Color(0.2, 0.36, 0.16), Color(0.36, 0.48, 0.22))
		for i in 7:
			var a := rng.randf() * TAU
			reed_spots.append(c + Vector3(cos(a) * (r + 0.35), 0.0, sin(a) * (r + 0.35)))
	for i in 70:
		var x := rng.randf_range(-HW + 1.2, HW - 1.2)
		if absf(x) < 2.6:
			continue
		_blade_tuft(grass, Vector3(x, 0.78 + rng.randf_range(-0.1, 0.12), rng.randf_range(BANK_Z + 0.4, ZB - 0.5)), 10, 0.55, 0.03, Color(0.2, 0.36, 0.16), Color(0.38, 0.5, 0.22))
	for i in 22:
		var x := rng.randf_range(-HW + 1.6, HW - 1.6)
		if absf(x) < 3.0:
			continue
		reed_spots.append(Vector3(x, 0.0, BANK_Z - rng.randf_range(0.2, 1.3)))
	for s in [-1.0, 1.0]:
		for i in 9:
			reed_spots.append(Vector3(s * (HW - 1.3 - rng.randf() * 0.7), 0.0, rng.randf_range(ZF + 12.0, BANK_Z - 2.0)))
		for i in 3:
			reed_spots.append(Vector3(s * (2.9 + rng.randf() * 0.8), 0.0, rng.randf_range(8.0, BANK_Z - 1.0)))
	for p in reed_spots:
		_blade_tuft(reed, p, 12, 1.35, 0.028, Color(0.22, 0.34, 0.16), Color(0.4, 0.46, 0.22))
		for k in rng.randi_range(1, 3):
			var b := p + Vector3(rng.randf_range(-0.2, 0.2), 0.0, rng.randf_range(-0.2, 0.2))
			var h := rng.randf_range(1.3, 1.95)
			var lean := Vector3(rng.randf_range(-0.12, 0.12), 0.0, rng.randf_range(-0.12, 0.12))
			var top := b + Vector3(0, h, 0) + lean
			pipe(stalks, PackedVector3Array([b + Vector3(0, -0.1, 0), b + Vector3(0, h * 0.5, 0) + lean * 0.3, top]), 0.012, 5)
			var up := (top - (b + Vector3(0, h * 0.5, 0) + lean * 0.3)).normalized()
			MeshKit.merge(heads, MeshKit.tube(PackedVector3Array([top - up * 0.3, top - up * 0.27, top - up * 0.05, top - up * 0.02]), 0.012, 0.012, 7))
			pipe(heads, PackedVector3Array([top - up * 0.28, top - up * 0.04]), 0.036, 7)
			pipe(stalks, PackedVector3Array([top - up * 0.03, top + up * 0.14]), 0.006, 4)
	var gmi := MeshInstance3D.new()
	gmi.name = "Grass"
	gmi.mesh = grass.commit()
	gmi.material_override = Mats.plant(0.0, Color.BLACK, 0.8)
	gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(gmi)
	var rmi := MeshInstance3D.new()
	rmi.name = "Reeds"
	rmi.mesh = reed.commit()
	rmi.material_override = Mats.plant(0.0, Color.BLACK, 0.6)
	rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(rmi)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.3, 0.38, 0.18)
	sm.roughness = 0.9
	_mi("CattailStalks", stalks, sm, false)
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.3, 0.17, 0.08)
	hm.roughness = 1.0
	_mi("CattailHeads", heads, hm, false)
	_lily_pads()

func _lily_pads() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var petals := SurfaceTool.new()
	petals.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centres: Array[Vector3] = [Vector3(5.5, 0, 11.0), Vector3(8.5, 0, 15.5), Vector3(-6.0, 0, 13.0), Vector3(-13.0, 0, 2.0), Vector3(14.0, 0, -6.0),
		Vector3(-7.0, 0, -17.5), Vector3(14.5, 0, -30.0), Vector3(-12.0, 0, -40.0), Vector3(6.0, 0, -52.0), Vector3(-11.0, 0, -58.0)]
	var has_petals := false
	for ci in centres.size():
		var c := centres[ci]
		for k in rng.randi_range(4, 8):
			var a := rng.randf() * TAU
			var d := sqrt(rng.randf()) * 2.4
			var p := c + Vector3(cos(a) * d, -0.012, sin(a) * d)
			if _dist_to_solid(p.x, p.z) < 0.4:
				continue
			var r := rng.randf_range(0.22, 0.46)
			var notch := rng.randf() * TAU
			var seg := 16
			var col := Color(0.16, 0.36, 0.2).lerp(Color(0.3, 0.46, 0.2), rng.randf())
			col.a = 0.05
			for j in seg:
				var a0 := notch + 0.22 + (TAU - 0.44) * j / seg
				var a1 := notch + 0.22 + (TAU - 0.44) * (j + 1) / seg
				var rim := 0.012
				var q := [p + Vector3(0, 0.006, 0), p + Vector3(cos(a0) * r, rim, sin(a0) * r), p + Vector3(cos(a1) * r, rim, sin(a1) * r)]
				for v in [0, 2, 1]:
					st.set_color(col * (1.0 if v == 0 else 0.8))
					st.set_normal(Vector3.UP)
					st.set_uv(Vector2(0.5, 0.0 if v == 0 else 1.0))
					st.add_vertex(q[v])
			# a water lily on some pads: two rings of pale petals
			if rng.randf() < 0.22:
				has_petals = true
				for ring in 2:
					var np := 8 if ring == 0 else 6
					for j in np:
						var pa := TAU * float(j) / np + ring * 0.4
						var out := Vector3(cos(pa), 0.0, sin(pa))
						var side := Vector3(-out.z, 0.0, out.x)
						var len := 0.16 - ring * 0.05
						var lift := 0.06 + ring * 0.09
						var b0 := p + Vector3(0, 0.03, 0) + out * 0.03
						var tip := b0 + out * len + Vector3(0, lift, 0)
						var mid := b0 + out * len * 0.5 + Vector3(0, lift * 0.35, 0)
						var tri := [b0, mid + side * 0.045, tip, b0, tip, mid - side * 0.045]
						for v in tri:
							petals.set_color(Color(0.95, 0.9, 0.96) if ring == 0 else Color(1.0, 0.82, 0.9))
							petals.set_normal(Vector3.UP)
							petals.set_uv(Vector2.ZERO)
							petals.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.name = "LilyPads"
	mi.mesh = st.commit()
	mi.material_override = Mats.plant(0.0, Color.BLACK, 0.04)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	if has_petals:
		var pmi := MeshInstance3D.new()
		pmi.name = "WaterLilies"
		pmi.mesh = petals.commit()
		var pm := StandardMaterial3D.new()
		pm.vertex_color_use_as_albedo = true
		pm.cull_mode = BaseMaterial3D.CULL_DISABLED
		pm.emission_enabled = true
		pm.emission = Color(0.5, 0.45, 0.6)
		pm.emission_energy_multiplier = 0.25
		pmi.material_override = pm
		pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(pmi)

## Soft barrier just inside the walls, the far wall and the tunnel mouths.
func _bounds() -> void:
	for s in [-1.0, 1.0]:
		_solid_box(Vector3(s * (HW - 0.2), 6.0, (ZB + ZF) * 0.5), Vector3(1.4, 12.0, ZB - ZF))
	_solid_box(Vector3(0.0, 6.0, ZF - 0.2), Vector3(HW * 2.0, 12.0, 1.4))
	_solid_box(Vector3(0.0, 6.0, ZB + 0.3), Vector3(HW * 2.0, 12.0, 1.0))

# ---------------------------------------------------------------- mood

## 0 = calm moonlit night, 1 = full storm (cyan / magenta).
func set_storm(v: float) -> void:
	v = clampf(v, 0.0, 1.0)
	if sky_mat != null:
		sky_mat.set_shader_parameter("storm", v)
	if water_mat != null:
		water_mat.set_shader_parameter("storm", v)
		water_mat.set_shader_parameter("calm", 1.0 - v * 0.8)
	for m in mist_mats:
		m.set_shader_parameter("storm", v)
	if env != null and not _calm.is_empty():
		env.ambient_light_color = (_calm["ambient"] as Color).lerp(Color(0.2, 0.42, 0.55), v)
		env.ambient_light_energy = lerpf(float(_calm["ambient_e"]), 1.05, v)
		env.fog_light_color = (_calm["fog"] as Color).lerp(Color(0.1, 0.22, 0.3), v)
		env.fog_density = lerpf(float(_calm["fog_d"]), 0.016, v)
	if moon != null and _calm.has("moon"):
		moon.light_color = (_calm["moon"] as Color).lerp(Color(0.5, 0.85, 1.0), v)
		moon.light_energy = lerpf(float(_calm["moon_e"]), 0.75, v)
	for i in storm_lights.size():
		storm_lights[i].light_energy = v * 1.6

## Per-frame storm flicker (0..1 pulse) on top of set_storm.
func storm_pulse(v: float, t: float) -> void:
	for i in storm_lights.size():
		storm_lights[i].light_energy = v * (1.3 + 0.7 * sin(t * (1.7 + i * 0.6) + i * 2.1))

func set_underglow(at: Vector3, strength: float, radius: float = 5.0) -> void:
	if water_mat != null:
		water_mat.set_shader_parameter("glow_pos", at)
		water_mat.set_shader_parameter("glow_strength", strength)
		water_mat.set_shader_parameter("glow_radius", radius)

## Pushes a point out of the islands (the boss and the wildlife use it).
func clear_of_islands(p: Vector3, pad: float) -> Vector3:
	for isl in islands:
		var c: Vector3 = isl[0]
		var r: float = float(isl[1]) + pad
		var d := Vector2(p.x - c.x, p.z - c.z)
		if d.length() < r:
			d = (d.normalized() if d.length() > 0.001 else Vector2(1, 0)) * r
			p.x = c.x + d.x
			p.z = c.z + d.y
	return p
