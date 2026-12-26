shader_type spatial;
// Pennants and flags: cloth that snaps in the wind, held along UV.x = 0. Vertex colour = dye; checker = 1 paints a chequered flag.
render_mode cull_disabled, diffuse_burley;
uniform float checker = 0.0;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float a = UV.x * UV.x * 0.22 + UV.x * 0.05;
	VERTEX.z += sin(TIME * 6.0 - UV.x * 6.5 + o.x + o.z) * a + sin(TIME * 9.7 - UV.x * 11.0 + UV.y * 3.0 + o.z) * a * 0.35;
	VERTEX.y -= UV.x * UV.x * 0.08;
}
void fragment() {
	vec3 c = COLOR.rgb;
	if (checker > 0.5) { vec2 q = floor(UV * vec2(7.0, 5.0)); c = mix(vec3(0.025), vec3(0.88), mod(q.x + q.y, 2.0)); }
	ALBEDO = c * (FRONT_FACING ? 1.0 : 0.85);
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
	BACKLIGHT = c * 0.35;
}
