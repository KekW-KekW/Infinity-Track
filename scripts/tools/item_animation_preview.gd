extends Node3D
## Preview stage for item_animation_matcher.gd and stim_pack_use_animation.gd. A tool scene: nothing in the game loads it.
## Run scenes/tools/item_animation_preview.tscn from the editor (F6):
##   V            use an HP Stim-Pack (injection animation, then the gradual heal on the mock Health Bar)
##   Left / Right step through every weapon and item and play its matched clip
##   Space        replay the current clip          R  put the mock HP back to preview_start_hp
##   P            print the Item-to-Animation Audit Report to the Output panel
## Screenshots (writes PNGs into res://screenshots, then quits):
##   godot --path . res://scenes/tools/item_animation_preview.tscn --fixed-fps 20 -- capture=all
##   capture=stim | sheets | all      frames=1 also saves every frame of the stim sequence (for a GIF)      out=<folder>
##   closeup=1 frames the head and shoulders for the stim sequence
## The Health Bar, the STIMS plate and the timeline drawn here are stand-ins for this preview only.

const ItemAnimationMatcher := preload("res://scripts/item_animation_matcher.gd")
const StimPackUseAnimation := preload("res://scripts/stim_pack_use_animation.gd")

const NOMAD_PATH := "res://assets/spaceman_3d/spaceman_combat.glb"
const BLADE_PATH := "res://assets/weapons/laser_light_blade.glb"
const FONT_PATH := "res://fonts/frosty_ui.tres"
const STIM_ICON_PATH := "res://assets/ui/stim_pack_icon.png"

@export_group("Preview")
## Mock HP the preview starts from (out of 100), so the heal has room to show.
@export_range(1.0, 99.0, 1.0) var preview_start_hp: float = 42.0
@export var preview_stim_count: int = 3
## Space Nomad's height on the stage, metres.
@export var preview_character_height: float = 1.8
@export var accent_cyan: Color = Color(0.25, 0.9, 1.0)
@export var accent_magenta: Color = Color(1.0, 0.3, 0.85)
## Folder the capture modes write into.
@export var screenshot_dir: String = "res://screenshots"
## Small second view from behind, the angle the game camera uses.
@export var show_game_camera_inset: bool = true

const FLOOR_SHADER := """shader_type spatial;
uniform vec3 accent_a : source_color = vec3(0.25, 0.9, 1.0);
uniform vec3 accent_b : source_color = vec3(1.0, 0.3, 0.85);
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz;
	float r = length(p);
	// Deck plates with dark seams, a rivet in every corner and brushed streaks.
	vec2 g = p / 0.8;
	vec2 id = floor(g);
	vec2 f = fract(g);
	float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	float seam = smoothstep(0.0, 0.02, edge);
	float bevel = smoothstep(0.02, 0.07, edge);
	float tone = 0.7 + 0.3 * hash(id);
	float streak = 0.92 + 0.08 * sin(p.x * 160.0 + hash(id) * 6.28) * sin(p.y * 7.0 + hash(id + 2.0) * 6.28);
	vec3 base = vec3(0.06, 0.068, 0.085) * tone * streak;
	base *= mix(0.25, 1.0, seam) * mix(1.25, 1.0, bevel);
	vec2 c = abs(f - 0.5);
	float rivet = smoothstep(0.03, 0.018, length(c - vec2(0.43)));
	base = mix(base, vec3(0.16, 0.17, 0.2), rivet);
	// Tread strips on every other plate.
	float tread = step(0.5, hash(id + 9.0)) * step(0.72, fract(f.y * 9.0)) * step(0.14, f.x) * step(f.x, 0.86) * step(0.14, f.y) * step(f.y, 0.86);
	base *= 1.0 + tread * 0.5;
	// Neon rings around the mark the character stands on.
	float ang = atan(p.y, p.x) / TAU + 0.5;
	float ring1 = smoothstep(0.022, 0.0, abs(r - 1.25));
	float ring2 = smoothstep(0.012, 0.0, abs(r - 1.42)) * step(0.4, fract(ang * 48.0));
	float ring3 = smoothstep(0.03, 0.0, abs(r - 2.6)) * step(0.82, fract(ang * 12.0 + 0.04));
	float fade = smoothstep(8.5, 2.0, r);
	ALBEDO = base * fade;
	METALLIC = 0.9;
	ROUGHNESS = mix(0.28, 0.5, hash(id + 3.0)) + tread * 0.2;
	EMISSION = (accent_a * (ring1 * 2.4 + ring3 * 1.2) + accent_b * ring2 * 2.0) * fade;
}
"""

