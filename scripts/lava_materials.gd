extends RefCounted
## Lava Car (lava_car_1) materials. Every surface is a procedural PBR shader or a textured StandardMaterial3D built from
## seamless FastNoiseLite textures, made once per game and shared (static cache), so nothing in the car is a flat colour:
##   lava surface (drifting crust plates over molten cracks), lava falls (scrolling streaks, ragged edges), basalt rock
##   (triplanar albedo, height bump, glowing magma veins that get hotter near the lava), riveted steel plating (seams, rivets,
##   rust, soot), floor grating (cut-out holes so the lava glows through), hazard trim, enemy crust and the slam warning ring.
## Used by lava_car_1.gd, lava_cavern_builder.gd and lava_enemy.gd.

const LAVA_Y_DEFAULT := -1.1

static var _cache: Dictionary = {}

# ---------------------------------------------------------------- noise textures

static func _noise(key: String, type: int, freq: float, size: int = 512, octaves: int = 4, cell_return: int = -1) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = type
	n.frequency = freq
	n.seed = absi(hash(key)) % 100000
	n.fractal_octaves = octaves
	if cell_return >= 0:
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
		n.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
		n.cellular_return_type = cell_return
		n.cellular_jitter = 0.95
	return n

static func _tex(key: String, type: int, freq: float, size: int = 512, octaves: int = 4, cell_return: int = -1, ramp: Gradient = null, normal_map: bool = false, bump: float = 8.0) -> NoiseTexture2D:
	if _cache.has(key):
		return _cache[key]
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = _noise(key, type, freq, size, octaves, cell_return)
	if ramp != null:
		t.color_ramp = ramp
	if normal_map:
		t.as_normal_map = true
		t.bump_strength = bump
	_cache[key] = t
	return t

## Smooth fbm (0..1).
static func fbm_tex() -> NoiseTexture2D:
	return _tex("lava_fbm", FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.012, 512, 5)

## Fine grain fbm (0..1).
static func grain_tex() -> NoiseTexture2D:
	return _tex("lava_grain", FastNoiseLite.TYPE_SIMPLEX, 0.045, 256, 3)

## Cellular edges: ~0 on cell borders (cracks), larger inside the cells (plates).
static func cells_tex() -> NoiseTexture2D:
	return _tex("lava_cells", FastNoiseLite.TYPE_CELLULAR, 0.022, 512, 1, FastNoiseLite.RETURN_DISTANCE2_SUB)

static func _ramp(offsets: PackedFloat32Array, colors: PackedColorArray) -> Gradient:
	var g := Gradient.new()
	g.offsets = offsets
	g.colors = colors
	return g

# ---------------------------------------------------------------- lava surface

