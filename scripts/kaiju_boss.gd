extends Node3D
## IKAZURON, the boss of the Kaiju Car: a thirty-metre dinosaur-like monster that walks the city on planted feet.
## Every step is a small earthquake (dust, a crater, flattened cars, towers shuddering); whatever it walks or swings
## its tail through crumbles. Moves: the walk itself (do not be under a foot), a tracked Stomp with a shock ring
## to jump, a Tail Sweep that scythes the street and the towers along it, and the Hyper Beam, charged up the dorsal
## plates from the tail to the head for twenty seconds while a ball of blue light grows in its open jaws, then drawn
## through one of the city's eight sections, which it levels (kaiju_car_1.gd starts it every three to five minutes).
## Telegraphs are diegetic only (boss_effect_telegraphs + the body itself): no floor markers.
##
## The player hurts it by cutting what they can reach: a planted foot, a shin, the tail where it lies low.

signal defeated(enemy: Node3D)
signal hit_player(src: Node3D, damage: float)
signal hp_changed(hp: float, max_hp: float)
signal impact(strength: float, seconds: float)
signal attack_started(attack_name: String)
signal enraged_started
signal roared
signal beam_finished

const ModelScript := preload("res://scripts/kaiju_model.gd")
const BossFX := preload("res://scripts/boss_effect_telegraphs.gd")
const Sounds := preload("res://scripts/kaiju_audio.gd")

enum St { DORMANT, ENTER, ROAR, ROAM, STOMP, TAIL, BEAM, DYING, DEAD }

@export_group("Body")
## Metres from the street to the top of the head.
@export var kaiju_height: float = 32.0
@export var max_hp: float = 80.0
@export var enemy_element: String = "None"
## Below this share of its health it walks and attacks faster.
@export_range(0.0, 1.0, 0.05) var enrage_hp_threshold: float = 0.5
@export var enrage_speed_multiplier: float = 1.22
@export var plate_light_energy: float = 1.0
## How long it stands and roars after walking in (the car sets this to its cutscene length).
@export var roar_seconds: float = 3.0

@export_group("Walk")
@export var walk_speed: float = 4.6
## Seconds one foot is in the air.
@export var step_seconds: float = 0.95
@export var step_height: float = 3.4
## Radians per second the body turns while walking.
@export var turn_rate: float = 0.42
## It stops closing in at this distance and fights with its feet and tail.
@export var hold_distance: float = 13.0
## Under a landing foot.
@export var step_crush_radius: float = 4.3
@export var step_damage: float = 20.0
@export var step_knockback: float = 11.0
## Towers within this distance of a footfall shudder.
@export var step_quake_radius: float = 34.0
## The player cannot stand inside a planted foot.
@export var foot_block_radius: float = 3.3
@export var step_shake: float = 0.3

@export_group("Stomp")
@export var stomp_range: float = 19.0
@export var stomp_windup: float = 1.25
## The raised foot stops following the player this long before it lands.
@export var stomp_lock_lead: float = 0.38
@export var stomp_crush_radius: float = 5.4
@export var stomp_damage: float = 30.0
@export var stomp_ring_radius: float = 18.0
@export var stomp_ring_speed: float = 24.0
@export var stomp_ring_damage: float = 14.0
## Towers inside this distance of a stomp crumble.
@export var stomp_crumble_radius: float = 9.0
@export var stomp_recover: float = 1.0

@export_group("Tail Sweep")
@export var tail_range: float = 34.0
@export var tail_windup: float = 1.3
@export var tail_strike_seconds: float = 0.8
@export var tail_damage: float = 24.0
@export var tail_knockback: float = 16.0
@export var tail_recover: float = 1.15
## How low the tail hangs while it walks (0 = held clear of the street, 1 = dragging on it).
@export_range(0.0, 1.0, 0.05) var tail_walk_drop: float = 0.62
## The player cannot stand inside the tail where it lies low: they are eased out of it.
@export var tail_blocks_player: bool = true
## Seconds between attacks.
@export var attack_cooldown: float = 3.2

@export_group("Hyper Beam")
## The hyper beam is loosed at one of the city's eight sections, picked at random, and levels it.
## It stands still this long gathering the light: jaws open, a blue ball of light growing between them.
@export var beam_charge_seconds: float = 20.0
@export var beam_fire_seconds: float = 6.5
## The ball of light: how big it is when full (metres), how far in front of the teeth it hangs, and how long before
## the beam it is pressed small and white.
@export var beam_orb_radius: float = 2.7
@export var beam_orb_forward: float = 0.6
## How far below the snout the middle of the open jaws is (metres): the ball hangs there and the beam leaves from there.
@export var beam_jaw_drop: float = 2.9
@export var beam_orb_squeeze_seconds: float = 1.1
## How far the beam reaches when nothing stops it.
@export var beam_reach: float = 230.0
@export var beam_cool_seconds: float = 2.6
## How fast the point where the beam lands runs along the street, and how sharply it can turn after the player.
@export var beam_sweep_speed: float = 8.6
@export var beam_turn_rate: float = 1.35
@export var beam_start_distance: float = 20.0
@export var beam_hit_radius: float = 3.4
@export var beam_damage: float = 18.0
## Seconds between two hits while the player stays in the beam.
@export var beam_hit_interval: float = 0.5
@export var beam_knockback: float = 9.0
@export var beam_width: float = 2.3
@export var beam_scorch_spacing: float = 3.2

@export_group("Telegraphs")
@export var telegraph_effects_enabled: bool = true
## Kept false: no landing circles or lines on the floor.
@export var show_exact_target_markers: bool = false
@export_range(0.0, 2.0, 0.05) var telegraph_effect_intensity: float = 1.0
@export var windup_charge_duration_multiplier: float = 1.0
@export var telegraph_timing_multipliers: Dictionary = {"stomp": 1.0, "tail": 1.0, "beam": 1.0}
@export var charged_windup_moves: Dictionary = {"stomp": 1.0, "tail": 1.0, "beam": 1.0}

@export_group("Death")
@export var death_fall_seconds: float = 2.6
@export var death_dissolve_seconds: float = 3.6

@export_group("Sound")
@export var roar_volume_db: float = 2.0
@export var beam_volume_db: float = -3.0

# ---------------------------------------------------------------- set by the car
var player: CharacterBody3D
var city: Node3D
var fx: Node3D
## The fight happens inside this rectangle of the street plan (x, z).
var bounds := Rect2(-84.0, -170.0, 168.0, 186.0)
## 0..1: how close the next Hyper Beam is. The plates glow hotter as it nears.
var beam_progress: float = 0.0

# ---------------------------------------------------------------- what the rest of the game reads
var alive: bool = true
var hp: float = 80.0
var knockback_immune: bool = true
var freeze_immune: bool = true
var last_hit_knockback: float = 10.0
var state: St = St.DORMANT
var enraged: bool = false
var model: Node3D

