extends Node3D
## Kaiju Car: everything that flies, billows and burns when IKAZURON moves through the city.
## Concrete chunks (a MultiMesh simulated here: gravity, one bounce, then they lie on the street and fade), dust
## and smoke puffs, sparks and flashes, shock rings rolling over the street, scars on the asphalt, and the hyper
## beam itself. kaiju_boss.gd, kaiju_building.gd and kaiju_city_builder.gd call the functions below.

const Tools := preload("res://scripts/kaiju_mesh_tools.gd")
const PUFF_SHADER := "res://assets/kaiju_car/shaders/kaiju_puff.gdshader"
const SPARK_SHADER := "res://assets/kaiju_car/shaders/kaiju_spark.gdshader"
const SCAR_SHADER := "res://assets/kaiju_car/shaders/kaiju_scar.gdshader"
const SOLID_SHADER := "res://assets/kaiju_car/shaders/kaiju_solid.gdshader"
const BEAM_SHADER := "res://assets/kaiju_car/shaders/kaiju_beam.gdshader"
const ORB_SHADER := "res://assets/kaiju_car/shaders/kaiju_orb.gdshader"

## Pool sizes. Lower them on a weak machine.
var max_chunks: int = 1100
## Lumps and slabs that stay on the street for good where a tower was blown apart (the oldest go first).
var max_rubble: int = 1800
var max_puffs: int = 380
var max_sparks: int = 300
## Flame tongues a burning wreck throws up each time it puffs, and how big they are.
var flames_per_tick: int = 2
var flame_size: float = 1.0
var max_scars: int = 26
## How long a chunk lies on the street before it sinks away (seconds).
var chunk_rest_seconds: float = 9.0
var dust_color := Color(0.15, 0.155, 0.17, 0.32)
var smoke_color := Color(0.035, 0.035, 0.04, 0.55)
var glow_color := Color(0.25, 0.65, 1.0)

var _chunk_mm: MultiMesh
var _puff_mm: MultiMesh
var _spark_mm: MultiMesh
# chunks
var _c_pos := PackedVector3Array()
var _c_vel := PackedVector3Array()
var _c_axis := PackedVector3Array()
var _c_ang := PackedFloat32Array()
var _c_spin := PackedFloat32Array()
var _c_size := PackedVector3Array()
var _c_life := PackedFloat32Array()
var _c_col := PackedColorArray()
var _c_next: int = 0
var _c_live: int = 0
# puffs
var _p_pos := PackedVector3Array()
var _p_vel := PackedVector3Array()
var _p_age := PackedFloat32Array()
var _p_life := PackedFloat32Array()
var _p_size := PackedFloat32Array()
var _p_grow := PackedFloat32Array()
var _p_col := PackedColorArray()
var _p_misc := PackedVector3Array() # x = random, y = heat, z = spin
var _p_next: int = 0
# sparks
var _s_pos := PackedVector3Array()
var _s_vel := PackedVector3Array()
var _s_age := PackedFloat32Array()
var _s_life := PackedFloat32Array()
var _s_size := PackedFloat32Array()
var _s_col := PackedColorArray()
var _s_misc := PackedVector3Array() # x = random, y = soft flash, z = gravity
var _s_next: int = 0
var _scars: Array[MeshInstance3D] = []
var _scar_next: int = 0
var _scar_heat := PackedFloat32Array()
var _sources: Array = [] # {pos, left, every, t, size, fire}
var _rings: Array = [] # {pos, r, to, speed, t}
var _lights: Array = [] # {light, left, total, energy}
var _rng := RandomNumberGenerator.new()
# beam
var _beam: MeshInstance3D
var _beam_mat: ShaderMaterial
var _beam_light: OmniLight3D
var _beam_on: bool = false
var _rubble_mm: MultiMesh
var _r_next: int = 0
# the ball of light that builds in the jaws before the beam
var _orb: Node3D
var _orb_core: MeshInstance3D
var _orb_shell: MeshInstance3D
var _orb_core_mat: ShaderMaterial
var _orb_shell_mat: ShaderMaterial
var _orb_light: OmniLight3D
var _orb_mote: float = 0.0

