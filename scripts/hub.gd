extends Node3D

signal run_boarding_triggered

enum HubState {
	INTRO_BUILDUP,
	MAIN_MENU,
	TRANSITION_TO_PLAY,
	GAMEPLAY,
}

const CheatState := preload("res://scripts/cheats.gd")
const DataChips := preload("res://scripts/data_chips.gd")
const ControlsList := preload("res://scripts/controls_list.gd")
const CLOSED_CAR_SCENE := preload("res://assets/hub/train_car_closed.glb")
const SNOW_CURB_SCENE := preload("res://assets/hub/snow_curb_1.glb")
const NEON_KIT_TEX := preload("res://assets/hub/neon_light_1.jpg")
const INTRO_MUSIC_STREAM := preload("res://songs/train title intro.mp3")
## Intro song level: 70% of full linear volume (30% quieter).
const INTRO_MUSIC_VOLUME_DB := -3.1
const OCEAN_SOUND_PATH := "res://songs/ocean sound.mp3"

const CAR_SCALE := 7.6
const CAR_SPACING := 7.62
const TRACK_X := -3.60
const CAR_Y := 1.673
const BOARDING_CAR_Z := 0.2

# Core platform area that must always stay inside the platform (shelter, bench, vending, door, spawn points)
const PLATFORM_CORE_NORTH_Z := -4.30
const PLATFORM_CORE_SOUTH_Z := 13.90
const PLATFORM_CENTER_X := 2.74
const PLATFORM_WIDTH := 9.32
const MOON_DISTANCE := 134.6
const MOON_AZIMUTH := Vector2(42.0, -115.0)
const SNOW_BASE_AMOUNT := 950

const DOORWAY_LOCK_Y := 0.120
const UPPER_HULL_STRETCH := 1.84
# Vertical extent of train_car_closed.glb's hull in mesh space (vertical axis = -z), used to size the height stretch
const CLOSED_CAR_BOTTOM_WY := -0.32056
const CLOSED_CAR_TOP_WY := 0.31728

# Seated position on the station bench directly underneath "CAR 999 - BOARDING" facing +Z (out onto platform)
const BENCH_SEAT_POS := Vector3(2.86, 0.06, -1.24)
const BENCH_FACING_YAW := 0.0
const PLAY_STAND_POS := Vector3(2.15, 0.05, 0.65)
const PLAY_STAND_FACING_YAW := -2.35
const PLAY_START_CAM_YAW := 0.78
const PLAY_START_CAM_PITCH := -0.14

# Exposed tunable intro, Main Menu, display & boarding transition variables
@export var beat_drop_time: float = 7.0
@export var logo_scale_multiplier: float = 1.5
@export_enum("Windowed", "Fullscreen", "Borderless Fullscreen") var default_display_mode: String = "Fullscreen"
@export var logo_bounce_intensity: float = 1.28
@export var logo_anim_speed: float = 1.0
@export var play_transition_duration: float = 1.35
@export var audio_crossfade_duration: float = 1.35
@export var boarding_transition_delay: float = 0.55
@export var creator_name: String = "Your Name"
@export var next_run_scene_path: String = "res://scenes/level_plane_1.tscn"

@export_group("Station Look")
## On: the train runs on endlessly in both directions past the station (fully modelled cars near the platform,
## a lightweight far-train continuing to the horizon). Off: a finite train of station_train_car_count cars.
@export var endless_train: bool = true
## Same switch as endless_train: on, identical closed cars run on endlessly both ways from the open boarding car.
@export var infinite_car_span_both_ways: bool:
	get:
		return endless_train
	set(value):
		endless_train = value
## Train car height vs. the earlier tall cars (1.0 = previous look, 2.0 = twice as high). The doorway, floor,
## wheels and car-to-car joins stay where they are: only the hull above the doorway grows, so cars stay on the rails.
@export_range(1.0, 3.0, 0.05) var hub_car_height_multiplier: float = 1.6
## Moves the open boarding car (and its doorway glow, lights, boarding trigger and platform gap) along the track, in m.
## The closed cars are laid out from it, so the doorway always stays in the middle of the train.
@export_range(-6.0, 6.0, 0.05) var open_door_center_offset: float = 0.0
## Distance (m) from one car's centre to the next along the track.
@export_range(6.0, 12.0, 0.01) var hub_car_spacing: float = CAR_SPACING
## Endless train: closed cars on each side that cast shadows; the cars past them skip shadows and fade into the haze.
@export_range(2, 30) var endless_car_count_each_side: int = 8
## Endless train: how far (m) the closed cars and tracks run in each direction before fading into the horizon haze.
@export_range(100.0, 470.0, 5.0) var endless_train_view_distance: float = 460.0
## Finite train only (endless_train off): cars in the parked train, counting the open boarding car.
@export_range(1, 15) var station_train_car_count: int = 5
## Platform length in metres. Never shorter than the shelter/bench/door area (18.2 m).
@export_range(18.2, 120.0, 0.1) var station_platform_length: float = 40.0
## Snowfall multiplier: 1.0 = 950 flakes around the camera, 0 = no snow.
@export_range(0.0, 3.0, 0.05) var hub_snowfall_rate: float = 1.0
## Multiplier for the canopy neon tubes, their lights, the sign rim and neon details on the shelter/train.
@export_range(0.0, 3.0, 0.05) var hub_neon_intensity: float = 1.0
## Moon height above the horizon in degrees (sky halo and ocean reflection follow it).
@export_range(5.0, 75.0, 0.5) var hub_moon_elevation: float = 24.6
## Brightness multiplier for the warm open boarding doorway (glow panel + its two lights).
@export_range(0.0, 4.0, 0.05) var boarding_door_glow_intensity: float = 1.0
## Looping ocean ambience level in the hub (linear, 1.0 = full). Same value as ocean_sound_volume.
@export_range(0.0, 2.0, 0.01) var ocean_ambience_volume: float:
	get:
		return ocean_sound_volume
	set(value):
		ocean_sound_volume = value
@export_group("")

@export_group("Intro Sequence")
## Seconds each intro shot lasts: a flash cut, then a slow camera pan. The shots play in order until beat_drop_time.
## If the list is longer than fits before the beat drop, the shots are shortened evenly so the drop still lands on time;
## if it is shorter, the last shot keeps panning until the drop.
@export_range(0.25, 7.0, 0.05) var shot_pan_duration: float = 1.0
## Intro build-up shots, in order. Each entry is a Dictionary:
##   camera shot (hub station): "from_pos", "to_pos", "from_look", "to_look" (Vector3), "fov" (float)
##   picture shot (e.g. a finished car): "image" (res:// path of a screenshot), optional "pan" (Vector2 drift in
##   screen fractions, default left-to-right) and "zoom" (Vector2 start/end scale, default 1.04 -> 1.10)
@export var intro_shot_list: Array[Dictionary] = [
	{
		# North end of the platform: the parked train on the right, shelter and snowy coast ahead, ocean on the left
		"from_pos": Vector3(2.55, 2.10, -17.2), "to_pos": Vector3(2.15, 2.20, -13.6),
		"from_look": Vector3(-2.4, 2.20, 20.0), "to_look": Vector3(-2.6, 2.30, 24.0), "fov": 50.0,
	},
	{
		# Ocean edge: orange full moon over the dark water and the far snowy cape
		"from_pos": Vector3(6.70, 1.55, 3.20), "to_pos": Vector3(6.80, 1.70, 1.90),
		"from_look": Vector3(28.0, 11.0, -60.0), "to_look": Vector3(34.0, 13.5, -60.0), "fov": 50.0,
	},
	{
		# Close-up of the taller open train car and the bright glowing boarding doorway
		"from_pos": Vector3(1.45, 2.05, 3.45), "to_pos": Vector3(1.18, 2.14, 2.50),
		"from_look": Vector3(-2.25, 2.38, 0.58), "to_look": Vector3(-2.25, 2.32, 0.05), "fov": 47.0,
	},
	{
		# Train stop canopy, neon accents, CAR 999 - BOARDING sign, vending machine, bench & ocean
		"from_pos": Vector3(1.85, 2.12, 5.15), "to_pos": Vector3(2.48, 2.14, 4.80),
		"from_look": Vector3(2.65, 2.04, -2.10), "to_look": Vector3(3.05, 2.06, -2.10), "fov": 52.0,
	},
	{
		# Upward pan on CAR 999 - BOARDING under the cyan/magenta canopy roof
		"from_pos": Vector3(2.00, 2.08, 2.62), "to_pos": Vector3(2.18, 2.22, 2.32),
		"from_look": Vector3(3.32, 3.46, -2.30), "to_look": Vector3(3.62, 3.84, -2.50), "fov": 45.0,
	},
	{
		# Snow-capped train roofs from the south end, the whole parked train leading back to the shelter
		"from_pos": Vector3(0.60, 4.60, 21.5), "to_pos": Vector3(0.30, 4.80, 19.0),
		"from_look": Vector3(-3.4, 3.10, -10.0), "to_look": Vector3(-3.0, 3.00, -14.0), "fov": 50.0,
	},
	{
		# Wide final build-up shot framing glowing door (left), canopy & bench (center), train & ocean (right)
		"from_pos": Vector3(1.18, 2.16, 6.15), "to_pos": Vector3(1.55, 2.32, 7.25),
		"from_look": Vector3(1.25, 2.08, -2.10), "to_look": Vector3(1.45, 2.02, -2.30), "fov": 58.0,
	},
]
## Slot for featuring a newly finished car: the shot at this index of intro_shot_list is swapped for
## new_car_shot_image (keeps the 1-shot-per-beat rhythm). -1 or an empty image = off.
@export var new_car_shot_index: int = -1
## Screenshot of the finished car to feature in the new-car slot (png/jpg inside the project, e.g. res://screenshots/...).
@export_file("*.png", "*.jpg", "*.jpeg", "*.webp") var new_car_shot_image: String = ""
@export_group("")

## Original name of the ocean ambience level (kept so existing scenes and tools keep working).
@export_range(0.0, 2.0, 0.01) var ocean_sound_volume: float = 0.85

var state: HubState = HubState.INTRO_BUILDUP
var is_boarding: bool = false
var intro_clock: float = 0.0
var current_shot_index: int = -1
var menu_orbit_time: float = 0.0

@export_group("Character Select Zoom")
## Dec 21: clicking a class on Character Select pushes the menu camera in on the bench character (profile card sits on the right).
@export var class_zoom_distance: float = 3.5
@export var class_zoom_height: float = 1.35
## Metres the camera aims to the right of the character, so the character sits on the left of the screen.
@export var class_zoom_side_shift: float = 1.15
@export var class_zoom_look_height: float = 0.85
@export var class_zoom_fov: float = 40.0
@export var class_zoom_time: float = 0.7
var class_zoom_blend: float = 0.0
var _class_zoom_tween: Tween = null

func _set_class_zoom(target: float) -> void:
	if _class_zoom_tween != null:
		_class_zoom_tween.kill()
	_class_zoom_tween = create_tween()
	_class_zoom_tween.tween_property(self, "class_zoom_blend", target, class_zoom_time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

var logo_bounce_elapsed: float = -1.0
var logo_frame_accum: float = 0.0
var logo_total_frames: int = 0
var logo_atlas: AtlasTexture
var shockwave_mat: ShaderMaterial

var play_trans_elapsed: float = 0.0
var play_cam_start_xform: Transform3D
var play_cam_start_fov: float = 58.0

var music_bus_idx: int = 0
var sfx_bus_idx: int = 0
var audio_crossfade_tween: Tween = null
var _tall_closed_mesh: ArrayMesh = null

# Dynamic UI references
var intro_ui_root: Control
var skip_prompt_label: Label
var cut_flash_rect: ColorRect
var shockwave_rect: ColorRect
var logo_holder: Control
var logo_tex_rect: TextureRect
var logo_3d_pivot: Node3D
var logo_extra_scale: float = 1.0
var logo_base_y: float = 0.0
var logo_shift_y: float = 0.0
var menu_buttons_box: VBoxContainer
var settings_panel: PanelContainer
var _settings_select_tab: Callable
var credits_panel: PanelContainer
var creator_value_label: Label
var current_display_mode: String = "Fullscreen"
var display_mode_buttons: Dictionary = {}

# Character Select screen (shown between Main Menu PLAY and gameplay)
const CHARACTER_SELECT_SCENE_PATH := "res://scenes/character_select.tscn"
var character_select_ui: Control = null

@onready var player: CharacterBody3D = $Player
@onready var bench_col: CollisionShape3D = $Platform/BenchCol
@onready var train_root: Node3D = $EndlessTrain
@onready var boarding_car: Node3D = $EndlessTrain/BoardingCar
@onready var train_stop: Node3D = $TrainStop
@onready var curbs_root: Node3D = $Platform/SnowCurbs
@onready var canopy_assembly: Node3D = $CanopyCeilingAssembly
@onready var orange_moon: Node3D = $OrangeMoon
@onready var snow_particles: GPUParticles3D = $Snowfall
@onready var boarding_trigger: Area3D = $BoardingTrigger
@onready var intro_camera: Camera3D = $IntroCamera
@onready var music_player: AudioStreamPlayer = $TrainTitleIntroPlayer
@onready var ocean_player: AudioStreamPlayer = $OceanSoundPlayer
@onready var flash_rect: ColorRect = $UI/FlashOverlay
@onready var status_label: Label = $UI/StatusLabel
@onready var hint_label: Label = $UI/HintLabel
@onready var ui_layer: CanvasLayer = $UI

func _ready() -> void:
	if not Engine.has_meta("infinity_train_display_mode"):
		_apply_display_mode(default_display_mode)
	else:
		current_display_mode = str(Engine.get_meta("infinity_train_display_mode"))

	_setup_audio_buses_and_music()
	_tallify_car_instance(boarding_car, false)
	_place_boarding_doorway()
	_compute_station_extents()
	_build_station_train()
	_build_station_platform()
	_build_coastal_tracks()
	_build_snow_curbs()
	_build_coastal_land()
	_build_canopy_neon_fixtures()
	_enhance_hub_materials()
	_apply_station_look()
	_build_station_shelter()
	_build_intro_and_menu_ui()
	_refresh_display_mode_buttons()
	boarding_trigger.body_entered.connect(_on_boarding_body_entered)

	if Engine.has_meta("infinity_train_return_to_hub") and bool(Engine.get_meta("infinity_train_return_to_hub")):
		Engine.set_meta("infinity_train_return_to_hub", false)
		_enter_hub_from_level_return()
	else:
		_start_intro_sequence()

func _apply_display_mode(mode_name: String) -> void:
	current_display_mode = mode_name
	Engine.set_meta("infinity_train_display_mode", mode_name)
	if DisplayServer.get_name() == "headless":
		_refresh_display_mode_buttons()
		return

	match mode_name:
		"Windowed":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			var screen := DisplayServer.window_get_current_screen()
			var usable := DisplayServer.screen_get_usable_rect(screen)
			var target_size := Vector2i(1280, 720)
			if usable.size.x > 0 and usable.size.y > 0:
				target_size.x = mini(1280, maxi(800, usable.size.x - 100))
				target_size.y = mini(720, maxi(450, usable.size.y - 100))
			DisplayServer.window_set_size(target_size)
			if usable.size.x >= target_size.x and usable.size.y >= target_size.y:
				DisplayServer.window_set_position(usable.position + (usable.size - target_size) / 2)
		"Borderless Fullscreen":
			if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		_:
			if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)

	_refresh_display_mode_buttons()

