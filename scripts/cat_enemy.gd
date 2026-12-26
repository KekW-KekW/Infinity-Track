extends "res://scripts/car_enemy_base.gd"
## Cat Tree Car cats (cat_car_1). One script, nine breeds from the reference picture: tuxedo, calico, Siamese, Persian, tabby,
## Maine Coon, ragdoll, British Shorthair and orange tabby. Bodies are sculpted in code by cat_model.gd (fur shader with each
## breed's coat, fur shells, slit-pupil eyes) and posed joint by joint here.
## CALM by default (they never attack first):
##   mode "perch"  - stays on its deck / basket / cushion in its rest pose (sit, loaf, sphinx, lie, curl), breathes, blinks, flicks
##                   its tail and ears, grooms now and then, and turns its head to watch Space Nomad when he is close
##   mode "bridge" - walks the rope bridge end to end at patrol_speed, pausing at each end to sit and look round
##   mode "floor"  - rests on its bed / pillow / spot, then gets up, stretches, hops down and patrols a few floor waypoints along
##                   the room's walk grid (cat_nav, so it goes round the furniture), sits or grooms at each, and goes back to bed
## The moment ANY cat takes damage it emits `provoked`; the car then calls enrage() on every cat: perched cats leap down to their
## landing spot, then all of them chase on the walk grid, wind up and pounce / claw (pounce_cooldown apart) until defeated or
## Space Nomad leaves. Defeated cats burst into chip_reward_min..max Data Chips. Body collision: enemy_body.gd (resting and
## perched cats are pinned, so a cat walking past never shoves a sleeping one off its bed).

signal provoked(cat: Node3D)

const CatModel := preload("res://scripts/cat_model.gd")

enum Breed { TUXEDO, CALICO, SIAMESE, PERSIAN, TABBY, MAINE_COON, RAGDOLL, BRITISH_SHORTHAIR, ORANGE }
enum State { REST, WAKE, HOP, WALK, PAUSE, LEAP, CHASE, WINDUP, POUNCE, RECOVER }

const POUNCE_RANGE := 2.7
const POUNCE_TIME := 0.4

var breed: int = Breed.TUXEDO
var max_hp: float = 3.0
## Sprint speed while provoked.
var move_speed: float = 7.5
var pounce_cooldown: float = 1.6
## Walking speed while calm (m/s).
var patrol_speed: float = 1.6
var mode: String = "perch"
var rest_pose: String = "sit"
## The cat's resting spot is raised furniture (bed, pillow, deck); it hops on / off it.
var on_furniture: bool = false
## Where a perched cat lands when it leaps down (world, floor).
var landing: Vector3 = Vector3.INF
var walk_path: PackedVector3Array = PackedVector3Array()
var patrol_points: Array = []
## Walk grid (ikea_nav.gd instance built over this room); null = straight lines.
var nav = null
var chip_reward_min: int = 1
var chip_reward_max: int = 3
var sleepy: bool = false
var is_provoked: bool = false

var model: CatModel
var state: int = State.REST
var home: Vector3
var home_yaw: float = 0.0
var _size: float = 1.0
var _p: Dictionary = {}
var _target: Dictionary = {}
var _rate: float = 4.0
var _gait: float = 0.0
var _gait_amt: float = 0.0
var _gallop: bool = false
var _blink_t: float = 2.0
var _blink: float = 0.0
var _groom: float = 0.0
var _groom_t: float = 8.0
var _ear_t: float = 3.0
var _ear_twitch: float = 0.0
var _rest_left: float = 20.0
var _route: Array = []
var _path: PackedVector2Array = PackedVector2Array()
var _path_i: int = 0
var _repath_t: float = 0.0
var _los_t: float = 0.0
var _direct: bool = false
var _goal: Vector3
var _going_home: bool = false
var _hop_from: Vector3
var _hop_to: Vector3
var _hop_time: float = 0.5
var _hop_yaw: float = 0.0
var _bridge_s: float = 0.0
var _bridge_dir: float = 1.0
var _bridge_len: float = 0.0
var _pounce_cd: float = 0.5
var _pdir: Vector3 = Vector3.FORWARD
var _pspeed: float = 8.0
var _pbase_y: float = 0.0
var _phit: bool = false
var _vy: float = 0.0
var _resting_on_home: bool = true
var _look: float = 0.0
var _flash_v: float = 0.0

