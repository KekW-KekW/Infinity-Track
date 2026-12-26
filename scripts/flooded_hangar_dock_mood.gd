extends Node3D
## Flooded-hangar dock mood: a weathered wooden fishing dock with rope-wrapped posts, a gangplank down to the water, a stool,
## a tackle box, a landing net, a warm flickering lantern and a fishing rod on a stand. Built in code from swept / chamfered
## meshes with the Biodome timber and steel materials; the stool is the project's own furniture model.
##
## The Fishing Car (fishing_car_1) always builds one. Other water / biodome style cars can opt in later:
##     const DockMood := preload("res://scripts/flooded_hangar_dock_mood.gd")
##     DockMood.attach_if_enabled(self, Transform3D(Basis.IDENTITY, shore_point))
## which does nothing while flooded_hangar_variant_enabled is false (the default). No existing car calls it.
##
## Local frame: the origin is the shore end of the deck at water level; the deck runs toward -Z.

const MeshKit := preload("res://scripts/biodome_mesh.gd")
const Mats := preload("res://scripts/biodome_materials.gd")
const Hangar := preload("res://scripts/fishing_hangar_builder.gd")
const STOOL := "res://assets/furniture/Stool.fbx"

## Opt-in switch for other cars (see attach_if_enabled). Off by default; the Fishing Car does not need it.
static var flooded_hangar_variant_enabled: bool = false

@export_group("Dock")
@export var deck_width: float = 4.6
@export var deck_length: float = 12.0
@export var deck_height: float = 0.55
@export var with_gangplank: bool = true
@export var with_collision: bool = true
@export_group("Lantern")
@export var lantern_calm_color: Color = Color(1.0, 0.66, 0.3)
@export var lantern_bite_color: Color = Color(0.35, 0.95, 1.0)
@export var lantern_energy: float = 2.6
@export var lantern_range: float = 10.0
@export var lantern_flicker: float = 0.18
@export_group("Rod")
@export var rod_length: float = 3.6
@export var rod_rest_pitch_degrees: float = 38.0
@export_group("Mist")
@export var dock_mist_enabled: bool = true

var lantern_light: OmniLight3D
var lantern_pos := Vector3.ZERO ## local
var rod_base := Vector3.ZERO ## local, the foot of the rod stand
var _lantern_glass: StandardMaterial3D
var _lantern_mix: float = 0.0
var _rod_joints: Array[Node3D] = []
var _rod_tip: Node3D
var _rod_root: Node3D
var _bend: float = 0.0
var _bend_to: float = 0.0
var _t: float = 0.0
var _rng := RandomNumberGenerator.new()
var _built: bool = false

## For cars other than the Fishing Car: adds a dock mood node at `xf` when the variant switch is on. Returns it (or null).
static func attach_if_enabled(car: Node3D, xf: Transform3D) -> Node3D:
	if not flooded_hangar_variant_enabled or car == null:
		return null
	var n: Node3D = load("res://scripts/flooded_hangar_dock_mood.gd").new()
	n.name = "FloodedHangarDockMood"
	n.transform = xf
	car.add_child(n)
	return n

func _ready() -> void:
	build()

func build() -> void:
	if _built:
		return
	_built = true
	_rng.seed = 5521
	_deck()
	_props()
	_lantern()
	_rod()
	if dock_mist_enabled:
		_mist()

