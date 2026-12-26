extends Node3D
## A chainsaw fuel can dropped by a kill while a chainsaw is equipped (chainsaw_fuel.gd, 10%). Pops out, settles, then
## magnetizes into Space Nomad (node named "Player") and goes into the chainsaw's reserve (or its empty tank).
## While the chainsaw has no room for it (reserve full, tank not empty) it stays put, bobbing, until there is room.
## Model: a stamped steel jerry can (embossed X panels, rolled edges, triple-bar handle, brass spout cap, glowing amber
## hazard band), built from layered meshes and PBR materials.

const ChainsawFuel := preload("res://scripts/chainsaw_fuel.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")

var burst_velocity: Vector3 = Vector3.ZERO

@export_group("Fuel Can")
## Size of the can (1 = 0.42 m tall).
@export var can_scale: float = 0.9
## Spin speed, radians per second.
@export var spin_speed: float = 1.8
## Metres inside which the can flies to Space Nomad.
@export var magnet_radius: float = 4.5
## Paint of the can body (oil black).
@export var paint_color: Color = Color(0.045, 0.042, 0.04)
## Glowing hazard band colour.
@export var band_color: Color = Color(1.0, 0.55, 0.08)
## Brightness of the hazard band and the light it casts.
@export var glow_energy: float = 1.4
## Volume of the pickup clunk (dB).
@export var pickup_volume_db: float = -5.0

var _age: float = 0.0
var _speed: float = 0.0
var _collected: bool = false
var _player: Node3D
var _model: Node3D
var _ground_y: float = 0.0
var _vel: Vector3
static var _clunk: AudioStreamWAV

func _ready() -> void:
	_vel = burst_velocity
	_ground_y = global_position.y
	_model = _build_model()
	_model.scale = Vector3.ONE * can_scale
	add_child(_model)
	var lamp := OmniLight3D.new()
	lamp.light_color = band_color
	lamp.light_energy = 0.7 * glow_energy
	lamp.omni_range = 1.8
	lamp.position = Vector3(0.0, 0.25, 0.0)
	add_child(lamp)

