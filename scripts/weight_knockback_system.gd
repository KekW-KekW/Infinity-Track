extends Node
## Enemy Weight Registry & Weight-Based Knockback System (weight_knockback_system).
## Created by weapon_archetypes_manager.gd as its child "WeightKnockbackSystem"; the manager asks knockback_feet() on every
## archetype-weapon shove. Every number lives in the exports below: change the defaults here to retune the whole game.
##
## Rules (weapon weight vs enemy weight):
##   enemy 2+ classes heavier   -> enemy_plus_two_or_more_knockback_feet (0 = does not move)
##   enemy 1 class heavier      -> enemy_plus_one_class_knockback_feet (0.5 ft)
##   even weight class          -> even_weight_knockback_feet (1 ft)
##   weapon heavier             -> knockback_step_distances[steps - 1] (2 / 4 / 6 / 8 ft), steps = (weapon - enemy) / weight_per_step;
##                                 past the end of the table each extra step adds feet_per_step_past_table
##   Biodome Forest             -> any of its enemies with weight >= biodome_immovable_min_weight never moves
##   Warp Pipe / Doom           -> no weights (exempt): the old tier knockback is used there
##   Testing Room               -> every enemy is found by its own script, so it keeps the weight of its home room
## A weapon with a negative weight (unassigned) or an enemy with no weight keeps the old tier knockback
## (knockback_tier_low / medium / big in weapon_archetypes_manager.gd), except the Biodome rule, which always holds.

## Master switch: false = the old tier knockback everywhere.
@export var weight_knockback_enabled: bool = true

@export_group("Knockback Rules")
## Feet an enemy moves when it is 2 or more weight classes heavier than the weapon.
@export var enemy_plus_two_or_more_knockback_feet: float = 0.0
## Feet an enemy moves when it is exactly 1 weight class heavier than the weapon.
@export var enemy_plus_one_class_knockback_feet: float = 0.5
## Feet an enemy moves when the weapon is in the same weight class.
@export var even_weight_knockback_feet: float = 1.0
## Feet for 1, 2, 3, 4 ... steps of extra weapon weight (weight-5 reference: weapon 6 = 2 ft, 7 = 4 ft, 8 = 6 ft, 9 = 8 ft).
@export var knockback_step_distances: PackedFloat32Array = PackedFloat32Array([2.0, 4.0, 6.0, 8.0])
## Weight difference that counts as one step.
@export var weight_per_step: float = 1.0
## Feet added for every step past the end of knockback_step_distances.
@export var feet_per_step_past_table: float = 2.0
## Biodome Forest: its enemies at or above this weight are immovable.
@export var biodome_immovable_min_weight: float = 6.0
## Room name (key of enemy_weights_by_room) the Biodome rule applies to.
@export var biodome_room_name: String = "Biodome Forest"
## Rooms with no weights: knockback there stays on the old tiers.
@export var exempt_rooms: PackedStringArray = PackedStringArray(["Warp Pipe", "Doom"])
## Metres per foot (game units are metres).
@export var meters_per_foot: float = 0.3048

