extends RefCounted
## Graphics Pass for the Undead Asylum arena (asylum_car_1, normal first visit only; the return-visit boss car is its own manifest entry).
## Visual only: environment grade + volumetric haze/god rays, shadow budget, PBR detail on untextured props, ash drifts (noise
## displaced decorative strips), weeds / moss / rock chunks (MultiMesh), dust + ember motes around the player, torch embers,
## enemy PBR / rim / SSS. Called once from asylum_car_1._post_build(); every helper obeys graphics_pass_enabled and the tier.

const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const Court := preload("res://scripts/asylum_courtyard.gd")
const Undead := preload("res://scripts/asylum_undead.gd")

static func apply(car: Node3D) -> void:
	var c := GKit.cfg(car)
	if not GKit.enabled(c):
		return
	_world(car, c)
	GKit.cap_shadowed_lights(c, car)
	var hall := car.get("hall") as Node3D
	if hall != null:
		GKit.dress_meshes(car, c, hall, PackedStringArray(["AshMotes", "Pebbles"]), 60)
	_particles(car, c)
	_enemies(car, c)
	if hall == null or not car.is_inside_tree():
		return
	var tree := car.get_tree()
	await tree.physics_frame # the floor colliders must be in the space before scatter raycasts onto them
	await tree.physics_frame
	if not is_instance_valid(car) or not car.is_inside_tree():
		return
	_drifts(car, c, hall)
	_scatter(car, c, hall)

# ---------------------------------------------------------------- world

static func _world(car: Node3D, c: Dictionary) -> void:
	var sun := car.get_node_or_null("Daylight") as DirectionalLight3D
	var env: Environment = null
	for ch in car.get_children():
		if ch is WorldEnvironment:
			env = (ch as WorldEnvironment).environment
	if env == null:
		return
	if GKit.SDK.forward_plus() and int(c["graphics_quality_tier"]) >= 2:
		# thin cold haze: the sun's shafts show between the arcades, torches and the door light get a halo; far too thin to hide a bolt lane
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.011
		env.volumetric_fog_albedo = Color(0.8, 0.82, 0.88)
		env.volumetric_fog_emission = Color(0.03, 0.032, 0.04)
		env.volumetric_fog_emission_energy = 1.0
		env.volumetric_fog_anisotropy = 0.55
		env.volumetric_fog_length = 70.0
		env.volumetric_fog_ambient_inject = 0.25
		env.volumetric_fog_sky_affect = 0.35
	GKit.apply_world(car, c, env, sun, {
		"brightness": 1.02, "contrast": 1.08, "saturation": 0.92,
		"shadow": Color(0.9, 0.95, 1.08), "high": Color(1.06, 1.01, 0.94),
		"god_ray": 2.2, "glow_cap": 8.0,
	})
	if float(car.get("glow_intensity")) > 0.0:
		env.glow_intensity = float(car.get("glow_intensity"))
		env.glow_hdr_threshold = float(car.get("glow_hdr_threshold"))

# ---------------------------------------------------------------- particles

static func _particles(car: Node3D, c: Dictionary) -> void:
	var player := car.get("player") as Node3D
	if player != null:
		var d := GKit.ambient_particles(player, c, {"name": "GPDust", "amount": 110, "extents": Vector3(10, 2.5, 10), "size": 0.05,
			"lifetime": 9.0, "color": Color(0.86, 0.88, 0.93, 0.22), "additive": false, "velocity": Vector3(0.07, -0.012, 0.02),
			"turbulence": 0.35, "range": 50.0})
		if d != null:
			d.position.y = 2.0
		var e := GKit.ambient_particles(player, c, {"name": "GPEmberDrift", "amount": 36, "extents": Vector3(9, 3.0, 9), "size": 0.04,
			"lifetime": 7.0, "color": Color(1.0, 0.55, 0.22, 0.75), "additive": true, "velocity": Vector3(0.03, 0.14, 0.0),
			"turbulence": 0.5, "range": 45.0})
		if e != null:
			e.position.y = 1.6
	var court = car.get("court")
	if court == null or int(c["graphics_quality_tier"]) < 2 or float(c["enemy_particle_amount"]) <= 0.0:
		return
	var n := 0
	for f in court.flames:
		if not is_instance_valid(f) or f.get_parent() == null or n >= 24:
			continue
		var p := GKit._accent_particles("embers", Color(1.0, 0.62, 0.26, 1.0), 8, 0.0)
		p.name = "GPTorchEmbers"
		f.get_parent().add_child(p)
		p.position = f.position + Vector3(0.0, 0.2, 0.0)
		n += 1

# ---------------------------------------------------------------- enemies

