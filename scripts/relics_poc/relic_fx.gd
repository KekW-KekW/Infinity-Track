extends RefCounted
## Visual building blocks for the relics_poc proof of concept: code-built projectile models (throwing knife, throwing axe,
## kinetic orb, buckshot pellet), energy ribbons (lasso rope, vine tendril, water stream), shock rings, the raygun beam, status
## particles and floating text. Static helpers only; every node is added under the `host` the caller passes (the test car),
## never under an enemy or the player, so no live node is changed.

const FONT_PATH := "res://fonts/frosty_ui.tres"

static var _font: Font
static var _font_checked: bool = false
static var _shaders: Dictionary = {}
static var _meshes: Dictionary = {}
static var _soft: Texture2D

static func font() -> Font:
	if not _font_checked:
		_font_checked = true
		if ResourceLoader.exists(FONT_PATH):
			_font = load(FONT_PATH) as Font
	return _font

# ---------------------------------------------------------------- shaders

static func _shader(key: String, code: String) -> Shader:
	if not _shaders.has(key):
		var sh := Shader.new()
		sh.code = code
		_shaders[key] = sh
	return _shaders[key] as Shader

## Energy ribbon (rope / vine / water): bright core, braided two-tone flow along its length.
static func ribbon_material(tint: Color, tint2: Color, twist: float = 14.0, additive: bool = true) -> ShaderMaterial:
	var code := """shader_type spatial;
render_mode unshaded, cull_disabled, %s, depth_draw_never;
uniform vec3 tint : source_color = vec3(0.3, 0.9, 1.0);
uniform vec3 tint2 : source_color = vec3(1.0, 0.3, 0.9);
uniform float twist = 14.0;
uniform float fade = 1.0;
uniform float flow = 3.0;
void fragment() {
	float v = abs(UV.y - 0.5) * 2.0;
	float core = smoothstep(1.0, 0.0, v);
	float braid = 0.55 + 0.45 * sin(UV.x * twist + (UV.y - 0.5) * 5.0 - TIME * flow);
	vec3 c = mix(tint2, tint, braid);
	ALBEDO = c * (0.6 + core * 2.2);
	ALPHA = clamp(core * core * (0.35 + 0.65 * braid) * fade, 0.0, 1.0);
}
""" % ("blend_add" if additive else "blend_mix")
	var m := ShaderMaterial.new()
	m.shader = _shader("ribbon_add" if additive else "ribbon_mix", code)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("tint2", tint2)
	m.set_shader_parameter("twist", twist)
	return m

