extends RefCounted
## Graphics Pass for the two shop cars (shop_car_1 = Station Shop, armory_car_1 = Armory). VISUAL ONLY: no collision, prices,
## stock, prompts or logic. One call from the car's _ready: ShopCarGraphics.apply(self, "shop" | "armory").
## Built on graphics_kit.gd (-> surface_detail_kit.gd). Every layer checks graphics_pass_enabled / graphics_quality_tier.
## Layers: PBR dress of every surface, ACES + glow + SSAO + colour grade, volumetric fog with window / lamp light shafts
## (fake shaft cards on Mobile / Compatibility), emissive fake-glow lights, ambient dust, instanced floor scatter (straw, plaster,
## brass casings, scrap), floor-grime decals, lathe-turned props, and PBR + rim + SSS on the shopkeeper / vendor.

const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const SDK := preload("res://scripts/surface_detail_kit.gd")

const PRESETS := {
	"shop": {
		"grade": {"brightness": 1.1, "contrast": 1.08, "saturation": 0.95, "shadow": Color(0.86, 0.94, 1.1), "high": Color(1.06, 1.0, 0.9), "glow_cap": 6.0, "god_ray": 1.0},
		"fog_albedo": Color(0.95, 0.76, 0.55), "fog_density": 0.03, "fog_emission": Color(0.32, 0.18, 0.07), "fog_emission_energy": 0.25,
		"rim": Color(1.0, 0.72, 0.42), "dust": Color(1.0, 0.82, 0.55, 0.4), "glow": Color(1.0, 0.7, 0.35),
	},
	"armory": {
		"exposure": 1.35, "ambient_mul": 1.8,
		"grade": {"brightness": 1.22, "contrast": 1.06, "saturation": 1.0, "shadow": Color(0.9, 1.0, 1.12), "high": Color(1.06, 1.0, 0.92), "glow_cap": 6.0, "god_ray": 1.0},
		"fog_albedo": Color(0.6, 0.78, 0.9), "fog_density": 0.016, "fog_emission": Color(0.04, 0.12, 0.16), "fog_emission_energy": 0.3,
		"rim": Color(0.4, 0.9, 1.0), "dust": Color(0.75, 0.92, 1.0, 0.35), "glow": Color(0.3, 0.9, 1.0),
	},
}

static func apply(car: Node3D, kind: String) -> void:
	var c := GKit.cfg(car)
	if not GKit.enabled(c) or not PRESETS.has(kind):
		return
	var P: Dictionary = PRESETS[kind]
	var tier := int(c["graphics_quality_tier"])
	var root := car.get_node_or_null("ShopCarWorld" if kind == "shop" else "ArmoryCarWorld") as Node3D
	var gp := Node3D.new()
	gp.name = "GraphicsPass"
	car.add_child(gp)
	# ---- world: ACES, glow, SSAO, colour grade, volumetric fog
	var env: Environment = null
	for n in car.get_children():
		if n is WorldEnvironment:
			env = (n as WorldEnvironment).environment
	if env != null:
		if SDK.forward_plus() and tier >= 2:
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = float(P["fog_density"])
			env.volumetric_fog_albedo = P["fog_albedo"]
			env.volumetric_fog_length = 36.0
			env.volumetric_fog_anisotropy = 0.55
			env.volumetric_fog_detail_spread = 2.0
		GKit.apply_world(car, c, env, null, P["grade"])
		if GKit.enabled(c):
			env.tonemap_exposure *= float(P.get("exposure", 1.0))
			env.ambient_light_energy *= float(P.get("ambient_mul", 1.0))
		if GKit.enabled(c) and SDK.forward_plus() and env.volumetric_fog_enabled:
			env.volumetric_fog_emission = P["fog_emission"]
			env.volumetric_fog_emission_energy = float(P["fog_emission_energy"])
	# ---- surfaces
	if root != null:
		GKit.dress_meshes(car, c, root, PackedStringArray(["Player"]), 160)
	GKit.dress_meshes(car, c, car, PackedStringArray(["Player", "ShopCarWorld", "ArmoryCarWorld", "GraphicsPass", "HealthHUD"]), 80)
	# ---- light shafts (real spots in the volumetric fog, shadows on two of them) or fake cards without it
	_shafts(gp, c, kind)
	# ---- emissive: exit portal + holo bench light their surroundings
	var exit_n := car.get_node_or_null("ExitPortal")
	if exit_n != null:
		GKit.fake_glow(exit_n, c, Vector3(0.0, 2.2, 1.4), Color(0.3, 0.9, 1.0), 1.1, 6.5, 0.4)
	var station := car.get_node_or_null("AmmoStation")
	if station != null:
		GKit.fake_glow(station, c, Vector3(0.0, 1.5, 0.0), Color(0.3, 0.9, 1.0), 0.9, 4.5, 0.6)
	# ---- ambient dust around the player
	var pl := car.get_node_or_null("Player") as Node3D
	if pl != null:
		GKit.ambient_particles(pl, c, {"name": "GPDust", "amount": 170, "extents": Vector3(7.0, 2.4, 8.0), "size": 0.05, "lifetime": 9.0,
			"color": P["dust"], "velocity": Vector3(0.02, 0.012, -0.015), "turbulence": 0.25, "range": 40.0})
		if kind == "armory":
			GKit.ambient_particles(pl, c, {"name": "GPSparkMotes", "amount": 36, "extents": Vector3(6.0, 2.0, 7.0), "size": 0.03, "lifetime": 6.0,
				"color": Color(1.0, 0.62, 0.2, 0.45), "velocity": Vector3(0.0, 0.03, 0.0), "turbulence": 0.4, "range": 30.0})
	# ---- shopkeeper / vendor look
	var keeper := car.find_child("Shopkeeper" if kind == "shop" else "ArmoryVendor", true, false) as Node3D
	if keeper != null:
		var cloak := keeper.get_node_or_null("CloakAndHood") as Node3D
		for ch in keeper.get_children():
			if ch is Node3D and ch != cloak and not (ch is Light3D):
				GKit.apply_enemy_look(ch as Node3D, c, "enemy_cyber", P["rim"], {"kind": "embers" if kind == "shop" else "sparks", "color": P["glow"], "amount": 0.6, "height": 1.8})
		if cloak != null:
			GKit.apply_enemy_look(cloak, c, "enemy_cloth", P["rim"])
	# ---- procedural lathe props in the far corners (visual only)
	if root != null and tier >= 1:
		_lathe_props(root, c, kind)
	GKit.cap_shadowed_lights(c, car)
	# ---- floor scatter + grime decals need the physics floor: wait two physics frames
	await car.get_tree().physics_frame
	await car.get_tree().physics_frame
	if not is_instance_valid(car) or root == null or not car.is_inside_tree():
		return
	_scatter(root, c, kind)
	_decals(root, c, kind)

