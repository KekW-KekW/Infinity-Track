extends "res://scripts/car_base.gd"
## Cat Tree Car (cat_car_1). Built in code at load after the reference picture of a sunlit indoor cat room on Earth:
##   - the room (cat_room_builder.gd): varnished plank floor, cream plaster walls, timber corner posts, a beamed ceiling, three tall
##     double windows onto a green back yard with trees, flower beds, a fence and the neighbours' houses, the 6-panel ENTRANCE door
##     with its hanging sign on one end wall and the open EXIT doorway with a lit EXIT sign on the other
##   - the giant multi-level cat tree complex (cat_tree_builder.gd): carpeted decks, sisal posts, condos with arched and round doors,
##     a wicker basket, a top lounger, a ladder, a long sisal ramp, rope-and-plank bridges and a hammock
##   - the props (cat_props_builder.gd): litter tray with raked litter, poops and a scoop, catcher mat, bowls and feeders, scratching
##     posts, wall shelf and cubby, crinkle tunnel, pillows and round beds, rugs, sisal boards, steps, toy crates and toys
##   - nine cats (cat_enemy.gd + cat_model.gd), one of each breed in the picture, perched, walking the bridge or patrolling the floor
## The cats are CALM and never attack first. HIVE-AGGRO: hurting any one cat enrages every cat; they leap down and swarm Space Nomad.
## The EXIT is open from the start (walk through the EXIT doorway). Defeated cats burst into Data Chips.
## Materials: cat_room_materials.gd, shaders in res://assets/cat_car/shaders/. Tune from the Inspector, group "Cat Tree Car".

const CatScript := preload("res://scripts/cat_enemy.gd")
const Mats := preload("res://scripts/cat_room_materials.gd")
const Room := preload("res://scripts/cat_room_builder.gd")
const TreeBuilder := preload("res://scripts/cat_tree_builder.gd")
const Props := preload("res://scripts/cat_props_builder.gd")
const CatNav := preload("res://scripts/ikea_nav.gd")
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const SIGN_FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf"

## Cat tree footprint centre (room metres, before cat_room_scale).
const TREE_POS := Vector3(-4.2, 0.0, 1.5)
## Floor waypoints the floor cats patrol between (room metres).
const PATROL_POINTS := [Vector3(6.5, 0.0, 10.0), Vector3(7.6, 0.0, -1.5), Vector3(6.0, 0.0, -11.0), Vector3(2.6, 0.0, -16.5),
	Vector3(6.8, 0.0, -21.5), Vector3(10.2, 0.0, -14.0), Vector3(10.4, 0.0, 4.2), Vector3(8.6, 0.0, 12.0), Vector3(1.5, 0.0, -13.8),
	Vector3(-1.0, 0.0, -14.5)]

@export_group("Cat Tree Car")
## Size of the whole room (walls, windows, props, layout). Space Nomad and the cats keep their own size.
@export_range(0.8, 1.5, 0.01) var cat_room_scale: float = 1.0
## Size of the giant cat tree complex (1.0 = about 16 m long, 7 m to the top perch). The cats keep their size.
@export_range(0.6, 1.4, 0.01) var cat_tree_scale: float = 1.0
## How many cats spawn, in this order: tuxedo, calico, Siamese, Persian, tabby, Maine Coon, ragdoll, British Shorthair, orange.
@export_range(1, 9) var cat_count: int = 9
## Walking speed (m/s) of calm cats on the bridge and on floor patrols.
@export_range(0.3, 4.0, 0.05) var cat_patrol_speed: float = 1.6
## Strength of the sunlight through the windows (also the sky and the bounce light indoors). 1 = midday.
@export_range(0.0, 2.5, 0.05) var cat_daylight_intensity: float = 1.0
## Data Chips each defeated cat bursts into (random, inclusive).
@export_range(0, 20) var cat_chip_reward_min: int = 1
@export_range(0, 20) var cat_chip_reward_max: int = 3
## Uniform scale of the litter tray (1.0 = 2.8 x 2.0 m tray).
@export var litterbox_scale: float = 1.6
## Poops sitting in the litter.
@export_range(0, 12) var litterbox_poop_count: int = 3
## Hit points of every cat (laser light blade does 1.0 per slash).
@export var cat_max_hp: float = 3.0
## Cat sprint speed once provoked (m/s).
@export var cat_swarm_speed: float = 7.5
## HP Space Nomad loses per pounce / claw that lands.
@export var cat_scratch_damage: float = 6.0
## Seconds between a cat's pounces while swarming.
@export var cat_pounce_cooldown: float = 1.6
## Element of this car and its cats (1.5x triangle: Fire beats Earth, Earth beats Water, Water beats Fire).
@export_enum("None", "Fire", "Water", "Earth") var cat_car_element: String = "Earth"

