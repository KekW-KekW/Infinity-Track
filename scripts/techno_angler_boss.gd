extends Node3D
## The Techno-Angler: boss of the Fishing Car (fishing_car_1.gd). A mechanical anglerfish hooked on the player's own
## fishing line. The car pushes the tunables in before add_child, then calls erupt() when the bite cutscene fires.
##
## Moves (no floor markers, cues are on the fish and in the water): LURE SNAG, SUBMERGED BREACH, JAW SNAP & DRAG,
## REACTOR VENT PULSE (phase 2), ROD-LINE REEL + tail whip (desperation). It tracks the player until track_lock_lead
## seconds before each blow and never uses the same move twice in a row.
##
## Signals: hit_player(src, damage) with damage in flat HP (the car applies it), impact(strength, seconds) for camera
## shake, hp_changed, attack_started(name), enraged_started, defeated(self) the moment it dies, sunk when it is gone.

signal defeated(enemy: Node3D)
signal hit_player(src: Node3D, damage: float)
signal hp_changed(hp: float, max_hp: float)
signal impact(strength: float, seconds: float)
signal attack_started(attack_name: String)
signal enraged_started
signal surfaced
signal sunk

const Model := preload("res://scripts/techno_angler_model.gd")
const Lure := preload("res://scripts/techno_angler_lure.gd")
const CYAN := Color(0.3, 0.95, 1.0)
const MAGENTA := Color(1.0, 0.25, 0.85)

enum State { HIDDEN, EMERGE, CIRCLE, SNAG, BREACH, SNAP, VENT, REEL, STAGGER, DEAD }

@export_group("Body")
@export var max_hp: float = 54.0
@export var boss_scale: float = 1.0
@export var swim_height: float = 1.05
@export var swim_speed: float = 5.2
@export var turn_rate_degrees: float = 150.0
@export var circle_radius: float = 9.0
@export var idle_time: float = 1.7
@export var relic_drop_count: int = 1
@export var enemy_element: String = "Water"

@export_group("Phases")
@export var track_lock_lead: float = 0.45
@export var enrage_hp_threshold: float = 0.5
@export var enrage_recovery_multiplier: float = 0.62
@export var rod_reel_hp_threshold: float = 0.25
@export var fissure_interval: float = 3.4
@export var fissure_damage: float = 6.0
@export var fissure_radius: float = 1.5

@export_group("Telegraphs")
@export var telegraph_effects_enabled: bool = true
@export var show_exact_target_markers: bool = false
@export var telegraph_effect_intensity: float = 1.0
@export var windup_charge_duration_multiplier: float = 1.0
@export var telegraph_timing_multipliers: Dictionary = {"snag": 1.0, "breach": 1.0, "snap": 1.0, "vent": 1.0, "reel": 1.0, "whip": 1.0}
@export var charged_windup_moves: Dictionary = {"snag": 1.0, "breach": 1.0, "snap": 1.0, "vent": 1.0, "reel": 1.0, "whip": 1.0}

@export_group("Lure Snag")
@export var lure_snag_range: float = 14.0
@export var lure_snag_pull_distance: float = 4.0
@export var lure_snag_damage: float = 8.0
@export var lure_snag_windup: float = 1.0
@export var lure_snag_speed: float = 34.0

@export_group("Submerged Breach")
@export var breach_wake_speed: float = 9.0
@export var breach_damage: float = 18.0
@export var breach_foam_wall_radius: float = 3.5
@export var breach_chase_time: float = 2.4

@export_group("Jaw Snap")
@export var jaw_snap_damage: float = 16.0
@export var jaw_drag_impulse: float = 11.0
@export var jaw_snap_windup: float = 0.95
@export var jaw_lunge_speed: float = 21.0

@export_group("Reactor Vent")
@export var vent_pulse_ring_count: int = 4
@export var vent_pulse_ring_speed: float = 6.5
@export var vent_pulse_damage: float = 12.0
@export var vent_windup: float = 1.4
@export var vent_ring_interval: float = 0.8
@export var vent_ring_max_radius: float = 26.0
@export var vent_ring_gaps: int = 3
@export var vent_ring_gap_width: float = 0.3

@export_group("Rod-Line Reel")
@export var rod_reel_pull_speed: float = 16.0
@export var rod_reel_windup: float = 1.0
@export var tail_whip_damage: float = 24.0
@export var tail_whip_knockback: float = 14.0
@export var tail_whip_windup: float = 0.75
@export var tail_whip_reach: float = 5.0

@export_group("Weak Point")
@export var lure_weak_point_damage_multiplier: float = 2.0
@export var lure_stagger_seconds: float = 1.5
@export var lure_stagger_weapons: PackedStringArray = ["bolas", "tomahawk"]

# Pushed in by the car.
var player: CharacterBody3D
var water_fx: Node3D
## Callable(at: Vector3, strength: float, radius: float): the car lights the water from below (the wake under the surface).
var underglow: Callable = Callable()
## Water the fish may swim in: x min, x max, z min, z max.
var bounds: Rect2 = Rect2(-13.0, -60.0, 26.0, 62.0)
## [Vector3 centre, radius] of every island.
var islands: Array = []
var surface_y: float = 0.0

var alive: bool = true
var hp: float = 54.0
var state: State = State.HIDDEN
var enraged: bool = false
var last_hit_knockback: float = 8.0
## The rod line reads these: 0 slack .. 1 bar-taut, and how much it glows.
var line_tension: float = 0.0
var line_glow: float = 0.0
## 1 while the reel is dragging the player (the car draws the second strand to the player).
var reel_pull: float = 0.0
var model: Node3D
var lure_target: Node3D