func _paint(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	m.clearcoat_enabled = true
	m.clearcoat = 0.35
	m.clearcoat_roughness = 0.4
	return m

func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

func _cyl(r: float, h: float, seg: int = 16) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = seg
	return c

func _build_model() -> Node3D:
	var root := Node3D.new()
	var paint := _paint(paint_color, 0.55, 0.42)
	var rim := _paint(paint_color.lightened(0.18), 0.8, 0.3)
	var steel := _paint(Color(0.5, 0.52, 0.55), 0.95, 0.25)
	var brass := _paint(Color(0.78, 0.58, 0.22), 0.95, 0.3)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = band_color
	glow.emission_enabled = true
	glow.emission = band_color
	glow.emission_energy_multiplier = 2.2 * glow_energy
	var w := 0.30
	var h := 0.42
	var d := 0.15
	# Body + slightly inset core so the rolled edges read as separate pressed seams.
	_part(root, _box(Vector3(w, h, d)), paint, Vector3(0.0, h * 0.5, 0.0))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_part(root, _cyl(0.014, h, 8), rim, Vector3(sx * w * 0.5, h * 0.5, sz * d * 0.5))
	# Seam ring around the middle (welded halves) and top / bottom rims.
	_part(root, _box(Vector3(w + 0.012, 0.012, d + 0.012)), rim, Vector3(0.0, h * 0.5, 0.0))
	_part(root, _box(Vector3(w + 0.01, 0.018, d + 0.01)), rim, Vector3(0.0, 0.009, 0.0))
	_part(root, _box(Vector3(w + 0.01, 0.018, d + 0.01)), rim, Vector3(0.0, h - 0.009, 0.0))
	# Embossed X on both faces.
	var diag := sqrt(w * w + h * h) * 0.78
	var ang := rad_to_deg(atan2(h, w))
	for sz in [-1.0, 1.0]:
		for a in [ang, -ang]:
			_part(root, _box(Vector3(diag, 0.034, 0.012)), rim, Vector3(0.0, h * 0.5, sz * (d * 0.5 + 0.004)), Vector3(0.0, 0.0, a))
	# Glowing hazard band across both sides (under the X so the X reads on top).
	for sz in [-1.0, 1.0]:
		_part(root, _box(Vector3(w * 0.9, 0.022, 0.006)), glow, Vector3(0.0, h * 0.2, sz * (d * 0.5 + 0.003)))
	# Triple-bar carry handle.
	for x in [-0.08, 0.0, 0.08]:
		_part(root, _cyl(0.011, 0.06, 8), steel, Vector3(x, h + 0.03, 0.0))
	_part(root, _cyl(0.013, 0.2, 10), steel, Vector3(0.0, h + 0.06, 0.0), Vector3(0.0, 0.0, 90.0))
	# Spout collar + brass cap on the front corner, tilted outward.
	var spout := Node3D.new()
	spout.position = Vector3(w * 0.36, h + 0.005, 0.0)
	spout.rotation_degrees = Vector3(0.0, 0.0, -22.0)
	root.add_child(spout)
	_part(spout, _cyl(0.03, 0.05, 14), steel, Vector3(0.0, 0.02, 0.0))
	_part(spout, _cyl(0.034, 0.035, 14), brass, Vector3(0.0, 0.06, 0.0))
	_part(spout, _cyl(0.012, 0.012, 8), brass, Vector3(0.0, 0.083, 0.0))
	# Centre the can on its own pivot (grip at the middle) so it spins in place.
	root.position = Vector3(0.0, -h * 0.5, 0.0)
	var pivot := Node3D.new()
	pivot.add_child(root)
	pivot.position = Vector3(0.0, 0.32, 0.0)
	pivot.rotation_degrees = Vector3(0.0, 0.0, 10.0)
	return pivot

func _find_player() -> Node3D:
	var scene := get_tree().current_scene
	return scene.find_child("Player", true, false) as Node3D if scene != null else null

func _physics_process(delta: float) -> void:
	if _collected:
		return
	_age += delta
	if _model != null:
		_model.rotation.y += delta * spin_speed
	if _player == null or not is_instance_valid(_player):
		_player = _find_player()
	if _age < 0.45:
		_vel.y -= 11.0 * delta
		global_position += _vel * delta
		if global_position.y < _ground_y - 0.3:
			global_position.y = _ground_y - 0.3
			_vel = Vector3.ZERO
		return
	global_position.y += sin(_age * 3.0) * 0.12 * delta
	if _player == null or PlayerHealth.is_dead or not ChainsawFuel.can_take_can():
		_speed = 0.0
		return
	var target := _player.global_position + Vector3(0.0, 0.9, 0.0)
	var to := target - global_position
	var dist := to.length()
	if dist <= 0.55:
		_collect()
		return
	if dist <= magnet_radius:
		_speed = minf(_speed + 30.0 * delta, 22.0)
		global_position += to / maxf(dist, 0.001) * minf(_speed * delta, dist)
	else:
		_speed = 0.0

func _collect() -> void:
	if _collected or not ChainsawFuel.add_can():
		return
	_collected = true
	var ap := AudioStreamPlayer.new()
	ap.stream = _make_clunk()
	ap.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	ap.volume_db = pickup_volume_db
	var host: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
	host.add_child(ap)
	ap.finished.connect(ap.queue_free)
	ap.play()
	queue_free()

## Hollow steel clunk with a short liquid slosh (procedural).
static func _make_clunk() -> AudioStreamWAV:
	if _clunk != null:
		return _clunk
	var rate := 44100
	var n := int(rate * 0.45)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var knock := (sin(TAU * 180.0 * t) * 0.6 + sin(TAU * 410.0 * t) * 0.3 + sin(TAU * 1130.0 * t) * 0.15) * exp(-t * 22.0)
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.06)
		var slosh := lp * 1.6 * exp(-pow((t - 0.16) / 0.08, 2.0)) * (0.6 + 0.4 * sin(TAU * 9.0 * t))
		var s := clampf(knock + slosh * 0.5, -1.0, 1.0)
		data.encode_s16(i * 2, int(s * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	_clunk = w
	return w