const WALL_SHADER := """shader_type spatial;
render_mode cull_front;
uniform vec3 accent_a : source_color = vec3(0.25, 0.9, 1.0);
uniform vec3 accent_b : source_color = vec3(1.0, 0.3, 0.85);
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	// Ribbed hangar wall: tall panels, a light slit in some seams, a service band low down.
	float u = UV.x * 44.0;
	float v = 1.0 - UV.y;
	float id = floor(u);
	float f = fract(u);
	float rib = smoothstep(0.0, 0.06, f) * smoothstep(1.0, 0.94, f);
	float tone = 0.6 + 0.4 * hash(vec2(id, 1.0));
	float rows = smoothstep(0.0, 0.03, fract(v * 7.0)) ;
	vec3 base = vec3(0.028, 0.034, 0.048) * tone * mix(0.4, 1.0, rib) * mix(0.55, 1.0, rows);
	float pick = hash(vec2(id, 7.0));
	float slit = smoothstep(0.08, 0.0, abs(f - 0.5)) * step(0.62, pick) * smoothstep(0.08, 0.2, v) * smoothstep(0.75, 0.45, v);
	vec3 slit_col = mix(accent_a, accent_b, step(0.82, pick));
	float band = smoothstep(0.012, 0.0, abs(v - 0.16)) * 0.6;
	ALBEDO = base;
	METALLIC = 0.6;
	ROUGHNESS = 0.55;
	EMISSION = slit_col * slit * 1.6 + accent_a * band * 0.5;
}
"""

const BLUEPRINT_SHADER := """shader_type canvas_item;
uniform vec2 cells = vec2(5.0, 4.0);
void fragment() {
	vec2 uv = UV;
	vec3 col = mix(vec3(0.045, 0.085, 0.14), vec3(0.03, 0.055, 0.1), uv.y);
	vec2 px = uv * vec2(1280.0, 720.0);
	float fine = max(step(0.94, fract(px.x / 16.0)), step(0.94, fract(px.y / 16.0)));
	col += fine * 0.012;
	vec2 cuv = fract(uv * cells);
	vec2 d = min(cuv, 1.0 - cuv) * vec2(1280.0, 720.0) / cells;
	float border = 1.0 - smoothstep(0.6, 1.6, min(d.x, d.y));
	col = mix(col, vec3(0.16, 0.3, 0.42), border * 0.9);
	COLOR = vec4(col, 1.0);
}
"""

const BLADE_SHADER := """shader_type spatial;
uniform sampler2D base_tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 glow_color = vec3(1.0, 0.1, 0.05);
void fragment() {
	vec4 c = texture(base_tex, UV);
	METALLIC = 0.58;
	ROUGHNESS = 0.36;
	float plasma_edge = smoothstep(0.52, 0.84, c.r) * smoothstep(0.18, 0.45, c.r - c.b);
	ALBEDO = mix(c.rgb, glow_color * c.r, plasma_edge);
	EMISSION = glow_color * c.r * plasma_edge * 2.25;
}
"""

