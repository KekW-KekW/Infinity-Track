extends RefCounted
## Read-only CONTROLS reference for the SETTINGS CONTROLS tab (pause menu + Main Menu). Not rebinding: this only lists
## the inputs the game already reads (player.gd, health_hud.gd, ocean_swim.gd, car_base.gd, player_inventory_ui.gd, ...).
## If a binding changes in code, update CONTROLS below.

const CYAN := Color(0.24, 0.94, 1.0)
const PINK := Color(1.0, 0.35, 0.88)
const TEXT := Color(0.86, 0.93, 1.0)

## [section title, [[input, what it does], ...]]
const CONTROLS := [
	["MOVEMENT (WASD + MOUSE SCHEME)", [
		["W A S D / ARROWS", "Move"],
		["MOUSE", "Look / orbit camera (click the window to capture the mouse)"],
		["SPACE", "Jump"],
		["LEFT SHIFT (HOLD)", "Sprint (drains OVER CHARGE)"],
		["Q", "Dodge roll (brief damage immunity, costs OVER CHARGE)"],
		["LEFT CLICK", "Blade slash (needs a weapon equipped)"],
	]],
	["MOVEMENT (CLICK TO MOVE SCHEME)", [
		["LEFT CLICK GROUND", "Walk to that spot"],
		["RIGHT CLICK", "Blade slash (needs a weapon equipped)"],
		["MIDDLE MOUSE + DRAG", "Orbit camera"],
		["LEFT SHIFT (HOLD)", "Sprint (drains OVER CHARGE)"],
		["Q", "Dodge roll"],
	]],
	["SWIMMING (OCEAN CAR)", [
		["W A S D / ARROWS", "Swim"],
		["SPACE", "Swim up"],
		["CTRL", "Swim down"],
		["LEFT SHIFT (HOLD)", "Swim boost (drains OVER CHARGE)"],
	]],
	["GENERAL", [
		["E", "Interact (read signs / notes, open chests, use machines)"],
		["TAB", "Open / close inventory"],
		["V", "Inject an HP Stim-Pack (heals; carry up to 6)"],
		["ESC", "Close inventory or panel, otherwise open the pause menu"],
	]],
	["INVENTORY", [
		["RIGHT CLICK / DOUBLE CLICK ITEM", "Equip weapon or armor / return worn armor"],
		["X (HOVER ITEM)", "Scrap item for Data Chips"],
		["LEFT CLICK + DRAG", "Move items between slots"],
	]],
	["SHOP", [
		["1 - 9 (NUMBER KEYS)", "Buy the matching shop item"],
	]],
]

## Scrollable controls list, sized like the CHEATS tab so the settings panel stays compact.
static func make_scroll_panel(font: Font) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	var h := 300.0
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		h = clampf((loop as SceneTree).root.get_visible_rect().size.y * 0.45, 200.0, 340.0)
	sc.custom_minimum_size = Vector2(500.0, h)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(box)
	for section in CONTROLS:
		box.add_child(_label(font, section[0], 15, PINK, 0.0))
		for row in section[1]:
			var line := HBoxContainer.new()
			line.add_theme_constant_override("separation", 12)
			line.add_child(_label(font, row[0], 14, CYAN, 190.0))
			var desc := _label(font, row[1], 14, TEXT, 0.0)
			desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			line.add_child(desc)
			box.add_child(line)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 6)
		box.add_child(gap)
	return sc

static func _label(font: Font, text: String, size: int, col: Color, min_w: float) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if font != null:
		l.add_theme_font_override("font", font)
	if min_w > 0.0:
		l.custom_minimum_size = Vector2(min_w, 0)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
