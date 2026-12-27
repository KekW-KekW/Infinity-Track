extends "res://scripts/car_base.gd"
## Red Light Car (red_light_car_1). Classic playground "red light, green light" in a sunny sandy courtyard car:
## painted sky / wheat / treeline mural walls, three small green-doored start huts, a bare gnarled tree and a giant
## clockwork doll (original design) in front of it. GREEN LIGHT: the doll faces the tree and everyone may move.
## RED LIGHT: the doll turns around; after a short grace window anything Space Nomad does that is movement
## (walk, sprint, jump, roll, blade swing) gets him shot. 10 colored Spaceman runners start beside you; 7 are shot
## at staggered points (+1 Data Chip each), 3 cross the line. Cross the finish line alive to unlock the EXIT.
## Gunshot sound: res://sounds/gun shot squid game.mp3. Tune everything from the Inspector ("Red Light Car").

const RunnerScript := preload("res://scripts/red_light_runner.gd")
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const GUNSHOT_PATH := "res://sounds/gun shot squid game.mp3"
const GREEN_CUE_PATH := "res://sounds/green_light.mp3"
const RED_CUE_PATH := "res://sounds/red_light.mp3"

const START_LINE_Z_BASE := 12.6
const RUNNER_START_Z_BASE := 11.8
const FINISH_Z := -52.0
const DOLL_Z := -59.0
const TREE_Z := -65.6
const PEDESTAL_H := 0.5
const MAX_DEATHS_PER_RED := 2
const FLINCH_TIME := 0.55

const RUNNER_COLORS := [
	Color(0.9, 0.12, 0.12), Color(0.15, 0.35, 0.95), Color(0.1, 0.75, 0.2), Color(1.0, 0.9, 0.1),
	Color(0.6, 0.2, 0.85), Color(1.0, 0.5, 0.05), Color(0.1, 0.9, 0.95), Color(1.0, 0.45, 0.75),
	Color(1.0, 1.0, 1.0), Color(0.0, 0.5, 0.5),
]
const GREEN_COL := Color(0.25, 1.0, 0.35)
const RED_COL := Color(1.0, 0.18, 0.18)
const WARN_COL := Color(1.0, 0.9, 0.2)

enum Phase { GREEN, RED, DONE }

@export_group("Red Light Car")
## Seconds GREEN LIGHT lasts (random between x and y each round).
@export var green_light_duration: Vector2 = Vector2(1.0, 4.0)
## Seconds RED LIGHT lasts (random between x and y each round).
@export var red_light_duration: Vector2 = Vector2(1.0, 4.0)
## Seconds after RED LIGHT starts before movement is punished (human reaction time).
@export var red_light_grace_time: float = 0.4
## Doll turn speed in degrees per second. The turn starts early enough to finish exactly when RED LIGHT begins.
@export var statue_turn_speed: float = 400.0
@export var npc_count: int = 10
## How many runners cross the line alive; the rest are shot at staggered distances.
@export var npc_survivor_count: int = 3
@export var npc_walk_speed: float = 2.2
## Data Chips awarded to Space Nomad for every runner shot.
@export var credits_per_npc_death: int = 1
## Damage dealt to Space Nomad when shot for moving on red.
@export var player_shot_damage: float = 50.0
@export_range(0.0, 1.0, 0.01) var gunshot_volume: float = 0.9
## Run length vs. the original car (2.0 = twice as long from the start huts to the finish line and statue).
@export_range(1.0, 4.0, 0.1) var squid_length_multiplier: float = 2.0
## Size of the doll statue (1.0 = about 9 m tall).
@export_range(0.5, 1.5, 0.05) var doll_visual_scale: float = 1.0
## Extra yaw (degrees) added to the doll's facing, to correct which way its front points.
@export_range(-180.0, 180.0, 1.0) var doll_facing_offset: float = 0.0
@export_group("Light Voice Cues")
## Volumes of the "Green light" / "Red light" voice cues (they play on the SFX bus, so Settings volume applies).
@export_range(0.0, 2.0, 0.01) var green_light_sfx_volume: float = 0.5 # mix pass 2026-12-14: was 1.0 (7 dB over the music)
@export_range(0.0, 2.0, 0.01) var red_light_sfx_volume: float = 0.5 # mix pass 2026-12-14: was 1.0
## Seconds the voice cue plays BEFORE its light actually changes (0 = exactly when the light changes).
@export_range(0.0, 2.0, 0.01) var light_cue_lead_delay: float = 0.0

var phase: int = Phase.GREEN
var phase_time: float = 0.0
var phase_len: float = 4.0
var runners: Array = []
var player_shot_cd: float = 0.0
var _slash_seen: int = 0
var _gun_stream: AudioStream
var _blink_t: float = 0.0
var run_start_z: float = RUNNER_START_Z_BASE
var _green_cue: AudioStream
var _red_cue: AudioStream
var _cue_player: AudioStreamPlayer
var _cue_sent: bool = false
# Perf: pooled gunshot flash light, shared tracer material, one MultiMesh for the sand patches, label-change cache.
var _flash_light: OmniLight3D
var _flash_t: float = 0.0
var _tracer_mat: Material
var _sand_patch_mat: StandardMaterial3D
var _lt_text: String = ""
var _lt_col: Color = Color(0, 0, 0, 0)

@export_group("Graphics Pass")
## Master switch for the Graphics Pass layers in this car (visual only).
@export var graphics_pass_enabled: bool = true
## 0 off, 1 low, 2 medium, 3 high.
@export_range(0, 3, 1) var graphics_quality_tier: int = 2
@export var foliage_density: float = 1.0
@export var foliage_wind_strength: float = 0.4
@export var ambient_particle_amount: float = 1.0
@export var emissive_fake_light_strength: float = 0.5
@export var god_ray_strength: float = 0.6
@export var volumetric_fog_scale: float = 1.0
@export var color_grade_strength: float = 0.7
@export var enemy_rim_strength: float = 0.5
@export var procedural_seed: int = 1337
## Thin warm haze density used for the sun shafts (kept low so the doll and the runners always read).
@export var gp_haze_density: float = 0.004

var light_label: Label
var doll_pivot: Node3D
var doll_yaw: float = PI
var doll_target_yaw: float = PI
var doll_key: Node3D
var arm_r: Node3D
var arm_l: Node3D
var eye_mat: StandardMaterial3D
var eye_light: OmniLight3D
var turret_pos: Array = []

