extends Node3D
## Mirror Car enemies (mirror_car_1), built entirely in code (placeholder visuals) like hive_enemy.gd.
##   Kind.MIMIC (enemy_mirror_mimic): chrome humanoid that steps out of a Mirror Panel. Walks at the player, telegraphs a
##                                    glowing arm swing, then strikes. Every few seconds it turns fully mirrored: while the
##                                    bright "REFLECT" glow is on, blade hits bounce off (no damage) -- wait it out, then slash.
##   Kind.SHARD (enemy_mirror_shard): floating mirror shard. Orbits the player, telegraphs (flashes), dives, retreats.
## Both join "blade_target" (alive / get_hit_center() / take_hit()). Tunables are pushed in by mirror_car_1.gd BEFORE add_child.
## Optional custom models (if present they replace the placeholder; front must face +Z, feet at y=0 for the mimic):
##   res://assets/enemies/mirror_mimic.glb, res://assets/enemies/mirror_shard.glb

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D)

enum Kind { MIMIC, SHARD, STALKER, PRISM }
enum State { IDLE, WALK, HOVER, TELEGRAPH, STRIKE, RETREAT, RECOVER }

const DataChips := preload("res://scripts/data_chips.gd")
const FIELD_X_LIMIT := 12.4 # doubled floor (was 5.9)
const FIELD_Z_MIN := -72.0 # doubled floor (was -26.5)
const FIELD_Z_MAX := 17.0
const MODEL_PATHS := [
	"res://assets/enemies/mirror_mimic.glb",
	"res://assets/enemies/mirror_shard.glb",
	"res://assets/enemies/mirror_stalker.glb",
	"res://assets/enemies/prism_mimic.glb",
]
const MODEL_HEIGHTS := [1.8, 0.9, 1.8, 1.8]
const ICE := Color(0.45, 1.6, 2.2)
const VIOLET := Color(1.5, 0.5, 2.1)
const GOLD := Color(2.3, 1.7, 0.5)
const BOLT_SPEED := 17.0

var kind: int = Kind.MIMIC
var hp: float = 3.0
var alive: bool = true
var player: Node3D = null
var contact_damage: float = 10.0

# Exposed (via mirror_car_1.gd) tuning.
var humanoid_move_speed: float = 3.0
var humanoid_attack_cooldown: float = 1.0
var humanoid_hp: float = 3.0
var reflect_interval: float = 4.5
var reflect_duration: float = 1.3

var state: int = State.IDLE
var _t: float = 0.0
var _time: float = 0.0
var _phase: float = 0.0
var _rig: Node3D
var _use_model: bool = false
var _flash_entries: Array = []
var _flash_tween: Tween
var _hit_offset: Vector3 = Vector3(0.0, 1.0, 0.0)
var _struck: bool = false

# mimic
var _reflecting: bool = false
var _reflect_clock: float = 0.0
var _body_mat: StandardMaterial3D
var _arm_r: Node3D
var _arm_l: Node3D
var _leg_r: Node3D
var _leg_l: Node3D
var _visor_mat: StandardMaterial3D

# shard
var _orbit: float = 0.0
var _orbit_dir: float = 1.0
var _hover_time: float = 1.6
var _lock: Vector3
var _shard_mat: StandardMaterial3D

# stalker / prism
var _strafe_dir: float = 1.0
var _strafe_time: float = 2.0
var _dash_dir: Vector3 = Vector3.ZERO
var _glint_light: OmniLight3D
var _aim_line: MeshInstance3D
var _fire_cd: float = 1.5
var _bolts: Array = []

func _is_humanoid() -> bool:
	return kind != Kind.SHARD

## Body collision (enemy_body.gd): sized from the model once _ready() is done; pushes go through _clamp_field().
const EnemyBody := preload("res://scripts/enemy_body.gd")

