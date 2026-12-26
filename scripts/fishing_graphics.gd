extends RefCounted
## Fishing Car graphics pass (visual only): colour grade, god-ray moonlight, PBR on the hangar shell, wet shore stones,
## glow moss, plankton motes and the cyber look on the Techno-Angler. Called once from fishing_car_1._post_build().
## Never touches collision, AI, timing or drops. All tunables live in the car's "Graphics Pass" export group.

const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const SDK := preload("res://scripts/surface_detail_kit.gd")
const CYAN := Color(0.3, 0.95, 1.0)

static func apply(car: Node3D, hangar: RefCounted, boss: Node3D) -> void:
	var c := GKit.cfg(car)
	if not GKit.enabled(c) or hangar == null:
		return
	var env: Environment = hangar.get("env")
	var moon: DirectionalLight3D = hangar.get("moon")
	# 1. cold teal-night grade, ACES, SSAO, soft PSSM moon shadows, bloom capped so cues stay readable
	GKit.apply_world(car, c, env, moon, {"brightness": 1.03, "contrast": 1.1, "saturation": 1.12,
		"shadow": Color(0.84, 1.0, 1.1), "high": Color(1.05, 1.03, 0.97), "glow_cap": 5.0})
	_volumetric(car, c, env, moon)
	# 2. PBR noise albedo / normal / roughness / AO on every opaque lit surface of the hangar (water, mist, sky are shaders: untouched)
	GKit.dress_meshes(car, c, hangar.get("root"), PackedStringArray(["Water", "Mist", "Lily"]), 70)
	GKit.cap_shadowed_lights(c, car)
	var wr: Node3D = car.get("world_root")
	# 3. glowing moss pools on the islands (real fake-lights, pulsing slowly)
	var islands: Array = hangar.get("islands")
	for i in islands.size():
		var at: Vector3 = islands[i][0]
		GKit.fake_glow(wr, c, at + Vector3(0, 0.9, 0), CYAN, 0.4, float(islands[i][1]) * 1.8, 0.35 + 0.1 * i)
	# 4. plankton / spray motes that follow the player
	var player := car.get("player") as Node3D
	GKit.ambient_particles(player, c, {"name": "GPPlankton", "amount": 170, "extents": Vector3(9, 3, 9), "size": 0.045, "lifetime": 8.0,
		"color": Color(0.6, 0.95, 1.0, 0.42), "additive": true, "velocity": Vector3(0.04, 0.05, 0.02), "turbulence": 0.5, "range": 40.0})
	# 5. the Techno-Angler: cyber PBR, cyan rim, soft shadows, a few bubbles
	if boss != null:
		GKit.apply_enemy_look(boss, c, "enemy_cyber", CYAN, {"kind": "bubbles", "color": Color(0.6, 1.0, 1.0, 0.5), "height": 2.5})
	# 6. instanced detail needs the physics floor: wait until it exists
	await car.get_tree().physics_frame
	await car.get_tree().physics_frame
	if not is_instance_valid(car):
		return
	_scatter(car, c, hangar, wr, islands)

static func _volumetric(car: Node3D, c: Dictionary, env: Environment, moon: DirectionalLight3D) -> void:
	if env == null or not SDK.forward_plus() or int(c["graphics_quality_tier"]) < 2:
		return
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = float(car.get("volumetric_fog_density")) * float(c["volumetric_fog_scale"])
	env.volumetric_fog_albedo = Color(0.55, 0.72, 0.85)
	env.volumetric_fog_emission = Color(0.02, 0.07, 0.09)
	env.volumetric_fog_emission_energy = 0.4
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 90.0
	env.volumetric_fog_ambient_inject = 0.2
	if moon != null:
		moon.light_volumetric_fog_energy = 1.6 * float(c["god_ray_strength"])  # moon shafts through the open roof strip and ribs

static func _scatter(car: Node3D, c: Dictionary, hangar: RefCounted, wr: Node3D, islands: Array) -> void:
	var k := GKit.make_sdk(car, c)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.16, 0.2, 0.22)
	stone.roughness = 0.32  # wet shore stones
	GKit._pbr_apply(k, stone, "stone")
	var moss := StandardMaterial3D.new()
	moss.albedo_color = Color(0.05, 0.2, 0.2)
	moss.emission_enabled = true
	moss.emission = Color(0.15, 0.9, 0.95)
	moss.emission_energy_multiplier = 1.8 * float(c["foliage_density"])
	moss.roughness = 0.5
	var pebbles: Array[Mesh] = [GKit.blob_mesh(11, 0.16, 0.4, 0.55), GKit.blob_mesh(12, 0.1, 0.35, 0.6), GKit.blob_mesh(13, 0.24, 0.45, 0.5)]
	var glow_cap := GKit.blob_mesh(21, 0.07, 0.2, 0.5, 6, 8)
	var keep_dock := func(p: Vector3) -> bool: return not (absf(p.x) < 3.8 and p.z > 16.0) and p.y < 1.2
	var bank_z := 19.4
	for j in pebbles.size():
		GKit.scatter(wr, c, pebbles[j], stone, Rect2(-18.0, bank_z - 1.0, 36.0, 4.0), 150, 100 + j, 3.0, 6.0, Vector2(0.7, 1.4), keep_dock, true, 0.1)
	for i in islands.size():
		var at: Vector3 = islands[i][0]
		var r: float = islands[i][1]
		var area := Rect2(at.x - r, at.z - r, r * 2.0, r * 2.0)
		var inside := func(p: Vector3) -> bool: return Vector2(p.x - at.x, p.z - at.z).length() < r * 0.95
		for j in pebbles.size():
			GKit.scatter(wr, c, pebbles[j], stone, area, 40, 200 + i * 10 + j, 3.0, 6.0, Vector2(0.7, 1.4), inside, true, 0.1)
		GKit.scatter(wr, c, glow_cap, moss, area, 70, 300 + i, 3.0, 6.0, Vector2(0.6, 1.6), inside, false, 0.05)
