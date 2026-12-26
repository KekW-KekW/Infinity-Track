extends RefCounted
## Graphics Pass kit: static helpers a car calls once (from its own script) to get the ten visual layers, built ON TOP of
## scripts/surface_detail_kit.gd (noise PBR, ACES, SSAO, soft PSSM shadows, SSS, rim). Visual only: never touches collision,
## physics layers, AI, damage, drops or timing. No autoload, no scene of its own.
##
## A car adds an @export_group("Graphics Pass") (names in DEFAULTS below) and calls, after its world and enemies exist:
##   const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
##   var c := GKit.cfg(self)
##   GKit.apply_world(self, c, env, sun, {grade + fog preset})
##   GKit.dress_meshes(self, c, root, skip_names)           # PBR upgrade of StandardMaterial3D surfaces
##   GKit.ambient_particles(follow_node, c, {...})          # themed dust / spores / plankton around the player
##   GKit.scatter(...)                                      # MultiMesh ground cover, pebbles, kelp with wind sway
##   GKit.apply_enemy_look(enemy, c, "enemy_cyber", rim_color)   # PBR + rim + SSS + emissive + shadows + capped particles
## Every helper returns at once when graphics_pass_enabled is false or graphics_quality_tier is 0.

const SDK := preload("res://scripts/surface_detail_kit.gd")

## Kit-wide defaults; a car overrides any of them by exporting a variable with the same name.
const DEFAULTS := {
	"graphics_pass_enabled": true, "graphics_quality_tier": 2,
	"enemy_pbr_enabled": true, "enemy_rim_strength": 0.5, "enemy_sss_strength": 0.3, "enemy_emissive_scale": 1.3, "enemy_particle_amount": 0.5,
	"procedural_detail_density": 1.0, "procedural_seed": 1337,
	"foliage_density": 1.0, "foliage_wind_strength": 0.4, "foliage_fade_distance": 60.0, "foliage_max_instances": 8000,
	"max_shadowed_local_lights": 4,
	"volumetric_fog_scale": 1.0, "god_ray_strength": 0.6,
	"emissive_fake_light_strength": 0.5,
	"particle_quality": 2, "ambient_particle_amount": 1.0, "particle_max_per_car": 6000,
	"bloom_cap_on_telegraphs": 0.4, "color_grade_strength": 0.7,
}

## Material classes: [base preset of surface_detail_kit, overrides]. Used by dress_meshes() and apply_enemy_look().
const PBR := {
	"stone": ["grandstand_concrete", {"freq": 0.05, "type": "cellular", "bump": 1.8, "rough": 0.86, "rvar": 0.7}],
	"rust_metal": ["rail_painted_metal", {"chip": 0.5, "rough": 0.55, "bump": 1.3, "rvar": 1.0, "rim": 0.5}],
	"painted_metal": ["rail_painted_metal", {"chip": 0.3, "bump": 0.9}],
	"wood": ["rail_wood", {"bump": 1.8, "rough": 0.8}],
	"foliage": ["grass_infield", {"freq": 0.09, "bump": 0.8, "rough": 0.7, "sss": 0.9, "rim": 0.5}],
	"mud": ["dirt_track", {"bump": 2.0, "rough": 0.96}],
	"enemy_flesh": ["rider_skin", {"bump": 0.9, "rough": 0.6, "rim": 1.0}],
	"enemy_armor": ["rail_painted_metal", {"chip": 0.4, "rough": 0.4, "bump": 1.1, "rim": 0.9, "rim_tint": 0.5}],
	"enemy_cyber": ["kart_body_paint", {"chip": 0.2, "rough": 0.3, "bump": 0.7, "rim": 1.0, "rim_tint": 0.6, "sss": 0.0}],
	"enemy_slime": ["grass_infield", {"freq": 0.05, "type": "perlin", "rough": 0.2, "bump": 0.6, "sss": 1.0, "rim": 1.0}],
	"enemy_cloth": ["rider_cloth", {}],
	"enemy_bark": ["rail_wood", {"bump": 2.2, "rough": 0.85, "sss": 0.4, "rim": 0.8, "sss_col": Color(0.6, 0.9, 0.3)}],
	"npc_skin": ["rider_skin", {}],
}

