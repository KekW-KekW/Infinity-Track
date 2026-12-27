extends Node
## Headless probe: throws one dart in the tutorial car and logs the projectile's flight (home target, position per 0.1 s).
const CR := preload("res://scripts/character_roster.gd")
var proj: Node3D
func _on_node(n: Node) -> void:
	var sc = n.get_script()
	if sc != null and str(sc.resource_path).ends_with("weapon_archetype_projectile.gd"): proj = n as Node3D
func _ready() -> void:
	CR.set_selected_character(CR.get_character_by_id("parkour_class"))
	var root_n: Node = (load("res://scenes/level_plane_1.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(root_n)
	for i in 5: await get_tree().process_frame
	get_tree().node_added.connect(_on_node)
	var pl: Node3D = root_n.find_child("Player", true, false)
	print("player at ", pl.global_position, " targets=", get_tree().get_nodes_in_group("blade_target").size())
	for t in get_tree().get_nodes_in_group("blade_target"):
		print("  target ", t.name, " at ", (t as Node3D).global_position, " alive=", t.get("alive"))
	preload("res://scripts/weapon_archetype_combat.gd").intercept(root_n)
	for i in 45:
		await get_tree().create_timer(0.1).timeout
		if proj != null and is_instance_valid(proj):
			print("t=", snappedf(0.1 * i, 0.1), " pos=", proj.global_position, " home=", proj.get("_home"), " vel=", proj.get("_vel"), " done=", proj.get("_done"))
		elif proj != null:
			print("t=", snappedf(0.1 * i, 0.1), " projectile freed")
			break
	get_tree().quit(0)
