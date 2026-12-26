extends "res://scripts/car_enemy_base.gd"
## Enemies of broken_car_1 (same contract as the other car enemies; Element: Fire, pushed in by the car as `enemy_element`).
##   CRAWLER = Scrap Crawler: a hull-plate scuttler with a live-wire tail. Chases once Space Nomad is inside `aggro_range`, crouches,
##             flashes and lunges in a straight line.
##   WISP    = Arc Wisp: a floating ball of electricity from the severed cables. Drifts around the player, charges up (glow swells)
##             and darts through the spot where the player stood.
## Tunables and `player` are pushed in by the car script BEFORE add_child.
## Optional models (front +Z, feet at y=0): res://assets/enemies/scrap_crawler.glb, res://assets/enemies/arc_wisp.glb

enum Kind { CRAWLER, WISP }
enum State { IDLE, CHASE, TELEGRAPH, STRIKE, RECOVER }

var kind: int = Kind.CRAWLER
var move_speed: float = 3.4
var aggro_range: float = 18.0
var strike_speed: float = 11.0
var telegraph_time: float = 0.5
var strike_time: float = 0.28
var recover_time: float = 1.0
var attack_interval: float = 1.6

var state: int = State.IDLE
var _struck: bool = false
var _strike_dir: Vector3 = Vector3.FORWARD
var _core_mat: StandardMaterial3D
var _legs: Array[Node3D] = []
var _ring: Node3D
var _hover: float = 0.0
var _orbit_sign: float = 1.0

func _ready() -> void:
	if kind == Kind.WISP:
		model_path = "res://assets/enemies/arc_wisp.glb"
		model_height = 1.0
		contact_damage = 10.0
		strike_speed = 12.0
		strike_time = 0.45
		telegraph_time = 0.6
		recover_time = 1.2
		attack_interval = 3.0
		_hover = 1.3
		_hit_offset = Vector3(0.0, 1.3, 0.0)
	else:
		model_path = "res://assets/enemies/scrap_crawler.glb"
		model_height = 0.9
		contact_damage = 12.0
		_hit_offset = Vector3(0.0, 0.5, 0.0)
	spark_color = Color(2.4, 1.3, 0.35)
	_orbit_sign = 1.0 if randf() < 0.5 else -1.0
	super._ready()
	if kind == Kind.WISP and _rig != null:
		_rig.position.y = _hover

func _build_placeholder() -> void:
	if kind == Kind.WISP:
		_build_wisp()
	else:
		_build_crawler()

func _build_crawler() -> void:
	var plate := _mat(Color(0.32, 0.27, 0.24), 0.55, 0.7)
	var dark := _mat(Color(0.1, 0.09, 0.09), 0.7, 0.4)
	_core_mat = _mat(Color(0.3, 0.1, 0.05), 0.4, 0.2, Color(2.2, 0.7, 0.15), 0.9)
	_box(_rig, Vector3(0.95, 0.3, 0.75), plate, Vector3(0.0, 0.42, 0.0)) # torn hull plate body
	_box(_rig, Vector3(0.6, 0.14, 0.5), dark, Vector3(0.0, 0.62, -0.05))
	_sphere(_rig, 0.2, _core_mat, Vector3(0.0, 0.58, 0.05), 0.8) # glowing core
	for jx in [-0.18, 0.18]:
		var j: float = jx
		var jaw := _box(_rig, Vector3(0.08, 0.1, 0.4), plate, Vector3(j, 0.4, 0.5))
		jaw.rotation.y = -j * 1.4
	for i in 3:
		for side in [-1.0, 1.0]:
			var s: float = side
			var leg := Node3D.new()
			leg.position = Vector3(0.42 * s, 0.4, -0.25 + 0.25 * float(i))
			_rig.add_child(leg)
			var seg := _box(leg, Vector3(0.5, 0.06, 0.07), dark, Vector3(0.25 * s, -0.1, 0.0))
			seg.rotation.z = -0.5 * s
			_legs.append(leg)
	# live-wire tail
	var tail := _cyl(_rig, 0.03, 0.8, dark, Vector3(0.0, 0.55, -0.6))
	tail.rotation.x = 0.9
	_sphere(_rig, 0.07, _core_mat, Vector3(0.0, 0.95, -0.85))

