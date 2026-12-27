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
const HallDetail := preload("res://scripts/reactor_hall_detail.gd")
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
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
@export_group("Graphics Pass")
## Visual-only graphics pass (graphics_kit.gd): PBR detail, soft shadows + SSAO, volumetric light shafts, grade, dust, boss PBR + rim.
@export var graphics_pass_enabled: bool = true
## 0 off, 1 low, 2 medium, 3 high.
@export_range(0, 3) var graphics_quality_tier: int = 2
@export_range(0.0, 3.0, 0.05) var volumetric_fog_scale: float = 1.0
@export_range(0.0, 1.5, 0.05) var god_ray_strength: float = 0.6
@export_range(0.0, 1.0, 0.05) var color_grade_strength: float = 0.7
@export_range(0.0, 1.0, 0.05) var bloom_cap_on_telegraphs: float = 0.4
@export_range(0.0, 2.0, 0.05) var emissive_fake_light_strength: float = 0.5
@export_range(0.0, 3.0, 0.05) var ambient_particle_amount: float = 1.0
@export_range(0, 2) var particle_quality: int = 2
@export_range(0.0, 1.0, 0.05) var enemy_rim_strength: float = 0.5
@export_range(0.0, 1.0, 0.05) var enemy_sss_strength: float = 0.3
@export_range(0.0, 3.0, 0.05) var enemy_emissive_scale: float = 1.3
@export_range(0.0, 2.0, 0.05) var enemy_particle_amount: float = 0.5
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
@export_group("Cinematics")
## Entrance cutscene: the reactor core flares, the vents blow steam and he walks out of it; letterbox + name card. Skip with Jump / Enter / Escape.
@export var intro_cutscene_enabled: bool = true
@export_range(4.0, 20.0, 0.5) var intro_duration: float = 8.0
## Where he starts inside the steam, and where he stops to face Space Nomad (z, metres).
@export var intro_boss_start_z: float = -24.0
@export var intro_boss_end_z: float = -19.0
## Phase 2 (his Rage): a short cutscene, then the hall reacts: panels overheat, lights go red, floor vents become hazards.
@export var phase2_cutscene_enabled: bool = true
@export_range(1.5, 10.0, 0.1) var phase2_cutscene_duration: float = 4.0
@export var phase2_hall_change_enabled: bool = true
## Letterbox bar height in pixels.
@export_range(40.0, 160.0, 1.0) var cutscene_letterbox_height: float = 86.0
@export_subgroup("Phase 2 Vent Hazards")
@export var vent_hazards_enabled: bool = true
## How many vents fire at once.
@export_range(1, 3) var vent_simultaneous: int = 2
## Seconds between volleys (after the cutscene, the first one comes this fast too).
@export_range(1.0, 15.0, 0.1) var vent_interval: float = 4.0
## Seconds the grate glows and hisses before the jet (the warning).
@export_range(0.4, 4.0, 0.05) var vent_warning_time: float = 1.4
## Seconds the steam jet burns.
@export_range(0.3, 4.0, 0.05) var vent_jet_time: float = 1.0
@export_range(0.5, 4.0, 0.1) var vent_radius: float = 1.6
## Burn damage as a fraction of Space Nomad's max health. Rolling or being in the air avoids it.
@export_range(0.0, 0.5, 0.01) var vent_damage_fraction: float = 0.08
## Only vents within this many metres of Space Nomad are picked (keeps it fair and in the fight).
@export_range(4.0, 40.0, 0.5) var vent_pick_range: float = 14.0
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

const VENT_SPOTS := [Vector3(-3.4, 0.0, -20.5), Vector3(3.4, 0.0, -20.5), Vector3(-3.4, 0.0, -11.0), Vector3(3.4, 0.0, -11.0), Vector3(-3.4, 0.0, -1.5), Vector3(3.4, 0.0, -1.5), Vector3(0.0, 0.0, -6.0), Vector3(0.0, 0.0, 6.0)]
const HEAT_COLOR := Color(2.6, 0.55, 0.08)
const HOT_RED := Color(2.6, 0.18, 0.12)

