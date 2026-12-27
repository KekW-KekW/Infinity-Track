extends RefCounted
## Playable character roster + selected-character state handoff.
##
## Add a new playable character by appending another dictionary to CHARACTERS
## with the same keys. The Character Select UI builds one card per entry, so no
## UI code needs to change.
##
## Usage from any script:
##   const CharacterRoster := preload("res://scripts/character_roster.gd")
##   var profile: Dictionary = CharacterRoster.get_selected_character()

const SELECTED_META_KEY := "infinity_train_selected_character"

const CHARACTERS: Array[Dictionary] = [
	{
		"id": "armored_astronaut",
		"name": "Nomad",
		"age": 20,
		# Dec 21: class stats shown on Character Select (hp / overcharge / starting_chips) + the starting Weapon Specialization "+1":
		# stamina_reduction = Over Charge cut per normal AND charged attack, damage_mult = x damage on Rare/Epic/Legend versions.
		"hp": 100.0,
		"overcharge": 80.0,
		"starting_chips": 45,
		"specialization": {"id": "small", "label": "SMALL WEAPONS +2", "desc": "Laser Blade, Cleaver, Tonfa, Nunchaku, Claws", "stamina_reduction": 2.0, "damage_mult": 1.75},
		# Dec 20: class portrait (black background, shown as it is) + the matching 3D look (class_gear.gd builds the outfit)
		"portrait_path": "res://assets/ui/class_portrait_space_nomad.jpg",
		"portrait_plain": true,
		"look": {
			"kit": "nomad",
			# Dec 21: near-black armour with a little shine; head_scale = size of the head / helmet (1.0 = the model's own)
			"plate": Color(0.075, 0.075, 0.085), "suit": Color(0.03, 0.03, 0.032), "plate_metal": 0.9, "plate_rough": 0.26,
			"head_scale": 0.7,
			"led_a": Color(1.0, 0.45, 0.08), "led_b": Color(1.0, 0.45, 0.08), "led_strength": 2.4,
			"visor": Color(1.0, 0.62, 0.08), "cloth": Color(0.34, 0.26, 0.17),
		},
		"starting_weapon": {
			"id": "laser_light_blade",
			"name": "Laser Light Blade",
			"icon_path": "res://assets/weapons/laser_light_blade.jpg",
			# AutoSprite asset "Laser Light Blade"
			"autosprite_asset_id": "cmxe1lxxh000hw0labbba8u5i",
		},
	},
	{
		# Dec 18: Bow class. Half black, half neon dark green. Spawns with a Common Bow and 30 arrows.
		"id": "bow_class",
		"unlocked": false, # Dec 22: starts locked on Character Select (cheat UNLOCK ALL CLASSES opens it)
		"unlock_flag": "run_completed", # Dec 24: opens when a run is completed (the You fight is won)
		"lock_reason": "Complete a Run",
		"name": "Arrow Head",
		"age": 20,
		# Dec 21: class stats shown on Character Select (hp / overcharge / starting_chips) + the starting Weapon Specialization "+1":
		# stamina_reduction = Over Charge cut per normal AND charged attack, damage_mult = x damage on Rare/Epic/Legend versions.
		"hp": 80.0,
		"overcharge": 130.0,
		"starting_chips": 90,
		"specialization": {"id": "bow_thrown", "label": "BOW & THROWN +2", "desc": "Bow, Whip, Kusarigama, Harpoon, Boomerang, thrown weapons (not Caltrops)", "stamina_reduction": 2.0, "damage_mult": 1.75},
		# Dec 20: class portrait (black background, shown as it is)
		"portrait_path": "res://assets/ui/class_portrait_bow.jpg",
		"portrait_plain": true,
		# Dec 20: green ranger look (body repaint + outfit built by class_gear.gd; replaces the split neon palette)
		"look": {
			"kit": "ranger", "head_scale": 0.7,
			"plate": Color(0.33, 0.47, 0.35), "suit": Color(0.05, 0.055, 0.05), "plate_metal": 0.45, "plate_rough": 0.55,
			"led_a": Color(0.25, 0.95, 1.0), "led_b": Color(0.25, 0.95, 1.0), "led_strength": 2.2,
			"visor": Color(0.25, 0.95, 1.0), "cloth": Color(0.17, 0.22, 0.12), "fletch": Color(1.0, 0.5, 0.88),
		},
		"starting_weapon": {
			"id": "bow",
			"archetype": "bow", "rarity": 0, "element": "",
			"name": "Bow",
			"icon_path": "res://assets/weapons/archetype_icons/bow.png",
		},
		# Dec 21: spare bag item (Common Cleaver)
		"starting_items": [{"archetype": "cleaver", "rarity": 0, "element": ""}],
	},
	{
		# Dec 18: Zweihander class. Silver and black neon look. Spawns with a non-elemental Common Zweihander.
		"id": "zweihander_class",
		"unlocked": false, # Dec 22: starts locked on Character Select (cheat UNLOCK ALL CLASSES opens it)
		"unlock_flag": "boss_route1", # Dec 24: opens when a Route 1 Boss Car is cleared
		"lock_reason": "Defeat a Route 1 BOSS",
		"name": "Zweigief",
		"age": 20,
		# Dec 21: class stats shown on Character Select (hp / overcharge / starting_chips) + the starting Weapon Specialization "+1":
		# stamina_reduction = Over Charge cut per normal AND charged attack, damage_mult = x damage on Rare/Epic/Legend versions.
		"hp": 140.0,
		"overcharge": 100.0,
		"starting_chips": 30,
		"specialization": {"id": "heavy", "label": "HEAVY WEAPONS +1", "desc": "Tier 3 & 4 melee, Chainsaw", "stamina_reduction": 1.0, "damage_mult": 1.75},
		# Dec 20: class portrait (black background, shown as it is)
		"portrait_path": "res://assets/ui/class_portrait_zweihander.jpg",
		"portrait_plain": true,
		# Dec 20: heavy knight-trooper look (led_a = right side cyan, led_b = left side magenta)
		"look": {
			"kit": "knight",
			"plate": Color(0.42, 0.44, 0.47), "suit": Color(0.09, 0.085, 0.075), "plate_metal": 0.8, "plate_rough": 0.45,
			"led_a": Color(0.25, 0.9, 1.0), "led_b": Color(1.0, 0.25, 0.9), "led_strength": 2.4,
			"cloth": Color(0.2, 0.2, 0.17),
		},
		"starting_weapon": {
			"id": "zweihander",
			"archetype": "zweihander", "rarity": 0, "element": "",
			"name": "Zweihander",
			"icon_path": "res://assets/weapons/archetype_icons/zweihander.png",
		},
	},
	{
		# Dec 18: Wizard class. Fire Staff in hand plus a full offhand stack of Fire scrolls (fireball spells). Dec 18: blue palette + pointed hat.
		"id": "wizard_class",
		"unlocked": false, # Dec 22: starts locked on Character Select (cheat UNLOCK ALL CLASSES opens it)
		"unlock_flag": "minibosses", # Dec 24: opens after miniboss_unlock_count minibosses are defeated (counted per save profile)
		"lock_reason": "Defeat 2 Minibosses",
		"name": "Merlin",
		"age": 20,
		# Dec 21: class stats shown on Character Select (hp / overcharge / starting_chips) + the starting Weapon Specialization "+1":
		# stamina_reduction = Over Charge cut per normal AND charged attack, damage_mult = x damage on Rare/Epic/Legend versions.
		"hp": 70.0,
		"overcharge": 70.0,
		"starting_chips": 60,
		"specialization": {"id": "staves_scrolls", "label": "STAVES & SCROLLS +2", "desc": "All Staves and Scrolls", "stamina_reduction": 2.0, "damage_mult": 1.9},
		# Dec 20: class portrait (black background, shown as it is)
		"portrait_path": "res://assets/ui/class_portrait_mage.jpg",
		"portrait_plain": true,
		# Dec 20: arcane technomancer look (hood, faceless helmet, circuit cloak, rune vials; replaces the blue palette + pointed hat)
		"look": {
			"kit": "mage", "head_scale": 0.7,
			"plate": Color(0.15, 0.14, 0.16), "suit": Color(0.05, 0.05, 0.058), "plate_metal": 0.6, "plate_rough": 0.5,
			"led_a": Color(1.0, 0.5, 0.1), "led_b": Color(1.0, 0.5, 0.1), "led_strength": 2.0,
			"visor": Color(1.0, 0.5, 0.1), "hood": Color(0.15, 0.14, 0.16), "cloth": Color(0.25, 0.13, 0.38), "circuit": Color(0.78, 0.55, 1.0),
		},
		"starting_weapon": {
			"id": "fire_staff",
			"staff": "Fire",
			"name": "Fire Staff",
			"icon_path": "res://assets/spells/staff_fire.png",
		},
		# Offhand scroll stack (Fire scroll = the fireball spell); count is capped by SpellSystem.scroll_stack_max
		"starting_offhand": {"scroll": "fire", "count": 12},
		# Dec 26: the only other scroll the Fire Staff accepts is Electricity (its sister staff): 2 full stacks of 3 in the bag
		"starting_extra_scrolls": [{"scroll": "electricity", "count": 6}],
		# Dec 21: spare bag item (Common Cleaver)
		"starting_items": [{"archetype": "cleaver", "rarity": 0, "element": ""}],
	},
	{
		# Dec 22: Parkour class (shown as "Train Runner" since Dec 24). Melee throwables only (no grenades, explosives or Caltrops), one full stack of each.
		"id": "parkour_class",
		"unlocked": false, # starts locked on Character Select like the other extra classes (cheat UNLOCK ALL CLASSES opens it)
		"unlock_flag": "final_route", # Dec 24: opens when the final route (route 3) is reached
		"lock_reason": "Get to the FINAL ROUTE",
		"name": "Train Runner",
		"age": 20,
		"hp": 75.0,
		"overcharge": 140.0,
		"starting_chips": 120,
		# Dec 22: class perks. move_speed_mult = walk/run speed, thrown_speed_mult = throw rate + throw animation of the melee throwables (never grenades)
		"move_speed_mult": 1.15,
		"thrown_speed_mult": 1.7,
		"specialization": {"id": "thrown", "label": "THROWN ITEMS +1", "desc": "Throwing Knife, Dart, Shuriken, Kunai, Tomahawk, Javelin, Pilum, Chakram, Bolas, Throwing Club | +15% move speed | 1.7x throw speed", "stamina_reduction": 1.0, "damage_mult": 1.75},
		"portrait_path": "res://assets/ui/class_portrait_speedy.png",
		"portrait_plain": true,
		# Cyber-oni mask, techwear jacket, scarf, carabiner and sneakers are built by class_gear.gd (kit "parkour")
		"look": {
			"kit": "parkour",
			"plate": Color(0.1, 0.105, 0.115), "suit": Color(0.035, 0.037, 0.042), "plate_metal": 0.25, "plate_rough": 0.62,
			"led_a": Color(0.2, 0.95, 1.0), "led_b": Color(1.0, 0.2, 0.75), "led_strength": 1.0,
			"visor": Color(0.2, 0.95, 1.0), "cloth": Color(0.46, 0.36, 0.2), "mask": Color(0.33, 0.34, 0.37), "hair": Color(0.045, 0.04, 0.045),
		},
		"starting_weapon": {
			"id": "throwing_knife",
			"archetype": "throwing_knife", "rarity": 0, "element": "", "count": 10,
			"name": "Throwing Knife",
			"icon_path": "res://assets/weapons/archetype_icons/throwing_knife.png",
		},
		# one full stack of every other melee throwable goes in the bag
		"starting_items": [{"archetype": "dart", "rarity": 0, "element": "", "count": 10},
			{"archetype": "shuriken", "rarity": 0, "element": "", "count": 10},
			{"archetype": "kunai", "rarity": 0, "element": "", "count": 10},
			{"archetype": "tomahawk", "rarity": 0, "element": "", "count": 5},
			{"archetype": "chakram", "rarity": 0, "element": "", "count": 5},
			{"archetype": "pilum", "rarity": 0, "element": "", "count": 5},
			{"archetype": "javelin", "rarity": 0, "element": "", "count": 3},
			{"archetype": "throwing_club", "rarity": 0, "element": "", "count": 3},
			{"archetype": "bolas", "rarity": 0, "element": "", "count": 3}],
	},
	{
		# Dec 22: Marine class. Woodland-camo trooper; opens after the game has been beaten once on the active save profile.
		"id": "marine_class",
		"unlocked": false,
		"unlock_flag": "reached_you", # Dec 24: opens when the final boss "You" car is entered (the win is no longer needed)
		"lock_reason": "Approach HIM.",
		"name": "JarHead",
		"age": 20,
		"hp": 110.0,
		"overcharge": 90.0,
		"starting_chips": 50,
		"specialization": {"id": "guns", "label": "GUNS +2", "desc": "Pistol, Six-Shooter, Machine Gun, Shotgun, Sniper Rifle, Grenade Launcher", "stamina_reduction": 2.0, "damage_mult": 1.75},
		"portrait_path": "res://assets/ui/class_portrait_marine.jpg",
		"portrait_plain": true,
		# camo = woodland camouflage over the suit (camo_a..camo_d = its four colours, camo_scale = blotch size)
		"look": {
			"kit": "marine", "head_scale": 0.7,
			"plate": Color(0.24, 0.26, 0.15), "suit": Color(0.14, 0.16, 0.09), "plate_metal": 0.12, "plate_rough": 0.74,
			"camo": 1.0, "camo_scale": 46.0,
			"led_a": Color(1.0, 0.5, 0.08), "led_b": Color(1.0, 0.5, 0.08), "led_strength": 1.6,
			"visor": Color(0.2, 0.9, 1.0), "tac_led": Color(0.2, 0.75, 1.0), "cloth": Color(0.21, 0.2, 0.1), "skin": Color(0.6, 0.43, 0.33),
		},
		"starting_weapon": {
			"id": "pistol",
			"archetype": "pistol", "rarity": 0, "element": "",
			"name": "Pistol",
			"icon_path": "res://assets/weapons/archetype_icons/pistol.png",
		},
		# The other three starter guns go in the bag; every starter gun carries this share of its full ammo.
		"starting_items": [{"archetype": "machine_gun", "rarity": 0, "element": ""}, {"archetype": "shotgun", "rarity": 0, "element": ""}, {"archetype": "sniper_rifle", "rarity": 0, "element": ""}],
		"starting_ammo_fraction": 0.5,
	},
]

