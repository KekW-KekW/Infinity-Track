extends Node3D
## RED SPACEMAN boss for reactor_car_1. Paces and repositions, then cycles through three charged attacks,
## each with a visual + audio charge-up telegraph:
##   1. BULL-RUSH   - hunches, red/cyan thruster sparks + ground lock-on line, then sprints along the locked line.
##   2. CLEAVER SLAM - raises the cleaver while a danger ring expands, then slams: 360-degree shockwave (jump it).
##   3. MEGA-LASER  - locks a direction, bright charging beam telegraph, then fires one beam that does NOT track.
## Joins "blade_target" (alive / get_hit_center() / take_hit()) so the laser light blade hits it. The level pushes
## the tunables in before add_child and applies the damage when hit_player fires (1/5 of max health per attack).
## Model: assets/enemies/redspaceman*.glb/.gltf if present, otherwise the Space Nomad model tinted red.

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D)
signal hp_changed(hp: float, max_hp: float)
signal attack_started(attack_name: String)

enum State { INTRO, PACE, CHARGE, ACT, RECOVER, DEAD }
enum Atk { RUSH, SLAM, LASER }

const FALLBACK_MODEL := "res://assets/spaceman_3d/spaceman_combat.glb"
const MODEL_DIR := "res://assets/enemies/"
const RED := Color(2.6, 0.2, 0.2)
const CYAN := Color(0.3, 2.0, 2.4)
const MAGENTA := Color(2.4, 0.35, 1.9)

var player: Node3D
var max_hp: float = 40.0
var hp: float = 40.0
var alive: bool = true
var move_speed: float = 3.2
var charge_time: float = 1.3
var rush_speed: float = 17.0
var cleaver_aoe_radius: float = 5.5
var laser_beam_duration: float = 1.2
var model_scale: float = 2.7
## Extra yaw (degrees) for custom models whose front is not +Z.
var model_yaw_deg: float = 0.0
var recover_time: float = 1.3
var intro_time: float = 2.5
var bounds_x: float = 5.7
var bounds_z_min: float = -24.0
var bounds_z_max: float = 16.5

var state: int = State.INTRO
var _t: float = 0.0
var _pace_time: float = 1.5
var _next_atk: int = Atk.RUSH
var _atk: int = Atk.RUSH
var _hit_done: bool = false
var _lock_dir: Vector3 = Vector3.FORWARD
var _lock_target: Vector3 = Vector3.ZERO
var _strafe: float = 1.0

var _model: Node3D
var _anim: AnimationPlayer
var _mats: Array = []
var _hit_height: float = 2.0
var _clip_idle: StringName = &""
var _clip_move: StringName = &""
var _clip_slash: StringName = &""
var _clip_shoot: StringName = &""
var _glow: OmniLight3D
var _flash_tween: Tween
var _cleaver: Node3D
var _cannon: Node3D
var _tele: MeshInstance3D # ground telegraph (line / ring / beam)
var _tele_mat: StandardMaterial3D
var _beam: MeshInstance3D
var _sparks: CPUParticles3D
var _audio: AudioStreamPlayer3D
static var _charge_snd: AudioStreamWAV
static var _fire_snd: AudioStreamWAV

func _find_model_path() -> String:
	var d := DirAccess.open(MODEL_DIR)
	if d != null:
		for f in d.get_files():
			var lower := f.to_lower()
			if (lower.begins_with("surge") or lower.begins_with("redspaceman")) and (lower.ends_with(".glb") or lower.ends_with(".gltf")):
				return MODEL_DIR + f
	return FALLBACK_MODEL

