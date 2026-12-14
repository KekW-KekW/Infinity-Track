extends RefCounted
## Biodome Forest layout (jungle_car_1), read straight off the owner's top-down picture
## (Gemini_Generated_Image_ng6ewmng6ewmng6e.jpeg, 2048 x 2048). Every spot below is written in that picture's pixels and turned into
## world metres by w(): the picture's left edge (the airlock) is the car's entrance end (+z), its right edge (the rock-framed EXIT) the
## far end (-z); the picture's top is the car's left side (-x) as you walk in. Ground height, the stream, trails and the dome outline
## all live here so the terrain, the props, the flora and the Forest Monster's footing agree with each other.

const PX0 := 250.0   ## picture x of the entrance glass
const PX1 := 1790.0  ## picture x of the EXIT
const PY_MID := 1000.0
const Z_ENTRY := 16.0
const Z_EXIT := -48.0
const SZ := (Z_ENTRY - Z_EXIT) / (PX1 - PX0)  ## metres per picture pixel along the car
const SX := 0.01875                            ## metres per picture pixel across the car
## Dome footprint: a superellipse (rounded rectangle) like the picture's glass ring.
const DOME_ZC := -17.0
const DOME_A := 16.0   ## half width
const DOME_B := 34.5   ## half length
const DOME_N := 3.2
const WALK_INSET_M := 2.4 ## walkable area ends this many metres inside the glass (the dense rim of ferns and the berm lie beyond)

var s: float = 1.0 ## biodome_scale
var dome_h: float = 17.0

