extends Node3D
## One angled cryo-stasis tank of the Cryo car (cryo_car_1): pedestal, a pod leaning back against the wall, frosted glass round a
## column of glowing cryo-fluid with a frozen specimen (or a clutch of cryo-ticks) inside.
## breakout(): the pod rattles, frost cracks run across the glass from one point, then it shatters: glass and ice fly, cryo-mist
## pours out over the deck, the fluid drains, and `broke_open` is emitted so the car can let the enemies out.
## content: "S" specimen breaks out, "T" ticks break out, "D" stays asleep (a frozen figure only, never breaks).

signal broke_open(tank: Node3D)

const Models := preload("res://scripts/cryo_models.gd")
const Mats := preload("res://scripts/cryo_car_materials.gd")
const Look := preload("res://scripts/frozen_look.gd")
const MixamoModel := preload("res://scripts/mixamo_model.gd")
const ZOMBIE_LIB := "res://assets/enemies/zombie/zombie_%d.res"
const SFX_BUS := &"SFX"
const RATTLE_TIME := 1.15

enum State { SEALED, RATTLE, OPEN }

var content: String = "D"
var index: int = 0
## How thick the misty burst is (the car's cryo_mist_density, 0..1).
var mist: float = 0.5
var state: int = State.SEALED

var pod: Node3D
var _glass: MeshInstance3D
var _fluid: MeshInstance3D
var _shards: MeshInstance3D
var _lamp_mat: StandardMaterial3D
var _light: OmniLight3D
var _sfx: AudioStreamPlayer3D
var _t: float = 0.0
var _fuse: float = -1.0
var _cracked: bool = false
var _lean_base: Basis

static var _rattle_stream: AudioStreamWAV
static var _shatter_stream: AudioStreamWAV

func _ready() -> void:
	var parts := Models.tank()
	var mats := Mats.car()
	var base := MeshInstance3D.new()
	base.name = "Pedestal"
	base.mesh = parts["base"]
	Models.dress(base, mats)
	add_child(base)
	pod = Node3D.new()
	pod.name = "Pod"
	pod.position = Models.PIVOT
	pod.basis = Basis(Vector3.RIGHT, Models.LEAN)
	_lean_base = pod.basis
	add_child(pod)
	var shell := MeshInstance3D.new()
	shell.mesh = parts["shell"]
	Models.dress(shell, mats)
	pod.add_child(shell)
	_fluid = MeshInstance3D.new()
	_fluid.mesh = parts["fluid"]
	_fluid.position.y = Models.GLASS_Y
	_fluid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fluid.set_instance_shader_parameter(&"seed", float(index) * 1.37)
	pod.add_child(_fluid)
	_glass = MeshInstance3D.new()
	_glass.mesh = parts["glass"]
	_glass.position.y = Models.GLASS_Y
	_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glass.set_instance_shader_parameter(&"impact", Vector3(randf_range(-0.3, 0.3), randf_range(0.9, 1.5), 0.7))
	pod.add_child(_glass)
	_shards = MeshInstance3D.new()
	_shards.mesh = parts["shards"]
	_shards.position.y = Models.GLASS_Y
	_shards.visible = false
	_shards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shards.set_instance_shader_parameter(&"crack", 1.0)
	pod.add_child(_shards)
	# status lamp on the cap (green while sealed, red while it fails)
	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lamp_mat.albedo_color = Color(0.3, 1.6, 0.7)
	var lamp := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.045
	sm.height = 0.09
	sm.radial_segments = 8
	sm.rings = 4
	lamp.mesh = sm
	lamp.material_override = _lamp_mat
	lamp.position = Vector3(0.28, Models.GLASS_Y + Models.GLASS_H + 0.14, 0.97)
	pod.add_child(lamp)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.4, 0.88, 1.0)
	_light.light_energy = 0.9
	_light.omni_range = 3.4
	_light.position = Vector3(0.0, 1.4, 1.15)
	_light.light_volumetric_fog_energy = 0.6
	pod.add_child(_light)
	_sfx = AudioStreamPlayer3D.new()
	_sfx.bus = SFX_BUS if AudioServer.get_bus_index(SFX_BUS) != -1 else &"Master"
	_sfx.unit_size = 9.0
	_sfx.max_distance = 45.0
	_sfx.position = Vector3(0.0, 1.6, 0.4)
	add_child(_sfx)
	if content == "D":
		_add_sleeper()
	set_process(false)