func _enter_hub_from_level_return() -> void:
	state = HubState.GAMEPLAY
	is_boarding = false
	skip_prompt_label.visible = false
	logo_holder.visible = false
	menu_buttons_box.visible = false
	settings_panel.visible = false
	credits_panel.visible = false
	bench_col.disabled = false

	player.visible = true
	player.global_position = Vector3(1.85, 0.05, 2.40)
	var p_vis := player.get_node_or_null("Visual") as Node3D
	if p_vis != null:
		p_vis.rotation.y = PLAY_STAND_FACING_YAW
	var cam_pivot := player.get_node_or_null("CameraPivot") as Node3D
	if cam_pivot != null:
		cam_pivot.rotation = Vector3(PLAY_START_CAM_PITCH, PLAY_START_CAM_YAW, 0.0)

	var p_cam := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if p_cam != null:
		p_cam.current = true
	intro_camera.current = false

	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")

	# Keep "Train Title Intro" muted on return and resume looping ocean ambience
	music_player.stop()
	music_player.volume_db = -80.0
	_resume_ocean_ambience(minf(maxf(audio_crossfade_duration * 0.5, 0.25), 0.85))

	flash_rect.color = Color(0.88, 0.96, 1.0, 1.0)
	var tw := create_tween()
	tw.tween_property(flash_rect, "color:a", 0.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _load_ocean_stream() -> AudioStreamMP3:
	if ResourceLoader.exists(OCEAN_SOUND_PATH):
		var res := load(OCEAN_SOUND_PATH) as AudioStreamMP3
		if res != null:
			var copy := res.duplicate() as AudioStreamMP3
			if copy != null:
				copy.loop = true
				return copy
			res.loop = true
			return res
	var raw_bytes := FileAccess.get_file_as_bytes(OCEAN_SOUND_PATH)
	if raw_bytes.size() > 0:
		var mp3 := AudioStreamMP3.new()
		mp3.data = raw_bytes
		mp3.loop = true
		return mp3
	return null

func _setup_audio_buses_and_music() -> void:
	music_bus_idx = AudioServer.get_bus_index("Music")
	if music_bus_idx == -1:
		AudioServer.add_bus()
		music_bus_idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(music_bus_idx, "Music")
		AudioServer.set_bus_send(music_bus_idx, "Master")

	sfx_bus_idx = AudioServer.get_bus_index("SFX")
	if sfx_bus_idx == -1:
		AudioServer.add_bus()
		sfx_bus_idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(sfx_bus_idx, "SFX")
		AudioServer.set_bus_send(sfx_bus_idx, "Master")

	var stream_copy := INTRO_MUSIC_STREAM.duplicate() as AudioStreamMP3
	if stream_copy != null:
		stream_copy.loop = true
		music_player.stream = stream_copy
	else:
		music_player.stream = INTRO_MUSIC_STREAM
	music_player.bus = &"Music"

	if ocean_player != null:
		ocean_player.stream = _load_ocean_stream()
		ocean_player.bus = &"SFX"
		ocean_player.volume_db = -80.0

func _crossfade_menu_music_to_ocean() -> void:
	if audio_crossfade_tween != null and audio_crossfade_tween.is_valid():
		audio_crossfade_tween.kill()

	var dur := maxf(audio_crossfade_duration, 0.05)
	var start_music_lin := db_to_linear(music_player.volume_db) if music_player.playing else 0.0
	var target_ocean_lin := maxf(ocean_sound_volume, 0.0)

	if ocean_player != null and ocean_player.stream != null:
		ocean_player.volume_db = -80.0
		if not ocean_player.playing:
			ocean_player.play(0.0)

	audio_crossfade_tween = create_tween()
	audio_crossfade_tween.tween_method(func(u: float) -> void:
		var music_lin := start_music_lin * (1.0 - u)
		music_player.volume_db = linear_to_db(music_lin) if music_lin > 0.0001 else -80.0
		if ocean_player != null:
			var ocean_lin := target_ocean_lin * u
			ocean_player.volume_db = linear_to_db(ocean_lin) if ocean_lin > 0.0001 else -80.0
	, 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	audio_crossfade_tween.tween_callback(func() -> void:
		music_player.stop()
		music_player.volume_db = -80.0
	)

func _resume_ocean_ambience(fade_in_dur: float) -> void:
	if ocean_player == null or ocean_player.stream == null:
		return
	if audio_crossfade_tween != null and audio_crossfade_tween.is_valid():
		audio_crossfade_tween.kill()

	var target_ocean_lin := maxf(ocean_sound_volume, 0.0)
	ocean_player.volume_db = -80.0
	if not ocean_player.playing:
		ocean_player.play(0.0)

	var dur := maxf(fade_in_dur, 0.05)
	audio_crossfade_tween = create_tween()
	audio_crossfade_tween.tween_method(func(u: float) -> void:
		var ocean_lin := target_ocean_lin * u
		ocean_player.volume_db = linear_to_db(ocean_lin) if ocean_lin > 0.0001 else -80.0
	, 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _start_intro_sequence() -> void:
	state = HubState.INTRO_BUILDUP
	intro_clock = 0.0
	current_shot_index = -1
	_intro_shots = _resolve_intro_shots()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Hide player during the scenic 0..7s buildup shots, then reveal seated on bench at 7.0s beat drop
	bench_col.disabled = true
	player.visible = false
	if player.has_method("enter_sitting_state"):
		player.call("enter_sitting_state", BENCH_SEAT_POS, BENCH_FACING_YAW)

	var p_cam := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if p_cam != null:
		p_cam.current = false
	intro_camera.current = true

	if ocean_player != null:
		ocean_player.stop()
		ocean_player.volume_db = -80.0
	music_player.volume_db = INTRO_MUSIC_VOLUME_DB
	music_player.play(0.0)
	_evaluate_intro_buildup(0.0)

func _get_synced_intro_time(delta: float) -> float:
	intro_clock += delta
	if music_player.playing:
		var audio_pos := music_player.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
		if audio_pos > 0.001 and absf(audio_pos - intro_clock) < 0.75:
			intro_clock = maxf(intro_clock, audio_pos)
	return intro_clock

# ---------------------------------------------------------------- intro shot list

var _intro_shots: Array[Dictionary] = []
var _intro_image_rect: TextureRect = null
var _intro_textures: Dictionary = {}

## Builds the playable shot list: intro_shot_list with the new-car slot swapped in, invalid entries skipped.
func _resolve_intro_shots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in intro_shot_list.size():
		var shot: Dictionary = intro_shot_list[i]
		if i == new_car_shot_index and new_car_shot_image != "":
			var car_shot := {"image": new_car_shot_image}
			if _load_intro_texture(new_car_shot_image) != null:
				shot = car_shot
		if _is_valid_intro_shot(shot):
			out.append(shot)
	if out.is_empty():
		# Fallback: a single wide station shot so the intro never breaks
		out.append({
			"from_pos": Vector3(1.18, 2.16, 6.15), "to_pos": Vector3(1.55, 2.32, 7.25),
			"from_look": Vector3(1.25, 2.08, -2.10), "to_look": Vector3(1.45, 2.02, -2.30), "fov": 58.0,
		})
	return out

func _is_valid_intro_shot(shot: Dictionary) -> bool:
	if shot.has("image"):
		return _load_intro_texture(str(shot["image"])) != null
	for key in ["from_pos", "to_pos", "from_look", "to_look"]:
		if not (shot.get(key) is Vector3):
			return false
	return true

func _load_intro_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if _intro_textures.has(path):
		return _intro_textures[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null:
		# Screenshots that Godot has not imported yet: read the file directly
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	if tex == null:
		push_warning("Intro shot image not found: %s" % path)
	_intro_textures[path] = tex
	return tex

func _evaluate_intro_buildup(t: float) -> void:
	if _intro_shots.is_empty():
		_intro_shots = _resolve_intro_shots()
	var total := maxf(beat_drop_time, 0.5)
	var count := _intro_shots.size()
	# One shot per shot_pan_duration; squeeze evenly if the list would overrun the beat drop
	var shot_dur := minf(maxf(shot_pan_duration, 0.05), total / float(count))
	var idx := clampi(int(t / shot_dur), 0, count - 1)

	if idx != current_shot_index:
		current_shot_index = idx
		_trigger_brief_cut_flash(0.72, 0.24)

	# The last shot keeps panning until the beat drop if the list ends early
	var start_t := float(idx) * shot_dur
	var this_dur := (total - start_t) if idx == count - 1 else shot_dur
	var local_u := clampf((t - start_t) / maxf(this_dur, 0.001), 0.0, 1.0)
	var smooth_u := local_u * local_u * (3.0 - 2.0 * local_u)
	var shot: Dictionary = _intro_shots[idx]
	if shot.has("image"):
		_show_intro_image_shot(shot, smooth_u)
		return
	_hide_intro_image_shot()
	var pos: Vector3 = (shot["from_pos"] as Vector3).lerp(shot["to_pos"] as Vector3, smooth_u)
	var look: Vector3 = (shot["from_look"] as Vector3).lerp(shot["to_look"] as Vector3, smooth_u)
	intro_camera.fov = float(shot.get("fov", 50.0))
	intro_camera.look_at_from_position(pos, look, Vector3.UP)

func _show_intro_image_shot(shot: Dictionary, u: float) -> void:
	var tex := _load_intro_texture(str(shot["image"]))
	if tex == null:
		_hide_intro_image_shot()
		return
	if _intro_image_rect == null:
		_intro_image_rect = TextureRect.new()
		_intro_image_rect.name = "IntroImageShot"
		_intro_image_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_intro_image_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_intro_image_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		intro_ui_root.add_child(_intro_image_rect)
		# Below the cut flash / shockwave / skip hint so the flash cuts still cover it
		intro_ui_root.move_child(_intro_image_rect, 0)
	_intro_image_rect.texture = tex
	_intro_image_rect.visible = true
	# Slow left-to-right pan with a gentle push-in (Ken Burns), over the shot's duration
	var vp := get_viewport().get_visible_rect().size
	var zoom: Vector2 = shot.get("zoom", Vector2(1.04, 1.10))
	var pan: Vector2 = shot.get("pan", Vector2(0.03, 0.0))
	var sc := lerpf(zoom.x, zoom.y, u)
	_intro_image_rect.size = vp
	_intro_image_rect.pivot_offset = vp * 0.5
	_intro_image_rect.scale = Vector2(sc, sc)
	_intro_image_rect.position = Vector2(lerpf(-pan.x, pan.x, u) * vp.x, lerpf(-pan.y, pan.y, u) * vp.y)

func _hide_intro_image_shot() -> void:
	if _intro_image_rect != null:
		_intro_image_rect.visible = false

func _trigger_brief_cut_flash(peak_alpha: float, fade_time: float) -> void:
	if cut_flash_rect == null:
		return
	cut_flash_rect.color = Color(0.92, 0.97, 1.0, peak_alpha)
	var tw := create_tween()
	tw.tween_property(cut_flash_rect, "color:a", 0.0, fade_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _trigger_beat_drop_menu(was_skipped: bool) -> void:
	if state != HubState.INTRO_BUILDUP:
		return
	state = HubState.MAIN_MENU
	menu_orbit_time = 0.0
	_hide_intro_image_shot()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if was_skipped and music_player.playing:
		var pos := music_player.get_playback_position()
		if pos < beat_drop_time:
			music_player.seek(beat_drop_time)

	skip_prompt_label.visible = false

	# Place & reveal player character seated on the station bench under "CAR 999 - BOARDING"
	bench_col.disabled = true
	player.visible = true
	if player.has_method("enter_sitting_state"):
		player.call("enter_sitting_state", BENCH_SEAT_POS, BENCH_FACING_YAW)

	# Heavy beat-drop screen flash / lens flare + cyan/magenta chromatic shockwave
	cut_flash_rect.color = Color(0.96, 0.94, 1.0, 0.92)
	var ftw := create_tween()
	ftw.tween_property(cut_flash_rect, "color:a", 0.0, 0.68).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	if shockwave_mat != null and shockwave_rect != null:
		shockwave_rect.visible = true
		shockwave_mat.set_shader_parameter("radius", 0.02)
		shockwave_mat.set_shader_parameter("strength", 1.0)
		var stw := create_tween()
		stw.set_parallel(true)
		stw.tween_method(func(v: float) -> void: shockwave_mat.set_shader_parameter("radius", v), 0.02, 1.25, 0.85).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		stw.tween_method(func(v: float) -> void: shockwave_mat.set_shader_parameter("strength", v), 1.0, 0.0, 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		stw.chain().tween_callback(func() -> void: shockwave_rect.visible = false)

	# Elastic bounce pop-out of infinity track logo + trigger v2 animation immediately
	logo_holder.visible = true
	logo_bounce_elapsed = 0.0
	# Start BIG in the middle of the screen, then shrink + slide up to the top
	logo_base_y = logo_holder.position.y
	var vp_h := get_viewport().get_visible_rect().size.y
	logo_shift_y = maxf(vp_h * 0.5 - (logo_base_y + logo_holder.size.y * 0.5), 0.0)
	logo_extra_scale = 1.9
	var ltw := create_tween()
	ltw.set_parallel(true)
	ltw.tween_property(self, "logo_extra_scale", 1.0, 0.45).set_delay(0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	ltw.tween_property(self, "logo_shift_y", 0.0, 0.45).set_delay(0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

	# Fade & slide in cyberpunk Main Menu buttons beneath the logo
	menu_buttons_box.visible = true
	menu_buttons_box.modulate.a = 0.0
	menu_buttons_box.position.y += 26.0
	var target_menu_y := menu_buttons_box.position.y - 26.0
	var mtw := create_tween()
	mtw.set_parallel(true)
	mtw.tween_property(menu_buttons_box, "modulate:a", 1.0, 0.24).set_delay(1.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	mtw.tween_property(menu_buttons_box, "position:y", target_menu_y, 0.24).set_delay(1.0).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_update_menu_orbit_camera(0.0)

func _update_menu_orbit_camera(delta: float) -> void:
	menu_orbit_time += delta
	var cam_pos := Vector3(
		1.75 + sin(menu_orbit_time * 0.24) * 1.45,
		2.38 + sin(menu_orbit_time * 0.16) * 0.16,
		7.55 + cos(menu_orbit_time * 0.24) * 0.55
	)
	var look_target := Vector3(
		1.55 + sin(menu_orbit_time * 0.20) * 0.35,
		1.95,
		-1.85
	)
	var fov := 58.0
	if class_zoom_blend > 0.0:
		var zoom_pos := BENCH_SEAT_POS + Vector3(sin(menu_orbit_time * 0.3) * 0.08, class_zoom_height, class_zoom_distance)
		var zoom_look := BENCH_SEAT_POS + Vector3(class_zoom_side_shift, class_zoom_look_height, 0.0)
		cam_pos = cam_pos.lerp(zoom_pos, class_zoom_blend)
		look_target = look_target.lerp(zoom_look, class_zoom_blend)
		fov = lerpf(fov, class_zoom_fov, class_zoom_blend)
	intro_camera.fov = fov
	intro_camera.look_at_from_position(cam_pos, look_target, Vector3.UP)

func _update_logo_animation_and_bounce(delta: float) -> void:
	if not logo_holder.visible:
		return

	var base_target_scale := maxf(logo_scale_multiplier, 0.25) * logo_extra_scale
	logo_holder.position.y = logo_base_y + logo_shift_y

	# Damped elastic overshoot bounce curve driven by logo_bounce_intensity & logo_scale_multiplier
	if logo_bounce_elapsed >= 0.0:
		logo_bounce_elapsed += delta
		var dur := 0.425
		if logo_bounce_elapsed < dur:
			var u := logo_bounce_elapsed / dur
			var overshoot := maxf(logo_bounce_intensity - 1.0, 0.05) * 1.65
			var spring := 1.0 + exp(-6.0 * u) * (-cos(u * PI * 2.6) * (0.88 + overshoot) + sin(u * PI * 2.6) * overshoot)
			var sc := maxf(0.05, spring) * base_target_scale
			logo_holder.pivot_offset = logo_holder.size * 0.5
			logo_holder.scale = Vector2(sc, sc)
		else:
			logo_holder.pivot_offset = logo_holder.size * 0.5
			logo_holder.scale = Vector2(base_target_scale, base_target_scale)
			logo_bounce_elapsed = -1.0
	else:
		logo_holder.pivot_offset = logo_holder.size * 0.5
		logo_holder.scale = Vector2(base_target_scale, base_target_scale)

const LOGO_3D_PATH := "res://assets/ui/infinity_track_3d.glb"

func _build_logo_3d(holder: Control) -> Node3D:
	var svc := SubViewportContainer.new()
	svc.set_anchors_preset(Control.PRESET_FULL_RECT)
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(svc)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.size = Vector2i(1200, 552)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svc.add_child(vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.85, 1.0)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, 30, 0)
	light.light_energy = 1.4
	vp.add_child(light)

	var pivot := Node3D.new()
	vp.add_child(pivot)

	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(ProjectSettings.globalize_path(LOGO_3D_PATH) if not OS.has_feature("template") else LOGO_3D_PATH, state)
	if err != OK:
		push_warning("Infinity track 3D model failed to load: %s" % LOGO_3D_PATH)
		return pivot
	var model := doc.generate_scene(state)
	if model == null:
		return pivot
	pivot.add_child(model)

	# Center on its bounds and scale to a fixed size
	var box := _logo_3d_bounds(model, Transform3D.IDENTITY)
	var size_max := maxf(box.size.x, maxf(box.size.y, box.size.z))
	if size_max > 0.0001:
		var k := 2.0 / size_max
		model.scale = Vector3.ONE * k
		model.position = -(box.position + box.size * 0.5) * k

	var cam := Camera3D.new()
	cam.fov = 40.0
	cam.position = Vector3(0, 0.35, 4.2)
	vp.add_child(cam)
	cam.look_at(Vector3.ZERO, Vector3.UP)
	return pivot

func _logo_3d_bounds(n: Node, xf: Transform3D) -> AABB:
	var result := AABB()
	var have := false
	var cur := xf
	if n is Node3D:
		cur = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		result = cur * (n as MeshInstance3D).mesh.get_aabb()
		have = true
	for c in n.get_children():
		var b := _logo_3d_bounds(c, cur)
		if b.size != Vector3.ZERO:
			result = b if not have else result.merge(b)
			have = true
	return result

func _on_play_pressed() -> void:
	# Main Menu PLAY -> Character Select (gameplay starts once a character is confirmed)
	if state != HubState.MAIN_MENU or is_instance_valid(character_select_ui):
		return
	_open_character_select()

func _open_character_select() -> void:
	settings_panel.visible = false
	credits_panel.visible = false
	var scene := load(CHARACTER_SELECT_SCENE_PATH) as PackedScene
	if scene == null:
		_start_gameplay_from_menu()
		return
	var mtw := create_tween()
	mtw.set_parallel(true)
	mtw.tween_property(logo_holder, "modulate:a", 0.0, 0.25)
	mtw.tween_property(menu_buttons_box, "modulate:a", 0.0, 0.25)
	mtw.chain().tween_callback(func() -> void:
		logo_holder.visible = false
		menu_buttons_box.visible = false
	)
	character_select_ui = scene.instantiate() as Control
	character_select_ui.connect("character_confirmed", _on_character_confirmed)
	character_select_ui.connect("back_requested", _on_character_select_back)
	character_select_ui.connect("character_previewed", _on_character_previewed)
	intro_ui_root.add_child(character_select_ui)

## Clicking a class on Character Select recolors the bench character right away.
func _on_character_previewed(profile: Dictionary) -> void:
	if player != null and player.has_method("preview_class_palette"):
		player.call("preview_class_palette", profile)
	_set_class_zoom(1.0)

func _on_character_select_back() -> void:
	character_select_ui = null
	_set_class_zoom(0.0)
	logo_holder.visible = true
	logo_holder.modulate.a = 1.0
	menu_buttons_box.visible = true
	menu_buttons_box.modulate.a = 1.0

func _on_character_confirmed(profile: Dictionary) -> void:
	character_select_ui = null
	player.set_meta("character_profile", profile)
	_start_gameplay_from_menu()

func _start_gameplay_from_menu() -> void:
	if state != HubState.MAIN_MENU:
		return
	state = HubState.TRANSITION_TO_PLAY
	settings_panel.visible = false
	credits_panel.visible = false

	# Fade out logo and Main Menu UI
	var utw := create_tween()
	utw.set_parallel(true)
	utw.tween_property(logo_holder, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	utw.tween_property(menu_buttons_box, "modulate:a", 0.0, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	utw.chain().tween_callback(func() -> void:
		logo_holder.visible = false
		menu_buttons_box.visible = false
	)

	# Crossfade: smoothly fade out/stop "Train Title Intro" while fading in looping ocean sound
	_crossfade_menu_music_to_ocean()

	# Prepare player camera behind the standing target pose and trigger stand-up from bench
	var cam_pivot := player.get_node_or_null("CameraPivot") as Node3D
	if cam_pivot != null:
		cam_pivot.rotation = Vector3(PLAY_START_CAM_PITCH, PLAY_START_CAM_YAW, 0.0)
	if player.has_method("stand_up_from_bench"):
		player.call("stand_up_from_bench", PLAY_STAND_POS, PLAY_STAND_FACING_YAW, play_transition_duration)

	play_cam_start_xform = intro_camera.global_transform
	play_cam_start_fov = intro_camera.fov
	play_trans_elapsed = 0.0
	player.set("early_inventory_ok", true) # Tab opens the inventory during the stand-up glide too
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _update_play_camera_glide(delta: float) -> void:
	var dur := maxf(play_transition_duration, 0.25)
	play_trans_elapsed += delta
	var u := clampf(play_trans_elapsed / dur, 0.0, 1.0)
	var smooth_u := u * u * (3.0 - 2.0 * u)

	var p_cam := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if p_cam != null:
		intro_camera.global_transform = play_cam_start_xform.interpolate_with(p_cam.global_transform, smooth_u)
		intro_camera.fov = lerpf(play_cam_start_fov, p_cam.fov, smooth_u)

	if u >= 1.0:
		state = HubState.GAMEPLAY
		bench_col.disabled = false
		if p_cam != null:
			p_cam.current = true
		intro_camera.current = false
		player.set("early_inventory_ok", false)
		var inv_was_open := bool(player.get("inventory_open"))
		if player.has_method("set_controls_enabled"):
			player.call("set_controls_enabled", true, true)
		if inv_was_open and player.has_method("_set_inventory_open"):
			player.call("_set_inventory_open", true) # opened during the glide: keep it open (set_controls_enabled closes it)

func _build_intro_and_menu_ui() -> void:
	intro_ui_root = Control.new()
	intro_ui_root.name = "IntroMenuRoot"
	intro_ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	intro_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(intro_ui_root)

	# Chromatic cyan/magenta shockwave ring overlay for the 7.0s beat drop
	var sw_shader := Shader.new()
	sw_shader.code = """shader_type canvas_item;
render_mode blend_add;
uniform float radius = 0.0;
uniform float strength = 0.0;
void fragment() {
	vec2 aspect = vec2(1280.0 / 720.0, 1.0);
	vec2 p = (UV - vec2(0.5, 0.28)) * aspect;
	float d = length(p);
	float ring_c = exp(-pow((d - radius) / 0.045, 2.0));
	float ring_m = exp(-pow((d - radius * 0.93) / 0.055, 2.0));
	vec3 col = vec3(0.18, 0.92, 1.0) * ring_c + vec3(1.0, 0.22, 0.82) * ring_m;
	COLOR = vec4(col * strength * 0.85, clamp((ring_c + ring_m) * strength, 0.0, 1.0));
}
"""
	shockwave_mat = ShaderMaterial.new()
	shockwave_mat.shader = sw_shader
	shockwave_rect = ColorRect.new()
	shockwave_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	shockwave_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shockwave_rect.material = shockwave_mat
	shockwave_rect.visible = false
	intro_ui_root.add_child(shockwave_rect)

	# Brief flash cut overlay for rhythmic 0..7s camera cuts & 7.0s beat drop
	cut_flash_rect = ColorRect.new()
	cut_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	cut_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cut_flash_rect.color = Color(1, 1, 1, 0)
	intro_ui_root.add_child(cut_flash_rect)

	# Subtle bottom-right Skip hint during 0..7s build-up
	skip_prompt_label = Label.new()
	skip_prompt_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	skip_prompt_label.offset_left = -310.0
	skip_prompt_label.offset_top = -46.0
	skip_prompt_label.offset_right = -24.0
	skip_prompt_label.offset_bottom = -16.0
	skip_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skip_prompt_label.text = "PRESS ANY KEY OR CLICK TO SKIP >>"
	skip_prompt_label.add_theme_font_size_override("font_size", 14)
	skip_prompt_label.add_theme_color_override("font_color", Color(0.68, 0.90, 1.0, 0.82))
	skip_prompt_label.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.10, 0.9))
	skip_prompt_label.add_theme_constant_override("outline_size", 4)
	intro_ui_root.add_child(skip_prompt_label)

	# Upper-center Infinity Track animated logo holder (cleanly scaled via logo_scale_multiplier)
	logo_holder = Control.new()
	logo_holder.set_anchors_preset(Control.PRESET_CENTER_TOP)
	logo_holder.custom_minimum_size = Vector2(600, 276)
	logo_holder.size = Vector2(600, 276)
	logo_holder.offset_left = -300.0
	logo_holder.offset_top = 18.0
	logo_holder.offset_right = 300.0
	logo_holder.offset_bottom = 294.0
	logo_holder.pivot_offset = Vector2(300, 138)
	logo_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo_holder.visible = false
	intro_ui_root.add_child(logo_holder)

	# 3D infinity track title model (replaces the old 2D sprite-sheet logo)
	logo_3d_pivot = _build_logo_3d(logo_holder)

	# Cyberpunk Main Menu button stack underneath infinity track logo (docked on lower apron so seated character on bench is completely unobstructed!)
	menu_buttons_box = VBoxContainer.new()
	menu_buttons_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	menu_buttons_box.offset_left = -150.0
	menu_buttons_box.offset_top = 488.0
	menu_buttons_box.offset_right = 150.0
	menu_buttons_box.offset_bottom = 684.0
	menu_buttons_box.add_theme_constant_override("separation", 8)
	menu_buttons_box.visible = false
	intro_ui_root.add_child(menu_buttons_box)

	var play_btn := _make_cyber_button("PLAY", true, 42)
	play_btn.pressed.connect(_on_play_pressed)
	menu_buttons_box.add_child(play_btn)

	var settings_btn := _make_cyber_button("SETTINGS", false, 42)
	settings_btn.pressed.connect(func() -> void:
		_refresh_display_mode_buttons()
		if _settings_select_tab.is_valid():
			_settings_select_tab.call(false)
		menu_buttons_box.visible = false
		credits_panel.visible = false
		settings_panel.visible = true
	)
	menu_buttons_box.add_child(settings_btn)

	var credits_btn := _make_cyber_button("CREDITS", false, 42)
	credits_btn.pressed.connect(func() -> void:
		if creator_value_label != null:
			creator_value_label.text = creator_name
		menu_buttons_box.visible = false
		settings_panel.visible = false
		credits_panel.visible = true
	)
	menu_buttons_box.add_child(credits_btn)

	var exit_btn := _make_cyber_button("EXIT GAME", false, 42)
	exit_btn.pressed.connect(_on_exit_game_pressed)
	menu_buttons_box.add_child(exit_btn)

	_build_settings_overlay()
	_build_credits_overlay()
	_build_save_profile_ui()

func _on_exit_game_pressed() -> void:
	get_tree().quit()

# ---- Save profiles: floppy-disk button (top-left of the main menu), active-profile label, Save 1/2/3 switch + delete ----
var save_profile_root: Control
var save_profile_label: Label
var save_profile_panel: PanelContainer
var save_profile_rows: VBoxContainer
var _save_delete_armed: int = 0

func _build_save_profile_ui() -> void:
	DataChips.init_profiles()
	save_profile_root = Control.new()
	save_profile_root.name = "SaveProfileRoot"
	save_profile_root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	save_profile_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	save_profile_root.visible = false
	intro_ui_root.add_child(save_profile_root)

	var btn := Button.new()
	btn.position = Vector2(18, 18)
	btn.custom_minimum_size = Vector2(62, 62)
	btn.size = Vector2(62, 62)
	btn.tooltip_text = "Save profiles"
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty_sb := StyleBoxEmpty.new()
	for sn in ["normal", "hover", "pressed", "focus"]:
		btn.add_theme_stylebox_override(sn, empty_sb)
	save_profile_root.add_child(btn)

	# Blue-gradient 3D box with a floppy disk drawn on top.
	var grad := Gradient.new()
	grad.set_color(0, Color(0.36, 0.68, 1.0))
	grad.set_color(1, Color(0.05, 0.16, 0.46))
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0.3, 0.0)
	gtex.fill_to = Vector2(0.7, 1.0)
	gtex.width = 64
	gtex.height = 64
	var art := Control.new()
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(art)
	art.draw.connect(func() -> void:
		var hov := btn.is_hovered()
		var r := Rect2(Vector2.ZERO, art.size)
		art.draw_rect(Rect2(Vector2(3, 5), r.size), Color(0, 0, 0, 0.45))
		art.draw_texture_rect(gtex, r, false, Color(1.25, 1.25, 1.25) if hov else Color.WHITE)
		art.draw_line(Vector2(1, 1), Vector2(r.size.x - 1, 1), Color(0.8, 0.93, 1.0, 0.95), 3.0)
		art.draw_line(Vector2(1, 1), Vector2(1, r.size.y - 1), Color(0.8, 0.93, 1.0, 0.95), 3.0)
		art.draw_line(Vector2(1, r.size.y - 1), Vector2(r.size.x - 1, r.size.y - 1), Color(0.01, 0.04, 0.16, 1.0), 3.0)
		art.draw_line(Vector2(r.size.x - 1, 1), Vector2(r.size.x - 1, r.size.y - 1), Color(0.01, 0.04, 0.16, 1.0), 3.0)
		# floppy disk body (clipped top-right corner), shutter, label
		var body := PackedVector2Array([Vector2(14, 12), Vector2(41, 12), Vector2(50, 21), Vector2(50, 50), Vector2(14, 50)])
		art.draw_colored_polygon(body, Color(0.07, 0.09, 0.14))
		art.draw_rect(Rect2(21, 12, 20, 13), Color(0.78, 0.82, 0.88))
		art.draw_rect(Rect2(34, 14, 4, 9), Color(0.25, 0.28, 0.34))
		art.draw_rect(Rect2(19, 31, 26, 19), Color(0.93, 0.95, 0.98))
		art.draw_rect(Rect2(22, 36, 20, 2), Color(0.55, 0.62, 0.78))
		art.draw_rect(Rect2(22, 41, 20, 2), Color(0.55, 0.62, 0.78))
	)

	save_profile_label = Label.new()
	save_profile_label.position = Vector2(90, 30)
	save_profile_label.add_theme_font_size_override("font_size", 20)
	save_profile_label.add_theme_color_override("font_color", Color(0.75, 0.93, 1.0))
	save_profile_label.add_theme_color_override("font_outline_color", Color(0.0, 0.05, 0.15))
	save_profile_label.add_theme_constant_override("outline_size", 6)
	save_profile_root.add_child(save_profile_label)

	save_profile_panel = PanelContainer.new()
	save_profile_panel.position = Vector2(18, 90)
	save_profile_panel.add_theme_stylebox_override("panel", _make_cyber_panel_style(Color(0.30, 0.62, 1.0)))
	save_profile_panel.visible = false
	save_profile_root.add_child(save_profile_panel)
	save_profile_rows = VBoxContainer.new()
	save_profile_rows.add_theme_constant_override("separation", 8)
	save_profile_panel.add_child(save_profile_rows)

	btn.pressed.connect(func() -> void:
		_save_delete_armed = 0
		save_profile_panel.visible = not save_profile_panel.visible
		_refresh_save_profile_ui()
	)
	menu_buttons_box.visibility_changed.connect(func() -> void:
		save_profile_root.visible = menu_buttons_box.visible
		if not menu_buttons_box.visible:
			save_profile_panel.visible = false
	)
	_refresh_save_profile_ui()

func _refresh_save_profile_ui() -> void:
	save_profile_label.text = "ACTIVE: SAVE %d  |  %d DATA CHIPS" % [DataChips.active_slot, DataChips.balance]
	for ch in save_profile_rows.get_children():
		ch.queue_free()
	for slot in range(1, DataChips.PROFILE_SLOT_COUNT + 1):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var is_active: bool = slot == DataChips.active_slot
		var sel := _make_cyber_button("%sSAVE %d  (%d CHIPS)" % ["> " if is_active else "", slot, DataChips.get_slot_chips(slot)], is_active, 40)
		sel.custom_minimum_size = Vector2(260, 40)
		sel.pressed.connect(func() -> void:
			DataChips.set_active_slot(slot)
			_save_delete_armed = 0
			_refresh_save_profile_ui()
		)
		row.add_child(sel)
		var del := _make_cyber_button("SURE?" if _save_delete_armed == slot else "DELETE", false, 40)
		del.custom_minimum_size = Vector2(110, 40)
		del.pressed.connect(func() -> void:
			if _save_delete_armed == slot:
				_save_delete_armed = 0
				var was_active: bool = slot == DataChips.active_slot
				DataChips.delete_slot(slot)
				if was_active:
					var relics := get_node_or_null("/root/Relics")
					if relics != null and relics.has_method("clear_run"):
						relics.call("clear_run") # no relics / run state carried over from the erased profile
			else:
				_save_delete_armed = slot
			_refresh_save_profile_ui()
		)
		row.add_child(del)
		save_profile_rows.add_child(row)

func _make_cyber_panel_style(border_col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.055, 0.105, 0.90)
	sb.border_width_left = 4
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = border_col
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 12
	sb.corner_radius_bottom_right = 4
	sb.corner_radius_bottom_left = 12
	sb.shadow_color = Color(border_col.r, border_col.g, border_col.b, 0.25)
	sb.shadow_size = 14
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 22
	sb.content_margin_bottom = 22
	return sb

func _make_cyber_button(label_text: String, primary: bool, min_height: float = 46.0) -> Button:
	var b := Button.new()
	b.text = label_text
	b.custom_minimum_size = Vector2(300, min_height)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 20 if primary else 18)

	var normal_sb := StyleBoxFlat.new()
	normal_sb.bg_color = Color(0.04, 0.075, 0.14, 0.86) if primary else Color(0.035, 0.055, 0.10, 0.82)
	normal_sb.border_width_left = 5
	normal_sb.border_width_right = 2
	normal_sb.border_width_top = 1
	normal_sb.border_width_bottom = 1
	normal_sb.border_color = Color(0.18, 0.92, 1.0, 0.95) if primary else Color(0.18, 0.85, 0.98, 0.72)
	normal_sb.corner_radius_top_right = 8
	normal_sb.corner_radius_bottom_left = 8
	normal_sb.shadow_color = Color(0.15, 0.85, 1.0, 0.22)
	normal_sb.shadow_size = 8

	var hover_sb := normal_sb.duplicate() as StyleBoxFlat
	hover_sb.bg_color = Color(0.12, 0.06, 0.18, 0.94)
	hover_sb.border_color = Color(1.0, 0.26, 0.84, 1.0)
	hover_sb.shadow_color = Color(1.0, 0.24, 0.82, 0.38)
	hover_sb.shadow_size = 14

	var disabled_sb := normal_sb.duplicate() as StyleBoxFlat
	disabled_sb.bg_color = Color(0.05, 0.06, 0.08, 0.55)
	disabled_sb.border_color = Color(0.32, 0.36, 0.42, 0.45)
	disabled_sb.shadow_size = 0

	b.add_theme_stylebox_override("normal", normal_sb)
	b.add_theme_stylebox_override("hover", hover_sb)
	b.add_theme_stylebox_override("focus", hover_sb)
	b.add_theme_stylebox_override("pressed", hover_sb)
	b.add_theme_stylebox_override("disabled", disabled_sb)
	b.add_theme_color_override("font_color", Color(0.88, 0.97, 1.0))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.82, 0.97))
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.50, 0.56, 0.65))
	return b

func _build_settings_overlay() -> void:
	settings_panel = PanelContainer.new()
	settings_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	settings_panel.offset_left = -280.0
	settings_panel.offset_top = 308.0
	settings_panel.offset_right = 280.0
	settings_panel.offset_bottom = 684.0
	settings_panel.add_theme_stylebox_override("panel", _make_cyber_panel_style(Color(0.18, 0.92, 1.0, 0.92)))
	settings_panel.visible = false
	intro_ui_root.add_child(settings_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 11)
	settings_panel.add_child(vbox)

	var title := Label.new()
	title.text = "SYSTEM SETTINGS // DISPLAY, AUDIO & CONTROLS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.24, 0.94, 1.0))
	vbox.add_child(title)

	# GENERAL / CHEATS tabs (cheat state lives in scripts/cheats.gd).
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	vbox.add_child(tabs)
	var tab_general := _make_cyber_button("GENERAL", false, 36)
	tab_general.custom_minimum_size = Vector2(160, 36)
	tabs.add_child(tab_general)
	var tab_controls := _make_cyber_button("CONTROLS", false, 36)
	tab_controls.custom_minimum_size = Vector2(160, 36)
	tabs.add_child(tab_controls)
	var tab_cheats := _make_cyber_button("CHEATS", false, 36)
	tab_cheats.custom_minimum_size = Vector2(160, 36)
	tabs.add_child(tab_cheats)
	var controls_holder := VBoxContainer.new()
	controls_holder.visible = false
	vbox.add_child(controls_holder)
	var cheats_holder := VBoxContainer.new()
	cheats_holder.visible = false
	vbox.add_child(cheats_holder)
	var general_box := VBoxContainer.new()
	general_box.add_theme_constant_override("separation", 11)
	vbox.add_child(general_box)
	var refresh_tabs := func() -> void:
		tab_cheats.text = "CHEATS  [ON]" if CheatState.any_active() else "CHEATS"
		tab_cheats.add_theme_color_override("font_color", Color(1.0, 0.35, 0.88) if CheatState.any_active() else Color(0.88, 0.97, 1.0))
		tab_general.disabled = general_box.visible
		tab_cheats.disabled = cheats_holder.visible
		tab_controls.disabled = controls_holder.visible
	_settings_select_tab = func(cheats: bool) -> void:
		general_box.visible = not cheats
		cheats_holder.visible = cheats
		controls_holder.visible = false
		if cheats:
			for c in cheats_holder.get_children():
				c.queue_free()
			cheats_holder.add_child(CheatState.make_scroll_panel(null, refresh_tabs))
		refresh_tabs.call()
	tab_general.pressed.connect(func() -> void: _settings_select_tab.call(false))
	tab_cheats.pressed.connect(func() -> void: _settings_select_tab.call(true))
	tab_controls.pressed.connect(func() -> void:
		general_box.visible = false
		cheats_holder.visible = false
		controls_holder.visible = true
		for c in controls_holder.get_children():
			c.queue_free()
		controls_holder.add_child(ControlsList.make_scroll_panel(null))
		refresh_tabs.call()
	)

	general_box.add_child(_make_display_mode_row())
	general_box.add_child(_make_audio_slider_row("MASTER VOLUME", 0))
	general_box.add_child(_make_audio_slider_row("MUSIC (TRAIN TITLE INTRO)", music_bus_idx))
	general_box.add_child(_make_audio_slider_row("SFX & OCEAN AMBIENCE", sfx_bus_idx))

	# Control scheme selector: WASD + Mouse (default) or Click to Move (right-click ground).
	var ctrl_btn := _make_cyber_button(_control_scheme_label(), false, 40)
	ctrl_btn.custom_minimum_size = Vector2(490, 40)
	ctrl_btn.pressed.connect(func() -> void:
		var next := "wasd" if _is_click_scheme() else "click"
		Engine.set_meta("infinity_train_control_scheme", next)
		ctrl_btn.text = _control_scheme_label()
	)
	general_box.add_child(ctrl_btn)

	var back_btn := _make_cyber_button("BACK TO MENU", false, 44)
	back_btn.custom_minimum_size = Vector2(490, 44)
	back_btn.pressed.connect(func() -> void:
		settings_panel.visible = false
		menu_buttons_box.visible = true
	)
	vbox.add_child(back_btn)

func _is_click_scheme() -> bool:
	return Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"

func _control_scheme_label() -> String:
	return "CONTROL SCHEME: CLICK TO MOVE (LEFT-CLICK)" if _is_click_scheme() else "CONTROL SCHEME: WASD + MOUSE"

func _make_display_mode_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var lbl := Label.new()
	lbl.text = "DISPLAY MODE"
	lbl.custom_minimum_size = Vector2(118, 36)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color(0.86, 0.93, 1.0))
	row.add_child(lbl)

	var btn_box := HBoxContainer.new()
	btn_box.add_theme_constant_override("separation", 6)
	btn_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(btn_box)

	display_mode_buttons.clear()
	var modes := [
		{"id": "Windowed", "min_w": 96.0},
		{"id": "Fullscreen", "min_w": 102.0},
		{"id": "Borderless Fullscreen", "min_w": 170.0},
	]
	for m in modes:
		var mode_id: String = m["id"]
		var mb := Button.new()
		mb.text = mode_id
		mb.custom_minimum_size = Vector2(float(m["min_w"]), 36.0)
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mb.add_theme_font_size_override("font_size", 13)
		mb.pressed.connect(func() -> void:
			_apply_display_mode(mode_id)
		)
		btn_box.add_child(mb)
		display_mode_buttons[mode_id] = mb

	_refresh_display_mode_buttons()
	return row

func _refresh_display_mode_buttons() -> void:
	for mode_id in display_mode_buttons.keys():
		var mb := display_mode_buttons[mode_id] as Button
		if mb == null:
			continue
		var is_active := (str(mode_id) == current_display_mode)

		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.14, 0.06, 0.22, 0.95) if is_active else Color(0.035, 0.06, 0.11, 0.85)
		sb.border_width_left = 4 if is_active else 2
		sb.border_width_right = 2
		sb.border_width_top = 1
		sb.border_width_bottom = 1
		sb.border_color = Color(1.0, 0.26, 0.84, 1.0) if is_active else Color(0.18, 0.85, 0.98, 0.62)
		sb.corner_radius_top_right = 6
		sb.corner_radius_bottom_left = 6
		sb.shadow_color = Color(1.0, 0.24, 0.82, 0.34) if is_active else Color(0.15, 0.85, 1.0, 0.12)
		sb.shadow_size = 10 if is_active else 4

		var hover_sb := sb.duplicate() as StyleBoxFlat
		hover_sb.bg_color = Color(0.16, 0.08, 0.25, 0.98)
		hover_sb.border_color = Color(1.0, 0.34, 0.88, 1.0)
		hover_sb.shadow_color = Color(1.0, 0.24, 0.82, 0.42)
		hover_sb.shadow_size = 12

		mb.add_theme_stylebox_override("normal", sb)
		mb.add_theme_stylebox_override("hover", hover_sb)
		mb.add_theme_stylebox_override("focus", hover_sb)
		mb.add_theme_stylebox_override("pressed", hover_sb)
		mb.add_theme_color_override("font_color", Color(1.0, 0.90, 0.99) if is_active else Color(0.84, 0.95, 1.0))
		mb.add_theme_color_override("font_hover_color", Color(1.0, 0.92, 0.99))

