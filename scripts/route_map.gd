extends Control
## Route map (Slay the Spire style) drawn over the Infinity Track subway map.
##
## RunManager (use_route_map) sends every car's EXIT here instead of straight to the next car. The player picks one of the
## stations reachable from the current one; the silver train drives along the subway line to it, then the node's car loads
## (RunManager.enter_route_car). Enemy / Elite / Mystery nodes draw from the existing car pool, Treasure loads
## scenes/treasure_car_1.tscn, Shop loads scenes/shop_car_1.tscn, and every route ends at the Boss at THE INFINITY CORE.
##
## Dec 24 layout: four routes (top, left, bottom, right arm of the map) that converge on the Boss in the centre, laid out by
## _build_layout() below. Every route is 13 stations long (STAGES); 3-4 of its stages (rolled per route) split into two wide side-by-side
## stations that rejoin, and up to two other stations can be skipped by a shortcut link (a route is never shorter than min_encounters).
## Each run (and each new floor after a boss) rolls the mix of every route from the run seed so that every path through a route starts on an
## Enemy car and holds 3-4 Enemy, 1-2 Mini Boss (Elite), 1-2 Treasure, 1-2 Shop and 3-4 Mystery cars (quota_* exports) while skip links
## never push it under those minimums. Mystery nodes: see _scene_for (20% turn into an Enemy car, no repeats).
## A big ROUTE 1 / ROUTE 2 / FINAL STOP banner shows whenever a new map is generated (Route Banner exports).

const SCENE := "res://scenes/route_map.tscn"
const RitualBlessing := preload("res://scripts/ritual_blessing.gd") # Ritual Room (ritual_car_1)
const SHOP_SCENE := "res://scenes/shop_car_1.tscn"
const ARMORY_SCENE := "res://scenes/armory_car_1.tscn"
const MAGIC_SCENE := "res://scenes/magic_shop_car_1.tscn"
const TREASURE_SCENE := "res://scenes/treasure_car_1.tscn"
const Ascension := preload("res://scripts/ascension.gd")
const MAP_PATH := "res://pics/infinity_track_station_map.png"
const MAP_SIZE := Vector2(2720, 1530)
const FONT_PATH := "res://fonts/frosty_ui.tres"

enum Kind { ENEMY, ELITE, BOSS, MYSTERY, TREASURE, SHOP }

## Icon files in pics/ and the crop (x, y, w, h in the 2048x2048 source) that trims the black border.
const ICON_FILES := {
	"enemy": ["res://pics/Gemini_Generated_Image_lwg0oglwg0oglwg0 (1).jpeg", Rect2i(174, 535, 1698, 982)],
	"elite": ["res://pics/Gemini_Generated_Image_lwg0oglwg0oglwg0 (3).jpeg", Rect2i(468, 263, 1112, 1509)],
	"boss": ["res://pics/Gemini_Generated_Image_lwg0oglwg0oglwg0.jpeg", Rect2i(523, 266, 1001, 1563)],
	"mystery": ["res://pics/Gemini_Generated_Image_lwg0oglwg0oglwg0 (2).jpeg", Rect2i(423, 343, 1202, 1362)],
	"treasure": ["res://pics/Gemini_Generated_Image_hh0sizhh0sizhh0s.jpeg", Rect2i(342, 492, 1363, 1087)],
	"shop": ["res://pics/Gemini_Generated_Image_r24buer24buer24b (1).jpeg", Rect2i(348, 380, 1349, 1288)],
	"train": ["res://pics/Gemini_Generated_Image_akz8uqakz8uqakz8.jpeg", Rect2i(145, 788, 1757, 471)],
}
const KIND_ICON := {Kind.ENEMY: "enemy", Kind.ELITE: "elite", Kind.BOSS: "boss", Kind.MYSTERY: "mystery", Kind.TREASURE: "treasure", Kind.SHOP: "shop"}
const KIND_NAME := {
	Kind.ENEMY: "ENEMY CAR", Kind.ELITE: "ELITE CAR", Kind.BOSS: "BOSS - THE INFINITY CORE",
	Kind.MYSTERY: "MYSTERY CAR", Kind.TREASURE: "TREASURE VAULT", Kind.SHOP: "STATION SHOP",
}
const KIND_COLOR := {
	Kind.ENEMY: Color(0.15, 0.9, 1.0), Kind.ELITE: Color(1.0, 0.55, 0.1), Kind.BOSS: Color(1.0, 0.15, 0.2),
	Kind.MYSTERY: Color(0.92, 0.95, 1.0), Kind.TREASURE: Color(1.0, 0.8, 0.15), Kind.SHOP: Color(0.35, 1.0, 0.55),
}

## Slots: route r owns slots r*18 .. r*18+17 (route 0 top, 1 left, 2 bottom, 3 right arm), 72 = the Boss in the centre, 73 = the start.
const ROUTES := 4
const STAGES := 13
const MAX_BRANCH_STAGE := 9 # split stages are picked from 1..this (never next to the Boss, never the first station)
const SLOTS_PER_ROUTE := 18
const BOSS_SLOT := 72
const START_SLOT := 73
const CENTER := Vector2(1360.0, 765.0)
## Per arm: [outward direction, radius of the last station, radius of the first station, zig-zag width, (min, max) half-width of a split stage] (map pixels).
const ARMS: Array = [
	[Vector2(0, -1), 160.0, 650.0, 52.0, Vector2(125.0, 175.0)],
	[Vector2(-1, 0), 160.0, 1190.0, 60.0, Vector2(140.0, 220.0)],
	[Vector2(0, 1), 160.0, 650.0, 52.0, Vector2(125.0, 175.0)],
	[Vector2(1, 0), 160.0, 1190.0, 60.0, Vector2(140.0, 220.0)],
]
const START_POS := Vector2(70.0, 60.0)
## Waypoints of the track from the start to the first station of each route (ends are added); they run round the outside of the map.
const START_WAYPOINTS: Array = [[], [Vector2(70, 765)], [Vector2(70, 1480), Vector2(1360, 1480)], [Vector2(2650, 45), Vector2(2650, 765)]]

static var _lay_pos: Array = []       # slot -> map position
static var _lay_poly: Dictionary = {} # a*100+b -> start link waypoints
static var _pairs: Array = [[], [], [], []] # per route: stages that split into two stations
static var _skips: Array = [[], [], [], []] # per route: stages a shortcut link can jump over

## Slots of route r at stage s (stage 0 = outermost station, STAGES-1 = next to the Boss); two slots on a split stage.
static func slots_at(r: int, s: int) -> Array:
	var base := r * SLOTS_PER_ROUTE + s
	for p in (_pairs[r] as Array):
		if int(p) < s:
			base += 1
	return [base, base + 1] if (_pairs[r] as Array).has(s) else [base]