var heading: float = 0.0
var _vel := Vector3.ZERO
var _goal := Vector3.ZERO
var _has_goal: bool = false
var _foot: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _foot_yaw := PackedFloat32Array([0.0, 0.0])
var _foot_lift := PackedFloat32Array([0.0, 0.0])
var _foot_pitch := PackedFloat32Array([0.0, 0.0])
var _step_side: int = -1
var _last_side: int = 1
var _step_t: float = 0.0
var _step_dur: float = 1.0
var _step_from := Vector3.ZERO
var _step_to := Vector3.ZERO
var _step_yaw_from: float = 0.0
var _step_yaw_to: float = 0.0
var _step_pause: float = 0.0
var _t: float = 0.0
var _phase: int = 0
var _atk_cd: float = 3.0
var _side: int = 0
var _sgn: float = 1.0
var _lock := Vector3.ZERO
var _hit_done: bool = false
var _ring_r: float = -1.0
var _ring_at := Vector3.ZERO
var _ring_hit: bool = false
var _body_tick: float = 0.0
var _beam_pending: bool = false
var _aim := Vector3.ZERO
var _aim_dir := Vector3.FORWARD
var _beam_tick: float = 0.0
var _beam_ray_tick: float = 0.0
var _scorch_from := Vector3.ZERO
## The section the beam is charging for (-1 = none).
var beam_section: int = -1
var _sweep := PackedVector3Array()
var _sweep_len: float = 0.0
var _beam_end := Vector3.ZERO
var _whine: int = 0
var _flash: float = 0.0
var _fx: Node3D
var _roar_snd: AudioStreamPlayer
var _beam_snd: AudioStreamPlayer
var _time: float = 0.0
var _tail_prev: Array[Vector3] = []
var _turn_now: float = 0.0
# smoothed pose
var _p_hips_y: float = 0.0
var _p_hips_x: float = 0.0
var _p_hips_yaw: float = 0.0
var _p_spine_pitch: float = 0.0
var _p_spine_yaw: float = 0.0
var _p_head_yaw: float = 0.0
var _p_head_pitch: float = 0.0
var _p_jaw: float = 0.1
var _p_arm: float = 0.0
var _p_curl: float = 0.0
var _p_swing: float = 0.0
var _p_drop: float = 0.62
var _p_lift: float = 0.0
var _p_stiff: float = 1.0
var _p_arc: float = 0.15
var _p_glow: float = 0.5
var _p_mouth: float = 0.22

## Weapon stuns switch a target's processing off: nothing that size is stopped by that, so it is switched back on.
class StunGuard extends Node:
	func _process(_delta: float) -> void:
		var p := get_parent()
		if p != null and not p.is_processing() and bool(p.get("alive")):
			p.set_process(true)

func _ready() -> void:
	add_to_group("blade_target")
	hp = max_hp
	model = ModelScript.new()
	model.name = "Model"
	model.set("height", kaiju_height)
	model.set("light_energy", plate_light_energy)
	add_child(model)
	model.call("build")
	_fx = BossFX.new()
	_fx.name = "Telegraphs"
	add_child(_fx)
	_fx.call("setup", "plasma_cyan", telegraph_effects_enabled, telegraph_effect_intensity, show_exact_target_markers)
	var guard := StunGuard.new()
	guard.name = "StunGuard"
	add_child(guard)
	var bus := "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
	_roar_snd = AudioStreamPlayer.new()
	_roar_snd.name = "Roar"
	_roar_snd.stream = Sounds.roar()
	_roar_snd.volume_db = roar_volume_db
	_roar_snd.bus = bus
	add_child(_roar_snd)
	_beam_snd = AudioStreamPlayer.new()
	_beam_snd.name = "BeamSound"
	_beam_snd.stream = Sounds.beam_loop()
	_beam_snd.volume_db = beam_volume_db
	_beam_snd.bus = bus
	add_child(_beam_snd)
	for i in 12:
		_tail_prev.append(Vector3.ZERO)

## Puts it on the street at `at`, facing `yaw` (0 = toward +Z), feet under it.
func place(at: Vector3, yaw: float) -> void:
	global_position = Vector3(at.x, 0.0, at.z)
	heading = yaw
	rotation.y = heading
	for i in 2:
		_foot[i] = _ideal_foot(i)
		_foot_yaw[i] = heading
	_pose(0.0)

func _tele_k(move: String) -> float:
	var k := float(telegraph_timing_multipliers.get(move, 1.0))
	if charged_windup_moves.has(move):
		k *= float(charged_windup_moves[move]) * windup_charge_duration_multiplier
	return maxf(k, 0.05)

func _sfx(preset: String, pitch: float = 1.0, db: float = -4.0) -> void:
	_fx.call("windup_sfx", global_position + Vector3(0, 6, 0), preset, pitch, db)

func _speed_k() -> float:
	return enrage_speed_multiplier if enraged else 1.0

func _fwd() -> Vector3:
	return Vector3(sin(heading), 0.0, cos(heading))

func _left() -> Vector3:
	return Vector3(cos(heading), 0.0, -sin(heading))

func _ideal_foot(i: int) -> Vector3:
	var r: Vector3 = (model.get("ankle_rest") as Array)[i]
	var p := global_position + _left() * r.x + _fwd() * r.z
	p.y = 0.0
	return p

func _player_ok() -> bool:
	return player != null and is_instance_valid(player)

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

# ---------------------------------------------------------------- what the blade and the car ask

## The nearest part the player can reach: a foot or shin on the street, the tail where it lies low.
func get_hit_center() -> Vector3:
	if not _player_ok():
		return global_position + Vector3(0, 1.5, 0)
	var pp := player.global_position + Vector3(0, 1.0, 0)
	var best := global_position + Vector3(0, 400.0, 0)
	var best_d := 1.0e12
	var samples: Array = model.get("samples")
	for i in samples.size():
		var sm: Dictionary = samples[i]
		var part: String = sm["part"]
		if part != "foot" and part != "leg" and part != "tail":
			continue
		var c: Vector3 = model.call("sample_world", i)
		var r: float = sm["r"]
		if c.y - r > pp.y + 1.2:
			continue
		var flat := _flat(pp - c)
		var d := flat.length()
		var reach := minf(d, r * 0.92)
		var p := c + (flat / d * reach if d > 0.001 else Vector3.ZERO)
		p.y = clampf(pp.y, c.y - r, c.y + r)
		var dd := p.distance_squared_to(pp)
		if dd < best_d:
			best_d = dd
			best = p
	return best

func take_hit(damage: float) -> void:
	if not alive or state == St.DORMANT or state == St.ENTER:
		return
	hp = maxf(hp - damage, 0.0)
	_flash = 1.0
	if fx != null:
		var at := get_hit_center()
		fx.call("sparks", at, 9, Color(0.45, 0.8, 1.0), 7.0, 0.3)
		fx.call("flash", at, 1.3, Color(0.45, 0.8, 1.0), 0.14)
	hp_changed.emit(hp, max_hp)
	if hp <= 0.0:
		_die()
	elif not enraged and hp <= max_hp * enrage_hp_threshold:
		enraged = true
		enraged_started.emit()
		_roar(0.8)

