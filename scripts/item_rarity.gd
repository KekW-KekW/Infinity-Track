extends RefCounted
## Item rarity + bonus effects (preload this script: const ItemRarity := preload("res://scripts/item_rarity.gd")).
## Every shop item (armor and elemental weapons) rolls Common / Uncommon / Rare / Epic / Legendary.
## Higher rarity = more bonus effects (0..4) with bigger values. Armor also rolls "overshield" (max 20 per piece).
## Item dictionaries get: "rarity" (int tier 0..4) and "stats" (Dictionary of the keys below).
## Totals of everything equipped live in Engine meta "infinity_train_inventory_state" -> "armor_stats";
## ItemRarity.total("damage_reduction") etc. read them for gameplay.

const CheatState := preload("res://scripts/cheats.gd")
const Ascension := preload("res://scripts/ascension.gd")
const RitualBlessing := preload("res://scripts/ritual_blessing.gd") # Ritual Room: the Blood Pact's share of damage and Over Charge regen
const INVENTORY_META_KEY := "infinity_train_inventory_state"

const NAMES: Array[String] = ["Common", "Uncommon", "Rare", "Epic", "Legendary"]
const COLORS: Array[Color] = [
	Color(0.78, 0.82, 0.86),
	Color(0.35, 0.95, 0.45),
	Color(0.30, 0.60, 1.0),
	Color(0.75, 0.35, 1.0),
	Color(1.0, 0.72, 0.15),
]
## Roll weights (pushed in from the HealthHUD exports); see roll_tier().
static var rarity_weight_common: int = 75
static var rarity_weight_uncommon: int = 18
static var rarity_weight_rare: int = 13
static var rarity_weight_epic: int = 9
static var rarity_weight_legend: int = 5
## Overshield range per piece by tier (hard cap 20).
## Each piece rolls its tier's centre value +/- overshield_roll_spread, clamped to 1..OVERSHIELD_CAP
## (defaults give Common 2-6, Uncommon 6-10, Rare 10-14, Epic 14-18, Legend 18-20; pushed in from HealthHUD exports).
static var overshield_common: int = 8
static var overshield_uncommon: int = 16
static var overshield_rare: int = 24
static var overshield_epic: int = 32
static var overshield_legend: int = 40
static var overshield_roll_spread: int = 4
const OVERSHIELD_CAP := 40
## Weapons always roll BLADE DAMAGE as one of their bonus effects (value grows with rarity, see EFFECT_VALUES), and a Common
## weapon gets that one; the other effects are picked at random as before.
static var weapon_always_damage_bonus: bool = true
## Bonus effects, in the order they are picked; a tier gets that many (Common 0 ... Legendary 4).
const EFFECT_KEYS: Array[String] = ["damage_reduction", "damage_bonus", "oc_regen", "iframes"]
## Value of each effect by tier (percent, or seconds for iframes).
const EFFECT_VALUES := {
	"damage_reduction": [3.0, 5.0, 8.0, 12.0, 15.0],
	"damage_bonus": [2.0, 3.0, 5.0, 8.0, 12.0], # old Common (5) is now Rare
	"oc_regen": [10.0, 15.0, 20.0, 30.0, 40.0],
	"iframes": [0.05, 0.1, 0.15, 0.2, 0.3],
}
const EFFECT_LABELS := {
	"overshield": "OVERSHIELD",
	"oc_max": "MAX OVER CHARGE",
	"max_age": "MAX AGE",
	"rarity_max_age": "RARITY MAX AGE",
	"no_old_age": "NEVER DIE OF OLD AGE",
	"damage_reduction": "DAMAGE TAKEN",
	"damage_bonus": "BLADE DAMAGE",
	"oc_regen": "OVER CHARGE REGEN",
	"iframes": "HIT INVULN. TIME",
}
## Data Chips paid for scrapping an item, by tier (pushed in from the HealthHUD exports, which hold the tunables).
static var scrap_yield_common: int = 1
static var scrap_yield_uncommon: int = 1
static var scrap_yield_rare: int = 5
static var scrap_yield_epic: int = 15
static var scrap_yield_legend: int = 20
## Dec 16: the unrated starting dagger (Laser Light Blade) and the "Find Me" note scrap for this many chips (-1 = can't).
static var scrap_yield_starter_blade: int = 1
static var scrap_yield_find_me_note: int = 1
## Spell staff without a rarity (a staff with a rarity scraps like any weapon of that rarity).
static var scrap_yield_staff: int = 1
## Chips per scroll; a stack scraps for this times its count.
static var scrap_yield_scroll: int = 1
## Max OVER CHARGE added per armor piece by rarity (pushed in from the HealthHUD exports).
static var oc_max_common: float = 10.0
static var oc_max_uncommon: float = 20.0
static var oc_max_rare: float = 30.0
static var oc_max_epic: float = 50.0
static var oc_max_legend: float = 80.0
## Legendary necklace (neck slot): raises the death age by a random min..max years, or (immortal chance, percent) lets
## you never die of old age. Pushed in from the HealthHUD exports.
static var necklace_age_bonus_min: int = 20
static var necklace_age_bonus_max: int = 100
static var necklace_immortal_chance: float = 1.0
## World pickup outline thickness (pixels at the 256px icon size) and per-rarity outline colors.
static var pickup_outline_width: float = 6.0
static var outline_color_common: Color = Color("808080")
static var outline_color_uncommon: Color = Color("00FF66")
static var outline_color_rare: Color = Color("FF2A4B")
static var outline_color_epic: Color = Color("B026FF")
static var outline_color_legend: Color = Color("FFD700")

