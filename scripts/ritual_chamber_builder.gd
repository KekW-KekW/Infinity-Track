extends RefCounted
## Builds the Ritual Car's chamber (ritual_car_1): a vaulted blood temple under red glass. A short nave of rib-vaulted bays
## leads to the sanctuary, where a ring of rune stones stands round a stepped dais and the round sacrificial platform. Carved
## channels carry whatever is spilled there down the steps, round the dais and north to the drain at the feet of the idol
## that sits over the EXIT gate with a heart of fire in its open ribs.
## Modelled with the shared geometry kit (pirate_kit.gd) and the Asylum's baked stone sets, plus the shaders in
## assets/ritual_car/shaders/. The props come from ritual_chamber_props.gd, the idol from ritual_idol_builder.gd.
## The car drives the mood through `power` (0 = banked embers, 1 = the rite at full blaze), `bpm` (the idol's heartbeat)
## and set_blood() (how far the blood has run down the channels).

const Kit := preload("res://scripts/pirate_kit.gd")
const M := preload("res://scripts/asylum_materials.gd")
const Props := preload("res://scripts/ritual_chamber_props.gd")
const Idol := preload("res://scripts/ritual_idol_builder.gd")
const SH := "res://assets/ritual_car/shaders/"

const HALF_W := 11.0           # inner face of the side walls
const Z_S := 17.6              # inner face of the south (entry) wall
const Z_N := -36.0             # inner face of the north wall, behind the idol
const RIB_Z: Array[float] = [17.0, 10.0, 3.0, -4.0, -24.0, -35.5] # transverse ribs and wall piers
const SPRING := 8.5            # the vault springs here
const RISE := 7.5              # apex above the springing
const ARC_C := 2.4             # how far past the centre line each half's circle sits (bigger = sharper point)
const ALTAR := Vector3(0.0, 0.0, -14.0)
const DAIS: Array = [[6.0, 0.25], [5.2, 0.5], [4.4, 0.75]] # radius, top y
const DAIS_TOP := 0.75
const PLAT_R := 2.3
const PLAT_TOP := 1.15
const POST_R := 3.3
const STONE_R := 8.4           # ring of standing stones
const GATE_Z := -31.9          # front of the EXIT gate between the idol's shins
const GATE_HALF := 2.0
const GATE_H := 5.0
const WIN_SILL := 2.8
const WIN_SPRING := 5.6
const WIN_RISE := 1.9

var car: Node3D
var hall: Node3D
var solids: StaticBody3D
var rng := RandomNumberGenerator.new()
var k: Kit
var volumetric: bool = true
var ember_count: int = 220

## 0..1, eased toward power_target every frame.
var power: float = 0.0
var power_target: float = 0.0
var bpm: float = 46.0
## True for the one frame a heartbeat starts (the car plays the thump).
var beat_started: bool = false
var beat: float = 0.0

var flicker: Array = [] # [light, base energy, seed]
var flames: Array[MeshInstance3D] = []
var rune_mats: Array[ShaderMaterial] = []
var glass_mats: Array[ShaderMaterial] = []
var window_lights: Array[SpotLight3D] = []
var channel_mat: ShaderMaterial
var idol_mat: ShaderMaterial
var heart_mat: ShaderMaterial
var heart: MeshInstance3D
var heart_light: OmniLight3D
var eye_lights: Array[OmniLight3D] = []
var altar_light: SpotLight3D
var env: Environment
var blade_rest: Node3D
var post_tops: Array[Vector3] = []
## The two leaves of the EXIT gate between the idol's shins (the car slides them apart when the exit opens).
var gate_leaves: Array[Node3D] = []
var heart_pos: Vector3
var exit_label_pos: Vector3
var _time: float = 0.0
var _beat_phase: float = 0.0
var _flame_noise: NoiseTexture2D
var _blood: float = 0.0
var _blood_target: float = 0.0

func build(owner_car: Node3D, world_env: WorldEnvironment, key: DirectionalLight3D) -> void:
	car = owner_car
	rng.seed = 66613
	_materials()
	k = Kit.new()
	hall = Node3D.new()
	hall.name = "RitualChamber"
	car.add_child(hall)
	solids = StaticBody3D.new()
	solids.name = "ChamberSolids"
	hall.add_child(solids)
	_environment(world_env, key)
	_floor()
	k.commit(hall, false, "Floor")
	_vault()
	k.commit(hall, false, "Vault")
	_side_walls()
	_end_walls()
	k.commit(hall, true, "Walls")
	_dais()
	k.commit(hall, true, "Dais")
	_channels()
	_runes()
	var props := Props.new()
	props.build(self)
	k.commit(hall, true, "Props")
	var idol := Idol.new()
	idol.build(self, props)
	k.commit(hall, true, "Idol")
	_embers()
	_apply_mood()

## Flickers the fires, beats the idol's heart and eases the mood toward its targets (the car calls this every frame).
func update(delta: float) -> void:
	_time += delta
	beat_started = false
	_beat_phase += delta * maxf(bpm, 1.0) / 60.0
	if _beat_phase >= 1.0:
		_beat_phase = fmod(_beat_phase, 1.0)
		beat_started = true
	var second := maxf(_beat_phase - 0.27, 0.0)
	beat = maxf(exp(-9.0 * _beat_phase), (0.7 * exp(-9.0 * second)) if _beat_phase >= 0.27 else 0.0)
	power = move_toward(power, power_target, delta * 0.55)
	_blood = move_toward(_blood, _blood_target, delta * 0.16)
	for row: Array in flicker:
		var l := row[0] as Light3D
		if l == null or not is_instance_valid(l):
			continue
		var sd: float = row[2]
		var n := sin(_time * 7.3 + sd) * 0.5 + sin(_time * 13.1 + sd * 2.7) * 0.3 + sin(_time * 23.0 + sd * 5.1) * 0.2
		l.light_energy = float(row[1]) * (0.86 + 0.14 * n) * (1.0 + power * 0.25)
	_apply_mood()

func _apply_mood() -> void:
	if heart_mat != null:
		heart_mat.set_shader_parameter("beat", beat)
		heart_mat.set_shader_parameter("power", power)
	if idol_mat != null:
		idol_mat.set_shader_parameter("beat", beat)
		idol_mat.set_shader_parameter("power", power)
	if heart_light != null:
		heart_light.light_energy = 2.2 + 3.6 * beat + power * (3.0 + 4.0 * beat)
	for l in eye_lights:
		l.light_energy = 1.1 + 0.9 * beat + power * 3.2
	for m in rune_mats:
		m.set_shader_parameter("power", power)
	for g in glass_mats:
		g.set_shader_parameter("flare", power * (0.55 + 0.45 * beat))
	for w in window_lights:
		w.light_energy = float(w.get_meta("base")) * (1.0 + power * (0.5 + 0.5 * beat))
	if altar_light != null:
		altar_light.light_energy = 5.0 + power * (7.0 + 4.0 * beat)
	if channel_mat != null:
		channel_mat.set_shader_parameter("fill", _blood)
		channel_mat.set_shader_parameter("glow", power * (0.4 + 0.6 * beat))
	if env != null:
		env.volumetric_fog_emission = Color(0.008, 0.0, 0.001).lerp(Color(0.055, 0.003, 0.003), power * (0.6 + 0.4 * beat))

