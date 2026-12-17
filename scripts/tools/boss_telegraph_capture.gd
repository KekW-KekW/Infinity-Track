extends Node
## Boss effect-telegraph capture (dev tool, not part of gameplay). Run scenes/tools/boss_telegraph_capture.tscn with Godot's
## Movie Maker and a boss key after "--":
##   godot --path . --write-movie out.avi --fixed-fps 30 res://scenes/tools/boss_telegraph_capture.tscn -- surge
## Keys: surge, pirate, demon, frost, cindermaw, knight, mutant, snowman.
## It loads that boss's car, stands Space Nomad in the arena, wakes the boss and forces each of his moves in turn (through the
## boss's own start-attack function), filmed by its own raised 3/4 camera so the floor cracks, dust and air streaks of
## scripts/boss_effect_telegraphs.gd are in frame. Space Nomad is healed every frame so the clip never ends in YOU DIED.
## Prints "BOSSCAP" lines: each move with its movie frame, and "BOSSCAP CLIP start=<frame> end=<frame>" for trimming.
## It edits no game file and saves nothing; everything it changes lives only in this run.
##
## One move only: add "move <id>" after the boss key, e.g.  -- knight move dash
## The id is the move's own id in lower case with underscores (the names in the _run_* functions below), plus:
##   surge: feint (rapid blade hits), rage_slams (through the real rage trigger), crossbeam (he is enraged first)
##   demon: fall (floor rumble, fall and drop-in), sky_dive      mutant: skyfall_combo (he is enraged first)
##   knight: charged_sword_dash (half-HP cutscene + charged dash), dash (the normal armed Sword Dash)
## The move gets an idle lead-in (solo_lead_time) and a tail (solo_tail_time); the run prints
## "BOSSCAP <key> MOVECLIP id=<id> start=<frame> end=<frame>" for cutting it out of the movie.

const PlayerHealth := preload("res://scripts/player_health.gd")

const SCENES := {
	"surge": "res://scenes/reactor_car_1.tscn",
	"pirate": "res://scenes/island_car_1.tscn",
	"demon": "res://scenes/asylum_return_car_1.tscn",
	"frost": "res://scenes/frost_car_1.tscn",
	"cindermaw": "res://scenes/conductor_car_1.tscn",
	"knight": "res://scenes/knight_car_1.tscn",
	"mutant": "res://scenes/lost_city_car_1.tscn",
	"snowman": "res://scenes/broken_car_1.tscn",
}

# ---------------------------------------------------------------- tunables
## Most damage one hit may do to Space Nomad during a capture (he is also healed to full every frame).
@export var max_hit_damage: float = 12.0
## Seconds Space Nomad stands at the new spot before the next move is forced (the boss turns to face him).
@export var settle_time: float = 0.4
## Seconds held after a move ends before the next one.
@export var between_moves: float = 0.3
## Camera: how quickly it follows (higher = tighter) and how much it backs off / rises per metre between boss and player.
@export var cam_follow_rate: float = 2.2
@export var cam_look_rate: float = 5.0
@export var cam_sep_back: float = 0.55
@export var cam_sep_up: float = 0.16
## Seconds waited for the room-entry banner to fade before a boss with his own banner is woken.
@export var banner_wait: float = 4.2
## Seconds of tail after the last move.
@export var tail_time: float = 1.2

var key: String = "surge"
var car: Node3D
var boss: Node3D
var player: CharacterBody3D
var cam: Camera3D

var _frame0: int = 0
var _clip_start: int = -1
var _use_game_cam: bool = true
var _hold: Callable = Callable()
var _hide: Array = []
var _arena_center: Vector3 = Vector3.ZERO
var _last_dir: Vector3 = Vector3(0.0, 0.0, 1.0)
var _spot_fix: Callable = Callable()
var _cam_az: Vector3 = Vector3(0.6, 0.0, 0.8)
var _cam_dist: float = 7.0
var _cam_h: float = 4.0
var _cam_fov: float = 60.0
var _cam_look_h: float = 1.4
var _cam_weight: float = 0.5 ## 0 = looks at the boss, 1 = at Space Nomad
## Auto side: before each move the camera picks the clearest spot round behind Space Nomad (_cam_angle degrees off his back).
var _cam_auto: bool = false
var _cam_angle: float = 50.0
## The camera stays inside this floor rectangle (x, z) when it has a size: keeps it in front of pillars, braces and gantries.
var _cam_keep: Rect2 = Rect2()
var _cam_pos: Vector3
var _cam_look: Vector3
var _cam_set: bool = false
var _prev_filter: Callable = Callable()
var _shown: PackedStringArray = PackedStringArray()
var _problems: PackedStringArray = PackedStringArray()

# Ground / smoothness check (extra arguments after the boss key): "diag" prints per-move BOSSDIAG lines from
# scripts/boss_ground_guard.gd, "low" films from floor level so feet, knees and fists against the floor are easy to see.
@export var low_cam_dist: float = 5.2
@export var low_cam_height: float = 0.55
@export var low_cam_look_height: float = 0.75
var _diag_on: bool = false
var _low_cam: bool = false
var _dg: Dictionary = {}
var _dg_prev: PackedVector3Array = PackedVector3Array()
var _dg_prev_yaw: float = 0.0
var _dg_prev_pos: Vector3 = Vector3.ZERO
var _dg_intro: bool = false
var _trace: bool = false