# ---------------------------------------------------------------- config

static func cfg(car: Object) -> Dictionary:
	var c: Dictionary = DEFAULTS.duplicate()
	var names: Dictionary = {}
	for pr: Dictionary in car.get_property_list():
		names[pr["name"]] = true
	for k: String in c:
		if names.has(k):
			c[k] = car.get(k)
	return c

static func enabled(c: Dictionary) -> bool:
	return bool(c["graphics_pass_enabled"]) and int(c["graphics_quality_tier"]) > 0

static func _tier(c: Dictionary) -> int:
	return clampi(int(c["graphics_quality_tier"]), 0, 3)

static func make_sdk(car: Object, c: Dictionary) -> RefCounted:
	var k = SDK.new()
	k.configure_from(car)
	k.detail_quality_tier = mini(_tier(c), 2)  # surface_detail_kit knows tiers 0..2; 3 = high behaves like 2
	return k

static func _pbr_apply(k: RefCounted, mat: Material, cls: String, extra: Dictionary = {}) -> void:
	var entry: Array = PBR.get(cls, PBR["stone"])
	var ov: Dictionary = (entry[1] as Dictionary).duplicate()
	ov.merge(extra, true)
	k.apply_pbr_detail(mat, str(entry[0]), ov)

# ---------------------------------------------------------------- world: environment, grade, light

## ACES + glow + SSAO + soft PSSM shadows (surface_detail_kit), then the car's colour grade and light-shaft tuning.
## preset keys (all optional): brightness, contrast, saturation, shadow (Color multiplier), high (Color multiplier),
## fog_mul (scales an existing volumetric fog density, times volumetric_fog_scale), fog_emission (Color), fog_emission_energy,
## god_ray (multiplier of the sun's volumetric energy at god_ray_strength 1), glow_cap (HDR luminance cap = bloom cap).
static func apply_world(car: Object, c: Dictionary, env: Environment, sun: DirectionalLight3D, preset: Dictionary) -> void:
	if not enabled(c) or env == null:
		return
	var k := make_sdk(car, c)
	k.tune_environment(env, sun)
	var s := clampf(float(c["color_grade_strength"]), 0.0, 1.0)
	env.adjustment_enabled = true
	env.adjustment_brightness = lerpf(1.0, float(preset.get("brightness", 1.0)), s)
	env.adjustment_contrast = lerpf(1.0, float(preset.get("contrast", 1.0)), s)
	env.adjustment_saturation = lerpf(1.0, float(preset.get("saturation", 1.0)), s)
	if _tier(c) >= 2 and (preset.has("shadow") or preset.has("high")):
		env.adjustment_color_correction = _grade_lut(preset.get("shadow", Color.WHITE), preset.get("high", Color.WHITE), s)
	env.glow_hdr_luminance_cap = float(preset.get("glow_cap", 10.0)) * lerpf(1.0, 0.6, clampf(float(c["bloom_cap_on_telegraphs"]), 0.0, 1.0))
	if SDK.forward_plus() and env.volumetric_fog_enabled:
		env.volumetric_fog_density *= float(preset.get("fog_mul", 1.0)) * float(c["volumetric_fog_scale"])
		if preset.has("fog_emission"):
			env.volumetric_fog_emission = preset["fog_emission"]
			env.volumetric_fog_emission_energy = float(preset.get("fog_emission_energy", 0.3))
	if sun != null and preset.has("god_ray") and not sun.has_meta("gp_god"):
		sun.set_meta("gp_god", true)
		sun.light_volumetric_fog_energy *= lerpf(1.0, float(preset["god_ray"]), clampf(float(c["god_ray_strength"]), 0.0, 1.5))

