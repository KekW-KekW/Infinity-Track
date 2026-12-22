extends RefCounted
## class_gear.gd: the sculpted class outfits worn by the playable character (Dec 20), built to match the four
## Character Select portraits. Called by player.gd (_apply_class_palette) for classes with a "look" in
## character_roster.gd:
##   nomad   silver astronaut: amber dome visor, helmet rim + ear modules, torn brown scarf and half cape, pouch belt
##   ranger  olive hood + capelet, dark tactical faceplate with a cyan reticle, rebreather, back + hip quivers, pouch belt
##   knight  gunmetal panel helmet with split cyan / magenta visor, antenna, mask filters, riveted pauldrons,
##           twin back thrusters, dark cowl + shoulder cape, pouch belt
##   mage    jagged dark hood, faceless helmet with an orange seam, purple circuit cloak, rune-vial bandolier, pouch belt
## The body itself keeps its armour shapes: make_body_material() repaints the plates / undersuit and turns the suit's
## own light slits into the class colour. Every piece hangs on a BoneAttachment3D (no skeleton / hitbox / animation
## changes) and is placed in the rig's rest-pose model space (height 0.985, +Z = front, +X = the character's left).

## False = no class outfits at all (bodies keep their repaint).
static var gear_enabled: bool = true
## Metres (rig units) the loose cloth edges sway.
static var cloth_sway: float = 0.006
## Size multiplier of belt pouches.
static var pouch_scale: float = 1.0
## Size of the helmets / hoods around the head (1.0 = the first, bulkier build; below about 0.93 the suit's own helmet pokes through).
static var helmet_scale: float = 0.94
## How much the outfit helmet is let out again on a shrunk head (0 = shrinks exactly with the head bone, 1 = keeps its size).
static var head_fit: float = 0.25
## Space Nomad visor: glow of the amber glass (low = tinted glass) and strength of its shine highlight.
static var nomad_visor_glow: float = 0.42
static var nomad_visor_shine: float = 1.3
## Brightness multiplier of every glowing outfit part (visors, reticle, vials, circuits).
static var glow_scale: float = 1.0

const HEAD := Vector3(0.0, 0.892, 0.006) # centre of the helmet in rest space
const NOISE := """
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
"""
## Woodland camouflage (Marine): four-colour blotches. p = pattern coordinates (already scaled).
const CAMO_FN := """
vec3 camo4(vec2 p, vec3 c0, vec3 c1, vec3 c2, vec3 c3) {
	vec2 w = p + 1.6 * vec2(vn(p * 0.9 + 3.1), vn(p * 0.9 + 17.7));
	float a = vn(w * 0.55 + 4.0) * 0.65 + vn(w * 1.3 + 9.0) * 0.35;
	float b = vn(w * 0.6 + 31.0) * 0.65 + vn(w * 1.4 + 2.0) * 0.35;
	float d = vn(w * 0.8 + 57.0) * 0.7 + vn(w * 1.9 + 23.0) * 0.3;
	vec3 c = c0;
	c = mix(c, c1, smoothstep(0.5, 0.53, a));
	c = mix(c, c2, smoothstep(0.55, 0.58, b));
	c = mix(c, c3, smoothstep(0.63, 0.66, d));
	return c;
}
"""
const BODY_SHADER := """shader_type spatial;
uniform sampler2D base_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_tex = false;
uniform vec3 plate : source_color = vec3(0.7);
uniform vec3 suit : source_color = vec3(0.08);
uniform vec3 led_a : source_color = vec3(1.0, 0.45, 0.1);
uniform vec3 led_b : source_color = vec3(1.0, 0.45, 0.1);
uniform float led_strength = 2.2;
uniform float plate_metal = 0.8;
uniform float plate_rough = 0.42;
uniform float plate_cut = 0.13;
uniform float plate_gain = 2.4;
uniform float camo = 0.0; // 1 = woodland camouflage over plates and undersuit (Marine)
uniform float camo_scale = 46.0;
uniform vec3 camo_a : source_color = vec3(0.23, 0.25, 0.14);
uniform vec3 camo_b : source_color = vec3(0.09, 0.12, 0.07);
uniform vec3 camo_c : source_color = vec3(0.25, 0.18, 0.1);
uniform vec3 camo_d : source_color = vec3(0.035, 0.04, 0.03);
varying float lx;
""" + NOISE + CAMO_FN + """
void vertex() { lx = VERTEX.x; }
void fragment() {
	vec3 t = has_tex ? texture(base_tex, UV).rgb : vec3(0.12);
	float lum = dot(t, vec3(0.3, 0.5, 0.2));
	float g = sqrt(lum); // the suit texture is very dark: work in perceptual brightness
	float led = smoothstep(0.012, 0.07, t.r - t.b) * step(t.g, t.r);
	float pm = smoothstep(plate_cut - 0.03, plate_cut + 0.04, g) * (1.0 - led);
	vec3 c = mix(suit * (0.5 + g * 3.0), plate * clamp(0.4 + g * plate_gain, 0.0, 1.25), pm);
	if (camo > 0.0) {
		vec3 k = camo4(UV * camo_scale, camo_a, camo_b, camo_c, camo_d);
		c = mix(c, k * mix(0.45 + g * 2.4, clamp(0.55 + g * plate_gain, 0.0, 1.3), pm), camo);
	}
	ALBEDO = c * (1.0 - led * 0.8);
	METALLIC = pm * plate_metal;
	ROUGHNESS = mix(0.88, plate_rough, pm);
	EMISSION = mix(led_a, led_b, smoothstep(-0.004, 0.004, lx)) * led * led_strength * (0.4 + g * 1.2);
}
"""
const CLOTH_SHADER := """shader_type spatial;
render_mode cull_disabled;
uniform vec3 color : source_color = vec3(0.3, 0.25, 0.18);
uniform vec3 trim : source_color = vec3(0.5, 0.45, 0.35);
uniform float tatter = 0.16;
uniform float holes = 0.0;
uniform vec3 circuit : source_color = vec3(0.7, 0.5, 1.0);
uniform float circuit_strength = 0.0;
uniform float sway = 0.006;
uniform float seed = 0.0;
""" + NOISE + """
void vertex() {
	float k = UV.y * UV.y;
	VERTEX.x += sin(TIME * 1.7 + VERTEX.y * 9.0 + seed) * sway * k;
	VERTEX.z += cos(TIME * 1.3 + VERTEX.x * 11.0 + seed) * sway * k;
}
void fragment() {
	float edge = 1.0 - UV.y;
	float cut = tatter * (0.2 + 0.8 * pow(vn(vec2(UV.x * 19.0 + seed, 1.3)), 1.4)) * (0.5 + 0.5 * vn(vec2(UV.x * 61.0, seed)));
	cut += tatter * 0.55 * smoothstep(0.55, 0.8, vn(vec2(UV.x * 43.0 - seed, 7.7))) * vn(vec2(UV.x * 131.0, 2.0)); // long ripped strips
	if (edge < cut) { discard; }
	if (holes > 0.0 && UV.y > 0.45 && vn(UV * vec2(17.0, 11.0) + seed * 3.1) * (0.6 + 0.4 * vn(UV * 53.0)) > 1.0 - holes * 0.17) { discard; }
	float weave = 0.8 + 0.2 * vn(UV * vec2(190.0, 250.0));
	float blot = 0.7 + 0.55 * vn(UV * vec2(5.0, 7.0) + seed);
	float fold = 0.85 + 0.15 * sin(UV.x * 38.0 + vn(UV * 6.0) * 5.0);
	float fray = smoothstep(cut + 0.06, cut, edge);
	vec3 c = mix(color * weave * blot * fold, trim, fray * 0.75);
	ALBEDO = c;
	ROUGHNESS = 0.96;
	if (circuit_strength > 0.0) {
		vec2 g = UV * vec2(16.0, 26.0);
		vec2 id = floor(g); vec2 f = fract(g);
		float run = h21(vec2(id.x, floor(id.y / 5.0)) + seed); // long vertical traces, a few cells each
		float r = h21(id + seed);
		float line = 0.0;
		if (run < 0.2) { line = step(abs(f.x - 0.5), 0.05); }
		if (run < 0.2 && r < 0.18) { line += step(abs(f.y - 0.5), 0.05) * step(0.5, f.x); } // branch to the right
		if (run >= 0.2 && run < 0.26 && r < 0.3) { line = step(abs(length(f - 0.5) - 0.26), 0.06) + step(length(f - 0.5), 0.08); } // node
		float pulse = 0.55 + 0.45 * sin(TIME * 2.0 + id.y * 0.9 + id.x * 1.7);
		EMISSION = circuit * min(line, 1.0) * circuit_strength * pulse * (1.0 - fray);
	}
}
"""
const METAL_SHADER := """shader_type spatial;
render_mode cull_disabled;
uniform vec3 color : source_color = vec3(0.45);
uniform float metallic = 0.85;
uniform float rough = 0.42;
uniform float wear = 0.5;
uniform float panels = 0.0;
varying vec3 lp;
""" + NOISE + """
void vertex() { lp = VERTEX; }
void fragment() {
	float grain = (vn(lp.xy * 70.0) + vn(lp.yz * 70.0) + vn(lp.zx * 70.0)) / 3.0;
	float grime = vn(lp.xy * 14.0 + lp.z * 9.0);
	float scratch = step(0.86, vn(vec2(lp.x * 420.0 + lp.z * 130.0, lp.y * 26.0)));
	vec3 c = color * (0.74 + 0.36 * grain) * (1.0 - wear * 0.45 * grime);
	c = mix(c, color * 1.6 + 0.05, scratch * wear * 0.5);
	float r = rough + 0.25 * grime * wear;
	if (panels > 0.0) {
		vec2 f = abs(fract(UV * panels) - 0.5);
		float groove = smoothstep(0.455, 0.5, max(f.x, f.y));
		c *= 1.0 - 0.8 * groove;
		r = mix(r, 0.9, groove);
	}
	ALBEDO = c;
	METALLIC = metallic;
	ROUGHNESS = clamp(r, 0.05, 1.0);
}
"""
## Camouflage-printed hard gear (Marine helmet, plates, pouches): pattern in the piece's own space, worn edges.
const CAMO_SHADER := """shader_type spatial;
render_mode cull_disabled;
uniform vec3 camo_a : source_color = vec3(0.23, 0.25, 0.14);
uniform vec3 camo_b : source_color = vec3(0.09, 0.12, 0.07);
uniform vec3 camo_c : source_color = vec3(0.25, 0.18, 0.1);
uniform vec3 camo_d : source_color = vec3(0.035, 0.04, 0.03);
uniform float scale = 30.0;
uniform float shade = 1.0;
uniform float rough = 0.7;
uniform float wear = 0.5;
uniform float seed = 0.0;
varying vec3 lp;
""" + NOISE + CAMO_FN + """
void vertex() { lp = VERTEX; }
void fragment() {
	vec3 n = abs(normalize(cross(dFdx(lp), dFdy(lp))));
	vec2 p = (n.z > n.x && n.z > n.y) ? lp.xy : ((n.x > n.y) ? lp.zy : lp.xz);
	vec3 c = camo4(p * scale + seed, camo_a, camo_b, camo_c, camo_d) * shade;
	float grain = vn(p * 600.0);
	float grime = vn(p * 40.0 + 5.0);
	float scuff = smoothstep(0.72, 0.9, vn(p * 90.0 + 2.0)) * wear;
	c *= (0.82 + 0.3 * grain) * (1.0 - 0.3 * wear * grime);
	c = mix(c, vec3(0.42, 0.43, 0.38), scuff * 0.35);
	ALBEDO = c;
	METALLIC = 0.12 + 0.3 * scuff;
	ROUGHNESS = clamp(rough - 0.2 * scuff + 0.15 * grime, 0.2, 1.0);
}
"""
const GLASS_SHADER := """shader_type spatial;
render_mode cull_disabled;
uniform vec3 col_a : source_color = vec3(1.0, 0.75, 0.2);
uniform vec3 col_b : source_color = vec3(0.9, 0.35, 0.02);
uniform vec3 col_side : source_color = vec3(1.0, 0.2, 0.9);
uniform float side_start = 2.0;
uniform float strength = 1.6;
uniform vec2 hot = vec2(0.62, 0.3);
uniform float spot_strength = 0.9;
uniform float tint = 0.3;
void fragment() {
	float d = length((UV - 0.5) * vec2(1.0, 1.25));
	vec3 c = mix(col_a, col_b, smoothstep(0.05, 0.6, d));
	c = mix(c, col_side, smoothstep(side_start, side_start + 0.03, abs(UV.x - 0.5)));
	float spot = smoothstep(0.16, 0.0, length(UV - hot));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = c * tint;
	METALLIC = 0.5;
	ROUGHNESS = 0.08;
	EMISSION = c * strength * (0.5 + 0.5 * (1.0 - d)) + vec3(1.0) * (spot * spot_strength + fres * 0.2) + c * fres * 0.6;
}
"""

