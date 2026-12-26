extends "res://scripts/cryo_enemy.gd"
## Wave survival version of the Cryo enemies (Cryo-Tick, Glacier Drone, Permafrost Hound) used by frost_car_1.
## Same look, attacks and drops; the only differences are that it first climbs in through a broken wall section
## (`entry_from` outside -> `entry_lip` on the torn edge -> `entry_to` on the deck) and that packed enemies keep a little apart
## (from each other and from the player).
## The car pushes the entry points in BEFORE add_child. It can be hit while climbing in, but deals no contact damage until it lands.

## Seconds from outside the car to the deck.
var entry_time: float = 0.9
var entry_from: Vector3 = Vector3.ZERO
var entry_lip: Vector3 = Vector3.ZERO
var entry_to: Vector3 = Vector3.ZERO
## Wave enemies closer than this to each other push apart (metres).
var spacing: float = 1.1

const LIP_AT := 0.5 # fraction of entry_time spent reaching the torn edge
const HOP := 0.7

var _entry_u: float = 0.0

func _ready() -> void:
	add_to_group("frost_wave_enemy")
	super._ready()
	position = entry_from + Vector3(0.0, _hover_y(), 0.0)

func is_entering() -> bool:
	return _entry_u < 1.0

## Body collision (enemy_body.gd): solid but unpushable while climbing in through the broken wall.
func _body_pinned() -> bool:
	return is_entering()

func _hover_y() -> float:
	return hover_height + sin(_time * 2.2) * hover_bob if hover_height > 0.0 else 0.0

func _update_enemy(delta: float) -> void:
	if is_entering():
		_climb_in(delta)
		return
	super._update_enemy(delta)
	_keep_apart(delta)

func _climb_in(delta: float) -> void:
	_entry_u = minf(_entry_u + delta / maxf(entry_time, 0.05), 1.0)
	var p: Vector3
	if _entry_u < LIP_AT:
		p = entry_from.lerp(entry_lip, _entry_u / LIP_AT)
	else:
		var v := (_entry_u - LIP_AT) / (1.0 - LIP_AT)
		p = entry_lip.lerp(entry_to, v)
		p.y += sin(v * PI) * HOP
	# Hovering drones are already above the torn edge, so they glide straight through.
	position = Vector3(p.x, _hover_y(), p.z) if hover_height > 0.0 else p
	_face(Vector3(entry_to.x - entry_from.x, 0.0, entry_to.z - entry_from.z), 20.0, delta)

func _keep_apart(delta: float) -> void:
	var push := Vector3.ZERO
	for n in get_tree().get_nodes_in_group("frost_wave_enemy"):
		var o := n as Node3D
		if o == null or o == self or not bool(o.get("alive")):
			continue
		var away := position - o.position
		away.y = 0.0
		var d := away.length()
		if d >= spacing:
			continue
		if d < 0.01:
			push += Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
		else:
			push += away / d * (1.0 - d / spacing)
	position += push * 5.0 * delta
	# Stop at arm's length (still inside touch range) so a crowd does not stand inside Space Nomad.
	var from_player := -_flat_to_player()
	var reach := touch_radius * 0.85
	if from_player.length() < reach and from_player.length() > 0.01:
		position += from_player.normalized() * minf(reach - from_player.length(), 8.0 * delta)
	_clamp_field()