## Hard cap on summed damage reduction so a full legendary set cannot make the player immune.
const MAX_DAMAGE_REDUCTION := 60.0

## Stats key of the Rare / Epic / Legendary max-age bonus. Amounts and switches are on RunManager (Rarity Item Max-Age Bonus):
## it adds to the max age only while the item is equipped, never on pickup.
const RARITY_MAX_AGE_KEY := "rarity_max_age"

static func tier_count() -> int:
	return NAMES.size()

static func name_of(tier: int) -> String:
	return NAMES[clampi(tier, 0, NAMES.size() - 1)]

static func color_of(tier: int) -> Color:
	return COLORS[clampi(tier, 0, COLORS.size() - 1)]

static func oc_max_bonus(tier: int) -> float:
	match clampi(tier, 0, 4):
		0: return oc_max_common
		1: return oc_max_uncommon
		2: return oc_max_rare
		3: return oc_max_epic
	return oc_max_legend

static func scrap_yield(tier: int) -> int:
	match clampi(tier, 0, 4):
		0: return scrap_yield_common
		1: return scrap_yield_uncommon
		2: return scrap_yield_rare
		3: return scrap_yield_epic
	return scrap_yield_legend

static func outline_color(tier: int) -> Color:
	match clampi(tier, 0, 4):
		0: return outline_color_common
		1: return outline_color_uncommon
		2: return outline_color_rare
		3: return outline_color_epic
	return outline_color_legend

## Chips an inventory item scraps for, or -1 if it cannot be scrapped (other notes and unrated items).
## Armor without a rarity (older saves) counts as Common.
static func scrap_value(item: Dictionary) -> int:
	match str(item.get("type", "")):
		"armor":
			return scrap_yield(int(item.get("rarity", 0)))
		"weapon":
			if item.has("rarity"):
				return scrap_yield(int(item["rarity"]))
			if str(item.get("id", "")).begins_with("laser_light_blade"):
				return scrap_yield_starter_blade
			if str(item.get("staff", "")) != "":
				return scrap_yield_staff
		"scroll":
			return scrap_yield_scroll * maxi(int(item.get("count", 1)), 1)
		"note":
			if str(item.get("id", "")) == "find_me_note":
				return scrap_yield_find_me_note
	return -1

## Rolls a number 1..(sum of the weights) and maps it to a rarity: Common 75, Uncommon 18, Rare 13, Epic 9, Legend 5
## (as written these add up to 120, so the roll is 1..120 until the numbers are rebalanced; change the weights above).
static var _lucky_turn: int = 0