## Draws the stand-in Health Bar, STIMS plate, timeline and captions.
class Hud extends Control:
	var font: Font
	var hp: float = 42.0
	var hp_max: float = 100.0
	var hp_pending: float = 0.0 # HP still on its way (ghost segment)
	var hp_gain_shown: float = 0.0
	var gain_alpha: float = 0.0
	var stims: int = 3
	var stims_max: int = 6
	var icon: Texture2D
	var timeline: Dictionary = {}
	var t: float = -1.0 # seconds since V, < 0 = idle
	var title: String = ""
	var subtitle: String = ""
	var status: String = ""
	var status_color: Color = Color.WHITE
	var phase: String = ""
	var help: String = ""
	var show_stim_ui: bool = true
	var inset_rect: Rect2 = Rect2()
	const GREEN := Color(0.3, 1.0, 0.22)
	const CYAN := Color(0.25, 0.9, 1.0)
	const PANEL := Color(0.03, 0.05, 0.08, 0.82)

	func _text(pos: Vector2, s: String, size: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
		draw_string_outline(font, pos, s, align, width, size, 4, Color(0, 0, 0, 0.75))
		draw_string(font, pos, s, align, width, size, col)

	func _panel(r: Rect2, border: Color) -> void:
		draw_rect(r, PANEL)
		draw_rect(r, Color(border.r, border.g, border.b, 0.55), false, 1.5)
		# Corner ticks.
		for c: Vector2 in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
			draw_rect(Rect2(c - Vector2(2, 2), Vector2(4, 4)), border)

	func _draw() -> void:
		if font == null:
			return
		var vp := size
		# ---- captions
		if title != "":
			_text(Vector2(36, 50), title, 30, Color(0.92, 0.98, 1.0))
		if subtitle != "":
			_text(Vector2(36, 78), subtitle, 16, Color(0.6, 0.85, 0.95))
		if status != "":
			var w := font.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 22.0
			var r := Rect2(Vector2(36, 90), Vector2(w, 26))
			draw_rect(r, Color(status_color.r, status_color.g, status_color.b, 0.18))
			draw_rect(r, status_color, false, 1.5)
			_text(r.position + Vector2(11, 19), status, 15, status_color)
		if help != "":
			_text(Vector2(36, vp.y - 22), help, 13, Color(0.55, 0.7, 0.8, 0.9))
		if inset_rect.size.x > 0.0:
			draw_rect(inset_rect.grow(2.0), Color(CYAN.r, CYAN.g, CYAN.b, 0.7), false, 2.0)
			_text(inset_rect.position + Vector2(8, 20), "GAME CAMERA", 13, CYAN)
		if not show_stim_ui:
			return
		# ---- Health Bar (stand-in)
		var bar := Rect2(Vector2(vp.x - 36 - 380, 34), Vector2(380, 26))
		_panel(bar.grow_individual(12, 26, 12, 12), Color(0.9, 0.25, 0.3))
		_text(bar.position + Vector2(0, -8), "HEALTH", 15, Color(1.0, 0.55, 0.55))
		_text(bar.position + Vector2(0, -8), "%d / %d" % [int(round(hp)), int(hp_max)], 15, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, bar.size.x)
		draw_rect(bar, Color(0.1, 0.02, 0.03))
		var frac := clampf(hp / hp_max, 0.0, 1.0)
		var pend := clampf((hp + hp_pending) / hp_max, 0.0, 1.0)
		if hp_pending > 0.01:
			draw_rect(Rect2(bar.position + Vector2(bar.size.x * frac, 0), Vector2(bar.size.x * (pend - frac), bar.size.y)), Color(GREEN.r, GREEN.g, GREEN.b, 0.22))
			draw_rect(Rect2(bar.position + Vector2(bar.size.x * pend - 2, -3), Vector2(2, bar.size.y + 6)), Color(GREEN.r, GREEN.g, GREEN.b, 0.8))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), Color(0.86, 0.14, 0.2))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y * 0.42)), Color(1.0, 0.42, 0.42, 0.55))
		if gain_alpha > 0.01 and hp_gain_shown > 0.0:
			# The part that has arrived so far glows green at its leading edge.
			var gw := bar.size.x * clampf(hp_gain_shown / hp_max, 0.0, 1.0)
			draw_rect(Rect2(bar.position + Vector2(bar.size.x * frac - gw, 0), Vector2(gw, bar.size.y)), Color(GREEN.r, GREEN.g, GREEN.b, 0.5 * gain_alpha))
			draw_rect(Rect2(bar.position + Vector2(bar.size.x * frac - 3, -4), Vector2(4, bar.size.y + 8)), Color(0.9, 1.0, 0.9, gain_alpha))
			_text(bar.position + Vector2(0, bar.size.y + 24), "+%d HP" % int(round(hp_gain_shown)), 20, Color(GREEN.r, GREEN.g, GREEN.b, gain_alpha), HORIZONTAL_ALIGNMENT_RIGHT, bar.size.x)
		for i in 9:
			var x := bar.position.x + bar.size.x * float(i + 1) / 10.0
			draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), Color(0, 0, 0, 0.35), 1.0)
		draw_rect(bar, Color(1, 1, 1, 0.5), false, 1.5)
		# ---- STIMS plate (stand-in), bottom right like the game's
		var plate := Rect2(Vector2(vp.x - 36 - 230, vp.y - 36 - 64), Vector2(230, 64))
		_panel(plate, GREEN)
		if icon != null:
			draw_texture_rect(icon, Rect2(plate.position + Vector2(6, 4), Vector2(56, 56)), false)
		_text(plate.position + Vector2(68, 26), "STIMS: %d/%d" % [stims, stims_max], 18, Color.WHITE)
		for i in stims_max:
			var pip := Rect2(plate.position + Vector2(68 + i * 20, 36), Vector2(14, 18))
			draw_rect(pip, GREEN if i < stims else Color(0.12, 0.2, 0.14))
			draw_rect(pip, Color(0, 0, 0, 0.6), false, 1.0)
		var key := Rect2(plate.position + Vector2(plate.size.x - 34, 8), Vector2(26, 26))
		draw_rect(key, Color(0.9, 1.0, 0.9, 0.12))
		draw_rect(key, Color(0.9, 1.0, 0.9, 0.8), false, 1.5)
		_text(key.position + Vector2(0, 20), "V", 16, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, key.size.x)
		# ---- timeline
		if timeline.is_empty():
			return
		var total: float = float(timeline["heal_end"])
		var tl := Rect2(Vector2(vp.x * 0.5 - 330, vp.y - 36 - 64), Vector2(660, 64))
		_panel(tl, CYAN)
		var lane := Rect2(tl.position + Vector2(16, 30), Vector2(tl.size.x - 32, 12))
		var x_of := func(sec: float) -> float: return lane.position.x + lane.size.x * clampf(sec / total, 0.0, 1.0)
		var x_inj: float = x_of.call(float(timeline["inject"]))
		var x_end: float = x_of.call(float(timeline["anim_end"]))
		var x_heal: float = x_of.call(float(timeline["heal_start"]))
		draw_rect(Rect2(lane.position, Vector2(x_end - lane.position.x, lane.size.y)), Color(CYAN.r, CYAN.g, CYAN.b, 0.55))
		draw_rect(Rect2(Vector2(x_end, lane.position.y), Vector2(x_heal - x_end, lane.size.y)), Color(0.5, 0.55, 0.6, 0.4))
		draw_rect(Rect2(Vector2(x_heal, lane.position.y), Vector2(lane.end.x - x_heal, lane.size.y)), Color(GREEN.r, GREEN.g, GREEN.b, 0.6))
		draw_rect(Rect2(Vector2(x_inj - 1.5, lane.position.y - 5), Vector2(3, lane.size.y + 10)), Color.WHITE)
		_text(Vector2(lane.position.x, tl.position.y + 21), "INJECT ANIMATION  %.2fs" % float(timeline["anim_end"]), 12, CYAN)
		_text(Vector2(x_heal, tl.position.y + 21), "GRADUAL HEAL  %.2fs" % (total - float(timeline["heal_start"])), 12, GREEN)
		_text(Vector2(x_inj - 40, tl.end.y - 6), "NEEDLE IN", 11, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 80)
		_text(Vector2(x_end - 6, tl.end.y - 6), "+%.2fs" % (float(timeline["heal_start"]) - float(timeline["anim_end"])), 11, Color(0.75, 0.8, 0.85))
		if t >= 0.0:
			var xp: float = x_of.call(t)
			draw_rect(Rect2(Vector2(xp - 1, tl.position.y + 4), Vector2(2, tl.size.y - 8)), Color(1.0, 0.95, 0.4))
			_text(Vector2(tl.end.x - 150, tl.end.y - 6), "t = %.2fs  %s" % [minf(t, total), phase], 11, Color(1.0, 0.95, 0.4), HORIZONTAL_ALIGNMENT_RIGHT, 140)
		else:
			_text(Vector2(tl.end.x - 150, tl.end.y - 6), "PRESS V", 11, Color(1.0, 0.95, 0.4), HORIZONTAL_ALIGNMENT_RIGHT, 140)

