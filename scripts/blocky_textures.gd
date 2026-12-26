extends RefCounted
## Blocky Car (blocky_car_1) pixel tiles. Every 16x16 tile is painted here in code (palettes, bricks, planks, stones, books, crops),
## so nothing is imported or copied. build() returns a Texture2DArray of albedo tiles and one of matching pixel normal maps
## (height taken from each tile's brightness), plus per-tile roughness / metallic / emission tables for the voxel shader.
## Alpha in an opaque tile marks glowing pixels (0 = full glow); in a cutout tile (plants) it is the cut mask.

const S := 16

enum {
	GRASS_TOP, GRASS_SIDE, DIRT, PATH, FARMLAND, COBBLE, STONE, GRAVEL,
	PLANK, PLANK_DARK, ROOF, ROOF_DARK, LOG_SIDE, LOG_TOP, PLASTER,
	STONE_BRICK, MOSSY_BRICK, CRACKED_BRICK, CHISELED, SMOOTH_STONE, BASALT, RUNE,
	BOOKSHELF, CRATE, BARREL_SIDE, BARREL_TOP, HAY_SIDE, HAY_TOP,
	WOOL_RED, WOOL_WHITE, WOOL_YELLOW, WOOL_BLUE,
	METAL, METAL_DARK, GRATE, IRON, GOLD,
	DOOR_TOP, DOOR_BOT, WINDOW, FURNACE, FLAME, EMBER, GLASS_GLOW, NEON,
	WHEAT, CARROT, TALLGRASS, FLOWER_Y, FLOWER_R, MOSS, BONE,
	COUNT
}

## Tiles drawn with the cutout (alpha-scissor, two-sided) material.
const CUTOUT := [WHEAT, CARROT, TALLGRASS, FLOWER_Y, FLOWER_R]

var rough := PackedFloat32Array()
var metal := PackedFloat32Array()
var emis := PackedFloat32Array()
var albedo_array: Texture2DArray
var normal_array: Texture2DArray

var _rng := RandomNumberGenerator.new()
var _img: Image

func build() -> void:
	rough.resize(COUNT)
	metal.resize(COUNT)
	emis.resize(COUNT)
	for i in COUNT:
		rough[i] = 0.9
		metal[i] = 0.0
		emis[i] = 0.0
	var albedo: Array[Image] = []
	var normals: Array[Image] = []
	for t in COUNT:
		_rng.seed = 7919 * (t + 3) + 17
		_img = Image.create_empty(S, S, false, Image.FORMAT_RGBA8)
		_img.fill(Color(1, 0, 1, 1))
		_paint(t)
		var strength := _normal_strength(t)
		var nimg := _normal_from(_img, strength, CUTOUT.has(t))
		_img.generate_mipmaps()
		nimg.generate_mipmaps()
		albedo.append(_img)
		normals.append(nimg)
	albedo_array = Texture2DArray.new()
	albedo_array.create_from_images(albedo)
	normal_array = Texture2DArray.new()
	normal_array.create_from_images(normals)
	_set_props()

func _set_props() -> void:
	for t in [METAL, METAL_DARK, GRATE]:
		metal[t] = 0.55
		rough[t] = 0.42
	metal[IRON] = 0.7
	rough[IRON] = 0.48
	metal[GOLD] = 0.85
	rough[GOLD] = 0.3
	rough[SMOOTH_STONE] = 0.7
	rough[BASALT] = 0.55
	rough[RUNE] = 0.55
	rough[WINDOW] = 0.25
	rough[GLASS_GLOW] = 0.3
	rough[NEON] = 0.4
	emis[WINDOW] = 1.25
	emis[FURNACE] = 2.6
	emis[FLAME] = 3.2
	emis[EMBER] = 2.4
	emis[GLASS_GLOW] = 2.8
	emis[NEON] = 3.6
	emis[RUNE] = 2.2
	emis[BASALT] = 1.1

func _normal_strength(t: int) -> float:
	match t:
		STONE_BRICK, MOSSY_BRICK, CRACKED_BRICK, COBBLE, CHISELED:
			return 2.4
		PLANK, PLANK_DARK, ROOF, ROOF_DARK, CRATE, BARREL_SIDE, LOG_SIDE, BOOKSHELF:
			return 2.0
		NEON, GLASS_GLOW, FLAME, WOOL_RED, WOOL_WHITE, WOOL_YELLOW, WOOL_BLUE:
			return 0.5
		_:
			return 1.4

