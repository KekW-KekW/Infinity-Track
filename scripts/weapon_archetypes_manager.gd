extends Node
## weapon_archetypes_manager: Distinct Purpose, Range, Knockback & Fighting Style system.
##
## Binds every weapon on the two concept sheets (sheet 1 = melee #1-20, sheet 2 = thrown / ranged / ordnance #1-25, plus the
## Sniper variant) to its own purpose, effective range, fighting style, hitbox shape and enemy knockback tier (Low / Medium / Big).
## It is a self-contained node: nothing in the live game references it yet. The preview range
## (scenes/tools/weapon_archetypes_preview.tscn) adds one as a child and routes Space Nomad's attacks through it.
##
## It builds on the systems the cars already use and changes none of them:
##   - damage goes through Elements.blade_hit(), so the 1.5x element triangle, Chill / Freeze / Shatter and Poison (neon green)
##     behave exactly as with the Laser Light Blade; Earth stays dark green, colours come from Elements;
##   - kills go through each enemy's own take_hit(), so Data Chips drops, the HUD counter and EXIT progression are untouched;
##   - swings and shots drain Over Charge through PlayerOvercharge.drain(); hit markers use BladeSfx (SFX volume bus);
##   - knockback moves an enemy through EnemyBody.apply_push() -> its own _body_push() / _clamp_field(), after sweeping for walls
##     and for other enemies, so nobody clips through a wall, leaves the room or stacks inside another enemy.
##
## Use (what the preview does, and what a car would do once this is wired in):
##   var t := mgr.begin_attack(id, player, facing)         # stamina, lunge, guard window; returns timing
##   ... after t["windup"] seconds ...
##   mgr.resolve_melee(id, car, player, origin, facing)     # melee weapons
##   mgr.fire(id, car, player, origin, facing)              # thrown / ranged / ordnance
## Signals report every hit and every knockback, so HUD / SFX code never has to poll.

signal weapon_hit(weapon_id: String, target: Node3D, damage: float, info: Dictionary)
signal knockback_applied(enemy: Node3D, tier: String, distance: float)
signal knockback_blocked(enemy: Node3D, by: String, position: Vector3)

const BladeSfx := preload("res://scripts/blade_sfx.gd")
const BladeWall := preload("res://scripts/blade_wall.gd")
const EnemyBody := preload("res://scripts/enemy_body.gd")
const PlayerOvercharge := preload("res://scripts/player_overcharge.gd")
const Projectile := preload("res://scripts/weapon_archetype_projectile.gd")
const Models := preload("res://scripts/weapon_archetype_models.gd")
const ItemRarity := preload("res://scripts/item_rarity.gd")
const WeightKnockback := preload("res://scripts/weight_knockback_system.gd")

const TIER_LOW := "low"
const TIER_MEDIUM := "medium"
const TIER_BIG := "big"

const CYAN := Color(0.15, 0.85, 1.0)
const MAGENTA := Color(1.0, 0.22, 0.9)
const ORANGE := Color(1.0, 0.5, 0.08)
const GREEN := Color(0.25, 1.0, 0.3)
const VIOLET := Color(0.62, 0.38, 1.0)
const ICE := Color(0.65, 0.92, 1.0)

@export_group("Knockback Tiers")
## Metres an average-sized enemy slides on a Low Knockback hit (guns, bows, knives, light blades, chainsaw ticks).
@export var knockback_tier_low: float = 0.55
## Metres for a Medium Knockback hit (longswords, polearms, mid-weight thrown / blunt weapons, shotgun up close).
@export var knockback_tier_medium: float = 1.9
## Metres for a Big Knockback hit (greatswords, sledgehammer, sniper, heavy explosive ordnance).
@export var knockback_tier_big: float = 4.4
## Seconds a knockback slide lasts (ease-out). Shorter = snappier shove.
@export var knockback_slide_time: float = 0.32
## Fastest a knocked-back enemy may travel (m/s).
@export var knockback_max_speed: float = 26.0
## Gap kept between a knocked-back enemy and a wall (m).
@export var knockback_wall_margin: float = 0.12
## 0 = every enemy slides the same distance; 1 = big bodies resist in full proportion to their size.
@export_range(0.0, 1.0, 0.05) var knockback_mass_resistance: float = 0.5
## Share of the leftover shove passed on to an enemy that a knocked-back enemy slams into (domino).
@export_range(0.0, 1.0, 0.05) var knockback_transfer_fraction: float = 0.55
## Knockback multiplier for bosses and other pinned bodies (0 = they never move).
@export_range(0.0, 1.0, 0.05) var knockback_boss_factor: float = 0.0
## Master switch for all knockback.
@export var knockback_enabled: bool = true

@export_group("Weapon Tuning")
## Multiplies every melee reach / hitbox length, lane width and shock radius (Dec 22: 1.15 = every melee hitbox +15%).
@export var weapon_reach_multiplier: float = 1.15
## Dec 22: multiplies the hit radius of arrows, thrown weapons and bullets (+15%).
@export var projectile_hit_radius_multiplier: float = 1.15
## Multiplies attack speed (wind-up and cooldown are divided by it).
@export var weapon_speed_multiplier: float = 1.0
## Multiplies every projectile's flight speed.
@export var projectile_speed_multiplier: float = 1.0
## Dec 26: flight speed of every THROWN weapon (throwing knife, dart, shuriken, kunai, tomahawk, chakram, pilum, javelin, throwing club,
## bolas, grenades / explosives / caltrops). Same distance and arc, flown this many times faster. Throw cooldown is not tied to it.
@export var thrown_speed_scale: float = 2.0
## Base fuse of timed grenades in seconds (each grenade scales it: flashbang shorter, dynamite longer).
@export var grenade_fuse_time: float = 1.6
## Neon light strips / energy accents on the weapon models and their trails.
@export var enable_weapon_light_strips: bool = true
## Brightness of the neon strips.
@export var light_strip_energy: float = 3.2
## Multiplies every weapon's damage (1 = the Laser Light Blade's 1.0 base hit).
@export var weapon_damage_multiplier: float = 1.0
## Multiplies every weapon's Over Charge cost.
@export var weapon_stamina_multiplier: float = 1.0
## Dec 21: class Weapon Specialization "+1": Over Charge points cut from every attack of the weapon (normal, finisher and charged
## costs alike), never below stamina_cost_floor. Set per weapon by weapon_archetype_combat.gd; 0 = no cut.
@export var stamina_reduction: float = 0.0
@export var stamina_cost_floor: float = 0.25
## Cooldown multiplier while Over Charge is exhausted (heavy swings drag when the suit is empty).
@export var exhausted_cooldown_penalty: float = 1.5
## Multiplies every explosion / zone radius.
@export var explosion_radius_multiplier: float = 1.0
## Distance (m) inside which a shotgun blast counts as "close" and uses Medium Knockback.
@export var shotgun_close_range: float = 4.5
## Thrown / fired weapons bend toward a target this many degrees off the aim line (0 = no assist).
@export var ranged_aim_assist_degrees: float = 9.0

@export_group("Feedback")
## Swing trails take the equipped element's colour (as the Laser Light Blade does); off = the weapon's own neon colour.
@export var trail_uses_element_color: bool = true
## Light strips on the model take the equipped element's colour; off = the colours on the concept sheets.
@export var tint_strips_with_element: bool = false
## Play the hit marker sound (BladeSfx, SFX bus) when a weapon connects.
@export var auto_hit_marker_sfx: bool = true
## Show swing arcs, thrust streaks and shock rings.
@export var show_swing_trails: bool = true

@export_group("Rarity")
## Every weapon comes in the game's five rarities (item_rarity.gd: 0 Common, 1 Uncommon, 2 Rare, 3 Epic, 4 Legendary).
## Each list holds one value per rarity, Common first.
## Base damage x this. (Rolled item buffs such as BLADE DAMAGE stack on top, as they do for the game's blades.)
@export var rarity_damage_scale: PackedFloat32Array = PackedFloat32Array([0.75, 0.88, 1.0, 1.15, 1.3])
## Attack speed x this (cooldown and wind-up are divided by it).
@export var rarity_speed_scale: PackedFloat32Array = PackedFloat32Array([1.0, 1.0, 1.04, 1.08, 1.12])
## Knockback distance x this (the weapon keeps its Low / Medium / Big tier).
@export var rarity_knockback_scale: PackedFloat32Array = PackedFloat32Array([1.0, 1.0, 1.0, 1.06, 1.12])
## Light-strip brightness x this.
@export var rarity_strip_energy_scale: PackedFloat32Array = PackedFloat32Array([0.45, 0.9, 1.15, 1.4, 1.75])
## Fresnel rim glow in the rarity colour on the weapon's metal (0 = none).
@export var rarity_rim_glow: PackedFloat32Array = PackedFloat32Array([0.0, 0.3, 0.55, 0.85, 1.05])
## Rarity at which a light sweep starts running down the weapon, and at which glowing motes drift off it.
@export_range(0, 5) var rarity_shimmer_from: int = 3
@export_range(0, 5) var rarity_motes_from: int = 3
## Legendary weapons cast a soft gold light and sparkle.
@export var legendary_aura: bool = true
## The second light strip takes the rarity colour from this rarity up (the first strip keeps the weapon's own colour).
@export_range(0, 5) var rarity_colors_second_strip_from: int = 1
## Use the world-pickup outline colours (grey / green / red / purple / gold, the HealthHUD exports) instead of the
## inventory pop-up colours (grey / green / blue / purple / gold).
@export var rarity_uses_pickup_outline_colors: bool = true
## Rarity used by damage_of / cooldown_of / knockback_distance / build_model when none is given.
@export_range(0, 4) var active_rarity: int = 0

@export_group("Elements")
## Every weapon also comes in each element (the game's 1.5x triangle in elements.gd decides the damage; this only sets the
## look and the name). The element's colour takes over the first light strip and the swing / projectile trails.
@export var weapon_elements: PackedStringArray = PackedStringArray(["Fire", "Water", "Earth", "Frozen", "Poison"])
## Name prefix per element, after the shop blades (Ember / Tidal / Terra / Rime Blade): "Ember Katana".
@export var element_name_prefix: Dictionary = {"Fire": "Ember", "Water": "Tidal", "Earth": "Terra", "Frozen": "Rime", "Poison": "Venom"}
## Element used by build_model / item_name when none is given ("" = the weapon's own concept-sheet colours).
@export var active_element: String = ""