func _build_layout(rng: RandomNumberGenerator) -> void:
	_lay_pos.clear()
	_lay_pos.resize(START_SLOT + 1)
	_lay_poly.clear()
	for r in ROUTES:
		var arm: Array = ARMS[r]
		var d: Vector2 = arm[0]
		var perp := Vector2(-d.y, d.x)
		var width: Vector2 = arm[4]
		for s in STAGES:
			var rad: float = float(arm[1]) + (float(arm[2]) - float(arm[1])) * float(STAGES - 1 - s) / float(STAGES - 1)
			var ids := slots_at(r, s)
			var lats: Array = []
			if ids.size() == 2:
				var w := rng.randf_range(width.x, width.y) * branch_width_scale
				lats = [-w * rng.randf_range(0.9, 1.2), w * rng.randf_range(0.9, 1.2)]
			else:
				lats = [(float(arm[3]) if s % 2 == 0 else -float(arm[3])) + rng.randf_range(-6.0, 6.0)]
			for i in ids.size():
				_lay_pos[ids[i]] = CENTER + d * rad + perp * float(lats[i])
		var first: int = slots_at(r, 0)[0]
		var line := PackedVector2Array([START_POS])
		for w2 in START_WAYPOINTS[r]:
			line.append(w2)
		line.append(_lay_pos[first])
		_lay_poly[START_SLOT * 100 + first] = line
	_lay_pos[BOSS_SLOT] = CENTER
	_lay_pos[START_SLOT] = START_POS

@export_group("Route rules")
## Encounter mix of every path through a route (min, max). The five maxima/minima must allow a total of STAGES (13) encounters.
@export var quota_enemy: Vector2i = Vector2i(3, 4)
@export var quota_elite: Vector2i = Vector2i(1, 2) # Mini Boss
@export var quota_treasure: Vector2i = Vector2i(1, 2)
@export var quota_shop: Vector2i = Vector2i(1, 2)
@export var quota_mystery: Vector2i = Vector2i(3, 4)
@export var elite_min_layer: int = 3
## How many stages of each route split into two side-by-side stations (min, max), and how wide the split is (1 = default width).
@export var branch_count: Vector2i = Vector2i(3, 4)
@export var branch_width_scale: float = 1.0
## Shortcut links: up to max_skips stations per route can be jumped over by a link, each with skip_chance, as long as every path still
## has min_encounters stations and meets the quotas.
@export var max_skips: int = 2
@export_range(0.0, 1.0, 0.01) var skip_chance: float = 0.6
@export var min_encounters: int = 11
@export_group("Route Banner")
@export var banner_enabled: bool = true
@export var banner_font_size: int = 170
@export var banner_fill: Color = Color(1.0, 0.08, 0.14)
@export var banner_outline: Color = Color(0.62, 0.12, 1.0)
@export var banner_hold: float = 1.8
@export var banner_fade: float = 0.6
@export var banner_final_text: String = "FINAL STOP"
@export_group("Route rules")
## Chance (0-1) that a Mystery (? icon) node turns out to be a normal Enemy car when the train arrives. Mystery cars never repeat either:
## once every Mystery car of the current route has been used, further Mystery nodes are Enemy cars.
@export_range(0.0, 1.0, 0.01) var mystery_enemy_roll_chance: float = 0.2
## Elite / miniboss cars (Forest Monster, Abominable Snowman, the Fishing Car's Techno-Angler). Never drawn by Enemy nodes.
@export var elite_scenes: Array[String] = ["res://scenes/jungle_car_1.tscn", "res://scenes/island_car_1.tscn", "res://scenes/hivemind_car_1.tscn", "res://scenes/broken_car_1.tscn", "res://scenes/fishing_car_1.tscn"]
## Gremlin (goblin icon) cars. Enemy nodes load only these.
@export var enemy_scenes: Array[String] = ["res://scenes/ocean_car_1.tscn", "res://scenes/ikea_car_1.tscn", "res://scenes/asylum_car_1.tscn", "res://scenes/cat_car_1.tscn", "res://scenes/blocky_car_1.tscn", "res://scenes/lava_car_1.tscn", "res://scenes/cryo_car_1.tscn", "res://scenes/gravity_car_1.tscn", "res://scenes/backrooms_car_1.tscn", "res://scenes/western_car_1.tscn"]
## Mystery (? icon) cars. Mystery nodes load only these.
@export var mystery_scenes: Array[String] = ["res://scenes/mirror_car_1.tscn", "res://scenes/casino_car_1.tscn", "res://scenes/mario_car_1.tscn", "res://scenes/kart_car_1.tscn", "res://scenes/horse_car_1.tscn", "res://scenes/doom_car_1.tscn", "res://scenes/red_light_car_1.tscn", "res://scenes/woods_car_1.tscn"]
## Boss (crowned skull) cars. The Asylum return only comes up once its first visit has.
@export var boss_scenes: Array[String] = ["res://scenes/reactor_car_1.tscn", "res://scenes/frost_car_1.tscn", "res://scenes/conductor_car_1.tscn", "res://scenes/knight_car_1.tscn", "res://scenes/lost_city_car_1.tscn", "res://scenes/asylum_return_car_1.tscn", "res://scenes/kaiju_car_1.tscn", "res://scenes/you_boss_car_1.tscn"]
## Dec 23 three-route split: Boss Cars cleared 0 / 1 / 2 pick route 1 / 2 / 3. Enemy, Elite (miniboss), Mystery and Boss nodes draw only
## from that route's lists (Shops and Treasure rooms are unchanged). Endless mode uses the full lists above.
@export_group("Route Pools")
@export var route1_enemy: Array[String] = ["res://scenes/ikea_car_1.tscn", "res://scenes/asylum_car_1.tscn", "res://scenes/cat_car_1.tscn", "res://scenes/western_car_1.tscn"]
@export var route1_elite: Array[String] = ["res://scenes/broken_car_1.tscn", "res://scenes/jungle_car_1.tscn"]
@export var route1_mystery: Array[String] = ["res://scenes/casino_car_1.tscn", "res://scenes/kart_car_1.tscn", "res://scenes/woods_car_1.tscn"]
@export var route1_boss: Array[String] = ["res://scenes/reactor_car_1.tscn", "res://scenes/lost_city_car_1.tscn", "res://scenes/asylum_return_car_1.tscn"]
@export var route2_enemy: Array[String] = ["res://scenes/ocean_car_1.tscn", "res://scenes/cryo_car_1.tscn", "res://scenes/backrooms_car_1.tscn", "res://scenes/wildgrass_car_1.tscn"]
@export var route2_elite: Array[String] = ["res://scenes/fishing_car_1.tscn", "res://scenes/island_car_1.tscn"]
@export var route2_mystery: Array[String] = ["res://scenes/mirror_car_1.tscn", "res://scenes/doom_car_1.tscn", "res://scenes/horse_car_1.tscn"]
@export var route2_boss: Array[String] = ["res://scenes/frost_car_1.tscn", "res://scenes/conductor_car_1.tscn", "res://scenes/knight_car_1.tscn", "res://scenes/kaiju_car_1.tscn"]
@export var route3_enemy: Array[String] = ["res://scenes/gravity_car_1.tscn", "res://scenes/blocky_car_1.tscn", "res://scenes/lava_car_1.tscn", "res://scenes/jungle_car_1.tscn"]
@export var route3_elite: Array[String] = ["res://scenes/hivemind_car_1.tscn", "res://scenes/kaiju_car_1.tscn"]
@export var route3_mystery: Array[String] = ["res://scenes/red_light_car_1.tscn", "res://scenes/mario_car_1.tscn"]
@export var route3_boss: Array[String] = ["res://scenes/you_boss_car_1.tscn"]
@export var use_route_pools: bool = true
@export_group("")
## Final boss: after this many Boss Cars are cleared in a run (RunManager.boss_cars_cleared), every boss node leads to final_boss_scene
## (the "You" fight) and it is left out of the random boss pool before that. "" = no final boss.
@export var final_boss_scene: String = "res://scenes/you_boss_car_1.tscn"
@export var final_boss_after_cars: int = 2 # Dec 23: three-route split, route 3 (3rd Boss Car) ends on You
## What a Mystery node turns out to be when picked.
@export var mystery_enemy_chance: float = 0.55
@export var mystery_elite_chance: float = 0.10
@export var mystery_shop_chance: float = 0.15
@export var mystery_treasure_chance: float = 0.20

