extends Node
## TOTEMS POC: proof-of-concept Totem System (TOTEMS // TECHNO COMBAT & UTILITY AUGMENTS concept sheet).
##
## PROOF OF CONCEPT ONLY. Nothing in the live game creates this node: it is not an autoload, no car, shop, loot table or
## drop spawns totems, and `relics_poc_enabled` is false by default. The only scene that uses it is the sandbox
## res://scenes/relics_poc_test.tscn (scripts/relics_poc/relics_poc_test_car.gd), which adds one RelicsPoc node, switches it
## on and feeds it the hooks below. It only READS live systems (Over Charge, Data Chips balance, Elements) or calls their
## existing public functions (enemy take_hit, Elements.chill_target / poison_target, PlayerHealth.damage).
##
## How a totem works here (Slay the Spire style):
##   pickup (relic_pickup.gd)  ->  add_relic(id)  ->  next open Totems Slot (relic_bar_ui.gd)  ->  its hooks go live.
## Event hooks (the "trigger" field in relic_defs.gd):
##   timer           _process counts each timed totem's cooldown and calls _fire_<id>()
##   melee_hit       notify_melee_hit(target, damage) calls _hit_<id>(target, damage) for every owned on-hit totem
##   overcharge_max  polled from PlayerOvercharge.fraction() -> Pocket Buckshot
##   first_enemy     polled once per car (notify_car_entered() re-arms it) -> Vines
##   passive         melee_reach_bonus() (Proto Arm), credit_multiplier() (Cyborg Statue), aoe_scale() (Gasoline)
##
## Wiring it into a car later (NOT done yet, on purpose) takes four calls from the car script:
##   totems.notify_car_entered()                         when the car starts
##   blade_reach + totems.melee_reach_bonus()            as the slash reach
##   totems.melee_swing_begin() / melee_swing_end()      around the slash hit test (or notify_melee_hit per target)
## See relics_poc_test_car.gd for exactly that, done by overriding car_base functions instead of editing them.
##
## The 45 boss totems (nine boss sets of five) live in relics_poc_boss.gd, which extends this script and adds its own
## hooks. They are kept in `boss_owned` and a separate boss rack, so they never use the 16 Totem Bar slots.

signal relic_added(id: String, slot: int)
signal relic_removed(id: String, slot: int)
signal relics_cleared
signal relic_triggered(id: String)
signal enabled_changed(on: bool)