# One-move mode ("move <id>" after the boss key).
## Seconds after Space Nomad is put on his spot before the clip starts (the boss turns to him, the camera has cut over).
@export var solo_settle_time: float = 1.0
## Seconds of idle before the move is forced, so the wind-up is seen from its first frame.
@export var solo_lead_time: float = 1.0
## Seconds held after the move's recovery ends.
@export var solo_tail_time: float = 0.8
## Undead Demon's Winged Lunge is filmed from behind him: degrees the camera sits off the line straight behind his back.
@export var solo_lunge_cam_angle: float = 35.0
var _solo: bool = false
var _only: String = ""
var _solo_start: int = -1
var _solo_end: int = -1

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and SCENES.has(args[0]):
		key = args[0]
	_diag_on = args.has("diag")
	_low_cam = args.has("low")
	_trace = args.has("trace")
	var mi := args.find("move")
	if mi >= 0 and mi + 1 < args.size():
		_solo = true
		_only = String(args[mi + 1]).to_lower()
	if _diag_on:
		get_tree().process_frame.connect(_diag_tick)
	_frame0 = Engine.get_process_frames()
	var rm := get_node_or_null("/root/RunManager")
	if rm != null and rm.get("skip_cutscenes") != null:
		rm.set("skip_cutscenes", true)
	car = (load(SCENES[key]) as PackedScene).instantiate() as Node3D
	if key == "pirate":
		car.set("intro_cutscene_enabled", false) # the galleon arrival is not part of this clip
	add_child(car)
	_name_banner()
	cam = Camera3D.new()
	cam.name = "BossCaptureCam"
	cam.far = 900.0
	add_child(cam)
	_prev_filter = PlayerHealth.damage_filter
	PlayerHealth.damage_filter = _cap_damage
	_run.call_deferred()

## The room-entry banner goes by the running scene's file name: give it this car's own name and element.
func _name_banner() -> void:
	var el := get_node_or_null("/root/Elements")
	if el == null:
		return
	var car_key: String = String(SCENES[key]).get_file().get_basename()
	var mine := scene_file_path.get_file().get_basename()
	if get_tree().current_scene != null and get_tree().current_scene != self:
		mine = get_tree().current_scene.scene_file_path.get_file().get_basename()
	var names = el.get("car_names")
	if names is Dictionary and names.has(car_key):
		names[mine] = names[car_key]
	var elements = el.get("car_elements")
	if elements is Dictionary and elements.has(car_key):
		elements[mine] = elements[car_key]

func _exit_tree() -> void:
	PlayerHealth.damage_filter = _prev_filter

func _cap_damage(amount: float) -> float:
	if _prev_filter.is_valid():
		amount = float(_prev_filter.call(amount))
	return minf(amount, max_hit_damage)

# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	PlayerHealth.heal(9999.0)
	if _hold.is_valid() and boss != null and is_instance_valid(boss):
		_hold.call()
	for c in _hide:
		if c != null and is_instance_valid(c):
			(c as CanvasItem).visible = false
	_update_cam(delta)

func _update_cam(delta: float) -> void:
	if _use_game_cam or boss == null or not is_instance_valid(boss) or player == null:
		return
	var b := boss.global_position
	var p := player.global_position
	b.y = clampf(b.y, p.y - 3.0, p.y + 5.0) # a boss in the sky does not drag the shot off the floor
	var mid := b.lerp(p, _cam_weight)
	var sep := Vector2(p.x - b.x, p.z - b.z).length()
	var want := _keep_in(mid + _cam_az.normalized() * (_cam_dist + sep * cam_sep_back) + Vector3.UP * (_cam_h + sep * cam_sep_up))
	want = _clear_of_walls(mid + Vector3.UP * 1.7, want)
	var look := mid + Vector3.UP * _cam_look_h
	if _low_cam: # floor-level check shot: close on the boss's feet
		mid = b.lerp(p, 0.12)
		want = _clear_of_walls(mid + Vector3.UP * 1.0, mid + _cam_az.normalized() * low_cam_dist + Vector3.UP * low_cam_height)
		look = mid + Vector3.UP * low_cam_look_height
	if not _cam_set:
		_cam_set = true
		_cam_pos = want
		_cam_look = look
	else:
		_cam_pos = _cam_pos.lerp(want, 1.0 - exp(-cam_follow_rate * delta))
		_cam_look = _cam_look.lerp(look, 1.0 - exp(-cam_look_rate * delta))
	cam.fov = _cam_fov
	cam.look_at_from_position(_cam_pos, _cam_look, Vector3.UP)
	if not cam.current:
		cam.make_current()

func _keep_in(c: Vector3) -> Vector3:
	if _cam_keep.size.x <= 0.0 or _cam_keep.size.y <= 0.0:
		return c
	return Vector3(clampf(c.x, _cam_keep.position.x, _cam_keep.end.x), c.y, clampf(c.z, _cam_keep.position.y, _cam_keep.end.y))

## First wall, pillar or ceiling between two points (the boss and Space Nomad do not count). Empty = clear.
func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var space := cam.get_world_3d().direct_space_state
	if space == null:
		return {}
	var skip: Array[RID] = [player.get_rid()]
	for i in 6:
		var q := PhysicsRayQueryParameters3D.create(from, to)
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return {}
		var col := hit.get("collider") as Node
		if col != null and (col == boss or boss.is_ancestor_of(col)) and col is CollisionObject3D:
			skip.append((col as CollisionObject3D).get_rid())
			continue
		return hit
	return {}

## Pulls the camera in front of any wall or ceiling between it and what it films.
func _clear_of_walls(from: Vector3, to: Vector3) -> Vector3:
	var hit := _ray(from, to)
	if hit.is_empty():
		return to
	var d := (hit.position as Vector3) - from
	return from + d * maxf(1.0 - 0.6 / maxf(d.length(), 0.6), 0.25)

