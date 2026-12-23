extends RefCounted
## Global "OVER CHARGE" suit stamina, shared by every car (preload this script, like player_health.gd).
## Drain:  PlayerOvercharge.drain(amount)     (resets the regen delay)
## Read:   PlayerOvercharge.current_value(), .fraction(), .can_boost()
## Tunables are exported on health_hud.gd, which pushes them in here.

const ItemRarity := preload("res://scripts/item_rarity.gd")
const CheatState := preload("res://scripts/cheats.gd")

static var overcharge_max: float = 100.0
static var sprint_speed_multiplier: float = 1.6
static var sprint_drain_rate: float = 4.0
static var blade_attack_stamina_cost: float = 4.0
static var swim_drain_rate: float = 1.0
static var overcharge_regen_rate: float = 30.0
static var overcharge_regen_delay: float = 1.0

## Set by flash_denied() (e.g. a roll refused for low energy); health_hud.gd flashes the bar while it's in the future.
static var denied_until_msec: int = 0

static func flash_denied(seconds: float = 0.35) -> void:
	denied_until_msec = Time.get_ticks_msec() + int(seconds * 1000.0)

static var exhausted: bool = false
static var _current: float = -1.0
static var _last_use_msec: int = -1000000

static var _last_max: float = -1.0

## Base max (health_hud.gd export) plus the "oc_max" bonus from equipped armor.
static func max_value() -> float:
	return overcharge_max + ItemRarity.total("oc_max")

static func current_value() -> float:
	var m := max_value()
	if _current < 0.0:
		_current = m
	elif _last_max >= 0.0 and m > _last_max:
		_current += m - _last_max # newly equipped armor: its extra capacity comes filled
	_last_max = m
	_current = minf(_current, m)
	return _current

static func fraction() -> float:
	return clampf(current_value() / maxf(max_value(), 1.0), 0.0, 1.0)

## Sprint / boost is held off while this is in the future (charging a melee attack: walk only).
static var boost_locked_until_msec: int = 0

## True while a sprint / swim boost is allowed (after hitting 0 you need 20% back first).
static func can_boost() -> bool:
	return not exhausted and current_value() > 0.0 and Time.get_ticks_msec() >= boost_locked_until_msec

## Temporary stamina-cost multiplier (e.g. the Lord of Snow's chill): every drain is scaled until the time runs out.
static var drain_multiplier: float = 1.0
static var drain_multiplier_until_msec: int = 0

static func apply_drain_multiplier(mult: float, duration: float) -> void:
	drain_multiplier = maxf(mult, 1.0)
	drain_multiplier_until_msec = Time.get_ticks_msec() + int(duration * 1000.0)

## Temporary Over Charge regeneration multiplier (e.g. Frozen chill from cryo hazards: 0.4 = regen at 40% speed).
static var regen_multiplier: float = 1.0
static var regen_multiplier_until_msec: int = 0

static func apply_regen_multiplier(mult: float, duration: float) -> void:
	regen_multiplier = clampf(mult, 0.0, 1.0)
	regen_multiplier_until_msec = Time.get_ticks_msec() + int(duration * 1000.0)

## Dec 20: the last hit of a melee combo (the finisher) costs this much more Over Charge (1.5 = +50%).
static var combo_finisher_cost_multiplier: float = 1.5

static func drain_finisher(amount: float) -> void:
	drain(amount * combo_finisher_cost_multiplier)

static func drain(amount: float) -> void:
	if amount <= 0.0:
		return
	if Time.get_ticks_msec() < drain_multiplier_until_msec:
		amount *= drain_multiplier
	if CheatState.cheat_infinite_overcharge: # Infinite Over Charge cheat: never drains, never exhausted
		_current = max_value()
		exhausted = false
		return
	_current = maxf(current_value() - amount, 0.0)
	_last_use_msec = Time.get_ticks_msec()
	if _current <= 0.0:
		exhausted = true

## Call once per frame (health_hud.gd does): regenerates after overcharge_regen_delay of no use.
static func tick(delta: float) -> void:
	if CheatState.cheat_infinite_overcharge:
		_current = max_value()
		exhausted = false
		return
	var cur := current_value()
	if Time.get_ticks_msec() - _last_use_msec >= int(overcharge_regen_delay * 1000.0):
		var regen_mult := regen_multiplier if Time.get_ticks_msec() < regen_multiplier_until_msec else 1.0
		_current = minf(cur + overcharge_regen_rate * (1.0 + ItemRarity.total("oc_regen") / 100.0) * regen_mult * delta, max_value())
	if exhausted and _current >= max_value() * 0.2:
		exhausted = false

## Gives Over Charge back at once (the Hunting Totem). Regen rate, regen delay and costs are untouched.
static func restore(amount: float) -> void:
	if amount <= 0.0:
		return
	_current = minf(current_value() + amount, max_value())
	if exhausted and _current >= max_value() * 0.2:
		exhausted = false

static func reset() -> void:
	_current = max_value()
	_last_max = _current
	exhausted = false
	_last_use_msec = -1000000