const RelicDefs := preload("res://scripts/relics_poc/relic_defs.gd")
const RelicFx := preload("res://scripts/relics_poc/relic_fx.gd")
const RelicProjectile := preload("res://scripts/relics_poc/relic_projectile.gd")
const RelicFuelPool := preload("res://scripts/relics_poc/relic_fuel_pool.gd")
const RelicPickup := preload("res://scripts/relics_poc/relic_pickup.gd")
const RelicBarUI := preload("res://scripts/relics_poc/relic_bar_ui.gd")
const PlayerOvercharge := preload("res://scripts/player_overcharge.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const DataChips := preload("res://scripts/data_chips.gd")

@export_group("Totems POC")
## Master switch. OFF by default: no totem can be picked up, nothing triggers and the Totem Bar is hidden.
@export var relics_poc_enabled: bool = false:
	set(value):
		if relics_poc_enabled == value:
			return
		relics_poc_enabled = value
		enabled_changed.emit(value)
## Slots in the Totem Bar (one totem per slot, filled in pickup order).
## Scales every damage-dealing totem hit on enemies (0.5 = half). Healing, stamina, shields and the Skull-Mask execute are not scaled.
@export var relic_damage_multiplier: float = 0.5
@export var max_relic_slots: int = 16
## Slots in the separate Boss Totem rack (9 bosses x 5). Boss totems never use up the 16 Totem Bar slots.
@export var max_boss_relic_slots: int = 45
## Base period (seconds) of the timed totems. Frost Crown pulses exactly this often; the other timed totems use it times
## their own *_interval_scale below.
@export var relic_timer_interval: float = 6.0
## A ready timed totem with nothing to aim at looks for a target again after this many seconds (its timer stays off the HUD meanwhile).
@export var timer_retry_seconds: float = 0.2
## Seconds before Pocket Buckshot can fire again after a blast.
@export var pocket_buckshot_cooldown: float = 3.0
## Cyborg Statue: Data Chips gained are multiplied by this (1.5 = +50%).
@export var cyborg_statue_credit_multiplier: float = 1.5
## Proto Arm: metres added to the Laser Light Blade's reach.
@export var proto_arm_reach_bonus: float = 1.2
## Test harness: drops the next totem of the sheet as a pickup in front of Space Nomad.
@export var poc_test_spawn_key: String = "T"
## Test harness: switches relics_poc_enabled on / off.
@export var poc_toggle_key: String = "F9"
## Test harness: installs every totem at once / empties the bar.
@export var poc_grant_all_key: String = "G"
@export var poc_clear_key: String = "H"
## The harness keys above only work while this is on (the sandbox scene turns it on).
@export var poc_debug_keys_enabled: bool = false
@export var show_relic_bar: bool = true
## Also show the game's own left-side item pop-up when a totem is installed (uses ItemPickupPopup.show_item, unchanged).
@export var show_pickup_toast: bool = true
## How far the auto-firing totems look for a target (metres).
@export var relic_target_range: float = 14.0
## blade_target scripts the totems never aim at (props that are not enemies).
@export var relic_ignore_scripts: PackedStringArray = ["mystery_box.gd", "treasure_mimic.gd", "jungle_spore.gd"]
## Enemies running one of these scripts (the live game lists its bosses here) take totem damage but cannot be pulled,
## shoved, slowed or stunned by a totem, so a scripted boss fight is never knocked off its rails.
@export var control_immune_scripts: PackedStringArray = []
## Boss sets (relic_defs.gd BOSSES ids) left out of the boss rack and the manifest pages.
@export var hidden_boss_sets: PackedStringArray = []
## Small line under the manifest titles.
@export var manifest_subtitle: String = "PROOF OF CONCEPT: NOT DROPPED BY BOSSES YET"

@export_group("01 Lasso")
@export var lasso_interval_scale: float = 1.0
@export var lasso_range: float = 12.0
@export var lasso_pull_speed: float = 16.0
## The roped enemy is dragged until it is this close to Space Nomad.
@export var lasso_stop_distance: float = 2.2
@export var lasso_stun_duration: float = 1.6
@export var lasso_impact_damage: float = 1.0

@export_group("02 Ice")
## Chill stacks per blade hit (Elements.chill_target: slow + blue frost; enough stacks freeze, as with any Chill).
@export var ice_chill_stacks: int = 1

@export_group("03 Fire")
@export var fire_dot_damage: float = 0.5
@export var fire_dot_tick: float = 0.5
@export var fire_dot_duration: float = 4.0

@export_group("04 Corrosive")
@export var corrosive_dot_damage: float = 0.35
@export var corrosive_dot_tick: float = 0.4
@export var corrosive_dot_duration: float = 6.0

@export_group("05 Gasoline")
## "Expanded radius": every totem blast / pulse / beam radius is multiplied by this while Gasoline is installed.
@export var gasoline_radius_multiplier: float = 1.4
@export var gasoline_pool_radius: float = 1.8
## Seconds between spills (a blade hit spills fuel under the struck enemy).
@export var gasoline_spill_cooldown: float = 2.5
## Seconds an unlit pool stays on the floor.
@export var gasoline_pool_lifetime: float = 14.0
@export var gasoline_burn_duration: float = 5.0
@export var gasoline_burn_tick: float = 0.5
@export var gasoline_enemy_dot: float = 0.7
## Damage per tick to Space Nomad while standing in burning fuel.
@export var gasoline_player_dot: float = 4.0
@export var gasoline_player_tick: float = 1.0

@export_group("06 Water Cannon")
@export var water_cannon_interval_scale: float = 0.7
@export var water_cannon_range: float = 9.0
@export var water_cannon_cone_degrees: float = 24.0
@export var water_cannon_damage: float = 1.0
@export var water_cannon_knockback: float = 9.0
## Car names containing one of these count as a frozen / cryo biome (as does a car whose element is Frozen).
@export var frozen_biome_keywords: PackedStringArray = ["cryo", "frost", "frozen", "snow"]

@export_group("07 Pocket Buckshot")
@export var buckshot_pellet_count: int = 8
@export var buckshot_spread_degrees: float = 30.0
@export var buckshot_pellet_damage: float = 0.6
@export var buckshot_pellet_speed: float = 34.0
@export var buckshot_range: float = 11.0
@export var buckshot_knockback: float = 5.0

@export_group("08 Volleyball")
## (unused since the kill-trigger rework; the cooldown is volleyball_cooldown below)
@export var volleyball_interval_scale: float = 1.5
## The orb only appears when an enemy is killed, and despawns after this many touches (floor or enemy), even mid-air.
@export var volleyball_max_touches: int = 3
## Seconds before a new orb can be summoned, counted from the moment the previous one despawns.
@export var volleyball_cooldown: float = 4.0
@export var volleyball_base_damage: float = 0.5
## Extra impact damage per second the orb has been airborne.
@export var volleyball_damage_per_air_second: float = 1.6
@export var volleyball_max_damage: float = 8.0
## Flight time of each hop between targets (longer hops = more airtime = harder hits).
@export var volleyball_hop_time: float = 1.15
@export var volleyball_gravity: float = 14.0
@export var volleyball_lifetime: float = 8.0
## Share of the airtime charge kept when the orb touches the floor.
@export_range(0.0, 1.0, 0.05) var volleyball_floor_keep: float = 0.5

@export_group("09 Frost Crown")
@export var frost_crown_radius: float = 5.0
@export var frost_crown_damage: float = 0.5
@export var frost_crown_chill_stacks: int = 2

@export_group("10 Vines")
@export var vines_sight_range: float = 13.0
## Movement kept while snared (0.4 = 40% speed).
@export_range(0.05, 1.0, 0.05) var vines_slow_factor: float = 0.4
@export var vines_slow_duration: float = 6.0
## Base of the Poison tick (goes through Elements.poison_target, so the game's own Poison rules apply).
@export var vines_poison_damage: float = 1.0

@export_group("13 Shovel")
@export var shovel_bounce_speed: float = 9.0
@export var shovel_bounce_up: float = 5.5

@export_group("14 Raygun")
@export var raygun_interval_scale: float = 1.2
@export var raygun_range: float = 13.0
## Radius the beam swells to.
@export var raygun_beam_radius: float = 1.3
@export var raygun_expand_time: float = 0.5
@export var raygun_damage: float = 2.5

@export_group("15 Throwing Knife")
## Seconds between knives ("launched rapidly").
@export var throwing_knife_interval: float = 0.45
@export var throwing_knife_damage: float = 0.4
@export var throwing_knife_speed: float = 24.0
@export var throwing_knife_range: float = 11.0

@export_group("16 Throwing Axe")
@export var throwing_axe_interval_scale: float = 0.6
@export var throwing_axe_damage: float = 1.6
@export var throwing_axe_speed: float = 14.0
@export var throwing_axe_bounces: int = 5
@export var throwing_axe_lifetime: float = 5.0

@export_group("17 Hunting Totem")
## Over Charge regained at once each time Space Nomad takes damage (Woods Car reward).
@export var hunting_totem_overcharge_restore: float = 40.0

## Totem ids in slot order.
var owned: Array[String] = []
## Boss totems installed (relic_defs.gd BOSS_RELICS). Kept apart from `owned`, which is the 16-slot Totem Bar.
var boss_owned: Array[String] = []
## HP the struck enemy had just before the blade hit that notify_melee_hit is reporting.
var hit_hp_before: float = 0.0
var player: Node3D
## Scene node every totem effect is parented to.
var host: Node3D
## Sandbox override: treat this car as a frozen / cryo biome (Water Cannon freezes solid).
var force_frozen_biome: bool = false

var _cd: Dictionary = {}
var _status: Dictionary = {} # enemy instance id -> status record (slow / stun / push / DoTs / vine wrap)
var _bar: CanvasLayer
var _spawn_cursor: int = 0
var _oc_armed: bool = true
var _buckshot_ready_msec: int = 0
var _vines_used: bool = false
var _vines_poll: float = 0.0
var _chip_last: int = 0
var _chip_carry: float = 0.0
var _gas_ready_msec: int = 0
var _shovel_ready_msec: int = 0
var _swing_hp: Dictionary = {}

func setup(host_node: Node3D, player_node: Node3D) -> void:
	host = host_node
	player = player_node

func _ready() -> void:
	process_priority = 100 # after the enemies have moved this frame (slow / stun correct their step)
	if host == null:
		host = get_parent() as Node3D
	if player == null and host != null:
		player = host.get_node_or_null("Player") as Node3D
	_chip_last = DataChips.balance
	if show_relic_bar:
		_bar = RelicBarUI.new()
		_bar.name = "RelicBarUI"
		_bar.set("manager", self)
		add_child(_bar)

# ---------------------------------------------------------------- inventory of totems

func has_relic(id: String) -> bool:
	return relics_poc_enabled and (owned.has(id) or boss_owned.has(id))

## Every installed totem: the Totem Bar first, then the boss rack.
func all_owned() -> Array[String]:
	var out := owned.duplicate()
	out.append_array(boss_owned)
	return out

## Installs a totem into the next open Totems Slot (a boss totem goes to its own place in the boss rack).
## Returns false if it was refused (see refusal_reason).
func add_relic(id: String) -> bool:
	if not relics_poc_enabled or not RelicDefs.exists(id) or owned.has(id) or boss_owned.has(id):
		return false
	var boss := RelicDefs.is_boss(id)
	if (boss and boss_owned.size() >= max_boss_relic_slots) or (not boss and owned.size() >= max_relic_slots):
		return false
	var slot := 0
	if boss:
		boss_owned.append(id)
		slot = RelicDefs.boss_slot_index(id)
	else:
		owned.append(id)
		slot = owned.size() - 1
	_cd[id] = 1.2 # a beat before a new timed totem first fires
	_chip_last = DataChips.balance
	if id == "pocket_buckshot":
		_oc_armed = true
	var def := RelicDefs.get_def(id)
	_on_relic_installed(id)
	relic_added.emit(id, slot)
	if show_pickup_toast:
		var toast := get_node_or_null("/root/ItemPickupPopup")
		if toast != null and toast.has_method("show_item"):
			toast.call("show_item", {"name": "%s // %s" % ["BOSS TOTEM" if boss else "TOTEM", str(def["name"])], "icon_path": RelicDefs.icon_path(id)})
	return true

func remove_relic(id: String) -> void:
	var slot := owned.find(id)
	if slot >= 0:
		owned.remove_at(slot)
	elif boss_owned.has(id):
		boss_owned.erase(id)
		slot = RelicDefs.boss_slot_index(id)
	else:
		return
	_cd.erase(id)
	_on_relic_uninstalled(id)
	relic_removed.emit(id, slot)

func clear_relics() -> void:
	var had := all_owned()
	owned.clear()
	boss_owned.clear()
	_cd.clear()
	for id in had:
		_on_relic_uninstalled(id)
	relics_cleared.emit()

## Installs everything: the 16 totems and all 45 boss totems.
func grant_all() -> void:
	for id in RelicDefs.all_ids():
		add_relic(id)

## Hooks for totems that change a value while installed (relics_poc_boss.gd overrides them).
func _on_relic_installed(_id: String) -> void:
	pass

func _on_relic_uninstalled(_id: String) -> void:
	pass

## Called after every Damage Over Time tick the totem status table deals (relics_poc_boss.gd: Cinder Injector).
func _on_dot_tick(_target: Node3D, _kind: String) -> void:
	pass

## Why add_relic(id) would say no right now.
func refusal_reason(id: String) -> String:
	if not relics_poc_enabled:
		return "TOTEMS OFFLINE"
	if owned.has(id) or boss_owned.has(id):
		return "ALREADY INSTALLED"
	if RelicDefs.is_boss(id):
		if boss_owned.size() >= max_boss_relic_slots:
			return "BOSS RACK FULL"
	elif owned.size() >= max_relic_slots:
		return "TOTEM BAR FULL"
	return "UNKNOWN TOTEM"

## Spawns a totem pickup at a floor position (the only way totems enter the world, and only the sandbox calls it).
func spawn_pickup(id: String, pos: Vector3) -> Node3D:
	if host == null or not RelicDefs.exists(id):
		return null
	var p: Node3D = RelicPickup.new()
	p.set("relic_id", id)
	p.set("manager", self)
	p.set("player", player)
	p.name = "RelicPickup_%s" % id
	p.position = pos
	host.add_child(p)
	return p

## Test harness: drops the next totem not yet installed in front of Space Nomad.
func spawn_next_test_relic() -> void:
	if player == null:
		return
	var ids := RelicDefs.all_ids()
	for i in ids.size():
		var id: String = ids[(_spawn_cursor + i) % ids.size()]
		if owned.has(id) or boss_owned.has(id) or (host != null and host.has_node("RelicPickup_%s" % id)):
			continue
		_spawn_cursor = (_spawn_cursor + i + 1) % ids.size()
		var pos := player.global_position + _facing() * 2.4
		pos.y = _floor_y(pos + Vector3(0.0, 1.0, 0.0), player.global_position.y)
		spawn_pickup(id, pos)
		return
	RelicFx.float_text(host, _chest() + Vector3(0.0, 1.2, 0.0), "ALL TOTEMS OUT", RelicDefs.CYAN)

# ---------------------------------------------------------------- passive values

## Proto Arm: extra blade reach in metres (0 without it).
func melee_reach_bonus() -> float:
	return proto_arm_reach_bonus if has_relic("proto_arm") else 0.0

## Cyborg Statue: multiplier for Data Chip income (1 without it). Shops can also apply it to sale prices.
func credit_multiplier() -> float:
	return maxf(cyborg_statue_credit_multiplier, 1.0) if has_relic("cyborg_statue") else 1.0

## Gasoline: multiplier for every totem blast / pulse / beam radius (1 without it).
func aoe_scale() -> float:
	return maxf(gasoline_radius_multiplier, 1.0) if has_relic("gasoline") else 1.0

func is_frozen_biome() -> bool:
	if force_frozen_biome:
		return true
	if not is_inside_tree() or get_tree().current_scene == null:
		return false
	var key := get_tree().current_scene.scene_file_path.get_file().get_basename().to_lower()
	if str(Elements.car_elements.get(key, "")) == Elements.frozen_element:
		return true
	for word in frozen_biome_keywords:
		if key.contains(word):
			return true
	return false

## 0 = ready, 1 = just fired (drives the slot's cooldown sweep).
func cooldown_fraction(id: String) -> float:
	if id == "pocket_buckshot":
		var left := float(_buckshot_ready_msec - Time.get_ticks_msec()) / 1000.0
		return clampf(left / maxf(pocket_buckshot_cooldown, 0.01), 0.0, 1.0)
	if id == "vines":
		return 1.0 if _vines_used else 0.0
	var total := _interval(id)
	if total <= 0.0 or not _cd.has(id) or id == "throwing_knife":
		return 0.0
	return clampf(float(_cd[id]) / total, 0.0, 1.0)

func _interval(id: String) -> float:
	match id:
		"lasso": return relic_timer_interval * lasso_interval_scale
		"water_cannon": return relic_timer_interval * water_cannon_interval_scale
		"volleyball": return volleyball_cooldown
		"frost_crown": return relic_timer_interval
		"raygun": return relic_timer_interval * raygun_interval_scale
		"throwing_axe": return relic_timer_interval * throwing_axe_interval_scale
		"throwing_knife": return throwing_knife_interval
	return 0.0

# ---------------------------------------------------------------- hooks other code calls

## Space Nomad just lost HP (relics_live.gd calls this after a hit lands). Hunting Totem: Over Charge comes back at once.
func notify_player_damaged(_amount: float) -> void:
	if not has_relic("hunting_totem") or hunting_totem_overcharge_restore <= 0.0:
		return
	PlayerOvercharge.restore(hunting_totem_overcharge_restore)
	relic_triggered.emit("hunting_totem")
	if host != null and player != null and is_instance_valid(player):
		RelicFx.float_text(host, _chest() + Vector3(0.0, 1.3, 0.0), "+%d OVER CHARGE" % int(round(hunting_totem_overcharge_restore)), RelicDefs.color_of("hunting_totem"), 24)

## A new car / fight started: once-per-car totems (Vines) arm again.
func notify_car_entered() -> void:
	_vines_used = false
	_vines_poll = 0.0

## Call just before the car resolves a blade swing ...
func melee_swing_begin() -> void:
	_swing_hp.clear()
	if not relics_poc_enabled or (owned.is_empty() and boss_owned.is_empty()):
		return
	for e in get_enemies():
		var en := e as Node3D
		var hp = en.get("hp")
		_swing_hp[en.get_instance_id()] = {"node": en, "hp": float(hp) if (hp is float or hp is int) else 0.0}

## ... and right after it: every enemy that lost HP (or died) in between was struck by the blade.
func melee_swing_end() -> void:
	for id in _swing_hp:
		var rec: Dictionary = _swing_hp[id]
		var n = rec["node"]
		if not is_instance_valid(n):
			continue
		var en := n as Node3D
		var hp = en.get("hp")
		var now_hp := float(hp) if (hp is float or hp is int) else 0.0
		if en.get("alive") != true or now_hp < float(rec["hp"]) - 0.0001:
			hit_hp_before = float(rec["hp"])
			notify_melee_hit(en, float(rec["hp"]) - now_hp)
	_swing_hp.clear()

## The Laser Light Blade struck `target`: fires every owned on-hit totem.
func notify_melee_hit(target: Node3D, damage: float) -> void:
	if not relics_poc_enabled or target == null or not is_instance_valid(target):
		return
	# A hit from a Fire weapon, or any hit while the Fire totem is installed, is a Fire attack: it lights spilled fuel.
	if owned.has("fire") or Elements.starting_weapon_element == Elements.ELEMENT_FIRE:
		notify_fire_attack(target.global_position)
	for id in all_owned():
		if str(RelicDefs.get_def(id).get("trigger", "")) != "melee_hit":
			continue
		if bool(call("_hit_" + id, target, damage)):
			relic_triggered.emit(id)

## A Fire attack landed at `pos`: any fuel pool there ignites.
func notify_fire_attack(pos: Vector3) -> void:
	if not is_inside_tree():
		return
	for p in get_tree().get_nodes_in_group("relic_fuel_pool"):
		if bool(p.call("contains", pos, 0.7)):
			p.call("ignite")

# ---------------------------------------------------------------- harness keys

func _key(event: InputEventKey, key_name: String) -> bool:
	var code := OS.find_keycode_from_string(key_name)
	return code != KEY_NONE and (event.keycode == code or event.physical_keycode == code)

func _unhandled_input(event: InputEvent) -> void:
	if not poc_debug_keys_enabled or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var ev := event as InputEventKey
	if _key(ev, poc_toggle_key):
		relics_poc_enabled = not relics_poc_enabled
		RelicFx.float_text(host, _chest() + Vector3(0.0, 1.2, 0.0), "TOTEMS POC %s" % ("ONLINE" if relics_poc_enabled else "OFFLINE"), RelicDefs.CYAN if relics_poc_enabled else RelicDefs.MAGENTA, 30)
	elif not relics_poc_enabled:
		return
	elif _key(ev, poc_test_spawn_key):
		spawn_next_test_relic()
	elif _key(ev, poc_grant_all_key):
		grant_all()
	elif _key(ev, poc_clear_key):
		clear_relics()

# ---------------------------------------------------------------- frame loop

func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player) or host == null:
		return
	_tick_status(delta)
	if not relics_poc_enabled or PlayerHealth.is_dead:
		_chip_last = DataChips.balance
		return
	_tick_timers(delta)
	_poll_overcharge()
	_poll_first_enemy(delta)
	_poll_chips()

