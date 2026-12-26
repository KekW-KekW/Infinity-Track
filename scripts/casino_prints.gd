extends RefCounted
## Printed artwork for the Casino Car, drawn at load time (no image files): the blackjack felt, the roulette betting layout,
## the roulette wheel's number ring and the 52-card atlas. Each is drawn by a Control inside a one-shot SubViewport; once the
## first frame has rendered, finalize() swaps every user over to a mipmapped ImageTexture and frees the viewports.
## Sign / print text uses the plain JetBrains Mono Bold, as the other in-world signs do.

const FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf"
const RED_NUMBERS := [1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36]
## European single-zero wheel order, clockwise seen from above.
const WHEEL_ORDER := [0, 32, 15, 19, 4, 21, 2, 25, 17, 34, 6, 27, 13, 36, 11, 30, 8, 23, 10, 5, 24, 16, 33, 1, 20, 14, 31, 9, 22, 18, 29, 7, 28, 12, 35, 3, 26]
const GOLD := Color(0.95, 0.78, 0.4)
const INK_RED := Color(0.72, 0.06, 0.07)
const INK_BLACK := Color(0.04, 0.04, 0.045)
const INK_GREEN := Color(0.05, 0.45, 0.2)

var font: Font
var _views: Array = [] # [SubViewport, Callable(tex)]
var _host: Node

func _init(host: Node) -> void:
	_host = host
	if ResourceLoader.exists(FONT_PATH):
		font = load(FONT_PATH) as Font
	if font == null:
		font = ThemeDB.fallback_font

static func is_red(n: int) -> bool:
	return RED_NUMBERS.has(n)

## Draws `painter(ctrl)` into a size x size SubViewport. `use(tex)` is called now with the live viewport texture and again
## from finalize() with the mipmapped copy.
func paint(size: Vector2i, painter: Callable, use: Callable) -> void:
	var vp := SubViewport.new()
	vp.size = size
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var c := Control.new()
	c.size = Vector2(size)
	c.draw.connect(func() -> void: painter.call(c))
	vp.add_child(c)
	_host.add_child(vp)
	use.call(vp.get_texture())
	_views.append([vp, use])

## Call after the first rendered frame.
func finalize() -> void:
	for row: Array in _views:
		var vp: SubViewport = row[0]
		if not is_instance_valid(vp):
			continue
		var img := vp.get_texture().get_image()
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			(row[1] as Callable).call(ImageTexture.create_from_image(img))
		vp.queue_free()
	_views.clear()

# ---------------------------------------------------------------- helpers

