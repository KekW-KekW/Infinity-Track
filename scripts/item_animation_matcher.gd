extends Node
## Item / weapon animation audit and binding (item_animation_matcher). STANDALONE: nothing in the game loads this yet.
##   const ItemAnimationMatcher := preload("res://scripts/item_animation_matcher.gd")
##   var matcher := ItemAnimationMatcher.new()
##   add_child(matcher)
##   matcher.build_index(player.anim_player)        # scans animation_search_paths + the model's own clips, then matches
##   matcher.play_item_animation("katana", player)  # -> seconds the clip runs, 0.0 when nothing could be played
##   print(matcher.build_report())                  # the Item-to-Animation Audit Report (Markdown)
##
## What it knows: the 20 melee weapons and the 25 thrown / ranged / ordnance weapons of the two concept sheets, the weapons
## and items already in the game (Laser Light Blade, the elemental blades, Rime Dagger, armor, totems, HP Stim-Pack, notes,
## Data Chips), and for each one an ordered list of clips that suit its role, reach and knockback weight.
## Where clips come from:
##   native      a clip already inside Space Nomad's AnimationPlayer (spaceman_combat.glb)
##   baked       a clip in animations/item_anims/*.res, retargeted onto Space Nomad by scripts/tools/build_item_animations.gd
##               from the asset packs on disk (Quaternius Universal Animation Library 1 + 2, Mixamo downloads)
##   procedural  a code-driven layer (the HP Stim-Pack injection, scripts/stim_pack_use_animation.gd)
## Match status per item:
##   matched     its first-choice clip is present and suits the motion (several throwables share one overhand throw,
##               each at its own speed)
##   stand-in    a usable clip is present, but the item deserves its own motion (see "wants" in the report)
##   generic     only the archetype's generic clip is present (fallback_to_generic_archetype_anim)
##   none needed the item has no body animation by design
##   missing     nothing usable: play_item_animation() returns 0.0 and the caller carries on (no error, no blocked attack)
## Knockback tiers are only labels here (they pick how heavy the motion should be); the numbers live in the weapon
## archetype system, which this script does not touch.

signal index_built(clip_count: int)
signal item_animation_missing(item_id: String)

@export_group("Item Animation Matcher")
## Folders scanned for clips (Animation .res / .tres / .anim files) and animated models (.glb / .gltf / .fbx).
@export var animation_search_paths: PackedStringArray = PackedStringArray([
	"res://animations/item_anims",
	"res://animations",
	"res://assets/spaceman_3d",
	"res://assets/weapons",
	"res://assets/items",
	"res://models",
	"res://sprites",
])
## Add the matched baked clips to the character's AnimationPlayer (library `bound_library_name`) when build_index() or
## bind_to() gets one, so they can be played by name like the native clips.
@export var auto_bind_matched_animations: bool = true
## When none of an item's own clips is present, use its archetype's generic clip instead of doing nothing.
@export var fallback_to_generic_archetype_anim: bool = true
## Print one line per item that has no dedicated animation (once per item).
@export var log_missing_item_animations: bool = true
## AnimationLibrary name the baked clips are bound under ("item/katana"-style names are NOT used: clips keep their own
## names, e.g. "item/great_sword_slash").
@export var bound_library_name: StringName = &"item"
## Also open every .glb / .gltf / .fbx under the search paths to list the clips inside (slow: loads each model).
## Off: model files are listed by name only.
@export var deep_scan_model_files: bool = false
## Folder names skipped while scanning.
@export var scan_skip_folders: PackedStringArray = PackedStringArray([".godot", "_sources", "backups", "screenshots", "concept"])
@export_range(1, 8, 1) var scan_max_depth: int = 4

## Generic clip per archetype, tried in order when an item has none of its own (all native to Space Nomad).
const ARCHETYPE_GENERIC := {
	"light_blade": ["sword_regular_a", "sword_regular_b"],
	"longsword": ["sword_regular_a", "sword_regular_b"],
	"heavy": ["sword_attack", "sword_regular_c"],
	"polearm": ["sword_regular_c", "sword_attack"],
	"blunt": ["sword_regular_b", "sword_attack"],
	"fist": ["punch_jab", "kick"],
	"flexible": ["sword_regular_b", "sword_regular_c"],
	"held": ["sword_idle", "sword_block"],
	"thrown_light": ["punch_jab", "sword_regular_a"],
	"thrown_mid": ["sword_regular_a", "punch_jab"],
	"thrown_heavy": ["sword_attack", "sword_regular_a"],
	"lobbed": ["sword_regular_a", "punch_jab"],
	"placed": ["crouch_idle"],
	"gun_light": ["punch_jab", "sword_idle"],
	"gun_heavy": ["sword_block", "sword_idle"],
	"bow": ["sword_block", "sword_idle"],
	"consumable": ["hit_chest"],
	"equip": [],
	"activate": ["sword_enter"],
	"pickup": ["crouch_idle"],
}

