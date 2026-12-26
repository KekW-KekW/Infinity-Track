extends CanvasLayer
## In-game cyberpunk Inventory overlay (toggled with the player's `inventory_toggle_key`, default "I").
## Layout follows the sci-fi mockup: brushed-steel frame with cyan/magenta neon, Space Nomad doll with
## 5 dedicated armor slots (HEAD / NECK / BODY / WRIST / FOOT) on the left and an 8x8 storage grid on the right.
##
## State lives in Engine meta "infinity_train_inventory_state" (same dictionary player.gd already uses):
##   equipped_weapon : Dictionary   (kept for player.gd / combat gating)
##   grid            : Array        (columns*rows entries, {} = empty slot)
##   armor           : Dictionary   (head/neck/body/wrist/foot -> item or {})
##   armor_stats     : Dictionary   (summed "stats" of every equipped armor piece)
## Item dictionary: { id, name, type ("weapon"|"armor"|"note"|...), slot ("head".."foot" for armor),
##                    icon_path, description, stats }
## Interaction: drag & drop, click a slot then click a target slot, right-click or double-click to equip/unequip.

signal close_requested
## Emitted after every change of the loadout (and on refresh). player.gd listens to swap the hand weapon.
signal loadout_changed(inv_state: Dictionary)

const CheatState := preload("res://scripts/cheats.gd")
const CharacterRoster := preload("res://scripts/character_roster.gd")
const ItemRarity := preload("res://scripts/item_rarity.gd")
const DataChips := preload("res://scripts/data_chips.gd")
const WeaponDrops := preload("res://scripts/weapon_drops.gd")
const SpellSystem := preload("res://scripts/spell_system.gd") # spell staves + offhand scrolls (stack of 3)

const FONT_PATH := "res://fonts/frosty_ui.tres"
const INVENTORY_META_KEY := "infinity_train_inventory_state"
const COLLECTED_NOTES_META := "infinity_train_collected_notes"
const ARMOR_SLOTS: Array[String] = ["head", "neck", "body", "wrist", "foot"]
const BASE_PANEL := Vector2(1180, 664)
const TOOLTIP_SCALE := 1.5 # item tooltip and drag icon grow with the 50% bigger inventory

const CYAN := Color(0.20, 0.92, 1.0)
const MAGENTA := Color(1.0, 0.26, 0.84)
const STEEL := Color(0.40, 0.46, 0.53)

## NOTE: the open/close key itself is `inventory_toggle_key` on player.gd (default "I"); it is passed in
## through refresh_from_state(). Change it in the Player node's inspector or at the top of player.gd.
@export_group("Inventory Layout")
## Number of storage grid columns.
@export var grid_columns: int = 8:
	set(value):
		grid_columns = maxi(value, 1)
		_relayout_grid()
## Number of storage grid rows.
@export var grid_rows: int = 8:
	set(value):
		grid_rows = maxi(value, 1)
		_relayout_grid()
## Scale of the whole inventory panel (1.0 = 1180x664 on the 1280x720 canvas).
@export var inventory_ui_scale: float = 1.0:
	set(value):
		inventory_ui_scale = clampf(value, 0.4, 2.0)
		_apply_panel_layout()
## Extra multiplier on top of inventory_ui_scale: 0.75 = 50% bigger than the old half-size (0.5) inventory.
@export_range(0.25, 1.0, 0.05) var inventory_half_scale: float = 0.75:
	set(value):
		inventory_half_scale = clampf(value, 0.25, 1.0)
		_apply_panel_layout()
@export_group("Totems Box")
## Size (pixels, on the 1280x720 canvas) of the empty white Totems box above the inventory.
@export var totems_box_size: Vector2 = Vector2(885, 195):
	set(value):
		totems_box_size = Vector2(maxf(value.x, 40.0), maxf(value.y, 40.0))
		_apply_panel_layout()
## Vertical gap in pixels between the bottom of the Totems box and the top of the inventory (positive = box sits higher).
@export var totems_box_offset_y: float = 18.0:
	set(value):
		totems_box_offset_y = value
		_apply_panel_layout()
## Bold header text of the Totems box.
@export var totems_label_text: String = "Totems":
	set(value):
		totems_label_text = value
		if _totems_label != null:
			_totems_label.text = totems_label_text
@export_group("Testing")
## When true, drops one placeholder armor piece per slot into the grid (once) so the armor slots can be tried.
@export var debug_grant_test_armor: bool = false

var _is_open: bool = false
var _state: Dictionary = {}
var _font: Font
var _tex_cache: Dictionary = {}
var _white_key_mat: ShaderMaterial
var _toggle_key_label: String = "TAB"

var _backdrop: ColorRect
var _root_control: Control
var _panel: Control
var _totems_box: Panel
var _totems_label: Label
var _frame: Control
var _callouts: Control
var _doll_rect: TextureRect
var _grid_holder: Control
var _operative_label: Label
var _count_label: Label
var _status_label: Label
var _footer_label: Label
var _close_btn: Button
var _tooltip: PanelContainer
var _tt_name: Label
var _tt_type: Label
var _tt_desc: Label
var _tt_equipped: Label
var _tt_cmp: RichTextLabel
var _tt_staffs: Label # scrolls only: small red line at the bottom naming the compatible staff(s)
## Colour and font size of that line.
@export var scroll_staff_line_color: Color = Color(1.0, 0.22, 0.22)
@export var scroll_staff_line_font_size: int = 11

var _grid_slots: Array = []
var _armor_slot_nodes: Dictionary = {}
var _offhand_slot_node: InvSlot
var _hover_slot: Control = null
var _selected: Dictionary = {}
var _drag_active: bool = false
var _swallow_release: bool = false
var _status_tween: Tween

# Panel-space layout (pixels at scale 1.0), derived from the mockup.
const GRID_FRAME := Rect2(611, 74, 516, 519)
const ARMOR_SLOT_SIZE := Vector2(94, 94)
const ARMOR_CENTERS := {
	"head": Vector2(155, 133),
	"neck": Vector2(123, 280),
	"body": Vector2(507, 196),
	"wrist": Vector2(526, 360),
	"foot": Vector2(511, 527),
}
const DOLL_RECT := Rect2(172, 105, 285, 480)
## Offhand / G slot (Dec 18): sits left of the doll, below the neck slot. Dec 19: works like a hot-bar slot. It holds any throwable
## with uses (grenades, explosives, kunai, shuriken, darts...) or scrolls; G puts the G item in your hand, G again brings the last weapon back.
@export var offhand_slot_center: Vector2 = Vector2(95, 440)
## G pressed while the G item is already in hand: go back to the weapon you held before.
@export var g_press_again_returns_weapon: bool = true
## When the last use of the G item is spent, the weapon you held before comes back by itself.
@export var g_return_weapon_when_empty: bool = true
# Where each callout line lands on the doll (fraction of DOLL_RECT) and which side of the slot it leaves from.
const CALLOUT_DOTS := {
	"head": Vector2(0.52, 0.13),
	"neck": Vector2(0.45, 0.20),
	"body": Vector2(0.58, 0.30),
	"wrist": Vector2(0.84, 0.53),
	"foot": Vector2(0.80, 0.90),
}
const CALLOUT_FROM_RIGHT := ["head", "neck"]

## One interactive slot (grid cell or armor slot). Forwards Godot's drag & drop callbacks to the UI.
class InvSlot extends Panel:
	var ui: Object
	var kind: String = "grid"
	var key: Variant = 0
	var icon: TextureRect
	var name_lbl: Label
	var badge: Label

	func _get_drag_data(_at_position: Vector2) -> Variant:
		return ui.call("_slot_drag_data", self)

	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		return bool(ui.call("_slot_can_drop", self, data))

	func _drop_data(_at_position: Vector2, data: Variant) -> void:
		ui.call("_slot_drop", self, data)

	func _gui_input(event: InputEvent) -> void:
		ui.call("_slot_input", self, event)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_DRAG_END and ui != null:
			ui.call("_on_drag_end")

func _ready() -> void:
	layer = 24
	visible = false
	set_process(false)
	_build_ui()

func is_open() -> bool:
	return _is_open

