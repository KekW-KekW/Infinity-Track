extends "res://scripts/car_enemy_base.gd"
## Hivemind car enemies (hivemind_car_1). The bodies are sculpted models in assets/hivemind/*.glb, drawn with the hive shaders:
##   Kind.HOST     Hivemind Host: rooted on the middle platform. The head follows Space Nomad, hoses and jaw tentacles writhe, brain sacs
##        pulse. Charges a telegraphed pulse ring (hurts inside the ring, speeds up and wakes the hive) and calls Bio-Wasps (the car spawns them).
##   Kind.CREATURE Tech-Tick: eight legs placed on the surface step by step. Crawls on walls, walkways and bays until provoked (Space Nomad
##        comes close, it is hit, or the Host pulses), then leaps down, rushes, crouches (telegraph) and lunges.
##   Kind.MOTH     Bio-Wasp: darts about in the upper air, flashes, dives at Space Nomad and lingers low for a moment before climbing again.
## Models face +Z. Tunables are pushed in by hivemind_car_1.gd BEFORE add_child. Glow, hit flash and the dead look are per-instance shader
## values (flash / alert / dead), so every unit shares the same materials.

const Mats := preload("res://scripts/hivemind_materials.gd")
const Builder := preload("res://scripts/hivemind_builder.gd")
const Nav := preload("res://scripts/hivemind_nav.gd")

enum Kind { HOST, CREATURE, MOTH }
enum State { MOVE, WINDUP, STRIKE, RECOVER, CRAWL, LEAP }

const FILES := ["hive_host", "hive_tick", "hive_wasp"]
## Material per part of each model.
const SKIN := [
	{"head_resin": "hostskin", "base_resin": "hostskin", "head_flesh": "tentacle", "base_flesh": "tentacle", "head_tooth": "tooth", "head_eye": "eye", "head_eyemag": "eyemag", "head_sac": "sac", "head_hose": "hose", "head_hoseglow": "hoseglow", "crown_hose": "crown", "crown_hoseglow": "crownglow", "base_hose": "hose", "base_hoseglow": "hoseglow", "base_egg": "egg", "base_vein": "vein"},
	{"body_armor": "armor", "body_glow": "glow"},
	{"body_fur": "fur", "body_eye": "eye", "body_sac": "sting", "body_bead": "glow", "body_leg": "leg"},
]
const UPPER := 0.42   # tick leg segments
const LOWER := 0.78

static var _cache: Dictionary = {}

var kind: int = Kind.CREATURE
## Starting hp (set in _ready; RunManager scales it together with hp). A barrel blast takes a fraction of this.
var max_hp: float = 0.0
var move_speed: float = 3.4
var unit_scale: float = 1.0
var enemy_3d_match_scale: float = 1.0
## Turns the model 180 degrees if it ends up facing away from Space Nomad.
var unit_flip: bool = false
var pulse_interval: float = 6.5
var pulse_radius: float = 6.5
var pulse_windup: float = 1.1
var buff_duration: float = 6.0
var buff_speed_mult: float = 1.35
## A Tech-Tick wakes up when Space Nomad comes this close (metres).
var aggro_range: float = 9.5
## Data Chips for a kill: the minimum for a slow one up to the maximum for a fast one.
var chip_min: int = 1
var chip_max: int = 3
var nav: Nav
## Starts on the side wall (ticks): -1 left, 1 right, 0 = on the floor.
var wall_side: float = 0.0

var state: int = State.MOVE
var buff_left: float = 0.0
var provoked: bool = false
## Seconds left of being stunned (see stun()).
var stun_left: float = 0.0

var _body: Node3D
var _fit: float = 1.0
var _meshes: Array[MeshInstance3D] = []
var _alert: float = 0.0
var _alert_color: Color = Color.WHITE
var _alert_set: float = -1.0
var _struck: bool = false
var _dash_dir: Vector3 = Vector3.FORWARD
# host
var _head: Node3D
var _crown: Array[MeshInstance3D] = []
var _yaw: float = 0.0
var _ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _pulse_light: OmniLight3D
var _call: float = 0.0
# tick
var _legs: Array[Dictionary] = []
var _up: Vector3 = Vector3.UP
var _fwd: Vector3 = Vector3.BACK
var _vel: Vector3 = Vector3.ZERO
var _crouch: float = 0.0
var _home: Vector3
var _wander: Vector3
var _wander_t: float = 0.0
var _leap_from: Vector3
var _leap_to: Vector3
var _think: float = 0.0
var _dir: Vector3 = Vector3.ZERO
# wasp
var _wings: Array[Dictionary] = []
var _goal: Vector3
var _goal_t: float = 0.0
var _next_dive: float = 3.0
var _bank: float = 0.0
# stun
var _stars: Node3D
static var _star_mesh: ArrayMesh
static var _star_mat: StandardMaterial3D

