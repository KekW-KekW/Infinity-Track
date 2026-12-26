extends Node
## Staff & Scroll spell system (testing build: no shop / world drops, items come from the GET ANYTHING cheat).
##
## - 6 staves (staff_models.gd): Fire, Ice, Earth, Water, Electricity, Cosmic. Sister pairs: Water <-> Ice,
##   Fire <-> Electricity, Cosmic <-> Earth. A scroll only works with its matching staff (stronger) or sister staff (standard).
## - 10 scrolls sit in the offhand slot and stack to 3. For testing every scroll casts the Water spell (scroll_spell).
## - Hold right-click with a compatible staff + offhand scroll: a 3 s HUD animation under the Car number (scroll rises, its
##   four ring symbols light top, bottom, left, right, then it burns) and one scroll becomes an orb over Space Nomad's head.
## - Up to 3 orbs (same or mixed). Each cast fires one bolt per usable orb, staff power grows with the orb count, and an orb
##   lasts 15 casts (it stays until they are used up). A staff shows the crosshair: right-click aims / charges like a gun,
##   left-click shoots. Higher staff rarity = more spell damage (staff_rarity_damage).
## - Spells: Fireball (straight Fire shot, the Broken Car's length in 4 s), Water (0.8x, pushes weight 4 and lighter),
##   Earth (big rock, half that range in 1 s), Lightning (fires itself 5 times, chains 3 enemies, 0.3 s shock),
##   Gravity Ball (black hole: pulls enemies lighter than weight 3, 2x Fireball damage over time), Frost (Chill / Freeze).
##
## One of these is added to the Player by player.gd.

const StaffModels := preload("res://scripts/staff_models.gd")
const CrosshairScript := preload("res://scripts/weapon_crosshair.gd")
const CharacterRoster := preload("res://scripts/character_roster.gd")
const RitualBlessing := preload("res://scripts/ritual_blessing.gd") # Ritual Room: the Blood Pact's share of spell damage
const INVENTORY_META_KEY := "infinity_train_inventory_state"
const ORBS_META_KEY := "infinity_train_spell_orbs"
const FONT_PATH := "res://fonts/frosty_ui.tres"
const ART_DIR := "res://assets/spells/"
const HUD_ANCHOR_GROUP := "spell_hud_anchor"
const NO_ORB_SCENES := ["hub", "main", "character_select"]
const SCROLL_IDS: Array[String] = ["fire", "water", "earth", "electricity", "cosmic", "ice", "poison", "time", "shield", "arcane"]
const SCROLL_NAMES := {"fire": "Fire", "water": "Water", "earth": "Earth", "electricity": "Lightning", "cosmic": "Cosmic",
	"ice": "Ice", "poison": "Poison", "time": "Time", "shield": "Barrier", "arcane": "Arcane"}

## Most scrolls one inventory slot (and the offhand) can hold.
static var scroll_stack_max: int = 3
## Sister staff of each staff: a scroll also works with its staff's sister, at standard power.
static var sister_staff: Dictionary = {"Water": "Ice", "Ice": "Water", "Fire": "Electricity", "Electricity": "Fire",
	"Cosmic": "Earth", "Earth": "Cosmic"}
## Which staff each scroll belongs to (its honing staff). The four scrolls without a staff of their own borrow one.
static var scroll_staff_element: Dictionary = {"fire": "Fire", "water": "Water", "earth": "Earth", "electricity": "Electricity",
	"cosmic": "Cosmic", "ice": "Ice", "poison": "Earth", "time": "Cosmic", "shield": "Ice", "arcane": "Electricity"}
## Borrowed scrolls: they load only in the staff named above (never its sister) and at standard power (not honed).
## Fire and Water staves borrow none.
static var borrowed_scrolls: Array[String] = ["poison", "time", "shield", "arcane"]
## Spell each scroll casts: fireball, water, earth (rock), lightning (fires itself), gravity (black-hole ball), frost.
## The four bottom-row scrolls without a spell of their own still cast Water.
static var scroll_spell: Dictionary = {"fire": "fireball", "water": "water", "earth": "earth", "electricity": "lightning", "cosmic": "gravity",
	"ice": "frost", "poison": "water", "time": "water", "shield": "water", "arcane": "water"}
## Inventory tooltip of each scroll: its quote (the description) ...
static var scroll_quotes: Dictionary = {"fire": "\"Burn, baby, burn\"", "electricity": "\"Shocking\"", "ice": "\"Cold, a little too cold.\"",
	"water": "\"Just keep swimming\"", "earth": "\"Some say this is too much power for a blind girl.\"",
	"cosmic": "\"Zathura is a black hole.\"", "poison": "\"I can't breathe.\"", "time": "\"Yeah, I've got time.\"",
	"shield": "\"I could do this all day.\"", "arcane": "\"Now that's a lot of damage.\""}
## ... and the small red line at the bottom of the tooltip: the staff(s) the scroll works in.
static var scroll_staff_lines: Dictionary = {"fire": "Fire Staff, Electricity Staff", "electricity": "Electricity Staff, Fire Staff",
	"ice": "Ice Staff, Water Staff", "water": "Water Staff, Ice Staff", "earth": "Earth Staff, Cosmic Staff",
	"cosmic": "Cosmic Staff, Earth Staff", "poison": "Earth Staff", "time": "Cosmic Staff", "shield": "Ice Staff", "arcane": "Electricity Staff"}
## Glow colour of each scroll's orb / HUD lights.
static var scroll_colors: Dictionary = {"fire": Color(1.0, 0.45, 0.1), "water": Color(0.3, 0.75, 1.0), "earth": Color(0.3, 0.95, 0.3),
	"electricity": Color(0.6, 0.82, 1.0), "cosmic": Color(0.7, 0.4, 1.0), "ice": Color(0.65, 0.92, 1.0), "poison": Color(0.5, 1.0, 0.1),
	"time": Color(1.0, 0.8, 0.3), "shield": Color(0.4, 0.95, 1.0), "arcane": Color(1.0, 0.5, 0.95)}

