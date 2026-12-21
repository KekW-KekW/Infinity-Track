extends RefCounted
## Armory car (armory_car_1) dressing pass, called once by armory_car_1.gd. Decor only: no collision, no shop logic.
##   build()      : framed gun racks with header plates and drawer cabinets, the armor wall surround, an optics /
##                  muzzle display case, a caged reserve rifle rack, a gunsmith workbench, gas bottles and wall units.
##   armor_set()  : a sculpted plate carrier on a hanger (replaces the old boxy one).
##   helmet()     : a rounded combat helmet for the shelf.
## Gun and accessory models are Quaternius CC0 packs copied into assets/armory_kit (licence text beside them). If the
## editor has not imported them yet the models are simply skipped; everything code-built still appears.

const TechnoSurfaces := preload("res://scripts/techno_surfaces.gd")
const Hall := preload("res://scripts/reactor_hall_detail.gd") # for its mesh Batch

const HALF_W := 5.0
const Z_MAX := 15.0
const GUNS := "res://assets/armory_kit/guns/"
const PROPS := "res://assets/armory_kit/props/"
const GUN_SCALE := 0.2 # pack guns are about 5 units long
const ALONG_Z := Vector3(PI * 0.5, 0.0, 0.0)
const ALONG_X := Vector3(0.0, 0.0, PI * 0.5)

static var _mats: Dictionary = {}

static func _m() -> Dictionary:
	if _mats.is_empty():
		_mats["dark"] = TechnoSurfaces.reactor_plate(Color(0.07, 0.078, 0.095), Color(0.34, 0.37, 0.42), 0.8, 0.5, 0.8)
		_mats["mid"] = TechnoSurfaces.reactor_plate(Color(0.16, 0.175, 0.2), Color(0.5, 0.53, 0.57), 1.0, 0.42, 0.85)
		_mats["light"] = TechnoSurfaces.reactor_plate(Color(0.34, 0.36, 0.39), Color(0.72, 0.74, 0.76), 0.5, 0.3, 0.9)
		_mats["hazard"] = TechnoSurfaces.reactor_hazard()
		_mats["felt"] = TechnoSurfaces.reactor_metal(Color(0.035, 0.04, 0.05), 0.95, 0.0)
		_mats["felt2"] = TechnoSurfaces.reactor_metal(Color(0.1, 0.115, 0.14), 0.9, 0.0)
		_mats["web"] = TechnoSurfaces.reactor_metal(Color(0.075, 0.08, 0.085), 0.92, 0.0)
		_mats["rubber"] = TechnoSurfaces.reactor_metal(Color(0.03, 0.03, 0.035), 0.85, 0.0)
		_mats["wood"] = TechnoSurfaces.reactor_metal(Color(0.2, 0.13, 0.08), 0.7, 0.0)
		_mats["brass"] = TechnoSurfaces.reactor_metal(Color(0.78, 0.6, 0.25), 0.3, 1.0)
		_mats["steel"] = TechnoSurfaces.reactor_metal(Color(0.5, 0.52, 0.55), 0.28, 1.0)
		_mats["red"] = TechnoSurfaces.reactor_metal(Color(0.55, 0.07, 0.05), 0.45, 0.4)
		_mats["cyan"] = TechnoSurfaces.reactor_glow(Color(0.35, 1.7, 2.0))
		_mats["amber"] = TechnoSurfaces.reactor_glow(Color(2.0, 1.15, 0.25))
		_mats["green"] = TechnoSurfaces.reactor_glow(Color(0.3, 1.8, 0.5))
		var g := StandardMaterial3D.new()
		g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		g.albedo_color = Color(0.7, 0.92, 1.0, 0.1)
		g.roughness = 0.04
		g.metallic = 0.2
		g.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats["glass"] = g
	return _mats

## Wall frame: x runs along the wall, y up, z out into the aisle. side -1 = left wall, +1 = right wall.
static func _frame(side: float, z: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -side * PI * 0.5), Vector3(side * (HALF_W - 0.26), 0.0, z))