## How much of the shot a camera on bearing `az` would lose to walls and pillars (0 = clear view of both and the floor between).
func _score_az(az: Vector3, mid: Vector3, sep: float, b: Vector3, p: Vector3) -> float:
	var c := _keep_in(mid + az * (_cam_dist + sep * cam_sep_back) + Vector3.UP * (_cam_h + sep * cam_sep_up))
	var score := 0.0
	if not _ray(mid + Vector3.UP * 1.7, c).is_empty():
		score += 3.0
	var right := az.cross(Vector3.UP).normalized()
	for t: Vector3 in [b + Vector3.UP * 1.2, b + Vector3.UP * 2.6, p + Vector3.UP * 1.0, mid + Vector3.UP * 0.3,
			mid + right * 3.0 + Vector3.UP * 1.2, mid - right * 3.0 + Vector3.UP * 1.2]:
		if not _ray(c, t).is_empty():
			score += 1.0
	return score

func _pick_az() -> void:
	if not _cam_auto or boss == null or not is_instance_valid(boss) or player == null:
		return
	var b := boss.global_position
	var p := player.global_position
	var dir := p - b
	dir.y = 0.0
	if dir.length() < 0.5:
		return
	var sep := dir.length()
	dir = dir.normalized()
	var mid := b.lerp(p, _cam_weight)
	var best := _cam_az.normalized()
	var best_score := 1.0e9
	for a: float in [_cam_angle, -_cam_angle, 25.0, -25.0, 80.0, -80.0, 110.0, -110.0, 140.0, -140.0]:
		var az := dir.rotated(Vector3.UP, deg_to_rad(a))
		var s := _score_az(az, mid, sep, b, p) + absf(absf(a) - _cam_angle) * 0.012
		if s < best_score:
			best_score = s
			best = az
	if _cam_set:
		# Stay put when the current bearing is nearly as good: no needless swings between moves.
		var cur := _cam_az.normalized()
		var off := absf(rad_to_deg(cur.signed_angle_to(dir, Vector3.UP)))
		var keep := _score_az(cur, mid, sep, b, p) + absf(off - _cam_angle) * 0.012
		if keep <= best_score + 0.7:
			return
		if cur.dot(best) < 0.97:
			_cam_set = false # a new side: cut to it, a sweep would pass behind the pillars in between
	_cam_az = best
# ---------------------------------------------------------------- helpers

func _frame() -> int:
	return Engine.get_process_frames() - _frame0

func _say(text: String) -> void:
	if _diag_on and (text.begins_with("MOVE ") or text == "CLIP BEGIN"):
		_diag_mark(text.trim_prefix("MOVE "))
	print("BOSSCAP %s f=%d t=%.2f %s" % [key, _frame(), _frame() / 30.0, text])

func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()

func _state() -> int:
	return int(boss.get("state")) if boss != null and is_instance_valid(boss) else -1

## Waits until the boss is in `want` (his between-moves state). False when `limit` seconds pass first.
func _wait_state(want: int, limit: float) -> bool:
	var t := 0.0
	while _state() != want and t < limit:
		await get_tree().process_frame
		t += get_process_delta_time()
	return _state() == want

func _wait_not_state(leave: int, limit: float) -> void:
	var t := 0.0
	while _state() == leave and t < limit:
		await get_tree().process_frame
		t += get_process_delta_time()

func _place(p: Vector3) -> void:
	if player == null:
		return
	player.global_position = p
	player.velocity = Vector3.ZERO

## Stands Space Nomad `dist` metres from the boss, on the side of the arena's middle.
func _stand(dist: float) -> void:
	var b := boss.global_position
	var to_c := _arena_center - b
	to_c.y = 0.0
	if to_c.length() > 2.5:
		_last_dir = to_c.normalized()
	var p := b + _last_dir * dist
	p.y = b.y + 0.12
	if _spot_fix.is_valid():
		p = _spot_fix.call(p)
	_place(p)
	_pick_az()

## Forces one move and waits for it to end. `where` is a distance from the boss (float) or a world position (Vector3).
func _move(label: String, where: Variant, idle: int, force: Callable, limit: float = 14.0) -> void:
	if not _wants(_id_of(label)):
		return
	if boss == null or not is_instance_valid(boss) or not bool(boss.get("alive")):
		_problems.append("%s: boss gone" % label)
		return
	if not await _wait_state(idle, 10.0):
		_problems.append("%s: boss never idle (state %d)" % [label, _state()])
		_say("PROBLEM not idle before %s (state %d)" % [label, _state()])
	if where is Callable:
		where = (where as Callable).call()
	if where is Vector3:
		_place(where)
		_pick_az()
	else:
		_stand(float(where))
	if _solo:
		await _solo_open()
	else:
		await _wait(settle_time)
	_say("MOVE %s" % label)
	force.call()
	await get_tree().process_frame
	await get_tree().process_frame
	if _state() == idle:
		_problems.append("%s: did not start" % label)
		_say("PROBLEM %s did not start" % label)
		return
	if not await _wait_state(idle, limit):
		_problems.append("%s: not finished after %.0f s (state %d)" % [label, limit, _state()])
		_say("PROBLEM %s still running (state %d)" % [label, _state()])
	_shown.append(label)
	if _solo:
		await _solo_close()
	else:
		await _wait(between_moves)

func _id_of(label: String) -> String:
	return label.to_lower().replace(" ", "_").replace("-", "_")

## True when this move is to be played: every move in a full run, only the asked one in one-move mode.
func _wants(id: String) -> bool:
	return not _solo or _only == id

## One-move mode: cuts the camera to its spot, lets the boss turn to Space Nomad, marks the clip start, then the idle lead-in.
func _solo_open() -> void:
	_cam_set = false
	await _wait(solo_settle_time)
	_solo_start = _frame()
	_say("SOLO START %s" % _only)
	await _wait(solo_lead_time)

func _solo_close() -> void:
	await _wait(solo_tail_time)
	_solo_end = _frame()
	_say("SOLO END %s" % _only)