@export_group("Look")
@export var node_radius: float = 62.0
@export var circle_padding: float = 1.2 # circle radius = icon half-size * this
@export var icon_size: float = 104.0
@export var boss_scale: float = 1.5
@export var train_length: float = 138.0 # 40% smaller than the old 230
@export var station_offset: Vector2 = Vector2.ZERO # shifts every station on the map background (map px)
@export var station_scale: float = 1.0 # spreads / tightens the station layout around the map centre (Infinity Core)
@export var map_zoom: float = 1.5 # +50% zoom on the route map
@export var map_zoom_min: float = 1.0 # 1.0 = whole map fits the screen
@export var map_zoom_max: float = 3.0
@export var zoom_step: float = 1.15 # scale factor per mouse-wheel notch
@export var cam_follow_speed: float = 5.0 # how fast the view follows the train
@export_range(0.0, 1.0, 0.01) var map_alpha: float = 0.6 # fades the train map so icons read better
@export var train_circle_alpha: float = 0.55 # see-through black circle behind the train icon
@export_range(0.05, 2.0, 0.05) var small_icon_scale: float = 0.5 # non-boss map icons at 50%
@export_range(0.0, 1.0, 0.01) var circle_fade: float = 0.8 # circle fill alpha multiplier (0.8 = 20% more see-through)
@export var mark_color: Color = Color(1.0, 0.0, 0.8, 1.0) # neon magenta right-click mark
@export var path_light_width: float = 14.0 # glow width of the light along paths to a marked node
@export var path_light_alpha: float = 0.45
@export var drag_click_threshold: float = 6.0
@export var train_speed: float = 700.0
@export var min_travel_time: float = 1.0
@export var max_travel_time: float = 3.5
@export var arrive_pause: float = 0.5
@export var map_brightness: float = 0.8
@export var edge_color: Color = Color(1.0, 0.93, 0.72, 0.8)
@export var reach_color: Color = Color(0.35, 1.0, 1.0, 1.0)
@export var walked_color: Color = Color(1.0, 0.78, 0.2, 1.0)
@export_group("Shop choice")
## Clicking a Shop node asks which shop the train goes to. False = always the General Store, no popup.
@export var shop_choice_enabled: bool = true
@export var shop_choice_title: String = "CHOOSE A SHOP"
@export var shop_choice_general_label: String = "GENERAL STORE"
@export var shop_choice_armory_label: String = "ARMORY"
@export var shop_choice_magic_label: String = "MAGIC SHOP"
@export var shop_choice_magic_color: Color = Color(0.72, 0.45, 1.0)
@export var shop_choice_back_label: String = "BACK"
@export var shop_choice_button_size: Vector2 = Vector2(300.0, 96.0)
@export var shop_choice_general_color: Color = Color(0.35, 1.0, 0.55)
@export var shop_choice_armory_color: Color = Color(1.0, 0.66, 0.2)
@export var shop_choice_dim: float = 0.6

signal _shop_picked(scene: String)

# Run state, kept across scene changes. RunManager calls reset() when a run starts or ends.
static var graph: Dictionary = {}     # slot -> Kind
static var links: Array = []          # [from, to] pairs of the generated map
static var walked: Array = []         # links the train has driven
static var current: int = START_SLOT
static var visited: Dictionary = {}
static var used_scenes: Array[String] = []
static var last_scene: String = ""
## Dec 24: the car just picked for a mini boss (Elite) node, "" for any other node. A boss car picked this way (Kaiju on route 3) is only a
## mini boss: RunManager does not count its defeat as a cleared Boss Car and Ascension 25 does not queue a second boss fight for it.
static var mini_boss_scene: String = ""
static var floor_no: int = 1
static var _marked: Dictionary = {}   # right-click marked slots, kept for the whole run

static func reset() -> void:
	graph.clear()
	links.clear()
	walked.clear()
	visited.clear()
	_marked.clear()
	used_scenes.clear()
	mini_boss_scene = ""
	current = START_SLOT
	last_scene = ""
	floor_no = 1

var _smooth_cache: Dictionary = {}
var _tex: Dictionary = {}
var _alive: Dictionary = {}
var _reach: Array = []
var _sel: int = -1
var _hover: int = -1
var _busy: bool = false
var _font: Font
var _icon_mat: ShaderMaterial
var _world: Node2D
var _edge_layer: Node2D
var _node_layer: Node2D
var _icons: Node2D
var _icon_of: Dictionary = {}
var _train: Sprite2D
var _info: Label
var _trav_pts: PackedVector2Array
var _trav_cum: PackedFloat32Array
var _cam: Vector2 = Vector2.ZERO
var _free_cam: bool = false
var _zoom: float = -1.0 # runtime zoom, starts at map_zoom
var _fitted_once: bool = false
var _rmb_down: bool = false
var _rmb_moved: float = 0.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var rm := get_node_or_null("/root/RunManager")
	if rm != null and not bool(rm.get("run_active")):
		rm.call("start_new_run") # opened on its own (test): start a run so the cars it loads have one
	var fresh_map := false
	if graph.is_empty() or current == BOSS_SLOT:
		if current == BOSS_SLOT:
			floor_no += 1 # the boss fell: a fresh map for the next floor
			current = START_SLOT
			visited.clear()
			walked.clear()
			_marked.clear() # boss fell: marks end with the old map
		_generate()
		fresh_map = true
	_build_view()
	_refresh()
	if fresh_map:
		_show_route_banner()
	resized.connect(_fit)
	_fit.call_deferred()

# ---------------------------------------------------------------- map generation

func _pos(slot: int) -> Vector2:
	var c := MAP_SIZE * 0.5
	return c + ((_lay_pos[slot] as Vector2) - c) * station_scale + station_offset

var _gen_attempt: int = 0

func _generate() -> void:
	_gen_attempt = 0
	for attempt in 80:
		if _try_generate(attempt == 79):
			return
	push_warning("RouteMap: no layout met every rule")