func _text(c: Control, pos: Vector2, text: String, size: int, col: Color, rot: float = 0.0, center: bool = true) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	c.draw_set_transform(pos, rot, Vector2.ONE)
	var asc := font.get_ascent(size)
	var dsc := font.get_descent(size)
	c.draw_string(font, Vector2(-w * 0.5 if center else 0.0, (asc - dsc) * 0.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Text centred on angle `mid` along a circle (centre o, radius r), reading clockwise on screen; letters stand radially.
func _arc_text(c: Control, o: Vector2, r: float, mid: float, text: String, size: int, col: Color, outward: bool = true) -> void:
	var widths: Array[float] = []
	var total := 0.0
	for ch in text:
		var w := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		widths.append(w)
		total += w
	var ang := mid - (total * 0.5) / r * (1.0 if outward else -1.0)
	for i in text.length():
		var half := widths[i] * 0.5 / r * (1.0 if outward else -1.0)
		ang += half
		var p := o + Vector2(cos(ang), sin(ang)) * r
		var rot := ang + (PI * 0.5 if outward else -PI * 0.5)
		_text(c, p, text[i], size, col, rot)
		ang += half
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _ring(c: Control, o: Vector2, r: float, w: float, col: Color, a0: float = 0.0, a1: float = TAU) -> void:
	c.draw_arc(o, r, a0, a1, 96, col, w, true)

# ---------------------------------------------------------------- blackjack felt

## Half-disc felt: image x = along the dealer's straight edge (u), image y = out toward the players (v); the dealer edge is y = 0.
## size 1024 x 512, arc centre (512, 0), radius 512 px = the felt radius. Seat k sits at angle seat_angles[k] from +y.
func blackjack(c: Control, seat_angles: Array) -> void:
	var o := Vector2(512, 0)
	var R := 512.0
	# outer border lines
	_ring(c, o, R * 0.955, 3.0, GOLD, 0.0, PI)
	_ring(c, o, R * 0.935, 1.5, GOLD, 0.0, PI)
	# betting boxes + small circles for the side bet
	for a: float in seat_angles:
		var dir := Vector2(sin(a), cos(a))
		var p := o + dir * R * 0.76
		c.draw_set_transform(p, -a, Vector2.ONE)
		var rect := Rect2(-34, -40, 68, 80)
		c.draw_rect(rect, Color(1, 1, 1, 0.85), false, 3.0)
		c.draw_rect(rect.grow(-6), GOLD, false, 1.5)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		c.draw_arc(o + dir * R * 0.64, 15.0, 0.0, TAU, 32, GOLD, 2.0, true)
	# insurance band
	_ring(c, o, R * 0.56, 2.5, GOLD, 0.15, PI - 0.15)
	_ring(c, o, R * 0.48, 2.5, GOLD, 0.15, PI - 0.15)
	_arc_text(c, o, R * 0.52, PI * 0.5, "INSURANCE  PAYS  2  TO  1", 22, GOLD, false)
	_arc_text(c, o, R * 0.39, PI * 0.5, "BLACKJACK PAYS 3 TO 2", 34, Color(1, 1, 1, 0.92), false)
	_arc_text(c, o, R * 0.29, PI * 0.5, "DEALER MUST DRAW TO 16 AND STAND ON ALL 17s", 17, GOLD, false)
	# card position marks for the dealer
	for k in 3:
		var p2 := o + Vector2(-60 + k * 60, 0) + Vector2(0, R * 0.14)
		c.draw_rect(Rect2(p2 - Vector2(18, 25), Vector2(36, 50)), Color(1, 1, 1, 0.35), false, 1.5)

# ---------------------------------------------------------------- roulette layout

## Layout 1024 (across the table) x 2048 (along it); the zero is at the top (wheel end).
func roulette(c: Control) -> void:
	var W := 1024.0
	var H := 2048.0
	var x0 := 330.0
	var x1 := 980.0
	var y0 := 210.0
	var y1 := 1800.0
	var cw := (x1 - x0) / 3.0
	var rh := (y1 - y0) / 12.0
	var line := Color(1, 1, 1, 0.9)
	# zero
	var zp := PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y0 - 110), Vector2((x0 + x1) * 0.5, y0 - 170), Vector2(x0, y0 - 110)])
	c.draw_colored_polygon(zp, Color(INK_GREEN, 0.95))
	zp.append(zp[0])
	c.draw_polyline(zp, line, 3.0, true)
	_text(c, Vector2((x0 + x1) * 0.5, y0 - 90), "0", 72, Color(1, 1, 1))
	# numbers
	for row in 12:
		for col in 3:
			var n := row * 3 + col + 1
			var r := Rect2(x0 + col * cw, y0 + row * rh, cw, rh)
			c.draw_rect(r, line, false, 3.0)
			var oc := r.get_center()
			var ell := PackedVector2Array()
			for k in 28:
				var a := TAU * k / 28.0
				ell.append(oc + Vector2(cos(a) * cw * 0.32, sin(a) * rh * 0.36))
			c.draw_colored_polygon(ell, INK_RED if is_red(n) else INK_BLACK)
			_text(c, oc, str(n), 52, Color(1, 1, 1), -PI * 0.5)
	# column bets
	for col in 3:
		var r2 := Rect2(x0 + col * cw, y1, cw, 110)
		c.draw_rect(r2, line, false, 3.0)
		_text(c, r2.get_center(), "2 TO 1", 34, Color(1, 1, 1), -PI * 0.5)
	# dozens
	var dx0 := 190.0
	for d in 3:
		var r3 := Rect2(dx0, y0 + d * rh * 4.0, x0 - dx0, rh * 4.0)
		c.draw_rect(r3, line, false, 3.0)
		_text(c, r3.get_center(), ["1st 12", "2nd 12", "3rd 12"][d], 44, Color(1, 1, 1), -PI * 0.5)
	# outside bets
	var ox0 := 50.0
	var labels := ["1-18", "EVEN", "", "", "ODD", "19-36"]
	for k in 6:
		var r4 := Rect2(ox0, y0 + k * rh * 2.0, dx0 - ox0, rh * 2.0)
		c.draw_rect(r4, line, false, 3.0)
		if k == 2 or k == 3:
			var dc := r4.get_center()
			var dia := PackedVector2Array([dc + Vector2(0, -80), dc + Vector2(42, 0), dc + Vector2(0, 80), dc + Vector2(-42, 0)])
			c.draw_colored_polygon(dia, INK_RED if k == 2 else INK_BLACK)
			dia.append(dia[0])
			c.draw_polyline(dia, GOLD, 2.0, true)
		else:
			_text(c, r4.get_center(), labels[k], 38, Color(1, 1, 1), -PI * 0.5)
	# gold rule round the whole layout
	c.draw_rect(Rect2(ox0 - 18, y0 - 190, x1 - ox0 + 36, y1 - y0 + 330), GOLD, false, 4.0)
	_text(c, Vector2(W * 0.5, H - 70), "TABLE LIMITS  1 - 100 DATA CHIPS", 30, GOLD)