func _ready() -> void:
	var sp := breed_spec(breed)
	_size = sp["size"]
	if body_radius <= 0.0:
		body_radius = 0.42 * _size
	if body_height <= 0.0:
		body_height = 0.95 * _size
	_hit_offset = Vector3(0.0, 0.5 * _size, 0.0)
	spark_color = Color(1.0, 0.85, 0.6)
	if max_hp < hp:
		max_hp = hp
	home = position
	home_yaw = rotation.y
	_home_on_furniture = on_furniture
	_time = randf() * 10.0
	_blink_t = randf_range(1.0, 4.0)
	_groom_t = randf_range(6.0, 16.0)
	_rest_left = randf_range(8.0, 22.0) if not sleepy else randf_range(30.0, 50.0)
	_pounce_cd = randf_range(0.2, 0.8)
	if mode == "bridge" and walk_path.size() > 1:
		for i in walk_path.size() - 1:
			_bridge_len += walk_path[i].distance_to(walk_path[i + 1])
		_bridge_s = _bridge_len * 0.5
		state = State.WALK
	super._ready()

func _on_ready_done() -> void:
	add_to_group("cat_enemy")
	_p = _pose(rest_pose if mode != "bridge" else "stand")
	_target = _p.duplicate()
	_apply_pose(0.0)

func _build_placeholder() -> void:
	var sp := breed_spec(breed)
	_rig.scale = Vector3.ONE * _size
	model = CatModel.new()
	model.build(_rig, sp)
	model.set_eyes(0.12, 0.0)

# ---------------------------------------------------------------- breeds

