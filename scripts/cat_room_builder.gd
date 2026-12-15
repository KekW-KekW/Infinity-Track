extends RefCounted
## Cat Tree Car (cat_car_1): the room itself, after the reference picture (references: the sunlit cat room with ENTRANCE door on
## the left wall, EXIT doorway on the right wall and a wall of tall windows onto a back yard). Hall metres, cat_room_scale 1:
##   x: -HW (window wall, the picture's back wall) .. +HW (the wall behind the picture's camera)
##   z: Z_N (entrance wall, the picture's left) .. Z_S (EXIT wall, the picture's right); Space Nomad walks toward -z.
## Builds: varnished plank floor, cream plaster walls with wood baseboards, timber corner posts, a coffered beam ceiling, three
## double window units with muntins and glass, the 6-panel ENTRANCE door with its hanging sign, the EXIT doorway and lit sign with
## a short hallway behind it, switches and outlets, and the back yard outside (lawn, beds, hedges, trees, fence, houses).

const CM := preload("res://scripts/cat_room_mesh.gd")
const MeshKit := preload("res://scripts/biodome_mesh.gd")
const TREE_DIR := "res://assets/biodome/trees/"
const SIGN_FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf"

const HW := 12.0
const Z_N := 18.0
const Z_S := -26.0
const H := 7.6
const BEAM_Y := 6.95
const WALL_T := 0.35
const SILL_Y := 1.45
const HEAD_Y := 6.15
const WIN_UNITS := [8.4, -2.6, -13.6]
const WIN_W := 9.8
const DOOR_X := 2.6
const DOOR_W := 2.3
const DOOR_H := 4.95
const EXIT_X := 5.2
const EXIT_W := 2.9
const EXIT_H := 5.3
const HALL_D := 6.0

var car: Node3D
var mats
var hall: Node3D
var sign_font: Font
var solids: Node3D
var _rng := RandomNumberGenerator.new()

func build(c: Node3D, m, h: Node3D) -> void:
	car = c
	mats = m
	hall = h
	_rng.seed = 5795
	if ResourceLoader.exists(SIGN_FONT_PATH):
		sign_font = load(SIGN_FONT_PATH) as Font
	solids = Node3D.new()
	solids.name = "RoomSolids"
	hall.add_child(solids)
	_floor()
	_walls()
	for zc in WIN_UNITS:
		_window_unit(float(zc))
	_timber()
	_baseboards()
	_entrance_door()
	_exit_doorway()
	_switches()
	_yard()

# ---------------------------------------------------------------- helpers

