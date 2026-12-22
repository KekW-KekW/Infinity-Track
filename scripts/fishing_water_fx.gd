extends Node3D
## Water effects of the Fishing Car: ripple rings, droplet bursts, foam columns and geysers on the flooded hangar floor.
## One instance is shared by the car (footsteps, bobber, wildlife) and by the Techno-Angler (dives, breaches, shock rings).

const SH := "res://assets/fishing_car/shaders/"
const CYAN := Color(0.3, 0.95, 1.0)

## Height of the water surface in this node's space.
var surface_y: float = 0.0
var _ring_shader: Shader
var _drop_mesh: BoxMesh
var _foam_mesh: QuadMesh
var _soft: GradientTexture2D

func _ready() -> void:
	_ring_shader = load(SH + "water_ring.gdshader")
	_drop_mesh = BoxMesh.new()
	_drop_mesh.size = Vector3(0.035, 0.11, 0.035)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.vertex_color_use_as_albedo = true
	dm.albedo_color = Color(0.75, 0.95, 1.0)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_drop_mesh.material = dm
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	_soft = GradientTexture2D.new()
	_soft.gradient = g
	_soft.fill = GradientTexture2D.FILL_RADIAL
	_soft.fill_from = Vector2(0.5, 0.5)
	_soft.fill_to = Vector2(0.5, 0.0)
	_soft.width = 64
	_soft.height = 64
	_foam_mesh = QuadMesh.new()
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.vertex_color_use_as_albedo = true
	fm.albedo_texture = _soft
	fm.albedo_color = Color(0.85, 0.95, 1.0, 0.55)
	_foam_mesh.material = fm

func _at(p: Vector3) -> Vector3:
	return Vector3(p.x, surface_y + 0.02, p.z)

## A ring mesh on the water. Returns [MeshInstance3D, ShaderMaterial]; the caller drives "progress" (0..1) and frees it,
## or uses ring() below for a fire-and-forget ripple. The visible radius at progress p is radius * (0.087 + 0.913 * p).
func make_ring(at: Vector3, radius: float, col: Color = CYAN, energy: float = 1.6, thickness: float = 0.12) -> Array:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE * (radius / 0.92) * 2.0
	mi.mesh = pm
	var m := ShaderMaterial.new()
	m.shader = _ring_shader
	m.set_shader_parameter("tint", col)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("thickness", thickness)
	m.set_shader_parameter("progress", 0.0)
	m.render_priority = 3
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = to_global(_at(to_local(at)))
	return [mi, m]

## One expanding ripple that fades by itself.
func ring(at: Vector3, radius: float, dur: float, col: Color = CYAN, energy: float = 1.4, thickness: float = 0.14) -> void:
	var r := make_ring(at, radius, col, energy, thickness)
	var mi: MeshInstance3D = r[0]
	var m: ShaderMaterial = r[1]
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("progress", v), 0.0, 1.0, maxf(dur, 0.05)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(mi.queue_free)

## Droplets kicked up from the surface.
func droplets(at: Vector3, count: int, speed: float, col: Color = Color(0.75, 0.95, 1.0), spread: float = 55.0) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = maxi(count, 1)
	p.lifetime = 0.35 + speed * 0.07
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -12.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.5
	p.mesh = _drop_mesh
	p.color = col
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = to_global(_at(to_local(at)))
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.4).timeout.connect(p.queue_free)

## A footstep-sized splash: ripple ring plus a few droplets. size 1 = a step, 2..3 = a roll or a landing.
func step_splash(at: Vector3, size: float, col: Color = CYAN) -> void:
	ring(at, 0.55 * size, 0.55 + 0.1 * size, col, 1.1, 0.16)
	droplets(at, int(5.0 * size), 1.4 + size * 0.6, Color(0.7, 0.95, 1.0))

## A column of foam and spray (the bite geyser, a breach, a fissure geyser).
func column(at: Vector3, radius: float, height: float, dur: float = 0.9, col: Color = Color(0.85, 0.96, 1.0)) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.75
	p.amount = int(clampf(30.0 * radius, 16.0, 120.0))
	p.lifetime = dur
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius * 0.6
	p.direction = Vector3.UP
	p.spread = 16.0
	p.initial_velocity_min = height * 1.4
	p.initial_velocity_max = height * 2.6
	p.gravity = Vector3(0, -height * 4.5, 0)
	p.scale_amount_min = radius * 0.7
	p.scale_amount_max = radius * 1.6
	p.mesh = _foam_mesh
	p.color = col
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.9))
	ramp.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = to_global(_at(to_local(at)))
	p.emitting = true
	get_tree().create_timer(dur + 0.5).timeout.connect(p.queue_free)
	droplets(at, int(18.0 * radius), height * 2.2, Color(0.75, 0.95, 1.0), 28.0)
	ring(at, radius * 2.4, 1.0, CYAN, 1.3, 0.12)
	ring(at, radius * 4.0, 1.6, Color(0.6, 0.85, 1.0), 0.7, 0.08)

## A circle of spray columns (the foam wall of a breach).
func foam_wall(at: Vector3, radius: float, height: float) -> void:
	var n := int(clampf(radius * 3.0, 8.0, 18.0))
	for i in n:
		var a := TAU * float(i) / n
		column(at + Vector3(cos(a) * radius, 0.0, sin(a) * radius), 0.55, height * randf_range(0.6, 1.0), 0.8)
	column(at, radius * 0.6, height * 1.3, 1.0)

## Slow bubbling at a spot for `dur` seconds (a fissure about to blow). Returns the emitter so the caller can move it.
func bubbling(at: Vector3, radius: float, dur: float, col: Color = Color(0.6, 0.95, 1.0)) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = int(clampf(14.0 * radius, 8.0, 60.0))
	p.lifetime = 0.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.8
	p.gravity = Vector3(0, -5.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	p.mesh = _drop_mesh
	p.color = col
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = to_global(_at(to_local(at)))
	if dur > 0.0:
		get_tree().create_timer(dur).timeout.connect(func() -> void:
			if is_instance_valid(p):
				p.emitting = false
				get_tree().create_timer(1.0).timeout.connect(p.queue_free))
	return p