func _ready() -> void:
	add_to_group("hivemind_unit")
	max_hp = maxf(max_hp, hp)
	_fit = maxf(unit_scale * enemy_3d_match_scale, 0.05)
	_time = randf() * 6.0
	match kind:
		Kind.HOST:
			contact_damage = 14.0
			spark_color = Color(2.0, 0.5, 1.7)
			enemy_collision_radius_scale *= 0.6 # body round the trunk, not the outflung hoses
		Kind.MOTH:
			enemy_collision_radius_scale *= 0.6 # body round the abdomen, not the wingspan
			contact_damage = 9.0
			spark_color = Color(2.0, 0.5, 1.8)
			_hit_offset = Vector3.ZERO
			_next_dive = randf_range(2.5, 5.0)
			_goal = position
		_:
			contact_damage = 13.0
			spark_color = Color(0.5, 2.0, 2.2)
			_hit_offset = Vector3(0.0, 0.55 * _fit, 0.0)
			_home = position
			_wander = position
			state = State.CRAWL
			if wall_side != 0.0:
				_up = Vector3(-wall_side, 0.0, 0.0)
				_fwd = Vector3(0.0, 0.0, 1.0 if randf() < 0.5 else -1.0)
			else:
				_fwd = Vector3(sin(rotation.y), 0.0, cos(rotation.y))
			rotation = Vector3.ZERO
	super._ready()

# ---------------------------------------------------------------- bodies

static func _parts(k: int) -> Dictionary:
	if not _cache.has(k):
		_cache[k] = Mats.parts(FILES[k])
	return _cache[k]

func _part(parent: Node3D, mesh_name: String, mat: String, shadow: bool = true) -> MeshInstance3D:
	var mesh: Mesh = _parts(kind).get(mesh_name)
	if mesh == null:
		return null
	var mi := _mesh(parent, mesh, Mats.organic()[mat])
	mi.name = mesh_name
	if shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_meshes.append(mi)
	return mi

func _build_placeholder() -> void:
	_body = Node3D.new()
	_body.scale = Vector3.ONE * _fit
	_rig.add_child(_body)
	if unit_flip:
		_rig.rotation.y = PI
	match kind:
		Kind.HOST:
			_build_host()
		Kind.MOTH:
			_build_wasp()
		_:
			_build_tick()

func _build_host() -> void:
	_head = Node3D.new()
	_body.add_child(_head)
	var skin: Dictionary = SKIN[Kind.HOST]
	for n: String in skin:
		var mi := _part(_head if n.begins_with("head") else _body, n, skin[n], not n.ends_with("vein") and not n.ends_with("glow"))
		if mi != null and n.begins_with("crown"):
			mi.extra_cull_margin = 3.0
			_crown.append(mi)
	# a soft light on its face, and the brood glowing underneath
	var face := OmniLight3D.new()
	face.light_color = Color(1.0, 0.82, 0.86)
	face.light_energy = 1.1
	face.omni_range = 5.5
	face.position = Vector3(0.0, 2.9, 3.1)
	_head.add_child(face)
	_pulse_light = OmniLight3D.new()
	_pulse_light.light_color = Color(1.0, 0.3, 0.8)
	_pulse_light.light_energy = 2.0
	_pulse_light.omni_range = 8.0
	_pulse_light.position = Vector3(0.0, 1.2, 0.0)
	_body.add_child(_pulse_light)

func _build_tick() -> void:
	for n: String in SKIN[Kind.CREATURE]:
		_part(_body, n, SKIN[Kind.CREATURE][n])
	var zs := [0.42, 0.14, -0.14, -0.42]
	var reach := [0.62, 0.2, -0.24, -0.72]
	for k in 8:
		var s := -1.0 if k < 4 else 1.0
		var i := k % 4
		_legs.append({
			"u": _part(_rig, "leg_upper", "armor"), "l": _part(_rig, "leg_lower", "armor"), "g": _part(_rig, "leg_glow", "glow", false),
			"hip": Vector3(s * 0.27, 0.28, zs[i]), "rest": Vector3(s * (0.86 if i in [1, 2] else 0.74), 0.0, zs[i] + reach[i]),
			"foot": Vector3.ZERO, "from": Vector3.ZERO, "t": 1.0, "set": (i + (1 if s > 0.0 else 0)) % 2, "new": true})

func _build_wasp() -> void:
	for n: String in SKIN[Kind.MOTH]:
		_part(_body, n, SKIN[Kind.MOTH][n])
	for s: float in [-1.0, 1.0]:
		for w: Array in [["wing_fore", Vector3(0.12, 0.2, 0.08), 0.22, 0.0], ["wing_hind", Vector3(0.12, 0.17, -0.1), -0.42, 0.7]]:
			var pivot := Node3D.new()
			pivot.position = Vector3(s * w[1].x, w[1].y, w[1].z)
			_body.add_child(pivot)
			var mi := _part(pivot, w[0], "wing", false)
			if mi != null:
				mi.scale.x = s
			_wings.append({"n": pivot, "s": s, "sweep": w[2], "ph": w[3]})
	_body.scale *= 1.15

# ---------------------------------------------------------------- glow, flash

func _push(p: StringName, v: Variant) -> void:
	for m in _meshes:
		m.set_instance_shader_parameter(p, v)

func _apply_flash(v: float) -> void:
	_push(&"flash", v)

