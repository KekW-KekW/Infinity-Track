extends RefCounted
## Ascension (Dec 22): per-class star ranks that make a run harder, Slay-the-Spire style.
##   const Ascension := preload("res://scripts/ascension.gd")
## A class earns 1 star (max 25) when it beats the You fight while playing at its highest unlocked level. Before a run the
## player picks any level from 0 to the stars of that class (Character Select > ASCENSION). Level N applies the effect of
## every level 1..N. State is static; stars + the chosen level per class are saved in user://ascension.cfg.
## RunManager.start_new_run() calls begin_run(), _end_run() calls end_run(); other scripts only ask active(n) or the helpers.

const SAVE_PATH := "user://ascension.cfg"
const MAX_LEVEL := 25

## Player-facing text of each level (index 0 = level 1). No multipliers in the text on purpose.
const LEVELS: Array[String] = [
	"Regular enemies have more health.",
	"Minibosses have more health.",
	"Bosses have more health.",
	"The shop is more expensive.",
	"Only one treasure room per route.",
	"Regular enemies attack faster.",
	"Minibosses attack faster.",
	"Bosses attack faster.",
	"You begin the run wounded (half health).",
	"Fewer stims drop from enemies.",
	"Less gold: you start with 50 fewer credits.",
	"One less stim slot.",
	"Two fewer stim slots.",
	"Healing is gradual over time, not instant.",
	"Commons are more common and Rares are rarer.",
	"Epics are rarer.",
	"No Legendary items.",
	"Guns hold half the magazine.",
	"No grenades.",
	"No Poison weapons.",
	"No Bleed weapons.",
	"No Chilled weapons.",
	"Fewer max totems.",
	"Bosses drop fewer totems.",
	"Back-to-back boss fights. Every boss room is two fights, and the final fight is fought twice.",
]

# ---------------------------------------------------------------- tunables (the numbers behind the text above)
static var regular_hp_mult: float = 1.5 ## level 1
static var miniboss_hp_mult: float = 1.5 ## level 2
static var boss_hp_mult: float = 1.5 ## level 3
static var shop_price_mult: float = 1.5 ## level 4
static var max_treasures_per_route: int = 1 ## level 5
static var regular_speed_mult: float = 1.5 ## level 6 (animation speed + attack cooldown / wind-up times)
static var miniboss_speed_mult: float = 1.5 ## level 7
static var boss_speed_mult: float = 1.5 ## level 8
static var start_hp_fraction: float = 0.5 ## level 9
static var stim_drop_chance_mult: float = 0.5 ## level 10 (stim drop chance per kill x this)
static var start_credits_penalty: int = 50 ## level 11
static var stim_slots_lost_a: int = 1 ## level 12
static var stim_slots_lost_b: int = 2 ## level 13 (replaces level 12's loss, total)
static var stim_heal_rate_per_second: float = 10.0 ## level 14
static var stim_heal_max_seconds: float = 8.0 ## level 14
static var common_weight_mult: float = 1.10 ## level 15
static var rare_weight_mult: float = 0.90 ## level 15
static var epic_weight_mult: float = 0.90 ## level 16
static var legend_weight_mult: float = 0.0 ## level 17
static var magazine_mult: float = 0.5 ## level 18
static var max_totems: int = 5 ## level 23
static var boss_totem_drop_chance: float = 0.5 ## level 24
## Level 19: every explosive / grenade drop is removed from the pools.
const GRENADE_IDS: Array[String] = ["frag_grenade", "pipe_bomb", "dynamite", "flashbang", "smoke_grenade", "incendiary_grenade", "molotov"]

# ---------------------------------------------------------------- state
## Level of the run in progress (0 outside a run / on a plain run).
static var run_level: int = 0
## Set by RunManager once the You fight is won and the player chose ENDLESS MODE.
static var endless: bool = false
static var _stars: Dictionary = {}
static var _selected: Dictionary = {}
static var _loaded: bool = false
static var _orig_costs: Dictionary = {}
static var _orig_mags: Dictionary = {}

static func active(n: int) -> bool:
	return run_level >= n

static func level_text(n: int) -> String:
	return LEVELS[clampi(n, 1, MAX_LEVEL) - 1]

# ---------------------------------------------------------------- save data
## Dec 26: stars + chosen levels are kept PER SAVE PROFILE (sections stars_<slot> / selected_<slot>) so deleting a profile erases them.
## An old file with plain "stars" / "selected" sections counts as Save 1 until it is next written.
const DATA_CHIPS_PATH := "res://scripts/data_chips.gd" # loaded at runtime: data_chips.gd preloads this file (circular otherwise)
static var _slot: int = 1

