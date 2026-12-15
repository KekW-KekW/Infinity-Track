extends RefCounted
## Pixel art for the Warp Pipe car (mario_car_1), the side-scrolling platform course.
## Every texture is drawn here in code at 16 art pixels per metre (no image files, nothing to import): terrain tiles packed into one
## atlas, pipes, the cache boxes, the Rail Crawler walker, the dusk sky, skyline, hills, clouds, props and the exit gate.
## All of it is original art in the game's own neon rail-yard style.

const PX := 16
const ATLAS_COLS := 8
const ATLAS_SIZE := 128

## Atlas tile ids (16 x 16 each).
enum T {
	TOP_A, TOP_B, TOP_L, TOP_R, FILL_A, FILL_B, FILL_L, FILL_R,
	BLOCK, BLOCK_LIT, BRICK, BRICK_LED, WALL, WALL_RIB, HAZARD, WALL_LAMP,
}

const PAL := {
	".": Color(0, 0, 0, 0),
	"k": Color(0.05, 0.05, 0.11), "n": Color(0.10, 0.13, 0.25), "b": Color(0.22, 0.30, 0.48), "B": Color(0.45, 0.58, 0.78),
	"w": Color(0.94, 0.97, 1.0), "c": Color(0.25, 0.95, 1.0), "C": Color(0.08, 0.42, 0.50), "t": Color(0.12, 0.65, 0.70),
	"m": Color(1.0, 0.27, 0.75), "M": Color(0.48, 0.10, 0.42), "y": Color(1.0, 0.86, 0.26), "o": Color(1.0, 0.55, 0.15),
	"O": Color(0.55, 0.27, 0.12), "r": Color(0.95, 0.20, 0.25), "g": Color(0.38, 0.95, 0.48), "h": Color(0.16, 0.62, 0.32),
	"G": Color(0.08, 0.38, 0.22), "d": Color(0.19, 0.13, 0.22), "D": Color(0.31, 0.21, 0.32), "e": Color(0.42, 0.30, 0.41),
	"p": Color(0.44, 0.30, 0.70), "P": Color(0.22, 0.14, 0.38), "q": Color(0.63, 0.50, 0.90), "s": Color(0.56, 0.59, 0.66),
	"S": Color(0.28, 0.30, 0.37),
}

## Rail Crawler walker, two walk frames, 20 x 16, facing right.
const WALKER_A := [
	"....y...............",
	"....k....kkkkkk.....",
	"....k..kkGGGGGGkk...",
	"...kkkkGGggggggGGk..",
	"..kGGGGGhGGGGGGGGGk.",
	".kGGhGGGGGGkkkkkkkGk",
	".kGhGGGGGGkyyoyyywk.",
	"kGGhGGGGGGkyoyyyyok.",
	"kGGGGGGGGGGkkkkkkkGk",
	"kGGGGGGGGGGGGGGGGGGk",
	".kSSSSSSSSSSSSSSSSk.",
	".ksSsSsSsSsSsSsSsSk.",
	"..kkkkkkkkkkkkkkkk..",
	"...kSk...kk...kSk...",
	"..kSSk........kSSk..",
	"..kkkk........kkkk..",
]
const WALKER_B := [
	"....c...............",
	"....k....kkkkkk.....",
	"....k..kkGGGGGGkk...",
	"...kkkkGGggggggGGk..",
	"..kGGGGGhGGGGGGGGGk.",
	".kGGhGGGGGGkkkkkkkGk",
	".kGhGGGGGGkyoyyyywk.",
	"kGGhGGGGGGkyyyoyyok.",
	"kGGGGGGGGGGkkkkkkkGk",
	"kGGGGGGGGGGGGGGGGGGk",
	".kSSSSSSSSSSSSSSSSk.",
	".ksSsSsSsSsSsSsSsSk.",
	"..kkkkkkkkkkkkkkkk..",
	"....kk...kSk...kk...",
	"........kSSk........",
	"........kkkk........",
]
## Small ground props.
const REEDS := [
	"..c.......m.....",
	"..C...y...M..c..",
	"..C...O...M..C..",
	"..C...O.c.M..C..",
	".cC...O.C.M..C..",
	".CC...O.C.M..C..",
	".CC.y.O.C.M..C.m",
	".CC.O.O.C.M..C.M",
	".CC.O.O.C.M.cC.M",
	".CC.O.O.C.M.CC.M",
	".CC.O.O.C.M.CC.M",
	".CCkOkOkCkMkCCkM",
	"kCCkOkOkCkMkCCkM",
	"kkkkkkkkkkkkkkkk",
	"................",
	"................",
]