## 3D colour lookup table: out = colour * lerp(shadow tint, highlight tint, luminance), faded by s.
static func _grade_lut(shadow: Color, high: Color, s: float) -> ImageTexture3D:
	var n := 16
	var imgs: Array[Image] = []
	for b in n:
		var img := Image.create(n, n, false, Image.FORMAT_RGB8)
		for g in n:
			for r in n:
				var col := Color(float(r) / (n - 1), float(g) / (n - 1), float(b) / (n - 1))
				var lum := col.get_luminance()
				var tint := Color.WHITE.lerp(shadow, s).lerp(Color.WHITE.lerp(high, s), lum)
				img.set_pixel(r, g, Color(clampf(col.r * tint.r, 0.0, 1.0), clampf(col.g * tint.g, 0.0, 1.0), clampf(col.b * tint.b, 0.0, 1.0)))
		imgs.append(img)
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_RGB8, n, n, n, false, imgs)
	return t

## At most max_shadowed_local_lights omni / spot lights keep their shadows (the rest stay lit, just without a shadow map).
static func cap_shadowed_lights(c: Dictionary, root: Node) -> void:
	if not enabled(c):
		return
	var kept := 0
	var lim := int(c["max_shadowed_local_lights"])
	for n in root.find_children("*", "Light3D", true, false):
		if n is DirectionalLight3D or not (n as Light3D).shadow_enabled:
			continue
		kept += 1
		if kept > lim:
			(n as Light3D).shadow_enabled = false

## A cheap glow light (no shadow) that makes an emissive prop light its surroundings. Strength = emissive_fake_light_strength.
static func fake_glow(parent: Node, c: Dictionary, pos: Vector3, col: Color, energy: float = 1.0, reach: float = 5.0, pulse: float = 0.0) -> OmniLight3D:
	if not enabled(c) or _tier(c) < 2:
		return null
	var l := OmniLight3D.new()
	l.name = "GPGlow"
	l.position = pos
	l.light_color = col
	l.light_energy = energy * float(c["emissive_fake_light_strength"]) * 2.0
	l.omni_range = reach
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 30.0
	l.distance_fade_length = 15.0
	parent.add_child(l)
	if pulse > 0.0:
		var tw := l.create_tween().set_loops()
		tw.tween_property(l, "light_energy", l.light_energy * 0.6, 1.0 / maxf(pulse, 0.05)).set_trans(Tween.TRANS_SINE)
		tw.tween_property(l, "light_energy", l.light_energy, 1.0 / maxf(pulse, 0.05)).set_trans(Tween.TRANS_SINE)
	return l

# ---------------------------------------------------------------- materials: PBR upgrade of a whole subtree

## Walks every MeshInstance3D below `root` (skipping subtrees whose node name starts with one of `skip_prefixes`) and gives each
## opaque, lit StandardMaterial3D a noise albedo / normal / roughness / AO + rim (+ SSS on foliage) by class. Class comes from the
## node + material name (rock / wood / metal / leaf ...), else from the colour. Materials are modified in place, once.
## Returns how many materials were upgraded (capped by max_materials to keep load time flat).
static func dress_meshes(car: Object, c: Dictionary, root: Node, skip_prefixes: PackedStringArray = PackedStringArray(), max_materials: int = 80) -> int:
	if not enabled(c) or root == null:
		return 0
	var k := make_sdk(car, c)
	var done := 0
	var stack: Array[Node] = [root]
	while not stack.is_empty() and done < max_materials:
		var n: Node = stack.pop_back()
		var skip := false
		for p in skip_prefixes:
			if String(n.name).begins_with(p):
				skip = true
				break
		if skip:
			continue
		for ch in n.get_children():
			stack.append(ch)
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var count := mi.mesh.get_surface_count()
		for i in count:
			var m: Material = mi.get_surface_override_material(i)
			if m == null:
				m = mi.material_override if mi.material_override != null else mi.mesh.surface_get_material(i)
			if not (m is StandardMaterial3D):
				continue
			var sm := m as StandardMaterial3D
			if sm.has_meta("sdk_done") or sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
					or sm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or sm.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
				continue
			_pbr_apply(k, sm, classify(String(n.name) + " " + sm.resource_name, sm))
			done += 1
	return done

