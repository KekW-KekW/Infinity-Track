extends RefCounted
## Builds the look of the Pirate Map for island_car_1.gd: sky and sea, the three themed islands (Wreck Beach, Corsair Camp, Treasure Cove),
## bridges, gangplank, ruins, camps and docks. Gameplay (enemies, boss, exit, intro) stays in the car script. Everything is laid out from
## the same island list the car uses, so pirate_map_scale stretches all of it.

const Kit := preload("res://scripts/pirate_kit.gd")
const Props := preload("res://scripts/pirate_props.gd")
const Flora := preload("res://scripts/pirate_flora.gd")
const Terrain := preload("res://scripts/pirate_terrain.gd")
const SH := "res://assets/pirate/shaders/"
const TEX := "res://assets/pirate/tex/"
const BRIDGE_RISE := 0.7
const WHITE := Color(1, 1, 1)

var terrain := Terrain.new()
## Vector3(x, z, radius): solid props, trunks and boulders the enemies walk around.
var obstacles: Array = []
## Places with something for a pirate to do: {"pos": Vector3, "yaw": float, "pose": StringName, "island": int}.
var posts: Array = []
var _root: Node3D
var _u: float = 1.0 # island radius / 36: layout unit
var _sail_mats: Dictionary = {}

# ---------------------------------------------------------------- sky and sea

static func dress_environment(env: Environment, sun: DirectionalLight3D) -> void:
	var sm := ShaderMaterial.new()
	sm.shader = load(SH + "sky.gdshader")
	sm.set_shader_parameter("clouds", load("res://assets/lost_city/tex/clouds.png"))
	sm.set_shader_parameter("soft", load(TEX + "foam.png"))
	var sky := Sky.new()
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.2
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.15
	env.fog_enabled = true
	env.fog_light_color = Color(0.80, 0.74, 0.66)
	env.fog_light_energy = 0.9
	env.fog_sun_scatter = 0.25
	env.fog_density = 0.00045
	env.fog_aerial_perspective = 0.55
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.04
	env.adjustment_saturation = 1.04
	if sun != null:
		sun.rotation_degrees = Vector3(-33.0, 66.0, 0.0) # late sun off the starboard bow
		sun.light_color = Color(1.0, 0.86, 0.66)
		sun.light_energy = 1.75
		sun.light_angular_distance = 0.6
		sun.shadow_enabled = true
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 115.0
		sun.directional_shadow_split_1 = 0.07
		sun.directional_shadow_split_2 = 0.2
		sun.directional_shadow_split_3 = 0.48
		sun.directional_shadow_blend_splits = true
		sun.shadow_bias = 0.04
		sun.shadow_normal_bias = 1.4

func _sea(water_y: float, mid: Vector3) -> void:
	var sm := ShaderMaterial.new()
	sm.shader = load(SH + "ocean.gdshader")
	sm.set_shader_parameter("wave_n", load(TEX + "water_n.png"))
	sm.set_shader_parameter("wave_d_n", load(TEX + "water_d_n.png"))
	sm.set_shader_parameter("foam_tex", load(TEX + "foam.png"))
	var pm := PlaneMesh.new()
	pm.size = Vector2(9000.0, 9000.0)
	pm.subdivide_width = 8
	pm.subdivide_depth = 8
	var mi := MeshInstance3D.new()
	mi.name = "LagoonWater"
	mi.mesh = pm
	mi.material_override = sm
	mi.position = Vector3(mid.x, water_y, mid.z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(mi)
	# Deep sea floor far below, so the horizon stays dark blue.
	var fl := PlaneMesh.new()
	fl.size = Vector2(9000.0, 9000.0)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.02, 0.06, 0.09)
	var fi := MeshInstance3D.new()
	fi.mesh = fl
	fi.material_override = fm
	fi.position = Vector3(mid.x, water_y - 10.3, mid.z)
	fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(fi)
	Terrain.horizon(_root, Vector3(mid.x, water_y, mid.z))

## Gulls wheeling over the masts: modelled wings, flown entirely in the vertex shader.
func _gulls(mid: Vector3) -> void:
	var lv := Flora.Leaves.new()
	var w := Color(0.90, 0.90, 0.88)
	for sg: float in [-1.0, 1.0]:
		lv.blade(PackedVector3Array([Vector3(sg * 0.05, 0, 0), Vector3(sg * 0.28, 0.05, -0.05), Vector3(sg * 0.55, 0.03, 0.02), Vector3(sg * 0.80, 0.0, 0.14)]), Vector3(0, 0, 1), PackedFloat32Array([0.09, 0.085, 0.06, 0.008]), w, 0.0, 1.0, 0.05, Color(0.16, 0.16, 0.18))
	lv.blade(PackedVector3Array([Vector3(0, 0.0, -0.24), Vector3(0, 0.02, -0.14), Vector3(0, 0.02, 0.05), Vector3(0, 0.01, 0.2), Vector3(0, 0.0, 0.32)]), Vector3.RIGHT, PackedFloat32Array([0.008, 0.045, 0.065, 0.03, 0.06]), w, 0.0, 0.0, -0.5)
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
void vertex() {
	float id = float(INSTANCE_ID);
	float r = 9.0 + mod(id * 7.3, 17.0);
	float sp = (0.16 + 0.05 * sin(id * 3.1)) * (mod(id, 2.0) * 2.0 - 1.0);
	float a = TIME * sp + id * 2.4;
	float glide = smoothstep(-0.3, 0.5, sin(TIME * 0.5 + id * 1.9));
	float flap = sin(TIME * (7.0 + mod(id, 3.0)) + id) * mix(0.08, 0.45, glide);
	float x = abs(VERTEX.x);
	VERTEX.y += x * flap + x * 0.12;
	float bank = 0.35 * sign(sp);
	VERTEX.xy = mat2(vec2(cos(bank), sin(bank)), vec2(-sin(bank), cos(bank))) * VERTEX.xy;
	float h = -a + (sp > 0.0 ? PI : 0.0);
	VERTEX.xz = mat2(vec2(cos(h), -sin(h)), vec2(sin(h), cos(h))) * VERTEX.xz;
	VERTEX += vec3(cos(a) * r, 1.4 * sin(TIME * 0.3 + id), sin(a) * r * 0.8);
}
void fragment() { ALBEDO = COLOR.rgb; ROUGHNESS = 0.8; BACKLIGHT = vec3(0.3); }
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	var mesh := ArrayMesh.new()
	lv.into(mesh, m)
	var spots := [[mid + Vector3(-23, 24, 0), 7], [mid + Vector3(6, 17, 60), 5], [mid + Vector3(0, 19, -190), 6]]
	for s: Array in spots:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = s[1]
		for i in int(s[1]):
			mm.set_instance_transform(i, Transform3D(Basis(), Vector3(0, i * 1.3, 0)))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Gulls"
		mmi.multimesh = mm
		mmi.position = s[0]
		mmi.custom_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 40, 80))
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_root.add_child(mmi)

# ---------------------------------------------------------------- layout

## cfg: islands, channels, half_w, z_min, z_max, water_y, bridges [{"a","b"}], arena {"center","r"}, exit, chest, ruins, berth {"p","half"}.
func build(root: Node3D, cfg: Dictionary) -> void:
	_root = root
	var isl: Array = cfg["islands"]
	_u = float((isl[0] as Dictionary)["radius"]) / 36.0
	terrain.islands = isl
	terrain.water_y = cfg["water_y"]
	terrain.half_w = cfg["half_w"]
	terrain.z_min = cfg["z_min"]
	terrain.z_max = cfg["z_max"]
	if cfg.has("berth"):
		terrain.pits.append({"p": cfg["berth"]["p"], "half": cfg["berth"]["half"], "soft": 9.0, "y": -1.15})
	for i in isl.size():
		_shape_island(i, theme(i, isl.size()), cfg)
	for b: Dictionary in cfg["bridges"]:
		for e: String in ["a", "b"]:
			var p: Vector3 = b[e]
			terrain.keep_out.append(Vector3(p.x, p.z, 5.0))
	terrain.build(root)
	for i in isl.size():
		_dress_island(i, theme(i, isl.size()), cfg)
	obstacles.append_array(terrain.plant(root))
	var mid := Vector3(0.0, 0.0, (terrain.z_min + terrain.z_max) * 0.5)
	_sea(terrain.water_y, mid)
	_gulls(Vector3(0, 0, float((cfg["channels"][0] as Dictionary)["z"])))