func _make_audio_slider_row(label_str: String, bus_index: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)

	var lbl := Label.new()
	lbl.text = label_str
	lbl.custom_minimum_size = Vector2(215, 28)
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color(0.86, 0.93, 1.0))
	row.add_child(lbl)

	var current_db := AudioServer.get_bus_volume_db(bus_index)
	var initial_val := clampf(db_to_linear(current_db), 0.0, 1.0) if current_db > -79.0 else 0.0
	var is_unmuted := not AudioServer.is_bus_mute(bus_index)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = initial_val
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(130, 28)
	row.add_child(slider)

	var mute_toggle := CheckButton.new()
	mute_toggle.text = "ON" if is_unmuted else "MUTE"
	mute_toggle.button_pressed = is_unmuted
	mute_toggle.add_theme_font_size_override("font_size", 13)
	row.add_child(mute_toggle)

	slider.value_changed.connect(func(v: float) -> void:
		var db_val := linear_to_db(v) if v > 0.0001 else -80.0
		AudioServer.set_bus_volume_db(bus_index, db_val)
		if v > 0.001 and not mute_toggle.button_pressed:
			mute_toggle.button_pressed = true
	)

	mute_toggle.toggled.connect(func(is_on: bool) -> void:
		AudioServer.set_bus_mute(bus_index, not is_on)
		mute_toggle.text = "ON" if is_on else "MUTE"
	)
	return row

