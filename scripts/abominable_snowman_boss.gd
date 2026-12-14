extends Node3D
## ABOMINABLE SNOWMAN: boss of the Broken Car (broken_car_1). Waits unseen until the car calls summon(), then runs down the train in
## the snow outside, leaps in through the torn wall, lands and roars. After that he chases Space Nomad with four telegraphed attacks:
##   FROST SLAM      fists go up, crash down; a ring of snow runs out over the deck        -> jump it or roll through it
##   ICE BOULDERS    scoops a boulder up over his head and hurls it, twice                 -> leave the marked circle
##   HOWLING CHARGE  howls with a lane marked on the deck, then barrels down it            -> roll sideways
##   SWIPE           wide claw swing up close, wedge marked on the deck                    -> roll clear or step back
## Contract like the other bosses: joins "blade_target" (alive / get_hit_center() / take_hit()), emits defeated and hp_changed. The car
## pushes the tunables in before add_child and deals the damage sent with hit_player.
## Looks: res://assets/enemies/abominable/ (built by scripts/tools/build_abominable_snowman.gd), animated with Mixamo's Mutant clips.

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D, damage: float)
signal hp_changed(hp: float, max_hp: float)
signal attack_started(attack_name: String)
signal landed
signal shake(strength: float)

enum State { WAITING, RUN_UP, LEAP_IN, ROAR, CHASE, SLAM, BOULDERS, HOWL, CHARGE, SWIPE, RECOVER, DEAD }

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const MODEL := "res://animations/mixamo/mutant/Mutant.fbx"
const SKIN_TEX := "res://animations/mixamo/mutant/Mutant_0.png"
const CLIPS := "res://assets/enemies/mutant/mutant_clips.res"
const GLOW_MASK := "res://assets/enemies/mutant/mutant_crystals.png"
const DIR := "res://assets/enemies/abominable/"
const BASE_HEIGHT := 1.75 ## height in metres at abominable_scale 1
const FUR_SHELLS := 26
const HEALTH_BAR_NAME := "EnemyHealthBar" ## small floating bar from enemy_health_bars.gd; this boss has the big one on top instead

# "slam" clip: fists are up at SLAM_TOP, down on the deck at SLAM_HIT.
const SLAM_TOP := 1.38
const SLAM_HIT := 1.72
const SLAM_WINDUP := 1.25
const WAVE_SPEED := 9.0
const WAVE_REACH := 14.0
const WAVE_HEIGHT := 0.7
const THROW_AT := 1.56
const THROW_WINDUP := 1.15
const BOULDER_COUNT := 2
const BOULDER_FLIGHT := 1.0
const BOULDER_BLAST := 2.0
const HOWL_TIME := 1.35
const CHARGE_SPEED := 14.0
const CHARGE_HALF_WIDTH := 1.7
# "swipe" clip of the Mutant
const SWIPE_FAST := 0.86
const SWIPE_HIT := 1.22
const SWIPE_WINDUP := 0.85
const SWIPE_HALF_ANGLE := 80.0
const ATTACK_PAUSE := 1.5
const RECOVER_TIME := 0.9
const OUTSIDE_X := 18.3
const RUN_UP_LENGTH := 19.0
const OUTSIDE_Y := -1.6

var player: Node3D
var enemy_element: String = "Frozen"
## Chilled by Frozen blades, never frozen solid (Elements checks this, same as the Lord of Snow).
var freeze_immune: bool = true
var max_hp: float = 45.0
var hp: float = 45.0
var alive: bool = false
var boss_scale: float = 2.3
var move_speed: float = 3.0
var slam_damage: float = 20.0
var boulder_damage: float = 16.0
var charge_damage: float = 18.0
## Deck area he stays inside (x, z rectangle) and round obstacles on it: [Vector3 centre, radius].
var bounds: Rect2 = Rect2(-10.4, -64.0, 20.8, 78.0)
var obstacles: Array = []
## Where he lands when he comes in.
var landing_spot: Vector3 = Vector3(5.0, 0.0, -39.0)

var state: int = State.WAITING
var attack_name: String = ""

var _t: float = 0.0
var _pause: float = 1.0
var _hit_done: bool = false
var _throws_left: int = 0
var _windup: float = 1.0
var _from := Vector3.ZERO
var _charge_dir := Vector3.FORWARD
var _charge_left: float = 0.0
var _rig: Node3D
var _mesh: MeshInstance3D
var _skel: Skeleton3D
var _hand_l: int = -1
var _hand_r: int = -1
var _head: int = -1
var _anim: AnimationPlayer
var _glow: OmniLight3D
var _frost: float = 0.0
var _frost_to: float = 0.0
var _flash_tween: Tween
var _mark: MeshInstance3D
var _mark_mat: ShaderMaterial
var _held: MeshInstance3D
var _boulders: Array[Dictionary] = []
var _waves: Array[Dictionary] = []
var _breath: CPUParticles3D
var _voice: AudioStreamPlayer3D
var _thud: AudioStreamPlayer3D
static var _snd: Dictionary = {}
static var _boulder_mesh: ArrayMesh
static var _soft: GradientTexture2D

