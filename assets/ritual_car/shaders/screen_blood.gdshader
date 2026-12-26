shader_type canvas_item;
// Ritual Room: the short red pulse round the border of the screen on every cut. The blood that lands on the camera
// glass itself is drawn by lens_blood.gdshader, one painted splat at a time.

uniform float flash = 0.0;
uniform float aspect = 1.7778;
uniform vec3 blood_col : source_color = vec3(0.66, 0.02, 0.035);

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	float vig = smoothstep(0.32, 0.86, length(p * vec2(0.8, 1.2)));
	COLOR = vec4(blood_col * 0.9, vig * flash * 0.5);
}