var matcher: Node
var stim: Node
var hud: Hud
var font: Font
var nomad: Node3D
var nomad_anim: AnimationPlayer
var main_cam: Camera3D
var _item_ids: PackedStringArray = PackedStringArray()
var _item_at: int = -1
var _hp: float = 42.0
var _stims: int = 3
var _stim_t: float = -1.0
var _gain: float = 0.0
var _gain_alpha: float = 0.0
var _capturing: bool = false
var _args: Dictionary = {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	font = load(FONT_PATH) as Font if ResourceLoader.exists(FONT_PATH) else ThemeDB.fallback_font
	_hp = preview_start_hp
	_stims = preview_stim_count
	matcher = ItemAnimationMatcher.new()
	matcher.name = "ItemAnimationMatcher"
	add_child(matcher)
	for row in ItemAnimationMatcher.CATALOG:
		_item_ids.append(String(row["id"]))
	var mode := String(_args.get("capture", ""))
	if mode != "":
		_capturing = true
		_run_capture(mode)
		return
	_build_stage()
	_spawn_hero()
	_build_hud()
	hud.help = "V  use Stim-Pack      Left / Right  next weapon or item      Space  replay      R  reset HP      P  print audit report"
	print(matcher.build_report())

# ---------------------------------------------------------------- stage

## `canvas_background`: 2D layers below 0 are drawn behind the 3D scene (the sheets' blueprint grid).
func _environment(glow: bool, canvas_background: bool = false) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS if canvas_background else Environment.BG_COLOR
	env.background_canvas_max_layer = -1
	env.background_color = Color(0.012, 0.016, 0.026)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.42, 0.6)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = glow
	env.glow_intensity = 0.9
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.9
	env.fog_enabled = not canvas_background
	env.fog_light_color = Color(0.03, 0.06, 0.1)
	env.fog_density = 0.018
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