func _mi(nm: String, arr: Array, mat: Material, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = MeshKit.commit(arr, mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

func _timber(tint: Color) -> StandardMaterial3D:
	var m := Mats.timber()
	m.albedo_color = tint
	m.vertex_color_use_as_albedo = true
	return m

static func _helix(c: Vector3, r: float, y0: float, y1: float, turns: float) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var n := int(turns * 14.0)
	for i in n + 1:
		var t := float(i) / n
		var a := t * turns * TAU
		pts.append(c + Vector3(cos(a) * r, lerpf(y0, y1, t), sin(a) * r))
	return pts

func _deck() -> void:
	var planks := []
	var frame := []
	var nails := []
	var rope := []
	var hw := deck_width * 0.5
	var y := deck_height
	# planks across the deck: uneven lengths, a little twist and cupping, darker worn ones mixed in
	var z := -0.02
	var i := 0
	while z > -deck_length:
		var w := _rng.randf_range(0.22, 0.3)
		var over := _rng.randf_range(0.02, 0.14)
		var shade := _rng.randf_range(0.62, 1.0)
		if _rng.randf() < 0.15:
			shade *= 0.72
		var col := Color(shade, shade * _rng.randf_range(0.93, 1.0), shade * _rng.randf_range(0.86, 0.96))
		var xf := Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.012, 0.012)) * Basis(Vector3.FORWARD, _rng.randf_range(-0.01, 0.01)),
			Vector3(_rng.randf_range(-0.04, 0.04), y - 0.035 + _rng.randf_range(-0.005, 0.006), z - w * 0.5))
		MeshKit.merge(planks, MeshKit.chamfer_box(Vector3(deck_width + over * 2.0, 0.07, w - 0.014), 0.012, Vector3.ZERO, xf, col))
		for sx in [-hw + 0.25, -hw + 0.37, -0.06, 0.06, hw - 0.37, hw - 0.25]:
			Hangar.collar(nails, Vector3(sx + _rng.randf_range(-0.015, 0.015), y + 0.002, z - w * 0.5 + _rng.randf_range(-0.05, 0.05)), Vector3.UP, 0.011, 0.012)
		z -= w
		i += 1
	# frame: three stringers, cross joists, diagonal braces between the posts
	for sx in [-hw + 0.3, 0.0, hw - 0.3]:
		Hangar.beam(frame, Vector3(sx, y - 0.19, 0.2), Vector3(sx, y - 0.19, -deck_length - 0.05), 0.14, 0.24)
	var pz := -0.6
	var post_spots: Array[Vector3] = []
	while pz > -deck_length - 0.1:
		Hangar.beam(frame, Vector3(-hw - 0.05, y - 0.36, pz), Vector3(hw + 0.05, y - 0.36, pz), 0.12, 0.16)
		Hangar.beam(frame, Vector3(-hw + 0.05, y - 0.4, pz + 0.07), Vector3(hw - 0.05, -0.35, pz + 0.07), 0.05, 0.12, Vector3(0, 0, 1))
		post_spots.append(Vector3(-hw - 0.02, 0.0, pz))
		post_spots.append(Vector3(hw + 0.02, 0.0, pz))
		pz -= 2.85
	# posts: knobbly round timbers, rope lashings near the top, taller pairs at the water end
	for k in post_spots.size():
		var p := post_spots[k]
		var tall := 0.95 if k >= post_spots.size() - 2 or k < 2 else _rng.randf_range(0.38, 0.62)
		var top := y + tall
		var pts := PackedVector3Array([p + Vector3(0, -1.3, 0), p + Vector3(0.01, -0.3, 0), p + Vector3(-0.01, y, 0.01), p + Vector3(0, top - 0.05, 0), p + Vector3(0, top, 0)])
		var sc := PackedFloat32Array([0.17, 0.16, 0.15, 0.145, 0.11])
		MeshKit.merge(frame, MeshKit.sweep(pts, MeshKit.circle(10), PackedVector3Array(), sc, true, Color(0.8, 0.78, 0.74), true))
		var turns := 3.5 if tall > 0.8 else 2.5
		Hangar.pipe(rope, _helix(p, 0.168, top - 0.36, top - 0.16, turns), 0.022, 6)
		if tall > 0.8:
			Hangar.pipe(rope, _helix(p, 0.172, y + 0.12, y + 0.26, 2.5), 0.022, 6)
	# a mooring rope sagging between the two end posts on one side, and a coil on the deck
	if post_spots.size() >= 4:
		var a := post_spots[post_spots.size() - 1] + Vector3(0, y + 0.7, 0)
		var b := post_spots[post_spots.size() - 3] + Vector3(0, y + 0.38, 0)
		Hangar.pipe(rope, MeshKit.smooth(PackedVector3Array([a, a.lerp(b, 0.3) + Vector3(0.05, -0.32, 0), a.lerp(b, 0.7) + Vector3(0.05, -0.36, 0), b]), 6), 0.02, 6)
	for ring in 4:
		var coil := PackedVector3Array()
		for s in 17:
			var an := TAU * float(s) / 16.0
			coil.append(Vector3(-hw + 0.75 + cos(an) * (0.2 + ring * 0.035), y + 0.025 + ring * 0.036, -deck_length + 1.1 + sin(an) * (0.2 + ring * 0.035)))
		Hangar.pipe(rope, coil, 0.02, 6)
	if with_gangplank:
		var run := 2.7
		var ang := atan2(y + 0.02, run)
		var gp_xf := Transform3D(Basis(Vector3.RIGHT, ang), Vector3(0.0, y * 0.5 - 0.02, -deck_length - run * 0.5 + 0.05))
		var k2 := 0
		for gx in [-0.62, -0.31, 0.0, 0.31, 0.62]:
			var shade := _rng.randf_range(0.6, 0.95)
			MeshKit.merge(planks, MeshKit.chamfer_box(Vector3(0.29, 0.06, run / cos(ang) + 0.1), 0.012, Vector3(gx, 0.0, 0.0), gp_xf, Color(shade, shade * 0.96, shade * 0.9)))
			k2 += 1
		for c in 6:
			MeshKit.merge(frame, MeshKit.chamfer_box(Vector3(1.6, 0.035, 0.06), 0.008, Vector3(0.0, 0.045, -1.2 + c * 0.48), gp_xf, Color(0.7, 0.68, 0.62)))
		if with_collision:
			var body := StaticBody3D.new()
			body.name = "GangplankSolid"
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = Vector3(1.7, 0.1, run / cos(ang) + 0.3)
			cs.shape = sh
			cs.transform = Transform3D(gp_xf.basis, gp_xf.origin + Vector3(0, -0.03, 0))
			body.add_child(cs)
			add_child(body)
	if with_collision:
		var body := StaticBody3D.new()
		body.name = "DeckSolid"
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(deck_width + 0.1, 0.5, deck_length + 0.3)
		cs.shape = sh
		cs.position = Vector3(0.0, y - 0.25, -deck_length * 0.5 + 0.15)
		body.add_child(cs)
		add_child(body)
	_mi("DockPlanks", planks, _timber(Color(0.74, 0.66, 0.56)))
	_mi("DockFrame", frame, _timber(Color(0.5, 0.43, 0.36)))
	var nm := Mats.steel(Color(0.2, 0.19, 0.18), true)
	_mi("DockNails", nails, nm, false)
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.62, 0.52, 0.36)
	rm.roughness = 1.0
	_mi("DockRope", rope, rm)

