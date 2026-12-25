extends CanvasLayer
## Armor wall screen (opened by armory_car_1.gd at the BODY ARMOR // HELMETS wall). Two offers:
##   FULL ARMOR SET : one piece for every armor slot (helmet, necklace, body, gauntlet, boots) for set_cost Data Chips.
##                    The whole set shares one rarity, rolled Rare / Epic / Legendary by the three chances below.
##   FIELD REFILL   : health back to full and HP Stim-Packs back to the cap for refill_cost Data Chips.
## The pieces go into the inventory grid (the set needs five free cells). ESC / CLOSE leaves.
## Unlocks the cursor and dampens the train wobble while open, like the other shop screens.

signal closed

const CheatState := preload("res://scripts/cheats.gd")
const DataChips := preload("res://scripts/data_chips.gd")
const ShopSfx := preload("res://scripts/shop_purchase_sfx.gd")
const ItemRarity := preload("res://scripts/item_rarity.gd")
const CharacterRoster := preload("res://scripts/character_roster.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const StimPacks := preload("res://scripts/stim_packs.gd")
const FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf" # plain sign font used by every shop screen
const WOBBLE_ID := "shop_menu"
const PANEL_SIZE := Vector2(860.0, 520.0)
const SLOTS: Array[String] = ["head", "neck", "body", "wrist", "foot"]
const SLOT_NAMES := {"head": "HELMET", "neck": "NECKLACE", "body": "BODY", "wrist": "GAUNTLET", "foot": "BOOTS"}

var manager: Node
var play_purchase_sound: bool = true

# ---- tunables (armory_car_1.gd pushes its "Armor Wall" exports into these before open())
var set_cost: int = 300
## Chances (any scale, they are normalised) that the set comes out Rare / Epic / Legendary.
var rare_chance: float = 70.0
var epic_chance: float = 20.0
var legendary_chance: float = 10.0
var refill_cost: int = 50
## Also recharges the armor overshield on a refill.
var refill_overshield: bool = true
var title_text: String = "BODY ARMOR"
var steel_color: Color = Color(0.1, 0.115, 0.14)
var accent_color: Color = Color(0.45, 0.95, 1.0)
var amber_color: Color = Color(1.0, 0.75, 0.3)

var _player: Node
var _open: bool = false
var _font: Font
var _panel: Control
var _set_btn: Button
var _refill_btn: Button
var _chips_label: Label
var _msg_label: Label
var _hp_label: Label
var _tiles: Array = [] # per slot: {frame: Panel, icon: TextureRect, name: Label, stat: Label}
var _last_set: Array = []
var _last_tier: int = -1

func _ready() -> void:
	layer = 40
	visible = false
	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.015, 0.025, 0.8)
	add_child(dim)
	_panel = Control.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -PANEL_SIZE.x * 0.5
	_panel.offset_right = PANEL_SIZE.x * 0.5
	_panel.offset_top = -PANEL_SIZE.y * 0.5
	_panel.offset_bottom = PANEL_SIZE.y * 0.5
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.draw.connect(_paint_locker)
	add_child(_panel)

