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
		"name": "Space Nomad",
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