var _defs: Dictionary = {}
var _order: Array[String] = []
var _kb: Dictionary = {}     # enemy instance id -> {node, dir, remaining, exclude}
var _holds: Dictionary = {}  # enemy instance id -> {node, factor, until, last}
var _combo: Dictionary = {}  # weapon id -> int (swing counter)
var _momentum: Dictionary = {} # weapon id -> {stacks, until}
var _marker_frame: int = -1
var guard_until_msec: int = 0
## Optional handler for weapon specials (weapon_specials / weapon_archetype_combat): on_projectile_hit(id, target, thrower)
## returning true means it handled the hit itself (the harpoon).
var special_handler: Object
## Curve side of the next boomerang thrown (-1 left, +1 right); weapon_archetype_combat sets it before fire().
var next_curve_side: float = -1.0
## One-shot projectile overrides (bow draw: range/speed/gravity/no_loft), used by the next fire() then cleared.
var next_projectile_overrides: Dictionary = {}
## One-shot shotgun controls for the next fire(): ring spread (centre pellet + the rest on a circle of this many degrees,
## -1 = random spread) and a single slug instead of pellets (damage_scale x one pellet).
var next_pellet_ring_deg: float = -1.0
## Damage x for a headshot (only weapons with "headshots": true, i.e. the sniper rifle). Set from WeaponSpecials.
var headshot_multiplier: float = 3.0
## One-shot grenade launcher payload for the next fire(): the explosive item it is loaded with. The round flies like
## a launcher shell but carries that grenade's effect, damage and radius.
var next_launcher_payload: Dictionary = {}
const PAYLOAD_KEYS := ["effect", "damage", "radius", "stun", "zone_time", "zone_tick", "zone_hold", "tier_scale", "snare", "snare_factor", "mini_radius", "count"]
var next_slug_damage_scale: float = -1.0
## Enemy Weight Registry & Weight-Based Knockback (scripts/weight_knockback_system.gd): weights decide the shove when both
## the weapon and the enemy have one; otherwise the tier knockback above is used.
var weight_system: Node

## Extra weapon weight for the knockback of the hit being resolved (combo finisher), set inside resolve_melee.
var _kb_weight_bonus: float = 0.0

func _init() -> void:
	process_priority = 900 # after every enemy has moved, before the EnemyBody solver (1000) separates overlaps
	_build_table()
	weight_system = WeightKnockback.new()
	weight_system.name = "WeightKnockbackSystem"
	add_child(weight_system)

# ---------------------------------------------------------------- weapon table

func _add(id: String, sheet: int, number: int, wname: String, wclass: String, range_label: String, tier: String,
		purpose: String, style: String, neon: Array, props: Dictionary) -> void:
	var d := {
		"id": id, "sheet": sheet, "number": number, "name": wname, "weapon_class": wclass, "range_label": range_label,
		"tier": tier, "purpose": purpose, "style": style, "neon": neon,
		"category": "melee" if sheet == 1 else "ranged", "tier_scale": 1.0, "stamina": 4.0, "damage": 1.0,
		"cooldown": 0.45, "windup": 0.14, "max_targets": 0,
	}
	d.merge(props, true)
	_defs[id] = d
	_order.append(id)