func _try_generate(_force: bool) -> bool:
	var rng := RandomNumberGenerator.new()
	var rm_seed := get_node_or_null("/root/RunManager")
	if rm_seed != null:
		_gen_attempt += 1
		var seed_parts: Array = [int(rm_seed.get("run_seed")), int(rm_seed.get("cars_entered")), _gen_attempt]
		if floor_no > 1:
			seed_parts.append(floor_no) # every floor gets its own map for the same run seed
		rng.seed = hash(seed_parts)
		seed(rng.seed)
	else:
		rng.randomize()
	var kinds: Dictionary = {}
	var picked: Array = []
	var picked_keys: Dictionary = {}
	_pairs = [[], [], [], []]
	_skips = [[], [], [], []]
	for r in ROUTES:
		if not _assign_route(r, rng, kinds):
			return false
		_add_link(picked, picked_keys, START_SLOT, slots_at(r, 0)[0])
		for st in STAGES - 1:
			for u in slots_at(r, st):
				for v in slots_at(r, st + 1):
					_add_link(picked, picked_keys, u, v)
		for st in (_skips[r] as Array): # shortcut: the stations before and after a skippable station link directly
			for u in slots_at(r, int(st) - 1):
				for v in slots_at(r, int(st) + 1):
					_add_link(picked, picked_keys, u, v)
		for u in slots_at(r, STAGES - 1):
			_add_link(picked, picked_keys, u, BOSS_SLOT)
	kinds[BOSS_SLOT] = Kind.BOSS
	_build_layout(rng)
	graph = kinds
	links = picked
	walked = []
	return true

func _shuffled(a: Array, rng: RandomNumberGenerator) -> Array:
	var out := a.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t: Variant = out[i]
		out[i] = out[j]
		out[j] = t
	return out

## 3-4 (branch_count) stages of 1..MAX_BRANCH_STAGE that split into two stations, never two next to each other.
func _roll_pairs(rng: RandomNumberGenerator) -> Array:
	for _g in 100:
		var all: Array = _shuffled(range(1, MAX_BRANCH_STAGE + 1), rng)
		var c: Array = all.slice(0, rng.randi_range(branch_count.x, branch_count.y))
		c.sort()
		var ok := true
		for i in range(1, c.size()):
			if int(c[i]) - int(c[i - 1]) < 2:
				ok = false
		if ok:
			return c
	return [1, 4, 7]

## Rolls the branches, encounter mix and shortcuts of route r and writes the mix into kinds. Every path of the route must meet the quotas.
func _assign_route(r: int, rng: RandomNumberGenerator, kinds: Dictionary) -> bool:
	var t_hi := Ascension.treasure_cap(quota_treasure.y) # ascension 5: one treasure room per route
	var mixes: Array = [] # [enemy, elite, treasure, shop, mystery] adding up to STAGES
	for e in range(quota_enemy.x, quota_enemy.y + 1):
		for el in range(quota_elite.x, quota_elite.y + 1):
			for t in range(quota_treasure.x, mini(quota_treasure.y, t_hi) + 1):
				for sh in range(quota_shop.x, quota_shop.y + 1):
					var my := STAGES - e - el - t - sh
					if my >= quota_mystery.x and my <= quota_mystery.y:
						mixes.append([e, el, t, sh, my])
	if mixes.is_empty():
		return false
	for _try in 600:
		var pairs: Array = _roll_pairs(rng)
		var mix: Array = mixes[rng.randi() % mixes.size()]
		var pool: Array = []
		var kind_of: Array = [Kind.ENEMY, Kind.ELITE, Kind.TREASURE, Kind.SHOP, Kind.MYSTERY]
		for k in 5:
			for _n in int(mix[k]):
				pool.append(kind_of[k])
		pool.erase(Kind.ENEMY) # stage 0 is always an Enemy car
		var seq: Array = [Kind.ENEMY] + _shuffled(pool, rng)
		var ok := true
		for st in STAGES:
			var k: int = seq[st]
			if pairs.has(st) and k != Kind.ENEMY and k != Kind.MYSTERY:
				ok = false # a split stage only swaps Enemy / Mystery cars so every path keeps the mix
			if k == Kind.ELITE and st < elite_min_layer:
				ok = false
			if st > 0 and k == seq[st - 1] and (k == Kind.ELITE or k == Kind.TREASURE or k == Kind.SHOP):
				ok = false
		if not ok:
			continue
		var alt: Dictionary = {}
		for st in pairs:
			alt[st] = Kind.ENEMY if rng.randf() < 0.5 else Kind.MYSTERY
		if not _paths_ok(seq, alt, pairs, []):
			continue
		var cands: Array = []
		for st in range(1, STAGES - 1):
			if not pairs.has(st):
				cands.append(st)
		var skips: Array = []
		for c in _shuffled(cands, rng):
			if skips.size() < max_skips and rng.randf() < skip_chance and _paths_ok(seq, alt, pairs, skips + [c]):
				skips.append(c)
		_pairs[r] = pairs
		_skips[r] = skips
		for st in STAGES:
			var ids := slots_at(r, st)
			kinds[ids[0]] = seq[st]
			if ids.size() == 2:
				kinds[ids[1]] = alt[st]
		return true
	return false

## True when every path (each split stage taken either way, each skippable station jumped or not) meets min_encounters and the quotas.
func _paths_ok(seq: Array, alt: Dictionary, pairs: Array, skips: Array) -> bool:
	var t_hi := Ascension.treasure_cap(quota_treasure.y)
	for mask in 1 << pairs.size():
		for sm in 1 << skips.size():
			var n: Dictionary = {}
			var total := 0
			for st in STAGES:
				var si := skips.find(st)
				if si >= 0 and ((sm >> si) & 1) == 1:
					continue
				var k: int = seq[st]
				var bit := pairs.find(st)
				if bit >= 0 and ((mask >> bit) & 1) == 1:
					k = alt[st]
				n[k] = int(n.get(k, 0)) + 1
				total += 1
			if total < min_encounters:
				return false
			var e := int(n.get(Kind.ENEMY, 0))
			var m := int(n.get(Kind.MYSTERY, 0))
			var el := int(n.get(Kind.ELITE, 0))
			var t := int(n.get(Kind.TREASURE, 0))
			var sh := int(n.get(Kind.SHOP, 0))
			if e < quota_enemy.x or e > quota_enemy.y or m < quota_mystery.x or m > quota_mystery.y:
				return false
			if el < quota_elite.x or el > quota_elite.y or t < quota_treasure.x or t > t_hi or sh < quota_shop.x or sh > quota_shop.y:
				return false
	return true

## Big red-and-purple ROUTE 1 / ROUTE 2 / FINAL STOP title over the map when a new map appears (not in endless mode).
func _show_route_banner() -> void:
	if not banner_enabled or Ascension.endless:
		return
	var st := clampi(int(_rm_get("boss_cars_cleared", 0)), 0, 2)
	var lab := _make_label(banner_final_text if st >= 2 else "ROUTE %d" % (st + 1), banner_font_size)
	lab.add_theme_color_override("font_color", banner_fill)
	lab.add_theme_color_override("font_outline_color", banner_outline)
	lab.add_theme_constant_override("outline_size", int(banner_font_size * 0.16))
	lab.add_theme_color_override("font_shadow_color", Color(banner_outline, 0.65))
	lab.add_theme_constant_override("shadow_offset_y", int(banner_font_size * 0.06))
	lab.add_theme_constant_override("shadow_outline_size", int(banner_font_size * 0.2))
	lab.set_anchors_preset(Control.PRESET_FULL_RECT)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lab.modulate.a = 0.0
	add_child(lab)
	await get_tree().process_frame
	lab.pivot_offset = lab.size * 0.5
	lab.scale = Vector2(1.3, 1.3)
	var tw := create_tween()
	tw.tween_property(lab, "modulate:a", 1.0, banner_fade * 0.6)
	tw.parallel().tween_property(lab, "scale", Vector2.ONE, banner_fade).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(banner_hold)
	tw.tween_property(lab, "modulate:a", 0.0, banner_fade)
	tw.tween_callback(lab.queue_free)