func _tick_timers(delta: float) -> void:
	for id in all_owned():
		if str(RelicDefs.get_def(id).get("trigger", "")) != "timer":
			continue
		if id == "volleyball":
			_tick_volleyball(delta)
			continue
		var left := float(_cd.get(id, 0.0))
		if left < 0.0: # ready, nothing to aim at last look: wait timer_retry_seconds, no countdown shown
			left = minf(left + delta, 0.0)
			if left < 0.0:
				_cd[id] = left
				continue
		else:
			left -= delta
		if left <= 0.0:
			if bool(call("_fire_" + id)):
				left = maxf(_interval(id), 0.05)
				if id != "throwing_knife":
					relic_triggered.emit(id)
			else:
				left = -maxf(timer_retry_seconds, 0.02) # nothing to aim at: stay ready (negative = no timer on the HUD), look again shortly
		_cd[id] = left

# ---------------------------------------------------------------- targeting / damage helpers (also used by projectiles)

func get_enemies() -> Array:
	var out: Array = []
	if not is_inside_tree():
		return out
	for n in get_tree().get_nodes_in_group("blade_target"):
		var t := n as Node3D
		if t == null or t.get("alive") != true or not t.has_method("take_hit") or not t.has_method("get_hit_center"):
			continue
		var scr := t.get_script() as Script
		if scr != null and relic_ignore_scripts.has(scr.resource_path.get_file()):
			continue
		out.append(t)
	return out

