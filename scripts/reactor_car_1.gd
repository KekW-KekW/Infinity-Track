extends Node3D
## Reactor Boss Car (reactor_car_1).
## One boss (the Red Space Nomad) in a techno corridor (techno_surfaces.gd textures). Reach the car from the Ocean
## car's EXIT. Each boss attack deals exactly boss_attack_damage_fraction (1/5) of PlayerHealth max_health.
## Defeating the boss drops boss_chip_reward_min..max Data Chips (default 15..25), unlocks EXIT, and EXIT returns
## to the hub. Same laser light blade slash as the other cars (left click, or right click in click-to-move mode).
## Boss model: assets/enemies/redspaceman*.glb if present, otherwise the Space Nomad model tinted red.
##
## Tune from the Inspector on the root node: boss_max_hp, boss_attack_damage_fraction, boss_move_speed,
## boss_attack_windup, boss_attack_cooldown, boss_chip_reward_min / boss_chip_reward_max.

const CheatState := preload("res://scripts/cheats.gd")
const BladeSfx := preload("res://scripts/blade_sfx.gd")
const BladeWall := preload("res://scripts/blade_wall.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const HealthHUDScript := preload("res://scripts/health_hud.gd")
const TechnoSurfaces := preload("res://scripts/techno_surfaces.gd")
const DataChips := preload("res://scripts/data_chips.gd")
const BossScript := preload("res://scripts/reactor_boss.gd")
## Boss Moveset exports pushed into reactor_boss.gd by name.
const BOSS_MOVESET_VARS := ["auto_bind_best_available_animations", "boss_tracking_turn_rate", "track_lock_lead", "show_attack_indicators", "bull_rush_chain_count", "bull_rush_retrack_delay", "bull_rush_overshoot", "bull_rush_steer", "slam_impact_radius", "shockwave_max_radius", "shockwave_speed", "rage_hp_threshold", "rage_slam_chain_count", "rage_recovery_multiplier", "rage_windup_multiplier", "rage_slams_always_chain", "leap_air_time", "leap_max_distance", "quick_laser_charge_time", "quick_laser_beam_time", "heavy_laser_charge_time", "heavy_laser_damage_multiplier", "heavy_laser_track_rate", "torso_laser_offset", "meteor_air_time", "meteor_lead", "burn_patch_radius", "burn_patch_time", "burn_tick", "burn_damage_multiplier", "saw_speed", "saw_max_distance", "saw_return_speed", "slag_glob_count", "slag_warning_time", "slag_spread", "slag_geyser_radius", "feint_hits", "feint_window", "feint_cooldown", "feint_dash_distance", "pulse_speed", "vacuum_time", "vacuum_pull_speed", "vacuum_range", "vacuum_heat_radius", "crossbeam_start_angle", "crossbeam_sweep_time", "crossbeam_safe_range"]
const HiddenChest := preload("res://scripts/hidden_chest.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"

const CORRIDOR_HALF_WIDTH := 6.5
const Z_MIN := -27.7
const Z_MAX := 17.6
const WALL_H := 7.0
const EXIT_Z := -25.0
const SLASH_HALF_ANGLE_DEG := 70.0
const CYAN := Color(0.22, 1.95, 2.35)
const MAGENTA := Color(2.35, 0.32, 1.85)

@export_group("Helper Text")
## Objective / hint lines at the bottom of the screen. Off = hidden; only prompts marked necessary (_set_key_prompt)
## still show. The ATTACK HINTS cheat also turns them back on.
@export var show_helper_prompts: bool = false
@export_group("Boss")
@export var boss_max_hp: float = 40.0
## Fraction of the player's max_health removed by each boss attack (0.2 = exactly 1/5).
@export_range(0.01, 1.0, 0.01) var boss_attack_damage_fraction: float = 0.2
@export var boss_move_speed: float = 3.2
## Seconds of charge-up telegraph before each of the three main attacks lands.
@export var boss_charge_time: float = 1.3
## Attack charge / wind-up speed multiplier (1.5 = charges take 1/1.5 as long).
@export var charge_speed_multiplier: float = 1.5
## Bull-rush sprint speed in m/s (player sprints at about 10).
@export var rush_speed: float = 17.0
## Cleaver slam shockwave / danger ring radius in metres.
@export var cleaver_aoe_radius: float = 5.5
## Seconds the mega-laser beam stays on.
@export var laser_beam_duration: float = 1.2
## Model scale (Space Nomad is 1.8, so 2.7 is 1.5x taller).
@export var boss_scale: float = 2.7
## Extra yaw (degrees) if the custom boss model (assets/enemies/surge*.glb) does not face +Z.
@export var boss_model_yaw_degrees: float = 0.0
@export_group("Boss Moveset")
@export_subgroup("Animations")
## Bind Surge's own clips (idle, walk, jog, sprint, sword, pistol aim/shoot, jump, death) to each state by name.
@export var auto_bind_best_available_animations: bool = true
@export_subgroup("Tracking")
## Degrees per second he turns to follow Space Nomad while tracking.
@export_range(30.0, 900.0, 5.0) var boss_tracking_turn_rate: float = 300.0
## Seconds before an attack starts when he stops turning (0 = tracks right up to it).
@export_range(0.0, 0.6, 0.01) var track_lock_lead: float = 0.1
## Floor lines / landing circles showing where attacks go. Off = read his pose, glow and sound.
@export var show_attack_indicators: bool = false
@export_subgroup("Bull-Rush")
## Dashes per Bull-Rush; he re-acquires Space Nomad before each one.
@export_range(1, 6) var bull_rush_chain_count: int = 3
## Seconds between dashes while he turns back onto Space Nomad.
@export_range(0.1, 1.5, 0.05) var bull_rush_retrack_delay: float = 0.35
## Metres each dash runs past where Space Nomad stood.
@export_range(0.0, 10.0, 0.5) var bull_rush_overshoot: float = 3.0
## Degrees per second a dash bends toward Space Nomad.
@export_range(0.0, 180.0, 5.0) var bull_rush_steer: float = 40.0
@export_subgroup("Cleaver Slam")
## Radius of the slam's direct impact (m).
@export_range(1.0, 6.0, 0.1) var slam_impact_radius: float = 2.6
## How far the slam shockwave ring runs (m). Roll through it.
@export_range(3.0, 30.0, 0.5) var shockwave_max_radius: float = 12.0
## Shockwave ring speed (m/s).
@export_range(3.0, 30.0, 0.5) var shockwave_speed: float = 11.0
@export_subgroup("Rage")
## Health fraction at which he enters Rage Mode.
@export_range(0.05, 1.0, 0.05) var rage_hp_threshold: float = 0.5
## Leaping slams in a Rage chain.
@export_range(1, 6) var rage_slam_chain_count: int = 3
## Recovery time multiplier in Rage (lower = faster).
@export_range(0.1, 1.0, 0.05) var rage_recovery_multiplier: float = 0.55
## Wind-up time multiplier in Rage.
@export_range(0.3, 1.0, 0.05) var rage_windup_multiplier: float = 0.8
## In Rage every Cleaver Slam becomes the leaping 3-slam chain.
@export var rage_slams_always_chain: bool = true
## Seconds in the air per Rage leap.
@export_range(0.3, 2.0, 0.05) var leap_air_time: float = 0.7
## Longest Rage leap (m).
@export_range(3.0, 30.0, 0.5) var leap_max_distance: float = 12.0
@export_subgroup("Mega-Laser")
## Snap-Track Laser charge (s); tracks Space Nomad until it fires.
@export_range(0.1, 2.0, 0.05) var quick_laser_charge_time: float = 0.5
## Seconds the Snap-Track beam burns.
@export_range(0.1, 1.5, 0.05) var quick_laser_beam_time: float = 0.3
## Overcharged Core Beam channel (s).
@export_range(0.5, 5.0, 0.1) var heavy_laser_charge_time: float = 2.0
## Overcharged Core Beam damage multiplier.
@export_range(1.0, 5.0, 0.1) var heavy_laser_damage_multiplier: float = 2.0
## Degrees per second the Overcharged beam still turns in the last track_lock_lead.
@export_range(0.0, 300.0, 5.0) var heavy_laser_track_rate: float = 0.0
## Laser emitter on his chest, as fractions of his height (side, up, forward).
@export var torso_laser_offset: Vector3 = Vector3(0.0, 0.62, 0.2)
@export_subgroup("Meteor Drop")
## Seconds he hangs and falls.
@export_range(0.4, 3.0, 0.05) var meteor_air_time: float = 1.1
## How much of Space Nomad's movement the landing leads (0..1).
@export_range(0.0, 1.0, 0.05) var meteor_lead: float = 1.0
## Burning crater radius (m).
@export_range(0.5, 6.0, 0.1) var burn_patch_radius: float = 2.4
## Seconds the crater burns.
@export_range(0.5, 15.0, 0.5) var burn_patch_time: float = 4.0
## Seconds between burn hits while standing in it.
@export_range(0.2, 3.0, 0.05) var burn_tick: float = 0.7
## Burn hit damage, as a fraction of a normal boss hit.
@export_range(0.0, 2.0, 0.05) var burn_damage_multiplier: float = 0.35
@export_subgroup("Saw Boomerang")
## Outward saw speed (m/s).
@export_range(4.0, 40.0, 0.5) var saw_speed: float = 16.0
## Outward range before it curves back (m).
@export_range(4.0, 40.0, 0.5) var saw_max_distance: float = 18.0
## Return speed toward his current spot (m/s).
@export_range(4.0, 40.0, 0.5) var saw_return_speed: float = 13.0
@export_subgroup("Slag Fan")
## Molten globs per fan.
@export_range(1, 9) var slag_glob_count: int = 5
## Seconds a landed glob glows before it erupts.
@export_range(0.2, 2.0, 0.05) var slag_warning_time: float = 0.8
## Metres between globs.
@export_range(0.5, 5.0, 0.1) var slag_spread: float = 2.2
## Fire geyser radius (m).
@export_range(0.4, 3.0, 0.1) var slag_geyser_radius: float = 1.2
@export_subgroup("Feint Counter")
## Blade hits ...
@export_range(1, 8) var feint_hits: int = 3
## ... inside this many seconds trigger the feint.
@export_range(0.3, 4.0, 0.1) var feint_window: float = 1.4
## Seconds before he can feint again.
@export_range(0.0, 30.0, 0.5) var feint_cooldown: float = 6.0
## Backward jet-dash distance (m).
@export_range(1.0, 15.0, 0.5) var feint_dash_distance: float = 6.0
## Chest pulse speed (m/s).
@export_range(5.0, 80.0, 1.0) var pulse_speed: float = 32.0
@export_subgroup("Vent Vacuum")
## Seconds the vents pull.
@export_range(0.3, 4.0, 0.1) var vacuum_time: float = 1.5
## Pull strength (m/s); walking is 6.5, sprinting out-runs it.
@export_range(0.0, 15.0, 0.25) var vacuum_pull_speed: float = 5.0
## Pull reach (m).
@export_range(2.0, 40.0, 0.5) var vacuum_range: float = 14.0
## Radius of the hot ring that bursts at the end (m).
@export_range(1.0, 8.0, 0.1) var vacuum_heat_radius: float = 3.2
@export_subgroup("Cross-Beam")
## Half-angle of the V when the Rage cross-beams open (deg).
@export_range(5.0, 80.0, 1.0) var crossbeam_start_angle: float = 38.0
## Seconds for the beams to scissor shut.
@export_range(0.3, 4.0, 0.05) var crossbeam_sweep_time: float = 1.3
## Standing this close to his chest is safe from the beams (m).
@export_range(0.0, 6.0, 0.1) var crossbeam_safe_range: float = 2.2
@export_group("Rewards")
@export var boss_chip_reward_min: int = 15
@export var boss_chip_reward_max: int = 25
@export_group("Techno Surfaces")
@export_range(0.02, 2.0, 0.01) var techno_wall_tile_scale: float = 0.25
@export_range(0.02, 2.0, 0.01) var techno_floor_tile_scale: float = 0.2
@export_range(0.02, 2.0, 0.01) var techno_ceiling_tile_scale: float = 0.15
@export_range(0.0, 6.0, 0.05) var techno_neon_emission: float = 1.0
@export_group("Laser Light Blade")
@export var blade_attack_cooldown: float = 0.65 # Dec 16: tier 1 speed (was 0.45)
@export var blade_damage: float = 1.0
@export var blade_reach: float = 2.4
@export var blade_hit_delay: float = 0.14
@export_range(0.0, 2.0, 0.01) var slash_sound_volume: float = 0.8
@export_range(0.0, 2.0, 0.01) var hit_marker_volume: float = 0.9
@export_range(0.0, 0.5, 0.01) var slash_pitch_variation: float = 0.12
@export var blade_anim_speed: float = 1.0
@export var blade_anim_names: PackedStringArray = PackedStringArray(["sword_regular_a", "sword_regular_b"])
@export_group("Flow")
@export var hub_scene_path: String = "res://scenes/hub.tscn"
## Car entered from the unlocked EXIT. Bare name or full res:// path; empty returns to the hub station.
@export var next_level_scene: String = ""
@export var exit_transition_delay: float = 0.65
@export var player_start: Vector3 = Vector3(0.0, 0.05, 14.0)

var player: CharacterBody3D
var project_font: Font
var arc_shader: Shader
var boss: Node3D
var exit_locked: bool = true
var is_exiting: bool = false
var next_slash_time_msec: int = 0
var combo_index: int = 0
var exit_trigger: Area3D
var exit_blocker: StaticBody3D
var exit_sub_label: Label3D
var hud: CanvasLayer
var prompt_label: Label
var banner_label: Label
var hit_label: Label
var entry_flash: ColorRect
var boss_bar_fill: ColorRect
var boss_bar_trail: ColorRect
var boss_bar_box: Control
var complete_label: Label
var hit_tween: Tween
var banner_tween: Tween

func _ready() -> void:
	BladeSfx.configure(slash_sound_volume, hit_marker_volume, slash_pitch_variation)
	player = get_node_or_null("Player") as CharacterBody3D
	if ResourceLoader.exists(FONT_PATH):
		project_font = load(FONT_PATH) as Font
	arc_shader = _make_arc_shader()
	_build_environment()
	_build_world()
	_build_exit()
	_build_hud()
	var health_hud: CanvasLayer = HealthHUDScript.new()
	health_hud.name = "HealthHUD"
	add_child(health_hud)
	if player != null:
		player.global_position = player_start
		player.set("jump_enabled", true)
		if player.has_method("set_controls_enabled"):
			player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	_spawn_boss()
	HiddenChest.spawn(self, Vector3(5.6, 0.0, 16.4), -2.4, Rect2(-5.0, -26.5, 10.0, 43.0)) # small hidden chest tucked in the entrance corner
	create_tween().tween_property(boss_bar_box, "modulate:a", 1.0, 0.8).set_delay(0.6)
	_set_prompt("LEFT CLICK TO SLASH // DEFEAT " + CheatState.display_name("THE REACTOR GUARDIAN"))
	entry_flash.color = Color(0.0, 0.02, 0.04, 1.0)
	create_tween().tween_property(entry_flash, "color:a", 0.0, 0.8)

# ---------------------------------------------------------------- world

func _std(col: Color, rough: float = 0.6, metal: float = 0.3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _neon(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	return m

func _add_box(parent: Node, pos: Vector3, size: Vector3, mat: Material, solid: bool) -> Node3D:
	var holder: Node3D
	if solid:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		sb.add_child(cs)
		holder = sb
	else:
		holder = Node3D.new()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if not solid else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	holder.add_child(mi)
	holder.position = pos
	parent.add_child(holder)
	return holder

func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.02, 0.03, 0.06)
	sky_mat.sky_horizon_color = Color(0.05, 0.06, 0.1)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.4, 0.55)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_bloom = 0.08
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-60.0, 30.0, 0.0)
	key.light_color = Color(0.75, 0.85, 1.0)
	key.light_energy = 0.6
	key.shadow_enabled = true
	add_child(key)
	for z in [10.0, -2.0, -14.0]:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.3, 0.3) if z == -2.0 else Color(0.3, 0.8, 1.0)
		l.light_energy = 1.6
		l.omni_range = 14.0
		l.position = Vector3(0.0, 5.5, z)
		add_child(l)