static var _shaders: Dictionary = {}

static func _shader(code: String) -> Shader:
	if not _shaders.has(code):
		var s := Shader.new()
		s.code = code
		_shaders[code] = s
	return _shaders[code]

static func _mat(code: String, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(code)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m

## Body repaint: armour plates, undersuit and the suit's light slits in the class colours (keeps the model's own detail).
static func make_body_material(look: Dictionary, base_tex: Texture2D = null) -> ShaderMaterial:
	var m := _mat(BODY_SHADER, {})
	for k in ["plate", "suit", "led_a", "led_b", "led_strength", "plate_metal", "plate_rough", "plate_cut", "plate_gain",
			"camo", "camo_scale", "camo_a", "camo_b", "camo_c", "camo_d"]:
		if look.has(k):
			m.set_shader_parameter(k, look[k])
	if base_tex != null:
		m.set_shader_parameter("base_tex", base_tex)
		m.set_shader_parameter("has_tex", true)
	return m

static func _cloth(col: Color, tatter: float, seed: float, holes: float = 0.0, circuit: Color = Color.BLACK, circuit_strength: float = 0.0) -> ShaderMaterial:
	return _mat(CLOTH_SHADER, {"color": col, "trim": col.lightened(0.28), "tatter": tatter, "seed": seed, "holes": holes,
		"circuit": circuit, "circuit_strength": circuit_strength * glow_scale, "sway": cloth_sway})

static func _metal(col: Color, rough: float = 0.42, wear: float = 0.5, panels: float = 0.0, metallic: float = 0.85) -> ShaderMaterial:
	return _mat(METAL_SHADER, {"color": col, "rough": rough, "wear": wear, "panels": panels, "metallic": metallic})

static func _glow(col: Color, energy: float = 2.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col.darkened(0.3)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy * glow_scale
	m.roughness = 0.3
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

# ---------------------------------------------------------------- mesh helpers

## Parametric surface: fn(u, v) -> Vector3 over a (nu x nv) grid, UV = (u, v).
static func _grid(fn: Callable, nu: int, nv: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for j in nv + 1:
		for i in nu + 1:
			var u := float(i) / float(nu)
			var v := float(j) / float(nv)
			st.set_uv(Vector2(u, v))
			st.add_vertex(fn.call(u, v))
	for j in nv:
		for i in nu:
			var a := j * (nu + 1) + i
			var b := a + 1
			var c := a + nu + 1
			var d := c + 1
			st.add_index(a); st.add_index(b); st.add_index(c)
			st.add_index(b); st.add_index(d); st.add_index(c)
	st.generate_normals()
	return st.commit()

## Point on an ellipsoid: th = azimuth (0 = front, + toward the character's left), ph = angle down from the top.
static func _e(c: Vector3, r: Vector3, th: float, ph: float) -> Vector3:
	return c + Vector3(r.x * sin(ph) * sin(th), r.y * cos(ph), r.z * sin(ph) * cos(th))

static func _patch(c: Vector3, r: Vector3, th0: float, th1: float, ph0: float, ph1: float, nu: int = 20, nv: int = 12) -> ArrayMesh:
	var fn := func(u: float, v: float) -> Vector3:
		return _e(c, r, lerpf(th0, th1, u), lerpf(ph0, ph1, v))
	return _grid(fn, nu, nv)

## Rounded block (superellipsoid): reads as a moulded pouch / housing, not a box.
static func _block(size: Vector3, e: float = 0.4) -> ArrayMesh:
	var fn := func(u: float, v: float) -> Vector3:
		var lon := u * TAU
		var lat := (v - 0.5) * PI
		var cl := cos(lat)
		var sl := sin(lat)
		var co := cos(lon)
		var so := sin(lon)
		return Vector3(size.x * 0.5 * signf(cl * co) * pow(absf(cl), e) * pow(absf(co), e),
			size.y * 0.5 * signf(sl) * pow(absf(sl), e),
			size.z * 0.5 * signf(cl * so) * pow(absf(cl), e) * pow(absf(so), e))
	return _grid(fn, 20, 12)

## Surface of revolution around +Y from (radius, y) profile points.
static func _lathe(profile: PackedVector2Array, segs: int = 18) -> ArrayMesh:
	var n := profile.size() - 1
	var fn := func(u: float, v: float) -> Vector3:
		var f := v * float(n)
		var i := mini(int(f), n - 1)
		var p := profile[i].lerp(profile[i + 1], f - float(i))
		return Vector3(cos(u * TAU) * p.x, p.y, sin(u * TAU) * p.x)
	return _grid(fn, segs, n)

static func _basis_y(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var x := y.cross(Vector3.FORWARD)
	if x.length_squared() < 0.0001:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	return Basis(x, y, x.cross(y).normalized())

static func _sock(ctx: Dictionary, suffix: String) -> Node3D:
	var socks: Dictionary = ctx["socks"]
	if socks.has(suffix):
		return socks[suffix]
	var skel: Skeleton3D = ctx["skel"]
	var bone := -1
	for b in skel.get_bone_count():
		if skel.get_bone_name(b).to_lower().ends_with(suffix.to_lower()):
			bone = b
			break
	if bone < 0:
		return null
	var att := BoneAttachment3D.new()
	att.name = "ClassGear_" + suffix
	skel.add_child(att)
	att.bone_idx = bone
	var root := Node3D.new()
	root.name = "Rest"
	att.add_child(root)
	root.transform = skel.get_bone_global_rest(bone).affine_inverse() # children are placed in rest-pose model space
	if suffix == "head": # helmets and hoods shrink around the head centre
		# On a shrunk head (look "head_scale") the suit helmet's lower edge is partly held by the neck, so it shrinks a bit
		# less than the bone: the outfit helmet is let out by head_fit to stay over it.
		var k := helmet_scale * lerpf(1.0, 1.0 / maxf(float(ctx.get("head_scale", 1.0)), 0.1), head_fit)
		root.transform = root.transform * Transform3D(Basis.from_scale(Vector3.ONE * k), HEAD * (1.0 - k))
	socks[suffix] = root
	return root

static func _put(ctx: Dictionary, bone: String, mesh: Mesh, mat: Material, xf: Transform3D = Transform3D.IDENTITY) -> MeshInstance3D:
	var root := _sock(ctx, bone)
	if root == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = xf
	root.add_child(mi)
	return mi

## Round bar / cone from a to b.
static func _rod(ctx: Dictionary, bone: String, a: Vector3, b: Vector3, r0: float, mat: Material, r1: float = -1.0, sides: int = 12) -> void:
	var cm := CylinderMesh.new()
	cm.bottom_radius = r0
	cm.top_radius = r0 if r1 < 0.0 else r1
	cm.height = a.distance_to(b)
	cm.radial_segments = sides
	cm.rings = 1
	_put(ctx, bone, cm, mat, Transform3D(_basis_y(b - a), (a + b) * 0.5))

static func _ball(ctx: Dictionary, bone: String, at: Vector3, r: float, mat: Material, squash: Vector3 = Vector3.ONE) -> void:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 14
	sm.rings = 7
	_put(ctx, bone, sm, mat, Transform3D(Basis.from_scale(squash), at))

static func _ring(ctx: Dictionary, bone: String, at: Vector3, normal: Vector3, r: float, tube: float, mat: Material) -> void:
	var tm := TorusMesh.new()
	tm.inner_radius = r - tube
	tm.outer_radius = r + tube
	tm.rings = 28
	tm.ring_segments = 8
	_put(ctx, bone, tm, mat, Transform3D(_basis_y(normal), at))

## Thin glowing / metal line through points (seams, straps' edges).
static func _line(ctx: Dictionary, bone: String, pts: Array, r: float, mat: Material) -> void:
	for i in pts.size() - 1:
		_rod(ctx, bone, pts[i], pts[i + 1], r, mat, -1.0, 6)
		_ball(ctx, bone, pts[i + 1], r, mat)

## Cloth shell hanging around the body: angle half-widths (around `facing`, PI = the back), radii and heights top -> bottom.
static func _drape(top_y: float, bot_y: float, half_top: float, half_bot: float, r_top: Vector2, r_bot: Vector2, cz: float,
		facing: float = PI, folds: float = 6.0, flare: float = 0.07, dip: float = 0.0, nu: int = 36, nv: int = 14) -> ArrayMesh:
	var fn := func(u: float, v: float) -> Vector3:
		var s := lerpf(-1.0, 1.0, u)
		var ang := facing + s * lerpf(half_top, half_bot, v)
		var ev := 1.0 - (1.0 - v) * (1.0 - v)
		var ripple := 1.0 + flare * sin(s * folds * PI + 0.7) * v
		var rx := lerpf(r_top.x, r_bot.x, ev) * ripple
		var rz := lerpf(r_top.y, r_bot.y, ev) * ripple
		return Vector3(sin(ang) * rx, lerpf(top_y, bot_y, v) - dip * v * cos(s * PI), cz + cos(ang) * rz)
	return _grid(fn, nu, nv)

## Hood: an ellipsoid shell with a face opening (half-angles at brow / eyes / chin) and a pulled-back peak.
static func _hood(c: Vector3, r: Vector3, open_mid: float, open_bot: float, ph1: float, peak: Vector3, jag: float = 0.0) -> ArrayMesh:
	var fn := func(u: float, v: float) -> Vector3:
		var ph := lerpf(0.03, ph1, v)
		var o := open_mid * smoothstep(0.2, 0.5, v)
		o = lerpf(o, open_bot, smoothstep(0.72, 1.0, v))
		var th := lerpf(o, TAU - o, u)
		var p := _e(c, r, th, ph)
		var back := maxf(-cos(th), 0.0)
		p += peak * back * back * exp(-pow((ph - 0.9) / 0.55, 2.0))
		var rim := 1.0 - minf(minf(u, 1.0 - u) * 9.0, 1.0) # the edge of the opening rolls outward a little
		p += Vector3(sin(th), 0.0, cos(th)) * 0.008 * rim
		if jag > 0.0:
			p += Vector3(sin(th), 0.3, cos(th)) * jag * (sin(u * 53.0) * sin(v * 17.0))
		return p
	return _grid(fn, 40, 16)

## Rolled scarf / cowl ring around the neck.
static func _cowl(c: Vector3, rx: float, rz: float, tube: float, lumps: float = 0.25) -> ArrayMesh:
	var fn := func(u: float, v: float) -> Vector3:
		var a := u * TAU
		var b := v * TAU
		var t := tube * (1.0 + lumps * sin(a * 5.0 + 1.0) * 0.5 + lumps * 0.4 * sin(a * 11.0))
		var out := Vector3(sin(a), 0.0, cos(a))
		var ring := Vector3(sin(a) * rx, 0.012 * sin(a * 3.0 + 0.5), cos(a) * rz)
		return c + ring + out * cos(b) * t + Vector3.UP * sin(b) * t * 0.8
	return _grid(fn, 36, 10)

## Pouch belt on the hips: [angle_deg, width, height] per pouch (0 = front, + = the character's left) and a buckle.
static func _belt(ctx: Dictionary, pouches: Array, leather: Color, buckle: Color) -> void:
	var lm := StandardMaterial3D.new()
	lm.albedo_color = leather
	lm.roughness = 0.82
	var flap := StandardMaterial3D.new()
	flap.albedo_color = leather.darkened(0.25)
	flap.roughness = 0.75
	var steel := _metal(buckle, 0.4, 0.5)
	var y := 0.505
	for p: Array in pouches:
		var a := deg_to_rad(float(p[0]))
		var w := float(p[1]) * pouch_scale
		var h := float(p[2]) * pouch_scale
		var out := Vector3(sin(a) * 0.148, 0.0, cos(a) * 0.098)
		var facing := Basis(Vector3.UP, a)
		var at := Vector3(out.x, y - h * 0.32, out.z)
		_put(ctx, "hips", _block(Vector3(w, h, 0.03 * pouch_scale), 0.45), lm, Transform3D(facing, at))
		_put(ctx, "hips", _block(Vector3(w * 1.06, h * 0.5, 0.034 * pouch_scale), 0.5), flap, Transform3D(facing, at + Vector3(0.0, h * 0.27, 0.0) + facing.z * 0.003))
		_ball(ctx, "hips", at + Vector3(0.0, h * 0.06, 0.0) + facing.z * 0.019 * pouch_scale, 0.0045, steel)
	_put(ctx, "hips", _block(Vector3(0.05, 0.034, 0.016), 0.3), steel, Transform3D(Basis.IDENTITY, Vector3(0.0, y, 0.094)))
	_put(ctx, "hips", _block(Vector3(0.022, 0.016, 0.02), 0.3), _metal(buckle.darkened(0.5), 0.5, 0.3), Transform3D(Basis.IDENTITY, Vector3(0.0, y, 0.097)))

# ---------------------------------------------------------------- entry

## Keeps the head bone at the class's head size (look "head_scale") after the animation has posed the skeleton, so the
## suit's own helmet and the outfit's helmet / hood shrink together. Only the head bone's scale is written.
class HeadScale extends SkeletonModifier3D:
	var bone: int = -1
	var size: float = 1.0
	func _process_modification() -> void:
		var sk := get_skeleton()
		if sk != null and bone >= 0:
			sk.set_bone_pose_scale(bone, Vector3.ONE * size)

static func _head_bone(skel: Skeleton3D) -> int:
	for b in skel.get_bone_count():
		if skel.get_bone_name(b).to_lower().ends_with("head"):
			return b
	return -1

static func clear(visual: Node3D) -> void:
	for n in visual.find_children("ClassGear_*", "", true, false):
		if n is BoneAttachment3D or n is SkeletonModifier3D:
			n.get_parent().remove_child(n)
			n.queue_free()
	var skel := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null and _head_bone(skel) >= 0:
		skel.set_bone_pose_scale(_head_bone(skel), Vector3.ONE)

## Builds the outfit of profile["look"]["kit"] on the character under `visual` (and removes the previous one).
static func apply(visual: Node3D, profile: Dictionary) -> void:
	clear(visual)
	var look: Variant = profile.get("look", null)
	if not gear_enabled or not (look is Dictionary):
		return
	var skel := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	var head_size := float((look as Dictionary).get("head_scale", 1.0))
	if not is_equal_approx(head_size, 1.0) and _head_bone(skel) >= 0:
		var hs := HeadScale.new()
		hs.name = "ClassGear_HeadScale"
		hs.bone = _head_bone(skel)
		hs.size = head_size
		skel.add_child(hs)
		skel.set_bone_pose_scale(hs.bone, Vector3.ONE * head_size)
	var ctx := {"skel": skel, "look": look, "socks": {}, "head_scale": head_size}
	match str((look as Dictionary).get("kit", "")):
		"nomad": _kit_nomad(ctx)
		"ranger": _kit_ranger(ctx)
		"knight": _kit_knight(ctx)
		"mage": _kit_mage(ctx)
		"marine": _kit_marine(ctx)
		"parkour": _kit_parkour(ctx)

static func _col(ctx: Dictionary, key: String, fallback: Color) -> Color:
	return (ctx["look"] as Dictionary).get(key, fallback)

# ---------------------------------------------------------------- 1. Space Nomad (amber astronaut)

static func _kit_nomad(ctx: Dictionary) -> void:
	var silver := _metal(_col(ctx, "plate", Color(0.78, 0.8, 0.84)), 0.36, 0.45)
	var dark := _metal(Color(0.16, 0.16, 0.18), 0.5, 0.4)
	var amber := _col(ctx, "visor", Color(1.0, 0.62, 0.08))
	var cloth_col := _col(ctx, "cloth", Color(0.34, 0.26, 0.17))
	# Helmet: silver shell behind and above, the amber dome in front, a rim ring around it and ear modules.
	var r := Vector3(0.112, 0.11, 0.122) # deeper than wide: clears the suit helmet's brow and back after the shrink
	_put(ctx, "head", _patch(HEAD, r, 1.25, TAU - 1.25, 0.03, 2.25, 30, 14), _metal(_col(ctx, "plate", Color(0.78, 0.8, 0.84)), 0.36, 0.45, 5.0))
	_put(ctx, "head", _patch(HEAD, r, -1.25, 1.25, 0.0, 0.52, 22, 6), silver)
	_put(ctx, "head", _patch(HEAD + Vector3(0.0, -0.004, 0.004), Vector3(0.111, 0.107, 0.122), -1.27, 1.27, 0.5, 2.2, 26, 16),
		_mat(GLASS_SHADER, {"col_a": amber, "col_b": amber.darkened(0.55), "strength": nomad_visor_glow * glow_scale, "spot_strength": nomad_visor_shine, "tint": 0.55}))
	var rim: Array = []
	for i in 33: # rim follows the dome's edge: up one side, over the brow, down the other
		var t := float(i) / 32.0
		var th := lerpf(-1.27, 1.27, t)
		rim.append(_e(HEAD, r * 1.02, th, 0.5))
	_line(ctx, "head", rim, 0.0075, silver)
	for s: float in [-1.0, 1.0]:
		var side: Array = []
		for i in 13:
			side.append(_e(HEAD, r * 1.02, s * 1.27, lerpf(0.5, 2.2, float(i) / 12.0)))
		_line(ctx, "head", side, 0.0075, silver)
		_rod(ctx, "head", HEAD + Vector3(s * 0.106, -0.004, -0.006), HEAD + Vector3(s * 0.126, -0.004, -0.006), 0.034, silver, 0.03, 16)
		_rod(ctx, "head", HEAD + Vector3(s * 0.126, -0.004, -0.006), HEAD + Vector3(s * 0.132, -0.004, -0.006), 0.02, dark, 0.018, 12)
		_put(ctx, "head", _block(Vector3(0.012, 0.05, 0.022), 0.35), silver, Transform3D(Basis.IDENTITY, HEAD + Vector3(s * 0.122, 0.036, -0.006)))
	var chin: Array = []
	for i in 21:
		chin.append(_e(HEAD, r * 1.02, lerpf(-1.27, 1.27, float(i) / 20.0), 2.2))
	_line(ctx, "head", chin, 0.009, silver)
	for s: float in [-1.0, 1.0]: # amber marker lights on the jaw ring
		_ball(ctx, "head", _e(HEAD, r * 1.05, s * 0.55, 2.2), 0.006, _glow(amber, 3.0))
	# Torn scarf: rolled collar, a ragged bib on the chest and a half cape off the left shoulder.
	var cm := _cloth(cloth_col, 0.2, 1.0)
	_put(ctx, "spine2", _cowl(Vector3(0.0, 0.805, -0.012), 0.118, 0.112, 0.03), _cloth(cloth_col, 0.0, 2.0))
	_put(ctx, "spine2", _drape(0.8, 0.675, 1.05, 0.5, Vector2(0.125, 0.115), Vector2(0.118, 0.118), -0.008, 0.0, 3.0, 0.03, 0.03, 24, 10), _cloth(cloth_col, 0.42, 3.0))
	_put(ctx, "spine2", _drape(0.805, 0.47, 0.95, 0.6, Vector2(0.135, 0.13), Vector2(0.2, 0.2), -0.03, PI - 0.75, 4.0, 0.08, 0.0, 28, 14), _cloth(cloth_col, 0.26, 4.0, 0.5))
	_belt(ctx, [[-62, 0.05, 0.05], [-32, 0.042, 0.045], [34, 0.042, 0.045], [64, 0.05, 0.05]], Color(0.36, 0.3, 0.2), Color(0.6, 0.62, 0.66))
	# Backpack side canisters with amber status slits.
	for s: float in [-1.0, 1.0]:
		_put(ctx, "spine2", _block(Vector3(0.05, 0.11, 0.05), 0.35), silver, Transform3D(Basis.IDENTITY, Vector3(s * 0.105, 0.77, -0.118)))
		_put(ctx, "spine2", _block(Vector3(0.006, 0.03, 0.02), 0.5), _glow(amber, 2.2), Transform3D(Basis.IDENTITY, Vector3(s * 0.131, 0.785, -0.118)))

# ---------------------------------------------------------------- 2. Bow class (green ranger)

static func _arrows(ctx: Dictionary, bone: String, mouth: Vector3, axis: Vector3, count: int, fletch: Color) -> void:
	var shaft := _metal(Color(0.07, 0.07, 0.08), 0.5, 0.2)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = fletch
	fm.emission_enabled = true
	fm.emission = fletch
	fm.emission_energy_multiplier = 0.55 * glow_scale
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	fm.roughness = 0.8
	var bz := _basis_y(axis)
	for i in count:
		var a := TAU * float(i) / float(count) + 0.4
		var off := (bz.x * cos(a) + bz.z * sin(a)) * 0.016
		var lean := (axis.normalized() + off * 3.5).normalized()
		var base := mouth + off - lean * 0.02
		var tip := base + lean * (0.085 + 0.012 * float(i % 3))
		_rod(ctx, bone, base, tip, 0.0028, shaft, -1.0, 6)
		_rod(ctx, bone, tip, tip + lean * 0.008, 0.004, shaft, 0.003, 6) # nock
		for k in 3: # three swept vanes
			var vb := Basis(lean, TAU * float(k) / 3.0) * _basis_y(lean)
			var q := QuadMesh.new()
			q.size = Vector2(0.014, 0.042)
			var xf := Transform3D(vb, tip - lean * 0.026)
			xf = xf.translated_local(Vector3(0.008, 0.0, 0.0))
			xf.basis = xf.basis * Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.35, 1.0, 0.0), Vector3(0.0, 0.0, 1.0)) # sweep back
			_put(ctx, bone, q, fm, xf)

static func _quiver(ctx: Dictionary, bone: String, base: Vector3, axis: Vector3, length: float, radius: float, fletch: Color, count: int) -> void:
	var shell := _metal(Color(0.2, 0.21, 0.2), 0.55, 0.6)
	var band := _metal(Color(0.42, 0.44, 0.44), 0.4, 0.5)
	var prof := PackedVector2Array([Vector2(0.0, 0.0), Vector2(radius * 0.8, 0.0), Vector2(radius, length * 0.08), Vector2(radius, length * 0.93), Vector2(radius * 1.12, length * 0.95), Vector2(radius * 1.12, length), Vector2(radius * 0.95, length)])
	var xf := Transform3D(_basis_y(axis), base)
	_put(ctx, bone, _lathe(prof, 16), shell, xf)
	var n := axis.normalized()
	for f: float in [0.22, 0.62]:
		_ring(ctx, bone, base + n * length * f, n, radius * 1.03, 0.004, band)
	_arrows(ctx, bone, base + n * length, n, count, fletch)

static func _kit_ranger(ctx: Dictionary) -> void:
	var olive := _col(ctx, "cloth", Color(0.17, 0.22, 0.12))
	var cyan := _col(ctx, "visor", Color(0.25, 0.95, 1.0))
	var fletch := _col(ctx, "fletch", Color(1.0, 0.5, 0.88))
	var shell := _metal(Color(0.1, 0.11, 0.11), 0.38, 0.4, 0.0, 0.7)
	var grey := _metal(Color(0.34, 0.36, 0.36), 0.42, 0.5)
	# Tactical helmet under the hood: dark shell, glossy visor glass, cyan reticle over the right eye, rebreather.
	_put(ctx, "head", _patch(HEAD, Vector3(0.111, 0.111, 0.12), 0.0, TAU, 0.0, 2.45, 32, 16), shell)
	_put(ctx, "head", _patch(HEAD, Vector3(0.113, 0.113, 0.122), -1.0, 1.0, 0.95, 1.75, 22, 10),
		_mat(GLASS_SHADER, {"col_a": Color(0.03, 0.07, 0.08), "col_b": Color(0.01, 0.02, 0.025), "strength": 0.25, "hot": Vector2(0.7, 0.25), "spot_strength": 0.12}))
	var gm := _glow(cyan, 3.2)
	var eye := _e(HEAD, Vector3(0.115, 0.115, 0.124), -0.38, 1.36)
	var nrm := (eye - HEAD).normalized()
	_ring(ctx, "head", eye, nrm, 0.027, 0.0022, gm)
	_ring(ctx, "head", eye, nrm, 0.014, 0.002, gm)
	_ball(ctx, "head", eye, 0.0045, gm)
	var bx := nrm.cross(Vector3.UP).normalized()
	var by := bx.cross(nrm).normalized()
	for k in 4: # reticle ticks
		var d := (bx * cos(k * PI * 0.5) + by * sin(k * PI * 0.5))
		_rod(ctx, "head", eye + d * 0.03, eye + d * 0.04, 0.0018, gm, -1.0, 6)
	_put(ctx, "head", _block(Vector3(0.062, 0.05, 0.04), 0.45), grey, Transform3D(Basis.IDENTITY, HEAD + Vector3(0.0, -0.062, 0.092)))
	for s: float in [-1.0, 1.0]:
		var can := HEAD + Vector3(s * 0.048, -0.066, 0.088)
		var out := Vector3(s * 0.5, -0.12, 0.85).normalized()
		_rod(ctx, "head", can, can + out * 0.026, 0.017, grey, 0.0155, 14)
		_rod(ctx, "head", can + out * 0.026, can + out * 0.03, 0.012, shell, 0.01, 12)
		_ring(ctx, "head", can + out * 0.016, out, 0.0172, 0.0018, shell)
	# Hood + capelet in torn olive cloth.
	_put(ctx, "head", _hood(HEAD + Vector3(0.0, 0.006, 0.008), Vector3(0.128, 0.126, 0.136), 0.82, 0.62, 2.35, Vector3(0.0, 0.012, -0.03)), _cloth(olive, 0.05, 5.0))
	_put(ctx, "spine2", _cowl(Vector3(0.0, 0.81, -0.01), 0.125, 0.118, 0.028), _cloth(olive, 0.0, 6.0))
	_put(ctx, "spine2", _drape(0.82, 0.62, PI, PI, Vector2(0.118, 0.11), Vector2(0.2, 0.15), -0.012, PI, 9.0, 0.07, 0.03, 48, 14), _cloth(olive, 0.42, 7.0, 0.35))
	# Quivers: one across the back (fletching over the right shoulder), one on the right hip.
	_quiver(ctx, "spine2", Vector3(0.03, 0.66, -0.17), Vector3(-0.55, 1.0, -0.05), 0.2, 0.034, fletch, 5)
	_quiver(ctx, "hips", Vector3(-0.152, 0.34, -0.06), Vector3(-0.05, 1.0, 0.36), 0.17, 0.03, fletch, 5)
	_belt(ctx, [[-40, 0.04, 0.046], [-16, 0.036, 0.042], [18, 0.036, 0.042], [42, 0.04, 0.046], [78, 0.05, 0.06]], Color(0.36, 0.25, 0.16), Color(0.55, 0.57, 0.58))
	# Chest strap for the back quiver.
	var strap := StandardMaterial3D.new()
	strap.albedo_color = Color(0.3, 0.2, 0.13)
	strap.roughness = 0.8
	_line(ctx, "spine2", [Vector3(-0.1, 0.8, 0.07), Vector3(-0.04, 0.73, 0.108), Vector3(0.04, 0.65, 0.108), Vector3(0.1, 0.58, 0.085)], 0.008, strap)

# ---------------------------------------------------------------- 3. Zweihander class (heavy knight-trooper)

static func _kit_knight(ctx: Dictionary) -> void:
	var steel_col := _col(ctx, "plate", Color(0.42, 0.44, 0.47))
	var steel := _metal(steel_col, 0.4, 0.8)
	var dark := _metal(steel_col.darkened(0.55), 0.5, 0.6)
	var cyan := _col(ctx, "led_a", Color(0.25, 0.9, 1.0))
	var magenta := _col(ctx, "led_b", Color(1.0, 0.25, 0.9))
	var cloth_col := _col(ctx, "cloth", Color(0.2, 0.2, 0.17))
	var r := Vector3(0.114, 0.113, 0.124)
	# Panel helmet: riveted shell, brow ridge, split visor (cyan glass, magenta side slits), mask with twin filters.
	_put(ctx, "head", _patch(HEAD, r, 0.0, TAU, 0.0, 2.4, 36, 18), _metal(steel_col, 0.4, 0.8, 6.0))
	_put(ctx, "head", _patch(HEAD, r * 1.035, -1.25, 1.25, 0.98, 1.2, 24, 4), steel)
	_put(ctx, "head", _patch(HEAD, r * 1.02, -1.12, 1.12, 1.2, 1.74, 26, 10),
		_mat(GLASS_SHADER, {"col_a": cyan, "col_b": Color(0.01, 0.03, 0.07), "col_side": magenta, "side_start": 0.435, "strength": 1.5 * glow_scale, "hot": Vector2(0.42, 0.4), "spot_strength": 0.5}))
	for s: float in [-1.0, 1.0]: # magenta brow slits
		var slit := _e(HEAD, r * 1.045, s * 0.5, 1.09)
		_put(ctx, "head", _block(Vector3(0.03, 0.007, 0.006), 0.5), _glow(magenta, 3.0), Transform3D(Basis(Vector3.UP, s * 0.5), slit))
	_put(ctx, "head", _patch(HEAD, r * 1.04, -0.62, 0.62, 1.74, 2.3, 16, 8), dark)
	_put(ctx, "head", _block(Vector3(0.05, 0.05, 0.05), 0.5), steel, Transform3D(Basis.IDENTITY, HEAD + Vector3(0.0, -0.066, 0.1)))
	for s: float in [-1.0, 1.0]:
		var can := HEAD + Vector3(s * 0.036, -0.058, 0.1)
		var out := Vector3(s * 0.6, -0.05, 0.8).normalized()
		_rod(ctx, "head", can, can + out * 0.03, 0.017, steel, 0.0155, 14)
		_ring(ctx, "head", can + out * 0.031, out, 0.011, 0.0035, dark)
		_ball(ctx, "head", can + out * 0.03, 0.0075, _glow(magenta, 2.6), Vector3(1.0, 1.0, 0.5))
		# ear housings with magenta rings
		var ear := HEAD + Vector3(s * 0.112, -0.004, -0.004)
		_rod(ctx, "head", ear, ear + Vector3(s * 0.02, 0.0, 0.0), 0.036, steel, 0.031, 16)
		_ring(ctx, "head", ear + Vector3(s * 0.021, 0.0, 0.0), Vector3(s, 0.0, 0.0), 0.02, 0.0045, _glow(magenta, 2.6))
		_ball(ctx, "head", ear + Vector3(s * 0.022, 0.0, 0.0), 0.011, dark)
	for i in 9: # rivets along the crest and brow
		_ball(ctx, "head", _e(HEAD, r * 1.01, 0.0, 0.15 + 0.1 * float(i)) if i < 5 else _e(HEAD, r * 1.045, lerpf(-1.0, 1.0, float(i - 5) / 3.0), 1.09), 0.0042, steel)
	# Antenna and helmet lamp on the right side.
	_rod(ctx, "head", HEAD + Vector3(-0.112, 0.03, -0.01), HEAD + Vector3(-0.114, 0.18, -0.012), 0.0022, dark, 0.001, 6)
	_rod(ctx, "head", HEAD + Vector3(-0.112, 0.02, -0.01), HEAD + Vector3(-0.113, 0.05, -0.011), 0.005, steel, 0.004, 8)
	var lamp := _e(HEAD, r * 1.03, -0.7, 0.92)
	var lout := (lamp - HEAD).normalized()
	_rod(ctx, "head", lamp - lout * 0.004, lamp + lout * 0.018, 0.015, steel, 0.014, 12)
	_ball(ctx, "head", lamp + lout * 0.018, 0.0085, _glow(cyan, 2.4), Vector3(1.0, 1.0, 0.55))
	# Riveted pauldrons on the upper arms (two overlapping plates each).
	for s: float in [-1.0, 1.0]:
		var bone := "leftarm" if s > 0.0 else "rightarm"
		var pc := Vector3(s * 0.155, 0.785, -0.016)
		_put(ctx, bone, _patch(pc, Vector3(0.095, 0.07, 0.085), 0.0, TAU, 0.0, 1.5, 24, 10), steel)
		_put(ctx, bone, _patch(pc + Vector3(s * 0.035, -0.035, 0.0), Vector3(0.075, 0.06, 0.075), 0.0, TAU, 0.25, 1.55, 24, 8), _metal(steel_col.darkened(0.15), 0.42, 0.8))
		for k in 7:
			_ball(ctx, bone, _e(pc, Vector3(0.096, 0.071, 0.086), TAU * float(k) / 7.0, 1.32), 0.0055, steel)
		_ball(ctx, bone, pc + Vector3(s * 0.02, 0.071, 0.0), 0.012, dark, Vector3(1.0, 0.5, 1.0))
	# Twin thrusters behind the shoulders.
	for s: float in [-1.0, 1.0]:
		var base := Vector3(s * 0.075, 0.775, -0.14)
		var axis := Vector3(s * 0.75, 0.62, -0.1).normalized()
		var prof := PackedVector2Array([Vector2(0.0, -0.02), Vector2(0.036, -0.02), Vector2(0.045, 0.0), Vector2(0.045, 0.085), Vector2(0.05, 0.09), Vector2(0.05, 0.125), Vector2(0.04, 0.125), Vector2(0.034, 0.07), Vector2(0.0, 0.07)])
		_put(ctx, "spine2", _lathe(prof, 20), steel, Transform3D(_basis_y(axis), base))
		_ring(ctx, "spine2", base + axis * 0.04, axis, 0.0465, 0.0035, dark)
		_put(ctx, "spine2", _block(Vector3(0.07, 0.07, 0.05), 0.4), dark, Transform3D(Basis.IDENTITY, Vector3(s * 0.05, 0.78, -0.125)))
	# Cowl and a torn cape off the left shoulder.
	_put(ctx, "spine2", _cowl(Vector3(0.0, 0.802, -0.01), 0.128, 0.12, 0.03, 0.35), _cloth(cloth_col, 0.0, 8.0))
	_put(ctx, "spine2", _drape(0.805, 0.69, 1.3, 0.75, Vector2(0.13, 0.12), Vector2(0.13, 0.122), -0.008, 0.0, 3.0, 0.03, 0.03, 26, 10), _cloth(cloth_col, 0.5, 9.0))
	_put(ctx, "spine2", _drape(0.81, 0.36, 1.05, 0.7, Vector2(0.14, 0.135), Vector2(0.23, 0.22), -0.03, PI - 0.85, 5.0, 0.09, 0.0, 30, 16), _cloth(cloth_col, 0.24, 10.0, 0.6))
	_belt(ctx, [[-58, 0.052, 0.055], [-30, 0.046, 0.05], [30, 0.046, 0.05], [58, 0.052, 0.055]], Color(0.36, 0.26, 0.17), Color(0.55, 0.57, 0.6))
	# Crossed chest harness.
	var strap := StandardMaterial3D.new()
	strap.albedo_color = Color(0.33, 0.23, 0.15)
	strap.roughness = 0.8
	for s: float in [-1.0, 1.0]:
		_line(ctx, "spine2", [Vector3(s * 0.1, 0.795, 0.07), Vector3(s * 0.035, 0.72, 0.11), Vector3(-s * 0.05, 0.63, 0.105), Vector3(-s * 0.1, 0.57, 0.085)], 0.007, strap)

# ---------------------------------------------------------------- 4. Mage / staff class (arcane technomancer)

static func _vial(ctx: Dictionary, bone: String, at: Vector3, axis: Vector3, length: float, radius: float, glow: Color, brass: Color) -> void:
	var n := axis.normalized()
	var cap := _metal(brass, 0.35, 0.5)
	_rod(ctx, bone, at - n * length * 0.5, at - n * length * 0.3, radius * 1.1, cap, -1.0, 12)
	_rod(ctx, bone, at + n * length * 0.3, at + n * length * 0.5, radius * 1.1, cap, radius * 0.8, 12)
	_rod(ctx, bone, at - n * length * 0.3, at + n * length * 0.3, radius, _glow(glow, 2.4), -1.0, 12)
	_ring(ctx, bone, at, n, radius * 1.02, 0.0018, cap)

static func _kit_mage(ctx: Dictionary) -> void:
	var hood_col := _col(ctx, "hood", Color(0.15, 0.14, 0.16))
	var cloak := _col(ctx, "cloth", Color(0.25, 0.13, 0.38))
	var circuits := _col(ctx, "circuit", Color(0.78, 0.55, 1.0))
	var orange := _col(ctx, "visor", Color(1.0, 0.5, 0.1))
	var brass := Color(0.62, 0.45, 0.22)
	var r := Vector3(0.115, 0.115, 0.126)
	# Faceless helmet: smooth black plate with the glowing seam (brow line, cheek lines, V at the chin).
	_put(ctx, "head", _patch(HEAD, r, 0.0, TAU, 0.0, 2.45, 32, 16), _metal(Color(0.035, 0.035, 0.04), 0.22, 0.15, 0.0, 0.6))
	var seam_m := _glow(orange, 3.4)
	var seam: Array = []
	for p: Array in [[0.0, 0.95], [-0.25, 0.96], [-0.5, 0.98], [-0.76, 1.3], [-0.62, 1.62], [-0.4, 1.9], [0.0, 2.2], [0.4, 1.9], [0.62, 1.62], [0.76, 1.3], [0.5, 0.98], [0.25, 0.96], [0.0, 0.95]]:
		seam.append(_e(HEAD, r * 1.012, float(p[0]), float(p[1])))
	_line(ctx, "head", seam, 0.0026, seam_m)
	# Jagged hood with a pulled-back point, purple mantle + long circuit cloak, open at the front.
	_put(ctx, "head", _hood(HEAD + Vector3(0.0, 0.008, 0.006), Vector3(0.134, 0.132, 0.143), 0.86, 0.7, 2.3, Vector3(0.0, 0.05, -0.075), 0.0035), _cloth(hood_col, 0.07, 11.0))
	_put(ctx, "spine2", _cowl(Vector3(0.0, 0.812, -0.008), 0.132, 0.124, 0.034, 0.3), _cloth(cloak, 0.0, 12.0, 0.0, circuits, 1.2))
	_put(ctx, "spine2", _drape(0.82, 0.66, PI, PI, Vector2(0.122, 0.114), Vector2(0.2, 0.152), -0.012, PI, 9.0, 0.07, 0.045, 48, 14), _cloth(cloak, 0.4, 13.0, 0.2, circuits, 1.3))
	_put(ctx, "spine2", _drape(0.79, 0.16, 2.0, 2.2, Vector2(0.135, 0.13), Vector2(0.27, 0.24), -0.02, PI, 9.0, 0.08, 0.0, 48, 22), _cloth(cloak, 0.2, 14.0, 0.7, circuits, 1.5))
	# Brooch on the left shoulder.
	var br := Vector3(0.085, 0.795, 0.096)
	_rod(ctx, "spine2", br, br + Vector3(0.0, 0.0, 0.01), 0.02, _metal(brass, 0.35, 0.5), 0.018, 16)
	_ring(ctx, "spine2", br + Vector3(0.0, 0.0, 0.011), Vector3(0, 0, 1), 0.011, 0.003, _glow(orange, 3.0))
	_ball(ctx, "spine2", br + Vector3(0.0, 0.0, 0.011), 0.005, _glow(orange, 3.0))
	# Bandolier of rune vials across the chest.
	var strap := StandardMaterial3D.new()
	strap.albedo_color = Color(0.3, 0.2, 0.14)
	strap.roughness = 0.8
	var path: Array = [Vector3(-0.11, 0.78, 0.07), Vector3(-0.065, 0.715, 0.108), Vector3(0.015, 0.63, 0.106), Vector3(0.09, 0.565, 0.088)]
	_line(ctx, "spine2", path, 0.011, strap)
	var along := (path[2] - path[1] as Vector3).normalized()
	var across := along.cross(Vector3(0, 0, 1)).normalized()
	for i in 4:
		var at: Vector3 = (path[1] as Vector3).lerp(path[2], -0.25 + 0.45 * float(i)) + Vector3(0.0, 0.0, 0.016)
		_vial(ctx, "spine2", at, across + Vector3(0.0, 0.0, 0.05), 0.05, 0.0095, orange.lightened(0.15), brass)
		_rod(ctx, "spine2", at - across * 0.012 + Vector3(0, 0, 0.004), at + across * 0.012 + Vector3(0, 0, 0.004), 0.0118, strap, -1.0, 10) # holding loop
	_belt(ctx, [[-56, 0.046, 0.05], [28, 0.044, 0.05], [52, 0.046, 0.052], [84, 0.056, 0.07]], Color(0.36, 0.26, 0.18), Color(0.5, 0.5, 0.54))
	_vial(ctx, "hips", Vector3(-0.07, 0.475, 0.1), Vector3.UP, 0.05, 0.0095, orange.lightened(0.15), brass)

# ---------------------------------------------------------------- 5. Parkour class "Speedy" (cyber-oni mask, techwear, carabiner)

## Rest-space position of a bone's origin (hands, feet, ...), or `fallback` when the rig has no such bone.
static func _bone_rest(ctx: Dictionary, suffix: String, fallback: Vector3) -> Vector3:
	var skel: Skeleton3D = ctx["skel"]
	for b in skel.get_bone_count():
		if skel.get_bone_name(b).to_lower().ends_with(suffix.to_lower()):
			return skel.get_bone_global_rest(b).origin
	return fallback

static func _kit_parkour(ctx: Dictionary) -> void:
	var jacket := _col(ctx, "plate", Color(0.11, 0.115, 0.125))
	var cyan := _col(ctx, "led_a", Color(0.2, 0.95, 1.0))
	var magenta := _col(ctx, "led_b", Color(1.0, 0.2, 0.75))
	var scarf_col := _col(ctx, "cloth", Color(0.46, 0.36, 0.2))
	var mask_col := _col(ctx, "mask", Color(0.33, 0.34, 0.37))
	var hair_col := _col(ctx, "hair", Color(0.045, 0.04, 0.045))
	var mask := _metal(mask_col, 0.38, 0.55, 5.0, 0.7)
	var mask_dark := _metal(mask_col.darkened(0.6), 0.45, 0.5, 0.0, 0.6)
	var steel := _metal(Color(0.62, 0.64, 0.68), 0.3, 0.45)
	var tech := _metal(jacket.darkened(0.25), 0.62, 0.35, 0.0, 0.25)
	var cyan_g := _glow(cyan, 3.2)
	var mag_g := _glow(magenta, 2.8)
	var strap := StandardMaterial3D.new()
	strap.albedo_color = Color(0.07, 0.075, 0.07)
	strap.roughness = 0.85
	var r := Vector3(0.113, 0.112, 0.124)
	# Messy dark hair: a cap over the skull plus swept tufts sticking out of the top, sides and back.
	var hm := StandardMaterial3D.new()
	hm.albedo_color = hair_col
	hm.roughness = 0.55
	hm.metallic = 0.15
	_put(ctx, "head", _patch(HEAD + Vector3(0.0, 0.004, -0.004), r * 1.045, 0.0, TAU, 0.0, 1.0, 30, 8), hm)
	_put(ctx, "head", _patch(HEAD + Vector3(0.0, 0.0, -0.012), r * 1.04, 1.1, TAU - 1.1, 0.9, 1.9, 24, 8), hm)
	for i in 15:
		var th := TAU * float(i) / 15.0 + 0.2
		var ph := 0.3 + 0.5 * fposmod(float(i) * 0.618, 1.0)
		var root := _e(HEAD, r * 1.03, th, ph)
		var dir := ((root - HEAD).normalized() + Vector3(sin(float(i) * 2.3) * 0.5, 0.45, cos(float(i) * 1.7) * 0.4 - 0.15)).normalized()
		var len := 0.034 + 0.026 * fposmod(float(i) * 0.37, 1.0)
		_rod(ctx, "head", root - dir * 0.008, root + dir * len, 0.0105, hm, 0.0012, 6)
	for s: float in [-1.0, 1.0]: # fringe falling over the brow and side locks past the mask edge
		_rod(ctx, "head", _e(HEAD, r * 1.04, s * 0.55, 0.78), _e(HEAD, r * 1.05, s * 0.86, 1.0) + Vector3(0.0, -0.01, 0.012), 0.012, hm, 0.002, 6)
		_rod(ctx, "head", _e(HEAD, r * 1.04, s * 1.25, 1.15), _e(HEAD, r * 1.05, s * 1.3, 1.9) + Vector3(0.0, 0.0, 0.0), 0.011, hm, 0.002, 6)
	# Grey cyber-oni mask: brow plate, cheek plates, nose bridge, fanged jaw, two swept horns, glowing cyan eyes, magenta trim.
	_put(ctx, "head", _patch(HEAD, r * 1.02, -1.18, 1.18, 0.86, 2.42, 30, 14), mask)
	_put(ctx, "head", _patch(HEAD, r * 1.05, -1.1, 1.1, 0.86, 1.1, 26, 4), _metal(mask_col.lightened(0.08), 0.35, 0.6)) # heavy brow ridge
	_put(ctx, "head", _patch(HEAD, r * 1.045, -0.2, 0.2, 1.1, 2.0, 8, 10), mask) # raised nose bridge
	for s: float in [-1.0, 1.0]:
		_put(ctx, "head", _patch(HEAD, r * 1.05, s * 0.45, s * 1.05, 1.62, 2.1, 12, 8), mask_dark) # cheek vents
		for k in 3: # vent slits
			var v := _e(HEAD, r * 1.075, s * (0.62 + 0.14 * float(k)), 1.86)
			_put(ctx, "head", _block(Vector3(0.004, 0.028, 0.004), 0.5), mag_g, Transform3D(Basis(Vector3.UP, s * (0.62 + 0.14 * float(k))), v))
		# eye slits: angry slant, cyan glow in a dark socket
		var eye := _e(HEAD, r * 1.07, s * 0.37, 1.27)
		var face := Basis(Vector3.UP, s * 0.37) * Basis(Vector3(0, 0, 1), s * 0.32)
		_put(ctx, "head", _block(Vector3(0.05, 0.02, 0.008), 0.5), mask_dark, Transform3D(face, eye - Vector3(0.0, 0.0, 0.002)))
		_put(ctx, "head", _block(Vector3(0.042, 0.011, 0.008), 0.5), cyan_g, Transform3D(face, eye + Vector3(0.0, 0.0, 0.004)))
		# magenta trim: brow line and a jaw line down the cheek
		_line(ctx, "head", [_e(HEAD, r * 1.057, s * 0.12, 1.06), _e(HEAD, r * 1.06, s * 0.5, 1.02), _e(HEAD, r * 1.06, s * 0.9, 1.1)], 0.0022, mag_g)
		_line(ctx, "head", [_e(HEAD, r * 1.056, s * 0.98, 1.35), _e(HEAD, r * 1.06, s * 0.86, 1.8), _e(HEAD, r * 1.056, s * 0.5, 2.28)], 0.0022, mag_g)
		# horns: thick at the brow, curving up and out
		var hb := _e(HEAD, r * 1.03, s * 0.72, 0.9)
		var hp := [hb, hb + Vector3(s * 0.018, 0.026, 0.004), hb + Vector3(s * 0.036, 0.056, -0.004), hb + Vector3(s * 0.04, 0.085, -0.012)]
		var rad := [0.0145, 0.0115, 0.0075, 0.0015]
		for i in 3:
			_rod(ctx, "head", hp[i], hp[i + 1], rad[i], mask, rad[i + 1], 10)
			if i > 0:
				_ball(ctx, "head", hp[i], rad[i], mask)
		_ring(ctx, "head", hb + Vector3(s * 0.006, 0.01, 0.0), Vector3(s * 0.4, 1.0, 0.0), 0.0135, 0.0018, mag_g)
		# ear plate
		var ear := HEAD + Vector3(s * 0.112, -0.012, -0.004)
		_rod(ctx, "head", ear, ear + Vector3(s * 0.016, 0.0, 0.0), 0.028, mask_dark, 0.024, 14)
		_ring(ctx, "head", ear + Vector3(s * 0.017, 0.0, 0.0), Vector3(s, 0, 0), 0.016, 0.003, cyan_g)
	_line(ctx, "head", [_e(HEAD, r * 1.07, 0.0, 0.9), _e(HEAD, r * 1.075, 0.0, 1.5)], 0.0025, mag_g) # forehead seam
	# jaw: dark plate with a row of fangs and a grille
	_put(ctx, "head", _patch(HEAD, r * 1.06, -0.62, 0.62, 2.16, 2.46, 18, 6), mask_dark)
	for i in 8:
		var t := -0.46 + 0.92 * float(i) / 7.0
		var fp := _e(HEAD, r * 1.085, t, 2.15)
		var tooth := 0.016 if (i == 1 or i == 6) else 0.011
		_put(ctx, "head", _block(Vector3(0.0075, tooth, 0.006), 0.5), _metal(Color(0.78, 0.79, 0.8), 0.3, 0.3), Transform3D(Basis(Vector3.UP, t), fp + Vector3(0.0, -tooth * 0.45, 0.0)))
	# Tattered tan scarf: thick rolled collar, a ragged bib on the chest, trailing tail over the back.
	var sc := _cloth(scarf_col, 0.22, 21.0, 0.15)
	_put(ctx, "spine2", _cowl(Vector3(0.0, 0.806, -0.004), 0.12, 0.116, 0.032, 0.35), _cloth(scarf_col, 0.0, 22.0))
	_put(ctx, "spine2", _drape(0.805, 0.63, 0.95, 0.4, Vector2(0.124, 0.118), Vector2(0.126, 0.122), -0.006, 0.0, 4.0, 0.03, 0.05, 26, 12), _cloth(scarf_col, 0.55, 23.0, 0.25))
	_put(ctx, "spine2", _drape(0.8, 0.5, 0.5, 0.35, Vector2(0.13, 0.12), Vector2(0.15, 0.14), -0.01, PI + 0.5, 3.0, 0.05, 0.0, 16, 10), sc)
	# Dark techwear jacket: hood pad, cyan lining around the open front, zip, cyan seams, magenta pocket and pocket-zip accents.
	_put(ctx, "spine2", _cowl(Vector3(0.0, 0.79, -0.03), 0.135, 0.125, 0.026, 0.1), tech)
	for s: float in [-1.0, 1.0]:
		_line(ctx, "spine2", [Vector3(s * 0.052, 0.8, 0.098), Vector3(s * 0.05, 0.7, 0.11), Vector3(s * 0.046, 0.6, 0.108), Vector3(s * 0.042, 0.53, 0.098)], 0.0034, cyan_g) # lining edge
		_line(ctx, "spine2", [Vector3(s * 0.108, 0.74, 0.088), Vector3(s * 0.086, 0.64, 0.104)], 0.0028, mag_g) # chest pocket zip
		_put(ctx, "spine2", _block(Vector3(0.03, 0.012, 0.012), 0.4), mag_g, Transform3D(Basis(Vector3(0, 0, 1), s * -0.5), Vector3(s * 0.082, 0.575, 0.108))) # hand-pocket flash
		# cyan seam down each sleeve, cargo pocket with magenta flap trim on the upper arm
		var arm := "leftarm" if s > 0.0 else "rightarm"
		_line(ctx, arm, [Vector3(s * 0.2, 0.808, -0.02), Vector3(s * 0.3, 0.806, -0.02), Vector3(s * 0.4, 0.804, -0.02)], 0.0028, cyan_g)
		_put(ctx, arm, _block(Vector3(0.07, 0.034, 0.05), 0.45), tech, Transform3D(Basis.IDENTITY, Vector3(s * 0.27, 0.816, 0.0)))
		_put(ctx, arm, _block(Vector3(0.05, 0.004, 0.012), 0.4), mag_g, Transform3D(Basis.IDENTITY, Vector3(s * 0.27, 0.835, 0.012)))
		_put(ctx, arm, _block(Vector3(0.012, 0.008, 0.026), 0.4), steel, Transform3D(Basis.IDENTITY, Vector3(s * 0.27, 0.834, -0.012)))
	_put(ctx, "hips", _block(Vector3(0.2, 0.035, 0.12), 0.45), tech, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.5, 0.0))) # ribbed jacket hem
	# Backpack straps over the shoulders with chest clips + a small slim pack with a cyan light bar.
	for s: float in [-1.0, 1.0]:
		var sp: Array = [Vector3(s * 0.085, 0.82, -0.02), Vector3(s * 0.098, 0.8, 0.066), Vector3(s * 0.092, 0.72, 0.108), Vector3(s * 0.086, 0.62, 0.104), Vector3(s * 0.08, 0.545, 0.088)]
		_line(ctx, "spine2", sp, 0.0105, strap)
		_put(ctx, "spine2", _block(Vector3(0.016, 0.022, 0.01), 0.4), steel, Transform3D(Basis.IDENTITY, Vector3(s * 0.09, 0.69, 0.112)))
		_ball(ctx, "spine2", Vector3(s * 0.09, 0.64, 0.108), 0.006, mag_g, Vector3(1, 1, 0.5)) # magenta tab
	_line(ctx, "spine2", [Vector3(0.09, 0.69, 0.112), Vector3(0.0, 0.7, 0.116), Vector3(-0.09, 0.69, 0.112)], 0.004, strap) # sternum strap
	_put(ctx, "spine2", _block(Vector3(0.15, 0.2, 0.06), 0.45), tech, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.68, -0.15)))
	_put(ctx, "spine2", _block(Vector3(0.03, 0.14, 0.01), 0.4), cyan_g, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.68, -0.183)))
	# Belt with a front cluster of D-rings and the silver carabiner clipped to the left hip.
	_belt(ctx, [[-70, 0.046, 0.052], [-40, 0.04, 0.046], [40, 0.04, 0.046], [72, 0.05, 0.06]], Color(0.09, 0.09, 0.1), Color(0.65, 0.67, 0.7))
	var cb := Vector3(0.082, 0.43, 0.112)
	_ring(ctx, "hips", cb, Vector3(0.0, 0.0, 1.0), 0.026, 0.0045, steel)
	_rod(ctx, "hips", cb + Vector3(-0.026, 0.02, 0.0), cb + Vector3(-0.026, -0.02, 0.0), 0.0045, steel, -1.0, 8) # gate side
	_ball(ctx, "hips", cb + Vector3(-0.026, 0.0, 0.0), 0.006, mag_g)
	_rod(ctx, "hips", Vector3(0.082, 0.5, 0.1), cb + Vector3(0.0, 0.024, 0.0), 0.007, strap, -1.0, 8)
	# Cargo joggers: two thigh pouches with magenta pull tabs + a cyan seam, ribbed cuffs above the sneakers.
	for s: float in [-1.0, 1.0]:
		var leg := "leftupleg" if s > 0.0 else "rightupleg"
		var pc := Vector3(s * 0.128, 0.355, 0.04)
		_put(ctx, leg, _block(Vector3(0.046, 0.085, 0.082), 0.5), tech, Transform3D(Basis.IDENTITY, pc))
		_put(ctx, leg, _block(Vector3(0.05, 0.034, 0.086), 0.5), _metal(jacket.darkened(0.1), 0.6, 0.4, 0.0, 0.2), Transform3D(Basis.IDENTITY, pc + Vector3(0.0, 0.035, 0.0)))
		_put(ctx, leg, _block(Vector3(0.006, 0.03, 0.012), 0.4), mag_g, Transform3D(Basis.IDENTITY, pc + Vector3(s * 0.025, 0.02, 0.03)))
		_ball(ctx, leg, pc + Vector3(s * 0.025, 0.0, 0.036), 0.007, steel)
		_line(ctx, leg, [Vector3(s * 0.1, 0.46, 0.065), Vector3(s * 0.112, 0.36, 0.07), Vector3(s * 0.1, 0.27, 0.06)], 0.003, cyan_g)
		_line(ctx, leg, [Vector3(s * 0.15, 0.4, 0.03), Vector3(s * 0.15, 0.3, 0.035)], 0.005, strap) # leg strap
		_ring(ctx, leg, Vector3(s * 0.09, 0.3, 0.02), Vector3(0.0, 1.0, 0.0), 0.062, 0.005, strap)
	# Fingerless gloves (wrist cuff, knuckle plate, cyan strip) and high-top sneakers (strapped collar, cyan/magenta soles).
	for s: float in [-1.0, 1.0]:
		var hand_bone := "lefthand" if s > 0.0 else "righthand"
		var hp := _bone_rest(ctx, hand_bone, Vector3(s * 0.52, 0.765, 0.0))
		var out := Vector3(s, 0.0, 0.0)
		_rod(ctx, hand_bone, hp - out * 0.045, hp + out * 0.02, 0.036, tech, 0.034, 14) # wrist cuff
		_ring(ctx, hand_bone, hp - out * 0.04, out, 0.037, 0.004, mag_g)
		_rod(ctx, hand_bone, hp + out * 0.02, hp + out * 0.085, 0.032, tech, 0.028, 14) # glove back, fingers left bare
		_put(ctx, hand_bone, _block(Vector3(0.05, 0.012, 0.046), 0.5), steel, Transform3D(Basis.IDENTITY, hp + out * 0.06 + Vector3(0.0, 0.026, 0.0)))
		_line(ctx, hand_bone, [hp + out * 0.03 + Vector3(0.0, 0.03, 0.0), hp + out * 0.085 + Vector3(0.0, 0.03, 0.0)], 0.0025, cyan_g)
		var foot_bone := "leftfoot" if s > 0.0 else "rightfoot"
		var fp := _bone_rest(ctx, foot_bone, Vector3(s * 0.09, 0.07, 0.0))
		var sole := Color(0.05, 0.05, 0.055)
		var shoe := _metal(jacket.darkened(0.2), 0.7, 0.4, 0.0, 0.15)
		_put(ctx, foot_bone, _block(Vector3(0.104, 0.034, 0.27), 0.5), _glow(sole.lightened(0.05), 0.0), Transform3D(Basis.IDENTITY, Vector3(fp.x, 0.018, fp.z + 0.05)))
		_put(ctx, foot_bone, _block(Vector3(0.108, 0.006, 0.274), 0.5), cyan_g, Transform3D(Basis.IDENTITY, Vector3(fp.x, 0.026, fp.z + 0.05))) # cyan midsole stripe
		_put(ctx, foot_bone, _block(Vector3(0.108, 0.01, 0.07), 0.5), mag_g, Transform3D(Basis.IDENTITY, Vector3(fp.x, 0.008, fp.z - 0.05))) # magenta heel
		_put(ctx, foot_bone, _block(Vector3(0.098, 0.05, 0.22), 0.6), shoe, Transform3D(Basis.IDENTITY, Vector3(fp.x, 0.062, fp.z + 0.062)))
		_rod(ctx, foot_bone, Vector3(fp.x, 0.07, fp.z - 0.002), Vector3(fp.x, 0.165, fp.z - 0.004), 0.05, shoe, 0.047, 16) # high-top collar
		_ring(ctx, foot_bone, Vector3(fp.x, 0.165, fp.z - 0.004), Vector3.UP, 0.049, 0.007, tech)
		for k in 2: # velcro straps
			var yy := 0.1 + 0.04 * float(k)
			_ring(ctx, foot_bone, Vector3(fp.x, yy, fp.z + 0.004 - 0.02 * float(k)), Vector3.UP, 0.052, 0.0045, strap)
			_put(ctx, foot_bone, _block(Vector3(0.026, 0.012, 0.006), 0.4), steel, Transform3D(Basis.IDENTITY, Vector3(fp.x + s * 0.02, yy, fp.z + 0.05 - 0.02 * float(k))))
		_ring(ctx, foot_bone, Vector3(fp.x, 0.205, fp.z - 0.004), Vector3.UP, 0.04, 0.0095, _cloth(Color(0.2, 0.2, 0.2), 0.0, 24.0)) # sock + jogger cuff