## One row per weapon / item.
##   id, name, group ("melee" | "ranged" | "game_weapon" | "item"), no (sheet number), archetype, knockback, reach
##   clips: ordered choices, each [clip name, playback speed, share of the clip (0..1) where the hit / release lands]
##   dedicated: false marks the first choice as a stand-in; wants: the motion it should eventually get
##   extra: named side clips (idle / reload / guard), bound alongside the main one
const CATALOG: Array[Dictionary] = [
	# ---- Sheet 1: melee
	{"id": "katana", "name": "Katana", "group": "melee", "no": 1, "archetype": "longsword", "knockback": "medium", "reach": "medium-short",
		"clips": [["sword_regular_a", 1.15, 0.45], ["sword_regular_b", 1.15, 0.45], ["sword_regular_combo", 1.2, 0.3]], "extra": {"combo_2": "sword_regular_b", "finisher": "sword_regular_c"}},
	{"id": "greatsword", "name": "Greatsword / Zweihander", "group": "melee", "no": 2, "archetype": "heavy", "knockback": "big", "reach": "long",
		"clips": [["great_sword_slash", 0.9, 0.5], ["sword_heavy_combo", 1.0, 0.3], ["sword_attack", 0.85, 0.5]], "extra": {"slam": "great_sword_jump_attack"}},
	{"id": "rapier", "name": "Rapier", "group": "melee", "no": 3, "archetype": "light_blade", "knockback": "low", "reach": "medium-long",
		"clips": [["sword_dash", 1.6, 0.35], ["punch_jab", 1.3, 0.4]]},
	{"id": "scimitar", "name": "Scimitar", "group": "melee", "no": 4, "archetype": "longsword", "knockback": "medium", "reach": "medium",
		"clips": [["sword_outward_slash", 1.7, 0.4], ["sword_inward_slash", 1.7, 0.45], ["sword_regular_b", 1.0, 0.45]], "extra": {"combo_2": "sword_inward_slash"}},
	{"id": "cleaver", "name": "Cleaver", "group": "melee", "no": 5, "archetype": "blunt", "knockback": "medium", "reach": "short",
		"clips": [["chop", 1.0, 0.45], ["melee_downward", 1.5, 0.45], ["sword_regular_a", 0.9, 0.45]]},
	{"id": "machete", "name": "Machete", "group": "melee", "no": 6, "archetype": "longsword", "knockback": "medium", "reach": "short-medium",
		"clips": [["sword_inward_slash", 1.6, 0.45], ["one_hand_sword_combo", 1.3, 0.25], ["sword_regular_a", 1.0, 0.45]], "extra": {"combo": "one_hand_sword_combo"}},
	{"id": "scythe", "name": "Scythe", "group": "melee", "no": 7, "archetype": "polearm", "knockback": "medium", "reach": "long sweep",
		"clips": [["melee_horizontal", 1.4, 0.45], ["sword_regular_c", 1.0, 0.5]], "dedicated": false, "wants": "two-handed reaping sweep with a hooking pull-back"},
	{"id": "trident", "name": "Trident", "group": "melee", "no": 8, "archetype": "polearm", "knockback": "medium", "reach": "long thrust",
		"clips": [["sword_dash", 1.25, 0.35], ["punch_jab", 0.9, 0.4]], "dedicated": false, "wants": "two-handed spear thrust (shares the lunge with the Rapier and Lance)"},
	{"id": "glaive", "name": "Glaive", "group": "melee", "no": 9, "archetype": "polearm", "knockback": "medium", "reach": "long",
		"clips": [["great_sword_slash", 1.15, 0.5], ["melee_horizontal", 1.3, 0.45], ["sword_regular_c", 1.0, 0.5]], "dedicated": false, "wants": "polearm thrust-into-sweep combo", "extra": {"thrust": "sword_dash"}},
	{"id": "lance", "name": "Lance", "group": "melee", "no": 10, "archetype": "polearm", "knockback": "medium", "reach": "extra-long thrust",
		"clips": [["shield_dash", 1.0, 0.3], ["sword_dash", 1.0, 0.35], ["sword_attack", 1.0, 0.5]]},
	{"id": "morning_star", "name": "Morning Star", "group": "melee", "no": 11, "archetype": "blunt", "knockback": "medium", "reach": "short-medium",
		"clips": [["melee_downward", 1.35, 0.45], ["chop", 0.9, 0.45], ["sword_attack", 1.0, 0.5]]},
	{"id": "club_bat", "name": "Club / Bat", "group": "melee", "no": 12, "archetype": "blunt", "knockback": "medium", "reach": "short",
		"clips": [["melee_horizontal", 1.6, 0.45], ["melee_hook", 1.0, 0.5], ["sword_regular_b", 0.9, 0.45]]},
	{"id": "sledgehammer", "name": "Sledgehammer", "group": "melee", "no": 13, "archetype": "heavy", "knockback": "big", "reach": "medium-short",
		"clips": [["great_sword_jump_attack", 1.0, 0.55], ["melee_downward", 1.0, 0.45], ["sword_attack", 0.8, 0.5]]},
	{"id": "tonfa", "name": "Tonfa", "group": "melee", "no": 14, "archetype": "fist", "knockback": "low", "reach": "very short",
		"clips": [["punch_cross", 1.5, 0.4], ["punch_jab", 1.4, 0.4]], "extra": {"guard": "sword_block", "jab": "punch_jab"}},
	{"id": "nunchaku", "name": "Nunchaku", "group": "melee", "no": 15, "archetype": "flexible", "knockback": "low", "reach": "short",
		"clips": [["sword_regular_combo", 1.6, 0.3], ["one_hand_sword_combo", 1.6, 0.25], ["sword_regular_a", 1.4, 0.45]], "dedicated": false, "wants": "nunchaku figure-eight flurry"},
	{"id": "kusarigama", "name": "Kusarigama", "group": "melee", "no": 16, "archetype": "flexible", "knockback": "medium", "reach": "short to long",
		"clips": [["overhand_throw", 1.2, 0.28], ["sword_regular_b", 1.0, 0.45]], "dedicated": false, "wants": "chain whirl, cast and pull-in", "extra": {"close_slice": "sword_regular_b"}},
	{"id": "whip", "name": "Whip", "group": "melee", "no": 17, "archetype": "flexible", "knockback": "medium", "reach": "long snap",
		"clips": [["sword_outward_slash", 1.9, 0.4], ["overhand_throw", 1.4, 0.28], ["sword_regular_b", 1.2, 0.45]], "dedicated": false, "wants": "whip crack with a wrist snap"},
	{"id": "katar", "name": "Katar (Punch Dagger)", "group": "melee", "no": 18, "archetype": "fist", "knockback": "low", "reach": "very short",
		"clips": [["punch_jab", 1.35, 0.4], ["punch_cross", 1.4, 0.4]], "extra": {"combo_2": "punch_cross"}},
	{"id": "claws", "name": "Claws / Gauntlet Blades", "group": "melee", "no": 19, "archetype": "fist", "knockback": "low", "reach": "very short",
		"clips": [["claw_scratch", 1.7, 0.3], ["punch_cross", 1.5, 0.4], ["punch_jab", 1.4, 0.4]]},
	{"id": "chainsaw", "name": "Chainsaw", "group": "melee", "no": 20, "archetype": "held", "knockback": "low (per tick)", "reach": "short, continuous",
		"clips": [["rifle_aim_idle", 1.0, 0.5], ["sword_idle", 1.0, 0.5]], "dedicated": false, "wants": "two-handed rev-and-push loop with engine shake"},
	# ---- Sheet 2: thrown, ranged, ordnance
	{"id": "throwing_knife", "name": "Throwing Knife", "group": "ranged", "no": 1, "archetype": "thrown_light", "knockback": "low", "reach": "mid-long",
		"clips": [["overhand_throw", 1.7, 0.28], ["punch_jab", 1.3, 0.4]]},
	{"id": "shuriken", "name": "Shuriken", "group": "ranged", "no": 2, "archetype": "thrown_light", "knockback": "low", "reach": "mid-long",
		"clips": [["overhand_throw", 2.0, 0.28], ["punch_jab", 1.5, 0.4]], "dedicated": false, "wants": "side-arm wrist flick"},
	{"id": "kunai", "name": "Kunai", "group": "ranged", "no": 3, "archetype": "thrown_light", "knockback": "low", "reach": "mid",
		"clips": [["overhand_throw", 1.7, 0.28], ["punch_jab", 1.3, 0.4]]},
	{"id": "tomahawk", "name": "Tomahawk / Throwing Axe", "group": "ranged", "no": 4, "archetype": "thrown_mid", "knockback": "medium", "reach": "mid",
		"clips": [["overhand_throw", 1.2, 0.28], ["sword_regular_a", 0.9, 0.45]]},
	{"id": "javelin", "name": "Javelin", "group": "ranged", "no": 5, "archetype": "thrown_mid", "knockback": "medium", "reach": "long",
		"clips": [["overhand_throw", 1.0, 0.28], ["sword_attack", 1.0, 0.5]]},
	{"id": "pilum", "name": "Pilum", "group": "ranged", "no": 6, "archetype": "thrown_mid", "knockback": "medium", "reach": "mid-long",
		"clips": [["overhand_throw", 0.9, 0.28], ["sword_attack", 1.0, 0.5]]},
	{"id": "boomerang", "name": "Boomerang", "group": "ranged", "no": 7, "archetype": "thrown_light", "knockback": "low", "reach": "mid-long, curved",
		"clips": [["sword_outward_slash", 1.8, 0.4], ["overhand_throw", 1.3, 0.28], ["sword_regular_b", 1.1, 0.45]], "dedicated": false, "wants": "side-arm throw and a catch on return"},
	{"id": "chakram", "name": "Chakram", "group": "ranged", "no": 8, "archetype": "thrown_light", "knockback": "low", "reach": "mid-long",
		"clips": [["sword_outward_slash", 2.0, 0.4], ["overhand_throw", 1.5, 0.28], ["sword_regular_b", 1.2, 0.45]], "dedicated": false, "wants": "flat disc spin-throw"},
	{"id": "bolas", "name": "Bolas", "group": "ranged", "no": 9, "archetype": "thrown_mid", "knockback": "low", "reach": "mid",
		"clips": [["overhand_throw", 1.1, 0.28], ["sword_regular_c", 1.0, 0.5]], "dedicated": false, "wants": "overhead whirl before the release"},
	{"id": "dart", "name": "Dart (Plumbata)", "group": "ranged", "no": 10, "archetype": "thrown_light", "knockback": "low", "reach": "mid-long",
		"clips": [["overhand_throw", 1.8, 0.28], ["punch_jab", 1.4, 0.4]]},
	{"id": "harpoon", "name": "Harpoon", "group": "ranged", "no": 11, "archetype": "thrown_mid", "knockback": "medium / pull", "reach": "mid-long",
		"clips": [["overhand_throw", 0.95, 0.28], ["sword_attack", 1.0, 0.5]], "dedicated": false, "wants": "throw followed by a two-handed line haul"},
	{"id": "frag_grenade", "name": "Frag Grenade", "group": "ranged", "no": 12, "archetype": "lobbed", "knockback": "big", "reach": "mid, lobbed",
		"clips": [["overhand_throw", 1.0, 0.28], ["sword_regular_a", 0.8, 0.45]]},
	{"id": "flashbang", "name": "Flashbang", "group": "ranged", "no": 13, "archetype": "lobbed", "knockback": "low", "reach": "short-mid, lobbed",
		"clips": [["overhand_throw", 1.25, 0.28], ["sword_regular_a", 0.9, 0.45]]},
	{"id": "smoke_grenade", "name": "Smoke Grenade", "group": "ranged", "no": 14, "archetype": "lobbed", "knockback": "low", "reach": "short-mid, lobbed",
		"clips": [["overhand_throw", 1.25, 0.28], ["sword_regular_a", 0.9, 0.45]]},
	{"id": "incendiary_grenade", "name": "Incendiary Grenade", "group": "ranged", "no": 15, "archetype": "lobbed", "knockback": "low", "reach": "mid, lobbed",
		"clips": [["overhand_throw", 1.05, 0.28], ["sword_regular_a", 0.8, 0.45]]},
	{"id": "molotov", "name": "Molotov Cocktail", "group": "ranged", "no": 16, "archetype": "lobbed", "knockback": "low", "reach": "short-mid, lobbed",
		"clips": [["overhand_throw", 1.0, 0.28], ["sword_regular_a", 0.8, 0.45]]},
	{"id": "pipe_bomb", "name": "Pipe Bomb", "group": "ranged", "no": 17, "archetype": "lobbed", "knockback": "big", "reach": "short-mid, lobbed",
		"clips": [["overhand_throw", 0.9, 0.28], ["sword_attack", 1.0, 0.5]]},
	{"id": "dynamite", "name": "Dynamite Bundle", "group": "ranged", "no": 18, "archetype": "lobbed", "knockback": "big", "reach": "short-mid",
		"clips": [["overhand_throw", 0.85, 0.28], ["sword_attack", 1.0, 0.5]]},
	{"id": "caltrops", "name": "Caltrops", "group": "ranged", "no": 19, "archetype": "placed", "knockback": "low", "reach": "close scatter",
		"clips": [["scatter_low", 1.8, 0.4], ["pickup", 1.0, 0.5], ["crouch_idle", 1.0, 0.5]]},
	{"id": "throwing_club", "name": "Throwing Club", "group": "ranged", "no": 20, "archetype": "thrown_mid", "knockback": "medium", "reach": "mid, lobbed",
		"clips": [["overhand_throw", 1.0, 0.28], ["sword_attack", 1.0, 0.5]]},
	{"id": "pistol", "name": "Pistol", "group": "ranged", "no": 21, "archetype": "gun_light", "knockback": "low", "reach": "medium",
		"clips": [["pistol_shoot", 1.0, 0.2], ["punch_jab", 1.5, 0.4]], "extra": {"idle": "pistol_idle", "reload": "pistol_reload"}},
	{"id": "bow", "name": "Bow", "group": "ranged", "no": 22, "archetype": "bow", "knockback": "low", "reach": "long",
		"clips": [["spell_shoot", 0.8, 0.5], ["rifle_aim_idle", 1.0, 0.5]], "dedicated": false, "wants": "draw, hold and release (no bow clip in the local packs; an online pack such as Mixamo needs your sign-in)"},
	{"id": "machine_gun", "name": "Machine Gun", "group": "ranged", "no": 23, "archetype": "gun_heavy", "knockback": "low", "reach": "medium-long",
		"clips": [["rifle_fire", 1.0, 0.3], ["sword_block", 1.0, 0.5]], "extra": {"idle": "rifle_aim_idle"}},
	{"id": "shotgun", "name": "Shotgun", "group": "ranged", "no": 24, "archetype": "gun_heavy", "knockback": "medium (close)", "reach": "close-medium",
		"clips": [["rifle_fire", 0.45, 0.3], ["sword_block", 1.0, 0.5]], "dedicated": false, "wants": "heavier kick plus a pump between shots", "extra": {"idle": "rifle_aim_idle"}},
	{"id": "grenade_launcher", "name": "Grenade Launcher", "group": "ranged", "no": 25, "archetype": "gun_heavy", "knockback": "big", "reach": "medium-long, arcing",
		"clips": [["rifle_fire", 0.35, 0.3], ["sword_block", 1.0, 0.5]], "dedicated": false, "wants": "slow shouldered thump with a long recovery", "extra": {"idle": "rifle_aim_idle"}},
	{"id": "sniper", "name": "Sniper / heavy precision rifle", "group": "ranged", "no": 26, "archetype": "gun_heavy", "knockback": "big", "reach": "very long",
		"clips": [["rifle_fire", 0.3, 0.3], ["sword_block", 1.0, 0.5]], "dedicated": false, "wants": "braced scoped shot with a bolt cycle", "extra": {"idle": "rifle_aim_idle"}},
	# ---- weapons already in the game
	{"id": "laser_light_blade", "name": "Laser Light Blade", "group": "game_weapon", "no": 0, "archetype": "light_blade", "knockback": "low", "reach": "medium",
		"clips": [["sword_regular_a", 1.0, 0.45], ["sword_regular_b", 1.0, 0.45]], "extra": {"combo_2": "sword_regular_b"}},
	{"id": "elemental_blade", "name": "Ember / Tidal / Terra / Rime Blade", "group": "game_weapon", "no": 0, "archetype": "light_blade", "knockback": "low", "reach": "medium",
		"clips": [["sword_regular_a", 1.0, 0.45], ["sword_regular_b", 1.0, 0.45]], "extra": {"combo_2": "sword_regular_b"}},
	{"id": "rime_dagger", "name": "Rime Dagger", "group": "game_weapon", "no": 0, "archetype": "light_blade", "knockback": "low", "reach": "short",
		"clips": [["sword_regular_a", 1.25, 0.45], ["punch_jab", 1.3, 0.4]], "extra": {"combo_2": "sword_regular_b"}},
	# ---- items
	{"id": "hp_stim_pack", "name": "HP Stim-Pack (V)", "group": "item", "no": 0, "archetype": "consumable", "knockback": "none", "reach": "self",
		"clips": [["stim_inject", 1.0, 0.46], ["consume", 1.3, 0.46]]},
	{"id": "armor", "name": "Armor (head / neck / body / wrist / foot)", "group": "item", "no": 0, "archetype": "equip", "knockback": "none", "reach": "self",
		"clips": [], "no_anim": "equipped from the inventory screen; an aura pulse fits better than a body motion"},
	{"id": "totem", "name": "Totems", "group": "item", "no": 0, "archetype": "activate", "knockback": "none", "reach": "self",
		"clips": [["magic_2h_cast", 2.2, 0.3], ["spell_shoot", 1.0, 0.5]], "dedicated": false, "wants": "short raise-and-pulse activation (the Totems box is still empty in the inventory)"},
	{"id": "relic", "name": "Relics", "group": "item", "no": 0, "archetype": "activate", "knockback": "none", "reach": "self",
		"clips": [["spell_shoot", 1.0, 0.5], ["interact", 1.5, 0.4]], "dedicated": false, "wants": "one-handed hold-up with an aura (no relic items exist in the game yet)"},
	{"id": "world_pickup", "name": "World pick-ups (notes, dropped gear)", "group": "item", "no": 0, "archetype": "pickup", "knockback": "none", "reach": "self",
		"clips": [["pickup", 1.2, 0.5], ["interact", 1.5, 0.4]]},
	{"id": "data_chip", "name": "Data Chips", "group": "item", "no": 0, "archetype": "pickup", "knockback": "none", "reach": "self",
		"clips": [], "no_anim": "chips fly to the player on their own"},
]

