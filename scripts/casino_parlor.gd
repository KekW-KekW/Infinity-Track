extends RefCounted
## The Casino Car's room (casino_car_1): a retro-futuristic rail parlor modelled after the two reference pictures (top-down plan:
## entrance airlock left, blackjack top-left, roulette centre-right, velvet booths top-right and bottom-left, cocktail tables
## bottom-right, EXIT airlock right; wide view: barrel-vaulted wood-and-brass ceiling with skylights onto a starry night, crimson
## drapes, brass sconces and lanterns, cyan / magenta neon tubes along the upper trim, an illuminated EXIT over a steel bulkhead).
## Built with the pirate geometry kit in hall metres: x across the car (-HW..HW, plan "top" wall = -x), z along it (entrance end
## +ZE, exit end -ZE). The whole hall node is scaled by casino_car_scale. Tables, chairs and people are added by the car script.

const Kit := preload("res://scripts/pirate_kit.gd")
const M := preload("res://scripts/casino_materials.gd")
const Flora := preload("res://scripts/pirate_flora.gd")

const HW := 7.0
const ZE := 12.0
const WALL_TOP := 3.55
const RISE := 2.55
const CHAMFER := 1.2
const DOOR_HW := 1.2
const DOOR_H := 2.65
const VEST_LEN := 4.6
const VEST_HW := 2.2
const VEST_H := 3.0
## Window bays along both long walls (centre z, width).
const WINDOWS := [7.85, 4.65, -4.65, -7.85]
const WIN_W := 2.3
const SILL := 1.05
const HEAD := 2.75
## Pilasters / vault ribs.
const RIBS := [10.8, 9.45, 6.25, 3.05, 0.0, -3.05, -6.25, -9.45, -10.8]
## Vault regions (arc parameter: 0 = wall top on +x, PI = on -x).
const T_COVE := 0.34
const T_CROWN := 1.22

var car: Node3D
var hall: Node3D
var k: Kit
var solids: StaticBody3D
var exit_leaves: Array[Node3D] = []
var entry_leaves: Array[Node3D] = []
var lights_warm: Array[Light3D] = []
var lights_neon: Array[OmniLight3D] = []
var lantern_lights: Array[Light3D] = []
var exit_sign_label: Label3D
## NPC seats in hall metres: {pos, yaw, kind} (kind "booth" or "lounge"); a seated model's root goes at pos.
var seats: Array[Dictionary] = []
var clock_hand_m: Node3D
var clock_hand_h: Node3D
var sign_font: Font
var _rng := RandomNumberGenerator.new()

