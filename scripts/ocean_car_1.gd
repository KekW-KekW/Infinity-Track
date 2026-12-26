extends Node3D
## Flooded Ocean Train Car (ocean_car_1).
## The player spawns swimming (ocean_swim.gd: WASD + camera pitch, Space up, Ctrl down) with the same laser
## light blade slash as the other cars. Sharks and electric eels (ocean_enemy.gd) hunt the water; the EXIT
## gate across the far end stays LOCKED (counter in the project's Monoton font) until the required threats
## are defeated. Damage goes through the global PlayerHealth + HealthHUD (health bar, low-health red vignette,
## YOU DIED -> Main Menu intro). The train_car_wobble node lives in ocean_car_1.tscn (underwater current surge).
##
## The car itself is modelled in ocean_builder.gd (hull, windows, trench, wrecks), ocean_flora.gd (plants and corals) and
## ocean_outside.gd (the deep sea behind the glass); surfaces come from ocean_materials.gd and assets/ocean.
##
## Tune everything from the Inspector on the root node:
##   max_health, low_health_threshold, swim_speed, swim_buoyancy, shark_charge_speed,
##   eel_shock_range, death_screen_delay (and required_kills_to_unlock);
##   ocean_water_fog_density, ocean_caustic_intensity, ocean_bubble_spawn_rate, ocean_current_strength,
##   shark_count, eel_count, ocean_chip_reward_min, ocean_chip_reward_max.