## The car calls this once to bring it out of the side street.
func begin_entrance(to: Vector3) -> void:
	if state != St.DORMANT:
		return
	state = St.ENTER
	_goal = to
	_has_goal = true

## The car's beam clock: fire as soon as the move in hand is finished.
func start_hyper_beam() -> void:
	if alive and state != St.BEAM:
		_beam_pending = true

func is_beaming() -> bool:
	return state == St.BEAM

# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	_time += delta
	match state:
		St.DORMANT:
			pass
		St.ENTER:
			_walk(delta, 1.0)
			if _flat(_goal - global_position).length() < 2.5 and _step_side < 0:
				_has_goal = false
				state = St.ROAR
				_t = 0.0
				_roar(1.0)
		St.ROAR:
			_t += delta
			_walk(delta, 0.0)
			_face_player(delta)
			if _t > roar_seconds:
				state = St.ROAM
				_atk_cd = 2.0
		St.ROAM:
			_roam(delta)
		St.STOMP:
			_stomp(delta)
		St.TAIL:
			_tail(delta)
		St.BEAM:
			_beam(delta)
		St.DYING:
			_dying(delta)
		St.DEAD:
			return
	if state != St.DYING:
		_body_vs_city(delta)
		_block_player()
		_step_ring(delta)
	_pose(delta)
	if city != null:
		city.set("focus", model.call("chest_world"))

# ---------------------------------------------------------------- walking

func _start_step(side: int, to: Vector3, yaw_to: float, dur: float) -> void:
	_step_side = side
	_last_side = side
	_step_t = 0.0
	_step_dur = dur
	_step_from = _foot[side]
	_step_to = to
	_step_yaw_from = _foot_yaw[side]
	_step_yaw_to = yaw_to

## Moves the body toward the goal and lets the feet follow in steps. speed_k 0 = stand and only turn.
func _walk(delta: float, speed_k: float, face: Variant = null) -> void:
	var want := Vector3.ZERO
	var to_goal := Vector3.ZERO
	if _has_goal and speed_k > 0.0:
		to_goal = _flat(_goal - global_position)
		var d := to_goal.length()
		if d > 1.0:
			want = to_goal / d * walk_speed * speed_k * _speed_k() * clampf(d / 6.0, 0.25, 1.0)
	# it walks where it faces: turn first, and slow down while the goal is off to the side
	var face_dir := to_goal
	if face != null:
		face_dir = _flat((face as Vector3) - global_position)
	var turn := 0.0
	if face_dir.length_squared() > 1.0:
		var want_h := atan2(face_dir.x, face_dir.z)
		var diff := wrapf(want_h - heading, -PI, PI)
		turn = clampf(diff, -turn_rate * _speed_k() * delta, turn_rate * _speed_k() * delta)
		heading += turn
		if face == null:
			want *= clampf(1.0 - absf(diff) / 1.3, 0.12, 1.0)
	_turn_now = lerpf(_turn_now, turn / delta, minf(delta * 4.0, 1.0))
	_vel = _vel.lerp(want, minf(delta * 1.6, 1.0))
	var np := global_position + _vel * delta
	np.x = clampf(np.x, bounds.position.x, bounds.end.x)
	np.z = clampf(np.z, bounds.position.y, bounds.end.y)
	global_position = np
	rotation.y = heading
	_feet(delta)

func _feet(delta: float) -> void:
	if _step_side >= 0:
		var s := _step_side
		_step_t += delta
		var u := clampf(_step_t / _step_dur, 0.0, 1.0)
		var e := u * u * (3.0 - 2.0 * u)
		# the target keeps a little ahead of the body while the foot is in the air
		var to := _step_to
		_foot[s] = _step_from.lerp(to, e)
		_foot_yaw[s] = lerp_angle(_step_yaw_from, _step_yaw_to, e)
		_foot_lift[s] = sin(PI * u) * step_height * (0.55 + 0.45 * clampf(_step_from.distance_to(to) / 6.0, 0.0, 1.0))
		_foot_pitch[s] = sin(TAU * u) * 0.32 if u < 0.5 else sin(TAU * u) * 0.2
		if u >= 1.0:
			_foot_lift[s] = 0.0
			_foot_pitch[s] = 0.0
			_step_side = -1
			_step_pause = 0.14 / _speed_k()
			_footfall(s, 1.0)
		return
	_step_pause -= delta
	if _step_pause > 0.0:
		return
	var speed := _vel.length()
	var lead := _vel * (step_seconds * 0.62)
	var best := -1
	var best_err := 0.0
	for i in 2:
		var ideal := _ideal_foot(i) + lead
		var err := _flat(ideal - _foot[i]).length() + absf(wrapf(heading - _foot_yaw[i], -PI, PI)) * 5.0
		if i != _last_side:
			err *= 1.35
		if err > best_err:
			best_err = err
			best = i
	var trigger := 1.3 + speed * 0.5
	if best >= 0 and best_err > trigger:
		var dur := step_seconds / _speed_k() * clampf(0.75 + 0.25 * speed / maxf(walk_speed, 0.1), 0.7, 1.0)
		_start_step(best, _ideal_foot(best) + _vel * dur * 1.05 + lead * 0.35, heading, dur)

## A foot comes down at the end of a step (power 1) or a stomp (power 2).
func _footfall(side: int, power: float) -> void:
	var p := _foot[side]
	var dir := _vel.normalized() if _vel.length() > 0.3 else _fwd()
	var crush_r := step_crush_radius if power < 1.5 else stomp_crush_radius
	if fx != null:
		fx.call("dust", p, 5.0 * power, int(10.0 * power), 1.0)
		fx.call("debris", p + Vector3(0, 0.6, 0), Vector3(6.0, 0.5, 6.0), int(9.0 * power), 8.0 * power, 7.0 * power, Color(0.16, 0.16, 0.17), 0.8)
		fx.call("scar", p, crush_r * (1.05 if power < 1.5 else 1.5), 0)
		if power < 1.5:
			fx.call("shock_ring", p, 9.0, 15.0)
	if city != null:
		city.call("quake_at", p, step_quake_radius * power, 0.45 * power)
		city.call("damage_ball", p + Vector3(0, 1.5, 0), crush_r, dir, 1.0)
		city.call("play_sound", "thud", p, 3.0 * power, 1.0 / power)
	var dist := 60.0
	if _player_ok():
		dist = _flat(player.global_position - p).length()
		if dist < crush_r and player.global_position.y < 3.0:
			last_hit_knockback = step_knockback
			hit_player.emit(self, step_damage if power < 1.5 else stomp_damage)
	impact.emit(step_shake * power * clampf(1.0 - dist / 95.0, 0.12, 1.0), 0.38 * power)