func _build_credits_overlay() -> void:
	credits_panel = PanelContainer.new()
	credits_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	credits_panel.offset_left = -265.0
	credits_panel.offset_top = 315.0
	credits_panel.offset_right = 265.0
	credits_panel.offset_bottom = 670.0
	credits_panel.add_theme_stylebox_override("panel", _make_cyber_panel_style(Color(1.0, 0.26, 0.84, 0.92)))
	credits_panel.visible = false
	intro_ui_root.add_child(credits_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	credits_panel.add_child(vbox)

	var title := Label.new()
	title.text = "INFINITY TRACK // TRANSMISSION ARCHIVE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 19)
	title.add_theme_color_override("font_color", Color(1.0, 0.38, 0.88))
	vbox.add_child(title)

	var summary := Label.new()
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary.text = "A sci-fi cyberpunk mystery roguelike aboard an endless snowbound coastal train—where every car holds a new world, a new danger, and advancing time shapes your build."
	summary.add_theme_font_size_override("font_size", 15)
	summary.add_theme_color_override("font_color", Color(0.84, 0.91, 0.98))
	vbox.add_child(summary)

	var creator_header := Label.new()
	creator_header.text = "CREATED & DIRECTED BY"
	creator_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	creator_header.add_theme_font_size_override("font_size", 13)
	creator_header.add_theme_color_override("font_color", Color(0.24, 0.94, 1.0))
	vbox.add_child(creator_header)

	creator_value_label = Label.new()
	creator_value_label.text = creator_name
	creator_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	creator_value_label.add_theme_font_size_override("font_size", 26)
	creator_value_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.99))
	creator_value_label.add_theme_color_override("font_outline_color", Color(0.85, 0.18, 0.72, 0.85))
	creator_value_label.add_theme_constant_override("outline_size", 5)
	vbox.add_child(creator_value_label)

	var back_btn := _make_cyber_button("BACK TO MENU", false)
	back_btn.custom_minimum_size = Vector2(460, 46)
	back_btn.pressed.connect(func() -> void:
		credits_panel.visible = false
		menu_buttons_box.visible = true
	)
	vbox.add_child(back_btn)