func _props() -> void:
	var hw := deck_width * 0.5
	var y := deck_height
	# stool (the project's furniture model), fitted to a sitting height
	if ResourceLoader.exists(STOOL):
		var ps := load(STOOL) as PackedScene
		if ps != null:
			var st := ps.instantiate() as Node3D
			st.name = "Stool"
			add_child(st)
			var box := _aabb_of(st)
			var k := 0.52 / maxf(box.size.y, 0.01)
			st.scale = Vector3.ONE * k
			st.position = Vector3(-0.55, y - box.position.y * k, -deck_length + 3.2)
			st.rotation.y = 0.5
			for c in st.find_children("*", "MeshInstance3D", true, false):
				(c as MeshInstance3D).material_override = _timber(Color(0.66, 0.56, 0.44))
	# tackle box: painted steel shell, ribbed lid, brass latches and a wire handle
	var shell := []
	var brass := []
	var tb := Transform3D(Basis(Vector3.UP, -0.35), Vector3(-hw + 0.9, y, -deck_length + 4.4))
	MeshKit.merge(shell, MeshKit.chamfer_box(Vector3(0.56, 0.2, 0.3), 0.025, Vector3(0, 0.1, 0), tb))
	MeshKit.merge(shell, MeshKit.chamfer_box(Vector3(0.58, 0.085, 0.32), 0.03, Vector3(0, 0.245, 0), tb))
	for r in 3:
		MeshKit.merge(shell, MeshKit.chamfer_box(Vector3(0.46, 0.015, 0.03), 0.006, Vector3(0, 0.292, -0.08 + r * 0.08), tb))
	for sx in [-0.17, 0.17]:
		MeshKit.merge(brass, MeshKit.chamfer_box(Vector3(0.05, 0.075, 0.016), 0.006, Vector3(sx, 0.205, 0.163), tb))
		MeshKit.merge(brass, MeshKit.chamfer_box(Vector3(0.07, 0.02, 0.022), 0.006, Vector3(sx, 0.235, 0.166), tb))
	var hpts := PackedVector3Array()
	for s in 9:
		var an := PI * float(s) / 8.0
		hpts.append(tb * Vector3(cos(an) * 0.12, 0.292 + sin(an) * 0.055, 0.0))
	Hangar.pipe(brass, hpts, 0.009, 6)
	var sm := Mats.steel(Color(0.5, 0.56, 0.5))
	sm.metallic = 0.35
	sm.roughness = 0.6
	_mi("TackleBox", shell, sm)
	var bm := Mats.steel(Color(0.9, 0.68, 0.3))
	bm.metallic = 0.9
	bm.roughness = 0.35
	_mi("TackleBrass", brass, bm, false)
	# landing net lying across the planks: ash handle, steel hoop, knotted bag sagging through the hoop
	var handle := []
	var hoop := []
	var net := []
	var nx := Transform3D(Basis(Vector3.UP, 0.9), Vector3(0.45, y + 0.03, -deck_length + 5.6))
	Hangar.pipe(handle, PackedVector3Array([nx * Vector3(0, 0.0, 0.0), nx * Vector3(0, 0.01, -1.15)]), 0.019, 8)
	Hangar.collar(handle, nx * Vector3(0, 0.0, -0.05), nx.basis * Vector3(0, 0, 1), 0.024, 0.22)
	var ring := PackedVector3Array()
	var hc := Vector3(0, 0.02, -1.5)
	for s in 25:
		var an := TAU * float(s) / 24.0
		ring.append(nx * (hc + Vector3(cos(an) * 0.3, 0.0, sin(an) * 0.36)))
	Hangar.pipe(hoop, ring, 0.012, 6)
	for m in 12:
		var an := TAU * float(m) / 12.0
		var e := hc + Vector3(cos(an) * 0.3, 0.0, sin(an) * 0.36)
		var bottom := hc + Vector3(0.05, -0.012, 0.08)
		Hangar.pipe(net, MeshKit.smooth(PackedVector3Array([nx * e, nx * (e.lerp(bottom, 0.5) + Vector3(0, 0.012, 0)), nx * bottom]), 3), 0.0035, 3)
	for r in 3:
		var rr := PackedVector3Array()
		var f := 0.3 + r * 0.25
		for s in 17:
			var an := TAU * float(s) / 16.0
			rr.append(nx * (hc + Vector3(0.05 * (1.0 - f), -0.008, 0.08 * (1.0 - f)) + Vector3(cos(an) * 0.3 * f, 0.0, sin(an) * 0.36 * f)))
		Hangar.pipe(net, rr, 0.0035, 3)
	_mi("NetHandle", handle, _timber(Color(0.82, 0.72, 0.52)))
	_mi("NetHoop", hoop, Mats.steel(Color(0.5, 0.52, 0.55)), false)
	var nmat := StandardMaterial3D.new()
	nmat.albedo_color = Color(0.3, 0.42, 0.34)
	nmat.roughness = 1.0
	_mi("NetBag", net, nmat, false)