func _init() -> void:
	car_element = "None"
	car_display_name = "ENTERING: RED LIGHT CAR"

func _init_theme() -> void:
	car_title = "RED LIGHT"
	accent = Color(1.0, 0.85, 0.4)
	sky_top = Color(0.1, 0.16, 0.3)
	sky_horizon = Color(0.62, 0.4, 0.32)
	fog_color = Color(0.45, 0.32, 0.3)
	fog_density = 0.008
	light_color = Color(1.0, 0.72, 0.5)
	light_energy = 1.0
	ambient_energy = 0.55
	wall_color = Color(0.55, 0.5, 0.42)
	floor_color = Color(0.86, 0.72, 0.5)
	hit_text_color = Color(1.0, 0.4, 0.3)
	has_ceiling = false
	run_start_z = RUNNER_START_Z_BASE + (maxf(squid_length_multiplier, 1.0) - 1.0) * (RUNNER_START_Z_BASE - FINISH_Z)
	player_start = Vector3(0.0, 0.05, run_start_z)

func _start_prompt() -> String:
	return "MOVE ON GREEN // FREEZE ON RED // REACH THE FINISH LINE"

func _counter_text() -> String:
	return _helper("EXIT LOCKED // CROSS THE FINISH LINE // RUNNERS ALIVE %d/%d", "EXIT LOCKED // RUNNERS ALIVE %d/%d") % [_runners_alive(), runners.size()]

func _runners_alive() -> int:
	var n := 0
	for r in runners:
		if is_instance_valid(r) and r.alive:
			n += 1
	return n

# ---------------------------------------------------------------- world

func _build_world() -> void:
	_build_shell(false)
	var extra := run_start_z - RUNNER_START_Z_BASE
	var z_far := Z_MAX + maxf(extra, 0.0)
	var sand := _std(floor_color, 0.95, 0.0)
	_build_ground(sand)
	if extra > 0.1:
		_extend_arena(extra, sand)
	var wall_len := z_far - Z_MIN
	var wall_zc := (z_far + Z_MIN) * 0.5
	_paint_wall(Vector3(CORRIDOR_HALF_WIDTH - 0.12, 0.0, wall_zc), -PI * 0.5, wall_len)
	_paint_wall(Vector3(-CORRIDOR_HALF_WIDTH + 0.12, 0.0, wall_zc), PI * 0.5, wall_len)
	_paint_wall(Vector3(0.0, 0.0, Z_MIN + 0.12), 0.0, CORRIDOR_HALF_WIDTH * 2.0)
	_paint_wall(Vector3(0.0, 0.0, z_far - 0.12), PI, CORRIDOR_HALF_WIDTH * 2.0)
	_build_sand_patches(z_far)
	_build_huts()
	_build_lines()
	_build_markers()
	_build_tree()
	_build_doll()
	_build_turrets()
	call_deferred("_light_doll")

## Pushes the start end of the car back by `extra` metres: removes the original start wall and adds
## matching side walls, a new start wall and more sand.
func _extend_arena(extra: float, sand: Material) -> void:
	for c in world_root.get_children():
		var sb := c as StaticBody3D
		if sb != null and absf(sb.position.z - (Z_MAX + 0.15)) < 0.01 and absf(sb.position.x) < 0.01:
			sb.queue_free()
	var wall := _std(wall_color, 0.7, 0.2)
	var trim := _neon(accent * 0.9)
	var zc := Z_MAX + extra * 0.5
	for side in [-1.0, 1.0]:
		var s: float = side
		_add_box(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH + 0.15), WALL_H * 0.5, zc), Vector3(0.3, WALL_H, extra), wall, true)
		_add_box(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.03), 0.4, zc), Vector3(0.05, 0.08, extra), trim, false)
		_add_box(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.03), WALL_H - 0.4, zc), Vector3(0.05, 0.08, extra), trim, false)
	_add_box(world_root, Vector3(0.0, WALL_H * 0.5, Z_MAX + extra + 0.15), Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, WALL_H, 0.3), wall, true)
	var z0 := Z_MAX + 13.0
	var z1 := Z_MAX + extra + 14.0
	var ground := StaticBody3D.new()
	ground.name = "GroundExtension"
	var gmi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(64.0, z1 - z0)
	gmi.mesh = pm
	gmi.material_override = sand
	ground.add_child(gmi)
	var gcs := CollisionShape3D.new()
	var gshape := BoxShape3D.new()
	gshape.size = Vector3(64.0, 0.4, z1 - z0)
	gcs.shape = gshape
	gcs.position = Vector3(0.0, -0.2, 0.0)
	ground.add_child(gcs)
	ground.position = Vector3(0.0, 0.0, (z0 + z1) * 0.5)
	world_root.add_child(ground)

func _build_sand_patches(z_far: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var n := int(70.0 * (z_far - Z_MIN) / (Z_MAX - Z_MIN))
	if n <= 0:
		return
	# Perf: one MultiMesh (1 draw call) instead of one MeshInstance + material per patch; same placement and shade variation.
	_sand_patch_mat = _std(floor_color, 1.0, 0.0)
	_sand_patch_mat.vertex_color_use_as_albedo = true
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 0.012
	cm.radial_segments = 24
	cm.rings = 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cm
	mm.instance_count = n
	for i in n:
		var shade := rng.randf_range(0.88, 1.08)
		var px := rng.randf_range(-CORRIDOR_HALF_WIDTH + 1.0, CORRIDOR_HALF_WIDTH - 1.0)
		var pz := rng.randf_range(Z_MIN + 1.0, z_far - 1.0)
		var r := rng.randf_range(0.8, 2.6)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(r, 1.0, r)), Vector3(px, 0.006, pz)))
		mm.set_instance_color(i, Color(shade, shade, shade, 1.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "SandPatches"
	mmi.multimesh = mm
	mmi.material_override = _sand_patch_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_root.add_child(mmi)

## Distance posts along both edges of the run lane (metres to the finish line).
func _build_markers() -> void:
	var post := _std(Color(0.95, 0.95, 0.92), 0.6, 0.0)
	var cap := _std(Color(0.8, 0.15, 0.15), 0.6, 0.0)
	var z := FINISH_Z + 16.0
	while z < run_start_z - 5.0:
		for side in [-1.0, 1.0]:
			var s: float = side
			_add_box(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH - 1.0), 0.6, z), Vector3(0.3, 1.2, 0.3), post, false)
			_add_box(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH - 1.0), 1.25, z), Vector3(0.34, 0.12, 0.34), cap, false)
			_add_label3d(world_root, "%d m" % int(round(z - FINISH_Z)), Vector3(s * (CORRIDOR_HALF_WIDTH - 1.0), 1.7, z), Color(0.35, 0.25, 0.1), 40, 0.012)
		z += 16.0