## Lucky cheat roll: tier at 100 always spawns (several at 100 alternate, Legendary first), tier at 1 never spawns,
## the rest are weighted by their slider. Returns -1 when every tier is at 1 (caller falls back to the normal roll).
static func _roll_lucky() -> int:
	var v: Array[int] = CheatState.lucky_chance
	var sure: Array[int] = []
	for i in range(4, -1, -1):
		if v[i] >= 100:
			sure.append(i)
	if not sure.is_empty():
		var pick := sure[_lucky_turn % sure.size()]
		_lucky_turn += 1
		return pick
	var total := 0
	for i in 5:
		if v[i] > 1:
			total += v[i]
	if total <= 0:
		return -1
	var r := randi_range(1, total)
	for i in 5:
		if v[i] > 1:
			r -= v[i]
			if r <= 0:
				return i
	return -1

## Hidden-chest odds (only used while `use_hidden_chest_odds` is true, i.e. when a hidden chest rolls its item): Common,
## Uncommon and Rare are more likely and Epic / Legendary less likely than the normal 75/18/13/9/5. The Lucky cheat still overrides.
## Dec 22: weights add up to 1000, so Rare = 6.0%, Epic 3.3%, Legendary 1.6%, Uncommon 19%, Common 70.1%.
static var hidden_weight_common: int = 701
static var hidden_weight_uncommon: int = 190
static var hidden_weight_rare: int = 60
static var hidden_weight_epic: int = 33
static var hidden_weight_legend: int = 16
static var use_hidden_chest_odds: bool = false

## Boss reward odds (only used while `use_boss_reward_odds` is true). Weights, so 0/30/20/10/5 is Common never,
## Uncommon 46%, Rare 31%, Epic 15%, Legendary 8%; the Boss Car luck shift applies on top, as for every other drop.
static var boss_reward_weight_common: int = 0
static var boss_reward_weight_uncommon: int = 30
static var boss_reward_weight_rare: int = 20
static var boss_reward_weight_epic: int = 10
static var boss_reward_weight_legend: int = 5
static var use_boss_reward_odds: bool = false

## Run-wide rarity luck from cleared Boss Cars (totals, set by RunManager): added to Rare / Epic / Legendary and taken
## from Common / Uncommon, as probabilities. Applies to both the normal and the hidden-chest odds.
static var boss_luck_bonus: float = 0.0
static var boss_luck_penalty: float = 0.0

## Base weights -> normalized probabilities with the boss-car luck shift applied.
static func luck_adjusted(base: Array) -> Array:
	var total := 0.0
	for w in base:
		total += maxf(float(w), 0.0)
	var p: Array = []
	var sum := 0.0
	for i in base.size():
		var v := maxf(float(base[i]), 0.0) / maxf(total, 0.001)
		v = v + boss_luck_bonus if i >= 2 else maxf(v - boss_luck_penalty, 0.0)
		p.append(v)
		sum += v
	for i in p.size():
		p[i] /= maxf(sum, 0.001)
	return p

## max_tier (-1 = no cap) is the highest tier that may roll (0 Common .. 4 Legendary); tiers above it get weight 0.
static func roll_tier(max_tier: int = -1) -> int:
	if CheatState.cheat_lucky:
		var lucky := _roll_lucky()
		if lucky >= 0 and (max_tier < 0 or lucky <= max_tier):
			return lucky
	var weights := [rarity_weight_common, rarity_weight_uncommon, rarity_weight_rare, rarity_weight_epic, rarity_weight_legend]
	if use_hidden_chest_odds:
		weights = [hidden_weight_common, hidden_weight_uncommon, hidden_weight_rare, hidden_weight_epic, hidden_weight_legend]
	if use_boss_reward_odds:
		weights = [boss_reward_weight_common, boss_reward_weight_uncommon, boss_reward_weight_rare, boss_reward_weight_epic, boss_reward_weight_legend]
	if boss_luck_bonus > 0.0 or boss_luck_penalty > 0.0:
		weights = luck_adjusted(weights)
	weights = Ascension.adjust_rarity_weights(weights) # ascension 15-17: more Commons, fewer Rares / Epics, no Legendary
	if max_tier >= 0:
		for i in range(max_tier + 1, weights.size()):
			weights[i] = 0
	var total := 0.0
	for w in weights:
		total += maxf(float(w), 0.0)
	if total <= 0.0:
		return 0
	var r := randf() * total
	for i in weights.size():
		var w := maxf(float(weights[i]), 0.0)
		if w > 0.0 and r <= w:
			return i
		r -= w
	return 0