## How far the blood has run: 0 = dry, 1 = down the steps, round the dais and into the drains.
func set_blood(v: float) -> void:
	_blood_target = clampf(v, 0.0, 1.05)

# ---------------------------------------------------------------- shared helpers

## Height of the floor under (x, z): the platform, the three treads of the dais or the paving.
static func ground_y(x: float, z: float) -> float:
	var r := Vector2(x - ALTAR.x, z - ALTAR.z).length()
	if r <= PLAT_R:
		return PLAT_TOP
	var y := 0.0
	for row: Array in DAIS:
		if r <= float(row[0]):
			y = float(row[1])
	return y

## Point of the vault's cross-section: u runs 0..1 from the west wall over the apex to the east wall. Returns (x, y).
static func vault_xy(u: float) -> Vector2:
	var cy := (RISE * RISE - HALF_W * HALF_W - 2.0 * HALF_W * ARC_C) / (2.0 * RISE)
	var rad := sqrt(ARC_C * ARC_C + (RISE - cy) * (RISE - cy))
	var west := u <= 0.5
	var f := (u * 2.0) if west else ((1.0 - u) * 2.0)
	var a := lerpf(atan2(-cy, -HALF_W - ARC_C), atan2(RISE - cy, -ARC_C), f)
	var x := ARC_C + rad * cos(a)
	return Vector2(x if west else -x, SPRING + cy + rad * sin(a))

static func vault_y(x: float) -> float:
	var cy := (RISE * RISE - HALF_W * HALF_W - 2.0 * HALF_W * ARC_C) / (2.0 * RISE)
	var rad := sqrt(ARC_C * ARC_C + (RISE - cy) * (RISE - cy))
	var d := absf(x) + ARC_C
	return SPRING + cy + sqrt(maxf(rad * rad - d * d, 0.0))

## Points along a pointed (two-centred) arch from `a` to `b` (same height), rising `rise` above them, in `n` steps per half.
static func pointed(a: Vector3, b: Vector3, rise: float, n: int) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var d := b - a
	d.y = 0.0
	var span := d.length()
	var hs := span * 0.5
	var dir := d / maxf(span, 0.0001)
	var off := (rise * rise - hs * hs) / (2.0 * hs)
	var r := hs + off
	var ta := atan2(rise, off)
	for i in n + 1:
		var t := ta * float(i) / n
		pts.append(a + dir * (r - r * cos(t)) + Vector3(0, r * sin(t), 0))
	for i in range(n - 1, -1, -1):
		var t := ta * float(i) / n
		pts.append(b - dir * (r - r * cos(t)) + Vector3(0, r * sin(t), 0))
	return pts

func tint(lo: float = 0.72, hi: float = 0.98) -> Color:
	var v := rng.randf_range(lo, hi)
	return Color(v * rng.randf_range(0.99, 1.05), v, v * rng.randf_range(0.96, 1.02))

func box(m: StringName, pos: Vector3, size: Vector3, b: Basis = Basis.IDENTITY, bevel: float = 0.03, col: Color = Color(-1, 0, 0)) -> void:
	k.tint = col if col.r >= 0.0 else tint()
	k.box(m, pos, size, b, 0, bevel)
	k.tint = Color(1, 1, 1)

func solid_box(pos: Vector3, size: Vector3, b: Basis = Basis.IDENTITY) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = Transform3D(b, pos)
	solids.add_child(cs)

## Upright cylinder standing on `pos`.
func solid_cyl(pos: Vector3, r: float, h: float) -> void:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	cs.position = pos + Vector3(0, h * 0.5, 0)
	solids.add_child(cs)

func solid_convex(pts: PackedVector3Array) -> void:
	var cs := CollisionShape3D.new()
	var sh := ConvexPolygonShape3D.new()
	sh.points = pts
	cs.shape = sh
	solids.add_child(cs)

## Triangle collider (three points a face), solid from both sides.
func solid_faces(faces: PackedVector3Array) -> void:
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	cs.shape = sh
	solids.add_child(cs)

func light(pos: Vector3, col: Color, energy: float, range_m: float, shadow: bool = false, flick: bool = true) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = range_m
	l.omni_attenuation = 1.25
	l.shadow_enabled = shadow
	l.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	l.light_volumetric_fog_energy = 0.7
	l.position = pos
	hall.add_child(l)
	if flick:
		flicker.append([l, energy, rng.randf() * 50.0])
	return l

func shader_mat(file: String, params: Dictionary = {}) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load(SH + file) as Shader
	for key: String in params:
		sm.set_shader_parameter(key, params[key])
	return sm

## A fire card: `crimson` 0 = candle gold, 1 = the idol's blood-fed red.
func flame(pos: Vector3, h: float, crimson: float = 0.0, energy: float = 1.0, parent: Node3D = null) -> MeshInstance3D:
	if _flame_noise == null:
		var n := FastNoiseLite.new()
		n.frequency = 0.02
		n.fractal_octaves = 3
		_flame_noise = NoiseTexture2D.new()
		_flame_noise.width = 128
		_flame_noise.height = 128
		_flame_noise.seamless = true
		_flame_noise.noise = n
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(h * 0.55, h)
	q.center_offset = Vector3(0, h * 0.5, 0)
	mi.mesh = q
	mi.material_override = shader_mat("ritual_flame.gdshader", {"noise_tex": _flame_noise, "seed": rng.randf() * 10.0, "energy": energy, "crimson": crimson})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	(parent if parent != null else hall).add_child(mi)
	flames.append(mi)
	return mi

## A mesh straight from arrays (the channel ribbons, rune bands and banners that the kit has no call for).
func raw_mesh(verts: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array, uv2: PackedVector2Array = PackedVector2Array()) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uvs
	if not uv2.is_empty():
		arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

