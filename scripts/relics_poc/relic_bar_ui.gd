extends CanvasLayer
## Totems Slot / Totem Bar UI for the relics_poc proof of concept. Dark brushed steel with cyan / magenta trim, after the
## TOTEMS // TECHNO COMBAT & UTILITY AUGMENTS concept sheet, in the project font (res://fonts/frosty_ui.tres).
## The Totem Bar sits inside the inventory screen's Totems box (totem_bar_in_inventory), seen while the inventory is open;
## the 8x8 storage grid and the 5 armor slots are not touched. With that switch off it is a bar in the top-left corner.
##   - one slot per totem, filled left to right in pickup order (RelicsPoc.relic_added)
##   - each slot shows the totem's icon, its sheet number, a cooldown sweep for timed totems and a pulse when it triggers
##   - hover a slot with the mouse (inventory open, or click-to-move controls) for its name + trigger + description
##   - hold `relic_inspect_key` (Tab) for the full manifest: all 16 totems laid out like the sheet, owned ones lit;
##     while it is open, keys 1-4 or the mouse wheel turn to the three BOSS TOTEMS pages (three bosses per page)
##   - boss totems get their own empty "Boss Totems" box at the right of the Totems box; a boss totem only appears in it
##     once the player has it (pickup order), and it never uses the 16 Totem Bar slots
## Every control ignores the mouse (hover is polled), so clicks and the Laser Light Blade are never blocked.

const RelicDefs := preload("res://scripts/relics_poc/relic_defs.gd")
const RelicFx := preload("res://scripts/relics_poc/relic_fx.gd")

@export_group("Totem Bar")
## Top-left corner of the bar (pixels, 1280x720 canvas).
@export var relic_bar_position: Vector2 = Vector2(28.0, 18.0)
@export var relic_bar_columns: int = 8
@export var relic_slot_size: float = 42.0
@export var relic_slot_gap: float = 4.0
@export var relic_bar_layer: int = 21
## Hold to open the full totem manifest.
## The full totem manifest menu (hold relic_inspect_key) is switched off: Tab now opens the inventory.
@export var manifest_enabled: bool = false
@export var relic_inspect_key: String = "Tab"
@export var relic_tooltip_width: float = 300.0
@export_group("Totem Bar In Inventory")
## The Totem Bar and the boss totem rack sit inside the inventory screen's Totems box and are seen while the inventory
## is open. false = the old always-on bar in the corner of the HUD.
@export var totem_bar_in_inventory: bool = true
## Space kept free inside the Totems box: x = left / right edge, y = bottom edge (and top / bottom of the boss rack).
@export var totem_box_margin: Vector2 = Vector2(18.0, 10.0)
## Height of the Totems box header (its "Totems" title); the 16 totem slots start below it.
@export var totem_box_header_height: float = 60.0
@export var totem_box_slot_gap: float = 5.0
## Free space between the totem slots and the boss rack.
@export var totem_box_rack_spacing: float = 26.0
## Layer of the tooltip and the manifest while the bar is in the inventory (the inventory itself is on 24).
@export var totem_inventory_layer: int = 25
## While the bar lives in the inventory: seconds the boss totem panel shows on the HUD right after a boss totem is
## picked up, before it goes back into the inventory (0 = never shown on the HUD).
@export var boss_rack_flash_seconds: float = 1.0
@export var boss_rack_flash_fade_seconds: float = 0.25
@export_group("Totem Cooldown HUD")
## Totems blocked by a timer show bottom left, right above the SHIELD bar, blacked out, with the seconds left (3s, 2s, 1s).
@export var cooldown_hud_enabled: bool = true
## x = margin from the left screen edge, y = distance from the bottom of the screen to the row's bottom edge
## (the SHIELD bar's top is 146 up). The row runs left to right.
@export var cooldown_hud_offset: Vector2 = Vector2(36.0, 156.0)
@export var cooldown_hud_slot_size: float = 44.0
@export var cooldown_hud_gap: float = 6.0
@export var cooldown_hud_font_size: int = 18
@export_group("Boss Totems Box")
## Width (pixels) of the empty Boss Totems box inside the inventory's Totems box.
@export var boss_box_width: float = 340.0
## Header text of that box.
@export var boss_box_title: String = "Boss Totems"
## Biggest size of a boss totem slot in the box (it shrinks to fit when many are owned).
@export var boss_box_max_slot: float = 34.0
## Set by relics_live.gd in the hub: the player whose inventory should show the (empty) Totem Bar and Boss Totems box when there is no totem manager.
var hub_player: Node
@export_group("Boss Totem Rack")
## The rack hangs from the top-right corner, under the DATA CHIPS counter (the left side belongs to the item pop-ups):
## x = margin from the right screen edge, y = distance from the top.
@export var boss_rack_offset: Vector2 = Vector2(28.0, 124.0)
## The pickup flash of the boss totem panel sits right above the SHIELD bar (bottom left): x = margin from the left edge,
## y = distance from the bottom of the screen to the panel's bottom edge (the SHIELD bar's top is 146 up; the totem
## cooldown row sits at 156..200, so the panel starts above it).
@export var boss_rack_flash_offset: Vector2 = Vector2(36.0, 206.0)
@export var boss_slot_size: float = 30.0
@export var boss_slot_gap: float = 3.0

