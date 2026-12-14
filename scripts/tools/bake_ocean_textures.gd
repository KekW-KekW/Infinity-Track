extends SceneTree
## Bakes the tiling textures of the Ocean car (caustics, trench rock, seabed sand, sea growth) into assets/ocean/tex.
## Run:  godot --path <project> -s res://scripts/tools/bake_ocean_textures.gd     then re-import the project.

const OUT := "res://assets/ocean/tex/"
const SIZE := 1024

const COMMON := """shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform int part = 0;
float h1(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
vec2 h2(vec2 p) { vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yzx + 33.33); return fract((q.xx + q.yz) * q.zy); }
float gn(vec2 p, float per, float s) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float r[4];
	for (int k = 0; k < 4; k++) {
		vec2 o = vec2(float(k % 2), float(k / 2));
		float a = h1(mod(i + o, per) + s) * 6.28318;
		r[k] = dot(vec2(cos(a), sin(a)), f - o);
	}
	return mix(mix(r[0], r[1], u.x), mix(r[2], r[3], u.x), u.y) * 1.4;
}
float fbm(vec2 uv, float per, int oct, float s) {
	float v = 0.0; float a = 0.5;
	for (int k = 0; k < oct; k++) { v += a * gn(uv * per, per, s + float(k) * 17.0); per *= 2.0; a *= 0.5; }
	return v;
}
float ridge(vec2 uv, float per, int oct, float s) {
	float v = 0.0; float a = 0.5;
	for (int k = 0; k < oct; k++) { v += a * (1.0 - abs(gn(uv * per, per, s + float(k) * 13.0)) * 2.0); per *= 2.0; a *= 0.5; }
	return v;
}
// x = nearest, y = second nearest, z = id
vec3 wor(vec2 uv, float per, float s, float jit) {
	vec2 p = uv * per; vec2 i = floor(p); vec2 f = fract(p);
	float a = 9.0; float b = 9.0; float id = 0.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 o = vec2(float(x), float(y));
		vec2 c = mod(i + o, per) + s;
		float d = length(o + mix(vec2(0.5), h2(c), jit) - f);
		if (d < a) { b = a; a = d; id = h1(c + 3.7); } else if (d < b) { b = d; }
	}
	return vec3(a, b, id);
}
"""

