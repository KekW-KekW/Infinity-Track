extends RefCounted
## HP Stim-Pack injector model, built from code (no asset file): glowing green vial with a medical cross and rising bubbles,
## pressure gauge, brass knob and canister, hazard band, "HP//DOSE" readout, spring plunger, pistol grip and a caged needle.
##   const StimPackModel := preload("res://scripts/stim_pack_model.gd")
##   var injector := StimPackModel.build()      # Node3D, needle down (-Y), grip toward +X, gauge facing +Z, about 0.63 m tall
## build(glow, true) draws the injector after see-through effects (the pickup's sky beam), so the beam's glare cannot
## wash the vial out: its materials move to the transparent pass with a depth pre-pass and a higher render priority.
## Meshes, materials and shaders are cached, so every dropped Stim-Pack shares them.

const FONT_PATH := "res://fonts/frosty_ui.tres"
## Liquid / glow colours (the vial in the reference art).
## They follow StimPacks.stim_color (health_hud.gd export stim_color).
const StimPacksState := preload("res://scripts/stim_packs.gd")
const HEIGHT := 0.63
## Render priority used when the injector is drawn over see-through effects (the sky beam's materials sit at 0).
const OVER_PRIORITY := 4

static var _meshes: Dictionary = {}
static var _mats: Dictionary = {}
static var _shaders: Dictionary = {}
static var _wear_tex: ImageTexture
static var _font: Font
static var _font_checked := false

const LIQUID_SHADER := """shader_type spatial;
render_mode unshaded, cull_back/*RM*/;
uniform vec4 deep : source_color = vec4(0.02, 0.5, 0.1, 1.0);
uniform vec4 bright : source_color = vec4(0.3, 1.0, 0.22, 1.0);
uniform float energy = 1.7;
uniform float half_height = 0.062;
uniform float cross_y = 0.0;
uniform float cross_len = 0.026;
uniform float cross_width = 0.0085;
varying vec3 lp;
varying vec3 ln;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}
void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float h = clamp(lp.y / half_height * 0.5 + 0.5, 0.0, 1.0);
	vec3 col = mix(deep.rgb, bright.rgb, pow(facing, 1.3) * 0.85 + 0.12);
	col *= mix(0.7, 1.12, h);
	// Slow swirl so the fluid never looks flat.
	float ang = atan(lp.x, lp.z) / TAU + 0.5;
	col *= 0.92 + 0.08 * sin(ang * TAU * 2.0 + lp.y * 60.0 + TIME * 1.4);
	// Bubbles rising through the dose.
	vec2 g = vec2(ang * 10.0, lp.y / half_height * 4.5 - TIME * 0.8);
	vec2 cell = floor(g);
	vec2 f = fract(g) - 0.5;
	vec2 off = vec2(hash(cell + 3.1) - 0.5, hash(cell + 7.7) - 0.5) * 0.5;
	float rad = mix(0.07, 0.19, hash(cell + 1.3));
	float d = length(f - off);
	float bub = smoothstep(rad, rad * 0.72, d) * step(0.5, hash(cell));
	float bub_core = smoothstep(rad * 0.55, 0.0, d) * step(0.5, hash(cell));
	col += (bub * 0.4 - bub_core * 0.18) * vec3(0.75, 1.0, 0.7);
	// Medical cross, front and back.
	float front = smoothstep(0.5, 0.78, abs(ln.z));
	vec2 c = vec2(lp.x, lp.y - cross_y);
	float arm = max(step(abs(c.x), cross_width) * step(abs(c.y), cross_len), step(abs(c.y), cross_width) * step(abs(c.x), cross_len));
	float halo = max(smoothstep(cross_width * 2.6, cross_width, abs(c.x)) * step(abs(c.y), cross_len * 1.15), smoothstep(cross_width * 2.6, cross_width, abs(c.y)) * step(abs(c.x), cross_len * 1.15));
	col = mix(col, bright.rgb * 1.25, halo * front * 0.45);
	col = mix(col, vec3(0.9, 1.0, 0.86) * 1.35, arm * front);
	// Bright meniscus on top of the dose.
	col = mix(col, bright.rgb * 1.3, step(0.9, ln.y) * 0.7);
	ALBEDO = col * energy;
	/*ALPHA*/
}
"""

