extends RefCounted
## Graphics Pass for the Black Knight Hall (knight_car_1). Visual only. knight_car_1.gd calls GPKnight.apply(self) once in _ready,
## after the hall, boss and peasants exist and BEFORE the cinematics node is created, so the extra window glows join hall.flicker and
## the intro's "dark hall, candles light one by one" still drives every light of the room.
## Adds: ACES + cold-slate / warm-candle grade, stronger window light shafts, stained-glass floor glows, noise-displaced snow drifts and
## melt puddles (water shader) under the smashed lancets, instanced stone chips in the aisles, cold snow flecks and faint embers around
## the player, PBR noise on plain hall materials, and the PBR / rim / emissive look for the Black Knight and the praying peasants.

const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const GX := preload("res://scripts/graphics_kit/gp_extras.gd")

const OUT_X := 14.0
## [side (+1 east, -1 west), z, broken amount] of the eleven lancets, from knight_cathedral._aisles (positions only, nothing is moved).
const WINDOWS := [
	[1.0, 12.0, 0.82], [1.0, 4.0, 0.18], [1.0, -4.0, 0.62], [1.0, -12.0, 0.08], [1.0, -19.0, 0.45],
	[-1.0, 12.0, 0.3], [-1.0, 4.0, 0.78], [-1.0, -4.0, 0.12], [-1.0, -12.0, 0.55], [-1.0, -19.0, 0.2],
]
const GLASS := [Color(0.55, 0.35, 1.0), Color(0.3, 0.5, 1.0), Color(0.95, 0.3, 0.32), Color(1.0, 0.76, 0.3), Color(0.35, 0.85, 0.75)]

static func apply(car: Node3D) -> void:
	var c := GKit.cfg(car)
	if not GKit.enabled(c):
		return
	var cath: Object = car.get("hall")
	if cath == null:
		return
	var hall: Node3D = cath.get("hall")
	if hall == null:
		return
	var we := car.get_node_or_null("HallEnvironment") as WorldEnvironment
	# 1. colour grade, ACES, bloom cap, SSAO (the hall has no sun: lamps and window spots carry the light)
	GKit.apply_world(car, c, we.environment if we != null else null, null, {
		"brightness": 1.1, "contrast": 1.05, "saturation": 0.92,
		"shadow": Color(0.94, 0.96, 1.05), "high": Color(1.06, 1.02, 0.94),
		"fog_mul": 1.1, "glow_cap": 5.0,
	})
	# ACES reads darker than the hall's old filmic curve; lift it back so the hall stays as readable as before
	if we != null and we.environment != null:
		we.environment.tonemap_exposure *= 1.32
	# 2. light shafts: the blizzard window spots push more light into the volumetric fog
	var god := clampf(float(c["god_ray_strength"]), 0.0, 1.5)
	for sp in hall.find_children("*", "SpotLight3D", false, false):
		if not sp.has_meta("gp_god"):
			sp.set_meta("gp_god", true)
			(sp as SpotLight3D).light_volumetric_fog_energy *= lerpf(1.0, 1.35, god)
	# 3. PBR noise on plain hall materials (textured ones keep their textures; only missing normal / roughness / AO are added)
	GKit.dress_meshes(car, c, hall, PackedStringArray(["Blizzard"]), 36)
	# 4. stained glass lights the floor (these join hall.flicker, so the intro darkness and candle snuffing scale them too)
	_window_glows(car, c, cath, hall)
	# 5. particles around the player
	var player := car.get("player") as Node3D
	if player != null:
		GKit.ambient_particles(player, c, {
			"name": "GPSnowFlecks", "amount": 90, "extents": Vector3(9, 3, 9), "size": 0.05, "lifetime": 9.0,
			"color": Color(0.86, 0.9, 1.0, 0.16), "additive": false, "velocity": Vector3(0.16, -0.03, 0.04), "turbulence": 0.5, "range": 40.0,
		})
		GKit.ambient_particles(player, c, {
			"name": "GPEmbers", "amount": 34, "extents": Vector3(7, 3, 7), "size": 0.03, "lifetime": 8.0,
			"color": Color(1.0, 0.62, 0.25, 0.26), "additive": true, "velocity": Vector3(0.02, 0.07, 0.0), "turbulence": 0.7, "range": 30.0,
		})
	GKit.cap_shadowed_lights(c, hall)
	_late(car, c, cath, hall)