func set_open(open: bool) -> void:
	_is_open = open
	visible = open
	_hide_tooltip()
	_clear_selection()
	if open and _panel != null and _backdrop != null:
		_backdrop.modulate.a = 0.0
		_panel.modulate.a = 0.0
		_panel.scale = Vector2.ONE * _effective_scale() * 0.96
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(_backdrop, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(_panel, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if _totems_box != null:
			_totems_box.modulate.a = 0.0
			tw.tween_property(_totems_box, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(_panel, "scale", Vector2.ONE * _effective_scale(), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## Called by player.gd with the saved state. Normalizes it (grid, armor, starting weapon, notes) and renders it.
func refresh_from_state(inv_state: Dictionary, toggle_key_label: String = "Tab") -> void:
	if _panel == null:
		_build_ui()
	_toggle_key_label = toggle_key_label.strip_edges().to_upper()
	if _toggle_key_label == "":
		_toggle_key_label = "TAB"
	_close_btn.text = "CLOSE [%s]" % _toggle_key_label
	_footer_label.text = "PRESS [%s] OR [ESC] TO CLOSE  //  DRAG, CLICK OR RIGHT-CLICK TO EQUIP  //  HOVER + [X] TO SCRAP" % _toggle_key_label
	_state = inv_state.duplicate(true)
	_normalize_state()
	_commit()

## G key (player.gd): hot-bar press. Puts the G item in hand (it stays in the G slot); pressed again it brings back the
## weapon held before. Returns false when the G slot is empty or holds a scroll.
func swap_offhand() -> bool:
	if Engine.has_meta(INVENTORY_META_KEY):
		_state = (Engine.get_meta(INVENTORY_META_KEY) as Dictionary).duplicate(true)
		_normalize_state()
	var off: Dictionary = _state.get("offhand", {}) if _state.get("offhand", {}) is Dictionary else {}
	if off.is_empty():
		return false
	if SpellSystem.is_scroll(off): # scrolls stay in the offhand: the staff burns them, they are never held
		return false
	var held: Dictionary = _state.get("equipped_weapon", {}) if _state.get("equipped_weapon", {}) is Dictionary else {}
	if str(held.get("id", "")) == str(off.get("id", "")): # G item already in hand
		if not g_press_again_returns_weapon:
			return false
		_state["equipped_weapon"] = _g_prev_weapon()
		_state["g_prev_weapon"] = {}
	else:
		_state["g_prev_weapon"] = held.duplicate(true)
		_state["equipped_weapon"] = off.duplicate(true)
	_commit()
	return true

## The weapon that was in hand before G was pressed (fresh copy from storage; empty when it is gone).
func _g_prev_weapon() -> Dictionary:
	var prev: Variant = _state.get("g_prev_weapon", {})
	var pid := str((prev as Dictionary).get("id", "")) if prev is Dictionary else ""
	if pid == "":
		return {}
	for it: Variant in (_state.get("grid", []) as Array):
		if it is Dictionary and str((it as Dictionary).get("id", "")) == pid:
			return (it as Dictionary).duplicate(true)
	return {}

# ---------------------------------------------------------------- state

func _normalize_state() -> void:
	var cells := grid_columns * grid_rows
	# Grid: resize without losing items.
	var old_grid: Array = _state.get("grid", []) if _state.get("grid", []) is Array else []
	var grid: Array = []
	grid.resize(cells)
	for i in cells:
		grid[i] = {}
	var overflow: Array = []
	for i in old_grid.size():
		var it: Variant = old_grid[i]
		if it is Dictionary and not (it as Dictionary).is_empty():
			if i < cells:
				grid[i] = it
			else:
				overflow.append(it)
	_state["grid"] = grid
	for it in overflow:
		if not _add_to_grid(it as Dictionary):
			push_warning("Inventory grid shrank; dropped item %s" % str((it as Dictionary).get("id", "?")))

	var armor: Dictionary = _state.get("armor", {}) if _state.get("armor", {}) is Dictionary else {}
	for s in ARMOR_SLOTS:
		var a: Variant = armor.get(s, {})
		armor[s] = a if a is Dictionary else {}
	_state["armor"] = armor
	_double_old_armor_values()

	_state["character_name"] = str(_state.get("character_name", "Nomad"))
	WeaponDrops.merge_stacks(_state["grid"], str((_state.get("equipped_weapon", {}) as Dictionary).get("id", ""))) # explosives / throwables stack up to their caps
	_merge_scroll_stacks()
	_sync_equipped_count()

	# Starting / equipped weapon must exist as a grid item.
	var eq: Dictionary = _state.get("equipped_weapon", {}) if _state.get("equipped_weapon", {}) is Dictionary else {}
	_state["equipped_weapon"] = eq
	if not eq.is_empty() and str(eq.get("id", "")) != "" and not _has_item(str(eq.get("id", ""))):
		var w: Dictionary = eq.duplicate(true)
		w["type"] = "weapon"
		_add_to_grid(w)

	# Offhand: a copy of a grid item (like the equipped weapon); cleared when its grid item is gone.
	var off: Dictionary = _state.get("offhand", {}) if _state.get("offhand", {}) is Dictionary else {}
	if not off.is_empty() and (str(off.get("id", "")) == "" or not _has_item(str(off.get("id", "")))):
		off = {}
		# G item used up while in hand: the weapon held before G comes back.
		if g_return_weapon_when_empty and (_state["equipped_weapon"] as Dictionary).is_empty():
			_state["equipped_weapon"] = _g_prev_weapon()
		_state["g_prev_weapon"] = {}
	_state["offhand"] = off
	_sync_equipped_count()

	# Legacy flat "items" list -> grid (one-time).
	var legacy: Variant = _state.get("items", [])
	if legacy is Array:
		for it in (legacy as Array):
			if it is Dictionary and str((it as Dictionary).get("id", "")) != "" and not _has_item(str((it as Dictionary).get("id", ""))):
				_add_to_grid(it as Dictionary)
	_state["items"] = []

	# Collected "find me" note.
	if Engine.has_meta(COLLECTED_NOTES_META):
		var notes: Variant = Engine.get_meta(COLLECTED_NOTES_META)
		if notes is Array and "find_me_note" in (notes as Array) and not _has_item("find_me_note") \
				and not ("find_me_note" in (_state.get("scrapped_notes", []) as Array)): # scrapped notes stay gone
			_add_to_grid({
				"id": "find_me_note",
				"name": "\"Find Me\" Note",
				"type": "note",
				"icon_path": "res://assets/items/find_me_note.png",
				"description": "A scrawled note found on the station bench. It just says: find me.",
			})

	if debug_grant_test_armor and not bool(_state.get("test_armor_granted", false)):
		_state["test_armor_granted"] = true
		var n := 1
		for s in ARMOR_SLOTS:
			_add_to_grid({
				"id": "test_%s" % s,
				"name": "Test %s Plate" % s.capitalize(),
				"type": "armor",
				"slot": s,
				"description": "Placeholder %s armor for testing the equipment slots." % s,
				"stats": {"defense": n},
			})
			n += 1

func _has_item(item_id: String) -> bool:
	for it in (_state.get("grid", []) as Array):
		if it is Dictionary and str((it as Dictionary).get("id", "")) == item_id:
			return true
	var armor: Dictionary = _state.get("armor", {})
	for s in ARMOR_SLOTS:
		if str((armor.get(s, {}) as Dictionary).get("id", "")) == item_id and item_id != "":
			return true
	return false

func _add_to_grid(item: Dictionary) -> bool:
	var grid: Array = _state["grid"]
	for i in grid.size():
		if (grid[i] as Dictionary).is_empty():
			grid[i] = item
			return true
	return false

func _first_empty_grid() -> int:
	var grid: Array = _state["grid"]
	for i in grid.size():
		if (grid[i] as Dictionary).is_empty():
			return i
	return -1

func _get_item(kind: String, key: Variant) -> Dictionary:
	if kind == "offhand":
		var o: Variant = _state.get("offhand", {})
		return o as Dictionary if o is Dictionary else {}
	if kind == "armor":
		var armor: Dictionary = _state.get("armor", {})
		var a: Dictionary = armor.get(key, {})
		return a
	var grid: Array = _state.get("grid", [])
	var idx := int(key)
	if idx < 0 or idx >= grid.size():
		return {}
	var it: Variant = grid[idx]
	return it as Dictionary if it is Dictionary else {}

func _set_item(kind: String, key: Variant, item: Dictionary) -> void:
	if kind == "armor":
		(_state["armor"] as Dictionary)[key] = item
	else:
		(_state["grid"] as Array)[int(key)] = item

func _can_place(item: Dictionary, kind: String, key: Variant) -> bool:
	if kind == "offhand":
		return item.is_empty() or WeaponDrops.is_g_weapon(item) or SpellSystem.is_scroll(item)
	if item.is_empty() or kind != "armor":
		return true
	return str(item.get("type", "")) == "armor" and str(item.get("slot", "")) == str(key)

func _try_move(src_kind: String, src_key: Variant, dst_kind: String, dst_key: Variant) -> bool:
	if src_kind == dst_kind and str(src_key) == str(dst_key):
		return false
	var a := _get_item(src_kind, src_key)
	var b := _get_item(dst_kind, dst_key)
	if a.is_empty():
		return false
	if src_kind == "offhand": # dragging the offhand item out just empties the slot (the item stays in storage)
		_state["offhand"] = {}
		_flash_status("%s UNEQUIPPED FROM OFFHAND" % str(a.get("name", "ITEM")).to_upper())
		_commit()
		return true
	if dst_kind == "offhand":
		if not WeaponDrops.is_g_weapon(a) and not SpellSystem.is_scroll(a):
			_flash_status("G SLOT HOLDS THROWABLES, EXPLOSIVES AND SCROLLS ONLY")
			return false
		_state["offhand"] = a.duplicate(true)
		_state["g_prev_weapon"] = {}
		_flash_status("%s IN G SLOT" % str(a.get("name", "ITEM")).to_upper())
		_commit()
		return true
	if _try_load_launcher(a, b) or _try_stack(a, src_kind, src_key, b):
		return true
	if not _can_place(a, dst_kind, dst_key) or not _can_place(b, src_kind, src_key):
		_flash_status("THAT ITEM DOES NOT FIT THE %s SLOT" % str(dst_key).to_upper() if dst_kind == "armor" else "CANNOT SWAP INTO THE %s SLOT" % str(src_key).to_upper())
		return false
	_set_item(dst_kind, dst_key, a)
	_set_item(src_kind, src_key, b)
	if dst_kind == "armor":
		_flash_status("%s EQUIPPED" % str(a.get("name", "ITEM")).to_upper())
	elif src_kind == "armor":
		_flash_status("%s UNEQUIPPED" % str(a.get("name", "ITEM")).to_upper())
	_commit()
	return true

## An explosive dropped / clicked onto a grenade launcher loads that grenade type (the grenade stays where it is).
func _try_load_launcher(a: Dictionary, b: Dictionary) -> bool:
	if not WeaponDrops.is_explosive(a) or str(b.get("archetype", "")) != "grenade_launcher":
		return false
	var arch := str(a.get("archetype", ""))
	b["loaded"] = arch
	b["loaded_icon"] = str(a.get("icon_path", ""))
	var eq: Dictionary = _state.get("equipped_weapon", {})
	if str(eq.get("id", "")) != "" and str(eq.get("id", "")) == str(b.get("id", "")):
		eq["loaded"] = arch
		eq["loaded_icon"] = b["loaded_icon"]
	_flash_status("LAUNCHER LOADED: %s" % str(a.get("name", arch)).to_upper())
	_commit()
	return true

## An explosive dropped onto the same explosive tops that stack up (to the stack cap).
func _try_stack(a: Dictionary, src_kind: String, src_key: Variant, b: Dictionary) -> bool:
	if SpellSystem.can_stack_scrolls(a, b):
		return _stack_scrolls(a, src_kind, src_key, b)
	if not WeaponDrops.can_stack(a, b) or WeaponDrops.count_of(b) >= WeaponDrops.stack_max_of(b) or _is_weapon_equipped(a):
		return false
	var move := mini(WeaponDrops.count_of(a), WeaponDrops.stack_max_of(b) - WeaponDrops.count_of(b))
	b["count"] = WeaponDrops.count_of(b) + move
	_sync_equipped_count()
	if WeaponDrops.count_of(a) - move <= 0:
		_set_item(src_kind, src_key, {})
	else:
		a["count"] = WeaponDrops.count_of(a) - move
	_commit()
	return true

## A scroll dropped onto the same scroll tops that stack up (SpellSystem.scroll_stack_max = 3).
func _stack_scrolls(a: Dictionary, src_kind: String, src_key: Variant, b: Dictionary) -> bool:
	var room := SpellSystem.scroll_stack_max - SpellSystem.scroll_count(b)
	if room <= 0:
		return false
	var move := mini(SpellSystem.scroll_count(a), room)
	b["count"] = SpellSystem.scroll_count(b) + move
	if SpellSystem.scroll_count(a) - move <= 0:
		_set_item(src_kind, src_key, {})
	else:
		a["count"] = SpellSystem.scroll_count(a) - move
	_commit()
	return true

## Scroll stacks in the grid merge up to the cap. The stack that sits in the offhand is never emptied into another.
func _merge_scroll_stacks() -> void:
	var grid: Array = _state["grid"]
	for i in grid.size(): # a used-up scroll stack (count 0) is removed, never shown as an empty scroll
		var s: Variant = grid[i]
		if s is Dictionary and SpellSystem.is_scroll(s) and int((s as Dictionary).get("count", 1)) <= 0:
			grid[i] = {}
	var spent: Variant = _state.get("offhand", {})
	if spent is Dictionary and SpellSystem.is_scroll(spent) and int((spent as Dictionary).get("count", 1)) <= 0:
		_state["offhand"] = {}
	var off: Variant = _state.get("offhand", {})
	var keep_id := str((off as Dictionary).get("id", "")) if off is Dictionary else ""
	for i in grid.size():
		var a: Variant = grid[i]
		if not (a is Dictionary) or not SpellSystem.is_scroll(a):
			continue
		for j in range(i + 1, grid.size()):
			var b: Variant = grid[j]
			if not (b is Dictionary) or not SpellSystem.can_stack_scrolls(b, a) or str((b as Dictionary).get("id", "")) == keep_id:
				continue
			var move := mini(SpellSystem.scroll_count(b), SpellSystem.scroll_stack_max - SpellSystem.scroll_count(a))
			if move <= 0:
				break
			(a as Dictionary)["count"] = SpellSystem.scroll_count(a) + move
			if SpellSystem.scroll_count(b) - move <= 0:
				grid[j] = {}
			else:
				(b as Dictionary)["count"] = SpellSystem.scroll_count(b) - move

## The equipped weapon is a copy of its grid item: keep its stack count in step.
func _sync_equipped_count() -> void:
	for key in ["offhand"]:
		var o: Variant = _state.get(key, {})
		if o is Dictionary and str((o as Dictionary).get("id", "")) != "":
			for it: Variant in (_state.get("grid", []) as Array):
				if it is Dictionary and str((it as Dictionary).get("id", "")) == str((o as Dictionary)["id"]) and (it as Dictionary).has("count"):
					(o as Dictionary)["count"] = (it as Dictionary)["count"]
					break
	var eq: Variant = _state.get("equipped_weapon", {})
	if not (eq is Dictionary) or str((eq as Dictionary).get("id", "")) == "":
		return
	for it: Variant in (_state.get("grid", []) as Array):
		if it is Dictionary and str((it as Dictionary).get("id", "")) == str((eq as Dictionary)["id"]) and (it as Dictionary).has("count"):
			(eq as Dictionary)["count"] = (it as Dictionary)["count"]
			return

func _is_weapon_equipped(item: Dictionary) -> bool:
	if item.is_empty() or str(item.get("type", "")) != "weapon":
		return false
	var eq: Dictionary = _state.get("equipped_weapon", {})
	return str(eq.get("id", "")) != "" and str(eq.get("id", "")) == str(item.get("id", ""))

## Right-click / double-click: weapons toggle equipped, armor goes to its slot, worn armor returns to the grid.
## Hover an item and press X: scrap it for Data Chips (the HUD counter pulses on any gain).
func _unhandled_input(event: InputEvent) -> void:
	if not _is_open or _hover_slot == null or _drag_active:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_X:
		get_viewport().set_input_as_handled()
		_scrap_slot(_hover_slot as InvSlot)

func _scrap_slot(slot: InvSlot) -> void:
	if slot.kind == "offhand":
		return
	var item := _get_item(slot.kind, slot.key)
	if item.is_empty():
		return
	var chips := ItemRarity.scrap_value(item)
	if chips < 0:
		_flash_status("THIS ITEM CANNOT BE SCRAPPED")
		return
	if _is_weapon_equipped(item):
		_flash_status("UNEQUIP THE WEAPON BEFORE SCRAPPING IT")
		return
	_clear_selection()
	_set_item(slot.kind, slot.key, {})
	if str(item.get("type", "")) == "note":
		var gone: Array = _state.get("scrapped_notes", [])
		gone.append(str(item.get("id", "")))
		_state["scrapped_notes"] = gone
	DataChips.add(chips)
	_play_scrap_sound()
	_flash_status("%s SCRAPPED // +%d DATA CHIP%s" % [CheatState.display_name(str(item.get("name", "ITEM"))).to_upper(), chips, "" if chips == 1 else "S"])
	_commit()

static var _scrap_snd: AudioStreamWAV

## Short procedural "crunch + rising blip" (no asset needed).
func _play_scrap_sound() -> void:
	if _scrap_snd == null:
		var rate := 22050
		var n := int(rate * 0.28)
		var data := PackedByteArray()
		data.resize(n * 2)
		for i in n:
			var t := float(i) / float(rate)
			var noise := (randf() * 2.0 - 1.0) * exp(-t * 38.0) * 0.6
			var f := 700.0 + 1800.0 * t
			var tone := signf(sin(TAU * f * t)) * 0.25 * exp(-t * 9.0)
			data.encode_s16(i * 2, int(clampf(noise + tone, -1.0, 1.0) * 22000.0))
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.mix_rate = rate
		w.stereo = false
		w.data = data
		_scrap_snd = w
	var ap := AudioStreamPlayer.new()
	ap.stream = _scrap_snd
	ap.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	ap.volume_db = -5.0
	add_child(ap)
	ap.finished.connect(ap.queue_free)
	ap.play()

func _quick_action(kind: String, key: Variant) -> void:
	var item := _get_item(kind, key)
	if item.is_empty():
		return
	if kind == "offhand":
		_try_move("offhand", key, "grid", 0)
		return
	if kind == "armor":
		var free_idx := _first_empty_grid()
		if free_idx < 0:
			_flash_status("INVENTORY FULL")
			return
		_try_move("armor", key, "grid", free_idx)
		return
	if kind == "grid" and WeaponDrops.is_g_weapon(item) and not SpellSystem.is_scroll(item): # throwables / explosives go to the G slot, main weapon stays in hand
		_try_move("grid", key, "offhand", "offhand")
		return
	match str(item.get("type", "")):
		"weapon":
			if _is_weapon_equipped(item):
				_state["equipped_weapon"] = {}
				_flash_status("%s UNEQUIPPED" % str(item.get("name", "WEAPON")).to_upper())
			else:
				_state["equipped_weapon"] = item.duplicate(true)
				_flash_status("%s EQUIPPED" % str(item.get("name", "WEAPON")).to_upper())
			_commit()
		"armor":
			var slot := str(item.get("slot", ""))
			if slot in ARMOR_SLOTS:
				_try_move("grid", key, "armor", slot)
			else:
				_flash_status("UNKNOWN ARMOR SLOT")
		"scroll":
			_try_move("grid", key, "offhand", "offhand")
		_:
			_flash_status("NOTHING TO EQUIP")

## One-time migration: armor made before the x2 change (no "armor_x2" flag) gets its overshield and over charge doubled.
func _double_old_armor_values() -> void:
	var items: Array = (_state.get("grid", []) as Array).duplicate()
	for s in ARMOR_SLOTS:
		items.append((_state["armor"] as Dictionary).get(s, {}))
	for it in items:
		if not (it is Dictionary) or str((it as Dictionary).get("type", "")) != "armor" or bool((it as Dictionary).get("armor_x2", false)):
			continue
		var st: Variant = (it as Dictionary).get("stats", {})
		if st is Dictionary:
			for k in ["overshield", "oc_max"]:
				if (st as Dictionary).has(k):
					(st as Dictionary)[k] = float((st as Dictionary)[k]) * 2.0 if k == "oc_max" else int((st as Dictionary)[k]) * 2
		(it as Dictionary)["armor_x2"] = true

func _recalc_armor_stats() -> void:
	var totals: Dictionary = {}
	var armor: Dictionary = _state.get("armor", {})
	for s in ARMOR_SLOTS:
		var piece: Dictionary = armor.get(s, {})
		if not piece.is_empty() and not piece.has("shield_uid"):
			piece["shield_uid"] = "%d_%d" % [Time.get_ticks_usec(), randi()] # PlayerHealth remembers each piece's remaining overshield by this
		var stats: Variant = piece.get("stats", {})
		if stats is Dictionary:
			for k in (stats as Dictionary):
				totals[k] = float((stats as Dictionary)[k]) + float(totals.get(k, 0.0))
	# The equipped weapon's rarity bonuses (blade damage etc.) count too.
	var wstats: Variant = (_state.get("equipped_weapon", {}) as Dictionary).get("stats", {})
	if wstats is Dictionary:
		for k in (wstats as Dictionary):
			totals[k] = float((wstats as Dictionary)[k]) + float(totals.get(k, 0.0))
	_state["armor_stats"] = totals

func _commit() -> void:
	var off: Dictionary = _state.get("offhand", {}) if _state.get("offhand", {}) is Dictionary else {}
	if not off.is_empty() and not _has_item(str(off.get("id", ""))):
		_state["offhand"] = {}
	_sync_equipped_count()
	_recalc_armor_stats()
	Engine.set_meta(INVENTORY_META_KEY, _state.duplicate(true))
	_refresh_view()
	loadout_changed.emit(_state.duplicate(true))

# ---------------------------------------------------------------- drag & drop / clicks

func _slot_drag_data(slot: InvSlot) -> Variant:
	var item := _get_item(slot.kind, slot.key)
	if item.is_empty():
		return null
	_drag_active = true
	_hide_tooltip()
	_clear_selection()
	var preview := Panel.new()
	preview.custom_minimum_size = Vector2(52, 52) * TOOLTIP_SCALE
	preview.size = preview.custom_minimum_size
	preview.add_theme_stylebox_override("panel", _slot_style("selected"))
	var tex := _tex_for(item)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.material = _white_key_mat
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_KEEP_SIZE, 4)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview.add_child(tr)
	else:
		var l := Label.new()
		l.text = CheatState.display_name(str(item.get("name", "ITEM")))
		_style_label(l, 9, Color.WHITE)
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview.add_child(l)
	var holder := Control.new()
	holder.add_child(preview)
	preview.position = -preview.size * 0.5
	slot.set_drag_preview(holder)
	return {"kind": slot.kind, "key": slot.key}

func _slot_can_drop(slot: InvSlot, data: Variant) -> bool:
	if not (data is Dictionary) or not (data as Dictionary).has("kind"):
		return false
	var d: Dictionary = data
	if str(d["kind"]) == slot.kind and str(d["key"]) == str(slot.key):
		return false
	var a := _get_item(str(d["kind"]), d["key"])
	var b := _get_item(slot.kind, slot.key)
	if str(d["kind"]) == "offhand":
		return not a.is_empty() and slot.kind != "armor"
	return not a.is_empty() and _can_place(a, slot.kind, slot.key) and _can_place(b, str(d["kind"]), d["key"])

func _slot_drop(slot: InvSlot, data: Variant) -> void:
	var d: Dictionary = data
	_try_move(str(d["kind"]), d["key"], slot.kind, slot.key)

func _on_drag_end() -> void:
	_drag_active = false

func _slot_input(slot: InvSlot, event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		_clear_selection()
		_quick_action(slot.kind, slot.key)
		slot.accept_event()
		return
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		if mb.double_click:
			_swallow_release = true
			_clear_selection()
			_quick_action(slot.kind, slot.key)
		return
	if _swallow_release:
		_swallow_release = false
		return
	if _drag_active:
		return
	_click_slot(slot)

func _click_slot(slot: InvSlot) -> void:
	var has_item := not _get_item(slot.kind, slot.key).is_empty()
	if _selected.is_empty():
		if has_item:
			_selected = {"kind": slot.kind, "key": slot.key}
			_restyle_all()
		return
	if str(_selected["kind"]) == slot.kind and str(_selected["key"]) == str(slot.key):
		_clear_selection()
		return
	var sk := str(_selected["kind"])
	var skey: Variant = _selected["key"]
	_clear_selection()
	_try_move(sk, skey, slot.kind, slot.key)

func _clear_selection() -> void:
	if not _selected.is_empty():
		_selected = {}
		_restyle_all()

# ---------------------------------------------------------------- build

func _relayout_grid() -> void:
	if _panel == null or _grid_holder == null:
		return
	_build_grid()
	if not _state.is_empty():
		_normalize_state()
		_commit()

func _build_ui() -> void:
	if _root_control != null:
		return
	_font = load(FONT_PATH) as Font

	var key_shader := Shader.new()
	key_shader.code = """shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float chroma = mx - mn;
	float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	float bgness = smoothstep(0.74, 0.94, lum) * (1.0 - smoothstep(0.03, 0.16, chroma));
	COLOR = vec4(c.rgb, c.a * (1.0 - bgness));
}
"""
	_white_key_mat = ShaderMaterial.new()
	_white_key_mat.shader = key_shader

	_root_control = Control.new()
	_root_control.name = "InventoryOverlayRoot"
	_root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_control.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root_control)

	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.01, 0.02, 0.04, 0.72)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_root_control.add_child(_backdrop)

	_panel = Control.new()
	_panel.name = "InventoryPanel"
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -BASE_PANEL.x * 0.5
	_panel.offset_right = BASE_PANEL.x * 0.5
	_panel.offset_top = -BASE_PANEL.y * 0.5
	_panel.offset_bottom = BASE_PANEL.y * 0.5
	_panel.pivot_offset = BASE_PANEL * 0.5
	_panel.scale = Vector2.ONE * _effective_scale()
	_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	_root_control.add_child(_panel)

	_build_totems_box()
	_apply_panel_layout()

	_frame = Control.new()
	_frame.name = "Frame"
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.draw.connect(_draw_frame)
	_panel.add_child(_frame)

	_doll_rect = TextureRect.new()
	_doll_rect.name = "Doll"
	_doll_rect.position = DOLL_RECT.position
	_doll_rect.size = DOLL_RECT.size
	_doll_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_doll_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_doll_rect.material = _white_key_mat
	_doll_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_doll_rect)
	_doll_rect.texture = _make_doll_texture()

	_callouts = Control.new()
	_callouts.name = "Callouts"
	_callouts.set_anchors_preset(Control.PRESET_FULL_RECT)
	_callouts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_callouts.draw.connect(_draw_callouts)
	_panel.add_child(_callouts)

	for s in ARMOR_SLOTS:
		var slot := _make_slot("armor", s, true)
		slot.position = (ARMOR_CENTERS[s] as Vector2) - ARMOR_SLOT_SIZE * 0.5
		slot.size = ARMOR_SLOT_SIZE
		_panel.add_child(slot)
		_armor_slot_nodes[s] = slot

	_offhand_slot_node = _make_slot("offhand", "offhand", true)
	_offhand_slot_node.position = offhand_slot_center - ARMOR_SLOT_SIZE * 0.5
	_offhand_slot_node.size = ARMOR_SLOT_SIZE
	_style_label(_offhand_slot_node.name_lbl, 13, CYAN)
	_panel.add_child(_offhand_slot_node)

	_grid_holder = Control.new()
	_grid_holder.name = "GridHolder"
	_grid_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	_grid_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_grid_holder)
	_build_grid()

	_operative_label = Label.new()
	_operative_label.position = Vector2(56, 50)
	_operative_label.size = Vector2(430, 26)
	_operative_label.text = "OPERATIVE // NOMAD"
	_style_label(_operative_label, 15, MAGENTA)
	_panel.add_child(_operative_label)

	_count_label = Label.new()
	_count_label.position = Vector2(GRID_FRAME.position.x, 46)
	_count_label.size = Vector2(GRID_FRAME.size.x - 150, 26)
	_style_label(_count_label, 14, CYAN)
	_panel.add_child(_count_label)

	_close_btn = _make_close_button("CLOSE [I]")
	_close_btn.position = Vector2(GRID_FRAME.end.x - 138, 42)
	_close_btn.size = Vector2(138, 28)
	_close_btn.pressed.connect(func() -> void:
		close_requested.emit()
	)
	_panel.add_child(_close_btn)

	_status_label = Label.new()
	_status_label.position = Vector2(56, 600)
	_status_label.size = Vector2(520, 22)
	_style_label(_status_label, 13, MAGENTA)
	_status_label.modulate.a = 0.0
	_panel.add_child(_status_label)

	_footer_label = Label.new()
	_footer_label.position = Vector2(60, 614)
	_footer_label.size = Vector2(BASE_PANEL.x - 120, 20)
	_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer_label.text = "PRESS [I] OR [ESC] TO CLOSE  //  DRAG, CLICK OR RIGHT-CLICK TO EQUIP  //  HOVER + [X] TO SCRAP"
	_style_label(_footer_label, 11, Color(0.58, 0.84, 0.96, 0.8))
	_panel.add_child(_footer_label)

	_build_tooltip()