# ---------------------------------------------------------------- light shafts

static func _spot(parent: Node3D, pos: Vector3, target: Vector3, col: Color, energy: float, rng: float, angle: float, shadow: bool, vol: float) -> SpotLight3D:
	var s := SpotLight3D.new()
	s.name = "GPShaft"
	s.light_color = col
	s.light_energy = energy
	s.spot_range = rng
	s.spot_angle = angle
	s.spot_attenuation = 0.8
	s.shadow_enabled = shadow
	s.shadow_blur = 1.5
	s.light_volumetric_fog_energy = vol
	parent.add_child(s)
	var dir := (target - pos).normalized()
	var up := Vector3.FORWARD if absf(dir.y) > 0.9 else Vector3.UP
	s.look_at_from_position(pos, target, up)
	return s

static func _shafts(gp: Node3D, c: Dictionary, kind: String) -> void:
	var tier := int(c["graphics_quality_tier"])
	var vol := 1.6 * float(c["god_ray_strength"])
	var fp := SDK.forward_plus() and tier >= 2
	var spots: Array = []  # [pos, target, colour, shadow]
	if kind == "shop":
		var moon := Color(0.62, 0.76, 1.0)
		for sx: float in [-1.0, 1.0]:
			for z: float in [11.0, 4.0, -3.0, -10.5]:
				spots.append([Vector3(sx * 4.78, 3.5, z), Vector3(-sx * 1.4, 0.0, z + 0.5), moon, absf(z) < 5.0 and z > -4.0 and z < 5.0])
	else:
		for z: float in [7.0, 0.5, -6.0]:
			var warm := z < 0.0
			spots.append([Vector3(0.0, 4.5, z), Vector3(0.0, 0.0, z + 0.2), Color(1.0, 0.7, 0.3) if warm else Color(0.45, 0.92, 1.0), z > 0.0 and z < 1.0 or z > 6.0])
	if fp:
		for s: Array in spots:
			_spot(gp, s[0], s[1], s[2], 7.0 if kind == "shop" else 6.0, 12.0, 26.0 if kind == "shop" else 34.0, bool(s[3]), vol)
		return
	if tier < 1:
		return
	# fallback: additive soft cards standing in for the shafts (no volumetric fog on Mobile / Compatibility)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = GKit.soft_dot()
	mat.no_depth_test = false
	for s: Array in spots:
		var col: Color = s[2]
		mat.albedo_color = Color(col.r, col.g, col.b, 0.1 * float(c["god_ray_strength"]))
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(1.6, 4.6)
		qm.material = mat
		q.mesh = qm
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gp.add_child(q)
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		q.position = (a + b) * 0.5
		q.look_at(b + (b - a), Vector3.UP if absf((b - a).normalized().y) < 0.9 else Vector3.FORWARD)