const STEEL_SHADER := """shader_type canvas_item;
uniform vec4 edge : source_color = vec4(0.25, 0.9, 1.0, 1.0);
uniform vec4 edge2 : source_color = vec4(1.0, 0.3, 0.9, 1.0);
uniform vec2 size = vec2(384.0, 140.0);
uniform float chamfer = 12.0;
uniform float opacity = 0.94;
float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
void fragment() {
	vec2 px = UV * size;
	// cut corners (top-right, bottom-left) like the sheet's label plates
	float d = min((size.x - px.x) + px.y, px.x + (size.y - px.y)) - chamfer;
	float e = min(min(px.x, px.y), min(size.x - px.x, size.y - px.y));
	float border = min(e, d * 0.7071);
	vec3 col = mix(vec3(0.085, 0.105, 0.135), vec3(0.03, 0.04, 0.055), UV.y);
	// brushed steel: fine horizontal streaks of uneven length
	float row = floor(px.y);
	float streak = hash(row) - 0.5;
	float run = 0.5 + 0.5 * sin(px.x * (0.015 + hash(row + 7.0) * 0.03) + hash(row + 3.0) * 6.2831);
	col += streak * run * 0.045;
	col += (hash(floor(px.y / 3.0) + 31.0) - 0.5) * 0.02;
	// faint blueprint grid
	vec2 g = abs(fract(px / 24.0) - 0.5);
	col += edge.rgb * 0.035 * step(0.48, max(g.x, g.y));
	// top sheen
	col += vec3(0.05, 0.07, 0.09) * smoothstep(14.0, 0.0, px.y);
	vec3 trim = mix(edge.rgb, edge2.rgb, smoothstep(0.55, 1.0, UV.x));
	float line = 1.0 - smoothstep(1.0, 2.2, border);
	col = mix(col, trim, line * 0.9);
	col += trim * 0.12 * (1.0 - smoothstep(0.0, 9.0, border));
	COLOR = vec4(col, step(0.0, border) * opacity);
}
"""

var manager: Node
var _font: Font
var _root: Control
var _bar: Control
var _bar_bg: ColorRect
var _title: Label
var _count: Label
var _slots: Array = []
var _tooltip: Control
var _tip_bg: ColorRect
var _tip_name: Label
var _tip_tag: Label
var _tip_desc: Label
var _manifest: Control
var _manifest_entries: Dictionary = {}
var _hover: int = -1
var _boss_rack: Control
var _boss_count: Label
var _boss_slots: Array = []
var _dock: Control
var _rack_bg: CanvasItem
var _rack_title: CanvasItem
var _boss_panel: Panel
var _boss_panel_title: Label
var _flash_tween: Tween
var _dock_tries: int = 0
var _hud_only: Array = [] # plates and titles of the corner bar, hidden while the bar sits in the Totems box
var _pages: Array = []
var _page: int = 0
var _page_label: Label
var _page_keys_down: bool = false
var _steel: Shader
var _cd_hud: Control
var _cd_slots: Array = []

## Slot plate: chamfered brushed-steel frame, sheet number, icon, cooldown sweep, trigger flash.
class RelicSlot extends Control:
	var index: int = 0
	var relic_id: String = ""
	var font: Font
	var cooldown: float = 0.0 # 0 ready .. 1 just fired
	var flash: float = 0.0
	var hovered: bool = false
	## Boss rack places: no slot number, and an empty place is outlined in its boss's colour.
	var show_number: bool = true
	var empty_accent: Color = Color(0.3, 0.5, 0.62)
	## Timer HUD: icon blacked out with the seconds left drawn over it.
	var blackout: bool = false
	var count_text: String = ""
	var count_size: int = 18

	func _plate(inset: float) -> PackedVector2Array:
		var s := size
		var c := 7.0
		return PackedVector2Array([Vector2(inset, inset), Vector2(s.x - c - inset * 0.4, inset), Vector2(s.x - inset, c + inset * 0.4), Vector2(s.x - inset, s.y - inset), Vector2(c + inset * 0.4, s.y - inset), Vector2(inset, s.y - c - inset * 0.4)])

	func _draw() -> void:
		var owned := relic_id != ""
		var pts := _plate(0.5)
		var top := Color(0.09, 0.11, 0.145, 0.95)
		var bot := Color(0.03, 0.04, 0.055, 0.95)
		var cols := PackedColorArray()
		for p in pts:
			cols.append(top.lerp(bot, p.y / maxf(size.y, 1.0)))
		draw_polygon(pts, cols)
		# brushed streaks
		var rng := RandomNumberGenerator.new()
		rng.seed = 91 + index * 17
		var y := 3.0
		while y < size.y - 2.0:
			var a := rng.randf_range(0.015, 0.07)
			var x0 := rng.randf_range(2.0, size.x * 0.4)
			draw_line(Vector2(x0, y), Vector2(rng.randf_range(size.x * 0.6, size.x - 3.0), y), Color(0.75, 0.88, 1.0, a), 1.0)
			y += 2.0
		var accent: Color = RelicDefs.color_of(relic_id) if owned else empty_accent
		if owned:
			var tex := RelicDefs.icon(relic_id)
			if tex != null:
				draw_texture_rect(tex, Rect2(3.0, 3.0, size.x - 6.0, size.y - 6.0), false)
			if cooldown > 0.001: # sweep drains from the top as the totem recharges
				draw_rect(Rect2(1.0, 1.0, size.x - 2.0, (size.y - 2.0) * clampf(cooldown, 0.0, 1.0)), Color(0.0, 0.02, 0.05, 0.58))
				draw_line(Vector2(3.0, size.y - 2.5), Vector2(3.0 + (size.x - 6.0) * (1.0 - cooldown), size.y - 2.5), Color(accent.r, accent.g, accent.b, 0.95), 2.0)
		if blackout:
			draw_polygon(pts, PackedColorArray([Color(0.0, 0.0, 0.0, 0.88)]))
			if font != null and count_text != "":
				var tw := font.get_string_size(count_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, count_size).x
				var tp := Vector2((size.x - tw) * 0.5, size.y * 0.5 + count_size * 0.35)
				draw_string_outline(font, tp, count_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, count_size, 4, Color(0.0, 0.0, 0.0, 1.0))
				draw_string(font, tp, count_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, count_size, Color(1.0, 1.0, 1.0, 1.0))
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, Color(accent.r, accent.g, accent.b, 0.95 if owned else 0.4), 2.2 if hovered else 1.4, true)
		# magenta corner key, bottom-right
		draw_colored_polygon(PackedVector2Array([Vector2(size.x - 1.0, size.y - 9.0), Vector2(size.x - 1.0, size.y - 1.0), Vector2(size.x - 9.0, size.y - 1.0)]), Color(1.0, 0.3, 0.9, 0.9 if owned else 0.3))
		if font != null and show_number:
			var num := "%02d" % (index + 1)
			draw_string_outline(font, Vector2(4.0, 12.0), num, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, 3, Color(0.0, 0.02, 0.05, 0.9))
			draw_string(font, Vector2(4.0, 12.0), num, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, Color(0.55, 0.85, 1.0, 0.95 if owned else 0.45))
		if flash > 0.001:
			draw_polygon(pts, PackedColorArray([Color(accent.r, accent.g, accent.b, flash * 0.55)]))
			draw_polyline(closed, Color(1.0, 1.0, 1.0, flash), 2.5, true)

