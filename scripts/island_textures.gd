extends RefCounted
## Procedural hand-weathered textures for the Island car (island_car_1), the pirate galleon, the techno-crab and the pirate captain.
## Everything is generated once in code (no image files) and cached. All functions return ImageTexture (or a Dictionary of them).

static var _cache: Dictionary = {}

static func _noise(seed_v: int, freq: float, octaves: int = 4) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	return n

static func _new_img(w: int, h: int, fill: Color = Color(0, 0, 0, 1)) -> Image:
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(fill)
	return img

static func _tex(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _mul(c: Color, k: float) -> Color:
	return Color(clampf(c.r * k, 0.0, 1.0), clampf(c.g * k, 0.0, 1.0), clampf(c.b * k, 0.0, 1.0), 1.0)

static func _mix(a: Color, b: Color, t: float) -> Color:
	t = clampf(t, 0.0, 1.0)
	return Color(lerpf(a.r, b.r, t), lerpf(a.g, b.g, t), lerpf(a.b, b.b, t), 1.0)

static func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)

static func _disc(img: Image, cx: float, cy: float, r: float, c: Color) -> void:
	for y in range(int(cy - r) - 1, int(cy + r) + 2):
		for x in range(int(cx - r) - 1, int(cx + r) + 2):
			if Vector2(x - cx, y - cy).length() <= r:
				_px(img, x, y, c)

static func _line(img: Image, a: Vector2, b: Vector2, thick: float, c: Color) -> void:
	var steps := int(maxf(a.distance_to(b), 1.0))
	for i in steps + 1:
		var p := a.lerp(b, float(i) / float(steps))
		_disc(img, p.x, p.y, thick * 0.5, c)

# ---------------------------------------------------------------- wood

## Planks running along +u (rows stacked in v): grain, per-plank tone, dark seams and butt joints, stains.
static func wood(seed_v: int, base: Color, rows: int = 8) -> ImageTexture:
	var key := "wood_%d_%s_%d" % [seed_v, base.to_html(), rows]
	if _cache.has(key):
		return _cache[key]
	var w := 256
	var h := 256
	var img := _new_img(w, h)
	var grain := _noise(seed_v, 1.0, 3)
	var stain := _noise(seed_v + 5, 0.012, 3)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var rh := h / rows
	var tone: Array = []
	var joint: Array = []
	for r in rows:
		tone.append(rng.randf_range(0.75, 1.2))
		joint.append(rng.randi_range(0, w - 1))
	for y in h:
		var r := clampi(int(float(y) / float(rh)), 0, rows - 1)
		var ry := y - r * rh
		for x in w:
			var g := grain.get_noise_2d(x * 0.3, y * 4.5 + r * 31.0)
			var s := stain.get_noise_2d(x, y) * 0.5 + 0.5
			var k: float = float(tone[r]) * (1.0 + g * 0.3) * (0.8 + s * 0.35)
			if ry < 2 or ry >= rh - 2:
				k *= 0.4
			elif ry == 2 or ry == rh - 3:
				k *= 0.75
			if absi(x - int(joint[r])) < 2:
				k *= 0.45
			img.set_pixel(x, y, _mul(base, k))
	var t := _tex(img)
	_cache[key] = t
	return t

# ---------------------------------------------------------------- metal