# ---------------------------------------------------------------- pixel helpers

func _px(x: int, y: int, c: Color) -> void:
	_img.set_pixel(posmod(x, S), posmod(y, S), c)

func _pxget(x: int, y: int) -> Color:
	return _img.get_pixel(posmod(x, S), posmod(y, S))

func _shade(c: Color, d: float) -> Color:
	return Color(clampf(c.r + d, 0.0, 1.0), clampf(c.g + d, 0.0, 1.0), clampf(c.b + d, 0.0, 1.0), c.a)

func _jit(c: Color, amt: float) -> Color:
	return _shade(c, _rng.randf_range(-amt, amt))

func _pick(pal: Array) -> Color:
	return pal[_rng.randi() % pal.size()]

func _noise_fill(pal: Array, jitter: float = 0.02) -> void:
	for y in S:
		for x in S:
			_px(x, y, _jit(_pick(pal), jitter))

func _glow_px(x: int, y: int, c: Color, glow: float = 1.0) -> void:
	_px(x, y, Color(c.r, c.g, c.b, 1.0 - glow))

func _clear() -> void:
	_img.fill(Color(0, 0, 0, 0))

## Wrapping nearest-seed map for stones / pebbles.
func _voronoi(seeds: Array) -> Array:
	var ids := []
	ids.resize(S * S)
	for y in S:
		for x in S:
			var best := 1.0e9
			var bi := 0
			for i in seeds.size():
				var sp: Vector2 = seeds[i]
				var dx := absf(x - sp.x)
				var dy := absf(y - sp.y)
				dx = minf(dx, S - dx)
				dy = minf(dy, S - dy)
				var d := dx * dx + dy * dy * 1.15
				if d < best:
					best = d
					bi = i
			ids[y * S + x] = bi
	return ids

# ---------------------------------------------------------------- tiles

func _paint(t: int) -> void:
	match t:
		GRASS_TOP: _grass_top()
		GRASS_SIDE: _grass_side()
		DIRT: _dirt(Color(0.47, 0.32, 0.2))
		PATH: _path()
		FARMLAND: _farmland()
		COBBLE: _cobble(Color(0.5, 0.5, 0.5), 11)
		STONE: _stone()
		GRAVEL: _gravel()
		PLANK: _planks(Color(0.68, 0.5, 0.3))
		PLANK_DARK: _planks(Color(0.38, 0.26, 0.15))
		ROOF: _shingles(Color(0.74, 0.56, 0.3))
		ROOF_DARK: _shingles(Color(0.4, 0.25, 0.17))
		LOG_SIDE: _log_side()
		LOG_TOP: _log_top()
		PLASTER: _plaster()
		STONE_BRICK: _bricks(Color(0.56, 0.56, 0.55), 0.0, 0)
		MOSSY_BRICK: _bricks(Color(0.53, 0.54, 0.52), 0.45, 0)
		CRACKED_BRICK: _bricks(Color(0.52, 0.52, 0.51), 0.12, 2)
		CHISELED: _chiseled()
		SMOOTH_STONE: _smooth_stone()
		BASALT: _basalt(false)
		RUNE: _basalt(true)
		BOOKSHELF: _bookshelf()
		CRATE: _crate()
		BARREL_SIDE: _barrel_side()
		BARREL_TOP: _barrel_top()
		HAY_SIDE: _hay(true)
		HAY_TOP: _hay(false)
		WOOL_RED: _cloth(Color(0.66, 0.16, 0.14))
		WOOL_WHITE: _cloth(Color(0.86, 0.84, 0.78))
		WOOL_YELLOW: _cloth(Color(0.86, 0.68, 0.18))
		WOOL_BLUE: _cloth(Color(0.2, 0.4, 0.66))
		METAL: _metal(Color(0.44, 0.47, 0.5), false)
		METAL_DARK: _metal(Color(0.24, 0.26, 0.29), true)
		GRATE: _grate()
		IRON: _iron(Color(0.27, 0.28, 0.3))
		GOLD: _iron(Color(0.86, 0.66, 0.24))
		DOOR_TOP: _door(true)
		DOOR_BOT: _door(false)
		WINDOW: _window()
		FURNACE: _furnace()
		FLAME: _flame()
		EMBER: _ember()
		GLASS_GLOW: _glass_glow()
		NEON: _neon()
		WHEAT: _wheat()
		CARROT: _carrot()
		TALLGRASS: _tallgrass()
		FLOWER_Y: _flower(Color(0.98, 0.82, 0.18))
		FLOWER_R: _flower(Color(0.86, 0.18, 0.2))
		MOSS: _moss()
		BONE: _bone()

