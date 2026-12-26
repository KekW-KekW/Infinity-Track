extends Node3D
## Gore of the Ritual Room: cuts creature parts for real (ritual_slicer.gd), throws blood that flies, lands as stains,
## runs down walls and gathers in pools, soaks the creature and the butcher, spatters the camera glass and tumbles the
## cut-off parts across the floor.
##
##   var gore := Gore.new(); car.add_child(gore); gore.setup(hud_layer)
##   var info := gore.sever(creature, [{part, plane, mask, children}], "Tail")   -> {chunk, pos, normal, radius}
##   gore.burst(pos, dir, count, speed, spread_deg)      a spray of drops
##   gore.jet(node, local_pos, local_dir, seconds, rate, speed, spread_deg)   an arterial jet that pulses, then drips
##   gore.spray(origin, dir, count, cone_deg, reach)     stains thrown onto whatever stands in the way
##   gore.pool(ground_pos, radius)                       a pool that spreads
##   gore.launch(info.chunk, velocity, spin)             the cut-off part flies, bounces and comes to rest

const Slicer := preload("res://scripts/ritual_slicer.gd")
const Chamber := preload("res://scripts/ritual_chamber_builder.gd")
const SH := "res://assets/ritual_car/shaders/"

signal chunk_landed(pos: Vector3, speed: float)

@export_group("Blood Drops")
## Most drops in the air at once.
@export var max_droplets: int = 1600
@export var droplet_gravity: float = 11.5
@export var droplet_drag: float = 0.3
## Radius of a middling drop (m).
@export var droplet_size: float = 0.034
## How much a fast drop is drawn out along its path.
@export var droplet_streak: float = 0.55
@export var blood_color: Color = Color(0.5, 0.012, 0.028)
## Glow that keeps flying blood readable in the dark hall.
@export var blood_glow: float = 0.6
@export_group("Stains")
## Most stains on floor, steps and platform. When full, new blood only widens the stains already there.
@export var max_stains: int = 260
## One stain per floor cell of this size (m); more blood landing in the cell widens it.
@export var stain_cell: float = 0.3
## Width of a fresh stain and the most it can grow to (m).
@export var stain_size: Vector2 = Vector2(0.2, 0.75)
## Most stains on walls and props, each with its run of drips.
@export var max_surface_stains: int = 90
@export var drip_length: Vector2 = Vector2(0.35, 1.5)
@export var drip_time: float = 5.0
@export_group("Pools")
@export var max_pools: int = 26
## Seconds a pool takes to spread to its full width.
@export var pool_grow_time: float = 10.0
@export_group("Severed Parts")
@export var chunk_gravity: float = 15.0
@export var chunk_bounce: float = 0.3
@export var chunk_friction: float = 5.5
## Blood a flying part trails (drops per second).
@export var chunk_trail_rate: float = 55.0
@export_group("Soak")
## Speed the blood runs down the creature from a wound (m/s).
@export var run_speed: float = 0.1
@export_group("Camera Glass")
## Splats of blood thrown onto the camera glass by a cut of ordinary strength (0 = none), and the most on it at once.
@export var lens_splats_per_cut: float = 1.6
@export var lens_splats_max: int = 7
## Size of a lens splat (share of the screen height, smallest and largest).
@export var lens_splat_size: Vector2 = Vector2(0.2, 0.44)
## Seconds a lens splat stays (shortest and longest) and the share of that time it spends fading away.
@export var lens_splat_life: Vector2 = Vector2(3.2, 5.5)
@export var lens_fade_share: float = 0.5
## How far a lens splat runs down the glass over its life (share of its own height).
@export var lens_run: float = 0.5
## How far out from the middle of the screen the splats land (0 = anywhere, 1 = only at the very rim).
@export_range(0.0, 1.0) var lens_keep_clear: float = 0.8
## Strength of the red pulse round the border of the screen on a cut (0 = none).
@export var lens_flash: float = 1.0

var textures_ready: bool = false
var stains_made: int = 0
var chunks: Array = []

var _rng := RandomNumberGenerator.new()
var _task: int = -1
var _stop_paint: bool = false
var _images: Dictionary = {}
var _tex: Dictionary = {} # kind -> Array of [albedo, normal]
var _orm: ImageTexture

# drops
var _d_pos := PackedVector3Array()
var _d_vel := PackedVector3Array()
var _d_size := PackedFloat32Array()
var _d_n: int = 0
var _mm: MultiMesh
var _mm_node: MultiMeshInstance3D

var _stain_root: Node3D
var _chunk_root: Node3D
var _cells: Dictionary = {} # Vector2i -> Decal
var _surface_stains: int = 0
var _drips: Array = [] # [decal, top, normal, len_now, len_to, width]
var _pools: Array = [] # [decal, pos, r_now, r_to]
var _jets: Array = []
var _sprays: Array = []
var _soaks: Array = []
var _puffs: Array[GPUParticles3D] = []
var _puff_next: int = 0
var _flesh: Dictionary = {} # creature instance id -> flesh material
var _dead_mats: Dictionary = {}
var _spatter_mat: ShaderMaterial
var _spatter_amount: float = 0.0
var _spatter_to: float = 0.0
var _screen: ColorRect
var _screen_mat: ShaderMaterial
var _screen_flash: float = 0.0
var _lens_root: Control
var _lens_shader: Shader
var _lens: Array = [] # each {node, mat, age, life, run}
var _exclude: Array[RID] = []

## A creature's (or cut-off part's) blood: the overlay material and the wounds it shows.
class Soak:
	var mat: ShaderMaterial
	var space: Node3D
	var pos := PackedVector3Array()
	var par := PackedVector3Array()
	var run_to := PackedFloat32Array()
	var spatter: float = 0.0
	var spatter_to: float = 0.0

## A cut-off part in flight or at rest.
class Chunk:
	var node: Node3D
	var vel := Vector3.ZERO
	var spin_axis := Vector3.RIGHT
	var spin: float = 0.0
	var half := Vector3.ONE * 0.1 # half extents of its box, in its own space
	var mid := Vector3.ZERO
	var thin := Vector3.UP
	var grounded: bool = false
	var settled: bool = false
	var bleeds: bool = true
	var trail: float = 0.0
	var trail_left: float = 1.6
	var cut_pos := Vector3.ZERO # middle of the cut face, in its own space
	var cut_dir := Vector3.DOWN
	var smear_from := Vector3.ZERO
	var pooled: bool = false
	var radius: float = 0.1

# ---------------------------------------------------------------------------------------------------- set-up

func setup(hud: CanvasLayer = null) -> void:
	_rng.seed = 90210
	_stain_root = Node3D.new()
	_stain_root.name = "Stains"
	add_child(_stain_root)
	_chunk_root = Node3D.new()
	_chunk_root.name = "SeveredParts"
	add_child(_chunk_root)
	_build_droplets()
	_build_puffs()
	_build_screen(hud)
	var orm := Image.create(4, 4, false, Image.FORMAT_RGB8)
	orm.fill(Color(1.0, 0.07, 0.0))
	_orm = ImageTexture.create_from_image(orm)
	# the stain pictures are painted on a worker thread while the player walks up the hall
	_task = WorkerThreadPool.add_task(_paint_textures.bind(_rng.randi()))

