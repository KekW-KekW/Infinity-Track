extends Node3D
## Mirror Car (mirror_car_1) part 1: the endless mirrored sky void, built in code after the reference picture of a lone
## industrial door standing on a glass lane in a mirror-flat expanse of sky and cloud.
##   - Sky: res://assets/mirror_car/shaders/mirror_sky.gdshader (lit cumulus, wisps, horizon bands; the lower half is the same
##     sky upside down, so the whole ground reads as a perfect mirror).
##   - Floor: one huge invisible collider + a glass lane (mirror_floor.gdshader) that both follow Space Nomad, so the floor never
##     ends; the seams are in world space and slide underfoot.
##   - The door: a chamfered steel slab with a pink neon ring, green indicator bars, a small window and a barcode label. It is
##     re-placed every frame `door_distance` metres ahead of Space Nomad along the lane, so walking never brings it closer.
##   - Reflections: a mirrored copy of the door and of Space Nomad (same pose and blade, copied bone by bone each frame) stand
##     upside down under the glass. They sit on render layer 2, lit only by a mirrored sun, so their lighting is a true reflection.
## mirror_car_1.gd owns the flow (attack count, rumble, shatter, reveal); this node only builds and animates the void.

const SHADER_DIR := "res://assets/mirror_car/shaders/"
const CLOUD_TEX := "res://assets/lost_city/tex/clouds.png"
const REFLECT_LAYER := 2
const FLOOR_SIZE := 400.0
## Floor seam spacing (also the step used when the far-walking player is shifted back toward the origin).
const SEAM := 4.2
## The door is modelled at 3.5 m and shown larger, so it reads as a monumental gate from far away.
const DOOR_SCALE := 1.7

var door_distance: float = 60.0
var reflection_strength: float = 0.85
var player: CharacterBody3D

var environment: Environment
var sky_mat: ShaderMaterial
var floor_mat: ShaderMaterial
var sun: DirectionalLight3D
var mirror_sun: DirectionalLight3D
var floor_body: StaticBody3D
var floor_mesh: MeshInstance3D
var door: Node3D
var door_mirror: Node3D
var _door_lights: Array[StandardMaterial3D] = []
var _refl: Node3D
var _refl_skel: Skeleton3D
var _src_vis: Node3D # cached player Visual + its skeleton (perf: no per-frame recursive find_child)
var _src_skel: Skeleton3D
var _stress: float = 0.0
var _time: float = 0.0

# ---------------------------------------------------------------- build

func build(p: CharacterBody3D, distance: float, strength: float) -> void:
	player = p
	door_distance = distance
	reflection_strength = strength
	name = "SkyVoid"
	_build_environment()
	_build_lights()
	_build_floor()
	door = _build_door(false)
	door_mirror = _build_door(true)
	follow(0.0)

func _build_environment() -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load(SHADER_DIR + "mirror_sky.gdshader")
	if ResourceLoader.exists(CLOUD_TEX):
		sky_mat.set_shader_parameter("clouds", load(CLOUD_TEX))
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.85
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.0
	environment.glow_enabled = true
	environment.glow_intensity = 0.35
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 1.1
	environment.fog_enabled = false

func _build_lights() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "VoidSun"
	sun.rotation_degrees = Vector3(-52.0, 28.0, 0.0)
	sun.light_color = Color(1.0, 0.98, 0.94)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	sun.light_cull_mask = 0xFFFFF & ~REFLECT_LAYER
	add_child(sun)
	# The same sun seen in the mirror: lights only the reflected copies from below, the way the real image would be lit.
	mirror_sun = DirectionalLight3D.new()
	mirror_sun.name = "MirrorSun"
	mirror_sun.rotation_degrees = Vector3(52.0, 28.0, 0.0)
	mirror_sun.light_color = sun.light_color
	mirror_sun.light_energy = sun.light_energy * 0.9
	mirror_sun.shadow_enabled = false
	mirror_sun.light_cull_mask = REFLECT_LAYER
	mirror_sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(mirror_sun)