func box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, shadow: bool = true, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## Invisible static collider (box), hall space.
func solid(pos: Vector3, size: Vector3, rot: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	sb.position = pos
	sb.rotation = rot
	solids.add_child(sb)
	return sb

func mesh_node(parent: Node3D, mesh: Mesh, xf: Transform3D = Transform3D.IDENTITY, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func label(parent: Node3D, text: String, pos: Vector3, col: Color, size: int, pixel: float, rot_y: float = 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.rotation.y = rot_y
	l.modulate = col
	l.font_size = size
	l.pixel_size = pixel
	l.outline_size = 0
	l.double_sided = false
	l.shaded = true
	if sign_font != null:
		l.font = sign_font
	parent.add_child(l)
	return l

# ---------------------------------------------------------------- floor, walls, ceiling

func _floor() -> void:
	var w := HW * 2.0
	var d := Z_N - Z_S
	var pm := PlaneMesh.new()
	pm.size = Vector2(w + 0.6, d + 0.6)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = mats.floor_wood
	mi.position = Vector3(0.0, 0.0, (Z_N + Z_S) * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hall.add_child(mi)
	var sb := solid(Vector3(0.0, -0.25, (Z_N + Z_S) * 0.5 - HALL_D * 0.5), Vector3(w + 2.0, 0.5, d + HALL_D + 2.0))
	sb.name = "Ground"
	# hallway floor behind the EXIT doorway
	var pm2 := PlaneMesh.new()
	pm2.size = Vector2(EXIT_W + 3.0, HALL_D)
	var mi2 := MeshInstance3D.new()
	mi2.mesh = pm2
	mi2.material_override = mats.floor_wood
	mi2.position = Vector3(EXIT_X, 0.0, Z_S - WALL_T - HALL_D * 0.5)
	hall.add_child(mi2)

func _walls() -> void:
	var d := Z_N - Z_S
	var zc := (Z_N + Z_S) * 0.5
	var wall: Material = mats.plaster
	# front wall (+x) and ceiling
	box(hall, Vector3(HW + WALL_T * 0.5, H * 0.5, zc), Vector3(WALL_T, H, d + WALL_T * 2.0), wall)
	solid(Vector3(HW + WALL_T * 0.5, H * 0.5, zc), Vector3(WALL_T, H, d + WALL_T * 2.0))
	box(hall, Vector3(0.0, H + 0.15, zc - HALL_D * 0.5), Vector3(HW * 2.0 + WALL_T * 2.0 + 0.4, 0.3, d + HALL_D + 1.0), mats.ceiling)
	# solid ceiling: stops Space Nomad's head and the camera spring arm poking through into the sky
	solid(Vector3(0.0, H + 0.3, zc - HALL_D * 0.5), Vector3(HW * 2.0 + WALL_T * 2.0 + 0.4, 0.6, d + HALL_D + 1.0))
	# window wall (-x): solid below the sills, above the heads, and piers between units
	var x := -HW - WALL_T * 0.5
	box(hall, Vector3(x, SILL_Y * 0.5, zc), Vector3(WALL_T, SILL_Y, d + WALL_T * 2.0), wall)
	box(hall, Vector3(x, (HEAD_Y + H) * 0.5, zc), Vector3(WALL_T, H - HEAD_Y, d + WALL_T * 2.0), wall)
	solid(Vector3(x - 0.2, H * 0.5, zc), Vector3(WALL_T + 0.4, H, d + WALL_T * 2.0))
	var edges := [Z_N + WALL_T]
	for zu in WIN_UNITS:
		edges.append(float(zu) + WIN_W * 0.5)
		edges.append(float(zu) - WIN_W * 0.5)
	edges.append(Z_S - WALL_T)
	for i in range(0, edges.size(), 2):
		var z0: float = edges[i]
		var z1: float = edges[i + 1]
		if z0 - z1 > 0.01:
			box(hall, Vector3(x, (SILL_Y + HEAD_Y) * 0.5, (z0 + z1) * 0.5), Vector3(WALL_T, HEAD_Y - SILL_Y, z0 - z1), wall)
	# entrance wall (+z) with the door opening
	_end_wall(Z_N + WALL_T * 0.5, DOOR_X, DOOR_W + 0.02, DOOR_H)
	solid(Vector3(DOOR_X, DOOR_H * 0.5, Z_N + WALL_T * 0.5), Vector3(DOOR_W, DOOR_H, WALL_T))
	# EXIT wall (-z) with the doorway, then the hallway beyond it
	_end_wall(Z_S - WALL_T * 0.5, EXIT_X, EXIT_W, EXIT_H)
	var hz := Z_S - WALL_T - HALL_D * 0.5
	var hw := EXIT_W * 0.5 + 1.5
	for s in [-1.0, 1.0]:
		box(hall, Vector3(EXIT_X + float(s) * (hw + 0.15), H * 0.5, hz), Vector3(0.3, H, HALL_D), wall)
		solid(Vector3(EXIT_X + float(s) * (hw + 0.15), H * 0.5, hz), Vector3(0.3, H, HALL_D))
	box(hall, Vector3(EXIT_X, H * 0.5, Z_S - WALL_T - HALL_D - 0.15), Vector3(hw * 2.0 + 0.6, H, 0.3), wall)
	solid(Vector3(EXIT_X, H * 0.5, Z_S - WALL_T - HALL_D - 0.15), Vector3(hw * 2.0 + 0.6, H, 0.3))
	box(hall, Vector3(EXIT_X, 0.17, Z_S - WALL_T - HALL_D + 0.03), Vector3(hw * 2.0, 0.34, 0.05), mats.wood_trim, false)
	var hl := OmniLight3D.new()
	hl.light_color = Color(1.0, 0.9, 0.75)
	hl.light_energy = 1.4
	hl.omni_range = 8.0
	hl.position = Vector3(EXIT_X, H - 1.2, hz)
	hall.add_child(hl)
	box(hall, Vector3(EXIT_X, H - 0.05, hz), Vector3(0.9, 0.1, 0.9), mats.lamp_warm, false)

func _end_wall(z: float, ox: float, ow: float, oh: float) -> void:
	var wall: Material = mats.plaster
	var x0 := -HW - WALL_T
	var x1 := HW + WALL_T
	var a := ox - ow * 0.5
	var b := ox + ow * 0.5
	box(hall, Vector3((x0 + a) * 0.5, H * 0.5, z), Vector3(a - x0, H, WALL_T), wall)
	box(hall, Vector3((b + x1) * 0.5, H * 0.5, z), Vector3(x1 - b, H, WALL_T), wall)
	box(hall, Vector3(ox, (oh + H) * 0.5, z), Vector3(ow, H - oh, WALL_T), wall)
	solid(Vector3((x0 + a) * 0.5, H * 0.5, z), Vector3(a - x0, H, WALL_T))
	solid(Vector3((b + x1) * 0.5, H * 0.5, z), Vector3(x1 - b, H, WALL_T))

# ---------------------------------------------------------------- windows

func _window_unit(zc: float) -> void:
	var x_in := -HW
	var x_mid := -HW - WALL_T * 0.5
	var white: Material = mats.paint_white
	var unit := Node3D.new()
	unit.name = "WindowUnit"
	hall.add_child(unit)
	var h := HEAD_Y - SILL_Y
	var yc := (SILL_Y + HEAD_Y) * 0.5
	# outer frame (jambs, head, sill) and the centre mullion
	for s in [-1.0, 1.0]:
		box(unit, Vector3(x_mid, yc, zc + float(s) * (WIN_W * 0.5 - 0.11)), Vector3(WALL_T + 0.06, h, 0.22), white)
	box(unit, Vector3(x_mid, HEAD_Y - 0.11, zc), Vector3(WALL_T + 0.06, 0.22, WIN_W), white)
	box(unit, Vector3(x_mid, SILL_Y + 0.08, zc), Vector3(WALL_T + 0.1, 0.16, WIN_W), white)
	box(unit, Vector3(x_mid, yc, zc), Vector3(WALL_T + 0.04, h, 0.26), white)
	# interior casing, stool and apron
	for s in [-1.0, 1.0]:
		box(unit, Vector3(x_in + 0.03, yc, zc + float(s) * (WIN_W * 0.5 + 0.12)), Vector3(0.07, h + 0.5, 0.3), white)
	box(unit, Vector3(x_in + 0.03, HEAD_Y + 0.14, zc), Vector3(0.07, 0.3, WIN_W + 0.54), white)
	box(unit, Vector3(x_in + 0.16, SILL_Y - 0.02, zc), Vector3(0.36, 0.08, WIN_W + 0.7), white)
	box(unit, Vector3(x_in + 0.03, SILL_Y - 0.2, zc), Vector3(0.06, 0.3, WIN_W + 0.3), white)
	# two sashes, each split by a meeting rail; 3 x 2 panes per half
	var meet := yc
	for side in [-1.0, 1.0]:
		var sz: float = zc + float(side) * WIN_W * 0.25
		var sw := WIN_W * 0.5 - 0.35
		for half in [0, 1]:
			var y0: float = SILL_Y + 0.16 if half == 0 else meet + 0.09
			var y1: float = meet - 0.09 if half == 0 else HEAD_Y - 0.22
			var xo := x_mid + (0.06 if half == 0 else -0.06)
			# stiles and rails of the sash
			box(unit, Vector3(xo, (y0 + y1) * 0.5, sz - sw * 0.5 + 0.06), Vector3(0.09, y1 - y0, 0.12), white, false)
			box(unit, Vector3(xo, (y0 + y1) * 0.5, sz + sw * 0.5 - 0.06), Vector3(0.09, y1 - y0, 0.12), white, false)
			box(unit, Vector3(xo, y0 + 0.07, sz), Vector3(0.09, 0.14, sw), white, false)
			box(unit, Vector3(xo, y1 - 0.07, sz), Vector3(0.09, 0.14, sw), white, false)
			# muntins
			for k in [1, 2]:
				box(unit, Vector3(xo, (y0 + y1) * 0.5, sz - sw * 0.5 + sw * float(k) / 3.0), Vector3(0.06, y1 - y0, 0.05), white, false)
			box(unit, Vector3(xo, (y0 + y1) * 0.5, sz), Vector3(0.06, 0.05, sw), white, false)
			# glass
			var gq := QuadMesh.new()
			gq.size = Vector2(sw, y1 - y0)
			var g := MeshInstance3D.new()
			g.mesh = gq
			g.material_override = mats.glass
			g.position = Vector3(xo, (y0 + y1) * 0.5, sz)
			g.rotation.y = PI * 0.5
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			unit.add_child(g)
		box(unit, Vector3(x_mid, meet, sz), Vector3(0.2, 0.18, sw), white, false)
	solid(Vector3(x_mid, yc, zc), Vector3(WALL_T, h, WIN_W))

# ---------------------------------------------------------------- timber posts, beams, baseboards

func _timber() -> void:
	var wood: Material = mats.wood_beam
	var post_zs := [Z_N - 0.32, Z_S + 0.32]
	for zu in WIN_UNITS:
		post_zs.append(float(zu) + WIN_W * 0.5 + 0.55)
	post_zs.append(float(WIN_UNITS[-1]) - WIN_W * 0.5 - 0.55)
	for z in post_zs:
		box(hall, Vector3(-HW + 0.3, BEAM_Y * 0.5, float(z)), Vector3(0.6, BEAM_Y, 0.62), wood)
	for z in [Z_N - 0.32, Z_S + 0.32]:
		box(hall, Vector3(HW - 0.3, BEAM_Y * 0.5, float(z)), Vector3(0.6, BEAM_Y, 0.62), wood)
	for z in [Z_N - 0.32, Z_S + 0.32]:
		solid(Vector3(-HW + 0.3, BEAM_Y * 0.5, float(z)), Vector3(0.6, BEAM_Y, 0.62))
		solid(Vector3(HW - 0.3, BEAM_Y * 0.5, float(z)), Vector3(0.6, BEAM_Y, 0.62))
	for i in range(1, post_zs.size() - 1):
		solid(Vector3(-HW + 0.3, BEAM_Y * 0.5, float(post_zs[i])), Vector3(0.6, BEAM_Y, 0.62))
	# wall plates round the room under the ceiling
	var d := Z_N - Z_S
	var zc := (Z_N + Z_S) * 0.5
	# (plates and beams run 0.1 m up into the ceiling slab so their tops never sit flush with it and flicker)
	var bh := H + 0.1 - BEAM_Y
	for s in [-1.0, 1.0]:
		box(hall, Vector3(float(s) * (HW - 0.28), BEAM_Y + bh * 0.5, zc), Vector3(0.56, bh, d), wood)
		solid(Vector3(float(s) * (HW - 0.28), BEAM_Y + bh * 0.5, zc), Vector3(0.56, bh, d))
	for z0 in [Z_N - 0.28, Z_S + 0.28]:
		box(hall, Vector3(0.0, BEAM_Y + bh * 0.5, float(z0)), Vector3(HW * 2.0, bh, 0.56), wood)
		solid(Vector3(0.0, BEAM_Y + bh * 0.5, float(z0)), Vector3(HW * 2.0, bh, 0.56))
	# main beams across the room (solid, so the camera and Space Nomad cannot pass into them), a lighter grid of joists along it
	var nb := 8
	for i in range(1, nb):
		var z := Z_N - d * float(i) / nb
		box(hall, Vector3(0.0, BEAM_Y + bh * 0.5, z), Vector3(HW * 2.0, bh, 0.5), wood)
		solid(Vector3(0.0, BEAM_Y + bh * 0.5, z), Vector3(HW * 2.0, bh, 0.5))
	for x in [-HW * 0.5, 0.0, HW * 0.5]:
		box(hall, Vector3(float(x), BEAM_Y + 0.42, zc), Vector3(0.34, 0.36, d), wood, false)

func _baseboards() -> void:
	var trim: Material = mats.wood_trim
	var d := Z_N - Z_S
	var zc := (Z_N + Z_S) * 0.5
	box(hall, Vector3(HW - 0.04, 0.2, zc), Vector3(0.08, 0.4, d), trim, false)
	box(hall, Vector3(-HW + 0.04, 0.2, zc), Vector3(0.08, 0.4, d), trim, false)
	for spec in [[Z_N - 0.04, DOOR_X, DOOR_W + 0.6], [Z_S + 0.04, EXIT_X, EXIT_W + 0.6]]:
		var z: float = spec[0]
		var ox: float = spec[1]
		var ow: float = spec[2]
		var a := ox - ow * 0.5
		var b := ox + ow * 0.5
		box(hall, Vector3((-HW + a) * 0.5, 0.2, z), Vector3(a + HW, 0.4, 0.08), trim, false)
		box(hall, Vector3((b + HW) * 0.5, 0.2, z), Vector3(HW - b, 0.4, 0.08), trim, false)

# ---------------------------------------------------------------- entrance door

func _entrance_door() -> void:
	var root := Node3D.new()
	root.name = "EntranceDoor"
	root.position = Vector3(DOOR_X, 0.0, Z_N)
	root.rotation.y = PI # its front faces -z, into the room
	hall.add_child(root)
	var trim: Material = mats.wood_trim
	var door: Material = mats.wood_door
	# casing
	for s in [-1.0, 1.0]:
		box(root, Vector3(float(s) * (DOOR_W * 0.5 + 0.16), DOOR_H * 0.5 + 0.06, 0.05), Vector3(0.32, DOOR_H + 0.12, 0.1), trim)
	box(root, Vector3(0.0, DOOR_H + 0.2, 0.05), Vector3(DOOR_W + 0.74, 0.36, 0.12), trim)
	box(root, Vector3(0.0, DOOR_H + 0.41, 0.07), Vector3(DOOR_W + 0.86, 0.08, 0.16), trim)
	# slab and six raised panels (two small on top, two tall, two medium)
	box(root, Vector3(0.0, DOOR_H * 0.5, -0.05), Vector3(DOOR_W, DOOR_H, 0.16), door)
	var pw := DOOR_W * 0.5 - 0.3
	var rows := [[DOOR_H - 0.95, 0.85], [DOOR_H * 0.5 + 0.25, 1.75], [0.95, 1.2]]
	for r in rows:
		for s in [-1.0, 1.0]:
			var c := Vector3(float(s) * (pw * 0.5 + 0.1), float(r[0]), 0.04)
			var arr := MeshKit.chamfer_box(Vector3(pw, float(r[1]), 0.06), 0.035, Vector3.ZERO, Transform3D(Basis.IDENTITY, c))
			mesh_node(root, CM.commit(arr, door))
			# the sunken moulding round each panel
			box(root, c + Vector3(0.0, 0.0, -0.025), Vector3(pw + 0.12, float(r[1]) + 0.12, 0.02), mats.wood_trim, false)
	# hardware: knob + rose, deadbolt, mail slot, hinges
	var knob_x := DOOR_W * 0.5 - 0.28
	var knob := CM.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.09, 0.0), Vector2(0.09, 0.02), Vector2(0.035, 0.04), Vector2(0.035, 0.1), Vector2(0.08, 0.13), Vector2(0.1, 0.18), Vector2(0.07, 0.23), Vector2(0.0, 0.24)]), 16)
	var kxf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(knob_x, 2.3, 0.03))
	mesh_node(root, CM.commit(knob, mats.brass), kxf, false)
	box(root, Vector3(knob_x, 2.75, 0.04), Vector3(0.12, 0.2, 0.03), mats.brass, false)
	box(root, Vector3(0.0, DOOR_H * 0.5 + 0.25 - 0.95, 0.06), Vector3(0.7, 0.16, 0.03), mats.brass, false)
	box(root, Vector3(0.0, DOOR_H * 0.5 + 0.25 - 0.95, 0.075), Vector3(0.6, 0.05, 0.02), mats.ceramic_white, false).material_override = _dark()
	for hy in [0.7, DOOR_H * 0.5, DOOR_H - 0.7]:
		box(root, Vector3(-DOOR_W * 0.5 + 0.03, float(hy), 0.04), Vector3(0.06, 0.3, 0.05), mats.brass, false)
	# hanging ENTRANCE sign on a nail, two strings in a V
	var nail := Vector3(0.0, DOOR_H - 0.45, 0.05)
	box(root, nail, Vector3(0.04, 0.04, 0.06), mats.brass, false)
	var board_c := Vector3(0.0, DOOR_H - 1.3, 0.1)
	var board := MeshKit.chamfer_box(Vector3(1.6, 0.48, 0.06), 0.03, Vector3.ZERO, Transform3D(Basis(Vector3.RIGHT, -0.05), board_c))
	mesh_node(root, CM.commit(board, mats.wood_light))
	for s in [-1.0, 1.0]:
		var a := nail
		var b := board_c + Vector3(float(s) * 0.62, 0.24, 0.0)
		var mid := (a + b) * 0.5
		var st := box(root, mid, Vector3(0.015, a.distance_to(b), 0.015), mats.string_mat, false)
		st.rotation.z = atan2(b.x - a.x, a.y - b.y)
	var l := label(root, "ENTRANCE", board_c + Vector3(0.0, 0.0, 0.035), Color(0.22, 0.12, 0.06), 64, 0.0042)
	l.rotation.x = -0.05