static func _frame_node(root: Node3D, xf: Transform3D, node_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.transform = xf
	root.add_child(n)
	return n

## Instances a pack model if it has been imported. Returns the node, or null.
static func _model(parent: Node3D, path: String, pos: Vector3, rot_deg: Vector3, sc: float) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var n := ps.instantiate() as Node3D
	if n == null:
		return null
	n.position = pos
	n.rotation_degrees = rot_deg
	n.scale = Vector3.ONE * sc
	parent.add_child(n)
	return n

static func _lamp(parent: Node3D, pos: Vector3, col: Color, energy: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = reach
	l.position = pos
	parent.add_child(l)

static func _label(car: Node3D, parent: Node3D, text: String, pos: Vector3, px: float, col: Color, size: int = 48) -> void:
	if car != null and car.has_method("_stencil"):
		car.call("_stencil", parent, text, pos, px, col, size)

# ---------------------------------------------------------------- room pass

static func build(car: Node3D, root: Node3D) -> void:
	var M := _m()
	var b = Hall.Batch.new()
	var cyan_text := Color(0.55, 0.95, 1.0, 0.95)
	var amber_text := Color(1.0, 0.75, 0.3, 0.95)
	# gun racks on the left wall (same z as _build_gun_racks)
	var titles := ["RIFLES // SHOTGUNS", "HEAVY // AUTOMATIC", "SPECIAL ORDER"]
	var rack_z := [6.2, 1.4, -4.0]
	for i in range(3):
		var xf := _frame(-1.0, rack_z[i])
		b.base = xf
		_surround(b, M, 4.0, 0.58, 2.92, true)
		_label(car, _frame_node(root, xf, "RackHeader"), titles[i], Vector3(0.0, 3.3, 0.275), 0.0034, amber_text)
	# armor wall on the right
	var axf := _frame(1.0, 5.0)
	b.base = axf
	_surround(b, M, 6.4, 0.5, 3.05, false)
	_label(car, _frame_node(root, axf, "ArmorHeader"), "BODY ARMOR // HELMETS", Vector3(0.0, 3.43, 0.275), 0.0034, cyan_text)
	# optics display, reserve rack, workbench
	var oxf := _frame(-1.0, 9.15)
	b.base = oxf
	_optics_case(b, M, car, _frame_node(root, oxf, "OpticsCase"))
	var rxf := _frame(1.0, -0.45)
	b.base = rxf
	_reserve_rack(b, M, car, _frame_node(root, rxf, "ReserveRack"))
	var wxf := _frame(1.0, -7.35)
	b.base = wxf
	_workbench(b, M, car, _frame_node(root, wxf, "GunsmithBench"))
	# gas bottles chained to the wall between the bench and the ammo station
	var gxf := _frame(1.0, -5.75)
	b.base = gxf
	var gas := _frame_node(root, gxf, "GasBottles")
	b.b(M["mid"], Vector3(0.0, 0.06, 0.26), Vector3(0.9, 0.12, 0.5))
	b.b(M["hazard"], Vector3(0.0, 0.125, 0.26), Vector3(0.9, 0.012, 0.5))
	b.b(M["steel"], Vector3(0.0, 0.95, 0.5), Vector3(0.92, 0.03, 0.02))
	for e in [-1.0, 1.0]:
		b.b(M["steel"], Vector3(e * 0.46, 0.95, 0.27), Vector3(0.02, 0.03, 0.48))
		var body: Material = M["red"] if e < 0.0 else M["light"]
		b.c(body, Vector3(e * 0.2, 0.66, 0.26), 0.115, 1.06)
		b.s(body, Vector3(e * 0.2, 1.19, 0.26), Vector3(0.23, 0.17, 0.23))
		b.t(M["steel"], Vector3(e * 0.2, 0.36, 0.26), 0.117, 0.008)
		b.t(M["steel"], Vector3(e * 0.2, 1.0, 0.26), 0.117, 0.008)
		b.c(M["steel"], Vector3(e * 0.2, 1.29, 0.26), 0.03, 0.08, Vector3.ZERO, "cyl8")
		b.b(M["brass"], Vector3(e * 0.2, 1.35, 0.26), Vector3(0.05, 0.05, 0.1))
		b.c(M["brass"], Vector3(e * 0.2, 1.35, 0.33), 0.035, 0.012, ALONG_Z, "cyl8")
		b.c(M["dark"], Vector3(e * 0.2, 1.33, 0.26), 0.07, 0.03)
		b.b(M["hazard"], Vector3(e * 0.2, 0.8, 0.376), Vector3(0.12, 0.09, 0.004))
	# wall units high on the entry bulkhead, with duct stubs up into the arch
	var bxf := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, Z_MAX - 0.02))
	b.base = bxf
	var bulk := _frame_node(root, bxf, "EntryUnits")
	for e in [-1.0, 1.0]:
		b.b(M["mid"], Vector3(e * 3.3, 2.75, 0.3), Vector3(1.5, 0.08, 0.6))
		b.b(M["light"], Vector3(e * 3.3, 2.55, 0.12), Vector3(0.06, 0.4, 0.06), Vector3(0.5, 0.0, 0.0))
		b.c(M["mid"], Vector3(e * 3.3, 3.75, 0.25), 0.16, 0.7)
		b.c(M["light"], Vector3(e * 3.3, 3.45, 0.25), 0.2, 0.06)
		_model(bulk, PROPS + "AC.gltf", Vector3(e * 3.3, 3.13, 0.62), Vector3(0.0, 0.0, 0.0), 1.15)
	b.base = Transform3D.IDENTITY
	b.commit(root, "ArmoryDressing")