## Clips that are driven by code instead of an Animation resource: name -> script that plays them.
const PROCEDURAL_CLIPS := {
	"stim_inject": "res://scripts/stim_pack_use_animation.gd",
}

## Other names an item may arrive under (inventory ids, display names) -> catalog id.
const ALIASES := {
	"zweihander": "greatsword", "great_sword": "greatsword", "club": "club_bat", "bat": "club_bat", "punch_dagger": "katar",
	"gauntlet_blades": "claws", "throwing_axe": "tomahawk", "plumbata": "dart", "molotov_cocktail": "molotov",
	"dynamite_bundle": "dynamite", "frag": "frag_grenade", "grenade": "frag_grenade", "sniper_rifle": "sniper",
	"weapon_ember_blade": "elemental_blade", "weapon_tidal_blade": "elemental_blade", "weapon_terra_blade": "elemental_blade",
	"weapon_rime_blade": "elemental_blade", "weapon_rime_dagger": "rime_dagger", "ice_dagger": "rime_dagger",
	"stim": "hp_stim_pack", "stim_pack": "hp_stim_pack", "potion": "hp_stim_pack", "find_me_note": "world_pickup",
	"note": "world_pickup", "chip": "data_chip", "data_chips": "data_chip",
}

## clip name -> {name, kind ("native" | "baked" | "procedural"), source, path, length, pack, source_clip}
var clip_index: Dictionary = {}
## Model files seen under the search paths: [{path, clips: PackedStringArray (deep scan only)}]
var model_files: Array[Dictionary] = []
## Sprite sheets / 2D frames seen under the search paths.
var sprite_files: PackedStringArray = PackedStringArray()
## item id -> match (see match_item()).
var matches: Dictionary = {}
var _by_id: Dictionary = {}
var _logged: Dictionary = {}
var _scanned_dirs: PackedStringArray = PackedStringArray()