## Stream: [px, py, water level (m), half width (m)]. A big step in level between two nodes is a waterfall.
const STREAM := [
	[395, 395, 1.65, 0.85], [440, 455, 1.62, 0.95], [482, 508, 1.02, 1.0], [535, 565, 0.98, 1.05], [580, 625, 0.92, 1.1],
	[628, 692, 0.08, 1.2], [680, 770, -0.08, 1.3], [745, 845, -0.12, 1.35], [815, 925, -0.13, 1.45], [880, 990, -0.14, 1.75],
	[960, 1040, -0.15, 1.8], [1040, 1100, -0.16, 1.5], [1085, 1160, -0.17, 1.3], [1112, 1218, -0.42, 1.2], [1120, 1300, -0.44, 1.25],
	[1130, 1390, -0.45, 1.25], [1165, 1475, -0.46, 1.25], [1215, 1560, -0.47, 1.3], [1255, 1640, -0.48, 1.3], [1288, 1718, -0.95, 1.2],
	[1300, 1790, -1.0, 1.1],
]
## Trails: [half width (m), [px, py], ...]
const TRAILS := [
	[1.25, [255, 1000], [330, 995], [420, 975], [520, 960]],
	[0.8, [520, 960], [470, 860], [440, 760], [445, 680]],
	[1.0, [520, 960], [600, 965], [680, 970], [717, 965]],
	[1.0, [774, 728], [840, 700], [930, 690], [1000, 690], [1060, 700]],
	[0.8, [905, 640], [950, 520], [1000, 470], [1045, 530], [1062, 620], [1060, 700]],
	[1.2, [1060, 700], [1150, 660], [1250, 650], [1350, 690], [1440, 740], [1530, 830], [1620, 920], [1700, 962], [1790, 985]],
	[1.0, [520, 960], [530, 1080], [512, 1220], [532, 1380], [600, 1520], [720, 1600], [860, 1580], [980, 1500], [1050, 1470], [1078, 1453]],
	[1.0, [1185, 1325], [1240, 1300], [1330, 1240], [1420, 1150], [1520, 1060], [1620, 1000], [1700, 975]],
	[0.9, [560, 1010], [660, 1050], [770, 1110], [860, 1150], [902, 1155]],
	[0.9, [938, 872], [1000, 860], [1100, 880], [1200, 920], [1300, 950], [1420, 975], [1530, 1010], [1620, 1000]],
]
## Footbridges: [stream node, west/entrance-side end (px, py), far end (px, py), has rails]
const BRIDGE_ENDS := [[7, [717, 965], [774, 728], true], [15, [1078, 1453], [1185, 1325], false]]
## Stepping-stone ford across the wide shallows.
const FORD_ENDS := [[902, 1155], [938, 872]]
## Open dirt clearings: [px, py, radius (m)]
const CLEARINGS := [[400, 1000, 2.8], [1250, 670, 4.6], [915, 1035, 2.2], [1705, 965, 3.6], [520, 960, 2.2]]
## Raised knoll under the ancient tree: [px, py, radius x (m), radius z (m), height]
const KNOLL := [770, 470, 3.6, 6.2, 1.3]
## Rocky spring hill the stream rises from.
const SPRING := [400, 400, 3.2, 3.8, 1.9]
## Small pond: [px, py, radius x, radius z]
const POND := [1400, 1400, 1.5, 2.3]
## Boulders: [px, py, radius (m), height factor]
const ROCKS := [
	[360, 330, 1.3, 0.9], [420, 330, 1.0, 0.8], [340, 420, 0.9, 0.75], [445, 375, 0.7, 0.6], [1010, 390, 1.2, 0.8], [1110, 560, 0.9, 0.75],
	[860, 610, 0.9, 0.8], [1290, 1500, 0.6, 0.7], [790, 1660, 0.7, 0.7], [300, 1090, 0.5, 0.6], [1500, 1180, 0.7, 0.7], [700, 1450, 0.5, 0.6],
	[1500, 640, 0.7, 0.6], [1415, 838, 1.4, 0.95], [1455, 870, 1.1, 0.8], [1370, 868, 0.9, 0.7], [1360, 1330, 0.5, 0.6], [1440, 1460, 0.45, 0.6],
	[640, 420, 0.9, 0.7], [1180, 1700, 0.8, 0.7], [1560, 1330, 0.6, 0.6], [930, 400, 0.7, 0.6],
]
## Trees: [px, py, model, scale, hero]. Hero trees get exposed roots, moss and glowing knots.
const TREES := [
	[770, 470, "Tree_6", 1.85, true], [700, 1270, "Tree_3", 1.6, true], [300, 760, "Pine_3", 0.9, false], [330, 1330, "Pine_1", 0.85, false],
	[1440, 490, "Tree_2", 1.25, false], [1410, 835, "Tree_9", 1.0, false], [1265, 1080, "Tree_7", 1.15, false], [1300, 330, "Pine_5", 1.0, false],
	[1600, 640, "Pine_2", 0.95, false], [1620, 560, "DeadBirch_2", 1.0, false], [1650, 1280, "Pine_4", 1.1, false], [1560, 1560, "Pine_1", 1.0, false],
	[1620, 1420, "Tree_8", 1.1, false], [600, 1760, "Tree_4", 1.2, false], [950, 1720, "Tree_10", 1.25, false], [1460, 1240, "DeadTree_7", 0.75, false],
	[420, 1650, "Pine_2", 0.9, false], [1150, 330, "Tree_5", 1.15, false], [560, 300, "Pine_4", 1.0, false], [1720, 1500, "Tree_1", 1.1, false],
]
## Round bushes: [px, py, radius (m)]
const BUSHES := [[1000, 770, 1.0], [470, 1180, 0.8], [1210, 520, 0.9], [1580, 760, 0.8], [880, 1330, 0.85]]
## Fallen logs: [[px, py], [px, py], radius (m)]
const LOGS := [[[1065, 475], [1195, 425], 0.42], [[850, 1450], [1000, 1410], 0.45], [[380, 1250], [450, 1330], 0.3]]
## Stumps: [px, py, radius (m)]
const STUMPS := [[620, 1150, 0.6], [1180, 800, 0.4]]
## Mushroom clusters: [px, py, kind (0 red, 1 violet glow, 2 orange), count]
const MUSHROOMS := [[380, 800, 1, 7], [440, 1300, 0, 6], [660, 470, 0, 5], [1240, 520, 2, 6], [1640, 840, 2, 4], [1380, 1520, 0, 5],
	[1560, 1450, 1, 9], [1100, 1540, 2, 5], [890, 580, 0, 4], [1180, 1430, 1, 4]]
## Bio-luminescent flora: [px, py, kind (0 cyan lily, 1 blue bulbs)]
const GLOW := [[880, 540, 0], [1340, 470, 0], [1500, 600, 0], [650, 1080, 0], [520, 1560, 0], [1530, 1260, 0], [1220, 1220, 1],
	[1020, 1160, 1], [1700, 780, 0], [300, 880, 1], [1080, 640, 1], [760, 1180, 1]]