## Flat expanding shock ring with a jagged (crystal / dust) leading edge. `progress` 0..1 grows it to the quad's edge.
static func shock_material(tint: Color, spikes: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("shock", """shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform vec3 tint : source_color = vec3(0.5, 0.9, 1.0);
uniform float progress = 0.0;
uniform float spikes = 24.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float jag = 0.04 * sin(a * spikes) + 0.02 * sin(a * spikes * 2.7 + 1.3);
	float ring = smoothstep(progress - 0.28, progress, r + jag) * (1.0 - smoothstep(progress, progress + 0.03, r + jag));
	float fill = (1.0 - smoothstep(0.0, max(progress, 0.01), r)) * 0.12;
	float fade_out = 1.0 - progress * progress;
	ALBEDO = tint * (0.9 + ring * 0.8);
	ALPHA = clamp((ring * 0.8 + fill) * fade_out, 0.0, 1.0) * step(r, 1.0);
}
""")
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("spikes", spikes)
	return m

## Raygun beam: hot white core, tinted rim, energy rings racing along it.
static func beam_material(tint: Color, length: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("beam", """shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform vec3 tint : source_color = vec3(0.3, 0.95, 1.0);
uniform float fade = 1.0;
uniform float len = 10.0;
void fragment() {
	float fres = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 1.5);
	float core = 1.0 - fres;
	float rings = 0.5 + 0.5 * sin(UV.y * len * 6.0 - TIME * 18.0);
	float pulse = 0.75 + 0.25 * sin(TIME * 40.0);
	ALBEDO = mix(tint, vec3(1.0), fres * 0.35) * (0.9 + fres * 0.9) * pulse;
	ALPHA = clamp((0.1 + core * 0.08 + fres * (0.3 + 0.5 * rings)) * fade, 0.0, 1.0);
}
""")
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("len", length)
	return m

## Kinetic orb skin: dark alloy panels with cyan / magenta seams that brighten with `charge` (0..1).
static func orb_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("orb", """shader_type spatial;
uniform float charge = 0.0;
void fragment() {
	float wave = sin(UV.y * 3.14159) * 1.5;
	float seam = smoothstep(0.12, 0.0, abs(sin(UV.x * 6.28318 * 3.0 + wave)));
	float band = smoothstep(0.05, 0.0, abs(UV.y - 0.5 + 0.12 * sin(UV.x * 6.28318 * 3.0)));
	vec3 glow = mix(vec3(0.2, 0.9, 1.0), vec3(1.0, 0.25, 0.95), 0.5 + 0.5 * sin(UV.x * 6.28318));
	ALBEDO = vec3(0.07, 0.09, 0.16);
	METALLIC = 0.7;
	ROUGHNESS = 0.3;
	EMISSION = glow * (seam + band) * (1.6 + charge * 4.0) + glow * charge * 0.4;
}
""")
	return m

static func glow_mat(col: Color, energy: float = 2.0, alpha: float = 1.0, additive: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(col.r * energy, col.g * energy, col.b * energy, alpha)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if alpha < 1.0 or additive:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m

static func metal_mat(col: Color, rough: float = 0.35, metal: float = 0.85, emis: Color = Color(0, 0, 0), energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emis
		m.emission_energy_multiplier = energy
	return m

# ---------------------------------------------------------------- mesh helpers

## Basis whose Y axis points along `dir` (for cylinders / cones laid along a direction).
static func basis_y(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var x := y.cross(Vector3.UP)
	if x.length_squared() < 0.0001:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)

## Turns `node` so its -Z looks along `dir` (safe for straight up / down and zero vectors).
static func face_dir(node: Node3D, dir: Vector3) -> void:
	if dir.length_squared() < 0.000001:
		return
	var d := dir.normalized()
	var up := Vector3.UP if absf(d.y) < 0.97 else Vector3.FORWARD
	node.global_transform = Transform3D(Basis.looking_at(d, up), node.global_position)

## Extrudes a 2D outline (XY) into a flat prism `depth` thick (Z). Used for the knife blade, axe head and vine leaves.
static func extrude(poly: PackedVector2Array, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tris := Geometry2D.triangulate_polygon(poly)
	var h := depth * 0.5
	for side in [1.0, -1.0]:
		var s: float = side
		var i := 0
		while i + 2 < tris.size():
			var order := [tris[i], tris[i + 1], tris[i + 2]] if s > 0.0 else [tris[i + 2], tris[i + 1], tris[i]]
			for idx in order:
				var p: Vector2 = poly[idx]
				st.set_normal(Vector3(0.0, 0.0, s))
				st.add_vertex(Vector3(p.x, p.y, h * s))
			i += 3
	var n := poly.size()
	for i in n:
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % n]
		var e := (b - a).normalized()
		var nrm := Vector3(e.y, -e.x, 0.0)
		var quad := [Vector3(a.x, a.y, h), Vector3(b.x, b.y, h), Vector3(b.x, b.y, -h), Vector3(a.x, a.y, h), Vector3(b.x, b.y, -h), Vector3(a.x, a.y, -h)]
		for v in quad:
			st.set_normal(nrm)
			st.add_vertex(v)
	return st.commit()

static func _mi(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _cyl(radius: float, height: float, top: float = -1.0, sides: int = 12) -> CylinderMesh:
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius
	cm.top_radius = radius if top < 0.0 else top
	cm.height = height
	cm.radial_segments = sides
	cm.rings = 1
	return cm

static func _torus(ring_radius: float, tube: float) -> TorusMesh:
	var tm := TorusMesh.new()
	tm.inner_radius = ring_radius - tube
	tm.outer_radius = ring_radius + tube
	tm.rings = 28
	tm.ring_segments = 8
	return tm

# ---------------------------------------------------------------- projectile models (forward = -Z)

## Throwing Knife (sheet 15): leaf blade with a glowing cyan edge, cross guard, wrapped grip and ring pommel.
static func knife_model() -> Node3D:
	var root := Node3D.new()
	var tilt := Node3D.new() # outlines are drawn tip-up (+Y); lay them along -Z
	tilt.rotation.x = -PI * 0.5
	tilt.scale = Vector3.ONE * 1.5
	root.add_child(tilt)
	if not _meshes.has("knife_blade"):
		_meshes["knife_blade"] = extrude(PackedVector2Array([Vector2(0.0, 0.44), Vector2(0.05, 0.24), Vector2(0.042, 0.02), Vector2(-0.042, 0.02), Vector2(-0.05, 0.24)]), 0.014)
		_meshes["knife_edge"] = extrude(PackedVector2Array([Vector2(0.0, 0.47), Vector2(0.062, 0.24), Vector2(0.05, 0.0), Vector2(0.03, 0.0), Vector2(0.036, 0.23), Vector2(0.0, 0.4), Vector2(-0.036, 0.23), Vector2(-0.03, 0.0), Vector2(-0.05, 0.0), Vector2(-0.062, 0.24)]), 0.006)
	_mi(tilt, _meshes["knife_blade"], metal_mat(Color(0.62, 0.78, 0.9), 0.2, 0.9, Color(0.2, 0.7, 1.0), 0.35))
	_mi(tilt, _meshes["knife_edge"], glow_mat(Color(0.35, 0.92, 1.0), 2.4))
	var dark := metal_mat(Color(0.1, 0.11, 0.14), 0.5, 0.7)
	var guard := BoxMesh.new()
	guard.size = Vector3(0.15, 0.022, 0.034)
	_mi(tilt, guard, metal_mat(Color(0.3, 0.33, 0.38), 0.3, 0.9), Vector3(0.0, 0.01, 0.0))
	_mi(tilt, _cyl(0.02, 0.16), dark, Vector3(0.0, -0.08, 0.0))
	for i in 3: # grip wraps
		_mi(tilt, _cyl(0.024, 0.014), glow_mat(Color(0.3, 0.9, 1.0), 1.2), Vector3(0.0, -0.035 - 0.045 * i, 0.0))
	var pommel := _mi(tilt, _torus(0.03, 0.009), metal_mat(Color(0.35, 0.38, 0.42), 0.3, 0.9), Vector3(0.0, -0.19, 0.0))
	pommel.rotation.x = PI * 0.5
	return root

## Throwing Axe (sheet 16): bearded head with a magenta energy edge, rear spike, wrapped haft. Lies in its local XY plane
## (haft along Y) so the projectile can tumble it around Z.
static func axe_model() -> Node3D:
	var root := Node3D.new()
	root.scale = Vector3.ONE * 1.25
	if not _meshes.has("axe_head"):
		_meshes["axe_head"] = extrude(PackedVector2Array([Vector2(0.02, 0.2), Vector2(0.1, 0.33), Vector2(0.25, 0.38), Vector2(0.31, 0.24), Vector2(0.25, 0.06), Vector2(0.1, 0.1), Vector2(0.02, 0.16)]), 0.03)
		_meshes["axe_edge"] = extrude(PackedVector2Array([Vector2(0.24, 0.4), Vector2(0.335, 0.24), Vector2(0.24, 0.035), Vector2(0.285, 0.24)]), 0.012)
		_meshes["axe_spike"] = extrude(PackedVector2Array([Vector2(-0.02, 0.18), Vector2(-0.13, 0.25), Vector2(-0.02, 0.3)]), 0.022)
	var steel := metal_mat(Color(0.2, 0.22, 0.27), 0.3, 0.9)
	_mi(root, _meshes["axe_head"], steel)
	_mi(root, _meshes["axe_edge"], glow_mat(Color(1.0, 0.35, 0.95), 2.6))
	_mi(root, _meshes["axe_spike"], steel)
	_mi(root, _cyl(0.024, 0.72), metal_mat(Color(0.16, 0.13, 0.12), 0.6, 0.3), Vector3(0.0, -0.02, 0.0))
	_mi(root, _cyl(0.034, 0.1), steel, Vector3(0.0, 0.24, 0.0)) # socket the head sits on
	for y in [-0.3, -0.22, -0.14]:
		var wy: float = y
		_mi(root, _cyl(0.029, 0.03), glow_mat(Color(1.0, 0.35, 0.95), 1.3), Vector3(0.0, wy, 0.0))
	_mi(root, _cyl(0.03, 0.04, 0.02), steel, Vector3(0.0, -0.39, 0.0))
	return root

## Volleyball kinetic orb (sheet 08). Returns the mesh instance; its material has the `charge` uniform.
static func orb_model(radius: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	mi.mesh = sm
	mi.material_override = orb_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Buckshot pellet: hot brass slug with a tracer tail (laid along -Z).
static func pellet_model() -> Node3D:
	var root := Node3D.new()
	var slug := CapsuleMesh.new()
	slug.radius = 0.035
	slug.height = 0.16
	var a := _mi(root, slug, glow_mat(Color(1.0, 0.82, 0.4), 2.6))
	a.rotation.x = PI * 0.5
	var tail := _mi(root, _cyl(0.004, 0.7, 0.028, 6), glow_mat(Color(1.0, 0.6, 0.2), 1.6, 0.55, true), Vector3(0.0, 0.0, 0.42))
	tail.rotation.x = PI * 0.5
	return root

# ---------------------------------------------------------------- ribbons (lasso rope, vine, water stream)

static func ribbon_new(host: Node, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = ImmediateMesh.new()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	mi.global_transform = Transform3D.IDENTITY
	return mi

## Rebuilds the ribbon as two crossed strips through `pts` (world space).
static func ribbon_set(mi: MeshInstance3D, pts: PackedVector3Array, width: float) -> void:
	var im := mi.mesh as ImmediateMesh
	im.clear_surfaces()
	var n := pts.size()
	if n < 2:
		return
	for pass_i in 2:
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var run := 0.0
		for i in n:
			var dir := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var side := dir.cross(Vector3.UP)
			if side.length_squared() < 0.0001:
				side = Vector3.RIGHT
			side = side.normalized()
			if pass_i == 1:
				side = dir.cross(side).normalized()
			if i > 0:
				run += pts[i].distance_to(pts[i - 1])
			im.surface_set_uv(Vector2(run, 0.0))
			im.surface_add_vertex(pts[i] - side * width * 0.5)
			im.surface_set_uv(Vector2(run, 1.0))
			im.surface_add_vertex(pts[i] + side * width * 0.5)
		im.surface_end()

## Points from a to b with a downward sag and an optional sideways wiggle (rope slack / vine snaking).
static func curve_points(a: Vector3, b: Vector3, sag: float, wiggle: float = 0.0, phase: float = 0.0, steps: int = 16) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var flat := b - a
	var side := flat.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	for i in steps + 1:
		var t := float(i) / float(steps)
		var p := a.lerp(b, t)
		var arch := sin(t * PI)
		p.y -= sag * arch
		p += side * wiggle * arch * sin(t * 9.0 + phase)
		pts.append(p)
	return pts

# ---------------------------------------------------------------- particles / lights / text

static func _ramp(c0: Color, c1: Color, c2: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, c0)
	g.set_color(1, c2)
	g.add_point(0.45, c1)
	return g

## Soft round sprite for every particle (a bare quad would read as a hard square).
static func soft_tex() -> Texture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.4, Color(1, 1, 1, 0.6))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_soft = t
	return _soft

static func particle_quad(size: float, additive: bool) -> QuadMesh:
	var qm := QuadMesh.new()
	qm.size = Vector2(size * 1.7, size * 1.7)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = soft_tex()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.material = mat
	return qm

## One-shot spray of sparks / droplets. `dir` zero = all directions.
static func burst(host: Node, pos: Vector3, col: Color, amount: int = 18, speed: float = 4.0, grav: float = -7.0, life: float = 0.5, size: float = 0.08, dir: Vector3 = Vector3.ZERO, spread: float = 180.0) -> void:
	if host == null or not host.is_inside_tree():
		return
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = life
	p.direction = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.UP
	p.spread = spread
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, grav, 0.0)
	p.color_ramp = _ramp(Color(1, 1, 1, 0.9), Color(col.r, col.g, col.b, 0.75), Color(col.r, col.g, col.b, 0.0))
	p.mesh = particle_quad(size, true)
	host.add_child(p)
	p.global_position = pos
	p.emitting = true
	host.get_tree().create_timer(life + 0.4).timeout.connect(p.queue_free)

## Continuous status effect that the manager keeps on top of an afflicted enemy. kind: "burn" (flames) or "acid" (neon drips).
static func status_particles(host: Node, kind: String) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.42
	p.direction = Vector3.UP
	if kind == "burn":
		p.amount = 22
		p.lifetime = 0.7
		p.spread = 20.0
		p.initial_velocity_min = 0.8
		p.initial_velocity_max = 1.9
		p.gravity = Vector3(0.0, 1.6, 0.0)
		p.color_ramp = _ramp(Color(1.0, 0.9, 0.45, 0.6), Color(1.0, 0.42, 0.08, 0.5), Color(0.7, 0.08, 0.0, 0.0))
		p.mesh = particle_quad(0.2, true)
	else:
		p.amount = 16
		p.lifetime = 0.9
		p.spread = 60.0
		p.initial_velocity_min = 0.2
		p.initial_velocity_max = 0.7
		p.gravity = Vector3(0.0, -2.6, 0.0)
		p.color_ramp = _ramp(Color(0.85, 1.0, 0.5, 0.95), Color(0.35, 1.0, 0.05, 0.85), Color(0.2, 0.8, 0.0, 0.0))
		p.mesh = particle_quad(0.11, true)
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.6))
	sc.add_point(Vector2(0.3, 1.0))
	sc.add_point(Vector2(1.0, 0.15))
	p.scale_amount_curve = sc
	host.add_child(p)
	p.emitting = true
	return p

static func flash_light(host: Node, pos: Vector3, col: Color, energy: float, rng: float, time: float) -> void:
	if host == null or not host.is_inside_tree():
		return
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	host.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, time)
	tw.tween_callback(l.queue_free)

## Rising, fading caption in the project font (procs, DoT ticks, "COMPATIBILITY ERROR", ...).
static func float_text(host: Node, pos: Vector3, text: String, col: Color, size: int = 28) -> void:
	if host == null or not host.is_inside_tree():
		return
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0012
	l.font_size = size
	l.outline_size = 10
	l.modulate = col
	if font() != null:
		l.font = font()
	host.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "global_position:y", pos.y + 0.9, 0.8)
	tw.tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)

