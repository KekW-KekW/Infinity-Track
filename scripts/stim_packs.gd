extends RefCounted
## HP Stim-Packs: Space Nomad's carried heals (preload this script, like player_health.gd / data_chips.gd).
##   const StimPacks := preload("res://scripts/stim_packs.gd")
## State is static, so the count survives car transitions; health_hud.gd resets it with the rest of the run after YOU DIED.
## Press V (stim_heal_key) in play to inject one: it restores stim_heal_amount HP. Up to stim_pack_max are carried.
## Enemy drops (potion_pickup.gd) and the shop's first listing (shop_manager.gd) hand out Stim-Packs instead of healing on the spot.
##
## Read:  StimPacks.count()   StimPacks.is_full()   StimPacks.cooldown_fraction()
## Gain:  StimPacks.add(1)            -> how many actually fitted under the cap
## Use:   StimPacks.try_use()         -> {ok, reason, healed}   (the HUD, stim_pack_hud.gd, calls this on the key press)
## Reset: StimPacks.reset()
## The tunables below are exported on health_hud.gd ("HP Stim-Pack" group), which pushes them in here when a level starts.

const PlayerHealth := preload("res://scripts/player_health.gd")

const ICON_PATH := "res://assets/ui/stim_pack_icon.png"
## Reasons try_use() can refuse.
const REASON_EMPTY := "empty"
const REASON_FULL_HP := "full_hp"
const REASON_COOLDOWN := "cooldown"
const REASON_DEAD := "dead"

## Key that injects a stim.
static var stim_heal_key: String = "V"
## Most Stim-Packs Space Nomad can carry.
static var stim_pack_max: int = 6
## Stim-Packs carried at the start of a run (and again after YOU DIED).
static var stim_pack_starting_count: int = 3
## HP restored by one injection.
static var stim_heal_amount: float = 35.0
## Seconds between injections.
static var stim_use_cooldown: float = 1.0
## Data Chips one Stim-Pack costs at the shop / vending machine.
static var stim_shop_cost: int = 5
## Data Chips paid out instead when a dropped Stim-Pack is picked up while already carrying the maximum.
static var stim_full_pickup_chips: int = 2

## Colour of the Stim-Pack: the injector's liquid and glow, the pickup lamp, the injection / heal effects and the STIMS
## HUD accents all follow it. Exported on health_hud.gd as stim_color.
static var stim_color: Color = Color(1.0, 0.1, 0.12)

## Darker shade of stim_color (liquid depth, HUD wells).
static func stim_color_deep() -> Color:
	return stim_color.darkened(0.55)

## Near-white tint of stim_color (HUD text, highlights).
static func stim_color_pale() -> Color:
	return stim_color.lerp(Color.WHITE, 0.78)

## true: Shift sprint (and the swim boost) is blocked while a stim is being used (injection + gradual heal).
## Exported on health_hud.gd as stim_blocks_sprint.
static var stim_blocks_sprint: bool = true
## Time limit of the current use (msec), so a use cut short by a car change can never leave sprint locked.
static var _using_until_msec: int = 0

## Called by stim_pack_hud.gd when a use starts (seconds = how long it lasts) and ends (0).
static func set_using(seconds: float) -> void:
	_using_until_msec = Time.get_ticks_msec() + int(maxf(seconds, 0.0) * 1000.0) if seconds > 0.0 else 0

## True while a stim is being used.
static func is_using() -> bool:
	return Time.get_ticks_msec() < _using_until_msec

## True when sprinting must wait (a stim is in use and stim_blocks_sprint is on).
static func blocks_sprint() -> bool:
	return stim_blocks_sprint and is_using()

static var _count: int = -1
static var _cooldown_started_msec: int = -1000000
## Bumped on every change so the HUD can react (gained / used / refused) without polling each field.
static var gained_serial: int = 0
static var used_serial: int = 0

static func count() -> int:
	if _count < 0:
		_count = clampi(stim_pack_starting_count, 0, maxi(stim_pack_max, 0))
	return mini(_count, maxi(stim_pack_max, 0))

static func is_full() -> bool:
	return count() >= stim_pack_max

## Adds up to `amount` Stim-Packs and returns how many fitted (0 when already at stim_pack_max).
static func add(amount: int = 1) -> int:
	var before := count()
	_count = clampi(before + maxi(amount, 0), 0, maxi(stim_pack_max, 0))
	var fitted := _count - before
	if fitted > 0:
		gained_serial += 1
	return fitted

## 1 right after an injection, falling to 0 when the next one is allowed.
static func cooldown_fraction() -> float:
	if stim_use_cooldown <= 0.0:
		return 0.0
	var elapsed := float(Time.get_ticks_msec() - _cooldown_started_msec) / 1000.0
	return clampf(1.0 - elapsed / stim_use_cooldown, 0.0, 1.0)

## Why an injection would be refused right now ("" = it would work). Nothing is consumed.
static func refusal() -> String:
	if PlayerHealth.is_dead:
		return REASON_DEAD
	if cooldown_fraction() > 0.0:
		return REASON_COOLDOWN
	if count() <= 0:
		return REASON_EMPTY
	if PlayerHealth.current_health() >= PlayerHealth.max_health - 0.001:
		return REASON_FULL_HP
	return ""

## Injects one Stim-Pack if allowed. Returns {ok: bool, reason: String, healed: float (HP actually restored)}.
## Nothing is consumed when it is refused (no stims left, HP already full, still on cooldown, dead).
static func try_use() -> Dictionary:
	var why := refusal()
	if why != "":
		return {"ok": false, "reason": why, "healed": 0.0}
	var before := PlayerHealth.current_health()
	_count = count() - 1
	PlayerHealth.heal(maxf(stim_heal_amount, 0.0))
	_cooldown_started_msec = Time.get_ticks_msec()
	used_serial += 1
	return {"ok": true, "reason": "", "healed": PlayerHealth.current_health() - before}

## Spends one Stim-Pack and starts the cooldown WITHOUT healing: the use animation (stim_pack_use_animation.gd, driven by
## stim_pack_hud.gd) hands the HP over gradually afterwards. Same refusals and return shape as try_use(); healed = HP that will arrive.
static func try_begin_use() -> Dictionary:
	var why := refusal()
	if why != "":
		return {"ok": false, "reason": why, "healed": 0.0}
	_count = count() - 1
	_cooldown_started_msec = Time.get_ticks_msec()
	used_serial += 1
	var room := maxf(PlayerHealth.max_health - PlayerHealth.current_health(), 0.0)
	return {"ok": true, "reason": "", "healed": minf(maxf(stim_heal_amount, 0.0), room)}

## New run: back to the starting count.
static func reset() -> void:
	_count = clampi(stim_pack_starting_count, 0, maxi(stim_pack_max, 0))
	_cooldown_started_msec = -1000000
	_using_until_msec = 0

## Left-side pick-up toast (ItemPickupPopup autoload) with the Stim-Pack icon. Safe to call when the autoload is missing.
static func toast(text: String) -> void:
	var loop := Engine.get_main_loop()
	if not (loop is SceneTree):
		return
	var popup := (loop as SceneTree).root.get_node_or_null("ItemPickupPopup")
	if popup != null and popup.has_method("show_item"):
		popup.call("show_item", {"id": "hp_stim_pack_%d" % Time.get_ticks_msec(), "name": text, "type": "stim", "icon_path": ICON_PATH, "rarity": 1})