var _rig: Node3D
var _fx: Node3D
var _t: float = 0.0
var _step: int = 0
var _time: float = 0.0
var _heading: float = 0.0
var _aim: Vector3
var _aim_dir: Vector3 = Vector3.FORWARD
var _locked: bool = false
var _last_move: State = State.HIDDEN
var _opened: bool = false
var _reel_used: bool = false
var _depth: float = -4.5 # rig height offset: 0 = swimming at the surface
var _pitch: float = 0.0
var _roll: float = 0.0
var _jaw: float = 0.0
var _stalk_draw: float = 0.0
var _charge: float = 0.0
var _tail_bias: float = 0.0
var _orbit_dir: float = 1.0
var _wake: Node3D
var _wake_emit: CPUParticles3D
var _ring_t: float = 0.0
var _tether: MeshInstance3D
var _tether_mesh: ImmediateMesh
var _tether_head: Vector3
var _tether_len: float = 0.0
var _tether_hit: bool = false
var _pull_left: float = 0.0
var _caught: bool = false
var _rings: Array = [] # {mi, mat, r, phase, hit}
var _rings_left: int = 0
var _fissure_t: float = 0.0
var _fissures: Array = [] # {at, t}
var _frame_body: int = -1
var _frame_lure: int = -1
var _flash: float = 0.0
var _stars: Node3D
var _stagger_from: State = State.CIRCLE
var _mgr_seek: float = 0.0
var _mgr: Node
var _spin_from: float = 0.0
var _dead_t: float = 0.0

class StunWatch extends Node:
	## A stun from a weapon pauses the boss's own _process. If that happens while it is under water it would hang there
	## unhittable, so this child (which keeps running) brings it up to the surface.
	func _process(_d: float) -> void:
		var b := get_parent()
		if b != null and not b.is_processing() and b.get("alive") == true:
			b.call("_stunned_tick")

func _ready() -> void:
	add_to_group("blade_target")
	hp = max_hp
	_rig = Node3D.new()
	_rig.name = "Rig"
	add_child(_rig)
	model = Model.new()
	model.name = "Model"
	_rig.add_child(model)
	model.call("build")
	model.scale = Vector3.ONE * boss_scale
	lure_target = Lure.new()
	lure_target.name = "LureWeakPoint"
	lure_target.set("boss", self)
	lure_target.set("enemy_element", enemy_element)
	(model.get("lure") as Node3D).add_child(lure_target)
	_fx = preload("res://scripts/boss_effect_telegraphs.gd").new()
	add_child(_fx)
	_fx.call("setup", "plasma_cyan", telegraph_effects_enabled, telegraph_effect_intensity, show_exact_target_markers)
	_wake = Node3D.new()
	_wake.name = "Wake"
	_wake.top_level = true
	add_child(_wake)
	_tether_mesh = ImmediateMesh.new()
	_tether = MeshInstance3D.new()
	_tether.name = "SnagTether"
	_tether.mesh = _tether_mesh
	_tether.top_level = true
	_tether.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.vertex_color_use_as_albedo = true
	tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tether.material_override = tm
	add_child(_tether)
	var w := StunWatch.new()
	w.name = "StunWatch"
	add_child(w)
	_set_hidden(true)
	_pose(0.0)

func _tele_k(move: String) -> float:
	var k := float(telegraph_timing_multipliers.get(move, 1.0))
	if charged_windup_moves.has(move):
		k *= float(charged_windup_moves[move]) * windup_charge_duration_multiplier
	return maxf(k, 0.05)

func _k() -> float:
	return boss_scale

# ---------------------------------------------------------------- what the blade and the car ask

## The nearest point of the fish's spine to the player, so it can be struck anywhere along its flank.
func get_hit_center() -> Vector3:
	var c := _rig.global_position
	if player == null or not is_instance_valid(player):
		return c
	var fwd := _forward()
	var along := clampf((player.global_position - c).dot(fwd), -2.2 * _k(), 2.3 * _k())
	var p := c + fwd * along
	p.y = c.y + 0.1
	return p

func mouth_global() -> Vector3:
	return (model.get("mouth") as Node3D).global_position

func lure_global() -> Vector3:
	return (model.get("lure") as Node3D).global_position

func is_submerged() -> bool:
	return _depth < -1.6

func _forward() -> Vector3:
	return Vector3(-sin(_heading), 0.0, -cos(_heading))

func _player_flat() -> Vector3:
	var p := player.global_position
	return Vector3(p.x, surface_y, p.z)

func _flat(p: Vector3) -> Vector3:
	return Vector3(p.x, surface_y, p.z)

func _can_be_hit() -> bool:
	return alive and state != State.HIDDEN and state != State.EMERGE and not is_submerged()

func take_hit(damage: float) -> void:
	if not _can_be_hit():
		return
	var f := Engine.get_process_frames()
	if _frame_lure == f:
		return # the same swing already landed on the lure
	_frame_body = f
	_hurt(damage)

## A hit on the lure bulb (techno_angler_lure.gd).
func lure_hit(damage: float) -> void:
	if not _can_be_hit():
		return
	var f := Engine.get_process_frames()
	var d := damage * lure_weak_point_damage_multiplier
	if _frame_body == f:
		d = damage * maxf(lure_weak_point_damage_multiplier - 1.0, 0.0) # the body hit of this swing is already counted
	_frame_lure = f
	_lure_flare()
	_hurt(d)

func _hurt(damage: float) -> void:
	hp = maxf(hp - damage, 0.0)
	hp_changed.emit(hp, max_hp)
	_flash = 1.0
	_sparks(get_hit_center(), 10)
	if hp <= 0.0:
		_die()
		return
	if not enraged and hp <= max_hp * enrage_hp_threshold:
		_enrage()

func _lure_flare() -> void:
	var bm := model.get("bulb_mat") as ShaderMaterial
	bm.set_shader_parameter("flare", 1.0)
	create_tween().tween_method(func(v: float) -> void: bm.set_shader_parameter("flare", v), 1.0, 0.0, 0.35)
	_sparks(lure_global(), 16)

## A stagger from the weak point (Bolas, Tomahawk, or any ranged hit on the bulb).
func stagger(seconds: float) -> void:
	if not _can_be_hit() or state == State.STAGGER:
		return
	_cancel_move()
	state = State.STAGGER
	_t = seconds
	_show_stars(true)
	_lure_flare()
	impact.emit(0.06, 0.3)

func _on_weapon_hit(id: String, target: Node3D, _dealt: float, info: Dictionary) -> void:
	if target != lure_target:
		return
	var named := false
	for w in lure_stagger_weapons:
		if id.findn(w) >= 0:
			named = true
	if named or bool(info.get("ranged", false)):
		stagger(lure_stagger_seconds)