func _ready() -> void:
	add_to_group("blade_target")
	# Body collision (enemy_body.gd): a solid, unpushable body sized from the model; minions slide round it.
	preload("res://scripts/enemy_body.gd").register(self, {"pinned": true})
	hp = max_hp
	child_entered_tree.connect(_hide_small_health_bar)
	_build_model()
	_mark_mat = ShaderMaterial.new()
	_mark_mat.shader = load(DIR + "frost_mark.gdshader")
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	_mark = _flat_mesh(pm, _mark_mat)
	_mark.visible = false
	_voice = _make_audio()
	_thud = _make_audio()
	_make_sounds()
	_rock_mesh()
	visible = false
	set_process(false)

func _hide_small_health_bar(n: Node) -> void:
	if String(n.name).begins_with(HEALTH_BAR_NAME):
		(n as Node3D).visible = false

# ---------------------------------------------------------------- model

func _build_model() -> void:
	_rig = Node3D.new()
	add_child(_rig)
	var inst := (load(MODEL) as PackedScene).instantiate() as Node3D
	_rig.add_child(MixamoModel.fit(inst, BASE_HEIGHT * boss_scale))
	for old in inst.find_children("*", "AnimationPlayer", true, false):
		old.free()
	_anim = AnimationPlayer.new()
	inst.add_child(_anim)
	_anim.add_animation_library(&"", load(CLIPS) as AnimationLibrary)
	_anim.add_animation_library(&"yeti", load(DIR + "yeti_clips.res") as AnimationLibrary)
	_skel = MixamoModel.skeleton_of(inst)
	_hand_l = MixamoModel.bone(_skel, "LeftHand")
	_hand_r = MixamoModel.bone(_skel, "RightHand")
	_head = MixamoModel.bone(_skel, "Head")
	_mesh = inst.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	_mesh.mesh = load(DIR + "yeti_body.res")
	_mesh.extra_cull_margin = 4.0
	var skin := ShaderMaterial.new()
	skin.shader = load(DIR + "yeti_skin.gdshader")
	skin.set_shader_parameter("skin_tex", load(SKIN_TEX))
	skin.set_shader_parameter("crystal_mask", load(GLOW_MASK))
	var fur := load(DIR + "yeti_fur.gdshader") as Shader
	var last: Material = skin
	for k in FUR_SHELLS:
		var m := ShaderMaterial.new()
		m.shader = fur
		m.set_shader_parameter("shell", float(k + 1) / FUR_SHELLS)
		last.next_pass = m
		last = m
	_mesh.set_surface_override_material(0, skin)
	var horn := StandardMaterial3D.new()
	horn.albedo_color = Color(0.1, 0.12, 0.16)
	horn.roughness = 0.5
	_mesh.set_surface_override_material(1, horn)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(0.45, 0.85, 1.0)
	_glow.light_energy = 0.0
	_glow.omni_range = 3.5 * boss_scale
	_glow.position = Vector3(0.0, 0.9 * boss_scale, 0.6 * boss_scale)
	add_child(_glow)
	# Breath cloud blown out with every howl.
	_breath = _particles(90, 0.9, Color(0.9, 0.97, 1.0, 0.15), 0.8, false)
	_breath.direction = Vector3(0.0, -0.05, 1.0)
	_breath.spread = 16.0
	_breath.initial_velocity_min = 7.0
	_breath.initial_velocity_max = 13.0
	_breath.gravity = Vector3(0.0, 0.4, 0.0)
	add_child(_breath)

