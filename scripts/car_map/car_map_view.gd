extends CanvasLayer
## The pop-up map screen (built by car_map.gd). Never takes focus or input (every Control ignores the mouse).
## Layout: dim screen -> holder (panel with border + title -> shader map -> marker overlay).

const SHADER_PATH := "res://assets/car_map/car_map.gdshader"
const FONT_PATH := "res://fonts/frosty_ui.tres"

var cfg: Node # the CarMap manager (exported tunables are read from it)
var dim: ColorRect
var holder: Control
var frame: Control
var map_rect: ColorRect
var overlay: Control
var font: Font
var mat: ShaderMaterial

var title_text: String = ""
var markers: Array = []
var player_uv: Vector2 = Vector2(0.5, 0.5)
var player_angle: float = 0.0
var region_pos: Vector2 = Vector2.ZERO
var region_size: Vector2 = Vector2.ONE
var map_aspect: float = 1.0
var meters_per_uv: Vector2 = Vector2(40, 40)
var is_open: bool = false
var _tween: Tween
var _time: float = 0.0

func build(manager: Node) -> void:
	cfg = manager
	layer = 60
	visible = false
	font = load(FONT_PATH) as Font
	dim = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.color = Color(0, 0, 0, 0.0)
	add_child(dim)
	holder = Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	frame = Control.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.draw.connect(_draw_frame)
	holder.add_child(frame)
	map_rect = ColorRect.new()
	map_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_rect.color = Color.BLACK
	var sh := load(SHADER_PATH) as Shader
	if sh != null:
		mat = ShaderMaterial.new()
		mat.shader = sh
		map_rect.material = mat
	holder.add_child(map_rect)
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.clip_contents = true
	overlay.draw.connect(_draw_overlay)
	holder.add_child(overlay)

# ------------------------------------------------------------------ open / close

func open_view() -> void:
	if is_open:
		return
	is_open = true
	visible = true
	relayout()
	_kill_tween()
	var t: float = maxf(0.0, cfg.map_open_anim_time)
	var alpha: float = cfg.map_overlay_alpha
	var dim_a: float = cfg.screen_dim_alpha
	if t <= 0.0:
		holder.modulate.a = alpha
		holder.scale = Vector2.ONE
		dim.color.a = dim_a
		return
	holder.modulate.a = 0.0
	holder.scale = Vector2(0.92, 0.92)
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(holder, "modulate:a", alpha, t)
	_tween.tween_property(holder, "scale", Vector2.ONE, t)
	_tween.tween_property(dim, "color:a", dim_a, t)

func close_view(instant: bool = false) -> void:
	if not is_open:
		return
	is_open = false
	_kill_tween()
	var t: float = maxf(0.0, cfg.map_open_anim_time) * 0.8
	if instant or t <= 0.0:
		visible = false
		return
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_property(holder, "modulate:a", 0.0, t)
	_tween.tween_property(holder, "scale", Vector2(0.95, 0.95), t)
	_tween.tween_property(dim, "color:a", 0.0, t)
	_tween.chain().tween_callback(func() -> void:
		if not is_open:
			visible = false)

func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()

# ------------------------------------------------------------------ layout

func relayout() -> void:
	var vp := get_viewport().get_visible_rect().size
	holder.pivot_offset = vp * 0.5
	var frac: float = clampf(cfg.map_screen_fraction, 0.3, 0.98)
	var panel := Vector2(vp.x * frac, vp.y * frac)
	var pos := (vp - panel) * 0.5
	frame.position = pos
	frame.size = panel
	var title_h := 54.0
	var pad := 18.0
	var inner := Rect2(pos + Vector2(pad, title_h), panel - Vector2(pad * 2.0, title_h + pad))
	# fit the map's aspect inside the panel
	var a := map_aspect
	var w := inner.size.x
	var h := w / a
	if h > inner.size.y:
		h = inner.size.y
		w = h * a
	var mr := Rect2(inner.position + (inner.size - Vector2(w, h)) * 0.5, Vector2(w, h))
	map_rect.position = mr.position
	map_rect.size = mr.size
	overlay.position = mr.position
	overlay.size = mr.size
	frame.queue_redraw()