var letterbox_top: ColorRect
var letterbox_bottom: ColorRect
var name_card: Control
var name_card_title: Label
var name_card_sub: Label
var cutscene_cam: Camera3D
var _cine_kind: String = ""
var _cine_t: float = 0.0
var _cine_len: float = 0.0
var _cine_flags: Dictionary = {}
var _cine_from: Transform3D
var _trim_mats: Array = []
var _trim_base: Array = []
var _hall_lights: Array = []
var _hall_light_base: Array = []
var _env: Environment
var _key_light: DirectionalLight3D
var _core_mat: StandardMaterial3D
var _core_light: OmniLight3D
var _heat_mats: Array = []
var _heat_shader_mats: Array = []
var _beacons: Array = []
var _beacon_mat: StandardMaterial3D
var _vent_frame_mat: Material
var _vent_slat_mat: Material
var _vent_hazard_mat: Material
var _heat_level: float = 0.0
var _vents: Array = []
var _hazards_on: bool = false
var _vent_clock: float = 0.0
var _steam_tex: Texture2D
var _intro_steam: Array = []
var _shake_amt: float = 0.0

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
	_apply_graphics_pass()
	HiddenChest.spawn(self, Vector3(5.6, 0.0, 16.4), -2.4, Rect2(-5.0, -26.5, 10.0, 43.0)) # small hidden chest tucked in the entrance corner
	create_tween().tween_property(boss_bar_box, "modulate:a", 1.0, 0.8).set_delay(0.6 + (intro_duration if intro_cutscene_enabled else 0.0))
	_set_prompt("LEFT CLICK TO SLASH // DEFEAT " + CheatState.display_name("THE REACTOR GUARDIAN"))
	entry_flash.color = Color(0.0, 0.02, 0.04, 1.0)
	create_tween().tween_property(entry_flash, "color:a", 0.0, 0.8)
	if intro_cutscene_enabled:
		_start_cutscene("intro", intro_duration)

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
	_env = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-60.0, 30.0, 0.0)
	key.light_color = Color(0.75, 0.85, 1.0)
	key.light_energy = 0.6
	key.shadow_enabled = true
	_key_light = key
	add_child(key)
	for z in [10.0, -2.0, -14.0]:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.3, 0.3) if z == -2.0 else Color(0.3, 0.8, 1.0)
		l.light_energy = 1.6
		l.omni_range = 14.0
		l.position = Vector3(0.0, 5.5, z)
		_hall_lights.append(l)
		_hall_light_base.append([l.light_color, l.light_energy])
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
	# The deck is rebuilt in pieces, left open over the coolant channels (the collision slab below stays whole).
	HallDetail.build_floor(ground, gmi.material_override)
	gmi.free()
	var gcs := CollisionShape3D.new()
	var gshape := BoxShape3D.new()
	gshape.size = Vector3(64.0, 0.4, 64.0)
	gcs.shape = gshape
	gcs.position = Vector3(0.0, -0.2, 0.0)
	ground.add_child(gcs)
	root.add_child(ground)

	var length := Z_MAX - Z_MIN
	var zc := (Z_MAX + Z_MIN) * 0.5
	var trim_cyan := _neon(CYAN * 0.8)
	var trim_mag := _neon(MAGENTA * 0.8)
	_trim_mats = [trim_cyan, trim_mag]
	_trim_base = [trim_cyan.albedo_color, trim_mag.albedo_color]
	for side in [-1.0, 1.0]:
		var s: float = side
		_add_box(root, Vector3(s * (CORRIDOR_HALF_WIDTH + 0.15), WALL_H * 0.5, zc), Vector3(0.3, WALL_H, length), wall_mat, true)
		# neon trim strips
		_add_box(root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.03), 0.4, zc), Vector3(0.05, 0.08, length), trim_cyan, false)
		_add_box(root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.03), 4.6, zc), Vector3(0.05, 0.08, length), trim_mag, false)
	_add_box(root, Vector3(0.0, WALL_H * 0.5, Z_MAX + 0.15), Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, WALL_H, 0.3), wall_mat, true)
	_add_box(root, Vector3(0.0, WALL_H * 0.5, Z_MIN - 0.15), Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, WALL_H, 0.3), wall_mat, true)
	if ceil_tex != null:
		var cm := TechnoSurfaces._triplanar_mat(ceil_tex, techno_ceiling_tile_scale, Color(0.36, 0.4, 0.46), 0.7, techno_neon_emission)
		TechnoSurfaces._add_ceiling_panel(root, cm, WALL_H, Vector2(CORRIDOR_HALF_WIDTH * 2.0 + 6.0, length + 6.0), zc)
	# Reactor core glow material: used by the twin core chambers beside the EXIT gate (reactor_hall_detail.gd).
	_core_mat = _neon(Color(2.4, 0.4, 0.4))
	_core_light = OmniLight3D.new()
	_core_light.light_color = Color(1.0, 0.25, 0.15)
	_core_light.light_energy = 0.0
	_core_light.omni_range = 16.0
	_core_light.position = Vector3(0.0, 3.0, -21.5)
	root.add_child(_core_light)
	_build_heat_panels(root)
	_build_vent_grates(root)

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