func _paint_wall(pos: Vector3, yaw: float, length: float) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	world_root.add_child(holder)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(pos.x) * 13.0 + absf(pos.z) * 7.0) + 101
	_add_box(holder, Vector3(0.0, WALL_H * 0.5, 0.0), Vector3(length, WALL_H, 0.03), _neon(Color(0.13, 0.2, 0.38)), false)
	_add_box(holder, Vector3(0.0, 3.6, 0.04), Vector3(length, 2.4, 0.03), _neon(Color(0.78, 0.48, 0.36)), false)
	_add_box(holder, Vector3(0.0, 5.0, 0.05), Vector3(length, 1.6, 0.03), _neon(Color(0.42, 0.33, 0.45)), false)
	var cloud_mat := _neon(Color(0.78, 0.6, 0.6))
	var x := -length * 0.5 + rng.randf_range(2.0, 6.0)
	while x < length * 0.5 - 3.0:
		var cy := rng.randf_range(5.3, 6.4)
		for j in 3:
			var puff := _add_sphere(holder, Vector3(x + (j - 1) * 1.1, cy + (0.25 if j == 1 else 0.0), 0.07), rng.randf_range(0.55, 0.85), cloud_mat, 0.7)
			puff.scale = Vector3(1.6, 1.0, 0.1)
		x += rng.randf_range(7.0, 14.0)
	var tx := -length * 0.5
	while tx < length * 0.5:
		var w := rng.randf_range(2.2, 3.6)
		var h := rng.randf_range(1.0, 2.0)
		var g := Color(0.07, 0.17, 0.1).lerp(Color(0.11, 0.24, 0.13), rng.randf())
		var gm := _neon(g)
		_add_box(holder, Vector3(tx + w * 0.5, 2.4 + h * 0.5, 0.1), Vector3(w, h, 0.03), gm, false)
		var top := _add_sphere(holder, Vector3(tx + w * 0.5, 2.4 + h, 0.11), w * 0.5, gm, 0.8)
		top.scale = Vector3(1.0, 1.0, 0.1)
		tx += w * 0.85
	_add_box(holder, Vector3(0.0, 1.2, 0.14), Vector3(length, 2.4, 0.03), _neon(Color(0.55, 0.4, 0.17)), false)
	var stripe := _neon(Color(0.42, 0.3, 0.12))
	for sy in [0.5, 1.1, 1.7]:
		_add_box(holder, Vector3(0.0, sy, 0.18), Vector3(length, 0.12, 0.03), stripe, false)

func _build_huts() -> void:
	var hut_root := Node3D.new()
	hut_root.name = "StartHuts"
	hut_root.position.z = run_start_z - RUNNER_START_Z_BASE
	world_root.add_child(hut_root)
	var door_mat := _std(Color(0.1, 0.55, 0.25), 0.5, 0.1)
	var roof_mat := _std(Color(0.45, 0.32, 0.25), 0.8, 0.0)
	var glass := _std(Color(0.2, 0.3, 0.5), 0.2, 0.3)
	var pastel := [Color(0.95, 0.78, 0.7), Color(0.75, 0.88, 0.95), Color(0.98, 0.9, 0.6)]
	var xs := [-8.0, 0.0, 8.0]
	for i in 3:
		var x: float = xs[i]
		_add_box(hut_root, Vector3(x, 1.5, 16.2), Vector3(4.2, 3.0, 2.8), _std(pastel[i], 0.9, 0.0), true)
		_add_box(hut_root, Vector3(x, 3.1, 16.2), Vector3(4.7, 0.25, 3.3), roof_mat, false)
		_add_box(hut_root, Vector3(x, 1.1, 14.78), Vector3(1.3, 2.2, 0.1), door_mat, false)
		_add_box(hut_root, Vector3(x, 1.1, 14.74), Vector3(1.5, 2.35, 0.06), _std(Color(0.06, 0.3, 0.14), 0.6, 0.1), false)
		_add_sphere(hut_root, Vector3(x + 0.45, 1.05, 14.68), 0.07, _std(Color(0.8, 0.7, 0.3), 0.3, 0.9))
		for wx in [-1.55, 1.55]:
			_add_box(hut_root, Vector3(x + wx, 1.9, 14.78), Vector3(0.7, 0.7, 0.06), glass, false)
		var num := _add_label3d(hut_root, str(i + 1), Vector3(x, 2.75, 14.7), Color(0.1, 0.35, 0.18), 70, 0.01)
		num.rotation.y = PI

func _build_lines() -> void:
	var white := _neon(Color(1.0, 1.0, 1.0))
	_add_box(world_root, Vector3(0.0, 0.02, run_start_z + (START_LINE_Z_BASE - RUNNER_START_Z_BASE)), Vector3(CORRIDOR_HALF_WIDTH * 2.0 - 0.6, 0.02, 0.3), white, false)
	_add_box(world_root, Vector3(0.0, 0.02, FINISH_Z), Vector3(CORRIDOR_HALF_WIDTH * 2.0 - 0.6, 0.02, 0.55), white, false)
	for i in 22:
		var cx := -CORRIDOR_HALF_WIDTH + 1.0 + i * 1.1
		if i % 2 == 0:
			_add_box(world_root, Vector3(cx, 0.03, FINISH_Z), Vector3(0.55, 0.02, 0.55), _neon(Color(0.05, 0.05, 0.05)), false)
	# FINISH is painted flat on the sand just before the line (no overhead banner, so the doll stays in view).
	for fx in [-6.0, 6.0]:
		var x: float = fx
		var finish_text := _add_label3d(world_root, "FINISH", Vector3(x, 0.04, FINISH_Z + 4.0), Color(0.9, 0.15, 0.15), 160, 0.012)
		finish_text.rotation_degrees.x = -90.0