# ---------------------------------------------------------------- composite effects

## Ground shock ring growing to `radius` (Frost Crown pulse, lasso impact, shovel bounce, pickups).
static func shock_ring(host: Node, pos: Vector3, radius: float, col: Color, time: float = 0.5, spikes: float = 24.0) -> void:
	if host == null or not host.is_inside_tree():
		return
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.0, radius * 2.0)
	mi.mesh = pm
	var mat := shock_material(col, spikes)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	mi.global_position = pos
	var tw := mi.create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("progress", v), 0.0, 1.0, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(mi.queue_free)

## Frost Crown: a ring of ice shards (tall / short, like the sheet icon) that snaps up around a point and melts away.
static func ice_crown(host: Node, radius: float, spikes: int = 9) -> Node3D:
	var root := Node3D.new()
	var ice := StandardMaterial3D.new()
	ice.albedo_color = Color(0.7, 0.92, 1.0, 0.82)
	ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ice.roughness = 0.08
	ice.metallic = 0.2
	ice.emission_enabled = true
	ice.emission = Color(0.35, 0.8, 1.0)
	ice.emission_energy_multiplier = 1.4
	_mi(root, _torus(radius, 0.022), glow_mat(Color(0.55, 0.9, 1.0), 2.0))
	for i in spikes:
		var a := TAU * float(i) / float(spikes)
		var tall := i % 3 == 0
		var h := 0.34 if tall else 0.2
		var shard := _mi(root, _cyl(0.06 if tall else 0.045, h, 0.0, 5), ice, Vector3(cos(a) * radius, h * 0.5, sin(a) * radius))
		shard.rotation = Vector3(sin(a) * 0.28, a, -cos(a) * 0.28) # lean outward
	host.add_child(root)
	root.scale = Vector3(1.0, 0.05, 1.0)
	var tw := root.create_tween()
	tw.tween_property(root, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.55)
	tw.tween_property(root, "scale", Vector3(1.0, 0.02, 1.0), 0.3)
	tw.tween_callback(root.queue_free)
	return root