## Dec 16 attack speeds (base cooldown at Common; rarity_speed_scale still speeds higher rarities up):
##   Tier 1 0.65 s (was 0.45): (Laser Light Blade = the dagger + its elemental blades, blade_attack_cooldown in the cars), cleaver, tonfa, nunchaku, claws.  Tier 2 0.8 s: katana, rapier,
##   scimitar, machete, club.  Tier 3 1.15 s: scythe, trident, glaive, morning star, whip (quick lash).
##   Every tier 3, 4 and 5 weapon is two-handed (user, Dec 16; tier 5 = the specials: chainsaw, whip, kusarigama, harpoon,
##   boomerang, bow, pistol, machine gun, shotgun, grenade launcher, sniper rifle, each with its own speed).
##   Tier 4 1.8 s: sledgehammer, lance, greatsword, battleaxe. Tier 3 also: zweihander, fire axe.  Wind-ups grow with the tier so slow weapons hit late and feel heavy.
##   Greatsword 1.8 s (tier 4), Zweihander 1.15 s (tier 3; its own weapon since Dec 16). Chainsaw: 0.3 s damage ticks while held.
func _build_table() -> void:
	_defs.clear()
	_order.clear()
	# ---- Sheet 1: melee -------------------------------------------------------------------------------------------
	_add("katana", 1, 1, "Katana", "Longsword", "Medium-short reach", TIER_MEDIUM,
		"Precision duelling blade", "Fast, fluid iaido / combo slashes with crisp crits", [CYAN, ICE],
		{"hitbox": "arc", "reach": 2.3, "half_angle": 60.0, "cooldown": 0.8, "windup": 0.18, "damage": 1.0, "stamina": 4.0,
		"tier_scale": 0.8, "crit_chance": 0.25, "crit_mult": 1.75})
	_add("greatsword", 1, 2, "Greatsword", "Greatsword", "Long melee reach", TIER_BIG,
		"Crowd-launching two-hander", "Slow wind-up, wide sweeping cleaves, heavy stagger and launch", [MAGENTA, VIOLET],
		{"hitbox": "arc", "reach": 3.4, "half_angle": 100.0, "cooldown": 1.8, "windup": 0.6, "damage": 2.6, "stamina": 12.0,
		"stagger": 0.5, "two_handed": true})
	# Dec 16: split from the Greatsword (user's tier list: Zweihander tier 3, Greatsword tier 4). Longer, narrower, quicker.
	_add("zweihander", 1, 21, "Zweihander", "Greatsword", "Extra-long melee reach", TIER_BIG,
		"Long-reach two-hander", "Long straight two-handed thrusts that keep enemies at a blade's length", [CYAN, VIOLET],
		{"hitbox": "thrust", "reach": 3.8, "width": 1.6, "cooldown": 1.15, "windup": 0.36, "damage": 2.0, "stamina": 9.0,
		"tier_scale": 0.85, "stagger": 0.4, "two_handed": true})
	# Dec 16 axes. Fire axe: tier 3 (1.15 s), any element. Battleaxe: tier 4 (1.8 s), Rare+, Bleed or Chill only (weapon_drops.gd).
	_add("fire_axe", 1, 22, "Fire Axe", "Tech axe", "Medium reach", TIER_MEDIUM,
		"Breach and chop", "Powered breaching-axe chops with a pick spike on the back", [ORANGE, CYAN],
		{"hitbox": "arc", "reach": 2.4, "half_angle": 70.0, "cooldown": 1.15, "windup": 0.32, "damage": 1.75, "stamina": 7.0,
		"tier_scale": 1.1, "stagger": 0.4, "two_handed": true})
	_add("battleaxe", 1, 23, "Battleaxe", "Great axe", "Long melee reach", TIER_BIG,
		"Cleaving executioner", "Huge double-bit cleaves that split crowds and leave wounds", [MAGENTA, ICE],
		{"hitbox": "arc", "reach": 3.2, "half_angle": 95.0, "cooldown": 1.8, "windup": 0.6, "damage": 2.9, "stamina": 13.0,
		"stagger": 0.55, "two_handed": true})
	_add("rapier", 1, 3, "Rapier", "Light blade", "Medium-long reach", TIER_LOW,
		"Single-target duelling", "Rapid piercing thrust lunges, pinpoint strikes", [CYAN, ICE],
		{"hitbox": "thrust", "reach": 3.1, "width": 0.7, "cooldown": 0.8, "windup": 0.16, "damage": 0.9, "stamina": 3.5,
		"max_targets": 1, "lunge": 2.6})
	_add("scimitar", 1, 4, "Scimitar", "Curved sword", "Medium reach", TIER_MEDIUM,
		"Flanking / moving strikes", "Aggressive curved slicing slashes, stronger on the move", [MAGENTA, CYAN],
		{"hitbox": "arc", "reach": 2.5, "half_angle": 80.0, "cooldown": 0.8, "windup": 0.18, "damage": 1.1, "stamina": 4.5,
		"moving_bonus": 1.25})
	_add("cleaver", 1, 5, "Cleaver", "Heavy chopper", "Short reach", TIER_MEDIUM,
		"Armor / stagger pressure", "Heavy close-range chopping blows", [CYAN, ORANGE],
		{"hitbox": "arc", "reach": 1.6, "half_angle": 60.0, "cooldown": 0.65, "windup": 0.14, "damage": 1.9, "stamina": 4.0, "finisher_stamina": 5.0, "charged_stamina": 10.0,
		"tier_scale": 1.1, "stagger": 0.35})
	_add("machete", 1, 6, "Machete", "Utility blade", "Short-medium reach", TIER_MEDIUM,
		"Steady crowd / brush clearing", "Balanced, durable hacking swings", [ORANGE, Color(1.0, 0.75, 0.3)],
		{"hitbox": "arc", "reach": 2.0, "half_angle": 75.0, "cooldown": 0.8, "windup": 0.18, "damage": 1.15, "stamina": 4.0,
		"tier_scale": 0.9})
	_add("scythe", 1, 7, "Scythe", "Polearm / reaper", "Long sweeping arc", TIER_MEDIUM,
		"Multi-target lane control", "Wide hooking, reaping sweeps across a broad lane", [MAGENTA, VIOLET],
		{"hitbox": "arc", "reach": 3.3, "half_angle": 110.0, "cooldown": 1.15, "windup": 0.34, "damage": 1.5, "stamina": 8.0,
		"two_handed": true})
	_add("trident", 1, 8, "Trident", "Polearm", "Long thrust reach", TIER_MEDIUM,
		"Pinning / disrupting", "Mid-range piercing stabs that pin the target", [CYAN, ORANGE],
		{"hitbox": "thrust", "reach": 3.5, "width": 1.0, "cooldown": 1.15, "windup": 0.30, "damage": 1.4, "stamina": 6.0,
		"max_targets": 2, "pin": 0.6, "two_handed": true})
	_add("glaive", 1, 9, "Glaive", "Polearm", "Long polearm reach", TIER_MEDIUM,
		"Thrust-and-slash hybrid", "Alternates extended spear thrusts with wide halberd arcs", [CYAN, MAGENTA],
		{"hitbox": "glaive", "reach": 3.6, "width": 0.8, "arc_reach": 3.2, "half_angle": 85.0, "cooldown": 1.15, "windup": 0.30,
		"damage": 1.45, "stamina": 6.5, "two_handed": true})
	_add("lance", 1, 10, "Lance", "Polearm", "Extra-long thrust reach", TIER_MEDIUM,
		"Punishes linear lanes", "High-momentum charging forward-lunge strikes", [CYAN, ICE],
		{"hitbox": "thrust", "reach": 4.4, "width": 0.9, "cooldown": 1.8, "windup": 0.55, "damage": 1.9, "stamina": 9.0,
		"tier_scale": 1.25, "lunge": 6.5, "two_handed": true})
	_add("morning_star", 1, 11, "Morning Star", "Spiked mace", "Short-medium reach", TIER_MEDIUM,
		"Stagger / armor disruption", "Heavy spiked blunt strikes", [CYAN, ICE],
		{"hitbox": "arc", "reach": 2.1, "half_angle": 65.0, "cooldown": 1.15, "windup": 0.36, "damage": 1.8, "stamina": 7.0,
		"tier_scale": 1.15, "stagger": 0.45, "two_handed": true})
	_add("club", 1, 12, "Club / Bat", "Blunt", "Short reach", TIER_MEDIUM,
		"Raw kinetic knock-back", "Bludgeoning swings that knock back and stagger", [CYAN, ORANGE],
		{"hitbox": "arc", "reach": 1.8, "half_angle": 70.0, "cooldown": 0.8, "windup": 0.22, "damage": 1.3, "stamina": 5.0,
		"tier_scale": 1.2, "stagger": 0.3, "knockback_mult": 1.25})
	_add("sledgehammer", 1, 13, "Sledgehammer", "Heavy crusher", "Medium-short reach", TIER_BIG,
		"Area shock and launch", "Two-handed overhead crushes with an AoE shockwave", [MAGENTA, CYAN],
		{"hitbox": "overhead", "reach": 1.9, "core_radius": 1.1, "shock_radius": 2.6, "shock_damage": 1.2, "cooldown": 1.8,
		"windup": 0.62, "damage": 2.8, "stamina": 13.0, "stagger": 0.6, "two_handed": true})
	_add("tonfa", 1, 14, "Tonfa", "Light baton", "Very short reach", TIER_LOW,
		"Close guard and counter", "Rapid baton flurries with a guard / parry window", [MAGENTA, CYAN],
		{"hitbox": "arc", "reach": 1.4, "half_angle": 80.0, "cooldown": 0.65, "windup": 0.1, "damage": 0.5, "stamina": 2.2,
		"hits_per_swing": 2, "guard_window": 0.3, "guard_finisher_only": true})
	_add("nunchaku", 1, 15, "Nunchaku", "Light flail", "Short reach", TIER_LOW,
		"Combo cadence / momentum", "Fast multi-hit flurries that build momentum", [CYAN, MAGENTA],
		{"hitbox": "arc", "reach": 1.7, "half_angle": 90.0, "cooldown": 0.65, "windup": 0.1, "damage": 0.4, "stamina": 1.8,
		"tier_scale": 0.7, "momentum_step": 0.08, "momentum_max": 5})
	_add("kusarigama", 1, 16, "Kusarigama", "Chain-sickle", "Short-to-long hybrid reach", TIER_MEDIUM,
		"Pull in, then slice", "Chain weight entangles and pulls at range, sickle slices up close", [MAGENTA, CYAN],
		{"hitbox": "hybrid", "reach": 1.9, "half_angle": 70.0, "chain_reach": 5.5, "width": 0.8, "cooldown": 0.60, "windup": 0.16,
		"damage": 1.2, "chain_damage": 0.9, "stamina": 6.0, "entangle": 0.8, "two_handed": true})
	_add("whip", 1, 17, "Whip", "Flexible lash", "Long snapping reach", TIER_MEDIUM,
		"Ranged lash / disarm", "Fast lash along a narrow arc, cracking hardest at the tip", [VIOLET, CYAN],
		{"hitbox": "thrust", "reach": 15.0, "width": 0.6, "cooldown": 1.15, "windup": 0.24, "damage": 1.0, "stamina": 4.5,
		"tier_scale": 0.8, "tip_bonus": 1.5, "lash": true, "two_handed": true})
	_add("katar", 1, 18, "Katar (Punch Dagger)", "Knife / fist blade", "Very short reach", TIER_LOW,
		"Close-combat burst", "Rapid knuckle-thrust bursts, every third thrust hits harder", [MAGENTA, CYAN],
		{"hitbox": "thrust", "reach": 1.35, "width": 0.7, "cooldown": 0.17, "windup": 0.04, "damage": 0.55, "stamina": 2.0,
		"burst_every": 3, "burst_mult": 1.6})
	_add("claws", 1, 19, "Claws / Gauntlet Blades", "Light blades", "Very short reach", TIER_LOW,
		"Shredding up close", "Fast, feral multi-slash combos", [CYAN, MAGENTA],
		{"hitbox": "arc", "reach": 1.4, "half_angle": 85.0, "cooldown": 0.65, "windup": 0.1, "damage": 0.45, "stamina": 2.2,
		"tier_scale": 0.6, "hits_per_swing": 2})
	_add("chainsaw", 1, 20, "Chainsaw", "Motorized shredder", "Short continuous reach", TIER_LOW,
		"Sustained shredding", "Revving teeth deal rapid multi-tick damage while held", [MAGENTA, CYAN],
		{"hitbox": "thrust", "reach": 2.6, "width": 1.0, "cooldown": 0.3, "windup": 0.0, "damage": 0.28, "stamina": 1.5,
		"tier_scale": 0.25, "auto": true, "tick": true, "grind": 0.5, "two_handed": true})
	# ---- Sheet 2: thrown / ranged / ordnance ------------------------------------------------------------------------
	_add("throwing_knife", 2, 1, "Throwing Knife", "Knife", "Mid-long range", TIER_LOW,
		"Quick ranged poke", "Fast spinning blade with a predictable, slightly arcing flight", [CYAN, ICE],
		{"kind": "bolt", "speed": 26.0, "range": 20.0, "gravity": 2.0, "damage": 0.9, "cooldown": 0.38, "stamina": 3.0,
		"spin": "tumble", "spin_speed": 22.0})
	_add("shuriken", 2, 2, "Shuriken", "Light thrown", "Mid-long range", TIER_LOW,
		"Harassing mobile targets", "Rapid star throws with a fast fire cadence", [MAGENTA, VIOLET],
		{"kind": "bolt", "speed": 30.0, "range": 19.0, "gravity": 0.6, "damage": 0.45, "cooldown": 0.16, "stamina": 1.6,
		"tier_scale": 0.6, "spin": "disc", "spin_speed": 30.0})
	_add("kunai", 2, 3, "Kunai", "Knife", "Mid range", TIER_LOW,
		"Clean pierce, keeps targets close", "Pointed utility throw that pierces with low knockback", [CYAN, ICE],
		{"kind": "bolt", "speed": 24.0, "range": 14.0, "gravity": 1.2, "damage": 1.0, "cooldown": 0.42, "stamina": 3.0,
		"tier_scale": 0.5, "pierce": 1, "spin": "point"})
	_add("tomahawk", 2, 4, "Tomahawk / Throwing Axe", "Mid-weight thrown", "Mid range", TIER_MEDIUM,
		"Impact stagger", "Heavy end-over-end spinning hatchet throw", [ORANGE, Color(1.0, 0.75, 0.3)],
		{"kind": "bolt", "speed": 18.0, "range": 13.0, "gravity": 6.0, "damage": 1.7, "cooldown": 0.75, "stamina": 6.0,
		"spin": "tumble", "spin_speed": 15.0, "stagger": 0.4})
	_add("javelin", 2, 5, "Javelin", "Polearm thrown", "Long range", TIER_MEDIUM,
		"Long-distance single-target burst", "High-velocity arching spear throw", [CYAN, ICE],
		{"kind": "bolt", "speed": 34.0, "range": 30.0, "gravity": 5.0, "damage": 2.2, "cooldown": 1.0, "stamina": 7.5,
		"spin": "point"})
	_add("pilum", 2, 6, "Pilum", "Polearm thrown", "Mid-long range", TIER_MEDIUM,
		"Breaks guarded / armored foes", "Heavy shield-piercing spear throw", [MAGENTA, VIOLET],
		{"kind": "bolt", "speed": 27.0, "range": 21.0, "gravity": 6.0, "damage": 2.0, "cooldown": 1.05, "stamina": 8.0,
		"spin": "point", "armor_pierce": 1.5, "pierce": 1})
	_add("boomerang", 2, 7, "Boomerang", "Light curved thrown", "Mid-long curved range", TIER_LOW,
		"Out-and-back double hit", "Horizontally spinning blade that arcs out and returns", [CYAN, ICE],
		{"kind": "boomerang", "speed": 17.0, "range": 15.0, "curve": 4.0, "damage": 0.7, "cooldown": 1.1, "stamina": 4.0,
		"spin": "disc", "spin_speed": 24.0, "pierce": 99, "two_handed": true})
	_add("chakram", 2, 8, "Chakram", "Light ring thrown", "Mid-long range", TIER_LOW,
		"Line-slicing through groups", "Spinning razor ring that slices through enemies on its path", [MAGENTA, VIOLET],
		{"kind": "bolt", "speed": 21.0, "range": 18.0, "gravity": 0.0, "damage": 0.75, "cooldown": 0.6, "stamina": 4.0,
		"spin": "disc", "spin_speed": 34.0, "pierce": 99})
	_add("bolas", 2, 9, "Bolas", "Snare thrown", "Mid range", TIER_LOW,
		"Snare for follow-ups", "Spinning weighted cords that entangle and slow on hit", [GREEN, Color(0.6, 1.0, 0.5)],
		{"kind": "bolt", "speed": 19.0, "range": 13.0, "gravity": 4.0, "damage": 0.3, "cooldown": 0.9, "stamina": 4.0,
		"tier_scale": 0.3, "spin": "disc", "spin_speed": 16.0, "snare": 2.5, "snare_factor": 0.15})
	_add("dart", 2, 10, "Dart (Plumbata)", "Light dart", "Mid-long range", TIER_LOW,
		"Snappy flat poke", "Fast fletched war-dart with a flat trajectory", [CYAN, ICE],
		{"kind": "bolt", "speed": 36.0, "range": 20.0, "gravity": 1.0, "damage": 0.7, "cooldown": 0.3, "stamina": 2.4,
		"spin": "point"})
	_add("harpoon", 2, 11, "Harpoon", "Polearm / tether thrown", "Mid-long range", TIER_MEDIUM,
		"Pierce and reel in", "Barbed spear on a retrieval line that pulls its target", [CYAN, ICE],
		{"kind": "bolt", "speed": 28.0, "range": 19.0, "gravity": 2.5, "damage": 1.5, "cooldown": 1.2, "stamina": 7.0,
		"spin": "point", "pull": true, "tether": true, "two_handed": true})
	_add("frag_grenade", 2, 12, "Frag Grenade", "Heavy explosive", "Mid lobbed range", TIER_BIG,
		"Shrapnel area burst", "Timed canister bursting into a shrapnel AoE", [ORANGE, MAGENTA],
		{"kind": "lob", "range": 12.0, "damage": 3.0, "radius": 4.5, "cooldown": 0.9, "stamina": 8.0, "fuse_scale": 1.0,
		"effect": "explode"})
	_add("flashbang", 2, 13, "Flashbang", "Tactical grenade", "Short-mid lobbed range", TIER_LOW,
		"Stun without scattering", "Blast that briefly stuns and disorients nearby enemies", [ICE, CYAN],
		{"kind": "lob", "range": 9.0, "damage": 0.0, "radius": 5.0, "cooldown": 0.9, "stamina": 6.0, "fuse_scale": 0.75,
		"tier_scale": 0.5, "effect": "flash", "stun": 2.2})
	_add("smoke_grenade", 2, 14, "Smoke Grenade", "Tactical grenade", "Short-mid lobbed range", TIER_LOW,
		"Breaks line of sight / aggro", "Deploys an obscuring smoke cloud", [GREEN, Color(0.6, 1.0, 0.5)],
		{"kind": "lob", "range": 9.0, "damage": 0.0, "radius": 4.5, "cooldown": 0.9, "stamina": 6.0, "fuse_scale": 0.6,
		"tier_scale": 0.0, "effect": "smoke", "zone_time": 6.0, "zone_hold": 0.35})
	_add("incendiary_grenade", 2, 15, "Incendiary Grenade", "Area denial", "Mid lobbed range", TIER_LOW,
		"Burning zone hazard", "High-heat burning zone over the target spot", [ORANGE, MAGENTA],
		{"kind": "lob", "range": 12.0, "damage": 0.5, "radius": 3.2, "cooldown": 0.9, "stamina": 7.0, "fuse_scale": 0.4,
		"tier_scale": 0.2, "effect": "fire", "zone_time": 5.0, "zone_tick": 0.5})
	_add("molotov", 2, 16, "Molotov Cocktail", "Area denial", "Short-mid lobbed range", TIER_LOW,
		"Instant fire patch", "Shatters on impact into a burning patch", [ORANGE, Color(1.0, 0.8, 0.3)],
		{"kind": "lob", "range": 9.0, "damage": 0.4, "radius": 2.6, "cooldown": 0.9, "stamina": 6.0, "impact": true,
		"tier_scale": 0.2, "effect": "fire", "zone_time": 4.0, "zone_tick": 0.5})
	_add("pipe_bomb", 2, 17, "Pipe Bomb", "Heavy explosive", "Short-mid lobbed range", TIER_BIG,
		"Close heavy detonation", "Improvised shrapnel blast after a short fuse", [MAGENTA, CYAN],
		{"kind": "lob", "range": 9.0, "damage": 3.4, "radius": 3.6, "cooldown": 0.9, "stamina": 8.0, "fuse_scale": 0.8,
		"effect": "explode"})
	_add("dynamite", 2, 18, "Dynamite Bundle", "Heavy explosive", "Short-mid range", TIER_BIG,
		"Demolition blast", "High-damage fuse blast that sends enemies flying", [ORANGE, Color(1.0, 0.25, 0.1)],
		{"kind": "lob", "range": 8.0, "damage": 4.5, "radius": 5.5, "cooldown": 0.9, "stamina": 10.0, "fuse_scale": 1.4,
		"tier_scale": 1.25, "effect": "explode"})
	_add("caltrops", 2, 19, "Caltrops", "Area trap", "Close scatter range", TIER_LOW,
		"Slows pursuers", "Four-spiked ground traps that slow and damage on contact", [CYAN, ICE],
		{"kind": "scatter", "range": 3.2, "count": 5, "damage": 0.4, "radius": 0.7, "cooldown": 0.9, "stamina": 5.0,
		"tier_scale": 0.2, "zone_time": 10.0, "snare": 1.5, "snare_factor": 0.45})
	_add("throwing_club", 2, 20, "Throwing Club", "Blunt thrown", "Mid lobbed range", TIER_MEDIUM,
		"Concussive stagger", "Weighted blunt throw with heavy impact", [MAGENTA, CYAN],
		{"kind": "bolt", "speed": 16.0, "range": 12.0, "gravity": 7.0, "damage": 1.5, "cooldown": 0.8, "stamina": 6.0,
		"tier_scale": 1.1, "spin": "tumble", "spin_speed": 13.0, "stagger": 0.5})
	_add("pistol", 2, 21, "Pistol", "Gun", "Medium range", TIER_LOW,
		"Accurate sidearm", "Snappy, accurate shots with crisp handling", [CYAN, ICE],
		{"kind": "bolt", "speed": 90.0, "range": 20.0, "gravity": 0.0, "damage": 0.8, "cooldown": 0.28, "stamina": 1.5,
		"projectile_model": "tracer", "gun": true, "two_handed": true})
	# Six-Shooter: Uncommon to Legendary only, innate base Bleed (WeaponDrops.min_rarity / fixed_element), 25 Bleed per shot
	# (WeaponSpecials.six_shooter_bleed_per_shot), 6 in the cylinder + 48 reserve, round-by-round spin reload.
	_add("six_shooter", 2, 27, "Six-Shooter", "Gun", "Medium range", TIER_MEDIUM,
		"Heavy piercing revolver", "Six cyan energy chambers, one hard-hitting piercing round per pull", [CYAN, ICE],
		{"kind": "bolt", "speed": 100.0, "range": 24.0, "gravity": 0.0, "damage": 1.5, "cooldown": 0.3, "stamina": 2.0,
		"pierce": 1, "projectile_model": "tracer", "gun": true, "two_handed": true})
	_add("bow", 2, 22, "Bow", "Bow", "Long range", TIER_LOW,
		"Precise long shots", "Drawn, arching shots with strong precision and reach", [CYAN, MAGENTA],
		{"kind": "bolt", "speed": 40.0, "range": 32.0, "gravity": 3.0, "damage": 1.6, "cooldown": 0.7, "windup": 0.28,
		"stamina": 4.0, "projectile_model": "arrow", "spin": "point", "two_handed": true, "aimed": true})
	_add("machine_gun", 2, 23, "Machine Gun", "Gun", "Medium-long range", TIER_LOW,
		"Sustained suppression", "Automatic fire with controllable spread", [MAGENTA, VIOLET],
		{"kind": "bolt", "speed": 85.0, "range": 26.0, "gravity": 0.0, "damage": 0.3, "cooldown": 0.075, "windup": 0.0,
		"stamina": 0.6, "tier_scale": 0.35, "spread": 3.0, "projectile_model": "tracer", "gun": true, "auto": true,
		"two_handed": true})
	_add("shotgun", 2, 24, "Shotgun", "Gun", "Close-to-medium range", TIER_MEDIUM,
		"Close-up stopping power", "Wide multi-pellet blast: Medium Knockback up close, Low at range", [CYAN, MAGENTA],
		{"kind": "pellets", "pellets": 8, "speed": 70.0, "range": 11.0, "gravity": 0.0, "damage": 0.4, "cooldown": 0.85,
		"stamina": 5.0, "spread": 11.0, "projectile_model": "pellet", "gun": true, "two_handed": true})
	_add("grenade_launcher", 2, 25, "Grenade Launcher", "Heavy ordnance", "Medium-long arc range", TIER_BIG,
		"Ranged area blast", "Launches explosive rounds that detonate in an AoE", [MAGENTA, VIOLET],
		{"kind": "lob", "range": 24.0, "damage": 3.0, "radius": 3.8, "cooldown": 1.1, "stamina": 7.0, "impact": true,
		"lob_angle": 22.0, "effect": "explode", "projectile_model": "shell", "gun": true, "two_handed": true})
	# Not on the sheets: the note under sheet 2 puts any sniper / heavy precision rifle in the Big tier.
	_add("sniper_rifle", 2, 26, "Sniper Rifle (variant)", "Heavy precision gun", "Extreme range", TIER_BIG,
		"Long-range single impact", "Slow, heavy precision shot that punches through one target", [CYAN, ICE],
		{"kind": "bolt", "speed": 140.0, "range": 60.0, "gravity": 0.0, "damage": 3.5, "cooldown": 1.4, "windup": 0.1,
		"stamina": 8.0, "pierce": 1, "projectile_model": "tracer", "gun": true, "two_handed": true, "variant": true})