static func breed_spec(b: int) -> Dictionary:
	var d := {"size": 1.0, "girth": 1.0, "fluff": 1.0, "legs": 1.0, "length": 1.0, "head": 1.0, "shells": 4, "fur_len": 0.012,
		"tail_r": 0.045, "tail_fluff": 1.0, "pattern": 0, "stripe_freq": 9.0, "patch_seed": 0.0, "ruff": 0.0,
		"iris": Color(0.85, 0.75, 0.2), "nose": Color(0.85, 0.52, 0.52)}
	match b:
		Breed.TUXEDO:
			d.merge({"pattern": 3, "base_col": Color(0.035, 0.035, 0.04), "under_col": Color(0.9, 0.9, 0.88), "dark_col": Color(0.03, 0.03, 0.03),
				"white_col": Color(0.95, 0.95, 0.93), "iris": Color(0.85, 0.82, 0.25), "iris_in": Color(0.5, 0.6, 0.15), "nose": Color(0.75, 0.45, 0.45),
				"lid": Color(0.04, 0.04, 0.045)}, true)
		Breed.CALICO:
			d.merge({"size": 0.94, "pattern": 2, "base_col": Color(0.95, 0.94, 0.9), "white_col": Color(0.96, 0.95, 0.92), "alt_col": Color(0.86, 0.47, 0.14),
				"dark_col": Color(0.06, 0.055, 0.06), "under_col": Color(0.96, 0.95, 0.92), "patch_seed": 4.0, "iris": Color(0.9, 0.7, 0.2),
				"iris_in": Color(0.55, 0.6, 0.15), "lid": Color(0.9, 0.88, 0.84)}, true)
		Breed.SIAMESE:
			d.merge({"size": 0.96, "girth": 0.84, "legs": 1.12, "length": 1.06, "head_w": 0.13, "head_d": 0.17, "muzzle": 0.06, "cheek": 0.0,
				"ear": 1.3, "ear_tilt": 0.42, "tail_r": 0.034, "tail_len": 1.15, "pattern": 4, "base_col": Color(0.9, 0.84, 0.72),
				"under_col": Color(0.94, 0.9, 0.8), "dark_col": Color(0.2, 0.13, 0.1), "iris": Color(0.35, 0.6, 1.0), "iris_in": Color(0.15, 0.3, 0.75),
				"nose": Color(0.2, 0.13, 0.11), "lid": Color(0.22, 0.15, 0.12)}, true)
		Breed.PERSIAN:
			d.merge({"size": 1.0, "fluff": 1.3, "girth": 1.08, "legs": 0.86, "head_w": 0.17, "head_h": 0.15, "head_d": 0.135, "muzzle": 0.012,
				"cheek": 0.26, "flat": 0.8, "ear": 0.72, "ear_round": 0.6, "ear_tilt": 0.5, "eye": 1.2, "tail_r": 0.05, "tail_fluff": 1.7,
				"ruff": 1.05, "shells": 6, "fur_len": 0.04, "pattern": 0, "base_col": Color(0.96, 0.95, 0.92), "under_col": Color(0.97, 0.96, 0.94),
				"iris": Color(0.9, 0.62, 0.2), "iris_in": Color(0.7, 0.4, 0.1), "nose": Color(0.9, 0.6, 0.62), "lid": Color(0.93, 0.92, 0.89)}, true)
		Breed.TABBY:
			d.merge({"pattern": 1, "base_col": Color(0.56, 0.46, 0.34), "dark_col": Color(0.16, 0.12, 0.09), "under_col": Color(0.78, 0.7, 0.56),
				"stripe_freq": 9.5, "iris": Color(0.75, 0.82, 0.25), "iris_in": Color(0.45, 0.55, 0.15), "nose": Color(0.72, 0.42, 0.38),
				"lid": Color(0.4, 0.33, 0.25)}, true)
		Breed.MAINE_COON:
			d.merge({"size": 1.24, "fluff": 1.2, "girth": 1.06, "legs": 1.08, "length": 1.08, "head_w": 0.16, "head_d": 0.165, "muzzle": 0.055,
				"cheek": 0.12, "ear": 1.25, "tufts": true, "tail_r": 0.055, "tail_fluff": 1.75, "tail_len": 1.1, "ruff": 0.9, "shells": 6,
				"fur_len": 0.035, "pattern": 6, "base_col": Color(0.5, 0.38, 0.25), "dark_col": Color(0.13, 0.095, 0.07), "under_col": Color(0.78, 0.68, 0.53),
				"white_col": Color(0.93, 0.9, 0.84), "stripe_freq": 7.5, "iris": Color(0.9, 0.78, 0.25), "iris_in": Color(0.55, 0.6, 0.15),
				"nose": Color(0.6, 0.35, 0.3), "lid": Color(0.36, 0.27, 0.18)}, true)
		Breed.RAGDOLL:
			d.merge({"size": 1.12, "fluff": 1.18, "girth": 1.04, "legs": 0.95, "muzzle": 0.04, "cheek": 0.14, "tail_r": 0.05, "tail_fluff": 1.6,
				"ruff": 0.85, "shells": 6, "fur_len": 0.032, "pattern": 5, "base_col": Color(0.95, 0.92, 0.86), "under_col": Color(0.97, 0.95, 0.92),
				"dark_col": Color(0.32, 0.24, 0.2), "white_col": Color(0.98, 0.97, 0.95), "iris": Color(0.35, 0.6, 1.0), "iris_in": Color(0.15, 0.3, 0.75),
				"nose": Color(0.82, 0.55, 0.55), "lid": Color(0.36, 0.27, 0.23)}, true)
		Breed.BRITISH_SHORTHAIR:
			d.merge({"size": 1.08, "fluff": 1.08, "girth": 1.24, "legs": 0.82, "head_w": 0.185, "head_h": 0.15, "head_d": 0.15, "muzzle": 0.03,
				"cheek": 0.24, "ear": 0.78, "ear_round": 0.5, "ear_tilt": 0.48, "eye": 1.15, "tail_r": 0.055, "shells": 5, "fur_len": 0.02,
				"density": 210.0, "pattern": 0, "base_col": Color(0.45, 0.49, 0.57), "under_col": Color(0.5, 0.54, 0.62),
				"iris": Color(0.98, 0.6, 0.1), "iris_in": Color(0.85, 0.4, 0.05), "nose": Color(0.35, 0.38, 0.45), "lid": Color(0.43, 0.47, 0.55)}, true)
		Breed.ORANGE:
			d.merge({"size": 1.05, "girth": 1.08, "pattern": 7, "base_col": Color(0.93, 0.53, 0.18), "dark_col": Color(0.68, 0.29, 0.06),
				"under_col": Color(0.98, 0.84, 0.62), "stripe_freq": 8.5, "iris": Color(0.8, 0.85, 0.3), "iris_in": Color(0.5, 0.6, 0.15),
				"nose": Color(0.9, 0.55, 0.5), "lid": Color(0.9, 0.55, 0.22)}, true)
	return d

# ---------------------------------------------------------------- poses

