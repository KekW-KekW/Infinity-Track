shader_type spatial;
// Facades of the dead city: a grid of blown-out windows (one per 1/8 of a UV tile), snow on the sills, soot, and frost on the concrete.
render_mode cull_disabled, diffuse_burley;
uniform sampler2D concrete : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
varying vec3 lp;
void vertex() { lp = VERTEX; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 q = UV * 8.0;
	vec2 id = floor(q);
	vec2 f = fract(q); // y runs downwards
	float r = hash(id);
	float w = max(fwidth(q.x), fwidth(q.y)) * 0.7;
	vec2 c = abs(f - vec2(0.5, 0.46)) - vec2(0.31, 0.30);
	float win = 1.0 - smoothstep(-w, w, max(c.x, c.y));
	vec2 g = vec2(lp.x + lp.z, lp.y);
	vec4 g1 = texture(grime, g * 0.023);
	vec4 g2 = texture(grime, g * 0.11);
	float st = texture(grime, g * vec2(0.09, 0.016)).b;
	vec3 col = texture(concrete, g * 0.12).rgb * COLOR.rgb * (0.65 + 0.6 * g1.r);
	col *= 1.0 - 0.5 * smoothstep(0.5, 0.78, st);
	col *= 1.0 - 0.35 * (1.0 - smoothstep(0.0, 0.05 + w, abs(f.y - 0.98))); // floor line
	col = mix(col, vec3(0.74, 0.82, 0.9), smoothstep(0.52, 0.7, g2.r * 0.6 + g1.g * 0.45) * 0.45);
	// dark room, sometimes a broken frame, a hanging curtain or boards
	vec3 room = vec3(0.035, 0.045, 0.055) * (0.6 + r);
	float bar = (1.0 - smoothstep(0.02, 0.03 + w, abs(f.x - 0.5))) * step(r, 0.55) + (1.0 - smoothstep(0.015, 0.025 + w, abs(f.y - 0.42))) * step(0.3, r) * step(r, 0.75);
	room = mix(room, vec3(0.16, 0.17, 0.18), clamp(bar, 0.0, 1.0));
	room = mix(room, vec3(0.20, 0.21, 0.21), step(0.86, r) * step(f.y, 0.3 + 0.25 * r));
	// glass shard still in the frame, catching the sky
	room = mix(room, vec3(0.42, 0.5, 0.56), step(0.5, hash(id + 7.0)) * step(f.y - 0.16 + (f.x - 0.2) * (hash(id + 3.0) - 0.5) * 1.6, 0.2 * hash(id + 1.0)));
	room = mix(room, vec3(0.86, 0.92, 0.98), smoothstep(0.70, 0.72, f.y + 0.03 * sin(f.x * 23.0 + r * 9.0))); // snow on the sill
	ALBEDO = mix(col, room, win);
	ROUGHNESS = 0.9;
	SPECULAR = 0.25;
}
