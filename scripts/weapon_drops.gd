extends RefCounted
## Inventory items for the 46 archetype weapons (weapon_archetypes_manager.gd), for the weapon drop pool
## (ShopManager.roll_weapon_item: chests, boss rewards, the 25% bonus weapon roll).
## An archetype item is a normal weapon dictionary plus "archetype" (the manager id). Its "element" drives the 1.5x triangle
## exactly like the shop blades; its "rarity" (rolled by ItemRarity.roll_item) picks the rarity model and stats.
## player.gd builds the model for it (no .glb), weapon_archetype_combat.gd fights with it.

const Manager := preload("res://scripts/weapon_archetypes_manager.gd")
const Ascension := preload("res://scripts/ascension.gd")
const ICON_DIR := "res://assets/weapons/archetype_icons/"

static var _mgr: Node

## Dec 16 weapon overhaul rarity / element rules (shop_manager.gd roll_weapon_item and the GET ANYTHING cheat follow them).
## Lowest rarity a weapon can exist at (0 Common .. 4 Legendary). Weapons not listed: any rarity.
static var min_rarity: Dictionary = {"kusarigama": 2, "grenade_launcher": 3, "six_shooter": 2, "machine_gun": 2, "shotgun": 2, "sniper_rifle": 2,
	"throwing_knife": 1, "dart": 1, "shuriken": 1, "kunai": 1, "tomahawk": 1, "chakram": 1, "pilum": 1, "javelin": 1}
## Highest rarity a weapon can exist at. Weapons not listed: Legendary. These throwables are Uncommon only.
static var max_rarity: Dictionary = {"throwing_knife": 1, "dart": 1, "shuriken": 1, "kunai": 1, "tomahawk": 1, "chakram": 1, "pilum": 1, "javelin": 1}
## Element tokens: Fire / Water / Earth / Frozen (Cryo) / Poison are real elements; "Bleed" is not an element, it is the
## Bleed status (item "status" = "bleed", element ""). Weapons listed here roll ONLY these (uniformly). Not listed = the old pool.
const ALL_ELEMENTS: Array[String] = ["Fire", "Water", "Earth", "Frozen", "Poison", "Bleed"]
static var allowed_elements: Dictionary = {
	"glaive": ALL_ELEMENTS, "morning_star": ALL_ELEMENTS, "greatsword": ALL_ELEMENTS, "lance": ALL_ELEMENTS,
	"harpoon": ALL_ELEMENTS, "boomerang": ALL_ELEMENTS, "bow": ALL_ELEMENTS,
	"throwing_knife": ALL_ELEMENTS, "dart": ALL_ELEMENTS, "shuriken": ALL_ELEMENTS, "kunai": ALL_ELEMENTS,
	"tomahawk": ALL_ELEMENTS, "chakram": ALL_ELEMENTS, "pilum": ALL_ELEMENTS, "javelin": ALL_ELEMENTS,
	"cleaver": ["Fire", "Water", "Bleed", "Frozen", "Poison"],
	"tonfa": ["Fire", "Earth", "Water", "Frozen", "Poison"],
	"nunchaku": ["Fire", "Earth", "Frozen", "Poison"],
	"claws": ["Bleed"], "chainsaw": ["Bleed"],
	"katana": ["Fire", "Bleed", "Frozen", "Poison"], "rapier": ["Fire", "Bleed", "Frozen", "Poison"],
	"scimitar": ["Fire", "Bleed", "Frozen", "Poison"], "machete": ["Fire", "Bleed", "Frozen", "Poison"],
	"club": ["Earth", "Water", "Fire", "Frozen", "Poison"], # Club / Bat (the Bat's extra Bleed is not included)
	"zweihander": ["Fire", "Earth", "Water", "Bleed", "Poison"], "fire_axe": ["Fire", "Earth", "Water", "Bleed", "Poison"],
	"scythe": ["Frozen", "Poison", "Bleed"],
	"trident": ["Water", "Frozen"],
	"battleaxe": ["Bleed", "Frozen", "Poison"],
	"sledgehammer": ["Frozen", "Poison"], "whip": ["Frozen", "Poison"],
	"throwing_club": ["Frozen", "Bleed"], "bolas": ["Frozen", "Bleed"],
}
## Fixed element per item (never rolled): "" = no element, "Bleed" = base Bleed status, else that element.
static var fixed_element: Dictionary = {"frag_grenade": "", "pipe_bomb": "", "dynamite": "", "flashbang": "", "smoke_grenade": "", "grenade_launcher": "",
	"caltrops": "Bleed", "molotov": "Fire", "incendiary_grenade": "Fire", "six_shooter": "",
	"pistol": "", "machine_gun": "", "shotgun": "", "sniper_rifle": ""} # guns: no Bleed, no element (user Dec 25)
