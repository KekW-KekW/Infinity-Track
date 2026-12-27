extends RefCounted
## Blood Pact: what the idol of the Ritual Room (ritual_car_1) pays for a creature laid on its altar.
##
## Per creature sacrificed: every stat +40% of its class base (max HP, max Over Charge, Over Charge regen, damage) and
## +1 level in one class specialty of the player's choice (less Over Charge per attack and more damage with that family).
##
## Static, dependency-free state (no preloads of game scripts, so any script may read it without a load cycle). It lives
## for one run: RunManager._reset_progression() clears it when a new run starts.

## Share of the class base added to every stat per sacrifice (0.4 = +40%).
static var stat_bonus_per_sacrifice: float = 0.4
## Over Charge an attack costs less per specialty level bought with blood (the same thing the class "+N" stands for).
static var specialty_stamina_cut_per_level: float = 1.0
## Extra damage with the chosen family per specialty level (0.15 = +15%). Staves & Scrolls cost no Over Charge, so this is
## all a level gives them.
static var specialty_damage_per_level: float = 0.15

## Creatures given to the idol this run.
static var sacrifices: int = 0
## Blood worn by Space Nomad for the rest of the run (0 = clean .. 1 = drenched). ritual_blood_stain.gd shows it in
## every later car; it is washed off when the run ends.
static var blood_on_player: float = 0.0
## Switch for the worn blood, and how much of it one sacrifice leaves on the player (0..1).
static var blood_stays_on_player: bool = true
static var blood_kept_per_sacrifice: float = 1.0
## Specialty id -> levels bought with blood this run.
static var specialty_levels: Dictionary = {}
## Wildgrass Car visits this run (RunManager counts them as cars are entered). Each one lets the next Mystery node of
## the route map lead to the Ritual Room.
static var wildgrass_visits: int = 0
## Wildgrass Car visits the route map has already answered with a Ritual Room this run (see route_map.gd).
static var rooms_served: int = 0

const RITUAL_SCENE := "res://scenes/ritual_car_1.tscn"
const WILDGRASS_SCENE_NAME := "wildgrass_car_1"
const INVENTORY_META_KEY := "infinity_train_inventory_state"

## The six class specialties a level can be put into (ids match character_roster.gd).
const SPECIALTIES: Array[Dictionary] = [
	{"id": "small", "title": "SMALL WEAPONS", "note": "Laser Blade, Cleaver, Tonfa, Nunchaku, Claws"},
	{"id": "heavy", "title": "HEAVY WEAPONS", "note": "Tier 3 & 4 melee, Chainsaw"},
	{"id": "bow_thrown", "title": "BOW & THROWN", "note": "Bow, Whip, Kusarigama, Harpoon, Boomerang, thrown weapons"},
	{"id": "thrown", "title": "THROWN ITEMS", "note": "Knives, Darts, Shuriken, Kunai, Tomahawk, Javelin, Chakram, Bolas"},
	{"id": "guns", "title": "GUNS", "note": "Pistol, Six-Shooter, Machine Gun, Shotgun, Sniper Rifle, Grenade Launcher"},
	{"id": "staves_scrolls", "title": "STAVES & SCROLLS", "note": "All Staves and Scrolls"},
]

static func reset() -> void:
	sacrifices = 0
	blood_on_player = 0.0
	specialty_levels.clear()
	rooms_served = 0
	wildgrass_visits = 0

## RunManager calls this for every car entered in a run.
static func note_car_entered(scene_path: String) -> void:
	if scene_path.get_file().get_basename() == WILDGRASS_SCENE_NAME:
		wildgrass_visits += 1

## Records one sacrifice and the specialty the player put the level into.
static func add_sacrifice(specialty_id: String) -> void:
	sacrifices += 1
	if blood_stays_on_player:
		blood_on_player = clampf(blood_on_player + blood_kept_per_sacrifice, 0.0, 1.0)
	if specialty_id != "":
		specialty_levels[specialty_id] = level(specialty_id) + 1

## Multiplier on the class pools (max HP, max Over Charge): 1.0 with no sacrifice, 1.4 after one.
static func stat_multiplier() -> float:
	return 1.0 + stat_bonus_per_sacrifice * float(sacrifices)

## Percent added to an equipped-stat total (ItemRarity.total): damage and Over Charge regen rise with every sacrifice.
## The Laser Light Blade has no weapon entry of its own, so its SMALL WEAPONS levels are added to its damage here.
static func stat_bonus(key: String) -> float:
	if sacrifices <= 0:
		return 0.0
	if key == "oc_regen":
		return stat_bonus_per_sacrifice * 100.0 * float(sacrifices)
	if key == "damage_bonus":
		var blade := specialty_damage_per_level * 100.0 * float(level("small")) if _blade_in_hand() else 0.0
		return stat_bonus_per_sacrifice * 100.0 * float(sacrifices) + blade
	return 0.0

## True while the Laser Light Blade (no other weapon) is in hand.
static func _blade_in_hand() -> bool:
	if not Engine.has_meta(INVENTORY_META_KEY):
		return true
	var st: Variant = Engine.get_meta(INVENTORY_META_KEY)
	if not (st is Dictionary):
		return true
	var eq: Variant = (st as Dictionary).get("equipped_weapon", {})
	return not (eq is Dictionary and str((eq as Dictionary).get("archetype", "")) != "")

## Over Charge one Laser Light Blade slash costs, after the SMALL WEAPONS levels bought with blood (`base` = the
## game's own cost).
static func blade_cost(base: float) -> float:
	var cut := specialty_stamina_cut_per_level * float(level("small"))
	return base if cut <= 0.0 else maxf(base - cut, minf(base, 0.25))

static func level(specialty_id: String) -> int:
	return int(specialty_levels.get(specialty_id, 0))

## Levels held across the weapon families a weapon belongs to (a throwing knife is both "bow_thrown" and "thrown").
static func levels_in(groups: Array) -> int:
	var n := 0
	for g in groups:
		n += level(str(g))
	return n

## Over Charge cut per attack for a weapon of those families.
static func stamina_cut(groups: Array) -> float:
	return specialty_stamina_cut_per_level * float(levels_in(groups))

## Damage multiplier for a weapon of those families (1.0 = none).
static func specialty_damage_mult(groups: Array) -> float:
	return 1.0 + specialty_damage_per_level * float(levels_in(groups))

## Spell damage multiplier: spells do not go through the blade damage bonus, so the +40% is applied here with the
## Staves & Scrolls levels.
static func spell_mult() -> float:
	return stat_multiplier() * specialty_damage_mult(["staves_scrolls"])

## "SMALL WEAPONS +3": the specialty as the player now holds it, counting the class's own number.
static func label_for(specialty_id: String, class_specialty_id: String, class_level: int) -> String:
	var title := specialty_id.to_upper()
	for s in SPECIALTIES:
		if str(s["id"]) == specialty_id:
			title = str(s["title"])
	var total := level(specialty_id) + (class_level if class_specialty_id == specialty_id else 0)
	return "%s +%d" % [title, total]