func set_map(layer_data: Dictionary, state: RefCounted, aspect: float, fallback_blobs: bool) -> void:
	map_aspect = maxf(0.05, aspect)
	if mat != null:
		mat.set_shader_parameter("floor_tex", layer_data["floor_tex"])
		mat.set_shader_parameter("solid_tex", layer_data["solid_tex"])
		mat.set_shader_parameter("mask_tex", layer_data["mask_tex"])
		mat.set_shader_parameter("fallback_blobs", fallback_blobs)
		mat.set_shader_parameter("side_view", state.side_view)
		mat.set_shader_parameter("style", {"detailed": 1, "textured": 2}.get(str(cfg.map_style), 0))
		mat.set_shader_parameter("texel", Vector2(1.0 / state.geo_size.x, 1.0 / state.geo_size.y))
		meters_per_uv = state.bounds.size
		mat.set_shader_parameter("meters_per_uv", meters_per_uv)
	if is_open:
		relayout()

func set_region(pos: Vector2, size: Vector2) -> void:
	region_pos = pos
	region_size = size
	if mat != null:
		mat.set_shader_parameter("region_pos", pos)
		mat.set_shader_parameter("region_size", size)

func frame_update(delta: float) -> void:
	_time += delta
	overlay.queue_redraw()

# ------------------------------------------------------------------ drawing

func _draw_frame() -> void:
	var r := Rect2(Vector2.ZERO, frame.size)
	var border: Color = cfg.border_color
	frame.draw_rect(r, Color(0.01, 0.01, 0.015, 1.0), true)
	frame.draw_rect(r.grow(-2.0), Color(border.r, border.g, border.b, 0.35), false, 1.0)
	frame.draw_rect(r, border, false, 2.0)
	# corner ticks
	var tick := 18.0
	for c in [Vector2(0, 0), Vector2(r.size.x, 0), Vector2(0, r.size.y), r.size]:
		var sx := 1.0 if c.x < 1.0 else -1.0
		var sy := 1.0 if c.y < 1.0 else -1.0
		frame.draw_line(c + Vector2(4 * sx, 4 * sy), c + Vector2((4 + tick) * sx, 4 * sy), border.lightened(0.35), 2.0)
		frame.draw_line(c + Vector2(4 * sx, 4 * sy), c + Vector2(4 * sx, (4 + tick) * sy), border.lightened(0.35), 2.0)
	if font != null:
		frame.draw_string(font, Vector2(20, 38), title_text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 40.0, 28, Color(1, 1, 1))
		if cfg.show_close_hint:
			var hint := "%s / ESC  CLOSE" % str(cfg.map_key).to_upper()
			frame.draw_string(font, Vector2(0, 36), hint, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 20.0, 16, Color(1, 1, 1, 0.45))
		if cfg.show_legend:
			_draw_legend(r)

func _draw_legend(r: Rect2) -> void:
	var items := [["ENEMY", cfg.enemy_marker_color], ["HEALTH", cfg.health_marker_color], ["ITEM", cfg.item_marker_color], ["YOU", cfg.player_arrow_color]]
	var x := r.size.x - 360.0
	for it in items:
		frame.draw_circle(Vector2(x, 62), 5.0, it[1])
		frame.draw_string(font, Vector2(x + 10.0, 67), it[0], HORIZONTAL_ALIGNMENT_LEFT, 80.0, 14, Color(1, 1, 1, 0.7))
		x += 90.0

func uv_to_local(uv: Vector2) -> Vector2:
	return (uv - region_pos) / region_size * overlay.size