func _flat(bg: Color, border: Color, border_w: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	return sb

func _label(parent: Node, text: String, pos: Vector2, size: Vector2, font_size: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, outline: int = 3) -> Label:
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

func _button(text: String, pos: Vector2, size: Vector2, col: Color, font_size: int = 17) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", col.lightened(0.3))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.5, 0.55))
	if _font != null:
		b.add_theme_font_override("font", _font)
	b.add_theme_stylebox_override("normal", _flat(Color(0.05, 0.065, 0.085), col.darkened(0.25), 2, 6))
	b.add_theme_stylebox_override("hover", _flat(Color(0.08, 0.12, 0.15), col, 2, 6))
	b.add_theme_stylebox_override("pressed", _flat(Color(0.03, 0.04, 0.05), col, 2, 6))
	b.add_theme_stylebox_override("disabled", _flat(Color(0.07, 0.08, 0.09), Color(0.2, 0.23, 0.27), 2, 6))
	_panel.add_child(b)
	b.position = pos
	b.size = size
	return b

## The panel is an armory locker door: brushed gunmetal, a header band with hazard ends, bolted corners, two recessed bays.
func _paint_locker() -> void:
	var c := _panel
	var sb := _flat(steel_color, steel_color.lightened(0.18), 3, 8)
	sb.shadow_size = 26
	sb.shadow_color = Color(0, 0, 0, 0.65)
	c.draw_style_box(sb, Rect2(Vector2.ZERO, PANEL_SIZE))
	for i in 90: # brushed streaks
		var n: int = (i * 668265263) & 0x7fffffff
		n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
		var y := 8.0 + float(n % int(PANEL_SIZE.y - 16.0))
		var x := 8.0 + float((n / 613) % int(PANEL_SIZE.x - 140.0))
		c.draw_line(Vector2(x, y), Vector2(x + 40.0 + float(n % 80), y), Color(1, 1, 1, 0.025) if i % 2 == 0 else Color(0, 0, 0, 0.08), 1.0)
	c.draw_rect(Rect2(0, 0, PANEL_SIZE.x, 62), steel_color.darkened(0.45))
	c.draw_rect(Rect2(0, 60, PANEL_SIZE.x, 2), Color(accent_color.r, accent_color.g, accent_color.b, 0.75))
	for side in [0.0, PANEL_SIZE.x - 74.0]: # hazard ends of the header
		for k in 6:
			var x0: float = side + 6.0 + float(k) * 11.0
			c.draw_colored_polygon(PackedVector2Array([Vector2(x0, 50), Vector2(x0 + 6, 50), Vector2(x0 + 14, 12), Vector2(x0 + 8, 12)]), Color(amber_color.r, amber_color.g, amber_color.b, 0.8))
	for p in [Vector2(14, 76), Vector2(PANEL_SIZE.x - 14, 76), Vector2(14, PANEL_SIZE.y - 14), Vector2(PANEL_SIZE.x - 14, PANEL_SIZE.y - 14)]:
		c.draw_circle(p, 5.0, steel_color.lightened(0.3))
		c.draw_circle(p, 2.2, steel_color.darkened(0.5))
	# recessed bays behind the two offers
	for r in [Rect2(24, 82, 540, 330), Rect2(580, 82, 256, 330)]:
		c.draw_style_box(_flat(Color(0.035, 0.045, 0.06), Color(0.02, 0.025, 0.035), 3, 6), r)
		c.draw_rect(r.grow(-4.0), Color(1, 1, 1, 0.03), false, 1.0)

func _icon(path: String) -> Texture2D:
	return CharacterRoster.load_texture(path) if path != "" else null

func _build() -> void:
	for ch in _panel.get_children():
		_panel.remove_child(ch)
		ch.queue_free()
	_tiles.clear()
	_label(_panel, title_text, Vector2(92, 8), Vector2(420, 46), 32, accent_color, HORIZONTAL_ALIGNMENT_LEFT, 0)
	_label(_panel, "ARMORY // OUTFITTING", Vector2(PANEL_SIZE.x - 400, 16), Vector2(310, 30), 13, Color(0.75, 0.82, 0.88), HORIZONTAL_ALIGNMENT_RIGHT, 0)
	# ---- full set
	_label(_panel, "FULL ARMOR SET", Vector2(40, 90), Vector2(300, 30), 21, amber_color)
	_label(_panel, "ONE PIECE FOR EVERY SLOT  //  THE WHOLE SET SHARES ONE RARITY", Vector2(40, 118), Vector2(510, 20), 11, Color(0.75, 0.8, 0.85), HORIZONTAL_ALIGNMENT_LEFT, 2)
	var icons: Dictionary = manager.get("ARMOR_ICONS") if manager != null and manager.get("ARMOR_ICONS") is Dictionary else {}
	for i in SLOTS.size():
		var slot: String = SLOTS[i]
		var frame := Panel.new()
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_theme_stylebox_override("panel", _flat(Color(0.07, 0.085, 0.105), Color(0.3, 0.36, 0.42), 2, 6))
		_panel.add_child(frame)
		frame.position = Vector2(38 + i * 104, 146)
		frame.size = Vector2(96, 150)
		var tr := TextureRect.new()
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.texture = _icon(str(icons.get(slot, "")))
		tr.modulate = Color(1, 1, 1, 0.45)
		frame.add_child(tr)
		tr.position = Vector2(16, 24)
		tr.size = Vector2(64, 64)
		_label(frame, str(SLOT_NAMES[slot]), Vector2(0, 4), Vector2(96, 16), 10, Color(0.7, 0.78, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 2)
		var nm := _label(frame, "?", Vector2(2, 94), Vector2(92, 32), 9, Color(0.9, 0.93, 0.96), HORIZONTAL_ALIGNMENT_CENTER, 2)
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nm.clip_text = false
		var stt := _label(frame, "", Vector2(2, 128), Vector2(92, 16), 9, accent_color, HORIZONTAL_ALIGNMENT_CENTER, 2)
		_tiles.append({"frame": frame, "icon": tr, "name": nm, "stat": stt})
	# rarity odds strip
	var total := maxf(rare_chance + epic_chance + legendary_chance, 0.001)
	var odds := [[2, rare_chance], [3, epic_chance], [4, legendary_chance]]
	for k in odds.size():
		var tier: int = odds[k][0]
		var pct := float(odds[k][1]) / total * 100.0
		_label(_panel, "%s  %d%%" % [ItemRarity.name_of(tier).to_upper(), int(round(pct))], Vector2(40 + k * 172, 304), Vector2(166, 24), 14, ItemRarity.color_of(tier), HORIZONTAL_ALIGNMENT_CENTER)
	_set_btn = _button("", Vector2(40, 340), Vector2(508, 56), amber_color, 19)
	_set_btn.pressed.connect(_buy_set)
	# ---- refill
	_label(_panel, "FIELD REFILL", Vector2(596, 90), Vector2(230, 30), 21, Color(1.0, 0.4, 0.42))
	_label(_panel, "FULL HEALTH + EVERY STIM-PACK", Vector2(596, 118), Vector2(230, 20), 11, Color(0.75, 0.8, 0.85), HORIZONTAL_ALIGNMENT_LEFT, 2)
	var st := TextureRect.new()
	st.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	st.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	st.mouse_filter = Control.MOUSE_FILTER_IGNORE
	st.texture = _icon(StimPacks.ICON_PATH)
	_panel.add_child(st)
	st.position = Vector2(654, 150)
	st.size = Vector2(108, 108)
	_hp_label = _label(_panel, "", Vector2(596, 264), Vector2(224, 60), 15, Color(0.95, 0.95, 0.95), HORIZONTAL_ALIGNMENT_CENTER)
	_refill_btn = _button("", Vector2(596, 340), Vector2(224, 56), Color(1.0, 0.4, 0.42), 16)
	_refill_btn.pressed.connect(_buy_refill)
	# ---- footer
	_chips_label = _label(_panel, "", Vector2(30, 426), Vector2(260, 30), 19, Color(0.55, 1.0, 1.0))
	_msg_label = _label(_panel, "", Vector2(30, 462), Vector2(640, 40), 15, Color.WHITE)
	var close_btn := _button("CLOSE  [ESC]", Vector2(PANEL_SIZE.x - 184, 456), Vector2(160, 44), accent_color)
	close_btn.pressed.connect(close)
	_show_set()

## Fills the five tiles with the set that was just bought (blank outlines until then).
func _show_set() -> void:
	if _last_set.size() != _tiles.size():
		return
	var col := ItemRarity.color_of(_last_tier)
	for i in _tiles.size():
		var it: Dictionary = _last_set[i]
		var t: Dictionary = _tiles[i]
		(t["frame"] as Panel).add_theme_stylebox_override("panel", _flat(Color(col.r * 0.14, col.g * 0.14, col.b * 0.14), col, 3, 6))
		(t["icon"] as TextureRect).modulate = Color.WHITE
		(t["icon"] as TextureRect).texture = _icon(str(it.get("icon_path", "")))
		(t["name"] as Label).text = CheatState.display_name(str(it.get("name", "Armor"))).to_upper()
		(t["name"] as Label).add_theme_color_override("font_color", col.lightened(0.35))
		(t["stat"] as Label).text = "OVERSHIELD +%d" % int((it.get("stats", {}) as Dictionary).get("overshield", 0))

## Free Shop cheat (cheats menu) makes both offers cost 0, like every other shop screen.
func _set_price() -> int:
	return 0 if CheatState.free_shop() else set_cost

func _refill_price() -> int:
	return 0 if CheatState.free_shop() else refill_cost

func _needs_refill() -> bool:
	return PlayerHealth.current_health() < PlayerHealth.max_health - 0.5 or not StimPacks.is_full()

func _refresh() -> void:
	_chips_label.text = "CREDITS  %d" % DataChips.balance
	var set_price := _set_price()
	var refill_price := _refill_price()
	_set_btn.text = "BUY THE FULL SET  //  %d CREDITS" % set_price if set_price > 0 else "TAKE THE FULL SET  //  FREE"
	_set_btn.add_theme_color_override("font_color", amber_color.lightened(0.3) if DataChips.balance >= set_price else Color(1.0, 0.45, 0.4))
	_hp_label.text = "HP  %d / %d\nSTIMS  %d / %d" % [int(round(PlayerHealth.current_health())), int(round(PlayerHealth.max_health)), StimPacks.count(), StimPacks.stim_pack_max]
	var need := _needs_refill()
	_refill_btn.disabled = not need
	_refill_btn.text = "ALREADY FULL" if not need else ("REFILL  //  %d CREDITS" % refill_price if refill_price > 0 else "REFILL  //  FREE")
	_refill_btn.add_theme_color_override("font_color", Color(1.0, 0.62, 0.62) if DataChips.balance >= refill_price else Color(1.0, 0.45, 0.4))

func _say(text: String, ok: bool) -> void:
	_msg_label.text = text
	_msg_label.add_theme_color_override("font_color", Color(0.4, 1.0, 0.55) if ok else Color(1.0, 0.45, 0.4))

## Rare / Epic / Legendary by the three chances.
func _roll_set_tier() -> int:
	var total := maxf(rare_chance, 0.0) + maxf(epic_chance, 0.0) + maxf(legendary_chance, 0.0)
	if total <= 0.0:
		return 2
	var r := randf() * total
	if r < maxf(rare_chance, 0.0):
		return 2
	if r < maxf(rare_chance, 0.0) + maxf(epic_chance, 0.0):
		return 3
	return 4

func _free_cells() -> int:
	var key: String = str(manager.get("INVENTORY_META_KEY"))
	var cells: int = int(manager.get("GRID_CELLS"))
	if not Engine.has_meta(key) or not (Engine.get_meta(key) is Dictionary):
		return cells
	var grid: Variant = (Engine.get_meta(key) as Dictionary).get("grid", [])
	if not (grid is Array):
		return cells
	var free := maxi(cells - (grid as Array).size(), 0)
	for it in grid:
		if it is Dictionary and (it as Dictionary).is_empty():
			free += 1
	return free

func _buy_set() -> void:
	if manager == null or PlayerHealth.is_dead:
		return
	var set_price := _set_price()
	if DataChips.balance < set_price:
		_say("NOT ENOUGH CREDITS", false)
		return
	if _free_cells() < SLOTS.size():
		_say("INVENTORY FULL  //  NEEDS %d FREE CELLS" % SLOTS.size(), false)
		return
	var pool: Array = manager.get("armor_pool")
	var icons: Dictionary = manager.get("ARMOR_ICONS")
	var tier := _roll_set_tier()
	var pieces: Array = []
	for slot in SLOTS:
		var options: Array = []
		for a in pool:
			if a is Dictionary and str((a as Dictionary).get("slot", "")) == slot:
				options.append(a)
		if options.is_empty():
			_say("OUT OF STOCK", false)
			return
		var piece: Dictionary = (options[randi() % options.size()] as Dictionary).duplicate(true)
		piece["type"] = "armor"
		piece["id"] = "%s_%d_%d" % [piece.get("id", "armor"), Time.get_ticks_msec(), randi() % 100000]
		piece["icon_path"] = str(icons.get(slot, ""))
		ItemRarity.roll_item(piece, -1, tier) # every piece at the set's rarity
		pieces.append(piece)
	if set_price > 0:
		DataChips.spend(set_price)
	for piece in pieces:
		manager.call("_add_to_inventory", piece)
	_last_set = pieces
	_last_tier = tier
	if play_purchase_sound:
		ShopSfx.play_cha_ching(self)
	_show_set()
	_say("%s ARMOR SET  //  5 PIECES ADDED TO YOUR INVENTORY" % ItemRarity.name_of(tier).to_upper(), true)
	_msg_label.add_theme_color_override("font_color", ItemRarity.color_of(tier).lightened(0.3))
	_refresh()

func _buy_refill() -> void:
	if PlayerHealth.is_dead or not _needs_refill():
		return
	var refill_price := _refill_price()
	if DataChips.balance < refill_price:
		_say("NOT ENOUGH CREDITS", false)
		return
	if refill_price > 0:
		DataChips.spend(refill_price)
	PlayerHealth.heal(PlayerHealth.max_health)
	if refill_overshield:
		PlayerHealth.refill_overshield()
	StimPacks.add(StimPacks.stim_pack_max)
	if play_purchase_sound:
		ShopSfx.play_cha_ching(self)
	_say("HEALTH FULL  //  STIMS %d/%d" % [StimPacks.count(), StimPacks.stim_pack_max], true)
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
	_panel.scale = Vector2(0.92, 0.92)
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