func add_mesh(mesh: Mesh, mat: Material, node_name: String, shadows: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hall.add_child(mi)
	return mi

# ---------------------------------------------------------------- materials

func _materials() -> void:
	M.register()
	var st := (M.get_mat(M.ASHLAR) as StandardMaterial3D).duplicate() as StandardMaterial3D
	st.albedo_color = Color(0.5, 0.4, 0.4)
	Kit._mats[&"rit_stone"] = st
	var rib := st.duplicate() as StandardMaterial3D
	rib.albedo_color = Color(0.62, 0.5, 0.48)
	Kit._mats[&"rit_rib"] = rib
	var vault := st.duplicate() as StandardMaterial3D
	vault.albedo_color = Color(0.3, 0.23, 0.24)
	vault.uv1_scale = Vector3(0.36, 0.36, 1.0)
	Kit._mats[&"rit_vault"] = vault
	var slab := (M.get_mat(M.SLAB) as StandardMaterial3D).duplicate() as StandardMaterial3D
	slab.albedo_color = Color(0.4, 0.32, 0.33)
	slab.roughness = 0.8
	slab.metallic_specular = 0.6
	Kit._mats[&"rit_slab"] = slab
	# polished black basalt: the processional way, the dais and the platform
	var dark := (M.get_mat(M.RUBBLE) as StandardMaterial3D).duplicate() as StandardMaterial3D
	dark.albedo_color = Color(0.13, 0.1, 0.11)
	dark.roughness = 0.42
	dark.normal_scale = 0.5
	dark.metallic_specular = 0.75
	dark.uv1_scale = Vector3(0.3, 0.3, 1.0)
	Kit._mats[&"rit_dark"] = dark
	var iron := Kit.mat(&"iron").duplicate() as StandardMaterial3D
	iron.albedo_color = Color(0.42, 0.37, 0.37)
	Kit._mats[&"rit_iron"] = iron
	var brass := Kit.mat(&"brass").duplicate() as StandardMaterial3D
	brass.albedo_color = Color(0.92, 0.6, 0.36)
	Kit._mats[&"rit_brass"] = brass
	var bone := StandardMaterial3D.new()
	bone.vertex_color_use_as_albedo = true
	bone.albedo_color = Color(0.8, 0.73, 0.6)
	bone.roughness = 0.62
	bone.normal_enabled = true
	bone.normal_texture = load("res://assets/asylum/tex/clay_n.png")
	bone.normal_scale = 0.45
	bone.uv1_scale = Vector3(2.0, 2.0, 1.0)
	Kit._mats[&"rit_bone"] = bone
	var wax := StandardMaterial3D.new()
	wax.vertex_color_use_as_albedo = true
	wax.albedo_color = Color(1, 1, 1)
	wax.roughness = 0.45
	wax.backlight_enabled = true
	wax.backlight = Color(0.5, 0.16, 0.08)
	Kit._mats[&"rit_wax"] = wax
	var obs := StandardMaterial3D.new()
	obs.vertex_color_use_as_albedo = true
	obs.albedo_color = Color(0.035, 0.012, 0.016)
	obs.roughness = 0.14
	obs.metallic = 0.25
	obs.metallic_specular = 0.9
	obs.rim_enabled = true
	obs.rim = 0.5
	obs.rim_tint = 0.3
	Kit._mats[&"rit_obsidian"] = obs
	var soot := StandardMaterial3D.new()
	soot.vertex_color_use_as_albedo = true
	soot.albedo_color = Color(0.012, 0.008, 0.01)
	soot.roughness = 0.95
	Kit._mats[&"rit_soot"] = soot
	var ember := StandardMaterial3D.new()
	ember.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember.vertex_color_use_as_albedo = true
	ember.albedo_color = Color(2.6, 0.55, 0.12)
	Kit._mats[&"rit_ember"] = ember
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.vertex_color_use_as_albedo = true
	glow.albedo_color = Color(2.4, 0.2, 0.1)
	Kit._mats[&"rit_glow"] = glow
	var blood := StandardMaterial3D.new()
	blood.vertex_color_use_as_albedo = true
	blood.albedo_color = Color(0.2, 0.004, 0.008)
	blood.roughness = 0.06
	blood.metallic_specular = 0.9
	blood.emission_enabled = true
	blood.emission = Color(0.12, 0.0, 0.0)
	Kit._mats[&"rit_blood"] = blood
	var cloth := StandardMaterial3D.new()
	cloth.vertex_color_use_as_albedo = true
	cloth.albedo_color = Color(0.3, 0.02, 0.03)
	cloth.roughness = 0.95
	cloth.normal_enabled = true
	cloth.normal_texture = load("res://assets/pirate/tex/canvas_n.png")
	cloth.uv1_scale = Vector3(2.0, 2.0, 1.0)
	Kit._mats[&"rit_cloth"] = cloth
	var rock := Kit.mat(&"rock").duplicate() as StandardMaterial3D
	rock.albedo_color = Color(0.44, 0.36, 0.36)
	rock.uv1_scale = Vector3(0.45, 0.45, 1.0)
	Kit._mats[&"rit_rock"] = rock
	idol_mat = shader_mat("idol_stone.gdshader", {
		"albedo_tex": load("res://assets/pirate/tex/rock_a.png"), "normal_tex": load("res://assets/pirate/tex/rock_n.png"),
		"orm_tex": load("res://assets/pirate/tex/rock_r.png"), "tint": Color(0.24, 0.2, 0.21)})
	Kit._mats[&"rit_idol"] = idol_mat

# ---------------------------------------------------------------- environment

func _environment(world_env: WorldEnvironment, key: DirectionalLight3D) -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.0, 0.003)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.36, 0.17, 0.17)
	env.ambient_light_energy = 0.5
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.85
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.05
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.4
	env.fog_enabled = true
	env.fog_light_color = Color(0.16, 0.02, 0.025)
	env.fog_density = 0.006
	env.volumetric_fog_enabled = volumetric
	env.volumetric_fog_density = 0.0065
	env.volumetric_fog_albedo = Color(1.0, 0.74, 0.7)
	env.volumetric_fog_emission = Color(0.008, 0.0, 0.001)
	env.volumetric_fog_anisotropy = 0.5
	env.volumetric_fog_length = 60.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.07
	if world_env != null:
		world_env.environment = env
	else:
		var we := WorldEnvironment.new()
		we.name = "ChamberEnvironment"
		we.environment = env
		car.add_child(we)
	if key != null: # no sky reaches in here
		key.visible = false
		key.light_energy = 0.0
		key.shadow_enabled = false

# ---------------------------------------------------------------- floor

func _floor() -> void:
	var under := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(HALF_W * 2.0 + 2.0, Z_S - Z_N + 8.0)
	under.mesh = pm
	under.material_override = M.get_mat(M.DIRT)
	under.position = Vector3(0, -0.07, (Z_S + Z_N) * 0.5 - 2.0)
	hall.add_child(under)
	solid_box(Vector3(0, -0.25, (Z_S + Z_N) * 0.5 - 2.0), Vector3(HALF_W * 2.0 + 4.0, 0.5, Z_S - Z_N + 10.0))
	var clear := func(x: float, z: float) -> bool:
		return Vector2(x - ALTAR.x, z - ALTAR.z).length() > float(DAIS[0][0]) - 0.7
	# the processional way: long polished slabs down the middle, brass strips along its edges
	var way := 2.3
	var z := Z_N + 0.1
	while z < Z_S - 0.05:
		var l := minf(rng.randf_range(1.7, 2.6), Z_S - z)
		for x: float in [-way * 0.5, way * 0.5]:
			if bool(clear.call(x, z + l * 0.5)):
				box(&"rit_dark", Vector3(x, -0.07 - rng.randf_range(0.0, 0.006), z + l * 0.5), Vector3(way - 0.025, 0.14, l - 0.025), Basis.IDENTITY, 0.02, tint(0.7, 1.0))
		z += l
	for s: float in [-1.0, 1.0]:
		for seg: Array in [[Z_S - 0.2, ALTAR.z + 6.6], [ALTAR.z - 6.6, GATE_Z + 1.0]]:
			box(&"rit_brass", Vector3(s * (way + 0.035), -0.004, (float(seg[0]) + float(seg[1])) * 0.5), Vector3(0.05, 0.03, absf(float(seg[0]) - float(seg[1]))), Basis.IDENTITY, 0.008, Color(0.75, 0.7, 0.7))
		var xa := way + 0.07 if s > 0.0 else -HALF_W
		var xb := HALF_W if s > 0.0 else -way - 0.07
		_paving(xa, xb, Z_N, Z_S, Vector2(0.9, 1.6), Vector2(0.8, 1.25), clear)
	# the tunnel under the idol's lap
	_paving(-GATE_HALF, GATE_HALF, Z_N - 2.6, Z_N, Vector2(0.9, 1.4), Vector2(0.8, 1.2), Callable())