## The room is being left: let the painting job finish its picture and hand its thread back before this node goes.
func _exit_tree() -> void:
	_stop_paint = true
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

## Blocks until the stain pictures are painted (a fraction of a second; called when the rite begins).
func ensure_ready() -> void:
	if textures_ready:
		return
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	for kind: String in _images:
		var list := []
		for pair: Array in _images[kind]:
			list.append([ImageTexture.create_from_image(pair[0]), ImageTexture.create_from_image(pair[1])])
		_tex[kind] = list
	_images.clear()
	textures_ready = true

## Colliders rays must pass through (the player).
func exclude(rid: RID) -> void:
	_exclude.append(rid)

func _build_droplets() -> void:
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 7
	sm.rings = 4
	var m := StandardMaterial3D.new()
	m.albedo_color = blood_color
	m.roughness = 0.12
	m.metallic = 0.0
	m.metallic_specular = 0.8
	m.emission_enabled = true
	m.emission = blood_color
	m.emission_energy_multiplier = blood_glow
	sm.material = m
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = sm
	_mm.instance_count = max_droplets
	_mm.visible_instance_count = 0
	_mm_node = MultiMeshInstance3D.new()
	_mm_node.name = "BloodDrops"
	_mm_node.multimesh = _mm
	_mm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mm_node.custom_aabb = AABB(Vector3(-Chamber.HALF_W, -1.0, Chamber.Z_N), Vector3(Chamber.HALF_W * 2.0, 18.0, Chamber.Z_S - Chamber.Z_N))
	add_child(_mm_node)
	_d_pos.resize(max_droplets)
	_d_vel.resize(max_droplets)
	_d_size.resize(max_droplets)

func _build_puffs() -> void:
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 64
	gt.height = 64
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.albedo_texture = gt
	dm.albedo_color = Color(0.5, 0.025, 0.04, 0.55)
	dm.vertex_color_use_as_albedo = true
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dm.billboard_keep_scale = true
	dm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.5)
	quad.material = dm
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(0.6, 0.5, 0.5, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.25))
	grow.add_point(Vector2(0.35, 0.8))
	grow.add_point(Vector2(1.0, 1.0))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	for i in 6:
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.08
		pm.direction = Vector3(0, 0, -1)
		pm.spread = 42.0
		pm.initial_velocity_min = 0.7
		pm.initial_velocity_max = 3.2
		pm.gravity = Vector3(0, -1.4, 0)
		pm.damping_min = 2.2
		pm.damping_max = 3.4
		pm.scale_min = 0.5
		pm.scale_max = 1.5
		pm.scale_curve = grow_tex
		pm.color_ramp = ramp
		var gp := GPUParticles3D.new()
		gp.name = "Mist%d" % i
		gp.amount = 26
		gp.lifetime = 0.75
		gp.one_shot = true
		gp.explosiveness = 0.92
		gp.emitting = false
		gp.process_material = pm
		gp.draw_pass_1 = quad
		gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gp.visibility_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))
		add_child(gp)
		_puffs.append(gp)

func _build_screen(hud: CanvasLayer) -> void:
	if hud == null:
		return
	_screen_mat = ShaderMaterial.new()
	_screen_mat.shader = load(SH + "screen_blood.gdshader")
	_screen = ColorRect.new()
	_screen.name = "CameraGlassPulse"
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.material = _screen_mat
	_screen.visible = false
	hud.add_child(_screen)
	hud.move_child(_screen, 0)
	_lens_shader = load(SH + "lens_blood.gdshader")
	_lens_root = Control.new()
	_lens_root.name = "CameraGlassBlood"
	_lens_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lens_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_lens_root)
	hud.move_child(_lens_root, 0)

# ---------------------------------------------------------------------------------------------------- stain pictures

const TEX := 192

## Soft round brush the stains are stamped with.
static func _brush(size: int) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := size * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - half, y + 0.5 - half).length() / half
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * a * (3.0 - 2.0 * a)))
	return img

static func _stamp(img: Image, brush: Image, at: Vector2, radius: float) -> void:
	var w := maxi(int(radius * 2.0 / 0.52), 2) # the brush reaches half strength at about half its radius
	var b := brush.duplicate() as Image
	b.resize(w, w, Image.INTERPOLATE_BILINEAR)
	img.blend_rect(b, Rect2i(0, 0, w, w), Vector2i(int(at.x - w * 0.5), int(at.y - w * 0.5)))

## A run of shrinking stamps from `a` to `b`: a spike, a streak or a drawn-out drop.
static func _streak(img: Image, brush: Image, a: Vector2, b: Vector2, r0: float, r1: float) -> void:
	var steps := maxi(int(a.distance_to(b) / maxf(minf(r0, r1) * 0.9, 0.6)), 1)
	for i in steps + 1:
		var t := float(i) / steps
		_stamp(img, brush, a.lerp(b, t), lerpf(r0, r1, t))