## Raygun beam along `dir`. Returns the root; call beam_set_radius() while it expands, beam_fade() to finish.
static func beam(host: Node, from: Vector3, dir: Vector3, length: float, col: Color) -> Node3D:
	var root := Node3D.new()
	host.add_child(root)
	root.global_transform = Transform3D(basis_y(dir), from + dir.normalized() * length * 0.5)
	var shell := _mi(root, _cyl(1.0, 1.0, -1.0, 28), beam_material(col, length))
	shell.name = "Shell"
	var core := _mi(root, _cyl(1.0, 1.0, -1.0, 12), glow_mat(Color(0.9, 1.0, 1.0), 1.3, 0.7, true))
	core.name = "Core"
	for i in 5: # focusing rings, like the emitter rings on the sheet icon
		var ring := _mi(root, _torus(1.0, 0.03), glow_mat(col, 2.4, 0.9, true))
		ring.name = "Ring%d" % i
		ring.position.y = (float(i) / 4.0 - 0.5) * 0.9
	var l := OmniLight3D.new()
	l.name = "Light"
	l.light_color = col
	l.light_energy = 3.0
	l.omni_range = 7.0
	root.add_child(l)
	root.set_meta("length", length)
	beam_set_radius(root, 0.05)
	return root

static func beam_set_radius(root: Node3D, r: float) -> void:
	var length: float = root.get_meta("length", 1.0)
	for c in root.get_children():
		var n := c as Node3D
		if n == null:
			continue
		if n.name == "Shell":
			n.scale = Vector3(r, length, r)
		elif n.name == "Core":
			n.scale = Vector3(minf(r * 0.16, 0.12), length, minf(r * 0.16, 0.12))
		elif String(n.name).begins_with("Ring"):
			n.scale = Vector3.ONE * r * 1.25
			n.position.y = (float(int(String(n.name).substr(4))) / 4.0 - 0.5) * length * 0.9