## 0 = Wreck Beach (first island), 2 = Treasure Cove (last), 1 = Corsair Camp (everything between).
static func theme(i: int, n: int) -> int:
	return 0 if i == 0 else (2 if i == n - 1 else 1)

func _c(i: int) -> Vector3:
	return (terrain.islands[i] as Dictionary)["center"]

## Island-relative layout coordinates (for a 36 m island) to the world.
func _w(i: int, x: float, z: float) -> Vector2:
	var c := _c(i)
	return Vector2(c.x + x * _u, c.z + z * _u)

func _hill(i: int, x: float, z: float, r: float, h: float, crag: float) -> void:
	terrain.hills.append({"p": _w(i, x, z), "r": r * _u, "h": h * lerpf(1.0, _u, 0.6), "crag": crag})

func _flat(p: Vector2, half: Vector2, round_r: float, soft: float, y: float, dirt: float) -> void:
	terrain.flats.append({"p": p, "half": half, "r": round_r, "soft": soft, "y": y, "dirt": dirt})

func _path(i: int, pts: Array, w: float) -> void:
	for k in pts.size() - 1:
		terrain.paths.append({"a": _w(i, pts[k].x, pts[k].y), "b": _w(i, pts[k + 1].x, pts[k + 1].y), "w": w})

func _keep(i: int, x: float, z: float, r: float) -> void:
	var p := _w(i, x, z)
	terrain.keep_out.append(Vector3(p.x, p.y, r * maxf(_u, 0.6)))

## World x of a bridge, back in island-relative units.
func _bridge_rel(i: int, cfg: Dictionary, which: int) -> Vector2:
	var b: Dictionary = cfg["bridges"][which]
	var p: Vector3 = b["a"] if i == which else b["b"]
	var c := _c(i)
	return Vector2(p.x - c.x, p.z - c.z) / _u

func _shape_island(i: int, th: int, cfg: Dictionary) -> void:
	match th:
		0:
			var e := _bridge_rel(i, cfg, i)
			_hill(i, 17, 11, 17, 5.4, 0.7)
			_hill(i, -13, 21, 12, 2.8, 0.2)
			_hill(i, 25, -8, 9, 2.4, 0.9)
			_flat(_w(i, 15, 10), Vector2(2.6, 2.6), 1.5, 4.5, 5.3 * lerpf(1.0, _u, 0.6), 0.5)
			_flat(_w(i, 0, 2), Vector2(8, 7) * _u, 6.0, 6.0, 0.0, 0.55)
			_path(i, [e, Vector2(-3, -11), Vector2(0, 2), Vector2(-7, 9)], 2.6)
			_path(i, [Vector2(-3, -11), Vector2(16, -17), Vector2(27, -18)], 2.0)
			_keep(i, 15, 10, 4.5)
			_keep(i, 0, 2, 7.0)
			_keep(i, -23, -3, 9.0)
			_keep(i, 28, -18, 5.0)
		1:
			var e0 := _bridge_rel(i, cfg, i - 1)
			var e1 := _bridge_rel(i, cfg, i)
			var ar: Dictionary = cfg["arena"]
			if int(ar["island"]) == i:
				var ac: Vector3 = ar["center"]
				_flat(Vector2(ac.x, ac.z), Vector2.ONE * (float(ar["r"]) + 1.5), float(ar["r"]) + 1.5, 6.0, 0.0, 0.75)
				terrain.keep_out.append(Vector3(ac.x, ac.z, float(ar["r"]) + 0.5))
			_hill(i, -7, -28, 14, 5.6, 0.9)
			_hill(i, -30, 6, 9, 2.6, 0.6)
			_hill(i, 27, 14, 9, 2.4, 0.5)
			_flat(_w(i, -17, -7), Vector2(9, 8) * _u, 6.0, 5.0, 0.0, 0.7)
			_flat(_w(i, 14, -9), Vector2(12.5, 7.5) * _u, 4.0, 5.0, 0.0, 0.35)
			_flat(_w(i, 27, 0), Vector2(4, 8) * _u, 3.0, 5.0, 0.0, 0.6)
			_path(i, [e0, Vector2(3, 12), Vector2(-1, -4), Vector2(-1, -15), e1], 2.6)
			_path(i, [Vector2(-1, -4), Vector2(-17, -7)], 2.2)
			_path(i, [Vector2(3, 6), Vector2(26, 0)], 2.0)
			_keep(i, -17, -7, 9.0)
			_keep(i, 27, 0, 7.0)
		2:
			var e := _bridge_rel(i, cfg, i - 1)
			_hill(i, 0, -35, 17, 8.0, 1.0)
			_hill(i, -17, -32, 10, 4.5, 1.0)
			_hill(i, 18, -31, 11, 5.0, 1.0)
			_hill(i, -20, 13, 12, 4.0, 0.5)
			_hill(i, 29, -6, 8, 3.0, 0.8)
			_flat(_w(i, 18, 9), Vector2(6.5, 5.5) * _u, 5.0, 5.0, 0.0, 0.45)
			_path(i, [e, Vector2(-3, 10), Vector2(0, -2)], 2.8)
			_path(i, [Vector2(-3, 10), Vector2(18, 9)], 2.2)
			_path(i, [Vector2(0, -2), Vector2(-22, -5)], 1.8)
			_keep(i, 18, 9, 7.0)
			var cp: Vector3 = cfg["chest"]
			_flat(Vector2(cp.x, cp.z), Vector2.ONE * 1.6, 1.5, 4.0, 0.0, 0.3)
			terrain.keep_out.append(Vector3(cp.x, cp.z, 2.2))
	for st: Dictionary in cfg["ruins"]:
		if int(st["island"]) != i:
			continue
		var base: Vector3 = st["base"]
		var sc: float = st["sc"]
		_flat(Vector2(base.x, base.z + 4.0 * sc), Vector2(8.0 * sc * 1.65, 7.0 * sc), 2.0, 4.0, 0.0, 0.35)
		terrain.keep_out.append(Vector3(base.x, base.z + 5.0 * sc, 7.5 * sc))
		terrain.keep_out.append(Vector3(base.x - 8.0 * sc, base.z, 3.0 * sc))
		terrain.keep_out.append(Vector3(base.x + 8.0 * sc, base.z, 3.0 * sc))
		if st["wall"] != null:
			var wl: Vector3 = st["wall"]
			_flat(Vector2(wl.x, wl.z), Vector2(4.5, 1.5), 1.0, 4.0, 0.0, 0.2)
			terrain.keep_out.append(Vector3(wl.x, wl.z, 5.0))

# ---------------------------------------------------------------- dressing helpers

## Moves the kit to an island-relative spot, standing on the ground.
func _at(k: Kit, i: int, x: float, z: float, yaw: float = 0.0, sink: float = 0.0, tilt: Vector3 = Vector3.ZERO, scale: float = 1.0) -> Vector3:
	var p := _w(i, x, z)
	var y := terrain.ground(p.x, p.y) - sink
	k.xf = Transform3D(Basis(Vector3.UP, yaw) * Basis.from_euler(tilt) * Basis.from_scale(Vector3.ONE * scale), Vector3(p.x, y, p.y))
	return k.xf.origin

