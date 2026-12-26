extends Control
## Character Select screen (runs between Main Menu PLAY and hub gameplay).
##
## Builds one selectable card per entry in character_roster.gd. Selecting a card
## reveals its profile/loadout panel and enables the PLAY button.
##
## Signals (the hub listens to these):
##   character_confirmed(profile) - PLAY pressed; profile already locked into player state
##   back_requested()             - BACK pressed; screen removes itself

signal character_confirmed(profile: Dictionary)
signal back_requested
## Emitted when a class card is clicked (before PLAY) so the hub can recolor the bench character.
signal character_previewed(profile: Dictionary)

const CharacterRoster := preload("res://scripts/character_roster.gd")
const Ascension := preload("res://scripts/ascension.gd")

## Dec 22: five-point star drawn with polygons (no font glyph needed).
class AscStar extends Control:
	var fill: Color = Color(1.0, 0.82, 0.25)
	var edge: Color = Color(1.0, 0.82, 0.25)
	var filled: bool = true
	func _init(sz: float = 18.0) -> void:
		custom_minimum_size = Vector2(sz, sz)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func setup(is_filled: bool, fill_color: Color, edge_color: Color) -> void:
		filled = is_filled
		fill = fill_color
		edge = edge_color
		queue_redraw()
	func _draw() -> void:
		var c := size * 0.5
		var ro := minf(size.x, size.y) * 0.5
		var ri := ro * 0.42
		var pts := PackedVector2Array()
		for i in 10:
			var a := -PI * 0.5 + float(i) * PI / 5.0
			var r := ro if i % 2 == 0 else ri
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		if filled:
			draw_colored_polygon(pts, fill)
		var line := pts.duplicate()
		line.append(pts[0])
		draw_polyline(line, edge, 1.6, true)

## Hover tip carriers (styled tooltip from Ascension.make_tip).
class AscTile extends Button:
	const _Asc := preload("res://scripts/ascension.gd")
	func _make_custom_tooltip(for_text: String) -> Object:
		return _Asc.make_tip(for_text)

class AscBadge extends PanelContainer:
	const _Asc := preload("res://scripts/ascension.gd")
	func _make_custom_tooltip(for_text: String) -> Object:
		return _Asc.make_tip(for_text)

const UI_FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf"

const CYAN := Color(0.18, 0.92, 1.0)
const MAGENTA := Color(1.0, 0.26, 0.84)
const TEXT_MAIN := Color(0.88, 0.97, 1.0)
const TEXT_DIM := Color(0.58, 0.70, 0.82)

# Keys the white studio background out of AutoSprite / portrait art
const WHITE_KEY_SHADER := """shader_type canvas_item;
uniform float key_threshold = 0.93;
uniform float key_softness = 0.28;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float m = min(min(c.r, c.g), c.b);
	float a = 1.0 - smoothstep(key_threshold - key_softness, key_threshold, m);
	COLOR = vec4(c.rgb, c.a * a) * COLOR;
}
"""

# Same white-key as above, then splits the portrait into two palette halves (left A / right B) for the neon classes
const PALETTE_PORTRAIT_SHADER := """shader_type canvas_item;
uniform float key_threshold = 0.93;
uniform float key_softness = 0.28;
uniform vec4 half_a : source_color;
uniform vec4 half_b : source_color;
uniform vec4 glow_a : source_color;
uniform vec4 seam : source_color;
uniform float glow_strength = 0.6;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float m = min(min(c.r, c.g), c.b);
	float a = 1.0 - smoothstep(key_threshold - key_softness, key_threshold, m);
	float lum = dot(c.rgb, vec3(0.33, 0.34, 0.33));
	float side = smoothstep(0.495, 0.505, UV.x);
	vec3 tint = mix(half_a.rgb, half_b.rgb, side);
	vec3 col = tint * (0.35 + lum * 1.5) + mix(glow_a.rgb * glow_strength, vec3(0.0), side) * lum;
	col += seam.rgb * (1.0 - smoothstep(0.0, 0.012, abs(UV.x - 0.5))) * 0.8;
	COLOR = vec4(col, c.a * a) * COLOR;
}
""";

@export var fade_duration: float = 0.35
## Class card size (height is 40% shorter than the old 400 so all cards sit side by side on screen).
@export var card_size: Vector2 = Vector2(110, 112)
## Profile panel never gets narrower than this; the class cards shrink (down to min_card_width) so everything fits the window.
@export var profile_panel_min_width: float = 440.0
@export var min_card_width: float = 80.0
## Gap between a class card's frame and its portrait.
@export var card_frame_inset: int = 5
@export var card_gap: float = 8.0
@export var back_button_position: Vector2 = Vector2(28, 24)
@export var profile_panel_height: float = 490.0
## Stat bars (HP / Over Charge): number of segments, and the value that fills the whole bar.
@export var bar_segments: int = 12
@export var hp_bar_max: float = 160.0
@export var oc_bar_max: float = 140.0
## Darkening of the hub behind Character Select (low so the zoomed bench character stays visible).
@export_range(0.0, 1.0, 0.01) var backdrop_alpha: float = 0.28
## Specialization pips shown next to the label (lit = the "+N" level).
@export var spec_pips_total: int = 3

