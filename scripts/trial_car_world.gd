extends Node3D
## The Trial car itself (level_plane_1): meshes, colliders, lights, lettering, the moving city outside and everything that swings or spins.
## Created by tutorial_manager.gd, which sets the values below first. The shapes come from trial_car_props.gd / trial_car_builder.gd.

const Props := preload("res://scripts/trial_car_props.gd")
const Mats := preload("res://scripts/trial_car_materials.gd")
const FONT := "res://fonts/frosty_ui.tres"
const DRONE_MODEL := "res://assets/hub/drone_enemy.glb"
const INK := "res://assets/hivemind/shaders/ink_outline.gdshader"

var car_scale := 1.0
var neon := 1.0
var wall_tile := 0.25
var floor_tile := 0.2
var ceiling_tile := 0.15
var picture_neon := 1.0

var mats: Dictionary = {}
var _fans: Array[Node3D] = []
var _hanging: Array[Dictionary] = []   # {node, phase, amp}
var _rings: Array[MeshInstance3D] = []
var _sweeps: Array[SpotLight3D] = []
var _flicker: SpotLight3D
var _flicker_energy := 0.0
var _wobble: Node
var _t := 0.0

func build(level: Node) -> void:
	_wobble = level.get_node_or_null("TrainCarWobble")
	mats = Mats.make(neon, wall_tile, floor_tile, ceiling_tile, picture_neon)
	var b := Props.new()
	b.build(car_scale)
	_meshes(b)
	_colliders(b)
	_lights(b)
	_lettering(b)
	_city()
	_environment(level)
	_repair_drone(b)
	_dress_door(level.get_node_or_null("ExitPortal") as Node3D)

# ---------------------------------------------------------------- meshes