func _build_world() -> void:
	var root := Node3D.new()
	root.name = "ReactorCarWorld"
	add_child(root)
	var wall_tex := TechnoSurfaces.load_tex(TechnoSurfaces.WALL_PATHS)
	var floor_tex := TechnoSurfaces.load_tex(TechnoSurfaces.FLOOR_PATHS)
	var ceil_tex := TechnoSurfaces.load_tex(TechnoSurfaces.CEILING_PATHS)
	var wall_mat: Material = _std(Color(0.12, 0.14, 0.2))
	if wall_tex != null:
		wall_mat = TechnoSurfaces._triplanar_mat(wall_tex, techno_wall_tile_scale, Color(0.5, 0.55, 0.62), 0.7, techno_neon_emission)

	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var gmi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(64.0, 64.0)
	gmi.mesh = pm
	if floor_tex != null:
		gmi.material_override = TechnoSurfaces._floor_mat(floor_tex, techno_floor_tile_scale, Color(0.6, 0.65, 0.72), techno_neon_emission, 0)
	else:
		gmi.material_override = _std(Color(0.1, 0.11, 0.15))
	ground.add_child(gmi)
	var gcs := CollisionShape3D.new()
	var gshape := BoxShape3D.new()
	gshape.size = Vector3(64.0, 0.4, 64.0)
	gcs.shape = gshape
	gcs.position = Vector3(0.0, -0.2, 0.0)
	ground.add_child(gcs)
	root.add_child(ground)

	var length := Z_MAX - Z_MIN
	var zc := (Z_MAX + Z_MIN) * 0.5
	for side in [-1.0, 1.0]:
		var s: float = side
		_add_box(root, Vector3(s * (CORRIDOR_HALF_WIDTH + 0.15), WALL_H * 0.5, zc), Vector3(0.3, WALL_H, length), wall_mat, true)
		# neon trim strips
		_add_box(root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.03), 0.4, zc), Vector3(0.05, 0.08, length), _neon(CYAN * 0.8), false)
		_add_box(root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.03), 4.6, zc), Vector3(0.05, 0.08, length), _neon(MAGENTA * 0.8), false)
	_add_box(root, Vector3(0.0, WALL_H * 0.5, Z_MAX + 0.15), Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, WALL_H, 0.3), wall_mat, true)
	_add_box(root, Vector3(0.0, WALL_H * 0.5, Z_MIN - 0.15), Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, WALL_H, 0.3), wall_mat, true)
	if ceil_tex != null:
		var cm := TechnoSurfaces._triplanar_mat(ceil_tex, techno_ceiling_tile_scale, Color(0.36, 0.4, 0.46), 0.7, techno_neon_emission)
		TechnoSurfaces._add_ceiling_panel(root, cm, WALL_H, Vector2(CORRIDOR_HALF_WIDTH * 2.0 + 6.0, length + 6.0), zc)
	# Central reactor core glow (decor, non-solid).
	var core := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = WALL_H
	core.mesh = cyl
	core.material_override = _neon(Color(2.4, 0.4, 0.4))
	core.position = Vector3(0.0, WALL_H * 0.5, -22.5)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)

