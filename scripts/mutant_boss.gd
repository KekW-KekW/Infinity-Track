extends Node3D
## THE MUTANT: boss of the Lost City (lost_city_car_1). Mixamo's "Mutant" at giant size with glowing crystals, driven by all 18 of
## Mixamo's Mutant clips (assets/enemies/mutant/mutant_clips.res, built by scripts/tools/build_mutant_boss.gd):
##   asleep      breathe, stretch, stretch_long        waking up   roar            half health   flex (then faster)
##   chasing     walk (near), run (far)                turning     turn_r45, turn_r90, step_r45, step_l45
##   PUNCH       punch twice, wedge marker             SWIPE       swipe, wide wedge marker
##   COMBO       punch, punch, swipe                   SKYFALL     leap (or leap_ready into a swipe once enraged), circle marker
##   STOMP       jump, then a shockwave to jump over   hop         short jump back out of reach, or over something in his way
##   GRAB SLAM   flex (arms wide, then snatch), roar (lifts the player to his face), leap (carries them up, smashes them down)
## Contract like the other bosses: joins "blade_target" (alive / get_hit_center() / take_hit()), emits defeated, hit_player(source,
## fraction), hp_changed, attack_started. The car pushes the tunables in before add_child and turns hits into damage.

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D, damage_fraction: float)
signal hp_changed(hp: float, max_hp: float)
signal attack_started(attack_name: String)
signal woke_up
signal grabbed(source: Node3D)
signal slammed(source: Node3D) ## the player just hit the road; the car deals the damage and shakes the camera

