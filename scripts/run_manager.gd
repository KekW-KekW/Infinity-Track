extends Node
## Per-run train car randomization (autoload "RunManager").
##
## Every time level_plane_1 (the tutorial car after Character Select) is entered, a fresh car sequence is
## generated with a new RNG seed. Each car the Space Nomad enters then has its `next_level_scene` export
## overridden here, so car scripts/scenes need no edits. Order: repeating CAR, CAR, CAR, BOSS, SHOP cycles (see the
## Car Cycle exports; use_car_car_car_boss_shop_pattern = false brings back the older interval layout). When the sequence is exhausted the last car's
## next is generated on demand: the run loops (all cars reshuffled each loop) until death at death_age or 0 HP. Entering the hub (death,
## Main Menu, finished run) clears the run, so the next PLAY re-randomizes.
## Run state (HP, OVER CHARGE, chips, inventory, notes) lives outside scenes, so it carries over untouched.

const CheatState := preload("res://scripts/cheats.gd")
const RitualBlessing := preload("res://scripts/ritual_blessing.gd") # Ritual Room (ritual_car_1)
const PlayerHealth := preload("res://scripts/player_health.gd")
const CharacterRoster := preload("res://scripts/character_roster.gd")
const ItemRarity := preload("res://scripts/item_rarity.gd")
const HUB_SCENE := "res://scenes/hub.tscn"
const DoorCutscene := preload("res://scripts/door_cutscene.gd")
const ItemPickup := preload("res://scripts/item_pickup.gd")
const RUN_START_SCENE := "res://scenes/level_plane_1.tscn"
const RouteMap := preload("res://scripts/route_map.gd")
const PlayerOvercharge := preload("res://scripts/player_overcharge.gd")
const DataChips := preload("res://scripts/data_chips.gd")
const Ascension := preload("res://scripts/ascension.gd")
const StimPacks := preload("res://scripts/stim_packs.gd")

## Pool of car scenes the generator draws from. Add any registered car scene here.
@export var car_pool: Array[String] = [
	"res://scenes/jungle_car_1.tscn",
	"res://scenes/ocean_car_1.tscn",
	"res://scenes/reactor_car_1.tscn",
	"res://scenes/mirror_car_1.tscn",
	"res://scenes/treasure_car_1.tscn",
	"res://scenes/casino_car_1.tscn",
	"res://scenes/island_car_1.tscn",
	"res://scenes/ikea_car_1.tscn",
	"res://scenes/asylum_car_1.tscn",
	"res://scenes/asylum_return_car_1.tscn",
	"res://scenes/mario_car_1.tscn",
	"res://scenes/kart_car_1.tscn",
	"res://scenes/horse_car_1.tscn",
	"res://scenes/frost_car_1.tscn",
	"res://scenes/conductor_car_1.tscn",
	"res://scenes/knight_car_1.tscn",
	"res://scenes/lost_city_car_1.tscn",
	"res://scenes/fishing_car_1.tscn",
	"res://scenes/kaiju_car_1.tscn",
	"res://scenes/wildgrass_car_1.tscn",
	"res://scenes/ritual_car_1.tscn",
	"res://scenes/woods_car_1.tscn",
	"res://scenes/you_boss_car_1.tscn",
	"res://scenes/hivemind_car_1.tscn",
	"res://scenes/cat_car_1.tscn",
	"res://scenes/blocky_car_1.tscn",
	"res://scenes/broken_car_1.tscn",
	"res://scenes/lava_car_1.tscn",
	"res://scenes/cryo_car_1.tscn",
	"res://scenes/gravity_car_1.tscn",
	"res://scenes/backrooms_car_1.tscn",
	"res://scenes/doom_car_1.tscn",
	"res://scenes/red_light_car_1.tscn",
	"res://scenes/western_car_1.tscn",
]
## Never put the same car twice in a row (when the pool allows it).
@export var avoid_immediate_repeat: bool = true
## Within one loop each car appears once (only the shop repeats). True = once every car has been explored, reshuffle them all
## into a new order and loop again until the player dies. False = see shop_only_after_pool_exhausted.
@export var loop_after_all_cars: bool = true
## Only when loop_after_all_cars is false: true = only shop cars keep coming; false = the run ends at the hub.
@export var shop_only_after_pool_exhausted: bool = false

## --- Age (shown on the HUD above the Data Chips counter; +years_per_car on every car entered, death at death_age) ---
## Starting age. -1 = use the selected character's profile age (20 for Space Nomad).
@export var starting_age: int = -1
@export var years_per_car: int = 1
@export var death_age: int = 60
## Fired whenever a full loop of every car has been explored (hook for a future win condition: cycles_completed).
signal loop_completed(cycles_completed: int)
signal age_changed(age: int)
## Future win condition hook: emit/handle here. Winning is currently impossible.
signal run_won
## Number of cars in a run after the tutorial (the tutorial car itself is not counted).
@export var run_length: int = 5
## Boss car (Surge boss).
@export var boss_car_scene: String = "res://scenes/reactor_car_1.tscn"
## Further boss cars (Lord of Snow, Conductor, Knight, Lost City). Boss slots draw from boss_car_scene + these, each at most once per loop.
@export var extra_boss_scenes: Array[String] = ["res://scenes/frost_car_1.tscn", "res://scenes/conductor_car_1.tscn", "res://scenes/knight_car_1.tscn", "res://scenes/lost_city_car_1.tscn", "res://scenes/fishing_car_1.tscn", "res://scenes/kaiju_car_1.tscn", "res://scenes/you_boss_car_1.tscn"]
## A boss car appears on every Nth car (3 = 3rd, 6th, ...). 0 = boss is just a normal pool car.
## Only used when use_car_car_car_boss_shop_pattern (Car Cycle) is off.
@export var boss_car_interval: int = 3
## If true the boss lands at a random slot inside each interval window instead of exactly on the Nth car.
@export var randomize_boss_placement: bool = false
## Print the generated sequence to the output log.
@export var debug_log: bool = true
## True = every car EXIT leads to the route map (scripts/route_map.gd), where the player picks the next node (Enemy / Elite /
## Mystery / Treasure / Shop / Boss) and the chosen car loads. False = the fixed car/car/car/boss/shop order below.
@export var use_route_map: bool = true

@export_group("Car Cycle")
## True = after the tutorial car, runs repeat CAR, CAR, CAR, BOSS, SHOP: regular_cars_before_boss random regular cars
## (car_pool minus the boss cars), one random Boss Car, then the Station Shop (ShopManager.shop_car_scene).
## False = the older layout: a boss every boss_car_interval-th car and the shop every ShopManager.shop_car_interval-th car.
@export var use_car_car_car_boss_shop_pattern: bool = true
## Regular cars at the start of every cycle, before its boss.
@export var regular_cars_before_boss: int = 3
## True = the Station Shop car comes right after every boss. False = each cycle is just the cars and the boss.
@export var shop_after_boss: bool = true
## Never the same regular car twice in a row, and never the same boss two cycles running (when the pool allows it).
@export var avoid_repeat_cars: bool = true
## The Undead Asylum is two cars. asylum_first_visit_scene is the normal arena (a regular car, must be in car_pool).
## asylum_return_boss_scene is the return visit (empty hall, floor collapse, Undead Demon): a boss, offered in boss slots only
## once the first visit has come up this run. It must be in car_pool too (that also lists it in the TP ROOM cheat), but it is
## never drawn as a regular car. After the first visit the normal arena leaves the regular cars for the rest of the run.
## "" = no return visit: the normal arena stays a regular car all run.
@export var asylum_first_visit_scene: String = "res://scenes/asylum_car_1.tscn"
@export var asylum_return_boss_scene: String = "res://scenes/asylum_return_car_1.tscn"
@export_group("")

