extends CanvasLayer
## Merchant tray (Station Shop car, shop_car_1). Opened by shop_car_1.gd; stock, prices and purchases live on ShopManager
## (shop_manager.gd, export group "Merchant Display"). The shopkeeper lifts a brass-rimmed wooden tray into view with every
## ware laid out on its felt:
##   top row    : the totems (code name "relic") + the HP Vial
##   middle row : three random armor pieces
##   bottom row : six weapons, one card each, in the fixed rarity line-up
## Every card carries its own icon, name, a short summary and a price tag. Click a card (or press its number) to buy.
## Keys: 1-3 totems, Q W E armor, 4-9 weapons, 0 HP Vial, ESC leave. Unlocks the cursor and dampens the train wobble while open.
## The hub vending machine still uses the older three-line shop_menu.gd.

signal closed

const CheatState := preload("res://scripts/cheats.gd")
const DataChips := preload("res://scripts/data_chips.gd")
const ShopSfx := preload("res://scripts/shop_purchase_sfx.gd") # purchase sounds (user, Dec 16)
const ItemRarity := preload("res://scripts/item_rarity.gd")
const StimPacks := preload("res://scripts/stim_packs.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const RelicDefs := preload("res://scripts/relics_poc/relic_defs.gd")
const CharacterRoster := preload("res://scripts/character_roster.gd")
const FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf" # plain sign font in the shop (user, Dec 16), not the frosty one
const WOBBLE_ID := "shop_menu"
const STAGE := Vector2(1280.0, 720.0)
const TRAY_POS := Vector2(80.0, 64.0)
const TRAY_SIZE := Vector2(1120.0, 600.0)
const ARMOR_KEYS: Array[String] = ["Q", "W", "E"]

var manager: Node
## Play the purchase sound on a successful buy (vending clunk on the machines, cha-ching on the merchant tray + ammo crate).
var play_purchase_sound: bool = true
## Heading shown beside the shopkeeper.
var title_text: String = "MERCHANT"

# ---- tunables (set them before open(), or change the defaults here)
## Seconds the tray takes to rise into view.
var tray_rise_seconds: float = 0.55
## Delay between one ware and the next popping onto the tray.
var card_pop_stagger: float = 0.05
## One of these is shown beside the shopkeeper each time the tray comes up.
var merchant_lines: PackedStringArray = PackedStringArray([
	"FRESH OFF THE RAILS. TAKE YOUR PICK.",
	"EVERYTHING ON THE TRAY IS FOR SALE.",
	"LOOK ALL YOU LIKE. CHIPS FIRST.",
	"RARE FINDS, FAIR PRICES.",
])
## Name the totems go by on the tray.
var totem_word: String = "TOTEM"
var wood_color: Color = Color(0.36, 0.22, 0.11)
var felt_color: Color = Color(0.07, 0.17, 0.17)
var brass_color: Color = Color(0.80, 0.60, 0.24)
var cloak_color: Color = Color(0.44, 0.31, 0.19)
var plate_color: Color = Color(0.085, 0.065, 0.055, 0.97)
var unaffordable_color: Color = Color(1.0, 0.36, 0.32)
var price_color: Color = Color(1.0, 0.88, 0.5)

var _player: Node
var _open: bool = false
var _font: Font
var _stage: Control
var _tray: Control
var _keeper: Control
var _chips_label: Label
var _msg_label: Label
var _detail_title: Label
var _detail_body: Label
var _speech: Label
var _cards: Array[Dictionary] = []
var _t: float = 0.0
var _msg_tween: Tween

func _ready() -> void:
	layer = 40
	visible = false
	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.014, 0.01, 0.84)
	add_child(dim)
	_stage = Control.new()
	_stage.set_anchors_preset(Control.PRESET_CENTER)
	_stage.offset_left = -STAGE.x * 0.5
	_stage.offset_right = STAGE.x * 0.5
	_stage.offset_top = -STAGE.y * 0.5
	_stage.offset_bottom = STAGE.y * 0.5
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)

# ---------------------------------------------------------------- small builders

func _label(parent: Node, text: String, pos: Vector2, size: Vector2, font_size: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 4)
	l.add_theme_constant_override("line_spacing", -2)
	if _font != null:
		l.add_theme_font_override("font", _font)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.max_lines_visible = maxi(int(size.y / (font_size + 3.0)), 1)
	else:
		l.clip_text = true
	parent.add_child(l)
	l.position = pos
	l.size = size
	return l

func _canvas(parent: Node, pos: Vector2, size: Vector2, painter: Callable) -> Control:
	var c := Control.new()
	c.position = pos
	c.size = size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(painter.bind(c))
	parent.add_child(c)
	return c

