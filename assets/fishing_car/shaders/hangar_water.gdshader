shader_type spatial;
render_mode cull_back, depth_draw_opaque, specular_schlick_ggx;
// Flooded hangar floor: slow crossing ripples, fresnel sky reflection, foam where the water meets dock, rocks and walls
// (shore_mask is baked by fishing_hangar_builder.gd: r = closeness to a solid, 0..1), cyan underglow near the bite, storm tint.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D shore_mask : repeat_disable, filter_linear;
uniform vec4 area = vec4(-20.0, -76.0, 40.0, 102.0); // x0, z0, width, depth of the mask in world metres
uniform vec3 deep : source_color = vec3(0.006, 0.026, 0.036);
uniform vec3 shallow : source_color = vec3(0.02, 0.09, 0.1);
uniform vec3 sky_zenith : source_color = vec3(0.012, 0.028, 0.06);
uniform vec3 sky_horizon : source_color = vec3(0.05, 0.1, 0.15);
uniform vec3 foam_col : source_color = vec3(0.78, 0.9, 0.95);
uniform float ripple = 1.0;
uniform vec3 glow_pos = vec3(0.0);
uniform float glow_strength = 0.0;
uniform float glow_radius = 5.0;
uniform vec3 glow_col : source_color = vec3(0.1, 0.9, 1.0);
uniform float storm : hint_range(0.0, 1.0) = 0.0;
uniform vec3 storm_a : source_color = vec3(0.1, 0.75, 0.9);
uniform vec3 storm_b : source_color = vec3(0.8, 0.15, 0.75);
uniform float calm = 1.0; // 1 = glassy, 0 = fight chop
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float chop = (1.0 - calm) * 0.05;
	VERTEX.y += (sin(wpos.x * 0.7 + TIME * 1.3) + sin(wpos.z * 0.9 - TIME * 1.1)) * chop;
}
float height(vec2 uv, float t) {
	float a = texture(noise_tex, uv * 0.19 + vec2(t * 0.021, t * 0.013)).r;
	float b = texture(noise_tex, uv * 0.43 + vec2(-t * 0.027, t * 0.019) + 0.37).r;
	float c = texture(noise_tex, uv * 0.071 + vec2(t * 0.006, -t * 0.008) + 0.11).r;
	return a * 0.5 + b * 0.25 + c * 0.6;
}
// gradient of the ripple height field: a true, mean-free surface slope
vec2 flow(vec2 uv, float t) {
	float e = 0.35;
	float h0 = height(uv, t);
	return vec2(height(uv + vec2(e, 0.0), t) - h0, height(uv + vec2(0.0, e), t) - h0) * 3.2;
}
void fragment() {
	vec2 uv = wpos.xz;
	float amp = ripple * mix(1.5, 0.55, calm);
	vec2 n2 = flow(uv, TIME);
	// slow ring trains from "rain-drop" style ambient ripples
	vec2 cell = floor(uv / 9.0);
	vec2 cuv = fract(uv / 9.0) - 0.5;
	float ch = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	float ct = fract(TIME * 0.11 + ch);
	float rd = length(cuv - (vec2(fract(ch * 7.0), fract(ch * 13.0)) - 0.5) * 0.5) * 9.0;
	float ring = sin((rd - ct * 5.0) * 5.5) * smoothstep(0.9, 0.0, abs(rd - ct * 5.0)) * (1.0 - ct) * step(0.55, ch);
	n2 += normalize(cuv + 0.001) * ring * 0.5 * calm;
	vec3 nrm = normalize(vec3(n2.x * amp * 0.5, 1.0, n2.y * amp * 0.5));
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	vec3 view_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(view_w, nrm), 0.0, 1.0), 4.0);
	vec3 refl = reflect(-view_w, nrm);
	vec3 sky = mix(sky_horizon, sky_zenith, pow(clamp(refl.y, 0.0, 1.0), 0.6));
	// star glints riding the ripples
	vec2 sp = refl.xz / max(refl.y, 0.15) * 14.0;
	vec2 sc = floor(sp);
	float sh = fract(sin(dot(sc, vec2(127.1, 311.7))) * 43758.5453);
	float sdot = smoothstep(0.16, 0.0, length(fract(sp) - 0.5 - (vec2(fract(sh * 5.0), fract(sh * 9.0)) - 0.5) * 0.5));
	sky += vec3(0.8, 0.9, 1.0) * sdot * step(0.93, sh) * 0.5 * calm;
	vec2 muv = (uv - area.xy) / area.zw;
	float shore = texture(shore_mask, muv).r;
	vec3 body = mix(deep, shallow, smoothstep(0.15, 0.9, shore));
	vec3 sa = mix(storm_a, storm_b, smoothstep(-0.3, 0.3, n2.x + sin(TIME * 0.7 + uv.x * 0.1) * 0.3));
	body = mix(body, body * 0.6 + sa * 0.07, storm);
	sky = mix(sky, sky * 0.5 + sa * 0.3, storm);
	vec3 col = mix(body, sky, clamp(0.1 + fres * 0.85, 0.0, 1.0));
	// foam: a breathing line at the waterline plus broken patches just off it
	float fn = texture(noise_tex, uv * 0.35 + vec2(TIME * 0.02, -TIME * 0.015)).r;
	float line = smoothstep(0.80, 0.95, shore + sin(TIME * 1.1 + uv.x * 1.7 + uv.y * 1.3) * 0.03);
	float patch = smoothstep(0.62, 0.9, shore) * smoothstep(0.42, 0.6, fn);
	float foam = clamp(line + patch * 0.7, 0.0, 1.0) * (0.75 + 0.25 * (1.0 - calm));
	col = mix(col, foam_col * 0.6, foam * 0.7);
	float g = glow_strength * smoothstep(glow_radius, 0.0, distance(wpos.xz, glow_pos.xz));
	g *= 0.6 + 0.4 * sin(TIME * 3.0 + fn * 6.0);
	ALBEDO = col;
	EMISSION = glow_col * g * 1.6 + sa * storm * 0.03 + sky * fres * 0.12;
	ROUGHNESS = mix(0.22, 0.6, foam);
	METALLIC = 0.0;
	SPECULAR = 0.3;
}
