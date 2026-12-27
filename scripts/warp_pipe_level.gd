extends RefCounted
## Layout and builder of the Warp Pipe car's side-scrolling course (mario_car_1).
## The course runs along the car's long axis on one plane (x = LANE_X) and is seen from the side: `u` is metres travelled from the
## start bulkhead (screen right), y is height. One tile = 1 m = 16 art pixels (warp_pipe_art.gd).
## The layout is this game's own: five ground runs split by pits, pipes of mixed height, floating deck rows with cache boxes,
## two stepped ziggurats, a hidden sky deck reached by the warp pipes, and the EXIT gate at the far end.

const Art := preload("res://scripts/warp_pipe_art.gd")

const LANE_X := 0.0
## World z of u = 0. The player start (z = 14) is u = 2.
const U0 := 16.0
## Thickness of every collider across the lane (the player never leaves x = LANE_X).
const DEPTH := 5.0
const VIEW_U_MIN := -3.0
const VIEW_U_MAX := 183.0
const WALL_TOP := 16

## Depth layers (x). The camera sits at +x, so bigger = nearer.
const X_SKY := -60.0
const X_SUN := -58.0
const X_SKYLINE := -55.0
const X_CLOUD := -52.0
const X_HILL_FAR := -48.0
const X_HILL_NEAR := -44.0
const X_PROP := -0.7
const X_TILE := -0.45
const X_BOX := -0.42
const X_ENTITY := 0.45
const X_PIPE := 0.9

## Ground runs [u0, u1): everything between them is a pit.
const GROUND := [[-8, 38], [41, 66], [70, 104], [107, 131], [137, 190]]
## Hull-plating columns [u, height].
const STAIRS := [
	[63, 1], [64, 2], [65, 3],
	[76, 1], [77, 2], [78, 3], [79, 3], [80, 3], [83, 2], [84, 4], [85, 4], [86, 3], [87, 2], [88, 1],
	[157, 1], [158, 2], [159, 3], [160, 4], [161, 5], [162, 5], [163, 5], [164, 3], [165, 1],
]
## Floating tiles [u, y (underside), kind]: "B" deck plate, "M" data cache box, "S" overdrive (speed) box.
const ROWS := [
	[9, 3, "M"],
	[14, 3, "B"], [15, 3, "M"], [16, 3, "B"], [17, 3, "S"], [18, 3, "B"], [16, 7, "M"],
	[47, 3, "B"], [48, 3, "M"], [49, 3, "B"],
	# hidden sky deck (warp pipe exit, hidden chest)
	[44, 6, "B"], [45, 6, "B"], [46, 6, "B"], [47, 6, "B"], [48, 6, "B"], [49, 6, "B"], [50, 6, "B"], [51, 6, "B"], [52, 6, "B"],
	[72, 3, "M"], [81, 3, "M"],
	[110, 3, "B"], [111, 3, "B"], [112, 3, "S"], [113, 3, "B"], [114, 3, "M"], [115, 3, "B"], [116, 3, "B"],
	[112, 7, "M"], [113, 7, "B"], [114, 7, "M"],
	[125, 3, "M"],
	[133, 0, "B"], [134, 0, "B"],
	[141, 3, "S"], [146, 3, "M"], [147, 3, "B"], [148, 3, "M"],
	[168, 3, "M"],
]
## Pipes [u (left edge), base y, height, kind, warp id]: kind 0 = empty, 1 = Tech Flytrap inside, 2 = warp pipe.
const PIPES := [
	[21, 0, 2.0, 1, -1], [31, 0, 1.5, 2, 0], [44, 7, 1.0, 2, 0],
	[57, 0, 2.0, 1, -1], [92, 0, 2.25, 1, -1], [100, 0, 1.5, 1, -1],
	[118, 0, 2.0, 1, -1], [152, 0, 1.5, 1, -1],
]
## Rail Crawler walkers [spawn u, patrol min u, patrol max u] (all on the ground, y = 0).
const WALKERS := [
	[27.0, 23.8, 30.2], [45.0, 41.8, 56.2], [52.0, 41.8, 56.2], [73.0, 70.8, 75.2], [97.0, 94.9, 99.2],
	[111.0, 107.8, 117.2], [115.0, 107.8, 117.2], [124.0, 120.8, 130.2],
	[140.0, 137.8, 151.2], [145.0, 137.8, 151.2], [149.5, 137.8, 151.2], [169.0, 166.8, 172.5],
]
## Resting Data Chips [u, y].
const CHIPS := [
	[38.6, 2.6], [39.5, 3.1], [40.4, 2.6],
	[46.5, 8.2], [47.5, 8.2], [48.5, 8.2], [49.5, 8.2], [51.5, 8.2],
	[66.8, 4.6], [68.0, 5.0], [69.2, 4.4],
	[104.6, 2.6], [105.5, 3.1], [106.4, 2.6],
	[132.0, 2.6], [134.0, 3.0], [136.0, 2.6],
	[161.5, 6.6], [162.5, 6.6],
]
## Ground props [u, kind]: 0 reeds, 1 shrub, 2 signal post, 3 rail lamp.
const PROPS := [
	[4.5, 2], [6.5, 0], [11.0, 1], [19.5, 3], [25.0, 0], [28.5, 1], [34.5, 0], [36.0, 3],
	[42.5, 1], [50.5, 0], [54.0, 3], [60.0, 1], [61.5, 0],
	[71.0, 0], [74.5, 3], [90.5, 1], [95.5, 0], [98.5, 3], [102.5, 1],
	[108.0, 0], [121.0, 2], [122.0, 1], [127.0, 3], [129.0, 0],
	[138.5, 2], [143.0, 1], [144.5, 0], [150.0, 3], [155.0, 0], [166.5, 1], [170.0, 3], [178.0, 0],
]
const EXIT_U := 175.0
const CHEST_U := 50.5
const CHEST_Y := 7.0

