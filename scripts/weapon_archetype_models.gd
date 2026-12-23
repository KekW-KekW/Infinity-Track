extends RefCounted
## Code-built models for every weapon of weapon_archetypes_manager.gd (sheet 1 melee #1-20, sheet 2 thrown / ranged / ordnance
## #1-25, the sniper variant, and the arrow / shell / tracer / pellet / caltrop pieces the projectiles use).
## Hand convention = the Laser Light Blade's in player.gd: grip at the origin, length along +Y, cutting edge toward -X, so a
## model can be dropped straight onto Space Nomad's WeaponGripMount. Guns keep the grip on +Y and point the barrel along -X.
## Every model is layered: bevelled steel with a glowing edge bevel, gunmetal and polymer furniture, leather / cord wraps,
## brass fittings, and emissive neon light strips in the two colours given to build() (the colours on the concept sheets).
## Pass energy 0 to build with the light strips switched off.

static var _c1: Color = Color(0.15, 0.85, 1.0)
static var _c2: Color = Color(1.0, 0.22, 0.9)
static var _energy: float = 3.2
static var _mats: Dictionary = {}
static var _noise: NoiseTexture2D
## Rarity finish for the model being built (see weapon_archetypes_manager.rarity_finish): {} = plain concept-sheet look.
static var _rarity: Dictionary = {}
static var _rim_sh: Shader

static func build(id: String, c1: Color, c2: Color, energy: float, rarity: Dictionary = {}) -> Node3D:
	_c1 = c1
	_c2 = c2
	_energy = energy
	_rarity = rarity
	var r := Node3D.new()
	r.name = "Weapon_" + id
	match id:
		"katana": _katana(r)
		"greatsword": _greatsword(r)
		"zweihander": _zweihander(r)
		"fire_axe": _fire_axe(r)
		"battleaxe": _battleaxe(r)
		"rapier": _rapier(r)
		"scimitar": _scimitar(r)
		"cleaver": _cleaver(r)
		"machete": _machete(r)
		"scythe": _scythe(r)
		"trident": _trident(r)
		"glaive": _glaive(r)
		"lance": _lance(r)
		"morning_star": _morning_star(r)
		"club": _club(r)
		"sledgehammer": _sledgehammer(r)
		"tonfa": _tonfa(r)
		"nunchaku": _nunchaku(r)
		"kusarigama": _kusarigama(r)
		"whip": _whip(r)
		"katar": _katar(r)
		"claws": _claws(r)
		"chainsaw": _chainsaw(r)
		"throwing_knife": _throwing_knife(r)
		"shuriken": _shuriken(r)
		"kunai": _kunai(r)
		"tomahawk": _tomahawk(r)
		"javelin": _javelin(r)
		"pilum": _pilum(r)
		"boomerang": _boomerang(r)
		"chakram": _chakram(r)
		"bolas": _bolas(r)
		"dart": _dart(r)
		"harpoon": _harpoon(r)
		"frag_grenade": _frag(r)
		"flashbang": _flashbang(r)
		"smoke_grenade": _smoke(r)
		"incendiary_grenade": _incendiary(r)
		"molotov": _molotov(r)
		"pipe_bomb": _pipe_bomb(r)
		"dynamite": _dynamite(r)
		"caltrops": _caltrops(r)
		"caltrop": _caltrop(r, Vector3.ZERO, 1.0)
		"throwing_club": _throwing_club(r)
		"pistol": _pistol(r)
		"six_shooter": _six_shooter(r)
		"bow": _bow(r)
		"machine_gun": _machine_gun(r)
		"shotgun": _shotgun(r)
		"grenade_launcher": _grenade_launcher(r)
		"sniper_rifle": _sniper(r)
		"arrow": _arrow(r)
		"shell": _shell(r)
		"tracer": _tracer(r)
		"pellet": sph(r, 0.03, Vector3.ZERO, neon(1))
		_: _katana(r)
	if not rarity.is_empty():
		_rarity_dress(r)
	_rarity = {}
	return r

## Merged bounds of a built model in its own space.
static func bounds(node: Node3D) -> AABB:
	var acc: Array = []
	_collect(node, Transform3D.IDENTITY, acc, true)
	return acc[0] if not acc.is_empty() else AABB(Vector3.ZERO, Vector3.ONE * 0.1)

static func _collect(node: Node, xf: Transform3D, acc: Array, is_root: bool) -> void:
	var cur := xf
	if node is Node3D and not is_root:
		cur = xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var bb: AABB = cur * (node as MeshInstance3D).get_aabb()
		if acc.is_empty():
			acc.append(bb)
		else:
			acc[0] = (acc[0] as AABB).merge(bb)
	for c in node.get_children():
		_collect(c, cur, acc, false)

# ================================================================= materials

static func _noise_tex() -> NoiseTexture2D:
	if _noise == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.045
		n.fractal_octaves = 4
		_noise = NoiseTexture2D.new()
		_noise.width = 256
		_noise.height = 256
		_noise.seamless = true
		_noise.as_normal_map = true
		_noise.bump_strength = 5.0
		_noise.noise = n
	return _noise

static func _pbr(key: String, col: Color, metal: float, rough: float, bump: float = 0.0, tex_scale: float = 7.0) -> StandardMaterial3D:
	var base_key := key
	var tier := int(_rarity.get("tier", -1))
	var rcol: Color = _rarity.get("color", Color.WHITE)
	if tier >= 0:
		key = "%s_r%d_%s_%.2f" % [key, tier, rcol.to_html(false), float(_rarity.get("rim", 0.0))]
	if _mats.has(key):
		return _mats[key]
	var coat := 0.0
	match tier:
		0: # Common: worn, rougher, a touch duller
			col = col.darkened(0.1).lerp(Color(col.v, col.v, col.v), 0.25)
			rough = minf(rough + 0.2, 1.0)
			metal *= 0.85
			bump += 0.3
		2: # Rare: polished, clear-coated
			rough *= 0.7
			coat = 0.4
		3: # Epic: mirror polish, metal tinted toward the rarity colour, lacquered furniture
			rough *= 0.55
			coat = 0.7
			if base_key in ["dark", "poly"]:
				col = col.lerp(rcol.darkened(0.65), 0.4)
			elif base_key == "steel":
				col = col.lerp(rcol.lightened(0.45), 0.14)
		4: # Legendary: gold inlay, white-gold steel, black lacquer
			coat = 1.0
			match base_key:
				"brass":
					col = Color(1.0, 0.79, 0.34)
					rough = 0.16
				"steel":
					col = col.lerp(Color(1.0, 0.86, 0.55), 0.24)
					rough = 0.14
				"dark", "poly":
					col = Color(0.075, 0.065, 0.055)
					metal = maxf(metal, 0.55)
					rough = 0.22
				"leather":
					col = Color(0.27, 0.06, 0.05)
				_:
					rough *= 0.6
	var m := StandardMaterial3D.new()
	if coat > 0.0:
		m.clearcoat_enabled = true
		m.clearcoat = coat
		m.clearcoat_roughness = 0.15
	if tier >= 1 and float(_rarity.get("rim", 0.0)) > 0.0 and base_key in ["steel", "dark", "poly", "brass", "olive"]:
		m.next_pass = _rim_material()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	if bump > 0.0:
		m.normal_enabled = true
		m.normal_texture = _noise_tex()
		m.normal_scale = bump
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * tex_scale
	_mats[key] = m
	return m

static func steel() -> StandardMaterial3D:
	return _pbr("steel", Color(0.74, 0.78, 0.85), 0.78, 0.3, 0.1, 22.0)
static func dark() -> StandardMaterial3D:
	return _pbr("dark", Color(0.2, 0.225, 0.28), 0.7, 0.4, 0.14, 18.0)
static func poly() -> StandardMaterial3D:
	return _pbr("poly", Color(0.075, 0.08, 0.1), 0.15, 0.55, 0.4, 20.0)
static func leather() -> StandardMaterial3D:
	return _pbr("leather", Color(0.31, 0.18, 0.1), 0.0, 0.8, 0.9, 16.0)
static func brass() -> StandardMaterial3D:
	return _pbr("brass", Color(0.86, 0.6, 0.22), 1.0, 0.3, 0.2)
static func wood() -> StandardMaterial3D:
	return _pbr("wood", Color(0.4, 0.23, 0.12), 0.0, 0.62, 0.8, 5.0)
static func red() -> StandardMaterial3D:
	return _pbr("red", Color(0.6, 0.09, 0.06), 0.0, 0.6, 0.5, 10.0)
static func cloth() -> StandardMaterial3D:
	return _pbr("cloth", Color(0.72, 0.64, 0.5), 0.0, 0.9, 0.9, 18.0)
static func olive() -> StandardMaterial3D:
	return _pbr("olive", Color(0.2, 0.26, 0.18), 0.5, 0.5, 0.4, 9.0)

static func glass() -> StandardMaterial3D:
	if _mats.has("glass"):
		return _mats["glass"]
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.6, 0.82, 1.0, 0.28)
	m.roughness = 0.05
	m.metallic = 0.2
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats["glass"] = m
	return m

static func glow(c: Color, energy: float = -1.0) -> StandardMaterial3D:
	var e := _energy if energy < 0.0 else energy
	var key := "glow_%s_%.2f" % [c.to_html(false), e]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.35
	if e > 0.0:
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = e
	else: # light strips switched off: a dull, unlit strip of the same hue
		m.albedo_color = c.darkened(0.78)
		m.metallic = 0.3
	_mats[key] = m
	return m

static func neon(i: int = 1) -> StandardMaterial3D:
	return glow(_c1 if i == 1 else _c2)

## Rarity rim / shimmer pass (added over the metal of Uncommon and up): fresnel rim in the rarity colour, a light sweep running
## down the weapon (Epic and up) and star glints (Legendary).
static func _rim_material() -> ShaderMaterial:
	var rcol: Color = _rarity.get("color", Color.WHITE)
	var key := "rim_%s_%.2f_%s_%s" % [rcol.to_html(false), float(_rarity.get("rim", 0.0)), _rarity.get("shimmer", false), _rarity.get("aura", false)]
	if _mats.has(key):
		return _mats[key]
	if _rim_sh == null:
		_rim_sh = Shader.new()
		_rim_sh.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;