static var _cache: Dictionary = {}

# ---------------------------------------------------------------- helpers

static func new_img(w: int, h: int) -> Image:
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	return im

static func _p(im: Image, x: int, y: int, ch: String) -> void:
	if x >= 0 and y >= 0 and x < im.get_width() and y < im.get_height():
		im.set_pixel(x, y, PAL[ch])

static func _pc(im: Image, x: int, y: int, col: Color) -> void:
	if x >= 0 and y >= 0 and x < im.get_width() and y < im.get_height():
		im.set_pixel(x, y, col)

static func _r(im: Image, x: int, y: int, w: int, h: int, ch: String) -> void:
	for yy in h:
		for xx in w:
			_p(im, x + xx, y + yy, ch)

static func _rc(im: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	for yy in h:
		for xx in w:
			_pc(im, x + xx, y + yy, col)

## Deterministic 0..1 noise.
static func h2(x: int, y: int, s: int = 0) -> float:
	var n := (x * 374761393 + y * 668265263 + s * 982451653) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0

static func from_map(rows: Array) -> Image:
	var w := 0
	for r in rows:
		w = maxi(w, (r as String).length())
	var im := new_img(w, rows.size())
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var ch := row[x]
			if PAL.has(ch):
				im.set_pixel(x, y, PAL[ch])
	return im

static func tex(im: Image) -> ImageTexture:
	return ImageTexture.create_from_image(im)

## Unshaded, nearest-filtered, double-sided material for a pixel texture.
static func mat(t: Texture2D, cutout: bool = true, repeat: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = t
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.texture_repeat = repeat
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	if cutout:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
	return m

static func _cached(key: String, build: Callable) -> Texture2D:
	if not _cache.has(key):
		_cache[key] = tex(build.call())
	return _cache[key]

# ---------------------------------------------------------------- terrain tiles

static func _soil(im: Image, y0: int, seed: int) -> void:
	for y in range(y0, 16):
		for x in 16:
			var hh := h2(x, y, seed)
			_p(im, x, y, "d" if hh < 0.2 else ("e" if hh > 0.91 else "D"))
	# strata dashes
	for x in 16:
		if h2(x, 77, seed) < 0.55:
			_p(im, x, 12, "d")

static func _tile_top(v: int) -> Image:
	var im := new_img(16, 16)
	_soil(im, 4, 11 + v)
	for x in 16:
		_p(im, x, 0, "g" if h2(x, 0, 31 + v) > 0.2 else "h")
		_p(im, x, 1, "h" if h2(x, 1, 32 + v) > 0.3 else "g")
		_p(im, x, 2, "G")
		var tooth := h2(x, 3, 33 + v) < 0.45
		_p(im, x, 3, "G" if tooth else "k")
		if tooth:
			_p(im, x, 4, "G" if h2(x, 4, 34 + v) < 0.4 else "k")
	if v == 0: # buried data line with two solder nodes
		for x in range(2, 13):
			_p(im, x, 9, "C")
		for y in range(9, 14):
			_p(im, 12, y, "C")
		_p(im, 2, 9, "c")
		_p(im, 12, 13, "c")
	else: # buried chip
		_r(im, 5, 8, 5, 5, "S")
		_r(im, 6, 9, 3, 3, "n")
		_p(im, 7, 10, "c")
		for x in [3, 4, 10, 11, 12]:
			_p(im, x, 10, "C")
	return im

static func _tile_fill(v: int) -> Image:
	var im := new_img(16, 16)
	_soil(im, 0, 51 + v)
	for x in 16:
		if h2(x, 5, 52 + v) < 0.5:
			_p(im, x, 4, "d")
	if v == 0:
		for i in 6: # diagonal conduit
			_p(im, 3 + i, 6 + i, "C")
		_p(im, 3, 6, "c")
		_p(im, 9, 12, "t")
	else:
		_r(im, 9, 6, 3, 3, "S") # bolt plate
		_p(im, 10, 7, "s")
		_p(im, 4, 13, "P")
		_p(im, 5, 13, "P")
	return im

## Left / right end of a ground run: dark side wall, turf wrapping the corner.
static func _edge(src: Image, left: bool, turf: bool) -> Image:
	var im := src.duplicate() as Image
	var x0 := 0 if left else 15
	var x1 := 1 if left else 14
	for y in 16:
		_p(im, x0, y, "k")
		_p(im, x1, y, "d")
	if turf:
		for y in 3:
			_p(im, x0, y, "G" if y > 0 else "h")
			_p(im, x1, y, "h" if y < 2 else "G")
		_p(im, x0, 3, "G")
		_p(im, x0, 4, "G")
		_p(im, x0, 5, "k")
	return im

## Hull plating block (stairs).
static func _tile_block(lit: bool) -> Image:
	var im := new_img(16, 16)
	_r(im, 0, 0, 16, 16, "b")
	for i in 16:
		_p(im, i, 0, "B")
		_p(im, 0, i, "B")
		_p(im, i, 15, "n")
		_p(im, 15, i, "n")
	_p(im, 15, 0, "b")
	_p(im, 0, 15, "b")
	_r(im, 3, 3, 10, 10, "S")
	for i in 10:
		_p(im, 3 + i, 3, "n")
		_p(im, 3, 3 + i, "n")
		_p(im, 3 + i, 12, "B")
		_p(im, 12, 3 + i, "B")
	for c in [Vector2i(1, 1), Vector2i(13, 1), Vector2i(1, 13), Vector2i(13, 13)]:
		_p(im, c.x, c.y, "w")
		_p(im, c.x + 1, c.y + 1, "k")
	# service slot
	_r(im, 5, 7, 6, 2, "k")
	if lit:
		_r(im, 6, 7, 4, 2, "c")
		_p(im, 6, 7, "w")
	else:
		_p(im, 6, 7, "C")
		_p(im, 9, 8, "C")
	return im

## Floating deck plate (solid, unbreakable): staggered violet panels.
static func _tile_brick(led: bool) -> Image:
	var im := new_img(16, 16)
	_r(im, 0, 0, 16, 16, "p")
	for x in 16:
		_p(im, x, 0, "q")
		_p(im, x, 7, "P")
		_p(im, x, 8, "q")
		_p(im, x, 15, "k")
	for y in range(0, 8):
		_p(im, 7, y, "P")
		_p(im, 8, y, "q" if y > 0 else "q")
	for y in range(8, 16):
		_p(im, 3, y, "P")
		_p(im, 4, y, "q")
		_p(im, 11, y, "P")
		_p(im, 12, y, "q")
	for x in 16:
		_p(im, x, 15, "k")
		_p(im, x, 7, "k")
	for c in [Vector2i(2, 3), Vector2i(13, 3), Vector2i(7, 11)]:
		_p(im, c.x, c.y, "P")
	if led:
		_r(im, 11, 2, 3, 3, "k")
		_p(im, 12, 3, "c")
	return im

## Car bulkhead wall panel.
static func _tile_wall(kind: int) -> Image:
	var im := new_img(16, 16)
	_r(im, 0, 0, 16, 16, "n")
	for y in 16:
		_p(im, 0, y, "b")
		_p(im, 15, y, "k")
		if kind == 1: # ribbed
			for x in [4, 8, 12]:
				_p(im, x, y, "b")
				_p(im, x + 1, y, "k")
	for x in 16:
		_p(im, x, 0, "b")
		_p(im, x, 15, "k")
	if kind == 0:
		_r(im, 3, 3, 10, 10, "k")
		_r(im, 4, 4, 8, 8, "n")
		_p(im, 4, 4, "S")
		_p(im, 11, 11, "S")
	elif kind == 2: # hazard stripes
		for y in 16:
			for x in 16:
				_p(im, x, y, "y" if ((x + y) / 4) % 2 == 0 else "k")
		for x in 16:
			_p(im, x, 0, "k")
			_p(im, x, 15, "k")
	elif kind == 3: # wall lamp
		_r(im, 3, 3, 10, 10, "k")
		_r(im, 5, 5, 6, 6, "c")
		_r(im, 6, 6, 4, 4, "w")
	return im

static func atlas() -> Texture2D:
	return _cached("atlas", func() -> Image:
		var im := new_img(ATLAS_SIZE, ATLAS_SIZE)
		var top_a := _tile_top(0)
		var top_b := _tile_top(1)
		var fill_a := _tile_fill(0)
		var fill_b := _tile_fill(1)
		var tiles := [
			top_a, top_b, _edge(top_a, true, true), _edge(top_b, false, true),
			fill_a, fill_b, _edge(fill_a, true, false), _edge(fill_b, false, false),
			_tile_block(false), _tile_block(true), _tile_brick(false), _tile_brick(true),
			_tile_wall(0), _tile_wall(1), _tile_wall(2), _tile_wall(3),
		]
		for i in tiles.size():
			im.blit_rect(tiles[i], Rect2i(0, 0, 16, 16), Vector2i((i % ATLAS_COLS) * 16, (i / ATLAS_COLS) * 16))
		return im)

## UV rectangle of an atlas tile, inset a hair so neighbours never bleed.
static func tile_uv(id: int) -> Rect2:
	var e := 0.02 / float(ATLAS_SIZE)
	var x := float((id % ATLAS_COLS) * 16) / float(ATLAS_SIZE)
	var y := float((id / ATLAS_COLS) * 16) / float(ATLAS_SIZE)
	var s := 16.0 / float(ATLAS_SIZE)
	return Rect2(x + e, y + e, s - 2.0 * e, s - 2.0 * e)

# ---------------------------------------------------------------- boxes

## Data cache box (gives Data Chips): navy casing, cyan frame, a chip glyph that pulses. frame 0 / 1.
static func cache_box(frame: int) -> Texture2D:
	return _cached("cache%d" % frame, func() -> Image:
		var im := new_img(16, 16)
		_r(im, 0, 0, 16, 16, "k")
		_r(im, 1, 1, 14, 14, "c" if frame == 0 else "w")
		_r(im, 2, 2, 12, 12, "n")
		for c in [Vector2i(1, 1), Vector2i(14, 1), Vector2i(1, 14), Vector2i(14, 14)]:
			_p(im, c.x, c.y, "k")
		for c in [Vector2i(3, 3), Vector2i(12, 3), Vector2i(3, 12), Vector2i(12, 12)]:
			_p(im, c.x, c.y, "B")
		var body := "c" if frame == 0 else "w"
		var pin := "t" if frame == 0 else "c"
		_r(im, 5, 5, 6, 6, body)
		_r(im, 6, 6, 4, 4, "n")
		_r(im, 7, 7, 2, 2, "w" if frame == 0 else "y")
		for a in [6, 9]:
			_p(im, 4, a, pin)
			_p(im, 11, a, pin)
			_p(im, a, 4, pin)
			_p(im, a, 11, pin)
		return im)

## Overdrive box (speed boost): magenta frame, yellow chevrons that scroll. frame 0..2.
static func speed_box(frame: int) -> Texture2D:
	return _cached("speed%d" % frame, func() -> Image:
		var im := new_img(16, 16)
		_r(im, 0, 0, 16, 16, "k")
		_r(im, 1, 1, 14, 14, "m")
		_r(im, 2, 2, 12, 12, "P")
		for c in [Vector2i(1, 1), Vector2i(14, 1), Vector2i(1, 14), Vector2i(14, 14)]:
			_p(im, c.x, c.y, "k")
		for n in 3:
			var x0 := 3 + ((n * 4 + frame) % 9)
			for i in 6:
				var dx := i if i < 3 else 5 - i
				for th in 2:
					var x := x0 + dx + th
					if x >= 3 and x <= 12:
						_p(im, x, 5 + i, "y" if n != 1 else "o")
		_p(im, 3, 3, "w")
		_p(im, 12, 12, "M")
		return im)

# ---------------------------------------------------------------- pipes

## Pipe, 32 px wide (2 m) and `h_px` tall: rim on top, shaded barrel, riveted seams. kind 0 = teal, 1 = warp (magenta, chevrons).
static func pipe(h_px: int, kind: int) -> Texture2D:
	return _cached("pipe%d_%d" % [h_px, kind], func() -> Image:
		var im := new_img(32, h_px)
		var ramp: Array = [PAL["k"], PAL["C"], PAL["t"], PAL["c"], PAL["w"]]
		if kind == 1:
			ramp = [PAL["k"], PAL["M"], Color(0.78, 0.18, 0.60), PAL["m"], Color(1.0, 0.78, 0.92)]
		for y in h_px:
			var rim := y < 8
			var x0 := 0 if rim else 2
			var x1 := 31 if rim else 29
			for x in range(x0, x1 + 1):
				var f := float(x - x0) / float(x1 - x0)
				var idx := 2
				if x == x0 or x == x1:
					idx = 0
				elif f < 0.14:
					idx = 1
				elif f < 0.24:
					idx = 2
				elif f < 0.36:
					idx = 3
				elif f < 0.68:
					idx = 2
				else:
					idx = 1
				if f >= 0.86 and x != x1:
					_pc(im, x, y, (ramp[1] as Color).darkened(0.35))
					continue
				if rim and idx == 3 and f > 0.27 and f < 0.32:
					idx = 4
				_pc(im, x, y, ramp[idx])
			if rim:
				continue
			if y == 8: # shadow under the rim
				for x in range(3, 29):
					_pc(im, x, y, (ramp[1] as Color).darkened(0.45))
			elif (h_px - y) % 16 == 1 and y > 10: # seam with rivets
				for x in range(3, 29):
					_pc(im, x, y, ramp[0])
				for x in [6, 13, 20, 26]:
					_pc(im, x, y - 1, ramp[4])
		for x in 32:
			_pc(im, x, 0, ramp[0])
			_pc(im, x, 7, ramp[0])
			if x > 0 and x < 31:
				_pc(im, x, 1, ramp[4] if kind == 0 else PAL["y"])
		if kind == 1: # warp marking: down chevrons
			for n in 2:
				var cy := 12 + n * 6
				if cy + 4 < h_px:
					for i in 7:
						var dy := i if i < 4 else 6 - i
						_p(im, 12 + i, cy + dy, "y")
						_p(im, 12 + i, cy + dy + 1, "o")
		return im)

# ---------------------------------------------------------------- walker / props

static func walker(frame: int) -> Texture2D:
	return _cached("walker%d" % frame, func() -> Image:
		return from_map(WALKER_A if frame == 0 else WALKER_B))

static func reeds() -> Texture2D:
	return _cached("reeds", func() -> Image: return from_map(REEDS))

## Capacitor shrub: clustered dark-green pods with lit seams, 32 x 16.
static func shrub() -> Texture2D:
	return _cached("shrub", func() -> Image:
		var im := new_img(32, 16)
		for b in [Vector3i(7, 10, 6), Vector3i(16, 8, 8), Vector3i(25, 11, 5), Vector3i(11, 12, 4), Vector3i(21, 12, 4)]:
			for y in 16:
				for x in 32:
					var dx := float(x - b.x)
					var dy := float(y - b.y) * 1.15
					var dd := sqrt(dx * dx + dy * dy)
					if dd <= float(b.z):
						var ch := "G"
						if dd > float(b.z) - 1.0:
							ch = "k"
						elif dy < -float(b.z) * 0.35 and dx < 1.0:
							ch = "h"
						_p(im, x, y, ch)
		for c in [Vector2i(15, 4), Vector2i(6, 7), Vector2i(24, 9)]:
			_p(im, c.x, c.y, "g")
			_p(im, c.x + 1, c.y, "g")
		for c in [Vector2i(18, 9), Vector2i(9, 11), Vector2i(26, 12), Vector2i(13, 7)]:
			_p(im, c.x, c.y, "y")
		for x in 32:
			if im.get_pixel(x, 14).a > 0.5:
				_p(im, x, 15, "k")
		return im)

## Track-side signal post with a lit arrow panel pointing down the line, 16 x 40.
static func signpost() -> Texture2D:
	return _cached("sign", func() -> Image:
		var im := new_img(16, 40)
		_r(im, 7, 12, 2, 28, "S")
		for y in range(12, 40):
			_p(im, 7, y, "s")
		_r(im, 5, 38, 6, 2, "k")
		_r(im, 0, 0, 16, 13, "k")
		_r(im, 1, 1, 14, 11, "n")
		for i in 14:
			_p(im, 1 + i, 1, "c")
			_p(im, 1 + i, 11, "C")
		_r(im, 3, 5, 7, 3, "y")
		for i in 4:
			_r(im, 9 + i, 3 + i, 1, 7 - i * 2, "y")
		return im)

## Rail lamp, 16 x 56.
static func lamp() -> Texture2D:
	return _cached("lamp", func() -> Image:
		var im := new_img(16, 56)
		_r(im, 7, 10, 2, 46, "S")
		for y in range(10, 56):
			_p(im, 7, y, "s")
		_r(im, 5, 54, 6, 2, "k")
		_r(im, 6, 30, 4, 1, "k")
		_r(im, 2, 2, 12, 9, "k")
		_r(im, 3, 3, 10, 7, "y")
		_r(im, 4, 4, 8, 5, "w")
		_r(im, 4, 0, 8, 2, "S")
		_p(im, 3, 9, "o")
		_p(im, 12, 9, "o")
		return im)

# ---------------------------------------------------------------- background

const SKY_STOPS := [
	[0.0, Color(0.05, 0.03, 0.14)], [0.30, Color(0.14, 0.07, 0.30)], [0.55, Color(0.38, 0.12, 0.46)],
	[0.74, Color(0.78, 0.24, 0.52)], [0.88, Color(1.0, 0.50, 0.36)], [1.0, Color(1.0, 0.80, 0.50)],
]
const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

static func _sky_col(t: float) -> Color:
	t = clampf(t, 0.0, 1.0)
	for i in range(SKY_STOPS.size() - 1):
		var a: Array = SKY_STOPS[i]
		var b: Array = SKY_STOPS[i + 1]
		if t <= float(b[0]):
			return (a[1] as Color).lerp(b[1], (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001))
	return SKY_STOPS[SKY_STOPS.size() - 1][1]

## Dusk sky, 128 x 192, banded with ordered dither, stars in the upper half. Tiles sideways.
static func sky() -> Texture2D:
	return _cached("sky", func() -> Image:
		var w := 128
		var h := 192
		var bands := 18.0
		var im := new_img(w, h)
		for y in h:
			var v := float(y) / float(h - 1) * bands
			var base := floorf(v)
			var frac := v - base
			for x in w:
				var th := (float(BAYER[(x % 4) + (y % 4) * 4]) + 0.5) / 16.0
				var bi := base + (1.0 if frac > th else 0.0)
				im.set_pixel(x, y, _sky_col(bi / bands))
		for y in range(0, 110):
			for x in w:
				var hh := h2(x, y, 901)
				if hh > 0.9965:
					im.set_pixel(x, y, PAL["w"] if hh > 0.9985 else Color(0.70, 0.62, 0.95))
					if hh > 0.9992:
						_pc(im, x + 1, y, Color(0.70, 0.62, 0.95))
						_pc(im, x, y + 1, Color(0.70, 0.62, 0.95))
		return im)

## Low sun cut by horizon bars, 96 x 96.
static func sun() -> Texture2D:
	return _cached("sun", func() -> Image:
		var s := 96
		var im := new_img(s, s)
		for y in s:
			var t := float(y) / float(s - 1)
			var col := Color(1.0, 0.93, 0.55).lerp(Color(1.0, 0.45, 0.35), clampf(t * 1.25, 0.0, 1.0)).lerp(Color(0.95, 0.22, 0.62), clampf((t - 0.55) * 2.2, 0.0, 1.0))
			# bars get thicker toward the bottom
			var cut := false
			if y > 44:
				var k := y - 44
				var period := 9
				var thick := 1 + k / 12
				cut = (k % period) < thick
			if cut:
				continue
			for x in s:
				var dx := float(x) - 47.5
				var dy := float(y) - 47.5
				if dx * dx + dy * dy <= 46.0 * 46.0:
					im.set_pixel(x, y, col)
		return im)

## Far city skyline with an elevated rail line, 256 x 112. Tiles sideways.
static func skyline() -> Texture2D:
	return _cached("skyline", func() -> Image:
		var w := 256
		var h := 112
		var im := new_img(w, h)
		var body := Color(0.15, 0.08, 0.30)
		var edge := Color(0.30, 0.16, 0.50)
		var x := 0
		var i := 0
		while x < w:
			var bw := 10 + int(h2(i, 1, 71) * 16.0)
			if x + bw > w - 6:
				bw = w - x
			var bh := 26 + int(h2(i, 2, 72) * 62.0)
			var top := h - bh
			_rc(im, x, top, bw, bh, body)
			for y in range(top, h):
				_pc(im, x, y, edge)
			for xx in bw:
				_pc(im, x + xx, top, edge)
			var style := int(h2(i, 3, 73) * 4.0)
			if style == 0 and bw > 8: # antenna with a beacon
				for y in range(top - 10, top):
					_pc(im, x + bw / 2, y, edge)
				_pc(im, x + bw / 2, top - 11, PAL["r"])
			elif style == 1 and bw > 10: # stepped crown
				_rc(im, x + 3, top - 5, bw - 6, 5, body)
				for xx in range(3, bw - 3):
					_pc(im, x + xx, top - 5, edge)
			elif style == 2 and bw > 9: # dome
				for dx in range(-4, 5):
					var dh := int(sqrt(maxf(16.0 - float(dx * dx), 0.0)))
					_rc(im, x + bw / 2 + dx, top - dh, 1, dh, body)
					_pc(im, x + bw / 2 + dx, top - dh, edge)
			# windows
			var wy := top + 4
			while wy < h - 4:
				var wx := x + 2
				while wx < x + bw - 2:
					var hh := h2(wx, wy, 74 + i)
					if hh > 0.62:
						var wc := PAL["y"] if hh > 0.86 else (PAL["m"] if hh > 0.78 else Color(0.36, 0.26, 0.62))
						_pc(im, wx, wy, wc)
						_pc(im, wx, wy + 1, wc.darkened(0.25))
					wx += 3
				wy += 5
			x += bw
			i += 1
		# elevated rail with pylons and one tiny train
		var ry := h - 38
		_rc(im, 0, ry, w, 2, Color(0.42, 0.22, 0.62))
		for px in range(0, w, 32):
			_rc(im, px + 15, ry + 2, 2, 36, Color(0.24, 0.12, 0.42))
			_rc(im, px + 12, ry + 2, 8, 1, Color(0.24, 0.12, 0.42))
		_rc(im, 70, ry - 5, 44, 5, Color(0.10, 0.06, 0.22))
		for cx in range(72, 112, 4):
			_pc(im, cx, ry - 3, PAL["c"])
			_pc(im, cx + 1, ry - 3, PAL["c"])
		_pc(im, 113, ry - 2, PAL["y"])
		return im)

## Terraced mesas, 256 x `h`. layer 0 = far (lighter), 1 = near (darker, signal masts). Tiles sideways.
static func hills(layer: int) -> Texture2D:
	return _cached("hills%d" % layer, func() -> Image:
		var w := 256
		var h := 96 if layer == 0 else 72
		var im := new_img(w, h)
		var body := Color(0.10, 0.22, 0.30) if layer == 0 else Color(0.05, 0.19, 0.17)
		var lip := Color(0.22, 0.50, 0.52) if layer == 0 else Color(0.14, 0.50, 0.32)
		var band := body.darkened(0.22)
		for x in w:
			var a := float(x) / float(w) * TAU
			var hf := 0.0
			if layer == 0:
				hf = 46.0 + 22.0 * sin(a * 2.0 + 0.7) + 11.0 * sin(a * 5.0 + 2.1) + 5.0 * sin(a * 11.0)
			else:
				hf = 30.0 + 16.0 * sin(a * 3.0 + 3.9) + 9.0 * sin(a * 7.0 + 0.4) + 4.0 * sin(a * 13.0 + 1.0)
			var hh := int(floorf(hf / 4.0)) * 4 # terraces
			var top := h - clampi(hh, 6, h - 2)
			for y in range(top, h):
				var col := body
				if y == top or y == top + 1:
					col = lip
				elif (y - top) % 10 == 9:
					col = band
				elif h2(x, y, 300 + layer) > 0.985:
					col = lip.darkened(0.2)
				im.set_pixel(x, y, col)
		if layer == 1:
			for mx in [22, 97, 150, 213]:
				var base := 0
				for y in h:
					if im.get_pixel(mx, y).a > 0.5:
						base = y
						break
				for y in range(base - 22, base):
					_pc(im, mx, y, band)
				for k in 3:
					_rc(im, mx - 3 + k, base - 20 + k * 5, 7 - k * 2, 1, band)
				_pc(im, mx, base - 23, PAL["g"])
		else:
			for mx in [40, 131, 200]:
				for y in h:
					if im.get_pixel(mx, y).a > 0.5:
						_pc(im, mx, y - 1, PAL["y"])
						_pc(im, mx + 1, y - 1, PAL["y"])
						break
		return im)

## Puffy flat-bottomed cloud. variant 0..2.
static func cloud(variant: int) -> Texture2D:
	return _cached("cloud%d" % variant, func() -> Image:
		var sizes := [Vector2i(56, 20), Vector2i(72, 24), Vector2i(40, 16)]
		var sz: Vector2i = sizes[variant % 3]
		var im := new_img(sz.x, sz.y)
		var lobes := 4 + variant % 2
		for l in lobes:
			var cx := float(sz.x) * (float(l) + 0.5) / float(lobes) + (h2(l, variant, 500) - 0.5) * 4.0
			var rad := float(sz.y) * (0.42 + 0.34 * h2(l, variant, 501))
			if l == 0 or l == lobes - 1:
				rad *= 0.72
			var cy := float(sz.y) - 3.0 - rad * 0.55
			for y in sz.y - 2:
				for x in sz.x:
					var dx := float(x) - cx
					var dy := (float(y) - cy) * 1.25
					if dx * dx + dy * dy <= rad * rad:
						var col := Color(1.0, 0.88, 0.92)
						if y >= sz.y - 6:
							col = Color(0.80, 0.58, 0.84)
						elif y >= sz.y - 9 and (x + y) % 2 == 0:
							col = Color(0.80, 0.58, 0.84)
						im.set_pixel(x, y, col)
		# top highlight
		for x in sz.x:
			for y in sz.y:
				if im.get_pixel(x, y).a > 0.5:
					im.set_pixel(x, y, PAL["w"])
					break
		return im)

# ---------------------------------------------------------------- gate / door

static func _pillar(im: Image, x0: int, y0: int, w: int, h: int, inner_right: bool) -> void:
	_r(im, x0, y0, w, h, "b")
	for y in h:
		_p(im, x0, y0 + y, "k")
		_p(im, x0 + w - 1, y0 + y, "k")
		_p(im, x0 + 1, y0 + y, "B")
		_p(im, x0 + w - 2, y0 + y, "n")
		_p(im, (x0 + w - 4) if inner_right else (x0 + 3), y0 + y, "c")
		if y % 16 == 15:
			_r(im, x0 + 1, y0 + y, w - 2, 1, "n")
		elif y % 16 == 7:
			_p(im, x0 + w / 2, y0 + y, "w")
			_p(im, x0 + w / 2, y0 + y + 1, "k")

## EXIT gate frame, 80 x 96 (5 m x 6 m); the opening is left clear for the energy field.
static func gate() -> Texture2D:
	return _cached("gate", func() -> Image:
		var im := new_img(80, 96)
		_pillar(im, 2, 18, 14, 78, true)
		_pillar(im, 64, 18, 14, 78, false)
		_r(im, 0, 0, 80, 20, "k")
		_r(im, 1, 1, 78, 18, "b")
		for x in range(1, 79):
			_p(im, x, 1, "B")
			_p(im, x, 18, "n")
			if x > 3 and x < 76:
				_p(im, x, 15, "y" if ((x / 4) % 2 == 0) else "k")
				_p(im, x, 16, "y" if (((x + 1) / 4) % 2 == 0) else "k")
		_r(im, 26, 3, 28, 10, "k")
		_r(im, 27, 4, 26, 8, "n")
		for i in 5: # right-pointing arrowhead emblem
			_r(im, 36 + i, 5 + i if i < 3 else 5 + (4 - i), 1, 1, "c")
		for i in 4:
			_r(im, 33 + i * 4, 8, 2, 1, "c")
		_r(im, 0, 92, 18, 4, "k")
		_r(im, 62, 92, 18, 4, "k")
		_r(im, 1, 93, 16, 2, "S")
		_r(im, 63, 93, 16, 2, "S")
		return im)

## Energy field strip that fills the gate, 16 x 16, tiles in both directions (white: tinted by the material).
static func field() -> Texture2D:
	return _cached("field", func() -> Image:
		var im := new_img(16, 16)
		for y in 16:
			for x in 16:
				var a := 0.28
				if x % 4 == 0:
					a = 0.75
				elif (x + y * 2) % 8 == 0:
					a = 0.55
				im.set_pixel(x, y, Color(1, 1, 1, a))
		return im)

## Sealed entry door in the start bulkhead, 48 x 72.
static func entry_door() -> Texture2D:
	return _cached("door", func() -> Image:
		var im := new_img(48, 72)
		_r(im, 0, 0, 48, 72, "k")
		_r(im, 2, 2, 44, 70, "b")
		_r(im, 4, 4, 40, 68, "n")
		_r(im, 23, 4, 2, 68, "k")
		for y in range(6, 70, 12):
			_r(im, 6, y, 15, 9, "S")
			_r(im, 27, y, 15, 9, "S")
			_r(im, 6, y, 15, 1, "s")
			_r(im, 27, y, 15, 1, "s")
		_r(im, 20, 30, 8, 8, "k")
		_r(im, 22, 32, 4, 4, "r")
		_p(im, 22, 32, "w")
		for x in range(2, 46):
			_p(im, x, 2, "B")
		return im)