## Dec 21: the selected class's starting Weapon Specialization ({} when none is selected).
static func get_selected_specialization() -> Dictionary:
	var sp: Variant = get_selected_character().get("specialization", {})
	return sp if sp is Dictionary else {}

## Dec 22: classes with "unlocked": false are locked on Character Select. The UNLOCK ALL CLASSES cheat flips this.
static var unlock_all_classes: bool = false

static func is_unlocked(c: Dictionary) -> bool:
	if unlock_all_classes or bool(c.get("unlocked", true)):
		return true
	var flag := str(c.get("unlock_flag", ""))
	return flag != "" and has_unlock(flag)

## Dec 22: "beaten the game once" flag, kept per save profile (Save 1 / 2 / 3) in its own small file.
const WIN_SAVE_PATH := "user://class_unlocks.cfg"
const DataChips := preload("res://scripts/data_chips.gd") # active_slot = the save profile in use

## Dec 24: per-save-profile unlock flags (same cfg file, section slot_<n>). Old "game_beaten" saves still count for the flags a win implies.
static var miniboss_unlock_count: int = 2 # minibosses to defeat for the Merlin unlock
const WIN_IMPLIES: PackedStringArray = ["run_completed", "reached_you", "boss_route1", "final_route"]

static func has_unlock(flag: String) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(WIN_SAVE_PATH) != OK:
		return false
	var sec := "slot_%d" % DataChips.active_slot
	if bool(cfg.get_value(sec, "unlock_" + flag, false)):
		return true
	return WIN_IMPLIES.has(flag) and bool(cfg.get_value(sec, "game_beaten", false))