func _flat(bg: Color, border: Color, border_w: int, radius: int, shadow: float = 0.0, shadow_col: Color = Color(0, 0, 0, 0.5)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	if shadow > 0.0:
		sb.shadow_size = int(shadow)
		sb.shadow_color = shadow_col
	return sb

func _ell(c: Vector2, rx: float, ry: float, n: int = 28, a0: float = 0.0, a1: float = TAU) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := a0 + (a1 - a0) * float(i) / float(n - 1 if a1 - a0 < TAU - 0.001 else n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts

func _rand(i: int, salt: int) -> float:
	var n: int = (i * 374761393 + salt * 668265263) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n & 0xffff) / 65535.0

# ---------------------------------------------------------------- painters

## The tray itself: timber rim with grain, brass edge, corner brackets and carry handles, felt-lined well.
func _paint_tray(c: Control) -> void:
	var r := Rect2(Vector2.ZERO, c.size)
	# carry handles (behind the rim)
	for side in [-1.0, 1.0]:
		var hx: float = 6.0 if side < 0.0 else c.size.x - 6.0
		var a0 := PI * 0.5 if side < 0.0 else -PI * 0.5
		c.draw_arc(Vector2(hx, c.size.y * 0.5), 38.0, a0, a0 + PI, 24, Color(0.1, 0.06, 0.03, 0.9), 16.0, true)
		c.draw_arc(Vector2(hx, c.size.y * 0.5), 38.0, a0, a0 + PI, 24, brass_color, 10.0, true)
		c.draw_arc(Vector2(hx, c.size.y * 0.5), 41.0, a0 + 0.3, a0 + PI - 0.3, 20, brass_color.lightened(0.45), 2.0, true)
	c.draw_style_box(_flat(wood_color, brass_color, 4, 28, 34.0, Color(0, 0, 0, 0.75)), r)
	# timber grain on the rim
	for i in 120:
		var band := i % 4
		var p := Vector2.ZERO
		var d := Vector2.ZERO
		var ln := 40.0 + _rand(i, 3) * 190.0
		match band:
			0:
				p = Vector2(30.0 + _rand(i, 1) * (c.size.x - 260.0), 8.0 + _rand(i, 2) * 18.0)
				d = Vector2(ln, 0.0)
			1:
				p = Vector2(30.0 + _rand(i, 1) * (c.size.x - 260.0), c.size.y - 62.0 + _rand(i, 2) * 54.0)
				d = Vector2(ln, 0.0)
			2:
				p = Vector2(8.0 + _rand(i, 1) * 18.0, 34.0 + _rand(i, 2) * (c.size.y - 220.0))
				d = Vector2(0.0, ln * 0.6)
			3:
				p = Vector2(c.size.x - 26.0 + _rand(i, 1) * 18.0, 34.0 + _rand(i, 2) * (c.size.y - 220.0))
				d = Vector2(0.0, ln * 0.6)
		var dark := _rand(i, 5) > 0.35
		c.draw_line(p, p + d, Color(0.16, 0.09, 0.04, 0.5) if dark else Color(0.62, 0.42, 0.22, 0.28), 1.0 + _rand(i, 7))
	# felt well
	var well := Rect2(30.0, 30.0, c.size.x - 60.0, c.size.y - 100.0)
	c.draw_style_box(_flat(Color(0.05, 0.03, 0.02), Color(0.05, 0.03, 0.02), 0, 18), well.grow(5.0))
	c.draw_style_box(_flat(felt_color, brass_color.darkened(0.35), 2, 14), well)
	# quilted felt: faint diagonal stitching
	var step := 34.0
	var x := well.position.x - well.size.y
	while x < well.end.x:
		var a := Vector2(maxf(x, well.position.x + 4.0), well.position.y + 4.0 + maxf(well.position.x - x, 0.0))
		var b := Vector2(minf(x + well.size.y, well.end.x - 4.0), well.position.y + minf(well.size.y, well.end.x - x) - 4.0)
		if b.x > a.x:
			c.draw_line(a, b, Color(1, 1, 1, 0.035), 1.0)
			c.draw_line(Vector2(well.position.x + well.end.x - a.x, a.y), Vector2(well.position.x + well.end.x - b.x, b.y), Color(0, 0, 0, 0.10), 1.0)
		x += step
	# inner shadow under the rim
	for k in 6:
		c.draw_rect(well.grow(-float(k) - 2.0), Color(0, 0, 0, 0.16 - k * 0.025), false, 1.0)
	# brass corner brackets with rivets
	for cx in [0.0, 1.0]:
		for cy in [0.0, 1.0]:
			var o := Vector2(lerpf(10.0, c.size.x - 58.0, cx), lerpf(10.0, c.size.y - 58.0, cy))
			c.draw_style_box(_flat(brass_color.darkened(0.15), brass_color.lightened(0.35), 1, 12), Rect2(o, Vector2(48, 48)))
			for rv in [Vector2(12, 12), Vector2(36, 12), Vector2(12, 36), Vector2(36, 36)]:
				c.draw_circle(o + rv, 3.4, brass_color.darkened(0.5))
				c.draw_circle(o + rv - Vector2(0.8, 0.8), 2.0, brass_color.lightened(0.5))
	# row dividers: brass rails across the felt
	for dy in [197.0, 333.0]:
		c.draw_line(Vector2(well.position.x + 16.0, dy), Vector2(well.end.x - 16.0, dy), Color(0, 0, 0, 0.45), 4.0)
		c.draw_line(Vector2(well.position.x + 16.0, dy - 1.0), Vector2(well.end.x - 16.0, dy - 1.0), brass_color.darkened(0.2), 2.0)

## Small engraved brass plaque (row captions).
func _paint_plaque(c: Control) -> void:
	c.draw_style_box(_flat(brass_color.darkened(0.55), brass_color, 1, 5), Rect2(Vector2.ZERO, c.size))
	c.draw_circle(Vector2(7, c.size.y * 0.5), 1.8, brass_color.lightened(0.3))
	c.draw_circle(Vector2(c.size.x - 7, c.size.y * 0.5), 1.8, brass_color.lightened(0.3))

## The shopkeeper leaning over the tray: patched hood, dark mask, two lamp eyes.
func _paint_keeper(c: Control) -> void:
	var cx := c.size.x * 0.5
	# warm lantern light behind him
	for k in 6:
		c.draw_circle(Vector2(cx, 70), 150.0 - k * 20.0, Color(1.0, 0.62, 0.28, 0.035))
	# shoulders
	c.draw_colored_polygon(PackedVector2Array([Vector2(cx - 150, 150), Vector2(cx - 112, 98), Vector2(cx - 56, 76), Vector2(cx + 56, 76), Vector2(cx + 112, 98), Vector2(cx + 150, 150)]), cloak_color.darkened(0.25))
	# hood peak, hood shell
	c.draw_colored_polygon(PackedVector2Array([Vector2(cx - 26, 14), Vector2(cx + 18, -2), Vector2(cx + 46, 30), Vector2(cx + 10, 40)]), cloak_color.darkened(0.12))
	c.draw_colored_polygon(_ell(Vector2(cx, 72), 64.0, 66.0, 32), cloak_color)
	# patches with stitching
	var patches := [
		[PackedVector2Array([Vector2(cx - 58, 50), Vector2(cx - 30, 22), Vector2(cx - 16, 44), Vector2(cx - 44, 74)]), cloak_color.lightened(0.14)],
		[PackedVector2Array([Vector2(cx + 22, 16), Vector2(cx + 52, 40), Vector2(cx + 40, 62), Vector2(cx + 14, 36)]), Color(0.25, 0.3, 0.3)],
		[PackedVector2Array([Vector2(cx - 60, 86), Vector2(cx - 40, 80), Vector2(cx - 30, 118), Vector2(cx - 52, 116)]), Color(0.42, 0.27, 0.2)],
		[PackedVector2Array([Vector2(cx + 36, 84), Vector2(cx + 60, 90), Vector2(cx + 52, 120), Vector2(cx + 32, 114)]), cloak_color.lightened(0.08)],
	]
	for p in patches:
		var poly: PackedVector2Array = p[0]
		c.draw_colored_polygon(poly, p[1])
		for i in poly.size():
			c.draw_dashed_line(poly[i], poly[(i + 1) % poly.size()], Color(0.08, 0.05, 0.03, 0.8), 1.5, 4.0)
	# hood opening and mask
	c.draw_colored_polygon(_ell(Vector2(cx, 80), 45.0, 48.0, 30), Color(0.03, 0.025, 0.03))
	c.draw_colored_polygon(_ell(Vector2(cx, 82), 34.0, 39.0, 28), Color(0.11, 0.1, 0.12))
	c.draw_polyline(_ell(Vector2(cx, 82), 34.0, 39.0, 28), Color(0.3, 0.26, 0.24, 0.7), 1.5, true)
	c.draw_line(Vector2(cx, 96), Vector2(cx, 116), Color(0.02, 0.02, 0.03, 0.8), 2.0)
	# lamp eyes
	var pulse := 0.85 + 0.15 * sin(_t * 2.3)
	for ex in [-14.0, 14.0]:
		var e := Vector2(cx + ex, 78)
		c.draw_circle(e, 15.0, Color(1.0, 0.8, 0.3, 0.07 * pulse))
		c.draw_circle(e, 9.0, Color(1.0, 0.82, 0.35, 0.2 * pulse))
		c.draw_colored_polygon(_ell(e, 5.6, 4.2, 14), Color(1.0, 0.9, 0.5, pulse))
		c.draw_circle(e + Vector2(-1.2, -1.0), 1.4, Color(1, 1, 0.92))
	# strap with brass trinkets
	c.draw_line(Vector2(cx - 96, 112), Vector2(cx + 96, 132), Color(0.12, 0.07, 0.04), 7.0)
	for k in 5:
		var tp := Vector2(cx - 70 + k * 34.0, 115.5 + k * 3.6)
		c.draw_circle(tp, 5.0, brass_color.darkened(0.3))
		c.draw_circle(tp - Vector2(1, 1), 2.6, brass_color.lightened(0.4))

## Cuffs and gloved hands gripping the tray's carry handles (drawn over the tray, local origin = tray origin - 70 px).
func _paint_hands(c: Control) -> void:
	var mid := c.size.y * 0.5
	for side in [-1.0, 1.0]:
		var gx: float = 70.0 - 34.0 if side < 0.0 else c.size.x - 70.0 + 34.0
		# his arms are under the tray: a patched cuff shows below each glove
		var s: float = side
		c.draw_colored_polygon(PackedVector2Array([Vector2(gx + s * 19.0, mid + 22.0), Vector2(gx - s * 20.0, mid + 22.0), Vector2(gx - s * 30.0, mid + 62.0), Vector2(gx + s * 12.0, mid + 58.0)]), cloak_color.darkened(0.15))
		c.draw_colored_polygon(PackedVector2Array([Vector2(gx + s * 20.0, mid + 22.0), Vector2(gx - s * 21.0, mid + 22.0), Vector2(gx - s * 23.0, mid + 34.0), Vector2(gx + s * 19.0, mid + 34.0)]), Color(0.25, 0.3, 0.3))
		c.draw_line(Vector2(gx + s * 19.5, mid + 28.0), Vector2(gx - s * 22.0, mid + 28.0), brass_color, 2.0)
		c.draw_dashed_line(Vector2(gx - s * 4.0, mid + 36.0), Vector2(gx - s * 12.0, mid + 58.0), Color(0.08, 0.05, 0.03, 0.7), 1.5, 4.0)
		# glove: palm, four fingers wrapped over the handle, thumb
		var leather := Color(0.21, 0.13, 0.08)
		c.draw_colored_polygon(_ell(Vector2(gx, mid), 17.0, 31.0, 22), leather.darkened(0.25))
		for f in 4:
			var fy := mid - 21.0 + f * 14.0
			c.draw_colored_polygon(_ell(Vector2(gx - s * 3.0, fy), 15.0, 6.6, 16), leather)
			c.draw_arc(Vector2(gx - s * 3.0, fy), 9.0, -0.9, 0.9, 6, leather.lightened(0.22), 1.4, true)
			c.draw_line(Vector2(gx - s * 16.0, fy + 6.6), Vector2(gx + s * 10.0, fy + 6.6), Color(0.05, 0.03, 0.02, 0.7), 1.0)
		c.draw_colored_polygon(_ell(Vector2(gx + s * 9.0, mid - 30.0), 7.0, 11.0, 14), leather.lightened(0.05))

## Data Chip glyph (a little circuit chip), centred in the control.
func _paint_chip(c: Control) -> void:
	var s := minf(c.size.x, c.size.y)
	var o := (c.size - Vector2(s, s)) * 0.5
	var body := Rect2(o + Vector2(s, s) * 0.2, Vector2(s, s) * 0.6)
	for i in 3:
		var t := body.position.y + body.size.y * (0.2 + i * 0.3)
		c.draw_line(Vector2(o.x + s * 0.04, t), Vector2(o.x + s * 0.96, t), Color(0.85, 0.75, 0.4), maxf(s * 0.07, 1.0))
		var u := body.position.x + body.size.x * (0.2 + i * 0.3)
		c.draw_line(Vector2(u, o.y + s * 0.04), Vector2(u, o.y + s * 0.96), Color(0.85, 0.75, 0.4), maxf(s * 0.07, 1.0))
	c.draw_rect(body, Color(0.08, 0.3, 0.34))
	c.draw_rect(body, Color(0.4, 1.0, 1.0), false, maxf(s * 0.06, 1.0))
	c.draw_rect(Rect2(body.position + body.size * 0.3, body.size * 0.4), Color(0.55, 1.0, 1.0))

## Price tag: brass-edged plate with a string hole.
func _paint_tag(c: Control) -> void:
	c.draw_style_box(_flat(Color(0.14, 0.095, 0.045), brass_color, 1, 7, 4.0, Color(0, 0, 0, 0.5)), Rect2(Vector2.ZERO, c.size))
	c.draw_circle(Vector2(c.size.x - 8.0, c.size.y * 0.5), 2.6, Color(0.03, 0.02, 0.01))
	c.draw_arc(Vector2(c.size.x - 8.0, c.size.y * 0.5), 3.4, 0.0, TAU, 12, brass_color, 1.0, true)

## Soft glow disc behind an icon.
func _paint_halo(c: Control, col: Color) -> void:
	var ctr := c.size * 0.5
	var r := minf(c.size.x, c.size.y) * 0.5
	for k in 5:
		c.draw_circle(ctr, r * (1.0 - k * 0.16), Color(col.r, col.g, col.b, 0.05 + k * 0.025))
	c.draw_arc(ctr, r * 0.94, 0.0, TAU, 40, Color(col.r, col.g, col.b, 0.55), 1.5, true)

## The dedicated HP Vial icon: corked glass flask of red serum with a white cross.
func _paint_vial(c: Control) -> void:
	var k := minf(c.size.x / 80.0, c.size.y / 112.0)
	var o := Vector2((c.size.x - 80.0 * k) * 0.5, (c.size.y - 112.0 * k) * 0.5)
	c.draw_set_transform(o, 0.0, Vector2(k, k))
	var red := StimPacks.stim_color
	var body := Vector2(40, 72)
	c.draw_circle(body, 46.0, Color(red.r, red.g, red.b, 0.08))
	c.draw_circle(body, 38.0, Color(red.r, red.g, red.b, 0.12))
	# neck, lip and cork
	c.draw_rect(Rect2(31, 22, 18, 24), Color(0.72, 0.9, 0.96, 0.3))
	c.draw_rect(Rect2(33, 30, 14, 16), Color(red.r, red.g, red.b, 0.85))
	c.draw_style_box(_flat(Color(0.8, 0.94, 1.0, 0.75), Color(1, 1, 1, 0.9), 1, 3), Rect2(27, 17, 26, 7))
	c.draw_style_box(_flat(Color(0.5, 0.33, 0.17), Color(0.28, 0.17, 0.08), 1, 3), Rect2(31, 3, 18, 15))
	c.draw_line(Vector2(34, 8), Vector2(46, 8), Color(0.68, 0.5, 0.3), 1.5)
	c.draw_line(Vector2(34, 13), Vector2(46, 13), Color(0.36, 0.22, 0.1), 1.0)
	# flask: glass, serum, surface
	c.draw_colored_polygon(_ell(body, 31.0, 35.0, 36), Color(0.72, 0.9, 0.96, 0.24))
	c.draw_colored_polygon(_ell(body, 27.5, 31.5, 30, -0.28, PI + 0.28), red.darkened(0.12))
	c.draw_colored_polygon(_ell(body + Vector2(0, 6), 22.0, 22.0, 24, 0.1, PI - 0.1), red.darkened(0.4))
	c.draw_colored_polygon(_ell(body + Vector2(0, -8.6), 26.4, 5.2, 24), red.lightened(0.35))
	# white cross
	c.draw_style_box(_flat(Color(1, 1, 1, 0.96), Color(1, 1, 1), 0, 2), Rect2(35.5, 68, 9, 26))
	c.draw_style_box(_flat(Color(1, 1, 1, 0.96), Color(1, 1, 1), 0, 2), Rect2(27, 76.5, 26, 9))
	# bubbles, glass outline, highlight
	for b in [Vector3(26, 72, 2.2), Vector3(52, 66, 1.6), Vector3(48, 96, 2.0), Vector3(30, 92, 1.4)]:
		c.draw_arc(Vector2(b.x, b.y), b.z, 0.0, TAU, 10, Color(1, 0.85, 0.85, 0.75), 1.0, true)
	var rim := _ell(body, 31.0, 35.0, 40)
	rim.append(rim[0])
	c.draw_polyline(rim, Color(0.86, 0.97, 1.0, 0.9), 2.0, true)
	c.draw_arc(body, 25.0, PI * 1.08, PI * 1.42, 10, Color(1, 1, 1, 0.7), 3.5, true)
	c.draw_arc(body, 25.0, PI * 0.2, PI * 0.36, 6, Color(1, 1, 1, 0.3), 2.5, true)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# ---------------------------------------------------------------- layout

func _clear_stage() -> void:
	for ch in _stage.get_children():
		_stage.remove_child(ch)
		ch.queue_free()
	_cards.clear()

func _build() -> void:
	_clear_stage()
	var stock: Dictionary = manager.call("merchant_stock")
	_keeper = _canvas(_stage, Vector2(STAGE.x * 0.5 - 160.0, -6.0), Vector2(320.0, 150.0), _paint_keeper)
	var title := _label(_stage, CheatState.display_name(title_text), Vector2(96, 8), Vector2(380, 52), 42, Color(1.0, 0.85, 0.5))
	title.add_theme_constant_override("outline_size", 8)
	_speech = _label(_stage, "", Vector2(810, 14), Vector2(380, 46), 16, Color(0.92, 0.86, 0.7), HORIZONTAL_ALIGNMENT_RIGHT, true)
	if not merchant_lines.is_empty():
		_speech.text = "\"%s\"" % merchant_lines[randi() % merchant_lines.size()]
	_tray = _canvas(_stage, TRAY_POS, TRAY_SIZE, _paint_tray)
	_tray.pivot_offset = TRAY_SIZE * 0.5
	# row captions
	_caption(Vector2(48, 30), "%sS" % totem_word)
	_caption(Vector2(48, 202), "ARMOR")
	_caption(Vector2(48, 338), "WEAPONS")
	# ---- totems (keys 1..)
	var relics: Array = stock.get("relics", [])
	var key_num := 1
	for i in 3 if relics.size() <= 3 else relics.size():
		var w := 236.0 if relics.size() <= 3 else floorf((744.0 - 12.0 * (relics.size() - 1)) / relics.size())
		var pos := Vector2(48.0 + i * (w + 12.0), 52.0)
		if i < relics.size():
			_totem_card(pos, Vector2(w, 136.0), i, relics[i], key_num)
			key_num += 1
		else:
			_empty_slot(pos, Vector2(w, 136.0), "NO MORE %sS" % totem_word)
	# ---- HP Vial (key 0)
	_vial_card(Vector2(804.0, 52.0), Vector2(268.0, 136.0))
	# ---- armor (keys Q W E)
	var armors: Array = stock.get("armors", [])
	var an := maxi(armors.size(), 1)
	var aw := floorf((1024.0 - 10.0 * (an - 1)) / an)
	for i in armors.size():
		_armor_card(Vector2(48.0 + i * (aw + 10.0), 224.0), Vector2(aw, 100.0), i, armors[i], "[%s]" % ARMOR_KEYS[i] if i < ARMOR_KEYS.size() else "")
	# ---- weapons (keys continue)
	var weapons: Array = stock.get("weapons", [])
	var n := maxi(weapons.size(), 1)
	var ww := minf(floorf((1024.0 - 10.0 * (n - 1)) / n), 200.0)
	key_num = 4
	for i in weapons.size():
		_weapon_card(Vector2(48.0 + i * (ww + 10.0), 360.0), Vector2(ww, 164.0), i, weapons[i], key_num)
		key_num += 1
	# ---- rim bar: chips, message, leave
	_canvas(_tray, Vector2(40, 548), Vector2(30, 30), _paint_chip)
	_chips_label = _label(_tray, "", Vector2(76, 548), Vector2(300, 30), 22, Color(0.55, 1.0, 1.0))
	_chips_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_msg_label = _label(_tray, "", Vector2(320, 548), Vector2(480, 30), 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_msg_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var leave := Button.new()
	leave.text = "LEAVE  [ESC]"
	leave.position = Vector2(TRAY_SIZE.x - 236.0, 544.0)
	leave.size = Vector2(176.0, 38.0)
	leave.focus_mode = Control.FOCUS_NONE
	leave.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	leave.add_theme_font_size_override("font_size", 17)
	leave.add_theme_color_override("font_color", Color(1.0, 0.9, 0.62))
	leave.add_theme_color_override("font_hover_color", Color.WHITE)
	if _font != null:
		leave.add_theme_font_override("font", _font)
	leave.add_theme_stylebox_override("normal", _flat(Color(0.14, 0.09, 0.04), brass_color, 2, 9))
	leave.add_theme_stylebox_override("hover", _flat(Color(0.26, 0.17, 0.07), brass_color.lightened(0.3), 2, 9))
	leave.add_theme_stylebox_override("pressed", _flat(Color(0.08, 0.05, 0.02), brass_color, 2, 9))
	leave.pressed.connect(close)
	_tray.add_child(leave)
	# hands over the handles
	_canvas(_tray, Vector2(-70.0, 0.0), Vector2(TRAY_SIZE.x + 140.0, TRAY_SIZE.y), _paint_hands)
	# inspection lines under the tray
	_detail_title = _label(_stage, "", Vector2(90, 667), Vector2(1100, 22), 18, Color(1.0, 0.88, 0.5), HORIZONTAL_ALIGNMENT_CENTER)
	_detail_body = _label(_stage, "", Vector2(90, 689), Vector2(1100, 31), 13, Color(0.9, 0.88, 0.8), HORIZONTAL_ALIGNMENT_CENTER, true)

func _caption(pos: Vector2, text: String) -> void:
	var p := _canvas(_tray, pos, Vector2(18.0 + text.length() * 9.5, 20.0), _paint_plaque)
	var l := _label(p, text, Vector2.ZERO, p.size, 13, Color(1.0, 0.9, 0.6), HORIZONTAL_ALIGNMENT_CENTER)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_constant_override("outline_size", 2)

func _card(pos: Vector2, size: Vector2, accent: Color, kind: String, index: int, key_text: String) -> Button:
	var b := Button.new()
	b.position = pos
	b.size = size
	b.pivot_offset = size * 0.5
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var edge := accent.lerp(Color(0.5, 0.5, 0.5), 0.15)
	b.add_theme_stylebox_override("normal", _flat(plate_color, Color(edge.r, edge.g, edge.b, 0.75), 2, 11, 7.0, Color(0, 0, 0, 0.6)))
	b.add_theme_stylebox_override("hover", _flat(plate_color.lightened(0.07), accent.lightened(0.25), 3, 11, 12.0, Color(accent.r, accent.g, accent.b, 0.45)))
	b.add_theme_stylebox_override("pressed", _flat(plate_color.darkened(0.3), accent, 3, 11))
	b.add_theme_stylebox_override("disabled", _flat(Color(0.05, 0.045, 0.04, 0.9), Color(0.3, 0.28, 0.26, 0.6), 2, 11))
	_tray.add_child(b)
	var rec := {"btn": b, "kind": kind, "index": index, "accent": accent, "base": pos, "title": "", "body": "", "price": null, "sold": false}
	_cards.append(rec)
	b.pressed.connect(_buy.bind(rec))
	b.mouse_entered.connect(_hover.bind(rec, true))
	b.mouse_exited.connect(_hover.bind(rec, false))
	if key_text != "":
		_label(b, key_text, Vector2(8, size.y - 22.0), Vector2(40, 18), 12, Color(0.62, 0.6, 0.55))
	return b

func _price_tag(rec: Dictionary, pos: Vector2) -> void:
	var b: Button = rec["btn"]
	var tag := _canvas(b, pos, Vector2(86, 28), _paint_tag)
	_canvas(tag, Vector2(6, 5), Vector2(18, 18), _paint_chip)
	var l := _label(tag, "", Vector2(26, 0), Vector2(46, 28), 18, price_color, HORIZONTAL_ALIGNMENT_CENTER)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rec["price"] = l

func _icon(parent: Control, tex: Texture2D, pos: Vector2, size: Vector2, halo: Color) -> void:
	_canvas(parent, pos - Vector2(5, 5), size + Vector2(10, 10), _paint_halo.bind(halo))
	var tr := TextureRect.new()
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = tex
	parent.add_child(tr)
	tr.position = pos
	tr.size = size

## Icon texture for an item. Photo icons on a white card (the Laser Light Blade .jpg) get the white keyed out so the
## blade sits on the felt like the other wares.
var _icon_cache: Dictionary = {}
func _item_icon(path: String) -> Texture2D:
	if _icon_cache.has(path):
		return _icon_cache[path]
	var tex := CharacterRoster.load_texture(path)
	if tex != null and path.get_extension().to_lower() in ["jpg", "jpeg"]:
		var img := tex.get_image()
		if img != null:
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGBA8)
			img.resize(192, 192, Image.INTERPOLATE_LANCZOS)
			for y in img.get_height():
				for x in img.get_width():
					var px := img.get_pixel(x, y)
					var lo := minf(px.r, minf(px.g, px.b))
					if lo > 0.8:
						px.a = clampf((0.95 - lo) / 0.15, 0.0, 1.0)
						img.set_pixel(x, y, px)
			tex = ImageTexture.create_from_image(img)
	_icon_cache[path] = tex
	return tex

func _empty_slot(pos: Vector2, size: Vector2, text: String) -> void:
	var c := _canvas(_tray, pos, size, func(cc: Control) -> void:
		cc.draw_style_box(_flat(Color(0, 0, 0, 0.22), Color(1, 1, 1, 0.1), 2, 11), Rect2(Vector2.ZERO, cc.size)))
	var l := _label(c, text, Vector2.ZERO, size, 14, Color(1, 1, 1, 0.3), HORIZONTAL_ALIGNMENT_CENTER)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _totem_card(pos: Vector2, size: Vector2, index: int, entry: Dictionary, key_num: int) -> void:
	var id := str(entry.get("id", ""))
	var def := RelicDefs.get_def(id)
	var accent: Color = def.get("color", brass_color)
	var b := _card(pos, size, accent, "relic", index, "[%d]" % key_num)
	var rec: Dictionary = _cards[-1]
	var boss := RelicDefs.is_boss(id)
	var nm := CheatState.display_name(str(def.get("name", id))).to_upper()
	_icon(b, RelicDefs.icon(id), Vector2(12, 10), Vector2(60, 60), accent)
	_label(b, nm, Vector2(84, 8), Vector2(size.x - 90.0, 36), 16, accent.lightened(0.35), HORIZONTAL_ALIGNMENT_LEFT, true)
	_label(b, "%s%s // %s" % ["BOSS " if boss else "", totem_word, str(def.get("tag", ""))], Vector2(84, 44), Vector2(size.x - 90.0, 28), 11, Color(0.78, 0.8, 0.84), HORIZONTAL_ALIGNMENT_LEFT, true)
	var desc := _label(b, str(def.get("desc", "")), Vector2(12, 72), Vector2(size.x - 24.0, 32), 11, Color(0.9, 0.86, 0.76), HORIZONTAL_ALIGNMENT_LEFT, true)
	desc.max_lines_visible = 2
	desc.add_theme_constant_override("line_spacing", -4)
	_price_tag(rec, Vector2(size.x - 96.0, size.y - 32.0))
	rec["title"] = "%s // %s%s" % [nm, "BOSS " if boss else "", totem_word]
	rec["body"] = "%s  [%s]  Goes straight into your %s slots." % [str(def.get("desc", "")), str(def.get("tag", "")), totem_word.capitalize()]
	rec["sold"] = bool(entry.get("sold", false))

func _weapon_card(pos: Vector2, size: Vector2, index: int, entry: Dictionary, key_num: int) -> void:
	var item: Dictionary = entry.get("item", {})
	var tier := int(entry.get("tier", int(item.get("rarity", 0))))
	var accent := ItemRarity.color_of(tier)
	var b := _card(pos, size, accent, "weapon", index, "[%d]" % key_num)
	var rec: Dictionary = _cards[-1]
	var nm := CheatState.display_name(str(item.get("name", "Weapon"))).to_upper()
	var element := str(item.get("element", ""))
	var el_col := Color(0.82, 0.84, 0.88)
	var el_node := get_node_or_null("/root/Elements")
	if element != "" and el_node != null and el_node.has_method("element_color"):
		el_col = el_node.call("element_color", element)
	# rarity ribbon
	var ribbon := _canvas(b, Vector2(10, 7), Vector2(size.x - 20.0, 19), func(cc: Control) -> void:
		cc.draw_style_box(_flat(Color(accent.r, accent.g, accent.b, 0.22), Color(accent.r, accent.g, accent.b, 0.9), 1, 5), Rect2(Vector2.ZERO, cc.size)))
	var rl := _label(ribbon, ItemRarity.name_of(tier).to_upper(), Vector2.ZERO, ribbon.size, 12, accent.lightened(0.3), HORIZONTAL_ALIGNMENT_CENTER)
	rl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var isz := 62.0
	_icon(b, _item_icon(str(item.get("icon_path", ""))), Vector2((size.x - isz) * 0.5, 31.0), Vector2(isz, isz), accent)
	_label(b, nm, Vector2(6, 96), Vector2(size.x - 12.0, 30), 12, Color(0.97, 0.97, 1.0), HORIZONTAL_ALIGNMENT_CENTER, true)
	# element pip + name
	var el_text := element.to_upper() if element != "" else "NO ELEMENT"
	if str(item.get("status", "")) != "":
		el_text += " // " + str(item["status"]).to_upper()
	_canvas(b, Vector2(8, 116), Vector2(size.x - 16.0, 14), func(cc: Control) -> void:
		cc.draw_circle(Vector2(6, 7), 4.5, el_col)
		cc.draw_arc(Vector2(6, 7), 5.5, 0.0, TAU, 14, Color(1, 1, 1, 0.5), 1.0, true))
	_label(b, el_text, Vector2(22, 114), Vector2(size.x - 28.0, 18), 11, el_col.lightened(0.25), HORIZONTAL_ALIGNMENT_LEFT)
	_price_tag(rec, Vector2(size.x - 94.0, size.y - 32.0))
	var parts: PackedStringArray = PackedStringArray()
	var stats: Dictionary = item.get("stats", {}) if item.get("stats", {}) is Dictionary else {}
	for k in stats:
		parts.append(ItemRarity.describe_stat(str(k), float(stats[k])))
	rec["title"] = "%s %s // %s" % [ItemRarity.name_of(tier).to_upper(), nm, el_text]
	rec["body"] = "%s%s" % [str(item.get("description", "")), ("  [" + "  //  ".join(parts) + "]") if not parts.is_empty() else ""]
	rec["sold"] = bool(entry.get("sold", false))

func _armor_card(pos: Vector2, size: Vector2, index: int, entry: Dictionary, key_text: String) -> void:
	var item: Dictionary = entry.get("item", {})
	var tier := int(entry.get("tier", int(item.get("rarity", 0))))
	var accent := ItemRarity.color_of(tier)
	var b := _card(pos, size, accent, "armor", index, key_text)
	var rec: Dictionary = _cards[-1]
	var nm := CheatState.display_name(str(item.get("name", "Armor"))).to_upper()
	var slot := str(item.get("slot", "")).to_upper()
	_icon(b, _item_icon(str(item.get("icon_path", ""))), Vector2(14, 12), Vector2(58, 58), accent)
	_label(b, nm, Vector2(86, 8), Vector2(size.x - 92.0, 22), 16, Color(0.97, 0.97, 1.0))
	_label(b, "%s // %s ARMOR" % [ItemRarity.name_of(tier).to_upper(), slot], Vector2(86, 31), Vector2(size.x - 92.0, 18), 12, accent.lightened(0.3))
	var parts: PackedStringArray = PackedStringArray()
	var stats: Dictionary = item.get("stats", {}) if item.get("stats", {}) is Dictionary else {}
	for k in stats:
		parts.append(ItemRarity.describe_stat(str(k), float(stats[k])))
	_label(b, "  //  ".join(parts), Vector2(86, 51), Vector2(size.x - 92.0, 16), 11, Color(0.86, 0.84, 0.78))
	_price_tag(rec, Vector2(size.x - 96.0, size.y - 34.0))
	rec["title"] = "%s %s // %s ARMOR" % [ItemRarity.name_of(tier).to_upper(), nm, slot]
	rec["body"] = "%s%s" % [str(item.get("description", "")), ("  [" + "  //  ".join(parts) + "]") if not parts.is_empty() else ""]
	rec["sold"] = bool(entry.get("sold", false))

func _vial_card(pos: Vector2, size: Vector2) -> void:
	var red := StimPacks.stim_color
	var b := _card(pos, size, red, "vial", 0, "[0]")
	var rec: Dictionary = _cards[-1]
	_canvas(b, Vector2(14, 10), Vector2(82, 115), _paint_vial)
	_label(b, "HP VIAL", Vector2(108, 10), Vector2(size.x - 114.0, 30), 24, StimPacks.stim_color_pale())
	_label(b, "FULL HP", Vector2(108, 42), Vector2(size.x - 114.0, 20), 14, Color(0.95, 0.92, 0.86))
	_label(b, "ALL %d STIM-PACKS" % StimPacks.stim_pack_max, Vector2(108, 60), Vector2(size.x - 114.0, 20), 14, Color(0.95, 0.92, 0.86))
	rec["stock_label"] = _label(b, "", Vector2(108, 80), Vector2(size.x - 114.0, 18), 12, Color(1.0, 0.82, 0.4))
	_price_tag(rec, Vector2(size.x - 96.0, size.y - 32.0))
	rec["title"] = "HP VIAL"
	rec["body"] = "One draught refills HP to maximum and restocks every HP Stim-Pack (%s key, %d carried)." % [StimPacks.stim_heal_key, StimPacks.stim_pack_max]

# ---------------------------------------------------------------- open / close

func open(player: Node) -> void:
	_player = player
	_open = true
	visible = true
	if _player != null and _player.has_method("set_controls_enabled"):
		_player.call("set_controls_enabled", false, false)
	TrainCarWobble.set_overlay_open(WOBBLE_ID, true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build()
	_refresh()
	_present()

## The shopkeeper lifts the tray into view, then the wares settle onto it one by one.
func _present() -> void:
	var rise := maxf(tray_rise_seconds, 0.01)
	_tray.position = TRAY_POS + Vector2(0.0, STAGE.y)
	_tray.rotation = deg_to_rad(-2.5)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_tray, "position", TRAY_POS, rise).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_tray, "rotation", 0.0, rise * 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_keeper.modulate.a = 0.0
	_keeper.position.y = 60.0
	tw.tween_property(_keeper, "modulate:a", 1.0, rise * 0.6)
	tw.tween_property(_keeper, "position:y", -6.0, rise).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_speech.modulate.a = 0.0
	tw.tween_property(_speech, "modulate:a", 1.0, 0.4).set_delay(rise)
	for i in _cards.size():
		var b: Button = _cards[i]["btn"]
		var target := b.modulate
		b.modulate = Color(target.r, target.g, target.b, 0.0)
		b.scale = Vector2(0.7, 0.7)
		var d := rise * 0.75 + i * maxf(card_pop_stagger, 0.0)
		tw.tween_property(b, "modulate", target, 0.18).set_delay(d)
		tw.tween_property(b, "scale", Vector2.ONE, 0.26).set_delay(d).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	TrainCarWobble.set_overlay_open(WOBBLE_ID, false)
	if _player != null and is_instance_valid(_player) and _player.has_method("set_controls_enabled"):
		_player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	closed.emit()

func _exit_tree() -> void:
	if _open:
		TrainCarWobble.set_overlay_open(WOBBLE_ID, false)

func _process(delta: float) -> void:
	if not _open:
		return
	_t += delta
	if _keeper != null:
		_keeper.queue_redraw()

# ---------------------------------------------------------------- state

func _refresh() -> void:
	_chips_label.text = "DATA CHIPS  %d" % DataChips.balance
	var stock: Dictionary = manager.call("merchant_stock")
	for rec in _cards:
		var b: Button = rec["btn"]
		var kind := str(rec["kind"])
		var price := int(manager.call("merchant_price", kind, int(rec["index"])))
		var sold := false
		if kind == "vial":
			var left := int(manager.call("hp_vials_left"))
			sold = left == 0
			(rec["stock_label"] as Label).text = "UNLIMITED STOCK" if left < 0 else ("%d LEFT" % left if left > 0 else "SOLD OUT")
		else:
			var list: Array = stock.get({"relic": "relics", "armor": "armors"}.get(kind, "weapons"), [])
			sold = int(rec["index"]) < list.size() and bool((list[int(rec["index"])] as Dictionary).get("sold", false))
		var pl: Label = rec["price"]
		pl.text = "FREE" if price <= 0 else str(price)
		pl.add_theme_font_size_override("font_size", 13 if price <= 0 else 18)
		pl.add_theme_color_override("font_color", price_color if DataChips.balance >= price else unaffordable_color)
		if sold and not b.disabled:
			_mark_sold(rec)

func _mark_sold(rec: Dictionary) -> void:
	var b: Button = rec["btn"]
	b.disabled = true
	b.mouse_default_cursor_shape = Control.CURSOR_ARROW
	b.modulate = Color(0.5, 0.5, 0.5, 1.0)
	for ch in b.get_children():
		(ch as CanvasItem).modulate.a = 0.35
	var stamp := _canvas(b, Vector2((b.size.x - 104.0) * 0.5, (b.size.y - 38.0) * 0.5), Vector2(104, 38), func(cc: Control) -> void:
		cc.draw_style_box(_flat(Color(0.25, 0.02, 0.02, 0.85), Color(1.0, 0.3, 0.25), 3, 6), Rect2(Vector2.ZERO, cc.size)))
	stamp.pivot_offset = stamp.size * 0.5
	stamp.rotation = deg_to_rad(-11.0)
	stamp.modulate = Color(2.0, 2.0, 2.0, 1.0)
	var l := _label(stamp, "SOLD", Vector2.ZERO, stamp.size, 24, Color(1.0, 0.42, 0.36), HORIZONTAL_ALIGNMENT_CENTER)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _hover(rec: Dictionary, on: bool) -> void:
	var b: Button = rec["btn"]
	if on:
		_detail_title.text = str(rec["title"])
		_detail_title.add_theme_color_override("font_color", (rec["accent"] as Color).lightened(0.35))
		_detail_body.text = str(rec["body"])
	elif _detail_title.text == str(rec["title"]):
		_detail_title.text = ""
		_detail_body.text = ""
	if b.disabled:
		return
	var base: Vector2 = rec["base"]
	create_tween().tween_property(b, "position", base + (Vector2(0, -6) if on else Vector2.ZERO), 0.1)

func _say(text: String, ok: bool) -> void:
	_msg_label.text = text
	_msg_label.add_theme_color_override("font_color", Color(0.5, 1.0, 0.6) if ok else unaffordable_color)
	_msg_label.modulate.a = 1.0
	if _msg_tween != null and _msg_tween.is_valid():
		_msg_tween.kill()
	_msg_tween = create_tween()
	_msg_tween.tween_interval(2.2)
	_msg_tween.tween_property(_msg_label, "modulate:a", 0.0, 0.5)

func _buy(rec: Dictionary) -> void:
	if not _open:
		return
	var b: Button = rec["btn"]
	if b.disabled:
		return
	var res: Dictionary = manager.call("buy_merchant", str(rec["kind"]), int(rec["index"]))
	var ok := bool(res.get("ok", false))
	if str(res.get("msg", "")) != "":
		_say(str(res["msg"]), ok)
	var base: Vector2 = rec["base"]
	var tw := create_tween()
	if ok:
		if play_purchase_sound:
			ShopSfx.play_cha_ching(self)
		# the ware is lifted off the tray
		tw.tween_property(b, "scale", Vector2(1.08, 1.08), 0.07)
		tw.tween_property(b, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var chips_tw := create_tween()
		chips_tw.tween_property(_chips_label, "modulate", Color(1.0, 0.5, 0.45), 0.06)
		chips_tw.tween_property(_chips_label, "modulate", Color.WHITE, 0.35)
	else:
		# refused: the card shakes and its price flashes
		for k in 4:
			tw.tween_property(b, "position", base + Vector2(7.0 if k % 2 == 0 else -7.0, 0.0), 0.04)
		tw.tween_property(b, "position", base, 0.04)
		var pl: Label = rec["price"]
		var ptw := create_tween()
		ptw.tween_property(pl, "modulate", Color(2.2, 0.5, 0.5), 0.05)
		ptw.tween_property(pl, "modulate", Color.WHITE, 0.4)
	_refresh()

func _unhandled_input(event: InputEvent) -> void:
	if not _open or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k := (event as InputEventKey).physical_keycode
	if k == KEY_ESCAPE:
		close()
	elif k == KEY_Q or k == KEY_W or k == KEY_E:
		var ai := [KEY_Q, KEY_W, KEY_E].find(k)
		for rec in _cards:
			if str(rec["kind"]) == "armor" and int(rec["index"]) == ai:
				_buy(rec)
	elif k == KEY_0 or k == KEY_KP_0:
		for rec in _cards:
			if str(rec["kind"]) == "vial":
				_buy(rec)
	elif k >= KEY_1 and k <= KEY_9:
		var want := k - KEY_1 + 1
		var relic_n := 0
		for rec in _cards:
			var kind := str(rec["kind"])
			if kind == "relic":
				relic_n += 1
				if want == relic_n and want <= 3:
					_buy(rec)
			elif kind == "weapon" and want == 4 + int(rec["index"]):
				_buy(rec)
	get_viewport().set_input_as_handled()