func _pose(name: String) -> Dictionary:
	var hy: float = model.hip_y if model != null else 0.62
	var p := {"y": hy, "pitch": 0.0, "roll": 0.0, "neck_p": 0.0, "neck_y": 0.0, "head_r": 0.0, "fu": 0.25, "fl": -0.25,
		"bu": -0.5, "bl": 1.3, "bm": -0.8, "splay": 0.0, "tail_p": 0.7, "tail_c": 0.1, "tail_s": 0.0, "eye": 1.0, "ears": 0.0}
	match name:
		"walk":
			p.merge({"tail_p": 1.0, "tail_c": 0.14}, true)
		"sit":
			p.merge({"y": 0.2, "pitch": -0.6, "fu": 0.62, "fl": -0.02, "bu": -0.98, "bl": 2.55, "bm": 0.45, "tail_p": -0.35, "tail_c": 0.0,
				"tail_s": 0.13, "neck_p": 0.25}, true)
		"loaf", "sphinx":
			p.merge({"y": 0.27, "pitch": 0.03, "fu": -1.25, "fl": -0.25, "bu": -1.3, "bl": 2.6, "bm": -0.3, "tail_p": -0.05, "tail_c": 0.0,
				"tail_s": 0.14, "neck_p": 0.05}, true)
			if name == "loaf":
				p.merge({"fu": 1.1, "fl": -2.5, "y": 0.25, "eye": 0.55}, true)
		"lie":
			p.merge({"y": 0.24, "roll": 1.2, "fu": -0.55, "fl": 0.2, "bu": -0.45, "bl": 0.55, "bm": -0.1, "head_r": -0.75, "neck_p": -0.05,
				"neck_y": 0.15, "tail_p": 0.0, "tail_c": 0.02, "tail_s": -0.06, "eye": 0.5}, true)
		"curl":
			# on its side, paws folded in against the belly, head tucked round toward the hips, tail wrapped over the nose
			p.merge({"y": 0.22, "roll": 1.3, "fu": -0.35, "fl": 2.3, "bu": -1.55, "bl": 2.7, "bm": -0.9, "head_r": -0.35, "neck_p": 0.45,
				"neck_y": 1.05, "tail_p": -0.55, "tail_c": 0.0, "tail_s": -0.34, "eye": 0.0}, true)
		"crouch":
			p.merge({"y": hy - 0.17, "pitch": 0.08, "fu": 0.75, "fl": -0.95, "bu": -0.95, "bl": 1.95, "bm": -1.0, "tail_p": 0.05, "tail_c": 0.0, "ears": 1.0}, true)
		"pounce":
			p.merge({"pitch": -0.22, "fu": -1.3, "fl": 0.15, "bu": 0.85, "bl": 0.35, "bm": 0.25, "tail_p": 0.35, "tail_c": -0.03, "ears": 1.0}, true)
		"stretch":
			p.merge({"y": hy - 0.06, "pitch": 0.32, "fu": -0.95, "fl": -0.1, "neck_p": -0.25, "tail_p": 1.1, "tail_c": 0.1, "eye": 0.3}, true)
		"chase":
			p.merge({"y": hy - 0.05, "tail_p": 0.3, "tail_c": 0.0, "ears": 1.0}, true)
	return p

func _set_pose(name: String, rate: float = 4.0) -> void:
	_target = _pose(name)
	_rate = rate

