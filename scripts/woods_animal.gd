extends "res://scripts/car_enemy_base.gd"
## Woods Car game animal: one script for all four machines.
## - Bear: keeps to its den until you come close or hurt it, then lumbers after you, swipes with a raised paw and
##   rears up for a ground slam. It tracks you until just before each blow; the wind-up (pose, open jaw, glow) is the
##   only warning.
## - Coyote: hunts as a pair. They circle on opposite sides of you and take turns darting in to bite, then fall back.
## - Rabbit and deer never attack. They notice you sooner when you run and later when you creep up or come from
##   behind, bolt when you get close, stay inside their own patch of the woods, and overheat after a long sprint:
##   they vent steam and slow to a walk for a few seconds, which is the moment to close in. A hit staggers them.
## A hunted animal powers down and its husk stays where it fell.
## woods_car_1.gd sets `kind`, `variant`, `home`, `forest` and the numbers below when it spawns each one.

const Model := preload("res://scripts/woods_animal_model.gd")

var kind: String = "deer"
var variant: int = 0
var home: Vector3 = Vector3.ZERO
## The forest builder: push_out() keeps the animal out of trunks and rocks, open_line() sees knolls ahead.
var forest: RefCounted = null
## The other coyote of the pair.
var partner: Node3D = null
var model_scale: float = 1.0
var walk_speed: float = 1.4
var run_speed: float = 9.0
var wander_radius: float = 7.0
## Prey: looks up at this distance, bolts at flee_radius, and will not run further than leash_radius from home.
var notice_radius: float = 17.0
var flee_radius: float = 11.0
var leash_radius: float = 26.0
## Seen from behind / while you move slower than sneak_speed, the two radii above shrink by these factors.
var behind_scale: float = 0.6
var sneak_scale: float = 0.75
var sneak_speed: float = 2.6
## Prey: seconds of flat-out running before it overheats, and seconds it then needs to cool down.
var sprint_time: float = 5.0
var rest_time: float = 3.0
## Seconds an animal reels after a hit (prey reel for all of it, hunters for a third).
var stagger_time: float = 0.7
## Hunters: start at aggro_radius, give up when you are give_up_radius from their home.
var aggro_radius: float = 17.0
var give_up_radius: float = 42.0
## Bear swipe / coyote bite, and the bear's rearing slam.
var attack_damage: float = 14.0
var slam_damage: float = 20.0
var slam_radius: float = 4.4
var slam_cooldown: float = 6.5
## Coyote: how far out it circles and how fast it darts.
var circle_radius: float = 7.5
var dart_speed: float = 12.5

var model: Node3D
var state: String = "idle"
var vel: Vector3 = Vector3.ZERO
var _st: float = 0.0
var _wander: Vector3 = Vector3.ZERO
var _wait: float = 0.0
var _look: float = 0.0
var _sprint: float = 0.0
var _stagger: float = 0.0
var _cool: float = 1.5
var _slam_cool: float = 3.0
var _hit_done: bool = false
var _zig: float = 0.0
var _zig_t: float = 0.0
var _orbit: float = 1.0
var _paw_left: bool = true
var _dart_dir: Vector3 = Vector3.ZERO
var _steam: CPUParticles3D
var _turn: float = 6.0

func _build_placeholder() -> void:
	model = Model.new()
	model.name = "Model"
	_rig.add_child(model)
	model.call("setup", kind, variant)
	model.scale = Vector3.ONE * model_scale
	var sz: Dictionary = Model.size_of(kind)
	body_radius = float(sz["radius"]) * model_scale
	body_height = float(sz["height"]) * model_scale
	_hit_offset = (sz["center"] as Vector3) * model_scale
	var glow: Color = (model.get("coat") as Dictionary)["glow"]
	spark_color = Color(glow.r * 2.2, glow.g * 2.2, glow.b * 2.2)