@export_group("Rarity Item Max-Age Bonus")
## Rare / Epic / Legendary items carry a max-age bonus of their own (rolled once per item, shown on its tooltip as
## RARITY MAX AGE). It only counts while the item is worn / wielded: unequip, swap, drop or scrap it and the bonus is gone.
## Picking an item up adds nothing by itself. False = no item gives this bonus (the Legendary necklace's own MAX AGE still does).
@export var rarity_item_max_age_enabled: bool = true
## Years per item, a random whole number min..max (x = min, y = max; make them equal for a fixed bonus).
@export var rare_item_max_age_bonus: Vector2i = Vector2i(1, 5)
@export var epic_item_max_age_bonus: Vector2i = Vector2i(6, 10)
@export var legendary_item_max_age_bonus: Vector2i = Vector2i(20, 100)
## True = only items in the armor slots and the equipped weapon count. False = items carried in the [I] grid count too.
@export var apply_max_age_only_when_equipped: bool = true
@export_group("Boss Car Progression")
## Dec 22: added to the HP multiplier of every boss and miniboss for each Boss Car cleared (Conductor slain) this run (0.3 = +30% each; was 0.2 until Dec 23).
## Regular enemies stay at normal stats. Incoming damage scales by the same factor while a boss / miniboss is alive.
@export var boss_enemy_scale_step: float = 0.3
## Dec 22: per boss or miniboss defeated this run: added to each of the Rare / Epic / Legendary drop probabilities (0.03 = 3 points).
@export var boss_luck_high_tier_bonus: float = 0.03
## Per boss or miniboss defeated this run: taken from each of the Common / Uncommon drop probabilities (never below 0).
@export var boss_luck_low_tier_penalty: float = 0.03
@export_group("")

## Base HP multiplier for every enemy, miniboss and boss (1.5 = +50% max HP; 1.0 = each car's own HP numbers). Applied once per
## enemy as it spawns (_scale_enemy below), on top of the Boss Car Progression scaling above.
@export var enemy_hp_multiplier: float = 1.5
## Scripts that have `hp` + take_hit() but are not enemies (tutorial targets, deflectable spores, test dummies): never multiplied.
@export var enemy_hp_multiplier_skip_scripts: PackedStringArray = PackedStringArray(["tutorial_target.gd", "jungle_spore.gd", "relic_test_dummy.gd", "weapon_range_dummy.gd"])
## An `hp` at or above this is an unlimited test pool (Testing Room): enemy_hp_multiplier leaves it alone.
const UNLIMITED_HP_POOL := 1.0e8

## Special (non-boss) enemies that also get the 25% bonus weapon roll on death; every *_boss.gd gets it too. (The Treasure
## Car Mimic is left out: beating it pays out as a chest, which already rolls the bonus.)
@export var bonus_weapon_enemy_scripts: PackedStringArray = PackedStringArray(["forest_monster.gd"])
const BOSS_CAR_BOSS_SCRIPTS: PackedStringArray = ["reactor_boss.gd", "frost_boss.gd", "conductor_boss.gd", "knight_boss.gd", "kaiju_boss.gd", "you_boss.gd"]
## Every boss fight that drops a reward item (the Boss Cars plus the Island car's Pirate Captain).
const REWARD_BOSS_SCRIPTS: PackedStringArray = ["reactor_boss.gd", "frost_boss.gd", "conductor_boss.gd", "knight_boss.gd", "pirate_boss.gd", "mutant_boss.gd", "techno_angler_boss.gd", "kaiju_boss.gd", "you_boss.gd"]

## Shown when a boss dies. Bosses = the *_boss.gd scripts: the characters with their own large named health bar.
const BOSS_SLAIN_TEXT := "CONDUCTOR SLAIN"

var boss_cars_cleared: int = 0
## Bosses (*_boss.gd) + minibosses (post_boss_miniboss_scripts) defeated this run; drives the drop luck above.
var bosses_defeated: int = 0

@export_group("Post-Boss Specialization")
## Dec 21: every Boss / Miniboss you beat offers a 4-way choice; the pick boosts damage of every weapon in that category.
@export var post_boss_choice_enabled: bool = true
## Damage bonus per pick (0.15 = +15%). Picks stack additively (3 picks of one category = +45%) and reset on a new run.
@export var post_boss_damage_bonus: float = 0.15
## Minibosses (script file names) that also offer the choice; every *_boss.gd boss does already.
@export var post_boss_miniboss_scripts: PackedStringArray = PackedStringArray(["forest_monster.gd"])
## Seconds after the kill before the popup opens (lets the death + reward drops play first).
@export var post_boss_popup_delay: float = 1.6
## Pause the game while the choice is open.
@export var post_boss_popup_pauses: bool = true
@export var post_boss_popup_font_size: int = 26
## Category ids -> button titles / what each one covers (weapon_archetype_combat.gd category_of decides membership).
const SPEC_CATEGORIES: Array[String] = ["light", "heavy", "ranged", "automatic"]
const SPEC_TITLES := {"light": "LIGHT WEAPONS", "heavy": "HEAVY WEAPONS", "ranged": "RANGED WEAPONS", "automatic": "AUTOMATIC WEAPONS"}
const SPEC_INFO := {
	"light": "Tier 1 & 2 melee, Laser Light Blade",
	"heavy": "Tier 3 & 4 melee, Chainsaw",
	"ranged": "Bow, thrown, Whip, Staves & Scrolls",
	"automatic": "Pistol, Machine Gun, Shotgun, Launcher, Sniper",
}
## Picks this run per category (reset by _reset_progression).
var spec_stacks: Dictionary = {"light": 0, "heavy": 0, "ranged": 0, "automatic": 0}
var _spec_pending: int = 0
var _spec_layer: CanvasLayer
var _spec_prev_mouse: int = Input.MOUSE_MODE_VISIBLE
var _base_blade_cost: float = -1.0

## Damage multiplier of the post-boss picks for a category (1.0 when none).
func spec_damage_multiplier(category: String) -> float:
	return 1.0 + post_boss_damage_bonus * float(int(spec_stacks.get(category, 0)))
var enemy_stat_multiplier: float = 1.0
var _notice_layer: CanvasLayer

var sequence: Array[String] = []
var run_active: bool = false
var _pos: int = -1
var _cycle_start: int = 0
## Car Cycle mode: sequence index where the current round of bosses began (each boss once per round, then reshuffled).
var _boss_cycle_start: int = 0
var _last_scene_id: int = 0
var cycles_completed: int = 0
var age: int = 0
## True when this run ended by reaching the max age (health_hud.gd shows it on the death screen).
var died_of_old_age: bool = false
var cars_entered: int = 0  # cars entered this run (shown on the room banner)
## Set by asylum_car_1 (the normal arena) once it has been cleared and left this run: from then on the Asylum comes back only
## as its return-visit boss car (asylum_return_boss_scene). Cleared with the rest of the run state.
var asylum_completed: bool = false
var _age_layer: CanvasLayer
var _age_label: Label
var _rng := RandomNumberGenerator.new()
## Seed typed on the Character Select screen (blank = random). Consumed by the next start_new_run().
var pending_seed_text: String = ""
## Active run seed (shown in the HUD). Same seed = identical run.
var run_seed_text: String = ""
var run_seed: int = 0

## Numeric text uses its value (123 -> 123); other text is hashed. Blank gives a random 6-digit seed.
func _resolve_seed(text: String) -> void:
	text = text.strip_edges()
	if text.is_empty():
		var r := RandomNumberGenerator.new()
		r.randomize()
		text = str(r.randi_range(10000000, 99999999))
	run_seed_text = text
	run_seed = int(text) if text.is_valid_int() else hash(text)

func _ready() -> void:
	get_tree().root.child_entered_tree.connect(_on_root_child_entered)
	get_tree().node_added.connect(_on_node_added)

func _on_root_child_entered(node: Node) -> void:
	if node == self or node is Window:
		return
	_process_scene_change.call_deferred()