func _face_player(delta: float) -> void:
	if _player_ok():
		_walk_turn_only(delta, player.global_position)

func _walk_turn_only(delta: float, at: Vector3) -> void:
	var d := _flat(at - global_position)
	if d.length_squared() < 1.0:
		return
	var diff := wrapf(atan2(d.x, d.z) - heading, -PI, PI)
	var turn := clampf(diff, -turn_rate * _speed_k() * delta, turn_rate * _speed_k() * delta)
	heading += turn
	rotation.y = heading
	_turn_now = lerpf(_turn_now, turn / delta, minf(delta * 4.0, 1.0))

func _roam(delta: float) -> void:
	if not _player_ok():
		_walk(delta, 0.0)
		return
	var pp := player.global_position
	var to := _flat(pp - global_position)
	var dist := to.length()
	_goal = pp
	_has_goal = true
	_walk(delta, 1.0 if dist > hold_distance else 0.0, pp)
	if _beam_pending and _step_side < 0:
		_begin_beam()
		return
	_atk_cd -= delta
	if _atk_cd > 0.0 or _step_side >= 0:
		return
	var ang := absf(wrapf(atan2(to.x, to.z) - heading, -PI, PI))
	var side_sign := signf(to.dot(_left()))
	if side_sign == 0.0:
		side_sign = 1.0
	if dist < tail_range and ang > 1.75:
		_begin_tail(side_sign)
	elif dist < stomp_range and ang < 1.5:
		_begin_stomp(0 if side_sign > 0.0 else 1)
	elif dist < tail_range * 0.8 and ang > 0.9:
		_begin_tail(side_sign)
	else:
		_atk_cd = 0.5

# ---------------------------------------------------------------- stomp

func _begin_stomp(side: int) -> void:
	state = St.STOMP
	_side = side
	_phase = 0
	_t = 0.0
	_hit_done = false
	_vel = Vector3.ZERO
	_step_from = _foot[side]
	_lock = _foot[side]
	attack_started.emit("STOMP")
	_sfx("sub_rumble", 0.8)
	var wind := stomp_windup * _tele_k("stomp") / _speed_k()
	if _player_ok():
		_fx.call("ground_tremor", player.global_position, 5.5, wind, "plasma_cyan")

func _stomp_reach(side: int, want: Vector3) -> Vector3:
	# the foot can only come down so far from the hip
	var hip := _ideal_foot(side)
	var off := _flat(want - hip)
	var d := off.length()
	if d > 7.5:
		off = off / d * 7.5
	return hip + off

func _stomp(delta: float) -> void:
	_t += delta
	var wind := stomp_windup * _tele_k("stomp") / _speed_k()
	var s := _side
	match _phase:
		0: # the foot rises and hangs over the player
			if _player_ok() and _t < wind - stomp_lock_lead:
				_lock = _lock.lerp(_stomp_reach(s, player.global_position), minf(delta * 4.5, 1.0))
			var u := clampf(_t / (wind * 0.55), 0.0, 1.0)
			_foot[s] = _step_from.lerp(_lock, u * u * (3.0 - 2.0 * u)) if _t < wind - stomp_lock_lead else _foot[s].lerp(_lock, minf(delta * 8.0, 1.0))
			_foot_lift[s] = lerpf(_foot_lift[s], 7.2, minf(delta * 4.0, 1.0))
			_foot_pitch[s] = lerpf(_foot_pitch[s], -0.3, minf(delta * 4.0, 1.0))
			# the raised sole sheds grit and broken road: what rains down marks where it will land
			if fx != null and telegraph_effects_enabled and randf() < delta * 22.0 * telegraph_effect_intensity:
				var sole := _foot[s] + Vector3(randf_range(-2.4, 2.4), _foot_lift[s] + 0.4, randf_range(-3.0, 3.0))
				fx.call("debris", sole, Vector3(0.6, 0.2, 0.6), 1, 0.8, -1.5, Color(0.15, 0.15, 0.16), 0.3)
				if randf() < 0.3:
					fx.call("dust", sole, 1.4, 1, -0.5, Color(-1, 0, 0), 1.6)
			if _t >= wind:
				_phase = 1
				_t = 0.0
		1: # down
			_foot[s] = _foot[s].lerp(_lock, minf(delta * 14.0, 1.0))
			_foot_lift[s] = maxf(_foot_lift[s] - delta * 46.0, 0.0)
			_foot_pitch[s] = lerpf(_foot_pitch[s], 0.0, minf(delta * 18.0, 1.0))
			if _foot_lift[s] <= 0.0:
				_foot[s] = _lock
				_foot_yaw[s] = heading
				_footfall(s, 2.0)
				if fx != null:
					fx.call("shock_ring", _lock, stomp_ring_radius, stomp_ring_speed)
				if city != null:
					city.call("damage_ball", _lock + Vector3(0, 3.0, 0), stomp_crumble_radius, _fwd(), 1.0)
				_ring_at = _lock
				_ring_r = stomp_crush_radius * 0.6
				_ring_hit = false
				_phase = 2
				_t = 0.0
		2:
			if _t >= stomp_recover / _speed_k():
				state = St.ROAM
				_atk_cd = attack_cooldown / _speed_k()

## The shock ring of a stomp runs out along the street: on the ground when it passes = hit. Jump it.
func _step_ring(delta: float) -> void:
	if _ring_r < 0.0:
		return
	var before := _ring_r
	_ring_r += stomp_ring_speed * delta
	if _ring_r > stomp_ring_radius:
		_ring_r = -1.0
		return
	if _ring_hit or not _player_ok():
		return
	var d := _flat(player.global_position - _ring_at).length()
	if d >= before - 0.6 and d <= _ring_r + 0.6:
		_ring_hit = true
		if player.is_on_floor():
			last_hit_knockback = 7.0
			hit_player.emit(self, stomp_ring_damage)

# ---------------------------------------------------------------- tail sweep

func _begin_tail(sgn: float) -> void:
	state = St.TAIL
	_sgn = sgn
	_phase = 0
	_t = 0.0
	_hit_done = false
	_vel = Vector3.ZERO
	attack_started.emit("TAIL SWEEP")
	_sfx("feral_snarl", 0.55)
	var wind := tail_windup * _tele_k("tail") / _speed_k()
	_fx.call("sweep_air", global_position - _fwd() * 9.0 + Vector3(0, 1.0, 0), -_fwd(), sgn, tail_range * 0.7, 200.0, wind, "plasma_cyan", 2.0)
	_tail_strike(0.0, true)