func build(owner_car: Node3D, parent: Node3D, font: Font) -> void:
	car = owner_car
	hall = parent
	sign_font = font
	_rng.seed = 7741
	M.register()
	k = Kit.new()
	solids = StaticBody3D.new()
	solids.name = "ParlorSolids"
	hall.add_child(solids)
	_floor()
	_long_walls()
	_corners()
	_end_wall(ZE, false)
	_end_wall(-ZE, true)
	_vault()
	_cornice_neon()
	_vestibule(true)
	_vestibule(false)
	_booths(Vector2(-HW, -2.0), -1.0, true)
	_booths(Vector2(HW, 2.0), 1.0, false)
	_cocktail(Vector2(5.65, -2.3))
	_cocktail(Vector2(5.65, -7.0))
	_plant(Vector3(-5.75, 0, 10.4), 1.0)
	_plant(Vector3(-5.6, 0, -0.75), 0.9)
	_plant(Vector3(5.75, 0, 0.75), 0.95)
	_plant(Vector3(5.75, 0, -10.2), 1.05)
	_cooler(Vector3(-2.25, 0, ZE - 0.42), PI)
	_cooler(Vector3(-2.6, 0, -ZE + 0.42), 0.0)
	_cooler(Vector3(2.6, 0, -ZE + 0.42), 0.0)
	_cabinet(Vector3(4.3, 0, -ZE + 0.45))
	_lanterns()
	var meshes := k.commit(hall, true, "Casino")
	for mi in meshes:
		var nm := String(mi.name)
		if nm.contains("glass") or nm.contains("neon") or nm.contains("lamp") or nm.contains("bottle") or nm.contains("acrylic"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif nm.contains("wallpaper") or nm.contains("wood_light"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	k.commit_solids(solids)

# ---------------------------------------------------------------- helpers

func _box_solid(pos: Vector3, size: Vector3, yaw: float = 0.0) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	cs.rotation.y = yaw
	solids.add_child(cs)

func _cyl_solid(pos: Vector3, r: float, h: float) -> void:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	cs.position = pos + Vector3(0, h * 0.5, 0)
	solids.add_child(cs)

func _light(pos: Vector3, col: Color, energy: float, rng: float, shadow: bool = false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.2
	l.shadow_enabled = shadow
	if shadow:
		l.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
		l.shadow_bias = 0.08
	hall.add_child(l)
	return l

func label(parent: Node3D, text: String, pos: Vector3, col: Color, size: int, pixel: float, outline: Color = Color(0, 0, 0, 0)) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.modulate = col
	l.font_size = size
	l.pixel_size = pixel
	l.outline_size = 0 if outline.a <= 0.0 else 8
	l.outline_modulate = outline
	l.double_sided = false
	if sign_font != null:
		l.font = sign_font
	parent.add_child(l)
	return l

## Rounded-rectangle path in a plane (centre c, half sizes along axes a / b, corner radius r).
static func round_rect(c: Vector3, a: Vector3, b: Vector3, ha: float, hb: float, r: float, per_corner: int = 5) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var corners := [Vector2(ha - r, hb - r), Vector2(-ha + r, hb - r), Vector2(-ha + r, -hb + r), Vector2(ha - r, -hb + r)]
	for ci in 4:
		var cc: Vector2 = corners[ci]
		for q in per_corner + 1:
			var ang := ci * PI * 0.5 + q * PI * 0.5 / per_corner
			var p := cc + Vector2(cos(ang), sin(ang)) * r
			pts.append(c + a * p.x + b * p.y)
	return pts

## Point on the vault arc (t in 0..PI), inset `d` toward the centre.
static func arc_pt(t: float, z: float, d: float = 0.0) -> Vector3:
	var x := HW * cos(t)
	var y := WALL_TOP + RISE * sin(t)
	var n := Vector2(cos(t) / HW, sin(t) / RISE).normalized()
	return Vector3(x - n.x * d, y - n.y * d, z)

# ---------------------------------------------------------------- floor

func _floor() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Carpet"
	var pm := PlaneMesh.new()
	pm.size = Vector2(HW * 2.0, ZE * 2.0)
	pm.subdivide_width = 8
	pm.subdivide_depth = 12
	mi.mesh = pm
	var cm := ShaderMaterial.new()
	cm.shader = load(M.SH + "carpet.gdshader")
	var s: float = hall.scale.x
	cm.set_shader_parameter("border_rect", Vector4(-HW * s, -ZE * s, HW * s, ZE * s))
	cm.set_shader_parameter("border_w", 0.42 * s)
	cm.set_shader_parameter("tile", 1.15 * s)
	mi.material_override = cm
	mi.position.y = 0.002
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hall.add_child(mi)
	_box_solid(Vector3(0, -0.2, 0), Vector3(HW * 2.0 + 0.4, 0.4, (ZE + VEST_LEN) * 2.0 + 0.6))
	# skirting under the wainscot all round
	k.tint = Color(1, 1, 1)

# ---------------------------------------------------------------- long walls

func _long_walls() -> void:
	for side: float in [-1.0, 1.0]:
		var x := side * HW
		var z0 := -(ZE - CHAMFER)
		var z1 := ZE - CHAMFER
		var len := z1 - z0
		var n := Vector3(-side, 0, 0)
		# structure (collision) behind everything
		_box_solid(Vector3(x + side * 0.15, 2.5, 0), Vector3(0.3, 5.0, len))
		# wainscot: walnut field with raised mahogany frames every ~1.05 m, brass chair rail on top
		k.box(M.WOOD_DARK, Vector3(x + side * 0.03, 0.5, 0), Vector3(0.06, 1.0, len), Basis.IDENTITY, 2, 0.005)
		k.box(M.WOOD, Vector3(x - side * 0.02, 0.06, 0), Vector3(0.06, 0.12, len), Basis.IDENTITY, 2, 0.01)
		var panels := int(len / 1.05)
		var pw := len / panels
		for i in panels:
			var zc := z0 + (i + 0.5) * pw
			_raised_panel(Vector3(x - side * 0.005, 0.56, zc), n, pw - 0.16, 0.62)
		k.box(M.BRASS, Vector3(x - side * 0.035, SILL - 0.06, 0), Vector3(0.05, 0.05, len), Basis.IDENTITY, 2, 0.012)
		k.box(M.WOOD, Vector3(x - side * 0.01, SILL - 0.1, 0), Vector3(0.07, 0.06, len), Basis.IDENTITY, 2, 0.01)
		# upper wall: wallpaper between window frames, header above the windows
		var cuts: Array = []
		for wz: float in WINDOWS:
			cuts.append(Vector2(wz - WIN_W * 0.5, wz + WIN_W * 0.5))
		cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var zz := z0
		for cut: Vector2 in cuts:
			_wall_paper(x, side, zz, cut.x, SILL, HEAD)
			zz = cut.y
		_wall_paper(x, side, zz, z1, SILL, HEAD)
		_wall_paper(x, side, z0, z1, HEAD, WALL_TOP)
		for wz: float in WINDOWS:
			_window(x, side, wz)
		# pilasters with sconces
		for rz: float in RIBS:
			if absf(rz) > ZE - CHAMFER - 0.1 or absf(rz) < 0.01:
				continue
			_pilaster(x, side, rz)
		# centre pier: framed neon chip emblem over a brass plaque
		_chip_emblem(Vector3(x - side * 0.06, 2.05, 0.0), n, 0.62, true)
		for dz2: float in [-1.75, 1.75]:
			_chip_emblem(Vector3(x - side * 0.03, 2.2, dz2), n, 0.2, true)
		k.box(M.BRASS, Vector3(x - side * 0.03, 1.32, 0.0), Vector3(0.03, 0.16, 0.9), Basis.IDENTITY, 2, 0.01)
		var pl := label(hall, "ORIENT  LINE  -  PARLOR  CAR", Vector3(x - side * 0.05, 1.32, 0.0), Color(0.12, 0.07, 0.02), 40, 0.0035)
		pl.rotation.y = -side * PI * 0.5

func _raised_panel(c: Vector3, n: Vector3, w: float, h: float) -> void:
	var along := Vector3(0, 0, 1)
	var fw := 0.06
	k.box(M.WOOD, c + n * 0.012 + Vector3(0, h * 0.5 - fw * 0.5, 0), Vector3(0.03, fw, w), Basis.IDENTITY, 2, 0.01)
	k.box(M.WOOD, c + n * 0.012 - Vector3(0, h * 0.5 - fw * 0.5, 0), Vector3(0.03, fw, w), Basis.IDENTITY, 2, 0.01)
	k.box(M.WOOD, c + n * 0.012 + along * (w * 0.5 - fw * 0.5), Vector3(0.03, h - fw * 2.0, fw), Basis.IDENTITY, 1, 0.01)
	k.box(M.WOOD, c + n * 0.012 - along * (w * 0.5 - fw * 0.5), Vector3(0.03, h - fw * 2.0, fw), Basis.IDENTITY, 1, 0.01)
	k.box(M.WOOD_LIGHT, c + n * 0.008, Vector3(0.02, h - fw * 2.0, w - fw * 2.0), Basis.IDENTITY, 1, 0.004)

func _wall_paper(x: float, side: float, z0: float, z1: float, y0: float, y1: float) -> void:
	if z1 - z0 < 0.01 or y1 - y0 < 0.01:
		return
	var px := x - side * 0.002
	var a := Vector3(px, y0, z0)
	var b := Vector3(px, y0, z1)
	var c := Vector3(px, y1, z1)
	var d := Vector3(px, y1, z0)
	k.quad(M.WALLPAPER, a, b, c, d, Vector3(-side, 0, 0), Vector3(0, 0, 1))

func _window(x: float, side: float, wz: float) -> void:
	var n := Vector3(-side, 0, 0)
	var hw := WIN_W * 0.5
	var gx := x + side * 0.06
	# glass (two lights: main pane and transom)
	k.quad(M.GLASS, Vector3(gx, SILL, wz - hw), Vector3(gx, SILL, wz + hw), Vector3(gx, HEAD, wz + hw), Vector3(gx, HEAD, wz - hw), n, Vector3(0, 0, 1))
	# reveal (jambs, sill, head) in mahogany
	var rx := x + side * 0.02
	k.box(M.WOOD, Vector3(rx, SILL - 0.02, wz), Vector3(0.12, 0.06, WIN_W + 0.1), Basis.IDENTITY, 2, 0.01)
	k.box(M.WOOD, Vector3(x - side * 0.03, SILL - 0.05, wz), Vector3(0.14, 0.04, WIN_W + 0.3), Basis.IDENTITY, 2, 0.01)
	k.box(M.WOOD, Vector3(rx, HEAD + 0.02, wz), Vector3(0.12, 0.06, WIN_W + 0.1), Basis.IDENTITY, 2, 0.01)
	for e: float in [-1.0, 1.0]:
		k.box(M.WOOD, Vector3(rx, (SILL + HEAD) * 0.5, wz + e * (hw + 0.03)), Vector3(0.12, HEAD - SILL, 0.07), Basis.IDENTITY, 1, 0.01)
	# brass glazing bars: transom + centre post in the transom
	var ty := HEAD - 0.42
	k.box(M.BRASS, Vector3(gx - side * 0.01, ty, wz), Vector3(0.03, 0.035, WIN_W), Basis.IDENTITY, 2, 0.008)
	k.box(M.BRASS, Vector3(gx - side * 0.01, (ty + HEAD) * 0.5, wz), Vector3(0.03, HEAD - ty, 0.03), Basis.IDENTITY, 1, 0.008)
	# outer architrave
	k.box(M.WOOD_DARK, Vector3(x - side * 0.02, HEAD + 0.1, wz), Vector3(0.05, 0.12, WIN_W + 0.36), Basis.IDENTITY, 2, 0.01)
	# drapes and valance
	_valance(x, side, wz)
	for e: float in [-1.0, 1.0]:
		_drape(x, side, wz, e)
	# rod and finials
	var rod_x := x - side * 0.16
	k.cyl(M.BRASS, Vector3(rod_x, HEAD + 0.28, wz - hw - 0.28), Vector3(rod_x, HEAD + 0.28, wz + hw + 0.28), 0.018, 0.018, 8, true)
	for e: float in [-1.0, 1.0]:
		k.ball(M.BRASS, Vector3(rod_x, HEAD + 0.28, wz + e * (hw + 0.31)), Vector3(0.04, 0.04, 0.04), 8, 5)

## Velvet drape hanging from the rod on one side of a window, gathered by a tasselled tieback.
func _drape(x: float, side: float, wz: float, e: float) -> void:
	var hw := WIN_W * 0.5
	var outer := wz + e * (hw + 0.2)
	var top := HEAD + 0.26
	var bot := 0.12
	var tie := 1.32
	var wall_off := 0.2
	var pf := func(u: float, v: float) -> Vector3:
		var y := lerpf(top, bot, v)
		var w_top := 0.62
		var w_tie := 0.22
		var w_bot := 0.42
		var w: float
		if y > tie:
			var f := (top - y) / (top - tie)
			w = lerpf(w_top, w_tie, f * f * (3.0 - 2.0 * f))
		else:
			var f2 := (tie - y) / (tie - bot)
			w = lerpf(w_tie, w_bot, sqrt(f2))
		var along := outer - e * u * w
		var folds := 6.0
		var depth := 0.035 + 0.05 * (1.0 - w / w_top)
		var off := wall_off + sin(u * TAU * folds + v * 0.6) * depth + (0.06 if absf(y - tie) < 0.25 else 0.0) * (1.0 - absf(y - tie) / 0.25)
		return Vector3(x - side * off, y, along)
	k.tint = Color(1, 1, 1)
	k.surf(M.VELVET, 36, 18, pf, Vector2(1.0, 3.0), Vector3(x + side * 2.0, 1.5, wz))
	# tieback cord with tassel
	var tz := outer - e * 0.15
	var tx := x - side * 0.3
	k.ring(M.BRASS, Vector3(tx, tie, tz), Vector3(0, 1, 0), 0.17, 0.012, 12, 5, 0.6)
	k.lathe(M.BRASS, Vector3(tx - side * 0.02, tie - 0.32, tz + e * 0.12), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.045, 0.02), Vector2(0.035, 0.16), Vector2(0.012, 0.22), Vector2(0.0, 0.24)]), 10)

