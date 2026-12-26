extends RefCounted
## The Master Star: the single-use capture item of the Wildgrass Car. It is a star that has fallen in on itself, a small
## black hole: a pitch-black core, a thin ring of light hugging its edge, a disk of burning matter turning round it,
## sparks spiralling in, and the scene behind it bending round the core. All of it is built in code.
## build() returns the model; tips() gives five spots on the rim of the disk (for the lights that count the capture
## roll); small() is the tiny yellow star that circles a stunned creature.

const GOLD := Color(1.0, 0.8, 0.28)
const CORE := Color(0.4, 0.95, 1.0)
const LENS_SHADER := "res://assets/wildgrass_car/shaders/black_hole_lens.gdshader"
const DISK_SHADER := "res://assets/wildgrass_car/shaders/black_hole_disk.gdshader"

## Look of every Master Star built from now on (wildgrass_car_1.gd sets these from its exports).
## Radius of the black core as a share of the model's size.
static var core_share: float = 0.34
## How hard the scene behind is bent round the core (0 = none).
static var bend_strength: float = 1.0
## Turns of the disk's streaks per second, and how bright the disk and the ring burn.
static var disk_spin: float = 0.5
static var disk_energy: float = 1.0
## How far the disk leans out of level, in degrees.
static var disk_tilt_degrees: float = 9.0
static var spark_count: int = 16

## The flat ring the burning matter is drawn on: `inner` to `outer` metres from the centre, lying level.
static func _disk_mesh(inner: float, outer: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 72
	for i in seg:
		var u0 := float(i) / float(seg)
		var u1 := float(i + 1) / float(seg)
		var d0 := Vector3(cos(u0 * TAU), 0.0, sin(u0 * TAU))
		var d1 := Vector3(cos(u1 * TAU), 0.0, sin(u1 * TAU))
		var quad := [[d0 * inner, Vector2(u0, 0.0)], [d0 * outer, Vector2(u0, 1.0)], [d1 * outer, Vector2(u1, 1.0)],
			[d0 * inner, Vector2(u0, 0.0)], [d1 * outer, Vector2(u1, 1.0)], [d1 * inner, Vector2(u1, 0.0)]]
		for q: Array in quad:
			st.set_normal(Vector3.UP)
			st.set_uv(q[1])
			st.add_vertex(q[0])
	return st.commit()

## Five spots evenly round the rim of the disk, `size` metres out.
static func tips(size: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in 5:
		var a := PI * 0.5 + TAU * float(i) / 5.0
		out.append(Vector3(cos(a), 0.0, sin(a)) * size)
	return out

## The whole black hole. `size` is the radius of its disk in metres; the core is core_share of that.
static func build(size: float = 0.34, with_light: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "MasterStar"
	var core_r := size * core_share
	# the core: nothing comes back from it
	var core := MeshInstance3D.new()
	core.name = "Core"
	var sm := SphereMesh.new()
	sm.radius = core_r
	sm.height = core_r * 2.0
	sm.radial_segments = 28
	sm.rings = 14
	core.mesh = sm
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.albedo_color = Color(0, 0, 0)
	cm.disable_fog = true
	# drawn with the see-through things (first of them, still writing depth), so that the bending behind it sees the
	# scene without the core in it, while the disk still passes behind the core and in front of it
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	cm.render_priority = -2
	core.material_override = cm
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)
	# the bending of the scene behind, the ring of light and the lifted glow of the far side of the disk
	var lens_r := size * 1.3
	var lens := MeshInstance3D.new()
	lens.name = "Lens"
	var lq := QuadMesh.new()
	lq.size = Vector2(lens_r, lens_r) * 2.0
	lens.mesh = lq
	var lm := ShaderMaterial.new()
	lm.shader = load(LENS_SHADER) as Shader
	lm.set_shader_parameter("horizon", core_r / lens_r)
	lm.set_shader_parameter("bend", bend_strength)
	lm.set_shader_parameter("ring_energy", 3.2 * disk_energy)
	lm.set_shader_parameter("halo_energy", 1.1 * disk_energy)
	lm.render_priority = -1 # before the disk, so the disk is drawn over the bent picture
	lens.material_override = lm
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lens.extra_cull_margin = lens_r
	root.add_child(lens)
	# the disk of burning matter
	var disk := MeshInstance3D.new()
	disk.name = "Disk"
	disk.mesh = _disk_mesh(core_r * 1.22, size)
	var dm := ShaderMaterial.new()
	dm.shader = load(DISK_SHADER) as Shader
	dm.set_shader_parameter("spin", disk_spin)
	dm.set_shader_parameter("energy", 1.9 * disk_energy)
	disk.material_override = dm
	disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disk.rotation_degrees = Vector3(disk_tilt_degrees, 0.0, disk_tilt_degrees * 0.4)
	root.add_child(disk)
	# sparks caught at the rim, spiralling in
	if spark_count > 0:
		var p := CPUParticles3D.new()
		p.name = "Sparks"
		p.amount = spark_count
		p.lifetime = 1.3
		p.local_coords = true
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		p.emission_ring_axis = Vector3.UP
		p.emission_ring_radius = size * 1.25
		p.emission_ring_inner_radius = size * 0.95
		p.emission_ring_height = size * 0.06
		p.direction = Vector3.UP
		p.spread = 180.0
		p.initial_velocity_min = 0.0
		p.initial_velocity_max = size * 0.12
		p.gravity = Vector3.ZERO
		p.radial_accel_min = -size * 1.5
		p.radial_accel_max = -size * 1.1
		p.tangential_accel_min = size * 2.2
		p.tangential_accel_max = size * 3.0
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.2
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1.0, 0.75, 0.4, 0.0))
		ramp.add_point(0.25, Color(1.0, 0.8, 0.5, 1.0))
		ramp.set_color(ramp.get_point_count() - 1, Color(1.0, 0.95, 0.85, 0.0))
		p.color_ramp = ramp
		var q := QuadMesh.new()
		q.size = Vector2.ONE * size * 0.07
		var qm := StandardMaterial3D.new()
		qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		qm.vertex_color_use_as_albedo = true
		qm.albedo_color = Color(1.6, 1.3, 0.9)
		qm.disable_fog = true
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
		qm.albedo_texture = gt
		q.material = qm
		p.mesh = q
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(p)
	if with_light:
		var l := OmniLight3D.new()
		l.name = "Glow"
		l.light_color = Color(1.0, 0.7, 0.36)
		l.light_energy = 1.3
		l.omni_range = maxf(size * 11.0, 2.2)
		l.shadow_enabled = false
		root.add_child(l)
	return root

## A five-pointed star with a raised centre (the small yellow stun stars).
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