func _hull_stretch() -> float:
	# Upper-hull stretch that makes the whole car hub_car_height_multiplier times as tall as the previous tall car
	# (doorway band below DOORWAY_LOCK_Y untouched, so the floor, wheels, doorway and boarding trigger keep their place).
	var upper := CLOSED_CAR_TOP_WY - DOORWAY_LOCK_Y
	var prev_h := (DOORWAY_LOCK_Y - CLOSED_CAR_BOTTOM_WY) + upper * UPPER_HULL_STRETCH
	return UPPER_HULL_STRETCH + (maxf(hub_car_height_multiplier, 0.1) - 1.0) * prev_h / upper

func _make_tall_mesh(src_mesh: Mesh) -> ArrayMesh:
	var stretch := _hull_stretch()
	var im := ImporterMesh.new()
	for s in src_mesh.get_surface_count():
		var arrays := src_mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in verts.size():
			var v := verts[i]
			var wy := -v.z
			if wy > DOORWAY_LOCK_Y:
				var excess := wy - DOORWAY_LOCK_Y
				var new_wy := DOORWAY_LOCK_Y + excess * stretch
				v.z = -new_wy
				verts[i] = v
		arrays[Mesh.ARRAY_VERTEX] = verts
		im.add_surface(src_mesh.surface_get_primitive_type(s), arrays, [], {}, src_mesh.surface_get_material(s))
	# Distance LODs so the endless line of cars stays cheap to draw far down the track
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()

func _tallify_car_instance(car_node: Node3D, use_cached_closed: bool) -> void:
	for n in car_node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		if use_cached_closed:
			if _tall_closed_mesh == null:
				# Kept across hub reloads (returning from a run) so the stretch + LODs are only built once per height
				var key := "hub_tall_closed_mesh_%d" % int(round(hub_car_height_multiplier * 1000.0))
				if Engine.has_meta(key) and Engine.get_meta(key) is ArrayMesh:
					_tall_closed_mesh = Engine.get_meta(key)
				else:
					_tall_closed_mesh = _make_tall_mesh(mi.mesh)
					Engine.set_meta(key, _tall_closed_mesh)
			mi.mesh = _tall_closed_mesh
		else:
			mi.mesh = _make_tall_mesh(mi.mesh)

# ---------------------------------------------------------------- finite station: train + platform

var _cars_north: int = 0
var _cars_south: int = 0
var platform_north_z: float = PLATFORM_CORE_NORTH_Z
var platform_south_z: float = PLATFORM_CORE_SOUTH_Z

func _compute_station_extents() -> void:
	if endless_train:
		_cars_north = maxi(endless_car_count_each_side, 1)
		_cars_south = _cars_north
	else:
		var extra := maxi(station_train_car_count, 1) - 1
		_cars_north = extra / 2
		_cars_south = extra - _cars_north
	# Platform is centred on the parked train, but always covers the shelter/bench/door core area.
	var train_center := BOARDING_CAR_Z + float(_cars_south - _cars_north) * hub_car_spacing * 0.5
	var length := maxf(station_platform_length, PLATFORM_CORE_SOUTH_Z - PLATFORM_CORE_NORTH_Z)
	platform_north_z = minf(train_center - length * 0.5, PLATFORM_CORE_NORTH_Z)
	platform_south_z = maxf(platform_north_z + length, PLATFORM_CORE_SOUTH_Z)
	platform_north_z = platform_south_z - length

func _door_z() -> float:
	return BOARDING_CAR_Z + open_door_center_offset

func _place_boarding_doorway() -> void:
	# The open boarding car and everything tied to its doorway move together with open_door_center_offset
	var dz := open_door_center_offset
	if is_zero_approx(dz):
		return
	for path in ["EndlessTrain/BoardingCar", "EndlessTrain/DoorwayPortalGlow", "EndlessTrain/DoorwayWarmBlast",
			"EndlessTrain/DoorwayWarmSpill", "BoardingTrigger"]:
		var n := get_node_or_null(path) as Node3D
		if n != null:
			n.position.z += dz

func _build_station_train() -> void:
	# Every car either side of the open boarding car is the same tall closed car (train_car_closed.glb).
	# Endless: they keep going both ways out to endless_train_view_distance, where they dissolve into the haze.
	var spacing := maxf(hub_car_spacing, 1.0)
	var south := _cars_south
	var north := _cars_north
	if endless_train:
		var span := maxi(int(ceil(endless_train_view_distance / spacing)), _cars_north)
		south = span
		north = span
	for i in range(1, south + 1):
		_spawn_closed_car(_door_z() + float(i) * spacing, i > _cars_south)
	for i in range(1, north + 1):
		_spawn_closed_car(_door_z() - float(i) * spacing, i > _cars_north)

func _build_station_platform() -> void:
	var n := platform_north_z
	var s := platform_south_z
	var length := s - n
	var cz := (n + s) * 0.5
	var plat := get_node("Platform") as StaticBody3D

	var plat_mi := plat.get_node("PlatformMesh") as MeshInstance3D
	var plat_mesh := (plat_mi.mesh as BoxMesh).duplicate() as BoxMesh
	plat_mesh.size = Vector3(PLATFORM_WIDTH, 0.9, length)
	plat_mi.mesh = plat_mesh
	plat_mi.position.z = cz

	var wall_mi := plat.get_node("PlatformSeawallFoundation") as MeshInstance3D
	var wall_mesh := (wall_mi.mesh as BoxMesh).duplicate() as BoxMesh
	wall_mesh.size = Vector3(9.5, 1.1, length + 0.2)
	wall_mi.mesh = wall_mesh
	wall_mi.position.z = cz

	_set_box_col(plat.get_node("PlatformCollider"), Vector3(PLATFORM_WIDTH, 0.9, length), cz)
	_set_box_col(plat.get_node("CoastEdgeGuardCol"), Vector3(0.4, 2.5, length), cz)
	(plat.get_node("SouthEndGuardCol") as Node3D).position.z = s + 0.1
	(plat.get_node("NorthEndGuardCol") as Node3D).position.z = n - 0.1
	# Train-side guards run from each end of the platform up to the open doorway gap (z -0.75 .. 1.25)
	var gap_s := 1.25 + open_door_center_offset
	var gap_n := -0.75 + open_door_center_offset
	var south_len := (s + 0.15) - gap_s
	_set_box_col(plat.get_node("TrainWallSouthCol"), Vector3(0.4, 3.0, south_len), gap_s + south_len * 0.5)
	var north_len := gap_n - (n - 0.15)
	_set_box_col(plat.get_node("TrainWallNorthCol"), Vector3(0.4, 3.0, north_len), gap_n - north_len * 0.5)

	_build_platform_end_lamps()
	_build_platform_end_railings()

func _build_platform_end_railings() -> void:
	# Visible steel railing across both platform ends (matches the invisible end guards)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.16, 0.18, 0.21)
	steel.metallic = 0.75
	steel.roughness = 0.38
	var root := Node3D.new()
	root.name = "PlatformEndRailings"
	add_child(root)
	var x0 := -1.55
	var x1 := 7.15
	for end_z in [platform_north_z + 0.28, platform_south_z - 0.28]:
		var posts := 6
		for i in range(posts):
			var x := lerpf(x0, x1, float(i) / float(posts - 1))
			var post := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(0.06, 1.08, 0.06)
			pm.material = steel
			post.mesh = pm
			post.position = Vector3(x, 0.54, end_z)
			root.add_child(post)
		for rail_y in [1.06, 0.58]:
			var rail := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = Vector3(x1 - x0 + 0.06, 0.05, 0.05)
			rm.material = steel
			rail.mesh = rm
			rail.position = Vector3((x0 + x1) * 0.5, rail_y, end_z)
			root.add_child(rail)

func _set_box_col(node: Node, size: Vector3, z_center: float) -> void:
	var col := node as CollisionShape3D
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	col.position.z = z_center

func _build_platform_end_lamps() -> void:
	# Plain steel lamp posts at both platform ends so the station has lit, finished ends.
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.13, 0.15, 0.18)
	steel.metallic = 0.7
	steel.roughness = 0.42
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp_mat.albedo_color = Color(1.9, 1.75, 1.45)
	var root := Node3D.new()
	root.name = "PlatformEndLamps"
	add_child(root)
	for end_z in [platform_north_z + 1.1, platform_south_z - 1.1]:
		for x in [0.2, 5.6]:
			var post := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 0.045
			pm.bottom_radius = 0.07
			pm.height = 3.6
			pm.material = steel
			post.mesh = pm
			post.position = Vector3(x, 1.8, end_z)
			root.add_child(post)
			var post_col := CollisionShape3D.new()
			var cs := CylinderShape3D.new()
			cs.radius = 0.12
			cs.height = 3.6
			post_col.shape = cs
			post_col.position = post.position
			get_node("Platform").add_child(post_col)
			var arm := MeshInstance3D.new()
			var am := BoxMesh.new()
			am.size = Vector3(0.62, 0.05, 0.08)
			am.material = steel
			arm.mesh = am
			arm.position = Vector3(x - 0.28, 3.55, end_z)
			root.add_child(arm)
			var head := MeshInstance3D.new()
			var hm := BoxMesh.new()
			hm.size = Vector3(0.34, 0.07, 0.18)
			hm.material = steel
			head.mesh = hm
			head.position = Vector3(x - 0.52, 3.52, end_z)
			root.add_child(head)
			var tube := MeshInstance3D.new()
			var tm := BoxMesh.new()
			tm.size = Vector3(0.28, 0.02, 0.12)
			tm.material = lamp_mat
			tube.mesh = tm
			tube.position = Vector3(x - 0.52, 3.475, end_z)
			tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(tube)
		var light := OmniLight3D.new()
		light.light_color = Color(0.86, 0.9, 1.0)
		light.light_energy = 0.9
		light.omni_range = 9.0
		light.position = Vector3(2.9, 3.2, end_z)
		root.add_child(light)

func _spawn_closed_car(z_pos: float, far: bool = false) -> void:
	var car := CLOSED_CAR_SCENE.instantiate() as Node3D
	_tallify_car_instance(car, true)
	car.position = Vector3(TRACK_X, CAR_Y, z_pos)
	car.rotation.y = PI * 0.5
	car.scale = Vector3.ONE * CAR_SCALE
	if far:
		car.name = "FarClosedCar"
		for n in car.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = endless_train_view_distance
			mi.visibility_range_end_margin = minf(120.0, endless_train_view_distance * 0.3)
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	train_root.add_child(car)