# ---------------------------------------------------------------- Graphics Pass (visual only)

## Volumetric light shafts + teal grade + PBR + dust + boss look through graphics_kit.gd. Never touches collision, timing or telegraph cues.
func _apply_graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c) or _env == null:
		return
	if GKit.SDK.forward_plus():
		_env.volumetric_fog_enabled = true
		_env.volumetric_fog_density = 0.011
		_env.volumetric_fog_albedo = Color(0.55, 0.72, 0.85)
		_env.volumetric_fog_length = 70.0
		_env.volumetric_fog_anisotropy = 0.5
		_env.volumetric_fog_temporal_reprojection_enabled = true
	GKit.apply_world(self, c, _env, _key_light, {
		"brightness": 1.02, "contrast": 1.07, "saturation": 1.06,
		"shadow": Color(0.82, 0.94, 1.08), "high": Color(1.08, 1.0, 0.94),
		"fog_emission": Color(0.12, 0.3, 0.42), "fog_emission_energy": 0.25, "god_ray": 2.2, "glow_cap": 6.0})
	GKit.dress_meshes(self, c, self, PackedStringArray(["Player", "enemy_", "HUD", "HealthHUD"]), 70)
	GKit.cap_shadowed_lights(c, self)
	if _core_light != null:
		GKit.fake_glow(self, c, _core_light.global_position + Vector3(0.0, -1.5, 0.0), Color(1.0, 0.45, 0.2), 1.2, 9.0, 0.35)
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPDust", "amount": 160, "extents": Vector3(9.0, 3.5, 12.0), "size": 0.05, "lifetime": 9.0,
			"color": Color(0.7, 0.9, 1.0, 0.35), "velocity": Vector3(0.0, 0.02, 0.05), "turbulence": 0.6, "range": 40.0})
		GKit.ambient_particles(player, c, {"name": "GPEmbers", "amount": 50, "extents": Vector3(9.0, 1.5, 12.0), "size": 0.04, "lifetime": 6.0,
			"color": Color(1.0, 0.5, 0.2, 0.5), "velocity": Vector3(0.0, 0.25, 0.0), "turbulence": 0.8, "range": 30.0})
	if boss != null:
		GKit.apply_enemy_look(boss, c, "enemy_armor", Color(1.0, 0.4, 0.25), {"kind": "sparks", "color": Color(1.0, 0.5, 0.2), "height": 2.4, "amount": 0.5})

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
	boss.set("rage_cinematic", phase2_cutscene_enabled)
	for k: String in BOSS_MOVESET_VARS:
		boss.set(k, get(k))
	boss.position = Vector3(0.0, 0.0, -20.0)
	if intro_cutscene_enabled:
		boss.position = Vector3(0.0, 0.0, intro_boss_start_z)
	add_child(boss)
	if intro_cutscene_enabled:
		boss.set("cinematic_hold", true)
		boss.visible = false
	boss.connect("rage_started", _on_boss_rage_started)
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
	_hazards_on = false
	for v in _vents:
		_vent_set_state(v, "idle")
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
	letterbox_top = ColorRect.new()
	letterbox_top.color = Color(0.0, 0.0, 0.0, 1.0)
	letterbox_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	letterbox_top.offset_bottom = 0.0
	letterbox_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(letterbox_top)
	letterbox_bottom = ColorRect.new()
	letterbox_bottom.color = Color(0.0, 0.0, 0.0, 1.0)
	letterbox_bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	letterbox_bottom.offset_top = 0.0
	letterbox_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(letterbox_bottom)
	name_card = Control.new()
	name_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	name_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_card.modulate.a = 0.0
	hud.add_child(name_card)
	name_card_title = _make_label(-30.0, 70.0, 84, Color(1.0, 0.35, 0.5), Color(0.5, 0.05, 0.3), Control.PRESET_CENTER)
	name_card_title.get_parent().remove_child(name_card_title)
	name_card.add_child(name_card_title)
	name_card_title.text = CheatState.display_name("SURGE")
	name_card_sub = _make_label(-130.0, -50.0, 30, Color(0.32, 0.95, 1.0), Color(0.04, 0.06, 0.12), Control.PRESET_CENTER)
	name_card_sub.get_parent().remove_child(name_card_sub)
	name_card.add_child(name_card_sub)
	name_card_sub.text = CheatState.display_name("THE REACTOR GUARDIAN")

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