enum State { SLEEP, ROAR, CHASE, TURN, ATTACK, RECOVER, ENRAGE, HOP, DEAD, GRAB, HOLD, SLAM, DROP }

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const Nav := preload("res://scripts/lost_city_nav.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const MODEL := "res://animations/mixamo/mutant/Mutant.fbx"
const CLIPS := "res://assets/enemies/mutant/mutant_clips.res"
const CRYSTALS := "res://assets/enemies/mutant/mutant_crystals.png"
const TELEGRAPH := "res://assets/lost_city/shaders/telegraph.gdshader"
const GRIME := "res://assets/lost_city/tex/grime.png"
const CYAN := Color(0.25, 0.95, 1.0)
const BASE_HEIGHT := 1.75 ## height in metres at mutant_boss_scale 1 (a normal zombie)

## One swing: clip, second of the clip the blow lands, seconds of wind-up before the fast part, second the fast part starts,
## marker ("wedge", "circle", "wave"), reach in metres at boss scale 1, half angle in degrees, damage fraction, second to cut to the next.
const SWINGS := {
	"jab": {"clip": "punch", "hit": 0.30, "wind": 0.55, "fast": 0.17, "mark": "wedge", "reach": 1.4, "half": 48.0, "frac": 0.8, "end": 0.8},
	"swipe": {"clip": "swipe", "hit": 1.22, "wind": 0.80, "fast": 0.86, "mark": "wedge", "reach": 1.85, "half": 82.0, "frac": 1.0, "end": 2.2},
	"skyfall": {"clip": "leap", "hit": 1.50, "wind": 0.60, "fast": 0.40, "mark": "circle", "reach": 1.6, "half": 180.0, "frac": 1.25, "end": 3.0},
	"skyfall_on": {"clip": "leap_ready", "hit": 1.50, "wind": 0.50, "fast": 0.40, "mark": "circle", "reach": 1.6, "half": 180.0, "frac": 1.25, "end": 2.9},
	"stomp": {"clip": "stomp", "hit": 2.02, "wind": 0.75, "fast": 1.02, "mark": "wave", "reach": 5.2, "half": 180.0, "frac": 0.9, "end": 2.9},
}
const ATTACKS := {
	"PUNCH": ["jab", "jab"],
	"SWIPE": ["swipe"],
	"COMBO": ["jab", "jab", "swipe"],
	"STOMP": ["stomp"],
	"SKYFALL": ["skyfall"],
	"SKYFALL COMBO": ["skyfall_on", "swipe"],
}

## Grab & Ground Slam. Each phase lists the clip to use and its stand-ins; the first one in the clip library is played.
## Reach: plays from -> wide (the readable wind-up), then wide -> hit at full speed, where the hands close.
const GRAB_REACH := [
	{"clip": "flex", "from": 1.45, "wide": 1.95, "hit": 2.2, "end": 2.75},
	{"clip": "swipe", "from": 0.3, "wide": 0.9, "hit": 1.25, "end": 2.2},
	{"clip": "punch", "from": 0.0, "wide": 0.17, "hit": 0.3, "end": 0.9},
]
## Lift: from -> to is stretched over the hold; the right hand scoops up, then brings the player to his roaring face.
const GRAB_LIFT := [
	{"clip": "roar", "from": 0.72, "to": 1.95},
	{"clip": "flex", "from": 2.2, "to": 3.6},
	{"clip": "breathe", "from": 0.0, "to": 1.2},
]
## Slam: hands go up, come down on the road at "hit", and he is back on his feet at "end". "air" squashes the clip's jump height.
const GRAB_SLAM := [
	{"clip": "leap", "from": 0.12, "hit": 1.66, "end": 2.9, "air": 0.45},
	{"clip": "leap_ready", "from": 0.12, "hit": 1.66, "end": 2.6, "air": 0.45},
	{"clip": "stomp", "from": 0.9, "hit": 2.04, "end": 2.9, "air": 1.0},
	{"clip": "swipe", "from": 0.3, "hit": 1.36, "end": 2.2, "air": 1.0},
]
const GRAB_WIND := 0.95 ## seconds of warning before the hands close
const GRAB_HALF := 50.0 ## half angle of the grab marker in degrees
const BODY_MID := 1.05 ## middle of the player's body above their feet: what the hand closes on
const DOWN_TIME := 0.45 ## seconds the player lies on the road after the slam
const GET_UP_TIME := 0.55
const GRACE := 1.3 ## seconds nothing can hurt the player after getting up

var player: Node3D
var nav: Nav
var player_nav: Nav ## walkable ground for someone the player's size: where they are put down
var enemy_element: String = "Earth"
var max_hp: float = 45.0
var hp: float = 45.0
var alive: bool = true
var boss_scale: float = 2.2
var move_speed: float = 2.6
var attack_cooldown: float = 1.4
var wake_range: float = 22.0
var grab_range: float = 3.4
var grab_hold_duration: float = 0.9
var slam_cooldown: float = 9.0

var state: int = State.SLEEP
var attack_name: String = ""
var enraged: bool = false

var _t: float = 0.0
var _cool: float = 0.0
var _rig: Node3D
var _anim: AnimationPlayer
var _mats: Array[StandardMaterial3D] = []
var _overlay: StandardMaterial3D
var _flash_tween: Tween
var _glow: OmniLight3D
var _power: float = 1.0
var _power_to: float = 1.0
var _last_pos: Vector3
var _steer_t: float = 0.0
var _steer := Vector3.ZERO
var _blocked_t: float = 0.0
var _idle_next: float = 5.0
# current attack
var _queue: Array = []
var _swing: Dictionary = {}
var _swing_key: String = ""
var _hit_done: bool = false
var _mark: MeshInstance3D
var _mark_mat: ShaderMaterial
var _leap_from := Vector3.ZERO
var _leap_to := Vector3.ZERO
var _aim := Vector3.ZERO
var _bag: Array = []
# current turn / hop
var _turn_from: float = 0.0
var _turn_by: float = 0.0
var _turn_win: Array = []
var _hop_from := Vector3.ZERO
var _hop_to := Vector3.ZERO
var _waves: Array[Dictionary] = []
# current grab
var _grab_cool: float = 5.0
var _grab: Dictionary = {}
var _holding: bool = false ## the player's controls are off and their model hangs from his hand
var _down: bool = false ## slammed: lying on the road, then getting up
var _down_t: float = 0.0
var _spot_from := Vector3.ZERO
var _spot := Vector3.ZERO
var _held_t: float = 0.0
var _held_yaw: float = 0.0
var _held_cam := {}
var _skel: Skeleton3D
var _palm: int = -1
var _palm_l: int = -1
var _hips: int = -1
var _audio: AudioStreamPlayer3D
static var _snd: Dictionary = {}

func _ready() -> void:
	add_to_group("blade_target")
	# Body collision (enemy_body.gd): a solid, unpushable body sized from the model; minions slide round it.
	preload("res://scripts/enemy_body.gd").register(self, {"pinned": true})
	hp = max_hp
	_last_pos = position
	_build_model()
	_mark_mat = ShaderMaterial.new()
	_mark_mat.shader = load(TELEGRAPH)
	_mark_mat.set_shader_parameter("grime", load(GRIME))
	_mark = _disc(_mark_mat)
	_mark.visible = false
	_audio = AudioStreamPlayer3D.new()
	_audio.unit_size = 16.0
	_audio.max_distance = 90.0
	_audio.position.y = boss_scale
	add_child(_audio)
	_play("breathe", 1.0, 0.0)
	_set_power(0.35, true)
	hp_changed.emit(hp, max_hp)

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
	_skel = MixamoModel.skeleton_of(_rig)
	if _skel != null:
		_hips = MixamoModel.bone(_skel, "Hips")
		for n in ["RightHandIndex1", "RightHand", "RightForeArm"]:
			if _palm < 0:
				_palm = MixamoModel.bone(_skel, n)
		_palm_l = MixamoModel.bone(_skel, "LeftHand")
	_overlay = StandardMaterial3D.new()
	_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_overlay.albedo_color = Color(0, 0, 0, 0)
	_mats = MixamoModel.own_materials(inst)
	var mask := load(CRYSTALS) as Texture2D
	for m in _mats:
		m.roughness = 0.62
		m.metallic = 0.0
		m.metallic_specular = 0.45
		m.emission_enabled = true
		m.emission = CYAN
		m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		m.emission_texture = mask
		m.rim_enabled = true
		m.rim = 0.35
		m.rim_tint = 0.4
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		mi.extra_cull_margin = 6.0
		mi.material_overlay = _overlay
	# The crystals light the street around him.
	_glow = OmniLight3D.new()
	_glow.light_color = Color(0.25, 0.85, 1.0)
	_glow.omni_range = 4.2 * boss_scale
	_glow.omni_attenuation = 1.3
	_glow.position = Vector3(0.0, 0.85 * boss_scale, 0.45 * boss_scale)
	add_child(_glow)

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

func _forward() -> Vector3:
	return Vector3(sin(rotation.y), 0.0, cos(rotation.y))

func _angle_to(dir: Vector3) -> float:
	return wrapf(atan2(dir.x, dir.z) - rotation.y, -PI, PI)

func _face(dir: Vector3, delta: float, degrees_per_s: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	var a := _angle_to(dir)
	var m := deg_to_rad(degrees_per_s) * delta
	rotation.y += clampf(a, -m, m)

func _play(clip: String, speed: float = 1.0, blend: float = 0.2) -> void:
	_anim.speed_scale = 1.0
	_anim.play(StringName(clip), blend, speed)
	_anim.seek(0.0, false)

func _keep(clip: String, speed: float) -> void:
	if _anim.current_animation != clip:
		_anim.speed_scale = 1.0
		_anim.play(StringName(clip), 0.25, 1.0)
	_anim.speed_scale = speed

func _clip_t() -> float:
	return _anim.current_animation_position if _anim.current_animation != "" else 1.0e6

func _place(p: Vector3) -> void:
	position = nav.slide(_last_pos, p) if nav != null else p
	if nav != null:
		position.y = lerpf(_last_pos.y, nav.ground(position), 0.2)
	_last_pos = position

func _set_power(v: float, now: bool = false) -> void:
	_power_to = v
	if now:
		_power = v

func _disc(mat: ShaderMaterial) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	mi.mesh = pm
	mi.material_override = mat
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

# ---------------------------------------------------------------- main loop

func _process(delta: float) -> void:
	_update_waves(delta)
	_power = lerpf(_power, _power_to, clampf(5.0 * delta, 0.0, 1.0))
	var pulse := _power * (1.0 + 0.16 * sin(Time.get_ticks_msec() * 0.0045))
	for m in _mats:
		m.emission_energy_multiplier = 1.5 * pulse
	_glow.light_energy = 1.5 * pulse
	if not alive:
		return
	_t += delta
	_cool -= delta
	_grab_cool -= delta
	_update_down(delta)
	match state:
		State.SLEEP:
			_update_sleep()
		State.ROAR:
			_face(_flat_to_player(), delta, 70.0)
			if _clip_t() >= 4.9:
				_enter(State.CHASE)
		State.ENRAGE:
			_face(_flat_to_player(), delta, 60.0)
			if _clip_t() >= 4.3:
				_set_power(1.7)
				_enter(State.CHASE)
		State.CHASE:
			_update_chase(delta)
		State.TURN:
			_update_turn()
		State.ATTACK:
			_update_attack(delta)
		State.HOP:
			_update_hop()
		State.GRAB:
			_update_grab(delta)
		State.HOLD:
			_update_hold(delta)
		State.SLAM:
			_update_slam(delta)
		State.DROP:
			_enter(State.CHASE)
		State.RECOVER:
			_keep("breathe", 1.5)
			_face(_flat_to_player(), delta, 45.0)
			if _t >= (0.45 if enraged else 0.75):
				_enter(State.CHASE)

func _enter(s: int) -> void:
	state = s
	_t = 0.0
	_blocked_t = 0.0

func _update_sleep() -> void:
	if _player_ok() and _flat_to_player().length() < wake_range:
		wake()
		return
	# Breathing, now and then a stretch.
	if _t >= _idle_next:
		_t = 0.0
		if _anim.current_animation == "breathe":
			var clip := "stretch" if randf() < 0.5 else "stretch_long"
			_play(clip, 1.0, 0.3)
			_idle_next = _anim.current_animation_length - 0.3
		else:
			_play("breathe", 1.0, 0.3)
			_idle_next = randf_range(4.0, 9.0)

func wake() -> void:
	if state != State.SLEEP or not alive:
		return
	_enter(State.ROAR)
	_play("roar", 1.35, 0.3)
	_set_power(1.25)
	_sfx("roar")
	woke_up.emit()

## Walks or runs after the player, turning on the spot first when he is facing the wrong way, and picks the next attack.
func _update_chase(delta: float) -> void:
	if not _player_ok():
		_keep("breathe", 1.0)
		return
	var to := _flat_to_player()
	var dist := to.length()
	if hp <= max_hp * 0.5 and not enraged:
		enraged = true
		_enter(State.ENRAGE)
		_play("flex", 1.45, 0.25)
		_set_power(2.4)
		_sfx("roar")
		attack_started.emit("ENRAGED")
		return
	# Spots he is too big to walk to are no hiding place: he swings over barriers and leaps over wrecks.
	var clear := nav == null or nav.clear(global_position, player.global_position)
	var ang := rad_to_deg(_angle_to(to))
	if absf(ang) > 42.0 and dist < 12.0 and _t < 0.3:
		_start_turn(ang)
		return
	var close := 1.35 * _k()
	if _cool <= 0.0 and _grab_cool <= 0.0 and clear and absf(ang) < 35.0 and dist < grab_range:
		_start_grab()
		return
	if _cool <= 0.0 and absf(ang) < 40.0:
		if dist < close + 0.6:
			_start_attack(_next_attack())
			return
		if dist > (2.4 if clear else 1.7) * _k() and dist < 6.5 * _k() and _t > 0.5:
			_start_attack("SKYFALL COMBO" if enraged and randf() < 0.6 else "SKYFALL")
			return
	if dist < close or (not clear and dist < close + 0.6):
		_keep("breathe", 1.3)
		_face(to, delta, 120.0)
		return
	_steer_t -= delta
	if _steer_t <= 0.0:
		_steer_t = 0.25
		_steer = nav.dir_to(global_position, player.global_position) if nav != null else to.normalized()
	var running := dist > 3.2 * _k()
	var speed := move_speed * (2.0 if running else 1.0) * (1.2 if enraged else 1.0)
	_face(_steer, delta, 200.0)
	var before := position
	_place(position + _steer * speed * delta)
	# Feet match the ground: Mixamo's walk covers 1.22 m/s and the run 2.2 m/s at normal size.
	_keep("run" if running else "walk", clampf(speed / ((2.2 if running else 1.22) * _k()), 0.5, 2.0))
	# Wedged behind something: jump over it.
	_blocked_t = _blocked_t + delta if before.distance_to(position) < speed * delta * 0.3 else 0.0
	if _blocked_t > 0.7 and nav != null:
		_start_hop(nav.nearest_free(position + to.normalized() * minf(dist - close, 3.2 * _k())))

## Deals every melee attack once before repeating any.
func _next_attack() -> String:
	if _bag.is_empty():
		_bag = ["COMBO", "SWIPE", "PUNCH", "STOMP"]
		_bag.shuffle()
		if _bag[0] == attack_name:
			_bag.push_back(_bag.pop_front())
	return _bag.pop_front()

# ---------------------------------------------------------------- turning / hopping

func _start_turn(degrees: float) -> void:
	_enter(State.TURN)
	_turn_from = rotation.y
	_turn_by = deg_to_rad(degrees)
	var clip := "step_l45"
	if degrees < 0.0:
		clip = "turn_r90" if degrees < -70.0 else ("turn_r45" if randf() < 0.5 else "step_r45")
	_play(clip, 2.1 if clip.begins_with("turn") else 1.5, 0.12)
	_turn_win = _anim.get_animation(StringName(clip)).get_meta("turn", [0.08, 1.15, 0.0])

func _update_turn() -> void:
	var u := smoothstep(float(_turn_win[0]), float(_turn_win[1]), _clip_t())
	rotation.y = _turn_from + _turn_by * u
	if u >= 1.0:
		rotation.y = wrapf(rotation.y, -PI, PI)
		_enter(State.CHASE)
		_t = 0.35 # straight on, no second turn

func _start_hop(to: Vector3) -> void:
	_enter(State.HOP)
	_hop_from = position
	_hop_to = to
	_play("hop", 0.95, 0.08)

func _update_hop() -> void:
	var u := clampf(_clip_t() / 0.6, 0.0, 1.0)
	var p := _hop_from.lerp(_hop_to, u)
	position = p
	_last_pos = p
	if u >= 0.97:
		_place(nav.nearest_free(p) if nav != null else p)
		_dust(position, 22, 1.6)
		_sfx("step")
		_enter(State.CHASE)

# ---------------------------------------------------------------- attacks

func _start_attack(a: String) -> void:
	attack_name = a
	_queue = (ATTACKS[a] as Array).duplicate()
	_enter(State.ATTACK)
	attack_started.emit(a)
	_next_swing()

func _next_swing() -> void:
	_swing_key = _queue.pop_front()
	_swing = SWINGS[_swing_key]
	_hit_done = false
	_t = 0.0
	_set_power(2.6)
	_play(_swing.clip, 1.0, 0.12)
	_leap_from = position
	_leap_to = position
	_aim = player.global_position if player != null else position
	var r := float(_swing.reach) * _k()
	_mark_mat.set_shader_parameter("wave", false)
	_mark_mat.set_shader_parameter("half_angle", deg_to_rad(float(_swing.half)) if float(_swing.half) < 179.0 else 4.0)
	_mark_mat.set_shader_parameter("fill", 0.0)
	var show_r := r if _swing.mark != "wave" else 1.1 * _k()
	_mark.scale = Vector3(show_r, 1.0, show_r)
	_mark.visible = true
	_place_mark()
	_sfx("growl")

func _place_mark() -> void:
	var at := _aim if _swing.mark == "circle" else position
	_mark.global_position = Vector3(at.x, (nav.ground(at) if nav != null else 0.0) + 0.09, at.z)
	_mark.global_rotation = Vector3(0.0, rotation.y, 0.0)

func _update_attack(delta: float) -> void:
	var rate := 1.25 if enraged else 1.0
	var t := _clip_t()
	var fast := float(_swing.fast)
	var hit := float(_swing.hit)
	# Wind-up is stretched to a readable length, the blow itself plays at full speed.
	_anim.speed_scale = (fast / float(_swing.wind) * rate) if t < fast else 1.0
	if not _hit_done:
		var total := float(_swing.wind) / rate + (hit - fast)
		_mark_mat.set_shader_parameter("fill", clampf(_t / total, 0.0, 1.0))
		if t < fast:
			_face(_flat_to_player(), delta, 150.0)
			if _swing.mark == "circle" and player != null:
				_aim = player.global_position
				_aim.y = 0.0
		elif _swing.mark == "circle":
			if _leap_to == _leap_from:
				# Lands just short of the marker so the fists, not the feet, come down on it.
				var to := _aim - position
				to.y = 0.0
				_leap_to = position + to.normalized() * maxf(to.length() - 0.65 * _k(), 0.0)
				if nav != null:
					_leap_to = nav.nearest_free(_leap_to)
				_leap_to.y = position.y
				rotation.y = atan2(to.x, to.z) if to.length() > 0.1 else rotation.y
			var u := clampf(inverse_lerp(0.42, 1.5, t), 0.0, 1.0)
			position = _leap_from.lerp(_leap_to, u)
			_last_pos = position
		elif _swing.mark == "wedge":
			# Steps into the blow.
			var gap := _flat_to_player().length() - 0.75 * _k()
			if gap > 0.0:
				_place(position + _forward() * minf(gap, 1.5 * _k() * delta))
		_place_mark()
		if t >= hit:
			_strike()
	elif t >= float(_swing.end) or (not _queue.is_empty() and t >= hit + (float(_swing.end) - hit) * 0.75):
		if _queue.is_empty():
			_finish_attack()
		else:
			_next_swing()

func _strike() -> void:
	_hit_done = true
	_mark.visible = false
	_set_power(1.7 if enraged else 1.25)
	var r := float(_swing.reach) * _k()
	var fwd := _forward()
	match String(_swing.mark):
		"wedge":
			_sfx("whoosh")
			var to := _flat_to_player()
			var in_arc := to.length() < 0.8 or absf(rad_to_deg(_angle_to(to))) <= float(_swing.half)
			if _player_ok() and to.length() <= r and in_arc and player.global_position.y - global_position.y < 1.0 * _k():
				hit_player.emit(self, float(_swing.frac))
			_sparks(position + fwd * r * 0.6 + Vector3(0.0, 0.6 * _k(), 0.0), 16)
		"circle":
			_sfx("slam")
			_dust(_aim, 60, r)
			_rocks(_aim, 26)
			var d := player.global_position - _aim if player != null else Vector3.INF
			if _player_ok() and Vector2(d.x, d.z).length() <= r and d.y < 1.2:
				hit_player.emit(self, float(_swing.frac))
		"wave":
			_sfx("slam")
			_dust(position, 46, 1.3 * _k())
			_rocks(position, 18)
			var mat := _mark_mat.duplicate() as ShaderMaterial
			mat.set_shader_parameter("wave", true)
			mat.set_shader_parameter("half_angle", 4.0)
			var ring := _disc(mat)
			ring.global_position = position + Vector3(0.0, 0.16, 0.0)
			_waves.append({"node": ring, "mat": mat, "r": 0.5 * _k(), "max": r, "hit": false, "frac": float(_swing.frac)})

func _finish_attack() -> void:
	_cool = attack_cooldown * (0.65 if enraged else 1.0)
	_mark.visible = false
	var dist := _flat_to_player().length()
	if attack_name != "STOMP" and dist < 1.6 * _k() and randf() < 0.35 and nav != null:
		var back := nav.nearest_free(position - _flat_to_player().normalized() * 1.9 * _k())
		if nav.clear(position, back):
			_start_hop(back)
			return
	_enter(State.RECOVER)

## The stomp's ring runs out over the road; jump it or be far enough away.
func _update_waves(delta: float) -> void:
	for i in range(_waves.size() - 1, -1, -1):
		var w := _waves[i]
		w.r = float(w.r) + 9.5 * delta
		var node: MeshInstance3D = w.node
		var r := float(w.r)
		node.scale = Vector3(r, 1.0, r)
		(w.mat as ShaderMaterial).set_shader_parameter("strength", clampf((float(w.max) - r) / 3.0, 0.0, 1.0) * 1.3)
		if not w.hit and alive and _player_ok():
			var d := player.global_position - node.global_position
			if absf(Vector2(d.x, d.z).length() - r * 0.93) < 0.45 and d.y < 0.35:
				w.hit = true
				hit_player.emit(self, float(w.frac))
		if r >= float(w.max):
			node.queue_free()
			_waves.remove_at(i)

# ---------------------------------------------------------------- grab & ground slam

func _pick(rows: Array) -> Dictionary:
	for r: Dictionary in rows:
		if _anim.has_animation(StringName(r.clip)):
			return r
	return rows[0]

func _start_grab() -> void:
	attack_name = "GRAB SLAM"
	_enter(State.GRAB)
	_grab = _pick(GRAB_REACH)
	_hit_done = false
	_grab_cool = slam_cooldown
	_set_power(3.0)
	_play(_grab.clip, 1.0, 0.18)
	_anim.seek(float(_grab.from), false)
	_mark_mat.set_shader_parameter("wave", false)
	_mark_mat.set_shader_parameter("half_angle", deg_to_rad(GRAB_HALF))
	_mark_mat.set_shader_parameter("fill", 0.0)
	_mark.scale = Vector3(grab_range, 1.0, grab_range)
	_mark.visible = true
	_swing = {"mark": "wedge"}
	_place_mark()
	_sfx("roar")
	attack_started.emit(attack_name)

## Arms spread wide while the marker fills, then they snap shut. Anyone still inside (and not mid-roll) is caught.
func _update_grab(delta: float) -> void:
	var rate := 1.25 if enraged else 1.0
	var t := _clip_t()
	var wide := float(_grab.wide)
	var hit := float(_grab.hit)
	_anim.speed_scale = ((wide - float(_grab.from)) / GRAB_WIND * rate) if t < wide else 1.0
	if not _hit_done:
		_mark_mat.set_shader_parameter("fill", clampf(_t / (GRAB_WIND / rate + hit - wide), 0.0, 1.0))
		if t < wide:
			_face(_flat_to_player(), delta, 110.0)
		_place_mark()
		if t >= hit:
			_hit_done = true
			_mark.visible = false
			_sfx("whoosh")
			var to := _flat_to_player()
			var caught := _player_ok() and not PlayerHealth.is_dead and not PlayerHealth.is_invulnerable() \
				and to.length() <= grab_range and player.global_position.y - global_position.y < 1.0 * _k() \
				and (to.length() < 0.8 or absf(rad_to_deg(_angle_to(to))) <= GRAB_HALF)
			if caught:
				_take_hold()
	elif t >= float(_grab.end):
		# Closed on thin air: he is left open for a moment.
		_set_power(1.7 if enraged else 1.25)
		_cool = attack_cooldown + 0.4
		_enter(State.RECOVER)

## Point in his right hand the player hangs from.
func _palm_pos() -> Vector3:
	if _skel == null or _palm < 0:
		return global_position + _forward() * 0.6 * _k() + Vector3(0.0, 1.2 * _k(), 0.0)
	return _skel.global_transform * _skel.get_bone_global_pose(_palm).origin

## From here until _let_go() the player's own script is off. Their body (collider and camera) slides along the ground to where they
## will be slammed, and only their model is lifted, so letting go always leaves them standing on good ground.
func _take_hold() -> void:
	_holding = true
	_held_t = 0.0
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	player.set("velocity", Vector3.ZERO)
	PlayerHealth._invuln_until_msec = Time.get_ticks_msec() + int((grab_hold_duration + 6.0) * 1000.0) # nothing else joins in
	_spot_from = player.global_position
	_spot = global_position + global_transform.basis.orthonormalized() * Vector3(-0.3, 0.0, 0.72) * _k()
	_spot.y = global_position.y
	if player_nav != null:
		var free := player_nav.nearest_free(_spot)
		if Vector2(free.x - _spot.x, free.z - _spot.z).length() > 0.9 or not player_nav.clear(_spot_from, free):
			free = player_nav.nearest_free(_spot_from)
		_spot = free
		_spot.y = player_nav.ground(_spot)
	var vis := player.get_node_or_null("Visual") as Node3D
	_held_yaw = vis.rotation.y if vis != null else 0.0
	_player_clip([&"jump", &"idle"], 2.2)
	_camera_in()
	_grab = _pick(GRAB_LIFT)
	_enter(State.HOLD)
	_play(_grab.clip, 1.0, 0.16)
	_anim.seek(float(_grab.from), false)
	_sfx("growl")
	grabbed.emit(self)

func _update_hold(delta: float) -> void:
	var from := float(_grab.from)
	var to := float(_grab.to)
	var total := maxf(grab_hold_duration, 0.1) + 0.35
	_anim.speed_scale = clampf((to - from) / total, 0.15, 3.0)
	if _t > 0.3 and _t - delta <= 0.3:
		_sfx("roar")
	_carry.call_deferred(delta, 0.0, 0.0) # after the animation has moved the hand this frame
	if _t >= total:
		_grab = _pick(GRAB_SLAM)
		_hit_done = false
		_enter(State.SLAM)
		_play(_grab.clip, 1.0, 0.2)
		_anim.seek(float(_grab.from), false)
		_set_power(3.0)
		_sfx("growl")

func _update_slam(delta: float) -> void:
	var t := _clip_t()
	var hit := float(_grab.hit)
	_anim.speed_scale = 1.0
	_slam_pose.call_deferred(delta)
	if not _hit_done:
		if t >= hit:
			_hit_done = true
			_rig.position.y = 0.0
			_ground_slam()
	elif t >= float(_grab.end):
		_rig.position.y = 0.0
		_cool = maxf(attack_cooldown, 0.0) + 0.9
		_enter(State.RECOVER)

## Runs after the animation has been applied, so the body never trails behind the hands on the way down.
func _slam_pose(delta: float) -> void:
	if state != State.SLAM:
		return
	# The clip jumps two body heights up; keep it low enough to stay under wires and the overpass.
	var lift := 0.0
	if _skel != null and _hips >= 0:
		lift = maxf((_skel.global_transform * _skel.get_bone_global_pose(_hips).origin).y - _rig.global_position.y - 0.78 * _k(), 0.0)
	_rig.position.y = -lift * (1.0 - float(_grab.air))
	# Over his head and flat on their back by the top of the jump, then down onto the spot in the last instant.
	var t := _clip_t()
	var from := float(_grab.from)
	var hit := float(_grab.hit)
	_carry(delta, smoothstep(from + (hit - from) * 0.1, from + (hit - from) * 0.45, t), smoothstep(hit - 0.16, hit, t))

## Hangs the player's model from his hand. `over` 0 = upright in his right hand, 1 = flat on their back above both hands.
## `down` brings the body onto the slam spot, so it meets the road exactly where the dust comes up.
func _carry(delta: float, over: float, down: float) -> void:
	if not _holding or player == null or not is_instance_valid(player):
		return
	_held_t += delta
	var slide := smoothstep(0.0, 0.3, _held_t)
	player.global_position = _spot_from.lerp(_spot, slide)
	player.set("velocity", Vector3.ZERO)
	var vis := player.get_node_or_null("Visual") as Node3D
	if vis == null:
		return
	var yaw := lerp_angle(_held_yaw, rotation.y + PI, smoothstep(0.0, 0.25, _held_t))
	var kick := sin(_held_t * 13.0) * (1.0 - over * 0.6)
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI * 0.5 * over + 0.10 * kick) * Basis(Vector3.BACK, 0.12 * kick)
	var mid := _palm_pos()
	if over > 0.0 and _skel != null and _palm_l >= 0:
		var left := _skel.global_transform * _skel.get_bone_global_pose(_palm_l).origin
		mid = mid.lerp((mid + left) * 0.5 + _forward() * 0.16 * _k() + Vector3(0.0, 0.2 * _k(), 0.0), over)
	mid = mid.lerp(_spot + Vector3(0.0, 0.25, 0.0), down)
	mid.y = maxf(mid.y, _spot.y + lerpf(BODY_MID, 0.25, over))
	var feet := mid - b * Vector3(0.0, BODY_MID, 0.0)
	var in_hand := smoothstep(0.0, 0.16, _held_t)
	vis.global_transform = Transform3D(b, player.global_position.lerp(feet, in_hand))
	_camera_hold(delta)

func _ground_slam() -> void:
	_set_power(1.7 if enraged else 1.25)
	_sfx("slam")
	var at := _spot
	_dust(at, 56, 1.7 * _k())
	_rocks(at, 46)
	_sparks(at + Vector3(0.0, 0.3, 0.0), 40)
	_crater(at)
	# Two rings of shockwave; for show only, the slam itself is the damage.
	for i in 2:
		var mat := _mark_mat.duplicate() as ShaderMaterial
		mat.set_shader_parameter("wave", true)
		mat.set_shader_parameter("half_angle", 4.0)
		var ring := _disc(mat)
		ring.global_position = at + Vector3(0.0, 0.14 + 0.03 * i, 0.0)
		_waves.append({"node": ring, "mat": mat, "r": 0.9 - 1.5 * i, "max": 2.6 * _k(), "hit": true, "frac": 0.0})
	if not _holding or player == null or not is_instance_valid(player):
		return
	_holding = false
	_down = true
	_down_t = 0.0
	player.global_position = _spot
	_reset_model(rotation.y + PI)
	_player_clip([&"death", &"crouch_idle", &"idle"], 0.0, true)
	PlayerHealth._invuln_until_msec = 0
	slammed.emit(self)
	PlayerHealth._invuln_until_msec = Time.get_ticks_msec() + int((DOWN_TIME + GET_UP_TIME + GRACE) * 1000.0)

## After the slam: lie there, get up, controls back. Runs no matter what he is doing by then.
func _update_down(delta: float) -> void:
	if not _down:
		return
	if player == null or not is_instance_valid(player):
		_down = false
		return
	_down_t += delta
	_camera_hold(delta)
	if PlayerHealth.is_dead:
		# The YOU DIED screen plays the fall from standing: they are already down.
		if _down_t > 0.05:
			_player_clip([&"death"], 0.0, true)
			_down = false
			_camera_out()
		return
	if _down_t >= DOWN_TIME and _down_t - delta < DOWN_TIME:
		var ap := player.get("anim_player") as AnimationPlayer
		if ap != null and ap.current_animation == &"death":
			ap.play(&"death", 0.0, -ap.current_animation_length / GET_UP_TIME, true)
	if _down_t >= DOWN_TIME + GET_UP_TIME:
		_let_go()

## Gives the player back: model on its feet, camera as it was, controls on.
func _let_go() -> void:
	if not _holding and not _down:
		return
	_holding = false
	_down = false
	if player == null or not is_instance_valid(player):
		return
	var vis := player.get_node_or_null("Visual") as Node3D
	_reset_model(vis.global_rotation.y if vis != null else 0.0)
	_camera_out()
	player.set("velocity", Vector3.ZERO)
	var car := get_parent()
	if PlayerHealth.is_dead or (car != null and bool(car.get("is_exiting"))):
		return
	PlayerHealth._invuln_until_msec = Time.get_ticks_msec() + int(GRACE * 1000.0)
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")

func _reset_model(yaw: float) -> void:
	var vis := player.get_node_or_null("Visual") as Node3D
	if vis != null:
		vis.position = Vector3.ZERO
		vis.rotation = Vector3(0.0, yaw, 0.0)

## Plays the first clip the player's model has. `at_end` shows its last frame.
func _player_clip(names: Array, speed: float, at_end: bool = false) -> void:
	var ap := player.get("anim_player") as AnimationPlayer
	if ap == null:
		return
	for n: StringName in names:
		if ap.has_animation(n):
			ap.speed_scale = 1.0
			ap.play(n, 0.0 if at_end else 0.12, speed)
			if at_end and n == &"death":
				ap.seek(ap.current_animation_length - 0.02, true)
			return

## While he has hold of the player the camera backs off and swings round so both are in frame; afterwards it eases back.
func _camera_in() -> void:
	var pivot := player.get_node_or_null("CameraPivot") as Node3D
	var arm := player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
	if pivot == null or arm == null:
		return
	if _held_cam.is_empty():
		_held_cam = {"pitch": pivot.rotation.x, "y": pivot.position.y, "len": arm.spring_length}
	# Look past the player at him from whichever side is the shorter way round.
	var ahead := rotation.y # camera yaw that looks straight at him over the player's shoulder
	var side := signf(wrapf(pivot.rotation.y - ahead, -PI, PI))
	_held_cam["yaw"] = ahead + (side if side != 0.0 else 1.0) * 0.75

func _camera_hold(delta: float) -> void:
	if _held_cam.is_empty():
		return
	var pivot := player.get_node_or_null("CameraPivot") as Node3D
	var arm := player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
	var w := 1.0 - exp(-6.0 * delta)
	var back := _down and _down_t > DOWN_TIME # already easing home while they get up
	pivot.rotation.y = lerp_angle(pivot.rotation.y, float(_held_cam.yaw), w)
	pivot.rotation.x = lerpf(pivot.rotation.x, float(_held_cam.pitch) if back else (0.06 if state == State.SLAM and not _hit_done else -0.1), w)
	pivot.position.y = lerpf(pivot.position.y, float(_held_cam.y) if back else 2.1, w)
	arm.spring_length = lerpf(arm.spring_length, float(_held_cam.len) if back else 3.3 * _k(), w)

func _camera_out() -> void:
	if _held_cam.is_empty() or player == null or not is_instance_valid(player):
		return
	var pivot := player.get_node_or_null("CameraPivot") as Node3D
	var arm := player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
	var tw := player.create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(pivot, "position:y", float(_held_cam.y), 0.4)
	tw.tween_property(arm, "spring_length", float(_held_cam.len), 0.4)
	_held_cam = {}

func _exit_tree() -> void:
	_let_go()

# ---------------------------------------------------------------- effects

## Broken road: slabs burst up in a ring round the impact, stay a while, then sink away.
func _crater(pos: Vector3) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/lost_city/tex/asphalt_a.png")
	m.albedo_color = Color(1.5, 1.42, 1.3)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.6
	m.roughness = 1.0
	var root := Node3D.new()
	root.top_level = true
	add_child(root)
	root.global_position = pos
	for i in 15:
		var a := TAU * (float(i) + randf_range(-0.3, 0.3)) / 15.0
		var r := randf_range(0.5, 0.72) * _k()
		var mi := MeshInstance3D.new()
		mi.mesh = _slab(randf_range(0.32, 0.7), randf_range(0.14, 0.26))
		mi.material_override = m
		root.add_child(mi)
		mi.rotation = Vector3(0.0, -a, 0.0)
		mi.rotate_object_local(Vector3.BACK, randf_range(0.35, 0.95))
		mi.position = Vector3(cos(a) * r, -0.6, sin(a) * r)
		var tw := mi.create_tween()
		tw.tween_property(mi, "position:y", randf_range(0.0, 0.14), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(randf_range(3.5, 5.0))
		tw.tween_property(mi, "position:y", -0.8, 1.2).set_ease(Tween.EASE_IN)
	get_tree().create_timer(7.0).timeout.connect(root.queue_free)

## An uneven chunk of road: five to seven corners, flat top, slightly smaller underside.
func _slab(r: float, thick: float) -> ArrayMesh:
	var n := randi_range(5, 7)
	var top := PackedVector3Array()
	var low := PackedVector3Array()
	for i in n:
		var a := TAU * (float(i) + randf_range(-0.25, 0.25)) / n
		var p := Vector3(cos(a), 0.0, sin(a)) * r * randf_range(0.7, 1.0)
		top.append(p + Vector3(0.0, thick * 0.5, 0.0))
		low.append(p * randf_range(0.75, 0.95) - Vector3(0.0, thick * randf_range(0.4, 0.7), 0.0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in n:
		var j := (i + 1) % n
		for v: Vector3 in [Vector3(0.0, thick * 0.5, 0.0), top[i], top[j], Vector3(0.0, -thick * 0.5, 0.0), low[j], low[i],
				top[i], low[i], low[j], top[i], low[j], top[j]]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()

func _puff(pos: Vector3, n: int, col: Color, size: float, speed: float, spread_r: float, life: float, grav: float, mesh: Mesh, flat: bool) -> void:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = n
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = spread_r
	p.emission_ring_inner_radius = spread_r * 0.2
	p.emission_ring_height = 0.1
	p.direction = Vector3.UP
	p.spread = 85.0 if flat else 50.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, grav, 0.0)
	p.damping_min = 1.5 if flat else 0.0
	p.damping_max = 2.5 if flat else 0.0
	p.angle_max = 360.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var g := Gradient.new()
	g.colors = PackedColorArray([col, Color(col.r, col.g, col.b, 0.0)])
	p.color_ramp = g
	p.mesh = mesh
	p.scale = Vector3.ONE * size
	p.top_level = true
	add_child(p)
	p.global_position = pos + Vector3(0.0, 0.15, 0.0)
	p.emitting = true
	get_tree().create_timer(life + 0.5).timeout.connect(p.queue_free)

func _card(tex: Texture2D, add: bool) -> QuadMesh:
	var q := QuadMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m
	return q

func _dust(pos: Vector3, n: int, r: float) -> void:
	var q := _card(load("res://assets/lost_city/tex/smoke.png"), false)
	q.size = Vector2(1.7, 1.7)
	_puff(pos, n, Color(0.34, 0.3, 0.24, 0.5), 1.0, 3.4, r * 0.7, 1.3, 0.3, q, true)

func _rocks(pos: Vector3, n: int) -> void:
	var b := BoxMesh.new()
	b.size = Vector3(0.2, 0.14, 0.17)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.22, 0.21, 0.19)
	m.roughness = 1.0
	b.material = m
	_puff(pos, n, Color.WHITE, 1.0, 8.0, 0.9, 1.0, -16.0, b, false)

func _sparks(pos: Vector3, n: int) -> void:
	var q := _card(null, true)
	q.size = Vector2(0.07, 0.07)
	_puff(pos, n, Color(0.5, 2.2, 2.6), 1.0, 5.0, 0.3, 0.5, -6.0, q, true)

func _tone(f0: float, f1: float, dur: float, noise: float, rasp: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph := 0.0
	var low := 0.0
	for i in n:
		var u := float(i) / n
		ph += TAU * lerpf(f0, f1, u) * (1.0 + 0.05 * sin(u * dur * 31.0)) / rate
		low = lerpf(low, randf() * 2.0 - 1.0, 0.12)
		var env := minf(u * 14.0, 1.0) * pow(1.0 - u, 0.8)
		var v := (sin(ph) + 0.6 * sin(ph * 2.02) + 0.4 * sin(ph * 2.97)) * (1.0 - rasp * 0.5 * (1.0 + sin(ph * 0.25)) * 0.8) * 0.4 + low * noise * 1.6
		data.encode_s16(i * 2, int(clampf(tanh(v * 1.6) * env, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

func _sfx(what: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _snd.is_empty():
		_snd = {
			"roar": _tone(118.0, 62.0, 2.4, 0.55, 0.9), "growl": _tone(82.0, 96.0, 0.6, 0.4, 0.9),
			"slam": _tone(74.0, 28.0, 0.9, 0.9, 0.1), "step": _tone(60.0, 34.0, 0.3, 0.5, 0.0), "whoosh": _tone(150.0, 60.0, 0.3, 1.0, 0.0),
		}
	_audio.stream = _snd[what]
	_audio.volume_db = -2.0 if what == "roar" or what == "slam" else -6.0 # mix pass 2026-12-14: was +4 / -3 (clipped up close)
	_audio.pitch_scale = randf_range(0.94, 1.06)
	_audio.play()

# ---------------------------------------------------------------- damage

## He is far wider and taller than a zombie: blades connect with the side of him nearest the player, at sword height.
func get_hit_center() -> Vector3:
	var to := _flat_to_player()
	var out := to.normalized() * minf(0.42 * _k(), to.length())
	var lift := 0.0
	var sk := MixamoModel.skeleton_of(_rig)
	if sk != null:
		lift = maxf(sk.get_bone_global_pose(MixamoModel.bone(sk, "Hips")).origin.y - 0.95, 0.0) * _k() # up in a jump = out of reach
	return global_position + out + Vector3(0.0, 1.2 + lift, 0.0)

func take_hit(damage: float) -> void:
	if not alive:
		return
	if state == State.SLEEP:
		wake()
	hp = maxf(hp - damage, 0.0)
	hp_changed.emit(hp, max_hp)
	_sparks(get_hit_center(), 14)
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_method(_flash, 0.75, 0.0, 0.2)
	if hp <= 0.0:
		_die()

func _flash(v: float) -> void:
	_overlay.albedo_color = Color(1.0, 1.0, 1.0, v)

func _die() -> void:
	alive = false
	state = State.DEAD
	remove_from_group("blade_target")
	_let_go()
	_rig.position.y = 0.0
	_mark.visible = false
	for w in _waves:
		(w.node as Node).queue_free()
	_waves.clear()
	if nav != null:
		position = nav.nearest_free(position)
		position.y = nav.ground(position)
	_play("dying", 1.0, 0.2)
	_sfx("roar")
	_set_power(0.12)
	_sparks(get_hit_center(), 60)
	defeated.emit(self)

## Called by the car after the player gets back up: drop whatever was in the air.
func reset_to_idle() -> void:
	_let_go()
	_rig.position.y = 0.0
	if alive and state != State.SLEEP:
		_mark.visible = false
		_enter(State.CHASE)