func _alive(t: Variant) -> bool:
	return t != null and is_instance_valid(t) and t.get("alive") == true

func _center(t: Node3D) -> Vector3:
	return t.call("get_hit_center") as Vector3

func nearest_enemy(pos: Vector3, max_range: float, exclude: Array = [], need_los: bool = false) -> Node3D:
	var best: Node3D = null
	var best_d := max_range
	for e in get_enemies():
		var en := e as Node3D
		if exclude.has(en):
			continue
		var c := _center(en)
		var d := c.distance_to(pos)
		if d < best_d and (not need_los or has_los(pos, c)):
			best = en
			best_d = d
	return best

## True when no wall stands between two points.
func has_los(a: Vector3, b: Vector3) -> bool:
	if host == null or host.get_world_3d() == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(a, b)
	if player is CollisionObject3D:
		q.exclude = [(player as CollisionObject3D).get_rid()]
	var hit := host.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or (hit["position"] as Vector3).distance_to(b) < 0.8

func _floor_y(from: Vector3, fallback: float) -> float:
	if host == null or host.get_world_3d() == null:
		return fallback
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -6.0, 0.0))
	if player is CollisionObject3D:
		q.exclude = [(player as CollisionObject3D).get_rid()]
	var hit := host.get_world_3d().direct_space_state.intersect_ray(q)
	return fallback if hit.is_empty() else (hit["position"] as Vector3).y