func _dark() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.05, 0.04, 0.03)
	m.roughness = 0.6
	return m

# ---------------------------------------------------------------- EXIT doorway

## Returns the hall-space centre of the EXIT threshold (the trigger sits there).
func exit_threshold() -> Vector3:
	return Vector3(EXIT_X, 1.9, Z_S - WALL_T - 0.9)

func _exit_doorway() -> void:
	var root := Node3D.new()
	root.name = "ExitDoorway"
	root.position = Vector3(EXIT_X, 0.0, Z_S)
	hall.add_child(root)
	var trim: Material = mats.wood_trim
	for s in [-1.0, 1.0]:
		box(root, Vector3(float(s) * (EXIT_W * 0.5 + 0.16), EXIT_H * 0.5 + 0.06, 0.05), Vector3(0.32, EXIT_H + 0.12, 0.1), trim)
		# jamb lining through the wall
		box(root, Vector3(float(s) * (EXIT_W * 0.5 - 0.03), EXIT_H * 0.5, -WALL_T * 0.5), Vector3(0.06, EXIT_H, WALL_T + 0.02), trim, false)
	box(root, Vector3(0.0, EXIT_H + 0.2, 0.05), Vector3(EXIT_W + 0.74, 0.36, 0.12), trim)
	box(root, Vector3(0.0, EXIT_H - 0.03, -WALL_T * 0.5), Vector3(EXIT_W, 0.06, WALL_T + 0.02), trim, false)
	box(root, Vector3(0.0, 0.015, -WALL_T * 0.5), Vector3(EXIT_W, 0.03, WALL_T + 0.04), mats.wood_light, false)
	# lit EXIT sign box above the doorway
	var sign_c := Vector3(0.0, EXIT_H + 1.15, 0.16)
	var shell := MeshKit.chamfer_box(Vector3(1.9, 0.75, 0.24), 0.04, Vector3.ZERO, Transform3D(Basis.IDENTITY, sign_c))
	mesh_node(root, CM.commit(shell, mats.switch_plate))
	var face := StandardMaterial3D.new()
	face.albedo_color = Color(0.96, 0.95, 0.9)
	face.emission_enabled = true
	face.emission = Color(1.0, 0.96, 0.9)
	face.emission_energy_multiplier = 0.6
	box(root, sign_c + Vector3(0.0, 0.0, 0.125), Vector3(1.7, 0.58, 0.01), face, false)
	var l := label(root, "EXIT", sign_c + Vector3(0.0, -0.01, 0.135), Color(0.95, 0.12, 0.08), 150, 0.0034)
	l.shaded = false
	l.modulate = Color(2.2, 0.25, 0.15)
	box(root, sign_c + Vector3(0.0, 0.5, -0.06), Vector3(0.3, 0.25, 0.12), mats.switch_plate, false)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.3, 0.2)
	glow.light_energy = 0.5
	glow.omni_range = 3.0
	glow.position = sign_c + Vector3(0.0, 0.0, 0.6)
	root.add_child(glow)