## Heavy frame round a wall board `w` wide between y0 and y1: bolted pilasters, corner gussets, header plate with a
## light bar, thin back-lights inside the frame and a drawer cabinet underneath.
static func _surround(b, M: Dictionary, w: float, y0: float, y1: float, back_lights: bool) -> void:
	var yc := (y0 + y1) * 0.5
	var h := y1 - y0
	for e in [-1.0, 1.0]:
		b.b(M["mid"], Vector3(e * (w * 0.5 + 0.12), yc + 0.1, 0.1), Vector3(0.16, h + 0.5, 0.18))
		b.b(M["light"], Vector3(e * (w * 0.5 + 0.12), yc + 0.1, 0.195), Vector3(0.05, h + 0.3, 0.012))
		for k in range(5):
			b.c(M["steel"], Vector3(e * (w * 0.5 + 0.12), y0 + 0.1 + (h - 0.1) * float(k) / 4.0, 0.205), 0.022, 0.03, ALONG_Z, "cyl8")
		b.b(M["light"], Vector3(e * (w * 0.5 - 0.1), y1 - 0.12, 0.085), Vector3(0.34, 0.05, 0.03), Vector3(0.0, 0.0, e * 0.785))
		b.b(M["light"], Vector3(e * (w * 0.5 - 0.1), y0 + 0.2, 0.085), Vector3(0.34, 0.05, 0.03), Vector3(0.0, 0.0, -e * 0.785))
		if back_lights:
			b.b(M["cyan"], Vector3(e * (w * 0.5 - 0.035), yc, 0.072), Vector3(0.012, h - 0.5, 0.01))
	# header plate
	var hy := y1 + 0.38
	b.b(M["mid"], Vector3(0.0, hy, 0.14), Vector3(w + 0.4, 0.3, 0.24))
	b.b(M["dark"], Vector3(0.0, hy, 0.265), Vector3(w - 0.3, 0.2, 0.012))
	b.b(M["amber"], Vector3(0.0, hy - 0.125, 0.268), Vector3(w - 0.5, 0.012, 0.008))
	for e in [-1.0, 1.0]:
		b.c(M["steel"], Vector3(e * (w * 0.5 + 0.05), hy, 0.265), 0.03, 0.03, ALONG_Z, "cyl8")
		b.b(M["hazard"], Vector3(e * (w * 0.5 - 0.02), hy, 0.268), Vector3(0.2, 0.2, 0.008))
	# drawer cabinet on a recessed plinth
	var top := y0 - 0.06
	b.b(M["dark"], Vector3(0.0, 0.05, 0.19), Vector3(w - 0.1, 0.1, 0.3))
	b.b(M["mid"], Vector3(0.0, (top + 0.1) * 0.5, 0.2), Vector3(w, top - 0.1, 0.36))
	b.b(M["light"], Vector3(0.0, top, 0.21), Vector3(w + 0.04, 0.025, 0.4))
	var count := int(round(w / 0.8))
	var dw := w / float(count)
	for k in range(count):
		var x := -w * 0.5 + dw * (float(k) + 0.5)
		b.b(M["dark"], Vector3(x, (top + 0.1) * 0.5, 0.384), Vector3(dw - 0.06, top - 0.18, 0.012))
		b.c(M["steel"], Vector3(x, (top + 0.1) * 0.5 + 0.05, 0.41), 0.012, dw * 0.45, ALONG_X, "cyl8")
		for e in [-1.0, 1.0]:
			b.c(M["steel"], Vector3(x + e * dw * 0.2, (top + 0.1) * 0.5 + 0.05, 0.398), 0.008, 0.03, ALONG_Z, "cyl8")
		b.b(M["green"] if k % 3 != 1 else M["amber"], Vector3(x + dw * 0.5 - 0.09, top - 0.1, 0.392), Vector3(0.03, 0.014, 0.006))

