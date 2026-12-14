extends Node3D
## Examinable sign beside the train boarding door in the hub station.
## Proximity prompt + E to read + centered text viewer. Child of the hub scene root.

const FONT_PATH := "res://fonts/frosty_ui.tres"
const SIGN_FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf"
const SIGN_TEXT := "lose your sense of time, and enter with no regrets"
const OVERLAY_ID := "entrance_sign"
const BOARD_TEXT := "lose your sense of time\nand enter with\nno regrets"
const SIGN_POST_HEIGHT := 0.85
const FRAME_DEPTH := 0.06
const FRAME_BORDER := 0.05
const FACE_DEPTH := 0.012
const TEXT_FONT_SIZE := 64
const TEXT_BASE_PIXEL_SIZE := 0.0011

## World position of the sign's base on the platform, just outside the boarding doorway.
## Default: mounted flat on the train's outer wall (hull face at x ~ -1.88), further down from the doorway.
@export var sign_position: Vector3 = Vector3(-1.86, 0.0, 3.6)
## True = screwed onto the wall (no floor post). False = old free-standing post.
@export var wall_mounted: bool = true
## Yaw (degrees) so the sign face looks out onto the platform (+X).
@export var sign_yaw_degrees: float = 90.0
## Inner dark face size (width, height) in meters; the silver frame adds a border around it.
@export var sign_board_size: Vector2 = Vector2(1.5, 0.82)
## Text scale multiplier (auto-clamped so the text never overflows the face).
@export_range(0.1, 3.0, 0.01) var sign_text_scale: float = 1.3
## Extra offset of the text in front of the face (meters).
@export var sign_text_z_offset: float = 0.0
@export var sign_interact_range: float = 2.0
@export var examine_prompt_text: String = "press e to examine"
@export var close_prompt_text: String = "press e or esc to close"

var hub: Node = null
var player: Node = null
var project_font: Font = null
var sign_font: Font = null
var viewing: bool = false

var prompt_layer: CanvasLayer
var prompt_label: Label
var viewer_layer: CanvasLayer
var viewer_root: Control

func _ready() -> void:
	hub = get_parent()
	player = hub.get_node_or_null("Player")
	project_font = _load_project_font()
	sign_font = _load_sign_font()
	_build_sign_prop()
	_build_prompt_ui()
	_build_viewer_ui()

func _load_project_font() -> Font:
	if ResourceLoader.exists(FONT_PATH):
		var f := load(FONT_PATH) as Font
		if f != null:
			return f
	return null

## JetBrains Mono for the sign text. Falls back to the raw file if the editor has not imported it yet.
func _load_sign_font() -> Font:
	if ResourceLoader.exists(SIGN_FONT_PATH):
		var f := load(SIGN_FONT_PATH) as Font
		if f != null:
			return f
	if FileAccess.file_exists(SIGN_FONT_PATH):
		var ff := FontFile.new()
		ff.data = FileAccess.get_file_as_bytes(SIGN_FONT_PATH)
		return ff
	return project_font

# ---------- 3D prop ----------