func _ready() -> void:
	_rng.seed = 90210
	_build_chunks()
	_build_puffs()
	_build_sparks()
	_build_scars()
	_build_beam()
	_build_rubble()
	_build_orb()

# ---------------------------------------------------------------- build

func _chunk_mesh() -> ArrayMesh:
	# a broken lump of concrete: a block rounded off, its skin fractured into facets, two sides sheared flat
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var noise := FastNoiseLite.new()
	noise.seed = 4471
	noise.frequency = 1.7
	var r := RandomNumberGenerator.new()
	r.seed = 4471
	var cuts: Array = []
	for i in 3:
		var cn := Vector3(r.randf_range(-1.0, 1.0), r.randf_range(-1.0, 1.0), r.randf_range(-1.0, 1.0)).normalized()
		cuts.append([cn, r.randf_range(0.3, 0.44)])
	var n := 4
	var frames := [[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD],
		[Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.BACK, Vector3.LEFT],
		[Vector3.BACK, Vector3.UP, Vector3.LEFT], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT]]
	for fr: Array in frames:
		var out: Vector3 = fr[0]
		var u: Vector3 = fr[1]
		var w: Vector3 = fr[2]
		var grid: Array[Vector3] = []
		for j in n + 1:
			for i in n + 1:
				var p := out * 0.5 + u * (float(j) / float(n) - 0.5) + w * (float(i) / float(n) - 0.5)
				var v := p.lerp(p.normalized() * 0.6, 0.42)
				v += v.normalized() * noise.get_noise_3dv(v * 2.0) * 0.14
				for c: Array in cuts:
					var cn: Vector3 = c[0]
					var over := v.dot(cn) - float(c[1])
					if over > 0.0:
						v -= cn * over
				grid.append(v)
		for j in n:
			for i in n:
				var a := grid[j * (n + 1) + i]
				var b2 := grid[j * (n + 1) + i + 1]
				var c2 := grid[(j + 1) * (n + 1) + i + 1]
				var d := grid[(j + 1) * (n + 1) + i]
				var flip := (i + j) % 2 == 0
				var tris := [[a, b2, c2], [a, c2, d]] if flip else [[a, b2, d], [b2, c2, d]]
				for tri: Array in tris:
					var t0: Vector3 = tri[0]
					var t1: Vector3 = tri[1]
					var t2: Vector3 = tri[2]
					var fn := (t1 - t0).cross(t2 - t0)
					if fn.length_squared() < 1.0e-10:
						continue
					fn = fn.normalized()
					if fn.dot(t0 + t1 + t2) < 0.0:
						fn = -fn
					if (t1 - t0).cross(t2 - t0).dot(fn) > 0.0:
						var sw := t1
						t1 = t2
						t2 = sw
					# each facet its own grey: fresh breaks are paler than the weathered skin
					var k := 0.78 + 0.3 * r.randf()
					for v2: Vector3 in [t0, t1, t2]:
						st.set_normal(fn)
						st.set_color(Color(k, k, k, 0.9))
						st.set_uv2(Vector2.ZERO)
						st.add_vertex(v2)
	return st.commit()

func _build_chunks() -> void:
	_chunk_mm = MultiMesh.new()
	_chunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	_chunk_mm.use_colors = true
	_chunk_mm.mesh = _chunk_mesh()
	_chunk_mm.instance_count = max_chunks
	_chunk_mm.visible_instance_count = max_chunks
	var mat := ShaderMaterial.new()
	mat.shader = load(SOLID_SHADER)
	var mi := MultiMeshInstance3D.new()
	mi.name = "Chunks"
	mi.multimesh = _chunk_mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-400, -20, -400), Vector3(800, 300, 800))
	add_child(mi)
	_c_pos.resize(max_chunks)
	_c_vel.resize(max_chunks)
	_c_axis.resize(max_chunks)
	_c_ang.resize(max_chunks)
	_c_spin.resize(max_chunks)
	_c_size.resize(max_chunks)
	_c_life.resize(max_chunks)
	_c_col.resize(max_chunks)
	var hide := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0, -100, 0))
	for i in max_chunks:
		_c_life[i] = -1.0
		_chunk_mm.set_instance_transform(i, hide)