## Index of the layout cell centre for number n in layout UV (0..1); n = 0 is the zero.
static func roulette_cell_uv(n: int) -> Vector2:
	var x0 := 330.0
	var x1 := 980.0
	var y0 := 210.0
	var y1 := 1800.0
	var cw := (x1 - x0) / 3.0
	var rh := (y1 - y0) / 12.0
	if n <= 0:
		return Vector2((x0 + x1) * 0.5 / 1024.0, (y0 - 80.0) / 2048.0)
	var row := (n - 1) / 3
	var col := (n - 1) % 3
	return Vector2((x0 + (col + 0.5) * cw) / 1024.0, (y0 + (row + 0.5) * rh) / 2048.0)

## Outside-bet cell centres (RED / BLACK diamonds) in layout UV.
static func roulette_colour_uv(red: bool) -> Vector2:
	var y0 := 210.0
	var rh := (1800.0 - y0) / 12.0
	var k := 2 if red else 3
	return Vector2((50.0 + 190.0) * 0.5 / 1024.0, (y0 + (k + 0.5) * rh * 2.0) / 2048.0)

# ---------------------------------------------------------------- wheel

## Rotor face 1024 x 1024: pockets ring (red / black / green) with white numbers outside it and a polished wooden cone inside.
func wheel(c: Control) -> void:
	var o := Vector2(512, 512)
	var n := WHEEL_ORDER.size()
	var step := TAU / n
	for i in n:
		var a0 := -PI * 0.5 + (i - 0.5) * step
		var a1 := a0 + step
		var num: int = WHEEL_ORDER[i]
		var col := INK_GREEN if num == 0 else (INK_RED if is_red(num) else INK_BLACK)
		# number band
		var poly := PackedVector2Array()
		for k in 7:
			var a := lerpf(a0, a1, k / 6.0)
			poly.append(o + Vector2(cos(a), sin(a)) * 500.0)
		for k in 7:
			var a := lerpf(a1, a0, k / 6.0)
			poly.append(o + Vector2(cos(a), sin(a)) * 395.0)
		c.draw_colored_polygon(poly, col)
		# pocket floor (slightly darker)
		var poly2 := PackedVector2Array()
		for k in 7:
			var a := lerpf(a0, a1, k / 6.0)
			poly2.append(o + Vector2(cos(a), sin(a)) * 395.0)
		for k in 7:
			var a := lerpf(a1, a0, k / 6.0)
			poly2.append(o + Vector2(cos(a), sin(a)) * 300.0)
		c.draw_colored_polygon(poly2, col.darkened(0.35))
		var mid := (a0 + a1) * 0.5
		_text(c, o + Vector2(cos(mid), sin(mid)) * 448.0, str(num), 40, Color(1, 1, 1), mid + PI * 0.5)
		c.draw_line(o + Vector2(cos(a0), sin(a0)) * 300.0, o + Vector2(cos(a0), sin(a0)) * 500.0, GOLD, 3.0, true)
	_ring(c, o, 500.0, 6.0, GOLD)
	_ring(c, o, 395.0, 4.0, GOLD)
	_ring(c, o, 300.0, 5.0, GOLD)
	# wooden cone with four brass spokes
	var wood := Color(0.36, 0.15, 0.06)
	c.draw_circle(o, 296.0, wood)
	for k in 16:
		c.draw_arc(o, 40.0 + k * 16.0, 0.0, TAU, 96, wood.lightened(0.06 * (k % 3)), 6.0, true)
	for k in 4:
		var a := k * PI * 0.5 + PI * 0.25
		c.draw_line(o + Vector2(cos(a), sin(a)) * 60.0, o + Vector2(cos(a), sin(a)) * 290.0, GOLD, 10.0, true)
	c.draw_circle(o, 64.0, GOLD)