# ---------------------------------------------------------------- exit

func _build_exit() -> void:
	var ex := Node3D.new()
	ex.name = "ExitPortal"
	ex.position = Vector3(0.0, 0.0, EXIT_Z + 1.2)
	add_child(ex)
	var metal := _std(Color(0.07, 0.09, 0.12), 0.4, 0.7)
	_add_box(ex, Vector3(-1.95, 2.0, 0.0), Vector3(0.36, 4.0, 0.42), metal, false)
	_add_box(ex, Vector3(1.95, 2.0, 0.0), Vector3(0.36, 4.0, 0.42), metal, false)
	_add_box(ex, Vector3(0.0, 4.12, 0.0), Vector3(4.36, 0.32, 0.46), metal, false)
	_add_box(ex, Vector3(-1.73, 1.98, 0.14), Vector3(0.075, 3.92, 0.1), _neon(CYAN), false)
	_add_box(ex, Vector3(1.73, 1.98, 0.14), Vector3(0.075, 3.92, 0.1), _neon(CYAN), false)
	var title := Label3D.new()
	title.position = Vector3(0.0, 4.95, 0.12)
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
	exit_sub_label.position = Vector3(0.0, 4.3, 0.2)
	exit_sub_label.pixel_size = 0.0042
	exit_sub_label.modulate = Color(0.32, 1.85, 2.25)
	exit_sub_label.text = "LOCKED // BOSS"
	exit_sub_label.font_size = 44
	if project_font != null:
		exit_sub_label.font = project_font
	ex.add_child(exit_sub_label)
	exit_trigger = Area3D.new()
	exit_trigger.position = Vector3(0.0, 1.9, EXIT_Z + 1.2)
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(3.6, 3.8, 2.2)
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = StaticBody3D.new()
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(4.6, 4.2, 0.6)
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = Vector3(0.0, 2.1, EXIT_Z + 2.4)
	var bmi := MeshInstance3D.new()
	var bq := QuadMesh.new()
	bq.size = Vector2(3.4, 3.9)
	bmi.mesh = bq
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(1.0, 0.15, 0.2, 0.35)
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bmi.material_override = sm
	bmi.position = Vector3(0.0, 0.0, 0.31)
	exit_blocker.add_child(bmi)
	add_child(exit_blocker)

