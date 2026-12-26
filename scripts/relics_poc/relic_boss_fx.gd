extends RefCounted
## Extra code-built effects and models for the 45 boss totems of the relics_poc proof of concept (relics_poc_boss.gd).
## Same rules as relic_fx.gd: everything is built in code, nothing here touches the live game.

const RelicFx := preload("res://scripts/relics_poc/relic_fx.gd")

static var _shaders: Dictionary = {}

static func _shader(key: String, code: String) -> Shader:
	if not _shaders.has(key):
		var s := Shader.new()
		s.code = code
		_shaders[key] = s
	return _shaders[key] as Shader

static func _fade_free(node: Node, mat: ShaderMaterial, time: float, param: String = "fade") -> void:
	var tw := node.create_tween()
	var fade_fn := func(v: float) -> void:
		mat.set_shader_parameter(param, v)
	tw.tween_method(fade_fn, 1.0, 0.0, time)
	tw.tween_callback(node.queue_free)

# ---------------------------------------------------------------- lightning / arcs

## Jagged electric arc between two points that flickers and fades (Saw-Tooth Gear, Arc Pylon, Thruster Coil).
static func lightning(host: Node, a: Vector3, b: Vector3, col: Color, time: float = 0.22, width: float = 0.07) -> void:
	if host == null or not host.is_inside_tree():
		return
	var mat := RelicFx.ribbon_material(Color(0.92, 1.0, 1.0), col, 3.0)
	var rib := RelicFx.ribbon_new(host, mat)
	var seg := maxi(int(a.distance_to(b) / 0.45), 4)
	var pts := PackedVector3Array()
	var side := (b - a).cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	for i in seg + 1:
		var k := float(i) / float(seg)
		var p := a.lerp(b, k)
		if i > 0 and i < seg:
			p += side * randf_range(-0.28, 0.28) + Vector3.UP * randf_range(-0.22, 0.22)
		pts.append(p)
	RelicFx.ribbon_set(rib, pts, width)
	RelicFx.flash_light(host, b, col, 3.0, 4.0, time)
	_fade_free(rib, mat, time)

## Points of a flat arc in front of `origin` (chest height), `radius` out, `half_deg` to each side of `facing`.
static func arc_points(origin: Vector3, facing: Vector3, radius: float, half_deg: float, steps: int = 18) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var f := Vector3(facing.x, 0.0, facing.z).normalized()
	for i in steps + 1:
		var a := deg_to_rad(lerpf(-half_deg, half_deg, float(i) / float(steps)))
		pts.append(origin + f.rotated(Vector3.UP, a) * radius)
	return pts

## A glowing arc that sweeps from radius r0 out to r1 and fades (Glacial Halberd wave, Cutlass trail when r0 == r1).
static func arc_wave(host: Node, origin: Vector3, facing: Vector3, r0: float, r1: float, half_deg: float, col: Color, time: float, width: float = 0.3) -> void:
	if host == null or not host.is_inside_tree():
		return
	var mat := RelicFx.ribbon_material(Color(1.0, 1.0, 1.0), col, 5.0)
	var rib := RelicFx.ribbon_new(host, mat)
	var step_fn := func(v: float) -> void:
		RelicFx.ribbon_set(rib, arc_points(origin, facing, lerpf(r0, r1, v), half_deg), width)
		mat.set_shader_parameter("fade", clampf((1.0 - v) * 2.2, 0.0, 1.0))
	step_fn.call(0.0)
	var tw := rib.create_tween()
	tw.tween_method(step_fn, 0.0, 1.0, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(rib.queue_free)

# ---------------------------------------------------------------- ground effects

## Ring of crystal spikes that erupts from the floor, holds for `hold` seconds and sinks back
## (Cryo-Spire Spine, Crystal-Claw detonation, Throne Rune freeze, stone tremor with rock = true).
static func spike_burst(host: Node, pos: Vector3, radius: float, col: Color, count: int = 11, height: float = 1.1, hold: float = 0.45, rock: bool = false) -> Node3D:
	var root := Node3D.new()
	if host == null or not host.is_inside_tree():
		return root
	var mat := StandardMaterial3D.new()
	if rock:
		mat.albedo_color = Color(0.3, 0.31, 0.33)
		mat.roughness = 0.9
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 0.35
	else:
		mat.albedo_color = Color(col.r * 0.8 + 0.2, col.g * 0.8 + 0.2, col.b * 0.8 + 0.2, 0.84)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.08
		mat.metallic = 0.25
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 1.3
	RelicFx._mi(root, RelicFx._torus(radius, 0.03), RelicFx.glow_mat(col, 2.0, 0.9, true), Vector3(0.0, 0.03, 0.0))
	for ring in 2:
		var n := count if ring == 0 else maxi(count / 2, 3)
		var rr := radius * (1.0 if ring == 0 else 0.55)
		for i in n:
			var a := TAU * (float(i) + 0.5 * float(ring)) / float(n) + randf_range(-0.12, 0.12)
			var h := height * randf_range(0.55, 1.0) * (1.0 if ring == 0 else 0.7)
			var shard := RelicFx._mi(root, RelicFx._cyl(h * 0.16, h, 0.0, 5 if not rock else 4), mat, Vector3(cos(a) * rr, h * 0.5, sin(a) * rr))
			shard.rotation = Vector3(sin(a) * 0.42, a, -cos(a) * 0.42) # lean outward
			var chip := RelicFx._mi(root, RelicFx._cyl(h * 0.09, h * 0.45, 0.0, 4), mat, Vector3(cos(a + 0.3) * rr * 0.9, h * 0.22, sin(a + 0.3) * rr * 0.9))
			chip.rotation = Vector3(sin(a) * 0.7, a * 1.7, -cos(a) * 0.7)
	host.add_child(root)
	root.global_position = pos
	root.scale = Vector3(1.0, 0.03, 1.0)
	var tw := root.create_tween()
	tw.tween_property(root, "scale", Vector3.ONE, 0.13).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(hold, 0.05))
	tw.tween_property(root, "scale", Vector3(1.0, 0.02, 1.0), 0.3)
	tw.tween_callback(root.queue_free)
	return root

