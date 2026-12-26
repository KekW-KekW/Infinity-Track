extends RefCounted
## Frozen styling shared by the Broken Car's drones and zombies: ice coat with a cyan rim (frost_overlay.gdshader), ice crystals,
## cold mist sinking off the body, breath, and the burst of ice when one is hit or shattered. Looks only; no rules live here.

const Kit := preload("res://scripts/lost_city_meshes.gd")
const Mats := preload("res://scripts/broken_car_materials.gd")
const ICE_SPARK := Color(0.75, 1.7, 2.3)

static var _puff_tex: GradientTexture2D
static var _clusters: Array[ArrayMesh] = []
static var _shard: ArrayMesh

## Lays the ice coat over every mesh under `root`; returns the material so it can flash.
static func coat(root: Node, strength: float, uv_scale: float = 2.6) -> ShaderMaterial:
	var sm := Mats.shader("frost_overlay", {"grime": Mats.tex("grime"), "strength": strength, "uv_scale": uv_scale})
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.material_overlay = sm
	return sm

## Cluster of ice spikes growing along +Y, about 1 unit tall.
static func crystals(kind: int) -> ArrayMesh:
	if _clusters.is_empty():
		for k in 3:
			var m := Kit.new(60 + k)
			m.use("ice")
			for j in [5, 7, 4][k]:
				var a: float = TAU * j / 5.0 + m.rf(-0.4, 0.4)
				var lean := 0.0 if j == 0 else m.rf(0.35, 0.8)
				var h := 1.0 if j == 0 else m.rf(0.4, 0.8)
				var r := 0.15 * h + 0.03
				m.push(Transform3D(Basis(Vector3(cos(a), 0, sin(a)), lean), Vector3.ZERO))
				m.lathe(PackedVector2Array([Vector2(r * 0.7, -0.08), Vector2(r, h * 0.22), Vector2(r * 0.72, h * 0.66), Vector2(0.0, h)]), 5)
				m.pop()
			_clusters.append(m.commit("main", {"ice": Mats.ice({"glow": 0.35})}))
	return _clusters[posmod(kind, 3)]

static func add_crystals(parent: Node3D, pos: Vector3, rot: Vector3, size: float, kind: int) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = crystals(kind)
	mi.transform = Transform3D(Basis.from_euler(rot).scaled(Vector3.ONE * size), pos)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

static func puff_texture() -> GradientTexture2D:
	if _puff_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
		_puff_tex = GradientTexture2D.new()
		_puff_tex.gradient = g
		_puff_tex.fill = GradientTexture2D.FILL_RADIAL
		_puff_tex.fill_from = Vector2(0.5, 0.5)
		_puff_tex.fill_to = Vector2(0.5, 0.0)
		_puff_tex.width = 64
		_puff_tex.height = 64
	return _puff_tex

static func puff_material(c: Color, lit: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX if lit else BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = puff_texture()
	mat.albedo_color = c
	return mat

static func fade(peak: float) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, peak), Color(1, 1, 1, 0)])
	return g

## Cold air rolling off the body.
static func mist(parent: Node3D, pos: Vector3, radius: float, amount: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(amount, 1)
	p.lifetime = 1.9
	p.preprocess = 1.9
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = Vector3(0, -1, 0)
	p.spread = 70.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.45
	p.gravity = Vector3(0, -0.3, 0.12)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	p.color_ramp = fade(0.17)
	var q := QuadMesh.new()
	q.size = Vector2(0.75, 0.75)
	q.material = puff_material(Color(0.78, 0.92, 1.0))
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = pos
	parent.add_child(p)
	return p

## Little clouds of breath going out along the parent's +Z.
static func breath(parent: Node3D, pos: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 9
	p.lifetime = 1.1
	p.explosiveness = 0.75
	p.local_coords = false
	p.direction = Vector3(0, -0.1, 1)
	p.spread = 14.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.0
	p.gravity = Vector3(0, 0.12, 0)
	p.damping_min = 0.5
	p.damping_max = 0.9
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.1
	p.color_ramp = fade(0.32)
	var q := QuadMesh.new()
	q.size = Vector2(0.26, 0.26)
	q.material = puff_material(Color(0.88, 0.96, 1.0))
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = pos
	parent.add_child(p)
	return p

## Chips of ice and a puff of frost thrown out of `pos`; `big` when it shatters.
static func burst(parent: Node, pos: Vector3, big: bool) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	if _shard == null:
		var m := Kit.new(3)
		m.use("ice")
		m.lathe(PackedVector2Array([Vector2(0.0, -0.07), Vector2(0.035, -0.02), Vector2(0.022, 0.05), Vector2(0.0, 0.1)]), 4)
		_shard = m.commit("main", {"ice": Mats.ice({"glow": 0.5})})
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 34 if big else 9
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 110.0
	p.initial_velocity_min = 1.8
	p.initial_velocity_max = 6.0 if big else 3.6
	p.gravity = Vector3(0, -11.0, 0)
	p.angular_velocity_min = -600.0
	p.angular_velocity_max = 600.0
	p.angle_max = 360.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 2.2 if big else 1.2
	p.mesh = _shard
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	var f := CPUParticles3D.new()
	f.emitting = false
	f.one_shot = true
	f.explosiveness = 0.95
	f.amount = 14 if big else 5
	f.lifetime = 1.0
	f.spread = 180.0
	f.initial_velocity_min = 0.4
	f.initial_velocity_max = 2.2 if big else 1.1
	f.damping_min = 1.5
	f.damping_max = 2.5
	f.gravity = Vector3(0, -0.3, 0)
	f.scale_amount_min = 0.6
	f.scale_amount_max = 1.6 if big else 0.9
	f.color_ramp = fade(0.42)
	var q := QuadMesh.new()
	q.size = Vector2(0.8, 0.8)
	q.material = puff_material(Color(0.82, 0.94, 1.0))
	f.mesh = q
	parent.add_child(f)
	f.global_position = pos
	f.emitting = true
	var t := parent.get_tree().create_timer(1.6)
	t.timeout.connect(p.queue_free)
	t.timeout.connect(f.queue_free)