## Glass-fronted shadow box of scopes, suppressors and furniture on brass pegs.
static func _optics_case(b, M: Dictionary, car: Node3D, node: Node3D) -> void:
	var w := 1.5
	b.b(M["mid"], Vector3(0.0, 1.85, 0.11), Vector3(w + 0.12, 1.52, 0.22))
	b.b(M["felt2"], Vector3(0.0, 1.85, 0.2), Vector3(w - 0.06, 1.34, 0.05))
	_lamp(node, Vector3(0.0, 2.3, 0.37), Color(1.0, 0.86, 0.66), 0.8, 1.7)
	b.b(M["glass"], Vector3(0.0, 1.85, 0.42), Vector3(w - 0.04, 1.36, 0.012))
	for e in [-1.0, 1.0]:
		b.b(M["dark"], Vector3(e * (w * 0.5 + 0.02), 1.85, 0.33), Vector3(0.06, 1.48, 0.24))
		b.b(M["dark"], Vector3(0.0, 1.85 + e * 0.71, 0.33), Vector3(w + 0.1, 0.06, 0.24))
		b.c(M["brass"], Vector3(e * (w * 0.5 - 0.08), 1.2, 0.435), 0.02, 0.03, ALONG_Z, "cyl8") # lock studs
	b.b(M["amber"], Vector3(0.0, 2.515, 0.3), Vector3(w - 0.2, 0.012, 0.03))
	_label(car, node, "OPTICS // MUZZLE", Vector3(0.0, 2.72, 0.12), 0.0026, Color(1.0, 0.75, 0.3, 0.95))
	_label(car, node, "SPECIAL ORDER  //  ASK AT THE COUNTER", Vector3(0.0, 1.0, 0.12), 0.0012, Color(0.6, 0.95, 1.0, 0.85))
	# [file, x, y, yaw]
	var items := [
		["Accessories/Scope_1", -0.32, 2.36], ["Accessories/Scope_2", -0.32, 2.14], ["Accessories/Scope_3", -0.32, 1.92],
		["Accessories/Silencer_long", 0.36, 2.38], ["Accessories/Silencer_1", 0.38, 2.22], ["Accessories/Silencer_2", 0.38, 2.06], ["Accessories/Silencer_Short", 0.42, 1.9],
		["Accessories/Stock", -0.34, 1.6], ["Accessories/Grip", 0.14, 1.56], ["Accessories/Flashlight", 0.4, 1.66], ["Accessories/Bayonet", 0.36, 1.38], ["Accessories/Bayonet_2", -0.3, 1.34],
	]
	for it in items:
		var f: String = str(it[0]).get_file()
		var x: float = it[1]
		var y: float = it[2]
		_model(node, GUNS + f + ".fbx", Vector3(x, y, 0.29), Vector3.ZERO, GUN_SCALE)
		for e in [-1.0, 1.0]: # peg pair + brass tag under each piece
			b.c(M["brass"], Vector3(x + e * 0.1, y - 0.05, 0.25), 0.006, 0.07, ALONG_Z, "cyl8")
		b.b(M["brass"], Vector3(x, y - 0.1, 0.227), Vector3(0.14, 0.025, 0.004))

## Caged floor rack of reserve rifles standing muzzle-up.
static func _reserve_rack(b, M: Dictionary, car: Node3D, node: Node3D) -> void:
	var w := 2.4
	# base trough, butt rail and notched muzzle rail
	b.b(M["mid"], Vector3(0.0, 0.14, 0.32), Vector3(w, 0.28, 0.6))
	b.b(M["rubber"], Vector3(0.0, 0.285, 0.32), Vector3(w - 0.1, 0.012, 0.5))
	b.b(M["hazard"], Vector3(0.0, 0.14, 0.624), Vector3(w, 0.2, 0.01))
	b.b(M["mid"], Vector3(0.0, 1.4, 0.03), Vector3(w, 2.3, 0.05))
	b.b(M["cyan"], Vector3(0.0, 2.48, 0.07), Vector3(w - 0.3, 0.02, 0.02))
	_lamp(node, Vector3(0.0, 2.1, 0.36), Color(0.7, 0.95, 1.0), 1.0, 2.6)
	b.b(M["mid"], Vector3(0.0, 1.12, 0.14), Vector3(w - 0.1, 0.06, 0.2))
	var guns := ["AssaultRifle_1", "AssaultRifle2_2", "Bullpup_1", "Shotgun_1", "SniperRifle_4", "AssaultRifle_3", "SubmachineGun_3", "Shotgun_3"]
	var lens := [3.10, 4.83, 5.25, 5.21, 6.34, 3.43, 4.0, 5.78]
	for i in range(guns.size()):
		var x := -w * 0.5 + 0.2 + float(i) * (w - 0.4) / float(guns.size() - 1)
		# notch block + rubber cup
		for e in [-1.0, 1.0]:
			b.b(M["light"], Vector3(x + e * 0.07, 1.12, 0.26), Vector3(0.03, 0.07, 0.1))
		b.c(M["rubber"], Vector3(x, 0.3, 0.3), 0.07, 0.03)
		var half: float = lens[i] * GUN_SCALE * 0.5
		_model(node, GUNS + str(guns[i]) + ".fbx", Vector3(x, 0.32 + half, 0.27), Vector3(-6.0, 90.0, 90.0), GUN_SCALE)
	# cage: frame, bars, mid rail, padlock
	for e in [-1.0, 1.0]:
		b.b(M["mid"], Vector3(e * (w * 0.5 + 0.03), 1.3, 0.34), Vector3(0.07, 2.6, 0.66))
	b.b(M["mid"], Vector3(0.0, 2.57, 0.34), Vector3(w + 0.13, 0.07, 0.66))
	var x := -w * 0.5 + 0.1
	while x < w * 0.5 - 0.05:
		b.c(M["steel"], Vector3(x, 1.42, 0.65), 0.011, 2.26, Vector3.ZERO, "cyl8")
		x += 0.11
	for yy in [0.32, 1.45, 2.52]:
		b.b(M["steel"], Vector3(0.0, yy, 0.65), Vector3(w, 0.04, 0.03))
	b.b(M["brass"], Vector3(0.0, 1.36, 0.68), Vector3(0.09, 0.11, 0.035))
	b.t(M["steel"], Vector3(0.0, 1.44, 0.68), 0.035, 0.008, ALONG_Z)
	b.b(M["red"], Vector3(0.75, 1.9, 0.672), Vector3(0.5, 0.2, 0.008))
	_label(car, node, "STAFF ONLY", Vector3(0.75, 1.9, 0.68), 0.0016, Color(1.0, 0.95, 0.9, 0.95))
	_label(car, node, "RESERVE STOCK", Vector3(0.0, 2.78, 0.3), 0.0028, Color(0.55, 0.95, 1.0, 0.95))