# ---------------------------------------------------------------- lookups

## Changes one value of a weapon's table entry at runtime (exports elsewhere use it, e.g. the chainsaw's cutting line).
func set_archetype_value(id: String, key: String, value: Variant) -> void:
	if _defs.has(id):
		(_defs[id] as Dictionary)[key] = value

func has_weapon(id: String) -> bool:
	return _defs.has(id)

## The raw archetype entry (a copy: edit the exports, not this).
func get_archetype(id: String) -> Dictionary:
	return (_defs.get(id, {}) as Dictionary).duplicate()

func all_ids() -> Array[String]:
	return _order.duplicate()

func ids_for_sheet(sheet: int) -> Array[String]:
	var out: Array[String] = []
	for id in _order:
		if int(_defs[id]["sheet"]) == sheet:
			out.append(id)
	return out

func is_melee(id: String) -> bool:
	return str(_def(id).get("category", "")) == "melee"

func is_auto(id: String) -> bool:
	return bool(_def(id).get("auto", false))

func _def(id: String) -> Dictionary:
	return _defs.get(id, {})

func tier_of(id: String) -> String:
	return str(_def(id).get("tier", TIER_LOW))

func tier_label(tier: String) -> String:
	match tier:
		TIER_MEDIUM: return "MEDIUM KNOCKBACK"
		TIER_BIG: return "BIG KNOCKBACK"
	return "LOW KNOCKBACK"

func tier_color(tier: String) -> Color:
	match tier:
		TIER_MEDIUM: return Color(1.0, 0.78, 0.2)
		TIER_BIG: return Color(1.0, 0.3, 0.35)
	return Color(0.35, 0.95, 1.0)

## Metres a tier pushes an average enemy.
func knockback_distance(tier: String) -> float:
	var k := _rscale(rarity_knockback_scale, active_rarity)
	match tier:
		TIER_MEDIUM: return maxf(knockback_tier_medium, 0.0) * k
		TIER_BIG: return maxf(knockback_tier_big, 0.0) * k
	return maxf(knockback_tier_low, 0.0) * k

func reach_of(id: String) -> float:
	var d := _def(id)
	var r := float(d.get("reach", d.get("range", 2.4)))
	return r * weapon_reach_multiplier if is_melee(id) else r

func cooldown_of(id: String) -> float:
	var cd := float(_def(id).get("cooldown", 0.45)) / maxf(weapon_speed_multiplier * _rscale(rarity_speed_scale, active_rarity), 0.05)
	if PlayerOvercharge.exhausted and not is_auto(id):
		cd *= maxf(exhausted_cooldown_penalty, 1.0)
	return cd

func windup_of(id: String) -> float:
	return float(_def(id).get("windup", 0.12)) / maxf(weapon_speed_multiplier * _rscale(rarity_speed_scale, active_rarity), 0.05)

func stamina_of(id: String) -> float:
	return float(_def(id).get("stamina", 4.0)) * weapon_stamina_multiplier

func _cut(cost: float) -> float:
	return cost if stamina_reduction <= 0.0 else maxf(cost - stamina_reduction, minf(cost, stamina_cost_floor))

func damage_of(id: String) -> float:
	return float(_def(id).get("damage", 1.0)) * weapon_damage_multiplier * _rscale(rarity_damage_scale, active_rarity)

## Dec 26: thrown weapons need no crosshair. On throw they pick the closest living enemy in front / in range and steer toward it
## (no enemy in range = a straight throw where the player faces). Boomerang and Caltrops keep their own behaviour.
@export var thrown_auto_track: bool = true
@export var auto_track_ids: PackedStringArray = PackedStringArray(["throwing_knife", "dart", "shuriken", "kunai", "tomahawk", "chakram", "pilum", "javelin",
	"throwing_club", "bolas", "frag_grenade", "flashbang", "smoke_grenade", "incendiary_grenade", "molotov", "pipe_bomb", "dynamite"])
## How fast the flying weapon turns toward its target (radians / second).
@export var homing_turn_rate: float = 7.0
## Targets farther than this (m) are ignored.
@export var homing_range: float = 45.0
## A homing bolt flies at least this fast (m/s), so a short quick-tap throw still reaches the target.
@export var homing_min_speed: float = 24.0

func auto_tracks(id: String) -> bool:
	return thrown_auto_track and auto_track_ids.has(id)

## Flight-speed scale of a thrown weapon (1.0 for everything that is not thrown, e.g. grenade launcher shells).
func thrown_scale_of(id: String) -> float:
	return maxf(thrown_speed_scale, 0.1) if id != "grenade_launcher" else 1.0

func projectile_speed_of(id: String) -> float:
	return float(_def(id).get("speed", 20.0)) * projectile_speed_multiplier

func fuse_of(id: String) -> float:
	return maxf(grenade_fuse_time * float(_def(id).get("fuse_scale", 1.0)), 0.05)

func radius_of(id: String) -> float:
	return float(_def(id).get("radius", 3.0)) * explosion_radius_multiplier

## Neon colour `index` (0 = main strip, 1 = second accent) of a weapon's light strips.
func strip_color(id: String, index: int = 0) -> Color:
	if tint_strips_with_element:
		return _element_color()
	var neon: Array = _def(id).get("neon", [CYAN, MAGENTA])
	return neon[clampi(index, 0, neon.size() - 1)]

