extends Node3D
## The Techno-Angler's lure bulb as its own blade target: the weak point. It has no health of its own; every hit is
## handed to the boss (techno_angler_boss.gd lure_hit), which applies lure_weak_point_damage_multiplier.

var boss: Node3D
var alive: bool = true
var enemy_element: String = ""

func _ready() -> void:
	add_to_group("blade_target")

func get_hit_center() -> Vector3:
	return global_position

func take_hit(damage: float) -> void:
	if alive and boss != null and is_instance_valid(boss):
		boss.call("lure_hit", damage)