func _valance(x: float, side: float, wz: float) -> void:
	var hw := WIN_W * 0.5 + 0.26
	var top := HEAD + 0.36
	var pf := func(u: float, v: float) -> Vector3:
		var z := wz - hw + u * hw * 2.0
		var scallop := absf(sin(u * PI * 3.0))
		var drop := 0.18 + 0.2 * scallop
		var y := top - v * drop
		var off := 0.24 + 0.05 * sin(v * PI) * scallop + 0.015 * sin(u * TAU * 18.0)
		return Vector3(x - side * off, y, z)
	k.surf(M.VELVET, 48, 6, pf, Vector2(2.8, 0.5), Vector3(x + side * 2.0, 2.5, wz))
	# gold fringe along the scalloped hem
	var fringe := PackedVector3Array()
	for i in 49:
		fringe.append(pf.call(i / 48.0, 1.0) + Vector3(0, -0.01, 0))
	k.tube(M.BRASS, fringe, 0.012, 0.012, 5)

func _pilaster(x: float, side: float, z: float) -> void:
	var n := Vector3(-side, 0, 0)
	var px := x - side * 0.06
	k.box(M.WOOD, Vector3(px, (SILL + WALL_TOP) * 0.5 - 0.2, z), Vector3(0.12, WALL_TOP - SILL - 0.4, 0.3), Basis.IDENTITY, 1, 0.015)
	k.box(M.WOOD_DARK, Vector3(px - side * 0.04, (SILL + WALL_TOP) * 0.5 - 0.2, z), Vector3(0.06, WALL_TOP - SILL - 0.6, 0.18), Basis.IDENTITY, 1, 0.01)
	k.box(M.WOOD, Vector3(px - side * 0.01, SILL + 0.06, z), Vector3(0.16, 0.12, 0.36), Basis.IDENTITY, 2, 0.015)
	# brass sconce: back plate, arm, glass tube shade
	var sy := 2.12
	k.box(M.BRASS, Vector3(x - side * 0.13, sy, z), Vector3(0.025, 0.34, 0.12), Basis.IDENTITY, 1, 0.01)
	var sx := x - side * 0.27
	k.cyl(M.BRASS, Vector3(x - side * 0.13, sy - 0.1, z), Vector3(sx, sy - 0.1, z), 0.014, 0.014, 6, false)
	k.lathe(M.BRASS, Vector3(sx, sy - 0.2, z), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.055, 0.02), Vector2(0.06, 0.07), Vector2(0.04, 0.09)]), 12)
	k.lathe(M.LAMP, Vector3(sx, sy - 0.11, z), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.05, 0.0), Vector2(0.052, 0.26), Vector2(0.044, 0.3), Vector2(0.0, 0.3)]), 12)
	k.lathe(M.BRASS, Vector3(sx, sy + 0.18, z), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.06, 0.0), Vector2(0.03, 0.06), Vector2(0.0, 0.08)]), 12)
	lights_warm.append(_light(Vector3(sx - side * 0.1, sy + 0.05, z), Color(1.0, 0.7, 0.42), 0.55, 3.2))

## Round neon "chip" emblem in a brass ring on a dark glass back, facing `n`.
func _chip_emblem(c: Vector3, n: Vector3, r: float, framed: bool) -> void:
	var b := Kit._up_to(n)
	if framed:
		k.lathe(M.BRASS, c - n * 0.02, PackedVector2Array([Vector2(0.0, 0.0), Vector2(r + 0.08, 0.0), Vector2(r + 0.08, 0.03), Vector2(r + 0.02, 0.05), Vector2(0.0, 0.05)]), 32, b)
		k.lathe(M.SIGN_GLASS, c - n * 0.0, PackedVector2Array([Vector2(0.0, 0.0), Vector2(r, 0.0), Vector2(r, 0.02), Vector2(0.0, 0.02)]), 32, b)
	k.ring(M.NEON_CYAN, c + n * 0.06, n, r * 0.82, 0.016, 40, 6)
	k.ring(M.NEON_MAGENTA, c + n * 0.06, n, r * 0.45, 0.014, 32, 6)
	var t := b.x
	var u := b.z
	for i in 8:
		var a := i * TAU / 8.0
		var d := t * cos(a) + u * sin(a)
		k.cyl(M.NEON_MAGENTA, c + n * 0.06 + d * r * 0.56, c + n * 0.06 + d * r * 0.72, 0.016, 0.016, 6, true)
	var l := OmniLight3D.new()
	l.position = c + n * 0.35
	l.light_color = Color(0.6, 0.4, 1.0)
	l.light_energy = 0.35
	l.omni_range = 2.6
	hall.add_child(l)
	lights_neon.append(l)

# ---------------------------------------------------------------- corners

func _corners() -> void:
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var a := Vector3(sx * HW, 0, sz * (ZE - CHAMFER))
			var b := Vector3(sx * (HW - CHAMFER), 0, sz * ZE)
			var mid := (a + b) * 0.5
			var d := (b - a)
			var l := d.length()
			var yaw := atan2(-d.z, d.x)
			var bas := Basis(Vector3.UP, yaw)
			var n := Vector3(-sx, 0, -sz).normalized()
			_box_solid(mid - n * 0.15 + Vector3(0, 2.5, 0), Vector3(l + 0.3, 5.0, 0.3), yaw)
			k.box(M.WOOD_DARK, mid + Vector3(0, 0.5, 0) - n * 0.02, Vector3(l, 1.0, 0.05), bas, 0, 0.005)
			_raised_panel_rot(mid + Vector3(0, 0.56, 0) + n * 0.01, bas, l - 0.16, 0.62)
			k.box(M.BRASS, mid + Vector3(0, SILL - 0.06, 0) + n * 0.02, Vector3(l, 0.05, 0.05), bas, 0, 0.012)
			k.quad(M.WALLPAPER, a + Vector3(0, SILL, 0) + n * 0.005, b + Vector3(0, SILL, 0) + n * 0.005, b + Vector3(0, WALL_TOP - 0.42, 0) + n * 0.005, a + Vector3(0, WALL_TOP - 0.42, 0) + n * 0.005, n, d / l)
			# magenta neon upright and a brass frame on the corner panel (plan view)
			k.cyl(M.NEON_MAGENTA, mid + Vector3(0, SILL + 0.25, 0) + n * 0.06, mid + Vector3(0, WALL_TOP - 0.6, 0) + n * 0.06, 0.018, 0.018, 6, true)
			for e: float in [-1.0, 1.0]:
				k.box(M.BRASS, mid + d / l * e * (l * 0.5 - 0.06) + Vector3(0, (SILL + WALL_TOP - 0.42) * 0.5, 0) + n * 0.02, Vector3(0.04, WALL_TOP - 0.42 - SILL, 0.04), bas, 1, 0.01)
			var nl := OmniLight3D.new()
			nl.position = mid + Vector3(0, 2.2, 0) + n * 0.5
			nl.light_color = Color(1.0, 0.25, 0.75)
			nl.light_energy = 0.5
			nl.omni_range = 3.0
			hall.add_child(nl)
			lights_neon.append(nl)
			# ceiling ledge over the corner triangle
			var tri_c := Vector3(sx * (HW - CHAMFER * 0.33), WALL_TOP - 0.21, sz * (ZE - CHAMFER * 0.33))
			k.box(M.WOOD, tri_c, Vector3(CHAMFER * 0.9, 0.47, CHAMFER * 0.9), Basis.IDENTITY, 0, 0.02)

func _raised_panel_rot(c: Vector3, bas: Basis, w: float, h: float) -> void:
	var fw := 0.06
	var along := bas.x
	k.box(M.WOOD, c + Vector3(0, h * 0.5 - fw * 0.5, 0), Vector3(w, fw, 0.03), bas, 0, 0.01)
	k.box(M.WOOD, c - Vector3(0, h * 0.5 - fw * 0.5, 0), Vector3(w, fw, 0.03), bas, 0, 0.01)
	k.box(M.WOOD, c + along * (w * 0.5 - fw * 0.5), Vector3(fw, h - fw * 2.0, 0.03), bas, 1, 0.01)
	k.box(M.WOOD, c - along * (w * 0.5 - fw * 0.5), Vector3(fw, h - fw * 2.0, 0.03), bas, 1, 0.01)
	k.box(M.WOOD_LIGHT, c - bas.z * 0.004, Vector3(w - fw * 2.0, h - fw * 2.0, 0.02), bas, 1, 0.004)