## Commits a kit: meshes, one collision body, and walk-around circles for the enemies.
func _finish(k: Kit, node_name: String, parent: Node3D = null, avoid: bool = true) -> void:
	var par := parent if parent != null else _root
	if avoid:
		for s: Array in k.solids:
			var t: Transform3D = s[1]
			if s[0] is CylinderShape3D:
				obstacles.append(Vector3(t.origin.x, t.origin.z, (s[0] as CylinderShape3D).radius))
			elif s[0] is BoxShape3D or s[0] is ConvexPolygonShape3D:
				var h := Vector3.ZERO
				if s[0] is BoxShape3D:
					h = (s[0] as BoxShape3D).size * 0.5
				else:
					var bb := AABB((s[0] as ConvexPolygonShape3D).points[0], Vector3.ZERO)
					for q: Vector3 in (s[0] as ConvexPolygonShape3D).points:
						bb = bb.expand(q)
					h = bb.size * 0.5
					t.origin += t.basis * bb.get_center()
				var long_x := h.x > h.z
				var l := maxf(h.x, h.z)
				var w := minf(h.x, h.z)
				var n := maxi(int(ceil(l / maxf(w, 0.35))), 1)
				for q in n:
					var f := (q + 0.5) / n * 2.0 - 1.0
					var o: Vector3 = t * (Vector3(f * (l - w * 0.5), 0, 0) if long_x else Vector3(0, 0, f * (l - w * 0.5)))
					obstacles.append(Vector3(o.x, o.z, w * 1.1))
	k.commit(par, true, node_name)
	if not k.solids.is_empty():
		var sb := StaticBody3D.new()
		sb.name = node_name + "Solid"
		par.add_child(sb)
		k.commit_solids(sb)

func light(pos: Vector3, col: Color, energy: float, r: float, flicker: bool = false) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = r
	l.position = pos
	l.distance_fade_enabled = true
	l.distance_fade_begin = 45.0
	l.distance_fade_length = 15.0
	_root.add_child(l)
	if flicker:
		var tw := l.create_tween().set_loops()
		for q in 6:
			tw.tween_property(l, "light_energy", energy * [1.15, 0.8, 1.05, 0.72, 1.2, 0.9][q], 0.09 + 0.03 * q)

## Living flames + sparks + smoke over a fire pit.
func fire(pos: Vector3, size: float = 1.0) -> void:
	var sh: Shader = load(SH + "fire.gdshader")
	for q in 3:
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("soft", load(TEX + "foam.png"))
		m.set_shader_parameter("seed", q * 0.37 + pos.x * 0.1)
		var qm := QuadMesh.new()
		qm.size = Vector2(0.95 - q * 0.18, 1.35 - q * 0.22)
		var mi := MeshInstance3D.new()
		mi.mesh = qm
		mi.material_override = m
		mi.position = pos + Vector3([0.0, 0.14, -0.12][q], 0.55 - q * 0.08, [0.0, 0.1, 0.09][q]) * size
		mi.scale = Vector3.ONE * size
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_root.add_child(mi)
	var sp := CPUParticles3D.new()
	sp.amount = 14
	sp.lifetime = 1.6
	sp.position = pos + Vector3(0, 0.4, 0)
	sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sp.emission_sphere_radius = 0.2
	sp.direction = Vector3.UP
	sp.spread = 18.0
	sp.gravity = Vector3(0.3, 1.2, 0.1)
	sp.initial_velocity_min = 0.6
	sp.initial_velocity_max = 1.7
	var bm := SphereMesh.new()
	bm.radius = 0.011
	bm.height = 0.022
	bm.radial_segments = 5
	bm.rings = 3
	bm.material = Kit.mat(&"neon_amber")
	sp.mesh = bm
	_root.add_child(sp)
	light(pos + Vector3(0, 0.9, 0), Color(1.0, 0.58, 0.22), 2.6 * size, 9.0 * size, true)

func sail_mat(emblem: float, cloth: Color, paint: Color, seam: float = 0.0, flutter: float = 0.35, esize: float = 0.8, aspect: float = 1.0, center: Vector2 = Vector2(0.5, 0.5)) -> ShaderMaterial:
	var key := str([emblem, cloth, paint, seam, flutter, esize, aspect, center])
	if _sail_mats.has(key):
		return _sail_mats[key]
	var m := make_sail_mat(emblem, cloth, paint, seam, flutter, esize, aspect, center)
	_sail_mats[key] = m
	return m

static func make_sail_mat(emblem: float, cloth: Color, paint: Color, seam: float, flutter: float, esize: float, aspect: float, center: Vector2) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SH + "sail.gdshader")
	m.set_shader_parameter("canvas_a", load(TEX + "canvas_a.png"))
	m.set_shader_parameter("canvas_n", load(TEX + "canvas_n.png"))
	m.set_shader_parameter("soft", load(TEX + "foam.png"))
	m.set_shader_parameter("emblem", load(TEX + "emblem.png"))
	m.set_shader_parameter("emblem_amount", emblem)
	m.set_shader_parameter("emblem_size", esize)
	m.set_shader_parameter("emblem_aspect", aspect)
	m.set_shader_parameter("emblem_center", center)
	m.set_shader_parameter("cloth", cloth)
	m.set_shader_parameter("paint", paint)
	m.set_shader_parameter("seam", seam)
	m.set_shader_parameter("flutter", flutter)
	return m

