extends CanvasLayer
## Vending machine screen, shared by the hub machine (vending_shop.gd, machine "hub") and the grenade machine in the Station
## Shop car (shop_car_1.gd, machine "grenade"). An all-black snack-machine front after the user's reference photo: lit glass
## bay with chrome spiral coils holding the products, slot codes and price tags on each shelf, a small green LED, keypad and
## card reader in the right column, and a black PUSH flap below where a bought product drops. Stock, prices and purchases
## live on ShopManager (groups "Vending Machine" and "Grenade Vending Machine"; vending_stock / buy_vending).
## Click a product, or type its code (row letter + column number, e.g. A1) on the keyboard or the keypad, to buy it.
## ESC / LEAVE closes. Unlocks the cursor and dampens the train wobble while open.

signal closed

const CheatState := preload("res://scripts/cheats.gd")
const DataChips := preload("res://scripts/data_chips.gd")
const ShopSfx := preload("res://scripts/shop_purchase_sfx.gd") # purchase sounds (user, Dec 16)
const ItemRarity := preload("res://scripts/item_rarity.gd")
const RelicDefs := preload("res://scripts/relics_poc/relic_defs.gd")
const CharacterRoster := preload("res://scripts/character_roster.gd")
const WeaponDrops := preload("res://scripts/weapon_drops.gd")
const FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf" # plain sign font in the shop (user, Dec 16), not the frosty one
const WOBBLE_ID := "shop_menu"
const STAGE := Vector2(1280.0, 720.0)
const ROW_LETTERS := "ABCDEFGH"

var manager: Node
## Play the purchase sound on a successful buy (vending clunk on the machines, cha-ching on the merchant tray + ammo crate).
var play_purchase_sound: bool = true
## Which ShopManager stock this machine sells: "hub" (totem, armor, weapon) or "grenade" (throwables).
var machine: String = "hub"
## Highest rarity the armor and weapons can roll (-1 = no cap). vending_shop.gd sets it from its max_rarity export.
var max_rarity: int = -1
## Name printed on the machine's header plate.
var title_text: String = "VENDING MACHINE"

# ---- tunables (set them before open(), or change the defaults here)
## Products per shelf row. 0 = automatic (2 per row up to 4 products, 3 per row above that).
var slots_per_row: int = 0
## Item box: share of the slot width it may take, border width and corner radius (px), background colour.
var item_box_width_ratio: float = 0.64
var item_box_border_px: int = 2
var item_box_radius_px: int = 5
var item_box_color: Color = Color(0.0, 0.0, 0.0)
## Forward-facing spring: number of turns going back into the shelf, how flat the rings look (0.2 = seen from the front and a little above),
## how much each turn shrinks with depth, and the wire thickness of the front turn (px).
var coil_turns: float = 3.5
var coil_flatness: float = 1.0 # 1.0 = round rings, axis straight out at the viewer
var coil_depth_shrink: float = 0.0 # 0 = every loop the same radius
## Uniform gap between loops (px, each deeper loop sits this much higher) and the largest ring radius as a share of the slot height.
var coil_spacing_px: float = 6.0
var coil_max_radius_ratio: float = 0.3
var coil_wire_px: float = 4.0
## Seconds a bought product takes to fall from its coil into the pickup flap.
var drop_seconds: float = 0.55
## Seconds the coil takes to turn once when it pushes a product out.
var coil_turn_seconds: float = 0.35
## Name the totems go by on the machine.
var totem_word: String = "TOTEM"
var cabinet_color: Color = Color(0.045, 0.047, 0.052)
var frame_color: Color = Color(0.16, 0.165, 0.18)
var steel_color: Color = Color(0.74, 0.76, 0.78)
## Colour of the lower front (the black panel around the PUSH flap).
var lower_color: Color = Color(0.055, 0.057, 0.063)
var led_color: Color = Color(0.3, 1.0, 0.45)
var accent_color: Color = Color(0.25, 0.95, 0.5)

const CAB := Rect2(300.0, 14.0, 680.0, 670.0)
const GLASS := Rect2(326.0, 40.0, 478.0, 474.0)
const PANEL := Rect2(818.0, 40.0, 140.0, 474.0)
const FLAP := Rect2(356.0, 566.0, 400.0, 82.0)

var _player: Node
var _open: bool = false
var _font: Font
var _stage: Control
var _led_top: Label
var _led_bottom: Label
var _info_title: Label
var _info_kind: Label
var _info_body: Label
var _info_price: Label
var _flap_glow: Control
var _slots: Array[Dictionary] = []
var _code: String = ""
var _busy: bool = false
var _led_tween: Tween
var _icon_cache: Dictionary = {}

func _ready() -> void:
	layer = 40
	visible = false
	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.015, 0.025, 0.82)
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

func _label(parent: Node, text: String, pos: Vector2, size: Vector2, font_size: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, wrap: bool = false, outline: int = 4) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_constant_override("line_spacing", -2)
	if _font != null:
		l.add_theme_font_override("font", _font)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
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
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(painter.bind(c))
	parent.add_child(c)
	c.position = pos
	c.size = size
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

func _vgrad(c: Control, r: Rect2, top: Color, bottom: Color, bands: int = 24) -> void:
	var h := r.size.y / bands
	for i in bands:
		c.draw_rect(Rect2(r.position.x, r.position.y + i * h, r.size.x, h + 1.0), top.lerp(bottom, float(i) / float(bands - 1)))

