extends RefCounted
## Inventory items for the 46 archetype weapons (weapon_archetypes_manager.gd), for the weapon drop pool
## (ShopManager.roll_weapon_item: chests, boss rewards, the 25% bonus weapon roll).
## An archetype item is a normal weapon dictionary plus "archetype" (the manager id). Its "element" drives the 1.5x triangle
## exactly like the shop blades; its "rarity" (rolled by ItemRarity.roll_item) picks the rarity model and stats.
## player.gd builds the model for it (no .glb), weapon_archetype_combat.gd fights with it.

const Manager := preload("res://scripts/weapon_archetypes_manager.gd")
const ICON_DIR := "res://assets/weapons/archetype_icons/"

static var _mgr: Node

## Dec 16 weapon overhaul rarity / element rules (shop_manager.gd roll_weapon_item and the GET ANYTHING cheat follow them).
## Lowest rarity a weapon can exist at (0 Common .. 4 Legendary). Weapons not listed: any rarity.
static var min_rarity: Dictionary = {"chainsaw": 3, "whip": 3, "kusarigama": 2, "battleaxe": 2,
	"shuriken": 2, "kunai": 2, "tomahawk": 2, "chakram": 2, "pilum": 2, "javelin": 2, "throwing_club": 2, "bolas": 2} # throwables: Rare+ except knife + dart
## The kusarigama only rolls these elements, and always one of kusarigama_statuses on top.
static var kusarigama_elements: Array[String] = ["Fire", "Earth", "Water"]
static var kusarigama_statuses: Array[String] = ["bleed", "poison"]
## The harpoon only rolls one of these statuses (it applies it on every hit). Its element follows the status.
static var harpoon_statuses: Array[String] = ["chill", "bleed", "poison"]
static var harpoon_status_element: Dictionary = {"chill": "Frozen", "bleed": "", "poison": "Poison"}
## Throws a new harpoon has (weapon_specials.gd harpoon_uses is the same number for older items without "uses_left").
static var harpoon_start_uses: int = 5
## The battleaxe only rolls Bleed or Chill (Chill = the Frozen element, which chills on hit).
static var battleaxe_statuses: Array[String] = ["bleed", "chill"]
static var battleaxe_status_element: Dictionary = {"chill": "Frozen", "bleed": ""}
## Ammo capacity per ranged archetype (item key "ammo"). New items start full. The bow holds 30 arrows.
## Refill from anywhere (e.g. a shop ammo crate) with WeaponDrops.refill_item_ammo(item) or WeaponDrops.refill_all_ammo(player).
static var ammo_capacity: Dictionary = {"bow": 30}
## Magazine guns: Vector2i(rounds per magazine, most magazines carried). Item keys "mag" (loaded) + "reserve".
## Full = one loaded magazine + the rest in reserve (pistol 12 + 60 = 6 mags, machine gun 30 + 90 = 4 mags).
static var gun_magazines: Dictionary = {"pistol": Vector2i(12, 6), "machine_gun": Vector2i(30, 4), "shotgun": Vector2i(8, 4), "sniper_rifle": Vector2i(10, 3)}
## Explosives the grenade launcher can fire (load one onto it in the inventory; each shot uses one). The launcher has no
## ammo of its own and the ammo crate never refills it.
static var launcher_ammo: Array[String] = ["frag_grenade", "pipe_bomb", "dynamite", "flashbang", "smoke_grenade", "incendiary_grenade", "molotov"]
## Explosives stack in one inventory slot up to this many (item key "count"; no key = 1).
static var explosive_stack_max: int = 6
## Category 7 throwing weapons stack per slot up to these caps (7.1 = 10, 7.2 = 5, 7.3 = 3) and each throw uses one.
static var throwable_stack_max: Dictionary = {"throwing_knife": 10, "dart": 10, "shuriken": 10, "kunai": 10,
	"tomahawk": 5, "chakram": 5, "pilum": 5, "javelin": 3, "throwing_club": 3, "bolas": 3}
const STATUS_LABEL := {"bleed": "Bleed", "poison": "Poison", "chill": "Chill"}

static func ammo_max(archetype_id: String) -> int:
	return int(ammo_capacity.get(archetype_id, 0))

## Magazine state of a gun item: {"mag", "reserve", "size", "max_reserve"}, or {} if it is not a magazine gun.
## Old items without the keys count as full.
static func gun_of(item: Dictionary) -> Dictionary:
	var arch := str(item.get("archetype", ""))
	if not gun_magazines.has(arch):
		return {}
	var g: Vector2i = gun_magazines[arch]
	var max_res := g.x * maxi(g.y - 1, 0)
	return {"mag": int(item.get("mag", g.x)), "reserve": int(item.get("reserve", max_res)), "size": g.x, "max_reserve": max_res}