func _paving(x0: float, x1: float, z0: float, z1: float, w_rng: Vector2, d_rng: Vector2, test: Callable) -> void:
	var z := z0
	while z < z1 - 0.05:
		var d := minf(rng.randf_range(d_rng.x, d_rng.y), z1 - z)
		if z1 - (z + d) < d_rng.x * 0.5:
			d = z1 - z
		var x := x0
		while x < x1 - 0.05:
			var wd := minf(rng.randf_range(w_rng.x, w_rng.y), x1 - x)
			if x1 - (x + wd) < w_rng.x * 0.45:
				wd = x1 - x
			var c := Vector3(x + wd * 0.5, 0.0, z + d * 0.5)
			if not test.is_valid() or bool(test.call(c.x, c.z)):
				_slab(c, Vector2(wd, d))
			x += wd
		z += d

func _slab(c: Vector3, s: Vector2) -> void:
	var th := 0.14
	var roll := rng.randf()
	var col := tint(0.5, 0.9)
	if roll < 0.06: # a cracked slab: two pieces, one sunk a little
		var along_x := s.x > s.y
		var length := s.x if along_x else s.y
		var cut := length * rng.randf_range(0.38, 0.62)
		for p in 2:
			var seg := cut if p == 0 else length - cut
			var mid := -length * 0.5 + (cut * 0.5 if p == 0 else cut + seg * 0.5)
			var off := Vector3(mid, 0, 0) if along_x else Vector3(0, 0, mid)
			var size := Vector3(seg - 0.045, th, s.y - 0.03) if along_x else Vector3(s.x - 0.03, th, seg - 0.045)
			var tilt := Basis.from_euler(Vector3(rng.randf_range(-0.02, 0.02), rng.randf_range(-0.03, 0.03), rng.randf_range(-0.02, 0.02)))
			box(&"rit_slab", c + off + Vector3(0, -th * 0.5 - rng.randf_range(0.0, 0.025), 0), size, tilt, 0.025, col * rng.randf_range(0.9, 1.05))
		return
	var tilt := Basis.from_euler(Vector3(rng.randf_range(-0.004, 0.004), rng.randf_range(-0.004, 0.004), rng.randf_range(-0.004, 0.004)))
	box(&"rit_slab", c + Vector3(0, -th * 0.5 - rng.randf_range(0.0, 0.008), 0), Vector3(s.x - 0.03, th, s.y - 0.03), tilt, 0.028, col)

# ---------------------------------------------------------------- vault

func _vault() -> void:
	var arc_len := 0.0
	var prev := vault_xy(0.0)
	for i in range(1, 41):
		var p := vault_xy(float(i) / 40.0)
		arc_len += p.distance_to(prev)
		prev = p
	for i in RIB_Z.size() - 1:
		var z0 := RIB_Z[i]
		var z1 := RIB_Z[i + 1]
		# web
		k.tint = tint(0.8, 1.0)
		k.surf(&"rit_vault", 30, 3, func(u: float, v: float) -> Vector3:
			var p := vault_xy(u)
			return Vector3(p.x, p.y, lerpf(z0, z1, v)), Vector2(arc_len, absf(z1 - z0)), Vector3(0.0, 400.0, (z0 + z1) * 0.5))
		k.tint = Color(1, 1, 1)
		# diagonal ribs; the sanctuary's stop at the oculus over the platform
		var zc := (z0 + z1) * 0.5
		var long_bay := absf(z1 - z0) > 12.0
		for dir: float in [0.0, 1.0]:
			var run := PackedVector3Array()
			for j in 37:
				var u := float(j) / 36.0
				var p := vault_xy(u)
				var z := lerpf(z0, z1, u if dir < 0.5 else 1.0 - u)
				var pt := Vector3(p.x, p.y - 0.06, z)
				if long_bay and Vector2(pt.x, pt.z - ALTAR.z).length() < 2.55:
					if run.size() >= 2:
						k.tube(&"rit_rib", run, 0.17, 0.17, 6)
					run = PackedVector3Array()
					continue
				run.append(pt)
			if run.size() >= 2:
				k.tube(&"rit_rib", run, 0.17, 0.17, 6)
		if not long_bay:
			_boss(Vector3(0.0, SPRING + RISE - 0.05, zc), 1.0)
		# ridge rib
		var apex := SPRING + RISE - 0.1
		if long_bay:
			k.beam(&"rit_rib", Vector3(0, apex, z0), Vector3(0, apex, ALTAR.z + 2.5), 0.3, 0.28)
			k.beam(&"rit_rib", Vector3(0, apex, ALTAR.z - 2.5), Vector3(0, apex, z1), 0.3, 0.28)
		else:
			k.beam(&"rit_rib", Vector3(0, apex, z0), Vector3(0, apex, z1), 0.3, 0.28)
	# transverse ribs: a heavy roll on a square backing
	for z: float in RIB_Z:
		var pts := PackedVector3Array()
		for j in 37:
			var p := vault_xy(float(j) / 36.0)
			pts.append(Vector3(p.x, p.y - 0.16, z))
		k.tube(&"rit_rib", pts, 0.3, 0.3, 8)
		for j in 36:
			k.beam(&"rit_rib", pts[j] + Vector3(0, 0.2, 0), pts[j + 1] + Vector3(0, 0.2, 0), 0.95, 0.34, 0.03)
	_oculus()

## Carved pendant where the diagonals cross.
func _boss(at: Vector3, s: float) -> void:
	var down := Basis(Vector3.RIGHT, PI)
	var prof := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.52, 0.02), Vector2(0.66, 0.18), Vector2(0.5, 0.36), Vector2(0.26, 0.46),
		Vector2(0.2, 0.62), Vector2(0.3, 0.74), Vector2(0.16, 0.9), Vector2(0.0, 0.98)])
	for i in prof.size():
		prof[i] *= s
	k.lathe(&"rit_rib", at, prof, 12, down)
	k.ring(&"rit_iron", at - Vector3(0, 1.05 * s, 0), Vector3.RIGHT, 0.11 * s, 0.025 * s, 10, 5)

## The red eye in the crown of the sanctuary vault, straight above the platform: an iron wheel over glowing glass.
func _oculus() -> void:
	var y := SPRING + RISE - 0.28
	var c := Vector3(ALTAR.x, y, ALTAR.z)
	k.ring(&"rit_rib", c + Vector3(0, 0.1, 0), Vector3.UP, 2.5, 0.3, 32, 8)
	k.ring(&"rit_iron", c - Vector3(0, 0.05, 0), Vector3.UP, 2.2, 0.09, 32, 6)
	k.ring(&"rit_iron", c - Vector3(0, 0.05, 0), Vector3.UP, 1.1, 0.07, 24, 6)
	for i in 12:
		var a := TAU * float(i) / 12.0
		var d := Vector3(cos(a), 0, sin(a))
		k.cyl(&"rit_iron", c + d * 1.1 - Vector3(0, 0.05, 0), c + d * 2.2 - Vector3(0, 0.05, 0), 0.045, 0.045, 5, false)
		if i % 2 == 0:
			k.cyl(&"rit_iron", c + d * 0.25 - Vector3(0, 0.05, 0), c + d * 1.1 - Vector3(0, 0.05, 0), 0.04, 0.04, 5, false)
	k.ring(&"rit_iron", c - Vector3(0, 0.05, 0), Vector3.UP, 0.25, 0.06, 12, 5)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.3
	cm.bottom_radius = 2.3
	cm.height = 0.04
	cm.radial_segments = 40
	disc.mesh = cm
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = Color(1.9, 0.14, 0.08)
	disc.material_override = gm
	disc.position = c + Vector3(0, 0.06, 0)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hall.add_child(disc)
	# the shaft that falls from it onto the platform
	altar_light = SpotLight3D.new()
	altar_light.position = c - Vector3(0, 0.6, 0)
	altar_light.rotation_degrees = Vector3(-90, 0, 0)
	altar_light.light_color = Color(1.0, 0.2, 0.14)
	altar_light.light_energy = 5.0
	altar_light.spot_range = 19.0
	altar_light.spot_angle = 17.0
	altar_light.spot_angle_attenuation = 0.7
	altar_light.shadow_enabled = true
	altar_light.light_volumetric_fog_energy = 2.4
	hall.add_child(altar_light)