## Cloth sheet: pf(u, v) -> Vector3, flex(u, v) -> how far it may flap. size = metres.
static func cloth(parent: Node3D, mat: Material, nu: int, nv: int, size: Vector2, pf: Callable, flex: Callable) -> MeshInstance3D:
	var pts := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	for j in nv + 1:
		for i in nu + 1:
			var u := float(i) / nu
			var v := float(j) / nv
			pts.append(pf.call(u, v))
			uv.append(Vector2(u, v))
			uv2.append(Vector2(u, v) * size)
			col.append(Color(1, 1, 1, flex.call(u, v)))
	var w := nu + 1
	var nrm := PackedVector3Array()
	var tan := PackedFloat32Array()
	for j in nv + 1:
		for i in w:
			var du := pts[j * w + mini(i + 1, nu)] - pts[j * w + maxi(i - 1, 0)]
			var dv := pts[mini(j + 1, nv) * w + i] - pts[maxi(j - 1, 0) * w + i]
			nrm.append(du.cross(dv).normalized())
			var t := du.normalized()
			tan.append_array([t.x, t.y, t.z, -1.0])
	for j in nv:
		for i in nu:
			var a := j * w + i
			idx.append_array([a, a + w, a + 1, a + 1, a + w, a + w + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pts
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_TANGENT] = tan
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	return mi

## Tall pole with a jolly-roger banner hanging from a yard.
func banner(k: Kit, pos: Vector3, yaw: float, h: float = 4.6, red: bool = false) -> void:
	k.xf = Transform3D(Basis(Vector3.UP, yaw), pos)
	k.tint = Color(0.8, 0.74, 0.66)
	k.cyl(&"timber", Vector3(0, -0.5, 0), Vector3(0.05, h, 0), 0.085, 0.055, 8)
	k.cyl(&"timber", Vector3(-0.72, h - 0.32, 0.07), Vector3(0.80, h - 0.28, 0.07), 0.038, 0.038, 7)
	k.tint = WHITE
	k.ball(&"brass", Vector3(0.05, h + 0.06, 0), Vector3(0.09, 0.11, 0.09), 10, 6)
	k.ring(&"rope", Vector3(0.04, h - 0.30, 0.03), Vector3.UP, 0.085, 0.02, 10, 4)
	for x: float in [-0.6, 0.0, 0.66]:
		k.ring(&"rope", Vector3(x, h - 0.31, 0.07), Vector3.RIGHT, 0.05, 0.012, 8, 4)
	k.solid_cyl(Vector3.ZERO, 0.12, 2.5)
	var m := sail_mat(1.0, Color(0.34, 0.06, 0.045) if red else Color(0.10, 0.095, 0.10), Color(0.90, 0.84, 0.70), 0.35, 0.9, 0.92, 0.5, Vector2(0.5, 0.40))
	var mi := cloth(_root, m, 8, 14, Vector2(1.36, 2.5), func(u: float, v: float) -> Vector3:
		var hem := 0.22 * absf(sin(u * PI * 3.0)) * smoothstep(0.85, 1.0, v)
		return Vector3((u - 0.5) * 1.36 + 0.04, h - 0.36 - v * 2.5 + hem, 0.08 + 0.10 * sin(v * 3.0 + u * 2.0) * v), func(_u2: float, v: float) -> float: return v)
	mi.transform = k.xf

## Cargo heap: crates, barrels, sacks, rope in a natural cluster around the current spot.
func cargo(k: Kit, i: int, x: float, z: float, yaw: float, sd: int) -> void:
	_at(k, i, x, z, yaw)
	var base := k.xf
	Props.crate(k, Vector3(1.0, 0.85, 1.0), sd)
	k.xf = base * Transform3D(Basis(Vector3.UP, 0.35), Vector3(0.05, 0.86, 0.02))
	Props.crate(k, Vector3(0.72, 0.6, 0.72), sd + 1)
	k.xf = base * Transform3D(Basis(Vector3.UP, -0.2), Vector3(1.05, 0.0, 0.18))
	Props.barrel(k, 1.0, sd + 2)
	k.xf = base * Transform3D(Basis(Vector3.UP, 1.2), Vector3(0.72, 0.0, 1.0))
	Props.barrel(k, 0.86, sd + 3)
	k.xf = base * Transform3D(Basis(Vector3.UP, 0.5), Vector3(-0.25, 0.0, 0.86))
	Props.sack(k, sd + 4)
	k.xf = base * Transform3D(Basis(Vector3.UP, 2.5), Vector3(-0.72, 0.0, 0.72))
	Props.sack(k, sd + 5)
	k.xf = base * Transform3D(Basis(), Vector3(1.6, 0.0, 1.0))
	Props.rope_coil(k, 0.26, 4)
	# A barrel on its side, chocked.
	k.xf = base * Transform3D(Basis(Vector3.UP, 0.9) * Basis(Vector3.RIGHT, PI * 0.5), Vector3(-1.25, 0.37, -0.3))
	Props.barrel(k, 1.0, sd + 6, false, false)
	k.xf = base
	k.solid_box(Vector3(-0.95, 0.4, 0.0), Vector3(0.8, 0.8, 0.9))

func _post(i: int, x: float, z: float, yaw: float, pose: StringName) -> void:
	var p := _w(i, x, z)
	posts.append({"pos": Vector3(p.x, terrain.ground(p.x, p.y), p.y), "yaw": yaw, "pose": pose, "island": i})

# ---------------------------------------------------------------- the three islands

func _dress_island(i: int, th: int, cfg: Dictionary) -> void:
	var k := Kit.new()
	match th:
		0:
			_wreck_beach(k, i, cfg)
		1:
			_corsair_camp(k, i)
		2:
			_treasure_cove(k, i)
	if int((cfg["arena"] as Dictionary)["island"]) == i:
		var ar: Dictionary = cfg["arena"]
		_litter(k, ar["center"], float(ar["r"]) + 1.5, 52, 71)
	_finish(k, "Dressing%d" % (i + 1))

## Storm wrack over open ground: half-buried planks, bleached driftwood, dropped rope, spent shot and bottles. Nothing here is solid, so a
## fighting space stays a fighting space without reading as an empty floor.
func _litter(k: Kit, center: Vector3, r: float, count: int, sd: int) -> void:
	var rng := Props._rng(sd)
	for q in count:
		var a := rng.randf() * TAU
		var d := r * sqrt(rng.randf_range(0.03, 1.0))
		var x := center.x + cos(a) * d
		var z := center.z + sin(a) * d
		var y := terrain.ground(x, z)
		k.xf = Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(x, y, z))
		match q % 8:
			0, 1, 4:
				k.tint = [Color(0.72, 0.68, 0.62), Color(0.5, 0.44, 0.38), Color(0.60, 0.30, 0.22)][rng.randi() % 3] * Kit.shade(rng, 0.8, 1.1)
				var l := rng.randf_range(0.7, 2.1)
				k.box(&"timber", Vector3(0, 0.0, 0), Vector3(l, 0.05, rng.randf_range(0.16, 0.26)), Basis.from_euler(Vector3(rng.randf_range(-0.10, 0.10), 0, rng.randf_range(-0.025, 0.025))), 0, 0.012)
				k.tint = WHITE
				for e: float in [-0.44, 0.44]:
					k.cyl(&"iron", Vector3(l * e, 0.02, 0.04), Vector3(l * e, 0.032, 0.04), 0.013, 0.010, 6)
			2, 5:
				k.tint = Color(0.86, 0.82, 0.76) * Kit.shade(rng, 0.85, 1.05)
				var pts := PackedVector3Array()
				var l := rng.randf_range(0.8, 1.8)
				for w in 8:
					pts.append(Vector3((w / 7.0 - 0.5) * l, 0.015 + 0.03 * sin(w * 1.1), 0.10 * sin(w * 0.8 + q)))
				var r0 := rng.randf_range(0.04, 0.075)
				k.tube(&"bark", pts, r0, r0 * 0.35, 7)
				k.tube(&"bark", PackedVector3Array([pts[3], pts[3] + Vector3(0.14, 0.05, 0.16), pts[3] + Vector3(0.36, 0.03, 0.27)]), r0 * 0.55, 0.008, 6)
				k.tint = WHITE
			3:
				Props.rope_coil(k, rng.randf_range(0.2, 0.32), 3)
			6:
				for w in rng.randi_range(1, 4):
					k.ball(&"iron", Vector3(rng.randf_range(-0.5, 0.5), 0.05, rng.randf_range(-0.5, 0.5)), Vector3.ONE * 0.085, 12, 8)
			7:
				Props.bottle(k, Vector3(0, 0.05, 0), Basis.from_euler(Vector3(PI * 0.48, 0, 0)), q % 3)
	k.xf = Transform3D.IDENTITY

