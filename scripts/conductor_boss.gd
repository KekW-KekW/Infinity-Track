extends Node3D
## THE CONDUCTOR ENGINE: Fire-element boss of conductor_car_1. An original sentient runaway locomotive that HOVERS above the deck
## on anti-grav thrusters (bobbing gently) with a glowing cyberpunk face-plate. Cycles three telegraphed attacks:
##   1. RAIL CHARGE      - ground lock-on line, drops low and thrusts down the car leaving burning ember patches (jump or sidestep).
##   2. STEAM BURST      - cone telegraph, then a fan of scalding steam bolts (alternating narrow / wide fans).
##   3. WHISTLE SHOCKWAVE - rises, screams, then a shockwave ring rolls out (jump it) and coal embers rain around the player.
## Joins "blade_target" (alive / get_hit_center() / take_hit()) so the laser light blade hits it through Elements.blade_hit.
## `enemy_element` = "Fire": Fire blades deal normal damage, Water weapons would deal 1.5x. The car pushes the tunables in before
## add_child and applies damage when hit_player fires. Models: assets/enemies/conductor_engine*.glb is used if present
## (normalised to model_scale metres tall), otherwise a code-built placeholder is shown.

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D, damage_fraction: float)
signal hp_changed(hp: float, max_hp: float)
signal attack_started(attack_name: String)

enum State { INTRO, PACE, CHARGE, ACT, RECOVER, DEAD }
enum Atk { RAIL, STEAM, WHISTLE }
enum Hz { SHOT, EMBER, DROP, WAVE }

const MODEL_DIR := "res://assets/enemies/"
const FLAME := Color(2.4, 1.0, 0.25)
const STEAM := Color(1.8, 1.8, 1.9)
const CYAN := Color(0.3, 1.9, 2.3)

var player: Node3D
var enemy_element: String = "Fire"
var max_hp: float = 40.0
var hp: float = 40.0
var alive: bool = true
var move_speed: float = 3.0
var charge_time: float = 1.3
var charge_speed: float = 16.0
var whistle_radius: float = 6.0
var model_scale: float = 2.6
var model_yaw_deg: float = 0.0
var hover_height: float = 1.0
var bob_amount: float = 0.18
var steam_speed: float = 10.0
var recover_time: float = 1.4
var intro_time: float = 2.5
var bounds_x: float = 5.7
var bounds_z_min: float = -24.0
var bounds_z_max: float = 16.5
## Damage of secondary hazards as a fraction of a main attack.
var steam_fraction: float = 0.5
var ember_fraction: float = 0.25
var drop_fraction: float = 0.5
var wave_fraction: float = 1.0

var state: int = State.INTRO
var _t: float = 0.0
var _pace_time: float = 1.5
var _next_atk: int = Atk.RAIL
var _atk: int = Atk.RAIL
var _steam_n: int = 0
var _hit_done: bool = false
var _lock_dir: Vector3 = Vector3.FORWARD
var _lock_target: Vector3 = Vector3.ZERO
var _strafe: float = 1.0
var _trail_t: float = 0.0
var _ember_cd: float = 0.0
var _bob_t: float = 0.0
var _lift: float = 0.0 ## extra height from attacks (added to hover_height)

var _model: Node3D
var _mats: Array = []
var _thrusters: Array = []
var _hit_height: float = 1.6
var _glow: OmniLight3D
var _flash_tween: Tween
var _tele: MeshInstance3D
var _tele_mat: StandardMaterial3D
var _hazards: Array = []
var _audio: AudioStreamPlayer3D
static var _charge_snd: AudioStreamWAV
static var _fire_snd: AudioStreamWAV

