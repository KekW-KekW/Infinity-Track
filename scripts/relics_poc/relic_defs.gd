extends RefCounted
## Totem data for the relics_poc proof of concept (TOTEMS // TECHNO COMBAT & UTILITY AUGMENTS concept sheet).
## Pure data: ids, sheet numbers, names, the sheet's description text, which event fires each totem and its accent colour.
## The behaviour of each totem lives in relics_poc.gd (functions _fire_<id> / _hit_<id>); icons are cut from the sheet
## into res://assets/relics_poc/icons/.
##
## trigger values (the manager's event hooks):
##   "timer"          fires by itself on a cooldown (see RelicsPoc._interval)
##   "melee_hit"      fires on every Laser Light Blade hit (RelicsPoc.notify_melee_hit)
##   "overcharge_max" fires when Over Charge fills to its maximum
##   "first_enemy"    fires once per car, on the first enemy spotted (re-armed by RelicsPoc.notify_car_entered)
##   "passive"        always on (a value other systems ask the manager for)

const CharacterRoster := preload("res://scripts/character_roster.gd")
const ICON_DIR := "res://assets/relics_poc/icons/"

const CYAN := Color(0.25, 0.9, 1.0)
const MAGENTA := Color(1.0, 0.3, 0.9)

const RELICS: Array[Dictionary] = [
	{"id": "lasso", "num": 1, "name": "LASSO", "trigger": "timer", "tag": "PERIODIC",
		"desc": "Pulls enemies and stuns them on impact.", "color": Color(0.3, 0.9, 1.0)},
	{"id": "ice", "num": 2, "name": "ICE", "trigger": "melee_hit", "tag": "ON HIT",
		"desc": "Slows enemies and coats them in blue frost.", "color": Color(0.6, 0.9, 1.0)},
	{"id": "fire", "num": 3, "name": "FIRE", "trigger": "melee_hit", "tag": "ON HIT",
		"desc": "Inflicts burning Damage Over Time (DOT).", "color": Color(1.0, 0.45, 0.1)},
	{"id": "corrosive", "num": 4, "name": "CORROSIVE", "trigger": "melee_hit", "tag": "ON HIT",
		"desc": "Inflicts acidic Damage Over Time (DOT).", "color": Color(0.35, 1.0, 0.05)},
	{"id": "gasoline", "num": 5, "name": "GASOLINE", "trigger": "melee_hit", "tag": "ON HIT // PASSIVE",
		"desc": "Expanded radius. Fire attacks ignite fuel, causing DOT to player & enemy.", "color": Color(1.0, 0.7, 0.15)},
	{"id": "water_cannon", "num": 6, "name": "WATER CANNON", "trigger": "timer", "tag": "PERIODIC",
		"desc": "Blasts water; freezes enemies solid in frozen biomes.", "color": Color(0.3, 0.6, 1.0)},
	{"id": "pocket_buckshot", "num": 7, "name": "POCKET BUCKSHOT", "trigger": "overcharge_max", "tag": "ON OVER CHARGE MAX",
		"desc": "Compatibility error: Fires buckshot when Overcharge is maxed.", "color": Color(1.0, 0.8, 0.3)},
	{"id": "volleyball", "num": 8, "name": "VOLLEYBALL", "trigger": "timer", "tag": "ON KILL",
		"desc": "Kinetic orb summoned when an enemy dies: deals more damage the longer it is airborne. Despawns after 3 touches, then a 4 second cooldown.", "color": Color(0.85, 0.45, 1.0)},
	{"id": "frost_crown", "num": 9, "name": "FROST CROWN", "trigger": "timer", "tag": "PERIODIC",
		"desc": "Periodically pulses a freezing cryogenic chilling AoE.", "color": Color(0.55, 0.85, 1.0)},
	{"id": "vines", "num": 10, "name": "VINES", "trigger": "first_enemy", "tag": "ON CAR ENTRY",
		"desc": "Automatically slows and poisons the first enemy it sees.", "color": Color(0.3, 0.9, 0.25)},
	{"id": "cyborg_statue", "num": 11, "name": "CYBORG STATUE", "trigger": "passive", "tag": "PASSIVE",
		"desc": "Enhances economy: Get more value out of credits.", "color": Color(0.95, 0.75, 0.35)},
	{"id": "proto_arm", "num": 12, "name": "PROTO ARM", "trigger": "passive", "tag": "PASSIVE",
		"desc": "Enhances combat range: Higher attack reach.", "color": Color(0.3, 0.85, 1.0)},
	{"id": "shovel", "num": 13, "name": "SHOVEL", "trigger": "melee_hit", "tag": "ON HIT",
		"desc": "Melee utility: Bounces off enemies on impact.", "color": Color(0.85, 0.7, 0.5)},
	{"id": "raygun", "num": 14, "name": "RAYGUN", "trigger": "timer", "tag": "PERIODIC",
		"desc": "Fires an expanding area-of-effect (AoE) laser beam.", "color": Color(0.3, 0.95, 1.0)},
	{"id": "throwing_knife", "num": 15, "name": "THROWING KNIFE", "trigger": "timer", "tag": "RAPID FIRE",
		"desc": "Lightweight projectile launched rapidly at enemies.", "color": Color(0.4, 0.9, 1.0)},
	{"id": "throwing_axe", "num": 16, "name": "THROWING AXE", "trigger": "timer", "tag": "PERIODIC",
		"desc": "Launched thrown weapon that ricochets off surfaces & foes.", "color": Color(1.0, 0.35, 0.95)},
]