static func mark_unlock(flag: String) -> void:
	if has_unlock(flag):
		return
	var cfg := ConfigFile.new()
	cfg.load(WIN_SAVE_PATH)
	cfg.set_value("slot_%d" % DataChips.active_slot, "unlock_" + flag, true)
	cfg.save(WIN_SAVE_PATH)

## Persistent per-slot miniboss counter; opens the "minibosses" unlock (Merlin) at miniboss_unlock_count.
static func note_miniboss_defeated() -> void:
	var cfg := ConfigFile.new()
	cfg.load(WIN_SAVE_PATH)
	var sec := "slot_%d" % DataChips.active_slot
	var n := int(cfg.get_value(sec, "minibosses_defeated", 0)) + 1
	cfg.set_value(sec, "minibosses_defeated", n)
	if n >= miniboss_unlock_count:
		cfg.set_value(sec, "unlock_minibosses", true)
	cfg.save(WIN_SAVE_PATH)

static func is_game_beaten() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(WIN_SAVE_PATH) != OK:
		return false
	return bool(cfg.get_value("slot_%d" % DataChips.active_slot, "game_beaten", false))

## Called when a run is won (RunManager, the You fight): opens Arrow Head ("run_completed") on the active save profile.
static func mark_game_beaten() -> void:
	var cfg := ConfigFile.new()
	cfg.load(WIN_SAVE_PATH)
	cfg.set_value("slot_%d" % DataChips.active_slot, "game_beaten", true)
	cfg.set_value("slot_%d" % DataChips.active_slot, "unlock_run_completed", true)
	cfg.save(WIN_SAVE_PATH)