func _grass_pal() -> Array:
	return [Color(0.33, 0.55, 0.2), Color(0.39, 0.62, 0.24), Color(0.29, 0.49, 0.18), Color(0.44, 0.67, 0.28), Color(0.36, 0.58, 0.22)]

func _grass_top() -> void:
	_noise_fill(_grass_pal(), 0.015)
	for i in 14:
		var x := _rng.randi_range(0, S - 1)
		var y := _rng.randi_range(0, S - 1)
		_px(x, y, Color(0.5, 0.74, 0.32))
		_px(x, y + 1, Color(0.27, 0.45, 0.16))
	for i in 3:
		var x := _rng.randi_range(0, S - 1)
		var y := _rng.randi_range(0, S - 1)
		_px(x, y, Color(0.4, 0.5, 0.2))

func _dirt(base: Color) -> void:
	var pal := [base, _shade(base, 0.05), _shade(base, -0.05), _shade(base, 0.09), _shade(base, -0.09)]
	_noise_fill(pal, 0.015)
	for i in 9:
		var x := _rng.randi_range(0, S - 1)
		var y := _rng.randi_range(0, S - 1)
		_px(x, y, Color(0.58, 0.52, 0.46) if i % 3 == 0 else _shade(base, -0.15))

func _grass_side() -> void:
	_dirt(Color(0.47, 0.32, 0.2))
	var gp := _grass_pal()
	for x in S:
		var g := 3 + _rng.randi_range(0, 2)
		if _rng.randf() < 0.2:
			g += 2
		for y in g:
			_px(x, y, _jit(gp[_rng.randi() % gp.size()], 0.015))
		_px(x, g, Color(0.22, 0.36, 0.14))

func _path() -> void:
	_dirt(Color(0.58, 0.45, 0.29))
	for i in 10:
		var x := _rng.randi_range(0, S - 1)
		var y := _rng.randi_range(0, S - 1)
		_px(x, y, Color(0.62, 0.6, 0.56))
		_px(x + 1, y, Color(0.5, 0.48, 0.45))

func _farmland() -> void:
	var base := Color(0.32, 0.2, 0.12)
	_noise_fill([base, _shade(base, 0.03), _shade(base, -0.03)], 0.01)
	for y in S:
		if y % 4 == 0:
			for x in S:
				_px(x, y, _jit(_shade(base, -0.09), 0.01))
		elif y % 4 == 1:
			for x in S:
				_px(x, y, _jit(_shade(base, 0.07), 0.01))

func _cobble(base: Color, count: int) -> void:
	var seeds := []
	for i in count:
		seeds.append(Vector2(_rng.randf_range(0, S), _rng.randf_range(0, S)))
	var ids := _voronoi(seeds)
	var shades := []
	for i in count:
		shades.append(_rng.randf_range(-0.12, 0.1))
	for y in S:
		for x in S:
			var id: int = ids[y * S + x]
			var edge: bool = ids[posmod(y, S) * S + posmod(x + 1, S)] != id or ids[posmod(y + 1, S) * S + x] != id
			var top_lit: bool = ids[posmod(y - 1, S) * S + x] != id or ids[y * S + posmod(x - 1, S)] != id
			var c := _shade(base, shades[id])
			if edge:
				c = _shade(base, -0.24)
			elif top_lit:
				c = _shade(c, 0.08)
			_px(x, y, _jit(c, 0.02))

func _stone() -> void:
	var base := Color(0.5, 0.5, 0.5)
	_noise_fill([base, _shade(base, 0.03), _shade(base, -0.03), _shade(base, 0.05)], 0.01)
	for i in 4:
		var x := _rng.randi_range(0, S - 1)
		var y := _rng.randi_range(0, S - 1)
		var l := _rng.randi_range(2, 5)
		for k in l:
			_px(x + k, y, _shade(base, -0.1))
			_px(x + k, y - 1, _shade(base, 0.06))