func _add_link(picked: Array, keys: Dictionary, a: int, b: int) -> void:
	var key := a * 100 + b
	if not keys.has(key):
		keys[key] = true
		picked.append([a, b])

# ---------------------------------------------------------------- picking the car for a node

func _rm_get(prop: String, fallback: Variant) -> Variant:
	var rm := get_node_or_null("/root/RunManager")
	if rm == null:
		return fallback
	var v: Variant = rm.get(prop)
	return fallback if v == null else v

func _pick_from(pool: Array) -> String:
	var fresh: Array = []
	for p in pool:
		if (not no_repeat_per_run or not used_scenes.has(p)) and p != last_scene:
			fresh.append(p)
	if fresh.is_empty(): # every car of this kind was visited: allow them again (never the one we just left)
		for p in pool:
			used_scenes.erase(p)
			if p != last_scene:
				fresh.append(p)
	if fresh.is_empty():
		fresh = pool.duplicate()
	if fresh.is_empty():
		return ""
	var pick: String = fresh[randi() % fresh.size()]
	used_scenes.append(pick)
	last_scene = pick
	return pick

## Dec 24: a car is never picked twice in one run (any category; Jungle counts once even though it is an elite and an enemy). Only when
## every car of a pool has been used does that pool open up again. Off = the old behaviour is not available, cars may then repeat freely.
@export var no_repeat_per_run: bool = true
## Dec 24: endless mode ignores the three routes: enemy nodes draw from ALL enemy cars, mini boss nodes from ALL mini boss cars, mystery
## nodes from ALL mystery cars, boss nodes from ALL boss cars (any order, categories kept). Off = endless uses the old full lists only.
@export var endless_full_random: bool = true

## 0..2 = which route's lists apply (Boss Cars cleared this run); -1 = use the full lists (switch off, or endless mode).
func _route_stage() -> int:
	if not use_route_pools or Ascension.endless:
		return -1
	return clampi(int(_rm_get("boss_cars_cleared", 0)), 0, 2)

func _route_list(kind: String, full: Array) -> Array:
	var st := _route_stage()
	if st < 0:
		if Ascension.endless and endless_full_random:
			# Dec 24 endless: ignore the three routes, every car of this category from any route (jungle is both an elite and an enemy).
			var all: Array = []
			for lst in [full, route1_enemy if kind == "enemy" else (route1_elite if kind == "elite" else (route1_mystery if kind == "mystery" else route1_boss)), route2_enemy if kind == "enemy" else (route2_elite if kind == "elite" else (route2_mystery if kind == "mystery" else route2_boss)), route3_enemy if kind == "enemy" else (route3_elite if kind == "elite" else (route3_mystery if kind == "mystery" else route3_boss))]:
				for p in lst:
					if not all.has(p):
						all.append(p)
			return all
		return full
	return get("route%d_%s" % [st + 1, kind])

func _enemy_pool() -> Array:
	var pool: Array = []
	for p in _route_list("enemy", enemy_scenes):
		if ResourceLoader.exists(p) and not (bool(_rm_get("asylum_completed", false)) and p == _rm_get("asylum_first_visit_scene", "")):
			pool.append(p) # the Asylum arena leaves the Gremlin cars once it has been cleared
	return pool

func _boss_pool() -> Array:
	var pool: Array = []
	if Ascension.endless: # endless mode: every boss, the You fight included, can come up again
		for p in _route_list("boss", boss_scenes):
			if ResourceLoader.exists(p) and (p != _rm_get("asylum_return_boss_scene", "") or bool(_rm_get("asylum_completed", false))):
				pool.append(p)
		return pool
	if _route_stage() >= 0:
		for p in _route_list("boss", boss_scenes):
			if ResourceLoader.exists(p) and (p != _rm_get("asylum_return_boss_scene", "") or bool(_rm_get("asylum_completed", false))):
				pool.append(p)
		return pool
	# Dec 22: once final_boss_after_cars Boss Cars are cleared this run, the boss node is always the final boss; before that it never is.
	if final_boss_scene != "" and ResourceLoader.exists(final_boss_scene) and int(_rm_get("boss_cars_cleared", 0)) >= final_boss_after_cars:
		return [final_boss_scene]
	for p in boss_scenes:
		if p == final_boss_scene:
			continue
		if ResourceLoader.exists(p) and (p != _rm_get("asylum_return_boss_scene", "") or bool(_rm_get("asylum_completed", false))):
			pool.append(p)
	return pool

func _group_pool(group: Array) -> Array:
	var pool: Array = []
	for p in group:
		if ResourceLoader.exists(p):
			pool.append(p)
	return pool

func _roll_mystery() -> int:
	var treasure_w := 0.0 if Ascension.active(5) else mystery_treasure_chance # ascension 5: mystery nodes never become a treasure room
	var total := mystery_enemy_chance + mystery_elite_chance + mystery_shop_chance + treasure_w
	var r := randf() * maxf(total, 0.0001)
	if r < mystery_enemy_chance:
		return Kind.ENEMY
	r -= mystery_enemy_chance
	if r < mystery_elite_chance:
		return Kind.ELITE
	r -= mystery_elite_chance
	if r < mystery_shop_chance:
		return Kind.SHOP
	return Kind.TREASURE

## Ritual Room (ritual_car_1): only after the Wildgrass Car has been entered this run, once per visit, never twice in
## a row, and (ritual_room_needs_creature) only while the player still owns a creature to lay on the altar.
@export var ritual_room_enabled: bool = true
@export var ritual_room_needs_creature: bool = true
func _ritual_room_due() -> bool:
	if not ritual_room_enabled or not ResourceLoader.exists(RitualBlessing.RITUAL_SCENE) or last_scene == RitualBlessing.RITUAL_SCENE:
		return false
	if RitualBlessing.rooms_served >= RitualBlessing.wildgrass_visits:
		return false
	if not ritual_room_needs_creature:
		return true
	var relics := get_node_or_null("/root/Relics")
	var owned: Variant = relics.get("owned") if relics != null else null
	if owned is Array:
		for id in owned:
			if str(id).begins_with("creature_"):
				return true
	return false