## Totem damage: goes through the enemy's own take_hit (hit flash, death, Data Chips). `element` uses the game's existing
## multiplier table read-only (Elements.get_multiplier), so e.g. burning hurts Earth enemies 1.5x.
func deal_damage(target: Node3D, amount: float, element: String = "", _relic_id: String = "") -> void:
	if not _alive(target) or amount <= 0.0:
		return
	var mult := 1.0
	if element != "":
		mult = Elements.get_multiplier(element, Elements.get_enemy_element(target))
	if _relic_id == "volleyball":
		_vb_touches += 1
		_vb_resync = true
	target.call("take_hit", amount * mult * relic_damage_multiplier)

func _chest() -> Vector3:
	return player.global_position + Vector3(0.0, 1.15, 0.0)

func _facing() -> Vector3:
	if player.has_method("get_facing_direction"):
		return player.call("get_facing_direction") as Vector3
	var f := -player.global_transform.basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD

# ---------------------------------------------------------------- enemy status: slow / stun / push / DoT

func _st(target: Node3D) -> Dictionary:
	var id := target.get_instance_id()
	if not _status.has(id):
		_status[id] = {"node": target, "last": target.global_position, "slow": 1.0, "slow_until": 0, "stunned": false,
			"stun_until": 0, "push": Vector3.ZERO, "dots": {}, "wrap": null}
	return _status[id]

## True for an enemy totems may hurt but not move, slow or stun (control_immune_scripts).
func control_immune(target: Node) -> bool:
	if control_immune_scripts.is_empty() or target == null:
		return false
	var scr := target.get_script() as Script
	return scr != null and control_immune_scripts.has(scr.resource_path.get_file())

## Moves an enemy (lasso pull, knockback) and keeps it on its own walkable ground.
func shift_enemy(target: Node3D, offset: Vector3) -> void:
	if not _alive(target) or control_immune(target):
		return
	target.global_position += offset
	if target.has_method("_clamp_field"):
		target.call("_clamp_field")
	_st(target)["last"] = target.global_position

## Knockback impulse (m/s, dies away quickly).
func push_enemy(target: Node3D, impulse: Vector3) -> void:
	if not _alive(target) or control_immune(target):
		return
	var st := _st(target)
	st["push"] = (st["push"] as Vector3) + impulse

## Slows an enemy without touching its move_speed: part of each frame's own step is handed back.
func slow_enemy(target: Node3D, factor: float, duration: float) -> void:
	if not _alive(target) or control_immune(target):
		return
	var st := _st(target)
	st["slow"] = clampf(factor, 0.0, 1.0)
	st["slow_until"] = Time.get_ticks_msec() + int(duration * 1000.0)

## Stuns an enemy: its own processing is paused (it can still be hit), like the game's Freeze does.
func stun_enemy(target: Node3D, duration: float) -> void:
	if not _alive(target) or control_immune(target):
		return
	var st := _st(target)
	st["stunned"] = true
	st["stun_until"] = maxi(int(st["stun_until"]), Time.get_ticks_msec() + int(duration * 1000.0))

## Damage Over Time. kind "burn" (flames) or "acid" (neon-green drips). A new application refreshes the timer, no stacking.
func apply_dot(target: Node3D, kind: String, dmg: float, tick: float, duration: float, element: String, col: Color) -> void:
	if not _alive(target):
		return
	var dots: Dictionary = _st(target)["dots"]
	var until := Time.get_ticks_msec() + int(duration * 1000.0)
	if dots.has(kind):
		dots[kind]["until"] = until
		return
	dots[kind] = {"until": until, "t": maxf(tick, 0.05), "tick": maxf(tick, 0.05), "dmg": dmg, "element": element, "color": col,
		"fx": RelicFx.status_particles(host, kind)}
	RelicFx.float_text(host, _center(target) + Vector3(0.0, 1.0, 0.0), "BURNING" if kind == "burn" else "CORRODING", col, 26)

func _free_status_fx(st: Dictionary) -> void:
	var dots: Dictionary = st["dots"]
	for kind in dots:
		var fx = dots[kind]["fx"]
		if fx != null and is_instance_valid(fx):
			(fx as CPUParticles3D).emitting = false
			get_tree().create_timer(1.2).timeout.connect((fx as Node).queue_free)
	dots.clear()
	var wrap = st["wrap"]
	if wrap != null and is_instance_valid(wrap):
		(wrap as Node).queue_free()
	st["wrap"] = null

func _tick_status(delta: float) -> void:
	var now := Time.get_ticks_msec()
	for id in _status.keys():
		var st: Dictionary = _status[id]
		var n = st["node"]
		if not is_instance_valid(n) or n.get("alive") != true:
			_free_status_fx(st)
			_status.erase(id)
			continue
		var t := n as Node3D
		var busy := false
		if bool(st["stunned"]):
			if now >= int(st["stun_until"]):
				st["stunned"] = false
				if not Elements.is_frozen(t): # a Freeze that started meanwhile keeps its own lock
					t.set_process(true)
					t.set_physics_process(true)
			else:
				busy = true
				t.set_process(false)
				t.set_physics_process(false)
		if now < int(st["slow_until"]):
			busy = true
			var last: Vector3 = st["last"]
			var moved := t.global_position - last
			if moved.length_squared() > 0.0000001 and moved.length() < 3.0:
				t.global_position = last + moved * float(st["slow"])
		var push: Vector3 = st["push"]
		if push.length_squared() > 0.02:
			busy = true
			t.global_position += push * delta
			if t.has_method("_clamp_field"):
				t.call("_clamp_field")
			st["push"] = push * maxf(1.0 - 7.0 * delta, 0.0)
		st["last"] = t.global_position
		var center := _center(t)
		var dots: Dictionary = st["dots"]
		for kind in dots.keys():
			busy = true
			var d: Dictionary = dots[kind]
			var fx = d["fx"]
			if fx != null and is_instance_valid(fx):
				(fx as Node3D).global_position = center
			d["t"] = float(d["t"]) - delta
			if float(d["t"]) <= 0.0:
				d["t"] = float(d["t"]) + float(d["tick"])
				deal_damage(t, float(d["dmg"]), str(d["element"]))
				_on_dot_tick(t, str(kind))
				if kind == "burn":
					notify_fire_attack(t.global_position) # a burning enemy lights any fuel it stands in
				if not _alive(t):
					break
			if now >= int(d["until"]):
				if fx != null and is_instance_valid(fx):
					(fx as CPUParticles3D).emitting = false
					get_tree().create_timer(1.2).timeout.connect((fx as Node).queue_free)
				dots.erase(kind)
		var wrap = st["wrap"]
		if wrap != null and is_instance_valid(wrap):
			if now < int(st["slow_until"]):
				(wrap as Node3D).global_position = center
				(wrap as Node3D).rotation.y += delta * 0.8
			else:
				(wrap as Node).queue_free()
				st["wrap"] = null
		if not busy and _alive(t):
			_status.erase(id)

# ---------------------------------------------------------------- polled triggers