## Warning / buff glow, 0..1.
func _set_alert(c: Color, v: float) -> void:
	if absf(v - _alert_set) < 0.02 and (v <= 0.0 or c == _alert_color):
		return
	_alert_set = v
	_alert_color = c
	_push(&"alert", Color(c.r, c.g, c.b, v))

func _idle_glow() -> void:
	_set_alert(Color(1.0, 0.35, 0.85), (0.3 + 0.12 * sin(_time * 7.0)) if buff_left > 0.0 else 0.0)

func _spd() -> float:
	return buff_speed_mult if buff_left > 0.0 else 1.0

# ---------------------------------------------------------------- update

func _update_enemy(delta: float) -> void:
	buff_left = maxf(buff_left - delta, 0.0)
	if stun_left > 0.0:
		_update_stunned(delta)
		return
	match kind:
		Kind.HOST:
			_update_host(delta)
		Kind.MOTH:
			_update_wasp(delta)
		_:
			_update_tick(delta)

## Wakes a Tech-Tick (the car also calls it for neighbours of a tick that was hit).
func provoke() -> void:
	if provoked or not alive:
		return
	provoked = true
	if kind != Kind.CREATURE or state != State.CRAWL or stun_left > 0.0:
		return
	if wall_side != 0.0:
		_start_leap()
	else:
		state = State.MOVE
		_t = 0.0

func _on_hit() -> void:
	provoke()

# ---------------------------------------------------------------- stunned

## Knocks a Tech-Tick or Bio-Wasp out for a while: it stops attacking, wall ticks drop to the floor, wasps sink within blade reach, and little
## yellow stars circle above it. The car calls this on the whole hive when the Host falls. Hits still count and do not wake it early.
func stun(seconds: float) -> void:
	if not alive or kind == Kind.HOST or seconds <= 0.0:
		return
	stun_left = maxf(stun_left, seconds)
	buff_left = 0.0
	_struck = true
	_set_alert(Color.WHITE, 0.0)
	if kind == Kind.MOTH:
		state = State.MOVE
		_vel *= 0.3
	elif wall_side != 0.0:
		state = State.LEAP
		_t = 0.0
		_leap_from = position
		_leap_to = position + Vector3(-wall_side * 1.2, 0.0, 0.0)
		if nav != null:
			_leap_to = nav.nearest_free(_leap_to)
			_leap_to.y = nav.height(_leap_to)
		wall_side = 0.0
	elif state != State.LEAP:
		state = State.MOVE
	_show_stars()

func _update_stunned(delta: float) -> void:
	stun_left = maxf(stun_left - delta, 0.0)
	if kind == Kind.MOTH:
		var rest := nav.nearest_free(position) if nav != null else position
		rest.y = _ground(rest) + 1.1
		_fly(rest, 2.6, 12.0, delta)
		_body.rotation = Vector3(0.28 + sin(_time * 2.3) * 0.12, 0.0, sin(_time * 3.1) * 0.3)
		_body.position.y = sin(_time * 2.6) * 0.06
		_flap(17.0, 0.3)
	else:
		if state == State.LEAP: # off the wall first
			var k := clampf(_t / 0.45, 0.0, 1.0)
			position = _leap_from.lerp(_leap_to, k)
			position.y = lerpf(_leap_from.y, _leap_to.y, k * k)
			_up = _up.slerp(Vector3.UP, clampf(9.0 * delta, 0.0, 1.0)).normalized()
			if k >= 1.0:
				state = State.MOVE
		else:
			_walk(Vector3.ZERO, delta)
			_up = (_up + Vector3(sin(_time * 3.2), 0.0, cos(_time * 2.7)) * 0.012).normalized()
		_crouch = lerpf(_crouch, 1.25, clampf(7.0 * delta, 0.0, 1.0))
		_pose_tick(delta)
	if _stars != null:
		_stars.rotation.y += delta * 3.4
		var fade := clampf(stun_left / 0.35, 0.05, 1.0)
		for i in _stars.get_child_count():
			var s := _stars.get_child(i) as Node3D
			s.rotation.y += delta * 4.5
			s.position.y = sin(_time * 4.0 + i * 2.1) * 0.07
			s.scale = Vector3.ONE * move_toward(s.scale.x, fade, delta * 7.0)
	if stun_left <= 0.0:
		_hide_stars()
		_t = 0.0
		_goal_t = 0.0
		if kind == Kind.CREATURE and not provoked:
			state = State.CRAWL
			_home = position
			_wander = position

func _show_stars() -> void:
	if _stars != null:
		return
	if _star_mesh == null:
		_make_star()
	var wasp := kind == Kind.MOTH
	_stars = Node3D.new()
	_stars.name = "StunStars"
	_stars.position.y = (0.72 if wasp else 1.12) * _fit
	add_child(_stars)
	for i in 4:
		var a := TAU * i / 4.0
		var s := _mesh(_stars, _star_mesh, _star_mat, Vector3(cos(a), 0.0, sin(a)) * (0.48 if wasp else 0.6) * _fit)
		s.rotation.y = a
		s.scale = Vector3.ONE * 0.05

func _hide_stars() -> void:
	if _stars != null:
		_stars.queue_free()
		_stars = null