static func beam_fade(root: Node3D, time: float = 0.22) -> void:
	if root == null or not is_instance_valid(root):
		return
	var fade_fn := func(v: float) -> void:
		for c in root.get_children():
			var mi := c as MeshInstance3D
			if mi != null:
				var sm := mi.material_override as ShaderMaterial
				if sm != null:
					sm.set_shader_parameter("fade", v)
				mi.scale.x *= 0.86
				mi.scale.z *= 0.86
			elif c is OmniLight3D:
				(c as OmniLight3D).light_energy = 3.0 * v
	var tw := root.create_tween()
	tw.tween_method(fade_fn, 1.0, 0.0, time)
	tw.tween_callback(root.queue_free)

## Water Cannon blast: pressurised stream core plus a cone of spray.
static func water_jet(host: Node, from: Vector3, dir: Vector3, reach: float, cone_deg: float) -> void:
	if host == null or not host.is_inside_tree():
		return
	var d := dir.normalized()
	var mat := ribbon_material(Color(0.75, 0.92, 1.0), Color(0.15, 0.45, 1.0), 9.0)
	mat.set_shader_parameter("flow", 26.0)
	var stream := ribbon_new(host, mat)
	ribbon_set(stream, curve_points(from, from + d * reach, 0.25, 0.08, 1.0, 12), 0.34)
	var tw := stream.create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("fade", v), 1.0, 0.0, 0.4)
	tw.tween_callback(stream.queue_free)
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.7
	p.amount = 110
	p.lifetime = 0.5
	p.direction = d
	p.spread = cone_deg
	p.initial_velocity_min = reach * 1.2
	p.initial_velocity_max = reach * 2.2
	p.gravity = Vector3(0.0, -5.0, 0.0)
	p.color_ramp = _ramp(Color(0.95, 1.0, 1.0, 0.95), Color(0.35, 0.65, 1.0, 0.8), Color(0.15, 0.4, 1.0, 0.0))
	p.mesh = particle_quad(0.13, true)
	host.add_child(p)
	p.global_position = from
	p.emitting = true
	host.get_tree().create_timer(1.0).timeout.connect(p.queue_free)
	flash_light(host, from + d * 1.0, Color(0.4, 0.7, 1.0), 2.5, 6.0, 0.35)