func _ready() -> void:
	add_to_group("blade_target")
	EnemyBody.register(self)
	_phase = randf() * TAU
	_orbit = randf() * TAU
	_orbit_dir = 1.0 if randf() < 0.5 else -1.0
	_reflect_clock = reflect_interval * randf_range(0.5, 1.0)
	_rig = Node3D.new()
	add_child(_rig)
	if _is_humanoid():
		hp = humanoid_hp
		contact_damage = 15.0 if kind != Kind.PRISM else 12.0
		_hit_offset = Vector3(0.0, 1.0, 0.0)
		_strafe_dir = 1.0 if randf() < 0.5 else -1.0
		_strafe_time = randf_range(1.5, 2.5)
		_fire_cd = randf_range(1.0, 2.0)
		_use_model = _attach_model()
		if not _use_model:
			_build_mimic()
		state = State.WALK
	else:
		hp = 2.0
		contact_damage = 10.0
		_hit_offset = Vector3.ZERO
		_use_model = _attach_model()
		if not _use_model:
			_build_shard()
		state = State.HOVER
		_hover_time = randf_range(1.0, 2.0)

# ---------------------------------------------------------------- helpers

func _mat(col: Color, rough: float = 0.15, metal: float = 0.9, emis: Color = Color(0, 0, 0, 1), energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emis
		m.emission_energy_multiplier = energy
	_flash_entries.append({"mat": m, "color": emis, "energy": energy})
	return m

func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _box(parent: Node3D, size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _mesh(parent, bm, mat, pos)

func _targetable() -> bool:
	return player != null and is_instance_valid(player) and bool(player.get("controls_enabled"))

func _player_pos() -> Vector3:
	if player != null and is_instance_valid(player):
		return player.global_position
	return Vector3(1.0e6, 0.0, 1.0e6)

func _flat_to_player() -> Vector3:
	var p := _player_pos() - global_position
	p.y = 0.0
	return p

func _face(dir: Vector3, speed: float, delta: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), clampf(speed * delta, 0.0, 1.0))

func _clamp_field() -> void:
	position.x = clampf(position.x, -FIELD_X_LIMIT, FIELD_X_LIMIT)
	position.z = clampf(position.z, FIELD_Z_MIN, FIELD_Z_MAX)

func get_hit_center() -> Vector3:
	return global_position + _hit_offset

## Called by the car after a player respawn so nothing is mid-attack.
func reset_to_idle() -> void:
	if not alive:
		return
	_t = 0.0
	state = State.WALK if _is_humanoid() else State.HOVER
	if _aim_line != null:
		_aim_line.visible = false

# ---------------------------------------------------------------- optional glb models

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

func _attach_model() -> bool:
	var path: String = MODEL_PATHS[kind]
	if not ResourceLoader.exists(path):
		return false
	var ps := load(path) as PackedScene
	if ps == null:
		return false
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return false
	var acc: Array = []
	_collect_bounds(inst, Transform3D.IDENTITY, acc)
	if acc.is_empty():
		inst.free()
		return false
	var bb: AABB = acc[0]
	var s: float = float(MODEL_HEIGHTS[kind]) / maxf(bb.size.y, 0.001)
	var holder := Node3D.new()
	holder.scale = Vector3.ONE * s
	var c := bb.get_center()
	var base_y := bb.position.y if _is_humanoid() else c.y
	holder.position = -Vector3(c.x, base_y, c.z) * s
	holder.add_child(inst)
	_rig.add_child(holder)
	return true

# ---------------------------------------------------------------- build: placeholders

func _build_mimic() -> void:
	var tint := ICE
	if kind == Kind.STALKER:
		tint = VIOLET
	elif kind == Kind.PRISM:
		tint = GOLD
	_body_mat = _mat(Color(0.78, 0.85, 0.92), 0.08, 1.0, tint, 0.25)
	_visor_mat = _mat(Color(0.05, 0.1, 0.15), 0.2, 0.2, tint, 1.6)
	if kind == Kind.PRISM:
		# Prism / Beam Mimic: a glass prism crowns the head; it glints before firing a bolt.
		var pr := PrismMesh.new()
		pr.size = Vector3(0.3, 0.42, 0.3)
		_mesh(_rig, pr, _visor_mat, Vector3(0.0, 2.05, 0.0))
		_aim_line = _box(self, Vector3(0.04, 0.04, 1.0), _neon_mat(GOLD), Vector3(0.0, 1.4, 0.5))
		_aim_line.visible = false
		_aim_line.top_level = true
	_box(_rig, Vector3(0.5, 0.65, 0.28), _body_mat, Vector3(0.0, 1.15, 0.0)) # torso
	_box(_rig, Vector3(0.4, 0.2, 0.26), _body_mat, Vector3(0.0, 0.72, 0.0)) # hips
	var head := SphereMesh.new()
	head.radius = 0.17
	head.height = 0.34
	_mesh(_rig, head, _body_mat, Vector3(0.0, 1.7, 0.0))
	_box(_rig, Vector3(0.26, 0.07, 0.1), _visor_mat, Vector3(0.0, 1.72, 0.12)) # visor
	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(0.34 * side, 1.4, 0.0)
		_rig.add_child(arm)
		_box(arm, Vector3(0.14, 0.62, 0.14), _body_mat, Vector3(0.0, -0.28, 0.0))
		var leg := Node3D.new()
		leg.position = Vector3(0.14 * side, 0.65, 0.0)
		_rig.add_child(leg)
		_box(leg, Vector3(0.17, 0.65, 0.17), _body_mat, Vector3(0.0, -0.32, 0.0))
		if side < 0.0:
			_arm_l = arm
			_leg_l = leg
		else:
			_arm_r = arm
			_leg_r = leg
	var glow := OmniLight3D.new()
	glow.light_color = tint
	glow.light_energy = 0.4
	glow.omni_range = 3.0
	glow.position = Vector3(0.0, 1.2, 0.0)
	_rig.add_child(glow)
	_glint_light = glow

func _neon_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	return m

func _build_shard() -> void:
	_shard_mat = _mat(Color(0.8, 0.9, 1.0), 0.05, 1.0, ICE, 0.7)
	var pm := PrismMesh.new()
	pm.size = Vector3(0.34, 0.8, 0.12)
	_mesh(_rig, pm, _shard_mat)
	var pm2 := PrismMesh.new()
	pm2.size = Vector3(0.22, 0.5, 0.1)
	var s2 := _mesh(_rig, pm2, _shard_mat, Vector3(0.0, -0.45, 0.0))
	s2.rotation.z = PI
	var glow := OmniLight3D.new()
	glow.light_color = ICE
	glow.light_energy = 0.4
	glow.omni_range = 2.5
	_rig.add_child(glow)

# ---------------------------------------------------------------- update

func _process(delta: float) -> void:
	if not alive:
		return
	_time += delta
	_t += delta
	_update_bolts(delta)
	match kind:
		Kind.MIMIC:
			_update_mimic(delta)
		Kind.STALKER:
			_update_stalker(delta)
		Kind.PRISM:
			_update_prism(delta)
		_:
			_update_shard(delta)

func _set_reflecting(on: bool) -> void:
	_reflecting = on
	if _body_mat != null:
		_body_mat.emission_energy_multiplier = 2.6 if on else 0.25
		_body_mat.albedo_color = Color(1.0, 1.0, 1.0) if on else Color(0.78, 0.85, 0.92)

func _update_mimic(delta: float) -> void:
	if _arm_r != null:
		var walking := state == State.WALK
		var sw := sin(_time * 7.0) * 0.5 if walking else 0.0
		_arm_l.rotation.x = sw
		_leg_r.rotation.x = sw
		_leg_l.rotation.x = -sw
		if state != State.TELEGRAPH and state != State.STRIKE:
			_arm_r.rotation.x = -sw
	# Reflect phase cycle (mirrored: blade hits bounce).
	_reflect_clock -= delta
	if _reflecting:
		if _reflect_clock <= 0.0:
			_set_reflecting(false)
			_reflect_clock = reflect_interval * randf_range(0.8, 1.2)
	elif _reflect_clock <= 0.0 and state != State.STRIKE:
		_set_reflecting(true)
		_reflect_clock = reflect_duration
	var to_p := _flat_to_player()
	var dist := to_p.length()
	match state:
		State.WALK:
			_face(to_p, 4.0, delta)
			if _targetable() and dist > 1.9:
				position += to_p.normalized() * humanoid_move_speed * delta
				_clamp_field()
			if _targetable() and dist <= 2.3:
				state = State.TELEGRAPH
				_t = 0.0
		State.TELEGRAPH:
			_face(to_p, 6.0, delta)
			if _arm_r != null:
				_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -2.6, clampf(12.0 * delta, 0.0, 1.0))
			if _visor_mat != null:
				_visor_mat.emission_energy_multiplier = 1.6 + 5.0 * absf(sin(_t * 26.0))
			if _t >= 0.55:
				state = State.STRIKE
				_t = 0.0
				_struck = false
				if _visor_mat != null:
					_visor_mat.emission_energy_multiplier = 1.6
		State.STRIKE:
			if _arm_r != null:
				_arm_r.rotation.x = 0.4
			if not _struck and _t >= 0.06:
				_struck = true
				var fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
				var now := _flat_to_player()
				if _targetable() and now.length() <= 2.9 and (now.length() < 1.3 or now.normalized().dot(fwd) > 0.3) and _player_pos().y < 1.8:
					hit_player.emit(self)
			if _t >= 0.28:
				state = State.RECOVER
				_t = 0.0
		State.RECOVER:
			if _t >= humanoid_attack_cooldown:
				state = State.WALK
				_t = 0.0