## Riveted steel plates with rust blotches and verdigris streaks. panel_cells = plates per texture side.
static func rust_metal(seed_v: int, base: Color, rust: Color, verd: Color, rust_amt: float = 0.5, verd_amt: float = 0.35, panel_cells: int = 4) -> ImageTexture:
	var key := "metal_%d_%s_%s_%.2f_%.2f_%d" % [seed_v, base.to_html(), rust.to_html(), rust_amt, verd_amt, panel_cells]
	if _cache.has(key):
		return _cache[key]
	var w := 256
	var h := 256
	var img := _new_img(w, h)
	var n1 := _noise(seed_v, 0.018, 4)
	var n2 := _noise(seed_v + 7, 0.09, 3)
	var n3 := _noise(seed_v + 13, 0.025, 3)
	var cell := w / maxi(panel_cells, 1)
	for y in h:
		for x in w:
			var a := n1.get_noise_2d(x, y) * 0.5 + 0.5
			var d := n2.get_noise_2d(x, y) * 0.5 + 0.5
			var v := n3.get_noise_2d(x, y * 0.6) * 0.5 + 0.5
			var c := _mul(base, 0.8 + d * 0.35)
			var rv := smoothstep(1.0 - rust_amt, 1.0 - rust_amt + 0.2, a * 0.75 + d * 0.35)
			c = _mix(c, _mul(rust, 0.65 + d * 0.6), rv)
			var vv := smoothstep(1.0 - verd_amt, 1.0 - verd_amt + 0.15, v * 0.8 + d * 0.25)
			c = _mix(c, verd, vv * 0.8)
			var px := x % cell
			var py := y % cell
			if px < 2 or py < 2:
				c = _mul(c, 0.45)
			elif px == 2 or py == 2:
				c = _mul(c, 1.25)
			# Rivets at the plate corners.
			for rx in [6, cell - 7]:
				for ry in [6, cell - 7]:
					if absi(px - int(rx)) + absi(py - int(ry)) <= 2:
						c = _mul(c, 1.5)
			img.set_pixel(x, y, c)
	var t := _tex(img)
	_cache[key] = t
	return t

# ---------------------------------------------------------------- sand / rock / grass

static func sand(seed_v: int = 3) -> ImageTexture:
	var key := "sand_%d" % seed_v
	if _cache.has(key):
		return _cache[key]
	var w := 256
	var h := 256
	var img := _new_img(w, h)
	var n1 := _noise(seed_v, 0.02, 4)
	var n2 := _noise(seed_v + 2, 0.4, 2)
	var base := Color(0.96, 0.87, 0.65)
	var dark := Color(0.8, 0.68, 0.46)
	for y in h:
		for x in w:
			var a := n1.get_noise_2d(x, y) * 0.5 + 0.5
			var ripple := sin(y * 0.35 + n1.get_noise_2d(x * 2.0, y * 2.0) * 9.0) * 0.5 + 0.5
			var sp := n2.get_noise_2d(x, y)
			var c := _mix(base, dark, a * 0.55 + ripple * 0.18)
			if sp > 0.45:
				c = _mul(c, 0.82)
			elif sp < -0.55:
				c = _mul(c, 1.1)
			img.set_pixel(x, y, c)
	var t := _tex(img)
	_cache[key] = t
	return t

static func rock(seed_v: int = 9) -> ImageTexture:
	return rust_metal(seed_v, Color(0.36, 0.36, 0.38), Color(0.42, 0.3, 0.22), Color(0.3, 0.45, 0.3), 0.25, 0.4, 1)

static func stone_ruin(seed_v: int = 11) -> ImageTexture:
	var key := "ruin_%d" % seed_v
	if _cache.has(key):
		return _cache[key]
	var w := 256
	var h := 256
	var img := _new_img(w, h)
	var n1 := _noise(seed_v, 0.02, 4)
	var n2 := _noise(seed_v + 4, 0.12, 3)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var rows := 8
	var rh := h / rows
	var offs: Array = []
	for r in rows:
		offs.append(rng.randi_range(0, 63))
	for y in h:
		var r := clampi(int(float(y) / float(rh)), 0, rows - 1)
		for x in w:
			var a := n1.get_noise_2d(x, y) * 0.5 + 0.5
			var d := n2.get_noise_2d(x, y) * 0.5 + 0.5
			var c := _mix(Color(0.62, 0.6, 0.54), Color(0.45, 0.43, 0.38), a * 0.7)
			c = _mul(c, 0.8 + d * 0.3)
			var mossy := smoothstep(0.62, 0.8, n1.get_noise_2d(x * 1.3 + 50.0, y * 1.3) * 0.5 + 0.5)
			c = _mix(c, Color(0.28, 0.45, 0.22), mossy * 0.8)
			var ry := y - r * rh
			if ry < 2 or ((x + int(offs[r])) % 64) < 2:
				c = _mul(c, 0.5)
			img.set_pixel(x, y, c)
	var t := _tex(img)
	_cache[key] = t
	return t

# ---------------------------------------------------------------- cloth / canvas / flag / windows