@export_group("Scroll Loading")
## Seconds of held right-click to load one scroll.
@export var scroll_load_time: float = 3.0
## Seconds the scroll takes to rise into view on the HUD.
@export var load_rise_time: float = 0.6
## Seconds between the four ring symbols lighting up (top, bottom, left, right).
@export var load_symbol_interval: float = 0.45
## Seconds of burning at the end of the load.
@export var load_burn_time: float = 0.6
## Dec 21: once all 4 symbols are lit, the rest of the load (burn + finish) plays by itself, no more holding needed.
@export var auto_finish_when_lit: bool = true
## Keep loading further scrolls while orbs are already up (holding right-click then both charges and loads).
@export var load_while_orbs_active: bool = true
@export_group("Orbs")
@export_range(1, 3) var max_orbs: int = 3
## Casts an orb lasts before it expires.
@export var orb_shots: int = 15
@export var orb_orbit_radius: float = 0.38
@export var orb_orbit_speed: float = 1.6
## Width of an orb's symbol (metres).
@export var orb_size: float = 0.26
@export var orb_bob_height: float = 0.04
@export var orb_light_energy: float = 0.5
@export_group("Casting")
## Seconds of held right-click for a full charge.
@export var spell_charge_time: float = 0.8
## Lowest charge (0..1) that can be shot. 0 = left-click shoots without aiming (at uncharged_damage_factor).
@export_range(0.0, 1.0, 0.01) var spell_min_charge: float = 0.0
@export var spell_shot_cooldown: float = 0.35
## Damage share of a barely charged shot (a full charge = 1.0).
@export_range(0.0, 1.0, 0.01) var uncharged_damage_factor: float = 0.5
## Scroll in its own staff (honed, raised from 1.5 to 1.8 on Dec 19) / in the sister staff or borrowed (standard).
@export var matching_staff_multiplier: float = 1.8
@export var sister_staff_multiplier: float = 1.0
## Staff power with 1, 2 and 3 usable orbs.
@export var orb_count_power: Array[float] = [1.0, 1.25, 1.5]
## Fan angle between bolts of one cast (degrees).
@export var bolt_spread_degrees: float = 7.0
@export_group("Honed Effects")
## Fire Staff + Fireball: burn that lasts this many seconds...
@export var honed_fire_dot_seconds: float = 0.5
## ...dealing this much damage every honed_fire_dot_tick seconds.
@export var honed_fire_dot_damage: float = 0.2
@export var honed_fire_dot_tick: float = 0.25
## Water Staff + Water bolt: holding the shoot button keeps the water coming (one cast every spell_shot_cooldown).
@export var honed_water_stream: bool = true
## Water Staff + Water bolt: chance to add Bleed, and how much (the bleed meter bursts at 100).
@export_range(0.0, 1.0, 0.01) var honed_water_bleed_chance: float = 0.35
@export var honed_water_bleed: float = 40.0
## Earth Staff + Rock: chance to stun on hit, and for how many seconds.
@export_range(0.0, 1.0, 0.01) var honed_earth_stun_chance: float = 0.2
@export var honed_earth_stun_seconds: float = 1.0
## Cosmic Staff + Gravity Ball: seconds between damage ticks (continuous), dealt to every enemy inside the pull radius.
@export var honed_gravity_tick: float = 0.2
@export_group("Staff Rarity")
## Spell damage multiplier of a Common, Uncommon, Rare, Epic and Legendary staff.
@export var staff_rarity_damage: Array[float] = [1.0, 1.15, 1.3, 1.5, 1.75]
@export_group("Class Specialization")
## Dec 21: Wizard "Staves & Scrolls +1" (damage_mult in character_roster.gd, 1.9) applies from this staff rarity up (2 = Rare).
@export var wizard_spec_min_rarity: int = 2
@export_group("Staff Aiming")
## Show the crosshair whenever a staff is held.
@export var staff_crosshair: bool = true
## Camera field of view while right-click is held (share of the normal one).
@export_range(0.3, 1.0, 0.01) var staff_aim_fov_scale: float = 0.8
## How fast the aim focus eases in and out.
@export var staff_aim_speed: float = 8.0
@export_group("Fireball")
## Damage of one Fireball, Fire element (the Laser Light Blade deals 1.0). Water and the Gravity Ball are measured from it.
@export var fireball_damage: float = 1.0
## Full length of the Broken Car in metres (broken_car_builder.gd END_A 18.9 to END_B -74.4): the Fireball's range.
@export var broken_car_length: float = 93.3
## Seconds a Fireball takes to fly that whole length.
@export var fireball_travel_time: float = 4.0
@export var fireball_hit_radius: float = 1.05 # Dec 21: 1.5x bigger hit area (was 0.7)
@export var fireball_color: Color = Color(1.0, 0.45, 0.1)
@export_group("Earth Rock")
@export var earth_damage: float = 1.0
## Share of the Fireball's range the rock flies (0.5 = half the Broken Car).
@export_range(0.05, 1.0, 0.01) var earth_range_factor: float = 0.5
## Seconds the rock takes to cover that range (the Fireball needs 2 s for the same half car).
@export var earth_travel_time: float = 1.0
@export var earth_hit_radius: float = 1.1
## Radius of the rock (metres).
@export var earth_rock_size: float = 0.3
@export var earth_color: Color = Color(0.25, 0.95, 0.3)
@export_group("Lightning")
@export var lightning_damage: float = 1.0
## Times a Lightning orb fires on its own before it is used up.
@export var lightning_auto_shots: int = 5
## Seconds between its strikes.
@export var lightning_auto_interval: float = 1.5
## How near (metres) the first enemy must be to Space Nomad.
@export var lightning_auto_range: float = 12.0
## Enemies one strike chains across.
@export_range(1, 8) var lightning_chain_targets: int = 3
## Feet between chained enemies.
@export var lightning_chain_feet: float = 10.0
## Seconds a struck enemy is shocked (stunned).
@export var lightning_stun: float = 0.3
@export var lightning_color: Color = Color(0.55, 0.8, 1.0)
@export_group("Gravity Ball")
## Total damage over the ball's life, as a multiple of fireball_damage.
@export var gravity_damage_factor: float = 2.0
## Seconds the black hole lasts, and seconds between its damage ticks.
@export var gravity_duration: float = 4.0
@export var gravity_tick: float = 0.5
@export var gravity_ball_speed: float = 7.0
## Metres it drifts before it hangs in place (it also stops at the first enemy or wall).
@export var gravity_ball_range: float = 9.0
@export var gravity_pull_radius: float = 6.0
@export var gravity_damage_radius: float = 2.5
## Metres per second enemies are dragged inward.
@export var gravity_pull_speed: float = 4.0
## Enemies of this weight or heavier are NOT pulled.
@export var gravity_pull_max_weight: float = 3.0
@export var gravity_ball_size: float = 0.16
@export var gravity_color: Color = Color(0.66, 0.36, 1.0)
@export_group("Frost Bolt")
## Damage of one Frost bolt, Frozen element; it applies the Frozen weapons' Chill / Freeze.
@export var frost_damage: float = 1.0
@export var frost_bolt_speed: float = 26.0
@export var frost_bolt_range: float = 30.0
@export var frost_hit_radius: float = 0.7
@export var frost_color: Color = Color(0.65, 0.92, 1.0)
@export_group("Water Spell")
## Damage of one Water bolt: 0.8x the Fireball.
@export var water_spell_damage: float = 0.8
## Push weight of the Water bolt: enemies of this weight or lighter are shoved back (weight table distances).
@export var water_push_weight: float = 4.0
## Feet an enemy with no assigned weight is pushed.
@export var water_push_unweighted_feet: float = 4.0
@export var water_bolt_speed: float = 22.0
@export var water_bolt_range: float = 28.0
@export var water_bolt_hit_radius: float = 0.7
## Chill stacks a Water bolt adds to a Frost or already Chilled enemy.
@export_range(1, 10) var water_chill_stacks: int = 1
@export var water_bolt_color: Color = Color(0.25, 0.7, 1.0)
@export_group("Spell HUD")
@export var hud_scroll_size: Vector2 = Vector2(120.0, 153.0)
@export var hud_orb_icon_size: float = 42.0

var player: Node3D
var _orbs: Array = [] # {"scroll": id, "shots": int, "node": Node3D}
var _orbit_root: Node3D
var _orbit_phase: float = 0.0
var _load_t: float = 0.0
var _load_scroll: String = ""
var _load_auto: bool = false # all 4 symbols lit: the load runs to the end without holding
var _load_lock: bool = false # right-click must be released after a load before the next one starts
var _charge: float = 0.0
var _next_shot_msec: int = 0
var _staff_element: String = ""
var _font: Font
var _hud: Control
var _hud_slots: Array = [] # [{"icon": TextureRect, "count": Label, "ring": Panel}]
var _load_box: Control
var _scroll_rect: TextureRect
var _scroll_mat: ShaderMaterial
var _lights: Array = [] # 4 Controls: top, bottom, left, right
var _mesh_helper: Node3D # staff_models.gd instance used only for its jagged-arc mesh helpers
var _cross_layer: CanvasLayer
var _cross: Control
var _aim_k: float = 0.0
var _burns: Array = [] # honed Fireball burns: {"node": Node, "left": float, "cd": float}
var _base_fov: float = 0.0
static var _tex_cache: Dictionary = {}

# ---------------------------------------------------------------- items (static: cheats.gd / inventory UI use these)

static func is_staff(item: Dictionary) -> bool:
	return str(item.get("staff", "")) != ""

static func is_scroll(item: Dictionary) -> bool:
	return str(item.get("type", "")) == "scroll" and str(item.get("scroll", "")) != ""

static func scroll_count(item: Dictionary) -> int:
	return maxi(int(item.get("count", 1)), 1)

## Can scroll stack `a` be poured onto `b` (same scroll, different slot)?
static func can_stack_scrolls(a: Dictionary, b: Dictionary) -> bool:
	return is_scroll(a) and is_scroll(b) and str(a.get("scroll")) == str(b.get("scroll")) and str(a.get("id", "")) != str(b.get("id", ""))

## 2 = honed (the scroll's own staff), 1 = standard (its sister staff, or a borrowed scroll in its staff),
## 0 = the scroll does nothing in this staff.
static func staff_power(staff_element: String, scroll_id: String) -> int:
	var own := str(scroll_staff_element.get(scroll_id, ""))
	if staff_element == "" or own == "":
		return 0
	if borrowed_scrolls.has(scroll_id):
		return 1 if own == staff_element else 0
	if own == staff_element:
		return 2
	return 1 if str(sister_staff.get(own, "")) == staff_element else 0

static func make_staff_item(staff_element: String) -> Dictionary:
	if not StaffModels.ELEMENTS.has(staff_element):
		return {}
	return {
		"id": "staff_%s_%d_%d" % [staff_element.to_lower(), Time.get_ticks_msec(), randi() % 100000],
		"type": "weapon",
		"staff": staff_element,
		"name": "%s Staff" % staff_element,
		"element": "",
		"model_path": "",
		"icon_path": ART_DIR + "staff_%s.png" % staff_element.to_lower(),
		"category": "RIGHT HAND // STAFF // %s" % staff_element.to_upper(),
		"description": "Casts loaded scroll spells. %s scrolls are stronger in it; %s scrolls work at standard power. Hold right-click to load a scroll or aim, left-click to shoot. Higher rarity = stronger spells." % [
			staff_element, str(sister_staff.get(staff_element, ""))],
	}

static func make_scroll_item(scroll_id: String) -> Dictionary:
	if not SCROLL_IDS.has(scroll_id):
		return {}
	var own := str(scroll_staff_element.get(scroll_id, ""))
	return {
		"id": "scroll_%s_%d_%d" % [scroll_id, Time.get_ticks_msec(), randi() % 100000],
		"type": "scroll",
		"scroll": scroll_id,
		"name": "%s Scroll" % str(SCROLL_NAMES.get(scroll_id, scroll_id.capitalize())),
		"count": 1,
		"icon_path": ART_DIR + "scroll_%s.png" % scroll_id,
		"category": "OFFHAND // SCROLL",
		"description": ("Offhand scroll, stacks to %d. Loads only in the %s staff (standard): hold right-click for 3 seconds." % [scroll_stack_max, own])
			if borrowed_scrolls.has(scroll_id) else
			("Offhand scroll, stacks to %d. Loads in the %s staff (honed) or the %s staff (standard): hold right-click for 3 seconds." % [
			scroll_stack_max, own, str(sister_staff.get(own, ""))]),
	}

## Rows for the GET ANYTHING cheat list: {"label", "staff": element} or {"label", "scroll": id}.
static func cheat_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for el in StaffModels.ELEMENTS:
		out.append({"label": "STAFF // %s" % el.to_upper(), "staff": el})
	for id in SCROLL_IDS:
		out.append({"label": "SCROLL // %s" % str(SCROLL_NAMES.get(id, id)).to_upper(), "scroll": id})
	return out

static func build_staff_model(staff_element: String) -> Node3D:
	return StaffModels.build(staff_element)