## Original jungle enemies, in spawn order (biodome_enemy_count takes the first N): [kind (0 flytrap, 1 flower, 2 tick), px, py]
const ENEMY_SPOTS := [
	[2, 640, 900], [0, 980, 1335], [2, 690, 1010], [1, 1000, 1240], [2, 660, 1080], [0, 1560, 1150], [2, 720, 940], [1, 1430, 560],
	[2, 1180, 1240], [0, 1120, 1040], [2, 1480, 1000], [1, 760, 600],
	[2, 1300, 760], [2, 830, 1250], [2, 1600, 1080], [2, 1100, 860], [2, 700, 1520], [2, 1350, 1150],
]
const BOSS_HOME := [1250, 670]
const CHEST_SPOT := [1100, 395]
const START := [282, 1000]
const EXIT_CLIFF_Z := -46.8 ## the rock face the EXIT bulkhead is set into

var stream_pts: PackedVector3Array  ## smoothed centre line, y = water level
var stream_hw: PackedFloat32Array
var stream_s: PackedFloat32Array    ## arc length
var trail_segs: Array = []          ## [a: Vector2, b: Vector2, hw]
var _noise := FastNoiseLite.new()
const CELL := 2.0
var _sgrid: Dictionary = {}  ## cell -> stream segment indices that can reach it
var _tgrid: Dictionary = {}  ## cell -> trail segment indices (>= 0) and clearings (-1 - k)

func _init(scale: float = 1.0, height: float = 17.0) -> void:
	s = maxf(scale, 0.3)
	dome_h = height * s
	_noise.seed = 4711
	_noise.frequency = 0.18
	_noise.fractal_octaves = 3
	_build_stream()
	for tr: Array in TRAILS:
		var hw: float = tr[0]
		var pts := PackedVector3Array()
		for k in range(1, tr.size()):
			pts.append(w(tr[k][0], tr[k][1]))
		pts = Mesh_smooth(pts, 4)
		for k in pts.size() - 1:
			trail_segs.append([Vector2(pts[k].x, pts[k].z), Vector2(pts[k + 1].x, pts[k + 1].z), hw])
	for i in stream_pts.size() - 1:
		_bucket(_sgrid, Vector2(stream_pts[i].x, stream_pts[i].z), Vector2(stream_pts[i + 1].x, stream_pts[i + 1].z), maxf(stream_hw[i], stream_hw[i + 1]) + 3.0, i)
	for i in trail_segs.size():
		_bucket(_tgrid, trail_segs[i][0], trail_segs[i][1], float(trail_segs[i][2]) * s + 1.0, i)
	for k in CLEARINGS.size():
		var cp := w(CLEARINGS[k][0], CLEARINGS[k][1])
		_bucket(_tgrid, Vector2(cp.x, cp.z), Vector2(cp.x, cp.z), float(CLEARINGS[k][2]) * s + 1.0, -1 - k)

func _bucket(grid: Dictionary, p0: Vector2, p1: Vector2, pad: float, id: int) -> void:
	var lo := Vector2(minf(p0.x, p1.x), minf(p0.y, p1.y)) - Vector2.ONE * pad
	var hi := Vector2(maxf(p0.x, p1.x), maxf(p0.y, p1.y)) + Vector2.ONE * pad
	for cx in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
		for cz in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
			var key := Vector2i(cx, cz)
			if not grid.has(key):
				grid[key] = PackedInt32Array()
			var arr: PackedInt32Array = grid[key]
			arr.append(id)
			grid[key] = arr

func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))

static func Mesh_smooth(pts: PackedVector3Array, per: int) -> PackedVector3Array:
	return preload("res://scripts/biodome_mesh.gd").smooth(pts, per)

## Picture pixel -> world position (metres).
func w(px: float, py: float, y: float = 0.0) -> Vector3:
	return Vector3((py - PY_MID) * SX * s, y, (Z_ENTRY - (px - PX0) * SZ) * s)

func wv(p: Array, y: float = 0.0) -> Vector3:
	return w(float(p[0]), float(p[1]), y)

func zc() -> float:
	return DOME_ZC * s

func a() -> float:
	return DOME_A * s

func b() -> float:
	return DOME_B * s

## 0 at the dome centre, 1 on the glass.
func dome_r(x: float, z: float) -> float:
	var u := absf(x) / a()
	var v := absf(z - zc()) / b()
	return pow(pow(u, DOME_N) + pow(v, DOME_N), 1.0 / DOME_N)

