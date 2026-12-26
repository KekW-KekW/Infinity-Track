extends "res://scripts/relics_poc/relics_poc.gd"
## TOTEMS POC + BOSS TOTEMS: the same proof-of-concept totem manager, plus the 45 boss totems
## (BOSS TOTEMS // PART 1: MAIN BOSS CARS, PART 2: SECRET & MINI-BOSSES, and the text-only Bark Sentinel set).
##
## STILL PROOF OF CONCEPT. No boss drops these, no loot table, shop or car knows them. Only the Totem Lab sandbox
## (res://scenes/relics_poc_test.tscn) creates this node. To leave the boss sets out, create relics_poc.gd instead.
##
## Extra hooks on top of relics_poc.gd (the sandbox car feeds them by overriding car_base functions, see relics_poc_test_car.gd):
##   notify_swing(reach, damage)              once per Laser Light Blade swing (every 3rd / 4th slash, finishers, trail)
##   attack_speed_multiplier()                the car divides its slash cooldown by this
##   melee_arc_bonus_degrees()                extra cleave half-angle the car tests after its normal slash
##   player_hit_incoming(source, dmg) -> dmg  before an enemy hit is applied (Shadow Parry, frost barrier, Oathbound Seal)
##   player_hit_resolved(source, lost)        after it (Rime-Plate Mantle)
##   knockback_immune()                       the car skips its hit shove while this is true
##   hazard_damage(amount)                    environmental damage goes through here (Survival Pelt, barrier, Seal)
##   register_zone(kind, center, half)        "wet" / "debris" / "hazard" floor areas a car can declare
## Everything else is polled read-only: Over Charge, HP, Stim-Pack use, sprinting, rolling, jumping, enemy deaths.
##
## Limits of doing this without editing live scripts (worth a real hook when the system goes live):
##   - Over Charge has no public "restore" call, so refunds write PlayerOvercharge._current directly (_add_overcharge).
##   - PlayerHealth.damage cannot be intercepted, so the Seal / barrier only see hits that come through the hooks above;
##     the barrier also hands HP back right after any other damage it notices.
##   - +25 Max HP and the 2x chip magnet change PlayerHealth.max_health / DataChips.chip_magnet_radius while installed
##     and put them back when the totem is removed, totems are switched off, or this node leaves the scene.

const BossFx := preload("res://scripts/relics_poc/relic_boss_fx.gd")
const StimPacks := preload("res://scripts/stim_packs.gd")

@export_group("Boss Totems")
## Test harness: installs the next boss set of five (replacing the boss totems already installed).
@export var poc_boss_set_key: String = "B"
## A blade chain's Nth swing is its finisher (Glacial Halberd wave, Abyssal Greataxe). The chain restarts after a pause.
@export var finisher_every_n_swings: int = 3
@export var combo_reset_seconds: float = 1.4
## Enemies that started with at most this much HP count as "small" (Cowcatcher ram, stone-tremor stun).
@export var small_enemy_max_hp: float = 80.0
## Minimum time in the air for a touchdown to count as a jump landing.
@export var landing_min_air_time: float = 0.3

@export_group("B1 Surge")
@export var capacitor_ring_radius: float = 3.4
@export var capacitor_ring_damage: float = 1.0
@export var capacitor_ring_knockback: float = 9.0
## Blade attack speed bonus after the shock-ring (0.35 = 35% faster) and how long it lasts.
@export var capacitor_attack_speed_bonus: float = 0.35
@export var capacitor_boost_duration: float = 3.0
@export var twin_barrel_every_n_slashes: int = 3
@export var twin_barrel_bolt_damage: float = 1.5
@export var twin_barrel_bolt_speed: float = 30.0
@export var twin_barrel_bolt_range: float = 14.0
@export var sawtooth_bonus_damage: float = 0.3
@export var sawtooth_stagger_seconds: float = 0.2
@export var sawtooth_jump_range: float = 4.5
@export var sawtooth_jump_damage: float = 0.8
@export var arc_pylon_still_seconds: float = 1.5
@export var arc_pylon_range: float = 9.0
@export var arc_pylon_zap_interval: float = 0.6
@export var arc_pylon_zap_damage: float = 0.7
@export var thruster_contact_radius: float = 1.3
@export var thruster_shock_damage: float = 0.8
@export var thruster_overcharge_refund: float = 10.0
## Seconds before the same enemy can be shocked / rammed again.
@export var sprint_contact_cooldown: float = 1.2

@export_group("B2 Lord of Snow")
@export var permafrost_chill_stacks: int = 1
@export var permafrost_burst_radius: float = 2.4
@export var permafrost_burst_damage: float = 1.0
## Seconds before the cryo burst can proc again.
@export var permafrost_cooldown: float = 5.0
var _permafrost_ready_msec: int = 0
@export var throne_rune_freeze_seconds: float = 2.5
@export var glacial_halberd_arc_bonus_degrees: float = 25.0
@export var glacial_wave_range: float = 4.6
@export var glacial_wave_damage: float = 1.2
@export var rime_mantle_slow_factor: float = 0.6
@export var rime_mantle_slow_seconds: float = 4.0
## Sub-Zero Heartstone: extra blade damage against Chilled or Frozen enemies (0.2 = +20%) and chips a frozen kill drops.
@export var subzero_damage_bonus: float = 0.2
@export var subzero_bonus_chips: int = 1

@export_group("B3 Cindermaw Engine 13")
## Metres of sprinting between ember patches, their size, how long they glow, and the burn they give.
@export var boiler_ember_spacing: float = 0.9
@export var boiler_ember_radius: float = 0.8
@export var boiler_ember_lifetime: float = 3.0
@export var boiler_dot_damage: float = 0.5
@export var boiler_dot_tick: float = 0.5
@export var boiler_dot_duration: float = 3.0
@export var claw_piston_every_n_swings: int = 4
@export var claw_piston_bonus_damage: float = 1.0
@export var claw_piston_launch: float = 14.0
## Cracked armor: the enemy takes this much more blade damage (0.25 = +25%) for the duration.
@export var claw_piston_crack_bonus: float = 0.25
@export var claw_piston_crack_seconds: float = 5.0
## Extra damage of the first hit on an undamaged enemy (0.5 = a 1.5x critical).
@export var optical_lens_crit_bonus: float = 0.5
@export var optical_lens_highlight_range: float = 18.0
@export_range(0.0, 1.0, 0.05) var cinder_splash_chance: float = 0.25
@export var cinder_splash_radius: float = 2.2
@export var cowcatcher_ram_damage: float = 1.5
@export var cowcatcher_ram_knockback: float = 10.0

@export_group("B4 Black Knight")
## A roll started at most this long before the hit lands is a Shadow Parry.
@export var aegis_parry_window: float = 0.45
@export var aegis_stagger_seconds: float = 1.2
@export var aegis_overcharge_restore: float = 25.0
@export var dread_plume_radius: float = 5.0
## Weakened enemies deal this fraction of their contact damage for the duration.
@export var dread_plume_weaken_factor: float = 0.6
@export var dread_plume_weaken_seconds: float = 6.0
@export var dread_plume_cooldown: float = 1.5
@export var iron_spur_window: float = 2.0
@export var iron_spur_damage_bonus: float = 0.6
## Ashen Pommel: share of max Over Charge turned into bonus damage, the stamina fraction it needs, and how many
## damage points one point of Over Charge is worth (blade damage is 1 per slash here, Over Charge is 100).
@export var ashen_pommel_overcharge_share: float = 0.15
@export var ashen_pommel_stamina_threshold: float = 0.75
@export var ashen_pommel_damage_per_point: float = 0.04
@export var oathbound_wave_radius: float = 7.0
@export var oathbound_wave_stagger: float = 2.0
@export var oathbound_wave_damage: float = 2.0

@export_group("B5 Undead Demon")
@export var abyssal_heal: float = 2.0
@export var abyssal_wide_swing_degrees: float = 40.0
@export var canal_idol_regen_bonus: float = 0.4
@export var flagstone_radius: float = 3.5
@export var flagstone_damage: float = 1.0
@export var flagstone_stun_seconds: float = 1.0
## Wing Membrane: extra distance while Shift-sprinting through the air (0.35 = +35%) and the share of that drain refunded.
@export var wing_air_distance_bonus: float = 0.35
@export var wing_air_cost_refund: float = 0.3
@export var warden_chains_interval_scale: float = 1.3
@export var warden_chains_min_range: float = 4.0
@export var warden_chains_max_range: float = 12.0
@export var warden_chains_pull_speed: float = 18.0
@export var warden_chains_stop_distance: float = 2.0

@export_group("B6 Mutant Zombie")
@export var cryo_spine_radius: float = 2.8
@export var cryo_spine_damage: float = 1.5
@export var cryo_spine_knockback: float = 9.0
@export var cryo_spine_cooldown: float = 1.0
@export var crystal_gauntlet_every_n_hits: int = 5
## The hit count resets when hits are further apart than this.
@export var crystal_gauntlet_chain_seconds: float = 2.5
@export var crystal_gauntlet_radius: float = 2.8
@export var crystal_gauntlet_damage: float = 2.0
@export var talisman_bonus_per_enemy: float = 0.05
@export var talisman_max_stacks: int = 6
@export_range(0.0, 1.0, 0.05) var skull_visor_execute_fraction: float = 0.25
@export var rubble_soles_burst_seconds: float = 1.5
@export var rubble_soles_speed_bonus: float = 0.45

@export_group("B7 Cyborg Pirate Captain")
@export var corsair_chip_value_multiplier: float = 1.2
@export var corsair_magnet_multiplier: float = 2.0
@export var cutlass_slash_speed_bonus: float = 0.2
## The lingering trail reaches this far past the blade and deals this fraction of blade damage.
@export var cutlass_trail_extra_reach: float = 1.0
@export var cutlass_trail_damage_fraction: float = 0.5
@export var cutlass_trail_linger: float = 0.5
@export var scrap_trigger_projectiles: int = 5
@export var scrap_trigger_spread_degrees: float = 50.0
@export var scrap_trigger_damage: float = 1.2
@export var scrap_trigger_speed: float = 26.0
@export var scrap_trigger_range: float = 12.0
@export var peg_leg_jump_height_bonus: float = 0.25
@export var bounty_compass_bonus_chips: int = 5
## Scripts the compass treats as hidden caches (it puts a beacon over them, it does not open them).
@export var bounty_compass_cache_scripts: PackedStringArray = ["hidden_chest.gd"]