var selected_profile: Dictionary = {}
var _card_styles: Dictionary = {}      # character id -> StyleBoxFlat (normal)
var _cards: Dictionary = {}            # character id -> Button
var _pulse_tween: Tween = null
var _play_pulse_tween: Tween = null
var _locked: bool = false
## Dec 22: dark overlay drawn over locked class cards.
@export var locked_shade_color: Color = Color(0.0, 0.0, 0.0, 0.62)
## Dec 24: lock picture on locked cards (drop the art at this path; a missing file shows no picture and does not crash).
const LOCK_PICTURE_PATH := "res://assets/ui/class_lock.png"
@export var lock_darken: float = 0.7              # modulate of the lock picture (1 = as drawn)
@export var lock_picture_size: Vector2 = Vector2(55, 55) # fits inside the card (Dec 24: halved)
@export var lock_fade_time: float = 0.2           # picture / unlock text cross-fade on hover
@export var lock_text_font_size: int = 12      # starting size, shrinks per card until the longest word fits
@export var lock_text_min_font_size: int = 7
@export var name_font_size: int = 12            # class name strip: starting size, shrinks to fit the card
@export var name_min_font_size: int = 7
var _key_material: ShaderMaterial

var _profile_placeholder: Label
var _profile_content: VBoxContainer
var _name_value: Label
var _age_value: Label
var _hp_value: Label
var _hp_bar: HBoxContainer
var _oc_bar: HBoxContainer
var _spec_pips: HBoxContainer
var _oc_value: Label
var _chips_value: Label
var _spec_value: Label
var _spec_desc: Label
var _weapon_name_value: Label
var _weapon_icon: TextureRect
var _play_btn: Button
var _back_btn: Button

var _seed_edit: LineEdit
var _card_w: float = 190.0
var _panel: PanelContainer
var _asc_btn: Button
var _asc_overlay: Control
var _asc_tiles: Dictionary = {}       # level -> AscTile
var _asc_detail_title: Label
var _asc_detail_text: Label
var _asc_mods: VBoxContainer
var _asc_stars_label: Label
var _asc_hover: int = 0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var sh := Shader.new()
	sh.code = WHITE_KEY_SHADER
	_key_material = ShaderMaterial.new()
	_key_material.shader = sh
	_apply_ui_font()
	_build_ui()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, fade_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

# ---------------------------------------------------------------- UI build

## JetBrains Mono for every control on this screen (theme default font is inherited by children).
func _apply_ui_font() -> void:
	var f: Font = null
	if ResourceLoader.exists(UI_FONT_PATH):
		f = load(UI_FONT_PATH) as Font
	if f == null and FileAccess.file_exists(UI_FONT_PATH):
		var ff := FontFile.new()
		ff.data = FileAccess.get_file_as_bytes(UI_FONT_PATH)
		f = ff
	if f != null:
		var th := Theme.new()
		th.default_font = f
		theme = th