func _build_stage() -> void:
	_environment(true)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(20, 20)
	var floor_mat := ShaderMaterial.new()
	floor_mat.shader = _shader(FLOOR_SHADER)
	floor_mat.set_shader_parameter(&"accent_a", accent_cyan)
	floor_mat.set_shader_parameter(&"accent_b", accent_magenta)
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "DeckFloor"
	floor_mi.mesh = floor_mesh
	floor_mi.material_override = floor_mat
	add_child(floor_mi)
	var wall_mesh := CylinderMesh.new()
	wall_mesh.top_radius = 9.0
	wall_mesh.bottom_radius = 9.0
	wall_mesh.height = 9.0
	wall_mesh.radial_segments = 64
	wall_mesh.cap_top = false
	wall_mesh.cap_bottom = false
	var wall_mat := ShaderMaterial.new()
	wall_mat.shader = _shader(WALL_SHADER)
	wall_mat.set_shader_parameter(&"accent_a", accent_cyan)
	wall_mat.set_shader_parameter(&"accent_b", accent_magenta)
	var wall := MeshInstance3D.new()
	wall.name = "HangarWall"
	wall.mesh = wall_mesh
	wall.material_override = wall_mat
	wall.position.y = 4.5
	add_child(wall)
	# Key from the front left, cyan and magenta rims from behind (the concept sheets' palette).
	var key := SpotLight3D.new()
	key.name = "KeyLight"
	key.position = Vector3(-2.6, 4.2, 3.6)
	key.light_color = Color(1.0, 0.95, 0.88)
	key.light_energy = 9.0
	key.spot_range = 12.0
	key.spot_angle = 34.0
	key.shadow_enabled = true
	add_child(key)
	key.look_at(Vector3(0, 0.9, 0))
	for spec: Array in [[Vector3(2.4, 2.3, -2.2), accent_cyan, 5.0], [Vector3(-2.6, 1.9, -1.9), accent_magenta, 4.2], [Vector3(2.2, 0.9, 2.6), Color(0.6, 0.75, 1.0), 1.2]]:
		var rim := OmniLight3D.new()
		rim.position = spec[0]
		rim.light_color = spec[1]
		rim.light_energy = spec[2]
		rim.omni_range = 6.5
		add_child(rim)
	main_cam = Camera3D.new()
	main_cam.name = "PreviewCamera"
	main_cam.fov = 38.0
	add_child(main_cam)
	if _args.has("closeup"):
		_frame_camera(Vector3(0.95, 1.72, 1.55), Vector3(0.08, 1.5, 0.0)) # head and shoulders
	else:
		_frame_camera(Vector3(1.75, 1.55, 3.55), Vector3(0.0, 1.02, 0.0))
	main_cam.current = true
	if show_game_camera_inset:
		_build_inset()

func _frame_camera(from: Vector3, at: Vector3) -> void:
	main_cam.position = from
	main_cam.look_at(at)

var _inset: SubViewportContainer

func _build_inset() -> void:
	var layer := CanvasLayer.new()
	layer.name = "InsetLayer"
	layer.layer = 1
	add_child(layer)
	_inset = SubViewportContainer.new()
	_inset.stretch = true
	_inset.position = Vector2(36, 134)
	_inset.size = Vector2(300, 300)
	layer.add_child(_inset)
	var sv := SubViewport.new()
	sv.size = Vector2i(300, 300)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_inset.add_child(sv)
	var cam := Camera3D.new()
	cam.fov = 48.0
	sv.add_child(cam)
	# Over the shoulder from behind, like the game's spring-arm camera.
	cam.position = Vector3(-0.55, 2.25, -3.3)
	cam.look_at(Vector3(0.0, 1.15, 0.4))
	cam.current = true

func _shader(code: String) -> Shader:
	var s := Shader.new()
	s.code = code
	return s

# ---------------------------------------------------------------- character

## One Space Nomad, feet on y = 0, scaled to `height`, facing +Z. Returns the wrapper; the model is its first child.
func _make_nomad(height: float, with_blade: bool) -> Node3D:
	var holder := Node3D.new()
	var ps: PackedScene = load(NOMAD_PATH) as PackedScene if ResourceLoader.exists(NOMAD_PATH) else null
	if ps == null:
		push_warning("item_animation_preview: %s is missing" % NOMAD_PATH)
		return holder
	var model := ps.instantiate() as Node3D
	holder.add_child(model)
	var skel := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		var lo := INF
		var hi := -INF
		for i in skel.get_bone_count():
			var y := skel.get_bone_global_rest(i).origin.y
			lo = minf(lo, y)
			hi = maxf(hi, y)
		var s := height / maxf((hi - lo) * 1.17, 0.001)
		model.scale = Vector3.ONE * s
		model.position.y = -lo * s
		if with_blade:
			_mount_blade(skel)
	return holder

## The Laser Light Blade in the right hand, with the same mount numbers player.gd uses.
func _mount_blade(skel: Skeleton3D) -> void:
	var ps: PackedScene = load(BLADE_PATH) as PackedScene if ResourceLoader.exists(BLADE_PATH) else null
	var hand := -1
	for i in skel.get_bone_count():
		var low := skel.get_bone_name(i).to_lower()
		if low.ends_with("righthand"):
			hand = i
	if ps == null or hand < 0:
		return
	var att := BoneAttachment3D.new()
	att.name = "RightHandAttachment"
	skel.add_child(att)
	att.bone_name = skel.get_bone_name(hand)
	var mount := Node3D.new()
	mount.position = Vector3(0.012, 0.036, 0.012)
	mount.rotation_degrees = Vector3(0.0, 20.0, -100.0)
	mount.scale = Vector3.ONE * 0.40
	att.add_child(mount)
	var blade := ps.instantiate() as Node3D
	blade.rotation.z = deg_to_rad(-23.4)
	blade.position = Vector3(-0.042, 0.432, 0.0)
	mount.add_child(blade)
	var sh := _shader(BLADE_SHADER)
	for mi: MeshInstance3D in blade.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var orig := mi.get_active_material(s) as StandardMaterial3D
			if orig != null and orig.albedo_texture != null:
				var sm := ShaderMaterial.new()
				sm.shader = sh
				sm.set_shader_parameter(&"base_tex", orig.albedo_texture)
				mi.set_surface_override_material(s, sm)

