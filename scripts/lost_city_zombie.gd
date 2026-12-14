extends "res://scripts/zombie_enemy.gd"
## Lost City zombie: the Zombie Car's Mixamo zombies (same looks, attacks, chips) that know the streets. They stand about in groups
## until Space Nomad comes close or one of them is hit, then the whole group comes, walking around wrecks and over kerbs.

const Nav := preload("res://scripts/lost_city_nav.gd")

var nav: Nav
## Every zombie in the car (shared list, for waking groups and keeping them from standing inside each other).
var pack: Array[Node3D] = []
var group_id: int = -1
var wake_range: float = 15.0
var awake: bool = false

var _wake_delay: float = -1.0
var _last_pos: Vector3
var _steer_t: float = 0.0
var _steer := Vector3.ZERO
var _push := Vector3.ZERO
var _tick: int = 0

func _ready() -> void:
	super._ready()
	_last_pos = position
	_tick = randi() % 8
	_steer_t = randf() * 0.3

func wake(delay: float = 0.0) -> void:
	if not awake and _wake_delay < 0.0:
		_wake_delay = delay

func _wake_group() -> void:
	for z in pack:
		if is_instance_valid(z) and z != self and int(z.get("group_id")) == group_id:
			z.call("wake", randf_range(0.1, 1.0))

func _on_hit() -> void:
	if not awake:
		_wake_delay = 0.0

func _update_enemy(delta: float) -> void:
	_tick += 1
	if _tick % 8 == 0:
		# The floating health bar only shows on zombies that are up and near; 38 of them down the avenue would fill the screen.
		var bar := get_node_or_null(^"EnemyHealthBar") as Node3D
		if bar != null:
			bar.visible = awake and _flat_to_player().length() < 24.0
		_update_shadow()
	if not awake:
		_animate(false)
		if _wake_delay < 0.0:
			if _tick % 8 == 0 and _targetable() and _flat_to_player().length() < wake_range:
				_wake_delay = randf_range(0.0, 0.3)
			return
		_wake_delay -= delta
		if _wake_delay > 0.0:
			return
		awake = true
		_t = 0.0
		_wake_group()
	if _tick % 4 == 0:
		_push = _separation()
	if state == State.CHASE and _targetable() and nav != null:
		var to := _flat_to_player()
		_steer_t -= delta
		if _steer_t <= 0.0:
			_steer_t = randf_range(0.25, 0.4)
			_steer = nav.dir_to(global_position, _player_pos())
		# Walk the route until close enough with nothing in between; the last steps and the attack are the normal zombie AI.
		if to.length() > strike_range or not nav.clear(global_position, _player_pos()):
			var dir := (_steer + _push).normalized()
			_face(dir, 5.0, delta)
			position += dir * move_speed * delta
			_clamp_field()
			_animate(true)
			return
	elif _push != Vector3.ZERO and state != State.STRIKE:
		position += _push * move_speed * 0.4 * delta
		_clamp_field()
	super._update_enemy(delta)

## Performance: only zombies within this distance (m) of Space Nomad cast a sun shadow; further out the shadow is a few pixels in the
## coarsest shadow split, but each zombie was still drawn into every split.
const SHADOW_RANGE := 34.0
var _meshes: Array[MeshInstance3D] = []
var _shadow_on: bool = true

func _update_shadow() -> void:
	var want := _flat_to_player().length() < SHADOW_RANGE
	if want == _shadow_on:
		return
	_shadow_on = want
	if _meshes.is_empty() and _rig != null:
		for mi: MeshInstance3D in _rig.find_children("*", "MeshInstance3D", true, false):
			_meshes.append(mi)
	for mi in _meshes:
		if is_instance_valid(mi):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if want else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _separation() -> Vector3:
	var out := Vector3.ZERO
	for z in pack:
		if z == self or not is_instance_valid(z) or not bool(z.get("alive")):
			continue
		var d := global_position - z.global_position
		d.y = 0.0
		var l := d.length()
		if l < 1.1 and l > 0.001:
			out += d / l * (1.1 - l) * 1.6
	return out.limit_length(0.9)

func _clamp_field() -> void:
	if nav == null:
		super._clamp_field()
		return
	position = nav.slide(_last_pos, position)
	position.y = lerpf(_last_pos.y, nav.ground(position), 0.25)
	_last_pos = position
