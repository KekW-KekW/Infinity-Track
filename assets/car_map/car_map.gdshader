shader_type canvas_item;
// Fog-of-war map: floor / wall images painted from the car's collision, shown only where the explored mask is set.
// Unexplored = pure black.

uniform sampler2D floor_tex : filter_linear, repeat_disable;
uniform sampler2D solid_tex : filter_linear, repeat_disable;
uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform vec2 region_pos = vec2(0.0);
uniform vec2 region_size = vec2(1.0);
uniform vec2 meters_per_uv = vec2(40.0, 40.0);
uniform vec2 texel = vec2(0.001953125);
uniform int style = 0;              // 0 clean, 1 detailed
uniform bool fallback_blobs = false; // no floor found: show the explored area itself as white blobs
uniform bool side_view = false;      // explored empty air is shown dim grey
uniform vec3 floor_color = vec3(1.0);
uniform vec3 detailed_floor_color = vec3(0.80, 0.82, 0.86);
uniform vec3 wall_color = vec3(0.30, 0.31, 0.36);
uniform vec3 air_color = vec3(0.07, 0.07, 0.09);

void fragment() {
	vec2 uv = region_pos + UV * region_size;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		float ex = smoothstep(0.30, 0.62, texture(mask_tex, uv).a);
		float fl = smoothstep(0.35, 0.65, texture(floor_tex, uv).r);
		float so = smoothstep(0.35, 0.65, texture(solid_tex, uv).r);
		if (fallback_blobs) {
			fl = 1.0;
			so = 0.0;
		}
		// soft rim just inside the floor edge reads as a thin wall line
		float nb = 0.0;
		nb += texture(floor_tex, uv + vec2(texel.x * 2.0, 0.0)).r;
		nb += texture(floor_tex, uv - vec2(texel.x * 2.0, 0.0)).r;
		nb += texture(floor_tex, uv + vec2(0.0, texel.y * 2.0)).r;
		nb += texture(floor_tex, uv - vec2(0.0, texel.y * 2.0)).r;
		float rim = clamp(fl * (1.0 - nb * 0.25) * 1.6, 0.0, 1.0);
		vec3 fc = floor_color;
		if (style == 1) {
			vec2 m = uv * meters_per_uv;
			vec2 g = abs(fract(m / 2.0 - 0.5) - 0.5) * 2.0;
			float grid = 1.0 - smoothstep(0.0, 0.05, min(g.x, g.y) * 0.5);
			fc = detailed_floor_color * (1.0 - 0.07 * grid);
			fc *= 1.0 - 0.18 * rim;
		} else {
			fc *= 1.0 - 0.10 * rim;
		}
		vec3 col = vec3(0.0);
		if (side_view) {
			col = mix(col, air_color, ex);
		}
		col = mix(col, fc, fl * ex);
		col = mix(col, wall_color, so * ex);
		COLOR = vec4(col, 1.0);
	}
}