func strip_energy(rarity: int = -1) -> float:
	var e := light_strip_energy if enable_weapon_light_strips else 0.0
	return e * _rscale(rarity_strip_energy_scale, rarity) if rarity >= 0 else e

func trail_color(id: String) -> Color:
	return _element_color() if trail_uses_element_color else strip_color(id, 0)

## The Elements autoload, also when this manager is not in the tree (weapon_drops.gd keeps one outside it for its table).
func _elements() -> Node:
	var ml := Engine.get_main_loop() as SceneTree
	return ml.root.get_node_or_null("Elements") if ml != null else null

func _element_color() -> Color:
	var el := _elements()
	if el != null and el.has_method("blade_light_color"):
		return el.call("blade_light_color")
	return CYAN

## The weapon's model: grip at the origin, length along +Y, cutting edge toward -X (the Laser Light Blade's hand convention).
## rarity: 0..4, -2 = active_rarity, -1 = the plain concept-sheet look (no rarity finish; the preview boards use it).
## element: "Fire" | "Water" | "Earth" | "Frozen" | "Poison", "-" = active_element, "" = the weapon's own colours.
func build_model(id: String, rarity: int = -2, element: String = "-") -> Node3D:
	var t := active_rarity if rarity == -2 else rarity
	var el := active_element if element == "-" else element
	if t < 0:
		return Models.build(id, _element_strip(id, el, strip_color(id, 0)), strip_color(id, 1), strip_energy())
	return Models.build(id, _element_strip(id, el, rarity_strip_color(id, 0, t)), rarity_strip_color(id, 1, t), strip_energy(t), rarity_finish(t))

func _element_strip(id: String, el: String, fallback: Color) -> Color:
	if el == "":
		return fallback
	var e := _elements()
	return e.call("element_color", el) if e != null and e.has_method("element_color") else fallback

## "Ember Katana" (element "" = plain "Katana").
func element_name(id: String, el: String = "-") -> String:
	var e := active_element if el == "-" else el
	var base := str(_def(id).get("name", id))
	return base if e == "" else "%s %s" % [str(element_name_prefix.get(e, e)), base]

# ---------------------------------------------------------------- rarity

func rarity_count() -> int:
	return ItemRarity.tier_count()

func rarity_name(t: int) -> String:
	return ItemRarity.name_of(t)

func rarity_color(t: int) -> Color:
	return ItemRarity.outline_color(t) if rarity_uses_pickup_outline_colors else ItemRarity.color_of(t)

## "Legendary Katana".
func item_name(id: String, t: int, el: String = "-") -> String:
	return "%s %s" % [rarity_name(t), element_name(id, el)]

func rarity_damage(t: int) -> float:
	return _rscale(rarity_damage_scale, t)

func rarity_speed(t: int) -> float:
	return _rscale(rarity_speed_scale, t)

## Light-strip colour for a rarity: Common strips are washed out, and from rarity_colors_second_strip_from the second strip
## takes the rarity colour.
func rarity_strip_color(id: String, index: int, t: int) -> Color:
	var c := strip_color(id, index)
	if t <= 0:
		return c.lerp(Color(0.62, 0.66, 0.7), 0.55)
	if index == 1 and t >= rarity_colors_second_strip_from:
		return rarity_color(t)
	return c

## Everything weapon_archetype_models.gd needs to dress a model in a rarity.
func rarity_finish(t: int) -> Dictionary:
	return {"tier": clampi(t, 0, 4), "color": rarity_color(t), "rim": _rscale(rarity_rim_glow, t, 0.0),
		"shimmer": t >= rarity_shimmer_from, "motes": t >= rarity_motes_from, "aura": t >= 4 and legendary_aura}

func _rscale(arr: PackedFloat32Array, t: int, fallback: float = 1.0) -> float:
	if t < 0 or arr.is_empty():
		return fallback
	return arr[clampi(t, 0, arr.size() - 1)]

## Hitbox footprint for overlays / AI: {"shape": "arc"|"lane"|"circle"|"range", ...} in metres, multipliers applied.
func hitbox_of(id: String, swing: int = 0) -> Dictionary:
	var d := _def(id)
	if d.is_empty():
		return {}
	if not is_melee(id):
		return {"shape": "range", "reach": float(d.get("range", 10.0)), "radius": radius_of(id) if d.has("radius") else 0.0,
			"spread": float(d.get("spread", 0.0))}
	var reach := float(d["reach"]) * weapon_reach_multiplier
	match str(d["hitbox"]):
		"thrust":
			return {"shape": "lane", "reach": reach, "width": float(d["width"]) * weapon_reach_multiplier}
		"overhead":
			return {"shape": "circle", "offset": reach, "radius": float(d["shock_radius"]) * weapon_reach_multiplier,
				"core": float(d["core_radius"])}
		"glaive":
			if swing % 2 == 0:
				return {"shape": "lane", "reach": reach, "width": float(d["width"]) * weapon_reach_multiplier}
			return {"shape": "arc", "reach": float(d["arc_reach"]) * weapon_reach_multiplier, "half_angle": float(d["half_angle"])}
		"hybrid":
			return {"shape": "arc", "reach": reach, "half_angle": float(d["half_angle"]),
				"lane_reach": float(d["chain_reach"]) * weapon_reach_multiplier, "width": float(d["width"]) * weapon_reach_multiplier}
	return {"shape": "arc", "reach": reach, "half_angle": float(d.get("half_angle", 70.0))}

func is_guarding() -> bool:
	return Time.get_ticks_msec() < guard_until_msec

func swing_index(id: String) -> int:
	return int(_combo.get(id, 0))

# ---------------------------------------------------------------- attacks

## Starts an attack: drains Over Charge, applies the weapon's lunge and guard window. `clip_drains_baseline` = the swing plays a
## "sword..." clip, which health_hud.gd already charges blade_attack_stamina_cost for (only the difference is drained here).
## Returns {"windup", "cooldown", "anim_speed", "swing"}.
func begin_attack(id: String, player: Node3D, facing: Vector3, clip_drains_baseline: bool = false, finisher: bool = false, lunge_override: float = -1.0, cost_mult: float = 1.0) -> Dictionary:
	var d := _def(id)
	if d.is_empty():
		return {}
	var cost := stamina_of(id)
	if clip_drains_baseline:
		cost = maxf(cost - PlayerOvercharge.blade_attack_stamina_cost, 0.0)
	cost = _cut(cost * cost_mult) # class specialization: a flat cut, after the charged multiplier
	# Optional per-weapon absolute costs: "finisher_stamina" (last combo hit) and "charged_stamina" (hold-attack move).
	if finisher and cost_mult != 1.0 and d.has("charged_stamina"):
		PlayerOvercharge.drain(_cut(float(d["charged_stamina"]) * weapon_stamina_multiplier))
	elif finisher and cost_mult == 1.0 and d.has("finisher_stamina"):
		PlayerOvercharge.drain(_cut(float(d["finisher_stamina"]) * weapon_stamina_multiplier))
	elif finisher:
		PlayerOvercharge.drain_finisher(cost) # combo finisher: +50% Over Charge
	else:
		PlayerOvercharge.drain(cost)
	var swing := int(_combo.get(id, 0))
	_combo[id] = swing + 1
	var lunge := float(d.get("lunge", 0.0)) if lunge_override < 0.0 else lunge_override
	if lunge > 0.0 and player is CharacterBody3D and facing.length_squared() > 0.0001:
		(player as CharacterBody3D).velocity += facing.normalized() * lunge
	if d.has("guard_window") and (finisher or not bool(d.get("guard_finisher_only", false))):
		guard_until_msec = Time.get_ticks_msec() + int(float(d["guard_window"]) * 1000.0)
	var wind := windup_of(id)
	return {"windup": wind, "cooldown": cooldown_of(id), "swing": swing,
		"anim_speed": clampf(0.14 / maxf(wind, 0.05), 0.45, 2.2) * maxf(weapon_speed_multiplier, 0.05)}