func _build_tree() -> void:
	var bark := _std(Color(0.2, 0.15, 0.1), 0.95, 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	_add_cyl(world_root, Vector3(0.0, 2.2, TREE_Z), 0.75, 4.4, bark, true, 0.45)
	_add_cyl(world_root, Vector3(0.0, 0.35, TREE_Z), 1.1, 0.7, bark, false, 0.75)
	_grow_branch(world_root, Vector3(0.0, 4.3, TREE_Z), Vector3(0.12, 1.0, 0.05).normalized(), 2.6, 0.42, 3, rng, bark)
	for a in [-1.0, 1.0]:
		var s: float = a
		_grow_branch(world_root, Vector3(0.0, 3.4, TREE_Z), Vector3(s * 1.0, 0.7, rng.randf_range(-0.3, 0.3)).normalized(), 2.8, 0.3, 3, rng, bark)
	_grow_branch(world_root, Vector3(0.0, 3.0, TREE_Z), Vector3(rng.randf_range(-0.4, 0.4), 0.6, -1.0).normalized(), 2.4, 0.26, 2, rng, bark)

func _grow_branch(parent: Node, origin: Vector3, dir: Vector3, length: float, radius: float, depth: int, rng: RandomNumberGenerator, mat: Material) -> void:
	var end := origin + dir * length
	var holder := _add_cyl(parent, (origin + end) * 0.5, radius, length, mat, false, radius * 0.62)
	holder.quaternion = Quaternion(Vector3.UP, dir)
	if depth <= 0:
		return
	var n := 2 if depth > 1 else rng.randi_range(2, 3)
	for i in n:
		var nd := (dir + Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(0.1, 0.7), rng.randf_range(-0.9, 0.9))).normalized()
		_grow_branch(parent, end, nd, length * rng.randf_range(0.65, 0.85), radius * 0.6, depth - 1, rng, mat)

func _add_collider(pos: Vector3, radius: float, height: float) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	cs.shape = shape
	sb.add_child(cs)
	sb.position = pos
	world_root.add_child(sb)