func _ready() -> void:
	add_to_group("blade_target")
	# Body collision (enemy_body.gd): a solid, unpushable body sized from the model; minions slide round it.
	preload("res://scripts/enemy_body.gd").register(self, {"pinned": true})
	hp = max_hp
	var path := _find_model_path()
	var ps: PackedScene = load(path) as PackedScene if path != "" else null
	if ps != null:
		_build_custom_model(ps)
	else:
		_build_placeholder()
	_tele_mat = _unshaded(FLAME, 0.4)
	_tele = MeshInstance3D.new()
	_tele.top_level = true
	_tele.visible = false
	_tele.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_tele)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.55, 0.2)
	_glow.light_energy = 0.0
	_glow.omni_range = 9.0
	_glow.position = Vector3(0.0, hover_height + 1.2, 0.0)
	add_child(_glow)
	_audio = AudioStreamPlayer3D.new()
	_audio.unit_size = 14.0
	_audio.max_distance = 60.0
	add_child(_audio)
	_model.position.y = hover_height
	hp_changed.emit(hp, max_hp)

# ---------------------------------------------------------------- model

func _find_model_path() -> String:
	var d := DirAccess.open(MODEL_DIR)
	if d != null:
		for f in d.get_files():
			var lower := f.to_lower()
			if lower.begins_with("conductor_engine") and (lower.ends_with(".glb") or lower.ends_with(".gltf")):
				return MODEL_DIR + f
	return ""

func _build_custom_model(ps: PackedScene) -> void:
	var inst := ps.instantiate() as Node3D
	var acc: Array = []
	_collect_bounds(inst, Transform3D.IDENTITY, acc)
	var holder := Node3D.new()
	add_child(holder)
	holder.add_child(inst)
	if not acc.is_empty():
		var bb: AABB = acc[0]
		var k := model_scale / maxf(bb.size.y, 0.001)
		inst.scale = Vector3.ONE * k
		var c := bb.get_center()
		inst.position = -Vector3(c.x, bb.position.y, c.z) * k
	holder.rotation.y = deg_to_rad(model_yaw_deg)
	_model = holder
	_hit_height = 0.55 * model_scale
	_collect_mats(_model)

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

