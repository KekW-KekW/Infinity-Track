extends Node3D
## "find me" note resting on the train stop bench in hub_starting_station.
## Proximity prompt + E to pick up + centered note viewer. Child of the hub scene root.

const NOTE_ID := "find_me_note"
const NOTE_MODEL := preload("res://assets/items/find_me_note.glb")
const NOTE_ART := preload("res://assets/items/find_me_note.png")
const FONT_PATH := "res://fonts/frosty_ui.tres"
const COLLECTED_META := "infinity_train_collected_notes"

## World centre of the top surface of the BenchCol collision box in hub.tscn.
const BENCH_TOP_CENTER := Vector3(2.93, 0.645, -1.8)
## Longest side of the note prop on the bench, in metres.
const NOTE_WORLD_SIZE := 0.34
## Pixel region of the artwork that contains the paper (the rest of the image is white backdrop).
const NOTE_ART_REGION := Rect2(110, 150, 800, 730)

## Horizontal/vertical distance (m) from the note at which the pickup prompt appears.
@export var note_interact_range: float = 2.2
## Offset of the note's resting point from the centre of the bench top. Default sits at the right end of the bench, clear of the seated menu pose.
@export var bench_note_offset: Vector3 = Vector3(1.15, 0.0, 0.0)
@export var pickup_prompt_text: String = "press e to pick up"
@export var close_prompt_text: String = "press e or esc to close"

var hub: Node = null
var player: Node = null
var note_prop: Node3D = null
var collected: bool = false
var viewing: bool = false
var project_font: Font = null

var prompt_layer: CanvasLayer
var prompt_label: Label
var viewer_layer: CanvasLayer
var viewer_root: Control

func _ready() -> void:
	hub = get_parent()
	player = hub.get_node_or_null("Player")
	project_font = _load_project_font()
	collected = _is_collected()
	_build_prompt_ui()
	_build_viewer_ui()
	if not collected:
		_spawn_note_prop()

func _load_project_font() -> Font:
	if ResourceLoader.exists(FONT_PATH):
		var f := load(FONT_PATH) as Font
		if f != null:
			return f
	if FileAccess.file_exists(FONT_PATH):
		var ff := FontFile.new()
		ff.data = FileAccess.get_file_as_bytes(FONT_PATH)
		return ff
	return null

func _is_collected() -> bool:
	if not Engine.has_meta(COLLECTED_META):
		return false
	return NOTE_ID in (Engine.get_meta(COLLECTED_META) as Array)

func _record_collected() -> void:
	var notes: Array = []
	if Engine.has_meta(COLLECTED_META):
		notes = Engine.get_meta(COLLECTED_META) as Array
	if NOTE_ID not in notes:
		notes.append(NOTE_ID)
	Engine.set_meta(COLLECTED_META, notes)

func note_world_position() -> Vector3:
	return BENCH_TOP_CENTER + bench_note_offset

# ---------- 3D prop ----------

func _spawn_note_prop() -> void:
	note_prop = NOTE_MODEL.instantiate() as Node3D
	add_child(note_prop)
	# Fit to NOTE_WORLD_SIZE, bottom face resting on the bench top.
	var min_y := INF
	var longest := 0.001
	for m in note_prop.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var bb := mi.get_aabb()
		min_y = minf(min_y, bb.position.y)
		longest = maxf(longest, maxf(bb.size.x, bb.size.z))
		_key_out_backdrop(mi)
	var s := NOTE_WORLD_SIZE / longest
	note_prop.scale = Vector3.ONE * s
	note_prop.rotation.y = deg_to_rad(-18.0)
	note_prop.global_position = note_world_position() - Vector3(0.0, (0.0 if min_y == INF else min_y) * s, 0.0) + Vector3(0.0, 0.004, 0.0)

## The artwork is on a white backdrop; discard near-white pixels so only the paper shows.
func _key_out_backdrop(mi: MeshInstance3D) -> void:
	var tex: Texture2D = null
	for s in mi.mesh.get_surface_count():
		var mat := mi.get_active_material(s)
		if mat is BaseMaterial3D:
			tex = (mat as BaseMaterial3D).albedo_texture
	if tex == null:
		return
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled;
uniform sampler2D art : source_color, filter_linear_mipmap;
void fragment() {
	vec4 c = texture(art, UV);
	float ink = 1.0 - min(c.r, min(c.g, c.b));
	ALBEDO = c.rgb;
	ROUGHNESS = 0.9;
	ALPHA = smoothstep(0.11, 0.18, ink);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("art", tex)
	for s in mi.mesh.get_surface_count():
		mi.set_surface_override_material(s, sm)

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
	prompt_label.text = pickup_prompt_text
	prompt_label.anchor_left = 0.0
	prompt_label.anchor_right = 1.0
	prompt_label.anchor_top = 0.56
	prompt_label.anchor_bottom = 0.63
	prompt_label.offset_left = 0.0
	prompt_label.offset_right = 0.0
	prompt_label.offset_top = 0.0
	prompt_label.offset_bottom = 0.0
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_label(prompt_label, 26, Color(0.62, 0.12, 1.0, 1.0))
	prompt_label.add_theme_color_override("font_outline_color", Color(0.04, 0.0, 0.10, 1.0))
	prompt_label.add_theme_constant_override("outline_size", 14)
	prompt_label.add_theme_color_override("font_shadow_color", Color(0.62, 0.12, 1.0, 0.55))
	prompt_label.add_theme_constant_override("shadow_outline_size", 6)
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

	var atlas := AtlasTexture.new()
	atlas.atlas = NOTE_ART
	atlas.region = NOTE_ART_REGION
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float ink = 1.0 - min(c.r, min(c.g, c.b));
	COLOR = vec4(c.rgb, smoothstep(0.11, 0.18, ink));
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	var art := TextureRect.new()
	art.texture = atlas
	art.material = sm
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.anchor_left = 0.2
	art.anchor_right = 0.8
	art.anchor_top = 0.08
	art.anchor_bottom = 0.84
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewer_root.add_child(art)

	var close_lbl := Label.new()
	close_lbl.text = close_prompt_text
	close_lbl.anchor_left = 0.0
	close_lbl.anchor_right = 1.0
	close_lbl.anchor_top = 0.88
	close_lbl.anchor_bottom = 0.95
	close_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	close_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_label(close_lbl, 22, Color(1.0, 0.82, 0.97, 0.95))
	viewer_root.add_child(close_lbl)

# ---------- Interaction ----------

func _gameplay_active() -> bool:
	return hub != null and hub.get("state") == hub.HubState.GAMEPLAY and not bool(hub.get("is_boarding"))

func _in_range() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var p: Vector3 = (player as Node3D).global_position
	return p.distance_to(note_world_position()) <= note_interact_range

func _process(_delta: float) -> void:
	prompt_label.text = pickup_prompt_text
	prompt_label.visible = (not collected) and (not viewing) and _gameplay_active() and _in_range()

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
		_pick_up()

func _pick_up() -> void:
	collected = true
	_record_collected()
	prompt_label.visible = false
	if note_prop != null:
		note_prop.queue_free()
		note_prop = null
	_open_viewer()

func _open_viewer() -> void:
	viewing = true
	TrainCarWobble.set_overlay_open("bench_note", true)
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	viewer_root.visible = true

func _close_viewer() -> void:
	viewing = false
	TrainCarWobble.set_overlay_open("bench_note", false)
	viewer_root.visible = false
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
