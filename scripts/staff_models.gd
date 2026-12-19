extends Node3D
## Staff models for the Staff & Scroll spell system (spell_system.gd).
## Six staves built in code after the two staff reference sheets in pics/: Fire, Ice, Earth, Water, Electricity, Cosmic.
## Built in metres with the grip (hand) at the origin and the head along +Y. `build("Fire")` returns a ready model;
## `tip` is the marker at the crystal (spell bolts start there) and `set_charge(0..1)` brightens the head while charging.

const ELEMENTS: Array[String] = ["Fire", "Ice", "Earth", "Water", "Electricity", "Cosmic"]

@export_group("Staff Model Motion")
## How far the floating crystal / shards bob (metres, before the hand scale).
@export var crystal_bob_height: float = 0.012
@export var crystal_bob_speed: float = 1.6
## Turn speed of the orbit rings around the head (radians per second).
@export var ring_spin_speed: float = 0.9
@export_group("Staff Model Light")
@export var head_light_energy: float = 1.1
@export var head_light_range: float = 2.2
## Extra head light at full spell charge (multiplies head_light_energy).
@export var charge_light_boost: float = 2.5
## Seconds between new lightning arc shapes on the Electricity staff.
@export var arc_refresh_time: float = 0.07

## Glow colour per staff element (also used by spell_system.gd for orbs and HUD).
static var element_colors: Dictionary = {
	"Fire": Color(1.0, 0.45, 0.08),
	"Ice": Color(0.55, 0.88, 1.0),
	"Earth": Color(0.2, 1.0, 0.3),
	"Water": Color(0.15, 0.75, 1.0),
	"Electricity": Color(0.6, 0.8, 1.0),
	"Cosmic": Color(0.66, 0.36, 1.0),
}

var element: String = "Fire"
var tip: Node3D
var _spinners: Array = [] # [node, axis, speed multiplier]
var _bobbers: Array = [] # [node, base y, phase]
var _arcs: Array = [] # [MeshInstance3D, from, to, jitter]
var _light: OmniLight3D
var _arc_mat: Material
var _charge: float = 0.0
var _t: float = 0.0
var _arc_left: float = 0.0
var _built: bool = false

static var _tex_cache: Dictionary = {}
static var _shader_cache: Dictionary = {}

static func build(staff_element: String) -> Node3D:
	var s: Node3D = (load("res://scripts/staff_models.gd") as GDScript).new()
	s.name = "Staff_" + staff_element
	s.set("element", staff_element if ELEMENTS.has(staff_element) else "Fire")
	s.call("_build")
	return s

static func color_of(staff_element: String) -> Color:
	return element_colors.get(staff_element, Color(0.8, 0.9, 1.0))

func set_charge(f: float) -> void:
	_charge = clampf(f, 0.0, 1.0)

func _build() -> void:
	if _built:
		return
	_built = true
	tip = Node3D.new()
	tip.name = "Tip"
	tip.position = Vector3(0.0, 0.86, 0.0)
	add_child(tip)
	match element:
		"Fire": _build_fire()
		"Ice": _build_ice()
		"Earth": _build_earth()
		"Water": _build_water()
		"Electricity": _build_electricity()
		_: _build_cosmic()
	_light = OmniLight3D.new()
	_light.name = "HeadLight"
	_light.light_color = color_of(element)
	_light.light_energy = head_light_energy
	_light.omni_range = head_light_range
	_light.position = Vector3(0.0, 0.86, 0.12)
	add_child(_light)

func _process(delta: float) -> void:
	_t += delta
	for s: Array in _spinners:
		if is_instance_valid(s[0]):
			(s[0] as Node3D).rotate(s[1] as Vector3, ring_spin_speed * float(s[2]) * delta * (1.0 + _charge * 2.0))
	for b: Array in _bobbers:
		if is_instance_valid(b[0]):
			(b[0] as Node3D).position.y = float(b[1]) + sin(_t * crystal_bob_speed + float(b[2])) * crystal_bob_height
	if _light != null:
		_light.light_energy = head_light_energy * (1.0 + _charge * charge_light_boost) * (0.92 + 0.08 * sin(_t * 7.0))
	if not _arcs.is_empty():
		_arc_left -= delta
		if _arc_left <= 0.0:
			_arc_left = maxf(arc_refresh_time, 0.02)
			for a: Array in _arcs:
				var mi := a[0] as MeshInstance3D
				mi.visible = randf() < 0.8 + _charge * 0.2
				if mi.visible:
					mi.mesh = _tube_mesh(_jag(a[1] as Vector3, a[2] as Vector3, float(a[3])), 0.0035, 4, false)

# ---------------------------------------------------------------- textures / shaders / materials

static func _noise_tex(seed_v: int, freq: float, as_normal: bool) -> NoiseTexture2D:
	var key := "n%d_%f_%s" % [seed_v, freq, str(as_normal)]
	if _tex_cache.has(key):
		return _tex_cache[key] as NoiseTexture2D
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.frequency = freq
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.noise = n
	t.as_normal_map = as_normal
	t.bump_strength = 7.0
	_tex_cache[key] = t
	return t

static func dot_texture() -> GradientTexture2D:
	if _tex_cache.has("dot"):
		return _tex_cache["dot"] as GradientTexture2D
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.55))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 64
	t.height = 64
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	_tex_cache["dot"] = t
	return t