# ---------------------------------------------------------------- switches and outlets

func _switches() -> void:
	var plate: Material = mats.switch_plate
	# beside the entrance door and the EXIT doorway, and an outlet on the window wall with a lamp cord
	box(hall, Vector3(DOOR_X - DOOR_W * 0.5 - 0.75, 2.55, Z_N - 0.03), Vector3(0.22, 0.36, 0.04), plate, false)
	box(hall, Vector3(DOOR_X - DOOR_W * 0.5 - 0.75, 2.55, Z_N - 0.055), Vector3(0.05, 0.12, 0.03), plate, false)
	box(hall, Vector3(EXIT_X + EXIT_W * 0.5 + 0.9, 2.55, Z_S + 0.03), Vector3(0.22, 0.36, 0.04), plate, false)
	box(hall, Vector3(EXIT_X + EXIT_W * 0.5 + 0.9, 2.55, Z_S + 0.055), Vector3(0.05, 0.12, 0.03), plate, false)
	for z in [-7.9, 3.2]:
		box(hall, Vector3(-HW + 0.03, 0.75, float(z)), Vector3(0.04, 0.3, 0.2), plate, false)
		for dy in [-0.06, 0.06]:
			box(hall, Vector3(-HW + 0.055, 0.75 + float(dy), float(z)), Vector3(0.02, 0.06, 0.08), _dark(), false)
	var cord := MeshKit.tube(MeshKit.smooth(PackedVector3Array([Vector3(-HW + 0.08, 0.7, -7.9), Vector3(-HW + 0.3, 0.1, -7.7), Vector3(-HW + 0.6, 0.03, -6.9), Vector3(-HW + 0.5, 0.03, -5.6)]), 6), 0.025, 0.025, 6)
	mesh_node(hall, CM.commit(cord, _dark()), Transform3D.IDENTITY, false)