func _seek_weapon_manager(delta: float) -> void:
	if _mgr != null and is_instance_valid(_mgr):
		return
	_mgr_seek -= delta
	if _mgr_seek > 0.0:
		return
	_mgr_seek = 1.0
	var car := get_parent()
	while car != null and not (car.has_method("_build_world")):
		car = car.get_parent()
	if car == null:
		return
	_mgr = car.find_child("WeaponArchetypesManager", true, false)
	if _mgr != null and _mgr.has_signal("weapon_hit") and not _mgr.is_connected("weapon_hit", _on_weapon_hit):
		_mgr.connect("weapon_hit", _on_weapon_hit)

# ---------------------------------------------------------------- the bite

## Bursts out of the water at `at` (the bobber). Called by the car's bite cutscene.
func erupt(at: Vector3, seconds: float = 2.2) -> void:
	if state != State.HIDDEN:
		return
	global_position = _flat(at)
	_face(_player_flat(), 1000.0, 1.0)
	_set_hidden(false)
	state = State.EMERGE
	_t = 0.0
	_step = 0
	_emerge_len = maxf(seconds, 0.8)
	_depth = -4.0
	if water_fx != null:
		water_fx.call("foam_wall", global_position, 2.6 * _k(), 5.5)
	impact.emit(0.3, 0.9)
	_sfx("sub_rumble", 0.7, 2.0)
	_sfx("bellow_inhale", 0.8, 0.0)

var _emerge_len: float = 2.2

func _set_hidden(h: bool) -> void:
	_rig.visible = not h
	if lure_target != null:
		lure_target.set("alive", not h)

# ---------------------------------------------------------------- main loop

func _process(delta: float) -> void:
	_time += delta
	if player == null or not is_instance_valid(player):
		return
	_seek_weapon_manager(delta)
	match state:
		State.HIDDEN:
			return
		State.EMERGE:
			_do_emerge(delta)
		State.CIRCLE:
			_do_circle(delta)
		State.SNAG:
			_do_snag(delta)
		State.BREACH:
			_do_breach(delta)
		State.SNAP:
			_do_snap(delta)
		State.VENT:
			_do_vent(delta)
		State.REEL:
			_do_reel(delta)
		State.STAGGER:
			_do_stagger(delta)
		State.DEAD:
			_do_dead(delta)
	if alive:
		_step_rings(delta)
		_step_fissures(delta)
		_keep_in_water()
	_pose(delta)

func _stunned_tick() -> void:
	# paused by a weapon stun: never stay under water, and keep the rings and the pose honest
	if is_submerged() or state == State.BREACH:
		_cancel_move()
		_depth = 0.0
		state = State.CIRCLE
		_t = idle_time
		if water_fx != null:
			water_fx.call("column", global_position, 2.0 * _k(), 3.0)
		_pose(0.016)
	reel_pull = 0.0

func _do_emerge(delta: float) -> void:
	_t += delta
	var f := clampf(_t / _emerge_len, 0.0, 1.0)
	# a leap: up out of the water, hang, crash back down to swimming height
	var leap := sin(minf(f / 0.75, 1.0) * PI)
	_depth = lerpf(-4.0, 0.0, smoothstep(0.0, 0.45, f)) + leap * 3.4
	_pitch = lerpf(0.9, 0.0, smoothstep(0.25, 0.8, f))
	_jaw = lerpf(1.0, 0.25, smoothstep(0.6, 1.0, f))
	_charge = 1.0 - f
	line_tension = 1.0
	line_glow = 1.0 - f
	if _step == 0 and f > 0.74:
		_step = 1
		if water_fx != null:
			water_fx.call("column", global_position, 2.4 * _k(), 4.0)
		impact.emit(0.22, 0.6)
		surfaced.emit()
	if f >= 1.0:
		_idle(idle_time * 0.8)

func _idle(pause: float) -> void:
	state = State.CIRCLE
	_t = pause * (enrage_recovery_multiplier if enraged else 1.0)
	_step = 0
	_locked = false
	_caught = false
	reel_pull = 0.0
	if randf() < 0.35:
		_orbit_dir = -_orbit_dir

func _do_circle(delta: float) -> void:
	_t -= delta
	_depth = move_toward(_depth, 0.0, delta * 5.0)
	_pitch = lerpf(_pitch, 0.0, delta * 4.0)
	_roll = lerpf(_roll, 0.0, delta * 4.0)
	_jaw = lerpf(_jaw, 0.12 + 0.06 * sin(_time * 1.7), delta * 5.0)
	_stalk_draw = lerpf(_stalk_draw, -0.55, delta * 3.0) # the bulb hangs low between attacks: the opening
	_charge = lerpf(_charge, 0.0, delta * 3.0)
	line_tension = lerpf(line_tension, 0.12, delta * 2.0)
	line_glow = lerpf(line_glow, 0.0, delta * 3.0)
	# orbit the player
	var to_p := _player_flat() - global_position
	var d := to_p.length()
	var dir := to_p / maxf(d, 0.01)
	var tangent := Vector3(-dir.z, 0.0, dir.x) * _orbit_dir
	var want := tangent + dir * clampf((d - circle_radius * _k()) * 0.35, -1.0, 1.0)
	want = want.normalized()
	var sp := swim_speed * (1.25 if enraged else 1.0)
	global_position += want * sp * delta
	_face(global_position + want.lerp(dir, 0.45), turn_rate_degrees, delta)
	if _t <= 0.0:
		_pick_move()