## Effect mesh that stays put in the world while he moves.
func _flat_mesh(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

# ---------------------------------------------------------------- helpers

func _k() -> float:
	return boss_scale

func _player_ok() -> bool:
	return player != null and is_instance_valid(player) and bool(player.get("controls_enabled"))

func _flat_to_player() -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3(0.0, 0.0, 1000.0)
	var p := player.global_position - global_position
	p.y = 0.0
	return p

func _flat_gap(at: Vector3) -> float:
	return Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length()

func _forward() -> Vector3:
	return Vector3(sin(rotation.y), 0.0, cos(rotation.y))

func _angle_to(dir: Vector3) -> float:
	return wrapf(atan2(dir.x, dir.z) - rotation.y, -PI, PI)

func _face(dir: Vector3, delta: float, degrees_per_s: float) -> void:
	if dir.length_squared() > 0.0001:
		var m := deg_to_rad(degrees_per_s) * delta
		rotation.y += clampf(_angle_to(dir), -m, m)

func _play(clip: String, from_second: float = 0.0, blend: float = 0.2) -> void:
	_anim.speed_scale = 1.0
	_anim.play(StringName(clip), blend)
	_anim.seek(from_second, false)

func _keep(clip: String, speed: float) -> void:
	if _anim.current_animation != clip:
		_anim.play(StringName(clip), 0.25)
	_anim.speed_scale = speed

func _clip_t() -> float:
	return _anim.current_animation_position if _anim.current_animation != "" else 1.0e6

func _enter(s: int) -> void:
	state = s
	_t = 0.0

## True once every 1/`per_second` while the current state runs.
func _tick(delta: float, per_second: float) -> bool:
	return int(_t * per_second) != int((_t - delta) * per_second)

func _bone_pos(b: int) -> Vector3:
	return (_skel.global_transform * _skel.get_bone_global_pose(b)).origin

## Keeps a spot on the deck: inside the walls, short of the torn edge, and out of the solid debris.
func _on_deck(p: Vector3) -> Vector3:
	for pass_n in 2:
		for o: Array in obstacles:
			var d := p - (o[0] as Vector3)
			d.y = 0.0
			var r := float(o[1]) + 0.45 * _k()
			if d.length() < r:
				p += (d.normalized() if d.length() > 0.01 else Vector3.RIGHT) * (r - d.length())
		p.x = clampf(p.x, bounds.position.x, bounds.end.x)
		p.z = clampf(p.z, bounds.position.y, bounds.end.y)
	p.y = 0.0
	return p

## Straight at the player, or around the debris in between.
func _steer(to: Vector3) -> Vector3:
	var dir := to.normalized()
	for o: Array in obstacles:
		var d := (o[0] as Vector3) - position
		d.y = 0.0
		var r := float(o[1]) + 0.55 * _k()
		var along := d.dot(dir)
		if along <= 0.0 or along > to.length() or d.length() > r + 2.5:
			continue
		if (d - dir * along).length() < r:
			var tangent := Vector3(-d.z, 0.0, d.x).normalized()
			if tangent.dot(dir) < 0.0:
				tangent = -tangent
			return (tangent + dir * 0.15).normalized()
	return dir

func _lane_clear(dir: Vector3, length: float) -> bool:
	for o: Array in obstacles:
		var d := (o[0] as Vector3) - position
		d.y = 0.0
		var along := clampf(d.dot(dir), 0.0, length)
		if (d - dir * along).length() < float(o[1]) + 0.4 * _k():
			return false
	return true

# ---------------------------------------------------------------- entrance

func summon() -> void:
	if state != State.WAITING:
		return
	visible = true
	alive = true
	set_process(true)
	landing_spot = _on_deck(landing_spot)
	position = Vector3(OUTSIDE_X, OUTSIDE_Y, landing_spot.z + RUN_UP_LENGTH)
	rotation.y = PI
	_enter(State.RUN_UP)
	_play("run", 0.0, 0.0)
	_say("howl", 2.0)
	hp_changed.emit(hp, max_hp)

## Overtakes the train in the snow outside.
func _update_run_up(delta: float) -> void:
	var u := clampf(_t / 1.9, 0.0, 1.0)
	_keep("run", 1.9)
	position.z = lerpf(landing_spot.z + RUN_UP_LENGTH, landing_spot.z + 3.0, u)
	shake.emit(0.12 + 0.25 * u)
	if _tick(delta, 7.0):
		_snow_burst(position, 10, 0.6, 3.0)
	if u >= 1.0:
		_from = position
		_enter(State.LEAP_IN)
		_play("leap", 0.0, 0.15)
		_say("roar", 2.0)

func _update_leap_in(delta: float) -> void:
	var u := clampf(inverse_lerp(0.42, 1.5, _clip_t()), 0.0, 1.0)
	position = _from.lerp(landing_spot, u)
	position.y = lerpf(_from.y, 0.0, smoothstep(0.0, 0.5, u))
	_face(landing_spot - _from, delta, 260.0)
	if u < 1.0:
		return
	position = landing_spot
	_impact("slam")
	shake.emit(1.0)
	_snow_burst(position, 150, 2.2, 9.0)
	_ice_chunks(position, 34)
	_leave_snow(position, 1.5 * _k(), 14.0)
	landed.emit()
	_enter(State.ROAR)
	_hit_done = false

func _update_roar(delta: float) -> void:
	_face(_flat_to_player(), delta, 120.0)
	if not _hit_done:
		if _t > 0.75:
			_hit_done = true
			_play("roar", 0.4, 0.3)
		return
	var t := _clip_t()
	if t > 1.05 and t < 2.9:
		if not _breath.emitting:
			_say("roar", 5.0)
			_breath.emitting = true
			_frost_to = 1.0
		shake.emit(0.45)
	elif t >= 2.9:
		_breath.emitting = false
		_frost_to = 0.0
		if t >= 3.5:
			_pause = 0.8
			_enter(State.CHASE)

# ---------------------------------------------------------------- main loop

func _process(delta: float) -> void:
	_update_waves(delta)
	_update_boulders(delta)
	_frost = lerpf(_frost, _frost_to, clampf(6.0 * delta, 0.0, 1.0))
	_mesh.set_instance_shader_parameter("frost", _frost)
	_glow.light_energy = 0.5 * _frost
	_breath.global_position = _bone_pos(_head) + _forward() * 0.2 * _k()
	if not alive:
		return
	_t += delta
	_pause -= delta
	match state:
		State.RUN_UP:
			_update_run_up(delta)
		State.LEAP_IN:
			_update_leap_in(delta)
		State.ROAR:
			_update_roar(delta)
		State.CHASE:
			_update_chase(delta)
		State.SLAM:
			_update_slam(delta)
		State.BOULDERS:
			_update_throw(delta)
		State.HOWL:
			_update_howl(delta)
		State.CHARGE:
			_update_charge(delta)
		State.SWIPE:
			_update_swipe(delta)
		State.RECOVER:
			_keep("breathe", 1.4)
			_face(_flat_to_player(), delta, 50.0)
			if _t >= RECOVER_TIME:
				_pause = ATTACK_PAUSE
				_enter(State.CHASE)

func _update_chase(delta: float) -> void:
	if not _player_ok():
		_keep("breathe", 1.0)
		return
	var to := _flat_to_player()
	var dist := to.length()
	if _pause <= 0.0 and absf(rad_to_deg(_angle_to(to))) < 45.0:
		_start_attack(_pick_attack(dist))
		return
	if dist < 1.3 * _k():
		_keep("breathe", 1.3)
		_face(to, delta, 130.0)
		return
	var running := dist > 9.0
	var speed := move_speed * (2.0 if running else 1.0)
	var dir := _steer(to)
	if _pause <= 0.0:
		dir = to.normalized() # time to strike: square up to the player
	_face(dir, delta, 200.0)
	position = _on_deck(position + dir * speed * delta)
	# Feet match the deck: the walk clip covers 1.22 m/s and the run 2.2 m/s at normal size.
	_keep("run" if running else "walk", clampf(speed / ((2.2 if running else 1.22) * _k()), 0.5, 2.2))

## Any attack that fits the distance, never the same one twice in a row.
func _pick_attack(dist: float) -> String:
	var fits: Array[String] = []
	if dist < 4.6:
		fits = ["FROST SLAM", "SWIPE", "HOWLING CHARGE"]
	elif dist < 10.0:
		fits = ["FROST SLAM", "ICE BOULDERS", "HOWLING CHARGE"]
	elif dist < 18.0:
		fits = ["ICE BOULDERS", "HOWLING CHARGE"]
	else:
		fits = ["ICE BOULDERS"] # out of charging range
	if not _lane_clear(_flat_to_player().normalized(), minf(dist + 1.0, 16.0)):
		fits.erase("HOWLING CHARGE")
	if fits.size() > 1:
		fits.erase(attack_name)
	return fits.pick_random()

func _start_attack(a: String) -> void:
	attack_name = a
	_hit_done = false
	_frost_to = 1.0
	match a:
		"FROST SLAM":
			_enter(State.SLAM)
			_play("yeti/slam", 0.0, 0.15)
			_say("growl", 0.0)
			_show_circle(position + _forward() * 0.55 * _k(), 1.35 * _k(), 180.0)
		"ICE BOULDERS":
			_throws_left = BOULDER_COUNT
			_windup = THROW_WINDUP
			_enter(State.BOULDERS)
			_next_throw()
		"HOWLING CHARGE":
			_enter(State.HOWL)
			_play("roar", 0.75, 0.2)
			_say("howl", 4.0)
			_breath.emitting = true
			_aim_charge()
		"SWIPE":
			_enter(State.SWIPE)
			_play("swipe", 0.0, 0.15)
			_say("growl", 0.0)
			_show_circle(position, 1.85 * _k(), SWIPE_HALF_ANGLE)
	attack_started.emit(a)

func _recover() -> void:
	_mark.visible = false
	_breath.emitting = false
	_frost_to = 0.0
	_enter(State.RECOVER)

# ---------------------------------------------------------------- deck markers

func _show_circle(at: Vector3, radius: float, half_deg: float) -> void:
	_mark_mat.set_shader_parameter("shape", 0)
	_mark_mat.set_shader_parameter("half_angle", deg_to_rad(half_deg) if half_deg < 179.0 else 4.0)
	_mark_mat.set_shader_parameter("fill", 0.0)
	_mark.global_rotation = Vector3(0.0, rotation.y, 0.0)
	_mark.scale = Vector3(radius, 1.0, radius)
	_mark.global_position = Vector3(at.x, 0.07, at.z)
	_mark.visible = true

func _fill(v: float) -> void:
	_mark_mat.set_shader_parameter("fill", clampf(v, 0.0, 1.0))

# ---------------------------------------------------------------- FROST SLAM

func _update_slam(delta: float) -> void:
	var t := _clip_t()
	_anim.speed_scale = SLAM_TOP / SLAM_WINDUP if t < SLAM_TOP else 1.0
	if _hit_done:
		if t >= 2.7:
			_recover()
		return
	_fill(_t / (SLAM_WINDUP + SLAM_HIT - SLAM_TOP))
	if t < SLAM_TOP:
		_face(_flat_to_player(), delta, 110.0)
	var at := position + _forward() * 0.55 * _k()
	_mark.global_position = Vector3(at.x, 0.07, at.z)
	if t >= SLAM_HIT:
		_hit_done = true
		_mark.visible = false
		_impact("slam")
		shake.emit(0.8)
		_snow_burst(at, 90, 1.2 * _k(), 7.0)
		_ice_chunks(at, 24)
		_leave_snow(at, 1.0 * _k(), 8.0)
		_start_wave(at)

func _start_wave(at: Vector3) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load(DIR + "frost_wave.gdshader")
	var cm := CylinderMesh.new()
	cm.top_radius = 1.04
	cm.bottom_radius = 1.0
	cm.height = 1.0
	cm.radial_segments = 72
	cm.cap_top = false
	cm.cap_bottom = false
	var ring := _flat_mesh(cm, mat)
	ring.global_position = Vector3(at.x, WAVE_HEIGHT * 0.7, at.z)
	# The blow itself covers the marked circle, then the ring runs on.
	var w := {"node": ring, "mat": mat, "r": 0.4 * _k(), "hit": false}
	_waves.append(w)
	if _player_ok() and _flat_gap(at) <= 1.35 * _k() and player.global_position.y < 1.0:
		w.hit = true
		hit_player.emit(self, slam_damage)

func _update_waves(delta: float) -> void:
	for i in range(_waves.size() - 1, -1, -1):
		var w := _waves[i]
		var r := float(w.r) + WAVE_SPEED * delta
		w.r = r
		var node: MeshInstance3D = w.node
		node.scale = Vector3(r, WAVE_HEIGHT * 1.4, r)
		(w.mat as ShaderMaterial).set_shader_parameter("strength", clampf((WAVE_REACH - r) / 3.0, 0.0, 1.0))
		if not w.hit and alive and _player_ok() and absf(_flat_gap(node.global_position) - r) < 0.45:
			# Standing on a crate is no jump: only being in the air clears the ring.
			var grounded := player is CharacterBody3D and (player as CharacterBody3D).is_on_floor()
			if grounded or player.global_position.y < 0.3:
				w.hit = true
				hit_player.emit(self, slam_damage)
		if r >= WAVE_REACH:
			node.queue_free()
			_waves.remove_at(i)

# ---------------------------------------------------------------- ICE BOULDERS

func _next_throw() -> void:
	_throws_left -= 1
	_t = 0.0
	_hit_done = false
	_play("yeti/slam", 0.25, 0.15)
	_say("growl", -2.0)
	_held = MeshInstance3D.new()
	_held.mesh = _rock_mesh()
	_held.top_level = true
	add_child(_held)
	_held.rotation = Vector3(randf() * TAU, randf() * TAU, 0.0)
	_held.scale = Vector3.ONE * 0.01

func _update_throw(delta: float) -> void:
	var t := _clip_t()
	_anim.speed_scale = (SLAM_TOP - 0.25) / _windup if t < SLAM_TOP else 0.9
	if _hit_done:
		if t < 1.95:
			return
		if _throws_left > 0 and _player_ok():
			_windup = THROW_WINDUP * 0.8
			_next_throw()
		else:
			_recover()
		return
	_face(_flat_to_player(), delta, 160.0)
	var grow := clampf(_t / (_windup * 0.6), 0.01, 1.0)
	_held.scale = Vector3.ONE * grow
	_held.global_position = (_bone_pos(_hand_l) + _bone_pos(_hand_r)) * 0.5 + (Vector3.UP * 0.4 + _forward() * 0.2) * grow
	if grow < 1.0 and _tick(delta, 20.0):
		_snow_burst(position + _forward() * 0.6 * _k(), 5, 0.6, 2.5)
	if t >= THROW_AT:
		_hit_done = true
		_throw()

func _throw() -> void:
	_impact("whoosh")
	var goal := position + _forward() * 8.0
	if player != null and is_instance_valid(player):
		goal = player.global_position
		if player is CharacterBody3D: # leads a running player a little
			goal += (player as CharacterBody3D).velocity * 0.3
	goal = Vector3(clampf(goal.x, bounds.position.x - 1.5, bounds.end.x + 1.2), 0.0, clampf(goal.z, bounds.position.y, bounds.end.y + 2.0))
	var mat := _mark_mat.duplicate() as ShaderMaterial
	mat.set_shader_parameter("shape", 0)
	mat.set_shader_parameter("half_angle", 4.0)
	mat.set_shader_parameter("fill", 0.0)
	var ring := _flat_mesh(_mark.mesh, mat)
	ring.global_position = goal + Vector3(0.0, 0.08, 0.0)
	ring.scale = Vector3(BOULDER_BLAST, 1.0, BOULDER_BLAST)
	_boulders.append({"node": _held, "ring": ring, "mat": mat, "from": _held.global_position, "to": goal, "t": 0.0,
		"spin": Vector3(randf_range(4.0, 8.0), randf_range(-3.0, 3.0), 0.0)})
	_held = null

func _update_boulders(delta: float) -> void:
	for i in range(_boulders.size() - 1, -1, -1):
		var b := _boulders[i]
		b.t = float(b.t) + delta
		var u := clampf(float(b.t) / BOULDER_FLIGHT, 0.0, 1.0)
		var node: MeshInstance3D = b.node
		var p := (b.from as Vector3).lerp((b.to as Vector3) + Vector3(0.0, 0.5, 0.0), u)
		p.y += 4.0 * u * (1.0 - u)
		node.global_position = p
		node.rotation += (b.spin as Vector3) * delta
		(b.mat as ShaderMaterial).set_shader_parameter("fill", u)
		if u < 1.0:
			continue
		var at: Vector3 = b.to
		node.queue_free()
		(b.ring as Node).queue_free()
		_boulders.remove_at(i)
		_impact_at(at)
		_snow_burst(at, 70, BOULDER_BLAST * 0.7, 7.0)
		_ice_chunks(at, 22)
		_leave_snow(at, BOULDER_BLAST * 0.8, 7.0)
		if alive and _player_ok():
			shake.emit(clampf(0.75 - _flat_gap(at) * 0.05, 0.15, 0.7))
			if _flat_gap(at) <= BOULDER_BLAST and player.global_position.y < 2.2:
				hit_player.emit(self, boulder_damage)

## Lumpy snow boulder with blue ice showing through, about 0.75 m in radius.
static func _rock_mesh() -> ArrayMesh:
	if _boulder_mesh != null:
		return _boulder_mesh
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 40
	ball.rings = 22
	var arr := ball.get_mesh_arrays()
	var big := FastNoiseLite.new()
	big.seed = 7
	big.frequency = 0.75
	var small := FastNoiseLite.new()
	small.seed = 11
	small.frequency = 2.6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i: int in arr[Mesh.ARRAY_INDEX]:
		var d := vs[i].normalized()
		var lump := big.get_noise_3dv(d * 1.4)
		var fine := small.get_noise_3dv(d)
		st.set_smooth_group(0)
		st.set_color(Color(0.36, 0.62, 0.86).lerp(Color(0.95, 0.98, 1.0), smoothstep(-0.2, 0.08, lump + fine * 0.5)))
		st.add_vertex(d * 0.75 * (1.0 + lump * 0.5 + fine * 0.16))
	st.generate_normals()
	st.index()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.75
	m.rim_enabled = true
	m.rim = 0.4
	st.set_material(m)
	_boulder_mesh = st.commit()
	return _boulder_mesh

# ---------------------------------------------------------------- HOWLING CHARGE

func _aim_charge() -> void:
	var to := _flat_to_player()
	_charge_dir = to.normalized() if to.length() > 0.1 else _forward()
	# The lane ends where the deck does.
	var want := clampf(to.length() + 4.5, 9.0, 22.0)
	_charge_left = 0.5
	while _charge_left < want:
		var p := position + _charge_dir * (_charge_left + 0.25)
		if not bounds.has_point(Vector2(p.x, p.z)):
			break
		_charge_left += 0.25
	var length := _charge_left + CHARGE_HALF_WIDTH
	var mid := position + _charge_dir * length * 0.5
	_mark_mat.set_shader_parameter("shape", 1)
	_mark_mat.set_shader_parameter("lane_length", length)
	_mark.global_rotation = Vector3(0.0, atan2(_charge_dir.x, _charge_dir.z), 0.0)
	_mark.scale = Vector3(CHARGE_HALF_WIDTH, 1.0, length * 0.5)
	_mark.global_position = Vector3(mid.x, 0.07, mid.z)
	_mark.visible = true

func _update_howl(delta: float) -> void:
	_fill(_t / HOWL_TIME)
	shake.emit(0.22)
	# He keeps aiming for the first part, then the lane is locked: that is the moment to get out of it.
	if _t < HOWL_TIME * 0.6:
		_face(_flat_to_player(), delta, 220.0)
		_aim_charge()
	else:
		_face(_charge_dir, delta, 320.0)
	if _t >= HOWL_TIME:
		_breath.emitting = false
		_mark.visible = false
		_hit_done = false
		_enter(State.CHARGE)
		_say("roar", 2.0)

func _update_charge(delta: float) -> void:
	_keep("run", 2.6)
	_face(_charge_dir, delta, 500.0)
	var step := minf(CHARGE_SPEED * delta, _charge_left)
	position = _on_deck(position + _charge_dir * step)
	_charge_left -= step
	if _tick(delta, 9.0):
		_snow_burst(position, 14, 0.9, 4.0)
		shake.emit(0.3)
	if not _hit_done and _player_ok() and _flat_to_player().length() < CHARGE_HALF_WIDTH + 0.2 and player.global_position.y < 2.4:
		_hit_done = true
		hit_player.emit(self, charge_damage)
	if _charge_left <= 0.01:
		_impact("slam")
		_snow_burst(position + _forward() * 0.5 * _k(), 50, 1.4, 6.0)
		shake.emit(0.45)
		_recover()

# ---------------------------------------------------------------- SWIPE

func _update_swipe(delta: float) -> void:
	var t := _clip_t()
	_anim.speed_scale = SWIPE_FAST / SWIPE_WINDUP if t < SWIPE_FAST else 1.0
	if _hit_done:
		if t >= 2.1:
			_recover()
		return
	_fill(_t / (SWIPE_WINDUP + SWIPE_HIT - SWIPE_FAST))
	if t < SWIPE_FAST:
		_face(_flat_to_player(), delta, 120.0)
		_mark.rotation = Vector3(0.0, rotation.y, 0.0)
	if t >= SWIPE_HIT:
		_hit_done = true
		_mark.visible = false
		_impact("whoosh")
		var to := _flat_to_player()
		var in_arc := to.length() < 1.0 or absf(rad_to_deg(_angle_to(to))) <= SWIPE_HALF_ANGLE
		if _player_ok() and to.length() <= 1.85 * _k() and in_arc and player.global_position.y < 2.4:
			hit_player.emit(self, charge_damage)
		_snow_burst(position + _forward() * 1.1 * _k() + Vector3(0.0, 0.9, 0.0), 26, 1.4, 5.0)

# ---------------------------------------------------------------- effects

static func _soft_dot() -> GradientTexture2D:
	if _soft == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
	return _soft

func _particles(n: int, life: float, col: Color, size: float, burst: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = burst
	p.explosiveness = 0.95 if burst else 0.0
	p.amount = n
	p.lifetime = life
	p.local_coords = false
	p.scale_amount_min = 0.35
	p.scale_amount_max = 1.2
	p.damping_min = 1.5
	p.damping_max = 3.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var g := Gradient.new()
	g.colors = PackedColorArray([col, Color(col.r, col.g, col.b, 0.0)])
	p.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_dot()
	q.material = m
	p.mesh = q
	return p

func _launch(p: CPUParticles3D, at: Vector3) -> void:
	p.top_level = true
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.5).timeout.connect(p.queue_free)

## A drifting cloud with bright flakes flying out of it.
func _snow_burst(at: Vector3, n: int, radius: float, speed: float) -> void:
	for flakes: bool in [false, true]:
		var p := _particles(n if flakes else maxi(n / 3, 3), 1.1 if flakes else 1.4, Color(1.0, 1.0, 1.0, 0.95) if flakes else Color(0.86, 0.93, 1.0, 0.4), 0.13 if flakes else 1.5, true)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		p.emission_ring_axis = Vector3.UP
		p.emission_ring_radius = radius
		p.emission_ring_inner_radius = radius * 0.2
		p.emission_ring_height = 0.1
		p.direction = Vector3.UP
		p.spread = 65.0 if flakes else 85.0
		p.initial_velocity_min = speed * 0.35
		p.initial_velocity_max = speed if flakes else speed * 0.5
		p.gravity = Vector3(0.0, -9.0 if flakes else 0.3, 0.0)
		_launch(p, at + Vector3(0.0, 0.2, 0.0))

func _ice_chunks(at: Vector3, n: int) -> void:
	var p := _particles(n, 1.1, Color.WHITE, 1.0, true)
	var b := PrismMesh.new()
	b.size = Vector3(0.22, 0.3, 0.18)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.84, 1.0)
	m.roughness = 0.15
	m.emission_enabled = true
	m.emission = Color(0.2, 0.5, 0.7)
	m.emission_energy_multiplier = 0.4
	b.material = m
	p.mesh = b
	p.direction = Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 8.5
	p.gravity = Vector3(0.0, -16.0, 0.0)
	p.damping_min = 0.0
	p.damping_max = 0.0
	p.angle_max = 360.0
	_launch(p, at + Vector3(0.0, 0.2, 0.0))