## Vine coil that the manager keeps wrapped around a snared enemy: three leaning rings and a spray of leaves.
static func vine_wrap(host: Node) -> Node3D:
	var root := Node3D.new()
	var bark := metal_mat(Color(0.12, 0.3, 0.08), 0.8, 0.0, Color(0.25, 0.9, 0.2), 0.6)
	if not _meshes.has("leaf"):
		_meshes["leaf"] = extrude(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.05, 0.07), Vector2(0.0, 0.19), Vector2(-0.05, 0.07)]), 0.008)
	var leaf_mat := metal_mat(Color(0.2, 0.62, 0.14), 0.6, 0.0, Color(0.35, 1.0, 0.2), 0.9)
	for i in 3:
		var ring := _mi(root, _torus(0.46 - 0.03 * i, 0.034), bark, Vector3(0.0, -0.3 + 0.3 * i, 0.0))
		ring.rotation = Vector3(0.35 * (1 - i), 0.0, 0.3 * (i - 1) + 0.15)
		for k in 3:
			var a := TAU * (float(k) / 3.0) + i * 0.7
			var leaf := _mi(ring, _meshes["leaf"], leaf_mat, Vector3(cos(a) * 0.47, 0.0, sin(a) * 0.47))
			leaf.rotation = Vector3(0.5, -a, 0.9)
	host.add_child(root)
	root.scale = Vector3.ONE * 0.2
	root.create_tween().tween_property(root, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return root

## Lasso loop (cinches around the roped enemy).
static func lasso_loop(host: Node, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _torus(0.52, 0.03)
	mi.material_override = glow_mat(col, 2.4)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	return mi

## Muzzle blast for Pocket Buckshot: flash, sparks and a few ejected brass casings.
static func muzzle_blast(host: Node, pos: Vector3, dir: Vector3) -> void:
	flash_light(host, pos, Color(1.0, 0.75, 0.35), 5.0, 7.0, 0.16)
	burst(host, pos, Color(1.0, 0.7, 0.25), 26, 9.0, -3.0, 0.22, 0.1, dir, 26.0)
	burst(host, pos, Color(0.9, 0.7, 0.3), 6, 3.0, -9.0, 0.7, 0.06, Vector3.UP - dir * 0.5, 40.0)