func _apply_pose(delta: float) -> void:
	var k := clampf(_rate * delta, 0.0, 1.0) if delta > 0.0 else 1.0
	for key in _target:
		_p[key] = lerpf(float(_p.get(key, 0.0)), float(_target[key]), k)
	var m := model
	if m == null:
		return
	var breathe := sin(_time * (1.6 if state == State.REST else 2.4)) * 0.012
	m.body.position = Vector3(0.0, float(_p["y"]), -0.4)
	m.body.rotation = Vector3(float(_p["pitch"]), 0.0, float(_p["roll"]))
	m.body.scale = Vector3(1.0 + breathe, 1.0 + breathe, 1.0)
	m.neck.rotation = Vector3(float(_p["neck_p"]), float(_p["neck_y"]) + _look, 0.0)
	m.head.rotation = Vector3(0.0, 0.0, float(_p["head_r"]))
	# legs + overlays (walk / gallop / groom)
	var sw := sin(_gait)
	var amp := _gait_amt * (0.9 if _gallop else 0.45)
	for i in 4:
		var chain: Array = m.legs[i]
		var front := i < 2
		var phase := 0.0
		if _gallop:
			phase = 0.0 if front else PI
			phase += 0.35 if i % 2 == 1 else 0.0
		else:
			phase = 0.0 if (i == 0 or i == 3) else PI
		var s := sin(_gait + phase)
		var lift := maxf(cos(_gait + phase), 0.0)
		var spl := float(_p["splay"]) * (-1.0 if i % 2 == 0 else 1.0)
		if front:
			var up := float(_p["fu"]) - s * amp
			var lo := float(_p["fl"]) - lift * amp * 0.9
			if i == 1 and _groom > 0.01:
				up = lerpf(up, -1.75, _groom)
				lo = lerpf(lo, 2.1 + 0.25 * sin(_time * 9.0), _groom)
			(chain[0] as Node3D).rotation = Vector3(up, 0.0, spl)
			(chain[1] as Node3D).rotation = Vector3(lo, 0.0, 0.0)
		else:
			(chain[0] as Node3D).rotation = Vector3(float(_p["bu"]) - s * amp, 0.0, spl)
			(chain[1] as Node3D).rotation = Vector3(float(_p["bl"]) + lift * amp * 0.8, 0.0, 0.0)
			(chain[2] as Node3D).rotation = Vector3(float(_p["bm"]) - lift * amp * 0.5, 0.0, 0.0)
	if _gallop:
		m.body.rotation.x += sin(_gait) * 0.08 * _gait_amt
		m.body.position.y += absf(sin(_gait)) * 0.05 * _gait_amt
	else:
		m.body.position.y += absf(sin(_gait)) * 0.012 * _gait_amt
	if _groom > 0.01:
		m.neck.rotation.x += _groom * (0.35 + 0.08 * sin(_time * 9.0))
		m.neck.rotation.y += _groom * 0.3
	# tail: base pitch, per-joint curl / sideways wrap, a slow swish
	var swish := sin(_time * (1.1 if state == State.REST else 2.2)) * (0.05 if state == State.REST else 0.12)
	if is_provoked:
		swish = sin(_time * 9.0) * 0.18
	for i in m.tail.size():
		var n: Node3D = m.tail[i]
		if i == 0:
			n.rotation = Vector3(-PI * 0.5 + float(_p["tail_p"]), 0.0, swish)
		else:
			var t := float(i) / m.tail.size()
			n.rotation = Vector3(float(_p["tail_c"]), 0.0, float(_p["tail_s"]) + swish * (0.6 + t))
	# ears
	for i in m.ears.size():
		var e: Node3D = m.ears[i]
		var s2 := -1.0 if i == 0 else 1.0
		var tilt: float = float(m.spec.get("ear_tilt", 0.32))
		var tw := _ear_twitch if i == 0 else 0.0
		e.rotation = Vector3(-0.18 - float(_p["ears"]) * 0.7 + tw, 0.0, -s2 * (tilt + float(_p["ears"]) * 0.6))
	# eyes / lids
	var eye := clampf(float(_p["eye"]) * (1.0 - _blink), 0.0, 1.0)
	for i in m.eyes.size():
		m.eyes[i].scale = Vector3(1.0, 0.78 * lerpf(0.12, 1.0, eye), 0.6)
		m.lids[i].scale = Vector3(1.0, lerpf(0.82, 0.01, eye), 0.62)

# ---------------------------------------------------------------- collision hooks

func _body_pinned() -> bool:
	if state == State.REST or state == State.LEAP or state == State.HOP:
		return true
	return not is_provoked and mode != "floor"

func _clamp_field() -> void:
	super._clamp_field()
	if nav == null or position.y > 0.3 or state == State.REST or state == State.HOP or state == State.LEAP:
		return
	var c = nav.cell_of(position)
	if nav.is_free(c):
		return
	var f = nav.nearest_free(c, 4)
	if f.x >= 0:
		var to: Vector2 = nav.center_of(f)
		var p := Vector2(position.x, position.z).move_toward(to, 0.15)
		position.x = p.x
		position.z = p.y

# ---------------------------------------------------------------- provoke / swarm

func _on_hit() -> void:
	if not is_provoked:
		provoked.emit(self)
	enrage()

func enrage() -> void:
	if not alive or is_provoked:
		return
	is_provoked = true
	_groom = 0.0
	_look = 0.0
	model.set_eyes(0.9, 0.35)
	# bottle-brush tail: thicken each segment's own mesh (the joints are chained, so scaling them would compound)
	for n in model.tail:
		for c in n.get_children():
			if c is MeshInstance3D:
				(c as MeshInstance3D).scale = Vector3(1.35, 1.0, 1.35)
	if position.y > 0.05 or on_furniture or mode != "floor":
		_start_leap()
	else:
		state = State.CHASE
		_t = 0.0
	_pounce_cd = randf_range(0.3, 0.9)

func _start_leap() -> void:
	state = State.LEAP
	_t = 0.0
	_hop_from = position
	var to := landing
	if to == Vector3.INF:
		to = Vector3(position.x, 0.0, position.z) + Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * 1.5
	if nav != null:
		var c = nav.nearest_free(nav.cell_of(to), 8)
		if c.x >= 0:
			var w: Vector2 = nav.center_of(c)
			to = Vector3(w.x, 0.0, w.y)
	_hop_to = Vector3(to.x, 0.0, to.z)
	_hop_time = 0.5 + _hop_from.y * 0.08
	_hop_yaw = atan2(_hop_to.x - _hop_from.x, _hop_to.z - _hop_from.z)
	_set_pose("pounce", 10.0)
	on_furniture = false

func reset_to_idle() -> void:
	super.reset_to_idle()
	if is_provoked and state != State.LEAP:
		state = State.CHASE

