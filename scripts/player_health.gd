extends RefCounted
## Global player health, shared by every car/level (preload this script: const PlayerHealth := preload("res://scripts/player_health.gd")). State is static, so it survives scene changes.
## Damage:  PlayerHealth.damage(25.0)        -> returns true if it landed (false during i-frames / when dead)
## Read:    PlayerHealth.current_health(), PlayerHealth.fraction(), PlayerHealth.is_dead
## Reset:   PlayerHealth.reset()             (called automatically after the YOU DIED screen)
## Overshield (from equipped armor, see item_rarity.gd): absorbs damage before HP, refilled to full every car
## (health_hud.gd calls refill_overshield() when it enters a level).
## Read:    PlayerHealth.overshield(), PlayerHealth.overshield_max(), PlayerHealth.overshield_fraction()
## The tunables (max_health, low_health_threshold, death_screen_delay) are exported on health_hud.gd,
## which pushes them in here when a HealthHUD node enters a level.

static var max_health: float = 100.0
static var low_health_threshold: float = 0.30
static var invuln_seconds: float = 0.7
static var is_dead: bool = false
static var enemy_damage_multiplier: float = 1.0  # boss-car scaling of all incoming enemy / hazard damage (set by RunManager)

const ItemRarity := preload("res://scripts/item_rarity.gd")
const CheatState := preload("res://scripts/cheats.gd")

static var _health: float = -1.0
static var _shield: float = -1.0
static var _shield_last_max: float = 0.0
static var _invuln_until_msec: int = 0
## Dodge roll i-frames: last physics frame the roll protects. Counted in physics frames, not milliseconds, so the window is the same
## at any fps, and kept apart from _invuln_until_msec, which hits, lava, snow and the Mutant's slam overwrite.
static var _roll_last_frame: int = -1
static var _roll_frames_held: int = 0

static func current_health() -> float:
	if CheatState.cheat_godmode:
		if not is_dead:
			_health = max_health # Godmode: HP locked at max (bar, vignette); stays full after godmode is turned off
		return max_health
	if _health < 0.0:
		_health = max_health
	return minf(_health, max_health)

static func fraction() -> float:
	return clampf(current_health() / maxf(max_health, 1.0), 0.0, 1.0)

static func is_invulnerable() -> bool:
	return Time.get_ticks_msec() < _invuln_until_msec or is_roll_invulnerable()

## Protects the player for exactly `frames` physics frames. A roll that starts inside a physics frame counts that frame as the first.
static func start_roll_iframes(frames: int) -> void:
	_roll_last_frame = Engine.get_physics_frames() + frames - (1 if Engine.is_in_physics_frame() else 0)

static func is_roll_invulnerable() -> bool:
	return Engine.get_physics_frames() <= _roll_last_frame

## The engine keeps counting physics frames while the game is paused: player.gd calls this so a pause doesn't use up the roll.
static func pause_roll_iframes(paused: bool) -> void:
	if paused:
		_roll_frames_held = maxi(_roll_last_frame - Engine.get_physics_frames(), 0)
	elif _roll_frames_held > 0:
		_roll_last_frame = Engine.get_physics_frames() + _roll_frames_held
		_roll_frames_held = 0

static func overshield_max() -> float:
	return clampf(ItemRarity.total("overshield"), 0.0, ItemRarity.OVERSHIELD_CAP * 5.0)

## Current overshield. Equipping armor mid-car adds the new capacity; unequipping clamps it down.
static func overshield() -> float:
	var m := overshield_max()
	if _shield < 0.0:
		_shield = m
	elif m != _shield_last_max:
		_shield = _shield + maxf(m - _shield_last_max, 0.0)
	_shield_last_max = m
	_shield = clampf(_shield, 0.0, m)
	return _shield

static func overshield_fraction() -> float:
	var m := overshield_max()
	return clampf(overshield() / m, 0.0, 1.0) if m > 0.0 else 0.0

static func refill_overshield() -> void:
	_shield_last_max = overshield_max()
	_shield = _shield_last_max

## Optional hook (relics): Callable(amount: float) -> float, asked before a hit is applied. It returns the damage to
## apply, 0 cancels the hit. Unset = no change.
static var damage_filter: Callable = Callable()

static func damage(amount: float) -> bool:
	if CheatState.cheat_godmode:
		_health = max_health # Godmode: blocked before armor reduction / overshield, so the shield is not drained either
		return false
	if damage_filter.is_valid() and not is_dead and amount > 0.0:
		amount = float(damage_filter.call(amount))
	if is_dead or amount <= 0.0 or is_invulnerable():
		return false
	amount *= enemy_damage_multiplier
	# Armor bonus: damage reduction (capped), then overshield soaks damage before HP.
	amount *= 1.0 - minf(ItemRarity.total("damage_reduction"), ItemRarity.MAX_DAMAGE_REDUCTION) / 100.0
	var shield := overshield()
	if shield > 0.0:
		var absorbed := minf(shield, amount)
		_shield = shield - absorbed
		amount -= absorbed
	var hp := current_health() # also initializes _health on first use
	if amount > 0.0:
		_health = maxf(hp - amount, 0.0)
	_invuln_until_msec = Time.get_ticks_msec() + int((invuln_seconds + ItemRarity.total("iframes")) * 1000.0)
	if _health <= 0.0:
		is_dead = true
	return true

static func heal(amount: float) -> void:
	if is_dead:
		return
	_health = minf(current_health() + amount, max_health)

static func reset() -> void:
	refill_overshield()
	_health = max_health
	is_dead = false
	_invuln_until_msec = 0
	_roll_last_frame = -1
	_roll_frames_held = 0
