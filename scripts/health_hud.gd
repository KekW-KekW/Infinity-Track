extends CanvasLayer
const Ascension := preload("res://scripts/ascension.gd")
## Global Health Bar + low-health red vignette + "YOU DIED" flow. Add one of these to any level.
##   HealthHUD (CanvasLayer, this script)   player_path = ../Player
## On 0 HP: controls lock, the player's "death" clip plays, "YOU DIED" fades in (Monoton), and after
## death_screen_delay seconds (or a click after 1s) the run resets and the game returns to the Main Menu
## (hub.tscn started fresh, so the full intro + "train title intro" music plays).

const PlayerHealth := preload("res://scripts/player_health.gd")
const PlayerOvercharge := preload("res://scripts/player_overcharge.gd")
const DataChips := preload("res://scripts/data_chips.gd")
const ItemRarity := preload("res://scripts/item_rarity.gd")
const StimPacks := preload("res://scripts/stim_packs.gd")
const StimPackHud := preload("res://scripts/stim_pack_hud.gd")
const CharacterRoster := preload("res://scripts/character_roster.gd")
const RitualBlessing := preload("res://scripts/ritual_blessing.gd") # Ritual Room: the Blood Pact raises the class pools
const DEATH_SONG_PATH := "res://Music/Hotel You Died.mp3"
const FONT_PATH := "res://fonts/frosty_ui.tres"

@export var player_path: NodePath = NodePath("../Player")
@export var max_health: float = 100.0
## Fraction of max_health below which the pulsing red screen edge appears (0.3 = 30%).
@export_range(0.0, 1.0, 0.01) var low_health_threshold: float = 0.30
## Seconds the YOU DIED screen stays before returning to the Main Menu.
@export var death_screen_delay: float = 4.0
## Death screen title when the run ended by old age (max age reached) instead of damage.
@export var old_age_death_text: String = "YOU DIED\nOF OLD AGE"
## Font size of that title (the normal YOU DIED is 150).
@export var old_age_death_font_size: int = 84
@export_group("Death Song")
## Linear volume (0..1) of the "Hotel You Died" track. It plays on the Music bus, so Settings volume applies too.
@export_range(0.0, 1.0, 0.01) var death_song_volume: float = 0.9
## Seconds the track fades out right before returning to the Main Menu intro.
@export var death_song_fade_out_time: float = 0.6
@export_group("")
@export_group("Over Charge (suit stamina)")
@export var overcharge_max: float = 100.0
## Land sprint (Left Shift) and swim-boost speed multiplier.
@export var sprint_speed_multiplier: float = 1.6
## OVER CHARGE drained per second while sprinting / swim-boosting.
@export var sprint_drain_rate: float = 4.0
## Flat OVER CHARGE cost per laser light blade slash.
@export var blade_attack_stamina_cost: float = 4.0
## OVER CHARGE drained per second while swimming (ocean car).
@export var swim_drain_rate: float = 1.0
@export var overcharge_regen_rate: float = 30.0
## Seconds without sprinting / slashing / swimming before it recharges.
@export var overcharge_regen_delay: float = 1.0
@export_group("Data Chips (enemy drops)")
## Enemies defeated within this many seconds of first taking damage drop 2-3 chips; slower kills drop 1-2.
@export var fast_kill_threshold: float = 3.0
@export var min_data_chips_drop: int = 1
@export var max_data_chips_drop: int = 3
## Chips fly toward Space Nomad when closer than this (metres).
@export var chip_magnet_radius: float = 4.5
## Chance (0-1) that any enemy kill, bosses included, drops an HP Stim-Pack (it used to be an instant health potion). 0.2 = 20%.
@export_range(0.0, 1.0, 0.01) var potion_drop_chance: float = 0.2
## Chance (0-1) of that drop while the luck cheat is on. 0.5 = 50%.
@export_range(0.0, 1.0, 0.01) var potion_drop_chance_lucky: float = 0.5
@export_group("HP Stim-Pack")
## Key that injects a stim and heals Space Nomad.
@export var stim_heal_key: String = "V"
## Most Stim-Packs that can be carried.
@export var stim_pack_max: int = 6
## Stim-Packs carried at the start of a run (and again after YOU DIED).
@export var stim_pack_starting_count: int = 3
## HP restored by one injection.
@export var stim_heal_amount: float = 35.0
## Seconds between injections.
@export var stim_use_cooldown: float = 1.0
## Data Chips one Stim-Pack costs at the Shop Car and the vending machine.
@export var stim_shop_cost: int = 5
## Data Chips paid instead when a dropped Stim-Pack is picked up while already carrying stim_pack_max.
@export var stim_full_pickup_chips: int = 2
## Where the STIMS plate sits: offset (pixels, 1280x720 canvas) of its bottom-right corner from the screen's
## bottom-right corner. Negative = inward (left / up).
@export var stim_hud_offset: Vector2 = Vector2(-28.0, -24.0)
## Colour of the Stim-Pack everywhere: injector liquid and glow, pickup lamp, injection / heal effects, STIMS plate.
@export var stim_color: Color = Color(1.0, 0.1, 0.12)
## true: no Shift sprint (or swim boost) while a stim is being used (injection + gradual heal, about 2 s).
@export var stim_blocks_sprint: bool = true
@export_group("Item Rarity Roll Weights")
## Shop / chest items roll a number 1..(sum of these) and the weight ranges pick the rarity.
@export var rarity_weight_common: int = 75
@export var rarity_weight_uncommon: int = 18
@export var rarity_weight_rare: int = 13
@export var rarity_weight_epic: int = 9
@export var rarity_weight_legend: int = 5
@export_group("Armor Overshield (per piece, max 40)")
## Centre overshield per rarity; each piece rolls this +/- the spread.
@export_range(1, 40) var overshield_common: int = 8
@export_range(1, 40) var overshield_uncommon: int = 16
@export_range(1, 40) var overshield_rare: int = 24
@export_range(1, 40) var overshield_epic: int = 32
@export_range(1, 40) var overshield_legend: int = 40
@export var overshield_roll_spread: int = 4
@export_group("Legendary Necklace Age")
## Death age raised by this many years (random in min..max) while a Legendary necklace is worn.
@export var necklace_age_bonus_min: int = 20
@export var necklace_age_bonus_max: int = 100
## Percent chance a Legendary necklace instead grants "never die of old age".
@export_range(0.0, 100.0, 0.1) var necklace_immortal_chance: float = 1.0
@export_group("Armor Max Over Charge (per piece)")
## Max OVER CHARGE each armor piece adds, by rarity.
@export var oc_max_common: float = 10.0
@export var oc_max_uncommon: float = 20.0
@export var oc_max_rare: float = 30.0
@export var oc_max_epic: float = 50.0
@export var oc_max_legend: float = 80.0
@export_group("Item Scrapping (Data Chips)")
## Data Chips paid when scrapping an item of this rarity in the inventory (hover it + press X).
@export var scrap_yield_common: int = 1
@export var scrap_yield_uncommon: int = 1
@export var scrap_yield_rare: int = 5
@export var scrap_yield_epic: int = 15
@export var scrap_yield_legend: int = 20
## Chips for scrapping the starting dagger (Laser Light Blade) and the "Find Me" note (-1 = can't be scrapped).
@export var scrap_yield_starter_blade: int = 1
@export var scrap_yield_find_me_note: int = 1
@export_group("World Pickup Outlines")
## Outline thickness around dropped item pickups (pixels at 256px icon size).
@export var pickup_outline_width: float = 6.0
@export var outline_color_common: Color = Color("808080")
@export var outline_color_uncommon: Color = Color("00FF66")
@export var outline_color_rare: Color = Color("FF2A4B")
@export var outline_color_epic: Color = Color("B026FF")
@export var outline_color_legend: Color = Color("FFD700")
@export_group("")
@export var main_menu_scene_path: String = "res://scenes/hub.tscn"