func _tail(delta: float) -> void:
	_t += delta
	var wind := tail_windup * _tele_k("tail") / _speed_k()
	_feet(delta)
	match _phase:
		0: # the tail drops to the street and coils to the far side, the hips wind up
			_p_swing = lerpf(_p_swing, -_sgn, minf(delta * 3.2, 1.0))
			_p_drop = lerpf(_p_drop, 1.0, minf(delta * 4.0, 1.0))
			_p_lift = lerpf(_p_lift, 0.0, minf(delta * 4.0, 1.0))
			_p_hips_yaw = lerpf(_p_hips_yaw, -_sgn * 0.3, minf(delta * 3.0, 1.0))
			_p_stiff = 1.6
			if fx != null and randf() < delta * 10.0:
				var tip: Vector3 = model.call("tail_tip_world")
				fx.call("dust", Vector3(tip.x, 0.0, tip.z), 2.0, 1, 0.4)
			if _t >= wind:
				_phase = 1
				_t = 0.0
				_tail_strike(0.0, true)
				if city != null:
					city.call("play_sound", "thud", global_position, 0.0, 1.5)
		1: # it whips through, flat along the street
			var u := clampf(_t / tail_strike_seconds, 0.0, 1.0)
			_p_swing = lerpf(-_sgn, _sgn, u * u * (3.0 - 2.0 * u))
			_p_drop = 1.0
			_p_lift = 0.0
			_p_hips_yaw = lerpf(-_sgn * 0.3, _sgn * 0.42, u)
			_p_stiff = 2.6
			_tail_strike(delta)
			if _t >= tail_strike_seconds + 0.4:
				_phase = 2
				_t = 0.0
		2:
			if _t < 0.25:
				_tail_strike(delta)
			_p_swing = lerpf(_p_swing, 0.0, minf(delta * 1.6, 1.0))
			_p_drop = lerpf(_p_drop, tail_walk_drop, minf(delta * 1.8, 1.0))
			_p_hips_yaw = lerpf(_p_hips_yaw, 0.0, minf(delta * 2.0, 1.0))
			_p_stiff = 1.0
			if _t >= tail_recover / _speed_k():
				state = St.ROAM
				_atk_cd = attack_cooldown / _speed_k()

## While the tail is moving fast: what it touches is hit. Towers and street things along it go.
## The player is tested against the whole path each part of the tail took since the last frame, so a fast
## sweep cannot step over them.
func _tail_strike(delta: float, only_mark: bool = false) -> void:
	var samples: Array = model.get("samples")
	var pp := player.global_position if _player_ok() else Vector3(0, -100, 0)
	var first := int((model.get("bone") as Dictionary)["tail1"])
	for i in samples.size():
		var sm: Dictionary = samples[i]
		if String(sm["part"]) != "tail":
			continue
		var c: Vector3 = model.call("sample_world", i)
		var r: float = sm["r"]
		var k := clampi(int(sm["bone"]) - first, 0, 11)
		var prev := _tail_prev[k]
		var mv := c - prev
		_tail_prev[k] = c
		if k < 2 or only_mark:
			continue
		var speed := mv.length() / maxf(delta, 0.001)
		if speed < 6.0:
			continue
		if city != null:
			city.call("damage_ball", c, r + 1.0, mv, 1.0, c.y - r < 3.5)
		if fx != null and c.y - r < 1.5 and randf() < 0.5:
			fx.call("dust", Vector3(c.x, 0.0, c.z), 2.5, 1, 0.6)
			if randf() < 0.3:
				fx.call("debris", Vector3(c.x, 0.5, c.z), Vector3(2, 0.5, 2), 1, 9.0, 6.0, Color(0.15, 0.15, 0.16), 0.45)
		if _hit_done or pp.y > c.y + r + 0.2 or pp.y + 1.8 < c.y - r:
			continue
		# nearest point of the path prev -> c to the player, on the street plan
		var a2 := Vector2(prev.x, prev.z)
		var d2 := Vector2(mv.x, mv.z)
		var q := Vector2(pp.x, pp.z) - a2
		var along := clampf(q.dot(d2) / maxf(d2.length_squared(), 0.0001), 0.0, 1.0)
		if (q - d2 * along).length() < r + 0.7:
			_hit_done = true
			last_hit_knockback = tail_knockback
			hit_player.emit(self, tail_damage)

# ---------------------------------------------------------------- hyper beam

func _begin_beam() -> void:
	_beam_pending = false
	state = St.BEAM
	_phase = 0
	_t = 0.0
	_vel = Vector3.ZERO
	_whine = 0
	beam_section = int(city.call("pick_section")) if city != null else -1
	if beam_section >= 0:
		city.call("prepare_section", beam_section)
		_aim = city.call("section_centre", beam_section)
	else:
		_aim = global_position + _fwd() * 60.0 + Vector3(0, 8.0, 0)
	attack_started.emit("HYPER BEAM")
	var charge := beam_charge_seconds * _tele_k("beam")
	_fx.call("air_pressure", global_position, 22.0, charge, "plasma_cyan")
	_sfx("whine_rise", 0.4, 0.0)
	_sfx("sub_rumble", 0.7, 0.0)
	if city != null:
		city.call("lightning", 1.0)

## Where the ball of light hangs: just in front of the teeth, on the line the snout points along.
func _orb_at(radius: float) -> Vector3:
	var mouth: Vector3 = model.call("mouth_world")
	var dir: Vector3 = model.call("mouth_dir_world")
	var up := dir.cross(Vector3.UP.cross(dir)).normalized()
	return mouth + dir * (beam_orb_forward + radius * 0.3) - up * beam_jaw_drop * clampf(_p_jaw, 0.0, 1.0)

## Turns the head toward a spot in the city (yaw and pitch on top of the body's own turn).
func _head_to(at: Vector3, delta: float, rate: float) -> void:
	var local := global_transform.affine_inverse() * at
	_p_head_yaw = lerpf(_p_head_yaw, clampf(atan2(local.x, local.z), -0.9, 0.9), minf(delta * rate, 1.0))
	var drop := kaiju_height * 0.9 - local.y
	_p_head_pitch = lerpf(_p_head_pitch, clampf(-atan2(drop, Vector2(local.x, local.z).length()) * 0.75, -0.9, 0.3), minf(delta * rate, 1.0))

