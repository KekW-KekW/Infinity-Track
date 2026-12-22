extends CanvasLayer
## Global pause menu (autoload "PauseMenu"). Press Escape anywhere to open it; Escape again (or RESUME) closes it.
## SETTINGS edits the same global state as the hub Settings screen: the Master/Music/SFX audio buses and the
## Engine meta "infinity_train_control_scheme" ("wasd" | "click"). EXIT GAME quits.
## Escape already used by the inventory, the note viewer and the hub intro skip is consumed by them first
## (they mark the event handled), so this menu only opens when nothing else claimed the key.

const FONT_PATH := "res://fonts/frosty_ui.tres"
const SCHEME_META := "infinity_train_control_scheme"
const CheatState := preload("res://scripts/cheats.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const ControlsList := preload("res://scripts/controls_list.gd")
const PlayerOvercharge := preload("res://scripts/player_overcharge.gd")
const StimPacks := preload("res://scripts/stim_packs.gd")
const DataChips := preload("res://scripts/data_chips.gd")
## Dec 21: QUIT TO MENU returns here (the hub's main menu), and is hidden while this scene is already open.
@export var main_menu_scene_path: String = "res://scenes/hub.tscn"
var _confirm_box: VBoxContainer
var _confirm_text: Label
var _confirm_action: Callable
var _quit_menu_btn: Button

var _font: Font = null
var _root: Control
var _main_box: VBoxContainer
var _settings_box: VBoxContainer
var _scheme_btn: Button
var _audio_box: VBoxContainer
var _general_box: VBoxContainer
var _cheats_holder: VBoxContainer
var _tab_general_btn: Button
var _tab_cheats_btn: Button
var _tab_controls_btn: Button
var _controls_holder: VBoxContainer
var _mode_before_esc: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
var _mode_at_open: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
var _scheme_at_open: bool = false
var _is_open: bool = false

## Corner ESC / MENU button, shown only while the CLICK TO MOVE (mouse-only) control scheme is active during live gameplay.
## Clicking it sends the same Escape key press as the keyboard, so it closes the inventory / note viewer or opens this menu.
@export var mouse_escape_btn_position: Vector2 = Vector2(18, 18)  ## Offset from the top-left corner (clear of the top-right DATA CHIPS counter).
@export var mouse_escape_btn_size: Vector2 = Vector2(92, 40)
@export var mouse_escape_btn_label: String = "ESC"
var mouse_escape_button: Button = null
var _esc_layer: CanvasLayer = null
var _esc_player: Node = null
var _esc_check_t: float = 0.0

func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font
	_build_ui()
	_root.visible = false
	_build_mouse_escape_button()

func _process(delta: float) -> void:
	_esc_check_t -= delta
	if _esc_check_t > 0.0:
		return
	_esc_check_t = 0.15
	if mouse_escape_button != null:
		_esc_layer.visible = _mouse_escape_btn_should_show()

## Visible only in click-to-move (mouse-only) scheme, while a live player has controls enabled and is alive.
## That hides it during the intro, Main Menu, Character Select, the YOU DIED screen and while paused.
func _mouse_escape_btn_should_show() -> bool:
	if _is_open or not _is_click_scheme():
		return false
	if not is_instance_valid(_esc_player) or not _esc_player.is_inside_tree():
		_esc_player = null
		var scene := get_tree().current_scene
		if scene != null:
			for n in scene.find_children("*", "CharacterBody3D", true, false):
				if "controls_enabled" in n and "inventory_open" in n:
					_esc_player = n
					break
	if _esc_player == null or not bool(_esc_player.get("controls_enabled")):
		return false
	if PlayerHealth.is_dead:
		return false
	return true

func _build_mouse_escape_button() -> void:
	_esc_layer = CanvasLayer.new()
	_esc_layer.layer = 100  # Below the pause overlay (128) and the inventory/shop UIs' own layers are unaffected.
	_esc_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_esc_layer.visible = false
	add_child(_esc_layer)
	mouse_escape_button = _button(mouse_escape_btn_label, true)
	mouse_escape_button.name = "mouse_escape_button"
	mouse_escape_button.position = mouse_escape_btn_position
	mouse_escape_button.custom_minimum_size = mouse_escape_btn_size
	mouse_escape_button.size = mouse_escape_btn_size
	mouse_escape_button.focus_mode = Control.FOCUS_NONE
	mouse_escape_button.mouse_filter = Control.MOUSE_FILTER_STOP  # Swallows the click: no blade slash / move target behind it.
	mouse_escape_button.pressed.connect(_on_mouse_escape_pressed)
	_esc_layer.add_child(mouse_escape_button)
	mouse_escape_button.reset_size()  # Shrink from the shared 320x46 default to the exported size.

func _on_mouse_escape_pressed() -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.physical_keycode = KEY_ESCAPE
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := InputEventKey.new()
	up.keycode = KEY_ESCAPE
	up.physical_keycode = KEY_ESCAPE
	up.pressed = false
	Input.parse_input_event(up)

func _input(event: InputEvent) -> void:
	# Remember the mouse mode before gameplay scripts react to Escape (player.gd releases the mouse on it).
	if not _is_open and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_mode_before_esc = Input.mouse_mode

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo or event.keycode != KEY_ESCAPE:
		return
	get_viewport().set_input_as_handled()
	if not _is_open:
		_open()
	elif _settings_box.visible or _confirm_box.visible:
		_show_main()
	else:
		_resume()

func _open() -> void:
	_is_open = true
	_mode_at_open = _mode_before_esc
	_scheme_at_open = _is_click_scheme()
	_show_main()
	_root.visible = true
	get_tree().paused = true
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _resume() -> void:
	_is_open = false
	_root.visible = false
	get_tree().paused = false
	if DisplayServer.get_name() == "headless":
		return
	var mode := _mode_at_open
	# Switched to click-to-move while paused: it needs a visible cursor. (Switching back to WASD recaptures on left click, as player.gd already does.)
	if _is_click_scheme() != _scheme_at_open and mode == Input.MOUSE_MODE_CAPTURED and _is_click_scheme():
		mode = Input.MOUSE_MODE_VISIBLE
	Input.mouse_mode = mode

func _show_main() -> void:
	_main_box.visible = true
	_settings_box.visible = false
	_confirm_box.visible = false
	var scene := get_tree().current_scene
	# Hidden only on the hub's own intro / main menu (HubState 0 and 1); the hub while walking around still offers it
	var on_menu := scene != null and scene.scene_file_path == main_menu_scene_path and int(scene.get("state")) <= 1
	_quit_menu_btn.visible = scene != null and not on_menu

func _ask_confirm(text: String, action: Callable) -> void:
	_confirm_text.text = text
	_confirm_action = action
	_main_box.visible = false
	_confirm_box.visible = true

## Ends the run like the YOU DIED screen's "back to menu" does (HUD state reset), then loads the hub's main menu.
func _quit_to_menu() -> void:
	_is_open = false
	_root.visible = false
	get_tree().paused = false
	PlayerHealth.reset()
	PlayerOvercharge.reset()
	StimPacks.reset()
	DataChips.reset_on_death()
	Engine.set_meta("infinity_train_return_to_hub", false) # false => the hub plays the full intro sequence
	if ResourceLoader.exists(main_menu_scene_path):
		get_tree().change_scene_to_file(main_menu_scene_path)

func _show_settings() -> void:
	for c in _audio_box.get_children():
		c.queue_free()
	_audio_box.add_child(_audio_row("MASTER VOLUME", AudioServer.get_bus_index("Master")))
	var music_idx := AudioServer.get_bus_index("Music")
	if music_idx != -1:
		_audio_box.add_child(_audio_row("MUSIC", music_idx))
	var sfx_idx := AudioServer.get_bus_index("SFX")
	if sfx_idx != -1:
		_audio_box.add_child(_audio_row("SFX & OCEAN AMBIENCE", sfx_idx))
	_scheme_btn.text = _control_scheme_label()
	_select_tab(false)
	_main_box.visible = false
	_confirm_box.visible = false
	_settings_box.visible = true

## GENERAL / CHEATS tab switch inside SETTINGS. The cheats page is rebuilt each time so it shows the current state.
func _select_tab(cheats: bool) -> void:
	_general_box.visible = not cheats
	_cheats_holder.visible = cheats
	_controls_holder.visible = false
	if cheats:
		for c in _cheats_holder.get_children():
			c.queue_free()
		_cheats_holder.add_child(CheatState.make_scroll_panel(_font, _refresh_cheats_tab))
	_refresh_cheats_tab()

## CONTROLS tab: read-only list of every input (scripts/controls_list.gd).
func _select_controls_tab() -> void:
	_general_box.visible = false
	_cheats_holder.visible = false
	_controls_holder.visible = true
	for c in _controls_holder.get_children():
		c.queue_free()
	_controls_holder.add_child(ControlsList.make_scroll_panel(_font))
	_refresh_cheats_tab()

func _refresh_cheats_tab() -> void:
	_tab_cheats_btn.text = "CHEATS  [ON]" if CheatState.any_active() else "CHEATS"
	var on_col := Color(1.0, 0.35, 0.88) if CheatState.any_active() else Color(0.88, 0.97, 1.0)
	_tab_cheats_btn.add_theme_color_override("font_color", on_col)
	_tab_general_btn.disabled = _general_box.visible
	_tab_cheats_btn.disabled = _cheats_holder.visible
	_tab_controls_btn.disabled = _controls_holder.visible

func _is_click_scheme() -> bool:
	return Engine.has_meta(SCHEME_META) and str(Engine.get_meta(SCHEME_META)) == "click"

func _control_scheme_label() -> String:
	return "CONTROL SCHEME: CLICK TO MOVE (RIGHT-CLICK)" if _is_click_scheme() else "CONTROL SCHEME: WASD + MOUSE"

# ------------------------------------------------------------------ UI

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.015, 0.04, 0.72)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.18, 0.92, 1.0, 0.92)))
	center.add_child(panel)

	var holder := VBoxContainer.new()
	panel.add_child(holder)

	# Main page
	_main_box = VBoxContainer.new()
	_main_box.add_theme_constant_override("separation", 12)
	holder.add_child(_main_box)
	_main_box.add_child(_title("PAUSED", 40))
	var resume_btn := _button("RESUME", true)
	resume_btn.pressed.connect(_resume)
	_main_box.add_child(resume_btn)
	var settings_btn := _button("SETTINGS", false)
	settings_btn.pressed.connect(_show_settings)
	_main_box.add_child(settings_btn)
	_quit_menu_btn = _button("QUIT TO MENU", false)
	_quit_menu_btn.pressed.connect(_ask_confirm.bind("Quit to the main menu?\nThis run ends.", _quit_to_menu))
	_main_box.add_child(_quit_menu_btn)
	var exit_btn := _button("EXIT TO DESKTOP", false)
	exit_btn.pressed.connect(_ask_confirm.bind("Exit to desktop?\nThe game closes.", func() -> void: get_tree().quit()))
	_main_box.add_child(exit_btn)

	# Confirm page (ARE YOU SURE?  YES / NO) for QUIT TO MENU and EXIT TO DESKTOP
	_confirm_box = VBoxContainer.new()
	_confirm_box.add_theme_constant_override("separation", 14)
	_confirm_box.visible = false
	holder.add_child(_confirm_box)
	_confirm_box.add_child(_title("ARE YOU SURE?", 36))
	_confirm_text = Label.new()
	_confirm_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_text.add_theme_font_size_override("font_size", 20)
	_confirm_text.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0))
	if _font != null:
		_confirm_text.add_theme_font_override("font", _font)
	_confirm_box.add_child(_confirm_text)
	var yes_btn := _button("YES", true)
	yes_btn.pressed.connect(func() -> void:
		if _confirm_action.is_valid():
			_confirm_action.call()
	)
	_confirm_box.add_child(yes_btn)
	var no_btn := _button("NO", false)
	no_btn.pressed.connect(_show_main)
	_confirm_box.add_child(no_btn)

	# Settings page
	_settings_box = VBoxContainer.new()
	_settings_box.add_theme_constant_override("separation", 11)
	holder.add_child(_settings_box)
	_settings_box.add_child(_title("SETTINGS", 32))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	_settings_box.add_child(tabs)
	_tab_general_btn = _button("GENERAL", false)
	_tab_general_btn.custom_minimum_size = Vector2(160, 38)
	_tab_general_btn.pressed.connect(func() -> void: _select_tab(false))
	tabs.add_child(_tab_general_btn)
	_tab_controls_btn = _button("CONTROLS", false)
	_tab_controls_btn.custom_minimum_size = Vector2(160, 38)
	_tab_controls_btn.pressed.connect(_select_controls_tab)
	tabs.add_child(_tab_controls_btn)
	_tab_cheats_btn = _button("CHEATS", false)
	_tab_cheats_btn.custom_minimum_size = Vector2(160, 38)
	_tab_cheats_btn.pressed.connect(func() -> void: _select_tab(true))
	tabs.add_child(_tab_cheats_btn)
	_controls_holder = VBoxContainer.new()
	_controls_holder.visible = false
	_settings_box.add_child(_controls_holder)
	_cheats_holder = VBoxContainer.new()
	_cheats_holder.visible = false
	_settings_box.add_child(_cheats_holder)
	_general_box = VBoxContainer.new()
	_general_box.add_theme_constant_override("separation", 11)
	_settings_box.add_child(_general_box)
	# Audio rows are rebuilt each time Settings opens: the Music/SFX buses are created by the hub after this autoload loads.
	_audio_box = VBoxContainer.new()
	_audio_box.add_theme_constant_override("separation", 11)
	_general_box.add_child(_audio_box)
	_scheme_btn = _button(_control_scheme_label(), false)
	_scheme_btn.custom_minimum_size = Vector2(490, 40)
	_scheme_btn.pressed.connect(func() -> void:
		Engine.set_meta(SCHEME_META, "wasd" if _is_click_scheme() else "click")
		_scheme_btn.text = _control_scheme_label()
	)
	_general_box.add_child(_scheme_btn)
	var back_btn := _button("BACK", false)
	back_btn.custom_minimum_size = Vector2(490, 44)
	back_btn.pressed.connect(_show_main)
	_settings_box.add_child(back_btn)