func _init() -> void:
	for row in CATALOG:
		_by_id[String(row["id"])] = row

# ---------------------------------------------------------------- index

## Scans the search paths, adds the clips of `anim_player` (the character's own), matches every catalog item and, with
## auto_bind_matched_animations, binds the baked clips to that player. Returns the number of clips found.
func build_index(anim_player: AnimationPlayer = null) -> int:
	clip_index.clear()
	model_files.clear()
	sprite_files = PackedStringArray()
	_scanned_dirs = PackedStringArray()
	_logged.clear()
	for clip_name: String in PROCEDURAL_CLIPS:
		var script_path := String(PROCEDURAL_CLIPS[clip_name])
		if ResourceLoader.exists(script_path):
			clip_index[clip_name] = {"name": clip_name, "kind": "procedural", "source": script_path.get_file(), "path": script_path, "length": 0.0, "pack": "code-driven layer", "source_clip": ""}
	if anim_player != null and is_instance_valid(anim_player):
		index_animation_player(anim_player)
	for dir_path in animation_search_paths:
		_scan_dir(String(dir_path), 0)
	match_all()
	if auto_bind_matched_animations and anim_player != null and is_instance_valid(anim_player):
		bind_to(anim_player)
	index_built.emit(clip_index.size())
	return clip_index.size()