## Enemies that are not the boss are put away (hidden, frozen, far below) so the clip is only him.
func _park(list: Variant) -> void:
	if not (list is Array):
		return
	for e in list:
		if e == null or not is_instance_valid(e) or e == boss or not (e is Node):
			continue
		(e as Node).process_mode = Node.PROCESS_MODE_DISABLED
		if e is Node3D:
			(e as Node3D).visible = false
			(e as Node3D).position.y -= 400.0

func _hide_helpers() -> void:
	for n: String in ["prompt_label", "counter_label", "hit_label"]:
		var c = car.get(n)
		if c is CanvasItem:
			_hide.append(c)

func _begin_clip() -> void:
	_clip_start = _frame()
	_say("CLIP BEGIN")

func _finish() -> void:
	if _solo:
		print("BOSSCAP %s PROBLEMS %s" % [key, "none" if _problems.is_empty() else " | ".join(_problems)])
		if _solo_start >= 0 and _solo_end > _solo_start:
			print("BOSSCAP %s MOVECLIP id=%s start=%d end=%d" % [key, _only, _solo_start, _solo_end])
			get_tree().quit()
		else:
			print("BOSSCAP %s MOVECLIP id=%s FAILED" % [key, _only])
			get_tree().quit(1)
		return
	await _wait(tail_time)
	if _clip_start < 0:
		_clip_start = 0
	if _diag_on:
		_diag_mark("end")
	print("BOSSCAP %s SHOWN %s" % [key, ", ".join(_shown)])
	print("BOSSCAP %s PROBLEMS %s" % [key, "none" if _problems.is_empty() else " | ".join(_problems)])
	print("BOSSCAP %s CLIP start=%d end=%d" % [key, _clip_start, _frame()])
	get_tree().quit()

func _fail(why: String) -> void:
	print("BOSSCAP %s FAILED %s" % [key, why])
	get_tree().quit(1)

func _rect_center(r: Variant, y: float) -> Vector3:
	var rc := r as Rect2
	return Vector3(rc.get_center().x, y, rc.get_center().y)

# ---------------------------------------------------------------- runs

func _run() -> void:
	await _wait(0.6)
	player = car.get("player") as CharacterBody3D
	if player == null:
		player = car.get_node_or_null("Player") as CharacterBody3D
	if player == null:
		_fail("no player in %s" % SCENES[key])
		return
	_hide_helpers()
	match key:
		"surge": await _run_surge()
		"pirate": await _run_pirate()
		"demon": await _run_demon()
		"frost": await _run_frost()
		"cindermaw": await _run_cindermaw()
		"knight": await _run_knight()
		"mutant": await _run_mutant()
		"snowman": await _run_snowman()
	await _finish()

# Red Spaceman / Surge (reactor_boss.gd): State.PACE = 1, _start_move(name).
func _run_surge() -> void:
	boss = car.get("boss") as Node3D
	_arena_center = Vector3(0.0, 0.0, -4.0)
	_cam_az = Vector3(0.5, 0.0, 0.87)
	_cam_dist = 6.0
	_cam_h = 3.4
	_cam_fov = 64.0
	_hold = func() -> void:
		if _state() == 1:
			boss.set("_pace_time", 1.0e9)
	_place(Vector3(0.0, 0.1, -10.0))
	_use_game_cam = false
	await _wait_state(1, 8.0)
	await _wait(banner_wait - 2.6) # the room-entry banner has faded
	_begin_clip()
	var rage_hit := func() -> void:
		boss.call("take_hit", float(boss.get("hp")) - float(boss.get("max_hp")) * float(boss.get("rage_hp_threshold")) + 1.0)
	if _solo and _only == "crossbeam":
		# Twin Cross-Beam is a rage move: he is enraged first (his rage chain plays out before the clip, its burn marks fade).
		_stand(6.0)
		rage_hit.call()
		await _wait(0.2)
		await _wait_state(1, 20.0)
		var t := 0.0
		while boss.get("_patches") is Array and not (boss.get("_patches") as Array).is_empty() and t < 15.0:
			await get_tree().process_frame
			t += get_process_delta_time()
		await _wait(1.5)
	for m: Array in [["SLAM", 4.5], ["LASER_HEAVY", 11.0], ["RUSH", 10.0], ["METEOR", 8.0], ["SAW", 9.0], ["SLAG", 8.0],
			["VACUUM", 7.0], ["CROSSBEAM", 5.5], ["LASER_QUICK", 9.0], ["RAGE_SLAMS", 6.0]]:
		var mv: String = m[0]
		if _solo and mv == "RAGE_SLAMS":
			await _move(mv, m[1], 1, rage_hit, 20.0) # the real trigger: health under the rage line
		else:
			await _move(mv, m[1], 1, func() -> void: boss.call("_start_move", mv))
	if _solo: # Thruster Feint answers rapid blade hits: the same hits are dealt here (1 damage each)
		var blade_hits := func() -> void:
			for i in int(boss.get("feint_hits")):
				boss.call("take_hit", 1.0)
		await _move("FEINT", 3.2, 1, blade_hits)

# Cyborg Pirate Captain (pirate_boss.gd): State.PACE = 2, TELEGRAPH = 3. He has no start-attack function: the pick is
# written inside _update_pace, so this sets the same fields that block sets and calls his own telegraph functions.
func _run_pirate() -> void:
	_park(car.get("enemies"))
	await _wait(banner_wait) # room-entry banner first, then his own "BOARDS" banner
	car.call("_spawn_pirate_boss")
	boss = car.get("boss") as Node3D
	if boss == null:
		_problems.append("pirate boss did not spawn")
		return
	var arena: Dictionary = car.call("_arena")
	_arena_center = arena["center"]
	_cam_auto = true
	_cam_az = Vector3(0.75, 0.0, 0.66)
	_cam_dist = 7.5
	_cam_h = 4.4
	_hold = func() -> void:
		if _state() == 2:
			boss.set("_pace_time", 1.0e9)
	_place(_arena_center + Vector3(0.0, 1.2, 7.0))
	_pick_az()
	_use_game_cam = false
	await _wait(0.5)
	_begin_clip()
	await _wait_state(2, 12.0)
	var names := ["FLURRY", "BROADSIDE", "HARPOON", "SLAM", "CANISTER"]
	for m: Array in [[3, 8.0], [1, 12.0], [0, 3.4], [2, 10.0], [4, 9.0]]:
		var atk: int = m[0]
		await _move(names[atk], m[1], 2, func() -> void: _pirate_force(atk))