func _process_scene_change() -> void:
	await get_tree().process_frame
	var scene := get_tree().current_scene
	if scene == null:
		return
	if scene.get_instance_id() == _last_scene_id:
		return # Same scene already handled (several nodes entered the root this frame): never count a room twice.
	_last_scene_id = scene.get_instance_id()
	var path := scene.scene_file_path
	if path != HUB_SCENE and path != RouteMap.SCENE:
		_snapshot_previous_car_build()
	var teleported := skip_cutscenes # the car read it in its _ready; consume it now
	skip_cutscenes = false
	if path == HUB_SCENE:
		_end_run()
	elif path == RUN_START_SCENE:
		start_new_run()
		_apply_next(scene, 0) # no door cutscene here: they start once the tutorial car is left
	elif not run_active and (path in car_pool or path == boss_car_scene or path in extra_boss_scenes):
		# A car launched on its own (no run yet): start a run so its exit leads to a random car instead of an empty scene.
		start_new_run()
		_apply_next(scene, 0)
	elif path == RouteMap.SCENE:
		pass # the route map is not a car of the run: no position change, no age
	elif run_active:
		_pos += 1
		if _pos >= sequence.size() or sequence[_pos] != path:
			var found := sequence.find(path, maxi(_pos - 1, 0))
			if found < 0:
				return # Not part of this run (e.g. a debug scene): leave its routing alone.
			_pos = found
		_apply_next(scene, _pos + 1, teleported and not _reloading) # TP cheat rooms exit along the old order, not to the route map
		if _reloading:
			_reloading = false # TP Room "reload current room": same car again, so no extra year.
		else:
			add_age(years_per_car)
			cars_entered += 1
			RitualBlessing.note_car_entered(path) # a Wildgrass Car visit opens the Ritual Room (route_map.gd)
		if not teleported:
			_play_door_cutscene(_pos == 0) # first car of the run = just left the tutorial

## The player's build as the car before this one was cleared: taken the moment a car is entered, when the inventory still is
## what the last car ended with. The You Boss Car (you_boss_car_1) arms its boss from it. Launched directly (no car before),
## it holds the current build, or nothing yet, and the boss then reads the live inventory.
var previous_car_build: Dictionary = {}
func _snapshot_previous_car_build() -> void:
	var st: Variant = Engine.get_meta(ItemRarity.INVENTORY_META_KEY) if Engine.has_meta(ItemRarity.INVENTORY_META_KEY) else {}
	var inv: Dictionary = st if st is Dictionary else {}
	previous_car_build = {
		"equipped_weapon": (inv.get("equipped_weapon", {}) as Dictionary).duplicate(true) if inv.get("equipped_weapon", {}) is Dictionary else {},
		"offhand": (inv.get("offhand", {}) as Dictionary).duplicate(true) if inv.get("offhand", {}) is Dictionary else {},
		"character": CharacterRoster.get_selected_character().duplicate(true),
	}

## Door-into-the-light transition shown on entering a car (scripts/door_cutscene.gd). Off by default (KekW, 2026-12-13).
## True = bring the door cutscene back after each car loads.
@export var play_door_cutscene: bool = false
func _play_door_cutscene(from_tutorial: bool = false) -> void:
	if not play_door_cutscene:
		return # turned off: the 3D loading viewer (SkyrimLoadingViewer) leads straight into the car
	if DisplayServer.get_name() == "headless":
		return
	var cutscene := DoorCutscene.new()
	cutscene.from_tutorial = from_tutorial
	get_tree().root.add_child(cutscene)

## Ascension 25 (back-to-back boss fights): every boss room leads straight into a second boss fight; the You fight is fought twice.
var _b2b_second_path: String = ""
var _b2b_in_second: bool = false
var _won_this_run: bool = false

func _is_boss_car_path(p: String) -> bool:
	return p != "" and (p == boss_car_scene or extra_boss_scenes.has(p) or p == asylum_return_boss_scene)

func _b2b_hook(scene: Node) -> bool:
	var sp := scene.scene_file_path
	if not _is_boss_car_path(sp) or (RouteMap.mini_boss_scene != "" and sp == RouteMap.mini_boss_scene): # Dec 24: a boss car met as a mini boss stays one fight
		_b2b_in_second = false
		_b2b_second_path = ""
		return false
	if _b2b_second_path != "" and sp == _b2b_second_path: # this is the queued second fight
		_b2b_second_path = ""
		_b2b_in_second = true
		return false
	_b2b_in_second = false
	var second := sp # the You fight repeats itself
	if not sp.contains("you_boss_car"):
		var opts: Array[String] = []
		for b in [boss_car_scene] + extra_boss_scenes + [asylum_return_boss_scene]:
			var bs := str(b)
			if bs != "" and bs != sp and not bs.contains("you_boss_car") and ResourceLoader.exists(bs) and not opts.has(bs):
				opts.append(bs)
		if not opts.is_empty():
			second = opts[randi() % opts.size()]
	_b2b_second_path = second
	sequence.insert(clampi(_pos + 1, 0, sequence.size()), second)
	if "next_level_scene" in scene:
		scene.set("next_level_scene", second)
	return true

func _apply_next(scene: Node, idx: int, skip_map: bool = false) -> void:
	if run_active and Ascension.active(25) and _b2b_hook(scene):
		return
	if use_route_map and run_active and not skip_map:
		if "next_level_scene" in scene:
			scene.set("next_level_scene", RouteMap.SCENE)
		return
	# The run never ends on its own: when the queue runs out, generate more cars (death is the only way out).
	while idx >= sequence.size():
		var more := generate_sequence(sequence.size())
		if more.is_empty():
			break
		sequence.append_array(more)
	var nxt := sequence[idx] if idx < sequence.size() else ""
	if "next_level_scene" in scene:
		scene.set("next_level_scene", nxt)

## TP Room cheat: jumps straight into `path` ("" = reload the current car: new mobs, drops and mimic roll) (a car scene). The car is slotted in as the next car of the run, so the
## normal scene-change handling treats it like any entered car and the rest of the sequence continues after it.
var _reloading: bool = false
## True while a TP cheat scene change is in flight: no cutscenes play for it.
var skip_cutscenes: bool = false
func teleport_to_car(path: String) -> bool:
	if not run_active or (path != "" and not ResourceLoader.exists(path)):
		return false
	var cur := get_tree().current_scene
	if path == "" and cur != null:
		path = cur.scene_file_path # reload the current room (fresh mobs, drops, mimic roll)
		if path == RUN_START_SCENE or path == HUB_SCENE or _pos < 0 or _pos >= sequence.size() or sequence[_pos] != path:
			return false
		_pos -= 1 # the scene-change handler adds it back, so the run position stays put
		_reloading = true
	else:
		sequence.insert(clampi(_pos + 1, 0, sequence.size()), path)
	var pm := get_node_or_null("/root/PauseMenu")
	if pm != null and pm.has_method("_resume"):
		pm.call("_resume") # closes the pause menu and unpauses the tree
	get_tree().paused = false
	skip_cutscenes = true
	get_tree().change_scene_to_file(path)
	return true

## Route map (scripts/route_map.gd): the player picked a node, `path` is the car it loads. It is slotted in as the next car of
## the run (like the TP Room cheat, but with the normal door cutscene) and that car's EXIT leads back to the map.
func enter_route_car(path: String) -> bool:
	if not run_active or not ResourceLoader.exists(path):
		return false
	sequence.insert(clampi(_pos + 1, 0, sequence.size()), path)
	get_tree().paused = false
	get_tree().change_scene_to_file(path)
	return true

func _end_run() -> void:
	run_active = false
	Ascension.end_run()
	_won_this_run = false
	_b2b_second_path = ""
	_b2b_in_second = false
	RouteMap.reset()
	_reset_progression()
	sequence.clear()
	_pos = -1
	_cycle_start = 0
	_boss_cycle_start = 0
	cycles_completed = 0
	asylum_completed = false
	if _age_layer != null:
		_age_layer.visible = false

## Adds years to the run's age (call from anywhere, e.g. legendary items). Reaching death_age kills the player
## through the normal YOU DIED flow.
func add_age(years: int) -> void:
	if not run_active or PlayerHealth.is_dead:
		return
	age += years
	age_changed.emit(age)
	_refresh_age_label()
	if ItemRarity.total("no_old_age") <= 0.0 and age >= max_age():
		died_of_old_age = true
		PlayerHealth._health = 0.0
		PlayerHealth.is_dead = true

func _start_age() -> void:
	var a := starting_age
	if a < 0:
		var prof := CharacterRoster.get_selected_character()
		a = int(prof.get("age", 20))
	age = a
	died_of_old_age = false
	age_changed.emit(age)