func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.01, 0.02, 0.05, backdrop_alpha)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 56)
	margin.add_theme_constant_override("margin_right", 56)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 18)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)

	var title := Label.new()
	title.text = "CHARACTER SELECT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", CYAN)
	title.add_theme_color_override("font_outline_color", Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 0.75))
	title.add_theme_constant_override("outline_size", 6)
	root.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "CHOOSE YOUR PASSENGER // CAR 999"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", TEXT_DIM)
	subtitle.visible = false # frees the height the profile card needs
	root.add_child(subtitle)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 36)
	root.add_child(body)

	# Roster cards (one per character in the data roster)
	var roster := HBoxContainer.new()
	roster.alignment = BoxContainer.ALIGNMENT_CENTER
	roster.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	roster.add_theme_constant_override("separation", int(card_gap))
	# Fit: cards share whatever width is left after margins, gaps and the profile panel
	var n := maxi(CharacterRoster.get_characters().size(), 1)
	var avail := profile_panel_min_width - card_gap * (n - 1) # the strip is as wide as the profile card below it
	_card_w = clampf(avail / n, min_card_width, card_size.x)
	for c in CharacterRoster.get_characters():
		roster.add_child(_make_character_card(c))

	var body_spacer := Control.new() # left: the hub's zoomed bench character shows through here
	body_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(body_spacer)
	var prof_panel := _build_profile_panel()
	prof_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	var right_col := VBoxContainer.new() # right side: class card strip on top, profile card under it
	right_col.add_theme_constant_override("separation", 10)
	right_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	roster.alignment = BoxContainer.ALIGNMENT_BEGIN
	right_col.add_child(roster)
	right_col.add_child(prof_panel)
	body.add_child(right_col)

	# Bottom bar: BACK (left) ... PLAY (right)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 18)
	root.add_child(bottom)

	# Dec 21: BACK sits top-left (it used to be bottom-left)
	_back_btn = _make_button("BACK", false, Vector2(160, 46))
	_back_btn.pressed.connect(_on_back_pressed)
	_back_btn.position = Vector2(back_button_position)
	_back_btn.size = _back_btn.custom_minimum_size
	add_child(_back_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(spacer)

	_asc_btn = _make_button("GALAXY", false, Vector2(260, 58))
	_asc_btn.disabled = true
	_asc_btn.tooltip_text = "Select a character first"
	_asc_btn.pressed.connect(_open_ascension_menu)
	bottom.add_child(_asc_btn)

	_seed_edit = LineEdit.new()
	_seed_edit.placeholder_text = "Seed (blank = random)"
	_seed_edit.custom_minimum_size = Vector2(260, 50)
	_seed_edit.max_length = 8
	_seed_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(_seed_edit)

	_play_btn = _make_button("PLAY", true, Vector2(320, 58))
	_play_btn.disabled = true
	_play_btn.tooltip_text = "Select a character first"
	_play_btn.pressed.connect(_on_play_pressed)
	bottom.add_child(_play_btn)

func _make_character_card(c: Dictionary) -> Button:
	var card := Button.new()
	card.custom_minimum_size = Vector2(_card_w, card_size.y)
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.focus_mode = Control.FOCUS_NONE

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.05, 0.09, 0.92)
	sb.set_border_width_all(2)
	sb.border_color = Color(0.30, 0.40, 0.52, 0.75)
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_top_left = 3
	sb.corner_radius_bottom_right = 3
	sb.shadow_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.0)
	sb.shadow_size = 0
	var hover := sb.duplicate() as StyleBoxFlat
	hover.border_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.8)
	hover.bg_color = Color(0.05, 0.07, 0.12, 0.95)
	card.add_theme_stylebox_override("normal", sb)
	card.add_theme_stylebox_override("hover", hover)
	card.add_theme_stylebox_override("pressed", hover)
	card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	var inner := MarginContainer.new()
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inner.add_theme_constant_override(side, card_frame_inset)
	card.add_child(inner)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(vb)

	var portrait := TextureRect.new()
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED # fills the whole frame (art is cropped, not letterboxed)
	portrait.clip_contents = true
	portrait.material = _key_material
	if c.has("palette"):
		var pal: Dictionary = c["palette"]
		var psh := Shader.new()
		psh.code = PALETTE_PORTRAIT_SHADER
		var pm := ShaderMaterial.new()
		pm.shader = psh
		pm.set_shader_parameter("half_a", pal.get("half_a", Color.WHITE))
		pm.set_shader_parameter("half_b", pal.get("half_b", Color.BLACK))
		pm.set_shader_parameter("glow_a", pal.get("glow_a", Color.BLACK))
		pm.set_shader_parameter("seam", pal.get("seam", Color.WHITE))
		portrait.material = pm
	if bool(c.get("portrait_plain", false)): # Dec 20 class portraits: black background art, shown as it is (no white key)
		portrait.material = null
	var tex := CharacterRoster.load_texture(str(c.get("portrait_path", "")))
	if tex != null and c.has("portrait_region"):
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = c["portrait_region"]
		portrait.texture = atlas
	else:
		portrait.texture = tex
	vb.add_child(portrait)

	# Name strip along the bottom edge of the portrait
	var name_lbl := Label.new()
	name_lbl.text = str(c.get("name", "???")).to_upper()
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	name_lbl.offset_left = card_frame_inset
	name_lbl.offset_right = -card_frame_inset
	name_lbl.offset_bottom = -card_frame_inset
	name_lbl.offset_top = -card_frame_inset - 22
	# Dec 24: shrink the name until it fits inside the card (long names like TRAIN RUNNER used to spill out)
	var name_px := name_font_size
	var name_font: Font = name_lbl.get_theme_font("font")
	var name_room: float = _card_w - 2.0 * card_frame_inset - 6.0
	while name_px > name_min_font_size and name_font.get_string_size(name_lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_px).x > name_room:
		name_px -= 1
	name_lbl.add_theme_font_size_override("font_size", name_px)
	name_lbl.add_theme_color_override("font_color", TEXT_MAIN)
	var strip := StyleBoxFlat.new()
	strip.bg_color = Color(0.0, 0.0, 0.0, 0.72)
	name_lbl.add_theme_stylebox_override("normal", strip)
	card.add_child(name_lbl)

	# Selection bar under the card (lit only for the selected class)
	var sel_bar := ColorRect.new()
	sel_bar.color = CYAN
	sel_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sel_bar.anchor_left = 0.08
	sel_bar.anchor_right = 0.92
	sel_bar.anchor_top = 1.0
	sel_bar.anchor_bottom = 1.0
	sel_bar.offset_top = 3
	sel_bar.offset_bottom = 7
	sel_bar.visible = false
	card.add_child(sel_bar)
	card.set_meta("sel_bar", sel_bar)

	var cid := str(c.get("id", ""))
	_card_styles[cid] = sb
	_cards[cid] = card
	card.pressed.connect(_on_card_pressed.bind(c))
	if not CharacterRoster.is_unlocked(c): # Dec 22: locked class = dimmed card + LOCKED overlay, selecting is blocked in _on_card_pressed
		var shade := ColorRect.new()
		shade.set_anchors_preset(Control.PRESET_FULL_RECT)
		shade.color = locked_shade_color
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(shade)
		# Dec 24: lock picture centred on the card; hovering fades it out and fades the unlock hint in
		var lock_tex: Texture2D = CharacterRoster.load_texture(LOCK_PICTURE_PATH) # null when the file is missing
		var lock_pic := TextureRect.new()
		lock_pic.texture = lock_tex # null (file not dropped in yet) just shows nothing
		lock_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock_pic.set_anchors_preset(Control.PRESET_CENTER)
		lock_pic.offset_left = -lock_picture_size.x * 0.5
		lock_pic.offset_right = lock_picture_size.x * 0.5
		lock_pic.offset_top = -lock_picture_size.y * 0.5
		lock_pic.offset_bottom = lock_picture_size.y * 0.5
		lock_pic.modulate = Color(lock_darken, lock_darken, lock_darken, 1.0)
		lock_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(lock_pic)
		var lock_lbl := Label.new()
		lock_lbl.text = str(c.get("lock_reason", "LOCKED"))
		lock_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD # whole words only, the font shrinks instead of splitting a word
		lock_lbl.clip_text = true
		lock_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		lock_lbl.offset_left = card_frame_inset + 2
		lock_lbl.offset_right = -(card_frame_inset + 2)
		lock_lbl.offset_top = card_frame_inset
		lock_lbl.offset_bottom = -card_frame_inset # name fades on hover, so the reason may use the whole card
		lock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lock_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lock_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lock_font_px := lock_text_font_size
		var lock_font: Font = lock_lbl.get_theme_font("font")
		var lock_room: float = _card_w - 2.0 * (card_frame_inset + 2) - 2.0
		while lock_font_px > lock_text_min_font_size:
			var widest := 0.0
			for w in lock_lbl.text.split(" "):
				widest = maxf(widest, lock_font.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, lock_font_px).x)
			if widest <= lock_room:
				break
			lock_font_px -= 1
		lock_lbl.add_theme_font_size_override("font_size", lock_font_px)
		lock_lbl.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3))
		lock_lbl.modulate.a = 0.0
		card.add_child(lock_lbl)
		card.move_child(name_lbl, card.get_child_count() - 1) # Dec 24: class name stays readable above the shade and the lock
		var lock_tw: Array = [null]
		card.mouse_entered.connect(_fade_lock.bind(lock_pic, lock_lbl, true, lock_tw, name_lbl))
		card.mouse_exited.connect(_fade_lock.bind(lock_pic, lock_lbl, false, lock_tw, name_lbl))
	_add_star_badge(card, cid, CharacterRoster.is_unlocked(c))
	return card