func _beam(delta: float) -> void:
	_t += delta
	var charge := beam_charge_seconds * _tele_k("beam")
	var pp := player.global_position if _player_ok() else global_position + _fwd() * 30.0
	match _phase:
		0: # it turns on the section it means to burn; the plates light from the tail tip to the nape; the jaws open
			# and the light gathers between them, a ball that grows the whole time
			var f := clampf(_t / charge, 0.0, 1.0)
			_walk(delta, 0.0, _aim)
			model.call("set_charge", smoothstep(0.0, 0.5, f), f * 1.15)
			_p_arc = lerpf(_p_arc, 0.35 + 0.65 * f, minf(delta * 3.0, 1.0))
			_p_mouth = lerpf(0.5, 1.9, f)
			_p_jaw = lerpf(_p_jaw, 0.55 + 0.45 * smoothstep(0.0, 0.6, f), minf(delta * 2.0, 1.0))
			_head_to(_aim, delta, 1.6)
			_p_spine_pitch = lerpf(_p_spine_pitch, 0.1 * (1.0 - f), minf(delta * 2.0, 1.0))
			_p_lift = lerpf(_p_lift, 0.7, minf(delta * 1.5, 1.0))
			_p_drop = lerpf(_p_drop, 0.0, minf(delta * 1.5, 1.0))
			_p_arm = lerpf(_p_arm, 0.5, minf(delta * 2.0, 1.0))
			var squeeze := smoothstep(charge - beam_orb_squeeze_seconds, charge, _t)
			var grow := 0.06 + 0.94 * pow(f, 1.35)
			if fx != null:
				var orb_r := beam_orb_radius * grow
				fx.call("orb", _orb_at(orb_r), f, orb_r, squeeze)
				if randf() < delta * 14.0 * f:
					var a := randf() * TAU
					fx.call("sparks", global_position + Vector3(cos(a), 0.0, sin(a)) * randf_range(4.0, 12.0) + Vector3(0, 0.5, 0), 2, Color(0.4, 0.75, 1.0), 4.0, 0.5, -6.0)
			# the whine climbs a step each quarter
			var step := int(f * 4.0)
			if step > _whine and step < 4:
				_whine = step
				_sfx("whine_rise", 0.4 + 0.18 * float(step), -2.0)
				_sfx("sub_rumble", 0.7 + 0.1 * float(step), 0.0)
			if city != null and randf() < delta * (0.25 + 0.5 * f):
				city.call("lightning", 0.4 + 0.4 * f)
			impact.emit(0.03 + 0.12 * f * f, 0.2)
			if _t >= charge:
				_phase = 1
				_t = 0.0
				_sweep = PackedVector3Array()
				if city != null and beam_section >= 0:
					_sweep = city.call("section_sweep", beam_section, global_position)
				if _sweep.size() < 2:
					var fw := _fwd()
					_sweep = PackedVector3Array([global_position + (fw - _left() * 0.5) * 50.0 + Vector3(0, 6, 0), global_position + (fw + _left() * 0.5) * 50.0 + Vector3(0, 6, 0)])
				_sweep_len = 0.0
				for k in _sweep.size() - 1:
					_sweep_len += _sweep[k].distance_to(_sweep[k + 1])
				_aim = _sweep[0]
				_beam_end = _aim
				_scorch_from = _aim
				_beam_tick = 0.0
				_beam_ray_tick = 0.0
				if fx != null:
					fx.call("orb_off")
					fx.call("flash", _orb_at(0.0), 9.0, Color(0.6, 0.85, 1.0), 0.3, 7.0)
				_beam_snd.play()
				_roar(0.6)
				if city != null:
					city.call("lightning", 1.0)
		1: # fire: the beam is drawn through the section from one side to the other
			var u := clampf(_t / maxf(beam_fire_seconds - 0.6, 0.5), 0.0, 1.0)
			var want_d := _sweep_len * u
			var run := 0.0
			for k in _sweep.size() - 1:
				var seg := _sweep[k].distance_to(_sweep[k + 1])
				if want_d <= run + seg or k == _sweep.size() - 2:
					_aim = _sweep[k].lerp(_sweep[k + 1], clampf((want_d - run) / maxf(seg, 0.01), 0.0, 1.0))
					break
				run += seg
			_walk(delta, 0.0, _aim)
			var mouth := _orb_at(0.0)
			# it goes on through whatever it hits, down into the street behind
			var bd := (_aim - mouth).normalized()
			var reach := beam_reach
			if bd.y < -0.02:
				reach = minf(reach, mouth.y / -bd.y)
			_beam_end = mouth + bd * reach
			var k := smoothstep(0.0, 0.25, _t) * (1.0 - smoothstep(beam_fire_seconds - 0.35, beam_fire_seconds, _t))
			if fx != null:
				fx.call("beam", mouth, _beam_end, beam_width * (0.6 + 0.4 * k), k)
				fx.call("sparks", _beam_end + Vector3(0, 0.4, 0), 3, Color(0.5, 0.8, 1.0), 13.0, 0.8)
				if randf() < delta * 26.0:
					fx.call("flash", _beam_end + Vector3(0, 1.2, 0), randf_range(3.0, 5.5), Color(0.45, 0.75, 1.0), 0.16)
				if randf() < delta * 9.0:
					fx.call("dust", _beam_end, 3.0, 1, 2.2, Color(0.2, 0.22, 0.26, 0.4), 2.0)
					fx.call("debris", _beam_end + Vector3(0, 0.5, 0), Vector3(2, 0.5, 2), 2, 9.0, 10.0, Color(0.14, 0.14, 0.15), 0.6)
				if _beam_end.y < 1.0 and _beam_end.distance_to(_scorch_from) >= beam_scorch_spacing:
					_scorch_from = _beam_end
					fx.call("scar", _beam_end, beam_hit_radius * 1.15, 1, 1.0)
					if randf() < 0.3:
						fx.call("smoke_source", _beam_end, 7.0, 1.6, true)
			_beam_ray_tick -= delta
			if _beam_ray_tick <= 0.0 and city != null and k > 0.5:
				_beam_ray_tick = 0.1
				city.call("beam_ray", mouth, _beam_end, beam_section)
			_beam_tick -= delta
			if _player_ok() and _beam_tick <= 0.0 and k > 0.5:
				# anyone standing in the beam, anywhere along it
				var chest := pp + Vector3(0, 1.0, 0)
				var along := clampf((chest - mouth).dot(bd), 0.0, reach)
				if chest.distance_to(mouth + bd * along) < beam_hit_radius:
					_beam_tick = beam_hit_interval
					last_hit_knockback = beam_knockback
					hit_player.emit(self, beam_damage)
			_head_to(_aim, delta, 5.0)
			_p_jaw = lerpf(_p_jaw, 1.0, minf(delta * 8.0, 1.0))
			_p_mouth = 2.4
			_p_arc = 1.0
			_p_spine_pitch = lerpf(_p_spine_pitch, -0.14, minf(delta * 3.0, 1.0))
			model.call("set_charge", 1.0, 1.2)
			impact.emit(0.16, 0.2)
			if _t >= beam_fire_seconds:
				_phase = 2
				_t = 0.0
				if fx != null:
					fx.call("beam_off")
				if city != null and beam_section >= 0:
					city.call("raze_section", beam_section, mouth)
				beam_section = -1
				_beam_snd.stop()
				_sfx("hydraulic_hiss", 0.6, 0.0)
		2: # spent: the glow drains back down the spine, steam pours from the jaws
			var f2 := clampf(_t / beam_cool_seconds, 0.0, 1.0)
			_walk(delta, 0.0)
			model.call("set_charge", 1.0 - f2, 1.2 - f2 * 1.2)
			_p_mouth = lerpf(_p_mouth, 0.22, minf(delta * 1.5, 1.0))
			_p_jaw = lerpf(_p_jaw, 0.3, minf(delta * 1.2, 1.0))
			_p_head_pitch = lerpf(_p_head_pitch, -0.2, minf(delta * 1.5, 1.0))
			_p_head_yaw = lerpf(_p_head_yaw, 0.0, minf(delta * 1.5, 1.0))
			_p_spine_pitch = lerpf(_p_spine_pitch, -0.08, minf(delta * 1.5, 1.0))
			_p_lift = lerpf(_p_lift, 0.0, minf(delta * 1.5, 1.0))
			_p_drop = lerpf(_p_drop, tail_walk_drop, minf(delta * 1.5, 1.0))
			_p_arm = lerpf(_p_arm, 0.0, minf(delta * 1.5, 1.0))
			if fx != null and randf() < delta * 7.0:
				var m2: Vector3 = model.call("mouth_world")
				fx.call("dust", m2, 1.5, 1, 1.6, Color(0.55, 0.62, 0.7, 0.3), 2.5)
			if _t >= beam_cool_seconds:
				model.call("set_charge", 0.0, 0.0)
				state = St.ROAM
				_atk_cd = 1.5
				beam_finished.emit()