## A little plump five-pointed star, 0.26 m across.
static func _make_star() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for z: float in [-1.0, 1.0]:
		for i in 10:
			var p: Array[Vector3] = []
			for j in 2:
				var a := PI * 0.5 + TAU * (i + j) / 10.0
				var r := 0.13 if (i + j) % 2 == 0 else 0.06
				p.append(Vector3(cos(a) * r, sin(a) * r, 0.0))
			var tip := Vector3(0.0, 0.0, 0.045 * z)
			for v: Vector3 in ([tip, p[1], p[0]] if z > 0.0 else [tip, p[0], p[1]]):
				st.add_vertex(v)
	st.generate_normals()
	_star_mesh = st.commit()
	_star_mat = StandardMaterial3D.new()
	_star_mat.albedo_color = Color(1.0, 0.82, 0.12)
	_star_mat.roughness = 0.4
	_star_mat.emission_enabled = true
	_star_mat.emission = Color(1.0, 0.74, 0.08)
	_star_mat.emission_energy_multiplier = 1.1

# ---------------------------------------------------------------- Tech-Tick

func _start_leap() -> void:
	state = State.LEAP
	_t = 0.0
	_leap_from = position
	var aim := _player_pos() if _targetable() else position + Vector3(-wall_side * 3.0, 0.0, 0.0)
	var flat := Vector3(aim.x - position.x, 0.0, aim.z - position.z).limit_length(4.2)
	_leap_to = position + flat
	if nav != null:
		_leap_to = nav.nearest_free(_leap_to)
		_leap_to.y = nav.height(_leap_to)
	wall_side = 0.0

func _ground(p: Vector3) -> float:
	return nav.height(p) if nav != null else 0.0

## Body collision (enemy_body.gd). Ticks clinging to a wall have no body (an upright cylinder does not fit them); the Host is rooted;
## a leap follows its own arc.
func _body_active() -> bool:
	return not (kind == Kind.CREATURE and wall_side != 0.0)

func _body_pinned() -> bool:
	return kind == Kind.HOST or state == State.LEAP

func _body_push(offset: Vector3) -> void:
	var par := get_parent() as Node3D
	var off := par.global_basis.inverse() * offset if par != null else offset
	off.y = 0.0
	if kind == Kind.MOTH:
		position += off
		var lim := Builder.wall_x(signf(position.x), position.z) - 1.0
		position.x = clampf(position.x, -lim, lim)
		position.z = clampf(position.z, bounds.position.y, bounds.end.y)
		return
	var p := nav.slide(position, position + off) if nav != null else position + off
	p.y = position.y
	position = p

## The "hivemind_unit" group once per frame, shared by every unit (each unit used to rebuild the array itself, every frame).
static var _units_frame: int = -1
static var _units_cache: Array = []

func _units() -> Array:
	var f := Engine.get_process_frames()
	if f != _units_frame:
		_units_frame = f
		_units_cache = get_tree().get_nodes_in_group("hivemind_unit")
	return _units_cache

## Moves over the floor with the map, at the surface height, body tilted to the slope under it.
func _walk(step: Vector3, delta: float) -> void:
	var old := position
	var p := position + step
	if nav != null:
		p = nav.slide(position, p)
	for n in _units(): # do not pile up
		if n != self and n.kind == Kind.CREATURE and n.alive and n.wall_side == 0.0:
			var d: Vector3 = p - n.position
			d.y = 0.0
			var l := d.length()
			if l < 1.5 and l > 0.01:
				var q := p + d / l * (1.5 - l) * minf(6.0 * delta, 1.0)
				p = nav.slide(p, q) if nav != null else q
	var gy := _ground(p)
	p.y = lerpf(old.y, gy, clampf((16.0 if gy > old.y else 9.0) * delta, 0.0, 1.0))
	position = p
	_vel = (position - old) / maxf(delta, 0.001)
	var a := _ground(p + _fwd * 0.5)
	var b := _ground(p - _fwd * 0.5)
	var side := _fwd.cross(Vector3.UP).normalized()
	var c := _ground(p + side * 0.4)
	var d2 := _ground(p - side * 0.4)
	var n2 := (_fwd * 1.0 + Vector3(0, clampf(a - b, -1.0, 1.0), 0)).cross(side * 0.8 + Vector3(0, clampf(c - d2, -0.5, 0.5), 0))
	if n2.y < 0.0:
		n2 = -n2
	_up = _up.slerp(n2.normalized(), clampf(9.0 * delta, 0.0, 1.0)).normalized()

func _turn(dir: Vector3, speed: float, delta: float) -> void:
	var d := dir - _up * dir.dot(_up)
	if d.length_squared() < 0.0004:
		return
	d = d.normalized()
	if _fwd.dot(d) < -0.98:
		_fwd = (_fwd + _up.cross(_fwd) * 0.3).normalized()
	_fwd = _fwd.slerp(d, clampf(speed * delta, 0.0, 1.0)).normalized()