func _mesh_node(parent: Node, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _dbox(parent: Node, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _mesh_node(parent, bm, pos, mat)

func _dsph(parent: Node, pos: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 48
	sm.rings = 24
	return _mesh_node(parent, sm, pos, mat)

func _dcyl(parent: Node, pos: Vector3, r_top: float, r_bottom: float, height: float, mat: Material) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bottom
	cm.height = height
	cm.radial_segments = 48
	return _mesh_node(parent, cm, pos, mat)

func _dcap(parent: Node, pos: Vector3, radius: float, height: float, mat: Material) -> MeshInstance3D:
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = maxf(height, radius * 2.0)
	cm.radial_segments = 32
	return _mesh_node(parent, cm, pos, mat)

func _dtorus(parent: Node, pos: Vector3, major: float, tube: float, mat: Material) -> MeshInstance3D:
	var tm := TorusMesh.new()
	tm.inner_radius = major - tube
	tm.outer_radius = major + tube
	return _mesh_node(parent, tm, pos, mat)

func _ddome(parent: Node, pos: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius
	sm.is_hemisphere = true
	sm.radial_segments = 48
	return _mesh_node(parent, sm, pos, mat)

## Original clockwork doll: copper wind-up helmet with glowing yellow lenses and a grille mouth, porcelain head,
## cream blouse with red bow, puffy sleeves, pleated blue pinafore, red-and-white striped legs, dark block shoes.
## Built from smooth capsules / tori / hemispheres so joints overlap cleanly; feet sit flat on the pedestal.
func _build_doll() -> void:
	var brass := _std(Color(0.82, 0.62, 0.24), 0.3, 0.95)
	var porcelain := _std(Color(0.95, 0.87, 0.78), 0.25, 0.0)
	var dress := _std(Color(0.2, 0.45, 0.78), 0.75, 0.0)
	var dress_dark := _std(Color(0.14, 0.33, 0.62), 0.75, 0.0)
	var cream := _std(Color(0.97, 0.93, 0.82), 0.7, 0.0)
	var white := _std(Color(1.0, 1.0, 1.0), 0.6, 0.0)
	var red := _std(Color(0.82, 0.12, 0.14), 0.65, 0.0)
	var shoe := _std(Color(0.06, 0.06, 0.08), 0.45, 0.1)
	var sole := _std(Color(0.12, 0.1, 0.1), 0.7, 0.0)
	var copper := _std(Color(0.72, 0.38, 0.2), 0.3, 0.9)
	var dark := _std(Color(0.05, 0.05, 0.07), 0.5, 0.5)
	_add_cyl(world_root, Vector3(0.0, PEDESTAL_H * 0.5, DOLL_Z), 2.4, PEDESTAL_H, brass, true)
	_add_collider(Vector3(0.0, 4.0, DOLL_Z), 1.5, 8.0)
	doll_pivot = Node3D.new()
	doll_pivot.name = "Doll"
	doll_pivot.position = Vector3(0.0, PEDESTAL_H, DOLL_Z)
	doll_pivot.rotation.y = PI + deg_to_rad(doll_facing_offset)
	doll_pivot.scale = Vector3.ONE * doll_visual_scale
	world_root.add_child(doll_pivot)
	var d := doll_pivot
	# Legs, shoes (flat on the floor) and ankle joints.
	for sx in [-1.0, 1.0]:
		var s: float = sx
		_dbox(d, Vector3(s * 0.6, 0.05, 0.22), Vector3(0.8, 0.1, 1.26), sole)
		_dbox(d, Vector3(s * 0.6, 0.27, 0.22), Vector3(0.72, 0.34, 1.18), shoe)
		_dbox(d, Vector3(s * 0.6, 0.38, -0.1), Vector3(0.6, 0.22, 0.5), shoe)
		for k in 4:
			_dcyl(d, Vector3(s * 0.6, 0.65 + k * 0.42, 0.0), 0.25, 0.25, 0.42, red if k % 2 == 0 else white)
		_dtorus(d, Vector3(s * 0.6, 0.46, 0.0), 0.26, 0.04, brass)
	# Pleated pinafore skirt: cone + ridges + hem.
	_dcyl(d, Vector3(0.0, 3.3, 0.0), 0.95, 1.7, 2.0, dress)
	_dtorus(d, Vector3(0.0, 2.32, 0.0), 1.7, 0.08, dress_dark)
	for i in 24:
		var a := TAU * i / 24.0
		var ridge := _dbox(d, Vector3(sin(a) * 1.355, 3.3, cos(a) * 1.355), Vector3(0.12, 2.13, 0.1), dress_dark)
		ridge.basis = Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -0.359)
	# Blouse, pinafore bib + straps, collar, bow.
	_dcap(d, Vector3(0.0, 5.25, 0.0), 0.8, 2.3, cream)
	_dbox(d, Vector3(0.0, 4.95, 0.74), Vector3(1.25, 1.15, 0.14), dress)
	for sx in [-1.0, 1.0]:
		var s2: float = sx
		_dbox(d, Vector3(s2 * 0.45, 5.9, 0.68), Vector3(0.2, 0.8, 0.1), dress)
		_dsph(d, Vector3(s2 * 0.45, 5.5, 0.83), 0.07, brass)
	_dcyl(d, Vector3(0.0, 6.1, 0.0), 0.86, 0.9, 0.1, white)
	_dsph(d, Vector3(0.0, 5.88, 0.78), 0.12, red)
	for sx in [-1.0, 1.0]:
		var s3: float = sx
		var wing := _dsph(d, Vector3(s3 * 0.26, 5.88, 0.74), 0.2, red)
		wing.scale = Vector3(1.2, 0.7, 0.5)
	# Arms with puffy sleeves, brass elbow joints and slot accents.
	arm_r = _build_arm(d, 1.0, brass, cream, porcelain, dark)
	arm_l = _build_arm(d, -1.0, brass, cream, porcelain, dark)
	# Neck and head.
	_dcyl(d, Vector3(0.0, 6.55, 0.0), 0.26, 0.26, 0.45, brass)
	var head := _dsph(d, Vector3(0.0, 7.45, 0.0), 0.95, porcelain)
	head.scale = Vector3(1.0, 1.04, 1.0)
	_dsph(d, Vector3(0.0, 7.3, 0.93), 0.08, porcelain)
	for sx in [-1.0, 1.0]:
		var e: float = sx
		var ear := _dcyl(d, Vector3(e * 0.96, 7.45, 0.0), 0.34, 0.34, 0.16, brass)
		ear.rotation.z = PI * 0.5
		_dsph(d, Vector3(e * 1.04, 7.45, 0.0), 0.12, dark)
	# Copper helmet with wind-up key.
	_ddome(d, Vector3(0.0, 7.7, 0.0), 1.03, copper)
	_dtorus(d, Vector3(0.0, 7.7, 0.0), 1.03, 0.07, copper)
	_dcyl(d, Vector3(0.0, 8.88, 0.0), 0.06, 0.06, 0.3, brass)
	doll_key = Node3D.new()
	doll_key.position = Vector3(0.0, 9.08, 0.0)
	d.add_child(doll_key)
	_dbox(doll_key, Vector3.ZERO, Vector3(0.8, 0.32, 0.07), brass)
	# Glowing yellow lenses (turn red on RED LIGHT) in brass rims.
	eye_mat = _glow(Color(1.0, 0.75, 0.1), Color(0.3, 0.22, 0.05), 1.2)
	for sx in [-1.0, 1.0]:
		var l: float = sx
		var rim := _dtorus(d, Vector3(l * 0.38, 7.55, 0.84), 0.3, 0.05, brass)
		rim.rotation.x = PI * 0.5
		var lens := _dcyl(d, Vector3(l * 0.38, 7.55, 0.86), 0.27, 0.27, 0.06, eye_mat)
		lens.rotation.x = PI * 0.5
	# Mouth grille.
	_dbox(d, Vector3(0.0, 6.98, 0.84), Vector3(0.78, 0.3, 0.08), dark)
	for g in 5:
		_dbox(d, Vector3((g - 2) * 0.13, 6.98, 0.885), Vector3(0.035, 0.24, 0.04), brass)
	eye_light = _add_light(d, Vector3(0.0, 7.5, 1.5), Color(1.0, 0.75, 0.2), 1.5, 9.0)

func _build_arm(parent: Node3D, side: float, brass: Material, sleeve: Material, skin: Material, dark: Material) -> Node3D:
	var shoulder := Node3D.new()
	shoulder.position = Vector3(side * 1.12, 5.95, 0.0)
	parent.add_child(shoulder)
	_dsph(shoulder, Vector3.ZERO, 0.6, sleeve)
	_dcap(shoulder, Vector3(0.0, -0.85, 0.0), 0.17, 1.3, skin)
	_dsph(shoulder, Vector3(0.0, -1.5, 0.0), 0.22, brass)
	_dbox(shoulder, Vector3(0.0, -1.5, 0.2), Vector3(0.05, 0.3, 0.04), dark)
	_dcap(shoulder, Vector3(0.0, -2.12, 0.0), 0.15, 1.2, skin)
	var hand := _dsph(shoulder, Vector3(0.0, -2.95, 0.0), 0.24, skin)
	hand.scale = Vector3(1.0, 1.4, 0.7)
	return shoulder

## Warm key spot on the doll plus a cool rim light behind it; also lowers the sun for long, moody shadows.
func _light_doll() -> void:
	for c in get_children():
		var we := c as WorldEnvironment
		if we != null and we.environment != null:
			we.environment.fog_sky_affect = 0.0
		var sun := c as DirectionalLight3D
		if sun != null:
			sun.rotation_degrees = Vector3(-24.0, 35.0, 0.0)
			sun.light_color = Color(1.0, 0.7, 0.48)
			sun.light_energy = 1.0
	var spot := SpotLight3D.new()
	spot.name = "DollKeyLight"
	spot.light_color = Color(1.0, 0.85, 0.65)
	spot.light_energy = 9.0
	spot.spot_range = 45.0
	spot.spot_angle = 32.0
	spot.shadow_enabled = true
	spot.position = Vector3(0.0, 14.0, DOLL_Z + 14.0)
	add_child(spot)
	spot.look_at(Vector3(0.0, 5.0, DOLL_Z), Vector3.UP)
	_add_light(world_root, Vector3(0.0, 9.0, DOLL_Z - 5.0), Color(0.5, 0.6, 1.0), 2.5, 16.0)

func _build_turrets() -> void:
	var steel := _std(Color(0.2, 0.2, 0.22), 0.4, 0.8)
	var tz := FINISH_Z + 8.0
	while tz < run_start_z - 6.0:
		for sx in [-1.0, 1.0]:
			var s: float = sx
			var p := Vector3(s * (CORRIDOR_HALF_WIDTH - 0.8), 4.8, tz)
			_add_box(world_root, p, Vector3(1.0, 0.7, 1.0), steel, false)
			var barrel := _add_cyl(world_root, p + Vector3(-s * 0.9, 0.0, 0.0), 0.1, 1.3, steel, false)
			barrel.rotation.z = PI * 0.5
			turret_pos.append(p + Vector3(-s * 1.5, 0.0, 0.0))
		tz += 26.0

# ---------------------------------------------------------------- setup

func _post_build() -> void:
	# Keep the fog off the sky so the ProceduralSky shows instead of flat fog colour.
	for c in get_children():
		var we := c as WorldEnvironment
		if we != null and we.environment != null:
			we.environment.fog_sky_affect = 0.0
	light_label = _make_label(-40.0, 40.0, 56, GREEN_COL, Color(0.0, 0.15, 0.03), Control.PRESET_CENTER_LEFT)
	light_label.offset_left = 30.0
	light_label.offset_right = 560.0
	light_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_load_gunshot()
	_green_cue = _load_stream(GREEN_CUE_PATH)
	_red_cue = _load_stream(RED_CUE_PATH)
	_cue_player = AudioStreamPlayer.new()
	_cue_player.name = "LightCue"
	_cue_player.bus = _sfx_bus()
	add_child(_cue_player)
	_flash_light = _add_light(self, Vector3.ZERO, Color(1.0, 0.75, 0.35), 6.0, 10.0)
	_flash_light.visible = false
	_tracer_mat = _neon(Color(2.5, 1.8, 0.6))
	_spawn_runners()
	_slash_seen = next_slash_time_msec
	_begin_green()
	_play_cue(true)
	_graphics_pass()

func _spawn_runners() -> void:
	var n := maxi(npc_count, 0)
	var doomed_n := clampi(n - maxi(npc_survivor_count, 0), 0, n)
	var order: Array = range(n)
	order.shuffle()
	var spacing := minf(2.0, 22.0 / maxf(float(n), 1.0))
	for i in n:
		var col: Color = RUNNER_COLORS[i] if i < RUNNER_COLORS.size() else Color.from_hsv(fmod(i * 0.137, 1.0), 0.8, 1.0)
		var x := (i - (n - 1) * 0.5) * spacing
		var r: Node3D = RunnerScript.new()
		r.set("suit_color", col)
		r.set("walk_speed", npc_walk_speed * randf_range(0.92, 1.08))
		r.set("finish_z", FINISH_Z)
		r.set("stop_z", FINISH_Z + 2.5)
		r.position = Vector3(x, 0.0, run_start_z + randf_range(-0.2, 0.2))
		r.name = "Runner_%d" % (i + 1)
		runners.append(r)
	for k in doomed_n:
		var frac := lerpf(0.10, 0.88, (k + 0.5) / float(doomed_n)) + randf_range(-0.025, 0.025)
		var r2: Node3D = runners[order[k]]
		r2.set("doomed", true)
		r2.set("doom_z", run_start_z - frac * (run_start_z - FINISH_Z))
	for r3 in runners:
		add_child(r3)
		r3.connect("died", _on_runner_died)

# ---------------------------------------------------------------- light cycle

func _begin_green() -> void:
	phase = Phase.GREEN
	phase_time = 0.0
	_cue_sent = false
	phase_len = randf_range(minf(green_light_duration.x, green_light_duration.y), maxf(green_light_duration.x, green_light_duration.y))
	doll_target_yaw = PI
	_set_light_text("GREEN LIGHT", GREEN_COL)
	for r in runners:
		if is_instance_valid(r) and r.alive and r.shot_scheduled:
			_shoot_runner(r)

func _begin_red() -> void:
	phase = Phase.RED
	phase_time = 0.0
	_cue_sent = false
	phase_len = randf_range(minf(red_light_duration.x, red_light_duration.y), maxf(red_light_duration.x, red_light_duration.y))
	doll_target_yaw = 0.0
	_set_light_text("RED LIGHT", RED_COL)
	_slash_seen = next_slash_time_msec
	var cand: Array = []
	for r in runners:
		if is_instance_valid(r) and r.alive and r.doomed and not r.has_finished and r.position.z <= r.doom_z:
			cand.append(r)
	cand.sort_custom(func(a, b): return a.position.z < b.position.z)
	var k := 0
	for r in cand:
		if k >= MAX_DEATHS_PER_RED:
			break
		r.shot_scheduled = true
		r.shot_at = red_light_grace_time + 0.5 + k * 0.9 + randf() * 0.3
		k += 1

func _set_light_text(text: String, col: Color) -> void:
	if light_label == null:
		return
	if text == _lt_text and col == _lt_col:
		return # perf: the blink calls this every frame; only touch the Label when it actually changes
	_lt_text = text
	_lt_col = col
	light_label.text = text
	light_label.add_theme_color_override("font_color", col)
	light_label.add_theme_color_override("font_outline_color", col * 0.2)

func _process_car(delta: float) -> void:
	_update_statue(delta)
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0 and _flash_light != null:
			_flash_light.visible = false
	if player_shot_cd > 0.0:
		player_shot_cd -= delta
	var slashed := next_slash_time_msec != _slash_seen
	_slash_seen = next_slash_time_msec
	for r in runners:
		if is_instance_valid(r):
			r.can_walk = phase == Phase.GREEN or (phase == Phase.DONE and not r.doomed)
	if phase == Phase.DONE:
		return
	if player.global_position.z <= FINISH_Z:
		_on_player_finished()
		return
	phase_time += delta
	if phase == Phase.GREEN:
		if not _cue_sent and phase_time >= phase_len - light_cue_lead_delay:
			_cue_sent = true
			_play_cue(false)
		var lead := PI / deg_to_rad(maxf(statue_turn_speed, 1.0))
		if phase_time >= phase_len - lead:
			doll_target_yaw = 0.0
			_blink_t += delta
			_set_light_text("GREEN LIGHT", WARN_COL if int(_blink_t * 8.0) % 2 == 0 else GREEN_COL)
		if phase_time >= phase_len:
			_begin_red()
	else:
		if not _cue_sent and phase_time >= phase_len - light_cue_lead_delay:
			_cue_sent = true
			_play_cue(true)
		for r in runners:
			if not is_instance_valid(r) or not r.alive or not r.shot_scheduled:
				continue
			if phase_time >= r.shot_at - FLINCH_TIME:
				r.flinching = true
			if phase_time >= r.shot_at:
				_shoot_runner(r)
		if phase_time >= red_light_grace_time and player_shot_cd <= 0.0 and _player_moved(slashed):
			_shoot_player()
		if phase_time >= phase_len:
			_begin_green()

func _player_moved(slashed: bool) -> bool:
	if slashed:
		return true
	var v := Vector2(player.velocity.x, player.velocity.z)
	if v.length() > 0.3:
		return true
	if not player.is_on_floor():
		return true
	return bool(player.get("is_rolling"))

func _update_statue(delta: float) -> void:
	doll_yaw = move_toward(doll_yaw, doll_target_yaw, deg_to_rad(statue_turn_speed) * delta)
	if doll_pivot == null:
		return
	doll_pivot.rotation.y = doll_yaw + deg_to_rad(doll_facing_offset)
	var raise := 1.0 - doll_yaw / PI
	if arm_r != null:
		arm_r.rotation = Vector3(-PI * 0.5 * raise, 0.0, 0.2 * (1.0 - 0.7 * raise))
	if arm_l != null:
		arm_l.rotation = Vector3(-0.1 * raise, 0.0, -0.2)
	if doll_key != null:
		doll_key.rotation.y += delta * (1.2 + 4.0 * raise)
	if eye_mat != null:
		var c := Color(1.0, 0.7, 0.1).lerp(Color(1.0, 0.05, 0.05), raise)
		eye_mat.emission = c
		eye_mat.emission_energy_multiplier = lerpf(1.2, 3.5, raise)
		eye_light.light_color = c

func _on_player_finished() -> void:
	phase = Phase.DONE
	doll_target_yaw = PI
	_set_light_text("FINISH // EXIT UNLOCKED", GREEN_COL)
	_unlock_exit()
	var k := 0
	for r in runners:
		if is_instance_valid(r) and r.alive and r.doomed:
			r.flinching = true
			get_tree().create_timer(0.9 + k * 0.5).timeout.connect(_shoot_runner.bind(r))
			k += 1

# ---------------------------------------------------------------- shooting

func _shoot_player() -> void:
	player_shot_cd = 0.6
	_fire_shot(player.global_position + Vector3(0.0, 1.2, 0.0))
	if PlayerHealth.damage(player_shot_damage):
		_show_banner("SHOT // YOU MOVED ON RED LIGHT")

func _shoot_runner(r) -> void:
	if not is_instance_valid(r) or not r.alive:
		return
	_fire_shot(r.global_position + Vector3(0.0, 1.3, 0.0))
	r.die()

func _on_runner_died(_r) -> void:
	DataChips.add(credits_per_npc_death)
	_popup_chip("+%d DATA CHIP" % credits_per_npc_death if credits_per_npc_death != 1 else "+1 DATA CHIP")
	_update_counter()

func _popup_chip(text: String) -> void:
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	l.offset_left = -420.0
	l.offset_right = -30.0
	l.offset_top = 96.0
	l.offset_bottom = 140.0
	_style_label(l, 30, Color(0.55, 1.0, 1.0), Color(0.0, 0.1, 0.15))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud.add_child(l)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(l, "offset_top", 56.0, 0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)

func _fire_shot(target: Vector3) -> void:
	var src := _pick_shooter(target)
	_play_gunshot()
	var dist := maxf(src.distance_to(target), 0.1)
	var tr := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.07, dist)
	tr.mesh = bm
	tr.material_override = _tracer_mat if _tracer_mat != null else _neon(Color(2.5, 1.8, 0.6))
	tr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tr)
	tr.global_position = (src + target) * 0.5
	if src.distance_to(target) > 0.2:
		tr.look_at(target, Vector3.UP if absf((target - src).normalized().y) < 0.99 else Vector3.RIGHT)
	if _flash_light != null:
		_flash_light.position = src
		_flash_light.visible = true
		_flash_t = 0.12
	get_tree().create_timer(0.09).timeout.connect(tr.queue_free)

func _pick_shooter(target: Vector3) -> Vector3:
	var options: Array = turret_pos.duplicate()
	var doll_eye := Vector3(0.0, PEDESTAL_H + 7.5 * doll_visual_scale, DOLL_Z + 1.0 * doll_visual_scale)
	if doll_yaw < 1.0:
		options.append(doll_eye)
		options.append(doll_eye)
		options.append(doll_eye)
	if options.is_empty():
		return doll_eye
	return options[randi() % options.size()]

func _sfx_bus() -> StringName:
	return &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"

func _load_stream(path: String) -> AudioStream:
	var st: AudioStream = null
	if ResourceLoader.exists(path):
		st = load(path) as AudioStream
	if st == null and FileAccess.file_exists(path):
		var mp3 := AudioStreamMP3.new()
		mp3.data = FileAccess.get_file_as_bytes(path)
		st = mp3
	return st

## One shared player: a new cue replaces the previous one, so rapid light changes never overlap or double-trigger.
func _play_cue(is_green: bool) -> void:
	var st := _green_cue if is_green else _red_cue
	if st == null or _cue_player == null:
		return
	_cue_player.stop()
	_cue_player.stream = st
	_cue_player.volume_db = linear_to_db(maxf(green_light_sfx_volume if is_green else red_light_sfx_volume, 0.001))
	_cue_player.play()

func _load_gunshot() -> void:
	if ResourceLoader.exists(GUNSHOT_PATH):
		_gun_stream = load(GUNSHOT_PATH) as AudioStream
	if _gun_stream == null and FileAccess.file_exists(GUNSHOT_PATH):
		var mp3 := AudioStreamMP3.new()
		mp3.data = FileAccess.get_file_as_bytes(GUNSHOT_PATH)
		_gun_stream = mp3

func _play_gunshot() -> void:
	if _gun_stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = _gun_stream
	p.volume_db = linear_to_db(maxf(gunshot_volume, 0.001))
	p.pitch_scale = randf_range(0.95, 1.05)
	p.bus = _sfx_bus()
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

# ---------------------------------------------------------------- Graphics Pass (visual only)

func _graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c):
		return
	var env: Environment = null
	var sun: DirectionalLight3D = null
	for ch in get_children():
		if ch is WorldEnvironment and (ch as WorldEnvironment).environment != null:
			env = (ch as WorldEnvironment).environment
		elif ch is DirectionalLight3D:
			sun = ch as DirectionalLight3D
	if env != null:
		# Thin warm haze for the low-sun shafts; Forward+ only (tune_environment handles the rest).
		if GKit.SDK.forward_plus() and int(c["graphics_quality_tier"]) >= 2:
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = gp_haze_density
			env.volumetric_fog_albedo = Color(1.0, 0.86, 0.68)
			env.volumetric_fog_length = 90.0
			env.volumetric_fog_anisotropy = 0.5
		GKit.apply_world(self, c, env, sun, {"brightness": 1.04, "contrast": 1.02, "saturation": 1.1,
			"shadow": Color(0.96, 0.97, 1.04), "high": Color(1.06, 0.98, 0.88), "fog_mul": 1.0,
			"god_ray": 2.2, "glow_cap": 6.0})
	GKit.cap_shadowed_lights(c, self)
	_gp_materials(c)
	_gp_scatter(c)
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPDust", "amount": 160, "extents": Vector3(9, 2.5, 9), "size": 0.04,
			"lifetime": 8.0, "color": Color(1.0, 0.86, 0.62, 0.2), "velocity": Vector3(0.12, 0.01, -0.04), "turbulence": 0.6, "range": 40.0})
	GKit.fake_glow(doll_pivot, c, Vector3(0.0, 7.5, 1.4), Color(1.0, 0.7, 0.25), 0.8, 8.0, 0.6)
	for r in runners:
		if is_instance_valid(r):
			GKit.apply_enemy_look(r, c, "enemy_cloth", Color(1.0, 0.8, 0.55), {"kind": "sparks", "color": Color(1.0, 0.85, 0.5), "amount": 0.5, "height": 1.2})

