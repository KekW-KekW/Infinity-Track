extends Node
## Headless probe: Train Runner in the tutorial car; for each melee throwable (and grenades) a dummy target is placed in reach, one throw
## is made and the flight is logged: locked-on?, closest approach to the target, flight time, peak height (arc kept?). Also a no-target throw.
const CR := preload("res://scripts/character_roster.gd")
const DUMMY := """extends Node3D
var alive := true
var hp := 999.0
func get_hit_center() -> Vector3:
	return global_position + Vector3(0, 1.0, 0)
func take_hit(_a = null, _b = null, _c = null) -> void:
	pass
"""
var proj: Node3D
var root_n: Node
func _on_node(n: Node) -> void:
	var sc = n.get_script()
	if sc != null and str(sc.resource_path).ends_with("weapon_archetype_projectile.gd"): proj = n as Node3D
func _ready() -> void:
	CR.set_selected_character(CR.get_character_by_id("parkour_class"))
	root_n = (load("res://scenes/level_plane_1.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(root_n)
	for i in 5: await get_tree().process_frame
	get_tree().node_added.connect(_on_node)
	for t in get_tree().get_nodes_in_group("blade_target"):
		t.remove_from_group("blade_target")
	var pl: Node3D = root_n.find_child("Player", true, false)
	var ids := ["throwing_knife", "dart", "shuriken", "kunai", "tomahawk", "chakram", "pilum", "javelin", "throwing_club", "bolas", "frag_grenade", "molotov", "caltrops", "boomerang"]
	var reach := {"throwing_knife": 6.1, "dart": 6.1, "shuriken": 6.1, "kunai": 6.1, "tomahawk": 9.1, "chakram": 9.1, "pilum": 12.2, "javelin": 12.2, "throwing_club": 12.2, "bolas": 12.2, "frag_grenade": 8.5, "molotov": 8.5, "caltrops": 3.2, "boomerang": 10.0}
	for id in ids:
		for with_target in [true, false]:
			var tgt: Node3D = null
			if with_target:
				tgt = Node3D.new()
				var gs := GDScript.new()
				gs.source_code = DUMMY
				gs.reload()
				tgt.set_script(gs)
				root_n.add_child(tgt)
				tgt.add_to_group("blade_target")
				var d: float = float(reach[id]) - 0.8
				tgt.global_position = pl.global_position + Vector3(1.2, 0.0, -d) # a little off the aim line
			_equip(id)
			proj = null
			var t0 := Time.get_ticks_msec()
			preload("res://scripts/weapon_archetype_combat.gd").intercept(root_n)
			var best := 999.0
			var peak := 0.0
			var homed := false
			var end_t := 0.0
			var start_y := pl.global_position.y + 1.25
			for i in 90:
				await get_tree().process_frame
				if proj != null and is_instance_valid(proj):
					peak = maxf(peak, proj.global_position.y - start_y)
					if tgt != null:
						best = minf(best, proj.global_position.distance_to(tgt.global_position + Vector3(0, 1, 0)))
					homed = homed or proj.get("_home") != null
					end_t = (Time.get_ticks_msec() - t0) / 1000.0
					if bool(proj.get("_done")): break
				elif proj != null:
					break
			var far := (proj.global_position.distance_to(tgt.global_position + Vector3(0, 1, 0)) if (proj != null and is_instance_valid(proj) and tgt != null) else -1.0)
			print(id, " target=", with_target, " locked=", homed, " closest=", snappedf(best, 0.01), " peak_h=", snappedf(peak, 0.01), " final_dist=", snappedf(far, 0.01), " t=", snappedf(end_t, 0.01), " reach=", reach[id])
			if tgt != null:
				tgt.remove_from_group("blade_target")
				tgt.queue_free()
			await get_tree().create_timer(1.0).timeout
	get_tree().quit(0)
func _equip(id: String) -> void:
	var st: Dictionary = Engine.get_meta("infinity_train_inventory_state")
	var WD := preload("res://scripts/weapon_drops.gd")
	var it: Dictionary = WD.make_item(id)
	it["count"] = 50
	st = st.duplicate(true)
	st["equipped_weapon"] = it
	Engine.set_meta("infinity_train_inventory_state", st)