# ---------------------------------------------------------------- the yard outside

func _yard() -> void:
	var yard := Node3D.new()
	yard.name = "BackYard"
	hall.add_child(yard)
	var gy := -0.55
	var pm := PlaneMesh.new()
	pm.size = Vector2(130.0, 200.0)
	var g := MeshInstance3D.new()
	g.mesh = pm
	g.material_override = mats.grass
	g.position = Vector3(-HW - 65.0, gy, -4.0)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	yard.add_child(g)
	# foundation strip and a mulch bed of flowering shrubs under the windows
	box(yard, Vector3(-HW - WALL_T - 0.3, gy + 0.3, -4.0), Vector3(0.6, 0.9, Z_N - Z_S + 6.0), mats.stone, false)
	box(yard, Vector3(-HW - 3.0, gy + 0.05, -4.0), Vector3(4.8, 0.12, Z_N - Z_S + 4.0), mats.mulch, false)
	var bush_arr: Array = []
	var bloom_xf: Array[Transform3D] = []
	for i in 13:
		var z := Z_N - 1.0 - float(i) * (Z_N - Z_S - 2.0) / 12.0 + _rng.randf_range(-0.8, 0.8)
		var c := Vector3(-HW - _rng.randf_range(2.0, 3.8), gy + 0.6, z)
		var r := Vector3(_rng.randf_range(1.1, 1.6), _rng.randf_range(0.9, 1.4), _rng.randf_range(1.1, 1.6))
		bush_arr = MeshKit.merge(bush_arr, MeshKit.boulder(300 + i, r, 2, 0.35, 0.2), Transform3D(Basis.IDENTITY, c))
		for k in 9:
			var dir := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.2, 1.0), _rng.randf_range(-1, 1)).normalized()
			bloom_xf.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * _rng.randf_range(0.7, 1.2)), c + dir * r * 0.95))
	mesh_node(yard, CM.commit(bush_arr, mats.hedge), Transform3D.IDENTITY, false)
	_multi(yard, _bloom_mesh(), bloom_xf, mats.flower_cols[0])
	# stepping-stone path out to the lawn
	for i in 8:
		var cyl := CylinderMesh.new()
		cyl.top_radius = _rng.randf_range(0.6, 0.85)
		cyl.bottom_radius = cyl.top_radius
		cyl.height = 0.1
		cyl.radial_segments = 10
		var s := MeshInstance3D.new()
		s.mesh = cyl
		s.material_override = mats.stone
		s.position = Vector3(-HW - 6.0 - float(i) * 2.1, gy + 0.03, 1.0 + sin(float(i) * 0.7) * 2.0)
		s.scale = Vector3(1.0, 1.0, 0.75)
		s.rotation.y = _rng.randf() * TAU
		yard.add_child(s)
	# hedge rows along the fence, the fence, trees and the neighbours' houses
	var fx := -HW - 32.0
	var hedge_arr: Array = []
	var z := 40.0
	while z > -50.0:
		var r2 := Vector3(_rng.randf_range(2.0, 2.8), _rng.randf_range(1.8, 2.6), _rng.randf_range(2.0, 2.6))
		hedge_arr = MeshKit.merge(hedge_arr, MeshKit.boulder(500 + int(z * 3.0), r2, 2, 0.3, 0.25), Transform3D(Basis.IDENTITY, Vector3(fx + 2.6, gy + r2.y * 0.6, z)))
		z -= _rng.randf_range(3.0, 4.2)
	mesh_node(yard, CM.commit(hedge_arr, mats.hedge), Transform3D.IDENTITY, false)
	_fence(yard, fx, gy)
	_flower_bed(yard, Vector3(fx + 7.0, gy, 14.0), 9.0)
	_flower_bed(yard, Vector3(fx + 6.0, gy, -20.0), 11.0)
	for spec in [["Tree_2", Vector3(-HW - 17.0, gy, 10.0), 26.0], ["Tree_8", Vector3(-HW - 24.0, gy, -18.0), 24.0], ["Tree_1", Vector3(-HW - 52.0, gy, -2.0), 30.0], ["Tree_10", Vector3(-HW - 60.0, gy, 34.0), 28.0], ["Tree_3", Vector3(-HW - 58.0, gy, -40.0), 27.0]]:
		_tree(yard, str(spec[0]), spec[1], float(spec[2]))
	_house(yard, Vector3(fx - 22.0, gy, 18.0), 26.0, 15.0, mats.siding_cream)
	_house(yard, Vector3(fx - 26.0, gy, -20.0), 30.0, 14.0, mats.siding_grey)
	_house(yard, Vector3(fx - 30.0, gy, -56.0), 24.0, 14.0, mats.siding_cream)