func _gravel() -> void:
	_noise_fill([Color(0.36, 0.34, 0.33), Color(0.4, 0.38, 0.37)], 0.01)
	var pal := [Color(0.55, 0.53, 0.52), Color(0.46, 0.43, 0.41), Color(0.62, 0.6, 0.58), Color(0.5, 0.44, 0.38)]
	for i in 26:
		var x := _rng.randi_range(0, S - 1)
		var y := _rng.randi_range(0, S - 1)
		var c: Color = _pick(pal)
		_px(x, y, _shade(c, 0.06))
		_px(x + 1, y, c)
		_px(x, y + 1, c)
		_px(x + 1, y + 1, _shade(c, -0.12))

func _planks(base: Color) -> void:
	for b in 4:
		var bs := _rng.randf_range(-0.05, 0.05)
		var joint := _rng.randi_range(2, 13)
		var walk := 0.0
		for y in range(b * 4, b * 4 + 4):
			for x in S:
				walk = clampf(walk + _rng.randf_range(-0.02, 0.02), -0.04, 0.04)
				var c := _shade(base, bs + walk)
				if y == b * 4 + 3:
					c = _shade(base, -0.17)
				elif y == b * 4:
					c = _shade(c, 0.04)
				if x == joint:
					c = _shade(base, -0.15)
				_px(x, y, c)
		if _rng.randf() < 0.7:
			_px(joint + 1, b * 4 + 1, _shade(base, -0.22))
			_px(joint - 1, b * 4 + 1, _shade(base, -0.22))

func _shingles(base: Color) -> void:
	for row in 4:
		var off := 2 if row % 2 == 1 else 0
		for s in 4:
			var sh := _rng.randf_range(-0.06, 0.06)
			for y in range(row * 4, row * 4 + 4):
				for x in range(s * 4 + off, s * 4 + off + 4):
					var c := _shade(base, sh)
					var ly := y - row * 4
					var lx := posmod(x - off, 4)
					if ly == 3:
						c = _shade(base, -0.2)
					elif lx == 3:
						c = _shade(c, -0.1)
					elif ly == 0:
						c = _shade(c, 0.06)
					_px(x, y, _jit(c, 0.015))

func _log_side() -> void:
	var base := Color(0.4, 0.28, 0.17)
	for x in S:
		var cs := _rng.randf_range(-0.04, 0.04)
		var dark := _rng.randf() < 0.3
		for y in S:
			var c := _shade(base, cs + (-0.09 if dark else 0.0))
			_px(x, y, _jit(c, 0.02))
	for i in 2:
		var x := _rng.randi_range(2, 13)
		var y := _rng.randi_range(2, 13)
		_px(x, y, _shade(base, -0.2))
		_px(x, y + 1, _shade(base, -0.16))
		_px(x + 1, y, _shade(base, -0.12))

func _log_top() -> void:
	var c0 := Color(0.66, 0.5, 0.31)
	for y in S:
		for x in S:
			var d := Vector2(x - 7.5, y - 7.5).length()
			var c: Color
			if d > 7.0:
				c = Color(0.36, 0.25, 0.15)
			else:
				var ring := int(d) % 2 == 0
				c = _shade(c0, -0.08 if ring else 0.0)
			_px(x, y, _jit(c, 0.015))

func _plaster() -> void:
	var base := Color(0.84, 0.78, 0.66)
	_noise_fill([base, _shade(base, 0.02), _shade(base, -0.02)], 0.012)
	for i in 3:
		var x := _rng.randi_range(0, S - 1)
		var y := _rng.randi_range(0, S - 1)
		for k in _rng.randi_range(2, 4):
			_px(x + k, y + (k % 2), _shade(base, -0.12))

## Running-bond bricks 8x4 px. moss > 0 grows moss blobs; cracks draws crack lines.
func _bricks(base: Color, moss: float, cracks: int) -> void:
	var mortar := _shade(base, -0.2)
	for row in 4:
		var off := 4 if row % 2 == 1 else 0
		for b in 3:
			var bs := _rng.randf_range(-0.06, 0.05)
			for y in range(row * 4, row * 4 + 4):
				for xx in range(b * 8, b * 8 + 8):
					var x := xx + off
					var ly := y - row * 4
					var lx := posmod(xx - b * 8, 8)
					var c := _shade(base, bs)
					if ly == 3 or lx == 7:
						c = mortar
					elif ly == 0 or lx == 0:
						c = _shade(c, 0.07)
					elif ly == 2 or lx == 6:
						c = _shade(c, -0.04)
					_px(x, y, _jit(c, 0.018))
	if moss > 0.0:
		var mp := [Color(0.3, 0.44, 0.18), Color(0.36, 0.5, 0.2), Color(0.25, 0.38, 0.15)]
		var blobs := int(3 + moss * 6)
		for i in blobs:
			var cx := _rng.randi_range(0, S - 1)
			var cy := _rng.randi_range(0, S - 1)
			var r := _rng.randf_range(1.2, 2.8)
			for y in range(cy - 3, cy + 4):
				for x in range(cx - 3, cx + 4):
					var d := Vector2(x - cx, y - cy).length()
					if d <= r and _rng.randf() < 0.85:
						_px(x, y, _jit(_pick(mp), 0.02))
	for k in cracks:
		var x := _rng.randi_range(2, 13)
		var y := _rng.randi_range(0, 4)
		for s in 10:
			_px(x, y, _shade(base, -0.3))
			y += 1
			x += _rng.randi_range(-1, 1)
			if y >= S:
				break