func _fade_lock(pic: Control, lbl: Control, hovered: bool, holder: Array, name_ctrl: Control = null) -> void:
	if holder[0] != null and (holder[0] as Tween).is_valid():
		(holder[0] as Tween).kill()
	var tw := create_tween().set_parallel(true)
	tw.tween_property(pic, "modulate:a", 0.0 if hovered else 1.0, lock_fade_time)
	tw.tween_property(lbl, "modulate:a", 1.0 if hovered else 0.0, lock_fade_time)
	if name_ctrl != null: # Dec 24: the class name fades with the lock, only the reason stays
		tw.tween_property(name_ctrl, "modulate:a", 0.0 if hovered else 1.0, lock_fade_time)
	holder[0] = tw

## Dec 22: top-right star + number = how many ascension stars this class has (hover for the highest rule it unlocked).
func _add_star_badge(card: Button, cid: String, unlocked: bool) -> void:
	var stars := Ascension.stars_of(cid)
	if stars <= 0 or not unlocked:
		return
	var badge := AscBadge.new()
	badge.mouse_filter = Control.MOUSE_FILTER_PASS # clicks still reach the card
	badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	badge.offset_right = -6.0
	badge.offset_top = 6.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.03, 0.06, 0.82)
	sb.border_color = Color(1.0, 0.82, 0.25, 0.9)
	sb.set_border_width_all(1)
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_left = 6
	sb.content_margin_left = 5
	sb.content_margin_right = 6
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	badge.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(row)
	var star := AscStar.new(15.0)
	star.setup(true, Color(1.0, 0.82, 0.25), Color(1.0, 0.95, 0.6))
	row.add_child(star)
	var n := Label.new()
	n.text = str(stars)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.add_theme_font_size_override("font_size", 14)
	n.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
	row.add_child(n)
	badge.tooltip_text = "GALAXY %d / %d\nHighest rule unlocked: %s" % [stars, Ascension.MAX_LEVEL, Ascension.level_text(stars)]
	card.add_child(badge)

func _build_profile_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(profile_panel_min_width, profile_panel_height)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel = panel
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.035, 0.055, 0.105, 0.90)
	psb.border_width_left = 4
	psb.border_width_right = 2
	psb.border_width_top = 2
	psb.border_width_bottom = 2
	psb.border_color = Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 0.85)
	psb.corner_radius_top_right = 12
	psb.corner_radius_bottom_left = 12
	psb.corner_radius_top_left = 4
	psb.corner_radius_bottom_right = 4
	psb.shadow_color = Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 0.22)
	psb.shadow_size = 14
	psb.content_margin_left = 26
	psb.content_margin_right = 26
	psb.content_margin_top = 16
	psb.content_margin_bottom = 14
	panel.add_theme_stylebox_override("panel", psb)

	var stack := Control.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(stack)

	_profile_placeholder = Label.new()
	_profile_placeholder.set_anchors_preset(Control.PRESET_FULL_RECT)
	_profile_placeholder.text = "SELECT A PASSENGER\nTO VIEW PROFILE & LOADOUT"
	_profile_placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_profile_placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_profile_placeholder.add_theme_font_size_override("font_size", 16)
	_profile_placeholder.add_theme_color_override("font_color", TEXT_DIM)
	stack.add_child(_profile_placeholder)

	_profile_content = VBoxContainer.new()
	_profile_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_profile_content.add_theme_constant_override("separation", 6)
	_profile_content.visible = false
	stack.add_child(_profile_content)

	var header := Label.new()
	header.text = "PASSENGER PROFILE"
	header.add_theme_font_size_override("font_size", 13)
	header.add_theme_color_override("font_color", MAGENTA)
	_profile_content.add_child(header)

	_name_value = Label.new()
	_name_value.add_theme_font_size_override("font_size", 26)
	_name_value.add_theme_color_override("font_color", Color(1.0, 0.95, 0.99))
	_name_value.add_theme_color_override("font_outline_color", Color(CYAN.r, CYAN.g, CYAN.b, 0.55))
	_name_value.add_theme_constant_override("outline_size", 4)
	_profile_content.add_child(_name_value)

	_profile_content.add_child(_make_divider())

	# Dec 21: stat rows (label left, bar middle, value right), same look as the reference profile card
	_age_value = _add_stat_row("AGE", Color(0.55, 0.9, 1.0))
	_hp_value = _add_stat_row("HP", Color(0.4, 0.95, 1.0), true)
	_hp_bar = _bar_of(_hp_value)
	_oc_value = _add_stat_row("OVER CHARGE", Color(0.78, 0.45, 1.0), true)
	_oc_bar = _bar_of(_oc_value)
	_chips_value = _add_stat_row("STARTING DATA CHIPS", Color(1.0, 0.85, 0.3))
	_profile_content.add_child(_make_divider())

	var weapon_hdr := Label.new()
	weapon_hdr.text = "STARTING WEAPON"
	weapon_hdr.add_theme_font_size_override("font_size", 17)
	weapon_hdr.add_theme_color_override("font_color", CYAN)
	_profile_content.add_child(weapon_hdr)

	# Weapon preview slot
	var slot := PanelContainer.new()
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(0.02, 0.03, 0.06, 0.95)
	ssb.set_border_width_all(1)
	ssb.border_width_left = 3
	ssb.border_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.7)
	ssb.corner_radius_top_right = 8
	ssb.corner_radius_bottom_left = 8
	ssb.shadow_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.18)
	ssb.shadow_size = 8
	ssb.content_margin_left = 14
	ssb.content_margin_right = 14
	ssb.content_margin_top = 6
	ssb.content_margin_bottom = 6
	slot.add_theme_stylebox_override("panel", ssb)
	_profile_content.add_child(slot)

	var slot_row := HBoxContainer.new()
	slot_row.add_theme_constant_override("separation", 18)
	slot.add_child(slot_row)

	_weapon_icon = TextureRect.new()
	_weapon_icon.custom_minimum_size = Vector2(110, 50)
	_weapon_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_weapon_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_weapon_icon.material = _key_material
	slot_row.add_child(_weapon_icon)

	_weapon_name_value = Label.new()
	_weapon_name_value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weapon_name_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_weapon_name_value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_weapon_name_value.add_theme_font_size_override("font_size", 22)
	_weapon_name_value.add_theme_color_override("font_color", Color(1.0, 0.82, 0.97))
	slot_row.add_child(_weapon_name_value)

	_profile_content.add_child(_make_divider())
	var spec_hdr := Label.new()
	spec_hdr.text = "SPECIALIZATION"
	spec_hdr.add_theme_font_size_override("font_size", 17)
	spec_hdr.add_theme_color_override("font_color", CYAN)
	_profile_content.add_child(spec_hdr)
	var spec_row := HBoxContainer.new()
	spec_row.add_theme_constant_override("separation", 12)
	_spec_value = Label.new()
	_spec_value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spec_value.add_theme_font_size_override("font_size", 22)
	_spec_value.add_theme_color_override("font_color", Color(1.0, 0.82, 0.97))
	spec_row.add_child(_spec_value)
	_spec_pips = HBoxContainer.new() # one lit pip per "+" level
	_spec_pips.add_theme_constant_override("separation", 3)
	_spec_pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	spec_row.add_child(_spec_pips)
	_profile_content.add_child(spec_row)
	_spec_desc = Label.new()
	_spec_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_spec_desc.add_theme_font_size_override("font_size", 13)
	_spec_desc.add_theme_color_override("font_color", TEXT_DIM)
	_profile_content.add_child(_spec_desc)

	return panel