# ---------------------------------------------------------------- end walls

func _end_wall(z: float, is_exit: bool) -> void:
	var sz := signf(z)
	var n := Vector3(0, 0, -sz)
	var x_in := HW - CHAMFER
	# structure around the door opening
	_box_solid(Vector3(-(x_in + DOOR_HW) * 0.5, 2.5, z + sz * 0.15), Vector3(x_in - DOOR_HW, 5.0, 0.3))
	_box_solid(Vector3((x_in + DOOR_HW) * 0.5, 2.5, z + sz * 0.15), Vector3(x_in - DOOR_HW, 5.0, 0.3))
	_box_solid(Vector3(0, (DOOR_H + 6.5) * 0.5, z + sz * 0.15), Vector3(DOOR_HW * 2.0, 6.5 - DOOR_H, 0.3))
	for e: float in [-1.0, 1.0]:
		var xa := e * DOOR_HW
		var xb := e * x_in
		var xc := (xa + xb) * 0.5
		var w := absf(xb - xa)
		k.box(M.WOOD_DARK, Vector3(xc, 0.5, z + sz * 0.03), Vector3(w, 1.0, 0.06), Basis.IDENTITY, 0, 0.005)
		var panels := maxi(int(w / 1.05), 1)
		for i in panels:
			var pc := xa + e * (i + 0.5) * w / panels
			_raised_panel_rot(Vector3(pc, 0.56, z - sz * 0.005), Basis(Vector3.UP, 0.0 if sz < 0 else PI), w / panels - 0.16, 0.62)
		k.box(M.BRASS, Vector3(xc, SILL - 0.06, z - sz * 0.035), Vector3(w, 0.05, 0.05), Basis.IDENTITY, 0, 0.012)
		k.quad(M.WALLPAPER, Vector3(xa, SILL, z - sz * 0.002), Vector3(xb, SILL, z - sz * 0.002), Vector3(xb, WALL_TOP - 0.42, z - sz * 0.002), Vector3(xa, WALL_TOP - 0.42, z - sz * 0.002), n, Vector3(1, 0, 0))
		# framed notices beside the door (plan: pinned papers by the EXIT)
		if is_exit:
			for q in 2:
				var nx := e * (DOOR_HW + 0.75 + q * 0.62)
				var ny := 1.75 - q * 0.22
				k.box(M.WOOD_DARK, Vector3(nx, ny, z - sz * 0.02), Vector3(0.44, 0.58, 0.03), Basis.IDENTITY, 0, 0.008)
				k.box(M.PAPER, Vector3(nx, ny, z - sz * 0.04), Vector3(0.36, 0.5, 0.01), Basis.IDENTITY, 0, 0.002)
				for ln in 6:
					k.box(M.BLACK, Vector3(nx - 0.02, ny + 0.17 - ln * 0.055, z - sz * 0.046), Vector3(0.26 - (ln % 3) * 0.05, 0.012, 0.002), Basis.IDENTITY, 0, 0.0)
	# wallpaper over the door up to the cornice, lunette above
	k.quad(M.WALLPAPER, Vector3(-DOOR_HW, DOOR_H, z - sz * 0.002), Vector3(DOOR_HW, DOOR_H, z - sz * 0.002), Vector3(DOOR_HW, WALL_TOP - 0.42, z - sz * 0.002), Vector3(-DOOR_HW, WALL_TOP - 0.42, z - sz * 0.002), n, Vector3(1, 0, 0))
	_lunette(z, sz)
	_bulkhead(z, sz, is_exit)

## Flat end-wall infill under the vault, with a round clock (exit end) or a neon chip emblem (entrance end).
func _lunette(z: float, sz: float) -> void:
	var n := Vector3(0, 0, -sz)
	var segs := 28
	for i in segs:
		var t0 := PI * i / segs
		var t1 := PI * (i + 1) / segs
		var p0 := arc_pt(t0, z - sz * 0.003)
		var p1 := arc_pt(t1, z - sz * 0.003)
		k.quad(M.WALLPAPER, Vector3(p0.x, WALL_TOP - 0.42, p0.z), Vector3(p1.x, WALL_TOP - 0.42, p1.z), p1, p0, n, Vector3(1, 0, 0))
	# cornice line across the end
	k.box(M.WOOD, Vector3(0, WALL_TOP - 0.3, z - sz * 0.08), Vector3(HW * 2.0 - CHAMFER * 2.0, 0.24, 0.16), Basis.IDENTITY, 0, 0.02)
	k.box(M.BRASS, Vector3(0, WALL_TOP - 0.43, z - sz * 0.16), Vector3(HW * 2.0 - CHAMFER * 2.0, 0.03, 0.03), Basis.IDENTITY, 0, 0.008)
	var c := Vector3(0, WALL_TOP + 1.15, z - sz * 0.03)
	if sz < 0.0:
		# brass station clock
		var b := Kit._up_to(n)
		k.lathe(M.BRASS, c, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.62, 0.0), Vector2(0.62, 0.06), Vector2(0.55, 0.1), Vector2(0.0, 0.1)]), 40, b)
		k.lathe(M.PAPER, c + n * 0.1, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.52, 0.0), Vector2(0.52, 0.01), Vector2(0.0, 0.01)]), 40, b)
		for i in 12:
			var a := i * TAU / 12.0
			var d := Vector3(sin(a), cos(a), 0)
			k.box(M.BLACK, c + n * 0.115 + d * 0.44, Vector3(0.03, 0.09 if i % 3 == 0 else 0.05, 0.01), Basis(Vector3(0, 0, 1), -a), 0, 0.0)
		clock_hand_h = Node3D.new()
		clock_hand_h.position = c + n * 0.13
		hall.add_child(clock_hand_h)
		clock_hand_m = Node3D.new()
		clock_hand_m.position = c + n * 0.14
		hall.add_child(clock_hand_m)
		var hk := Kit.new()
		hk.box(M.BLACK, Vector3(0, 0.13, 0), Vector3(0.035, 0.3, 0.008), Basis.IDENTITY, 0, 0.0)
		hk.commit(clock_hand_h, false, "ClockH")
		var mk := Kit.new()
		mk.box(M.BLACK, Vector3(0, 0.2, 0), Vector3(0.022, 0.44, 0.008), Basis.IDENTITY, 0, 0.0)
		mk.commit(clock_hand_m, false, "ClockM")
		var t := Time.get_time_dict_from_system()
		clock_hand_m.rotation.z = -TAU * float(t["minute"]) / 60.0
		clock_hand_h.rotation.z = -TAU * (float(t["hour"] % 12) + float(t["minute"]) / 60.0) / 12.0
	else:
		_chip_emblem(c, n, 0.6, true)