const EnemyScript := preload("res://scripts/ocean_enemy.gd")
const SwimScript := preload("res://scripts/ocean_swim.gd")
const HealthHUDScript := preload("res://scripts/health_hud.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const BladeSfx := preload("res://scripts/blade_sfx.gd")
const BladeWall := preload("res://scripts/blade_wall.gd")
const Builder := preload("res://scripts/ocean_builder.gd")
const SeaMaterials := preload("res://scripts/ocean_materials.gd")
const Flora := preload("res://scripts/ocean_flora.gd")
const Outside := preload("res://scripts/ocean_outside.gd")
const HiddenChest := preload("res://scripts/hidden_chest.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const SEA_DIR := "res://assets/ocean/"
const EXIT_SUB_TEXT_DEFAULT := "RETURN TO STATION // OCEAN CAR"

const K_SHARK := 0
const K_EEL := 1

const CORRIDOR_HALF_WIDTH := 13.0 # doubled floor (was 6.5)
const Z_MIN := -73.0 # doubled floor (was -27.7)
const Z_MAX := 17.6
const ENEMY_MAX_Y := 5.6
const ENEMY_CLEARANCE := 0.8 # sharks and eels keep this far above the seabed
const EXIT_Z := Builder.END_B # the EXIT bulkhead; its airlock chamber reaches a little further
## Spots written for the original floor are mapped onto the doubled floor with _pv() (x and z doubled from the entrance end).
const LAYOUT_SCALE := 2.0
const SLASH_HALF_ANGLE_DEG := 70.0

const CYAN := Color(0.22, 1.95, 2.35)
const MAGENTA := Color(2.35, 0.32, 1.85)
const LOCK_FIELD := 0.5 # strength of the red field over the locked door
const LOCK_RED := Color(2.3, 0.22, 0.26)

@export_group("Helper Text")
## Objective / hint lines at the bottom of the screen. Off = hidden; only prompts marked necessary (_set_key_prompt)
## still show. The ATTACK HINTS cheat also turns them back on.
@export var show_helper_prompts: bool = false
@export_group("Ocean Water")
## How fast the water swallows the distance (fog per metre). 0.01 = clear, 0.024 = default, 0.06 = murky.
@export_range(0.0, 0.2, 0.001) var ocean_water_fog_density: float = 0.024:
	set(v):
		ocean_water_fog_density = v
		_apply_water()
## Brightness of the cyan / magenta light nets playing over every surface. 0 = off.
@export_range(0.0, 4.0, 0.05) var ocean_caustic_intensity: float = 1.0:
	set(v):
		ocean_caustic_intensity = v
		_apply_water()
## Bubbles per second from each vent (there are about 30 vents). 0 = none.
@export_range(0.0, 60.0, 0.5) var ocean_bubble_spawn_rate: float = 14.0:
	set(v):
		ocean_bubble_spawn_rate = v
		_apply_water()
## Strength of the visible current: how far kelp and grass lean, how fast the ribbons and drifting specks move. Does not push the player.
@export_range(0.0, 3.0, 0.05) var ocean_current_strength: float = 1.0:
	set(v):
		ocean_current_strength = v
		_apply_water()

@export_group("Health & Death")
@export var max_health: float = 100.0
## Fraction of max_health under which the pulsing red screen edge appears (0.3 = 30%).
@export_range(0.0, 1.0, 0.01) var low_health_threshold: float = 0.30
## Seconds the YOU DIED screen stays before returning to the Main Menu intro.
@export var death_screen_delay: float = 4.0

@export_group("Swimming")
## Top swim speed in m/s.
@export var swim_speed: float = 4.6
## Amplitude (m/s) of the idle float/bob. 0 = still.
@export var swim_buoyancy: float = 0.35

@export_group("Ocean Enemies")
## Number of techno sharks (3 patrol lanes; further sharks share a lane at another height).
@export_range(0, 12) var shark_count: int = 3
## Number of electric eels (each one circles a column; there are 6 columns).
@export_range(0, 12) var eel_count: int = 3
## Shark charging-bite speed in m/s (player swims at swim_speed).
@export var shark_charge_speed: float = 15.0
## Radius in metres of the electric eel's shock burst.
@export var eel_shock_range: float = 3.5
## Techno shark visual: model size multiplier (the model is ~1.1 m long unscaled).
@export var techno_shark_scale: float = 2.8
## Swim/lunge animation speed multiplier.
@export var techno_shark_anim_speed: float = 1.0
## Yaw offset in degrees so the model's nose faces its swim direction (try -90, 90 or 180).
@export var techno_shark_flip_offset: float = -90.0
## Techno eel visual (assets/hub or assets/enemies, any .glb with "eel" in its name): size multiplier.
@export var techno_eel_scale: float = 2.0
## Eel swim/shock animation speed multiplier.
@export var techno_eel_anim_speed: float = 1.0
## Yaw offset in degrees so the eel's head faces its swim direction (try -90, 90 or 180).
@export var techno_eel_flip_offset: float = -90.0
## Color multiplier on the eel model (purple-blue by default so it reads apart from the sharks/fish).
@export var techno_eel_tint: Color = Color(0.62, 0.5, 1.0)
## Soft purple-blue glow strength on the eel at rest (0 = tint only).
@export_range(0.0, 3.0, 0.05) var techno_eel_tint_glow: float = 0.45
## Seconds of tail-thruster charge glow (telegraph) before the shark lunges.
@export var thruster_charge_time: float = 0.75
## Thruster lunge speed in m/s (the player swims at swim_speed).
@export var thruster_lunge_speed: float = 22.0
## Seconds the thruster burst lasts.
@export var thruster_burst_duration: float = 0.5
## Threats that must be defeated to unlock EXIT (clamped to the number spawned).
@export var required_kills_to_unlock: int = 6

@export_group("Data Chips")
## Data Chips dropped by each shark or eel: a random number from min to max.
@export_range(0, 20) var ocean_chip_reward_min: int = 1
@export_range(0, 20) var ocean_chip_reward_max: int = 3

@export_group("Laser Light Blade")
@export var blade_attack_cooldown: float = 0.65 # Dec 16: tier 1 speed (was 0.45)
@export var blade_damage: float = 1.0
@export var blade_reach: float = 2.6
@export var blade_hit_delay: float = 0.14
@export var blade_anim_speed: float = 1.0
@export var blade_anim_names: PackedStringArray = PackedStringArray(["sword_regular_a", "sword_regular_b"])

@export_group("Techno Surfaces")
## Wall texture repeats per metre (world-space triplanar; 0.25 = one tile every 4 m).
@export_range(0.02, 2.0, 0.01) var techno_wall_tile_scale: float = 0.25
## Floor texture repeats per metre (0.2 = one tile every 5 m).
@export_range(0.02, 2.0, 0.01) var techno_floor_tile_scale: float = 0.2
## Ceiling texture repeats per metre.
@export_range(0.02, 2.0, 0.01) var techno_ceiling_tile_scale: float = 0.15
## Glow of the texture's cyan/magenta neon lines (emission energy; keep low, bloom is on).
@export_range(0.0, 6.0, 0.05) var techno_neon_emission: float = 1.0

@export_group("Flow")
@export var hub_scene_path: String = "res://scenes/hub.tscn"
@export var exit_transition_delay: float = 0.65
## Shows "ENTERING: OCEAN CAR — ELEMENT: WATER" when the car loads.
@export var show_room_banner: bool = true
## Car entered from the unlocked EXIT (boss car). Bare name or full res:// path; empty returns to the hub station.
@export var next_level_scene: String = ""
@export var spawn_position: Vector3 = Vector3(0.0, 3.0, 14.0)

var player: CharacterBody3D
var project_font: Font
var field_shader: Shader
var arc_shader: Shader

var enemies: Array[Node3D] = []
var total_enemies: int = 0
var kills: int = 0
var required_kills: int = 1
var exit_locked: bool = true
var is_exiting: bool = false
var next_slash_time_msec: int = 0
var combo_index: int = 0

var exit_trigger: Area3D
var exit_blocker: StaticBody3D
var exit_shield: MeshInstance3D
var exit_sub_label: Label3D
var exit_doors: Array[MeshInstance3D] = [] # left and right leaf of the airlock
var sea_mats: RefCounted
var outside: RefCounted
var water_env: Environment
var sky_mat: ShaderMaterial
var _bubble_streams: Array = [] # [GPUParticles3D, strength]
var _snow: GPUParticles3D
var _flickers: Array = [] # [OmniLight3D, full energy]
var _exit_lights: Array[OmniLight3D] = []
var _beacon_mat: StandardMaterial3D
var _sea_models: Dictionary = {} # file name -> {mesh, xform}
var _chest_mat: ShaderMaterial
var swim: Node
var health_hud: CanvasLayer

var hud: CanvasLayer
var counter_label: Label
var prompt_label: Label
var banner_label: Label
var hit_label: Label
var hint_label: Label
var complete_label: Label
var entry_flash: ColorRect
var hit_tween: Tween
var banner_tween: Tween
var _time: float = 0.0

func _ready() -> void:
	process_physics_priority = 10 # after the player and the enemies, so the seabed / roof limits below have the last word
	player = get_node_or_null("Player") as CharacterBody3D
	project_font = _load_project_font()
	field_shader = _make_field_shader()
	arc_shader = _make_arc_shader()
	_build_environment()
	_build_world()
	_build_exit()
	_apply_water()
	_spawn_enemies()
	_graphics_pass.call_deferred()
	HiddenChest.spawn(self, Vector3(8.6, 0.0, -66.0), -0.8, Rect2(-11.5, -68.5, 23.0, 84.5)) # small hidden chest somewhere on the seabed
	_build_hud()

	# Global health bar / vignette / death flow, and the swimming controller.
	health_hud = HealthHUDScript.new()
	health_hud.name = "HealthHUD"
	health_hud.set("max_health", max_health)
	health_hud.set("low_health_threshold", low_health_threshold)
	health_hud.set("death_screen_delay", death_screen_delay)
	health_hud.set("player_path", NodePath("../Player"))
	health_hud.set("min_data_chips_drop", ocean_chip_reward_min) # the HUD hands these to DataChips
	health_hud.set("max_data_chips_drop", maxi(ocean_chip_reward_min, ocean_chip_reward_max))
	add_child(health_hud)

	swim = SwimScript.new()
	swim.name = "OceanSwim"
	swim.set("swim_speed", swim_speed)
	swim.set("swim_buoyancy", swim_buoyancy)
	swim.set("player_path", NodePath("../Player"))
	add_child(swim)

	if player != null:
		player.global_position = spawn_position
		if player.has_method("set_controls_enabled"):
			player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
		_add_player_glow()
	_update_counter()
	_set_key_prompt("SPACE: SWIM UP // CTRL: SWIM DOWN")

	if entry_flash != null:
		entry_flash.color = Color(0.0, 0.25, 0.35, 1.0)
		var tw := create_tween()
		tw.tween_property(entry_flash, "color:a", 0.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if total_enemies == 0:
		_unlock_exit()
	if show_room_banner: # takes over from the automatic two-line banner of the element system, which waits two frames
		for k in 4:
			await get_tree().process_frame
			if not is_inside_tree():
				return
		var el := get_node_or_null("/root/Elements")
		if el != null and el.has_method("show_banner"):
			el.call("show_banner", "%s — ELEMENT: %s" % ["ENTERING: OCEAN CAR", "WATER"], "")

func _load_project_font() -> Font:
	if ResourceLoader.exists(FONT_PATH):
		var f := load(FONT_PATH) as Font
		if f != null:
			return f
	if FileAccess.file_exists(FONT_PATH):
		var ff := FontFile.new()
		ff.data = FileAccess.get_file_as_bytes(FONT_PATH)
		return ff
	return null

# ---------------------------------------------------------------- atmosphere

func _build_environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load(SEA_DIR + "shaders/deep_sky.gdshader")
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.24, 0.46, 0.54)
	env.ambient_light_energy = 0.95
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.006, 0.085, 0.130)
	env.fog_sky_affect = 0.0
	env.fog_height = -1.0
	env.fog_height_density = 0.05 # the trench and the drop-off outside sink into the dark
	env.volumetric_fog_enabled = true
	env.volumetric_fog_albedo = Color(0.30, 0.78, 0.92)
	env.volumetric_fog_emission = Color(0.0, 0.035, 0.055)
	env.volumetric_fog_emission_energy = 0.35
	env.volumetric_fog_length = 42.0
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_ambient_inject = 0.15
	env.volumetric_fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.85
	env.glow_strength = 1.0
	env.glow_bloom = 0.06
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var we := WorldEnvironment.new()
	we.name = "OceanEnvironment"
	we.environment = env
	add_child(we)
	water_env = env

	# Light from the surface: it falls through the skylights and windows, and the fog turns it into shafts.
	var sun := get_node_or_null("WaterLight") as DirectionalLight3D
	if sun != null:
		sun.light_color = Color(0.40, 0.84, 1.0)
		sun.light_energy = 1.0
		sun.light_volumetric_fog_energy = 7.0
		sun.shadow_enabled = true
		sun.shadow_blur = 2.5
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = 48.0
		sun.look_at_from_position(Vector3(5.0, 14.0, 4.0), Vector3.ZERO)

## Pushes the ocean_* tuning values into fog, shaders and particles; also runs when one of them is changed while the car is running.
func _apply_water() -> void:
	if water_env != null:
		water_env.fog_density = ocean_water_fog_density
		water_env.volumetric_fog_density = ocean_water_fog_density * 0.45
	if sea_mats != null:
		sea_mats.set_all("caustic_intensity", ocean_caustic_intensity)
		sea_mats.set_all("current", ocean_current_strength)
	for b: Array in _bubble_streams: # [particles, strength]
		var p: GPUParticles3D = b[0]
		var n := int(round(ocean_bubble_spawn_rate * float(b[1]) * p.lifetime))
		p.emitting = n > 0
		if n > 0 and p.amount != n:
			p.amount = n
	if _snow != null:
		(_snow.process_material as ParticleProcessMaterial).gravity = Vector3(0.0, -0.02, -0.28 * ocean_current_strength)

func _add_player_glow() -> void:
	var glow := OmniLight3D.new()
	glow.name = "PlayerHalo"
	glow.light_color = Color(0.6, 0.95, 1.0)
	glow.light_energy = 1.1
	glow.omni_range = 7.0
	glow.position = Vector3(0.0, 1.6, 0.0)
	glow.shadow_enabled = false
	glow.light_volumetric_fog_energy = 0.15
	player.add_child(glow)

# ---------------------------------------------------------------- world building

func _neon(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	return m

func _add_mesh(parent: Node, n: String, mesh: Mesh, shadows: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _build_world() -> void:
	var root := Node3D.new()
	root.name = "OceanCarWorld"
	add_child(root)
	sea_mats = SeaMaterials.new()
	sea_mats.caustic = ocean_caustic_intensity
	sea_mats.current = ocean_current_strength
	var mats: Dictionary = sea_mats.car(techno_wall_tile_scale, techno_floor_tile_scale, techno_ceiling_tile_scale, techno_neon_emission)

	# The carriage itself (ocean_builder.gd). Glass and lamps go into meshes of their own because they must not cast shadows.
	var b := Builder.new()
	b.build()
	b.door_leaves()
	for a: String in b.m.areas.keys():
		var clear := {}
		for k: String in ["glass", "cyan", "magenta", "lampc", "lampm", "lampw"]:
			if b.m.areas[a].has(k):
				clear[k] = b.m.areas[a][k]
				b.m.areas[a].erase(k)
		if a == "bed":
			_add_ground(root, b.m.commit(a, mats))
			continue
		if a == "door_l" or a == "door_r":
			var leaf := _add_mesh(root, a, b.m.commit(a, mats), false)
			leaf.position = Vector3(0.0, 0.08, Builder.END_B - 0.42)
			exit_doors.append(leaf)
			continue
		if a.begins_with("bolts"):
			_add_mesh(root, a, b.m.commit(a, mats), false).visibility_range_end = 30.0
			continue
		_add_mesh(root, a.capitalize(), b.m.commit(a, mats), true)
		if not clear.is_empty():
			b.m.areas["clear"] = clear
			_add_mesh(root, a.capitalize() + "Clear", b.m.commit("clear", mats), false)
			b.m.areas.erase("clear")
	_add_colliders(root, b)
	for l: Array in b.lamps:
		_add_lamp(root, l[0], l[1], l[2], l[3], l[4])
	for c: Array in b.chests:
		_add_treasure_chest(root, c)

	# Living things, the view outside, and the water itself.
	var flora := Flora.new()
	flora.materials(sea_mats)
	flora.model()
	flora.plant(b)
	var inside := Node3D.new()
	inside.name = "Flora"
	root.add_child(inside)
	flora.flush(inside, 46.0, true)
	outside = Outside.new()
	var vista := Node3D.new()
	vista.name = "DeepSea"
	root.add_child(vista)
	outside.build(vista, sea_mats, flora)
	flora.flush(vista, 0.0, false)
	for p: Array in flora.pods:
		_add_lamp(root, p[0], p[1], 1.5, 5.0, false, 0.0)
		_add_spores(root, p[0], p[1])
	_add_bubbles(root, b)
	_add_marine_snow(root)
	_add_currents(root)
	for r: Array in b.rays:
		_add_ray(root, r[0], r[1])

func _add_ground(root: Node3D, mesh: ArrayMesh) -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var gmi := MeshInstance3D.new()
	gmi.mesh = mesh
	gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.add_child(gmi)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	ground.add_child(cs)
	root.add_child(ground)

func _add_colliders(root: Node3D, b: RefCounted) -> void:
	var sb := StaticBody3D.new()
	sb.name = "Hull"
	for s: Dictionary in b.solids:
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = s["size"]
		cs.shape = shape
		cs.transform = s["xf"]
		sb.add_child(cs)
	for s: Array in b.sticks: # bones, columns, the anchor
		var d: Vector3 = s[1] - s[0]
		var cs := CollisionShape3D.new()
		var shape := CapsuleShape3D.new()
		shape.radius = s[2]
		shape.height = d.length() + shape.radius * 2.0
		cs.shape = shape
		cs.transform = Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())), (s[0] + s[1]) * 0.5)
		sb.add_child(cs)
	root.add_child(sb)

