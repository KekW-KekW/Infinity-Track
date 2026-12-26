extends RefCounted
## Graphics Pass for the Warp Pipe car (mario_car_1). The course is deliberately flat, unshaded pixel art under a pixel filter, so
## this pass keeps its exact tiles / tonemap and adds what fits that look: bloom on over-bright neon, a synthwave colour grade,
## coloured lights that fall on the 3D models (Space Nomad, flytraps, chips), additive lamp halos + light-shaft cards, drifting
## data motes and sparks, and a PBR / rim / SSS look for the flytraps. Visual only. Called once from mario_car_1._post_build().

const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const Level := preload("res://scripts/warp_pipe_level.gd")

static func apply(car: Node3D) -> void:
	var c := GKit.cfg(car)
	if not GKit.enabled(c):
		return
	_grade(car, c)
	_lights(car, c)
	_shafts(car, c)
	_particles(car, c)
	_enemies(car, c)
	_gate_bloom(car)

static func _grade(car: Node3D, c: Dictionary) -> void:
	var env: Environment = null
	for ch in car.get_children():
		if ch is WorldEnvironment:
			env = (ch as WorldEnvironment).environment
	if env == null:
		return
	var s := clampf(float(c["color_grade_strength"]), 0.0, 1.0)
	# tonemap stays LINEAR (set by the car) so the pixel art keeps its exact colours; only >1.0 values bloom
	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_intensity = float(car.get("glow_intensity"))
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = float(car.get("glow_hdr_threshold"))
	env.glow_hdr_luminance_cap = 6.0 * lerpf(1.0, 0.6, clampf(float(c["bloom_cap_on_telegraphs"]), 0.0, 1.0))
	env.adjustment_enabled = true
	env.adjustment_contrast = lerpf(1.0, 1.05, s)
	env.adjustment_saturation = lerpf(1.0, 1.1, s)
	if int(c["graphics_quality_tier"]) >= 2:
		env.adjustment_color_correction = GKit._grade_lut(Color(0.93, 0.9, 1.08), Color(1.06, 1.0, 0.94), s * 0.8)

## Soft coloured lights: the sprites are unshaded, but Space Nomad, the flytraps and the chips are lit by them as they pass.
static func _lights(car: Node3D, c: Dictionary) -> void:
	for pr in Level.PROPS:
		if int(pr[1]) == 3: # rail lamps
			GKit.fake_glow(car, c, Level.pos(float(pr[0]), 3.0, 0.5), Color(1.0, 0.82, 0.45), 1.0, 7.0)
	var pipes = car.get("_pipes")
	if pipes != null:
		for p in pipes:
			if int(p["kind"]) == 2: # the pink warp pipes
				GKit.fake_glow(car, c, Level.pos(float(p["u"]), float(p["top"]) + 0.6, 0.6), Color(1.0, 0.35, 0.75), 1.2, 6.0, 0.8)
	for r in Level.ROWS:
		if str(r[2]) == "S": # overdrive boxes
			GKit.fake_glow(car, c, Level.pos(float(r[0]) + 0.5, float(r[1]) + 0.9, 0.6), Color(1.0, 0.6, 0.2), 1.0, 5.0, 1.2)
	GKit.fake_glow(car, c, Level.pos(Level.EXIT_U - 0.5, 2.6, 0.9), Color(0.3, 0.95, 1.0), 1.8, 9.0, 0.6)