func _pick_move() -> void:
	var pool: Array = [State.SNAG, State.BREACH, State.SNAP]
	if enraged:
		pool.append(State.VENT)
	var low := hp <= max_hp * rod_reel_hp_threshold
	if low:
		pool.append(State.REEL)
	var pick: State
	if not _opened:
		pick = State.SNAG
		_opened = true
	elif low and not _reel_used:
		pick = State.REEL
	else:
		pool.erase(_last_move)
		var d := (_player_flat() - global_position).length()
		if d > lure_snag_range * 0.95:
			pool.erase(State.SNAG)
		if d < 4.0 * _k() and pool.size() > 1:
			pool.erase(State.BREACH) if randf() < 0.5 else pool.erase(State.SNAG)
		if pool.is_empty():
			pool = [State.BREACH]
		pick = pool[randi() % pool.size()]
	_last_move = pick
	state = pick
	_t = 0.0
	_step = 0
	_locked = false
	_caught = false
	match pick:
		State.SNAG:
			attack_started.emit("LURE SNAG")
			_fx.call("charge", model.get("lure"), Vector3.ZERO, lure_snag_windup * _tele_k("snag"), "plasma_cyan", 0.8)
			_sfx("whine_rise", 1.1)
		State.BREACH:
			attack_started.emit("SUBMERGED BREACH")
			_sfx("hydraulic_hiss", 0.7)
		State.SNAP:
			attack_started.emit("JAW SNAP")
			_fx.call("edge_glint", model.get("mouth"), Vector3.ZERO, jaw_snap_windup * _tele_k("snap"), "plasma_cyan", 1.4)
			_sfx("feral_snarl", 0.75)
		State.VENT:
			attack_started.emit("REACTOR VENT")
			_fx.call("body_aura_pulse", self, swim_height + 0.6, vent_windup * _tele_k("vent"), "magenta", 4)
			_sfx("whine_rise", 0.6)
			_sfx("sub_rumble", 1.0)
		State.REEL:
			_reel_used = true
			attack_started.emit("ROD-LINE REEL")
			_sfx("metallic_scrape", 0.8)

# ---------------------------------------------------------------- LURE SNAG

func _do_snag(delta: float) -> void:
	_t += delta
	var wind := lure_snag_windup * _tele_k("snag")
	match _step:
		0: # wind-up: the stalk draws back, arcs gather
			var f := clampf(_t / wind, 0.0, 1.0)
			_stalk_draw = lerpf(_stalk_draw, 1.0, delta * 5.0)
			_charge = f
			_jaw = lerpf(_jaw, 0.35, delta * 4.0)
			_track_aim(wind - _t, delta, 1.15)
			if _t >= wind:
				_step = 1
				_t = 0.0
				_tether_head = lure_global()
				_tether_len = 0.0
				_tether_hit = false
				_aim_dir = (_aim - _tether_head).normalized()
				_sfx("fuse_sizzle", 1.4, -2.0)
		1: # the bulb's tether lashes out
			_stalk_draw = lerpf(_stalk_draw, -1.0, delta * 18.0)
			_charge = 0.4
			var stepd := lure_snag_speed * delta
			_tether_len += stepd
			_tether_head += _aim_dir * stepd
			if _tether_head.y < surface_y + 0.9:
				_aim_dir.y = 0.0
				_aim_dir = _aim_dir.normalized()
				_tether_head.y = surface_y + 0.9
			var pc := player.global_position + Vector3(0, 1.0, 0)
			var dv := pc - _tether_head
			if not _tether_hit and Vector2(dv.x, dv.z).length() < 0.95 and absf(dv.y) < 1.3:
				_tether_hit = true
				last_hit_knockback = 0.0
				hit_player.emit(self, lure_snag_damage)
				_pull_left = lure_snag_pull_distance
				_step = 2
				_t = 0.0
				_sparks(pc, 14)
			elif _tether_len >= lure_snag_range:
				_step = 3
				_t = 0.0
			_draw_tether(_tether_head, 1.0)
		2: # hooked: yanked toward the fish, then it snaps back
			var pc2 := player.global_position + Vector3(0, 1.0, 0)
			var pull := minf(_pull_left, lure_snag_pull_distance / 0.32 * delta)
			_pull_left -= pull
			var to_me := _flat(global_position) - _player_flat()
			if to_me.length() > 3.2 * _k():
				_move_player(to_me.normalized() * pull)
			line_tension = 1.0
			_draw_tether(pc2, 1.0)
			if _pull_left <= 0.001 or _t > 0.5:
				_tether_head = pc2
				_step = 3
				_t = 0.0
		3: # retract and recover with the bulb hanging low
			var back := clampf(_t / 0.22, 0.0, 1.0)
			_draw_tether(_tether_head.lerp(lure_global(), back), 1.0 - back)
			_charge = lerpf(_charge, 0.0, delta * 4.0)
			if _t > 1.15 * (enrage_recovery_multiplier if enraged else 1.0):
				_tether_mesh.clear_surfaces()
				_idle(idle_time)

func _draw_tether(head: Vector3, power: float) -> void:
	_tether_mesh.clear_surfaces()
	if power <= 0.02:
		return
	var a := lure_global()
	var n := 12
	var cam := get_viewport().get_camera_3d()
	var view := (cam.global_position - a).normalized() if cam != null else Vector3.UP
	_tether_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in n + 1:
		var f := float(i) / n
		var p := a.lerp(head, f)
		var jit := sin(f * PI) * 0.16
		p += Vector3(sin(_time * 40.0 + i * 1.7), cos(_time * 33.0 + i * 2.3), sin(_time * 29.0 + i)) * jit
		var side := (head - a).cross(view).normalized() * (0.05 + 0.03 * sin(_time * 50.0 + i))
		var c := CYAN.lerp(Color.WHITE, 0.4) * power * 1.6
		_tether_mesh.surface_set_color(c)
		_tether_mesh.surface_add_vertex(p - side)
		_tether_mesh.surface_set_color(c)
		_tether_mesh.surface_add_vertex(p + side)
	_tether_mesh.surface_end()

# ---------------------------------------------------------------- SUBMERGED BREACH