@export_group("B8 Yeti")
@export var wind_totem_boulder_damage: float = 2.0
@export var wind_totem_boulder_speed: float = 13.0
@export var wind_totem_boulder_knockback: float = 9.0
@export var wind_totem_boulder_lifetime: float = 1.4
@export var frost_fang_interval: float = 10.0
@export var frost_fang_slow_factor: float = 0.5
@export var frost_fang_slow_seconds: float = 3.0
@export var frost_fang_stun_seconds: float = 2.0 ## stun length when an enemy dies
@export var frost_fang_cooldown: float = 5.0 ## at most one howl per this many seconds
var _frost_fang_last_msec: int = -100000
## Shove a blade hit gives with the Knuckle-Duster (base shove x 1.5) and the damage for hitting a wall.
@export var knuckle_base_knockback: float = 5.0
@export var knuckle_knockback_multiplier: float = 1.5
@export var knuckle_wall_damage: float = 1.5
@export var survival_pelt_hazard_scale: float = 0.5
@export var molar_barrier_hp: float = 15.0
@export var molar_barrier_seconds: float = 8.0
## Heals smaller than this (within one second) do not raise the barrier, so slow regeneration cannot keep it up for free.
@export var molar_min_heal: float = 5.0

@export_group("B9 Bark Sentinel")
@export var root_seed_root_seconds: float = 3.0
@export var root_seed_poison_damage: float = 1.0
@export var bark_plate_max_hp_bonus: float = 25.0
@export var bark_plate_still_seconds: float = 2.0
@export var bark_plate_regen_per_second: float = 1.0
@export_range(0.0, 1.0, 0.05) var bark_plate_regen_cap_fraction: float = 0.5
@export var spore_cloud_radius: float = 2.6
@export var spore_cloud_seconds: float = 3.0
@export var spore_cloud_tick_damage: float = 0.3
@export var spore_cloud_slow_factor: float = 0.6
## Geodesic Canopy Prism: the multiplier advantage hits end up with (the game's own stays 1.5; the rest is added on top).
@export var canopy_prism_multiplier: float = 1.85
@export var vine_whip_interval: float = 3.0
@export var vine_whip_range: float = 9.0
@export var vine_whip_pull_distance: float = 2.5
@export var vine_whip_poison_damage: float = 1.0

## Every enemy of the car has been defeated (once per car, and only if it had any).
signal car_cleared

## Looks for hidden caches (Tricorn Bounty Compass) anywhere under the car, not only among its direct children.
@export var cache_scan_recursive: bool = false

## Floor areas a car declared: {kind, pos, half}. kind is "wet", "debris" or "hazard".
var zones: Array = []

var _trk: Dictionary = {} # enemy instance id -> record (see _poll_enemies)
var _enemy_count: int = 0
var _car_had_enemies: bool = false
var _car_cleared: bool = false
var _entry_done: Dictionary = {}
var _entry_poll: float = 0.0
var _applied: Dictionary = {}
var _flags: Dictionary = {}
var _blade_reach: float = 2.4
var _blade_damage: float = 1.0
var _swing_n: Dictionary = {}
var _combo_n: int = 0
var _last_swing_msec: int = 0
var _sw: Dictionary = {"finisher": false, "slam": false, "wide": false}
var _wide_next: bool = false
var _hit_was_chilled: bool = false
var _hit_advantage: bool = false
var _still_t: float = 0.0
var _air_t: float = 0.0
var _was_floor: bool = true
var _sprinting: bool = false
var _rolling: bool = false
var _roll_start_msec: int = -100000
var _parry_ready_msec: int = 0
var _spur_until: int = 0
var _zone: String = ""
var _burst_until: int = 0
var _hp_last: float = -1.0
var _heal_acc: float = 0.0
var _heal_acc_msec: int = 0
var _barrier: float = 0.0
var _barrier_until: int = 0
var _shell: MeshInstance3D
var _seal_used: bool = false
var direct_damage: bool = false
var _stim_serial: int = -1
var _cap_armed: bool = true
var _cap_until: int = 0
var _spine_ready_msec: int = 0
var _plume_ready_msec: int = 0
var _gaunt_n: int = 0
var _gaunt_msec: int = 0
var _drone: Node3D
var _drone_t: float = 0.0
var _zap_t: float = 0.0
var _reticles: Dictionary = {}
var _ret_t: float = 0.0
var _embers: Array = []
var _ember_last: Vector3 = Vector3(0.0, -999.0, 0.0)
var _ember_t: float = 0.0
var _clouds: Array = []
var _cloud_t: float = 0.0
var _beacons: Dictionary = {}
var _beacon_t: float = 0.0
var _regen_t: float = 0.0
var _idol_t: float = 0.0
var _boss_cursor: int = 0
var _base_jump: float = -1.0
var _base_magnet: float = -1.0

func _ready() -> void:
	super._ready()
	enabled_changed.connect(_on_enabled_changed_boss)
	_stim_serial = StimPacks.used_serial

func _exit_tree() -> void:
	for id in _applied.keys():
		_apply_passive(str(id), false)

# ---------------------------------------------------------------- installed / removed

func _on_relic_installed(id: String) -> void:
	_apply_passive(id, true)
	match id:
		"oathbound_seal": _seal_used = false
		"capacitor_core": _cap_armed = true
		"bounty_compass": _beacon_t = 0.0
		"throne_rune", "root_seed": _entry_done.erase(id)

func _on_relic_uninstalled(id: String) -> void:
	_apply_passive(id, false)
	if id == "optical_lens":
		_clear_reticles()
	elif id == "permafrost_molar":
		_set_barrier(0.0)
	elif id == "bounty_compass":
		for k in _beacons:
			var pair: Array = _beacons[k]
			if is_instance_valid(pair[1]):
				(pair[1] as Node).queue_free()
		_beacons.clear()

func _on_enabled_changed_boss(on: bool) -> void:
	for id in boss_owned:
		_apply_passive(id, on)
	if not on:
		_clear_reticles()
		_set_barrier(0.0)

## Totems that change a live value while installed. Always undone with the same numbers they were applied with.
func _apply_passive(id: String, on: bool) -> void:
	if on == _applied.has(id):
		return
	match id:
		"peg_leg_spring":
			if player == null or not is_instance_valid(player) or player.get("jump_velocity") == null:
				return
			if on:
				_base_jump = float(player.get("jump_velocity"))
				player.set("jump_velocity", _base_jump * sqrt(1.0 + peg_leg_jump_height_bonus)) # height goes with speed squared
			elif _base_jump > 0.0:
				player.set("jump_velocity", _base_jump)
		"bark_plate":
			PlayerHealth.max_health += bark_plate_max_hp_bonus if on else -float(_applied[id])
			if not on:
				PlayerHealth.heal(0.0) # clamps HP to the lower maximum
				_hp_last = PlayerHealth.current_health()
		"corsair_monocle":
			if on:
				_base_magnet = DataChips.chip_magnet_radius
				DataChips.chip_magnet_radius = _base_magnet * corsair_magnet_multiplier
			elif _base_magnet > 0.0:
				DataChips.chip_magnet_radius = _base_magnet
		"arc_pylon":
			if on and host != null:
				_drone = BossFx.arc_drone(RelicDefs.color_of("arc_pylon"))
				_drone.visible = false
				host.add_child(_drone)
			elif not on and _drone != null and is_instance_valid(_drone):
				_drone.queue_free()
				_drone = null
		_:
			return
	if on:
		_applied[id] = bark_plate_max_hp_bonus if id == "bark_plate" else 1.0
	else:
		_applied.erase(id)

# ---------------------------------------------------------------- values the car asks for

## Corsair's Monocle stacks with the Cyborg Statue.
func credit_multiplier() -> float:
	var m := super.credit_multiplier()
	if has_relic("corsair_monocle"):
		m *= maxf(corsair_chip_value_multiplier, 1.0)
	return m

func _on_chip_bonus() -> void:
	super._on_chip_bonus()
	if has_relic("corsair_monocle"):
		relic_triggered.emit("corsair_monocle")

func talisman_stacks() -> int:
	return mini(_enemy_count, talisman_max_stacks) if has_relic("street_talisman") else 0

## Slash speed: Magenta Cutlass Core, Capacitor Core boost, Street Talisman. The car divides its cooldown by this.
func attack_speed_multiplier() -> float:
	var m := 1.0
	if has_relic("cutlass_core"):
		m += cutlass_slash_speed_bonus
	if has_relic("capacitor_core") and Time.get_ticks_msec() < _cap_until:
		m += capacitor_attack_speed_bonus
	m += talisman_bonus_per_enemy * float(talisman_stacks())
	return m

## Movement bonus as a fraction (Street Talisman, Rubble-Runner burst). Applied here as extra motion, never by
## changing the player's move_speed.
func move_speed_bonus() -> float:
	var b := talisman_bonus_per_enemy * float(talisman_stacks())
	if has_relic("rubble_soles") and Time.get_ticks_msec() < _burst_until:
		b += rubble_soles_speed_bonus
	return b

## Extra cleave half-angle for the swing in progress (Glacial Halberd Edge, Abyssal Greataxe's widened swing).
func melee_arc_bonus_degrees() -> float:
	var d := 0.0
	if has_relic("glacial_halberd"):
		d += glacial_halberd_arc_bonus_degrees
	if bool(_sw["wide"]):
		d += abyssal_wide_swing_degrees
	return d

## Cowcatcher while sprinting, Glacial Wind Totem always: shoves from hits, wind or wobble should be skipped.
func knockback_immune() -> bool:
	return (has_relic("cowcatcher") and _sprinting) or has_relic("wind_totem")

## Glacial Wind Totem: cars with slippery ice or wind can ask this before applying them.
func ignores_slip_and_wind() -> bool:
	return has_relic("wind_totem")

## Mechanical Peg-Leg Spring: cars with deep water can ask this before slowing Space Nomad.
func ignores_water_drag() -> bool:
	return has_relic("peg_leg_spring")

func barrier_hp() -> float:
	return _barrier if Time.get_ticks_msec() < _barrier_until else 0.0

func cooldown_fraction(id: String) -> float:
	var now := Time.get_ticks_msec()
	match id:
		"oathbound_seal": return 1.0 if _seal_used else 0.0
		"capacitor_core": return clampf(float(_cap_until - now) / maxf(capacitor_boost_duration * 1000.0, 1.0), 0.0, 1.0)
		"permafrost_molar": return clampf(float(_barrier_until - now) / maxf(molar_barrier_seconds * 1000.0, 1.0), 0.0, 1.0) if _barrier > 0.0 else 0.0
		"iron_spur": return clampf(float(_spur_until - now) / maxf(iron_spur_window * 1000.0, 1.0), 0.0, 1.0)
		"rubble_soles": return clampf(float(_burst_until - now) / maxf(rubble_soles_burst_seconds * 1000.0, 1.0), 0.0, 1.0)
		"throne_rune", "root_seed": return 1.0 if _entry_done.has(id) else 0.0
		"frost_fang": return clampf(float(_frost_fang_last_msec + int(frost_fang_cooldown * 1000.0) - now) / maxf(frost_fang_cooldown * 1000.0, 1.0), 0.0, 1.0)
	return super.cooldown_fraction(id)