func _quad_mm(count: int, shader_path: String, node_name: String, priority: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(2.0, 2.0)
	mm.mesh = q
	mm.instance_count = count
	var mat := ShaderMaterial.new()
	mat.shader = load(shader_path)
	mat.render_priority = priority
	var mi := MultiMeshInstance3D.new()
	mi.name = node_name
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-400, -20, -400), Vector3(800, 300, 800))
	add_child(mi)
	var hide := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0, -100, 0))
	for i in count:
		mm.set_instance_transform(i, hide)
		mm.set_instance_custom_data(i, Color(1, 0, 0, 0))
	return mm

func _build_puffs() -> void:
	_puff_mm = _quad_mm(max_puffs, PUFF_SHADER, "Puffs", 1)
	_p_pos.resize(max_puffs)
	_p_vel.resize(max_puffs)
	_p_age.resize(max_puffs)
	_p_life.resize(max_puffs)
	_p_size.resize(max_puffs)
	_p_grow.resize(max_puffs)
	_p_col.resize(max_puffs)
	_p_misc.resize(max_puffs)
	for i in max_puffs:
		_p_life[i] = -1.0

func _build_sparks() -> void:
	_spark_mm = _quad_mm(max_sparks, SPARK_SHADER, "Sparks", 2)
	_s_pos.resize(max_sparks)
	_s_vel.resize(max_sparks)
	_s_age.resize(max_sparks)
	_s_life.resize(max_sparks)
	_s_size.resize(max_sparks)
	_s_col.resize(max_sparks)
	_s_misc.resize(max_sparks)
	for i in max_sparks:
		_s_life[i] = -1.0

func _build_scars() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load(SCAR_SHADER)
	mat.render_priority = -1
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	_scar_heat.resize(max_scars)
	for i in max_scars:
		var mi := MeshInstance3D.new()
		mi.name = "Scar%d" % i
		mi.mesh = pm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_scars.append(mi)

func _build_beam() -> void:
	var geo := Tools.Geo.new()
	geo.tube("b", Vector3.ZERO, Vector3(0, 0, 1), 1.0, 1.25, Color(0, 0, 0, 1), 20)
	geo.tube("b", Vector3.ZERO, Vector3(0, 0, 1), 0.42, 0.5, Color(1, 0, 0, 1), 14)
	geo.tube("b", Vector3.ZERO, Vector3(0, 0, 1), 2.3, 3.1, Color(0, 1, 0, 1), 20)
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = load(BEAM_SHADER)
	_beam_mat.render_priority = 3
	_beam = MeshInstance3D.new()
	_beam.name = "HyperBeam"
	_beam.mesh = geo.meshes()["b"]
	_beam.material_override = _beam_mat
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.visible = false
	_beam.extra_cull_margin = 400.0
	add_child(_beam)
	_beam_light = OmniLight3D.new()
	_beam_light.name = "BeamImpactLight"
	_beam_light.light_color = Color(0.4, 0.72, 1.0)
	_beam_light.omni_range = 46.0
	_beam_light.light_energy = 0.0
	_beam_light.shadow_enabled = false
	_beam_light.visible = false
	add_child(_beam_light)

func _build_rubble() -> void:
	_rubble_mm = MultiMesh.new()
	_rubble_mm.transform_format = MultiMesh.TRANSFORM_3D
	_rubble_mm.use_colors = true
	_rubble_mm.mesh = _chunk_mm.mesh
	_rubble_mm.instance_count = max_rubble
	_rubble_mm.visible_instance_count = max_rubble
	var hide := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0, -100, 0))
	for i in max_rubble:
		_rubble_mm.set_instance_transform(i, hide)
	var mat := ShaderMaterial.new()
	mat.shader = load(SOLID_SHADER)
	var mi := MultiMeshInstance3D.new()
	mi.name = "Rubble"
	mi.multimesh = _rubble_mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-400, -20, -400), Vector3(800, 300, 800))
	add_child(mi)