func _add_lamp(root: Node3D, pos: Vector3, col: Color, energy: float, reach: float, flicker: bool, haze: float = 1.6) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = col
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.3
	lamp.shadow_enabled = false
	lamp.light_volumetric_fog_energy = haze
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 38.0
	lamp.distance_fade_length = 12.0
	lamp.position = pos
	root.add_child(lamp)
	if flicker:
		_flickers.append([lamp, energy])

func _quad_material(shader_name: String, params: Dictionary) -> ShaderMaterial:
	return sea_mats.shader(shader_name, params)

## Streams of bubbles from broken pipes, the wrecks and cracks in the seabed. Each one lives exactly as long as it needs to reach the roof.
func _add_bubbles(root: Node3D, b: RefCounted) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var spots: Array = b.vents.duplicate()
	for k in 14: # cracks in the seabed
		var z := lerpf(9.0, -62.0, (k + rng.randf()) / 14.0)
		var x := Builder.trench_c(z) + rng.randf_range(-3.4, 3.4) if k % 3 != 0 else rng.randf_range(-11.0, 11.0)
		spots.append([Vector3(x, Builder.ground(x, z), z), rng.randf_range(0.7, 1.5)])
	var card := QuadMesh.new()
	card.size = Vector2.ONE
	card.material = _quad_material("bubble", {})
	for s: Array in spots:
		var pos: Vector3 = s[0]
		var p := GPUParticles3D.new()
		p.name = "Bubbles"
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.12 + 0.1 * float(s[1])
		pm.direction = Vector3.UP
		pm.spread = 7.0
		pm.initial_velocity_min = 1.0
		pm.initial_velocity_max = 1.45
		pm.gravity = Vector3.ZERO
		pm.scale_min = 0.025
		pm.scale_max = 0.11
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 0.5
		pm.turbulence_noise_scale = 3.0
		pm.turbulence_influence_min = 0.02
		pm.turbulence_influence_max = 0.07
		var grow := Curve.new()
		grow.add_point(Vector2(0.0, 0.35))
		grow.add_point(Vector2(1.0, 1.0))
		var gt := CurveTexture.new()
		gt.curve = grow
		pm.scale_curve = gt
		p.process_material = pm
		p.draw_pass_1 = card
		p.lifetime = maxf((Builder.ceiling(pos.x) - pos.y - 0.3) / 1.4, 1.0)
		p.preprocess = p.lifetime
		p.randomness = 0.6
		p.fixed_fps = 30
		p.position = pos
		p.visibility_aabb = AABB(Vector3(-2.5, -1.0, -2.5), Vector3(5.0, 14.0, 5.0))
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(p)
		_bubble_streams.append([p, s[1]])