# ---------------------------------------------------------------- walls

func _side_walls() -> void:
	for s: float in [-1.0, 1.0]:
		_wall_run(s, RIB_Z[0], RIB_Z[1], [13.5], 1.05, true)
		_wall_run(s, RIB_Z[1], RIB_Z[2], [6.5], 1.05, true)
		_wall_run(s, RIB_Z[2], RIB_Z[3], [-0.5], 1.05, true)
		_wall_run(s, RIB_Z[3], RIB_Z[4], [-8.5, -14.0, -19.5], 0.9, true)
		_wall_run(s, RIB_Z[4], Z_N, [-29.2], 1.05, true)
		_wall_run(s, Z_S, RIB_Z[0], [], 1.0, false)
		for i in RIB_Z.size() - 1:
			_pier(s, RIB_Z[i])
		solid_box(Vector3(s * (HALF_W + 0.5), SPRING * 0.5, (Z_S + Z_N) * 0.5), Vector3(1.0, SPRING, Z_S - Z_N + 2.0))
		# plinth course, string course under the sills, cornice where the vault springs
		var zc := (Z_S + Z_N) * 0.5
		var zl := Z_S - Z_N
		box(&"rit_stone", Vector3(s * (HALF_W - 0.09), 0.42, zc), Vector3(0.18, 0.84, zl), Basis.IDENTITY, 0.04, Color(0.8, 0.8, 0.8))
		box(&"rit_rib", Vector3(s * (HALF_W - 0.11), 0.9, zc), Vector3(0.26, 0.12, zl), Basis.IDENTITY, 0.04, Color(0.85, 0.85, 0.85))
		box(&"rit_rib", Vector3(s * (HALF_W - 0.07), WIN_SILL - 0.32, zc), Vector3(0.18, 0.16, zl), Basis.IDENTITY, 0.05, Color(0.85, 0.85, 0.85))
		box(&"rit_rib", Vector3(s * (HALF_W - 0.14), SPRING - 0.02, zc), Vector3(0.36, 0.3, zl), Basis.IDENTITY, 0.08, Color(0.9, 0.9, 0.9))
		box(&"rit_rib", Vector3(s * (HALF_W - 0.06), SPRING - 0.3, zc), Vector3(0.16, 0.14, zl), Basis.IDENTITY, 0.04, Color(0.8, 0.8, 0.8))

## One stretch of side wall (inner face at x = s * HALF_W) between za and zb with lancet windows centred on `wins`.
func _wall_run(s: float, za: float, zb: float, wins: Array, hw: float, lit: bool) -> void:
	var x := s * HALF_W
	var inward := Vector3(-s, 0, 0)
	var z0 := minf(za, zb)
	var z1 := maxf(za, zb)
	var along := Vector3(0, 0, 1)
	var cuts: Array = wins.duplicate()
	cuts.sort()
	var at := z0
	k.tint = tint(0.82, 1.0)
	for zc: float in cuts:
		k.quad(&"rit_stone", Vector3(x, 0, at), Vector3(x, 0, zc - hw), Vector3(x, SPRING, zc - hw), Vector3(x, SPRING, at), inward, along)
		k.quad(&"rit_stone", Vector3(x, 0, zc - hw), Vector3(x, 0, zc + hw), Vector3(x, WIN_SILL, zc + hw), Vector3(x, WIN_SILL, zc - hw), inward, along)
		at = zc + hw
	k.quad(&"rit_stone", Vector3(x, 0, at), Vector3(x, 0, z1), Vector3(x, SPRING, z1), Vector3(x, SPRING, at), inward, along)
	k.tint = Color(1, 1, 1)
	for i in cuts.size():
		_window(s, float(cuts[i]), hw, lit and (cuts.size() == 1 or i == 1))

## A lancet: pointed opening, splayed reveal, stone tracery (a mullion, two lights, an eye in the head) over red glass.
func _window(s: float, zc: float, hw: float, with_light: bool) -> void:
	var x := s * HALF_W
	var inward := Vector3(-s, 0, 0)
	var out := Vector3(s, 0, 0)
	var depth := 0.6
	var along := Vector3(0, 0, 1)
	var rise := WIN_RISE * hw / 1.05
	var arch := pointed(Vector3(x, WIN_SPRING, zc - hw), Vector3(x, WIN_SPRING, zc + hw), rise, 7)
	var apex := WIN_SPRING + rise
	k.tint = tint(0.8, 0.98)
	for i in arch.size() - 1:
		var a := arch[i]
		var b := arch[i + 1]
		# wall above the head
		k.quad(&"rit_stone", a, b, Vector3(x, SPRING, b.z), Vector3(x, SPRING, a.z), inward, along)
		# soffit
		var mid := (a + b) * 0.5
		var n := (Vector3(x, WIN_SPRING - 0.4, zc) - mid).normalized()
		k.quad(&"rit_stone", a, b, b + out * depth, a + out * depth, n, out)
	k.tint = Color(0.78, 0.78, 0.78)
	for sg: float in [-1.0, 1.0]: # jambs
		var z := zc + sg * hw
		k.quad(&"rit_stone", Vector3(x, WIN_SILL, z), Vector3(x, WIN_SPRING, z), Vector3(x, WIN_SPRING, z) + out * depth, Vector3(x, WIN_SILL + 0.3, z) + out * depth, Vector3(0, 0, -sg), Vector3.UP)
	# sloped sill
	k.quad(&"rit_stone", Vector3(x, WIN_SILL, zc - hw), Vector3(x, WIN_SILL, zc + hw), Vector3(x, WIN_SILL + 0.3, zc + hw) + out * depth, Vector3(x, WIN_SILL + 0.3, zc - hw) + out * depth,
		(Vector3.UP + inward * 0.5).normalized(), along)
	k.tint = Color(1, 1, 1)
	# roll moulding round the opening and a projecting sill block
	var frame := PackedVector3Array([Vector3(x, WIN_SILL, zc - hw)])
	frame.append_array(arch)
	frame.append(Vector3(x, WIN_SILL, zc + hw))
	for i in frame.size():
		frame[i] += inward * 0.03
	k.tube(&"rit_rib", frame, 0.09, 0.09, 6)
	box(&"rit_rib", Vector3(x - s * 0.12, WIN_SILL - 0.08, zc), Vector3(0.34, 0.2, hw * 2.0 + 0.5), Basis.IDENTITY, 0.05, Color(0.85, 0.85, 0.85))
	# tracery, set back in the reveal
	var tx := x + s * 0.32
	var sub_rise := hw * 0.92
	var sub_spring := WIN_SPRING - 0.25
	k.cyl(&"rit_rib", Vector3(tx, WIN_SILL + 0.16, zc), Vector3(tx, sub_spring + sub_rise * 0.55, zc), 0.07, 0.07, 6, false)
	for sg: float in [-1.0, 1.0]:
		var sub := pointed(Vector3(tx, sub_spring, zc + minf(sg, 0.0) * hw), Vector3(tx, sub_spring, zc + maxf(sg, 0.0) * hw), sub_rise, 5)
		k.tube(&"rit_rib", sub, 0.06, 0.06, 6)
	k.ring(&"rit_rib", Vector3(tx, sub_spring + sub_rise + (apex - sub_spring - sub_rise) * 0.42, zc), Vector3.RIGHT, hw * 0.3, 0.055, 14, 6)
	# iron saddle bars
	for y: float in [WIN_SILL + 1.0, WIN_SILL + 1.9]:
		k.cyl(&"rit_iron", Vector3(tx + s * 0.08, y, zc - hw), Vector3(tx + s * 0.08, y, zc + hw), 0.022, 0.022, 5, false)
	# glass
	var gh := apex - WIN_SILL
	var glass := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(hw * 2.0, gh)
	glass.mesh = q
	var gm := shader_mat("ritual_glass.gdshader", {"width_m": hw * 2.0, "height_m": gh, "spring_m": WIN_SPRING - WIN_SILL, "seed": rng.randf() * 20.0, "glow": 1.5})
	glass.material_override = gm
	glass_mats.append(gm)
	glass.position = Vector3(x + s * 0.5, WIN_SILL + gh * 0.5, zc)
	glass.rotation.y = -s * PI * 0.5
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hall.add_child(glass)
	if with_light:
		var sp := SpotLight3D.new()
		sp.position = Vector3(x + s * 0.2, WIN_SILL + gh * 0.62, zc)
		hall.add_child(sp)
		sp.look_at_from_position(sp.position, Vector3(-s * 1.5, 0.0, zc + (ALTAR.z - zc) * 0.12), Vector3.UP)
		sp.light_color = Color(1.0, 0.13, 0.08)
		sp.light_energy = 6.0
		sp.spot_range = 20.0
		sp.spot_angle = 21.0
		sp.spot_angle_attenuation = 0.8
		sp.light_volumetric_fog_energy = 2.2
		sp.shadow_enabled = false
		sp.set_meta("base", 6.0)
		window_lights.append(sp)

