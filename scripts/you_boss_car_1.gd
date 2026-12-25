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
const DataChips := preload("res://scripts/data_chips.gd")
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

@export_group("Flow")
@export var hub_scene_path: String = "res://scenes/hub.tscn"
## Set by RunManager: the next car. Empty = back to the station.
@export var next_level_scene: String = ""
@export var exit_transition_delay: float = 0.65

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

func _ready() -> void:
	BladeSfx.configure(slash_sound_volume, hit_marker_volume, slash_pitch_variation)
	state = HubState.GAMEPLAY
	is_boarding = false
	if ResourceLoader.exists(FONT_PATH):
		project_font = load(FONT_PATH) as Font
	arc_shader = _make_arc_shader()
	# ---- the hub station, built by the hub's own functions, with a platform station_size_multiplier times as long
	_setup_audio_buses_and_music()
	_place_boarding_doorway()
	# The open boarding car is replaced by one more closed car (spawned below, after the endless train).
	boarding_car.get_parent().remove_child(boarding_car)
	boarding_car.free()
	var sign_node := get_node_or_null("BoardingSign3D")
	if sign_node != null: # the "CAR 999 - BOARDING" sign (and its hangers) is not part of this station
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
	var vend_col := get_node_or_null("Platform/VendingPillarCol") as CollisionShape3D
	if vend_col != null:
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

## No vending machine in this station (the hub's own builder is skipped).
func _build_station_vending_machine() -> void:
	pass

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
	if _cut_t > intro_stand_time + intro_look_time + intro_nod_time + intro_draw_time + cutscene_failsafe_seconds:
		boss.call("skip_intro")
		if cutscene_active:
			_on_boss_intro_finished() # the boss was no longer mid-intro: close the cutscene anyway
		return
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

func _on_boss_intro_finished() -> void:
	boss_bar_box.visible = true
	create_tween().tween_property(boss_bar_box, "modulate:a", 1.0, 0.6)
	_set_prompt("LEFT CLICK TO SLASH // DEFEAT " + you_boss_name)
	if exit_locked and exit_sub_label != null:
		exit_sub_label.text = "LOCKED // BOSS"
	BossMusic.play()
	if not cutscene_active:
		return
	cutscene_active = false
	_cut_cam.current = false
	var p_cam := player.get("player_camera") as Camera3D
	if p_cam != null:
		p_cam.current = true
	hud.visible = true
	_health_hud.visible = true
	for bar: ColorRect in _cut_bars:
		create_tween().tween_property(bar, "modulate:a", 0.0, 0.3)
	if _cut_card != null:
		create_tween().tween_property(_cut_card, "modulate:a", 0.0, 0.3)
	get_tree().create_timer(0.32).timeout.connect(func() -> void: _cut_layer.visible = false)
	if not PlayerHealth.is_dead:
		player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")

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
	if player == null or boss == null or is_exiting or PlayerHealth.is_dead:
		return
	if cutscene_active:
		_step_cutscene(delta)
		return
	if int(boss.get("state")) == 0 and player.global_position.distance_to(boss.global_position) <= intro_trigger_distance:
		_start_intro()
	if not exit_locked and boarding_trigger != null and boarding_trigger.overlaps_body(player):
		_complete_car()

func _input(_event: InputEvent) -> void:
	pass # the hub's intro skip does not exist here

func _unhandled_input(event: InputEvent) -> void:
	if cutscene_active:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_ESCAPE]:
			get_viewport().set_input_as_handled()
			boss.call("skip_intro")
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
	var qm := QuadMesh.new()
	qm.size = Vector2(4.4, 4.4)
	var mat := ShaderMaterial.new()
	mat.shader = arc_shader
	mat.set_shader_parameter("dir", dir_sign)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("progress", 0.0)
	qm.material = mat
	mi.mesh = qm
	mi.rotation.x = -PI * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi)
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("progress", v), 0.0, 1.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(pivot.queue_free)