static func classify(label: String, m: StandardMaterial3D) -> String:
	var t := label.to_lower()
	for w in ["leaf", "grass", "moss", "plant", "fern", "vine", "coral", "kelp", "weed", "bush"]:
		if t.contains(w):
			return "foliage"
	for w in ["wood", "log", "bark", "trunk", "plank", "branch", "crate", "table"]:
		if t.contains(w):
			return "wood"
	for w in ["mud", "dirt", "sand", "silt", "soil", "ground", "floor"]:
		if t.contains(w):
			return "mud"
	for w in ["rock", "stone", "boulder", "ruin", "pillar", "wall", "concrete", "brick"]:
		if t.contains(w):
			return "stone"
	for w in ["rust", "pipe", "hull", "frame", "rail", "metal", "pole", "vent", "door"]:
		if t.contains(w):
			return "rust_metal" if m.roughness > 0.45 else "painted_metal"
	if m.metallic > 0.5:
		return "painted_metal"
	var a := m.albedo_color
	if a.g > a.r * 1.15 and a.g > a.b * 1.1:
		return "foliage"
	return "stone"

# ---------------------------------------------------------------- enemies and NPCs

## Visual-only upgrade of an enemy / NPC subtree. Mutates the materials it finds (never swaps them, so hit flashes and stun
## effects keep working): PBR layers, fresnel rim tinted `rim_col`, SSS on soft parts, emissive scale, shadows on, and one capped
## particle accent (accent: {"kind": "steam|embers|drips|sparks|spores|bubbles", "color": Color}) culled by distance.
## Waits two frames so enemies that build their model in _ready / _process are finished. Shared enemy base scripts are not edited.
static func apply_enemy_look(enemy: Node3D, c: Dictionary, cls: String, rim_col: Color, accent: Dictionary = {}) -> void:
	if enemy == null or not enabled(c) or not bool(c["enemy_pbr_enabled"]):
		return
	if not enemy.is_inside_tree():
		return
	await enemy.get_tree().process_frame
	await enemy.get_tree().process_frame
	if not is_instance_valid(enemy):
		return
	var k := make_sdk(enemy, c)
	k.rim_strength = float(c["enemy_rim_strength"])
	k.sss_strength = float(c["enemy_sss_strength"])
	var emit := float(c["enemy_emissive_scale"])
	var seen: Dictionary = {}
	for n in enemy.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var body := true
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.get_surface_override_material(i)
			if m == null:
				m = mi.material_override if mi.material_override != null else mi.mesh.surface_get_material(i)
			if m is StandardMaterial3D:
				var sm := m as StandardMaterial3D
				if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or sm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
					body = false
					continue
				if seen.has(sm.get_instance_id()):
					continue
				seen[sm.get_instance_id()] = true
				_pbr_apply(k, sm, cls)
				if _tier(c) >= 1:
					sm.rim_enabled = true
					sm.rim = clampf(maxf(sm.rim, float(c["enemy_rim_strength"]) * 0.5), 0.0, 1.0)
					sm.rim_tint = 0.5
				if sm.emission_enabled and not sm.has_meta("gp_emit"):
					sm.set_meta("gp_emit", true)
					sm.emission_energy_multiplier *= emit
			elif m is ShaderMaterial:
				var shm := m as ShaderMaterial
				if shm.shader != null and shm.shader.code.contains("rim_color") and not shm.has_meta("gp_rim"):
					shm.set_meta("gp_rim", true)
					shm.set_shader_parameter("rim_color", rim_col)
		if body and mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if not accent.is_empty() and _tier(c) >= 2 and float(c["enemy_particle_amount"]) > 0.0 and enemy.find_child("GPAccent", false, false) == null:
		var amt := int(round(14.0 * float(c["enemy_particle_amount"]) * float(accent.get("amount", 1.0))))
		if amt > 0:
			var p := _accent_particles(str(accent.get("kind", "sparks")), accent.get("color", rim_col), amt, float(accent.get("height", 1.0)))
			p.name = "GPAccent"
			enemy.add_child(p)