@export_group("Weights")
## Non-boss enemy weights, by car / room. Names match enemy_lookup below.
@export var enemy_weights_by_room: Dictionary = {
	"Biodome Forest": {"Tech Flytrap": 6.0, "Flower": 6.0, "Tick": 1.0, "Forest Monster": 6.0},
	"Ocean": {"Techno Shark": 3.0, "Eel": 2.0, "Mimic": 4.0, "Tide Crab": 4.0, "Serpent": 4.0, "Pirate Crew": 2.0},
	"IKEA Room": {"Mannequin": 2.0},
	"Undead Asylum": {"Hollow": 2.0, "Knight": 3.0, "Undead Crossbow Unit": 2.0},
	"Warp Pipe": {},
	"Lost City": {"Zombie Shambler": 3.0, "Runner": 2.0, "Brute": 5.0},
	"Hive Mind": {"Hive Mind Host": 6.0, "Tick": 1.0, "Wasp": 1.0},
	"Cat Tree": {"Cat": 1.0},
	"Blocky": {"Brick Mite": 1.0, "Slab Sentinel": 5.0, "Everything Else": 3.0},
	"Broken Car": {"Zombie Shambler": 3.0, "Runner": 3.0, "Brute": 4.0, "Drone": 2.0},
	"Lava Room": {"Frog": 4.0, "Brute": 5.0, "Cinder Fiend": 3.0},
	"Cryo Room": {"Tick": 1.0, "Drone": 2.0, "Specimen": 3.0},
	"Gravity Room": {"Cyber Eye": 2.0, "Graviton Pulsar": 4.0},
	"Backrooms": {"Stalker": 3.0, "Twisted One": 2.0, "Smiler": 6.0},
	"Doom": {},
	"Tutorial": {"Drone": 1.0, "Statue": 6.0},
}
## Boss weights.
@export var boss_weights: Dictionary = {
	"Lord of Snow": 6.0, "Conductor (Cindermaw)": 6.0, "Mutant": 6.0, "Black Knight": 6.0, "Undead Demon": 6.0,
	"Abominable Snowman": 6.0, "Surge (Red Spaceman)": 5.0, "Pirate Captain": 5.0, "Techno-Angler": 6.0, "Ikazuron": 10.0,
}
## Weapon weight classes (1 light .. 5 heaviest) by archetype id. Negative = unassigned (keeps the old tier knockback).
## The starting Dagger (Laser Light Blade) is class 1 but has no knockback at all, so it is not listed.
@export var weapon_weights: Dictionary = {
	# Class 1
	"cleaver": 1.0, "tonfa": 1.0, "nunchaku": 1.0, "katar": 1.0, "claws": 1.0,
	"chainsaw": 1.0, "whip": 1.0, "kusarigama": 1.0, "harpoon": 1.0, "boomerang": 1.0, "bow": 1.0, "pistol": 1.0, "six_shooter": 1.0, "machine_gun": 1.0,
	"smoke_grenade": 1.0, "incendiary_grenade": 1.0, "molotov": 1.0, "caltrops": 1.0, "throwing_knife": 1.0, "dart": 1.0,
	"shuriken": 1.0, "kunai": 1.0, "tomahawk": 1.0,
	# Class 2
	"katana": 2.0, "rapier": 2.0, "scimitar": 2.0, "machete": 2.0, "club": 2.0,
	"javelin": 2.0, "chakram": 2.0, "bolas": 2.0, "pilum": 2.0,
	# Class 3
	"shotgun": 3.0, "throwing_club": 3.0, "fire_axe": 3.0,
	# Class 4
	"zweihander": 4.0, "scythe": 4.0, "trident": 4.0, "glaive": 4.0, "morning_star": 4.0,
	"frag_grenade": 4.0, "pipe_bomb": 4.0, "dynamite": 4.0, "flashbang": 4.0,
	# Class 5
	"sledgehammer": 5.0, "greatsword": 5.0, "lance": 5.0, "battleaxe": 5.0, "grenade_launcher": 5.0, "sniper_rifle": 5.0,
}

@export_group("Weight Feel (melee combos, Dec 20)")
## Extra weight steps a combo finisher adds to the weapon's weight (knockback only).
@export var finisher_weight_steps: float = 1.0
## Hit-stop in milliseconds by weapon weight 1..5 (the Laser Light Blade has no weight, so no hit-stop).
@export var hit_stop_ms_by_weight: PackedFloat32Array = PackedFloat32Array([30.0, 45.0, 60.0, 80.0, 110.0])
## Camera shake amplitude (metres of camera offset) by weapon weight 1..5, and how long it lasts (seconds).
@export var shake_by_weight: PackedFloat32Array = PackedFloat32Array([0.008, 0.014, 0.022, 0.034, 0.055])
@export var shake_time_by_weight: PackedFloat32Array = PackedFloat32Array([0.08, 0.10, 0.13, 0.17, 0.24])
## Enemy stagger (seconds held still) by weapon weight 1..5, before the weight comparison below.
@export var stagger_by_weight: PackedFloat32Array = PackedFloat32Array([0.0, 0.12, 0.2, 0.3, 0.45])
## Stagger / shake scale per weight class the weapon is heavier (+) or lighter (-) than the enemy.
@export var stagger_scale_per_weight_diff: float = 0.2
## Extra weight on a finisher for hit-stop, shake and stagger lookups (the +1 step).
@export var finisher_feel_weight_bonus: int = 1