func _soft_dot(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	var g := GradientTexture2D.new()
	var ramp := Gradient.new()
	ramp.set_color(0, Color.WHITE)
	ramp.set_color(1, Color(1, 1, 1, 0))
	g.gradient = ramp
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(0.5, 0.0)
	g.width = 32
	g.height = 32
	m.albedo_texture = g
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 0.4
	m.distance_fade_max_distance = 1.6
	return m

func _fade_curve() -> GradientTexture1D:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.75, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	var t := GradientTexture1D.new()
	t.gradient = ramp
	return t

## Specks of drifting organic dust around the camera; they show which way the current runs.
func _add_marine_snow(root: Node3D) -> void:
	_snow = GPUParticles3D.new()
	_snow.name = "MarineSnow"
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(13.0, 6.0, 17.0)
	pm.direction = Vector3(0.0, 0.0, -1.0)
	pm.spread = 50.0
	pm.initial_velocity_min = 0.03
	pm.initial_velocity_max = 0.25
	pm.damping_min = 0.2
	pm.damping_max = 0.4
	pm.scale_min = 0.012
	pm.scale_max = 0.042
	pm.color_ramp = _fade_curve()
	_snow.process_material = pm
	var card := QuadMesh.new()
	card.size = Vector2.ONE
	card.material = _soft_dot(Color(0.55, 0.85, 0.92, 0.55))
	_snow.draw_pass_1 = card
	_snow.amount = 1100
	_snow.lifetime = 9.0
	_snow.preprocess = 9.0
	_snow.local_coords = false
	_snow.visibility_aabb = AABB(Vector3(-20, -10, -26), Vector3(40, 20, 52))
	_snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_snow.position = spawn_position
	root.add_child(_snow)

## Glowing motes that rise out of the spore pods.
func _add_spores(root: Node3D, pos: Vector3, col: Color) -> void:
	var p := GPUParticles3D.new()
	p.name = "Spores"
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.3, 0.3, 1.3)
	pm.direction = Vector3.UP
	pm.spread = 40.0
	pm.initial_velocity_min = 0.08
	pm.initial_velocity_max = 0.3
	pm.gravity = Vector3(0.0, 0.015, -0.03)
	pm.scale_min = 0.02
	pm.scale_max = 0.06
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.4
	pm.turbulence_influence_min = 0.03
	pm.turbulence_influence_max = 0.1
	pm.color_ramp = _fade_curve()
	p.process_material = pm
	var card := QuadMesh.new()
	card.size = Vector2.ONE
	card.material = _soft_dot(Color(col.r * 1.8, col.g * 1.8, col.b * 1.8, 0.9))
	p.draw_pass_1 = card
	p.amount = 46
	p.lifetime = 8.0
	p.preprocess = 8.0
	p.position = pos
	p.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 6, 6))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)

## Current ribbons: long translucent threads that wind down the car towards the EXIT.
func _add_currents(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var kit := Builder.Kit.new(6)
	kit.area("current")
	for k in 13:
		var mag := k % 4 == 2
		kit.use("magenta" if mag else "cyan", Color(rng.randf(), 0, 0))
		var z0 := 15.0 - k * 5.0 + rng.randf_range(-2.0, 2.0)
		var l := rng.randf_range(20.0, 32.0)
		var x := rng.randf_range(-7.5, 7.5)
		var y := rng.randf_range(0.8, 5.4)
		var w := rng.randf_range(0.5, 1.5)
		var ph := rng.randf() * TAU
		var pts := PackedVector3Array()
		for i in 5:
			for j in 41:
				var t := j / 40.0
				var tw := ph + t * 2.6
				var c := Vector3(x + 1.5 * sin(ph + t * 5.0) + Builder.trench_c(z0 - l * t) * 0.5, y + 0.7 * sin(ph * 2.0 + t * 6.0), z0 - l * t)
				pts.append(c + Vector3(cos(tw), sin(tw) * 0.8, 0.0) * w * (i / 4.0 - 0.5))
		kit.patch(pts, 4, 40)
	var mesh := kit.commit("current", {"cyan": _quad_material("ribbon", {"strength": 0.5}), "magenta": _quad_material("ribbon", {"strength": 0.42, "tint": Color(1.0, 0.38, 0.85)})})
	_add_mesh(root, "CurrentRibbons", mesh, false)

## Cards that thicken the light under a skylight.
func _add_ray(root: Node3D, top: Vector3, col: Color) -> void:
	var kit := Builder.Kit.new(int(absf(top.z) * 10.0))
	kit.area("ray")
	kit.use("ray")
	for k in 3:
		var yaw := PI * k / 3.0 + 0.3
		var d := Vector3(cos(yaw), 0, sin(yaw))
		var fall := Vector3(-2.6, -8.5, -2.1)
		var a := top - d * 2.1
		var c := top + d * 2.1
		kit.quad_c(a, c, c + fall + d * 0.7, a + fall - d * 0.7, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
	_add_mesh(root, "LightShaft", kit.commit("ray", {"ray": _quad_material("ray", {"strength": 0.20, "tint": col})}), false)

# ---------------------------------------------------------------- treasure chests (model from the Quaternius packs, CC0)

## Loads the chest model once and returns {mesh, xform}: xform centres it on x / z, puts its base on y = 0 and scales it to 1 m tall.
func _sea_model(model_name: String) -> Dictionary:
	if _sea_models.has(model_name):
		return _sea_models[model_name]
	var out: Dictionary = {}
	var ps := load(SEA_DIR + model_name) as PackedScene
	if ps != null:
		var inst := ps.instantiate()
		var found := inst.find_children("*", "MeshInstance3D", true, false)
		if inst is MeshInstance3D:
			found.push_front(inst)
		if not found.is_empty():
			var mi := found[0] as MeshInstance3D
			var t := Transform3D.IDENTITY
			var n: Node = mi
			while n is Node3D:
				t = (n as Node3D).transform * t
				n = n.get_parent()
			var b: AABB = t * mi.mesh.get_aabb()
			var c := b.get_center()
			var fit := Transform3D(Basis.from_scale(Vector3.ONE / b.size.y), Vector3.ZERO)
			out = {"mesh": mi.mesh, "xform": fit * Transform3D(Basis.IDENTITY, Vector3(-c.x, -b.position.y, -c.z)) * t}
		inst.free()
	_sea_models[model_name] = out
	return out

## Closed treasure chest with a matching box collider. c = [position, up, yaw, pitch, roll, size in metres].
func _add_treasure_chest(parent: Node, c: Array) -> void:
	var size: float = c[5]
	var sb := StaticBody3D.new()
	sb.name = "TreasureChest"
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(size * 0.96, size, size * 1.04)
	cs.shape = shape
	cs.position = Vector3(0.0, size * 0.5, 0.0)
	sb.add_child(cs)
	var model := _sea_model("Chest_Closed.gltf")
	if not model.is_empty():
		var mi := MeshInstance3D.new()
		mi.mesh = model["mesh"]
		mi.transform = Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3.ZERO) * (model["xform"] as Transform3D)
		if _chest_mat == null:
			_chest_mat = sea_mats.shader("chest", {"albedo_tex": (mi.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture, "wood_a": load("res://assets/lost_city/tex/wood_a.png")})
		mi.material_override = _chest_mat
		sb.add_child(mi)
	sb.transform = Transform3D(Basis(Quaternion(Vector3.UP, c[1])) * Basis.from_euler(Vector3(c[3], c[2], c[4])), c[0])
	parent.add_child(sb)

## Maps a position from the original floor layout onto the doubled floor (x and z doubled from the entrance end).
func _pv(v: Vector3) -> Vector3:
	return Vector3(v.x * LAYOUT_SCALE, v.y, Z_MAX - (Z_MAX - v.z) * LAYOUT_SCALE)

# ---------------------------------------------------------------- EXIT airlock / sign / lock

func _build_exit() -> void:
	var ex := Node3D.new()
	ex.name = "ExitPortal"
	ex.position = Vector3(0.0, 0.0, EXIT_Z)
	add_child(ex)

	var portal := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(Builder.DOOR_W * 2.0, Builder.DOOR_H)
	var pmat := ShaderMaterial.new()
	pmat.shader = _make_portal_shader()
	qm.material = pmat
	portal.mesh = qm
	portal.position = Vector3(0.0, Builder.DOOR_H * 0.5 + 0.05, -2.2)
	portal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ex.add_child(portal)

	# Sign housing over the door, beacons beside it.
	var kit := Builder.Kit.new(12)
	kit.area("sign")
	kit.use("body", Color(0.16, 0.21, 0.23, 0.4))
	kit.box(Vector3(0.0, 5.62, 0.62), Vector3(4.0, 1.3, 0.26), 0.07)
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * 1.5, 5.62, 0.34), Vector3(0.3, 0.9, 0.4), 0.04)
		kit.box(Vector3(s * 2.85, 4.55, 0.45), Vector3(0.46, 0.62, 0.3), 0.05)
	kit.use("face", Color(0.012, 0.035, 0.045))
	kit.box(Vector3(0.0, 5.62, 0.75), Vector3(3.72, 1.04, 0.03), 0.01)
	kit.use("cyan")
	for v: float in [-0.56, 0.56]:
		kit.box(Vector3(0.0, 5.62 + v, 0.765), Vector3(3.8, 0.045, 0.04))
	kit.use("magenta")
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * 1.9, 5.62, 0.765), Vector3(0.045, 1.1, 0.04))
	kit.use("beacon")
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * 2.85, 4.55, 0.6), Vector3(0.3, 0.44, 0.08), 0.03)
		kit.box(Vector3(s * 2.02, 2.1, 0.36), Vector3(0.05, 3.2, 0.05))
	_beacon_mat = _neon(LOCK_RED)
	_add_mesh(ex, "ExitSign", kit.commit("sign", {
		"body": sea_mats.sunken("paint", {"scale": 0.7, "rust_amount": 0.25, "film": 0.25}), "face": sea_mats.plain(0.4, 0.2),
		"cyan": _neon(CYAN * 0.8), "magenta": _neon(MAGENTA * 0.8), "beacon": _beacon_mat}), false)

	var title := Label3D.new()
	title.name = "ExitTitleLabel"
	title.position = Vector3(0.0, 5.73, 0.80)
	title.pixel_size = 0.0062
	title.modulate = Color(2.1, 0.52, 1.75)
	title.outline_modulate = Color(0.85, 0.12, 0.62)
	title.text = "EXIT"
	title.font_size = 124
	title.outline_size = 14
	if project_font != null:
		title.font = project_font
	ex.add_child(title)

	exit_sub_label = Label3D.new()
	exit_sub_label.name = "ExitSubLabel"
	exit_sub_label.position = Vector3(0.0, 5.27, 0.80)
	exit_sub_label.pixel_size = 0.0042
	exit_sub_label.modulate = Color(0.32, 1.85, 2.25)
	exit_sub_label.outline_modulate = Color(0.04, 0.22, 0.34)
	exit_sub_label.text = "LOCKED"
	exit_sub_label.font_size = 44
	exit_sub_label.outline_size = 8
	if project_font != null:
		exit_sub_label.font = project_font
	ex.add_child(exit_sub_label)

	for s: float in [-1.0, 1.0]: # both burn red until the threats are gone
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.16, 0.18)
		l.light_energy = 2.6
		l.omni_range = 9.0
		l.light_volumetric_fog_energy = 2.0
		l.position = Vector3(s * 2.9, 4.2, 1.5)
		ex.add_child(l)
		_exit_lights.append(l)

	# Trigger: the airlock chamber behind the door.
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	exit_trigger.position = Vector3(0.0, 2.2, EXIT_Z - 1.7)
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(Builder.DOOR_W * 2.0, 4.4, 2.4)
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)

	# Lock: the shut airlock door (the bulkhead around it is solid) and a red energy field in front of it.
	exit_blocker = StaticBody3D.new()
	exit_blocker.name = "ExitBlocker"
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(Builder.DOOR_W * 2.0 + 0.4, Builder.DOOR_H + 0.6, 0.5)
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = Vector3(0.0, Builder.DOOR_H * 0.5, EXIT_Z - 0.25)
	add_child(exit_blocker)
	exit_shield = _make_field_quad(Vector2(Builder.DOOR_W * 2.0, Builder.DOOR_H))
	exit_shield.position = Vector3(0.0, Builder.DOOR_H * 0.5 + 0.05, EXIT_Z + 0.12)
	((exit_shield.mesh as QuadMesh).material as ShaderMaterial).set_shader_parameter("fade", LOCK_FIELD)
	add_child(exit_shield)