## Resolves one melee hit window. `car` is any Node3D in the room (wall checks, FX parent). Returns {"hit_any", "hits", "mode"}.
## `ov` (Dec 20 combo system) overrides the weapon's hitbox for this one hit: any def key ("hitbox", "reach", "half_angle", "width",
## "core_radius", "shock_radius", "shock_damage") plus "skip" (targets already hit this swing), "dmg_mult", "weight_bonus", "no_ring".
func resolve_melee(id: String, car: Node3D, player: Node3D, origin: Vector3, facing: Vector3, swing: int = -1, ov: Dictionary = {}) -> Dictionary:
	var d := _def(id)
	if not ov.is_empty() and not d.is_empty():
		d = d.duplicate()
		d.merge(ov, true)
	var out := {"hit_any": false, "hits": [], "mode": "arc"}
	if d.is_empty() or not is_melee(id) or not is_inside_tree():
		return out
	facing.y = 0.0
	facing = facing.normalized() if facing.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
	if swing < 0:
		swing = maxi(int(_combo.get(id, 1)) - 1, 0)
	var reach := float(d["reach"]) * weapon_reach_multiplier
	var base := damage_of(id)
	var picks: Array = []
	var mode := str(d["hitbox"])
	match mode:
		"thrust":
			picks = _pick_lane(car, player, origin, facing, reach, float(d["width"]))
		"glaive":
			if swing % 2 == 0:
				mode = "thrust"
				picks = _pick_lane(car, player, origin, facing, reach, float(d["width"]))
			else:
				mode = "arc"
				picks = _pick_arc(car, player, origin, facing, float(d["arc_reach"]) * weapon_reach_multiplier, float(d["half_angle"]))
		"hybrid":
			picks = _pick_arc(car, player, origin, facing, reach, float(d["half_angle"]))
			mode = "arc"
			if picks.is_empty():
				mode = "chain"
				picks = _pick_lane(car, player, origin, facing, float(d["chain_reach"]) * weapon_reach_multiplier, float(d["width"]))
				base = float(d["chain_damage"]) * weapon_damage_multiplier
		"overhead":
			var centre := origin + facing * reach
			picks = _pick_circle(car, player, origin, centre, float(d["shock_radius"]) * weapon_reach_multiplier)
		_:
			picks = _pick_arc(car, player, origin, facing, reach, float(d.get("half_angle", 70.0)))
	out["mode"] = mode
	var skip: Array = ov.get("skip", [])
	if not skip.is_empty():
		picks = picks.filter(func(p): return not skip.has(p["target"]))
	var max_targets := int(d.get("max_targets", 0))
	if max_targets > 0 and picks.size() > max_targets:
		picks.resize(max_targets)
	if picks.is_empty():
		_momentum.erase(id)
		return out
	# Shared per-swing modifiers.
	var mult := float(ov.get("dmg_mult", 1.0))
	var info := {"crit": false, "mode": mode, "tier": str(d["tier"])}
	if d.has("crit_chance") and randf() < float(d["crit_chance"]):
		mult *= float(d["crit_mult"])
		info["crit"] = true
	if d.has("moving_bonus") and player is CharacterBody3D:
		var v := (player as CharacterBody3D).velocity
		if Vector2(v.x, v.z).length() > 2.0:
			mult *= float(d["moving_bonus"])
			info["moving"] = true
	if d.has("burst_every") and (swing + 1) % int(d["burst_every"]) == 0:
		mult *= float(d["burst_mult"])
		info["burst"] = true
	if d.has("momentum_step"):
		var m: Dictionary = _momentum.get(id, {"stacks": 0, "until": 0})
		var now := Time.get_ticks_msec()
		var stacks := int(m["stacks"]) if now < int(m["until"]) else 0
		mult *= 1.0 + float(d["momentum_step"]) * float(stacks)
		info["momentum"] = stacks
		_momentum[id] = {"stacks": mini(stacks + 1, int(d["momentum_max"])), "until": now + 800}
	var hits: Array = []
	_kb_weight_bonus = float(ov.get("weight_bonus", 0.0))
	for p in picks:
		var t: Node3D = p["target"]
		if not is_instance_valid(t):
			continue
		var dmg := base * mult
		var kb_dir: Vector3 = p["dir"]
		var kb_scale := float(d.get("tier_scale", 1.0))
		var hinfo := info.duplicate()
		match mode:
			"overhead":
				var centre2 := origin + facing * reach
				var off: Vector3 = (t.call("get_hit_center") as Vector3) - centre2
				off.y = 0.0
				var dist_c := off.length()
				if dist_c > float(d["core_radius"]):
					dmg = float(d["shock_damage"]) * weapon_damage_multiplier * mult
					kb_scale *= lerpf(0.85, 0.45, clampf(dist_c / maxf(float(d["shock_radius"]), 0.1), 0.0, 1.0))
					hinfo["shock"] = true
				kb_dir = off.normalized() if dist_c > 0.15 else facing
			"thrust":
				kb_dir = facing
				if d.has("tip_bonus") and float(p["dist"]) > reach * 0.7:
					dmg *= float(d["tip_bonus"])
					hinfo["tip"] = true
			"chain":
				kb_dir = facing
		_deal(id, t, dmg, hinfo)
		hits.append(t)
		if not is_instance_valid(t) or t.get("alive") == false:
			continue
		if mode == "chain": # the weighted chain wraps the target and drags it in
			apply_pull(t, player, str(d["tier"]), kb_scale)
			apply_hold(t, 0.2, float(d.get("entangle", 0.8)))
		else:
			apply_knockback(t, kb_dir, str(d["tier"]), kb_scale, player, id)
		if d.has("stagger"):
			apply_hold(t, 0.0, float(d["stagger"]))
		if d.has("pin"):
			apply_hold(t, 0.0, float(d["pin"]))
		if d.has("grind"):
			apply_hold(t, float(d["grind"]), 0.2)
	_kb_weight_bonus = 0.0
	out["hits"] = hits
	out["hit_any"] = not hits.is_empty()
	if mode == "overhead" and show_swing_trails and car != null and not bool(d.get("no_ring", false)):
		Projectile.fx_shock_ring(car, origin + facing * reach - Vector3(0.0, origin.y - _floor_y(player, origin), 0.0),
			float(d["shock_radius"]) * weapon_reach_multiplier, trail_color(id))
	# Follow-up hits of a multi-hit swing (tonfa double tap, claw double slash).
	var extra := int(d.get("hits_per_swing", 1)) - 1
	if extra > 0 and swing >= 0 and not bool(d.get("_follow", false)):
		for i in extra:
			get_tree().create_timer(0.07 * float(i + 1)).timeout.connect(_follow_up.bind(id, car, player, base * mult))
	return out

func _follow_up(id: String, car: Node3D, player: Node3D, dmg: float) -> void:
	if not is_instance_valid(player) or not is_instance_valid(car) or not player.is_inside_tree():
		return
	var d := _def(id)
	var facing: Vector3 = player.call("get_facing_direction") if player.has_method("get_facing_direction") else Vector3(0.0, 0.0, -1.0)
	var origin := player.global_position + Vector3(0.0, 1.0, 0.0)
	for p in _pick_arc(car, player, origin, facing, float(d["reach"]) * weapon_reach_multiplier, float(d.get("half_angle", 70.0))):
		var t: Node3D = p["target"]
		_deal(id, t, dmg, {"follow_up": true, "tier": str(d["tier"])})
		if is_instance_valid(t) and t.get("alive") != false:
			apply_knockback(t, p["dir"], str(d["tier"]), float(d.get("tier_scale", 1.0)), player, id)

## Throws / fires a ranged weapon from `origin` along `dir`. Projectiles are added under `car`. Returns the spawned nodes.
func fire(id: String, car: Node3D, player: Node3D, origin: Vector3, dir: Vector3) -> Array:
	var d := _def(id)
	var out: Array = []
	if d.is_empty() or is_melee(id) or car == null or not car.is_inside_tree():
		return out
	if not bool(d.get("aim_3d", false)): # guns fire where the crosshair points (pitch kept); everything else flies level
		dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
	var aim := {"dir": dir} if bool(d.get("aimed", false)) or bool(d.get("no_assist", false)) else _assist_aim(origin, dir, float(d.get("range", 15.0)))
	var kind := str(d["kind"])
	match kind:
		"pellets":
			var blast := {"hit": {}}
			var n := int(d.get("pellets", 8))
			if next_slug_damage_scale > 0.0:
				blast["damage_scale"] = next_slug_damage_scale
				out.append(_spawn(id, car, player, origin, aim["dir"], "bolt", blast, aim))
			elif next_pellet_ring_deg >= 0.0:
				out.append(_spawn(id, car, player, origin, aim["dir"], "bolt", blast, aim))
				for i in n - 1:
					out.append(_spawn(id, car, player, origin, _ring(aim["dir"], next_pellet_ring_deg, TAU * float(i) / float(maxi(n - 1, 1))), "bolt", blast, aim))
			else:
				for i in n:
					out.append(_spawn(id, car, player, origin, _spread(aim["dir"], float(d.get("spread", 8.0))), "bolt", blast, aim))
		"scatter":
			var n2 := int(d.get("count", 5))
			for i in n2:
				var ang := lerpf(-0.75, 0.75, float(i) / float(maxi(n2 - 1, 1)))
				var sd := dir.rotated(Vector3.UP, ang)
				var p: Node3D = _spawn(id, car, player, origin, sd, "lob", {}, {})
				p.set("lob_distance", float(d["range"]) * randf_range(0.55, 1.0))
				out.append(p)
		_:
			var fdir: Vector3 = aim["dir"]
			if d.has("spread") and kind == "bolt":
				fdir = _spread(fdir, float(d["spread"]))
			out.append(_spawn(id, car, player, origin, fdir, kind, {}, aim))
	next_projectile_overrides = {}
	next_pellet_ring_deg = -1.0
	next_slug_damage_scale = -1.0
	next_launcher_payload = {}
	return out

## `dir` tilted `degrees` off its axis, at angle `around` (radians) on the circle: the shotgun's ring of pellets.
func _ring(dir: Vector3, degrees: float, around: float) -> Vector3:
	var side := dir.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	var up := side.cross(dir).normalized()
	var axis := (side * cos(around) + up * sin(around)).normalized()
	return dir.rotated(axis, deg_to_rad(degrees)).normalized()

func _spawn(id: String, car: Node3D, player: Node3D, origin: Vector3, dir: Vector3, kind: String, blast: Dictionary, aim: Dictionary) -> Node3D:
	var p: Node3D = Projectile.new()
	p.set("manager", self)
	p.set("weapon_id", id)
	p.set("def", _def(id))
	p.set("kind", kind)
	p.set("thrower", player)
	p.set("direction", dir)
	p.set("blast", blast)
	p.set("curve_side", next_curve_side)
	if not next_projectile_overrides.is_empty():
		p.set("overrides", next_projectile_overrides.duplicate())
	var payload := str(next_launcher_payload.get("archetype", ""))
	if id == "grenade_launcher" and payload != "" and has_weapon(payload):
		var merged := _def(id).duplicate(true)
		var g := _def(payload)
		for k in PAYLOAD_KEYS:
			if g.has(k):
				merged[k] = g[k]
			else:
				merged.erase(k)
		merged["impact"] = true # launcher rounds go off on contact
		p.set("weapon_id", payload) # explode / zone damage + radius come from the grenade
		p.set("def", merged)
		p.set("launched", true)
	if aim.has("distance"):
		p.set("lob_distance", minf(float(aim["distance"]), float(_def(id).get("range", 10.0))))
	car.add_child(p)
	p.global_position = origin
	return p

func _spread(dir: Vector3, degrees: float) -> Vector3:
	var yaw := deg_to_rad(randf_range(-degrees, degrees))
	var pitch := deg_to_rad(randf_range(-degrees, degrees) * 0.35)
	var side := dir.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = Vector3.RIGHT
	return dir.rotated(Vector3.UP, yaw).rotated(side.normalized(), pitch).normalized()

## Soft aim: the nearest living target inside the assist cone. Returns {"dir", "distance"?}.
func _assist_aim(origin: Vector3, dir: Vector3, max_range: float) -> Dictionary:
	var best: Node3D = null
	var best_d := 1.0e9
	var cos_limit := cos(deg_to_rad(maxf(ranged_aim_assist_degrees, 0.0)))
	if ranged_aim_assist_degrees > 0.0:
		for n in get_tree().get_nodes_in_group("blade_target"):
			var t := n as Node3D
			if t == null or t.get("alive") == false or not t.has_method("get_hit_center"):
				continue
			var to: Vector3 = (t.call("get_hit_center") as Vector3) - origin
			var flat := Vector3(to.x, 0.0, to.z)
			var dist := flat.length()
			if dist < 0.6 or dist > max_range * 1.1 or flat.normalized().dot(dir) < cos_limit:
				continue
			if dist < best_d:
				best_d = dist
				best = t
	if best == null:
		return {"dir": dir}
	var to2: Vector3 = (best.call("get_hit_center") as Vector3) - origin
	return {"dir": Vector3(to2.x, 0.0, to2.z).normalized(), "distance": Vector2(to2.x, to2.z).length(), "target": best}

# ---------------------------------------------------------------- target picking

func _candidates() -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group("blade_target"):
		var t := n as Node3D
		if t != null and t.get("alive") != false and t.has_method("get_hit_center") and t.has_method("take_hit"):
			out.append(t)
	return out

func _walled(car: Node3D, player: Node3D, origin: Vector3, t: Node3D) -> bool:
	return car != null and player != null and BladeWall.blocked(car, player, origin, t)

## Cone in front of the player: the Laser Light Blade's own rule, with this weapon's reach and half angle.
func _pick_arc(car: Node3D, player: Node3D, origin: Vector3, facing: Vector3, reach: float, half_angle: float) -> Array:
	var out: Array = []
	var cos_limit := cos(deg_to_rad(half_angle))
	for t in _candidates():
		var to: Vector3 = (t.call("get_hit_center") as Vector3) - origin
		if absf(to.y) > 1.8:
			continue
		var flat := Vector3(to.x, 0.0, to.z)
		var dist := flat.length()
		if dist - 0.4 > reach:
			continue
		if dist > 0.9 and flat.normalized().dot(facing) < cos_limit:
			continue
		if _walled(car, player, origin, t):
			continue
		out.append({"target": t, "dist": dist, "dir": flat.normalized() if dist > 0.05 else facing})
	out.sort_custom(func(a, b): return float(a["dist"]) < float(b["dist"]))
	return out