## Gunsmith bench: steel table with a vise, a stripped shotgun on a mat, parts bins, tool board and a task lamp.
static func _workbench(b, M: Dictionary, car: Node3D, node: Node3D) -> void:
	var w := 2.4
	var top := 0.94
	b.b(M["wood"], Vector3(0.0, top - 0.03, 0.4), Vector3(w, 0.06, 0.74))
	b.b(M["light"], Vector3(0.0, top - 0.065, 0.4), Vector3(w + 0.02, 0.02, 0.76))
	b.b(M["mid"], Vector3(0.0, 0.3, 0.4), Vector3(w - 0.16, 0.03, 0.62))
	for ex in [-1.0, 1.0]:
		for ez in [0.08, 0.72]:
			b.b(M["mid"], Vector3(ex * (w * 0.5 - 0.06), (top - 0.07) * 0.5, ez), Vector3(0.07, top - 0.07, 0.07))
		b.b(M["mid"], Vector3(ex * (w * 0.5 - 0.06), 0.62, 0.4), Vector3(0.05, 0.05, 0.6))
	# drawer bank under the left half
	b.b(M["dark"], Vector3(-0.62, 0.62, 0.42), Vector3(0.9, 0.52, 0.6))
	for k in range(3):
		b.b(M["mid"], Vector3(-0.62, 0.46 + 0.16 * float(k), 0.724), Vector3(0.84, 0.13, 0.012))
		b.c(M["steel"], Vector3(-0.62, 0.46 + 0.16 * float(k), 0.745), 0.01, 0.3, ALONG_X, "cyl8")
	# vise
	b.b(M["red"], Vector3(0.95, top + 0.05, 0.56), Vector3(0.2, 0.1, 0.26))
	b.b(M["red"], Vector3(0.95, top + 0.16, 0.5), Vector3(0.16, 0.14, 0.07))
	b.b(M["red"], Vector3(0.95, top + 0.16, 0.64), Vector3(0.16, 0.14, 0.05))
	b.b(M["steel"], Vector3(0.95, top + 0.215, 0.57), Vector3(0.17, 0.03, 0.2))
	b.c(M["steel"], Vector3(0.95, top + 0.13, 0.74), 0.014, 0.2, ALONG_Z, "cyl8")
	b.c(M["steel"], Vector3(0.95, top + 0.13, 0.84), 0.01, 0.2, ALONG_X, "cyl8")
	# cleaning mat, stripped shotgun, loose parts
	b.b(M["rubber"], Vector3(-0.1, top + 0.004, 0.42), Vector3(1.3, 0.008, 0.5))
	_model(node, GUNS + "Shotgun_3.fbx", Vector3(-0.1, top + 0.03, 0.4), Vector3(-90.0, 0.0, 0.0), GUN_SCALE)
	_model(node, GUNS + "Scope_2.fbx", Vector3(-0.5, top + 0.045, 0.6), Vector3(0.0, 25.0, 0.0), GUN_SCALE)
	_model(node, GUNS + "Silencer_3.fbx", Vector3(0.35, top + 0.04, 0.62), Vector3(0.0, -18.0, 0.0), GUN_SCALE)
	_model(node, GUNS + "Pistol_4.fbx", Vector3(0.52, top + 0.03, 0.3), Vector3(-90.0, 35.0, 0.0), GUN_SCALE)
	_model(node, GUNS + "Revolver_1.fbx", Vector3(-0.95, top + 0.03, 0.3), Vector3(-90.0, -20.0, 0.0), GUN_SCALE)
	_model(node, GUNS + "Tripod.fbx", Vector3(1.45, 0.0, 0.5), Vector3.ZERO, 0.75)
	_model(node, PROPS + "Lootbox.gltf", Vector3(0.55, 0.33, 0.36), Vector3(0.0, 90.0, 0.0), 0.9)
	for k in range(6): # brass on the mat
		b.c(M["brass"], Vector3(0.1 + 0.035 * float(k), top + 0.034, 0.22), 0.011, 0.055, Vector3.ZERO, "cyl8")
	b.c(M["steel"], Vector3(-1.02, top + 0.07, 0.62), 0.04, 0.14) # oil can
	b.c(M["steel"], Vector3(-1.02, top + 0.17, 0.62), 0.008, 0.08, Vector3(0.0, 0.0, 0.5), "cyl8")
	# tool board with outlined tools, parts bins on a rail
	b.b(M["light"], Vector3(0.0, 1.9, 0.035), Vector3(w, 1.3, 0.05))
	b.b(M["amber"], Vector3(0.0, 2.52, 0.1), Vector3(w - 0.3, 0.018, 0.02))
	for e in [-1.0, 1.0]:
		b.b(M["mid"], Vector3(e * (w * 0.5 + 0.02), 1.9, 0.06), Vector3(0.06, 1.36, 0.1))
		b.b(M["mid"], Vector3(0.0, 1.9 + e * 0.67, 0.06), Vector3(w + 0.1, 0.06, 0.1))
	for k in range(5): # wrenches
		var x := -1.0 + 0.17 * float(k)
		var l := 0.5 - 0.06 * float(k)
		b.b(M["dark"], Vector3(x, 2.36 - l * 0.5, 0.075), Vector3(0.04, l, 0.016))
		b.t(M["dark"], Vector3(x, 2.36, 0.075), 0.045 - 0.004 * float(k), 0.014, ALONG_Z)
		b.t(M["dark"], Vector3(x, 2.36 - l, 0.075), 0.035 - 0.003 * float(k), 0.012, ALONG_Z)
	for k in range(4): # screwdrivers
		var x := -0.1 + 0.11 * float(k)
		b.c(M["red"] if k % 2 == 0 else M["rubber"], Vector3(x, 2.28, 0.085), 0.024, 0.16, Vector3.ZERO, "cyl8")
		b.c(M["dark"], Vector3(x, 2.08, 0.085), 0.009, 0.26, Vector3.ZERO, "cyl8")
	b.b(M["wood"], Vector3(0.62, 2.16, 0.08), Vector3(0.04, 0.36, 0.03)) # mallet
	b.b(M["dark"], Vector3(0.62, 2.36, 0.09), Vector3(0.22, 0.1, 0.08))
	for k in range(3): # bore rods
		b.c(M["brass"], Vector3(0.92 + 0.07 * float(k), 2.1, 0.08), 0.008, 0.62, Vector3.ZERO, "cyl8")
		b.c(M["wood"], Vector3(0.92 + 0.07 * float(k), 2.38, 0.08), 0.018, 0.1, Vector3.ZERO, "cyl8")
	b.b(M["dark"], Vector3(0.99, 2.2, 0.07), Vector3(0.24, 0.03, 0.03))
	b.b(M["light"], Vector3(0.0, 1.52, 0.09), Vector3(w - 0.2, 0.03, 0.04))
	var bins := [M["red"], M["mid"], M["brass"], M["mid"], M["red"], M["mid"], M["brass"], M["mid"]]
	for k in range(8):
		var x := -0.98 + 0.28 * float(k)
		b.b(bins[k], Vector3(x, 1.44, 0.15), Vector3(0.22, 0.14, 0.18))
		b.b(M["felt"], Vector3(x, 1.5, 0.16), Vector3(0.18, 0.03, 0.14))
	# task lamp on a jointed arm
	b.c(M["mid"], Vector3(-1.05, top + 0.02, 0.14), 0.06, 0.04)
	b.b(M["steel"], Vector3(-1.05, top + 0.3, 0.14), Vector3(0.02, 0.56, 0.02), Vector3(0.0, 0.0, -0.2))
	b.b(M["steel"], Vector3(-0.84, top + 0.62, 0.2), Vector3(0.02, 0.5, 0.02), Vector3(0.3, 0.0, -1.1))
	b.c(M["mid"], Vector3(-0.62, top + 0.7, 0.28), 0.07, 0.1, Vector3(0.5, 0.0, 0.0))
	b.c(M["amber"], Vector3(-0.62, top + 0.655, 0.255), 0.055, 0.012, Vector3(0.5, 0.0, 0.0))
	_lamp(node, Vector3(-0.2, top + 0.75, 0.5), Color(1.0, 0.8, 0.5), 1.6, 3.2)
	_label(car, node, "GUNSMITH", Vector3(0.0, 2.72, 0.1), 0.0028, Color(1.0, 0.75, 0.3, 0.95))