## Called by DataChips when the active save slot is loaded / switched.
static func set_slot(slot: int) -> void:
	_slot = slot
	_stars.clear()
	_selected.clear()
	_loaded = false

static func _load() -> void:
	if _loaded:
		return
	var dc: Variant = load(DATA_CHIPS_PATH)
	if dc != null:
		dc.init_profiles() # makes DataChips call set_slot() with the real active slot
	_loaded = true
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return
	_migrate_legacy(cf) # in memory only; the file is rewritten on the next save
	var s_sec := "stars_%d" % _slot
	var l_sec := "selected_%d" % _slot
	if cf.has_section(s_sec):
		for k in cf.get_section_keys(s_sec):
			_stars[k] = clampi(int(cf.get_value(s_sec, k, 0)), 0, MAX_LEVEL)
	if cf.has_section(l_sec):
		for k in cf.get_section_keys(l_sec):
			_selected[k] = int(cf.get_value(l_sec, k, 0))

static func _save() -> void:
	var cf := ConfigFile.new()
	cf.load(SAVE_PATH)
	_migrate_legacy(cf)
	for sec in ["stars_%d" % _slot, "selected_%d" % _slot]:
		if cf.has_section(sec):
			cf.erase_section(sec)
	for k in _stars.keys():
		cf.set_value("stars_%d" % _slot, str(k), int(_stars[k]))
	for k in _selected.keys():
		cf.set_value("selected_%d" % _slot, str(k), int(_selected[k]))
	cf.save(SAVE_PATH)

## The old shared "stars" / "selected" sections belonged to Save 1: move them over, then drop them.
static func _migrate_legacy(cf: ConfigFile) -> void:
	for pair in [["stars", "stars_1"], ["selected", "selected_1"]]:
		if not cf.has_section(pair[0]):
			continue
		if not cf.has_section(pair[1]):
			for k in cf.get_section_keys(pair[0]):
				cf.set_value(pair[1], k, cf.get_value(pair[0], k))
		cf.erase_section(pair[0])

## Erases one save slot's Ascension stars + chosen levels from disk (and from memory if it is the loaded slot).
static func delete_slot(slot: int) -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) == OK:
		_migrate_legacy(cf)
		for sec in ["stars_%d" % slot, "selected_%d" % slot]:
			if cf.has_section(sec):
				cf.erase_section(sec)
		cf.save(SAVE_PATH)
	if slot == _slot:
		_stars.clear()
		_selected.clear()
		_loaded = true

static func stars_of(class_id: String) -> int:
	_load()
	return int(_stars.get(class_id, 0))

## Level the class will start its next run at (never above its stars).
static func selected_of(class_id: String) -> int:
	_load()
	return clampi(int(_selected.get(class_id, stars_of(class_id))), 0, stars_of(class_id))

static func set_selected(class_id: String, level: int) -> void:
	_load()
	_selected[class_id] = clampi(level, 0, stars_of(class_id))
	_save()

## Cheat: the class gets exactly `n` stars and starts at that level.
static func set_stars(class_id: String, n: int) -> void:
	_load()
	_stars[class_id] = clampi(n, 0, MAX_LEVEL)
	_selected[class_id] = clampi(n, 0, MAX_LEVEL)
	_save()

## The You fight was won with `class_id`: +1 star when the run was at the class's highest unlocked level (like Slay the Spire).
## Returns true if a star was gained.
static func award_win(class_id: String) -> bool:
	_load()
	var s := stars_of(class_id)
	if run_level < s or s >= MAX_LEVEL:
		return false
	_stars[class_id] = s + 1
	_selected[class_id] = s + 1
	_save()
	return true

# ---------------------------------------------------------------- run lifecycle
static func begin_run(class_id: String) -> void:
	end_run() # restores anything a previous run changed
	run_level = selected_of(class_id)
	endless = false
	if run_level <= 0:
		return
	_apply_prices()
	_apply_magazines()

static func end_run() -> void:
	_restore_prices()
	_restore_magazines()
	run_level = 0
	endless = false

static func _tree_root() -> Node:
	var loop := Engine.get_main_loop()
	return (loop as SceneTree).root if loop is SceneTree else null