## Final panel scale: the normal scale times the half-size multiplier.
func _effective_scale() -> float:
	return inventory_ui_scale * inventory_half_scale

## Centers (totems box + gap + half-size inventory) vertically as one group; the box sits directly above the panel.
func _apply_panel_layout() -> void:
	if _panel == null:
		return
	var s := _effective_scale()
	var group_shift := (totems_box_size.y + totems_box_offset_y) * 0.5
	_panel.offset_left = -BASE_PANEL.x * 0.5
	_panel.offset_right = BASE_PANEL.x * 0.5
	_panel.offset_top = -BASE_PANEL.y * 0.5 + group_shift
	_panel.offset_bottom = BASE_PANEL.y * 0.5 + group_shift
	_panel.scale = Vector2.ONE * s
	if _totems_box == null:
		return
	var box_bottom := group_shift - BASE_PANEL.y * s * 0.5 - totems_box_offset_y
	_totems_box.offset_left = -totems_box_size.x * 0.5
	_totems_box.offset_right = totems_box_size.x * 0.5
	_totems_box.offset_bottom = box_bottom
	_totems_box.offset_top = box_bottom - totems_box_size.y

## One big empty inventory-style box (dark steel fill, cyan neon outline) with a bold header. Nothing lives inside it yet.
func _build_totems_box() -> void:
	_totems_box = Panel.new()
	_totems_box.name = "TotemsBox"
	_totems_box.set_anchors_preset(Control.PRESET_CENTER)
	_totems_box.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.065, 0.10, 0.96)
	sb.border_color = CYAN
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(8)
	sb.shadow_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.4)
	sb.shadow_size = 8
	_totems_box.add_theme_stylebox_override("panel", sb)
	_root_control.add_child(_totems_box)

	_totems_label = Label.new()
	_totems_label.name = "TotemsLabel"
	_totems_label.text = totems_label_text
	_totems_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_totems_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_totems_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var bold := FontVariation.new()
	if _font != null:
		bold.base_font = _font
	bold.variation_embolden = 1.0
	_totems_label.add_theme_font_override("font", bold)
	_totems_label.add_theme_font_size_override("font_size", 39)
	_totems_label.add_theme_color_override("font_color", CYAN)
	_totems_box.add_child(_totems_label)
	_totems_label.anchor_left = 0.0
	_totems_label.anchor_right = 1.0
	_totems_label.anchor_top = 0.0
	_totems_label.anchor_bottom = 0.0
	_totems_label.offset_left = 8.0
	_totems_label.offset_right = -8.0
	_totems_label.offset_top = 9.0
	_totems_label.offset_bottom = 60.0