func _do_breach(delta: float) -> void:
	_t += delta
	var chase := breach_chase_time * _tele_k("breach")
	match _step:
		0: # dive
			_pitch = lerpf(_pitch, -0.7, delta * 6.0)
			_depth = move_toward(_depth, -4.2, delta * 7.5)
			line_tension = lerpf(line_tension, 1.0, delta * 6.0)
			global_position += _forward() * swim_speed * delta
			if _depth <= -4.0:
				_step = 1
				_t = 0.0
				_ring_t = 0.0
				if water_fx != null:
					water_fx.call("column", global_position, 1.6 * _k(), 2.4)
					_wake_emit = water_fx.call("bubbling", global_position, 1.3 * _k(), 0.0)
				_wake.global_position = global_position
				_fx.call("vortex_pull", _wake, Vector3(0, 0.15, 0), chase, "plasma_cyan", 2.4 * _k())
		1: # the wake hunts the player, speeding up, then locks
			var f := clampf(_t / chase, 0.0, 1.0)
			var left := chase - _t
			line_tension = 1.0
			line_glow = 0.25 + 0.4 * f
			if left > track_lock_lead:
				var to_p := _player_flat() - global_position
				var sp := breach_wake_speed * lerpf(0.75, 1.7, f * f)
				if to_p.length() > 0.3:
					global_position += to_p.normalized() * minf(sp * delta, to_p.length())
					_face(_player_flat(), 400.0, delta)
			_wake.global_position = _flat(global_position)
			if is_instance_valid(_wake_emit):
				_wake_emit.global_position = _flat(global_position) + Vector3(0, 0.03, 0)
				_wake_emit.speed_scale = 1.0 + f * 2.5
			if underglow.is_valid():
				underglow.call(global_position, 0.6 + 1.4 * f, lerpf(3.6, 2.2, f) * _k())
			_ring_t -= delta
			if _ring_t <= 0.0 and water_fx != null:
				_ring_t = lerpf(0.42, 0.11, f)
				water_fx.call("ring", global_position, lerpf(1.6, 2.6, f) * _k(), 0.7, CYAN.lerp(MAGENTA, 0.25 * f), 0.8 + f, 0.1)
			_depth = lerpf(-4.2, -1.9, smoothstep(0.7, 1.0, f)) # the silhouette rises
			_pitch = lerpf(_pitch, 0.85, delta * 3.0)
			if _t >= chase:
				_step = 2
				_t = 0.0
				_end_wake()
				_burst()
		2: # out at an angle, over, and back in
			var f2 := clampf(_t / 1.15, 0.0, 1.0)
			_depth = -1.9 + sin(f2 * PI) * 5.2 + f2 * 1.9
			_pitch = lerpf(0.95, -0.55, f2)
			_jaw = 1.0 - f2 * 0.6
			global_position += _forward() * 7.0 * (1.0 - f2 * 0.5) * delta
			line_tension = 1.0
			line_glow = 1.0 - f2
			if f2 >= 1.0:
				_step = 3
				_t = 0.0
				_depth = 0.0
				if water_fx != null:
					water_fx.call("column", global_position, 2.2 * _k(), 3.4)
				impact.emit(0.2, 0.5)
		3:
			_pitch = lerpf(_pitch, 0.0, delta * 5.0)
			_stalk_draw = lerpf(_stalk_draw, -0.8, delta * 4.0)
			if _t > 1.25 * (enrage_recovery_multiplier if enraged else 1.0):
				_idle(idle_time)

func _burst() -> void:
	var at := _flat(global_position)
	if water_fx != null:
		water_fx.call("foam_wall", at, breach_foam_wall_radius * _k(), 5.0)
	if underglow.is_valid():
		underglow.call(at, 0.0, 3.0)
	impact.emit(0.34, 0.8)
	_sfx("sub_rumble", 0.9, 3.0)
	var pp := player.global_position
	if Vector2(pp.x - at.x, pp.z - at.z).length() <= breach_foam_wall_radius * _k() and pp.y < surface_y + 2.4:
		last_hit_knockback = 10.0
		hit_player.emit(self, breach_damage)

func _end_wake() -> void:
	if is_instance_valid(_wake_emit):
		_wake_emit.emitting = false
		get_tree().create_timer(1.0).timeout.connect(_wake_emit.queue_free)
	_wake_emit = null

# ---------------------------------------------------------------- JAW SNAP & DRAG

func _do_snap(delta: float) -> void:
	_t += delta
	var wind := jaw_snap_windup * _tele_k("snap")
	match _step:
		0: # rear back, jaws wide, line going taut
			var f := clampf(_t / wind, 0.0, 1.0)
			_jaw = lerpf(_jaw, 1.0, delta * 5.0)
			_pitch = lerpf(_pitch, 0.22, delta * 4.0)
			_stalk_draw = lerpf(_stalk_draw, 0.6, delta * 4.0)
			line_tension = lerpf(line_tension, 1.0, delta * 4.0)
			_charge = f * 0.6
			global_position -= _forward() * 2.2 * delta * (1.0 - f)
			_track_aim(wind - _t, delta, 0.0)
			if _t >= wind:
				_step = 1
				_t = 0.0
				var flat := _flat(_aim) - _flat(global_position)
				_aim_dir = flat.normalized() if flat.length() > 0.1 else _forward()
				_snap_len = clampf(flat.length() + 5.0, 8.0, 22.0)
				_snap_side = 1.0 if randf() < 0.5 else -1.0
				_sfx("hydraulic_hiss", 1.3, -2.0)
		1: # the lunge: a sweeping charge across the surface that drags whoever it catches
			var dur := _snap_len / jaw_lunge_speed
			var f1 := clampf(_t / dur, 0.0, 1.0)
			var sweep := _aim_dir.rotated(Vector3.UP, _snap_side * lerpf(0.0, 0.5, f1))
			var motion := sweep * jaw_lunge_speed * delta
			global_position += motion
			_heading = lerp_angle(_heading, atan2(-sweep.x, -sweep.z), delta * 12.0)
			_roll = lerpf(_roll, -_snap_side * 0.3, delta * 6.0)
			_pitch = lerpf(_pitch, 0.0, delta * 8.0)
			line_tension = 1.0
			line_glow = 1.0
			_ring_t -= delta
			if _ring_t <= 0.0 and water_fx != null:
				_ring_t = 0.07
				water_fx.call("step_splash", global_position - _forward() * 1.5, 2.6 * _k(), CYAN)
			var m := _flat(mouth_global())
			var dp := _player_flat() - m
			if dp.length() < 2.3 * _k() and player.global_position.y < surface_y + 2.0 and not bool(player.get("is_rolling")):
				if not _caught:
					_caught = true
					impact.emit(0.12, 0.3)
				# caught on the snout and swept along: no damage yet, a roll breaks free before the jaws close
				var hold := m + sweep * 1.1 * _k()
				_move_player((hold - _player_flat()) * minf(delta * 12.0, 1.0))
				player.velocity += Vector3(-sweep.z, 0.0, sweep.x) * _snap_side * jaw_drag_impulse * delta
			if f1 >= 1.0:
				_step = 2
				_t = 0.0
		2: # the jaws snap shut at the end of the sweep
			_jaw = lerpf(_jaw, 0.0, delta * 30.0)
			if _t >= 0.1:
				_step = 3
				_t = 0.0
				var m2 := _flat(mouth_global())
				_sparks(mouth_global(), 12)
				impact.emit(0.16, 0.35)
				_sfx("metallic_scrape", 1.5, -1.0)
				if (_player_flat() - m2).length() < 2.5 * _k() and player.global_position.y < surface_y + 2.0:
					last_hit_knockback = jaw_drag_impulse
					hit_player.emit(self, jaw_snap_damage)
		3:
			_roll = lerpf(_roll, 0.0, delta * 4.0)
			line_glow = lerpf(line_glow, 0.0, delta * 4.0)
			_stalk_draw = lerpf(_stalk_draw, -0.8, delta * 4.0)
			global_position += _forward() * 3.0 * delta * maxf(1.0 - _t, 0.0)
			if _t > 1.3 * (enrage_recovery_multiplier if enraged else 1.0):
				_idle(idle_time)