func _build_wisp() -> void:
	_core_mat = _mat(Color(1.0, 0.8, 0.4), 0.3, 0.0, Color(2.4, 1.2, 0.35), 2.0)
	var spike := _mat(Color(0.2, 0.15, 0.12), 0.5, 0.6, Color(2.0, 0.8, 0.2), 0.6)
	_sphere(_rig, 0.28, _core_mat, Vector3.ZERO)
	_ring = Node3D.new()
	_rig.add_child(_ring)
	for i in 4:
		var a := float(i) * TAU / 4.0
		var sp := _box(_ring, Vector3(0.06, 0.06, 0.34), spike, Vector3(cos(a) * 0.4, sin(a) * 0.4, 0.0))
		sp.rotation.z = a
	# dangling cable stub
	_cyl(_rig, 0.025, 0.7, spike, Vector3(0.0, -0.5, 0.0))

func _set_glow(v: float) -> void:
	if _core_mat == null:
		return
	_core_mat.emission_enabled = true
	_core_mat.emission_energy_multiplier = v

func _animate(delta: float) -> void:
	if kind == Kind.WISP:
		if _rig != null:
			_rig.position.y = _hover + sin(_time * 3.0) * 0.12
		if _ring != null:
			_ring.rotation.z += delta * (3.0 if state != State.TELEGRAPH else 14.0)
	else:
		var moving := state == State.CHASE or state == State.STRIKE
		for i in _legs.size():
			var l := _legs[i]
			var ph := _time * (14.0 if moving else 2.0) + float(i) * 1.7
			l.rotation.y = sin(ph) * (0.35 if moving else 0.06)

func _update_enemy(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	_animate(delta)
	match state:
		State.IDLE:
			_set_glow(0.9 if kind == Kind.CRAWLER else 2.0 + 0.5 * sin(_time * 5.0))
			if _targetable() and dist < aggro_range:
				state = State.CHASE
				_t = 0.0
		State.CHASE:
			_set_glow(0.9 if kind == Kind.CRAWLER else 2.0)
			if not _targetable():
				return
			_face(to_p, 8.0, delta)
			if kind == Kind.CRAWLER:
				if dist > 1.6:
					position += to_p.normalized() * move_speed * delta
				if dist <= 2.6 and _t >= 0.5:
					_begin_telegraph()
			else:
				# keep ~5 m away and circle the player
				var dir := to_p.normalized()
				var side := Vector3(-dir.z, 0.0, dir.x) * _orbit_sign
				var radial := 0.0
				if dist > 6.0:
					radial = 1.0
				elif dist < 4.0:
					radial = -1.0
				position += (dir * radial + side * 0.7) * move_speed * delta
				if _t >= attack_interval and dist < 12.0:
					_begin_telegraph()
			_clamp_field()
		State.TELEGRAPH:
			_face(to_p, 12.0, delta)
			var k := clampf(_t / telegraph_time, 0.0, 1.0)
			_set_glow(1.0 + 5.0 * absf(sin(_t * 28.0)) * (0.4 + k))
			if kind == Kind.CRAWLER:
				_rig.position.y = -0.12 * k # crouch
			if _t >= telegraph_time:
				state = State.STRIKE
				_t = 0.0
				_struck = false
				_strike_dir = to_p.normalized() if to_p.length_squared() > 0.0001 else Vector3(sin(rotation.y), 0.0, cos(rotation.y))
				_set_glow(4.0)
		State.STRIKE:
			position += _strike_dir * strike_speed * delta
			_clamp_field()
			if not _struck and _targetable():
				var d := _flat_to_player().length()
				var py := _player_pos().y
				var reach := 1.35 if kind == Kind.CRAWLER else 1.5
				if d <= reach and py < 2.4:
					_struck = true
					hit_player.emit(self)
			if _t >= strike_time:
				state = State.RECOVER
				_t = 0.0
				_rig.position.y = _hover if kind == Kind.WISP else 0.0
		State.RECOVER:
			_set_glow(0.6)
			if _t >= recover_time:
				state = State.CHASE
				_t = 0.0

func _begin_telegraph() -> void:
	state = State.TELEGRAPH
	_t = 0.0

func reset_to_idle() -> void:
	super.reset_to_idle()
	state = State.IDLE
	if _rig != null:
		_rig.position.y = _hover if kind == Kind.WISP else 0.0