## Point on the dome outline at angle th (0 = +x side), scaled by f (1 = glass).
func outline(th: float, f: float = 1.0) -> Vector3:
	var c := cos(th)
	var sn := sin(th)
	var dx := signf(c) * pow(absf(c), 2.0 / DOME_N)
	var dz := signf(sn) * pow(absf(sn), 2.0 / DOME_N)
	return Vector3(dx * a() * f, 0.0, zc() + dz * b() * f)

## Approximate distance (m) from (x, z) to the glass, positive inside.
func glass_dist(x: float, z: float) -> float:
	var r := dome_r(x, z)
	var e := 0.05
	var gx := (dome_r(x + e, z) - dome_r(x - e, z)) / (2.0 * e)
	var gz := (dome_r(x, z + e) - dome_r(x, z - e)) / (2.0 * e)
	return (1.0 - r) / maxf(Vector2(gx, gz).length(), 1e-4)

## The airlock landing: the one place the walkable floor reaches the glass.
func on_landing(x: float, z: float) -> bool:
	return absf(x) < 2.7 * s and z > (Z_ENTRY - 4.5) * s

func walkable(x: float, z: float, pad: float = 0.0) -> bool:
	if z < EXIT_CLIFF_Z * s + 0.6 + pad:
		return false
	if on_landing(x, z) and z < (DOME_ZC + DOME_B) * s - 0.9 - pad:
		return true
	return glass_dist(x, z) > WALK_INSET_M + pad

# ---------------------------------------------------------------- stream

func _build_stream() -> void:
	var raw := PackedVector3Array()
	var hw_raw := PackedFloat32Array()
	for n: Array in STREAM:
		raw.append(w(n[0], n[1], n[2]))
		hw_raw.append(float(n[3]) * s)
	stream_pts = PackedVector3Array()
	stream_hw = PackedFloat32Array()
	stream_s = PackedFloat32Array()
	var per := 8
	var flat := Mesh_smooth(raw, per)
	for i in flat.size():
		var seg := mini(i / per, raw.size() - 2)
		var t := float(i - seg * per) / per
		if i == flat.size() - 1:
			seg = raw.size() - 2
			t = 1.0
		var l0 := raw[seg].y
		var l1 := raw[seg + 1].y
		var lv: float
		if absf(l1 - l0) > 0.18: # waterfall: hold, then drop over a short lip
			lv = lerpf(l0, l1, smoothstep(0.5, 0.72, t))
		else:
			lv = lerpf(l0, l1, t)
		var p := flat[i]
		p.y = lv
		stream_pts.append(p)
		stream_hw.append(lerpf(hw_raw[seg], hw_raw[seg + 1], t))
		stream_s.append(0.0 if i == 0 else stream_s[i - 1] + Vector2(p.x, p.z).distance_to(Vector2(stream_pts[i - 1].x, stream_pts[i - 1].z)))