func _interval(id: String) -> float:
	match id:
		"warden_chains": return relic_timer_interval * warden_chains_interval_scale
		"frost_fang": return frost_fang_cooldown
		"vine_whip": return vine_whip_interval
	return super._interval(id)

# ---------------------------------------------------------------- zones

func register_zone(kind: String, center: Vector3, half_extents: Vector2) -> void:
	zones.append({"kind": kind, "pos": center, "half": half_extents})

func clear_zones() -> void:
	zones.clear()

## "wet", "debris", "hazard" or "" for a world position. A burning or spilled fuel pool counts as a hazard.
func zone_at(pos: Vector3) -> String:
	for z in zones:
		var c: Vector3 = z["pos"]
		var h: Vector2 = z["half"]
		if absf(pos.x - c.x) <= h.x and absf(pos.z - c.z) <= h.y and absf(pos.y - c.y) < 1.2:
			return str(z["kind"])
	if is_inside_tree():
		for p in get_tree().get_nodes_in_group("relic_fuel_pool"):
			if bool(p.call("contains", pos, 0.0)):
				return "hazard"
	return ""

# ---------------------------------------------------------------- hooks the car calls

func notify_car_entered() -> void:
	super.notify_car_entered()
	_trk.clear()
	_entry_done.clear()
	_entry_poll = 0.0
	_car_had_enemies = false
	_car_cleared = false
	_clear_reticles()
	_beacon_t = 0.0

func _count(id: String, every: int) -> bool:
	if not has_relic(id):
		return false
	var n := int(_swing_n.get(id, 0)) + 1
	_swing_n[id] = n
	return every > 0 and n % every == 0

## One Laser Light Blade swing has started (called by the car when it draws the slash arc).
func notify_swing(reach: float, damage: float) -> void:
	_blade_reach = reach
	_blade_damage = damage
	if not relics_poc_enabled or boss_owned.is_empty() or player == null:
		_sw = {"finisher": false, "slam": false, "wide": false}
		return
	var now := Time.get_ticks_msec()
	if now - _last_swing_msec > int(combo_reset_seconds * 1000.0):
		_combo_n = 0
	_last_swing_msec = now
	_combo_n += 1
	var finisher := finisher_every_n_swings > 0 and _combo_n % finisher_every_n_swings == 0
	_sw = {"finisher": finisher, "slam": _count("claw_piston", claw_piston_every_n_swings), "wide": _wide_next}
	_wide_next = false
	var origin := _chest()
	var facing := _facing()
	if _count("twin_barrel_vent", twin_barrel_every_n_slashes):
		var col := RelicDefs.color_of("twin_barrel_vent")
		for side in [-0.16, 0.16]:
			var s: float = side
			var from := origin + facing * 0.6 + facing.cross(Vector3.UP) * s
			_spawn_projectile(RelicProjectile.Kind.PELLET, "twin_barrel_vent", from, facing * twin_barrel_bolt_speed, {
				"damage": twin_barrel_bolt_damage * 0.5, "pierce": true, "hit_radius": 0.7, "color": col,
				"lifetime": twin_barrel_bolt_range / maxf(twin_barrel_bolt_speed, 1.0), "custom_model": BossFx.plasma_bolt(col)})
		RelicFx.flash_light(host, origin + facing * 0.7, col, 4.0, 5.0, 0.2)
		relic_triggered.emit("twin_barrel_vent")
	if bool(_sw["slam"]):
		var col := RelicDefs.color_of("claw_piston")
		RelicFx.float_text(host, origin + Vector3(0.0, 1.1, 0.0), "HYDRAULIC SLAM", col, 26)
		RelicFx.shock_ring(host, player.global_position + facing * 1.4 + Vector3(0.0, 0.07, 0.0), 2.2 * aoe_scale(), col, 0.4, 10.0)
		relic_triggered.emit("claw_piston")
	if finisher and has_relic("glacial_halberd"):
		_run_glacial_wave(origin, facing)
	if has_relic("cutlass_core"):
		_run_cutlass_trail(origin, facing)
	if bool(_sw["wide"]):
		BossFx.arc_wave(host, origin, facing, reach * 0.9, reach * 1.15, 70.0 + melee_arc_bonus_degrees(), RelicDefs.color_of("abyssal_greataxe"), 0.3, 0.22)

func _flag(id: String) -> bool:
	return _flags.has(id)

func _is_chilled(target: Node3D) -> bool:
	var now := Time.get_ticks_msec()
	var rec: Dictionary = _trk.get(target.get_instance_id(), {})
	if not rec.is_empty() and (now < int(rec["chill_until"]) or now - int(rec["frozen_msec"]) < 350):
		return true
	if Elements.is_frozen(target):
		return true
	var table = Elements.get("_status") # the game's own Chill table, read-only
	if table is Dictionary:
		var st: Dictionary = (table as Dictionary).get(target.get_instance_id(), {})
		return not st.is_empty() and int(st.get("stacks", 0)) > 0 and now < int(st.get("until", 0))
	return false

func notify_melee_hit(target: Node3D, damage: float) -> void:
	if not relics_poc_enabled or target == null or not is_instance_valid(target):
		return
	if boss_owned.is_empty():
		super.notify_melee_hit(target, damage)
		return
	var now := Time.get_ticks_msec()
	var rec: Dictionary = _trk.get(target.get_instance_id(), {})
	var max_hp := float(rec["max"]) if not rec.is_empty() else hit_hp_before
	if not rec.is_empty() and (bool(_sw["finisher"]) or bool(_sw["slam"])):
		rec["fin_msec"] = now
	_flags.clear()
	_hit_was_chilled = _is_chilled(target)
	_hit_advantage = Elements.starting_weapon_element != Elements.ELEMENT_POISON \
		and Elements.has_advantage(Elements.starting_weapon_element, Elements.get_enemy_element(target))
	var center := _center(target)
	var extra := 0.0
	if has_relic("subzero_heartstone") and _hit_was_chilled:
		extra += damage * subzero_damage_bonus
		_flags["subzero_heartstone"] = true
	if has_relic("optical_lens") and hit_hp_before >= max_hp - 0.001:
		extra += damage * optical_lens_crit_bonus
		_flags["optical_lens"] = true
		RelicFx.float_text(host, center + Vector3(0.0, 1.25, 0.0), "CRITICAL // WEAK POINT", RelicDefs.color_of("optical_lens"), 26)
	if has_relic("iron_spur") and now < _spur_until:
		extra += damage * iron_spur_damage_bonus
		_spur_until = mini(_spur_until, now + 60) # this swing's other targets still get it, later swings do not
		RelicFx.float_text(host, center + Vector3(0.0, 1.5, 0.0), "SPUR STRIKE", RelicDefs.color_of("iron_spur"), 24)
		relic_triggered.emit("iron_spur")
	if has_relic("ashen_pommel") and PlayerOvercharge.fraction() > ashen_pommel_stamina_threshold:
		extra += PlayerOvercharge.max_value() * ashen_pommel_overcharge_share * ashen_pommel_damage_per_point
		_flags["ashen_pommel"] = true
	if has_relic("canopy_prism") and _hit_advantage and Elements.elemental_advantage_multiplier > 0.0:
		extra += damage * maxf(canopy_prism_multiplier / Elements.elemental_advantage_multiplier - 1.0, 0.0)
		_flags["canopy_prism"] = true
	if not rec.is_empty() and now < int(rec["crack_until"]):
		extra += damage * claw_piston_crack_bonus
	if bool(_sw["slam"]):
		extra += claw_piston_bonus_damage
	if extra > 0.0 and _alive(target):
		target.call("take_hit", extra * relic_damage_multiplier)
	if bool(_sw["slam"]) and _alive(target):
		var away := target.global_position - player.global_position
		away.y = 0.0
		push_enemy(target, (away.normalized() if away.length_squared() > 0.0001 else _facing()) * claw_piston_launch)
		if not rec.is_empty():
			rec["crack_until"] = now + int(claw_piston_crack_seconds * 1000.0)
		RelicFx.float_text(host, center + Vector3(0.0, 1.0, 0.0), "ARMOR CRACKED", RelicDefs.color_of("claw_piston"), 24)
		RelicFx.burst(host, center, RelicDefs.color_of("claw_piston"), 18, 5.0, -8.0, 0.4, 0.09)
	super.notify_melee_hit(target, damage)
	# Skull-Mask Visor last, so every bonus above has landed first.
	if has_relic("skull_visor") and _alive(target) and max_hp > 0.0:
		var hp_now = target.get("hp")
		if (hp_now is float or hp_now is int) and float(hp_now) <= max_hp * skull_visor_execute_fraction:
			RelicFx.float_text(host, center + Vector3(0.0, 1.4, 0.0), "EXECUTED", RelicDefs.color_of("skull_visor"), 30)
			RelicFx.burst(host, center, RelicDefs.color_of("skull_visor"), 26, 5.5, -6.0, 0.45, 0.09)
			if not rec.is_empty():
				rec["fin_msec"] = maxi(int(rec["fin_msec"]), now if bool(_sw["finisher"]) else 0)
			target.call("take_hit", float(hp_now) + 1.0)
			relic_triggered.emit("skull_visor")

## Before an enemy's hit is applied. Returns the damage to apply (0 = the hit is cancelled).
func player_hit_incoming(source: Node3D, dmg: float) -> float:
	if not relics_poc_enabled or boss_owned.is_empty() or PlayerHealth.is_dead:
		return dmg
	var now := Time.get_ticks_msec()
	var iframes := PlayerHealth.is_roll_invulnerable() # the roll's own i-frames: the game would ignore this hit anyway
	var parry := has_relic("aegis_buckler") and now >= _parry_ready_msec and (_rolling or iframes) \
		and now - _roll_start_msec <= int(aegis_parry_window * 1000.0)
	if iframes or parry:
		if has_relic("iron_spur") and now >= _spur_until:
			_spur_until = now + int(iron_spur_window * 1000.0)
			RelicFx.float_text(host, _chest() + Vector3(0.0, 1.2, 0.0), "DODGED // SPUR READY", RelicDefs.color_of("iron_spur"), 24)
		if parry:
			_parry_ready_msec = now + 700
			var col := RelicDefs.color_of("aegis_buckler")
			stun_enemy(source, aegis_stagger_seconds)
			_add_overcharge(aegis_overcharge_restore)
			RelicFx.float_text(host, _chest() + Vector3(0.0, 1.5, 0.0), "SHADOW PARRY // +%d OVER CHARGE" % int(aegis_overcharge_restore), col, 28)
			RelicFx.shock_ring(host, player.global_position + Vector3(0.0, 0.07, 0.0), 2.4, col, 0.4, 8.0)
			if _alive(source):
				RelicFx.burst(host, _center(source), col, 22, 4.5, -4.0, 0.45, 0.09)
			relic_triggered.emit("aegis_buckler")
		return 0.0
	if PlayerHealth.is_invulnerable():
		return dmg
	return _soak(dmg)