static func _accent_particles(kind: String, col: Color, amount: int, height: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 1.6
	p.preprocess = 1.6
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_range_end = 22.0
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 4, 4))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.45
	pm.direction = Vector3.UP
	pm.spread = 40.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.5
	pm.gravity = Vector3(0, 0.15, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	match kind:
		"embers", "sparks":
			pm.gravity = Vector3(0, 0.6, 0)
			pm.initial_velocity_max = 0.9
		"drips":
			pm.gravity = Vector3(0, -2.5, 0)
			pm.initial_velocity_max = 0.2
		"bubbles":
			pm.gravity = Vector3(0, 0.45, 0)
	p.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.07, 0.07) if kind != "steam" else Vector2(0.22, 0.22)
	qm.material = _soft_dot_material(col, 0.8 if kind != "steam" else 0.25, kind != "steam")
	p.draw_pass_1 = qm
	p.position = Vector3(0, height, 0)
	return p

# ---------------------------------------------------------------- particles

static var _dot_tex: GradientTexture2D = null

static func soft_dot() -> GradientTexture2D:
	if _dot_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_dot_tex = GradientTexture2D.new()
		_dot_tex.gradient = g
		_dot_tex.fill = GradientTexture2D.FILL_RADIAL
		_dot_tex.fill_from = Vector2(0.5, 0.5)
		_dot_tex.fill_to = Vector2(1.0, 0.5)
		_dot_tex.width = 64
		_dot_tex.height = 64
	return _dot_tex