func _ensure_age_label() -> void:
	if _age_layer != null:
		return
	_age_layer = CanvasLayer.new()
	_age_layer.layer = 19
	add_child(_age_layer)
	_age_label = Label.new()
	_age_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_age_label.offset_left = -330.0
	_age_label.offset_right = -28.0
	_age_label.offset_top = 10.0
	_age_label.offset_bottom = 62.0
	_age_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_age_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_age_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists("res://fonts/frosty_ui.tres"):
		_age_label.add_theme_font_override("font", load("res://fonts/frosty_ui.tres"))
	_age_label.add_theme_font_size_override("font_size", 38)
	_age_label.add_theme_color_override("font_color", Color.WHITE)
	_age_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_age_label.add_theme_constant_override("outline_size", 8)
	_age_layer.add_child(_age_label)

func _refresh_age_label() -> void:
	_ensure_age_label()
	_age_label.text = "AGE %d" % age
	_age_layer.visible = run_active

## Generates a fresh randomized car order (new seed every call) and marks the run active.
func start_new_run() -> void:
	if CheatState.reset_cheats_on_new_run:
		CheatState.reset_cheats()
	_resolve_seed(pending_seed_text)
	pending_seed_text = ""
	_rng.seed = run_seed
	seed(run_seed) # global randi()/randf() calls follow the seed too
	var _el := get_node_or_null("/root/Elements")
	if _el != null and _el.has_method("randomize_for_seed"):
		_el.randomize_for_seed(run_seed)
	_boss_window_slot.clear()
	_cycle_start = 0
	_boss_cycle_start = 0
	cycles_completed = 0
	cars_entered = 0
	asylum_completed = false
	_won_this_run = false
	_b2b_second_path = ""
	_b2b_in_second = false
	_reset_progression()
	RouteMap.reset()
	sequence = []
	sequence = generate_sequence()
	run_active = true
	_start_age()
	_apply_class_start()
	_refresh_age_label()
	_pos = -1
	if debug_log:
		print("[RunManager] seed=%s sequence=%s" % [run_seed_text, str(sequence)])

## `offset` = number of cars already in the run (keeps boss/shop slots on the global car numbering).
## Each car (boss included) appears at most once per run; only the shop car repeats. When the pool is used up:
## allow_repeat_cars_in_long_runs -> refill and repeat; else shop_only_after_pool_exhausted -> shop cars forever;
## else the list ends (the last car's exit then leads to the hub: run complete).
func generate_sequence(offset: int = 0) -> Array[String]:
	var pool: Array[String] = []
	for p in car_pool:
		if ResourceLoader.exists(p) and not pool.has(p):
			pool.append(p)
	var bosses: Array[String] = []
	for b in [boss_car_scene] + extra_boss_scenes:
		var bs := str(b)
		if bs != "" and pool.has(bs) and not bosses.has(bs):
			bosses.append(bs)
	var has_boss := not bosses.is_empty()
	var boss_slots_on := has_boss and boss_car_interval > 0
	var normal: Array[String] = pool.duplicate()
	for b in bosses:
		normal.erase(b)
	if asylum_return_boss_scene != "":
		normal.erase(asylum_return_boss_scene) # the Asylum return visit is a boss only (see _generate_cycles)
	normal.erase(RitualBlessing.RITUAL_SCENE) # the Ritual Room only comes up through the route map, after the Wildgrass Car
	var shop_scene := ""
	var shop_interval := 0
	var sm := get_node_or_null("/root/ShopManager")
	if sm != null:
		shop_interval = int(sm.get("shop_car_interval"))
		shop_scene = str(sm.get("shop_car_scene"))
		if shop_scene == "" or not ResourceLoader.exists(shop_scene):
			shop_interval = 0
			shop_scene = ""
	if use_car_car_car_boss_shop_pattern:
		normal.erase(shop_scene)
		return _generate_cycles(offset, normal, bosses, shop_scene)
	var used: Array[String] = []
	if offset > 0:
		used.assign(sequence.slice(mini(_cycle_start, sequence.size())))
	var length := maxi(run_length, 1)
	if offset > 0 and boss_car_interval > 0:
		length = int(ceil(float(length) / boss_car_interval)) * boss_car_interval
	var out: Array[String] = []
	var deck: Array[String] = []
	for i in length:
		var g := offset + i + 1 # 1-based car number in the run
		var boss_here := boss_slots_on and (g % boss_car_interval == 0 if not randomize_boss_placement else _random_boss_slot(g))
		var unused_bosses: Array[String] = []
		for b in bosses:
			if not used.has(b):
				unused_bosses.append(b)
		if boss_here and not unused_bosses.is_empty():
			var boss_pick := unused_bosses[_rng.randi_range(0, unused_bosses.size() - 1)]
			out.append(boss_pick)
			used.append(boss_pick)
			continue
		if shop_interval > 0 and g % shop_interval == 0:
			out.append(shop_scene)
			continue
		# Next unused normal car (boss slot with the boss already used just becomes a normal car).
		deck = []
		for c in normal:
			if not used.has(c):
				deck.append(c)
		if deck.is_empty() and has_boss and not boss_here and not unused_bosses.is_empty():
			deck.append(unused_bosses[0]) # Pool leftovers: never strand a boss.
		if deck.is_empty():
			if loop_after_all_cars and not normal.is_empty():
				# Every car explored: start a fresh loop with a new shuffled order.
				used.clear()
				_cycle_start = offset + out.size()
				cycles_completed += 1
				loop_completed.emit(cycles_completed)
				deck = normal.duplicate()
			elif shop_only_after_pool_exhausted and shop_interval > 0:
				out.append(shop_scene)
				continue
			else:
				break # Pool exhausted: the sequence ends here.
		_shuffle(deck)
		var prev := out[-1] if not out.is_empty() else (sequence[offset - 1] if offset > 0 and offset <= sequence.size() else "")
		var pick := 0
		if avoid_immediate_repeat and deck[0] == prev and deck.size() > 1:
			pick = 1
		out.append(deck[pick])
		used.append(deck[pick])
	return out