func _unlock_exit() -> void:
	exit_locked = false
	if exit_blocker != null:
		exit_blocker.queue_free()
		exit_blocker = null
	if exit_sub_label != null:
		exit_sub_label.text = "NEXT CAR // HIVE CAR" if _resolve_next_level_path() != "" else "RETURN TO STATION"
	_set_prompt("WALK INTO THE EXIT PORTAL")
	_show_banner("EXIT UNLOCKED")

# ---------------------------------------------------------------- boss

func _spawn_boss() -> void:
	boss = BossScript.new()
	boss.name = "enemy_reactor_boss"
	boss.set("player", player)
	boss.set("max_hp", boss_max_hp)
	boss.set("move_speed", boss_move_speed)
	boss.set("charge_time", boss_charge_time / maxf(charge_speed_multiplier, 0.1))
	boss.set("rush_speed", rush_speed)
	boss.set("cleaver_aoe_radius", cleaver_aoe_radius)
	boss.set("laser_beam_duration", laser_beam_duration)
	boss.set("model_scale", boss_scale)
	boss.set("model_yaw_deg", boss_model_yaw_degrees)
	boss.set("bounds_x", CORRIDOR_HALF_WIDTH - 0.8)
	for k: String in BOSS_MOVESET_VARS:
		boss.set(k, get(k))
	boss.position = Vector3(0.0, 0.0, -20.0)
	add_child(boss)
	boss.connect("defeated", _on_boss_defeated)
	boss.connect("hit_player", _on_boss_hit_player)
	boss.connect("hp_changed", _on_boss_hp_changed)
	boss.connect("attack_started", _on_boss_attack_started)
	BossMusic.play()