func _chiseled() -> void:
	var base := Color(0.58, 0.58, 0.57)
	_noise_fill([base, _shade(base, 0.02)], 0.012)
	for i in S:
		_px(i, 0, _shade(base, 0.08))
		_px(0, i, _shade(base, 0.08))
		_px(i, 15, _shade(base, -0.2))
		_px(15, i, _shade(base, -0.2))
	for i in range(3, 13):
		_px(i, 3, _shade(base, -0.18))
		_px(3, i, _shade(base, -0.18))
		_px(i, 12, _shade(base, 0.1))
		_px(12, i, _shade(base, 0.1))
	for y in range(6, 10):
		for x in range(6, 10):
			var c := _shade(base, -0.12) if (x + y) % 2 == 0 else _shade(base, -0.05)
			_px(x, y, c)

func _smooth_stone() -> void:
	var base := Color(0.64, 0.64, 0.63)
	_noise_fill([base, _shade(base, 0.015), _shade(base, -0.015)], 0.008)
	for i in S:
		_px(i, 0, _shade(base, 0.06))
		_px(i, 15, _shade(base, -0.14))
		_px(0, i, _shade(base, 0.03))
		_px(15, i, _shade(base, -0.1))

func _basalt(rune: bool) -> void:
	var base := Color(0.12, 0.1, 0.15)
	for x in S:
		var cs := _rng.randf_range(-0.025, 0.03)
		for y in S:
			_px(x, y, _jit(_shade(base, cs), 0.015))
	var glow := Color(0.72, 0.3, 1.0)
	if not rune:
		for i in 5:
			_glow_px(_rng.randi_range(0, S - 1), _rng.randi_range(0, S - 1), Color(0.45, 0.2, 0.7), 0.6)
		return
	# An original rune: inset border, then a branching stave: a two-pixel stem, two raised arms, a crossbar and a footed base.
	for i in range(1, 15):
		_px(i, 1, _shade(base, 0.08))
		_px(1, i, _shade(base, 0.08))
	for y in range(3, 14):
		_glow_px(7, y, glow)
		_glow_px(8, y, glow)
	for k in 4:
		_glow_px(6 - k, 7 - k, glow)
		_glow_px(9 + k, 7 - k, glow)
	for x in range(5, 11):
		_glow_px(x, 10, glow)
	for x in [5, 6, 9, 10]:
		_glow_px(x, 13, glow)
	_glow_px(3, 12, glow)
	_glow_px(12, 12, glow)

func _bookshelf() -> void:
	var wood := Color(0.42, 0.29, 0.17)
	for y in S:
		for x in S:
			_px(x, y, _jit(wood, 0.02))
	for x in S:
		_px(x, 0, _shade(wood, 0.08))
		_px(x, 1, _shade(wood, -0.1))
		_px(x, 7, _shade(wood, 0.06))
		_px(x, 8, _shade(wood, -0.12))
		_px(x, 14, _shade(wood, 0.06))
		_px(x, 15, _shade(wood, -0.14))
	var pal := [Color(0.55, 0.16, 0.14), Color(0.18, 0.3, 0.5), Color(0.2, 0.42, 0.22), Color(0.62, 0.5, 0.28), Color(0.4, 0.22, 0.42), Color(0.7, 0.66, 0.55)]
	for shelf in [[2, 6], [9, 13]]:
		var x := 1
		while x < 15:
			var w := 1 if _rng.randf() < 0.6 else 2
			var c: Color = _pick(pal)
			var top: int = shelf[0] + _rng.randi_range(0, 1)
			for xx in range(x, mini(x + w, 15)):
				for y in range(top, shelf[1] + 1):
					var cc := c
					if y == top + 1:
						cc = _shade(c, 0.12)
					_px(xx, y, _jit(cc, 0.02))
			if _rng.randf() < 0.15:
				x += 1
			x += w