## Car Cycle mode: whole CAR x regular_cars_before_boss, BOSS, SHOP cycles appended after `offset` cars.
## Regular cars: each once per loop of car_pool (loop_after_all_cars rules as before), picked at random.
## Bosses: only the boss cars still listed in car_pool; each once per round, then reshuffled. A missing part
## (no regular cars / no enabled boss / no shop scene or shop_after_boss off) just drops that slot from the cycle.
func _generate_cycles(offset: int, normal: Array[String], bosses: Array[String], shop_scene: String) -> Array[String]:
	var out: Array[String] = []
	# Asylum return as a boss (asylum_return_boss_scene): the normal arena (asylum_first_visit_scene) is a regular car; once it
	# has come up, the return-visit car joins the boss options and the normal arena leaves the regular cars.
	var asylum_first := asylum_first_visit_scene if normal.has(asylum_first_visit_scene) else ""
	var asylum := asylum_return_boss_scene if asylum_first != "" and asylum_return_boss_scene != "" and car_pool.has(asylum_return_boss_scene) and ResourceLoader.exists(asylum_return_boss_scene) else ""
	var asylum_seen := false # the Asylum's first visit is already in the run: from here on the return visit is a boss option
	var slots: Array[String] = []
	if not normal.is_empty():
		for i in maxi(regular_cars_before_boss, 0):
			slots.append("car")
	if not bosses.is_empty() or asylum != "":
		slots.append("boss")
	if slots.is_empty():
		return out # nothing to fight in: the last car's exit leads to the hub
	if shop_after_boss and shop_scene != "":
		slots.append("shop")
	var used_cars: Array = []
	var used_bosses: Array = []
	var prev_car := ""
	var prev_boss := ""
	if offset > 0:
		var past := sequence.slice(0, mini(offset, sequence.size()))
		for i in past.size():
			var s := str(past[i])
			if asylum != "" and s == asylum: # the return visit, a boss
				asylum_seen = true
				prev_boss = s
				if i >= _boss_cycle_start:
					used_bosses.append(s)
				continue
			if asylum != "" and s == asylum_first:
				asylum_seen = true
			if normal.has(s):
				prev_car = s
				if i >= _cycle_start:
					used_cars.append(s)
			elif bosses.has(s):
				prev_boss = s
				if i >= _boss_cycle_start:
					used_bosses.append(s)
	if asylum != "" and asylum_completed:
		asylum_seen = true
	var cycles := maxi(int(ceil(float(maxi(run_length, 1)) / slots.size())), 1)
	for c in cycles:
		for slot in slots:
			if slot == "shop":
				out.append(shop_scene)
			elif slot == "boss":
				var options: Array[String] = bosses.duplicate()
				if asylum_seen:
					options.append(asylum)
				if options.is_empty():
					continue # only the Asylum return is a boss and its first visit has not come up yet
				var bdeck := options.filter(func(b): return not used_bosses.has(b))
				if bdeck.is_empty(): # every boss fought this round: start a new round
					used_bosses.clear()
					_boss_cycle_start = offset + out.size()
					bdeck = options.duplicate()
				# Never straight from the Asylum's first visit into its return visit (when there is another boss).
				var last := str(out[-1]) if not out.is_empty() else (str(sequence[offset - 1]) if offset > 0 and offset <= sequence.size() else "")
				if asylum != "" and last == asylum_first and options.size() > 1:
					bdeck.erase(asylum)
					if bdeck.is_empty(): # the Asylum return was the last boss left this round: take another one now
						bdeck = options.filter(func(b): return b != asylum)
				prev_boss = _pick_avoiding(bdeck, prev_boss)
				out.append(prev_boss)
				used_bosses.append(prev_boss)
			else:
				var deck := normal.filter(func(n): return not used_cars.has(n) and not (asylum != "" and asylum_seen and n == asylum_first))
				if deck.is_empty():
					if not loop_after_all_cars:
						if shop_only_after_pool_exhausted and shop_scene != "":
							out.append(shop_scene)
							continue
						return out # pool exhausted: the run ends after this car
					# Every regular car explored: start a fresh loop with a new shuffled order.
					used_cars.clear()
					_cycle_start = offset + out.size()
					cycles_completed += 1
					loop_completed.emit(cycles_completed)
					deck = normal.filter(func(n): return not (asylum != "" and asylum_seen and n == asylum_first))
					if deck.is_empty():
						continue # the Asylum was the only regular car and it is a boss now
				prev_car = _pick_avoiding(deck, prev_car)
				out.append(prev_car)
				used_cars.append(prev_car)
				if asylum != "" and prev_car == asylum_first:
					asylum_seen = true
	return out

## Random entry of `deck`; with avoid_repeat_cars, not `prev` when anything else is left.
func _pick_avoiding(deck: Array, prev: String) -> String:
	_shuffle(deck)
	if avoid_repeat_cars and deck.size() > 1 and str(deck[0]) == prev:
		return str(deck[1])
	return str(deck[0])

## With randomize_boss_placement, a deterministic-per-run random slot inside each boss window.
var _boss_window_slot: Dictionary = {}
func _random_boss_slot(g: int) -> bool:
	var w := (g - 1) / boss_car_interval
	if not _boss_window_slot.has(w):
		_boss_window_slot[w] = w * boss_car_interval + _rng.randi_range(1, boss_car_interval)
	return _boss_window_slot[w] == g

func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t

# ---------------------------------------------------------------- max age / boss car progression

## Age at which this run ends: death_age + the necklace MAX AGE and rarity bonuses of the items that count right now.
## Recomputed on every call, so equipping / unequipping / dropping an item changes it at once. Old age is only checked when
## the age goes up (add_age), so taking an item off never kills on the spot; an equipped NEVER DIE OF OLD AGE item skips it.
func max_age() -> int:
	return death_age + int(ItemRarity.total("max_age")) + rarity_item_max_age()

## Years the Rare / Epic / Legendary items add right now (0 while rarity_item_max_age_enabled is off).
func rarity_item_max_age() -> int:
	if not rarity_item_max_age_enabled:
		return 0
	if apply_max_age_only_when_equipped:
		return int(ItemRarity.total(ItemRarity.RARITY_MAX_AGE_KEY)) # armor slots + equipped weapon
	var st: Variant = Engine.get_meta(ItemRarity.INVENTORY_META_KEY) if Engine.has_meta(ItemRarity.INVENTORY_META_KEY) else {}
	if not (st is Dictionary):
		return 0
	var items: Array = []
	var armor: Variant = (st as Dictionary).get("armor", {})
	if armor is Dictionary:
		items.append_array((armor as Dictionary).values())
	var grid: Variant = (st as Dictionary).get("grid", [])
	if grid is Array:
		items.append_array(grid) # the equipped weapon stays in its grid cell, so it is counted here once
	var years := 0
	for it in items:
		if it is Dictionary and str((it as Dictionary).get("type", "")) == "weapon":
			continue # weapons never add age
		var stats: Variant = (it as Dictionary).get("stats", null) if it is Dictionary else null
		if stats is Dictionary:
			years += int((stats as Dictionary).get(ItemRarity.RARITY_MAX_AGE_KEY, 0.0))
	return years

## Gives a Rare / Epic / Legendary item its own max-age bonus (stats key RARITY_MAX_AGE_KEY), once per item. Called when
## an item is rolled (ItemRarity.roll_item) and again when it enters the inventory, for items built elsewhere (Rime Dagger).
## Only writes the number onto the item: it changes the max age while the item is equipped, never on pickup.
## Items that already make you ageless (NEVER DIE OF OLD AGE) get none.
func assign_item_age_bonus(item: Dictionary) -> void:
	if not item.has("rarity") or not (str(item.get("type", "")) in ["armor", "weapon"]):
		return
	if str(item.get("type", "")) == "weapon":
		# Weapons never add age (user rule, Dec 15): drop any age bonus an older weapon still carries.
		if item.get("stats", null) is Dictionary:
			(item["stats"] as Dictionary).erase(ItemRarity.RARITY_MAX_AGE_KEY)
		return
	if not (item.get("stats", null) is Dictionary):
		item["stats"] = {}
	var stats: Dictionary = item["stats"]
	if stats.has(ItemRarity.RARITY_MAX_AGE_KEY) or float(stats.get("no_old_age", 0.0)) > 0.0:
		return
	var years_range: Vector2i
	match int(item["rarity"]):
		2: years_range = rare_item_max_age_bonus
		3: years_range = epic_item_max_age_bonus
		4: years_range = legendary_item_max_age_bonus
		_: return
	stats[ItemRarity.RARITY_MAX_AGE_KEY] = float(randi_range(mini(years_range.x, years_range.y), maxi(years_range.x, years_range.y)))

## Dec 21: the selected class's Over Charge max, starting Data Chips and Small Weapons "+1" Laser Light Blade cut.
func _apply_class_start() -> void:
	var prof := CharacterRoster.get_selected_character()
	if prof.is_empty():
		Ascension.end_run()
		return
	Ascension.begin_run(str(prof.get("id", ""))) # Dec 22: the class's chosen ascension level for this run
	PlayerOvercharge.overcharge_max = float(prof.get("overcharge", PlayerOvercharge.overcharge_max))
	var chips := int(prof.get("starting_chips", 0))
	if Ascension.active(11):
		chips = maxi(chips - Ascension.start_credits_penalty, 0)
	if Ascension.active(9):
		PlayerHealth.current_health() # make sure the pool is initialised
		PlayerHealth._health = maxf(PlayerHealth.max_health * Ascension.start_hp_fraction, 1.0)
	if chips > DataChips.balance: # tops the balance up to the class's starting chips (kept chips from a past run count)
		DataChips.add(chips - DataChips.balance)
	if _base_blade_cost < 0.0:
		_base_blade_cost = PlayerOvercharge.blade_attack_stamina_cost
	var spec: Dictionary = prof.get("specialization", {})
	var cut := float(spec.get("stamina_reduction", 0.0)) if str(spec.get("id", "")) == "small" else 0.0
	PlayerOvercharge.blade_attack_stamina_cost = maxf(_base_blade_cost - cut, 0.25)