# ---------------------------------------------------------------- cinematics

func _steam_texture() -> Texture2D:
	if _steam_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 64
		gt.height = 64
		_steam_tex = gt
	return _steam_tex

## Soft billboard steam puffs. up = rise speed, spread = sideways spread (deg), size = puff scale.
func _make_steam(parent: Node3D, pos: Vector3, amount: int, life: float, up: float, spread: float, size: float, col: Color) -> CPUParticles3D:
	var pt := CPUParticles3D.new()
	pt.position = pos
	pt.amount = amount
	pt.lifetime = life
	pt.explosiveness = 0.0
	pt.direction = Vector3.UP
	pt.spread = spread
	pt.initial_velocity_min = up * 0.7
	pt.initial_velocity_max = up * 1.2
	pt.gravity = Vector3(0.0, 0.4, 0.0)
	pt.scale_amount_min = size * 0.7
	pt.scale_amount_max = size * 1.3
	var ramp := Gradient.new()
	ramp.set_color(0, Color(col.r, col.g, col.b, 0.0))
	ramp.add_point(0.18, Color(col.r, col.g, col.b, col.a))
	ramp.set_color(ramp.get_point_count() - 1, Color(col.r, col.g, col.b, 0.0))
	pt.color_ramp = ramp
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _steam_texture()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.material = mat
	pt.mesh = qm
	pt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(pt)
	return pt

## Hall dressing (reactor_hall_detail.gd): arches, wall bays, pipes, trays, gantry, beacons, coolant channels and the
## reactor core chambers. Keeps the handles the Overload drives: heat cores, "heat" shaders, cold -> hot glows, beacons.
func _build_heat_panels(root: Node3D) -> void:
	var d: Dictionary = HallDetail.build(self, root, _trim_mats[0], _trim_mats[1], _core_mat)
	_heat_mats = d["heat_mats"]
	_heat_shader_mats = d["shader_mats"]
	_beacons = d["beacons"]
	_beacon_mat = d["beacon_mat"]
	_vent_frame_mat = d["frame_mat"]
	_vent_slat_mat = d["slat_mat"]
	_vent_hazard_mat = d["hazard_mat"]
	for m in d["tween_mats"]:
		_trim_mats.append(m)
		_trim_base.append((m as StandardMaterial3D).albedo_color)

## Floor exhaust vents: louvered hatches set into the coolant channel grates. The glow under the slats is additive
## (invisible when cold) and flares up when a vent is about to fire.
func _build_vent_grates(root: Node3D) -> void:
	var frame_mat: Material = _vent_frame_mat if _vent_frame_mat != null else _std(Color(0.06, 0.07, 0.09), 0.5, 0.8)
	var slat_mat: Material = _vent_slat_mat if _vent_slat_mat != null else frame_mat
	var haz_mat: Material = _vent_hazard_mat if _vent_hazard_mat != null else frame_mat
	for i in range(VENT_SPOTS.size()):
		var at: Vector3 = VENT_SPOTS[i]
		var holder := Node3D.new()
		holder.position = at
		if absf(at.x) < 0.5:
			holder.rotation.y = PI * 0.5 # centre-line vents sit on the cross channels
		root.add_child(holder)
		var glow_mat := StandardMaterial3D.new()
		glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		glow_mat.albedo_color = Color(0.0, 0.0, 0.0)
		_add_box(holder, Vector3(0.0, -0.1, 0.0), Vector3(1.1, 0.01, 2.0), glow_mat, false)
		# bolted hatch frame
		for e in [-1.0, 1.0]:
			_add_box(holder, Vector3(0.0, 0.035, e * 1.08), Vector3(1.5, 0.07, 0.16), frame_mat, false)
			_add_box(holder, Vector3(e * 0.68, 0.035, 0.0), Vector3(0.16, 0.07, 2.32), frame_mat, false)
			_add_box(holder, Vector3(0.0, 0.075, e * 1.08), Vector3(1.3, 0.012, 0.1), haz_mat, false)
			for ex in [-1.0, 1.0]:
				_add_box(holder, Vector3(ex * 0.68, 0.08, e * 1.08), Vector3(0.07, 0.03, 0.07), slat_mat, false)
		# angled louver slats
		for k in range(8):
			var slat := _add_box(holder, Vector3(0.0, 0.03, -0.875 + 0.25 * float(k)), Vector3(1.2, 0.02, 0.2), slat_mat, false)
			slat.rotation.x = 0.55
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.45, 0.12)
		light.light_energy = 0.0
		light.omni_range = 6.0
		light.position = Vector3(0.0, 0.8, 0.0)
		holder.add_child(light)
		var wisp := _make_steam(holder, Vector3(0.0, 0.1, 0.0), 6, 2.4, 0.7, 14.0, 1.1, Color(0.75, 0.85, 0.95, 0.12))
		var jet := _make_steam(holder, Vector3(0.0, 0.1, 0.0), 46, 1.0, 7.5, 6.0, 1.7, Color(1.0, 0.78, 0.55, 0.5))
		jet.emitting = false
		_vents.append({"node": holder, "glow": glow_mat, "light": light, "wisp": wisp, "jet": jet, "state": "idle", "t": 0.0, "hit": false, "pos": at})