# ---------------------------------------------------------------- painters

## Cabinet, glass interior, shelves, right control column, silver lower panel, feet.
func _paint_cabinet(c: Control) -> void:
	# feet + floor shadow
	for fx in [CAB.position.x + 26.0, CAB.end.x - 70.0]:
		c.draw_style_box(_flat(Color(0.03, 0.03, 0.035), Color(0.12, 0.12, 0.13), 1, 4), Rect2(fx, CAB.end.y - 6.0, 44.0, 30.0))
	c.draw_rect(Rect2(CAB.position.x - 20.0, CAB.end.y + 22.0, CAB.size.x + 40.0, 6.0), Color(0, 0, 0, 0.35))
	# body shell
	c.draw_style_box(_flat(cabinet_color, frame_color, 3, 14, 30.0, Color(0, 0, 0, 0.7)), CAB)
	# brushed side highlights
	c.draw_rect(Rect2(CAB.position.x + 4.0, CAB.position.y + 14.0, 6.0, CAB.size.y - 28.0), Color(1, 1, 1, 0.05))
	c.draw_rect(Rect2(CAB.end.x - 10.0, CAB.position.y + 14.0, 6.0, CAB.size.y - 28.0), Color(1, 1, 1, 0.03))
	# glass window: inner bay with back light
	var bay := GLASS
	c.draw_style_box(_flat(Color(0.02, 0.02, 0.025), Color(0.02, 0.02, 0.025), 0, 6), bay.grow(10.0))
	_vgrad(c, bay, Color(0.16, 0.18, 0.2), Color(0.05, 0.055, 0.065), 30)
	# back wall ribs
	var x := bay.position.x + 18.0
	while x < bay.end.x:
		c.draw_line(Vector2(x, bay.position.y), Vector2(x, bay.end.y), Color(1, 1, 1, 0.025), 2.0)
		x += 26.0
	# fluorescent tube at the top of the bay
	c.draw_rect(Rect2(bay.position.x + 8.0, bay.position.y + 4.0, bay.size.x - 16.0, 7.0), Color(0.86, 0.96, 1.0))
	for k in 6:
		c.draw_rect(Rect2(bay.position.x + 8.0, bay.position.y + 11.0 + k * 5.0, bay.size.x - 16.0, 5.0), Color(0.75, 0.9, 1.0, 0.09 - k * 0.014))
	# side rails
	c.draw_rect(Rect2(bay.position.x, bay.position.y, 8.0, bay.size.y), Color(0.12, 0.12, 0.14))
	c.draw_rect(Rect2(bay.end.x - 8.0, bay.position.y, 8.0, bay.size.y), Color(0.12, 0.12, 0.14))
	# window frame
	c.draw_rect(bay.grow(10.0), frame_color.darkened(0.2), false, 3.0)
	c.draw_rect(bay.grow(6.0), Color(0, 0, 0, 0.8), false, 3.0)
	# right control column
	c.draw_style_box(_flat(Color(0.045, 0.048, 0.055), frame_color, 2, 10), PANEL.grow(6.0))
	c.draw_rect(Rect2(PANEL.position.x + 4.0, PANEL.position.y + 238.0, PANEL.size.x - 8.0, 3.0), accent_color)
	c.draw_rect(Rect2(PANEL.position.x + 4.0, PANEL.position.y + 241.0, PANEL.size.x - 8.0, 6.0), Color(accent_color.r, accent_color.g, accent_color.b, 0.18))
	# key lock on the door seam, like the photo
	c.draw_style_box(_flat(Color(0.55, 0.57, 0.6), Color(0.8, 0.82, 0.85), 1, 3), Rect2(PANEL.position.x + 54.0, PANEL.end.y + 16.0, 30.0, 34.0))
	c.draw_circle(Vector2(PANEL.position.x + 69.0, PANEL.end.y + 33.0), 6.0, Color(0.25, 0.26, 0.28))
	# card reader slot
	var cr := Rect2(PANEL.position.x + 30.0, PANEL.position.y + 150.0, 80.0, 64.0)
	c.draw_style_box(_flat(Color(0.12, 0.13, 0.15), Color(0.3, 0.32, 0.35), 2, 6), cr)
	c.draw_style_box(_flat(Color(0.1, 0.35, 0.6), Color(0.5, 0.8, 1.0), 1, 3), Rect2(cr.position + Vector2(12, 10), Vector2(56, 26)))
	c.draw_line(cr.position + Vector2(18, 30), cr.position + Vector2(62, 30), Color(1, 1, 1, 0.4), 1.0)
	c.draw_rect(Rect2(cr.position + Vector2(10, 46), Vector2(60, 5)), Color(0.0, 0.0, 0.0))
	c.draw_circle(cr.position + Vector2(70, 56), 3.0, accent_color)
	# coin return (bottom of the column)
	var coin := Rect2(PANEL.position.x + 38.0, PANEL.position.y + 420.0, 64.0, 40.0)
	c.draw_style_box(_flat(Color(0.03, 0.03, 0.035), Color(0.3, 0.32, 0.35), 2, 6), coin)
	c.draw_rect(Rect2(coin.position + Vector2(26, 8), Vector2(12, 4)), Color(0.55, 0.56, 0.58))
	# black lower front: a ledge under the glass, the recessed PUSH flap, a seam to the base
	var low := Rect2(CAB.position.x + 12.0, GLASS.end.y + 24.0, CAB.size.x - 24.0, CAB.end.y - GLASS.end.y - 38.0)
	_vgrad(c, low, lower_color.lightened(0.05), lower_color.darkened(0.3), 20)
	c.draw_rect(low, frame_color, false, 2.0)
	c.draw_rect(Rect2(low.position.x, low.position.y, low.size.x, 4.0), Color(0.12, 0.125, 0.14))
	c.draw_rect(Rect2(low.position.x + 2.0, low.position.y + 4.0, low.size.x - 4.0, 2.0), Color(1, 1, 1, 0.06))
	c.draw_line(Vector2(low.position.x + 6.0, FLAP.end.y + 18.0), Vector2(low.end.x - 6.0, FLAP.end.y + 18.0), Color(0, 0, 0, 0.8), 2.0)
	c.draw_line(Vector2(low.position.x + 6.0, FLAP.end.y + 20.0), Vector2(low.end.x - 6.0, FLAP.end.y + 20.0), Color(1, 1, 1, 0.04), 1.0)
	# pickup flap: dark recess with a hinged black flap and side ribs
	c.draw_style_box(_flat(Color(0.01, 0.01, 0.012), Color(0.0, 0.0, 0.0), 0, 6), FLAP.grow(6.0))
	_vgrad(c, FLAP, Color(0.13, 0.135, 0.15), Color(0.06, 0.062, 0.07), 12)
	c.draw_rect(FLAP, Color(0.2, 0.21, 0.23), false, 2.0)
	c.draw_rect(Rect2(FLAP.position + Vector2(2, 2), Vector2(FLAP.size.x - 4.0, 3.0)), Color(1, 1, 1, 0.08))
	for rx in [FLAP.position.x + 54.0, FLAP.end.x - 54.0]:
		c.draw_line(Vector2(rx, FLAP.position.y + 4.0), Vector2(rx, FLAP.end.y - 4.0), Color(0, 0, 0, 0.6), 2.0)
		c.draw_line(Vector2(rx + 2.0, FLAP.position.y + 4.0), Vector2(rx + 2.0, FLAP.end.y - 4.0), Color(1, 1, 1, 0.05), 1.0)
	# small black service door with a key lock beside the flap
	var door := Rect2(FLAP.end.x + 76.0, FLAP.position.y + 6.0, 74.0, 56.0)
	c.draw_style_box(_flat(Color(0.08, 0.082, 0.09), frame_color.lightened(0.1), 2, 6), door)
	c.draw_style_box(_flat(Color(0.5, 0.52, 0.55), Color(0.75, 0.77, 0.8), 1, 3), Rect2(door.position + Vector2(24, 16), Vector2(26, 24)))
	c.draw_rect(Rect2(door.position + Vector2(33, 22), Vector2(8, 12)), Color(0.15, 0.15, 0.17))

