extends CanvasLayer
## Merchant shop overlay (opened by shop_manager.gd). Exactly three listings, paid in credits (DataChips):
##   HP Stim-Pack (was Health Potion), Random Piece of Armor, Random Elemental Weapon. Prices/stock live on ShopManager.
## Keys: 1-3 buy, ESC / Close button leave. Unlocks the cursor and dampens the train wobble while open.

signal closed

const CheatState := preload("res://scripts/cheats.gd")
const DataChips := preload("res://scripts/data_chips.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"
const KINDS: Array[String] = ["potion", "armor", "weapon"]
const WOBBLE_ID := "shop_menu"

var manager: Node
## Highest rarity tier the stock may roll (-1 = no cap). The hub vending machine sets 1 (Common/Uncommon only).
var max_rarity: int = -1
## Heading shown at the top of the menu.
var title_text: String = "MERCHANT"
var _player: Node
var _open: bool = false
var _font: Font
var _credits_label: Label
var _msg_label: Label
var _buttons: Array[Button] = []

func _ready() -> void:
	layer = 40
	visible = false
	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.02, 0.05, 0.78)
	add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -300.0
	box.offset_right = 300.0
	box.offset_top = -200.0
	box.offset_bottom = 200.0
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	box.add_child(_make_label(title_text, 44, Color(0.55, 1.0, 1.0)))
	_credits_label = _make_label("", 26, Color(1.0, 0.4, 0.95))
	box.add_child(_credits_label)
	for i in KINDS.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 62)
		b.add_theme_font_size_override("font_size", 20)
		if _font != null:
			b.add_theme_font_override("font", _font)
		b.pressed.connect(_buy.bind(i))
		box.add_child(b)
		_buttons.append(b)
	_msg_label = _make_label("", 22, Color(1.0, 1.0, 1.0))
	box.add_child(_msg_label)
	var close_btn := Button.new()
	close_btn.text = "CLOSE  [ESC]"
	close_btn.custom_minimum_size = Vector2(0, 50)
	close_btn.add_theme_font_size_override("font_size", 20)
	if _font != null:
		close_btn.add_theme_font_override("font", _font)
	close_btn.pressed.connect(close)
	box.add_child(close_btn)

func _make_label(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	if _font != null:
		l.add_theme_font_override("font", _font)
	return l

func open(player: Node) -> void:
	_player = player
	_open = true
	visible = true
	_msg_label.text = ""
	if _player != null and _player.has_method("set_controls_enabled"):
		_player.call("set_controls_enabled", false, false)
	TrainCarWobble.set_overlay_open(WOBBLE_ID, true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()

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

func _refresh() -> void:
	_credits_label.text = "CREDITS: %d" % DataChips.balance
	var names := {"potion": "HP STIM-PACK", "armor": "RANDOM ARMOR PIECE", "weapon": "RANDOM ELEMENTAL WEAPON"}
	for i in KINDS.size():
		var k := KINDS[i]
		var left := int(manager.call("stock_left", k))
		var price := int(manager.call("price_of", k))
		var price_txt := "FREE" if CheatState.free_shop() else "%d CREDITS" % price
		var left_txt := "UNLIMITED" if CheatState.unlimited_shop() else "%d LEFT" % left
		_buttons[i].text = "[%d]  %s  -  %s  (%s)" % [i + 1, CheatState.display_name(names[k]), price_txt, left_txt] if left > 0 else "[%d]  %s  -  SOLD OUT" % [i + 1, CheatState.display_name(names[k])]
		_buttons[i].disabled = left <= 0

func _buy(i: int) -> void:
	var res: Dictionary = manager.call("buy", KINDS[i], max_rarity)
	_msg_label.text = str(res.get("msg", ""))
	_msg_label.add_theme_color_override("font_color", Color(0.5, 1.0, 0.6) if bool(res.get("ok", false)) else Color(1.0, 0.4, 0.4))
	_refresh()
	if bool(manager.call("is_sold_out")):
		_msg_label.text = "SOLD OUT // SHOP CLOSED"
		_msg_label.add_theme_color_override("font_color", Color(1.0, 0.8, 0.3))
		get_tree().create_timer(1.4).timeout.connect(close)

func _unhandled_input(event: InputEvent) -> void:
	if not _open or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k := (event as InputEventKey).physical_keycode
	if k >= KEY_1 and k < KEY_1 + KINDS.size():
		_buy(k - KEY_1)
	elif k == KEY_ESCAPE:
		close()
	get_viewport().set_input_as_handled()