const JOBS := {
	# Two light nets in R and G; the surface shaders scroll them against each other.
	"caustics": """
float net(vec2 uv, float s) {
	vec2 w = uv + 0.022 * vec2(fbm(uv, 5.0, 2, s), fbm(uv, 5.0, 2, s + 50.0));
	vec3 a = wor(w, 7.0, s, 0.85);
	vec3 b = wor(w + 0.015 * vec2(fbm(uv, 9.0, 2, s + 9.0), fbm(uv, 9.0, 2, s + 29.0)), 12.0, s + 5.0, 0.85);
	float la = a.y - a.x; float lb = b.y - b.x;
	float wide = 0.7 + 0.6 * fbm(uv, 6.0, 2, s + 3.0);
	return clamp(pow(smoothstep(0.34 * wide, 0.0, la), 3.0) * 0.85 + pow(smoothstep(0.5, 0.0, la), 2.0) * 0.18 + pow(smoothstep(0.26, 0.0, lb), 3.0) * 0.35, 0.0, 1.0);
}
void fragment() { COLOR = vec4(net(UV, 3.0), net(UV, 61.0), 0.0, 1.0); }
""",
	"rock": """
float H(vec2 uv) {
	vec2 w = uv + 0.035 * vec2(fbm(uv, 4.0, 4, 1.0), fbm(uv, 4.0, 4, 9.0));
	float f = 0.0;
	float per = 6.0; float amp = 0.5;
	for (int k = 0; k < 3; k++) { // broken faces: every chip is a tilted plane
		vec3 c = wor(w + 0.012 * fbm(uv, 16.0, 3, float(k) * 7.0), per, 3.0 + float(k) * 5.0, 0.95);
		float dir = c.z * 40.0;
		vec2 q = uv * per * 6.28318;
		f += amp * (0.5 + 0.5 * sin(c.z * 91.0) * 0.8 + 0.35 * c.x * sin(dir));
		f -= amp * 0.35 * smoothstep(0.06, 0.0, c.y - c.x) * step(0.4, fract(c.z * 7.0));
		per *= 2.3; per = floor(per); amp *= 0.5;
	}
	float st = w.y * 9.0 + fbm(uv, 3.0, 4, 21.0) * 1.8;
	float strata = smoothstep(0.0, 0.75, fract(st)) * smoothstep(1.0, 0.9, fract(st));
	return f * 0.42 + strata * 0.2 + ridge(uv, 5.0, 7, 2.0) * 0.42 + fbm(uv, 40.0, 4, 4.0) * 0.12;
}
void fragment() {
	float e = 1.0 / 1024.0;
	float h = H(UV);
	if (part == 1) {
		vec2 g = vec2(H(UV + vec2(e, 0.0)) - H(UV - vec2(e, 0.0)), H(UV + vec2(0.0, e)) - H(UV - vec2(0.0, e)));
		COLOR = vec4(normalize(vec3(-g.x * 13.0, g.y * 13.0, 1.0)) * 0.5 + 0.5, 1.0);
	} else {
		float m = fbm(UV, 5.0, 5, 31.0);
		vec3 a = mix(vec3(0.20, 0.23, 0.25), vec3(0.50, 0.50, 0.47), clamp(h * 1.15 + m * 0.35, 0.0, 1.0));
		a = mix(a, vec3(0.34, 0.27, 0.24), smoothstep(0.05, 0.35, fbm(UV, 7.0, 4, 77.0)) * 0.55);
		a *= 0.45 + 0.75 * smoothstep(0.3, 0.75, h);
		COLOR = vec4(a, 1.0);
	}
}
""",
	"sand": """
float H(vec2 uv) {
	float b = fbm(uv, 3.0, 4, 5.0) * 0.85;
	float ph = uv.y * 15.0 + uv.x * 2.0 + b * 1.5;
	float r = abs(fract(ph) * 2.0 - 1.0);
	r = pow(r, 1.35);
	float fade = smoothstep(-0.28, 0.2, fbm(uv, 4.0, 3, 41.0));
	float peb = 0.0;
	vec3 c = wor(uv, 38.0, 12.0, 0.9);
	if (c.z > 0.965) { peb = smoothstep(0.30, 0.05, c.x); }
	return r * mix(0.12, 0.34, fade) + fbm(uv, 24.0, 4, 8.0) * 0.16 + peb * 0.28;
}
void fragment() {
	float e = 1.0 / 1024.0;
	float h = H(UV);
	if (part == 1) {
		vec2 g = vec2(H(UV + vec2(e, 0.0)) - H(UV - vec2(e, 0.0)), H(UV + vec2(0.0, e)) - H(UV - vec2(0.0, e)));
		COLOR = vec4(normalize(vec3(-g.x * 20.0, g.y * 20.0, 1.0)) * 0.5 + 0.5, 1.0);
	} else {
		vec3 a = mix(vec3(0.37, 0.36, 0.32), vec3(0.74, 0.69, 0.57), clamp(h * 1.9 + 0.22, 0.0, 1.0));
		a *= 0.86 + 0.28 * h1(floor(UV * 1024.0));
		vec3 c = wor(UV, 38.0, 12.0, 0.9);
		if (c.z > 0.965) { a = mix(a, mix(vec3(0.30, 0.31, 0.33), vec3(0.86, 0.80, 0.74), step(0.985, c.z)), smoothstep(0.26, 0.16, c.x)); }
		a *= 0.8 + 0.4 * smoothstep(-0.3, 0.3, fbm(UV, 4.0, 4, 60.0));
		COLOR = vec4(a, 1.0);
	}
}
""",
	# R = biofilm patches, G = barnacle cups, B = coral polyps, A (stored 0.02..1) = brain coral maze.
	"growth": """
void fragment() {
	float film = smoothstep(-0.15, 0.4, fbm(UV, 4.0, 6, 3.0)) * (0.6 + 0.4 * smoothstep(0.2, 0.7, ridge(UV, 20.0, 3, 6.0)));
	vec3 b = wor(UV, 22.0, 5.0, 0.8);
	float cup = smoothstep(0.42, 0.34, b.x) * smoothstep(0.08, 0.2, b.x) * step(0.45, b.z);
	vec3 p = wor(UV, 40.0, 2.0, 0.75);
	float pol = smoothstep(0.5, 0.12, p.x);
	float mz = 0.5 + 0.5 * sin(fbm(UV, 9.0, 3, 70.0) * 34.0);
	COLOR = vec4(film, cup, pol, max(mz, 0.02));
}
""",
}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for job: String in JOBS:
		for part in (2 if job in ["rock", "sand"] else 1):
			var vp := SubViewport.new()
			vp.size = Vector2i(SIZE, SIZE)
			vp.transparent_bg = true
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			var r := ColorRect.new()
			r.size = Vector2(SIZE, SIZE)
			var m := ShaderMaterial.new()
			m.shader = Shader.new()
			m.shader.code = COMMON + JOBS[job]
			m.set_shader_parameter("part", part)
			r.material = m
			vp.add_child(r)
			root.add_child(vp)
			for k in 3:
				await process_frame
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8 if job == "growth" else Image.FORMAT_RGB8)
			var f: String = job + (["_a", "_n"][part] if job in ["rock", "sand"] else "") + ".png"
			print(f, " ", img.save_png(OUT + f))
			vp.queue_free()
	quit()