func _paint_textures(seed_v: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var brush := _brush(48)
	var s := float(TEX)
	var out := {"splat": [], "spray": [], "pool": [], "drip": [], "smear": []}
	for k in 4: # a blot with spikes thrown out of it and satellite drops
		if _stop_paint:
			return
		var img := Image.create(TEX, TEX, false, Image.FORMAT_RGBA8)
		var mid := Vector2(s, s) * 0.5
		for i in rng.randi_range(5, 8):
			_stamp(img, brush, mid + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * s * 0.09, s * rng.randf_range(0.07, 0.13))
		for i in rng.randi_range(8, 13):
			var a := rng.randf() * TAU
			var dir := Vector2(cos(a), sin(a))
			var reach := s * rng.randf_range(0.24, 0.44)
			_streak(img, brush, mid + dir * s * 0.08, mid + dir * reach, s * rng.randf_range(0.03, 0.05), s * 0.008)
			if rng.randf() < 0.75:
				_stamp(img, brush, mid + dir * minf(reach + s * rng.randf_range(0.02, 0.06), s * 0.47), s * rng.randf_range(0.012, 0.028))
		for i in rng.randi_range(14, 26):
			var a2 := rng.randf() * TAU
			var rr := s * (0.12 + 0.34 * sqrt(rng.randf()))
			_stamp(img, brush, mid + Vector2(cos(a2), sin(a2)) * rr, s * rng.randf_range(0.007, 0.022))
		(out["splat"] as Array).append(_finish(img))
	for k in 3: # a fan of drawn-out drops flung away from the bottom edge
		if _stop_paint:
			return
		var img2 := Image.create(TEX, TEX, false, Image.FORMAT_RGBA8)
		var from := Vector2(s * 0.5, s * 0.9)
		for i in rng.randi_range(3, 5):
			_stamp(img2, brush, from + Vector2(rng.randf_range(-1, 1) * s * 0.06, -rng.randf() * s * 0.08), s * rng.randf_range(0.04, 0.075))
		for i in rng.randi_range(46, 70):
			var a3 := -PI * 0.5 + rng.randf_range(-0.55, 0.55) * (0.4 + 0.6 * rng.randf())
			var dir2 := Vector2(cos(a3), sin(a3))
			var dist := s * (0.08 + 0.74 * pow(rng.randf(), 0.8))
			var p := from + dir2 * dist
			if p.x < s * 0.04 or p.x > s * 0.96 or p.y < s * 0.04:
				continue
			var r := s * rng.randf_range(0.008, 0.03) * (1.1 - dist / s)
			_streak(img2, brush, p, p + dir2 * r * rng.randf_range(1.5, 4.5), r, r * 0.4)
		(out["spray"] as Array).append(_finish(img2))
	for k in 2: # a pool with a lobed edge
		if _stop_paint:
			return
		var img3 := Image.create(TEX, TEX, false, Image.FORMAT_RGBA8)
		var mid3 := Vector2(s, s) * 0.5
		for i in 12:
			_stamp(img3, brush, mid3 + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * s * 0.13, s * rng.randf_range(0.14, 0.2))
		var lobes := rng.randi_range(9, 13)
		for i in lobes:
			var a4 := TAU * float(i) / lobes + rng.randf_range(-0.2, 0.2)
			_stamp(img3, brush, mid3 + Vector2(cos(a4), sin(a4)) * s * rng.randf_range(0.26, 0.34), s * rng.randf_range(0.06, 0.11))
		for i in 8:
			var a5 := rng.randf() * TAU
			_stamp(img3, brush, mid3 + Vector2(cos(a5), sin(a5)) * s * rng.randf_range(0.4, 0.46), s * rng.randf_range(0.008, 0.02))
		(out["pool"] as Array).append(_finish(img3, true))
	for k in 3: # a smear along the top edge and runs hanging from it, each ending in a bead
		if _stop_paint:
			return
		var img4 := Image.create(TEX, TEX, false, Image.FORMAT_RGBA8)
		var runs := rng.randi_range(4, 7)
		for i in runs:
			var x := s * (0.12 + 0.76 * (float(i) + rng.randf_range(0.2, 0.8)) / runs)
			var top := s * rng.randf_range(0.04, 0.1)
			var bottom := s * rng.randf_range(0.3, 0.93)
			var r2 := s * rng.randf_range(0.012, 0.024)
			var wob := rng.randf_range(-1, 1) * s * 0.02
			_streak(img4, brush, Vector2(x, top), Vector2(x + wob, bottom), r2, r2 * 0.75)
			_stamp(img4, brush, Vector2(x + wob, bottom), r2 * 1.7)
			_stamp(img4, brush, Vector2(x, top), s * rng.randf_range(0.03, 0.06))
		(out["drip"] as Array).append(_finish(img4))
	for k in 2: # drag marks
		if _stop_paint:
			return
		var img5 := Image.create(TEX, TEX, false, Image.FORMAT_RGBA8)
		for i in rng.randi_range(9, 14):
			var x2 := s * rng.randf_range(0.28, 0.72)
			var y0 := s * rng.randf_range(0.04, 0.3)
			var y1 := s * rng.randf_range(0.6, 0.96)
			var r3 := s * rng.randf_range(0.012, 0.04)
			_streak(img5, brush, Vector2(x2, y0), Vector2(x2 + rng.randf_range(-1, 1) * s * 0.05, y1), r3 * 0.5, r3)
		(out["smear"] as Array).append(_finish(img5))
	_images = out

## Turns the stamped field into the finished pair: hard-edged wet blood (albedo + alpha) and its swollen edge (normal map).
## `lying` = a pool: dark and level all over, with only a narrow raised edge.
static func _finish(img: Image, lying: bool = false) -> Array:
	var w := img.get_width()
	var h := img.get_height()
	var data := img.get_data()
	var lut_a := PackedByteArray()
	var lut_r := PackedByteArray()
	var lut_g := PackedByteArray()
	var lut_b := PackedByteArray()
	var lut_h := PackedFloat32Array()
	lut_a.resize(256)
	lut_r.resize(256)
	lut_g.resize(256)
	lut_b.resize(256)
	lut_h.resize(256)
	for i in 256:
		var f := float(i) / 255.0
		lut_a[i] = int(smoothstep(0.4, 0.5, f) * 255.0)
		var deep := smoothstep(0.5, 0.95, f) if not lying else smoothstep(0.48, 0.6, f)
		var col := Color(0.52, 0.02, 0.035).lerp(Color(0.2, 0.0, 0.012), deep)
		if lying:
			col = Color(0.36, 0.01, 0.022).lerp(Color(0.15, 0.0, 0.009), deep)
		lut_r[i] = int(col.r * 255.0)
		lut_g[i] = int(col.g * 255.0)
		lut_b[i] = int(col.b * 255.0)
		lut_h[i] = smoothstep(0.38, 0.7, f) if not lying else smoothstep(0.4, 0.54, f) * 0.5
	var height := PackedFloat32Array()
	height.resize(w * h)
	for i in w * h:
		var a := data[i * 4 + 3]
		height[i] = lut_h[a]
		data[i * 4] = lut_r[a]
		data[i * 4 + 1] = lut_g[a]
		data[i * 4 + 2] = lut_b[a]
		data[i * 4 + 3] = lut_a[a]
	var nrm := PackedByteArray()
	nrm.resize(w * h * 3)
	for y in h:
		var y0 := maxi(y - 1, 0) * w
		var y1 := mini(y + 1, h - 1) * w
		var row := y * w
		for x in w:
			var dx := (height[row + maxi(x - 1, 0)] - height[row + mini(x + 1, w - 1)]) * 2.2
			var dy := (height[y0 + x] - height[y1 + x]) * 2.2
			var inv := 1.0 / sqrt(dx * dx + dy * dy + 1.0)
			var o := (row + x) * 3
			nrm[o] = int((dx * inv * 0.5 + 0.5) * 255.0)
			nrm[o + 1] = int((dy * inv * 0.5 + 0.5) * 255.0)
			nrm[o + 2] = int((inv * 0.5 + 0.5) * 255.0)
	var albedo := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)
	albedo.generate_mipmaps()
	var normal := Image.create_from_data(w, h, false, Image.FORMAT_RGB8, nrm)
	normal.generate_mipmaps()
	return [albedo, normal]

# ---------------------------------------------------------------------------------------------------- cutting

func _flesh_for(creature: Node3D) -> ShaderMaterial:
	var id := creature.get_instance_id()
	if not _flesh.has(id):
		var m := ShaderMaterial.new()
		m.shader = load(SH + "flesh_cap.gdshader")
		_flesh[id] = m
	return _flesh[id]