func _build_coastal_tracks() -> void:
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.42, 0.46, 0.52)
	rail_mat.metallic = 0.85
	rail_mat.roughness = 0.3

	var tie_mat := StandardMaterial3D.new()
	tie_mat.albedo_color = Color(0.18, 0.20, 0.24)
	tie_mat.roughness = 0.88

	# Tracks + causeway run as far as the train does (the endless train needs them out to the horizon haze)
	var half_len := maxf(220.0, (endless_train_view_distance + 15.0) if endless_train else 220.0)

	var rail_mesh := BoxMesh.new()
	rail_mesh.size = Vector3(0.12, 0.14, half_len * 2.0)
	rail_mesh.material = rail_mat

	for offset_x in [-0.75, 0.75]:
		var rail := MeshInstance3D.new()
		rail.mesh = rail_mesh
		rail.position = Vector3(TRACK_X + offset_x, -0.82, 0.0)
		train_root.add_child(rail)

	var tie_mesh := BoxMesh.new()
	tie_mesh.size = Vector3(2.4, 0.08, 0.28)
	tie_mesh.material = tie_mat
	var tie_count := int(half_len / 1.25)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tie_mesh
	mm.instance_count = tie_count * 2 + 1
	for i in range(-tie_count, tie_count + 1):
		mm.set_instance_transform(i + tie_count, Transform3D(Basis.IDENTITY, Vector3(TRACK_X, -0.90, float(i) * 1.25)))
	var ties := MultiMeshInstance3D.new()
	ties.name = "TrackTies"
	ties.multimesh = mm
	train_root.add_child(ties)

	for causeway in ["SnowyShoreline", "TrackBallast"]:
		var cmi := get_node_or_null(causeway) as MeshInstance3D
		if cmi != null and cmi.mesh is BoxMesh:
			var bm := (cmi.mesh as BoxMesh).duplicate() as BoxMesh
			bm.size.z = half_len * 2.0 + 10.0
			cmi.mesh = bm

func _build_snow_curbs() -> void:
	var step_len := 2.275
	# Ocean-side curb along the whole platform, stretched slightly so the pieces fit the length exactly
	var length := platform_south_z - platform_north_z
	var count := maxi(int(round(length / step_len)), 1)
	var side_step := length / float(count)
	var side_scale := Vector3(2.08 * side_step / step_len, 2.3, 1.75)
	for i in range(count):
		var z_c := platform_north_z + (float(i) + 0.5) * side_step
		_place_curb(Vector3(7.36, -0.43, z_c), PI * 0.5, side_scale)
	# End curbs close off both platform ends
	for i in range(4):
		var x_c := -1.72 + (float(i) + 0.5) * step_len
		_place_curb(Vector3(x_c, -0.43, platform_south_z - 0.04), 0.0, Vector3(2.08, 2.3, 1.75))
	for i in range(4):
		var x_c := -1.72 + (float(i) + 0.5) * step_len
		_place_curb(Vector3(x_c, -0.43, platform_north_z + 0.04), PI, Vector3(2.08, 2.3, 1.75))

func _place_curb(pos: Vector3, yaw: float, sc: Vector3) -> void:
	var curb := SNOW_CURB_SCENE.instantiate() as Node3D
	curb.position = pos
	curb.rotation.y = yaw
	curb.scale = sc
	curbs_root.add_child(curb)

func _build_coastal_land() -> void:
	# Snowy coastline right behind the tracks plus two capes across the water, so the station
	# sits on a real coast instead of floating in open sea. Heights come from the shader (no collision needed:
	# the player never leaves the platform).
	var land_shader := Shader.new()
	land_shader.code = """shader_type spatial;
render_mode cull_back;
uniform sampler2D snow_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wpos;
varying float land_h;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
			   mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + vec2(13.7, 7.3);
		a *= 0.5;
	}
	return v;
}
// > 0 on land, metres inland from the waterline
float land_s(vec2 p) {
	float s = -p.x - 6.9;
	// the coast only ever pulls back from the track, never over it
	s -= vnoise(p * 0.018) * 16.0 * smoothstep(35.0, 140.0, abs(p.y));
	// two rocky capes across the water, with ragged noisy outlines
	float wob = (fbm(p * 0.016) - 0.5) * 0.9;
	float c1 = 1.0 - length((p - vec2(150.0, 285.0)) / vec2(120.0, 52.0)) + wob;
	float c2 = 1.0 - length((p - vec2(120.0, -300.0)) / vec2(105.0, 48.0)) + wob;
	return max(s, max(c1, c2) * 70.0);
}
float height(vec2 p) {
	float s = land_s(p);
	float h = mix(-3.2, -0.62, smoothstep(-2.5, 5.0, s));
	float ridge = fbm(p * 0.009 + vec2(3.1, 8.7));
	// low snow bank behind the train, hills only further inland
	h += smoothstep(2.0, 18.0, s) * 2.2;
	h += smoothstep(22.0, 150.0, s) * (2.0 + ridge * ridge * 62.0);
	// keep the rail corridor below the ballast
	float corridor = 1.0 - smoothstep(3.2, 3.9, abs(p.x + 3.6));
	return mix(h, min(h, -1.05), corridor);
}
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = height(w.xz);
	float e = 2.5;
	float hx = height(w.xz + vec2(e, 0.0)) - height(w.xz - vec2(e, 0.0));
	float hz = height(w.xz + vec2(0.0, e)) - height(w.xz - vec2(0.0, e));
	VERTEX.y += h;
	NORMAL = normalize(vec3(-hx, 2.0 * e, -hz));
	land_h = h;
	wpos = vec3(w.x, h, w.z);
}
void fragment() {
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 st = texture(snow_tex, wpos.xz * 0.06).rgb;
	float n = vnoise(wpos.xz * 0.35);
	vec3 snow = mix(vec3(0.42, 0.47, 0.57), st * 0.62, 0.4) * (0.88 + 0.14 * n);
	vec3 rock = mix(vec3(0.05, 0.06, 0.075), vec3(0.10, 0.11, 0.135), n);
	float steep = 1.0 - smoothstep(0.66, 0.88, wn.y);
	float shore = 1.0 - smoothstep(-0.70, 0.30, land_h);
	vec3 col = mix(snow, rock, clamp(steep * (0.6 + 0.4 * n), 0.0, 1.0));
	col = mix(col, vec3(0.04, 0.05, 0.065), shore * 0.85);
	// night haze: distant land sinks into the dark sky
	float dist = length(wpos.xz);
	col = mix(col, vec3(0.035, 0.05, 0.085), smoothstep(60.0, 520.0, dist) * 0.7);
	ALBEDO = col;
	ROUGHNESS = mix(0.9, 0.35, shore);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = land_shader
	mat.set_shader_parameter("snow_tex", load("res://assets/hub/snow_ground_1.jpg"))
	var plane := PlaneMesh.new()
	plane.size = Vector2(1400.0, 1400.0)
	plane.subdivide_width = 280
	plane.subdivide_depth = 280
	plane.material = mat
	var land := MeshInstance3D.new()
	land.name = "CoastalLand"
	land.mesh = plane
	land.position = Vector3(-60.0, 0.0, 0.0)
	land.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Heights are added in the shader, so widen the culling box to cover the hills
	land.custom_aabb = AABB(Vector3(-700.0, -5.0, -700.0), Vector3(1400.0, 90.0, 1400.0))
	add_child(land)

func _apply_station_look() -> void:
	# The flat code-built ceiling slab + its snow cap floated above the shelter model's own snowy roof
	# (a pale floating plate in the intro shots); the model's roof already covers it. Neon tubes stay.
	for slab in ["CanopyCeilingAssembly/SolidPanelCeiling", "CanopyCeilingAssembly/RoofSnowCap"]:
		var sm := get_node_or_null(slab) as Node3D
		if sm != null:
			sm.visible = false

	# Snowfall
	if snow_particles != null:
		if hub_snowfall_rate <= 0.0:
			snow_particles.emitting = false
			snow_particles.visible = false
		else:
			snow_particles.amount = maxi(int(round(float(SNOW_BASE_AMOUNT) * hub_snowfall_rate)), 1)

	# Moon position from elevation; sky halo + ocean glint follow the same direction
	var az := MOON_AZIMUTH.normalized()
	var el := deg_to_rad(hub_moon_elevation)
	var moon_dir := Vector3(az.x * cos(el), sin(el), az.y * cos(el)).normalized()
	orange_moon.position = moon_dir * MOON_DISTANCE
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we != null and we.environment != null and we.environment.sky != null:
		var sky_mat := we.environment.sky.sky_material as ShaderMaterial
		if sky_mat != null:
			sky_mat.set_shader_parameter("moon_dir", moon_dir)
	var ocean := get_node_or_null("Ocean") as MeshInstance3D
	if ocean != null and ocean.mesh != null and ocean.mesh.surface_get_material(0) is ShaderMaterial:
		(ocean.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("moon_dir", moon_dir)

	# Canopy neon lights + boarding sign rim
	var k := maxf(hub_neon_intensity, 0.0)
	for light_name in ["StationLights/CyanCanopyNeon", "StationLights/MagentaCanopyNeon"]:
		var l := get_node_or_null(light_name) as Light3D
		if l != null:
			l.light_energy *= k
	var rim := get_node_or_null("BoardingSign3D/SignCyanRim") as MeshInstance3D
	if rim != null and rim.mesh != null and rim.mesh.surface_get_material(0) is StandardMaterial3D:
		var rm := (rim.mesh.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
		var rc := rm.albedo_color
		rm.albedo_color = Color(rc.r * k, rc.g * k, rc.b * k, rc.a)
		rim.material_override = rm

	# Boarding doorway glow
	var g := maxf(boarding_door_glow_intensity, 0.0)
	var portal := get_node_or_null("EndlessTrain/DoorwayPortalGlow") as MeshInstance3D
	if portal != null and portal.mesh != null and portal.mesh.surface_get_material(0) is StandardMaterial3D:
		var pm := (portal.mesh.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
		var pc := pm.albedo_color
		pm.albedo_color = Color(pc.r * g, pc.g * g, pc.b * g, pc.a)
		portal.material_override = pm
		portal.visible = g > 0.0
	for light_name in ["EndlessTrain/DoorwayWarmBlast", "EndlessTrain/DoorwayWarmSpill"]:
		var dl := get_node_or_null(light_name) as Light3D
		if dl != null:
			dl.light_energy *= g

func _build_canopy_neon_fixtures() -> void:
	var neon_strip_shader := Shader.new()
	neon_strip_shader.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform sampler2D kit_tex : source_color, filter_linear_mipmap;
uniform vec2 uv_min;
uniform vec2 uv_max;
uniform float energy = 1.9;
void fragment() {
	vec2 uv = mix(uv_min, uv_max, UV);
	vec3 c = texture(kit_tex, uv).rgb;
	float lum = max(c.r, max(c.g, c.b));
	float mask = smoothstep(0.14, 0.35, lum);
	ALBEDO = c * mask * energy;
	ALPHA = mask;
}
"""
	var cyan_strip_mat := ShaderMaterial.new()
	cyan_strip_mat.shader = neon_strip_shader
	cyan_strip_mat.set_shader_parameter("kit_tex", NEON_KIT_TEX)
	cyan_strip_mat.set_shader_parameter("uv_min", Vector2(0.07, 0.065))
	cyan_strip_mat.set_shader_parameter("uv_max", Vector2(0.59, 0.130))
	cyan_strip_mat.set_shader_parameter("energy", 1.85 * maxf(hub_neon_intensity, 0.0))

	var mag_strip_mat := ShaderMaterial.new()
	mag_strip_mat.shader = neon_strip_shader
	mag_strip_mat.set_shader_parameter("kit_tex", NEON_KIT_TEX)
	mag_strip_mat.set_shader_parameter("uv_min", Vector2(0.07, 0.148))
	mag_strip_mat.set_shader_parameter("uv_max", Vector2(0.59, 0.212))
	mag_strip_mat.set_shader_parameter("energy", 1.75 * maxf(hub_neon_intensity, 0.0))

	var k := maxf(hub_neon_intensity, 0.0)
	_add_neon_tube(Vector3(-0.35, -0.11, 0.72), 2.35, Color(0.28 * k, 2.35 * k, 2.7 * k), cyan_strip_mat)
	_add_neon_tube(Vector3(1.85, -0.11, 0.25), 2.15, Color(2.45 * k, 0.38 * k, 1.95 * k), mag_strip_mat)
	_add_neon_tube(Vector3(-1.65, -0.11, -0.45), 1.95, Color(2.35 * k, 0.36 * k, 1.85 * k), mag_strip_mat)
	_add_neon_tube(Vector3(1.55, -0.11, -0.82), 2.05, Color(0.26 * k, 2.2 * k, 2.55 * k), cyan_strip_mat)

func _add_neon_tube(local_pos: Vector3, length: float, core_col: Color, strip_mat: ShaderMaterial) -> void:
	var holder := Node3D.new()
	holder.position = local_pos
	canopy_assembly.add_child(holder)

	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = core_col
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.022
	cyl.bottom_radius = 0.022
	cyl.height = length
	cyl.material = core_mat
	var tube_mi := MeshInstance3D.new()
	tube_mi.mesh = cyl
	tube_mi.rotation.z = PI * 0.5
	tube_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(tube_mi)

	var q := QuadMesh.new()
	q.size = Vector2(length * 1.06, 0.22)
	q.material = strip_mat
	var q_down := MeshInstance3D.new()
	q_down.mesh = q
	q_down.rotation.x = PI * 0.5
	q_down.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(q_down)

	var bracket_mat := StandardMaterial3D.new()
	bracket_mat.albedo_color = Color(0.14, 0.16, 0.20)
	bracket_mat.metallic = 0.7
	bracket_mat.roughness = 0.4
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(0.05, 0.09, 0.06)
	bmesh.material = bracket_mat
	for bx in [-length * 0.36, length * 0.36]:
		var br := MeshInstance3D.new()
		br.mesh = bmesh
		br.position = Vector3(bx, 0.04, 0.0)
		holder.add_child(br)

func _enhance_hub_materials() -> void:
	# Full orange moon: the model's texture is blood red, so keep only its crater shading and recolour it amber-orange
	var moon_shader := Shader.new()
	moon_shader.code = """shader_type spatial;
render_mode unshaded, fog_disabled;
uniform sampler2D moon_tex : source_color, filter_linear_mipmap;
uniform bool has_tex = true;
void fragment() {
	float m = has_tex ? max(texture(moon_tex, UV).r, max(texture(moon_tex, UV).g, texture(moon_tex, UV).b)) : 0.8;
	float shade = smoothstep(0.18, 0.95, m);
	vec3 col = mix(vec3(0.55, 0.17, 0.02), vec3(1.12, 0.50, 0.13), shade);
	ALBEDO = col;
}
"""
	for n in orange_moon.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in mi.mesh.get_surface_count():
			var orig := mi.get_active_material(s)
			var m := ShaderMaterial.new()
			m.shader = moon_shader
			if orig is StandardMaterial3D and (orig as StandardMaterial3D).albedo_texture != null:
				m.set_shader_parameter("moon_tex", (orig as StandardMaterial3D).albedo_texture)
			else:
				m.set_shader_parameter("has_tex", false)
			mi.set_surface_override_material(s, m)

	var snow_roof_shader := Shader.new()
	snow_roof_shader.code = """shader_type spatial;
render_mode blend_mix, cull_back;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
			   mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float up_mask = smoothstep(0.68, 0.92, wn.y);
	float n = vnoise(wp.xz * 1.7) * 0.65 + vnoise(wp.xz * 4.8) * 0.35;
	float snow = up_mask * smoothstep(0.28, 0.72, up_mask * 0.75 + n * 0.45);
	ALBEDO = vec3(0.84, 0.89, 0.96);
	ROUGHNESS = 0.88;
	ALPHA = snow * 0.68;
}
"""
	var snow_overlay := ShaderMaterial.new()
	snow_overlay.shader = snow_roof_shader

	var selective_neon_shader := Shader.new()
	selective_neon_shader.code = """shader_type spatial;
uniform sampler2D base_tex : source_color, filter_linear_mipmap_anisotropic;
uniform float neon_boost = 1.35;
void fragment() {
	vec4 c = texture(base_tex, UV);
	ALBEDO = c.rgb;
	ROUGHNESS = 0.62;
	METALLIC = 0.22;
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float sat = (mx - mn) / max(mx, 0.001);
	float is_neon = smoothstep(0.58, 0.85, mx) * smoothstep(0.32, 0.65, sat);
	EMISSION = c.rgb * is_neon * neon_boost;
}
"""

	for group_root in [train_stop, train_root]:
		var boost := (1.15 if group_root == train_stop else 1.35) * maxf(hub_neon_intensity, 0.0)
		for n in group_root.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			for s in mi.mesh.get_surface_count():
				var orig := mi.get_active_material(s)
				if orig is StandardMaterial3D and (orig as StandardMaterial3D).albedo_texture != null:
					var sm := ShaderMaterial.new()
					sm.shader = selective_neon_shader
					sm.set_shader_parameter("base_tex", (orig as StandardMaterial3D).albedo_texture)
					sm.set_shader_parameter("neon_boost", boost)
					mi.set_surface_override_material(s, sm)
			mi.material_overlay = snow_overlay