func _build_grid() -> void:
	for c in _grid_holder.get_children():
		c.queue_free()
		_grid_holder.remove_child(c)
	_grid_slots.clear()
	_hover_slot = null
	var inner := GRID_FRAME.grow(-18)
	var gap := 8.0
	var cell := floorf(minf(
		(inner.size.x - gap * (grid_columns - 1)) / float(grid_columns),
		(inner.size.y - gap * (grid_rows - 1)) / float(grid_rows)))
	var total := Vector2(cell * grid_columns + gap * (grid_columns - 1), cell * grid_rows + gap * (grid_rows - 1))
	var origin := inner.position + (inner.size - total) * 0.5
	for idx in grid_columns * grid_rows:
		var slot := _make_slot("grid", idx, false)
		var col := idx % grid_columns
		var row := idx / grid_columns
		slot.position = origin + Vector2(col * (cell + gap), row * (cell + gap))
		slot.size = Vector2(cell, cell)
		_grid_holder.add_child(slot)
		_grid_slots.append(slot)

func _make_slot(kind: String, key: Variant, is_armor: bool) -> InvSlot:
	var slot := InvSlot.new()
	slot.ui = self
	slot.kind = kind
	slot.key = key
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	slot.add_theme_stylebox_override("panel", _slot_style("empty"))

	slot.icon = TextureRect.new()
	slot.icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	slot.icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	slot.icon.material = _white_key_mat
	slot.icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.icon.visible = false
	slot.add_child(slot.icon)
	slot.icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_KEEP_SIZE, 6)

	slot.name_lbl = Label.new()
	slot.name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slot.name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	slot.name_lbl.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	slot.name_lbl.clip_text = true
	slot.add_child(slot.name_lbl)
	slot.name_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_KEEP_SIZE, 3)
	if is_armor:
		slot.name_lbl.text = str(key).to_upper()
		_style_label(slot.name_lbl, 20, CYAN)
		for top in [true, false]:
			var bar := ColorRect.new()
			bar.color = Color(CYAN.r, CYAN.g, CYAN.b, 0.9)
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot.add_child(bar)
			bar.anchor_left = 0.3
			bar.anchor_right = 0.7
			bar.anchor_top = 0.0 if top else 1.0
			bar.anchor_bottom = bar.anchor_top
			bar.offset_top = 2.0 if top else -4.0
			bar.offset_bottom = bar.offset_top + 2.0
	else:
		_style_label(slot.name_lbl, 9, Color(0.85, 0.95, 1.0))

	slot.badge = Label.new()
	slot.badge.text = "EQUIPPED"
	slot.badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slot.badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	slot.badge.clip_text = true
	_style_label(slot.badge, 8 if not is_armor else 10, Color(0.05, 0.02, 0.1))
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 0.95)
	bsb.corner_radius_top_left = 3
	bsb.corner_radius_top_right = 3
	slot.badge.add_theme_stylebox_override("normal", bsb)
	slot.badge.visible = false
	slot.add_child(slot.badge)
	slot.badge.anchor_left = 0.0
	slot.badge.anchor_right = 1.0
	slot.badge.anchor_top = 1.0
	slot.badge.anchor_bottom = 1.0
	slot.badge.offset_left = 2.0
	slot.badge.offset_right = -2.0
	slot.badge.offset_top = -13.0
	slot.badge.offset_bottom = -2.0
	slot.badge.grow_vertical = Control.GROW_DIRECTION_BEGIN

	slot.mouse_entered.connect(_on_slot_hover.bind(slot, true))
	slot.mouse_exited.connect(_on_slot_hover.bind(slot, false))
	return slot

