shader_type spatial;
// The whale that passes outside: a dark shape with a paler belly, the whole body beating slowly. Local +Z is the head.
render_mode cull_back, diffuse_lambert_wrap;
uniform float len = 9.0;
uniform float beat = 0.8;
void vertex() {
	float k = clamp((len * 0.35 - VERTEX.z) / (len * 1.35), 0.0, 1.0);
	VERTEX.y += sin(TIME * beat - k * 2.4) * k * k * len * 0.16;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.8;
	EMISSION = COLOR.rgb * 0.05;
}
