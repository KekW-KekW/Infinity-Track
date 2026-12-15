extends Node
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

var _font: Font
var _scene: Node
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
			StimPacks.add(1)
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
	var arch: Array = WeaponDrops.archetype_ids() if include_archetype_weapons_in_drops else []
	if blades.is_empty() and arch.is_empty():
		return {}
	var pick := randi() % (blades.size() + arch.size())
	if pick >= blades.size():
		var el := archetype_drop_elements[randi() % archetype_drop_elements.size()] if not archetype_drop_elements.is_empty() else ""
		var aw := WeaponDrops.make_item(str(arch[pick - blades.size()]), el)
		ItemRarity.roll_item(aw, max_tier)
		return aw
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