func _mesh(n: String, mesh: Mesh, parent: Node = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = mesh
	parent.add_child(mi)
	return mi

func _meshes(b: Props) -> void:
	var moving := {}
	for a: String in b.m.areas:
		var mesh := b.m.commit(a, mats)
		if a in ["fan", "strap", "hook", "lockring"]:
			moving[a] = mesh
		else:
			_mesh(a, mesh)
	for t in b.fans:
		var f := _mesh("Fan", moving["fan"])
		f.transform = t
		_fans.append(f)
	for k in b.hanging.size():
		var h: Dictionary = b.hanging[k]
		var n := _mesh(String(h["area"]).capitalize(), moving[h["area"]])
		n.position = h["p"]
		_hanging.append({"node": n, "phase": k * 0.37, "amp": 0.5 if h["area"] == "hook" else 1.0})
	for x: float in Props.LANES:
		var r := _mesh("LockRing", moving["lockring"])
		r.position = Vector3(x, 0.0, Props.STATUE_Z) * car_scale
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.material_override = _ring_mat(Mats.RED)
		_rings.append(r)

func _ring_mat(c: Color) -> StandardMaterial3D:
	var s := StandardMaterial3D.new()
	s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s.albedo_color = Color(c.r, c.g, c.b) * 2.0 * maxf(neon, 0.15)
	return s

## The ring under a power lock turns from red to cyan when the lock is broken.
func lock_broken(i: int) -> void:
	if i >= 0 and i < _rings.size():
		_rings[i].material_override = _ring_mat(Mats.CYAN)

# ---------------------------------------------------------------- colliders

func _colliders(b: Props) -> void:
	var hull := StaticBody3D.new()
	hull.name = "Hull"
	add_child(hull)
	for d in b.solids:
		var cs := CollisionShape3D.new()
		var size: Vector3 = d["size"]
		if d.has("wedge"):
			var cp := ConvexPolygonShape3D.new()
			var top: float = d["wedge"]
			var pts := PackedVector3Array()
			for x: float in [-size.x * 0.5, size.x * 0.5]:
				pts.append_array([Vector3(x, 0, size.z * 0.5), Vector3(x, 0, -size.z * 0.5), Vector3(x, size.y, top), Vector3(x, size.y, -top)])
			cp.points = pts
			cs.shape = cp
		else:
			var box := BoxShape3D.new()
			box.size = size
			cs.shape = box
		if d["prop"]:
			var body := StaticBody3D.new()
			body.name = "Prop"
			body.transform = d["xf"]
			body.add_child(cs)
			add_child(body)
		else:
			cs.transform = d["xf"]
			hull.add_child(cs)

# ---------------------------------------------------------------- light

func _lights(b: Props) -> void:
	var glow := lerpf(0.25, 1.0, clampf(neon, 0.0, 1.0)) * maxf(neon, 1.0)
	for l in b.lamps:
		var p: Vector3 = l["p"]
		var kind: String = l["kind"]
		if kind.begins_with("roof"):
			var k := kind.substr(4).to_int()
			var s := SpotLight3D.new()
			s.light_color = Color(1.0, 0.86, 0.68) if k == 1 else Color(0.74, 0.88, 1.0)
			s.light_energy = [0.0, 6.0, 4.2, 5.2, 4.2, 4.6, 5.6, 5.6, 3.4, 4.4, 5.0, 4.4, 3.6, 5.0][k]
			s.spot_range = 10.5 * car_scale
			s.spot_angle = 58.0
			s.spot_angle_attenuation = 0.8
			s.light_size = 0.12
			s.shadow_enabled = true
			s.shadow_blur = 1.4
			s.distance_fade_enabled = true
			s.distance_fade_begin = 70.0
			s.distance_fade_shadow = 24.0
			s.distance_fade_length = 8.0
			s.light_volumetric_fog_energy = 2.2
			s.position = p
			s.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
			add_child(s)
			if k == 8 and p.x < 0.0:
				_flicker = s
				_flicker_energy = s.light_energy
		elif kind == "gate":
			_omni(p, Mats.MAGENTA, 1.3 * glow, 6.5)
		elif kind == "ring":
			var s := SpotLight3D.new()
			s.light_color = Color(0.6, 0.9, 1.0)
			s.light_energy = 7.0
			s.spot_range = 9.0 * car_scale
			s.spot_angle = 55.0
			s.shadow_enabled = true
			s.light_volumetric_fog_energy = 2.5
			s.position = p
			s.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
			add_child(s)
		elif kind == "bench":
			_omni(p, Color(1.0, 0.8, 0.5), 1.8, 3.6)
	# the neon tubes light their own walls
	for k in Props.RIBS.size():
		for side: float in [-1.0, 1.0]:
			_omni(Vector3(side * 11.6, 2.6, Props.RIBS[k]) * car_scale, Mats.CYAN if side < 0.0 else Mats.MAGENTA, 1.25 * glow, 5.8)
	for z: float in [15.0, -8.0, -27.0, -52.0]:
		var rp := ReflectionProbe.new()
		rp.size = Vector3(26.6, 8.4, 24.0 if z > -50.0 else 34.0) * car_scale
		rp.position = Vector3(0.0, 3.6, z) * car_scale
		rp.box_projection = true
		rp.interior = true
		rp.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		rp.intensity = 0.8
		rp.update_mode = ReflectionProbe.UPDATE_ONCE
		add_child(rp)
	# lamps beside the track sweep their light through the windows
	for k in 4:
		var sp := SpotLight3D.new()
		sp.light_color = Mats.AMBER if k % 2 == 0 else Color(0.5, 0.75, 1.0)
		sp.light_energy = 9.0
		sp.spot_range = 26.0 * car_scale
		sp.spot_angle = 24.0
		sp.shadow_enabled = true
		sp.light_volumetric_fog_energy = 1.6
		add_child(sp)
		var side := -1.0 if k < 2 else 1.0
		sp.look_at_from_position(Vector3(side * 19.0, 6.5, 0.0) * car_scale, Vector3(side * 7.0, 0.0, 0.0) * car_scale)
		_sweeps.append(sp)

func _omni(p: Vector3, c: Color, e: float, r: float) -> OmniLight3D:
	var o := OmniLight3D.new()
	o.position = p
	o.light_color = c
	o.light_energy = e
	o.omni_range = r * car_scale
	o.omni_attenuation = 1.3
	o.light_specular = 0.6
	o.light_volumetric_fog_energy = 0.8
	o.distance_fade_enabled = true
	o.distance_fade_begin = 55.0
	o.distance_fade_length = 12.0
	add_child(o)
	return o

func _environment(level: Node) -> void:
	var we := level.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we == null:
		return
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = Mats.shader("night_sky", {})
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.50, 0.72)
	env.ambient_light_energy = 0.42
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	env.tonemap_white = 5.0
	env.ssao_enabled = true
	env.ssao_radius = 1.1
	env.ssao_intensity = 2.6
	env.ssao_light_affect = 0.2
	env.glow_enabled = true
	env.glow_intensity = 0.95
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 0.95
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_albedo = Color(0.72, 0.8, 1.0)
	env.volumetric_fog_length = 60.0
	env.volumetric_fog_anisotropy = 0.35
	env.volumetric_fog_ambient_inject = 0.12
	env.volumetric_fog_sky_affect = 0.0
	we.environment = env

## Pen lines around every shape, like in the newer cars.
func add_ink(player: Node) -> void:
	if player == null:
		return
	var cam := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if cam == null or not ResourceLoader.exists(INK):
		return
	var q := MeshInstance3D.new()
	q.name = "InkOutline"
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	q.mesh = qm
	var sm := ShaderMaterial.new()
	sm.shader = load(INK)
	sm.set_shader_parameter("strength", 0.8)
	sm.set_shader_parameter("reach", 40.0)
	sm.render_priority = -100
	q.material_override = sm
	q.extra_cull_margin = 16384.0
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position.z = -1.0
	cam.add_child(q)

# ---------------------------------------------------------------- lettering, bench drone, doors

func _lettering(b: Props) -> void:
	var font := load(FONT) as Font
	for d in b.labels:
		var l := Label3D.new()
		l.text = d["text"]
		l.font = font
		l.font_size = 96
		l.pixel_size = d["px"]
		l.modulate = d["col"]
		l.outline_size = 0
		l.double_sided = false
		l.transform = d["xf"]
		add_child(l)

