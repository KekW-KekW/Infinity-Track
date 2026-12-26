extends RefCounted
## Tiny code-built 3D models of the totems, for relic_visual_attachments.gd (the totems Space Nomad wears, and the minis
## that float around them). Pure visuals: nothing here touches what a totem does.
##
## Every totem id has a function _m_<id>(o, c, r) that builds its model under the node `o`, tinted with the totem's colour
## `c`. All sizes are in Space Nomad's rig units (the model is ~0.985 tall before the scene scales it 1.8x).
##
## Frames a model is built in (MODELS[id]["sockets"] lists where it may be worn, best place first; see worn_socket_map):
##   surface sockets   origin on the body's surface, +Z points away from the body, +Y is up along the body
##   mount sockets     (shoulders, helmet crest) origin on the surface, +Y points away from it, +Z is forward
##   wrap sockets      ("wrap": true) origin on the limb's axis, +Y runs up the limb, `r` is the limb's radius
##   crown / foot      origin at the helmet's crown seat (r = seat radius) / the middle of the footprint
## A model with an empty socket list is never worn: it floats. So does any model whose sockets are all taken.

const RelicFx := preload("res://scripts/relics_poc/relic_fx.gd")

const ZR := Vector3(90.0, 0.0, 0.0) # turns a mesh built along +Y so it points along +Z

## id -> {"sockets": [...], "wrap": built around a limb}. "a+b" in a socket list means the model is worn on both at once.
const MODELS := {
	"lasso": {"sockets": ["hip_r", "hip_l", "belt_back"]},
	"ice": {"sockets": []},
	"fire": {"sockets": []},
	"corrosive": {"sockets": ["thigh_l", "hip_l", "thigh_r"]},
	"gasoline": {"sockets": ["back_low", "belt_back", "hip_l"]},
	"water_cannon": {"sockets": ["shoulder_l", "shoulder_r"]},
	"pocket_buckshot": {"sockets": ["thigh_r", "thigh_l", "belt_front"]},
	"volleyball": {"sockets": []},
	"frost_crown": {"sockets": ["head_top"]},
	"vines": {"sockets": ["shin_l", "shin_r", "forearm_l"], "wrap": true},
	"cyborg_statue": {"sockets": []},
	"proto_arm": {"sockets": ["forearm_r", "forearm_l"], "wrap": true},
	"shovel": {"sockets": ["back_r", "back_l", "back_low"]},
	"raygun": {"sockets": ["hip_l", "thigh_l", "hip_r"]},
	"throwing_knife": {"sockets": ["arm_l", "thigh_l", "arm_r"]},
	"throwing_axe": {"sockets": ["belt_back", "back_low", "hip_r"]},
	# SURGE
	"capacitor_core": {"sockets": ["chest", "back", "belt_front"]},
	"twin_barrel_vent": {"sockets": ["shoulder_r", "shoulder_l"]},
	"sawtooth_gear": {"sockets": ["belt_front", "chest", "hip_r"]},
	"arc_pylon": {"sockets": []},
	"thruster_coil": {"sockets": ["shin_r", "shin_l"], "wrap": true},
	# LORD OF SNOW
	"permafrost_shard": {"sockets": ["brow", "head_l", "head_r"]},
	"throne_rune": {"sockets": []},
	"glacial_halberd": {"sockets": ["back_l", "back_r", "back"]},
	"rime_mantle": {"sockets": ["shoulder_l", "shoulder_r"]},
	"subzero_heartstone": {"sockets": ["chest", "collar", "belt_front"]},
	# CINDERMAW ENGINE 13
	"boiler_valve": {"sockets": ["belt_back", "hip_l", "back_low"]},
	"claw_piston": {"sockets": ["forearm_l", "forearm_r"], "wrap": true},
	"optical_lens": {"sockets": ["visor_r", "visor_l"]},
	"cinder_injector": {"sockets": ["back", "back_low"]},
	"cowcatcher": {"sockets": ["shin_r", "shin_l"], "wrap": true},
	# BLACK KNIGHT
	"aegis_buckler": {"sockets": ["forearm_l", "forearm_r"], "wrap": true},
	"dread_plume": {"sockets": ["head_crest"]},
	"iron_spur": {"sockets": ["heel_r", "heel_l"]},
	"ashen_pommel": {"sockets": ["hip_r", "hip_l", "belt_front"]},
	"oathbound_seal": {"sockets": ["collar", "chest", "belt_front"]},
	# UNDEAD DEMON
	"abyssal_greataxe": {"sockets": ["arm_r", "arm_l", "back_low"]},
	"canal_idol": {"sockets": []},
	"flagstone_shard": {"sockets": []},
	"wing_membrane": {"sockets": ["back", "back_low"]},
	"warden_chains": {"sockets": ["forearm_r", "forearm_l", "shin_l"], "wrap": true},
	# MUTANT ZOMBIE
	"cryo_spine": {"sockets": ["back_low", "back"]},
	"crystal_gauntlet": {"sockets": ["hand_l", "hand_r"]},
	"street_talisman": {"sockets": ["hip_l", "hip_r", "belt_front"]},
	"skull_visor": {"sockets": ["brow", "head_back"]},
	"rubble_soles": {"sockets": ["foot_l+foot_r"]},
	# CYBORG PIRATE CAPTAIN
	"corsair_monocle": {"sockets": ["visor_l", "visor_r"]},
	"cutlass_core": {"sockets": ["hand_r", "forearm_r", "hand_l"]},
	"scrap_trigger": {"sockets": ["forearm_l", "forearm_r"], "wrap": true},
	"peg_leg_spring": {"sockets": ["shin_l", "shin_r"], "wrap": true},
	"bounty_compass": {"sockets": ["belt_front", "hip_l", "chest"]},
	# YETI
	"wind_totem": {"sockets": []},
	"frost_fang": {"sockets": ["collar", "chest"]},
	"knuckle_duster": {"sockets": ["hand_r", "hand_l"]},
	"survival_pelt": {"sockets": ["shoulder_r", "shoulder_l"]},
	"permafrost_molar": {"sockets": ["hip_r", "hip_l", "thigh_r"]},
	# BARK SENTINEL
	"root_seed": {"sockets": []},
	"bark_plate": {"sockets": ["chest", "arm_l", "arm_r"]},
	"spore_sac": {"sockets": ["hip_l", "back_low", "hip_r"]},
	"canopy_prism": {"sockets": []},
	"vine_whip": {"sockets": ["hip_l", "hip_r", "belt_back"]},
}

var _mats: Dictionary = {}
var _shaders: Dictionary = {}
var _detail: NoiseTexture2D

func has_model(id: String) -> bool:
	return MODELS.has(id) and has_method("_m_" + id)

func sockets_of(id: String) -> Array:
	var d: Dictionary = MODELS.get(id, {})
	return d.get("sockets", [])

func is_wrap(id: String) -> bool:
	var d: Dictionary = MODELS.get(id, {})
	return bool(d.get("wrap", false))

## The totem's own model, built around the origin of a new node. `r` is the socket's radius (0 when floating).
func build(id: String, col: Color, r: float) -> Node3D:
	var o := Node3D.new()
	o.name = "Totem_" + id
	call("_m_" + id, o, col, r)
	return o

## Stand-in for a totem with no model of its own: a faceted core in a gyro cage, tinted to the totem. Boss totems
## (the rarer kind) get a second ring and a gold collar.
func build_core(id: String, col: Color, boss: bool) -> Node3D:
	var o := Node3D.new()
	o.name = "TotemCore_" + id
	var parts := [[shard(0.05, 0.024, 6, 0.999, 0.05), Transform3D.IDENTITY], [shard(0.05, 0.024, 6, 0.999, 0.05), Transform3D(Basis(Vector3.RIGHT, PI), Vector3.ZERO)]]
	add(o, merge(parts), crystal(col, 1.8))
	add(o, tor(0.05, 0.003), steel(), Vector3.ZERO, Vector3(20.0, 0.0, 0.0)).set_meta("tv_spin", Vector3(0.0, 90.0, 0.0))
	add(o, tor(0.043, 0.0022), glow(col, 2.4), Vector3.ZERO, Vector3(90.0, 0.0, 30.0)).set_meta("tv_spin", Vector3(0.0, 0.0, -130.0))
	if boss:
		add(o, tor(0.058, 0.003), brass(), Vector3.ZERO, Vector3(70.0, 40.0, 0.0)).set_meta("tv_spin", Vector3(60.0, 0.0, 0.0))
		for i in 4:
			var a := TAU * float(i) / 4.0
			add(o, sph(0.006), glow(col, 3.0), Vector3(cos(a) * 0.03, 0.0, sin(a) * 0.03))
	add(o, sph(0.04), aura(col, 0.6))
	return o