func _ready() -> void:
	add_to_group("blade_target")
	# Body collision (enemy_body.gd): a solid, unpushable body sized from the model; minions slide round it.
	preload("res://scripts/enemy_body.gd").register(self, {"pinned": true})
	hp = max_hp
	var path := _find_model_path()
	var ps := load(path) as PackedScene
	if ps != null:
		_model = ps.instantiate() as Node3D
	if _model == null:
		_model = Node3D.new()
	if path == FALLBACK_MODEL:
		_model.scale = Vector3.ONE * model_scale
		add_child(_model)
	else:
		# Custom boss model (surge / redspaceman): normalize to boss_scale metres tall, feet on the floor, centred.
		var acc: Array = []
		_collect_bounds(_model, Transform3D.IDENTITY, acc)
		var holder := Node3D.new()
		add_child(holder)
		holder.add_child(_model)
		if not acc.is_empty():
			var bb: AABB = acc[0]
			var k := model_scale / maxf(bb.size.y, 0.001)
			_model.scale = Vector3.ONE * k
			var c := bb.get_center()
			_model.position = -Vector3(c.x, bb.position.y, c.z) * k
		holder.rotation.y = deg_to_rad(model_yaw_deg)
		_model = holder
	_prep(_model, path == FALLBACK_MODEL) # tint only the fallback; custom models keep their own colours
	_hit_height = 0.95 * model_scale
	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim != null:
		for n in _anim.get_animation_list():
			var l := String(n).to_lower()
			if _clip_slash == &"" and "sword" in l:
				_clip_slash = n
			elif _clip_move == &"" and ("jog" in l or "run" in l or "sprint" in l or "walk" in l) and not "sword" in l:
				_clip_move = n
			elif _clip_shoot == &"" and l == "pistol_shoot":
				_clip_shoot = n
			elif _clip_idle == &"" and "idle" in l:
				_clip_idle = n
		for n in [_clip_move, _clip_idle]:
			if n != &"":
				_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	_build_props()
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.15, 0.15)
	_glow.light_energy = 0.0
	_glow.omni_range = 8.0
	_glow.position = Vector3(0.0, 1.6 * model_scale, 0.0)
	add_child(_glow)
	_audio = AudioStreamPlayer3D.new()
	_audio.unit_size = 14.0
	_audio.max_distance = 60.0
	add_child(_audio)
	_play(_clip_idle)
	hp_changed.emit(hp, max_hp)

func _prep(node: Node, tint: bool) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
				if src == null:
					continue
				var m := src.duplicate() as StandardMaterial3D
				if tint:
					m.albedo_color = Color(1.0, 0.18, 0.15)
				m.emission_enabled = true
				m.emission = Color(0.9, 0.05, 0.05)
				m.emission_energy_multiplier = 0.0
				_mats.append(m)
				mi.set_surface_override_material(i, m)
	for c in node.get_children():
		_prep(c, tint)

func _collect_bounds(node: Node, xf: Transform3D, acc: Array) -> void:
	var cur := xf
	if node is Node3D:
		cur = xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var bb: AABB = cur * (node as MeshInstance3D).get_aabb()
		if acc.is_empty():
			acc.append(bb)
		else:
			acc[0] = (acc[0] as AABB).merge(bb)
	for c in node.get_children():
		_collect_bounds(c, cur, acc)

func _emis_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.08, 0.08, 0.1)
	m.metallic = 0.8
	m.roughness = 0.35
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 1.2
	return m

func _unshaded(col: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	return m

## Electrified saw-cleaver (right hand) and heavy plasma cannon (left shoulder), plus telegraph meshes.
func _build_props() -> void:
	var s := model_scale
	_cleaver = Node3D.new()
	_cleaver.position = Vector3(-0.45 * s, 0.95 * s, 0.25 * s)
	add_child(_cleaver)
	var handle := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.07, 0.07, 0.5) * s
	handle.mesh = hm
	handle.material_override = _emis_mat(RED * 0.5)
	handle.free() # floating prop meshes removed (cleaver/cannon were not attached to the model)
	var blade := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.4, 0.9) * s
	blade.mesh = bm
	blade.position = Vector3(0.0, 0.0, 0.6 * s)
	blade.material_override = _emis_mat(CYAN)
	blade.free()
	_cleaver.rotation_degrees = Vector3(-70.0, 0.0, 0.0) # held low/forward

	_cannon = Node3D.new()
	_cannon.position = Vector3(0.5 * s, 1.35 * s, 0.1 * s)
	add_child(_cannon)
	var barrel := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.07 * s
	cm.bottom_radius = 0.1 * s
	cm.height = 0.8 * s
	barrel.mesh = cm
	barrel.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	barrel.position = Vector3(0.0, 0.0, 0.4 * s)
	barrel.material_override = _emis_mat(MAGENTA)
	barrel.free()

	_tele_mat = _unshaded(RED, 0.4)
	_tele = MeshInstance3D.new()
	_tele.top_level = true
	_tele.visible = false
	_tele.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_tele)
	_beam = MeshInstance3D.new()
	_beam.top_level = true
	_beam.visible = false
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)

	_sparks = CPUParticles3D.new()
	_sparks.emitting = false
	_sparks.amount = 60
	_sparks.lifetime = 0.5
	_sparks.direction = Vector3(0.0, 0.3, -1.0)
	_sparks.spread = 50.0
	_sparks.initial_velocity_min = 3.0
	_sparks.initial_velocity_max = 7.0
	_sparks.gravity = Vector3(0.0, -4.0, 0.0)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.1, 0.1)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.vertex_color_use_as_albedo = true
	sm.albedo_color = Color(2.0, 1.0, 1.0)
	qm.material = sm
	_sparks.mesh = qm
	_sparks.color_ramp = null
	_sparks.color = Color(2.4, 0.5, 0.5)
	_sparks.position = Vector3(0.0, 0.6 * s, -0.4 * s) # at the back (thrusters)
	add_child(_sparks)