const LAVA_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform sampler2D fbm : repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D cells : repeat_enable, filter_linear_mipmap;
uniform vec3 hot_color : source_color = vec3(1.0, 0.26, 0.03);
uniform vec3 core_color : source_color = vec3(1.0, 0.62, 0.16);
uniform vec3 crust_color : source_color = vec3(0.06, 0.035, 0.03);
uniform float emission_strength = 2.1;
uniform float pulse = 1.0;
uniform vec2 flow = vec2(0.0, -0.035);
uniform float wave_height = 0.05;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(wpos.x * 0.55 + TIME * 1.2) * cos(wpos.z * 0.42 - TIME * 0.9);
	VERTEX.y += w * wave_height;
}
void fragment() {
	vec2 uv = wpos.xz * 0.045;
	vec2 warp = (texture(fbm, uv * 0.6 + vec2(TIME * 0.004, -TIME * 0.006)).rg - 0.5) * 0.35;
	float big = texture(fbm, uv * 0.35 + warp * 0.2 + flow * TIME * 0.3).r;
	float c = texture(cells, uv * 1.4 + warp + flow * TIME).r;
	float n = texture(grain, uv * 2.6 + warp * 1.5 - flow * TIME * 1.8).r;
	// Crust plates float on the molten surface; wide molten areas where the big noise is low.
	float plates = smoothstep(0.05, 0.16, c + (n - 0.5) * 0.12);
	plates *= smoothstep(0.26, 0.5, big);
	float heat = 1.0 - plates;
	vec3 molten = mix(hot_color, core_color, smoothstep(0.55, 0.95, n + (1.0 - big) * 0.25));
	ALBEDO = mix(molten * 0.55, crust_color * (0.7 + n * 0.6), plates);
	ROUGHNESS = mix(0.28, 0.92, plates);
	METALLIC = 0.0;
	SPECULAR = 0.4;
	// Molten areas glow, crust plates keep a faint ember rim near their edges.
	float rim = (1.0 - smoothstep(0.22, 0.36, c)) * plates;
	EMISSION = molten * heat * emission_strength * pulse + hot_color * rim * 0.9 * pulse;
}
"""

static func lava_material() -> ShaderMaterial:
	if _cache.has("mat_lava"):
		return _cache["mat_lava"]
	var sh := Shader.new()
	sh.code = LAVA_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("fbm", fbm_tex())
	m.set_shader_parameter("grain", grain_tex())
	m.set_shader_parameter("cells", cells_tex())
	_cache["mat_lava"] = m
	return m

# ---------------------------------------------------------------- lava fall

const FALL_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D fbm : repeat_enable, filter_linear_mipmap;
uniform sampler2D cells : repeat_enable, filter_linear_mipmap;
uniform vec3 hot_color : source_color = vec3(1.0, 0.3, 0.04);
uniform vec3 core_color : source_color = vec3(1.0, 0.68, 0.22);
uniform vec3 crust_color : source_color = vec3(0.09, 0.035, 0.02);
uniform float speed = 0.85;
instance uniform float fall_len = 6.0;
void fragment() {
	float y = UV.y * fall_len;
	float s1 = texture(fbm, vec2(UV.x * 0.9, y * 0.06 - TIME * speed * 0.35)).r;
	float s2 = texture(fbm, vec2(UV.x * 2.1 + 0.37, y * 0.11 - TIME * speed * 0.6)).r;
	float c = texture(cells, vec2(UV.x * 0.8, y * 0.07 - TIME * speed * 0.25)).r;
	float crust = smoothstep(0.08, 0.2, c) * smoothstep(0.45, 0.7, s1);
	float edge = min(UV.x, 1.0 - UV.x);
	float ragged = edge * 5.0 + (s2 - 0.5) * 0.8;
	ALPHA = smoothstep(0.05, 0.3, ragged);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	vec3 h = mix(hot_color, core_color, smoothstep(0.45, 0.85, s2));
	ALBEDO = mix(h * 0.5, crust_color, crust * 0.85);
	ROUGHNESS = 0.35;
	EMISSION = h * (1.0 - crust * 0.85) * 2.8;
}
"""

static func lava_fall_material() -> ShaderMaterial:
	if _cache.has("mat_fall"):
		return _cache["mat_fall"]
	var sh := Shader.new()
	sh.code = FALL_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("fbm", fbm_tex())
	m.set_shader_parameter("cells", cells_tex())
	_cache["mat_fall"] = m
	return m

# ---------------------------------------------------------------- basalt rock