# ---------------------------------------------------------------- station shelter (built to the concept picture)
# Replaces the look of train_stop.glb (one solid mesh, hidden here) with a compact steel canopy: square iron
# columns with arched brackets, a curved snow-covered roof on curved rafters with tie rods, cyan neon along the
# rafters and magenta along the eaves, plus a wooden bench, a red vending machine, a ticket terminal and a bin.
# Everything stays where the old model had it, so the note, vending prompt, seated pose and colliders still line up.

const SHELTER_CENTER_X := 2.8
const SHELTER_HALF_W := 4.35
const SHELTER_EAVE_Y := 3.95
const SHELTER_PEAK_Y := 4.48
const SHELTER_Z0 := -4.0
const SHELTER_Z1 := 0.4
const SHELTER_COL_X := [-0.2, 6.2]
const SHELTER_COL_Z := [-3.6, -1.0]
const BENCH_X0 := 1.36
const BENCH_X1 := 4.50
const BENCH_SEAT_TOP := 0.645
const VENDING_POS := Vector3(0.78, 0.0, -1.86)
const TERMINAL_POS := Vector3(5.12, 0.0, -1.86)
const BIN_POS := Vector3(6.5, 0.0, -2.0)

var _shelter_root: Node3D

func _roof_y(x: float) -> float:
	var u := clampf((x - SHELTER_CENTER_X) / SHELTER_HALF_W, -1.0, 1.0)
	return SHELTER_EAVE_Y + (SHELTER_PEAK_Y - SHELTER_EAVE_Y) * (1.0 - u * u)