func _build_orb() -> void:
	_orb = Node3D.new()
	_orb.name = "ChargeOrb"
	_orb.visible = false
	add_child(_orb)
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 48
	sm.rings = 24
	_orb_core_mat = ShaderMaterial.new()
	_orb_core_mat.shader = load(ORB_SHADER)
	_orb_core_mat.set_shader_parameter("shell", 0.0)
	_orb_core_mat.render_priority = 4
	_orb_shell_mat = ShaderMaterial.new()
	_orb_shell_mat.shader = load(ORB_SHADER)
	_orb_shell_mat.set_shader_parameter("shell", 1.0)
	_orb_shell_mat.render_priority = 3
	_orb_core = MeshInstance3D.new()
	_orb_core.name = "Core"
	_orb_core.mesh = sm
	_orb_core.material_override = _orb_core_mat
	_orb_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_orb.add_child(_orb_core)
	_orb_shell = MeshInstance3D.new()
	_orb_shell.name = "Corona"
	_orb_shell.mesh = sm
	_orb_shell.material_override = _orb_shell_mat
	_orb_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_orb_shell.scale = Vector3.ONE * 1.9
	_orb.add_child(_orb_shell)
	_orb_light = OmniLight3D.new()
	_orb_light.name = "OrbLight"
	_orb_light.light_color = Color(0.35, 0.68, 1.0)
	_orb_light.shadow_enabled = false
	_orb_light.light_energy = 0.0
	_orb_light.light_volumetric_fog_energy = 0.15 # it lights the monster and the street, not the whole of the rain
	_orb.add_child(_orb_light)

# ---------------------------------------------------------------- emitters

## Broken concrete that stays where it is put: `count` lumps and slabs lying within `radius` of `pos`.
func rubble(pos: Vector3, radius: float, count: int, tint: Color = Color(0.3, 0.3, 0.32), big: float = 1.0) -> void:
	for k in count:
		var i := _r_next
		_r_next = (_r_next + 1) % max_rubble
		var a := _rng.randf() * TAU
		var r := radius * sqrt(_rng.randf())
		var s := _rng.randf_range(0.4, 1.5) * big
		var sz := Vector3(s * 2.4, s * 0.3, s * 1.6) if _rng.randf() < 0.35 else Vector3(s, s * _rng.randf_range(0.5, 0.9), s * _rng.randf_range(0.7, 1.3))
		var bas := Basis.from_euler(Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf() * TAU, _rng.randf_range(-0.4, 0.4)))
		_rubble_mm.set_instance_transform(i, Transform3D(bas.scaled_local(sz), pos + Vector3(cos(a) * r, sz.y * 0.36, sin(a) * r)))
		var shade := _rng.randf_range(0.55, 1.1)
		_rubble_mm.set_instance_color(i, Color(tint.r * shade, tint.g * shade, tint.b * shade, 1.0))

## The ball of light in the jaws. level 0..1 = how far it has built, radius in metres, squeeze 0..1 = the last
## moment before the beam, when it is pressed small and white. Call every frame while it burns; orb_off() ends it.
func orb(pos: Vector3, level: float, radius: float, squeeze: float = 0.0) -> void:
	_orb.visible = true
	_orb.global_position = pos
	var r := maxf(radius * (1.0 - 0.35 * squeeze), 0.05)
	_orb_core.scale = Vector3.ONE * r
	_orb_shell.scale = Vector3.ONE * r * (1.9 + 0.5 * squeeze)
	_orb_core_mat.set_shader_parameter("charge", level)
	_orb_core_mat.set_shader_parameter("squeeze", squeeze)
	_orb_shell_mat.set_shader_parameter("charge", level)
	_orb_shell_mat.set_shader_parameter("squeeze", squeeze)
	_orb_light.light_energy = (1.5 + 9.0 * level + 3.0 * squeeze) * (0.92 + 0.08 * sin(float(Time.get_ticks_msec()) * 0.03))
	_orb_light.omni_range = 10.0 + 46.0 * level
	# light drawn in out of the rain: motes fall into it from all round, more of them the fuller it is
	_orb_mote += get_process_delta_time() * (5.0 + 34.0 * level)
	while _orb_mote >= 1.0:
		_orb_mote -= 1.0
		var d := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized()
		var far := r * _rng.randf_range(2.6, 5.0) + 1.5
		var life := _rng.randf_range(0.45, 0.9)
		var i := _s_next
		_s_next = (_s_next + 1) % max_sparks
		_s_pos[i] = pos + d * far
		_s_vel[i] = -d * (far - r * 0.5) / life
		_s_age[i] = 0.0
		_s_life[i] = life
		_s_size[i] = _rng.randf_range(0.08, 0.2) * (0.6 + 0.8 * level)
		_s_col[i] = Color(0.55, 0.82, 1.0)
		_s_misc[i] = Vector3(_rng.randf(), 0.0, 0.0)
		_spark_mm.set_instance_color(i, _s_col[i])