func _make_portal_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
void fragment() {
	vec2 p = abs(UV - vec2(0.5)) * 2.0;
	float edge_x = smoothstep(0.55, 1.0, p.x);
	float edge_y = smoothstep(0.60, 1.0, p.y);
	float edge = clamp(edge_x + edge_y, 0.0, 1.0);
	float scan = 0.5 + 0.5 * sin(UV.y * 46.0 + TIME * 4.2);
	float pulse = 0.82 + 0.18 * sin(TIME * 2.6);
	vec3 cyan = vec3(0.18, 0.94, 1.0);
	vec3 mag = vec3(1.0, 0.24, 0.84);
	vec3 col = mix(cyan, mag, UV.y * 0.75 + 0.15 * scan);
	float alpha = (0.16 + 0.48 * edge + 0.08 * scan) * pulse;
	ALBEDO = col * alpha * 1.85;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
"""
	return sh

func _make_field_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float fade = 1.0;
void fragment() {
	float scan = 0.5 + 0.5 * sin(UV.y * 60.0 - TIME * 3.0);
	float edge = max(smoothstep(0.85, 1.0, abs(UV.x - 0.5) * 2.0), smoothstep(0.85, 1.0, abs(UV.y - 0.5) * 2.0));
	float a = (0.14 + 0.22 * scan + 0.5 * edge) * fade;
	ALBEDO = vec3(1.0, 0.16, 0.18) * a * 2.2;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""
	return sh

func _make_field_quad(size: Vector2) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	var mat := ShaderMaterial.new()
	mat.shader = field_shader
	qm.material = mat
	mi.mesh = qm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _make_arc_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform float progress = 0.0;
uniform float dir = 1.0;
uniform vec3 tint = vec3(1.0, 0.55, 0.28);
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.x, -p.y);
	float head = dir * mix(-1.45, 1.45, progress);
	float t = (head - a) * dir;
	float mask = step(0.0, t) * (1.0 - smoothstep(0.0, 1.2, t));
	float ring = smoothstep(0.52, 0.64, r) * (1.0 - smoothstep(0.84, 0.97, r));
	float alpha = ring * mask * (1.0 - progress * progress);
	ALBEDO = tint * 2.6; // blend_mix keeps the element color readable on bright floors too
	ALPHA = clamp(alpha, 0.0, 1.0);
}
"""
	return sh

# ---------------------------------------------------------------- enemies

func _spawn_enemies() -> void:
	# 3 sharks on open-water lanes, 3 electric eels weaving around the first three pillars.
	var lanes := [
		PackedVector3Array([_pv(Vector3(-4.0, 3.5, 9.0)), _pv(Vector3(4.0, 3.0, 9.0)), _pv(Vector3(4.0, 4.0, 0.0)), _pv(Vector3(-4.0, 3.0, 0.0))]),
		PackedVector3Array([_pv(Vector3(4.2, 4.0, -9.0)), _pv(Vector3(-4.2, 3.0, -9.0)), _pv(Vector3(-4.0, 3.5, -17.0)), _pv(Vector3(4.2, 2.5, -17.0))]),
		PackedVector3Array([_pv(Vector3(-4.5, 2.5, -21.5)), _pv(Vector3(4.5, 3.5, -21.5)), _pv(Vector3(0.0, 4.5, -23.5))]),
	]
	for i in maxi(shark_count, 0):
		var lane: PackedVector3Array = lanes[i % lanes.size()]
		if i >= lanes.size(): # same lane, started from another corner and swum a little lower
			var turn := (i / lanes.size()) % lane.size()
			lane = lane.slice(turn) + lane.slice(0, turn)
			for k in lane.size():
				lane[k].y = clampf(lane[k].y - 0.7 * (i / lanes.size()), 1.4, 5.0)
		_spawn_enemy(K_SHARK, lane[0], lane, Vector3.ZERO)
	var spots := Builder.pillar_spots()
	for i in maxi(eel_count, 0):
		var pp: Vector3 = spots[i % spots.size()]
		var ey := 3.0 if i < spots.size() else 4.6
		_spawn_enemy(K_EEL, Vector3(pp.x, ey, pp.z), PackedVector3Array(), Vector3(pp.x, ey, pp.z))
	total_enemies = enemies.size()
	required_kills = clampi(required_kills_to_unlock, 1, maxi(total_enemies, 1))

func _spawn_enemy(kind: int, pos: Vector3, lane: PackedVector3Array, anchor: Vector3) -> void:
	var e: Node3D = EnemyScript.new()
	e.set("kind", kind)
	e.set("player", player)
	e.set("bounds_min", Vector3(-CORRIDOR_HALF_WIDTH + 0.8, -3.6, Z_MIN + 1.0))
	e.set("bounds_max", Vector3(CORRIDOR_HALF_WIDTH - 0.8, ENEMY_MAX_Y, Z_MAX - 1.0))
	if kind == K_SHARK:
		e.set("charge_speed", shark_charge_speed)
		e.set("techno_shark_scale", techno_shark_scale)
		e.set("techno_shark_anim_speed", techno_shark_anim_speed)
		e.set("techno_shark_flip_offset", techno_shark_flip_offset)
		e.set("thruster_charge_time", thruster_charge_time)
		e.set("thruster_lunge_speed", thruster_lunge_speed)
		e.set("thruster_burst_duration", thruster_burst_duration)
		e.set("lane_points", lane)
		e.name = "enemy_ocean_shark"
	else:
		e.set("shock_range", eel_shock_range)
		e.set("techno_eel_scale", techno_eel_scale)
		e.set("techno_eel_anim_speed", techno_eel_anim_speed)
		e.set("techno_eel_flip_offset", techno_eel_flip_offset)
		e.set("techno_eel_tint", techno_eel_tint)
		e.set("techno_eel_tint_glow", techno_eel_tint_glow)
		e.set("anchor", anchor)
		e.name = "enemy_electric_eel"
	e.position = pos
	add_child(e)
	e.connect("defeated", _on_enemy_defeated)
	e.connect("hit_player", _on_enemy_hit_player)
	enemies.append(e)

func _on_enemy_defeated(_e: Node3D) -> void:
	kills += 1
	_update_counter()
	if exit_locked and kills >= required_kills:
		_unlock_exit()

func _on_enemy_hit_player(source: Node3D, damage: float) -> void:
	if is_exiting or player == null:
		return
	if not PlayerHealth.damage(damage):
		return
	_show_banner("%s // -%d HP" % ["SHARK BITE" if str(source.name).begins_with("enemy_ocean_shark") else "ELECTRIC SHOCK", int(damage)])
	# Knockback impulse away from the attacker (decays with the water drag).
	var away := player.global_position - source.global_position
	if away.length_squared() < 0.0001:
		away = Vector3(0.0, 0.0, 1.0)
	player.velocity += away.normalized() * 4.5
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)

