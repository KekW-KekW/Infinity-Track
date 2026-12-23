shader_type canvas_item;
// Ritual Room: one splat of blood on the camera glass. `stain` and `relief` are a painted stain picture and its
// normal map (ritual_gore.gd). Blood on glass is a dark, wet film: it soaks up the light of the room behind it, bends
// it at its swollen edges and carries a highlight. Being this close to the lens it is out of focus.

uniform sampler2D stain : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float fade = 1.0;
// how far the blood has run down the glass (0..1 of the picture): the picture is stretched downward by this much
uniform float run = 0.0;
uniform float softness = 1.0;
uniform float bend = 0.014;
uniform vec3 film_thin : source_color = vec3(0.6, 0.03, 0.04);
uniform vec3 film_deep : source_color = vec3(0.13, 0.0, 0.006);
uniform vec3 body : source_color = vec3(0.3, 0.0, 0.012);

void fragment() {
	// the lower half of the picture sags as the blood runs
	vec2 uv = UV;
	float low = smoothstep(0.35, 1.0, uv.y);
	uv.y = mix(uv.y, 0.35 + (uv.y - 0.35) / (1.0 + run * 1.6), low * step(0.35, uv.y));
	vec4 s = textureLod(stain, uv, softness);
	vec4 wide = textureLod(stain, uv, softness + 1.8);
	vec3 n = textureLod(relief, uv, softness).rgb * 2.0 - 1.0;
	float cover = smoothstep(0.18, 0.62, s.a);
	// depth of the film: the painted colour goes dark where the blood lies deep
	float deep = clamp(1.0 - s.r * 2.1, 0.0, 1.0);
	// a faint thin halo of smeared blood round every splat
	float halo = smoothstep(0.05, 0.5, wide.a) * 0.22;
	vec2 off = n.xy * bend * cover;
	vec3 behind = texture(screen_tex, SCREEN_UV + off).rgb;
	vec3 film = mix(film_thin, film_deep, smoothstep(0.1, 0.85, deep));
	vec3 col = behind * film + body * (0.35 + 0.4 * deep);
	// the swollen edge catches the light: a soft rim and a sharper glint
	vec3 nn = normalize(vec3(n.xy * 1.6, max(n.z, 0.05)));
	float rim = pow(max(dot(nn, normalize(vec3(-0.45, -0.6, 0.66))), 0.0), 10.0);
	float glint = pow(max(dot(nn, normalize(vec3(-0.3, -0.5, 0.8))), 0.0), 60.0);
	col += vec3(1.0, 0.55, 0.5) * rim * 0.28 + vec3(1.0, 0.9, 0.86) * glint * 0.75;
	float a = max(cover * 0.94, halo * (1.0 - cover));
	col = mix(behind * vec3(0.72, 0.2, 0.2), col, clamp(cover / max(a, 0.0001), 0.0, 1.0));
	COLOR = vec4(col, a * fade);
}