## A drone taken apart on the workbench.
func _repair_drone(b: Props) -> void:
	var ps := load(DRONE_MODEL) as PackedScene
	for l in b.lamps:
		if l["kind"] == "bench" and ps != null:
			var n := ps.instantiate() as Node3D
			add_child(n)
			n.scale = Vector3.ONE * 0.6 * car_scale
			n.position = (l["p"] as Vector3) + Vector3(-0.1, -0.5, -0.45) * car_scale
			n.rotation = Vector3(0.5, 1.9, 0.35)

func _dress_door(portal: Node3D) -> void:
	if portal == null:
		return
	var k := Props.new().build_door()
	_mesh("DoorFrame", k.commit("door", mats), portal)
	var sh := _mesh("Shutter", k.commit("shutter", mats), portal)
	sh.position = Vector3(0.0, 3.97, -0.16)
	for n: String in ["SignBoard/ExitTitleLabel", "SignBoard/ExitSubLabel"]: # project font on both doors
		var l := portal.get_node_or_null(n) as Label3D
		if l != null:
			l.font = load(FONT) as Font
	var pf := portal.get_node_or_null("PortalField") as MeshInstance3D
	if pf != null:
		pf.material_override = Mats.shader("portal", {"energy": lerpf(0.4, 1.0, clampf(neon, 0.0, 1.0)) * maxf(neon, 1.0)})
		pf.position.z = -0.3

# ---------------------------------------------------------------- the city outside

func _city() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var mat := Mats.shader("city", {"neon": lerpf(0.4, 1.0, clampf(neon, 0.0, 1.0)), "z_mid": -26.0 * car_scale})
	var list: Array = []
	for side: float in [-1.0, 1.0]:
		for k in 130:
			var row := k % 4
			var h := rng.randf_range(34.0, 62.0) + row * rng.randf_range(4.0, 24.0)
			var w := rng.randf_range(9.0, 20.0)
			list.append([Vector3(side * (46.0 + row * 30.0 + rng.randf_range(0.0, 20.0)), -46.0 + h * 0.5, rng.randf_range(-132.0, 132.0)), Vector3(w, h, rng.randf_range(9.0, 20.0)), rng.randf(), rng.randf()])
	_multi("Towers", BoxMesh.new(), list, 0.0, mat)
	var m := Props.Kit.new(3)
	m.use("x")
	m.box(Vector3(0, 0.0, 0), Vector3(0.5, 2.1, 11.02))
	m.box(Vector3(0, 1.8, 0), Vector3(0.22, 3.5, 0.22))
	m.box(Vector3(0, 3.4, 0), Vector3(0.9, 0.2, 0.34))
	list = []
	for side: float in [-1.0, 1.0]:
		for k in 24:
			list.append([Vector3(side * 17.5 * car_scale, 0.0, -132.0 + 11.0 * k), Vector3.ONE, 0.3, 0.2 if k % 3 else 0.95])
	_multi("TrackPosts", m.commit("main", {}), list, 1.0, mat)
	var pm := PlaneMesh.new()
	pm.size = Vector2(900, 900)
	_multi("Streets", pm, [[Vector3(0, -46.0, 0.0), Vector3.ONE, 0.5, 0.5]], 2.0, mat)

func _multi(n: String, mesh: Mesh, list: Array, kind: float, mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = list.size()
	for k in list.size():
		var e: Array = list[k]
		mm.set_instance_transform(k, Transform3D(Basis.from_scale(e[1]), e[0]))
		mm.set_instance_custom_data(k, Color(e[2], kind, e[3], 0.0))
	var mi := MultiMeshInstance3D.new()
	mi.name = n
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-450, -60, -450), Vector3(900, 220, 900))
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mi)

# ---------------------------------------------------------------- motion

func _process(delta: float) -> void:
	_t += delta
	for k in _fans.size():
		_fans[k].rotate_object_local(Vector3.BACK, delta * (5.5 if k % 2 == 0 else -4.2))
	var sway := 2.5
	var freq := 0.45
	if _wobble != null: # straps and crane hook swing with the car's own wobble
		sway = float(_wobble.get("sway_intensity")) if bool(_wobble.get("wobble_enabled")) else 0.0
		freq = float(_wobble.get("sway_frequency"))
	for h in _hanging:
		var n: Node3D = h["node"]
		var p: float = h["phase"]
		n.rotation.z = (sin(_t * freq * TAU + p) * 0.045 + sin(_t * 2.9 + p * 5.0) * 0.012) * sway * float(h["amp"])
		n.rotation.x = sin(_t * 2.3 + p * 3.0) * 0.016 * sway * float(h["amp"])
	for k in _sweeps.size():
		_sweeps[k].position.z = (fposmod(_t * 30.0 + k * 37.0 + (19.0 if k > 1 else 0.0), 150.0) - 100.0) * car_scale
	if _flicker != null:
		var f := fposmod(_t, 5.3)
		_flicker.light_energy = _flicker_energy * (0.25 if (f < 0.07 or (f > 0.16 and f < 0.22) or (f > 2.9 and f < 2.96)) else 1.0)