## Straight lane (thrusts, lashes, chain throws): `width` metres wide, `reach` long.
func _pick_lane(car: Node3D, player: Node3D, origin: Vector3, facing: Vector3, reach: float, width: float) -> Array:
	width *= weapon_reach_multiplier # Dec 22: lane width grows with the reach multiplier
	var out: Array = []
	var side := Vector3(facing.z, 0.0, -facing.x)
	for t in _candidates():
		var to: Vector3 = (t.call("get_hit_center") as Vector3) - origin
		if absf(to.y) > 1.8:
			continue
		var along := to.x * facing.x + to.z * facing.z
		var lateral := absf(to.x * side.x + to.z * side.z)
		if along < -0.3 or along - 0.4 > reach or lateral > width * 0.5 + 0.4:
			continue
		if _walled(car, player, origin, t):
			continue
		out.append({"target": t, "dist": maxf(along, 0.0), "dir": facing})
	out.sort_custom(func(a, b): return float(a["dist"]) < float(b["dist"]))
	return out

## Everything within `radius` of `centre` (overhead smashes, explosions).
func _pick_circle(car: Node3D, player: Node3D, origin: Vector3, centre: Vector3, radius: float) -> Array:
	var out: Array = []
	for t in _candidates():
		var to: Vector3 = (t.call("get_hit_center") as Vector3) - centre
		if absf(to.y) > 2.5:
			continue
		var flat := Vector3(to.x, 0.0, to.z)
		var dist := flat.length()
		if dist - 0.4 > radius:
			continue
		if _walled(car, player, origin, t):
			continue
		out.append({"target": t, "dist": dist, "dir": flat.normalized() if dist > 0.05 else Vector3.ZERO})
	out.sort_custom(func(a, b): return float(a["dist"]) < float(b["dist"]))
	return out

func _floor_y(player: Node3D, origin: Vector3) -> float:
	return player.global_position.y + 0.03 if player != null and is_instance_valid(player) else origin.y - 1.0

# ---------------------------------------------------------------- damage

## One hit of `damage` on `target` through the Elements rules (1.5x triangle, Chill / Shatter, Poison). Emits weapon_hit.
func _deal(id: String, target: Node3D, damage: float, info: Dictionary) -> float:
	if target == null or not is_instance_valid(target) or target.get("alive") == false:
		return 0.0
	var dealt := damage
	if damage > 0.0:
		var el := _elements()
		if el != null and el.has_method("blade_hit"):
			dealt = float(el.call("blade_hit", target, damage))
		else:
			target.call("take_hit", damage)
	if damage > 0.0:
		_bleed_status_hit(id, target)
	weapon_hit.emit(id, target, dealt, info)
	if auto_hit_marker_sfx and damage > 0.0 and _marker_frame != Engine.get_process_frames():
		_marker_frame = Engine.get_process_frames()
		BladeSfx.play_hit_marker(self)
	return dealt

## Weapons with their own Bleed code in weapon_archetype_combat.gd (the generic Bleed-status hit skips them).
@export var own_bleed_weapon_ids: PackedStringArray = PackedStringArray(["battleaxe", "kusarigama", "harpoon"])

## Dec 18: any other equipped weapon whose item has status "bleed" builds Bleed on every hit (WeaponSpecials.weapon_bleed_hit;
## guns build less per bullet but burst harder).
func _bleed_status_hit(id: String, target: Node3D) -> void:
	if own_bleed_weapon_ids.has(id) or special_handler == null or not is_instance_valid(special_handler):
		return
	var sp: Variant = special_handler.get("specials")
	if not (sp is Object) or not (sp as Object).has_method("weapon_bleed_hit") or not Engine.has_meta("infinity_train_inventory_state"):
		return
	var st: Variant = Engine.get_meta("infinity_train_inventory_state")
	var eq: Variant = (st as Dictionary).get("equipped_weapon", {}) if st is Dictionary else {}
	if eq is Dictionary and str((eq as Dictionary).get("archetype", "")) == id and str((eq as Dictionary).get("status", "")) == "bleed":
		(sp as Object).call("weapon_bleed_hit", target, id, int((eq as Dictionary).get("rarity", 0)))

## A projectile of weapon `id` struck `target` after flying `travelled` metres along `dir`. `blast` groups shotgun pellets.
func projectile_hit(id: String, target: Node3D, dir: Vector3, travelled: float, thrower: Node3D, blast: Dictionary = {}) -> void:
	var d := _def(id)
	if d.is_empty() or not is_instance_valid(target):
		return
	if special_handler != null and is_instance_valid(special_handler) and bool(special_handler.call("on_projectile_hit", id, target, thrower)):
		return
	var dmg := damage_of(id) * float(blast.get("damage_scale", 1.0))
	var info := {"tier": str(d["tier"]), "ranged": true}
	if bool(blast.get("headshot", false)):
		dmg *= float(d.get("headshot_mult", headshot_multiplier)) # per gun (pistol 2x, MG 1.5x, shotgun 1.3x), else the sniper's
		info["headshot"] = true
		var el := get_node_or_null("/root/Elements")
		if el != null and el.has_method("_float_text"):
			el.call("_float_text", target.global_position + Vector3(0.0, 2.4, 0.0), "HEADSHOT", Color(1.0, 0.25, 0.2))
	if d.has("armor_pierce") and (target.get("armored") == true or target.get("guarding") == true):
		dmg *= float(d["armor_pierce"])
		info["armor_pierce"] = true
	var tier := str(d["tier"])
	var kb_scale := float(d.get("tier_scale", 1.0))
	var push := true
	if str(d["kind"]) == "pellets":
		tier = TIER_MEDIUM if travelled <= shotgun_close_range else TIER_LOW
		info["tier"] = tier
		var seen: Dictionary = blast.get("hit", {})
		push = not seen.has(target.get_instance_id()) # one shove per enemy per blast, however many pellets land
		seen[target.get_instance_id()] = true
	_deal(id, target, dmg, info)
	if not is_instance_valid(target) or target.get("alive") == false:
		return
	if bool(d.get("pull", false)):
		apply_pull(target, thrower, tier, kb_scale)
	elif push:
		apply_knockback(target, dir, tier, kb_scale, thrower, id)
	if d.has("snare"):
		apply_hold(target, float(d.get("snare_factor", 0.2)), float(d["snare"]))
	if d.has("stagger"):
		apply_hold(target, 0.0, float(d["stagger"]))

## Area blast at `centre`: damage with falloff, radial knockback, walls give cover. Returns the enemies caught.
func explode(id: String, car: Node3D, centre: Vector3, thrower: Node3D = null) -> Array:
	var d := _def(id)
	var radius := radius_of(id)
	var caught: Array = []
	for p in _pick_circle(null, null, centre, centre, radius):
		var t: Node3D = p["target"]
		if _cover_between(centre + Vector3(0.0, 0.4, 0.0), t):
			continue
		var f := clampf(float(p["dist"]) / maxf(radius, 0.1), 0.0, 1.0)
		var effect := str(d.get("effect", "explode"))
		if effect == "flash":
			_deal(id, t, 0.0, {"tier": str(d["tier"]), "stun": true})
			apply_hold(t, 0.0, float(d.get("stun", 2.0)))
			if special_handler != null and is_instance_valid(special_handler) and special_handler.has_method("flash_stun"):
				special_handler.call("flash_stun", t, float(d.get("stun", 2.0))) # full stun, bosses too, with the yellow stars
			elif special_handler != null and is_instance_valid(special_handler) and special_handler.has_method("show_stun_stars"):
				special_handler.call("show_stun_stars", t, float(d.get("stun", 2.0))) # stunned enemies get the yellow stars
			apply_knockback(t, p["dir"], str(d["tier"]), float(d.get("tier_scale", 1.0)) * (1.0 - 0.5 * f), thrower, id)
		else:
			_deal(id, t, damage_of(id) * lerpf(1.0, 0.4, f), {"tier": str(d["tier"]), "explosion": true})
			if is_instance_valid(t) and t.get("alive") != false:
				var dir: Vector3 = p["dir"]
				if dir == Vector3.ZERO:
					dir = Vector3(randf() - 0.5, 0.0, randf() - 0.5).normalized()
				apply_knockback(t, dir, str(d["tier"]), float(d.get("tier_scale", 1.0)) * lerpf(1.0, 0.45, f), thrower, id)
		caught.append(t)
	return caught

## One tick of a ground zone (fire patch, smoke cloud, caltrop) centred on `centre`.
func zone_tick(id: String, centre: Vector3, radius: float, damaging: bool) -> Array:
	var d := _def(id)
	var caught: Array = []
	for p in _pick_circle(null, null, centre, centre, radius):
		var t: Node3D = p["target"]
		if damaging and float(d.get("damage", 0.0)) > 0.0:
			_deal(id, t, damage_of(id), {"tier": str(d["tier"]), "zone": true})
		if is_instance_valid(t) and t.get("alive") != false:
			if d.has("zone_hold"):
				apply_hold(t, float(d["zone_hold"]), 0.6)
			if d.has("snare"):
				apply_hold(t, float(d.get("snare_factor", 0.4)), float(d["snare"]))
			if damaging and float(d.get("tier_scale", 1.0)) > 0.0 and p["dir"] != Vector3.ZERO:
				apply_knockback(t, p["dir"], str(d["tier"]), float(d.get("tier_scale", 1.0)), null, id)
		caught.append(t)
	return caught

func _cover_between(from: Vector3, target: Node3D) -> bool:
	var space := target.get_world_3d().direct_space_state if target.is_inside_tree() else null
	if space == null:
		return false
	var to: Vector3 = target.call("get_hit_center")
	var exclude: Array[RID] = []
	for i in 4:
		var q := PhysicsRayQueryParameters3D.create(from, to)
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return false
		var col: Object = hit["collider"]
		if col is CharacterBody3D or (col is Node and (target == col or target.is_ancestor_of(col as Node))):
			exclude.append(hit["rid"])
			continue
		return (hit["position"] as Vector3).distance_to(to) > 0.6
	return false

# ---------------------------------------------------------------- knockback

## How much of a shove `enemy` takes (0 = immovable). Bosses / pinned bodies, frozen blocks and scripted moves stay put.
func knockback_factor(enemy: Node3D) -> float:
	if enemy == null or not is_instance_valid(enemy) or not knockback_enabled:
		return 0.0
	if enemy.get("knockback_immune") == true:
		return 0.0
	if not enemy.is_processing() and not enemy.is_physics_processing():
		return 0.0 # frozen solid by an Ice weapon
	if enemy.has_method(&"_body_pinned") and bool(enemy.call(&"_body_pinned")):
		return 0.0
	var f := 1.0
	var info: Dictionary = enemy.get_meta(&"enemy_body", {})
	if bool(info.get("pinned", false)):
		f *= knockback_boss_factor
	var res: Variant = enemy.get("knockback_resistance")
	if res is float or res is int:
		f *= clampf(1.0 - float(res), 0.0, 1.0)
	f *= clampf(pow(0.4 / maxf(_radius(enemy), 0.15), knockback_mass_resistance), 0.25, 1.4)
	return f

func _radius(enemy: Node3D) -> float:
	var info: Dictionary = enemy.get_meta(&"enemy_body", {})
	var r := float(info.get("radius", -1.0))
	return r if r > 0.0 else EnemyBody.DEFAULT_RADIUS