# ---------------------------------------------------------------- exit lock

func _threats_left() -> int:
	var n := 0
	for e in enemies:
		if is_instance_valid(e) and bool(e.get("alive")):
			n += 1
	return n

func _update_counter() -> void:
	var done := not exit_locked
	if counter_label != null:
		if done:
			counter_label.text = ""
			counter_label.add_theme_color_override("font_color", Color(0.3, 1.0, 0.9))
		else:
			counter_label.text = "EXIT LOCKED // THREATS %d" % maxi(required_kills - kills, 0)
	if exit_sub_label != null:
		exit_sub_label.text = EXIT_SUB_TEXT_DEFAULT if done else "LOCKED // THREATS %d" % maxi(required_kills - kills, 0)

func _unlock_exit() -> void:
	exit_locked = false
	if exit_blocker != null:
		exit_blocker.queue_free()
		exit_blocker = null
	var open := create_tween().set_parallel(true)
	for k in exit_doors.size(): # the leaves slide into the bulkhead
		open.tween_property(exit_doors[k], "position:x", (-1.0 if k == 0 else 1.0) * (Builder.DOOR_W - 0.1), 1.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	for l in _exit_lights:
		open.tween_property(l, "light_color", Color(0.18, 0.92, 1.0), 0.8)
	if _beacon_mat != null:
		open.tween_property(_beacon_mat, "albedo_color", CYAN, 0.8)
	if exit_shield != null:
		var mat := (exit_shield.mesh as QuadMesh).material as ShaderMaterial
		var tw := create_tween()
		tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("fade", v), LOCK_FIELD, 0.0, 0.6)
		tw.tween_callback(exit_shield.queue_free)
		exit_shield = null
	_set_prompt("SWIM INTO THE EXIT PORTAL")
	_update_counter()
	_show_banner("EXIT UNLOCKED")

func set_exit_locked(locked: bool) -> void:
	exit_locked = locked

# ---------------------------------------------------------------- HUD