## Shots left in an item (old items without the key count as full). -1 = this weapon uses no single ammo pool.
static func ammo_of(item: Dictionary) -> int:
	var cap := ammo_max(str(item.get("archetype", "")))
	return int(item.get("ammo", cap)) if cap > 0 else -1

## Fills one item dictionary to its capacity. Returns true if it took any ammo.
static func refill_item_ammo(item: Dictionary) -> bool:
	var g := gun_of(item)
	if not g.is_empty():
		if int(g["mag"]) >= int(g["size"]) and int(g["reserve"]) >= int(g["max_reserve"]):
			return false
		item["mag"] = int(g["size"])
		item["reserve"] = int(g["max_reserve"])
		return true
	var cap := ammo_max(str(item.get("archetype", "")))
	if cap <= 0 or ammo_of(item) >= cap:
		return false
	item["ammo"] = cap
	return true

## Fills every ammo weapon in the inventory (equipped + grid). Refreshes the inventory UI when `player` is given.
## Returns how many weapons took ammo.
static func refill_all_ammo(player: Node = null) -> int:
	const KEY := "infinity_train_inventory_state"
	if not Engine.has_meta(KEY):
		return 0
	var st: Dictionary = (Engine.get_meta(KEY) as Dictionary).duplicate(true)
	var n := 0
	var eq: Variant = st.get("equipped_weapon", {})
	if eq is Dictionary and refill_item_ammo(eq):
		n += 1
	for it: Variant in st.get("grid", []):
		if it is Dictionary and refill_item_ammo(it):
			n += 1
	Engine.set_meta(KEY, st)
	var ui: Variant = player.get("inventory_ui") if player != null else null
	if ui is Object and (ui as Object).has_method("refresh_from_state"):
		(ui as Object).call("refresh_from_state", st, str(player.get("inventory_toggle_key")))
	return n

static func is_explosive(item: Dictionary) -> bool:
	return str(item.get("type", "")) == "weapon" and launcher_ammo.has(str(item.get("archetype", "")))

## Explosives and category 7 throwables stack in one slot.
static func is_stackable(item: Dictionary) -> bool:
	return is_explosive(item) or (str(item.get("type", "")) == "weapon" and throwable_stack_max.has(str(item.get("archetype", ""))))

static func stack_max_of(item: Dictionary) -> int:
	var arch := str(item.get("archetype", ""))
	return int(throwable_stack_max.get(arch, explosive_stack_max)) if throwable_stack_max.has(arch) else explosive_stack_max

## Everything of archetype `arch` in the inventory (all stacks, equipped copy not counted twice).
static func owned_count(arch: String) -> int:
	const KEY := "infinity_train_inventory_state"
	if not Engine.has_meta(KEY):
		return 0
	var n := 0
	for it: Variant in (Engine.get_meta(KEY) as Dictionary).get("grid", []):
		if it is Dictionary and str((it as Dictionary).get("archetype", "")) == arch:
			n += count_of(it)
	return n

static func count_of(item: Dictionary) -> int:
	return maxi(int(item.get("count", 1)), 1)

## Can `a` stack onto `b` (same explosive, rarity and element)?
static func can_stack(a: Dictionary, b: Dictionary) -> bool:
	return is_stackable(a) and is_stackable(b) and str(a.get("archetype")) == str(b.get("archetype")) \
		and int(a.get("rarity", 0)) == int(b.get("rarity", 0)) and str(a.get("element", "")) == str(b.get("element", "")) \
		and str(a.get("id", "")) != str(b.get("id", ""))

## Merges stacks (explosives, throwables) in an inventory grid up to each one's cap. The equipped item (`keep_id`)
## is never emptied into another stack. Returns true if changed.
static func merge_stacks(grid: Array, keep_id: String = "") -> bool:
	var changed := false
	for i in grid.size():
		var a: Variant = grid[i]
		if not (a is Dictionary) or not is_stackable(a) or count_of(a) >= stack_max_of(a):
			continue
		for j in range(i + 1, grid.size()):
			var b: Variant = grid[j]
			if not (b is Dictionary) or not can_stack(b, a) or str((b as Dictionary).get("id", "")) == keep_id:
				continue
			var move := mini(count_of(b), stack_max_of(a) - count_of(a))
			if move <= 0:
				break
			(a as Dictionary)["count"] = count_of(a) + move
			if count_of(b) - move <= 0:
				grid[j] = {}
			else:
				(b as Dictionary)["count"] = count_of(b) - move
			changed = true
			if count_of(a) >= stack_max_of(a):
				break
	return changed