func _reset_progression() -> void:
	RitualBlessing.reset() # Ritual Room: the Blood Pact lasts one run
	boss_cars_cleared = 0
	bosses_defeated = 0
	for k in spec_stacks.keys():
		spec_stacks[k] = 0
	_spec_pending = 0
	_apply_progression()

func _apply_progression() -> void:
	enemy_stat_multiplier = 1.0 + boss_cars_cleared * boss_enemy_scale_step # bosses + minibosses only (see _scale_enemy)
	_refresh_damage_multiplier()
	ItemRarity.boss_luck_bonus = bosses_defeated * boss_luck_high_tier_bonus
	ItemRarity.boss_luck_penalty = bosses_defeated * boss_luck_low_tier_penalty

## Watches every enemy that enters the tree, so no car or enemy script needs editing.
func _on_node_added(node: Node) -> void:
	if not node.has_method("take_hit"):
		return
	var scr := node.get_script() as Script
	# Connected before the clear counter below, so the reward rolls with the luck earned by earlier bosses.
	if scr != null and REWARD_BOSS_SCRIPTS.has(scr.resource_path.get_file()) and node.has_signal("defeated") \
			and not node.is_connected("defeated", _drop_boss_reward):
		node.connect("defeated", _drop_boss_reward, CONNECT_ONE_SHOT)
	if scr != null and (scr.resource_path.ends_with("_boss.gd") or bonus_weapon_enemy_scripts.has(scr.resource_path.get_file())) \
			and node.has_signal("defeated") and not node.is_connected("defeated", _bonus_weapon_drop):
		node.connect("defeated", _bonus_weapon_drop, CONNECT_ONE_SHOT)
	if scr != null and BOSS_CAR_BOSS_SCRIPTS.has(scr.resource_path.get_file()) and node.has_signal("defeated") \
			and not node.is_connected("defeated", _on_boss_car_cleared):
		node.connect("defeated", _on_boss_car_cleared, CONNECT_ONE_SHOT)
	if scr != null and (scr.resource_path.ends_with("_boss.gd") or post_boss_miniboss_scripts.has(scr.resource_path.get_file())) \
			and node.has_signal("defeated") and not node.is_connected("defeated", _on_boss_or_mini_luck):
		node.connect("defeated", _on_boss_or_mini_luck, CONNECT_ONE_SHOT)
	if scr != null and (scr.resource_path.ends_with("_boss.gd") or post_boss_miniboss_scripts.has(scr.resource_path.get_file())) \
			and node.has_signal("defeated") and not node.is_connected("defeated", _on_boss_defeated_spec):
		node.connect("defeated", _on_boss_defeated_spec, CONNECT_ONE_SHOT)
	if scr != null and scr.resource_path.ends_with("_boss.gd") and node.has_signal("defeated") \
			and not node.is_connected("defeated", _show_boss_slain):
		node.connect("defeated", _show_boss_slain, CONNECT_ONE_SHOT)
	if scr != null and scr.resource_path.get_file() == "you_boss.gd" and node.has_signal("defeated") \
			and not node.is_connected("defeated", _on_you_defeated):
		node.connect("defeated", _on_you_defeated, CONNECT_ONE_SHOT)
	if scr != null and scr.resource_path.get_file() == "you_boss.gd":
		CharacterRoster.mark_unlock("reached_you") # Dec 24: the You boss car was entered, opens JarHead
	if node.is_in_group("blade_target") and _is_boss_or_mini(node):
		_track_boss.call_deferred(node)
	if not node.is_node_ready() and not node.ready.is_connected(_scale_enemy):
		node.ready.connect(_scale_enemy.bind(node), CONNECT_ONE_SHOT) # after _ready(), when hp is final

func _scale_enemy(node: Node) -> void:
	var hp: Variant = node.get("hp")
	if not (hp is float or hp is int):
		return
	var mult := _base_hp_multiplier(node, float(hp)) # enemy_hp_multiplier: every enemy, in or out of a run
	if run_active and node.is_in_group("blade_target") and _is_boss_or_mini(node):
		mult *= enemy_stat_multiplier # Boss Car Progression: bosses and minibosses only
	if run_active and Ascension.run_level > 0 and _base_hp_multiplier(node, float(hp)) != 1.0:
		mult *= _ascension_enemy_mult(node)
	if mult == 1.0:
		return
	node.set("hp", float(hp) * mult)
	if node.get("max_hp") != null:
		node.set("max_hp", float(node.get("max_hp")) * mult)
		if node.has_signal("hp_changed"):
			node.emit_signal("hp_changed", node.get("hp"), node.get("max_hp"))

## Incoming damage is one global number, so it is scaled while a boss or miniboss is alive in the scene (its attacks and the
## hazards of its fight), and stays normal otherwise.
var _live_bosses: Dictionary = {}

func _refresh_damage_multiplier() -> void:
	for id in _live_bosses.keys():
		if not is_instance_valid(_live_bosses[id]):
			_live_bosses.erase(id)
	PlayerHealth.enemy_damage_multiplier = enemy_stat_multiplier if (run_active and not _live_bosses.is_empty()) else 1.0

func _boss_gone(node: Node) -> void:
	_live_bosses.erase(node.get_instance_id())
	_refresh_damage_multiplier()

func _track_boss(node: Node) -> void:
	_live_bosses[node.get_instance_id()] = node
	node.tree_exiting.connect(func() -> void: _boss_gone(node), CONNECT_ONE_SHOT)
	if node.has_signal("defeated"):
		node.connect("defeated", func(_a = null) -> void: _boss_gone(node), CONNECT_ONE_SHOT)
	_refresh_damage_multiplier()

## Ascension: "boss", "mini" or "regular" for an enemy node.
func _enemy_kind(node: Node) -> String:
	var scr := node.get_script() as Script
	if scr == null:
		return "regular"
	var f := scr.resource_path.get_file()
	if f.ends_with("_boss.gd"):
		return "boss"
	if post_boss_miniboss_scripts.has(f) or bonus_weapon_enemy_scripts.has(f):
		return "mini"
	return "regular"

## Ascension levels 1-3: extra max HP by enemy kind; levels 6-8: faster attacks (applied shortly after the enemy is ready).
func _ascension_enemy_mult(node: Node) -> float:
	var kind := _enemy_kind(node)
	var speed := 1.0
	var m := 1.0
	match kind:
		"boss":
			if Ascension.active(3):
				m = Ascension.boss_hp_mult
			if Ascension.active(8):
				speed = Ascension.boss_speed_mult
		"mini":
			if Ascension.active(2):
				m = Ascension.miniboss_hp_mult
			if Ascension.active(7):
				speed = Ascension.miniboss_speed_mult
		_:
			if Ascension.active(1):
				m = Ascension.regular_hp_mult
			if Ascension.active(6):
				speed = Ascension.regular_speed_mult
	if speed > 1.0 and not node.has_meta("asc_speed"):
		node.set_meta("asc_speed", true)
		get_tree().create_timer(0.5).timeout.connect(_ascension_speed_up.bind(node, speed))
	return m