var _player: Node
var _font: Font
var _vignette: ColorRect
var _vignette_mat: ShaderMaterial
var _hurt_flash: ColorRect
var _bar_fill: ColorRect
var _bar_ghost: ColorRect
var _hp_label: Label
var _shield_box: Control
var _shield_back: ColorRect
var _shield_fill: ColorRect
var _shield_label: Label
var _last_shield: float = -1.0
var _death_dim: ColorRect
var _death_label: Label
var _death_sub: Label
var _bar_w: float = 360.0
var _last_health: float = -1.0
var _ghost_value: float = 1.0
var _dying: bool = false
var _can_skip: bool = false
var _death_song: AudioStreamPlayer
var _leaving: bool = false
var _oc_fill: ColorRect
var _oc_label: Label
var _base_speed: float = 6.5
var _last_action_until: int = 0
var _chips_label: Label
var _chips_box: Control
var _chips_icon_a: ColorRect
var _chips_icon_b: ColorRect
var _last_chips: int = 0
var _chips_tween: Tween
@export var copy_seed_scale: float = 0.9
@export var copy_seed_border_width: int = 3
## Where the spell HUD (loaded orbs + the scroll-burn animation, spell_system.gd) sits, measured from the Car number label.
@export var spell_hud_offset: Vector2 = Vector2(2.0, 46.0)
var _seed_label: Label
var _car_label: Label
var _copy_btn: Button