## Sets what a creature is made of inside: bone (0..1), jelly (0..1) and the tint the creature is shown with.
func set_flesh(creature: Node3D, bone: float, jelly: float, ambient: Color) -> void:
	var m := _flesh_for(creature)
	m.set_shader_parameter("bone_amount", bone)
	m.set_shader_parameter("jelly", jelly)
	m.set_shader_parameter("ambient_tint", Vector3(ambient.r, ambient.g, ambient.b))

## The creature's own material, copied for parts that no longer belong to it (they must not flash when it is hit again).
func _dead_mat(creature: Node3D) -> Material:
	var id := creature.get_instance_id()
	if not _dead_mats.has(id):
		var src := creature.get("mat") as ShaderMaterial
		var m := src.duplicate() as ShaderMaterial
		m.set_shader_parameter("flash", 0.0)
		_dead_mats[id] = m
	return _dead_mats[id]

func _cap(parent: Node3D, arr: Array, flesh: ShaderMaterial, xf: Transform3D = Transform3D.IDENTITY) -> MeshInstance3D:
	if arr.is_empty():
		return null
	var mi := MeshInstance3D.new()
	mi.name = "CutFace"
	mi.mesh = Slicer.to_mesh(arr)
	var m := flesh.duplicate() as ShaderMaterial
	m.set_shader_parameter("seed", _rng.randf() * 20.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("cut_face", true)
	parent.add_child(mi)
	mi.transform = xf
	# the fresh face drowns in its own blood over the next seconds
	var tw := mi.create_tween()
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("ooze", v), 0.0, 0.62, 7.0)
	return mi

## Cuts a creature. `pieces` = [{part: MeshInstance3D, plane: Plane in the part's own space, mask: PackedByteArray (optional:
## only these vertices' pieces are cut), loose_rest: bool (unmasked pieces leave whole instead of staying),
## children: bool (the part's child nodes leave with the cut-off half)}]. The halves on the planes' positive sides become one
## loose part. Returns {} when nothing was cut, else {chunk: Chunk, pos, normal (world, pointing at the cut-off half),
## radius (world), part}.
func sever(creature: Node3D, pieces: Array, label: String) -> Dictionary:
	var flesh := _flesh_for(creature)
	var made := []
	for pc: Dictionary in pieces:
		var part := pc.get("part") as MeshInstance3D
		if part == null or part.mesh == null or not part.is_inside_tree():
			continue
		var cut := Slicer.slice(part.mesh.surface_get_arrays(0), pc["plane"], pc.get("mask", PackedByteArray()), bool(pc.get("loose_rest", false)))
		if (cut["pos"] as Array).is_empty():
			continue
		made.append([pc, cut])
	if made.is_empty():
		return {}
	var first_part := (made[0][0] as Dictionary)["part"] as MeshInstance3D
	var first_cut: Dictionary = made[0][1]
	var node := Node3D.new()
	node.name = "Severed" + label
	_chunk_root.add_child(node)
	node.global_transform = first_part.global_transform * Transform3D(Basis.IDENTITY, Slicer.centroid(first_cut["pos"]))
	var dead := _dead_mat(creature)
	var wound_pos := first_part.global_position
	var wound_n := Vector3.UP
	var wound_r := 0.1
	var found := false
	var best_area := 0.0
	for m: Array in made:
		var pc2: Dictionary = m[0]
		var cut2: Dictionary = m[1]
		var part2 := pc2["part"] as MeshInstance3D
		var plane: Plane = pc2["plane"]
		var loose := MeshInstance3D.new()
		loose.name = String(part2.name)
		loose.mesh = Slicer.to_mesh(cut2["pos"])
		loose.material_override = dead
		node.add_child(loose)
		loose.global_transform = part2.global_transform
		_cap(loose, cut2["cap_pos"], flesh)
		if bool(pc2.get("children", false)):
			for ch in part2.get_children():
				if ch.has_meta("cut_face"):
					continue
				var keep := (ch as Node3D).global_transform
				part2.remove_child(ch)
				node.add_child(ch)
				(ch as Node3D).global_transform = keep
				for mi: MeshInstance3D in _meshes_under(ch):
					if not mi.has_meta("cut_face"):
						mi.material_override = dead
		if (cut2["neg"] as Array).is_empty():
			part2.visible = false
		else:
			part2.mesh = Slicer.to_mesh(cut2["neg"])
			_cap(part2, cut2["cap_neg"], flesh)
		var loops: Array = cut2["loops"]
		if not loops.is_empty():
			# the widest ring of all the pieces is the wound the blood comes from
			var lp: Dictionary = loops[0]
			var sc := part2.global_transform.basis.get_scale().x
			var area := float(lp["area"]) * sc * sc
			if not found or area > best_area:
				found = true
				best_area = area
				wound_pos = part2.global_transform * (lp["cen"] as Vector3)
				wound_n = (part2.global_transform.basis * plane.normal).normalized()
				wound_r = float(lp["radius"]) * sc
	var ch2 := Chunk.new()
	ch2.node = node
	var bb := _bounds_in(node)
	ch2.half = bb.size * 0.5
	ch2.mid = bb.get_center()
	ch2.thin = Vector3.RIGHT if (ch2.half.x <= ch2.half.y and ch2.half.x <= ch2.half.z) else (Vector3.UP if ch2.half.y <= ch2.half.z else Vector3.BACK)
	ch2.cut_pos = node.global_transform.affine_inverse() * wound_pos
	ch2.cut_dir = (node.global_transform.basis.inverse() * -wound_n).normalized()
	ch2.radius = wound_r
	return {"chunk": ch2, "pos": wound_pos, "normal": wound_n, "radius": wound_r, "part": first_part}

func _meshes_under(n: Node) -> Array:
	var out := []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.find_children("*", "MeshInstance3D", true, false):
		out.append(c)
	return out

## Box round everything under `node`, in its own space.
func _bounds_in(node: Node3D) -> AABB:
	var inv := node.global_transform.affine_inverse()
	var bb := AABB()
	var first := true
	for mi: MeshInstance3D in _meshes_under(node):
		if mi.mesh == null or mi.has_meta("cut_face"):
			continue
		var xf := inv * mi.global_transform
		var mb := mi.mesh.get_aabb()
		for i in 8:
			var p := xf * mb.get_endpoint(i)
			if first:
				bb = AABB(p, Vector3.ZERO)
				first = false
			else:
				bb = bb.expand(p)
	if first:
		bb = AABB(Vector3.ONE * -0.05, Vector3.ONE * 0.1)
	return bb

# ---------------------------------------------------------------------------------------------------- flying blood

func _add_drop(p: Vector3, v: Vector3, size: float) -> void:
	if _d_n >= max_droplets:
		return
	_d_pos[_d_n] = p
	_d_vel[_d_n] = v
	_d_size[_d_n] = size
	_d_n += 1