## One stat row: LABEL ..... [segmented bar] value. Returns the value label (its "bar" meta holds the bar box, if any).
func _add_stat_row(label_text: String, col: Color, with_bar: bool = false) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 17)
	lbl.add_theme_color_override("font_color", col)
	row.add_child(lbl)
	var val := Label.new()
	val.custom_minimum_size = Vector2(52, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.add_theme_font_size_override("font_size", 22)
	val.add_theme_color_override("font_color", TEXT_MAIN)
	if with_bar:
		var bar := HBoxContainer.new()
		bar.add_theme_constant_override("separation", 2)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for i in bar_segments:
			var seg := ColorRect.new()
			seg.custom_minimum_size = Vector2(9, 16)
			seg.color = Color(0.1, 0.13, 0.2)
			bar.add_child(seg)
		bar.set_meta("color", col)
		row.add_child(bar)
		val.set_meta("bar", bar)
	row.add_child(val)
	_profile_content.add_child(row)
	return val

func _bar_of(val: Label) -> HBoxContainer:
	return val.get_meta("bar") as HBoxContainer

## Lights ceil(value / max_value * segments) bars.
func _fill_bar(bar: HBoxContainer, value: float, max_value: float) -> void:
	var col: Color = bar.get_meta("color")
	var lit := clampi(int(ceil(value / maxf(max_value, 1.0) * float(bar_segments))), 0, bar_segments)
	for i in bar.get_child_count():
		(bar.get_child(i) as ColorRect).color = col if i < lit else Color(0.1, 0.13, 0.2)

func _make_divider() -> ColorRect:
	var d := ColorRect.new()
	d.custom_minimum_size = Vector2(0, 2)
	d.color = Color(CYAN.r, CYAN.g, CYAN.b, 0.28)
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return d

func _make_button(label_text: String, primary: bool, min_size: Vector2) -> Button:
	var b := Button.new()
	b.text = label_text
	b.custom_minimum_size = min_size
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 24 if primary else 18)

	var normal_sb := StyleBoxFlat.new()
	normal_sb.bg_color = Color(0.04, 0.075, 0.14, 0.90) if primary else Color(0.035, 0.055, 0.10, 0.86)
	normal_sb.border_width_left = 5
	normal_sb.border_width_right = 2
	normal_sb.border_width_top = 1
	normal_sb.border_width_bottom = 1
	normal_sb.border_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.95 if primary else 0.72)
	normal_sb.corner_radius_top_right = 8
	normal_sb.corner_radius_bottom_left = 8
	normal_sb.shadow_color = Color(0.15, 0.85, 1.0, 0.22)
	normal_sb.shadow_size = 8

	var hover_sb := normal_sb.duplicate() as StyleBoxFlat
	hover_sb.bg_color = Color(0.12, 0.06, 0.18, 0.94)
	hover_sb.border_color = Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 1.0)
	hover_sb.shadow_color = Color(1.0, 0.24, 0.82, 0.38)
	hover_sb.shadow_size = 14

	var disabled_sb := normal_sb.duplicate() as StyleBoxFlat
	disabled_sb.bg_color = Color(0.05, 0.06, 0.08, 0.55)
	disabled_sb.border_color = Color(0.32, 0.36, 0.42, 0.45)
	disabled_sb.shadow_size = 0

	b.add_theme_stylebox_override("normal", normal_sb)
	b.add_theme_stylebox_override("hover", hover_sb)
	b.add_theme_stylebox_override("focus", hover_sb)
	b.add_theme_stylebox_override("pressed", hover_sb)
	b.add_theme_stylebox_override("disabled", disabled_sb)
	b.add_theme_color_override("font_color", TEXT_MAIN)
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.82, 0.97))
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.50, 0.56, 0.65))
	return b

