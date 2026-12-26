extends RefCounted
## Kaiju Car graphics pass (visual only): neon-noir grade, volumetric haze that catches the searchlights and signs, neon
## pool lights on the street, wet street litter, drifting ash + spray motes, and soft shadows on IKAZURON.
## The city and the kaiju are already custom shaders, so this layer adds atmosphere and instanced street detail only.
## Fog and particles are kept thin and low-contrast so the stomp, tail and hyper-beam cues stay readable.

const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const SDK := preload("res://scripts/surface_detail_kit.gd")
const NEON := [Color(1.0, 0.25, 0.7), Color(0.2, 0.85, 1.0), Color(1.0, 0.6, 0.2)]

static func apply(car: Node3D, city: Node3D, boss: Node3D) -> void:
	var c := GKit.cfg(car)
	if not GKit.enabled(c) or city == null:
		return
	var env: Environment = city.get("env")
	var sun: DirectionalLight3D = city.get("sun")
	GKit.apply_world(car, c, env, sun, {"brightness": 1.02, "contrast": 1.1, "saturation": 1.14,
		"shadow": Color(0.88, 0.95, 1.12), "high": Color(1.08, 1.0, 1.04), "glow_cap": 6.0})
	_volumetric(car, c, env, sun)
	GKit.cap_shadowed_lights(c, car)
	var wr: Node3D = car.get("world_root")
	# neon pools on the walkways (fake lights, no shadows), alternating magenta / cyan / amber, a few pulsing
	var zs := [8.0, -10.0, -48.0, -70.0, -92.0, -112.0, -138.0, -162.0]
	for i in zs.size():
		for sx: float in [-1.0, 1.0]:
			var col: Color = NEON[(i + (1 if sx > 0.0 else 0)) % 3]
			GKit.fake_glow(wr, c, Vector3(sx * 19.0, 3.2, zs[i]), col, 1.1, 11.0, 0.25 if (i % 2) == 0 else 0.0)
	var player := car.get("player") as Node3D
	GKit.ambient_particles(player, c, {"name": "GPAsh", "amount": 220, "extents": Vector3(14, 7, 14), "size": 0.06, "lifetime": 9.0,
		"color": Color(0.75, 0.82, 1.0, 0.28), "additive": true, "velocity": Vector3(0.25, -0.12, 0.05), "turbulence": 0.9, "range": 45.0})
	GKit.ambient_particles(player, c, {"name": "GPEmbers", "amount": 60, "extents": Vector3(16, 5, 16), "size": 0.05, "lifetime": 6.0,
		"color": Color(1.0, 0.55, 0.25, 0.5), "additive": true, "velocity": Vector3(0.1, 0.3, 0.05), "turbulence": 0.6, "range": 40.0})
	if boss != null:
		GKit.apply_enemy_look(boss, c, "enemy_armor", Color(0.2, 0.55, 1.0))
	await car.get_tree().physics_frame
	await car.get_tree().physics_frame
	if is_instance_valid(car):
		_scatter(car, c, wr)

static func _volumetric(car: Node3D, c: Dictionary, env: Environment, sun: DirectionalLight3D) -> void:
	if env == null or not SDK.forward_plus() or int(c["graphics_quality_tier"]) < 2:
		return
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = float(car.get("volumetric_fog_density")) * float(c["volumetric_fog_scale"])
	env.volumetric_fog_albedo = Color(0.62, 0.68, 0.82)
	env.volumetric_fog_emission = Color(0.05, 0.03, 0.08)
	env.volumetric_fog_emission_energy = 0.35
	env.volumetric_fog_anisotropy = 0.5
	env.volumetric_fog_length = 120.0
	env.volumetric_fog_ambient_inject = 0.15
	if sun != null:
		sun.light_volumetric_fog_energy = 1.2 * float(c["god_ray_strength"])

static func _scatter(car: Node3D, c: Dictionary, wr: Node3D) -> void:
	var k := GKit.make_sdk(car, c)
	var grit := StandardMaterial3D.new()
	grit.albedo_color = Color(0.2, 0.2, 0.23)
	grit.roughness = 0.4  # wet asphalt chips
	GKit._pbr_apply(k, grit, "stone")
	var bag := StandardMaterial3D.new()
	bag.albedo_color = Color(0.03, 0.03, 0.04)
	bag.roughness = 0.2
	bag.metallic = 0.1
	var chips: Array[Mesh] = [GKit.blob_mesh(31, 0.1, 0.45, 0.5, 6, 8), GKit.blob_mesh(32, 0.18, 0.5, 0.55, 6, 8)]
	var bags := GKit.blob_mesh(41, 0.32, 0.3, 0.7, 7, 9)
	var walk := func(p: Vector3) -> bool: return absf(p.x) > 14.5 and absf(p.x) < 21.5 and p.y < 0.6
	for j in chips.size():
		GKit.scatter(wr, c, chips[j], grit, Rect2(-24.0, -170.0, 48.0, 190.0), 520, 500 + j, 3.0, 6.0, Vector2(0.6, 1.5), walk, false, 0.2)
	GKit.scatter(wr, c, bags, bag, Rect2(-24.0, -170.0, 48.0, 190.0), 70, 520, 3.0, 6.0, Vector2(0.7, 1.4), func(p: Vector3) -> bool: return absf(p.x) > 18.0 and absf(p.x) < 21.2 and p.y < 0.6, true, 0.05)