func _spawn_hero() -> void:
	var holder := _make_nomad(preview_character_height, true)
	holder.name = "SpaceNomad"
	holder.rotation.y = deg_to_rad(8.0)
	add_child(holder)
	nomad = holder.get_child(0) as Node3D if holder.get_child_count() > 0 else null
	nomad_anim = nomad.find_child("AnimationPlayer", true, false) as AnimationPlayer if nomad != null else null
	matcher.build_index(nomad_anim)
	_play_idle()
	stim = StimPackUseAnimation.new()
	stim.name = "StimPackUseAnimation"
	add_child(stim)
	stim.setup(nomad)
	stim.heal_sink = _on_heal
	stim.use_started.connect(func() -> void:
		_stims = maxi(_stims - 1, 0)
		_stim_t = 0.0
		_gain = 0.0)
	stim.use_finished.connect(func() -> void: _stim_t = -1.0)

func _play_idle() -> void:
	if nomad_anim == null:
		return
	for n: String in ["sword_idle", "idle"]:
		if nomad_anim.has_animation(n):
			nomad_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
			nomad_anim.play(n, 0.2)
			return

func _on_heal(amount: float) -> void:
	_hp = minf(_hp + amount, 100.0)
	_gain += amount
	_gain_alpha = 1.0

# ---------------------------------------------------------------- hud

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "PreviewHud"
	layer.layer = 2
	add_child(layer)
	hud = Hud.new()
	hud.font = font
	hud.icon = load(STIM_ICON_PATH) as Texture2D if ResourceLoader.exists(STIM_ICON_PATH) else null
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hud)
	hud.title = "HP STIM-PACK"
	hud.subtitle = "use animation + gradual heal (preview only, not in the game)"
	if _inset != null:
		hud.inset_rect = Rect2(_inset.position, _inset.size)

func _process(delta: float) -> void:
	if hud == null:
		return
	if _stim_t >= 0.0:
		_stim_t += delta
	_gain_alpha = maxf(_gain_alpha - delta * 0.9, 0.0) if (stim == null or not stim.is_busy() or _stim_t > float(stim.get_timeline()["heal_end"])) else _gain_alpha
	hud.hp = _hp
	hud.stims = _stims
	hud.hp_gain_shown = _gain
	hud.gain_alpha = _gain_alpha
	if stim != null:
		var tl: Dictionary = stim.get_timeline()
		hud.timeline = tl
		hud.t = _stim_t if stim.is_busy() else -1.0
		hud.hp_pending = maxf(float(stim.stim_heal_amount) - _gain, 0.0) if stim.is_busy() else 0.0
		if _stim_t < 0.0:
			hud.phase = ""
		elif _stim_t < float(tl["inject"]):
			hud.phase = "DRAW"
		elif _stim_t < float(tl["anim_end"]):
			hud.phase = "INJECT"
		elif _stim_t < float(tl["heal_start"]):
			hud.phase = "WAIT"
		elif _stim_t < float(tl["heal_end"]):
			hud.phase = "HEALING"
		else:
			hud.phase = "DONE"
	hud.queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if _capturing or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match (event as InputEventKey).keycode:
		KEY_V:
			_use_stim()
		KEY_RIGHT:
			_show_item(_item_at + 1)
		KEY_LEFT:
			_show_item(_item_at - 1)
		KEY_SPACE:
			_show_item(_item_at)
		KEY_R:
			_hp = preview_start_hp
			_stims = preview_stim_count
			_gain = 0.0
		KEY_P:
			print(matcher.build_report())

func _use_stim() -> void:
	if stim == null or stim.is_busy() or _stims <= 0 or _hp >= 100.0:
		return
	hud.title = "HP STIM-PACK"
	hud.subtitle = "use animation + gradual heal (preview only, not in the game)"
	hud.status = ""
	hud.show_stim_ui = true
	_play_idle()
	stim.use()

