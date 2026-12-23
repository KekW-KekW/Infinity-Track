shader_type spatial;
// Woods Car foliage: tree crowns, bushes, ferns, grass and flowers. CUSTOM0.rgb is the leaf colour (sRGB) and
// CUSTOM0.a how much the vertex moves in the wind (0 fixed, 1 free). For MultiMesh instances the instance custom
// data varies each plant: r warm shift, g brightness, b wind phase, a = 1.
render_mode cull_disabled, diffuse_burley, world_vertex_coords;

uniform float wind_strength = 0.16;
uniform float wind_speed = 1.1;
uniform float flutter = 1.0;
uniform vec3 warm_tint : source_color = vec3(0.95, 0.9, 0.5);
uniform float backlight : hint_range(0.0, 1.0) = 0.35;
uniform float rough : hint_range(0.0, 1.0) = 0.85;
uniform float glow = 0.0;
// 0 = lit by its own facets (crowns, bushes), 1 = lit like the ground it grows from (grass, so blades never go black).
uniform float lift_normals : hint_range(0.0, 1.0) = 0.0;
// Light the leaves give themselves, as a share of their colour: keeps the underside of a crown from going black.
uniform float fill : hint_range(0.0, 0.5) = 0.0;

varying vec3 col;
varying vec3 wp;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.11, 0.37, 0.71));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void vertex() {
	float inst = step(0.5, INSTANCE_CUSTOM.a);
	float sway = CUSTOM0.a;
	float ph = VERTEX.x * 0.13 + VERTEX.z * 0.11 + INSTANCE_CUSTOM.b * 6.2831 * inst;
	vec2 w = vec2(sin(TIME * wind_speed + ph), cos(TIME * wind_speed * 0.83 + ph * 1.3)) * wind_strength;
	w += vec2(sin(TIME * 3.7 + VERTEX.x * 2.1 + VERTEX.y * 1.3), sin(TIME * 4.3 + VERTEX.z * 1.9 + VERTEX.y)) * 0.018 * flutter;
	wp = VERTEX;
	VERTEX.xz += w * sway;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), lift_normals));
	vec3 c = pow(CUSTOM0.rgb, vec3(2.2));
	c = mix(c, c * warm_tint * 1.25, INSTANCE_CUSTOM.r * inst);
	c *= mix(1.0, INSTANCE_CUSTOM.g, inst);
	col = c;
}

void fragment() {
	if (!FRONT_FACING && lift_normals < 0.5) {
		NORMAL = -NORMAL;
	}
	float n = hash(floor(wp * 5.0));
	ALBEDO = col * (0.88 + 0.24 * n);
	ROUGHNESS = rough;
	SPECULAR = 0.2;
	BACKLIGHT = col * backlight;
	EMISSION = col * (glow + fill);
}
