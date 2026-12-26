extends Node
## Autoload "BossMusic". Looping boss theme on the "Music" bus.
##   BossMusic.play()      - call when a boss fight starts (safe to call repeatedly)
##   BossMusic.stop()      - call when the boss dies (fades out; stop(0.0) cuts instantly)
## It also stops itself if the scene that started it is left (exit portal, death/restart, back to hub).
## It also creates the Music/SFX buses early and remembers Master/Music/SFX volume + mute in user://audio_settings.cfg
## (the hub and pause-menu sliders just set the bus volumes; this node notices the change and saves it).

const TRACK_PATH := "res://Music/Boss Track 1.mp3"
const SHOP_TRACK_PATH := "res://Music/West Coast 3.mp3"
const SETTINGS_PATH := "user://audio_settings.cfg"
const BUS_NAMES := ["Master", "Music", "SFX"]
const PlayerHealth := preload("res://scripts/player_health.gd")

var _player: AudioStreamPlayer
var _streams := {}
var _scene_owner: Node
var _fade: Tween
var _last_state := ""
## Seconds the track takes to fade out once the scene that started it begins leaving (its is_exiting turns true, e.g. the
## Station Shop's EXIT). Keep it shorter than the car's exit flash: the loading viewer pauses the tree right after the
## flash, and a track that is still fading then is cut (see _notification) so it can never pick up again in the next car.
@export var leave_fade_time: float = 0.5
var _leaving := false

func _ready() -> void:
	for n in ["Music", "SFX"]:
		if AudioServer.get_bus_index(n) == -1:
			AudioServer.add_bus()
			var i := AudioServer.get_bus_count() - 1
			AudioServer.set_bus_name(i, n)
			AudioServer.set_bus_send(i, "Master")
	_load_settings()
	_last_state = _state_string()
	_player = AudioStreamPlayer.new()
	_player.bus = &"Music"
	add_child(_player)
	# Ambient songs for the normal (non-boss, non-shop) cars; see car_ambient_music.gd.
	var ambient: Node = preload("res://scripts/car_ambient_music.gd").new()
	ambient.name = "CarAmbientMusic"
	add_child(ambient)

func play() -> void:
	play_track(TRACK_PATH)

## Shop car helper: BossMusic.play_shop() / BossMusic.stop().
func play_shop() -> void:
	play_track(SHOP_TRACK_PATH, true)

## room_song = true starts it car_ambient_music.gd ROOM_MUSIC_START_AT seconds in (room songs); boss themes start at 0.
func play_track(path: String, room_song: bool = false) -> void:
	if not _streams.has(path):
		_streams[path] = _load_track(path)
	var _stream: AudioStream = _streams[path]
	if _stream == null:
		push_warning("BossMusic: could not load " + path)
		return
	_scene_owner = get_tree().current_scene
	_leaving = false
	if _fade != null:
		_fade.kill()
	if _player.playing and _player.stream == _stream:
		_player.volume_db = 0.0
		return
	_player.stream = _stream
	_player.volume_db = 0.0
	_player.play(preload("res://scripts/car_ambient_music.gd").room_start(_stream) if room_song else 0.0)

func stop(fade_time: float = 1.5) -> void:
	_scene_owner = null
	if _player == null:
		return
	if not _player.playing:
		# Not audible, but it may only be paused with the tree: drop it so it cannot pick up again later.
		if _fade != null:
			_fade.kill()
		_player.stop()
		return
	if _fade != null:
		_fade.kill()
	if fade_time <= 0.0:
		_player.stop()
		return
	_fade = create_tween()
	_fade.tween_property(_player, "volume_db", -60.0, fade_time)
	_fade.tween_callback(_player.stop)

func is_playing() -> bool:
	return _player != null and _player.playing

func _notification(what: int) -> void:
	# The tree got paused (loading viewer, pause menu) while the leave fade was still running. The fade would freeze with
	# the tree and the track would come back when the next car unpauses, so cut it here.
	if what == NOTIFICATION_PAUSED and _leaving:
		_leaving = false
		if _fade != null:
			_fade.kill()
		if _player != null:
			_player.stop()

func _process(_delta: float) -> void:
	# The scene that started the track is leaving (EXIT taken) -> fade out now, while the tree still runs. The loading
	# viewer pauses the tree next; a track left playing would only be paused and would start again in the next car.
	if _scene_owner != null and is_instance_valid(_scene_owner) and _player != null and _player.playing:
		var exiting = _scene_owner.get("is_exiting")
		if exiting is bool and exiting:
			stop(leave_fade_time)
			_leaving = true
	# Left the scene that started the fight -> fade out.
	if _scene_owner != null and (not is_instance_valid(_scene_owner) or get_tree().current_scene != _scene_owner):
		stop(0.6)
	# Player died -> drop the fight/shop track so the normal music is heard again.
	if _player != null and _player.playing and PlayerHealth.is_dead and (_fade == null or not _fade.is_valid()):
		stop(0.4)
	var s := _state_string()
	if s != _last_state:
		_last_state = s
		_save_settings()

func _load_track(path: String) -> AudioStream:
	var res = load(path) if ResourceLoader.exists(path) else null
	var s := res as AudioStreamMP3
	if s != null:
		s = s.duplicate() as AudioStreamMP3
	else:
		# No .import file for the mp3: read it at runtime.
		var bytes := FileAccess.get_file_as_bytes(path)
		if bytes.size() == 0:
			return null
		s = AudioStreamMP3.new()
		s.data = bytes
	s.loop = true
	return s

func _state_string() -> String:
	var parts := PackedStringArray()
	for n in BUS_NAMES:
		var i := AudioServer.get_bus_index(n)
		if i != -1:
			parts.append("%s:%.3f:%s" % [n, AudioServer.get_bus_volume_db(i), AudioServer.is_bus_mute(i)])
	return ",".join(parts)

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	for n in BUS_NAMES:
		var i := AudioServer.get_bus_index(n)
		if i != -1:
			cfg.set_value("audio", n + "_db", AudioServer.get_bus_volume_db(i))
			cfg.set_value("audio", n + "_mute", AudioServer.is_bus_mute(i))
	cfg.save(SETTINGS_PATH)

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	for n in BUS_NAMES:
		var i := AudioServer.get_bus_index(n)
		if i != -1:
			AudioServer.set_bus_volume_db(i, float(cfg.get_value("audio", n + "_db", AudioServer.get_bus_volume_db(i))))
			AudioServer.set_bus_mute(i, bool(cfg.get_value("audio", n + "_mute", false)))