# ---- cutscene plumbing (letterbox / camera pattern copied from the Black Knight Hall)

func _start_cutscene(kind: String, length: float) -> void:
	_cine_kind = kind
	_cine_t = 0.0
	_cine_len = length
	_cine_flags.clear()
	_set_cutscene_hud(false)
	_set_letterbox(true)
	if player != null and player.has_method("set_controls_enabled") and not PlayerHealth.is_dead:
		player.call("set_controls_enabled", false, false)
	var pcam := player.get("player_camera") as Camera3D if player != null else null
	cutscene_cam = Camera3D.new()
	cutscene_cam.name = "ReactorCutsceneCam"
	cutscene_cam.fov = 60.0
	add_child(cutscene_cam)
	if pcam != null:
		cutscene_cam.global_transform = pcam.global_transform
		cutscene_cam.fov = pcam.fov
	_cine_from = cutscene_cam.global_transform
	cutscene_cam.make_current()
	if kind == "intro":
		_prime_intro()
	else:
		_prime_phase2()

func _end_cutscene() -> void:
	var kind := _cine_kind
	_cine_kind = ""
	_set_cutscene_hud(true)
	_set_letterbox(false)
	var pcam := player.get("player_camera") as Camera3D if player != null else null
	if pcam != null:
		pcam.make_current()
	if cutscene_cam != null:
		cutscene_cam.queue_free()
		cutscene_cam = null
	if name_card != null:
		create_tween().tween_property(name_card, "modulate:a", 0.0, 0.4)
	if player != null and player.has_method("set_controls_enabled") and not PlayerHealth.is_dead and not is_exiting:
		player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	if boss != null and is_instance_valid(boss):
		boss.visible = true
		boss.call("cinematic_end", 0.6)
	for p in _intro_steam:
		if is_instance_valid(p):
			(p as CPUParticles3D).emitting = false
	if _core_light != null and kind == "intro":
		create_tween().tween_property(_core_light, "light_energy", 0.0, 1.2)
	if kind == "phase2":
		_hazards_on = vent_hazards_enabled
		_vent_clock = vent_interval * 0.6
		_show_banner("REACTOR OVERLOAD")

## Hides the health / chips HUD during a cutscene so the letterboxed shot is clean.
func _set_cutscene_hud(on: bool) -> void:
	var hh := get_node_or_null("HealthHUD")
	if hh is CanvasLayer:
		(hh as CanvasLayer).visible = on
	if boss_bar_box != null and not on:
		boss_bar_box.visible = false
	elif boss_bar_box != null and on:
		boss_bar_box.visible = boss != null and is_instance_valid(boss) and bool(boss.get("alive"))