func _on_boss_hp_changed(hp: float, max_hp: float) -> void:
	var f := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	if boss_bar_fill != null:
		boss_bar_fill.anchor_right = f
	if boss_bar_trail != null:
		# Smooth drain feedback: the pale trail slides down to the real value after the hit.
		var tw := create_tween()
		tw.tween_interval(0.25)
		tw.tween_property(boss_bar_trail, "anchor_right", f, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _on_boss_attack_started(attack_name: String) -> void:
	if CheatState.show_attack_hints(): # boss attack captions: tutorial only unless the ATTACK HINTS cheat is on
		_set_prompt("%s // DODGE: SHIFT-SPRINT OR JUMP" % attack_name)

func _on_boss_hit_player(_src: Node3D) -> void:
	if is_exiting or player == null or PlayerHealth.is_dead:
		return
	var dmg := PlayerHealth.max_health * boss_attack_damage_fraction * float(boss.get("hit_damage_multiplier") if boss != null else 1.0)
	if not PlayerHealth.damage(dmg):
		return
	_show_banner("HIT // -%d HP" % int(round(dmg)))
	var away := player.global_position - boss.global_position
	away.y = 0.0
	if away.length_squared() > 0.0001:
		player.velocity += away.normalized() * 7.0
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)

func _on_boss_defeated(b: Node3D) -> void:
	BossMusic.stop()
	_show_banner(CheatState.display_name("GUARDIAN") + " DEFEATED")
	if boss_bar_box != null:
		boss_bar_box.visible = false
	_spawn_chip_reward(b.global_position + Vector3(0.0, 1.0, 0.0))
	_unlock_exit()