func _wreck_beach(k: Kit, i: int, _cfg: Dictionary) -> void:
	# The brig that never left, driven up the west beach.
	_at(k, i, -24, -3, 0.5, 0.55, Vector3(0.03, 0, -0.16))
	Props.wreck(k, 3)
	_at(k, i, -17, -9, 1.0)
	Props.chest(k, 0.85, 5)
	_at(k, i, -18.2, -12.4, 0.6, 0.35, Vector3(0.5, 0, 1.1))
	Props.barrel(k, 1.0, 21)
	_at(k, i, -15.5, -6.0, 2.0, 0.2, Vector3(-0.2, 0, 0.25))
	Props.crate(k, Vector3(0.9, 0.8, 0.9), 22)
	_at(k, i, -27.5, -15.0, 0.4, 0.5, Vector3(0.25, 0, 0.35))
	Props.anchor(k, 1.25)
	k.solid_cyl(Vector3.ZERO, 0.4, 1.5)
	# Lookout on the hill.
	_at(k, i, 15, 10, -0.5)
	Props.lookout(k, 5.4, 4)
	light(k.xf * Vector3(0.9, 7.2, 0.9), Color(1.0, 0.7, 0.35), 1.6, 8.0)
	# Beach camp in the clearing.
	_at(k, i, 3.0, 4.0)
	Props.fire_pit(k, 7, true)
	fire(k.xf.origin, 0.9)
	for q: Array in [[1.0, 1.9, 0.15], [5.0, 4.6, 1.4]]:
		_at(k, i, q[0], q[1] + (4.4 if q[2] < 1.0 else 0.0), q[2])
		Props.log_seat(k, 1.9, 8)
	_at(k, i, 8.2, 2.6, -1.3)
	Props.tent(k, 4)
	cargo(k, i, -6.0, 1.0, 0.4, 30)
	# Jetty and the rowing boats on the east shore.
	var j := _at(k, i, 30.0, -18.0, PI * 0.5)
	k.xf.origin.y = 0.0
	var start := k.xf.origin
	Props.jetty(k, 15.0, 2.4, 0.42, 9, 2.4)
	k.solid_ramp(Vector3(0, -0.06, -2.4), Vector3(0, 0.42, 0.15), 2.4, 0.3)
	for q in 9:
		k.tint = Color(0.82, 0.78, 0.72)
		var f := (q + 0.5) / 9.0
		k.box(&"timber", Vector3(0, lerpf(-0.05, 0.39, f), lerpf(-2.35, 0.1, f)), Vector3(2.4, 0.06, 0.26), Basis(Vector3.RIGHT, -0.18), 0, 0.012)
	k.tint = WHITE
	k.xf = Transform3D(Basis(Vector3.UP, 0.25) * Basis(Vector3.BACK, 0.03), Vector3(start.x + 9.0, terrain.water_y - 0.28, start.z + 2.6))
	Props.rowboat(k, 1)
	k.xf = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(start.x + 13.2, 0.42, start.z - 0.5))
	Props.crate(k, Vector3(0.7, 0.6, 0.7), 41)
	k.xf = Transform3D(Basis(Vector3.UP, 0.8), Vector3(start.x + 13.9, 0.42, start.z + 0.65))
	Props.barrel(k, 0.85, 42)
	k.xf = Transform3D(Basis(), Vector3(start.x + 4.0, 0.42, start.z - 0.75))
	Props.rope_coil(k, 0.24, 4)
	_at(k, i, 25.5, -23.0, 0.9, 0.12, Vector3(0.0, 0, 0.24))
	Props.rowboat(k, 2)
	for q in 4:
		_at(k, i, 25.0 + q * 1.1, -13.6 + 0.35 * (q % 2), 0.3 * q)
		Props.lobster_pot(k, q)
	_at(k, i, 26.0, -13.1, 0.2)
	k.xf.origin.y += 0.41
	Props.lobster_pot(k, 6)
	for q: Array in [[-4.8, -16.5, 1], [7.0, -10.5, 2], [21.5, -15.2, 3]]:
		_at(k, i, q[0], q[1], 0.6 * q[2])
		light(Props.lantern_post(k, 2.9, q[2]), Color(1.0, 0.7, 0.35), 1.3, 7.0)
	banner(k, _gp(i, -9.0, -19.5), 0.3, 4.6, true)
	_at(k, i, -1.6, -20.5, 2.8)
	Props.tiki(k, 2.3, 3, &"neon_magenta")
	_post(i, 1.2, 6.15, PI * 0.98, &"sit")
	_post(i, 5.1, 5.0, -1.9, &"laugh")
	_post(i, -5.0, -3.5, 2.6, &"idle")
	_post(i, 9.0, -7.0, 2.8, &"drunk")
	_post(i, 22.0, -18.5, -1.6, &"idle")

func _gp(i: int, x: float, z: float) -> Vector3:
	var p := _w(i, x, z)
	return Vector3(p.x, terrain.ground(p.x, p.y), p.y)

func _corsair_camp(k: Kit, i: int) -> void:
	_at(k, i, -17, -7)
	Props.fire_pit(k, 12, true)
	fire(k.xf.origin, 1.1)
	_at(k, i, -17.2, -4.7, 0.1)
	Props.log_seat(k, 2.0, 13)
	_at(k, i, -19.6, -7.2, PI * 0.5 + 0.1)
	Props.log_seat(k, 1.7, 14)
	for q: Array in [[-24.5, -3.0, 1.35, 1], [-24.0, -9.5, 1.1, 2], [-16.5, -15.0, 0.0, 3]]:
		_at(k, i, q[0], q[1], q[2])
		Props.tent(k, q[3])
	_at(k, i, -11.0, -10.5, 0.5)
	Props.map_table(k, 4)
	cargo(k, i, -10.5, -3.0, -0.6, 60)
	cargo(k, i, -21.0, -16.0, 2.2, 70)
	_at(k, i, -22.0, 0.6, 0.9)
	Props.chest(k, 0.9, 9)
	# Shore battery covering the channel.
	for q in 3:
		_at(k, i, 28.0, -5.0 + q * 4.6, PI * 0.5 + 0.06 * (q - 1))
		Props.cannon(k, 1.25, &"neon_cyan" if q != 1 else &"neon_magenta", q + 3)
		_at(k, i, 26.2, -3.6 + q * 4.6, 0.3 * q)
		Props.shot_pile(k, 3, 0.095)
		k.solid_box(Vector3(0, 0.2, 0), Vector3(0.65, 0.45, 0.65))
		# Gabions: wicker-bound earth baskets between the guns.
		_at(k, i, 30.2, -7.2 + q * 4.6)
		for s in 3:
			_gabion(k, Vector3(0, 0, s * 0.95 - 0.9), q * 3 + s)
	_at(k, i, 24.0, 4.5, -0.4)
	Props.barrel(k, 1.05, 81)
	_at(k, i, 24.8, 5.3, 1.1)
	Props.barrel(k, 0.95, 82)
	for q: Array in [[8.5, 21.5, 2], [1.5, -19.0, 5], [-9.0, -13.5, 4], [20.5, 3.0, 7]]:
		_at(k, i, q[0], q[1], 0.5 * q[2])
		light(Props.lantern_post(k, 2.9, q[2]), Color(1.0, 0.7, 0.35), 1.3, 7.0)
	banner(k, _gp(i, 9.4, 25.0), 0.1, 5.0, false)
	banner(k, _gp(i, 2.4, 25.4), -0.2, 5.0, true)
	banner(k, _gp(i, 22.5, -6.5), -0.5, 4.6, true)
	banner(k, _gp(i, -12.5, -14.8), 0.2, 4.6, false)
	_at(k, i, 2.6, -24.6, 0.2)
	Props.tiki(k, 2.4, 5, &"neon_cyan")
	_at(k, i, 9.2, -25.0, -0.3)
	Props.tiki(k, 2.1, 6, &"neon_magenta")
	_post(i, -17.2, -4.75, PI, &"sit")
	_post(i, -14.6, -6.6, -1.7, &"drunk")
	_post(i, -11.2, -9.0, PI, &"laugh")
	_post(i, 24.6, -0.6, 1.4, &"aim")
	_post(i, 24.8, 8.2, 1.5, &"idle")
	_post(i, -2.5, -13.0, 0.3, &"idle")

func _gabion(k: Kit, pos: Vector3, sd: int) -> void:
	var rng := Props._rng(sd + 400)
	Props.sub(k, pos, Basis(Vector3.UP, rng.randf() * 3.0), func() -> void:
		k.tint = Color(0.62, 0.54, 0.44) * rng.randf_range(0.8, 1.1)
		k.lathe(&"rope", Vector3.ZERO, PackedVector2Array([Vector2(0.42, -0.1), Vector2(0.46, 0.3), Vector2(0.44, 0.95), Vector2(0.38, 0.95), Vector2(0.36, 0.86)]), 18, Basis.IDENTITY, 8.0, false)
		for q in 12:
			var a := TAU * q / 12.0
			k.cyl(&"timber", Vector3(cos(a) * 0.45, -0.1, sin(a) * 0.45), Vector3(cos(a) * 0.46, 1.0 + rng.randf() * 0.14, sin(a) * 0.46), 0.022, 0.016, 5)
		k.tint = Color(0.80, 0.72, 0.6)
		k.lathe(&"sand", Vector3.ZERO, PackedVector2Array([Vector2(0.39, 0.86), Vector2(0.2, 0.98), Vector2(0.0, 1.02)]), 14)
		k.tint = WHITE)
	k.solid_cyl(pos, 0.48, 1.0)