func _build_sign_prop() -> void:
	var root := Node3D.new()
	root.position = sign_position
	root.rotation_degrees.y = sign_yaw_degrees
	add_child(root)

	var bw := sign_board_size.x
	var bh := sign_board_size.y
	var board_cy := SIGN_POST_HEIGHT + bh * 0.5 + 0.04  # board bottom sits just above the post top

	# Layering along local +Z (sign face direction):
	#   post / brackets (behind)  <  frame  <  dark face  <  circuit accents  <  text
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.55, 0.58, 0.63)
	steel.metallic = 0.7
	steel.roughness = 0.35

	var dark_metal := StandardMaterial3D.new()
	dark_metal.albedo_color = Color(0.07, 0.08, 0.10)
	dark_metal.metallic = 0.6
	dark_metal.roughness = 0.5

	# Post: entirely BEHIND the frame so it can never clip in front of the face.
	var post_depth := 0.07
	var post_z := -(FRAME_DEPTH * 0.5 + post_depth * 0.5)
	var post_h := SIGN_POST_HEIGHT + bh * 0.5
	if not wall_mounted:
		_add_box(root, dark_metal, Vector3(0.09, post_h, post_depth), Vector3(0, post_h * 0.5, post_z))

	# Top / bottom brackets joining post and frame (also behind the face).
	var br_depth := 0.05
	var br_z := -(FRAME_DEPTH * 0.5 + br_depth * 0.5) + 0.002
	_add_box(root, steel, Vector3(0.22, 0.07, br_depth), Vector3(0, board_cy - bh * 0.5 - FRAME_BORDER - 0.01, br_z))
	_add_box(root, steel, Vector3(0.22, 0.07, br_depth), Vector3(0, board_cy + bh * 0.5 + FRAME_BORDER + 0.01, br_z))

	# Beveled silver frame, then the solid dark face inset in front of it.
	_add_box(root, steel, Vector3(bw + FRAME_BORDER * 2.0, bh + FRAME_BORDER * 2.0, FRAME_DEPTH), Vector3(0, board_cy, 0))
	var bevel := steel.duplicate() as StandardMaterial3D
	bevel.albedo_color = Color(0.36, 0.39, 0.44)
	_add_box(root, bevel, Vector3(bw + FRAME_BORDER, bh + FRAME_BORDER, FRAME_DEPTH + 0.008), Vector3(0, board_cy, 0))

	var face_mat := StandardMaterial3D.new()
	face_mat.albedo_color = Color(0.02, 0.05, 0.08)
	face_mat.roughness = 0.8
	var face_z := FRAME_DEPTH * 0.5 + 0.004 + FACE_DEPTH * 0.5 - 0.004
	_add_box(root, face_mat, Vector3(bw, bh, FACE_DEPTH + 0.004), Vector3(0, board_cy, face_z - 0.002))
	var face_front := face_z + FACE_DEPTH * 0.5

	# Glowing cyan corner circuit accents (L-shaped traces).
	var cyan := StandardMaterial3D.new()
	cyan.albedo_color = Color(0.2, 0.9, 1.0)
	cyan.emission_enabled = true
	cyan.emission = Color(0.2, 0.9, 1.0)
	cyan.emission_energy_multiplier = 1.4
	var inset := 0.045
	var arm_h := bw * 0.16
	var arm_v := bh * 0.22
	var t := 0.012
	var az := face_front + 0.003
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var cx: float = sx * (bw * 0.5 - inset)
			var cy: float = board_cy + sy * (bh * 0.5 - inset)
			_add_box(root, cyan, Vector3(arm_h, t, 0.006), Vector3(cx - sx * arm_h * 0.5 + sx * t * 0.5, cy, az))
			_add_box(root, cyan, Vector3(t, arm_v, 0.006), Vector3(cx, cy - sy * arm_v * 0.5 + sy * t * 0.5, az))

	# Text, centered and clamped to the usable area inside the corner traces.
	var lbl := Label3D.new()
	lbl.text = BOARD_TEXT
	lbl.font_size = TEXT_FONT_SIZE
	lbl.line_spacing = 2.0
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.modulate = Color(0.80, 1.0, 1.0)
	lbl.outline_modulate = Color(0.0, 0.35, 0.45, 0.9)
	lbl.outline_size = 6
	lbl.shaded = false
	lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	lbl.double_sided = false
	lbl.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	lbl.pixel_size = TEXT_BASE_PIXEL_SIZE * _fit_text_scale(bw * 0.80, bh * 0.66)
	lbl.position = Vector3(0, board_cy, face_front + 0.006 + sign_text_z_offset)
	if sign_font != null:
		lbl.font = sign_font
	root.add_child(lbl)

	var glow := OmniLight3D.new()
	glow.light_color = Color(0.3, 0.9, 1.0)
	glow.light_energy = 0.5
	glow.omni_range = 1.8
	glow.position = Vector3(0, board_cy, 0.45)
	root.add_child(glow)