## Adds the clips an AnimationPlayer already has (Space Nomad's native set). Library clips ("lib/clip") are skipped.
func index_animation_player(anim_player: AnimationPlayer, label: String = "") -> void:
	if anim_player == null or not is_instance_valid(anim_player):
		return
	var src := label
	if src == "":
		var owner_node := anim_player.owner if anim_player.owner != null else anim_player.get_parent()
		src = String(owner_node.scene_file_path).get_file() if owner_node != null and owner_node.scene_file_path != "" else "the character's AnimationPlayer"
	for clip_name in anim_player.get_animation_list():
		var key := String(clip_name)
		if key.contains("/"):
			continue
		var anim := anim_player.get_animation(clip_name)
		clip_index[key] = {"name": key, "kind": "native", "source": src, "path": "", "length": anim.length if anim != null else 0.0, "pack": "Space Nomad model", "source_clip": key}

func _scan_dir(dir_path: String, depth: int) -> void:
	if depth > scan_max_depth or dir_path in _scanned_dirs:
		return
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return # a search path that does not exist is simply skipped
	_scanned_dirs.append(dir_path)
	for sub in dir.get_directories():
		if sub in scan_skip_folders or sub.begins_with("."):
			continue
		_scan_dir(dir_path.path_join(sub), depth + 1)
	for file_name in dir.get_files():
		var f := String(file_name)
		# Exported builds list "<file>.remap" / "<file>.import" instead of the file itself.
		f = f.trim_suffix(".remap")
		var ext := f.get_extension().to_lower()
		var path := dir_path.path_join(f)
		match ext:
			"res", "tres", "anim":
				_index_resource(path)
			"glb", "gltf", "fbx":
				_index_model(path)
			"png", "webp":
				var low := f.to_lower()
				if low.contains("sheet") or low.contains("sprite") or low.contains("_anim"):
					if not path in sprite_files:
						sprite_files.append(path)