func _limbs_walk(on: bool) -> void:
	if _arm_r == null:
		return
	var sw := sin(_time * 8.0) * 0.5 if on else 0.0
	_arm_l.rotation.x = sw
	_arm_r.rotation.x = -sw
	_leg_r.rotation.x = sw
	_leg_l.rotation.x = -sw

## Mirror Stalker: circle-strafes at mid range, crouches (telegraph), then lunges in a fast straight dash.
func _update_stalker(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	match state:
		State.WALK:
			_limbs_walk(true)
			_face(to_p, 7.0, delta)
			if _targetable() and dist > 0.1:
				var dir := to_p.normalized()
				var tangent := Vector3(-dir.z, 0.0, dir.x) * _strafe_dir
				var radial := dir * clampf((dist - 4.0) * 0.8, -1.0, 1.0)
				position += (tangent + radial).normalized() * humanoid_move_speed * 1.2 * delta
				_clamp_field()
				if _t >= _strafe_time and dist <= 8.0:
					state = State.TELEGRAPH
					_t = 0.0
		State.TELEGRAPH:
			_limbs_walk(false)
			_face(to_p, 12.0, delta)
			_rig.scale = _rig.scale.lerp(Vector3(1.0, 0.8, 1.0), 1.0 - exp(-14.0 * delta))
			if _visor_mat != null:
				_visor_mat.emission_energy_multiplier = 1.6 + 5.0 * absf(sin(_t * 28.0))
			if _t >= 0.45:
				_dash_dir = to_p.normalized() if dist > 0.01 else Vector3(sin(rotation.y), 0.0, cos(rotation.y))
				state = State.STRIKE
				_t = 0.0
				_struck = false
				_rig.scale = Vector3.ONE
				if _visor_mat != null:
					_visor_mat.emission_energy_multiplier = 1.6
		State.STRIKE:
			position += _dash_dir * 16.0 * delta
			_clamp_field()
			if not _struck and _targetable() and _flat_to_player().length() < 1.3 and _player_pos().y < 1.8:
				_struck = true
				hit_player.emit(self)
			if _t >= 0.32 or _struck:
				state = State.RECOVER
				_t = 0.0
		State.RECOVER:
			_limbs_walk(false)
			if _t >= humanoid_attack_cooldown:
				state = State.WALK
				_t = 0.0
				_strafe_time = randf_range(1.5, 2.5)
				_strafe_dir = -_strafe_dir if randf() < 0.5 else _strafe_dir

## Prism / Beam Mimic: keeps its distance, glints (prism flares, aim line shows), then fires a fast bolt along the
## locked line. The bolt travels slowly enough to dodge (C-key roll or sidestep).
func _update_prism(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	_fire_cd -= delta
	match state:
		State.WALK:
			_limbs_walk(true)
			_face(to_p, 6.0, delta)
			if _targetable() and dist > 0.1:
				var dir := to_p.normalized()
				var tangent := Vector3(-dir.z, 0.0, dir.x) * _strafe_dir
				var radial := dir * clampf((dist - 8.0) * 0.6, -1.0, 1.0)
				position += (tangent * 0.5 + radial).normalized() * humanoid_move_speed * 0.8 * delta
				_clamp_field()
				if _fire_cd <= 0.0:
					state = State.TELEGRAPH
					_t = 0.0
					_lock = _player_pos() + Vector3(0.0, 0.9, 0.0)
		State.TELEGRAPH:
			_limbs_walk(false)
			_face(to_p, 10.0, delta)
			var glint := clampf(_t / 0.7, 0.0, 1.0)
			if _visor_mat != null:
				_visor_mat.emission_energy_multiplier = 1.6 + 9.0 * glint * absf(sin(_t * 24.0))
			if _glint_light != null:
				_glint_light.light_energy = 0.4 + 2.5 * glint
			if _t < 0.45:
				_lock = _player_pos() + Vector3(0.0, 0.9, 0.0) # tracks, then locks for the last 0.25s
			var from := global_position + Vector3(0.0, 1.5, 0.0)
			if _aim_line != null:
				var ln := _lock - from
				if ln.length() > 0.1:
					_aim_line.visible = true
					_aim_line.global_position = from + ln * 0.5
					_aim_line.look_at(_lock, Vector3.UP)
					_aim_line.scale = Vector3(1.0, 1.0, ln.length())
			if _t >= 0.7:
				if _aim_line != null:
					_aim_line.visible = false
				if _glint_light != null:
					_glint_light.light_energy = 0.4
				if _visor_mat != null:
					_visor_mat.emission_energy_multiplier = 1.6
				_fire_bolt(from, (_lock - from).normalized())
				state = State.RECOVER
				_t = 0.0
		State.RECOVER:
			_limbs_walk(false)
			if _t >= humanoid_attack_cooldown:
				state = State.WALK
				_t = 0.0
				_fire_cd = randf_range(0.6, 1.6)
				_strafe_dir = -_strafe_dir if randf() < 0.5 else _strafe_dir

func _fire_bolt(from: Vector3, dir: Vector3) -> void:
	var b := Node3D.new()
	b.top_level = true
	var sm := SphereMesh.new()
	sm.radius = 0.18
	sm.height = 0.36
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	mi.material_override = _neon_mat(Color(2.4, 1.9, 0.6))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.add_child(mi)
	add_child(b)
	b.global_position = from
	_bolts.append({"node": b, "dir": dir, "life": 2.2})

func _update_bolts(delta: float) -> void:
	for i in range(_bolts.size() - 1, -1, -1):
		var d: Dictionary = _bolts[i]
		var b: Node3D = d["node"]
		d["life"] = float(d["life"]) - delta
		var hit := false
		if is_instance_valid(b):
			b.global_position += (d["dir"] as Vector3) * BOLT_SPEED * delta
			if _targetable() and b.global_position.distance_to(_player_pos() + Vector3(0.0, 0.9, 0.0)) < 0.7:
				hit = true
				hit_player.emit(self)
		if hit or float(d["life"]) <= 0.0 or absf(b.global_position.x) > 7.0:
			if is_instance_valid(b):
				b.queue_free()
			_bolts.remove_at(i)

func _update_shard(delta: float) -> void:
	_rig.rotation.y += delta * 2.5
	if not _targetable():
		return
	var pp := _player_pos()
	var chest := pp + Vector3(0.0, 0.9, 0.0)
	match state:
		State.HOVER:
			_orbit += delta * 1.0 * _orbit_dir
			var target := pp + Vector3(cos(_orbit), 0.0, sin(_orbit)) * 4.5
			target.y = 1.7 + sin(_time * 3.0 + _phase) * 0.25
			position = position.move_toward(target, 6.0 * delta)
			_face(chest - global_position, 8.0, delta)
			if _t >= _hover_time:
				state = State.TELEGRAPH
				_t = 0.0
		State.TELEGRAPH:
			_lock = chest
			_rig.rotation.y += delta * 12.0
			if _shard_mat != null:
				_shard_mat.emission_energy_multiplier = 0.7 + 5.0 * absf(sin(_t * 30.0))
			if _t >= 0.55:
				state = State.STRIKE
				_t = 0.0
				_struck = false
		State.STRIKE:
			var dir := _lock - global_position
			if dir.length() > 0.05:
				position += dir.normalized() * 14.0 * delta
			if not _struck and global_position.distance_to(chest) < 1.0:
				_struck = true
				hit_player.emit(self)
			if _struck or _t >= 0.5 or global_position.distance_to(_lock) < 0.2:
				state = State.RETREAT
				_t = 0.0
				if _shard_mat != null:
					_shard_mat.emission_energy_multiplier = 0.7
		State.RETREAT:
			var away := global_position - chest
			away.y = maxf(away.y, 0.0) + 0.6
			position += away.normalized() * 6.0 * delta
			if _t >= 1.1:
				state = State.HOVER
				_t = 0.0
				_hover_time = randf_range(1.2, 2.4)
	position.y = clampf(position.y, 0.6, 5.0)
	_clamp_field()

# ---------------------------------------------------------------- damage

func take_hit(damage: float) -> void:
	if not alive:
		return
	if kind == Kind.MIMIC and _reflecting:
		_flash()
		return
	DataChips.note_hit(self)
	hp -= damage
	_flash()
	_spark_burst(false)
	if hp <= 0.0:
		_die()

func _flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_method(_apply_flash, 1.0, 0.0, 0.18)

func _apply_flash(v: float) -> void:
	for e in _flash_entries:
		var m := e["mat"] as StandardMaterial3D
		if m == null:
			continue
		var base_c: Color = e["color"]
		var base_e: float = e["energy"]
		if base_e <= 0.0 and v <= 0.0:
			continue
		m.emission_enabled = true
		m.emission = base_c.lerp(Color(1.0, 1.0, 1.0), v)
		if m == _body_mat and _reflecting:
			base_e = 2.6
		m.emission_energy_multiplier = base_e + v * 3.0

func _spark_burst(big: bool) -> void:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 40 if big else 14
	p.lifetime = 0.55
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.5 if big else 3.5
	p.gravity = Vector3(0.0, -7.0, 0.0)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.08, 0.08)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(0.7, 2.0, 2.4)
	qm.material = mat
	p.mesh = qm
	get_parent().add_child(p)
	p.global_position = get_hit_center()
	p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)

func _die() -> void:
	alive = false
	for d in _bolts:
		if is_instance_valid(d["node"]):
			(d["node"] as Node).queue_free()
	_bolts.clear()
	if _aim_line != null:
		_aim_line.visible = false
	remove_from_group("blade_target")
	_spark_burst(true)
	DataChips.on_enemy_defeated(self)
	defeated.emit(self)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