## Named PBR classes for the courtyard: sand, bark, brass, porcelain, cloth. Materials are recognised by colour (set in this
## script) so the car's own material code stays untouched; the generic dresser handles whatever is left.
func _gp_materials(c: Dictionary) -> void:
	var k := GKit.make_sdk(self, c)
	var bark := Color(0.2, 0.15, 0.1)
	var done: Dictionary = {}
	if _sand_patch_mat != null:
		GKit._pbr_apply(k, _sand_patch_mat, "mud", {"freq": 0.12, "bump": 1.4, "rough": 0.97})
	for n in world_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var in_doll := doll_pivot != null and doll_pivot.is_ancestor_of(mi)
		var count := mi.mesh.get_surface_count()
		for i in count:
			var m: Material = mi.get_surface_override_material(i)
			if m == null:
				m = mi.material_override if mi.material_override != null else mi.mesh.surface_get_material(i)
			var sm := m as StandardMaterial3D
			if sm == null or done.has(sm.get_instance_id()) or sm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			done[sm.get_instance_id()] = true
			var a := sm.albedo_color
			if sm.emission_enabled:
				continue
			if in_doll:
				if sm.metallic > 0.5:
					GKit._pbr_apply(k, sm, "painted_metal", {"chip": 0.1, "rough": 0.28, "bump": 0.5})
				elif sm.roughness < 0.3:
					GKit._pbr_apply(k, sm, "npc_skin", {"rough": 0.22, "bump": 0.25, "sss": 0.5})  # glazed porcelain
				else:
					GKit._pbr_apply(k, sm, "enemy_cloth")
			elif a.is_equal_approx(bark):
				GKit._pbr_apply(k, sm, "wood", {"bump": 2.6})
			elif a.is_equal_approx(floor_color) or Vector3(a.r - floor_color.r, a.g - floor_color.g, a.b - floor_color.b).length() < 0.12 and sm.roughness > 0.9:
				GKit._pbr_apply(k, sm, "mud", {"freq": 0.12, "bump": 1.4, "rough": 0.97})
			elif sm.metallic > 0.5:
				GKit._pbr_apply(k, sm, "rust_metal", {"chip": 0.25, "rough": 0.45})
			else:
				GKit._pbr_apply(k, sm, "stone", {"bump": 1.0, "rough": 0.8})
	# sand under the sand patches / ground plane: shadows on, ground receives soft contact darkening
	var g := world_root.get_node_or_null("Ground")
	if g != null:
		for mi2 in g.find_children("*", "MeshInstance3D", true, false):
			(mi2 as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Pebbles and dry tufts scattered on the real floor (MultiMesh, wind sway), away from the lane lines.
func _gp_scatter(c: Dictionary) -> void:
	var z_far := Z_MAX + maxf(run_start_z - RUNNER_START_Z_BASE, 0.0)
	var area := Rect2(-CORRIDOR_HALF_WIDTH + 0.8, Z_MIN + 1.0, (CORRIDOR_HALF_WIDTH - 0.8) * 2.0, z_far - Z_MIN - 2.0)
	var pebble_mat := _std(Color(0.62, 0.55, 0.45), 0.92, 0.0)
	GKit._pbr_apply(GKit.make_sdk(self, c), pebble_mat, "stone", {"bump": 2.0})
	var keep_clear := func(p: Vector3) -> bool:
		return absf(p.z - FINISH_Z) > 1.6 and absf(p.z - (run_start_z + 0.8)) > 1.2 and absf(p.z - DOLL_Z) > 3.5
	for v in 3:
		GKit.scatter(world_root, c, GKit.blob_mesh(procedural_seed + v, 0.09, 0.4, 0.55), pebble_mat, area, 160, procedural_seed + 10 + v, 3.0, 8.0,
			Vector2(0.5, 1.6), keep_clear, true, 0.2)
	var tuft_mat := GKit.sway_material(c, Color(0.5, 0.42, 0.2), Color(0.86, 0.76, 0.42), 1.0)
	var side_only := func(p: Vector3) -> bool:
		return absf(p.x) > 5.5 and absf(p.z - FINISH_Z) > 1.6 and absf(p.z - DOLL_Z) > 3.5
	for v in 2:
		GKit.scatter(world_root, c, GKit.grass_mesh(procedural_seed + 50 + v, 9, 0.55, 0.05), tuft_mat, area, 260, procedural_seed + 70 + v, 3.0, 8.0,
			Vector2(0.7, 1.4), side_only, false, 0.12)