static func _shader(key: String) -> Shader:
	if _shader_cache.has(key):
		return _shader_cache[key] as Shader
	var code := ""
	match key:
		"rune":
			# For hoops made by _tube: UV.y runs along the hoop (rune cells), UV.x around its cross-section (outer face at 0).
			code = """shader_type spatial;
render_mode cull_disabled;
uniform vec3 base_col : source_color = vec3(0.3, 0.31, 0.34);
uniform vec3 glow_col : source_color = vec3(1.0, 0.5, 0.1);
uniform float cells = 14.0;
uniform float energy = 3.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float seg(vec2 p, vec2 a, vec2 b) { vec2 pa = p - a; vec2 ba = b - a; float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0); return length(pa - ba * h); }
void fragment() {
	float id = floor(UV.y * cells);
	float across = fract(UV.x + 0.5) - 0.5;
	vec2 p = vec2(fract(UV.y * cells), across / 0.36 + 0.5);
	float d = 1.0;
	for (int i = 0; i < 4; i++) {
		float fi = float(i);
		vec2 a = vec2(0.25 + 0.25 * floor(hash(vec2(id, fi)) * 2.99), 0.2 + 0.3 * floor(hash(vec2(id, fi + 7.0)) * 2.99));
		vec2 b = vec2(0.25 + 0.25 * floor(hash(vec2(id, fi + 13.0)) * 2.99), 0.2 + 0.3 * floor(hash(vec2(id, fi + 29.0)) * 2.99));
		d = min(d, seg(p, a, b));
	}
	float g = smoothstep(0.085, 0.035, d) * step(abs(across), 0.2);
	float pulse = 0.8 + 0.2 * sin(TIME * 2.0 + id);
	float edge = smoothstep(0.2, 0.24, abs(across));
	ALBEDO = mix(base_col * (1.0 - 0.25 * edge), glow_col, g);
	METALLIC = 0.85 * (1.0 - g);
	ROUGHNESS = 0.42;
	EMISSION = glow_col * g * energy * pulse;
}
"""
		"wrap":
			code = """shader_type spatial;
uniform vec3 col_a : source_color = vec3(0.32, 0.18, 0.1);
uniform vec3 col_b : source_color = vec3(0.1, 0.05, 0.03);
uniform float turns = 9.0;
void fragment() {
	float s = fract(UV.y * turns + UV.x);
	float edge = smoothstep(0.0, 0.14, s) * smoothstep(1.0, 0.86, s);
	float c2 = fract(UV.y * turns - UV.x);
	float e2 = smoothstep(0.0, 0.1, c2) * smoothstep(1.0, 0.9, c2);
	float fibre = 0.9 + 0.1 * sin(UV.x * 180.0 + UV.y * 40.0);
	ALBEDO = mix(col_b, col_a, edge * mix(0.7, 1.0, e2)) * fibre;
	ROUGHNESS = 0.88;
	NORMAL = normalize(NORMAL + vec3(0.0, (s - 0.5) * 0.35 * edge, 0.0));
}
"""
		"flow":
			code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec3 col_a : source_color = vec3(1.0, 0.8, 0.3);
uniform vec3 col_b : source_color = vec3(1.0, 0.25, 0.02);
uniform float speed = 1.5;
uniform float scale = 4.0;
uniform float power = 1.0;
uniform float fade_tip = 1.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y); }
void fragment() {
	vec2 uv = vec2(UV.x * scale, UV.y * scale * 0.6 - TIME * speed);
	float n = noise(uv) * 0.6 + noise(uv * 2.3 + 3.1) * 0.4;
	float ends = smoothstep(0.0, 0.08, UV.y) * mix(smoothstep(1.0, 0.9, UV.y), pow(1.0 - UV.y, 1.5), fade_tip);
	float a = smoothstep(0.2, 0.75, n + ends * 0.45) * ends;
	ALBEDO = mix(col_b, col_a, n) * a * power;
	ALPHA = a;
}
"""
		"crack":
			code = """shader_type spatial;
uniform vec3 rock : source_color = vec3(0.16, 0.3, 0.16);
uniform vec3 glow : source_color = vec3(0.2, 1.0, 0.3);
uniform float energy = 3.0;
uniform float scale = 14.0;
varying vec3 lp;
vec3 hash3(vec3 p) { p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6))); return fract(sin(p) * 43758.5453); }
float cell_edge(vec3 x) {
	vec3 ip = floor(x); vec3 fp = fract(x); float f1 = 8.0; float f2 = 8.0;
	for (int k = -1; k <= 1; k++) {
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec3 g = vec3(float(i), float(j), float(k));
				float d = length(g + hash3(ip + g) - fp);
				if (d < f1) { f2 = f1; f1 = d; } else if (d < f2) { f2 = d; }
			}
		}
	}
	return f2 - f1;
}
void vertex() { lp = VERTEX; }
void fragment() {
	float e = cell_edge(lp * scale);
	float crack = smoothstep(0.1, 0.0, e);
	ALBEDO = mix(rock * (0.65 + 0.6 * e), glow, crack);
	ROUGHNESS = 0.92;
	EMISSION = glow * crack * energy * (0.8 + 0.2 * sin(TIME * 1.7 + lp.y * 20.0));
}
"""
		"wood":
			code = """shader_type spatial;