const _ASC_TIME_WORDS: PackedStringArray = ["cooldown", "windup", "wind_up", "recover", "telegraph_time", "_delay", "attack_interval", "swing_interval", "fire_interval"]
const _ASC_SKIP_WORDS: PackedStringArray = ["multiplier", "intensity", "chance", "scale", "speed", "distance", "radius", "damage", "effect"]
## Faster attacks: attack animations play faster and the cooldown / wind-up / recovery times shrink (generic, by variable name).
func _ascension_speed_up(node: Node, mult: float) -> void:
	if not is_instance_valid(node) or mult <= 1.0:
		return
	for ap in node.find_children("*", "AnimationPlayer", true, false):
		(ap as AnimationPlayer).speed_scale *= mult
	for pr in node.get_property_list():
		if (int(pr["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0 or int(pr["type"]) != TYPE_FLOAT:
			continue
		var n := str(pr["name"]).to_lower()
		var hit := false
		for w in _ASC_TIME_WORDS:
			if n.contains(w):
				hit = true
		for w in _ASC_SKIP_WORDS:
			if n.contains(w):
				hit = false
		if not hit:
			continue
		var v := float(node.get(pr["name"]))
		if v > 0.0:
			node.set(pr["name"], v / mult)

func _is_boss_or_mini(node: Node) -> bool:
	var scr := node.get_script() as Script
	if scr == null:
		return false
	var f := scr.resource_path.get_file()
	return f.ends_with("_boss.gd") or post_boss_miniboss_scripts.has(f) or bonus_weapon_enemy_scripts.has(f)

## Counts a boss / miniboss kill for the drop luck. The reward handlers connect first, so luck applies from the next drop on.
func _on_boss_or_mini_luck(_b: Node = null) -> void:
	if not run_active or PlayerHealth.is_dead or _b2b_in_second: # ascension 25: a boss pair counts as one fight
		return
	bosses_defeated += 1
	var mscr: Script = null
	if _b != null:
		mscr = _b.get_script() as Script
	var cur_scene := get_tree().current_scene
	if mscr != null and (post_boss_miniboss_scripts.has(mscr.resource_path.get_file()) \
			or (cur_scene != null and RouteMap.mini_boss_scene != "" and cur_scene.scene_file_path == RouteMap.mini_boss_scene)):
		CharacterRoster.note_miniboss_defeated() # Dec 24: persistent per-slot count, opens Merlin at 2
	_apply_progression()

## enemy_hp_multiplier for a real enemy; 1.0 for the non-enemy scripts in enemy_hp_multiplier_skip_scripts and for unlimited
## test pools.
func _base_hp_multiplier(node: Node, hp: float) -> float:
	var scr := node.get_script() as Script
	if hp >= UNLIMITED_HP_POOL or (scr != null and enemy_hp_multiplier_skip_scripts.has(scr.resource_path.get_file())):
		return 1.0
	return maxf(enemy_hp_multiplier, 0.01)

func _on_boss_car_cleared(_boss: Node = null) -> void:
	if not run_active or PlayerHealth.is_dead or _b2b_in_second: # Ascension 25: the second fight of a pair does not count again
		return
	var cur := get_tree().current_scene
	if cur != null and RouteMap.mini_boss_scene != "" and cur.scene_file_path == RouteMap.mini_boss_scene:
		return # Dec 24: a boss car picked from a mini boss (Elite) node, e.g. Kaiju on route 3, does not count as a cleared Boss Car
	boss_cars_cleared += 1
	if boss_cars_cleared >= 1:
		CharacterRoster.mark_unlock("boss_route1") # Dec 24: a Route 1 Boss Car cleared opens Zweigeif
	if boss_cars_cleared >= 2:
		CharacterRoster.mark_unlock("final_route") # Dec 24: route 3 (final route) reached, opens Train Runner
	_apply_progression()
	if debug_log:
		print("[RunManager] boss cars cleared=%d enemy multiplier=x%.1f" % [boss_cars_cleared, enemy_stat_multiplier])

## Drops one weapon or armor piece where the boss fell, rolled with the boss reward odds in item_rarity.gd.
func _drop_boss_reward(boss: Node3D) -> void:
	var scene := get_tree().current_scene
	var sm := get_node_or_null("/root/ShopManager")
	if scene == null or sm == null or PlayerHealth.is_dead:
		return
	var order: Array[String] = ["roll_weapon_item", "roll_armor_item"]
	if randf() < 0.5:
		order.reverse()
	var item: Dictionary = {}
	ItemRarity.use_boss_reward_odds = true
	for m in order:
		item = sm.call(m)
		if not item.is_empty():
			break
	ItemRarity.use_boss_reward_odds = false
	if item.is_empty():
		return
	# Put it on the floor under the boss (it can die mid-leap), so the player can walk into it.
	var pos := boss.global_position
	var ray := PhysicsRayQueryParameters3D.create(pos + Vector3(0.0, 1.0, 0.0), pos + Vector3(0.0, -20.0, 0.0))
	if boss is CollisionObject3D:
		ray.exclude = [(boss as CollisionObject3D).get_rid()]
	var hit := boss.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		pos.y = (hit["position"] as Vector3).y
	ItemPickup.spawn(scene, pos + Vector3(0.0, 0.1, 0.0), item)
	var tier := int(item.get("rarity", 0))
	_show_notice("BOSS REWARD // %s %s" % [ItemRarity.name_of(tier).to_upper(), CheatState.display_name(str(item.get("name", "ITEM"))).to_upper()], ItemRarity.color_of(tier))
	if debug_log:
		print("[RunManager] boss reward: %s %s" % [ItemRarity.name_of(tier), str(item.get("name", "item"))])

## Every boss (*_boss.gd) and special enemy (bonus_weapon_enemy_scripts) also has ShopManager.bonus_weapon_drop_chance (25%)
## to drop an extra weapon from the full weapon drop pool, rarity rolled with the boss reward odds.
func _bonus_weapon_drop(enemy: Node3D) -> void:
	var scene := get_tree().current_scene
	var sm := get_node_or_null("/root/ShopManager")
	if scene == null or sm == null or PlayerHealth.is_dead or not is_instance_valid(enemy) or not sm.has_method("try_bonus_weapon_drop"):
		return
	var pos := enemy.global_position
	var ray := PhysicsRayQueryParameters3D.create(pos + Vector3(0.0, 1.0, 0.0), pos + Vector3(0.0, -20.0, 0.0))
	if enemy is CollisionObject3D:
		ray.exclude = [(enemy as CollisionObject3D).get_rid()]
	var hit := enemy.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		pos.y = (hit["position"] as Vector3).y
	var item: Dictionary = sm.call("try_bonus_weapon_drop", scene, pos + Vector3(0.9, 0.1, 0.0), "boss")
	if not item.is_empty():
		var tier := int(item.get("rarity", 0))
		_show_notice("BONUS WEAPON // %s %s" % [ItemRarity.name_of(tier).to_upper(), CheatState.display_name(str(item.get("name", "WEAPON"))).to_upper()], ItemRarity.color_of(tier))

## Beating the You fight wins the game: +1 ascension star when the run was at the class's highest level, then END RUN / ENDLESS MODE.
func _on_you_defeated(_boss: Node = null) -> void:
	if not run_active or PlayerHealth.is_dead or _won_this_run:
		return
	if Ascension.active(25) and not _b2b_in_second:
		return # level 25: the first of the two You fights
	_won_this_run = true
	CharacterRoster.mark_game_beaten() # run completed: opens Arrow Head (unlock flag "run_completed") on the active save profile
	var cid := str(CharacterRoster.get_selected_character().get("id", ""))
	var stars_before := Ascension.stars_of(cid)
	var gained := Ascension.award_win(cid)
	get_tree().create_timer(4.0).timeout.connect(_open_win_popup.bind(gained, Ascension.stars_of(cid), stars_before))

var _win_layer: CanvasLayer
func _open_win_popup(gained: bool, stars_now: int, _stars_before: int) -> void:
	if _win_layer != null or PlayerHealth.is_dead or not run_active:
		return
	_win_layer = CanvasLayer.new()
	_win_layer.layer = 62
	_win_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_win_layer)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.02, 0.8)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_win_layer.add_child(dim)
	var font: Font = load("res://fonts/frosty_ui.tres") if ResourceLoader.exists("res://fonts/frosty_ui.tres") else null
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.055, 0.105, 0.96)
	sb.border_color = Color(0.18, 0.92, 1.0, 0.9)
	sb.set_border_width_all(2)
	sb.border_width_left = 5
	sb.corner_radius_top_right = 14
	sb.corner_radius_bottom_left = 14
	sb.shadow_color = Color(0.18, 0.92, 1.0, 0.25)
	sb.shadow_size = 18
	sb.content_margin_left = 48
	sb.content_margin_right = 48
	sb.content_margin_top = 30
	sb.content_margin_bottom = 34
	panel.add_theme_stylebox_override("panel", sb)
	_win_layer.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	var title := Label.new()
	title.text = "YOU WIN THE GAME"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.add_theme_color_override("font_outline_color", Color(0.18, 0.92, 1.0, 0.7))
	title.add_theme_constant_override("outline_size", 6)
	if font != null:
		title.add_theme_font_override("font", font)
	box.add_child(title)
	var sub := Label.new()
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 20)
	sub.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3) if gained else Color(0.58, 0.70, 0.82))
	sub.text = ("GALAXY %d UNLOCKED" % stars_now) if gained else "WIN IN YOUR HIGHEST GALAXY TO EARN THE NEXT STAR"
	if font != null:
		sub.add_theme_font_override("font", font)
	box.add_child(sub)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	box.add_child(row)
	for opt in [["END RUN", "Return to the station", _win_end_run], ["ENDLESS MODE", "Fight until you die", _win_endless]]:
		var b := Button.new()
		b.text = "%s\n%s" % [opt[0], opt[1]]
		b.custom_minimum_size = Vector2(300.0, 84.0)
		b.add_theme_font_size_override("font_size", 22)
		if font != null:
			b.add_theme_font_override("font", font)
		b.pressed.connect(opt[2])
		row.add_child(b)
		if opt[0] == "END RUN":
			b.grab_focus.call_deferred()
	_spec_prev_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true