## Wall pier under a transverse rib: plinth, pilaster, three engaged shafts with annulets, a flared capital.
func _pier(s: float, z: float) -> void:
	var x := s * HALF_W
	box(&"rit_stone", Vector3(x - s * 0.45, 0.55, z), Vector3(0.95, 1.1, 1.7), Basis.IDENTITY, 0.06)
	box(&"rit_rib", Vector3(x - s * 0.5, 1.16, z), Vector3(1.06, 0.14, 1.82), Basis.IDENTITY, 0.05, Color(0.85, 0.85, 0.85))
	box(&"rit_stone", Vector3(x - s * 0.2, SPRING * 0.5 + 0.55, z), Vector3(0.44, SPRING - 1.1, 1.25), Basis.IDENTITY, 0.05)
	solid_box(Vector3(x - s * 0.45, SPRING * 0.5, z), Vector3(0.95, SPRING, 1.7))
	var shafts: Array = [[0.56, 0.0, 0.29], [0.3, -0.52, 0.17], [0.3, 0.52, 0.17]]
	for sh: Array in shafts:
		var c := Vector3(x - s * float(sh[0]), 0.0, z + float(sh[1]))
		var r: float = sh[2]
		k.tint = tint(0.85, 1.0)
		k.lathe(&"rit_rib", c + Vector3(0, 1.22, 0), PackedVector2Array([Vector2(r * 1.6, 0.0), Vector2(r * 1.6, 0.1), Vector2(r * 1.25, 0.2), Vector2(r * 1.35, 0.3), Vector2(r, 0.42),
			Vector2(r, 3.0), Vector2(r * 1.28, 3.06), Vector2(r * 1.28, 3.16), Vector2(r, 3.22),
			Vector2(r, SPRING - 2.25), Vector2(r * 1.2, SPRING - 2.18), Vector2(r * 1.05, SPRING - 2.08), Vector2(r * 1.9, SPRING - 1.62), Vector2(r * 1.9, SPRING - 1.5)]), 10)
	k.tint = Color(1, 1, 1)
	box(&"rit_rib", Vector3(x - s * 0.5, SPRING - 0.16, z), Vector3(1.2, 0.26, 1.9), Basis.IDENTITY, 0.06, Color(0.9, 0.9, 0.9))

func _end_walls() -> void:
	# gables: the wall under the vault at both ends, with a door opening south and the gate tunnel north
	for end: Array in [[Z_S, -1.0, 1.9, 5.2], [Z_N, 1.0, GATE_HALF, GATE_H]]:
		var z: float = end[0]
		var n := Vector3(0, 0, float(end[1]))
		var dhw: float = end[2]
		var dh: float = end[3]
		k.tint = tint(0.82, 1.0)
		k.quad(&"rit_stone", Vector3(-HALF_W, 0, z), Vector3(-dhw, 0, z), Vector3(-dhw, SPRING, z), Vector3(-HALF_W, SPRING, z), n, Vector3.RIGHT)
		k.quad(&"rit_stone", Vector3(dhw, 0, z), Vector3(HALF_W, 0, z), Vector3(HALF_W, SPRING, z), Vector3(dhw, SPRING, z), n, Vector3.RIGHT)
		k.quad(&"rit_stone", Vector3(-dhw, dh, z), Vector3(dhw, dh, z), Vector3(dhw, SPRING, z), Vector3(-dhw, SPRING, z), n, Vector3.RIGHT)
		for j in 30:
			var a := vault_xy(float(j) / 30.0)
			var b := vault_xy(float(j + 1) / 30.0)
			k.quad(&"rit_stone", Vector3(a.x, SPRING, z), Vector3(b.x, SPRING, z), Vector3(b.x, b.y, z), Vector3(a.x, a.y, z), n, Vector3.RIGHT)
		k.tint = Color(1, 1, 1)
	solid_box(Vector3(0, SPRING * 0.5, Z_S + 0.5), Vector3(HALF_W * 2.0 + 2.0, SPRING, 1.0))
	for s: float in [-1.0, 1.0]:
		solid_box(Vector3(s * (GATE_HALF + (HALF_W - GATE_HALF) * 0.5), SPRING * 0.5, Z_N - 0.5), Vector3(HALF_W - GATE_HALF, SPRING, 1.0))

# ---------------------------------------------------------------- dais, platform

