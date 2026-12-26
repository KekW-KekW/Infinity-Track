extends CanvasLayer
## Item Pickup Pop-Up Toast (autoload "ItemPickupPopup", res://scripts/item_pickup_popup.gd).
## Whenever a NEW item lands in Space Nomad's inventory (world pickups, chest / boss loot, shop purchases: anything that
## writes a new item into Engine meta "infinity_train_inventory_state") or a note is collected (Engine meta
## "infinity_train_collected_notes"), a toast slides in on the LEFT side of the screen: the item's icon in a
## rarity-colored square frame with the item's name in the project font (res://fonts/frosty_ui.tres), tinted by rarity
## (Common / Uncommon / Rare / Epic / Legendary colors from item_rarity.gd). It holds `pickup_popup_duration` seconds,
## fades out over `pickup_popup_fade_time`, then frees its slot. Several pickups stack downward; extras wait in a queue.
##
## This script only WATCHES that state. It never changes inventory, shop, pickup or note logic.
## Layer `pickup_popup_layer` (110) is above the HUD (20), Inventory [I] (24), Shop menu (40) and Esc overlay (100),
## and below the door cutscene (120), loading viewer (126) and pause menu (128). Everything is click-through
## (MOUSE_FILTER_IGNORE) and keeps running while the tree is paused.

const ItemRarity := preload("res://scripts/item_rarity.gd")
const CharacterRoster := preload("res://scripts/character_roster.gd")
const CheatState := preload("res://scripts/cheats.gd")

const FONT_PATH := "res://fonts/frosty_ui.tres"
const INVENTORY_META_KEY := "infinity_train_inventory_state"
const COLLECTED_NOTES_META := "infinity_train_collected_notes"
const ARMOR_SLOTS: Array[String] = ["head", "neck", "body", "wrist", "foot"]
const ARMOR_ICONS := {
	"head": "res://assets/ui/armor/helmet.png",
	"neck": "res://assets/ui/armor/necklace.png",
	"body": "res://assets/ui/armor/chest.png",
	"wrist": "res://assets/ui/armor/gauntlet.png",
	"foot": "res://assets/ui/armor/boot.png",
}

@export_group("Item Pickup Pop-Up")
## Seconds each pop-up stays fully visible before it starts fading.
@export var pickup_popup_duration: float = 4.0
## Seconds the fade-out takes.
@export var pickup_popup_fade_time: float = 0.5
## Distance (pixels, 1280x720 canvas) from the left screen edge.
@export var pickup_popup_left_offset: float = 36.0
## Top of the pop-up stack, relative to the vertical centre of the screen (negative = higher). -130 starts the stack
## at y 230: below the room-entry banners (115-215) and above the bottom-left HP / OVER CHARGE bars.
@export var pickup_popup_y_offset: float = -130.0
## Size multiplier for the whole pop-up (icon, frame and text).
@export var pickup_popup_scale: float = 1.0
## Most pop-ups on screen at once; further pickups queue until a slot frees.
@export var pickup_popup_max_visible: int = 4
## Gap (pixels) between stacked pop-ups.
@export var pickup_popup_spacing: float = 10.0
## CanvasLayer index (see the header comment for what sits above and below it).
@export var pickup_popup_layer: int = 110
## Icon frame size (pixels) and name font size, before pickup_popup_scale.
@export var pickup_popup_icon_size: float = 64.0
@export var pickup_popup_font_size: int = 26

const SLIDE_IN_TIME := 0.22
const SLIDE_IN_DISTANCE := 40.0
const NO_RARITY_COLOR := Color(0.78, 0.82, 0.86) # items without a rarity (starting weapon, notes) use the Common color

var _font: Font
var _root: Control
var _stack: VBoxContainer
var _queue: Array[Dictionary] = []
var _tex_cache: Dictionary = {}
## Item ids already in the inventory (never forgotten this session, so moving / dragging an item never re-toasts it).
var _seen_ids: Dictionary = {}
var _seeded := false
var _last_character := ""
var _seen_notes: Dictionary = {}