static func get_characters() -> Array[Dictionary]:
	return CHARACTERS

static func get_character_by_id(character_id: String) -> Dictionary:
	for c in CHARACTERS:
		if str(c.get("id", "")) == character_id:
			return c
	return {}

## Locks the chosen character's data into the persistent player state
## (survives scene changes, e.g. hub <-> level round trips).
static func set_selected_character(profile: Dictionary) -> void:
	Engine.set_meta(SELECTED_META_KEY, profile.duplicate(true))

static func has_selected_character() -> bool:
	return Engine.has_meta(SELECTED_META_KEY)

static func get_selected_character() -> Dictionary:
	if Engine.has_meta(SELECTED_META_KEY):
		return Engine.get_meta(SELECTED_META_KEY)
	return {}

## Loads an image as a Texture2D. Falls back to reading raw bytes when the file
## hasn't been imported by the editor yet (same pattern as the MP3 fallback).
## Shared split-body neon shader (left half palette A, right half palette B). Used on the 3D body and the select portrait.
const SPLIT_SHADER := """shader_type spatial;
render_mode cull_back;
uniform sampler2D base_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_tex = false;
uniform vec3 half_a : source_color = vec3(0.0, 0.2, 0.06);
uniform vec3 half_b : source_color = vec3(0.01);
uniform vec3 glow_a : source_color = vec3(0.0, 0.6, 0.2);
uniform vec3 glow_b : source_color = vec3(0.0);
uniform vec3 seam : source_color = vec3(0.1, 1.0, 0.3);
uniform float glow_a_strength = 1.5;
uniform float glow_b_strength = 0.0;
uniform float metal_a = 0.4;
uniform float metal_b = 0.2;
uniform float seam_width = 0.012;
uniform float detail_mix = 0.75;
varying float lx;
void vertex() { lx = VERTEX.x; }
void fragment() {
	float side = smoothstep(-0.006, 0.006, lx);
	vec3 detail = vec3(1.0);
	if (has_tex) {
		vec3 t = texture(base_tex, UV).rgb;
		detail = mix(vec3(1.0), vec3(dot(t, vec3(0.33, 0.34, 0.33)) * 1.8), detail_mix);
	}
	vec3 col = mix(half_a, half_b, side) * detail;
	float s = 1.0 - smoothstep(0.0, seam_width, abs(lx));
	ALBEDO = col;
	METALLIC = mix(metal_a, metal_b, side);
	ROUGHNESS = 0.35;
	EMISSION = mix(glow_a * glow_a_strength, glow_b * glow_b_strength, side) * detail + seam * s * 1.3;
}
""";

static func make_split_material(palette: Dictionary, base_tex: Texture2D = null) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = SPLIT_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	for k in ["half_a", "half_b", "glow_a", "glow_b", "seam", "glow_a_strength", "glow_b_strength", "metal_a", "metal_b"]:
		if palette.has(k):
			m.set_shader_parameter(k, palette[k])
	if base_tex != null:
		m.set_shader_parameter("base_tex", base_tex)
		m.set_shader_parameter("has_tex", true)
	return m

static func load_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res
	if FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		var img := Image.new()
		var err := ERR_FILE_UNRECOGNIZED
		if bytes.size() >= 3 and bytes[0] == 0xFF and bytes[1] == 0xD8 and bytes[2] == 0xFF:
			err = img.load_jpg_from_buffer(bytes)
		elif bytes.size() >= 4 and bytes[0] == 0x89 and bytes[1] == 0x50:
			err = img.load_png_from_buffer(bytes)
		elif bytes.size() >= 12 and bytes[8] == 0x57 and bytes[9] == 0x45:
			err = img.load_webp_from_buffer(bytes)
		if err == OK:
			return ImageTexture.create_from_image(img)
	return null