# ---------------------------------------------------------------- BOSS TOTEMS (BOSS TOTEMS // PART 1 + PART 2 sheets)
## Nine boss sets of five totems. Still proof of concept: no boss drops them; the Totem Lab lays them out on racks.
## "scene" is only a note of which boss the set belongs to (nothing reads it).
const BOSSES: Array[Dictionary] = [
	{"id": "surge", "num": 1, "name": "SURGE", "car": "REACTOR BOSS", "scene": "reactor_car_1", "color": Color(0.3, 0.95, 1.0)},
	{"id": "lord_of_snow", "num": 2, "name": "LORD OF SNOW", "car": "FROST BOSS", "scene": "frost_car_1", "color": Color(0.62, 0.88, 1.0)},
	{"id": "cindermaw", "num": 3, "name": "CINDERMAW ENGINE 13", "car": "CONDUCTOR BOSS", "scene": "conductor_car_1", "color": Color(1.0, 0.45, 0.12)},
	{"id": "black_knight", "num": 4, "name": "BLACK KNIGHT", "car": "CATHEDRAL BOSS", "scene": "knight_car_1", "color": Color(0.62, 0.42, 1.0)},
	{"id": "undead_demon", "num": 5, "name": "UNDEAD DEMON", "car": "ASYLUM RETURN", "scene": "asylum_car_1", "color": Color(0.95, 0.25, 0.3)},
	{"id": "mutant_zombie", "num": 6, "name": "MUTANT ZOMBIE", "car": "LOST CITY", "scene": "lost_city_car_1", "color": Color(0.2, 0.95, 0.8)},
	{"id": "pirate_captain", "num": 7, "name": "CYBORG PIRATE CAPTAIN", "car": "ISLAND", "scene": "island_car_1", "color": Color(1.0, 0.3, 0.85)},
	{"id": "yeti", "num": 8, "name": "YETI", "car": "BROKEN CAR", "scene": "broken_car_1", "color": Color(0.78, 0.93, 1.0)},
	{"id": "bark_sentinel", "num": 9, "name": "BARK SENTINEL", "car": "BIODOME FOREST", "scene": "forest_car_1", "color": Color(0.45, 1.0, 0.2)},
	{"id": "techno_angler", "num": 10, "name": "TECHNO-ANGLER", "car": "FISHING CAR", "scene": "fishing_car_1", "color": Color(0.3, 0.95, 1.0)},
	{"id": "wildgrass", "num": 11, "name": "WILDGRASS CREATURES", "car": "WILDGRASS CAR", "scene": "wildgrass_car_1", "color": Color(0.45, 1.0, 0.7)},
	{"id": "wildgrass_2", "num": 12, "name": "WILDGRASS CREATURES II", "car": "WILDGRASS CAR", "scene": "wildgrass_car_1", "color": Color(1.0, 0.72, 0.5)},
]