static func cloth(seed_v: int, base: Color, wear: float = 0.5) -> ImageTexture:
	var key := "cloth_%d_%s_%.2f" % [seed_v, base.to_html(), wear]
	if _cache.has(key):
		return _cache[key]
	var w := 256
	var h := 256
	var img := _new_img(w, h)
	var n1 := _noise(seed_v, 0.03, 4)
	var n2 := _noise(seed_v + 3, 0.6, 2)
	for y in h:
		for x in w:
			var a := n1.get_noise_2d(x, y) * 0.5 + 0.5
			var weave := (sin(x * 1.6) * sin(y * 1.6)) * 0.06
			var f := n2.get_noise_2d(x, y) * 0.1
			var k := 0.75 + a * 0.4 * wear + 0.2 * (1.0 - wear) + weave + f
			img.set_pixel(x, y, _mul(base, k))
	var t := _tex(img)
	_cache[key] = t
	return t

## Weathered canvas sail. Returns {"albedo": tex (alpha = torn edge + holes), "emission": tex (neon circuit veins)}.
static func sail(seed_v: int, vein_a: Color, vein_b: Color) -> Dictionary:
	var key := "sail_%d_%s_%s" % [seed_v, vein_a.to_html(), vein_b.to_html()]
	if _cache.has(key):
		return _cache[key]
	var w := 256
	var h := 256
	var img := _new_img(w, h, Color(1, 1, 1, 1))
	var emi := _new_img(w, h)
	var n1 := _noise(seed_v, 0.02, 4)
	var n2 := _noise(seed_v + 1, 0.5, 2)
	var n3 := _noise(seed_v + 2, 0.05, 3)
	var base := Color(0.82, 0.76, 0.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var patch_rects: Array = []
	for i in 3:
		patch_rects.append(Rect2(rng.randi_range(20, 190), rng.randi_range(30, 190), rng.randi_range(24, 52), rng.randi_range(24, 52)))
	for y in h:
		for x in w:
			var a := n1.get_noise_2d(x, y) * 0.5 + 0.5
			var weave := sin(x * 1.5) * sin(y * 1.5) * 0.05
			var c := _mix(base, Color(0.55, 0.47, 0.34), a * 0.6)
			c = _mul(c, 0.92 + weave + n2.get_noise_2d(x, y) * 0.06)
			if y % 64 < 2:
				c = _mul(c, 0.7) # seam
			for pr in patch_rects:
				var rr: Rect2 = pr
				if rr.has_point(Vector2(x, y)):
					c = _mul(_mix(c, Color(0.45, 0.4, 0.3), 0.5), 0.95)
					if int(x - rr.position.x) < 2 or int(y - rr.position.y) < 2:
						c = _mul(c, 0.6)
			var alpha := 1.0
			var edge := float(h) * (0.93 - 0.09 * (n3.get_noise_2d(x, 0.0) * 0.5 + 0.5) * 2.0)
			if y > edge:
				alpha = 0.0
			if y > h * 0.5 and n3.get_noise_2d(x * 2.0 + 90.0, y * 2.0) > 0.5:
				alpha = 0.0
			if x < 3 or x > w - 4:
				c = _mul(c, 0.7)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, alpha))
	# Circuit veins (right-angle jogs, nodes) glowing cyan / magenta.
	for k in 4:
		var col := vein_a if k % 2 == 0 else vein_b
		var p := Vector2(rng.randi_range(30, 226), rng.randi_range(12, 50))
		for seg in 5:
			var q: Vector2
			if seg % 2 == 0:
				q = p + Vector2(0, rng.randi_range(22, 50))
			else:
				q = p + Vector2(rng.randi_range(-40, 40), 0)
			q.x = clampf(q.x, 6.0, 249.0)
			q.y = clampf(q.y, 6.0, 215.0)
			_line(emi, p, q, 7.0, _mul(col, 0.35))
			_line(img, p, q, 3.0, Color(0.1, 0.12, 0.14, 1.0))
			p = q
		_disc(emi, p.x, p.y, 6.0, _mul(col, 0.6))
	for k in 4:
		var col2 := vein_a if k % 2 == 0 else vein_b
		var p2 := Vector2(rng.randi_range(30, 226), rng.randi_range(12, 50))
		var rng2 := RandomNumberGenerator.new()
		rng2.seed = seed_v + 100 + k
		for seg in 5:
			var q2: Vector2
			if seg % 2 == 0:
				q2 = p2 + Vector2(0, rng2.randi_range(22, 50))
			else:
				q2 = p2 + Vector2(rng2.randi_range(-40, 40), 0)
			q2.x = clampf(q2.x, 6.0, 249.0)
			q2.y = clampf(q2.y, 6.0, 215.0)
			_line(emi, p2, q2, 3.0, col2)
			p2 = q2
		_disc(emi, p2.x, p2.y, 3.5, col2)
	var out := {"albedo": _tex(img), "emission": _tex(emi)}
	_cache[key] = out
	return out