static func _soft_dot_material(col: Color, alpha: float, additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = soft_dot()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.vertex_color_use_as_albedo = true
	m.no_depth_test = false
	m.disable_receive_shadows = true
	return m

## One ambient particle layer. p keys: name, amount, extents (Vector3 half-size of the box around `parent`), size, lifetime,
## color (Color, alpha = opacity), additive (bool), velocity (Vector3 drift), turbulence (float), range (cull distance).
## Parent it to the player (it follows, so density stays high where the camera is). Low alpha by design: never hides a cue.
static func ambient_particles(parent: Node3D, c: Dictionary, p: Dictionary) -> GPUParticles3D:
	if not enabled(c) or parent == null:
		return null
	var tier_mul: float = [0.0, 0.4, 1.0, 1.5][_tier(c)] * [0.5, 0.75, 1.0][clampi(int(c["particle_quality"]), 0, 2)]
	var amount := mini(int(float(p.get("amount", 120)) * float(c["ambient_particle_amount"]) * tier_mul), int(c["particle_max_per_car"]))
	if amount < 4:
		return null
	var ext: Vector3 = p.get("extents", Vector3(8, 3, 8))
	var life := float(p.get("lifetime", 7.0))
	var g := GPUParticles3D.new()
	g.name = str(p.get("name", "GPAmbient"))
	g.amount = amount
	g.lifetime = life
	g.preprocess = life
	g.local_coords = false
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.visibility_aabb = AABB(-ext * 1.5, ext * 3.0)
	g.visibility_range_end = float(p.get("range", 60.0))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = ext
	pm.direction = Vector3.ZERO
	pm.spread = 180.0
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.15
	pm.gravity = p.get("velocity", Vector3(0.05, 0.02, 0.0))
	var tb := float(p.get("turbulence", 0.0))
	if tb > 0.0:
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = tb
		pm.turbulence_noise_scale = 3.0
		pm.turbulence_influence_min = 0.05
		pm.turbulence_influence_max = 0.15
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	var cr := Gradient.new()  # fade in and out so particles never pop
	cr.set_color(0, Color(1, 1, 1, 0))
	cr.add_point(0.2, Color(1, 1, 1, 1))
	cr.add_point(0.8, Color(1, 1, 1, 1))
	cr.set_color(cr.get_point_count() - 1, Color(1, 1, 1, 0))
	var grt := GradientTexture1D.new()
	grt.gradient = cr
	pm.color_ramp = grt
	g.process_material = pm
	var qm := QuadMesh.new()
	var sz := float(p.get("size", 0.08))
	qm.size = Vector2(sz, sz)
	var col: Color = p.get("color", Color(1, 1, 1, 0.4))
	qm.material = _soft_dot_material(col, col.a, bool(p.get("additive", true)))
	g.draw_pass_1 = qm
	parent.add_child(g)
	return g

# ---------------------------------------------------------------- procedural meshes + instanced scatter

## Lumpy rock / pebble / shell: a sphere pushed in and out by multi-octave noise, flattened by `squash`. Seeded.
static func blob_mesh(seed_: int, radius: float, rough: float = 0.35, squash: float = 0.7, rings: int = 8, segs: int = 11) -> ArrayMesh:
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = 0.9
	n.fractal_octaves = 3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = []
	for r in rings + 1:
		var v := float(r) / rings
		var phi := v * PI
		for s in segs + 1:
			var u := float(s % segs) / segs
			var th := u * TAU
			var d := Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th))
			var disp := 1.0 + n.get_noise_3dv(d * 1.7) * rough
			var pos := d * radius * disp
			pos.y *= squash
			pts.append(pos)
	for r in rings:
		for s in segs:
			var a := r * (segs + 1) + s
			var b := a + segs + 1
			st.add_vertex(pts[a])
			st.add_vertex(pts[a + 1])
			st.add_vertex(pts[b])
			st.add_vertex(pts[a + 1])
			st.add_vertex(pts[b + 1])
			st.add_vertex(pts[b])
	st.generate_normals()
	return st.commit()

## Clump of crossed tapered blades. COLOR.r = 0 at the root, 1 at the tip (drives the sway and the two-tone shader).
static func grass_mesh(seed_: int, blades: int = 7, height: float = 0.5, width: float = 0.05) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in blades:
		var ang := rng.randf() * TAU
		var dir := Vector3(cos(ang), 0, sin(ang))
		var side := Vector3(-dir.z, 0, dir.x) * width
		var root := dir * rng.randf_range(0.0, 0.14)
		var h := height * rng.randf_range(0.6, 1.2)
		var lean := dir * rng.randf_range(0.04, 0.18) * h
		var mid := root + Vector3(0, h * 0.5, 0) + lean * 0.4
		var tip := root + Vector3(0, h, 0) + lean
		var segs: Array = [[root - side, root + side, 0.0], [mid - side * 0.6, mid + side * 0.6, 0.5], [tip, tip, 1.0]]
		for j in 2:
			var l0: Array = segs[j]
			var l1: Array = segs[j + 1]
			var c0 := Color(float(l0[2]), 0, 0)
			var c1 := Color(float(l1[2]), 0, 0)
			for q in [[l0[0], c0], [l0[1], c0], [l1[0], c1], [l0[1], c0], [l1[1], c1], [l1[0], c1]]:
				st.set_color(q[1])
				st.add_vertex(q[0])
	st.generate_normals()
	return st.commit()