# ---------------------------------------------------------------- sculpted armor (called from armory_car_1.gd)

static func _shell(variant: int) -> StandardMaterial3D:
	var cols := [Color(0.1, 0.11, 0.13), Color(0.19, 0.22, 0.15), Color(0.4, 0.34, 0.25)]
	var key := "shell%d" % (variant % 3)
	var M := _m()
	if not M.has(key):
		M[key] = TechnoSurfaces.reactor_metal(cols[variant % 3], 0.36, 0.7)
	return M[key]

## A plate carrier on a hanger: fabric vest, layered chest plate with a lit chevron, webbing, magazine pouches,
## shoulder caps, belt with hip plates; a pair of shin guards hangs on pegs underneath.
static func armor_set(parent: Node3D, pos: Vector3, trim: Color, variant: int) -> void:
	var M := _m()
	var b = Hall.Batch.new()
	b.base = Transform3D(Basis(Vector3.UP, deg_to_rad(-5.0 + float(variant % 3) * 5.0)), pos)
	var shell := _shell(variant)
	var fab: Material = M["web"]
	var lit := TechnoSurfaces.reactor_glow(Color(trim.r, trim.g, trim.b) * 2.0)
	var st: Material = M["steel"]
	# hanger
	b.t(st, Vector3(0, 2.66, 0), 0.04, 0.008, ALONG_Z)
	b.c(st, Vector3(0, 2.57, 0), 0.007, 0.12, Vector3.ZERO, "cyl8")
	b.c(st, Vector3(0, 2.51, 0), 0.012, 0.5, ALONG_X, "cyl8")
	# fabric vest with rounded flanks, shoulder straps, back collar
	b.b(fab, Vector3(0, 2.13, 0), Vector3(0.44, 0.62, 0.15))
	for e in [-1.0, 1.0]:
		b.c(fab, Vector3(e * 0.22, 2.13, 0), 0.075, 0.62)
		b.b(fab, Vector3(e * 0.155, 2.47, 0), Vector3(0.1, 0.09, 0.16))
		b.b(st, Vector3(e * 0.155, 2.42, 0.082), Vector3(0.06, 0.025, 0.012))
	b.b(shell, Vector3(0, 2.5, -0.07), Vector3(0.22, 0.12, 0.035))
	# chest plate: base plate, raised centre plate with chamfer strips, lit chevron + status bar
	b.b(shell, Vector3(0, 2.26, 0.085), Vector3(0.38, 0.3, 0.035))
	b.b(shell, Vector3(0, 2.27, 0.108), Vector3(0.27, 0.21, 0.022))
	for e in [-1.0, 1.0]:
		b.b(shell, Vector3(e * 0.165, 2.385, 0.1), Vector3(0.12, 0.035, 0.03), Vector3(0.0, 0.0, -e * 0.6))
		b.b(lit, Vector3(e * 0.036, 2.275, 0.121), Vector3(0.085, 0.012, 0.005), Vector3(0.0, 0.0, e * 0.55))
		b.c(st, Vector3(e * 0.165, 2.15, 0.105), 0.01, 0.012, ALONG_Z, "cyl8")
	b.b(lit, Vector3(0.085, 2.345, 0.121), Vector3(0.05, 0.01, 0.005))
	# webbing rows + three magazine pouches with flaps and snaps
	for k in range(3):
		b.b(st if k == 1 else shell, Vector3(0, 2.07 - 0.05 * float(k), 0.078), Vector3(0.42, 0.018, 0.008))
	for k in range(3):
		var px := -0.125 + 0.125 * float(k)
		b.b(shell, Vector3(px, 1.95, 0.1), Vector3(0.105, 0.17, 0.05))
		b.b(fab, Vector3(px, 2.02, 0.104), Vector3(0.109, 0.05, 0.05))
		b.c(M["brass"], Vector3(px, 2.005, 0.131), 0.009, 0.006, ALONG_Z, "cyl8")
	# side panels + buckles
	for e in [-1.0, 1.0]:
		b.b(shell, Vector3(e * 0.265, 2.03, 0.0), Vector3(0.03, 0.26, 0.15))
		b.b(st, Vector3(e * 0.283, 2.1, 0.0), Vector3(0.006, 0.03, 0.06))
		# shoulder caps (two layered lames)
		b.s(shell, Vector3(e * 0.29, 2.44, 0.0), Vector3(0.19, 0.09, 0.22), Vector3(0.0, 0.0, -e * 0.4))
		b.s(shell, Vector3(e * 0.325, 2.385, 0.0), Vector3(0.16, 0.07, 0.2), Vector3(0.0, 0.0, -e * 0.75))
		b.b(lit, Vector3(e * 0.31, 2.415, 0.103), Vector3(0.06, 0.01, 0.005), Vector3(0.0, 0.0, -e * 0.5))
	# belt, buckle, hip plates, centre plate
	b.b(fab, Vector3(0, 1.775, 0), Vector3(0.5, 0.065, 0.17))
	b.b(st, Vector3(0, 1.775, 0.09), Vector3(0.07, 0.05, 0.014))
	for e in [-1.0, 1.0]:
		b.b(shell, Vector3(e * 0.165, 1.64, 0.075), Vector3(0.15, 0.22, 0.028), Vector3(-0.08, 0.0, e * 0.07))
		b.b(lit, Vector3(e * 0.165, 1.55, 0.091), Vector3(0.09, 0.01, 0.005), Vector3(0.0, 0.0, e * 0.07))
		b.b(fab, Vector3(e * 0.165, 1.755, 0.085), Vector3(0.04, 0.05, 0.01))
	b.b(shell, Vector3(0, 1.66, 0.08), Vector3(0.1, 0.16, 0.025))
	# shin guards on two pegs
	for e in [-1.0, 1.0]:
		var gx: float = e * 0.12
		b.c(st, Vector3(gx, 1.33, -0.04), 0.008, 0.14, ALONG_Z, "cyl8")
		b.b(fab, Vector3(gx, 1.27, 0.02), Vector3(0.02, 0.12, 0.01))
		b.s(shell, Vector3(gx, 1.2, 0.035), Vector3(0.13, 0.13, 0.07))
		b.b(shell, Vector3(gx, 0.98, 0.02), Vector3(0.105, 0.36, 0.035), Vector3(0.0, 0.0, e * 0.03))
		b.b(shell, Vector3(gx, 0.98, 0.042), Vector3(0.05, 0.32, 0.02))
		b.b(lit, Vector3(gx, 0.98, 0.054), Vector3(0.01, 0.2, 0.005))
		for yy in [1.08, 0.88]:
			b.b(fab, Vector3(gx, yy, 0.0), Vector3(0.12, 0.03, 0.03))
	b.commit(parent, "ArmorSet")