func _index_resource(path: String) -> void:
	if not ResourceLoader.exists(path):
		return
	var res: Resource = load(path)
	if res is Animation:
		_add_baked(path.get_file().get_basename(), res as Animation, path)
	elif res is AnimationLibrary:
		var lib := res as AnimationLibrary
		for clip_name in lib.get_animation_list():
			_add_baked(String(clip_name), lib.get_animation(clip_name), path)

func _add_baked(clip_name: String, anim: Animation, path: String) -> void:
	if anim == null or clip_index.has(clip_name):
		return # native clips and earlier search paths win
	clip_index[clip_name] = {
		"name": clip_name, "kind": "baked", "source": String(anim.get_meta("source", path.get_file())), "path": path,
		"length": anim.length, "pack": String(anim.get_meta("pack", "project file")), "source_clip": String(anim.get_meta("source_clip", clip_name)),
	}

func _index_model(path: String) -> void:
	for row in model_files:
		if row["path"] == path:
			return
	var clips := PackedStringArray()
	if deep_scan_model_files and ResourceLoader.exists(path):
		var ps := load(path) as PackedScene
		if ps != null:
			var inst := ps.instantiate()
			var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if ap != null:
				for clip_name in ap.get_animation_list():
					clips.append(String(clip_name))
			inst.free()
	model_files.append({"path": path, "clips": clips})

# ---------------------------------------------------------------- matching

## Catalog id for anything an item may be called: a catalog id, a display name, an inventory id ("weapon_ember_blade_123"),
## or an item Dictionary with "id" / "name" / "type". "" when it is not known.
func resolve_item_id(item: Variant) -> String:
	var raw := ""
	if item is Dictionary:
		var d := item as Dictionary
		if String(d.get("type", "")) == "armor":
			return "armor"
		if String(d.get("type", "")) == "stim":
			return "hp_stim_pack"
		raw = String(d.get("id", d.get("name", "")))
		if raw == "":
			return ""
	elif item is String or item is StringName:
		raw = String(item)
	else:
		return ""
	var key := raw.strip_edges().to_lower().replace(" / ", "_").replace("/", "_").replace(" ", "_").replace("-", "_")
	if _by_id.has(key):
		return key
	if ALIASES.has(key):
		return String(ALIASES[key])
	if key.begins_with("armor_"):
		return "armor"
	if key.begins_with("hp_stim_pack"):
		return "hp_stim_pack"
	for alias: String in ALIASES:
		if key.begins_with(alias):
			return String(ALIASES[alias])
	for row in CATALOG:
		if String(row["name"]).to_lower().replace(" ", "_").begins_with(key):
			return String(row["id"])
	for id: String in _by_id:
		if key.begins_with(id) or key.trim_prefix("weapon_").begins_with(id):
			return id
	return ""

func catalog_row(item: Variant) -> Dictionary:
	return _by_id.get(resolve_item_id(item), {})

func match_all() -> Dictionary:
	matches.clear()
	for row in CATALOG:
		matches[String(row["id"])] = match_item(String(row["id"]))
	return matches