## After the hit: `lost` is the HP it really took.
func player_hit_resolved(source: Node3D, lost: float) -> void:
	if not relics_poc_enabled or lost <= 0.0 or not _alive(source):
		return
	if has_relic("rime_mantle"):
		var col := RelicDefs.color_of("rime_mantle")
		slow_enemy(source, rime_mantle_slow_factor, rime_mantle_slow_seconds)
		_mark_chilled(source, rime_mantle_slow_seconds)
		Elements.chill_target(source, 1) # the game's own blue frost coat
		RelicFx.burst(host, _center(source), col, 22, 3.5, -2.0, 0.6, 0.08)
		RelicFx.float_text(host, _center(source) + Vector3(0.0, 1.1, 0.0), "FROSTED // -%d%% SPEED" % int(round((1.0 - rime_mantle_slow_factor) * 100.0)), col, 24)
		relic_triggered.emit("rime_mantle")

## Environmental damage (burning fuel, the lab's vent strip, any hazard a car routes here). Returns true if HP was lost.
func hazard_damage(amount: float) -> bool:
	amount = hazard_incoming(amount)
	direct_damage = true # a damage filter (the live game's) must not soak this hit a second time
	var took := amount > 0.0 and PlayerHealth.damage(amount)
	direct_damage = false
	return took

## What is left of a hazard's damage after Survival Pelt, the frost barrier and the Seal (nothing is applied here).
func hazard_incoming(amount: float) -> float:
	if not relics_poc_enabled or PlayerHealth.is_dead or PlayerHealth.is_invulnerable():
		return amount
	if has_relic("survival_pelt"):
		amount *= clampf(survival_pelt_hazard_scale, 0.0, 1.0)
		relic_triggered.emit("survival_pelt")
	if has_relic("rubble_soles") and Time.get_ticks_msec() >= _burst_until:
		_burst_until = Time.get_ticks_msec() + int(rubble_soles_burst_seconds * 1000.0)
		relic_triggered.emit("rubble_soles")
	return _soak(amount)

## What must outlive one car: once-per-run totems. The live game hands it from car to car.
func export_run_state() -> Dictionary:
	return {"seal_used": _seal_used}

func import_run_state(state: Dictionary) -> void:
	_seal_used = bool(state.get("seal_used", false))

## Frost barrier first, then the Oathbound Seal if what is left would kill.
func _soak(dmg: float) -> float:
	var shield := barrier_hp()
	if shield > 0.0 and dmg > 0.0:
		var used := minf(shield, dmg)
		dmg -= used
		_set_barrier(shield - used)
		RelicFx.float_text(host, _chest() + Vector3(0.0, 1.2, 0.0), "FROST BARRIER -%d" % int(ceil(used)), RelicDefs.color_of("permafrost_molar"), 24)
	if dmg > 0.0 and has_relic("oathbound_seal") and not _seal_used:
		var hp := PlayerHealth.current_health() + PlayerHealth.overshield()
		var mult := maxf(PlayerHealth.enemy_damage_multiplier, 0.01)
		if dmg * mult >= hp:
			_seal_used = true
			_run_oathbound()
			dmg = maxf(PlayerHealth.current_health() - 1.0, 0.0) / mult
	return dmg

func _add_overcharge(amount: float) -> void:
	PlayerOvercharge._current = minf(PlayerOvercharge.current_value() + amount, PlayerOvercharge.max_value())

func _mark_chilled(target: Node3D, seconds: float) -> void:
	var rec: Dictionary = _trk.get(target.get_instance_id(), {})
	if not rec.is_empty():
		rec["chill_until"] = maxi(int(rec["chill_until"]), Time.get_ticks_msec() + int(seconds * 1000.0))

func _is_small(target: Node3D) -> bool:
	var rec: Dictionary = _trk.get(target.get_instance_id(), {})
	return rec.is_empty() or float(rec["max"]) <= small_enemy_max_hp

func _drop_chips(pos: Vector3, count: int) -> void:
	if count <= 0:
		return
	if host != null and host.has_method("_spawn_chip_burst"):
		host.call("_spawn_chip_burst", pos, count) # the car's own Data Chips drop
	else:
		DataChips.add(count)

# ---------------------------------------------------------------- harness key

func _unhandled_input(event: InputEvent) -> void:
	super._unhandled_input(event)
	if not poc_debug_keys_enabled or not relics_poc_enabled or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if _key(event as InputEventKey, poc_boss_set_key):
		install_next_boss_set()

## Test harness: swaps the boss rack to the next boss's five totems.
func install_next_boss_set() -> void:
	for id in boss_owned.duplicate():
		remove_relic(id)
	var boss: Dictionary = RelicDefs.BOSSES[_boss_cursor % RelicDefs.BOSSES.size()]
	_boss_cursor += 1
	var toast := show_pickup_toast
	show_pickup_toast = false
	for id in RelicDefs.boss_set(str(boss["id"])):
		add_relic(id)
	show_pickup_toast = toast
	var c: Color = boss["color"]
	RelicFx.float_text(host, _chest() + Vector3(0.0, 1.3, 0.0), "BOSS SET // %s" % str(boss["name"]), c, 30)

# ---------------------------------------------------------------- frame loop

func _process(delta: float) -> void:
	super._process(delta)
	if player == null or not is_instance_valid(player) or host == null:
		return
	if not relics_poc_enabled or PlayerHealth.is_dead:
		_hp_last = PlayerHealth.current_health()
		_stim_serial = StimPacks.used_serial
		return
	_poll_enemies()
	if boss_owned.is_empty():
		_hp_last = PlayerHealth.current_health()
		_stim_serial = StimPacks.used_serial
		return
	_poll_motion(delta)
	_poll_health()
	_poll_misc(delta)
	_tick_pylon(delta)
	_tick_reticles(delta)
	_tick_areas(delta)
	_tick_shell()

## Keeps one record per live enemy; an enemy that drops out of the list was defeated.
func _poll_enemies() -> void:
	var now := Time.get_ticks_msec()
	var seen := {}
	for e in get_enemies():
		var en := e as Node3D
		var id := en.get_instance_id()
		var hp = en.get("hp")
		var hpf := float(hp) if (hp is float or hp is int) else 0.0
		if not _trk.has(id):
			_trk[id] = {"node": en, "hp": hpf, "max": hpf, "pos": Vector3.ZERO, "feet": Vector3.ZERO, "frozen_msec": -100000,
				"chill_until": 0, "crack_until": 0, "fin_msec": -100000, "touch_msec": 0, "wall_until": 0, "wall_dir": Vector3.ZERO,
				"weak_until": 0, "weak_base": -1.0}
		var rec: Dictionary = _trk[id]
		rec["hp"] = hpf
		rec["max"] = maxf(float(rec["max"]), hpf)
		rec["pos"] = _center(en)
		rec["feet"] = en.global_position
		if Elements.is_frozen(en):
			rec["frozen_msec"] = now
		if float(rec["weak_base"]) >= 0.0 and now >= int(rec["weak_until"]):
			en.set("contact_damage", float(rec["weak_base"]))
			rec["weak_base"] = -1.0
		if now < int(rec["wall_until"]):
			_check_wall_impact(en, rec)
		seen[id] = true
	for id in _trk.keys():
		if not seen.has(id):
			var gone: Dictionary = _trk[id]
			_trk.erase(id)
			_on_enemy_killed(gone)
	_enemy_count = seen.size()
	if _enemy_count > 0:
		_car_had_enemies = true
	elif _car_had_enemies and not _car_cleared:
		_car_cleared = true
		_on_car_cleared()

func _poll_motion(delta: float) -> void:
	var body := player as CharacterBody3D
	if body == null:
		return
	var now := Time.get_ticks_msec()
	var v := body.velocity
	v.y = 0.0
	var speed := v.length()
	_still_t = _still_t + delta if speed < 0.35 else 0.0
	var on_floor := body.is_on_floor()
	_sprinting = speed > 2.0 and Input.is_physical_key_pressed(KEY_SHIFT) and PlayerOvercharge.can_boost()
	var rolling: bool = player.get("is_rolling") == true
	if rolling and not _rolling:
		_roll_start_msec = now
	_rolling = rolling
	if on_floor:
		if not _was_floor and _air_t >= landing_min_air_time:
			_on_landed()
		_air_t = 0.0
	else:
		_air_t += delta
	_was_floor = on_floor
	# zones: Canal Idol, Rubble-Runner Soles
	_zone = zone_at(body.global_position) if on_floor else ""
	if _zone != "" and has_relic("rubble_soles"):
		if now >= _burst_until:
			RelicFx.float_text(host, _chest() + Vector3(0.0, 1.1, 0.0), "RUBBLE RUNNER", RelicDefs.color_of("rubble_soles"), 24)
			relic_triggered.emit("rubble_soles")
		_burst_until = now + int(rubble_soles_burst_seconds * 1000.0)
	if _zone == "wet" and has_relic("canal_idol"):
		# same rule as the game's own regen: only after the regen delay has passed
		if now - PlayerOvercharge._last_use_msec >= int(PlayerOvercharge.overcharge_regen_delay * 1000.0) and PlayerOvercharge.fraction() < 0.999:
			_add_overcharge(PlayerOvercharge.overcharge_regen_rate * canal_idol_regen_bonus * delta)
		_idol_t -= delta
		if _idol_t <= 0.0:
			_idol_t = 1.0
			RelicFx.burst(host, body.global_position + Vector3(0.0, 0.2, 0.0), RelicDefs.color_of("canal_idol"), 10, 2.0, 1.5, 0.7, 0.06)
			relic_triggered.emit("canal_idol")
	# extra motion: Street Talisman, Rubble-Runner burst, Wing Membrane
	var bonus := move_speed_bonus()
	if has_relic("wing_membrane") and not on_floor and _sprinting:
		bonus += wing_air_distance_bonus
		_add_overcharge(PlayerOvercharge.sprint_drain_rate * wing_air_cost_refund * delta)
		if Engine.get_process_frames() % 6 == 0:
			RelicFx.burst(host, body.global_position + Vector3(0.0, 1.2, 0.0), RelicDefs.color_of("wing_membrane"), 6, 1.5, -1.0, 0.35, 0.09)
	if bonus > 0.001 and speed > 0.5 and player.get("controls_enabled") != false:
		body.move_and_collide(v * bonus * delta)
	# sprint contacts: Thruster Coil, Cowcatcher; ember trail: Boiler Valve
	if _sprinting or rolling:
		_sprint_contacts(now, v.normalized() if speed > 0.1 else _facing())
	if _sprinting and on_floor and has_relic("boiler_valve"):
		var feet := body.global_position
		if feet.distance_to(_ember_last) >= boiler_ember_spacing:
			_ember_last = feet
			var r := boiler_ember_radius * aoe_scale()
			BossFx.ember_patch(host, feet + Vector3(0.0, 0.05, 0.0), r, boiler_ember_lifetime)
			_embers.append({"pos": feet, "until": now + int(boiler_ember_lifetime * 1000.0), "r": r})
			notify_fire_attack(feet) # hot embers light spilled fuel