func _build_floor() -> void:
	floor_body = StaticBody3D.new()
	floor_body.name = "MirrorGlassFloor"
	floor_body.set_meta("footstep_surface", "glass")
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(240.0, 0.4, 240.0)
	cs.shape = shape
	cs.position = Vector3(0.0, -0.2, 0.0)
	floor_body.add_child(cs)
	add_child(floor_body)
	floor_mat = ShaderMaterial.new()
	floor_mat.shader = load(SHADER_DIR + "mirror_floor.gdshader")
	floor_mat.set_shader_parameter("seam_spacing", SEAM)
	floor_mesh = MeshInstance3D.new()
	floor_mesh.name = "GlassLane"
	var pm := PlaneMesh.new()
	pm.size = Vector2(FLOOR_SIZE, FLOOR_SIZE)
	floor_mesh.mesh = pm
	floor_mesh.material_override = floor_mat
	floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	floor_mesh.position.y = 0.002
	add_child(floor_mesh)

# ---------------------------------------------------------------- the door

func _mat(col: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _glow_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col.darkened(0.2)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.set_meta("base_energy", energy)
	m.roughness = 0.3
	_door_lights.append(m)
	return m

func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, layer: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.layers = layer
	parent.add_child(mi)
	return mi

## A prism from a convex 2D outline (x right, y up), `depth` deep along z, centred on z = 0.
func _prism(outline: PackedVector2Array, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hz := depth * 0.5
	var n := outline.size()
	var c := Vector2.ZERO
	for v in outline:
		c += v
	c /= float(n)
	for face in [1.0, -1.0]:
		var z: float = hz * face
		for i in n:
			var a := outline[i]
			var b := outline[(i + 1) % n]
			var tri: Array = [c, a, b] if face > 0.0 else [c, b, a]
			for v in tri:
				st.set_normal(Vector3(0.0, 0.0, face))
				st.set_uv(Vector2(v.x, -v.y))
				st.add_vertex(Vector3(v.x, v.y, z))
	for i in n:
		var a := outline[i]
		var b := outline[(i + 1) % n]
		var e := (b - a).normalized()
		var nn := Vector3(e.y, -e.x, 0.0)
		var quad := [Vector3(a.x, a.y, hz), Vector3(b.x, b.y, hz), Vector3(b.x, b.y, -hz), Vector3(a.x, a.y, -hz)]
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_normal(nn)
			st.set_uv(Vector2((quad[k] as Vector3).z, (quad[k] as Vector3).y))
			st.add_vertex(quad[k])
	return st.commit()

## Rectangle (w x h, centred at the origin) with its corners cut by `cut` (top) and `cut_b` (bottom), counter-clockwise.
func _chamfer_rect(w: float, h: float, cut: float, cut_b: float) -> PackedVector2Array:
	var x := w * 0.5
	var y := h * 0.5
	return PackedVector2Array([
		Vector2(-x + cut_b, -y), Vector2(x - cut_b, -y), Vector2(x, -y + cut_b), Vector2(x, y - cut),
		Vector2(x - cut, y), Vector2(-x + cut, y), Vector2(-x, y - cut), Vector2(-x, -y + cut_b)])

## Neon tube following a closed outline at depth z (thin boxes along each edge).
func _neon_loop(parent: Node3D, outline: PackedVector2Array, z: float, thick: float, mat: Material, layer: int) -> void:
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var mid := (a + b) * 0.5
		var mi := _box(parent, Vector3(mid.x, mid.y, z), Vector3((b - a).length() + thick, thick, thick), mat, layer)
		mi.rotation.z = (b - a).angle()

func _build_door(mirrored: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "MirrorDoorReflection" if mirrored else "DistantDoor"
	add_child(root)
	var layer := REFLECT_LAYER if mirrored else 1
	root.scale = Vector3(DOOR_SCALE, -DOOR_SCALE if mirrored else DOOR_SCALE, DOOR_SCALE)
	var body := Node3D.new()
	body.position = Vector3(0.0, 1.75, 0.0)
	root.add_child(body)
	# Slab: weathered grey-green steel, top corners cut deep, bottom corners lightly.
	var slab_mi := MeshInstance3D.new()
	slab_mi.mesh = _prism(_chamfer_rect(3.5, 3.5, 0.42, 0.14), 1.1)
	slab_mi.material_override = _mat(Color(0.47, 0.5, 0.46), 0.62, 0.45)
	slab_mi.layers = layer
	body.add_child(slab_mi)
	var front := 0.55
	var groove := _mat(Color(0.2, 0.22, 0.21), 0.7, 0.3)
	var panel := _mat(Color(0.4, 0.43, 0.4), 0.55, 0.5)
	var leaf_mat := _mat(Color(0.36, 0.39, 0.37), 0.5, 0.55)
	# Raised face plates with dark grooves between them (the panel lines in the picture).
	for side in [-1.0, 1.0]:
		var s: float = side
		_box(body, Vector3(s * 1.17, 0.0, front + 0.015), Vector3(0.9, 2.9, 0.03), panel, layer)
		_box(body, Vector3(s * 0.7, 0.0, front + 0.02), Vector3(0.025, 3.0, 0.03), groove, layer)
		_box(body, Vector3(s * 1.17, 0.62, front + 0.035), Vector3(0.86, 0.02, 0.02), groove, layer)
		_box(body, Vector3(s * 1.17, -0.9, front + 0.035), Vector3(0.86, 0.02, 0.02), groove, layer)
	_box(body, Vector3(0.0, 1.5, front + 0.02), Vector3(1.4, 0.025, 0.03), groove, layer)
	_box(body, Vector3(0.0, -1.5, front + 0.02), Vector3(1.4, 0.025, 0.03), groove, layer)
	# The door leaf inside the neon ring: a rounded slab with a small window near the top and a latch plate.
	var leaf := _chamfer_rect(1.0, 2.3, 0.2, 0.2)
	var leaf_mi := MeshInstance3D.new()
	leaf_mi.mesh = _prism(leaf, 0.08)
	leaf_mi.material_override = leaf_mat
	leaf_mi.position = Vector3(0.0, -0.12, front + 0.05)
	leaf_mi.layers = layer
	body.add_child(leaf_mi)
	var glass := _mat(Color(0.12, 0.2, 0.24), 0.08, 0.6)
	glass.emission_enabled = true
	glass.emission = Color(0.3, 0.7, 0.8)
	glass.emission_energy_multiplier = 0.25
	var win := MeshInstance3D.new()
	win.mesh = _prism(_chamfer_rect(0.36, 0.46, 0.08, 0.08), 0.03)
	win.material_override = glass
	win.position = Vector3(0.0, 0.62, front + 0.1)
	win.layers = layer
	body.add_child(win)
	_neon_loop(body, _chamfer_rect(0.44, 0.54, 0.1, 0.1), front + 0.1, 0.03, groove, layer)
	_box(body, Vector3(0.22, -0.25, front + 0.1), Vector3(0.12, 0.42, 0.03), groove, layer)
	_box(body, Vector3(0.0, -0.95, front + 0.1), Vector3(0.6, 0.05, 0.02), groove, layer)
	# Pink neon ring round the leaf, with a darker channel behind it.
	var ring := _chamfer_rect(1.34, 2.66, 0.3, 0.3)
	_neon_loop(body, ring, front + 0.04, 0.12, groove, layer)
	_neon_loop(body, ring, front + 0.1, 0.055, _glow_mat(Color(1.0, 0.42, 0.88), 3.2), layer)
	# Indicator lights: green bars above and below, green lamps left, yellow lamps right.
	var green := _glow_mat(Color(0.35, 1.0, 0.45), 2.6)
	var yellow := _glow_mat(Color(1.0, 0.85, 0.25), 2.2)
	_box(body, Vector3(0.0, 1.55, front + 0.04), Vector3(0.62, 0.1, 0.05), green, layer)
	_box(body, Vector3(0.0, -1.62, front + 0.04), Vector3(0.62, 0.1, 0.05), green, layer)
	for k in 2:
		_box(body, Vector3(-0.86, -0.15 - k * 0.36, front + 0.04), Vector3(0.12, 0.2, 0.05), green, layer)
	_box(body, Vector3(0.86, -0.1, front + 0.04), Vector3(0.1, 0.16, 0.05), yellow, layer)
	_box(body, Vector3(1.0, -0.42, front + 0.04), Vector3(0.14, 0.12, 0.05), yellow, layer)
	_box(body, Vector3(-1.2, -0.95, front + 0.04), Vector3(0.24, 0.16, 0.03), groove, layer)
	# Barcode label, bottom right.
	_box(body, Vector3(1.22, -1.42, front + 0.035), Vector3(0.5, 0.16, 0.01), _mat(Color(0.86, 0.86, 0.8), 0.8, 0.0), layer)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var bx := 1.0
	while bx < 1.44:
		var w := rng.randf_range(0.006, 0.02)
		_box(body, Vector3(bx, -1.42, front + 0.042), Vector3(w, 0.12, 0.005), _mat(Color(0.08, 0.08, 0.08), 0.8, 0.0), layer)
		bx += w + rng.randf_range(0.006, 0.016)
	# Bolts along the frame edge.
	var bolt := _mat(Color(0.3, 0.32, 0.3), 0.5, 0.7)
	for k in 6:
		var by := -1.4 + k * 0.56
		for side in [-1.0, 1.0]:
			_box(body, Vector3(side * 1.66, by, front + 0.02), Vector3(0.05, 0.05, 0.03), bolt, layer)
	return root

# ---------------------------------------------------------------- Space Nomad's reflection

## Copies the player's visual (with the equipped blade) once; update_reflection() then mirrors its pose under the glass.
func setup_reflection() -> void:
	if player == null or not is_instance_valid(player) or not is_inside_tree():
		return
	var vis := player.get_node_or_null("Visual") as Node3D
	if vis == null:
		return
	_src_vis = null
	_src_skel = null
	_refl = vis.duplicate(0) as Node3D # no scripts, signals or groups: a pure picture of the model
	for n in _refl.find_children("*", "AnimationPlayer", true, false):
		n.free()
	for n in _refl.find_children("*", "AnimationTree", true, false):
		n.free()
	for gi in _refl.find_children("*", "GeometryInstance3D", true, false):
		var g := gi as GeometryInstance3D
		g.layers = REFLECT_LAYER
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.transparency = clampf(1.0 - reflection_strength, 0.0, 1.0)
	for l in _refl.find_children("*", "Light3D", true, false):
		(l as Light3D).light_cull_mask = REFLECT_LAYER
		(l as Light3D).shadow_enabled = false
	_refl.name = "NomadReflection"
	add_child(_refl)
	_refl_skel = _refl.find_child("Skeleton3D", true, false) as Skeleton3D
	_refl.visible = reflection_strength > 0.01

func update_reflection() -> void:
	if _refl == null or not is_instance_valid(_refl) or player == null:
		return
	if _src_vis == null or not is_instance_valid(_src_vis):
		_src_vis = player.get_node_or_null("Visual") as Node3D
		_src_skel = null
	var vis := _src_vis
	if vis == null:
		return
	var flip := Transform3D(Basis.from_scale(Vector3(1.0, -1.0, 1.0)), Vector3.ZERO)
	_refl.global_transform = flip * vis.global_transform
	if _src_skel == null or not is_instance_valid(_src_skel):
		_src_skel = vis.find_child("Skeleton3D", true, false) as Skeleton3D
	var src := _src_skel
	if src == null or _refl_skel == null:
		return
	for i in mini(src.get_bone_count(), _refl_skel.get_bone_count()):
		_refl_skel.set_bone_pose_position(i, src.get_bone_pose_position(i))
		_refl_skel.set_bone_pose_rotation(i, src.get_bone_pose_rotation(i))
		_refl_skel.set_bone_pose_scale(i, src.get_bone_pose_scale(i))

# ---------------------------------------------------------------- per frame

## Keeps the floor under Space Nomad and the door `door_distance` ahead of them, whatever they do.
func follow(delta: float) -> void:
	_time += delta
	var pp := player.global_position if player != null else Vector3.ZERO
	floor_body.position = Vector3(pp.x, 0.0, pp.z)
	floor_mesh.position = Vector3(pp.x, 0.002, pp.z)
	floor_mat.set_shader_parameter("player_pos", pp)
	var shake := Vector3.ZERO
	if _stress > 0.0:
		shake = Vector3(sin(_time * 53.0), sin(_time * 41.0 + 1.3) * 0.5, 0.0) * 0.06 * _stress * _stress
	var dp := Vector3(0.0, 0.0, pp.z - door_distance) + shake
	door.position = dp
	door_mirror.position = dp
	if _stress > 0.3:
		var on := 1.0 if fmod(_time * (8.0 + _stress * 14.0), 1.0) > _stress * 0.35 else 0.15
		for m in _door_lights:
			m.emission_energy_multiplier = float(m.get_meta("base_energy", 2.5)) * on
	update_reflection()
	# Very long walks: slide everything back by whole seam steps (invisible: the door follows anyway).
	if player != null and absf(pp.z) > 600.0:
		var shift := snappedf(pp.z, SEAM)
		player.global_position.z -= shift

## 0..1 while the illusion rumbles: the sky dims, panes flicker with cracks, the door shakes and its lights stutter.
func set_stress(v: float) -> void:
	_stress = clampf(v, 0.0, 1.0)
	sky_mat.set_shader_parameter("stress", _stress)
	floor_mat.set_shader_parameter("stress", _stress)

func reflection_node() -> Node3D:
	return _refl
