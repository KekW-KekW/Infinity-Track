extends Node3D
## Slashable prop of the Conductor boss car (conductor_car_1): a steam valve handwheel or the coal hopper's release lever
## (conductor_cinematics.gd builds the model under this node and listens to `struck`). It joins "blade_target" with the usual
## alive / get_hit_center() / take_hit() contract, so the Laser Light Blade, every archetype weapon and spells can set it off.
## It has no `hp` on purpose: no health bar, no boss-run scaling, and it never counts toward EXIT. `alive` is false while the
## valve is spent or recharging, so swings pass through it.

signal struck(prop: Node3D)

var alive: bool = true
## Height of the handwheel / lever above this node (the blade aims here).
var hit_height: float = 1.25
## "valve" or "hopper" (read by conductor_cinematics.gd).
var kind: String = "valve"
var index: int = 0

func _ready() -> void:
	add_to_group("blade_target")

func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, hit_height, 0.0)

func take_hit(_damage: float) -> void:
	if alive:
		struck.emit(self)