static func z_of(u: float) -> float:
	return U0 - u

static func u_of(z: float) -> float:
	return U0 - z

static func pos(u: float, y: float, x: float = LANE_X) -> Vector3:
	return Vector3(x, y, U0 - u)

## True when u is over a ground run, at least `margin` in from its ends.
static func over_ground(u: float, margin: float = 0.0) -> bool:
	for g in GROUND:
		if u >= float(g[0]) + margin and u <= float(g[1]) - margin:
			return true
	return false

# ---------------------------------------------------------------- primitives

static func solid(parent: Node, u0: float, y0: float, u1: float, y1: float, body_name: String = "") -> StaticBody3D:
	var sb := StaticBody3D.new()
	if body_name != "":
		sb.name = body_name
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(DEPTH, y1 - y0, u1 - u0)
	cs.shape = shape
	sb.add_child(cs)
	sb.position = pos((u0 + u1) * 0.5, (y0 + y1) * 0.5)
	parent.add_child(sb)
	return sb

## A camera-facing textured panel: lower-left corner at (u, y), size in metres. Local +x of the mesh runs down the line (screen right).
static var _sprite_meshes: Dictionary = {}
static var _sprite_mats: Dictionary = {}

static func sprite(parent: Node, t: Texture2D, u: float, y: float, x: float, w: float = -1.0, h: float = -1.0, cutout: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if w <= 0.0:
		w = float(t.get_width()) / float(Art.PX)
	if h <= 0.0:
		h = float(t.get_height()) / float(Art.PX)
	# Sprites with the same texture / size share one quad mesh and one material (never changed afterwards): fewer resources and state changes.
	var mk := "%d_%s_%s" % [t.get_instance_id(), str(snappedf(w, 0.0001)), str(snappedf(h, 0.0001))]
	if not _sprite_meshes.has(mk):
		var qm := QuadMesh.new()
		qm.size = Vector2(w, h)
		_sprite_meshes[mk] = qm
	mi.mesh = _sprite_meshes[mk]
	var tk := "%d_%s" % [t.get_instance_id(), str(cutout)]
	if not _sprite_mats.has(tk):
		_sprite_mats[tk] = Art.mat(t, cutout)
	mi.material_override = _sprite_mats[tk]
	mi.rotation.y = PI * 0.5
	mi.position = pos(u + w * 0.5, y + h * 0.5, x)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _tile(st: SurfaceTool, id: int, u: float, y: float, x: float = X_TILE) -> void:
	var r := Art.tile_uv(id)
	var z0 := z_of(u)
	var z1 := z_of(u + 1.0)
	var a := Vector3(x, y, z0) # lower-left
	var b := Vector3(x, y, z1) # lower-right
	var c := Vector3(x, y + 1.0, z1) # upper-right
	var d := Vector3(x, y + 1.0, z0) # upper-left
	var ua := Vector2(r.position.x, r.end.y)
	var ub := Vector2(r.end.x, r.end.y)
	var uc := Vector2(r.end.x, r.position.y)
	var ud := Vector2(r.position.x, r.position.y)
	for tri in [[a, ua, b, ub, c, uc], [a, ua, c, uc, d, ud]]:
		for k in 3:
			st.set_uv(tri[k * 2 + 1])
			st.add_vertex(tri[k * 2])

# ---------------------------------------------------------------- build

## Builds terrain art + colliders under `root`. Returns {"pipes": [...], "boxes": [...]} for the car to populate.
static func build(root: Node3D) -> Dictionary:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# ground runs
	for g in GROUND:
		var a: int = g[0]
		var b: int = g[1]
		solid(root, a, -4.0, b, 0.0, "Ground")
		for u in range(a, b):
			var alt := Art.h2(u, 0, 7) > 0.5
			var top: int = Art.T.TOP_B if alt else Art.T.TOP_A
			var fill: int = Art.T.FILL_B if alt else Art.T.FILL_A
			var l := u == a
			var r := u == b - 1
			_tile(st, Art.T.TOP_L if l else (Art.T.TOP_R if r else top), u, -1.0)
			for row in 3:
				var f2: int = Art.T.FILL_B if Art.h2(u, row, 8) > 0.5 else Art.T.FILL_A
				_tile(st, Art.T.FILL_L if l else (Art.T.FILL_R if r else (fill if row == 0 else f2)), u, -2.0 - row)
	# stair columns (equal neighbours share one collider so the tops stay seamless)
	var i := 0
	while i < STAIRS.size():
		var u0: int = STAIRS[i][0]
		var hgt: int = STAIRS[i][1]
		var j := i
		while j + 1 < STAIRS.size() and int(STAIRS[j + 1][1]) == hgt and int(STAIRS[j + 1][0]) == int(STAIRS[j][0]) + 1:
			j += 1
		solid(root, u0, 0.0, int(STAIRS[j][0]) + 1, hgt)
		for k in range(i, j + 1):
			for y in hgt:
				var lit := y == hgt - 1 and Art.h2(int(STAIRS[k][0]), y, 9) > 0.6
				_tile(st, Art.T.BLOCK_LIT if lit else Art.T.BLOCK, int(STAIRS[k][0]), y)
		i = j + 1
	# floating rows
	var boxes: Array = []
	var run_start := -1
	for n in ROWS.size():
		var e: Array = ROWS[n]
		var kind: String = e[2]
		if kind != "B":
			boxes.append({"u": float(e[0]), "y": float(e[1]), "kind": kind})
			continue
		_tile(st, Art.T.BRICK_LED if Art.h2(int(e[0]), int(e[1]), 10) > 0.7 else Art.T.BRICK, int(e[0]), int(e[1]))
		if run_start < 0:
			run_start = n
		var last := n == ROWS.size() - 1
		var cont := false
		if not last:
			var nx: Array = ROWS[n + 1]
			cont = str(nx[2]) == "B" and int(nx[1]) == int(e[1]) and int(nx[0]) == int(e[0]) + 1
		if not cont:
			solid(root, int(ROWS[run_start][0]), int(e[1]), int(e[0]) + 1, int(e[1]) + 1)
			run_start = -1
	# bulkheads at both ends
	for wall in [[-3, 0], [180, 183]]:
		solid(root, wall[0], -4.0, wall[1], WALL_TOP + 6.0)
		for u in range(int(wall[0]), int(wall[1])):
			for y in range(0, WALL_TOP):
				var id: int = Art.T.WALL
				if y == 0 or y == 6:
					id = Art.T.HAZARD
				elif u == int(wall[0]) + 1:
					id = Art.T.WALL_LAMP if y % 4 == 3 else Art.T.WALL_RIB
				_tile(st, id, u, y)
	# a face of deck plate in front of the hidden chest, so only its lid shows above the sky deck
	for u in [int(floorf(CHEST_U)) - 1, int(floorf(CHEST_U)), int(floorf(CHEST_U)) + 1]:
		_tile(st, Art.T.BRICK, u, CHEST_Y - 1.0, 0.75)
	var mi := MeshInstance3D.new()
	mi.name = "CourseTiles"
	mi.mesh = st.commit()
	mi.material_override = Art.mat(Art.atlas(), true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	# pipes
	var pipes: Array = []
	for p in PIPES:
		var pu: float = p[0]
		var py: float = p[1]
		var ph: float = p[2]
		var kind: int = p[3]
		solid(root, pu, py, pu + 2.0, py + ph, "Pipe")
		sprite(root, Art.pipe(int(round(ph * Art.PX)), 1 if kind == 2 else 0), pu, py, X_PIPE)
		pipes.append({"u": pu + 1.0, "base": py, "top": py + ph, "h": ph, "kind": kind, "warp": int(p[4])})
	# props, the sealed entry door
	for pr in PROPS:
		var t: Texture2D
		match int(pr[1]):
			0: t = Art.reeds()
			1: t = Art.shrub()
			2: t = Art.signpost()
			_: t = Art.lamp()
		var w := float(t.get_width()) / float(Art.PX)
		var drop := 0.125 if int(pr[1]) == 0 else 0.0 # the reeds art has 2 empty rows under its base
		sprite(root, t, float(pr[0]) - w * 0.5, -drop, X_PROP)
	sprite(root, Art.entry_door(), -3.0, 0.0, X_TILE + 0.02)
	return {"pipes": pipes, "boxes": boxes}

## Sky, sun, skyline, hills and clouds. Returns the parallax layers [{node, factor, drift}] the car scrolls with its camera:
## factor 1 = glued to the camera (sky), lower = slides past more quickly (nearer).
static func build_backdrop(root: Node3D) -> Array:
	var layers: Array = []
	var span := VIEW_U_MAX - VIEW_U_MIN
	var defs := [
		# texture, x, y of the strip's base, factor, tile height in m (<= 0: from the art)
		[Art.sky(), X_SKY, -1.0, 1.0, -1.0],
		[Art.skyline(), X_SKYLINE, 0.625, 0.9, -1.0],
		[Art.hills(0), X_HILL_FAR, -0.375, 0.78, -1.0],
		[Art.hills(1), X_HILL_NEAR, -1.625, 0.6, -1.0],
	]
	for d in defs:
		var t: Texture2D = d[0]
		var f: float = d[3]
		var tile_h := float(d[4]) if float(d[4]) > 0.0 else float(t.get_height()) / float(Art.PX)
		var tile_w := float(t.get_width()) / float(Art.PX)
		if float(d[4]) > 0.0:
			tile_w = tile_h * float(t.get_width()) / float(t.get_height())
		var width := 44.0 + (1.0 - f) * span + tile_w
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(width, tile_h)
		mi.mesh = qm
		var m := Art.mat(t, f < 1.0, true)
		m.uv1_scale = Vector3(width / tile_w, 1.0, 1.0)
		mi.material_override = m
		mi.rotation.y = PI * 0.5
		mi.position = Vector3(float(d[1]), float(d[2]) + tile_h * 0.5, 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		layers.append({"node": mi, "factor": f, "drift": 0.0, "follow_y": f >= 1.0, "base_y": mi.position.y})
	# the sun rides with the sky
	var sun := sprite(root, Art.sun(), 0.0, 1.625, X_SUN)
	layers.append({"node": sun, "factor": 0.97, "drift": 0.0, "follow_y": false, "base_y": sun.position.y, "offset": 5.0, "pinned": true})
	# clouds
	for c in 14:
		var t2 := Art.cloud(c % 3)
		var cu := -10.0 + float(c) * 9.5 + Art.h2(c, 1, 40) * 5.0
		var cy := snappedf(5.6 + Art.h2(c, 2, 41) * 3.6, 0.0625)
		var cl := sprite(root, t2, 0.0, cy, X_CLOUD + float(c % 3) * 0.3)
		layers.append({"node": cl, "factor": 0.7, "drift": 0.25 + 0.2 * Art.h2(c, 3, 42), "follow_y": false, "base_y": cl.position.y, "offset": cu})
	return layers