func _set_letterbox(on: bool) -> void:
	if letterbox_top == null:
		return
	var h := cutscene_letterbox_height if on else 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(letterbox_top, "offset_bottom", h, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(letterbox_bottom, "offset_top", -h, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _look_cam(eye: Vector3, target: Vector3, fov: float) -> void:
	if cutscene_cam == null:
		return
	var sh := Vector3.ZERO
	if _shake_amt > 0.001:
		sh = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake_amt
	cutscene_cam.global_transform = Transform3D(Basis.looking_at((target + sh * 0.5) - (eye + sh), Vector3.UP), eye + sh)
	cutscene_cam.fov = fov

func _boss_pos() -> Vector3:
	return boss.global_position if boss != null and is_instance_valid(boss) else Vector3(0.0, 0.0, -20.0)

func _cine_process(delta: float) -> void:
	_shake_amt = move_toward(_shake_amt, 0.0, delta * 0.35)
	if _cine_kind == "":
		return
	_cine_t += delta
	if _cine_kind == "intro":
		_intro_step()
	else:
		_phase2_step()
	if _cine_t >= _cine_len:
		_end_cutscene()

# ---- entrance: core flares, vents blow, he walks out of the steam

func _prime_intro() -> void:
	if boss != null and is_instance_valid(boss):
		boss.call("cinematic_begin", "idle")
		boss.position = Vector3(0.0, 0.0, intro_boss_start_z)
	if player != null:
		player.global_position = player_start
	# thick steam rolling off the floor vents round the core and along the walkway
	for sx in [-1.6, 1.6]:
		_intro_steam.append(_make_steam(self, Vector3(sx, 0.1, intro_boss_start_z + 1.0), 40, 3.2, 2.4, 22.0, 3.6, Color(0.82, 0.88, 0.95, 0.34)))
	_intro_steam.append(_make_steam(self, Vector3(0.0, 0.1, intro_boss_start_z + 2.0), 36, 3.6, 1.6, 40.0, 4.4, Color(0.9, 0.7, 0.55, 0.26)))
	for v in _vents:
		var vp: Vector3 = v["pos"]
		if vp.z < -8.0:
			(v["wisp"] as CPUParticles3D).amount = 18
			(v["wisp"] as CPUParticles3D).scale_amount_max = 2.2
	name_card.modulate.a = 0.0

func _intro_step() -> void:
	var d := _cine_len
	var t := _cine_t
	var f := t / d
	var bz := _boss_pos().z
	# core pulses, hall lights stutter red while the reactor winds up
	if _core_light != null:
		_core_light.light_energy = (1.5 + 4.5 * clampf(f / 0.4, 0.0, 1.0)) * (0.85 + 0.15 * sin(t * 11.0))
	if f < 0.28:
		_shake_amt = maxf(_shake_amt, 0.012)
	# shot A (0 - 0.40): low wide dolly down the hall toward the glowing core
	if f < 0.40:
		var u := f / 0.40
		var eye := Vector3(0.0, 1.5, 12.0).lerp(Vector3(0.0, 1.9, 4.0), u)
		_look_cam(eye, Vector3(0.0, 2.6, -22.0), 62.0 - 8.0 * u)
	# shot B (0.40 - 0.72): low side-front angle tracking him as he steps out of the steam
	elif f < 0.72:
		var u := (f - 0.40) / 0.32
		var eye := Vector3(3.6, 0.55, bz + 6.6).lerp(Vector3(2.2, 0.8, bz + 5.2), u)
		_look_cam(eye, Vector3(0.0, boss_scale * 0.55, bz), 56.0)
	# shot C (0.72 - 1.0): hero shot, slow push-in on his face while the name card lands
	else:
		var u := (f - 0.72) / 0.28
		var eye := Vector3(0.0, 1.3, bz + 8.4).lerp(Vector3(0.0, 1.6, bz + 6.2), u)
		_look_cam(eye, Vector3(0.0, boss_scale * 0.78, bz), 48.0 - 4.0 * u)
	if boss == null or not is_instance_valid(boss):
		return
	# he appears in the steam and walks to his mark
	if f >= 0.26 and not _cine_flags.has("appear"):
		_cine_flags["appear"] = true
		boss.visible = true
		boss.call("cinematic_play", "walk", 0.9)
		_shake_amt = 0.05
	if f >= 0.26 and f < 0.70:
		var w := clampf((f - 0.26) / 0.44, 0.0, 1.0)
		boss.position = Vector3(0.0, 0.0, lerpf(intro_boss_start_z, intro_boss_end_z, w * w * (3.0 - 2.0 * w)))
		boss.call("_face_now", Vector3(0.0, 0.0, 1.0))
	if f >= 0.70 and not _cine_flags.has("stop"):
		_cine_flags["stop"] = true
		boss.position = Vector3(0.0, 0.0, intro_boss_end_z)
		boss.call("cinematic_play", "idle", 1.0)
		_shake_amt = 0.08
		var tw := create_tween()
		tw.tween_property(name_card, "modulate:a", 1.0, 0.5)
	if _cine_flags.has("stop") and f >= 0.70:
		boss.call("_face_now", (player.global_position - boss.global_position) if player != null else Vector3(0, 0, 1))

# ---- phase 2: roar, the hall overheats, the vents open

func _prime_phase2() -> void:
	if boss != null and is_instance_valid(boss):
		boss.call("cinematic_play", "idle", 1.0)
	name_card.modulate.a = 0.0
	_shake_amt = 0.1
	if not phase2_hall_change_enabled:
		return
	var tw := create_tween().set_parallel(true)
	# panels and trim go from cold cyan / magenta to furnace orange / red
	tw.tween_method(_set_heat, _heat_level, 1.0, phase2_cutscene_duration * 0.55).set_trans(Tween.TRANS_QUAD)

func _set_heat(h: float) -> void:
	_heat_level = h
	for i in range(_trim_mats.size()):
		var m := _trim_mats[i] as StandardMaterial3D
		var base: Color = _trim_base[i]
		m.albedo_color = base.lerp(HOT_RED if i == 1 else HEAT_COLOR, h)
	for i in range(_hall_lights.size()):
		var l := _hall_lights[i] as OmniLight3D
		var bl: Array = _hall_light_base[i]
		l.light_color = (bl[0] as Color).lerp(Color(1.0, 0.22, 0.1), h)
		l.light_energy = lerpf(float(bl[1]), float(bl[1]) * 1.6, h)
	if _env != null:
		_env.ambient_light_color = Color(0.35, 0.4, 0.55).lerp(Color(0.6, 0.2, 0.15), h)
	if _key_light != null:
		_key_light.light_color = Color(0.75, 0.85, 1.0).lerp(Color(1.0, 0.45, 0.3), h)
	if _core_mat != null:
		_core_mat.albedo_color = Color(2.4, 0.4, 0.4).lerp(Color(3.2, 0.5, 0.15), h)
	for sm in _heat_shader_mats:
		(sm as ShaderMaterial).set_shader_parameter("heat", h)
	if _beacon_mat != null:
		_beacon_mat.albedo_color = Color(0.28, 0.1, 0.02).lerp(Color(3.0, 0.9, 0.1), h)

func _heat_process(_delta: float) -> void:
	if _heat_level <= 0.001 or _heat_mats.is_empty():
		return
	var now := Time.get_ticks_msec() * 0.001
	for i in range(_heat_mats.size()):
		var m := _heat_mats[i] as StandardMaterial3D
		var flick := 0.72 + 0.28 * sin(now * (5.0 + float(i % 5)) + float(i) * 1.7) + 0.1 * sin(now * 23.0 + float(i))
		m.emission_energy_multiplier = _heat_level * 2.2 * flick
	if _core_light != null and _cine_kind == "":
		_core_light.light_energy = _heat_level * 3.0 * (0.8 + 0.2 * sin(now * 9.0))
	# warning beacons spin and sweep their light while the hall is in Overload
	for i in range(_beacons.size()):
		var bc: Dictionary = _beacons[i]
		(bc["pivot"] as Node3D).rotation.y = now * 7.0 + float(i) * 1.3
		if bc["light"] != null:
			(bc["light"] as OmniLight3D).light_energy = _heat_level * 2.4 * (0.35 + 0.65 * maxf(sin(now * 7.0 + float(i) * 1.3), 0.0))

func _phase2_step() -> void:
	var d := _cine_len
	var f := _cine_t / d
	var bp := _boss_pos()
	var to_p := Vector3(0.0, 0.0, 1.0)
	if player != null:
		to_p = player.global_position - bp
		to_p.y = 0.0
		to_p = to_p.normalized() if to_p.length() > 0.1 else Vector3(0.0, 0.0, 1.0)
	# low front shot that pushes in as he roars, then pulls up and back as the vents open
	var side := to_p.rotated(Vector3.UP, deg_to_rad(24.0))
	var eye: Vector3
	if f < 0.7:
		var u := f / 0.7
		eye = bp + side * lerpf(8.0, 5.4, u) + Vector3(0.0, lerpf(1.0, 1.5, u), 0.0)
		_look_cam(eye, bp + Vector3(0.0, boss_scale * lerpf(0.6, 0.8, u), 0.0), lerpf(58.0, 44.0, u))
	else:
		var u := (f - 0.7) / 0.3
		eye = bp + side * lerpf(5.4, 9.0, u) + Vector3(0.0, lerpf(1.5, 3.2, u), 0.0)
		_look_cam(eye, bp + Vector3(0.0, boss_scale * 0.6, 0.0), lerpf(44.0, 58.0, u))
	if boss != null and is_instance_valid(boss):
		boss.call("_face_now", to_p)
	_shake_amt = maxf(_shake_amt, 0.03 if f < 0.7 else 0.015)
	if f >= 0.45 and not _cine_flags.has("vents") and phase2_hall_change_enabled:
		_cine_flags["vents"] = true
		_shake_amt = 0.12
		# every grate blows open in a burst of steam
		for v in _vents:
			(v["jet"] as CPUParticles3D).restart()
			(v["jet"] as CPUParticles3D).emitting = true
			(v["light"] as OmniLight3D).light_energy = 3.0
			create_tween().tween_property(v["light"], "light_energy", 0.0, 1.4)
			get_tree().create_timer(0.9).timeout.connect(func(): (v["jet"] as CPUParticles3D).set_deferred("emitting", false))

func _on_boss_rage_started() -> void:
	if not phase2_cutscene_enabled:
		return
	if _cine_kind != "" or player == null:
		if boss != null and is_instance_valid(boss):
			boss.call("cinematic_end", 0.0) # never leave him frozen if the cutscene cannot play
		return
	_start_cutscene("phase2", phase2_cutscene_duration)

# ---- floor vent hazards (phase 2): grate glows + hisses, then a steam jet burns whoever stands on it

func _vent_set_state(v: Dictionary, st: String) -> void:
	v["state"] = st
	v["t"] = 0.0
	v["hit"] = false
	if st == "idle":
		(v["glow"] as StandardMaterial3D).albedo_color = Color(0.0, 0.0, 0.0)
		(v["light"] as OmniLight3D).light_energy = 0.0
		(v["jet"] as CPUParticles3D).emitting = false
	elif st == "jet":
		(v["jet"] as CPUParticles3D).restart()
		(v["jet"] as CPUParticles3D).emitting = true

func _vent_process(delta: float) -> void:
	if _vents.is_empty():
		return
	if _hazards_on and _cine_kind == "" and not is_exiting and not PlayerHealth.is_dead:
		_vent_clock -= delta
		if _vent_clock <= 0.0:
			_vent_clock = vent_interval
			_fire_vent_volley()
	for v in _vents:
		var st: String = v["state"]
		if st == "idle":
			continue
		v["t"] = float(v["t"]) + delta
		var t: float = v["t"]
		if st == "warn":
			var u := clampf(t / maxf(vent_warning_time, 0.05), 0.0, 1.0)
			var flick := 0.8 + 0.2 * sin(t * 30.0)
			(v["glow"] as StandardMaterial3D).albedo_color = HEAT_COLOR * (0.3 + 1.1 * u) * flick
			(v["light"] as OmniLight3D).light_energy = 2.4 * u * flick
			if (v["wisp"] as CPUParticles3D).amount != 6: # setting amount rebuilds the particle buffers, so only when it changes
				(v["wisp"] as CPUParticles3D).amount = 6
			if t >= vent_warning_time:
				_vent_set_state(v, "jet")
		elif st == "jet":
			(v["glow"] as StandardMaterial3D).albedo_color = HEAT_COLOR * 1.6
			(v["light"] as OmniLight3D).light_energy = 5.0
			if not bool(v["hit"]) and player != null and not PlayerHealth.is_dead:
				var pp := player.global_position
				var vp: Vector3 = (v["node"] as Node3D).global_position
				var flat := Vector2(pp.x - vp.x, pp.z - vp.z).length()
				var dodging := bool(player.get("is_rolling")) or pp.y > 0.9
				if flat <= vent_radius and not dodging:
					v["hit"] = true
					var dmg := PlayerHealth.max_health * vent_damage_fraction
					if PlayerHealth.damage(dmg):
						_show_banner("VENT BURN // -%d HP" % int(round(dmg)))
						player.velocity.y = maxf(player.velocity.y, 6.0)
			if t >= vent_jet_time:
				_vent_set_state(v, "idle")

func _fire_vent_volley() -> void:
	if player == null:
		return
	var pool: Array = []
	for v in _vents:
		if v["state"] != "idle":
			continue
		var vp: Vector3 = v["pos"]
		var d := Vector2(player.global_position.x - vp.x, player.global_position.z - vp.z).length()
		if d <= vent_pick_range:
			pool.append(v)
	pool.shuffle()
	var n := mini(vent_simultaneous, pool.size())
	for i in range(n):
		_vent_set_state(pool[i], "warn")

# ---------------------------------------------------------------- exit flow

func _process(delta: float) -> void:
	_cine_process(delta)
	_heat_process(delta)
	_vent_process(delta)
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
	if _cine_kind == "intro" and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
			_cine_t = maxf(_cine_t, _cine_len) # skip the entrance
			get_viewport().set_input_as_handled()
			return
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	var slash_button := MOUSE_BUTTON_RIGHT if click_scheme else MOUSE_BUTTON_LEFT
	if event is InputEventMouseButton and event.pressed and event.button_index == slash_button:
		_try_slash()

func _try_slash() -> void:
	if _cine_kind != "":
		return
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