## trigger values used by the boss sets (handled in relics_poc_boss.gd), besides "timer" / "melee_hit" / "passive":
##   "overcharge_max"  "swing" (every Nth slash)  "sprint"  "still"  "car_entry"  "player_hit"  "roll"  "kill"
##   "landing"  "zone" (wet floor / debris / hazard)  "stim"  "heal"  "car_clear"  "dot_tick"  "lethal"
const BOSS_RELICS: Array[Dictionary] = [
	# 01 SURGE
	{"id": "capacitor_core", "boss": "surge", "num": 1, "name": "OVERCHARGE CAPACITOR CORE", "trigger": "overcharge_max", "tag": "ON OVER CHARGE MAX",
		"desc": "Max Over Charge emits shock-ring and boosts blade speed.", "color": Color(0.3, 0.95, 1.0)},
	{"id": "twin_barrel_vent", "boss": "surge", "num": 2, "name": "TWIN-BARREL VENT MODULE", "trigger": "swing", "tag": "EVERY 3RD SLASH",
		"desc": "Every 3rd slash fires a piercing plasma bolt.", "color": Color(0.4, 0.9, 1.0)},
	{"id": "sawtooth_gear", "boss": "surge", "num": 3, "name": "SURGE'S SAW-TOOTH GEAR", "trigger": "melee_hit", "tag": "ON HIT",
		"desc": "Bonus stagger and electric sparks jump to 1 foe.", "color": Color(0.55, 0.95, 1.0)},
	{"id": "arc_pylon", "boss": "surge", "num": 4, "name": "REACTOR ARC PYLON", "trigger": "still", "tag": "STANDING STILL",
		"desc": "Stand still 1.5s: plasma drone zaps closest foe.", "color": Color(0.35, 1.0, 0.95)},
	{"id": "thruster_coil", "boss": "surge", "num": 5, "name": "OVERDRIVE THRUSTER COIL", "trigger": "sprint", "tag": "SPRINTING",
		"desc": "Shift-sprint through foes deals shock and +10 Over Charge.", "color": Color(0.45, 0.8, 1.0)},
	# 02 LORD OF SNOW
	{"id": "permafrost_shard", "boss": "lord_of_snow", "num": 1, "name": "PERMAFROST CROWN SHARD", "trigger": "melee_hit", "tag": "ON HIT",
		"desc": "Melee chills foes; hitting chilled triggers cryo burst (5s cooldown).", "color": Color(0.6, 0.9, 1.0)},
	{"id": "throne_rune", "boss": "lord_of_snow", "num": 2, "name": "THRONE RUNE CONDUIT", "trigger": "car_entry", "tag": "ON CAR ENTRY",
		"desc": "Entering a car freezes nearest foe for 2.5s.", "color": Color(0.55, 0.85, 1.0)},
	{"id": "glacial_halberd", "boss": "lord_of_snow", "num": 3, "name": "GLACIAL HALBERD EDGE", "trigger": "swing", "tag": "PASSIVE // FINISHER",
		"desc": "Wider cleave arc and icy wave on finishers.", "color": Color(0.7, 0.93, 1.0)},
	{"id": "rime_mantle", "boss": "lord_of_snow", "num": 4, "name": "RIME-PLATE MANTLE", "trigger": "player_hit", "tag": "WHEN STRUCK",
		"desc": "Melee attackers get coated in frost and 40% slow.", "color": Color(0.65, 0.88, 1.0)},
	{"id": "subzero_heartstone", "boss": "lord_of_snow", "num": 5, "name": "SUB-ZERO HEARTSTONE", "trigger": "melee_hit", "tag": "ON HIT // ON KILL",
		"desc": "+20% damage vs Chilled/Frozen; frozen foes drop +1 Chip.", "color": Color(0.5, 0.85, 1.0)},
	# 03 CINDERMAW ENGINE 13
	{"id": "boiler_valve", "boss": "cindermaw", "num": 1, "name": "FURNACE BOILER VALVE", "trigger": "sprint", "tag": "SPRINTING",
		"desc": "Shift-sprint leaves superheated embers inflicting Fire DoT.", "color": Color(1.0, 0.5, 0.12)},
	{"id": "claw_piston", "boss": "cindermaw", "num": 2, "name": "HYDRAULIC CLAW PISTON", "trigger": "swing", "tag": "EVERY 4TH SWING",
		"desc": "Every 4th swing slams, launches foes, cracks armor.", "color": Color(1.0, 0.4, 0.15)},
	{"id": "optical_lens", "boss": "cindermaw", "num": 3, "name": "CRIMSON OPTICAL LENS", "trigger": "melee_hit", "tag": "FIRST HIT",
		"desc": "First hit on undamaged foes deals 1.5x crit.", "color": Color(1.0, 0.22, 0.2)},
	{"id": "cinder_injector", "boss": "cindermaw", "num": 4, "name": "SMOKESTACK CINDER INJECTOR", "trigger": "dot_tick", "tag": "ON FIRE DOT TICK",
		"desc": "Fire DoT ticks have 25% chance to splash ignite.", "color": Color(1.0, 0.55, 0.1)},
	{"id": "cowcatcher", "boss": "cindermaw", "num": 5, "name": "COWCATCHER RAIL BUMPER", "trigger": "sprint", "tag": "SPRINTING",
		"desc": "Sprint knockback immunity; dash damages small foes.", "color": Color(1.0, 0.62, 0.25)},
	# 04 BLACK KNIGHT
	{"id": "aegis_buckler", "boss": "black_knight", "num": 1, "name": "CORRUPTED AEGIS BUCKLER", "trigger": "roll", "tag": "TIMED DODGE",
		"desc": "Timed dodge triggers Shadow Parry: stagger & +25 Over Charge.", "color": Color(0.62, 0.42, 1.0)},
	{"id": "dread_plume", "boss": "black_knight", "num": 2, "name": "DREAD PLUME CREST", "trigger": "melee_hit", "tag": "ON 1.5X HIT",
		"desc": "1.5x elemental hits release violet wave weakening foes.", "color": Color(0.7, 0.35, 1.0)},
	{"id": "iron_spur", "boss": "black_knight", "num": 3, "name": "CATHEDRAL IRON SPUR", "trigger": "roll", "tag": "AFTER A DODGE",
		"desc": "After dodging, next blade strike deals +60% damage.", "color": Color(0.7, 0.6, 1.0)},
	{"id": "ashen_pommel", "boss": "black_knight", "num": 4, "name": "ASHEN GREATSWORD POMMEL", "trigger": "melee_hit", "tag": "OVER CHARGE > 75%",
		"desc": "Converts 15% max Over Charge into melee damage at >75% stamina.", "color": Color(0.6, 0.55, 0.95)},
	{"id": "oathbound_seal", "boss": "black_knight", "num": 5, "name": "OATHBOUND TOTEM SEAL", "trigger": "lethal", "tag": "ONCE PER RUN",
		"desc": "Survive lethal hit at 1 HP once per run with stagger wave.", "color": Color(0.66, 0.45, 1.0)},
	# 05 UNDEAD DEMON
	{"id": "abyssal_greataxe", "boss": "undead_demon", "num": 1, "name": "ABYSSAL GREATAXE EMBLEM", "trigger": "kill", "tag": "FINISHER KILL",
		"desc": "Finisher kills restore +2 HP and widen next swing.", "color": Color(0.75, 0.45, 1.0)},
	{"id": "canal_idol", "boss": "undead_demon", "num": 2, "name": "SUBTERRANEAN CANAL IDOL", "trigger": "zone", "tag": "IN WATER",
		"desc": "Standing in water boosts Over Charge regen +40%.", "color": Color(0.3, 0.75, 1.0)},
	{"id": "flagstone_shard", "boss": "undead_demon", "num": 3, "name": "SHATTERED FLAGSTONE SHARD", "trigger": "landing", "tag": "JUMP LANDING",
		"desc": "Jump landings trigger stone-tremor AoE stun.", "color": Color(0.45, 0.95, 0.9)},
	{"id": "wing_membrane", "boss": "undead_demon", "num": 4, "name": "DEMONIC WING MEMBRANE", "trigger": "passive", "tag": "PASSIVE // MID-AIR",
		"desc": "Longer Over Charge air-dash and -30% air stamina cost.", "color": Color(0.95, 0.3, 0.3)},
	{"id": "warden_chains", "boss": "undead_demon", "num": 5, "name": "ASYLUM WARDEN'S CHAINS", "trigger": "timer", "tag": "PERIODIC",
		"desc": "Spectral chains pull mid-range foes into melee.", "color": Color(0.35, 0.95, 0.9)},
	# 06 MUTANT ZOMBIE
	{"id": "cryo_spine", "boss": "mutant_zombie", "num": 1, "name": "CRYO-SPIRE SPINE", "trigger": "player_hit", "tag": "WHEN DAMAGED",
		"desc": "Taking damage erupts cyan spikes damaging & knocking back foes.", "color": Color(0.25, 0.95, 0.95)},
	{"id": "crystal_gauntlet", "boss": "mutant_zombie", "num": 2, "name": "CRYSTAL-CLAW GAUNTLET", "trigger": "melee_hit", "tag": "EVERY 5TH HIT",
		"desc": "Every 5th rapid slash triggers teal crystal detonation.", "color": Color(0.2, 0.95, 0.8)},
	{"id": "street_talisman", "boss": "mutant_zombie", "num": 3, "name": "APOCALYPTIC STREET TALISMAN", "trigger": "passive", "tag": "PASSIVE",
		"desc": "+5% move & attack speed per active enemy (max 6).", "color": Color(0.45, 1.0, 0.3)},
	{"id": "skull_visor", "boss": "mutant_zombie", "num": 4, "name": "SKULL-MASK VISOR", "trigger": "melee_hit", "tag": "ON HIT",
		"desc": "Normal blade slashes execute foes below 25% HP.", "color": Color(1.0, 0.35, 0.25)},
	{"id": "rubble_soles", "boss": "mutant_zombie", "num": 5, "name": "RUBBLE-RUNNER SOLES", "trigger": "zone", "tag": "DEBRIS // HAZARDS",
		"desc": "Crossing debris or hazards grants 1.5s sprint burst.", "color": Color(0.3, 0.9, 0.95)},
	# 07 CYBORG PIRATE CAPTAIN
	{"id": "corsair_monocle", "boss": "pirate_captain", "num": 1, "name": "CORSAIR'S OCULAR MONOCLE", "trigger": "passive", "tag": "PASSIVE",
		"desc": "+20% Data Chip value and 2x chip magnet range.", "color": Color(0.3, 0.9, 0.95)},
	{"id": "cutlass_core", "boss": "pirate_captain", "num": 2, "name": "MAGENTA CUTLASS CORE", "trigger": "swing", "tag": "PASSIVE // EVERY SLASH",
		"desc": "+20% slash speed with lingering neon-magenta trail.", "color": Color(1.0, 0.3, 0.85)},
	{"id": "scrap_trigger", "boss": "pirate_captain", "num": 3, "name": "MULTI-BARREL SCRAP TRIGGER", "trigger": "stim", "tag": "ON STIM-PACK",
		"desc": "Using HP Stim-Pack fires 5 scrap-plasma projectiles.", "color": Color(0.85, 0.5, 1.0)},
	{"id": "peg_leg_spring", "boss": "pirate_captain", "num": 4, "name": "MECHANICAL PEG-LEG SPRING", "trigger": "passive", "tag": "PASSIVE",
		"desc": "+25% jump height and immunity to deep-water drag.", "color": Color(0.8, 0.85, 0.95)},
	{"id": "bounty_compass", "boss": "pirate_captain", "num": 5, "name": "TRICORN BOUNTY COMPASS", "trigger": "car_clear", "tag": "ON CAR CLEAR",
		"desc": "Reveals hidden caches and +5 bonus Data Chips per car.", "color": Color(1.0, 0.8, 0.35)},
	# 08 YETI
	{"id": "wind_totem", "boss": "yeti", "num": 1, "name": "GLACIAL WIND TOTEM", "trigger": "landing", "tag": "PASSIVE // LANDING",
		"desc": "Negates ice slip, car wobble, wind; jump lands launch snow.", "color": Color(0.7, 0.92, 1.0)},
	{"id": "frost_fang", "boss": "yeti", "num": 2, "name": "HOWLING FROST FANG", "trigger": "kill", "tag": "ON KILL // 5S",
		"desc": "When an enemy dies, a howl stuns all foes for 2s (once per 5s).", "color": Color(0.6, 0.88, 1.0)},
	{"id": "knuckle_duster", "boss": "yeti", "num": 3, "name": "AVALANCHE KNUCKLE-DUSTER", "trigger": "melee_hit", "tag": "ON HIT",
		"desc": "+50% knockback; wall impacts deal bonus damage.", "color": Color(0.75, 0.9, 1.0)},
	{"id": "survival_pelt", "boss": "yeti", "num": 4, "name": "TORN-HULL SURVIVAL PELT", "trigger": "passive", "tag": "PASSIVE",
		"desc": "Reduces environmental hazard damage by 50%.", "color": Color(0.85, 0.7, 0.5)},
	{"id": "permafrost_molar", "boss": "yeti", "num": 5, "name": "YETI'S PERMAFROST MOLAR", "trigger": "heal", "tag": "ON HEAL",
		"desc": "Healing grants a temporary 15 HP frost barrier for 8s.", "color": Color(0.8, 0.95, 1.0)},
	# 09 BARK SENTINEL (text-only set: no sheet art, icons drawn for the proof of concept)
	{"id": "root_seed", "boss": "bark_sentinel", "num": 1, "name": "ROOT-CONDUIT SEED", "trigger": "car_entry", "tag": "ON CAR ENTRY",
		"desc": "Entering a car roots nearest foe in cyber-vines with Poison DoT.", "color": Color(0.45, 1.0, 0.2)},
	{"id": "bark_plate", "boss": "bark_sentinel", "num": 2, "name": "HEARTWOOD BARK PLATE", "trigger": "still", "tag": "PASSIVE // STANDING STILL",
		"desc": "+25 Max HP; standing still 2s regenerates 1 HP/s up to 50%.", "color": Color(0.85, 0.65, 0.35)},
	{"id": "spore_sac", "boss": "bark_sentinel", "num": 3, "name": "BIOLUMINESCENT SPORE SAC", "trigger": "kill", "tag": "ON KILL",
		"desc": "Defeated foes burst into a Poison cloud that damages and slows.", "color": Color(0.4, 1.0, 0.15)},
	{"id": "canopy_prism", "boss": "bark_sentinel", "num": 4, "name": "GEODESIC CANOPY PRISM", "trigger": "melee_hit", "tag": "ON 1.5X HIT",
		"desc": "Elemental advantage hits amplified from 1.5x to 1.85x.", "color": Color(0.5, 1.0, 0.7)},
	{"id": "vine_whip", "boss": "bark_sentinel", "num": 5, "name": "OVERGROWN VINE WHIP", "trigger": "timer", "tag": "EVERY 3S",
		"desc": "Every 3s in combat a vine lashes, pulls and poisons a foe.", "color": Color(0.35, 0.95, 0.25)},
	# 10 TECHNO-ANGLER (Fishing Car; behaviour in techno_angler_totems.gd, icons drawn for this set)
	{"id": "taut_monofilament", "boss": "techno_angler", "num": 1, "name": "TAUT MONOFILAMENT", "trigger": "passive", "tag": "ON HIT",
		"desc": "Melee hits tug smaller foes toward you; heavy strikes stagger.", "color": Color(0.55, 0.95, 1.0)},
	{"id": "bulb_capacitor", "boss": "techno_angler", "num": 2, "name": "BULB CAPACITOR", "trigger": "passive", "tag": "LATE DODGE",
		"desc": "Rolling through a hit at the last moment overcharges your next strike with shock.", "color": Color(0.3, 0.95, 1.0)},
	{"id": "deep_hangar_lantern", "boss": "techno_angler", "num": 3, "name": "DEEP-HANGAR LANTERN", "trigger": "passive", "tag": "PASSIVE",
		"desc": "A warm light surrounds you; foes inside it are slowed.", "color": Color(1.0, 0.68, 0.32)},
	{"id": "saltwater_conduit", "boss": "techno_angler", "num": 4, "name": "SALTWATER CONDUIT", "trigger": "passive", "tag": "WATER HITS",
		"desc": "Water-element hits leave a brief electrified puddle that shocks foes.", "color": Color(0.25, 0.8, 1.0)},
	{"id": "hooked_pride", "boss": "techno_angler", "num": 5, "name": "HOOKED PRIDE", "trigger": "passive", "tag": "FIRST STRIKE",
		"desc": "First strike on a full-health foe: a short speed and crit burst. 20s cooldown.", "color": Color(1.0, 0.8, 0.3)},
	# 11 WILDGRASS (Wildgrass Car: one creature caught with the Master Star; behaviour in wildgrass_creature_totems.gd)
	{"id": "creature_cindrake", "boss": "wildgrass", "num": 1, "name": "CINDRAKE", "trigger": "passive", "tag": "SUMMON // ONCE PER CAR",
		"desc": "Joins you as you enter a car. KILN BURST: a fire nova scorches and shoves every foe around you.", "color": Color(1.0, 0.5, 0.15)},
	{"id": "creature_tidewyrm", "boss": "wildgrass", "num": 2, "name": "TIDEWYRM", "trigger": "passive", "tag": "SUMMON // ONCE PER CAR",
		"desc": "Joins you as you enter a car. TIDE MEND: when your health runs low it heals you and washes foes back.", "color": Color(0.35, 0.8, 1.0)},
	{"id": "creature_cragback", "boss": "wildgrass", "num": 3, "name": "CRAGBACK", "trigger": "passive", "tag": "SUMMON // ONCE PER CAR",
		"desc": "Joins you as you enter a car. STONE GUARD: it rolls in front of the first hit and blocks it.", "color": Color(0.2, 0.62, 0.24)},
	{"id": "creature_rimewing", "boss": "wildgrass", "num": 4, "name": "RIMEWING", "trigger": "passive", "tag": "SUMMON // ONCE PER CAR",
		"desc": "Joins you as you enter a car. WHITEOUT: a freezing gust stuns and slows the foes around you.", "color": Color(0.6, 0.92, 1.0)},
	{"id": "creature_gloopcap", "boss": "wildgrass", "num": 5, "name": "GLOOPCAP", "trigger": "passive", "tag": "SUMMON // ONCE PER CAR",
		"desc": "Joins you as you enter a car. SPORE VEIL: a poison cloud eats at foes and slows them.", "color": Color(0.45, 1.0, 0.15)},
	# 12 WILDGRASS II (the other five creatures of the Wildgrass Car; same rules, behaviour in wildgrass_creature_totems.gd)
	{"id": "creature_sootfist", "boss": "wildgrass_2", "num": 1, "name": "SOOTFIST", "trigger": "passive", "tag": "SUMMON // ONCE PER CAR",
		"desc": "Joins you as you enter a car. CINDER COMBO: three burning punches on the nearest foe, the last one sends it flying.", "color": Color(1.0, 0.5, 0.15)},
	{"id": "creature_jelliback", "boss": "wildgrass_2", "num": 2, "name": "JELLIBACK", "trigger": "passive", "tag": "SUMMON // ONCE PER CAR",
		"desc": "Joins you as you enter a car. BUBBLE TONIC: refills your Over Charge the moment it runs low, twice.", "color": Color(1.0, 0.62, 0.84)},
	{"id": "creature_nibbloaf", "boss": "wildgrass_2", "num": 3, "name": "NIBBLOAF", "trigger": "passive", "tag": "SUMMON // ONCE PER CAR",
		"desc": "Joins you as you enter a car. SNACK SHARE: tosses you an HP Stim-Pack as soon as you have room for one.", "color": Color(0.2, 0.62, 0.24)},
	{"id": "creature_chillump", "boss": "wildgrass_2", "num": 4, "name": "CHILLUMP", "trigger": "passive", "tag": "SUMMON // ONCE PER CAR",
		"desc": "Joins you as you enter a car. COLD SNAP: locks the nearest foe in a cage of ice for a long stun.", "color": Color(0.6, 0.92, 1.0)},
	{"id": "creature_wispaw", "boss": "wildgrass_2", "num": 5, "name": "WISPAW", "trigger": "passive", "tag": "SUMMON // ONCE PER CAR",
		"desc": "Joins you as you enter a car. WISP CHASE: sets burning wisps on up to three foes; they hop on when one falls.", "color": Color(0.45, 1.0, 0.15)},
]