func _sprint_contacts(now: int, dir: Vector3) -> void:
	var thruster := has_relic("thruster_coil") and _sprinting
	var ram := has_relic("cowcatcher")
	if not thruster and not ram:
		return
	for e in get_enemies():
		var en := e as Node3D
		var rec: Dictionary = _trk.get(en.get_instance_id(), {})
		var to := en.global_position - player.global_position
		to.y = 0.0
		if rec.is_empty() or to.length() > thruster_contact_radius or now < int(rec["touch_msec"]):
			continue
		rec["touch_msec"] = now + int(sprint_contact_cooldown * 1000.0)
		var c := _center(en)
		if thruster:
			var col := RelicDefs.color_of("thruster_coil")
			deal_damage(en, thruster_shock_damage)
			_add_overcharge(thruster_overcharge_refund)
			BossFx.lightning(host, _chest(), c, col)
			RelicFx.float_text(host, c + Vector3(0.0, 1.0, 0.0), "SHOCK // +%d OVER CHARGE" % int(thruster_overcharge_refund), col, 24)
			relic_triggered.emit("thruster_coil")
		if ram and _alive(en) and float(rec["max"]) <= small_enemy_max_hp:
			var col2 := RelicDefs.color_of("cowcatcher")
			deal_damage(en, cowcatcher_ram_damage)
			push_enemy(en, dir * cowcatcher_ram_knockback)
			RelicFx.burst(host, c, col2, 18, 5.0, -8.0, 0.4, 0.09, dir, 60.0)
			RelicFx.float_text(host, c + Vector3(0.0, 1.3, 0.0), "RAMMED", col2, 24)
			relic_triggered.emit("cowcatcher")

func _poll_health() -> void:
	var now := Time.get_ticks_msec()
	var hp := PlayerHealth.current_health()
	if _hp_last < 0.0:
		_hp_last = hp
	if hp > _hp_last + 0.01:
		if now - _heal_acc_msec > 1000:
			_heal_acc = 0.0
		_heal_acc += hp - _hp_last
		_heal_acc_msec = now
		if _heal_acc >= molar_min_heal and has_relic("permafrost_molar"):
			_heal_acc = 0.0
			_set_barrier(molar_barrier_hp)
			_barrier_until = now + int(molar_barrier_seconds * 1000.0)
			RelicFx.float_text(host, _chest() + Vector3(0.0, 1.4, 0.0), "FROST BARRIER +%d" % int(molar_barrier_hp), RelicDefs.color_of("permafrost_molar"), 26)
			RelicFx.shock_ring(host, player.global_position + Vector3(0.0, 0.07, 0.0), 1.8, RelicDefs.color_of("permafrost_molar"), 0.45, 20.0)
			relic_triggered.emit("permafrost_molar")
	elif hp < _hp_last - 0.01 and hp > 0.0:
		var lost := _hp_last - hp
		var shield := barrier_hp()
		if shield > 0.0: # damage that did not come through the hooks: the barrier hands it back
			var back := minf(shield, lost)
			PlayerHealth.heal(back)
			_set_barrier(shield - back)
			hp = PlayerHealth.current_health()
		if has_relic("cryo_spine") and now >= _spine_ready_msec:
			_spine_ready_msec = now + int(cryo_spine_cooldown * 1000.0)
			_run_cryo_spine()
	_hp_last = hp
	if _barrier > 0.0 and now >= _barrier_until:
		_set_barrier(0.0)

func _own_heal(amount: float) -> void:
	var before := PlayerHealth.current_health()
	PlayerHealth.heal(amount)
	if _hp_last >= 0.0:
		_hp_last += PlayerHealth.current_health() - before # totem heals do not feed the Molar

func _poll_misc(delta: float) -> void:
	var now := Time.get_ticks_msec()
	# Stim-Pack used -> Multi-Barrel Scrap Trigger
	if StimPacks.used_serial != _stim_serial:
		_stim_serial = StimPacks.used_serial
		if has_relic("scrap_trigger"):
			_fire_scrap_fan()
	# Over Charge filled -> Overcharge Capacitor Core
	if PlayerOvercharge.fraction() < 0.999:
		_cap_armed = true
	elif _cap_armed and has_relic("capacitor_core"):
		_cap_armed = false
		_cap_until = now + int(capacitor_boost_duration * 1000.0)
		_run_capacitor()
	# car entry totems wait for the first enemy to exist
	_entry_poll -= delta
	if _entry_poll <= 0.0:
		_entry_poll = 0.2
		var taken: Array = []
		for id in ["throne_rune", "root_seed"]:
			if not has_relic(id) or _entry_done.has(id):
				continue
			var t := nearest_enemy(_chest(), 80.0, taken)
			if t == null:
				t = nearest_enemy(_chest(), 80.0)
			if t == null:
				continue
			_entry_done[id] = true
			taken.append(t)
			if id == "throne_rune":
				_run_throne_rune(t)
			else:
				_run_root_seed(t)
			relic_triggered.emit(id)
	# Heartwood Bark Plate regeneration
	if has_relic("bark_plate") and _still_t >= bark_plate_still_seconds \
			and PlayerHealth.current_health() < PlayerHealth.max_health * bark_plate_regen_cap_fraction:
		_regen_t += delta
		if _regen_t >= 1.0:
			_regen_t -= 1.0
			_own_heal(bark_plate_regen_per_second)
			RelicFx.float_text(host, _chest() + Vector3(0.0, 1.1, 0.0), "+%d HP" % int(bark_plate_regen_per_second), RelicDefs.color_of("bark_plate"), 22)
			relic_triggered.emit("bark_plate")
	else:
		_regen_t = 0.0
	# Tricorn Bounty Compass: beacons over hidden caches
	if has_relic("bounty_compass"):
		_beacon_t -= delta
		if _beacon_t <= 0.0:
			_beacon_t = 1.0
			_scan_caches()

func _scan_caches() -> void:
	for k in _beacons.keys():
		var pair: Array = _beacons[k]
		if not is_instance_valid(pair[0]) or (pair[0] as Node).get("opened") == true:
			if is_instance_valid(pair[1]):
				(pair[1] as Node).queue_free()
			_beacons.erase(k)
	var pool: Array = host.find_children("*", "Node3D", true, false) if cache_scan_recursive else host.get_children()
	for n in pool:
		var scr := n.get_script() as Script
		if scr == null or not (n is Node3D) or _beacons.has(n.get_instance_id()):
			continue
		if not bounty_compass_cache_scripts.has(scr.resource_path.get_file()) or n.get("opened") == true:
			continue
		var b := BossFx.cache_beacon(host, (n as Node3D).global_position, RelicDefs.color_of("bounty_compass"))
		_beacons[n.get_instance_id()] = [n, b]
		relic_triggered.emit("bounty_compass")