func _spawn_chip_reward(origin: Vector3) -> void:
	var lo := mini(boss_chip_reward_min, boss_chip_reward_max)
	var hi := maxi(boss_chip_reward_min, boss_chip_reward_max)
	var count := randi_range(lo, hi)
	for i in count:
		var chip := Node3D.new()
		chip.set_script(load(DataChips.PICKUP_SCRIPT_PATH))
		chip.set("magnet_radius", DataChips.chip_magnet_radius)
		chip.set("is_magenta", i % 2 == 1)
		add_child(chip)
		var ang := randf() * TAU
		chip.global_position = origin + Vector3(cos(ang) * 0.3, 0.1, sin(ang) * 0.3)
		chip.set("burst_velocity", Vector3(cos(ang) * randf_range(1.2, 3.2), randf_range(2.4, 4.2), sin(ang) * randf_range(1.2, 3.2)))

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

func _make_label(top: float, bottom: float, size: int, col: Color, outline: Color, preset: int) -> Label:
	var l := Label.new()
	l.set_anchors_preset(preset)
	l.offset_left = -520.0
	l.offset_right = 520.0
	l.offset_top = top
	l.offset_bottom = bottom
	_style_label(l, size, col, outline)
	hud.add_child(l)
	return l

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.name = "ReactorHUD"
	hud.layer = 6
	add_child(hud)
	entry_flash = ColorRect.new()
	entry_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	entry_flash.color = Color(0, 0, 0, 0)
	entry_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(entry_flash)
	# Boss bar: wide, top centre, clear of the top-right DATA CHIPS counter.
	boss_bar_box = Control.new()
	boss_bar_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_bar_box.offset_left = -480.0
	boss_bar_box.offset_right = 480.0
	boss_bar_box.offset_top = 22.0
	boss_bar_box.offset_bottom = 96.0
	boss_bar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_box.modulate.a = 0.0
	hud.add_child(boss_bar_box)
	var name_l := Label.new()
	name_l.text = CheatState.display_name("SURGE")
	name_l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	name_l.offset_bottom = 38.0
	_style_label(name_l, 30, Color(1.0, 0.35, 0.5), Color(0.5, 0.05, 0.3))
	boss_bar_box.add_child(name_l)
	var frame := ColorRect.new()
	frame.color = Color(0.2, 0.9, 1.0, 0.9)
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_top = 42.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_box.add_child(frame)
	var back := ColorRect.new()
	back.color = Color(0.06, 0.01, 0.05, 0.95)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.offset_top = 45.0
	back.offset_left = 3.0
	back.offset_right = -3.0
	back.offset_bottom = -3.0
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_box.add_child(back)
	boss_bar_trail = ColorRect.new()
	boss_bar_trail.color = Color(1.0, 0.85, 0.9, 0.9)
	boss_bar_trail.anchor_right = 1.0
	boss_bar_trail.anchor_bottom = 1.0
	boss_bar_trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(boss_bar_trail)
	boss_bar_fill = ColorRect.new()
	boss_bar_fill.color = Color(1.0, 0.1, 0.35)
	boss_bar_fill.anchor_right = 1.0
	boss_bar_fill.anchor_bottom = 1.0
	boss_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(boss_bar_fill)
	prompt_label = _make_label(-230.0, -170.0, 26, Color(0.32, 0.95, 1.0), Color(0.04, 0.06, 0.12), Control.PRESET_CENTER_BOTTOM)
	banner_label = _make_label(-180.0, -120.0, 38, Color(1.0, 0.55, 0.95), Color(0.15, 0.03, 0.14), Control.PRESET_CENTER)
	banner_label.modulate.a = 0.0
	hit_label = _make_label(-80.0, -30.0, 34, Color(1.0, 0.85, 0.4), Color(0.2, 0.05, 0.0), Control.PRESET_CENTER)
	hit_label.text = "HIT"
	hit_label.offset_left = -100.0
	hit_label.offset_right = 100.0
	hit_label.modulate.a = 0.0
	complete_label = _make_label(-36.0, 36.0, 34, Color(0.9, 1.0, 0.95), Color(0.24, 0.94, 1.0), Control.PRESET_CENTER)
	complete_label.text = "AREA COMPLETE // RETURNING TO STATION" if _resolve_next_level_path() == "" else "AREA COMPLETE // NEXT CAR"
	complete_label.visible = false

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
	banner_label.text = text
	if banner_tween != null and banner_tween.is_valid():
		banner_tween.kill()
	banner_label.modulate.a = 1.0
	banner_tween = create_tween()
	banner_tween.tween_interval(1.6)
	banner_tween.tween_property(banner_label, "modulate:a", 0.0, 0.5)

