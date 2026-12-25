extends Node
const Ascension := preload("res://scripts/ascension.gd")
## Merchant / Shop manager (autoload "ShopManager").
## Every `shop_car_interval`-th car of a run (Car 5, 10, 15 ...) is the Station Shop car (scenes/shop_car_1.tscn,
## inserted into the sequence by RunManager). This autoload owns the shop's prices, stock and purchase logic, and the
## weapon-element sync. The car number comes from RunManager's run state (1-based; the tutorial car is not counted).
## Credits = DataChips.balance. Purchases go into the 8x8 inventory grid (player_inventory_ui.gd state in Engine meta).
## Weapons carry an "element" key; equipping one switches Elements.starting_weapon_element (1.5x triangle).

const DataChips := preload("res://scripts/data_chips.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const ShopMenu := preload("res://scripts/shop_menu.gd")
const CheatState := preload("res://scripts/cheats.gd")
const ItemRarity := preload("res://scripts/item_rarity.gd")
const StimPacks := preload("res://scripts/stim_packs.gd")
const WeaponDrops := preload("res://scripts/weapon_drops.gd")
const ItemPickupScript := preload("res://scripts/item_pickup.gd")
const RelicDefs := preload("res://scripts/relics_poc/relic_defs.gd")
const SpellSystem := preload("res://scripts/spell_system.gd")
const INVENTORY_META_KEY := "infinity_train_inventory_state"
const FONT_PATH := "res://fonts/frosty_ui.tres"
const GRID_CELLS := 64
## Inventory icon per armor slot.
const ARMOR_ICONS := {
	"head": "res://assets/ui/armor/helmet.png",
	"neck": "res://assets/ui/armor/necklace.png",
	"body": "res://assets/ui/armor/chest.png",
	"wrist": "res://assets/ui/armor/gauntlet.png",
	"foot": "res://assets/ui/armor/boot.png",
}

@export_group("Shop Schedule")
## The shop appears on every Nth car of a run (5 = car 5, 10, 15, ...).
@export var shop_car_interval: int = 5
## Shop car scene RunManager inserts on every shop_car_interval-th car.
@export var shop_car_scene: String = "res://scenes/shop_car_1.tscn"
@export_group("Prices (credits)")
## No longer used: the shop's first listing is the HP Stim-Pack, priced by stim_shop_cost (health_hud.gd, "HP Stim-Pack" group).
@export var health_potion_cost: int = 5
@export var random_armor_cost: int = 20
@export var random_weapon_cost: int = 20
@export_group("Stock")
## Max purchases of EACH item per shop visit. When every item is sold out the shop closes.
@export var max_purchases_per_item: int = 3
## Consumables (HP Stim-Packs, grenades, throwables, scrolls) sell as a FULL stack per purchase at the unchanged price.
## false = one item per purchase (old behaviour). Stack sizes come from each item's own cap (stim_pack_max,
## WeaponDrops.throwable_stack_max / explosive_stack_max, SpellSystem.scroll_stack_max).
@export var buy_full_stacks: bool = true
@export_group("Items")
## No longer used: the shop sells HP Stim-Packs now (heal per injection = stim_heal_amount on health_hud.gd).
@export var health_potion_heal_amount: float = 50.0
## Armor the shop can roll. Each: id, name, slot (head/neck/body/wrist/foot), description, stats.
@export var armor_pool: Array[Dictionary] = [
	{"id": "armor_head_visor", "name": "Reactor Visor", "slot": "head", "description": "Tinted helmet visor with a targeting overlay.", "stats": {"defense": 2}},
	{"id": "armor_head_helm", "name": "Plated Helm", "slot": "head", "description": "Heavy ceramic helmet.", "stats": {"defense": 3}},
	{"id": "armor_neck_collar", "name": "Shock Collar", "slot": "neck", "description": "Dampens impact to the neck.", "stats": {"defense": 1}},
	{"id": "armor_neck_gorget", "name": "Alloy Gorget", "slot": "neck", "description": "Rigid alloy throat guard.", "stats": {"defense": 2}},
	{"id": "armor_body_vest", "name": "Kinetic Vest", "slot": "body", "description": "Layered vest that bleeds off force.", "stats": {"defense": 3}},
	{"id": "armor_body_plate", "name": "Bulkhead Plate", "slot": "body", "description": "Salvaged hull plating strapped to the chest.", "stats": {"defense": 5}},
	{"id": "armor_wrist_band", "name": "Pulse Bracer", "slot": "wrist", "description": "Forearm bracer with a pulse shield.", "stats": {"defense": 1}},
	{"id": "armor_wrist_gauntlet", "name": "Steel Gauntlet", "slot": "wrist", "description": "Reinforced glove and bracer.", "stats": {"defense": 2}},
	{"id": "armor_foot_boots", "name": "Mag Boots", "slot": "foot", "description": "Grippy magnetic boots.", "stats": {"defense": 2}},
	{"id": "armor_foot_greaves", "name": "Rail Greaves", "slot": "foot", "description": "Shin and foot armor for long train rides.", "stats": {"defense": 3}},
]
## Elemental weapons the shop can roll. element: Fire | Water | Earth | Frozen.
@export var elemental_weapon_pool: Array[Dictionary] = [
	{"id": "weapon_ember_blade", "name": "Ember Blade", "element": "Fire", "description": "A blade wreathed in plasma flame. Fire deals x1.5 to Earth."},
	{"id": "weapon_tidal_blade", "name": "Tidal Blade", "element": "Water", "description": "A blade of pressurized coolant. Water deals x1.5 to Fire."},
	{"id": "weapon_terra_blade", "name": "Terra Blade", "element": "Earth", "description": "A blade of dense tech-stone. Earth deals x1.5 to Water."},
	{"id": "weapon_rime_blade", "name": "Rime Blade", "element": "Frozen", "description": "A blade of supercooled light. Frozen deals x1.5 to Earth, chills foes, and shatters frozen targets."},
]

@export_group("Weapon Drop Pool")
## Weapons that only drop (chests, bosses, special enemies), never sold: added to elemental_weapon_pool for drops.
@export var drop_only_weapon_pool: Array[Dictionary] = [
	{"id": "weapon_venom_blade", "name": "Venom Blade", "element": "Poison", "description": "A blade dripping neon toxin. Poison keeps eating at a foe after the hit."},
]
## Drops also roll the 46 archetype weapons (weapon_archetypes_manager.gd), each in a random element.
@export var include_archetype_weapons_in_drops: bool = true
## Elements an archetype drop can roll.
@export var archetype_drop_elements: PackedStringArray = PackedStringArray(["Fire", "Water", "Earth", "Frozen", "Poison"])
## Chance (0-1) of an extra weapon after every boss / special enemy kill and every chest opening.
@export_range(0.0, 1.0, 0.01) var bonus_weapon_drop_chance: float = 0.25
## Shop weapon purchases draw from every weapon in the game (shop blades, Venom Blade, all archetype weapons in
## every element), same as roll_weapon_item, with the normal rarity rates. Off = only elemental_weapon_pool.
@export var shop_sells_all_weapons: bool = true

@export_group("Merchant Display")
## The Station Shop car's merchant tray (shop_merchant_menu.gd). The hub vending machine has its own group below.
## Totems ("relic" in code) laid out per shop visit.
@export var shop_relic_count: int = 3
## Data Chips one totem costs.
@export var relic_shop_cost: int = 90
## true = the tray only offers the 16 normal totems; boss totems stay boss-only rewards.
@export var exclude_boss_relics_from_shop: bool = true
## Rarity of each weapon on the tray, left to right (0 Common, 1 Uncommon, 2 Rare, 3 Epic, 4 Legendary).
@export var shop_weapon_rarities: Array[int] = [0, 1, 2, 2, 3, 4]
## Data Chips a weapon costs, by its rarity.
@export var weapon_cost_common: int = 30
@export var weapon_cost_uncommon: int = 60
@export var weapon_cost_rare: int = 90
@export var weapon_cost_epic: int = 120
@export var weapon_cost_legendary: int = 140
## Random armor pieces on the tray (random slot, normal rarity rates).
@export var shop_armor_count: int = 3
## Data Chips an armor piece costs, by its rarity.
@export var armor_cost_common: int = 30
@export var armor_cost_uncommon: int = 60
@export var armor_cost_rare: int = 90
@export var armor_cost_epic: int = 120
@export var armor_cost_legendary: int = 140
## Data Chips one HP Vial costs. A vial refills HP to max and the HP Stim-Pack count to its cap (stim_pack_max).
@export var hp_vial_shop_cost: int = 30
## true = the HP Vial never sells out. false = hp_vial_purchase_limit per shop visit.
@export var unlimited_hp_vials: bool = true
## Only used when unlimited_hp_vials is off.
@export var hp_vial_purchase_limit: int = 3
## true = a vial bought with full HP and full stims is refused (nothing charged). false = it is sold anyway.
@export var hp_vial_refuse_when_full: bool = true

@export_group("Vending Machine")
## The hub vending machine (vending_machine_menu.gd, opened by vending_shop.gd). Its stock is rolled once per hub visit and
## shown behind the glass; rarity is capped by vending_shop.gd max_rarity (default Uncommon). Each product sells once.
## Random normal totems ("relic" in code) behind the glass. Boss totems are never sold here.
@export var vending_relic_count: int = 1
@export var vending_relic_cost: int = 80
## Random armor pieces behind the glass.
@export var vending_armor_count: int = 2
@export var vending_armor_cost: int = 60
## Random weapons behind the glass.
@export var vending_weapon_count: int = 1
@export var vending_weapon_cost: int = 50

@export_group("Grenade Vending Machine")
## The little grenade machine next to the merchant in the Station Shop car (same screen as the hub machine).
## Random throwables behind its glass, rolled once per shop visit; each sells once.
@export var grenade_vending_count: int = 4
## Data Chips one throwable costs.
@export var grenade_vending_cost: int = 50
## Weapons that count as throwables (archetype ids: the explosives and the non-explosive throwables).
@export var grenade_vending_pool: PackedStringArray = PackedStringArray(["frag_grenade", "pipe_bomb", "dynamite", "flashbang", "smoke_grenade", "incendiary_grenade", "molotov", "caltrops", "throwing_knife", "dart", "shuriken", "kunai", "tomahawk", "javelin", "throwing_club", "chakram", "bolas", "pilum"])

@export_group("Melee Vending Machine")
## The melee throwables machine in the Station Shop car (General Store): same screen as the grenade machine, machine id "melee".
## How many different melee throwables it shows per visit.
@export var melee_vending_count: int = 4
## Chips per melee throwable.
@export var melee_vending_cost: int = 40
## Archetype ids it may stock: thrown blades/axes/spears/clubs only, no grenades or explosives.
@export var melee_vending_pool: PackedStringArray = PackedStringArray(["throwing_knife", "shuriken", "kunai", "tomahawk", "javelin", "pilum", "throwing_club", "chakram"])

@export_group("Vending Throwables")
## Extra slots at the end of the hub vending machine (existing slots untouched), each a random category 7 throwing weapon.
@export var vending_throwable_slot_count: int = 3
@export var vending_throwable_cost: int = 40
@export var vending_throwable_pool: PackedStringArray = PackedStringArray(["throwing_knife", "dart", "shuriken", "kunai", "tomahawk", "chakram", "pilum", "javelin", "throwing_club", "bolas"])
## Shown instead of the rarity before purchase; the rarity rolls at the moment you buy (inside the weapon's allowed rarities).
@export var vending_rarity_label_unknown: String = "Rarity ?"
## Rarity roll weights for these slots: Common, Uncommon, Rare, Epic, Legendary.
@export var vending_throwable_rarity_weights: PackedInt32Array = PackedInt32Array([75, 18, 13, 9, 5])

@export_group("Armory")
## The Armory car (scenes/armory_car_1.tscn, armory_car_1.gd): its vendor counter sells every gun and grenade; the General
## Store tray (Merchant Display) never rolls the ids listed here. Gun prices follow weapon_cost_* by rarity, grenades cost
## grenade_vending_cost each.
@export var armory_scene: String = "res://scenes/armory_car_1.tscn"
## Guns sold only at the Armory (archetype ids).
@export var armory_gun_ids: PackedStringArray = PackedStringArray(["pistol", "six_shooter", "machine_gun", "shotgun", "sniper_rifle", "grenade_launcher"])
## Grenades sold only at the Armory (archetype ids).
@export var armory_grenade_ids: PackedStringArray = PackedStringArray(["frag_grenade", "pipe_bomb", "dynamite", "flashbang", "smoke_grenade", "incendiary_grenade", "molotov"])
## How many different guns / grenades the Armory counter shows per visit.
@export var armory_gun_count: int = 5
@export var armory_grenade_count: int = 4
## Highest rarity the guns on the Armory's pegboard wall can roll (0 Common .. 4 Legendary, -1 = no cap).
@export_range(-1, 4) var armory_wall_max_rarity: int = -1

@export_group("Magic Shop")
## The Magic Shop car (scenes/magic_shop_car_1.tscn, magic_shop_car_1.gd): every staff (one of each, random rarity, priced by
## weapon_cost_* like other weapons), every scroll (buy as many as you can carry) and a few totems.
@export var magic_shop_scene: String = "res://scenes/magic_shop_car_1.tscn"
## Price of one scroll (any kind).
@export var magic_scroll_cost: int = 25
## How many totems the Magic Shop shows per visit, and their price.
@export var magic_totem_count: int = 3
@export var magic_totem_cost: int = 90
## Highest rarity the staves can roll (0 Common .. 4 Legendary, -1 = no cap).
@export_range(-1, 4) var magic_staff_max_rarity: int = -1

@export_group("Ammo Crate")
## The ammo crate on the Station Shop counter (ammo_crate_menu.gd): pick ranged weapons from the inventory and refill them.
## Data Chips per weapon refilled.
@export var ammo_refill_cost_per_weapon: int = 10
## The only weapons the crate may refill (archetype ids; user rule Dec 16: never the grenade launcher, it is loaded with grenades).
@export var ammo_crate_weapon_ids: PackedStringArray = PackedStringArray(["bow", "pistol", "six_shooter", "machine_gun", "shotgun", "sniper_rifle"])
## Of the weapons in ammo_crate_weapon_ids, the crate lists those with ammo, and how full a refill makes them comes from WeaponDrops (weapon_drops.gd ammo_capacity,
## gun_magazines, ammo_max, gun_of, refill_item_ammo), so the crate follows every gun that gets an ammo capacity there.

var _font: Font
var _scene: Node
## Products of each vending machine ("hub" | "grenade") for this visit: [{kind: "relic"|"armor"|"weapon"|"throwable", id | item, sold}].
var _vending_stocks: Dictionary = {}
var _vending_stock_scene_ids: Dictionary = {}
## Wares on the merchant tray for this shop visit: {"relics": [{id, sold}], "weapons": [{item, tier, sold}], "vials_bought": int}.
var _merchant_stock: Dictionary = {}
var _merchant_stock_scene_id: int = 0
## The Armory's wall guns for this visit: [{item, sold}] in wall order (armory_wall_stock).
var _armory_wall: Array = []
var _armory_wall_scene_id: int = 0
## The Magic Shop's wares for this visit, in display order (magic_stock): staves, scrolls, totems.
var _magic_stock: Array = []
var _magic_stock_scene_id: int = 0
var _player: Node3D
var _bound_inv_ui: Object
## Purchases made this shop visit, per item kind ("potion" | "armor" | "weapon"). Reset whenever a new car loads.
## "potion" is the HP Stim-Pack listing (the kind keeps its old name so stock / menu code is unchanged).
var purchases: Dictionary = {}

func _ready() -> void:
	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font
	get_tree().root.child_entered_tree.connect(_on_root_child_entered)

# ---------------------------------------------------------------- car tracking

func _on_root_child_entered(node: Node) -> void:
	if node == self or node is Window or false:
		return
	_check_scene.call_deferred()

## 1-based number of the current car in the run (0 = not in a run / not a run car). Uses RunManager's run state.
func current_car_number() -> int:
	var rm := get_node_or_null("/root/RunManager")
	if rm == null or not bool(rm.get("run_active")):
		return 0
	var seq: Array = rm.get("sequence")
	var pos := int(rm.get("_pos"))
	var scene := get_tree().current_scene
	if scene == null or pos < 0 or pos >= seq.size() or str(seq[pos]) != scene.scene_file_path:
		return 0
	return pos + 1

func _check_scene() -> void:
	# RunManager updates its position one frame after the scene change; wait for it.
	for i in 3:
		await get_tree().process_frame
	var scene := get_tree().current_scene
	if scene == null or scene == _scene:
		return
	_scene = scene
	_player = scene.get_node_or_null("Player") as Node3D
	purchases.clear()
	_bind_loadout()

# ---------------------------------------------------------------- weapon element sync

func _bind_loadout() -> void:
	_sync_weapon_element()
	var ui = _player.get("inventory_ui") if _player != null else null
	if ui != null and ui.has_signal("loadout_changed") and not ui.is_connected("loadout_changed", _on_loadout_changed):
		ui.connect("loadout_changed", _on_loadout_changed)

func _on_loadout_changed(inv_state: Dictionary) -> void:
	_apply_weapon_element(inv_state.get("equipped_weapon", {}))

func _sync_weapon_element() -> void:
	if Engine.has_meta(INVENTORY_META_KEY):
		var st = Engine.get_meta(INVENTORY_META_KEY)
		if st is Dictionary:
			_apply_weapon_element((st as Dictionary).get("equipped_weapon", {}))

func _apply_weapon_element(w: Variant) -> void:
	var el := get_node_or_null("/root/Elements")
	if el == null:
		return
	var element := "Fire"
	if w is Dictionary and str((w as Dictionary).get("element", "")) != "":
		element = str((w as Dictionary)["element"])
	el.set("starting_weapon_element", element)

# ---------------------------------------------------------------- purchases

## Buys one of "potion" | "armor" | "weapon". Returns {ok: bool, msg: String}.
## max_tier caps the rarity of the rolled armor/weapon (-1 = no cap; 0 Common .. 4 Legendary). The vending machine passes 1.
func buy(kind: String, max_tier: int = -1) -> Dictionary:
	var cost := price_of(kind)
	if PlayerHealth.is_dead:
		return {"ok": false, "msg": ""}
	if stock_left(kind) <= 0:
		return {"ok": false, "msg": "SOLD OUT"}
	var res := _buy_inner(kind, cost, max_tier)
	if bool(res.get("ok", false)):
		purchases[kind] = int(purchases.get(kind, 0)) + 1
	return res

func stock_left(kind: String) -> int:
	if CheatState.unlimited_shop():
		return CheatState.unlimited_shop_stock_value # cheat: stock never runs out
	return maxi(max_purchases_per_item - int(purchases.get(kind, 0)), 0)

func is_sold_out() -> bool:
	for k in ["potion", "armor", "weapon"]:
		if stock_left(k) > 0:
			return false
	return true

func _buy_inner(kind: String, cost: int, max_tier: int = -1) -> Dictionary:
	if kind == "potion" and StimPacks.is_full():
		# Already carrying the maximum: nothing is charged and no stock is used.
		return {"ok": false, "msg": "STIMS FULL // %d/%d" % [StimPacks.count(), StimPacks.stim_pack_max]}
	if DataChips.balance < cost:
		return {"ok": false, "msg": "NOT ENOUGH CREDITS"}
	match kind:
		"potion":
			# HP Stim-Pack: goes into the stim count (press V to inject) instead of healing on the spot.
			DataChips.spend(cost)
			StimPacks.add(StimPacks.stim_pack_max if buy_full_stacks else 1)
			StimPacks.toast("HP Stim-Pack  %d/%d" % [StimPacks.count(), StimPacks.stim_pack_max])
			return {"ok": true, "msg": "HP STIM-PACK // STIMS %d/%d" % [StimPacks.count(), StimPacks.stim_pack_max]}
		"armor":
			if armor_pool.is_empty():
				return {"ok": false, "msg": "OUT OF STOCK"}
			var a := roll_armor_item(max_tier)
			if not _add_to_inventory(a):
				return {"ok": false, "msg": "INVENTORY FULL"}
			DataChips.spend(cost)
			return {"ok": true, "msg": "%s %s // OVERSHIELD +%d" % [ItemRarity.name_of(int(a.get("rarity", 0))).to_upper(), CheatState.display_name(str(a.get("name", "ARMOR"))).to_upper(), int((a.get("stats", {}) as Dictionary).get("overshield", 0))]}
		"weapon":
			var w: Dictionary = {}
			if shop_sells_all_weapons:
				w = roll_weapon_item(max_tier) # any weapon in the game, normal rarity rates
				if w.is_empty():
					return {"ok": false, "msg": "OUT OF STOCK"}
			else:
				if elemental_weapon_pool.is_empty():
					return {"ok": false, "msg": "OUT OF STOCK"}
				w = elemental_weapon_pool[randi() % elemental_weapon_pool.size()].duplicate(true)
				w["type"] = "weapon"
				w["id"] = "%s_%d" % [w.get("id", "weapon"), Time.get_ticks_msec()]
				w["model_path"] = "res://assets/weapons/laser_light_blade.glb"
				w["icon_path"] = "res://assets/weapons/laser_light_blade.jpg"
				w["category"] = "RIGHT HAND // %s" % str(w.get("element", "")).to_upper()
				ItemRarity.roll_item(w, max_tier) # random rarity -> bonus effects
			if not _add_to_inventory(w):
				return {"ok": false, "msg": "INVENTORY FULL"}
			DataChips.spend(cost)
			return {"ok": true, "msg": "%s %s // ELEMENT: %s" % [ItemRarity.name_of(int(w.get("rarity", 0))).to_upper(), CheatState.display_name(str(w.get("name", "WEAPON"))).to_upper(), str(w.get("element", "")).to_upper()]}
	return {"ok": false, "msg": ""}

# ---------------------------------------------------------------- merchant tray (Station Shop car)

## The tray's wares for the current shop visit (rolled once per car, so closing and reopening shows the same tray).
func merchant_stock() -> Dictionary:
	var scene := get_tree().current_scene
	var sid: int = scene.get_instance_id() if scene != null else 0
	if _merchant_stock.is_empty() or sid != _merchant_stock_scene_id:
		_merchant_stock_scene_id = sid
		var armors: Array = []
		for i in maxi(shop_armor_count, 0):
			var a := roll_armor_item()
			if not a.is_empty():
				armors.append({"item": a, "tier": int(a.get("rarity", 0)), "sold": false})
		_merchant_stock = {"relics": _roll_merchant_relics(), "armors": armors, "weapons": _roll_merchant_weapons(), "vials_bought": 0}
	return _merchant_stock

## Forces a new tray (new totems and weapons).
func reroll_merchant_stock() -> void:
	_merchant_stock = {}

func _roll_merchant_relics() -> Array:
	var live := get_node_or_null("/root/Relics")
	var ids: Array[String] = RelicDefs.ids() if exclude_boss_relics_from_shop else RelicDefs.all_ids()
	var pool: Array[String] = []
	for id in ids:
		if live != null and bool(live.call("has_relic", id)):
			continue # already owned
		if RelicDefs.is_boss(id) and live != null and (live.get("excluded_boss_sets") as PackedStringArray).has(str(RelicDefs.get_def(id).get("boss", ""))):
			continue
		pool.append(id)
	pool.shuffle()
	var out: Array = []
	for i in mini(maxi(shop_relic_count, 0), pool.size()):
		out.append({"id": pool[i], "sold": false})
	return out

func _roll_merchant_weapons() -> Array:
	var out: Array = []
	var used: Dictionary = {}
	for t in shop_weapon_rarities:
		var tier := clampi(int(t), 0, 4)
		var w := _roll_weapon_of_tier(tier, used)
		if not w.is_empty():
			out.append({"item": w, "tier": tier, "sold": false})
	return out

## One weapon of exactly this rarity from the shop's weapon pool (weapons whose lowest rarity is higher are skipped,
## and no weapon type appears twice on one tray while others are left).
func _roll_weapon_of_tier(tier: int, used: Dictionary) -> Dictionary:
	var picks: Array = []
	for b in elemental_weapon_pool + (drop_only_weapon_pool if shop_sells_all_weapons else []):
		picks.append({"key": str((b as Dictionary).get("id", "")), "blade": b})
	if shop_sells_all_weapons and include_archetype_weapons_in_drops:
		for aid in WeaponDrops.archetype_ids():
			if armory_gun_ids.has(str(aid)) or armory_grenade_ids.has(str(aid)):
				continue # guns and grenades are sold at the Armory car only
			if WeaponDrops.min_rarity_of(str(aid)) <= tier and WeaponDrops.max_rarity_of(str(aid)) >= tier:
				picks.append({"key": str(aid), "arch": str(aid)})
	if picks.is_empty():
		return {}
	picks.shuffle()
	var pick: Dictionary = picks[0]
	for p in picks:
		if not used.has(str(p["key"])):
			pick = p
			break
	used[str(pick["key"])] = true
	var w: Dictionary = {}
	if pick.has("arch"):
		var el := archetype_drop_elements[randi() % archetype_drop_elements.size()] if not archetype_drop_elements.is_empty() else ""
		w = WeaponDrops.make_item(str(pick["arch"]), el)
	else:
		w = (pick["blade"] as Dictionary).duplicate(true)
		w["type"] = "weapon"
		w["id"] = "%s_%d_%d" % [w.get("id", "weapon"), Time.get_ticks_msec(), randi() % 1000]
		w["model_path"] = "res://assets/weapons/laser_light_blade.glb"
		w["icon_path"] = "res://assets/weapons/laser_light_blade.jpg"
		w["category"] = "RIGHT HAND // %s" % str(w.get("element", "")).to_upper()
	if w.is_empty():
		return {}
	# Fixed rarity: the rarity roll is pinned to this tier for one roll (same trick as the GET ANYTHING cheat), then restored.
	var was_on := CheatState.cheat_lucky
	var was_chance = CheatState.lucky_chance.duplicate()
	CheatState.cheat_lucky = true
	for i in 5:
		CheatState.lucky_chance[i] = 100 if i == tier else 1
	ItemRarity.roll_item(w)
	CheatState.cheat_lucky = was_on
	CheatState.lucky_chance = was_chance
	WeaponDrops.refit_element(w) # no-op for the plain shop blades
	return w

func weapon_cost_for_tier(tier: int) -> int:
	match clampi(tier, 0, 4):
		0: return weapon_cost_common
		1: return weapon_cost_uncommon
		2: return weapon_cost_rare
		3: return weapon_cost_epic
	return weapon_cost_legendary

func armor_cost_for_tier(tier: int) -> int:
	match clampi(tier, 0, 4):
		0: return armor_cost_common
		1: return armor_cost_uncommon
		2: return armor_cost_rare
		3: return armor_cost_epic
	return armor_cost_legendary

## Price of a tray ware. kind: "relic" | "armor" | "weapon" | "vial"; index = its place in merchant_stock().
func merchant_price(kind: String, index: int = 0) -> int:
	if CheatState.free_shop():
		return 0 # cheat: everything is free
	match kind:
		"relic": return maxi(relic_shop_cost, 0)
		"vial": return maxi(hp_vial_shop_cost, 0)
		"armor":
			var alist: Array = merchant_stock().get("armors", [])
			if index >= 0 and index < alist.size():
				return maxi(armor_cost_for_tier(int((alist[index] as Dictionary).get("tier", 0))), 0)
		"weapon":
			var list: Array = merchant_stock().get("weapons", [])
			if index >= 0 and index < list.size():
				return maxi(weapon_cost_for_tier(int((list[index] as Dictionary).get("tier", 0))), 0)
	return 0

## HP Vials still for sale this visit (-1 = unlimited).
func hp_vials_left() -> int:
	if unlimited_hp_vials or CheatState.unlimited_shop():
		return -1
	return maxi(hp_vial_purchase_limit - int(merchant_stock().get("vials_bought", 0)), 0)

## Buys a tray ware. Returns {ok: bool, msg: String}. Nothing is charged when it is refused.
func buy_merchant(kind: String, index: int = 0) -> Dictionary:
	if PlayerHealth.is_dead:
		return {"ok": false, "msg": ""}
	var stock := merchant_stock()
	var cost := merchant_price(kind, index)
	match kind:
		"relic":
			var list: Array = stock.get("relics", [])
			if index < 0 or index >= list.size():
				return {"ok": false, "msg": ""}
			var e: Dictionary = list[index]
			if bool(e.get("sold", false)):
				return {"ok": false, "msg": "SOLD"}
			if DataChips.balance < cost:
				return {"ok": false, "msg": "NOT ENOUGH DATA CHIPS"}
			var live := get_node_or_null("/root/Relics")
			if live == null:
				return {"ok": false, "msg": "TOTEMS UNAVAILABLE"}
			if bool(live.call("has_relic", str(e["id"]))):
				return {"ok": false, "msg": "TOTEM ALREADY OWNED"}
			if not bool(live.call("grant", str(e["id"]))):
				return {"ok": false, "msg": "TOTEM SLOTS FULL"}
			DataChips.spend(cost)
			e["sold"] = true
			return {"ok": true, "msg": "TOTEM INSTALLED // %s" % CheatState.display_name(str(RelicDefs.get_def(str(e["id"])).get("name", "TOTEM"))).to_upper()}
		"armor":
			var alist: Array = stock.get("armors", [])
			if index < 0 or index >= alist.size():
				return {"ok": false, "msg": ""}
			var ae: Dictionary = alist[index]
			if bool(ae.get("sold", false)):
				return {"ok": false, "msg": "SOLD"}
			if DataChips.balance < cost:
				return {"ok": false, "msg": "NOT ENOUGH DATA CHIPS"}
			var a: Dictionary = ae["item"]
			if not _add_to_inventory(a):
				return {"ok": false, "msg": "INVENTORY FULL"}
			DataChips.spend(cost)
			ae["sold"] = true
			return {"ok": true, "msg": "%s %s" % [ItemRarity.name_of(int(a.get("rarity", 0))).to_upper(), CheatState.display_name(str(a.get("name", "ARMOR"))).to_upper()]}
		"weapon":
			var wlist: Array = stock.get("weapons", [])
			if index < 0 or index >= wlist.size():
				return {"ok": false, "msg": ""}
			var we: Dictionary = wlist[index]
			if bool(we.get("sold", false)):
				return {"ok": false, "msg": "SOLD"}
			if DataChips.balance < cost:
				return {"ok": false, "msg": "NOT ENOUGH DATA CHIPS"}
			var w: Dictionary = we["item"]
			if not _add_to_inventory(w):
				return {"ok": false, "msg": "INVENTORY FULL"}
			DataChips.spend(cost)
			we["sold"] = true
			return {"ok": true, "msg": "%s %s" % [ItemRarity.name_of(int(w.get("rarity", 0))).to_upper(), CheatState.display_name(str(w.get("name", "WEAPON"))).to_upper()]}
		"vial":
			if hp_vials_left() == 0:
				return {"ok": false, "msg": "SOLD OUT"}
			var hp_full := PlayerHealth.current_health() >= PlayerHealth.max_health - 0.001
			if hp_vial_refuse_when_full and hp_full and StimPacks.is_full():
				return {"ok": false, "msg": "HP AND STIMS ALREADY FULL"}
			if DataChips.balance < cost:
				return {"ok": false, "msg": "NOT ENOUGH DATA CHIPS"}
			DataChips.spend(cost)
			PlayerHealth.heal(PlayerHealth.max_health)
			StimPacks.add(StimPacks.stim_pack_max)
			stock["vials_bought"] = int(stock.get("vials_bought", 0)) + 1
			StimPacks.toast("HP Vial  //  HP full, Stims %d/%d" % [StimPacks.count(), StimPacks.stim_pack_max])
			return {"ok": true, "msg": "HP FULL // STIMS %d/%d" % [StimPacks.count(), StimPacks.stim_pack_max]}
	return {"ok": false, "msg": ""}

# ---------------------------------------------------------------- vending machine (hub)

## A vending machine's products for this visit, in slot order. machine "hub": totems, armor, weapons; "grenade": throwables; "melee": melee throwables (General Store);
## "armory": the Armory car's guns and grenades.
## max_tier caps the rarity of the items (-1 = no cap). Rolled once per scene, so walking away and back shows the same machine.
func vending_stock(max_tier: int = -1, machine: String = "hub") -> Array:
	var scene := get_tree().current_scene
	var sid: int = scene.get_instance_id() if scene != null else 0
	if not _vending_stocks.has(machine) or sid != int(_vending_stock_scene_ids.get(machine, 0)):
		_vending_stock_scene_ids[machine] = sid
		var stock: Array = []
		_vending_stocks[machine] = stock
		if machine == "grenade" or machine == "melee":
			var ids: Array = Array(melee_vending_pool if machine == "melee" else grenade_vending_pool).filter(func(id) -> bool: return not WeaponDrops.make_item(str(id), "").is_empty())
			ids.shuffle()
			for i in maxi(melee_vending_count if machine == "melee" else grenade_vending_count, 0):
				if ids.is_empty():
					break
				var tid := str(ids[i % ids.size()])
				var el := archetype_drop_elements[randi() % archetype_drop_elements.size()] if not archetype_drop_elements.is_empty() else ""
				var t := WeaponDrops.make_item(tid, el)
				roll_allowed_rarity(t, max_tier) # respects each weapon's allowed rarities (throwables Rare+ etc.)
				stock.append({"kind": "throwable_melee" if machine == "melee" else "throwable", "item": t, "sold": false})
			return stock
		if machine == "armory": # Armory vendor counter: guns first, then grenades
			var guns: Array = Array(armory_gun_ids).filter(func(id) -> bool: return not WeaponDrops.make_item(str(id), "").is_empty())
			guns.shuffle()
			for i in mini(maxi(armory_gun_count, 0), guns.size()):
				var g := WeaponDrops.make_item(str(guns[i]), "")
				roll_allowed_rarity(g, max_tier)
				stock.append({"kind": "gun_%d" % int(g.get("rarity", 0)), "item": g, "sold": false}) # the rarity in the kind sets the price
			var nades: Array = Array(armory_grenade_ids).filter(func(id) -> bool: return not WeaponDrops.make_item(str(id), "").is_empty())
			nades.shuffle()
			for i in mini(maxi(armory_grenade_count, 0), nades.size()):
				var n := WeaponDrops.make_item(str(nades[i]), "")
				roll_allowed_rarity(n, max_tier)
				stock.append({"kind": "throwable", "item": n, "sold": false})
			return stock
		var live := get_node_or_null("/root/Relics")
		var pool: Array[String] = []
		for id in RelicDefs.ids(): # the 16 normal totems only
			if live == null or not bool(live.call("has_relic", id)):
				pool.append(id)
		pool.shuffle()
		for i in mini(maxi(vending_relic_count, 0), pool.size()):
			stock.append({"kind": "relic", "id": pool[i], "sold": false})
		for i in maxi(vending_armor_count, 0):
			var a := roll_armor_item(max_tier)
			if not a.is_empty():
				stock.append({"kind": "armor", "item": a, "sold": false})
		for i in maxi(vending_weapon_count, 0):
			var w := roll_weapon_item(max_tier)
			if not w.is_empty():
				stock.append({"kind": "weapon", "item": w, "sold": false})
		var tpool: Array = Array(vending_throwable_pool).filter(func(id) -> bool: return not WeaponDrops.make_item(str(id), "").is_empty())
		for i in maxi(vending_throwable_slot_count, 0):
			if tpool.is_empty():
				break
			var tid := str(tpool[randi() % tpool.size()])
			var tel := archetype_drop_elements[randi() % archetype_drop_elements.size()] if not archetype_drop_elements.is_empty() else ""
			stock.append({"kind": "throwable_roll", "id": tid, "element": tel, "max_tier": max_tier, "item": WeaponDrops.make_item(tid, tel), "sold": false})
	return _vending_stocks[machine]

## Price of a vending product kind ("relic" | "armor" | "weapon" | "throwable").
func vending_price(kind: String) -> int:
	if CheatState.free_shop():
		return 0 # cheat: everything is free
	if kind.begins_with("gun_"): # Armory guns: the merchant's weapon price for that rarity
		return maxi(weapon_cost_for_tier(int(kind.trim_prefix("gun_"))), 0)
	match kind:
		"relic": return maxi(vending_relic_cost, 0)
		"armor": return maxi(vending_armor_cost, 0)
		"weapon": return maxi(vending_weapon_cost, 0)
		"throwable": return maxi(grenade_vending_cost, 0)
		"throwable_melee": return maxi(melee_vending_cost, 0)
		"throwable_roll": return maxi(vending_throwable_cost, 0)
	return 0

## Buys product `index` (its place in vending_stock()) of `machine`. Returns {ok: bool, msg: String}; nothing is charged on a refusal.
func buy_vending(index: int, machine: String = "hub") -> Dictionary:
	var stock: Array = _vending_stocks.get(machine, [])
	if PlayerHealth.is_dead or index < 0 or index >= stock.size():
		return {"ok": false, "msg": ""}
	var e: Dictionary = stock[index]
	if bool(e.get("sold", false)):
		return {"ok": false, "msg": "SOLD OUT"}
	var kind := str(e.get("kind", ""))
	var cost := vending_price(kind)
	if DataChips.balance < cost:
		return {"ok": false, "msg": "NOT ENOUGH CHIPS"}
	if kind == "relic":
		var live := get_node_or_null("/root/Relics")
		var id := str(e.get("id", ""))
		if live == null:
			return {"ok": false, "msg": "OUT OF ORDER"}
		if bool(live.call("has_relic", id)):
			return {"ok": false, "msg": "TOTEM OWNED"}
		var mgr = live.get("manager")
		var toast_self := mgr == null or not is_instance_valid(mgr) # in the hub there is no Totem Bar to show the pickup toast
		if not bool(live.call("grant", id)):
			return {"ok": false, "msg": "TOTEM SLOTS FULL"}
		DataChips.spend(cost)
		e["sold"] = true
		var nm := CheatState.display_name(str(RelicDefs.get_def(id).get("name", "TOTEM"))).to_upper()
		if toast_self:
			var popup := get_node_or_null("/root/ItemPickupPopup")
			if popup != null and popup.has_method("show_item"):
				popup.call("show_item", {"id": "vend_totem_%s_%d" % [id, Time.get_ticks_msec()], "name": "TOTEM // %s" % nm, "icon_path": RelicDefs.icon_path(id)})
		return {"ok": true, "msg": "TOTEM // %s" % nm}
	if kind == "throwable_roll":
		var tid := str(e.get("id", ""))
		if throwable_stack_full(tid):
			return {"ok": false, "msg": "STACK FULL"}
		var rolled := WeaponDrops.make_item(tid, str(e.get("element", "")))
		roll_allowed_rarity(rolled, int(e.get("max_tier", -1)), vending_throwable_rarity_weights)
		if not _give_consumable(rolled):
			return {"ok": false, "msg": "INVENTORY FULL"}
		DataChips.spend(cost) # the slot stays: buy again until the stack is full
		return {"ok": true, "msg": "%s %s" % [ItemRarity.name_of(int(rolled.get("rarity", 0))).to_upper(), CheatState.display_name(str(rolled.get("name", kind))).to_upper()]}
	var item: Dictionary = e.get("item", {})
	var given := _give_consumable(item) if WeaponDrops.is_stackable(item) else _add_to_inventory(item)
	if not given:
		return {"ok": false, "msg": "INVENTORY FULL"}
	DataChips.spend(cost)
	e["sold"] = true
	return {"ok": true, "msg": "%s %s" % [ItemRarity.name_of(int(item.get("rarity", 0))).to_upper(), CheatState.display_name(str(item.get("name", kind))).to_upper()]}

# ---------------------------------------------------------------- Armory wall guns (armory_car_1.gd)

## The guns hanging on the Armory's pegboards for this visit: one real gun per archetype id in `ids` (wall order), each rolled
## at a random rarity that weapon allows (armory_wall_max_rarity caps it). Rolled once per scene. Entries {item, sold}.
func armory_wall_stock(ids: Array = []) -> Array:
	var scene := get_tree().current_scene
	var sid: int = scene.get_instance_id() if scene != null else 0
	if sid != _armory_wall_scene_id:
		_armory_wall_scene_id = sid
		_armory_wall = []
		for id in ids:
			var g := WeaponDrops.make_item(str(id), "")
			if not g.is_empty():
				roll_allowed_rarity(g, armory_wall_max_rarity)
			_armory_wall.append({"item": g, "sold": g.is_empty()})
	return _armory_wall

## Price of wall gun `index`: the merchant's weapon price for its rarity.
func armory_wall_price(index: int) -> int:
	if CheatState.free_shop() or index < 0 or index >= _armory_wall.size():
		return 0
	return maxi(weapon_cost_for_tier(int(((_armory_wall[index] as Dictionary).get("item", {}) as Dictionary).get("rarity", 0))), 0)

## What the inspect screen shows for wall gun `index`: {name, rarity, rarity_name, color, element, body, price, sold, balance}.
func armory_wall_info(index: int) -> Dictionary:
	if index < 0 or index >= _armory_wall.size():
		return {}
	var e: Dictionary = _armory_wall[index]
	var item: Dictionary = e.get("item", {})
	var tier := int(item.get("rarity", 0))
	var parts: PackedStringArray = PackedStringArray()
	var stats: Dictionary = item.get("stats", {}) if item.get("stats", {}) is Dictionary else {}
	for k in stats:
		parts.append(ItemRarity.describe_stat(str(k), float(stats[k])))
	return {"name": CheatState.display_name(str(item.get("name", "GUN"))).to_upper(), "rarity": tier,
		"rarity_name": ItemRarity.name_of(tier).to_upper(), "color": ItemRarity.color_of(tier), "element": str(item.get("element", "")),
		"body": "%s%s" % [str(item.get("description", "")), ("\n" + "\n".join(parts)) if not parts.is_empty() else ""],
		"price": armory_wall_price(index), "sold": bool(e.get("sold", false)), "balance": DataChips.balance}

## Buys wall gun `index` (each can be bought once). Returns {ok: bool, msg: String}; nothing is charged on a refusal.
func buy_armory_wall(index: int) -> Dictionary:
	if PlayerHealth.is_dead or index < 0 or index >= _armory_wall.size():
		return {"ok": false, "msg": ""}
	var e: Dictionary = _armory_wall[index]
	if bool(e.get("sold", false)):
		return {"ok": false, "msg": "SOLD"}
	var cost := armory_wall_price(index)
	if DataChips.balance < cost:
		return {"ok": false, "msg": "NOT ENOUGH CHIPS"}
	var item: Dictionary = e.get("item", {})
	if not _add_to_inventory(item):
		return {"ok": false, "msg": "INVENTORY FULL"}
	DataChips.spend(cost)
	e["sold"] = true
	return {"ok": true, "msg": "%s %s" % [ItemRarity.name_of(int(item.get("rarity", 0))).to_upper(), CheatState.display_name(str(item.get("name", "GUN"))).to_upper()]}

# ---------------------------------------------------------------- Magic Shop (magic_shop_car_1.gd)

## The Magic Shop's wares for this visit, rolled once per scene, in display order: all 6 staves {kind "staff", item, sold},
## all 10 scrolls {kind "scroll", id, item} (never sell out) and magic_totem_count unowned totems {kind "relic", id, sold}.
func magic_stock() -> Array:
	var scene := get_tree().current_scene
	var sid: int = scene.get_instance_id() if scene != null else 0
	if sid != _magic_stock_scene_id:
		_magic_stock_scene_id = sid
		_magic_stock = []
		for el in SpellSystem.StaffModels.ELEMENTS:
			var st := SpellSystem.make_staff_item(str(el))
			ItemRarity.roll_item(st, magic_staff_max_rarity)
			_magic_stock.append({"kind": "staff", "item": st, "sold": false})
		for id in SpellSystem.SCROLL_IDS:
			_magic_stock.append({"kind": "scroll", "id": str(id), "item": SpellSystem.make_scroll_item(str(id)), "sold": false})
		var live := get_node_or_null("/root/Relics")
		var pool: Array[String] = []
		for rid in RelicDefs.ids():
			if live == null or not bool(live.call("has_relic", rid)):
				pool.append(rid) # totems already owned are not offered
		pool.shuffle()
		for k in mini(maxi(magic_totem_count, 0), pool.size()):
			_magic_stock.append({"kind": "relic", "id": pool[k], "sold": false})
	return _magic_stock

func magic_price(index: int) -> int:
	if CheatState.free_shop() or index < 0 or index >= _magic_stock.size():
		return 0
	var e: Dictionary = _magic_stock[index]
	match str(e.get("kind", "")):
		"staff": return maxi(weapon_cost_for_tier(int((e.get("item", {}) as Dictionary).get("rarity", 0))), 0)
		"scroll": return maxi(magic_scroll_cost, 0)
	return maxi(magic_totem_cost, 0)

## What the Magic Shop's inspect card shows for ware `index`: {kind, name, kind_line, color, body, price, sold, balance, icon_path}.
func magic_info(index: int) -> Dictionary:
	if index < 0 or index >= _magic_stock.size():
		return {}
	var e: Dictionary = _magic_stock[index]
	var kind := str(e.get("kind", ""))
	var out := {"kind": kind, "price": magic_price(index), "sold": bool(e.get("sold", false)), "balance": DataChips.balance}
	if kind == "relic":
		var id := str(e.get("id", ""))
		var def := RelicDefs.get_def(id)
		out["name"] = CheatState.display_name(str(def.get("name", id))).to_upper()
		out["kind_line"] = "TOTEM // %s" % str(def.get("tag", ""))
		out["color"] = def.get("color", Color(0.4, 1.0, 0.8))
		out["body"] = "%s Goes straight into your Totem slots." % str(def.get("desc", ""))
		out["icon_path"] = RelicDefs.icon_path(id)
		return out
	var item: Dictionary = e.get("item", {})
	out["name"] = CheatState.display_name(str(item.get("name", kind))).to_upper()
	out["icon_path"] = str(item.get("icon_path", ""))
	if kind == "scroll":
		var sid := str(e.get("id", ""))
		out["color"] = SpellSystem.scroll_colors.get(sid, Color.WHITE)
		out["kind_line"] = "SCROLL // OFFHAND // STACKS TO %d" % SpellSystem.scroll_stack_max
		out["body"] = "%s\n%s\nWorks in: %s" % [str(SpellSystem.scroll_quotes.get(sid, "")), str(item.get("description", "")), str(SpellSystem.scroll_staff_lines.get(sid, ""))]
		return out
	var tier := int(item.get("rarity", 0))
	var parts: PackedStringArray = PackedStringArray()
	var stats: Dictionary = item.get("stats", {}) if item.get("stats", {}) is Dictionary else {}
	for k in stats:
		parts.append(ItemRarity.describe_stat(str(k), float(stats[k])))
	out["color"] = ItemRarity.color_of(tier)
	out["kind_line"] = "%s // STAFF" % ItemRarity.name_of(tier).to_upper()
	out["body"] = "%s%s" % [str(item.get("description", "")), ("\n" + "\n".join(parts)) if not parts.is_empty() else ""]
	return out

## Buys ware `index` of the Magic Shop. Staves and totems sell once; scrolls can be bought again and again (they stack to
## SpellSystem.scroll_stack_max per slot). Returns {ok: bool, msg: String}; nothing is charged on a refusal.
func buy_magic(index: int) -> Dictionary:
	if PlayerHealth.is_dead or index < 0 or index >= _magic_stock.size():
		return {"ok": false, "msg": ""}
	var e: Dictionary = _magic_stock[index]
	if bool(e.get("sold", false)):
		return {"ok": false, "msg": "SOLD"}
	var kind := str(e.get("kind", ""))
	var cost := magic_price(index)
	if DataChips.balance < cost:
		return {"ok": false, "msg": "NOT ENOUGH DATA CHIPS"}
	if kind == "relic":
		var live := get_node_or_null("/root/Relics")
		var id := str(e.get("id", ""))
		if live == null:
			return {"ok": false, "msg": "TOTEMS UNAVAILABLE"}
		if bool(live.call("has_relic", id)):
			return {"ok": false, "msg": "TOTEM ALREADY OWNED"}
		if not bool(live.call("grant", id)):
			return {"ok": false, "msg": "TOTEM SLOTS FULL"}
		DataChips.spend(cost)
		e["sold"] = true
		return {"ok": true, "msg": "TOTEM INSTALLED // %s" % CheatState.display_name(str(RelicDefs.get_def(id).get("name", "TOTEM"))).to_upper()}
	if kind == "scroll":
		var scroll := SpellSystem.make_scroll_item(str(e.get("id", "")))
		if not _give_consumable(scroll, true):
			return {"ok": false, "msg": "INVENTORY FULL"}
		DataChips.spend(cost)
		return {"ok": true, "msg": CheatState.display_name(str(scroll.get("name", "SCROLL"))).to_upper()}
	var item: Dictionary = e.get("item", {})
	if not _add_to_inventory(item):
		return {"ok": false, "msg": "INVENTORY FULL"}
	DataChips.spend(cost)
	e["sold"] = not CheatState.unlimited_shop() # Unlimited Shop cheat: products never sell out
	return {"ok": true, "msg": "%s %s" % [ItemRarity.name_of(int(item.get("rarity", 0))).to_upper(), CheatState.display_name(str(item.get("name", "STAFF"))).to_upper()]}

## Adds one scroll to a matching stack in the inventory grid that still has room. False = no such stack.
func _stack_scroll(scroll: Dictionary) -> bool:
	if not Engine.has_meta(INVENTORY_META_KEY) or not (Engine.get_meta(INVENTORY_META_KEY) is Dictionary):
		return false
	var st: Dictionary = (Engine.get_meta(INVENTORY_META_KEY) as Dictionary).duplicate(true)
	var grid: Array = st.get("grid", []) if st.get("grid", []) is Array else []
	for it in grid:
		if it is Dictionary and SpellSystem.can_stack_scrolls(scroll, it) and SpellSystem.scroll_count(it) < SpellSystem.scroll_stack_max:
			(it as Dictionary)["count"] = SpellSystem.scroll_count(it) + 1
			Engine.set_meta(INVENTORY_META_KEY, st)
			var ui = _player.get("inventory_ui") if _player != null else null
			if ui != null and ui.has_method("refresh_from_state"):
				ui.call("refresh_from_state", st, str(_player.get("inventory_toggle_key")))
			return true
	return false

# ---------------------------------------------------------------- ammo crate (Station Shop counter)

## Ranged weapons in the inventory the crate can refill: [{slot: "equipped" | "grid", index: int, item: Dictionary}].
func ammo_weapons() -> Array:
	var out: Array = []
	var st: Dictionary = Engine.get_meta(INVENTORY_META_KEY) if Engine.has_meta(INVENTORY_META_KEY) and Engine.get_meta(INVENTORY_META_KEY) is Dictionary else {}
	var eq: Variant = st.get("equipped_weapon", {})
	if eq is Dictionary and _takes_ammo(eq):
		out.append({"slot": "equipped", "index": -1, "item": eq})
	var grid: Array = st.get("grid", []) if st.get("grid", []) is Array else []
	for i in grid.size():
		if grid[i] is Dictionary and _takes_ammo(grid[i]):
			out.append({"slot": "grid", "index": i, "item": grid[i]})
	return out

func _takes_ammo(item: Dictionary) -> bool:
	if str(item.get("type", "")) != "weapon" or not ammo_crate_weapon_ids.has(str(item.get("archetype", ""))):
		return false
	return WeaponDrops.ammo_max(str(item.get("archetype", ""))) > 0 or not WeaponDrops.gun_of(item).is_empty()

## Data Chips to refill `count` weapons.
func ammo_refill_cost(count: int) -> int:
	if CheatState.free_shop():
		return 0
	return maxi(ammo_refill_cost_per_weapon, 0) * maxi(count, 0)

## Refills the picked weapons (entries from ammo_weapons(): {slot, index}). Returns {ok: bool, msg: String}.
func refill_ammo(picks: Array) -> Dictionary:
	if PlayerHealth.is_dead or picks.is_empty():
		return {"ok": false, "msg": ""}
	var cost := ammo_refill_cost(picks.size())
	if DataChips.balance < cost:
		return {"ok": false, "msg": "NOT ENOUGH CREDITS"}
	if not Engine.has_meta(INVENTORY_META_KEY) or not (Engine.get_meta(INVENTORY_META_KEY) is Dictionary):
		return {"ok": false, "msg": ""}
	var st: Dictionary = (Engine.get_meta(INVENTORY_META_KEY) as Dictionary).duplicate(true)
	var grid: Array = st.get("grid", []) if st.get("grid", []) is Array else []
	var done := 0
	for p in picks:
		var item: Variant = null
		if str((p as Dictionary).get("slot", "")) == "equipped":
			item = st.get("equipped_weapon", {})
		else:
			var i := int((p as Dictionary).get("index", -1))
			if i >= 0 and i < grid.size():
				item = grid[i]
		if item is Dictionary and _takes_ammo(item) and WeaponDrops.refill_item_ammo(item):
			done += 1 # weapons that were already full are not charged
	if done == 0:
		return {"ok": false, "msg": "ALREADY FULL"}
	cost = ammo_refill_cost(done)
	DataChips.spend(cost)
	Engine.set_meta(INVENTORY_META_KEY, st)
	var ui = _player.get("inventory_ui") if _player != null else null
	if ui != null and ui.has_method("refresh_from_state"):
		ui.call("refresh_from_state", st, str(_player.get("inventory_toggle_key")))
	return {"ok": true, "msg": "AMMO REFILLED // %d WEAPON%s" % [done, "" if done == 1 else "S"]}

func price_of(kind: String) -> int:
	if CheatState.free_shop():
		return 0 # cheat: everything is free
	match kind:
		"potion": return StimPacks.stim_shop_cost
		"armor": return random_armor_cost
		"weapon": return random_weapon_cost
	return 0

## Builds one random armor piece (random slot/model from armor_pool, rarity rolled with the weights in item_rarity.gd,
## overshield + bonus effects). Not added to the inventory: pass it to add_item_to_inventory() or ItemPickup.spawn().
## Used by the shop and meant for chests. Returns {} if the pool is empty.
func roll_armor_item(max_tier: int = -1) -> Dictionary:
	if armor_pool.is_empty():
		return {}
	var a: Dictionary = armor_pool[randi() % armor_pool.size()].duplicate(true)
	a["type"] = "armor"
	a["id"] = "%s_%d_%d" % [a.get("id", "armor"), Time.get_ticks_msec(), randi() % 1000]
	a["icon_path"] = str(ARMOR_ICONS.get(str(a.get("slot", "")), ""))
	ItemRarity.roll_item(a, max_tier)
	return a

## Builds one random elemental weapon with a rolled rarity (same shape as a shop purchase). Not added to the inventory.
## Used by the shop (shop_sells_all_weapons), chests and drops. max_tier caps rarity (-1 = no cap). Returns {} if the pool is empty.
func roll_weapon_item(max_tier: int = -1) -> Dictionary:
	# Drop pool: the shop blades, the drop-only blades (Venom Blade) and every archetype weapon, all equally likely.
	var blades: Array = elemental_weapon_pool + drop_only_weapon_pool
	var banned_el := Ascension.banned_tokens() # ascension 20-22: no Poison / Frozen blades (Bleed is a status, not a blade element)
	if not banned_el.is_empty():
		blades = blades.filter(func(b) -> bool: return not banned_el.has(str((b as Dictionary).get("element", ""))))
	var arch: Array = WeaponDrops.archetype_ids() if include_archetype_weapons_in_drops else []
	if blades.is_empty() and arch.is_empty():
		return {}
	var pick := randi() % (blades.size() + arch.size())
	# Archetype weapons: the rarity is rolled inside the weapon's own range (WeaponDrops.rarity_range_of) and the element
	# is then picked from its allowed list (Dec 18 element rules).
	if pick >= blades.size():
		var aid := str(arch[pick - blades.size()])
		var aw := WeaponDrops.make_item(aid, "")
		roll_allowed_rarity(aw, max_tier)
		return aw
	if blades.is_empty():
		return {}
	var w: Dictionary = (blades[pick] as Dictionary).duplicate(true)
	w["type"] = "weapon"
	w["id"] = "%s_%d_%d" % [w.get("id", "weapon"), Time.get_ticks_msec(), randi() % 1000]
	w["model_path"] = "res://assets/weapons/laser_light_blade.glb"
	w["icon_path"] = "res://assets/weapons/laser_light_blade.jpg"
	w["category"] = "RIGHT HAND // %s" % str(w.get("element", "")).to_upper()
	ItemRarity.roll_item(w, max_tier)
	return w

## bonus_weapon_drop_chance (25%) roll for an extra weapon from the drop pool, dropped at `pos` under `parent`.
## odds: "boss" (boss reward odds), "hidden_chest" (hidden chest odds) or anything else (normal odds). Returns the item or {}.
func try_bonus_weapon_drop(parent: Node, pos: Vector3, odds: String = "") -> Dictionary:
	if parent == null or randf() >= bonus_weapon_drop_chance:
		return {}
	ItemRarity.use_boss_reward_odds = odds == "boss"
	ItemRarity.use_hidden_chest_odds = odds == "hidden_chest"
	var item := roll_weapon_item()
	ItemRarity.use_boss_reward_odds = false
	ItemRarity.use_hidden_chest_odds = false
	if not item.is_empty():
		ItemPickupScript.spawn(parent, pos, item)
	return item

## Public entry for world item pickups (item_pickup.gd). False if the inventory is full.
func add_item_to_inventory(item: Dictionary) -> bool:
	return _add_to_inventory(item)

## Puts an item into the first free 8x8 grid cell (inventory state lives in Engine meta). False if full.
## True once the player holds a full stack's worth (WeaponDrops.throwable_stack_max) of throwable `id`.
func throwable_stack_full(id: String) -> bool:
	return WeaponDrops.owned_count(id) >= int(WeaponDrops.throwable_stack_max.get(id, 1))

## Rolls `item`'s rarity at the configured rates (optional `weights` Common..Legendary), never below the weapon's
## minimum rarity (WeaponDrops.min_rarity) and never above max_tier.
func roll_allowed_rarity(item: Dictionary, max_tier: int = -1, weights: PackedInt32Array = PackedInt32Array()) -> Dictionary:
	var rng := WeaponDrops.rarity_range_of(str(item.get("archetype", "")))
	var lo := rng.x
	var hi := rng.y
	var saved := [ItemRarity.rarity_weight_common, ItemRarity.rarity_weight_uncommon, ItemRarity.rarity_weight_rare, ItemRarity.rarity_weight_epic, ItemRarity.rarity_weight_legend]
	if weights.size() >= 5:
		ItemRarity.rarity_weight_common = weights[0]
		ItemRarity.rarity_weight_uncommon = weights[1]
		ItemRarity.rarity_weight_rare = weights[2]
		ItemRarity.rarity_weight_epic = weights[3]
		ItemRarity.rarity_weight_legend = weights[4]
	var cap := hi if max_tier < 0 else mini(max_tier, hi)
	cap = maxi(cap, lo)
	for i in 200:
		ItemRarity.roll_item(item, cap)
		var got := int(item.get("rarity", 0))
		if got >= lo and got <= hi:
			break
	ItemRarity.rarity_weight_common = saved[0]
	ItemRarity.rarity_weight_uncommon = saved[1]
	ItemRarity.rarity_weight_rare = saved[2]
	ItemRarity.rarity_weight_epic = saved[3]
	ItemRarity.rarity_weight_legend = saved[4]
	if int(item.get("rarity", 0)) < lo:
		item["rarity"] = lo
	if int(item.get("rarity", 0)) > hi:
		item["rarity"] = hi
	WeaponDrops.refit_element(item) # element / status from the weapon's allowed list at this rarity
	return item

## Gives a purchased consumable: a full stack when buy_full_stacks is on (topping up matching stacks first, the rest in a
## new slot), otherwise a single item. `scroll` selects the scroll stacking rules. False = nothing fitted (inventory full).
func _give_consumable(item: Dictionary, scroll: bool = false) -> bool:
	if not buy_full_stacks:
		if scroll:
			return _stack_scroll(item) or _add_to_inventory(item)
		return _stack_into_inventory(item) or _add_to_inventory(item)
	var cap: int = SpellSystem.scroll_stack_max if scroll else WeaponDrops.stack_max_of(item)
	var need := maxi(cap, 1)
	if Engine.has_meta(INVENTORY_META_KEY) and Engine.get_meta(INVENTORY_META_KEY) is Dictionary:
		var st: Dictionary = (Engine.get_meta(INVENTORY_META_KEY) as Dictionary).duplicate(true)
		var grid: Array = st.get("grid", []) if st.get("grid", []) is Array else []
		for it in grid:
			if need <= 0:
				break
			if not (it is Dictionary):
				continue
			var can: bool = SpellSystem.can_stack_scrolls(item, it) if scroll else WeaponDrops.can_stack(item, it)
			var have: int = SpellSystem.scroll_count(it) if scroll else WeaponDrops.count_of(it)
			if can and have < cap:
				var add := mini(cap - have, need)
				(it as Dictionary)["count"] = have + add
				need -= add
				var eq: Variant = st.get("equipped_weapon", {})
				if eq is Dictionary and str((eq as Dictionary).get("id", "")) == str((it as Dictionary).get("id", "")):
					(eq as Dictionary)["count"] = (it as Dictionary)["count"]
		if need < cap:
			Engine.set_meta(INVENTORY_META_KEY, st)
			var ui = _player.get("inventory_ui") if _player != null else null
			if ui != null and ui.has_method("refresh_from_state"):
				ui.call("refresh_from_state", st, str(_player.get("inventory_toggle_key")))
	if need <= 0:
		return true
	item["count"] = need
	if _add_to_inventory(item):
		return true
	return need < cap # topped up part of a stack; only a total miss counts as full

## Tops up an existing matching stack (same throwable, rarity, element) instead of taking a new slot.
func _stack_into_inventory(item: Dictionary) -> bool:
	if not WeaponDrops.is_stackable(item) or not Engine.has_meta(INVENTORY_META_KEY):
		return false
	var st: Dictionary = (Engine.get_meta(INVENTORY_META_KEY) as Dictionary).duplicate(true)
	var grid: Array = st.get("grid", [])
	for it in grid:
		if it is Dictionary and WeaponDrops.can_stack(item, it) and WeaponDrops.count_of(it) < WeaponDrops.stack_max_of(it):
			(it as Dictionary)["count"] = WeaponDrops.count_of(it) + 1
			var eq: Variant = st.get("equipped_weapon", {})
			if eq is Dictionary and str((eq as Dictionary).get("id", "")) == str((it as Dictionary).get("id", "")):
				(eq as Dictionary)["count"] = (it as Dictionary)["count"]
			Engine.set_meta(INVENTORY_META_KEY, st)
			var ui = _player.get("inventory_ui") if _player != null else null
			if ui != null and ui.has_method("refresh_from_state"):
				ui.call("refresh_from_state", st, str(_player.get("inventory_toggle_key")))
			return true
	return false

func _add_to_inventory(item: Dictionary) -> bool:
	var st: Dictionary = {}
	if Engine.has_meta(INVENTORY_META_KEY) and Engine.get_meta(INVENTORY_META_KEY) is Dictionary:
		st = (Engine.get_meta(INVENTORY_META_KEY) as Dictionary).duplicate(true)
	var grid: Array = st.get("grid", []) if st.get("grid", []) is Array else []
	while grid.size() < GRID_CELLS:
		grid.append({})
	var idx := -1
	for i in grid.size():
		if grid[i] is Dictionary and (grid[i] as Dictionary).is_empty():
			idx = i
			break
	if idx < 0:
		return false
	var rm := get_node_or_null("/root/RunManager")
	if rm != null:
		rm.call("assign_item_age_bonus", item) # tags Rare+ items with their max-age bonus; it only counts once equipped
	grid[idx] = item
	st["grid"] = grid
	Engine.set_meta(INVENTORY_META_KEY, st)
	var ui = _player.get("inventory_ui") if _player != null else null
	if ui != null and ui.has_method("refresh_from_state"):
		ui.call("refresh_from_state", st, str(_player.get("inventory_toggle_key")))
	return true