func _ready() -> void:
	layer = relic_bar_layer
	_font = RelicFx.font()
	_steel = Shader.new()
	_steel.code = STEEL_SHADER
	_root = Control.new()
	_root.name = "RelicBarRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_bar()
	_build_boss_rack()
	_build_tooltip()
	_build_manifest()
	if manager != null:
		manager.connect("relic_added", _on_relic_added)
		manager.connect("relic_removed", _on_relics_changed)
		manager.connect("relics_cleared", _on_relics_changed)
		manager.connect("relic_triggered", _on_relic_triggered)
		manager.connect("enabled_changed", _on_enabled_changed)
	_refresh()

func _label(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font != null:
		l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.02, 0.05, 0.9))
	l.add_theme_constant_override("outline_size", 4)
	return l

func _steel_rect(sz: Vector2, chamfer: float, opacity: float = 0.94) -> ColorRect:
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = _steel
	m.set_shader_parameter("size", sz)
	m.set_shader_parameter("chamfer", chamfer)
	m.set_shader_parameter("opacity", opacity)
	r.material = m
	r.size = sz
	return r

func _slot_count() -> int:
	return maxi(int(manager.get("max_relic_slots")), 1) if manager != null else 16

func _build_bar() -> void:
	var n := _slot_count()
	var cols := clampi(relic_bar_columns, 1, n)
	var rows := int(ceil(float(n) / float(cols)))
	var pad := 10.0
	var head := 24.0
	var sz := Vector2(pad * 2.0 + cols * relic_slot_size + (cols - 1) * relic_slot_gap, pad * 2.0 + head + rows * relic_slot_size + (rows - 1) * relic_slot_gap)
	_bar = Control.new()
	_bar.name = "RelicBar"
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.position = relic_bar_position
	_bar.size = sz
	_root.add_child(_bar)
	_bar_bg = _steel_rect(sz, 12.0)
	_bar.add_child(_bar_bg)
	_hud_only.append(_bar_bg)
	_title = _label("TOTEMS", 16, Color(0.92, 0.97, 1.0))
	_title.position = Vector2(pad + 2.0, pad - 5.0)
	_bar.add_child(_title)
	_hud_only.append(_title)
	_count = _label("00 / 16", 13, Color(0.45, 0.85, 1.0))
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.position = Vector2(sz.x - pad - 130.0, pad - 3.0)
	_count.size = Vector2(118.0, 20.0)
	_bar.add_child(_count)
	# hazard ticks beside the title, as on the sheet's plates
	var ticks := Control.new()
	ticks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ticks.position = Vector2(pad + 88.0, pad + 3.0)
	var draw_ticks := func() -> void:
		for i in 5:
			var x := i * 7.0
			ticks.draw_colored_polygon(PackedVector2Array([Vector2(x + 4.0, 0.0), Vector2(x + 8.0, 0.0), Vector2(x + 4.0, 8.0), Vector2(x, 8.0)]), Color(0.3, 0.75, 0.95, 0.75))
	ticks.draw.connect(draw_ticks)
	_bar.add_child(ticks)
	_hud_only.append(ticks)
	_slots.clear()
	for i in n:
		var s := RelicSlot.new()
		s.index = i
		s.font = _font
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s.size = Vector2(relic_slot_size, relic_slot_size)
		s.pivot_offset = s.size * 0.5
		s.position = Vector2(pad + (i % cols) * (relic_slot_size + relic_slot_gap), pad + head + (i / cols) * (relic_slot_size + relic_slot_gap))
		_bar.add_child(s)
		_slots.append(s)