func _mat(col: Color, metallic: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	return m

func _glow_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	return m

func _sbox(size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shelter_root.add_child(mi)
	return mi

func _scyl(radius: float, height: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 12
	cm.rings = 1
	cm.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.position = pos
	mi.rotation = rot
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shelter_root.add_child(mi)
	return mi

## Thin rod between two points (tie rods, hangers, neon tube pieces)
func _rod(a: Vector3, b: Vector3, radius: float, mat: Material, shadow: bool = true) -> MeshInstance3D:
	var mid := (a + b) * 0.5
	var mi := _scyl(radius, a.distance_to(b), mid, mat, Vector3.ZERO, shadow)
	var dir := (b - a).normalized()
	var up := Vector3.UP
	var axis := up.cross(dir)
	if axis.length() < 0.0001:
		mi.basis = Basis.IDENTITY if dir.y > 0.0 else Basis(Vector3.RIGHT, PI)
	else:
		mi.basis = Basis(axis.normalized(), acos(clampf(up.dot(dir), -1.0, 1.0)))
	return mi

## Box laid along the roof curve between x0 and x1 at depth z, offset `drop` below the roof line
func _arc_piece(x0: float, x1: float, z: float, drop: float, thick: float, depth: float, mat: Material, shadow: bool = true) -> void:
	var y0 := _roof_y(x0) - drop
	var y1 := _roof_y(x1) - drop
	var length := Vector2(x1 - x0, y1 - y0).length()
	var ang := atan2(y1 - y0, x1 - x0)
	_sbox(Vector3(length + 0.012, thick, depth), Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, z), mat, Vector3(0, 0, ang), shadow)

func _build_station_shelter() -> void:
	train_stop.visible = false
	canopy_assembly.visible = false
	_shelter_root = Node3D.new()
	_shelter_root.name = "StationShelter"
	add_child(_shelter_root)

	var k := maxf(hub_neon_intensity, 0.0)
	var iron := _mat(Color(0.17, 0.23, 0.25), 0.55, 0.48)
	var dark_iron := _mat(Color(0.10, 0.13, 0.15), 0.6, 0.45)
	var snow := _mat(Color(0.84, 0.88, 0.95), 0.0, 0.9)
	var concrete := _mat(Color(0.42, 0.43, 0.45), 0.0, 0.9)
	var cyan := _glow_mat(Color(0.20 * k, 1.45 * k, 1.65 * k))
	var magenta := _glow_mat(Color(2.0 * k, 0.32 * k, 1.55 * k))

	var roof_shader := Shader.new()
	roof_shader.code = """shader_type spatial;
render_mode cull_disabled;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float rib = 0.5 + 0.5 * sin(wp.z * 36.0);
	float seam = 1.0 - smoothstep(0.0, 0.02, abs(fract(wp.z * 0.42) - 0.5));
	vec3 steel = mix(vec3(0.12, 0.15, 0.17), vec3(0.20, 0.23, 0.26), rib);
	steel *= 1.0 - seam * 0.3;
	ALBEDO = steel;
	METALLIC = 0.55;
	ROUGHNESS = 0.5;
}
"""
	var roof_mat := ShaderMaterial.new()
	roof_mat.shader = roof_shader

	var x_left := SHELTER_CENTER_X - SHELTER_HALF_W
	var x_right := SHELTER_CENTER_X + SHELTER_HALF_W
	var depth := SHELTER_Z1 - SHELTER_Z0
	var zc := (SHELTER_Z0 + SHELTER_Z1) * 0.5
	var segs := 14
	var seg_w := (x_right - x_left) / float(segs)

	# Curved roof sheet + snow blanket on top (snow stops a little short of the edges)
	for i in segs:
		var x0 := x_left + float(i) * seg_w
		var x1 := x0 + seg_w
		_arc_piece(x0, x1, zc, 0.0, 0.05, depth, roof_mat)
		var sx0 := maxf(x0, x_left + 0.08)
		var sx1 := minf(x1, x_right - 0.08)
		_arc_piece(sx0, sx1, zc, -0.075, 0.10, depth - 0.14, snow, false)

	# Eave gutters with magenta neon underneath, front/back edge fascia
	for ex in [x_left + 0.04, x_right - 0.04]:
		var ey := _roof_y(ex)
		_sbox(Vector3(0.10, 0.14, depth + 0.04), Vector3(ex, ey - 0.06, zc), dark_iron)
		_scyl(0.022, depth - 0.3, Vector3(ex + (0.16 if ex < SHELTER_CENTER_X else -0.16), ey - 0.2, zc), magenta, Vector3(PI * 0.5, 0, 0), false)

	# Curved rafters at the column lines and both roof ends; cyan neon along the middle ones
	var rafter_z := [SHELTER_Z0 + 0.06, SHELTER_COL_Z[0], (SHELTER_COL_Z[0] + SHELTER_COL_Z[1]) * 0.5, SHELTER_COL_Z[1], SHELTER_Z1 - 0.06]
	for rz in rafter_z:
		for i in segs:
			var x0 := x_left + float(i) * seg_w
			_arc_piece(x0, x0 + seg_w, rz, 0.10, 0.13, 0.08, iron)
	for rz in [(SHELTER_COL_Z[0] + SHELTER_COL_Z[1]) * 0.5, SHELTER_Z1 - 0.30, SHELTER_Z0 + 0.30]:
		var tube_segs := 10
		var tx0 := x_left + 0.5
		var tx1 := x_right - 0.5
		for i in tube_segs:
			var a := tx0 + (tx1 - tx0) * float(i) / float(tube_segs)
			var b := tx0 + (tx1 - tx0) * float(i + 1) / float(tube_segs)
			_rod(Vector3(a, _roof_y(a) - 0.25, rz), Vector3(b, _roof_y(b) - 0.25, rz), 0.02, cyan, false)
		# small brackets holding the tube
		for bx in [tx0 + 0.6, SHELTER_CENTER_X, tx1 - 0.6]:
			_rod(Vector3(bx, _roof_y(bx) - 0.05, rz), Vector3(bx, _roof_y(bx) - 0.25, rz), 0.008, dark_iron, false)

	# Longitudinal purlins over the column rows and along the ridge
	for px in [SHELTER_COL_X[0], SHELTER_CENTER_X, SHELTER_COL_X[1]]:
		_sbox(Vector3(0.10, 0.12, depth - 0.04), Vector3(px, _roof_y(px) - 0.13, zc), iron)

	# Diagonal tie rods under the roof (X bracing in each bay, like the picture's roof trusses)
	var bays := [[SHELTER_Z0 + 0.06, SHELTER_COL_Z[0]], [SHELTER_COL_Z[0], SHELTER_COL_Z[1]], [SHELTER_COL_Z[1], SHELTER_Z1 - 0.06]]
	for bay in bays:
		var za: float = bay[0]
		var zb: float = bay[1]
		if zb - za < 0.8:
			continue
		for span in [[x_left + 0.3, SHELTER_CENTER_X], [SHELTER_CENTER_X, x_right - 0.3]]:
			var xa: float = span[0]
			var xb: float = span[1]
			_rod(Vector3(xa, _roof_y(xa) - 0.16, za), Vector3(xb, _roof_y(xb) - 0.16, zb), 0.012, dark_iron, false)
			_rod(Vector3(xa, _roof_y(xa) - 0.16, zb), Vector3(xb, _roof_y(xb) - 0.16, za), 0.012, dark_iron, false)

	# Square iron columns with concrete footings, snow on the footings and arched brackets up to the rafters
	var plat := get_node("Platform") as StaticBody3D
	for cx in SHELTER_COL_X:
		for cz in SHELTER_COL_Z:
			var top := _roof_y(cx) - 0.16
			_sbox(Vector3(0.17, top, 0.17), Vector3(cx, top * 0.5, cz), iron)
			_sbox(Vector3(0.42, 0.34, 0.42), Vector3(cx, 0.17, cz), concrete)
			_sbox(Vector3(0.40, 0.05, 0.40), Vector3(cx, 0.36, cz), snow, Vector3.ZERO, false)
			_sbox(Vector3(0.24, 0.06, 0.24), Vector3(cx, top - 0.03, cz), dark_iron)
			for s in [-1.0, 1.0]:
				_build_arched_bracket(Vector3(cx, top, cz), s, 0.75, iron)
			var col := CollisionShape3D.new()
			var cs := BoxShape3D.new()
			cs.size = Vector3(0.42, 3.6, 0.42)
			col.shape = cs
			col.position = Vector3(cx, 1.8, cz)
			plat.add_child(col)
	# Junction box + conduit on the train-side column, as in the picture
	var box_mat := _mat(Color(0.33, 0.35, 0.36), 0.3, 0.6)
	var jb_x: float = SHELTER_COL_X[0]
	var jb_z: float = SHELTER_COL_Z[0]
	_sbox(Vector3(0.30, 0.40, 0.14), Vector3(jb_x + 0.16, 1.45, jb_z + 0.0), box_mat).rotation.y = PI * 0.5
	_sbox(Vector3(0.26, 0.04, 0.12), Vector3(jb_x + 0.16, 1.67, jb_z), snow, Vector3.ZERO, false)
	_rod(Vector3(jb_x + 0.12, 1.66, jb_z + 0.05), Vector3(jb_x + 0.12, _roof_y(jb_x) - 0.2, jb_z + 0.05), 0.018, dark_iron)

	# Hangers for the CAR 999 - BOARDING sign
	var sign_node := get_node_or_null("BoardingSign3D") as Node3D
	if sign_node != null:
		var sp := sign_node.position
		for hx in [sp.x - 0.75, sp.x + 0.75]:
			_rod(Vector3(hx, sp.y + 0.27, sp.z), Vector3(hx, _roof_y(hx) - 0.12, sp.z), 0.012, dark_iron, false)

	_build_station_bench()
	_build_station_vending_machine()
	_build_station_terminal()
	_build_station_bin()

	# Colliders now hug the new vending machine and terminal instead of the old model's posts
	_resize_col(plat.get_node("VendingPillarCol"), Vector3(1.0, 2.0, 0.86), Vector3(VENDING_POS.x, 1.0, VENDING_POS.z))
	_resize_col(plat.get_node("ConsolePillarCol"), Vector3(0.75, 1.6, 0.6), Vector3(TERMINAL_POS.x, 0.8, TERMINAL_POS.z))
	var bin_col := CollisionShape3D.new()
	var bcs := CylinderShape3D.new()
	bcs.radius = 0.26
	bcs.height = 0.9
	bin_col.shape = bcs
	bin_col.position = Vector3(BIN_POS.x, 0.45, BIN_POS.z)
	plat.add_child(bin_col)
	_merge_shelter_meshes()

## Bakes the hundreds of small shelter pieces into one mesh per material/shadow setting (keeps draw calls low)
func _merge_shelter_meshes() -> void:
	var groups := {}
	var mats := {}
	for n in _shelter_root.get_children():
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var mat: Material = mi.mesh.surface_get_material(0)
		var mkey := str(mat.get_instance_id())
		if mat is StandardMaterial3D:
			var sm := mat as StandardMaterial3D
			mkey = "%s|%s|%s|%d" % [str(sm.albedo_color), str(sm.metallic), str(sm.roughness), sm.shading_mode]
		var key := mkey + ("|s" if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else "|n")
		if not groups.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[key] = st
			mats[key] = mat
		(groups[key] as SurfaceTool).append_from(mi.mesh, 0, mi.transform)
		mi.queue_free()
	for key in groups.keys():
		var out := MeshInstance3D.new()
		out.mesh = (groups[key] as SurfaceTool).commit()
		out.mesh.surface_set_material(0, mats[key])
		if str(key).ends_with("|n"):
			out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shelter_root.add_child(out)

func _resize_col(node: Node, size: Vector3, pos: Vector3) -> void:
	var col := node as CollisionShape3D
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	col.position = pos

func _build_arched_bracket(top: Vector3, side: float, r: float, mat: Material) -> void:
	# Quarter circle from the column (r below its top) out to the rafter (r out from the column)
	var center := Vector3(top.x + side * r, top.y - r, top.z)
	var steps := 7
	var prev := Vector3.ZERO
	for i in steps + 1:
		var t := float(i) / float(steps)
		var ang := lerpf(PI, PI * 0.5, t)
		var p := Vector3(center.x + side * cos(ang) * r, center.y + sin(ang) * r, center.z)
		if i > 0:
			_rod(prev, p, 0.022, mat)
		prev = p
	# small ring ornament in the bracket's corner, like the cast-iron spandrels in the picture
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.07
	tm.outer_radius = 0.095
	tm.rings = 16
	tm.ring_segments = 6
	tm.material = mat
	ring.mesh = tm
	ring.position = Vector3(top.x + side * r * 0.32, top.y - r * 0.32, top.z)
	ring.rotation = Vector3(PI * 0.5, 0, 0)
	_shelter_root.add_child(ring)

func _build_station_bench() -> void:
	var wood := _mat(Color(0.40, 0.25, 0.14), 0.0, 0.72)
	var wood_dark := _mat(Color(0.30, 0.18, 0.10), 0.0, 0.75)
	var cast := _mat(Color(0.09, 0.10, 0.11), 0.65, 0.45)
	var snow := _mat(Color(0.84, 0.88, 0.95), 0.0, 0.9)
	var length := BENCH_X1 - BENCH_X0
	var cx := (BENCH_X0 + BENCH_X1) * 0.5
	# seat slats (front edge toward +z, where Space Nomad sits)
	var slat_z := [-1.44, -1.60, -1.76, -1.92, -2.08]
	for i in slat_z.size():
		_sbox(Vector3(length, 0.035, 0.13), Vector3(cx, BENCH_SEAT_TOP - 0.0175, slat_z[i]), wood if i % 2 == 0 else wood_dark)
	# backrest slats, leaning back a little
	for i in 3:
		var by := 0.80 + float(i) * 0.15
		_sbox(Vector3(length, 0.11, 0.03), Vector3(cx, by, -2.20 - float(i) * 0.025), wood if i % 2 == 0 else wood_dark, Vector3(-0.16, 0, 0))
	# snow along the back of the seat and on top of the backrest (leaves the note spot and seat front clear)
	_sbox(Vector3(length - 0.3, 0.025, 0.10), Vector3(cx, BENCH_SEAT_TOP + 0.012, -2.07), snow, Vector3.ZERO, false)
	_sbox(Vector3(length - 0.1, 0.03, 0.06), Vector3(cx, 1.135, -2.255), snow, Vector3.ZERO, false)
	# cast-iron end frames: front leg, rear leg rising into the backrest, armrest
	for ex in [BENCH_X0 + 0.08, cx, BENCH_X1 - 0.08]:
		_sbox(Vector3(0.06, BENCH_SEAT_TOP - 0.035, 0.06), Vector3(ex, (BENCH_SEAT_TOP - 0.035) * 0.5, -1.46), cast)
		_rod(Vector3(ex, 0.0, -2.12), Vector3(ex, 1.16, -2.30), 0.03, cast)
		_sbox(Vector3(0.06, 0.05, 0.86), Vector3(ex, BENCH_SEAT_TOP - 0.06, -1.80), cast)
		if ex != cx:
			_sbox(Vector3(0.07, 0.05, 0.62), Vector3(ex, 0.86, -1.72), cast)
			_rod(Vector3(ex, BENCH_SEAT_TOP, -1.46), Vector3(ex, 0.86, -1.46), 0.025, cast)

func _build_station_vending_machine() -> void:
	var body := _mat(Color(0.42, 0.08, 0.10), 0.45, 0.4)
	var trim := _mat(Color(0.16, 0.05, 0.06), 0.5, 0.45)
	var dark := _mat(Color(0.04, 0.04, 0.05), 0.3, 0.5)
	var snow := _mat(Color(0.84, 0.88, 0.95), 0.0, 0.9)
	var p := VENDING_POS
	var w := 0.92
	var h := 1.88
	var d := 0.78
	var front := p.z + d * 0.5
	_sbox(Vector3(w, h, d), Vector3(p.x, h * 0.5 + 0.04, p.z), body)
	_sbox(Vector3(w + 0.04, 0.06, d + 0.04), Vector3(p.x, 0.03, p.z), trim)
	_sbox(Vector3(w + 0.02, 0.07, d + 0.02), Vector3(p.x, h + 0.075, p.z), snow, Vector3.ZERO, false)
	# lit display window with rows of drinks (left 2/3 of the front)
	var shelf_shader := Shader.new()
	shelf_shader.code = """shader_type spatial;
render_mode unshaded;
uniform float glow = 1.0;
float h11(float n) { return fract(sin(n * 127.1) * 43758.5453); }
void fragment() {
	vec2 uv = UV;
	float rows = 5.0;
	float cols = 6.0;
	vec2 g = vec2(uv.x * cols, uv.y * rows);
	vec2 cell = floor(g);
	vec2 f = fract(g);
	float id = cell.x + cell.y * 17.0;
	vec3 can_col = vec3(0.5 + 0.5 * cos(6.2831 * (h11(id) + vec3(0.0, 0.33, 0.67))));
	float can = step(0.22, f.x) * step(f.x, 0.78) * step(0.12, f.y) * step(f.y, 0.86);
	float shelf = smoothstep(0.92, 0.97, f.y);
	vec3 back = vec3(0.80, 0.92, 1.0) * 0.55;
	vec3 col = mix(back, can_col * 0.9 + 0.1, can);
	col = mix(col, vec3(0.25, 0.28, 0.3), shelf);
	ALBEDO = col * glow * 1.4;
}
"""
	var shelf_mat := ShaderMaterial.new()
	shelf_mat.shader = shelf_shader
	var win := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.56, 1.05)
	q.material = shelf_mat
	win.mesh = q
	win.position = Vector3(p.x - 0.12, 1.30, front + 0.006)
	win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shelter_root.add_child(win)
	_sbox(Vector3(0.62, 1.11, 0.02), Vector3(p.x - 0.12, 1.30, front - 0.004), trim)
	# control strip: coin slot, buttons, small screen
	var strip_x := p.x + 0.30
	_sbox(Vector3(0.22, 1.05, 0.02), Vector3(strip_x, 1.30, front + 0.004), dark)
	_sbox(Vector3(0.12, 0.07, 0.01), Vector3(strip_x, 1.62, front + 0.016), _glow_mat(Color(0.3, 1.6, 1.2)))
	for i in 4:
		_sbox(Vector3(0.05, 0.035, 0.015), Vector3(strip_x, 1.46 - float(i) * 0.09, front + 0.016), _glow_mat(Color(1.6, 0.9, 0.3)))
	_sbox(Vector3(0.04, 0.10, 0.015), Vector3(strip_x, 1.0, front + 0.016), _mat(Color(0.6, 0.6, 0.62), 0.9, 0.3))
	# dispense flap
	_sbox(Vector3(0.56, 0.20, 0.03), Vector3(p.x - 0.12, 0.42, front + 0.006), dark)
	# back: service panel with vent slats (seen from the north end of the platform)
	var back := p.z - d * 0.5
	_sbox(Vector3(w - 0.16, h - 0.4, 0.02), Vector3(p.x, h * 0.5 + 0.1, back - 0.006), trim)
	for i in 6:
		_sbox(Vector3(w - 0.36, 0.035, 0.03), Vector3(p.x, 0.35 + float(i) * 0.07, back - 0.012), dark)
	# side stripe
	for sx in [p.x - w * 0.5 - 0.004, p.x + w * 0.5 + 0.004]:
		_sbox(Vector3(0.01, 0.06, d - 0.1), Vector3(sx, 1.86, p.z), _mat(Color(0.85, 0.82, 0.78), 0.2, 0.5))
	# warm spill light from the window
	var light := OmniLight3D.new()
	light.light_color = Color(0.85, 0.93, 1.0)
	light.light_energy = 0.55
	light.omni_range = 2.6
	light.position = Vector3(p.x - 0.1, 1.3, front + 0.45)
	_shelter_root.add_child(light)

func _build_station_terminal() -> void:
	var shell := _mat(Color(0.30, 0.33, 0.35), 0.5, 0.45)
	var dark := _mat(Color(0.06, 0.07, 0.08), 0.4, 0.5)
	var snow := _mat(Color(0.84, 0.88, 0.95), 0.0, 0.9)
	var p := TERMINAL_POS
	# pedestal and head, screen tilted toward the platform (+z)
	_sbox(Vector3(0.34, 0.92, 0.32), Vector3(p.x, 0.46, p.z), shell)
	_sbox(Vector3(0.46, 0.05, 0.40), Vector3(p.x, 0.02, p.z), dark)
	var head_y := 1.22
	_sbox(Vector3(0.56, 0.62, 0.42), Vector3(p.x, head_y, p.z), shell)
	_sbox(Vector3(0.58, 0.06, 0.44), Vector3(p.x, head_y + 0.34, p.z), snow, Vector3.ZERO, false)
	var front := p.z + 0.21
	_sbox(Vector3(0.44, 0.32, 0.02), Vector3(p.x, head_y + 0.08, front + 0.002), dark)
	_sbox(Vector3(0.38, 0.26, 0.01), Vector3(p.x, head_y + 0.08, front + 0.014), _glow_mat(Color(0.25, 1.5, 1.7)))
	# keypad shelf with keys and a red/orange button pair
	_sbox(Vector3(0.48, 0.05, 0.16), Vector3(p.x, head_y - 0.26, front + 0.06), dark, Vector3(0.35, 0, 0))
	for r in 3:
		for c in 4:
			_sbox(Vector3(0.05, 0.015, 0.035), Vector3(p.x - 0.12 + float(c) * 0.06, head_y - 0.235 + float(r) * 0.0, front + 0.02 + float(r) * 0.045), _mat(Color(0.55, 0.58, 0.6), 0.6, 0.35), Vector3(0.35, 0, 0))
	_sbox(Vector3(0.06, 0.02, 0.05), Vector3(p.x + 0.16, head_y - 0.225, front + 0.06), _glow_mat(Color(1.8, 0.35, 0.15)), Vector3(0.35, 0, 0))
	# ticket slot
	_sbox(Vector3(0.18, 0.02, 0.02), Vector3(p.x, 0.70, p.z + 0.165), dark)
	# back: hinged service door with a lock
	_sbox(Vector3(0.40, 0.48, 0.02), Vector3(p.x, head_y, p.z - 0.215), dark)
	_sbox(Vector3(0.04, 0.04, 0.02), Vector3(p.x + 0.13, head_y, p.z - 0.23), _mat(Color(0.6, 0.6, 0.62), 0.9, 0.3))
	_sbox(Vector3(0.22, 0.6, 0.02), Vector3(p.x, 0.5, p.z - 0.165), dark)

func _build_station_bin() -> void:
	var metal := _mat(Color(0.22, 0.25, 0.27), 0.55, 0.5)
	var snow := _mat(Color(0.84, 0.88, 0.95), 0.0, 0.9)
	var p := BIN_POS
	_scyl(0.22, 0.78, Vector3(p.x, 0.39, p.z), metal)
	_scyl(0.24, 0.06, Vector3(p.x, 0.81, p.z), metal)
	_scyl(0.20, 0.05, Vector3(p.x, 0.86, p.z), snow, Vector3.ZERO, false)

func _process(delta: float) -> void:
	match state:
		HubState.INTRO_BUILDUP:
			var t := _get_synced_intro_time(delta)
			if t >= beat_drop_time:
				_trigger_beat_drop_menu(false)
			else:
				_evaluate_intro_buildup(t)
			if snow_particles:
				snow_particles.global_position = Vector3(intro_camera.global_position.x, 9.0, intro_camera.global_position.z - 6.0)
		HubState.MAIN_MENU:
			_update_menu_orbit_camera(delta)
			_update_logo_animation_and_bounce(delta)
			if snow_particles:
				snow_particles.global_position = Vector3(1.8, 9.0, 1.5)
		HubState.TRANSITION_TO_PLAY:
			_update_play_camera_glide(delta)
			if snow_particles and player:
				snow_particles.global_position = Vector3(player.global_position.x, 9.0, player.global_position.z)
		HubState.GAMEPLAY:
			if snow_particles and player:
				snow_particles.global_position = Vector3(player.global_position.x, 9.0, player.global_position.z)
			if not is_boarding and player:
				var dist := player.global_position.distance_to(boarding_trigger.global_position)
				hint_label.visible = dist < 4.5

func _input(event: InputEvent) -> void:
	if state == HubState.INTRO_BUILDUP:
		var should_skip := false
		if event is InputEventKey and event.pressed and not event.echo:
			should_skip = true
		elif event is InputEventMouseButton and event.pressed:
			should_skip = true
		if should_skip:
			get_viewport().set_input_as_handled()
			_trigger_beat_drop_menu(true)

func _unhandled_input(event: InputEvent) -> void:
	if state == HubState.GAMEPLAY and is_boarding and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R or event.keycode == KEY_SPACE or event.keycode == KEY_ENTER:
			_reset_to_hub()

func _on_boarding_body_entered(body: Node3D) -> void:
	if state != HubState.GAMEPLAY or is_boarding or body != player:
		return
	is_boarding = true
	hint_label.visible = false
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	emit_signal("run_boarding_triggered")

	var fade_dur := maxf(boarding_transition_delay, 0.1)
	if ocean_player != null and ocean_player.playing:
		var start_ocean_lin := db_to_linear(ocean_player.volume_db)
		var otw := create_tween()
		otw.tween_method(func(u: float) -> void:
			var lin := start_ocean_lin * (1.0 - u)
			ocean_player.volume_db = linear_to_db(lin) if lin > 0.0001 else -80.0
		, 0.0, 1.0, fade_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	var tw := create_tween()
	tw.tween_property(flash_rect, "color:a", 1.0, fade_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		if next_run_scene_path != "" and ResourceLoader.exists(next_run_scene_path):
			SkyrimLoadingViewer.change_scene(next_run_scene_path) # 3D loading viewer while the run loads
		else:
			status_label.visible = true
	)

func _reset_to_hub() -> void:
	status_label.visible = false
	player.global_position = PLAY_STAND_POS
	var cam_pivot := player.get_node_or_null("CameraPivot") as Node3D
	if cam_pivot:
		cam_pivot.rotation = Vector3(PLAY_START_CAM_PITCH, PLAY_START_CAM_YAW, 0.0)
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", true, true)
	_resume_ocean_ambience(0.4)
	var tw := create_tween()
	tw.tween_property(flash_rect, "color:a", 0.0, 0.4)
	tw.tween_callback(func() -> void:
		is_boarding = false
	)