## Plays one catalog item's matched clip on the hero and captions it.
func _show_item(index: int) -> void:
	if _item_ids.is_empty() or nomad_anim == null:
		return
	_item_at = wrapi(index, 0, _item_ids.size())
	var id := _item_ids[_item_at]
	var row: Dictionary = matcher.catalog_row(id)
	var m: Dictionary = matcher.get_match(id)
	hud.title = String(row.get("name", id)).to_upper()
	hud.subtitle = _clip_caption(m)
	hud.status = String(m["status"]).to_upper()
	hud.status_color = _status_color(String(m["status"]))
	if id == "hp_stim_pack":
		_use_stim()
		return
	var dur: float = matcher.play_item_animation(id, nomad_anim)
	if dur > 0.0:
		await get_tree().create_timer(dur + 0.05).timeout
		if _item_ids[_item_at] == id and not nomad_anim.is_playing():
			_play_idle()

func _clip_caption(m: Dictionary) -> String:
	if String(m["clip"]) == "":
		return String(m["wants"]) if String(m["wants"]) != "" else "no animation"
	return "%s  x%.2f   %s, %s" % [m["clip"], float(m["speed"]), m["kind"], m["pack"]]

func _status_color(status: String) -> Color:
	match status:
		"matched":
			return Color(0.3, 1.0, 0.45)
		"stand-in":
			return Color(1.0, 0.78, 0.25)
		"none needed":
			return Color(0.6, 0.75, 0.9)
	return Color(1.0, 0.35, 0.35)

# ---------------------------------------------------------------- capture

func _out_dir() -> String:
	var d := String(_args.get("out", screenshot_dir))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d))
	return d

## The frame that was just drawn.
func _grab() -> Image:
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()

func _save(img: Image, file_name: String, quiet: bool = false) -> void:
	var path := _out_dir().path_join(file_name)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var err := img.save_png(path)
	if not quiet or err != OK:
		print("item_animation_preview: ", "saved " if err == OK else "FAILED ", path)

func _shot(file_name: String) -> void:
	_save(await _grab(), file_name)

func _run_capture(mode: String) -> void:
	if mode in ["stim", "all"]:
		await _capture_stim()
	if mode in ["sheets", "all"]:
		await _capture_sheets()
	var report_path := _out_dir().path_join("item_animation_audit_report.md")
	print("item_animation_preview: report ", "saved " if matcher.save_report(report_path) == OK else "FAILED ", report_path)
	get_tree().quit()

## The whole stim sequence. Run with --fixed-fps so every rendered frame is one even step of game time.
func _capture_stim() -> void:
	_build_stage()
	_spawn_hero()
	_build_hud()
	if stim == null:
		return
	var tl: Dictionary = stim.get_timeline()
	var d: float = tl["anim_end"]
	var stills := [
		[-0.2, "01_ready"], [d * 0.22, "02_draw"], [float(tl["inject"]) - 0.06, "03_raise"], [float(tl["inject"]) + 0.05, "04_needle_in"],
		[d * 0.8, "05_dose_empty"], [float(tl["heal_start"]) + 0.1, "06_heal_starts"], [float(tl["heal_start"]) + 0.3, "07_heal_halfway"],
		[float(tl["heal_end"]) + 0.02, "08_heal_done"], [float(tl["heal_end"]) + 0.5, "09_after"],
	]
	var save_frames := _args.has("frames")
	var clock := -0.5
	var used := false
	var next := 0
	var frame := 0
	var last := float(tl["heal_end"]) + 0.75
	while clock < last:
		await get_tree().process_frame
		if not used:
			clock += get_process_delta_time()
			if clock >= 0.0:
				used = true
				stim.use()
		# One grab per rendered frame, so the stills and the frame sequence stay in step with the stim's own clock.
		var img: Image = await _grab()
		if used:
			clock = _stim_t if _stim_t >= 0.0 else clock + get_process_delta_time()
		if save_frames:
			_save(img, "item_anim_stim_frames/frame_%03d.png" % frame, true)
			frame += 1
		while next < stills.size() and clock >= float(stills[next][0]):
			_save(img, "item_anim_stim_%s.png" % stills[next][1])
			next += 1
	for c in get_children():
		if c != matcher:
			c.queue_free()
	hud = null
	stim = null
	await get_tree().process_frame

## One page per group: every item's Space Nomad frozen at the hit point of its matched clip.
func _capture_sheets() -> void:
	_environment(false, true)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 28, 0)
	sun.light_energy = 1.5
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10, -150, 0)
	fill.light_color = accent_cyan
	fill.light_energy = 0.9
	add_child(fill)
	var pages := [
		["melee", "item_anim_sheet_1_melee.png", 5, 4, ""],
		["ranged", "item_anim_sheet_2_ranged.png", 6, 5, "SHEET 2: THROWN / RANGED / ORDNANCE"],
		["game_weapon,item", "item_anim_sheet_3_items.png", 5, 2, "GAME WEAPONS + ITEMS"],
	]
	# The index needs the native clip list once.
	var probe := _make_nomad(1.0, false)
	add_child(probe)
	var probe_ap := probe.find_child("AnimationPlayer", true, false) as AnimationPlayer
	matcher.build_index(probe_ap)
	probe.queue_free()
	for page: Array in pages:
		var groups := String(page[0]).split(",")
		var rows: Array[Dictionary] = []
		for row in ItemAnimationMatcher.CATALOG:
			if String(row["group"]) in groups:
				rows.append(row)
		await _render_sheet(rows, String(page[1]), int(page[2]), int(page[3]), String(page[4]))

