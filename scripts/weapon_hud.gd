extends Control
## Held-weapon box on the HUD (Dec 16): the icon of the weapon in Space Nomad's hand, at the bottom of the screen right
## beside the HP and OVER CHARGE bars (between their two rows). health_hud.gd adds it.
##   - Chainsaw: a black oil bar under the icon shows the fuel in the tank, and a small number beside it the spare cans
##     in reserve (1 or 0).
##   - Harpoon: the number shows the throws left.
## The frame takes the weapon's rarity colour. Nothing shows while no weapon is held.

const ChainsawFuel := preload("res://scripts/chainsaw_fuel.gd")
const WeaponDrops := preload("res://scripts/weapon_drops.gd")
const ItemRarity := preload("res://scripts/item_rarity.gd")
const CharacterRoster := preload("res://scripts/character_roster.gd")
const INVENTORY_META_KEY := "infinity_train_inventory_state"

## Top-left of the box, measured from the screen's bottom-left corner (x right, y up is negative).
@export var box_offset: Vector2 = Vector2(424.0, -98.0)
## Box size in pixels.
@export var box_size: float = 76.0
## Frame colour when the weapon has no rarity (the starting blade).
@export var frame_color: Color = Color(0.22, 1.0, 1.0, 0.9)
## Oil bar colours: the fuel itself, the empty track, and its rim.
@export var oil_color: Color = Color(0.02, 0.02, 0.02)
@export var oil_sheen_color: Color = Color(0.85, 0.5, 0.1)
@export var oil_track_color: Color = Color(0.32, 0.33, 0.35, 0.95)
@export var oil_rim_color: Color = Color(1.0, 0.6, 0.15, 0.95)

var _font: Font
var _frame: ColorRect
var _back: ColorRect
var _icon: TextureRect
var _oil_rim: ColorRect
var _oil_track: ColorRect
var _oil_fill: ColorRect
var _oil_sheen: ColorRect
var _count: Label
## Colour of the magazine count when the loaded magazine is empty.
@export var gun_empty_color: Color = Color(1.0, 0.32, 0.25)
var _last_icon: String = "?"
# grenade launcher: small icon of the loaded grenade on top of the box
var _loaded_back: Panel
var _loaded_icon: TextureRect
var _last_loaded: String = "?"

func setup(font: Font) -> void:
	_font = font

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	offset_left = box_offset.x
	offset_top = box_offset.y
	offset_right = box_offset.x + box_size + 40.0
	offset_bottom = box_offset.y + box_size + 18.0
	_frame = _rect(Vector2.ZERO, Vector2(box_size, box_size), frame_color)
	_back = _rect(Vector2(3, 3), Vector2(box_size - 6.0, box_size - 6.0), Color(0.02, 0.05, 0.09, 0.95))
	# Inner bevel lines so the box reads as a recessed slot, like the HUD bars.
	_rect(Vector2(3, 3), Vector2(box_size - 6.0, 2.0), Color(0.0, 0.0, 0.0, 0.6))
	_rect(Vector2(3, box_size - 5.0), Vector2(box_size - 6.0, 2.0), Color(0.3, 0.9, 1.0, 0.25))
	_icon = TextureRect.new()
	_icon.position = Vector2(7, 7)
	_icon.size = Vector2(box_size - 14.0, box_size - 14.0)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float white = smoothstep(0.86, 0.97, min(c.r, min(c.g, c.b)));
	COLOR = vec4(c.rgb, c.a * (1.0 - white));
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_icon.material = mat
	add_child(_icon)
	# Oil bar (chainsaw only), under the box.
	_oil_rim = _rect(Vector2(0, box_size + 4.0), Vector2(box_size, 12.0), oil_rim_color)
	_oil_track = _rect(Vector2(2, box_size + 6.0), Vector2(box_size - 4.0, 8.0), oil_track_color)
	_oil_fill = _rect(Vector2(2, box_size + 6.0), Vector2(box_size - 4.0, 8.0), oil_color)
	_oil_sheen = _rect(Vector2(2, box_size + 6.0), Vector2(box_size - 4.0, 2.0), Color(oil_sheen_color, 0.45))
	_count = Label.new()
	_count.position = Vector2(box_size + 6.0, box_size - 18.0)
	_count.size = Vector2(34.0, 34.0)
	_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font != null:
		_count.add_theme_font_override("font", _font)
	_count.add_theme_font_size_override("font_size", 22)
	_count.add_theme_color_override("font_color", Color(1.0, 0.85, 0.55))
	_count.add_theme_color_override("font_outline_color", Color(0.1, 0.04, 0.0))
	_count.add_theme_constant_override("outline_size", 5)
	add_child(_count)
	visible = false

