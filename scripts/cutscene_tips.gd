extends Control
## Tips box, bottom-left, shown only while an inter-car door cutscene plays (added by door_cutscene.gd).
## One tip per cutscene, up for the whole of it. The deck is static, so tips do not repeat until it runs out.

const FONT := preload("res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf")
const TUTORIAL_TIP := 0 # positions in tips_list

@export var tip_font_color: Color = Color.WHITE
## Share of the bottom-left QUARTER of the screen covered by the box (0.20 = about 32% x 16% of the whole screen).
@export_range(0.05, 1.0, 0.01) var tip_box_screen_area_ratio: float = 0.20
@export_range(0.15, 0.5, 0.01) var tip_box_width_ratio: float = 0.32
@export var tip_bottom_left_margin: Vector2 = Vector2(24.0, 22.0)
## How many times the tutorial door tip sits in the deck (every other tip sits in it once).
@export_range(1, 10) var priority_tip_weight: int = 4
@export var tips_list: PackedStringArray = [
	"YOU CAN SKIP THE TUTORIAL CAR BY WALKING INTO THE DOOR BEHIND YOU.",
	"WATCH YOUR AGE — HITTING 60 ENDS THE RUN UNLESS PROTECTED.",
	"ELEMENTAL RULE: FIRE BEATS EARTH, EARTH BEATS WATER, WATER BEATS FIRE FOR 1.5X DAMAGE.",
	"FROZEN SLAMS AND SHATTERS CHILLED OR FROZEN TARGETS FOR EXTRA BURST IMPACT.",
	"OVER CHARGE FUELS SPRINTS, ROLLS, AND BLADE ATTACKS — WATCH YOUR METER.",
	"FAST KILLS DROP MORE DATA CHIPS — TAKE DOWN THREATS QUICKLY.",
	"THE SHOP ARRIVES EVERY 5TH CAR TO SPEND YOUR DATA CHIPS.",
	"RARE, EPIC, AND LEGENDARY ITEMS ADD YEARS TO YOUR MAX AGE ON PICKUP.",
	"CLEARING A BOSS CAR RAISES ENEMY HP AND DAMAGE BY +0.5X.",
	"EACH BOSS CAR CLEARED BOOSTS RARE, EPIC, AND LEGENDARY LUCK BY +5% AND LOWERS COMMON/UNCOMMON BY -5%.",
	"LOW HEALTH PULSES A RED VIGNETTE — DON'T GET CAUGHT OFF GUARD AT 0 HP.",
	"LEFT CLICK SLASHES WITH YOUR LASER LIGHT BLADE — TIME YOUR SWINGS AND RECOVERY.",
	"IN RED LIGHT CARS, STAY COMPLETELY STILL WHEN RED LIGHT HITS.",
	"IN SHOWROOM CARS, MANNEQUINS KEEP PURSUING EVEN WHEN YOU TURN AROUND.",
	"IN TREASURE CARS, NOT EVERY CHEST IS SAFE — BE READY FOR A MIMIC.",
	"IN CASINO CARS, PICK YOUR GAME AND TYPE YOUR EXACT DATA CHIP WAGER CAREFULLY.",
	"IN CRYO AND FROST CARS, WATCH YOUR FOOTING AND FROZEN HAZARDS.",
	"IN GRAVITY CARS, PREPARE FOR SHIFTING GRAVITY CYCLES.",
	"CHECK NOTES AND CLUES LIKE \"FIND ME\" — EVERY CAR HOLDS NEW SECRETS.",
]

## Set before adding to the tree: true when the car just left is the tutorial car.
var from_tutorial := false

static var _deck: Array[int] = []
static var _last_tip := -1

var _panel: PanelContainer
var _label: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tips_list.is_empty():
		return
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.02, 0.03, 0.06, 0.72)
	box.set_corner_radius_all(8)
	box.set_content_margin_all(12.0)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", box)
	add_child(_panel)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.clip_text = true
	_label.add_theme_font_override("font", FONT)
	_label.add_theme_color_override("font_color", tip_font_color)
	_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_label.add_theme_constant_override("shadow_offset_x", 2)
	_label.add_theme_constant_override("shadow_offset_y", 2)
	_panel.add_child(_label)
	var i := TUTORIAL_TIP if from_tutorial else _draw_tip() # leaving the tutorial always shows its door tip
	_last_tip = i
	_label.text = tips_list[i]
	_layout()


func _draw_tip() -> int:
	if _deck.is_empty():
		for i in tips_list.size():
			for n in (priority_tip_weight if i == TUTORIAL_TIP else 1):
				_deck.append(i)
		_deck.shuffle()
	var at := _deck.size() - 1
	while at > 0 and (_deck[at] == _last_tip or _deck[at] >= tips_list.size()):
		at -= 1
	var tip: int = _deck[at]
	_deck.remove_at(at)
	return mini(tip, tips_list.size() - 1)


## Bottom-left box; the font shrinks until the whole tip fits inside it.
func _layout() -> void:
	var view := get_viewport_rect().size
	var box := Vector2(view.x * tip_box_width_ratio, view.y * tip_box_screen_area_ratio * 0.25 / tip_box_width_ratio)
	var inner := box - Vector2(26.0, 26.0)
	var font_size := int(round(view.y * 0.026))
	while font_size > 9 and FONT.get_multiline_string_size(_label.text, HORIZONTAL_ALIGNMENT_LEFT, inner.x, font_size).y > inner.y:
		font_size -= 1
	_label.add_theme_font_size_override("font_size", font_size)
	_label.custom_minimum_size = Vector2(box.x - 24.0, box.y - 24.0)
	_panel.size = box
	_panel.position = Vector2(tip_bottom_left_margin.x, view.y - box.y - tip_bottom_left_margin.y)