func _build_tooltip() -> void:
	_tooltip = Control.new()
	_tooltip.name = "RelicTooltip"
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.visible = false
	_tooltip.z_index = 20 # above a slot that is mid-pulse
	_root.add_child(_tooltip)
	_tip_bg = _steel_rect(Vector2(relic_tooltip_width, 110.0), 10.0, 0.97)
	_tooltip.add_child(_tip_bg)
	_tip_name = _label("", 19, Color(0.95, 0.98, 1.0))
	_tip_name.position = Vector2(14.0, 8.0)
	_tooltip.add_child(_tip_name)
	_tip_tag = _label("", 11, RelicDefs.CYAN)
	_tip_tag.position = Vector2(14.0, 34.0)
	_tooltip.add_child(_tip_tag)
	_tip_desc = _label("", 14, Color(0.8, 0.88, 0.95))
	_tip_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_desc.position = Vector2(14.0, 54.0)
	_tip_desc.size = Vector2(relic_tooltip_width - 28.0, 60.0)
	_tooltip.add_child(_tip_desc)

func _build_manifest() -> void:
	_manifest = Control.new()
	_manifest.name = "RelicManifest"
	_manifest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_manifest.visible = false
	_manifest.z_index = 30
	_manifest.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_manifest)
	var sz := Vector2(1160.0, 560.0)
	var panel := Control.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -sz.x * 0.5
	panel.offset_top = -sz.y * 0.5
	panel.offset_right = sz.x * 0.5
	panel.offset_bottom = sz.y * 0.5
	_manifest.add_child(panel)
	panel.add_child(_steel_rect(sz, 22.0, 0.96))
	var pg0 := Control.new()
	pg0.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(pg0)
	_pages = [pg0]
	var title := _label("TOTEMS // TECHNO COMBAT & UTILITY AUGMENTS", 26, Color(0.95, 0.98, 1.0))
	title.position = Vector2(30.0, 16.0)
	pg0.add_child(title)
	var sub := _label("INFINITY TRACK // EQUIPMENT MANIFEST", 13, Color(0.4, 0.8, 0.95))
	sub.position = Vector2(32.0, 52.0)
	pg0.add_child(sub)
	var cell := Vector2((sz.x - 60.0) / 4.0, (sz.y - 100.0) / 4.0)
	var ids := RelicDefs.ids()
	for i in ids.size():
		var def := RelicDefs.get_def(ids[i])
		var e := Control.new()
		e.mouse_filter = Control.MOUSE_FILTER_IGNORE
		e.position = Vector2(30.0 + (i % 4) * cell.x, 84.0 + (i / 4) * cell.y)
		pg0.add_child(e)
		var num := _label("%02d." % int(def["num"]), 13, Color(0.45, 0.8, 0.95))
		num.position = Vector2(0.0, 0.0)
		e.add_child(num)
		var icon := TextureRect.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture = RelicDefs.icon(ids[i])
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.position = Vector2(4.0, 14.0)
		icon.size = Vector2(88.0, 88.0)
		e.add_child(icon)
		var plate := _steel_rect(Vector2(cell.x - 112.0, 96.0), 8.0, 0.9)
		plate.position = Vector2(98.0, 8.0)
		e.add_child(plate)
		var nm := _label(str(def["name"]), 15, Color(0.95, 0.98, 1.0))
		nm.position = Vector2(106.0, 11.0)
		e.add_child(nm)
		var ds := _label(str(def["desc"]), 11, Color(0.78, 0.87, 0.95))
		ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ds.position = Vector2(106.0, 34.0)
		ds.size = Vector2(cell.x - 128.0, 66.0)
		e.add_child(ds)
		_manifest_entries[ids[i]] = e
	_build_boss_pages(panel, sz)
	_page_label = _label("", 12, Color(0.45, 0.85, 1.0))
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_page_label.position = Vector2(sz.x - 470.0, 20.0)
	_page_label.size = Vector2(440.0, 18.0)
	panel.add_child(_page_label)
	_show_page(0)