func _dais() -> void:
	var c := ALTAR
	var prev_top := 0.0
	for i in DAIS.size():
		var r: float = DAIS[i][0]
		var top: float = DAIS[i][1]
		var inner: float = float(DAIS[i + 1][0]) - 0.02 if i < DAIS.size() - 1 else 0.0
		k.tint = Color(0.9, 0.88, 0.88) if i % 2 == 0 else Color(1, 1, 1)
		k.lathe(&"rit_dark", c + Vector3(0, prev_top, 0), PackedVector2Array([Vector2(r, 0.0), Vector2(r, top - prev_top - 0.035), Vector2(r - 0.035, top - prev_top), Vector2(inner, top - prev_top)]), 56)
		# brass strips let into each tread, like the spokes of a wheel
		if i < DAIS.size() - 1:
			var r_in: float = DAIS[i + 1][0]
			for j in 24:
				var a := TAU * (float(j) + 0.5 * float(i)) / 24.0
				var d := Vector3(sin(a), 0, cos(a))
				box(&"rit_brass", c + d * (r + r_in) * 0.5 + Vector3(0, top - 0.004, 0), Vector3(r - r_in - 0.1, 0.02, 0.028), Basis(Vector3.UP, a - PI * 0.5), 0.006, Color(0.72, 0.66, 0.66))
		prev_top = top
	k.tint = Color(1, 1, 1)
	# walkable collider: one smooth cone and the flat top (the treads are 0.25 m; a ramp keeps the player from snagging).
	# Triangles, not a convex hull: the player's cylinder against a hull gave broken contacts along the thin lower edge.
	var faces := PackedVector3Array()
	var r_out := float(DAIS[0][0]) + 0.5
	var r_top := float(DAIS[2][0]) + 0.25
	var top_c := c + Vector3(0, DAIS_TOP, 0)
	for j in 48:
		var a0 := TAU * float(j) / 48.0
		var a1 := TAU * float(j + 1) / 48.0
		var b0 := c + Vector3(sin(a0) * r_out, -0.05, cos(a0) * r_out)
		var b1 := c + Vector3(sin(a1) * r_out, -0.05, cos(a1) * r_out)
		var t0 := c + Vector3(sin(a0) * r_top, DAIS_TOP, cos(a0) * r_top)
		var t1 := c + Vector3(sin(a1) * r_top, DAIS_TOP, cos(a1) * r_top)
		faces.append_array(PackedVector3Array([b0, t0, t1, b0, t1, b1, top_c, t1, t0]))
	solid_faces(faces)
	_platform()

## The sacrificial platform: a low drum of black stone, a gutter cut round its top, brass star let into the middle.
func _platform() -> void:
	var c := ALTAR + Vector3(0, DAIS_TOP, 0)
	var h := PLAT_TOP - DAIS_TOP
	k.lathe(&"rit_dark", c, PackedVector2Array([Vector2(PLAT_R + 0.14, 0.0), Vector2(PLAT_R + 0.14, 0.07), Vector2(PLAT_R + 0.05, 0.12), Vector2(PLAT_R, 0.16),
		Vector2(PLAT_R, h - 0.1), Vector2(PLAT_R + 0.07, h - 0.06), Vector2(PLAT_R + 0.07, h - 0.012), Vector2(PLAT_R + 0.05, h),
		Vector2(1.84, h), Vector2(1.81, h - 0.03), Vector2(1.69, h - 0.03), Vector2(1.66, h), Vector2(0.0, h)]), 64)
	solid_cyl(c, PLAT_R + 0.05, h)
	# a band of brass round the drum, with rings for the binding chains
	k.lathe(&"rit_brass", c + Vector3(0, h * 0.5 - 0.04, 0), PackedVector2Array([Vector2(PLAT_R + 0.004, 0.0), Vector2(PLAT_R + 0.022, 0.015), Vector2(PLAT_R + 0.022, 0.065), Vector2(PLAT_R + 0.004, 0.08)]), 64)
	for i in 8:
		var a := TAU * (float(i) + 0.5) / 8.0
		var d := Vector3(sin(a), 0, cos(a))
		k.ball(&"rit_iron", c + d * (PLAT_R + 0.03) + Vector3(0, h * 0.5, 0), Vector3(0.05, 0.05, 0.05), 8, 5)
		k.ring(&"rit_iron", c + d * (PLAT_R + 0.1) + Vector3(0, h * 0.5 - 0.07, 0), d.cross(Vector3.UP), 0.075, 0.018, 10, 5)
	# seven-pointed star in brass, set flush in the top
	var top := c + Vector3(0, h + 0.002, 0)
	var star: Array[Vector3] = []
	for i in 7:
		var a := TAU * float(i) / 7.0
		star.append(top + Vector3(sin(a), 0, cos(a)) * 0.86)
	for i in 7:
		var a := star[i]
		var b := star[(i + 3) % 7]
		var d := b - a
		box(&"rit_brass", (a + b) * 0.5, Vector3(d.length(), 0.012, 0.022), Basis(Vector3.UP, atan2(-d.z, d.x)), 0.004, Color(0.8, 0.72, 0.7))
	k.lathe(&"rit_brass", top - Vector3(0, 0.004, 0), PackedVector2Array([Vector2(0.9, 0.0), Vector2(0.9, 0.012), Vector2(0.875, 0.012), Vector2(0.875, 0.0)]), 48)
	k.lathe(&"rit_brass", top - Vector3(0, 0.004, 0), PackedVector2Array([Vector2(1.58, 0.0), Vector2(1.58, 0.012), Vector2(1.555, 0.012), Vector2(1.555, 0.0)]), 56)

# ---------------------------------------------------------------- blood channels