func _update_tick(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	match state:
		State.CRAWL:
			_idle_glow()
			_crawl(delta)
			if _targetable() and dist < aggro_range and absf(_player_pos().y - position.y) < 4.0:
				provoke()
		State.LEAP:
			var k := clampf(_t / 0.55, 0.0, 1.0)
			position = _leap_from.lerp(_leap_to, k) + Vector3(0.0, sin(k * PI) * 0.9, 0.0)
			_up = _up.slerp(Vector3.UP, clampf(7.0 * delta, 0.0, 1.0)).normalized()
			_turn(to_p, 8.0, delta)
			_set_alert(Color(0.4, 1.0, 1.0), 0.6 * (1.0 - k))
			if k >= 1.0:
				state = State.MOVE
				_t = 0.0
				_crouch = 0.6
		State.MOVE:
			_idle_glow()
			_crouch = lerpf(_crouch, 0.0, clampf(10.0 * delta, 0.0, 1.0))
			_think -= delta
			if _think <= 0.0:
				_think = randf_range(0.12, 0.2)
				_dir = nav.dir_to(position, _player_pos()) if nav != null and dist < 60.0 else to_p.normalized()
			var step := Vector3.ZERO
			if _targetable() and dist > 2.0:
				var weave := Vector3(-_dir.z, 0.0, _dir.x) * sin(_time * 2.4) * 0.28
				step = (_dir + weave).normalized() * move_speed * _spd() * delta
			_walk(step, delta)
			_turn(_dir if dist > 3.0 else to_p, 7.0, delta)
			if _targetable() and dist <= 4.2 and _t >= 0.7 and absf(_player_pos().y - position.y) < 1.5 and (nav == null or nav.clear(position, _player_pos())):
				state = State.WINDUP
				_t = 0.0
		State.WINDUP:
			_walk(Vector3.ZERO, delta)
			_turn(to_p, 9.0, delta)
			_crouch = lerpf(_crouch, 1.0, clampf(12.0 * delta, 0.0, 1.0))
			_set_alert(Color(1.0, 0.25, 0.2), 0.55 + 0.45 * sin(_t * 30.0))
			if _t >= 0.48:
				state = State.STRIKE
				_t = 0.0
				_struck = false
				_dash_dir = to_p.normalized() if dist > 0.01 else _fwd
		State.STRIKE:
			_crouch = lerpf(_crouch, -0.5, clampf(20.0 * delta, 0.0, 1.0))
			_walk(_dash_dir * 12.5 * delta, delta)
			_turn(_dash_dir, 14.0, delta)
			if not _struck and _targetable() and _flat_to_player().length() <= 1.6 and absf(_player_pos().y - position.y) < 1.5:
				_struck = true
				hit_player.emit(self)
			if _t >= 0.3:
				state = State.RECOVER
				_t = 0.0
				_set_alert(Color.WHITE, 0.0)
		State.RECOVER:
			_walk(Vector3.ZERO, delta)
			_crouch = lerpf(_crouch, 0.35, clampf(6.0 * delta, 0.0, 1.0))
			if _t >= 1.0:
				state = State.MOVE
				_t = 0.0
	_pose_tick(delta)

## Unprovoked: patrols a few metres of wall, walkway or bay, stopping now and then.
func _crawl(delta: float) -> void:
	_wander_t -= delta
	if _wander_t <= 0.0:
		_wander_t = randf_range(1.6, 4.0)
		if wall_side != 0.0:
			_wander = Vector3(_home.x, clampf(_home.y + randf_range(-0.9, 0.9), 0.2, 2.2), _home.z + randf_range(-2.4, 2.4))
		else:
			_wander = _home + Vector3(randf_range(-2.4, 2.4), 0.0, randf_range(-2.8, 2.8))
			if nav != null:
				_wander = nav.nearest_free(_wander)
		if randf() < 0.3:
			_wander = position
	var to := _wander - position
	if wall_side == 0.0:
		to.y = 0.0
	var l := to.length()
	var sp := minf(move_speed * 0.4, l * 3.0)
	if wall_side != 0.0:
		var old := position
		if l > 0.1:
			position += to / l * sp * delta
			_turn(to, 3.5, delta)
		_vel = (position - old) / maxf(delta, 0.001)
		return
	if l > 0.15:
		var dir := nav.dir_to(position, _wander) if nav != null else to / l
		_turn(dir, 3.5, delta)
		_walk(dir * sp * delta, delta)
	else:
		_walk(Vector3.ZERO, delta)

func _surface(p: Vector3) -> Vector3:
	if wall_side != 0.0:
		return Vector3(position.x, p.y, p.z)
	if state == State.LEAP:
		return p
	return Vector3(p.x, _ground(p), p.z)

func _pose_tick(delta: float) -> void:
	var f := (_fwd - _up * _fwd.dot(_up)).normalized()
	var b := Basis(_up.cross(f), _up, f)
	var breathe := sin(_time * 2.1) * 0.015
	var o := _up * (0.04 - 0.15 * _crouch + breathe) * _fit
	if state == State.STRIKE:
		o += _up * 0.22 * sin(clampf(_t / 0.3, 0.0, 1.0) * PI)
	_body.transform = Transform3D(b.scaled(Vector3.ONE * _fit), o)
	var lead := _vel * 0.11
	var moving := [false, false]
	for g: Dictionary in _legs:
		if g.t < 1.0:
			moving[g.set] = true
	for g: Dictionary in _legs:
		var want := _surface(position + b * (g.rest * _fit) + lead)
		if g.new or state == State.LEAP or g.foot.distance_to(want) > 2.4:
			g.new = false
			g.foot = want if state != State.LEAP else position + b * (g.rest * Vector3(0.8, 0.0, 0.9) * _fit)
			g.t = 1.0
		elif g.t >= 1.0 and not moving[1 - g.set] and g.foot.distance_to(want) > 0.26 * _fit:
			g.from = g.foot
			g.t = 0.0
			moving[g.set] = true
		var foot: Vector3 = g.foot
		if g.t < 1.0:
			g.t = minf(g.t + delta * (6.0 + _vel.length() * 1.6), 1.0)
			foot = g.from.lerp(want, g.t) + _up * sin(g.t * PI) * 0.2 * _fit
			g.foot = want if g.t >= 1.0 else foot
			if g.t < 1.0:
				g.foot = g.from # keep the start until it lands
		_leg(g, o + b * (g.hip * _fit), foot - position, (b.x * signf(g.hip.x) + _up * 1.5).normalized())

## Two-bone leg from hip to foot (rig space), knee pushed towards `pole`.
func _leg(g: Dictionary, hip: Vector3, foot: Vector3, pole: Vector3) -> void:
	var a := UPPER * _fit
	var c := LOWER * _fit
	var d := foot - hip
	var l := clampf(d.length(), absf(a - c) + 0.02, (a + c) * 0.995)
	var dir := d.normalized()
	var x := (a * a - c * c + l * l) / (2.0 * l)
	var side := (pole - dir * pole.dot(dir)).normalized()
	var knee := hip + dir * x + side * sqrt(maxf(a * a - x * x, 0.0))
	var u := (knee - hip) / a
	var w := (hip + dir * l - knee) / c
	var zu := (side - u * side.dot(u)).normalized()
	var zw := (side - w * side.dot(w)).normalized()
	g.u.transform = Transform3D(Basis(u.cross(zu), u, zu) * _fit, hip)
	g.l.transform = Transform3D(Basis(w.cross(zw), w, zw) * _fit, knee)
	g.g.transform = g.l.transform

# ---------------------------------------------------------------- Bio-Wasp

func _fly(target: Vector3, top_speed: float, accel: float, delta: float) -> void:
	var to := target - position
	var want := to.normalized() * minf(top_speed, to.length() * 3.5)
	for n in _units():
		if n == self or not n.alive:
			continue
		var d: Vector3 = position - n.position
		if n.kind == Kind.HOST:
			d.y = 0.0
			if d.length() < 3.0:
				want += d.normalized() * 6.0
		elif n.kind == Kind.MOTH and d.length() < 1.3:
			want += d.normalized() * 3.0
	_vel = _vel.move_toward(want, accel * delta)
	position += _vel * delta
	var lim := Builder.wall_x(signf(position.x), position.z) - 1.0
	position.x = clampf(position.x, -lim, lim)
	position.z = clampf(position.z, bounds.position.y, bounds.end.y)
	position.y = clampf(position.y, _ground(position) + 0.7, 3.7 if absf(position.x) > 8.4 else 4.6)

func _new_goal(pp: Vector3) -> void:
	_goal_t = randf_range(0.5, 1.3)
	var a := randf() * TAU
	var r := randf_range(2.6, 6.0)
	_goal = Vector3(pp.x + cos(a) * r, pp.y + randf_range(1.9, 3.5), pp.z + sin(a) * r)

func _update_wasp(delta: float) -> void:
	var pp := _player_pos()
	var to_p := pp - position
	match state:
		State.MOVE:
			_idle_glow()
			_goal_t -= delta
			if _goal_t <= 0.0:
				if _targetable() and to_p.length() < 26.0:
					_new_goal(pp)
				else:
					_new_goal(position)
					_goal.y = randf_range(2.2, 3.8)
			_fly(_goal, move_speed * 1.5 * _spd(), 22.0, delta)
			_face(to_p if to_p.length() < 26.0 else _vel, 6.0, delta)
			if _targetable() and _t >= _next_dive and to_p.length() < 11.0:
				state = State.WINDUP
				_t = 0.0
		State.WINDUP:
			_fly(position + Vector3(0.0, 0.5, 0.0) - to_p.normalized() * 0.6, 2.2, 16.0, delta)
			_set_alert(Color(1.0, 0.25, 0.2), 0.55 + 0.45 * sin(_t * 28.0))
			_face(to_p, 10.0, delta)
			if _t >= 0.55:
				state = State.STRIKE
				_t = 0.0
				_struck = false
				_dash_dir = (pp + Vector3(0.0, 1.1, 0.0) - position).normalized()
				_vel = _dash_dir * move_speed * 3.2 * _spd()
		State.STRIKE:
			_fly(position + _dash_dir * 6.0, move_speed * 3.2 * _spd(), 60.0, delta)
			if not _struck and _targetable() and (position - (pp + Vector3(0.0, 1.0, 0.0))).length() <= 1.35:
				_struck = true
				hit_player.emit(self)
			if _t >= 0.75 or _struck:
				state = State.RECOVER
				_t = 0.0
				_set_alert(Color.WHITE, 0.0)
		State.RECOVER: # hangs low and dazed: the moment to strike back
			_fly(Vector3(position.x, pp.y + 1.35, position.z), 2.4, 14.0, delta)
			_face(to_p, 5.0, delta)
			if _t >= 1.3:
				state = State.MOVE
				_t = 0.0
				_goal_t = 0.0
				_next_dive = randf_range(2.6, 5.0)
	# flight pose
	var local := _vel.rotated(Vector3.UP, -rotation.y)
	_bank = lerpf(_bank, clampf(-local.x * 0.09, -0.6, 0.6), clampf(8.0 * delta, 0.0, 1.0))
	var pitch := clampf(local.z * 0.055, -0.3, 0.55)
	if state == State.STRIKE:
		pitch = 0.15 - _dash_dir.y * 0.6
	elif state == State.WINDUP:
		pitch = -0.45
	_body.rotation = Vector3(lerp_angle(_body.rotation.x, pitch, clampf(10.0 * delta, 0.0, 1.0)), 0.0, _bank)
	_body.position.y = sin(_time * 5.3) * 0.07
	_flap(58.0, 0.62)

func _flap(speed: float, amp: float) -> void:
	for w: Dictionary in _wings:
		var a: float = 0.3 + sin(_time * speed + w.ph) * amp
		w.n.rotation = Vector3(0.0, -w.s * w.sweep, w.s * a)

# ---------------------------------------------------------------- Hivemind Host

## The blade connects with whatever part of the huge trunk is nearest to Space Nomad.
func get_hit_center() -> Vector3:
	if kind != Kind.HOST:
		return super.get_hit_center()
	var to := _flat_to_player()
	return global_position + to.limit_length(minf(1.6 * _fit, maxf(to.length() - 0.5, 0.0))) + Vector3(0.0, 2.35, 0.0)

## Head thrown back for a moment while the car lets a Bio-Wasp out.
func call_wasp() -> void:
	_call = 1.0

func _update_host(delta: float) -> void:
	var to_p := _flat_to_player()
	_call = maxf(_call - delta * 1.1, 0.0)
	if _targetable() and to_p.length() < 45.0:
		var aim := clampf(wrapf(atan2(to_p.x, to_p.z) - rotation.y, -PI, PI), -2.9, 2.9)
		_yaw = move_toward(_yaw, lerpf(_yaw, aim, clampf(3.2 * delta, 0.0, 1.0)), 1.9 * delta)
	var yaw := _yaw + sin(_time * 0.7) * 0.05
	var lift := 0.0
	var shake := 0.0
	match state:
		State.MOVE:
			if _call > 0.0:
				_set_alert(Color(1.0, 0.4, 0.95), _call * 0.7)
			else:
				_idle_glow()
			if _targetable() and to_p.length() < 24.0 and _t >= pulse_interval:
				state = State.WINDUP
				_t = 0.0
				_start_ring()
		State.WINDUP:
			var k := clampf(_t / maxf(pulse_windup, 0.05), 0.0, 1.0)
			_set_alert(Color(1.0, 0.22, 0.55), 0.35 + 0.6 * k)
			lift = k
			shake = k
			if _ring != null:
				_ring.scale = Vector3(pulse_radius, 1.0, pulse_radius) * lerpf(0.25, 1.0, 1.0 - pow(1.0 - k, 2.0))
				_ring_mat.set_shader_parameter("alpha", 0.4 + 0.5 * k)
			if _t >= pulse_windup:
				state = State.STRIKE
				_t = 0.0
				_fire_pulse()
		State.STRIKE:
			lift = -1.2 * (1.0 - clampf(_t / 0.45, 0.0, 1.0))
			if _ring != null:
				var fade := clampf(_t / 0.45, 0.0, 1.0)
				_ring.scale = Vector3(pulse_radius, 1.0, pulse_radius) * (0.35 + 0.65 * sqrt(fade))
				_ring_mat.set_shader_parameter("alpha", 1.4 * (1.0 - fade))
			if _t >= 0.45:
				_clear_ring()
				state = State.RECOVER
				_t = 0.0
		State.RECOVER:
			_set_alert(Color.WHITE, 0.0)
			if _t >= 0.6:
				state = State.MOVE
				_t = 0.0
	# breathing, pulsing, tilting back before a pulse
	var beat := sin(_time * 1.5)
	_head.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -0.05 * lift - 0.06 * _call + 0.015 * sin(_time * 0.9)), Vector3(sin(_t * 47.0) * 0.035 * shake, 0.04 * beat + 0.08 * lift, 0.0))
	_head.scale = Vector3.ONE * (1.0 + 0.008 * beat)
	for c in _crown:
		c.set_instance_shader_parameter(&"yaw", yaw)
	_pulse_light.light_energy = 2.0 + 0.7 * beat + 5.0 * maxf(lift, 0.0) + 3.0 * _call