func _title(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.24, 0.94, 1.0))
	if _font != null:
		l.add_theme_font_override("font", _font)
	return l

func _panel_style(border_col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.055, 0.105, 0.94)
	sb.border_width_left = 4
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = border_col
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 12
	sb.corner_radius_bottom_right = 4
	sb.corner_radius_bottom_left = 12
	sb.shadow_color = Color(border_col.r, border_col.g, border_col.b, 0.25)
	sb.shadow_size = 14
	sb.content_margin_left = 30
	sb.content_margin_right = 30
	sb.content_margin_top = 24
	sb.content_margin_bottom = 24
	return sb

func _button(label_text: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = label_text
	b.custom_minimum_size = Vector2(320, 46)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 20 if primary else 18)
	if _font != null:
		b.add_theme_font_override("font", _font)
	var normal_sb := StyleBoxFlat.new()
	normal_sb.bg_color = Color(0.04, 0.075, 0.14, 0.86)
	normal_sb.border_width_left = 5
	normal_sb.border_width_right = 2
	normal_sb.border_width_top = 1
	normal_sb.border_width_bottom = 1
	normal_sb.border_color = Color(0.18, 0.92, 1.0, 0.95) if primary else Color(0.18, 0.85, 0.98, 0.72)
	normal_sb.corner_radius_top_right = 8
	normal_sb.corner_radius_bottom_left = 8
	normal_sb.shadow_color = Color(0.15, 0.85, 1.0, 0.22)
	normal_sb.shadow_size = 8
	var hover_sb := normal_sb.duplicate() as StyleBoxFlat
	hover_sb.bg_color = Color(0.12, 0.06, 0.18, 0.94)
	hover_sb.border_color = Color(1.0, 0.26, 0.84, 1.0)
	hover_sb.shadow_color = Color(1.0, 0.24, 0.82, 0.38)
	hover_sb.shadow_size = 14
	b.add_theme_stylebox_override("normal", normal_sb)
	b.add_theme_stylebox_override("hover", hover_sb)
	b.add_theme_stylebox_override("focus", hover_sb)
	b.add_theme_stylebox_override("pressed", hover_sb)
	b.add_theme_color_override("font_color", Color(0.88, 0.97, 1.0))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.82, 0.97))
	return b