# ---------------------------------------------------------------- 5. Marine (woodland-camo trooper)

static func _camo(ctx: Dictionary, shade: float = 1.0, seed: float = 0.0, scale: float = 30.0) -> ShaderMaterial:
	var look: Dictionary = ctx["look"]
	var m := _mat(CAMO_SHADER, {"shade": shade, "seed": seed, "scale": scale})
	for k in ["camo_a", "camo_b", "camo_c", "camo_d"]:
		if look.has(k):
			m.set_shader_parameter(k, look[k])
	return m

## Flapped pouch facing `face` (unit vector), with a snap.
static func _pouch(ctx: Dictionary, bone: String, at: Vector3, face: Vector3, size: Vector3, body: Material, flap: Material, snap: Material) -> void:
	var z := face.normalized()
	var x := Vector3.UP.cross(z).normalized()
	var b := Basis(x, z.cross(x), z)
	_put(ctx, bone, _block(size, 0.42), body, Transform3D(b, at))
	_put(ctx, bone, _block(Vector3(size.x * 1.07, size.y * 0.44, size.z * 1.12), 0.5), flap, Transform3D(b, at + Vector3.UP * size.y * 0.3))
	_ball(ctx, bone, at + Vector3.UP * size.y * 0.12 + z * size.z * 0.58, 0.0042, snap)