## Totems that only one car hands out as its reward (the Woods Car hunt). They are not part of ids() / all_ids(),
## so shops, chests and the car-clear roll never offer them; each takes a normal Totem Bar slot.
const REWARD_RELICS: Array[Dictionary] = [
	{"id": "hunting_totem", "num": 17, "name": "HUNTING TOTEM", "trigger": "passive", "tag": "ON DAMAGE TAKEN",
		"desc": "Whenever you take damage you regain 40 Over Charge at once.", "color": Color(0.93, 0.8, 0.55)},
]

static var _tex_cache: Dictionary = {}
static var _by_id: Dictionary = {}

static func count() -> int:
	return RELICS.size()

static func ids() -> Array[String]:
	var out: Array[String] = []
	for r in RELICS:
		out.append(str(r["id"]))
	return out

## The totem's data dictionary ({} for an unknown id). Covers the 16 totems and the 45 boss totems.
static func get_def(id: String) -> Dictionary:
	if _by_id.is_empty():
		for r in RELICS:
			_by_id[str(r["id"])] = r
		for r in BOSS_RELICS:
			_by_id[str(r["id"])] = r
		for r in REWARD_RELICS:
			_by_id[str(r["id"])] = r
	var d: Dictionary = _by_id.get(id, {})
	return d