func _audio_row(label_str: String, bus_index: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)

	var lbl := Label.new()
	lbl.text = label_str
	lbl.custom_minimum_size = Vector2(215, 28)
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color(0.86, 0.93, 1.0))
	row.add_child(lbl)

	var current_db := AudioServer.get_bus_volume_db(bus_index)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = clampf(db_to_linear(current_db), 0.0, 1.0) if current_db > -79.0 else 0.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(130, 28)
	row.add_child(slider)

	var is_unmuted := not AudioServer.is_bus_mute(bus_index)
	var mute_toggle := CheckButton.new()
	mute_toggle.text = "ON" if is_unmuted else "MUTE"
	mute_toggle.button_pressed = is_unmuted
	mute_toggle.add_theme_font_size_override("font_size", 13)
	row.add_child(mute_toggle)

	slider.value_changed.connect(func(v: float) -> void:
		AudioServer.set_bus_volume_db(bus_index, linear_to_db(v) if v > 0.0001 else -80.0)
		if v > 0.001 and not mute_toggle.button_pressed:
			mute_toggle.button_pressed = true
	)
	mute_toggle.toggled.connect(func(is_on: bool) -> void:
		AudioServer.set_bus_mute(bus_index, not is_on)
		mute_toggle.text = "ON" if is_on else "MUTE"
	)
	return row