@export_group("Graphics Pass")
## Master switch of the graphics pass (grade, light shafts, dust motes, floor debris, shadows budget, enemy accents). Visual only.
@export var graphics_pass_enabled: bool = true
## 0 off, 1 low, 2 medium, 3 high.
@export_range(0, 3) var graphics_quality_tier: int = 2
@export_range(0.0, 1.0, 0.05) var color_grade_strength: float = 0.7
@export_range(0.0, 1.5, 0.05) var god_ray_strength: float = 0.6
@export_range(0.0, 3.0, 0.05) var ambient_particle_amount: float = 1.0
## Density of the instanced floor debris (fur tufts and kibble crumbs).
@export_range(0.0, 3.0, 0.05) var foliage_density: float = 1.0
@export_range(0.0, 2.0, 0.05) var foliage_wind_strength: float = 0.5
@export_range(0.0, 1.0, 0.05) var enemy_particle_amount: float = 0.5
@export_range(0, 4) var max_shadowed_local_lights: int = 4
@export_range(0.0, 1.0, 0.05) var emissive_fake_light_strength: float = 0.5

## Thickness of the sunbeam haze (needs the Forward+ renderer; 0 = off).
@export_range(0.0, 0.05, 0.001) var sunbeam_haze_density: float = 0.012

var cats_provoked: bool = false
var mats: Mats
var room: Room
var tree: TreeBuilder
var props: Props
var hall: Node3D
var nav: CatNav
var sun: DirectionalLight3D
var _sign_font: Font

func _init() -> void:
	car_element = cat_car_element
	car_display_name = "ENTERING: CAT TREE CAR"

func _init_theme() -> void:
	car_element = cat_car_element
	car_title = "CAT ROOM"
	accent = Color(2.0, 1.25, 0.55)
	hit_text_color = Color(1.0, 0.8, 0.5)

func _start_prompt() -> String:
	return "THE CATS ARE CALM // THE EXIT IS OPEN"

func _counter_text() -> String:
	return "EXIT OPEN"

func _update_counter() -> void:
	super._update_counter()
	if counter_label != null:
		if cats_provoked:
			counter_label.text = "CATS ENRAGED // %d LEFT" % _mobs_left()
		else:
			counter_label.text = ""

## Every 3D label in this car uses the plain sign font (JetBrains Mono), not the frosty one; the 2D banner keeps the project font.
func _add_label3d(parent: Node, text: String, pos: Vector3, col: Color, size: int, pixel: float) -> Label3D:
	var l: Label3D = super(parent, text, pos, col, size, pixel)
	if _sign_font == null and ResourceLoader.exists(SIGN_FONT_PATH):
		_sign_font = load(SIGN_FONT_PATH) as Font
	if _sign_font != null:
		l.font = _sign_font
	return l

# ---------------------------------------------------------------- environment