## How many of explosive `archetype` the inventory holds (all stacks).
static func explosive_total(archetype: String) -> int:
	const KEY := "infinity_train_inventory_state"
	if not Engine.has_meta(KEY):
		return 0
	var n := 0
	for it: Variant in (Engine.get_meta(KEY) as Dictionary).get("grid", []):
		if it is Dictionary and is_explosive(it) and str((it as Dictionary).get("archetype")) == archetype:
			n += count_of(it)
	return n

## Uses one explosive of `archetype` from the inventory (smallest stack first). Returns that item (with its rarity /
## element) or {} if there is none. Refreshes the inventory UI when `player` is given.
static func take_explosive(archetype: String, player: Node = null) -> Dictionary:
	const KEY := "infinity_train_inventory_state"
	if not Engine.has_meta(KEY):
		return {}
	var st: Dictionary = (Engine.get_meta(KEY) as Dictionary).duplicate(true)
	var grid: Array = st.get("grid", [])
	var best := -1
	for i in grid.size():
		var it: Variant = grid[i]
		if it is Dictionary and is_explosive(it) and str((it as Dictionary).get("archetype")) == archetype:
			if best < 0 or count_of(it) < count_of(grid[best]):
				best = i
	if best < 0:
		return {}
	var used: Dictionary = (grid[best] as Dictionary).duplicate(true)
	if count_of(grid[best]) <= 1:
		grid[best] = {}
	else:
		(grid[best] as Dictionary)["count"] = count_of(grid[best]) - 1
	Engine.set_meta(KEY, st)
	var ui: Variant = player.get("inventory_ui") if player != null else null
	if ui is Object and (ui as Object).has_method("refresh_from_state"):
		(ui as Object).call("refresh_from_state", st, str(player.get("inventory_toggle_key")))
	return used

static func min_rarity_of(id: String) -> int:
	return int(min_rarity.get(id, 0))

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
	var status := ""
	match id:
		"kusarigama":
			if not kusarigama_elements.has(element) and not kusarigama_elements.is_empty():
				element = kusarigama_elements[randi() % kusarigama_elements.size()]
			status = kusarigama_statuses[randi() % kusarigama_statuses.size()] if not kusarigama_statuses.is_empty() else ""
		"harpoon":
			status = harpoon_statuses[randi() % harpoon_statuses.size()] if not harpoon_statuses.is_empty() else ""
			element = str(harpoon_status_element.get(status, element))
		"battleaxe":
			status = battleaxe_statuses[randi() % battleaxe_statuses.size()] if not battleaxe_statuses.is_empty() else ""
			element = str(battleaxe_status_element.get(status, element))
	var tier := str(d.get("tier", "low"))
	var kb := "LOW" if tier == "low" else ("MEDIUM" if tier == "medium" else "BIG")
	var desc := "%s. %s. %s knockback, %s." % [str(d.get("purpose", "")), str(d.get("style", "")), kb, str(d.get("range_label", "")).to_lower()]
	if element != "":
		desc += " Element: %s." % element
	var wname := str(m.call("element_name", id, element))
	if status != "":
		wname += " (%s)" % str(STATUS_LABEL.get(status, status.capitalize()))
		desc += " Every hit inflicts %s." % str(STATUS_LABEL.get(status, status)).to_upper()
	var item := {
		"id": "weapon_arch_%s_%d_%d" % [id, Time.get_ticks_msec(), randi() % 100000],
		"archetype": id,
		"type": "weapon",
		"name": wname,
		"element": element,
		"model_path": "",
		"icon_path": ICON_DIR + id + ".png",
		"category": "RIGHT HAND // %s%s" % [str(d.get("weapon_class", "WEAPON")).to_upper(), (" // " + element.to_upper()) if element != "" else ""],
		"description": desc,
	}
	if status != "":
		item["status"] = status
		item["category"] = str(item["category"]) + " // " + status.to_upper()
	if id == "harpoon":
		item["uses_left"] = harpoon_start_uses
	if ammo_max(id) > 0:
		item["ammo"] = ammo_max(id)
	if gun_magazines.has(id):
		var gm: Vector2i = gun_magazines[id]
		item["mag"] = gm.x
		item["reserve"] = gm.x * maxi(gm.y - 1, 0)
	return item