## Pocket Buckshot: fires on the moment Over Charge fills to max (armed again once it has been spent).
func _poll_overcharge() -> void:
	var full := PlayerOvercharge.fraction() >= 0.999
	if not full:
		_oc_armed = true
		return
	if not _oc_armed or not owned.has("pocket_buckshot") or Time.get_ticks_msec() < _buckshot_ready_msec:
		return
	_oc_armed = false
	_buckshot_ready_msec = Time.get_ticks_msec() + int(pocket_buckshot_cooldown * 1000.0)
	_fire_pocket_buckshot()
	relic_triggered.emit("pocket_buckshot")

## Vines: the first enemy Space Nomad has a clear line to after entering the car.
func _poll_first_enemy(delta: float) -> void:
	if _vines_used or not owned.has("vines"):
		return
	_vines_poll -= delta
	if _vines_poll > 0.0:
		return
	_vines_poll = 0.2
	var t := nearest_enemy(_chest(), vines_sight_range, [], true)
	if t == null:
		return
	_vines_used = true
	_run_vines(t)
	relic_triggered.emit("vines")

## Cyborg Statue: watches the Data Chips balance (read-only hook) and tops every gain up to the multiplier.
func _poll_chips() -> void:
	var bal := DataChips.balance
	if bal > _chip_last and credit_multiplier() > 1.0001:
		_chip_carry += float(bal - _chip_last) * (credit_multiplier() - 1.0)
		var bonus := int(floor(_chip_carry + 0.0001))
		if bonus > 0:
			_chip_carry -= float(bonus)
			DataChips.add(bonus)
			bal += bonus
			RelicFx.float_text(host, _chest() + Vector3(0.0, 1.3, 0.0), "+%d DATA CHIPS // TOTEM BONUS" % bonus, RelicDefs.color_of("cyborg_statue"), 24)
			_on_chip_bonus()
	_chip_last = bal

## Which totem lights up for a Data Chips bonus (relics_poc_boss.gd adds the Corsair's Monocle).
func _on_chip_bonus() -> void:
	if owned.has("cyborg_statue"):
		relic_triggered.emit("cyborg_statue")

# ---------------------------------------------------------------- 01 LASSO

func _fire_lasso() -> bool:
	var t := nearest_enemy(_chest(), lasso_range, [], true)
	if t == null:
		return false
	_run_lasso(t)
	return true

func _run_lasso(t: Node3D) -> void:
	var col := RelicDefs.color_of("lasso")
	var mat := RelicFx.ribbon_material(Color(0.8, 1.0, 1.0), col, 26.0)
	var rope := RelicFx.ribbon_new(host, mat)
	var loop := RelicFx.lasso_loop(host, col)
	var elapsed := 0.0
	var throw_time := 0.2
	while elapsed < throw_time and _alive(t): # the loop flies out
		await get_tree().process_frame
		if not is_instance_valid(rope) or not _alive(t):
			break
		elapsed += get_process_delta_time()
		var k := clampf(elapsed / throw_time, 0.0, 1.0)
		var tip := _chest().lerp(_center(t), k)
		RelicFx.ribbon_set(rope, RelicFx.curve_points(_chest(), tip, 0.5 * (1.0 - k) + 0.1), 0.07)
		loop.global_position = tip
		loop.scale = Vector3.ONE * (0.4 + 0.6 * k)
	var pulled := 0.0
	while _alive(t) and is_instance_valid(rope) and pulled < 1.6: # cinched: reel it in
		await get_tree().process_frame
		if not _alive(t) or not is_instance_valid(rope):
			break
		var dt := get_process_delta_time()
		pulled += dt
		var to := player.global_position - t.global_position
		to.y = 0.0
		var dist := to.length()
		if dist <= lasso_stop_distance:
			break
		shift_enemy(t, to.normalized() * minf(lasso_pull_speed * dt, dist - lasso_stop_distance))
		RelicFx.ribbon_set(rope, RelicFx.curve_points(_chest(), _center(t), 0.06), 0.07)
		loop.global_position = _center(t)
		loop.scale = Vector3.ONE * 0.8
	if _alive(t): # impact: stun
		var c := _center(t)
		stun_enemy(t, lasso_stun_duration)
		deal_damage(t, lasso_impact_damage)
		RelicFx.shock_ring(host, Vector3(c.x, t.global_position.y + 0.06, c.z), 1.8 * aoe_scale(), col, 0.4, 14.0)
		RelicFx.burst(host, c, col, 20, 4.5, -5.0, 0.4, 0.08)
		RelicFx.float_text(host, c + Vector3(0.0, 1.0, 0.0), "STUNNED", col)
	if is_instance_valid(loop):
		loop.queue_free()
	if is_instance_valid(rope):
		var tw := rope.create_tween()
		tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("fade", v), 1.0, 0.0, 0.25)
		tw.tween_callback(rope.queue_free)

# ---------------------------------------------------------------- 02 ICE / 03 FIRE / 04 CORROSIVE / 05 GASOLINE / 13 SHOVEL (on hit)

func _hit_ice(target: Node3D, _damage: float) -> bool:
	if not _alive(target):
		return false
	Elements.chill_target(target, ice_chill_stacks) # the game's own Chill: slow + blue frost overlay
	RelicFx.burst(host, _center(target), RelicDefs.color_of("ice"), 12, 2.5, -2.0, 0.5, 0.07)
	return true

func _hit_fire(target: Node3D, _damage: float) -> bool:
	if not _alive(target):
		return false
	apply_dot(target, "burn", fire_dot_damage, fire_dot_tick, fire_dot_duration, Elements.ELEMENT_FIRE, RelicDefs.color_of("fire"))
	return true

func _hit_corrosive(target: Node3D, _damage: float) -> bool:
	if not _alive(target):
		return false
	apply_dot(target, "acid", corrosive_dot_damage, corrosive_dot_tick, corrosive_dot_duration, "", Elements.poison_element_color)
	return true

func _hit_gasoline(target: Node3D, _damage: float) -> bool:
	var now := Time.get_ticks_msec()
	if now < _gas_ready_msec or not is_instance_valid(target):
		return false
	_gas_ready_msec = now + int(gasoline_spill_cooldown * 1000.0)
	var pos := target.global_position
	pos.y = _floor_y(pos + Vector3(0.0, 1.0, 0.0), pos.y) + 0.04
	var pool: Node3D = RelicFuelPool.new()
	pool.set("manager", self)
	pool.set("player", player)
	pool.set("radius", gasoline_pool_radius * aoe_scale())
	pool.set("pool_lifetime", gasoline_pool_lifetime)
	pool.set("burn_duration", gasoline_burn_duration)
	pool.set("burn_tick", gasoline_burn_tick)
	pool.set("enemy_dot", gasoline_enemy_dot)
	pool.set("player_dot", gasoline_player_dot)
	pool.set("player_tick", gasoline_player_tick)
	pool.position = pos
	pool.rotation.y = randf() * TAU
	host.add_child(pool)
	RelicFx.burst(host, pos + Vector3(0.0, 0.3, 0.0), RelicDefs.color_of("gasoline"), 18, 3.0, -9.0, 0.5, 0.09)
	return true