func _style_label(l: Label, size: int, col: Color, outline: Color) -> void:
	if project_font != null:
		l.add_theme_font_override("font", project_font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", outline)
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.name = "OceanHUD"
	hud.layer = 6
	add_child(hud)

	var tint := ColorRect.new()
	tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	tint.color = Color(0.0, 0.3, 0.45, 0.14)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(tint)

	entry_flash = ColorRect.new()
	entry_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	entry_flash.color = Color(0.0, 0.25, 0.35, 0.0)
	entry_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(entry_flash)

	counter_label = Label.new()
	counter_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	counter_label.offset_left = -520.0
	counter_label.offset_right = 520.0
	counter_label.offset_top = 40.0
	counter_label.offset_bottom = 100.0
	_style_label(counter_label, 28, Color(1.0, 0.35, 0.4), Color(0.1, 0.02, 0.05))
	hud.add_child(counter_label)
	counter_label.modulate.a = 0.0
	get_tree().process_frame.connect(_exit_text_tick)

	prompt_label = Label.new()
	prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_label.offset_left = -600.0
	prompt_label.offset_right = 600.0
	prompt_label.offset_top = -230.0
	prompt_label.offset_bottom = -170.0
	_style_label(prompt_label, 22, Color(0.32, 0.95, 1.0), Color(0.04, 0.06, 0.12))
	hud.add_child(prompt_label)

	banner_label = Label.new()
	banner_label.set_anchors_preset(Control.PRESET_CENTER)
	banner_label.offset_left = -520.0
	banner_label.offset_right = 520.0
	banner_label.offset_top = -180.0
	banner_label.offset_bottom = -120.0
	_style_label(banner_label, 38, Color(1.0, 0.55, 0.95), Color(0.15, 0.03, 0.14))
	banner_label.modulate.a = 0.0
	hud.add_child(banner_label)

	hit_label = Label.new()
	hit_label.text = "HIT"
	hit_label.set_anchors_preset(Control.PRESET_CENTER)
	hit_label.offset_left = -100.0
	hit_label.offset_right = 100.0
	hit_label.offset_top = -80.0
	hit_label.offset_bottom = -30.0
	_style_label(hit_label, 34, Color(1.0, 0.85, 0.4), Color(0.2, 0.05, 0.0))
	hit_label.modulate.a = 0.0
	hud.add_child(hit_label)

	hint_label = Label.new()
	hint_label.text = "SWIM INTO EXIT TO LEAVE THE OCEAN CAR"
	hint_label.visible = false
	hint_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint_label.offset_left = -520.0
	hint_label.offset_right = 520.0
	hint_label.offset_top = -120.0
	hint_label.offset_bottom = -70.0
	_style_label(hint_label, 24, Color(0.32, 0.95, 1.0), Color(0.04, 0.06, 0.12))
	hud.add_child(hint_label)

	complete_label = Label.new()
	complete_label.text = "AREA COMPLETE // RETURNING TO STATION"
	complete_label.visible = false
	complete_label.set_anchors_preset(Control.PRESET_CENTER)
	complete_label.offset_left = -520.0
	complete_label.offset_right = 520.0
	complete_label.offset_top = -36.0
	complete_label.offset_bottom = 36.0
	_style_label(complete_label, 34, Color(0.9, 1.0, 0.95), Color(0.24, 0.94, 1.0))
	hud.add_child(complete_label)

## Helper / objective prompt: hidden unless show_helper_prompts (or the ATTACK HINTS cheat) is on.
func _set_prompt(text: String) -> void:
	_set_key_prompt(text if _helpers_on() else "")

## A prompt the player truly needs: always shown.
func _set_key_prompt(text: String) -> void:
	if prompt_label != null:
		prompt_label.text = text

func _helpers_on() -> bool:
	return show_helper_prompts or preload("res://scripts/cheats.gd").cheat_attack_hints

func _show_banner(text: String) -> void:
	if banner_label == null:
		return
	banner_label.text = text
	if banner_tween != null and banner_tween.is_valid():
		banner_tween.kill()
	banner_label.modulate.a = 1.0
	banner_tween = create_tween()
	banner_tween.tween_interval(1.4)
	banner_tween.tween_property(banner_label, "modulate:a", 0.0, 0.5)

# ---------------------------------------------------------------- per-frame

func _physics_process(_delta: float) -> void:
	for e in enemies: # sharks and eels follow the player into the trench but never through the seabed
		if is_instance_valid(e) and bool(e.get("alive")):
			var low := Builder.ground(e.global_position.x, e.global_position.z) + ENEMY_CLEARANCE
			if e.global_position.y < low:
				e.global_position.y = low
	# Safety net: keep the swimmer inside the flooded car (seabed / walls / arched roof) so it can never end up inside the geometry.
	if player == null or is_exiting:
		return
	var p := player.global_position
	var np := p
	if p.z < EXIT_Z - 0.1: # in the airlock chamber
		np = Vector3(clampf(p.x, -Builder.DOOR_W + 0.4, Builder.DOOR_W - 0.4), clampf(p.y, 0.0, Builder.DOOR_H - 1.8), maxf(p.z, EXIT_Z - Builder.TUNNEL + 0.5))
	else:
		np.x = clampf(p.x, -CORRIDOR_HALF_WIDTH + 0.5, CORRIDOR_HALF_WIDTH - 0.5)
		np.z = minf(p.z, Z_MAX - 0.5)
		np.y = clampf(p.y, Builder.ground(np.x, np.z) - 0.25, Builder.ceiling(np.x) - 1.9)
	if not np.is_equal_approx(p):
		player.global_position = np
		var vel: Vector3 = player.velocity
		if np.y != p.y:
			vel.y = 0.0
		player.velocity = vel

func _process(delta: float) -> void:
	_time += delta
	if outside != null:
		outside.swim(delta)
	for k in _flickers.size(): # failing lamps
		var f := sin(_time * 13.0 + k * 7.0) * sin(_time * 5.3 + k * 2.0) + 0.6 * sin(_time * 1.7 + k)
		(_flickers[k][0] as OmniLight3D).light_energy = float(_flickers[k][1]) * (0.15 if f > 0.75 else 1.0)
	if player == null:
		return
	if _snow != null:
		_snow.position = player.position + Vector3(0.0, 1.5, 0.0)
	if exit_trigger != null and hint_label != null:
		var dist := player.global_position.distance_to(exit_trigger.global_position)
		hint_label.visible = _helpers_on() and (not is_exiting) and (not exit_locked) and dist < 8.0 and not PlayerHealth.is_dead
	if not is_exiting and not exit_locked and not PlayerHealth.is_dead and exit_trigger != null and exit_trigger.overlaps_body(player):
		_complete_car()

func _complete_car() -> void:
	is_exiting = true
	if hint_label != null:
		hint_label.visible = false
	if complete_label != null:
		complete_label.visible = false  # AREA COMPLETE text removed
	if player != null and player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	Engine.set_meta("infinity_train_return_to_hub", true)
	var fade_dur := maxf(exit_transition_delay, 0.15)
	if entry_flash != null:
		entry_flash.color = Color(0.84, 0.96, 1.0, 0.0)
		var tw := create_tween()
		tw.tween_property(entry_flash, "color:a", 1.0, fade_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_callback(_return_to_hub_station)
	else:
		_return_to_hub_station()

func _return_to_hub_station() -> void:
	var nxt := next_level_scene.strip_edges()
	if nxt != "":
		if not nxt.begins_with("res://"):
			nxt = "res://scenes/%s%s" % [nxt, "" if nxt.ends_with(".tscn") else ".tscn"]
		if ResourceLoader.exists(nxt):
			Engine.set_meta("infinity_train_return_to_hub", false)
			SkyrimLoadingViewer.change_scene(nxt) # 3D loading viewer while the next car loads
			return
	if hub_scene_path != "" and ResourceLoader.exists(hub_scene_path):
		get_tree().change_scene_to_file(hub_scene_path)

# ---------------------------------------------------------------- Laser Light Blade (same slash as the other cars, in 3D)

func _unhandled_input(event: InputEvent) -> void:
	# Click to Move scheme: left click walks, so the blade slash moves to right click.
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	var slash_button := MOUSE_BUTTON_RIGHT if click_scheme else MOUSE_BUTTON_LEFT
	if event is InputEventMouseButton and event.pressed and event.button_index == slash_button:
		_try_slash()

func _try_slash() -> void:
	if preload("res://scripts/weapon_archetype_combat.gd").intercept(self): # archetype weapons (weapon_archetypes_manager.gd) fight their own way
		return
	if player == null or is_exiting or PlayerHealth.is_dead:
		return
	if not bool(player.get("controls_enabled")) or bool(player.get("is_sitting")) or bool(player.get("inventory_open")):
		return
	if str(player.get("equipped_weapon_id")) == "":
		return
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	if DisplayServer.get_name() != "headless" and not click_scheme and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var now := Time.get_ticks_msec()
	if now < next_slash_time_msec:
		return
	next_slash_time_msec = now + int(maxf(blade_attack_cooldown, 0.05) * 1000.0)

	player.call("face_camera_forward")
	var spd := maxf(blade_anim_speed, 0.05)
	if blade_anim_names.size() > 0:
		var clip := blade_anim_names[combo_index % blade_anim_names.size()]
		player.call("play_action_clip", StringName(clip), spd)
	combo_index += 1
	BladeSfx.play_slash(self)
	_spawn_slash_arc(float(player.get("slash_direction")))
	get_tree().create_timer(maxf(blade_hit_delay, 0.0) / spd).timeout.connect(_resolve_slash_hits)

func _aim_direction() -> Vector3:
	# Slash aims where the camera looks (including pitch) so sharks above/below can be hit.
	var pivot := player.get_node_or_null("CameraPivot") as Node3D
	if pivot != null:
		return (-pivot.global_transform.basis.z).normalized()
	return player.call("get_facing_direction")

func _resolve_slash_hits() -> void:
	if player == null or not is_inside_tree() or PlayerHealth.is_dead:
		return
	var aim := _aim_direction()
	var origin := player.global_position + Vector3(0.0, 1.0, 0.0)
	var cos_limit := cos(deg_to_rad(SLASH_HALF_ANGLE_DEG))
	var hit_any := false
	for n in get_tree().get_nodes_in_group("blade_target"):
		var t := n as Node3D
		if t == null or not bool(t.get("alive")):
			continue
		var to: Vector3 = (t.call("get_hit_center") as Vector3) - origin
		var rad := float(t.get("hit_radius"))
		var dist := to.length()
		if dist - rad > blade_reach:
			continue
		if dist > 0.9 + rad and to.normalized().dot(aim) < cos_limit:
			continue
		if BladeWall.blocked(self, player, origin, t): # a wall between you and it: the blade cannot reach
			continue
		Elements.blade_hit(t, blade_damage)
		hit_any = true
	if not hit_any and BladeWall.try_bounce(self, player, origin, aim, blade_reach): # swung into a wall: it bounces off
		next_slash_time_msec = maxi(next_slash_time_msec, Time.get_ticks_msec() + int(BladeWall.bounce_lockout * 1000.0))
	if hit_any:
		BladeSfx.play_hit_marker(self)
		_show_hit_confirm()
	_update_counter()

func _show_hit_confirm() -> void:
	if hit_label == null:
		return
	if hit_tween != null and hit_tween.is_valid():
		hit_tween.kill()
	hit_label.modulate.a = 1.0
	hit_label.scale = Vector2(1.3, 1.3)
	hit_label.pivot_offset = hit_label.size * 0.5
	hit_tween = create_tween()
	hit_tween.set_parallel(true)
	hit_tween.tween_property(hit_label, "scale", Vector2.ONE, 0.12)
	hit_tween.tween_property(hit_label, "modulate:a", 0.0, 0.3).set_delay(0.1)

func _spawn_slash_arc(dir_sign: float) -> void:
	var facing: Vector3 = player.call("get_facing_direction")
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.global_position = player.global_position + Vector3(0.0, 1.0, 0.0) + facing * 0.35
	pivot.rotation.y = atan2(-facing.x, -facing.z)
	pivot.rotation.z = float(player.call("get_slash_arc_roll"))
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(4.4, 4.4)
	var mat := ShaderMaterial.new()
	mat.shader = arc_shader
	mat.set_shader_parameter("dir", dir_sign)
	mat.set_shader_parameter("tint", Elements.slash_tint())
	mat.set_shader_parameter("progress", 0.0)
	qm.material = mat
	mi.mesh = qm
	mi.rotation.x = -PI * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi)
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("progress", v), 0.0, 1.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN) # keeps pace with the blade
	tw.tween_callback(pivot.queue_free)

