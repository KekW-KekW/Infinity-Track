shader_type spatial;
// Window and skylight glass: nearly clear, slight blue-grey tint and fresnel reflection, with rain on the outside:
// beaded droplets everywhere and (on upright panes, streak > 0) runs that slide down. UV is in metres.
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;
uniform vec3 tint : source_color = vec3(0.05, 0.07, 0.10);
uniform float base_alpha = 0.10;
uniform float streak = 1.0;
uniform float drops = 1.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

// beaded droplets on a jittered grid: returns (coverage, dx, dy) of the drop lens
vec3 droplet(vec2 uv, float scale, float t) {
	vec2 p = uv * scale;
	vec2 id = floor(p);
	vec2 f = fract(p) - 0.5;
	float h = hash(id);
	vec2 o = vec2(hash(id + 3.1), hash(id + 7.7)) - 0.5;
	vec2 d = f - o * 0.6;
	float r = 0.08 + 0.16 * h;
	float life = fract(t * 0.05 + h);
	r *= smoothstep(0.0, 0.1, life) * (1.0 - smoothstep(0.85, 1.0, life));
	float m = 1.0 - smoothstep(r * 0.7, r, length(d));
	return vec3(m, d / max(r, 0.001));
}

void fragment() {
	vec2 uv = UV;
	vec3 a = droplet(uv, 22.0, TIME) * drops;
	vec3 b = droplet(uv + 3.7, 41.0, TIME * 1.3) * drops;
	float cov = max(a.x, b.x * 0.8);
	vec2 bend = a.yz * a.x + b.yz * b.x * 0.6;
	// streaks: thin columns, each with its own speed
	float s = 0.0;
	if (streak > 0.0) {
		float col = floor(uv.x * 26.0);
		float hcol = hash(vec2(col, 1.0));
		float x = fract(uv.x * 26.0) - 0.5 - (hash(vec2(col, 2.0)) - 0.5) * 0.4;
		float y = uv.y * 0.9 + TIME * (0.35 + hcol * 0.6) + hcol * 10.0;
		float seg = fract(y);
		float line = (1.0 - smoothstep(0.03, 0.08, abs(x))) * smoothstep(0.0, 0.5, seg) * (1.0 - smoothstep(0.55, 0.75, seg));
		s = line * step(0.55, hcol) * streak;
		bend += vec2(x * 3.0, 0.0) * s;
	}
	float wet = clamp(cov + s, 0.0, 1.0);
	NORMAL_MAP = normalize(vec3(bend * 0.8, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
	ALBEDO = tint;
	ROUGHNESS = 0.04;
	METALLIC = 0.0;
	SPECULAR = 0.9;
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 4.0);
	ALPHA = clamp(base_alpha + fres * 0.35 + wet * 0.22, 0.0, 0.85);
}