func _multi(parent: Node3D, mesh: Mesh, xfs: Array[Transform3D], mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

func _bloom_mesh() -> Mesh:
	var sm := SphereMesh.new()
	sm.radius = 0.28
	sm.height = 0.45
	sm.radial_segments = 8
	sm.rings = 4
	return sm

func _flower_bed(parent: Node3D, c: Vector3, length: float) -> void:
	box(parent, c + Vector3(0.0, 0.05, 0.0), Vector3(3.2, 0.14, length), mats.mulch, false)
	for k in mats.flower_cols.size():
		var xfs: Array[Transform3D] = []
		for i in 14:
			var p := c + Vector3(_rng.randf_range(-1.3, 1.3), _rng.randf_range(0.5, 1.6), _rng.randf_range(-length * 0.45, length * 0.45))
			xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * _rng.randf_range(0.8, 1.4)), p))
		_multi(parent, _bloom_mesh(), xfs, mats.flower_cols[k])
	var leaf_arr: Array = []
	for i in 6:
		var p2 := c + Vector3(_rng.randf_range(-1.0, 1.0), 0.8, _rng.randf_range(-length * 0.4, length * 0.4))
		leaf_arr = MeshKit.merge(leaf_arr, MeshKit.boulder(700 + i, Vector3(1.0, 0.9, 1.1), 1, 0.3, 0.3), Transform3D(Basis.IDENTITY, p2))
	mesh_node(parent, CM.commit(leaf_arr, mats.hedge), Transform3D.IDENTITY, false)