## Patch of superheated rail embers on the floor (Furnace Boiler Valve trail). Frees itself after `life` seconds.
static func ember_patch(host: Node, pos: Vector3, radius: float, life: float) -> Node3D:
	var root := Node3D.new()
	if host == null or not host.is_inside_tree():
		return root
	var mat := ShaderMaterial.new()
	mat.shader = _shader("ember", """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float fade = 1.0;
uniform float seed = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float coals = noise(p * 5.0 + seed) * 0.6 + noise(p * 13.0 - seed + TIME * 0.6) * 0.4;
	float cracks = smoothstep(0.42, 0.62, coals);
	float body = (1.0 - smoothstep(0.35, 1.0, d + (coals - 0.5) * 0.35));
	float pulse = 0.75 + 0.25 * sin(TIME * 7.0 + seed * 9.0);
	vec3 col = mix(vec3(0.9, 0.12, 0.02), vec3(1.0, 0.75, 0.25), cracks) * (0.35 + cracks * 1.1) * pulse;
	ALBEDO = col;
	ALPHA = body * fade * (0.35 + cracks * 0.65);
}
""")
	mat.set_shader_parameter("seed", randf() * 20.0)
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.4, radius * 2.4)
	RelicFx._mi(root, pm, mat)
	var p := CPUParticles3D.new()
	p.amount = 10
	p.lifetime = 0.7
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius * 0.7
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.8
	p.gravity = Vector3(0.0, 1.2, 0.0)
	p.color_ramp = RelicFx._ramp(Color(1.0, 0.95, 0.6, 0.9), Color(1.0, 0.45, 0.1, 0.7), Color(0.8, 0.1, 0.0, 0.0))
	p.mesh = RelicFx.particle_quad(0.05, true)
	root.add_child(p)
	host.add_child(root)
	root.global_position = pos
	root.rotation.y = randf() * TAU
	var tw := root.create_tween()
	tw.tween_interval(maxf(life - 0.6, 0.05))
	var fade_fn := func(v: float) -> void:
		mat.set_shader_parameter("fade", v)
	tw.tween_callback(func() -> void: p.emitting = false)
	tw.tween_method(fade_fn, 1.0, 0.0, 0.6)
	tw.tween_callback(root.queue_free)
	return root