func _close_win_popup() -> void:
	if _win_layer != null:
		_win_layer.queue_free()
		_win_layer = null
	get_tree().paused = false
	Input.mouse_mode = _spec_prev_mouse as Input.MouseMode

func _win_endless() -> void:
	Ascension.endless = true
	_close_win_popup()
	_show_notice("ENDLESS MODE // FIGHT UNTIL YOU DIE", Color(1.0, 0.35, 0.3))

func _win_end_run() -> void:
	_close_win_popup()
	PlayerHealth.reset()
	PlayerOvercharge.reset()
	StimPacks.reset()
	DataChips.reset_on_death()
	Engine.set_meta("infinity_train_return_to_hub", false)
	get_tree().change_scene_to_file(HUB_SCENE)

## Big bold white text across the screen whenever a boss dies. Lives in the car scene, so leaving the car removes it.
func _show_boss_slain(_boss: Node = null) -> void:
	var scene := get_tree().current_scene
	if scene == null or PlayerHealth.is_dead:
		return
	var old := scene.get_node_or_null("BossSlainText")
	if old != null: # a second boss fell while the text was still up: start over
		old.name = "BossSlainTextOld"
		old.queue_free()
	var layer := CanvasLayer.new()
	layer.name = "BossSlainText"
	layer.layer = 7 # just above the car HUDs (6), below menus
	scene.add_child(layer)
	var l := Label.new()
	l.text = BOSS_SLAIN_TEXT
	var slain_script := (_boss.get_script() as Script) if _boss != null else null
	if slain_script != null and slain_script.resource_path.get_file() == "knight_boss.gd":
		l.text = "BLACK KNIGHT SLAIN"
	var you_win := slain_script != null and slain_script.resource_path.get_file() == "you_boss.gd" \
			and not (Ascension.active(25) and not _b2b_in_second) # level 25: only the second You fight wins
	if you_win: # Dec 22: beating the final "You" fight wins the game
		l.text = "YOU WIN THE GAME"
		run_won.emit()
	l.set_anchors_preset(Control.PRESET_CENTER)
	l.offset_left = -620.0
	l.offset_right = 620.0
	l.offset_top = -115.0
	l.offset_bottom = 45.0
	l.pivot_offset = Vector2(620.0, 80.0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists("res://fonts/frosty_ui.tres"):
		var bold := (load("res://fonts/frosty_ui.tres") as FontVariation).duplicate() as FontVariation
		bold.variation_embolden = 0.5
		l.add_theme_font_override("font", bold)
	l.add_theme_font_size_override("font_size", 100 if you_win else 120)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 18)
	l.modulate.a = 0.0
	layer.add_child(l)
	# Never drawn over YOU DIED, should the player fall right after the boss.
	var fade := func(a: float) -> void: l.modulate.a = 0.0 if PlayerHealth.is_dead else a
	var tw := layer.create_tween()
	tw.tween_method(fade, 0.0, 1.0, 0.25)
	tw.parallel().tween_property(l, "scale", Vector2.ONE, 0.35).from(Vector2.ONE * 1.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(fade, 1.0, 1.0, 5.0 if you_win else 2.6)
	tw.tween_method(fade, 1.0, 0.0, 0.7)
	tw.tween_callback(layer.queue_free)

## Short floating HUD line under the age counter (stays visible over the shop menu).
func _show_notice(text: String, col: Color) -> void:
	if _notice_layer == null:
		_notice_layer = CanvasLayer.new()
		_notice_layer.layer = 41
		_notice_layer.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_notice_layer)
	var l := Label.new()
	l.text = text
	l.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	l.offset_left = -430.0
	l.offset_right = -28.0
	l.offset_top = 130.0 + 40.0 * _notice_layer.get_child_count()
	l.offset_bottom = l.offset_top + 40.0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.grow_horizontal = Control.GROW_DIRECTION_BEGIN # long item names extend leftwards, not off screen
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists("res://fonts/frosty_ui.tres"):
		l.add_theme_font_override("font", load("res://fonts/frosty_ui.tres"))
	l.add_theme_font_size_override("font_size", 32)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 8)
	_notice_layer.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "offset_top", l.offset_top - 12.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.5)
	tw.tween_callback(l.queue_free)

# ---------------------------------------------------------------- post-boss specialization choice

func _on_boss_defeated_spec(_boss: Node = null) -> void:
	if not post_boss_choice_enabled or not run_active or PlayerHealth.is_dead or _b2b_in_second:
		return
	_spec_pending += 1
	if _spec_layer == null:
		get_tree().create_timer(post_boss_popup_delay).timeout.connect(_open_spec_popup)

func _open_spec_popup() -> void:
	if _spec_layer != null or _spec_pending <= 0 or PlayerHealth.is_dead or not run_active:
		_spec_pending = 0 if not run_active else _spec_pending
		return
	_spec_layer = CanvasLayer.new()
	_spec_layer.layer = 60
	_spec_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_spec_layer)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.02, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_spec_layer.add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 14)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_spec_layer.add_child(box)
	var font: Font = load("res://fonts/frosty_ui.tres") if ResourceLoader.exists("res://fonts/frosty_ui.tres") else null
	var title := Label.new()
	title.text = "CHOOSE A SPECIALIZATION  +%d%% DAMAGE" % int(round(post_boss_damage_bonus * 100.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", post_boss_popup_font_size + 8)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	title.add_theme_color_override("font_outline_color", Color.BLACK)
	title.add_theme_constant_override("outline_size", 8)
	if font != null:
		title.add_theme_font_override("font", font)
	box.add_child(title)
	for i in SPEC_CATEGORIES.size():
		var cat := SPEC_CATEGORIES[i]
		var b := Button.new()
		b.text = "%d   %s   (now +%d%%)\n%s" % [i + 1, SPEC_TITLES[cat], int(round((spec_damage_multiplier(cat) - 1.0) * 100.0)), SPEC_INFO[cat]]
		b.custom_minimum_size = Vector2(620.0, 74.0)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.add_theme_font_size_override("font_size", post_boss_popup_font_size)
		if font != null:
			b.add_theme_font_override("font", font)
		b.pressed.connect(_pick_spec.bind(cat))
		box.add_child(b)
		if i == 0:
			b.grab_focus.call_deferred() # keyboard / pad: arrows + Enter also work
	_spec_prev_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if post_boss_popup_pauses:
		get_tree().paused = true

func _pick_spec(cat: String) -> void:
	if _spec_layer == null:
		return
	spec_stacks[cat] = int(spec_stacks.get(cat, 0)) + 1
	_spec_pending = maxi(_spec_pending - 1, 0)
	_spec_layer.queue_free()
	_spec_layer = null
	if post_boss_popup_pauses:
		get_tree().paused = false
	Input.mouse_mode = _spec_prev_mouse as Input.MouseMode
	_show_notice("%s +%d%%" % [SPEC_TITLES[cat], int(round((spec_damage_multiplier(cat) - 1.0) * 100.0))], Color(1.0, 0.85, 0.3))
	if _spec_pending > 0:
		get_tree().create_timer(0.3).timeout.connect(_open_spec_popup)