func orb_off() -> void:
	_orb.visible = false
	_orb_light.light_energy = 0.0

## Concrete flung from `pos`. extent = the box they start in, speed = how hard they fly out, up = extra lift.
func debris(pos: Vector3, extent: Vector3, count: int, speed: float, up: float, tint: Color = Color(0.3, 0.3, 0.32), big: float = 1.0) -> void:
	for k in count:
		var i := _c_next
		_c_next = (_c_next + 1) % max_chunks
		_c_pos[i] = pos + Vector3(_rng.randf_range(-0.5, 0.5) * extent.x, _rng.randf_range(-0.5, 0.5) * extent.y, _rng.randf_range(-0.5, 0.5) * extent.z)
		var dir := Vector3(_rng.randf_range(-1, 1), 0.0, _rng.randf_range(-1, 1))
		if dir.length_squared() < 0.001:
			dir = Vector3.RIGHT
		_c_vel[i] = dir.normalized() * speed * _rng.randf_range(0.25, 1.0) + Vector3.UP * (up * _rng.randf_range(0.3, 1.0))
		_c_axis[i] = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized()
		_c_ang[i] = _rng.randf() * TAU
		_c_spin[i] = _rng.randf_range(-7.0, 7.0)
		var s := _rng.randf_range(0.35, 1.5) * big
		if _rng.randf() < 0.3:
			_c_size[i] = Vector3(s * 2.2, s * 0.28, s * 1.5) # a slab of floor
		else:
			_c_size[i] = Vector3(s, s * _rng.randf_range(0.5, 1.0), s * _rng.randf_range(0.6, 1.2))
		_c_life[i] = chunk_rest_seconds + _rng.randf_range(0.0, 3.0)
		var shade := _rng.randf_range(0.6, 1.15)
		_c_col[i] = Color(tint.r * shade, tint.g * shade, tint.b * shade, 1.0)
		_chunk_mm.set_instance_color(i, _c_col[i])

func _puff(pos: Vector3, vel: Vector3, size: float, grow: float, life: float, col: Color, heat: float = 0.0) -> void:
	var i := _p_next
	_p_next = (_p_next + 1) % max_puffs
	_p_pos[i] = pos
	_p_vel[i] = vel
	_p_age[i] = 0.0
	_p_life[i] = life
	_p_size[i] = size
	_p_grow[i] = grow
	_p_col[i] = col
	_p_misc[i] = Vector3(_rng.randf(), heat, _rng.randf() * TAU)
	_puff_mm.set_instance_color(i, col)

## A burst of dust rolling out from `pos` over `radius` metres.
func dust(pos: Vector3, radius: float, count: int, rise: float = 1.0, col: Color = Color(-1, 0, 0), life: float = 4.0) -> void:
	var c := dust_color if col.r < 0.0 else col
	for k in count:
		var a := _rng.randf() * TAU
		var d := Vector3(cos(a), 0.0, sin(a))
		var r := radius * sqrt(_rng.randf())
		var p := pos + d * r + Vector3(0, _rng.randf_range(0.2, 1.5), 0)
		var v := d * _rng.randf_range(1.0, 5.0) * (0.4 + radius * 0.08) + Vector3(0, _rng.randf_range(0.4, 2.2) * rise, 0)
		var sz := _rng.randf_range(1.6, 3.6) * (0.6 + radius * 0.07)
		_puff(p, v, sz, sz * _rng.randf_range(0.5, 1.1), life * _rng.randf_range(0.6, 1.2), Color(c.r, c.g, c.b, c.a * _rng.randf_range(0.6, 1.0)))