# ---------------------------------------------------------------- exit flow

func _process(_delta: float) -> void:
	if player == null or is_exiting or exit_locked or PlayerHealth.is_dead:
		return
	if exit_trigger != null and exit_trigger.overlaps_body(player):
		_complete_car()

func _complete_car() -> void:
	is_exiting = true
	complete_label.visible = false  # AREA COMPLETE text removed
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	if _resolve_next_level_path() == "":
		Engine.set_meta("infinity_train_return_to_hub", true)
	entry_flash.color = Color(0.84, 0.96, 1.0, 0.0)
	var tw := create_tween()
	tw.tween_property(entry_flash, "color:a", 1.0, maxf(exit_transition_delay, 0.15))
	tw.tween_callback(_go_next)

func _resolve_next_level_path() -> String:
	var n := next_level_scene.strip_edges()
	if n == "":
		return ""
	if not n.begins_with("res://"):
		n = "res://scenes/%s%s" % [n, "" if n.ends_with(".tscn") else ".tscn"]
	return n if ResourceLoader.exists(n) else ""

func _go_next() -> void:
	var p := _resolve_next_level_path()
	if p != "":
		SkyrimLoadingViewer.change_scene(p) # 3D loading viewer while the next car loads
	else:
		_return_to_hub_station()

func _return_to_hub_station() -> void:
	if hub_scene_path != "" and ResourceLoader.exists(hub_scene_path):
		get_tree().change_scene_to_file(hub_scene_path)

