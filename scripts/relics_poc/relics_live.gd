extends Node
## Totems in the live game (autoload "Totems"). It puts the totem system of scripts/relics_poc/ into every train car of a
## run without editing the cars:
##   - each car gets its own totem manager (relics_poc_boss.gd) with the Totem Bar; the totems Space Nomad owns are kept
##     here and installed again in the next car. They are cleared in the hub (a new run starts empty).
##   - defeating a boss drops totems of that boss's own set (boss_script_sets). Sets in excluded_boss_sets never drop
##     and are hidden from the rack and the manifest (Bark Sentinel: its car does not exist).
##   - clearing a car without a boss can drop one of the 16 regular totems (car_clear_relic_chance).
##   - Laser Light Blade hits arrive through Elements.blade_hit_landed, damage to Space Nomad through
##     PlayerHealth.damage_filter. Reach, slash speed and the wider cleave are applied to the car's own blade_* values
##     while a totem changes them, and put back when the car is left.
## The elemental rules themselves, the cars, the shop and the Inventory are not changed.
## Turn everything off with relics_live_enabled = false. The Totem Lab (relics_poc_test.tscn) keeps its own manager.

const RelicDefs := preload("res://scripts/relics_poc/relic_defs.gd")
const Ascension := preload("res://scripts/ascension.gd")
const RelicFx := preload("res://scripts/relics_poc/relic_fx.gd")
const ManagerScript := preload("res://scripts/relics_poc/relics_poc_boss.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const BladeWall := preload("res://scripts/blade_wall.gd")
const BladeSfx := preload("res://scripts/blade_sfx.gd")
const VisualAttachments := preload("res://scripts/relics_poc/relic_visual_attachments.gd")
const RelicBarUI := preload("res://scripts/relics_poc/relic_bar_ui.gd")

@export_group("Totems Live")
## Master switch for totems in the real game.
@export var relics_live_enabled: bool = true
## Boss sets that never drop and are hidden from the rack and the manifest.
@export var excluded_boss_sets: PackedStringArray = ["bark_sentinel"]
## Boss script file -> boss set id (relic_defs.gd BOSSES). A boss is any blade target running one of these scripts.
@export var boss_script_sets: Dictionary = {
	"reactor_boss.gd": "surge",
	"frost_boss.gd": "lord_of_snow",
	"conductor_boss.gd": "cindermaw",
	"knight_boss.gd": "black_knight",
	"asylum_demon_boss.gd": "undead_demon",
	"mutant_boss.gd": "mutant_zombie",
	"pirate_boss.gd": "pirate_captain",
	"abominable_snowman_boss.gd": "yeti",
	"techno_angler_boss.gd": "techno_angler",
	"kaiju_boss.gd": "ikazuron", # Kaiju Car: no totem set of its own; listed so totems cannot push, pull or stun it
}
## Totems a defeated boss drops (random ones of its set that are not owned yet).
@export var boss_relics_per_kill: int = 1
## Chance that clearing every enemy of a car without a boss drops one regular totem not owned yet (0 = never).
@export_range(0.0, 1.0, 0.01) var car_clear_relic_chance: float = 0.20
## Dec 22: the car-clear drop only starts once this many Boss Cars (Conductors) are slain this run (1 = after the first; 0 = from the start).
@export var car_clear_relic_min_boss_cars: int = 1
## Bosses take totem damage, but totems cannot pull, shove, slow or stun them.
@export var bosses_immune_to_relic_control: bool = true
## Scenes (file name contains one of these) where totems are cleared: the run is over or has not started.
@export var reset_scene_keywords: PackedStringArray = ["hub", "main", "character_select"]
## Scenes that run their own totem manager, left alone.
@export var own_manager_scene_keywords: PackedStringArray = ["relics_poc_test"]
## How far from Space Nomad a dropped totem lands, toward the boss it came from.
@export var drop_distance: float = 2.2
## A hit on Space Nomad with no enemy this close counts as an environmental hazard (Survival Pelt, Rubble-Runner).
@export var hit_source_guess_range: float = 6.0
## Blade cleave half-angle of the cars (their SLASH_HALF_ANGLE_DEG); the wider-arc totems add their band outside it.
@export var blade_half_angle_degrees: float = 70.0

## Totem ids owned in this run, in pickup order (regular and boss totems).
var owned: Array[String] = []
var manager: Node
var _run_state: Dictionary = {}
var _scene: Node
var _slash_owner: Node
var _base_reach: float = 0.0
var _base_cooldown: float = 0.0
var _base_anim: float = 0.0
var _has_anim: bool = false
var _last_slash_msec: int = 0
var _bosses: Dictionary = {} # boss instance id -> {node, set, pos}
var _boss_poll: float = 0.0
var _car_has_boss: bool = false
var _syncing: bool = false

func _ready() -> void:
	process_priority = 90 # before the car's manager (100), after the car and its enemies
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var el := get_node_or_null("/root/Elements")
	if el != null and el.has_signal("blade_hit_landed"):
		el.connect("blade_hit_landed", _on_blade_hit)
	PlayerHealth.damage_filter = _filter_damage
	# the totems Space Nomad owns, shown on the character (worn on body sockets or floating around it)
	var visuals := Node.new()
	visuals.name = "RelicVisualAttachments"
	visuals.set_script(VisualAttachments)
	add_child(visuals)
	# the Techno-Angler's five totems (Fishing Car) listen on their own node
	var angler := Node.new()
	angler.name = "TechnoAnglerTotems"
	angler.set_script(load("res://scripts/relics_poc/techno_angler_totems.gd"))
	add_child(angler)
	# the Wildgrass Car's creature totems (summoned once per car) run on their own node
	var creatures := Node.new()
	creatures.name = "WildgrassCreatureTotems"
	creatures.set_script(load("res://scripts/relics_poc/wildgrass_creature_totems.gd"))
	add_child(creatures)

func _exit_tree() -> void:
	PlayerHealth.damage_filter = Callable()

func has_relic(id: String) -> bool:
	return owned.has(id)

## Gives a totem outside of a drop (debug / future shop use). Returns false if it is owned or its set is excluded.
func grant(id: String) -> bool:
	if not _droppable(id):
		return false
	if _mgr() != null:
		return bool(manager.call("add_relic", id))
	owned.append(id)
	return true

func clear_run() -> void:
	owned.clear()
	_run_state.clear()
	if _mgr() != null:
		_syncing = true
		manager.call("clear_relics")
		_syncing = false

func _mgr() -> Node:
	return manager if manager != null and is_instance_valid(manager) and manager.is_inside_tree() else null

func _droppable(id: String) -> bool:
	if not RelicDefs.exists(id) or owned.has(id):
		return false
	return not RelicDefs.is_boss(id) or not excluded_boss_sets.has(str(RelicDefs.get_def(id).get("boss", "")))

# ---------------------------------------------------------------- one manager per car

func _process(delta: float) -> void:
	if manager != null and is_instance_valid(manager) and Ascension.run_level >= 23:
		manager.set("max_relic_slots", Ascension.totem_cap(16)) # ascension 23: fewer max totems
	var scene := get_tree().current_scene
	if scene != _scene:
		_scene = scene
		_enter_scene(scene)
	var mgr := _mgr()
	if mgr == null:
		return
	if bool(mgr.get("relics_poc_enabled")) != relics_live_enabled:
		mgr.set("relics_poc_enabled", relics_live_enabled)
	_tick_blade(mgr)
	_boss_poll -= delta
	if _boss_poll <= 0.0:
		_boss_poll = 0.5
		_find_bosses()
	for id in _bosses:
		var rec: Dictionary = _bosses[id]
		if is_instance_valid(rec["node"]):
			rec["pos"] = (rec["node"] as Node3D).global_position

func _enter_scene(scene: Node) -> void:
	manager = null
	_slash_owner = null
	_bosses.clear()
	_car_has_boss = false
	_boss_poll = 0.0
	if scene == null:
		return
	var file := scene.scene_file_path.get_file().get_basename()
	for k in reset_scene_keywords:
		if file == k or file.begins_with(k + "_") or file.ends_with("_" + k):
			owned.clear()
			_run_state.clear()
			_add_empty_totem_boxes(scene)
			return
	for k in own_manager_scene_keywords:
		if file.contains(k):
			return
	if "relics" in scene and scene.get("relics") is Node: # a scene that brought its own totem manager (the Totem Lab)
		return
	var player := scene.find_child("Player", true, false) as Node3D
	if player == null or not (scene is Node3D):
		return
	var mgr: Node = ManagerScript.new()
	mgr.name = "Relics"
	mgr.set("relics_poc_enabled", relics_live_enabled)
	mgr.set("hidden_boss_sets", excluded_boss_sets)
	mgr.set("manifest_subtitle", "DEFEAT A BOSS TO CLAIM ONE OF ITS TOTEMS")
	mgr.set("cache_scan_recursive", true)
	if bosses_immune_to_relic_control:
		mgr.set("control_immune_scripts", PackedStringArray(boss_script_sets.keys()))
	mgr.call("setup", scene, player)
	scene.add_child(mgr)
	manager = mgr
	# the totems of this run, without a second round of pickup toasts
	_syncing = true
	var toast: bool = mgr.get("show_pickup_toast")
	mgr.set("show_pickup_toast", false)
	for id in owned:
		mgr.call("add_relic", id)
	mgr.set("show_pickup_toast", toast)
	mgr.call("import_run_state", _run_state)
	mgr.call("notify_car_entered")
	_syncing = false
	mgr.connect("relic_added", _on_relic_added)
	mgr.connect("relic_removed", _on_relic_removed)
	mgr.connect("relics_cleared", _on_relics_cleared)
	mgr.connect("car_cleared", _on_car_cleared)
	mgr.connect("tree_exiting", _on_manager_leaving.bind(mgr))
	_bind_blade(scene)

## The hub (and the title scenes) have no totem manager, but the inventory shows the same Totems box with the empty
## Totem Bar and the empty Boss Totems box as in the cars.
func _add_empty_totem_boxes(scene: Node) -> void:
	var player := scene.find_child("Player", true, false)
	if player == null:
		return
	var bar: CanvasLayer = RelicBarUI.new()
	bar.name = "RelicBarUI"
	bar.set("hub_player", player)
	scene.add_child(bar)

func _on_relic_added(id: String, _slot: int) -> void:
	if not _syncing and not owned.has(id):
		owned.append(id)

func _on_relic_removed(id: String, _slot: int) -> void:
	if not _syncing:
		owned.erase(id)

func _on_relics_cleared() -> void:
	if not _syncing:
		owned.clear()

func _on_manager_leaving(mgr: Node) -> void:
	if mgr == manager:
		_run_state = mgr.call("export_run_state")
		_restore_blade()

# ---------------------------------------------------------------- Laser Light Blade (the car's own blade_* values)

func _bind_blade(scene: Node) -> void:
	_slash_owner = null
	var found: Node = scene if "next_slash_time_msec" in scene else null
	if found == null:
		for n in scene.find_children("*", "", true, false):
			if n.get_script() != null and "next_slash_time_msec" in n and "blade_reach" in n:
				found = n
				break
	if found == null or not ("blade_reach" in found) or not ("blade_attack_cooldown" in found):
		return
	_slash_owner = found
	_base_reach = float(found.get("blade_reach"))
	_base_cooldown = float(found.get("blade_attack_cooldown"))
	_has_anim = "blade_anim_speed" in found
	_base_anim = float(found.get("blade_anim_speed")) if _has_anim else 1.0
	_last_slash_msec = int(found.get("next_slash_time_msec"))

func _restore_blade() -> void:
	if _slash_owner != null and is_instance_valid(_slash_owner):
		_slash_owner.set("blade_reach", _base_reach)
		_slash_owner.set("blade_attack_cooldown", _base_cooldown)
		if _has_anim:
			_slash_owner.set("blade_anim_speed", _base_anim)
	_slash_owner = null

func _tick_blade(mgr: Node) -> void:
	if _slash_owner == null or not is_instance_valid(_slash_owner):
		return
	var on: bool = relics_live_enabled
	var mult := maxf(float(mgr.call("attack_speed_multiplier")), 0.1) if on else 1.0
	var reach := _base_reach + (float(mgr.call("melee_reach_bonus")) if on else 0.0)
	_slash_owner.set("blade_reach", reach)
	_slash_owner.set("blade_attack_cooldown", _base_cooldown / mult)
	if _has_anim:
		_slash_owner.set("blade_anim_speed", _base_anim * mult)
	var next := int(_slash_owner.get("next_slash_time_msec"))
	if next > _last_slash_msec and on: # a swing started since the last frame
		var dmg = _slash_owner.get("blade_damage")
		mgr.call("notify_swing", reach, float(dmg) if (dmg is float or dmg is int) else 1.0)
		var extra := float(mgr.call("melee_arc_bonus_degrees"))
		if extra > 0.0:
			var delay = _slash_owner.get("blade_hit_delay")
			var wait := (float(delay) if (delay is float or delay is int) else 0.14) / maxf(_base_anim * mult, 0.05)
			get_tree().create_timer(maxf(wait, 0.01), false).timeout.connect(_wide_arc.bind(_slash_owner, extra, reach))
	_last_slash_msec = next

## The cars' own hit test, for the band just outside their cleave half-angle (Glacial Halberd, Abyssal Greataxe).
func _wide_arc(car: Node, extra_deg: float, reach: float) -> void:
	var mgr := _mgr()
	if mgr == null or car != _slash_owner or not is_instance_valid(car) or not (car is Node3D):
		return
	var player := mgr.get("player") as Node3D
	if player == null or not is_instance_valid(player) or not player.has_method("get_facing_direction"):
		return
	var facing: Vector3 = player.call("get_facing_direction")
	var origin := player.global_position + Vector3(0.0, 1.0, 0.0)
	var inner := cos(deg_to_rad(blade_half_angle_degrees))
	var outer := cos(deg_to_rad(minf(blade_half_angle_degrees + extra_deg, 180.0)))
	var dmg = car.get("blade_damage")
	var hit_any := false
	for n in get_tree().get_nodes_in_group("blade_target"):
		var t := n as Node3D
		if t == null or t.get("alive") != true or not t.has_method("get_hit_center") or not t.has_method("take_hit"):
			continue
		var to: Vector3 = (t.call("get_hit_center") as Vector3) - origin
		if absf(to.y) > 1.8:
			continue
		var flat := Vector3(to.x, 0.0, to.z)
		var dist := flat.length()
		if dist <= 0.9 or dist - 0.4 > reach:
			continue
		var d := flat.normalized().dot(facing)
		if d >= inner or d < outer or BladeWall.blocked(car as Node3D, player, origin, t):
			continue
		Elements.blade_hit(t, float(dmg) if (dmg is float or dmg is int) else 1.0)
		hit_any = true
	if hit_any:
		BladeSfx.play_hit_marker(car)

## Every Laser Light Blade hit of the game ends here (Elements.blade_hit_landed): the on-hit totems fire.
func _on_blade_hit(target: Node, damage: float) -> void:
	var mgr := _mgr()
	if mgr == null or not relics_live_enabled or not (target is Node3D) or not is_instance_valid(target):
		return
	var before := damage
	var hp = target.get("hp")
	if hp is float or hp is int:
		before = float(hp) + damage
	var trk = mgr.get("_trk")
	if trk is Dictionary and (trk as Dictionary).has(target.get_instance_id()):
		before = float(((trk as Dictionary)[target.get_instance_id()] as Dictionary)["hp"]) # HP at the end of the last frame
	mgr.set("hit_hp_before", before)
	mgr.call("notify_melee_hit", target, damage)

# ---------------------------------------------------------------- damage to Space Nomad (PlayerHealth.damage_filter)

## Called by PlayerHealth.damage before a hit is applied. Returns the damage to apply (0 = the hit is cancelled).
func _filter_damage(amount: float) -> float:
	var mgr := _mgr()
	if mgr == null or not relics_live_enabled or mgr.get("direct_damage") == true:
		return amount
	var player := mgr.get("player") as Node3D
	if player == null or not is_instance_valid(player):
		return amount
	var source := mgr.call("nearest_enemy", player.global_position + Vector3(0.0, 1.0, 0.0), hit_source_guess_range) as Node3D
	var out: float = float(mgr.call("player_hit_incoming", source, amount)) if source != null else float(mgr.call("hazard_incoming", amount))
	if out > 0.0 and not PlayerHealth.is_invulnerable():
		var body := player as CharacterBody3D
		_after_hit.call_deferred(mgr, source, PlayerHealth.current_health(), body.velocity if body != null else Vector3.ZERO)
	return out

func _after_hit(mgr: Node, source: Node3D, hp_before: float, vel_before: Vector3) -> void:
	if not is_instance_valid(mgr):
		return
	var body := mgr.get("player") as CharacterBody3D
	if body != null and is_instance_valid(body) and bool(mgr.call("knockback_immune")):
		body.velocity = vel_before # the shove of the hit is undone
	if PlayerHealth.current_health() < hp_before and mgr.has_method("notify_player_damaged"): # Hunting Totem
		mgr.call("notify_player_damaged", hp_before - PlayerHealth.current_health())
	if source != null and is_instance_valid(source):
		mgr.call("player_hit_resolved", source, hp_before - PlayerHealth.current_health())

# ---------------------------------------------------------------- drops

func _find_bosses() -> void:
	for n in get_tree().get_nodes_in_group("blade_target"):
		var id := n.get_instance_id()
		if _bosses.has(id) or not (n is Node3D):
			continue
		var scr := n.get_script() as Script
		if scr == null or not boss_script_sets.has(scr.resource_path.get_file()):
			continue
		_car_has_boss = true
		_bosses[id] = {"node": n, "set": str(boss_script_sets[scr.resource_path.get_file()]), "pos": (n as Node3D).global_position}
		if n.has_signal("defeated"):
			n.connect("defeated", _on_boss_defeated.bind(id))

func _on_boss_defeated(_boss: Variant, id: int) -> void:
	if not _bosses.has(id):
		return
	var rec: Dictionary = _bosses[id]
	_bosses.erase(id)
	var mgr := _mgr()
	if mgr == null or not relics_live_enabled or excluded_boss_sets.has(str(rec["set"])):
		return
	if Ascension.active(24) and randf() >= Ascension.boss_totem_drop_chance: # ascension 24: bosses drop totems less often
		return
	var pool: Array[String] = []
	for rid in RelicDefs.boss_set(str(rec["set"])):
		if _droppable(rid):
			pool.append(rid)
	pool.shuffle()
	var boss := RelicDefs.boss_def(str(rec["set"]))
	var count := boss_relics_per_kill
	var bn = rec["node"]
	if is_instance_valid(bn) and bn.get("relic_drop_count") != null: # a boss can ask for its own count (pirate_boss.gd)
		count = int(bn.get("relic_drop_count"))
	for i in mini(count, pool.size()):
		_drop(mgr, pool[i], rec["pos"], i, pool.size() if i == 0 else 0)
	if not pool.is_empty() and not boss.is_empty():
		var player := mgr.get("player") as Node3D
		RelicFx.float_text(_scene, player.global_position + Vector3(0.0, 2.3, 0.0), "%s // BOSS TOTEM DROPPED" % str(boss["name"]), boss["color"], 30)

func _on_car_cleared() -> void:
	var mgr := _mgr()
	if mgr == null or not relics_live_enabled or _car_has_boss:
		return
	var rm := get_node_or_null("/root/RunManager")
	if rm != null and int(rm.get("boss_cars_cleared")) < car_clear_relic_min_boss_cars:
		return
	if randf() >= car_clear_relic_chance:
		return
	var have := 0
	var pool: Array[String] = []
	for rid in RelicDefs.ids():
		if owned.has(rid):
			have += 1
		else:
			pool.append(rid)
	if pool.is_empty() or have >= int(mgr.get("max_relic_slots")):
		return
	var player := mgr.get("player") as Node3D
	var ahead: Vector3 = player.call("get_facing_direction") if player.has_method("get_facing_direction") else Vector3.FORWARD
	_drop(mgr, pool[randi() % pool.size()], player.global_position + ahead * 6.0, 0, 0)
	RelicFx.float_text(_scene, player.global_position + Vector3(0.0, 2.3, 0.0), "CAR CLEARED // TOTEM DROPPED", RelicDefs.CYAN, 28)

## Treasure chest hook: drops one random unowned regular totem next to the player (the chest car rolls the chance, chest_relic_chance).
func drop_chest_relic(from: Vector3) -> void:
	var mgr := _mgr()
	if mgr == null or not relics_live_enabled:
		return
	var pool: Array[String] = []
	for rid in RelicDefs.ids():
		if not owned.has(rid):
			pool.append(rid)
	if pool.is_empty() or owned.size() >= int(mgr.get("max_relic_slots")):
		return
	var player := mgr.get("player") as Node3D
	_drop(mgr, pool[randi() % pool.size()], from, 0, 0)
	RelicFx.float_text(_scene, player.global_position + Vector3(0.0, 2.3, 0.0), "CHEST // TOTEM DROPPED", RelicDefs.CYAN, 28)

## Lands a totem pickup on the floor next to Space Nomad, on the side `from` is on (a boss can fall where nobody can walk).
func _drop(mgr: Node, id: String, from: Vector3, index: int, _left: int) -> void:
	var player := mgr.get("player") as Node3D
	var host := mgr.get("host") as Node3D
	if player == null or host == null:
		return
	var feet := player.global_position
	var dir := from - feet
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.01 else Vector3.FORWARD
	dir = dir.rotated(Vector3.UP, deg_to_rad(38.0) * float(index))
	var spot := feet + dir * minf(drop_distance, maxf((from - feet).length(), drop_distance))
	var floor_y := float(mgr.call("_floor_y", spot + Vector3(0.0, 1.2, 0.0), feet.y - 100.0))
	if absf(floor_y - feet.y) > 1.2: # no floor there (a pit, a wall): at Space Nomad's feet instead
		spot = feet
		floor_y = feet.y
	spot.y = floor_y
	var p := mgr.call("spawn_pickup", id, host.to_local(spot)) as Node3D
	if p != null:
		RelicFx.burst(host, spot + Vector3(0.0, 0.8, 0.0), RelicDefs.color_of(id), 26, 4.5, -3.0, 0.6, 0.09)
