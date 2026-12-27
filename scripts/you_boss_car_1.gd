extends "res://scripts/hub.gd"
## You Boss Car: the Hub's starting station, twice as long, with "You" waiting on the bench.
##
## The scene is the hub station itself (same nodes, same assets/hub models) and this script extends hub.gd, so the platform,
## shelter, bench, vending machine, terminal, neon canopy, endless train, coast, moon and snowfall are the hub's own builders.
## Only the hub's menu / intro / boarding flow is left out (its _ready, _process and input handlers are replaced here).
##
##   1. The player arrives at the far end of the platform (player_spawn_inset from the south end), facing the bench end.
##   2. "You" (you_boss.gd) sits on the bench: the player's size and class look, holding the weapon from one car earlier
##      (RunManager.previous_car_build; the current build when the car is launched on its own).
##   3. Walking within intro_trigger_distance starts the bench intro (letterbox, cutscene camera, name card): he stands,
##      looks you up and down, nods, draws the weapon. Space / Enter / Esc skips.
##   4. He fights with the player's moveset. At 0 HP: Data Chips, the train doorway lights up as the EXIT.

const BladeSfx := preload("res://scripts/blade_sfx.gd")
const BladeWall := preload("res://scripts/blade_wall.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const HealthHUDScript := preload("res://scripts/health_hud.gd")
const YouBossScript := preload("res://scripts/you_boss.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"
const SLASH_HALF_ANGLE_DEG := 70.0
## Car exports handed to the boss under the same name.
const BOSS_TUNABLES: PackedStringArray = ["stand_offset", "intro_stand_time", "intro_look_time", "intro_nod_time", "intro_draw_time",
	"intro_look_up_degrees", "intro_look_down_degrees", "intro_nod_degrees", "damage_fraction_per_point", "attack_pause_min",
	"attack_pause_max", "post_combo_pause", "dodge_chance", "dodge_trigger_range", "roll_min_interval", "ranged_keep_distance",
	"ranged_min_distance", "ranged_burst_size", "ranged_reload_pause", "staff_spell_damage", "staff_cast_cooldown",
	"blade_attack_cooldown", "blade_damage", "blade_reach", "blade_hit_delay", "blade_anim_names", "element_neutral",
	"self_destruct_enabled", "self_destruct_hp_fraction", "self_destruct_windup", "self_destruct_damage", "self_destruct_interval",
	"self_destruct_first_delay", "self_destruct_light_energy"]

@export_group("Station Arena")
## Platform length as a multiple of the hub's station_platform_length (2 = twice the spawn station).
@export_range(1.0, 4.0, 0.1) var station_size_multiplier: float = 2.0
## Platform left behind the shelter at the bench end.
@export var bench_end_margin: float = 2.0
## How far from the far (south) end of the platform the player arrives.
@export var player_spawn_inset: float = 3.0
## Lamp posts (the hub's own platform lamps) every this many metres along the long platform.
@export var platform_lamp_spacing: float = 16.0
@export var show_helper_prompts: bool = false

@export_group("You Boss")
@export var you_boss_name: String = "YOU"
@export var you_boss_max_hp: float = 40.0
## Walking this close to the bench starts his stand-up.
@export var intro_trigger_distance: float = 6.5
@export var you_boss_chip_reward_min: int = 25
@export var you_boss_chip_reward_max: int = 40
@export var you_boss_relic_drop_count: int = 1
@export_group("Room: No Elements")
## True = no element damages him (no 1.5x triangle, Chill, Freeze, Shatter or Poison).
@export var element_neutral: bool = true
@export_group("Fight: Self-Destruct (second half)")
@export var self_destruct_enabled: bool = true
@export_range(0.05, 1.0, 0.05) var self_destruct_hp_fraction: float = 0.5
@export_range(1.0, 8.0, 0.1) var self_destruct_windup: float = 3.0
## HP the blast takes from the player anywhere on the map (cannot be dodged, not even by rolling).
@export var self_destruct_damage: float = 50.0
@export var self_destruct_interval: float = 14.0
@export var self_destruct_first_delay: float = 1.5
@export var self_destruct_light_energy: float = 9.0
@export_group("Station")
## Player HP lost per 1.0 of his weapon's damage, as a fraction of max HP.
@export_range(0.005, 0.5, 0.005) var damage_fraction_per_point: float = 0.06
@export var hit_knockback: float = 5.0
@export var attack_pause_min: float = 0.2
@export var attack_pause_max: float = 0.6
@export var post_combo_pause: float = 0.9
@export_range(0.0, 1.0, 0.05) var dodge_chance: float = 0.45
@export var dodge_trigger_range: float = 3.8
@export var roll_min_interval: float = 1.6
@export var ranged_keep_distance: float = 9.0
@export var ranged_min_distance: float = 5.0
@export var ranged_burst_size: int = 4
@export var ranged_reload_pause: float = 1.5
@export var staff_spell_damage: float = 1.6
@export var staff_cast_cooldown: float = 1.3

@export_group("Bench Intro")
@export var intro_cinematic_enabled: bool = true
@export var stand_offset: Vector3 = Vector3(0.0, 0.0, 1.25)
@export var intro_stand_time: float = 1.1
@export var intro_look_time: float = 1.9
@export var intro_nod_time: float = 0.95
@export var intro_draw_time: float = 1.25
@export var intro_look_up_degrees: float = 14.0
@export var intro_look_down_degrees: float = 30.0
@export var intro_nod_degrees: float = 15.0
@export var intro_subtitle: String = ""
@export var cutscene_letterbox_height: float = 86.0
## The bench intro is ended by force this many seconds after it should have finished (never stuck).
@export_range(0.5, 10.0, 0.1) var cutscene_failsafe_seconds: float = 3.0
@export var cutscene_fov: float = 42.0

@export_group("Bench Intro Dialogue")
## Typewriter lines shown in the letterbox during the bench intro. Each entry: {"text": String, "start_time": seconds after
## the cutscene starts, "duration": seconds the typewriter takes to type the line}. Replace / extend freely. The boss script's
## intro lasts intro_stand_time + intro_look_time + intro_nod_time + intro_draw_time seconds: raise those if lines run longer.
@export var intro_dialogue: Array[Dictionary] = [
	{"text": "found you.", "start_time": 1.4, "duration": 1.1},
]
@export var dialogue_hold_time: float = 1.2
@export var dialogue_font_size: int = 44
@export var dialogue_color: Color = Color(0.92, 0.97, 1.0)
@export var dialogue_outline_color: Color = Color(0.04, 0.22, 0.32)

@export_group("Station Dressing")
## false = the hub station exactly as the hub scene builds it (its own shelter, bench, terminal). true = my redesigned dressing.
@export var dressing_enabled: bool = false
## The starting hub's "CAR 999 - BOARDING" sign and its vending machine, kept so this station matches the hub.
@export var keep_hub_boarding_sign: bool = true
@export var keep_hub_vending_machine: bool = true
## Text on both signs (the boarding sign under the canopy and the sign mounted by the train door), in red.
@export var sign_text: String = "TIMES UP"
@export var sign_text_color: Color = Color(1.0, 0.08, 0.06)
@export var sign_text_outline: Color = Color(0.30, 0.0, 0.0)
@export var door_sign_enabled: bool = true
@export var door_sign_pixel_size: float = 0.0034
@export var station_name_text: String = "INFINITY TRACK"
@export var station_sub_text: String = "PLATFORM 9  //  LAST DEPARTURE"
@export var canopy_height: float = 3.95
@export var canopy_drop: float = 0.38
@export var warm_light_color: Color = Color(1.0, 0.76, 0.46)
@export var cool_light_color: Color = Color(0.58, 0.80, 1.0)
@export var accent_cyan: Color = Color(0.25, 1.6, 1.8)
@export var pendant_lamp_count: int = 4
@export var pendant_light_energy: float = 1.3
@export var heritage_lamp_spacing: float = 8.0
@export var heritage_lamp_light_energy: float = 1.2
@export_range(0.0, 1.5, 0.05) var light_pool_strength: float = 0.55
@export_range(0, 3) var vending_machine_count: int = 3
@export_range(0, 6) var extra_bench_count: int = 3
@export var ticket_office_enabled: bool = true
@export var railing_enabled: bool = true
@export var floor_markings_enabled: bool = true
@export var clutter_enabled: bool = true
@export_range(0, 120) var snow_drift_count: int = 44
@export var decor_seed: int = 7

@export_group("Laser Light Blade")
@export var blade_attack_cooldown: float = 0.65
@export var blade_damage: float = 1.0
@export var blade_reach: float = 2.4
@export var blade_hit_delay: float = 0.14
@export_range(0.0, 2.0, 0.01) var slash_sound_volume: float = 0.8
@export_range(0.0, 2.0, 0.01) var hit_marker_volume: float = 0.9
@export_range(0.0, 0.5, 0.01) var slash_pitch_variation: float = 0.12
@export var blade_anim_speed: float = 1.0
@export var blade_anim_names: PackedStringArray = PackedStringArray(["sword_regular_a", "sword_regular_b"])

@export_group("Graphics Pass")
## Master switch and quality tier (0 off, 1 low, 2 medium, 3 high) for the Graphics Pass on this car (graphics_kit.gd). Visual only.
@export var graphics_pass_enabled: bool = true
@export_range(0, 3) var graphics_quality_tier: int = 2
@export_range(0.0, 3.0, 0.05) var volumetric_fog_scale: float = 1.0
@export_range(0.0, 1.5, 0.05) var god_ray_strength: float = 0.6
@export_range(0.0, 1.0, 0.05) var color_grade_strength: float = 0.7
@export_range(0.0, 1.0, 0.05) var bloom_cap_on_telegraphs: float = 0.4
@export var procedural_detail_density: float = 1.0
@export_range(0.0, 2.0, 0.05) var ambient_particle_amount: float = 1.0
@export var particle_quality: int = 2
@export_range(0.0, 1.5, 0.05) var enemy_rim_strength: float = 0.5
## Base density of the station-fog layer (before the volumetric_fog_scale slider). Kept thin so the boss and his attacks stay readable.
@export var gp_fog_density: float = 0.012
## Exposure trim applied after the ACES switch so the snow and screens do not blow out.
@export_range(0.4, 1.5, 0.01) var gp_exposure_trim: float = 0.62
## Cool teal-blue night grade of the station (shadow tint / highlight tint of the colour grade).
@export var gp_grade_shadow: Color = Color(0.88, 0.96, 1.08)
@export var gp_grade_high: Color = Color(1.05, 1.0, 0.93)
## Snow lumps scattered on the platform edges (MultiMesh, decorative, no collision).
@export var gp_snow_lump_count: int = 520
@export_group("Flow")
@export var hub_scene_path: String = "res://scenes/hub.tscn"
## Set by RunManager: the next car. Empty = back to the station.
@export var next_level_scene: String = ""
@export var exit_transition_delay: float = 0.65

const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
var project_font: Font
var arc_shader: Shader
var boss: CharacterBody3D
var exit_locked: bool = true
var is_exiting: bool = false
var next_slash_time_msec: int = 0
var combo_index: int = 0
var exit_blocker: StaticBody3D
var exit_sub_label: Label3D
var hud: CanvasLayer
var prompt_label: Label
var banner_label: Label
var hit_label: Label
var entry_flash: ColorRect
var hurt_flash: ColorRect
var boss_bar_fill: ColorRect
var boss_bar_trail: ColorRect
var boss_bar_box: Control
var hit_tween: Tween
var banner_tween: Tween
var _door_glow: Array = []
# bench intro cutscene
var cutscene_active: bool = false
var _cut_layer: CanvasLayer
var _cut_bars: Array = []
var _cut_card: Control
var _cut_cam: Camera3D
var _cut_t: float = 0.0
var _cut_phase: int = -1
var _health_hud: CanvasLayer
var _cut_dialogue_label: Label
var _cut_failsafe_id: int = 0

func _ready() -> void:
	BladeSfx.configure(slash_sound_volume, hit_marker_volume, slash_pitch_variation)
	state = HubState.GAMEPLAY
	is_boarding = false
	if ResourceLoader.exists(FONT_PATH):
		project_font = load(FONT_PATH) as Font
	arc_shader = _make_arc_shader()
	_warm_up_arc()
	# ---- the hub station, built by the hub's own functions, with a platform station_size_multiplier times as long
	_setup_audio_buses_and_music()
	_place_boarding_doorway()
	# The open boarding car is replaced by one more closed car (spawned below, after the endless train).
	boarding_car.get_parent().remove_child(boarding_car)
	boarding_car.free()
	var sign_node := get_node_or_null("BoardingSign3D")
	if sign_node != null and not keep_hub_boarding_sign:
		remove_child(sign_node)
		sign_node.free()
	_compute_station_extents()
	var length := (platform_south_z - platform_north_z) * maxf(station_size_multiplier, 1.0)
	platform_north_z = PLATFORM_CORE_NORTH_Z - maxf(bench_end_margin, 0.0) # the bench and shelter sit at one end ...
	platform_south_z = platform_north_z + length                            # ... and all the extra length runs the other way
	_cars_south = int(ceil((platform_south_z - _door_z()) / maxf(hub_car_spacing, 1.0))) + 1
	_cars_north = maxi(_cars_north, 2)
	_build_station_train()
	_spawn_closed_car(_door_z(), false)
	_build_station_platform()
	_build_long_platform_lamps()
	_build_coastal_tracks()
	_build_snow_curbs()
	_build_coastal_land()
	_build_canopy_neon_fixtures()
	_enhance_hub_materials()
	_apply_station_look()
	_build_station_shelter()
	_restyle_boarding_sign()
	if door_sign_enabled:
		_build_door_sign()
	var vend_col := get_node_or_null("Platform/VendingPillarCol") as CollisionShape3D
	if vend_col != null and not keep_hub_vending_machine:
		vend_col.disabled = true
	hint_label.visible = false
	status_label.visible = false
	flash_rect.color.a = 0.0
	bench_col.disabled = false
	music_player.stop()
	_resume_ocean_ambience(0.8)
	# ---- the fight
	_build_exit()
	_build_hud()
	_build_cutscene_layer()
	_health_hud = HealthHUDScript.new()
	_health_hud.name = "HealthHUD"
	add_child(_health_hud)
	_place_player()
	_spawn_boss()
	_set_prompt("LEFT CLICK TO SLASH // SOMEONE IS ON THE BENCH")
	entry_flash.color = Color(0.02, 0.04, 0.08, 1.0)
	create_tween().tween_property(entry_flash, "color:a", 0.0, 0.8)
	_apply_graphics_pass()

func _restyle_boarding_sign() -> void:
	var bs := get_node_or_null("BoardingSign3D")
	if bs == null:
		return
	for l in bs.find_children("*", "Label3D", true, false):
		var lab := l as Label3D
		lab.text = sign_text
		lab.modulate = sign_text_color
		lab.outline_modulate = sign_text_outline

## The hub's wall sign beside the train door (entrance_sign.gd), with its text replaced and its "press E" reading switched off.
func _build_door_sign() -> void:
	var es := Node3D.new()
	es.name = "EntranceSign"
	es.set_script(load("res://scripts/entrance_sign.gd"))
	add_child(es)
	es.set_process(false)
	es.set_process_unhandled_input(false)
	for c in es.get_children():
		if c is CanvasLayer:
			(c as CanvasLayer).visible = false
	for l in es.find_children("*", "Label3D", true, false):
		var lab := l as Label3D
		lab.text = sign_text
		lab.modulate = sign_text_color
		lab.outline_modulate = sign_text_outline
		lab.pixel_size = door_sign_pixel_size

## The hub's own vending machine, unless keep_hub_vending_machine is turned off.
func _build_station_vending_machine() -> void:
	if keep_hub_vending_machine:
		super._build_station_vending_machine()

## The hub's end-of-platform lamp posts, repeated down the long platform so the walk to the bench is lit.
func _build_long_platform_lamps() -> void:
	var n := platform_north_z
	var s := platform_south_z
	var gap := maxf(platform_lamp_spacing, 6.0)
	var z := PLATFORM_CORE_SOUTH_Z + gap * 0.5
	while z + gap < s - 4.0:
		platform_north_z = z - 1.1
		platform_south_z = z + gap + 1.1
		_build_platform_end_lamps()
		z += gap * 2.0
	platform_north_z = n
	platform_south_z = s

func _place_player() -> void:
	if player == null:
		return
	intro_camera.current = false
	player.visible = true
	player.global_position = Vector3(PLATFORM_CENTER_X, 0.05, platform_south_z - maxf(player_spawn_inset, 1.0))
	var p_vis := player.get_node_or_null("Visual") as Node3D
	if p_vis != null:
		p_vis.rotation.y = PI # facing up the platform, toward the bench end (-z)
	var cam_pivot := player.get_node_or_null("CameraPivot") as Node3D
	if cam_pivot != null:
		cam_pivot.rotation = Vector3(PLAY_START_CAM_PITCH, 0.0, 0.0)
	var p_cam := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if p_cam != null:
		p_cam.current = true
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")

# ---------------------------------------------------------------- "You"

func _spawn_boss() -> void:
	var build: Dictionary = {}
	var rm := get_node_or_null("/root/RunManager")
	if rm != null and rm.has_method("_snapshot_previous_car_build"):
		# RunManager takes this snapshot itself a frame after a car loads, which is after this _ready: take it now. The
		# inventory at this moment is exactly what the car before this one was cleared with.
		rm.call("_snapshot_previous_car_build")
	if rm != null and rm.get("previous_car_build") is Dictionary:
		build = (rm.get("previous_car_build") as Dictionary).duplicate(true)
	boss = CharacterBody3D.new()
	boss.name = "YouBoss"
	boss.set_script(YouBossScript)
	boss.call("setup", self, player, build)
	boss.set("max_hp", you_boss_max_hp)
	boss.set("relic_drop_count", you_boss_relic_drop_count)
	boss.set("seat_position", BENCH_SEAT_POS)
	boss.set("seat_yaw", BENCH_FACING_YAW)
	boss.set("arena_x", Vector2(PLATFORM_CENTER_X - PLATFORM_WIDTH * 0.5 + 0.5, PLATFORM_CENTER_X + PLATFORM_WIDTH * 0.5 - 0.5))
	boss.set("arena_z", Vector2(SHELTER_Z1 + 0.2, platform_south_z - 0.6))
	for key in BOSS_TUNABLES:
		boss.set(key, get(key))
	boss.connect("hit_player", _on_boss_hit_player)
	boss.connect("hp_changed", _on_boss_hp_changed)
	boss.connect("defeated", _on_boss_defeated)
	boss.connect("intro_finished", _on_boss_intro_finished)
	boss.connect("provoked", _start_intro)
	boss.connect("slash_arc", _spawn_arc_at)
	boss.connect("self_destruct_started", _on_self_destruct_started)
	boss.connect("self_destruct_fired", _on_self_destruct_fired)
	add_child(boss)

func _on_self_destruct_started(windup: float) -> void:
	_show_banner("SELF-DESTRUCT // NO DODGING")
	_set_prompt("-%d HP ANYWHERE IN %d SECONDS" % [int(round(self_destruct_damage)), int(round(windup))])

var _blast_pending: bool = false

func _on_self_destruct_fired() -> void:
	_blast_pending = true # the hit_player signal that follows is the undodgeable blast
	if hurt_flash != null:
		hurt_flash.color = Color(1.0, 0.75, 0.4, 0.55)
		create_tween().tween_property(hurt_flash, "color:a", 0.0, 0.7)

func _start_intro() -> void:
	if boss == null or int(boss.get("state")) != 0 or cutscene_active:
		return
	boss.call("begin_intro")
	if not intro_cinematic_enabled or player == null:
		return
	cutscene_active = true
	_cut_t = 0.0
	_cut_phase = -1
	player.call("set_controls_enabled", false, false)
	player.velocity = Vector3.ZERO
	var to := boss.global_position - player.global_position
	var p_vis := player.get_node_or_null("Visual") as Node3D
	if p_vis != null and Vector2(to.x, to.z).length() > 0.01:
		p_vis.rotation.y = atan2(to.x, to.z)
	hud.visible = false
	_health_hud.visible = false
	_cut_layer.visible = true
	if _cut_dialogue_label != null:
		_cut_dialogue_label.text = ""
		_cut_dialogue_label.visible_characters = 0
	# Hard failsafe that does not depend on _process, the boss's physics frames or any signal: the cutscene is always closed.
	_cut_failsafe_id += 1
	var my_id := _cut_failsafe_id
	var total := _intro_script_length() + maxf(cutscene_failsafe_seconds, 0.5)
	get_tree().create_timer(total, true, false, true).timeout.connect(func() -> void:
		if my_id == _cut_failsafe_id and cutscene_active:
			_force_end_cutscene())
	for bar: ColorRect in _cut_bars:
		bar.modulate.a = 0.0
		create_tween().tween_property(bar, "modulate:a", 1.0, 0.35)
	var p_cam := player.get("player_camera") as Camera3D
	_cut_cam.fov = cutscene_fov
	_cut_cam.global_transform = p_cam.global_transform if p_cam != null else global_transform
	_cut_cam.current = true

func _step_cutscene(delta: float) -> void:
	_cut_t += delta
	# Failsafe: the bench intro can never outlast its own script by more than cutscene_failsafe_seconds.
	if _cut_t > _intro_script_length() + cutscene_failsafe_seconds or boss == null or not is_instance_valid(boss):
		_force_end_cutscene()
		return
	_step_dialogue()
	var phase := int(boss.get("intro_phase"))
	var b := boss.global_position
	var to := player.global_position - b
	to.y = 0.0
	var fwd := to.normalized() if to.length_squared() > 0.01 else Vector3(0.0, 0.0, 1.0)
	var right := Vector3(fwd.z, 0.0, -fwd.x)
	var pos := _cut_cam.global_position
	var look := b + Vector3(0.0, 1.1, 0.0)
	match phase:
		1: # he gets up off the bench: three-quarter shot, drifting in
			pos = b + fwd * 3.4 + right * 2.2 + Vector3(0.0, 1.25, 0.0)
		2, 3: # looks you up and down, nods: over the player's shoulder onto his face
			pos = player.global_position - fwd * 0.9 + right * 0.75 + Vector3(0.0, 1.7, 0.0)
			look = b + Vector3(0.0, 1.5, 0.0)
		4: # the draw: low, on the weapon side
			pos = b + fwd * 2.3 - right * 1.3 + Vector3(0.0, 0.95, 0.0)
			look = b + Vector3(0.0, 1.15, 0.0)
	if phase != _cut_phase:
		var cut := _cut_phase != -1 and not (_cut_phase == 2 and phase == 3)
		_cut_phase = phase
		if cut:
			_cut_cam.global_position = pos - fwd * 0.25 # hard cut, then a slow push
		if phase == 3:
			_show_name_card()
	_cut_cam.global_position = _cut_cam.global_position.lerp(pos, clampf(delta * (1.6 if _cut_phase == 1 else 0.9), 0.0, 1.0))
	_cut_cam.look_at(look, Vector3.UP)

func _intro_script_length() -> float:
	var t := intro_stand_time + intro_look_time + intro_nod_time + intro_draw_time
	for line in intro_dialogue:
		t = maxf(t, float(line.get("start_time", 0.0)) + float(line.get("duration", 0.0)) + 0.3)
	return t

## Types the active dialogue line (typewriter) into the letterbox.
func _step_dialogue() -> void:
	if _cut_dialogue_label == null:
		return
	var shown := ""
	var chars := 0
	for line in intro_dialogue:
		var st := float(line.get("start_time", 0.0))
		var du := maxf(float(line.get("duration", 1.0)), 0.05)
		if _cut_t >= st and _cut_t <= st + du + dialogue_hold_time:
			shown = str(line.get("text", ""))
			chars = int(ceil(clampf((_cut_t - st) / du, 0.0, 1.0) * float(shown.length())))
	_cut_dialogue_label.text = shown
	_cut_dialogue_label.visible_characters = chars

## Skip key / timeout / cutscene gone wrong: make the boss stand ready, then close the cutscene no matter what.
func _force_end_cutscene() -> void:
	if boss != null and is_instance_valid(boss):
		boss.call("skip_intro")
	if cutscene_active:
		_on_boss_intro_finished()

func _close_cutscene() -> void:
	if not cutscene_active:
		return
	cutscene_active = false
	_cut_failsafe_id += 1
	if _cut_cam != null:
		_cut_cam.current = false
	if player != null and is_instance_valid(player):
		var p_cam := player.get("player_camera") as Camera3D
		if p_cam != null:
			p_cam.current = true
		if not PlayerHealth.is_dead and player.has_method("set_controls_enabled"):
			player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	if hud != null:
		hud.visible = true
	if _health_hud != null:
		_health_hud.visible = true
	for bar: ColorRect in _cut_bars:
		create_tween().tween_property(bar, "modulate:a", 0.0, 0.3)
	if _cut_card != null:
		create_tween().tween_property(_cut_card, "modulate:a", 0.0, 0.3)
	if _cut_dialogue_label != null:
		_cut_dialogue_label.text = ""
	get_tree().create_timer(0.32).timeout.connect(func() -> void:
		if _cut_layer != null and not cutscene_active:
			_cut_layer.visible = false)

func _on_boss_intro_finished() -> void:
	# Close the cutscene FIRST: nothing after this point (HUD, music) may leave the player stuck behind the letterbox.
	_close_cutscene()
	if boss_bar_box != null:
		boss_bar_box.visible = true
		create_tween().tween_property(boss_bar_box, "modulate:a", 1.0, 0.6)
	_set_prompt("LEFT CLICK TO SLASH // DEFEAT " + you_boss_name)
	if exit_locked and exit_sub_label != null:
		exit_sub_label.text = "LOCKED // BOSS"
	var bm := get_node_or_null("/root/BossMusic")
	if bm != null and bm.has_method("play"):
		bm.call("play")

func _build_cutscene_layer() -> void:
	_cut_layer = CanvasLayer.new()
	_cut_layer.name = "YouCutscene"
	_cut_layer.layer = 7
	_cut_layer.visible = false
	add_child(_cut_layer)
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color(0, 0, 0, 1)
		bar.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		if top:
			bar.offset_bottom = cutscene_letterbox_height
		else:
			bar.offset_top = -cutscene_letterbox_height
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cut_layer.add_child(bar)
		_cut_bars.append(bar)
	_cut_card = Control.new()
	_cut_card.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_cut_card.offset_left = -520.0
	_cut_card.offset_right = 520.0
	_cut_card.offset_top = -250.0
	_cut_card.offset_bottom = -110.0
	_cut_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cut_card.modulate.a = 0.0
	_cut_layer.add_child(_cut_card)
	var title := Label.new()
	title.text = you_boss_name
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_bottom = 92.0
	_style_label(title, 78, Color(0.9, 0.98, 1.0), Color(0.05, 0.3, 0.45))
	_cut_card.add_child(title)
	var rule := ColorRect.new()
	rule.color = Color(0.22, 0.95, 1.0, 0.9)
	rule.set_anchors_preset(Control.PRESET_TOP_WIDE)
	rule.offset_left = 330.0
	rule.offset_right = -330.0
	rule.offset_top = 96.0
	rule.offset_bottom = 99.0
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cut_card.add_child(rule)
	if intro_subtitle != "":
		var sub := Label.new()
		sub.text = intro_subtitle
		sub.set_anchors_preset(Control.PRESET_TOP_WIDE)
		sub.offset_top = 104.0
		sub.offset_bottom = 138.0
		_style_label(sub, 24, Color(1.0, 0.5, 0.9), Color(0.25, 0.02, 0.2))
		_cut_card.add_child(sub)
	_cut_dialogue_label = Label.new()
	_cut_dialogue_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_cut_dialogue_label.offset_top = -cutscene_letterbox_height
	_cut_dialogue_label.offset_bottom = 0.0
	_cut_dialogue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cut_dialogue_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cut_dialogue_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_label(_cut_dialogue_label, dialogue_font_size, dialogue_color, dialogue_outline_color)
	_cut_dialogue_label.visible_characters = 0
	_cut_layer.add_child(_cut_dialogue_label)
	_cut_cam = Camera3D.new()
	_cut_cam.name = "CutsceneCamera"
	add_child(_cut_cam)

func _show_name_card() -> void:
	if _cut_card == null:
		return
	var tw := create_tween()
	tw.tween_property(_cut_card, "modulate:a", 1.0, 0.45)

func _on_boss_hp_changed(hp: float, max_hp: float) -> void:
	var f := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	if boss_bar_fill != null:
		boss_bar_fill.anchor_right = f
	if boss_bar_trail != null:
		var tw := create_tween()
		tw.tween_interval(0.25)
		tw.tween_property(boss_bar_trail, "anchor_right", f, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _on_boss_hit_player(src: Node3D, fraction: float) -> void:
	if is_exiting or player == null or PlayerHealth.is_dead:
		return
	var dmg := PlayerHealth.max_health * fraction
	var blast := _blast_pending
	_blast_pending = false
	if not PlayerHealth.damage(dmg, blast):
		return # rolling i-frames (the self-destruct blast ignores them)
	_show_banner("HIT // -%d HP" % int(round(dmg)))
	if hurt_flash != null:
		hurt_flash.color = Color(1.0, 0.2, 0.25, 0.28)
		create_tween().tween_property(hurt_flash, "color:a", 0.0, 0.45)
	var away := player.global_position - src.global_position
	away.y = 0.0
	if away.length_squared() > 0.0001:
		player.velocity += away.normalized() * hit_knockback
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)

func _on_boss_defeated(b: Node3D) -> void:
	BossMusic.stop()
	_show_banner(you_boss_name + " DEFEATED")
	if boss_bar_box != null:
		boss_bar_box.visible = false
	_spawn_chip_reward(b.global_position + Vector3(0.0, 1.0, 0.0))
	_unlock_exit()

func _spawn_chip_reward(origin: Vector3) -> void:
	var lo := mini(you_boss_chip_reward_min, you_boss_chip_reward_max)
	var hi := maxi(you_boss_chip_reward_min, you_boss_chip_reward_max)
	for i in randi_range(lo, hi):
		var chip := Node3D.new()
		chip.set_script(load(DataChips.PICKUP_SCRIPT_PATH))
		chip.set("magnet_radius", DataChips.chip_magnet_radius)
		chip.set("is_magenta", i % 2 == 1)
		add_child(chip)
		var ang := randf() * TAU
		chip.global_position = origin + Vector3(cos(ang) * 0.3, 0.1, sin(ang) * 0.3)
		chip.set("burst_velocity", Vector3(cos(ang) * randf_range(1.2, 3.8), randf_range(2.4, 4.6), sin(ang) * randf_range(1.2, 3.8)))

# ---------------------------------------------------------------- EXIT: the train's open doorway

func _build_exit() -> void:
	var dz := _door_z()
	# The warm doorway stays dark until he is beaten.
	for path in ["EndlessTrain/DoorwayPortalGlow", "EndlessTrain/DoorwayWarmBlast", "EndlessTrain/DoorwayWarmSpill"]:
		var n := get_node_or_null(path) as Node3D
		if n != null:
			n.visible = false
			_door_glow.append(n)
	var title := Label3D.new()
	title.position = Vector3(-1.94, 3.5, dz)
	title.rotation.y = PI * 0.5
	title.pixel_size = 0.0052
	title.modulate = Color(1.9, 0.6, 1.7)
	title.outline_modulate = Color(0.35, 0.15, 0.6)
	title.text = "EXIT"
	title.font_size = 124
	title.outline_size = 14
	if project_font != null:
		title.font = project_font
	add_child(title)
	exit_sub_label = Label3D.new()
	exit_sub_label.position = Vector3(-1.93, 3.02, dz)
	exit_sub_label.rotation.y = PI * 0.5
	exit_sub_label.pixel_size = 0.0038
	exit_sub_label.modulate = Color(0.32, 1.85, 2.25)
	exit_sub_label.text = "LOCKED"
	exit_sub_label.font_size = 44
	if project_font != null:
		exit_sub_label.font = project_font
	add_child(exit_sub_label)
	exit_blocker = StaticBody3D.new()
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(0.4, 3.0, 2.3)
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = Vector3(-2.08, 1.5, dz + 0.05)
	add_child(exit_blocker)

func _unlock_exit() -> void:
	exit_locked = false
	if exit_blocker != null:
		exit_blocker.queue_free()
		exit_blocker = null
	for n: Node3D in _door_glow:
		n.visible = true
	if exit_sub_label != null:
		exit_sub_label.text = "NEXT CAR" if _resolve_next_level_path() != "" else "RETURN TO STATION"
	_set_prompt("WALK INTO THE EXIT")
	_show_banner("EXIT UNLOCKED")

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

func _full_rect(col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(r)
	return r

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.name = "YouHUD"
	hud.layer = 6
	add_child(hud)
	entry_flash = _full_rect(Color(0, 0, 0, 0))
	hurt_flash = _full_rect(Color(1.0, 0.2, 0.25, 0.0))
	_build_boss_bar()
	prompt_label = _make_label(-230.0, -170.0, 26, Color(0.5, 0.95, 1.0), Color(0.04, 0.06, 0.12), Control.PRESET_CENTER_BOTTOM)
	banner_label = _make_label(-180.0, -120.0, 38, Color(0.85, 0.95, 1.0), Color(0.05, 0.1, 0.25), Control.PRESET_CENTER)
	banner_label.modulate.a = 0.0
	hit_label = _make_label(-80.0, -30.0, 34, Color(1.0, 0.85, 0.4), Color(0.2, 0.05, 0.0), Control.PRESET_CENTER)
	hit_label.text = "HIT"
	hit_label.offset_left = -100.0
	hit_label.offset_right = 100.0
	hit_label.modulate.a = 0.0

## Wide bar top centre (clear of the AGE / DATA CHIPS counters): his name over a cyan-rimmed frame, red fill, pale trail.
func _build_boss_bar() -> void:
	boss_bar_box = Control.new()
	boss_bar_box.name = "YouBar"
	boss_bar_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_bar_box.offset_left = -370.0
	boss_bar_box.offset_right = 370.0
	boss_bar_box.offset_top = 12.0
	boss_bar_box.offset_bottom = 86.0
	boss_bar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_box.modulate.a = 0.0
	boss_bar_box.visible = false
	hud.add_child(boss_bar_box)
	var name_l := Label.new()
	name_l.text = you_boss_name
	name_l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	name_l.offset_bottom = 40.0
	_style_label(name_l, 32, Color(0.85, 0.98, 1.0), Color(0.03, 0.14, 0.3))
	boss_bar_box.add_child(name_l)
	var frame := Panel.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_top = 44.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.03, 0.07, 0.92)
	sb.border_color = Color(0.22, 0.95, 1.0, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(3)
	sb.shadow_color = Color(1.0, 0.28, 0.86, 0.35)
	sb.shadow_size = 6
	frame.add_theme_stylebox_override("panel", sb)
	boss_bar_box.add_child(frame)
	var back := Control.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.offset_left = 4.0
	back.offset_top = 4.0
	back.offset_right = -4.0
	back.offset_bottom = -4.0
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(back)
	boss_bar_trail = ColorRect.new()
	boss_bar_trail.color = Color(0.92, 0.97, 1.0, 0.85)
	boss_bar_trail.anchor_right = 1.0
	boss_bar_trail.anchor_bottom = 1.0
	boss_bar_trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(boss_bar_trail)
	boss_bar_fill = ColorRect.new()
	boss_bar_fill.color = Color(0.74, 0.07, 0.13)
	boss_bar_fill.anchor_right = 1.0
	boss_bar_fill.anchor_bottom = 1.0
	boss_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(boss_bar_fill)
	var shine := ColorRect.new()
	shine.color = Color(1.0, 0.55, 0.55, 0.28)
	shine.anchor_right = 1.0
	shine.anchor_bottom = 0.4
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_fill.add_child(shine)

## Helper / objective prompt: hidden unless show_helper_prompts (or the ATTACK HINTS cheat) is on.
func _set_prompt(text: String) -> void:
	if prompt_label != null:
		prompt_label.text = text if (show_helper_prompts or CheatState.cheat_attack_hints) else ""

func _show_banner(text: String) -> void:
	banner_label.text = text
	if banner_tween != null and banner_tween.is_valid():
		banner_tween.kill()
	banner_label.modulate.a = 1.0
	banner_tween = create_tween()
	banner_tween.tween_interval(1.6)
	banner_tween.tween_property(banner_label, "modulate:a", 0.0, 0.5)

# ---------------------------------------------------------------- flow (replaces the hub's menu / boarding flow)

func _process(delta: float) -> void:
	if snow_particles != null and player != null:
		snow_particles.global_position = Vector3(player.global_position.x, 9.0, player.global_position.z)
	if cutscene_active and (player == null or boss == null or is_exiting or PlayerHealth.is_dead):
		_force_end_cutscene()
		return
	if player == null or boss == null or is_exiting or PlayerHealth.is_dead:
		return
	if cutscene_active:
		_step_cutscene(delta)
		return
	if int(boss.get("state")) == 0 and player.global_position.distance_squared_to(boss.global_position) <= intro_trigger_distance * intro_trigger_distance:
		_start_intro()
	if not exit_locked and boarding_trigger != null and boarding_trigger.overlaps_body(player):
		_complete_car()

func _input(event: InputEvent) -> void:
	# Skip works from _input so no UI control can swallow Space / Enter / Esc, and a click skips too.
	if cutscene_active:
		var key_skip: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]
		if key_skip:
			get_viewport().set_input_as_handled()
			_force_end_cutscene()

func _unhandled_input(event: InputEvent) -> void:
	if cutscene_active:
		return
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	var slash_button := MOUSE_BUTTON_RIGHT if click_scheme else MOUSE_BUTTON_LEFT
	if event is InputEventMouseButton and event.pressed and event.button_index == slash_button:
		_try_slash()

func _complete_car() -> void:
	is_exiting = true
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
	elif hub_scene_path != "" and ResourceLoader.exists(hub_scene_path):
		get_tree().change_scene_to_file(hub_scene_path)

# ---------------------------------------------------------------- Laser Light Blade (same slash as the other cars)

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
	ALBEDO = tint * 2.6;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
"""
	return sh

func _try_slash() -> void:
	if cutscene_active:
		return
	if preload("res://scripts/weapon_archetype_combat.gd").intercept(self): # archetype weapons fight their own way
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
	next_slash_time_msec = now + int(maxf(blade_attack_cooldown * Elements.attack_cooldown_mult(), 0.05) * 1000.0)
	player.call("face_camera_forward")
	var spd := maxf(blade_anim_speed, 0.05)
	if blade_anim_names.size() > 0:
		player.call("play_action_clip", StringName(blade_anim_names[combo_index % blade_anim_names.size()]), spd)
	combo_index += 1
	BladeSfx.play_slash(self)
	var facing: Vector3 = player.call("get_facing_direction")
	_spawn_arc(player.global_position + Vector3(0.0, 1.0, 0.0), facing, float(player.get("slash_direction")),
		float(player.call("get_slash_arc_roll")), Elements.slash_tint())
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
		if t.has_method("is_dormant") and bool(t.call("is_dormant")):
			continue
		var to: Vector3 = (t.call("get_hit_center") as Vector3) - origin
		if absf(to.y) > 1.8:
			continue
		var flat := Vector3(to.x, 0.0, to.z)
		var dist := flat.length()
		var rad := 0.4
		if t.get("hit_radius") != null:
			rad = maxf(float(t.get("hit_radius")), 0.4)
		if dist - rad > blade_reach:
			continue
		if dist > 0.9 + rad and flat.normalized().dot(facing) < cos_limit:
			continue
		if BladeWall.blocked(self, player, origin, t):
			continue
		Elements.blade_hit(t, blade_damage)
		hit_any = true
	if not hit_any and BladeWall.try_bounce(self, player, origin, facing, blade_reach):
		next_slash_time_msec = maxi(next_slash_time_msec, Time.get_ticks_msec() + int(BladeWall.bounce_lockout * 1000.0))
	if hit_any:
		BladeSfx.play_hit_marker(self)
		if hit_tween != null and hit_tween.is_valid():
			hit_tween.kill()
		Elements.sync_hit_marker(hit_label)
		hit_label.modulate.a = 1.0
		hit_tween = create_tween()
		hit_tween.tween_property(hit_label, "modulate:a", 0.0, 0.3).set_delay(0.1)

var _arc_quad: QuadMesh

## One shared quad for every slash arc (was a new mesh per swing).
func _arc_mesh() -> QuadMesh:
	if _arc_quad == null:
		_arc_quad = QuadMesh.new()
		_arc_quad.size = Vector2(4.4, 4.4)
	return _arc_quad

## Compiles the arc shader at room load (hidden, far below the floor) so the first swing does not stutter.
func _warm_up_arc() -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _arc_mesh()
	var mat := ShaderMaterial.new()
	mat.shader = arc_shader
	mat.set_shader_parameter("progress", 0.0)
	mi.material_override = mat
	mi.position = Vector3(0.0, -80.0, 0.0)
	mi.extra_cull_margin = 16384.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	get_tree().create_timer(0.5).timeout.connect(mi.queue_free)

## His Laser Light Blade swings draw the same arc as the player's.
func _spawn_arc_at(origin: Vector3, facing: Vector3, dir_sign: float) -> void:
	BladeSfx.play_slash(self)
	_spawn_arc(origin, facing, dir_sign, 0.0, Elements.slash_tint())

func _spawn_arc(origin: Vector3, facing: Vector3, dir_sign: float, roll: float, tint: Variant) -> void:
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.global_position = origin + facing * 0.35
	pivot.rotation.y = atan2(-facing.x, -facing.z)
	pivot.rotation.z = roll
	var mi := MeshInstance3D.new()
	var mat := ShaderMaterial.new()
	mat.shader = arc_shader
	mat.set_shader_parameter("dir", dir_sign)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("progress", 0.0)
	mi.mesh = _arc_mesh()
	mi.material_override = mat
	mi.rotation.x = -PI * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi)
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("progress", v), 0.0, 1.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(pivot.queue_free)

# ================================================================ station dressing
# Replaces the hub's bus-stop shelter (corrugated roof, neon "vines") with a lived-in sci-fi terminal: glass-and-steel
# truss canopy, ticket office with lit windows, signage, lamp posts with light pools, vending machines, benches, railings,
# floor markings, luggage / crates, snow drifts. Everything is baked into a few merged meshes (see _merge_shelter_meshes).

var _dec_rng := RandomNumberGenerator.new()
var _pool_mat: ShaderMaterial

func _build_station_shelter() -> void:
	if not dressing_enabled:
		super._build_station_shelter()
		return
	train_stop.visible = false
	canopy_assembly.visible = false
	_shelter_root = Node3D.new()
	_shelter_root.name = "StationDressing"
	add_child(_shelter_root)
	_dec_rng.seed = decor_seed
	_pool_mat = _make_pool_material()
	_build_canopy()
	_build_station_bench()
	_build_station_terminal()
	_build_station_bin()
	var plat := get_node("Platform") as StaticBody3D
	_resize_col(plat.get_node("ConsolePillarCol"), Vector3(0.75, 1.6, 0.6), Vector3(TERMINAL_POS.x, 0.8, TERMINAL_POS.z))
	_add_col(BIN_POS + Vector3(0, 0.45, 0), Vector3(0.5, 0.9, 0.5))
	if ticket_office_enabled:
		_build_ticket_office()
	_build_vending_row()
	_build_heritage_lamps()
	if railing_enabled:
		_build_east_railing()
	if floor_markings_enabled:
		_build_floor_markings()
	_build_extra_benches()
	if clutter_enabled:
		_build_clutter()
	_build_snow_drifts()
	_merge_shelter_meshes()

# ---------------------------------------------------------------- Graphics Pass (visual only)

func _apply_graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c):
		return
	# thin cold station fog + moon shafts, ACES / glow / SSAO / soft shadows, teal night grade
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	var sun := get_node_or_null("MoonLight") as DirectionalLight3D
	if we != null and we.environment != null:
		var env := we.environment
		if GKit.SDK.forward_plus() and not env.volumetric_fog_enabled:
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = gp_fog_density
			env.volumetric_fog_albedo = Color(0.62, 0.74, 0.92)
			env.volumetric_fog_length = 70.0
			env.volumetric_fog_anisotropy = 0.35
		GKit.apply_world(self, c, env, sun, {"brightness": 0.94, "contrast": 1.07, "saturation": 1.06,
			"shadow": gp_grade_shadow, "high": gp_grade_high, "fog_mul": 1.0,
			"fog_emission": Color(0.10, 0.20, 0.32), "fog_emission_energy": 0.25, "god_ray": 2.2, "glow_cap": 5.0})
		env.tonemap_exposure *= gp_exposure_trim  # ACES lifts the snow and the kiosk screens; trim back to the original brightness
	GKit.cap_shadowed_lights(c, self)
	# PBR on the station's code-built dressing, platform and train stop (textured glb albedo is kept)
	GKit.dress_meshes(self, c, self, PackedStringArray(["YouBoss", "Player", "WorldEnvironment", "OrangeMoon", "Ocean", "Snowy", "EndlessTrain"]), 60)
	# cold dust glints drifting around the player
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPGlints", "amount": 140, "extents": Vector3(9, 2.5, 9), "size": 0.05, "lifetime": 8.0,
			"color": Color(0.72, 0.88, 1.0, 0.32), "additive": true, "velocity": Vector3(0.12, -0.03, 0.04), "turbulence": 0.6, "range": 40.0})
	# the boss: PBR + rim + shadows (his own class-gear materials are mutated in place, never swapped)
	if boss != null:
		GKit.apply_enemy_look(boss, c, "npc_skin", Color(0.45, 0.85, 1.0), {"kind": "sparks", "color": Color(0.5, 0.9, 1.0), "amount": 0.6, "height": 1.2})
	# snow lumps on the platform edges (wait for the physics floor so they sit on it exactly)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var lump := GKit.blob_mesh(1337 + decor_seed, 0.12, 0.45, 0.45, 6, 9)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.86, 0.91, 0.97)
	mat.roughness = 0.9
	mat.rim_enabled = true
	mat.rim = 0.25
	var half := PLATFORM_WIDTH * 0.5
	var z0 := platform_north_z + 1.0
	var z1 := platform_south_z - 1.0
	var cx := PLATFORM_CENTER_X
	var keep_clear := func(lp: Vector3) -> bool:
		return absf(lp.z - BENCH_SEAT_POS.z) > 1.4 or absf(lp.x - cx) > 2.4
	GKit.scatter(self, c, lump, mat, Rect2(cx - half + 0.05, z0, 0.7, z1 - z0), gp_snow_lump_count / 2, 4101, 3.0, 6.0, Vector2(0.6, 1.5), keep_clear)
	GKit.scatter(self, c, lump, mat, Rect2(cx + half - 0.75, z0, 0.7, z1 - z0), gp_snow_lump_count / 2, 4102, 3.0, 6.0, Vector2(0.6, 1.5), keep_clear)

# ---------------------------------------------------------------- helpers

func _add_col(pos: Vector3, size: Vector3) -> void:
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	col.shape = bs
	col.position = pos
	get_node("Platform").add_child(col)

func _xbox(xf: Transform3D, size: Vector3, pos: Vector3, mat: Material, shadow: bool = true) -> MeshInstance3D:
	return _sbox(size, xf * pos, mat, xf.basis.get_euler(), shadow)

func _xcyl(xf: Transform3D, radius: float, height: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	return _scyl(radius, height, xf * pos, mat, (xf.basis * Basis.from_euler(rot)).get_euler(), shadow)

func _cone(r_top: float, r_bot: float, height: float, pos: Vector3, mat: Material, shadow: bool = true) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = height
	cm.radial_segments = 12
	cm.rings = 1
	cm.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.position = pos
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shelter_root.add_child(mi)
	return mi

func _text3d(text: String, pos: Vector3, rot_deg: Vector3, size: int, col: Color, pixel: float = 0.005) -> Label3D:
	var l := Label3D.new()
	l.text = text
	if project_font != null:
		l.font = project_font
	l.font_size = size
	l.pixel_size = pixel
	l.modulate = col
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.position = pos
	l.rotation_degrees = rot_deg
	_shelter_root.add_child(l)
	return l

func _glass_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.3
	m.roughness = 0.08
	return m

func _make_pool_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec3 tint : source_color = vec3(1.0, 0.75, 0.45);
uniform float strength = 0.5;
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float a = pow(clamp(1.0 - d, 0.0, 1.0), 1.8);
	ALBEDO = tint * a * strength;
	ALPHA = a;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("tint", Vector3(1.0, 1.0, 1.0))
	return m

## Soft additive pool of light on the platform floor (the OmniLight itself lights the geometry; this reads as the glow).
func _light_pool(pos: Vector3, radius: float, col: Color) -> void:
	if light_pool_strength <= 0.0:
		return
	var mat := ShaderMaterial.new()
	mat.shader = _pool_mat.shader
	mat.set_shader_parameter("tint", Color(col.r, col.g, col.b))
	mat.set_shader_parameter("strength", light_pool_strength)
	var q := QuadMesh.new()
	q.size = Vector2(radius * 2.0, radius * 2.0)
	q.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.position = Vector3(pos.x, 0.012, pos.z)
	mi.rotation.x = -PI * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shelter_root.add_child(mi)

func _omni(pos: Vector3, col: Color, energy: float, rng_m: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_m
	l.position = pos
	_shelter_root.add_child(l)

func _canopy_y(x: float) -> float:
	return canopy_height - canopy_drop * clampf((x + 1.5) / 8.6, 0.0, 1.0)

func _canopy_angle() -> float:
	return atan2(-canopy_drop, 8.6)

# ---------------------------------------------------------------- canopy

func _build_canopy() -> void:
	var steel := _mat(Color(0.20, 0.23, 0.26), 0.7, 0.42)
	var dark := _mat(Color(0.08, 0.09, 0.11), 0.65, 0.45)
	var alu := _mat(Color(0.46, 0.49, 0.53), 0.8, 0.35)
	var concrete := _mat(Color(0.40, 0.41, 0.43), 0.0, 0.92)
	var snow := _mat(Color(0.86, 0.90, 0.96), 0.0, 0.9)
	var glass := _glass_mat(Color(0.22, 0.31, 0.38, 0.50))
	var led := _glow_mat(Color(2.2, 1.95, 1.55))
	var cyan := _glow_mat(accent_cyan)
	var x0 := -1.5
	var x1 := 7.1
	var z0 := -4.1
	var z1 := 0.5
	var ang := _canopy_angle()
	var nx := 6
	var nz := 4
	var dx := (x1 - x0) / float(nx)
	var dz := (z1 - z0) / float(nz)
	var slope := 1.0 / cos(ang)
	# glass deck with alu frame ribs; a random half of the panels carry a snow blanket
	for i in nx:
		var xc := x0 + dx * (float(i) + 0.5)
		for j in nz:
			var zc := z0 + dz * (float(j) + 0.5)
			_sbox(Vector3(dx * slope - 0.07, 0.025, dz - 0.07), Vector3(xc, _canopy_y(xc), zc), glass, Vector3(0, 0, ang), false)
			if _dec_rng.randf() < 0.55:
				_sbox(Vector3(dx * slope - 0.16, 0.05, dz - 0.16), Vector3(xc, _canopy_y(xc) + 0.04, zc), snow, Vector3(0, 0, ang), false)
	for j in nz + 1:
		var rz := z0 + dz * float(j)
		_sbox(Vector3((x1 - x0) * slope, 0.07, 0.07), Vector3((x0 + x1) * 0.5, _canopy_y((x0 + x1) * 0.5) + 0.01, rz), alu, Vector3(0, 0, ang))
	for i in nx + 1:
		var rx := x0 + dx * float(i)
		_sbox(Vector3(0.07, 0.07, z1 - z0), Vector3(rx, _canopy_y(rx) + 0.01, (z0 + z1) * 0.5), alu, Vector3(0, 0, ang))
	# gutter along the sea-side eave
	_sbox(Vector3(0.14, 0.12, z1 - z0 + 0.1), Vector3(x1 + 0.02, _canopy_y(x1) - 0.06, (z0 + z1) * 0.5), dark)
	# main trusses over the two column rows, I-beams along the other edges
	for tz in [-3.6, -1.0]:
		_build_truss(x0 + 0.2, x1 - 0.2, tz, steel, dark)
	for ez in [z0 + 0.05, z1 - 0.05]:
		for i in nx:
			var xc2 := x0 + dx * (float(i) + 0.5)
			_sbox(Vector3(dx * slope, 0.12, 0.09), Vector3(xc2, _canopy_y(xc2) - 0.12, ez), steel, Vector3(0, 0, ang))
			_sbox(Vector3(dx * slope, 0.025, 0.2), Vector3(xc2, _canopy_y(xc2) - 0.19, ez), steel, Vector3(0, 0, ang))
	# cross beams at the column lines
	for cx in SHELTER_COL_X:
		_sbox(Vector3(0.14, 0.22, z1 - z0), Vector3(cx, _canopy_y(cx) - 0.2, (z0 + z1) * 0.5), steel)
	# lighting under the canopy: two warm LED panels + a cyan accent line along the fascia
	for lz in [-2.3, -0.1]:
		for i in 4:
			var lx := lerpf(0.0, 5.8, float(i) / 3.0)
			_sbox(Vector3(1.5, 0.03, 0.16), Vector3(lx, _canopy_y(lx) - 0.27, lz), led, Vector3(0, 0, ang), false)
			_sbox(Vector3(1.58, 0.05, 0.22), Vector3(lx, _canopy_y(lx) - 0.245, lz), dark, Vector3(0, 0, ang))
	_sbox(Vector3(7.6, 0.025, 0.03), Vector3(2.8, _canopy_y(2.8) - 0.06, z1 + 0.05), cyan, Vector3(0, 0, ang), false)
	# pendant lamps (bell shades on thin cables) with real lights
	var n := maxi(pendant_lamp_count, 0)
	for i in n:
		var px := lerpf(0.4, 5.6, (float(i) + 0.5) / float(maxi(n, 1)))
		var pz := -2.3 if i % 2 == 0 else -0.6
		var top := _canopy_y(px) - 0.22
		var bot := 2.75
		_rod(Vector3(px, top, pz), Vector3(px, bot + 0.2, pz), 0.008, dark, false)
		_cone(0.06, 0.26, 0.2, Vector3(px, bot + 0.1, pz), dark)
		_scyl(0.1, 0.05, Vector3(px, bot - 0.005, pz), _glow_mat(Color(warm_light_color.r * 2.2, warm_light_color.g * 2.2, warm_light_color.b * 2.2)), Vector3.ZERO, false)
		_omni(Vector3(px, bot - 0.15, pz), warm_light_color, pendant_light_energy, 6.5)
		_light_pool(Vector3(px, 0.0, pz), 2.4, warm_light_color)
	_omni(Vector3(2.8, _canopy_y(2.8) - 0.5, 0.3), cool_light_color, 0.8, 7.0)
	# columns: square tube, base plate on a concrete footing, gusset brackets, conduit, snow on the footing
	for cx in SHELTER_COL_X:
		for cz in SHELTER_COL_Z:
			var top: float = _canopy_y(cx) - 0.22
			_sbox(Vector3(0.2, top, 0.2), Vector3(cx, top * 0.5, cz), steel)
			_sbox(Vector3(0.05, top - 0.5, 0.26), Vector3(cx, top * 0.5 + 0.2, cz), dark) # fluted centre rib
			_sbox(Vector3(0.50, 0.38, 0.50), Vector3(cx, 0.19, cz), concrete)
			_sbox(Vector3(0.52, 0.05, 0.52), Vector3(cx, 0.4, cz), snow, Vector3.ZERO, false)
			_sbox(Vector3(0.34, 0.04, 0.34), Vector3(cx, 0.42, cz), dark)
			for b in [-0.14, 0.14]:
				_sbox(Vector3(0.04, 0.38, 0.04), Vector3(cx + b, 0.62, cz + b), dark)
			for sgn in [-1.0, 1.0]:
				_rod(Vector3(cx + 0.1 * sgn, top - 0.05, cz), Vector3(cx + 0.7 * sgn, top + 0.08 - 0.1 - absf(sgn) * 0.0, cz), 0.025, steel)
				_rod(Vector3(cx + 0.1 * sgn, top - 0.7, cz), Vector3(cx + 0.55 * sgn, top - 0.1, cz), 0.02, dark)
			var col := CollisionShape3D.new()
			var cs := BoxShape3D.new()
			cs.size = Vector3(0.5, 3.6, 0.5)
			col.shape = cs
			col.position = Vector3(cx, 1.8, cz)
			get_node("Platform").add_child(col)
	# conduit + junction box + fire extinguisher on the train-side column
	_rod(Vector3(-0.1, 0.4, -3.45), Vector3(-0.1, _canopy_y(-0.2) - 0.25, -3.45), 0.02, dark)
	_sbox(Vector3(0.3, 0.4, 0.12), Vector3(-0.2, 1.5, -3.46), _mat(Color(0.30, 0.33, 0.35), 0.4, 0.55))
	_sbox(Vector3(0.13, 0.35, 0.13), Vector3(-0.2, 1.15, -0.86), _mat(Color(0.55, 0.06, 0.06), 0.3, 0.45))
	_sbox(Vector3(0.07, 0.07, 0.07), Vector3(-0.2, 1.38, -0.86), dark)
	_build_canopy_signs()

func _build_truss(xa: float, xb: float, z: float, steel: Material, dark: Material) -> void:
	var bays := int(round((xb - xa) / 0.85))
	var step := (xb - xa) / float(bays)
	var drop := 0.55
	for i in bays:
		var p0 := xa + step * float(i)
		var p1 := p0 + step
		var t0 := Vector3(p0, _canopy_y(p0) - 0.12, z)
		var t1 := Vector3(p1, _canopy_y(p1) - 0.12, z)
		var b0 := Vector3(p0, _canopy_y(p0) - 0.12 - drop, z)
		var b1 := Vector3(p1, _canopy_y(p1) - 0.12 - drop, z)
		_rod(t0, t1, 0.028, steel)
		_rod(b0, b1, 0.028, steel)
		_rod(t0, b0, 0.016, dark, false)
		if i % 2 == 0:
			_rod(b0, t1, 0.016, dark, false)
		else:
			_rod(t0, b1, 0.016, dark, false)
	var te := Vector3(xb, _canopy_y(xb) - 0.12, z)
	_rod(te, te - Vector3(0, drop, 0), 0.016, dark, false)

func _build_canopy_signs() -> void:
	var dark := _mat(Color(0.06, 0.07, 0.09), 0.5, 0.5)
	var alu := _mat(Color(0.46, 0.49, 0.53), 0.8, 0.35)
	var cyan := _glow_mat(accent_cyan)
	var cx := 2.8
	var cy := _canopy_y(cx) - 0.62
	var fz := 0.55
	# fascia light box facing the platform (the player walks up to it)
	_sbox(Vector3(5.0, 0.78, 0.12), Vector3(cx, cy, fz), dark)
	for ty in [-0.4, 0.4]:
		_sbox(Vector3(5.06, 0.03, 0.14), Vector3(cx, cy + ty, fz), cyan, Vector3.ZERO, false)
	for sx in [-2.5, 2.5]:
		_sbox(Vector3(0.03, 0.82, 0.14), Vector3(cx + sx, cy, fz), cyan, Vector3.ZERO, false)
	_text3d(station_name_text, Vector3(cx, cy + 0.12, fz + 0.065), Vector3.ZERO, 120, Color(0.88, 1.0, 1.0), 0.0062)
	_text3d(station_sub_text, Vector3(cx, cy - 0.2, fz + 0.065), Vector3.ZERO, 58, Color(1.0, 0.72, 0.42), 0.0056)
	for hx in [cx - 2.0, cx + 2.0]:
		_rod(Vector3(hx, cy + 0.4, fz), Vector3(hx, _canopy_y(hx) - 0.1, fz), 0.012, dark, false)
	# blade sign on the east column: platform number, readable from both directions
	var bx := 6.2
	var by := 3.05
	_sbox(Vector3(0.1, 0.62, 1.0), Vector3(bx, by, 0.2), dark)
	_sbox(Vector3(0.12, 0.03, 1.04), Vector3(bx, by + 0.32, 0.2), cyan, Vector3.ZERO, false)
	_sbox(Vector3(0.12, 0.03, 1.04), Vector3(bx, by - 0.32, 0.2), cyan, Vector3.ZERO, false)
	_text3d("9", Vector3(bx - 0.06, by, 0.55), Vector3(0, -90, 0), 150, Color(1.0, 0.78, 0.45), 0.0055)
	_text3d("SEA LINE", Vector3(bx - 0.06, by - 0.02, 0.0), Vector3(0, -90, 0), 54, Color(0.88, 1.0, 1.0), 0.005)
	_text3d("9", Vector3(bx + 0.06, by, 0.55), Vector3(0, 90, 0), 150, Color(1.0, 0.78, 0.45), 0.0055)
	_text3d("SEA LINE", Vector3(bx + 0.06, by - 0.02, 0.0), Vector3(0, 90, 0), 54, Color(0.88, 1.0, 1.0), 0.005)
	_rod(Vector3(bx, by + 0.32, 0.2), Vector3(bx, _canopy_y(bx) - 0.2, 0.2), 0.015, alu, false)

# ---------------------------------------------------------------- ticket office (north end of the platform)

func _build_ticket_office() -> void:
	var wall := _mat(Color(0.18, 0.22, 0.25), 0.35, 0.6)
	var panel := _mat(Color(0.23, 0.28, 0.31), 0.4, 0.55)
	var dark := _mat(Color(0.06, 0.07, 0.09), 0.5, 0.5)
	var alu := _mat(Color(0.46, 0.49, 0.53), 0.8, 0.35)
	var snow := _mat(Color(0.86, 0.90, 0.96), 0.0, 0.9)
	var concrete := _mat(Color(0.37, 0.38, 0.40), 0.0, 0.92)
	var warm := _glow_mat(Color(warm_light_color.r * 1.7, warm_light_color.g * 1.7, warm_light_color.b * 1.7))
	var cyan := _glow_mat(accent_cyan)
	var x0 := -0.9
	var x1 := 6.9
	var zf := -4.45 # front wall (faces the platform)
	var zb := -5.85
	var h := 3.3
	var w := x1 - x0
	var cx := (x0 + x1) * 0.5
	var cz := (zf + zb) * 0.5
	_sbox(Vector3(w, h, zf - zb), Vector3(cx, h * 0.5, cz), wall)
	_add_col(Vector3(cx, h * 0.5, cz), Vector3(w, h, zf - zb))
	_sbox(Vector3(w + 0.1, 0.5, zf - zb + 0.1), Vector3(cx, 0.25, cz), concrete) # plinth
	# vertical panel seams and a roof parapet capped with snow
	for i in 13:
		_sbox(Vector3(0.04, h - 0.6, 0.03), Vector3(x0 + 0.3 + float(i) * (w - 0.6) / 12.0, 1.95, zf + 0.012), panel)
	_sbox(Vector3(w + 0.16, 0.22, zf - zb + 0.16), Vector3(cx, h + 0.11, cz), alu)
	_sbox(Vector3(w + 0.1, 0.1, zf - zb + 0.1), Vector3(cx, h + 0.27, cz), snow, Vector3.ZERO, false)
	_sbox(Vector3(1.2, 0.5, 0.9), Vector3(1.4, h + 0.55, cz), _mat(Color(0.28, 0.30, 0.32), 0.5, 0.5)) # roof HVAC
	_sbox(Vector3(1.24, 0.06, 0.94), Vector3(1.4, h + 0.82, cz), snow, Vector3.ZERO, false)
	_scyl(0.18, 0.5, Vector3(5.4, h + 0.55, cz), _mat(Color(0.30, 0.32, 0.34), 0.5, 0.5))
	# two lit windows with blinds at the ends, a door, and dressing above the vending machines
	for wx in [-0.1, 6.3]:
		_sbox(Vector3(1.26, 1.06, 0.08), Vector3(wx, 1.95, zf + 0.04), alu)
		_sbox(Vector3(1.1, 0.9, 0.09), Vector3(wx, 1.95, zf + 0.045), warm, Vector3.ZERO, false)
		for k in 9:
			_sbox(Vector3(1.1, 0.025, 0.02), Vector3(wx, 2.37 - float(k) * 0.1, zf + 0.1), dark, Vector3.ZERO, false)
		_sbox(Vector3(0.03, 0.9, 0.025), Vector3(wx, 1.95, zf + 0.1), alu)
		_sbox(Vector3(1.4, 0.06, 0.2), Vector3(wx, 1.38, zf + 0.1), concrete)
		_omni(Vector3(wx, 1.9, zf + 1.3), warm_light_color, 0.6, 4.2)
		_light_pool(Vector3(wx, 0.0, zf + 1.4), 1.9, warm_light_color)
	var dx := 2.6
	_sbox(Vector3(1.1, 2.3, 0.1), Vector3(dx, 1.35, zf + 0.04), dark)
	_sbox(Vector3(0.9, 2.1, 0.11), Vector3(dx, 1.3, zf + 0.05), panel)
	_sbox(Vector3(0.5, 0.7, 0.115), Vector3(dx, 1.75, zf + 0.055), warm, Vector3.ZERO, false)
	_sbox(Vector3(0.04, 0.4, 0.05), Vector3(dx + 0.34, 1.1, zf + 0.12), alu)
	_text3d("TICKETS / STAFF", Vector3(dx, 3.0, zf + 0.12), Vector3.ZERO, 44, Color(0.88, 1.0, 1.0), 0.0045)
	_sbox(Vector3(1.4, 0.04, 0.8), Vector3(dx, 0.52, zf + 0.4), concrete) # step
	# slatted awning over the door with a lit cyan edge
	_sbox(Vector3(1.9, 0.05, 0.6), Vector3(dx, 2.75, zf + 0.3), alu, Vector3(0.12, 0, 0))
	for i in 6:
		_sbox(Vector3(1.9, 0.02, 0.04), Vector3(dx, 2.72, zf + 0.08 + float(i) * 0.09), dark, Vector3(0.12, 0, 0), false)
	_sbox(Vector3(1.9, 0.02, 0.05), Vector3(dx, 2.71, zf + 0.6), cyan, Vector3(0.12, 0, 0), false)
	# timetable board above the left vending machine
	_sbox(Vector3(1.3, 1.0, 0.05), Vector3(1.0, 2.55, zf + 0.03), dark)
	_sbox(Vector3(1.2, 0.9, 0.055), Vector3(1.0, 2.55, zf + 0.035), _mat(Color(0.05, 0.12, 0.16), 0.2, 0.4))
	_text3d("DEPARTURES", Vector3(1.0, 2.9, zf + 0.065), Vector3.ZERO, 40, Color(1.0, 0.76, 0.42), 0.0042)
	var rows := ["00:00  CAR 1   ON TIME", "00:07  CAR 2   ON TIME", "00:14  CAR 3   DELAYED", "00:21  BOSS    BOARDING"]
	for i in rows.size():
		_text3d(rows[i], Vector3(1.0, 2.72 - float(i) * 0.17, zf + 0.065), Vector3.ZERO, 26, Color(0.7, 1.0, 1.0), 0.0040)
	# wall clock
	_scyl(0.3, 0.05, Vector3(3.9, 2.7, zf + 0.04), alu, Vector3(PI * 0.5, 0, 0))
	_scyl(0.26, 0.055, Vector3(3.9, 2.7, zf + 0.045), _mat(Color(0.9, 0.92, 0.94), 0.0, 0.5), Vector3(PI * 0.5, 0, 0), false)
	_sbox(Vector3(0.02, 0.2, 0.01), Vector3(3.9, 2.79, zf + 0.085), dark, Vector3.ZERO, false)
	_sbox(Vector3(0.14, 0.02, 0.01), Vector3(3.96, 2.7, zf + 0.085), dark, Vector3.ZERO, false)
	# route map frame above the right vending machine
	_sbox(Vector3(1.0, 0.7, 0.05), Vector3(4.95, 2.6, zf + 0.03), dark)
	_sbox(Vector3(0.9, 0.6, 0.055), Vector3(4.95, 2.6, zf + 0.035), _mat(Color(0.12, 0.17, 0.2), 0.1, 0.5))
	_rod(Vector3(4.6, 2.5, zf + 0.07), Vector3(4.85, 2.7, zf + 0.07), 0.008, _glow_mat(Color(0.3, 1.8, 1.9)), false)
	_rod(Vector3(4.85, 2.7, zf + 0.07), Vector3(5.1, 2.55, zf + 0.07), 0.008, _glow_mat(Color(1.9, 0.5, 0.4)), false)
	_rod(Vector3(5.1, 2.55, zf + 0.07), Vector3(5.3, 2.75, zf + 0.07), 0.008, _glow_mat(Color(0.3, 1.8, 1.9)), false)
	# office side lamp
	_sbox(Vector3(0.28, 0.1, 0.12), Vector3(6.4, 2.6, zf + 0.08), dark)
	_sbox(Vector3(0.24, 0.03, 0.1), Vector3(6.4, 2.54, zf + 0.09), warm, Vector3.ZERO, false)
	_light_pool(Vector3(dx, 0.0, zf + 1.3), 2.6, warm_light_color)
	# drain pipes down the corners
	for px in [x0 + 0.1, x1 - 0.1]:
		_scyl(0.045, h, Vector3(px, h * 0.5, zf + 0.06), dark)

# ---------------------------------------------------------------- vending machines

func _build_vending_row() -> void:
	var xs := [4.95, 3.95, 1.0]
	var cols := [Color(0.10, 0.28, 0.55), Color(0.46, 0.09, 0.10), Color(0.12, 0.38, 0.26)]
	var labels := ["COLD DRINKS", "HOT NOODLES", "TICKETS"]
	for i in clampi(vending_machine_count, 0, 3):
		_build_vending(Vector3(xs[i], 0.0, -4.07), PI, cols[i], labels[i])

## Vending machine; `yaw` turns it (PI = front toward +z, the platform).
func _build_vending(p: Vector3, yaw: float, body_col: Color, title: String) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw - PI), p)
	var body := _mat(body_col, 0.45, 0.4)
	var trim := _mat(body_col * 0.4, 0.5, 0.45)
	var dark := _mat(Color(0.04, 0.04, 0.05), 0.3, 0.5)
	var chrome := _mat(Color(0.6, 0.6, 0.62), 0.9, 0.3)
	var w := 0.95
	var h := 1.9
	var d := 0.78
	var front := d * 0.5
	_xbox(xf, Vector3(w, h, d), Vector3(0, h * 0.5 + 0.05, 0), body)
	_xbox(xf, Vector3(w + 0.04, 0.08, d + 0.04), Vector3(0, 0.04, 0), trim)
	_xbox(xf, Vector3(w + 0.03, 0.06, d + 0.03), Vector3(0, h + 0.08, 0), _mat(Color(0.86, 0.9, 0.96), 0.0, 0.9), false)
	_xbox(xf, Vector3(0.64, 1.1, 0.03), Vector3(-0.12, 1.28, front - 0.005), trim)
	# lit drink window (the hub's can-grid shader look), header light box and control strip
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded;
float h11(float n) { return fract(sin(n * 127.1) * 43758.5453); }
void fragment() {
	vec2 g = vec2(UV.x * 6.0, UV.y * 5.0);
	vec2 cell = floor(g);
	vec2 f = fract(g);
	float id = cell.x + cell.y * 17.0;
	vec3 can_col = vec3(0.5 + 0.5 * cos(6.2831 * (h11(id) + vec3(0.0, 0.33, 0.67))));
	float can = step(0.22, f.x) * step(f.x, 0.78) * step(0.12, f.y) * step(f.y, 0.86);
	float shelf = smoothstep(0.92, 0.97, f.y);
	vec3 col = mix(vec3(0.44, 0.5, 0.55), can_col * 0.9 + 0.1, can);
	col = mix(col, vec3(0.25, 0.28, 0.3), shelf);
	ALBEDO = col * 1.5;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	var q := QuadMesh.new()
	q.size = Vector2(0.58, 1.04)
	q.material = sm
	var win := MeshInstance3D.new()
	win.mesh = q
	win.transform = Transform3D(xf.basis, xf * Vector3(-0.12, 1.28, front + 0.012))
	win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shelter_root.add_child(win)
	_xbox(xf, Vector3(0.84, 0.2, 0.05), Vector3(0, h - 0.12, front + 0.0), _glow_mat(Color(1.7, 1.7, 1.8)), false)
	var l := _text3d(title, xf * Vector3(0, h - 0.12, front + 0.03), Vector3.ZERO, 40, Color(0.1, 0.1, 0.14), 0.0034)
	l.rotation = xf.basis.get_euler()
	_xbox(xf, Vector3(0.22, 1.05, 0.03), Vector3(0.33, 1.28, front + 0.004), dark)
	_xbox(xf, Vector3(0.14, 0.08, 0.01), Vector3(0.33, 1.65, front + 0.022), _glow_mat(Color(0.3, 1.7, 1.3)), false)
	for i in 4:
		_xbox(xf, Vector3(0.06, 0.035, 0.015), Vector3(0.33, 1.48 - float(i) * 0.09, front + 0.022), _glow_mat(Color(1.7, 0.9, 0.3)), false)
	_xbox(xf, Vector3(0.05, 0.12, 0.02), Vector3(0.33, 0.98, front + 0.022), chrome)
	_xbox(xf, Vector3(0.58, 0.22, 0.04), Vector3(-0.12, 0.42, front + 0.005), dark)
	# graffiti-ish sticker slabs and a vent grille at the back
	_xbox(xf, Vector3(0.2, 0.14, 0.01), Vector3(0.34, 0.7, front + 0.006), _mat(Color(0.9, 0.7, 0.15), 0.0, 0.6))
	_xbox(xf, Vector3(w - 0.2, h - 0.6, 0.02), Vector3(0, h * 0.5 + 0.1, -front - 0.005), trim)
	_add_col(xf * Vector3(0, 1.0, 0), Vector3(1.0, 2.0, 0.84) if absf(sin(yaw)) < 0.5 else Vector3(0.84, 2.0, 1.0))
	_omni(xf * Vector3(-0.1, 1.3, front + 0.55), cool_light_color, 0.55, 2.8)
	_light_pool(xf * Vector3(-0.1, 0.0, front + 0.8), 1.3, cool_light_color)

# ---------------------------------------------------------------- lamp posts, railing, benches

func _build_heritage_lamps() -> void:
	var gap := maxf(heritage_lamp_spacing, 4.0)
	var z := 2.4
	var side := 1
	while z < platform_south_z - 2.0:
		_build_lamp_post(Vector3(6.95 if side > 0 else -1.45, 0.0, z), -1.0 if side > 0 else 1.0)
		z += gap
		side = -side

## Ornamental lamp post with a lantern, a real warm light and a glowing pool on the floor. `arm` is +1 / -1 along x.
func _build_lamp_post(p: Vector3, arm: float) -> void:
	var iron := _mat(Color(0.07, 0.09, 0.10), 0.7, 0.4)
	var brass := _mat(Color(0.55, 0.40, 0.18), 0.85, 0.35)
	var concrete := _mat(Color(0.38, 0.39, 0.41), 0.0, 0.92)
	var snow := _mat(Color(0.86, 0.90, 0.96), 0.0, 0.9)
	var lantern := _glow_mat(Color(warm_light_color.r * 2.3, warm_light_color.g * 2.3, warm_light_color.b * 2.3))
	_sbox(Vector3(0.4, 0.34, 0.4), p + Vector3(0, 0.17, 0), concrete)
	_sbox(Vector3(0.36, 0.04, 0.36), p + Vector3(0, 0.36, 0), snow, Vector3.ZERO, false)
	_cone(0.09, 0.15, 0.5, p + Vector3(0, 0.62, 0), iron)
	_scyl(0.05, 3.2, p + Vector3(0, 2.05, 0), iron)
	for hy in [1.2, 2.2, 3.55]:
		_scyl(0.075, 0.06, p + Vector3(0, hy, 0), brass)
	_rod(p + Vector3(0, 3.55, 0), p + Vector3(arm * 0.55, 3.8, 0), 0.03, iron)
	_rod(p + Vector3(arm * 0.55, 3.8, 0), p + Vector3(arm * 0.7, 3.7, 0), 0.025, iron)
	_cone(0.04, 0.22, 0.14, p + Vector3(arm * 0.7, 3.62, 0), iron)
	_scyl(0.13, 0.26, p + Vector3(arm * 0.7, 3.42, 0), lantern, Vector3.ZERO, false)
	_cone(0.17, 0.17, 0.04, p + Vector3(arm * 0.7, 3.27, 0), brass)
	_sbox(Vector3(0.22, 0.08, 0.02), p + Vector3(0, 1.7, arm * 0.0 + 0.06), _mat(Color(0.05, 0.15, 0.2), 0.3, 0.4)) # number plate
	_omni(p + Vector3(arm * 0.7, 3.3, 0), warm_light_color, heritage_lamp_light_energy, 8.5)
	_light_pool(p + Vector3(arm * 1.2, 0.0, 0.0), 3.0, warm_light_color)
	_add_col(p + Vector3(0, 1.0, 0), Vector3(0.4, 2.0, 0.4))

func _build_east_railing() -> void:
	var steel := _mat(Color(0.14, 0.16, 0.19), 0.75, 0.38)
	var snow := _mat(Color(0.86, 0.90, 0.96), 0.0, 0.9)
	var x := 7.18
	var z := SHELTER_Z1 + 0.6
	var end_z := platform_south_z - 0.4
	var posts := int(floor((end_z - z) / 1.8)) + 1
	for i in posts:
		var pz := z + float(i) * 1.8
		_sbox(Vector3(0.07, 1.08, 0.07), Vector3(x, 0.54, pz), steel)
		_sbox(Vector3(0.14, 0.03, 0.14), Vector3(x, 0.015, pz), steel)
		if i < posts - 1:
			for ry in [1.04, 0.74, 0.44]:
				_sbox(Vector3(0.04, 0.04, 1.8), Vector3(x, ry, pz + 0.9), steel)
			_sbox(Vector3(0.06, 0.035, 1.5 + _dec_rng.randf() * 0.25), Vector3(x, 1.075, pz + 0.9 + _dec_rng.randf_range(-0.1, 0.1)), snow, Vector3.ZERO, false)
		_sbox(Vector3(0.09, 0.03, 0.09), Vector3(x, 1.095, pz), snow, Vector3.ZERO, false)

func _bench_gap() -> float:
	return maxf((platform_south_z - 5.0 - 6.0) / float(maxi(extra_bench_count, 1)), 5.0)

func _build_extra_benches() -> void:
	var gap := _bench_gap()
	for n in extra_bench_count:
		var z := 6.0 + gap * float(n)
		if z > platform_south_z - 2.5:
			break
		_build_bench(Vector3(6.55, 0.0, z), -PI * 0.5)

## Station bench (slatted, cast-iron frame) facing the direction `yaw` turns the +z front toward.
func _build_bench(p: Vector3, yaw: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), p)
	var wood := _mat(Color(0.30, 0.20, 0.13), 0.0, 0.7)
	var wood2 := _mat(Color(0.24, 0.16, 0.10), 0.0, 0.75)
	var cast := _mat(Color(0.08, 0.09, 0.10), 0.65, 0.45)
	var snow := _mat(Color(0.86, 0.90, 0.96), 0.0, 0.9)
	var l := 1.9
	for i in 5:
		_xbox(xf, Vector3(l, 0.035, 0.1), Vector3(0, 0.45, 0.18 - float(i) * 0.12), wood if i % 2 == 0 else wood2)
	for i in 3:
		_xbox(xf, Vector3(l, 0.1, 0.03), Vector3(0, 0.66 + float(i) * 0.14, -0.34 - float(i) * 0.03), wood if i % 2 == 0 else wood2)
	for ex in [-l * 0.5 + 0.1, l * 0.5 - 0.1]:
		_xbox(xf, Vector3(0.05, 0.45, 0.05), Vector3(ex, 0.225, 0.2), cast)
		_rod(xf * Vector3(ex, 0.0, -0.28), xf * Vector3(ex, 1.0, -0.4), 0.025, cast)
		_xbox(xf, Vector3(0.05, 0.05, 0.6), Vector3(ex, 0.62, -0.05), cast)
	_xbox(xf, Vector3(l - 0.3, 0.03, 0.12), Vector3(0.0, 1.07, -0.42), snow, false)
	_add_col(xf * Vector3(0, 0.45, -0.05), Vector3(0.9, 0.9, l) if absf(sin(yaw)) > 0.5 else Vector3(l, 0.9, 0.9))

# ---------------------------------------------------------------- floor

func _build_floor_markings() -> void:
	var yellow := _mat(Color(0.82, 0.62, 0.10), 0.0, 0.8)
	var white := _mat(Color(0.85, 0.87, 0.9), 0.0, 0.85)
	var seam := _mat(Color(0.07, 0.08, 0.09), 0.0, 0.95)
	var cyan := _glow_mat(accent_cyan)
	var n := platform_north_z + 0.1
	var s := platform_south_z - 0.1
	var plat_len := s - n
	var cz := (n + s) * 0.5
	# tactile warning strip with raised dots, safety line and cyan edge lights along the train side
	_sbox(Vector3(0.34, 0.008, plat_len), Vector3(-1.62, 0.004, cz), yellow, Vector3.ZERO, false)
	var z := n + 0.12
	while z < s:
		for dx in [-1.72, -1.52]:
			_sbox(Vector3(0.05, 0.016, 0.05), Vector3(dx, 0.008, z), yellow, Vector3.ZERO, false)
		z += 0.22
	_sbox(Vector3(0.04, 0.008, plat_len), Vector3(-1.33, 0.004, cz), white, Vector3.ZERO, false)
	z = n + 1.0
	while z < s:
		_sbox(Vector3(0.1, 0.012, 0.5), Vector3(-1.84, 0.006, z), cyan, Vector3.ZERO, false)
		z += 2.4
	# expansion joints across the platform, worn painted bays
	z = n + 1.2
	while z < s:
		_sbox(Vector3(PLATFORM_WIDTH - 0.5, 0.006, 0.035), Vector3(PLATFORM_CENTER_X, 0.003, z), seam, Vector3.ZERO, false)
		z += 2.4
	# boarding zone around the train door: hazard stripes and the zone outline
	var door := _door_z()
	for i in 10:
		_sbox(Vector3(0.1, 0.01, 0.46), Vector3(-1.05 + float(i) * 0.0, 0.005, door - 1.6 + float(i) * 0.36), yellow if i % 2 == 0 else seam, Vector3(0, 0.6, 0), false)
	_sbox(Vector3(1.6, 0.01, 0.05), Vector3(-0.9, 0.005, door - 1.0), cyan, Vector3.ZERO, false)
	_sbox(Vector3(1.6, 0.01, 0.05), Vector3(-0.9, 0.005, door + 1.0), cyan, Vector3.ZERO, false)
	# painted text on the floor
	for tz in [door - 3.5, door + 3.5]:
		if tz > n + 1.0 and tz < s - 1.0:
			_text3d("MIND THE GAP", Vector3(-1.0, 0.014, tz), Vector3(-90, 90, 0), 70, Color(0.9, 0.7, 0.2, 0.9), 0.0056)
	_text3d("PLATFORM 9", Vector3(4.2, 0.014, platform_south_z - 5.5), Vector3(-90, 0, 0), 120, Color(0.85, 0.87, 0.9, 0.75), 0.008)

# ---------------------------------------------------------------- clutter and snow

func _build_clutter() -> void:
	var case_a := _mat(Color(0.32, 0.12, 0.10), 0.2, 0.6)
	var case_b := _mat(Color(0.10, 0.20, 0.30), 0.2, 0.6)
	var case_c := _mat(Color(0.30, 0.26, 0.14), 0.1, 0.7)
	var strap := _mat(Color(0.05, 0.05, 0.06), 0.2, 0.6)
	var crate := _mat(Color(0.28, 0.20, 0.12), 0.0, 0.8)
	var crate_band := _mat(Color(0.12, 0.13, 0.14), 0.6, 0.5)
	var metal := _mat(Color(0.22, 0.25, 0.27), 0.6, 0.5)
	var rust := _mat(Color(0.30, 0.14, 0.07), 0.5, 0.7)
	var snow := _mat(Color(0.86, 0.90, 0.96), 0.0, 0.9)
	var wheel := _mat(Color(0.04, 0.04, 0.05), 0.2, 0.8)
	# luggage cart by the office, loaded with suitcases
	var cart := Vector3(-1.1, 0.0, -3.9)
	_sbox(Vector3(0.9, 0.05, 1.5), cart + Vector3(0, 0.32, 0), metal)
	for sx in [-0.4, 0.4]:
		_sbox(Vector3(0.04, 0.9, 0.04), cart + Vector3(sx, 0.75, 0.7), metal)
		_scyl(0.1, 0.06, cart + Vector3(sx, 0.1, 0.6), wheel, Vector3(0, 0, PI * 0.5))
		_scyl(0.1, 0.06, cart + Vector3(sx, 0.1, -0.6), wheel, Vector3(0, 0, PI * 0.5))
	_rod(cart + Vector3(-0.4, 1.2, 0.7), cart + Vector3(0.4, 1.2, 0.7), 0.02, metal)
	_sbox(Vector3(0.7, 0.45, 0.28), cart + Vector3(0, 0.58, 0.2), case_a)
	_sbox(Vector3(0.72, 0.04, 0.3), cart + Vector3(0, 0.58, 0.2), strap)
	_sbox(Vector3(0.6, 0.36, 0.26), cart + Vector3(0.02, 0.99, 0.2), case_b, Vector3(0, 0.15, 0))
	_sbox(Vector3(0.5, 0.3, 0.3), cart + Vector3(-0.1, 0.55, -0.35), case_c, Vector3(0, -0.2, 0))
	_add_col(cart + Vector3(0, 0.6, 0), Vector3(1.0, 1.2, 1.6))
	# cargo crates and barrels, stacked in the south half along the east edge
	var z := 6.0 + _bench_gap() * 0.5 - 0.6 # between two benches
	while z < platform_south_z - 3.0:
		var p := Vector3(6.55, 0.0, z)
		_sbox(Vector3(0.9, 0.7, 0.9), p + Vector3(0, 0.35, 0), crate, Vector3(0, _dec_rng.randf_range(-0.2, 0.2), 0))
		for bz in [-0.3, 0.3]:
			_sbox(Vector3(0.94, 0.06, 0.06), p + Vector3(0, 0.35, bz), crate_band)
		_sbox(Vector3(0.7, 0.5, 0.7), p + Vector3(0.05, 0.95, 0.0), crate, Vector3(0, 0.35, 0))
		_sbox(Vector3(0.74, 0.04, 0.74), p + Vector3(0.05, 1.21, 0.0), snow, Vector3(0, 0.35, 0), false)
		_scyl(0.28, 0.85, p + Vector3(0.1, 0.42, 1.0), rust)
		_scyl(0.3, 0.05, p + Vector3(0.1, 0.86, 1.0), snow, Vector3.ZERO, false)
		_scyl(0.28, 0.85, p + Vector3(-0.3, 0.42, 1.45), metal)
		_add_col(p + Vector3(0, 0.6, 0.6), Vector3(1.0, 1.2, 2.4))
		z += _bench_gap() * 2.0
	# newspaper stand + sandbags + a lit info totem down the platform
	var np := Vector3(-1.2, 0.0, 6.5)
	_sbox(Vector3(0.5, 0.95, 0.45), np + Vector3(0, 0.475, 0), _mat(Color(0.10, 0.28, 0.42), 0.4, 0.5))
	_sbox(Vector3(0.44, 0.42, 0.02), np + Vector3(0.0, 0.62, 0.23), _glow_mat(Color(1.2, 1.3, 1.4)), Vector3.ZERO, false)
	_sbox(Vector3(0.54, 0.03, 0.5), np + Vector3(0, 0.97, 0), snow, Vector3.ZERO, false)
	_add_col(np + Vector3(0, 0.5, 0), Vector3(0.55, 1.0, 0.5))
	_build_info_totem(Vector3(6.1, 0.0, platform_south_z - 3.0))

func _build_info_totem(p: Vector3) -> void:
	var dark := _mat(Color(0.06, 0.07, 0.09), 0.55, 0.45)
	var alu := _mat(Color(0.46, 0.49, 0.53), 0.8, 0.35)
	var cyan := _glow_mat(accent_cyan)
	_sbox(Vector3(0.9, 2.1, 0.14), p + Vector3(0, 1.05, 0), dark)
	_sbox(Vector3(0.96, 0.04, 0.16), p + Vector3(0, 2.12, 0), cyan, Vector3.ZERO, false)
	_sbox(Vector3(0.78, 1.5, 0.02), p + Vector3(0, 1.15, 0.075), _mat(Color(0.04, 0.14, 0.18), 0.2, 0.3))
	_text3d("EXIT TO CAR 1000", Vector3(p.x, p.y + 1.7, p.z + 0.09), Vector3.ZERO, 34, Color(0.88, 1.0, 1.0), 0.0042)
	_text3d("NO RETURN AFTER\nBOARDING", Vector3(p.x, p.y + 1.35, p.z + 0.09), Vector3.ZERO, 28, Color(1.0, 0.72, 0.42), 0.0042)
	_text3d("THE TRAIN DOES\nNOT STOP", Vector3(p.x, p.y + 0.95, p.z + 0.09), Vector3.ZERO, 28, Color(0.7, 1.0, 1.0), 0.0042)
	_sbox(Vector3(1.0, 0.2, 0.3), p + Vector3(0, 0.1, 0), alu)
	_add_col(p + Vector3(0, 1.0, 0), Vector3(1.0, 2.0, 0.3))
	_omni(p + Vector3(0, 1.4, 0.8), cool_light_color, 0.5, 3.5)
	_light_pool(p + Vector3(0, 0, 1.0), 1.6, cool_light_color)

func _build_snow_drifts() -> void:
	var snow := _mat(Color(0.88, 0.92, 0.98), 0.0, 0.92)
	var n := platform_north_z
	var s := platform_south_z
	var placed := 0
	var guard := 0
	while placed < snow_drift_count and guard < snow_drift_count * 6:
		guard += 1
		var edge := _dec_rng.randi() % 3
		var x := 0.0
		if edge == 0:
			x = _dec_rng.randf_range(6.3, 7.2) # sea side, against the railing
		elif edge == 1:
			x = _dec_rng.randf_range(-1.9, -1.15) # train side, next to the tactile strip
		else:
			x = _dec_rng.randf_range(-0.5, 6.5)
		var z := _dec_rng.randf_range(n + 0.4, s - 0.4)
		if edge == 2 and z > SHELTER_Z1 + 1.0 and _dec_rng.randf() < 0.75:
			continue # keep the fighting space mostly clear in the middle
		var r := _dec_rng.randf_range(0.25, 0.6)
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 12
		sm.rings = 6
		sm.material = snow
		var mi := MeshInstance3D.new()
		mi.mesh = sm
		mi.position = Vector3(x, 0.0, z)
		mi.scale = Vector3(r, r * 0.2, r * _dec_rng.randf_range(0.9, 1.9))
		mi.rotation.y = _dec_rng.randf() * TAU
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shelter_root.add_child(mi)
		placed += 1
