extends RefCounted
## Chainsaw fuel (Dec 16 weapon overhaul). Static state, like data_chips.gd, so it survives car transitions.
## Every chainsaw item (by its inventory id) has a tank and a reserve, like a gun's magazine and spare magazine:
##   - the tank holds `tank_seconds` of running time (10 s). Only a running chainsaw burns fuel: the 1 s ripcord pull doesn't.
##     Any mix of presses counts (3 s here, 2 s there...).
##   - the reserve holds up to `max_reserve_cans` spare fuel cans (1). When the tank runs dry and a can is in reserve, it is
##     poured in after `refuel_time` seconds.
##   - enemy kills drop a fuel can `fuel_can_drop_chance` (10%) of the time, ONLY while a chainsaw is equipped.
## The HUD weapon box (weapon_hud.gd) draws the tank as a black oil bar and the reserve as a 1 / 0 next to it.

const INVENTORY_META_KEY := "infinity_train_inventory_state"
const PICKUP_SCRIPT_PATH := "res://scripts/chainsaw_fuel_pickup.gd"

## Seconds of running time in one full tank (one fuel can).
static var tank_seconds: float = 10.0
## Spare cans the chainsaw can carry besides the one in the tank (tank + reserve = 2 cans at most).
static var max_reserve_cans: int = 1
## Spare cans a newly found chainsaw comes with (its tank always starts full).
static var start_reserve_cans: int = 0
## Chance (0-1) that an enemy kill drops a fuel can while a chainsaw is equipped (bosses included). Never without one.
static var fuel_can_drop_chance: float = 0.10
## Seconds it takes to pour the reserve can into an empty tank.
static var refuel_time: float = 0.8

static var _fuel: Dictionary = {}    # item id -> seconds left in the tank
static var _reserve: Dictionary = {} # item id -> spare cans

## The equipped weapon dictionary if it is a chainsaw, else {}.
static func equipped_chainsaw() -> Dictionary:
	if not Engine.has_meta(INVENTORY_META_KEY):
		return {}
	var st: Variant = Engine.get_meta(INVENTORY_META_KEY)
	if not (st is Dictionary):
		return {}
	var eq: Variant = (st as Dictionary).get("equipped_weapon", {})
	if eq is Dictionary and str((eq as Dictionary).get("archetype", "")) == "chainsaw":
		return eq
	return {}

static func _key(item_id: String) -> String:
	if not _fuel.has(item_id):
		_fuel[item_id] = tank_seconds
		_reserve[item_id] = clampi(start_reserve_cans, 0, max_reserve_cans)
	return item_id

static func fuel(item_id: String) -> float:
	return float(_fuel[_key(item_id)])

static func fraction(item_id: String) -> float:
	return clampf(fuel(item_id) / maxf(tank_seconds, 0.01), 0.0, 1.0)

static func reserve(item_id: String) -> int:
	return int(_reserve[_key(item_id)])

## Burns `seconds` of running time. Returns false once the tank is dry.
static func burn(item_id: String, seconds: float) -> bool:
	var k := _key(item_id)
	_fuel[k] = maxf(float(_fuel[k]) - seconds, 0.0)
	return float(_fuel[k]) > 0.0

## Pours a reserve can into an empty tank. Returns true if it did.
static func refuel_from_reserve(item_id: String) -> bool:
	var k := _key(item_id)
	if int(_reserve[k]) <= 0 or float(_fuel[k]) > 0.0:
		return false
	_reserve[k] = int(_reserve[k]) - 1
	_fuel[k] = tank_seconds
	return true

## True if the equipped chainsaw has room for another can (reserve not full, or tank empty).
static func can_take_can() -> bool:
	var eq := equipped_chainsaw()
	if eq.is_empty():
		return false
	var id := str(eq.get("id", ""))
	return reserve(id) < max_reserve_cans or fuel(id) <= 0.0

## A picked-up fuel can: goes to the reserve; if the reserve is full and the tank is dry, straight into the tank.
static func add_can() -> bool:
	var eq := equipped_chainsaw()
	if eq.is_empty():
		return false
	var k := _key(str(eq.get("id", "")))
	if int(_reserve[k]) < max_reserve_cans:
		_reserve[k] = int(_reserve[k]) + 1
		return true
	if float(_fuel[k]) <= 0.0:
		_fuel[k] = tank_seconds
		return true
	return false

## Kill hook (data_chips.gd, every enemy and boss kill): fuel_can_drop_chance roll, only while a chainsaw is equipped.
static func maybe_drop(parent: Node, origin: Vector3) -> void:
	if parent == null or equipped_chainsaw().is_empty() or randf() >= fuel_can_drop_chance:
		return
	var can := Node3D.new()
	can.set_script(load(PICKUP_SCRIPT_PATH))
	parent.add_child(can)
	var ang := randf() * TAU
	can.global_position = origin + Vector3(cos(ang) * 0.3, 0.1, sin(ang) * 0.3)
	can.set("burst_velocity", Vector3(cos(ang) * randf_range(0.8, 1.6), randf_range(2.6, 3.4), sin(ang) * randf_range(0.8, 1.6)))