## Header plate above the window.
func _paint_header(c: Control) -> void:
	c.draw_style_box(_flat(Color(0.03, 0.03, 0.035), accent_color.darkened(0.3), 1, 6), Rect2(Vector2.ZERO, c.size))
	c.draw_rect(Rect2(6, c.size.y - 4, c.size.x - 12, 2), Color(accent_color.r, accent_color.g, accent_color.b, 0.7))

## Shelf strip with the slot's code and price label (drawn under the coil).
func _paint_shelf(c: Control) -> void:
	c.draw_rect(Rect2(0, 0, c.size.x, 8), Color(0.32, 0.33, 0.36))
	c.draw_rect(Rect2(0, 0, c.size.x, 2), Color(0.6, 0.62, 0.65))
	c.draw_rect(Rect2(0, 8, c.size.x, c.size.y - 8), Color(0.1, 0.1, 0.11))

## Spring facing the viewer (its axis runs back into the shelf). part 0 = the turns behind the item box, 1 = the front
## half-turn that crosses in front of it, so the item sits between the coils. slot keys: coil_c (front ring centre), coil_rx.
func _paint_coil(c: Control, slot: Dictionary, part: int) -> void:
	var turns := maxf(coil_turns, 1.0)
	var rx: float = slot.get("coil_rx", c.size.x * 0.4)
	var ry := rx * clampf(coil_flatness, 0.05, 1.0)
	var c0: Vector2 = slot.get("coil_c", c.size * 0.5)
	var phase: float = slot.get("phase", 0.0)
	var steps := int(turns * 56.0)
	var prev := Vector2.ZERO
	var first := Vector2.ZERO
	# drawn back to front so nearer turns overlap the deeper ones
	for n in steps + 1:
		var i := steps - n
		var a := float(i) / steps * turns * TAU
		var z := a / TAU # depth in turns
		var sc := 1.0 / (1.0 + coil_depth_shrink * z)
		var ctr := c0 + Vector2(0.0, -z * coil_spacing_px)
		var ang := a + phase
		var p := ctr + Vector2(-cos(ang) * rx, sin(ang) * ry) * sc
		var front := z < 0.5
		if n > 0 and ((part == 1) == front):
			var shade := lerpf(1.0, 0.3, clampf(z / turns, 0.0, 1.0)) * (0.8 + 0.2 * sin(ang))
			var wdt := maxf(coil_wire_px * sc, 1.2)
			c.draw_line(prev, p, Color(0.0, 0.0, 0.0, 0.35), wdt + 2.0, true)
			c.draw_line(prev, p, Color(steel_color.r * shade, steel_color.g * shade, steel_color.b * shade), wdt, true)
			c.draw_line(prev + Vector2(0, -wdt * 0.28), p + Vector2(0, -wdt * 0.28), Color(1, 1, 1, 0.35 * shade), maxf(wdt * 0.28, 0.8), true)
		prev = p
		first = p
	if part == 1: # the wire's cut end at the front
		c.draw_circle(first, coil_wire_px * 0.62, steel_color.lightened(0.15))