# ---------------------------------------------------------------- lathe props

## Turned vessel: profile = Array of Vector2(radius, height); `seg` sides; slight seeded wobble so no two match.
static func lathe_mesh(profile: Array, seg: int, seed_: int, wobble: float = 0.0) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var ph := rng.randf() * TAU
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(profile.size() - 1):
		var p0: Vector2 = profile[i]
		var p1: Vector2 = profile[i + 1]
		for j in seg:
			var a0 := float(j) / seg * TAU
			var a1 := float(j + 1) / seg * TAU
			var w0 := 1.0 + wobble * sin(a0 * 3.0 + ph + p0.y * 5.0)
			var w1 := 1.0 + wobble * sin(a1 * 3.0 + ph + p0.y * 5.0)
			var w0b := 1.0 + wobble * sin(a0 * 3.0 + ph + p1.y * 5.0)
			var w1b := 1.0 + wobble * sin(a1 * 3.0 + ph + p1.y * 5.0)
			var v00 := Vector3(cos(a0) * p0.x * w0, p0.y, sin(a0) * p0.x * w0)
			var v10 := Vector3(cos(a1) * p0.x * w1, p0.y, sin(a1) * p0.x * w1)
			var v01 := Vector3(cos(a0) * p1.x * w0b, p1.y, sin(a0) * p1.x * w0b)
			var v11 := Vector3(cos(a1) * p1.x * w1b, p1.y, sin(a1) * p1.x * w1b)
			for v: Vector3 in [v00, v01, v10, v10, v01, v11]:
				st.set_uv(Vector2(float(j) / seg, v.y))
				st.add_vertex(v)
	st.generate_normals()
	return st.commit()

static func _lathe_props(root: Node3D, c: Dictionary, kind: String) -> void:
	var k := GKit.make_sdk(root, c)
	var holder := Node3D.new()
	holder.name = "GPLathe"
	root.add_child(holder)
	if kind == "shop":
		var clay := StandardMaterial3D.new()
		clay.albedo_color = Color(0.5, 0.3, 0.18)
		clay.roughness = 0.75
		k.apply_pbr_detail(clay, "dirt_track", {"rim": 0.2})
		var glaze := StandardMaterial3D.new()
		glaze.albedo_color = Color(0.16, 0.3, 0.34)
		glaze.roughness = 0.35
		k.apply_pbr_detail(glaze, "rail_painted_metal", {"chip": 0.0, "bump": 0.5})
		var urn := [Vector2(0.0, 0.0), Vector2(0.16, 0.0), Vector2(0.2, 0.06), Vector2(0.27, 0.26), Vector2(0.3, 0.42), Vector2(0.24, 0.64), Vector2(0.14, 0.78), Vector2(0.12, 0.9), Vector2(0.17, 0.96), Vector2(0.15, 0.98), Vector2(0.1, 0.94)]
		var spots := [[Vector3(-4.3, 0.0, 14.1), 1, clay], [Vector3(4.3, 0.0, 14.1), 2, glaze], [Vector3(-4.35, 0.0, -12.1), 3, glaze], [Vector3(4.35, 0.0, -12.1), 4, clay]]
		for s: Array in spots:
			var mi := MeshInstance3D.new()
			mi.mesh = lathe_mesh(urn, 18, int(s[1]), 0.04)
			mi.material_override = s[2]
			mi.position = s[0]
			mi.scale = Vector3.ONE * (0.85 + 0.12 * int(s[1]))
			holder.add_child(mi)
	else:
		var steel := StandardMaterial3D.new()
		steel.albedo_color = Color(0.2, 0.3, 0.22)
		steel.metallic = 0.7
		steel.roughness = 0.45
		k.apply_pbr_detail(steel, "rail_painted_metal", {"chip": 0.45, "bump": 1.2})
		var tank := [Vector2(0.0, 0.0), Vector2(0.12, 0.0), Vector2(0.14, 0.03), Vector2(0.14, 1.0), Vector2(0.13, 1.2), Vector2(0.09, 1.3), Vector2(0.05, 1.34), Vector2(0.05, 1.42), Vector2(0.07, 1.44), Vector2(0.07, 1.48), Vector2(0.0, 1.48)]
		var xs := [-4.45, -4.15, 4.15, 4.45]
		for i in xs.size():
			var mi := MeshInstance3D.new()
			mi.mesh = lathe_mesh(tank, 20, 10 + i, 0.0)
			mi.material_override = steel
			mi.position = Vector3(xs[i], 0.0, 14.2 if i % 2 == 0 else 13.85)
			holder.add_child(mi)