func _pirate_force(atk: int) -> void:
	var to_p: Vector3 = boss.call("_flat_to_player")
	boss.set("_atk", atk)
	boss.set("_last_atk", atk)
	boss.set("state", 3)
	boss.set("_t", 0.0)
	boss.set("_hit_done", false)
	boss.set("_fired", false)
	boss.set("_traveled", 0.0)
	boss.set("_phase", 0)
	boss.set("_lock_dir", to_p.normalized() if to_p.length() > 0.01 else boss.call("_forward"))
	var lt := player.global_position
	lt.y = boss.global_position.y
	boss.set("_lock_target", lt)
	boss.call("_make_tele")
	boss.call("_telegraph_attack")
	boss.emit_signal("attack_started", boss.call("_attack_name"))

# Undead Demon (asylum_demon_event.gd + asylum_demon_boss.gd): Phase.FIGHT = 4; State.CHASE = 4, SKY_LAUNCH = 12.
func _run_demon() -> void:
	var ev = car.get("demon_event")
	var hall := car.get("hall") as Node3D
	if ev == null or hall == null:
		_problems.append("no demon event in the car")
		return
	boss = ev.get("boss") as Node3D
	_hold = func() -> void:
		boss.set("_pause", 5.0)
	# The floor gives way under him: filmed through the game's own camera (it pulls back for the fall).
	_begin_clip()
	var fall_solo := _solo and _only == "fall"
	var trig = ev.get("trigger_distance")
	if fall_solo: # held off until the room-entry banner has gone and the lead-in has run
		ev.set("trigger_distance", 1.0e6)
	_place(hall.to_global(Vector3(0.4, 0.25, 0.5)))
	if fall_solo:
		await _wait(banner_wait)
		await _solo_open()
		ev.set("trigger_distance", trig)
		_say("MOVE FALL")
	var t := 0.0
	while int(ev.get("phase")) < 4 and t < 20.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	_say("demon drops (phase %d after %.1f s)" % [int(ev.get("phase")), t])
	_arena_center = _rect_center(boss.get("bounds"), float(boss.get("floor_y")))
	_cam_az = Vector3(0.35, 0.0, 0.94)
	_cam_dist = 6.0
	_cam_h = 3.4
	_cam_look_h = 1.8
	_use_game_cam = false
	var landed := await _wait_state(4, 14.0)
	if fall_solo:
		if landed:
			await _solo_close()
		else:
			_problems.append("FALL: demon never reached the fight (state %d)" % _state())
		return
	var k: float = boss.call("_k")
	for m: Array in [["GREATAXE CLEAVE", 4.2], ["DEMON SWEEP", 3.2], ["WINGED LUNGE", 9.5], ["DEMON ROAR", 3.4]]:
		var mv: String = m[0]
		if _solo and _only == "winged_lunge" and mv == "WINGED LUNGE":
			# Filmed from behind his shoulder: from the front he lands on top of the camera and his wings fill the shot.
			await _wait_state(4, 10.0)
			_stand(float(m[1]) * k)
			_cam_az = (-_last_dir).rotated(Vector3.UP, deg_to_rad(solo_lunge_cam_angle))
		await _move(mv, float(m[1]) * k, 4, func() -> void: boss.call("_start_attack", mv))
	if not _wants("sky_dive"):
		return
	# Just under half health: the sky dive (updrafts, falling debris, air pressure, then the slam).
	await _wait_state(4, 8.0)
	_stand(6.0 * k)
	if _solo:
		await _solo_open()
	else:
		await _wait(0.3)
	_say("MOVE SKY DIVE")
	_cam_weight = 0.75
	_cam_dist = 8.0
	boss.call("take_hit", float(boss.get("hp")) - float(boss.get("max_hp")) * 0.48)
	t = 0.0
	while _state() < 12 and t < 6.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	if _state() < 12:
		_problems.append("SKY DIVE did not start")
	else:
		if not await _wait_state(4, 30.0):
			_problems.append("SKY DIVE not finished (state %d)" % _state())
		_shown.append("SKY DIVE")
		if _solo:
			await _solo_close()

# Lord of Snow (frost_boss.gd): State.PACE = 5, _begin_attack(Atk). Atk { CLEAVE, SWEEP, SLAM, SPIKES, PILLARS, NOVA, LUNGE }.
func _run_frost() -> void:
	boss = car.get("boss") as Node3D
	_park(car.get("_pack"))
	boss.set("pace_time_min", 99.0)
	boss.set("pace_time_max", 99.0)
	_hold = func() -> void:
		if _state() == 5:
			boss.set("_pace_time", 1.0e9)
	var room = car.get("room")
	var foot: Vector3 = room.get("descend_to")
	_arena_center = _rect_center(boss.get("bounds"), foot.y)
	_cam_auto = true
	_cam_az = Vector3(0.62, 0.0, 0.78)
	_cam_dist = 6.5
	_cam_h = 3.8
	cam_sep_back = 0.22 # the hall's gantries stand close behind: stay inside them
	_cam_keep = (boss.get("bounds") as Rect2).grow(0.6) # and inside the pillar rows
	_cam_fov = 68.0
	_place(foot + (_arena_center - foot).normalized() * 8.0 + Vector3(0.0, 0.1, 0.0))
	_pick_az()
	car.call("_wake_boss")
	_use_game_cam = false
	# Clip starts as he reaches the foot of the dais and roars.
	await _wait_state(4, 25.0)
	_begin_clip()
	await _wait_state(5, 10.0)
	var names := ["CLEAVE", "SWEEP", "SLAM", "SPIKES", "PILLARS", "NOVA", "LUNGE"]
	for m: Array in [[2, 8.0], [5, 3.4], [0, 3.6], [1, 3.4], [3, 9.0], [4, 8.0], [6, 8.0]]:
		var atk: int = m[0]
		await _move(names[atk], m[1], 5, func() -> void: boss.call("_begin_attack", atk))