# ---------------------------------------------------------------- selection

func _on_card_pressed(c: Dictionary) -> void:
	if _locked or not CharacterRoster.is_unlocked(c):
		return
	selected_profile = c
	_highlight_card(str(c.get("id", "")))
	_show_profile(c)
	character_previewed.emit(c)
	_play_btn.text = "PLAY AS %s" % str(c.get("name", "???")).to_upper()
	_refresh_asc_button()
	_enable_play()

func _highlight_card(selected_id: String) -> void:
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	for cid in _card_styles.keys():
		var sb: StyleBoxFlat = _card_styles[cid]
		var card: Button = _cards[cid]
		if cid == selected_id:
			sb.border_color = CYAN
			sb.set_border_width_all(3)
			sb.shadow_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.45)
			sb.shadow_size = 12
			# Hover/pressed share the selected look so the glow stays while hovered
			card.add_theme_stylebox_override("hover", sb)
			card.add_theme_stylebox_override("pressed", sb)
			(card.get_meta("sel_bar") as ColorRect).visible = true
			_pulse_tween = create_tween().set_loops()
			_pulse_tween.tween_property(sb, "shadow_size", 22, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_pulse_tween.tween_property(sb, "shadow_size", 10, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		else:
			sb.border_color = Color(0.30, 0.40, 0.52, 0.75)
			sb.set_border_width_all(2)
			sb.shadow_size = 0
			(card.get_meta("sel_bar") as ColorRect).visible = false

func _show_profile(c: Dictionary) -> void:
	var weapon: Dictionary = c.get("starting_weapon", {})
	_name_value.text = "%s DATA PROFILE" % str(c.get("name", "???")).to_upper()
	_age_value.text = str(c.get("age", "--"))
	var hp := float(c.get("hp", 100))
	var oc := float(c.get("overcharge", 100))
	_hp_value.text = str(int(hp))
	_oc_value.text = str(int(oc))
	_fill_bar(_hp_bar, hp, hp_bar_max)
	_fill_bar(_oc_bar, oc, oc_bar_max)
	_chips_value.text = "$ %d" % int(c.get("starting_chips", 0))
	var spec: Dictionary = c.get("specialization", {})
	_spec_value.text = str(spec.get("label", "NONE"))
	_spec_desc.text = str(spec.get("desc", ""))
	var level := int(round(float(spec.get("stamina_reduction", 0.0))))
	for ch in _spec_pips.get_children():
		ch.queue_free()
	for i in spec_pips_total:
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(12, 12)
		pip.color = CYAN if i < level else Color(0.1, 0.13, 0.2)
		_spec_pips.add_child(pip)
	_weapon_name_value.text = str(weapon.get("name", "NONE")).to_upper()
	_weapon_icon.texture = CharacterRoster.load_texture(str(weapon.get("icon_path", "")))

	_profile_placeholder.visible = false
	_profile_content.visible = true
	# Pop-out: the whole panel punches in when a class is clicked
	if _panel != null:
		_panel.pivot_offset = _panel.size * 0.5
		_panel.scale = Vector2(0.9, 0.9)
		create_tween().tween_property(_panel, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_profile_content.modulate.a = 0.0
	_profile_content.position.x = 18.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_profile_content, "modulate:a", 1.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_profile_content, "position:x", 0.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _enable_play() -> void:
	if not _play_btn.disabled:
		return
	_play_btn.disabled = false
	_play_btn.tooltip_text = ""
	_play_btn.pivot_offset = _play_btn.size * 0.5
	var pop := create_tween()
	pop.tween_property(_play_btn, "scale", Vector2(1.08, 1.08), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(_play_btn, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var normal_sb := _play_btn.get_theme_stylebox("normal") as StyleBoxFlat
	if normal_sb != null:
		_play_pulse_tween = create_tween().set_loops()
		_play_pulse_tween.tween_property(normal_sb, "shadow_size", 18, 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_play_pulse_tween.tween_property(normal_sb, "shadow_size", 8, 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

# ---------------------------------------------------------------- ascension menu (Dec 22)

func _refresh_asc_button() -> void:
	if _asc_btn == null:
		return
	if selected_profile.is_empty():
		_asc_btn.disabled = true
		_asc_btn.text = "GALAXY"
		return
	var cid := str(selected_profile.get("id", ""))
	_asc_btn.disabled = false
	_asc_btn.tooltip_text = ""
	var sel := Ascension.selected_of(cid)
	_asc_btn.text = "GALAXY  %d" % sel if sel > 0 else "GALAXY"

func _asc_panel_style() -> StyleBoxFlat:
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.035, 0.055, 0.105, 0.97)
	psb.border_width_left = 4
	psb.border_width_right = 2
	psb.border_width_top = 2
	psb.border_width_bottom = 2
	psb.border_color = Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 0.85)
	psb.corner_radius_top_right = 12
	psb.corner_radius_bottom_left = 12
	psb.corner_radius_top_left = 4
	psb.corner_radius_bottom_right = 4
	psb.shadow_color = Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 0.25)
	psb.shadow_size = 18
	psb.content_margin_left = 30
	psb.content_margin_right = 30
	psb.content_margin_top = 20
	psb.content_margin_bottom = 20
	return psb

func _open_ascension_menu() -> void:
	if _asc_overlay != null or selected_profile.is_empty() or _locked:
		return
	var cid := str(selected_profile.get("id", ""))
	_asc_tiles.clear()
	_asc_overlay = Control.new()
	_asc_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_asc_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_asc_overlay)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.01, 0.03, 0.82)
	_asc_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_asc_overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _asc_panel_style())
	center.add_child(panel)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	panel.add_child(root)

	# header: kicker + class name on the left, star count on the right
	var head := HBoxContainer.new()
	root.add_child(head)
	var head_l := VBoxContainer.new()
	head_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(head_l)
	var kicker := Label.new()
	kicker.text = "GALAXY"
	kicker.add_theme_font_size_override("font_size", 13)
	kicker.add_theme_color_override("font_color", MAGENTA)
	head_l.add_child(kicker)
	var cname := Label.new()
	cname.text = str(selected_profile.get("name", "???")).to_upper()
	cname.add_theme_font_size_override("font_size", 30)
	cname.add_theme_color_override("font_color", Color(1.0, 0.95, 0.99))
	cname.add_theme_color_override("font_outline_color", Color(CYAN.r, CYAN.g, CYAN.b, 0.55))
	cname.add_theme_constant_override("outline_size", 4)
	head_l.add_child(cname)
	var head_r := HBoxContainer.new()
	head_r.add_theme_constant_override("separation", 8)
	head_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(head_r)
	var hs := AscStar.new(26.0)
	hs.setup(true, Color(1.0, 0.82, 0.25), Color(1.0, 0.95, 0.6))
	head_r.add_child(hs)
	_asc_stars_label = Label.new()
	_asc_stars_label.add_theme_font_size_override("font_size", 24)
	_asc_stars_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
	head_r.add_child(_asc_stars_label)
	root.add_child(_make_divider())

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 34)
	root.add_child(body)

	# left: the 25 stars
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	body.add_child(left)
	var lh := Label.new()
	lh.text = "CHOOSE A GALAXY"
	lh.add_theme_font_size_override("font_size", 17)
	lh.add_theme_color_override("font_color", CYAN)
	left.add_child(lh)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	left.add_child(grid)
	for n in range(1, Ascension.MAX_LEVEL + 1):
		var t := AscTile.new()
		t.custom_minimum_size = Vector2(66, 66)
		t.focus_mode = Control.FOCUS_NONE
		t.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		t.tooltip_text = "GALAXY %d\n%s" % [n, Ascension.level_text(n)]
		var star := AscStar.new(30.0)
		star.name = "Star"
		star.set_anchors_preset(Control.PRESET_FULL_RECT)
		star.offset_left = 12
		star.offset_right = -12
		star.offset_top = 7
		star.offset_bottom = -20
		t.add_child(star)
		var num := Label.new()
		num.name = "Num"
		num.text = str(n)
		num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		num.offset_top = -22
		num.offset_bottom = -3
		num.add_theme_font_size_override("font_size", 13)
		t.add_child(num)
		t.pressed.connect(_on_asc_tile_pressed.bind(n))
		t.mouse_entered.connect(_on_asc_tile_hover.bind(n))
		t.mouse_exited.connect(_on_asc_tile_hover.bind(-1))
		grid.add_child(t)
		_asc_tiles[n] = t
	var std_btn := _make_button("STANDARD RUN  (NO GALAXY)", false, Vector2(0, 40))
	std_btn.add_theme_font_size_override("font_size", 14)
	std_btn.pressed.connect(_on_asc_tile_pressed.bind(0))
	left.add_child(std_btn)

	# right: detail of the hovered star + every modifier that is on
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(470, 0)
	right.add_theme_constant_override("separation", 8)
	body.add_child(right)
	_asc_detail_title = Label.new()
	_asc_detail_title.add_theme_font_size_override("font_size", 22)
	_asc_detail_title.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
	right.add_child(_asc_detail_title)
	_asc_detail_text = Label.new()
	_asc_detail_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_asc_detail_text.custom_minimum_size = Vector2(0, 58)
	_asc_detail_text.add_theme_font_size_override("font_size", 17)
	_asc_detail_text.add_theme_color_override("font_color", TEXT_MAIN)
	right.add_child(_asc_detail_text)
	right.add_child(_make_divider())
	var mh := Label.new()
	mh.text = "ACTIVE MODIFIERS"
	mh.add_theme_font_size_override("font_size", 17)
	mh.add_theme_color_override("font_color", CYAN)
	right.add_child(mh)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 250)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	_asc_mods = VBoxContainer.new()
	_asc_mods.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_asc_mods.add_theme_constant_override("separation", 3)
	scroll.add_child(_asc_mods)

	root.add_child(_make_divider())
	var foot := HBoxContainer.new()
	root.add_child(foot)
	var hint := Label.new()
	hint.text = "Win the game in your highest galaxy to earn the next star."
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", TEXT_DIM)
	foot.add_child(hint)
	var close := _make_button("CONFIRM", true, Vector2(220, 52))
	close.pressed.connect(_close_ascension_menu)
	foot.add_child(close)
	_refresh_ascension_menu()