@export_group("Lookup (script -> table entry)")
## Which table entry an enemy uses: "<script file>:<Kind name or kind string>" or just "<script file>" -> [room, enemy name].
## Lookup is by the enemy's own script, so an enemy brought into the Testing Room keeps its home-room weight.
@export var enemy_lookup: Dictionary = {
	"jungle_enemy:FLYTRAP": ["Biodome Forest", "Tech Flytrap"],
	"jungle_enemy:FLOWER": ["Biodome Forest", "Flower"],
	"jungle_enemy:TICK": ["Biodome Forest", "Tick"],
	"forest_monster": ["Biodome Forest", "Forest Monster"],
	"ocean_enemy:SHARK": ["Ocean", "Techno Shark"],
	"ocean_enemy:EEL": ["Ocean", "Eel"],
	"treasure_mimic": ["Ocean", "Mimic"],
	"island_enemy:CRAB": ["Ocean", "Tide Crab"],
	"island_enemy:SERPENT": ["Ocean", "Serpent"],
	"pirate_crew_enemy": ["Ocean", "Pirate Crew"],
	"mannequin_enemy": ["IKEA Room", "Mannequin"],
	"asylum_undead:HOLLOW": ["Undead Asylum", "Hollow"],
	"asylum_undead:KNIGHT": ["Undead Asylum", "Knight"],
	"asylum_undead:CROSSBOW": ["Undead Asylum", "Undead Crossbow Unit"],
	"lost_city_zombie:SHAMBLER": ["Lost City", "Zombie Shambler"],
	"lost_city_zombie:RUNNER": ["Lost City", "Runner"],
	"lost_city_zombie:BRUTE": ["Lost City", "Brute"],
	# The Testing Room's zombies are the Zombie Car's (same bodies as the Lost City's): they use the Lost City weights.
	"zombie_enemy:SHAMBLER": ["Lost City", "Zombie Shambler"],
	"zombie_enemy:RUNNER": ["Lost City", "Runner"],
	"zombie_enemy:BRUTE": ["Lost City", "Brute"],
	"hivemind_enemy:HOST": ["Hive Mind", "Hive Mind Host"],
	"hivemind_enemy:CREATURE": ["Hive Mind", "Tick"],
	"hivemind_enemy:MOTH": ["Hive Mind", "Wasp"],
	"cat_enemy": ["Cat Tree", "Cat"],
	"blocky_mob:MITE": ["Blocky", "Brick Mite"],
	"blocky_mob:SENTINEL": ["Blocky", "Slab Sentinel"],
	"blocky_mob:FARMHAND": ["Blocky", "Everything Else"],
	"blocky_mob:SHADE": ["Blocky", "Everything Else"],
	"cube_drone_enemy": ["Blocky", "Everything Else"],
	"frozen_city_zombie:SHAMBLER": ["Broken Car", "Zombie Shambler"],
	"frozen_city_zombie:RUNNER": ["Broken Car", "Runner"],
	"frozen_city_zombie:BRUTE": ["Broken Car", "Brute"],
	"frozen_drone_enemy": ["Broken Car", "Drone"],
	"lava_enemy:frog": ["Lava Room", "Frog"],
	"lava_enemy:brute": ["Lava Room", "Brute"],
	"lava_enemy:fiend": ["Lava Room", "Cinder Fiend"],
	"cryo_tick": ["Cryo Room", "Tick"],
	"cryo_drone": ["Cryo Room", "Drone"],
	"cryo_specimen": ["Cryo Room", "Specimen"],
	"gravity_enemy:eye": ["Gravity Room", "Cyber Eye"],
	"gravity_enemy:warden": ["Gravity Room", "Cyber Eye"],
	"gravity_enemy:slammer": ["Gravity Room", "Graviton Pulsar"],
	"backrooms_enemy:PALE": ["Backrooms", "Stalker"],
	"backrooms_enemy:TWISTED": ["Backrooms", "Twisted One"],
	"backrooms_enemy:SMILER": ["Backrooms", "Smiler"],
	"tutorial_target:DRONE": ["Tutorial", "Drone"],
	"tutorial_target:LOCK": ["Tutorial", "Statue"],
}
## Boss script file -> boss_weights name.
@export var boss_lookup: Dictionary = {
	"frost_boss": "Lord of Snow", "conductor_boss": "Conductor (Cindermaw)", "mutant_boss": "Mutant",
	"knight_boss": "Black Knight", "asylum_demon_boss": "Undead Demon", "abominable_snowman_boss": "Abominable Snowman",
	"reactor_boss": "Surge (Red Spaceman)", "pirate_boss": "Pirate Captain", "techno_angler_boss": "Techno-Angler", "kaiju_boss": "Ikazuron",
}
## Car scene file -> room name (finds the exempt rooms; everything else goes by the enemy's own script).
@export var room_car_ids: Dictionary = {
	"jungle_car_1": "Biodome Forest", "ocean_car_1": "Ocean", "island_car_1": "Ocean", "treasure_car_1": "Ocean",
	"ikea_car_1": "IKEA Room", "asylum_car_1": "Undead Asylum", "asylum_return_car_1": "Undead Asylum",
	"mario_car_1": "Warp Pipe", "lost_city_car_1": "Lost City", "hivemind_car_1": "Hive Mind", "cat_car_1": "Cat Tree",
	"blocky_car_1": "Blocky", "broken_car_1": "Broken Car", "lava_car_1": "Lava Room", "cryo_car_1": "Cryo Room",
	"gravity_car_1": "Gravity Room", "backrooms_car_1": "Backrooms", "doom_car_1": "Doom", "level_plane_1": "Tutorial",
	"testing_room_1": "Testing Room",
}
## Enemy properties read to tell kinds apart (int enums are named through the script's Kind enum).
@export var kind_properties: PackedStringArray = PackedStringArray(["kind"])

