extends Node3D
## A health potion dropped by a defeated enemy (DataChips.potion_drop_chance, 25% by default; see DataChips.roll_potion_for). Pops out, settles,
## magnetizes into Space Nomad (node named "Player") and heals half of max health.

const PlayerHealth := preload("res://scripts/player_health.gd")

var magnet_radius: float = 4.5
var heal_fraction: float = 0.5
var burst_velocity: Vector3 = Vector3.ZERO

var _age: float = 0.0
var _speed: float = 0.0
var _collected: bool = false
var _player: Node3D
var _body: Node3D
var _ground_y: float = 0.0
var _vel: Vector3
static var _chime: AudioStreamWAV

func _ready() -> void:
	_vel = burst_velocity
	_ground_y = global_position.y
	_body = Node3D.new()
	add_child(_body)
	var glass := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = Color(1.0, 0.15, 0.25) * 1.6
	sm.material = gm
	glass.mesh = sm
	_body.add_child(glass)
	var neck := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 0.07
	cm.height = 0.14
	var nm := StandardMaterial3D.new()
	nm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	nm.albedo_color = Color(0.85, 0.95, 1.0)
	cm.material = nm
	neck.mesh = cm
	neck.position = Vector3(0.0, 0.2, 0.0)
	_body.add_child(neck)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.2, 0.3)
	lamp.light_energy = 0.9
	lamp.omni_range = 1.8
	add_child(lamp)
	_player = _find_player()

func _find_player() -> Node3D:
	var scene := get_tree().current_scene
	if scene == null:
		return null
	return scene.find_child("Player", true, false) as Node3D

func _physics_process(delta: float) -> void:
	if _collected:
		return
	_age += delta
	if _body != null:
		_body.rotation.y += delta * 3.0
		_body.position.y = sin(_age * 4.0) * 0.04
	if _player == null or not is_instance_valid(_player):
		_player = _find_player()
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
	var to := _player.global_position + Vector3(0.0, 0.9, 0.0) - global_position
	var dist := to.length()
	if dist <= 0.6:
		_collect()
		return
	if dist <= magnet_radius or _age > 10.0:
		_speed = minf(_speed + 30.0 * delta, 20.0)
		global_position += to / maxf(dist, 0.001) * minf(_speed * delta, dist)
	else:
		_speed = 0.0

func _collect() -> void:
	if _collected:
		return
	_collected = true
	PlayerHealth.heal(PlayerHealth.max_health * heal_fraction)
	var ap := AudioStreamPlayer.new()
	ap.stream = _make_chime()
	ap.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	ap.volume_db = -6.0
	var host: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
	host.add_child(ap)
	ap.finished.connect(ap.queue_free)
	ap.play()
	queue_free()

static func _make_chime() -> AudioStreamWAV:
	if _chime != null:
		return _chime
	var rate := 22050
	var n := int(rate * 0.35)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(rate)
		var f := 523.3 if t < 0.1 else (659.3 if t < 0.2 else 784.0)
		var env := minf(t / 0.005, 1.0) * exp(-t * 7.0)
		data.encode_s16(i * 2, int(clampf(sin(TAU * f * t) * 0.5 * env, -1.0, 1.0) * 24000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	_chime = w
	return w