const ROCK_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D fbm : repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D cells : repeat_enable, filter_linear_mipmap;
uniform vec3 basalt : source_color = vec3(0.07, 0.062, 0.06);
uniform vec3 ash : source_color = vec3(0.25, 0.235, 0.225);
uniform vec3 scorched : source_color = vec3(0.24, 0.085, 0.04);
uniform vec3 magma : source_color = vec3(1.0, 0.36, 0.06);
uniform float lava_y = -1.1;
uniform float heat_height = 1.3;
uniform float vein_strength = 2.2;
uniform float vein_reach = 0.0;
uniform float bump = 0.11;
uniform float tex_scale = 0.32;
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
float tri_fbm(vec3 p, vec3 w) {
	return texture(fbm, p.zy).r * w.x + texture(fbm, p.xz).r * w.y + texture(fbm, p.xy).r * w.z;
}
float tri_grain(vec3 p, vec3 w) {
	return texture(grain, p.zy).r * w.x + texture(grain, p.xz).r * w.y + texture(grain, p.xy).r * w.z;
}
float tri_cells(vec3 p, vec3 w) {
	return texture(cells, p.zy).r * w.x + texture(cells, p.xz).r * w.y + texture(cells, p.xy).r * w.z;
}
void fragment() {
	vec3 wn = FRONT_FACING ? wnrm : -wnrm;
	vec3 w = pow(abs(wn), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 p = wpos * tex_scale;
	float h = tri_fbm(p, w);
	float d = tri_grain(p * 2.7, w);
	float c = tri_cells(p * 0.75, w);
	float hh = h * 0.65 + d * 0.35 - (1.0 - smoothstep(0.0, 0.08, c)) * 0.25;
	// Height bump without tangents (surface-gradient method).
	vec3 dpdx = dFdx(wpos);
	vec3 dpdy = dFdy(wpos);
	float dhx = dFdx(hh);
	float dhy = dFdy(hh);
	vec3 r1 = cross(dpdy, wn);
	vec3 r2 = cross(wn, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
	vec3 nb = normalize(abs(det) * wn - grad * bump);
	NORMAL = normalize((VIEW_MATRIX * vec4(nb, 0.0)).xyz);
	float heat = 1.0 - smoothstep(lava_y, lava_y + heat_height, wpos.y);
	heat = max(heat, vein_reach);
	float top = smoothstep(0.55, 0.92, wn.y);
	vec3 col = mix(basalt, ash, smoothstep(0.42, 0.85, h) * 0.55 + top * 0.3 * d);
	col = mix(col, scorched, heat * 0.6);
	float vein = 1.0 - smoothstep(0.012, 0.05, c + (d - 0.5) * 0.04);
	float patch = smoothstep(0.48, 0.66, tri_fbm(p * 0.45 + vec3(3.1), w));
	vein *= patch * smoothstep(0.25, 0.65, heat + vein_reach * patch);
	vein *= 1.0 - top * 0.9;
	ALBEDO = col * (0.8 + 0.4 * d);
	ROUGHNESS = clamp(mix(0.96, 0.78, top * 0.5) - vein * 0.35, 0.2, 1.0);
	METALLIC = 0.0;
	AO = mix(0.55, 1.0, smoothstep(0.15, 0.7, hh));
	EMISSION = magma * (vein * vein_strength * (0.3 + heat * 1.2) + heat * heat * 0.3 * (1.0 - top * 0.8));
}
"""

## Basalt. hot = whole surface veined (wall openings behind lava falls, magma-crusted props).
static func rock_material(hot: bool = false) -> ShaderMaterial:
	var key := "mat_rock_hot" if hot else "mat_rock"
	if _cache.has(key):
		return _cache[key]
	var sh: Shader
	if _cache.has("sh_rock"):
		sh = _cache["sh_rock"]
	else:
		sh = Shader.new()
		sh.code = ROCK_SHADER
		_cache["sh_rock"] = sh
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("fbm", fbm_tex())
	m.set_shader_parameter("grain", grain_tex())
	m.set_shader_parameter("cells", cells_tex())
	m.set_shader_parameter("lava_y", LAVA_Y_DEFAULT)
	if hot:
		m.set_shader_parameter("vein_reach", 0.55)
		m.set_shader_parameter("vein_strength", 2.6)
	_cache[key] = m
	return m

# ---------------------------------------------------------------- riveted steel

const STEEL_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D fbm : repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec3 steel : source_color = vec3(0.2, 0.19, 0.18);
uniform vec3 rust : source_color = vec3(0.33, 0.13, 0.055);
uniform vec3 soot : source_color = vec3(0.04, 0.035, 0.03);
uniform vec2 panel = vec2(1.8, 1.2);
uniform float rivet_pitch = 0.2;
uniform float rust_amount = 0.45;
uniform float world_mapped = 0.0;
uniform float bump = 0.02;
uniform float lava_y = -1.1;
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 wn = FRONT_FACING ? wnrm : -wnrm;
	vec2 uv = UV;
	if (world_mapped > 0.5) {
		vec3 a = abs(wn);
		uv = a.x > a.y && a.x > a.z ? wpos.zy : (a.y > a.z ? wpos.xz : wpos.xy);
	}
	vec2 f = fract(uv / panel);
	vec2 e = min(f, 1.0 - f) * panel;
	float seam = 1.0 - smoothstep(0.004, 0.022, min(e.x, e.y));
	float rx = length(vec2((fract(uv.x / rivet_pitch) - 0.5) * rivet_pitch, e.y - 0.06));
	float ry = length(vec2((fract(uv.y / rivet_pitch) - 0.5) * rivet_pitch, e.x - 0.06));
	float rivet = 1.0 - smoothstep(0.01, 0.019, min(rx, ry));
	float g = texture(fbm, wpos.xz * 0.05 + wpos.yy * 0.07).r;
	float gr = texture(grain, uv * 0.6).r;
	float hh = rivet * 0.5 - seam * 0.6 + gr * 0.08;
	vec3 dpdx = dFdx(wpos);
	vec3 dpdy = dFdy(wpos);
	float dhx = dFdx(hh);
	float dhy = dFdy(hh);
	vec3 r1 = cross(dpdy, wn);
	vec3 r2 = cross(wn, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
	vec3 nb = normalize(abs(det) * wn - grad * bump * 8.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(nb, 0.0)).xyz);
	// Rust gathers along seams and low on the walls; soot streaks above the lava.
	float rm = smoothstep(1.0 - rust_amount, 1.05 - rust_amount * 0.5, g * 0.75 + gr * 0.35 + seam * 0.35);
	float low = 1.0 - smoothstep(lava_y, lava_y + 3.5, wpos.y);
	float sootm = clamp(low * 0.7 + smoothstep(0.55, 0.8, gr) * 0.25, 0.0, 1.0);
	vec3 col = mix(steel * (0.85 + gr * 0.3), rust * (0.8 + g * 0.4), rm);
	col = mix(col, soot, sootm * 0.65);
	col *= 1.0 - seam * 0.6;
	ALBEDO = col;
	METALLIC = mix(0.8, 0.15, max(rm, sootm * 0.6));
	ROUGHNESS = mix(0.42, 0.92, max(rm, sootm * 0.8)) - rivet * 0.1;
	EMISSION = vec3(1.0, 0.3, 0.06) * low * low * 0.12;
}
"""

## Riveted steel. world_mapped = projects panels from world axes (boxes / beams); otherwise uses mesh UVs in metres.
static func steel_material(world_mapped: bool = false, panel: Vector2 = Vector2(1.8, 1.2), rust_amount: float = 0.45, tint: Color = Color(0.2, 0.19, 0.18)) -> ShaderMaterial:
	var key := "mat_steel_%s_%s_%s_%s" % [world_mapped, panel, rust_amount, tint]
	if _cache.has(key):
		return _cache[key]
	var sh: Shader
	if _cache.has("sh_steel"):
		sh = _cache["sh_steel"]
	else:
		sh = Shader.new()
		sh.code = STEEL_SHADER
		_cache["sh_steel"] = sh
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("fbm", fbm_tex())
	m.set_shader_parameter("grain", grain_tex())
	m.set_shader_parameter("world_mapped", 1.0 if world_mapped else 0.0)
	m.set_shader_parameter("panel", panel)
	m.set_shader_parameter("rust_amount", rust_amount)
	m.set_shader_parameter("steel", Vector3(tint.r, tint.g, tint.b))
	_cache[key] = m
	return m

# ---------------------------------------------------------------- floor grating

const GRATE_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D fbm : repeat_enable, filter_linear_mipmap;
uniform vec3 steel : source_color = vec3(0.17, 0.16, 0.15);
uniform vec3 rust : source_color = vec3(0.34, 0.14, 0.05);
uniform float pitch = 0.16;
uniform float bar = 0.036;
instance uniform vec2 size = vec2(2.0, 2.0);
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 m = UV * size;
	float bx = abs(fract(m.x / pitch) - 0.5) * pitch;
	float cy = abs(fract(m.y / (pitch * 2.6)) - 0.5) * pitch * 2.6;
	float bars = max(step(bx, bar * 0.5), step(cy, bar * 0.32));
	vec2 edge = min(m, size - m);
	float frame = step(min(edge.x, edge.y), 0.06);
	float solid = max(bars, frame);
	// Far away the holes would shimmer: fade to solid plate.
	solid = max(solid, smoothstep(14.0, 32.0, length(VERTEX)));
	ALPHA = solid;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	float r = texture(fbm, wpos.xz * 0.12).r;
	float rm = smoothstep(0.5, 0.75, r);
	ALBEDO = mix(steel * (0.8 + r * 0.4), rust, rm) * (1.0 - frame * 0.25);
	METALLIC = mix(0.85, 0.2, rm);
	ROUGHNESS = mix(0.38, 0.85, rm);
	EMISSION = vec3(1.0, 0.32, 0.06) * 0.05;
}
"""

static func grating_material() -> ShaderMaterial:
	if _cache.has("mat_grate"):
		return _cache["mat_grate"]
	var sh := Shader.new()
	sh.code = GRATE_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("fbm", fbm_tex())
	_cache["mat_grate"] = m
	return m

# ---------------------------------------------------------------- hazard trim / neon / glass

const HAZARD_SHADER := """
shader_type spatial;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float s = step(0.5, fract((wpos.x + wpos.z + wpos.y) * 1.5));
	float wear = smoothstep(0.55, 0.8, texture(grain, wpos.xz * 0.9 + wpos.yy * 0.4).r);
	vec3 col = mix(vec3(0.9, 0.62, 0.05), vec3(0.03), s);
	col = mix(col, vec3(0.15, 0.14, 0.13), wear * 0.7);
	ALBEDO = col;
	ROUGHNESS = mix(0.55, 0.9, wear);
	METALLIC = 0.3;
}
"""

static func hazard_material() -> ShaderMaterial:
	if _cache.has("mat_hazard"):
		return _cache["mat_hazard"]
	var sh := Shader.new()
	sh.code = HAZARD_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("grain", grain_tex())
	_cache["mat_hazard"] = m
	return m

## Glowing tube (cyan / magenta rail trim, gauges). Shared per colour.
static func neon_material(col: Color, energy: float = 3.0) -> StandardMaterial3D:
	var key := "mat_neon_%s_%s" % [col, energy]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.25
	_cache[key] = m
	return m

## Dark glass sleeve around a neon tube.
static func tube_glass_material() -> StandardMaterial3D:
	if _cache.has("mat_glass"):
		return _cache["mat_glass"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.6, 0.7, 0.75, 0.25)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.08
	m.metallic = 0.1
	_cache["mat_glass"] = m
	return m

## Blackened iron for chains, hooks and rails (textured, slightly rusty).
static func iron_material() -> StandardMaterial3D:
	if _cache.has("mat_iron"):
		return _cache["mat_iron"]
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex("iron_albedo", FastNoiseLite.TYPE_SIMPLEX, 0.03, 256, 4, -1,
		_ramp(PackedFloat32Array([0.0, 0.55, 0.75, 1.0]), PackedColorArray([Color(0.09, 0.085, 0.08), Color(0.16, 0.15, 0.14), Color(0.3, 0.14, 0.06), Color(0.36, 0.17, 0.07)])))
	m.roughness_texture = grain_tex()
	m.normal_enabled = true
	m.normal_texture = _tex("iron_normal", FastNoiseLite.TYPE_SIMPLEX, 0.06, 256, 3, -1, null, true, 4.0)
	m.metallic = 0.75
	m.roughness = 0.75
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.8, 0.8, 0.8)
	_cache["mat_iron"] = m
	return m

# ---------------------------------------------------------------- enemies

## Ramp for magma-crust veins: bright on the cellular crack lines, dark inside the plates.
static func vein_tex() -> NoiseTexture2D:
	return _tex("enemy_veins", FastNoiseLite.TYPE_CELLULAR, 0.02, 256, 1, FastNoiseLite.RETURN_DISTANCE2_SUB,
		_ramp(PackedFloat32Array([0.0, 0.025, 0.06, 0.1, 1.0]), PackedColorArray([Color(1.0, 0.7, 0.25), Color(1.0, 0.35, 0.04), Color(0.3, 0.06, 0.01), Color(0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0)])))

static func crust_albedo_tex() -> NoiseTexture2D:
	return _tex("enemy_crust_albedo", FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.02, 256, 5, -1,
		_ramp(PackedFloat32Array([0.0, 0.5, 0.8, 1.0]), PackedColorArray([Color(0.05, 0.04, 0.04), Color(0.11, 0.09, 0.085), Color(0.2, 0.17, 0.16), Color(0.24, 0.12, 0.07)])))

static func crust_normal_tex() -> NoiseTexture2D:
	return _tex("enemy_crust_normal", FastNoiseLite.TYPE_CELLULAR, 0.03, 256, 1, FastNoiseLite.RETURN_DISTANCE2_SUB, null, true, 10.0)

## Turns a car_enemy_base _mat() material into magma crust: textured rock plates + glowing crack veins (emission ADD, so the
## base hit-flash still washes the whole body white). Object-space triplanar so the pattern rides with the enemy.
static func dress_crust(m: StandardMaterial3D, vein_energy: float, uv_scale: float = 1.6) -> void:
	m.albedo_color = Color(1, 1, 1)
	m.albedo_texture = crust_albedo_tex()
	m.normal_enabled = true
	m.normal_texture = crust_normal_tex()
	m.normal_scale = 1.2
	m.emission_enabled = true
	m.emission = Color(0, 0, 0)
	m.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	m.emission_texture = vein_tex()
	m.emission_energy_multiplier = vein_energy
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3.ONE * uv_scale

const RING_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float progress = 0.0;
uniform float flash = 0.0;
uniform vec3 tint : source_color = vec3(1.0, 0.3, 0.05);
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float inside = 1.0 - step(1.0, r);
	float edge = smoothstep(0.84, 0.92, r) * (1.0 - smoothstep(0.96, 1.0, r));
	float fill = (1.0 - smoothstep(progress - 0.05, progress, r)) * inside * 0.45;
	float hatch = step(0.5, fract((p.x + p.y) * 6.0)) * inside * 0.12;
	ALBEDO = tint * (2.5 + flash * 4.0);
	ALPHA = clamp(edge + fill + hatch + flash * inside * 0.6, 0.0, 1.0);
}
"""

## Ground warning ring for telegraphed slams (one material per ring: progress / flash are animated).
static func ring_material() -> ShaderMaterial:
	var sh: Shader
	if _cache.has("sh_ring"):
		sh = _cache["sh_ring"]
	else:
		sh = Shader.new()
		sh.code = RING_SHADER
		_cache["sh_ring"] = sh
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

## Radial soft dot (white centre fading to clear edge) for particles.
static func soft_dot_tex() -> GradientTexture2D:
	if _cache.has("soft_dot"):
		return _cache["soft_dot"]
	var t := GradientTexture2D.new()
	t.width = 64
	t.height = 64
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.gradient = _ramp(PackedFloat32Array([0.0, 0.35, 1.0]), PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)]))
	_cache["soft_dot"] = t
	return t

## Soft round particle sprite (ember / steam / splash).
static func particle_material(col: Color, additive: bool) -> StandardMaterial3D:
	var key := "mat_particle_%s_%s" % [col, additive]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = col
	m.albedo_texture = soft_dot_tex()
	m.disable_receive_shadows = true
	_cache[key] = m
	return m
