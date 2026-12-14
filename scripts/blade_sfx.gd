extends RefCounted
## Laser Light Blade sound effects shared by every combat car (tutorial, jungle, ocean).
## Usage:  BladeSfx.play_slash(self)   BladeSfx.play_hit_marker(self)
## Both play on the "SFX" audio bus (the one the hub Settings "SFX & OCEAN AMBIENCE" slider controls);
## if that bus doesn't exist yet they fall back to Master.
## Levels that expose the tunables (tutorial_manager.gd, jungle_car_1.gd) call BladeSfx.configure().

const SLASH_PATH := "res://songs/knife slash sound.mp3"
const HIT_PATH := "res://songs/hit marker.mp3"
const SFX_BUS := &"SFX"

## Linear volume multipliers (1.0 = file's native level) and +/- pitch spread for the slash.
static var slash_sound_volume: float = 0.8
static var hit_marker_volume: float = 0.9
static var slash_pitch_variation: float = 0.12

static var _slash_stream: AudioStream
static var _hit_stream: AudioStream

static func configure(slash_volume: float, hit_volume: float, pitch_variation: float) -> void:
	slash_sound_volume = slash_volume
	hit_marker_volume = hit_volume
	slash_pitch_variation = pitch_variation

static func play_slash(owner_node: Node) -> void:
	if _slash_stream == null:
		_slash_stream = _load_stream(SLASH_PATH)
	var spread := maxf(slash_pitch_variation, 0.0)
	_play(owner_node, _slash_stream, slash_sound_volume, 1.0 + randf_range(-spread, spread))

static func play_hit_marker(owner_node: Node) -> void:
	if _hit_stream == null:
		_hit_stream = _load_stream(HIT_PATH)
	_play(owner_node, _hit_stream, hit_marker_volume, 1.0 + randf_range(-0.04, 0.04))

static func _load_stream(path: String) -> AudioStream:
	if ResourceLoader.exists(path):
		var res := load(path) as AudioStream
		if res != null:
			return res
	# Not imported yet (editor hasn't scanned the file): decode the raw mp3 bytes directly.
	var raw := FileAccess.get_file_as_bytes(path)
	if raw.size() > 0:
		var mp3 := AudioStreamMP3.new()
		mp3.data = raw
		return mp3
	return null

static func _play(owner_node: Node, stream: AudioStream, volume: float, pitch: float) -> void:
	if stream == null or owner_node == null or not owner_node.is_inside_tree() or volume <= 0.0001:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = SFX_BUS if AudioServer.get_bus_index(SFX_BUS) != -1 else &"Master"
	p.volume_db = linear_to_db(volume)
	p.pitch_scale = maxf(pitch, 0.05)
	# Parent on the root so the sound survives a scene change and overlapping swings don't cut each other.
	owner_node.get_tree().root.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