static func _cone(rng: RandomNumberGenerator, dir: Vector3, spread_deg: float) -> Vector3:
	var d := dir.normalized()
	var x := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
	var y := d.cross(x)
	var ang := deg_to_rad(spread_deg) * sqrt(rng.randf())
	var az := rng.randf() * TAU
	return (d * cos(ang) + (x * cos(az) + y * sin(az)) * sin(ang)).normalized()

## A spray of drops from `pos` along `dir`.
func burst(pos: Vector3, dir: Vector3, count: int, speed: Vector2, spread_deg: float, size_mult: float = 1.0) -> void:
	for i in count:
		var d := _cone(_rng, dir, spread_deg)
		var sz := droplet_size * size_mult * (0.45 + 1.9 * pow(_rng.randf(), 2.4)) # mostly fine drops, a few heavy gobs
		_add_drop(pos + d * _rng.randf() * 0.06, d * _rng.randf_range(speed.x, speed.y), sz)

## An artery: pulses hard for `seconds` from a point on `node`, weakening, then drips for a while.
func jet(node: Node3D, local_pos: Vector3, local_dir: Vector3, seconds: float, rate: float, speed: float, spread_deg: float, drip_seconds: float = 8.0) -> void:
	_jets.append({"node": node, "pos": local_pos, "dir": local_dir.normalized(), "t": 0.0, "dur": seconds, "rate": rate, "speed": speed,
		"spread": spread_deg, "acc": 0.0, "drip": drip_seconds, "phase": _rng.randf()})

## Mist thrown off a cut.
func puff(pos: Vector3, dir: Vector3) -> void:
	var gp := _puffs[_puff_next % _puffs.size()]
	_puff_next += 1
	var d := dir.normalized()
	gp.global_transform = Transform3D(Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT), pos)
	gp.restart()
	gp.emitting = true

func _update_jets(delta: float) -> void:
	for i in range(_jets.size() - 1, -1, -1):
		var j: Dictionary = _jets[i]
		var node := j["node"] as Node3D
		if node == null or not is_instance_valid(node) or not node.is_inside_tree():
			_jets.remove_at(i)
			continue
		var t: float = float(j["t"]) + delta
		j["t"] = t
		var dur: float = j["dur"]
		var xf := node.global_transform
		var pos := xf * (j["pos"] as Vector3)
		var dir := (xf.basis * (j["dir"] as Vector3)).normalized()
		if t <= dur:
			var fall := exp(-2.6 * t / dur)
			var beat := pow(maxf(sin(TAU * (2.7 * t + float(j["phase"]))), 0.0), 2.0) # a racing heart
			var acc: float = float(j["acc"]) + float(j["rate"]) * fall * (0.45 + 0.75 * beat) * delta
			var n := int(acc)
			j["acc"] = acc - n
			var sp: float = float(j["speed"]) * (0.45 + 0.55 * fall) * (0.6 + 0.5 * beat)
			for k in n:
				var d := _cone(_rng, dir, float(j["spread"]))
				_add_drop(pos + d * 0.02, d * sp * _rng.randf_range(0.7, 1.15) + Vector3(0, 0.4, 0), droplet_size * _rng.randf_range(0.5, 1.35))
		elif t <= dur + float(j["drip"]):
			var acc2: float = float(j["acc"]) + lerpf(9.0, 1.5, (t - dur) / float(j["drip"])) * delta
			if acc2 >= 1.0:
				acc2 -= 1.0
				_add_drop(pos, dir * 0.25 + Vector3(_rng.randf_range(-0.15, 0.15), 0.0, _rng.randf_range(-0.15, 0.15)), droplet_size * _rng.randf_range(0.8, 1.4))
			j["acc"] = acc2
		else:
			_jets.remove_at(i)

func _update_drops(delta: float) -> void:
	var i := 0
	var wall_x := Chamber.HALF_W - 0.06
	var n := _d_n
	while i < n:
		var v := _d_vel[i]
		v.y -= droplet_gravity * delta
		v -= v * (droplet_drag * delta)
		var p := _d_pos[i] + v * delta
		var gy := Chamber.ground_y(p.x, p.z)
		var hit_wall := absf(p.x) >= wall_x or p.z <= Chamber.Z_N + 0.06 or p.z >= Chamber.Z_S - 0.06
		if p.y <= gy + 0.012 or hit_wall or p.y < -1.0:
			if hit_wall and p.y > gy + 0.3:
				_wall_hit(p, v, _d_size[i])
			else:
				_floor_hit(Vector3(p.x, gy, p.z), v, _d_size[i])
			n -= 1
			_d_pos[i] = _d_pos[n]
			_d_vel[i] = _d_vel[n]
			_d_size[i] = _d_size[n]
			continue
		_d_pos[i] = p
		_d_vel[i] = v
		var sp := v.length()
		var z := v / sp if sp > 0.05 else Vector3.DOWN
		var x := z.cross(Vector3.UP)
		x = x.normalized() if x.length_squared() > 0.0001 else Vector3.RIGHT
		var s := _d_size[i]
		_mm.set_instance_transform(i, Transform3D(Basis(x * s, z.cross(x) * s, z * (s * (1.0 + sp * droplet_streak))), p))
		i += 1
	_d_n = n
	_mm.visible_instance_count = n

# ---------------------------------------------------------------------------------------------------- stains

func _decal(kind: String, size: Vector3) -> Decal:
	var d := Decal.new()
	var list: Array = _tex.get(kind, [])
	if not list.is_empty():
		var pair: Array = list[_rng.randi() % list.size()]
		d.texture_albedo = pair[0]
		d.texture_normal = pair[1]
		d.texture_orm = _orm
	d.size = size
	d.albedo_mix = 1.0
	d.normal_fade = 0.0
	d.upper_fade = 0.04
	d.lower_fade = 0.04
	d.cull_mask = 1
	_stain_root.add_child(d)
	return d

func _floor_hit(p: Vector3, v: Vector3, size: float) -> void:
	if not textures_ready:
		return
	var key := Vector2i(floori(p.x / stain_cell), floori(p.z / stain_cell))
	var grow := size / droplet_size * 0.035
	if _cells.has(key):
		var d := _cells[key] as Decal
		if is_instance_valid(d) and absf(d.position.y - p.y) < 0.2:
			var s := minf(d.size.x + grow, stain_size.y)
			d.size = Vector3(s, d.size.y, s * d.get_meta("ratio", 1.0))
			return
	if stains_made >= max_stains:
		# full: feed the nearest neighbour instead
		for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if _cells.has(key + o):
				var d2 := _cells[key + o] as Decal
				if is_instance_valid(d2):
					var s2 := minf(d2.size.x + grow, stain_size.y)
					d2.size = Vector3(s2, d2.size.y, s2 * d2.get_meta("ratio", 1.0))
					return
		return
	var flat := Vector2(v.x, v.z)
	var fast := flat.length() > 2.4
	var w := stain_size.x * _rng.randf_range(0.75, 1.5) * clampf(size / droplet_size, 0.6, 1.8)
	var dec := _decal("spray" if fast else "splat", Vector3(w, 0.34, w * (1.9 if fast else 1.0)))
	dec.set_meta("ratio", 1.9 if fast else 1.0)
	dec.position = p + (Vector3(flat.x, 0.0, flat.y).normalized() * w * 0.5 if fast else Vector3.ZERO)
	dec.rotation.y = atan2(-flat.x, -flat.y) if fast else _rng.randf() * TAU
	_cells[key] = dec
	stains_made += 1
	# a heavy drop throws a crown of small ones
	if size > droplet_size * 1.15 and v.y < -3.0 and _d_n < max_droplets - 4:
		for k in 2:
			_add_drop(p + Vector3(0, 0.03, 0), Vector3(_rng.randf_range(-1.3, 1.3), _rng.randf_range(1.0, 2.2), _rng.randf_range(-1.3, 1.3)), size * 0.45)