## Glass reflections over the whole window.
func _paint_glass(c: Control) -> void:
	var w := c.size.x
	var h := c.size.y
	c.draw_colored_polygon(PackedVector2Array([Vector2(w * 0.08, 0), Vector2(w * 0.2, 0), Vector2(w * 0.02, h * 0.42), Vector2(0, h * 0.42), Vector2(0, h * 0.22)]), Color(1, 1, 1, 0.06))
	c.draw_colored_polygon(PackedVector2Array([Vector2(w * 0.26, 0), Vector2(w * 0.3, 0), Vector2(w * 0.04, h * 0.6), Vector2(0, h * 0.6), Vector2(0, h * 0.58)]), Color(1, 1, 1, 0.05))
	c.draw_colored_polygon(PackedVector2Array([Vector2(w, h * 0.55), Vector2(w, h * 0.68), Vector2(w * 0.7, h), Vector2(w * 0.58, h)]), Color(1, 1, 1, 0.035))
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.6, 0.85, 1.0, 0.025))

## LED readout well.
func _paint_led(c: Control) -> void:
	c.draw_style_box(_flat(Color(0.01, 0.04, 0.02), Color(0.25, 0.27, 0.3), 2, 5), Rect2(Vector2.ZERO, c.size))
	for y in range(4, int(c.size.y) - 2, 3):
		c.draw_line(Vector2(4, y), Vector2(c.size.x - 4, y), Color(0, 0, 0, 0.25), 1.0)
	c.draw_rect(Rect2(4, 4, c.size.x - 8, c.size.y - 8), Color(led_color.r, led_color.g, led_color.b, 0.04))

## Data Chip glyph.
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

## Soft coloured backlight behind a product.
func _paint_glow(c: Control, col: Color) -> void:
	var ctr := c.size * 0.5
	var r := minf(c.size.x, c.size.y) * 0.5
	for k in 6:
		c.draw_circle(ctr, r * (1.0 - k * 0.15), Color(col.r, col.g, col.b, 0.035 + k * 0.012))

## Pickup flap glow after a drop.
func _paint_flap_glow(c: Control) -> void:
	c.draw_style_box(_flat(Color(accent_color.r, accent_color.g, accent_color.b, 0.12), accent_color, 3, 8), Rect2(Vector2.ZERO, c.size))

# ---------------------------------------------------------------- textures

## Icon for a product. Photo icons on a white card (the Laser Light Blade .jpg) get the white keyed out.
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

## Display data for a stock entry: name, kind line, details, accent, icon.
func _describe(e: Dictionary) -> Dictionary:
	var kind := str(e.get("kind", ""))
	if kind == "relic":
		var id := str(e.get("id", ""))
		var def := RelicDefs.get_def(id)
		return {"name": CheatState.display_name(str(def.get("name", id))).to_upper(), "kind": "%s // %s" % [totem_word, str(def.get("tag", ""))],
			"body": "%s Goes straight into your %s slots." % [str(def.get("desc", "")), totem_word.capitalize()],
			"accent": def.get("color", accent_color), "icon": RelicDefs.icon(id)}
	if kind == "throwable_roll": # rarity unknown until bought
		var ti: Dictionary = e.get("item", {})
		var unknown := str(manager.get("vending_rarity_label_unknown"))
		var cap := int(WeaponDrops.throwable_stack_max.get(str(e.get("id", "")), 1))
		var el := str(e.get("element", ""))
		return {"name": CheatState.display_name(str(ti.get("name", "THROWABLE"))).to_upper(),
			"kind": "%s // THROWABLE // %s" % [unknown, el.to_upper() if el != "" else "NO ELEMENT"],
			"body": "%s\nRarity rolls when you buy it. Stacks up to %d; buy again until your stack is full." % [str(ti.get("description", "")), cap],
			"accent": Color(0.86, 0.88, 0.95), "icon": _item_icon(str(ti.get("icon_path", "")))}
	var item: Dictionary = e.get("item", {})
	var tier := int(item.get("rarity", 0))
	var parts: PackedStringArray = PackedStringArray()
	var stats: Dictionary = item.get("stats", {}) if item.get("stats", {}) is Dictionary else {}
	for k in stats:
		parts.append(ItemRarity.describe_stat(str(k), float(stats[k])))
	var kind_line := "%s // %s" % [ItemRarity.name_of(tier).to_upper(), ("%s ARMOR" % str(item.get("slot", "")).to_upper()) if kind == "armor" else (("THROWABLE // " if kind.begins_with("throwable") else "WEAPON // ") + (str(item.get("element", "")).to_upper() if str(item.get("element", "")) != "" else "NO ELEMENT"))]
	return {"name": CheatState.display_name(str(item.get("name", kind))).to_upper(), "kind": kind_line,
		"body": "%s%s" % [str(item.get("description", "")), ("\n" + "\n".join(parts)) if not parts.is_empty() else ""],
		"accent": ItemRarity.color_of(tier), "icon": _item_icon(str(item.get("icon_path", "")))}