const SWAY_SHADER := """shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform vec3 base_col : source_color = vec3(0.1, 0.25, 0.05);
uniform vec3 tip_col : source_color = vec3(0.45, 0.65, 0.2);
uniform float wind = 0.4;
uniform float speed = 1.2;
uniform float emit = 0.0;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = COLOR.r;
	float sway = sin(TIME * speed + wp.x * 0.6 + wp.z * 0.8) + 0.5 * sin(TIME * speed * 2.3 + wp.z * 1.7);
	VERTEX.x += sway * wind * 0.12 * h * h;
	VERTEX.z += cos(TIME * speed * 0.8 + wp.x * 0.9) * wind * 0.08 * h * h;
}
void fragment() {
	vec3 col = mix(base_col, tip_col, COLOR.r);
	ALBEDO = col;
	ROUGHNESS = 0.75;
	TRANSMISSION = col * 0.25;
	EMISSION = tip_col * emit * COLOR.r;
}
"""

static var _sway_shader: Shader = null

static func sway_material(c: Dictionary, base_col: Color, tip_col: Color, wind_mul: float = 1.0, emit: float = 0.0) -> ShaderMaterial:
	if _sway_shader == null:
		_sway_shader = Shader.new()
		_sway_shader.code = SWAY_SHADER
	var m := ShaderMaterial.new()
	m.shader = _sway_shader
	m.set_shader_parameter("base_col", base_col)
	m.set_shader_parameter("tip_col", tip_col)
	m.set_shader_parameter("wind", float(c["foliage_wind_strength"]) * wind_mul)
	m.set_shader_parameter("emit", emit)
	return m

## Raycasts straight down onto the real physics floor, so scattered detail always sits exactly on the collision surface
## (and is dropped where the floor is not a StaticBody3D). Returns Vector3.INF on a miss. Call after physics is running.
static func floor_point(space: PhysicsDirectSpaceState3D, x: float, z: float, top: float, depth: float, mask: int = 1) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, top, z), Vector3(x, top - depth, z), mask)
	var hit := space.intersect_ray(q)
	if hit.is_empty() or not (hit["collider"] is StaticBody3D):
		return Vector3.INF
	return hit["position"]

## Fills a MultiMeshInstance3D with up to `count` instances (scaled by foliage_density / procedural_detail_density, capped by
## foliage_max_instances) inside `area` (XZ rect, in the parent's local space). `accept` is optional: Callable(Vector3 local_pos) -> bool
## (use it to keep paths, exits, hazards and spawn points clear). One node, one draw call, distance-faded by foliage_fade_distance.
static func scatter(parent: Node3D, c: Dictionary, mesh: Mesh, mat: Material, area: Rect2, count: int, seed_: int, top: float, depth: float,
		scale_range: Vector2 = Vector2(0.8, 1.3), accept: Callable = Callable(), shadows: bool = false, tilt: float = 0.08) -> MultiMeshInstance3D:
	if not enabled(c) or parent == null or not parent.is_inside_tree():
		return null
	var want := mini(int(float(count) * float(c["foliage_density"]) * float(c["procedural_detail_density"]) * [0.0, 0.4, 1.0, 1.4][_tier(c)]), int(c["foliage_max_instances"]))
	if want < 1:
		return null
	var space := parent.get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var xfs: Array[Transform3D] = []
	var tries := want * 3
	while xfs.size() < want and tries > 0:
		tries -= 1
		var x := rng.randf_range(area.position.x, area.end.x)
		var z := rng.randf_range(area.position.y, area.end.y)
		var gp := parent.to_global(Vector3(x, top, z))
		var hit := floor_point(space, gp.x, gp.z, gp.y, depth)
		if hit == Vector3.INF:
			continue
		var lp := parent.to_local(hit)
		if accept.is_valid() and not bool(accept.call(lp)):
			continue
		var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-tilt, tilt))
		b = b.scaled(Vector3.ONE * rng.randf_range(scale_range.x, scale_range.y))
		xfs.append(Transform3D(b, lp))
	if xfs.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "GPScatter"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = float(c["foliage_fade_distance"])
	mmi.visibility_range_end_margin = float(c["foliage_fade_distance"]) * 0.2
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(mmi)
	return mmi