func _wall_hit(p: Vector3, _v: Vector3, size: float) -> void:
	var n := Vector3(-signf(p.x), 0.0, 0.0)
	if p.z <= Chamber.Z_N + 0.06:
		n = Vector3(0, 0, 1)
	elif p.z >= Chamber.Z_S - 0.06:
		n = Vector3(0, 0, -1)
	surface_stain(p, n, stain_size.x * 1.6 * clampf(size / droplet_size, 0.7, 1.6), _rng.randf() < 0.55)

## A stain on any surface (normal `n`), with a run of drips below it on walls.
func surface_stain(p: Vector3, n: Vector3, width: float, drips: bool = true) -> void:
	if not textures_ready or _surface_stains >= max_surface_stains:
		return
	_surface_stains += 1
	if n.y > 0.7:
		var d := _decal("splat", Vector3(width, 0.5, width))
		d.position = p
		d.rotation.y = _rng.randf() * TAU
		return
	var up := Vector3.UP
	var x := up.cross(n)
	if x.length_squared() < 0.001:
		x = Vector3.RIGHT
	x = x.normalized()
	var basis := Basis(x, n, x.cross(n)) # the picture's top edge points up the wall
	var d2 := _decal("splat", Vector3(width, 0.5, width))
	d2.global_transform = Transform3D(basis.rotated(n, _rng.randf() * TAU), p)
	if drips:
		var dd := _decal("drip", Vector3(width * 0.9, 0.5, 0.05))
		var len_to := _rng.randf_range(drip_length.x, drip_length.y)
		dd.global_transform = Transform3D(basis, p)
		_drips.append([dd, p + Vector3(0, width * 0.15, 0), basis, 0.05, len_to, width * 0.9])

func _update_drips(delta: float) -> void:
	for i in range(_drips.size() - 1, -1, -1):
		var e: Array = _drips[i]
		var dd := e[0] as Decal
		var len_now: float = minf(float(e[3]) + float(e[4]) / drip_time * delta * (1.6 - float(e[3]) / float(e[4])), float(e[4]))
		e[3] = len_now
		dd.size = Vector3(float(e[5]), 0.5, len_now)
		dd.global_position = (e[1] as Vector3) - Vector3(0, len_now * 0.5, 0)
		if len_now >= float(e[4]) - 0.001:
			_drips.remove_at(i)

## Stains thrown from `origin` onto whatever the rays meet (statues, pylons, stones, steps).
func spray(origin: Vector3, dir: Vector3, count: int, cone_deg: float, reach: float) -> void:
	_sprays.append([origin, dir.normalized(), count, cone_deg, reach])

func _physics_process(_delta: float) -> void:
	if _sprays.is_empty() or not textures_ready:
		return
	var space := get_world_3d().direct_space_state
	for s: Array in _sprays:
		for i in int(s[2]):
			var d := _cone(_rng, s[1], float(s[3]))
			var q := PhysicsRayQueryParameters3D.create(s[0], (s[0] as Vector3) + d * float(s[4]))
			q.exclude = _exclude
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				continue
			var hp: Vector3 = hit["position"]
			var dist := hp.distance_to(s[0])
			surface_stain(hp, hit["normal"], stain_size.x * _rng.randf_range(1.4, 3.2) * clampf(1.3 - dist / float(s[4]), 0.45, 1.2))
	_sprays.clear()

## A pool that spreads from `p` (a point on the ground) to `radius`.
func pool(p: Vector3, radius: float) -> void:
	if not textures_ready:
		return
	for e: Array in _pools:
		if (e[1] as Vector3).distance_to(p) < maxf(float(e[3]), radius) * 0.7:
			e[3] = minf(maxf(float(e[3]), radius) + radius * 0.35, 2.4)
			return
	if _pools.size() >= max_pools:
		return
	var d := _decal("pool", Vector3(0.2, 0.24, 0.2))
	d.position = p
	d.rotation.y = _rng.randf() * TAU
	_pools.append([d, p, 0.1, radius])

func _update_pools(delta: float) -> void:
	for e: Array in _pools:
		var r: float = e[2]
		var to: float = e[3]
		if r < to:
			r = minf(r + (to - r) * delta * 3.0 / pool_grow_time + to / pool_grow_time * 0.25 * delta, to)
			e[2] = r
			(e[0] as Decal).size = Vector3(r * 2.0, 0.24, r * 2.0)

## Blood running over the rim of the altar platform at `angle` (radians round the platform, 0 = south).
func rim_drip(angle: float) -> void:
	var n := Vector3(sin(angle), 0.0, cos(angle))
	var p := Chamber.ALTAR + n * (Chamber.PLAT_R + 0.01) + Vector3(0, Chamber.PLAT_TOP - 0.02, 0)
	surface_stain(p, n, _rng.randf_range(0.3, 0.55), true)

# ---------------------------------------------------------------------------------------------------- soaked bodies

## Starts showing blood on a creature (or any node with creature meshes under it). Wounds are kept in `space`.
func soak(root: Node3D, space: Node3D, ambient: Color = Color.WHITE) -> Soak:
	var s := Soak.new()
	s.space = space
	s.mat = ShaderMaterial.new()
	s.mat.shader = load(SH + "blood_overlay.gdshader")
	s.mat.set_shader_parameter("ambient_tint", Vector3(ambient.r, ambient.g, ambient.b))
	s.pos.resize(12)
	s.par.resize(12)
	apply_soak(s, root)
	_soaks.append(s)
	return s

func apply_soak(s: Soak, root: Node) -> void:
	for mi: MeshInstance3D in _meshes_under(root):
		if not mi.has_meta("cut_face"):
			mi.material_overlay = s.mat

## A wound at a world position: the patch round it soaks at once, the runs creep down to `run` metres.
func add_wound(s: Soak, world_pos: Vector3, radius: float, run: float, run_width: float) -> void:
	if s == null or s.space == null or s.run_to.size() >= 12:
		return
	var i := s.run_to.size()
	s.pos[i] = s.space.global_transform.affine_inverse() * world_pos
	s.par[i] = Vector3(radius, 0.0, run_width)
	s.run_to.append(run)