## Patch of snow left on the deck; shrinks away after `life` seconds (0 = stays).
func _leave_snow(at: Vector3, radius: float, life: float) -> void:
	var host := get_parent() as Node3D
	if host == null:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.9, 0.95, 1.0)
	mat.roughness = 0.95
	var pile := Node3D.new()
	host.add_child(pile)
	pile.global_position = Vector3(at.x, 0.0, at.z)
	for i in 6:
		var mi := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = radius * randf_range(0.3, 0.55)
		s.height = s.radius * 0.3
		mi.mesh = s
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := TAU * i / 6.0 + randf()
		mi.position = Vector3(cos(a), 0.0, sin(a)) * radius * randf_range(0.2, 0.7)
		pile.add_child(mi)
	pile.scale = Vector3(0.3, 0.3, 0.3)
	var tw := pile.create_tween()
	tw.tween_property(pile, "scale", Vector3.ONE, 0.25).set_ease(Tween.EASE_OUT)
	if life > 0.0:
		tw.tween_interval(life)
		tw.tween_property(pile, "scale", Vector3(0.8, 0.01, 0.8), 2.0)
		tw.tween_callback(pile.queue_free)

# ---------------------------------------------------------------- sound (synthesised)

func _make_audio() -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.unit_size = 18.0
	a.max_distance = 110.0
	a.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	a.position.y = boss_scale
	add_child(a)
	return a