# EXIT LOCKED text stays hidden; it only flashes when the player walks up to the locked exit.
@export_group("Exit Banners")
@export var exit_locked_text_hold: float = 1.2
@export var exit_locked_text_fade: float = 0.6
@export var exit_attempt_distance: float = 1.6
@export var exit_attempt_half_width: float = 2.6
var _exit_text_timer: float = 0.0
var _exit_was_near: bool = false

func _exit_text_tick() -> void:
	if counter_label == null or not is_instance_valid(counter_label):
		return
	if not counter_label.text.begins_with("EXIT") or not exit_locked:
		counter_label.modulate.a = 1.0 if counter_label.text != "" and not counter_label.text.begins_with("EXIT") else 0.0
		return
	var near := false
	var ref: Node3D = exit_blocker if is_instance_valid(exit_blocker) else exit_trigger
	if ref != null and player != null and is_instance_valid(player) and ref.is_inside_tree():
		var lp := ref.to_local(player.global_position)
		near = absf(lp.z) < exit_attempt_distance + 0.3 and absf(lp.x) < exit_attempt_half_width
	if near and not _exit_was_near:
		_exit_text_timer = exit_locked_text_hold + exit_locked_text_fade
	_exit_was_near = near
	_exit_text_timer = maxf(_exit_text_timer - get_process_delta_time(), 0.0)
	counter_label.modulate.a = clampf(_exit_text_timer / maxf(exit_locked_text_fade, 0.01), 0.0, 1.0)

@export_group("Graphics Pass")
## Master switch and quality tier (0 off, 1 low, 2 medium, 3 high) for the whole Graphics Pass on this car (graphics_kit.gd).
@export var graphics_pass_enabled: bool = true
@export_range(0, 3) var graphics_quality_tier: int = 2
@export_range(0.0, 1.0, 0.01) var color_grade_strength: float = 0.7
@export_range(0.0, 1.5, 0.05) var god_ray_strength: float = 0.6
@export_range(0.0, 2.0, 0.05) var foliage_density: float = 1.0
@export_range(0.0, 1.0, 0.01) var foliage_wind_strength: float = 0.4
@export_range(0.0, 2.0, 0.05) var ambient_particle_amount: float = 1.0
@export_range(0.0, 1.0, 0.01) var enemy_rim_strength: float = 0.5
@export_range(0.5, 3.0, 0.05) var emission_energy_scale: float = 1.7
@export_range(0.5, 2.0, 0.05) var tonemap_exposure: float = 1.55
@export_range(0.0, 1.5, 0.05) var glow_intensity: float = 0.95
@export_range(0.5, 2.0, 0.05) var aces_sun_compensation: float = 1.45
@export_range(0.0, 1.0, 0.01) var enemy_sss_strength: float = 0.3
@export_range(0.5, 3.0, 0.05) var enemy_emissive_scale: float = 1.3
@export_range(0.0, 1.0, 0.01) var enemy_particle_amount: float = 0.5
@export_range(0.0, 1.5, 0.05) var bloom_cap_on_telegraphs: float = 0.4

## Deep-sea look (visual only): teal grade, stronger shafts from the surface, glowing plankton and silt around the swimmer,
## instanced seabed pebbles / seagrass / kelp on the real seabed collision, PBR + cyan rim + bubble accents on sharks and eels.
func _graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c) or not is_inside_tree():
		return
	var light := get_node_or_null("WaterLight") as DirectionalLight3D
	GKit.apply_world(self, c, water_env, light, {
		"brightness": 1.03, "contrast": 1.1, "saturation": 1.1, "shadow": Color(0.8, 0.98, 1.08), "high": Color(0.96, 1.04, 1.04),
		"god_ray": 1.25, "glow_cap": 8.0, "fog_mul": 1.0})
	var world := get_node_or_null("OceanCarWorld")
	if world != null:
		GKit.dress_meshes(self, c, world, PackedStringArray(["DeepSea", "Flora"]))
	GKit.cap_shadowed_lights(c, self)
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPPlankton", "amount": 110, "extents": Vector3(10, 4, 10), "size": 0.06, "lifetime": 9.0,
			"color": Color(0.35, 0.95, 1.0, 0.7), "velocity": Vector3(0.0, 0.03, -0.05), "turbulence": 0.8})
		GKit.ambient_particles(player, c, {"name": "GPSilt", "amount": 90, "extents": Vector3(9, 3, 9), "size": 0.12, "lifetime": 10.0,
			"color": Color(0.5, 0.8, 0.85, 0.12), "additive": false, "velocity": Vector3(0.0, 0.0, -0.08), "turbulence": 0.5})
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree() or world == null:
		return
	var area := Rect2(-CORRIDOR_HALF_WIDTH + 0.8, Z_MIN + 5.0, (CORRIDOR_HALF_WIDTH - 0.8) * 2.0, Z_MAX - Z_MIN - 9.0)
	var seabed := func(lp: Vector3) -> bool: return lp.y < 0.9  # the bed only: never the tops of pillars, wrecks or the hull
	var seed_ := int(c["procedural_seed"])
	GKit.scatter(world, c, GKit.grass_mesh(seed_ + 21, 7, 0.5, 0.04), GKit.sway_material(c, Color(0.02, 0.16, 0.14), Color(0.25, 0.7, 0.55), 1.6, 0.1), area, 700, seed_ + 21, 7.0, 12.0, Vector2(0.7, 1.4), seabed)
	GKit.scatter(world, c, GKit.grass_mesh(seed_ + 22, 4, 1.5, 0.07), GKit.sway_material(c, Color(0.02, 0.12, 0.1), Color(0.15, 0.85, 0.65), 2.0, 0.6), area, 130, seed_ + 22, 7.0, 12.0, Vector2(0.8, 1.5), seabed)
	var pebble := StandardMaterial3D.new()
	pebble.albedo_color = Color(0.46, 0.5, 0.48)
	pebble.roughness = 0.85
	GKit.make_sdk(self, c).apply_pbr_detail(pebble, "grandstand_concrete", GKit.PBR["stone"][1])
	GKit.scatter(world, c, GKit.blob_mesh(seed_ + 23, 0.14, 0.4, 0.55), pebble, area, 170, seed_ + 23, 7.0, 12.0, Vector2(0.5, 1.8), seabed, true, 0.3)
	for e in enemies:
		if not is_instance_valid(e):
			continue
		if int(e.get("kind")) == K_SHARK:
			GKit.apply_enemy_look(e, c, "enemy_cyber", Color(0.2, 0.9, 1.0), {"kind": "bubbles", "color": Color(0.7, 0.95, 1.0, 0.6), "height": 0.2})
		else:
			GKit.apply_enemy_look(e, c, "enemy_cyber", Color(0.7, 0.5, 1.0), {"kind": "sparks", "color": Color(0.6, 0.8, 1.0, 0.9), "height": 0.2})