func _render_sheet(rows: Array[Dictionary], file_name: String, cols: int, lines: int, heading: String) -> void:
	var root := Node3D.new()
	add_child(root)
	var back := CanvasLayer.new()
	back.layer = -5
	root.add_child(back)
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg_mat := ShaderMaterial.new()
	var bg_shader := Shader.new()
	bg_shader.code = BLUEPRINT_SHADER
	bg_mat.shader = bg_shader
	bg_mat.set_shader_parameter(&"cells", Vector2(cols, lines))
	bg.material = bg_mat
	back.add_child(bg)
	var front := CanvasLayer.new()
	front.layer = 3
	root.add_child(front)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var vp := Vector2(get_viewport().get_visible_rect().size)
	var cell_h := 2.9
	cam.size = cell_h * lines
	cam.position = Vector3(0, 0, 20)
	cam.near = 0.5
	cam.far = 60.0
	root.add_child(cam)
	cam.current = true
	var cell_w := cell_h * lines * (vp.x / vp.y) / cols
	var cell_px := Vector2(vp.x / cols, vp.y / lines)
	for i in rows.size():
		var row := rows[i]
		var cx := i % cols
		var cy := i / cols
		var m: Dictionary = matcher.get_match(String(row["id"]))
		var holder := _make_nomad(1.9, String(row["group"]) in ["melee", "game_weapon"])
		holder.position = Vector3((cx + 0.5 - cols * 0.5) * cell_w + minf(cell_w * 0.27, cell_w * 0.5 - 0.8), (lines * 0.5 - cy - 1.0) * cell_h + 0.3, 0.0)
		holder.rotation.y = deg_to_rad(28.0)
		root.add_child(holder)
		var ap := holder.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap != null:
			matcher.bind_to(ap)
			var play_name: StringName = matcher.playable_name(String(m["clip"]), ap)
			if play_name == &"":
				play_name = &"idle"
			if ap.has_animation(play_name):
				ap.play(play_name)
				ap.seek(ap.get_animation(play_name).length * clampf(float(m["hit_point"]), 0.0, 0.98), true)
				ap.pause()
		# Caption, top left of the cell like the concept sheets.
		var origin := Vector2(cx * cell_px.x + 10.0, cy * cell_px.y + 8.0)
		var num := ("%d. " % int(row["no"])) if int(row["no"]) > 0 else ""
		_label(front, origin, (num + String(row["name"])).to_upper(), 13, Color(0.93, 0.98, 1.0), cell_px.x - 16.0)
		var clip_line := ("%s  x%.2f" % [m["clip"], float(m["speed"])]) if String(m["clip"]) != "" else "no body animation"
		_label(front, origin + Vector2(0, cell_px.y - 58.0), clip_line, 11, Color(0.6, 0.9, 1.0), cell_px.x - 16.0)
		var src_line := ("%s: %s" % [m["kind"], m["pack"]]) if String(m["clip"]) != "" else String(m["wants"])
		_label(front, origin + Vector2(0, cell_px.y - 42.0), src_line, 10, Color(0.62, 0.72, 0.82), cell_px.x - 16.0)
		var chip := _label(front, origin + Vector2(0, cell_px.y - 25.0), "KNOCKBACK " + String(row["knockback"]).to_upper() + "   " + String(m["status"]).to_upper(), 10, _status_color(String(m["status"])), cell_px.x - 16.0)
		chip.add_theme_constant_override("outline_size", 3)
	if heading != "" and rows.size() < cols * lines:
		# Spare cells at the end of the page hold the heading and the status key.
		var spare := Vector2((rows.size() % cols) * cell_px.x + 14.0, (rows.size() / cols) * cell_px.y + 12.0)
		_label(front, spare, heading, 13, Color(0.93, 0.98, 1.0), vp.x - spare.x - 14.0)
		_label(front, spare + Vector2(0, 26), "MATCHED  first-choice clip that suits the motion", 11, _status_color("matched"), 400.0)
		_label(front, spare + Vector2(0, 44), "STAND-IN  plays a usable clip, wants its own", 11, _status_color("stand-in"), 400.0)
		_label(front, spare + Vector2(0, 62), "NONE NEEDED  no body animation by design", 11, _status_color("none needed"), 400.0)
	for i in 4:
		await get_tree().process_frame
	await _shot(file_name)
	root.queue_free()
	await get_tree().process_frame

func _label(parent: Node, pos: Vector2, text: String, size: int, col: Color, width: float, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.size = Vector2(width, 0.0)
	l.horizontal_alignment = align
	l.clip_text = true
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 4)
	parent.add_child(l)
	return l