func _crate() -> void:
	var wood := Color(0.6, 0.43, 0.25)
	_planks(_shade(wood, 0.02))
	var frame := Color(0.36, 0.24, 0.13)
	for i in S:
		for k in 2:
			_px(i, k, _shade(frame, 0.04 if k == 0 else 0.0))
			_px(i, 15 - k, _shade(frame, -0.04))
			_px(k, i, frame)
			_px(15 - k, i, _shade(frame, -0.04))
	for i in range(2, 14):
		_px(i, i, frame)
		_px(i + 1, i, _shade(frame, 0.05))

func _barrel_side() -> void:
	var wood := Color(0.5, 0.33, 0.19)
	for x in S:
		var cs := _rng.randf_range(-0.05, 0.05) + (-0.08 if x % 4 == 3 else 0.0)
		for y in S:
			_px(x, y, _jit(_shade(wood, cs), 0.015))
	var iron := Color(0.24, 0.24, 0.26)
	for y in [2, 3, 12, 13]:
		for x in S:
			_px(x, y, _jit(_shade(iron, 0.06 if (y == 2 or y == 12) else -0.02), 0.01))

func _barrel_top() -> void:
	var wood := Color(0.55, 0.37, 0.21)
	for y in S:
		var rs := _rng.randf_range(-0.04, 0.04)
		for x in S:
			_px(x, y, _jit(_shade(wood, rs + (-0.08 if y % 4 == 3 else 0.0)), 0.015))
	var iron := Color(0.26, 0.26, 0.28)
	for i in S:
		_px(i, 0, iron)
		_px(i, 15, iron)
		_px(0, i, iron)
		_px(15, i, iron)

func _hay(side: bool) -> void:
	var pal := [Color(0.8, 0.66, 0.27), Color(0.86, 0.73, 0.33), Color(0.72, 0.58, 0.22), Color(0.9, 0.78, 0.4)]
	for y in S:
		var x := 0
		while x < S:
			var c: Color = _pick(pal)
			var l := _rng.randi_range(2, 5) if side else _rng.randi_range(1, 2)
			for k in l:
				_px(x + k, y, _jit(c, 0.02))
			x += l
	if side:
		for y in [3, 4, 11, 12]:
			for x in S:
				_px(x, y, _jit(Color(0.5, 0.24, 0.13) if y % 2 == 1 else Color(0.42, 0.2, 0.11), 0.02))

func _cloth(base: Color) -> void:
	for y in S:
		for x in S:
			var c := _shade(base, 0.03 if (x + y) % 2 == 0 else -0.03)
			_px(x, y, _jit(c, 0.015))
	for i in 5:
		_px(_rng.randi_range(0, S - 1), _rng.randi_range(0, S - 1), _shade(base, -0.08))

func _metal(base: Color, dark: bool) -> void:
	for y in S:
		var rs := _rng.randf_range(-0.015, 0.015)
		for x in S:
			_px(x, y, _jit(_shade(base, rs), 0.01))
	for i in S:
		_px(i, 0, _shade(base, 0.1))
		_px(0, i, _shade(base, 0.07))
		_px(i, 15, _shade(base, -0.14))
		_px(15, i, _shade(base, -0.12))
	for p in [Vector2i(2, 2), Vector2i(13, 2), Vector2i(2, 13), Vector2i(13, 13)]:
		_px(p.x, p.y, _shade(base, 0.2))
		_px(p.x + 1, p.y + 1, _shade(base, -0.16))
	if dark:
		for y in range(5, 11, 2):
			for x in range(4, 12):
				_px(x, y, _shade(base, -0.08))

func _grate() -> void:
	var base := Color(0.3, 0.32, 0.35)
	for y in S:
		for x in S:
			var slot := (y % 4 == 1 or y % 4 == 2) and x > 1 and x < 14
			_px(x, y, _jit(_shade(base, -0.17) if slot else _shade(base, 0.04 if y % 4 == 0 else 0.0), 0.01))

func _iron(base: Color) -> void:
	_noise_fill([base, _shade(base, 0.03), _shade(base, -0.03)], 0.01)
	for i in S:
		_px(i, 0, _shade(base, 0.12))
		_px(i, 15, _shade(base, -0.12))