func _ready() -> void:
	layer = pickup_popup_layer
	process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font
	_build()
	# Baseline: whatever already exists at boot is not "new".
	for n in _current_notes():
		_seen_notes[n] = true
	_poll_inventory()

func _build() -> void:
	_root = Control.new()
	_root.name = "ItemPickupPopupRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_stack = VBoxContainer.new()
	_stack.name = "PopupStack"
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_stack)
	_apply_layout()

var _layout_key: Array = []

## Re-applies the exported layout values (cheap: only does work when one of them changed).
func _apply_layout() -> void:
	var key := [pickup_popup_layer, pickup_popup_left_offset, pickup_popup_y_offset, pickup_popup_scale, pickup_popup_spacing]
	if key == _layout_key:
		return
	_layout_key = key
	layer = pickup_popup_layer
	_stack.anchor_left = 0.0
	_stack.anchor_right = 0.0
	_stack.anchor_top = 0.5
	_stack.anchor_bottom = 0.5
	_stack.offset_left = pickup_popup_left_offset
	_stack.offset_top = pickup_popup_y_offset
	_stack.offset_right = pickup_popup_left_offset
	_stack.offset_bottom = pickup_popup_y_offset
	_stack.scale = Vector2.ONE * maxf(pickup_popup_scale, 0.1)
	_stack.add_theme_constant_override("separation", int(pickup_popup_spacing))

func _process(_delta: float) -> void:
	_apply_layout()
	_poll_inventory()
	_poll_notes()
	_drain_queue()

# ---------------------------------------------------------------- watching (read-only)

func _poll_inventory() -> void:
	if not Engine.has_meta(INVENTORY_META_KEY) or not (Engine.get_meta(INVENTORY_META_KEY) is Dictionary):
		_seeded = false # state cleared (new run / menu): the next state is a fresh baseline, not pickups
		return
	var st: Dictionary = Engine.get_meta(INVENTORY_META_KEY)
	var items := _collect_items(st)
	var character := str(st.get("character_id", ""))
	if not _seeded or character != _last_character or not _overlaps(items):
		# First look, character swap or a wholesale reset of the loadout: remember silently.
		_seeded = true
		_last_character = character
		for id in items:
			_seen_ids[id] = true
		return
	for id in items:
		if not _seen_ids.has(id):
			_seen_ids[id] = true
			show_item(items[id])

## id -> item for every item in the grid, armor slots and equipped weapon.
func _collect_items(st: Dictionary) -> Dictionary:
	var out := {}
	var grid: Variant = st.get("grid", [])
	if grid is Array:
		for it in (grid as Array):
			_add_item(out, it)
	var armor: Variant = st.get("armor", {})
	if armor is Dictionary:
		for s in ARMOR_SLOTS:
			_add_item(out, (armor as Dictionary).get(s, {}))
	_add_item(out, st.get("equipped_weapon", {}))
	var legacy: Variant = st.get("items", [])
	if legacy is Array:
		for it in (legacy as Array):
			_add_item(out, it)
	return out

func _add_item(out: Dictionary, it: Variant) -> void:
	if not (it is Dictionary) or (it as Dictionary).is_empty():
		return
	var d: Dictionary = it
	var id := str(d.get("id", ""))
	if id == "":
		id = "%s|%s|%s" % [d.get("name", ""), d.get("type", ""), d.get("slot", "")]
	if not out.has(id):
		out[id] = d

func _overlaps(items: Dictionary) -> bool:
	if items.is_empty():
		return true
	for id in items:
		if _seen_ids.has(id):
			return true
	return false

func _current_notes() -> Array:
	if Engine.has_meta(COLLECTED_NOTES_META) and Engine.get_meta(COLLECTED_NOTES_META) is Array:
		return Engine.get_meta(COLLECTED_NOTES_META)
	return []

func _poll_notes() -> void:
	for n in _current_notes():
		var note_id := str(n)
		if _seen_notes.has(note_id):
			continue
		_seen_notes[note_id] = true
		if _seen_ids.has(note_id):
			continue
		_seen_ids[note_id] = true # the inventory adds the note to its grid later under the same id: no second toast
		show_item({
			"id": note_id,
			"name": note_id.replace("_", " ").capitalize(),
			"type": "note",
			"icon_path": "res://assets/items/%s.png" % note_id,
		})