func _scene_for(kind: int) -> String:
	mini_boss_scene = ""
	match kind:
		Kind.SHOP:
			return SHOP_SCENE
		Kind.TREASURE:
			return TREASURE_SCENE
		Kind.BOSS:
			return _pick_from(_boss_pool())
		Kind.ELITE:
			var elite := _pick_from(_group_pool(_route_list("elite", elite_scenes)))
			mini_boss_scene = elite
			return elite
		Kind.MYSTERY:
			if _ritual_room_due(): # the first Mystery node after a Wildgrass Car visit is the Ritual Room
				RitualBlessing.rooms_served += 1
				last_scene = RitualBlessing.RITUAL_SCENE
				return RitualBlessing.RITUAL_SCENE
			# Dec 24: 20% of Mystery nodes roll a normal Enemy car, and once every Mystery car of this route has been used the
			# remaining Mystery nodes are Enemy cars too, so Mystery cars never repeat.
			var fresh: Array = []
			for p in _group_pool(_route_list("mystery", mystery_scenes)):
				if (not no_repeat_per_run or not used_scenes.has(p)) and p != last_scene:
					fresh.append(p)
			var mrng := RandomNumberGenerator.new()
			mrng.seed = hash([int(_rm_get("run_seed", 0)), int(_rm_get("cars_entered", 0)), used_scenes.size(), floor_no])
			if fresh.is_empty() or mrng.randf() < mystery_enemy_roll_chance:
				return _pick_from(_enemy_pool())
			return _pick_from(fresh)
	return _pick_from(_enemy_pool())

# ---------------------------------------------------------------- view

func _read_image(path: String) -> Image:
	if ResourceLoader.exists(path):
		var t := load(path) as Texture2D
		if t != null:
			var im := t.get_image()
			if im != null:
				if im.is_compressed():
					im.decompress()
				return im
	return Image.load_from_file(path)

func _make_texture(path: String, crop: Rect2i, max_dim: int) -> Texture2D:
	var img := _read_image(path)
	if img == null or img.is_empty():
		return null
	if crop.size.x > 0:
		var r := crop.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		if r.size.x > 0 and r.size.y > 0:
			img = img.get_region(r)
	var s := float(max_dim) / float(maxi(img.get_width(), img.get_height()))
	if s < 1.0:
		img.resize(maxi(1, int(img.get_width() * s)), maxi(1, int(img.get_height() * s)), Image.INTERPOLATE_LANCZOS)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _build_view() -> void:
	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font
	var back := ColorRect.new()
	back.color = Color.BLACK
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	_world = Node2D.new()
	add_child(_world)
	var map_tex := _make_texture(MAP_PATH, Rect2i(), 4096)
	var bg := Sprite2D.new()
	bg.texture = map_tex
	bg.centered = false
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	bg.modulate = Color(map_brightness, map_brightness, map_brightness * 1.03, map_alpha)
	if map_tex != null:
		bg.scale = MAP_SIZE / map_tex.get_size()
	_world.add_child(bg)
	# Black icon backgrounds become transparent (brightness = opacity).
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nvoid fragment() {\n\tvec4 c = texture(TEXTURE, UV);\n\tfloat m = max(c.r, max(c.g, c.b));\n\tCOLOR = vec4(c.rgb, smoothstep(0.03, 0.3, m));\n}\n"
	_icon_mat = ShaderMaterial.new()
	_icon_mat.shader = sh
	for key in ICON_FILES.keys():
		var f: Array = ICON_FILES[key]
		_tex[key] = _make_texture(f[0], f[1], 384 if key != "train" else 640)
	_edge_layer = Node2D.new()
	_edge_layer.draw.connect(_draw_edges)
	_world.add_child(_edge_layer)
	_node_layer = Node2D.new()
	_node_layer.draw.connect(_draw_nodes)
	_world.add_child(_node_layer)
	_icons = Node2D.new()
	_world.add_child(_icons)
	for s in graph.keys():
		var kind: int = graph[s]
		var sp := Sprite2D.new()
		sp.texture = _tex.get(KIND_ICON[kind])
		sp.material = _icon_mat
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sp.position = _pos(s)
		if sp.texture != null:
			var tsz := sp.texture.get_size()
			var big := icon_size * (boss_scale if kind == Kind.BOSS else 1.0) * (1.0 if kind == Kind.BOSS else small_icon_scale)
			sp.scale = Vector2.ONE * (big / maxf(tsz.x, tsz.y))
		_icons.add_child(sp)
		_icon_of[s] = sp
	_train = Sprite2D.new()
	_train.texture = _tex.get("train")
	_train.material = _icon_mat
	_train.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if _train.texture != null:
		_train.scale = Vector2.ONE * (train_length / _train.texture.get_size().x) * small_icon_scale
		_train.offset = Vector2(0.0, -_train.texture.get_size().y * 0.28)
	_train.position = _pos(current)
	_world.add_child(_train)
	_build_legend()

func _build_legend() -> void:
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.02, 0.03, 0.05, 0.82)
	box.border_color = Color(0.85, 0.7, 0.4, 0.8)
	box.set_border_width_all(2)
	box.set_corner_radius_all(6)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", box)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	panel.add_child(row)
	var entries := [["enemy", "ENEMY"], ["elite", "ELITE"], ["mystery", "MYSTERY"], ["treasure", "TREASURE"], ["shop", "SHOP"], ["boss", "BOSS"], ["train", "YOU"]]
	for e in entries:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 6)
		var tr := TextureRect.new()
		tr.texture = _tex.get(e[0])
		tr.material = _icon_mat
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(76, 44) if e[0] == "train" else Vector2(44, 44)
		item.add_child(tr)
		var lab := _make_label(e[1], 22)
		item.add_child(lab)
		row.add_child(item)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_bottom = -14
	_info = _make_label("", 34)
	add_child(_info)
	_info.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	_info.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_info.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_info.offset_bottom = -92

func _make_label(text: String, size_px: int) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font != null:
		l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 8)
	return l

func _fit() -> void:
	if _zoom < 0.0:
		_zoom = map_zoom
	_zoom = clampf(_zoom, map_zoom_min, map_zoom_max)
	var s := minf(size.x / MAP_SIZE.x, size.y / MAP_SIZE.y) * _zoom
	_world.scale = Vector2(s, s)
	if _train != null and not _fitted_once:
		_cam = _train.position
		_fitted_once = true
	_apply_cam()

func _apply_cam() -> void:
	var s := _world.scale.x
	var half := size / (2.0 * s)
	_cam.x = clampf(_cam.x, half.x, MAP_SIZE.x - half.x) if half.x * 2.0 < MAP_SIZE.x else MAP_SIZE.x * 0.5
	_cam.y = clampf(_cam.y, half.y, MAP_SIZE.y - half.y) if half.y * 2.0 < MAP_SIZE.y else MAP_SIZE.y * 0.5
	_world.position = size * 0.5 - _cam * s

## Recomputes what can be picked and which stations are still on a possible route.
func _refresh() -> void:
	_reach.clear()
	for l in links:
		if l[0] == current:
			_reach.append(l[1])
	_reach.sort_custom(func(a: int, b: int) -> bool: return _pos(a).x < _pos(b).x)
	_alive.clear()
	var todo: Array = [current]
	while not todo.is_empty():
		var s: int = todo.pop_back()
		if _alive.has(s):
			continue
		_alive[s] = true
		for l in links:
			if l[0] == s:
				todo.append(l[1])
	_sel = 0 if not _reach.is_empty() else -1
	_hover = -1
	_update_info()
	for s in _icon_of.keys():
		var sp: Sprite2D = _icon_of[s]
		var dim := 1.0
		if visited.has(s):
			dim = 0.5
		elif not _alive.has(s):
			dim = 0.4
		sp.modulate = Color(dim, dim, dim, 1.0)

