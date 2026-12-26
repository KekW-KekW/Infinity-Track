extends CanvasLayer
## Ammo crate screen (opened by shop_car_1.gd from the crate on the shop counter). A small inventory view that lists only
## the ranged weapons the crate can refill (ShopManager.ammo_weapons(): every weapon with an ammo capacity in
## weapon_drops.gd; weapons already full are greyed out). A refill fills each picked weapon to its own max. Click to select
## (green); the button shows the total ("10 CREDITS TO REFILL AMMO", +10 per extra weapon) and refills them all.
## ESC / CLOSE leaves. Unlocks the cursor and dampens the train wobble while open.

signal closed

const CheatState := preload("res://scripts/cheats.gd")
const DataChips := preload("res://scripts/data_chips.gd")
const ShopSfx := preload("res://scripts/shop_purchase_sfx.gd") # purchase sounds (user, Dec 16)
const ItemRarity := preload("res://scripts/item_rarity.gd")
const CharacterRoster := preload("res://scripts/character_roster.gd")
const WeaponDrops := preload("res://scripts/weapon_drops.gd")
const FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf" # plain sign font in the shop (user, Dec 16), not the frosty one
const WOBBLE_ID := "shop_menu"
const PANEL_SIZE := Vector2(640.0, 440.0)

var manager: Node
## Play the purchase sound on a successful buy (vending clunk on the machines, cha-ching on the merchant tray + ammo crate).
var play_purchase_sound: bool = true

# ---- tunables (set them before open(), or change the defaults here)
## Weapon tiles per row.
var tiles_per_row: int = 5
var crate_color: Color = Color(0.25, 0.29, 0.16)
var crate_dark: Color = Color(0.15, 0.17, 0.09)
var stencil_color: Color = Color(0.95, 0.82, 0.3)
var select_color: Color = Color(0.3, 1.0, 0.45)

var _player: Node
var _open: bool = false
var _font: Font
var _panel: Control
var _grid: GridContainer
var _refill_btn: Button
var _chips_label: Label
var _msg_label: Label
var _tiles: Array[Dictionary] = []
var _icon_cache: Dictionary = {}

func _ready() -> void:
	layer = 40
	visible = false
	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.02, 0.015, 0.78)
	add_child(dim)
	_panel = Control.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -PANEL_SIZE.x * 0.5
	_panel.offset_right = PANEL_SIZE.x * 0.5
	_panel.offset_top = -PANEL_SIZE.y * 0.5
	_panel.offset_bottom = PANEL_SIZE.y * 0.5
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.draw.connect(_paint_crate)
	add_child(_panel)

func _label(parent: Node, text: String, pos: Vector2, size: Vector2, font_size: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, outline: int = 4) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.clip_text = true
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", outline)
	if _font != null:
		l.add_theme_font_override("font", _font)
	parent.add_child(l)
	l.position = pos
	l.size = size
	return l