func _rect(pos: Vector2, size: Vector2, col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = size
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r

func _equipped() -> Dictionary:
	if not Engine.has_meta(INVENTORY_META_KEY):
		return {}
	var st: Variant = Engine.get_meta(INVENTORY_META_KEY)
	if not (st is Dictionary):
		return {}
	var eq: Variant = (st as Dictionary).get("equipped_weapon", {})
	return eq if eq is Dictionary else {}

func _process(_delta: float) -> void:
	var eq := _equipped()
	if eq.is_empty() or str(eq.get("id", "")) == "":
		visible = false
		return
	visible = true
	var path := str(eq.get("icon_path", ""))
	if path != _last_icon:
		_last_icon = path
		# Same loader as the inventory: the archetype icons are plain PNGs (not imported), so load() can't read them.
		_icon.texture = CharacterRoster.load_texture(path) if path != "" else null
	_frame.color = ItemRarity.outline_color(int(eq["rarity"])) if eq.has("rarity") else frame_color
	var arch := str(eq.get("archetype", ""))
	var saw := arch == "chainsaw"
	for r in [_oil_rim, _oil_track, _oil_fill, _oil_sheen]:
		(r as Control).visible = saw
	_show_loaded(str(eq.get("loaded_icon", "")) if arch == "grenade_launcher" else "")
	if saw:
		var id := str(eq.get("id", ""))
		var f := ChainsawFuel.fraction(id)
		_oil_fill.size.x = (box_size - 4.0) * f
		_oil_sheen.size.x = _oil_fill.size.x
		_count.text = str(ChainsawFuel.reserve(id))
		_count.visible = true
	elif arch == "harpoon":
		_count.text = str(int(eq.get("uses_left", 5)))
		_count.visible = true
	elif arch == "grenade_launcher": # grenades of the loaded type left in the inventory
		var loaded := str(eq.get("loaded", ""))
		_count.text = str(WeaponDrops.explosive_total(loaded)) if loaded != "" else "-"
		_count.add_theme_color_override("font_color", gun_empty_color if loaded == "" or WeaponDrops.explosive_total(loaded) == 0 else Color(1.0, 0.85, 0.55))
		_count.visible = true
	elif not WeaponDrops.gun_of(eq).is_empty(): # magazine guns: loaded / reserve
		var g := WeaponDrops.gun_of(eq)
		_count.text = "%d/%d" % [int(g["mag"]), int(g["reserve"])]
		_count.add_theme_color_override("font_color", gun_empty_color if int(g["mag"]) == 0 else Color(1.0, 0.85, 0.55))
		_count.visible = true
	elif WeaponDrops.is_stackable(eq): # throwing weapons / explosives left in the stack
		_count.text = str(WeaponDrops.count_of(eq))
		_count.add_theme_color_override("font_color", Color(1.0, 0.85, 0.55))
		_count.visible = true
	elif WeaponDrops.ammo_of(eq) >= 0: # bow arrows (and any other ammo weapon)
		_count.text = str(WeaponDrops.ammo_of(eq))
		_count.add_theme_color_override("font_color", Color(1.0, 0.85, 0.55))
		_count.visible = true
	else:
		_count.visible = false

## Small icon of the grenade the launcher is loaded with, sitting on top of the box.
func _show_loaded(path: String) -> void:
	if path == "" and _loaded_back == null:
		return
	if _loaded_back == null:
		_loaded_back = Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.03, 0.02, 0.08, 0.9)
		sb.border_color = Color(1.0, 0.55, 0.15, 0.95)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(5)
		_loaded_back.add_theme_stylebox_override("panel", sb)
		_loaded_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_loaded_back.size = Vector2(box_size * 0.42, box_size * 0.42)
		_loaded_back.position = Vector2(box_size * 0.29, -box_size * 0.42 - 4.0)
		add_child(_loaded_back)
		_loaded_icon = TextureRect.new()
		_loaded_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_loaded_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_loaded_icon.material = _icon.material
		_loaded_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_loaded_icon.position = Vector2(3, 3)
		_loaded_icon.size = _loaded_back.size - Vector2(6, 6)
		_loaded_back.add_child(_loaded_icon)
	_loaded_back.visible = path != ""
	if path != _last_loaded:
		_last_loaded = path
		_loaded_icon.texture = CharacterRoster.load_texture(path) if path != "" else null