static func _kit_marine(ctx: Dictionary) -> void:
	var cam := _camo(ctx, 1.0, 0.0)
	var cam_d := _camo(ctx, 0.72, 13.0)
	var cam_l := _camo(ctx, 1.18, 27.0)
	var olive := _col(ctx, "cloth", Color(0.21, 0.2, 0.1))
	var cyan := _col(ctx, "visor", Color(0.2, 0.9, 1.0))
	var blue := _col(ctx, "tac_led", Color(0.2, 0.75, 1.0))
	var amber := _col(ctx, "led_a", Color(1.0, 0.5, 0.08))
	var black := _metal(Color(0.05, 0.055, 0.05), 0.55, 0.4, 0.0, 0.4)
	var gun := _metal(Color(0.2, 0.21, 0.2), 0.45, 0.6)
	var web := StandardMaterial3D.new() # nylon webbing
	web.albedo_color = Color(0.2, 0.175, 0.1)
	web.roughness = 0.9
	var skin := StandardMaterial3D.new()
	skin.albedo_color = _col(ctx, "skin", Color(0.6, 0.43, 0.33))
	skin.roughness = 0.62
	var lip := StandardMaterial3D.new()
	lip.albedo_color = skin.albedo_color.darkened(0.55)
	lip.roughness = 0.7
	var r := Vector3(0.113, 0.112, 0.123)
	# Open-face combat helmet: camo dome, ear cut skirt, brim, side rails.
	_put(ctx, "head", _patch(HEAD, r * 1.045, 0.0, TAU, 0.0, 1.14, 40, 12), cam)
	_put(ctx, "head", _patch(HEAD, r * 1.045, 1.0, TAU - 1.0, 1.14, 2.02, 34, 10), cam)
	_put(ctx, "head", _patch(HEAD, r * 1.085, -1.1, 1.1, 1.0, 1.17, 26, 4), cam_d)
	_put(ctx, "head", _patch(HEAD, r * 1.06, 1.0, TAU - 1.0, 1.9, 2.06, 30, 3), cam_d) # rolled lower rim
	for s: float in [-1.0, 1.0]:
		var rail := HEAD + Vector3(s * 0.121, 0.012, 0.004)
		_put(ctx, "head", _block(Vector3(0.012, 0.022, 0.085), 0.35), black, Transform3D(Basis.IDENTITY, rail))
		for k in 3:
			_ball(ctx, "head", rail + Vector3(s * 0.006, 0.0, -0.026 + 0.026 * float(k)), 0.0035, gun)
		_put(ctx, "head", _block(Vector3(0.014, 0.05, 0.05), 0.45), cam_d, Transform3D(Basis.IDENTITY, HEAD + Vector3(s * 0.118, -0.04, -0.004))) # ear cover
	for k in 4: # shell bolts
		var a := 0.75 + 1.55 * float(k) - (0.0 if k < 2 else 0.05)
		_ball(ctx, "head", _e(HEAD, r * 1.05, a, 0.95), 0.0045, black)
	# NVG mount on the brow: shroud plate, hinge block, two screws.
	var brow := _e(HEAD, r * 1.05, 0.0, 0.78)
	var tilt := Basis(Vector3.RIGHT, -0.79)
	_put(ctx, "head", _block(Vector3(0.046, 0.04, 0.01), 0.3), black, Transform3D(tilt, brow))
	_put(ctx, "head", _block(Vector3(0.024, 0.02, 0.018), 0.35), gun, Transform3D(tilt, brow + tilt.z * 0.009 - tilt.y * 0.006))
	_put(ctx, "head", _block(Vector3(0.014, 0.008, 0.012), 0.4), black, Transform3D(tilt, brow + tilt.z * 0.02 - tilt.y * 0.006))
	for s: float in [-1.0, 1.0]:
		_ball(ctx, "head", brow + tilt.x * s * 0.017 + tilt.y * 0.013 + tilt.z * 0.005, 0.003, gun)
	# Blue tac-LED on the helmet's right side.
	var led := HEAD + Vector3(-0.128, 0.05, 0.03)
	_put(ctx, "head", _block(Vector3(0.016, 0.02, 0.03), 0.4), black, Transform3D(Basis.IDENTITY, led + Vector3(0.006, -0.012, 0.0)))
	_rod(ctx, "head", led + Vector3(0.0, 0.0, -0.02), led + Vector3(0.0, 0.0, 0.024), 0.0105, gun, 0.0115, 12)
	_ring(ctx, "head", led + Vector3(0.0, 0.0, 0.024), Vector3.BACK, 0.0105, 0.002, black)
	_ball(ctx, "head", led + Vector3(0.0, 0.0, 0.024), 0.0085, _glow(blue, 3.2), Vector3(1.0, 1.0, 0.5))
	# Goggles: black frame, cyan HUD glass, reticle over the right eye, amber read-outs on the left lens.
	_put(ctx, "head", _patch(HEAD, r * 1.055, -1.12, 1.12, 1.16, 1.68, 28, 8), black)
	_put(ctx, "head", _patch(HEAD, r * 1.07, -1.0, 1.0, 1.22, 1.62, 26, 8),
		_mat(GLASS_SHADER, {"col_a": cyan.darkened(0.35), "col_b": Color(0.01, 0.07, 0.1), "strength": 0.8 * glow_scale, "hot": Vector2(0.3, 0.3), "spot_strength": 0.35, "tint": 0.35}))
	_put(ctx, "head", _block(Vector3(0.016, 0.02, 0.012), 0.45), black, Transform3D(Basis.IDENTITY, _e(HEAD, r * 1.075, 0.0, 1.6))) # nose bridge
	var gm := _glow(cyan, 3.4)
	var eye := _e(HEAD, r * 1.082, -0.4, 1.42)
	var nrm := (eye - HEAD).normalized()
	var bx := nrm.cross(Vector3.UP).normalized()
	var by := bx.cross(nrm).normalized()
	_ring(ctx, "head", eye, nrm, 0.015, 0.0017, gm)
	_ball(ctx, "head", eye, 0.0034, gm)
	for k in 4:
		var d := bx * cos(float(k) * PI * 0.5) + by * sin(float(k) * PI * 0.5)
		_rod(ctx, "head", eye + d * 0.018, eye + d * 0.026, 0.0015, gm, -1.0, 6)
	var am := _glow(amber, 3.0)
	for k in 2:
		var at := _e(HEAD, r * 1.082, 0.5 + 0.1 * float(k), 1.36 + 0.09 * float(k))
		_put(ctx, "head", _block(Vector3(0.014 - 0.004 * float(k), 0.0035, 0.003), 0.5), am, Transform3D(Basis(Vector3.UP, 0.5), at))
	for s: float in [-1.0, 1.0]: # goggle strap back to the rails
		_line(ctx, "head", [_e(HEAD, r * 1.06, s * 1.12, 1.42), _e(HEAD, r * 1.075, s * 1.5, 1.4)], 0.008, web)
	# Bare lower face, cheek guards, chin guard with strap.
	_put(ctx, "head", _patch(HEAD, r * 1.0, -0.8, 0.8, 1.62, 2.36, 22, 12), skin)
	_ball(ctx, "head", _e(HEAD, r * 1.005, 0.0, 1.76), 0.0125, skin, Vector3(0.85, 1.25, 1.0))
	_put(ctx, "head", _block(Vector3(0.034, 0.0045, 0.006), 0.5), lip, Transform3D(Basis(Vector3.RIGHT, 0.25), _e(HEAD, r * 1.004, 0.0, 2.02)))
	for s: float in [-1.0, 1.0]:
		var t0 := 0.56 if s > 0.0 else -1.02
		_put(ctx, "head", _patch(HEAD, r * 1.05, t0, t0 + 0.46, 1.66, 2.26, 8, 10), cam)
		_line(ctx, "head", [_e(HEAD, r * 1.07, s * 0.98, 1.9), _e(HEAD, r * 1.06, s * 0.62, 2.3)], 0.0055, web)
	_put(ctx, "head", _patch(HEAD, r * 1.07, -0.6, 0.6, 2.16, 2.52, 18, 6), cam_d)
	_put(ctx, "head", _block(Vector3(0.034, 0.016, 0.012), 0.4), black, Transform3D(Basis(Vector3.RIGHT, 0.75), _e(HEAD, r * 1.085, 0.0, 2.3)))
	# Olive scarf: rolled around the neck, torn point down the chest, short fall over the shoulders.
	_put(ctx, "spine2", _cowl(Vector3(0.0, 0.79, -0.008), 0.112, 0.104, 0.021, 0.35), _cloth(olive, 0.0, 21.0))
	_put(ctx, "spine2", _drape(0.8, 0.672, 1.15, 0.45, Vector2(0.118, 0.112), Vector2(0.122, 0.128), -0.006, 0.0, 4.0, 0.04, 0.05, 30, 12), _cloth(olive, 0.5, 22.0, 0.3))
	_put(ctx, "spine2", _drape(0.802, 0.745, 1.5, 1.3, Vector2(0.118, 0.108), Vector2(0.14, 0.128), -0.012, PI, 6.0, 0.05, 0.0, 30, 8), _cloth(olive, 0.4, 23.0))
	# Chest rig: carrier panel, shoulder straps, three magazine pouches, admin pouch, buckle, cross strap.
	_put(ctx, "spine2", _patch(Vector3(0.0, 0.69, -0.004), Vector3(0.137, 0.125, 0.124), -1.0, 1.0, 0.72, 2.25, 24, 14), cam)
	for s: float in [-1.0, 1.0]:
		_line(ctx, "spine2", [Vector3(s * 0.068, 0.806, -0.02), Vector3(s * 0.074, 0.8, 0.05), Vector3(s * 0.076, 0.765, 0.098), Vector3(s * 0.072, 0.72, 0.117)], 0.0115, web)
	for k in 3:
		var px := -0.064 + 0.064 * float(k)
		_pouch(ctx, "spine2", Vector3(px, 0.618, 0.119 - absf(px) * 0.16), Vector3(px * 2.4, 0.0, 1.0), Vector3(0.052, 0.078, 0.03) * pouch_scale, cam_l, cam_d, gun)
	_pouch(ctx, "spine2", Vector3(0.058, 0.7, 0.121), Vector3(0.14, 0.0, 1.0), Vector3(0.062, 0.046, 0.022) * pouch_scale, cam_d, cam, gun)
	_put(ctx, "spine2", _block(Vector3(0.032, 0.02, 0.012), 0.35), black, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.668, 0.128)))
	_line(ctx, "spine2", [Vector3(-0.108, 0.79, 0.055), Vector3(-0.05, 0.735, 0.118), Vector3(0.02, 0.672, 0.131), Vector3(0.1, 0.59, 0.105)], 0.0075, web)
	# Chest grenade (right side): ribbed body, fuze, safety lever, pull ring.
	var gp := Vector3(-0.052, 0.698, 0.134)
	var gr := _metal(Color(0.16, 0.19, 0.1), 0.6, 0.6, 0.0, 0.5)
	_ball(ctx, "spine2", gp, 0.02, gr, Vector3(1.0, 1.22, 1.0))
	for k in 3:
		_ring(ctx, "spine2", gp + Vector3(0.0, -0.011 + 0.011 * float(k), 0.0), Vector3.UP, 0.0195 - 0.002 * absf(float(k) - 1.0), 0.0022, gr)
	_rod(ctx, "spine2", gp + Vector3(0.0, 0.02, 0.0), gp + Vector3(0.0, 0.036, 0.0), 0.0075, gun, 0.006, 10)
	_put(ctx, "spine2", _block(Vector3(0.007, 0.04, 0.004), 0.4), gun, Transform3D(Basis(Vector3.RIGHT, 0.22), gp + Vector3(0.0, 0.012, 0.019)))
	_ring(ctx, "spine2", gp + Vector3(-0.013, 0.033, 0.002), Vector3.BACK, 0.0075, 0.0012, gun)
	# Shoulder comms radio (left strap): body, antenna, green screen, keypad; amber status lights on both straps.
	var rp := Vector3(0.076, 0.752, 0.116)
	var rb := Basis(Vector3.RIGHT, -0.38)
	_put(ctx, "spine2", _block(Vector3(0.032, 0.064, 0.022), 0.32), black, Transform3D(rb, rp))
	_rod(ctx, "spine2", rp + rb.y * 0.03 + rb.x * 0.009, rp + rb.y * 0.1 + rb.x * 0.009, 0.0028, black, 0.0016, 6)
	_rod(ctx, "spine2", rp + rb.y * 0.03 - rb.x * 0.008, rp + rb.y * 0.04 - rb.x * 0.008, 0.005, gun, 0.004, 8)
	_put(ctx, "spine2", _block(Vector3(0.02, 0.014, 0.003), 0.4), _glow(Color(0.35, 1.0, 0.45), 1.6), Transform3D(rb, rp + rb.y * 0.014 + rb.z * 0.0115))
	for k in 6:
		_ball(ctx, "spine2", rp + rb.x * (-0.007 + 0.007 * float(k % 3)) - rb.y * (0.006 + 0.009 * float(k / 3)) + rb.z * 0.0115, 0.0022, gun)
	_put(ctx, "spine2", _block(Vector3(0.016, 0.007, 0.005), 0.5), am, Transform3D(Basis(Vector3.RIGHT, -0.4), Vector3(-0.076, 0.758, 0.111)))
	_put(ctx, "spine2", _block(Vector3(0.014, 0.006, 0.005), 0.5), am, Transform3D(Basis.IDENTITY, Vector3(0.094, 0.69, 0.112)))
	# Pauldrons: two overlapping camo plates and an arm strap each.
	for s: float in [-1.0, 1.0]:
		var bone := "leftarm" if s > 0.0 else "rightarm"
		var pc := Vector3(s * 0.152, 0.782, -0.016)
		_put(ctx, bone, _patch(pc, Vector3(0.084, 0.064, 0.08), 0.0, TAU, 0.0, 1.42, 24, 9), cam)
		_put(ctx, bone, _patch(pc + Vector3(s * 0.04, -0.03, 0.0), Vector3(0.066, 0.056, 0.07), 0.0, TAU, 0.3, 1.52, 22, 8), cam_d)
		_put(ctx, bone, _patch(pc, Vector3(0.087, 0.066, 0.083), 0.0, TAU, 1.32, 1.46, 24, 2), cam_l) # raised edge
		_ring(ctx, bone, Vector3(s * 0.225, 0.765, -0.018), Vector3.RIGHT, 0.047, 0.0055, web)
	# Gauntlets: forearm shell, back plate with amber lights, wrist cuff.
	for s: float in [-1.0, 1.0]:
		var bone := "leftforearm" if s > 0.0 else "rightforearm"
		var ax := Vector3(s, 0.0, 0.0)
		var fo := Vector3(s * 0.3, 0.768, -0.017)
		_put(ctx, bone, _lathe(PackedVector2Array([Vector2(0.043, 0.0), Vector2(0.05, 0.006), Vector2(0.049, 0.05), Vector2(0.044, 0.1), Vector2(0.039, 0.106)]), 20), cam, Transform3D(_basis_y(ax), fo))
		_put(ctx, bone, _block(Vector3(0.082, 0.016, 0.05), 0.4), cam_d, Transform3D(Basis.IDENTITY, fo + Vector3(s * 0.05, 0.046, 0.0)))
		for k in 2:
			_put(ctx, bone, _block(Vector3(0.018, 0.005, 0.009), 0.5), am, Transform3D(Basis.IDENTITY, fo + Vector3(s * (0.036 + 0.03 * float(k)), 0.055, 0.008)))
		_ring(ctx, bone, fo + ax * 0.112, ax, 0.04, 0.006, black)
		_ring(ctx, bone, fo + ax * 0.03, ax, 0.05, 0.004, web)
	# Knee pads and shin greaves with straps.
	for s: float in [-1.0, 1.0]:
		var bone := "leftleg" if s > 0.0 else "rightleg"
		var lx := s * 0.1075
		var kc := Vector3(lx, 0.286, 0.012)
		_put(ctx, bone, _patch(kc, Vector3(0.062, 0.066, 0.068), -1.05, 1.05, 0.55, 2.45, 18, 12), cam_d)
		_put(ctx, bone, _patch(kc, Vector3(0.067, 0.07, 0.074), -0.55, 0.55, 1.05, 2.0, 10, 8), cam_l)
		_ring(ctx, bone, Vector3(lx, 0.262, 0.0), Vector3.UP, 0.052, 0.0055, web)
		_put(ctx, bone, _patch(Vector3(lx, 0.172, 0.004), Vector3(0.054, 0.098, 0.062), -1.3, 1.3, 0.5, 2.7, 20, 14), cam)
		_put(ctx, bone, _patch(Vector3(lx, 0.172, 0.004), Vector3(0.057, 0.1, 0.066), -0.3, 0.3, 0.6, 2.6, 6, 12), cam_d) # centre ridge
		for y: float in [0.215, 0.135]:
			_ring(ctx, bone, Vector3(lx, y, 0.0), Vector3.UP, 0.047, 0.0045, web)
	# Drop-leg pouch (left thigh) and holster (right thigh).
	_pouch(ctx, "leftupleg", Vector3(0.176, 0.385, 0.004), Vector3(1.0, 0.0, 0.1), Vector3(0.056, 0.074, 0.03) * pouch_scale, cam_l, cam_d, gun)
	_put(ctx, "rightupleg", _block(Vector3(0.05, 0.1, 0.03), 0.4), black, Transform3D(Basis(Vector3.UP, -PI * 0.5) * Basis(Vector3.RIGHT, 0.12), Vector3(-0.178, 0.378, 0.004)))
	_put(ctx, "rightupleg", _block(Vector3(0.03, 0.04, 0.022), 0.4), gun, Transform3D(Basis(Vector3.UP, -PI * 0.5) * Basis(Vector3.RIGHT, -0.3), Vector3(-0.182, 0.44, -0.004))) # pistol grip
	for s: float in [-1.0, 1.0]:
		var bone := "leftupleg" if s > 0.0 else "rightupleg"
		for y: float in [0.41, 0.355]:
			_ring(ctx, bone, Vector3(s * 0.107, y, 0.0), Vector3.UP, 0.06, 0.0055, web)
	_belt(ctx, [[-64, 0.05, 0.056], [-36, 0.044, 0.05], [-15, 0.036, 0.044], [15, 0.036, 0.044], [36, 0.044, 0.05], [64, 0.05, 0.056]], Color(0.22, 0.2, 0.11), Color(0.28, 0.29, 0.28))
