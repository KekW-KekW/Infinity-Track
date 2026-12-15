extends RefCounted
## Inventory items for the 46 archetype weapons (weapon_archetypes_manager.gd), for the weapon drop pool
## (ShopManager.roll_weapon_item: chests, boss rewards, the 25% bonus weapon roll).
## An archetype item is a normal weapon dictionary plus "archetype" (the manager id). Its "element" drives the 1.5x triangle
## exactly like the shop blades; its "rarity" (rolled by ItemRarity.roll_item) picks the rarity model and stats.
## player.gd builds the model for it (no .glb), weapon_archetype_combat.gd fights with it.

const Manager := preload("res://scripts/weapon_archetypes_manager.gd")
const ICON_DIR := "res://assets/weapons/archetype_icons/"

static var _mgr: Node

static func manager() -> Node:
	if _mgr == null:
		_mgr = Manager.new() # table only; never added to the tree
	return _mgr

static func archetype_ids() -> Array[String]:
	return manager().call("all_ids")

## A fresh, unrolled item ("rarity" / "stats" come from ItemRarity.roll_item). element "" = the weapon's own colours.
static func make_item(id: String, element: String = "") -> Dictionary:
	var m := manager()
	var d: Dictionary = m.call("get_archetype", id)
	if d.is_empty():
		return {}
	var tier := str(d.get("tier", "low"))
	var kb := "LOW" if tier == "low" else ("MEDIUM" if tier == "medium" else "BIG")
	var desc := "%s. %s. %s knockback, %s." % [str(d.get("purpose", "")), str(d.get("style", "")), kb, str(d.get("range_label", "")).to_lower()]
	if element != "":
		desc += " Element: %s." % element
	return {
		"id": "weapon_arch_%s_%d_%d" % [id, Time.get_ticks_msec(), randi() % 100000],
		"archetype": id,
		"type": "weapon",
		"name": str(m.call("element_name", id, element)),
		"element": element,
		"model_path": "",
		"icon_path": ICON_DIR + id + ".png",
		"category": "RIGHT HAND // %s%s" % [str(d.get("weapon_class", "WEAPON")).to_upper(), (" // " + element.to_upper()) if element != "" else ""],
		"description": desc,
	}