# ---------------------------------------------------------------- Laser Light Blade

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

func _unhandled_input(event: InputEvent) -> void:
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	var slash_button := MOUSE_BUTTON_RIGHT if click_scheme else MOUSE_BUTTON_LEFT
	if event is InputEventMouseButton and event.pressed and event.button_index == slash_button:
		_try_slash()

func _try_slash() -> void:
	if preload("res://scripts/weapon_archetype_combat.gd").intercept(self): # archetype weapons (weapon_archetypes_manager.gd) fight their own way
		return
	if player == null or is_exiting:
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
		player.call("play_action_clip", StringName(blade_anim_names[combo_index % blade_anim_names.size()]), spd)
	combo_index += 1
	BladeSfx.play_slash(self)
	_spawn_slash_arc(float(player.get("slash_direction")))
	get_tree().create_timer(maxf(blade_hit_delay, 0.0) / spd).timeout.connect(_resolve_slash_hits)

func _resolve_slash_hits() -> void:
	if player == null or not is_inside_tree():
		return
	var facing: Vector3 = player.call("get_facing_direction")
	var origin := player.global_position + Vector3(0.0, 1.0, 0.0)
	var cos_limit := cos(deg_to_rad(SLASH_HALF_ANGLE_DEG))
	var hit_any := false
	for n in get_tree().get_nodes_in_group("blade_target"):
		var t := n as Node3D
		if t == null or not bool(t.get("alive")):
			continue
		var to: Vector3 = (t.call("get_hit_center") as Vector3) - origin
		if absf(to.y) > 1.8:
			continue
		var flat := Vector3(to.x, 0.0, to.z)
		var dist := flat.length()
		if dist - 0.4 > blade_reach:
			continue
		if dist > 0.9 and flat.normalized().dot(facing) < cos_limit:
			continue
		if BladeWall.blocked(self, player, origin, t): # a wall between you and it: the blade cannot reach
			continue
		Elements.blade_hit(t, blade_damage)
		hit_any = true
	if not hit_any and BladeWall.try_bounce(self, player, origin, facing, blade_reach): # swung into a wall: it bounces off
		next_slash_time_msec = maxi(next_slash_time_msec, Time.get_ticks_msec() + int(BladeWall.bounce_lockout * 1000.0))
	if hit_any:
		BladeSfx.play_hit_marker(self)
		if hit_tween != null and hit_tween.is_valid():
			hit_tween.kill()
		hit_label.modulate.a = 1.0
		hit_tween = create_tween()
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