func _update_soaks(delta: float) -> void:
	for i in range(_soaks.size() - 1, -1, -1):
		var s: Soak = _soaks[i]
		if s.space == null or not is_instance_valid(s.space) or not s.space.is_inside_tree():
			_soaks.remove_at(i)
			continue
		var inv := s.space.global_transform.affine_inverse()
		for k in s.run_to.size():
			var par := s.par[k]
			if par.y < s.run_to[k]:
				par.y = minf(par.y + run_speed * delta / maxf(s.space.global_transform.basis.get_scale().y, 0.01), s.run_to[k])
				s.par[k] = par
		s.spatter = move_toward(s.spatter, s.spatter_to, delta * 1.5)
		s.mat.set_shader_parameter("space_inv", inv)
		s.mat.set_shader_parameter("down_dir", (inv.basis * Vector3.DOWN).normalized())
		s.mat.set_shader_parameter("wound_count", s.run_to.size())
		s.mat.set_shader_parameter("wound_pos", s.pos)
		s.mat.set_shader_parameter("wound_par", s.par)
		s.mat.set_shader_parameter("spatter", s.spatter)

## Blood flecks on the butcher: every mesh under `root` (skinned ones need UVs). amount 0..1 is set with butcher_amount().
func spatter_on(root: Node3D) -> void:
	if _spatter_mat == null:
		_spatter_mat = ShaderMaterial.new()
		_spatter_mat.shader = load(SH + "blood_spatter.gdshader")
		_spatter_mat.set_shader_parameter("uv_space", 1.0)
	var rigid: ShaderMaterial = null
	for mi: MeshInstance3D in _meshes_under(root):
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var skinned := mi.skin != null
		var has_uv := mi.mesh is ArrayMesh and ((mi.mesh as ArrayMesh).surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV) != 0
		var m := _spatter_mat
		if not skinned:
			if rigid == null:
				rigid = _spatter_mat.duplicate() as ShaderMaterial
				rigid.set_shader_parameter("uv_space", 0.0)
				_rigid_spatter.append(rigid)
			m = rigid
		elif not has_uv:
			continue
		var over := mi.material_overlay
		if over == null:
			mi.material_overlay = m
		elif over != m and over.next_pass == null:
			over.next_pass = m # the player's own rim-light overlay stays; the blood is drawn after it

var _rigid_spatter: Array[ShaderMaterial] = []

func butcher_amount(v: float) -> void:
	_spatter_to = clampf(v, 0.0, 1.0)

# ---------------------------------------------------------------------------------------------------- camera glass

## A cut: the border pulses and splats of blood land on the camera glass. `strength` about 0.5 (blood thrown away
## from the camera) to 2 (straight at it).
func screen_hit(strength: float = 1.0) -> void:
	if _screen == null:
		return
	_screen.visible = lens_flash > 0.0
	_screen_flash = 1.0
	if not textures_ready or lens_splats_per_cut <= 0.0:
		return
	var want := lens_splats_per_cut * strength
	var n := int(want) + (1 if _rng.randf() < want - floorf(want) else 0)
	for i in n:
		_lens_splat()

## One splat on the glass: out toward the edge of the picture, thrown outward from its middle.
func _lens_splat() -> void:
	while _lens.size() >= maxi(lens_splats_max, 1): # the oldest gives way
		var old: Dictionary = _lens.pop_front()
		(old["node"] as Control).queue_free()
	var vp := get_viewport().get_visible_rect().size
	var spray := _rng.randf() < 0.3
	var list: Array = _tex["spray" if spray else "splat"]
	var pair: Array = list[_rng.randi() % list.size()]
	var ang := _rng.randf() * TAU
	var dir := Vector2(cos(ang), sin(ang))
	# out at the rim of the picture, so the middle (the altar) stays clear; smaller along the top and bottom edges,
	# which lie nearer the middle
	var at := vp * 0.5 + dir * vp * 0.5 * _rng.randf_range(lens_keep_clear, 1.04)
	var size := vp.y * _rng.randf_range(lens_splat_size.x, lens_splat_size.y) * (1.25 if spray else 1.0) * lerpf(1.0, 0.68, absf(dir.y))
	var mat := ShaderMaterial.new()
	mat.shader = _lens_shader
	mat.set_shader_parameter("stain", pair[0])
	mat.set_shader_parameter("relief", pair[1])
	mat.set_shader_parameter("fade", 1.0)
	var r := TextureRect.new()
	r.texture = pair[0]
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size = Vector2(size, size)
	r.pivot_offset = r.size * 0.5
	r.position = at - r.size * 0.5
	# a spray picture is flung away from its bottom edge: turn that edge to the middle of the screen. A splat that
	# is going to run keeps its picture upright, so the sag in the shader runs down the glass.
	var runs := (not spray) and _rng.randf() < 0.6
	if spray:
		r.rotation = dir.angle() + PI * 0.5
	elif not runs:
		r.rotation = _rng.randf() * TAU
	r.material = mat
	_lens_root.add_child(r)
	_lens.append({"node": r, "mat": mat, "age": 0.0, "life": _rng.randf_range(lens_splat_life.x, lens_splat_life.y),
		"run": (lens_run * _rng.randf_range(0.5, 1.0)) if runs else 0.0, "size": size})

## Wipes the glass (the splats fade out in a moment).
func screen_clear() -> void:
	for sp: Dictionary in _lens:
		var life: float = sp["life"]
		sp["age"] = maxf(float(sp["age"]), life - 0.35)
		sp["life"] = maxf(life, 0.35)
		sp["quick"] = true

func _update_screen(delta: float) -> void:
	if _screen == null:
		return
	for i in range(_lens.size() - 1, -1, -1):
		var sp: Dictionary = _lens[i]
		var age: float = float(sp["age"]) + delta
		var life: float = sp["life"]
		sp["age"] = age
		if age >= life:
			(sp["node"] as Control).queue_free()
			_lens.remove_at(i)
			continue
		var k := age / life
		var fade_from := 1.0 - (0.35 / life if sp.has("quick") else clampf(lens_fade_share, 0.05, 1.0))
		var fade := 1.0 - smoothstep(fade_from, 1.0, k)
		var mat: ShaderMaterial = sp["mat"]
		mat.set_shader_parameter("fade", fade * smoothstep(0.0, 0.06, age))
		mat.set_shader_parameter("run", float(sp["run"]) * (1.0 - pow(1.0 - k, 2.0)))
	if not _screen.visible:
		return
	_screen_flash = maxf(_screen_flash - delta * 2.6, 0.0)
	var vp := get_viewport().get_visible_rect().size
	_screen_mat.set_shader_parameter("aspect", vp.x / maxf(vp.y, 1.0))
	_screen_mat.set_shader_parameter("flash", _screen_flash * lens_flash)
	if _screen_flash <= 0.0:
		_screen.visible = false

# ---------------------------------------------------------------------------------------------------- severed parts