func _on_asc_tile_pressed(n: int) -> void:
	var cid := str(selected_profile.get("id", ""))
	if n > Ascension.stars_of(cid):
		return
	Ascension.set_selected(cid, n)
	_asc_hover = -1
	_refresh_ascension_menu()

func _on_asc_tile_hover(n: int) -> void:
	_asc_hover = n
	_refresh_asc_detail()

func _refresh_asc_detail() -> void:
	if _asc_overlay == null:
		return
	var cid := str(selected_profile.get("id", ""))
	var sel := Ascension.selected_of(cid)
	var shown := _asc_hover if _asc_hover > 0 else sel
	if shown <= 0:
		_asc_detail_title.text = "STANDARD RUN"
		_asc_detail_text.text = "No galaxy rules. Beat the game to earn your first star."
		return
	var locked := shown > Ascension.stars_of(cid)
	_asc_detail_title.text = "GALAXY %d%s" % [shown, "   LOCKED" if locked else ""]
	_asc_detail_title.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3) if locked else Color(1.0, 0.9, 0.5))
	_asc_detail_text.text = Ascension.level_text(shown)

func _refresh_ascension_menu() -> void:
	if _asc_overlay == null:
		return
	var cid := str(selected_profile.get("id", ""))
	var stars := Ascension.stars_of(cid)
	var sel := Ascension.selected_of(cid)
	_asc_stars_label.text = "%d / %d" % [stars, Ascension.MAX_LEVEL]
	for n in _asc_tiles.keys():
		var t: Button = _asc_tiles[n]
		var unlocked: bool = int(n) <= stars
		var on: bool = int(n) <= sel and sel > 0
		var picked: bool = int(n) == sel
		var sb := StyleBoxFlat.new()
		sb.set_border_width_all(2)
		sb.corner_radius_top_right = 8
		sb.corner_radius_bottom_left = 8
		sb.corner_radius_top_left = 2
		sb.corner_radius_bottom_right = 2
		var star_fill := Color(0.16, 0.2, 0.28)
		var star_edge := Color(0.3, 0.36, 0.46)
		var num_col := Color(0.4, 0.46, 0.55)
		if picked:
			sb.bg_color = Color(0.2, 0.16, 0.04, 0.95)
			sb.border_color = Color(1.0, 0.82, 0.25)
			sb.shadow_color = Color(1.0, 0.8, 0.2, 0.45)
			sb.shadow_size = 12
			star_fill = Color(1.0, 0.82, 0.25)
			star_edge = Color(1.0, 0.95, 0.6)
			num_col = Color(1.0, 0.92, 0.6)
		elif on:
			sb.bg_color = Color(0.1, 0.09, 0.05, 0.92)
			sb.border_color = Color(0.85, 0.68, 0.2, 0.85)
			star_fill = Color(0.85, 0.68, 0.2)
			star_edge = Color(1.0, 0.9, 0.5)
			num_col = Color(0.95, 0.85, 0.5)
		elif unlocked:
			sb.bg_color = Color(0.04, 0.075, 0.14, 0.92)
			sb.border_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.6)
			star_fill = Color(0.12, 0.3, 0.38)
			star_edge = Color(CYAN.r, CYAN.g, CYAN.b, 0.85)
			num_col = Color(0.6, 0.9, 1.0)
		else:
			sb.bg_color = Color(0.03, 0.04, 0.06, 0.85)
			sb.border_color = Color(0.2, 0.24, 0.3, 0.7)
		var hover := sb.duplicate() as StyleBoxFlat
		if unlocked:
			hover.border_color = Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 1.0)
			hover.shadow_color = Color(1.0, 0.24, 0.82, 0.35)
			hover.shadow_size = 10
		t.add_theme_stylebox_override("normal", sb)
		t.add_theme_stylebox_override("hover", hover)
		t.add_theme_stylebox_override("pressed", hover)
		t.add_theme_stylebox_override("focus", sb)
		t.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if unlocked else Control.CURSOR_FORBIDDEN
		(t.get_node("Star") as AscStar).setup(unlocked or on, star_fill, star_edge)
		(t.get_node("Num") as Label).add_theme_color_override("font_color", num_col)
	for ch in _asc_mods.get_children():
		ch.queue_free()
	if sel <= 0:
		var none := Label.new()
		none.text = "None. This is a standard run."
		none.add_theme_font_size_override("font_size", 15)
		none.add_theme_color_override("font_color", TEXT_DIM)
		_asc_mods.add_child(none)
	for n in range(sel, 0, -1): # newest rule on top
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var num := Label.new()
		num.text = "%02d" % n
		num.custom_minimum_size = Vector2(30, 0)
		num.add_theme_font_size_override("font_size", 14)
		num.add_theme_color_override("font_color", Color(1.0, 0.82, 0.25))
		row.add_child(num)
		var txt := Label.new()
		txt.text = Ascension.level_text(n)
		txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		txt.add_theme_font_size_override("font_size", 14)
		txt.add_theme_color_override("font_color", TEXT_MAIN)
		row.add_child(txt)
		_asc_mods.add_child(row)
	_refresh_asc_detail()
	_refresh_asc_button()

func _close_ascension_menu() -> void:
	if _asc_overlay != null:
		_asc_overlay.queue_free()
		_asc_overlay = null
	_asc_tiles.clear()
	_refresh_asc_button()

# ---------------------------------------------------------------- confirm / back

func _on_play_pressed() -> void:
	if _locked or selected_profile.is_empty():
		return
	_locked = true
	var rm_node := get_node_or_null("/root/RunManager")
	if rm_node != null and _seed_edit != null:
		rm_node.set("pending_seed_text", _seed_edit.text)
	CharacterRoster.set_selected_character(selected_profile)
	_play_btn.disabled = true
	_back_btn.disabled = true
	character_confirmed.emit(CharacterRoster.get_selected_character())
	_fade_out_and_free()

func _on_back_pressed() -> void:
	if _locked:
		return
	_locked = true
	_fade_out_and_free(func() -> void: back_requested.emit())

func _fade_out_and_free(after: Callable = Callable()) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, fade_duration * 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		if after.is_valid():
			after.call()
		queue_free()
	)