func _on_ready_done() -> void:
	if home == Vector3.ZERO:
		home = position
	_wander = home
	_wait = randf_range(0.5, 3.0)
	_orbit = 1.0 if randf() < 0.5 else -1.0
	_turn = 4.0 if kind == "bear" else (9.0 if kind == "rabbit" else 7.0)
	_steam = CPUParticles3D.new()
	_steam.emitting = false
	_steam.amount = 22
	_steam.lifetime = 0.9
	_steam.direction = Vector3(0, 1, -0.4)
	_steam.spread = 28.0
	_steam.initial_velocity_min = 1.0
	_steam.initial_velocity_max = 2.2
	_steam.gravity = Vector3(0, 1.2, 0)
	_steam.scale_amount_min = 0.5
	_steam.scale_amount_max = 1.3
	var qm := QuadMesh.new()
	qm.size = Vector2(0.34, 0.34) * maxf(body_radius * 1.6, 0.6)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.92, 0.94, 0.96, 0.3)
	qm.material = sm
	_steam.mesh = qm
	_steam.position = Vector3(0, _hit_offset.y * 1.25, -_hit_offset.z)
	add_child(_steam)

func _body_active() -> bool:
	return alive

## The blade reaches for the nearest part of the body, not its middle (a bear is three metres long).
func get_hit_center() -> Vector3:
	var c := global_position + _hit_offset
	if player == null or not is_instance_valid(player):
		return c
	var half := float(Model.size_of(kind)["length"]) * model_scale * 0.36
	var fwd := global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		return c
	fwd = fwd.normalized()
	var k := clampf((player.global_position - c).dot(fwd), -half, half)
	c += fwd * k
	var to := player.global_position - c
	to.y = 0.0
	var reach := maxf(body_radius * 0.6 - 0.2, 0.0)
	if to.length() > 0.001:
		c += to.normalized() * minf(reach, to.length())
	return c

func reset_to_idle() -> void:
	_set_state("idle")
	vel = Vector3.ZERO
	aggroed = false
	_stagger = 0.0

func _apply_flash(v: float) -> void:
	if model != null:
		model.call("set_flash", v)

func _on_hit() -> void:
	if model != null:
		model.call("flinch")
	if kind == "bear" or kind == "coyote":
		_stagger = maxf(_stagger, stagger_time * 0.34)
		if kind == "coyote" and (state == "dart" or state == "dart_wind" or state == "circle"):
			_set_state("retreat")
		elif state == "idle" or state == "return":
			_set_state("hunt" if kind == "bear" else "circle")
	else:
		_stagger = stagger_time
		_sprint = maxf(_sprint - 1.5, 0.0)
		_set_state("flee")

func _die() -> void:
	alive = false
	remove_from_group("blade_target")
	_spark_burst(true)
	DataChips.on_enemy_defeated(self)
	defeated.emit(self)
	# The husk stays behind: hand the model to the car and let it run its own power-down.
	var par := get_parent() as Node3D
	if model != null and par != null:
		var xf := model.global_transform
		_rig.remove_child(model)
		par.add_child(model)
		model.global_transform = xf
		model.set("self_driven", true)
		var to := _flat_to_player()
		var side := 1.0 if global_transform.basis.x.dot(to) < 0.0 else -1.0
		model.call("power_down", side)
	queue_free()

func _set_state(s: String) -> void:
	if state == s:
		return
	state = s
	_st = 0.0
	_hit_done = false
	if _steam != null:
		_steam.emitting = s == "spent"

# ---------------------------------------------------------------- movement

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _inside(p: Vector3, margin: float) -> bool:
	return p.x > bounds.position.x + margin and p.x < bounds.end.x - margin and p.z > bounds.position.y + margin and p.z < bounds.end.y - margin

## Bends a heading round knolls and away from the edge of the valley.
func _avoid(dir: Vector3, look: float) -> Vector3:
	for a: float in [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9]:
		var d := dir.rotated(Vector3.UP, a * _orbit)
		var p := position + d * look
		if not _inside(p, 1.5):
			continue
		if forest != null and not bool(forest.call("open_line", position, p, body_radius)):
			continue
		return d
	return dir