const DIAL_SHADER := """shader_type spatial;
render_mode unshaded, cull_back/*RM*/;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float r = length(p);
	if (r > 1.0) { discard; }
	vec3 face = mix(vec3(0.8, 1.0, 0.82), vec3(0.3, 0.78, 0.45), smoothstep(0.0, 1.0, r));
	float a = atan(p.y, p.x);
	// Scale: ticks over the upper 3/4 of the dial, red zone at the high end.
	float sweep = step(-0.7, sin(a));
	float ticks = step(0.66, r) * step(r, 0.9) * step(0.78, fract(a / TAU * 24.0 + 0.11)) * sweep;
	float major = step(0.56, r) * step(r, 0.9) * step(0.9, fract(a / TAU * 6.0 + 0.03)) * sweep;
	face = mix(face, vec3(0.03, 0.14, 0.07), max(ticks, major));
	float red = step(0.72, r) * step(r, 0.9) * step(a, 0.75) * step(-0.2, a);
	face = mix(face, vec3(1.0, 0.22, 0.12), red * 0.85);
	// Needle sits in the green and twitches with the pressure.
	float na = 2.05 + 0.22 * sin(TIME * 2.1) + 0.06 * sin(TIME * 13.0);
	vec2 dir = vec2(cos(na), sin(na));
	float along = dot(p, dir);
	float perp = abs(p.x * dir.y - p.y * dir.x);
	float needle = step(-0.18, along) * step(along, 0.74) * step(perp, 0.05 * (1.0 - along * 0.6));
	face = mix(face, vec3(0.03, 0.07, 0.05), needle);
	face = mix(face, vec3(0.75, 0.55, 0.2), step(r, 0.12));
	face *= 1.0 - 0.45 * smoothstep(0.82, 1.0, r);
	ALBEDO = face * 1.25;
	/*ALPHA*/
}
"""

const SCREEN_SHADER := """shader_type spatial;
render_mode unshaded, cull_back/*RM*/;
void fragment() {
	// Heartbeat trace running along the long (V) axis of the little readout.
	float t = fract(UV.y * 1.6 - TIME * 0.55);
	float beat = exp(-pow((t - 0.5) * 26.0, 2.0)) * 0.34 - exp(-pow((t - 0.585) * 34.0, 2.0)) * 0.2 + exp(-pow((t - 0.3) * 18.0, 2.0)) * 0.07;
	float line = smoothstep(0.11, 0.02, abs(UV.x - 0.5 - beat));
	vec2 e = abs(UV - 0.5) * 2.0;
	float bezel = smoothstep(0.86, 0.97, max(e.x, e.y));
	float scan = 0.88 + 0.12 * sin(UV.y * 90.0);
	vec3 col = vec3(0.01, 0.07, 0.035) + vec3(0.25, 1.0, 0.45) * line * 1.6;
	ALBEDO = mix(col * scan, vec3(0.0, 0.02, 0.01), bezel);
	/*ALPHA*/
}
"""

const HAZARD_SHADER := """shader_type spatial;
render_mode cull_back/*RM*/;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float ang = atan(lp.x, lp.z) / TAU;
	float stripe = step(0.5, fract(ang * 14.0 + lp.y * 46.0));
	vec3 col = mix(vec3(0.05, 0.05, 0.05), vec3(0.95, 0.72, 0.08), stripe);
	// Chipped paint.
	float chip = step(0.86, fract(sin(dot(floor(vec2(ang * 60.0, lp.y * 300.0)), vec2(12.9898, 78.233))) * 43758.5453));
	col = mix(col, vec3(0.3, 0.31, 0.32), chip * 0.8);
	ALBEDO = col;
	ROUGHNESS = 0.62;
	METALLIC = 0.25;
	EMISSION = col * 0.22;
	/*ALPHA*/
}
"""

