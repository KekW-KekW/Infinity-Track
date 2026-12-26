extends RefCounted
## Graphics Pass for the Lost City (lost_city_car_1). Visual only. lost_city_car_1.gd calls GPLostCity.apply(self) once, after the
## street, the zombie crowd and the Mutant exist. Adds: ACES + dusty amber / cool shadow grade, a thin volumetric haze so the low sun
## breaks into shafts between the blocks, rain puddles on the avenue (water shader, kept away from the boss arena and the phase-2 flood),
## wind-swayed dead grass and rubble scatter (MultiMesh), drifting ash and embers, glows at the fires, and the PBR / rim look for the
## zombies and the Mutant. Nothing moves, collides or changes damage; telegraph cues and the flood stay clearly readable.

const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const GX := preload("res://scripts/graphics_kit/gp_extras.gd")
const SDK := preload("res://scripts/surface_detail_kit.gd")

## Nothing decorative is placed at or beyond this z (the Mutant's arena and the lamp / flood spot start further north).
const ARENA_Z := -78.0

static func apply(car: Node3D) -> void:
	var c := GKit.cfg(car)
	if not GKit.enabled(c):
		return
	var env: Environment = null
	var sun: DirectionalLight3D = null
	for ch in car.get_children():
		if ch is WorldEnvironment and env == null:
			env = (ch as WorldEnvironment).environment
		elif ch is DirectionalLight3D and sun == null:
			sun = ch as DirectionalLight3D
	# 1. grade + ACES + soft shadows + SSAO, then thin volumetric haze for the god rays
	GKit.apply_world(car, c, env, sun, {
		"brightness": 1.0, "contrast": 1.06, "saturation": 0.94,
		"shadow": Color(0.88, 0.94, 1.08), "high": Color(1.1, 1.0, 0.84),
		"glow_cap": 5.0, "god_ray": 1.6,
	})
	if env != null and SDK.forward_plus() and int(c["graphics_quality_tier"]) >= 2 and not env.volumetric_fog_enabled:
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0045 * float(c["volumetric_fog_scale"])
		env.volumetric_fog_albedo = Color(0.9, 0.8, 0.62)
		env.volumetric_fog_emission = Color(0.0, 0.0, 0.0)
		env.volumetric_fog_anisotropy = 0.6
		env.volumetric_fog_length = 90.0
		env.volumetric_fog_detail_spread = 2.0
		env.volumetric_fog_ambient_inject = 0.0
	if sun != null and not sun.has_meta("gp_god"):
		sun.set_meta("gp_god", true)
		sun.light_volumetric_fog_energy = 1.0 + 1.2 * clampf(float(c["god_ray_strength"]), 0.0, 1.5)
	# 2. PBR noise for the plain StandardMaterial surfaces (glass, metal, rubber); the weathered shaders already carry their own detail
	var city := car.get("city") as Node3D
	if city != null:
		GKit.dress_meshes(car, c, city, PackedStringArray(), 24)
	# 3. light and particles
	_glows(car, c, city)
	var player := car.get("player") as Node3D
	if player != null:
		GKit.ambient_particles(player, c, {
			"name": "GPAsh", "amount": 150, "extents": Vector3(14, 5, 14), "size": 0.06, "lifetime": 10.0,
			"color": Color(0.82, 0.76, 0.68, 0.2), "additive": false, "velocity": Vector3(0.16, -0.22, 0.05), "turbulence": 0.7, "range": 50.0,
		})
		GKit.ambient_particles(player, c, {
			"name": "GPEmbers", "amount": 40, "extents": Vector3(12, 4, 12), "size": 0.035, "lifetime": 7.0,
			"color": Color(1.0, 0.55, 0.2, 0.3), "additive": true, "velocity": Vector3(0.05, 0.12, 0.0), "turbulence": 0.9, "range": 40.0,
		})
	if city != null:
		GKit.cap_shadowed_lights(c, city)
	_late(car, c, city)