func _door(top: bool) -> void:
	var wood := Color(0.55, 0.39, 0.22)
	for y in S:
		for x in S:
			var c := _shade(wood, -0.1 if x % 5 == 4 else 0.0)
			_px(x, y, _jit(c, 0.02))
	var frame := Color(0.36, 0.25, 0.14)
	for i in S:
		_px(0, i, frame)
		_px(15, i, frame)
		if top:
			_px(i, 0, frame)
		else:
			_px(i, 15, frame)
	if top:
		for pane in [Vector2i(3, 3), Vector2i(9, 3)]:
			for y in range(pane.y, pane.y + 5):
				for x in range(pane.x, pane.x + 4):
					var c := Color(0.2, 0.26, 0.34) if (x + y) % 5 != 0 else Color(0.44, 0.52, 0.6)
					_px(x, y, c)
			for x in range(pane.x - 1, pane.x + 5):
				_px(x, pane.y - 1, frame)
				_px(x, pane.y + 5, frame)
		for x in range(1, 15):
			_px(x, 11, _shade(frame, 0.05))
	else:
		for x in range(1, 15):
			_px(x, 4, _shade(frame, 0.05))
		_px(12, 1, Color(0.2, 0.2, 0.22))
		_px(12, 2, Color(0.3, 0.3, 0.33))
		_px(11, 2, Color(0.18, 0.18, 0.2))

func _window() -> void:
	var frame := Color(0.44, 0.31, 0.18)
	var lit := Color(0.98, 0.74, 0.38)
	for y in S:
		for x in S:
			var border := x < 2 or y < 2 or x > 13 or y > 13 or x == 7 or x == 8 or y == 7 or y == 8
			if border:
				_px(x, y, _jit(frame, 0.02))
			else:
				var g := 0.55 + 0.45 * (1.0 - float(y % 8) / 8.0)
				_glow_px(x, y, _shade(lit, -0.15 + 0.1 * g), g)
	for i in range(2, 14):
		_px(i, 0, _shade(frame, 0.08))
		_px(i, 15, _shade(frame, -0.12))

func _furnace() -> void:
	_cobble(Color(0.46, 0.46, 0.47), 9)
	var dark := Color(0.12, 0.1, 0.1)
	for y in range(6, 15):
		for x in range(3, 13):
			var arch := y > 7 or (x > 3 and x < 12)
			if not arch:
				continue
			if x == 3 or x == 12 or y == 6:
				_px(x, y, dark)
				continue
			var heat := clampf(float(y - 6) / 8.0, 0.0, 1.0)
			var flick := _rng.randf()
			var c := Color(1.0, 0.36 + 0.5 * heat * flick, 0.08 + 0.2 * heat * flick)
			if flick < 0.18:
				c = Color(0.3, 0.08, 0.04)
				_px(x, y, c)
			else:
				_glow_px(x, y, c, 0.6 + 0.4 * heat)
	for x in range(2, 14):
		_px(x, 4, Color(0.3, 0.3, 0.32))
		_px(x, 5, Color(0.22, 0.22, 0.24))

func _flame() -> void:
	for y in S:
		for x in S:
			var v := _rng.randf()
			var c := Color(1.0, 0.82, 0.36) if v < 0.4 else (Color(1.0, 0.56, 0.14) if v < 0.8 else Color(1.0, 0.95, 0.7))
			_glow_px(x, y, c, 1.0)

func _ember() -> void:
	var base := Color(0.22, 0.06, 0.03)
	for y in S:
		for x in S:
			_px(x, y, _jit(base, 0.03))
	var seeds := []
	for i in 7:
		seeds.append(Vector2(_rng.randf_range(0, S), _rng.randf_range(0, S)))
	var ids := _voronoi(seeds)
	for y in S:
		for x in S:
			var id: int = ids[y * S + x]
			var edge: bool = ids[y * S + posmod(x + 1, S)] != id or ids[posmod(y + 1, S) * S + x] != id
			if edge:
				_glow_px(x, y, Color(1.0, 0.5 + _rng.randf() * 0.3, 0.1), 1.0)
			elif _rng.randf() < 0.12:
				_glow_px(x, y, Color(0.9, 0.3, 0.06), 0.6)