static func _apply_prices() -> void:
	if not active(4):
		return
	var root := _tree_root()
	var sm := root.get_node_or_null("ShopManager") if root != null else null
	if sm == null:
		return
	for p in sm.get_script().get_script_property_list():
		var n := str(p["name"])
		if int(p["type"]) == TYPE_INT and n.contains("cost") and (int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0:
			if not _orig_costs.has(n):
				_orig_costs[n] = int(sm.get(n))
			sm.set(n, int(round(float(_orig_costs[n]) * shop_price_mult)))
	var StimPacks := load("res://scripts/stim_packs.gd")
	if not _orig_costs.has("stim_shop_cost"):
		_orig_costs["stim_shop_cost"] = int(StimPacks.get("stim_shop_cost"))
	StimPacks.set("stim_shop_cost", int(round(float(_orig_costs["stim_shop_cost"]) * shop_price_mult)))

static func _restore_prices() -> void:
	if _orig_costs.is_empty():
		return
	var root := _tree_root()
	var sm := root.get_node_or_null("ShopManager") if root != null else null
	for n in _orig_costs.keys():
		if str(n) == "stim_shop_cost":
			load("res://scripts/stim_packs.gd").set("stim_shop_cost", int(_orig_costs[n]))
		elif sm != null:
			sm.set(str(n), int(_orig_costs[n]))
	_orig_costs.clear()

static func _apply_magazines() -> void:
	if not active(18):
		return
	var WeaponDrops := load("res://scripts/weapon_drops.gd")
	var mags: Dictionary = WeaponDrops.get("gun_magazines")
	for k in mags.keys():
		var v: Vector2i = mags[k]
		_orig_mags[k] = v
		mags[k] = Vector2i(maxi(int(round(v.x * magazine_mult)), 1), v.y)

static func _restore_magazines() -> void:
	if _orig_mags.is_empty():
		return
	var mags: Dictionary = load("res://scripts/weapon_drops.gd").get("gun_magazines")
	for k in _orig_mags.keys():
		mags[k] = _orig_mags[k]
	_orig_mags.clear()

# ---------------------------------------------------------------- helpers the game asks
## Level 12 / 13: how many stim slots are taken away.
static func stim_slots_lost() -> int:
	if active(13):
		return stim_slots_lost_b
	if active(12):
		return stim_slots_lost_a
	return 0

## Level 10: multiplier on the chance an enemy drops a stim.
static func stim_drop_mult() -> float:
	return stim_drop_chance_mult if active(10) else 1.0

## Levels 15-17: shifts Common..Legendary roll weights (works on weights or probabilities).
static func adjust_rarity_weights(w: Array) -> Array:
	if not active(15) or w.size() < 5:
		return w
	var out := w.duplicate()
	out[0] = float(w[0]) * common_weight_mult
	out[2] = float(w[2]) * rare_weight_mult
	if active(16):
		out[3] = float(w[3]) * epic_weight_mult
	if active(17):
		out[4] = float(w[4]) * legend_weight_mult
	return out

## Levels 20-22: element / status tokens that may not roll.
static func banned_tokens() -> Array:
	var out: Array = []
	if active(20):
		out.append("Poison")
	if active(21):
		out.append("Bleed")
	if active(22):
		out.append("Frozen")
	return out

## Level 5: treasure rooms allowed on one route.
static func treasure_cap(normal_cap: int) -> int:
	return mini(normal_cap, max_treasures_per_route) if active(5) else normal_cap

## Totem slots the player may hold (level 23).
static func totem_cap(normal_cap: int) -> int:
	return mini(normal_cap, max_totems) if active(23) else normal_cap

# ---------------------------------------------------------------- UI helpers (Character Select, cheats)
const UI_CYAN := Color(0.18, 0.92, 1.0)
const UI_GOLD := Color(1.0, 0.82, 0.25)

## Styled hover tip: first line of `text` is the title, the rest is the body.
static func make_tip(text: String) -> Control:
	var parts := text.split("\n", true, 1)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.05, 0.09, 0.97)
	sb.border_color = UI_CYAN
	sb.set_border_width_all(1)
	sb.border_width_left = 4
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.shadow_color = Color(UI_CYAN.r, UI_CYAN.g, UI_CYAN.b, 0.25)
	sb.shadow_size = 8
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var t := Label.new()
	t.text = parts[0]
	t.add_theme_font_size_override("font_size", 15)
	t.add_theme_color_override("font_color", UI_GOLD)
	box.add_child(t)
	if parts.size() > 1:
		var b := Label.new()
		b.text = parts[1]
		b.custom_minimum_size = Vector2(300, 0)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", 14)
		b.add_theme_color_override("font_color", Color(0.88, 0.97, 1.0))
		box.add_child(b)
	return panel