func _fence(parent: Node3D, fx: float, gy: float) -> void:
	var arr: Array = []
	var z := 46.0
	var fh := 4.4
	while z > -56.0:
		arr = MeshKit.merge(arr, MeshKit.chamfer_box(Vector3(0.35, fh + 0.4, 0.35), 0.03, Vector3(fx, gy + (fh + 0.4) * 0.5, z)))
		for b in 9:
			var bz := z - 0.3 - float(b) * 0.3
			arr = MeshKit.merge(arr, MeshKit.chamfer_box(Vector3(0.08, fh, 0.27), 0.015, Vector3(fx + 0.12, gy + fh * 0.5, bz)))
		for ry in [0.8, fh - 0.6]:
			arr = MeshKit.merge(arr, MeshKit.chamfer_box(Vector3(0.12, 0.25, 2.8), 0.02, Vector3(fx - 0.05, gy + float(ry), z - 1.4)))
		z -= 2.8
	mesh_node(parent, CM.commit(arr, mats.fence_wood), Transform3D.IDENTITY, false)

func _tree(parent: Node3D, nm: String, pos: Vector3, height: float) -> void:
	var path := TREE_DIR + nm + ".fbx"
	if not ResourceLoader.exists(path):
		return
	var ps := load(path) as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	var found: Array = []
	_find_mesh(inst, Transform3D.IDENTITY, found)
	inst.free()
	if found.is_empty():
		return
	var src: Mesh = found[0]
	var xf: Transform3D = found[1]
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var sname: String = (src as ArrayMesh).surface_get_name(s) if src is ArrayMesh else ""
		var om := src.surface_get_material(s)
		var tag: String = sname + (om.resource_name if om != null else "")
		var arr := MeshKit.merge([], src.surface_get_arrays(s), xf)
		MeshKit.commit(arr, mats.bark if tag.contains("Bark") else mats.leaves, out)
	var aabb := out.get_aabb()
	var sc := height / maxf(aabb.size.y, 0.01)
	var mi := MeshInstance3D.new()
	mi.mesh = out
	mi.scale = Vector3.ONE * sc
	mi.position = pos - Vector3(0.0, aabb.position.y * sc, 0.0)
	mi.rotation.y = _rng.randf() * TAU
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)