# Cindermaw, Engine 13 (conductor_boss.gd): State.PACE = 2, _begin_attack(Atk, chained). Atk { CLAW, BREATH, STOMP, CHARGE, LEGSHOT }.
func _run_cindermaw() -> void:
	boss = car.get("boss") as Node3D
	boss.set("pace_time_min", 99.0)
	boss.set("pace_time_max", 99.0)
	_hold = func() -> void:
		if _state() == 2:
			boss.set("_pace_time", 1.0e9)
	_arena_center = Vector3(0.0, 0.0, 0.0)
	_cam_auto = true
	_cam_angle = 42.0
	_cam_az = Vector3(0.7, 0.0, 0.72)
	_cam_dist = 8.5
	_cam_h = 3.0
	cam_sep_up = 0.07
	_cam_fov = 68.0
	_cam_look_h = 2.4
	_cam_keep = Rect2(-7.6, -26.0, 15.2, 38.0) # inside the shed's wall braces
	_place(Vector3(0.0, 0.05, 2.0)) # inside his wake distance
	_pick_az()
	_use_game_cam = false
	await _wait(1.2)
	_begin_clip()
	await _wait_state(2, 10.0)
	await _move("FURNACE BREATH", 11.5, 2, func() -> void: boss.call("_begin_attack", 1, false))
	await _move("RAIL CHARGE", 13.0, 2, func() -> void: boss.call("_begin_attack", 3, false), 16.0)
	await _move("CLAW SLAM", 9.0, 2, func() -> void: boss.call("_begin_attack", 0, false))
	var beside := func() -> Vector3: # beside his legs, worked out once he is back to pacing
		var rig := boss.get_node_or_null("Rig") as Node3D
		var side := (rig if rig != null else boss).global_transform.basis.x.normalized()
		return boss.global_position + side * 6.4 + boss.global_transform.basis.z.normalized() * 1.0 + Vector3(0.0, 0.05, 0.0)
	await _move("LEG STOMP", beside, 2, func() -> void: boss.call("_begin_attack", 2, false))
	await _move("LEG SHOT", 13.5, 2, func() -> void: boss.call("_begin_attack", 4, false), 24.0)

# Black Knight (knight_boss.gd): State.PACE = 5, CUTSCENE = 11, _begin_attack(Atk).
# Atk { CLEAVE, SWEEP, LUNGE, DASH, HOOK, KNEE, BACKFIST, POUND, TACKLE }.
func _run_knight() -> void:
	boss = car.get("boss") as Node3D
	var hall = car.get("hall")
	var s: float = car.get("knight_arena_scale")
	boss.set("pace_time_min", 99.0)
	boss.set("pace_time_max", 99.0)
	_hold = func() -> void:
		if _state() == 5:
			boss.set("_pace_time", 1.0e9)
	var foot: Vector3 = hall.descend_to
	_arena_center = _rect_center(boss.get("bounds"), foot.y)
	_cam_az = Vector3(0.6, 0.0, 0.8)
	_cam_dist = 6.5
	_cam_h = 3.8
	_place(Vector3(0.5, 0.05, -6.5) * s) # inside his wake distance
	_use_game_cam = false
	# Clip starts on his roar at the foot of the dais (the rise and the sword toss come before it).
	await _wait_state(4, 30.0)
	_begin_clip()
	await _wait_state(5, 10.0)
	var names := ["CLEAVE", "SWEEP", "LUNGE", "DASH", "HOOK", "KNEE", "BACKFIST", "POUND", "TACKLE"]
	for m: Array in [[7, 4.2], [4, 3.0], [6, 3.0], [5, 5.5], [8, 9.0]]:
		var atk: int = m[0]
		await _move(names[atk], m[1], 5, func() -> void: boss.call("_begin_attack", atk))
	# Under half health: the sword-summon cutscene (the car's own cutscene camera), then the charged Sword Dash.
	var cut_solo := _solo and _only == "charged_sword_dash"
	if _solo and not cut_solo and not (_only in ["cleave", "sweep", "lunge", "dash"]):
		return # a fist move was asked for: the sword half is not needed
	await _wait_state(5, 8.0)
	_stand(10.0)
	if cut_solo:
		await _solo_open()
	else:
		await _wait(0.4)
	_say("MOVE HALF-HP CUTSCENE")
	boss.call("take_hit", float(boss.get("hp")) - float(boss.get("max_hp")) * 0.48)
	await get_tree().process_frame
	if _state() != 11:
		_problems.append("half-HP cutscene did not start (state %d)" % _state())
	else:
		_use_game_cam = true
		await _wait_not_state(11, 30.0)
		_shown.append("HALF-HP CUTSCENE")
		_cam_set = false
		_use_game_cam = false
		_say("MOVE CHARGED SWORD DASH (charge %.1f s)" % float(boss.get("knight_phase2_sword_dash_charge_time")))
		if await _wait_state(5, 14.0):
			_shown.append("CHARGED SWORD DASH")
		else:
			_problems.append("charged Sword Dash not finished (state %d)" % _state())
		if cut_solo:
			await _solo_close()
		else:
			await _wait(between_moves)
	var armed: Array = [[0, 4.2], [1, 4.0], [2, 9.0]]
	if _solo:
		armed.append([3, 9.0]) # the normal Sword Dash (the opening one above is the charged one)
	for m: Array in armed:
		var atk2: int = m[0]
		await _move(names[atk2], m[1], 5, func() -> void: boss.call("_begin_attack", atk2))