## Tattered black pirate flag with a cyan-eyed skull and crossbones. Returns {"albedo", "emission"}.
static func flag(seed_v: int = 21) -> Dictionary:
	var key := "flag_%d" % seed_v
	if _cache.has(key):
		return _cache[key]
	var w := 128
	var h := 96
	var img := _new_img(w, h, Color(0.06, 0.06, 0.08, 1.0))
	var emi := _new_img(w, h)
	var n := _noise(seed_v, 0.08, 3)
	var bone := Color(0.85, 0.92, 0.9, 1.0)
	_line(img, Vector2(36, 22), Vector2(92, 74), 6.0, bone)
	_line(img, Vector2(92, 22), Vector2(36, 74), 6.0, bone)
	_disc(img, 64, 40, 19.0, bone)
	_px(img, 64, 40, bone)
	for ex in [57.0, 71.0]:
		_disc(img, ex, 40.0, 5.5, Color(0.03, 0.03, 0.04, 1.0))
		_disc(emi, ex, 40.0, 3.5, Color(0.2, 0.9, 1.0, 1.0))
	for y in range(52, 64):
		for x in range(54, 75):
			img.set_pixel(x, y, bone if (x % 4) != 0 else Color(0.2, 0.2, 0.22, 1.0))
	_line(img, Vector2(64, 46), Vector2(64, 50), 2.0, Color(0.03, 0.03, 0.04, 1.0))
	for y in h:
		for x in w:
			var c: Color = img.get_pixel(x, y)
			var a := 1.0
			var edge := w - 6.0 - 10.0 * (n.get_noise_2d(0.0, y * 3.0) * 0.5 + 0.5)
			if x > edge:
				a = 0.0
			if n.get_noise_2d(x * 3.0 + 40.0, y * 3.0) > 0.62:
				a = 0.0
			img.set_pixel(x, y, Color(c.r, c.g, c.b, a))
	var out := {"albedo": _tex(img), "emission": _tex(emi)}
	_cache[key] = out
	return out

## Arched captain's-cabin window: warm lamplight behind a gold mullion cross (used as albedo + emission).
static func window() -> ImageTexture:
	if _cache.has("window"):
		return _cache["window"]
	var w := 64
	var h := 96
	var img := _new_img(w, h)
	for y in h:
		for x in w:
			var nx := (x - 32.0) / 32.0
			var arch_top := 32.0 - sqrt(maxf(1.0 - nx * nx, 0.0)) * 30.0
			var inside := y > arch_top and y < h - 5 and x > 4 and x < w - 5
			var c := Color(0.35, 0.22, 0.08)
			if inside:
				var g := 1.0 - float(y) / float(h) * 0.5
				c = Color(1.0 * g, 0.72 * g, 0.28 * g)
				if absi(x - 32) < 2 or absi(y - 58) < 2:
					c = Color(0.35, 0.22, 0.08)
			img.set_pixel(x, y, c)
	var t := _tex(img)
	_cache["window"] = t
	return t

# ---------------------------------------------------------------- water foam ring (alpha gradient) for shorelines

static func foam_ring() -> ImageTexture:
	if _cache.has("foam"):
		return _cache["foam"]
	var w := 256
	var h := 16
	var img := _new_img(w, h)
	var n := _noise(31, 0.05, 3)
	for x in w:
		var u := float(x) / float(w - 1)
		for y in h:
			var a := smoothstep(0.0, 0.25, u) * (1.0 - smoothstep(0.55, 1.0, u))
			a *= 0.6 + 0.4 * (n.get_noise_2d(x * 2.0, y * 8.0) * 0.5 + 0.5)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	var t := ImageTexture.create_from_image(img)
	_cache["foam"] = t
	return t