var _snap_len: float = 12.0
var _snap_side: float = 1.0

# ---------------------------------------------------------------- REACTOR VENT PULSE

func _do_vent(delta: float) -> void:
	_t += delta
	var wind := vent_windup * _tele_k("vent")
	match _step:
		0: # conduits flare, the reactor spins up
			var f := clampf(_t / wind, 0.0, 1.0)
			_charge = f
			_pitch = lerpf(_pitch, 0.15, delta * 3.0)
			_jaw = lerpf(_jaw, 0.5, delta * 3.0)
			_depth = lerpf(_depth, 0.5, delta * 2.0)
			_face(_player_flat(), turn_rate_degrees * 0.5, delta)
			_ring_t -= delta
			if _ring_t <= 0.0 and water_fx != null:
				_ring_t = lerpf(0.4, 0.14, f)
				water_fx.call("ring", global_position, 3.0 * _k(), 0.5, MAGENTA.lerp(CYAN, randf()), 1.0 + f, 0.08)
			if _t >= wind:
				_step = 1
				_t = vent_ring_interval
				_rings_left = vent_pulse_ring_count
		1:
			_charge = 1.0
			if _t >= vent_ring_interval and _rings_left > 0:
				_t = 0.0
				_rings_left -= 1
				_spawn_shock_ring()
				_depth = 0.9
			_depth = lerpf(_depth, 0.3, delta * 5.0)
			if _rings_left <= 0 and _t > 0.4:
				_step = 2
				_t = 0.0
		2:
			_charge = lerpf(_charge, 0.0, delta * 2.5)
			_stalk_draw = lerpf(_stalk_draw, -0.8, delta * 4.0)
			if _t > 1.5 * enrage_recovery_multiplier:
				_idle(idle_time)

func _spawn_shock_ring() -> void:
	impact.emit(0.14, 0.3)
	_sfx("fuse_sizzle", 0.8, 1.0)
	if water_fx == null:
		return
	var col := CYAN if _rings_left % 2 == 0 else MAGENTA
	var made: Array = water_fx.call("make_ring", global_position, vent_ring_max_radius, col, 2.2, 0.02)
	var mat: ShaderMaterial = made[1]
	var phase := randf() * TAU
	mat.set_shader_parameter("gap_count", float(vent_ring_gaps))
	mat.set_shader_parameter("gap_width", vent_ring_gap_width)
	mat.set_shader_parameter("gap_phase", phase)
	mat.set_shader_parameter("crackle", 1.0)
	mat.set_shader_parameter("echo", 0.0)
	_rings.append({"mi": made[0], "mat": mat, "r": 1.2 * _k(), "phase": phase, "hit": false, "at": _flat(global_position)})
	water_fx.call("droplets", global_position, 30, 5.0, col, 80.0)

## Same gap mask as water_ring.gdshader, so what the player sees is what hits.
func _ring_gap(dx: float, dz: float, phase: float) -> bool:
	if vent_ring_gaps <= 0:
		return false
	var s := cos((atan2(dz, dx) + phase) * float(vent_ring_gaps)) * 0.5 + 0.5
	return (1.0 - s) < vent_ring_gap_width + 0.04

func _step_rings(delta: float) -> void:
	for i in range(_rings.size() - 1, -1, -1):
		var r: Dictionary = _rings[i]
		var prev := float(r["r"])
		var now := prev + vent_pulse_ring_speed * delta
		r["r"] = now
		var mat: ShaderMaterial = r["mat"]
		mat.set_shader_parameter("progress", clampf((now / vent_ring_max_radius - 0.087) / 0.913, 0.0, 1.0))
		var at: Vector3 = r["at"]
		var pp := player.global_position
		var dx := pp.x - at.x
		var dz := pp.z - at.z
		var d := Vector2(dx, dz).length()
		if not bool(r["hit"]) and d >= prev - 0.35 and d <= now + 0.35 and pp.y < surface_y + 0.55 and not _ring_gap(dx, dz, float(r["phase"])):
			r["hit"] = true
			last_hit_knockback = 5.0
			hit_player.emit(self, vent_pulse_damage) # a roll's i-frames pass through it (PlayerHealth)
		if now >= vent_ring_max_radius:
			(r["mi"] as Node).queue_free()
			_rings.remove_at(i)

# ---------------------------------------------------------------- ROD-LINE REEL + tail whip