## Steel bulkhead frame with neon trim; the door leaves are separate nodes so the exit pair can slide open.
func _bulkhead(z: float, sz: float, is_exit: bool) -> void:
	var n := Vector3(0, 0, -sz)
	var fz := z - sz * 0.1
	k.tint = Color(1, 1, 1, 1)
	# frame: jambs + head as rounded steel, inner hazard band on the threshold
	for e: float in [-1.0, 1.0]:
		k.box(M.STEEL, Vector3(e * (DOOR_HW + 0.14), DOOR_H * 0.5 + 0.1, fz), Vector3(0.28, DOOR_H + 0.2, 0.3), Basis.IDENTITY, 1, 0.05)
		k.box(M.STEEL, Vector3(e * (DOOR_HW + 0.02), DOOR_H * 0.5, z + sz * 0.15), Vector3(0.06, DOOR_H, 0.5), Basis.IDENTITY, 1, 0.01)
	k.box(M.STEEL, Vector3(0, DOOR_H + 0.18, fz), Vector3(DOOR_HW * 2.0 + 0.56, 0.36, 0.3), Basis.IDENTITY, 0, 0.05)
	k.tint = Color(1, 1, 1, 0)
	k.box(M.STEEL, Vector3(0, 0.012, z + sz * 0.15), Vector3(DOOR_HW * 2.0, 0.024, 0.5), Basis.IDENTITY, 0, 0.004)
	k.tint = Color(1, 1, 1, 1)
	# neon arch: cyan outside, magenta inside (as in the wide picture)
	var arch_c := Vector3(0, DOOR_H * 0.5 + 0.12, fz - sz * 0.17)
	k.tube(M.NEON_CYAN, round_rect(arch_c, Vector3(1, 0, 0), Vector3(0, 1, 0), DOOR_HW + 0.24, DOOR_H * 0.5 + 0.22, 0.35, 6), 0.022, 0.022, 6, true)
	k.tube(M.NEON_MAGENTA, round_rect(arch_c, Vector3(1, 0, 0), Vector3(0, 1, 0), DOOR_HW + 0.1, DOOR_H * 0.5 + 0.08, 0.25, 6), 0.018, 0.018, 6, true)
	var nl := _light(Vector3(0, DOOR_H + 0.1, fz - sz * 0.6), Color(0.55, 0.45, 1.0), 0.9, 4.0)
	lights_neon.append(nl)
	if is_exit:
		# illuminated EXIT lightbox and an amber strip under it
		var sc := Vector3(0, DOOR_H + 0.72, fz - sz * 0.05)
		k.box(M.STEEL, sc, Vector3(1.0, 0.36, 0.14), Basis.IDENTITY, 0, 0.03)
		k.box(M.BLACK, sc - n * -0.075, Vector3(0.9, 0.28, 0.01), Basis.IDENTITY, 0, 0.0)
		k.box(M.NEON_AMBER, Vector3(0, DOOR_H + 0.42, fz - sz * 0.17), Vector3(0.7, 0.04, 0.03), Basis.IDENTITY, 0, 0.01)
		exit_sign_label = label(hall, "EXIT", sc + n * 0.082, Color(3.0, 0.35, 0.25), 120, 0.0032)
		exit_sign_label.rotation.y = 0.0 if sz < 0.0 else PI
		var el := _light(sc + n * 0.5, Color(1.0, 0.2, 0.15), 0.8, 2.8)
		lights_neon.append(el)
		# card reader / intercom box by the door
		k.box(M.STEEL, Vector3(DOOR_HW + 0.55, 1.35, z - sz * 0.06), Vector3(0.22, 0.32, 0.08), Basis.IDENTITY, 0, 0.02)
		k.box(M.SCREEN, Vector3(DOOR_HW + 0.55, 1.4, z - sz * 0.105), Vector3(0.14, 0.12, 0.01), Basis.IDENTITY, 0, 0.0)
		k.box(M.NEON_GREEN, Vector3(DOOR_HW + 0.55, 1.26, z - sz * 0.105), Vector3(0.05, 0.02, 0.01), Basis.IDENTITY, 0, 0.0)
	# sliding leaves
	for e: float in [-1.0, 1.0]:
		var leaf := Node3D.new()
		leaf.name = ("ExitLeaf" if is_exit else "EntryLeaf") + ("L" if e < 0 else "R")
		leaf.position = Vector3(e * DOOR_HW * 0.5, 0, z + sz * 0.15)
		hall.add_child(leaf)
		var lk := Kit.new()
		lk.box(M.STEEL, Vector3(0, DOOR_H * 0.5, 0), Vector3(DOOR_HW, DOOR_H, 0.1), Basis.IDENTITY, 1, 0.02)
		lk.tint = Color(1, 1, 1, 0)
		lk.box(M.STEEL, Vector3(-e * (DOOR_HW * 0.5 - 0.05), DOOR_H * 0.5, 0), Vector3(0.1, DOOR_H, 0.12), Basis.IDENTITY, 1, 0.01)
		lk.tint = Color(1, 1, 1, 1)
		# porthole
		lk.ring(M.STEEL, Vector3(0, 1.75, 0), Vector3(0, 0, 1), 0.2, 0.04, 20, 6)
		lk.lathe(M.GLASS_SKY, Vector3(0, 1.75, 0), PackedVector2Array([Vector2(0.0, -0.01), Vector2(0.2, -0.01), Vector2(0.2, 0.01), Vector2(0.0, 0.01)]), 20, Basis(Vector3.RIGHT, PI * 0.5))
		for q in 4:
			lk.box(M.STEEL, Vector3(0, 0.35 + q * 0.06, -sz * 0.06), Vector3(DOOR_HW - 0.2, 0.02, 0.01), Basis.IDENTITY, 0, 0.004)
		lk.commit(leaf, true, "Leaf")
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(DOOR_HW, DOOR_H, 0.14)
		cs.shape = sh
		cs.position = Vector3(0, DOOR_H * 0.5, 0)
		body.add_child(cs)
		leaf.add_child(body)
		if is_exit:
			exit_leaves.append(leaf)
		else:
			entry_leaves.append(leaf)
			leaf.position.x = e * DOOR_HW * 1.55 # entrance stands open
			cs.disabled = true