func _treasure_cove(k: Kit, i: int) -> void:
	# The hoard: what every crew in the lagoon is guarding.
	_at(k, i, 19.0, 9.5, -0.6)
	Props.gold_pile(k, 2.0, 0.75, 3, 900)
	k.solid_cyl(Vector3.ZERO, 1.35, 0.6)
	for q: Array in [[21.6, 10.8, -1.2, 1.1, 1], [20.4, 6.9, -0.3, 0.95, 2], [17.4, 12.0, 2.6, 1.0, 3]]:
		_at(k, i, q[0], q[1], q[2], 0.02, Vector3.ZERO, q[3])
		Props.chest(k, 1.0, q[4])
	_at(k, i, 16.2, 8.0, 0.8)
	Props.gold_pile(k, 0.6, 0.2, 8, 130)
	for q: Array in [[23.0, 14.0, -2.4, 3.0, &"neon_cyan"], [13.6, 13.6, 2.6, 2.7, &"neon_magenta"], [23.6, 5.0, -1.2, 2.8, &"neon_amber"]]:
		_at(k, i, q[0], q[1], q[2])
		Props.tiki(k, q[3], int(q[0]), q[4])
	# Skull-marked path to the gate.
	for q in 5:
		for sg: float in [-1.0, 1.0]:
			_at(k, i, -2.0 + q * 0.35 + sg * 4.2, 13.0 - q * 3.1, 0.2 * q + sg)
			k.tint = Color(0.82, 0.76, 0.68)
			k.cyl(&"timber", Vector3(0, -0.3, 0), Vector3(0.03 * sg, 1.15, 0), 0.045, 0.035, 6)
			k.tint = WHITE
			Props.skull(k, Vector3(0.03 * sg, 1.1, 0.0), Basis(Vector3.UP, PI * (0.0 if q % 2 == 0 else 0.1)), 1.0, &"neon_cyan" if sg < 0.0 else &"neon_magenta")
			k.ring(&"rope", Vector3(0.02 * sg, 1.02, 0), Vector3.UP, 0.05, 0.014, 8, 4)
	cargo(k, i, -13.0, 4.0, 1.0, 90)
	cargo(k, i, 9.0, 18.0, -1.0, 95)
	_at(k, i, -16.0, 22.5, 2.3, 0.1, Vector3(0, 0, -0.2))
	Props.rowboat(k, 3)
	_at(k, i, 12.5, 19.6, 0.4)
	Props.cannon(k, 1.15, &"neon_magenta", 15)
	for q: Array in [[-9.6, 20.0, 2], [4.0, 8.5, 3], [13.0, 5.0, 6]]:
		_at(k, i, q[0], q[1], 0.7 * q[2])
		light(Props.lantern_post(k, 2.9, q[2]), Color(1.0, 0.7, 0.35), 1.3, 7.0)
	banner(k, _gp(i, -9.8, 24.0), 0.2, 5.0, true)
	banner(k, _gp(i, -2.4, 24.0), -0.15, 5.0, false)
	light(_gp(i, 19.0, 9.5) + Vector3(0, 1.6, 0), Color(1.0, 0.78, 0.35), 2.2, 8.0)
	_post(i, 16.0, 10.4, 1.2, &"laugh")
	_post(i, 13.6, 8.0, -1.4, &"idle")
	_post(i, 6.0, 15.5, 2.5, &"drunk")
	_post(i, -5.6, 3.0, 2.9, &"idle")
	_post(i, -11.5, 8.0, 2.2, &"aim")

# ---------------------------------------------------------------- bridges and gangplank