func _glass_glow() -> void:
	for y in S:
		for x in S:
			var d := Vector2(x - 7.5, y - 8.5).length() / 8.0
			var c := Color(1.0, 0.86, 0.55).lerp(Color(1.0, 0.56, 0.22), clampf(d, 0.0, 1.0))
			_glow_px(x, y, _jit(c, 0.02), 1.0)

func _neon() -> void:
	for y in S:
		for x in S:
			_glow_px(x, y, Color(0.92, 0.95, 1.0) if (y > 2 and y < 13) else Color(0.75, 0.8, 0.85), 1.0)

func _wheat() -> void:
	_clear()
	for s in 6:
		var x := 1 + s * 2 + _rng.randi_range(0, 1)
		var top := _rng.randi_range(0, 3)
		for y in range(top, S):
			var stem := Color(0.6, 0.62, 0.24) if y > 8 else Color(0.78, 0.66, 0.26)
			_px(x, y, _jit(stem, 0.03))
		for y in range(top, top + 5):
			_px(x - 1 + (y % 2), y, Color(0.9, 0.76, 0.34))
			_px(x, y, Color(0.82, 0.66, 0.24))

func _carrot() -> void:
	_clear()
	for s in 5:
		var x := 1 + s * 3 + _rng.randi_range(0, 1)
		for y in range(_rng.randi_range(4, 7), 13):
			_px(x, y, _jit(Color(0.3, 0.58, 0.2), 0.04))
			if y % 2 == 0:
				_px(x - 1, y - 1, _jit(Color(0.36, 0.66, 0.24), 0.04))
				_px(x + 1, y - 1, _jit(Color(0.26, 0.5, 0.18), 0.04))
		for y in range(13, 16):
			_px(x, y, Color(0.95, 0.5, 0.12))
			if y < 15:
				_px(x + 1, y, Color(0.85, 0.42, 0.1))

func _tallgrass() -> void:
	_clear()
	for s in 9:
		var x := _rng.randi_range(0, S - 1)
		var top := _rng.randi_range(2, 9)
		var drift := 0
		for y in range(top, S):
			_px(x + drift, y, _jit(_pick(_grass_pal()), 0.03))
			if _rng.randf() < 0.15:
				drift += 1 if _rng.randf() < 0.5 else -1

func _flower(petal: Color) -> void:
	_clear()
	for y in range(7, S):
		_px(7, y, Color(0.28, 0.52, 0.2))
	_px(6, 11, Color(0.32, 0.6, 0.22))
	_px(8, 12, Color(0.32, 0.6, 0.22))
	for p in [Vector2i(7, 3), Vector2i(6, 4), Vector2i(8, 4), Vector2i(7, 5), Vector2i(5, 4), Vector2i(9, 4), Vector2i(7, 2), Vector2i(6, 5), Vector2i(8, 5), Vector2i(6, 3), Vector2i(8, 3)]:
		_px(p.x, p.y, _jit(petal, 0.03))
	_px(7, 4, Color(0.95, 0.9, 0.5) if petal.r > 0.9 and petal.g > 0.7 else Color(0.25, 0.15, 0.06))

func _moss() -> void:
	_noise_fill([Color(0.28, 0.42, 0.16), Color(0.33, 0.49, 0.19), Color(0.24, 0.36, 0.14), Color(0.38, 0.54, 0.22)], 0.02)

func _bone() -> void:
	_noise_fill([Color(0.86, 0.83, 0.74), Color(0.8, 0.77, 0.68)], 0.015)
	for i in S:
		_px(i, 15, Color(0.66, 0.62, 0.54))

# ---------------------------------------------------------------- normals

func _lum(c: Color) -> float:
	return c.r * 0.3 + c.g * 0.59 + c.b * 0.11

func _normal_from(src: Image, strength: float, flat: bool) -> Image:
	var out := Image.create_empty(S, S, false, Image.FORMAT_RGBA8)
	for y in S:
		for x in S:
			if flat:
				out.set_pixel(x, y, Color(0.5, 0.5, 1.0))
				continue
			var hl := _lum(src.get_pixel(posmod(x - 1, S), y))
			var hr := _lum(src.get_pixel(posmod(x + 1, S), y))
			var hu := _lum(src.get_pixel(x, posmod(y - 1, S)))
			var hd := _lum(src.get_pixel(x, posmod(y + 1, S)))
			var n := Vector3(-(hr - hl) * strength, (hd - hu) * strength, 1.0).normalized()
			out.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	return out