## A column of dust climbing a wall: the footprint of a building coming down.
func dust_box(centre: Vector3, extent: Vector3, count: int, rise: float, col: Color = Color(-1, 0, 0)) -> void:
	var c := dust_color if col.r < 0.0 else col
	for k in count:
		var side := _rng.randi() % 4
		var u := _rng.randf_range(-0.5, 0.5)
		var p := centre
		var out := Vector3.ZERO
		match side:
			0:
				p += Vector3(extent.x * 0.5, 0, extent.z * u)
				out = Vector3.RIGHT
			1:
				p += Vector3(-extent.x * 0.5, 0, extent.z * u)
				out = Vector3.LEFT
			2:
				p += Vector3(extent.x * u, 0, extent.z * 0.5)
				out = Vector3.BACK
			_:
				p += Vector3(extent.x * u, 0, -extent.z * 0.5)
				out = Vector3.FORWARD
		p.y += _rng.randf_range(0.0, extent.y)
		var sz := _rng.randf_range(3.0, 6.5)
		_puff(p, out * _rng.randf_range(1.5, 6.0) + Vector3(0, _rng.randf_range(0.5, 3.0) * rise, 0), sz, sz * 0.9, _rng.randf_range(2.4, 4.6),
			Color(c.r, c.g, c.b, c.a * _rng.randf_range(0.7, 1.0)))

## Black smoke (and flames when fire is set) from one spot for a while: a burning wreck, a smouldering ruin.
func smoke_source(pos: Vector3, seconds: float, size: float = 2.0, fire: bool = false) -> void:
	if _sources.size() > 40:
		_sources.pop_front()
	_sources.append({"pos": pos, "left": seconds, "every": 0.22 if fire else 0.34, "t": _rng.randf() * 0.3, "size": size, "fire": fire})

func sparks(pos: Vector3, count: int, col: Color, speed: float = 9.0, spread: float = 0.6, gravity: float = 14.0) -> void:
	for k in count:
		var i := _s_next
		_s_next = (_s_next + 1) % max_sparks
		_s_pos[i] = pos + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * spread
		_s_vel[i] = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.1, 1.3), _rng.randf_range(-1, 1)).normalized() * speed * _rng.randf_range(0.3, 1.0)
		_s_age[i] = 0.0
		_s_life[i] = _rng.randf_range(0.5, 1.5)
		_s_size[i] = _rng.randf_range(0.07, 0.2)
		_s_col[i] = col
		_s_misc[i] = Vector3(_rng.randf(), 0.0, gravity)
		_spark_mm.set_instance_color(i, col)

## One soft burst of light in the air, with a real light for a moment when `light` is set.
func flash(pos: Vector3, size: float, col: Color, seconds: float = 0.25, light: float = 0.0) -> void:
	var i := _s_next
	_s_next = (_s_next + 1) % max_sparks
	_s_pos[i] = pos
	_s_vel[i] = Vector3.ZERO
	_s_age[i] = 0.0
	_s_life[i] = seconds
	_s_size[i] = size
	_s_col[i] = col
	_s_misc[i] = Vector3(_rng.randf(), 1.0, 0.0)
	_spark_mm.set_instance_color(i, col)
	if light > 0.0 and _lights.size() < 6:
		var l := OmniLight3D.new()
		l.light_color = col
		l.light_energy = light
		l.omni_range = size * 6.0
		l.shadow_enabled = false
		add_child(l)
		l.global_position = pos
		_lights.append({"light": l, "left": seconds * 1.6, "total": seconds * 1.6, "energy": light})

## A crater (kind 0) or a burn (kind 1) left on the street.
func scar(pos: Vector3, radius: float, kind: int, heat: float = 0.0) -> void:
	var mi := _scars[_scar_next]
	var idx := _scar_next
	_scar_next = (_scar_next + 1) % max_scars
	mi.visible = true
	mi.global_position = Vector3(pos.x, 0.03 + 0.002 * float(idx), pos.z)
	mi.rotation.y = _rng.randf() * TAU
	mi.scale = Vector3(radius, 1.0, radius)
	mi.set_instance_shader_parameter("kind", float(kind))
	mi.set_instance_shader_parameter("heat", heat)
	mi.set_instance_shader_parameter("seed", _rng.randf())
	mi.set_instance_shader_parameter("fade", 1.0)
	_scar_heat[idx] = heat