## Nearest point on the stream: [distance (m), water level, half width, arc length, index]
func stream_near(x: float, z: float) -> Array:
	var best := [1e9, 0.0, 1.0, 0.0, 0]
	var q := Vector2(x, z)
	for i in _sgrid.get(_cell(x, z), PackedInt32Array()):
		var p0 := Vector2(stream_pts[i].x, stream_pts[i].z)
		var p1 := Vector2(stream_pts[i + 1].x, stream_pts[i + 1].z)
		var ab := p1 - p0
		var t := clampf((q - p0).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var d := q.distance_to(p0 + ab * t)
		if d < best[0]:
			best = [d, lerpf(stream_pts[i].y, stream_pts[i + 1].y, t), lerpf(stream_hw[i], stream_hw[i + 1], t), lerpf(stream_s[i], stream_s[i + 1], t), i]
	return best

## Stream sample at node index (picture node), for bridges and the ford.
func stream_node(k: int) -> Vector3:
	var n: Array = STREAM[k]
	return w(n[0], n[1], n[2])

func stream_tangent(k: int) -> Vector3:
	var a0 := stream_node(maxi(k - 1, 0))
	var a1 := stream_node(mini(k + 1, STREAM.size() - 1))
	var d := a1 - a0
	d.y = 0.0
	return d.normalized()

# ---------------------------------------------------------------- trails

## 1 on a trail or clearing, fading to 0 at its edge.
func trail_w(x: float, z: float) -> float:
	var q := Vector2(x, z)
	var best := 0.0
	var ids: PackedInt32Array = _tgrid.get(_cell(x, z), PackedInt32Array())
	if ids.is_empty():
		return 0.0
	var wob := _noise.get_noise_2d(x * 2.0, z * 2.0) * 0.35
	for id in ids:
		if id < 0:
			var c: Array = CLEARINGS[-1 - id]
			var cp := w(c[0], c[1])
			var d2 := q.distance_to(Vector2(cp.x, cp.z))
			var r: float = c[2] * s
			best = maxf(best, 1.0 - smoothstep(r * 0.6 + wob, r + 0.4 + wob, d2))
			continue
		var sg: Array = trail_segs[id]
		var p0: Vector2 = sg[0]
		var p1: Vector2 = sg[1]
		var ab := p1 - p0
		var t := clampf((q - p0).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var d := q.distance_to(p0 + ab * t)
		var hw: float = sg[2] * s
		best = maxf(best, 1.0 - smoothstep(hw * 0.55 + wob, hw + 0.35 + wob, d))
	return best

# ---------------------------------------------------------------- ground

func _ellipse(x: float, z: float, k: Array) -> float:
	var c := w(k[0], k[1])
	var dx := (x - c.x) / (float(k[2]) * s)
	var dz := (z - c.z) / (float(k[3]) * s)
	return sqrt(dx * dx + dz * dz)

## Ground before the stream cuts its channel.
func base_height(x: float, z: float) -> float:
	var h := 0.0
	var n := _noise.get_noise_2d(x, z)
	# berm under the dense rim, rising to the glass
	var gd := glass_dist(x, z)
	var berm := (1.0 - smoothstep(0.2, WALK_INSET_M + 0.2, gd)) * (0.75 + n * 0.35)
	if on_landing(x, z):
		berm *= smoothstep(2.2 * s, 2.9 * s, absf(x))
	h += berm
	# the ancient tree's knoll: flat top, steep earthy sides
	var e := _ellipse(x, z, KNOLL) + n * 0.12
	h = maxf(h, float(KNOLL[4]) * (1.0 - smoothstep(0.78, 1.0, e)))
	# rocky spring hill
	var e2 := _ellipse(x, z, SPRING) + n * 0.15
	h = maxf(h, float(SPRING[4]) * (1.0 - smoothstep(0.35, 1.0, e2)))
	# the cliff the EXIT is cut into
	var zc2 := EXIT_CLIFF_Z * s
	h = maxf(h, smoothstep(zc2 + 0.4, zc2 - 2.4, z) * (1.6 + n * 0.4))
	# soft undulation off the trails
	h += (n * 0.5 + 0.5) * 0.12 * (1.0 - trail_w(x, z))
	return h

## Final ground height with the stream channel, its raised banks where it runs above the floor, and the pond.
func height(x: float, z: float) -> float:
	var h := base_height(x, z)
	var sn := stream_near(x, z)
	var d: float = sn[0]
	var wl: float = sn[1]
	var hw: float = sn[2]
	# the stream is carried on its own banks while it is higher than the ground around it
	var carry := wl + 0.28
	if carry > h and d < hw + 2.6:
		h = lerpf(carry, h, smoothstep(hw + 0.7, hw + 2.6, d))
	if d < hw + 1.0:
		var depth := 0.3 if wl > -0.3 else 0.34
		var bed := wl - depth * (1.0 - pow(minf(d / hw, 1.0), 2.0)) - 0.04
		var ch := lerpf(bed, h, smoothstep(hw * 0.92, hw + 1.0, d)) if d > hw * 0.92 else bed
		h = minf(h, ch)
	var pe := _ellipse(x, z, POND)
	if pe < 1.45:
		var pb := -0.42 * (1.0 - smoothstep(0.0, 1.0, pe))
		h = minf(h, lerpf(pb - 0.02, h, smoothstep(0.85, 1.45, pe)))
	return h

## How wet / stony the ground is (stream bed, pond bed, banks): 0..1.
func wet(x: float, z: float) -> float:
	var sn := stream_near(x, z)
	var d: float = sn[0]
	var hw: float = sn[2]
	var v := 1.0 - smoothstep(hw * 0.95, hw + 0.7, d)
	var pe := _ellipse(x, z, POND)
	v = maxf(v, 1.0 - smoothstep(0.95, 1.3, pe))
	return v

func pond_center() -> Vector3:
	return w(POND[0], POND[1])

func pond_radius() -> Vector2:
	return Vector2(float(POND[2]), float(POND[3])) * s

func noise2(x: float, z: float) -> float:
	return _noise.get_noise_2d(x, z)