## Bright day sky outside, sunlight through the windows, warm bounce light indoors.
func _build_environment() -> void:
	var d := cat_daylight_intensity
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.3, 0.52, 0.88)
	sky_mat.sky_horizon_color = Color(0.74, 0.84, 0.94)
	sky_mat.ground_horizon_color = Color(0.62, 0.68, 0.6)
	sky_mat.ground_bottom_color = Color(0.3, 0.36, 0.28)
	sky_mat.sky_energy_multiplier = maxf(d, 0.05)
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.98, 0.9, 0.8)
	env.ambient_light_energy = 0.32 + 0.22 * d
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 1.0
	env.ssao_intensity = 1.6
	env.ssil_enabled = true
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.9
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.basis = Basis.looking_at(Vector3(0.74, -0.5, -0.45).normalized(), Vector3.UP)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 2.3 * d
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)

# ---------------------------------------------------------------- world

func _build_world() -> void:
	var s := cat_room_scale
	mats = Mats.new()
	hall = Node3D.new()
	hall.name = "CatRoom"
	hall.scale = Vector3.ONE * s
	world_root.add_child(hall)
	room = Room.new()
	room.build(self, mats, hall)
	tree = TreeBuilder.new()
	tree.build(mats, hall, TREE_POS, cat_tree_scale)
	props = Props.new()
	props.build(mats, hall, litterbox_scale, litterbox_poop_count)
	# soft warm fill (bounce light off the sunny floor and walls); no visible fixtures, as in the picture
	var d := cat_daylight_intensity
	for x in [-6.0, 4.0]:
		for z in [12.0, 0.0, -12.0, -22.0]:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.88, 0.74)
			l.light_energy = 0.35 + 0.3 * d
			l.omni_range = 13.0
			l.omni_attenuation = 1.4
			l.position = Vector3(float(x), Room.H - 1.6, float(z))
			hall.add_child(l)
	var probe := ReflectionProbe.new()
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.box_projection = true
	probe.interior = true
	probe.size = Vector3(Room.HW * 2.0, Room.H, Room.Z_N - Room.Z_S)
	probe.position = Vector3(0.0, Room.H * 0.5, (Room.Z_N + Room.Z_S) * 0.5)
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	hall.add_child(probe)

## The EXIT is the open doorway in the far end wall: a walk-in threshold trigger, no portal frame or blocker.
func _build_exit() -> void:
	var s := cat_room_scale
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	exit_trigger.position = room.exit_threshold() * s
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(Room.EXIT_W - 0.2, 3.8, 1.6) * s
	cs.shape = sh
	exit_trigger.add_child(cs)
	add_child(exit_trigger)
	exit_blocker = null

func _hidden_chest_pos() -> Vector3:
	return Vector3(-9.8, 0.0, -23.6) * cat_room_scale

func _spawn_hidden_chest() -> void:
	var s := cat_room_scale
	var hx := (Room.HW - 1.2) * s
	HiddenChest.spawn(self, _hidden_chest_pos(), PI * 0.5, Rect2(-hx, (Room.Z_S + 1.2) * s, hx * 2.0, (Room.Z_N - Room.Z_S - 2.4) * s))

func _enemy_bounds() -> Rect2:
	var s := cat_room_scale
	var hx := (Room.HW - 0.7) * s
	return Rect2(-hx, (Room.Z_S + 0.7) * s, hx * 2.0, (Room.Z_N - Room.Z_S - 1.4) * s)

# ---------------------------------------------------------------- cats

## The EXIT is never locked in this car.
func _open_exit() -> void:
	exit_locked = false
	if exit_blocker != null:
		exit_blocker.queue_free()
		exit_blocker = null

func _tree_world(key: String) -> Vector3:
	var p: Vector3 = tree.anchors[key]
	return (TREE_POS + p * cat_tree_scale) * cat_room_scale

func _room_world(p: Vector3) -> Vector3:
	return p * cat_room_scale