## Shoves `enemy` along `direction` by its tier distance x `scale`. Returns the distance asked for (0 = immovable).
## `weapon_id` lets the weight system (weight_knockback_system.gd) decide the distance from weapon vs enemy weight.
func apply_knockback(enemy: Node3D, direction: Vector3, tier: String, scale: float = 1.0, source: Node3D = null, weapon_id: String = "") -> float:
	var weighted := _weighted_distance(enemy, weapon_id, scale)
	var dist := weighted if weighted >= 0.0 else knockback_distance(tier) * scale * knockback_factor(enemy)
	if _push(enemy, direction, dist, source, weighted >= 0.0) <= 0.0:
		return 0.0
	knockback_applied.emit(enemy, tier, dist)
	return dist

## Drags `enemy` toward `toward` (harpoon line, kusarigama chain), stopping a blade's length short of it.
func apply_pull(enemy: Node3D, toward: Node3D, tier: String, scale: float = 1.0) -> float:
	if enemy == null or toward == null or not is_instance_valid(enemy) or not is_instance_valid(toward):
		return 0.0
	var to := toward.global_position - enemy.global_position
	to.y = 0.0
	var room := to.length() - 1.4 - _radius(enemy)
	var dist := minf(knockback_distance(tier) * scale * 1.6 * knockback_factor(enemy), room)
	if _push(enemy, to, dist, toward) <= 0.0:
		return 0.0
	knockback_applied.emit(enemy, tier, -dist)
	return dist

## Weight-based shove in metres for `weapon_id` on `enemy`; negative = no weights apply (use the tier knockback).
## The hit's falloff (blast edge, shock ring) still scales it: `scale` / the weapon's tier_scale, capped at 1.
func _weighted_distance(enemy: Node3D, weapon_id: String, scale: float) -> float:
	if weight_system == null or enemy == null or not is_instance_valid(enemy) or not knockback_enabled:
		return -1.0
	var m := float(weight_system.call("knockback_meters", weapon_id, enemy, _kb_weight_bonus))
	if m < 0.0:
		return -1.0
	if weapon_id != "" and has_weapon(weapon_id):
		m *= float(_def(weapon_id).get("knockback_mult", 1.0))
	if _hard_immovable(enemy):
		return 0.0
	var falloff := 1.0
	if weapon_id != "" and has_weapon(weapon_id):
		var ts := float(_def(weapon_id).get("tier_scale", 1.0))
		falloff = clampf(scale / ts, 0.0, 1.0) if ts > 0.0 else 0.0
	return m * falloff

## Immovable whatever the weights: knockback-immune, frozen solid, or held still by its own scripted move.
func _hard_immovable(enemy: Node3D) -> bool:
	if enemy.get("knockback_immune") == true:
		return true
	if not enemy.is_processing() and not enemy.is_physics_processing():
		return true
	return enemy.has_method(&"_body_pinned") and bool(enemy.call(&"_body_pinned"))

func _push(enemy: Node3D, direction: Vector3, dist: float, source: Node3D = null, weighted: bool = false) -> float:
	if enemy == null or not is_instance_valid(enemy) or not enemy.is_inside_tree() or enemy.get("alive") == false:
		return 0.0
	direction.y = 0.0
	if dist <= 0.01 or direction.length_squared() < 0.0001:
		return 0.0
	direction = direction.normalized()
	var id := enemy.get_instance_id()
	var cur: Dictionary = _kb.get(id, {})
	if not cur.is_empty():
		weighted = weighted or bool(cur.get("weighted", false))
		var sum: Vector3 = (cur["dir"] as Vector3) * float(cur["remaining"]) + direction * dist
		if sum.length() > 0.01:
			dist = minf(sum.length(), maxf(float(cur["remaining"]), dist) * 1.2)
			direction = sum.normalized()
	var exclude: Array[RID] = []
	if source is CollisionObject3D:
		exclude.append((source as CollisionObject3D).get_rid())
	_kb[id] = {"node": enemy, "dir": direction, "remaining": dist, "exclude": exclude, "weighted": weighted}
	return dist

func is_knocked_back(enemy: Node3D) -> bool:
	return enemy != null and _kb.has(enemy.get_instance_id())

## Slows `enemy`'s own movement to `factor` (0 = rooted, 1 = free) for `duration` s: snares, stuns, staggers, pins.
## Works on any enemy that moves by position; nothing on the enemy is changed, so it never fights Chill or Freeze.
func apply_hold(enemy: Node3D, factor: float, duration: float) -> void:
	if enemy == null or not is_instance_valid(enemy) or duration <= 0.0 or knockback_factor(enemy) <= 0.0:
		return
	var id := enemy.get_instance_id()
	var until := Time.get_ticks_msec() + int(duration * 1000.0)
	var cur: Dictionary = _holds.get(id, {})
	if not cur.is_empty():
		factor = minf(factor, float(cur["factor"])) if Time.get_ticks_msec() < int(cur["until"]) else factor
		until = maxi(until, int(cur["until"]))
	_holds[id] = {"node": enemy, "factor": clampf(factor, 0.0, 1.0), "until": until, "last": enemy.global_position}

func is_held(enemy: Node3D) -> bool:
	return enemy != null and _holds.has(enemy.get_instance_id())

func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	_step_holds()
	_step_knockback(delta)

func _step_holds() -> void:
	if _holds.is_empty():
		return
	var now := Time.get_ticks_msec()
	for id in _holds.keys():
		var h: Dictionary = _holds[id]
		var e: Node3D = h["node"] if is_instance_valid(h["node"]) else null
		if e == null or not e.is_inside_tree() or e.get("alive") == false or now >= int(h["until"]):
			_holds.erase(id)
			continue
		var pos := e.global_position
		var last: Vector3 = h["last"]
		var disp := Vector3(pos.x - last.x, 0.0, pos.z - last.z)
		if disp.length() > 0.0001 and disp.length() < 3.0: # a jump this size is a teleport / respawn: leave it alone
			var kept := disp * float(h["factor"])
			e.global_position = Vector3(last.x + kept.x, pos.y, last.z + kept.z)
		h["last"] = e.global_position

func _step_knockback(delta: float) -> void:
	if _kb.is_empty():
		return
	var rate := 3.0 / maxf(knockback_slide_time, 0.05) # ~95% of the slide inside knockback_slide_time
	for id in _kb.keys():
		var k: Dictionary = _kb[id]
		var e: Node3D = k["node"] if is_instance_valid(k["node"]) else null
		if e == null or not e.is_inside_tree() or e.get("alive") == false \
				or (_hard_immovable(e) if bool(k.get("weighted", false)) else knockback_factor(e) <= 0.0):
			_kb.erase(id)
			continue
		var remaining := float(k["remaining"])
		var dir: Vector3 = k["dir"]
		var step := minf(remaining * (1.0 - exp(-rate * delta)) + 0.004, knockback_max_speed * delta)
		step = minf(step, remaining)
		var r := _radius(e)
		var wall := _wall_room(e, dir, step, r, k["exclude"])
		var hit_wall := wall < step
		step = minf(step, wall)
		var blocker: Node3D = null
		var sweep := _enemy_room(e, dir, step, r)
		if float(sweep["room"]) < step:
			step = float(sweep["room"])
			blocker = sweep["blocker"]
			hit_wall = false
		var before := e.global_position
		if step > 0.0005:
			EnemyBody.apply_push(e, dir * step)
		var moved := Vector2(e.global_position.x - before.x, e.global_position.z - before.z).length()
		var clamped := step > 0.02 and moved < step * 0.5 # the enemy's own walkable bounds stopped it
		remaining -= maxf(step, 0.0)
		if _holds.has(id):
			(_holds[id] as Dictionary)["last"] = e.global_position
		if hit_wall or clamped:
			_kb.erase(id)
			knockback_blocked.emit(e, "wall", e.global_position + dir * r)
			continue
		if blocker != null:
			_kb.erase(id)
			knockback_blocked.emit(e, "enemy", e.global_position + dir * r)
			_push(blocker, dir, remaining * knockback_transfer_fraction * knockback_factor(blocker))
			continue
		if remaining <= 0.02:
			_kb.erase(id)
			continue
		k["remaining"] = remaining

## Free distance along `dir` before `enemy`'s body would touch a solid (walls, props, the EXIT blocker), up to `step`.
func _wall_room(enemy: Node3D, dir: Vector3, step: float, radius: float, base_exclude: Array) -> float:
	var space := enemy.get_world_3d().direct_space_state
	if space == null:
		return step
	var room := step
	var gp := enemy.global_position
	var info: Dictionary = enemy.get_meta(&"enemy_body", {})
	var bottom := float(info.get("bottom", 0.0))
	var height := float(info.get("height", EnemyBody.DEFAULT_HEIGHT))
	for frac in [0.25, 0.6]:
		var from := Vector3(gp.x, gp.y + bottom + height * float(frac), gp.z)
		var reach := step + radius + knockback_wall_margin
		var exclude: Array[RID] = []
		exclude.assign(base_exclude)
		for i in 5:
			var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach)
			q.exclude = exclude
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				break
			var col: Object = hit["collider"]
			# The player, other characters and solids that are part of this enemy do not count as walls.
			if col is CharacterBody3D or (col is Node and (col == enemy or enemy.is_ancestor_of(col as Node))):
				exclude.append(hit["rid"])
				continue
			room = minf(room, maxf(from.distance_to(hit["position"]) - radius - knockback_wall_margin, 0.0))
			break
	return room

## Free distance along `dir` before `enemy`'s body cylinder would touch another enemy's, up to `step`.
func _enemy_room(enemy: Node3D, dir: Vector3, step: float, radius: float) -> Dictionary:
	var out := {"room": step, "blocker": null}
	if not EnemyBody.enemy_collision_enabled or enemy.get("enemy_collision_enabled") == false:
		return out
	var gp := enemy.global_position
	var info: Dictionary = enemy.get_meta(&"enemy_body", {})
	var y0 := gp.y + float(info.get("bottom", 0.0))
	var h := float(info.get("height", EnemyBody.DEFAULT_HEIGHT))
	var d2 := Vector2(dir.x, dir.z)
	for n in get_tree().get_nodes_in_group(EnemyBody.GROUP):
		var o := n as Node3D
		if o == null or o == enemy or not o.is_inside_tree() or not o.is_visible_in_tree() or o.get("alive") == false:
			continue
		if o.get("enemy_collision_enabled") == false or (o.has_method(&"_body_active") and not bool(o.call(&"_body_active"))):
			continue
		var oi: Dictionary = o.get_meta(&"enemy_body", {})
		if not bool(oi.get("sized", false)):
			continue
		var op := o.global_position
		var oy0 := op.y + float(oi.get("bottom", 0.0))
		if y0 >= oy0 + float(oi.get("height", 1.6)) or oy0 >= y0 + h:
			continue
		var rel := Vector2(op.x - gp.x, op.z - gp.z)
		var along := rel.dot(d2)
		if along <= 0.0:
			continue
		var reach := radius + float(oi.get("radius", EnemyBody.DEFAULT_RADIUS))
		var perp2 := rel.length_squared() - along * along
		if perp2 >= reach * reach:
			continue
		var contact := maxf(along - sqrt(reach * reach - perp2), 0.0)
		if contact < float(out["room"]):
			out["room"] = contact
			out["blocker"] = o
	return out