# ---------------------------------------------------------------- roar, death

func _roar(strength: float) -> void:
	_roar_snd.pitch_scale = randf_range(0.92, 1.05)
	_roar_snd.play()
	_p_jaw = 1.0
	_p_head_pitch = 0.4
	_p_arc = maxf(_p_arc, strength)
	impact.emit(0.4 * strength, 1.6)
	_fx.call("air_pressure", global_position, 26.0, 1.4, "plasma_cyan")
	if city != null:
		city.call("lightning", strength)
		city.call("quake_at", global_position, 60.0, 0.35 * strength)
	roared.emit()

func _die() -> void:
	if not alive:
		return
	alive = false
	remove_from_group("blade_target") # like every boss: a dead one is no target (weapons, totems and drop hooks stop seeing it)
	state = St.DYING
	_phase = 0
	_t = 0.0
	_vel = Vector3.ZERO
	_ring_r = -1.0
	if fx != null:
		fx.call("beam_off")
		fx.call("orb_off")
	_beam_snd.stop()
	_fx.call("stop_all")
	_roar_snd.pitch_scale = 0.72
	_roar_snd.play()
	impact.emit(0.5, 2.0)
	if city != null:
		city.call("lightning", 1.0)
	defeated.emit(self)

func _dying(delta: float) -> void:
	_t += delta
	match _phase:
		0: # the legs give way
			var f := clampf(_t / death_fall_seconds, 0.0, 1.0)
			var e := f * f
			_p_hips_y = -kaiju_height * 0.2 * e
			_p_spine_pitch = -0.5 * e
			_p_head_pitch = lerpf(0.45, -0.7, e)
			_p_jaw = lerpf(1.0, 0.25, f)
			_p_arm = -0.3 * e
			_p_drop = e
			_p_glow = lerpf(_p_glow, 0.05, minf(delta * 1.2, 1.0))
			_p_mouth = lerpf(_p_mouth, 0.0, minf(delta * 1.2, 1.0))
			_p_arc = lerpf(_p_arc, 0.0, minf(delta * 2.0, 1.0))
			model.call("set_charge", 0.0, 0.0)
			if _t >= death_fall_seconds:
				_phase = 1
				_t = 0.0
				if fx != null:
					fx.call("dust", global_position, 14.0, 30, 1.4)
					fx.call("shock_ring", global_position, 30.0, 22.0)
				if city != null:
					city.call("quake_at", global_position, 70.0, 0.8)
					city.call("play_sound", "rumble", global_position, 4.0, 0.8)
				impact.emit(0.7, 1.4)
		1: # it burns away to ash
			var f2 := clampf(_t / death_dissolve_seconds, 0.0, 1.0)
			model.call("set_dissolve", f2)
			if fx != null and randf() < delta * 30.0:
				var samples: Array = model.get("samples")
				var c: Vector3 = model.call("sample_world", randi() % samples.size())
				fx.call("sparks", c, 3, Color(0.45, 0.8, 1.0), 4.0, 2.0, -3.0)
			if f2 >= 1.0:
				state = St.DEAD
				model.visible = false
				set_process(false)

# ---------------------------------------------------------------- the body in the city

## Whatever the body pushes through crumbles; cars and lamps under it go.
func _body_vs_city(delta: float) -> void:
	_body_tick -= delta
	if _body_tick > 0.0 or city == null:
		return
	_body_tick = 0.1
	var moving := _vel.length() > 0.4 or absf(_turn_now) > 0.12 or state == St.STOMP
	if not moving and state != St.ENTER:
		return
	var dir := _vel.normalized() if _vel.length() > 0.3 else _fwd()
	var samples: Array = model.get("samples")
	for i in samples.size():
		var sm: Dictionary = samples[i]
		var part: String = sm["part"]
		if part == "foot":
			continue
		if part == "tail" and (state == St.TAIL or absf(_turn_now) < 0.2):
			continue
		var c: Vector3 = model.call("sample_world", i)
		var r: float = sm["r"]
		city.call("damage_ball", c, r * 0.85, dir if part != "tail" else _left() * signf(_turn_now), 1.0, c.y - r < 3.0)

## A planted foot is solid: the player is eased out of it.
func _block_player() -> void:
	if not _player_ok() or state == St.DORMANT:
		return
	var pp := player.global_position
	if pp.y > 4.0:
		return
	for i in 2:
		if _foot_lift[i] > 1.5:
			continue
		var c := _foot[i] + Vector3(sin(_foot_yaw[i]), 0.0, cos(_foot_yaw[i])) * (kaiju_height * 0.02)
		var off := _flat(pp - c)
		var d := off.length()
		if d < foot_block_radius:
			var out := off / d if d > 0.01 else -_fwd()
			player.global_position = Vector3(c.x + out.x * foot_block_radius, pp.y, c.z + out.z * foot_block_radius)
			pp = player.global_position
	if not tail_blocks_player:
		return
	var samples: Array = model.get("samples")
	for i in samples.size():
		var sm: Dictionary = samples[i]
		if String(sm["part"]) != "tail":
			continue
		var tc: Vector3 = model.call("sample_world", i)
		var r: float = sm["r"]
		# the slice of the tail at the player's waist height
		var dy := (pp.y + 0.9) - tc.y
		if absf(dy) >= r:
			continue
		var slice := sqrt(r * r - dy * dy) + 0.35
		var off2 := _flat(pp - tc)
		var d2 := off2.length()
		if d2 < slice:
			var out2 := off2 / d2 if d2 > 0.01 else _left()
			player.global_position = Vector3(tc.x + out2.x * slice, pp.y, tc.z + out2.z * slice)
			pp = player.global_position

# ---------------------------------------------------------------- pose