func _draw_overlay() -> void:
	var size_px: float = cfg.marker_size
	for m in markers:
		var p := uv_to_local(m["uv"])
		if p.x < -20.0 or p.y < -20.0 or p.x > overlay.size.x + 20.0 or p.y > overlay.size.y + 20.0:
			continue
		match str(m["kind"]):
			"enemy", "boss":
				var boss: bool = m["kind"] == "boss"
				var r := size_px * 0.5 * (float(cfg.boss_marker_scale) if boss else 1.0)
				if m.get("near", false) and cfg.enemy_pulse_near_player:
					r *= 1.0 + 0.22 * sin(_time * 9.0)
				_dot(p, r, cfg.enemy_marker_color)
				if boss:
					overlay.draw_arc(p, r + 3.0, 0.0, TAU, 28, Color(1, 1, 1, 0.55), 1.5, true)
			"health":
				var rh := size_px * 0.5
				_dot(p, rh, cfg.health_marker_color)
				var arm := rh * 0.55
				overlay.draw_line(p - Vector2(arm, 0), p + Vector2(arm, 0), Color(1, 1, 1, 0.9), 1.5)
				overlay.draw_line(p - Vector2(0, arm), p + Vector2(0, arm), Color(1, 1, 1, 0.9), 1.5)
			"item":
				_diamond(p, size_px * 0.58, cfg.item_marker_color)
			"exit":
				var s := size_px * 0.7
				overlay.draw_rect(Rect2(p - Vector2(s, s * 0.35), Vector2(s * 2.0, s * 0.7)), Color(1, 1, 1, 0.85), true)
				overlay.draw_rect(Rect2(p - Vector2(s, s * 0.35), Vector2(s * 2.0, s * 0.7)), Color(0, 0, 0, 0.8), false, 1.0)
	_draw_player()

func _dot(p: Vector2, r: float, col: Color) -> void:
	overlay.draw_circle(p, r * 2.1, Color(col.r, col.g, col.b, 0.20)) # soft glow
	overlay.draw_circle(p, r + 1.6, Color(0, 0, 0, 0.85)) # dark outline
	overlay.draw_circle(p, r, col)
	overlay.draw_circle(p - Vector2(r * 0.25, r * 0.3), r * 0.35, Color(1, 1, 1, 0.35))

func _diamond(p: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
	var big := PackedVector2Array([p + Vector2(0, -r * 2.0), p + Vector2(r * 2.0, 0), p + Vector2(0, r * 2.0), p + Vector2(-r * 2.0, 0)])
	overlay.draw_colored_polygon(big, Color(col.r, col.g, col.b, 0.18))
	var ol := PackedVector2Array([p + Vector2(0, -r - 1.8), p + Vector2(r + 1.8, 0), p + Vector2(0, r + 1.8), p + Vector2(-r - 1.8, 0)])
	overlay.draw_colored_polygon(ol, Color(0, 0, 0, 0.85))
	overlay.draw_colored_polygon(pts, col)

func _draw_player() -> void:
	var p := uv_to_local(player_uv)
	var s: float = cfg.player_arrow_size
	# arrow pointing up in local space, then rotated: tip, right head, shaft, left head
	var local := PackedVector2Array([
		Vector2(0, -1.0), Vector2(0.62, -0.05), Vector2(0.24, -0.05), Vector2(0.24, 0.85),
		Vector2(-0.24, 0.85), Vector2(-0.24, -0.05), Vector2(-0.62, -0.05)])
	var xf := Transform2D(player_angle, p)
	var pts := PackedVector2Array()
	for q in local:
		pts.append(xf * (q * s * 0.5))
	var outline_w := maxf(2.0, s * 0.11)
	overlay.draw_circle(p, s * 0.75, Color(cfg.player_arrow_color.r, cfg.player_arrow_color.g, cfg.player_arrow_color.b, 0.16))
	overlay.draw_colored_polygon(pts, cfg.player_arrow_color)
	var closed := pts.duplicate()
	closed.append(pts[0])
	overlay.draw_polyline(closed, cfg.player_arrow_outline_color, outline_w, true)