## A wall of dust rolling outward along the street from a footfall.
func shock_ring(pos: Vector3, radius_to: float, speed: float) -> void:
	_rings.append({"pos": Vector3(pos.x, 0.0, pos.z), "r": 1.5, "to": radius_to, "speed": speed, "t": 0.0})

# ---------------------------------------------------------------- hyper beam

## Draws the beam from `from` to `to` (world). width = radius of the plasma skin in metres.
func beam(from: Vector3, to: Vector3, width: float, intensity: float) -> void:
	var d := to - from
	var ln := d.length()
	if ln < 0.5:
		return
	_beam_on = true
	_beam.visible = true
	var z := d / ln
	var ref := Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT
	var x := ref.cross(z).normalized()
	var y := z.cross(x).normalized()
	_beam.global_transform = Transform3D(Basis(x * width, y * width, z * ln), from)
	_beam_mat.set_shader_parameter("intensity", intensity)
	_beam_mat.set_shader_parameter("beam_length", ln)
	_beam_light.visible = true
	_beam_light.global_position = to - z * 2.5 + Vector3(0, 1.5, 0)
	_beam_light.light_energy = 9.0 * intensity

func beam_off() -> void:
	if not _beam_on:
		return
	_beam_on = false
	_beam.visible = false
	_beam_light.visible = false

# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	_step_chunks(delta)
	_step_puffs(delta)
	_step_sparks(delta)
	_step_sources(delta)
	_step_rings(delta)
	for i in max_scars:
		if _scar_heat[i] > 0.0:
			_scar_heat[i] = maxf(_scar_heat[i] - delta * 0.16, 0.0)
			_scars[i].set_instance_shader_parameter("heat", _scar_heat[i])
	for k in range(_lights.size() - 1, -1, -1):
		var e: Dictionary = _lights[k]
		e["left"] = float(e["left"]) - delta
		var l: OmniLight3D = e["light"]
		if float(e["left"]) <= 0.0:
			l.queue_free()
			_lights.remove_at(k)
		else:
			l.light_energy = float(e["energy"]) * float(e["left"]) / float(e["total"])

func _step_chunks(delta: float) -> void:
	for i in max_chunks:
		var life := _c_life[i]
		if life < 0.0:
			continue
		var p := _c_pos[i]
		var v := _c_vel[i]
		var sz := _c_size[i]
		var rest_y := sz.y * 0.5
		var moving := v.length_squared() > 0.0001
		if moving:
			v.y -= 22.0 * delta
			p += v * delta
			_c_ang[i] += _c_spin[i] * delta
			if p.y <= rest_y and v.y < 0.0:
				p.y = rest_y
				if v.y < -6.0 and absf(_c_spin[i]) > 0.5:
					v = Vector3(v.x * 0.45, -v.y * 0.24, v.z * 0.45)
					_c_spin[i] *= 0.5
				else:
					v = Vector3.ZERO
					_c_spin[i] = 0.0
			_c_pos[i] = p
			_c_vel[i] = v
		else:
			life -= delta
			_c_life[i] = life
			if life < 1.0:
				p.y = rest_y - (1.0 - maxf(life, 0.0)) * (sz.y + 0.1)
				_c_pos[i] = p
			if life <= 0.0:
				_c_life[i] = -1.0
				_chunk_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0, -100, 0)))
				continue
			if life >= 1.0:
				continue
		_chunk_mm.set_instance_transform(i, Transform3D(Basis(_c_axis[i], _c_ang[i]).scaled_local(sz), p))

func _step_puffs(delta: float) -> void:
	for i in max_puffs:
		var life := _p_life[i]
		if life < 0.0:
			continue
		var age := _p_age[i] + delta
		if age >= life:
			_p_life[i] = -1.0
			_puff_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0, -100, 0)))
			continue
		_p_age[i] = age
		var v := _p_vel[i]
		v = v.lerp(Vector3(0.6, 0.35, 0.2), minf(delta * 0.9, 1.0)) # drag, then the wind carries it
		_p_vel[i] = v
		var p := _p_pos[i] + v * delta
		if p.y < 0.4:
			p.y = 0.4
		_p_pos[i] = p
		var f := age / life
		var sz := _p_size[i] + _p_grow[i] * sqrt(f) * 2.0
		var m := _p_misc[i]
		_puff_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(sz, sz, sz)), p))
		_puff_mm.set_instance_custom_data(i, Color(f, m.x, m.y, m.z))