func _hit_shovel(target: Node3D, _damage: float) -> bool:
	var now := Time.get_ticks_msec()
	if now < _shovel_ready_msec or not is_instance_valid(target) or not (player is CharacterBody3D):
		return false
	_shovel_ready_msec = now + 200 # one bounce per swing, however many enemies it hit
	var body := player as CharacterBody3D
	var away := body.global_position - target.global_position
	away.y = 0.0
	away = away.normalized() if away.length_squared() > 0.0001 else -_facing()
	body.velocity = Vector3(away.x * shovel_bounce_speed, shovel_bounce_up, away.z * shovel_bounce_speed)
	var col := RelicDefs.color_of("shovel")
	RelicFx.shock_ring(host, Vector3(target.global_position.x, body.global_position.y + 0.06, target.global_position.z), 1.5, col, 0.35, 30.0)
	RelicFx.burst(host, body.global_position.lerp(target.global_position, 0.6) + Vector3(0.0, 0.9, 0.0), col, 14, 4.0, -8.0, 0.4, 0.08)
	return true

# ---------------------------------------------------------------- 06 WATER CANNON

func _fire_water_cannon() -> bool:
	var from := _chest()
	var t := nearest_enemy(from, water_cannon_range, [], true)
	if t == null:
		return false
	var dir := _center(t) - from
	dir.y = 0.0
	dir = dir.normalized()
	var cone := water_cannon_cone_degrees
	RelicFx.water_jet(host, from + dir * 0.5, dir, water_cannon_range, cone * 0.6)
	var frozen := is_frozen_biome()
	var cos_limit := cos(deg_to_rad(cone))
	for e in get_enemies():
		var en := e as Node3D
		var to := _center(en) - from
		to.y = 0.0
		if to.length() > water_cannon_range or (to.length() > 1.0 and to.normalized().dot(dir) < cos_limit):
			continue
		deal_damage(en, water_cannon_damage, Elements.ELEMENT_WATER)
		if not _alive(en):
			continue
		push_enemy(en, dir * water_cannon_knockback)
		RelicFx.burst(host, _center(en), Color(0.5, 0.75, 1.0), 16, 4.0, -8.0, 0.45, 0.09)
		if frozen: # frozen / cryo biome: the soaked enemy flash-freezes solid
			Elements.chill_target(en, 99)
	if frozen:
		RelicFx.float_text(host, from + dir * 2.0 + Vector3(0.0, 1.0, 0.0), "FLASH FREEZE", Elements.frozen_color, 26)
	return true

# ---------------------------------------------------------------- 07 POCKET BUCKSHOT

func _fire_pocket_buckshot() -> void:
	var from := _chest()
	var dir := _facing()
	var t := nearest_enemy(from, buckshot_range, [], true)
	if t != null:
		dir = _center(t) - from
		dir.y = 0.0
		dir = dir.normalized()
	from += dir * 0.45
	RelicFx.muzzle_blast(host, from, dir)
	RelicFx.float_text(host, from + Vector3(0.0, 1.2, 0.0), "COMPATIBILITY ERROR // BUCKSHOT", RelicDefs.MAGENTA, 24)
	var n := maxi(buckshot_pellet_count, 1)
	for i in n:
		var frac := (float(i) / float(n - 1) - 0.5) if n > 1 else 0.0
		var yaw := deg_to_rad(buckshot_spread_degrees) * frac + randf_range(-0.03, 0.03)
		var v := dir.rotated(Vector3.UP, yaw) * buckshot_pellet_speed * randf_range(0.9, 1.1)
		v.y = randf_range(-0.6, 0.9)
		_spawn_projectile(RelicProjectile.Kind.PELLET, "pocket_buckshot", from, v, {
			"damage": buckshot_pellet_damage, "knockback": buckshot_knockback,
			"lifetime": buckshot_range / maxf(buckshot_pellet_speed, 1.0), "color": RelicDefs.color_of("pocket_buckshot")})

func _spawn_projectile(kind: int, id: String, pos: Vector3, vel: Vector3, props: Dictionary) -> Node3D:
	var p: Node3D = RelicProjectile.new()
	p.set("kind", kind)
	p.set("relic_id", id)
	p.set("manager", self)
	p.set("player", player)
	p.set("velocity", vel)
	for k in props:
		p.set(k, props[k])
	p.position = host.to_local(pos)
	host.add_child(p)
	return p

# ---------------------------------------------------------------- 08 VOLLEYBALL

var _vb_ball: Node3D
var _vb_touches: int = 0
var _vb_prev_vy: float = 0.0
var _vb_resync: bool = true
var _vb_seen: Dictionary = {}

## Volleyball: summoned only by an enemy kill, despawns after volleyball_max_touches touches, then volleyball_cooldown starts.
func _tick_volleyball(delta: float) -> void:
	var now_seen: Dictionary = {}
	for e in get_enemies():
		now_seen[(e as Node).get_instance_id()] = true
	var killed := false
	for id in _vb_seen:
		if not now_seen.has(id):
			killed = true
	_vb_seen = now_seen
	if _vb_ball != null and not is_instance_valid(_vb_ball):
		_vb_ball = null
		_cd["volleyball"] = maxf(volleyball_cooldown, 0.05) # orb expired on its own
	if _vb_ball != null:
		var vy: float = _vb_ball.get("velocity").y
		if _vb_resync:
			_vb_resync = false
		elif _vb_prev_vy < 0.0 and vy > 0.0:
			_vb_touches += 1 # floor bounce
		_vb_prev_vy = vy
		if _vb_touches >= maxi(volleyball_max_touches, 1):
			_vb_ball.call("_finish", true)
			_vb_ball = null
			_cd["volleyball"] = maxf(volleyball_cooldown, 0.05)
		return
	var left := float(_cd.get("volleyball", 0.0)) - delta
	_cd["volleyball"] = maxf(left, 0.0)
	if killed and left <= 0.0 and _fire_volleyball():
		relic_triggered.emit("volleyball")

func _fire_volleyball() -> bool:
	var from := _chest() + Vector3(0.0, 0.5, 0.0)
	var t := nearest_enemy(from, relic_target_range, [], false)
	var aim := from + _facing() * 4.0 - Vector3(0.0, 0.5, 0.0)
	if t != null:
		aim = _center(t)
	var hop := maxf(volleyball_hop_time, 0.2)
	var v := (aim - from) / hop
	v.y += 0.5 * volleyball_gravity * hop
	_vb_touches = 0
	_vb_resync = true
	_vb_ball = _spawn_projectile(RelicProjectile.Kind.ORB, "volleyball", from, v, {
		"damage": volleyball_base_damage, "damage_per_second": volleyball_damage_per_air_second, "max_damage": volleyball_max_damage,
		"hop_time": hop, "gravity": volleyball_gravity, "lifetime": volleyball_lifetime, "floor_keep": volleyball_floor_keep,
		"retarget_range": relic_target_range, "color": RelicDefs.color_of("volleyball")})
	RelicFx.burst(host, from, RelicDefs.color_of("volleyball"), 12, 3.0, -3.0, 0.35, 0.08)
	return true