## A combat helmet on the shelf: dome, brow ridge, wrap-round lit visor, jaw guard, ear cups, crest and antenna.
static func helmet(parent: Node3D, pos: Vector3, trim: Color, variant: int) -> void:
	var M := _m()
	var b = Hall.Batch.new()
	b.base = Transform3D(Basis(Vector3.UP, deg_to_rad(-12.0 + float(variant) * 7.0)), pos)
	var shell := _shell(variant)
	var lit := TechnoSurfaces.reactor_glow(Color(trim.r, trim.g, trim.b) * 2.2)
	b.s(shell, Vector3(0, 0.155, 0.0), Vector3(0.3, 0.29, 0.345))
	b.s(shell, Vector3(0, 0.205, 0.045), Vector3(0.305, 0.085, 0.3))
	b.s(lit, Vector3(0, 0.135, 0.085), Vector3(0.265, 0.085, 0.2))
	b.s(M["rubber"], Vector3(0, 0.055, 0.065), Vector3(0.22, 0.14, 0.22))
	b.c(shell, Vector3(0, 0.115, -0.01), 0.062, 0.325, ALONG_X)
	b.b(shell, Vector3(0, 0.3, -0.03), Vector3(0.022, 0.05, 0.24))
	b.t(M["rubber"], Vector3(0, 0.012, 0.0), 0.11, 0.02)
	b.c(M["steel"], Vector3(0.1, 0.3, -0.05), 0.005, 0.18, Vector3(-0.2, 0.0, 0.0), "cyl8")
	b.commit(parent, "Helmet")