## Rope-and-plank walkway along a polyline (world space): uneven bevelled planks, stringers, piles with cross-bracing, posts, slung hand
## ropes with hangers, and lanterns. Colliders: smooth ramps plus a rope-high rail. `gap` = [side, s0, s1] leaves the rail open.
func walkway(parent: Node3D, line: PackedVector3Array, width: float, sd: int, node_name: String, piles: bool = true, gap: Array = [], lanterns: bool = true) -> void:
	var k := Kit.new()
	var rng := Props._rng(sd)
	var lens := PackedFloat32Array([0.0])
	for q in range(1, line.size()):
		lens.append(lens[q - 1] + line[q].distance_to(line[q - 1]))
	var total := lens[lens.size() - 1]
	var at := func(s: float) -> Vector3:
		for q in range(1, line.size()):
			if s <= lens[q] or q == line.size() - 1:
				return line[q - 1].lerp(line[q], clampf((s - lens[q - 1]) / maxf(lens[q] - lens[q - 1], 0.001), 0.0, 1.0))
		return line[0]
	var flat := (line[line.size() - 1] - line[0])
	flat.y = 0.0
	flat = flat.normalized()
	var side := flat.cross(Vector3.UP).normalized()
	var n := int(total / 0.30)
	for q in n:
		var s := (q + 0.5) * total / n
		var p: Vector3 = at.call(s)
		var d: Vector3 = ((at.call(minf(s + 0.1, total)) as Vector3) - (at.call(maxf(s - 0.1, 0.0)) as Vector3)).normalized()
		k.tint = Kit.shade(rng, 0.60, 1.12)
		if rng.randf() < 0.08:
			k.tint = Color(0.50, 0.50, 0.44) # a few silvered replacements
		var b := Basis(side, d.cross(side) * -1.0, d * -1.0).orthonormalized()
		if b.y.y < 0.0:
			b = Basis(side, -b.y, -b.z)
		b = b * Basis(Vector3.UP, rng.randf_range(-0.025, 0.025)) * Basis(Vector3.BACK, rng.randf_range(-0.006, 0.006))
		k.box(&"timber", p + side * rng.randf_range(-0.06, 0.06) + b.y * (-0.034 + rng.randf_range(-0.008, 0.004)), Vector3(width + rng.randf_range(-0.10, 0.14), 0.068, 0.275), b, 0, 0.014)
		for sg: float in [-1.0, 1.0]: # trenail heads
			k.cyl(&"iron", p + side * sg * (width * 0.5 - 0.3) + b.y * -0.01, p + side * sg * (width * 0.5 - 0.3) + b.y * 0.006, 0.018, 0.015, 6)
	# Stringers.
	k.tint = Color(0.62, 0.57, 0.52)
	for sg: float in [-1.0, 1.0]:
		for q in range(1, line.size()):
			k.beam(&"timber", line[q - 1] + side * sg * (width * 0.5 - 0.3) - Vector3(0, 0.17, 0), line[q] + side * sg * (width * 0.5 - 0.3) - Vector3(0, 0.17, 0), 0.16, 0.2)
	# Posts every ~4 m; piles run down to the bed.
	var np := maxi(int(total / 4.2), 1)
	for sg: float in [-1.0, 1.0]:
		var tops: Array[Vector3] = []
		for q in np + 1:
			var s := total * q / np
			var p: Vector3 = (at.call(s) as Vector3) + side * sg * (width * 0.5 + 0.09)
			var top := p + Vector3(rng.randf_range(-0.04, 0.04), 1.12 + rng.randf_range(-0.05, 0.05), rng.randf_range(-0.04, 0.04))
			tops.append(top)
			k.tint = Kit.shade(rng, 0.55, 0.85)
			var foot := p - Vector3(0, 0.45, 0)
			if piles:
				foot.y = minf(terrain.height(p.x, p.z) - 0.6, p.y - 0.45)
			k.cyl(&"timber", foot, top, 0.125 if piles else 0.075, 0.095 if piles else 0.06, 9)
			k.tint = WHITE
			k.ring(&"rope", top - Vector3(0, 0.10, 0), Vector3.UP, 0.105 if piles else 0.07, 0.022, 10, 4)
			k.ring(&"rope", top - Vector3(0, 0.145, 0), Vector3.UP, 0.105 if piles else 0.07, 0.022, 10, 4)
			if piles:
				k.lathe(&"iron", top - Vector3(0, 0.02, 0), PackedVector2Array([Vector2(0.105, -0.04), Vector2(0.105, 0.02), Vector2(0.04, 0.06), Vector2(0.0, 0.065)]), 10)
				if terrain.water_y > foot.y + 0.7: # weed and barnacles at the water line
					k.tint = Color(0.26, 0.32, 0.20)
					k.cyl(&"timber", foot, Vector3(p.x, terrain.water_y + 0.13, p.z), 0.134, 0.130, 9, false)
					k.tint = WHITE
				if sg > 0.0:
					var o := p - side * sg * (width + 0.18)
					k.tint = Color(0.55, 0.5, 0.46)
					k.beam(&"timber", p - Vector3(0, 0.36, 0) + side * 0.25, o - Vector3(0, 0.36, 0) - side * 0.25, 0.2, 0.2)
					if p.y - foot.y > 1.3:
						k.beam(&"timber", p - Vector3(0, 0.42, 0), Vector3(o.x, foot.y + 0.35, o.z), 0.07, 0.11)
						k.beam(&"timber", o - Vector3(0, 0.42, 0), Vector3(p.x, foot.y + 0.35, p.z), 0.07, 0.11)
					k.tint = WHITE
			if lanterns and piles and q % 3 == 1 and (q / 3) % 2 == (0 if sg > 0.0 else 1):
				var arm := top + side * sg * -0.02 + Vector3(0, 0.75, 0)
				k.cyl(&"timber", top - Vector3(0, 0.2, 0), arm, 0.045, 0.035, 7)
				k.cyl(&"iron", arm - Vector3(0, 0.05, 0), arm - side * sg * 0.36 - Vector3(0, 0.02, 0), 0.014, 0.012, 5)
				Props.lantern(k, arm - side * sg * 0.33 - Vector3(0, 0.36, 0), 0.85)
				if q % 6 == 1:
					light(arm - side * sg * 0.33 - Vector3(0, 0.36, 0), Color(1.0, 0.7, 0.35), 1.2, 6.0)
		for q in np:
			var s0 := total * q / np
			var s1 := total * (q + 1) / np
			var open := false
			if gap.size() == 3 and signf(gap[0]) == sg and s1 > float(gap[1]) and s0 < float(gap[2]):
				open = true
			if open:
				continue
			var a := tops[q]
			var b := tops[q + 1]
			k.rope(a - Vector3(0, 0.10, 0), b - Vector3(0, 0.10, 0), 0.15, 0.026, &"rope", 9, 6)
			k.rope(a - Vector3(0, 0.58, 0), b - Vector3(0, 0.58, 0), 0.10, 0.018, &"rope", 8, 5)
			for h in range(1, 6):
				var f := h / 6.0
				var sag := 4.0 * f * (1.0 - f)
				var u := a.lerp(b, f)
				k.cyl(&"rope", u - Vector3(0, 0.10 + 0.15 * sag, 0), u - Vector3(0, 1.10, 0) + side * sg * -0.05, 0.010, 0.010, 4, false)
			# Waist-high rail collider so nobody slips off by accident.
			# Upright even on a slope: a leaning end would overhang the next walkway and wedge the player under it.
			var t := (b - a).cross(Vector3.UP).normalized() * 0.04
			var pts := PackedVector3Array()
			for e: Vector3 in [a, b]:
				pts.append_array([e + t, e - t, e + t - Vector3(0, 1.1, 0), e - t - Vector3(0, 1.1, 0)])
			var wall := ConvexPolygonShape3D.new()
			wall.points = pts
			k.solids.append([wall, Transform3D.IDENTITY])
	for q in range(1, line.size()):
		k.solid_ramp(line[q - 1], line[q], width + 0.1, 0.3)
	_finish(k, node_name, parent, false)

## Bridge line: slips out of the sand, climbs gently, runs level above the water and comes down the same way.
static func bridge_line(a: Vector3, b: Vector3) -> PackedVector3Array:
	var d := (b - a).normalized()
	var l := a.distance_to(b)
	var run := minf(9.0, l * 0.3)
	var up := Vector3(0, BRIDGE_RISE, 0)
	return PackedVector3Array([a - Vector3(0, 0.07, 0), a + d * 1.4 + Vector3(0, 0.06, 0), a + d * (run * 0.6) + up * 0.62, a + d * run + up * 0.92, a + d * (run + 2.5) + up,
		b - d * (run + 2.5) + up, b - d * run + up * 0.92, b - d * (run * 0.6) + up * 0.62, b - d * 1.4 + Vector3(0, 0.06, 0), b - Vector3(0, 0.07, 0)])

# ---------------------------------------------------------------- ruins