func _flat(bg: Color, border: Color, border_w: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	return sb

## The panel is the open crate: olive steel shell with pressed ribs, latches and stencils, dark inner tray.
func _paint_crate() -> void:
	var c := _panel
	var r := Rect2(Vector2.ZERO, PANEL_SIZE)
	var sb := _flat(crate_color, crate_dark, 4, 10)
	sb.shadow_size = 24
	sb.shadow_color = Color(0, 0, 0, 0.6)
	c.draw_style_box(sb, r)
	# worn paint speckle
	for i in 160:
		var n: int = (i * 374761393) & 0x7fffffff
		n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
		var px := float(n % int(PANEL_SIZE.x))
		var py := float((n / 997) % int(PANEL_SIZE.y))
		c.draw_rect(Rect2(px, py, 2 + n % 3, 1 + n % 2), Color(0, 0, 0, 0.08) if i % 3 else Color(1, 1, 1, 0.05))
	# lid rim band and pressed ribs
	c.draw_rect(Rect2(0, 0, PANEL_SIZE.x, 58), crate_dark)
	c.draw_rect(Rect2(0, 56, PANEL_SIZE.x, 3), Color(0, 0, 0, 0.5))
	for k in 4:
		var x := 90.0 + k * (PANEL_SIZE.x - 180.0) / 3.0
		c.draw_rect(Rect2(x - 14, 64, 28, PANEL_SIZE.y - 72), Color(0, 0, 0, 0.07))
		c.draw_line(Vector2(x - 14, 64), Vector2(x - 14, PANEL_SIZE.y - 8), Color(1, 1, 1, 0.05), 1.0)
	# latches
	for lx in [6.0, PANEL_SIZE.x - 26.0]:
		c.draw_style_box(_flat(Color(0.45, 0.45, 0.42), Color(0.7, 0.7, 0.66), 1, 3), Rect2(lx, 34, 20, 52))
		c.draw_rect(Rect2(lx + 5, 46, 10, 26), Color(0.3, 0.3, 0.28))
	# inner tray for the weapons
	var tray := Rect2(26, 104, PANEL_SIZE.x - 52, 230)
	c.draw_style_box(_flat(Color(0.06, 0.065, 0.045), Color(0.04, 0.045, 0.03), 3, 6), tray)
	for k in 5:
		c.draw_rect(tray.grow(-float(k) - 3.0), Color(0, 0, 0, 0.12 - k * 0.02), false, 1.0)

func _item_icon(path: String) -> Texture2D:
	if _icon_cache.has(path):
		return _icon_cache[path]
	var tex := CharacterRoster.load_texture(path)
	_icon_cache[path] = tex
	return tex

func _build() -> void:
	for ch in _panel.get_children():
		_panel.remove_child(ch)
		ch.queue_free()
	_tiles.clear()
	_label(_panel, "AMMO", Vector2(36, 6), Vector2(200, 46), 34, stencil_color, HORIZONTAL_ALIGNMENT_LEFT, 0)
	_label(_panel, "LOT 7 // RANGED REFILL", Vector2(PANEL_SIZE.x - 300, 14), Vector2(264, 30), 13, Color(0.85, 0.82, 0.66), HORIZONTAL_ALIGNMENT_RIGHT, 0)
	_label(_panel, "SELECT THE WEAPONS TO REFILL", Vector2(26, 70), Vector2(PANEL_SIZE.x - 52, 28), 15, Color(0.9, 0.9, 0.82), HORIZONTAL_ALIGNMENT_CENTER, 3)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	scroll.position = Vector2(36, 112)
	scroll.size = Vector2(PANEL_SIZE.x - 72, 214)
	_grid = GridContainer.new()
	_grid.columns = maxi(tiles_per_row, 1)
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(_grid)
	var weapons: Array = manager.call("ammo_weapons")
	for w in weapons:
		_make_tile(w as Dictionary)
	if weapons.is_empty():
		_label(_panel, "NO RANGED WEAPONS IN YOUR INVENTORY", Vector2(26, 190), Vector2(PANEL_SIZE.x - 52, 40), 17, Color(0.9, 0.55, 0.4), HORIZONTAL_ALIGNMENT_CENTER, 3)
	_chips_label = _label(_panel, "", Vector2(36, 344), Vector2(260, 30), 18, Color(0.55, 1.0, 1.0))
	_msg_label = _label(_panel, "", Vector2(300, 344), Vector2(PANEL_SIZE.x - 336, 30), 15, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	_refill_btn = _button("", Vector2(36, 380), Vector2(400, 44), select_color)
	_refill_btn.pressed.connect(_refill)
	var close_btn := _button("CLOSE  [ESC]", Vector2(450, 380), Vector2(154, 44), stencil_color)
	close_btn.pressed.connect(close)

func _button(text: String, pos: Vector2, size: Vector2, col: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_color_override("font_color", col.lightened(0.3))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.5, 0.52, 0.45))
	if _font != null:
		b.add_theme_font_override("font", _font)
	b.add_theme_stylebox_override("normal", _flat(Color(0.08, 0.09, 0.05), col.darkened(0.25), 2, 8))
	b.add_theme_stylebox_override("hover", _flat(Color(0.12, 0.15, 0.08), col, 2, 8))
	b.add_theme_stylebox_override("pressed", _flat(Color(0.04, 0.05, 0.03), col, 2, 8))
	b.add_theme_stylebox_override("disabled", _flat(Color(0.1, 0.11, 0.08), Color(0.25, 0.27, 0.2), 2, 8))
	_panel.add_child(b)
	b.position = pos
	b.size = size
	return b

func _make_tile(w: Dictionary) -> void:
	var item: Dictionary = w.get("item", {})
	var tier := int(item.get("rarity", 0))
	var accent := ItemRarity.color_of(tier)
	var b := Button.new()
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(102, 124)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.tooltip_text = "%s %s" % [ItemRarity.name_of(tier), str(item.get("name", "Weapon"))]
	b.add_theme_stylebox_override("normal", _flat(Color(0.1, 0.11, 0.08), Color(accent.r, accent.g, accent.b, 0.6), 2, 7))
	b.add_theme_stylebox_override("hover", _flat(Color(0.14, 0.16, 0.1), accent, 2, 7))
	b.add_theme_stylebox_override("pressed", _flat(Color(select_color.r * 0.2, select_color.g * 0.2, select_color.b * 0.2), select_color, 3, 7))
	b.add_theme_stylebox_override("hover_pressed", _flat(Color(select_color.r * 0.25, select_color.g * 0.25, select_color.b * 0.25), select_color.lightened(0.3), 3, 7))
	_grid.add_child(b)
	var tr := TextureRect.new()
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = _item_icon(str(item.get("icon_path", "")))
	b.add_child(tr)
	tr.position = Vector2(19, 8)
	tr.size = Vector2(64, 64)
	_label(b, CheatState.display_name(str(item.get("name", "Weapon"))).to_upper(), Vector2(2, 74), Vector2(98, 18), 9, Color(0.95, 0.95, 0.92), HORIZONTAL_ALIGNMENT_CENTER, 2)
	var g := WeaponDrops.gun_of(item)
	var full: bool
	var ammo_txt: String
	if not g.is_empty(): # magazine gun: loaded rounds + reserve
		full = int(g["mag"]) >= int(g["size"]) and int(g["reserve"]) >= int(g["max_reserve"])
		ammo_txt = "MAG %d/%d R%d" % [int(g["mag"]), int(g["size"]), int(g["reserve"])]
	else:
		var cap := WeaponDrops.ammo_max(str(item.get("archetype", "")))
		var have := WeaponDrops.ammo_of(item)
		full = have >= cap
		ammo_txt = "AMMO %d/%d" % [have, cap]
	_label(b, "AMMO FULL" if full else ammo_txt, Vector2(2, 92), Vector2(98, 16), 9, Color(0.6, 0.62, 0.55) if full else Color(1.0, 0.75, 0.35), HORIZONTAL_ALIGNMENT_CENTER, 2)
	if full: # nothing to refill: shown, but cannot be picked
		b.disabled = true
		b.mouse_default_cursor_shape = Control.CURSOR_ARROW
		b.modulate = Color(0.6, 0.6, 0.6)
	_label(b, "EQUIPPED" if str(w.get("slot", "")) == "equipped" else "", Vector2(4, 107), Vector2(94, 14), 9, accent.lightened(0.3), HORIZONTAL_ALIGNMENT_CENTER, 2)
	var check := Control.new()
	check.mouse_filter = Control.MOUSE_FILTER_IGNORE
	check.draw.connect(func() -> void:
		check.draw_circle(Vector2(10, 10), 9.0, Color(0.02, 0.08, 0.03))
		check.draw_arc(Vector2(10, 10), 9.0, 0.0, TAU, 20, select_color, 1.5, true)
		check.draw_polyline(PackedVector2Array([Vector2(5, 10), Vector2(9, 14), Vector2(15, 6)]), select_color, 2.5, true))
	b.add_child(check)
	check.position = Vector2(78, 4)
	check.size = Vector2(20, 20)
	check.visible = false
	var rec := {"btn": b, "slot": str(w.get("slot", "")), "index": int(w.get("index", -1)), "check": check}
	b.toggled.connect(func(on: bool) -> void:
		check.visible = on
		_refresh())
	_tiles.append(rec)

func _selected() -> Array:
	var out: Array = []
	for t in _tiles:
		if (t["btn"] as Button).button_pressed:
			out.append({"slot": t["slot"], "index": t["index"]})
	return out

func _refresh() -> void:
	_chips_label.text = "CREDITS  %d" % DataChips.balance
	var n := _selected().size()
	var cost := int(manager.call("ammo_refill_cost", n))
	if n == 0:
		_refill_btn.text = "SELECT A WEAPON"
	else:
		_refill_btn.text = ("FREE REFILL" if cost <= 0 else "%d CREDITS TO REFILL AMMO" % cost)
	_refill_btn.disabled = n == 0
	_refill_btn.add_theme_color_override("font_color", select_color.lightened(0.3) if DataChips.balance >= cost else Color(1.0, 0.45, 0.4))

func _refill() -> void:
	var res: Dictionary = manager.call("refill_ammo", _selected())
	var ok := bool(res.get("ok", false))
	_msg_label.text = str(res.get("msg", ""))
	_msg_label.add_theme_color_override("font_color", select_color if ok else Color(1.0, 0.45, 0.4))
	if ok:
		if play_purchase_sound:
			ShopSfx.play_cha_ching(self)
		_build() # fresh tiles show the new ammo counts, selection cleared
		_msg_label.text = str(res.get("msg", ""))
		_msg_label.add_theme_color_override("font_color", select_color)
	_refresh()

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
	_panel.scale = Vector2(0.9, 0.9)
	_panel.pivot_offset = PANEL_SIZE * 0.5
	_panel.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_panel, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.14)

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

func _unhandled_input(event: InputEvent) -> void:
	if not _open or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		close()
	get_viewport().set_input_as_handled()