static func _window_glows(car: Node3D, c: Dictionary, cath: Object, hall: Node3D) -> void:
	var flick: Array = cath.get("flicker")
	var i := 0
	for w: Array in WINDOWS:
		var side: float = w[0]
		var z: float = w[1]
		var broken: float = w[2]
		var col: Color = GLASS[i % GLASS.size()] if broken < 0.35 else Color(0.74, 0.8, 1.0)
		var energy := 1.1 if broken < 0.35 else 0.7
		var l := GKit.fake_glow(hall, c, Vector3(side * (OUT_X - 2.6), 1.1, z), col, energy, 5.5)
		if l != null:
			flick.append([l, l.light_energy, float(i) * 3.7])
		i += 1

## After two physics frames the floor colliders exist, so detail can be dropped exactly on the floor.
static func _late(car: Node3D, c: Dictionary, cath: Object, hall: Node3D) -> void:
	await car.get_tree().physics_frame
	await car.get_tree().physics_frame
	if not is_instance_valid(car) or not car.is_inside_tree():
		return
	var space := car.get_viewport().world_3d.direct_space_state
	var ds := GX.getf(car, "displace_strength", 0.35)
	var octaves := int(GX.getf(car, "displace_octaves", 4.0))
	var seed_base := int(GX.getf(car, "procedural_seed", 1337.0))
	var snow_mat := GX.pbr_surface(car, c, "stone", Color(0.6, 0.64, 0.74), 0.7, {"bump": 0.6, "rvar": 0.3})
	snow_mat.rim_enabled = true
	snow_mat.rim = 0.15
	snow_mat.rim_tint = 0.6
	var wet := {"deep": Color(0.03, 0.04, 0.07), "shallow": Color(0.16, 0.19, 0.27), "foam": Color(0.85, 0.9, 1.0),
		"sky": Color(0.35, 0.4, 0.6), "foam_amount": 0.18, "refraction": 0.25, "flow": 0.02, "ripple": 0.5, "opacity": 0.9}
	var n := 0
	for w: Array in WINDOWS:
		var side: float = w[0]
		var z: float = w[1]
		if float(w[2]) < 0.35:
			continue
		n += 1
		# noise-displaced snow drift (decorative, at most ~9 cm), a melt puddle in front of it
		var dp := GKit.floor_point(space, hall.to_global(Vector3(side * (OUT_X - 1.9), 0.0, z)).x, hall.to_global(Vector3(side * (OUT_X - 1.9), 0.0, z)).z, 0.6, 1.5)
		if dp != Vector3.INF and float(c["procedural_detail_density"]) > 0.0:
			var drift := MeshInstance3D.new()
			drift.name = "GPDrift"
			drift.mesh = GX.drift_mesh(seed_base + n * 31, Vector2(2.6, 1.9), 0.09 + 0.25 * ds * 0.3 * float(w[2]), octaves)
			drift.material_override = snow_mat
			drift.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hall.add_child(drift)
			drift.global_position = dp
			drift.rotation.y = PI * 0.5 if side > 0.0 else -PI * 0.5
		var pp := GKit.floor_point(space, hall.to_global(Vector3(side * (OUT_X - 3.6), 0.0, z + 0.4)).x, hall.to_global(Vector3(side * (OUT_X - 3.6), 0.0, z + 0.4)).z, 0.6, 1.5)
		if pp != Vector3.INF:
			GX.puddle(hall, c, pp, 1.1 + 0.5 * float(w[2]), wet, seed_base + n * 13)
	# instanced stone chips and grit in the side aisles and chapels (never the central aisle, the dais or the exit run)
	var chip := GKit.blob_mesh(seed_base + 5, 0.1, 0.45, 0.55, 6, 8)
	var chip_mat := GX.pbr_surface(car, c, "stone", Color(0.42, 0.4, 0.44), 0.9)
	GKit.scatter(hall, c, chip, chip_mat, Rect2(-13.4, -21.0, 26.8, 40.0), 420, seed_base + 9, 0.25, 0.6, Vector2(0.35, 1.25),
		func(p: Vector3) -> bool: return absf(p.x) > 6.4 or (p.z < -16.5 and absf(p.x) > 5.4))
	_enemies(car, c)

static func _enemies(car: Node3D, c: Dictionary) -> void:
	var boss := car.get("boss") as Node3D
	if boss != null and is_instance_valid(boss):
		GKit.apply_enemy_look(boss, c, "enemy_armor", Color(0.62, 0.55, 1.0), {"kind": "embers", "color": Color(0.7, 0.45, 1.0), "amount": 0.8, "height": 2.4})
	var folk: Array = car.get("peasants")
	if folk != null:
		for p: Variant in folk:
			if p is Node3D and is_instance_valid(p):
				GKit.apply_enemy_look(p as Node3D, c, "enemy_cloth", Color(1.0, 0.76, 0.5))