# The Mutant (mutant_boss.gd): State.CHASE = 2, _start_attack(name), _start_grab().
func _run_mutant() -> void:
	boss = car.get("boss") as Node3D
	_park(car.get("enemies"))
	_park(car.get("_pack"))
	var nav = boss.get("nav")
	var k: float = boss.call("_k")
	_hold = func() -> void:
		boss.set("_cool", 5.0)
		boss.set("_grab_cool", 5.0)
	var start: Vector3 = car.get("player_start")
	var toward := start - boss.global_position
	toward.y = 0.0
	_arena_center = boss.global_position + toward.normalized() * 7.0
	if nav != null:
		_spot_fix = func(p: Vector3) -> Vector3:
			var q: Vector3 = nav.nearest_free(p)
			return Vector3(q.x, p.y, q.z)
	_cam_az = Vector3(0.66, 0.0, 0.75)
	_cam_dist = 6.5
	_cam_h = 4.2
	_place(_arena_center + Vector3(0.0, 0.2, 0.0))
	_use_game_cam = false
	await _wait(banner_wait)
	_begin_clip()
	boss.call("wake")
	await _wait_state(2, 10.0)
	for m: Array in [["PUNCH", 1.5], ["STOMP", 1.9], ["SWIPE", 1.5], ["COMBO", 1.5], ["SKYFALL", 4.2]]:
		var mv: String = m[0]
		await _move(mv, float(m[1]) * k, 2, func() -> void: boss.call("_start_attack", mv))
	await _move("GRAB SLAM", float(boss.get("grab_range")) * 0.6, 2, func() -> void: boss.call("_start_grab"), 20.0)
	if _solo and _only == "skyfall_combo":
		# His enraged leap: health goes under the half line first and his rage flex plays out before the clip.
		_stand(4.2 * k)
		boss.call("take_hit", float(boss.get("hp")) - float(boss.get("max_hp")) * float(boss.get("half_hp_threshold")) + 1.0)
		var t := 0.0
		while not bool(boss.get("enraged")) and t < 8.0:
			await get_tree().process_frame
			t += get_process_delta_time()
		if not bool(boss.get("enraged")):
			_problems.append("SKYFALL COMBO: he did not enrage")
		await _wait(0.2)
		await _wait_state(2, 10.0)
		await _wait(1.0)
		await _move("SKYFALL COMBO", 4.2 * k, 2, func() -> void: boss.call("_start_attack", "SKYFALL COMBO"))

# Abominable Snowman (abominable_snowman_boss.gd): State.ROAR = 3, CHASE = 4, _start_attack(name).
func _run_snowman() -> void:
	boss = car.get("boss") as Node3D
	_park(car.get("enemies"))
	_park(car.get("_pack"))
	_hold = func() -> void:
		boss.set("_pause", 5.0)
	_cam_az = Vector3(0.55, 0.0, 0.83)
	_cam_dist = 6.5
	_cam_h = 3.8
	await _wait(banner_wait)
	car.call("summon_abominable_snowman")
	var land: Vector3 = boss.get("landing_spot")
	_arena_center = _rect_center(boss.get("bounds"), 0.0)
	_arena_center.z = land.z
	_arena_center.x = 0.0
	_place(Vector3(-2.0, 0.1, land.z + (9.0 if player.global_position.z > land.z else -9.0)))
	_use_game_cam = false
	# Clip starts as he leaps in through the breach.
	await _wait_state(2, 12.0)
	_begin_clip()
	await _wait_state(4, 14.0)
	for m: Array in [["FROST SLAM", 3.6], ["HOWLING CHARGE", 10.0], ["CLAW SWIPE", 2.8], ["ICE BOULDERS", 9.0]]:
		var mv: String = m[0]
		await _move(mv, m[1], 4, func() -> void: boss.call("_start_attack", mv))

# ---------------------------------------------------------------- ground / smoothness check

func _diag_mark(label: String) -> void:
	if not _dg.is_empty():
		var d := _dg
		print("BOSSDIAG %s [%s] f=%d-%d  sink raw=%.3f @f%d (%s)  left after guard=%.3f @f%d (%s)  lift=%.3f  feet off floor while lifted=%.3f @f%d (lowest: %s)  true floor gap min=%.3f @f%d (%s)  pop=%.3f @f%d  yaw step=%.1f @f%d  pos step=%.2f @f%d" % [
			key, d.label, d.f0, _frame(), d.pen, d.pen_f, d.pen_b, d.res, d.res_f, d.res_b, d.lift, d.flt, d.flt_f, d.flt_b,
			d.gap, d.gap_f, d.gap_b, d.pop, d.pop_f, d.yaw, d.yaw_f, d.step, d.step_f])
	_dg = {"label": label, "f0": _frame(), "pen": 0.0, "pen_f": 0, "pen_b": "-", "res": 0.0, "res_f": 0, "res_b": "-", "lift": 0.0,
		"flt": 0.0, "flt_f": 0, "flt_b": "-", "gap": 99.0, "gap_f": 0, "gap_b": "-", "pop": 0.0, "pop_f": 0, "yaw": 0.0, "yaw_f": 0,
		"step": 0.0, "step_f": 0}