func _tick_pylon(delta: float) -> void:
	if _drone == null or not is_instance_valid(_drone):
		return
	var active := has_relic("arc_pylon") and _still_t >= arc_pylon_still_seconds
	if active != _drone.visible:
		_drone.visible = active
		if active:
			_drone.scale = Vector3.ONE * 0.2
			_drone.create_tween().tween_property(_drone, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_zap_t = 0.15
	if not active:
		return
	_drone_t += delta
	_drone.global_position = player.global_position + Vector3(cos(_drone_t * 2.2) * 1.05, 1.75 + sin(_drone_t * 3.1) * 0.08, sin(_drone_t * 2.2) * 1.05)
	for i in 2:
		var g := _drone.get_node_or_null("Gyro%d" % i) as Node3D
		if g != null:
			g.rotate_y(delta * (5.0 if i == 0 else -7.0))
	_zap_t -= delta
	if _zap_t > 0.0:
		return
	var from := _drone.global_position
	var t := nearest_enemy(from, arc_pylon_range, [], true)
	if t == null:
		_zap_t = 0.2
		return
	_zap_t = maxf(arc_pylon_zap_interval, 0.1)
	BossFx.lightning(host, from, _center(t), RelicDefs.color_of("arc_pylon"), 0.2, 0.05)
	deal_damage(t, arc_pylon_zap_damage)
	relic_triggered.emit("arc_pylon")

func _clear_reticles() -> void:
	for k in _reticles:
		if is_instance_valid(_reticles[k]):
			(_reticles[k] as Node).queue_free()
	_reticles.clear()

## Crimson Optical Lens: a reticle on every enemy that has not been damaged yet.
func _tick_reticles(delta: float) -> void:
	if not has_relic("optical_lens"):
		return
	_ret_t -= delta
	if _ret_t <= 0.0:
		_ret_t = 0.15
		for id in _trk:
			var rec: Dictionary = _trk[id]
			var want := float(rec["hp"]) >= float(rec["max"]) - 0.001 and (rec["pos"] as Vector3).distance_to(_chest()) <= optical_lens_highlight_range
			if want and not _reticles.has(id):
				var r := BossFx.reticle(RelicDefs.color_of("optical_lens"))
				host.add_child(r)
				_reticles[id] = r
			elif not want and _reticles.has(id):
				if is_instance_valid(_reticles[id]):
					(_reticles[id] as Node).queue_free()
				_reticles.erase(id)
		for id in _reticles.keys():
			if not _trk.has(id):
				if is_instance_valid(_reticles[id]):
					(_reticles[id] as Node).queue_free()
				_reticles.erase(id)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	for id in _reticles:
		var r := _reticles[id] as Node3D
		if r == null or not is_instance_valid(r) or not _trk.has(id):
			continue
		r.global_position = (_trk[id] as Dictionary)["pos"]
		if cam != null:
			r.global_transform.basis = cam.global_transform.basis
		r.rotate_object_local(Vector3(0.0, 0.0, 1.0), float(Time.get_ticks_msec() % 6283) / 1000.0)

## Ember trail and spore clouds: enemies standing in them.
func _tick_areas(delta: float) -> void:
	_ember_t -= delta
	_cloud_t -= delta
	var now := Time.get_ticks_msec()
	if _ember_t <= 0.0 and not _embers.is_empty():
		_ember_t = 0.15
		_embers = _embers.filter(func(e: Dictionary) -> bool: return now < int(e["until"]))
		for e in get_enemies():
			var en := e as Node3D
			for em in _embers:
				var p: Vector3 = em["pos"]
				if Vector2(en.global_position.x - p.x, en.global_position.z - p.z).length() <= float(em["r"]) + 0.3:
					apply_dot(en, "burn", boiler_dot_damage, boiler_dot_tick, boiler_dot_duration, Elements.ELEMENT_FIRE, RelicDefs.color_of("boiler_valve"))
					break
	if _cloud_t <= 0.0 and not _clouds.is_empty():
		_cloud_t = 0.5
		_clouds = _clouds.filter(func(c: Dictionary) -> bool: return now < int(c["until"]))
		for e in get_enemies():
			var en := e as Node3D
			for c in _clouds:
				var p: Vector3 = c["pos"]
				if Vector2(en.global_position.x - p.x, en.global_position.z - p.z).length() <= float(c["r"]):
					deal_damage(en, spore_cloud_tick_damage, Elements.ELEMENT_POISON)
					if _alive(en):
						Elements.poison_target(en, spore_cloud_tick_damage * 2.0, 0)
						slow_enemy(en, spore_cloud_slow_factor, 0.8)
					break

func _set_barrier(value: float) -> void:
	_barrier = maxf(value, 0.0)
	if _barrier > 0.0 and (_shell == null or not is_instance_valid(_shell)) and host != null:
		_shell = BossFx.frost_shell()
		host.add_child(_shell)
	elif _barrier <= 0.0 and _shell != null and is_instance_valid(_shell):
		_shell.queue_free()
		_shell = null

func _tick_shell() -> void:
	if _shell != null and is_instance_valid(_shell):
		_shell.global_position = player.global_position + Vector3(0.0, 1.0, 0.0)
		(_shell.material_override as ShaderMaterial).set_shader_parameter("strength", clampf(0.35 + 0.65 * _barrier / maxf(molar_barrier_hp, 1.0), 0.0, 1.0))

# ---------------------------------------------------------------- events

func _on_enemy_killed(rec: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	var pos: Vector3 = rec["pos"]
	var feet: Vector3 = rec["feet"]
	if pos == Vector3.ZERO:
		return
	if has_relic("subzero_heartstone") and now - int(rec["frozen_msec"]) < 600:
		_drop_chips(pos, subzero_bonus_chips)
		RelicFx.float_text(host, pos + Vector3(0.0, 1.2, 0.0), "+%d DATA CHIP // HEARTSTONE" % subzero_bonus_chips, RelicDefs.color_of("subzero_heartstone"), 24)
		relic_triggered.emit("subzero_heartstone")
	if has_relic("abyssal_greataxe") and now - int(rec["fin_msec"]) < 400:
		_own_heal(abyssal_heal)
		_wide_next = true
		RelicFx.float_text(host, _chest() + Vector3(0.0, 1.3, 0.0), "+%d HP // NEXT SWING WIDENED" % int(abyssal_heal), RelicDefs.color_of("abyssal_greataxe"), 24)
		relic_triggered.emit("abyssal_greataxe")
	if has_relic("frost_fang") and now - _frost_fang_last_msec >= int(frost_fang_cooldown * 1000.0):
		if _fire_frost_fang():
			relic_triggered.emit("frost_fang")
	if has_relic("spore_sac"):
		var r := spore_cloud_radius * aoe_scale()
		BossFx.poison_cloud(host, feet, r, spore_cloud_seconds, Elements.poison_element_color)
		RelicFx.burst(host, pos, Elements.poison_element_color, 30, 4.5, -2.0, 0.6, 0.09)
		_clouds.append({"pos": feet, "until": now + int(spore_cloud_seconds * 1000.0), "r": r})
		_cloud_t = 0.0
		relic_triggered.emit("spore_sac")

func _on_car_cleared() -> void:
	car_cleared.emit()
	if has_relic("bounty_compass") and bounty_compass_bonus_chips > 0:
		_drop_chips(player.global_position + _facing() * 1.2 + Vector3(0.0, 0.6, 0.0), bounty_compass_bonus_chips)
		RelicFx.float_text(host, _chest() + Vector3(0.0, 1.4, 0.0), "CAR CLEARED // +%d BOUNTY CHIPS" % bounty_compass_bonus_chips, RelicDefs.color_of("bounty_compass"), 28)
		relic_triggered.emit("bounty_compass")

func _on_landed() -> void:
	var feet := player.global_position
	if has_relic("flagstone_shard"):
		var radius := flagstone_radius * aoe_scale()
		if nearest_enemy(feet + Vector3(0.0, 1.0, 0.0), radius + 0.5) != null:
			var col := RelicDefs.color_of("flagstone_shard")
			BossFx.spike_burst(host, feet, radius * 0.55, col, 9, 0.7, 0.35, true)
			RelicFx.shock_ring(host, feet + Vector3(0.0, 0.07, 0.0), radius, col, 0.5, 14.0)
			RelicFx.burst(host, feet + Vector3(0.0, 0.2, 0.0), Color(0.6, 0.62, 0.66), 26, 5.0, -12.0, 0.5, 0.1, Vector3.UP, 70.0)
			for e in get_enemies():
				var en := e as Node3D
				var to := en.global_position - feet
				to.y = 0.0
				if to.length() > radius:
					continue
				var small := _is_small(en)
				deal_damage(en, flagstone_damage)
				if small and _alive(en):
					stun_enemy(en, flagstone_stun_seconds)
					RelicFx.float_text(host, _center(en) + Vector3(0.0, 1.0, 0.0), "STUNNED", col, 22)
			relic_triggered.emit("flagstone_shard")
	if has_relic("wind_totem"):
		var dir := _facing()
		var t := nearest_enemy(_chest(), 14.0, [], true)
		if t != null:
			dir = t.global_position - feet
			dir.y = 0.0
			dir = dir.normalized() if dir.length_squared() > 0.0001 else _facing()
		var model := BossFx.snow_boulder(0.42)
		_spawn_projectile(RelicProjectile.Kind.PELLET, "wind_totem", feet + dir * 1.0 + Vector3(0.0, 0.45, 0.0), dir * wind_totem_boulder_speed, {
			"damage": wind_totem_boulder_damage, "knockback": wind_totem_boulder_knockback, "pierce": true, "hit_radius": 0.85,
			"element": Elements.frozen_element, "lifetime": wind_totem_boulder_lifetime, "color": RelicDefs.color_of("wind_totem"),
			"custom_model": model})
		var roll := model.get_node_or_null("Roll") as Node3D
		if roll != null:
			roll.create_tween().set_loops().tween_property(roll, "rotation:x", -TAU, 0.45).from(0.0)
		RelicFx.burst(host, feet + Vector3(0.0, 0.2, 0.0), Color(0.9, 0.97, 1.0), 24, 4.0, -6.0, 0.5, 0.1, Vector3.UP, 75.0)
		relic_triggered.emit("wind_totem")

func _on_dot_tick(target: Node3D, kind: String) -> void:
	if kind != "burn" or not has_relic("cinder_injector") or randf() >= cinder_splash_chance or not is_instance_valid(target):
		return
	var col := RelicDefs.color_of("cinder_injector")
	var c := _center(target)
	var radius := cinder_splash_radius * aoe_scale()
	RelicFx.burst(host, c, col, 26, 5.5, -9.0, 0.5, 0.1)
	RelicFx.shock_ring(host, Vector3(c.x, target.global_position.y + 0.06, c.z), radius, col, 0.35, 12.0)
	RelicFx.float_text(host, c + Vector3(0.0, 1.2, 0.0), "SLAG SPLASH", col, 22)
	notify_fire_attack(target.global_position)
	for e in get_enemies():
		var en := e as Node3D
		if en != target and en.global_position.distance_to(target.global_position) <= radius:
			apply_dot(en, "burn", fire_dot_damage, fire_dot_tick, fire_dot_duration, Elements.ELEMENT_FIRE, col)
	relic_triggered.emit("cinder_injector")

func _check_wall_impact(en: Node3D, rec: Dictionary) -> void:
	var dir: Vector3 = rec["wall_dir"]
	var c: Vector3 = rec["pos"]
	var hit_wall := false
	if host.get_world_3d() != null:
		var q := PhysicsRayQueryParameters3D.create(c, c + dir * 0.95)
		var ex: Array[RID] = []
		if player is CollisionObject3D:
			ex.append((player as CollisionObject3D).get_rid())
		if en is CollisionObject3D:
			ex.append((en as CollisionObject3D).get_rid())
		q.exclude = ex
		var hit := host.get_world_3d().direct_space_state.intersect_ray(q)
		hit_wall = not hit.is_empty() and (hit["collider"] is StaticBody3D or hit["collider"] is CSGShape3D)
	var b = en.get("bounds")
	if not hit_wall and b is Rect2 and (b as Rect2).size != Vector2.ZERO:
		var r := b as Rect2
		var p := en.global_position
		hit_wall = (dir.x < -0.3 and p.x - r.position.x < 0.3) or (dir.x > 0.3 and r.end.x - p.x < 0.3) \
			or (dir.z < -0.3 and p.z - r.position.y < 0.3) or (dir.z > 0.3 and r.end.y - p.z < 0.3)
	if not hit_wall:
		return
	rec["wall_until"] = 0
	var col := RelicDefs.color_of("knuckle_duster")
	deal_damage(en, knuckle_wall_damage)
	RelicFx.burst(host, c + dir * 0.5, col, 22, 5.0, -8.0, 0.45, 0.1, -dir, 70.0)
	RelicFx.float_text(host, c + Vector3(0.0, 1.2, 0.0), "WALL IMPACT", col, 24)

# ---------------------------------------------------------------- B1 SURGE

func _run_capacitor() -> void:
	var col := RelicDefs.color_of("capacitor_core")
	var feet := player.global_position
	var radius := capacitor_ring_radius * aoe_scale()
	RelicFx.shock_ring(host, feet + Vector3(0.0, 0.07, 0.0), radius, col, 0.5, 40.0)
	RelicFx.flash_light(host, _chest(), col, 5.0, radius * 1.8, 0.45)
	RelicFx.float_text(host, _chest() + Vector3(0.0, 1.3, 0.0), "CAPACITOR DISCHARGE // BLADE SPEED UP", col, 26)
	for e in get_enemies():
		var en := e as Node3D
		var to := en.global_position - feet
		to.y = 0.0
		if to.length() > radius:
			continue
		BossFx.lightning(host, _chest(), _center(en), col)
		deal_damage(en, capacitor_ring_damage)
		if _alive(en):
			push_enemy(en, (to.normalized() if to.length_squared() > 0.0001 else _facing()) * capacitor_ring_knockback)
			stun_enemy(en, 0.35)
	relic_triggered.emit("capacitor_core")

func _hit_sawtooth_gear(target: Node3D, _damage: float) -> bool:
	var col := RelicDefs.color_of("sawtooth_gear")
	var c := target.call("get_hit_center") as Vector3
	if _alive(target):
		target.call("take_hit", sawtooth_bonus_damage * relic_damage_multiplier)
		stun_enemy(target, sawtooth_stagger_seconds)
	RelicFx.burst(host, c, col, 12, 4.0, -5.0, 0.3, 0.07)
	var next := nearest_enemy(c, sawtooth_jump_range, [target])
	if next != null:
		BossFx.lightning(host, c, _center(next), col)
		deal_damage(next, sawtooth_jump_damage)
		if _alive(next):
			stun_enemy(next, sawtooth_stagger_seconds)
	return true

# ---------------------------------------------------------------- B2 LORD OF SNOW

func _hit_permafrost_shard(target: Node3D, _damage: float) -> bool:
	var col := RelicDefs.color_of("permafrost_shard")
	var c := target.call("get_hit_center") as Vector3
	if _hit_was_chilled and Time.get_ticks_msec() >= _permafrost_ready_msec:
		_permafrost_ready_msec = Time.get_ticks_msec() + int(permafrost_cooldown * 1000.0)
		var radius := permafrost_burst_radius * aoe_scale()
		BossFx.spike_burst(host, Vector3(c.x, target.global_position.y, c.z), radius * 0.5, col, 8, 0.8, 0.25)
		RelicFx.shock_ring(host, Vector3(c.x, target.global_position.y + 0.06, c.z), radius, col, 0.4, 30.0)
		RelicFx.burst(host, c, Color(0.9, 0.98, 1.0), 26, 5.0, -4.0, 0.45, 0.09)
		for e in get_enemies():
			var en := e as Node3D
			if en.global_position.distance_to(target.global_position) > radius:
				continue
			deal_damage(en, permafrost_burst_damage, Elements.frozen_element)
			if en != target and _alive(en):
				Elements.chill_target(en, permafrost_chill_stacks)
				_mark_chilled(en, Elements.chill_duration)
	if _alive(target):
		Elements.chill_target(target, permafrost_chill_stacks) # the game's own Chill: slow + frost overlay
		_mark_chilled(target, Elements.chill_duration)
	return true

func _run_throne_rune(t: Node3D) -> void:
	var col := RelicDefs.color_of("throne_rune")
	var c := _center(t)
	Elements.chill_target(t, 99) # the game's own Freeze (frost overlay, Shatter on the next blade hit)
	stun_enemy(t, throne_rune_freeze_seconds) # and held for the full 2.5 s
	BossFx.spike_burst(host, t.global_position, 0.9, col, 9, 1.5, throne_rune_freeze_seconds - 0.3)
	RelicFx.shock_ring(host, t.global_position + Vector3(0.0, 0.07, 0.0), 2.0, col, 0.5, 6.0)
	RelicFx.flash_light(host, c, col, 4.0, 6.0, 0.6)
	RelicFx.float_text(host, c + Vector3(0.0, 1.4, 0.0), "THRONE RUNE // FROZEN SOLID", col, 26)

func _cone_enemies(origin: Vector3, facing: Vector3, r_min: float, r_max: float, half_deg: float) -> Array:
	var out: Array = []
	var cos_limit := cos(deg_to_rad(half_deg))
	for e in get_enemies():
		var en := e as Node3D
		var to := _center(en) - origin
		if absf(to.y) > 1.8:
			continue
		to.y = 0.0
		var d := to.length()
		if d < r_min or d - 0.4 > r_max or (d > 0.9 and to.normalized().dot(facing) < cos_limit):
			continue
		if has_los(origin, _center(en)):
			out.append(en)
	return out

func _run_glacial_wave(origin: Vector3, facing: Vector3) -> void:
	var col := RelicDefs.color_of("glacial_halberd")
	await get_tree().create_timer(0.14).timeout # lands with the blade
	if not is_instance_valid(player) or not relics_poc_enabled:
		return
	var reach := glacial_wave_range * aoe_scale()
	for i in 3:
		BossFx.arc_wave(host, origin + Vector3(0.0, -0.5 + 0.3 * float(i), 0.0), facing, 1.0, reach, 55.0, col, 0.35 + 0.05 * float(i), 0.34)
	RelicFx.burst(host, origin + facing * 1.5, Color(0.9, 0.98, 1.0), 26, 7.0, -3.0, 0.4, 0.09, facing, 40.0)
	for en in _cone_enemies(origin, facing, 0.0, reach, 55.0):
		deal_damage(en, glacial_wave_damage, Elements.frozen_element)
		if _alive(en):
			Elements.chill_target(en, 1)
			_mark_chilled(en, Elements.chill_duration)
	relic_triggered.emit("glacial_halberd")

func _hit_subzero_heartstone(_target: Node3D, _damage: float) -> bool:
	return _flag("subzero_heartstone")

# ---------------------------------------------------------------- B3 CINDERMAW ENGINE 13

func _hit_optical_lens(_target: Node3D, _damage: float) -> bool:
	return _flag("optical_lens")

# ---------------------------------------------------------------- B4 BLACK KNIGHT

func _hit_dread_plume(target: Node3D, _damage: float) -> bool:
	var now := Time.get_ticks_msec()
	if not _hit_advantage or now < _plume_ready_msec:
		return false
	_plume_ready_msec = now + int(dread_plume_cooldown * 1000.0)
	var col := RelicDefs.color_of("dread_plume")
	var c := target.global_position
	var radius := dread_plume_radius * aoe_scale()
	RelicFx.shock_ring(host, c + Vector3(0.0, 0.07, 0.0), radius, col, 0.6, 5.0)
	RelicFx.flash_light(host, c + Vector3(0.0, 1.2, 0.0), col, 3.0, radius * 1.5, 0.5)
	for e in get_enemies():
		var en := e as Node3D
		var rec: Dictionary = _trk.get(en.get_instance_id(), {})
		if rec.is_empty() or en.global_position.distance_to(c) > radius or en.get("contact_damage") == null:
			continue
		if float(rec["weak_base"]) < 0.0:
			rec["weak_base"] = float(en.get("contact_damage"))
			en.set("contact_damage", float(rec["weak_base"]) * dread_plume_weaken_factor)
		rec["weak_until"] = now + int(dread_plume_weaken_seconds * 1000.0)
		RelicFx.burst(host, _center(en), col, 14, 2.5, 1.0, 0.7, 0.08)
		RelicFx.float_text(host, _center(en) + Vector3(0.0, 1.1, 0.0), "WEAKENED", col, 22)
	return true

func _hit_ashen_pommel(_target: Node3D, _damage: float) -> bool:
	return _flag("ashen_pommel")

func _run_oathbound() -> void:
	var col := RelicDefs.color_of("oathbound_seal")
	var feet := player.global_position
	var radius := oathbound_wave_radius * aoe_scale()
	RelicFx.shock_ring(host, feet + Vector3(0.0, 0.07, 0.0), radius, col, 0.8, 7.0)
	RelicFx.shock_ring(host, feet + Vector3(0.0, 0.09, 0.0), radius * 0.6, Color(1.0, 0.95, 1.0), 0.55, 14.0)
	RelicFx.flash_light(host, _chest(), col, 8.0, radius * 1.6, 0.8)
	RelicFx.burst(host, _chest(), col, 60, 9.0, -2.0, 0.7, 0.1)
	RelicFx.float_text(host, _chest() + Vector3(0.0, 1.5, 0.0), "OATHBOUND // 1 HP", col, 34)
	for e in get_enemies():
		var en := e as Node3D
		var to := en.global_position - feet
		to.y = 0.0
		if to.length() > radius:
			continue
		deal_damage(en, oathbound_wave_damage)
		if _alive(en):
			stun_enemy(en, oathbound_wave_stagger)
			push_enemy(en, (to.normalized() if to.length_squared() > 0.0001 else _facing()) * 12.0)
	relic_triggered.emit("oathbound_seal")

# ---------------------------------------------------------------- B5 UNDEAD DEMON / B9 vine whip (tethers)

## Throws a tether at `t` and drags it toward Space Nomad: up to `max_pull` metres, never closer than `stop_distance`.
func _run_tether(t: Node3D, mat: ShaderMaterial, width: float, speed: float, stop_distance: float, max_pull: float, on_done: Callable) -> void:
	var rope := RelicFx.ribbon_new(host, mat)
	var elapsed := 0.0
	while elapsed < 0.18 and _alive(t) and is_instance_valid(rope):
		await get_tree().process_frame
		if not is_instance_valid(rope) or not _alive(t):
			break
		elapsed += get_process_delta_time()
		var k := clampf(elapsed / 0.18, 0.0, 1.0)
		RelicFx.ribbon_set(rope, RelicFx.curve_points(_chest(), _chest().lerp(_center(t), k), 0.35 * (1.0 - k) + 0.05, 0.12, elapsed * 20.0), width)
	var pulled := 0.0
	var time := 0.0
	while _alive(t) and is_instance_valid(rope) and pulled < max_pull and time < 1.5:
		await get_tree().process_frame
		if not _alive(t) or not is_instance_valid(rope):
			break
		var dt := get_process_delta_time()
		time += dt
		var to := player.global_position - t.global_position
		to.y = 0.0
		var dist := to.length()
		if dist <= stop_distance:
			break
		var step := minf(minf(speed * dt, dist - stop_distance), max_pull - pulled)
		pulled += step
		shift_enemy(t, to.normalized() * step)
		RelicFx.ribbon_set(rope, RelicFx.curve_points(_chest(), _center(t), 0.05, 0.05, time * 25.0), width)
	if _alive(t) and on_done.is_valid():
		on_done.call(t)
	if is_instance_valid(rope):
		var tw := rope.create_tween()
		var fade_fn := func(v: float) -> void:
			mat.set_shader_parameter("fade", v)
		tw.tween_method(fade_fn, 1.0, 0.0, 0.25)
		tw.tween_callback(rope.queue_free)

func _fire_warden_chains() -> bool:
	var best: Node3D = null
	var best_d := warden_chains_max_range
	for e in get_enemies():
		var en := e as Node3D
		var d := _center(en).distance_to(_chest())
		if d >= warden_chains_min_range and d < best_d and has_los(_chest(), _center(en)):
			best = en
			best_d = d
	if best == null:
		return false
	var col := RelicDefs.color_of("warden_chains")
	var arrive := func(t: Node3D) -> void:
		stun_enemy(t, 0.4)
		RelicFx.burst(host, _center(t), col, 18, 4.0, -5.0, 0.4, 0.08)
		RelicFx.float_text(host, _center(t) + Vector3(0.0, 1.0, 0.0), "CHAINED", col, 24)
	for i in 2: # two spectral chains, as on the sheet icon
		var mat := RelicFx.ribbon_material(Color(0.85, 1.0, 0.98), col, 60.0)
		_run_tether(best, mat, 0.09, warden_chains_pull_speed if i == 0 else 0.0, warden_chains_stop_distance, 99.0 if i == 0 else 0.0, arrive if i == 0 else Callable())
	return true

func _fire_vine_whip() -> bool:
	var near: Array = []
	for e in get_enemies():
		var en := e as Node3D
		if _center(en).distance_to(_chest()) <= vine_whip_range and has_los(_chest(), _center(en)):
			near.append(en)
	if near.is_empty():
		return false
	var t := near[randi() % near.size()] as Node3D
	var col := RelicDefs.color_of("vine_whip")
	var mat := RelicFx.ribbon_material(Color(0.5, 1.0, 0.3), Color(0.05, 0.4, 0.08), 22.0, false)
	mat.set_shader_parameter("flow", 1.5)
	var arrive := func(en: Node3D) -> void:
		Elements.poison_target(en, vine_whip_poison_damage, 0) # the game's own neon-green Poison DoT
		RelicFx.burst(host, _center(en), Elements.poison_element_color, 16, 3.5, -4.0, 0.45, 0.08)
		RelicFx.float_text(host, _center(en) + Vector3(0.0, 1.0, 0.0), "LASHED // POISONED", col, 22)
	_run_tether(t, mat, 0.14, 14.0, 1.8, vine_whip_pull_distance, arrive)
	return true

# ---------------------------------------------------------------- B6 MUTANT ZOMBIE

func _run_cryo_spine() -> void:
	var col := RelicDefs.color_of("cryo_spine")
	var feet := player.global_position
	var radius := cryo_spine_radius * aoe_scale()
	BossFx.spike_burst(host, feet, radius * 0.6, col, 12, 1.3, 0.4)
	RelicFx.shock_ring(host, feet + Vector3(0.0, 0.07, 0.0), radius, col, 0.4, 30.0)
	RelicFx.flash_light(host, _chest(), col, 4.0, radius * 1.6, 0.4)
	for e in get_enemies():
		var en := e as Node3D
		var to := en.global_position - feet
		to.y = 0.0
		if to.length() > radius:
			continue
		deal_damage(en, cryo_spine_damage)
		if _alive(en):
			push_enemy(en, (to.normalized() if to.length_squared() > 0.0001 else _facing()) * cryo_spine_knockback)
	relic_triggered.emit("cryo_spine")

func _hit_crystal_gauntlet(target: Node3D, _damage: float) -> bool:
	var now := Time.get_ticks_msec()
	if now - _gaunt_msec > int(crystal_gauntlet_chain_seconds * 1000.0):
		_gaunt_n = 0
	_gaunt_msec = now
	_gaunt_n += 1
	if _gaunt_n < maxi(crystal_gauntlet_every_n_hits, 1):
		return false
	_gaunt_n = 0
	var col := RelicDefs.color_of("crystal_gauntlet")
	var c := target.call("get_hit_center") as Vector3
	var ground := Vector3(c.x, target.global_position.y, c.z)
	var radius := crystal_gauntlet_radius * aoe_scale()
	BossFx.spike_burst(host, ground, radius * 0.55, col, 10, 1.2, 0.3)
	RelicFx.shock_ring(host, ground + Vector3(0.0, 0.07, 0.0), radius, col, 0.4, 22.0)
	RelicFx.burst(host, c, col, 34, 6.5, -6.0, 0.5, 0.1)
	RelicFx.flash_light(host, c, col, 5.0, radius * 1.8, 0.4)
	RelicFx.float_text(host, c + Vector3(0.0, 1.3, 0.0), "CRYSTAL DETONATION", col, 26)
	for e in get_enemies():
		var en := e as Node3D
		if en.global_position.distance_to(ground) <= radius:
			deal_damage(en, crystal_gauntlet_damage)
	return true

func _hit_skull_visor(_target: Node3D, _damage: float) -> bool:
	return false # the execute runs at the end of notify_melee_hit, after every bonus has landed

# ---------------------------------------------------------------- B7 CYBORG PIRATE CAPTAIN

func _run_cutlass_trail(origin: Vector3, facing: Vector3) -> void:
	var col := RelicDefs.color_of("cutlass_core")
	var outer := _blade_reach + melee_reach_bonus() + cutlass_trail_extra_reach
	var linger := maxf(cutlass_trail_linger, 0.1)
	for i in 3:
		BossFx.arc_wave(host, origin + Vector3(0.0, -0.25 + 0.2 * float(i), 0.0), facing, outer - 0.5 + 0.2 * float(i), outer - 0.3 + 0.2 * float(i), 72.0, col, linger + 0.1, 0.16)
	var struck := {}
	var waited := 0.0
	for wait in [0.18, linger - 0.18]:
		var w: float = maxf(wait, 0.05)
		await get_tree().create_timer(w).timeout
		waited += w
		if not is_instance_valid(player) or not relics_poc_enabled:
			return
		for en in _cone_enemies(origin, facing, _blade_reach + melee_reach_bonus() + 0.4, outer, 72.0):
			var id := (en as Node3D).get_instance_id()
			if struck.has(id):
				continue
			struck[id] = true
			deal_damage(en, _blade_damage * cutlass_trail_damage_fraction, Elements.starting_weapon_element)
			RelicFx.burst(host, _center(en), col, 12, 3.5, -4.0, 0.35, 0.08)
			relic_triggered.emit("cutlass_core")

func _fire_scrap_fan() -> void:
	var col := RelicDefs.color_of("scrap_trigger")
	var dir := _facing()
	var from := _chest() + dir * 0.5
	RelicFx.muzzle_blast(host, from, dir)
	RelicFx.float_text(host, from + Vector3(0.0, 1.1, 0.0), "SCRAP TRIGGER", col, 24)
	var n := maxi(scrap_trigger_projectiles, 1)
	for i in n:
		var frac := (float(i) / float(n - 1) - 0.5) if n > 1 else 0.0
		var v := dir.rotated(Vector3.UP, deg_to_rad(scrap_trigger_spread_degrees) * frac) * scrap_trigger_speed
		_spawn_projectile(RelicProjectile.Kind.PELLET, "scrap_trigger", from, v, {
			"damage": scrap_trigger_damage, "knockback": 4.0, "spin": 12.0, "color": col, "hit_radius": 0.7,
			"lifetime": scrap_trigger_range / maxf(scrap_trigger_speed, 1.0), "custom_model": BossFx.scrap_slug(col)})
	relic_triggered.emit("scrap_trigger")

# ---------------------------------------------------------------- B8 YETI

func _fire_frost_fang() -> bool:
	var list := get_enemies()
	if list.is_empty():
		return false
	_frost_fang_last_msec = Time.get_ticks_msec()
	var stars = host.get_tree().root.find_child("WeaponSpecials", true, false)
	var col := RelicDefs.color_of("frost_fang")
	var feet := player.global_position
	for i in 3:
		RelicFx.shock_ring(host, feet + Vector3(0.0, 0.07 + 0.02 * float(i), 0.0), (5.0 + 4.0 * float(i)) * aoe_scale(), col, 0.5 + 0.2 * float(i), 26.0)
	RelicFx.burst(host, _chest(), Color(0.9, 0.98, 1.0), 50, 9.0, -1.0, 0.7, 0.1, _facing(), 80.0)
	RelicFx.float_text(host, _chest() + Vector3(0.0, 1.4, 0.0), "HOWLING FROST", col, 28)
	for e in list:
		var en := e as Node3D
		stun_enemy(en, frost_fang_stun_seconds)
		if stars != null and stars.has_method("show_stun_stars") and not control_immune(en):
			stars.call("show_stun_stars", en, frost_fang_stun_seconds)
		_mark_chilled(en, frost_fang_stun_seconds)
		RelicFx.burst(host, _center(en), col, 14, 2.5, -2.0, 0.6, 0.08)
	return true

func _hit_knuckle_duster(target: Node3D, _damage: float) -> bool:
	if not _alive(target):
		return false
	var dir := target.global_position - player.global_position
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.0001 else _facing()
	push_enemy(target, dir * knuckle_base_knockback * knuckle_knockback_multiplier)
	var rec: Dictionary = _trk.get(target.get_instance_id(), {})
	if not rec.is_empty():
		rec["wall_dir"] = dir
		rec["wall_until"] = Time.get_ticks_msec() + 600
	return true

# ---------------------------------------------------------------- B9 BARK SENTINEL

func _run_root_seed(t: Node3D) -> void:
	var col := RelicDefs.color_of("root_seed")
	slow_enemy(t, 0.0, root_seed_root_seconds) # rooted: it cannot leave the spot, but can still act
	Elements.poison_target(t, root_seed_poison_damage, 0) # the game's own neon-green Poison DoT
	var st := _st(t)
	if st["wrap"] == null:
		st["wrap"] = RelicFx.vine_wrap(host)
		(st["wrap"] as Node3D).global_position = _center(t)
	BossFx.spike_burst(host, t.global_position, 0.8, col, 7, 0.9, root_seed_root_seconds - 0.4, true)
	RelicFx.burst(host, t.global_position + Vector3(0.0, 0.3, 0.0), Elements.poison_element_color, 26, 4.0, -5.0, 0.6, 0.09, Vector3.UP, 50.0)
	RelicFx.shock_ring(host, t.global_position + Vector3(0.0, 0.07, 0.0), 1.8, col, 0.5, 9.0)
	RelicFx.float_text(host, _center(t) + Vector3(0.0, 1.4, 0.0), "ROOTED // POISONED", col, 26)

func _hit_canopy_prism(target: Node3D, _damage: float) -> bool:
	if not _flag("canopy_prism"):
		return false
	var c := target.call("get_hit_center") as Vector3
	var cols := [Color(1.0, 0.35, 0.2), Color(0.35, 1.0, 0.3), Color(0.3, 0.6, 1.0)]
	for i in 3:
		var col: Color = cols[i]
		RelicFx.burst(host, c, col, 8, 4.5, -2.0, 0.35, 0.07, Vector3.UP.rotated(Vector3.FORWARD, (float(i) - 1.0) * 1.1), 20.0)
	RelicFx.float_text(host, c + Vector3(0.0, 1.6, 0.0), "PRISM x%.2f" % canopy_prism_multiplier, RelicDefs.color_of("canopy_prism"), 24)
	return true