static func _glows(car: Node3D, c: Dictionary, city: Node3D) -> void:
	var gate := car.get("gate_light") as Node3D
	if gate != null and is_instance_valid(gate):
		GKit.fake_glow(gate, c, Vector3(0, 0.6, 0), Color(1.0, 0.5, 0.2), 0.9, 6.0, 0.6)

static func _late(car: Node3D, c: Dictionary, city: Node3D) -> void:
	await car.get_tree().physics_frame
	await car.get_tree().physics_frame
	if not is_instance_valid(car) or not car.is_inside_tree():
		return
	var space := car.get_viewport().world_3d.direct_space_state
	var seed_base := int(GX.getf(car, "procedural_seed", 1337.0))
	var sc := GX.getf(car, "lost_city_scale", 1.0)
	var zmin := ARENA_Z * sc
	# rain puddles on the avenue (not on the rails down the middle, not near the arena)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_base + 77
	var wet := {"deep": Color(0.05, 0.05, 0.05), "shallow": Color(0.2, 0.18, 0.14), "foam": Color(0.8, 0.78, 0.7),
		"sky": Color(0.85, 0.7, 0.5), "foam_amount": 0.3, "refraction": 0.2, "flow": 0.012, "ripple": 0.35, "opacity": 0.86}
	var made := 0
	var tries := 0
	while made < 16 and tries < 120:
		tries += 1
		var x := rng.randf_range(-11.0, 11.0) * sc
		var z := rng.randf_range(-74.0, 6.0) * sc
		if absf(x) < 2.6 * sc or z < zmin:
			continue
		var hp := GKit.floor_point(space, car.to_global(Vector3(x, 0, z)).x, car.to_global(Vector3(x, 0, z)).z, 3.0, 6.0)
		if hp == Vector3.INF:
			continue
		GX.puddle(car, c, hp, rng.randf_range(0.8, 1.9), wet, seed_base + made * 19)
		made += 1
	# dead grass in the cracks along the pavements and rubble in the gutters, clear of rails and arena
	var grass := GKit.grass_mesh(seed_base + 2, 6, 0.38, 0.05)
	var gmat := GKit.sway_material(c, Color(0.2, 0.17, 0.08), Color(0.52, 0.45, 0.22), 0.8)
	var keep := func(p: Vector3) -> bool: return absf(p.x) > 4.0 * sc and p.z > zmin
	GKit.scatter(car, c, grass, gmat, Rect2(-22.0 * sc, zmin, 44.0 * sc, 100.0 * sc), 900, seed_base + 4, 3.0, 6.0, Vector2(0.7, 1.4), keep)
	var chip := GKit.blob_mesh(seed_base + 8, 0.1, 0.45, 0.6, 6, 8)
	var cmat := GX.pbr_surface(car, c, "stone", Color(0.5, 0.47, 0.42), 0.92)
	GKit.scatter(car, c, chip, cmat, Rect2(-22.0 * sc, zmin, 44.0 * sc, 100.0 * sc), 520, seed_base + 6, 3.0, 6.0, Vector2(0.4, 1.6), keep)
	_enemies(car, c)

static func _enemies(car: Node3D, c: Dictionary) -> void:
	var tree := car.get_tree()
	var pack: Array = car.get("_pack")
	if pack != null:
		for z: Variant in pack:
			if z is Node3D and is_instance_valid(z):
				GKit.apply_enemy_look(z as Node3D, c, "enemy_flesh", Color(1.0, 0.62, 0.32))
				await tree.process_frame
	var boss := car.get("boss") as Node3D
	if boss != null and is_instance_valid(boss):
		GKit.apply_enemy_look(boss, c, "enemy_flesh", Color(1.0, 0.5, 0.2), {"kind": "embers", "color": Color(1.0, 0.5, 0.2), "amount": 0.7, "height": 3.0})