## Drifting bioluminescent spore cloud (Spore Sac). Frees itself after `life` seconds.
static func poison_cloud(host: Node, pos: Vector3, radius: float, life: float, col: Color) -> Node3D:
	var root := Node3D.new()
	if host == null or not host.is_inside_tree():
		return root
	var puffs := CPUParticles3D.new()
	puffs.amount = 26
	puffs.lifetime = 1.6
	puffs.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	puffs.emission_sphere_radius = radius * 0.62
	puffs.direction = Vector3.UP
	puffs.spread = 180.0
	puffs.initial_velocity_min = 0.1
	puffs.initial_velocity_max = 0.5
	puffs.gravity = Vector3(0.0, 0.25, 0.0)
	puffs.scale_amount_min = 0.7
	puffs.scale_amount_max = 1.4
	puffs.color_ramp = RelicFx._ramp(Color(col.r, col.g, col.b, 0.0), Color(col.r * 0.7, col.g * 0.9, col.b * 0.6, 0.2), Color(col.r * 0.3, col.g * 0.5, col.b * 0.2, 0.0))
	puffs.mesh = RelicFx.particle_quad(radius * 0.9, false)
	puffs.position.y = 0.9
	root.add_child(puffs)
	var spores := CPUParticles3D.new()
	spores.amount = 34
	spores.lifetime = 1.2
	spores.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	spores.emission_sphere_radius = radius * 0.8
	spores.spread = 180.0
	spores.initial_velocity_min = 0.2
	spores.initial_velocity_max = 0.9
	spores.gravity = Vector3(0.0, 0.5, 0.0)
	spores.color_ramp = RelicFx._ramp(Color(0.9, 1.0, 0.7, 0.95), Color(col.r, col.g, col.b, 0.8), Color(col.r, col.g, col.b, 0.0))
	spores.mesh = RelicFx.particle_quad(0.06, true)
	spores.position.y = 0.9
	root.add_child(spores)
	RelicFx._mi(root, RelicFx._torus(radius, 0.025), RelicFx.glow_mat(col, 1.6, 0.7, true), Vector3(0.0, 0.04, 0.0))
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 1.4
	l.omni_range = radius * 1.8
	l.position.y = 1.0
	root.add_child(l)
	host.add_child(root)
	root.global_position = pos
	var tw := root.create_tween()
	tw.tween_interval(maxf(life - 0.3, 0.05))
	var stop_fn := func() -> void:
		puffs.emitting = false
		spores.emitting = false
	tw.tween_callback(stop_fn)
	tw.tween_property(l, "light_energy", 0.0, 0.8)
	tw.tween_interval(1.0)
	tw.tween_callback(root.queue_free)
	return root

# ---------------------------------------------------------------- models

## Reactor Arc Pylon: small plasma drone (containment core, two gyro rings, emitter fins, antenna).
static func arc_drone(col: Color) -> Node3D:
	var root := Node3D.new()
	var steel := RelicFx.metal_mat(Color(0.2, 0.23, 0.27), 0.32, 0.9)
	RelicFx._mi(root, _sphere(0.085), RelicFx.glow_mat(Color(0.85, 1.0, 1.0), 2.2))
	var shell := RelicFx._mi(root, _sphere(0.12), RelicFx.glow_mat(col, 1.2, 0.35, true))
	shell.name = "Shell"
	for i in 2:
		var ring := RelicFx._mi(root, RelicFx._torus(0.17, 0.012), RelicFx.glow_mat(col, 2.2))
		ring.name = "Gyro%d" % i
		ring.rotation = Vector3(0.9 if i == 0 else -0.6, 0.0, 0.5 if i == 0 else 1.2)
	RelicFx._mi(root, RelicFx._cyl(0.05, 0.05, 0.075, 10), steel, Vector3(0.0, 0.14, 0.0))
	RelicFx._mi(root, RelicFx._cyl(0.075, 0.05, 0.05, 10), steel, Vector3(0.0, -0.14, 0.0))
	RelicFx._mi(root, RelicFx._cyl(0.008, 0.14, -1.0, 6), steel, Vector3(0.0, 0.24, 0.0))
	RelicFx._mi(root, _sphere(0.02), RelicFx.glow_mat(col, 2.5), Vector3(0.0, 0.32, 0.0))
	for i in 3:
		var a := TAU * float(i) / 3.0
		var fin := RelicFx._mi(root, RelicFx._cyl(0.012, 0.11, 0.0, 4), steel, Vector3(cos(a) * 0.09, -0.21, sin(a) * 0.09))
		fin.rotation = Vector3(PI + sin(a) * 0.5, 0.0, -cos(a) * 0.5)
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 1.2
	l.omni_range = 3.0
	root.add_child(l)
	return root

static func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 20
	m.rings = 10
	return m

