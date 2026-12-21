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
		# Portrait art (white studio background is keyed out in the UI shader)
		"portrait_path": "res://assets/characters/armored_astronaut_portrait.png",
		# Crop of the 2048x2048 source framing the full-body character
		"portrait_region": Rect2(600, 330, 860, 1450),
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
		"name": "Arrow Head",
		"age": 20,
		"portrait_path": "res://assets/characters/armored_astronaut_portrait.png",
		"portrait_region": Rect2(600, 330, 860, 1450),
		# Split-body neon palette (player.gd applies it to the body, character_select.gd to the portrait)
		"palette": {
			"half_a": Color(0.015, 0.16, 0.05), "glow_a": Color(0.0, 0.62, 0.2), "glow_a_strength": 1.6,
			"half_b": Color(0.012, 0.012, 0.016), "glow_b": Color(0.0, 0.0, 0.0), "glow_b_strength": 0.0,
			"seam": Color(0.1, 1.0, 0.35), "metal_a": 0.45, "metal_b": 0.2,
		},
		"starting_weapon": {
			"id": "bow",
			"archetype": "bow", "rarity": 0, "element": "",
			"name": "Bow",
			"icon_path": "res://assets/weapons/archetype_icons/bow.png",
		},
	},
	{
		# Dec 18: Zweihander class. Silver and black neon look. Spawns with a non-elemental Common Zweihander.
		"id": "zweihander_class",
		"name": "Train Runner",
		"age": 20,
		"portrait_path": "res://assets/characters/armored_astronaut_portrait.png",
		"portrait_region": Rect2(600, 330, 860, 1450),
		"palette": {
			"half_a": Color(0.78, 0.8, 0.86), "glow_a": Color(0.72, 0.82, 1.0), "glow_a_strength": 0.7,
			"half_b": Color(0.012, 0.012, 0.016), "glow_b": Color(0.0, 0.0, 0.0), "glow_b_strength": 0.0,
			"seam": Color(0.85, 0.92, 1.0), "metal_a": 0.9, "metal_b": 0.3,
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
		"name": "Merlin",
		"age": 20,
		"portrait_path": "res://assets/characters/armored_astronaut_portrait.png",
		"portrait_region": Rect2(600, 330, 860, 1450),
		"palette": {
			"half_a": Color(0.03, 0.14, 0.6), "glow_a": Color(0.05, 0.3, 0.9), "glow_a_strength": 0.55,
			"half_b": Color(0.012, 0.035, 0.18), "glow_b": Color(0.03, 0.12, 0.5), "glow_b_strength": 0.25,
			"seam": Color(0.35, 0.7, 1.0), "metal_a": 0.5, "metal_b": 0.4,
		},
		# Blue pointed wizard hat worn on the head (player.gd builds it; tunable sizes below)
		"hat": {"color": Color(0.05, 0.22, 0.85), "glow": Color(0.1, 0.45, 1.0), "height": 0.3, "radius": 0.1, "brim_radius": 0.16, "tilt_back_deg": 10.0, "offset": Vector3(0.0, 0.94, -0.008)},
		"starting_weapon": {
			"id": "fire_staff",
			"staff": "Fire",
			"name": "Fire Staff",
			"icon_path": "res://assets/spells/staff_fire.png",
		},
		# Offhand scroll stack (Fire scroll = the fireball spell); count is capped by SpellSystem.scroll_stack_max
		"starting_offhand": {"scroll": "fire", "count": 12},
	},
]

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