func _start_ring() -> void:
	_clear_ring()
	_ring = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	_ring.mesh = pm
	_ring_mat = Mats.shader("pulse_ring", {"fill": 0.4})
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.position.y = 0.07
	add_child(_ring)

func _clear_ring() -> void:
	if _ring != null and is_instance_valid(_ring):
		_ring.queue_free()
	_ring = null

func _fire_pulse() -> void:
	_spark_burst(true)
	if _targetable() and _flat_to_player().length() <= pulse_radius and _player_pos().y < 2.0:
		hit_player.emit(self)
	for n in get_tree().get_nodes_in_group("hivemind_unit"):
		if n != self and n.alive:
			n.buff_left = buff_duration
			if n.position.distance_to(position) < 18.0:
				n.provoke()

# ---------------------------------------------------------------- defeat

## Chips for this kill: hive_chip_reward_max for a quick one, sliding down to hive_chip_reward_min (plus a little luck).
func _drop_chips() -> void:
	var start := int(get_meta(DataChips.META_FIRST_HIT, Time.get_ticks_msec()))
	var seconds := (Time.get_ticks_msec() - start) / 1000.0
	var fast := maxf(DataChips.fast_kill_threshold, 0.1) * (5.0 if kind == Kind.HOST else 1.0)
	var lo := mini(chip_min, chip_max)
	var hi := maxi(chip_min, chip_max)
	var k := 1.0 - clampf((seconds - fast * 0.5) / (fast * 1.5), 0.0, 1.0)
	var n := clampi(int(round(lerpf(lo, hi, k) + randf_range(-0.6, 0.4))), lo, hi)
	var keep := [DataChips.min_data_chips_drop, DataChips.max_data_chips_drop]
	DataChips.min_data_chips_drop = n
	DataChips.max_data_chips_drop = n
	DataChips.on_enemy_defeated(self)
	DataChips.min_data_chips_drop = keep[0]
	DataChips.max_data_chips_drop = keep[1]