static func load_texture(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null and FileAccess.file_exists(path):
		var img := Image.new()
		if img.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	_tex_cache[path] = tex
	return tex

# ---------------------------------------------------------------- setup / loadout

func setup(the_player: Node3D) -> void:
	player = the_player
	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font
	_orbit_root = Node3D.new()
	_orbit_root.name = "SpellOrbs"
	_orbit_root.top_level = true
	player.add_child(_orbit_root)
	var scene: Node = player.owner if player.owner != null else (get_tree().current_scene if is_inside_tree() else null)
	var scene_key := scene.scene_file_path.get_file().get_basename() if scene != null else ""
	if NO_ORB_SCENES.has(scene_key):
		Engine.remove_meta(ORBS_META_KEY) # orbs last for the run: gone back at the station
	elif Engine.has_meta(ORBS_META_KEY):
		for o: Variant in (Engine.get_meta(ORBS_META_KEY) as Array):
			if o is Dictionary and _orbs.size() < max_orbs:
				_add_orb(str((o as Dictionary).get("scroll", "")), int((o as Dictionary).get("shots", orb_shots)), false)

func _inv_state() -> Dictionary:
	if not Engine.has_meta(INVENTORY_META_KEY):
		return {}
	var st: Variant = Engine.get_meta(INVENTORY_META_KEY)
	return st as Dictionary if st is Dictionary else {}

func _slot_item(key: String) -> Dictionary:
	var it: Variant = _inv_state().get(key, {})
	return it as Dictionary if it is Dictionary else {}

func _click_scheme() -> bool:
	return Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"

func _can_act() -> bool:
	if player == null or _staff_element == "":
		return false
	if not bool(player.get("controls_enabled")) or bool(player.get("is_sitting")) or bool(player.get("inventory_open")):
		return false
	return _click_scheme() or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless"

func _staff_model() -> Node3D:
	var vis: Variant = player.get("equipped_weapon_visual") if player != null else null
	if vis is Node3D and is_instance_valid(vis) and (vis as Node3D).get_child_count() > 0:
		var m := (vis as Node3D).get_child(0) as Node3D
		if m != null and m.has_method("set_charge"):
			return m
	return null

func _usable_orbs() -> Array:
	var out: Array = []
	for o: Dictionary in _orbs:
		if staff_power(_staff_element, str(o["scroll"])) > 0:
			out.append(o)
	return out

# ---------------------------------------------------------------- input

## Called from player.gd `_input`. True = the event belongs to the staff (the car's blade slash must not see it).
func handle_input(event: InputEvent) -> bool:
	if not (event is InputEventMouseButton):
		return false
	var mb := event as InputEventMouseButton
	_staff_element = str(_slot_item("equipped_weapon").get("staff", ""))
	if not _can_act():
		return false
	var click := _click_scheme()
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		return true # held state is read in _process; swallowed so the click-to-move scheme does not slash
	if mb.button_index == MOUSE_BUTTON_LEFT and (not click or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)): # shoots, aimed or not
		if mb.pressed:
			_try_shoot()
		return true
	return false

func _process(delta: float) -> void:
	if player == null:
		return
	_staff_element = str(_slot_item("equipped_weapon").get("staff", ""))
	var held := _can_act() and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if not held:
		_load_lock = false
	# Loading a scroll.
	var off := _slot_item("offhand")
	var can_load := held and not _load_lock and _orbs.size() < max_orbs and is_scroll(off) \
		and staff_power(_staff_element, str(off.get("scroll", ""))) > 0 and (_orbs.is_empty() or load_while_orbs_active)
	if _load_auto and _load_scroll != "" and _can_act():
		_load_t += delta # Dec 21: auto-run after the 4th symbol lit; right-click no longer matters
		if _load_t >= maxf(scroll_load_time, 0.1):
			_finish_load()
	elif can_load:
		if _load_t <= 0.0 or _load_scroll != str(off["scroll"]):
			_load_t = 0.0
			_load_scroll = str(off["scroll"])
			_begin_load_hud(_load_scroll)
		_load_t += delta
		var all_lit_t := load_rise_time + float(maxi(_lights.size(), 4) - 1) * load_symbol_interval + 0.15
		if auto_finish_when_lit and _load_t >= all_lit_t:
			_load_auto = true
			_load_t = maxf(_load_t, scroll_load_time - load_burn_time) # jump straight to the burn
		if _load_t >= maxf(scroll_load_time, 0.1):
			_finish_load()
	elif _load_t > 0.0:
		_cancel_load()
	# Charging.
	if held and not _cast_orbs().is_empty():
		_charge = minf(_charge + delta / maxf(spell_charge_time, 0.05), 1.0)
	else:
		_charge = 0.0
	var model := _staff_model()
	if model != null:
		model.call("set_charge", _charge)
	if honed_water_stream and _staff_element == "Water" and _can_act() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
			and (held or not _click_scheme()) and _has_honed_orb("water"):
		_try_shoot() # Water Staff: a steady stream while the button is held
	_tick_burns(delta)
	_tick_lightning(delta)
	_update_aim(delta, held)
	_update_orbit(delta)
	_update_hud()

# ---------------------------------------------------------------- loading

func _finish_load() -> void:
	var id := _load_scroll
	_load_auto = false
	_load_t = 0.0
	_load_scroll = ""
	_load_lock = true
	if _load_box != null:
		_load_box.visible = false
	if not _consume_offhand_scroll(id):
		return
	_add_orb(id, _shots_for(id), true)
	_save_orbs()

func _cancel_load() -> void:
	_load_auto = false
	_load_t = 0.0
	_load_scroll = ""
	if _load_box != null:
		_load_box.visible = false

## Burns one scroll of the offhand stack (the stack lives in the inventory grid; the offhand is a copy of it).
func _consume_offhand_scroll(scroll_id: String) -> bool:
	var st := _inv_state().duplicate(true)
	var off: Variant = st.get("offhand", {})
	if not (off is Dictionary) or not is_scroll(off) or str((off as Dictionary)["scroll"]) != scroll_id:
		return false
	var off_id := str((off as Dictionary).get("id", ""))
	var grid: Array = st.get("grid", []) if st.get("grid", []) is Array else []
	var found := false
	for i in grid.size():
		var it: Variant = grid[i]
		if it is Dictionary and str((it as Dictionary).get("id", "")) == off_id:
			var left := int((it as Dictionary).get("count", 1)) - 1
			if left <= 0:
				grid[i] = {}
				st["offhand"] = {}
			else:
				(it as Dictionary)["count"] = left
				(off as Dictionary)["count"] = left
			found = true
			break
	if not found: # the offhand stack has no bag copy: burn it straight from the slot
		var left_off := int((off as Dictionary).get("count", 1)) - 1
		if left_off <= 0:
			st["offhand"] = {}
		else:
			(off as Dictionary)["count"] = left_off
	Engine.set_meta(INVENTORY_META_KEY, st)
	var ui: Variant = player.get("inventory_ui")
	if ui is Object and (ui as Object).has_method("refresh_from_state"):
		(ui as Object).call("refresh_from_state", st, str(player.get("inventory_toggle_key")))
	return true

# ---------------------------------------------------------------- orbs