## Best available clip for one item. Always returns a Dictionary (never null):
##   {id, status, clip, speed, hit_point, kind, source, pack, source_clip, length, choice (0 = first choice), wants, extra}
## status is "matched", "stand-in", "generic", "none needed" or "missing"; clip is "" for the last two.
func match_item(item: Variant) -> Dictionary:
	var id := resolve_item_id(item)
	var out := {"id": id, "status": "missing", "clip": "", "speed": 1.0, "hit_point": 0.5, "kind": "", "source": "", "pack": "",
		"source_clip": "", "length": 0.0, "choice": -1, "wants": "", "extra": {}}
	if id == "":
		return out
	var row: Dictionary = _by_id[id]
	out["wants"] = String(row.get("wants", ""))
	if row.has("no_anim"):
		out["status"] = "none needed"
		out["wants"] = String(row["no_anim"])
		return out
	var choices: Array = row.get("clips", [])
	for i in choices.size():
		var c: Array = choices[i]
		var clip_name := String(c[0])
		if clip_index.has(clip_name):
			_fill(out, clip_name, float(c[1]), float(c[2]), i)
			out["status"] = "matched" if i == 0 and bool(row.get("dedicated", true)) else "stand-in"
			break
	if out["clip"] == "" and fallback_to_generic_archetype_anim:
		for g: String in ARCHETYPE_GENERIC.get(String(row.get("archetype", "")), []):
			if clip_index.has(g):
				_fill(out, g, 1.0, 0.5, -1)
				out["status"] = "generic"
				break
	var extra_in: Dictionary = row.get("extra", {})
	var extra_out := {}
	for role: String in extra_in:
		if clip_index.has(String(extra_in[role])):
			extra_out[role] = String(extra_in[role])
	out["extra"] = extra_out
	return out

func _fill(out: Dictionary, clip_name: String, speed: float, hit_point: float, choice: int) -> void:
	var info: Dictionary = clip_index[clip_name]
	out["clip"] = clip_name
	out["speed"] = speed
	out["hit_point"] = hit_point
	out["kind"] = info["kind"]
	out["source"] = info["source"]
	out["pack"] = info["pack"]
	out["source_clip"] = info["source_clip"]
	out["length"] = info["length"]
	out["choice"] = choice

func get_match(item: Variant) -> Dictionary:
	var id := resolve_item_id(item)
	if id != "" and matches.has(id):
		return matches[id]
	return match_item(item)

# ---------------------------------------------------------------- binding / playing

## Adds every baked clip that a catalog item uses to `anim_player` under bound_library_name. A clip whose tracks do not
## fit this character's skeleton is skipped. Returns how many clips are bound afterwards.
func bind_to(anim_player: AnimationPlayer) -> int:
	if anim_player == null or not is_instance_valid(anim_player):
		return 0
	var lib: AnimationLibrary = null
	if anim_player.has_animation_library(bound_library_name):
		lib = anim_player.get_animation_library(bound_library_name)
	else:
		lib = AnimationLibrary.new()
		anim_player.add_animation_library(bound_library_name, lib)
	var wanted := {}
	for id: String in matches:
		var m: Dictionary = matches[id]
		if String(m["clip"]) != "":
			wanted[String(m["clip"])] = true
		for role: String in (m["extra"] as Dictionary):
			wanted[String(m["extra"][role])] = true
	var root := anim_player.get_node_or_null(anim_player.root_node)
	for clip_name: String in wanted:
		var info: Dictionary = clip_index.get(clip_name, {})
		if String(info.get("kind", "")) != "baked" or lib.has_animation(clip_name):
			continue
		var anim: Animation = load(String(info["path"])) as Animation if ResourceLoader.exists(String(info["path"])) else null
		if anim == null and String(info["path"]).get_extension() != "":
			var maybe_lib: AnimationLibrary = load(String(info["path"])) as AnimationLibrary if ResourceLoader.exists(String(info["path"])) else null
			if maybe_lib != null and maybe_lib.has_animation(clip_name):
				anim = maybe_lib.get_animation(clip_name)
		if anim == null or not _fits(anim, root):
			continue
		lib.add_animation(clip_name, anim)
	return lib.get_animation_list().size()

## true when the clip's first bone track points at a bone this character has.
func _fits(anim: Animation, root: Node) -> bool:
	if root == null or anim.get_track_count() == 0:
		return false
	var path := anim.track_get_path(0)
	var node := root.get_node_or_null(NodePath(String(path.get_concatenated_names())))
	if node == null:
		return false
	if node is Skeleton3D and path.get_subname_count() > 0:
		return (node as Skeleton3D).find_bone(String(path.get_concatenated_subnames())) >= 0
	return true

## Name to hand to AnimationPlayer.play() for a matched clip ("" when it cannot be played on this player).
func playable_name(clip_name: String, anim_player: AnimationPlayer) -> StringName:
	if clip_name == "" or anim_player == null or not is_instance_valid(anim_player):
		return &""
	if anim_player.has_animation(clip_name):
		return StringName(clip_name)
	var bound := "%s/%s" % [bound_library_name, clip_name]
	if anim_player.has_animation(bound):
		return StringName(bound)
	return &""