func _flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_method(func(v: float) -> void: model.set_flash(v), 1.0, 0.0, 0.2)

func _die() -> void:
	if not has_meta(&"_chips_dropped"):
		set_meta(&"_chips_dropped", true)
		var lo := mini(chip_reward_min, chip_reward_max)
		var hi := maxi(chip_reward_min, chip_reward_max)
		var n := randi_range(lo, hi)
		var car := get_parent()
		if n > 0 and car != null and car.has_method("_spawn_chip_burst"):
			car.call("_spawn_chip_burst", global_position + Vector3(0.0, 0.3, 0.0), n)
		DataChips.roll_potion_for(self) # the usual health-potion chance
	super._die()

# ---------------------------------------------------------------- update

func _update_enemy(delta: float) -> void:
	_tick_face(delta)
	if is_provoked:
		_update_swarm(delta)
	else:
		match mode:
			"bridge":
				_update_bridge(delta)
			"floor":
				_update_floor(delta)
			_:
				_update_perch(delta)
	_apply_pose(delta)

## Blinks, ear twitches, grooming fades, head tracking.
func _tick_face(delta: float) -> void:
	_blink_t -= delta
	if _blink_t <= 0.0:
		_blink = 1.0
		_blink_t = randf_range(2.0, 6.0)
	_blink = move_toward(_blink, 0.0, delta * 7.0)
	_ear_t -= delta
	if _ear_t <= 0.0:
		_ear_twitch = 0.35
		_ear_t = randf_range(2.5, 7.0)
	_ear_twitch = move_toward(_ear_twitch, 0.0, delta * 2.5)
	var want_look := 0.0
	if not is_provoked and float(_p.get("eye", 1.0)) > 0.4 and _groom < 0.1 and state != State.WALK:
		var to := _flat_to_player()
		if to.length() < 11.0:
			var local := to.rotated(Vector3.UP, -rotation.y)
			want_look = clampf(atan2(local.x, local.z), -1.0, 1.0)
	_look = lerpf(_look, want_look, clampf(3.0 * delta, 0.0, 1.0))

func _groom_tick(delta: float, can: bool) -> void:
	_groom_t -= delta
	if can and _groom_t <= 0.0 and _groom_t > -4.0:
		_groom = move_toward(_groom, 1.0, delta * 2.0)
	else:
		_groom = move_toward(_groom, 0.0, delta * 2.5)
	if _groom_t <= -4.0:
		_groom_t = randf_range(8.0, 18.0)

func _update_perch(delta: float) -> void:
	_gait_amt = move_toward(_gait_amt, 0.0, delta * 3.0)
	_target = _pose(rest_pose)
	_rate = 3.0
	_groom_tick(delta, rest_pose == "sit" or rest_pose == "loaf" or rest_pose == "sphinx")

# ---- bridge walker

func _bridge_sample(s: float) -> Array:
	var acc := 0.0
	for i in walk_path.size() - 1:
		var a := walk_path[i]
		var b := walk_path[i + 1]
		var l := a.distance_to(b)
		if s <= acc + l or i == walk_path.size() - 2:
			var t := clampf((s - acc) / maxf(l, 0.001), 0.0, 1.0)
			return [a.lerp(b, t), (b - a).normalized()]
		acc += l
	return [walk_path[0], Vector3.FORWARD]

func _update_bridge(delta: float) -> void:
	if walk_path.size() < 2:
		_update_perch(delta)
		return
	match state:
		State.WALK:
			_bridge_s += _bridge_dir * patrol_speed * 0.6 * delta
			if _bridge_s >= _bridge_len - 0.5 or _bridge_s <= 0.5:
				_bridge_s = clampf(_bridge_s, 0.5, _bridge_len - 0.5)
				state = State.PAUSE
				_t = 0.0
				_rest_left = randf_range(3.0, 6.0)
			var smp := _bridge_sample(_bridge_s)
			position = smp[0]
			var dir: Vector3 = smp[1] * _bridge_dir
			rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), clampf(8.0 * delta, 0.0, 1.0))
			_set_pose("walk", 5.0)
			_gait_amt = move_toward(_gait_amt, 1.0, delta * 3.0)
			_gait += delta * (5.5 + patrol_speed * 2.0)
			_gallop = false
		_:
			_gait_amt = move_toward(_gait_amt, 0.0, delta * 3.0)
			_set_pose("sit", 3.0)
			_groom_tick(delta, true)
			if _t >= _rest_left:
				_bridge_dir = -_bridge_dir
				_groom = 0.0
				state = State.WALK
				_t = 0.0

# ---- floor patroller