func _update_info() -> void:
	var s: int = _hover if _hover >= 0 else (_reach[_sel] if _sel >= 0 and _sel < _reach.size() else -1)
	if _info == null:
		return
	_info.text = "" if s < 0 else str(KIND_NAME[graph[s]])

func _process(_delta: float) -> void:
	if _train != null and (_busy or not _free_cam):
		_cam = _cam.lerp(_train.position, clampf(cam_follow_speed * _delta, 0.0, 1.0))
	_apply_cam()
	_edge_layer.queue_redraw()
	_node_layer.queue_redraw()
	var hl: int = _hover if _hover >= 0 else (_reach[_sel] if _sel >= 0 and _sel < _reach.size() else -1)
	for s in _icon_of.keys():
		var sp: Sprite2D = _icon_of[s]
		if sp.texture == null:
			continue
		var kind: int = graph[s]
		var tsz := sp.texture.get_size()
		var big := icon_size * (boss_scale if kind == Kind.BOSS else 1.0) * (1.0 if kind == Kind.BOSS else small_icon_scale)
		var want := (big / maxf(tsz.x, tsz.y)) * (1.15 if s == hl and not _busy else 1.0)
		sp.scale = sp.scale.lerp(Vector2.ONE * want, 0.25)

# ---------------------------------------------------------------- drawing

func _edge_pts(a: int, b: int) -> PackedVector2Array:
	var key := a * 100 + b
	if _smooth_cache.has(key):
		return _smooth_cache[key]
	var pts := PackedVector2Array()
	if _lay_poly.has(key):
		pts = _lay_poly[key]
		for _it in 2: # Chaikin corner cutting: the start links round the map edge become smooth curves
			if pts.size() < 3:
				break
			var out := PackedVector2Array()
			out.append(pts[0])
			for i in range(pts.size() - 1):
				out.append(pts[i].lerp(pts[i + 1], 0.25))
				out.append(pts[i].lerp(pts[i + 1], 0.75))
			out.append(pts[pts.size() - 1])
			pts = out
	else:
		pts.append(_pos(a))
		pts.append(_pos(b))
	_smooth_cache[key] = pts
	return pts

func _is_walked(l: Array) -> bool:
	for w in walked:
		if w[0] == l[0] and w[1] == l[1]:
			return true
	return false

func _draw_edges() -> void:
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 4.5)
	for pass_no in 3:
		for l in links:
			var is_walked := _is_walked(l)
			var is_reach: bool = l[0] == current and _reach.has(l[1])
			var live: bool = _alive.has(l[0]) and _alive.has(l[1])
			var tier := 2 if (is_reach or is_walked) else (1 if live else 0)
			if tier != pass_no:
				continue
			var pts := _edge_pts(l[0], l[1])
			_edge_layer.draw_polyline(pts, Color(0, 0, 0, 0.6 if tier > 0 else 0.35), 16.0, true)
			if is_walked:
				_edge_layer.draw_polyline(pts, walked_color, 8.0, true)
			elif is_reach:
				_edge_layer.draw_polyline(pts, Color(reach_color, 0.25 + 0.2 * pulse), 24.0, true)
				_edge_layer.draw_polyline(pts, reach_color, 9.0, true)
			elif live:
				_edge_layer.draw_polyline(pts, edge_color, 6.0, true)
			else:
				_edge_layer.draw_polyline(pts, Color(edge_color, 0.25), 5.0, true)
	# light along every possible route from the train to each marked station
	for m in _marked.keys():
		var fwd := {current: true}
		var back := {m: true}
		var grew := true
		while grew:
			grew = false
			for l in links:
				if fwd.has(l[0]) and not fwd.has(l[1]):
					fwd[l[1]] = true
					grew = true
				if back.has(l[1]) and not back.has(l[0]):
					back[l[0]] = true
					grew = true
		if not fwd.has(m):
			continue
		for l in links:
			if fwd.has(l[0]) and back.has(l[1]):
				var lp := _edge_pts(l[0], l[1])
				_edge_layer.draw_polyline(lp, Color(mark_color, path_light_alpha * (0.6 + 0.4 * pulse)), path_light_width, true)
				_edge_layer.draw_polyline(lp, Color(mark_color.lerp(Color.WHITE, 0.4), minf(1.0, path_light_alpha + 0.4)), path_light_width * 0.3, true)
	# the start station (Terminal Zero)
	var sp := _pos(START_SLOT)
	_edge_layer.draw_circle(sp, 20.0, Color(0, 0, 0, 0.7))
	_edge_layer.draw_arc(sp, 20.0, 0.0, TAU, 32, walked_color, 5.0, true)

func _draw_nodes() -> void:
	if _train != null:
		_node_layer.draw_circle(_train.position, _circle_r(Kind.ENEMY), Color(0, 0, 0, train_circle_alpha * circle_fade))
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 4.5)
	var hl: int = _hover if _hover >= 0 else (_reach[_sel] if _sel >= 0 and _sel < _reach.size() else -1)
	for s in graph.keys():
		var kind: int = graph[s]
		var p := _pos(s)
		var r := _circle_r(kind)
		var col: Color = KIND_COLOR[kind]
		var is_reach := _reach.has(s)
		var done := visited.has(s)
		var dim := 1.0 if (_alive.has(s) or done) else 0.4
		if _marked.has(s):
			_node_layer.draw_arc(p, r + 9.0, 0.0, TAU, 56, Color(mark_color, 0.25), 14.0, true)
			_node_layer.draw_arc(p, r + 9.0, 0.0, TAU, 56, mark_color, 6.0, true)
		_node_layer.draw_circle(p, r + 7.0, Color(0, 0, 0, (0.55 * dim + 0.1) * circle_fade))
		_node_layer.draw_circle(p, r, Color(0.03, 0.045, 0.07, 0.93 * circle_fade))
		var ring := Color(col.r * dim, col.g * dim, col.b * dim, 1.0)
		if done:
			ring = walked_color
		_node_layer.draw_arc(p, r, 0.0, TAU, 56, ring, 6.0, true)
		if is_reach and not _busy:
			_node_layer.draw_arc(p, r + 12.0 + pulse * 9.0, 0.0, TAU, 56, Color(col, 0.35 + 0.45 * pulse), 5.0, true)
			if s == hl:
				_node_layer.draw_arc(p, r + 6.0, 0.0, TAU, 56, Color.WHITE, 5.0, true)

# ---------------------------------------------------------------- input and travel

func _circle_r(kind: int) -> float:
	return icon_size * (boss_scale if kind == Kind.BOSS else small_icon_scale) * 0.5 * circle_padding


func _any_slot_at_mouse() -> int:
	var m := _world.get_local_mouse_position()
	for s in graph.keys():
		var kind: int = graph[s]
		if m.distance_to(_pos(s)) <= _circle_r(kind) * 1.15:
			return s
	return -1

func _slot_at_mouse() -> int:
	var m := _world.get_local_mouse_position()
	for s in _reach:
		var kind: int = graph[s]
		var r := _circle_r(kind) * 1.15
		if m.distance_to(_pos(s)) <= r:
			return s
	return -1

