extends RefCounted
const Ascension := preload("res://scripts/ascension.gd")
## Global "DATA CHIPS" currency, shared by every car (preload this script, like player_health.gd). State is static,
## so the balance survives car transitions; health_hud.gd resets it when a new run starts (after YOU DIED).
## Enemy scripts call:  DataChips.note_hit(self) when taking damage, DataChips.on_enemy_defeated(self) on death.
## Read:   DataChips.balance      Spend: DataChips.spend(n)      Reset: DataChips.reset()
## Tunables are exported on health_hud.gd, which pushes them in here.

const PICKUP_SCRIPT_PATH := "res://scripts/data_chip_pickup.gd" # loaded at runtime: the pickup preloads this file, so a preload here would be circular
const POTION_SCRIPT_PATH := "res://scripts/potion_pickup.gd"
const META_FIRST_HIT := &"_chip_first_hit_msec"
const CheatState := preload("res://scripts/cheats.gd")


static var balance: int = 0
## Chips picked up off the floor during the current run (feeds the keep-on-death rule).
static var run_picked_up: int = 0
## Fraction (0-1) of the chips picked up this run that you keep when you die (rounded down).
static var keep_on_death_fraction: float = 0.9
## Kills at or under this many seconds (first damage -> 0 HP) drop 2-3 chips; slower kills drop 1-2.
static var fast_kill_threshold: float = 3.0
static var min_data_chips_drop: int = 1
static var max_data_chips_drop: int = 3
## Chips start flying toward Space Nomad inside this radius (metres).
static var chip_magnet_radius: float = 4.5
## Chance (0-1) that any enemy kill, bosses included, also drops a health potion that heals half of max HP.
## Set from health_hud.gd's potion_drop_chance export. Bosses and other kills that skip on_enemy_defeated are rolled by
## the PotionDropWatcher autoload (potion_drop_watcher.gd) when they emit `defeated`.
static var potion_drop_chance: float = 0.2
## Health drop chance (0-1) used instead while the luck cheat (CheatState.cheat_lucky) is on. Set from health_hud.gd's potion_drop_chance_lucky export.
static var potion_drop_chance_lucky: float = 0.5
const META_POTION_ROLLED := &"_potion_rolled"

## Called by chip pickups only (not casino/treasure payouts).
static func note_picked_up(amount: int) -> void:
	run_picked_up += amount

static func add(amount: int) -> void:
	init_profiles()
	balance = maxi(balance + amount, 0)
	_save_active()

static func spend(amount: int) -> bool:
	init_profiles()
	if amount > balance:
		return false
	balance -= amount
	_save_active()
	return true

static func reset() -> void:
	balance = 0
	run_picked_up = 0
	_save_active()

## ---- Techno Horse race (horse_car_1.gd): Data Chips paid for finishing 1st / 2nd / 3rd. Lower places pay nothing ----
static var horse_race_first_place_chips: int = 240
static var horse_race_second_place_chips: int = 60
static var horse_race_third_place_chips: int = 20

## Adds the Horse Car payout for this finishing place to the balance and returns the amount paid (0 below 3rd).
static func grant_horse_race_payout(place: int) -> int:
	var amount := 0
	match place:
		1:
			amount = horse_race_first_place_chips
		2:
			amount = horse_race_second_place_chips
		3:
			amount = horse_race_third_place_chips
	if amount > 0:
		add(amount)
	return amount

## ---- Save profiles (Save 1 / 2 / 3): the active slot's chip balance is written to disk on every change ----
const PROFILE_SAVE_PATH := "user://save_profiles.cfg"
const PROFILE_SLOT_COUNT := 3
static var active_slot: int = 1
static var _profiles_loaded: bool = false