func _update_floor(delta: float) -> void:
	match state:
		State.REST:
			_gait_amt = move_toward(_gait_amt, 0.0, delta * 3.0)
			_target = _pose(rest_pose)
			_rate = 2.5
			_groom_tick(delta, rest_pose != "curl" and rest_pose != "lie")
			_rest_left -= delta
			if _rest_left <= 0.0 and not patrol_points.is_empty():
				state = State.WAKE
				_t = 0.0
				_groom = 0.0
				_set_pose("stretch", 2.5)
		State.WAKE:
			if _t > 1.6:
				_set_pose("stand", 4.0)
			if _t > 2.4:
				_plan_route()
				if on_furniture:
					_begin_hop(_nearest_floor(position, 1.8), false)
				else:
					_next_leg()
		State.HOP:
			_tick_hop(delta)
		State.WALK:
			_walk(delta)
		State.PAUSE:
			_gait_amt = move_toward(_gait_amt, 0.0, delta * 4.0)
			_set_pose("sit", 3.0)
			_groom_tick(delta, true)
			if _t >= _rest_left:
				_groom = 0.0
				_next_leg()

func _plan_route() -> void:
	_route.clear()
	var pts := patrol_points.duplicate()
	pts.shuffle()
	for i in mini(randi_range(2, 3), pts.size()):
		_route.append(pts[i])
	_going_home = false

func _next_leg() -> void:
	_set_pose("walk", 4.0)
	if _route.is_empty():
		if _going_home:
			# arrived next to home: hop back on, or settle on the spot
			if on_furniture_home():
				_begin_hop(home, true)
			else:
				_settle()
			return
		_going_home = true
		_goal = _nearest_floor(home, 1.6) if on_furniture_home() else home
	else:
		_goal = _route.pop_front()
	state = State.WALK
	_t = 0.0
	_repath_t = 0.0
	_path = PackedVector2Array()
	_path_i = 0

var _home_on_furniture: bool = false

func on_furniture_home() -> bool:
	return _home_on_furniture

func _settle() -> void:
	state = State.REST
	_rest_left = randf_range(20.0, 40.0) if not sleepy else randf_range(40.0, 80.0)
	_set_pose(rest_pose, 2.0)
	_gait_amt = 0.0

func _walk(delta: float) -> void:
	_gallop = false
	_gait_amt = move_toward(_gait_amt, 1.0, delta * 3.0)
	_gait += delta * (5.5 + patrol_speed * 2.0)
	var arrived := _move_toward_goal(_goal, patrol_speed * delta, delta, 0.25)
	if arrived or _t > 30.0:
		if _going_home and _route.is_empty():
			if not on_furniture_home():
				position.x = home.x
				position.z = home.z
			var yaw_ok := absf(wrapf(rotation.y - home_yaw, -PI, PI)) < 0.2
			rotation.y = lerp_angle(rotation.y, home_yaw, clampf(4.0 * delta, 0.0, 1.0))
			if yaw_ok or _t > 32.0:
				_next_leg()
			return
		state = State.PAUSE
		_t = 0.0
		_rest_left = randf_range(2.5, 5.0)

func _begin_hop(to: Vector3, onto: bool) -> void:
	state = State.HOP
	_t = 0.0
	_hop_from = position
	_hop_to = to
	_hop_time = 0.45
	_hop_yaw = atan2(to.x - position.x, to.z - position.z)
	on_furniture = onto
	_set_pose("pounce", 8.0)

func _tick_hop(delta: float) -> void:
	var t := clampf(_t / _hop_time, 0.0, 1.0)
	var p := _hop_from.lerp(_hop_to, t)
	p.y += sin(PI * t) * 0.5
	position = p
	rotation.y = lerp_angle(rotation.y, _hop_yaw, clampf(10.0 * delta, 0.0, 1.0))
	if t >= 1.0:
		position = _hop_to
		if on_furniture:
			rotation.y = home_yaw
			_settle()
		else:
			_set_pose("walk", 4.0)
			_next_leg()

func _nearest_floor(p: Vector3, out: float) -> Vector3:
	if nav == null:
		return Vector3(p.x, 0.0, p.z + out)
	var c = nav.nearest_free(nav.cell_of(p), 10)
	if c.x < 0:
		return Vector3(p.x, 0.0, p.z)
	var w: Vector2 = nav.center_of(c)
	return Vector3(w.x, 0.0, w.y)