func _find_mesh(n: Node, xf: Transform3D, out: Array) -> void:
	if not out.is_empty():
		return
	var cur := xf
	if n is Node3D:
		cur = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append((n as MeshInstance3D).mesh)
		out.append(cur)
		return
	for c in n.get_children():
		_find_mesh(c, cur, out)

## Two-storey suburban house seen over the fence: lap siding, a gabled shingle roof, white-trimmed windows, a porch.
func _house(parent: Node3D, c: Vector3, w: float, story: float, siding: Material) -> void:
	var root := Node3D.new()
	root.position = c
	parent.add_child(root)
	var d := 16.0
	var wall_h := story
	box(root, Vector3(0.0, wall_h * 0.5, 0.0), Vector3(d, wall_h, w), siding, false)
	# gable roof: two sloped slabs and gable-end triangles
	var rise := 6.5
	var half := d * 0.5 + 0.9
	var slope := atan2(rise, half)
	var slab_len := sqrt(half * half + rise * rise)
	for s in [-1.0, 1.0]:
		var sl := box(root, Vector3(float(s) * half * 0.5, wall_h + rise * 0.5, 0.0), Vector3(slab_len, 0.35, w + 1.8), mats.roof, false)
		sl.rotation.z = -float(s) * slope
	var gable := PackedVector3Array()
	for zz in [w * 0.5 - 0.01, -w * 0.5 + 0.01]:
		gable.append_array([Vector3(-d * 0.5, wall_h, float(zz)), Vector3(d * 0.5, wall_h, float(zz)), Vector3(0.0, wall_h + rise, float(zz))])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = gable
	var gm := ArrayMesh.new()
	gm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.86, 0.84, 0.78)
	gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	gm.surface_set_material(0, gmat)
	mesh_node(root, gm, Transform3D.IDENTITY, false)
	# windows on the face toward the yard (+x)
	var fx := d * 0.5 + 0.05
	for row in [story * 0.28, story * 0.72]:
		for k in 4:
			var wz := -w * 0.5 + w * (float(k) + 0.5) / 4.0
			box(root, Vector3(fx, float(row), wz), Vector3(0.1, 3.0, 2.2), mats.house_window, false)
			box(root, Vector3(fx + 0.05, float(row), wz), Vector3(0.08, 3.3, 0.18), mats.paint_white, false)
			box(root, Vector3(fx + 0.05, float(row), wz), Vector3(0.08, 0.18, 2.5), mats.paint_white, false)
			for s in [-1.0, 1.0]:
				box(root, Vector3(fx + 0.05, float(row), wz + float(s) * 1.2), Vector3(0.1, 3.4, 0.18), mats.paint_white, false)
	# corner boards and a porch with railing
	for s in [-1.0, 1.0]:
		box(root, Vector3(fx, wall_h * 0.5, float(s) * (w * 0.5 - 0.1)), Vector3(0.2, wall_h, 0.3), mats.paint_white, false)
	box(root, Vector3(fx + 2.2, 0.6, w * 0.15), Vector3(4.4, 0.3, w * 0.45), mats.fence_wood, false)
	box(root, Vector3(fx + 4.3, 1.7, w * 0.15), Vector3(0.15, 0.15, w * 0.45), mats.paint_white, false)
	for k in 12:
		box(root, Vector3(fx + 4.3, 1.15, w * 0.15 - w * 0.22 + float(k) * w * 0.45 / 11.0), Vector3(0.1, 1.1, 0.1), mats.paint_white, false)
	box(root, Vector3(fx + 4.3, 3.7, w * 0.15 - w * 0.22), Vector3(0.25, 6.2, 0.25), mats.paint_white, false)
	box(root, Vector3(fx + 4.3, 3.7, w * 0.15 + w * 0.22), Vector3(0.25, 6.2, 0.25), mats.paint_white, false)
	box(root, Vector3(fx + 2.2, 6.9, w * 0.15), Vector3(4.8, 0.3, w * 0.5), mats.roof, false)