## Elements that can roll at any rarity; every other element / Bleed can only roll Rare (2) and above.
static var free_rarity_elements: Array[String] = ["Fire", "Water", "Earth"]
static var other_element_min_rarity: int = 2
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
## Ammo capacity per ranged archetype (item key "ammo"). New items start full. The bow holds 60 arrows (doubled Dec 20).
## Refill from anywhere (e.g. a shop ammo crate) with WeaponDrops.refill_item_ammo(item) or WeaponDrops.refill_all_ammo(player).
static var ammo_capacity: Dictionary = {"bow": 60}
## Magazine guns: Vector2i(rounds per magazine, most magazines carried). Item keys "mag" (loaded) + "reserve".
## Full = one loaded magazine + the rest in reserve (pistol 12 + 132 = 12 mags, machine gun 30 + 210 = 8 mags). Magazine counts doubled Dec 20.
# Six-Shooter: 6 in the cylinder + 48 reserve (6 x (9 - 1)).
static var gun_magazines: Dictionary = {"pistol": Vector2i(12, 12), "six_shooter": Vector2i(6, 9), "machine_gun": Vector2i(30, 8), "shotgun": Vector2i(8, 8), "sniper_rifle": Vector2i(10, 6)}
## Explosives the grenade launcher can fire (load one onto it in the inventory; each shot uses one). The launcher has no
## ammo of its own and the ammo crate never refills it.
static var launcher_ammo: Array[String] = ["frag_grenade", "pipe_bomb", "dynamite", "flashbang", "smoke_grenade", "incendiary_grenade", "molotov"]
## Explosives stack in one inventory slot up to this many (item key "count"; no key = 1).
static var explosive_stack_max: int = 6
## Category 7 throwing weapons stack per slot up to these caps (7.1 = 10, 7.2 = 5, 7.3 = 3) and each throw uses one.
## Dec 26: every source of Throwing Knives (class start, drops, vending / shop full stacks, stack cap) gives this many times the old amount.
static var throwing_knife_amount_scale: int = 5
static var throwable_stack_max: Dictionary = {"throwing_knife": 10 * throwing_knife_amount_scale, "dart": 10, "shuriken": 10, "kunai": 10,
	"tomahawk": 5, "chakram": 5, "pilum": 5, "javelin": 3, "throwing_club": 3, "bolas": 3}
const STATUS_LABEL := {"bleed": "Bleed", "poison": "Poison", "chill": "Chill"}

## `base` pieces of `arch` after the Throwing Knife amount scale (other weapons unchanged).
static func scaled_count(arch: String, base: int) -> int:
	return base * maxi(throwing_knife_amount_scale, 1) if arch == "throwing_knife" else base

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

## Non-stackable weapons that may still sit in the G slot (user, Dec 20: the bow).
static var g_slot_extra_ids: PackedStringArray = PackedStringArray(["bow"])

static func is_g_weapon(item: Dictionary) -> bool:
	return is_stackable(item) or (str(item.get("type", "")) == "weapon" and g_slot_extra_ids.has(str(item.get("archetype", ""))))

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

## Weapons rolled by their own older rules (kusarigama: Fire / Earth / Water + bleed or poison); the element rules skip them.
static var legacy_roll_ids: Array[String] = ["kusarigama"]
## Weapons whose Frozen / Poison token also sets a "chill" / "poison" status (their combat code reads item["status"]).
static var status_weapons: Array[String] = ["harpoon", "battleaxe"]

## Element tokens weapon `id` may roll (see allowed_elements / fixed_element). Unlisted weapons roll any token.
static func tokens_of(id: String) -> Array:
	var base: Array
	if fixed_element.has(id):
		base = [] if str(fixed_element[id]) == "" else [str(fixed_element[id])]
	else:
		base = (allowed_elements[id] as Array) if allowed_elements.has(id) else ALL_ELEMENTS
	var banned := _banned_for(id) # ascension 20-22: no Poison / Bleed / Chilled weapons
	if banned.is_empty():
		return base
	return base.filter(func(t) -> bool: return not banned.has(str(t)))

