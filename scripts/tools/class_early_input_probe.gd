extends Node
## Headless probe (no window): PROBE_ID=<roster id> Godot --headless --path . res://scenes/class_early_input_probe.tscn
## Loads the tutorial car (level_plane_1) as that class and, from the very first frames after the scene is ready,
## presses Tab (inventory) and the primary attack, printing what happened. Dev tool only, not used by the game.
const CR := preload("res://scripts/character_roster.gd")

func _ready() -> void:
	var which := OS.get_environment("PROBE_ID")
	if which == "":
		which = "armored_astronaut"
	CR.set_selected_character(CR.get_character_by_id(which))
	var scene_root: Node = (load("res://scenes/level_plane_1.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(scene_root)
	await get_tree().process_frame
	await get_tree().process_frame
	var pl: Node = scene_root.find_child("Player", true, false)
	print("PROBE class=", which, " player=", pl != null)
	for frame in [1, 2, 3]:
		await get_tree().process_frame
		var tab := InputEventKey.new()
		tab.keycode = KEY_TAB
		tab.physical_keycode = KEY_TAB
		tab.pressed = true
		pl.call("_input", tab)
		print("frame ", frame, ": controls_enabled=", pl.get("controls_enabled"), " Tab -> inventory_open=", pl.get("inventory_open"))
		if pl.get("inventory_open"):
			pl.call("_set_inventory_open", false, false)
	# primary attack: left mouse press through the player's input, then the tutorial's own handler
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	var before := int(pl.get("action_clip_until_msec"))
	var ss: Object = pl.get("spell_system")
	if ss != null:
		print("staff/spell handle_input consumed click=", ss.call("handle_input", click))
	pl.call("_input", click)
	var tm: Node = null
	for n in scene_root.find_children("*", "Node", true, false):
		var sc = n.get_script()
		if sc != null and str(sc.resource_path).ends_with("tutorial_manager.gd"):
			tm = n
	if tm != null:
		tm.call("_try_slash")
	for i in 3:
		await get_tree().process_frame
	var combat: Node = tm.get_node_or_null("WeaponArchetypeCombat") if tm != null else null
	print("attack: action clip started=", int(pl.get("action_clip_until_msec")) > before, " archetype combat node=", combat != null,
		" spell_system=", pl.get("spell_system") != null)
	if combat != null:
		print("combat _next_msec set=", int(combat.get("_next_msec")) > 0)
	var hud := scene_root.find_child("WeaponHUD", true, false)
	print("done")
	get_tree().quit(0)
