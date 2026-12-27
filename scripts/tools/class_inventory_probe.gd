## Headless probe (no window): PROBE_ID=<roster id> PROBE_SCENE=res://scenes/level_plane_1.tscn Godot --headless --path . res://scenes/class_inventory_probe.tscn
## Loads the scene as that class, sends Tab, hovers every bag slot, prints equipped weapon + bag. Dev tool only, not used by the game.
extends Node
const CR := preload("res://scripts/character_roster.gd")
func _ready() -> void:
	var ids: Array = []
	for c in CR.CHARACTERS: ids.append(str(c["id"]))
	var which := OS.get_environment("PROBE_ID")
	if which == "": which = ids[0]
	print("PROBE class=", which)
	var prof := CR.get_character_by_id(which)
	CR.set_selected_character(prof)
	var ps: PackedScene = load(OS.get_environment("PROBE_SCENE") if OS.get_environment("PROBE_SCENE") != "" else "res://scenes/testing_room_1.tscn")
	var root_n := ps.instantiate()
	get_tree().root.add_child.call_deferred(root_n)
	for i in 60: await get_tree().process_frame
	var pl := root_n.find_child("Player", true, false)
	if pl == null:
		for n in root_n.find_children("*", "CharacterBody3D", true, false): pl = n
	print("player=", pl)
	if pl == null: get_tree().quit(1); return
	var ev := InputEventKey.new()
	ev.keycode = KEY_TAB
	ev.physical_keycode = KEY_TAB
	ev.pressed = true
	print("controls_enabled=", pl.get("controls_enabled"), " sitting=", pl.get("is_sitting"))
	Input.parse_input_event(ev)
	for i in 30: await get_tree().process_frame
	print("after Tab event inventory_open=", pl.get("inventory_open"))
	if not pl.get("inventory_open"):
		pl.call("_input", ev)
		print("after direct _input inventory_open=", pl.get("inventory_open"))
	pl.call("_set_inventory_open", true, false)
	for i in 30: await get_tree().process_frame
	var ui = pl.inventory_ui
	for slot in ui.get("_grid_slots"):
		ui.call("_on_slot_hover", slot, true)
		ui.call("_on_slot_hover", slot, false)
	for k in ["offhand"]:
		pass
	print("hover ok")
	print("ui=", ui, " panel_visible=", ui.get("_panel").visible if ui and ui.get("_panel") else "n/a", " open=", ui.get("_open_state") if ui else "")
	print("inventory_open=", pl.get("inventory_open"), " ui_open=", pl.inventory_ui.get("_open") if pl.inventory_ui else "noui")
	var st: Dictionary = Engine.get_meta("infinity_train_inventory_state")
	print("equipped=", (st.get("equipped_weapon", {}) as Dictionary).get("archetype", (st.get("equipped_weapon", {}) as Dictionary).get("id")))
	var names := []
	for it in st.get("grid", []):
		if it is Dictionary and not it.is_empty(): names.append("%s x%s r%s mag=%s/%s" % [it.get("archetype", it.get("id")), it.get("count", 1), it.get("rarity", "-"), it.get("mag", "-"), it.get("reserve", "-")])
	print("grid=", names)
	pl.call("_set_inventory_open", false, false)
	var combat: Node = null
	for n in get_tree().root.find_children("*", "Node", true, false):
		var sc = n.get_script()
		if sc != null and str(sc.resource_path).ends_with("weapon_archetype_combat.gd"): combat = n
	print("combat=", combat)
	if combat != null:
		for k in 6:
			print("try_attack ->", combat.call("try_attack"))
			for i in 40: await get_tree().process_frame
	Input.parse_input_event(ev)
	for i in 30: await get_tree().process_frame
	print("after shots Tab inventory_open=", pl.get("inventory_open"))
	var st2: Dictionary = Engine.get_meta("infinity_train_inventory_state")
	print("eq after=", st2.get("equipped_weapon", {}))
	get_tree().quit(0)