uniform vec3 dark : source_color = vec3(0.16, 0.09, 0.05);
uniform vec3 light : source_color = vec3(0.42, 0.27, 0.15);
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y); }
void fragment() {
	float n = noise(vec2(UV.x * 6.0, UV.y * 26.0));
	float grain = fract(UV.x * 7.0 + n * 1.6 + UV.y * 3.0);
	float ridge = smoothstep(0.15, 0.5, grain) * smoothstep(1.0, 0.6, grain);
	ALBEDO = mix(dark, light, ridge * 0.7 + n * 0.3);
	ROUGHNESS = 0.93;
	NORMAL = normalize(NORMAL + vec3((ridge - 0.5) * 0.5, 0.0, 0.0));
}
"""
	var sh := Shader.new()
	sh.code = code
	_shader_cache[key] = sh
	return sh

func _smat(key: String, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(key)
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m

func _v3(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)

func _metal(col: Color, rough: float = 0.42, metallic: float = 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	m.normal_enabled = true
	m.normal_texture = _noise_tex(7, 0.06, true)
	m.normal_scale = 0.3
	m.uv1_scale = Vector3(3.0, 3.0, 1.0)
	return m

func _glow(col: Color, energy: float = 2.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.3
	return m

func _crystal_mat(col: Color, energy: float = 1.5, alpha: float = 0.84) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.06
	m.metallic = 0.15
	m.rim_enabled = true
	m.rim = 1.0
	m.rim_tint = 0.3
	return m

func _rune(base: Color, glow: Color, cells: float = 14.0, energy: float = 3.0) -> ShaderMaterial:
	return _smat("rune", {"base_col": _v3(base), "glow_col": _v3(glow), "cells": cells, "energy": energy})

func _flow(a: Color, b: Color, speed: float, scale_v: float, power: float, fade_tip: float) -> ShaderMaterial:
	return _smat("flow", {"col_a": _v3(a), "col_b": _v3(b), "speed": speed, "scale": scale_v, "power": power, "fade_tip": fade_tip})

# ---------------------------------------------------------------- mesh helpers

func _put(n: Node3D, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, parent: Node3D = null) -> Node3D:
	n.position = pos
	n.rotation_degrees = rot_deg
	if n.get_parent() == null: # helpers such as _hoop / _cyl have already parented their mesh
		(parent if parent != null else self).add_child(n)
	return n

func _mi(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	return mi

func _cyl(r_top: float, r_bot: float, h: float, y: float, mat: Material, parent: Node3D = null, segs: int = 20) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	var mi := _mi(c, mat)
	_put(mi, Vector3(0.0, y, 0.0), Vector3.ZERO, parent)
	return mi

func _torus(ring_r: float, tube_r: float, y: float, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = ring_r - tube_r
	t.outer_radius = ring_r + tube_r
	t.rings = 40
	t.ring_segments = 10
	var mi := _mi(t, mat)
	_put(mi, Vector3(0.0, y, 0.0), Vector3.ZERO, parent)
	return mi

func _sphere(r: float, pos: Vector3, mat: Material, parent: Node3D = null, squash: float = 1.0) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0 * squash
	s.radial_segments = 14
	s.rings = 8
	var mi := _mi(s, mat)
	_put(mi, pos, Vector3.ZERO, parent)
	return mi

## Tube along `pts`. `radius` is a float or a PackedFloat32Array (one per point). `flat` squashes the cross-section
## (x = across `first_normal`, y = the other way) for hoop bands and ribbons. `closed` = pts ends where it starts.
func _tube_mesh(pts: PackedVector3Array, radius: Variant, sides: int, capped: bool = true, flat: Vector2 = Vector2.ONE,
		first_normal: Vector3 = Vector3.ZERO, closed: bool = false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	var normal := first_normal
	var ring := sides + 1
	var first_t := Vector3.UP
	var last_t := Vector3.UP
	for i in n:
		var a := pts[maxi(i - 1, 0)]
		var b := pts[mini(i + 1, n - 1)]
		if closed and n > 2:
			a = pts[(i - 1 + n - 1) % (n - 1)]
			b = pts[(i + 1) % (n - 1)]
		var t := (b - a).normalized()
		if i == 0:
			first_t = t
			if normal == Vector3.ZERO:
				normal = t.cross(Vector3.RIGHT if absf(t.x) < 0.9 else Vector3.FORWARD)
		last_t = t
		normal = (normal - t * normal.dot(t)).normalized()
		var bin := t.cross(normal)
		var r: float = float(radius) if not (radius is PackedFloat32Array) else float((radius as PackedFloat32Array)[i])
		for s in ring:
			var ang := TAU * float(s) / float(sides)
			var off := normal * cos(ang) * flat.x + bin * sin(ang) * flat.y
			var nrm := (normal * cos(ang) * flat.y + bin * sin(ang) * flat.x).normalized()
			st.set_normal(nrm)
			st.set_uv(Vector2(float(s) / float(sides), float(i) / float(maxi(n - 1, 1))))
			st.add_vertex(pts[i] + off * r)
	for i in n - 1:
		for s in sides:
			var a2 := i * ring + s
			var b2 := a2 + 1
			var c2 := a2 + ring
			var d2 := c2 + 1
			st.add_index(a2)
			st.add_index(c2)
			st.add_index(b2)
			st.add_index(b2)
			st.add_index(c2)
			st.add_index(d2)
	if capped and not closed:
		var base := n * ring
		st.set_normal(-first_t)
		st.set_uv(Vector2(0.5, 0.0))
		st.add_vertex(pts[0])
		st.set_normal(last_t)
		st.set_uv(Vector2(0.5, 1.0))
		st.add_vertex(pts[n - 1])
		for s in sides:
			st.add_index(base)
			st.add_index(s)
			st.add_index(s + 1)
			st.add_index(base + 1)
			st.add_index((n - 1) * ring + s + 1)
			st.add_index((n - 1) * ring + s)
	return st.commit()

func _tube(pts: PackedVector3Array, radius: Variant, sides: int, mat: Material, parent: Node3D = null, capped: bool = true) -> MeshInstance3D:
	var mi := _mi(_tube_mesh(pts, radius, sides, capped), mat)
	(parent if parent != null else self).add_child(mi)
	return mi

## Flat hoop band in the XZ plane (rune bands): `thick` radially, `height` tall. arc in radians.
func _hoop(radius: float, height: float, thick: float, mat: Material, parent: Node3D = null, arc_from: float = 0.0, arc_to: float = TAU) -> MeshInstance3D:
	var segs := maxi(int(48.0 * absf(arc_to - arc_from) / TAU), 6)
	var pts := PackedVector3Array()
	for i in segs + 1:
		var a := lerpf(arc_from, arc_to, float(i) / float(segs))
		pts.append(Vector3(cos(a) * radius, 0.0, sin(a) * radius))
	var closed := absf(arc_to - arc_from) >= TAU - 0.001
	var first_n := Vector3(cos(arc_from), 0.0, sin(arc_from))
	var mi := _mi(_tube_mesh(pts, 1.0, 10, true, Vector2(thick * 0.5, height * 0.5), first_n, closed), mat)
	(parent if parent != null else self).add_child(mi)
	return mi

func _helix(r0: float, r1: float, y0: float, y1: float, turns: float, phase: float = 0.0, segs: int = 0) -> PackedVector3Array:
	var n := segs if segs > 0 else maxi(int(absf(turns) * 16.0), 8)
	var pts := PackedVector3Array()
	for i in n + 1:
		var f := float(i) / float(n)
		var a := phase + f * turns * TAU
		var r := lerpf(r0, r1, f)
		pts.append(Vector3(cos(a) * r, lerpf(y0, y1, f), sin(a) * r))
	return pts

func _bez(p0: Vector3, p1: Vector3, p2: Vector3, n: int = 10) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in n + 1:
		var f := float(i) / float(n)
		pts.append(p0.lerp(p1, f).lerp(p1.lerp(p2, f), f))
	return pts

func _taper(n: int, r0: float, r1: float) -> PackedFloat32Array:
	var r := PackedFloat32Array()
	for i in n:
		r.append(lerpf(r0, r1, float(i) / float(maxi(n - 1, 1))))
	return r

func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var nrm := (b - a).cross(c - a)
	if nrm.length_squared() < 0.0000000001:
		return
	nrm = nrm.normalized()
	if nrm.dot((a + b + c) / 3.0) > 0.0: # counter-clockwise seen from outside: flip (Godot's front is clockwise)
		var tmp := b
		b = c
		c = tmp
	else:
		nrm = -nrm
	st.set_normal(nrm)
	st.add_vertex(a)
	st.set_normal(nrm)
	st.add_vertex(b)
	st.set_normal(nrm)
	st.add_vertex(c)

## Faceted gem: a prism waist with a point above and below (flat shaded). `jitter` roughens it into a rock.
func _crystal(radius: float, waist: float, top: float, bottom: float, sides: int, mat: Material, jitter: float = 0.0, seed_v: int = 1) -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var up := PackedVector3Array()
	var lo := PackedVector3Array()
	for s in sides:
		var a := TAU * float(s) / float(sides)
		var j1 := 1.0 + rng.randf_range(-jitter, jitter)
		var j2 := 1.0 + rng.randf_range(-jitter, jitter)
		up.append(Vector3(cos(a) * radius * j1, waist * 0.5 * (1.0 + rng.randf_range(-jitter, jitter)), sin(a) * radius * j1))
		lo.append(Vector3(cos(a) * radius * j2 * 0.92, -waist * 0.5 * (1.0 + rng.randf_range(-jitter, jitter)), sin(a) * radius * j2 * 0.92))
	var apex := Vector3(rng.randf_range(-jitter, jitter) * radius, waist * 0.5 + top, rng.randf_range(-jitter, jitter) * radius)
	var nadir := Vector3(rng.randf_range(-jitter, jitter) * radius, -waist * 0.5 - bottom, rng.randf_range(-jitter, jitter) * radius)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in sides:
		var s2 := (s + 1) % sides
		_tri(st, up[s], up[s2], apex)
		_tri(st, lo[s], lo[s2], nadir)
		_tri(st, up[s], up[s2], lo[s])
		_tri(st, up[s2], lo[s2], lo[s])
	return _mi(st.commit(), mat)

func _cone(r: float, h: float, mat: Material, point_up: bool = true) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = 0.0 if point_up else r
	c.bottom_radius = r if point_up else 0.0
	c.height = h
	c.radial_segments = 8
	c.rings = 1
	return _mi(c, mat)

func _jag(a: Vector3, b: Vector3, jitter: float) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var n := 7
	for i in n + 1:
		var f := float(i) / float(n)
		var p := a.lerp(b, f)
		if i > 0 and i < n:
			p += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * jitter * sin(f * PI)
		pts.append(p)
	return pts

func _add_arc(a: Vector3, b: Vector3, jitter: float) -> void:
	if _arc_mat == null:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.85, 0.93, 1.0)
		m.emission_enabled = true
		m.emission = Color(0.6, 0.8, 1.0)
		m.emission_energy_multiplier = 4.0
		_arc_mat = m
	var mi := _mi(_tube_mesh(_jag(a, b, jitter), 0.0035, 4, false), _arc_mat)
	add_child(mi)
	_arcs.append([mi, a, b, jitter])

func _particles(col: Color, amount: int, life: float, pos: Vector3, box: Vector3, dir: Vector3, vel: Vector2, size: float, grav: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.direction = dir
	p.spread = 40.0
	p.initial_velocity_min = vel.x
	p.initial_velocity_max = vel.y
	p.gravity = grav
	p.scale_amount_min = 0.45
	p.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	m.albedo_texture = dot_texture()
	q.material = m
	p.mesh = q
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = g
	_put(p, pos)
	return p

func _spin(node: Node3D, axis: Vector3, speed_mult: float) -> void:
	_spinners.append([node, axis.normalized(), speed_mult])

func _bob(node: Node3D, phase: float = 0.0) -> void:
	_bobbers.append([node, node.position.y, phase])

## Straight shaft from the pommel to the head socket with a wrapped grip and collars.
func _shaft(metal: Material, band: Material, wrap_a: Color, wrap_b: Color) -> void:
	_tube(PackedVector3Array([Vector3(0, -0.5, 0), Vector3(0, -0.2, 0), Vector3(0, 0.14, 0), Vector3(0, 0.6, 0)]), 0.021, 14, metal)
	_tube(PackedVector3Array([Vector3(0, -0.2, 0), Vector3(0, -0.04, 0), Vector3(0, 0.12, 0)]), 0.0265, 14,
		_smat("wrap", {"col_a": _v3(wrap_a), "col_b": _v3(wrap_b), "turns": 9.0}))
	for y: float in [-0.41, -0.215, 0.135, 0.37]:
		_cyl(0.031, 0.031, 0.026, y, band)
		_torus(0.031, 0.004, y + 0.014, band)
		_torus(0.031, 0.004, y - 0.014, band)
	_cyl(0.05, 0.034, 0.075, 0.625, band)
	_torus(0.05, 0.005, 0.662, band)

# ---------------------------------------------------------------- the six staves

func _build_fire() -> void:
	var col := color_of("Fire")
	var iron := _metal(Color(0.2, 0.19, 0.2), 0.5)
	var bronze := _metal(Color(0.55, 0.36, 0.16), 0.38)
	var hot := _glow(col, 3.2)
	_shaft(iron, bronze, Color(0.36, 0.2, 0.11), Color(0.12, 0.06, 0.03))
	# Vented heat coil below the head and the glowing conduit loops on both sides.
	_cyl(0.033, 0.033, 0.11, 0.27, iron)
	for i in 5:
		_torus(0.034, 0.0045, 0.23 + 0.02 * float(i), hot)
	for sx: float in [-1.0, 1.0]:
		_tube(_bez(Vector3(sx * 0.026, 0.47, 0), Vector3(sx * 0.1, 0.535, 0), Vector3(sx * 0.036, 0.6, 0)), 0.0075, 8, hot)
		_tube(_bez(Vector3(sx * 0.026, 0.2, 0), Vector3(sx * 0.085, 0.27, 0), Vector3(sx * 0.026, 0.345, 0)), 0.0075, 8, hot)
		_cyl(0.011, 0.011, 0.02, 0.0, bronze).position = Vector3(sx * 0.03, 0.47, 0)
		_cyl(0.011, 0.011, 0.02, 0.0, bronze).position = Vector3(sx * 0.03, 0.345, 0)
	_tube(_bez(Vector3(0.022, -0.4, 0), Vector3(0.08, -0.33, 0), Vector3(0.022, -0.26, 0)), 0.007, 8, hot)
	_tube(_bez(Vector3(-0.022, -0.5, 0), Vector3(-0.075, -0.45, 0), Vector3(-0.022, -0.4, 0)), 0.007, 8, hot)
	# Socket: rune band and the glowing cup the crystal floats over.
	_put(_hoop(0.053, 0.034, 0.008, _rune(Color(0.3, 0.27, 0.24), col, 9.0)), Vector3(0, 0.62, 0))
	_cyl(0.04, 0.04, 0.012, 0.667, hot)
	# Angular fork arms with rune plates, ringed by a rune hoop.
	for sx: float in [-1.0, 1.0]:
		var arm := PackedVector3Array([Vector3(sx * 0.045, 0.655, 0), Vector3(sx * 0.125, 0.715, 0), Vector3(sx * 0.128, 0.86, 0), Vector3(sx * 0.082, 0.935, 0)])
		_tube(arm, 0.017, 6, iron)
		for p: Vector3 in [arm[1], arm[2]]:
			_sphere(0.022, p, bronze)
		var plate := BoxMesh.new()
		plate.size = Vector3(0.014, 0.085, 0.05)
		_put(_mi(plate, bronze), Vector3(sx * 0.143, 0.79, 0))
		var strip := BoxMesh.new()
		strip.size = Vector3(0.004, 0.06, 0.012)
		for dz: float in [-0.014, 0.014]:
			_put(_mi(strip, hot), Vector3(sx * 0.151, 0.79, dz))
		# Thruster nozzles with flame jets.
		for nz: Array in [[Vector3(sx * 0.15, 0.715, 0), -sx * 95.0], [Vector3(sx * 0.15, 0.875, 0), -sx * 50.0], [Vector3(sx * 0.1, 0.665, 0), -sx * 135.0]]:
			var holder := Node3D.new()
			_put(holder, nz[0] as Vector3, Vector3(0, 0, float(nz[1])))
			_cyl(0.011, 0.016, 0.04, 0.02, bronze, holder, 10)
			_torus(0.013, 0.003, 0.04, iron, holder)
			var flame := _cone(0.013, 0.085, _flow(Color(1.0, 0.85, 0.4), Color(1.0, 0.25, 0.02), 3.0, 5.0, 1.6, 1.0))
			_put(flame, Vector3(0, 0.085, 0), Vector3.ZERO, holder)
	_put(_hoop(0.128, 0.03, 0.007, _rune(Color(0.27, 0.25, 0.24), col, 16.0)), Vector3(0, 0.79, 0))
	# The crystal: faceted amber shell with a white-hot core.
	var gem := _crystal(0.052, 0.12, 0.1, 0.075, 6, _crystal_mat(Color(1.0, 0.42, 0.1), 1.8))
	_put(gem, Vector3(0, 0.84, 0))
	_put(_crystal(0.024, 0.07, 0.05, 0.04, 6, _glow(Color(1.0, 0.8, 0.35), 5.0)), Vector3.ZERO, Vector3(0, 30, 0), gem)
	_bob(gem)
	_particles(Color(1.0, 0.55, 0.12), 26, 0.9, Vector3(0, 0.84, 0), Vector3(0.11, 0.1, 0.05), Vector3.UP, Vector2(0.15, 0.5), 0.03, Vector3(0, 0.6, 0))
	# Pommel with an ember crystal.
	_cyl(0.036, 0.026, 0.05, -0.525, bronze)
	_torus(0.036, 0.006, -0.5, bronze)
	_put(_crystal(0.02, 0.012, 0.012, 0.05, 6, _glow(col, 3.5)), Vector3(0, -0.565, 0))

func _build_ice() -> void:
	var col := color_of("Ice")
	var steel := _metal(Color(0.5, 0.56, 0.62), 0.32)
	var dark := _metal(Color(0.27, 0.31, 0.37), 0.4)
	var cold := _glow(Color(0.35, 0.8, 1.0), 3.0)
	var ice := _crystal_mat(Color(0.72, 0.92, 1.0), 0.9, 0.78)
	_shaft(dark, steel, Color(0.12, 0.17, 0.32), Color(0.03, 0.05, 0.12))
	# Coolant line winding up the shaft and the side loops under the head.
	_tube(_helix(0.031, 0.031, -0.46, -0.22, 1.2), 0.006, 6, cold)
	_tube(_helix(0.031, 0.031, 0.15, 0.5, 1.5, 1.0), 0.006, 6, cold)
	for sx: float in [-1.0, 1.0]:
		_tube(_bez(Vector3(sx * 0.026, 0.44, 0), Vector3(sx * 0.085, 0.5, 0), Vector3(sx * 0.03, 0.57, 0)), 0.007, 8, cold)
	_cyl(0.012, 0.012, 0.05, 0.5, cold).position = Vector3(0, 0.5, 0.022)
	# Socket: frozen cup, halo ring and a rune collar.
	_put(_hoop(0.053, 0.03, 0.008, _rune(Color(0.36, 0.42, 0.48), col, 9.0)), Vector3(0, 0.63, 0))
	_cyl(0.04, 0.04, 0.012, 0.667, cold)
	_torus(0.082, 0.004, 0.6, cold)
	for i in 7:
		var a := TAU * float(i) / 7.0
		_put(_cone(0.007, 0.03 + 0.02 * float(i % 3), ice, false), Vector3(cos(a) * 0.05, 0.585 - 0.01 * float(i % 3), sin(a) * 0.05))
	# Floating crystal.
	var gem := _crystal(0.043, 0.13, 0.11, 0.11, 6, ice)
	_put(gem, Vector3(0, 0.86, 0))
	_put(_crystal(0.018, 0.09, 0.06, 0.06, 6, _glow(Color(0.8, 0.96, 1.0), 3.5)), Vector3.ZERO, Vector3(0, 30, 0), gem)
	_bob(gem)
	# Wide rune ring with icicles, and two crossed frost rings turning around the crystal.
	var ring := Node3D.new()
	_put(ring, Vector3(0, 0.81, 0))
	_hoop(0.175, 0.034, 0.008, _rune(Color(0.4, 0.46, 0.53), col, 22.0), ring)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for i in 16:
		var a := TAU * float(i) / 16.0 + rng.randf_range(-0.1, 0.1)
		var h := rng.randf_range(0.025, 0.075)
		_put(_cone(0.008, h, ice, false), Vector3(cos(a) * 0.175, -0.017 - h * 0.5, sin(a) * 0.175), Vector3.ZERO, ring)
	_spin(ring, Vector3.UP, 0.25)
	var orbit := Node3D.new()
	_put(orbit, Vector3(0, 0.85, 0))
	var frost := _crystal_mat(Color(0.6, 0.9, 1.0), 2.2, 0.7)
	for tilt: float in [52.0, -52.0]:
		var hoop := _hoop(0.15, 0.014, 0.008, frost, orbit)
		hoop.rotation_degrees = Vector3(0, 0, tilt)
	_spin(orbit, Vector3.UP, 1.0)
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.4
		var shard := _crystal(0.012, 0.012, 0.03, 0.03, 4, ice)
		_put(shard, Vector3(cos(a) * 0.2, 0.84 + 0.09 * sin(a * 2.0), sin(a) * 0.2), Vector3(rng.randf_range(-40, 40), rng.randf_range(0, 180), rng.randf_range(-40, 40)))
		_bob(shard, float(i))
	_particles(Color(0.8, 0.95, 1.0), 22, 1.4, Vector3(0, 0.84, 0), Vector3(0.17, 0.12, 0.17), Vector3.DOWN, Vector2(0.02, 0.12), 0.022, Vector3(0, -0.25, 0))
	# Frozen foot: halo, icicles and a crystal spike.
	_cyl(0.03, 0.026, 0.04, -0.52, steel)
	_torus(0.06, 0.004, -0.53, cold)
	for i in 6:
		var a := TAU * float(i) / 6.0
		_put(_cone(0.006, 0.035, ice, false), Vector3(cos(a) * 0.06, -0.552, sin(a) * 0.06))
	_put(_crystal(0.024, 0.02, 0.02, 0.075, 6, _crystal_mat(Color(0.5, 0.85, 1.0), 2.4)), Vector3(0, -0.565, 0))

func _build_earth() -> void:
	var col := color_of("Earth")
	var iron := _metal(Color(0.34, 0.35, 0.37), 0.55)
	var vine := _glow(col, 2.6)
	var wood := _smat("wood", {})
	var stone := _smat("crack", {"rock": Vector3(0.17, 0.3, 0.17), "glow": _v3(col), "energy": 3.2, "scale": 15.0})
	# Gnarled wooden shaft (crooked, uneven thickness).
	var pts := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in 23:
		var f := float(i) / 22.0
		var y := lerpf(-0.5, 0.62, f)
		pts.append(Vector3(sin(f * 9.0) * 0.012 + sin(f * 23.0) * 0.004, y, cos(f * 7.0 + 1.0) * 0.01))
		radii.append(0.024 + 0.005 * sin(f * 31.0) + 0.006 * f)
	_tube(pts, radii, 12, wood)
	_tube(PackedVector3Array([Vector3(0.006, -0.22, 0.004), Vector3(0.011, -0.05, 0.002), Vector3(0.006, 0.1, -0.004)]), 0.031, 12,
		_smat("wrap", {"col_a": Vector3(0.36, 0.22, 0.12), "col_b": Vector3(0.12, 0.07, 0.04), "turns": 8.0}))
	for y: float in [-0.25, 0.13, -0.42]:
		_cyl(0.036, 0.036, 0.034, y, iron).position.x = 0.006
		for k in 4:
			var a := TAU * float(k) / 4.0 + 0.5
			_sphere(0.006, Vector3(0.006 + cos(a) * 0.036, y, sin(a) * 0.036), iron)
	# Glowing vine winding up the wood, moss and hanging roots.
	_tube(_helix(0.034, 0.036, -0.4, -0.24, 0.9, 0.3), 0.007, 6, vine)
	_tube(_helix(0.036, 0.04, 0.15, 0.56, 1.6, 2.0), 0.007, 6, vine)
	var moss := StandardMaterial3D.new()
	moss.albedo_color = Color(0.2, 0.42, 0.1)
	moss.roughness = 1.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for i in 14:
		var f := rng.randf_range(0.42, 0.62)
		var a := rng.randf_range(0.0, TAU)
		_sphere(rng.randf_range(0.012, 0.022), Vector3(cos(a) * 0.032, lerpf(0.2, 0.75, f), sin(a) * 0.032), moss, null, 0.7)
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.8
		var top := Vector3(cos(a) * 0.035, 0.6, sin(a) * 0.035)
		var rp := _bez(top, top + Vector3(cos(a) * 0.05, -0.05, sin(a) * 0.05), top + Vector3(cos(a) * 0.035, -0.13 - 0.02 * float(i), sin(a) * 0.035), 7)
		_tube(rp, _taper(8, 0.006, 0.0015), 5, wood)
	# Three branches cradle the cracked stone.
	for i in 3:
		var a := TAU * float(i) / 3.0 + 0.5
		var d := Vector3(cos(a), 0, sin(a))
		var bp := _bez(Vector3(0, 0.58, 0) + d * 0.015, Vector3(0, 0.7, 0) + d * 0.16, Vector3(0, 0.97 - 0.04 * float(i), 0) + d * 0.075, 10)
		_tube(bp, _taper(11, 0.024, 0.009), 8, wood)
		_sphere(0.02, bp[6] + d * 0.012, moss, null, 0.6)
		var twig := _bez(bp[5], bp[5] + d * 0.06 + Vector3(0, 0.03, 0), bp[5] + d * 0.085 + Vector3(0, 0.085, 0), 5)
		_tube(twig, _taper(6, 0.008, 0.002), 5, wood)
	var rock := _crystal(0.082, 0.1, 0.11, 0.075, 7, stone, 0.16, 5)
	_put(rock, Vector3(0, 0.82, 0), Vector3(0, 20, 6))
	_bob(rock)
	# Riveted iron straps with glowing runes.
	var strap_mat := _rune(Color(0.34, 0.35, 0.37), col, 7.0, 3.4)
	for sd: Array in [[24.0, 0.86, 0.3, 3.6], [-22.0, 0.79, 3.3, 6.5]]:
		var strap := _hoop(0.094, 0.044, 0.008, strap_mat, null, float(sd[2]), float(sd[3]))
		strap.position = Vector3(0, float(sd[1]), 0)
		strap.rotation_degrees = Vector3(0, 0, float(sd[0]))
		for ang: float in [float(sd[2]), float(sd[3])]:
			_sphere(0.008, Vector3(cos(ang) * 0.098, 0, sin(ang) * 0.098), iron, strap)
	# Ribbed steel conduit feeding the stone.
	var hose := _bez(Vector3(-0.03, 0.62, 0.02), Vector3(-0.15, 0.7, 0.05), Vector3(-0.085, 0.84, 0.03), 12)
	_tube(hose, 0.008, 6, iron)
	for i in range(1, 12):
		_sphere(0.0105, hose[i], iron, null, 0.6)
	# Floating rock chips and motes.
	for i in 8:
		var a := TAU * float(i) / 8.0
		var chip := _crystal(rng.randf_range(0.012, 0.022), 0.012, 0.02, 0.016, 5, stone, 0.3, 30 + i)
		_put(chip, Vector3(cos(a) * rng.randf_range(0.14, 0.2), 0.8 + rng.randf_range(-0.12, 0.18), sin(a) * rng.randf_range(0.1, 0.18)),
			Vector3(rng.randf_range(0, 90), rng.randf_range(0, 180), 0))
		_bob(chip, float(i) * 0.9)
	_particles(col, 16, 1.6, Vector3(0, 0.82, 0), Vector3(0.14, 0.14, 0.1), Vector3.UP, Vector2(0.03, 0.12), 0.02, Vector3(0, 0.08, 0))
	# Spiked iron pommel with a green crystal.
	_cyl(0.038, 0.03, 0.06, -0.52, iron)
	_torus(0.038, 0.006, -0.495, iron)
	for k in 4:
		var a := TAU * float(k) / 4.0
		_put(_cone(0.011, 0.04, iron), Vector3(cos(a) * 0.05, -0.525, sin(a) * 0.05), Vector3(sin(a) * 90.0, 0, -cos(a) * 90.0))
	_put(_crystal(0.022, 0.012, 0.012, 0.055, 6, _glow(col, 3.2)), Vector3(0, -0.56, 0))

func _build_water() -> void:
	var col := color_of("Water")
	var steel := _metal(Color(0.3, 0.36, 0.42), 0.36)
	var bronze := _metal(Color(0.5, 0.38, 0.2), 0.36)
	var aqua := _glow(Color(0.2, 0.75, 1.0), 2.8)
	_shaft(steel, bronze, Color(0.1, 0.16, 0.34), Color(0.03, 0.05, 0.13))
	_tube(_helix(0.031, 0.031, -0.47, -0.22, 1.1), 0.0065, 6, aqua)
	_tube(_helix(0.031, 0.031, 0.15, 0.36, 0.9, 2.0), 0.0065, 6, aqua)
	_cyl(0.013, 0.013, 0.06, 0.5, aqua).position = Vector3(0, 0.5, 0.02)
	_cyl(0.04, 0.04, 0.012, 0.667, aqua)
	# Bronze cradle.
	for sx: float in [-1.0, 1.0]:
		var prong := _bez(Vector3(sx * 0.04, 0.65, 0), Vector3(sx * 0.16, 0.7, 0), Vector3(sx * 0.125, 0.86, 0), 10)
		_tube(prong, _taper(11, 0.019, 0.012), 8, bronze)
		_sphere(0.016, prong[10], bronze)
		_sphere(0.008, prong[4] + Vector3(0, 0, 0.018), steel)
	_put(_hoop(0.066, 0.02, 0.01, bronze), Vector3(0, 0.69, 0))
	# Two crossed rune rings turning slowly around the crystal.
	var rings := Node3D.new()
	_put(rings, Vector3(0, 0.84, 0))
	for tilt: float in [34.0, -34.0]:
		var hoop := _hoop(0.145, 0.034, 0.008, _rune(Color(0.25, 0.4, 0.5), col, 22.0), rings)
		hoop.rotation_degrees = Vector3(0, 0, tilt)
	_spin(rings, Vector3.UP, 0.35)
	var gem := _crystal(0.046, 0.07, 0.08, 0.07, 6, _crystal_mat(Color(0.3, 0.9, 1.0), 2.2), 0.12, 8)
	_put(gem, Vector3(0, 0.84, 0))
	_put(_crystal(0.02, 0.05, 0.04, 0.04, 5, _glow(Color(0.8, 1.0, 1.0), 4.5)), Vector3.ZERO, Vector3.ZERO, gem)
	_bob(gem)
	# Water ribbons swirling around the head and down the upper shaft.
	var swirl := Node3D.new()
	_put(swirl, Vector3.ZERO)
	var wmat := _flow(Color(0.75, 0.97, 1.0), Color(0.1, 0.55, 1.0), 1.4, 5.0, 1.1, 0.0)
	swirl.add_child(_mi(_tube_mesh(_helix(0.19, 0.11, 0.72, 0.99, 1.25, 0.0, 30), 1.0, 8, false, Vector2(0.006, 0.03), Vector3.ZERO), wmat))
	swirl.add_child(_mi(_tube_mesh(_helix(0.17, 0.2, 0.92, 0.74, 0.9, 3.0, 24), 1.0, 8, false, Vector2(0.006, 0.024), Vector3.ZERO), wmat))
	swirl.add_child(_mi(_tube_mesh(_helix(0.06, 0.05, 0.62, 0.24, 1.6, 1.0, 30), 1.0, 8, false, Vector2(0.005, 0.02), Vector3.ZERO), wmat))
	_spin(swirl, Vector3.UP, -1.3)
	_particles(Color(0.6, 0.92, 1.0), 24, 1.0, Vector3(0, 0.84, 0), Vector3(0.16, 0.13, 0.16), Vector3.UP, Vector2(0.05, 0.3), 0.022, Vector3(0, -0.9, 0))
	# Foot fitting with a crystal.
	_cyl(0.033, 0.027, 0.05, -0.525, steel)
	for sx: float in [-1.0, 1.0]:
		_sphere(0.008, Vector3(sx * 0.032, -0.525, 0), bronze)
	_cyl(0.008, 0.008, 0.03, -0.525, aqua).position = Vector3(0, -0.525, 0.03)
	_put(_crystal(0.022, 0.014, 0.012, 0.055, 6, _crystal_mat(Color(0.3, 0.85, 1.0), 2.6)), Vector3(0, -0.565, 0))

func _build_electricity() -> void:
	var steel := _metal(Color(0.52, 0.54, 0.58), 0.34)
	var copper := _metal(Color(0.72, 0.4, 0.22), 0.3, 0.95)
	var volt := _glow(Color(0.5, 0.78, 1.0), 3.2)
	_shaft(steel, copper, Color(0.16, 0.16, 0.18), Color(0.04, 0.04, 0.05))
	# Copper lead winding down the lower shaft, a wound choke on the side, glowing side loops.
	_tube(_helix(0.03, 0.03, -0.47, -0.22, 1.3), 0.0045, 6, copper)
	_tube(_bez(Vector3(-0.024, 0.16, 0), Vector3(-0.07, 0.25, 0), Vector3(-0.024, 0.34, 0)), 0.0045, 6, copper)
	var choke := Node3D.new()
	_put(choke, Vector3(0.04, 0.27, 0))
	_cyl(0.008, 0.008, 0.1, 0.0, steel, choke, 8)
	for i in 6:
		_torus(0.012, 0.005, -0.03 + 0.012 * float(i), steel, choke)
	var box := BoxMesh.new()
	box.size = Vector3(0.03, 0.09, 0.05)
	_put(_mi(box, steel), Vector3(0.0, 0.27, 0.026))
	for sx: float in [-1.0, 1.0]:
		_tube(_bez(Vector3(sx * 0.026, 0.45, 0), Vector3(sx * 0.085, 0.51, 0), Vector3(sx * 0.03, 0.575, 0)), 0.007, 8, volt)
	for dz: float in [-0.012, 0.012]:
		var slit := BoxMesh.new()
		slit.size = Vector3(0.008, 0.05, 0.004)
		_put(_mi(slit, volt), Vector3(dz, 0.62, 0.05))
	_cyl(0.036, 0.036, 0.012, 0.667, volt)
	# Fork with a Tesla coil on each arm.
	var tips: Array[Vector3] = []
	for sx: float in [-1.0, 1.0]:
		var arm := _bez(Vector3(sx * 0.03, 0.63, 0), Vector3(sx * 0.15, 0.64, 0), Vector3(sx * 0.115, 0.78, 0), 10)
		_tube(arm, 0.02, 8, steel)
		var coil := Node3D.new()
		_put(coil, arm[10], Vector3(0, 0, -sx * 16.0))
		_cyl(0.05, 0.042, 0.022, 0.0, steel, coil)
		_torus(0.05, 0.005, 0.011, volt, coil)
		_cyl(0.012, 0.014, 0.2, 0.11, steel, coil, 10)
		coil.add_child(_mi(_tube_mesh(_helix(0.03, 0.019, 0.02, 0.19, 9.0, 0.0, 110), 0.0065, 5, true), copper))
		for k in 3:
			_cyl(0.042 - 0.006 * float(k), 0.044 - 0.006 * float(k), 0.007, 0.06 + 0.055 * float(k), steel, coil)
		_put(_cone(0.014, 0.05, copper), Vector3(0, 0.235, 0), Vector3.ZERO, coil)
		_sphere(0.011, Vector3(0, 0.265, 0), _glow(Color(0.85, 0.95, 1.0), 6.0), coil)
		tips.append(arm[10] + Vector3(sx * 0.073, 0.255, 0))
	# Electric halo and live arcs.
	_torus(0.125, 0.003, 0.69, volt)
	_add_arc(tips[0], tips[1], 0.05)
	_add_arc(tips[0], tips[1] + Vector3(0, -0.09, 0), 0.045)
	_add_arc(tips[1], tips[0] + Vector3(0, -0.12, 0), 0.045)
	_add_arc(tips[0], Vector3(0, 0.68, 0), 0.04)
	_add_arc(tips[1], Vector3(0, 0.68, 0), 0.04)
	_add_arc(Vector3(-0.125, 0.69, 0), Vector3(0.125, 0.69, 0), 0.03)
	tip.position = Vector3(0, 0.95, 0)
	_particles(Color(0.7, 0.88, 1.0), 14, 0.35, Vector3(0, 0.9, 0), Vector3(0.14, 0.12, 0.04), Vector3.UP, Vector2(0.2, 0.9), 0.018, Vector3.ZERO)
	# Copper foot with a discharge point.
	_cyl(0.033, 0.028, 0.05, -0.525, copper)
	_torus(0.033, 0.005, -0.5, steel)
	_put(_cone(0.014, 0.04, steel, false), Vector3(0, -0.57, 0))
	_particles(Color(0.7, 0.88, 1.0), 6, 0.3, Vector3(0, -0.6, 0), Vector3(0.01, 0.01, 0.01), Vector3.DOWN, Vector2(0.2, 0.6), 0.016, Vector3.ZERO)

func _build_cosmic() -> void:
	var col := color_of("Cosmic")
	var night := _metal(Color(0.13, 0.11, 0.2), 0.4)
	var gold := _metal(Color(0.72, 0.56, 0.26), 0.3, 0.95)
	var void_glow := _glow(Color(0.62, 0.35, 1.0), 2.8)
	_shaft(night, gold, Color(0.14, 0.11, 0.26), Color(0.04, 0.03, 0.09))
	_tube(_helix(0.031, 0.031, -0.47, -0.22, 1.1), 0.0065, 6, void_glow)
	_tube(_helix(0.031, 0.031, 0.15, 0.3, 0.6, 1.0), 0.0065, 6, void_glow)
	for sx: float in [-1.0, 1.0]:
		_tube(_bez(Vector3(sx * 0.026, 0.44, 0), Vector3(sx * 0.08, 0.5, 0), Vector3(sx * 0.03, 0.57, 0)), 0.007, 8, void_glow)
	# Little orrery on the shaft and the gold disc under the head.
	var orrery := Node3D.new()
	_put(orrery, Vector3(0, 0.37, 0.035))
	_sphere(0.026, Vector3.ZERO, night, orrery)
	_sphere(0.008, Vector3(0, 0, 0.022), void_glow, orrery)
	var oring := _hoop(0.04, 0.006, 0.005, gold, orrery)
	oring.rotation_degrees = Vector3(25, 0, 20)
	_spin(oring, Vector3(0.3, 1, 0.2), 0.8)
	_put(_hoop(0.085, 0.008, 0.02, gold), Vector3(0, 0.575, 0))
	_put(_hoop(0.053, 0.03, 0.008, _rune(Color(0.3, 0.25, 0.4), col, 9.0)), Vector3(0, 0.63, 0))
	_cyl(0.04, 0.04, 0.012, 0.667, void_glow)
	for sx: float in [-1.0, 1.0]:
		var prong := _bez(Vector3(sx * 0.04, 0.655, 0), Vector3(sx * 0.14, 0.68, 0), Vector3(sx * 0.14, 0.78, 0), 8)
		_tube(prong, _taper(9, 0.015, 0.009), 6, gold)
		_torus(0.016, 0.003, 0.0, gold).position = Vector3(sx * 0.1, 0.685, 0)
	# Crossed rune rings turning opposite ways around a starry crystal.
	for rd: Array in [[38.0, 0.3], [-38.0, -0.22]]:
		var pivot := Node3D.new()
		_put(pivot, Vector3(0, 0.85, 0))
		var hoop := _hoop(0.15, 0.036, 0.008, _rune(Color(0.42, 0.34, 0.36), Color(0.95, 0.7, 1.0), 22.0, 2.6), pivot)
		hoop.rotation_degrees = Vector3(0, 0, float(rd[0]))
		_spin(pivot, Vector3.UP, float(rd[1]))
	var gem := _crystal(0.046, 0.11, 0.09, 0.09, 6, _crystal_mat(Color(0.42, 0.25, 0.95), 1.6, 0.8))
	_put(gem, Vector3(0, 0.85, 0))
	_put(_crystal(0.02, 0.06, 0.05, 0.05, 6, _glow(Color(0.9, 0.75, 1.0), 4.5)), Vector3.ZERO, Vector3(0, 30, 0), gem)
	_bob(gem)
	# Nebula veil, an orbiting planet and stars.
	var veil := Node3D.new()
	_put(veil, Vector3(0, 0.85, 0), Vector3(14, 0, 8))
	var vpts := PackedVector3Array()
	for i in 41:
		var a := TAU * float(i) / 40.0
		vpts.append(Vector3(cos(a) * 0.19, 0.0, sin(a) * 0.19))
	veil.add_child(_mi(_tube_mesh(vpts, 1.0, 8, false, Vector2(0.03, 0.004), Vector3(1, 0, 0), true), _flow(Color(0.9, 0.6, 1.0), Color(0.35, 0.1, 0.9), 0.5, 7.0, 0.7, 0.0)))
	_spin(veil, Vector3.UP, 0.6)
	var arm := Node3D.new()
	_put(arm, Vector3(0, 0.98, 0), Vector3(0, 0, 12))
	var planet := _sphere(0.014, Vector3(0.17, 0, 0), _glow(Color(0.55, 0.45, 1.0), 1.4), arm)
	var pring := _hoop(0.024, 0.002, 0.006, gold, planet)
	pring.rotation_degrees = Vector3(20, 0, 15)
	_spin(arm, Vector3.UP, 1.1)
	_particles(Color(0.95, 0.85, 1.0), 20, 1.8, Vector3(0, 0.86, 0), Vector3(0.19, 0.17, 0.19), Vector3.UP, Vector2(0.0, 0.03), 0.02, Vector3.ZERO)
	# Caged crystal at the foot.
	_cyl(0.033, 0.027, 0.04, -0.52, gold)
	_put(_crystal(0.022, 0.02, 0.02, 0.06, 6, _crystal_mat(Color(0.5, 0.3, 1.0), 2.6)), Vector3(0, -0.585, 0))
	for k in 4:
		var a := TAU * float(k) / 4.0
		var d := Vector3(cos(a), 0, sin(a))
		_tube(_bez(Vector3(0, -0.54, 0) + d * 0.026, Vector3(0, -0.59, 0) + d * 0.06, Vector3(0, -0.655, 0) + d * 0.004, 8), 0.004, 5, gold)
		_put(_cone(0.006, 0.026, gold), Vector3(0, -0.585, 0) + d * 0.058, Vector3(sin(a) * 90.0, 0, -cos(a) * 90.0))
	_put(_hoop(0.045, 0.006, 0.005, gold), Vector3(0, -0.585, 0))