func _make_doll_texture() -> Texture2D:
	var profile := CharacterRoster.get_selected_character()
	if profile.is_empty():
		var all_chars := CharacterRoster.get_characters()
		if all_chars.size() > 0:
			profile = all_chars[0]
	if profile.is_empty():
		return null
	var tex := CharacterRoster.load_texture(str(profile.get("portrait_path", "")))
	if tex == null:
		return null
	var region: Variant = profile.get("portrait_region", null)
	if region is Rect2:
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = region
		return atlas
	return tex

func _build_tooltip() -> void:
	_tooltip = PanelContainer.new()
	_tooltip.visible = false
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.z_index = 100
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.04, 0.09, 0.97)
	sb.border_width_left = 4
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = CYAN
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.shadow_color = Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 0.35)
	sb.shadow_size = 10
	sb.content_margin_left = 14
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	_tooltip.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.add_child(vb)
	_tt_name = Label.new()
	_style_label(_tt_name, 22, CYAN)
	vb.add_child(_tt_name)
	_tt_type = Label.new()
	_style_label(_tt_type, 14, MAGENTA)
	vb.add_child(_tt_type)
	_tt_desc = Label.new()
	_tt_desc.custom_minimum_size = Vector2(300, 0)
	_tt_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_tt_desc, 16, Color(0.86, 0.93, 1.0))
	vb.add_child(_tt_desc)
	_tt_equipped = Label.new()
	_style_label(_tt_equipped, 14, MAGENTA)
	vb.add_child(_tt_equipped)
	_tt_cmp = RichTextLabel.new()
	_tt_cmp.bbcode_enabled = true
	_tt_cmp.fit_content = true
	_tt_cmp.scroll_active = false
	_tt_cmp.custom_minimum_size = Vector2(300, 0)
	_tt_cmp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tt_cmp.add_theme_font_size_override("normal_font_size", 14)
	_tt_cmp.add_theme_font_size_override("bold_font_size", 14)
	if _font != null:
		_tt_cmp.add_theme_font_override("normal_font", _font)
		_tt_cmp.add_theme_font_override("bold_font", _font)
	vb.add_child(_tt_cmp)
	_tt_staffs = Label.new()
	_style_label(_tt_staffs, scroll_staff_line_font_size, scroll_staff_line_color)
	vb.add_child(_tt_staffs)
	for l in [_tt_name, _tt_type, _tt_desc, _tt_equipped, _tt_staffs]:
		(l as Label).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.add_child(_tooltip)