## Slides the exit leaves into the wall pockets.
func open_exit(on_tree: Node) -> void:
	for leaf in exit_leaves:
		var e := signf(leaf.position.x)
		var tw := on_tree.create_tween()
		tw.tween_property(leaf, "position:x", e * DOOR_HW * 1.55, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		for b in leaf.find_children("*", "CollisionShape3D", true, false):
			(b as CollisionShape3D).set_deferred("disabled", true)

# ---------------------------------------------------------------- vestibules

func _vestibule(entrance: bool) -> void:
	var sz := 1.0 if entrance else -1.0
	var z0 := sz * (ZE + 0.3)
	var z1 := sz * (ZE + 0.3 + VEST_LEN)
	var zc := (z0 + z1) * 0.5
	k.tint = Color(1, 1, 1, 1)
	# grating floor, steel walls, ribbed ceiling with a light panel
	k.box(M.GRATE, Vector3(0, 0.01, zc), Vector3(VEST_HW * 2.0, 0.02, VEST_LEN), Basis.IDENTITY, 0, 0.002)
	for e: float in [-1.0, 1.0]:
		k.box(M.STEEL, Vector3(e * (VEST_HW + 0.05), VEST_H * 0.5, zc), Vector3(0.1, VEST_H, VEST_LEN), Basis.IDENTITY, 2, 0.01)
		_box_solid(Vector3(e * (VEST_HW + 0.15), VEST_H * 0.5, zc), Vector3(0.3, VEST_H, VEST_LEN))
		for q in 4:
			var rz := lerpf(z0, z1, (q + 0.5) / 4.0)
			k.box(M.STEEL, Vector3(e * (VEST_HW - 0.04), VEST_H * 0.5, rz), Vector3(0.08, VEST_H, 0.14), Basis.IDENTITY, 1, 0.02)
			k.box(M.GRATE, Vector3(e * (VEST_HW - 0.02), 1.45, rz + sz * 0.55), Vector3(0.04, 1.6, 0.8), Basis.IDENTITY, 1, 0.01)
		k.cyl(M.STEEL, Vector3(e * (VEST_HW - 0.18), 2.6, z0), Vector3(e * (VEST_HW - 0.18), 2.6, z1), 0.06, 0.06, 10, false)
		k.cyl(M.BRASS, Vector3(e * (VEST_HW - 0.3), 2.42, z0), Vector3(e * (VEST_HW - 0.3), 2.42, z1), 0.035, 0.035, 8, false)
		# hazard stripes at the floor edge
		k.tint = Color(1, 1, 1, 0)
		k.box(M.STEEL, Vector3(e * (VEST_HW - 0.12), 0.03, zc), Vector3(0.24, 0.04, VEST_LEN), Basis.IDENTITY, 2, 0.005)
		k.tint = Color(1, 1, 1, 1)
	k.box(M.STEEL, Vector3(0, VEST_H + 0.05, zc), Vector3(VEST_HW * 2.0 + 0.2, 0.1, VEST_LEN), Basis.IDENTITY, 0, 0.01)
	k.box(M.LAMP, Vector3(0, VEST_H - 0.02, zc), Vector3(0.5, 0.03, VEST_LEN - 0.6), Basis.IDENTITY, 0, 0.01)
	var vl := _light(Vector3(0, VEST_H - 0.4, zc), Color(0.85, 0.9, 1.0), 0.9, 5.0)
	lights_warm.append(vl)
	# outer door (always shut: the next car's door is the transition)
	var oz := z1 - sz * 0.05
	k.box(M.STEEL, Vector3(0, VEST_H * 0.5, oz + sz * 0.05), Vector3(VEST_HW * 2.0, VEST_H, 0.12), Basis.IDENTITY, 1, 0.02)
	_box_solid(Vector3(0, VEST_H * 0.5, oz + sz * 0.15), Vector3(VEST_HW * 2.0, VEST_H, 0.3))
	k.box(M.STEEL, Vector3(0, 1.3, oz - sz * 0.02), Vector3(1.3, 2.4, 0.06), Basis.IDENTITY, 1, 0.03)
	k.ring(M.STEEL, Vector3(0, 1.85, oz - sz * 0.06), Vector3(0, 0, 1), 0.22, 0.045, 20, 6)
	k.lathe(M.GLASS_SKY, Vector3(0, 1.85, oz - sz * 0.05), PackedVector2Array([Vector2(0.0, -0.01), Vector2(0.22, -0.01), Vector2(0.22, 0.01), Vector2(0.0, 0.01)]), 20, Basis(Vector3.RIGHT, PI * 0.5))
	k.tint = Color(1, 1, 1, 0)
	k.box(M.STEEL, Vector3(0, 0.25, oz - sz * 0.03), Vector3(1.3, 0.22, 0.04), Basis.IDENTITY, 0, 0.01)
	k.tint = Color(1, 1, 1, 1)
	for e: float in [-1.0, 1.0]:
		k.box(M.NEON_GREEN if not entrance else M.NEON_RED, Vector3(e * 0.85, 2.62, oz - sz * 0.03), Vector3(0.12, 0.05, 0.02), Basis.IDENTITY, 0, 0.0)
	# end wall of the vestibule against the parlor (frames the door opening)
	for e: float in [-1.0, 1.0]:
		k.box(M.STEEL, Vector3(e * (DOOR_HW + (VEST_HW - DOOR_HW) * 0.5 + 0.05), VEST_H * 0.5, z0), Vector3(VEST_HW - DOOR_HW + 0.1, VEST_H, 0.1), Basis.IDENTITY, 1, 0.01)
	k.box(M.STEEL, Vector3(0, (VEST_H + DOOR_H) * 0.5, z0), Vector3(DOOR_HW * 2.0, VEST_H - DOOR_H, 0.1), Basis.IDENTITY, 0, 0.01)
	var lbl := label(hall, "EXIT  ->  NEXT CAR" if not entrance else "PARLOR CAR  //  MIND THE GAP", Vector3(0, 2.75, oz - sz * 0.07), Color(0.75, 0.8, 0.85), 44, 0.0035)
	lbl.rotation.y = 0.0 if not entrance else PI

# ---------------------------------------------------------------- vault ceiling

func _vault() -> void:
	var out_from := Vector3(0, 60.0, 0)
	var z0 := -ZE
	var z1 := ZE
	var len := z1 - z0
	var nz := 24
	# lower coves (wallpaper), skylight glass, crown spine (pale lacquered wood)
	for side in 2:
		var ta := 0.0 if side == 0 else PI - T_COVE
		var tb := T_COVE if side == 0 else PI
		k.surf(M.WALLPAPER, 6, nz, func(u: float, v: float) -> Vector3: return arc_pt(lerpf(ta, tb, u), lerpf(z0, z1, v)), Vector2(HW * T_COVE * 1.2, len), out_from)
		var ga := T_COVE if side == 0 else PI - T_CROWN
		var gb := T_CROWN if side == 0 else PI - T_COVE
		k.surf(M.GLASS_SKY, 10, nz, func(u: float, v: float) -> Vector3: return arc_pt(lerpf(ga, gb, u), lerpf(z0, z1, v)), Vector2(4.0, len), out_from)
	k.surf(M.WOOD_LIGHT, 8, nz, func(u: float, v: float) -> Vector3: return arc_pt(lerpf(T_CROWN, PI - T_CROWN, u), lerpf(z0, z1, v)), Vector2(len, 3.0), out_from)
	# a dark lid over the glass so the room is not lit by a bright sky dome from behind: the glass shows the sky shader only
	# ribs: mahogany arches with brass beads on the inner edge
	var segs := 30
	for rz: float in RIBS + [ZE - 0.12, -ZE + 0.12]:
		var prev := arc_pt(0.0, rz, 0.06)
		var bead := PackedVector3Array([arc_pt(0.0, rz, 0.15)])
		for i in range(1, segs + 1):
			var t := PI * i / segs
			var p := arc_pt(t, rz, 0.06)
			_rib_seg(prev, p)
			prev = p
			bead.append(arc_pt(t, rz, 0.145))
		k.tube(M.BRASS, bead, 0.014, 0.014, 5)
		# corbel where each rib lands on the cornice
		for side: float in [-1.0, 1.0]:
			if absf(rz) > ZE - CHAMFER - 0.05:
				continue
			k.box(M.WOOD, Vector3(side * (HW - 0.18), WALL_TOP - 0.05, rz), Vector3(0.3, 0.3, 0.26), Basis.IDENTITY, 1, 0.03)
			k.lathe(M.BRASS, Vector3(side * (HW - 0.34), WALL_TOP - 0.28, rz), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.05, 0.02), Vector2(0.03, 0.1), Vector2(0.0, 0.12)]), 8)
	# glazing bars (brass) running the length between the ribs
	for t: float in [T_COVE, 0.55, 0.78, 1.0, T_CROWN, PI - T_CROWN, PI - 1.0, PI - 0.78, PI - 0.55, PI - T_COVE]:
		k.cyl(M.BRASS, arc_pt(t, z0, 0.03), arc_pt(t, z1, 0.03), 0.018, 0.018, 6, false)
	# crown coffers + centre brass bead
	for i in 12:
		var cz := lerpf(z0, z1, (i + 0.5) / 12.0)
		var top := arc_pt(PI * 0.5, cz, 0.03)
		k.box(M.WOOD, top + Vector3(0, -0.02, 0), Vector3(1.5, 0.05, 1.7), Basis.IDENTITY, 0, 0.02)
		k.box(M.WOOD_DARK, top + Vector3(0, -0.035, 0), Vector3(1.2, 0.04, 1.4), Basis.IDENTITY, 0, 0.015)
	# double-height neon pair along the seams between coves and glass (wide view: tubes run along the ceiling)
	for side: float in [-1.0, 1.0]:
		var t := T_COVE if side > 0 else PI - T_COVE
		var a := arc_pt(t, z0 + 0.3, 0.12)
		var b := arc_pt(t, z1 - 0.3, 0.12)
		k.cyl(M.NEON_CYAN, a, b, 0.022, 0.022, 6, true)
		var a2 := arc_pt(t - side * 0.05, z0 + 0.3, 0.12)
		var b2 := arc_pt(t - side * 0.05, z1 - 0.3, 0.12)
		k.cyl(M.NEON_MAGENTA, a2, b2, 0.022, 0.022, 6, true)
		for q in 6:
			var mz := lerpf(z0 + 0.6, z1 - 0.6, q / 5.0)
			k.box(M.BRASS, arc_pt(t - side * 0.025, mz, 0.07), Vector3(0.04, 0.12, 0.03), Basis(Vector3(0, 0, 1), -side * (PI * 0.5 - t)), 1, 0.005)

func _rib_seg(a: Vector3, b: Vector3) -> void:
	var d := b - a
	var l := d.length()
	var x := d / l
	var z := Vector3(0, 0, 1)
	k.box(M.WOOD, (a + b) * 0.5, Vector3(l + 0.02, 0.16, 0.18), Basis(x, z.cross(x), z), 0, 0.02)

## Cyan over magenta neon tubes along the cornice, interrupted by the pilaster caps (wide view, upper trim).
func _cornice_neon() -> void:
	for side: float in [-1.0, 1.0]:
		var x := side * HW
		var z0 := -(ZE - CHAMFER)
		var z1 := ZE - CHAMFER
		k.box(M.WOOD, Vector3(x - side * 0.1, WALL_TOP - 0.3, 0), Vector3(0.2, 0.24, z1 - z0), Basis.IDENTITY, 2, 0.02)
		k.box(M.WOOD_DARK, Vector3(x - side * 0.2, WALL_TOP - 0.15, 0), Vector3(0.16, 0.06, z1 - z0), Basis.IDENTITY, 2, 0.015)
		k.box(M.BRASS, Vector3(x - side * 0.21, WALL_TOP - 0.43, 0), Vector3(0.03, 0.03, z1 - z0), Basis.IDENTITY, 2, 0.008)
		k.cyl(M.NEON_CYAN, Vector3(x - side * 0.25, WALL_TOP - 0.02, z0 + 0.1), Vector3(x - side * 0.25, WALL_TOP - 0.02, z1 - 0.1), 0.02, 0.02, 6, true)
		k.cyl(M.NEON_MAGENTA, Vector3(x - side * 0.25, WALL_TOP - 0.56, z0 + 0.1), Vector3(x - side * 0.25, WALL_TOP - 0.56, z1 - 0.1), 0.02, 0.02, 6, true)
		for q in 5:
			var lz := lerpf(z0 + 1.0, z1 - 1.0, q / 4.0)
			var l := OmniLight3D.new()
			l.position = Vector3(x - side * 0.6, WALL_TOP - 0.3, lz)
			l.light_color = Color(0.35, 0.85, 1.0) if q % 2 == 0 else Color(1.0, 0.3, 0.8)
			l.light_energy = 0.45
			l.omni_range = 3.6
			hall.add_child(l)
			lights_neon.append(l)