# ---------------------------------------------------------------- 09 FROST CROWN

func _fire_frost_crown() -> bool:
	var radius := frost_crown_radius * aoe_scale()
	var feet := player.global_position
	if nearest_enemy(feet + Vector3(0.0, 1.0, 0.0), radius * 1.5) == null:
		return false # nobody close: hold the pulse
	var col := RelicDefs.color_of("frost_crown")
	RelicFx.shock_ring(host, feet + Vector3(0.0, 0.07, 0.0), radius, col, 0.55, 36.0)
	RelicFx.burst(host, feet + Vector3(0.0, 1.0, 0.0), Color(0.85, 0.97, 1.0), 40, radius * 2.2, -1.0, 0.5, 0.09, Vector3.UP, 85.0)
	RelicFx.flash_light(host, feet + Vector3(0.0, 1.6, 0.0), col, 4.0, radius * 1.6, 0.5)
	var crown := RelicFx.ice_crown(host, 0.3)
	var follow := func(_v: float) -> void:
		if is_instance_valid(crown) and is_instance_valid(player):
			crown.global_position = player.global_position + Vector3(0.0, 2.02, 0.0)
	follow.call(0.0)
	create_tween().tween_method(follow, 0.0, 1.0, 1.0)
	for e in get_enemies():
		var en := e as Node3D
		var to := en.global_position - feet
		to.y = 0.0
		if to.length() > radius:
			continue
		deal_damage(en, frost_crown_damage, Elements.frozen_element)
		if _alive(en):
			Elements.chill_target(en, frost_crown_chill_stacks)
	return true

# ---------------------------------------------------------------- 10 VINES

func _run_vines(t: Node3D) -> void:
	var col := RelicDefs.color_of("vines")
	slow_enemy(t, vines_slow_factor, vines_slow_duration)
	Elements.poison_target(t, vines_poison_damage, 0) # the game's own Poison DoT, at Common scale
	var st := _st(t)
	if st["wrap"] == null:
		st["wrap"] = RelicFx.vine_wrap(host)
		(st["wrap"] as Node3D).global_position = _center(t)
	RelicFx.float_text(host, _center(t) + Vector3(0.0, 1.3, 0.0), "SNARED", col)
	var mat := RelicFx.ribbon_material(Color(0.45, 1.0, 0.3), Color(0.05, 0.4, 0.08), 20.0, false)
	mat.set_shader_parameter("flow", 1.5)
	var vine := RelicFx.ribbon_new(host, mat)
	var elapsed := 0.0
	while elapsed < 1.1 and is_instance_valid(vine): # tendril snakes out along the floor, holds, withers
		await get_tree().process_frame
		if not is_instance_valid(vine) or not is_instance_valid(player):
			break
		elapsed += get_process_delta_time()
		var root_pos := player.global_position + Vector3(0.0, 0.15, 0.0)
		var tip := _center(t) if _alive(t) else root_pos + _facing() * 3.0
		var grow := clampf(elapsed / 0.35, 0.0, 1.0)
		RelicFx.ribbon_set(vine, RelicFx.curve_points(root_pos, root_pos.lerp(tip, grow), -0.5 * grow, 0.35, elapsed * 6.0, 20), 0.16)
		mat.set_shader_parameter("fade", clampf((1.1 - elapsed) / 0.3, 0.0, 1.0))
	if is_instance_valid(vine):
		vine.queue_free()

# ---------------------------------------------------------------- 14 RAYGUN

func _fire_raygun() -> bool:
	var from := _chest()
	var t := nearest_enemy(from, raygun_range, [], true)
	if t == null:
		return false
	var dir := (_center(t) - from).normalized()
	_run_raygun(from + dir * 0.5, dir)
	return true

func _run_raygun(from: Vector3, dir: Vector3) -> void:
	var col := RelicDefs.color_of("raygun")
	var length := raygun_range
	var radius := raygun_beam_radius * aoe_scale()
	var beam := RelicFx.beam(host, from, dir, length, col)
	RelicFx.flash_light(host, from, col, 5.0, 6.0, 0.3)
	var struck := {}
	var elapsed := 0.0
	var time := maxf(raygun_expand_time, 0.05)
	while elapsed < time and is_instance_valid(beam): # the beam swells; whatever it grows over is hit once
		await get_tree().process_frame
		if not is_instance_valid(beam):
			return
		elapsed += get_process_delta_time()
		var r := lerpf(0.06, radius, ease(clampf(elapsed / time, 0.0, 1.0), 0.5))
		RelicFx.beam_set_radius(beam, r)
		for e in get_enemies():
			var en := e as Node3D
			var id := en.get_instance_id()
			if struck.has(id):
				continue
			var c := _center(en)
			if Geometry3D.get_closest_point_to_segment(c, from, from + dir * length).distance_to(c) <= r + 0.45:
				struck[id] = true
				deal_damage(en, raygun_damage)
				RelicFx.burst(host, c, col, 14, 4.0, -3.0, 0.35, 0.08)
	RelicFx.beam_fade(beam)

# ---------------------------------------------------------------- 15 THROWING KNIFE / 16 THROWING AXE

func _fire_throwing_knife() -> bool:
	var from := _chest() + Vector3(0.0, 0.25, 0.0)
	var t := nearest_enemy(from, throwing_knife_range, [], true)
	if t == null:
		return false
	var dir := (_center(t) - from).normalized()
	_spawn_projectile(RelicProjectile.Kind.KNIFE, "throwing_knife", from + dir * 0.4, dir * throwing_knife_speed, {
		"damage": throwing_knife_damage, "spin": 14.0, "lifetime": throwing_knife_range / maxf(throwing_knife_speed, 1.0) + 0.2,
		"color": RelicDefs.color_of("throwing_knife")})
	return true

func _fire_throwing_axe() -> bool:
	var from := _chest() + Vector3(0.0, 0.2, 0.0)
	var t := nearest_enemy(from, relic_target_range, [], true)
	if t == null:
		return false
	var dir := (_center(t) - from).normalized()
	_spawn_projectile(RelicProjectile.Kind.AXE, "throwing_axe", from + dir * 0.5, dir * throwing_axe_speed, {
		"damage": throwing_axe_damage, "spin": -16.0, "bounces_left": throwing_axe_bounces, "lifetime": throwing_axe_lifetime,
		"retarget_range": relic_target_range, "color": RelicDefs.color_of("throwing_axe")})
	return true