static func _enemies(car: Node3D, c: Dictionary) -> void:
	var list = car.get("enemies")
	if list == null:
		return
	for e in list:
		if not is_instance_valid(e) or not (e is Node3D):
			continue
		match e.get("kind"):
			Undead.Kind.HOLLOW:
				GKit.apply_enemy_look(e, c, "enemy_flesh", Color(0.55, 0.7, 0.85), {"kind": "spores", "color": Color(0.8, 0.84, 0.88, 0.5), "height": 1.1, "amount": 0.6})
			Undead.Kind.KNIGHT:
				GKit.apply_enemy_look(e, c, "enemy_armor", Color(1.0, 0.58, 0.3), {"kind": "embers", "color": Color(1.0, 0.5, 0.2, 0.8), "height": 1.4, "amount": 0.8})
			Undead.Kind.CROSSBOW:
				GKit.apply_enemy_look(e, c, "enemy_cloth", Color(0.5, 0.7, 1.0))

# ---------------------------------------------------------------- ground detail

## Drifts of ash and grit piled along both arcade feet: a subdivided strip pushed up by multi-octave noise (decorative, a few cm
## tall at most: the real floor stays flat).
static func _drifts(car: Node3D, c: Dictionary, hall: Node3D) -> void:
	var k := GKit.make_sdk(car, c)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.46, 0.45, 0.44)
	mat.roughness = 1.0
	GKit._pbr_apply(k, mat, "mud", {"freq": 0.12})
	var h := clampf(0.3 * float(car.get("displace_strength")), 0.0, 0.12)
	for side in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		mi.name = "GPAshDrift"
		mi.mesh = _drift_mesh(float(side), -10.5, 18.0, 1.5, h, int(c["procedural_seed"]) + (3 if side > 0.0 else 0), int(c["graphics_quality_tier"]))
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hall.add_child(mi)

static func _drift_mesh(side: float, z0: float, z1: float, width: float, height: float, seed_: int, tier: int) -> ArrayMesh:
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = 0.4
	n.fractal_octaves = 4
	var nu := 6
	var nv := int((z1 - z0) / (0.35 if tier >= 2 else 0.7))
	var wall_x := Court.CX - 0.05
	var g: Array = []
	for j in nv + 1:
		var t := float(j) / float(nv)
		var z := lerpf(z0, z1, t)
		var taper := smoothstep(0.0, 0.12, t) * smoothstep(1.0, 0.88, t)
		var row: Array = []
		for i in nu + 1:
			var u := float(i) / float(nu)
			var x := side * (wall_x - u * width)
			var hh := height * pow(1.0 - u, 1.6) * (0.3 + 0.7 * (n.get_noise_2d(x, z) * 0.5 + 0.5)) * taper
			row.append(Vector3(x, 0.012 + hh, z))
		g.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nv:
		for i in nu:
			var a: Vector3 = g[j][i]
			var b: Vector3 = g[j][i + 1]
			var cc: Vector3 = g[j + 1][i]
			var d: Vector3 = g[j + 1][i + 1]
			_tri(st, a, b, cc)
			_tri(st, b, d, cc)
	st.generate_normals()
	return st.commit()

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	if (b - a).cross(c - a).y > 0.0: # keep the front face (clockwise seen from above) pointing up
		var t := b
		b = c
		c = t
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

## Dead weeds, moss patches and broken stone chunks in the cracks (MultiMesh, noise-masked clumps, kept off the entry landing).
static func _scatter(car: Node3D, c: Dictionary, hall: Node3D) -> void:
	var seed_ := int(c["procedural_seed"])
	var mask := FastNoiseLite.new()
	mask.seed = seed_ + 7
	mask.frequency = 0.22
	mask.fractal_octaves = 3
	var area := Rect2(-9.3, -11.2, 18.6, 30.0)
	var k := GKit.make_sdk(car, c)
	var weeds_ok := func(p: Vector3) -> bool: return mask.get_noise_2d(p.x, p.z) > 0.08 and p.z < 18.0 and p.y < 0.6
	GKit.scatter(hall, c, GKit.grass_mesh(seed_, 7, 0.42, 0.05),
		GKit.sway_material(c, Color(0.14, 0.15, 0.09), Color(0.5, 0.47, 0.28), 0.8), area, 1100, seed_ + 1, 3.0, 6.0, Vector2(0.6, 1.4), weeds_ok)
	var moss_mat := StandardMaterial3D.new()
	moss_mat.albedo_color = Color(0.13, 0.19, 0.08)
	moss_mat.roughness = 1.0
	GKit._pbr_apply(k, moss_mat, "foliage")
	var moss_ok := func(p: Vector3) -> bool: return mask.get_noise_2d(p.x + 40.0, p.z) > 0.18 and p.z < 18.0 and p.y < 0.4
	GKit.scatter(hall, c, GKit.blob_mesh(seed_ + 2, 0.32, 0.3, 0.12, 6, 9), moss_mat, area, 90, seed_ + 3, 3.0, 6.0, Vector2(0.6, 1.5), moss_ok)
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.5, 0.49, 0.47)
	GKit._pbr_apply(k, rock_mat, "stone")
	var rock_ok := func(p: Vector3) -> bool: return p.z < 18.0 and p.y < 0.6
	GKit.scatter(hall, c, GKit.blob_mesh(seed_ + 4, 0.16, 0.45, 0.6), rock_mat, area, 140, seed_ + 5, 3.0, 6.0, Vector2(0.4, 1.7), rock_ok, true)