func _add_box(parent: Node3D, mat: Material, size: Vector3, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

## sign_text_scale, reduced if needed so the text block fits inside max_w x max_h (meters).
func _fit_text_scale(max_w: float, max_h: float) -> float:
	var font: Font = sign_font if sign_font != null else ThemeDB.fallback_font
	var px := font.get_multiline_string_size(BOARD_TEXT, HORIZONTAL_ALIGNMENT_CENTER, -1.0, TEXT_FONT_SIZE)
	var w := maxf(px.x * TEXT_BASE_PIXEL_SIZE, 0.0001)
	var h := maxf(px.y * TEXT_BASE_PIXEL_SIZE * 1.1, 0.0001)
	return maxf(minf(sign_text_scale, minf(max_w / w, max_h / h)), 0.05)

# ---------- UI ----------

func _style_label(l: Label, size: int, col: Color) -> void:
	if project_font != null:
		l.add_theme_font_override("font", project_font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.10, 0.95))
	l.add_theme_constant_override("outline_size", 6)

func _build_prompt_ui() -> void:
	prompt_layer = CanvasLayer.new()
	prompt_layer.layer = 15
	add_child(prompt_layer)
	prompt_label = Label.new()
	prompt_label.text = examine_prompt_text
	prompt_label.anchor_left = 0.0
	prompt_label.anchor_right = 1.0
	prompt_label.anchor_top = 0.56
	prompt_label.anchor_bottom = 0.63
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_label(prompt_label, 26, Color(0.62, 0.12, 1.0, 1.0))
	prompt_label.add_theme_color_override("font_outline_color", Color(0.04, 0.0, 0.10, 1.0))
	prompt_label.add_theme_constant_override("outline_size", 14)
	prompt_label.visible = false
	prompt_layer.add_child(prompt_label)

func _build_viewer_ui() -> void:
	viewer_layer = CanvasLayer.new()
	viewer_layer.layer = 40
	add_child(viewer_layer)
	viewer_root = Control.new()
	viewer_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	viewer_root.mouse_filter = Control.MOUSE_FILTER_STOP
	viewer_root.visible = false
	viewer_layer.add_child(viewer_root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.02, 0.05, 0.82)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewer_root.add_child(dim)

	var text := Label.new()
	text.text = BOARD_TEXT
	text.anchor_left = 0.12
	text.anchor_right = 0.88
	text.anchor_top = 0.3
	text.anchor_bottom = 0.7
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_label(text, 44, Color(0.85, 0.97, 1.0))
	if sign_font != null:
		text.add_theme_font_override("font", sign_font)
		text.add_theme_font_size_override("font_size", 38)
	viewer_root.add_child(text)

	var close_lbl := Label.new()
	close_lbl.text = close_prompt_text
	close_lbl.anchor_left = 0.0
	close_lbl.anchor_right = 1.0
	close_lbl.anchor_top = 0.78
	close_lbl.anchor_bottom = 0.85
	close_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	close_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_label(close_lbl, 22, Color(1.0, 0.82, 0.97, 0.95))
	if sign_font != null:
		close_lbl.add_theme_font_override("font", sign_font)
		close_lbl.add_theme_font_size_override("font_size", 20)
	viewer_root.add_child(close_lbl)

# ---------- Interaction ----------

func _gameplay_active() -> bool:
	return hub != null and hub.get("state") == hub.HubState.GAMEPLAY and not bool(hub.get("is_boarding"))

func _in_range() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var p: Vector3 = (player as Node3D).global_position
	var s := sign_position + Vector3(0, 1.0, 0)
	return p.distance_to(s) <= sign_interact_range

func _process(_delta: float) -> void:
	prompt_label.visible = (not viewing) and _gameplay_active() and _in_range()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if viewing:
		if event.keycode == KEY_E or event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_close_viewer()
		return
	if event.keycode == KEY_E and prompt_label.visible:
		get_viewport().set_input_as_handled()
		_open_viewer()

func _open_viewer() -> void:
	viewing = true
	prompt_label.visible = false
	TrainCarWobble.set_overlay_open(OVERLAY_ID, true)
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	viewer_root.visible = true

func _close_viewer() -> void:
	viewing = false
	TrainCarWobble.set_overlay_open(OVERLAY_ID, false)
	viewer_root.visible = false
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
