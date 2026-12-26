extends RefCounted
## Graphics Pass extras shared by the Black Knight Hall and the Lost City (pair 15). Additive to graphics_kit.gd: a puddle / shallow
## water shader (depth colour, fresnel sheen, animated normals, foam at the rim, refraction), a noise-displaced drift mesh (decorative
## snow / dust heaps a few cm high) and small helpers. Visual only: no collision, no physics layer, never touches gameplay.

const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")

const PUDDLE_SHADER := """shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 deep_color : source_color = vec4(0.03, 0.05, 0.07, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.12, 0.17, 0.2, 1.0);
uniform vec4 foam_color : source_color = vec4(0.8, 0.85, 0.9, 1.0);
uniform vec4 sky_color : source_color = vec4(0.5, 0.55, 0.65, 1.0);
uniform float flow_speed = 0.03;
uniform float ripple_strength = 0.6;
uniform float foam_amount = 0.5;
uniform float refraction = 0.3;
uniform float opacity = 0.88;
uniform float seed = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float n0 = texture(noise_tex, UV * 1.6 + vec2(seed)).r;
	float rim = length(p) + (n0 - 0.5) * 0.55;
	float mask = 1.0 - smoothstep(0.62, 0.92, rim);
	float edge = smoothstep(0.34, 0.62, rim) * mask;
	vec2 t = vec2(TIME * flow_speed, TIME * flow_speed * 0.6);
	vec3 na = texture(normal_tex, UV * 3.0 + t + vec2(seed)).rgb * 2.0 - 1.0;
	vec3 nb = texture(normal_tex, UV * 5.5 - t * 1.3).rgb * 2.0 - 1.0;
	vec3 nm = normalize(vec3((na.xy + nb.xy) * ripple_strength, 1.0));
	NORMAL_MAP = nm * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
	float depth = clamp(1.0 - rim, 0.0, 1.0);
	vec3 base = mix(shallow_color.rgb, deep_color.rgb, depth);
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	vec3 behind = textureLod(screen_tex, SCREEN_UV + nm.xy * refraction * 0.04, 0.0).rgb;
	float foam = edge * foam_amount * smoothstep(0.35, 0.8, n0 + 0.2 * na.x);
	ALBEDO = mix(base, behind, 0.35 * (1.0 - fres)) + foam_color.rgb * foam * 0.22;
	EMISSION = sky_color.rgb * fres * 0.14;
	ROUGHNESS = mix(0.04, 0.35, foam);
	METALLIC = 0.0;
	SPECULAR = 0.9;
	ALPHA = clamp((mask * opacity) + foam * 0.5 * mask, 0.0, 1.0);
}
"""

static var _tex_cache: Dictionary = {}

## Seamless noise as a texture (cached): the puddle's outline / foam mask (normal = false) or its ripple normal map (true).
static func noise_texture(seed_: int, normal: bool) -> ImageTexture:
	var key := "%d_%s" % [seed_, str(normal)]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.035
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 4
	var img := n.get_seamless_image(128, 128, false)
	if normal:
		img.bump_map_to_normal_map(6.0)
	var t := ImageTexture.create_from_image(img)
	_tex_cache[key] = t
	return t

## preset keys (all optional): deep, shallow, foam (Colors), sky (Color, the fake reflection tint), flow, ripple, foam_amount,
## refraction, opacity. Quality scaling: tier 1 = no refraction / fewer ripples.
static func puddle_material(c: Dictionary, preset: Dictionary, seed_: int) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = PUDDLE_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("noise_tex", noise_texture(seed_ + 3, false))
	m.set_shader_parameter("normal_tex", noise_texture(seed_ + 7, true))
	m.set_shader_parameter("seed", float(seed_ % 17) * 0.37)
	m.set_shader_parameter("deep_color", preset.get("deep", Color(0.03, 0.05, 0.07)))
	m.set_shader_parameter("shallow_color", preset.get("shallow", Color(0.12, 0.17, 0.2)))
	m.set_shader_parameter("foam_color", preset.get("foam", Color(0.8, 0.85, 0.9)))
	m.set_shader_parameter("sky_color", preset.get("sky", Color(0.5, 0.55, 0.65)))
	m.set_shader_parameter("flow_speed", float(preset.get("flow", 0.03)))
	m.set_shader_parameter("ripple_strength", float(preset.get("ripple", 0.6)))
	m.set_shader_parameter("foam_amount", float(preset.get("foam_amount", 0.5)))
	m.set_shader_parameter("refraction", float(preset.get("refraction", 0.3)) * (0.0 if int(c["graphics_quality_tier"]) < 2 else 1.0))
	m.set_shader_parameter("opacity", float(preset.get("opacity", 0.88)))
	return m

## A shallow puddle: a flat quad (no collision) lying `lift` metres above the floor point `at` (global). Returns the mesh node.
static func puddle(parent: Node3D, c: Dictionary, at_global: Vector3, radius: float, preset: Dictionary, seed_: int, lift: float = 0.014) -> MeshInstance3D:
	if parent == null or not GKit.enabled(c):
		return null
	var mi := MeshInstance3D.new()
	mi.name = "GPPuddle"
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.0, radius * 2.0)
	mi.mesh = pm
	mi.material_override = puddle_material(c, preset, seed_)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 45.0
	mi.visibility_range_end_margin = 6.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(mi)
	mi.global_position = at_global + Vector3(0.0, lift, 0.0)
	mi.rotation.y = float(seed_ % 628) * 0.01
	return mi

## Noise-displaced heap: a grid whose height is multi-octave noise (displace_octaves) shaped by a smooth falloff so the rim lies flat
## on the floor. `height` is the tallest point in metres (already multiplied by displace_strength by the caller). Decorative only.
static func drift_mesh(seed_: int, size: Vector2, height: float, octaves: int = 4, res: int = 26) -> ArrayMesh:
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.9
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = clampi(octaves, 1, 6)
	var pts: Array[Vector3] = []
	for j in res + 1:
		for i in res + 1:
			var u := float(i) / res
			var v := float(j) / res
			var fx := u * 2.0 - 1.0
			var fz := v * 2.0 - 1.0
			var fall := clampf(1.0 - (fx * fx + fz * fz), 0.0, 1.0)
			fall = fall * fall * (3.0 - 2.0 * fall)
			var h := (0.55 + 0.45 * n.get_noise_2d(u * 3.1, v * 3.1)) * fall * height
			pts.append(Vector3(fx * size.x * 0.5, h, fz * size.y * 0.5))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in res:
		for i in res:
			var a := j * (res + 1) + i
			var b := a + res + 1
			for idx: int in [a, a + 1, b, a + 1, b + 1, b]:
				st.set_uv(Vector2(pts[idx].x, pts[idx].z) * 0.6)
				st.add_vertex(pts[idx])
	st.generate_normals()
	return st.commit()

## A plain PBR surface for decorative heaps and chips (noise albedo / normal / roughness / AO through the shared kit). `cls` is a
## graphics_kit PBR class ("stone", "mud", ...); `col` the base colour.
static func pbr_surface(car: Object, c: Dictionary, cls: String, col: Color, rough: float = 0.85, extra: Dictionary = {}) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	GKit._pbr_apply(GKit.make_sdk(car, c), m, cls, extra)
	return m

static func getf(car: Object, key: String, fallback: float) -> float:
	var v: Variant = car.get(key)
	return float(v) if v != null else fallback