# ---------------------------------------------------------------- scatter + decals

static func _scatter(root: Node3D, c: Dictionary, kind: String) -> void:
	var k := GKit.make_sdk(root, c)
	var on_floor := func(lp: Vector3) -> bool: return lp.y < 0.2
	var strips := [Rect2(-4.75, -12.4, 1.0, 27.0), Rect2(3.75, -12.4, 1.0, 27.0)]
	if kind == "shop":
		var straw := GKit.sway_material(c, Color(0.5, 0.38, 0.17), Color(0.82, 0.66, 0.3), 0.08)
		var plaster := StandardMaterial3D.new()
		plaster.albedo_color = Color(0.55, 0.5, 0.42)
		plaster.roughness = 0.9
		k.apply_pbr_detail(plaster, "grandstand_concrete")
		var tuft := GKit.grass_mesh(7, 6, 0.26, 0.022)
		var chip := GKit.blob_mesh(11, 0.035, 0.4, 0.6, 6, 8)
		var i := 0
		for r: Rect2 in strips:
			GKit.scatter(root, c, tuft, straw, r, 90, 100 + i, 3.0, 6.0, Vector2(0.7, 1.4), on_floor)
			GKit.scatter(root, c, chip, plaster, r, 60, 200 + i, 3.0, 6.0, Vector2(0.5, 1.5), on_floor, false, 3.1)
			i += 1
		GKit.scatter(root, c, tuft, straw, Rect2(-3.0, -11.0, 6.0, 24.0), 50, 150, 3.0, 6.0, Vector2(0.6, 1.1), on_floor)
	else:
		var brass := StandardMaterial3D.new()
		brass.albedo_color = Color(0.78, 0.56, 0.2)
		brass.metallic = 0.92
		brass.roughness = 0.32
		var scrap := StandardMaterial3D.new()
		scrap.albedo_color = Color(0.22, 0.22, 0.24)
		scrap.metallic = 0.7
		scrap.roughness = 0.5
		k.apply_pbr_detail(scrap, "rail_painted_metal", {"chip": 0.4})
		var casing := CylinderMesh.new()
		casing.top_radius = 0.007
		casing.bottom_radius = 0.008
		casing.height = 0.04
		casing.radial_segments = 8
		var bolt := GKit.blob_mesh(21, 0.03, 0.45, 0.55, 6, 8)
		var whole := Rect2(-4.4, -12.4, 8.8, 26.5)
		GKit.scatter(root, c, casing, brass, whole, 110, 300, 3.0, 6.0, Vector2(0.9, 1.2), on_floor, false, 1.5)
		GKit.scatter(root, c, bolt, scrap, whole, 70, 310, 3.0, 6.0, Vector2(0.6, 1.5), on_floor, false, 3.1)

static func _decals(root: Node3D, c: Dictionary, kind: String) -> void:
	if not SDK.forward_plus() or int(c["graphics_quality_tier"]) < 2:
		return
	var n := FastNoiseLite.new()
	n.frequency = 0.03
	n.fractal_octaves = 4
	n.seed = 77
	var tex := NoiseTexture2D.new()
	tex.noise = n
	tex.width = 256
	tex.height = 256
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 0.62, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.85), Color(1, 1, 1, 1)])
	tex.color_ramp = g
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var tint := Color(0.07, 0.04, 0.02) if kind == "shop" else Color(0.04, 0.045, 0.05)
	var holder := Node3D.new()
	holder.name = "GPDecals"
	root.add_child(holder)
	for i in 9:
		var d := Decal.new()
		d.texture_albedo = tex
		d.modulate = Color(tint.r, tint.g, tint.b, 0.75)
		d.size = Vector3(rng.randf_range(1.2, 2.6), 0.4, rng.randf_range(1.2, 2.6))
		d.position = Vector3(rng.randf_range(-3.6, 3.6), 0.12, rng.randf_range(-11.0, 12.0))
		d.rotation.y = rng.randf() * TAU
		d.upper_fade = 0.3
		d.lower_fade = 0.3
		d.distance_fade_enabled = true
		d.distance_fade_begin = 25.0
		d.distance_fade_length = 10.0
		holder.add_child(d)