func _texture_rect(tex: Texture2D, pos: Vector2, sz: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.position = pos
	t.size = sz
	return t

## Three manifest pages for the nine boss sets: one row per boss (emblem, name, car) and its five totems.
func _build_boss_pages(panel: Control, sz: Vector2) -> void:
	var bosses: Array = _bosses()
	var row_h := 156.0
	var head_w := 176.0
	var card_w := (sz.x - 60.0 - head_w) / 5.0
	for p in int(ceil(float(bosses.size()) / 3.0)):
		var pg := Control.new()
		pg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(pg)
		_pages.append(pg)
		var title := _label("BOSS TOTEMS // PART %d" % (p + 1), 26, Color(0.95, 0.98, 1.0))
		title.position = Vector2(30.0, 16.0)
		pg.add_child(title)
		var note := str(manager.get("manifest_subtitle")) if manager != null and manager.get("manifest_subtitle") != null else ""
		var sub := _label("INFINITY TRACK // EQUIPMENT MANIFEST" + (" // " + note if note != "" else ""), 13, Color(0.4, 0.8, 0.95))
		sub.position = Vector2(32.0, 52.0)
		pg.add_child(sub)
		for r in 3:
			var bi := p * 3 + r
			if bi >= bosses.size():
				break
			var boss: Dictionary = bosses[bi]
			var bcol: Color = boss["color"]
			var y := 82.0 + r * row_h
			var head := _steel_rect(Vector2(head_w - 8.0, row_h - 10.0), 10.0, 0.9)
			head.position = Vector2(30.0, y)
			(head.material as ShaderMaterial).set_shader_parameter("edge", bcol)
			pg.add_child(head)
			var num := _label("%02d." % int(boss["num"]), 13, bcol)
			num.position = Vector2(38.0, y + 4.0)
			pg.add_child(num)
			pg.add_child(_texture_rect(RelicDefs.emblem(str(boss["id"])), Vector2(30.0 + (head_w - 8.0 - 74.0) * 0.5, y + 8.0), Vector2(74.0, 74.0)))
			var bname := _label(str(boss["name"]), 14, Color(0.95, 0.98, 1.0))
			bname.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			bname.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			bname.position = Vector2(36.0, y + 84.0)
			bname.size = Vector2(head_w - 20.0, 36.0)
			pg.add_child(bname)
			var car := _label(str(boss["car"]), 11, bcol)
			car.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			car.position = Vector2(36.0, y + 124.0)
			car.size = Vector2(head_w - 20.0, 16.0)
			pg.add_child(car)
			var set_ids: Array[String] = RelicDefs.boss_set(str(boss["id"]))
			for i in set_ids.size():
				var def := RelicDefs.get_def(set_ids[i])
				var e := Control.new()
				e.mouse_filter = Control.MOUSE_FILTER_IGNORE
				e.position = Vector2(30.0 + head_w + i * card_w, y)
				pg.add_child(e)
				var plate := _steel_rect(Vector2(card_w - 6.0, row_h - 10.0), 8.0, 0.9)
				e.add_child(plate)
				e.add_child(_texture_rect(RelicDefs.icon(set_ids[i]), Vector2(4.0, 6.0), Vector2(56.0, 56.0)))
				var tag := _label("%02d." % int(def["num"]), 11, bcol)
				tag.position = Vector2(64.0, 5.0)
				e.add_child(tag)
				var nm := _label(str(def["name"]), 12, Color(0.95, 0.98, 1.0))
				nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				nm.position = Vector2(64.0, 19.0)
				nm.size = Vector2(card_w - 76.0, 44.0)
				e.add_child(nm)
				var ds := _label(str(def["desc"]), 11, Color(0.78, 0.87, 0.95))
				ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				ds.position = Vector2(8.0, 66.0)
				ds.size = Vector2(card_w - 22.0, 76.0)
				e.add_child(ds)
				_manifest_entries[set_ids[i]] = e

func _show_page(page: int) -> void:
	_page = posmod(page, maxi(_pages.size(), 1))
	for i in _pages.size():
		(_pages[i] as Control).visible = i == _page
	if _page_label != null:
		_page_label.text = "PAGE %d / %d   //   KEYS 1-%d OR MOUSE WHEEL" % [_page + 1, _pages.size(), _pages.size()]

## Mouse wheel turns manifest pages while the manifest is held open.
func _input(event: InputEvent) -> void:
	if _manifest == null or not _manifest.visible or not (event is InputEventMouseButton) or not event.pressed:
		return
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_show_page(_page + 1)
	elif mb.button_index == MOUSE_BUTTON_WHEEL_UP:
		_show_page(_page - 1)

## Boss Totems box: empty until a boss totem is owned; owned ones fill it in pickup order (no emblems, no locked slots).
func _build_boss_rack() -> void:
	var pad := 9.0
	var head := 20.0
	var cap := 0
	for b in _bosses():
		cap += RelicDefs.boss_set(str((b as Dictionary)["id"])).size()
	var sz := Vector2(boss_box_width, pad * 2.0 + head + 3.0 * (boss_slot_size + boss_slot_gap))
	_boss_rack = Control.new()
	_boss_rack.name = "BossRelicRack"
	_boss_rack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_rack.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_boss_rack.offset_left = -boss_rack_offset.x - sz.x
	_boss_rack.offset_right = -boss_rack_offset.x
	_boss_rack.offset_top = boss_rack_offset.y
	_boss_rack.offset_bottom = boss_rack_offset.y + sz.y
	_boss_rack.visible = false
	_root.add_child(_boss_rack)
	var bg := _steel_rect(sz, 10.0)
	(bg.material as ShaderMaterial).set_shader_parameter("edge", Color(1.0, 0.3, 0.9))
	(bg.material as ShaderMaterial).set_shader_parameter("edge2", Color(0.25, 0.9, 1.0))
	_boss_rack.add_child(bg)
	_hud_only.append(bg)
	_rack_bg = bg
	# the inventory version: an inset dark box with a neon outline, shown only while docked
	_boss_panel = Panel.new()
	_boss_panel.name = "BossTotemsBox"
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.04, 0.07, 0.9)
	sb.border_color = Color(1.0, 0.3, 0.9, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	_boss_panel.add_theme_stylebox_override("panel", sb)
	_boss_rack.add_child(_boss_panel)
	_boss_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boss_panel_title = _label(boss_box_title, 20, Color(1.0, 0.55, 0.95))
	_boss_panel_title.position = Vector2(12.0, 4.0)
	_boss_panel_title.visible = false
	_boss_rack.add_child(_boss_panel_title)
	var title := _label("BOSS TOTEMS", 13, Color(0.92, 0.97, 1.0))
	title.position = Vector2(pad + 2.0, pad - 5.0)
	_boss_rack.add_child(title)
	_hud_only.append(title)
	_rack_title = title
	_boss_count = _label("00 / 45", 11, Color(1.0, 0.5, 0.92))
	_boss_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_boss_count.position = Vector2(sz.x - pad - 100.0, pad - 3.0)
	_boss_count.size = Vector2(98.0, 16.0)
	_boss_rack.add_child(_boss_count)
	_boss_slots.clear()
	_boss_slots.resize(cap)
	for i in cap:
		var s := RelicSlot.new()
		s.index = i
		s.font = _font
		s.show_number = false
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s.size = Vector2(boss_slot_size, boss_slot_size)
		s.pivot_offset = s.size * 0.5
		s.visible = false
		_boss_rack.add_child(s)
		_boss_slots[i] = s
	_place_boss_slots(boss_slot_size, 8, 8.0, 28.0)

## Lays the boss slots out as a left-to-right grid of cell-sized slots, `cols` per row.
func _place_boss_slots(cell: float, cols: int, pad: float, head: float) -> void:
	var gap := boss_slot_gap
	for i in _boss_slots.size():
		var s: RelicSlot = _boss_slots[i]
		s.position = Vector2(pad + (i % cols) * (cell + gap), head + (i / cols) * (cell + gap))
		s.size = Vector2(cell, cell)
		s.pivot_offset = s.size * 0.5
		s.queue_redraw()

## Biggest cell (<= boss_box_max_slot) at which every possible boss totem fits the area; places the slots and returns the cell.
func _fit_boss_slots(area: Vector2, pad: float, head: float) -> float:
	var n := 24 # room for this many at full size; more owned totems shrink the slots to fit
	for sl in _boss_slots:
		if (sl as RelicSlot).relic_id != "":
			n = maxi(n, (sl as RelicSlot).index + 1)
	var gap := boss_slot_gap
	var cell := boss_box_max_slot
	var cols := 1
	while cell > 12.0:
		cols = maxi(int(floor((area.x - pad * 2.0 + gap) / (cell + gap))), 1)
		var rows := int(ceil(float(n) / float(cols)))
		if rows * (cell + gap) - gap <= area.y - head - pad:
			break
		cell -= 1.0
	_place_boss_slots(cell, cols, pad, head)
	return cell

## The boss sets on show: all of relic_defs.gd BOSSES minus the manager's hidden_boss_sets.
func _bosses() -> Array:
	var hidden = manager.get("hidden_boss_sets") if manager != null else null
	if not (hidden is PackedStringArray) or (hidden as PackedStringArray).is_empty():
		return RelicDefs.BOSSES
	var out: Array = []
	for b in RelicDefs.BOSSES:
		if not (hidden as PackedStringArray).has(str((b as Dictionary)["id"])):
			out.append(b)
	return out

## Where a boss totem sits in the box (-1 if it is not shown).
func _boss_slot_of(id: String) -> int:
	for i in _boss_slots.size():
		if (_boss_slots[i] as RelicSlot).relic_id == id:
			return i
	return -1

func _boss_owned() -> Array:
	if manager == null or manager.get("boss_owned") == null:
		return []
	var o: Array = manager.get("boss_owned")
	return o

# ---------------------------------------------------------------- state

func _owned() -> Array:
	if manager == null:
		return []
	var o: Array = manager.get("owned")
	return o

func _refresh() -> void:
	var owned := _owned()
	for i in _slots.size():
		var s: RelicSlot = _slots[i]
		s.relic_id = str(owned[i]) if i < owned.size() else ""
		s.queue_redraw()
	_count.text = "%02d / %02d" % [owned.size(), _slot_count()]
	var boss := _boss_owned()
	for i in _boss_slots.size():
		var bs: RelicSlot = _boss_slots[i]
		bs.relic_id = str(boss[i]) if i < boss.size() else ""
		bs.visible = bs.relic_id != ""
		bs.queue_redraw()
	if _dock == null:
		_layout_rack_hud(true)
	else:
		_layout_dock()
	_boss_count.text = "%02d / %02d" % [boss.size(), _boss_slots.size()]
	for id in _manifest_entries:
		(_manifest_entries[id] as Control).modulate = Color(1, 1, 1, 1) if (owned.has(id) or boss.has(id)) else Color(0.45, 0.5, 0.56, 0.4)
	var on: bool = manager == null or bool(manager.get("relics_poc_enabled"))
	_bar.visible = on and (not totem_bar_in_inventory or _dock != null)
	_boss_rack.visible = _bar.visible and (_dock != null or not boss.is_empty())

func _on_relic_added(id: String, slot: int) -> void:
	_refresh()
	if RelicDefs.is_boss(id):
		if manager != null and manager.get("show_pickup_toast") == true: # a real pickup, not a set being installed again
			_flash_rack()
		_pulse(_boss_slot_of(id), 1.45, true)
	else:
		_pulse(slot, 1.45)

func _on_relics_changed(_a = null, _b = null) -> void:
	_refresh()

func _on_enabled_changed(_on: bool) -> void:
	_refresh()

func _on_relic_triggered(id: String) -> void:
	if RelicDefs.is_boss(id):
		if _boss_owned().has(id):
			_pulse(_boss_slot_of(id), 1.3, true)
		return
	var slot := _owned().find(id)
	if slot >= 0:
		_pulse(slot, 1.22)

func _pulse(slot: int, amount: float, boss: bool = false) -> void:
	var list := _boss_slots if boss else _slots
	if slot < 0 or slot >= list.size():
		return
	var s: RelicSlot = list[slot]
	s.flash = 1.0
	s.scale = Vector2.ONE * amount
	s.z_index = 1
	var tw := s.create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "flash", 0.0, 0.4)
	tw.chain().tween_callback(func() -> void: s.z_index = 0)