func _post_build() -> void:
	_graphics_pass()
	_open_exit()
	var s := cat_room_scale
	if player != null:
		player.global_position = Vector3(Room.DOOR_X * s, 0.05, (Room.Z_N - 3.2) * s)
	nav = CatNav.new()
	nav.build(hall, Rect2(-Room.HW * s, Room.Z_S * s, Room.HW * 2.0 * s, (Room.Z_N - Room.Z_S) * s), 0.42, 0.12, 1.1)
	var B = CatScript.Breed
	var walk := PackedVector3Array()
	for p in tree.anchors["bridge_walk"]:
		walk.append((TREE_POS + (p as Vector3) * cat_tree_scale) * s)
	var front := Vector3(4.0, 0.0, 0.0) * s
	# [breed, position, mode, rest pose, yaw, on furniture, landing, node name]
	var specs: Array = [
		[B.TUXEDO, _tree_world("tuxedo"), "perch", "sit", PI * 0.5 - 0.2, false, _tree_world("tuxedo") * Vector3(1, 0, 1) + front + Vector3(0, 0, -1.0), "enemy_cat_tuxedo"],
		[B.CALICO, walk[walk.size() / 2], "bridge", "sit", PI, false, walk[walk.size() / 2] * Vector3(1, 0, 1) + front * 1.3, "enemy_cat_calico"],
		[B.SIAMESE, _tree_world("siamese"), "perch", "loaf", PI * 0.5 - 0.35, false, _tree_world("siamese") * Vector3(1, 0, 1) + front * 1.4, "enemy_cat_siamese"],
		[B.PERSIAN, _tree_world("persian"), "perch", "lie", PI * 0.5 + 0.5, false, _tree_world("persian") * Vector3(1, 0, 1) + front * 0.8, "enemy_cat_persian"],
		[B.TABBY, _tree_world("tabby"), "perch", "curl", 0.7, false, _tree_world("tabby") * Vector3(1, 0, 1) + front * 0.9, "enemy_cat_tabby"],
		[B.MAINE_COON, _tree_world("maine_coon"), "perch", "sphinx", PI * 0.5 + 0.25, false, _tree_world("maine_coon") * Vector3(1, 0, 1) + front * 0.7, "enemy_cat_maine_coon"],
		[B.RAGDOLL, _room_world(props.anchors["ragdoll"]), "floor", "lie", -0.7, true, Vector3.INF, "enemy_cat_ragdoll"],
		[B.BRITISH_SHORTHAIR, _room_world(props.anchors["british"]), "floor", "loaf", PI * 0.62, true, Vector3.INF, "enemy_cat_british_shorthair"],
		[B.ORANGE, _room_world(Vector3(-1.2, 0.0, -20.8)), "floor", "curl", -2.3, false, Vector3.INF, "enemy_cat_orange"],
	]
	var patrol: Array = []
	for p in PATROL_POINTS:
		patrol.append((p as Vector3) * s)
	var n := clampi(cat_count, 1, specs.size())
	for i in n:
		var sp: Array = specs[i]
		var props_d := {
			"breed": sp[0],
			"hp": cat_max_hp,
			"max_hp": cat_max_hp,
			"move_speed": cat_swarm_speed,
			"patrol_speed": cat_patrol_speed,
			"contact_damage": cat_scratch_damage,
			"pounce_cooldown": cat_pounce_cooldown,
			"mode": sp[2],
			"rest_pose": sp[3],
			"on_furniture": sp[5],
			"landing": sp[6],
			"nav": nav,
			"chip_reward_min": cat_chip_reward_min,
			"chip_reward_max": cat_chip_reward_max,
			"enemy_element": cat_car_element if cat_car_element != "None" else "",
			"bounds": _enemy_bounds(),
			"sleepy": sp[0] == B.ORANGE,
		}
		if sp[2] == "floor":
			props_d["patrol_points"] = patrol
		if sp[2] == "bridge":
			props_d["walk_path"] = walk
		var c := _spawn_enemy(CatScript, props_d, sp[1], sp[4], sp[7])
		c.connect("provoked", _on_cat_provoked)