## Loads the active slot's chips into `balance` (once; later calls do nothing).
static func init_profiles() -> void:
	if _profiles_loaded:
		return
	_profiles_loaded = true
	var cfg := ConfigFile.new()
	cfg.load(PROFILE_SAVE_PATH)
	active_slot = clampi(int(cfg.get_value("profiles", "active_slot", 1)), 1, PROFILE_SLOT_COUNT)
	balance = maxi(int(cfg.get_value("slot_%d" % active_slot, "chips", 0)), 0)
	run_picked_up = 0
	Ascension.set_slot(active_slot)

static func get_slot_chips(slot: int) -> int:
	if slot == active_slot and _profiles_loaded:
		return balance
	var cfg := ConfigFile.new()
	cfg.load(PROFILE_SAVE_PATH)
	return maxi(int(cfg.get_value("slot_%d" % slot, "chips", 0)), 0)

## Switches to another save slot and loads its chips.
static func set_active_slot(slot: int) -> void:
	init_profiles()
	active_slot = clampi(slot, 1, PROFILE_SLOT_COUNT)
	var cfg := ConfigFile.new()
	cfg.load(PROFILE_SAVE_PATH)
	balance = maxi(int(cfg.get_value("slot_%d" % active_slot, "chips", 0)), 0)
	run_picked_up = 0
	Ascension.set_slot(active_slot)
	cfg.set_value("profiles", "active_slot", active_slot)
	cfg.save(PROFILE_SAVE_PATH)

## Save file holding the per-slot unlock flags (character_roster.gd WIN_SAVE_PATH, same path; not preloaded here, that would be circular).
const UNLOCKS_SAVE_PATH := "user://class_unlocks.cfg"

## Erases EVERYTHING tied to a save slot: chips, class unlocks / win flag / miniboss counter, Ascension stars + chosen levels.
## If it is the active slot the in-memory state is cleared too (balance, Ascension cache, relics of the run in progress).
static func delete_slot(slot: int) -> void:
	init_profiles()
	var section := "slot_%d" % slot
	var cfg := ConfigFile.new()
	cfg.load(PROFILE_SAVE_PATH)
	if cfg.has_section(section):
		cfg.erase_section(section)
	cfg.save(PROFILE_SAVE_PATH)
	var unlocks := ConfigFile.new()
	if unlocks.load(UNLOCKS_SAVE_PATH) == OK:
		if unlocks.has_section(section):
			unlocks.erase_section(section)
		unlocks.save(UNLOCKS_SAVE_PATH)
	Ascension.delete_slot(slot)
	if slot == active_slot:
		balance = 0
		run_picked_up = 0

static func _save_active() -> void:
	if not _profiles_loaded:
		return
	var cfg := ConfigFile.new()
	cfg.load(PROFILE_SAVE_PATH)
	cfg.set_value("profiles", "active_slot", active_slot)
	cfg.set_value("slot_%d" % active_slot, "chips", balance)
	cfg.save(PROFILE_SAVE_PATH)

## Death: keep keep_on_death_fraction of this run's picked-up chips (rounded down, never more than you hold); the rest are lost.
static func reset_on_death() -> void:
	init_profiles()
	var keep := mini(int(floor(run_picked_up * keep_on_death_fraction)), balance)
	balance = maxi(keep, 0)
	run_picked_up = 0
	_save_active()

## Call whenever an enemy takes damage; the first call starts its kill timer.
static func note_hit(enemy: Node) -> void:
	if enemy != null and not enemy.has_meta(META_FIRST_HIT):
		enemy.set_meta(META_FIRST_HIT, Time.get_ticks_msec())

## How many chips a kill of `seconds` drops (random, weighted by speed, clamped to min/max).
static func roll_drop(seconds: float) -> int:
	var n: int
	if seconds <= fast_kill_threshold:
		n = 3 if randf() < 0.65 else 2
	else:
		# Slower kills lean toward 1; very slow ones (>= 2x threshold) are 1 most of the time.
		var slow := clampf((seconds - fast_kill_threshold) / maxf(fast_kill_threshold, 0.01), 0.0, 1.0)
		n = 2 if randf() < lerpf(0.5, 0.15, slow) else 1
	return clampi(n, mini(min_data_chips_drop, max_data_chips_drop), maxi(max_data_chips_drop, min_data_chips_drop))