func _process(_delta: float) -> void:
	if _tooltip != null and _tooltip.visible:
		_place_tooltip()

func _place_tooltip() -> void:
	var vp := get_viewport().get_visible_rect().size
	var sz := _tooltip.get_combined_minimum_size()
	_tooltip.size = sz
	_tooltip.scale = Vector2.ONE * TOOLTIP_SCALE
	var shown := sz * TOOLTIP_SCALE
	var pos := _root_control.get_local_mouse_position() + Vector2(20, 20)
	if pos.x + shown.x > vp.x - 8:
		pos.x = _root_control.get_local_mouse_position().x - shown.x - 16
	if pos.y + shown.y > vp.y - 8:
		pos.y = vp.y - shown.y - 8
	_tooltip.position = pos.max(Vector2(8, 8))

func _on_slot_hover(slot: InvSlot, entered: bool) -> void:
	if entered:
		_hover_slot = slot
		_show_tooltip(slot)
	elif _hover_slot == slot:
		_hover_slot = null
		_hide_tooltip()
	_restyle_all()

func _show_tooltip(slot: InvSlot) -> void:
	if _drag_active:
		return
	var item := _get_item(slot.kind, slot.key)
	if item.is_empty():
		if slot.kind != "armor" and slot.kind != "offhand":
			_hide_tooltip()
			return
		_tt_name.add_theme_color_override("font_color", CYAN)
		_tt_name.text = "%s SLOT" % str(slot.key).to_upper()
		_tt_type.text = "ARMOR // %s" % str(slot.key).to_upper() if slot.kind == "armor" else "OFFHAND // GRENADES"
		_tt_desc.text = "Empty. Accepts %s armor only." % str(slot.key) if slot.kind == "armor" else "Empty. Accepts grenades and explosives only. Press [G] in the field to swap it with the weapon in your hand."
		_tt_equipped.text = ""
	else:
		_tt_name.text = CheatState.display_name(str(item.get("name", "Item"))).to_upper()
		_tt_name.add_theme_color_override("font_color", _rarity_color(item, CYAN))
		_tt_type.text = _slot_type_text(item)
		if item.has("rarity"):
			_tt_type.text = "%s // %s" % [ItemRarity.name_of(int(item["rarity"])).to_upper(), _tt_type.text]
		var desc := str(item.get("description", item.get("desc", item.get("flavor", ""))))
		if SpellSystem.is_scroll(item): # scrolls show their quote
			desc = str(SpellSystem.scroll_quotes.get(str(item["scroll"]), desc))
		if desc == "":
			desc = "No description."
		if str(item.get("element", "")) != "":
			desc += "\nELEMENT: %s" % str(item.get("element", "")).to_upper()
		var stats: Variant = item.get("stats", {})
		if stats is Dictionary and not (stats as Dictionary).is_empty():
			desc += "\n"
			for k in (stats as Dictionary):
				desc += "\n" + ItemRarity.describe_stat(str(k), float((stats as Dictionary)[k]))
		_tt_desc.text = desc
		_tt_equipped.text = "● G SLOT  [G] SWITCH" if slot.kind == "offhand" else ("● EQUIPPED" if (slot.kind == "armor" or _is_weapon_equipped(item)) else "")
		var scrap := ItemRarity.scrap_value(item)
		if scrap >= 0 and not _is_weapon_equipped(item):
			_tt_equipped.text += ("\n" if _tt_equipped.text != "" else "") + "[X] SCRAP: +%d CHIP%s" % [scrap, "" if scrap == 1 else "S"]
	_tt_equipped.visible = _tt_equipped.text != ""
	_tt_staffs.text = str(SpellSystem.scroll_staff_lines.get(str(item.get("scroll", "")), "")) if SpellSystem.is_scroll(item) else ""
	_tt_staffs.visible = _tt_staffs.text != ""
	_tt_cmp.text = _compare_bbcode(slot, item)
	_tt_cmp.visible = _tt_cmp.text != ""
	_tt_desc.visible = _tt_desc.text != ""
	_tooltip.visible = true
	_tooltip.reset_size()
	_place_tooltip()
	set_process(true)

func _hide_tooltip() -> void:
	if _tooltip != null:
		_tooltip.visible = false
	set_process(false)