# ---------------------------------------------------------------- lanterns

## Brass hexagonal lanterns hung from the crown on short chains (wide view).
func _lanterns() -> void:
	for p: Vector3 in [Vector3(0, 0, 9.0), Vector3(-1.9, 0, 1.3), Vector3(1.9, 0, 1.3), Vector3(0, 0, -9.4)]:
		var top := arc_pt(acos(clampf(p.x / HW, -1.0, 1.0)), p.z, 0.05)
		var c := Vector3(p.x, 4.35, p.z)
		k.chain(top, c + Vector3(0, 0.5, 0), 0.0, 0.05, M.BRASS)
		_lantern(c)
		var l := _light(c, Color(1.0, 0.72, 0.42), 1.5, 7.5, false)
		lantern_lights.append(l)
		lights_warm.append(l)

func _lantern(c: Vector3) -> void:
	k.lathe(M.BRASS, c + Vector3(0, 0.3, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.2, 0.0), Vector2(0.2, 0.03), Vector2(0.08, 0.14), Vector2(0.03, 0.2), Vector2(0.0, 0.22)]), 6)
	k.lathe(M.LAMP, c + Vector3(0, -0.26, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.15, 0.05), Vector2(0.18, 0.3), Vector2(0.17, 0.52), Vector2(0.0, 0.56)]), 6)
	for i in 6:
		var a := i * TAU / 6.0
		var d := Vector3(cos(a), 0, sin(a))
		k.cyl(M.BRASS, c + d * 0.155 + Vector3(0, -0.21, 0), c + d * 0.185 + Vector3(0, 0.3, 0), 0.012, 0.012, 5, false)
	k.lathe(M.BRASS, c + Vector3(0, -0.34, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.05, 0.0), Vector2(0.17, 0.08), Vector2(0.16, 0.1), Vector2(0.0, 0.1)]), 6)
	k.ball(M.BRASS, c + Vector3(0, -0.4, 0), Vector3(0.035, 0.05, 0.035), 6, 4)

# ---------------------------------------------------------------- booths

## Two booth bays against a long wall (plan: top-right on the -x wall toward the exit, bottom-left on the +x wall toward the
## entrance). start = (x of the wall, z where the run begins); side = which wall (-1 = -x); toward_exit = the run goes to -z.
func _booths(start: Vector2, side: float, toward_exit: bool) -> void:
	var x_wall := start.x
	var dz := -1.0 if toward_exit else 1.0
	var z := start.y
	var inward := -side
	var depth := 1.95 # benches reach this far from the wall
	var xc := x_wall + inward * (0.15 + depth * 0.5)
	var bay_len := 2.9
	for bay in 2:
		var za := z + dz * (bay * bay_len + 0.35)
		var zb := za + dz * 2.2
		_bench(Vector3(xc, 0, za), Vector3(0, 0, dz), depth)
		_bench(Vector3(xc, 0, zb), Vector3(0, 0, -dz), depth)
		_booth_table(Vector3(xc - inward * 0.12, 0, (za + zb) * 0.5), depth - 0.35)
		for e: float in [-1.0, 1.0]:
			seats.append({"pos": Vector3(xc + e * 0.45, 0, za - dz * 0.02), "yaw": atan2(0.0, dz), "kind": "booth"})
			seats.append({"pos": Vector3(xc + e * 0.45, 0, zb + dz * 0.02), "yaw": atan2(0.0, -dz), "kind": "booth"})
	# brass rail along the aisle side, open at each table, neon-lit curve at the start (plan)
	var rx := x_wall + inward * (depth + 0.45)
	var z_first := z - dz * 0.35
	_rail(Kit.smooth(PackedVector3Array([Vector3(x_wall + inward * 0.3, 0, z_first), Vector3(rx - inward * 0.5, 0, z_first), Vector3(rx, 0, z_first + dz * 0.5)]), 4), true)
	var cur := z_first + dz * 0.5
	for bay in 2:
		var zt := z + dz * (bay * bay_len + 0.35 + 1.1)
		_rail(PackedVector3Array([Vector3(rx, 0, cur), Vector3(rx, 0, zt - dz * 0.62)]), false)
		cur = zt + dz * 0.62
	_rail(PackedVector3Array([Vector3(rx, 0, cur), Vector3(rx, 0, z + dz * (2 * bay_len + 0.1))]), false)

func _bench(base: Vector3, facing: Vector3, depth: float) -> void:
	# seat runs across the car (x), back is behind (along -facing)
	var bas := Basis.IDENTITY
	k.box(M.WOOD_DARK, base + Vector3(0, 0.2, 0), Vector3(depth, 0.4, 0.62), bas, 0, 0.02)
	k.box(M.LEATHER_PLAIN, base + Vector3(0, 0.43, 0.02 * facing.z), Vector3(depth - 0.04, 0.1, 0.6), bas, 0, 0.04)
	var back_c := base - facing * 0.34 + Vector3(0, 0.85, 0)
	k.box(M.WOOD_DARK, back_c - facing * 0.05, Vector3(depth, 1.25, 0.1), bas, 0, 0.02)
	var lk := Basis(Vector3.RIGHT, -facing.z * 0.12)
	k.box(M.LEATHER, back_c + facing * 0.02 + Vector3(0, 0.05, 0), Vector3(depth - 0.06, 1.0, 0.1), lk, 0, 0.05)
	k.box(M.BRASS, back_c + Vector3(0, 0.64, -facing.z * 0.03), Vector3(depth + 0.02, 0.04, 0.16), bas, 0, 0.012)
	k.box(M.WOOD, base + Vector3(0, 0.05, 0.29 * facing.z), Vector3(depth, 0.1, 0.04), bas, 0, 0.01)
	_box_solid(base + Vector3(0, 0.45, -0.05 * facing.z), Vector3(depth, 0.9, 0.75))

func _booth_table(c: Vector3, w: float) -> void:
	k.box(M.WOOD, c + Vector3(0, 0.73, 0), Vector3(w, 0.05, 0.78), Basis.IDENTITY, 0, 0.02)
	k.box(M.BRASS, c + Vector3(0, 0.7, 0), Vector3(w + 0.03, 0.025, 0.81), Basis.IDENTITY, 0, 0.008)
	k.cyl(M.BRASS, c + Vector3(0, 0.05, 0), c + Vector3(0, 0.7, 0), 0.05, 0.05, 10, false)
	k.lathe(M.WOOD_DARK, c, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.3, 0.0), Vector2(0.28, 0.04), Vector2(0.08, 0.08), Vector2(0.0, 0.08)]), 14)
	_box_solid(c + Vector3(0, 0.38, 0), Vector3(w, 0.76, 0.8))
	# table lamp, glasses, a spilled hand of cards
	var lp := c + Vector3(w * 0.32, 0.755, 0.0)
	k.lathe(M.BRASS, lp, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.07, 0.0), Vector2(0.05, 0.02), Vector2(0.012, 0.05), Vector2(0.012, 0.25), Vector2(0.0, 0.25)]), 10)
	k.lathe(M.LAMP_DIM, lp + Vector3(0, 0.18, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.11, 0.0), Vector2(0.06, 0.12), Vector2(0.0, 0.12)]), 12)
	var ll := _light(lp + Vector3(0, 0.2, 0), Color(1.0, 0.55, 0.3), 0.35, 1.6)
	lights_warm.append(ll)
	for g in 2:
		var gp := c + Vector3(-w * 0.15 + g * 0.22, 0.755, -0.18 + g * 0.3)
		_glass(gp, g)