# ---------------------------------------------------------------- helpers

func _play(clip: StringName, speed: float = 1.0) -> void:
	if _anim != null and clip != &"" and _anim.current_animation != clip:
		_anim.play(clip, 0.2, speed)

func _player_ok() -> bool:
	return player != null and is_instance_valid(player) and bool(player.get("controls_enabled"))

func _flat_to_player() -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3.ZERO
	var p := player.global_position - global_position
	p.y = 0.0
	return p

func _face(dir: Vector3, delta: float, speed: float = 8.0) -> void:
	if dir.length_squared() > 0.0001:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), clampf(speed * delta, 0.0, 1.0))

func _face_now(dir: Vector3) -> void:
	if dir.length_squared() > 0.0001:
		rotation.y = atan2(dir.x, dir.z)

func _set_emission(e: float) -> void:
	for m in _mats:
		(m as StandardMaterial3D).emission_energy_multiplier = e
	if _glow != null:
		_glow.light_energy = e * 0.8

func _clamp_pos() -> void:
	position.x = clampf(position.x, -bounds_x, bounds_x)
	position.z = clampf(position.z, bounds_z_min, bounds_z_max)

func _make_tone(f0: float, f1: float, dur: float, noise: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i in n:
		var u := float(i) / float(n)
		phase += TAU * lerpf(f0, f1, u * u) / rate
		var env := minf(u * 8.0, 1.0) * (1.0 - u * 0.3)
		var v := (sin(phase) * 0.6 + sin(phase * 2.0) * 0.2 + (randf() - 0.5) * noise) * env * 0.5
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

func _sfx(charge: bool) -> void:
	if _audio == null or DisplayServer.get_name() == "headless":
		return
	if _charge_snd == null:
		_charge_snd = _make_tone(110.0, 760.0, 1.3, 0.25)
		_fire_snd = _make_tone(420.0, 60.0, 0.5, 0.6)
	_audio.stream = _charge_snd if charge else _fire_snd
	_audio.volume_db = 2.0
	_audio.play()

# ---------------------------------------------------------------- main loop

func _process(delta: float) -> void:
	if not alive:
		return
	_t += delta
	var to_p := _flat_to_player()
	match state:
		State.INTRO:
			_face(to_p, delta)
			if _t >= intro_time:
				_enter_pace()
		State.PACE:
			_face(to_p, delta)
			# Tactical positioning: hold a mid-range ring around the player and strafe.
			var dist := to_p.length()
			var want := cleaver_aoe_radius * 0.6 if _next_atk == Atk.SLAM else 7.0
			var dir := Vector3.ZERO
			if dist > want + 1.0:
				dir = to_p.normalized()
			elif dist < want - 1.5:
				dir = -to_p.normalized()
			var side := to_p.normalized().cross(Vector3.UP) * _strafe
			dir += side * 0.6
			if dir.length_squared() > 0.001:
				position += dir.normalized() * move_speed * delta
				_clamp_pos()
				_play(_clip_move)
			else:
				_play(_clip_idle)
			if _t >= _pace_time and _player_ok():
				_begin_charge()
		State.CHARGE:
			_update_charge(delta, to_p)
		State.ACT:
			_update_act(delta)
		State.RECOVER:
			if _t >= recover_time:
				_enter_pace()

func _enter_pace() -> void:
	state = State.PACE
	_t = 0.0
	_pace_time = randf_range(1.2, 2.2)
	_strafe = 1.0 if randf() < 0.5 else -1.0
	_hide_tele()
	_set_emission(0.0)
	_play(_clip_idle)

func _hide_tele() -> void:
	_tele.visible = false
	_beam.visible = false
	_sparks.emitting = false
	_cleaver.rotation_degrees = Vector3(-70.0, 0.0, 0.0)
	_cannon.rotation = Vector3.ZERO

# ---------------------------------------------------------------- attacks

func _begin_charge() -> void:
	_atk = _next_atk
	_next_atk = (_next_atk + 1) % 3
	state = State.CHARGE
	_t = 0.0
	_hit_done = false
	_sfx(true)
	var to_p := _flat_to_player()
	_lock_dir = to_p.normalized() if to_p.length_squared() > 0.001 else Vector3.FORWARD
	_lock_target = player.global_position if player != null else global_position + _lock_dir * 8.0
	_face_now(_lock_dir)
	_play(_clip_idle)
	match _atk:
		Atk.RUSH:
			attack_started.emit("BULL-RUSH")
			var pm := PlaneMesh.new()
			var length := maxf(global_position.distance_to(_lock_target), 6.0)
			length = minf(length + 4.0, 40.0)
			pm.size = Vector2(2.2, length)
			_tele.mesh = pm
			_tele.material_override = _tele_mat
			_tele.global_position = global_position + _lock_dir * (length * 0.5) + Vector3(0.0, 0.05, 0.0)
			_tele.global_rotation = Vector3(0.0, atan2(_lock_dir.x, _lock_dir.z), 0.0)
			_tele.visible = true
			_sparks.emitting = true
		Atk.SLAM:
			attack_started.emit("CLEAVER SLAM")
			var cm := CylinderMesh.new()
			cm.top_radius = 1.0
			cm.bottom_radius = 1.0
			cm.height = 0.04
			_tele.mesh = cm
			_tele.material_override = _tele_mat
			_tele.global_position = global_position + Vector3(0.0, 0.06, 0.0)
			_tele.global_rotation = Vector3.ZERO
			_tele.scale = Vector3(0.1, 1.0, 0.1)
			_tele.visible = false # slam telegraph visual removed
		Atk.LASER:
			attack_started.emit("MEGA-LASER")
			var bm := BoxMesh.new()
			bm.size = Vector3(0.12, 0.12, 36.0)
			_tele.mesh = bm
			_tele.material_override = _tele_mat
			_tele.visible = true
			_tele.scale = Vector3.ONE
			_tele.global_rotation = Vector3(0.0, atan2(_lock_dir.x, _lock_dir.z), 0.0)

func _muzzle() -> Vector3:
	return global_position + Vector3(0.0, 1.45 * model_scale, 0.0) + _lock_dir * 0.6 * model_scale

func _update_charge(delta: float, _to_p: Vector3) -> void:
	var u := clampf(_t / maxf(charge_time, 0.05), 0.0, 1.0)
	var flicker := 0.6 + 0.4 * sin(_t * 30.0)
	_set_emission(1.2 * u)
	match _atk:
		Atk.RUSH:
			_model.position.y = -0.25 * u # hunch
			_tele_mat.albedo_color = Color(2.0, 0.2 + 0.8 * flicker, 0.2 + 1.5 * flicker * u, 0.25 + 0.4 * u)
		Atk.SLAM:
			_face(_flat_to_player(), delta, 4.0)
			_cleaver.rotation_degrees = Vector3(lerpf(-70.0, -170.0, u), 0.0, 0.0) # raised overhead
			_tele.scale = Vector3(1.0, 1.0, 1.0) * maxf(u * cleaver_aoe_radius, 0.1)
			_tele.scale.y = 1.0
			_tele_mat.albedo_color = Color(2.4, 0.2, 0.2, 0.2 + 0.4 * u * flicker)
		Atk.LASER:
			# The charging laser keeps aiming at the player; the direction locks the moment it fires.
			var tp := _flat_to_player()
			if tp.length_squared() > 0.001:
				_lock_dir = tp.normalized()
				_face_now(_lock_dir)
				_tele.global_rotation = Vector3(0.0, atan2(_lock_dir.x, _lock_dir.z), 0.0)
			# Track the player for the whole charge; the aim locks the instant the beam fires.
			var aim := _flat_to_player()
			if aim.length_squared() > 0.001:
				_lock_dir = aim.normalized()
				_face_now(_lock_dir)
			var dir := _lock_dir
			var from := _muzzle()
			_tele.global_rotation = Vector3(0.0, atan2(dir.x, dir.z), 0.0)
			_cannon.rotation = Vector3.ZERO
			_tele.global_position = from + dir * 18.0
			_tele.scale = Vector3(1.0 + u * 5.0, 1.0 + u * 5.0, 1.0)
			_tele_mat.albedo_color = Color(0.3 + 2.0 * u * flicker, 1.2, 2.2 - 0.6 * flicker, 0.3 + 0.4 * u)
	if _t >= charge_time:
		_model.position.y = 0.0
		_start_act()

func _start_act() -> void:
	state = State.ACT
	_t = 0.0
	_hit_done = false
	_sfx(false)
	match _atk:
		Atk.RUSH:
			_tele.visible = false
			_play(_clip_move, 1.6)
		Atk.SLAM:
			_tele.visible = false
			_cleaver.rotation_degrees = Vector3(-10.0, 0.0, 0.0) # slammed down
			if _anim != null and _clip_slash != &"":
				_anim.play(_clip_slash, 0.05, 1.3)
			_shockwave()
		Atk.LASER:
			_tele.visible = false
			if _anim != null and _clip_shoot != &"":
				_anim.play(_clip_shoot, 0.05)
			var bm := CylinderMesh.new()
			bm.top_radius = 0.55
			bm.bottom_radius = 0.55
			bm.height = 36.0
			_beam.mesh = bm
			_beam.material_override = _unshaded(Color(0.8, 1.6, 2.4), 0.85)
			_beam.global_position = _muzzle() + _lock_dir * 18.0
			_beam.global_rotation = Vector3(PI * 0.5, 0.0, 0.0)
			_beam.look_at_from_position(_muzzle() + _lock_dir * 18.0, _muzzle() + _lock_dir * 36.0, Vector3.UP)
			_beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)
			_beam.visible = true