## One mesh for the whole network. Every strip is `pts` with its own up vector; UV2.x carries the flow coordinate.
func _channels() -> void:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var ix := PackedInt32Array()
	var strip := func(pts: PackedVector3Array, ups: PackedVector3Array, width: float, f0: float, f1: float) -> void:
		var base := v.size()
		var run := 0.0
		for i in pts.size():
			if i > 0:
				run += pts[i].distance_to(pts[i - 1])
			var t := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var up := ups[i]
			var side := t.cross(up).normalized()
			for sg: float in [-1.0, 1.0]:
				v.append(pts[i] + side * width * 0.5 * sg)
				n.append(up)
				uv.append(Vector2(run, 0.5 + 0.5 * sg))
				uv2.append(Vector2(lerpf(f0, f1, float(i) / float(pts.size() - 1)), 0.0))
		for i in pts.size() - 1:
			var a := base + i * 2
			var tri := [a, a + 1, a + 2, a + 1, a + 3, a + 2]
			for q in 2:
				var p0 := v[tri[q * 3]]
				var p1 := v[tri[q * 3 + 1]]
				var p2 := v[tri[q * 3 + 2]]
				if (p1 - p0).cross(p2 - p0).dot(n[tri[q * 3]]) > 0.0:
					ix.append_array(PackedInt32Array([tri[q * 3], tri[q * 3 + 2], tri[q * 3 + 1]]))
				else:
					ix.append_array(PackedInt32Array([tri[q * 3], tri[q * 3 + 1], tri[q * 3 + 2]]))
	var c := ALTAR
	var lift := 0.012
	# the gutter round the platform top, filling both ways from the south
	for half: float in [-1.0, 1.0]:
		var pts := PackedVector3Array()
		var ups := PackedVector3Array()
		for i in 33:
			var a := half * PI * float(i) / 32.0
			pts.append(c + Vector3(sin(a) * 1.75, PLAT_TOP - 0.03 + 0.006, cos(a) * 1.75))
			ups.append(Vector3.UP)
		strip.call(pts, ups, 0.125, 0.0, 0.1)
	# four spouts: over the rim, down the drum, across the treads and risers to the ring in the floor
	for q in 4:
		var a := TAU * float(q) / 4.0
		var d := Vector3(sin(a), 0, cos(a))
		var path: Array = [[1.75, PLAT_TOP + 0.004, Vector3.UP], [PLAT_R + 0.085, PLAT_TOP + 0.004, Vector3.UP]]
		path.append([PLAT_R + 0.09, PLAT_TOP, d])
		path.append([PLAT_R + 0.15, DAIS_TOP + 0.02, d])
		path.append([PLAT_R + 0.16, DAIS_TOP + lift, Vector3.UP])
		var y := DAIS_TOP
		for i in range(DAIS.size() - 1, -1, -1):
			var r: float = DAIS[i][0]
			var below: float = float(DAIS[i - 1][1]) if i > 0 else 0.0
			path.append([r - 0.02, y + lift, Vector3.UP])
			path.append([r + lift, y - 0.01, d])
			path.append([r + lift, below + 0.02, d])
			path.append([r + 0.03, below + lift, Vector3.UP])
			y = below
		path.append([6.35, lift, Vector3.UP])
		var total := float(path.size() - 1)
		var from := 0
		while from < path.size() - 1: # one strip per run of equal up vector, so corners stay sharp
			var to := from + 1
			while to < path.size() - 1 and (path[to][2] as Vector3).is_equal_approx(path[from][2] as Vector3) and (path[to + 1][2] as Vector3).is_equal_approx(path[from][2] as Vector3):
				to += 1
			var pts := PackedVector3Array()
			var ups := PackedVector3Array()
			for i in range(from, to + 1):
				pts.append(c + d * float(path[i][0]) + Vector3(0, float(path[i][1]), 0))
				ups.append(path[from][2] if i < to or (path[to][2] as Vector3).is_equal_approx(path[from][2] as Vector3) else path[from][2])
			strip.call(pts, ups, 0.17, lerpf(0.1, 0.45, float(from) / total), lerpf(0.1, 0.45, float(to) / total))
			from = to
	# the ring in the floor round the dais: each quarter fills from the spout it starts at toward the north / south channels
	for q in 4:
		var a0 := TAU * float(q) / 4.0
		for dirn: float in [-1.0, 1.0]:
			var pts := PackedVector3Array()
			var ups := PackedVector3Array()
			for i in 13:
				var a := a0 + dirn * PI * 0.25 * float(i) / 12.0
				pts.append(c + Vector3(sin(a) * 6.35, lift, cos(a) * 6.35))
				ups.append(Vector3.UP)
			strip.call(pts, ups, 0.26, 0.45, 0.6)
	# north to the drain at the idol's feet, south to the drain in the nave
	for run: Array in [[c.z - 6.35, GATE_Z + 2.7], [c.z + 6.35, 5.0]]:
		var pts := PackedVector3Array([Vector3(0, lift, float(run[0])), Vector3(0, lift, lerpf(float(run[0]), float(run[1]), 0.5)), Vector3(0, lift, float(run[1]))])
		strip.call(pts, PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP]), 0.26, 0.6, 1.0)
		_drain(Vector3(0, 0, float(run[1]) + signf(float(run[1]) - float(run[0])) * 0.42))
	channel_mat = shader_mat("blood_channel.gdshader", {"fill": 0.0})
	add_mesh(raw_mesh(v, n, uv, ix, uv2), channel_mat, "BloodChannels")

## Iron grate set in the floor where a channel ends.
func _drain(at: Vector3) -> void:
	k.lathe(&"rit_soot", at + Vector3(0, 0.004, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.46, 0.0)]), 20)
	k.ring(&"rit_iron", at + Vector3(0, 0.02, 0), Vector3.UP, 0.5, 0.045, 20, 6)
	for i in 5:
		var x := -0.32 + 0.16 * float(i)
		var hl := sqrt(maxf(0.46 * 0.46 - x * x, 0.0))
		k.cyl(&"rit_iron", at + Vector3(x, 0.022, -hl), at + Vector3(x, 0.022, hl), 0.022, 0.022, 5, false)

# ---------------------------------------------------------------- runes

func _rune_mat(seed_v: float) -> ShaderMaterial:
	var m := shader_mat("rune_glow.gdshader", {"seed": seed_v})
	rune_mats.append(m)
	return m

## Flat ring of glyphs lying on a surface: `cells` glyphs round, between radii r0 and r1.
func rune_ring(center: Vector3, r0: float, r1: float, cells: int, seed_v: float, node_name: String) -> void:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	var segs := 96
	for i in segs + 1:
		var a := TAU * float(i) / float(segs)
		var d := Vector3(sin(a), 0, cos(a))
		v.append(center + d * r0)
		v.append(center + d * r1)
		n.append(Vector3.UP)
		n.append(Vector3.UP)
		uv.append(Vector2(float(i) / float(segs) * float(cells), 0.0))
		uv.append(Vector2(float(i) / float(segs) * float(cells), 1.0))
	for i in segs:
		var a := i * 2
		ix.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
	add_mesh(raw_mesh(v, n, uv, ix), _rune_mat(seed_v), node_name)

## Upright band of glyphs on a face: from `base` up `height`, `width` wide across `side`, `cells` glyphs tall.
func rune_band(base: Vector3, side: Vector3, up: Vector3, width: float, height: float, cells: int, seed_v: float, node_name: String) -> void:
	var a := base - side * width * 0.5
	var b := base + side * width * 0.5
	var v := PackedVector3Array([a, b, b + up * height, a + up * height])
	var nn := side.cross(up).normalized()
	var n := PackedVector3Array([nn, nn, nn, nn])
	var uv := PackedVector2Array([Vector2(0, 0), Vector2(0, 1), Vector2(cells, 1), Vector2(cells, 0)])
	add_mesh(raw_mesh(v, n, uv, PackedInt32Array([0, 1, 2, 0, 2, 3])), _rune_mat(seed_v), node_name)

func _runes() -> void:
	rune_ring(ALTAR + Vector3(0, PLAT_TOP + 0.006, 0), 0.98, 1.5, 26, 1.0, "PlatformRunes")
	rune_ring(ALTAR + Vector3(0, 0.016, 0), 6.75, 7.4, 64, 4.0, "CircleRunes")

# ---------------------------------------------------------------- air

func _embers() -> void:
	if ember_count <= 0:
		return
	var gp := GPUParticles3D.new()
	gp.name = "Embers"
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(HALF_W - 1.0, 0.4, (Z_S - Z_N) * 0.5 - 1.0)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 30.0
	pm.initial_velocity_min = 0.12
	pm.initial_velocity_max = 0.5
	pm.gravity = Vector3(0, 0.06, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 3.0
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.add_point(0.12, Color(1, 1, 1, 1))
	fade.add_point(0.7, Color(1, 0.5, 0.3, 0.9))
	fade.set_color(fade.get_point_count() - 1, Color(1, 0.2, 0.1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	gp.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.03, 0.03)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(2.6, 0.7, 0.2)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	qm.material = mat
	gp.draw_pass_1 = qm
	gp.amount = ember_count
	gp.lifetime = 14.0
	gp.preprocess = 14.0
	gp.visibility_aabb = AABB(Vector3(-HALF_W, -1, -(Z_S - Z_N) * 0.5 - 2.0), Vector3(HALF_W * 2.0, SPRING + RISE + 2.0, Z_S - Z_N + 4.0))
	gp.position = Vector3(0, 0.6, (Z_S + Z_N) * 0.5)
	hall.add_child(gp)