static func exists(id: String) -> bool:
	return not get_def(id).is_empty()

static func icon_path(id: String) -> String:
	var d := get_def(id)
	if d.is_empty():
		return ""
	if d.has("boss"):
		return "%sboss_%d_%d_%s.png" % [ICON_DIR, int(boss_def(str(d["boss"]))["num"]), int(d["num"]), id]
	return "%srelic_%02d_%s.png" % [ICON_DIR, int(d["num"]), id]

## Icon texture cut from the concept sheet (loads the raw .png too, before the editor has imported it).
static func icon(id: String) -> Texture2D:
	if not _tex_cache.has(id):
		_tex_cache[id] = CharacterRoster.load_texture(icon_path(id))
	return _tex_cache[id] as Texture2D

static func color_of(id: String) -> Color:
	var d := get_def(id)
	if d.is_empty():
		return CYAN
	var c: Color = d["color"]
	return c

# ---------------------------------------------------------------- boss set helpers

static func is_boss(id: String) -> bool:
	return get_def(id).has("boss")

static func boss_ids_all() -> Array[String]:
	var out: Array[String] = []
	for r in BOSS_RELICS:
		out.append(str(r["id"]))
	return out

## The 16 totems followed by the 45 boss totems.
static func all_ids() -> Array[String]:
	var out := ids()
	out.append_array(boss_ids_all())
	return out

static func boss_def(boss_id: String) -> Dictionary:
	for b in BOSSES:
		if str(b["id"]) == boss_id:
			return b
	return {}

## The five totem ids of one boss, in sheet order.
static func boss_set(boss_id: String) -> Array[String]:
	var out: Array[String] = []
	for r in BOSS_RELICS:
		if str(r["boss"]) == boss_id:
			out.append(str(r["id"]))
	return out

## Fixed place of a boss totem in the boss rack: (boss number - 1) * 5 + (totem number - 1). -1 for other totems.
static func boss_slot_index(id: String) -> int:
	var d := get_def(id)
	if not d.has("boss"):
		return -1
	return (int(boss_def(str(d["boss"]))["num"]) - 1) * 5 + int(d["num"]) - 1

static func emblem_path(boss_id: String) -> String:
	var b := boss_def(boss_id)
	return "" if b.is_empty() else "%sboss_%d_emblem.png" % [ICON_DIR, int(b["num"])]

static func emblem(boss_id: String) -> Texture2D:
	var key := "emblem:" + boss_id
	if not _tex_cache.has(key):
		_tex_cache[key] = CharacterRoster.load_texture(emblem_path(boss_id))
	return _tex_cache[key] as Texture2D