func _glass(p: Vector3, kind: int) -> void:
	if kind == 0:
		k.lathe(M.ACRYLIC, p, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.035, 0.0), Vector2(0.006, 0.01), Vector2(0.005, 0.09), Vector2(0.05, 0.15), Vector2(0.0, 0.15)]), 10)
		k.lathe(M.NEON_AMBER, p + Vector3(0, 0.1, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.028, 0.03), Vector2(0.0, 0.03)]), 8)
	else:
		k.lathe(M.ACRYLIC, p, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.035, 0.0), Vector2(0.038, 0.09), Vector2(0.0, 0.09)]), 10)
		k.lathe(M.LAMP_DIM, p + Vector3(0, 0.005, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.031, 0.0), Vector2(0.032, 0.04), Vector2(0.0, 0.04)]), 8)

## Brass rail: posts with ball finials, top and mid rails; `glow` adds a magenta neon tube along the floor.
func _rail(pts: PackedVector3Array, glow: bool) -> void:
	var top := PackedVector3Array()
	var mid := PackedVector3Array()
	for p in pts:
		top.append(p + Vector3(0, 0.98, 0))
		mid.append(p + Vector3(0, 0.45, 0))
	k.tube(M.BRASS, top, 0.028, 0.028, 8)
	k.tube(M.BRASS, mid, 0.016, 0.016, 6)
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
	var posts := maxi(int(total / 1.0), 1)
	var acc := 0.0
	var next := 0.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var seg := a.distance_to(b)
		while next <= acc + seg + 0.001:
			var p := a.lerp(b, clampf((next - acc) / maxf(seg, 0.001), 0.0, 1.0))
			k.cyl(M.BRASS, p, p + Vector3(0, 0.98, 0), 0.022, 0.022, 8, false)
			k.lathe(M.BRASS, p, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.07, 0.0), Vector2(0.05, 0.03), Vector2(0.0, 0.04)]), 10)
			k.ball(M.BRASS, p + Vector3(0, 1.01, 0), Vector3(0.04, 0.04, 0.04), 8, 5)
			next += total / posts
		acc += seg
		var mid_p := (a + b) * 0.5
		var d := b - a
		_box_solid(mid_p + Vector3(0, 0.5, 0), Vector3(0.12, 1.0, d.length() + 0.05), atan2(d.x, d.z))
	if glow:
		var low := PackedVector3Array()
		for p in pts:
			low.append(p + Vector3(0, 0.06, 0))
		k.tube(M.NEON_MAGENTA, low, 0.02, 0.02, 6)
		var l := _light(pts[pts.size() / 2] + Vector3(0, 0.3, 0), Color(1.0, 0.25, 0.75), 0.6, 2.4)
		lights_neon.append(l)

# ---------------------------------------------------------------- small furniture

## Round brass-and-walnut cocktail table with two leather tub chairs (plan, bottom-right).
func _cocktail(c2: Vector2) -> void:
	var c := Vector3(c2.x, 0, c2.y)
	k.lathe(M.BRASS, c, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.3, 0.0), Vector2(0.28, 0.03), Vector2(0.05, 0.08), Vector2(0.04, 0.68), Vector2(0.0, 0.68)]), 16)
	k.lathe(M.WOOD, c + Vector3(0, 0.68, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.44, 0.0), Vector2(0.46, 0.02), Vector2(0.46, 0.04), Vector2(0.0, 0.045)]), 24)
	k.ring(M.BRASS, c + Vector3(0, 0.7, 0), Vector3.UP, 0.46, 0.012, 24, 5)
	_glass(c + Vector3(0.1, 0.725, 0.05), 0)
	_glass(c + Vector3(-0.12, 0.725, -0.08), 1)
	_cyl_solid(c, 0.46, 0.75)
	for e: float in [-1.0, 1.0]:
		var p := c + Vector3(0, 0, e * 0.85)
		var yaw := atan2(0.0, -e)
		tub_chair(k, p, yaw)
		_cyl_solid(p, 0.34, 0.85)
		seats.append({"pos": p + Vector3(0, 0, -e * 0.03), "yaw": yaw, "kind": "lounge"})

## Leather tub chair on a brass pedestal; the sitter faces local +z (seat top 0.47).
static func tub_chair(kk: Kit, p: Vector3, yaw: float) -> void:
	var old := kk.xf
	kk.xf = old * Transform3D(Basis(Vector3.UP, yaw), p)
	kk.lathe(M.BRASS, Vector3.ZERO, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.24, 0.0), Vector2(0.22, 0.025), Vector2(0.045, 0.06), Vector2(0.04, 0.33), Vector2(0.0, 0.33)]), 14)
	kk.box(M.LEATHER_PLAIN, Vector3(0, 0.4, 0.03), Vector3(0.56, 0.14, 0.52), Basis.IDENTITY, 0, 0.05)
	for i in 7:
		var a := lerpf(-1.85, 1.85, (i + 0.5) / 7.0)
		kk.box(M.LEATHER, Vector3(sin(a) * 0.3, 0.64, -cos(a) * 0.3), Vector3(0.3 * 3.7 / 7.0 + 0.03, 0.44, 0.08), Basis(Vector3.UP, -a), 0, 0.03)
	var rim := PackedVector3Array()
	for i in 13:
		var a := lerpf(-1.9, 1.9, i / 12.0)
		rim.append(Vector3(sin(a) * 0.3, 0.87, -cos(a) * 0.3))
	kk.tube(M.BRASS, rim, 0.022, 0.022, 6)
	kk.xf = old

func _plant(p: Vector3, s: float) -> void:
	k.lathe(M.POT, p, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.22, 0.0), Vector2(0.3, 0.42), Vector2(0.32, 0.46), Vector2(0.3, 0.48), Vector2(0.0, 0.48)]).duplicate(), 18, Basis.IDENTITY.scaled(Vector3.ONE * s))
	k.ring(M.BRASS, p + Vector3(0, 0.38 * s, 0), Vector3.UP, 0.29 * s, 0.012, 20, 5)
	k.lathe(M.SOIL, p + Vector3(0, 0.44 * s, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.28 * s, 0.0), Vector2(0.0, 0.03)]), 14)
	_cyl_solid(p, 0.33 * s, 1.0)
	var mat: ShaderMaterial = (Flora.shader_mat("leaf") as ShaderMaterial).duplicate()
	mat.set_shader_parameter("wind", 0.08)
	for q in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = Flora.fern(31 + int(p.z * 7.0) + q * 5)
		mi.material_override = mat
		mi.position = p + Vector3(0, 0.46 * s, 0)
		mi.scale = Vector3.ONE * s * (1.9 if q == 0 else 1.3) * Vector3(1, 1.25, 1)
		mi.rotation.y = q * 1.1 + p.x
		hall.add_child(mi)

func _cooler(p: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var old := k.xf
	k.xf = Transform3D(b, p)
	k.box(M.WHITE, Vector3(0, 0.5, 0), Vector3(0.34, 1.0, 0.34), Basis.IDENTITY, 1, 0.03)
	k.box(M.BLACK, Vector3(0, 0.82, 0.172), Vector3(0.2, 0.14, 0.01), Basis.IDENTITY, 0, 0.0)
	k.cyl(M.NEON_CYAN, Vector3(-0.05, 0.84, 0.17), Vector3(-0.05, 0.84, 0.21), 0.012, 0.012, 6, true)
	k.cyl(M.NEON_RED, Vector3(0.05, 0.84, 0.17), Vector3(0.05, 0.84, 0.21), 0.012, 0.012, 6, true)
	k.lathe(M.BOTTLE, Vector3(0, 1.0, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.04, 0.0), Vector2(0.06, 0.06), Vector2(0.15, 0.12), Vector2(0.16, 0.42), Vector2(0.15, 0.48), Vector2(0.0, 0.5)]), 16)
	k.xf = old
	_box_solid(p + Vector3(0, 0.75, 0), Vector3(0.36, 1.5, 0.36), yaw)

func _cabinet(p: Vector3) -> void:
	k.box(M.STEEL, p + Vector3(0, 0.5, 0), Vector3(0.5, 1.0, 0.45), Basis.IDENTITY, 1, 0.03)
	k.box(M.BLACK, p + Vector3(0, 0.75, 0.23), Vector3(0.34, 0.3, 0.01), Basis.IDENTITY, 0, 0.0)
	k.box(M.SCREEN, p + Vector3(0, 0.78, 0.236), Vector3(0.26, 0.18, 0.005), Basis.IDENTITY, 0, 0.0)
	_box_solid(p + Vector3(0, 0.5, 0), Vector3(0.5, 1.0, 0.45))