## Seconds left on a timer-blocked totem (0 = ready / not a timer totem).
func _cooldown_seconds(id: String) -> float:
	var total := 0.0
	if id == "pocket_buckshot":
		total = float(manager.get("pocket_buckshot_cooldown"))
	else:
		total = float(manager.call("_interval", id))
	if total <= 0.0:
		return 0.0
	return float(manager.call("cooldown_fraction", id)) * total

func _update_cooldown_hud() -> void:
	if _cd_hud == null:
		_cd_hud = Control.new()
		_cd_hud.name = "TotemCooldownHud"
		_cd_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(_cd_hud)
	var waiting: Array = []
	if cooldown_hud_enabled and manager != null and is_instance_valid(manager) and bool(manager.get("relics_poc_enabled")):
		for id in _owned():
			var left := _cooldown_seconds(str(id))
			if left > 0.001:
				waiting.append([str(id), left])
	while _cd_slots.size() < waiting.size():
		var s := RelicSlot.new()
		s.font = _font
		s.show_number = false
		s.blackout = true
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cd_hud.add_child(s)
		_cd_slots.append(s)
	var view := _root.size
	for i in _cd_slots.size():
		var s: RelicSlot = _cd_slots[i]
		s.visible = i < waiting.size()
		if not s.visible:
			continue
		var txt := "%ds" % int(ceil(float(waiting[i][1])))
		if s.relic_id != waiting[i][0] or s.count_text != txt or s.count_size != cooldown_hud_font_size:
			s.relic_id = waiting[i][0]
			s.count_text = txt
			s.count_size = cooldown_hud_font_size
			s.queue_redraw()
		s.size = Vector2(cooldown_hud_slot_size, cooldown_hud_slot_size)
		s.position = Vector2(cooldown_hud_offset.x + i * (cooldown_hud_slot_size + cooldown_hud_gap), view.y - cooldown_hud_offset.y - cooldown_hud_slot_size)

