extends RefCounted
## The Master Star: the single-use capture item of the Wildgrass Car. A faceted five-pointed star of warm gold round a
## cyan core, built in code. build() returns the model; tips() gives the five point positions (for the lights that count
## the capture roll); small() is the tiny yellow star that circles a stunned creature.

const GOLD := Color(1.0, 0.8, 0.28)
const CORE := Color(0.4, 0.95, 1.0)

static func _star_mesh(inner: float, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim: Array[Vector3] = []
	for i in 10:
		var a := PI * 0.5 + TAU * float(i) / 10.0
		var r := 1.0 if i % 2 == 0 else inner
		rim.append(Vector3(cos(a) * r, sin(a) * r, 0.0))
	for side in 2:
		var apex := Vector3(0.0, 0.0, depth if side == 0 else -depth)
		for i in 10:
			var a := rim[i]
			var b := rim[(i + 1) % 10]
			var tri := [apex, b, a] if side == 0 else [apex, a, b]
			var shade := 1.0 if i % 2 == 0 else 0.72 # alternate facets catch the light differently
			for p in tri:
				st.set_color(Color(shade, shade, shade))
				st.add_vertex(p)
	st.generate_normals()
	return st.commit()

static func tips(size: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in 5:
		var a := PI * 0.5 + TAU * float(i) / 5.0
		out.append(Vector3(cos(a), sin(a), 0.0) * size)
	return out

## The full star, `size` metres from centre to tip, with its core and a soft light.
static func build(size: float = 0.34, with_light: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "MasterStar"
	var mi := MeshInstance3D.new()
	mi.name = "Star"
	mi.mesh = _star_mesh(0.42, 0.3)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = GOLD
	m.metallic = 0.75
	m.roughness = 0.28
	m.emission_enabled = true
	m.emission = Color(1.0, 0.66, 0.16)
	m.emission_energy_multiplier = 0.9
	mi.material_override = m
	mi.scale = Vector3.ONE * size
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var core := MeshInstance3D.new()
	core.name = "Core"
	var sm := SphereMesh.new()
	sm.radius = size * 0.2
	sm.height = size * 0.4
	sm.radial_segments = 16
	sm.rings = 8
	core.mesh = sm
	var cm := StandardMaterial3D.new()
	cm.albedo_color = CORE
	cm.emission_enabled = true
	cm.emission = CORE
	cm.emission_energy_multiplier = 3.2
	core.material_override = cm
	core.scale = Vector3(1.0, 1.0, 1.9)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)
	if with_light:
		var l := OmniLight3D.new()
		l.name = "Glow"
		l.light_color = Color(1.0, 0.82, 0.4)
		l.light_energy = 1.6
		l.omni_range = 5.0
		l.shadow_enabled = false
		root.add_child(l)
	return root

## A small flat-lit yellow star (stun stars, star dust).
static func small(size: float = 0.09, col: Color = Color(1.0, 0.9, 0.25)) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _star_mesh(0.45, 0.22)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col * 1.6
	mi.material_override = m
	mi.scale = Vector3.ONE * size
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## A burst of star dust at `at` (world space) under `host`; it frees itself.
static func dust(host: Node, at: Vector3, col: Color = GOLD, amount: int = 28, speed: float = 3.2) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, -2.2, 0.0)
	p.damping_min = 1.5
	p.damping_max = 3.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	var q := QuadMesh.new()
	q.size = Vector2(0.11, 0.11)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = col * 1.5
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 32
	gt.height = 32
	m.albedo_texture = gt
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)