func _pose(delta: float) -> void:
	var k := minf(delta * 4.0, 1.0)
	var inv := global_transform.affine_inverse()
	var ankle_h: float = model.get("ankle_height")
	var fpos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var fyaw := PackedFloat32Array([0.0, 0.0])
	for i in 2:
		fpos[i] = inv * _foot[i] + Vector3(0, ankle_h + _foot_lift[i], 0)
		fyaw[i] = wrapf(_foot_yaw[i] - heading, -PI, PI)
	model.set("foot_pos", fpos)
	model.set("foot_yaw", fyaw)
	model.set("foot_pitch", _foot_pitch)
	model.set("toe_bend", PackedFloat32Array([maxf(_foot_pitch[0], 0.0) * 0.8, maxf(_foot_pitch[1], 0.0) * 0.8]))
	# weight over the planted foot, hips dip as a foot lands
	var lean := 0.0
	var bob := 0.0
	if _step_side >= 0 and state != St.STOMP:
		var u := clampf(_step_t / _step_dur, 0.0, 1.0)
		lean = (-1.0 if _step_side == 0 else 1.0) * sin(PI * u) * kaiju_height * 0.03
		bob = sin(PI * u) * kaiju_height * 0.012 - kaiju_height * 0.012
	elif state == St.STOMP and _phase < 2:
		lean = (-1.0 if _side == 0 else 1.0) * kaiju_height * 0.045
	# keep both feet within reach of the hips
	var spread := maxf(_flat(fpos[0]).length(), _flat(fpos[1]).length())
	var sink := -maxf(spread - kaiju_height * 0.2, 0.0) * 0.35
	if state != St.DYING:
		_p_hips_y = lerpf(_p_hips_y, bob + sink - kaiju_height * 0.015, k * 1.5)
		_p_hips_x = lerpf(_p_hips_x, lean, k)
	if state == St.ROAM or state == St.ENTER:
		var walk_f := clampf(_vel.length() / maxf(walk_speed, 0.1), 0.0, 1.0)
		var sway := 0.0
		if _step_side >= 0:
			sway = (1.0 if _step_side == 0 else -1.0) * sin(PI * clampf(_step_t / _step_dur, 0.0, 1.0))
		_p_hips_yaw = lerpf(_p_hips_yaw, sway * 0.1, k)
		_p_spine_yaw = lerpf(_p_spine_yaw, -sway * 0.12, k)
		_p_spine_pitch = lerpf(_p_spine_pitch, -0.05 * walk_f, k)
		_p_arm = lerpf(_p_arm, 0.08 * walk_f, k)
		_p_curl = lerpf(_p_curl, 0.0, k)
		_p_swing = lerpf(_p_swing, 0.0, k)
		_p_drop = lerpf(_p_drop, tail_walk_drop, k)
		_p_lift = lerpf(_p_lift, 0.0, k)
		_p_stiff = lerpf(_p_stiff, 1.0, k)
		_p_jaw = lerpf(_p_jaw, 0.14 + 0.1 * sin(_time * 0.7), k * 0.5)
		_p_arc = lerpf(_p_arc, 0.12 + 0.3 * beam_progress + (0.2 if enraged else 0.0), k * 0.5)
		_p_mouth = lerpf(_p_mouth, 0.22 + 0.7 * beam_progress, k * 0.5)
		# it watches the player
		if _player_ok():
			var local := inv * player.global_position
			_p_head_yaw = lerpf(_p_head_yaw, clampf(atan2(local.x, local.z), -0.8, 0.8), k * 0.6)
			_p_head_pitch = lerpf(_p_head_pitch, clampf(-atan2(kaiju_height * 0.9, Vector2(local.x, local.z).length()) * 0.6, -0.7, 0.1), k * 0.6)
	elif state == St.ROAR:
		var on := _t < roar_seconds * 0.76
		_p_jaw = lerpf(_p_jaw, 1.0 if on else 0.2, k * 2.0)
		_p_head_pitch = lerpf(_p_head_pitch, 0.45 if on else 0.0, k * 1.5)
		_p_spine_pitch = lerpf(_p_spine_pitch, 0.16 if on else 0.0, k)
		_p_arm = lerpf(_p_arm, 0.55 if on else 0.0, k)
		_p_mouth = lerpf(_p_mouth, 0.8 if on else 0.22, k * 2.0)
		_p_arc = lerpf(_p_arc, 0.9 if on else 0.2, k)
		_p_lift = lerpf(_p_lift, 0.6 if on else 0.0, k)
		_p_drop = lerpf(_p_drop, 0.15 if on else tail_walk_drop, k)
	elif state == St.STOMP:
		_p_spine_pitch = lerpf(_p_spine_pitch, 0.1 if _phase == 0 else -0.22, k * 2.0)
		_p_arm = lerpf(_p_arm, 0.45 if _phase == 0 else -0.1, k * 2.0)
		_p_head_pitch = lerpf(_p_head_pitch, -0.55, k)
		_p_lift = lerpf(_p_lift, 0.35 if _phase == 0 else 0.0, k)
		_p_drop = lerpf(_p_drop, 0.3 if _phase == 0 else tail_walk_drop, k)
	_p_glow = lerpf(_p_glow, 0.5 + 0.55 * beam_progress * beam_progress + (0.12 if enraged else 0.0), k * 0.4) if state != St.DYING else _p_glow
	_flash = maxf(_flash - delta * 5.0, 0.0)
	model.set("hips_offset", Vector3(_p_hips_x, _p_hips_y, 0.0))
	model.set("hips_yaw", _p_hips_yaw)
	model.set("hips_roll", -_p_hips_x / maxf(kaiju_height, 1.0) * 1.2)
	model.set("spine_pitch", _p_spine_pitch)
	model.set("spine_yaw", _p_spine_yaw)
	model.set("head_yaw", _p_head_yaw)
	model.set("head_pitch", _p_head_pitch)
	model.set("jaw_open", _p_jaw)
	var walk_swing := 0.0
	if _step_side >= 0:
		walk_swing = (1.0 if _step_side == 0 else -1.0) * sin(PI * clampf(_step_t / _step_dur, 0.0, 1.0)) * 0.12
	model.set("arm_raise", PackedFloat32Array([_p_arm + walk_swing, _p_arm - walk_swing]))
	model.set("arm_spread", PackedFloat32Array([_p_arm * 0.5, _p_arm * 0.5]))
	model.set("arm_bend", PackedFloat32Array([_p_arm * 0.4, _p_arm * 0.4]))
	model.set("claw_curl", PackedFloat32Array([_p_arm * 0.5, _p_arm * 0.5]))
	model.set("tail_curl", _p_curl)
	model.set("tail_swing", _p_swing)
	model.set("tail_drop", _p_drop)
	model.set("tail_lift", _p_lift)
	model.set("tail_stiffness", _p_stiff)
	model.set("body_turn_rate", _turn_now)
	model.set("arc_intensity", _p_arc)
	model.call("set_idle_glow", _p_glow)
	model.call("set_mouth_glow", _p_mouth)
	model.call("set_flash", 0.0, _flash * 0.6)
	model.call("apply", delta)
