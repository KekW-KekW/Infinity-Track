extends Control
## Offhand box on the HUD (Dec 18), built like the held-weapon box (weapon_hud.gd) and placed right next to it.
## Shows the grenade / explosive in the offhand (icon, rarity frame, stack count) with a small [G] key tag.
## An empty offhand shows a dim empty frame. health_hud.gd adds it.

const WeaponDrops := preload("res://scripts/weapon_drops.gd")
const ItemRarity := preload("res://scripts/item_rarity.gd")
const CharacterRoster := preload("res://scripts/character_roster.gd")
const INVENTORY_META_KEY := "infinity_train_inventory_state"

## Top-left of the box, measured from the screen's bottom-left corner. Default sits just right of the held-weapon box.
@export var box_offset: Vector2 = Vector2(546.0, -98.0)
## Box size in pixels (same as the held-weapon box).
@export var box_size: float = 76.0
## Frame colour when the item has no rarity, and when the slot is empty.
@export var frame_color: Color = Color(0.22, 1.0, 1.0, 0.9)
@export var empty_frame_color: Color = Color(0.22, 1.0, 1.0, 0.28)
## Hide the box while nothing is in the offhand.
@export var hide_when_empty: bool = false
## Text of the key tag in the box corner (the real binding is Player.offhand_swap_key).
@export var key_tag_text: String = "G"

## Purple flash on the box when the swap key is hit (works on an empty slot too).
@export var press_color: Color = Color(0.72, 0.25, 1.0, 1.0)
@export var press_flash_seconds: float = 0.45
## Key that triggers the flash (same as Player.offhand_swap_key).
@export var swap_key_name: String = "G"

var _press_left: float = 0.0
var _glow: ColorRect
var _font: Font
var _frame: ColorRect
var _icon: TextureRect
var _count: Label
var _tag: Label
var _last_icon: String = "?"

func setup(font: Font) -> void:
	_font = font

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	offset_left = box_offset.x
	offset_top = box_offset.y
	offset_right = box_offset.x + box_size + 40.0
	offset_bottom = box_offset.y + box_size + 18.0
	_glow = _rect(Vector2(-5, -5), Vector2(box_size + 10.0, box_size + 10.0), Color(press_color.r, press_color.g, press_color.b, 0.0))
	_frame = _rect(Vector2.ZERO, Vector2(box_size, box_size), frame_color)
	_rect(Vector2(3, 3), Vector2(box_size - 6.0, box_size - 6.0), Color(0.02, 0.05, 0.09, 0.95))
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
	_count = _label(Vector2(box_size + 6.0, box_size - 18.0), Vector2(34.0, 34.0), 22, Color(1.0, 0.85, 0.55))
	_count.add_theme_color_override("font_outline_color", Color(0.1, 0.04, 0.0))
	_tag = _label(Vector2(5.0, 3.0), Vector2(24.0, 18.0), 13, Color(0.7, 1.0, 1.0))
	_tag.text = key_tag_text
	_tag.add_theme_color_override("font_outline_color", Color(0.0, 0.05, 0.1))
	visible = not hide_when_empty

func _label(pos: Vector2, size: Vector2, font_size: int, col: Color) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = size
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font != null:
		l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_constant_override("outline_size", 5)
	add_child(l)
	return l

func _rect(pos: Vector2, size: Vector2, col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = size
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r

func _offhand() -> Dictionary:
	if not Engine.has_meta(INVENTORY_META_KEY):
		return {}
	var st: Variant = Engine.get_meta(INVENTORY_META_KEY)
	if not (st is Dictionary):
		return {}
	var o: Variant = (st as Dictionary).get("offhand", {})
	return o if o is Dictionary else {}

func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	var code := OS.find_keycode_from_string(swap_key_name.strip_edges().to_upper())
	if k.keycode == code or k.physical_keycode == code:
		_press_left = press_flash_seconds

## Blends the slot frame, glow and key tag toward purple while the flash runs.
func _apply_press_flash(base: Color) -> void:
	var t := clampf(_press_left / maxf(press_flash_seconds, 0.01), 0.0, 1.0)
	_frame.color = base.lerp(Color(press_color.r, press_color.g, press_color.b, 1.0), t)
	_glow.color = Color(press_color.r, press_color.g, press_color.b, 0.55 * t)
	_tag.add_theme_color_override("font_color", Color(0.7, 1.0, 1.0).lerp(press_color, t))

func _process(_delta: float) -> void:
	_press_left = maxf(_press_left - _delta, 0.0)
	var it := _offhand()
	var empty := it.is_empty() or str(it.get("id", "")) == ""
	visible = not (empty and hide_when_empty)
	if empty:
		_apply_press_flash(empty_frame_color)
		_icon.texture = null
		_last_icon = "?"
		_count.visible = false
		return
	var path := str(it.get("icon_path", ""))
	if path != _last_icon:
		_last_icon = path
		_icon.texture = CharacterRoster.load_texture(path) if path != "" else null
	_apply_press_flash(ItemRarity.outline_color(int(it["rarity"])) if it.has("rarity") else frame_color)
	if WeaponDrops.is_stackable(it):
		_count.text = str(WeaponDrops.count_of(it))
		_count.visible = true
	else:
		_count.visible = false