func _process(_delta: float) -> void:
	_update_cooldown_hud()
	if totem_bar_in_inventory and _dock == null and ((manager != null and is_instance_valid(manager)) or (hub_player != null and is_instance_valid(hub_player))):
		_try_dock()
	if manager == null or not is_instance_valid(manager) or not _bar.visible:
		_tooltip.visible = false
		_manifest.visible = false
		return
	if _dock != null and not _bar.is_visible_in_tree(): # inventory closed: only the manifest key is watched
		_tooltip.visible = false
		_tick_manifest()
		return
	for item in _slots + _boss_slots:
		var s: RelicSlot = item
		if s.relic_id == "":
			continue
		var cd: float = manager.call("cooldown_fraction", s.relic_id)
		if absf(cd - s.cooldown) > 0.004 or s.flash > 0.0:
			s.cooldown = cd
			s.queue_redraw()
	_tick_manifest()
	_update_hover()

func _tick_manifest() -> void:
	if not manifest_enabled:
		_manifest.visible = false
		return
	var code := OS.find_keycode_from_string(relic_inspect_key)
	_manifest.visible = code != KEY_NONE and Input.is_key_pressed(code)
	if _manifest.visible:
		var pressed := -1
		for i in _pages.size():
			if Input.is_physical_key_pressed(KEY_1 + i):
				pressed = i
		if pressed >= 0 and not _page_keys_down:
			_show_page(pressed)
		_page_keys_down = pressed >= 0

# ---------------------------------------------------------------- Totem Bar inside the inventory's Totems box

## Moves the bar and the boss rack into the inventory screen's Totems box (player.inventory_ui, node "TotemsBox").
## The inventory script is not edited: the two controls become children of its box and ignore the mouse.
func _try_dock() -> void:
	_dock_tries += 1
	var player = manager.get("player") if manager != null else hub_player
	var inv = player.get("inventory_ui") if player != null and is_instance_valid(player) else null
	var box: Control = (inv as Node).find_child("TotemsBox", true, false) as Control if inv is Node and is_instance_valid(inv) else null
	if box == null:
		if _dock_tries >= 180 and manager == null: # the hub: nothing to show without the box
			set_process(false)
		elif _dock_tries >= 180: # no Totems box in this scene: fall back to the corner bar
			totem_bar_in_inventory = false
			_refresh()
		return
	_dock = Control.new()
	_dock.name = "TotemDock"
	_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_dock)
	_dock.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bar.reparent(_dock, false)
	_boss_rack.reparent(_dock, false)
	for n in _hud_only:
		(n as CanvasItem).visible = false
	_boss_panel.visible = true
	_boss_panel_title.visible = true
	layer = totem_inventory_layer
	box.resized.connect(_layout_dock)
	tree_exiting.connect(func() -> void:
		if is_instance_valid(_dock):
			_dock.queue_free())
	_layout_dock()
	_refresh()

## A boss totem was just picked up: the boss totem panel leaves the inventory box, shows on the HUD (bottom left, above the
## SHIELD bar) for boss_rack_flash_seconds, fades and goes back.
func _flash_rack() -> void:
	if _dock == null or not is_instance_valid(_dock) or boss_rack_flash_seconds <= 0.0:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	if _boss_rack.get_parent() != _root:
		_boss_rack.reparent(_root, false)
		_rack_bg.visible = true
		_rack_title.visible = true
		_boss_panel.visible = false
		_boss_panel_title.visible = false
		_layout_rack_hud(false)
	_boss_rack.modulate.a = 1.0
	_flash_tween = create_tween()
	_flash_tween.tween_interval(boss_rack_flash_seconds)
	_flash_tween.tween_property(_boss_rack, "modulate:a", 0.0, maxf(boss_rack_flash_fade_seconds, 0.01))
	_flash_tween.tween_callback(_redock_rack)

func _redock_rack() -> void:
	if _dock == null or not is_instance_valid(_dock):
		return
	_boss_rack.reparent(_dock, false)
	_rack_bg.visible = false
	_rack_title.visible = false
	_boss_panel.visible = true
	_boss_panel_title.visible = true
	_boss_rack.modulate.a = 1.0
	_layout_dock()