func _update_act(delta: float) -> void:
	match _atk:
		Atk.RUSH:
			var step := rush_speed * delta
			position += _lock_dir * step
			var before := position
			_clamp_pos()
			var hit_wall := before.distance_squared_to(position) > 0.0001
			_sparks.emitting = true
			if not _hit_done and _player_ok() and _flat_to_player().length() < 1.5 and player.global_position.y < 2.2:
				_hit_done = true
				hit_player.emit(self)
			var reached := _flat_dist_to(_lock_target) < 1.0 or (global_position - _rush_start()).length() > 40.0
			if hit_wall or reached or _t > 3.0:
				_set_emission(0.0)
				state = State.RECOVER
				_t = 0.0
				_sparks.emitting = false
				_play(_clip_idle)
		Atk.SLAM:
			if _t >= 0.45:
				_state_recover()
		Atk.LASER:
			if not _hit_done and _player_ok() and _in_beam(player.global_position):
				_hit_done = true
				hit_player.emit(self)
			var fade := 1.0 - clampf((_t - laser_beam_duration * 0.8) / maxf(laser_beam_duration * 0.2, 0.01), 0.0, 1.0)
			(_beam.material_override as StandardMaterial3D).albedo_color.a = 0.85 * fade
			if _t >= laser_beam_duration:
				_beam.visible = false
				_state_recover()