## Per-stat difference against what is currently equipped in the same slot (armor) or hand (weapon).
## Green = better than equipped, red = worse. Empty string when there is nothing to compare (equipped items, notes...).
func _compare_bbcode(slot: InvSlot, item: Dictionary) -> String:
	if item.is_empty() or slot.kind != "grid":
		return ""
	var cur: Dictionary = {}
	var slot_name := ""
	match str(item.get("type", "")):
		"armor":
			slot_name = str(item.get("slot", ""))
			if not (slot_name in ARMOR_SLOTS):
				return ""
			cur = (_state.get("armor", {}) as Dictionary).get(slot_name, {})
		"weapon":
			slot_name = "weapon"
			cur = _state.get("equipped_weapon", {})
		_:
			return ""
	var good := "#5dff8a"
	var bad := "#ff5d6e"
	if cur.is_empty():
		return "[color=#9fb8c8]VS EQUIPPED: %s SLOT IS EMPTY[/color]" % ("WEAPON" if slot_name == "weapon" else slot_name.to_upper())
	if str(cur.get("id", "")) == str(item.get("id", "")):
		return ""
	var out := "[color=#9fb8c8]VS EQUIPPED: %s[/color]" % str(cur.get("name", "ITEM")).to_upper()
	var a: Dictionary = item.get("stats", {}) if item.get("stats", {}) is Dictionary else {}
	var b: Dictionary = cur.get("stats", {}) if cur.get("stats", {}) is Dictionary else {}
	var keys: Array = []
	for k in a:
		keys.append(k)
	for k in b:
		if not keys.has(k):
			keys.append(k)
	var any := false
	for k in keys:
		var d := float(a.get(k, 0.0)) - float(b.get(k, 0.0))
		if absf(d) < 0.0001:
			continue
		any = true
		out += "\n[color=%s]%s[/color]" % [good if d > 0.0 else bad, _diff_line(str(k), d)]
	if not any:
		out += "\n[color=#9fb8c8]SAME STATS[/color]"
	return out

func _diff_line(key: String, d: float) -> String:
	var label: String = ItemRarity.EFFECT_LABELS.get(key, key.to_upper())
	if key == "no_old_age":
		return ("+ " if d > 0.0 else "- ") + label
	var unit := ""
	var txt := "%+d" % int(round(d))
	match key:
		"damage_reduction", "damage_bonus", "oc_regen":
			unit = "%"
			if key == "damage_reduction":
				txt = "%+d" % int(round(-d)) # shown as damage taken: less reduction = more damage taken
		"iframes":
			txt = "%+.2f" % d
			unit = "s"
		"max_age", "rarity_max_age":
			unit = " YEARS"
	return "%s %s%s" % [label, txt, unit]

func _rarity_color(item: Dictionary, fallback: Color) -> Color:
	if item.has("rarity"):
		return ItemRarity.color_of(int(item["rarity"]))
	return fallback

func _slot_type_text(item: Dictionary) -> String:
	var t := str(item.get("type", ""))
	match t:
		"weapon":
			return str(item.get("category", "WEAPON // RIGHT HAND")).to_upper()
		"armor":
			return "ARMOR // %s" % str(item.get("slot", "")).to_upper()
		"note":
			return "NOTE // KEY ITEM"
		_:
			return t.to_upper() if t != "" else "ITEM"

# ---------------------------------------------------------------- view refresh

func _tex_for(item: Dictionary) -> Texture2D:
	var path := str(item.get("icon_path", ""))
	if path == "" and str(item.get("type", "")) == "armor":
		path = "res://assets/ui/armor/%s.png" % _armor_icon_name(str(item.get("slot", "")))
	if path == "":
		return null
	if not _tex_cache.has(path):
		_tex_cache[path] = CharacterRoster.load_texture(path)
	return _tex_cache[path] as Texture2D

func _armor_icon_name(slot: String) -> String:
	match slot:
		"head": return "helmet"
		"neck": return "necklace"
		"body": return "chest"
		"wrist": return "gauntlet"
		"foot": return "boot"
	return slot

func _refresh_view() -> void:
	if _panel == null:
		return
	var name_txt := str(_state.get("character_name", "Nomad")).to_upper()
	_operative_label.text = "OPERATIVE // %s" % name_txt
	var used := 0
	for it in (_state.get("grid", []) as Array):
		if it is Dictionary and not (it as Dictionary).is_empty():
			used += 1
	_count_label.text = "STORAGE // %d / %d" % [used, grid_columns * grid_rows]
	for slot in _grid_slots:
		_refresh_slot(slot as InvSlot)
	for s in ARMOR_SLOTS:
		_refresh_slot(_armor_slot_nodes[s] as InvSlot)
	if _offhand_slot_node != null:
		_refresh_slot(_offhand_slot_node)
	_restyle_all()
	if _hover_slot != null and _tooltip != null and _tooltip.visible:
		_show_tooltip(_hover_slot as InvSlot)

func _refresh_slot(slot: InvSlot) -> void:
	var item := _get_item(slot.kind, slot.key)
	var armor_slot := slot.kind == "armor" or slot.kind == "offhand"
	if item.is_empty():
		slot.icon.texture = null
		slot.icon.visible = false
		slot.badge.visible = false
		slot.name_lbl.text = str(slot.key).to_upper() if armor_slot else ""
		slot.name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot.name_lbl.visible = armor_slot
		_refresh_slot_extras(slot, {})
		return
	var tex := _tex_for(item)
	slot.icon.texture = tex
	slot.icon.visible = tex != null
	slot.name_lbl.visible = tex == null
	slot.name_lbl.text = CheatState.display_name(str(item.get("name", "ITEM")))
	slot.badge.visible = _is_weapon_equipped(item)
	_refresh_slot_extras(slot, item)

## Stack count ("x4") on explosives and the loaded grenade's small icon on top of a grenade launcher.
func _refresh_slot_extras(slot: InvSlot, item: Dictionary) -> void:
	var cnt := slot.get_node_or_null("StackCount") as Label
	var n := WeaponDrops.count_of(item) if WeaponDrops.is_stackable(item) else (SpellSystem.scroll_count(item) if SpellSystem.is_scroll(item) else 0)
	if n > 1 and cnt == null:
		cnt = Label.new()
		cnt.name = "StackCount"
		cnt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_style_label(cnt, 13, Color(1.0, 0.9, 0.6))
		cnt.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.0))
		cnt.add_theme_constant_override("outline_size", 4)
		slot.add_child(cnt)
		cnt.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		cnt.offset_left = -34.0
		cnt.offset_right = -3.0
		cnt.offset_top = 1.0
		cnt.offset_bottom = 18.0
	if cnt != null:
		cnt.visible = n > 1
		cnt.text = "x%d" % n
	var mark := slot.get_node_or_null("LoadedIcon") as TextureRect
	var lp := str(item.get("loaded_icon", "")) if str(item.get("archetype", "")) == "grenade_launcher" else ""
	if lp != "" and mark == null:
		var back := Panel.new()
		back.name = "LoadedBack"
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.03, 0.02, 0.08, 0.85)
		sb.border_color = Color(1.0, 0.55, 0.15, 0.95)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		back.add_theme_stylebox_override("panel", sb)
		slot.add_child(back)
		back.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		back.offset_left = 2.0
		back.offset_top = 2.0
		back.offset_right = 26.0
		back.offset_bottom = 26.0
		mark = TextureRect.new()
		mark.name = "LoadedIcon"
		mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mark.material = _white_key_mat
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.add_child(mark)
		mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_KEEP_SIZE, 2)
	if mark != null:
		(mark.get_parent() as Control).visible = lp != ""
		if lp != "":
			mark.texture = _tex_for({"icon_path": lp})

func _restyle_all() -> void:
	for slot in _grid_slots:
		_restyle_slot(slot as InvSlot)
	for s in ARMOR_SLOTS:
		if _armor_slot_nodes.has(s):
			_restyle_slot(_armor_slot_nodes[s] as InvSlot)
	if _offhand_slot_node != null:
		_restyle_slot(_offhand_slot_node)

func _restyle_slot(slot: InvSlot) -> void:
	var item := _get_item(slot.kind, slot.key)
	var state := "empty"
	if not _selected.is_empty() and str(_selected["kind"]) == slot.kind and str(_selected["key"]) == str(slot.key):
		state = "selected"
	elif _is_weapon_equipped(item):
		state = "equipped"
	elif _hover_slot == slot:
		state = "hover"
	elif not item.is_empty():
		state = "filled"
	var sb := _slot_style(state)
	if item.has("rarity") and state in ["filled", "hover", "equipped"]:
		var rc := ItemRarity.color_of(int(item["rarity"]))
		sb.border_color = rc if state != "filled" else Color(rc.r, rc.g, rc.b, 0.85)
		if state == "hover":
			sb.shadow_color = Color(rc.r, rc.g, rc.b, 0.45)
	slot.add_theme_stylebox_override("panel", sb)

func _flash_status(text: String) -> void:
	if _status_label == null:
		return
	_status_label.text = text
	_status_label.modulate.a = 1.0
	if _status_tween != null:
		_status_tween.kill()
	_status_tween = create_tween()
	_status_tween.tween_interval(1.6)
	_status_tween.tween_property(_status_label, "modulate:a", 0.0, 0.5)

# ---------------------------------------------------------------- styling / drawing

func _style_label(l: Label, size: int, color: Color) -> void:
	if _font != null:
		l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)