func _input(event: InputEvent) -> void:
	# right-click: hold + drag pans the map; a quick right-click on a node marks / unmarks it
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			_rmb_down = true
			_rmb_moved = 0.0
		else:
			_rmb_down = false
			if _rmb_moved < drag_click_threshold:
				var n := _any_slot_at_mouse()
				if n >= 0:
					if _marked.has(n):
						_marked.erase(n)
					else:
						_marked[n] = true
		return
	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		var base := minf(size.x / MAP_SIZE.x, size.y / MAP_SIZE.y)
		var s_old := _world.scale.x
		_zoom = clampf(_zoom * (zoom_step if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / zoom_step), map_zoom_min, map_zoom_max)
		var s_new := base * _zoom
		var mp: Vector2 = event.position
		var anchor := (mp - _world.position) / s_old
		_world.scale = Vector2(s_new, s_new)
		_cam = anchor - (mp - size * 0.5) / s_new
		if not _busy:
			_free_cam = true
		_apply_cam()
		return
	if event is InputEventMouseMotion and _rmb_down:
		_rmb_moved += (event.relative as Vector2).length()
		if _rmb_moved >= drag_click_threshold and not _busy:
			_free_cam = true
			_cam -= (event.relative as Vector2) / _world.scale.x
		return
	if _busy:
		return
	if event is InputEventMouseMotion:
		var h := _slot_at_mouse()
		if h != _hover:
			_hover = h
			if h >= 0:
				_sel = _reach.find(h)
			_update_info()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var s := _slot_at_mouse()
		if s >= 0:
			_go(s)
	elif not _reach.is_empty():
		if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up"):
			_hover = -1
			_sel = (_sel - 1 + _reach.size()) % _reach.size()
			_update_info()
		elif event.is_action_pressed("ui_right") or event.is_action_pressed("ui_down"):
			_hover = -1
			_sel = (_sel + 1) % _reach.size()
			_update_info()
		elif event.is_action_pressed("ui_accept"):
			var s2: int = _hover if _hover >= 0 else _reach[maxi(_sel, 0)]
			_go(s2)

func _go(slot: int) -> void:
	_busy = true
	_free_cam = false
	_hover = -1
	var kind: int = graph[slot]
	var shown_kind := kind
	var scene := _scene_for(shown_kind)
	if kind == Kind.SHOP and shop_choice_enabled and ResourceLoader.exists(ARMORY_SCENE):
		scene = await _choose_shop() # General Store or Armory ("" = backed out)
		if scene == "":
			_busy = false
			_update_info()
			return
	if scene == "":
		scene = _pick_from(_enemy_pool())
	last_scene = scene
	# drive along the track
	_trav_pts = _edge_pts(current, slot)
	_trav_cum = PackedFloat32Array([0.0])
	for i in range(1, _trav_pts.size()):
		_trav_cum.append(_trav_cum[i - 1] + _trav_pts[i].distance_to(_trav_pts[i - 1]))
	var total := _trav_cum[_trav_cum.size() - 1]
	var dur := clampf(total / train_speed, min_travel_time, max_travel_time)
	var tw := create_tween()
	tw.tween_method(_set_train.bind(total), 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	walked.append([current, slot])
	current = slot
	visited[slot] = true
	_refresh()
	if _info != null:
		_info.text = str(KIND_NAME[kind])
	await get_tree().create_timer(arrive_pause).timeout
	var rm := get_node_or_null("/root/RunManager")
	if rm != null and rm.has_method("enter_route_car") and bool(rm.call("enter_route_car", scene)):
		return
	get_tree().change_scene_to_file(scene)

## Popup over the map: "General Store", "Armory" or "Magic Shop" (or Back). Returns the chosen shop scene, "" when backed out.
func _choose_shop() -> String:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, shop_choice_dim)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var panel := PanelContainer.new()
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.03, 0.05, 0.08, 0.96)
	psb.border_color = reach_color
	psb.set_border_width_all(3)
	psb.set_corner_radius_all(10)
	psb.set_content_margin_all(28.0)
	psb.shadow_color = Color(reach_color.r, reach_color.g, reach_color.b, 0.35)
	psb.shadow_size = 18
	panel.add_theme_stylebox_override("panel", psb)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 22)
	panel.add_child(col)
	var title := _make_label(shop_choice_title, 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	col.add_child(row)
	var first: Button = null
	var opts: Array = [[shop_choice_general_label, SHOP_SCENE, shop_choice_general_color, shop_choice_button_size, 30], [shop_choice_armory_label, ARMORY_SCENE, shop_choice_armory_color, shop_choice_button_size, 30]]
	if ResourceLoader.exists(MAGIC_SCENE):
		opts.append([shop_choice_magic_label, MAGIC_SCENE, shop_choice_magic_color, shop_choice_button_size, 30])
	opts.append([shop_choice_back_label, "", Color(0.7, 0.75, 0.8), Vector2(0.0, 44.0), 20])
	for opt in opts:
		var b := Button.new()
		b.text = str(opt[0])
		b.custom_minimum_size = opt[3]
		var c: Color = opt[2]
		for st in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(c.r, c.g, c.b, 0.12 if st == "normal" else 0.3)
			sb.border_color = c if st != "normal" else Color(c.r, c.g, c.b, 0.6)
			sb.set_border_width_all(3 if st != "normal" else 2)
			sb.set_corner_radius_all(8)
			b.add_theme_stylebox_override(st, sb)
		if _font != null:
			b.add_theme_font_override("font", _font)
		b.add_theme_font_size_override("font_size", int(opt[4]))
		for fc in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
			b.add_theme_color_override(fc, c.lightened(0.35))
		b.add_theme_color_override("font_outline_color", Color.BLACK)
		b.add_theme_constant_override("outline_size", 6)
		b.pressed.connect(func() -> void: _shop_picked.emit(str(opt[1])))
		if str(opt[1]) == "":
			col.add_child(b)
		else:
			row.add_child(b)
			if first == null:
				first = b
	first.grab_focus.call_deferred()
	var picked: String = await _shop_picked
	dim.queue_free()
	return picked

func _point_at(dist: float) -> Vector2:
	var total := _trav_cum[_trav_cum.size() - 1]
	dist = clampf(dist, 0.0, total)
	for i in range(1, _trav_cum.size()):
		if dist <= _trav_cum[i]:
			var seg := _trav_cum[i] - _trav_cum[i - 1]
			var f := 0.0 if seg <= 0.0001 else (dist - _trav_cum[i - 1]) / seg
			return _trav_pts[i - 1].lerp(_trav_pts[i], f)
	return _trav_pts[_trav_pts.size() - 1]

func _set_train(t: float, total: float) -> void:
	var d := t * total
	_train.position = _point_at(d)
	var dir := _point_at(d + 30.0) - _point_at(d - 30.0)
	if dir.length() > 0.01:
		var ang := dir.angle()
		if absf(ang) > PI * 0.5:
			_train.flip_h = true
			_train.rotation = ang + PI
		else:
			_train.flip_h = false
			_train.rotation = ang