## A frozen specimen that never wakes: one of the zombie bodies, posed and held still in the ice.
func _add_sleeper() -> void:
	var look := index % 4
	var lib_path := ZOMBIE_LIB % look
	if not ResourceLoader.exists(lib_path):
		return
	var lib := load(lib_path) as AnimationLibrary
	var model := String(lib.get_meta("model", ""))
	if not ResourceLoader.exists(model):
		return
	var inst := (load(model) as PackedScene).instantiate() as Node3D
	var holder := MixamoModel.fit(inst, 1.66)
	holder.position = Vector3(0.0, Models.GLASS_Y + 0.04, -0.08)
	holder.rotation.y = randf_range(-0.35, 0.35)
	pod.add_child(holder)
	for old in inst.find_children("*", "AnimationPlayer", true, false):
		old.free()
	var ap := AnimationPlayer.new()
	inst.add_child(ap)
	ap.add_animation_library(&"", lib)
	ap.play(&"idle")
	ap.seek(randf() * ap.current_animation_length, true)
	ap.pause()
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Look.coat(inst, 0.95, 2.2)

## Global transform for the i-th creature held inside the pod: a specimen stands in the middle facing out; ticks cling to the back
## of the glass, heads up.
func slot_transform(i: int) -> Transform3D:
	if content == "S":
		return pod.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, Models.GLASS_Y + 0.04, -0.06))
	var ang := PI + (0.55 if i % 2 == 0 else -0.55)
	var radial := Vector3(sin(ang), 0.0, cos(ang))
	var y := Models.GLASS_Y + 0.45 + 0.85 * float(i % 2) + 0.2 * float(i >> 1)
	var up := -radial
	var fwd := Vector3.UP
	var b := Basis(up.cross(fwd), up, fwd)
	return pod.global_transform * Transform3D(b.scaled(Vector3.ONE * 0.85), radial * 0.42 + Vector3(0.0, y, 0.0))

## Where creatures land on the deck in front of the tank.
func front_point(spread: float = 0.0) -> Vector3:
	return global_transform * Vector3(spread, 0.0, 1.75)

## Starts the breakout after `delay` seconds. Sleepers never break.
func breakout(delay: float = 0.0) -> void:
	if content == "D" or state != State.SEALED or _fuse >= 0.0:
		return
	_fuse = maxf(delay, 0.0)
	set_process(true)

func is_triggered() -> bool:
	return _fuse >= 0.0 or state != State.SEALED

func _process(delta: float) -> void:
	match state:
		State.SEALED:
			if _fuse < 0.0:
				return
			_fuse -= delta
			if _fuse <= 0.0:
				state = State.RATTLE
				_t = 0.0
				_play(_rattle())
		State.RATTLE:
			_t += delta
			var u := clampf(_t / RATTLE_TIME, 0.0, 1.0)
			var shake := 0.012 + 0.03 * u * u
			pod.basis = _lean_base * Basis.from_euler(Vector3(randf_range(-shake, shake), randf_range(-shake, shake) * 0.5, randf_range(-shake, shake)))
			_glass.set_instance_shader_parameter(&"crack", u * u * 0.85)
			var blink := fmod(_t * 7.0, 1.0) < 0.5
			_lamp_mat.albedo_color = Color(2.4, 0.15, 0.1) if blink else Color(0.25, 0.02, 0.02)
			_light.light_energy = 0.9 + u * 1.6 * (1.0 if blink else 0.6)
			if u > 0.45 and not _cracked:
				_cracked = true
				Look.burst(get_parent(), pod.global_transform * Vector3(0.0, 1.4, 0.75), false)
			if u >= 1.0:
				_shatter()
		State.OPEN:
			set_process(false)

func _shatter() -> void:
	state = State.OPEN
	pod.basis = _lean_base
	_glass.visible = false
	_shards.visible = true
	_lamp_mat.albedo_color = Color(0.4, 0.05, 0.03)
	_play(_shatter_sound())
	var mid := pod.global_transform * Vector3(0.0, 1.3, 0.45)
	Look.burst(get_parent(), mid, true)
	Look.burst(get_parent(), pod.global_transform * Vector3(0.0, 2.1, 0.55), true)
	_mist_burst()
	var tw := create_tween().set_parallel(true)
	tw.tween_method(func(v: float) -> void: _fluid.set_instance_shader_parameter(&"level", v), Models.GLASS_H - 0.05, 0.05, 1.6).set_ease(Tween.EASE_IN)
	tw.tween_property(_light, "light_energy", 4.0, 0.08)
	tw.chain().tween_property(_light, "light_energy", 0.25, 1.4)
	broke_open.emit(self)