func _step_sparks(delta: float) -> void:
	for i in max_sparks:
		var life := _s_life[i]
		if life < 0.0:
			continue
		var age := _s_age[i] + delta
		if age >= life:
			_s_life[i] = -1.0
			_spark_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0, -100, 0)))
			continue
		_s_age[i] = age
		var m := _s_misc[i]
		var v := _s_vel[i]
		v.y -= m.z * delta
		var p := _s_pos[i] + v * delta
		if p.y < 0.05 and m.y < 0.5:
			p.y = 0.05
			v = Vector3(v.x * 0.5, -v.y * 0.35, v.z * 0.5)
		_s_vel[i] = v
		_s_pos[i] = p
		var sz := _s_size[i]
		_spark_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(sz, sz, sz)), p))
		_spark_mm.set_instance_custom_data(i, Color(age / life, m.x, m.y, 0.0))

func _step_sources(delta: float) -> void:
	for k in range(_sources.size() - 1, -1, -1):
		var s: Dictionary = _sources[k]
		s["left"] = float(s["left"]) - delta
		if float(s["left"]) <= 0.0:
			_sources.remove_at(k)
			continue
		s["t"] = float(s["t"]) - delta
		if float(s["t"]) > 0.0:
			continue
		s["t"] = float(s["every"]) * _rng.randf_range(0.7, 1.3)
		var pos: Vector3 = s["pos"]
		var size: float = s["size"]
		var fire: bool = s["fire"]
		var p := pos + Vector3(_rng.randf_range(-0.4, 0.4), 0.3, _rng.randf_range(-0.4, 0.4)) * size
		var drift := Vector3(_rng.randf_range(-0.3, 0.6), _rng.randf_range(2.2, 4.2), _rng.randf_range(-0.3, 0.4))
		if not fire:
			_puff(p, drift, size * _rng.randf_range(0.7, 1.1), size * 1.5, _rng.randf_range(3.5, 6.0), smoke_color)
			continue
		# a fire: short upright tongues that lick up from the wreck, and the smoke rolling off above them
		for n in flames_per_tick:
			var root := pos + Vector3(_rng.randf_range(-0.55, 0.55), 0.0, _rng.randf_range(-0.55, 0.55)) * size
			_puff(root, Vector3(_rng.randf_range(-0.2, 0.4), _rng.randf_range(0.7, 1.6), _rng.randf_range(-0.2, 0.3)), size * _rng.randf_range(0.5, 1.0) * flame_size,
				size * 0.1, _rng.randf_range(0.6, 1.1), Color(1, 1, 1, 1), 1.0)
		s["smoke"] = not bool(s.get("smoke", false))
		if bool(s["smoke"]):
			_puff(p + Vector3(0, size * 1.3, 0), drift, size * _rng.randf_range(0.6, 1.0), size * 1.4, _rng.randf_range(3.5, 6.0), smoke_color)
		if _rng.randf() < 0.5:
			sparks(p + Vector3(0, size * 0.6, 0), 1, Color(1.0, 0.5, 0.15), 3.5, 0.3, -1.5)

func _step_rings(delta: float) -> void:
	for k in range(_rings.size() - 1, -1, -1):
		var r: Dictionary = _rings[k]
		var rad: float = float(r["r"]) + float(r["speed"]) * delta
		r["r"] = rad
		r["t"] = float(r["t"]) - delta
		if rad >= float(r["to"]):
			_rings.remove_at(k)
			continue
		if float(r["t"]) <= 0.0:
			r["t"] = 0.05
			var pos: Vector3 = r["pos"]
			var fade := 1.0 - rad / float(r["to"])
			var n := 5 + int(rad * 0.25)
			for j in n:
				var a := _rng.randf() * TAU
				var d := Vector3(cos(a), 0.0, sin(a))
				_puff(pos + d * rad + Vector3(0, 0.5, 0), d * float(r["speed"]) * 0.55 + Vector3(0, 1.2, 0), 1.5 + fade, 1.6, 1.1,
					Color(dust_color.r, dust_color.g, dust_color.b, dust_color.a * (0.35 + 0.65 * fade)))