## Moves toward goal (straight when the grid line is open, otherwise along a grid path). True when within `stop` metres.
func _move_toward_goal(goal: Vector3, step_budget: float, delta: float, stop: float) -> bool:
	var here := Vector2(position.x, position.z)
	var g2 := Vector2(goal.x, goal.z)
	if here.distance_to(g2) <= stop:
		return true
	var target := g2
	if nav != null:
		_los_t -= delta
		if _los_t <= 0.0:
			_los_t = 0.15
			_direct = nav.line_clear(position, goal)
		if not _direct:
			_repath_t -= delta
			if _repath_t <= 0.0 or _path_i >= _path.size():
				_repath_t = 0.4
				_path = nav.path(position, goal)
				_path_i = 1 if _path.size() > 1 else 0
				while _path_i + 1 < _path.size() and _path_i < 12 and nav.line_clear(position, Vector3(_path[_path_i + 1].x, 0.0, _path[_path_i + 1].y)):
					_path_i += 1
			if _path_i < _path.size():
				target = _path[_path_i]
	var to := target - here
	if to.length() > 0.001:
		var mv := to.normalized() * minf(step_budget, to.length())
		position.x += mv.x
		position.z += mv.y
		_face(Vector3(to.x, 0.0, to.y), 7.0, delta)
	if not _direct and _path_i < _path.size() and to.length() < 0.3:
		_path_i += 1
	_settle_y(delta)
	_clamp_field()
	return false

func _settle_y(delta: float) -> void:
	if position.y > 0.0:
		_vy -= 22.0 * delta
		position.y = maxf(position.y + _vy * delta, 0.0)
		if position.y <= 0.0:
			_vy = 0.0

# ---- swarm

func _update_swarm(delta: float) -> void:
	_pounce_cd -= delta
	var to_p := _flat_to_player()
	var dist := to_p.length()
	match state:
		State.LEAP:
			var t := clampf(_t / _hop_time, 0.0, 1.0)
			var p := _hop_from.lerp(_hop_to, t)
			p.y = lerpf(_hop_from.y, 0.0, t * t) + sin(PI * t) * 0.7
			position = p
			rotation.y = lerp_angle(rotation.y, _hop_yaw, clampf(12.0 * delta, 0.0, 1.0))
			if t >= 1.0:
				position = _hop_to
				state = State.RECOVER
				_t = 0.0
				_set_pose("crouch", 12.0)
		State.CHASE:
			_set_pose("chase", 8.0)
			_gallop = true
			_gait_amt = move_toward(_gait_amt, 1.0, delta * 4.0)
			_gait += delta * (10.0 + move_speed)
			if _targetable():
				if dist > 1.2:
					_move_toward_goal(_player_pos(), move_speed * delta, delta, 1.2)
					_face(to_p, 10.0, delta)
				else:
					_face(to_p, 10.0, delta)
					_settle_y(delta)
				if dist <= POUNCE_RANGE and _pounce_cd <= 0.0 and absf(_player_pos().y - position.y) < 2.2:
					state = State.WINDUP
					_t = 0.0
					_set_pose("crouch", 14.0)
			else:
				_gait_amt = move_toward(_gait_amt, 0.0, delta * 3.0)
				_settle_y(delta)
		State.WINDUP:
			_gait_amt = move_toward(_gait_amt, 0.0, delta * 8.0)
			_face(to_p, 14.0, delta)
			model.body.rotation.z = sin(_t * 45.0) * 0.05
			if _t >= 0.3:
				state = State.POUNCE
				_t = 0.0
				_phit = false
				_pdir = to_p.normalized() if dist > 0.01 else Vector3(sin(rotation.y), 0.0, cos(rotation.y))
				_pspeed = clampf((dist + 0.3) / 0.3, 6.0, 12.0)
				_pbase_y = position.y
				rotation.y = atan2(_pdir.x, _pdir.z)
				_set_pose("pounce", 16.0)
		State.POUNCE:
			var up := clampf(_player_pos().y - _pbase_y, 0.0, 2.0)
			if _t < 0.3:
				position += _pdir * _pspeed * delta
				super._clamp_field()
			var tt := clampf(_t / POUNCE_TIME, 0.0, 1.0)
			position.y = _pbase_y + sin(PI * tt) * 0.8 + up * tt
			if not _phit and _t >= 0.12:
				_phit = true
				if _targetable() and _flat_to_player().length() <= 2.0 and absf(_player_pos().y - position.y) < 2.0:
					hit_player.emit(self)
			if _t >= POUNCE_TIME:
				_vy = 0.0
				state = State.RECOVER
				_t = 0.0
				_set_pose("crouch", 10.0)
		State.RECOVER:
			_settle_y(delta)
			if _t >= 0.4 and position.y <= 0.001:
				state = State.CHASE
				_t = 0.0
				_pounce_cd = pounce_cooldown * randf_range(0.8, 1.25)
				_clamp_field()
		_:
			state = State.CHASE