func _aabb_of(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := n.global_transform.affine_inverse() * mi.global_transform if n.is_inside_tree() else mi.transform
		var b := xf * mi.mesh.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out if not first else AABB(Vector3.ZERO, Vector3.ONE)

func _lantern() -> void:
	var y := deck_height
	lantern_pos = Vector3(deck_width * 0.5 - 0.75, y, -deck_length + 1.5)
	var metal := []
	var xf := Transform3D(Basis.IDENTITY, lantern_pos)
	# font (tank), burner collar, top hood and chimney: lathed
	Hangar.lathe_into(metal, [Vector2(0.0, 0.0), Vector2(0.13, 0.0), Vector2(0.14, 0.02), Vector2(0.14, 0.07), Vector2(0.11, 0.1), Vector2(0.075, 0.12), Vector2(0.07, 0.15), Vector2(0.09, 0.16)], 14, xf)
	Hangar.lathe_into(metal, [Vector2(0.095, 0.39), Vector2(0.125, 0.4), Vector2(0.11, 0.45), Vector2(0.06, 0.49), Vector2(0.05, 0.53), Vector2(0.075, 0.54), Vector2(0.07, 0.56), Vector2(0.0, 0.57)], 14, xf)
	# cage wires and the bail handle
	for k in 4:
		var an := TAU * float(k) / 4.0 + 0.4
		var o := Vector3(cos(an), 0.0, sin(an))
		Hangar.pipe(metal, MeshKit.smooth(PackedVector3Array([lantern_pos + o * 0.09 + Vector3(0, 0.15, 0), lantern_pos + o * 0.125 + Vector3(0, 0.27, 0), lantern_pos + o * 0.1 + Vector3(0, 0.4, 0)]), 4), 0.006, 4)
	for hgt in [0.21, 0.33]:
		var rp := PackedVector3Array()
		for s in 17:
			var an := TAU * float(s) / 16.0
			rp.append(lantern_pos + Vector3(cos(an) * 0.118, hgt, sin(an) * 0.118))
		Hangar.pipe(metal, rp, 0.005, 4)
	var bail := PackedVector3Array()
	for s in 13:
		var an := PI * float(s) / 12.0
		bail.append(lantern_pos + Vector3(cos(an) * 0.15, 0.4 + sin(an) * 0.26, 0.02))
	Hangar.pipe(metal, bail, 0.007, 5)
	var mm := Mats.steel(Color(0.22, 0.2, 0.18), true)
	mm.uv1_world_triplanar = false
	_mi("LanternMetal", metal, mm)
	# glass globe: glowing from inside
	var glass := []
	Hangar.lathe_into(glass, [Vector2(0.07, 0.16), Vector2(0.1, 0.2), Vector2(0.108, 0.27), Vector2(0.095, 0.35), Vector2(0.075, 0.39)], 16, xf)
	_lantern_glass = StandardMaterial3D.new()
	_lantern_glass.albedo_color = Color(1.0, 0.8, 0.5, 0.75)
	_lantern_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lantern_glass.emission_enabled = true
	_lantern_glass.emission = lantern_calm_color
	_lantern_glass.emission_energy_multiplier = 2.4
	_lantern_glass.roughness = 0.15
	_lantern_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mi("LanternGlass", glass, _lantern_glass, false)
	var flame := MeshInstance3D.new()
	flame.name = "LanternFlame"
	var fm := SphereMesh.new()
	fm.radius = 0.03
	fm.height = 0.1
	fm.radial_segments = 8
	fm.rings = 4
	flame.mesh = fm
	flame.position = lantern_pos + Vector3(0, 0.25, 0)
	flame.material_override = _lantern_glass
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flame)
	lantern_light = OmniLight3D.new()
	lantern_light.name = "LanternLight"
	lantern_light.position = lantern_pos + Vector3(0, 0.3, 0)
	lantern_light.light_color = lantern_calm_color
	lantern_light.light_energy = lantern_energy
	lantern_light.omni_range = lantern_range
	lantern_light.omni_attenuation = 1.3
	lantern_light.shadow_enabled = true
	add_child(lantern_light)