## Builds one injector. `glow` scales the vial / readout brightness. `over_effects` draws it on top of see-through
## effects such as the pickup's sky beam (see the header).
static func build(glow: float = 1.0, over_effects: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = "StimPackModel"
	var gun := _metal_mat("gunmetal", over_effects)
	var dark := _metal_mat("dark", over_effects)
	var steel := _metal_mat("steel", over_effects)
	var brass := _metal_mat("brass", over_effects)
	var rubber := _metal_mat("rubber", over_effects)

	# ---- needle and its cage
	_cyl(root, 0.0016, 0.0036, 0.085, Vector3(0.0, -0.2575, 0.0), steel, 8)
	_cyl(root, 0.034, 0.015, 0.035, Vector3(0.0, -0.1975, 0.0), steel, 20)
	_torus(root, 0.009, 0.0135, Vector3(0.0, -0.262, 0.0), dark)
	for i in 4:
		var a := TAU * float(i) / 4.0 + PI * 0.25
		var prong := _box(root, Vector3(0.006, 0.072, 0.007), Vector3(cos(a) * 0.0205, -0.2285, sin(a) * 0.0205), dark)
		# Lean each prong in toward the needle tip.
		prong.transform.basis = Basis(Vector3.UP, -a) * Basis(Vector3(0.0, 0.0, 1.0), -0.255)
	# Knurled collar.
	_cyl(root, 0.044, 0.044, 0.032, Vector3(0.0, -0.164, 0.0), dark, 24)
	for i in 14:
		var a2 := TAU * float(i) / 14.0
		var ridge := _box(root, Vector3(0.007, 0.027, 0.006), Vector3(cos(a2) * 0.0455, -0.164, sin(a2) * 0.0455), steel)
		ridge.rotation.y = -a2 + PI * 0.5
	# ---- lower cap, brass band
	_cyl(root, 0.062, 0.056, 0.05, Vector3(0.0, -0.123, 0.0), gun, 24)
	_torus(root, 0.057, 0.066, Vector3(0.0, -0.1, 0.0), brass)
	_torus(root, 0.052, 0.059, Vector3(0.0, -0.146, 0.0), steel)

	# ---- vial: glowing dose, piston, glass
	var liquid := _cyl(root, 0.0455, 0.0455, 0.124, Vector3(0.0, -0.034, 0.0), null, 28)
	var liquid_key := "liquid:%.2f:%s" % [glow, over_effects]
	if not _mats.has(liquid_key):
		var lm := ShaderMaterial.new()
		lm.shader = _shader("liquid", LIQUID_SHADER, over_effects)
		lm.render_priority = OVER_PRIORITY if over_effects else 0
		lm.set_shader_parameter(&"deep", StimPacksState.stim_color_deep())
		lm.set_shader_parameter(&"bright", StimPacksState.stim_color)
		lm.set_shader_parameter(&"energy", 1.7 * glow)
		lm.set_shader_parameter(&"half_height", 0.062)
		_mats[liquid_key] = lm
	liquid.material_override = _mats[liquid_key]
	_cyl(root, 0.044, 0.044, 0.012, Vector3(0.0, 0.035, 0.0), dark, 24) # piston on top of the dose
	_cyl(root, 0.006, 0.006, 0.034, Vector3(0.0, 0.058, 0.0), steel, 10)
	var glass := _cyl(root, 0.052, 0.052, 0.17, Vector3(0.0, -0.013, 0.0), _glass_mat(over_effects), 28)
	glass.sorting_offset = 1.0

	# ---- side spine with the HP//DOSE readout and heartbeat screen (grip side)
	_box(root, Vector3(0.03, 0.214, 0.03), Vector3(0.068, -0.014, 0.0), gun)
	_box(root, Vector3(0.012, 0.19, 0.036), Vector3(0.086, -0.014, 0.0), dark)
	for i in 5:
		_box(root, Vector3(0.006, 0.012, 0.04), Vector3(0.093, -0.085 + float(i) * 0.024, 0.0), steel) # grip teeth down the spine
	for side in [1.0, -1.0]:
		var scr := _quad(root, Vector2(0.021, 0.056), Vector3(0.068, -0.062, 0.0156 * side), _shader_mat("screen", SCREEN_SHADER, over_effects))
		var lab := Label3D.new()
		lab.text = "HP//DOSE"
		lab.font = _get_font()
		lab.font_size = 40
		lab.pixel_size = 0.00042
		lab.outline_size = 6
		var lab_c: Color = StimPacksState.stim_color.lerp(Color.WHITE, 0.15)
		lab.modulate = Color(lab_c.r * glow, lab_c.g * glow, lab_c.b * glow)
		lab.outline_modulate = StimPacksState.stim_color.darkened(0.92)
		lab.shaded = false
		lab.double_sided = false
		lab.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		lab.render_priority = OVER_PRIORITY + 1 if over_effects else 0
		lab.outline_render_priority = OVER_PRIORITY if over_effects else -1
		lab.position = Vector3(0.068, 0.026, 0.0158 * side)
		lab.rotation = Vector3(0.0, 0.0 if side > 0.0 else PI, PI * 0.5) # reads bottom-to-top on both faces
		root.add_child(lab)
		if side < 0.0:
			scr.rotation.y = PI

	# ---- upper collar with bolts, hazard band
	_cyl(root, 0.062, 0.062, 0.028, Vector3(0.0, 0.086, 0.0), steel, 24)
	for i in 8:
		var a3 := TAU * float(i) / 8.0 + 0.2
		var bolt := _cyl(root, 0.006, 0.006, 0.008, Vector3(cos(a3) * 0.063, 0.086, sin(a3) * 0.063), dark, 6)
		bolt.rotation = Vector3(0.0, -a3, PI * 0.5)
	_cyl(root, 0.0605, 0.0605, 0.024, Vector3(0.0, 0.112, 0.0), _shader_mat("hazard", HAZARD_SHADER, over_effects), 28)

	# ---- main housing
	_cyl(root, 0.064, 0.064, 0.11, Vector3(0.0, 0.179, 0.0), gun, 8)
	_cyl(root, 0.067, 0.067, 0.012, Vector3(0.0, 0.13, 0.0), dark, 8)
	_cyl(root, 0.067, 0.067, 0.012, Vector3(0.0, 0.228, 0.0), dark, 8)
	for sz in [1.0, -1.0]: # riveted side plates
		_box(root, Vector3(0.07, 0.07, 0.008), Vector3(0.012, 0.179, 0.06 * sz), steel)
		for bx in [-0.014, 0.038]:
			for by in [0.153, 0.205]:
				var rivet := _cyl(root, 0.005, 0.005, 0.006, Vector3(bx, by, 0.065 * sz), dark, 6)
				rivet.rotation.x = PI * 0.5
	_cyl(root, 0.05, 0.056, 0.02, Vector3(0.0, 0.244, 0.0), gun, 20)
	_torus(root, 0.045, 0.053, Vector3(0.0, 0.254, 0.0), brass)

	# ---- spring plunger
	_cyl(root, 0.008, 0.008, 0.064, Vector3(0.0, 0.286, 0.0), steel, 10)
	for i in 6:
		var coil := _torus(root, 0.0185, 0.0255, Vector3(0.0, 0.2615 + float(i) * 0.0088, 0.0), steel)
		coil.rotation = Vector3(0.13 if i % 2 == 0 else -0.13, float(i) * 0.9, 0.0)
	_cyl(root, 0.046, 0.046, 0.011, Vector3(0.0, 0.3185, 0.0), gun, 24)
	_torus(root, 0.04, 0.048, Vector3(0.0, 0.3185, 0.0), dark)
	_cyl(root, 0.018, 0.024, 0.008, Vector3(0.0, 0.327, 0.0), steel, 16)

	# ---- pressure gauge (faces +Z), on a stub pipe
	var gauge_at := Vector3(-0.078, 0.188, 0.022)
	var pipe := _cyl(root, 0.012, 0.012, 0.04, Vector3(-0.058, 0.188, 0.012), brass, 10)
	pipe.rotation.z = PI * 0.5
	var drum := _cyl(root, 0.041, 0.041, 0.03, gauge_at, steel, 28)
	drum.rotation.x = PI * 0.5
	var bezel := _torus(root, 0.033, 0.043, gauge_at + Vector3(0.0, 0.0, 0.0155), dark)
	bezel.rotation.x = PI * 0.5
	_quad(root, Vector2(0.07, 0.07), gauge_at + Vector3(0.0, 0.0, 0.0156), _shader_mat("dial", DIAL_SHADER, over_effects))
	var back := _cyl(root, 0.03, 0.036, 0.008, gauge_at + Vector3(0.0, 0.0, -0.018), dark, 16)
	back.rotation.x = PI * 0.5
	_cyl(root, 0.007, 0.007, 0.012, gauge_at + Vector3(0.0, 0.045, 0.0), brass, 8) # bleed nipple

	# ---- brass adjuster knob (left, under the gauge)
	var knob := _cyl(root, 0.021, 0.021, 0.02, Vector3(-0.072, 0.108, 0.0), brass, 16)
	knob.rotation.z = PI * 0.5
	var knob_slot := _box(root, Vector3(0.004, 0.036, 0.006), Vector3(-0.0825, 0.108, 0.0), dark)
	knob_slot.rotation.x = 0.6

	# ---- brass pressure canister and its feed line (front right)
	_cyl(root, 0.0135, 0.0135, 0.058, Vector3(0.034, 0.176, 0.071), brass, 14)
	_cyl(root, 0.0155, 0.0155, 0.008, Vector3(0.034, 0.207, 0.071), steel, 14)
	_cyl(root, 0.0155, 0.0155, 0.008, Vector3(0.034, 0.145, 0.071), steel, 14)
	_cyl(root, 0.0038, 0.0038, 0.05, Vector3(0.034, 0.118, 0.068), dark, 6)
	var feed := _cyl(root, 0.0038, 0.0038, 0.03, Vector3(0.034, 0.218, 0.06), dark, 6)
	feed.rotation.x = 0.9
	# Hose loop at the foot of the vial.
	var hose := _torus(root, 0.024, 0.032, Vector3(0.07, -0.138, 0.0), rubber)
	hose.rotation.x = PI * 0.5

	# ---- pistol grip (toward +X, raked back toward the plunger), trigger and guard
	_box(root, Vector3(0.06, 0.066, 0.05), Vector3(0.082, 0.186, 0.0), gun)
	var grip_pivot := Node3D.new()
	grip_pivot.position = Vector3(0.1, 0.196, 0.0)
	grip_pivot.rotation.z = -PI * 0.5 + 0.3
	root.add_child(grip_pivot)
	var grip := _capsule(grip_pivot, 0.031, 0.19, Vector3(0.0, 0.092, 0.0), rubber)
	grip.scale = Vector3(1.0, 1.0, 0.74)
	for i in 6:
		var rib := _cyl(grip_pivot, 0.0335, 0.0335, 0.007, Vector3(0.0, 0.05 + float(i) * 0.021, 0.0), dark, 16)
		rib.scale = Vector3(1.0, 1.0, 0.76)
	var butt := _cyl(grip_pivot, 0.03, 0.033, 0.014, Vector3(0.0, 0.186, 0.0), steel, 16)
	butt.scale = Vector3(1.0, 1.0, 0.76)
	var guard := _torus(root, 0.03, 0.037, Vector3(0.118, 0.143, 0.0), steel)
	guard.rotation.x = PI * 0.5
	var trigger := _box(root, Vector3(0.008, 0.034, 0.013), Vector3(0.112, 0.148, 0.0), brass)
	trigger.rotation.z = 0.3
	return root

# ---------------------------------------------------------------- parts

static func _add(parent: Node, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	if mat != null:
		mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _cyl(parent: Node, r_top: float, r_bottom: float, h: float, pos: Vector3, mat: Material, segments: int = 16) -> MeshInstance3D:
	var key := "c:%.4f:%.4f:%.4f:%d" % [r_top, r_bottom, h, segments]
	if not _meshes.has(key):
		var m := CylinderMesh.new()
		m.top_radius = r_top
		m.bottom_radius = r_bottom
		m.height = h
		m.radial_segments = segments
		m.rings = 1
		_meshes[key] = m
	return _add(parent, _meshes[key], pos, mat)

static func _box(parent: Node, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var key := "b:%.4f:%.4f:%.4f" % [size.x, size.y, size.z]
	if not _meshes.has(key):
		var m := BoxMesh.new()
		m.size = size
		_meshes[key] = m
	return _add(parent, _meshes[key], pos, mat)

static func _torus(parent: Node, inner: float, outer: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var key := "t:%.4f:%.4f" % [inner, outer]
	if not _meshes.has(key):
		var m := TorusMesh.new()
		m.inner_radius = inner
		m.outer_radius = outer
		m.rings = 28
		m.ring_segments = 10
		_meshes[key] = m
	return _add(parent, _meshes[key], pos, mat)

static func _capsule(parent: Node, radius: float, height: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var key := "k:%.4f:%.4f" % [radius, height]
	if not _meshes.has(key):
		var m := CapsuleMesh.new()
		m.radius = radius
		m.height = height
		m.radial_segments = 20
		m.rings = 6
		_meshes[key] = m
	return _add(parent, _meshes[key], pos, mat)

static func _quad(parent: Node, size: Vector2, pos: Vector3, mat: Material) -> MeshInstance3D:
	var key := "q:%.4f:%.4f" % [size.x, size.y]
	if not _meshes.has(key):
		var m := QuadMesh.new()
		m.size = size
		_meshes[key] = m
	return _add(parent, _meshes[key], pos, mat)

# ---------------------------------------------------------------- materials

static func _shader(key: String, code: String, over_effects: bool = false) -> Shader:
	key = "%s:%s" % [key, over_effects]
	if not _shaders.has(key):
		var sh := Shader.new()
		# The shaders carry two markers: extra render modes, and an alpha write that moves them to the transparent pass.
		sh.code = code.replace("/*RM*/", ", depth_prepass_alpha" if over_effects else "").replace("/*ALPHA*/", "ALPHA = 1.0;" if over_effects else "")
		_shaders[key] = sh
	return _shaders[key]

static func _shader_mat(key: String, code: String, over_effects: bool = false) -> ShaderMaterial:
	var mat_key := "%s:%s" % [key, over_effects]
	if not _mats.has(mat_key):
		var m := ShaderMaterial.new()
		m.shader = _shader(key, code, over_effects)
		m.render_priority = OVER_PRIORITY if over_effects else 0
		_mats[mat_key] = m
	return _mats[mat_key]

## Scuffed, rust-flecked surface shared by the metal parts (built once, synchronously, so it never pops in late).
static func _wear() -> ImageTexture:
	if _wear_tex != null:
		return _wear_tex
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 960942
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.6
	var src := noise.get_seamless_image(96, 96)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.62, 0.3, 0.12)) # rust in the deepest pits
	ramp.add_point(0.26, Color(0.6, 0.44, 0.33))
	ramp.add_point(0.4, Color(0.6, 0.6, 0.6))
	ramp.add_point(0.78, Color(0.86, 0.86, 0.86))
	ramp.set_color(ramp.get_point_count() - 1, Color(1.0, 1.0, 1.0)) # polished edges
	var img := Image.create(96, 96, true, Image.FORMAT_RGB8)
	for y in 96:
		for x in 96:
			img.set_pixel(x, y, ramp.sample(src.get_pixel(x, y).r))
	img.generate_mipmaps()
	_wear_tex = ImageTexture.create_from_image(img)
	return _wear_tex

## Layered PBR metal / rubber: base colour x wear map, roughness from the same map, and a faint self-glow so the
## injector still reads in unlit cars (a drop can land anywhere).
static func _metal_mat(kind: String, over_effects: bool = false) -> StandardMaterial3D:
	var mat_key := "%s:%s" % [kind, over_effects]
	if _mats.has(mat_key):
		return _mats[mat_key]
	var m := StandardMaterial3D.new()
	var base := Color(0.27, 0.29, 0.31)
	var glow := 0.3
	m.metallic = 0.82
	m.roughness = 0.5
	if over_effects:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		m.render_priority = OVER_PRIORITY
	match kind:
		"dark":
			base = Color(0.13, 0.14, 0.155)
			m.metallic = 0.7
			m.roughness = 0.58
		"steel":
			base = Color(0.6, 0.63, 0.66)
			m.metallic = 0.9
			m.roughness = 0.34
			glow = 0.22
		"brass":
			base = Color(0.86, 0.6, 0.22)
			m.metallic = 0.9
			m.roughness = 0.36
			glow = 0.26
		"rubber":
			base = Color(0.11, 0.085, 0.065)
			m.metallic = 0.0
			m.roughness = 0.88
	m.albedo_color = base
	m.albedo_texture = _wear()
	m.roughness_texture = _wear()
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(7.0, 7.0, 7.0)
	m.metallic_specular = 0.6
	m.emission_enabled = true
	m.emission = base
	m.emission_energy_multiplier = glow
	m.emission_texture = _wear()
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.4
	_mats[mat_key] = m
	return m

static func _glass_mat(over_effects: bool = false) -> StandardMaterial3D:
	var mat_key := "glass:%s" % over_effects
	if _mats.has(mat_key):
		return _mats[mat_key]
	var m := StandardMaterial3D.new()
	m.render_priority = OVER_PRIORITY + 1 if over_effects else 0
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var tint_c: Color = StimPacksState.stim_color.lerp(Color.WHITE, 0.7)
	m.albedo_color = Color(tint_c.r, tint_c.g, tint_c.b, 0.16)
	m.roughness = 0.04
	m.metallic = 0.0
	m.metallic_specular = 1.0
	m.rim_enabled = true
	m.rim = 1.0
	m.rim_tint = 0.2
	m.emission_enabled = true
	m.emission = StimPacksState.stim_color
	m.emission_energy_multiplier = 0.35
	m.cull_mode = BaseMaterial3D.CULL_BACK
	_mats[mat_key] = m
	return m

static func _get_font() -> Font:
	if not _font_checked:
		_font_checked = true
		if ResourceLoader.exists(FONT_PATH):
			_font = load(FONT_PATH) as Font
	return _font