## Angle (radians, about +Y, in the rotor's own frame) of pocket `num`, matching wheel().
static func pocket_angle(num: int) -> float:
	var i := WHEEL_ORDER.find(num)
	var step := TAU / WHEEL_ORDER.size()
	# image angle a = -PI/2 + i*step measured in image (x right, y down); rotor UV maps image x -> +X, image y -> +Z.
	return -PI * 0.5 + i * step

# ---------------------------------------------------------------- cards

## 13 x 4 atlas of 128 x 180 cards: rows are spades, hearts, diamonds, clubs; columns A..K.
func cards(c: Control) -> void:
	var ranks := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
	for row in 4:
		for col in 13:
			var o := Vector2(col * 128, row * 180)
			var r := Rect2(o + Vector2(3, 3), Vector2(122, 174))
			c.draw_rect(r, Color(0.97, 0.96, 0.93))
			c.draw_rect(r, Color(0.6, 0.6, 0.6), false, 2.0)
			var red := row == 1 or row == 2
			var ink := INK_RED if red else INK_BLACK
			_text(c, o + Vector2(24, 26), ranks[col], 30, ink)
			_suit(c, row, o + Vector2(24, 56), 12.0, ink)
			_text(c, o + Vector2(104, 154), ranks[col], 30, ink, PI)
			_suit(c, row, o + Vector2(104, 124), 12.0, ink, true)
			if col >= 10:
				c.draw_rect(Rect2(o + Vector2(34, 44), Vector2(60, 92)), Color(0.9, 0.75, 0.3, 0.5))
				c.draw_rect(Rect2(o + Vector2(34, 44), Vector2(60, 92)), ink, false, 2.0)
				_text(c, o + Vector2(64, 90), ranks[col], 46, ink)
			else:
				_suit(c, row, o + Vector2(64, 90), 30.0, ink)

func _suit(c: Control, s: int, p: Vector2, k: float, col: Color, flip: bool = false) -> void:
	var f := -1.0 if flip else 1.0
	match s:
		0: # spade
			c.draw_circle(p + Vector2(-k * 0.45, k * 0.15 * f), k * 0.5, col)
			c.draw_circle(p + Vector2(k * 0.45, k * 0.15 * f), k * 0.5, col)
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-k * 0.92, k * 0.25 * f), p + Vector2(0, -k * f), p + Vector2(k * 0.92, k * 0.25 * f)]), col)
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, k * 0.2 * f), p + Vector2(k * 0.3, k * f), p + Vector2(-k * 0.3, k * f)]), col)
		1: # heart
			c.draw_circle(p + Vector2(-k * 0.45, -k * 0.25 * f), k * 0.52, col)
			c.draw_circle(p + Vector2(k * 0.45, -k * 0.25 * f), k * 0.52, col)
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-k * 0.95, -k * 0.1 * f), p + Vector2(k * 0.95, -k * 0.1 * f), p + Vector2(0, k * f)]), col)
		2: # diamond
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -k), p + Vector2(k * 0.7, 0), p + Vector2(0, k), p + Vector2(-k * 0.7, 0)]), col)
		3: # club
			c.draw_circle(p + Vector2(0, -k * 0.45 * f), k * 0.45, col)
			c.draw_circle(p + Vector2(-k * 0.5, k * 0.1 * f), k * 0.45, col)
			c.draw_circle(p + Vector2(k * 0.5, k * 0.1 * f), k * 0.45, col)
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, 0), p + Vector2(k * 0.3, k * f), p + Vector2(-k * 0.3, k * f)]), col)