## Additive halo behind each rail lamp plus a faint falling shaft of light (cards: the flat-art version of volumetric fog).
static func _shafts(car: Node3D, c: Dictionary) -> void:
	if int(c["graphics_quality_tier"]) < 2:
		return
	var strength := clampf(float(c["god_ray_strength"]), 0.0, 1.5)
	var halo_mat := _additive(GKit.soft_dot(), false)
	var shaft_mat := _additive(null, true)
	var shaft := _shaft_mesh()
	var quad := QuadMesh.new()
	quad.size = Vector2(3.4, 3.4)
	for pr in Level.PROPS:
		if int(pr[1]) != 3:
			continue
		var u := float(pr[0])
		var halo := MeshInstance3D.new()
		halo.name = "GPLampHalo"
		halo.mesh = quad
		halo.material_override = halo_mat
		halo.rotation.y = PI * 0.5
		halo.position = Level.pos(u, 3.05, Level.X_PROP + 0.1)
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		car.add_child(halo)
		var sh := MeshInstance3D.new()
		sh.name = "GPLampShaft"
		sh.mesh = shaft
		sh.material_override = shaft_mat
		sh.rotation.y = PI * 0.5
		sh.position = Level.pos(u, 0.0, Level.X_PROP + 0.08)
		sh.transparency = clampf(1.0 - strength * 0.8, 0.0, 1.0)
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		car.add_child(sh)

static func _additive(tex: Texture2D, vertex_color: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	m.no_depth_test = false
	if tex != null:
		m.albedo_texture = tex
	m.albedo_color = Color(1.5, 1.15, 0.6, 0.5)
	m.vertex_color_use_as_albedo = vertex_color
	return m

## A trapezoid under the lamp head: bright at the lamp, fading to nothing at the ground (vertex alpha).
static func _shaft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Color(1.5, 1.15, 0.6, 0.32)
	var bot := Color(1.5, 1.15, 0.6, 0.0)
	# local quad lies in XY (z is the line axis after the 90 degree turn), facing +z before rotation
	var tl := Vector3(-0.3, 2.9, 0.0)
	var tr := Vector3(0.3, 2.9, 0.0)
	var bl := Vector3(-1.3, 0.1, 0.0)
	var br := Vector3(1.3, 0.1, 0.0)
	for v in [[tl, top], [tr, top], [bl, bot], [tr, top], [br, bot], [bl, bot]]:
		st.set_color(v[1])
		st.add_vertex(v[0])
	return st.commit()

static func _particles(car: Node3D, c: Dictionary) -> void:
	var player := car.get("player") as Node3D
	if player == null:
		return
	var a := GKit.ambient_particles(player, c, {"name": "GPDataMotes", "amount": 70, "extents": Vector3(2.5, 3.5, 14.0), "size": 0.1,
		"lifetime": 8.0, "color": Color(0.5, 1.0, 1.0, 0.55), "additive": true, "velocity": Vector3(0.0, 0.1, -0.06), "turbulence": 0.3, "range": 60.0})
	if a != null:
		a.position.y = 3.0
	var b := GKit.ambient_particles(player, c, {"name": "GPSparks", "amount": 36, "extents": Vector3(2.5, 3.5, 14.0), "size": 0.09,
		"lifetime": 6.0, "color": Color(1.0, 0.45, 0.8, 0.55), "additive": true, "velocity": Vector3(0.0, 0.16, 0.05), "turbulence": 0.4, "range": 60.0})
	if b != null:
		b.position.y = 3.0

static func _enemies(car: Node3D, c: Dictionary) -> void:
	var plants = car.get("_plants")
	if plants == null:
		return
	for st in plants:
		GKit.apply_enemy_look(st["e"], c, "enemy_slime", Color(0.4, 0.95, 1.0), {"kind": "spores", "color": Color(0.5, 1.0, 0.75, 0.6), "height": 1.0, "amount": 0.7})

## The gate's energy fields run over-bright (HDR) so they bloom; their scroll and colour logic stay the car's.
static func _gate_bloom(car: Node3D) -> void:
	for nm in ["_gate_field", "_gate_open_glow"]:
		var n = car.get(nm)
		if n is MeshInstance3D and (n as MeshInstance3D).material_override is StandardMaterial3D:
			var m := (n as MeshInstance3D).material_override as StandardMaterial3D
			m.albedo_color = Color(m.albedo_color.r * 1.7, m.albedo_color.g * 1.7, m.albedo_color.b * 1.7, m.albedo_color.a)