## The panel's own HUD layout: the corner (no inventory dock) or bottom left above the SHIELD bar (pickup flash).
func _layout_rack_hud(corner: bool = false) -> void:
	var pad := 9.0
	var head := 24.0
	var step := boss_slot_size + boss_slot_gap
	var cols := maxi(int(floor((boss_box_width - pad * 2.0 + boss_slot_gap) / step)), 1)
	var shown := 0
	for s in _boss_slots:
		if (s as RelicSlot).relic_id != "":
			shown += 1
	var rows := maxi(int(ceil(float(shown) / float(cols))), 1)
	var sz := Vector2(boss_box_width, pad * 2.0 + head - 8.0 + rows * step - boss_slot_gap)
	if corner:
		_boss_rack.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_boss_rack.offset_left = -boss_rack_offset.x - sz.x
		_boss_rack.offset_right = -boss_rack_offset.x
		_boss_rack.offset_top = boss_rack_offset.y
		_boss_rack.offset_bottom = boss_rack_offset.y + sz.y
	else:
		_boss_rack.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_boss_rack.offset_left = boss_rack_flash_offset.x
		_boss_rack.offset_right = boss_rack_flash_offset.x + sz.x
		_boss_rack.offset_top = -boss_rack_flash_offset.y - sz.y
		_boss_rack.offset_bottom = -boss_rack_flash_offset.y
	_rack_bg.size = sz
	((_rack_bg as ColorRect).material as ShaderMaterial).set_shader_parameter("size", sz)
	_place_boss_slots(boss_slot_size, cols, pad, pad + head - 8.0)
	_boss_count.position = Vector2(sz.x - pad - 100.0, pad - 3.0)
	_boss_count.size = Vector2(98.0, 16.0)

func _layout_dock() -> void:
	if _dock == null or not is_instance_valid(_dock):
		return
	var box := (_dock.get_parent() as Control).size
	var m := totem_box_margin
	# Boss Totems box on the right: empty until the player owns a boss totem
	var rack_w := boss_box_width
	var rack_docked := _boss_rack.get_parent() == _dock
	if rack_docked:
		var rsz := Vector2(rack_w, box.y - m.y * 2.0)
		_boss_rack.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_boss_rack.position = Vector2(box.x - m.x - rack_w, m.y)
		_boss_rack.size = rsz
		_fit_boss_slots(rsz, 9.0, 34.0)
		_boss_count.position = Vector2(rack_w - 108.0, 9.0)
		_boss_count.size = Vector2(98.0, 16.0)
	# the totem slots on the left, under the box header
	var n := _slots.size()
	var cols := clampi(relic_bar_columns, 1, maxi(n, 1))
	var rows := int(ceil(float(n) / float(cols)))
	var gap := totem_box_slot_gap
	var avail := Vector2(box.x - m.x * 2.0 - rack_w - totem_box_rack_spacing, box.y - totem_box_header_height - m.y)
	var ss := floorf(minf((avail.x - (cols - 1) * gap) / cols, (avail.y - (rows - 1) * gap) / rows))
	ss = maxf(ss, 12.0)
	_bar.position = Vector2(m.x, totem_box_header_height)
	_bar.size = Vector2(cols * (ss + gap) - gap, rows * (ss + gap) - gap)
	for i in n:
		var s: RelicSlot = _slots[i]
		s.position = Vector2((i % cols) * (ss + gap), (i / cols) * (ss + gap))
		s.size = Vector2(ss, ss)
		s.pivot_offset = s.size * 0.5
		s.queue_redraw()
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_count.position = Vector2(2.0, 16.0 - totem_box_header_height)
	_count.size = Vector2(130.0, 20.0)

func _update_hover() -> void:
	var all := _slots + _boss_slots
	var hov := -1
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _manifest.visible:
		var mp := _root.get_global_mouse_position()
		for i in all.size():
			var s: RelicSlot = all[i]
			if s.relic_id != "" and s.is_visible_in_tree() and s.get_global_rect().has_point(mp):
				hov = i
				break
	if hov != _hover:
		if _hover >= 0 and _hover < all.size():
			(all[_hover] as RelicSlot).hovered = false
			(all[_hover] as RelicSlot).queue_redraw()
		_hover = hov
		if hov >= 0:
			var s: RelicSlot = all[hov]
			s.hovered = true
			s.queue_redraw()
			var def := RelicDefs.get_def(s.relic_id)
			_tip_name.text = "%02d. %s" % [int(def["num"]), str(def["name"])]
			if def.has("boss"):
				_tip_tag.text = "%s // %s" % [str(RelicDefs.boss_def(str(def["boss"]))["name"]), str(def["tag"])]
			else:
				_tip_tag.text = "TRIGGER // %s" % str(def["tag"])
			_tip_tag.add_theme_color_override("font_color", RelicDefs.color_of(s.relic_id))
			_tip_desc.text = str(def["desc"])
	_tooltip.visible = hov >= 0
	if hov >= 0:
		var wide := maxf(relic_tooltip_width, maxf(_tip_name.get_minimum_size().x, _tip_tag.get_minimum_size().x) + 28.0)
		_tip_desc.size.x = wide - 28.0
		var h := 62.0 + maxf(float(_tip_desc.get_line_count() * _tip_desc.get_line_height()), 18.0)
		var tsz := Vector2(wide, h)
		_tip_bg.size = tsz
		(_tip_bg.material as ShaderMaterial).set_shader_parameter("size", tsz)
		var mp := _root.get_global_mouse_position()
		var view := _root.size
		_tooltip.position = Vector2(clampf(mp.x + 18.0, 4.0, view.x - tsz.x - 4.0), clampf(mp.y + 20.0, 4.0, view.y - tsz.y - 4.0))