## Runs at the start of every frame: reads the pose the last frame ended with (after the guard's lift).
func _diag_tick() -> void:
	if boss == null or not is_instance_valid(boss) or _dg.is_empty():
		return
	var g = boss.get("_ground_guard")
	if g == null:
		return
	var skel := g.get("_skel") as Skeleton3D
	if not _dg_intro:
		_dg_intro = true
		var fl := _ray(boss.global_position + Vector3.UP * 0.6, boss.global_position - Vector3.UP * 8.0)
		print("BOSSDIAG %s GUARD skeleton=%s bones=%d rest_min=%.3f rest_h=%.3f boss_scale=%.2f boss_y=%.3f floor_y=%s skel_path=%s" % [
			key, skel != null, skel.get_bone_count() if skel != null else 0, float(g.get("_rest_min")), float(g.get("_rest_h")),
			boss.global_basis.y.length(), boss.global_position.y, str(fl.position.y) if not fl.is_empty() else "none",
			str(boss.get_path_to(skel)) if skel != null else "-"])
		_dg_prev_yaw = boss.global_rotation.y
		_dg_prev_pos = boss.global_position
		_diag_root_motion(skel)
	# yaw / position steps of the boss body itself
	var yaw := boss.global_rotation.y
	var dy := absf(rad_to_deg(wrapf(yaw - _dg_prev_yaw, -PI, PI)))
	var dp := (boss.global_position - _dg_prev_pos).length()
	_dg_prev_yaw = yaw
	_dg_prev_pos = boss.global_position
	if dy > _dg.yaw:
		_dg.yaw = dy
		_dg.yaw_f = _frame()
	if dp > _dg.step:
		_dg.step = dp
		_dg.step_f = _frame()
	if skel == null or not is_instance_valid(skel) or not boss.visible:
		return
	var lift := float(g.get("_lift")) - float(g.get("_drop"))
	var rest_min := float(g.get("_rest_min"))
	var rest_h := float(g.get("_rest_h"))
	var xf := boss.global_transform.affine_inverse() * skel.global_transform
	var n := skel.get_bone_count()
	var lo := INF
	var lo_b := -1
	var foot_lo := INF
	var pts := PackedVector3Array()
	pts.resize(n)
	for i in n:
		var v := xf * skel.get_bone_global_pose(i).origin
		pts[i] = v
		if v.y < lo:
			lo = v.y
			lo_b = i
		var bn := skel.get_bone_name(i).to_lower()
		if (bn.contains("foot") or bn.contains("toe")) and v.y < foot_lo:
			foot_lo = v.y
	var lo_name := skel.get_bone_name(lo_b) if lo_b >= 0 else "-"
	if _trace: # frame, state, lift, lowest bone (no lift), its name, lowest foot/toe bone (no lift)
		print("BT %d %d %.3f %.3f %s %.3f" % [_frame(), _state(), lift, lo - lift, lo_name, foot_lo - lift])
	var raw := rest_min - (lo - lift)
	if raw > _dg.pen:
		_dg.pen = raw
		_dg.pen_f = _frame()
		_dg.pen_b = lo_name
	if rest_min - lo > _dg.res:
		_dg.res = rest_min - lo
		_dg.res_f = _frame()
		_dg.res_b = lo_name
	_dg.lift = maxf(_dg.lift, lift)
	if lift > 0.02 and foot_lo < INF and foot_lo - rest_min > _dg.flt:
		_dg.flt = foot_lo - rest_min
		_dg.flt_f = _frame()
		_dg.flt_b = lo_name
	# lowest bone against the real floor under the boss (world metres)
	var hit := _ray(boss.global_position + Vector3.UP * 0.6, boss.global_position - Vector3.UP * 8.0)
	if not hit.is_empty() and lo_b >= 0:
		var wy := (boss.global_transform * pts[lo_b]).y - (hit.position as Vector3).y
		if wy < _dg.gap:
			_dg.gap = wy
			_dg.gap_f = _frame()
			_dg.gap_b = lo_name
	# pose pop: mean bone travel in one frame, as a fraction of body height
	if _dg_prev.size() == n:
		var sum := 0.0
		for i in n:
			sum += (pts[i] - _dg_prev[i]).length()
		var pop := sum / float(n) / maxf(rest_h, 0.01)
		if pop > _dg.pop:
			_dg.pop = pop
			_dg.pop_f = _frame()
	_dg_prev = pts

## Lists clips whose root bone travels or sits away from its rest spot (root motion left in a clip drags the body off the boss).
func _diag_root_motion(skel: Skeleton3D) -> void:
	if skel == null:
		return
	for n in boss.find_children("*", "AnimationPlayer", true, false):
		var ap := n as AnimationPlayer
		for an in ap.get_animation_list():
			var a := ap.get_animation(an)
			for t in a.get_track_count():
				if a.track_get_type(t) != Animation.TYPE_POSITION_3D or a.track_get_key_count(t) == 0:
					continue
				var bone := skel.find_bone(str(a.track_get_path(t)).get_slice(":", 1))
				if bone < 0 or skel.get_bone_parent(bone) >= 0:
					continue
				var rest := skel.get_bone_rest(bone).origin
				var h := maxf(absf(rest.y), 0.05)
				var first: Vector3 = a.track_get_key_value(t, 0)
				var off := Vector2(first.x - rest.x, first.z - rest.z).length() / h
				var travel := 0.0
				var ylo := INF
				var yhi := -INF
				for k in a.track_get_key_count(t):
					var v: Vector3 = a.track_get_key_value(t, k)
					travel = maxf(travel, Vector2(v.x - first.x, v.z - first.z).length() / h)
					ylo = minf(ylo, v.y)
					yhi = maxf(yhi, v.y)
				if off > 0.15 or travel > 0.3:
					print("BOSSDIAG %s ROOTMOTION clip=%s bone=%s len=%.2f start offset=%.2f travel=%.2f (x hip height %.3f)  y %.2f..%.2f" % [
						key, an, skel.get_bone_name(bone), a.length, off, travel, h, ylo / h, yhi / h])