func _do_reel(delta: float) -> void:
	_t += delta
	match _step:
		0: # the line goes bar-taut
			var wind := rod_reel_windup * _tele_k("reel")
			line_tension = lerpf(line_tension, 1.0, delta * 9.0)
			line_glow = clampf(_t / wind, 0.0, 1.0)
			_jaw = lerpf(_jaw, 0.0, delta * 10.0)
			_pitch = lerpf(_pitch, -0.15, delta * 4.0)
			_face(_player_flat(), turn_rate_degrees, delta)
			global_position -= _forward() * 1.6 * delta
			if _t >= wind:
				_step = 1
				_t = 0.0
				_sfx("metallic_scrape", 1.2, 0.0)
		1: # hauls the player in
			reel_pull = 1.0
			line_tension = 1.0
			line_glow = 1.0
			var to_me := _flat(global_position) - _player_flat()
			var sp := rod_reel_pull_speed * (0.35 if bool(player.get("is_rolling")) else 1.0)
			if to_me.length() > 4.2 * _k():
				_move_player(to_me.normalized() * sp * delta)
			_face(_player_flat(), turn_rate_degrees, delta)
			if to_me.length() <= 4.4 * _k() or _t > 1.7:
				_step = 2
				_t = 0.0
				reel_pull = 0.0
				_spin_from = _heading
				_fx.call("limb_arc_sparks", model.get("tail"), Vector3.ZERO, Vector3.BACK, tail_whip_windup * _tele_k("whip"), "magenta", 1.6)
				_sfx("whine_rise", 0.8)
		2: # turns side-on, tail cocked, thruster charging
			var wind2 := tail_whip_windup * _tele_k("whip")
			var f := clampf(_t / wind2, 0.0, 1.0)
			_heading = _spin_from + f * 1.2
			_tail_bias = lerpf(_tail_bias, -1.0, delta * 8.0)
			_charge = f
			line_glow = 1.0 - f
			model.call("set_thrust", f)
			if _t >= wind2:
				_step = 3
				_t = 0.0
				_spin_from = _heading
		3: # the whip
			var f3 := clampf(_t / 0.28, 0.0, 1.0)
			_heading = _spin_from - f3 * 4.4
			_tail_bias = lerpf(-1.0, 1.2, f3)
			if f3 >= 1.0:
				_step = 4
				_t = 0.0
				impact.emit(0.3, 0.6)
				if water_fx != null:
					water_fx.call("foam_wall", global_position, tail_whip_reach * 0.7 * _k(), 2.6)
				if (_player_flat() - _flat(global_position)).length() <= tail_whip_reach * _k() and player.global_position.y < surface_y + 2.2:
					last_hit_knockback = tail_whip_knockback
					hit_player.emit(self, tail_whip_damage)
		4:
			_tail_bias = lerpf(_tail_bias, 0.0, delta * 3.0)
			_charge = lerpf(_charge, 0.0, delta * 3.0)
			model.call("set_thrust", 0.0)
			_stalk_draw = lerpf(_stalk_draw, -0.8, delta * 4.0)
			if _t > 1.6 * (enrage_recovery_multiplier if enraged else 1.0):
				_idle(idle_time)

# ---------------------------------------------------------------- stagger, enrage, fissures

func _do_stagger(delta: float) -> void:
	_t -= delta
	_depth = move_toward(_depth, -0.15, delta * 4.0)
	_roll = lerpf(_roll, 0.35 * sin(_time * 2.2), delta * 5.0)
	_pitch = lerpf(_pitch, -0.12, delta * 4.0)
	_jaw = lerpf(_jaw, 0.6, delta * 5.0)
	_stalk_draw = lerpf(_stalk_draw, -1.0, delta * 6.0)
	_charge = 0.3 + 0.3 * sin(_time * 30.0)
	line_tension = lerpf(line_tension, 0.0, delta * 4.0)
	if _stars != null:
		_stars.rotation.y += delta * 3.2
		_stars.global_position = lure_global() + Vector3(0, 0.7, 0)
	if _t <= 0.0:
		_show_stars(false)
		_idle(idle_time * 0.5)

func _cancel_move() -> void:
	_tether_mesh.clear_surfaces()
	_end_wake()
	reel_pull = 0.0
	_tail_bias = 0.0
	model.call("set_thrust", 0.0)
	_fx.call("stop_all")
	if underglow.is_valid():
		underglow.call(global_position, 0.0, 3.0)

func _enrage() -> void:
	enraged = true
	_fissure_t = fissure_interval * 0.6
	enraged_started.emit()
	attack_started.emit("ENRAGED")
	impact.emit(0.2, 0.7)
	_sfx("bellow_inhale", 0.7, 2.0)
	if water_fx != null:
		water_fx.call("ring", global_position, 9.0, 0.9, MAGENTA, 2.2, 0.06)

## Phase 2: small geysers break the surface near the player. Each one bubbles first.
func _step_fissures(delta: float) -> void:
	if enraged and state != State.STAGGER:
		_fissure_t -= delta
		if _fissure_t <= 0.0:
			_fissure_t = fissure_interval * randf_range(0.7, 1.25)
			for n in 2:
				var a := randf() * TAU
				var at := _player_flat() + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.6, 6.0)
				_fissures.append({"at": at, "t": 1.25})
				if water_fx != null:
					water_fx.call("bubbling", at, fissure_radius * 0.7, 1.2, MAGENTA.lerp(CYAN, 0.5))
					water_fx.call("ring", at, fissure_radius, 1.2, MAGENTA, 1.0, 0.1)
	for i in range(_fissures.size() - 1, -1, -1):
		var fz: Dictionary = _fissures[i]
		fz["t"] = float(fz["t"]) - delta
		if float(fz["t"]) <= 0.0:
			var at2: Vector3 = fz["at"]
			if water_fx != null:
				water_fx.call("column", at2, fissure_radius * 0.55, 3.6, 0.8, Color(0.8, 0.9, 1.0))
			var pp := player.global_position
			if Vector2(pp.x - at2.x, pp.z - at2.z).length() < fissure_radius and pp.y < surface_y + 1.6:
				last_hit_knockback = 3.0
				hit_player.emit(self, fissure_damage)
			_fissures.remove_at(i)

# ---------------------------------------------------------------- death

func _die() -> void:
	alive = false
	_cancel_move()
	state = State.DEAD
	remove_from_group("blade_target")
	lure_target.set("alive", false)
	lure_target.remove_from_group("blade_target")
	_show_stars(false)
	for r in _rings:
		(r["mi"] as Node).queue_free()
	_rings.clear()
	_fissures.clear()
	_dead_t = 0.0
	line_tension = 1.0
	impact.emit(0.3, 0.9)
	_sfx("sub_rumble", 0.6, 3.0)
	defeated.emit(self)