# ---------------------------------------------------------------- lookups

## Room name of the car `node` is in ("" = unknown).
func current_room(node: Node) -> String:
	var n := node
	while n != null:
		if n.scene_file_path != "":
			var id := n.scene_file_path.get_file().get_basename()
			if room_car_ids.has(id):
				return str(room_car_ids[id])
		n = n.get_parent()
	if node != null and node.is_inside_tree() and node.get_tree().current_scene != null:
		var cid := node.get_tree().current_scene.scene_file_path.get_file().get_basename()
		return str(room_car_ids.get(cid, ""))
	return ""

## [home room, enemy name] for a non-boss enemy, [] if it has no entry.
func enemy_entry(enemy: Node) -> Array:
	var file := _script_file(enemy)
	if file == "":
		return []
	var kind := _kind_name(enemy)
	if kind != "" and enemy_lookup.has(file + ":" + kind):
		return enemy_lookup[file + ":" + kind]
	if enemy_lookup.has(file):
		return enemy_lookup[file]
	return []

## Weight of `enemy` (boss or not). Negative = none assigned / exempt room.
func enemy_weight(enemy: Node) -> float:
	if enemy == null or not is_instance_valid(enemy):
		return -1.0
	if current_room(enemy) in exempt_rooms:
		return -1.0
	var file := _script_file(enemy)
	if boss_lookup.has(file):
		return float(boss_weights.get(str(boss_lookup[file]), -1.0))
	var entry := enemy_entry(enemy)
	if entry.size() < 2 or str(entry[0]) in exempt_rooms:
		return -1.0
	var room: Dictionary = enemy_weights_by_room.get(str(entry[0]), {})
	return float(room.get(str(entry[1]), -1.0))

## Weight of a weapon archetype id. Negative = not assigned.
func weapon_weight(weapon_id: String) -> float:
	return float(weapon_weights.get(weapon_id, -1.0))

## True when the Biodome rule pins this enemy in place.
func biodome_immovable(enemy: Node, weight: float = -2.0) -> bool:
	if weight < -1.5:
		weight = enemy_weight(enemy)
	if weight < 0.0:
		return false
	var entry := enemy_entry(enemy)
	return entry.size() >= 2 and str(entry[0]) == biodome_room_name and weight >= biodome_immovable_min_weight

## Staff & Scroll spells (spell_system.gd): can a spell of weight `spell_weight` move this enemy?
## inclusive = true: enemies at or below spell_weight move (Water push, weight 4).
## inclusive = false: only enemies lighter than spell_weight move (Gravity Ball pull: weight 3 and heavier stay put).
## An enemy with no assigned weight moves; the Biodome rule always holds.
func spell_can_move(enemy: Node, spell_weight: float, inclusive: bool = true) -> bool:
	var ew := enemy_weight(enemy)
	if ew < 0.0:
		return true
	if biodome_immovable(enemy, ew):
		return false
	return ew <= spell_weight if inclusive else ew < spell_weight

