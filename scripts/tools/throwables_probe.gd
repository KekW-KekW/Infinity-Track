extends Node
## Headless probe: Train Runner in the tutorial car, equips each throwable in turn, throws once, reports whether a projectile spawned.
const CR := preload("res://scripts/character_roster.gd")
var _spawned := 0
func _on_node(n: Node) -> void:
	var sc = n.get_script()
	if sc != null and str(sc.resource_path).ends_with("weapon_archetype_projectile.gd"): _spawned += 1
func _ready() -> void:
	get_tree().node_added.connect(_on_node)
	CR.set_selected_character(CR.get_character_by_id("parkour_class"))
	var root_n: Node = (load("res://scenes/level_plane_1.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(root_n)
	for i in 5: await get_tree().process_frame
	var pl: Node = root_n.find_child("Player", true, false)
	var st: Dictionary = Engine.get_meta("infinity_train_inventory_state")
	print("equipped at start=", (st["equipped_weapon"] as Dictionary).get("archetype"), " count=", (st["equipped_weapon"] as Dictionary).get("count"))
	var items: Array = []
	for it in st["grid"]:
		if it is Dictionary and not it.is_empty(): items.append(it)
	print("grid size=", items.size())
	var ui: Object = pl.get("inventory_ui")
	ui.call("refresh_from_state", Engine.get_meta("infinity_train_inventory_state"), "Tab")
	var grid: Array = ui.get("_state")["grid"]
	for gi in grid.size():
		var it: Variant = grid[gi]
		if not (it is Dictionary) or (it as Dictionary).is_empty():
			continue
		var arch := str((it as Dictionary).get("archetype", ""))
		if arch == "throwing_knife":
			continue
		# the real UI path: click the bag item (goes to the G slot), press G (swap_offhand), then attack
		ui.call("_quick_action", "grid", gi)
		var swapped: bool = ui.call("swap_offhand")
		var st3: Dictionary = Engine.get_meta("infinity_train_inventory_state")
		var eqa := str((st3["equipped_weapon"] as Dictionary).get("archetype", ""))
		_spawned = 0
		var ok: bool = preload("res://scripts/weapon_archetype_combat.gd").intercept(root_n)
		await get_tree().create_timer(1.0).timeout
		var st4: Dictionary = Engine.get_meta("infinity_train_inventory_state")
		print(arch, " swapped=", swapped, " in_hand=", eqa, " intercept=", ok, " spawned=", _spawned, " hand count ", (st3["equipped_weapon"] as Dictionary).get("count"), "->", (st4["equipped_weapon"] as Dictionary).get("count"), " offhand=", (st4.get("offhand", {}) as Dictionary).get("archetype", "-"))
		await get_tree().create_timer(0.6).timeout
		ui.call("swap_offhand") # put it away again (G again)
	get_tree().quit(0)
func _count_proj(n: Node) -> int:
	var c := 0
	for ch in n.find_children("*", "Node3D", true, false):
		var sc = ch.get_script()
		if sc != null and str(sc.resource_path).ends_with("weapon_archetype_projectile.gd"): c += 1
	return c
