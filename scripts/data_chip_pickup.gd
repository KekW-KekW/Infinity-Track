extends Node3D
## A glowing Data Chip dropped by a defeated enemy: pops out, settles, then magnetizes into Space Nomad
## (node named "Player") and adds 1 to DataChips.balance with a digital chime. Spawned by data_chips.gd.

const DataChips := preload("res://scripts/data_chips.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")

var magnet_radius: float = 4.5
var is_magenta: bool = false
var burst_velocity: Vector3 = Vector3.ZERO

var _age: float = 0.0
var _speed: float = 0.0
var _collected: bool = false
var _player: Node3D
var _mesh: MeshInstance3D
var _ground_y: float = 0.0
var _vel: Vector3
static var _chime: AudioStreamWAV

func _ready() -> void:
	_vel = burst_velocity
	_ground_y = global_position.y
	var col := Color(1.0, 0.2, 0.95) if is_magenta else Color(0.15, 0.95, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col * 1.8
	var bm := BoxMesh.new()
	bm.size = Vector3(0.22, 0.30, 0.05)
	bm.material = mat
	_mesh = MeshInstance3D.new()
	_mesh.mesh = bm
	add_child(_mesh)
	var inner := MeshInstance3D.new()
	var im := BoxMesh.new()
	im.size = Vector3(0.12, 0.16, 0.07)
	var imat := StandardMaterial3D.new()
	imat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	imat.albedo_color = Color(2.5, 2.5, 2.5)
	im.material = imat
	inner.mesh = im
	_mesh.add_child(inner)
	var lamp := OmniLight3D.new()
	lamp.light_color = col
	lamp.light_energy = 0.8
	lamp.omni_range = 1.6
	add_child(lamp)
	_player = _find_player()

func _find_player() -> Node3D:
	var scene := get_tree().current_scene
	if scene == null:
		return null
	var p := scene.find_child("Player", true, false) as Node3D
	return p

func _physics_process(delta: float) -> void:
	if _collected:
		return
	_age += delta
	if _mesh != null:
		_mesh.rotation.y += delta * 5.0
	if _player == null or not is_instance_valid(_player):
		_player = _find_player()
	# Phase 1: pop out and settle (first 0.45s).
	if _age < 0.45:
		_vel.y -= 11.0 * delta
		global_position += _vel * delta
		if global_position.y < _ground_y - 0.3:
			global_position.y = _ground_y - 0.3
			_vel = Vector3.ZERO
		return
	if _player == null:
		if _age > 2.0:
			_collect()
		return
	if PlayerHealth.is_dead:
		return
	var target := _player.global_position + Vector3(0.0, 0.9, 0.0)
	var to := target - global_position
	var dist := to.length()
	if dist <= 0.55:
		_collect()
		return
	if dist <= magnet_radius or _age > 8.0:
		_speed = minf(_speed + 30.0 * delta, 22.0)
		global_position += to / maxf(dist, 0.001) * minf(_speed * delta, dist)
	else:
		_speed = 0.0
		global_position.y += sin(_age * 4.0) * 0.15 * delta

func _collect() -> void:
	if _collected:
		return
	_collected = true
	DataChips.add(1)
	DataChips.note_picked_up(1)
	var ap := AudioStreamPlayer.new()
	ap.stream = _make_chime()
	ap.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	ap.volume_db = -6.0
	ap.pitch_scale = randf_range(0.95, 1.12)
	var host: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
	host.add_child(ap)
	ap.finished.connect(ap.queue_free)
	ap.play()
	queue_free()

## Crisp two-tone digital blip (procedural, no asset needed).
static func _make_chime() -> AudioStreamWAV:
	if _chime != null:
		return _chime
	var rate := 22050
	var n := int(rate * 0.22)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(rate)
		var f := 1318.5 if t < 0.07 else 1975.5
		var env := minf(t / 0.004, 1.0) * exp(-t * 14.0)
		var sq := signf(sin(TAU * f * t)) * 0.35 + sin(TAU * f * 2.0 * t) * 0.25
		data.encode_s16(i * 2, int(clampf(sq * env, -1.0, 1.0) * 24000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	_chime = w
	return w