func _do_dead(delta: float) -> void:
	_dead_t += delta
	var f := clampf(_dead_t / 4.2, 0.0, 1.0)
	# shorting out: lights stutter, it rolls belly-up and slides under
	_charge = 0.5 + 0.5 * sin(_time * 37.0) if f < 0.6 else 0.0
	_roll = lerpf(_roll, 2.6, delta * 0.9)
	_pitch = lerpf(_pitch, -0.5, delta * 0.8)
	_jaw = lerpf(_jaw, 0.8, delta * 2.0)
	_stalk_draw = lerpf(_stalk_draw, -1.0, delta * 2.0)
	_depth = lerpf(0.0, -6.5, f * f)
	line_tension = 1.0 - f
	model.call("set_power", _charge * (1.0 - f), 1.0 - f, smoothstep(0.1, 0.75, f))
	model.call("update_arcs", (1.0 - f) * (0.5 + 0.5 * sin(_time * 23.0)), _time)
	_ring_t -= delta
	if _ring_t <= 0.0 and f < 0.9:
		_ring_t = 0.22
		_sparks(_rig.global_position + Vector3(randf_range(-1.5, 1.5), randf_range(0.0, 1.0), randf_range(-1.5, 1.5)) * _k(), 10)
		if water_fx != null:
			water_fx.call("ring", global_position, 3.5 * _k(), 0.9, CYAN.lerp(MAGENTA, randf()), 1.2 * (1.0 - f), 0.08)
			water_fx.call("bubbling", global_position + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5)), 0.8, 0.5)
	if underglow.is_valid():
		underglow.call(global_position, (1.0 - f) * 1.5 * (0.6 + 0.4 * sin(_time * 19.0)), 4.0)
	_apply_rig()
	if f >= 1.0:
		if water_fx != null:
			water_fx.call("column", global_position, 2.0, 4.5, 1.1, Color(0.7, 0.95, 1.0))
		if underglow.is_valid():
			underglow.call(global_position, 0.0, 3.0)
		impact.emit(0.18, 0.5)
		_rig.visible = false
		set_process(false)
		sunk.emit()

# ---------------------------------------------------------------- helpers

## Turns toward the player until track_lock_lead seconds before the blow, then commits to where they were.
func _track_aim(time_left: float, delta: float, aim_height: float) -> void:
	if time_left > track_lock_lead or not _locked:
		if time_left <= track_lock_lead:
			_locked = true
		_aim = player.global_position + Vector3(0, aim_height, 0)
		_face(_player_flat(), turn_rate_degrees * 1.6, delta)

func _face(at: Vector3, rate_deg: float, delta: float) -> void:
	var d := at - global_position
	d.y = 0.0
	if d.length_squared() < 0.0004:
		return
	var want := atan2(-d.x, -d.z)
	var diff := wrapf(want - _heading, -PI, PI)
	var stepr := deg_to_rad(rate_deg) * delta
	_heading += clampf(diff, -stepr, stepr)

func _move_player(motion: Vector3) -> void:
	motion.y = 0.0
	if player.is_inside_tree():
		player.move_and_collide(motion)

func _keep_in_water() -> void:
	var p := global_position
	p.x = clampf(p.x, bounds.position.x, bounds.end.x)
	p.z = clampf(p.z, bounds.position.y, bounds.end.y)
	for isl in islands:
		var c: Vector3 = isl[0]
		var r := float(isl[1]) + 2.0 * _k()
		var d := Vector2(p.x - c.x, p.z - c.z)
		if d.length() < r:
			var n := d.normalized() if d.length() > 0.01 else Vector2.RIGHT
			p.x = c.x + n.x * r
			p.z = c.z + n.y * r
	p.y = surface_y
	global_position = p

func _apply_rig() -> void:
	rotation.y = _heading
	_rig.position.y = swim_height * _k() + _depth + (0.0 if state == State.DEAD else 0.12 * sin(_time * 1.6))
	_rig.rotation = Vector3(_pitch, 0.0, _roll)

func _pose(delta: float) -> void:
	if state == State.DEAD:
		return
	_apply_rig()
	var swim := 1.0 if state == State.CIRCLE else 0.5
	model.call("set_jaw", _jaw)
	model.call("pose_stalk", _stalk_draw, sin(_time * 1.9), sin(_time * 1.3) * 0.5)
	model.call("pose_tail", sin(_time * (3.4 if enraged else 2.6)) * 0.32 * swim + _tail_bias)
	model.call("pose_fins", sin(_time * 2.3))
	if state != State.REEL:
		model.call("set_thrust", 0.25 * swim + (0.75 if state == State.SNAP and _step == 1 else 0.0))
	model.call("set_power", clampf(_charge + _flash * 0.6, 0.0, 1.0), 1.0 if enraged else 0.0, 0.0)
	model.call("update_arcs", clampf(0.25 + _charge * 0.75 + (0.2 if enraged else 0.0), 0.0, 1.0), _time)
	var ll := model.get("lure_light") as OmniLight3D
	if ll != null:
		ll.light_energy = 2.0 + _charge * 4.0 + _flash * 3.0
	_flash = maxf(_flash - delta * 5.0, 0.0)
	var pm := model.get("plate_mat") as StandardMaterial3D
	if pm != null:
		pm.emission_enabled = _flash > 0.01
		pm.emission = Color(1, 1, 1)
		pm.emission_energy_multiplier = _flash * 0.8

func _sparks(at: Vector3, count: int) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = count
	p.lifetime = 0.4
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 6.0
	p.gravity = Vector3(0, -9.0, 0)
	var m := BoxMesh.new()
	m.size = Vector3(0.03, 0.03, 0.12)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(0.7, 0.97, 1.0)
	sm.emission_enabled = true
	sm.emission = CYAN
	sm.emission_energy_multiplier = 3.0
	m.material = sm
	p.mesh = m
	p.top_level = true
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(0.9).timeout.connect(p.queue_free)

func _sfx(preset: String, pitch: float = 1.0, db: float = -4.0) -> void:
	if _fx != null:
		_fx.call("windup_sfx", _rig.global_position, preset, pitch, db)

## Rule: a stunned enemy shows the Hivemind car's circling yellow stars.
func _show_stars(on: bool) -> void:
	if on and _stars == null:
		var hive: Script = load("res://scripts/hivemind_enemy.gd")
		if hive != null:
			if hive.get("_star_mesh") == null:
				hive.call("_make_star")
			_stars = Node3D.new()
			_stars.name = "StunStars"
			_stars.top_level = true
			add_child(_stars)
			for i in 5:
				var a := TAU * i / 5.0
				var s := MeshInstance3D.new()
				s.mesh = hive.get("_star_mesh") as Mesh
				s.material_override = hive.get("_star_mat") as Material
				s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				s.position = Vector3(cos(a), 0.0, sin(a)) * 0.8
				s.scale = Vector3.ONE * 0.09
				_stars.add_child(s)
	if _stars != null:
		_stars.visible = on