## Banned element tokens for weapon `id` (guns keep spawning at level 21 but lose their base Bleed: plain damage).
static func _banned_for(id: String) -> Array:
	return Ascension.banned_tokens()

## True when ascension rules (19-22) remove weapon `id` from every drop / shop pool.
static func banned_by_ascension(id: String) -> bool:
	if Ascension.active(19) and Ascension.GRENADE_IDS.has(id):
		return true
	var banned := _banned_for(id)
	if banned.is_empty():
		return false
	var orig: Array
	if fixed_element.has(id):
		orig = [] if str(fixed_element[id]) == "" else [str(fixed_element[id])]
	else:
		orig = (allowed_elements[id] as Array) if allowed_elements.has(id) else ALL_ELEMENTS
	if orig.is_empty() or gun_magazines.has(id):
		return false # guns are never removed: with Bleed banned they just roll no status
	return tokens_of(id).is_empty() # every element it could roll is banned

## Lowest / highest rarity weapon `id` can exist at, as Vector2i(lowest, highest): min_rarity / max_rarity, plus the rule that
## a weapon whose every token is Bleed / Frozen / Poison can only be Rare+. Fixed-element items and Uncommon-only throwables skip it.
static func rarity_range_of(id: String) -> Vector2i:
	var lo := int(min_rarity.get(id, 0))
	var hi := int(max_rarity.get(id, 4))
	var toks := tokens_of(id)
	if hi > 1 and not fixed_element.has(id) and not legacy_roll_ids.has(id) and not toks.is_empty() \
			and toks.all(func(t) -> bool: return not free_rarity_elements.has(str(t))):
		lo = maxi(lo, other_element_min_rarity)
	return Vector2i(lo, maxi(hi, lo))

static func min_rarity_of(id: String) -> int:
	return rarity_range_of(id).x

static func max_rarity_of(id: String) -> int:
	return rarity_range_of(id).y

## Picks a token weapon `id` may roll at `rarity`: Fire / Water / Earth any time, Bleed / Frozen / Poison from
## other_element_min_rarity (any time for fixed items and Uncommon-only throwables). "" = no element.
static func pick_token(id: String, rarity: int) -> String:
	var ok: Array = []
	var gate_free := fixed_element.has(id) or int(max_rarity.get(id, 4)) <= 1
	for t in tokens_of(id):
		if gate_free or free_rarity_elements.has(str(t)) or rarity >= other_element_min_rarity:
			ok.append(str(t))
	return str(ok[randi() % ok.size()]) if not ok.is_empty() else ""

## Re-rolls the element / status of an archetype item IN PLACE from its allowed tokens at its already-rolled rarity. Keeps rarity,
## stats, ammo etc. Call after the rarity is rolled. The kusarigama keeps its own rules.
static func refit_element(item: Dictionary) -> Dictionary:
	var id := str(item.get("archetype", ""))
	if id == "" or legacy_roll_ids.has(id) or not bool(manager().call("has_weapon", id)):
		return item
	var fresh := make_item(id, "", pick_token(id, int(item.get("rarity", 0))))
	if fresh.is_empty():
		return item
	for k in item:
		if not fresh.has(k):
			fresh[k] = item[k]
	item.clear()
	item.merge(fresh)
	return item

static func manager() -> Node:
	if _mgr == null:
		_mgr = Manager.new() # table only; never added to the tree
	return _mgr

static func archetype_ids() -> Array[String]:
	var all: Array[String] = manager().call("all_ids")
	if Ascension.run_level < 19:
		return all
	var out: Array[String] = []
	for id in all:
		if not banned_by_ascension(id):
			out.append(id)
	return out

## A fresh, unrolled item ("rarity" / "stats" come from ItemRarity.roll_item). element "" = the weapon's own colours.
static func make_item(id: String, element: String = "", token: String = "-") -> Dictionary:
	var m := manager()
	var d: Dictionary = m.call("get_archetype", id)
	if d.is_empty():
		return {}
	var status := ""
	if token != "-":
		# Dec 18 element rules: the token ("" none, Fire / Water / Earth / Frozen / Poison, Bleed) fixes element + status.
		element = "" if token == "Bleed" else token
		if token == "Bleed":
			status = "bleed"
		elif status_weapons.has(id) and token != "":
			status = "chill" if token == "Frozen" else ("poison" if token == "Poison" else "")
	match id if token == "-" else "":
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
	if id == "throwing_knife" and throwing_knife_amount_scale > 1:
		item["count"] = throwing_knife_amount_scale # one knife pickup / purchase = this many knives
	return item