## f0 -> f1 over `dur` seconds; noise = breath / rubble, rasp = throat, wail = slow pitch swing of a howl.
static func _tone(f0: float, f1: float, dur: float, noise: float, rasp: float, wail: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph := 0.0
	var low := 0.0
	for i in n:
		var u := float(i) / n
		ph += TAU * lerpf(f0, f1, u) * (1.0 + wail * sin(u * PI) + 0.05 * sin(u * dur * 31.0)) / rate
		low = lerpf(low, randf() * 2.0 - 1.0, 0.14)
		var env := minf(u * 12.0, 1.0) * pow(1.0 - u, 0.8)
		var v := (sin(ph) + 0.6 * sin(ph * 2.02) + 0.35 * sin(ph * 2.97)) * (1.0 - rasp * 0.4 * (1.0 + sin(ph * 0.25))) * 0.4 + low * noise * 1.7
		data.encode_s16(i * 2, int(clampf(tanh(v * 1.6) * env, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

func _make_sounds() -> void:
	if not _snd.is_empty() or DisplayServer.get_name() == "headless":
		return
	_snd = {
		"roar": _tone(140.0, 66.0, 2.2, 0.6, 0.9, 0.3), "howl": _tone(210.0, 180.0, 1.9, 0.5, 0.35, 0.9),
		"growl": _tone(88.0, 104.0, 0.7, 0.4, 0.9, 0.0), "slam": _tone(72.0, 26.0, 1.0, 1.0, 0.1, 0.0),
		"whoosh": _tone(170.0, 60.0, 0.35, 1.0, 0.0, 0.0),
	}

func _emit_sound(a: AudioStreamPlayer3D, what: String, db: float) -> void:
	if _snd.is_empty():
		return
	a.stream = _snd[what]
	a.volume_db = db - 6.0 # mix pass 2026-12-14: 6 dB trim (roars clipped up close)
	a.pitch_scale = randf_range(0.94, 1.06)
	a.play()

func _say(what: String, db: float) -> void:
	_emit_sound(_voice, what, db)

func _impact(what: String) -> void:
	_emit_sound(_thud, what, 4.0 if what == "slam" else -2.0)

func _impact_at(at: Vector3) -> void:
	var a := _make_audio()
	a.top_level = true
	a.global_position = at
	_emit_sound(a, "slam", 0.0)
	get_tree().create_timer(1.4).timeout.connect(a.queue_free)

# ---------------------------------------------------------------- damage

## He is far wider and taller than a crawler: blades connect with the side of him nearest the player, at sword height.
func get_hit_center() -> Vector3:
	var to := _flat_to_player()
	return global_position + to.normalized() * minf(0.42 * _k(), to.length()) + Vector3(0.0, 1.2, 0.0)

func take_hit(damage: float) -> void:
	if not alive or state == State.RUN_UP or state == State.LEAP_IN:
		return
	hp = maxf(hp - damage, 0.0)
	hp_changed.emit(hp, max_hp)
	var p := _particles(16, 0.6, Color(1.0, 1.0, 1.0, 0.95), 0.12, true)
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0.0, -7.0, 0.0)
	_launch(p, get_hit_center())
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_method(_set_look.bind("flash"), 0.7, 0.0, 0.22)
	if hp <= 0.0:
		_die()

func _set_look(v: float, what: String) -> void:
	_mesh.set_instance_shader_parameter(what, v)

## Topples over backwards, then crumbles into the snow he came from.
func _die() -> void:
	alive = false
	state = State.DEAD
	remove_from_group("blade_target")
	_mark.visible = false
	_breath.emitting = false
	_frost_to = 0.0
	if _held != null:
		_held.queue_free()
		_held = null
	for b in _boulders:
		(b.node as Node).queue_free()
		(b.ring as Node).queue_free()
	_boulders.clear()
	for w in _waves:
		(w.node as Node).queue_free()
	_waves.clear()
	_play("dying")
	_say("howl", 4.0)
	shake.emit(0.5)
	defeated.emit(self)
	var tw := create_tween()
	tw.tween_interval(2.3)
	tw.tween_callback(_impact.bind("slam"))
	tw.tween_callback(shake.emit.bind(0.8))
	tw.tween_callback(_snow_burst.bind(position, 80, 1.2 * _k(), 5.0))
	tw.tween_interval(1.2)
	tw.tween_callback(_leave_snow.bind(position, 1.15 * _k(), 0.0))
	tw.tween_callback(_snow_burst.bind(position, 120, 1.1 * _k(), 4.0))
	tw.tween_method(_set_look.bind("melt"), 0.0, 1.0, 1.6)
	tw.tween_callback(_rig.hide)
	tw.tween_interval(1.5)
	tw.tween_callback(queue_free)