## Cryo-mist pouring out of the broken tank and rolling across the floor.
func _mist_burst() -> void:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.55
	p.amount = int(18 + 40 * clampf(mist, 0.0, 1.0))
	p.lifetime = 3.2
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.5
	p.direction = (global_basis.z + Vector3(0.0, -0.25, 0.0)).normalized()
	p.spread = 55.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.2
	p.damping_min = 0.8
	p.damping_max = 1.6
	p.gravity = Vector3(0.0, -0.6, 0.0)
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.6
	p.color_ramp = Look.fade(0.38)
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 1.1)
	q.material = Look.puff_material(Color(0.8, 0.93, 1.0))
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(p)
	p.global_position = pod.global_transform * Vector3(0.0, 0.9, 0.5)
	p.emitting = true
	get_tree().create_timer(4.0).timeout.connect(p.queue_free)
	# a little cold air keeps spilling over the lip afterwards
	Look.mist(self, Vector3(0.0, 0.7, 0.85), 0.45, int(6 + 10 * mist))

func _play(stream: AudioStream) -> void:
	_sfx.stream = stream
	_sfx.pitch_scale = randf_range(0.92, 1.08)
	_sfx.play()

# ---------------------------------------------------------------- generated sounds (no glass / hatch audio in the project)

static func _to_wav(samples: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var peak := 0.001
	for v in samples:
		peak = maxf(peak, absf(v))
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i] / peak * 0.9, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w

## Metal rattling against its mounts, faster and harder towards the end.
static func _rattle() -> AudioStreamWAV:
	if _rattle_stream != null:
		return _rattle_stream
	var rate := 22050
	var n := int(rate * RATTLE_TIME)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var t_hit := 0.0
	while t_hit < RATTLE_TIME:
		var u := t_hit / RATTLE_TIME
		var amp := rng.randf_range(0.3, 1.0) * (0.35 + 0.65 * u)
		var f := rng.randf_range(700.0, 1700.0)
		var start := int(t_hit * rate)
		for k in int(rate * 0.05):
			var i := start + k
			if i >= n:
				break
			var tt := float(k) / rate
			buf[i] += amp * exp(-tt * 70.0) * (sin(TAU * f * tt) * 0.6 + rng.randf_range(-0.4, 0.4))
		t_hit += rng.randf_range(0.025, 0.07) * (1.2 - u * 0.6)
	var lp := 0.0
	for i in n:
		var tt := float(i) / rate
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.05
		buf[i] += lp * 0.5 * tt / RATTLE_TIME + sin(TAU * 55.0 * tt) * 0.08 * tt / RATTLE_TIME
	_rattle_stream = _to_wav(buf, rate)
	return _rattle_stream

## Glass and ice shattering, a hatch thump, then the hiss of escaping cryo gas.
static func _shatter_sound() -> AudioStreamWAV:
	if _shatter_stream != null:
		return _shatter_stream
	var rate := 22050
	var n := int(rate * 1.8)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 97
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var noise := rng.randf_range(-1.0, 1.0)
		var crack := noise * exp(-t * 45.0) * 1.0
		var thump := sin(TAU * 62.0 * t) * exp(-t * 9.0) * 0.7
		lp += (noise - lp) * 0.12
		var hiss_noise := noise - lp
		var hiss := hiss_noise * minf(t / 0.08, 1.0) * exp(-maxf(t - 0.1, 0.0) * 1.6) * 0.32
		buf[i] = crack + thump + hiss
	for k in 46:
		var start := pow(rng.randf(), 2.2) * 0.9
		var f := rng.randf_range(2400.0, 6800.0)
		var dec := rng.randf_range(28.0, 65.0)
		var amp := rng.randf_range(0.12, 0.45) * (1.0 - start * 0.7)
		var s0 := int(start * rate)
		for j in int(rate * 0.12):
			var i := s0 + j
			if i >= n:
				break
			var tt := float(j) / rate
			buf[i] += amp * sin(TAU * f * tt) * exp(-tt * dec)
	_shatter_stream = _to_wav(buf, rate)
	return _shatter_stream