uniform vec3 tint = vec3(1.0);
uniform float strength = 0.5;
uniform float sweep = 0.0;
uniform float sparkle = 0.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float s = lp.y * 1.6 - lp.x * 0.9 - TIME * 0.75;
	float band = (1.0 - smoothstep(0.0, 0.07, abs(fract(s) - 0.5))) * sweep;
	vec3 cell = floor(lp * 55.0);
	float n = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	float tw = step(0.988, n) * pow(0.5 + 0.5 * sin(TIME * 5.0 + n * 60.0), 6.0) * sparkle;
	ALBEDO = tint * (f * strength + band * 0.9 + tw * 2.5);
}
"""
	var m := ShaderMaterial.new()
	m.shader = _rim_sh
	var lin := rcol.srgb_to_linear()
	m.set_shader_parameter("tint", Vector3(lin.r, lin.g, lin.b))
	m.set_shader_parameter("strength", float(_rarity.get("rim", 0.0)))
	m.set_shader_parameter("sweep", 1.0 if bool(_rarity.get("shimmer", false)) else 0.0)
	m.set_shader_parameter("sparkle", 1.0 if bool(_rarity.get("aura", false)) else 0.0)
	m.render_priority = 1
	_mats[key] = m
	return m

## Epic and up: glowing motes drifting off the weapon; Legendary also gets a soft gold light. Sized to the model's bounds.
static func _rarity_dress(r: Node3D) -> void:
	var rcol: Color = _rarity.get("color", Color.WHITE)
	var bb := bounds(r)
	if bool(_rarity.get("motes", false)):
		var p := GPUParticles3D.new()
		p.name = "RarityMotes"
		var legend := bool(_rarity.get("aura", false))
		p.amount = 28 if legend else 16
		p.lifetime = 1.6
		p.local_coords = false
		p.visibility_aabb = bb.grow(0.6)
		p.position = bb.get_center()
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = bb.size * 0.5
		pm.direction = Vector3.UP
		pm.spread = 35.0
		pm.initial_velocity_min = 0.04
		pm.initial_velocity_max = 0.16
		pm.gravity = Vector3(0.0, 0.12, 0.0)
		pm.damping_min = 0.2
		pm.damping_max = 0.4
		pm.scale_min = 0.5
		pm.scale_max = 1.0
		var curve := Curve.new()
		curve.add_point(Vector2(0.0, 0.0))
		curve.add_point(Vector2(0.2, 1.0))
		curve.add_point(Vector2(1.0, 0.0))
		var ct := CurveTexture.new()
		ct.curve = curve
		pm.scale_curve = ct
		p.process_material = pm
		var q := QuadMesh.new()
		q.size = Vector2.ONE * clampf(bb.get_longest_axis_size() * 0.025, 0.012, 0.035)
		var qm := StandardMaterial3D.new()
		qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		qm.albedo_texture = _mote_tex()
		qm.albedo_color = rcol.lightened(0.2) * Color(1.6, 1.6, 1.6, 1.0)
		qm.vertex_color_use_as_albedo = true
		q.material = qm
		p.draw_pass_1 = q
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.add_child(p)
	if bool(_rarity.get("aura", false)):
		var l := OmniLight3D.new()
		l.name = "LegendaryAura"
		l.light_color = rcol
		l.light_energy = 0.55
		l.omni_range = maxf(bb.get_longest_axis_size() * 1.2, 0.8)
		l.shadow_enabled = false
		l.position = bb.get_center()
		r.add_child(l)

static var _mote: GradientTexture2D
static func _mote_tex() -> GradientTexture2D:
	if _mote == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.25, Color(1, 1, 1, 0.65))
		_mote = GradientTexture2D.new()
		_mote.gradient = g
		_mote.fill = GradientTexture2D.FILL_RADIAL
		_mote.fill_from = Vector2(0.5, 0.5)
		_mote.fill_to = Vector2(1.0, 0.5)
		_mote.width = 32
		_mote.height = 32
	return _mote

# ================================================================= geometry kit

static func P(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, a.size() - 1, 2):
		out.append(Vector2(float(a[i]), float(a[i + 1])))
	return out

static func tf(pts: PackedVector2Array, off: Vector2, ang: float = 0.0, sc: Vector2 = Vector2.ONE) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append((p * sc).rotated(ang) + off)
	return out

static func _mi(parent: Node3D, mesh: Mesh, mat: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if mat != null:
		mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, hint: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1.0e-14:
		return
	if n.dot(hint) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	n = n.normalized()
	# a, b, c is now counter-clockwise seen from outside; Godot's front faces are clockwise, so emit a, c, b.
	for v in [a, c, b]:
		st.set_normal(n)
		st.add_vertex(v)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3) -> void:
	_tri(st, a, b, c, hint)
	_tri(st, a, c, d, hint)

static func _tri_n(st: SurfaceTool, v: Array, n: Array, hint: Vector3) -> void:
	var order := [0, 1, 2]
	if ((v[1] as Vector3) - (v[0] as Vector3)).cross((v[2] as Vector3) - (v[0] as Vector3)).dot(hint) < 0.0:
		order = [0, 2, 1]
	for i in [order[0], order[2], order[1]]:
		st.set_normal(n[i])
		st.add_vertex(v[i])

## Double-bevelled plate / blade: `pts` is the outline in XY, the flat faces sit at z = +-thick/2 and the rim tapers to a sharp
## edge at z = 0. Outline segments e0..e1-1 get `edge_mat` on their bevel (the glowing cutting edge).
static func B(parent: Node3D, pts: PackedVector2Array, thick: float, mat: Material, bevel: float = 0.008,
		edge_mat: Material = null, e0: int = -1, e1: int = -1) -> MeshInstance3D:
	var n := pts.size()
	var s := -1.0 if Geometry2D.is_polygon_clockwise(pts) else 1.0
	var inner := PackedVector2Array()
	for i in n:
		var a := pts[(i + n - 1) % n]
		var b := pts[i]
		var c := pts[(i + 1) % n]
		var d0 := (b - a).normalized()
		var d1 := (c - b).normalized()
		var n0 := Vector2(-d0.y, d0.x) * s
		var n1 := Vector2(-d1.y, d1.x) * s
		var m := n0 + n1
		m = m.normalized() if m.length() > 0.001 else n0
		inner.append(b + m * (bevel / maxf(m.dot(n0), 0.4)))
	var tris := Geometry2D.triangulate_polygon(inner)
	var flat := tris.is_empty()
	if flat: # the inset folded over itself (very thin shape): fall back to a plain slab
		inner = pts
		tris = Geometry2D.triangulate_polygon(pts)
	var h := thick * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sg := SurfaceTool.new()
	sg.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any_glow := false
	for i in range(0, tris.size() - 2, 3):
		var p0 := inner[tris[i]]
		var p1 := inner[tris[i + 1]]
		var p2 := inner[tris[i + 2]]
		_tri(st, Vector3(p0.x, p0.y, h), Vector3(p1.x, p1.y, h), Vector3(p2.x, p2.y, h), Vector3(0, 0, 1))
		_tri(st, Vector3(p0.x, p0.y, -h), Vector3(p1.x, p1.y, -h), Vector3(p2.x, p2.y, -h), Vector3(0, 0, -1))
	for i in n:
		var j := (i + 1) % n
		var o0 := pts[i]
		var o1 := pts[j]
		var i0 := inner[i]
		var i1 := inner[j]
		var out2 := (o0 + o1 - i0 - i1)
		var lit := edge_mat != null and i >= e0 and i < e1
		var tool := sg if lit else st
		any_glow = any_glow or lit
		for z in [h, -h]:
			var zz: float = z
			var z_rim := zz if flat else 0.0
			var hint := Vector3(out2.x, out2.y, 0.0).normalized() * 0.4 + Vector3(0.0, 0.0, signf(zz))
			if flat and zz < 0.0:
				continue
			if flat:
				_quad(tool, Vector3(o0.x, o0.y, h), Vector3(o1.x, o1.y, h), Vector3(o1.x, o1.y, -h), Vector3(o0.x, o0.y, -h),
					Vector3(-(o1 - o0).y, (o1 - o0).x, 0.0) * -s)
			else:
				_quad(tool, Vector3(i0.x, i0.y, zz), Vector3(i1.x, i1.y, zz), Vector3(o1.x, o1.y, z_rim), Vector3(o0.x, o0.y, z_rim), hint)
	var mesh := ArrayMesh.new()
	st.commit(mesh)
	mesh.surface_set_material(0, mat)
	if any_glow:
		sg.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, edge_mat)
	return _mi(parent, mesh)

## Flat light strip following a polyline on both faces of a plate (z = +-z).
static func rib(parent: Node3D, pts: PackedVector2Array, width: float, z: float, mat: Material, closed: bool = false) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	var segs := n if closed else n - 1
	for i in segs:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var d := (b - a).normalized()
		var w := Vector2(-d.y, d.x) * width * 0.5
		a -= d * width * 0.25
		b += d * width * 0.25
		for zz in [z, -z]:
			var k: float = zz
			_quad(st, Vector3(a.x - w.x, a.y - w.y, k), Vector3(b.x - w.x, b.y - w.y, k), Vector3(b.x + w.x, b.y + w.y, k),
				Vector3(a.x + w.x, a.y + w.y, k), Vector3(0.0, 0.0, signf(k) if k != 0.0 else 1.0))
			if z == 0.0:
				break
	var mesh := ArrayMesh.new()
	st.commit(mesh)
	mesh.surface_set_material(0, mat)
	return _mi(parent, mesh)

static func _basis_y(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var x := y.cross(Vector3.FORWARD)
	if x.length_squared() < 0.0001:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	return Basis(x, y, x.cross(y).normalized())

## Cylinder / cone between two points.
static func tube(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material, r2: float = -1.0, sides: int = 14) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.bottom_radius = r
	cm.top_radius = r if r2 < 0.0 else r2
	cm.height = a.distance_to(b)
	cm.radial_segments = sides
	cm.rings = 1
	var mi := _mi(parent, cm, mat)
	mi.transform = Transform3D(_basis_y(b - a), (a + b) * 0.5)
	return mi

static func cone(parent: Node3D, base: Vector3, dir: Vector3, length: float, r: float, mat: Material, sides: int = 8) -> MeshInstance3D:
	return tube(parent, base, base + dir.normalized() * length, r, mat, 0.0, sides)

static func sph(parent: Node3D, r: float, pos: Vector3, mat: Material, squash: float = 1.0) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0 * squash
	sm.radial_segments = 20
	sm.rings = 10
	var mi := _mi(parent, sm, mat)
	mi.position = pos
	return mi

static func tor(parent: Node3D, big: float, small: float, pos: Vector3, mat: Material, axis: Vector3 = Vector3.UP) -> MeshInstance3D:
	var tm := TorusMesh.new()
	tm.inner_radius = maxf(big - small, 0.0005)
	tm.outer_radius = big + small
	tm.rings = 24
	tm.ring_segments = 8
	var mi := _mi(parent, tm, mat)
	mi.transform = Transform3D(_basis_y(axis), pos)
	return mi

static func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := _mi(parent, bm, mat)
	mi.position = pos
	mi.rotation = rot
	return mi

## Surface of revolution around +Y. `prof` = [radius, y, radius, y, ...] bottom to top. Smooth around, crisp along the profile.
static func lat(parent: Node3D, prof: Array, mat: Material, sides: int = 18) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pp := P(prof)
	for k in pp.size() - 1:
		var p0 := pp[k]
		var p1 := pp[k + 1]
		var pn := Vector2(p1.y - p0.y, p0.x - p1.x)
		if pn.length() < 1.0e-7:
			continue
		pn = pn.normalized()
		for i in sides:
			var a0 := TAU * float(i) / float(sides)
			var a1 := TAU * float(i + 1) / float(sides)
			var c0 := Vector3(cos(a0), 0.0, sin(a0))
			var c1 := Vector3(cos(a1), 0.0, sin(a1))
			var n0 := (c0 * pn.x + Vector3.UP * pn.y).normalized()
			var n1 := (c1 * pn.x + Vector3.UP * pn.y).normalized()
			var v := [c0 * p0.x + Vector3.UP * p0.y, c0 * p1.x + Vector3.UP * p1.y, c1 * p1.x + Vector3.UP * p1.y, c1 * p0.x + Vector3.UP * p0.y]
			var hint := (n0 + n1)
			if p1.x > 0.00001:
				_tri_n(st, [v[0], v[1], v[2]], [n0, n0, n1], hint)
			if p0.x > 0.00001:
				_tri_n(st, [v[0], v[2], v[3]], [n0, n1, n1], hint)
	var mesh := ArrayMesh.new()
	st.commit(mesh)
	mesh.surface_set_material(0, mat)
	return _mi(parent, mesh)

## Round tube swept along a polyline of Vector3 points (cords, cables, whips, curved shafts). Tapers from r0 to r1.
static func swp(parent: Node3D, pts: Array, r0: float, mat: Material, r1: float = -1.0, sides: int = 7) -> MeshInstance3D:
	if r1 < 0.0:
		r1 = r0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	var rings: Array = []
	var norms: Array = []
	var nrm := Vector3.ZERO
	for i in n:
		var p: Vector3 = pts[i]
		var t: Vector3 = ((pts[mini(i + 1, n - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		if i == 0:
			nrm = t.cross(Vector3.FORWARD)
			if nrm.length_squared() < 0.001:
				nrm = t.cross(Vector3.UP)
		nrm = (nrm - t * nrm.dot(t)).normalized()
		var bin := t.cross(nrm)
		var r := lerpf(r0, r1, float(i) / float(maxi(n - 1, 1)))
		var ring: Array = []
		var rn: Array = []
		for k in sides:
			var a := TAU * float(k) / float(sides)
			var d := nrm * cos(a) + bin * sin(a)
			ring.append(p + d * r)
			rn.append(d)
		rings.append(ring)
		norms.append(rn)
	for i in n - 1:
		for k in sides:
			var k2 := (k + 1) % sides
			var hint: Vector3 = (norms[i][k] as Vector3) + (norms[i][k2] as Vector3)
			_tri_n(st, [rings[i][k], rings[i + 1][k], rings[i + 1][k2]], [norms[i][k], norms[i + 1][k], norms[i + 1][k2]], hint)
			_tri_n(st, [rings[i][k], rings[i + 1][k2], rings[i][k2]], [norms[i][k], norms[i + 1][k2], norms[i][k2]], hint)
	var mesh := ArrayMesh.new()
	st.commit(mesh)
	mesh.surface_set_material(0, mat)
	return _mi(parent, mesh)

static func V(a: Array) -> Array:
	var out: Array = []
	for i in range(0, a.size() - 2, 3):
		out.append(Vector3(float(a[i]), float(a[i + 1]), float(a[i + 2])))
	return out

## Smooths a coarse 3D polyline (Catmull-Rom) so cords and cables bend instead of kinking.
static func smooth(pts: Array, per: int = 6) -> Array:
	var out: Array = []
	var n := pts.size()
	for i in n - 1:
		var p0: Vector3 = pts[maxi(i - 1, 0)]
		var p1: Vector3 = pts[i]
		var p2: Vector3 = pts[i + 1]
		var p3: Vector3 = pts[mini(i + 2, n - 1)]
		for k in per:
			var t := float(k) / float(per)
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t))
	out.append(pts[n - 1])
	return out

## Chain of interlocked links along a path.
static func chain(parent: Node3D, pts: Array, link: float, mat: Material) -> void:
	var path := smooth(pts, 8)
	var acc := 0.0
	var idx := 0
	for i in path.size() - 1:
		var a: Vector3 = path[i]
		var b: Vector3 = path[i + 1]
		acc += a.distance_to(b)
		if acc < link * 1.5:
			continue
		acc = 0.0
		var dir := (b - a).normalized()
		var side := dir.cross(Vector3.FORWARD if idx % 2 == 0 else Vector3.UP)
		if side.length_squared() < 0.01:
			side = dir.cross(Vector3.RIGHT)
		var mi := tor(parent, link, link * 0.28, b, mat, side.normalized())
		mi.scale = Vector3(1.0, 1.0, 1.0)
		idx += 1

## Helix of thin tube around the Y axis (energy coils on the rapier, lance, javelin; wire wraps).
static func helix(parent: Node3D, y0: float, y1: float, r0: float, r1: float, turns: float, thick: float, mat: Material) -> MeshInstance3D:
	var pts: Array = []
	var steps := int(turns * 14.0) + 2
	for i in steps + 1:
		var t := float(i) / float(steps)
		var a := t * turns * TAU
		var r := lerpf(r0, r1, t)
		pts.append(Vector3(cos(a) * r, lerpf(y0, y1, t), sin(a) * r))
	return swp(parent, pts, thick, mat, thick, 5)

## Wrapped grip: a core with bound rings from y0 to y1.
static func grip(parent: Node3D, y0: float, y1: float, r: float, wrap: Material, core: Material = null) -> void:
	tube(parent, Vector3(0, y0, 0), Vector3(0, y1, 0), r, core if core != null else poly())
	var count := maxi(int((y1 - y0) / 0.021), 2)
	for i in count:
		tor(parent, r, 0.0052, Vector3(0, lerpf(y0, y1, (float(i) + 0.5) / float(count)), 0), wrap)

## Straight shaft with collars.
static func shaft(parent: Node3D, y0: float, y1: float, r: float, mat: Material) -> void:
	tube(parent, Vector3(0, y0, 0), Vector3(0, y1, 0), r, mat)

# ---- outlines (all return {"pts", "e0", "e1"}: e0..e1 = the cutting-edge segments) ----

## Single-edged blade: edge toward -X, tip sweeping to the spine. curve bends the blade toward the spine (+X).
static func o_curved(length: float, w0: float, w1: float, curve: float, tip: float, y0: float, belly: float = 0.0, steps: int = 10) -> Dictionary:
	var pts := PackedVector2Array()
	var spine: Array = []
	var body := 1.0 - tip
	for i in steps + 1:
		var t := body * float(i) / float(steps)
		var w := lerpf(w0, w1, t) * (1.0 + belly * sin(PI * t))
		var xc := curve * t * t
		pts.append(Vector2(xc - w * 0.5, y0 + length * t))
		spine.append(Vector2(xc + lerpf(w0, w1, t) * 0.5, y0 + length * t))
	var tip_steps := 5
	for i in range(1, tip_steps + 1):
		var sfrac := float(i) / float(tip_steps)
		var t2 := body + tip * sfrac
		var w2 := lerpf(w0, w1, t2)
		var xc2 := curve * t2 * t2
		var x_edge := lerpf(xc2 - w2 * 0.5, xc2 + w2 * 0.5, sfrac * sfrac)
		pts.append(Vector2(x_edge, y0 + length * t2))
	var e1 := pts.size() - 1
	for i in range(spine.size() - 1, -1, -1):
		pts.append(spine[i])
	return {"pts": pts, "e0": 0, "e1": e1}

## Symmetric leaf / dagger / spear head, both edges sharp.
static func o_leaf(length: float, width: float, y0: float, base_w: float, widest: float = 0.3) -> Dictionary:
	var h := width * 0.5
	var b := base_w * 0.5
	var pts := P([-b, y0, -h * 0.85, y0 + length * widest * 0.5, -h, y0 + length * widest, -h * 0.55, y0 + length * (widest + 1.0) * 0.5,
		0.0, y0 + length, h * 0.55, y0 + length * (widest + 1.0) * 0.5, h, y0 + length * widest, h * 0.85, y0 + length * widest * 0.5, b, y0])
	return {"pts": pts, "e0": 0, "e1": 8}

## Hooked blade along a circular arc (scythe, sickle): the concave inner side is the cutting edge.
static func o_arc(centre: Vector2, radius: float, a0_deg: float, a1_deg: float, w0: float, steps: int = 12) -> Dictionary:
	var pts := PackedVector2Array()
	var inner: Array = []
	for i in steps + 1:
		var t := float(i) / float(steps)
		var a := deg_to_rad(lerpf(a0_deg, a1_deg, t))
		var w := w0 * (1.0 - pow(t, 1.6))
		var d := Vector2(cos(a), sin(a))
		pts.append(centre + d * (radius + w * 0.55))
		if i < steps:
			inner.append(centre + d * (radius - w * 0.45))
	for i in range(inner.size() - 1, -1, -1):
		pts.append(inner[i])
	return {"pts": pts, "e0": steps, "e1": steps * 2}

static func BL(parent: Node3D, o: Dictionary, thick: float, bevel: float, edge: Material, mat: Material = null) -> MeshInstance3D:
	return B(parent, o["pts"], thick, mat if mat != null else steel(), bevel, edge, int(o["e0"]), int(o["e1"]))

# ================================================================= sheet 1: melee

static func _katana(r: Node3D) -> void:
	grip(r, -0.13, 0.125, 0.017, poly(), dark())
	for i in 6: # diamond pattern of the wrap, lit from inside
		tor(r, 0.0185, 0.0028, Vector3(0, -0.11 + float(i) * 0.042, 0), neon(1))
	lat(r, [0.0, -0.152, 0.02, -0.148, 0.022, -0.13, 0.017, -0.128], brass())
	lat(r, [0.0, 0.126, 0.046, 0.127, 0.048, 0.132, 0.046, 0.137, 0.0, 0.138], brass(), 22)
	lat(r, [0.02, 0.138, 0.019, 0.166, 0.0, 0.166], brass(), 8)
	var o := o_curved(0.76, 0.036, 0.03, 0.055, 0.13, 0.15)
	BL(r, o, 0.008, 0.015, neon(1))
	rib(r, P([0.016, 0.19, 0.032, 0.5, 0.06, 0.8]), 0.003, 0.0046, neon(1))

static func _greatsword(r: Node3D) -> void:
	grip(r, -0.2, 0.16, 0.021, leather())
	lat(r, [0.0, -0.265, 0.026, -0.255, 0.034, -0.235, 0.026, -0.212, 0.018, -0.2], dark())
	sph(r, 0.017, Vector3(0, -0.238, 0.03), neon(1))
	sph(r, 0.017, Vector3(0, -0.238, -0.03), neon(1))
	tube(r, Vector3(-0.21, 0.185, 0), Vector3(0.21, 0.185, 0), 0.017, dark())
	for sx in [-1.0, 1.0]:
		var s: float = sx
		lat(r, [0.0, 0.0, 0.024, 0.006, 0.024, 0.03, 0.0, 0.036], steel()).transform = Transform3D(_basis_y(Vector3(s, 0, 0)), Vector3(s * 0.2, 0.185, 0))
		tube(r, Vector3(s * 0.085, 0.27, 0), Vector3(s * 0.035, 0.27, 0), 0.011, dark())
		sph(r, 0.014, Vector3(s * 0.09, 0.27, 0), steel())
	box(r, Vector3(0.09, 0.085, 0.03), Vector3(0, 0.235, 0), dark())
	sph(r, 0.026, Vector3(0, 0.2, 0.012), neon(1), 0.6)
	sph(r, 0.026, Vector3(0, 0.2, -0.012), neon(1), 0.6)
	var o := o_leaf(1.14, 0.125, 0.27, 0.1, 0.84)
	BL(r, o, 0.013, 0.016, neon(1))
	rib(r, P([0.0, 0.3, 0.0, 1.2]), 0.012, 0.0072, neon(1)) # the glowing fuller
	rib(r, P([-0.016, 0.3, -0.016, 1.12]), 0.008, 0.0074, dark())
	rib(r, P([0.016, 0.3, 0.016, 1.12]), 0.008, 0.0074, dark())

## Zweihander: very long two-hand grip with a pear pommel, wide cross guard with down-curled quillons and side rings,
## a leather-wrapped ricasso with parrying hooks, then a long straight double-edged blade with a glowing fuller.
static func _zweihander(r: Node3D) -> void:
	grip(r, -0.3, 0.17, 0.02, leather())
	tor(r, 0.022, 0.006, Vector3(0, -0.065, 0), brass()) # swell ring between the hands
	lat(r, [0.0, -0.39, 0.022, -0.385, 0.036, -0.36, 0.034, -0.33, 0.022, -0.308, 0.016, -0.3], steel()) # pear pommel
	sph(r, 0.012, Vector3(0, -0.392, 0), neon(1))
	# Cross guard: straight bar, quillons curling down at the tips, a side ring each face.
	tube(r, Vector3(-0.2, 0.185, 0), Vector3(0.2, 0.185, 0), 0.014, steel())
	for sx in [-1.0, 1.0]:
		var s: float = sx
		swp(r, smooth(V([s * 0.2, 0.185, 0, s * 0.26, 0.175, 0, s * 0.285, 0.14, 0, s * 0.27, 0.11, 0])), 0.013, steel(), 0.008)
		sph(r, 0.015, Vector3(s * 0.27, 0.108, 0), dark())
		tor(r, 0.045, 0.006, Vector3(0, 0.15, s * 0.03), steel(), Vector3(0, 0, 1))
	box(r, Vector3(0.07, 0.04, 0.034), Vector3(0, 0.185, 0), dark())
	sph(r, 0.018, Vector3(0, 0.185, 0.018), neon(1), 0.6)
	sph(r, 0.018, Vector3(0, 0.185, -0.018), neon(1), 0.6)
	# Ricasso: blunt, leather-wrapped section for a third hand position, ended by the parrying hooks.
	box(r, Vector3(0.05, 0.16, 0.012), Vector3(0, 0.285, 0), steel())
	for i in 6:
		tor(r, 0.028, 0.004, Vector3(0, 0.215 + float(i) * 0.024, 0), leather(), Vector3.UP)
	for sx in [-1.0, 1.0]:
		var s2: float = sx
		swp(r, smooth(V([s2 * 0.024, 0.37, 0, s2 * 0.07, 0.385, 0, s2 * 0.095, 0.36, 0])), 0.009, steel(), 0.004)
	# Blade: long, straight, double-edged, tapering to a reinforced point.
	var pts := P([-0.03, 0.365, -0.046, 0.4, -0.044, 0.9, -0.038, 1.3, -0.022, 1.45, 0.0, 1.52, 0.022, 1.45, 0.038, 1.3, 0.044, 0.9, 0.046, 0.4, 0.03, 0.365])
	B(r, pts, 0.011, steel(), 0.014, neon(1), 1, 9)
	rib(r, P([0.0, 0.42, 0.0, 1.32]), 0.011, 0.0064, neon(1)) # glowing fuller
	rib(r, P([-0.014, 0.42, -0.012, 1.26]), 0.006, 0.0066, dark())
	rib(r, P([0.014, 0.42, 0.012, 1.26]), 0.006, 0.0066, dark())

## Fire Axe (tech): composite haft with a ribbed two-hand grip and a neon strip, a breaching head with a wide bit, a pick
## spike on the back, an armoured socket with a glowing power cell, and a capped pommel.
static func _fire_axe(r: Node3D) -> void:
	shaft(r, -0.36, 0.74, 0.016, poly())
	grip(r, -0.34, -0.02, 0.019, poly(), dark())
	grip(r, 0.2, 0.36, 0.018, leather())
	box(r, Vector3(0.006, 0.62, 0.008), Vector3(0.0165, 0.13, 0), neon(1)) # LED strip down the haft
	lat(r, [0.0, -0.4, 0.024, -0.395, 0.026, -0.37, 0.02, -0.35, 0.016, -0.345], steel())
	sph(r, 0.01, Vector3(0, -0.402, 0), neon(2))
	for y in [-0.01, 0.19, 0.37]:
		lat(r, [0.016, y - 0.012, 0.021, y - 0.008, 0.021, y + 0.008, 0.016, y + 0.012], steel())
	# Socket housing with the power cell.
	box(r, Vector3(0.07, 0.2, 0.05), Vector3(0, 0.66, 0), dark())
	box(r, Vector3(0.074, 0.03, 0.054), Vector3(0, 0.57, 0), steel())
	box(r, Vector3(0.074, 0.03, 0.054), Vector3(0, 0.75, 0), steel())
	tube(r, Vector3(0, 0.62, -0.03), Vector3(0, 0.62, 0.03), 0.017, glass())
	tube(r, Vector3(0, 0.62, -0.032), Vector3(0, 0.62, 0.032), 0.009, neon(2))
	# The bit (edge toward -X) and the pick spike (+X).
	var bit := P([-0.03, 0.59, -0.1, 0.565, -0.175, 0.525, -0.205, 0.6, -0.212, 0.68, -0.2, 0.765, -0.17, 0.81, -0.1, 0.775, -0.03, 0.75])
	B(r, bit, 0.016, red(), 0.012, neon(1), 2, 6) # fire-engine red head, neon-lit cutting edge
	rib(r, P([-0.06, 0.6, -0.13, 0.58, -0.16, 0.66, -0.13, 0.75, -0.06, 0.73]), 0.007, 0.0095, neon(2))
	B(r, P([0.03, 0.61, 0.03, 0.73, 0.1, 0.69, 0.2, 0.662, 0.1, 0.638]), 0.02, red(), 0.008, steel(), 2, 3)
	for y in [0.6, 0.72]:
		tube(r, Vector3(-0.05, y, -0.014), Vector3(-0.05, y, 0.014), 0.007, brass())
	cone(r, Vector3(0, 0.76, 0), Vector3.UP, 0.06, 0.016, steel())

## Battleaxe: long leather-wrapped haft with langets, two crescent bits (double-bit), a spear spike on top and a spiked
## butt cap. Rivets, a glowing seam on each bit and a rarity-lit core between the heads.
static func _battleaxe(r: Node3D) -> void:
	shaft(r, -0.5, 0.95, 0.019, wood())
	for i in 12:
		tor(r, 0.021, 0.0055, Vector3(0, -0.42 + float(i) * 0.024, 0), leather())
	for i in 4:
		tor(r, 0.021, 0.0055, Vector3(0, 0.22 + float(i) * 0.024, 0), leather())
	cone(r, Vector3(0, -0.5, 0), Vector3.DOWN, 0.07, 0.022, steel())
	lat(r, [0.0, -0.48, 0.026, -0.475, 0.026, -0.45, 0.019, -0.44], steel())
	for sx in [-1.0, 1.0]: # langets
		box(r, Vector3(0.008, 0.2, 0.03), Vector3(float(sx) * 0.022, 0.62, 0), steel())
	box(r, Vector3(0.08, 0.26, 0.06), Vector3(0, 0.8, 0), dark())
	box(r, Vector3(0.084, 0.05, 0.064), Vector3(0, 0.8, 0), neon(2))
	for sx in [-1.0, 1.0]:
		var s: float = sx
		var pts := P([s * 0.04, 0.7, s * 0.12, 0.64, s * 0.23, 0.56, s * 0.27, 0.68, s * 0.285, 0.8, s * 0.27, 0.92, s * 0.23, 1.04, s * 0.12, 0.96, s * 0.04, 0.9])
		B(r, pts, 0.017, steel(), 0.014, neon(1), 2, 6)
		rib(r, P([s * 0.08, 0.72, s * 0.19, 0.66, s * 0.235, 0.8, s * 0.19, 0.94, s * 0.08, 0.88]), 0.007, 0.0105, neon(1))
		for y in [0.74, 0.86]:
			tube(r, Vector3(s * 0.06, y, -0.016), Vector3(s * 0.06, y, 0.016), 0.008, brass())
	cone(r, Vector3(0, 0.93, 0), Vector3.UP, 0.2, 0.024, steel())
	sph(r, 0.012, Vector3(0, 1.13, 0), neon(2))

static func _rapier(r: Node3D) -> void:
	grip(r, -0.1, 0.085, 0.014, poly(), dark())
	lat(r, [0.0, -0.15, 0.018, -0.14, 0.022, -0.122, 0.014, -0.1], steel())
	tor(r, 0.016, 0.004, Vector3(0, -0.125, 0), neon(1))
	lat(r, [0.012, 0.085, 0.05, 0.095, 0.066, 0.118, 0.07, 0.14, 0.066, 0.145, 0.06, 0.122, 0.046, 0.104, 0.012, 0.096], steel(), 22) # cup guard
	tube(r, Vector3(-0.1, 0.1, 0), Vector3(0.1, 0.1, 0), 0.006, steel())
	swp(r, smooth(V([-0.066, 0.13, 0, -0.085, 0.05, 0.0, -0.07, -0.06, 0, -0.02, -0.128, 0])), 0.0055, steel()) # knuckle bow
	swp(r, smooth(V([0.066, 0.13, 0, 0.06, 0.17, 0.035, 0.0, 0.19, 0.05, -0.06, 0.17, 0.035, -0.066, 0.13, 0])), 0.0045, steel())
	sph(r, 0.013, Vector3(0, 0.15, 0.0), neon(1))
	tube(r, Vector3(0, 0.14, 0), Vector3(0, 1.1, 0), 0.0085, steel(), 0.0012, 6)
	helix(r, 0.2, 1.02, 0.024, 0.008, 5.5, 0.0032, neon(1))

static func _scimitar(r: Node3D) -> void:
	swp(r, smooth(V([0.02, -0.14, 0, 0.004, -0.07, 0, 0.0, 0.0, 0, 0.0, 0.11, 0])), 0.018, poly())
	for i in 9:
		var y := -0.115 + float(i) * 0.026
		tor(r, 0.0185, 0.0045, Vector3(0.012 * pow(maxf(-y, 0.0) / 0.12, 2.0), y, 0), leather())
	lat(r, [0.0, 0.0, 0.03, 0.006, 0.026, 0.03, 0.0, 0.04], brass()).transform = Transform3D(_basis_y(Vector3(0.35, -1, 0)), Vector3(0.022, -0.135, 0))
	B(r, P([-0.085, 0.112, -0.05, 0.1, 0.05, 0.1, 0.075, 0.13, 0.045, 0.15, -0.05, 0.15, -0.1, 0.135]), 0.026, brass(), 0.006)
	sph(r, 0.017, Vector3(0, 0.127, 0.01), neon(1), 0.7)
	sph(r, 0.017, Vector3(0, 0.127, -0.01), neon(1), 0.7)
	var o := o_curved(0.8, 0.052, 0.082, 0.2, 0.24, 0.15, 0.1, 12)
	BL(r, o, 0.008, 0.016, neon(2))
	rib(r, P([0.02, 0.2, 0.05, 0.42, 0.1, 0.62]), 0.006, 0.0046, neon(1))
	for i in 4: # spine notches
		var t := 0.12 + float(i) * 0.07
		box(r, Vector3(0.012, 0.022, 0.011), Vector3(0.2 * t * t + 0.03, 0.15 + 0.8 * t, 0), dark(), Vector3(0, 0, -0.3 * t))

static func _cleaver(r: Node3D) -> void:
	B(r, P([-0.02, -0.14, 0.022, -0.14, 0.03, -0.1, 0.022, 0.11, -0.022, 0.11, -0.03, -0.02]), 0.03, poly(), 0.007)
	for y in [-0.1, -0.02, 0.06]:
		tube(r, Vector3(0, y, -0.017), Vector3(0, y, 0.017), 0.0065, brass())
	tor(r, 0.016, 0.006, Vector3(0, -0.15, 0), steel(), Vector3(0, 0, 1))
	var pts := P([0.03, 0.11, -0.04, 0.115, -0.165, 0.15, -0.172, 0.47, -0.14, 0.5, 0.01, 0.5, 0.04, 0.47, 0.04, 0.16])
	B(r, pts, 0.011, steel(), 0.018, neon(1), 1, 4)
	box(r, Vector3(0.03, 0.3, 0.02), Vector3(0.03, 0.31, 0), dark())
	rib(r, P([0.03, 0.2, 0.03, 0.44]), 0.007, 0.0105, neon(2))
	tor(r, 0.016, 0.005, Vector3(-0.02, 0.455, 0), dark(), Vector3(0, 0, 1))
	# The saw-gear drive at the heel of the blade.
	var gear := Node3D.new()
	r.add_child(gear)
	gear.position = Vector3(-0.045, 0.165, 0)
	tube(gear, Vector3(0, 0, -0.011), Vector3(0, 0, 0.011), 0.04, brass(), -1.0, 20)
	tube(gear, Vector3(0, 0, -0.013), Vector3(0, 0, 0.013), 0.014, dark())
	for i in 12:
		var a := TAU * float(i) / 12.0
		box(gear, Vector3(0.014, 0.012, 0.012), Vector3(cos(a), sin(a), 0) * 0.044, steel(), Vector3(0, 0, a))

static func _machete(r: Node3D) -> void:
	B(r, P([-0.024, -0.14, 0.02, -0.14, 0.03, -0.11, 0.022, 0.1, -0.022, 0.1, -0.03, 0.06, -0.022, 0.02, -0.03, -0.03, -0.022, -0.08, -0.034, -0.12]), 0.03, poly(), 0.007)
	B(r, P([-0.05, 0.098, 0.03, 0.098, 0.03, 0.125, -0.036, 0.125, -0.06, 0.112]), 0.034, brass(), 0.005)
	tube(r, Vector3(0, -0.11, -0.017), Vector3(0, -0.11, 0.017), 0.008, brass())
	var o := o_curved(0.58, 0.06, 0.1, 0.03, 0.26, 0.125, 0.0, 10)
	BL(r, o, 0.008, 0.016, neon(1))
	rib(r, P([0.012, 0.17, 0.02, 0.42]), 0.012, 0.0046, neon(1))
	for i in 5: # saw-back teeth
		var t := 0.3 + float(i) * 0.07
		cone(r, Vector3(0.03 * t * t + lerpf(0.03, 0.05, t), 0.125 + 0.58 * t, 0), Vector3(1, 0.5, 0), 0.016, 0.007, dark(), 4)

static func _scythe(r: Node3D) -> void:
	swp(r, smooth(V([0.05, -0.8, 0, 0.0, -0.4, 0, -0.012, 0.0, 0, 0.0, 0.45, 0, 0.05, 0.84, 0])), 0.017, dark(), 0.015, 10)
	for y in [-0.05, 0.0, 0.05, -0.55, -0.5]:
		tor(r, 0.02, 0.006, Vector3(-0.012 if y > -0.2 else 0.012, y, 0), leather())
	lat(r, [0.0, 0.0, 0.03, 0.01, 0.02, 0.06, 0.0, 0.07], steel()).transform = Transform3D(_basis_y(Vector3(0.12, -1, 0)), Vector3(0.052, -0.8, 0))
	box(r, Vector3(0.09, 0.1, 0.05), Vector3(0.04, 0.83, 0), dark(), Vector3(0, 0, -0.25))
	sph(r, 0.03, Vector3(0.04, 0.84, 0.022), neon(1), 0.6)
	sph(r, 0.03, Vector3(0.04, 0.84, -0.022), neon(1), 0.6)
	var o := o_arc(Vector2(-0.07, 0.2), 0.66, 78.0, 196.0, 0.17, 14)
	BL(r, o, 0.01, 0.034, neon(1))
	swp(r, smooth(V([0.02, 0.6, 0.02, -0.06, 0.72, 0.03, -0.2, 0.8, 0.012])), 0.006, brass(), 0.006, 6) # power cable to the blade
	rib(r, P([-0.02, 0.87, -0.3, 0.83, -0.52, 0.7]), 0.006, 0.0056, neon(1))

static func _trident(r: Node3D) -> void:
	shaft(r, -0.72, 0.72, 0.014, dark())
	cone(r, Vector3(0, -0.72, 0), Vector3.DOWN, 0.09, 0.016, steel())
	lat(r, [0.014, -0.73, 0.022, -0.725, 0.022, -0.7, 0.014, -0.695], brass())
	for i in 12:
		tor(r, 0.0155, 0.005, Vector3(0, -0.12 + float(i) * 0.022, 0), brass())
	tor(r, 0.02, 0.006, Vector3(0, 0.3, 0), neon(1))
	tor(r, 0.03, 0.004, Vector3(0, 0.3, 0), neon(2), Vector3(0.3, 1, 0))
	lat(r, [0.014, 0.66, 0.03, 0.68, 0.03, 0.74, 0.018, 0.76], dark())
	B(r, P([-0.15, 0.74, -0.11, 0.7, 0.11, 0.7, 0.15, 0.74, 0.12, 0.79, 0.0, 0.775, -0.12, 0.79]), 0.03, dark(), 0.008)
	BL(r, o_leaf(0.4, 0.062, 0.76, 0.034, 0.7), 0.012, 0.014, neon(1))
	for sx in [-1.0, 1.0]:
		var s: float = sx
		var o := o_leaf(0.3, 0.05, 0.0, 0.03, 0.68)
		B(r, tf(o["pts"], Vector2(s * 0.13, 0.77), -s * 0.1), 0.011, steel(), 0.012, neon(1), 0, 8)
		B(r, tf(P([0.0, 0.0, 0.05, 0.02, 0.0, 0.09]), Vector2(s * 0.15, 0.93), 0.0, Vector2(s, 1.0)), 0.01, steel(), 0.006, neon(1), 0, 2) # barb
		B(r, tf(P([0.0, 0.0, -0.05, 0.03, 0.0, 0.07]), Vector2(s * 0.022, 1.0), 0.0, Vector2(-s, 1.0)), 0.01, steel(), 0.006, neon(1), 0, 2)

static func _glaive(r: Node3D) -> void:
	shaft(r, -0.72, 0.7, 0.014, poly())
	for i in 7:
		tor(r, 0.0155, 0.0045, Vector3(0, -0.07 + float(i) * 0.023, 0), leather())
	lat(r, [0.0, -0.8, 0.012, -0.76, 0.022, -0.74, 0.022, -0.71, 0.014, -0.7], steel())
	tor(r, 0.019, 0.005, Vector3(0, -0.69, 0), neon(1))
	lat(r, [0.014, 0.6, 0.026, 0.62, 0.028, 0.7, 0.02, 0.75], dark())
	for y in [0.635, 0.665, 0.695]:
		tor(r, 0.028, 0.0042, Vector3(0, y, 0), neon(2))
	box(r, Vector3(0.05, 0.05, 0.03), Vector3(0.0, 0.76, 0), dark())
	var o := o_curved(0.52, 0.075, 0.1, 0.1, 0.34, 0.78, 0.12, 10)
	BL(r, o, 0.009, 0.024, neon(1))
	B(r, P([0.03, 0.8, 0.1, 0.83, 0.03, 0.9]), 0.009, steel(), 0.007, neon(2), 0, 2) # back hook
	rib(r, P([0.015, 0.83, 0.04, 1.05]), 0.006, 0.0052, neon(2))
	swp(r, smooth(V([0.016, 0.3, 0, 0.05, 0.42, 0.0, 0.03, 0.55, 0.0, 0.03, 0.62, 0])), 0.0045, brass(), 0.0045, 6)

static func _lance(r: Node3D) -> void:
	grip(r, -0.1, 0.1, 0.019, leather())
	shaft(r, -0.42, -0.1, 0.022, dark())
	lat(r, [0.0, -0.5, 0.014, -0.47, 0.03, -0.44, 0.03, -0.41, 0.022, -0.4], steel())
	lat(r, [0.022, 0.1, 0.12, 0.13, 0.125, 0.15, 0.07, 0.23, 0.05, 0.27], dark(), 26) # vamplate
	tor(r, 0.118, 0.006, Vector3(0, 0.14, 0), neon(1))
	lat(r, [0.05, 0.27, 0.052, 0.3, 0.046, 0.5, 0.03, 1.1, 0.012, 1.62, 0.0, 1.8], steel(), 22)
	for y in [0.29, 0.34]:
		tor(r, 0.052, 0.005, Vector3(0, y, 0), brass())
	helix(r, 0.36, 1.7, 0.062, 0.012, 6.0, 0.0045, neon(1))
	# Hand cage behind the vamplate, as on the sheet.
	swp(r, smooth(V([0.022, 0.09, 0, 0.09, 0.05, 0, 0.1, -0.06, 0, 0.03, -0.11, 0])), 0.007, steel())
	box(r, Vector3(0.012, 0.05, 0.012), Vector3(0.05, -0.02, 0), brass())

static func _morning_star(r: Node3D) -> void:
	grip(r, -0.15, 0.14, 0.018, leather())
	shaft(r, 0.14, 0.5, 0.015, steel())
	lat(r, [0.0, -0.24, 0.01, -0.2, 0.024, -0.175, 0.024, -0.155, 0.018, -0.15], steel())
	for y in [0.15, 0.3, 0.47]:
		lat(r, [0.015, y - 0.012, 0.023, y - 0.006, 0.023, y + 0.006, 0.015, y + 0.012], dark())
	var c := Vector3(0, 0.6, 0)
	sph(r, 0.092, c, dark())
	tor(r, 0.093, 0.006, c, steel())
	tor(r, 0.093, 0.006, c, steel(), Vector3(1, 0, 0))
	sph(r, 0.03, c + Vector3(0, 0, 0.074), neon(1), 0.7)
	sph(r, 0.03, c + Vector3(0, 0, -0.074), neon(1), 0.7)
	for i in 22: # spikes on a Fibonacci sphere, each with a lit tip
		var y := 1.0 - 2.0 * (float(i) + 0.5) / 22.0
		var rad := sqrt(1.0 - y * y)
		var a := float(i) * 2.399963
		var d := Vector3(cos(a) * rad, y, sin(a) * rad)
		if absf(d.z) > 0.9:
			continue
		cone(r, c + d * 0.085, d, 0.075, 0.017, steel(), 6)
		cone(r, c + d * 0.136, d, 0.03, 0.0065, neon(1), 5)

static func _club(r: Node3D) -> void:
	lat(r, [0.0, -0.16, 0.026, -0.155, 0.028, -0.14, 0.017, -0.125, 0.017, 0.12, 0.022, 0.3, 0.04, 0.52, 0.044, 0.72, 0.036, 0.76, 0.0, 0.765], wood(), 20)
	for i in 10:
		tor(r, 0.0178, 0.0048, Vector3(0, -0.11 + float(i) * 0.024, 0), leather())
	for y in [0.2, 0.34]:
		lat(r, [0.02, y - 0.02, 0.028, y - 0.016, 0.03, y + 0.016, 0.022, y + 0.02], dark())
	tor(r, 0.03, 0.005, Vector3(0, 0.27, 0), neon(1))
	for i in 4:
		var a0 := TAU * float(i) / 4.0 + PI * 0.25
		box(r, Vector3(0.008, 0.2, 0.005), Vector3(cos(a0) * 0.0425, 0.58, sin(a0) * 0.0425), neon(1), Vector3(0, -a0 + PI * 0.5, 0))
	helix(r, 0.42, 0.72, 0.043, 0.047, 4.5, 0.0035, steel())
	for i in 4: # steel straps along the barrel
		var a := TAU * float(i) / 4.0
		box(r, Vector3(0.012, 0.3, 0.006), Vector3(cos(a) * 0.045, 0.57, sin(a) * 0.045), steel(), Vector3(0, -a + PI * 0.5, 0))
	lat(r, [0.03, 0.725, 0.047, 0.73, 0.047, 0.75, 0.036, 0.765], brass())

static func _sledgehammer(r: Node3D) -> void:
	shaft(r, -0.46, 0.66, 0.017, wood())
	for i in 9:
		tor(r, 0.0185, 0.005, Vector3(0, -0.1 + float(i) * 0.025, 0), leather())
	lat(r, [0.0, -0.5, 0.022, -0.49, 0.024, -0.46, 0.017, -0.45], steel())
	for y in [0.3, 0.6]:
		lat(r, [0.017, y - 0.02, 0.024, y - 0.014, 0.024, y + 0.014, 0.017, y + 0.02], brass())
	var head := Node3D.new()
	r.add_child(head)
	head.position = Vector3(0, 0.73, 0)
	head.scale = Vector3.ONE * 1.25
	head.rotation.z = PI * 0.5 # the lathe axis becomes the X axis
	lat(head, [0.0, -0.2, 0.085, -0.2, 0.1, -0.185, 0.1, -0.14, 0.075, -0.125, 0.075, -0.07, 0.092, -0.06, 0.092, 0.06, 0.075, 0.07,
		0.075, 0.125, 0.1, 0.14, 0.1, 0.185, 0.085, 0.2, 0.0, 0.2], steel(), 8)
	for sx in [-1.0, 1.0]:
		var s: float = sx
		lat(head, [0.068, s * 0.072, 0.0685, s * 0.123] if s > 0.0 else [0.0685, -0.123, 0.068, -0.072], neon(1), 8)
	box(r, Vector3(0.12, 0.16, 0.236), Vector3(0, 0.73, 0), dark())
	box(r, Vector3(0.06, 0.09, 0.244), Vector3(0, 0.735, 0), neon(2))
	box(r, Vector3(0.126, 0.014, 0.19), Vector3(0, 0.645, 0), neon(1))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			tube(r, Vector3(float(sx) * 0.042, 0.795, float(sz) * 0.118), Vector3(float(sx) * 0.042, 0.795, float(sz) * 0.123), 0.009, brass())

static func _tonfa(r: Node3D) -> void:
	# Main baton runs along +Y; the side handle (what the fist holds) sticks out toward +X at the origin.
	tube(r, Vector3(0, -0.15, 0), Vector3(0, 0.44, 0), 0.017, poly(), -1.0, 16)
	lat(r, [0.0, -0.16, 0.019, -0.155, 0.019, -0.13, 0.017, -0.128], steel())
	lat(r, [0.017, 0.43, 0.019, 0.432, 0.019, 0.455, 0.0, 0.46], steel())
	box(r, Vector3(0.006, 0.5, 0.008), Vector3(-0.0165, 0.16, 0), neon(2))
	box(r, Vector3(0.006, 0.5, 0.008), Vector3(0.0165, 0.19, 0), neon(1))
	lat(r, [0.017, -0.03, 0.026, -0.024, 0.026, 0.024, 0.017, 0.03], steel(), 8)
	tube(r, Vector3(0.02, 0, 0), Vector3(0.13, 0, 0), 0.014, leather())
	for i in 4:
		tor(r, 0.0152, 0.004, Vector3(0.045 + float(i) * 0.022, 0, 0), poly(), Vector3(1, 0, 0))
	lat(r, [0.014, 0.0, 0.022, 0.004, 0.022, 0.02, 0.0, 0.026], steel()).transform = Transform3D(_basis_y(Vector3(1, 0, 0)), Vector3(0.128, 0, 0))

static func _nunchaku(r: Node3D) -> void:
	var b := Node3D.new()
	r.add_child(b)
	b.transform = Transform3D(Basis(Vector3(0, 0, 1), -2.2), Vector3(0.26, 0.2, 0))
	for h in [r, b]:
		var n: Node3D = h
		lat(n, [0.0, -0.16, 0.017, -0.155, 0.02, -0.1, 0.02, 0.1, 0.016, 0.155, 0.0, 0.16], poly(), 8)
		for y in [-0.135, -0.105, 0.105, 0.135]:
			tor(n, 0.02, 0.005, Vector3(0, y, 0), neon(2) if absf(y) > 0.12 else steel())
		for k in 4:
			var a := TAU * float(k) / 4.0 + PI * 0.25
			box(n, Vector3(0.005, 0.17, 0.005), Vector3(cos(a) * 0.0195, 0, sin(a) * 0.0195), neon(1))
		tor(n, 0.008, 0.003, Vector3(0, 0.168, 0), steel(), Vector3(0, 0, 1))
	chain(r, V([0, 0.17, 0, 0.03, 0.3, 0, 0.13, 0.36, 0, 0.215, 0.3, 0]), 0.011, steel())

static func _kusarigama(r: Node3D) -> void:
	grip(r, -0.15, 0.3, 0.016, leather(), wood())
	lat(r, [0.016, -0.17, 0.021, -0.165, 0.021, -0.14, 0.016, -0.135], brass())
	lat(r, [0.016, 0.3, 0.024, 0.305, 0.026, 0.36, 0.018, 0.38], dark())
	sph(r, 0.018, Vector3(0.0, 0.34, 0.02), neon(1), 0.6)
	sph(r, 0.018, Vector3(0.0, 0.34, -0.02), neon(1), 0.6)
	var o := o_arc(Vector2(-0.05, 0.13), 0.27, 76.0, 190.0, 0.085, 12)
	BL(r, o, 0.008, 0.022, neon(1))
	rib(r, P([-0.03, 0.42, -0.2, 0.37, -0.3, 0.27]), 0.005, 0.0046, neon(2))
	tor(r, 0.012, 0.004, Vector3(0, -0.185, 0), steel(), Vector3(0, 0, 1))
	chain(r, V([0, -0.2, 0, -0.07, -0.3, 0.02, -0.2, -0.33, 0.0, -0.3, -0.24, -0.02, -0.28, -0.1, 0.0, -0.16, -0.06, 0.02, -0.07, -0.14, 0.03, -0.08, -0.26, 0.0, -0.02, -0.36, 0.0, 0.08, -0.4, 0.0]), 0.011, steel())
	var w := Node3D.new()
	r.add_child(w)
	w.transform = Transform3D(Basis(Vector3(0, 0, 1), -1.2), Vector3(0.14, -0.42, 0))
	lat(w, [0.0, -0.06, 0.026, -0.05, 0.03, 0.0, 0.026, 0.05, 0.012, 0.06], steel(), 16)
	for y in [-0.025, 0.0, 0.025]:
		tor(w, 0.03, 0.005, Vector3(0, y, 0), neon(2))

static func _whip(r: Node3D) -> void:
	grip(r, -0.12, 0.12, 0.017, leather())
	lat(r, [0.0, -0.15, 0.022, -0.14, 0.024, -0.125, 0.017, -0.12], brass())
	tor(r, 0.03, 0.005, Vector3(0, -0.175, 0), leather(), Vector3(0, 0, 1))
	lat(r, [0.017, 0.12, 0.023, 0.125, 0.021, 0.15, 0.014, 0.16], steel())
	tor(r, 0.021, 0.0045, Vector3(0, 0.1, 0), neon(2))
	# The thong: a rising loop and a full coil, as drawn on the sheet, thinning to the cracker.
	var path := smooth(V([0, 0.16, 0, 0.02, 0.36, 0.0, 0.14, 0.56, 0.02, 0.36, 0.62, 0.04, 0.52, 0.5, 0.02, 0.5, 0.3, -0.02,
		0.34, 0.2, -0.04, 0.2, 0.3, -0.02, 0.22, 0.44, 0.02, 0.36, 0.48, 0.04, 0.5, 0.36, 0.05, 0.56, 0.16, 0.03, 0.6, 0.0, 0.0]), 8)
	swp(r, path, 0.014, poly(), 0.004, 7)
	for i in range(6, path.size() - 4, 9):
		var p: Vector3 = path[i]
		var d: Vector3 = ((path[i + 1] as Vector3) - (path[i - 1] as Vector3)).normalized()
		var rr := lerpf(0.016, 0.007, float(i) / float(path.size()))
		tor(r, rr, 0.0036, p, neon(1) if (i / 9) % 2 == 0 else neon(2), d)
	var tip: Vector3 = path[path.size() - 1]
	swp(r, smooth(V([tip.x, tip.y, tip.z, tip.x + 0.03, tip.y - 0.05, 0.01, tip.x + 0.01, tip.y - 0.1, -0.01])), 0.003, neon(2), 0.001, 5)
	sph(r, 0.008, tip + Vector3(0.01, -0.1, -0.01), neon(2))

static func _katar(r: Node3D) -> void:
	for sx in [-1.0, 1.0]:
		var s: float = sx
		B(r, P([s * 0.05, -0.19, s * 0.064, -0.19, s * 0.066, 0.07, s * 0.05, 0.07]), 0.016, steel(), 0.004)
		box(r, Vector3(0.007, 0.2, 0.018), Vector3(s * 0.058, -0.07, 0), brass())
	for y in [-0.035, 0.035]:
		tube(r, Vector3(-0.058, y, 0), Vector3(0.058, y, 0), 0.012, leather())
		for i in 4:
			tor(r, 0.0128, 0.0035, Vector3(-0.033 + float(i) * 0.022, y, 0), poly(), Vector3(1, 0, 0))
	B(r, P([-0.072, 0.06, 0.072, 0.06, 0.06, 0.11, -0.06, 0.11]), 0.024, dark(), 0.006)
	sph(r, 0.014, Vector3(0, 0.085, 0.012), neon(1), 0.7)
	sph(r, 0.014, Vector3(0, 0.085, -0.012), neon(1), 0.7)
	# Split twin-prong blade with a lit channel between the prongs.
	B(r, P([-0.058, 0.11, -0.012, 0.11, -0.008, 0.4, -0.004, 0.57]), 0.011, steel(), 0.009, neon(1), 3, 4)
	B(r, P([0.012, 0.11, 0.058, 0.11, 0.004, 0.57, 0.008, 0.4]), 0.011, steel(), 0.009, neon(1), 1, 2)
	rib(r, P([0.0, 0.12, 0.0, 0.42]), 0.014, 0.003, neon(2))

static func _claws(r: Node3D) -> void:
	# Forearm gauntlet: shell, overlapping plates, knuckle housing, three hooked blades.
	lat(r, [0.04, -0.26, 0.05, -0.25, 0.056, -0.1, 0.05, 0.02, 0.044, 0.06], dark(), 14)
	for i in 3:
		var y := -0.21 + float(i) * 0.08
		lat(r, [0.052, y, 0.062, y + 0.008, 0.06, y + 0.06, 0.052, y + 0.066], steel(), 14)
	tor(r, 0.057, 0.0045, Vector3(0, -0.245, 0), neon(2))
	box(r, Vector3(0.016, 0.16, 0.03), Vector3(-0.058, -0.12, 0), neon(2))
	box(r, Vector3(0.075, 0.075, 0.13), Vector3(-0.01, 0.085, 0), dark())
	for z in [-0.042, 0.0, 0.042]:
		tube(r, Vector3(-0.05, 0.1, z), Vector3(-0.012, 0.13, z), 0.013, brass())
		var o := o_curved(0.36, 0.034, 0.024, -0.1, 0.4, 0.0, 0.0, 9)
		var bl := BL(r, {"pts": tf(o["pts"], Vector2(-0.012, 0.12)), "e0": o["e0"], "e1": o["e1"]}, 0.007, 0.01, neon(1))
		bl.position = Vector3(0.0, absf(z) * -0.25, z)
		bl.rotation = Vector3(0.0, z * 2.2, z * 7.0)
	swp(r, smooth(V([0.03, 0.02, 0.05, 0.04, 0.08, 0.06, 0.02, 0.11, 0.05])), 0.006, brass())

static func _chainsaw(r: Node3D) -> void:
	# Rear handle at the origin, engine above it, guide bar along +Y.
	swp(r, smooth(V([0.0, -0.1, 0, 0.0, 0.0, 0, 0.0, 0.1, 0])), 0.018, poly())
	swp(r, smooth(V([0.0, -0.1, 0, 0.05, -0.13, 0, 0.1, -0.05, 0, 0.09, 0.1, 0])), 0.01, poly(), 0.01, 6)
	B(r, P([-0.085, 0.09, 0.1, 0.09, 0.12, 0.15, 0.115, 0.3, 0.06, 0.36, -0.07, 0.36, -0.1, 0.3]), 0.12, dark(), 0.014)
	B(r, P([-0.07, 0.12, 0.08, 0.12, 0.09, 0.28, 0.04, 0.33, -0.06, 0.33]), 0.134, steel(), 0.01)
	swp(r, smooth(V([0.1, 0.14, 0.0, 0.17, 0.2, 0.0, 0.17, 0.34, 0.0, 0.08, 0.4, 0.0, 0.02, 0.36, 0.0])), 0.012, poly(), 0.012, 8) # top handle
	tube(r, Vector3(0.02, 0.2, 0.06), Vector3(0.02, 0.2, 0.076), 0.045, dark(), -1.0, 20) # starter housing
	tor(r, 0.034, 0.005, Vector3(0.02, 0.2, 0.077), neon(2), Vector3(0, 0, 1))
	for i in 5:
		box(r, Vector3(0.06, 0.006, 0.004), Vector3(0.02, 0.17 + float(i) * 0.015, -0.069), poly())
	tube(r, Vector3(-0.08, 0.3, -0.03), Vector3(-0.13, 0.33, -0.03), 0.014, steel())
	sph(r, 0.012, Vector3(0.09, 0.26, 0.0), neon(2))
	# Guide bar: rounded nose, lit channel, glowing teeth all the way round.
	var bar := PackedVector2Array()
	bar.append(Vector2(-0.055, 0.34))
	bar.append(Vector2(-0.055, 0.86))
	for i in 9:
		var a := PI - PI * float(i) / 8.0
		bar.append(Vector2(cos(a) * 0.055, 0.86 + sin(a) * 0.055))
	bar.append(Vector2(0.055, 0.34))
	B(r, bar, 0.012, steel(), 0.008)
	rib(r, P([0.0, 0.38, 0.0, 0.84]), 0.03, 0.0066, glow(_c2, _energy * 0.5))
	var n := bar.size()
	for i in n - 1:
		var a2 := bar[i]
		var b2 := bar[i + 1]
		var seg := a2.distance_to(b2)
		var count := maxi(int(seg / 0.03), 1)
		for k in count:
			var p := a2.lerp(b2, (float(k) + 0.5) / float(count))
			var out := Vector2((b2 - a2).y, -(b2 - a2).x).normalized()
			if out.dot(p - Vector2(0, 0.6)) < 0.0:
				out = -out
			cone(r, Vector3(p.x, p.y, 0), Vector3(out.x, out.y + 0.25, 0), 0.026, 0.008, neon(1 if (i + k) % 2 == 0 else 2), 4)

# ================================================================= sheet 2: thrown / ranged / ordnance

static func _throwing_knife(r: Node3D) -> void:
	B(r, P([-0.015, -0.11, 0.015, -0.11, 0.018, 0.0, 0.022, 0.03, -0.022, 0.03, -0.018, 0.0]), 0.009, dark(), 0.004)
	tor(r, 0.0105, 0.0035, Vector3(0, -0.075, 0), steel(), Vector3(0, 0, 1))
	tor(r, 0.0105, 0.0035, Vector3(0, -0.035, 0), steel(), Vector3(0, 0, 1))
	tor(r, 0.016, 0.005, Vector3(0, 0.012, 0), steel(), Vector3(0, 0, 1))
	B(r, P([-0.04, 0.03, 0.03, 0.03, 0.024, 0.045, -0.03, 0.05]), 0.012, steel(), 0.004)
	var o := o_curved(0.22, 0.04, 0.034, 0.008, 0.42, 0.045, 0.0, 6)
	BL(r, o, 0.007, 0.01, neon(1))
	rib(r, P([0.004, 0.07, 0.008, 0.2]), 0.007, 0.004, neon(1))
	for i in 3:
		cone(r, Vector3(0.022, 0.07 + float(i) * 0.022, 0), Vector3(1, 0.4, 0), 0.01, 0.005, steel(), 4)

static func _shuriken(r: Node3D) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * float(i) / 16.0
		pts.append(Vector2(cos(a), sin(a)) * (0.115 if i % 2 == 0 else 0.046))
	B(r, pts, 0.008, steel(), 0.012, neon(1), 0, 16)
	tor(r, 0.03, 0.007, Vector3.ZERO, dark(), Vector3(0, 0, 1))
	tor(r, 0.02, 0.0035, Vector3(0, 0, 0.004), neon(1), Vector3(0, 0, 1))
	tor(r, 0.02, 0.0035, Vector3(0, 0, -0.004), neon(1), Vector3(0, 0, 1))
	for i in 8:
		var a := TAU * float(i) / 8.0
		rib(r, P([cos(a) * 0.045, sin(a) * 0.045, cos(a) * 0.09, sin(a) * 0.09]), 0.004, 0.0044, neon(2))

static func _kunai(r: Node3D) -> void:
	grip(r, -0.07, 0.05, 0.0085, poly(), dark())
	tor(r, 0.021, 0.005, Vector3(0, -0.092, 0), steel(), Vector3(0, 0, 1))
	swp(r, smooth(V([0.0, -0.113, 0, 0.03, -0.15, 0.0, 0.09, -0.14, 0.01, 0.12, -0.17, 0.0, 0.08, -0.2, -0.01])), 0.003, neon(1), 0.002, 5)
	lat(r, [0.0085, 0.05, 0.013, 0.054, 0.013, 0.066, 0.008, 0.07], steel())
	BL(r, o_leaf(0.2, 0.062, 0.066, 0.016, 0.3), 0.009, 0.012, neon(1))
	rib(r, P([0.0, 0.09, 0.0, 0.2]), 0.006, 0.005, neon(1))

static func _tomahawk(r: Node3D) -> void:
	swp(r, smooth(V([0.03, -0.16, 0, 0.006, -0.06, 0, 0.0, 0.06, 0, 0.004, 0.2, 0, 0.0, 0.32, 0])), 0.015, poly(), 0.014, 8)
	for i in 6:
		tor(r, 0.016, 0.004, Vector3(0.008 - float(i) * 0.0015, -0.08 + float(i) * 0.024, 0), leather())
	rib(r, P([0.0, 0.1, 0.004, 0.24]), 0.006, 0.0152, neon(1))
	lat(r, [0.0, -0.005, 0.02, 0.0, 0.02, 0.02, 0.0, 0.026], steel()).transform = Transform3D(_basis_y(Vector3(0.3, -1, 0)), Vector3(0.032, -0.165, 0))
	B(r, P([0.03, 0.26, 0.03, 0.345, -0.03, 0.345, -0.03, 0.26]), 0.034, dark(), 0.006)
	tor(r, 0.014, 0.005, Vector3(0, 0.3, 0.017), brass(), Vector3(0, 0, 1))
	tor(r, 0.014, 0.005, Vector3(0, 0.3, -0.017), brass(), Vector3(0, 0, 1))
	# Bearded axe bit.
	var bit := P([-0.028, 0.335, -0.09, 0.38, -0.16, 0.39, -0.175, 0.3, -0.165, 0.2, -0.13, 0.17, -0.1, 0.25, -0.028, 0.27])
	B(r, bit, 0.012, steel(), 0.012, neon(1), 2, 5)
	rib(r, P([-0.05, 0.32, -0.12, 0.33]), 0.007, 0.0062, neon(2))
	B(r, P([0.028, 0.285, 0.09, 0.3, 0.028, 0.325]), 0.012, steel(), 0.006) # poll spike

static func _javelin(r: Node3D) -> void:
	shaft(r, -0.62, 0.56, 0.0095, dark())
	grip(r, -0.07, 0.07, 0.011, leather())
	cone(r, Vector3(0, -0.62, 0), Vector3.DOWN, 0.07, 0.0095, steel())
	lat(r, [0.0095, 0.53, 0.016, 0.54, 0.016, 0.58, 0.01, 0.6], steel())
	BL(r, o_leaf(0.24, 0.05, 0.59, 0.016, 0.28), 0.009, 0.011, neon(1))
	helix(r, -0.5, 0.52, 0.022, 0.018, 6.0, 0.003, neon(1))
	for y in [-0.3, 0.3]:
		tor(r, 0.0115, 0.0035, Vector3(0, y, 0), brass())

static func _pilum(r: Node3D) -> void:
	shaft(r, -0.56, 0.14, 0.013, wood())
	grip(r, -0.06, 0.06, 0.0145, leather())
	cone(r, Vector3(0, -0.56, 0), Vector3.DOWN, 0.06, 0.013, steel())
	lat(r, [0.013, 0.1, 0.034, 0.13, 0.034, 0.2, 0.012, 0.25], dark(), 4) # pyramidal weight block
	for y in [0.145, 0.185]:
		tor(r, 0.028, 0.0045, Vector3(0, y, 0), neon(1))
	tube(r, Vector3(0, 0.24, 0), Vector3(0, 0.68, 0), 0.0065, steel(), 0.005, 8) # long iron shank
	rib(r, P([0.0, 0.26, 0.0, 0.66]), 0.004, 0.0068, neon(1))
	BL(r, o_leaf(0.13, 0.044, 0.67, 0.012, 0.32), 0.012, 0.009, neon(1))
	tor(r, 0.016, 0.004, Vector3(0, -0.3, 0), neon(2))

static func _boomerang(r: Node3D) -> void:
	# Centred on the origin: two swept wings meeting at an elbow.
	var pts := P([-0.3, -0.1, -0.33, -0.065, -0.31, -0.03, -0.1, 0.085, 0.0, 0.115, 0.1, 0.085, 0.31, -0.03, 0.33, -0.065, 0.3, -0.1,
		0.09, 0.005, 0.0, 0.03, -0.09, 0.005])
	B(r, pts, 0.016, steel(), 0.012, neon(1), 2, 6)
	rib(r, P([-0.27, -0.064, -0.1, 0.03, -0.03, 0.05]), 0.007, 0.0084, neon(1))
	rib(r, P([0.03, 0.05, 0.1, 0.03, 0.27, -0.064]), 0.007, 0.0084, neon(1))
	B(r, P([-0.035, 0.03, 0.035, 0.03, 0.03, 0.105, -0.03, 0.105]), 0.022, dark(), 0.006)
	sph(r, 0.012, Vector3(0, 0.07, 0.011), neon(2), 0.7)
	sph(r, 0.012, Vector3(0, 0.07, -0.011), neon(2), 0.7)

static func _chakram(r: Node3D) -> void:
	var ring := Node3D.new()
	r.add_child(ring)
	ring.rotation.x = PI * 0.5 # lathe axis (+Y) turned to face along Z, so the ring lies in the XY plane like the other blades
	lat(ring, [0.092, 0.0, 0.11, 0.008, 0.13, 0.0, 0.11, -0.008, 0.092, 0.0], steel(), 40)
	lat(ring, [0.1235, 0.003, 0.1312, 0.0, 0.1235, -0.003], neon(1), 40)
	lat(ring, [0.1, 0.0066, 0.104, 0.0068], neon(1), 40)
	lat(ring, [0.104, -0.0068, 0.1, -0.0066], neon(1), 40)
	for i in 4:
		var a := TAU * float(i) / 4.0 + PI * 0.25
		var p := Vector3(cos(a), sin(a), 0) * 0.108
		sph(r, 0.016, p, dark())
		sph(r, 0.009, p + Vector3(0, 0, 0.012), neon(2))
		sph(r, 0.009, p + Vector3(0, 0, -0.012), neon(2))

static func _bolas(r: Node3D) -> void:
	sph(r, 0.016, Vector3.ZERO, dark())
	tor(r, 0.016, 0.004, Vector3.ZERO, brass(), Vector3(0, 0, 1))
	for i in 3:
		var a := TAU * float(i) / 3.0 + 0.5
		var d := Vector3(cos(a), sin(a), 0)
		var side := Vector3(-d.y, d.x, 0)
		var end := d * 0.24
		swp(r, smooth(V([0, 0, 0, d.x * 0.08 + side.x * 0.06, d.y * 0.08 + side.y * 0.06, 0.02, d.x * 0.17 - side.x * 0.04, d.y * 0.17 - side.y * 0.04, -0.02, end.x, end.y, 0])),
			0.0045, neon(1), 0.0045, 6)
		var w := Node3D.new()
		r.add_child(w)
		w.transform = Transform3D(_basis_y(d), end + d * 0.045)
		lat(w, [0.0, -0.05, 0.016, -0.046, 0.016, -0.036, 0.034, -0.02, 0.042, 0.005, 0.036, 0.03, 0.018, 0.044, 0.0, 0.046], dark(), 18)
		tor(w, 0.041, 0.005, Vector3(0, 0.004, 0), neon(1))
		tor(w, 0.03, 0.004, Vector3(0, 0.034, 0), neon(2))

static func _dart(r: Node3D) -> void:
	shaft(r, -0.12, 0.1, 0.0065, dark())
	lat(r, [0.0065, 0.04, 0.02, 0.06, 0.022, 0.1, 0.012, 0.135, 0.006, 0.14], steel(), 14) # lead weight
	tor(r, 0.022, 0.004, Vector3(0, 0.085, 0), neon(1))
	tor(r, 0.016, 0.003, Vector3(0, 0.12, 0), neon(1))
	tube(r, Vector3(0, 0.135, 0), Vector3(0, 0.29, 0), 0.006, steel(), 0.0, 8)
	rib(r, P([0.0, 0.15, 0.0, 0.27]), 0.003, 0.004, neon(1))
	for i in 4: # fletching
		var fin := B(r, P([0.006, -0.02, 0.05, -0.075, 0.05, -0.14, 0.006, -0.11]), 0.003, steel(), 0.0012, neon(2), 1, 2)
		fin.rotation.y = TAU * float(i) / 4.0 + PI * 0.25
	lat(r, [0.0, -0.13, 0.008, -0.125, 0.0065, -0.115], brass())

static func _harpoon(r: Node3D) -> void:
	shaft(r, -0.52, 0.4, 0.011, dark())
	grip(r, -0.07, 0.07, 0.0125, leather())
	for y in [-0.3, 0.2, 0.36]:
		lat(r, [0.011, y - 0.014, 0.016, y - 0.01, 0.016, y + 0.01, 0.011, y + 0.014], brass())
	lat(r, [0.011, 0.38, 0.016, 0.39, 0.014, 0.44, 0.008, 0.46], steel())
	BL(r, o_leaf(0.2, 0.05, 0.45, 0.014, 0.3), 0.01, 0.011, neon(1))
	for sx in [-1.0, 1.0]: # swept-back barbs
		var s: float = sx
		B(r, tf(P([0.0, 0.0, 0.065, -0.085, 0.018, -0.02]), Vector2(s * 0.012, 0.5), 0.0, Vector2(s, 1.0)), 0.008, steel(), 0.005, neon(1), 0, 1)
		B(r, tf(P([0.0, 0.0, 0.05, -0.07, 0.014, -0.015]), Vector2(s * 0.008, 0.4), 0.0, Vector2(s, 1.0)), 0.007, steel(), 0.004)
	tor(r, 0.014, 0.004, Vector3(0, -0.535, 0), steel(), Vector3(0, 0, 1))
	swp(r, smooth(V([0, -0.55, 0, 0.06, -0.62, 0.01, 0.2, -0.6, 0.02, 0.3, -0.52, 0.0, 0.26, -0.44, -0.02, 0.16, -0.46, 0.0, 0.14, -0.56, 0.02, 0.24, -0.64, 0.0, 0.36, -0.62, 0])),
		0.0042, neon(1), 0.0042, 6) # retrieval line
	tor(r, 0.016, 0.004, Vector3(0.375, -0.62, 0), steel(), Vector3(0, 0, 1))

static func _lever(r: Node3D, top: float, body_r: float) -> void:
	# Fuse head, safety lever and pull ring shared by the hand grenades.
	lat(r, [body_r * 0.5, top, body_r * 0.55, top + 0.006, body_r * 0.4, top + 0.022, body_r * 0.4, top + 0.04, 0.0, top + 0.044], steel(), 10)
	B(r, P([-0.006, top + 0.04, -body_r - 0.012, top + 0.03, -body_r - 0.016, top - 0.07, -body_r - 0.008, top - 0.07, -body_r - 0.004, top + 0.02, 0.004, top + 0.03]), 0.016, dark(), 0.002)
	tor(r, 0.019, 0.0032, Vector3(body_r * 0.4 + 0.02, top + 0.03, 0), steel(), Vector3(0, 0, 1))
	tube(r, Vector3(-0.004, top + 0.03, 0), Vector3(body_r * 0.4 + 0.004, top + 0.03, 0), 0.0025, steel())

static func _frag(r: Node3D) -> void:
	lat(r, [0.0, -0.062, 0.022, -0.06, 0.04, -0.044, 0.048, -0.015, 0.048, 0.015, 0.04, 0.042, 0.024, 0.058, 0.02, 0.062], olive(), 20)
	for y in [-0.03, 0.0, 0.03]: # pineapple segmentation: raised blocks between grooves
		var rr := 0.049 if y == 0.0 else 0.0455
		for i in 10:
			var a := TAU * float(i) / 10.0 + (0.3 if y == 0.0 else 0.0)
			box(r, Vector3(0.022, 0.024, 0.009), Vector3(cos(a) * rr, y, sin(a) * rr), dark(), Vector3(0, -a + PI * 0.5, 0))
	tor(r, 0.049, 0.0038, Vector3(0, 0.0155, 0), neon(1))
	tor(r, 0.049, 0.0038, Vector3(0, -0.0155, 0), neon(1))
	box(r, Vector3(0.03, 0.014, 0.006), Vector3(0, 0.0, 0.052), neon(2))
	_lever(r, 0.06, 0.042)

static func _flashbang(r: Node3D) -> void:
	lat(r, [0.0, -0.08, 0.034, -0.078, 0.038, -0.066, 0.038, -0.052, 0.03, -0.05, 0.03, 0.05, 0.038, 0.052, 0.038, 0.066, 0.03, 0.074], dark(), 6)
	lat(r, [0.026, -0.05, 0.026, 0.05], glow(Color(0.7, 0.9, 1.0), _energy * 0.4), 16)
	for i in 6: # perforated cage over the charge
		var a := TAU * float(i) / 6.0
		box(r, Vector3(0.008, 0.1, 0.008), Vector3(cos(a) * 0.031, 0, sin(a) * 0.031), steel(), Vector3(0, -a, 0))
	for y in [-0.025, 0.0, 0.025]:
		tor(r, 0.031, 0.003, Vector3(0, y, 0), steel())
	tor(r, 0.039, 0.0035, Vector3(0, -0.059, 0), neon(1))
	tor(r, 0.039, 0.0035, Vector3(0, 0.059, 0), neon(1))
	_lever(r, 0.072, 0.034)

static func _smoke(r: Node3D) -> void:
	lat(r, [0.0, -0.085, 0.034, -0.083, 0.037, -0.07, 0.037, 0.06, 0.03, 0.07, 0.022, 0.074], olive(), 18)
	for i in 6: # slanted vent slots lit from inside
		var a := TAU * float(i) / 6.0
		box(r, Vector3(0.012, 0.07, 0.005), Vector3(cos(a) * 0.0365, -0.005, sin(a) * 0.0365), neon(1), Vector3(0, -a + PI * 0.5, 0.45))
	for y in [-0.062, 0.05]:
		tor(r, 0.0375, 0.0035, Vector3(0, y, 0), steel())
	for i in 3:
		sph(r, 0.006, Vector3(cos(float(i) * 2.1) * 0.02, 0.078, sin(float(i) * 2.1) * 0.02), neon(1))
	lat(r, [0.014, 0.074, 0.016, 0.09, 0.008, 0.1], steel(), 8)
	_lever(r, 0.07, 0.036)

static func _incendiary(r: Node3D) -> void:
	var hot := glow(Color(1.0, 0.42, 0.08), maxf(_energy, 0.0))
	lat(r, [0.0, -0.085, 0.03, -0.083, 0.036, -0.072, 0.036, -0.056, 0.026, -0.054], dark(), 8)
	lat(r, [0.026, -0.054, 0.026, 0.05], hot, 16)
	lat(r, [0.026, 0.05, 0.036, 0.052, 0.036, 0.066, 0.028, 0.076], dark(), 8)
	for i in 8: # heat-sink ribs over the glowing core
		var a := TAU * float(i) / 8.0
		box(r, Vector3(0.006, 0.106, 0.012), Vector3(cos(a) * 0.031, -0.002, sin(a) * 0.031), steel(), Vector3(0, -a, 0))
	for y in [-0.03, 0.0, 0.03]:
		tor(r, 0.033, 0.003, Vector3(0, y, 0), neon(2))
	_lever(r, 0.074, 0.034)
	cone(r, Vector3(0.02, 0.1, 0), Vector3(0.4, 1, 0), 0.05, 0.012, hot, 6)
	cone(r, Vector3(0.03, 0.12, 0.004), Vector3(0.7, 1, 0.2), 0.035, 0.007, glow(Color(1.0, 0.8, 0.3)), 5)

static func _molotov(r: Node3D) -> void:
	lat(r, [0.0, -0.11, 0.04, -0.108, 0.044, -0.095, 0.044, 0.03, 0.036, 0.06, 0.016, 0.09, 0.014, 0.14, 0.017, 0.145, 0.017, 0.152], glass(), 20)
	lat(r, [0.0, -0.104, 0.039, -0.102, 0.041, -0.09, 0.041, -0.02, 0.0, -0.02], glow(Color(1.0, 0.4, 0.06), maxf(_energy, 0.0) * 0.3), 18) # fuel
	lat(r, [0.041, -0.02, 0.041, 0.02, 0.036, 0.036, 0.0, 0.036], glow(Color(0.25, 0.45, 1.0), maxf(_energy, 0.0) * 0.22), 18) # vapour layer
	swp(r, smooth(V([0.0, -0.06, 0.0, 0.012, 0.02, 0.008, -0.006, 0.1, 0.0, 0.0, 0.16, 0.0, 0.03, 0.2, 0.01, 0.07, 0.2, 0.0, 0.09, 0.16, -0.01])), 0.011, cloth(), 0.013, 7) # rag
	tor(r, 0.016, 0.004, Vector3(0, 0.148, 0), cloth())
	var flame := glow(Color(1.0, 0.5, 0.1), maxf(_energy, 1.0))
	cone(r, Vector3(0.09, 0.15, -0.01), Vector3(0.2, 1, 0), 0.1, 0.022, flame, 7)
	cone(r, Vector3(0.1, 0.17, 0.0), Vector3(-0.1, 1, 0.1), 0.06, 0.012, glow(Color(1.0, 0.85, 0.35), maxf(_energy, 1.0)), 6)
	sph(r, 0.022, Vector3(0.09, 0.15, -0.01), flame)

static func _pipe_bomb(r: Node3D) -> void:
	tube(r, Vector3(0, -0.12, 0), Vector3(0, 0.12, 0), 0.03, steel(), -1.0, 18)
	for sy in [-1.0, 1.0]:
		var s: float = sy
		lat(r, [0.03, s * 0.1, 0.04, s * 0.1, 0.04, s * 0.15, 0.0, s * 0.15] if s < 0.0 else [0.0, 0.15, 0.04, 0.15, 0.04, 0.1, 0.03, 0.1], dark(), 6)
		for i in 6:
			var a := TAU * float(i) / 6.0
			sph(r, 0.005, Vector3(cos(a) * 0.028, s * 0.152, sin(a) * 0.028), brass())
	for y in [-0.05, -0.04, -0.03, 0.045, 0.055]:
		tor(r, 0.0315, 0.004, Vector3(0, y, 0), cloth())
	tor(r, 0.0318, 0.004, Vector3(0, 0.08, 0), neon(2))
	tor(r, 0.0318, 0.004, Vector3(0, -0.075, 0), neon(1))
	box(r, Vector3(0.05, 0.06, 0.022), Vector3(0, 0.0, 0.036), dark())
	box(r, Vector3(0.036, 0.024, 0.004), Vector3(0, 0.008, 0.048), neon(1))
	swp(r, smooth(V([0.0, 0.15, 0.0, 0.02, 0.19, 0.01, 0.06, 0.2, 0.0, 0.08, 0.23, -0.01])), 0.003, cloth(), 0.003, 5)
	sph(r, 0.009, Vector3(0.08, 0.235, -0.01), neon(1))
	swp(r, smooth(V([0.02, 0.03, 0.04, 0.045, 0.06, 0.03, 0.03, 0.1, 0.02])), 0.0025, neon(2), 0.0025, 5)

static func _dynamite(r: Node3D) -> void:
	var spots := [Vector2.ZERO]
	for i in 6:
		spots.append(Vector2(cos(TAU * float(i) / 6.0), sin(TAU * float(i) / 6.0)) * 0.037)
	for sp in spots:
		var p: Vector2 = sp
		tube(r, Vector3(p.x, -0.12, p.y), Vector3(p.x, 0.12, p.y), 0.018, red(), -1.0, 12)
		lat(r, [0.0, 0.0, 0.016, 0.0, 0.0165, 0.004, 0.0, 0.004], cloth(), 10).position = Vector3(p.x, 0.12, p.y)
		tube(r, Vector3(p.x, 0.124, p.y), Vector3(p.x, 0.14, p.y), 0.003, cloth())
	for y in [-0.07, 0.07]:
		tor(r, 0.057, 0.0075, Vector3(0, y, 0), leather())
		box(r, Vector3(0.02, 0.022, 0.012), Vector3(-0.058, y, 0), brass())
	box(r, Vector3(0.085, 0.06, 0.03), Vector3(0, 0, 0.066), dark())
	box(r, Vector3(0.066, 0.034, 0.004), Vector3(0, 0.002, 0.082), neon(1))
	for x in [-0.03, 0.03]:
		tube(r, Vector3(x, 0.0, 0.05), Vector3(x, 0.0, 0.082), 0.004, brass())
	swp(r, smooth(V([0.03, 0.03, 0.07, 0.06, 0.09, 0.05, 0.03, 0.14, 0.02, 0.0, 0.14, 0.0])), 0.003, neon(1), 0.003, 5)
	swp(r, smooth(V([-0.03, 0.03, 0.07, -0.07, 0.08, 0.04, -0.037, 0.14, 0.0])), 0.003, neon(2), 0.003, 5)

static func _caltrop(r: Node3D, at: Vector3, s: float) -> void:
	var n := Node3D.new()
	r.add_child(n)
	n.position = at
	n.scale = Vector3.ONE * s
	sph(n, 0.022, Vector3(0, 0.03, 0), dark())
	sph(n, 0.012, Vector3(0, 0.03, 0), neon(2)).scale = Vector3.ONE * 1.9
	for d in [Vector3(0, 1, 0), Vector3(0.943, -0.333, 0), Vector3(-0.471, -0.333, 0.816), Vector3(-0.471, -0.333, -0.816)]:
		var dv: Vector3 = d
		cone(n, Vector3(0, 0.03, 0) + dv * 0.012, dv, 0.07, 0.013, steel(), 6)
		cone(n, Vector3(0, 0.03, 0) + dv * 0.06, dv, 0.04, 0.0065, neon(1), 5)
	tor(n, 0.023, 0.003, Vector3(0, 0.03, 0), neon(1))

static func _caltrops(r: Node3D) -> void:
	_caltrop(r, Vector3(0, 0.02, 0), 1.9)
	_caltrop(r, Vector3(-0.2, -0.05, 0.02), 1.3)
	_caltrop(r, Vector3(0.19, -0.03, -0.02), 1.3)

static func _throwing_club(r: Node3D) -> void:
	grip(r, -0.14, 0.17, 0.016, leather())
	lat(r, [0.0, -0.18, 0.022, -0.172, 0.024, -0.15, 0.016, -0.14], steel())
	lat(r, [0.016, 0.17, 0.022, 0.19, 0.03, 0.22, 0.052, 0.3, 0.058, 0.38, 0.05, 0.43, 0.03, 0.455, 0.0, 0.46], dark(), 20)
	for y in [0.215, 0.24]:
		tor(r, lerpf(0.03, 0.037, (y - 0.215) / 0.025), 0.0045, Vector3(0, y, 0), neon(2))
	tor(r, 0.058, 0.005, Vector3(0, 0.38, 0), neon(1))
	tor(r, 0.047, 0.004, Vector3(0, 0.44, 0), neon(2))
	for i in 6:
		var a := TAU * float(i) / 6.0
		box(r, Vector3(0.008, 0.07, 0.006), Vector3(cos(a) * 0.056, 0.335, sin(a) * 0.056), neon(1), Vector3(0, -a + PI * 0.5, 0))

# ---- guns: grip on +Y at the origin, barrel along -X ----

static func _trigger_guard(r: Node3D, x: float, y: float, w: float = 0.05) -> void:
	swp(r, smooth(V([x, y, 0, x - w * 0.2, y - 0.035, 0, x - w * 0.8, y - 0.035, 0, x - w, y, 0])), 0.004, dark(), 0.004, 6)
	tube(r, Vector3(x - w * 0.45, y - 0.002, 0), Vector3(x - w * 0.55, y - 0.026, 0), 0.0035, steel())

static func _pistol(r: Node3D) -> void:
	B(r, P([0.025, 0.045, 0.045, -0.085, 0.002, -0.09, -0.022, 0.04]), 0.03, poly(), 0.006) # grip
	for i in 5:
		box(r, Vector3(0.03, 0.004, 0.032), Vector3(0.016 + float(i) * 0.0016, -0.065 + float(i) * 0.02, 0), dark(), Vector3(0, 0, 0.12))
	B(r, P([0.04, 0.035, 0.045, 0.06, -0.19, 0.06, -0.19, 0.04, -0.07, 0.035]), 0.03, dark(), 0.005) # frame
	B(r, P([0.05, 0.06, 0.05, 0.1, 0.03, 0.105, -0.2, 0.105, -0.205, 0.062]), 0.034, steel(), 0.006) # slide
	for i in 6:
		box(r, Vector3(0.004, 0.034, 0.036), Vector3(0.036 - float(i) * 0.008, 0.082, 0), dark())
	rib(r, P([-0.03, 0.092, -0.185, 0.092]), 0.007, 0.0172, neon(1))
	rib(r, P([-0.06, 0.072, -0.16, 0.072]), 0.005, 0.0172, neon(1))
	tube(r, Vector3(-0.2, 0.083, 0), Vector3(-0.218, 0.083, 0), 0.009, dark())
	tor(r, 0.009, 0.003, Vector3(-0.219, 0.083, 0), neon(1), Vector3(1, 0, 0))
	box(r, Vector3(0.008, 0.01, 0.006), Vector3(0.04, 0.109, 0), dark())
	box(r, Vector3(0.006, 0.008, 0.004), Vector3(-0.19, 0.108, 0), neon(1))
	_trigger_guard(r, -0.02, 0.036)
	box(r, Vector3(0.075, 0.03, 0.028), Vector3(-0.125, 0.022, 0), dark()) # light module
	tube(r, Vector3(-0.16, 0.022, 0), Vector3(-0.175, 0.022, 0), 0.012, steel())
	sph(r, 0.011, Vector3(-0.175, 0.022, 0), neon(1), 0.7)
	box(r, Vector3(0.03, 0.005, 0.03), Vector3(-0.125, 0.006, 0), neon(1))

## Six-Shooter (Dec 23): gunmetal + brass revolver, open cylinder of six cyan energy chambers, barrel light strip, circuit
## lines, copper induction hammer, laser-aligned optic and a rail sight. Muzzle toward -X, grip down -Y (same frame as the pistol).
static func _copper() -> StandardMaterial3D:
	return _pbr("copper", Color(0.82, 0.42, 0.2), 1.0, 0.35, 0.15)

static func _gunmetal() -> StandardMaterial3D:
	return _pbr("gunmetal_six", Color(0.27, 0.3, 0.36), 0.9, 0.38, 0.06, 26.0)

static func _brass_soft() -> StandardMaterial3D:
	return _pbr("brass_six", Color(0.78, 0.56, 0.24), 1.0, 0.28, 0.02, 30.0)

static func _six_shooter(r: Node3D) -> void:
	var cu := _copper()
	var gm := _gunmetal()
	var br := _brass_soft()
	var cy := 0.052 # cylinder axis height
	var cx := -0.03 # cylinder centre along the barrel
	# grip: worn polymer slab, swept back, with finger grooves, a cyan cartridge window and a brass butt cap
	B(r, P([0.03, 0.04, 0.085, 0.034, 0.108, -0.1, 0.07, -0.128, 0.018, -0.112, 0.012, -0.03, 0.0, 0.02]), 0.036, gm, 0.008)
	B(r, P([0.034, 0.03, 0.078, 0.026, 0.098, -0.092, 0.064, -0.118, 0.026, -0.104, 0.02, -0.03]), 0.041, leather(), 0.006)
	for i in 6:
		box(r, Vector3(0.036, 0.004, 0.046), Vector3(0.026 + float(i) * 0.0105, 0.012 - float(i) * 0.02, 0), dark(), Vector3(0, 0, 0.3))
	for sz in [-1.0, 1.0]:
		var z: float = 0.0212 * sz
		box(r, Vector3(0.022, 0.05, 0.003), Vector3(0.071, -0.052, z), dark(), Vector3(0, 0, 0.3))
		box(r, Vector3(0.015, 0.042, 0.004), Vector3(0.071, -0.052, z * 1.04), neon(1), Vector3(0, 0, 0.3))
		for k in 3:
			box(r, Vector3(0.017, 0.003, 0.0045), Vector3(0.0715 + float(k - 1) * 0.0, -0.036 - float(k) * 0.016, z * 1.06), dark(), Vector3(0, 0, 0.3))
		for sx in [0.0, 1.0]:
			sph(r, 0.0045, Vector3(0.04 + float(sx) * 0.075, -0.02 - float(sx) * 0.075, z * 1.0), br, 0.6)
	box(r, Vector3(0.062, 0.012, 0.044), Vector3(0.067, -0.121, 0), br, Vector3(0, 0, 0.3))
	box(r, Vector3(0.05, 0.004, 0.046), Vector3(0.067, -0.128, 0), dark(), Vector3(0, 0, 0.3))
	# frame: lower strap + body behind / around the cylinder
	B(r, P([0.04, 0.062, 0.03, 0.0, -0.01, -0.012, -0.105, 0.004, -0.185, 0.026, -0.185, 0.06, -0.1, 0.082, 0.0, 0.084, 0.04, 0.082]), 0.038, gm, 0.007)
	B(r, P([0.04, 0.078, 0.052, 0.07, 0.044, 0.02, 0.014, 0.03, 0.01, 0.07]), 0.04, steel(), 0.006) # rear standing breech
	# the plate that carries the cylinder: two cheek plates with a cutout window between them
	for sz in [-1.0, 1.0]:
		var zc: float = 0.0235 * sz
		B(r, P([0.012, 0.094, 0.012, 0.012, -0.012, 0.01, -0.012, 0.094]), 0.008, steel(), 0.003).position.z = zc
		B(r, P([-0.082, 0.094, -0.082, 0.012, -0.108, 0.012, -0.108, 0.094]), 0.008, steel(), 0.003).position.z = zc
		for sx in [0.0, 1.0]: # frame screws
			tor(r, 0.0042, 0.0021, Vector3(-0.095 + float(sx) * 0.1, 0.082 if sx == 0.0 else 0.026, zc + 0.0045 * sz), br, Vector3(0, 0, 1))
		var cir := P([0.004, 0.026, 0.004, 0.036, -0.004, 0.044, -0.004, 0.052]) # circuit trace on the rear cheek
		rib(r, cir, 0.0035, 0.0285, neon(1))
	# ---- cylinder: end plates, brass collars, central axle, six brass cartridge cases with cyan energy cores.
	# It is its own node (group "six_shooter_cylinder", axis = local X) so shots and the spin reload can turn it.
	var cyl := Node3D.new()
	cyl.name = "Cylinder"
	cyl.position = Vector3(cx, cy, 0)
	cyl.add_to_group("six_shooter_cylinder")
	r.add_child(cyl)
	for sx in [-0.043, 0.043]:
		tube(cyl, Vector3(sx - 0.005, 0, 0), Vector3(sx + 0.005, 0, 0), 0.047, gm, -1.0, 24)
		tor(cyl, 0.0462, 0.0055, Vector3(sx, 0, 0), br, Vector3(1, 0, 0))
	tube(cyl, Vector3(-0.048, 0, 0), Vector3(0.05, 0, 0), 0.0125, dark(), -1.0, 16) # axle
	tube(cyl, Vector3(-0.065, 0, 0), Vector3(-0.048, 0, 0), 0.0075, steel(), -1.0, 12) # ejector rod nose
	tube(cyl, Vector3(-0.04, 0, 0), Vector3(0.04, 0, 0), 0.027, gm, -1.0, 20) # drum behind the chambers
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.18
		var p := Vector3(0.0, sin(a) * 0.031, cos(a) * 0.031)
		tube(cyl, p + Vector3(-0.041, 0, 0), p + Vector3(0.041, 0, 0), 0.0112, neon(1), -1.0, 14) # cyan energy chamber
		tube(cyl, p + Vector3(-0.0415, 0, 0), p + Vector3(-0.0295, 0, 0), 0.0124, br, -1.0, 14) # brass front cap
		tube(cyl, p + Vector3(0.0295, 0, 0), p + Vector3(0.0415, 0, 0), 0.0124, br, -1.0, 14) # brass rear cap
		tor(cyl, 0.0118, 0.0018, p, br, Vector3(1, 0, 0)) # mid band
	for i in 6: # flute ribs between the chambers
		var a2 := TAU * (float(i) + 0.5) / 6.0 + 0.18
		box(cyl, Vector3(0.082, 0.0055, 0.0055), Vector3(0.0, sin(a2) * 0.0455, cos(a2) * 0.0455), dark())
	for i in 3: # copper induction coil around the axle at the rear
		tor(r, 0.0165, 0.0034, Vector3(cx + 0.058 + float(i) * 0.0075, cy, 0), cu, Vector3(1, 0, 0))
	# ---- induction hammer (copper coil + notched spur)
	B(r, P([0.046, 0.082, 0.07, 0.108, 0.082, 0.124, 0.066, 0.13, 0.04, 0.108, 0.026, 0.088]), 0.014, steel(), 0.004)
	for k in 5:
		box(r, Vector3(0.003, 0.012, 0.016), Vector3(0.064 + float(k) * 0.004, 0.122 + float(k) * 0.0012, 0), dark(), Vector3(0, 0, -0.5))
	tube(r, Vector3(0.036, 0.1, -0.01), Vector3(0.036, 0.1, 0.01), 0.0085, cu, -1.0, 10)
	tor(r, 0.0085, 0.0024, Vector3(0.036, 0.1, 0.0), neon(1), Vector3(0, 0, 1))
	# ---- barrel shroud: upper block with brass collar, light strip, circuits, vents and a rail
	B(r, P([-0.11, 0.1, -0.11, 0.03, -0.395, 0.03, -0.395, 0.1]), 0.042, gm, 0.008)
	B(r, P([-0.112, 0.092, -0.112, 0.034, -0.395, 0.034, -0.395, 0.092]), 0.048, dark(), 0.006) # recessed panel
	B(r, P([-0.11, 0.108, -0.118, 0.098, -0.39, 0.098, -0.394, 0.108]), 0.03, gm, 0.004) # top rib
	for sz in [-1.0, 1.0]:
		var z2: float = 0.0242 * sz
		rib(r, P([-0.135, 0.083, -0.355, 0.083]), 0.0075, 0.0242, neon(1)) # barrel light strip
		rib(r, P([-0.135, 0.083, -0.355, 0.083]), 0.0028, 0.0262, glow(Color(0.85, 1.0, 1.0)))
		rib(r, P([-0.125, 0.052, -0.2, 0.052, -0.215, 0.064, -0.26, 0.064, -0.272, 0.048, -0.34, 0.048]), 0.0032, 0.0245, neon(1)) # circuit
		rib(r, P([-0.215, 0.064, -0.215, 0.073]), 0.0028, 0.0245, neon(1))
		rib(r, P([-0.272, 0.048, -0.285, 0.04, -0.37, 0.04]), 0.0028, 0.0245, neon(1))
		for s in 3: # slanted vents near the muzzle
			box(r, Vector3(0.0045, 0.034, 0.003), Vector3(-0.318 - float(s) * 0.017, 0.066, z2), poly(), Vector3(0, 0, 0.45))
		for n in 3: # rivets / nodes on the circuit
			sph(r, 0.0031, Vector3(-0.2 - float(n) * 0.06, 0.052 + float(n % 2) * 0.012, z2 * 1.03), neon(1), 0.5)
	# brass collar at the cylinder end of the shroud and a muzzle band
	box(r, Vector3(0.036, 0.082, 0.052), Vector3(-0.128, 0.062, 0), br)
	box(r, Vector3(0.006, 0.07, 0.052), Vector3(-0.152, 0.062, 0), dark())
	box(r, Vector3(0.026, 0.074, 0.052), Vector3(-0.382, 0.066, 0), br)
	for sz in [-1.0, 1.0]:
		for sy in [0.04, 0.086]:
			sph(r, 0.0058, Vector3(-0.128, sy, 0.0252 * sz), steel(), 0.5)
			sph(r, 0.0058, Vector3(-0.382, sy, 0.0252 * sz), steel(), 0.5)
	tube(r, Vector3(-0.395, 0.064, 0), Vector3(-0.41, 0.064, 0), 0.0155, dark(), -1.0, 18) # muzzle crown
	tor(r, 0.0155, 0.0032, Vector3(-0.41, 0.064, 0), neon(1), Vector3(1, 0, 0))
	tube(r, Vector3(-0.41, 0.064, 0), Vector3(-0.411, 0.064, 0), 0.008, poly(), -1.0, 12) # bore
	# ---- laser-aligned optic under the barrel: copper coils, lens and a lit emitter
	B(r, P([-0.1, 0.034, -0.1, 0.014, -0.34, 0.014, -0.34, 0.034]), 0.03, dark(), 0.005)
	tube(r, Vector3(-0.16, 0.022, 0), Vector3(-0.31, 0.022, 0), 0.0072, steel(), -1.0, 12)
	for i in 6:
		tor(r, 0.0085, 0.0021, Vector3(-0.17 - float(i) * 0.0185, 0.022, 0), cu, Vector3(1, 0, 0))
	tube(r, Vector3(-0.31, 0.022, 0), Vector3(-0.345, 0.022, 0), 0.011, dark(), -1.0, 14)
	tor(r, 0.0112, 0.0022, Vector3(-0.345, 0.022, 0), br, Vector3(1, 0, 0))
	sph(r, 0.0085, Vector3(-0.346, 0.022, 0), neon(1), 0.5)
	# ---- sights: rail with front post and a rear notch
	_rail(r, -0.06, -0.34, 0.113, dark())
	box(r, Vector3(0.012, 0.014, 0.012), Vector3(-0.375, 0.119, 0), steel())
	box(r, Vector3(0.004, 0.006, 0.004), Vector3(-0.375, 0.128, 0), neon(1))
	box(r, Vector3(0.014, 0.016, 0.034), Vector3(-0.05, 0.122, 0), steel())
	box(r, Vector3(0.016, 0.01, 0.012), Vector3(-0.05, 0.128, 0.011), steel())
	box(r, Vector3(0.016, 0.01, 0.012), Vector3(-0.05, 0.128, -0.011), steel())
	# ---- trigger + guard (brass-tipped), loading latch
	_trigger_guard(r, 0.0, 0.01, 0.075)
	B(r, P([-0.015, 0.012, -0.012, -0.012, -0.022, -0.02, -0.02, 0.012]), 0.008, br, 0.002)
	box(r, Vector3(0.012, 0.01, 0.012), Vector3(0.02, 0.048, 0.0238), br)

static func _arrow(r: Node3D) -> void:
	shaft(r, -0.34, 0.3, 0.0048, dark())
	BL(r, o_leaf(0.075, 0.028, 0.3, 0.008, 0.3), 0.006, 0.006, neon(2))
	for i in 3:
		var fin := B(r, P([0.005, -0.33, 0.028, -0.345, 0.028, -0.27, 0.005, -0.23]), 0.002, steel(), 0.0008, neon(2), 0, 4)
		fin.rotation.y = TAU * float(i) / 3.0
	sph(r, 0.007, Vector3(0, -0.345, 0), neon(1))
	tor(r, 0.006, 0.002, Vector3(0, 0.29, 0), neon(1))

static func _bow(r: Node3D) -> void:
	# Riser at the origin, limbs sweeping back toward the archer (+X), recurved tips, lit string, a nocked arrow along -X.
	B(r, P([-0.03, -0.16, 0.0, -0.17, 0.02, -0.09, 0.012, -0.04, 0.016, 0.04, 0.03, 0.1, 0.0, 0.17, -0.03, 0.16, -0.05, 0.06, -0.036, 0.0, -0.05, -0.06]), 0.03, dark(), 0.008)
	grip(r, -0.05, 0.05, 0.016, leather())
	rib(r, P([-0.034, 0.07, -0.022, 0.15]), 0.006, 0.0152, neon(2))
	rib(r, P([-0.034, -0.07, -0.022, -0.15]), 0.006, 0.0152, neon(2))
	var top: Array = []
	var bot: Array = []
	for i in 13:
		var t := float(i) / 12.0
		var y := 0.16 + t * 0.52
		var x := -0.015 + 0.2 * pow(t, 1.5) - 0.085 * smoothstep(0.75, 1.0, t)
		top.append(Vector3(x, y, 0))
		bot.append(Vector3(x, -y, 0))
	for limb in [top, bot]:
		var st := swp(r, limb, 0.014, steel(), 0.006, 6)
		st.scale = Vector3(1.0, 1.0, 1.7)
	swp(r, top.slice(2, 9), 0.004, neon(1), 0.003, 5).position = Vector3(-0.014, 0, 0)
	swp(r, bot.slice(2, 9), 0.004, neon(1), 0.003, 5).position = Vector3(-0.014, 0, 0)
	var tip: Vector3 = top[12]
	for sy in [-1.0, 1.0]:
		tor(r, 0.01, 0.004, Vector3(tip.x, tip.y * float(sy), 0), brass(), Vector3(0, 0, 1))
	swp(r, [Vector3(tip.x, tip.y, 0), Vector3(0.2, 0.0, 0), Vector3(tip.x, -tip.y, 0)], 0.0022, neon(1), 0.0022, 5) # drawn string
	tube(r, Vector3(-0.03, 0.0, 0.02), Vector3(-0.19, 0.0, 0.02), 0.006, steel()) # stabiliser
	lat(r, [0.006, 0.0, 0.011, 0.004, 0.011, 0.03, 0.0, 0.034], dark()).transform = Transform3D(_basis_y(Vector3(-1, 0, 0)), Vector3(-0.19, 0, 0.02))
	tor(r, 0.02, 0.003, Vector3(-0.06, 0.1, -0.022), neon(2), Vector3(1, 0, 0)) # sight ring
	tube(r, Vector3(-0.03, 0.1, -0.022), Vector3(-0.06, 0.1, -0.022), 0.003, steel())
	var arrow := Node3D.new()
	r.add_child(arrow)
	arrow.transform = Transform3D(_basis_y(Vector3(-1, 0, 0)), Vector3(-0.145, 0.012, 0))
	_arrow(arrow)

static func _rail(r: Node3D, x0: float, x1: float, y: float, mat: Material) -> void:
	box(r, Vector3(absf(x1 - x0), 0.008, 0.02), Vector3((x0 + x1) * 0.5, y, 0), mat)
	var count := int(absf(x1 - x0) / 0.016)
	for i in count:
		box(r, Vector3(0.008, 0.007, 0.024), Vector3(lerpf(x0, x1, (float(i) + 0.5) / float(count)), y + 0.006, 0), mat)

static func _stock(r: Node3D, x: float, y: float, length: float, mat: Material) -> void:
	B(r, P([x, y + 0.03, x + length, y + 0.032, x + length + 0.008, y - 0.075, x + length - 0.03, y - 0.08, x + length * 0.45, y - 0.02, x, y - 0.012]), 0.03, mat, 0.006)
	B(r, P([x + length - 0.005, y + 0.036, x + length + 0.012, y + 0.036, x + length + 0.016, y - 0.082, x + length - 0.005, y - 0.082]), 0.036, poly(), 0.005)

static func _machine_gun(r: Node3D) -> void:
	B(r, P([0.02, 0.04, 0.036, -0.085, -0.004, -0.09, -0.022, 0.04]), 0.03, poly(), 0.006) # pistol grip
	B(r, P([0.09, 0.035, 0.09, 0.115, -0.2, 0.115, -0.2, 0.05, -0.07, 0.035]), 0.044, dark(), 0.007) # receiver
	box(r, Vector3(0.05, 0.02, 0.05), Vector3(-0.06, 0.09, 0), steel())
	_trigger_guard(r, -0.02, 0.037)
	B(r, P([-0.2, 0.05, -0.2, 0.112, -0.5, 0.108, -0.5, 0.056]), 0.05, poly(), 0.008) # handguard
	for i in 7:
		box(r, Vector3(0.018, 0.012, 0.054), Vector3(-0.23 - float(i) * 0.038, 0.082, 0), dark())
	rib(r, P([-0.22, 0.098, -0.48, 0.096]), 0.006, 0.0255, neon(1))
	rib(r, P([-0.22, 0.066, -0.48, 0.068]), 0.006, 0.0255, neon(1))
	_rail(r, 0.07, -0.46, 0.119, dark())
	tube(r, Vector3(-0.5, 0.083, 0), Vector3(-0.72, 0.083, 0), 0.011, steel())
	lat(r, [0.011, 0.0, 0.018, 0.004, 0.018, 0.06, 0.013, 0.066], dark(), 10).transform = Transform3D(_basis_y(Vector3(-1, 0, 0)), Vector3(-0.7, 0.083, 0))
	for i in 3:
		box(r, Vector3(0.008, 0.04, 0.012), Vector3(-0.715 - float(i) * 0.016, 0.083, 0), poly())
	tube(r, Vector3(-0.5, 0.062, 0), Vector3(-0.62, 0.062, 0), 0.006, dark()) # gas tube
	# Long curved box magazine in a magazine well: ribbed body, lit witness strip, steel base plate.
	box(r, Vector3(0.066, 0.034, 0.038), Vector3(-0.1, 0.03, 0), dark()) # magazine well
	B(r, P([-0.072, 0.03, -0.128, 0.03, -0.136, -0.045, -0.166, -0.128, -0.114, -0.146, -0.088, -0.055]), 0.026, steel(), 0.005)
	for i in 4:
		box(r, Vector3(0.05, 0.005, 0.03), Vector3(-0.107 - float(i) * 0.0085, -0.012 - float(i) * 0.03, 0), dark(), Vector3(0, 0, 0.1 + float(i) * 0.07))
	rib(r, P([-0.106, 0.0, -0.112, -0.05, -0.136, -0.125]), 0.005, 0.0136, neon(1))
	B(r, P([-0.171, -0.126, -0.111, -0.148, -0.108, -0.158, -0.174, -0.136]), 0.032, dark(), 0.004) # base plate
	_stock(r, 0.09, 0.08, 0.22, dark())
	rib(r, P([0.12, 0.09, 0.28, 0.09]), 0.006, 0.0156, neon(2))
	# Optic.
	tube(r, Vector3(0.04, 0.16, 0), Vector3(-0.12, 0.16, 0), 0.02, dark(), -1.0, 16)
	lat(r, [0.02, 0.0, 0.026, 0.004, 0.026, 0.03, 0.02, 0.034], dark()).transform = Transform3D(_basis_y(Vector3(-1, 0, 0)), Vector3(-0.1, 0.16, 0))
	sph(r, 0.02, Vector3(-0.132, 0.16, 0), neon(2), 0.5)
	for x in [0.0, -0.08]:
		box(r, Vector3(0.016, 0.03, 0.03), Vector3(x, 0.135, 0), steel())
	B(r, P([-0.3, 0.056, -0.33, 0.056, -0.34, -0.03, -0.31, -0.03]), 0.026, poly(), 0.005) # foregrip

static func _shotgun(r: Node3D) -> void:
	# Sawn-off double barrel with a pump forend.
	B(r, P([0.03, 0.05, 0.1, 0.0, 0.16, -0.07, 0.12, -0.1, 0.05, -0.05, 0.0, -0.04, -0.03, 0.03]), 0.036, wood(), 0.009) # grip stock
	B(r, P([0.05, 0.03, 0.06, 0.11, -0.14, 0.115, -0.15, 0.04, -0.06, 0.03]), 0.042, steel(), 0.007) # receiver
	rib(r, P([0.03, 0.09, -0.12, 0.094]), 0.008, 0.0212, neon(1))
	rib(r, P([0.02, 0.062, -0.1, 0.064]), 0.005, 0.0212, neon(1))
	_trigger_guard(r, 0.0, 0.032, 0.06)
	for z in [-0.0125, 0.0125]:
		tube(r, Vector3(-0.14, 0.092, z), Vector3(-0.62, 0.092, z), 0.0125, dark(), -1.0, 14)
		tor(r, 0.0125, 0.004, Vector3(-0.62, 0.092, z), neon(2), Vector3(1, 0, 0))
		tor(r, 0.0125, 0.003, Vector3(-0.585, 0.092, z), neon(2), Vector3(1, 0, 0))
	box(r, Vector3(0.44, 0.006, 0.01), Vector3(-0.38, 0.106, 0), steel()) # rib between the barrels
	tube(r, Vector3(-0.15, 0.064, 0), Vector3(-0.56, 0.064, 0), 0.009, steel()) # magazine tube
	var fore := Node3D.new()
	r.add_child(fore)
	fore.transform = Transform3D(_basis_y(Vector3(-1, 0, 0)), Vector3(-0.25, 0.066, 0))
	lat(fore, [0.012, 0.0, 0.026, 0.006, 0.028, 0.03, 0.026, 0.15, 0.028, 0.176, 0.012, 0.18], wood(), 12)
	for y in [0.04, 0.066, 0.092, 0.118, 0.144]:
		tor(fore, 0.0275, 0.003, Vector3(0, y, 0), dark())
	tor(fore, 0.028, 0.004, Vector3(0, 0.012, 0), neon(1))
	tor(fore, 0.028, 0.004, Vector3(0, 0.168, 0), neon(1))
	sph(r, 0.005, Vector3(-0.6, 0.112, 0), brass())

static func _grenade_launcher(r: Node3D) -> void:
	B(r, P([0.02, 0.04, 0.036, -0.085, -0.004, -0.09, -0.022, 0.04]), 0.03, wood(), 0.006)
	B(r, P([0.08, 0.035, 0.08, 0.13, -0.06, 0.13, -0.06, 0.035]), 0.04, dark(), 0.007)
	_trigger_guard(r, -0.02, 0.037)
	# Six-chamber revolving cylinder, each chamber capped with a lit round.
	var cyl := Node3D.new()
	r.add_child(cyl)
	cyl.transform = Transform3D(_basis_y(Vector3(-1, 0, 0)), Vector3(-0.06, 0.075, 0))
	lat(cyl, [0.0, 0.0, 0.07, 0.0, 0.076, 0.008, 0.076, 0.132, 0.07, 0.14, 0.0, 0.14], steel(), 24)
	for i in 6:
		var a := TAU * float(i) / 6.0
		var c := Vector3(cos(a) * 0.046, 0.0, sin(a) * 0.046)
		tube(cyl, c + Vector3(0, -0.004, 0), c + Vector3(0, 0.144, 0), 0.0215, dark(), -1.0, 12)
		tor(cyl, 0.017, 0.0028, c + Vector3(0, 0.145, 0), neon(1))
		box(cyl, Vector3(0.012, 0.11, 0.008), Vector3(cos(a + 0.52) * 0.076, 0.07, sin(a + 0.52) * 0.076), dark(), Vector3(0, -a - 0.52, 0))
	tor(cyl, 0.077, 0.0025, Vector3(0, 0.136, 0), neon(1))
	B(r, P([-0.2, 0.04, -0.2, 0.135, -0.3, 0.135, -0.3, 0.04]), 0.05, dark(), 0.007)
	box(r, Vector3(0.16, 0.012, 0.03), Vector3(-0.13, 0.156, 0), dark())
	box(r, Vector3(0.012, 0.03, 0.03), Vector3(-0.06, 0.143, 0), dark())
	box(r, Vector3(0.012, 0.03, 0.03), Vector3(-0.2, 0.143, 0), dark())
	_rail(r, -0.2, -0.3, 0.138, dark())
	var barrel := Node3D.new()
	r.add_child(barrel)
	barrel.transform = Transform3D(_basis_y(Vector3(-1, 0, 0)), Vector3(-0.3, 0.095, 0))
	lat(barrel, [0.03, 0.0, 0.042, 0.004, 0.042, 0.2, 0.048, 0.204, 0.048, 0.24, 0.036, 0.244, 0.036, 0.0], dark(), 20)
	for y in [0.03, 0.06, 0.09, 0.12, 0.15, 0.18]:
		tor(barrel, 0.0425, 0.003, Vector3(0, y, 0), steel())
	tor(barrel, 0.042, 0.006, Vector3(0, 0.244, 0), neon(1))
	B(r, P([-0.23, 0.04, -0.26, 0.04, -0.275, -0.06, -0.245, -0.06]), 0.028, wood(), 0.005) # foregrip
	_stock(r, 0.08, 0.09, 0.2, wood())

static func _sniper(r: Node3D) -> void:
	B(r, P([0.02, 0.04, 0.04, -0.09, 0.0, -0.095, -0.022, 0.04]), 0.03, poly(), 0.006)
	B(r, P([0.1, 0.035, 0.1, 0.105, -0.26, 0.1, -0.26, 0.05, -0.07, 0.035]), 0.04, dark(), 0.007)
	_trigger_guard(r, -0.02, 0.037)
	B(r, P([-0.075, 0.036, -0.125, 0.036, -0.13, -0.05, -0.085, -0.05]), 0.026, steel(), 0.005) # magazine
	B(r, P([-0.26, 0.052, -0.26, 0.098, -0.52, 0.094, -0.52, 0.06]), 0.036, poly(), 0.007)
	rib(r, P([-0.28, 0.076, -0.5, 0.077]), 0.006, 0.0185, neon(1))
	tube(r, Vector3(-0.52, 0.078, 0), Vector3(-1.05, 0.078, 0), 0.009, steel(), 0.0075)
	for i in 5: # fluted barrel shroud rings
		tor(r, 0.01, 0.0028, Vector3(-0.58 - float(i) * 0.05, 0.078, 0), dark(), Vector3(1, 0, 0))
	lat(r, [0.008, 0.0, 0.017, 0.004, 0.017, 0.07, 0.01, 0.076], dark(), 8).transform = Transform3D(_basis_y(Vector3(-1, 0, 0)), Vector3(-1.04, 0.078, 0))
	tor(r, 0.017, 0.003, Vector3(-1.075, 0.078, 0), neon(1), Vector3(1, 0, 0))
	_stock(r, 0.1, 0.075, 0.28, dark())
	box(r, Vector3(0.14, 0.02, 0.03), Vector3(0.22, 0.115, 0), poly()) # cheek rest
	rib(r, P([0.14, 0.085, 0.34, 0.085]), 0.006, 0.0156, neon(2))
	# Long scope.
	tube(r, Vector3(0.08, 0.152, 0), Vector3(-0.2, 0.152, 0), 0.016, dark(), -1.0, 16)
	lat(r, [0.016, 0.0, 0.027, 0.02, 0.027, 0.08, 0.022, 0.084], dark(), 18).transform = Transform3D(_basis_y(Vector3(-1, 0, 0)), Vector3(-0.2, 0.152, 0))
	lat(r, [0.016, 0.0, 0.022, 0.012, 0.022, 0.05, 0.018, 0.054], dark(), 18).transform = Transform3D(_basis_y(Vector3(1, 0, 0)), Vector3(0.08, 0.152, 0))
	sph(r, 0.024, Vector3(-0.282, 0.152, 0), neon(1), 0.4)
	tube(r, Vector3(-0.06, 0.168, 0), Vector3(-0.06, 0.185, 0), 0.008, steel())
	for x in [0.02, -0.14]:
		box(r, Vector3(0.016, 0.034, 0.03), Vector3(x, 0.122, 0), steel())
	for sz in [-1.0, 1.0]: # bipod
		tube(r, Vector3(-0.47, 0.06, 0), Vector3(-0.53, -0.12, float(sz) * 0.07), 0.0055, steel())
		sph(r, 0.008, Vector3(-0.53, -0.12, float(sz) * 0.07), poly())

static func _shell(r: Node3D) -> void:
	lat(r, [0.0, -0.06, 0.02, -0.06, 0.021, -0.05, 0.021, 0.01, 0.02, 0.03, 0.012, 0.055, 0.0, 0.065], steel(), 14)
	lat(r, [0.0215, -0.05, 0.0215, -0.04], brass(), 14)
	tor(r, 0.021, 0.004, Vector3(0, 0.0, 0), neon(1))
	tor(r, 0.021, 0.003, Vector3(0, -0.02, 0), neon(2))

static func _tracer(r: Node3D) -> void:
	var cm := CapsuleMesh.new()
	cm.radius = 0.018
	cm.height = 0.34
	cm.radial_segments = 8
	cm.rings = 3
	_mi(r, cm, neon(1))
	var core := CapsuleMesh.new()
	core.radius = 0.009
	core.height = 0.36
	core.radial_segments = 6
	core.rings = 2
	_mi(r, core, glow(Color(1, 1, 1), maxf(_energy, 1.0)))