func _ready() -> void:
	layer = 20
	var _cls := CharacterRoster.get_selected_character() # Dec 21: the class's own HP / Over Charge replace the scene defaults
	PlayerHealth.max_health = float(_cls.get("hp", max_health)) * RitualBlessing.stat_multiplier()
	PlayerHealth.low_health_threshold = low_health_threshold
	PlayerOvercharge.overcharge_max = float(_cls.get("overcharge", overcharge_max)) * RitualBlessing.stat_multiplier()
	PlayerOvercharge.sprint_speed_multiplier = sprint_speed_multiplier
	PlayerOvercharge.sprint_drain_rate = sprint_drain_rate
	PlayerOvercharge.blade_attack_stamina_cost = RitualBlessing.blade_cost(blade_attack_stamina_cost)
	PlayerOvercharge.swim_drain_rate = swim_drain_rate
	PlayerOvercharge.overcharge_regen_rate = overcharge_regen_rate
	PlayerOvercharge.overcharge_regen_delay = overcharge_regen_delay
	DataChips.fast_kill_threshold = fast_kill_threshold
	DataChips.min_data_chips_drop = min_data_chips_drop
	DataChips.max_data_chips_drop = max_data_chips_drop
	DataChips.chip_magnet_radius = chip_magnet_radius
	DataChips.potion_drop_chance = potion_drop_chance
	DataChips.potion_drop_chance_lucky = potion_drop_chance_lucky
	StimPacks.stim_heal_key = stim_heal_key
	StimPacks.stim_pack_max = maxi(stim_pack_max - Ascension.stim_slots_lost(), 1) # ascension 12 / 13: fewer stim slots
	StimPacks.stim_pack_starting_count = stim_pack_starting_count
	StimPacks.stim_heal_amount = stim_heal_amount
	StimPacks.stim_use_cooldown = stim_use_cooldown
	StimPacks.stim_shop_cost = stim_shop_cost
	StimPacks.stim_full_pickup_chips = stim_full_pickup_chips
	StimPacks.stim_color = stim_color
	StimPacks.stim_blocks_sprint = stim_blocks_sprint
	ItemRarity.rarity_weight_common = rarity_weight_common
	ItemRarity.rarity_weight_uncommon = rarity_weight_uncommon
	ItemRarity.rarity_weight_rare = rarity_weight_rare
	ItemRarity.rarity_weight_epic = rarity_weight_epic
	ItemRarity.rarity_weight_legend = rarity_weight_legend
	ItemRarity.overshield_common = overshield_common
	ItemRarity.overshield_uncommon = overshield_uncommon
	ItemRarity.overshield_rare = overshield_rare
	ItemRarity.overshield_epic = overshield_epic
	ItemRarity.overshield_legend = overshield_legend
	ItemRarity.overshield_roll_spread = overshield_roll_spread
	ItemRarity.necklace_age_bonus_min = necklace_age_bonus_min
	ItemRarity.necklace_age_bonus_max = necklace_age_bonus_max
	ItemRarity.necklace_immortal_chance = necklace_immortal_chance
	ItemRarity.oc_max_common = oc_max_common
	ItemRarity.oc_max_uncommon = oc_max_uncommon
	ItemRarity.oc_max_rare = oc_max_rare
	ItemRarity.oc_max_epic = oc_max_epic
	ItemRarity.oc_max_legend = oc_max_legend
	ItemRarity.scrap_yield_common = scrap_yield_common
	ItemRarity.scrap_yield_uncommon = scrap_yield_uncommon
	ItemRarity.scrap_yield_rare = scrap_yield_rare
	ItemRarity.scrap_yield_epic = scrap_yield_epic
	ItemRarity.scrap_yield_legend = scrap_yield_legend
	ItemRarity.scrap_yield_starter_blade = scrap_yield_starter_blade
	ItemRarity.scrap_yield_find_me_note = scrap_yield_find_me_note
	ItemRarity.pickup_outline_width = pickup_outline_width
	ItemRarity.outline_color_common = outline_color_common
	ItemRarity.outline_color_uncommon = outline_color_uncommon
	ItemRarity.outline_color_rare = outline_color_rare
	ItemRarity.outline_color_epic = outline_color_epic
	ItemRarity.outline_color_legend = outline_color_legend
	_player = get_node_or_null(player_path)
	_font = _load_font()
	_build()
	if _player != null:
		_base_speed = float(_player.get("move_speed"))
		_last_action_until = int(_player.get("action_clip_until_msec"))
	PlayerHealth.refill_overshield() # overshield resets to its full total at the start of every car
	_last_health = PlayerHealth.current_health()
	_last_shield = PlayerHealth.overshield()
	_ghost_value = PlayerHealth.fraction()
	_refresh_bar(true)
	_refresh_shield()

func _load_font() -> Font:
	if ResourceLoader.exists(FONT_PATH):
		var f := load(FONT_PATH) as Font
		if f != null:
			return f
	if FileAccess.file_exists(FONT_PATH):
		var ff := FontFile.new()
		ff.data = FileAccess.get_file_as_bytes(FONT_PATH)
		return ff
	return null