func _slot_style(state: String) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.045, 0.07, 0.115, 0.95)
	var bw := 2
	sb.border_color = Color(STEEL.r, STEEL.g, STEEL.b, 0.9)
	match state:
		"filled":
			sb.bg_color = Color(0.06, 0.10, 0.17, 0.96)
			sb.border_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.7)
		"hover":
			sb.bg_color = Color(0.07, 0.13, 0.2, 0.97)
			sb.border_color = CYAN
			sb.shadow_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.45)
			sb.shadow_size = 8
			bw = 3
		"selected":
			sb.bg_color = Color(0.14, 0.06, 0.18, 0.97)
			sb.border_color = MAGENTA
			sb.shadow_color = Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 0.45)
			sb.shadow_size = 8
			bw = 3
		"equipped":
			sb.bg_color = Color(0.11, 0.06, 0.17, 0.97)
			sb.border_color = MAGENTA
			sb.shadow_color = Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 0.35)
			sb.shadow_size = 6
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(8)
	return sb

func _draw_frame() -> void:
	var W := BASE_PANEL.x
	var H := BASE_PANEL.y
	var m := 24.0
	var c := 40.0
	# Steel bezel
	_frame.draw_rect(Rect2(0, 0, W, H), Color(0.12, 0.15, 0.19))
	for i in 6:
		_frame.draw_rect(Rect2(0, i * 4, W, 2), Color(0.2, 0.24, 0.29, 0.5 - i * 0.07))
		_frame.draw_rect(Rect2(0, H - 3 - i * 4, W, 2), Color(0.05, 0.06, 0.08, 0.5 - i * 0.07))
	var pts := PackedVector2Array([
		Vector2(m + c, m), Vector2(W - m - c, m), Vector2(W - m, m + c), Vector2(W - m, H - m - c),
		Vector2(W - m - c, H - m), Vector2(m + c, H - m), Vector2(m, H - m - c), Vector2(m, m + c), Vector2(m + c, m)])
	_frame.draw_colored_polygon(pts, Color(0.035, 0.065, 0.10))
	# Blueprint grid + glow behind the doll
	var gc := Color(CYAN.r, CYAN.g, CYAN.b, 0.07)
	var x := m + 4.0
	while x < W - m:
		_frame.draw_line(Vector2(x, m), Vector2(x, H - m), gc, 1.0)
		x += 30.0
	var y := m + 4.0
	while y < H - m:
		_frame.draw_line(Vector2(m, y), Vector2(W - m, y), gc, 1.0)
		y += 30.0
	var doll_c := DOLL_RECT.get_center()
	for i in 8:
		_frame.draw_circle(doll_c, 250.0 - i * 28.0, Color(0.05, 0.4, 0.5, 0.028))
	# Cover the grid lines that poke past the chamfered corners
	var bez := Color(0.12, 0.15, 0.19)
	_frame.draw_colored_polygon(PackedVector2Array([Vector2(m, m), Vector2(m + c, m), Vector2(m, m + c)]), bez)
	_frame.draw_colored_polygon(PackedVector2Array([Vector2(W - m, m), Vector2(W - m - c, m), Vector2(W - m, m + c)]), bez)
	_frame.draw_colored_polygon(PackedVector2Array([Vector2(m, H - m), Vector2(m + c, H - m), Vector2(m, H - m - c)]), bez)
	_frame.draw_colored_polygon(PackedVector2Array([Vector2(W - m, H - m), Vector2(W - m - c, H - m), Vector2(W - m, H - m - c)]), bez)
	# Neon outline
	_frame.draw_polyline(pts, Color(CYAN.r, CYAN.g, CYAN.b, 0.14), 10.0)
	_frame.draw_polyline(pts, Color(CYAN.r, CYAN.g, CYAN.b, 0.35), 5.0)
	_frame.draw_polyline(pts, Color(CYAN.r, CYAN.g, CYAN.b, 0.95), 2.0)
	# Magenta hazard stripes + accents
	for base_x in [407.0, 716.0]:
		for i in 3:
			var x0: float = base_x + i * 20.0
			_frame.draw_colored_polygon(PackedVector2Array([
				Vector2(x0 + 8, 6), Vector2(x0 + 22, 6), Vector2(x0 + 14, 18), Vector2(x0, 18)]), MAGENTA)
	_frame.draw_line(Vector2(326, 12), Vector2(398, 12), MAGENTA, 2.0)
	_frame.draw_line(Vector2(786, 12), Vector2(856, 12), MAGENTA, 2.0)
	_frame.draw_line(Vector2(543, 12), Vector2(637, 12), CYAN, 3.0)
	_frame.draw_line(Vector2(510, H - 12), Vector2(670, H - 12), CYAN, 3.0)
	_frame.draw_line(Vector2(6, 130), Vector2(6, 210), MAGENTA, 3.0)
	_frame.draw_line(Vector2(W - 6, 150), Vector2(W - 6, 380), MAGENTA, 3.0)
	_frame.draw_line(Vector2(6, 440), Vector2(6, 520), CYAN, 3.0)
	_frame.draw_rect(Rect2(95, H - 20, 36, 7), CYAN)
	_frame.draw_line(Vector2(140, H - 16), Vector2(280, H - 16), MAGENTA, 2.0)
	_frame.draw_rect(Rect2(W - 131, H - 20, 36, 7), CYAN)
	_frame.draw_line(Vector2(W - 280, H - 16), Vector2(W - 140, H - 16), MAGENTA, 2.0)
	# Storage grid frame with neon corner brackets
	_frame.draw_rect(GRID_FRAME, Color(0.02, 0.04, 0.07, 0.7))
	_frame.draw_rect(GRID_FRAME, Color(STEEL.r, STEEL.g, STEEL.b, 0.5), false, 1.0)
	var L := 38.0
	var corners := [
		[GRID_FRAME.position, Vector2(1, 1)],
		[Vector2(GRID_FRAME.end.x, GRID_FRAME.position.y), Vector2(-1, 1)],
		[Vector2(GRID_FRAME.position.x, GRID_FRAME.end.y), Vector2(1, -1)],
		[GRID_FRAME.end, Vector2(-1, -1)],
	]
	for cr in corners:
		var p: Vector2 = cr[0]
		var d: Vector2 = cr[1]
		var br := PackedVector2Array([p + Vector2(d.x * L, 0), p, p + Vector2(0, d.y * L)])
		_frame.draw_polyline(br, Color(CYAN.r, CYAN.g, CYAN.b, 0.25), 8.0)
		_frame.draw_polyline(br, CYAN, 3.0)

func _draw_callouts() -> void:
	for s in ARMOR_SLOTS:
		var center: Vector2 = ARMOR_CENTERS[s]
		var from_right := s in CALLOUT_FROM_RIGHT
		var edge := center + Vector2(ARMOR_SLOT_SIZE.x * 0.5 * (1.0 if from_right else -1.0), 0)
		var frac: Vector2 = CALLOUT_DOTS[s]
		var dot := DOLL_RECT.position + DOLL_RECT.size * frac
		var elbow := edge + Vector2(28.0 * (1.0 if from_right else -1.0), 0)
		var line := PackedVector2Array([edge, elbow, dot])
		_callouts.draw_polyline(line, Color(CYAN.r, CYAN.g, CYAN.b, 0.22), 6.0)
		_callouts.draw_polyline(line, Color(CYAN.r, CYAN.g, CYAN.b, 0.95), 1.6)
		_callouts.draw_circle(dot, 6.0, Color(CYAN.r, CYAN.g, CYAN.b, 0.3))
		_callouts.draw_circle(dot, 3.2, Color(0.75, 1.0, 1.0))

func _make_close_button(label_text: String) -> Button:
	var b := Button.new()
	b.text = label_text
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.focus_mode = Control.FOCUS_NONE
	if _font != null:
		b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 12)
	var normal_sb := StyleBoxFlat.new()
	normal_sb.bg_color = Color(0.05, 0.075, 0.14, 0.92)
	normal_sb.border_width_left = 3
	normal_sb.border_width_right = 2
	normal_sb.border_width_top = 1
	normal_sb.border_width_bottom = 1
	normal_sb.border_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.85)
	normal_sb.corner_radius_top_right = 6
	normal_sb.corner_radius_bottom_left = 6
	var hover_sb := normal_sb.duplicate() as StyleBoxFlat
	hover_sb.bg_color = Color(0.14, 0.06, 0.20, 0.96)
	hover_sb.border_color = MAGENTA
	b.add_theme_stylebox_override("normal", normal_sb)
	b.add_theme_stylebox_override("hover", hover_sb)
	b.add_theme_stylebox_override("focus", hover_sb)
	b.add_theme_stylebox_override("pressed", hover_sb)
	b.add_theme_color_override("font_color", Color(0.88, 0.97, 1.0))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.86, 0.98))
	return b