## Crimson Optical Lens: weak-point reticle (ring, inner ring, four ticks). The manager turns it to the camera.
static func reticle(col: Color) -> Node3D:
	var root := Node3D.new()
	var mat := RelicFx.glow_mat(col, 2.0, 0.9, true)
	mat.no_depth_test = true
	var outer := RelicFx._mi(root, RelicFx._torus(0.3, 0.012), mat)
	outer.rotation.x = PI * 0.5
	var inner := RelicFx._mi(root, RelicFx._torus(0.1, 0.01), mat)
	inner.rotation.x = PI * 0.5
	for i in 4:
		var a := TAU * float(i) / 4.0
		var tick := RelicFx._mi(root, RelicFx._cyl(0.008, 0.16, -1.0, 4), mat, Vector3(cos(a) * 0.34, sin(a) * 0.34, 0.0))
		tick.rotation.z = a - PI * 0.5
	return root

## Twin-Barrel Vent Module: miniature plasma bolt (hot core, sheath, light). Flies along its local -Z.
static func plasma_bolt(col: Color) -> Node3D:
	var root := Node3D.new()
	var core := RelicFx._mi(root, RelicFx._cyl(0.035, 0.6, 0.01, 8), RelicFx.glow_mat(Color(0.9, 1.0, 1.0), 2.4))
	core.rotation.x = -PI * 0.5
	var sheath := RelicFx._mi(root, RelicFx._cyl(0.085, 0.8, 0.0, 10), RelicFx.glow_mat(col, 1.5, 0.45, true))
	sheath.rotation.x = -PI * 0.5
	sheath.position.z = 0.1
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 2.0
	l.omni_range = 4.0
	root.add_child(l)
	return root

## Scrap-plasma slug (Multi-Barrel Scrap Trigger): jagged scrap chunk wrapped in magenta plasma.
static func scrap_slug(col: Color) -> Node3D:
	var root := Node3D.new()
	var scrap := RelicFx.metal_mat(Color(0.34, 0.3, 0.26), 0.55, 0.8, col, 0.5)
	var a := RelicFx._mi(root, RelicFx._cyl(0.06, 0.16, 0.02, 5), scrap)
	a.rotation = Vector3(0.9, 0.3, 0.4)
	var b := RelicFx._mi(root, RelicFx._cyl(0.04, 0.13, 0.05, 4), scrap, Vector3(0.03, 0.02, 0.05))
	b.rotation = Vector3(-0.6, 1.1, 0.2)
	RelicFx._mi(root, _sphere(0.13), RelicFx.glow_mat(col, 1.4, 0.4, true))
	return root

## Glacial Wind Totem: rolling snow boulder (lumpy packed snow with ice shards frozen into it).
static func snow_boulder(radius: float) -> Node3D:
	var root := Node3D.new()
	var roll := Node3D.new()
	roll.name = "Roll"
	root.add_child(roll)
	var mat := ShaderMaterial.new()
	mat.shader = _shader("snow", """shader_type spatial;
float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float noise(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
varying vec3 lp;
void vertex() {
	lp = VERTEX;
	float n = noise(VERTEX * 5.0) * 0.6 + noise(VERTEX * 11.0) * 0.4;
	VERTEX += NORMAL * (n - 0.5) * 0.14;
}
void fragment() {
	float n = noise(lp * 9.0);
	float sparkle = step(0.965, hash(floor(lp * 60.0)));
	ALBEDO = mix(vec3(0.72, 0.82, 0.92), vec3(0.97, 0.99, 1.0), n);
	ROUGHNESS = 0.85 - sparkle * 0.6;
	EMISSION = vec3(0.25, 0.4, 0.55) * (0.25 + sparkle * 2.0);
}
""")
	var sm := _sphere(radius)
	sm.radial_segments = 28
	sm.rings = 16
	RelicFx._mi(roll, sm, mat)
	var ice := StandardMaterial3D.new()
	ice.albedo_color = Color(0.7, 0.92, 1.0, 0.85)
	ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ice.roughness = 0.08
	ice.emission_enabled = true
	ice.emission = Color(0.35, 0.8, 1.0)
	ice.emission_energy_multiplier = 1.2
	for i in 7:
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized()
		var shard := RelicFx._mi(roll, RelicFx._cyl(radius * 0.13, radius * 0.6, 0.0, 5), ice, dir * radius * 0.95)
		shard.basis = RelicFx.basis_y(dir)
	var snow := CPUParticles3D.new()
	snow.amount = 22
	snow.lifetime = 0.5
	snow.local_coords = false
	snow.spread = 60.0
	snow.direction = Vector3.UP
	snow.initial_velocity_min = 0.6
	snow.initial_velocity_max = 2.2
	snow.gravity = Vector3(0.0, -5.0, 0.0)
	snow.color_ramp = RelicFx._ramp(Color(1, 1, 1, 0.9), Color(0.8, 0.92, 1.0, 0.6), Color(0.7, 0.9, 1.0, 0.0))
	snow.mesh = RelicFx.particle_quad(0.09, false)
	root.add_child(snow)
	return root