func _rush_start() -> Vector3:
	return _lock_target - _lock_dir * 20.0

func _flat_dist_to(p: Vector3) -> float:
	var d := p - global_position
	d.y = 0.0
	return d.length()

func _state_recover() -> void:
	_set_emission(0.0)
	state = State.RECOVER
	_t = 0.0
	_play(_clip_idle)

func _in_beam(p: Vector3) -> bool:
	var origin := _muzzle()
	var rel := p - origin
	var along := rel.dot(_lock_dir)
	if along < 0.0 or along > 36.0:
		return false
	var perp := Vector3(rel.x, 0.0, rel.z) - Vector3(_lock_dir.x, 0.0, _lock_dir.z) * along
	return perp.length() < 0.9 and p.y < origin.y + 0.5

func _shockwave() -> void:
	# Visual ring removed; damage logic unchanged.
	# 360-degree hit; jumping clear of the floor dodges it.
	if _player_ok() and _flat_to_player().length() <= cleaver_aoe_radius and player.global_position.y < 0.9:
		_hit_done = true
		hit_player.emit(self)

# ---------------------------------------------------------------- damage

func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, _hit_height, 0.0)

func take_hit(damage: float) -> void:
	if not alive:
		return
	hp = maxf(hp - damage, 0.0)
	hp_changed.emit(hp, max_hp)
	_flash()
	if hp <= 0.0:
		_die()

func _flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	var back := 0.0 if state != State.CHARGE else 2.0
	_flash_tween = create_tween()
	_flash_tween.tween_method(_set_emission, 1.5, back, 0.2)

func _die() -> void:
	alive = false
	state = State.DEAD
	remove_from_group("blade_target")
	_hide_tele()
	if _anim != null:
		_anim.stop()
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 160
	p.lifetime = 1.2
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 11.0
	p.gravity = Vector3(0.0, -6.0, 0.0)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.18, 0.18)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.albedo_color = Color(2.4, 0.6, 1.6)
	qm.material = sm
	p.mesh = qm
	get_parent().add_child(p)
	p.global_position = get_hit_center()
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)
	defeated.emit(self)
	var tw := create_tween()
	tw.tween_method(_set_emission, 2.0, 3.0, 0.5)
	tw.parallel().tween_property(self, "scale", Vector3(1.1, 0.02, 1.1), 0.9).set_delay(0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