# ---------------------------------------------------------------- layout

func _clear_stage() -> void:
	for ch in _stage.get_children():
		_stage.remove_child(ch)
		ch.queue_free()
	_slots.clear()

func _build() -> void:
	_clear_stage()
	var stock: Array = manager.call("vending_stock", max_rarity, machine)
	_canvas(_stage, Vector2.ZERO, STAGE, _paint_cabinet)
	# header plate over the window
	var hdr := _canvas(_stage, Vector2(GLASS.position.x + 60.0, 18.0), Vector2(GLASS.size.x - 120.0, 22.0), _paint_header)
	_label(hdr, CheatState.display_name(title_text), Vector2.ZERO, hdr.size, 15, accent_color.lightened(0.4), HORIZONTAL_ALIGNMENT_CENTER, false, 2)
	# shelves
	var cols := slots_per_row if slots_per_row > 0 else (2 if stock.size() <= 4 else 3)
	var rows := maxi(int(ceil(float(stock.size()) / cols)), 1)
	var inner := Rect2(GLASS.position + Vector2(14, 44), GLASS.size - Vector2(28, 52))
	var row_h := inner.size.y / rows
	var col_w := inner.size.x / cols
	for r in rows:
		var shelf_y := inner.position.y + (r + 1) * row_h - 30.0
		_canvas(_stage, Vector2(GLASS.position.x + 8.0, shelf_y), Vector2(GLASS.size.x - 16.0, 30.0), _paint_shelf)
	for i in stock.size():
		var r := i / cols
		var col := i % cols
		var cell := Rect2(inner.position.x + col * col_w, inner.position.y + r * row_h, col_w, row_h)
		_build_slot(cell, i, stock[i] as Dictionary, "%s%d" % [ROW_LETTERS[r % ROW_LETTERS.length()], col + 1])
	_canvas(_stage, GLASS.position, GLASS.size, _paint_glass)
	# control column: LED, keypad
	_canvas(_stage, PANEL.position + Vector2(8, 10), Vector2(PANEL.size.x - 16.0, 60.0), _paint_led)
	_led_top = _label(_stage, "", PANEL.position + Vector2(14, 14), Vector2(PANEL.size.x - 28.0, 24.0), 15, led_color, HORIZONTAL_ALIGNMENT_CENTER, false, 0)
	_led_bottom = _label(_stage, "", PANEL.position + Vector2(14, 40), Vector2(PANEL.size.x - 28.0, 24.0), 13, led_color.darkened(0.15), HORIZONTAL_ALIGNMENT_CENTER, false, 0)
	_canvas(_stage, PANEL.position + Vector2(22, 82), Vector2(22, 22), _paint_chip)
	_label(_stage, "CHIPS ONLY", PANEL.position + Vector2(46, 82), Vector2(90, 22), 11, Color(0.75, 0.78, 0.8), HORIZONTAL_ALIGNMENT_LEFT, false, 0)
	_label(_stage, "INSERT CARD", PANEL.position + Vector2(10, 118), Vector2(PANEL.size.x - 20.0, 22), 11, Color(0.6, 0.64, 0.68), HORIZONTAL_ALIGNMENT_CENTER, false, 0)
	_build_keypad(rows, cols)
	# pickup flap label + glow
	var push := _label(_stage, "PUSH", FLAP.position + Vector2(0, 24), Vector2(FLAP.size.x, 44), 30, Color(0.2, 0.205, 0.22), HORIZONTAL_ALIGNMENT_CENTER, false, 2)
	push.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	_flap_glow = _canvas(_stage, FLAP.position, FLAP.size, _paint_flap_glow)
	_flap_glow.modulate.a = 0.0
	# left info card
	var info := _canvas(_stage, Vector2(24, 384), Vector2(254, 324), func(cc: Control) -> void:
		cc.draw_style_box(_flat(Color(0.04, 0.045, 0.055, 0.94), frame_color.lightened(0.1), 2, 10), Rect2(Vector2.ZERO, cc.size))
		cc.draw_rect(Rect2(12, 34, cc.size.x - 24, 2), Color(accent_color.r, accent_color.g, accent_color.b, 0.6)))
	_label(info, "SELECTION", Vector2(12, 8), Vector2(230, 24), 15, accent_color.lightened(0.3))
	_info_title = _label(info, "", Vector2(12, 44), Vector2(230, 44), 17, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_info_kind = _label(info, "", Vector2(12, 92), Vector2(230, 34), 12, Color(0.8, 0.82, 0.86), HORIZONTAL_ALIGNMENT_LEFT, true)
	_info_body = _label(info, "", Vector2(12, 130), Vector2(230, 156), 12, Color(0.86, 0.85, 0.8), HORIZONTAL_ALIGNMENT_LEFT, true)
	_info_price = _label(info, "", Vector2(12, 292), Vector2(230, 28), 18, Color(1.0, 0.88, 0.5))
	_show_info(null)
	# leave
	var leave := Button.new()
	leave.text = "LEAVE  [ESC]"
	leave.focus_mode = Control.FOCUS_NONE
	leave.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	leave.add_theme_font_size_override("font_size", 17)
	leave.add_theme_color_override("font_color", Color(0.85, 1.0, 0.9))
	leave.add_theme_color_override("font_hover_color", Color.WHITE)
	if _font != null:
		leave.add_theme_font_override("font", _font)
	leave.add_theme_stylebox_override("normal", _flat(Color(0.05, 0.07, 0.06), accent_color.darkened(0.3), 2, 9))
	leave.add_theme_stylebox_override("hover", _flat(Color(0.08, 0.14, 0.1), accent_color, 2, 9))
	leave.add_theme_stylebox_override("pressed", _flat(Color(0.02, 0.04, 0.03), accent_color, 2, 9))
	leave.pressed.connect(close)
	_stage.add_child(leave)
	leave.position = Vector2(1014, 620)
	leave.size = Vector2(180, 40)
	_label(_stage, "CLICK A PRODUCT OR ENTER ITS CODE", Vector2(1000, 580), Vector2(210, 34), 11, Color(0.6, 0.64, 0.68), HORIZONTAL_ALIGNMENT_CENTER, true, 0)

func _build_slot(cell: Rect2, index: int, e: Dictionary, code: String) -> void:
	var d := _describe(e)
	var accent: Color = d["accent"]
	var slot := {"index": index, "code": code, "entry": e, "accent": accent, "phase": 0.0, "desc": d}
	# forward-facing spring on the shelf, the item box standing between its first and second turn
	var rx := minf(minf(cell.size.x * 0.45, 96.0), cell.size.y * coil_max_radius_ratio)
	var ry := rx * clampf(coil_flatness, 0.05, 1.0)
	var ring_c := Vector2(cell.position.x + cell.size.x * 0.5, cell.end.y - 31.0 - ry)
	var box_h := maxf((ring_c.y + ry * 0.3) - (cell.position.y + 4.0), 24.0)
	var box_w := minf(minf(cell.size.x * item_box_width_ratio, box_h * 1.05), rx * 2.0 - 26.0)
	var box := Rect2(ring_c.x - box_w * 0.5, ring_c.y + ry * 0.3 - box_h, box_w, box_h)
	slot["coil_c"] = ring_c - cell.position
	slot["coil_rx"] = rx
	var back := _canvas(_stage, cell.position, cell.size, _paint_coil.bind(slot, 0))
	var card := _canvas(_stage, box.position, box.size, func(cc: Control) -> void:
		cc.draw_style_box(_flat(item_box_color, accent, item_box_border_px, item_box_radius_px, 6.0, Color(0, 0, 0, 0.6)), Rect2(Vector2.ZERO, cc.size))
		cc.draw_rect(Rect2(item_box_border_px, item_box_border_px, cc.size.x - item_box_border_px * 2.0, 2.0), Color(accent.r, accent.g, accent.b, 0.35)))
	var pad := float(item_box_border_px) + 3.0
	var ipos := box.position + Vector2(pad, pad + 10.0)
	var isize := box.size - Vector2(pad * 2.0, pad * 2.0 + 10.0)
	var glow := _canvas(_stage, ipos, isize, _paint_glow.bind(accent))
	var tr := TextureRect.new()
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = d["icon"]
	_stage.add_child(tr)
	tr.position = ipos
	tr.size = isize
	tr.pivot_offset = tr.size * 0.5
	var front := _canvas(_stage, cell.position, cell.size, _paint_coil.bind(slot, 1))
	# price strip on the shelf edge
	var strip := _canvas(_stage, Vector2(cell.position.x + cell.size.x * 0.5 - 70.0, cell.end.y - 27.0), Vector2(140, 22), func(cc: Control) -> void:
		cc.draw_style_box(_flat(Color(0.96, 0.96, 0.94), Color(0.5, 0.5, 0.5), 1, 2), Rect2(Vector2.ZERO, cc.size))
		cc.draw_rect(Rect2(0, 0, 38, cc.size.y), Color(0.08, 0.08, 0.09)))
	_label(strip, code, Vector2(0, 0), Vector2(38, 22), 14, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER, false, 0)
	_canvas(strip, Vector2(44, 3), Vector2(16, 16), _paint_chip)
	var price := _label(strip, "", Vector2(62, 0), Vector2(74, 22), 15, Color(0.08, 0.08, 0.09), HORIZONTAL_ALIGNMENT_LEFT, false, 0)
	# rarity / kind tab under the product name
	var tab := _label(_stage, str(d["kind"]).get_slice(" // ", 0), box.position + Vector2(2.0, 2.0), Vector2(box.size.x - 4.0, 14.0), 10, accent.lightened(0.3), HORIZONTAL_ALIGNMENT_CENTER, false, 3)
	# hit area
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("pressed", empty)
	b.add_theme_stylebox_override("disabled", empty)
	b.add_theme_stylebox_override("focus", empty)
	b.add_theme_stylebox_override("hover", _flat(Color(accent.r, accent.g, accent.b, 0.07), Color(accent.r, accent.g, accent.b, 0.7), 2, 8))
	_stage.add_child(b)
	b.position = cell.position + Vector2(4, 0)
	b.size = cell.size - Vector2(8, 2)
	b.pressed.connect(_vend.bind(index))
	b.mouse_entered.connect(_hover.bind(index, true))
	b.mouse_exited.connect(_hover.bind(index, false))
	slot.merge({"btn": b, "icon": tr, "glow": glow, "card": card, "back": back, "front": front, "price": price, "tab": tab})
	_slots.append(slot)

func _build_keypad(rows: int, cols: int) -> void:
	var keys: Array[String] = []
	for r in mini(rows, 3):
		keys.append(ROW_LETTERS[r])
	while keys.size() < 3:
		keys.append("")
	for c in mini(cols, 3):
		keys.append(str(c + 1))
	while keys.size() < 6:
		keys.append("")
	keys.append("CLR")
	keys.append("0")
	keys.append("OK")
	var origin := PANEL.position + Vector2(14, 262)
	for i in keys.size():
		var k := keys[i]
		var b := Button.new()
		b.text = k
		b.focus_mode = Control.FOCUS_NONE
		b.disabled = k == "" or k == "0"
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_font_size_override("font_size", 12 if k.length() > 1 else 16)
		b.add_theme_color_override("font_color", Color(0.9, 0.92, 0.95))
		b.add_theme_color_override("font_disabled_color", Color(0.4, 0.42, 0.45))
		if _font != null:
			b.add_theme_font_override("font", _font)
		b.add_theme_stylebox_override("normal", _flat(Color(0.16, 0.17, 0.19), Color(0.36, 0.38, 0.42), 1, 5, 2.0, Color(0, 0, 0, 0.6)))
		b.add_theme_stylebox_override("hover", _flat(Color(0.22, 0.24, 0.27), accent_color, 1, 5))
		b.add_theme_stylebox_override("pressed", _flat(Color(0.08, 0.09, 0.1), accent_color, 1, 5))
		b.add_theme_stylebox_override("disabled", _flat(Color(0.1, 0.105, 0.115), Color(0.2, 0.21, 0.23), 1, 5))
		b.pressed.connect(_key.bind(k))
		_stage.add_child(b)
		b.position = origin + Vector2((i % 3) * 38.0, (i / 3) * 34.0)
		b.size = Vector2(34, 30)

# ---------------------------------------------------------------- open / close

func open(player: Node) -> void:
	_player = player
	_open = true
	visible = true
	_busy = false
	_code = ""
	if _player != null and _player.has_method("set_controls_enabled"):
		_player.call("set_controls_enabled", false, false)
	TrainCarWobble.set_overlay_open(WOBBLE_ID, true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build()
	_refresh()
	_led_idle()
	# the machine slides up into view
	_stage.position.y = 40.0
	_stage.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_stage, "position:y", 0.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_stage, "modulate:a", 1.0, 0.2)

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

# ---------------------------------------------------------------- state

func _price_of(slot: Dictionary) -> int:
	return int(manager.call("vending_price", str((slot["entry"] as Dictionary).get("kind", ""))))

func _refresh() -> void:
	for slot in _slots:
		var e: Dictionary = slot["entry"]
		var pl: Label = slot["price"]
		var p := _price_of(slot)
		if bool(e.get("sold", false)):
			pl.text = "SOLD OUT"
			pl.add_theme_font_size_override("font_size", 11)
			pl.add_theme_color_override("font_color", Color(0.75, 0.1, 0.1))
			(slot["icon"] as CanvasItem).visible = false
			(slot["glow"] as CanvasItem).visible = false
			(slot["tab"] as CanvasItem).visible = false
			(slot["btn"] as Button).disabled = true
			(slot["btn"] as Button).mouse_default_cursor_shape = Control.CURSOR_ARROW
		elif str(e.get("kind", "")) == "throwable_roll" and bool(manager.call("throwable_stack_full", str(e.get("id", "")))):
			pl.text = "STACK FULL"
			pl.add_theme_font_size_override("font_size", 11)
			pl.add_theme_color_override("font_color", Color(0.75, 0.55, 0.1))
		else:
			pl.text = "FREE" if p <= 0 else str(p)
			pl.add_theme_color_override("font_color", Color(0.08, 0.08, 0.09) if DataChips.balance >= p else Color(0.8, 0.1, 0.1))
			if (str(e.get("kind", "")) == "throwable_roll" or CheatState.unlimited_shop()) and not _busy: # repeat-buy slot (Unlimited Shop cheat: every slot): the product is back on the coil
				(slot["icon"] as CanvasItem).visible = true
				(slot["glow"] as CanvasItem).visible = true

func _led(top: String, bottom: String, hold: float = 0.0) -> void:
	_led_top.text = top
	_led_bottom.text = bottom
	if _led_tween != null and _led_tween.is_valid():
		_led_tween.kill()
	if hold > 0.0:
		_led_tween = create_tween()
		_led_tween.tween_interval(hold)
		_led_tween.tween_callback(_led_idle)

func _led_idle() -> void:
	if _code != "":
		_led("CODE %s_" % _code, "CHIPS %d" % DataChips.balance)
	else:
		_led("SELECT", "CHIPS %d" % DataChips.balance)

func _show_info(slot: Variant) -> void:
	if slot == null:
		_info_title.text = "-"
		_info_kind.text = "Point at a product to read its label."
		_info_body.text = ""
		_info_price.text = ""
		return
	var d: Dictionary = (slot as Dictionary)["desc"]
	_info_title.text = str(d["name"])
	_info_title.add_theme_color_override("font_color", (d["accent"] as Color).lightened(0.35))
	_info_kind.text = "%s  //  %s" % [str((slot as Dictionary)["code"]), str(d["kind"])]
	_info_body.text = str(d["body"])
	var p := _price_of(slot as Dictionary)
	_info_price.text = "SOLD OUT" if bool(((slot as Dictionary)["entry"] as Dictionary).get("sold", false)) else ("FREE" if p <= 0 else "%d DATA CHIPS" % p)

func _hover(index: int, on: bool) -> void:
	if index < 0 or index >= _slots.size():
		return
	_show_info(_slots[index] if on else null)
	var tr: TextureRect = _slots[index]["icon"]
	if tr.visible and not _busy:
		create_tween().tween_property(tr, "scale", Vector2(1.06, 1.06) if on else Vector2.ONE, 0.1)

func _key(k: String) -> void:
	if not _open or _busy:
		return
	match k:
		"CLR":
			_code = ""
			_led_idle()
		"OK":
			_try_code()
		_:
			if ROW_LETTERS.contains(k):
				_code = k
			elif _code.length() == 1:
				_code += k
				_try_code()
				return
			_led_idle()

func _try_code() -> void:
	for slot in _slots:
		if str(slot["code"]) == _code:
			_code = ""
			_vend(int(slot["index"]))
			return
	_led("INVALID", "CODE %s" % _code, 1.2)
	_code = ""

func _vend(index: int) -> void:
	if not _open or _busy or index < 0 or index >= _slots.size():
		return
	var slot: Dictionary = _slots[index]
	var res: Dictionary = manager.call("buy_vending", index, machine)
	var ok := bool(res.get("ok", false))
	if not ok:
		_led(str(res.get("msg", "ERROR")), "CHIPS %d" % DataChips.balance, 1.6)
		var pl: Label = slot["price"]
		var tw := create_tween()
		tw.tween_property(pl, "modulate", Color(2.0, 0.4, 0.4), 0.06)
		tw.tween_property(pl, "modulate", Color.WHITE, 0.4)
		_refresh()
		return
	_busy = true
	if play_purchase_sound:
		ShopSfx.play_vend(self, coil_turn_seconds, drop_seconds)
	_led("VENDING", str(slot["code"]))
	# the coil turns once, then the product tips forward and drops into the flap
	var tr: TextureRect = slot["icon"]
	var fall := tr.duplicate() as TextureRect
	_stage.add_child(fall)
	fall.position = tr.position
	fall.size = tr.size
	fall.pivot_offset = tr.size * 0.5
	(slot["glow"] as CanvasItem).visible = false
	tr.visible = false
	var turn := maxf(coil_turn_seconds, 0.01)
	var coil_tw := create_tween()
	coil_tw.tween_method(func(v: float) -> void:
		slot["phase"] = v
		(slot["back"] as CanvasItem).queue_redraw()
		(slot["front"] as CanvasItem).queue_redraw(), 0.0, TAU, turn)
	var land := Vector2(FLAP.position.x + FLAP.size.x * 0.5 - fall.size.x * 0.3, FLAP.position.y + 6.0)
	var tw := create_tween()
	tw.tween_property(fall, "position:y", fall.position.y + 12.0, turn).set_trans(Tween.TRANS_SINE)
	tw.set_parallel(true)
	tw.chain().tween_property(fall, "position", land, maxf(drop_seconds, 0.05)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(fall, "rotation", deg_to_rad(28.0), maxf(drop_seconds, 0.05))
	tw.tween_property(fall, "scale", Vector2(0.6, 0.6), maxf(drop_seconds, 0.05))
	tw.chain().tween_callback(func() -> void:
		fall.queue_free()
		var g := create_tween()
		g.tween_property(_flap_glow, "modulate:a", 1.0, 0.08)
		g.tween_property(_flap_glow, "modulate:a", 0.0, 0.9)
		_led("THANK YOU", "TAKE YOUR ITEM", 2.0)
		_busy = false
		_refresh())
	_refresh()
	tr.visible = false

func _unhandled_input(event: InputEvent) -> void:
	if not _open or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var ke := event as InputEventKey
	var k := ke.physical_keycode
	if k == KEY_ESCAPE:
		close()
	elif k == KEY_ENTER or k == KEY_KP_ENTER:
		_key("OK")
	elif k == KEY_BACKSPACE:
		_key("CLR")
	elif k >= KEY_A and k <= KEY_Z:
		var ch := char(k)
		if ROW_LETTERS.contains(ch):
			_key(ch)
	elif k >= KEY_1 and k <= KEY_9:
		_key(str(k - KEY_0))
	elif k >= KEY_KP_1 and k <= KEY_KP_9:
		_key(str(k - KEY_KP_0))
	get_viewport().set_input_as_handled()