func _add_orb(scroll_id: String, shots: int, burst: bool) -> void:
	if not SCROLL_IDS.has(scroll_id) or shots <= 0 or _orbit_root == null:
		return
	var col: Color = scroll_colors.get(scroll_id, Color.WHITE)
	var node := Node3D.new()
	node.name = "Orb_" + scroll_id
	var halo := MeshInstance3D.new()
	var hq := QuadMesh.new()
	hq.size = Vector2.ONE * orb_size * 1.9
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.albedo_texture = StaffModels.dot_texture()
	hm.albedo_color = Color(col.r, col.g, col.b, 0.55)
	hq.material = hm
	halo.mesh = hq
	halo.name = "Halo"
	node.add_child(halo)
	var sprite := Sprite3D.new()
	sprite.name = "Symbol"
	sprite.texture = load_texture(ART_DIR + "symbol_%s.png" % scroll_id)
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.shaded = false
	sprite.transparent = true
	sprite.render_priority = 1
	sprite.pixel_size = orb_size / 384.0
	node.add_child(sprite)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = col
	light.light_energy = orb_light_energy
	light.omni_range = 1.4
	node.add_child(light)
	var motes := CPUParticles3D.new()
	motes.amount = 8
	motes.lifetime = 0.7
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	motes.emission_sphere_radius = orb_size * 0.35
	motes.gravity = Vector3(0.0, 0.25, 0.0)
	motes.spread = 180.0
	motes.initial_velocity_max = 0.15
	motes.scale_amount_min = 0.4
	var mq := QuadMesh.new()
	mq.size = Vector2.ONE * 0.035
	var mm := hm.duplicate() as StandardMaterial3D
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mm.albedo_color = col
	mq.material = mm
	motes.mesh = mq
	node.add_child(motes)
	_orbit_root.add_child(node)
	_orbs.append({"scroll": scroll_id, "shots": shots, "node": node})
	if burst:
		node.scale = Vector3.ONE * 0.05
		node.create_tween().tween_property(node, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _expire_orb(o: Dictionary) -> void:
	_orbs.erase(o)
	var node := o["node"] as Node3D
	if node == null or not is_instance_valid(node):
		return
	var tw := node.create_tween()
	tw.tween_property(node, "scale", Vector3.ONE * 1.6, 0.12)
	tw.tween_property(node, "scale", Vector3.ONE * 0.01, 0.2)
	tw.tween_callback(node.queue_free)

func _save_orbs() -> void:
	var out: Array = []
	for o: Dictionary in _orbs:
		out.append({"scroll": o["scroll"], "shots": o["shots"]})
	Engine.set_meta(ORBS_META_KEY, out)

func _update_orbit(delta: float) -> void:
	if _orbit_root == null:
		return
	_orbit_root.visible = not _orbs.is_empty() and player.visible
	if _orbs.is_empty():
		return
	var anchor := player.global_position + Vector3(0.0, 2.2, 0.0)
	if player.has_method("get_spell_orbit_anchor"):
		anchor = player.call("get_spell_orbit_anchor")
	_orbit_root.global_position = anchor
	_orbit_phase = fmod(_orbit_phase + delta * orb_orbit_speed * (1.0 + _charge * 2.0), TAU)
	var n := _orbs.size()
	var radius := orb_orbit_radius * lerpf(1.0, 0.72, _charge)
	for i in n:
		var o: Dictionary = _orbs[i]
		var node := o["node"] as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var a := _orbit_phase + TAU * float(i) / float(n)
		var target := Vector3(cos(a) * radius, sin(_orbit_phase * 1.7 + float(i) * 2.1) * orb_bob_height, sin(a) * radius)
		node.position = node.position.lerp(target, clampf(delta * 10.0, 0.0, 1.0))
		var usable := staff_power(_staff_element, str(o["scroll"])) > 0
		var sprite := node.get_node_or_null("Symbol") as Sprite3D
		if sprite != null:
			sprite.modulate = Color(1, 1, 1, 1.0 if usable else 0.35)
		var light := node.get_node_or_null("Light") as OmniLight3D
		if light != null:
			light.light_energy = orb_light_energy * (1.0 + _charge * 2.0) * (1.0 if usable else 0.3)

# ---------------------------------------------------------------- casting

func _spell_of(scroll_id: String) -> String:
	return str(scroll_spell.get(scroll_id, "water"))

## Casts this scroll's orb lasts: the Lightning orb fires itself a few times, the others last orb_shots casts.
func _shots_for(scroll_id: String) -> int:
	return lightning_auto_shots if _spell_of(scroll_id) == "lightning" else orb_shots

## Usable orbs that a left-click fires (the Lightning orb fires on its own instead).
func _cast_orbs() -> Array:
	var out: Array = []
	for o: Dictionary in _usable_orbs():
		if _spell_of(str(o["scroll"])) != "lightning":
			out.append(o)
	return out

## Spell damage multiplier of the held staff's rarity (Common .. Legendary).
func _staff_rarity_mult() -> float:
	if staff_rarity_damage.is_empty():
		return 1.0
	var tier := clampi(int(_slot_item("equipped_weapon").get("rarity", 0)), 0, staff_rarity_damage.size() - 1)
	return float(staff_rarity_damage[tier])

## Staff power: grows with the number of usable orbs, times the staff's rarity.
func _staff_power_mult() -> float:
	var n := _usable_orbs().size()
	var power := float(orb_count_power[clampi(n, 1, orb_count_power.size()) - 1]) if not orb_count_power.is_empty() else 1.0
	return power * _staff_rarity_mult() * _class_spec_mult() * _post_boss_mult() * RitualBlessing.spell_mult()

## Dec 21: Wizard class specialization multiplier (Rare+ staves). Spells cost no Over Charge, so only the damage part applies.
func _class_spec_mult() -> float:
	var sp := CharacterRoster.get_selected_specialization()
	if str(sp.get("id", "")) != "staves_scrolls":
		return 1.0
	if int(_slot_item("equipped_weapon").get("rarity", 0)) < wizard_spec_min_rarity:
		return 1.0
	return float(sp.get("damage_mult", 1.0))

## Dec 21: the run's post-boss Ranged Weapons picks (+15% each) also boost Staves & Scrolls.
func _post_boss_mult() -> float:
	var rm := get_node_or_null("/root/RunManager")
	return float(rm.call("spec_damage_multiplier", "ranged")) if rm != null and rm.has_method("spec_damage_multiplier") else 1.0

func _match_mult(scroll_id: String) -> float:
	return matching_staff_multiplier if staff_power(_staff_element, scroll_id) >= 2 else sister_staff_multiplier

func _try_shoot() -> void:
	var now := Time.get_ticks_msec()
	if now < _next_shot_msec or _charge < spell_min_charge:
		return
	var firing := _cast_orbs()
	if firing.is_empty():
		return
	_next_shot_msec = now + int(maxf(spell_shot_cooldown, 0.05) * 1000.0)
	var n := firing.size()
	var power := _staff_power_mult()
	var charge_mult := lerpf(uncharged_damage_factor, 1.0, _charge)
	if player.has_method("face_camera_forward"):
		player.call("face_camera_forward")
	var model := _staff_model()
	var origin := player.global_position + Vector3(0.0, 1.4, 0.0)
	if model != null and model.get("tip") is Node3D:
		origin = (model.get("tip") as Node3D).global_position
	var dir := _aim_direction(origin)
	var side := dir.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	for i in n:
		var o: Dictionary = firing[i]
		var ang := deg_to_rad(bolt_spread_degrees) * (float(i) - float(n - 1) * 0.5)
		var d := (dir * cos(ang) + side * sin(ang)).normalized()
		_spawn_bolt(_spell_of(str(o["scroll"])), origin, d, power * charge_mult * _match_mult(str(o["scroll"])), staff_power(_staff_element, str(o["scroll"])) >= 2)
		o["shots"] = int(o["shots"]) - 1
	for o: Dictionary in firing:
		if int(o["shots"]) <= 0:
			_expire_orb(o)
	_save_orbs()
	_charge = 0.0
	_load_t = 0.0 # a cast restarts the scroll that was loading
	if _load_box != null:
		_load_box.visible = false
	if model != null: # short thrust along the staff
		var tw := model.create_tween()
		var rest := model.position
		tw.tween_property(model, "position", rest + model.basis.y.normalized() * 0.3, 0.05)
		tw.tween_property(model, "position", rest, 0.16)

## Where the camera's crosshair points (WASD scheme); the way Space Nomad faces otherwise.
## Dec 18: the crosshair is the screen centre, so the aim ray goes through the centre pixel of the view (stays right with
## the shoulder camera, zoom and fov). Triggers (Area3D) and the player's own body are ignored, and so is anything between
## the camera and the staff. Every bolt then flies from the staff tip to the point under the crosshair.
func _aim_direction(origin: Vector3) -> Vector3:
	var cam: Variant = player.get("player_camera")
	if cam is Camera3D and not _click_scheme():
		var c := cam as Camera3D
		var centre := c.get_viewport().get_visible_rect().size * 0.5
		var from := c.project_ray_origin(centre)
		var fwd := c.project_ray_normal(centre)
		var skip := from.distance_to(origin) + 0.5
		var target := from + fwd * (broken_car_length + skip)
		var q := PhysicsRayQueryParameters3D.create(from + fwd * skip, target)
		if player is CollisionObject3D:
			q.exclude = [(player as CollisionObject3D).get_rid()]
		q.collide_with_areas = false
		var hit := c.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			target = hit["position"]
		var d := target - origin
		if d.length_squared() > 0.01:
			return d.normalized()
	if player.has_method("get_facing_direction"):
		return player.call("get_facing_direction")
	return Vector3.FORWARD

func _frozen_element() -> String:
	var el := get_node_or_null("/root/Elements")
	return str(el.get("frozen_element")) if el != null and el.get("frozen_element") != null else "Frozen"

func _spawn_bolt(spell: String, origin: Vector3, dir: Vector3, damage_mult: float, honed: bool = false) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	if spell == "gravity":
		_spawn_gravity_ball(scene, origin, dir, damage_mult, honed)
		return
	var bolt := SpellBolt.new()
	bolt.name = "SpellBolt"
	bolt.kind = spell
	match spell:
		"fireball": # straight shot, the whole Broken Car in fireball_travel_time
			bolt.element = "Fire"
			bolt.damage = fireball_damage * damage_mult
			bolt.max_range = broken_car_length
			bolt.velocity = dir * (broken_car_length / maxf(fireball_travel_time, 0.05))
			bolt.hit_radius = fireball_hit_radius
			bolt.color = fireball_color
		"earth": # big rock: half the Fireball's range, reached in earth_travel_time
			bolt.element = "Earth"
			bolt.damage = earth_damage * damage_mult
			bolt.max_range = broken_car_length * earth_range_factor
			bolt.velocity = dir * (bolt.max_range / maxf(earth_travel_time, 0.05))
			bolt.hit_radius = earth_hit_radius
			bolt.color = earth_color
			bolt.size = earth_rock_size
		"frost": # a Frozen weapon hit at range: standard Chill / Freeze
			bolt.element = _frozen_element()
			bolt.damage = frost_damage * damage_mult
			bolt.max_range = frost_bolt_range
			bolt.velocity = dir * frost_bolt_speed
			bolt.hit_radius = frost_hit_radius
			bolt.chill_stacks = 1 if honed else 0 # only the Ice Staff's Frost chills / freezes like the ice weapons
			bolt.color = frost_color
		_: # "water": 0.8x and a push
			bolt.kind = "water"
			bolt.element = "Water"
			bolt.damage = water_spell_damage * damage_mult
			bolt.velocity = dir * water_bolt_speed
			bolt.max_range = water_bolt_range
			bolt.hit_radius = water_bolt_hit_radius
			bolt.chill_stacks = water_chill_stacks
			bolt.color = water_bolt_color
	bolt.shooter = player
	bolt.on_hit = _on_bolt_hit.bind(honed)
	scene.add_child(bolt)
	bolt.global_position = origin
	bolt.build_visual()

func _on_bolt_hit(kind: String, target: Node, dir: Vector3, honed: bool = false) -> void:
	if not (target is Node3D) or not is_instance_valid(target):
		return
	if kind == "water":
		_push_enemy(target as Node3D, dir)
	if not honed or target.get("alive") == false:
		return
	match kind:
		"fireball": # burn
			if honed_fire_dot_seconds > 0.0 and honed_fire_dot_damage > 0.0:
				for b: Dictionary in _burns:
					if b["node"] == target:
						b["left"] = honed_fire_dot_seconds
						return
				_burns.append({"node": target, "left": honed_fire_dot_seconds, "cd": maxf(honed_fire_dot_tick, 0.05)})
		"water": # Bleed through the weapons' own bleed meter (weapon_specials.gd add_bleed)
			if randf() < honed_water_bleed_chance:
				var scene := get_tree().current_scene
				var sp: Node = scene.find_child("WeaponSpecials", true, false) if scene != null else null
				if sp != null and sp.has_method("add_bleed") and sp.has_method("bleed_burst"):
					sp.call("add_bleed", target, honed_water_bleed, float(sp.call("bleed_burst", int(_slot_item("equipped_weapon").get("rarity", 0)))))
		"earth": # stun (circling stars)
			if randf() < honed_earth_stun_chance:
				var el := get_node_or_null("/root/Elements")
				if el != null and el.has_method("shock_target"):
					el.call("shock_target", target, honed_earth_stun_seconds)

## Honed Fireball burn: small damage ticks on each burning enemy until its time runs out.
func _tick_burns(delta: float) -> void:
	for b: Dictionary in _burns.duplicate():
		var n: Variant = b["node"]
		if not is_instance_valid(n) or (n as Node).get("alive") == false:
			_burns.erase(b)
			continue
		b["left"] = float(b["left"]) - delta
		b["cd"] = float(b["cd"]) - delta
		if float(b["cd"]) <= 0.0:
			b["cd"] = maxf(honed_fire_dot_tick, 0.05)
			(n as Node).call("take_hit", honed_fire_dot_damage)
		if float(b["left"]) <= 0.0:
			_burns.erase(b)

## Is an orb of this spell up that the held staff hones?
func _has_honed_orb(spell: String) -> bool:
	for o: Dictionary in _orbs:
		if _spell_of(str(o["scroll"])) == spell and staff_power(_staff_element, str(o["scroll"])) >= 2:
			return true
	return false

## The enemy weight registry (weight_knockback_system.gd), owned by the archetype weapon table.
func _weight_system() -> Object:
	var drops: GDScript = load("res://scripts/weapon_drops.gd")
	var mgr: Variant = drops.call("manager") if drops != null else null
	var ws: Variant = (mgr as Object).get("weight_system") if mgr is Object else null
	return ws as Object if ws is Object and (ws as Object).has_method("spell_can_move") else null

## Water spell: shoves an enemy of weight water_push_weight or lighter away, by the weight table's feet for that weight.
func _push_enemy(target: Node3D, dir: Vector3) -> void:
	if target.get("alive") == false:
		return
	var el := get_node_or_null("/root/Elements")
	if el != null and bool(el.call("is_frozen", target)):
		return
	var feet := water_push_unweighted_feet
	var ws := _weight_system()
	if ws != null:
		if not bool(ws.call("spell_can_move", target, water_push_weight, true)):
			return
		var ew := float(ws.call("enemy_weight", target))
		if ew >= 0.0:
			feet = float(ws.call("feet_for_weights", water_push_weight, ew))
	var flat := Vector3(dir.x, 0.0, dir.z)
	if feet <= 0.0 or flat.length_squared() < 0.0001:
		return
	flat = flat.normalized()
	var dist := feet * 0.3048
	var from := target.global_position + Vector3(0.0, 0.7, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + flat * (dist + 0.6))
	var skip: Array[RID] = []
	for n: Node in [target, player]:
		if n is CollisionObject3D:
			skip.append((n as CollisionObject3D).get_rid())
	q.exclude = skip
	var hit := target.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		dist = maxf(from.distance_to(hit["position"]) - 0.6, 0.0)
	if dist <= 0.02:
		return
	var tw := target.create_tween()
	tw.tween_property(target, "global_position", target.global_position + flat * dist, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

# ---------------------------------------------------------------- Gravity Ball

func _spawn_gravity_ball(scene: Node, origin: Vector3, dir: Vector3, damage_mult: float, honed: bool = false) -> void:
	var ball := GravityBall.new()
	ball.name = "GravityBall"
	ball.velocity = dir * gravity_ball_speed
	ball.max_travel = gravity_ball_range
	ball.duration = maxf(gravity_duration, 0.2)
	ball.tick = clampf(honed_gravity_tick if honed else gravity_tick, 0.05, ball.duration) # honed: continuous damage
	# 2x the Fireball's damage in total, spread over the ball's life.
	ball.damage_per_tick = fireball_damage * gravity_damage_factor * damage_mult / maxf(ball.duration / ball.tick, 1.0)
	ball.pull_radius = gravity_pull_radius
	ball.damage_radius = gravity_pull_radius if honed else gravity_damage_radius # honed: hurts everything it is pulling
	ball.pull_speed = gravity_pull_speed
	ball.pull_max_weight = gravity_pull_max_weight
	ball.weights = _weight_system()
	ball.color = gravity_color
	ball.ball_size = gravity_ball_size
	ball.shooter = player
	scene.add_child(ball)
	ball.global_position = origin
	ball.build_visual()

# ---------------------------------------------------------------- Lightning (fires on its own while orbiting)

func _enemy_center(t: Node3D) -> Vector3:
	if t.has_method("get_hit_center"):
		return t.call("get_hit_center")
	return t.global_position + Vector3(0.0, 0.9, 0.0)

func _live_enemies() -> Array:
	var out: Array = []
	for t: Node in get_tree().get_nodes_in_group("blade_target"):
		if t is Node3D and t.has_method("take_hit") and t.get("alive") != false:
			out.append(t)
	return out

## Up to lightning_chain_targets enemies: the nearest one in range of Space Nomad, then each next one within
## lightning_chain_feet of the one before.
func _lightning_chain() -> Array:
	var pool := _live_enemies()
	var chain: Array = []
	var at := player.global_position + Vector3(0.0, 1.0, 0.0)
	var reach := lightning_auto_range
	while chain.size() < lightning_chain_targets and not pool.is_empty():
		var best: Node3D = null
		var best_d := reach
		for t: Node3D in pool:
			var d := at.distance_to(_enemy_center(t))
			if d <= best_d:
				best = t
				best_d = d
		if best == null:
			break
		chain.append(best)
		pool.erase(best)
		at = _enemy_center(best)
		reach = lightning_chain_feet * 0.3048
	return chain

func _tick_lightning(delta: float) -> void:
	if _staff_element == "" or not bool(player.get("controls_enabled")):
		return
	for o: Dictionary in _orbs.duplicate():
		var id := str(o["scroll"])
		if _spell_of(id) != "lightning" or staff_power(_staff_element, id) <= 0:
			continue
		o["cd"] = float(o.get("cd", lightning_auto_interval * 0.5)) - delta
		if float(o["cd"]) > 0.0:
			continue
		var chain := _lightning_chain()
		if chain.is_empty():
			o["cd"] = 0.2 # nobody in range: look again shortly
			continue
		o["cd"] = maxf(lightning_auto_interval, 0.1)
		var node := o["node"] as Node3D
		var prev := node.global_position if node != null and is_instance_valid(node) else player.global_position + Vector3(0.0, 2.2, 0.0)
		var dmg := lightning_damage * _staff_power_mult() * _match_mult(id)
		var el := get_node_or_null("/root/Elements")
		for t: Node3D in chain:
			var c := _enemy_center(t)
			_lightning_fx(prev, c)
			prev = c
			if el != null and el.has_method("spell_hit"):
				el.call("spell_hit", t, dmg, "Electric", 0)
			else:
				t.call("take_hit", dmg)
			if el != null and el.has_method("shock_target") and is_instance_valid(t):
				el.call("shock_target", t, lightning_stun)
		o["shots"] = int(o["shots"]) - 1
		if int(o["shots"]) <= 0:
			_expire_orb(o)
		_save_orbs()

## A forked bolt from `a` to `b`: two jagged arcs that re-shape once, a flash and sparks on the struck enemy.
func _lightning_fx(a: Vector3, b: Vector3) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	if _mesh_helper == null or not is_instance_valid(_mesh_helper):
		_mesh_helper = StaffModels.new() # never enters the tree: only its mesh helpers are used
	var fx := Node3D.new()
	fx.top_level = true
	scene.add_child(fx)
	fx.global_transform = Transform3D.IDENTITY
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.88, 0.95, 1.0)
	mat.emission_enabled = true
	mat.emission = lightning_color
	mat.emission_energy_multiplier = 5.0
	var arcs: Array[MeshInstance3D] = []
	var jitter := clampf(a.distance_to(b) * 0.09, 0.08, 0.5)
	for k in 2:
		var mi := MeshInstance3D.new()
		mi.material_override = mat
		mi.mesh = _mesh_helper.call("_tube_mesh", _mesh_helper.call("_jag", a, b, jitter), 0.022 if k == 0 else 0.011, 5, false)
		fx.add_child(mi)
		arcs.append(mi)
	var light := OmniLight3D.new()
	light.light_color = lightning_color
	light.light_energy = 4.0
	light.omni_range = 4.5
	fx.add_child(light)
	light.global_position = b
	var sparks := CPUParticles3D.new()
	sparks.one_shot = true
	sparks.explosiveness = 0.9
	sparks.amount = 18
	sparks.lifetime = 0.3
	sparks.spread = 180.0
	sparks.initial_velocity_min = 1.5
	sparks.initial_velocity_max = 5.0
	sparks.gravity = Vector3(0.0, -6.0, 0.0)
	sparks.scale_amount_min = 0.3
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.07
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm.billboard_keep_scale = true
	pm.albedo_color = lightning_color.lightened(0.4)
	pm.albedo_texture = StaffModels.dot_texture()
	q.material = pm
	sparks.mesh = q
	fx.add_child(sparks)
	sparks.global_position = b
	sparks.emitting = true
	var helper := _mesh_helper
	var tw := fx.create_tween()
	tw.tween_interval(0.06)
	tw.tween_callback(func() -> void:
		if is_instance_valid(helper):
			for mi2: MeshInstance3D in arcs:
				mi2.mesh = helper.call("_tube_mesh", helper.call("_jag", a, b, jitter), 0.014, 5, false)
	)
	tw.tween_property(light, "light_energy", 0.0, 0.12)
	tw.tween_callback(func() -> void:
		for mi2: MeshInstance3D in arcs:
			mi2.visible = false
	)
	tw.tween_interval(0.35)
	tw.tween_callback(fx.queue_free)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _mesh_helper != null and is_instance_valid(_mesh_helper):
		_mesh_helper.free()

# ---------------------------------------------------------------- crosshair / aim focus

## The crosshair stays up while a staff is held; holding right-click focuses the aim (ticks close in, camera zooms a little).
func _update_aim(delta: float, held: bool) -> void:
	var show := staff_crosshair and _staff_element != "" and _can_act() and not _click_scheme()
	if show and (_cross == null or not is_instance_valid(_cross)):
		_cross_layer = CanvasLayer.new()
		_cross_layer.name = "StaffCrosshair"
		_cross_layer.layer = 15
		add_child(_cross_layer)
		_cross = CrosshairScript.new()
		_cross_layer.add_child(_cross)
	_aim_k = move_toward(_aim_k, 1.0 if (held and show) else 0.0, delta * maxf(staff_aim_speed, 0.1))
	if _cross != null and is_instance_valid(_cross):
		_cross.visible = show
		if show:
			_cross.set("staff_aim_k", _aim_k)
			_cross.call("place", _cross.get_viewport_rect().size * 0.5, _aim_k)
	var cam: Variant = player.get("player_camera")
	if cam is Camera3D:
		if _aim_k > 0.001:
			if _base_fov <= 0.0:
				_base_fov = (cam as Camera3D).fov
			(cam as Camera3D).fov = _base_fov * lerpf(1.0, staff_aim_fov_scale, _aim_k)
		elif _base_fov > 0.0:
			(cam as Camera3D).fov = _base_fov
			_base_fov = 0.0

# ---------------------------------------------------------------- spell projectiles

## A flying spell bolt (Fireball, Water, Earth rock, Frost shard), each with its own look, trail and impact.
## Hits the first "blade_target" on its path (Elements.spell_hit) or bursts on a wall.
class SpellBolt extends Node3D:
	var kind: String = "water"
	var velocity: Vector3 = Vector3.ZERO
	var damage: float = 1.0
	var element: String = "Water"
	var max_range: float = 28.0
	var hit_radius: float = 0.7
	var chill_stacks: int = 1
	var size: float = 0.3
	var color: Color = Color(0.25, 0.7, 1.0)
	var shooter: Node3D
	var on_hit: Callable
	var _travelled: float = 0.0
	var _done: bool = false
	var _tumble: Node3D
	var _models: GDScript = load("res://scripts/staff_models.gd")

	func _flow_mat(a: Color, b: Color, speed: float, scale_v: float, power: float, fade_tip: float) -> ShaderMaterial:
		var sm := ShaderMaterial.new()
		sm.shader = _models.call("_shader", "flow")
		sm.set_shader_parameter("col_a", Vector3(a.r, a.g, a.b))
		sm.set_shader_parameter("col_b", Vector3(b.r, b.g, b.b))
		sm.set_shader_parameter("speed", speed)
		sm.set_shader_parameter("scale", scale_v)
		sm.set_shader_parameter("power", power)
		sm.set_shader_parameter("fade_tip", fade_tip)
		return sm

	func _glow_ball(radius: float, albedo: Color, glow: Color, energy: float) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = radius
		s.height = radius * 2.0
		var m := StandardMaterial3D.new()
		m.albedo_color = albedo
		m.emission_enabled = true
		m.emission = glow
		m.emission_energy_multiplier = energy
		s.material = m
		mi.mesh = s
		add_child(mi)
		return mi

	## Billboard dot particles. additive = glow (sparks, droplets); not additive = dust / smoke.
	func _dots(col: Color, dot_size: float, additive: bool = true) -> QuadMesh:
		var q := QuadMesh.new()
		q.size = Vector2.ONE * dot_size
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if additive:
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.vertex_color_use_as_albedo = true
		m.albedo_color = col
		m.albedo_texture = _models.call("dot_texture")
		q.material = m
		return q

	func _trail(mesh: Mesh, amount: int, life: float, radius: float, grav: Vector3, speed: float) -> CPUParticles3D:
		var p := CPUParticles3D.new()
		p.amount = amount
		p.lifetime = life
		p.local_coords = false
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = radius
		p.gravity = grav
		p.spread = 180.0
		p.initial_velocity_max = speed
		p.scale_amount_min = 0.4
		p.mesh = mesh
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		p.color_ramp = g
		add_child(p)
		return p

	func _light(energy: float, reach: float) -> void:
		var l := OmniLight3D.new()
		l.light_color = color
		l.light_energy = energy
		l.omni_range = reach
		add_child(l)

	func build_visual() -> void:
		if velocity.length_squared() > 0.001:
			var up := Vector3.UP if absf(velocity.normalized().y) < 0.98 else Vector3.RIGHT
			look_at(global_position + velocity, up)
		match kind:
			"fireball": # white-hot core in a rolling flame, embers and smoke behind it
				_glow_ball(0.13, Color(1.0, 0.95, 0.7), Color(1.0, 0.75, 0.3), 5.0)
				var flame := MeshInstance3D.new()
				var fs := SphereMesh.new()
				fs.radius = 0.24
				fs.height = 0.48
				fs.material = _flow_mat(Color(1.0, 0.85, 0.35), Color(1.0, 0.22, 0.02), 4.0, 6.0, 1.5, 0.0)
				flame.mesh = fs
				flame.scale = Vector3(1.0, 2.6, 1.0)
				flame.rotation_degrees = Vector3(90.0, 0.0, 0.0)
				flame.position = Vector3(0.0, 0.0, 0.22)
				add_child(flame)
				_trail(_dots(Color(1.0, 0.55, 0.12), 0.09), 40, 0.55, 0.1, Vector3(0.0, 1.6, 0.0), 0.7)
				_trail(_dots(Color(0.12, 0.1, 0.1, 0.5), 0.28, false), 14, 0.9, 0.08, Vector3(0.0, 0.9, 0.0), 0.3)
				_light(2.6, 4.5)
			"earth": # a tumbling cracked boulder shedding dust and pebbles
				var helper: Node3D = _models.new()
				var stone: ShaderMaterial = helper.call("_smat", "crack", {"rock": Vector3(0.2, 0.3, 0.18), "glow": Vector3(color.r, color.g, color.b), "energy": 2.6, "scale": 6.0})
				var rock: MeshInstance3D = helper.call("_crystal", size, size * 0.9, size * 0.75, size * 0.7, 7, stone, 0.22, randi() % 1000)
				helper.free()
				_tumble = Node3D.new()
				add_child(_tumble)
				_tumble.add_child(rock)
				_trail(_dots(Color(0.42, 0.36, 0.26, 0.6), 0.34, false), 18, 0.6, size * 0.6, Vector3(0.0, 0.4, 0.0), 0.5)
				_trail(_dots(color.lightened(0.2), 0.06), 16, 0.5, size * 0.7, Vector3(0.0, -6.0, 0.0), 1.2)
				_light(0.9, 3.0)
			"frost": # a spinning ice shard in a cold halo, snow falling off it
				var helper2: Node3D = _models.new()
				var ice: Material = helper2.call("_crystal_mat", Color(0.75, 0.93, 1.0), 1.6, 0.8)
				var shard: MeshInstance3D = helper2.call("_crystal", 0.075, 0.1, 0.34, 0.14, 6, ice)
				helper2.free()
				_tumble = Node3D.new()
				_tumble.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
				add_child(_tumble)
				_tumble.add_child(shard)
				var halo := MeshInstance3D.new()
				var halo_quad := _dots(Color(color.r, color.g, color.b, 0.55), 0.7)
				(halo_quad.material as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
				halo.mesh = halo_quad
				add_child(halo)
				_trail(_dots(Color(0.92, 0.98, 1.0), 0.05), 34, 0.8, 0.09, Vector3(0.0, -1.4, 0.0), 0.5)
				_light(1.4, 3.2)
			_: # water: a bright bead in a streaming shell, droplets falling behind
				_glow_ball(0.09, Color(0.85, 0.97, 1.0), color.lightened(0.3), 3.5).scale = Vector3(1.0, 1.0, 1.9)
				var shell := MeshInstance3D.new()
				var ss := SphereMesh.new()
				ss.radius = 0.17
				ss.height = 0.34
				ss.material = _flow_mat(Color(0.8, 0.97, 1.0), color, 3.0, 6.0, 1.2, 0.0)
				shell.mesh = ss
				shell.scale = Vector3(1.0, 2.4, 1.0)
				shell.rotation_degrees = Vector3(90.0, 0.0, 0.0)
				add_child(shell)
				_trail(_dots(color.lightened(0.25), 0.07), 28, 0.45, 0.08, Vector3(0.0, -3.0, 0.0), 0.6)
				_light(1.6, 3.0)

	func _physics_process(delta: float) -> void:
		if _done:
			return
		if _tumble != null:
			if kind == "earth":
				_tumble.rotate_x(delta * 9.0)
				_tumble.rotate_z(delta * 3.0)
			else:
				_tumble.rotate_object_local(Vector3.UP, delta * 12.0)
		var from := global_position
		var to := from + velocity * delta
		var best: Node = null
		var best_d := INF
		for t: Node in get_tree().get_nodes_in_group("blade_target"):
			if not (t is Node3D) or not t.has_method("take_hit") or t.get("alive") == false:
				continue
			var c: Vector3 = (t as Node3D).global_position + Vector3(0.0, 0.9, 0.0)
			if t.has_method("get_hit_center"):
				c = t.call("get_hit_center")
			if Geometry3D.get_closest_point_to_segment(c, from, to).distance_to(c) <= hit_radius and from.distance_to(c) < best_d:
				best = t
				best_d = from.distance_to(c)
		var q := PhysicsRayQueryParameters3D.create(from, to)
		if shooter is CollisionObject3D:
			q.exclude = [(shooter as CollisionObject3D).get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if best == null and not hit.is_empty():
			var n: Node = hit["collider"] as Node
			while n != null: # a body that belongs to an enemy counts as that enemy
				if n.is_in_group("blade_target") and n.has_method("take_hit") and n.get("alive") != false:
					best = n
					break
				n = n.get_parent()
			if best == null:
				_finish(hit["position"])
				return
		if best != null:
			var at: Vector3 = hit["position"] if not hit.is_empty() else Geometry3D.get_closest_point_to_segment(global_position, from, to)
			var el := get_node_or_null("/root/Elements")
			if el != null and el.has_method("spell_hit"):
				el.call("spell_hit", best, damage, element, chill_stacks)
			else:
				best.call("take_hit", damage)
			if on_hit.is_valid() and is_instance_valid(best):
				on_hit.call(kind, best, velocity.normalized())
			_finish(at)
			return
		global_position = to
		_travelled += velocity.length() * delta
		if _travelled >= max_range:
			_finish(to)

	func _burst(fx: Node3D, mesh: Mesh, amount: int, life: float, v_min: float, v_max: float, grav: Vector3) -> void:
		var b := CPUParticles3D.new()
		b.one_shot = true
		b.explosiveness = 1.0
		b.amount = amount
		b.lifetime = life
		b.spread = 180.0
		b.initial_velocity_min = v_min
		b.initial_velocity_max = v_max
		b.gravity = grav
		b.scale_amount_min = 0.4
		b.mesh = mesh
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		b.color_ramp = g
		fx.add_child(b)
		b.emitting = true

	## Impact, one per spell: fire blast, water splash, rock shatter, ice burst.
	func _finish(at: Vector3) -> void:
		_done = true
		var scene := get_tree().current_scene
		if scene != null:
			var fx := Node3D.new()
			scene.add_child(fx)
			fx.global_position = at
			var ring_scale := 4.0
			var flash := 3.0
			match kind:
				"fireball": # fireball: a swelling flame puff, embers thrown up, smoke
					_burst(fx, _dots(Color(1.0, 0.6, 0.15), 0.12), 40, 0.6, 2.0, 6.0, Vector3(0.0, 2.0, 0.0))
					_burst(fx, _dots(Color(0.1, 0.09, 0.09, 0.55), 0.5, false), 12, 1.0, 0.4, 1.4, Vector3(0.0, 1.2, 0.0))
					var puff := MeshInstance3D.new()
					var ps := SphereMesh.new()
					ps.radius = 0.35
					ps.height = 0.7
					var pm := _flow_mat(Color(1.0, 0.9, 0.45), Color(1.0, 0.25, 0.02), 5.0, 5.0, 2.0, 0.0)
					ps.material = pm
					puff.mesh = ps
					fx.add_child(puff)
					var ptw := puff.create_tween()
					ptw.set_parallel(true)
					ptw.tween_property(puff, "scale", Vector3.ONE * 3.2, 0.32).set_ease(Tween.EASE_OUT)
					ptw.tween_property(pm, "shader_parameter/power", 0.0, 0.32)
					flash = 5.0
					ring_scale = 5.0
				"earth": # rock: chunks and pebbles fly, a low dust cloud rolls out
					var helper: Node3D = _models.new()
					var stone: ShaderMaterial = helper.call("_smat", "crack", {"rock": Vector3(0.2, 0.3, 0.18), "glow": Vector3(color.r, color.g, color.b), "energy": 2.0, "scale": 10.0})
					var chunk: MeshInstance3D = helper.call("_crystal", size * 0.22, size * 0.2, size * 0.2, size * 0.16, 5, stone, 0.3, 7)
					helper.free()
					var chunk_mesh := chunk.mesh
					chunk_mesh.surface_set_material(0, stone)
					chunk.free()
					_burst(fx, chunk_mesh, 14, 0.9, 2.5, 7.0, Vector3(0.0, -14.0, 0.0))
					_burst(fx, _dots(Color(0.45, 0.38, 0.27, 0.6), 0.6, false), 16, 0.9, 0.8, 2.6, Vector3(0.0, 0.3, 0.0))
					flash = 1.5
					ring_scale = 6.0
				"frost": # ice: needle shards, a cold mist and falling snow
					_burst(fx, _dots(Color(0.9, 0.98, 1.0), 0.08), 36, 0.6, 2.0, 6.5, Vector3(0.0, -7.0, 0.0))
					_burst(fx, _dots(Color(0.7, 0.9, 1.0, 0.35), 0.7), 10, 0.9, 0.3, 1.2, Vector3(0.0, -0.4, 0.0))
					ring_scale = 3.5
				_: # water: droplets arc out and fall
					_burst(fx, _dots(color.lightened(0.25), 0.09), 30, 0.5, 1.5, 4.5, Vector3(0.0, -9.0, 0.0))
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.2
			tm.outer_radius = 0.26
			var rm := StandardMaterial3D.new()
			rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			rm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			rm.albedo_color = Color(color.r, color.g, color.b, 0.9)
			tm.material = rm
			ring.mesh = tm
			fx.add_child(ring)
			var light := OmniLight3D.new()
			light.light_color = color
			light.light_energy = flash
			light.omni_range = 3.5
			fx.add_child(light)
			var tw := fx.create_tween()
			tw.set_parallel(true)
			tw.tween_property(ring, "scale", Vector3.ONE * ring_scale, 0.3).set_ease(Tween.EASE_OUT)
			tw.tween_property(rm, "albedo_color:a", 0.0, 0.3)
			tw.tween_property(light, "light_energy", 0.0, 0.3)
			tw.chain().tween_interval(0.9)
			tw.chain().tween_callback(fx.queue_free)
		queue_free()

## Gravity Ball: a tiny purple black hole. It drifts out, then hangs there pulling light enemies in (weight below
## pull_max_weight) and wearing down everything close to it, tick by tick, until it collapses.
class GravityBall extends Node3D:
	var velocity: Vector3 = Vector3.ZERO
	var max_travel: float = 9.0
	var duration: float = 4.0
	var tick: float = 0.5
	var damage_per_tick: float = 0.25
	var pull_radius: float = 6.0
	var damage_radius: float = 2.5
	var pull_speed: float = 4.0
	var pull_max_weight: float = 3.0
	var ball_size: float = 0.16
	var weights: Object
	var color: Color = Color(0.66, 0.36, 1.0)
	var shooter: Node3D
	var _life: float = 0.0
	var _tick_left: float = 0.0
	var _travelled: float = 0.0
	var _moving: bool = true
	var _closing: bool = false
	var _disc: Node3D
	var _models: GDScript = load("res://scripts/staff_models.gd")

	func build_visual() -> void:
		_tick_left = tick
		var core := MeshInstance3D.new()
		var cs := SphereMesh.new()
		cs.radius = ball_size
		cs.height = ball_size * 2.0
		var cm := StandardMaterial3D.new()
		cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cm.albedo_color = Color(0.01, 0.0, 0.03)
		cs.material = cm
		core.mesh = cs
		add_child(core)
		var helper: Node3D = _models.new()
		_disc = Node3D.new()
		_disc.rotation_degrees = Vector3(18.0, 0.0, 10.0)
		add_child(_disc)
		var flow: ShaderMaterial = helper.call("_flow", Color(1.0, 0.8, 1.0), color, 2.2, 7.0, 1.6, 0.0)
		for r: float in [1.9, 2.9]: # accretion disc: two flat glowing bands
			var pts := PackedVector3Array()
			for i in 41:
				var a := TAU * float(i) / 40.0
				pts.append(Vector3(cos(a), 0.0, sin(a)) * ball_size * r)
			var band := MeshInstance3D.new()
			band.mesh = helper.call("_tube_mesh", pts, 1.0, 8, false, Vector2(ball_size * 0.5, ball_size * 0.05), Vector3(1, 0, 0), true)
			band.material_override = flow
			_disc.add_child(band)
		helper.free()
		var halo := MeshInstance3D.new()
		var hq := QuadMesh.new()
		hq.size = Vector2.ONE * ball_size * 9.0
		var hm := StandardMaterial3D.new()
		hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		hm.albedo_texture = _models.call("dot_texture")
		hm.albedo_color = Color(color.r, color.g, color.b, 0.4)
		hm.render_priority = -1
		hq.material = hm
		halo.mesh = hq
		add_child(halo)
		# Motes falling into the hole from the edge of its pull.
		var motes := CPUParticles3D.new()
		motes.amount = 46
		motes.lifetime = 0.9
		motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
		motes.emission_sphere_radius = minf(pull_radius * 0.45, 2.4)
		motes.gravity = Vector3.ZERO
		motes.radial_accel_min = -9.0
		motes.radial_accel_max = -6.0
		motes.tangential_accel_min = 2.0
		motes.tangential_accel_max = 4.0
		motes.scale_amount_min = 0.4
		var mq := QuadMesh.new()
		mq.size = Vector2.ONE * 0.06
		var mm := hm.duplicate() as StandardMaterial3D
		mm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mm.billboard_keep_scale = true
		mm.albedo_color = color.lightened(0.35)
		mm.render_priority = 0
		mq.material = mm
		motes.mesh = mq
		add_child(motes)
		var light := OmniLight3D.new()
		light.light_color = color
		light.light_energy = 1.8
		light.omni_range = 4.0
		add_child(light)
		scale = Vector3.ONE * 0.05
		create_tween().tween_property(self, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func _physics_process(delta: float) -> void:
		if _closing:
			return
		_life += delta
		if _disc != null:
			_disc.rotate_object_local(Vector3.UP, delta * 5.0)
		if _moving:
			var from := global_position
			var to := from + velocity * delta
			var q := PhysicsRayQueryParameters3D.create(from, to + velocity.normalized() * 0.3)
			if shooter is CollisionObject3D:
				q.exclude = [(shooter as CollisionObject3D).get_rid()]
			if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				_moving = false
			else:
				global_position = to
				_travelled += velocity.length() * delta
				if _travelled >= max_travel:
					_moving = false
		_tick_left -= delta
		var hurt := _tick_left <= 0.0
		if hurt:
			_tick_left += tick
		var el := get_node_or_null("/root/Elements")
		for t: Node in get_tree().get_nodes_in_group("blade_target"):
			if not (t is Node3D) or not t.has_method("take_hit") or t.get("alive") == false:
				continue
			var body := t as Node3D
			var c: Vector3 = body.global_position + Vector3(0.0, 0.9, 0.0)
			if t.has_method("get_hit_center"):
				c = t.call("get_hit_center")
			var dist := c.distance_to(global_position)
			if dist <= pull_radius:
				if _moving and dist < 1.0:
					_moving = false # the ball stops at the first enemy it reaches
				var frozen: bool = el != null and bool(el.call("is_frozen", t))
				var movable: bool = weights == null or bool(weights.call("spell_can_move", t, pull_max_weight, false))
				var flat := Vector3(global_position.x - body.global_position.x, 0.0, global_position.z - body.global_position.z)
				if movable and not frozen and flat.length() > 0.55:
					var motion := flat.normalized() * minf(pull_speed * delta, flat.length() - 0.55)
					if body is PhysicsBody3D:
						(body as PhysicsBody3D).move_and_collide(motion)
					else:
						body.global_position += motion
			if hurt and dist <= damage_radius:
				if el != null and el.has_method("spell_hit"):
					el.call("spell_hit", t, damage_per_tick, "Cosmic", 0)
				else:
					t.call("take_hit", damage_per_tick)
		if _life >= duration:
			_closing = true
			var tw := create_tween()
			tw.tween_property(self, "scale", Vector3.ONE * 1.5, 0.1)
			tw.tween_property(self, "scale", Vector3.ONE * 0.01, 0.22).set_ease(Tween.EASE_IN)
			tw.tween_callback(queue_free)

# ---------------------------------------------------------------- HUD (top-left, under the Car number)

func _ensure_hud() -> bool:
	if _hud != null and is_instance_valid(_hud):
		return true
	if not is_inside_tree():
		return false
	var anchor := get_tree().get_first_node_in_group(HUD_ANCHOR_GROUP) as Control
	if anchor == null:
		return false
	_hud = Control.new()
	_hud.name = "SpellHud"
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.add_child(_hud)
	_hud_slots.clear()
	var s := hud_orb_icon_size
	for i in 3:
		var ring := Panel.new()
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ring.position = Vector2(float(i) * (s + 8.0), 0.0)
		ring.size = Vector2(s, s)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.03, 0.05, 0.09, 0.72)
		sb.border_color = Color(0.5, 0.75, 1.0, 0.8)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(int(s * 0.5))
		ring.add_theme_stylebox_override("panel", sb)
		_hud.add_child(ring)
		var icon := TextureRect.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.position = Vector2(3.0, 3.0)
		icon.size = Vector2(s - 6.0, s - 6.0)
		ring.add_child(icon)
		var count := Label.new()
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if _font != null:
			count.add_theme_font_override("font", _font)
		count.add_theme_font_size_override("font_size", 14)
		count.add_theme_color_override("font_color", Color.WHITE)
		count.add_theme_color_override("font_outline_color", Color.BLACK)
		count.add_theme_constant_override("outline_size", 5)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.position = Vector2(s - 30.0, s - 16.0)
		count.size = Vector2(34.0, 18.0)
		ring.add_child(count)
		_hud_slots.append({"ring": ring, "icon": icon, "count": count, "style": sb})
	# Scroll that rises, lights its four ring symbols and burns.
	_load_box = Control.new()
	_load_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_load_box.position = Vector2(0.0, s + 10.0)
	_load_box.size = hud_scroll_size
	_load_box.visible = false
	_hud.add_child(_load_box)
	_scroll_rect = TextureRect.new()
	_scroll_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_scroll_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_scroll_rect.size = hud_scroll_size
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float burn : hint_range(0.0, 1.0) = 0.0;
uniform float alpha : hint_range(0.0, 1.0) = 1.0;
uniform vec3 ember : source_color = vec3(1.0, 0.5, 0.1);
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y); }
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float n = noise(UV * 9.0) * 0.6 + noise(UV * 23.0) * 0.4;
	float v = mix(n, 1.0 - UV.y, 0.55);
	float b = burn * 1.3 - 0.12;
	float kept = smoothstep(b - 0.02, b, v);
	float on = step(0.001, burn);
	float edge = smoothstep(b + 0.1, b, v) * kept * on;
	float char_band = smoothstep(b + 0.24, b + 0.08, v) * (1.0 - edge) * on;
	c.rgb = mix(c.rgb, vec3(0.06, 0.03, 0.02), char_band * 0.75);
	c.rgb = mix(c.rgb, ember * 1.7, edge);
	c.a *= kept * alpha;
	COLOR = c;
}
"""
	_scroll_mat = ShaderMaterial.new()
	_scroll_mat.shader = sh
	_scroll_rect.material = _scroll_mat
	_load_box.add_child(_scroll_rect)
	_lights.clear()
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	# Ring symbol spots on the scroll art (fractions of the scroll picture): top, bottom, left, right.
	for f: Vector2 in [Vector2(0.5, 0.271), Vector2(0.5, 0.729), Vector2(0.208, 0.5), Vector2(0.792, 0.5)]:
		var spot := Control.new()
		spot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spot.position = hud_scroll_size * f
		var glow := TextureRect.new()
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glow.texture = StaffModels.dot_texture()
		glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glow.material = add_mat
		var gs := hud_scroll_size.x * 0.34
		glow.size = Vector2(gs, gs)
		glow.position = -glow.size * 0.5
		spot.add_child(glow)
		var sym := TextureRect.new()
		sym.name = "Sym"
		sym.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sym.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sym.material = add_mat
		var ss := hud_scroll_size.x * 0.15
		sym.size = Vector2(ss, ss)
		sym.position = -sym.size * 0.5
		spot.add_child(sym)
		spot.set_meta("frac", f)
		_load_box.add_child(spot)
		_lights.append(spot)
	return true

func _begin_load_hud(scroll_id: String) -> void:
	if not _ensure_hud():
		return
	var tex := load_texture(ART_DIR + "scroll_%s.png" % scroll_id)
	_scroll_rect.texture = tex
	_scroll_mat.set_shader_parameter("burn", 0.0)
	_scroll_mat.set_shader_parameter("alpha", 0.0)
	var col: Color = scroll_colors.get(scroll_id, Color.WHITE)
	for spot: Control in _lights:
		spot.modulate = Color(col.r, col.g, col.b, 0.0)
		var sym := spot.get_node("Sym") as TextureRect
		if tex != null:
			var at := AtlasTexture.new()
			at.atlas = tex
			var f: Vector2 = spot.get_meta("frac")
			var px := Vector2(tex.get_width(), tex.get_height())
			var half := px.x * 0.075
			at.region = Rect2(px * f - Vector2(half, half), Vector2(half, half) * 2.0)
			sym.texture = at
	_load_box.visible = true

func _update_hud() -> void:
	if _orbs.is_empty() and _load_t <= 0.0 and (_hud == null or not is_instance_valid(_hud)):
		return
	if not _ensure_hud():
		return
	_hud.visible = _staff_element != "" or not _orbs.is_empty()
	for i in _hud_slots.size():
		var slot: Dictionary = _hud_slots[i]
		var ring := slot["ring"] as Panel
		ring.visible = i < max_orbs
		var sb := slot["style"] as StyleBoxFlat
		if i < _orbs.size():
			var o: Dictionary = _orbs[i]
			var usable := staff_power(_staff_element, str(o["scroll"])) > 0
			var col: Color = scroll_colors.get(str(o["scroll"]), Color.WHITE)
			(slot["icon"] as TextureRect).texture = load_texture(ART_DIR + "symbol_%s.png" % str(o["scroll"]))
			(slot["icon"] as TextureRect).modulate = Color(1, 1, 1, 1.0 if usable else 0.35)
			(slot["count"] as Label).text = str(int(o["shots"]))
			sb.border_color = col.lerp(Color.WHITE, _charge * 0.6) if usable else Color(0.4, 0.42, 0.46, 0.7)
			sb.set_border_width_all(2 + int(_charge * 2.0) if usable else 2)
		else:
			(slot["icon"] as TextureRect).texture = null
			(slot["count"] as Label).text = ""
			sb.border_color = Color(0.35, 0.42, 0.5, 0.55)
			sb.set_border_width_all(2)
	if _load_t <= 0.0 or _load_box == null:
		return
	# 3 s timeline: rise -> top, bottom, left, right light up -> burn.
	var rise := clampf(_load_t / maxf(load_rise_time, 0.01), 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - rise, 3.0)
	_scroll_rect.position = Vector2(0.0, (1.0 - eased) * 44.0)
	var burn := clampf((_load_t - (scroll_load_time - load_burn_time)) / maxf(load_burn_time, 0.01), 0.0, 1.0)
	_scroll_mat.set_shader_parameter("alpha", rise)
	_scroll_mat.set_shader_parameter("burn", burn)
	for i in _lights.size():
		var spot := _lights[i] as Control
		var lit := clampf((_load_t - (load_rise_time + float(i) * load_symbol_interval)) / 0.15, 0.0, 1.0)
		var f: Vector2 = spot.get_meta("frac")
		spot.position = _scroll_rect.position + hud_scroll_size * f
		spot.modulate.a = lit * (1.0 - burn)
		spot.scale = Vector2.ONE * (1.0 + 0.5 * (1.0 - lit) * (1.0 if lit > 0.001 else 0.0))