## Rolls a rarity for `item` (type "armor" or "weapon") and writes "rarity" + "stats" into it. Returns the item.
## max_tier caps the rolled rarity (-1 = no cap), see roll_tier(). forced_tier >= 0 skips the roll and uses that rarity
## (the Armory's full armor set gives every piece the same one).
static func roll_item(item: Dictionary, max_tier: int = -1, forced_tier: int = -1) -> Dictionary:
	var tier := clampi(forced_tier, 0, 4) if forced_tier >= 0 else roll_tier(max_tier)
	item["rarity"] = tier
	var stats := {}
	if str(item.get("type", "")) == "armor":
		var centre: int = [overshield_common, overshield_uncommon, overshield_rare, overshield_epic, overshield_legend][tier]
		stats["overshield"] = clampi(randi_range(centre - overshield_roll_spread, centre + overshield_roll_spread), 1, OVERSHIELD_CAP)
		stats["oc_max"] = oc_max_bonus(tier)
		item["armor_x2"] = true # rolled at the doubled values: the inventory must not double it again
	if tier == 4 and str(item.get("slot", "")) == "neck":
		if randf() * 100.0 < necklace_immortal_chance:
			stats["no_old_age"] = 1.0
		else:
			stats["max_age"] = float(randi_range(necklace_age_bonus_min, necklace_age_bonus_max))
	var keys: Array = EFFECT_KEYS.duplicate()
	keys.shuffle()
	var effect_count := tier
	if str(item.get("type", "")) == "weapon" and weapon_always_damage_bonus:
		# Weapons always carry BLADE DAMAGE (EFFECT_VALUES: bigger every rarity); the other slots stay random.
		keys.erase("damage_bonus")
		keys.push_front("damage_bonus")
		effect_count = maxi(tier, 1)
	for i in mini(effect_count, keys.size()):
		var k: String = keys[i]
		stats[k] = (EFFECT_VALUES[k] as Array)[tier]
	item["stats"] = stats
	var ml := Engine.get_main_loop() as SceneTree
	var rm: Node = ml.root.get_node_or_null("RunManager") if ml != null else null
	if rm != null and rm.has_method("assign_item_age_bonus"):
		rm.call("assign_item_age_bonus", item) # Rare+ max-age bonus, shown on the tooltip before pickup
	return item

## Display line for one stat, e.g. "OVERSHIELD +14" or "DAMAGE TAKEN -8%".
static func describe_stat(key: String, value: float) -> String:
	var label: String = EFFECT_LABELS.get(key, key.to_upper())
	match key:
		"overshield":
			return "%s +%d" % [label, int(value)]
		"damage_reduction":
			return "%s -%d%%" % [label, int(value)]
		"oc_max":
			return "%s +%d" % [label, int(value)]
		"max_age", "rarity_max_age":
			return "%s +%d YEARS" % [label, int(value)]
		"no_old_age":
			return label
		"damage_bonus", "oc_regen":
			return "%s +%d%%" % [label, int(value)]
		"iframes":
			return "%s +%.2fs" % [label, value]
	return "%s %+d" % [label, int(value)]

# ---------------------------------------------------------------- equipped totals (gameplay)

## Summed equipped stat (armor + equipped weapon), 0 if none.
static func total(key: String) -> float:
	var pact := RitualBlessing.stat_bonus(key) # Ritual Room: 0 unless a creature was sacrificed this run
	if not Engine.has_meta(INVENTORY_META_KEY):
		return pact
	var st: Variant = Engine.get_meta(INVENTORY_META_KEY)
	if not (st is Dictionary):
		return pact
	var stats: Variant = (st as Dictionary).get("armor_stats", {})
	if not (stats is Dictionary):
		return pact
	return float((stats as Dictionary).get(key, 0.0)) + pact
