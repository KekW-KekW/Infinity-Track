extends Node
## Ambient music for the normal train cars. Created by the BossMusic autoload (boss_music.gd), so no scene or car script edits.
## Every time a normal car is entered, one random song from AMBIENT_SONGS starts looping on the "Music" bus.
##   Normal car = a scene in RunManager.car_pool that is not a Boss Car (boss_car_scene / extra_boss_scenes) and not the
##   Station Shop (ShopManager.shop_car_scene), plus the tutorial car when PLAY_IN_TUTORIAL_CAR is true.
##   Cars in SKIP_CARS keep their own music (the Pirate Map car plays "The Perimeter Breach").
## The player node is put inside the car scene itself, so it goes away with the car, and the death screen fades it out
## like every other level sound (health_hud.gd). It pauses while BossMusic plays a fight theme (mini-bosses in normal
## cars) and picks up again when the fight ends. It fades out when the car's EXIT is taken.

## Add more songs here (res:// paths). One is picked at random per car, never the same one twice in a row when there are more.
const AMBIENT_SONGS: PackedStringArray = [
	"res://songs/Subterranean Transit.mp3",
]
## Cars that already have their own level song.
const SKIP_CARS: PackedStringArray = [
	"res://scenes/island_car_1.tscn",
]
const TUTORIAL_CAR := "res://scenes/level_plane_1.tscn"
const PLAY_IN_TUTORIAL_CAR := true
## Every room song starts this many seconds into its track: these ambient songs, the Pirate Map song (island_car_1.gd)
## and the shop song (BossMusic.play_shop). Boss fight themes still start from the top. A song shorter than this starts at 0.
const ROOM_MUSIC_START_AT := 20.0
## Loudness of the ambient songs on the Music bus (0 = same as the other tracks; the Music slider still applies).
const VOLUME_DB := -4.0
const FADE_IN := 2.0
const FADE_OUT := 1.0
const PLAYER_NAME := "AmbientCarMusic"

const PlayerHealth := preload("res://scripts/player_health.gd")

var _streams := {}
var _last_song := ""
var _scene: Node
var _player: AudioStreamPlayer
var _fading_out := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func _process(_delta: float) -> void:
	var scene := get_tree().current_scene
	if scene != _scene:
		_scene = scene
		_player = null
		_fading_out = false
		if scene != null and _is_normal_car(scene.scene_file_path):
			_start(scene)
	if _player == null or not is_instance_valid(_player) or _fading_out:
		return
	if PlayerHealth.is_dead:
		_fading_out = true # health_hud.gd fades every scene player out for the death song
		return
	var exiting = _scene.get("is_exiting")
	if exiting is bool and exiting:
		_fading_out = true
		var tw := _player.create_tween()
		tw.tween_property(_player, "volume_db", -60.0, FADE_OUT)
		tw.tween_callback(_player.stop)
		return
	var boss_music := get_parent()
	_player.stream_paused = boss_music != null and boss_music.has_method("is_playing") and boss_music.is_playing()


func _is_normal_car(path: String) -> bool:
	if path == "" or SKIP_CARS.has(path):
		return false
	if path == TUTORIAL_CAR:
		return PLAY_IN_TUTORIAL_CAR
	var rm := get_node_or_null("/root/RunManager")
	if rm == null:
		return false
	var pool: Array = rm.get("car_pool")
	if not pool.has(path):
		return false
	if path == str(rm.get("boss_car_scene")) or (rm.get("extra_boss_scenes") as Array).has(path):
		return false
	var sm := get_node_or_null("/root/ShopManager")
	if sm != null and path == str(sm.get("shop_car_scene")):
		return false
	return true


func _start(scene: Node) -> void:
	var choices: Array[String] = []
	for p in AMBIENT_SONGS:
		if ResourceLoader.exists(p) or FileAccess.file_exists(p):
			choices.append(p)
	if choices.is_empty():
		return
	if choices.size() > 1:
		choices.erase(_last_song)
	var path := choices[_rng.randi_range(0, choices.size() - 1)]
	var stream := _load_song(path)
	if stream == null:
		push_warning("CarAmbientMusic: could not load " + path)
		return
	_last_song = path
	var old := scene.get_node_or_null(PLAYER_NAME)
	if old != null:
		old.queue_free()
	_player = AudioStreamPlayer.new()
	_player.name = PLAYER_NAME
	_player.stream = stream
	_player.bus = &"Music" if AudioServer.get_bus_index("Music") != -1 else &"Master"
	_player.volume_db = -40.0
	scene.add_child(_player)
	_player.play(room_start(stream))
	_player.create_tween().tween_property(_player, "volume_db", VOLUME_DB, FADE_IN)


## Where a room song starts playing (ROOM_MUSIC_START_AT, or 0 if the song is too short for it).
static func room_start(stream: AudioStream) -> float:
	if stream == null or stream.get_length() <= ROOM_MUSIC_START_AT + 1.0:
		return 0.0
	return ROOM_MUSIC_START_AT


func _load_song(path: String) -> AudioStream:
	if _streams.has(path):
		return _streams[path]
	var mp3: AudioStreamMP3 = null
	if ResourceLoader.exists(path):
		var res := load(path) as AudioStreamMP3
		if res != null:
			mp3 = res.duplicate() as AudioStreamMP3
	if mp3 == null:
		# No .import file yet: read the mp3 at runtime.
		var raw := FileAccess.get_file_as_bytes(path)
		if raw.size() > 0:
			mp3 = AudioStreamMP3.new()
			mp3.data = raw
	if mp3 != null:
		mp3.loop = true
	_streams[path] = mp3
	return mp3