## Yeti's Permafrost Molar: frost barrier shell worn around Space Nomad (fresnel ice with drifting facets).
static func frost_shell() -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = _shader("shell", """shader_type spatial;
render_mode blend_add, cull_back, depth_draw_never, unshaded;
uniform float strength = 1.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	vec2 cell = floor(UV * vec2(18.0, 10.0) + vec2(TIME * 0.25, 0.0));
	float facet = step(0.72, hash(cell)) * (0.5 + 0.5 * sin(TIME * 3.0 + hash(cell) * 6.28));
	vec3 col = mix(vec3(0.3, 0.75, 1.0), vec3(0.9, 1.0, 1.0), fres);
	ALBEDO = col * (fres * 1.3 + facet * 0.22) * strength;
	ALPHA = clamp(fres * 0.9 + facet * 0.15, 0.0, 1.0) * strength;
}
""")
	var mi := MeshInstance3D.new()
	var sm := _sphere(1.0)
	sm.radial_segments = 32
	sm.rings = 18
	mi.mesh = sm
	mi.scale = Vector3(0.78, 1.12, 0.78)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Tricorn Bounty Compass: beacon over a hidden cache (light shaft, turning compass ring with a needle, caption).
static func cache_beacon(host: Node, pos: Vector3, col: Color) -> Node3D:
	var root := Node3D.new()
	var shaft := RelicFx._mi(root, RelicFx._cyl(0.05, 5.0, 0.16, 12), RelicFx.glow_mat(col, 1.3, 0.3, true), Vector3(0.0, 2.6, 0.0))
	shaft.name = "Shaft"
	var spin := Node3D.new()
	spin.name = "Spin"
	spin.position.y = 1.9
	root.add_child(spin)
	RelicFx._mi(spin, RelicFx._torus(0.42, 0.02), RelicFx.glow_mat(col, 2.2))
	RelicFx._mi(spin, RelicFx._torus(0.3, 0.008), RelicFx.glow_mat(col, 1.4))
	for i in 8:
		var a := TAU * float(i) / 8.0
		var tick := RelicFx._mi(spin, RelicFx._cyl(0.008, 0.09 if i % 2 == 0 else 0.05, -1.0, 4), RelicFx.glow_mat(col, 2.0), Vector3(cos(a) * 0.36, 0.0, sin(a) * 0.36))
		tick.rotation = Vector3(PI * 0.5, -a + PI * 0.5, 0.0)
	var needle_n := RelicFx._mi(spin, RelicFx._cyl(0.0, 0.3, 0.03, 4), RelicFx.glow_mat(Color(1.0, 0.25, 0.2), 2.2), Vector3(0.0, 0.0, -0.15))
	needle_n.rotation.x = -PI * 0.5
	var needle_s := RelicFx._mi(spin, RelicFx._cyl(0.0, 0.3, 0.03, 4), RelicFx.glow_mat(Color(0.9, 0.95, 1.0), 1.6), Vector3(0.0, 0.0, 0.15))
	needle_s.rotation.x = PI * 0.5
	var cap := Label3D.new()
	cap.text = "HIDDEN CACHE"
	cap.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	cap.no_depth_test = true
	cap.fixed_size = true
	cap.pixel_size = 0.0011
	cap.font_size = 24
	cap.outline_size = 9
	cap.modulate = col
	if RelicFx.font() != null:
		cap.font = RelicFx.font()
	cap.position.y = 2.6
	root.add_child(cap)
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 1.6
	l.omni_range = 4.5
	l.position.y = 1.6
	root.add_child(l)
	host.add_child(root)
	root.global_position = pos
	var tw := spin.create_tween().set_loops()
	tw.tween_property(spin, "rotation:y", TAU, 4.0).from(0.0)
	return root