func _steer(dir: Vector3, speed: float, accel: float, delta: float, look: float = 6.0) -> void:
	dir = _flat(dir)
	if dir.length_squared() < 0.0001:
		vel = vel.move_toward(Vector3.ZERO, accel * delta)
		return
	dir = _avoid(dir.normalized(), look)
	vel = vel.move_toward(dir * speed, accel * delta)
	_face(vel if vel.length() > 0.4 else dir, _turn, delta)

func _halt(delta: float, rate: float = 22.0) -> void:
	vel = vel.move_toward(Vector3.ZERO, rate * delta)

func _apply_motion(delta: float) -> void:
	position += vel * delta
	if forest != null:
		position = forest.call("push_out", position, body_radius * 0.8)
	position.y = 0.0
	_clamp_field()

func _dist_player() -> float:
	return _flat(_player_pos() - global_position).length()

func _notice_scale() -> float:
	var s := 1.0
	var to := _flat(_player_pos() - global_position)
	var fwd := _flat(global_transform.basis.z)
	if to.length() > 0.1 and fwd.length() > 0.01 and fwd.normalized().dot(to.normalized()) < -0.2:
		s *= behind_scale
	var pv: Variant = player.get("velocity") if player != null and is_instance_valid(player) else null
	if pv is Vector3 and _flat(pv).length() < sneak_speed:
		s *= sneak_scale
	return s

func _pose(key: String, v: float) -> void:
	(model.get("pose") as Dictionary)[key] = v

func _pose_rest() -> void:
	var p: Dictionary = model.get("pose")
	p["rear"] = 0.0
	p["crouch"] = 0.0
	p["head_pitch"] = 0.0
	p["head_yaw"] = 0.0
	p["jaw"] = 0.0
	p["paw_l"] = 0.0
	p["paw_r"] = 0.0
	p["reach"] = 0.0
	p["ears"] = 0.5
	p["tail"] = 0.0
	p["lean"] = 0.0
	model.set("pose_rate", 9.0)
	model.call("set_pulse", 0.0)

func _look_at_player(amount: float = 1.0) -> void:
	var to := _flat(_player_pos() - global_position)
	if to.length() < 0.1:
		return
	var local := global_transform.basis.inverse() * to.normalized()
	_pose("head_yaw", clampf(atan2(local.x, local.z), -1.1, 1.1) * amount)