## Old temple gate. Same solid sizes as before (pillars at +-half with a clear portal, ramped stairs, rubble beside the steps); the stone
## itself is now laid course by course, cracked, mossed and hung with vines.
func ruin(base: Vector3, sc: float, broken: bool, wall: Variant) -> void:
	var k := Kit.new()
	var rng := Props._rng(int(base.x * 3.0 + base.z))
	var half := 8.0 * sc
	var ph := 9.0 * sc
	for s: float in [-1.0, 1.0]:
		var px := base.x + s * half
		# Plinth.
		k.tint = Kit.shade(rng, 0.8, 1.0)
		k.box(&"stone", Vector3(px, 0.18 * sc, base.z), Vector3(3.0, 0.62, 3.2) * sc, Basis.IDENTITY, 0, 0.09)
		var courses := 9
		var y := 0.45 * sc
		var ch := (ph - y) / courses
		for q in courses:
			var w := 2.6 * sc * (1.0 - 0.012 * q)
			var dz := 2.8 * sc * (1.0 - 0.012 * q)
			if q % 2 == 0:
				var cut := rng.randf_range(0.4, 0.6)
				for h: Array in [[-0.5 + cut * 0.5, cut], [cut * 0.5, 1.0 - cut]]:
					k.tint = Kit.shade(rng, 0.72, 1.08)
					k.box(&"stone", Vector3(px + float(h[0]) * w, y + ch * 0.5, base.z) + Vector3(rng.randf_range(-0.03, 0.03), 0, rng.randf_range(-0.04, 0.04)), Vector3(w * float(h[1]) * 0.985, ch * 0.975, dz), Basis(Vector3.UP, rng.randf_range(-0.012, 0.012)), 0, 0.07 * sc)
			else:
				k.tint = Kit.shade(rng, 0.72, 1.08)
				k.box(&"stone", Vector3(px, y + ch * 0.5, base.z), Vector3(w, ch * 0.975, dz * 0.985), Basis(Vector3.UP, rng.randf_range(-0.015, 0.015)), 0, 0.07 * sc)
			y += ch
		# Carved skull keyed into each pillar, with the lagoon's neon burning inside.
		Props.skull(k, Vector3(px, 4.6 * sc, base.z + 1.36 * sc), Basis.IDENTITY, 4.6 * sc, &"neon_cyan" if s < 0.0 else &"neon_magenta")
		for gy: float in [2.4, 7.2]:
			k.box(&"neon_cyan" if s < 0.0 else &"neon_magenta", Vector3(px, gy * sc, base.z + 1.40 * sc), Vector3(1.5, 0.05, 0.04) * sc, Basis.IDENTITY, 0, 0.005)
		k.tint = Kit.shade(rng, 0.85, 1.05)
		k.box(&"stone", Vector3(px, ph + 0.22 * sc, base.z), Vector3(2.95, 0.42, 3.05) * sc, Basis.IDENTITY, 0, 0.08 * sc)
		k.box(&"stone", Vector3(px, ph + 0.62 * sc, base.z), Vector3(3.25, 0.40, 3.35) * sc, Basis.IDENTITY, 0, 0.08 * sc)
		k.solid_box(Vector3(px, ph * 0.5, base.z), Vector3(2.6 * sc, ph, 2.8 * sc))
		k.solid_box(Vector3(px, ph + 0.4 * sc, base.z), Vector3(3.1, 0.8, 3.2) * sc)
	var blocks := 9
	for q in blocks:
		if broken and q > 5:
			continue
		var ang := PI * (q + 0.5) / blocks
		var pos := base + Vector3(-cos(ang) * half, ph + 0.8 * sc + sin(ang) * half * 0.8, 0.0)
		var b := Basis(Vector3.BACK, PI * 0.5 - ang)
		k.tint = Kit.shade(rng, 0.75, 1.05)
		k.box(&"stone", pos, Vector3(2.72, 2.25, 2.8 + (0.35 if q == 4 else 0.0)) * sc, b, 0, 0.1 * sc)
		k.box(&"stone", pos + b.y * 1.22 * sc, Vector3(2.8, 0.3, 3.1) * sc, b, 0, 0.07 * sc)
		if q % 2 == 0:
			Props.sub(k, pos + Vector3(0, 0, 1.41 * sc), b, func() -> void:
				k.ring(&"stone", Vector3.ZERO, Vector3.BACK, 0.62 * sc, 0.09 * sc, 20, 6)
				k.ring(&"neon_amber" if q == 4 else &"neon_cyan", Vector3.ZERO, Vector3.BACK, 0.40 * sc, 0.025 * sc, 20, 4))
		k.solid_box(pos, Vector3(2.6, 2.3, 2.8) * sc, b)
	k.tint = WHITE
	# Stairs: worn slabs over one smooth ramp collider.
	var step_d := 0.9 * sc
	var sw := half * 1.7
	var z_near := base.z + 1.3 * sc
	var run := 8.0 * step_d
	for q in 8:
		var hgt := 0.2 * float(q + 1)
		var x := -sw * 0.5
		while x < sw * 0.5 - 0.05:
			var w := minf(rng.randf_range(1.4, 2.6), sw * 0.5 - x)
			if sw * 0.5 - x - w < 0.6:
				w = sw * 0.5 - x
			k.tint = Kit.shade(rng, 0.74, 1.06)
			var drop := rng.randf_range(0.0, 0.025)
			k.box(&"stone", Vector3(base.x + x + w * 0.5, hgt * 0.5 - drop - 0.1, z_near + (7.5 - float(q)) * step_d), Vector3(w * 0.992, hgt + 0.2, step_d * 1.02), Basis.IDENTITY, 0, 0.035)
			x += w
	var z_back := base.z - 1.5 * sc
	k.solid_profile(base.x - sw * 0.5, base.x + sw * 0.5, PackedVector2Array([Vector2(z_near + run * 1.1 + 0.1, -0.16), Vector2(z_near, 1.6), Vector2(z_back, 1.6), Vector2(z_back, -0.5), Vector2(z_near + run, -0.5)]))
	# Landing under the arch (it used to drop straight off behind the top step).
	k.tint = Kit.shade(rng, 0.85, 1.0)
	for q in 5:
		k.tint = Kit.shade(rng, 0.76, 1.04)
		k.box(&"stone", Vector3(base.x + (q - 2) * sw / 5.0, 0.72, base.z - 0.1 * sc), Vector3(sw / 5.0 * 0.99, 1.72, 2.8 * sc), Basis.IDENTITY, 0, 0.04)
	if broken:
		k.solid_profile(base.x - sw * 0.3, base.x + sw * 0.3, PackedVector2Array([Vector2(base.z, 1.6), Vector2(z_back, 1.6), Vector2(z_back - 6.4 * sc, -0.16), Vector2(z_back - 6.0 * sc, -0.5), Vector2(base.z, -0.5)]))
		for q in 7:
			k.tint = Kit.shade(rng, 0.74, 1.02)
			k.box(&"stone", Vector3(base.x, 1.6 - 0.2 * (q + 1) - 0.4, base.z - 1.45 * sc - (q + 0.5) * 0.82 * sc), Vector3(sw * 0.6, 0.8, 0.86 * sc), Basis.IDENTITY, 0, 0.04)
	# Rubble beside the stairs.
	for q in 6:
		var sd := 1.0 if q % 2 == 0 else -1.0
		var rp := base + Vector3(sd * rng.randf_range(half * 0.97, half * 1.55), 0.0, rng.randf_range(2.6, 9.0) * sc)
		var size := Vector3(1.6, 1.4, 1.6) * sc * rng.randf_range(0.5, 1.0)
		var b := Basis.from_euler(Vector3(rng.randf() * 0.5, rng.randf() * TAU, rng.randf() * 0.5))
		rp.y = terrain.ground(rp.x, rp.z) + size.y * 0.32
		k.tint = Kit.shade(rng, 0.72, 1.0)
		k.box(&"stone", rp, size, b, 0, 0.1 * sc)
		k.solid_box(rp, size, b)
		for c in 3:
			var cp := rp + Vector3(rng.randf_range(-1.4, 1.4), 0, rng.randf_range(-1.4, 1.4))
			cp.y = terrain.ground(cp.x, cp.z) + 0.06
			k.box(&"stone", cp, Vector3(0.5, 0.35, 0.4) * rng.randf_range(0.5, 1.1), Basis.from_euler(Vector3(rng.randf(), rng.randf() * 6.0, rng.randf())), 0, 0.05)
	if wall != null:
		var wp: Vector3 = wall
		k.solid_box(wp, Vector3(8.0, 4.0, 1.2), Basis(Vector3.UP, 0.2))
		Props.sub(k, Vector3(wp.x, 0, wp.z), Basis(Vector3.UP, 0.2), func() -> void:
			for row in 6:
				var x := -4.0 - (0.0 if row % 2 == 0 else 0.0)
				var keep := 4.0 - maxf(row - 3, 0) * 1.3
				while x < keep - 0.1:
					var w := minf(rng.randf_range(0.9, 1.7), keep - x)
					k.tint = Kit.shade(rng, 0.72, 1.06)
					k.box(&"stone", Vector3(x + w * 0.5, row * 0.67 + 0.3, rng.randf_range(-0.04, 0.04)), Vector3(w * 0.985, 0.655, 1.2), Basis.IDENTITY, 0, 0.06)
					x += w)
	k.tint = WHITE
	_finish(k, "Ruins")
	# Vines off the arch and pillars.
	var vm := [Flora.vines(1, 3.2 * sc, 3.6 * sc), Flora.vines(2, 2.4 * sc, 5.0 * sc)]
	var spots := [[vm[1], Vector3(-half, ph + 0.4 * sc, 1.72 * sc)], [vm[1], Vector3(half, ph + 0.4 * sc, 1.72 * sc)], [vm[0], Vector3(-half * 0.55, ph + 4.6 * sc, 1.5 * sc)]]
	if not broken:
		spots.append([vm[0], Vector3(half * 0.55, ph + 4.6 * sc, 1.5 * sc)])
	for s: Array in spots:
		var mi := MeshInstance3D.new()
		mi.mesh = s[0]
		mi.position = base + (s[1] as Vector3)
		_root.add_child(mi)