## Feet `weapon_id` shoves `enemy`. Negative = the weight rules don't apply (use the old tier knockback).
func knockback_feet(weapon_id: String, enemy: Node, weight_bonus: float = 0.0) -> float:
	if not weight_knockback_enabled:
		return -1.0
	var ew := enemy_weight(enemy)
	if ew < 0.0:
		return -1.0
	if biodome_immovable(enemy, ew):
		return 0.0
	var ww := weapon_weight(weapon_id)
	if ww < 0.0:
		return -1.0
	return feet_for_weights(ww + weight_bonus, ew)

## The weight table itself: feet for a weapon weight against an enemy weight.
func feet_for_weights(weapon_w: float, enemy_w: float) -> float:
	var class_delta := enemy_w - weapon_w
	if is_equal_approx(class_delta, 0.0):
		return maxf(even_weight_knockback_feet, 0.0)
	if class_delta > 0.0:
		if class_delta < 2.0 * maxf(weight_per_step, 0.001) - 0.0001:
			return maxf(enemy_plus_one_class_knockback_feet, 0.0)
		return maxf(enemy_plus_two_or_more_knockback_feet, 0.0)
	var steps := maxi(int(floor((weapon_w - enemy_w) / maxf(weight_per_step, 0.001) + 0.0001)), 1)
	var n := knockback_step_distances.size()
	if n == 0:
		return maxf(even_weight_knockback_feet, 0.0)
	if steps <= n:
		return maxf(knockback_step_distances[steps - 1], 0.0)
	return maxf(knockback_step_distances[n - 1] + feet_per_step_past_table * float(steps - n), 0.0)

func _by_weight(arr: PackedFloat32Array, weight: float) -> float:
	if arr.is_empty() or weight < 1.0:
		return 0.0
	return arr[clampi(int(round(weight)) - 1, 0, arr.size() - 1)]

## Hit-stop (seconds) for a weapon; 0 when it has no weight.
func hit_stop_seconds(weapon_id: String, finisher: bool = false) -> float:
	var w := weapon_weight(weapon_id)
	return _by_weight(hit_stop_ms_by_weight, w + (float(finisher_feel_weight_bonus) if finisher and w >= 1.0 else 0.0)) / 1000.0

func shake_amplitude(weapon_id: String, finisher: bool = false) -> float:
	var w := weapon_weight(weapon_id)
	return _by_weight(shake_by_weight, w + (float(finisher_feel_weight_bonus) if finisher and w >= 1.0 else 0.0))

func shake_seconds(weapon_id: String, finisher: bool = false) -> float:
	var w := weapon_weight(weapon_id)
	return _by_weight(shake_time_by_weight, w + (float(finisher_feel_weight_bonus) if finisher and w >= 1.0 else 0.0))

## Stagger seconds on `enemy`, scaled by weapon weight vs enemy weight.
func stagger_seconds(weapon_id: String, enemy: Node, finisher: bool = false) -> float:
	var w := weapon_weight(weapon_id)
	if w < 1.0:
		return 0.0
	var base := _by_weight(stagger_by_weight, w + (float(finisher_feel_weight_bonus) if finisher else 0.0))
	var ew := enemy_weight(enemy)
	if ew < 0.0:
		return base
	return base * clampf(1.0 + (w - ew) * stagger_scale_per_weight_diff, 0.0, 1.6)

## Same as knockback_feet, in metres (negative = not weight-based).
func knockback_meters(weapon_id: String, enemy: Node, weight_bonus: float = 0.0) -> float:
	var ft := knockback_feet(weapon_id, enemy, weight_bonus)
	return ft if ft < 0.0 else ft * meters_per_foot

# ---------------------------------------------------------------- helpers

func _script_file(enemy: Node) -> String:
	var s: Script = enemy.get_script() as Script
	return s.resource_path.get_file().get_basename() if s != null else ""

func _kind_name(enemy: Node) -> String:
	for prop in kind_properties:
		var v: Variant = enemy.get(prop)
		if v == null:
			continue
		if v is String or v is StringName:
			return str(v)
		if v is int:
			var s: Script = enemy.get_script() as Script
			while s != null:
				var consts := s.get_script_constant_map()
				var en: Variant = consts.get("Kind")
				if en is Dictionary:
					for key in en:
						if int(en[key]) == int(v):
							return str(key)
				s = s.get_base_script()
			return str(v)
	return ""