## Ambles round its home patch, stopping to graze or sniff and to look about.
func _roam(delta: float, speed: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		var a := randf() * TAU
		_wander = home + Vector3(cos(a), 0, sin(a)) * randf_range(1.0, wander_radius)
		_wait = randf_range(5.0, 11.0)
		_look = randf_range(1.5, 4.0)
	var d := _flat(_wander - position)
	if d.length() > 0.9:
		_steer(d, speed, 6.0, delta, 4.0)
		_pose("head_pitch", -0.15)
	else:
		_halt(delta, 8.0)
		_look -= delta
		if _look < 0.0 and _look > -1.6: # head up, a look round
			_pose("head_pitch", 0.7)
			_pose("ears", 1.0)
			_pose("head_yaw", sin(_time * 1.7) * 0.7)
			if kind == "rabbit":
				_pose("rear", 0.8)
		else:
			_pose("head_pitch", -1.0)
			_pose("jaw", 0.5 + 0.5 * sin(_time * 7.0) if kind != "bear" else 0.0)
			if _look < -1.6:
				_look = randf_range(2.0, 5.0)

func _update_enemy(delta: float) -> void:
	if model == null:
		return
	_st += delta
	_cool = maxf(_cool - delta, 0.0)
	_slam_cool = maxf(_slam_cool - delta, 0.0)
	_pose_rest()
	if _stagger > 0.0:
		_stagger -= delta
		_halt(delta, 30.0)
		_pose("crouch", 0.6)
		_pose("ears", -1.0)
		_pose("head_pitch", -0.4)
		_pose("lean", sin(_time * 40.0) * 0.06)
	elif kind == "bear":
		_bear(delta)
	elif kind == "coyote":
		_coyote(delta)
	else:
		_prey(delta)
	_apply_motion(delta)
	var sp := _flat(vel).length()
	model.set("speed", sp / maxf(model_scale, 0.01))
	var g := "walk"
	if kind == "rabbit":
		g = "hop" if sp > 1.0 else "walk"
	elif kind == "bear":
		g = "gallop" if sp > 3.0 else "walk"
	else:
		g = "gallop" if sp > run_speed * 0.62 else ("trot" if sp > walk_speed * 1.6 else "walk")
	model.set("gait", g)
	model.call("advance", delta)

# ---------------------------------------------------------------- rabbit and deer

func _prey(delta: float) -> void:
	var seen := _targetable()
	var dist := _dist_player()
	var ns := _notice_scale()
	match state:
		"idle":
			_roam(delta, walk_speed)
			if seen and (dist < flee_radius * ns or aggroed):
				_set_state("flee")
			elif seen and dist < notice_radius * ns:
				_set_state("alert")
		"alert":
			_halt(delta)
			_face(_flat(_player_pos() - global_position), 3.0, delta)
			_pose("head_pitch", 1.0)
			_pose("ears", 1.0)
			_pose("tail", 0.5)
			_look_at_player()
			if kind == "rabbit":
				_pose("rear", 1.0)
			if seen and (dist < flee_radius * ns or aggroed):
				_set_state("flee")
			elif (not seen or dist > notice_radius * 1.3) and _st > 2.0:
				aggroed = false
				_set_state("idle")
		"flee":
			_sprint += delta
			_steer(_flee_dir(delta), run_speed, 34.0, delta, 7.0)
			_pose("ears", -1.0)
			_pose("tail", 1.0)
			_pose("head_pitch", 0.35)
			if _sprint > sprint_time:
				_set_state("spent")
			elif (not seen or dist > notice_radius * 1.6) and _st > 1.2:
				aggroed = false
				_set_state("alert")
		"spent":
			_steer(_flee_dir(delta), walk_speed * 1.25, 10.0, delta, 4.0)
			_pose("head_pitch", -0.6)
			_pose("ears", -0.6)
			_pose("jaw", 1.0)
			_pose("crouch", 0.25)
			model.call("set_pulse", 0.5 + 0.5 * sin(_time * 14.0))
			if _st > rest_time:
				_sprint = 0.0
				_set_state("flee" if seen and dist < notice_radius else "alert")
		_:
			_set_state("idle")

func _flee_dir(delta: float) -> Vector3:
	var away := _flat(global_position - _player_pos())
	if away.length() < 0.05:
		away = global_transform.basis.z
	away = away.normalized()
	if kind == "rabbit": # a rabbit jinks
		_zig_t -= delta
		if _zig_t <= 0.0:
			_zig_t = randf_range(0.35, 0.8)
			_zig = randf_range(-0.9, 0.9)
		away = away.rotated(Vector3.UP, _zig)
	var fh := _flat(position - home)
	var over := clampf((fh.length() - leash_radius * 0.7) / maxf(leash_radius * 0.3, 0.1), 0.0, 1.0)
	if over > 0.0: # at the edge of its patch it runs round the rim instead of out of it
		var inward := -fh.normalized()
		var tang := Vector3(-inward.z, 0.0, inward.x)
		if tang.dot(away) < 0.0:
			tang = -tang
		away = (away * (1.0 - over) + (tang * 0.85 + inward * 0.55) * over).normalized()
	return away

# ---------------------------------------------------------------- bear

func _bear(delta: float) -> void:
	var seen := _targetable()
	var to := _flat(_player_pos() - global_position)
	var dist := to.length()
	match state:
		"idle":
			_roam(delta, walk_speed)
			if seen and (dist < aggro_radius or aggroed):
				_set_state("hunt")
		"hunt":
			if not seen or (_flat(_player_pos() - home).length() > give_up_radius and _st > 2.0):
				aggroed = false
				_set_state("return")
				return
			_steer(to, run_speed if dist > 6.5 else run_speed * 0.55, 13.0, delta, 6.0)
			_pose("head_pitch", -0.3)
			_pose("jaw", 0.35)
			_pose("ears", -0.4)
			if dist < slam_radius + 0.4 and _slam_cool <= 0.0:
				_set_state("slam_wind")
			elif dist < 3.1 + body_radius * 0.4 and _cool <= 0.0:
				_paw_left = not _paw_left
				_set_state("swipe_wind")
		"swipe_wind":
			_halt(delta, 16.0)
			if _st < 0.42: # tracks until just before the blow
				_face(to, 8.0, delta)
			_pose("paw_l" if _paw_left else "paw_r", 1.0)
			_pose("rear", 0.28)
			_pose("jaw", 1.0)
			_pose("head_pitch", 0.3)
			_pose("lean", 0.12 if _paw_left else -0.12)
			model.call("set_pulse", clampf(_st / 0.5, 0.0, 1.0))
			if _st >= 0.55:
				_set_state("swipe")
				vel = _flat(global_transform.basis.z).normalized() * 7.0
		"swipe":
			_halt(delta, 26.0)
			model.set("pose_rate", 26.0)
			_pose("paw_l" if _paw_left else "paw_r", 0.45)
			_pose("reach", 0.9)
			_pose("jaw", 0.6)
			_pose("head_pitch", -0.5)
			_pose("lean", -0.16 if _paw_left else 0.16)
			if not _hit_done and _st >= 0.1:
				_hit_done = true
				_strike(3.6 + body_radius * 0.4, 0.3, attack_damage)
			if _st >= 0.45:
				_cool = 1.1
				_set_state("recover")
		"slam_wind":
			_halt(delta, 16.0)
			if _st < 0.66:
				_face(to, 6.0, delta)
			_pose("rear", 1.0)
			_pose("jaw", 1.0)
			_pose("paw_l", 0.7)
			_pose("paw_r", 0.7)
			_pose("ears", -1.0)
			model.call("set_pulse", clampf(_st / 0.8, 0.0, 1.0))
			if _st >= 0.9:
				_set_state("slam")
		"slam":
			_halt(delta, 16.0)
			model.set("pose_rate", 30.0)
			_pose("crouch", 0.7)
			_pose("head_pitch", -0.8)
			if not _hit_done and _st >= 0.16:
				_hit_done = true
				var fwd := _flat(global_transform.basis.z).normalized()
				var at := global_position + fwd * (body_radius + 0.9)
				_dust(at)
				if _targetable() and _flat(_player_pos() - at).length() < slam_radius:
					contact_damage = slam_damage
					hit_player.emit(self)
			if _st >= 0.4:
				_slam_cool = slam_cooldown
				_cool = 0.8
				_set_state("recover")
		"recover":
			_halt(delta, 12.0)
			_pose("head_pitch", -0.6)
			_pose("crouch", 0.3)
			if _st >= 0.75:
				_set_state("hunt")
		"return":
			var back := _flat(home - position)
			_steer(back, walk_speed * 1.6, 6.0, delta, 5.0)
			if seen and (dist < aggro_radius * 0.7 or aggroed) and _flat(_player_pos() - home).length() < give_up_radius * 0.8:
				_set_state("hunt")
			elif back.length() < 2.0:
				_set_state("idle")
		_:
			_set_state("idle")

## Lands a blow on the player if they are within `reach` and inside the front arc (cos of the half angle).
func _strike(reach: float, min_dot: float, damage: float) -> void:
	if not _targetable():
		return
	var to := _flat(_player_pos() - global_position)
	if to.length() > reach:
		return
	var fwd := _flat(global_transform.basis.z).normalized()
	if to.length() > body_radius and fwd.dot(to.normalized()) < min_dot:
		return
	contact_damage = damage
	hit_player.emit(self)

static var _dust_quad: QuadMesh

func _dust(at: Vector3) -> void:
	var par := get_parent()
	if par == null:
		return
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 46
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 80.0
	p.flatness = 0.7
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 6.5
	p.gravity = Vector3(0, -5.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	if _dust_quad == null: # one shared quad + material for every slam puff
		_dust_quad = QuadMesh.new()
		_dust_quad.size = Vector2(0.5, 0.5)
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.albedo_color = Color(0.5, 0.42, 0.3, 0.45)
		_dust_quad.material = sm
	p.mesh = _dust_quad
	par.add_child(p)
	p.global_position = at + Vector3(0, 0.2, 0)
	p.emitting = true
	get_tree().create_timer(1.6).timeout.connect(p.queue_free)

# ---------------------------------------------------------------- coyote

func _partner_busy() -> bool:
	if partner == null or not is_instance_valid(partner) or not bool(partner.get("alive")):
		return false
	var s := str(partner.get("state"))
	return s == "dart" or s == "dart_wind"

func _partner_hunting() -> bool:
	if partner == null or not is_instance_valid(partner) or not bool(partner.get("alive")):
		return false
	var s := str(partner.get("state"))
	return s != "idle" and s != "return"

func _coyote(delta: float) -> void:
	var seen := _targetable()
	var to := _flat(_player_pos() - global_position)
	var dist := to.length()
	match state:
		"idle":
			_roam(delta, walk_speed)
			if seen and (dist < aggro_radius or aggroed or (_partner_hunting() and dist < aggro_radius * 2.2)):
				_cool = randf_range(1.0, 2.4)
				_set_state("circle")
		"circle":
			if not seen or (_flat(_player_pos() - home).length() > give_up_radius and _st > 2.0):
				aggroed = false
				_set_state("return")
				return
			# keep to the far side of the player from the partner
			if partner != null and is_instance_valid(partner) and bool(partner.get("alive")):
				var mine := atan2(-to.z, -to.x)
				var pt := _flat(partner.global_position - _player_pos())
				var gap := angle_difference(atan2(pt.z, pt.x), mine)
				if absf(gap) < 2.2:
					_orbit = 1.0 if gap >= 0.0 else -1.0
			var radial := -to.normalized() if dist > 0.05 else Vector3.BACK
			var tang := Vector3(-radial.z, 0.0, radial.x) * _orbit
			var want := tang + radial * clampf((circle_radius - dist) * 0.5, -1.2, 1.2)
			_steer(want, run_speed * 0.78, 20.0, delta, 4.0)
			_pose("head_pitch", -0.35)
			_pose("ears", 0.2)
			_pose("tail", -0.3)
			_look_at_player(0.9)
			if _cool <= 0.0 and not _partner_busy() and dist < circle_radius + 3.0:
				_set_state("dart_wind")
		"dart_wind":
			_halt(delta, 30.0)
			_face(to, 12.0, delta)
			_pose("crouch", 1.0)
			_pose("head_pitch", -0.5)
			_pose("ears", -1.0)
			_pose("jaw", 0.5)
			_pose("tail", 0.6)
			model.call("set_pulse", clampf(_st / 0.35, 0.0, 1.0))
			if _st >= 0.4:
				_dart_dir = to.normalized() if dist > 0.05 else _flat(global_transform.basis.z).normalized()
				_set_state("dart")
		"dart":
			vel = _dart_dir * dart_speed
			_face(_dart_dir, 14.0, delta)
			_pose("jaw", 1.0)
			_pose("head_pitch", 0.2)
			_pose("ears", -1.0)
			if not _hit_done and dist < 1.5 + body_radius:
				_hit_done = true
				_strike(1.9 + body_radius, -0.2, attack_damage)
				_set_state("retreat")
			elif _st >= 0.75:
				_set_state("retreat")
		"retreat":
			var away := -to.normalized() if dist > 0.05 else Vector3.BACK
			_steer(away, run_speed, 26.0, delta, 5.0)
			_pose("ears", -0.8)
			_pose("tail", -1.0)
			if _st >= 1.1 or dist > circle_radius + 2.0:
				var lone := partner == null or not is_instance_valid(partner) or not bool(partner.get("alive"))
				_cool = randf_range(2.0, 3.4) * (0.6 if lone else 1.0)
				_set_state("circle")
		"return":
			var back := _flat(home - position)
			_steer(back, walk_speed * 2.0, 8.0, delta, 5.0)
			if seen and (dist < aggro_radius * 0.7 or aggroed) and _flat(_player_pos() - home).length() < give_up_radius * 0.8:
				_set_state("circle")
			elif back.length() < 2.5:
				_set_state("idle")
		_:
			_set_state("idle")
