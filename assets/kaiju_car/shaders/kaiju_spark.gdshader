shader_type spatial;
// Kaiju Car: sparks, embers and the flash of an impact. Additive camera-facing points drawn by a MultiMesh
// (kaiju_fx.gd). INSTANCE_CUSTOM: x = age 0..1, y = own random number, z = 1 for a soft flash, 0 for a hard spark.
render_mode blend_add, depth_draw_never, cull_disabled, shadows_disabled, unshaded;

uniform float energy = 6.0;

varying float age;
varying float rnd;
varying float soft;

void vertex() {
	age = INSTANCE_CUSTOM.x;
	rnd = INSTANCE_CUSTOM.y;
	soft = INSTANCE_CUSTOM.z;
	float sz = length(MODEL_MATRIX[0].xyz);
	vec4 centre = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	centre.xy += VERTEX.xy * sz;
	POSITION = PROJECTION_MATRIX * centre;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float core = mix(smoothstep(0.55, 0.0, r), pow(max(1.0 - r, 0.0), 2.0), soft);
	float twinkle = mix(0.75 + 0.25 * sin(TIME * 40.0 + rnd * 60.0), 1.0, soft);
	float fade = 1.0 - smoothstep(0.35, 1.0, age);
	ALBEDO = COLOR.rgb * core * fade * twinkle * energy * COLOR.a;
}