func _collect_mats(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
				if src == null:
					continue
				var m := src.duplicate() as StandardMaterial3D
				m.emission_enabled = true
				m.emission = Color(1.0, 0.5, 0.2)
				m.emission_energy_multiplier = 0.0
				_mats.append(m)
				mi.set_surface_override_material(i, m)
	for c in node.get_children():
		_collect_mats(c)

func _std(col: Color, rough: float, metal: float, emit: float = 0.0, emit_col: Color = Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.emission_enabled = true
	m.emission = emit_col if emit_col != Color.BLACK else Color(1.0, 0.5, 0.2)
	m.emission_energy_multiplier = emit
	return m

func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _box_mesh(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

func _cyl_mesh(r: float, h: float, r_top: float = -1.0) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r if r_top < 0.0 else r_top
	c.bottom_radius = r
	c.height = h
	return c

func _sphere_mesh(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	return s

## Placeholder engine (about 2.4 units tall, 4.6 long, nose toward +Z before scaling): armoured boiler body, glowing cyberpunk
## face-plate with a visor and a grille, smokestack, cab, cowcatcher and four anti-grav thruster pods with flame trails.
func _build_placeholder() -> void:
	_model = Node3D.new()
	add_child(_model)
	var k := Node3D.new() # scaled body (the hover offset is applied to _model itself)
	k.scale = Vector3.ONE * (model_scale / 2.4)
	_model.add_child(k)
	var hull := _std(Color(0.16, 0.17, 0.22), 0.35, 0.75)
	var plate := _std(Color(0.36, 0.1, 0.1), 0.3, 0.7)
	var dark := _std(Color(0.06, 0.06, 0.09), 0.5, 0.8)
	var glow := _std(Color(0.6, 0.25, 0.05), 0.2, 0.0, 2.0, Color(1.0, 0.55, 0.15))
	var cyan := _std(Color(0.05, 0.3, 0.4), 0.2, 0.0, 1.8, Color(0.3, 0.95, 1.0))
	_mats.append(hull)
	_mats.append(plate)
	_part(k, _cyl_mesh(0.8, 3.2), hull, Vector3(0.0, 1.15, 0.2), Vector3(90.0, 0.0, 0.0)) # boiler
	for z in [-0.8, 0.2, 1.2]:
		_part(k, _cyl_mesh(0.83, 0.12), glow, Vector3(0.0, 1.15, z), Vector3(90.0, 0.0, 0.0)) # glowing boiler bands
	_part(k, _box_mesh(Vector3(1.7, 1.3, 1.3)), plate, Vector3(0.0, 1.55, -1.6)) # cab
	_part(k, _box_mesh(Vector3(1.0, 0.35, 0.05)), cyan, Vector3(0.0, 1.7, -0.94)) # cab window
	_part(k, _box_mesh(Vector3(1.9, 0.15, 1.5)), dark, Vector3(0.0, 2.25, -1.6)) # cab roof
	_part(k, _cyl_mesh(0.28, 0.9, 0.2), dark, Vector3(0.0, 2.15, 0.9)) # smokestack
	_part(k, _cyl_mesh(0.34, 0.12, 0.34), glow, Vector3(0.0, 2.62, 0.9))
	# Face-plate on the nose.
	_part(k, _cyl_mesh(0.84, 0.18), plate, Vector3(0.0, 1.15, 1.85), Vector3(90.0, 0.0, 0.0))
	_part(k, _box_mesh(Vector3(1.2, 0.2, 0.08)), cyan, Vector3(-0.0, 1.45, 1.96)) # visor slit
	_part(k, _sphere_mesh(0.14), glow, Vector3(-0.36, 1.45, 2.0)) # eyes
	_part(k, _sphere_mesh(0.14), glow, Vector3(0.36, 1.45, 2.0))
	for i in 5:
		_part(k, _box_mesh(Vector3(0.9 - absf(float(i) - 2.0) * 0.06, 0.05, 0.06)), cyan, Vector3(0.0, 0.8 + 0.1 * float(i), 1.97)) # grille
	_part(k, _box_mesh(Vector3(1.5, 0.5, 0.7)), dark, Vector3(0.0, 0.5, 1.95), Vector3(-25.0, 0.0, 0.0)) # cowcatcher
	_part(k, _sphere_mesh(0.2), glow, Vector3(0.0, 1.85, 1.9)) # headlamp
	# Hover pods: pairs under the body, each with a glowing disc and a flame trail.
	for sx in [-0.85, 0.85]:
		for z in [-1.2, 1.3]:
			_part(k, _cyl_mesh(0.34, 0.25, 0.3), dark, Vector3(sx, 0.35, z))
			_part(k, _cyl_mesh(0.32, 0.05), glow, Vector3(sx, 0.2, z))
			var p := CPUParticles3D.new()
			p.amount = 18
			p.lifetime = 0.5
			p.direction = Vector3(0.0, -1.0, 0.0)
			p.spread = 18.0
			p.initial_velocity_min = 1.5
			p.initial_velocity_max = 3.0
			p.gravity = Vector3.ZERO
			var qm := QuadMesh.new()
			qm.size = Vector2(0.18, 0.18)
			var sm := StandardMaterial3D.new()
			sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			sm.albedo_color = FLAME
			qm.material = sm
			p.mesh = qm
			p.position = Vector3(sx, 0.15, z)
			k.add_child(p)
			_thrusters.append(p)
	_hit_height = hover_height + 0.55 * model_scale

# ---------------------------------------------------------------- helpers

func _unshaded(col: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	return m

func _player_ok() -> bool:
	return player != null and is_instance_valid(player) and bool(player.get("controls_enabled"))

func _flat_to_player() -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3.ZERO
	var p := player.global_position - global_position
	p.y = 0.0
	return p

func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _face(dir: Vector3, delta: float, speed: float = 8.0) -> void:
	if dir.length_squared() > 0.0001:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), clampf(speed * delta, 0.0, 1.0))

func _face_now(dir: Vector3) -> void:
	if dir.length_squared() > 0.0001:
		rotation.y = atan2(dir.x, dir.z)

func _set_emission(e: float) -> void:
	for m in _mats:
		(m as StandardMaterial3D).emission_energy_multiplier = maxf(e, 0.0)
	if _glow != null:
		_glow.light_energy = e * 1.4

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
		var v := (sin(phase) * 0.6 + sin(phase * 3.0) * 0.15 + (randf() - 0.5) * noise) * env * 0.5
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
		_charge_snd = _make_tone(300.0, 1500.0, 1.3, 0.15) # rising train whistle
		_fire_snd = _make_tone(700.0, 90.0, 0.5, 0.8) # steam hiss
	_audio.stream = _charge_snd if charge else _fire_snd
	_audio.volume_db = 2.0
	_audio.play()

# ---------------------------------------------------------------- main loop

func _process(delta: float) -> void:
	_update_hazards(delta)
	if not alive:
		return
	_t += delta
	_bob_t += delta
	var hold := ((state == State.CHARGE or state == State.ACT) and _atk == Atk.RAIL) or (state == State.CHARGE and _atk == Atk.WHISTLE)
	if not hold:
		_lift = lerpf(_lift, 0.0, clampf(6.0 * delta, 0.0, 1.0))
	_model.position.y = hover_height + _lift + sin(_bob_t * 2.2) * bob_amount
	_model.rotation.z = sin(_bob_t * 1.3) * 0.03
	var to_p := _flat_to_player()
	match state:
		State.INTRO:
			_face(to_p, delta)
			_model.position.y = hover_height + sin(_bob_t * 2.2) * bob_amount + maxf(intro_time - _t, 0.0) * 0.6
			if _t >= intro_time:
				_enter_pace()
		State.PACE:
			_face(to_p, delta)
			var dist := to_p.length()
			var want := whistle_radius * 0.6 if _next_atk == Atk.WHISTLE else 7.0
			var dir := Vector3.ZERO
			if dist > want + 1.0:
				dir = to_p.normalized()
			elif dist < want - 1.5:
				dir = -to_p.normalized()
			dir += to_p.normalized().cross(Vector3.UP) * _strafe * 0.6
			if dir.length_squared() > 0.001:
				position += dir.normalized() * move_speed * delta
				_clamp_pos()
			if _t >= _pace_time and _player_ok():
				_begin_charge()
		State.CHARGE:
			_update_charge(delta)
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

func _hide_tele() -> void:
	_tele.visible = false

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
	match _atk:
		Atk.RAIL:
			attack_started.emit("RAIL CHARGE")
			var pm := PlaneMesh.new()
			var length := minf(maxf(global_position.distance_to(_lock_target), 6.0) + 4.0, 40.0)
			pm.size = Vector2(2.6, length)
			_tele.mesh = pm
			_tele.material_override = _tele_mat
			_tele.scale = Vector3.ONE
			_tele.global_position = global_position + _lock_dir * (length * 0.5) + Vector3(0.0, 0.05, 0.0)
			_tele.global_rotation = Vector3(0.0, atan2(_lock_dir.x, _lock_dir.z), 0.0)
			_tele.visible = true
		Atk.STEAM:
			attack_started.emit("STEAM BURST")
			_tele.mesh = _cone_tele_mesh(_steam_half_angle(), 11.0)
			_tele.material_override = _tele_mat
			_tele.scale = Vector3.ONE
			_tele.global_position = global_position + Vector3(0.0, 0.06, 0.0)
			_tele.global_rotation = Vector3(0.0, atan2(_lock_dir.x, _lock_dir.z), 0.0)
			_tele.visible = true
		Atk.WHISTLE:
			attack_started.emit("WHISTLE SHOCKWAVE")
			var cm := CylinderMesh.new()
			cm.top_radius = 1.0
			cm.bottom_radius = 1.0
			cm.height = 0.04
			_tele.mesh = cm
			_tele.material_override = _tele_mat
			_tele.global_position = global_position + Vector3(0.0, 0.06, 0.0)
			_tele.global_rotation = Vector3.ZERO
			_tele.scale = Vector3(0.1, 1.0, 0.1)
			_tele.visible = true

func _steam_half_angle() -> float:
	return 30.0 if _steam_n % 2 == 0 else 45.0

## Flat triangle fan on the floor: apex at the origin, opening along +Z, so it can be rotated to face the lock direction.
func _cone_tele_mesh(half_deg: float, length: float) -> ArrayMesh:
	var verts := PackedVector3Array([Vector3.ZERO])
	var steps := 10
	for i in steps + 1:
		var a := deg_to_rad(-half_deg + 2.0 * half_deg * float(i) / float(steps))
		verts.append(Vector3(sin(a) * length, 0.0, cos(a) * length))
	var idx := PackedInt32Array()
	for i in steps:
		idx.append_array([0, i + 2, i + 1]) # winding faces up (cull is disabled anyway)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func _update_charge(delta: float) -> void:
	var u := clampf(_t / maxf(charge_time, 0.05), 0.0, 1.0)
	var flicker := 0.6 + 0.4 * sin(_t * 30.0)
	_set_emission(1.6 * u)
	match _atk:
		Atk.RAIL:
			_lift = -hover_height * 0.6 * u # drops low and tilts like a bull lowering its head
			_tele_mat.albedo_color = Color(1.4 + 0.9 * flicker, 0.7, 0.2, 0.25 + 0.4 * u)
		Atk.STEAM:
			_face(_flat_to_player(), delta, 2.5)
			_lock_dir = Vector3(sin(rotation.y), 0.0, cos(rotation.y))
			_tele.global_position = global_position + Vector3(0.0, 0.06, 0.0)
			_tele.global_rotation = Vector3(0.0, rotation.y, 0.0)
			_tele_mat.albedo_color = Color(1.8, 0.9 + 0.5 * flicker, 0.6, 0.15 + 0.4 * u)
		Atk.WHISTLE:
			_face(_flat_to_player(), delta, 4.0)
			_lift = 1.3 * sin(u * PI * 0.5)
			_tele.global_position = global_position + Vector3(0.0, 0.06, 0.0)
			var r := maxf(u * whistle_radius * 1.5, 0.1)
			_tele.scale = Vector3(r, 1.0, r)
			_tele_mat.albedo_color = Color(2.2, 0.5 + 0.6 * flicker, 0.2, 0.2 + 0.4 * u * flicker)
	if _t >= charge_time:
		_start_act()

func _start_act() -> void:
	state = State.ACT
	_t = 0.0
	_hit_done = false
	_trail_t = 0.0
	_sfx(false)
	_tele.visible = false
	match _atk:
		Atk.RAIL:
			pass
		Atk.STEAM:
			_fire_steam()
		Atk.WHISTLE:
			_whistle()

func _update_act(delta: float) -> void:
	match _atk:
		Atk.RAIL:
			position += _lock_dir * charge_speed * delta
			var before := position
			_clamp_pos()
			var hit_wall := before.distance_squared_to(position) > 0.0001
			_trail_t -= delta
			if _trail_t <= 0.0:
				_trail_t = 0.22
				_spawn_ember(global_position)
			if not _hit_done and _player_ok() and _flat_to_player().length() < 2.2 and player.global_position.y < 1.7:
				_hit_done = true
				hit_player.emit(self, 1.0)
			var reached := _flat_dist(global_position, _lock_target) < 1.0 and _t > 0.3
			if hit_wall or reached or _t > 3.0:
				_state_recover()
		Atk.STEAM:
			if _t >= 0.5:
				_state_recover()
		Atk.WHISTLE:
			_lift = lerpf(_lift, 0.0, clampf(10.0 * delta, 0.0, 1.0))
			if _t >= 0.5:
				_state_recover()

func _state_recover() -> void:
	_set_emission(0.0)
	state = State.RECOVER
	_t = 0.0
	_hide_tele()

# ---------------------------------------------------------------- hazards

func _fire_steam() -> void:
	var origin := global_position + Vector3(0.0, hover_height + 0.9, 0.0) + _lock_dir * 1.8
	var half := _steam_half_angle()
	var n := 7 if _steam_n % 2 == 0 else 11
	_steam_n += 1
	var base := atan2(_lock_dir.x, _lock_dir.z)
	for i in n:
		var a := base + deg_to_rad(-half + 2.0 * half * float(i) / float(n - 1))
		_spawn_shot(origin, Vector3(sin(a), 0.0, cos(a)))
	_burst(origin, 50, STEAM)

func _spawn_shot(origin: Vector3, dir: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _sphere_mesh(0.3)
	mi.material_override = _std(Color(0.9, 0.9, 0.95), 0.6, 0.0, 1.4, Color(1.0, 0.8, 0.6))
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = origin
	_hazards.append({"kind": Hz.SHOT, "node": mi, "vel": dir * steam_speed, "life": 3.2})

func _spawn_ember(pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.3
	cm.bottom_radius = 1.3
	cm.height = 0.05
	mi.mesh = cm
	var mat := _unshaded(Color(2.2, 0.8, 0.2), 0.5)
	mi.material_override = mat
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = Vector3(pos.x, 0.05, pos.z)
	_hazards.append({"kind": Hz.EMBER, "node": mi, "life": 4.0, "max": 4.0, "mat": mat})

func _spawn_drop(pos: Vector3, delay: float) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.5
	cm.bottom_radius = 1.5
	cm.height = 0.05
	mi.mesh = cm
	var mat := _unshaded(Color(2.4, 0.4, 0.2), 0.35)
	mi.material_override = mat
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = Vector3(pos.x, 0.07, pos.z)
	_hazards.append({"kind": Hz.DROP, "node": mi, "life": delay, "max": delay, "mat": mat})

func _whistle() -> void:
	# Expanding shockwave ring: hits once as its edge passes the player, unless they are airborne.
	var ring := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 0.4
	ring.mesh = cm
	var rm := _unshaded(Color(2.4, 1.3, 0.5), 0.7)
	ring.material_override = rm
	ring.top_level = true
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	ring.global_position = Vector3(global_position.x, 0.25, global_position.z)
	ring.scale = Vector3(0.5, 1.0, 0.5)
	_hazards.append({"kind": Hz.WAVE, "node": ring, "life": 0.9, "max": 0.9, "mat": rm, "hit": false})
	_burst(global_position + Vector3(0.0, hover_height, 0.0), 70, FLAME)
	# Coal embers rain down around the player.
	var centre := player.global_position if player != null else global_position
	for i in 4:
		var a := randf() * TAU
		var d := randf_range(1.0, 5.0)
		var p := centre + Vector3(cos(a) * d, 0.0, sin(a) * d)
		p.x = clampf(p.x, -bounds_x, bounds_x)
		p.z = clampf(p.z, bounds_z_min, bounds_z_max)
		_spawn_drop(p, 0.9 + 0.25 * float(i))

func _update_hazards(delta: float) -> void:
	_ember_cd = maxf(_ember_cd - delta, 0.0)
	var i := _hazards.size() - 1
	while i >= 0:
		var h: Dictionary = _hazards[i]
		var node := h["node"] as Node3D
		var remove := false
		if node == null or not is_instance_valid(node):
			_hazards.remove_at(i)
			i -= 1
			continue
		h["life"] = float(h["life"]) - delta
		var ppos := player.global_position if (player != null and is_instance_valid(player)) else Vector3(9999.0, 0.0, 9999.0)
		match int(h["kind"]):
			Hz.SHOT:
				node.global_position += (h["vel"] as Vector3) * delta
				var np := node.global_position
				if absf(np.x) > bounds_x + 1.0 or np.z < bounds_z_min - 3.0 or np.z > bounds_z_max + 3.0 or float(h["life"]) <= 0.0:
					remove = true
				elif _player_ok() and _flat_dist(np, ppos) < 0.8 and absf(np.y - (ppos.y + 0.9)) < 0.9:
					hit_player.emit(self, steam_fraction)
					_burst(np, 12, STEAM)
					remove = true
			Hz.EMBER:
				var m := h["mat"] as StandardMaterial3D
				var f := clampf(float(h["life"]) / float(h["max"]), 0.0, 1.0)
				m.albedo_color.a = 0.5 * minf(f * 3.0, 1.0)
				if _ember_cd <= 0.0 and _player_ok() and _flat_dist(node.global_position, ppos) < 1.4 and ppos.y < 0.8:
					_ember_cd = 0.8
					hit_player.emit(self, ember_fraction)
				if float(h["life"]) <= 0.0:
					remove = true
			Hz.DROP:
				var m2 := h["mat"] as StandardMaterial3D
				var u := 1.0 - clampf(float(h["life"]) / float(h["max"]), 0.0, 1.0)
				m2.albedo_color.a = 0.2 + 0.5 * u
				if float(h["life"]) <= 0.0:
					_burst(node.global_position + Vector3(0.0, 0.5, 0.0), 30, FLAME)
					if _player_ok() and _flat_dist(node.global_position, ppos) < 1.6 and ppos.y < 1.5:
						hit_player.emit(self, drop_fraction)
					remove = true
			Hz.WAVE:
				var m3 := h["mat"] as StandardMaterial3D
				var u2 := 1.0 - clampf(float(h["life"]) / float(h["max"]), 0.0, 1.0)
				var r := lerpf(0.5, whistle_radius * 1.5, u2)
				node.scale = Vector3(r, 1.0, r)
				m3.albedo_color.a = 0.7 * (1.0 - u2)
				if not bool(h["hit"]) and _player_ok() and absf(_flat_dist(node.global_position, ppos) - r) < 1.0 and ppos.y < 0.9:
					h["hit"] = true
					hit_player.emit(self, wave_fraction)
				if float(h["life"]) <= 0.0:
					remove = true
		if remove:
			node.queue_free()
			_hazards.remove_at(i)
		i -= 1

func _clear_hazards() -> void:
	for h in _hazards:
		var n := h["node"] as Node
		if n != null and is_instance_valid(n):
			n.queue_free()
	_hazards.clear()

func _burst(pos: Vector3, amount: int, col: Color) -> void:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 8.0
	p.gravity = Vector3(0.0, -6.0, 0.0)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.14, 0.14)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.albedo_color = col
	qm.material = sm
	p.mesh = qm
	p.top_level = true
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.5).timeout.connect(p.queue_free)

# ---------------------------------------------------------------- damage

func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, (_model.position.y if _model != null else hover_height) + 0.55 * model_scale, 0.0)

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
	_clear_hazards()
	for p in _thrusters:
		(p as CPUParticles3D).emitting = false # anti-grav cuts out
	var origin := get_hit_center()
	_burst(origin, 160, FLAME)
	defeated.emit(self)
	var tw := create_tween()
	tw.tween_property(_model, "position:y", 0.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN) # crashes to the deck
	tw.tween_callback(func() -> void: _burst(global_position + Vector3(0.0, 0.8, 0.0), 120, FLAME))
	tw.tween_method(_set_emission, 2.0, 4.0, 0.3)
	tw.tween_property(_model, "scale", Vector3.ONE * 0.02, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_interval(1.5)
	tw.tween_callback(queue_free)