func _style(l: Label, size: int, col: Color, outline: Color) -> void:
	if _font != null:
		l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", outline)
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _full(r: Control) -> void:
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _build() -> void:
	# Low-health vignette (edges pulse red; intensity driven from _process).
	_vignette = ColorRect.new()
	_full(_vignette)
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float intensity = 0.0;
uniform float pulse = 0.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(p * vec2(0.9, 1.0));
	float edge = smoothstep(0.35, 1.25, d);
	float a = edge * intensity * (0.65 + 0.35 * pulse);
	COLOR = vec4(0.85, 0.02, 0.04, clamp(a, 0.0, 0.92));
}
"""
	_vignette_mat = ShaderMaterial.new()
	_vignette_mat.shader = sh
	_vignette.material = _vignette_mat
	add_child(_vignette)

	_hurt_flash = ColorRect.new()
	_full(_hurt_flash)
	_hurt_flash.color = Color(1.0, 0.05, 0.08, 0.0)
	add_child(_hurt_flash)

	# Health bar (bottom-left).
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	root.offset_left = 36.0
	root.offset_top = -92.0
	root.offset_right = 36.0 + _bar_w + 20.0
	root.offset_bottom = -30.0
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var frame := ColorRect.new()
	frame.color = Color(0.22, 1.0, 1.0, 0.9)
	frame.position = Vector2(0, 14)
	frame.size = Vector2(_bar_w + 8.0, 28.0)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(frame)
	var back := ColorRect.new()
	back.color = Color(0.02, 0.05, 0.09, 0.95)
	back.position = Vector2(3, 17)
	back.size = Vector2(_bar_w + 2.0, 22.0)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(back)
	_bar_ghost = ColorRect.new()
	_bar_ghost.color = Color(1.0, 0.85, 0.85, 0.85)
	_bar_ghost.position = Vector2(4, 18)
	_bar_ghost.size = Vector2(_bar_w, 20.0)
	_bar_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_bar_ghost)
	_bar_fill = ColorRect.new()
	_bar_fill.position = Vector2(4, 18)
	_bar_fill.size = Vector2(_bar_w, 20.0)
	_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_bar_fill)
	_hp_label = Label.new()
	_hp_label.position = Vector2(0, -20)
	_hp_label.size = Vector2(_bar_w + 8.0, 28.0)
	_style(_hp_label, 22, Color(0.7, 1.0, 1.0), Color(0.02, 0.1, 0.16))
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	root.add_child(_hp_label)
	# OVERSHIELD: its own separate bar above the HP row (reddish-orange), hidden while no armor gives a shield.
	_shield_box = Control.new()
	_shield_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_shield_box.offset_left = 36.0
	_shield_box.offset_top = -146.0
	_shield_box.offset_right = 36.0 + _bar_w + 20.0
	_shield_box.offset_bottom = -120.0
	_shield_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shield_box)
	var shf := ColorRect.new()
	shf.color = Color(1.0, 0.36, 0.1, 0.9)
	shf.size = Vector2(_bar_w + 8.0, 26.0)
	shf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shield_box.add_child(shf)
	_shield_back = ColorRect.new()
	_shield_back.color = Color(0.1, 0.03, 0.02, 0.95)
	_shield_back.position = Vector2(2, 2)
	_shield_back.size = Vector2(_bar_w + 4.0, 22.0)
	_shield_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shield_box.add_child(_shield_back)
	_shield_fill = ColorRect.new()
	_shield_fill.color = Color(1.0, 0.38, 0.12)
	_shield_fill.position = Vector2(4, 4)
	_shield_fill.size = Vector2(_bar_w, 18.0)
	_shield_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shield_box.add_child(_shield_fill)
	_shield_label = Label.new()
	_shield_label.position = Vector2(0, 0)
	_shield_label.size = Vector2(_bar_w + 8.0, 26.0)
	_style(_shield_label, 15, Color(1.0, 0.92, 0.85), Color(0.25, 0.04, 0.0))
	_shield_label.add_theme_constant_override("outline_size", 4)
	_shield_box.add_child(_shield_label)

	# OVER CHARGE bar, directly under the health bar.
	var oc := Control.new()
	oc.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	oc.offset_left = 36.0
	oc.offset_top = -46.0
	oc.offset_right = 36.0 + _bar_w + 20.0
	oc.offset_bottom = -22.0
	oc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(oc)
	var ocf := ColorRect.new()
	ocf.color = Color(0.2, 0.55, 1.0, 0.9)
	ocf.size = Vector2(_bar_w + 8.0, 22.0)
	ocf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oc.add_child(ocf)
	var ocb := ColorRect.new()
	ocb.color = Color(0.02, 0.04, 0.1, 0.95)
	ocb.position = Vector2(2, 2)
	ocb.size = Vector2(_bar_w + 4.0, 18.0)
	ocb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oc.add_child(ocb)
	_oc_fill = ColorRect.new()
	_oc_fill.position = Vector2(4, 4)
	_oc_fill.size = Vector2(_bar_w, 14.0)
	_oc_fill.color = Color(0.25, 0.75, 1.0)
	_oc_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oc.add_child(_oc_fill)
	_oc_label = Label.new()
	_oc_label.text = "OVER CHARGE"
	_oc_label.position = Vector2(0, 0)
	_oc_label.size = Vector2(_bar_w + 8.0, 22.0)
	_style(_oc_label, 14, Color(0.85, 0.97, 1.0), Color(0.0, 0.05, 0.2))
	_oc_label.add_theme_constant_override("outline_size", 4)
	oc.add_child(_oc_label)

	# DATA CHIPS counter (top-right).
	_chips_box = Control.new()
	_chips_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_chips_box.offset_left = -330.0
	_chips_box.offset_right = -28.0
	_chips_box.offset_top = 70.0
	_chips_box.offset_bottom = 110.0
	_chips_box.pivot_offset = Vector2(302.0, 20.0)
	_chips_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_chips_box)
	_chips_label = Label.new()
	_chips_label.position = Vector2(0, 0)
	_chips_label.size = Vector2(262.0, 40.0)
	_style(_chips_label, 26, Color(0.55, 1.0, 1.0), Color(0.45, 0.0, 0.5))
	_chips_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_chips_box.add_child(_chips_label)
	_chips_icon_a = ColorRect.new()
	_chips_icon_a.color = Color(0.15, 0.95, 1.0)
	_chips_icon_a.size = Vector2(18.0, 18.0)
	_chips_icon_a.position = Vector2(276.0, 9.0)
	_chips_icon_a.pivot_offset = Vector2(9.0, 9.0)
	_chips_icon_a.rotation = PI * 0.25
	_chips_icon_a.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chips_box.add_child(_chips_icon_a)
	_chips_icon_b = ColorRect.new()
	_chips_icon_b.color = Color(1.0, 0.2, 0.95)
	_chips_icon_b.size = Vector2(10.0, 10.0)
	_chips_icon_b.position = Vector2(280.0, 13.0)
	_chips_icon_b.pivot_offset = Vector2(5.0, 5.0)
	_chips_icon_b.rotation = PI * 0.25
	_chips_icon_b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chips_box.add_child(_chips_icon_b)
	_last_chips = DataChips.balance
	_chips_label.text = "DATA CHIPS: %d" % _last_chips

	# HP Stim-Pack counter ("STIMS: X/6") in the bottom-right corner + the heal key (stim_pack_hud.gd).
	var stim_hud := StimPackHud.new()
	stim_hud.plate_offset = stim_hud_offset
	stim_hud.setup(_player, _font, _bar_fill, _bar_w)
	add_child(stim_hud)
	# Held-weapon box beside the HP / OVER CHARGE bars (weapon_hud.gd; chainsaw fuel bar, harpoon throws).
	var weapon_hud: Control = load("res://scripts/weapon_hud.gd").new()
	weapon_hud.name = "WeaponHud"
	weapon_hud.call("setup", _font)
	add_child(weapon_hud)
	# Offhand box right next to it (offhand_hud.gd; grenades, G swaps with the held weapon).
	var offhand_hud: Control = load("res://scripts/offhand_hud.gd").new()
	offhand_hud.name = "OffhandHud"
	offhand_hud.call("setup", _font)
	add_child(offhand_hud)

	# Top-left: run seed (small, white) with the car number under it (bigger, outlined).
	_seed_label = Label.new()
	_seed_label.position = Vector2(16, 8)
	_seed_label.add_theme_font_size_override("font_size", 14)
	_seed_label.add_theme_color_override("font_color", Color.WHITE)
	_seed_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_seed_label)
	_car_label = Label.new()
	_car_label.position = Vector2(16, 28)
	if _font != null:
		_car_label.add_theme_font_override("font", _font)
	_car_label.add_theme_font_size_override("font_size", 30)
	_car_label.add_theme_color_override("font_color", Color.WHITE)
	_car_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_car_label.add_theme_constant_override("outline_size", 8)
	_car_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_car_label)
	# Top-left anchor right below the Car number: spell_system.gd puts the loaded orbs and the 3 s scroll-burn animation here.
	var spell_anchor := Control.new()
	spell_anchor.name = "SpellHudAnchor"
	spell_anchor.position = _car_label.position + spell_hud_offset
	spell_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spell_anchor.add_to_group("spell_hud_anchor")
	add_child(spell_anchor)

	# Death screen.
	_death_dim = ColorRect.new()
	_full(_death_dim)
	_death_dim.color = Color(0.12, 0.0, 0.0, 0.0)
	add_child(_death_dim)
	_death_label = Label.new()
	_death_label.text = "YOU DIED"
	_death_label.set_anchors_preset(Control.PRESET_CENTER)
	_death_label.offset_left = -700.0
	_death_label.offset_right = 700.0
	_death_label.offset_top = -110.0
	_death_label.offset_bottom = 110.0
	_style(_death_label, 150, Color(0.95, 0.08, 0.1), Color(0.2, 0.0, 0.02))
	_death_label.add_theme_constant_override("outline_size", 14)
	_death_label.modulate.a = 0.0
	add_child(_death_label)
	_death_sub = Label.new()
	_death_sub.text = "CLICK TO RETURN TO THE MAIN MENU"
	_death_sub.set_anchors_preset(Control.PRESET_CENTER)
	_death_sub.offset_left = -600.0
	_death_sub.offset_right = 600.0
	_death_sub.offset_top = 130.0
	_death_sub.offset_bottom = 190.0
	_style(_death_sub, 24, Color(0.9, 0.5, 0.5), Color(0.1, 0.0, 0.0))
	_death_sub.modulate.a = 0.0
	add_child(_death_sub)
	_copy_btn = Button.new()
	_copy_btn.text = " Copy Seed"
	_copy_btn.icon = _make_clipboard_icon()
	_copy_btn.flat = false
	_copy_btn.add_theme_font_size_override("font_size", int(round(16.0 * copy_seed_scale)))
	_copy_btn.add_theme_color_override("font_color", Color.WHITE)
	_copy_btn.add_theme_color_override("font_hover_color", Color(1, 1, 0.7))
	for _st in ["normal", "hover", "pressed", "focus"]:
		var _sb := StyleBoxFlat.new()
		_sb.bg_color = Color(0.12, 0.12, 0.14, 0.9) if _st != "hover" else Color(0.22, 0.22, 0.26, 0.95)
		_sb.border_color = Color.BLACK
		_sb.set_border_width_all(copy_seed_border_width)
		_sb.set_corner_radius_all(4)
		_copy_btn.add_theme_stylebox_override(_st, _sb)
	_copy_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_copy_btn.offset_left = -90.0 * copy_seed_scale
	_copy_btn.offset_right = 90.0 * copy_seed_scale
	_copy_btn.offset_top = -60.0
	_copy_btn.offset_bottom = -60.0 + 36.0 * copy_seed_scale
	_copy_btn.visible = false
	_copy_btn.pressed.connect(_on_copy_seed)
	add_child(_copy_btn)

func _bar_color(f: float) -> Color:
	if f <= low_health_threshold:
		return Color(1.0, 0.14, 0.18)
	return Color(0.2, 1.0, 0.85).lerp(Color(1.0, 0.8, 0.2), clampf(1.0 - f / 0.6, 0.0, 1.0) * 0.6)

func _refresh_bar(instant: bool = false) -> void:
	var f := PlayerHealth.fraction()
	_bar_fill.size.x = _bar_w * f
	_bar_fill.color = _bar_color(f)
	_hp_label.text = "HP %d/%d" % [int(ceil(PlayerHealth.current_health())), int(PlayerHealth.max_health)]
	if instant:
		_ghost_value = f
		_bar_ghost.size.x = _bar_w * f

func _refresh_shield() -> void:
	var m := PlayerHealth.overshield_max()
	var on := m > 0.0
	_shield_box.visible = on
	if not on:
		return
	var cur := PlayerHealth.overshield()
	_shield_fill.size.x = _bar_w * PlayerHealth.overshield_fraction()
	_shield_label.text = "SHIELD %d/%d" % [int(ceil(cur)), int(m)]

func _make_clipboard_icon() -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for x in range(2, 14):
		for y in range(3, 15):
			var edge := x == 2 or x == 13 or y == 3 or y == 14
			if edge:
				img.set_pixel(x, y, Color.WHITE)
	for x in range(5, 11):
		for y in range(1, 5):
			img.set_pixel(x, y, Color.WHITE)
	for y in [7, 9, 11]:
		for x in range(5, 11):
			img.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(img)

func _on_copy_seed() -> void:
	var rm := get_node_or_null("/root/RunManager")
	if rm != null:
		DisplayServer.clipboard_set(str(rm.get("run_seed_text")))
		_copy_btn.text = " Copied!"

func _update_run_labels() -> void:
	var rm := get_node_or_null("/root/RunManager")
	var on: bool = rm != null and bool(rm.get("run_active"))
	_seed_label.visible = on
	_car_label.visible = on
	if on:
		_seed_label.text = "Seed: %s" % str(rm.get("run_seed_text"))
		_car_label.text = "Car %d" % maxi(int(rm.get("cars_entered")), 1)

func _process(delta: float) -> void:
	_update_run_labels()
	PlayerOvercharge.tick(delta)
	_update_chips()
	_update_overcharge_bar()
	var hp := PlayerHealth.current_health()
	if hp < _last_health - 0.001:
		var tw := create_tween()
		_hurt_flash.color = Color(1.0, 0.05, 0.08, 0.4)
		tw.tween_property(_hurt_flash, "color:a", 0.0, 0.4)
	_last_health = hp
	var sh := PlayerHealth.overshield()
	if sh < _last_shield - 0.001: # overshield took the hit: blue flash instead of red
		var stw := create_tween()
		_hurt_flash.color = Color(1.0, 0.45, 0.1, 0.3)
		stw.tween_property(_hurt_flash, "color:a", 0.0, 0.35)
		stw.tween_callback(func() -> void: _hurt_flash.color = Color(1.0, 0.05, 0.08, 0.0))
	_last_shield = sh
	_refresh_bar()
	_refresh_shield()
	_ghost_value = move_toward(_ghost_value, PlayerHealth.fraction(), 0.35 * delta)
	_bar_ghost.size.x = _bar_w * maxf(_ghost_value, PlayerHealth.fraction())

	# Low-health vignette: starts at the threshold and ramps to full at 0 HP, pulsing faster as it gets worse.
	var f := PlayerHealth.fraction()
	var thr := maxf(low_health_threshold, 0.001)
	var inten := clampf(1.0 - f / thr, 0.0, 1.0) if f < thr else 0.0
	var rate := lerpf(2.4, 6.0, inten)
	_vignette_mat.set_shader_parameter("intensity", inten * 1.15)
	_vignette_mat.set_shader_parameter("pulse", 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.001 * rate * TAU * 0.5))

	if PlayerHealth.is_dead and not _dying:
		_begin_death()

func _update_chips() -> void:
	var c := DataChips.balance
	if c == _last_chips:
		return
	var gained := c > _last_chips
	_last_chips = c
	_chips_label.text = "DATA CHIPS: %d" % c
	if gained:
		if _chips_tween != null and _chips_tween.is_valid():
			_chips_tween.kill()
		_chips_box.scale = Vector2.ONE * 1.25
		_chips_label.add_theme_color_override("font_color", Color(1.0, 0.7, 1.0))
		_chips_tween = create_tween()
		_chips_tween.tween_property(_chips_box, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_chips_tween.parallel().tween_property(_chips_label, "theme_override_colors/font_color", Color(0.55, 1.0, 1.0), 0.35)

func _update_overcharge_bar() -> void:
	var f := PlayerOvercharge.fraction()
	var oc_bonus := PlayerOvercharge.max_value() - PlayerOvercharge.overcharge_max
	_oc_label.text = "OVER CHARGE %d/%d" % [int(ceil(PlayerOvercharge.current_value())), int(PlayerOvercharge.max_value())] if oc_bonus > 0.0 else "OVER CHARGE"
	_oc_fill.size.x = _bar_w * f
	var low := f < 0.25 or PlayerOvercharge.exhausted
	var pulse := 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.016) if low else 1.0
	_oc_fill.color = (Color(0.9, 0.35, 1.0) if PlayerOvercharge.exhausted else Color(0.25, 0.75, 1.0)) * Color(1, 1, 1, pulse)
	_oc_label.modulate.a = pulse
	# Roll refused for low energy: quick red blink on the bar.
	if Time.get_ticks_msec() < PlayerOvercharge.denied_until_msec:
		var blink := 1.0 if int(Time.get_ticks_msec() / 70) % 2 == 0 else 0.35
		_oc_fill.color = Color(1.0, 0.2, 0.2, blink)
		_oc_label.modulate = Color(1.0, 0.5, 0.5, 1.0)
	else:
		_oc_label.modulate.r = 1.0
		_oc_label.modulate.g = 1.0
		_oc_label.modulate.b = 1.0

## Land sprint, walk/sprint animation pacing and blade-slash cost. Swimming is handled by ocean_swim.gd.
func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player) or PlayerHealth.is_dead:
		return
	var anim := _player.get("anim_player") as AnimationPlayer
	var acting := Time.get_ticks_msec() < int(_player.get("action_clip_until_msec"))
	# Slash cost: a new sword/punch clip started since last frame.
	var au := int(_player.get("action_clip_until_msec"))
	if au != _last_action_until:
		_last_action_until = au
		if anim != null and (anim.current_animation.begins_with("sword") or anim.current_animation in ["punch_jab", "kick"]):
			PlayerOvercharge.drain(RitualBlessing.blade_cost(blade_attack_stamina_cost))
	if get_parent() != null and get_parent().get_node_or_null("OceanSwim") != null:
		return # swimming: ocean_swim.gd owns speed + animation pacing
	var enabled := bool(_player.get("controls_enabled")) and not bool(_player.get("inventory_open"))
	var vel := _player.get("velocity") as Vector3
	var moving := enabled and Vector2(vel.x, vel.z).length() > 0.8
	var sprinting := moving and Input.is_physical_key_pressed(KEY_SHIFT) and PlayerOvercharge.can_boost() and not StimPacks.blocks_sprint()
	if sprinting:
		PlayerOvercharge.drain(sprint_drain_rate * delta)
	_player.set("move_speed", _base_speed * (sprint_speed_multiplier if sprinting else 1.0))
	# Only sprint_loop exists on the model: walk = slower playback, sprint = faster.
	if anim != null:
		anim.speed_scale = 1.0 if (acting or not moving) else (1.25 if sprinting else 0.7)
		if anim.speed_scale != 1.0 and _player.has_method("scale_anim_speed"):
			anim.speed_scale = float(_player.call("scale_anim_speed", anim.speed_scale)) # follow actual speed (smoothed)

func _begin_death() -> void:
	_dying = true
	var age_rm := get_node_or_null("/root/RunManager")
	if age_rm != null and age_rm.get("died_of_old_age") == true:
		_death_label.text = old_age_death_text
		_death_label.add_theme_font_size_override("font_size", old_age_death_font_size)
	_play_death_song()
	_can_skip = false
	if _player != null and is_instance_valid(_player):
		if _player.has_method("set_controls_enabled"):
			_player.call("set_controls_enabled", false, false)
		_player.set("velocity", Vector3.ZERO)
		var pap := _player.get("anim_player") as AnimationPlayer
		if pap != null:
			pap.speed_scale = 1.0
		var dur := 0.0
		if _player.has_method("play_action_clip"):
			dur = float(_player.call("play_action_clip", &"death", 1.0))
		if dur <= 0.0:
			# No death clip on this model: tip over instead.
			var vis := _player.get_node_or_null("Visual") as Node3D
			if vis != null:
				create_tween().tween_property(vis, "rotation:x", -PI * 0.5, 0.8).set_trans(Tween.TRANS_QUAD)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var tw := create_tween()
	tw.tween_interval(0.8)
	tw.tween_property(_death_dim, "color:a", 0.82, 1.4)
	tw.parallel().tween_property(_death_label, "modulate:a", 1.0, 1.4)
	tw.tween_property(_death_sub, "modulate:a", 1.0, 0.6)
	tw.tween_callback(func() -> void: _copy_btn.visible = true)
	tw.tween_callback(func() -> void: _can_skip = true)
	tw.tween_interval(maxf(death_screen_delay, 0.5))
	tw.tween_callback(_return_to_main_menu)

func _unhandled_input(event: InputEvent) -> void:
	if _dying and _can_skip and event is InputEventMouseButton and event.pressed:
		_return_to_main_menu()

func _load_death_song() -> AudioStream:
	if ResourceLoader.exists(DEATH_SONG_PATH):
		var st := load(DEATH_SONG_PATH) as AudioStream
		if st != null:
			return st
	if FileAccess.file_exists(DEATH_SONG_PATH):
		var mp3 := AudioStreamMP3.new()
		mp3.data = FileAccess.get_file_as_bytes(DEATH_SONG_PATH)
		return mp3
	return null

## Silences the level's music/ambience players and starts "Hotel You Died" on the Music bus.
func _play_death_song() -> void:
	var scene := get_tree().current_scene
	if scene != null:
		for n in scene.find_children("*", "AudioStreamPlayer", true, false):
			var ap := n as AudioStreamPlayer
			if ap != null and ap.playing:
				var tw := create_tween()
				tw.tween_property(ap, "volume_db", -60.0, 0.4)
				tw.tween_callback(ap.stop)
		for n in scene.find_children("*", "AudioStreamPlayer3D", true, false):
			(n as AudioStreamPlayer3D).stop()
	var stream := _load_death_song()
	if stream == null:
		return
	_death_song = AudioStreamPlayer.new()
	_death_song.stream = stream
	_death_song.bus = &"Music" if AudioServer.get_bus_index(&"Music") != -1 else &"Master"
	_death_song.volume_db = linear_to_db(maxf(death_song_volume, 0.0001))
	add_child(_death_song)
	_death_song.play()

func _return_to_main_menu() -> void:
	if not _dying or _leaving:
		return
	_leaving = true
	_dying = false
	PlayerHealth.reset()
	PlayerOvercharge.reset()
	StimPacks.reset()
	DataChips.reset_on_death()
	Engine.set_meta("infinity_train_return_to_hub", false) # false => hub plays the full intro sequence
	# Fade the death song out first so the Train Title Intro starts without overlap.
	if _death_song != null and _death_song.playing and death_song_fade_out_time > 0.0:
		var ft := create_tween()
		ft.tween_property(_death_song, "volume_db", -60.0, death_song_fade_out_time)
		await ft.finished
	if _death_song != null:
		_death_song.stop()
	if ResourceLoader.exists(main_menu_scene_path):
		get_tree().change_scene_to_file(main_menu_scene_path)