## Call once when an enemy reaches 0 HP: spawns the chip pickups at its position.
static func on_enemy_defeated(enemy: Node3D) -> void:
	if enemy == null or not is_instance_valid(enemy) or not enemy.is_inside_tree():
		return
	if enemy.has_meta(&"_chips_dropped"):
		# Custom chip code already ran for this enemy and rolls its own potion (_maybe_drop_potion / roll_potion_for).
		enemy.set_meta(META_POTION_ROLLED, true)
		return
	enemy.set_meta(&"_chips_dropped", true)
	enemy.set_meta(META_POTION_ROLLED, true)
	var start := int(enemy.get_meta(META_FIRST_HIT, Time.get_ticks_msec()))
	var seconds := float(Time.get_ticks_msec() - start) / 1000.0
	var count := roll_drop(seconds)
	var origin := enemy.global_position
	if enemy.has_method("get_hit_center"):
		origin = enemy.call("get_hit_center")
	var parent: Node = enemy.get_tree().current_scene
	if parent == null:
		parent = enemy.get_parent()
	for i in count:
		var chip := Node3D.new()
		chip.set_script(load(PICKUP_SCRIPT_PATH))
		chip.set("magnet_radius", chip_magnet_radius)
		chip.set("is_magenta", i % 2 == 1)
		parent.add_child(chip)
		var ang := randf() * TAU
		chip.global_position = origin + Vector3(cos(ang) * 0.25, 0.1, sin(ang) * 0.25)
		chip.set("burst_velocity", Vector3(cos(ang) * randf_range(1.2, 2.4), randf_range(2.2, 3.6), sin(ang) * randf_range(1.2, 2.4)))
	_maybe_drop_potion(parent, origin)

## Rolls the potion drop once for `enemy` (later calls do nothing). For kills that don't go through on_enemy_defeated,
## e.g. bosses (called by potion_drop_watcher.gd on their `defeated` signal).
static func roll_potion_for(enemy: Node3D) -> void:
	if enemy == null or not is_instance_valid(enemy) or not enemy.is_inside_tree():
		return
	if enemy.has_meta(META_POTION_ROLLED):
		return
	enemy.set_meta(META_POTION_ROLLED, true)
	var origin := enemy.global_position + Vector3(0.0, 0.8, 0.0)
	if enemy.has_method("get_hit_center"):
		origin = enemy.call("get_hit_center")
	var parent: Node = enemy.get_tree().current_scene
	if parent == null:
		parent = enemy.get_parent()
	_maybe_drop_potion(parent, origin)

## Rolls potion_drop_chance (20% by default), or potion_drop_chance_lucky (50% by default) while the LUCKY cheat (cheats.gd) is on.
static func _maybe_drop_potion(parent: Node, origin: Vector3) -> void:
	# Every kill path ends here, so the chainsaw fuel can roll (10%, only while a chainsaw is equipped) rides along.
	load("res://scripts/chainsaw_fuel.gd").call("maybe_drop", parent, origin + Vector3(0.25, 0.0, -0.2))
	var chance: float = (potion_drop_chance_lucky if CheatState.cheat_lucky else potion_drop_chance) * Ascension.stim_drop_mult() # ascension 10
	if randf() >= chance:
		return
	var potion := Node3D.new()
	potion.set_script(load(POTION_SCRIPT_PATH))
	potion.set("magnet_radius", chip_magnet_radius)
	parent.add_child(potion)
	var ang := randf() * TAU
	potion.global_position = origin + Vector3(cos(ang) * 0.3, 0.1, sin(ang) * 0.3)
	potion.set("burst_velocity", Vector3(cos(ang) * randf_range(0.8, 1.6), randf_range(2.6, 3.6), sin(ang) * randf_range(0.8, 1.6)))