## Soft additive glow card behind a floating totem.
func halo_quad(col: Color, size: float, strength: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	mi.mesh = q
	mi.material_override = _halo(col, strength)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# ---------------------------------------------------------------- materials (shared, cached)

func _detail_tex() -> Texture2D:
	if _detail == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.frequency = 0.07
		_detail = NoiseTexture2D.new()
		_detail.width = 128
		_detail.height = 128
		_detail.seamless = true
		_detail.as_normal_map = true
		_detail.bump_strength = 7.0
		_detail.noise = n
	return _detail

func _std(key: String, col: Color, rough: float, metal: float, emis: Color = Color.BLACK, energy: float = 0.0, detail: bool = false) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.rim_enabled = true
	m.rim = 0.4
	m.rim_tint = 0.35
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emis
		m.emission_energy_multiplier = energy
	if detail:
		m.normal_enabled = true
		m.normal_texture = _detail_tex()
		m.normal_scale = 0.8
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 16.0
	_mats[key] = m
	return m

func steel() -> StandardMaterial3D:
	return _std("steel", Color(0.15, 0.17, 0.22), 0.36, 0.9)

func chrome() -> StandardMaterial3D:
	return _std("chrome", Color(0.68, 0.72, 0.78), 0.2, 1.0)

func brass() -> StandardMaterial3D:
	return _std("brass", Color(0.78, 0.58, 0.24), 0.3, 1.0, Color(0.9, 0.6, 0.2), 0.12)

## Anodized metal in the totem's colour, lit a little from inside.
func alloy(col: Color, emis: float = 0.35) -> StandardMaterial3D:
	return _std("alloy:%s:%.2f" % [col.to_html(false), emis], col.darkened(0.35), 0.32, 0.75, col, emis)

func glow(col: Color, energy: float = 2.4) -> StandardMaterial3D:
	return _std("glow:%s:%.2f" % [col.to_html(false), energy], col, 0.4, 0.0, col, energy)

## Rough, non-metal surface (stone, bone, leather, bark, fur) with a cellular detail normal.
func matte(col: Color, rough: float = 0.8, detail: bool = true) -> StandardMaterial3D:
	return _std("matte:%s:%.2f:%s" % [col.to_html(false), rough, detail], col, rough, 0.0, Color.BLACK, 0.0, detail)

func _shader(key: String, code: String) -> Shader:
	if not _shaders.has(key):
		var sh := Shader.new()
		sh.code = code
		_shaders[key] = sh
	return _shaders[key] as Shader

## Faceted crystal / glass: glossy, glowing at grazing angles, with slow light bands running through it.
func crystal(col: Color, strength: float = 1.4) -> ShaderMaterial:
	var key := "crystal:%s:%.2f" % [col.to_html(false), strength]
	if _mats.has(key):
		return _mats[key] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = _shader("crystal", """shader_type spatial;
render_mode cull_disabled;
uniform vec3 tint : source_color = vec3(0.5, 0.9, 1.0);
uniform float strength = 1.4;
varying vec3 lp;
void vertex() {
	lp = VERTEX;
}
void fragment() {
	float f = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.0);
	float band = 0.5 + 0.5 * sin((lp.y + lp.x * 0.4) * 110.0 + TIME * 1.7);
	ALBEDO = mix(tint * 0.4, vec3(1.0), f * 0.55);
	METALLIC = 0.15;
	ROUGHNESS = 0.1;
	SPECULAR = 0.9;
	EMISSION = tint * (0.3 + f * strength + band * 0.16);
}
""")
	m.set_shader_parameter("tint", col)
	m.set_shader_parameter("strength", strength)
	_mats[key] = m
	return m

## Additive energy shell that is brightest at its silhouette.
func aura(col: Color, strength: float = 0.8) -> ShaderMaterial:
	var key := "aura:%s:%.2f" % [col.to_html(false), strength]
	if _mats.has(key):
		return _mats[key] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = _shader("aura", """shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;
uniform vec3 tint : source_color = vec3(0.5, 0.9, 1.0);
uniform float strength = 0.8;
void fragment() {
	float f = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.4);
	float p = 0.82 + 0.18 * sin(TIME * 2.6);
	ALBEDO = tint * f * strength * p;
	ALPHA = clamp(f * strength * p, 0.0, 1.0);
}
""")
	m.set_shader_parameter("tint", col)
	m.set_shader_parameter("strength", strength)
	_mats[key] = m
	return m

func _halo(col: Color, strength: float) -> ShaderMaterial:
	var key := "halo:%s:%.2f" % [col.to_html(false), strength]
	if _mats.has(key):
		return _mats[key] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = _shader("halo", """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec3 tint : source_color = vec3(0.5, 0.9, 1.0);
uniform float strength = 0.5;
void vertex() {
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * sc.x, INV_VIEW_MATRIX[1] * sc.y, INV_VIEW_MATRIX[2] * sc.z, MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment() {
	float d = clamp(1.0 - length(UV - 0.5) * 2.0, 0.0, 1.0);
	float a = d * d * d * strength * (0.85 + 0.15 * sin(TIME * 2.3));
	ALBEDO = tint * a;
	ALPHA = a;
}
""")
	m.set_shader_parameter("tint", col)
	m.set_shader_parameter("strength", strength)
	_mats[key] = m
	return m

# ---------------------------------------------------------------- mesh kit

func add(p: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(mi)
	return mi

func grp(p: Node3D, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	g.rotation_degrees = rot
	p.add_child(g)
	return g

func P2(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var i := 0
	while i + 1 < a.size():
		out.append(Vector2(float(a[i]), float(a[i + 1])))
		i += 2
	return out

func P3(a: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var i := 0
	while i + 2 < a.size():
		out.append(Vector3(float(a[i]), float(a[i + 1]), float(a[i + 2])))
		i += 3
	return out

func sph(r: float, squash: float = 1.0) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0 * squash
	m.radial_segments = 16
	m.rings = 8
	return m

func cyl(r_top: float, r_bottom: float, h: float, sides: int = 14) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r_top
	m.bottom_radius = r_bottom
	m.height = h
	m.radial_segments = sides
	m.rings = 1
	return m

func tor(ring: float, thick: float, segs: int = 24) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = maxf(ring - thick, 0.0005)
	m.outer_radius = ring + thick
	m.rings = segs
	m.ring_segments = 8
	return m

func cap(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = maxf(h, r * 2.0)
	m.radial_segments = 12
	m.rings = 4
	return m

## Surface of revolution around Y. `profile` = (radius, height) pairs from bottom to top.
func lathe(profile: PackedVector2Array, segs: int = 16) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := profile.size()
	for s in segs + 1:
		var a := TAU * float(s) / float(segs)
		for i in n:
			st.set_uv(Vector2(float(s) / float(segs), float(i) / float(n - 1)))
			st.add_vertex(Vector3(cos(a) * profile[i].x, profile[i].y, sin(a) * profile[i].x))
	for s in segs:
		for i in n - 1:
			var a0 := s * n + i
			var a1 := (s + 1) * n + i
			st.add_index(a0)
			st.add_index(a1)
			st.add_index(a0 + 1)
			st.add_index(a1)
			st.add_index(a1 + 1)
			st.add_index(a0 + 1)
	st.generate_normals()
	return st.commit()

## Round tube along a polyline, r0 at the start to r1 at the end (r1 = 0 closes it to a point). `bulge` fattens the middle.
func tube(pts: PackedVector3Array, r0: float, r1: float = -1.0, sides: int = 6, bulge: float = 0.0) -> ArrayMesh:
	if r1 < 0.0:
		r1 = r0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	var px := Vector3.ZERO
	for i in n:
		var t := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var x := px - t * px.dot(t)
		if x.length_squared() < 0.0001:
			x = t.cross(Vector3.UP)
		if x.length_squared() < 0.0001:
			x = t.cross(Vector3.RIGHT)
		x = x.normalized()
		px = x
		var y := t.cross(x)
		var f := float(i) / float(maxi(n - 1, 1))
		var r := lerpf(r0, r1, f) * (1.0 + bulge * sin(PI * f))
		for s in sides + 1:
			var a := TAU * float(s) / float(sides)
			st.set_uv(Vector2(float(s) / float(sides), f))
			st.add_vertex(pts[i] + (x * cos(a) + y * sin(a)) * r)
	var w := sides + 1
	for i in n - 1:
		for s in sides:
			var a0 := i * w + s
			var a1 := (i + 1) * w + s
			st.add_index(a0)
			st.add_index(a0 + 1)
			st.add_index(a1)
			st.add_index(a0 + 1)
			st.add_index(a1 + 1)
			st.add_index(a1)
	st.generate_normals()
	return st.commit()

## Faceted crystal standing on the origin: a narrow foot, widest at `belly` of its height, then a point.
func shard(h: float, r: float, sides: int = 6, belly: float = 0.3, foot: float = 0.45) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var tip := Vector3(0.0, h, 0.0)
	for s in sides:
		var a0 := TAU * float(s) / float(sides)
		var a1 := TAU * float(s + 1) / float(sides)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var b0 := d0 * r * foot
		var b1 := d1 * r * foot
		var m0 := d0 * r + Vector3(0.0, h * belly, 0.0)
		var m1 := d1 * r + Vector3(0.0, h * belly, 0.0)
		for v: Vector3 in [Vector3.ZERO, b0, b1, b0, m0, m1, b0, m1, b1, m0, tip, m1]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()

## Flat prism: the 2D outline `poly` (XY) made `depth` thick along Z, hard edged.
func ext(poly: PackedVector2Array, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var tris := Geometry2D.triangulate_polygon(poly)
	var h := depth * 0.5
	var i := 0
	while i + 2 < tris.size():
		var a: Vector2 = poly[tris[i]]
		var b: Vector2 = poly[tris[i + 1]]
		var c: Vector2 = poly[tris[i + 2]]
		for v: Vector3 in [Vector3(a.x, a.y, h), Vector3(b.x, b.y, h), Vector3(c.x, c.y, h), Vector3(c.x, c.y, -h), Vector3(b.x, b.y, -h), Vector3(a.x, a.y, -h)]:
			st.add_vertex(v)
		i += 3
	var n := poly.size()
	for k in n:
		var p: Vector2 = poly[k]
		var q: Vector2 = poly[(k + 1) % n]
		for v: Vector3 in [Vector3(p.x, p.y, h), Vector3(q.x, q.y, -h), Vector3(q.x, q.y, h), Vector3(p.x, p.y, h), Vector3(p.x, p.y, -h), Vector3(q.x, q.y, -h)]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()

## One mesh out of many: parts = [[mesh, Transform3D], ...].
func merge(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Array in parts:
		st.append_from(p[0] as Mesh, 0, p[1] as Transform3D)
	return st.commit()

## Rectangle w x h with its corners cut by c.
func rrect(w: float, h: float, c: float) -> PackedVector2Array:
	var x := w * 0.5
	var y := h * 0.5
	return P2([-x + c, -y, x - c, -y, x, -y + c, x, y - c, x - c, y, -x + c, y, -x, y - c, -x, -y + c])

func gear_poly(teeth: int, r_out: float, r_root: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var step := TAU / float(teeth)
	for i in teeth:
		var a := step * float(i)
		out.append(Vector2(cos(a), sin(a)) * r_root)
		out.append(Vector2(cos(a + step * 0.22), sin(a + step * 0.22)) * r_out)
		out.append(Vector2(cos(a + step * 0.5), sin(a + step * 0.5)) * r_out)
		out.append(Vector2(cos(a + step * 0.72), sin(a + step * 0.72)) * r_root)
	return out

## Spiral around Y, centred on the origin: `turns` (negative = the other way) over height h.
func helix(r: float, h: float, turns: float, n: int = 40, phase: float = 0.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n + 1:
		var f := float(i) / float(n)
		var a := TAU * turns * f + phase
		out.append(Vector3(sin(a) * r, -h * 0.5 + h * f, cos(a) * r))
	return out

## Arc in the XY plane around the origin, from a0 to a1 degrees (0 = +X, 90 = +Y).
func arc(r: float, a0: float, a1: float, n: int = 12, z: float = 0.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n + 1:
		var a := deg_to_rad(lerpf(a0, a1, float(i) / float(n)))
		out.append(Vector3(cos(a) * r, sin(a) * r, z))
	return out

func band(o: Node3D, r: float, y: float, mat: Material, thick: float = 0.005) -> MeshInstance3D:
	return add(o, tor(r, thick), mat, Vector3(0.0, y, 0.0))

func _leather() -> StandardMaterial3D:
	return matte(Color(0.16, 0.11, 0.08), 0.7)

func _bone() -> StandardMaterial3D:
	return matte(Color(0.86, 0.82, 0.7), 0.55)

func _stone() -> StandardMaterial3D:
	return matte(Color(0.3, 0.32, 0.36), 0.9)

# ================================================================ the 16 totems

func _m_lasso(o: Node3D, c: Color, _r: float) -> void:
	var rope := alloy(c, 1.2)
	var parts := []
	for i in 4:
		parts.append([tor(0.036 - 0.0015 * i, 0.0052), Transform3D(Basis(Vector3.RIGHT, PI * 0.5 + 0.07 * (i % 2)), Vector3(0.0, -0.026, 0.008 + 0.0085 * i))])
	add(o, merge(parts), rope)
	add(o, tube(P3([0, 0.016, 0.002, 0, 0.022, 0.03, 0, 0.004, 0.046, 0, -0.004, 0.04]), 0.0045), _leather()) # belt keeper
	add(o, cyl(0.006, 0.006, 0.014, 8), brass(), Vector3(0.0, 0.02, 0.03), ZR)
	add(o, sph(0.0095), glow(c, 3.0), Vector3(0.03, -0.052, 0.026)) # honda knot
	add(o, tube(P3([0.03, -0.052, 0.026, 0.037, -0.076, 0.02, 0.03, -0.097, 0.027]), 0.0046, 0.0018), rope)

func _m_ice(o: Node3D, c: Color, _r: float) -> void:
	var parts := [[shard(0.115, 0.022), Transform3D(Basis.IDENTITY, Vector3(0.0, -0.05, 0.0))]]
	for i in 5:
		var b := Basis(Vector3.UP, TAU * float(i) / 5.0 + 0.4) * Basis(Vector3.RIGHT, deg_to_rad(30.0 + 9.0 * (i % 2)))
		parts.append([shard(0.06 + 0.012 * (i % 3), 0.014), Transform3D(b, Vector3(0.0, -0.046, 0.0) + b.z * 0.006)])
	add(o, merge(parts), crystal(c))
	add(o, lathe(P2([0.0, -0.064, 0.03, -0.06, 0.035, -0.05, 0.023, -0.042, 0.0, -0.042]), 10), steel()) # rimed socket
	add(o, tor(0.035, 0.003), glow(c, 2.4), Vector3(0.0, -0.051, 0.0))
	add(o, sph(0.062), aura(c, 0.45))

func _m_fire(o: Node3D, c: Color, _r: float) -> void:
	add(o, lathe(P2([0.0, -0.062, 0.026, -0.058, 0.04, -0.042, 0.037, -0.032, 0.03, -0.036, 0.0, -0.038]), 12), steel()) # brazier cup
	add(o, tor(0.039, 0.004), alloy(c, 0.9), Vector3(0.0, -0.035, 0.0))
	var parts := []
	for i in 6:
		var a := TAU * float(i) / 6.0
		var s := 0.8 + 0.28 * (i % 2)
		var px := cos(a) * 0.016
		var pz := sin(a) * 0.016
		parts.append([tube(P3([px, -0.036, pz, px * 1.7, -0.006 * s, pz * 1.7, px * 0.9, 0.03 * s, pz * 0.9, 0.0, 0.064 * s, 0.0]), 0.008, 0.0, 6, 0.7), Transform3D.IDENTITY])
	add(o, merge(parts), glow(c, 2.6))
	add(o, tube(P3([0, -0.036, 0, 0.004, 0.0, 0.002, -0.003, 0.036, 0, 0, 0.078, 0]), 0.009, 0.0, 6, 0.8), glow(Color(1.0, 0.86, 0.38), 3.4))
	add(o, sph(0.056), aura(c, 0.55), Vector3(0.0, 0.006, 0.0))

func _m_corrosive(o: Node3D, c: Color, _r: float) -> void:
	add(o, ext(rrect(0.044, 0.088, 0.008), 0.005), _leather(), Vector3(0.0, 0.0, 0.0025))
	for i in 2:
		var x := -0.011 + 0.022 * i
		add(o, cap(0.0085, 0.06), crystal(c, 1.9), Vector3(x, 0.0, 0.0145))
		add(o, cyl(0.0096, 0.0096, 0.012, 10), steel(), Vector3(x, 0.031, 0.0145))
		add(o, cyl(0.005, 0.007, 0.008, 8), chrome(), Vector3(x, 0.041, 0.0145))
		add(o, sph(0.0046), glow(c, 3.0), Vector3(x, -0.035, 0.0145))
	add(o, cyl(0.0038, 0.0038, 0.048, 6), steel(), Vector3(0.0, -0.012, 0.024), Vector3(0.0, 0.0, 90.0))

func _m_gasoline(o: Node3D, c: Color, _r: float) -> void:
	var body := alloy(c, 0.12)
	add(o, ext(rrect(0.076, 0.096, 0.014), 0.034), body, Vector3(0.0, 0.0, 0.019))
	add(o, ext(rrect(0.058, 0.078, 0.01), 0.004), steel(), Vector3(0.0, 0.0, 0.0365))
	for z: float in [38.0, -38.0]: # the pressed X of a jerry can
		add(o, cyl(0.0032, 0.0032, 0.086, 6), body, Vector3(0.0, 0.0, 0.0395), Vector3(0.0, 0.0, z))
	add(o, cyl(0.009, 0.011, 0.022, 10), steel(), Vector3(0.021, 0.058, 0.019))
	add(o, cyl(0.011, 0.011, 0.007, 10), glow(c, 2.2), Vector3(0.021, 0.072, 0.019))
	add(o, tube(P3([-0.03, 0.046, 0.019, -0.03, 0.066, 0.019, -0.002, 0.066, 0.019, -0.002, 0.046, 0.019]), 0.004), steel())
	add(o, ext(rrect(0.007, 0.05, 0.002), 0.003), glow(c, 2.6), Vector3(0.031, -0.008, 0.038))

func _m_water_cannon(o: Node3D, c: Color, _r: float) -> void:
	add(o, cyl(0.03, 0.037, 0.012, 12), steel(), Vector3(0.0, 0.006, 0.0))
	add(o, sph(0.02), alloy(c, 0.3), Vector3(0.0, 0.026, 0.0))
	var g := grp(o, Vector3(0.0, 0.036, 0.0), Vector3(-8.0, 0.0, 0.0))
	add(g, lathe(P2([0.0, -0.036, 0.014, -0.036, 0.019, -0.029, 0.019, -0.005, 0.013, 0.0, 0.013, 0.05, 0.017, 0.054, 0.017, 0.066, 0.011, 0.068, 0.0, 0.058]), 14), steel(), Vector3.ZERO, ZR)
	add(g, tor(0.016, 0.003), glow(c, 2.8), Vector3(0.0, 0.0, 0.061), ZR)
	for z: float in [0.018, 0.034]:
		add(g, tor(0.0145, 0.0026), alloy(c, 0.7), Vector3(0.0, 0.0, z), ZR)
	add(g, sph(0.019), crystal(c, 1.2), Vector3(0.0, 0.014, -0.03)) # water tank
	add(g, tube(P3([0, 0.024, -0.02, 0, 0.032, -0.004, 0, 0.016, 0.008]), 0.003), chrome())

func _m_pocket_buckshot(o: Node3D, c: Color, _r: float) -> void:
	add(o, ext(rrect(0.088, 0.038, 0.006), 0.005), _leather(), Vector3(0.0, 0.0, 0.0025))
	for i in 4:
		var x := -0.03 + 0.02 * i
		add(o, cyl(0.0078, 0.0078, 0.03, 10), matte(Color(0.62, 0.1, 0.08), 0.5, false), Vector3(x, 0.006, 0.0125))
		add(o, cyl(0.0084, 0.0084, 0.01, 10), brass(), Vector3(x, -0.014, 0.0125))
		add(o, cyl(0.006, 0.0079, 0.004, 10), glow(c, 2.2), Vector3(x, 0.023, 0.0125))
	add(o, cyl(0.0034, 0.0034, 0.086, 6), steel(), Vector3(0.0, 0.002, 0.0215), Vector3(0.0, 0.0, 90.0))

func _m_volleyball(o: Node3D, c: Color, _r: float) -> void:
	var m: ShaderMaterial = RelicFx.orb_material()
	m.set_shader_parameter("charge", 0.45)
	add(o, sph(0.042), m).set_meta("tv_spin", Vector3(40.0, 0.0, 25.0))
	add(o, tor(0.057, 0.0026), glow(c, 2.6), Vector3.ZERO, Vector3(70.0, 0.0, 20.0)).set_meta("tv_spin", Vector3(0.0, 0.0, 150.0))
	add(o, sph(0.052), aura(c, 0.5))

func _m_frost_crown(o: Node3D, c: Color, r: float) -> void:
	if r <= 0.0:
		r = 0.06
	add(o, lathe(P2([r + 0.002, -0.012, r + 0.007, -0.008, r + 0.006, 0.008, r + 0.001, 0.012, r - 0.003, 0.008, r - 0.003, -0.01, r + 0.002, -0.012]), 28), chrome())
	band(o, r + 0.0068, 0.0, glow(c, 2.6), 0.0022)
	var parts := []
	for i in 10:
		var a := TAU * float(i) / 10.0
		var big := i % 2 == 0
		var b := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, deg_to_rad(15.0))
		parts.append([shard(0.046 if big else 0.03, 0.011 if big else 0.008, 5), Transform3D(b, Vector3(sin(a), 0.0, cos(a)) * (r + 0.002) + Vector3(0.0, 0.004, 0.0))])
	add(o, merge(parts), crystal(c))
	add(o, sph(0.0085), glow(c, 3.2), Vector3(0.0, 0.0, r + 0.009))

func _m_vines(o: Node3D, c: Color, r: float) -> void:
	add(o, tube(helix(r + 0.006, 0.15, 3.2, 48), 0.007, 0.0035, 6), matte(Color(0.17, 0.3, 0.1), 0.75))
	add(o, tube(helix(r + 0.005, 0.13, -2.4, 40, 1.0), 0.0045, 0.002, 5), matte(Color(0.1, 0.22, 0.08), 0.75))
	var leaf := ext(P2([0, 0, 0.009, 0.009, 0.006, 0.022, 0, 0.033, -0.006, 0.022, -0.009, 0.009]), 0.0025)
	var parts := []
	for i in 8:
		var f := (float(i) + 0.4) / 8.0
		var a := TAU * 3.2 * f
		var b := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, deg_to_rad(40.0 + 28.0 * (i % 2)))
		parts.append([leaf, Transform3D(b, Vector3(sin(a), 0.0, cos(a)) * (r + 0.011) + Vector3(0.0, -0.075 + 0.15 * f, 0.0))])
	add(o, merge(parts), alloy(c, 0.25))
	for i in 3:
		var a := TAU * 3.2 * (0.2 + 0.3 * i)
		add(o, sph(0.006), glow(Color(0.35, 1.0, 0.1), 2.8), Vector3(sin(a) * (r + 0.014), -0.045 + 0.045 * i, cos(a) * (r + 0.014)))

func _m_cyborg_statue(o: Node3D, c: Color, _r: float) -> void:
	add(o, lathe(P2([0.0, -0.072, 0.034, -0.072, 0.037, -0.064, 0.029, -0.06, 0.027, -0.048, 0.031, -0.044, 0.0, -0.044]), 8), steel()) # plinth
	band(o, 0.03, -0.054, glow(c, 2.0), 0.0022)
	add(o, lathe(P2([0.0, -0.044, 0.016, -0.044, 0.02, -0.03, 0.03, -0.012, 0.034, 0.004, 0.03, 0.014, 0.012, 0.02, 0.009, 0.03, 0.0, 0.03]), 12), brass(), Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 1.0, 0.68))
	add(o, sph(0.017, 1.15), brass(), Vector3(0.0, 0.046, 0.0))
	add(o, sph(0.0125, 1.1), steel(), Vector3(-0.007, 0.047, 0.004)) # cyborg half of the face
	add(o, ext(rrect(0.026, 0.006, 0.002), 0.004), glow(Color(0.25, 0.9, 1.0), 3.0), Vector3(0.0, 0.049, 0.0155))
	for sx: float in [-1.0, 1.0]:
		add(o, sph(0.012, 0.8), steel(), Vector3(0.031 * sx, 0.012, 0.0))
	add(o, sph(0.005), glow(c, 3.0), Vector3(0.0, -0.004, 0.0215))
	add(o, cyl(0.0012, 0.0012, 0.024, 5), chrome(), Vector3(-0.012, 0.07, 0.0))

func _m_proto_arm(o: Node3D, c: Color, r: float) -> void:
	var a := alloy(c, 0.5)
	add(o, lathe(P2([r + 0.003, -0.06, r + 0.011, -0.052, r + 0.009, -0.01, r + 0.013, 0.0, r + 0.01, 0.04, r + 0.016, 0.05, r + 0.012, 0.06, r + 0.002, 0.06]), 14), steel())
	band(o, r + 0.0115, -0.054, glow(c, 2.8), 0.003)
	band(o, r + 0.017, 0.05, a, 0.004)
	for sx: float in [-1.0, 1.0]:
		add(o, cyl(0.0055, 0.0055, 0.086, 8), chrome(), Vector3(0.021 * sx, -0.006, r + 0.013))
		add(o, cyl(0.009, 0.009, 0.03, 8), a, Vector3(0.021 * sx, 0.03, r + 0.013))
	add(o, ext(P2([0, 0.05, 0, -0.046, 0.03, -0.02, 0.034, 0.03]), 0.005), a, Vector3(0.0, 0.0, r + 0.008), Vector3(0.0, -90.0, 0.0))
	add(o, cap(0.0065, 0.05), glow(c, 3.0), Vector3(0.0, -0.006, r + 0.019))

func _m_shovel(o: Node3D, c: Color, _r: float) -> void:
	var g := grp(o, Vector3(0.0, 0.0, 0.014), Vector3(0.0, 0.0, 16.0))
	add(g, cyl(0.0055, 0.0055, 0.15, 8), matte(Color(0.32, 0.21, 0.12), 0.7), Vector3(0.0, 0.03, 0.0))
	add(g, tor(0.016, 0.0045, 14), steel(), Vector3(0.0, 0.118, 0.0), ZR)
	add(g, cyl(0.008, 0.0105, 0.03, 8), steel(), Vector3(0.0, -0.05, 0.0))
	add(g, ext(P2([0, -0.14, 0.022, -0.122, 0.028, -0.082, 0.024, -0.062, -0.024, -0.062, -0.028, -0.082, -0.022, -0.122]), 0.004), chrome())
	add(g, ext(P2([0, -0.138, 0.019, -0.122, 0, -0.114, -0.019, -0.122]), 0.0052), glow(c, 2.2))
	add(o, ext(rrect(0.05, 0.012, 0.003), 0.03), _leather(), Vector3(-0.006, 0.02, 0.006), Vector3(0.0, 0.0, 16.0))

func _m_raygun(o: Node3D, c: Color, _r: float) -> void:
	add(o, ext(P2([-0.022, 0.03, 0.022, 0.03, 0.016, -0.05, -0.016, -0.05]), 0.005), _leather(), Vector3(0.0, 0.0, 0.0025)) # holster
	var g := grp(o, Vector3(0.0, 0.0, 0.019))
	add(g, lathe(P2([0.0, 0.03, 0.011, 0.03, 0.017, 0.018, 0.018, 0.004, 0.012, -0.012, 0.009, -0.03, 0.011, -0.034, 0.009, -0.046, 0.0, -0.046]), 12), alloy(c, 0.25))
	for y: float in [-0.016, -0.023, -0.03]:
		band(g, 0.0125, y, chrome(), 0.0022)
	add(g, sph(0.0075), glow(c, 3.2), Vector3(0.0, -0.05, 0.0))
	add(g, ext(P2([-0.004, 0.0, 0.03, 0.006, 0.034, 0.02, 0.002, 0.022]), 0.011), steel(), Vector3(0.0, 0.026, 0.0), Vector3(0.0, -90.0, 0.0)) # grip
	add(g, ext(P2([0, 0, 0.02, -0.012, 0.02, 0.012]), 0.003), alloy(c, 0.8), Vector3(0.0, 0.006, 0.012), Vector3(0.0, -90.0, 0.0)) # fin
	add(g, sph(0.006), glow(Color(1.0, 0.3, 0.9), 2.6), Vector3(0.0, 0.016, 0.017))

func _m_throwing_knife(o: Node3D, c: Color, _r: float) -> void:
	add(o, ext(rrect(0.05, 0.02, 0.004), 0.004), _leather(), Vector3(0.0, 0.012, 0.002))
	for i in 2:
		var x := -0.012 + 0.024 * i
		add(o, ext(P2([-0.008, 0.02, 0.008, 0.02, 0.006, -0.03, 0.0, -0.05, -0.006, -0.03]), 0.007), steel(), Vector3(x, 0.0, 0.006)) # sheath
		add(o, ext(P2([-0.003, -0.03, 0.003, -0.03, 0.0, -0.046]), 0.0075), glow(c, 2.4), Vector3(x, 0.0, 0.006))
		add(o, cyl(0.011, 0.011, 0.003, 4), chrome(), Vector3(x, 0.023, 0.006), Vector3(0.0, 45.0, 0.0), Vector3(1.0, 1.0, 0.45)) # guard
		add(o, cyl(0.0036, 0.0042, 0.03, 8), alloy(c, 0.5), Vector3(x, 0.04, 0.006))
		add(o, tor(0.0065, 0.002, 12), chrome(), Vector3(x, 0.06, 0.006), ZR) # ring pommel

func _m_throwing_axe(o: Node3D, c: Color, _r: float) -> void:
	var g := grp(o, Vector3(0.0, 0.0, 0.012), Vector3(0.0, 0.0, -22.0))
	add(g, tube(P3([0, -0.075, 0, 0.003, -0.02, 0, 0, 0.03, 0, -0.002, 0.07, 0]), 0.0058, 0.0052, 7), matte(Color(0.2, 0.13, 0.1), 0.65))
	for y: float in [-0.066, -0.052, -0.038]:
		band(g, 0.0064, y, alloy(c, 0.9), 0.0016)
	add(g, ext(P2([0.004, 0.072, 0.03, 0.084, 0.046, 0.06, 0.05, 0.03, 0.04, 0.002, 0.026, 0.024, 0.004, 0.034]), 0.006), steel())
	add(g, ext(P2([0.03, 0.084, 0.046, 0.06, 0.05, 0.03, 0.04, 0.002, 0.043, 0.03, 0.04, 0.058]), 0.0072), glow(c, 2.6))
	add(g, ext(P2([-0.004, 0.036, -0.02, 0.05, -0.004, 0.066]), 0.005), steel()) # back spike
	add(g, sph(0.0075), alloy(c, 0.9), Vector3(0.0, -0.079, 0.0))

# ================================================================ SURGE

func _m_capacitor_core(o: Node3D, c: Color, _r: float) -> void:
	add(o, cyl(0.04, 0.046, 0.014, 12), steel(), Vector3(0.0, 0.0, 0.007), ZR)
	add(o, tor(0.034, 0.0045), alloy(c, 0.6), Vector3(0.0, 0.0, 0.015), ZR)
	add(o, sph(0.024, 0.55), glow(c, 3.0), Vector3(0.0, 0.0, 0.014), ZR)
	add(o, sph(0.027, 0.6), crystal(c, 1.0), Vector3(0.0, 0.0, 0.016), ZR)
	for i in 6:
		var a := TAU * float(i) / 6.0
		add(o, cyl(0.0055, 0.0055, 0.016, 8), brass(), Vector3(cos(a) * 0.041, sin(a) * 0.041, 0.012), ZR)
	add(o, tor(0.0285, 0.0018), glow(Color.WHITE, 2.0), Vector3(0.0, 0.0, 0.021), ZR)
	add(o, ext(gear_poly(12, 0.0215, 0.0185), 0.002), chrome(), Vector3(0.0, 0.0, 0.0235)).set_meta("tv_spin", Vector3(0.0, 0.0, 70.0))

func _m_twin_barrel_vent(o: Node3D, c: Color, _r: float) -> void:
	add(o, cyl(0.032, 0.038, 0.012, 10), steel(), Vector3(0.0, 0.006, 0.0))
	add(o, ext(rrect(0.056, 0.03, 0.006), 0.05), alloy(c, 0.2), Vector3(0.0, 0.027, -0.006))
	for sx: float in [-1.0, 1.0]:
		add(o, cyl(0.0105, 0.0105, 0.09, 10), steel(), Vector3(0.014 * sx, 0.03, 0.036), ZR)
		add(o, cyl(0.0125, 0.0125, 0.012, 10), chrome(), Vector3(0.014 * sx, 0.03, 0.076), ZR)
		add(o, cyl(0.0075, 0.0075, 0.004, 10), glow(c, 3.2), Vector3(0.014 * sx, 0.03, 0.0815), ZR)
		for z: float in [0.03, 0.044, 0.058]:
			add(o, tor(0.0112, 0.0018, 12), glow(c, 1.8), Vector3(0.014 * sx, 0.03, z), ZR)
	for i in 4: # heat-sink fins
		add(o, ext(rrect(0.05, 0.02, 0.004), 0.003), chrome(), Vector3(0.0, 0.05, -0.024 + 0.009 * i))

func _m_sawtooth_gear(o: Node3D, c: Color, _r: float) -> void:
	add(o, cyl(0.026, 0.03, 0.006, 10), steel(), Vector3(0.0, 0.0, 0.003), ZR)
	var g := grp(o, Vector3(0.0, 0.0, 0.011))
	g.set_meta("tv_spin", Vector3(0.0, 0.0, -80.0))
	add(g, ext(gear_poly(11, 0.04, 0.03), 0.007), alloy(c, 0.35))
	for i in 5:
		var a := TAU * float(i) / 5.0
		add(g, cyl(0.005, 0.005, 0.0076, 8), steel(), Vector3(cos(a) * 0.02, sin(a) * 0.02, 0.0), ZR)
	add(g, tor(0.0285, 0.0016), glow(c, 2.4), Vector3(0.0, 0.0, 0.0036), ZR)
	add(o, cyl(0.009, 0.011, 0.012, 6), chrome(), Vector3(0.0, 0.0, 0.016), ZR)
	add(o, sph(0.006), glow(c, 3.2), Vector3(0.0, 0.0, 0.022))

func _m_arc_pylon(o: Node3D, c: Color, _r: float) -> void:
	add(o, lathe(P2([0.0, -0.075, 0.008, -0.07, 0.016, -0.04, 0.02, -0.02, 0.012, 0.0, 0.01, 0.036, 0.016, 0.042, 0.012, 0.05, 0.0, 0.05]), 8), steel())
	for y: float in [0.008, 0.02, 0.032]:
		band(o, 0.0125, y, brass(), 0.0028)
	add(o, sph(0.013), glow(c, 3.4), Vector3(0.0, 0.064, 0.0))
	add(o, tor(0.022, 0.0018), glow(c, 2.4), Vector3(0.0, 0.064, 0.0), Vector3(20.0, 0.0, 0.0)).set_meta("tv_spin", Vector3(0.0, 200.0, 0.0))
	for i in 3:
		var a := TAU * float(i) / 3.0
		add(o, ext(P2([0.012, -0.03, 0.04, -0.05, 0.044, -0.03, 0.02, 0.0]), 0.003), alloy(c, 0.5), Vector3.ZERO, Vector3(0.0, rad_to_deg(a), 0.0))
	add(o, sph(0.03), aura(c, 0.6), Vector3(0.0, 0.064, 0.0))

func _m_thruster_coil(o: Node3D, c: Color, r: float) -> void:
	for i in 4:
		band(o, r + 0.007, -0.04 + 0.016 * i, glow(c, 2.2) if i % 2 == 0 else chrome(), 0.0045)
	band(o, r + 0.01, 0.034, steel(), 0.006)
	band(o, r + 0.01, -0.052, steel(), 0.006)
	var g := grp(o, Vector3(0.0, -0.01, -(r + 0.018)), Vector3(18.0, 0.0, 0.0)) # nozzle behind the calf, pointing down and back
	add(g, lathe(P2([0.0, 0.03, 0.009, 0.03, 0.012, 0.012, 0.009, 0.0, 0.019, -0.03, 0.016, -0.03, 0.007, -0.002, 0.0, 0.0]), 10), steel())
	add(g, sph(0.011, 1.5), glow(c, 3.4), Vector3(0.0, -0.016, 0.0))
	add(g, cyl(0.004, 0.012, 0.03, 8), aura(c, 1.2), Vector3(0.0, -0.045, 0.0))

# ================================================================ LORD OF SNOW

func _m_permafrost_shard(o: Node3D, c: Color, _r: float) -> void:
	add(o, cyl(0.016, 0.02, 0.008, 6), chrome(), Vector3(0.0, 0.0, 0.004), ZR)
	var parts := [[shard(0.1, 0.017, 6, 0.22), Transform3D(Basis(Vector3.RIGHT, deg_to_rad(38.0)), Vector3(0.0, 0.0, 0.004))]]
	for sx: float in [-1.0, 1.0]:
		parts.append([shard(0.05, 0.011, 5, 0.25), Transform3D(Basis(Vector3.FORWARD, deg_to_rad(34.0 * sx)) * Basis(Vector3.RIGHT, deg_to_rad(52.0)), Vector3(0.011 * sx, 0.0, 0.004))])
	add(o, merge(parts), crystal(c, 1.7))
	add(o, tor(0.018, 0.0022, 12), glow(c, 2.6), Vector3(0.0, 0.0, 0.008), ZR)

func _m_throne_rune(o: Node3D, c: Color, _r: float) -> void:
	add(o, ext(P2([0, -0.062, 0.03, -0.044, 0.034, 0.03, 0.014, 0.06, -0.016, 0.058, -0.034, 0.028, -0.03, -0.046]), 0.02), _stone())
	var g := glow(c, 3.0)
	for sz: float in [1.0, -1.0]:
		var z := 0.0108 * sz
		add(o, tube(P3([0, -0.04, z, 0, 0.04, z]), 0.0024), g)
		add(o, tube(P3([-0.016, 0.012, z, 0, 0.034, z, 0.016, 0.012, z]), 0.0022), g)
		add(o, tube(P3([-0.014, -0.03, z, 0, -0.012, z, 0.014, -0.03, z]), 0.0022), g)
	add(o, tor(0.05, 0.0016), glow(c, 2.0), Vector3.ZERO, Vector3(78.0, 0.0, 0.0)).set_meta("tv_spin", Vector3(0.0, 0.0, 60.0))
	add(o, sph(0.06), aura(c, 0.4))

func _m_glacial_halberd(o: Node3D, c: Color, _r: float) -> void:
	var g := grp(o, Vector3(0.0, 0.0, 0.014), Vector3(0.0, 0.0, -18.0))
	add(g, cyl(0.005, 0.005, 0.22, 8), steel(), Vector3(0.0, -0.01, 0.0))
	for y: float in [-0.1, -0.06, 0.04]:
		band(g, 0.0058, y, chrome(), 0.0018)
	add(g, ext(P2([0.004, 0.06, 0.03, 0.05, 0.05, 0.075, 0.054, 0.11, 0.04, 0.14, 0.03, 0.112, 0.004, 0.118]), 0.006), crystal(c, 1.6)) # axe blade
	add(g, ext(P2([-0.004, 0.078, -0.03, 0.066, -0.018, 0.092, -0.004, 0.1]), 0.005), chrome()) # hook
	add(g, shard(0.07, 0.009, 4, 0.25), crystal(c, 1.8), Vector3(0.0, 0.1, 0.0)) # spike
	add(g, sph(0.008), glow(c, 2.8), Vector3(0.0, -0.122, 0.0))
	add(o, ext(rrect(0.04, 0.012, 0.003), 0.03), _leather(), Vector3(0.004, -0.02, 0.006), Vector3(0.0, 0.0, -18.0))

func _m_rime_mantle(o: Node3D, c: Color, _r: float) -> void:
	var prof := PackedVector2Array()
	for i in 9: # frosted dome over the shoulder
		var a := deg_to_rad(4.0 + 52.0 * float(8 - i) / 8.0)
		prof.append(Vector2(sin(a) * 0.098, -0.088 + cos(a) * 0.098))
	add(o, lathe(prof, 16), matte(Color(0.82, 0.9, 0.96), 0.45))
	band(o, 0.078, -0.027, chrome(), 0.004)
	var parts := []
	for i in 7:
		var a := deg_to_rad(-90.0 + 180.0 * float(i) / 6.0)
		var b := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, deg_to_rad(62.0 + 10.0 * (i % 2)))
		parts.append([shard(0.045 + 0.016 * (i % 2), 0.009, 5), Transform3D(b, Vector3(sin(a), 0.0, cos(a)) * 0.07 + Vector3(0.0, -0.02, 0.0))])
	add(o, merge(parts), crystal(c, 1.6), Vector3.ZERO, Vector3(0.0, 90.0, 0.0))
	add(o, sph(0.009), glow(c, 3.0), Vector3(0.0, 0.012, 0.0))

func _m_subzero_heartstone(o: Node3D, c: Color, _r: float) -> void:
	add(o, cyl(0.03, 0.034, 0.006, 8), steel(), Vector3(0.0, 0.0, 0.003), ZR)
	var gem := [[shard(0.05, 0.026, 6, 0.62, 0.5), Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0.0, 0.026, 0.0))]]
	add(o, merge(gem), crystal(c, 2.0), Vector3(0.0, 0.0, 0.014), Vector3.ZERO, Vector3(1.0, 1.0, 0.55))
	for i in 4:
		var a := TAU * (float(i) + 0.5) / 4.0
		add(o, tube(P3([cos(a) * 0.03, sin(a) * 0.03, 0.004, cos(a) * 0.027, sin(a) * 0.027, 0.02, cos(a) * 0.018, sin(a) * 0.018, 0.023]), 0.003, 0.0018), chrome())
	add(o, sph(0.009), glow(Color.WHITE, 2.6), Vector3(0.0, 0.004, 0.016))
	add(o, sph(0.036, 0.6), aura(c, 0.7), Vector3(0.0, 0.0, 0.016), ZR)

# ================================================================ CINDERMAW ENGINE 13

func _m_boiler_valve(o: Node3D, c: Color, _r: float) -> void:
	add(o, tube(P3([-0.05, -0.02, 0.012, -0.02, -0.02, 0.012, -0.004, -0.016, 0.012, 0.0, 0.0, 0.012]), 0.009), steel()) # pipe elbow
	add(o, cyl(0.012, 0.012, 0.008, 8), brass(), Vector3(-0.034, -0.02, 0.012), Vector3(0.0, 0.0, 90.0))
	add(o, cyl(0.013, 0.013, 0.012, 10), steel(), Vector3(0.0, 0.0, 0.016), ZR)
	add(o, cyl(0.004, 0.004, 0.022, 8), chrome(), Vector3(0.0, 0.0, 0.03), ZR)
	var g := grp(o, Vector3(0.0, 0.0, 0.04))
	g.set_meta("tv_spin", Vector3(0.0, 0.0, 35.0))
	add(g, tor(0.03, 0.0048), alloy(c, 0.55), Vector3.ZERO, ZR)
	for i in 3:
		add(g, cyl(0.003, 0.003, 0.058, 6), alloy(c, 0.55), Vector3.ZERO, Vector3(0.0, 0.0, 60.0 * i))
	add(g, sph(0.008, 0.7), brass())
	add(o, cyl(0.014, 0.014, 0.008, 12), brass(), Vector3(0.034, 0.03, 0.01), ZR) # pressure gauge
	add(o, cyl(0.0115, 0.0115, 0.0085, 12), glow(c, 2.4), Vector3(0.034, 0.03, 0.0105), ZR)
	add(o, sph(0.006), glow(Color(1.0, 0.8, 0.3), 3.0), Vector3(-0.052, -0.02, 0.012))

func _m_claw_piston(o: Node3D, c: Color, r: float) -> void:
	band(o, r + 0.006, 0.05, steel(), 0.007)
	band(o, r + 0.006, -0.02, steel(), 0.007)
	add(o, cyl(0.014, 0.014, 0.062, 10), alloy(c, 0.35), Vector3(0.0, 0.02, r + 0.018))
	add(o, cyl(0.0065, 0.0065, 0.07, 8), chrome(), Vector3(0.0, -0.03, r + 0.018))
	add(o, tor(0.0145, 0.0026, 12), glow(c, 2.6), Vector3(0.0, 0.05, r + 0.018))
	add(o, cyl(0.011, 0.016, 0.012, 6), steel(), Vector3(0.0, -0.066, r + 0.018)) # knuckle block
	var parts := []
	for i in 3:
		var x := -0.014 + 0.014 * i
		parts.append([tube(P3([x, -0.07, r + 0.02, x * 1.5, -0.094, r + 0.03, x * 1.6, -0.118, r + 0.022, x * 1.3, -0.134, r + 0.006]), 0.0055, 0.0, 6), Transform3D.IDENTITY])
	add(o, merge(parts), chrome())

func _m_optical_lens(o: Node3D, c: Color, _r: float) -> void:
	add(o, cyl(0.024, 0.028, 0.014, 12), steel(), Vector3(0.0, 0.0, 0.007), ZR)
	add(o, tor(0.022, 0.0035), brass(), Vector3(0.0, 0.0, 0.015), ZR)
	add(o, sph(0.019, 0.55), crystal(c, 2.2), Vector3(0.0, 0.0, 0.015), ZR)
	add(o, sph(0.007), glow(c, 3.6), Vector3(0.0, 0.0, 0.019))
	add(o, tor(0.0125, 0.0014, 14), glow(c, 2.2), Vector3(0.0, 0.0, 0.021), ZR)
	add(o, tube(P3([-0.024, 0.0, 0.008, -0.04, 0.004, 0.002, -0.05, 0.004, -0.012]), 0.0038), steel()) # bracket to the helmet's side
	add(o, cyl(0.0045, 0.0045, 0.008, 6), chrome(), Vector3(0.018, 0.02, 0.012), ZR)

func _m_cinder_injector(o: Node3D, c: Color, _r: float) -> void:
	add(o, ext(rrect(0.09, 0.05, 0.01), 0.03), steel(), Vector3(0.0, -0.01, 0.017))
	add(o, ext(rrect(0.07, 0.008, 0.002), 0.004), glow(c, 2.8), Vector3(0.0, -0.016, 0.033))
	for sx: float in [-1.0, 1.0]:
		add(o, lathe(P2([0.013, 0.01, 0.012, 0.09, 0.017, 0.1, 0.019, 0.122, 0.014, 0.126, 0.011, 0.118, 0.0, 0.112]), 10), steel(), Vector3(0.026 * sx, 0.0, 0.02))
		add(o, tor(0.0135, 0.0026, 12), brass(), Vector3(0.026 * sx, 0.06, 0.02))
		add(o, tor(0.0135, 0.0022, 12), glow(c, 2.2), Vector3(0.026 * sx, 0.036, 0.02))
		add(o, sph(0.011, 1.3), glow(Color(1.0, 0.75, 0.3), 3.2), Vector3(0.026 * sx, 0.12, 0.02))
		add(o, sph(0.017, 1.6), aura(c, 1.0), Vector3(0.026 * sx, 0.136, 0.02))

func _m_cowcatcher(o: Node3D, c: Color, r: float) -> void:
	band(o, r + 0.006, 0.05, steel(), 0.007)
	band(o, r + 0.006, -0.05, steel(), 0.006)
	var parts := []
	for i in 7: # wedge grille: bars from the top band fanning down to a pointed prow
		var f := float(i) / 6.0 - 0.5
		var top := Vector3(sin(f * 2.2) * (r + 0.008), 0.05, cos(f * 2.2) * (r + 0.008))
		var bot := Vector3(f * 0.05, -0.055, r + 0.034 - absf(f) * 0.036)
		parts.append([tube(PackedVector3Array([top, top.lerp(bot, 0.5) + Vector3(0.0, 0.0, 0.006), bot]), 0.0042, 0.0036, 6), Transform3D.IDENTITY])
	add(o, merge(parts), alloy(c, 0.3))
	add(o, tube(P3([-0.027, -0.057, r + 0.017, 0.0, -0.057, r + 0.036, 0.027, -0.057, r + 0.017]), 0.0055), steel())
	add(o, sph(0.008), glow(Color(1.0, 0.85, 0.5), 3.4), Vector3(0.0, 0.05, r + 0.013)) # headlamp
	add(o, cyl(0.011, 0.009, 0.006, 10), brass(), Vector3(0.0, 0.05, r + 0.009), ZR)

# ================================================================ BLACK KNIGHT

func _m_aegis_buckler(o: Node3D, c: Color, r: float) -> void:
	band(o, r + 0.005, 0.03, _leather(), 0.006)
	band(o, r + 0.005, -0.03, _leather(), 0.006)
	var g := grp(o, Vector3(0.0, 0.0, r + 0.012), ZR)
	add(g, lathe(P2([0.0, 0.016, 0.02, 0.014, 0.05, 0.006, 0.066, 0.0, 0.07, 0.003, 0.066, 0.007, 0.05, 0.012, 0.02, 0.02, 0.0, 0.022]), 20), steel())
	band(g, 0.068, 0.004, alloy(c, 0.6), 0.0038)
	add(g, lathe(P2([0.0, 0.05, 0.004, 0.036, 0.013, 0.024, 0.016, 0.02, 0.0, 0.02]), 8), chrome()) # boss spike
	band(g, 0.017, 0.021, glow(c, 2.8), 0.002)
	for i in 6:
		var a := TAU * float(i) / 6.0
		add(g, sph(0.0045), glow(c, 2.6), Vector3(cos(a) * 0.052, 0.012, sin(a) * 0.052))
	for i in 3: # corruption cracks
		var a := TAU * float(i) / 3.0 + 0.5
		add(g, tube(P3([cos(a) * 0.02, 0.021, sin(a) * 0.02, cos(a + 0.3) * 0.034, 0.018, sin(a + 0.3) * 0.034, cos(a + 0.1) * 0.047, 0.014, sin(a + 0.1) * 0.047]), 0.0016, 0.0006, 4), glow(c, 3.0))

func _m_dread_plume(o: Node3D, c: Color, _r: float) -> void:
	add(o, ext(P2([-0.05, -0.012, 0.05, -0.014, 0.046, 0.004, 0.02, 0.014, -0.02, 0.014, -0.046, 0.002]), 0.012), steel(), Vector3.ZERO, Vector3(0.0, 90.0, 0.0)) # crest ridge, front to back
	add(o, sph(0.007), glow(c, 3.0), Vector3(0.0, 0.004, 0.05))
	var parts := []
	for i in 9: # plume: feathers rising along the ridge and sweeping back
		var f := float(i) / 8.0
		var z := 0.04 - 0.08 * f
		var h := 0.075 + 0.05 * sin(f * PI)
		for sx: float in [-0.4, 0.4]:
			parts.append([tube(P3([sx * 0.004, 0.008, z, sx * 0.012, h * 0.55, z - 0.01, sx * 0.016, h, z - 0.04 - 0.03 * f, sx * 0.01, h * 0.82, z - 0.085 - 0.04 * f]), 0.0065, 0.0, 5, 0.5), Transform3D.IDENTITY])
	add(o, merge(parts), alloy(c, 0.55))

func _m_iron_spur(o: Node3D, c: Color, _r: float) -> void:
	add(o, tube(P3([0.05, 0.0, -0.05, 0.044, 0.0, -0.01, 0.0, 0.0, 0.006, -0.044, 0.0, -0.01, -0.05, 0.0, -0.05]), 0.0055), steel()) # heel band
	add(o, tube(P3([0, 0, 0.006, 0, 0.004, 0.026, 0, 0.0, 0.04]), 0.005, 0.0036), steel()) # shank
	var g := grp(o, Vector3(0.0, 0.0, 0.05), Vector3(0.0, 90.0, 0.0))
	g.set_meta("tv_spin", Vector3(0.0, 0.0, 220.0))
	add(g, ext(gear_poly(8, 0.02, 0.008), 0.0035), alloy(c, 0.7))
	add(g, cyl(0.004, 0.004, 0.009, 8), chrome(), Vector3.ZERO, ZR)
	for sx: float in [-1.0, 1.0]:
		add(o, sph(0.006), brass(), Vector3(0.05 * sx, 0.0, -0.05))

func _m_ashen_pommel(o: Node3D, c: Color, _r: float) -> void:
	add(o, tube(P3([0, 0.02, 0.002, 0, 0.024, 0.02, 0, 0.006, 0.026, 0, -0.006, 0.02]), 0.004), _leather())
	var g := grp(o, Vector3(0.0, -0.01, 0.02))
	add(g, lathe(P2([0.0, 0.006, 0.006, 0.004, 0.0065, -0.02, 0.012, -0.024, 0.012, -0.03, 0.007, -0.034, 0.018, -0.048, 0.02, -0.06, 0.012, -0.072, 0.0, -0.076]), 10), matte(Color(0.42, 0.42, 0.46), 0.5))
	for y: float in [-0.004, -0.01, -0.016]:
		band(g, 0.0068, y, _leather(), 0.0016)
	band(g, 0.0195, -0.058, alloy(c, 0.7), 0.0024)
	add(g, sph(0.007), glow(c, 3.2), Vector3(0.0, -0.058, 0.017))
	add(g, sph(0.007), glow(c, 3.2), Vector3(0.0, -0.058, -0.017))

func _m_oathbound_seal(o: Node3D, c: Color, _r: float) -> void:
	for sx: float in [-1.0, 1.0]: # ribbon tails
		add(o, ext(P2([-0.008, 0.0, 0.008, 0.0, 0.01, -0.05, 0.002, -0.042, -0.006, -0.052]), 0.002), alloy(c, 0.3), Vector3(0.011 * sx, -0.016, 0.003), Vector3(0.0, 0.0, 14.0 * sx))
	add(o, ext(gear_poly(14, 0.034, 0.03), 0.006), brass(), Vector3(0.0, 0.0, 0.006))
	add(o, cyl(0.026, 0.027, 0.004, 16), steel(), Vector3(0.0, 0.0, 0.0105), ZR)
	add(o, tor(0.0235, 0.002), glow(c, 2.6), Vector3(0.0, 0.0, 0.0125), ZR)
	var g := glow(c, 3.2) # sigil: a sword over a ring
	add(o, tube(P3([0, 0.018, 0.0135, 0, -0.019, 0.0135]), 0.0022, 0.0008, 5), g)
	add(o, tube(P3([-0.009, 0.008, 0.0135, 0.009, 0.008, 0.0135]), 0.002, 0.002, 5), g)
	add(o, tor(0.011, 0.0015, 16), g, Vector3(0.0, -0.003, 0.0135), ZR)

# ================================================================ UNDEAD DEMON

func _m_abyssal_greataxe(o: Node3D, c: Color, _r: float) -> void:
	add(o, ext(P2([-0.034, 0.04, 0.034, 0.04, 0.034, -0.012, 0.0, -0.05, -0.034, -0.012]), 0.006), steel(), Vector3(0.0, 0.0, 0.003))
	add(o, ext(P2([-0.029, 0.035, 0.029, 0.035, 0.029, -0.01, 0.0, -0.043, -0.029, -0.01]), 0.003), matte(Color(0.12, 0.08, 0.16), 0.6, false), Vector3(0.0, 0.0, 0.0065))
	add(o, cyl(0.003, 0.003, 0.07, 6), brass(), Vector3(0.0, -0.002, 0.0095))
	for sx: float in [-1.0, 1.0]:
		add(o, ext(P2([0.003, 0.004, 0.012, 0.0, 0.024, 0.006, 0.027, 0.02, 0.022, 0.032, 0.014, 0.024, 0.003, 0.022]), 0.004), glow(c, 2.4), Vector3(0.0, 0.0, 0.0095), Vector3.ZERO, Vector3(sx, 1.0, 1.0))
	add(o, sph(0.005), glow(c, 3.0), Vector3(0.0, -0.038, 0.009))

func _m_canal_idol(o: Node3D, c: Color, _r: float) -> void:
	var stone := matte(Color(0.3, 0.36, 0.34), 0.9)
	add(o, lathe(P2([0.0, -0.07, 0.03, -0.07, 0.034, -0.056, 0.026, -0.04, 0.03, -0.014, 0.024, 0.006, 0.014, 0.012, 0.0, 0.012]), 9), stone)
	add(o, lathe(P2([0.0, 0.01, 0.018, 0.012, 0.024, 0.03, 0.02, 0.05, 0.01, 0.062, 0.0, 0.064]), 9), stone)
	for sx: float in [-1.0, 1.0]:
		add(o, sph(0.0058), glow(c, 3.4), Vector3(0.009 * sx, 0.037, 0.021))
		add(o, tube(P3([0.024 * sx, -0.012, 0.0, 0.036 * sx, -0.03, 0.012, 0.022 * sx, -0.04, 0.026]), 0.0065, 0.005), stone) # folded arms
	add(o, ext(rrect(0.02, 0.005, 0.001), 0.006), matte(Color(0.1, 0.12, 0.12), 0.9, false), Vector3(0.0, 0.022, 0.02))
	add(o, tor(0.047, 0.0032), crystal(c, 1.6), Vector3(0.0, -0.05, 0.0)).set_meta("tv_spin", Vector3(0.0, 80.0, 0.0))
	add(o, tor(0.04, 0.002), glow(c, 2.0), Vector3(0.0, -0.062, 0.0))
	for i in 3:
		var a := TAU * float(i) / 3.0
		add(o, sph(0.006), matte(Color(0.22, 0.42, 0.2), 0.9), Vector3(cos(a) * 0.026, -0.02 + 0.02 * i, sin(a) * 0.022)) # moss

func _m_flagstone_shard(o: Node3D, c: Color, _r: float) -> void:
	var g := grp(o, Vector3.ZERO, Vector3(18.0, 0.0, 12.0))
	add(g, ext(P2([-0.05, -0.03, -0.01, -0.046, 0.04, -0.034, 0.056, 0.0, 0.03, 0.038, -0.006, 0.026, -0.04, 0.04, -0.058, 0.008]), 0.022), _stone())
	var gl := glow(c, 3.2)
	for sz: float in [1.0, -1.0]:
		var z := 0.0118 * sz
		add(g, tube(P3([-0.04, 0.03, z, -0.018, 0.006, z, 0.006, 0.01, z, 0.03, -0.02, z]), 0.002, 0.001, 4), gl)
		add(g, tube(P3([-0.018, 0.006, z, -0.024, -0.03, z]), 0.0016, 0.0008, 4), gl)
	var bits := []
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.6
		bits.append([shard(0.016 + 0.004 * (i % 2), 0.008, 4, 0.5, 0.6), Transform3D(Basis(Vector3(1.0, 0.3 * i, 0.5).normalized(), 1.1 * i), Vector3(cos(a) * 0.07, -0.01 + 0.014 * i, sin(a) * 0.05))])
	var orbit := add(o, merge(bits), _stone())
	orbit.set_meta("tv_spin", Vector3(0.0, 55.0, 0.0))

func _m_wing_membrane(o: Node3D, c: Color, _r: float) -> void:
	add(o, lathe(P2([0.0, -0.022, 0.014, -0.016, 0.017, 0.0, 0.014, 0.016, 0.0, 0.022]), 8), steel(), Vector3(0.0, 0.0, 0.008), Vector3.ZERO, Vector3(1.6, 1.0, 0.7))
	add(o, sph(0.007), glow(c, 3.0), Vector3(0.0, 0.0, 0.018))
	var bone := matte(Color(0.16, 0.1, 0.12), 0.6)
	var skin := _std("wingskin", Color(0.5, 0.08, 0.1), 0.55, 0.1, Color(0.95, 0.2, 0.2), 0.5)
	for sx: float in [-1.0, 1.0]:
		var w := grp(o, Vector3(0.016 * sx, 0.004, 0.014), Vector3(0.0, -28.0 * sx, 0.0))
		w.scale = Vector3(sx, 1.0, 1.0)
		w.set_meta("tv_sway", Vector3(1.0, 9.0, 2.2))
		add(w, ext(P2([0.0, 0.0, 0.05, 0.046, 0.14, 0.074, 0.118, 0.028, 0.128, -0.014, 0.094, -0.012, 0.084, -0.05, 0.05, -0.034, 0.03, -0.06]), 0.0016), skin)
		add(w, tube(P3([0, 0, 0, 0.05, 0.046, 0, 0.14, 0.074, 0]), 0.0052, 0.0016, 5), bone)
		add(w, tube(P3([0.05, 0.046, 0, 0.1, 0.02, 0, 0.128, -0.014, 0]), 0.0036, 0.0012, 5), bone)
		add(w, tube(P3([0.05, 0.046, 0, 0.072, -0.01, 0, 0.084, -0.05, 0]), 0.0036, 0.0012, 5), bone)
		add(w, tube(P3([0, 0, 0, 0.022, -0.03, 0, 0.03, -0.06, 0]), 0.0036, 0.0012, 5), bone)
		add(w, shard(0.016, 0.004, 4), _bone(), Vector3(0.05, 0.046, 0.0)) # thumb claw

func _m_warden_chains(o: Node3D, c: Color, r: float) -> void:
	var link := tor(0.0075, 0.0022, 10)
	link.ring_segments = 5
	var pts := helix(r + 0.008, 0.07, 2.4, 44)
	var parts := []
	for i in pts.size() - 1:
		var d := (pts[i + 1] - pts[i]).normalized()
		var side := d.cross(Vector3(pts[i].x, 0.0, pts[i].z).normalized()).normalized()
		var out := side.cross(d).normalized()
		var b := Basis(side, out, d) if i % 2 == 0 else Basis(out, -side, d) # every other link turned a quarter
		parts.append([link, Transform3D(b * Basis.from_scale(Vector3(1.0, 1.0, 1.35)), pts[i])])
	for i in 5: # broken end hanging off the wrist
		var b2 := Basis(Vector3.UP, PI * 0.5 * (i % 2)) * Basis(Vector3.RIGHT, PI * 0.5)
		parts.append([link, Transform3D(b2 * Basis.from_scale(Vector3(1.0, 1.0, 1.35)), Vector3(0.0, -0.04 - 0.013 * i, r + 0.01))])
	add(o, merge(parts), steel())
	band(o, r + 0.006, 0.042, alloy(c, 0.5), 0.0065)
	add(o, cyl(0.011, 0.011, 0.014, 8), brass(), Vector3(0.0, 0.042, r + 0.012), ZR) # padlock
	add(o, sph(0.005), glow(c, 3.2), Vector3(0.0, 0.042, r + 0.02))
	add(o, sph(0.007), glow(c, 2.6), Vector3(0.0, -0.11, r + 0.01))

# ================================================================ MUTANT ZOMBIE

func _m_cryo_spine(o: Node3D, c: Color, _r: float) -> void:
	var plates := []
	var spikes := []
	for i in 5:
		var y := 0.07 - 0.035 * i
		var s := 1.0 - 0.13 * absf(float(i) - 1.5)
		plates.append([cyl(0.013 * s, 0.017 * s, 0.008, 6), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, y, 0.004))])
		spikes.append([shard(0.07 * s, 0.011 * s, 5, 0.2), Transform3D(Basis(Vector3.RIGHT, deg_to_rad(66.0)), Vector3(0.0, y, 0.006))])
	add(o, merge(plates), steel())
	add(o, merge(spikes), crystal(c, 1.8))
	add(o, tube(P3([0, 0.08, 0.004, 0, 0.0, 0.007, 0, -0.08, 0.004]), 0.004), glow(c, 2.0))

func _m_crystal_gauntlet(o: Node3D, c: Color, _r: float) -> void:
	add(o, ext(rrect(0.05, 0.05, 0.01), 0.008), steel(), Vector3(0.0, 0.0, 0.004))
	add(o, ext(rrect(0.036, 0.03, 0.006), 0.004), alloy(c, 0.5), Vector3(0.0, 0.004, 0.009))
	var parts := []
	for i in 4:
		var x := -0.018 + 0.012 * i
		var b := Basis(Vector3.RIGHT, deg_to_rad(205.0)) * Basis(Vector3.FORWARD, deg_to_rad(8.0 * (float(i) - 1.5)))
		parts.append([shard(0.05 + 0.008 * (i % 2), 0.0068, 4, 0.25), Transform3D(b, Vector3(x, -0.016, 0.007))])
	add(o, merge(parts), crystal(c, 2.0))
	add(o, sph(0.007), glow(c, 3.2), Vector3(0.0, 0.006, 0.012))
	add(o, cyl(0.0042, 0.0042, 0.05, 6), chrome(), Vector3(0.0, -0.018, 0.009), Vector3(0.0, 0.0, 90.0))

func _m_street_talisman(o: Node3D, c: Color, _r: float) -> void:
	add(o, tube(P3([0, 0.022, 0.002, 0, 0.012, 0.014, 0, -0.004, 0.012]), 0.0028), _leather())
	var g := grp(o, Vector3(0.0, -0.036, 0.01))
	g.set_meta("tv_sway", Vector3(2.0, 7.0, 1.7))
	add(g, ext(P2([0, 0.034, 0.03, 0.0, 0, -0.034, -0.03, 0.0]), 0.005), matte(Color(0.5, 0.36, 0.12), 0.6)) # dented street sign
	add(g, ext(P2([0, 0.027, 0.024, 0.0, 0, -0.027, -0.024, 0.0]), 0.0062), steel())
	for i in 3:
		var a := TAU * float(i) / 3.0 + PI * 0.5
		add(g, tor(0.0062, 0.0016, 12), glow(c, 3.0), Vector3(cos(a) * 0.0085, sin(a) * 0.0085, 0.0034), ZR)
	add(g, sph(0.003), glow(c, 3.0), Vector3(0.0, 0.0, 0.0036))
	for sx: float in [-1.0, 1.0]:
		add(g, tube(P3([0.012 * sx, -0.02, 0, 0.014 * sx, -0.04, 0]), 0.0012, 0.0012, 4), _leather())
		add(g, cap(0.0034, 0.018), _bone(), Vector3(0.014 * sx, -0.05, 0.0))

func _m_skull_visor(o: Node3D, c: Color, _r: float) -> void:
	var bone := _bone()
	add(o, sph(0.03, 0.95), bone, Vector3(0.0, 0.008, 0.004), Vector3.ZERO, Vector3(1.0, 1.0, 0.55))
	add(o, ext(P2([-0.019, -0.004, 0.019, -0.004, 0.015, -0.03, -0.015, -0.03]), 0.012), bone, Vector3(0.0, 0.0, 0.007)) # jaw block
	var dark := matte(Color(0.05, 0.04, 0.04), 0.9, false)
	for sx: float in [-1.0, 1.0]:
		add(o, sph(0.0088, 1.1), dark, Vector3(0.011 * sx, 0.008, 0.016))
		add(o, sph(0.004), glow(c, 3.6), Vector3(0.011 * sx, 0.008, 0.019))
		add(o, tube(P3([0.024 * sx, 0.004, 0.006, 0.036 * sx, 0.0, -0.002, 0.046 * sx, 0.002, -0.014]), 0.004, 0.003, 5), steel()) # mask strap
	add(o, ext(P2([0, 0.0, 0.0042, -0.01, -0.0042, -0.01]), 0.006), dark, Vector3(0.0, -0.002, 0.016))
	for i in 5:
		add(o, cyl(0.0024, 0.002, 0.009, 5), bone, Vector3(-0.011 + 0.0055 * i, -0.031, 0.0105))
	add(o, tube(P3([-0.012, 0.03, 0.012, 0.0, 0.022, 0.017, 0.01, 0.034, 0.012]), 0.0012, 0.0005, 4), dark) # crack

func _m_rubble_soles(o: Node3D, c: Color, _r: float) -> void:
	var loop := PackedVector3Array()
	for i in 25: # rounded boot outline, longer than it is wide
		var a := TAU * float(i) / 24.0
		loop.append(Vector3(cos(a) * 0.058, 0.0, sin(a) * 0.088 + 0.004))
	add(o, tube(loop, 0.011, 0.011, 6), steel(), Vector3(0.0, 0.012, 0.0))
	var loop2 := PackedVector3Array()
	for p in loop:
		loop2.append(p * 0.98)
	add(o, tube(loop2, 0.0034, 0.0034, 5), glow(c, 2.8), Vector3(0.0, 0.026, 0.0))
	var cleats := []
	for i in 10:
		var a := TAU * (float(i) + 0.5) / 10.0
		cleats.append([cyl(0.006, 0.009, 0.012, 5), Transform3D(Basis(Vector3(cos(a), 0.0, sin(a)).cross(Vector3.UP).normalized(), deg_to_rad(-70.0)), Vector3(cos(a) * 0.066, 0.01, sin(a) * 0.096 + 0.004))])
	add(o, merge(cleats), chrome())
	add(o, shard(0.02, 0.007, 4, 0.4), crystal(c, 1.6), Vector3(0.0, 0.02, -0.092), Vector3(-70.0, 0.0, 0.0))

# ================================================================ CYBORG PIRATE CAPTAIN

func _m_corsair_monocle(o: Node3D, c: Color, _r: float) -> void:
	add(o, tor(0.026, 0.0034), brass(), Vector3(0.0, 0.0, 0.006), ZR)
	add(o, cyl(0.0245, 0.0245, 0.003, 18), crystal(c, 1.6), Vector3(0.0, 0.0, 0.006), ZR)
	var g := glow(c, 3.0)
	add(o, tube(P3([-0.02, 0, 0.0085, 0.02, 0, 0.0085]), 0.0009, 0.0009, 4), g)
	add(o, tube(P3([0, -0.02, 0.0085, 0, 0.02, 0.0085]), 0.0009, 0.0009, 4), g)
	add(o, tor(0.011, 0.001, 14), g, Vector3(0.0, 0.0, 0.0085), ZR)
	add(o, cyl(0.006, 0.006, 0.012, 8), brass(), Vector3(0.029, 0.0, 0.004), ZR) # hinge
	add(o, tube(P3([0.0, -0.026, 0.006, 0.01, -0.05, 0.0, 0.026, -0.066, -0.006, 0.05, -0.066, -0.02]), 0.0014, 0.0014, 4), brass()) # chain
	add(o, sph(0.0036), brass(), Vector3(0.0, -0.028, 0.006))

func _m_cutlass_core(o: Node3D, c: Color, _r: float) -> void:
	add(o, cyl(0.02, 0.024, 0.01, 8), steel(), Vector3(0.0, 0.0, 0.005), ZR)
	add(o, sph(0.014), glow(c, 3.4), Vector3(0.0, 0.0, 0.014))
	add(o, sph(0.0175), crystal(c, 1.2), Vector3(0.0, 0.0, 0.014))
	add(o, tor(0.019, 0.0028, 16), brass(), Vector3(0.0, 0.0, 0.011), ZR)
	add(o, tube(P3([-0.026, 0.012, 0.004, -0.03, -0.012, 0.016, 0.0, -0.03, 0.022, 0.03, -0.012, 0.016, 0.026, 0.012, 0.004]), 0.0038, 0.0038, 6), brass()) # knuckle bow
	add(o, sph(0.02), aura(c, 0.9), Vector3(0.0, 0.0, 0.014))

func _m_scrap_trigger(o: Node3D, c: Color, r: float) -> void:
	band(o, r + 0.006, 0.045, steel(), 0.007)
	band(o, r + 0.006, -0.01, steel(), 0.006)
	var z := r + 0.024
	add(o, cyl(0.02, 0.02, 0.03, 10), alloy(c, 0.3), Vector3(0.0, 0.03, z)) # ammo drum
	add(o, cyl(0.0125, 0.0125, 0.032, 10), glow(c, 2.4), Vector3(0.0, 0.03, z))
	add(o, cyl(0.016, 0.018, 0.012, 8), steel(), Vector3(0.0, 0.008, z))
	var g := grp(o, Vector3(0.0, -0.04, z))
	g.set_meta("tv_spin", Vector3(0.0, 160.0, 0.0))
	for i in 5:
		var a := TAU * float(i) / 5.0
		add(g, cyl(0.0048, 0.0048, 0.086, 8), steel(), Vector3(cos(a) * 0.0105, 0.0, sin(a) * 0.0105))
		add(g, cyl(0.003, 0.003, 0.003, 6), glow(c, 3.0), Vector3(cos(a) * 0.0105, -0.0435, sin(a) * 0.0105))
	add(g, cyl(0.017, 0.017, 0.005, 10), chrome(), Vector3(0.0, -0.03, 0.0))
	add(g, cyl(0.017, 0.017, 0.005, 10), chrome(), Vector3(0.0, 0.02, 0.0))

func _m_peg_leg_spring(o: Node3D, c: Color, r: float) -> void:
	add(o, tube(helix(r + 0.012, 0.11, 5.0, 70), 0.0058, 0.0058, 6), chrome())
	band(o, r + 0.012, 0.062, steel(), 0.008)
	band(o, r + 0.012, -0.062, steel(), 0.008)
	band(o, r + 0.0125, 0.072, alloy(c, 0.6), 0.0036)
	for sx: float in [-1.0, 1.0]:
		add(o, cyl(0.006, 0.006, 0.124, 8), brass(), Vector3((r + 0.024) * sx, 0.0, 0.0))
		add(o, sph(0.0085), steel(), Vector3((r + 0.024) * sx, 0.062, 0.0))
		add(o, sph(0.0085), steel(), Vector3((r + 0.024) * sx, -0.062, 0.0))
	add(o, sph(0.0065), glow(c, 3.0), Vector3(0.0, 0.062, r + 0.02))

func _m_bounty_compass(o: Node3D, c: Color, _r: float) -> void:
	add(o, lathe(P2([0.0, 0.0, 0.03, 0.0, 0.034, 0.004, 0.034, 0.011, 0.03, 0.014, 0.027, 0.011, 0.0, 0.011]), 18), brass(), Vector3.ZERO, ZR)
	add(o, cyl(0.027, 0.027, 0.002, 18), matte(Color(0.08, 0.07, 0.1), 0.5, false), Vector3(0.0, 0.0, 0.0105), ZR)
	for i in 8:
		var a := TAU * float(i) / 8.0
		add(o, sph(0.0028 if i % 2 == 0 else 0.0018), glow(c, 2.6), Vector3(cos(a) * 0.0225, sin(a) * 0.0225, 0.0118))
	var n := grp(o, Vector3(0.0, 0.0, 0.0135))
	n.rotation_degrees = Vector3(0.0, 0.0, 30.0)
	n.set_meta("tv_sway", Vector3(2.0, 24.0, 1.3))
	add(n, ext(P2([0, 0.02, 0.0045, 0.0, -0.0045, 0.0]), 0.002), glow(Color(1.0, 0.25, 0.3), 3.0))
	add(n, ext(P2([0, -0.02, -0.0045, 0.0, 0.0045, 0.0]), 0.002), chrome())
	add(o, sph(0.0035), brass(), Vector3(0.0, 0.0, 0.015))
	add(o, sph(0.026, 0.35), crystal(Color(0.7, 0.9, 1.0), 0.6), Vector3(0.0, 0.0, 0.012), ZR) # glass
	add(o, tor(0.008, 0.002, 12), brass(), Vector3(0.0, 0.04, 0.006), ZR) # bail
	add(o, ext(P2([-0.03, 0.0, 0.0, 0.012, 0.03, 0.0, 0.016, -0.006, -0.016, -0.006]), 0.003), matte(Color(0.1, 0.08, 0.1), 0.7), Vector3(0.0, -0.042, 0.006)) # tricorn plate

# ================================================================ YETI

func _m_wind_totem(o: Node3D, c: Color, _r: float) -> void:
	var wood := matte(Color(0.78, 0.86, 0.92), 0.7)
	add(o, lathe(P2([0.0, -0.075, 0.022, -0.075, 0.024, -0.05, 0.019, -0.046, 0.0, -0.046]), 6), wood)
	add(o, lathe(P2([0.0, -0.046, 0.019, -0.046, 0.025, -0.03, 0.024, -0.004, 0.018, 0.0, 0.0, 0.0]), 6), matte(Color(0.55, 0.7, 0.82), 0.7))
	add(o, lathe(P2([0.0, 0.0, 0.018, 0.0, 0.024, 0.016, 0.022, 0.04, 0.013, 0.054, 0.0, 0.058]), 6), wood)
	for sx: float in [-1.0, 1.0]:
		add(o, ext(P2([0.0, -0.01, 0.05, 0.004, 0.058, 0.022, 0.03, 0.014, 0.0, 0.012]), 0.004), alloy(c, 0.4), Vector3(0.02 * sx, -0.02, 0.0), Vector3.ZERO, Vector3(sx, 1.0, 1.0)) # wings
		add(o, sph(0.0048), glow(c, 3.4), Vector3(0.009 * sx, 0.028, 0.02))
		add(o, sph(0.0048), glow(c, 3.4), Vector3(0.009 * sx, -0.016, 0.0225))
	add(o, shard(0.018, 0.006, 4, 0.3), wood, Vector3(0.0, 0.016, 0.02), Vector3(110.0, 0.0, 0.0)) # beak
	add(o, tor(0.04, 0.0018), glow(c, 2.2), Vector3(0.0, -0.058, 0.0), Vector3(10.0, 0.0, 0.0)).set_meta("tv_spin", Vector3(0.0, 240.0, 0.0))
	add(o, tor(0.034, 0.0014), glow(Color.WHITE, 1.6), Vector3(0.0, 0.064, 0.0), Vector3(-12.0, 0.0, 0.0)).set_meta("tv_spin", Vector3(0.0, -180.0, 0.0))

func _m_frost_fang(o: Node3D, c: Color, _r: float) -> void:
	add(o, tube(P3([-0.07, 0.045, -0.02, -0.04, 0.012, 0.002, 0.0, -0.006, 0.006, 0.04, 0.012, 0.002, 0.07, 0.045, -0.02]), 0.0022, 0.0022, 5), _leather()) # cord
	add(o, tube(P3([0, -0.004, 0.008, 0.0, -0.03, 0.013, 0.003, -0.054, 0.011, 0.01, -0.072, 0.004]), 0.0085, 0.0, 7, 0.25), _bone())
	add(o, tube(P3([0.004, -0.05, 0.0112, 0.01, -0.072, 0.004]), 0.0056, 0.0, 6), crystal(c, 2.0)) # iced tip
	add(o, tor(0.0085, 0.0022, 12), brass(), Vector3(0.0, -0.006, 0.008))
	for sx: float in [-1.0, 1.0]:
		add(o, tube(P3([0.022 * sx, 0.002, 0.005, 0.024 * sx, -0.014, 0.008, 0.021 * sx, -0.03, 0.005]), 0.0048, 0.0, 6, 0.2), _bone())
		add(o, sph(0.0042), glow(c, 2.8), Vector3(0.012 * sx, -0.002, 0.007))

func _m_knuckle_duster(o: Node3D, c: Color, _r: float) -> void:
	add(o, tube(P3([-0.03, -0.012, 0.004, -0.012, -0.018, 0.01, 0.012, -0.018, 0.01, 0.03, -0.012, 0.004]), 0.0068, 0.0068, 7), chrome()) # knuckle bar
	add(o, tube(P3([-0.028, -0.012, 0.004, -0.02, 0.016, 0.006, 0.02, 0.016, 0.006, 0.028, -0.012, 0.004]), 0.004, 0.004, 6), steel()) # brace
	var parts := []
	for i in 4:
		var x := -0.021 + 0.014 * i
		parts.append([shard(0.022, 0.0075, 4, 0.3), Transform3D(Basis(Vector3.RIGHT, deg_to_rad(140.0)), Vector3(x, -0.02, 0.012))])
	add(o, merge(parts), crystal(c, 1.9))
	add(o, sph(0.0055), glow(c, 3.0), Vector3(0.0, 0.012, 0.009))

func _m_survival_pelt(o: Node3D, c: Color, _r: float) -> void:
	var parts := []
	for ring in 3: # shaggy locks draped over the shoulder in three rows
		var count := 9 + ring * 3
		var rad := 0.03 + 0.026 * ring
		for i in count:
			var a := TAU * (float(i) + 0.5 * (ring % 2)) / float(count)
			var d := Vector3(cos(a), 0.0, sin(a))
			var y0 := 0.01 - 0.012 * ring
			var ln := 0.034 + 0.008 * float((i * 7 + ring) % 3)
			parts.append([tube(PackedVector3Array([d * (rad - 0.016) + Vector3(0.0, y0 + 0.006, 0.0), d * rad + Vector3(0.0, y0, 0.0), d * (rad + ln * 0.6) + Vector3(0.0, y0 - ln * 0.5, 0.0), d * (rad + ln * 0.75) + Vector3(0.0, y0 - ln, 0.0)]), 0.0085, 0.0, 5, 0.4), Transform3D.IDENTITY])
	add(o, merge(parts), matte(c.darkened(0.35), 0.95))
	add(o, sph(0.03, 0.5), matte(c.darkened(0.5), 0.95), Vector3(0.0, 0.006, 0.0))
	add(o, tube(P3([-0.07, -0.03, 0.03, -0.02, 0.012, 0.04, 0.04, 0.0, 0.05]), 0.0042, 0.0042, 5), _leather()) # strap
	add(o, cap(0.0045, 0.028), _bone(), Vector3(0.012, 0.012, 0.046), Vector3(0.0, 0.0, 70.0)) # toggle
	add(o, sph(0.004), glow(Color(0.7, 0.92, 1.0), 2.4), Vector3(0.03, 0.004, 0.05))

func _m_permafrost_molar(o: Node3D, c: Color, _r: float) -> void:
	add(o, tube(P3([0, 0.024, 0.002, 0, 0.014, 0.016, 0, 0.0, 0.016]), 0.0026), _leather())
	var g := grp(o, Vector3(0.0, -0.028, 0.016))
	g.set_meta("tv_sway", Vector3(2.0, 6.0, 1.5))
	var bone := _bone()
	add(g, sph(0.02, 0.85), bone, Vector3(0.0, 0.004, 0.0), Vector3.ZERO, Vector3(1.0, 1.0, 0.8))
	for i in 4:
		var a := TAU * (float(i) + 0.5) / 4.0
		add(g, sph(0.0085), bone, Vector3(cos(a) * 0.0095, 0.018, sin(a) * 0.0075))
	for sx: float in [-1.0, 1.0]:
		add(g, tube(P3([0.009 * sx, -0.004, 0, 0.012 * sx, -0.024, 0, 0.007 * sx, -0.042, 0]), 0.0085, 0.0, 6, 0.15), bone)
	add(g, sph(0.0215, 0.5), crystal(c, 1.8), Vector3(0.0, 0.014, 0.0), Vector3.ZERO, Vector3(1.0, 1.0, 0.8)) # frost cap
	band(g, 0.019, 0.004, brass(), 0.0018)

# ================================================================ BARK SENTINEL

func _m_root_seed(o: Node3D, c: Color, _r: float) -> void:
	var bark := matte(Color(0.3, 0.2, 0.12), 0.9)
	add(o, lathe(P2([0.0, -0.036, 0.016, -0.03, 0.03, -0.006, 0.03, 0.014, 0.018, 0.04, 0.006, 0.056, 0.0, 0.06]), 10), bark)
	add(o, tor(0.0295, 0.0026), glow(c, 3.0), Vector3(0.0, 0.004, 0.0), Vector3(0.0, 0.0, 90.0), Vector3(1.0, 1.0, 1.5))
	var roots := []
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.3
		var d := Vector3(cos(a), 0.0, sin(a))
		roots.append([tube(PackedVector3Array([d * 0.008 + Vector3(0.0, -0.03, 0.0), d * 0.022 + Vector3(0.0, -0.05, 0.0), d * 0.02 + Vector3(0.0, -0.07, 0.0), d * 0.03 + Vector3(0.0, -0.084, 0.0)]), 0.005, 0.0, 5), Transform3D.IDENTITY])
	add(o, merge(roots), bark)
	add(o, tube(P3([0, 0.056, 0, 0.004, 0.072, 0, 0.0, 0.084, 0.004]), 0.0022, 0.0014, 5), matte(Color(0.2, 0.5, 0.12), 0.6, false))
	add(o, ext(P2([0, 0, 0.01, 0.008, 0.006, 0.022, 0, 0.03, -0.004, 0.016]), 0.002), alloy(c, 0.5), Vector3(0.0, 0.082, 0.004), Vector3(0.0, 0.0, -30.0))
	add(o, sph(0.045), aura(c, 0.4), Vector3(0.0, 0.006, 0.0))

func _m_bark_plate(o: Node3D, c: Color, _r: float) -> void:
	var bark := matte(Color(0.34, 0.23, 0.13), 0.95)
	add(o, ext(P2([-0.04, 0.03, -0.01, 0.044, 0.034, 0.036, 0.044, -0.006, 0.02, -0.042, -0.024, -0.036, -0.046, -0.008]), 0.008), bark, Vector3(0.0, 0.0, 0.004))
	add(o, ext(P2([-0.03, 0.02, 0.0, 0.03, 0.026, 0.016, 0.022, -0.02, -0.014, -0.026]), 0.007), matte(Color(0.42, 0.29, 0.16), 0.95), Vector3(0.002, 0.004, 0.0105), Vector3(0.0, 0.0, 8.0))
	add(o, ext(P2([-0.016, 0.008, 0.004, 0.016, 0.016, 0.0, 0.0, -0.014]), 0.006), bark, Vector3(-0.002, 0.0, 0.016), Vector3(0.0, 0.0, -12.0))
	var g := glow(c, 2.8)
	add(o, tube(P3([-0.03, 0.022, 0.0146, -0.006, 0.006, 0.0196, 0.01, -0.012, 0.0146, 0.016, -0.03, 0.009]), 0.0018, 0.0008, 4), g) # sap vein
	for p: Vector3 in [Vector3(0.028, 0.022, 0.009), Vector3(-0.03, -0.014, 0.009), Vector3(0.012, 0.03, 0.009)]:
		add(o, sph(0.0055), matte(Color(0.2, 0.45, 0.14), 0.9), p)

func _m_spore_sac(o: Node3D, c: Color, _r: float) -> void:
	add(o, tube(P3([0, 0.03, 0.002, 0.0, 0.016, 0.014, 0.002, 0.0, 0.018]), 0.0045, 0.003, 5), matte(Color(0.2, 0.3, 0.12), 0.8))
	for p: Vector3 in [Vector3(0.0, -0.016, 0.022), Vector3(0.016, 0.002, 0.016), Vector3(-0.015, -0.002, 0.017)]:
		var s := 0.022 if p.y < -0.01 else 0.015
		add(o, sph(s * 0.6), glow(c, 2.6), p)
		add(o, sph(s, 1.15), crystal(c, 1.1), p)
	for i in 6:
		var a := TAU * float(i) / 6.0
		add(o, sph(0.0028), glow(c, 3.2), Vector3(cos(a) * 0.034, -0.012 + sin(a * 2.0) * 0.02, 0.022 + sin(a) * 0.012))

func _m_canopy_prism(o: Node3D, c: Color, _r: float) -> void:
	var parts := [[shard(0.062, 0.036, 5, 0.999, 0.02), Transform3D.IDENTITY], [shard(0.062, 0.036, 5, 0.999, 0.02), Transform3D(Basis(Vector3.RIGHT, PI) * Basis(Vector3.UP, PI * 0.2), Vector3.ZERO)]]
	add(o, merge(parts), crystal(c, 1.9)).set_meta("tv_spin", Vector3(0.0, 50.0, 0.0))
	for rot: Vector3 in [Vector3.ZERO, Vector3(90.0, 0.0, 0.0), Vector3(0.0, 0.0, 90.0)]:
		add(o, tor(0.06, 0.0018), steel(), Vector3.ZERO, rot)
	add(o, sph(0.012), glow(Color.WHITE, 3.0))
	add(o, sph(0.062), aura(c, 0.5))

func _m_vine_whip(o: Node3D, c: Color, _r: float) -> void:
	var vine := matte(Color(0.17, 0.34, 0.1), 0.75)
	var parts := []
	for i in 3:
		parts.append([tor(0.034 - 0.002 * i, 0.0055), Transform3D(Basis(Vector3.RIGHT, PI * 0.5 + 0.08 * (i % 2)), Vector3(0.0, -0.024, 0.008 + 0.009 * i))])
	add(o, merge(parts), vine)
	var thorns := []
	for i in 9:
		var a := TAU * float(i) / 9.0
		thorns.append([shard(0.012, 0.0036, 4), Transform3D(Basis(Vector3.FORWARD, -a + PI * 0.5) , Vector3(cos(a) * 0.04, -0.024 + sin(a) * 0.04, 0.018))])
	add(o, merge(thorns), alloy(c, 0.6))
	add(o, tube(P3([0, 0.016, 0.002, 0, 0.022, 0.028, 0, 0.004, 0.04]), 0.0045), _leather())
	add(o, cyl(0.0075, 0.006, 0.04, 8), matte(Color(0.3, 0.2, 0.12), 0.8), Vector3(0.03, -0.062, 0.022), Vector3(0.0, 0.0, 20.0)) # grip
	add(o, sph(0.0075), glow(c, 3.0), Vector3(0.037, -0.082, 0.022))