# ---------------------------------------------------------------- toasts

## Public: queue a pop-up for any item dictionary (name, icon_path, rarity, type, slot).
func show_item(item: Dictionary) -> void:
	_queue.append(item.duplicate(true))
	_drain_queue()

func _drain_queue() -> void:
	while not _queue.is_empty() and _live_count() < maxi(pickup_popup_max_visible, 1):
		_spawn_toast(_queue.pop_front())

func _live_count() -> int:
	var n := 0
	for c in _stack.get_children():
		if not c.is_queued_for_deletion():
			n += 1
	return n

func _spawn_toast(item: Dictionary) -> void:
	var col := _rarity_color(item)
	var icon_sz := pickup_popup_icon_size

	var slot := Control.new() # fixed-size slot in the VBox; the content slides inside it
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.custom_minimum_size = Vector2(icon_sz + 460.0, icon_sz + 8.0)
	slot.modulate.a = 0.0
	_stack.add_child(slot)

	var content := HBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 14)
	content.position = Vector2(-SLIDE_IN_DISTANCE, 4.0)
	slot.add_child(content)

	# Rarity-colored square frame with the icon.
	var frame := Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.custom_minimum_size = Vector2(icon_sz, icon_sz)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(col.r * 0.12, col.g * 0.12, col.b * 0.12, 0.92)
	sb.border_color = col
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(3)
	sb.shadow_color = Color(col.r, col.g, col.b, 0.55)
	sb.shadow_size = 10
	frame.add_theme_stylebox_override("panel", sb)
	content.add_child(frame)
	var tex := _tex_for(item)
	if tex != null:
		var tr := TextureRect.new()
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 6.0
		tr.offset_top = 6.0
		tr.offset_right = -6.0
		tr.offset_bottom = -6.0
		frame.add_child(tr)

	# Item name in the project font, tinted by rarity, with a soft glow of the same color.
	var name_label := Label.new()
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.text = CheatState.display_name(str(item.get("name", "Item")))
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.custom_minimum_size = Vector2(0.0, icon_sz)
	if _font != null:
		name_label.add_theme_font_override("font", _font)
	name_label.add_theme_font_size_override("font_size", pickup_popup_font_size)
	name_label.add_theme_color_override("font_color", col)
	name_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	name_label.add_theme_constant_override("outline_size", 6)
	name_label.add_theme_color_override("font_shadow_color", Color(col.r, col.g, col.b, 0.45))
	name_label.add_theme_constant_override("shadow_offset_x", 0)
	name_label.add_theme_constant_override("shadow_offset_y", 0)
	name_label.add_theme_constant_override("shadow_outline_size", 12)
	content.add_child(name_label)

	# Slide in, hold, fade out, free (the VBox closes the gap so stacked text never overlaps).
	var tw := slot.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(slot, "modulate:a", 1.0, SLIDE_IN_TIME)
	tw.tween_property(content, "position:x", 0.0, SLIDE_IN_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.set_parallel(false)
	tw.tween_interval(maxf(pickup_popup_duration, 0.0))
	tw.tween_property(slot, "modulate:a", 0.0, maxf(pickup_popup_fade_time, 0.01))
	tw.tween_callback(slot.queue_free)

func _rarity_color(item: Dictionary) -> Color:
	if item.has("rarity"):
		return ItemRarity.color_of(int(item["rarity"]))
	return NO_RARITY_COLOR

func _tex_for(item: Dictionary) -> Texture2D:
	var path := str(item.get("icon_path", ""))
	if path == "" and str(item.get("type", "")) == "armor":
		path = str(ARMOR_ICONS.get(str(item.get("slot", "")), ""))
	if path == "":
		return null
	if not _tex_cache.has(path):
		_tex_cache[path] = CharacterRoster.load_texture(path)
	return _tex_cache[path] as Texture2D