## Plays the item's matched clip. `target` is the player (its play_action_clip() is used when it has one, so the
## attack lock and the blade's directional light keep working) or an AnimationPlayer. Returns the seconds the clip
## runs, or 0.0 when there is nothing to play: the caller should simply carry on (the attack / pick-up still happens).
func play_item_animation(item: Variant, target: Node, speed_multiplier: float = 1.0, role: String = "") -> float:
	var m := get_match(item)
	var clip_name := String(m.get("clip", ""))
	if role != "":
		clip_name = String((m.get("extra", {}) as Dictionary).get(role, ""))
	if clip_name == "":
		_note_missing(String(m.get("id", "")), item)
		return 0.0
	if target == null or not is_instance_valid(target):
		return 0.0
	var info: Dictionary = clip_index.get(clip_name, {})
	if String(info.get("kind", "")) == "procedural":
		return 0.0 # driven by its own script (stim_pack_use_animation.gd), not by an AnimationPlayer
	var ap := target as AnimationPlayer
	if ap == null:
		var from_prop: Variant = target.get("anim_player")
		ap = from_prop as AnimationPlayer if from_prop is AnimationPlayer else target.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var play_name := playable_name(clip_name, ap)
	if play_name == &"" and auto_bind_matched_animations and ap != null:
		bind_to(ap)
		play_name = playable_name(clip_name, ap)
	if play_name == &"":
		_note_missing(String(m.get("id", "")), item)
		return 0.0
	var speed := maxf(float(m.get("speed", 1.0)) * speed_multiplier, 0.05) if role == "" else maxf(speed_multiplier, 0.05)
	if target.has_method("play_action_clip"):
		return float(target.call("play_action_clip", play_name, speed))
	var anim := ap.get_animation(play_name)
	ap.play(play_name, 0.06, speed)
	return anim.length / speed if anim != null else 0.0

func _note_missing(id: String, item: Variant) -> void:
	var key := id if id != "" else str(item)
	if _logged.has(key):
		return
	_logged[key] = true
	item_animation_missing.emit(key)
	if log_missing_item_animations:
		print("[item_animation_matcher] no animation for '", key, "': skipped, nothing blocked")

# ---------------------------------------------------------------- report

func counts() -> Dictionary:
	var c := {"matched": 0, "stand-in": 0, "generic": 0, "none needed": 0, "missing": 0}
	for id: String in matches:
		var s := String(matches[id]["status"])
		c[s] = int(c.get(s, 0)) + 1
	return c

## The Item-to-Animation Audit Report, as Markdown.
func build_report() -> String:
	if matches.is_empty():
		match_all()
	var c := counts()
	var lines: PackedStringArray = PackedStringArray()
	lines.append("# Item-to-Animation Audit Report")
	lines.append("")
	lines.append("%d items checked: %d matched, %d stand-in, %d generic fallback, %d need no animation, %d missing." % [
		matches.size(), c["matched"], c["stand-in"], c["generic"], c["none needed"], c["missing"]])
	var kinds := {"native": 0, "baked": 0, "procedural": 0}
	for k: String in clip_index:
		kinds[String(clip_index[k]["kind"])] = int(kinds[String(clip_index[k]["kind"])]) + 1
	lines.append("%d clips indexed: %d native to Space Nomad, %d baked from asset packs, %d code-driven. %d model files and %d sprite sheets seen." % [
		clip_index.size(), kinds["native"], kinds["baked"], kinds["procedural"], model_files.size(), sprite_files.size()])
	var titles := {"melee": "Sheet 1: melee weapons", "ranged": "Sheet 2: thrown, ranged and ordnance", "game_weapon": "Weapons already in the game", "item": "Items"}
	for group: String in ["melee", "ranged", "game_weapon", "item"]:
		lines.append("")
		lines.append("## " + String(titles[group]))
		lines.append("")
		lines.append("| # | Item | Knockback | Clip | Speed | Source | Status |")
		lines.append("|---|---|---|---|---|---|---|")
		for row in CATALOG:
			if String(row["group"]) != group:
				continue
			var m: Dictionary = matches[String(row["id"])]
			var src := "-"
			if String(m["clip"]) != "":
				src = "%s (%s%s)" % [m["kind"], m["pack"], (", \"" + String(m["source_clip"]) + "\"") if String(m["kind"]) == "baked" else ""]
			lines.append("| %s | %s | %s | %s | %s | %s | %s |" % [
				str(row["no"]) if int(row["no"]) > 0 else "", row["name"], row["knockback"],
				String(m["clip"]) if String(m["clip"]) != "" else "-",
				("x%.2f" % float(m["speed"])) if String(m["clip"]) != "" else "-", src, m["status"]])
	lines.append("")
	lines.append("## Still missing a dedicated animation")
	lines.append("")
	var any := false
	for row in CATALOG:
		var m2: Dictionary = matches[String(row["id"])]
		if String(m2["status"]) in ["stand-in", "generic", "missing"]:
			any = true
			var using := ("plays `%s` for now" % m2["clip"]) if String(m2["clip"]) != "" else "plays nothing (attack / pick-up still works)"
			lines.append("- **%s**: %s. Wants: %s." % [row["name"], using, String(m2["wants"]) if String(m2["wants"]) != "" else "its own first-choice clip"])
	if not any:
		lines.append("- none")
	return "\n".join(lines)

## Writes the report next to the project (default user://item_animation_audit_report.md). Returns OK or an error code.
func save_report(path: String = "user://item_animation_audit_report.md") -> int:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(build_report())
	f.close()
	return OK