## Any cat taking damage enrages every surviving cat (hive aggro).
func _on_cat_provoked(_cat: Node3D) -> void:
	if cats_provoked:
		return
	cats_provoked = true
	for e in enemies:
		if is_instance_valid(e) and e.has_method("enrage"):
			e.call("enrage")
	_show_banner(_helper("YOU ANGERED THE CATS // RUN OR FIGHT", "YOU ANGERED THE CATS"))
	_set_prompt("THE SWARM IS COMING // THE EXIT IS STILL OPEN")
	_update_counter()

# ---------------------------------------------------------------- graphics pass (visual only)

func _graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c):
		return
	var env: Environment = null
	for n in get_children():
		if n is WorldEnvironment:
			env = (n as WorldEnvironment).environment
	if env != null and GKit.SDK.forward_plus() and sunbeam_haze_density > 0.0 and int(c["graphics_quality_tier"]) >= 2:
		# thin warm haze so the sun shows as shafts through the window wall (kept low: cats stay readable)
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = sunbeam_haze_density
		env.volumetric_fog_albedo = Color(1.0, 0.94, 0.84)
		env.volumetric_fog_length = 48.0
		env.volumetric_fog_anisotropy = 0.55
		env.volumetric_fog_sky_affect = 0.0
		env.volumetric_fog_ambient_inject = 0.1
	# sunny-day grade: warm highlights, slightly cool shadows
	GKit.apply_world(self, c, env, sun, {"brightness": 1.0, "contrast": 1.06, "saturation": 1.1, "shadow": Color(0.94, 0.96, 1.04),
			"high": Color(1.07, 1.02, 0.94), "god_ray": 2.2, "glow_cap": 6.0})
	GKit.cap_shadowed_lights(c, hall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_instance_valid(player):
		return
	GKit.ambient_particles(player, c, {"name": "GPDust", "amount": 220, "extents": Vector3(6.0, 2.4, 8.0), "size": 0.035, "lifetime": 9.0,
			"color": Color(1.0, 0.93, 0.78, 0.55), "velocity": Vector3(0.02, 0.015, 0.0), "turbulence": 0.2, "range": 45.0})
	_gp_floor_debris(c)
	for e in enemies:
		if is_instance_valid(e):
			GKit.apply_enemy_look(e, c, "enemy_cloth", Color(1.0, 0.9, 0.7), {"kind": "sparks", "color": Color(1.0, 0.92, 0.75, 0.35), "amount": 0.5, "height": 0.35})

## Fur tufts and kibble crumbs on the plank floor (MultiMesh, no collision), clear of the doors.
func _gp_floor_debris(c: Dictionary) -> void:
	var area := Rect2(-Room.HW + 0.8, Room.Z_S + 1.0, (Room.HW - 0.8) * 2.0, Room.Z_N - Room.Z_S - 2.0)
	var door := Vector3(Room.DOOR_X, 0.0, Room.Z_N)
	var exit_p: Vector3 = room.exit_threshold()
	var keep := func(lp: Vector3) -> bool:
		return Vector2(lp.x - door.x, lp.z - door.z).length() > 3.0 and Vector2(lp.x - exit_p.x, lp.z - exit_p.z).length() > 3.0
	var sdk := GKit.make_sdk(self, c)
	var km := StandardMaterial3D.new()
	km.albedo_color = Color(0.46, 0.27, 0.14)
	km.roughness = 0.6
	GKit._pbr_apply(sdk, km, "wood", {"bump": 0.8})
	GKit.scatter(hall, c, GKit.blob_mesh(int(c["procedural_seed"]), 0.03, 0.3, 0.7, 6, 8), km, area, 140, int(c["procedural_seed"]), 3.0, 8.0, Vector2(0.7, 1.3), keep, false)
	var fm := GKit.sway_material(c, Color(0.55, 0.45, 0.33), Color(0.9, 0.82, 0.68), 0.25, 0.0)
	GKit.scatter(hall, c, GKit.grass_mesh(int(c["procedural_seed"]) + 5, 5, 0.1, 0.01), fm, area, 110, int(c["procedural_seed"]) + 9, 3.0, 8.0, Vector2(0.8, 1.5), keep)