## Throws a cut-off part. `bleeds` = false for things that are not flesh (a dropped snack).
func launch(ch: Chunk, velocity: Vector3, spin: float, bleeds: bool = true) -> void:
	ch.vel = velocity
	ch.spin = spin
	ch.spin_axis = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.4, 0.4), _rng.randf_range(-1, 1)).normalized()
	ch.bleeds = bleeds
	ch.smear_from = ch.node.global_position
	chunks.append(ch)

## Something a creature was holding or wearing that is not flesh (a snack, a charm): takes it off the creature as a part
## that can be thrown with launch(). It does not bleed.
func loose_part(creature: Node3D, node: Node3D, label: String) -> Chunk:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return null
	var holder := Node3D.new()
	holder.name = "Dropped" + label
	_chunk_root.add_child(holder)
	var keep := node.global_transform
	holder.global_transform = Transform3D(Basis.IDENTITY, keep.origin)
	node.get_parent().remove_child(node)
	holder.add_child(node)
	node.global_transform = keep
	var dead := _dead_mat(creature)
	for mi: MeshInstance3D in _meshes_under(node):
		mi.material_override = dead
	var ch := Chunk.new()
	ch.node = holder
	var bb := _bounds_in(holder)
	ch.half = bb.size * 0.5
	ch.mid = bb.get_center()
	ch.thin = Vector3.RIGHT if (ch.half.x <= ch.half.y and ch.half.x <= ch.half.z) else (Vector3.UP if ch.half.y <= ch.half.z else Vector3.BACK)
	ch.bleeds = false
	return ch

## Lowest point of the part's box.
func _chunk_low(ch: Chunk) -> float:
	var xf := ch.node.global_transform
	var b := xf.basis
	var reach := absf(b.x.y) * ch.half.x + absf(b.y.y) * ch.half.y + absf(b.z.y) * ch.half.z
	return (xf * ch.mid).y - reach

func _update_chunks(delta: float) -> void:
	var lim_x := Chamber.HALF_W - 0.5
	for ch: Chunk in chunks:
		if ch.settled or not is_instance_valid(ch.node):
			continue
		var node := ch.node
		ch.vel.y -= chunk_gravity * delta
		var p := node.global_position + ch.vel * delta
		if absf(p.x) > lim_x:
			p.x = clampf(p.x, -lim_x, lim_x)
			ch.vel.x *= -0.4
		if p.z < Chamber.Z_N + 4.0 or p.z > Chamber.Z_S - 0.6:
			p.z = clampf(p.z, Chamber.Z_N + 4.0, Chamber.Z_S - 0.6)
			ch.vel.z *= -0.4
		node.global_position = p
		if absf(ch.spin) > 0.01:
			node.global_transform.basis = Basis(ch.spin_axis, ch.spin * delta) * node.global_transform.basis
		var mid_w := node.global_transform * ch.mid
		var gy := Chamber.ground_y(mid_w.x, mid_w.z)
		var low := _chunk_low(ch)
		if ch.bleeds and ch.trail_left > 0.0:
			ch.trail_left -= delta
			ch.trail += chunk_trail_rate * delta
			while ch.trail >= 1.0:
				ch.trail -= 1.0
				var from := node.global_transform * ch.cut_pos
				_add_drop(from, ch.vel * 0.55 + (node.global_transform.basis * ch.cut_dir).normalized() * _rng.randf_range(0.4, 1.8)
					+ Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf_range(0.0, 0.8), _rng.randf_range(-0.5, 0.5)), droplet_size * _rng.randf_range(0.5, 1.2))
		if low <= gy:
			node.global_position.y += gy - low
			var impact := -ch.vel.y
			if impact > 1.1:
				ch.vel.y = impact * chunk_bounce
				ch.vel.x *= 0.62
				ch.vel.z *= 0.62
				ch.spin *= 0.55
				ch.spin_axis = Vector3(ch.vel.z, 0.0, -ch.vel.x).normalized() if Vector2(ch.vel.x, ch.vel.z).length() > 0.2 else ch.spin_axis
				chunk_landed.emit(mid_w, impact)
				if ch.bleeds:
					burst(Vector3(mid_w.x, gy + 0.04, mid_w.z), Vector3.UP, int(clampf(impact * 3.0, 4.0, 16.0)), Vector2(0.8, 2.6), 70.0, 0.9)
					_floor_hit(Vector3(mid_w.x, gy, mid_w.z), Vector3.ZERO, droplet_size * 2.4)
			else:
				ch.vel.y = 0.0
				ch.grounded = true
				var f := maxf(1.0 - chunk_friction * delta, 0.0)
				ch.vel.x *= f
				ch.vel.z *= f
				ch.spin *= maxf(1.0 - 7.0 * delta, 0.0)
				# lie down on the flattest side
				var b := node.global_transform.basis.orthonormalized()
				var a := (b * ch.thin).normalized()
				var want := Vector3.UP if a.y >= 0.0 else Vector3.DOWN
				if a.distance_squared_to(want) > 0.0004:
					var axis := a.cross(want)
					if axis.length_squared() > 0.000001:
						var turn := Basis(axis.normalized(), a.angle_to(want) * minf(delta * 9.0, 1.0))
						var sc := node.global_transform.basis.get_scale()
						node.global_transform.basis = (turn * b).scaled_local(sc)
				var flat_speed := Vector2(ch.vel.x, ch.vel.z).length()
				if ch.bleeds and flat_speed > 0.35 and mid_w.distance_to(ch.smear_from) > 0.42 and textures_ready and _surface_stains < max_surface_stains:
					_surface_stains += 1
					var w := clampf(ch.radius * 3.0, 0.16, 0.5)
					var sm := _decal("smear", Vector3(w, 0.3, 0.55))
					sm.position = Vector3(mid_w.x, gy, mid_w.z)
					sm.rotation.y = atan2(-ch.vel.x, -ch.vel.z)
					ch.smear_from = mid_w
				if flat_speed < 0.12 and absf(ch.spin) < 0.25 and a.distance_squared_to(want) < 0.003:
					ch.settled = true
					if ch.bleeds and not ch.pooled:
						ch.pooled = true
						var cut_w := node.global_transform * ch.cut_pos
						pool(Vector3(cut_w.x, Chamber.ground_y(cut_w.x, cut_w.z), cut_w.z), clampf(ch.radius * 4.5, 0.3, 0.95))
		else:
			ch.grounded = false

# ---------------------------------------------------------------------------------------------------- frame

func _process(delta: float) -> void:
	_update_jets(delta)
	_update_drops(delta)
	_update_drips(delta)
	_update_pools(delta)
	_update_soaks(delta)
	_update_chunks(delta)
	_update_screen(delta)
	if _spatter_mat != null and not is_equal_approx(_spatter_amount, _spatter_to):
		_spatter_amount = move_toward(_spatter_amount, _spatter_to, delta * 0.8)
		_spatter_mat.set_shader_parameter("amount", _spatter_amount)
		for m in _rigid_spatter:
			m.set_shader_parameter("amount", _spatter_amount)

func droplets_alive() -> int:
	return _d_n