func _die() -> void:
	alive = false
	remove_from_group("blade_target")
	_clear_ring()
	_hide_stars()
	_spark_burst(true)
	_drop_chips()
	defeated.emit(self)
	_set_alert(Color.WHITE, 0.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_method(func(v: float) -> void: _push(&"dead", v), 0.0, 1.0, 1.6 if kind == Kind.HOST else 0.7)
	match kind:
		Kind.HOST: # slumps over the platform and goes dark; the husk stays
			tw.tween_property(_head, "position", Vector3(0.0, -0.75, 0.35), 1.5).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			tw.tween_property(_head, "rotation:x", 0.3, 1.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_property(_pulse_light, "light_energy", 0.0, 1.2)
			for l in _head.get_children():
				if l is OmniLight3D:
					tw.tween_property(l, "light_energy", 0.0, 0.5)
			set_process(false)
		Kind.MOTH: # tumbles out of the air
			var g := _ground(position) + 0.16
			var t := clampf(sqrt(maxf(position.y - g, 0.05) / 5.0), 0.15, 0.9)
			tw.tween_property(self, "position:y", g, t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_property(_body, "rotation", Vector3(2.6, 4.0, 1.2), t)
			for w: Dictionary in _wings:
				tw.tween_property(w.n, "rotation", Vector3(0.0, -w.s * 0.6, -w.s * 0.35), t)
			_fade_away(2.2)
		_: # flips onto its back and curls up
			var f := (_fwd - _up * _fwd.dot(_up)).normalized()
			var from := Basis(_up.cross(f), _up, f).orthonormalized().get_rotation_quaternion()
			var to := Basis(Vector3.DOWN.cross(f.slide(Vector3.UP).normalized()), Vector3.DOWN, f.slide(Vector3.UP).normalized()).orthonormalized().get_rotation_quaternion() if f.slide(Vector3.UP).length() > 0.1 else from
			var p0 := position
			var p1 := Vector3(p0.x, _ground(p0), p0.z)
			tw.tween_method(_death_flip.bind(from, to, p0, p1), 0.0, 1.0, 0.55)
			_fade_away(2.2)

func _death_flip(k: float, from: Quaternion, to: Quaternion, p0: Vector3, p1: Vector3) -> void:
	position = p0.lerp(p1, k * k)
	var b := Basis(from.slerp(to, k))
	var o := Vector3(0.0, sin(k * PI) * 0.55 + 0.72 * k * _fit, 0.0)
	_body.transform = Transform3D(b.scaled(Vector3.ONE * _fit), o)
	for g: Dictionary in _legs:
		var curl: Vector3 = g.rest.lerp(Vector3(g.hip.x * 0.8, -0.3, g.hip.z * 0.7), k)
		_leg(g, o + b * (g.hip * _fit), o + b * (curl * _fit), (b.x * signf(g.hip.x) * 1.4 + b.y * 0.6).normalized())

## The body stays for a moment, then sinks away.
func _fade_away(wait: float) -> void:
	var tw := create_tween()
	tw.tween_interval(wait)
	tw.tween_property(_rig, "position:y", -0.9, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)

func reset_to_idle() -> void:
	super.reset_to_idle()
	_clear_ring()
	_set_alert(Color.WHITE, 0.0)
	if state != State.CRAWL:
		state = State.MOVE
