extends "res://scripts/car_enemy_base.gd"
## Shared roaming logic for the Cryo / Gravity car enemies (cryo_enemy.gd, gravity_enemy.gd).
## Wanders, chases Space Nomad inside `chase_range`, optionally lunges every `lunge_period` s, optionally hovers.
## `enemy_element` (per-enemy element tag) is pushed by the car; contact damage is multiplied by the Elements triangle
## (enemy element vs. the player's element), so a Water enemy hits a Fire player for 1.5x, a Fire enemy hits Earth for 1.5x.

var move_speed: float = 3.0
var chase_range: float = 13.0
## Seconds between lunges (0 = never). A lunge lasts `lunge_len` s at `lunge_mult` x speed.
var lunge_period: float = 0.0
var lunge_len: float = 0.4
var lunge_mult: float = 2.4
## Hover height above the floor (0 = walks).
var hover_height: float = 0.0
var hover_bob: float = 0.0
var touch_radius: float = 1.1
var touch_cooldown: float = 1.0

var _touch_cd: float = 0.0
var _wander: Vector3 = Vector3.ZERO
var _wander_t: float = 0.0

func _ready() -> void:
	hp = maxf(hp, 1.0)
	_time = randf() * 6.0
	_configure()
	var el := get_node_or_null("/root/Elements")
	if el != null and enemy_element != "":
		contact_damage *= float(el.call("get_multiplier", enemy_element, str(el.get("starting_weapon_element"))))
	super._ready()

## Subclasses set model_path, contact_damage, spark_color, speed tweaks etc. per kind.
func _configure() -> void:
	pass

func _update_enemy(delta: float) -> void:
	_touch_cd = maxf(_touch_cd - delta, 0.0)
	var dir := Vector3.ZERO
	var speed := move_speed
	if _targetable() and (aggroed or _flat_to_player().length() <= chase_range):
		dir = _flat_to_player().normalized()
		if lunge_period > 0.0:
			speed *= lunge_mult if fmod(_time, lunge_period) < lunge_len else 0.6
	else:
		_wander_t -= delta
		if _wander_t <= 0.0:
			var a := randf() * TAU
			_wander = Vector3(cos(a), 0.0, sin(a))
			_wander_t = randf_range(1.2, 2.8)
		dir = _wander * 0.5
	position += dir * speed * delta
	_clamp_field()
	if dir.length_squared() > 0.01:
		_face(dir, 8.0, delta)
	if hover_height > 0.0:
		position.y = hover_height + sin(_time * 2.2) * hover_bob
	else:
		_rig.position.y = absf(sin(_time * 6.0)) * 0.05
	if _touch_cd <= 0.0 and _targetable():
		var pp := _player_pos() + Vector3(0.0, 0.9, 0.0)
		var self_c := global_position + _hit_offset
		var flat := Vector2(pp.x - self_c.x, pp.z - self_c.z).length()
		if flat < touch_radius and absf(pp.y - self_c.y) < 1.6:
			_touch_cd = touch_cooldown
			hit_player.emit(self)

## Hovering enemies drop to the floor on death so their Data Chips / potion land on the ground (chips settle at their spawn height).
func _die() -> void:
	if hover_height > 0.0:
		position.y = 0.0
		_hit_offset.y = 0.3
	super._die()