func _rod() -> void:
	var y := deck_height
	rod_base = Vector3(deck_width * 0.5 - 1.25, y, -deck_length + 0.75)
	var steel := []
	# stand: floor plate bolted to the deck, post, and a padded U cradle that carries the rod butt
	MeshKit.merge(steel, MeshKit.chamfer_box(Vector3(0.3, 0.02, 0.3), 0.006, rod_base + Vector3(0, 0.01, 0)))
	for sx in [-0.11, 0.11]:
		for sz in [-0.11, 0.11]:
			Hangar.collar(steel, rod_base + Vector3(sx, 0.024, sz), Vector3.UP, 0.014, 0.012)
	Hangar.pipe(steel, PackedVector3Array([rod_base + Vector3(0, 0.02, 0), rod_base + Vector3(0, 0.46, 0)]), 0.022, 8)
	Hangar.collar(steel, rod_base + Vector3(0, 0.05, 0), Vector3.UP, 0.04, 0.05)
	var u := PackedVector3Array()
	for s in 9:
		var an := PI + PI * float(s) / 8.0
		u.append(rod_base + Vector3(cos(an) * 0.045, 0.52 + sin(an) * 0.06, 0.0))
	Hangar.pipe(steel, u, 0.012, 6)
	var smat := Mats.steel(Color(0.42, 0.45, 0.48))
	smat.uv1_world_triplanar = false
	_mi("RodStand", steel, smat)
	# rod: five joints so it can bend; cork grip, reel with spool and crank, line guides
	_rod_root = Node3D.new()
	_rod_root.name = "FishingRod"
	_rod_root.position = rod_base + Vector3(0, 0.5, 0.28)
	_rod_root.rotation = Vector3(deg_to_rad(-(90.0 - rod_rest_pitch_degrees)), 0.12, 0.0)
	add_child(_rod_root)
	var blank := Mats.steel(Color(0.1, 0.16, 0.2))
	blank.metallic = 0.3
	blank.roughness = 0.35
	blank.uv1_world_triplanar = false
	var cork := StandardMaterial3D.new()
	cork.albedo_color = Color(0.72, 0.56, 0.38)
	cork.roughness = 1.0
	var guide_mat := Mats.steel(Color(0.85, 0.82, 0.7))
	guide_mat.metallic = 0.9
	guide_mat.uv1_world_triplanar = false
	var seg := rod_length / 5.0
	var parent: Node3D = _rod_root
	for k in 5:
		var j := Node3D.new()
		j.name = "Joint%d" % k
		j.position = Vector3(0, seg if k > 0 else 0.0, 0)
		parent.add_child(j)
		_rod_joints.append(j)
		var r0 := lerpf(0.016, 0.004, float(k) / 5.0)
		var r1 := lerpf(0.016, 0.004, float(k + 1) / 5.0)
		var arr := MeshKit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, seg * 0.5, 0), Vector3(0, seg, 0)]), r0, r1, 8)
		var mi := MeshInstance3D.new()
		mi.mesh = MeshKit.commit(arr, blank)
		j.add_child(mi)
		# a line guide at the end of every joint
		var g := []
		var gp := PackedVector3Array()
		for s in 11:
			var an := TAU * float(s) / 10.0
			gp.append(Vector3(cos(an) * 0.014, seg - 0.02, 0.03 + sin(an) * 0.014))
		Hangar.pipe(g, gp, 0.0028, 4)
		Hangar.pipe(g, PackedVector3Array([Vector3(0, seg - 0.05, 0.004), Vector3(0, seg - 0.02, 0.017)]), 0.0025, 4)
		Hangar.collar(g, Vector3(0, seg - 0.05, 0), Vector3.UP, r1 + 0.003, 0.03)
		var gmi := MeshInstance3D.new()
		gmi.mesh = MeshKit.commit(g, guide_mat)
		gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		j.add_child(gmi)
		parent = j
	_rod_tip = Node3D.new()
	_rod_tip.name = "RodTip"
	_rod_tip.position = Vector3(0, seg, 0.03)
	parent.add_child(_rod_tip)
	var butt := []
	Hangar.pipe(butt, PackedVector3Array([Vector3(0, -0.42, 0), Vector3(0, 0.0, 0)]), 0.021, 10)
	Hangar.pipe(butt, PackedVector3Array([Vector3(0, 0.16, 0), Vector3(0, 0.36, 0)]), 0.02, 10)
	Hangar.collar(butt, Vector3(0, -0.43, 0), Vector3.UP, 0.026, 0.03)
	var bmi := MeshInstance3D.new()
	bmi.mesh = MeshKit.commit(butt, cork)
	_rod_root.add_child(bmi)
	var reel := []
	Hangar.collar(reel, Vector3(0, 0.08, 0.05), Vector3(1, 0, 0), 0.05, 0.05)
	Hangar.collar(reel, Vector3(-0.03, 0.08, 0.05), Vector3(1, 0, 0), 0.062, 0.008)
	Hangar.collar(reel, Vector3(0.03, 0.08, 0.05), Vector3(1, 0, 0), 0.062, 0.008)
	Hangar.pipe(reel, PackedVector3Array([Vector3(0, 0.03, 0.012), Vector3(0, 0.13, 0.012)]), 0.012, 6)
	Hangar.pipe(reel, PackedVector3Array([Vector3(0.035, 0.08, 0.05), Vector3(0.07, 0.08, 0.05), Vector3(0.075, 0.12, 0.07)]), 0.006, 5)
	Hangar.collar(reel, Vector3(0.09, 0.12, 0.07), Vector3(1, 0, 0), 0.011, 0.03)
	var rmi := MeshInstance3D.new()
	rmi.mesh = MeshKit.commit(reel, guide_mat)
	_rod_root.add_child(rmi)

func _mist() -> void:
	var p := CPUParticles3D.new()
	p.name = "DockMist"
	p.amount = 18
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(deck_width, 0.1, deck_length * 0.6)
	p.position = Vector3(0.0, 0.25, -deck_length * 0.5)
	p.direction = Vector3(1, 0.05, 0.2)
	p.spread = 40.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.08
	p.initial_velocity_max = 0.22
	p.scale_amount_min = 2.5
	p.scale_amount_max = 5.0
	var qm := QuadMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.6, 0.72, 0.8, 0.07)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 64
	gt.height = 64
	mat.albedo_texture = gt
	qm.material = mat
	p.mesh = qm
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.add_point(0.3, Color(1, 1, 1, 1))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)

# ---------------------------------------------------------------- live

## 0 = calm colour, 1 = bite colour.
func set_lantern_mix(t: float) -> void:
	_lantern_mix = clampf(t, 0.0, 1.0)

## 0 = at rest, 1 = bent hard toward the water.
func set_rod_bend(b: float) -> void:
	_bend_to = clampf(b, -0.2, 1.2)

func rod_tip_global() -> Vector3:
	return _rod_tip.global_position if _rod_tip != null else global_position + Vector3(0, 3.0, -deck_length)

## Turns the rod on its stand toward a world point (the bobber, later the boss).
func aim_rod(at: Vector3, delta: float) -> void:
	if _rod_root == null:
		return
	var to := at - _rod_root.global_position
	var yaw := atan2(-to.x, -to.z) - global_rotation.y
	_rod_root.rotation.y = lerp_angle(_rod_root.rotation.y, clampf(wrapf(yaw, -PI, PI), -1.1, 1.1), clampf(delta * 3.0, 0.0, 1.0))

func _process(delta: float) -> void:
	_t += delta
	if lantern_light != null:
		var col := lantern_calm_color.lerp(lantern_bite_color, _lantern_mix)
		var fl := 1.0 + lantern_flicker * (0.55 * sin(_t * 11.3) * sin(_t * 3.1) + 0.45 * sin(_t * 23.7 + 1.3))
		fl += _lantern_mix * 0.25 * sin(_t * 31.0)
		lantern_light.light_color = col
		lantern_light.light_energy = lantern_energy * fl
		_lantern_glass.emission = col
		_lantern_glass.emission_energy_multiplier = 2.4 * fl
	_bend = lerpf(_bend, _bend_to, clampf(delta * 9.0, 0.0, 1.0))
	for k in _rod_joints.size():
		if k == 0:
			continue
		# the tip joints bend the most; a small idle sway keeps it alive
		var w := float(k) / 4.0
		_rod_joints[k].rotation.x = -(_bend * 0.42 * w * w + 0.012 * sin(_t * 1.3 + k)) 
