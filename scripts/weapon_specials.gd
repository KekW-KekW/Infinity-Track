extends Node
## weapon_specials.gd: the special rules of the Dec 16 weapon overhaul, used by weapon_archetype_combat.gd (one per car,
## child "WeaponSpecials" of the combat node). Every number is an export below.
##   WHIP        quick click = 5% stun. Hold to charge (the screen shakes harder as it builds): 30% at 2 s, 40% at 3 s,
##               50% at 4 s, interpolated (bosses capped at 30%). Stun = 1 s. Every lash plays a whip crack.
##   KUSARIGAMA  same hold-to-charge, but charging builds BLEED instead of stun: quick 4, 2 s 15, 3 s 20, 4 s 25 at Rare,
##               +2 per rarity above Rare. A Poison kusarigama poisons instead (the charge scales the poison).
##   BLEED       a hidden meter per enemy (shown as a small red bar above it while it has any). At bleed_threshold (100)
##               it bursts for 20% of the enemy's max HP (+2 points per rarity above Rare) and resets.
##   HARPOON     5 throws, then it breaks. Hooks a regular enemy and reels it in for 20% of its max HP (Common to Rare),
##               25% Epic, 30% Legendary, and always applies its status (Chill -> freeze, Bleed, Poison).
##               A harpoon that hits a boss shatters on the spot (no damage, no pull) and is gone.
##   STUN        the enemy stops moving / attacking (process off, animations paused) for the duration.

const INVENTORY_META_KEY := "infinity_train_inventory_state"

@export_group("Charge (whip / kusarigama)")
## Held for less than this (s) = a quick click attack.
@export var quick_max_hold: float = 0.25
## Charging longer than this adds nothing more.
@export var charge_max_time: float = 4.0
## Camera shake (metres of offset) at full charge; it builds up from 0 while the button is held.
@export var charge_shake_max: float = 0.07
## Shake starts after this much hold time (s), so quick clicks never shake.
@export var charge_shake_delay: float = 0.25

@export_group("Whip")
## Stun chance of a quick click lash (regular enemies and bosses).
@export_range(0.0, 1.0, 0.01) var whip_quick_stun_chance: float = 0.05
## Charged stun chance: x = seconds held, y = chance. Between points it is interpolated; under the first point it ramps up
## from whip_quick_stun_chance.
@export var whip_charge_stun_points: PackedVector2Array = PackedVector2Array([Vector2(2.0, 0.30), Vector2(3.0, 0.40), Vector2(4.0, 0.50)])
## Bosses (and the Forest Monster) never have more than this stun chance.
@export_range(0.0, 1.0, 0.01) var whip_boss_stun_cap: float = 0.30
## Seconds a stun lasts.
@export var whip_stun_duration: float = 1.0
## Volume (dB) of the whip crack.
@export var whip_crack_volume_db: float = -2.0

@export_group("Kusarigama Bleed")
## Bleed an enemy can take before it bursts (every enemy, for now).
@export var bleed_threshold: float = 100.0
## Rarity the values below belong to (2 = Rare, the kusarigama's lowest rarity).
@export_range(0, 4) var kusarigama_base_rarity: int = 2
## Bleed buildup of a quick click hit.
@export var kusarigama_bleed_quick: float = 4.0
## Charged buildup: x = seconds held, y = bleed. Interpolated like the whip's stun chance.
@export var kusarigama_bleed_points: PackedVector2Array = PackedVector2Array([Vector2(2.0, 15.0), Vector2(3.0, 20.0), Vector2(4.0, 25.0)])
## Added to every buildup value per rarity above kusarigama_base_rarity.
@export var bleed_buildup_per_rarity: float = 2.0
## Burst damage as a fraction of the enemy's max HP at the base rarity.
@export var bleed_burst_fraction: float = 0.10
## Added to the burst fraction per rarity tier (0.02 = +2 percentage points); lower tiers lose it too, so every item scales.
@export var bleed_burst_per_rarity: float = 0.02
## Poison kusarigama: the poison's strength is the hit damage x (1 + this x the bleed it would have built / 10).
@export var kusarigama_poison_charge_scale: float = 0.25
## Show the small red bleed bar above an enemy that has bleed buildup.
@export var show_bleed_meter: bool = true
## Bleed lost per second (0 = it stays until it bursts).
@export var bleed_decay_per_second: float = 0.0

@export_group("Bleed weapons (any weapon with the Bleed status)")
## Bleed a Bleed weapon adds per hit (the battleaxe, kusarigama and harpoon keep their own numbers).
@export var weapon_bleed_per_hit: float = 20.0
## Bleed a Bleed gun adds per bullet (guns fire fast, so less per hit) ...
@export var gun_bleed_per_hit: float = 6.0
## ... but its burst takes this much more of the enemy's max HP than a normal weapon's bleed burst.
@export var gun_bleed_burst_multiplier: float = 1.5
@export var gun_ids: PackedStringArray = PackedStringArray(["pistol", "six_shooter", "machine_gun", "shotgun", "sniper_rifle"])

@export_group("Battleaxe")
## Bleed a Bleed battleaxe adds per hit at Rare (its lowest rarity); +bleed_buildup_per_rarity per rarity above.
@export var battleaxe_bleed_per_hit: float = 33.0
@export_range(0, 4) var battleaxe_base_rarity: int = 2

@export_group("Harpoon")
## Throws before a harpoon breaks.
@export var harpoon_uses: int = 5
## Damage as a fraction of the enemy's max HP, per rarity (Common, Uncommon, Rare, Epic, Legendary).
@export var harpoon_hp_fraction: PackedFloat32Array = PackedFloat32Array([0.20, 0.20, 0.20, 0.25, 0.30])
## Bleed a Bleed harpoon adds per hit.
@export var harpoon_bleed_buildup: float = 25.0
## A Chill harpoon freezes the enemy outright (off = one Chill stack).
@export var harpoon_chill_freezes: bool = true

@export_group("Boomerang")
## Click = curve left; hold at least this long (s) = curve right (thrown on release).
@export var boomerang_hold_time: float = 0.25
## Seconds one full curve takes (out to its range).
@export var boomerang_curve_time: float = 1.0
## How far (m) the curve bows out to the side.
@export var boomerang_curve_width: float = 3.0
## Most enemy-to-enemy bounces in one throw before it heads home.
@export var boomerang_max_bounces: int = 12
## Flight speed on the way back, x the outbound speed.
@export var boomerang_return_speed_scale: float = 1.3

@export_group("Bow")
## A click (released before charge.quick_max_hold) shoots this far (m): about the Lance's reach.
@export var bow_min_range: float = 4.4
## Range gained per second the shot is held (m/s). It keeps growing until bow_max_range.
@export var bow_range_per_second: float = 12.0
## Hard cap (m) however long it is held: about the Undead Asylum courtyard end to end (52 m).
@export var bow_max_range: float = 52.0
## Arrow speed at the shortest and the longest draw (m/s).
@export var bow_min_speed: float = 22.0
@export var bow_max_speed: float = 62.0
## Arrow drop (m) by the end of its flight, at the shortest and the longest draw. Always a little; never lofted.
@export var bow_min_drop: float = 0.0 # Dec 20: user wants the bow dead straight (was 0.12 / 0.6)
@export var bow_max_drop: float = 0.0

@export_group("Guns")
## Bullet guns (pistol, machine gun, shotgun, sniper) fire at the point under the crosshair, up/down included.
@export var guns_fire_where_aimed: bool = true
## How far (m) the aim ray looks for what the crosshair is on.
@export var gun_aim_max_distance: float = 150.0
## Key that reloads a magazine gun (an empty click also reloads). Magazine sizes: WeaponDrops.gun_magazines.
@export var reload_key: Key = KEY_R
## Recoil settles back this fast (deg/s), starting this long (s) after the last shot. Dragging the mouse down
## counters it and uses up what would have settled back.
@export var recoil_recover_speed_deg: float = 16.0
@export var recoil_recover_delay: float = 0.14
## Most the aim can climb from recoil before it stops adding (deg).
@export var recoil_max_climb_deg: float = 32.0
## Shoot / reload clips (first file that exists wins).
@export var pistol_shoot_clip_paths: PackedStringArray = PackedStringArray(["res://animations/item_anims/pistol_shoot.res"])
@export var rifle_shoot_clip_paths: PackedStringArray = PackedStringArray(["res://animations/item_anims/rifle_fire.res", "res://animations/item_anims/pistol_shoot.res"])
@export var pistol_reload_clip_paths: PackedStringArray = PackedStringArray(["res://animations/item_anims/pistol_reload.res"])
@export var rifle_reload_clip_paths: PackedStringArray = PackedStringArray(["res://animations/item_anims/rifle_reload.res", "res://animations/item_anims/pistol_reload.res"])
@export_subgroup("Pistol")
## Semi-auto: one shot per click, as fast as you click (this is only the floor between shots).
@export var pistol_fire_interval: float = 0.09
## Aim kick per shot (deg up) and random sideways wobble (deg, either way).
@export var pistol_recoil_kick_deg: float = 3.4
@export var pistol_recoil_yaw_deg: float = 0.7
@export var pistol_reload_time: float = 1.4
@export_subgroup("Six-Shooter")
## Semi-auto revolver: one round per click (this is the floor between shots).
@export var six_shooter_fire_interval: float = 0.3
## Aim kick per shot (deg up) and random sideways wobble (deg, either way).
@export var six_shooter_recoil_kick_deg: float = 4.6
@export var six_shooter_recoil_yaw_deg: float = 0.9
## Reload is round by round: this is the time to thumb ONE round into the cylinder (6 rounds + 48 reserve).
@export var six_shooter_reload_time_per_round: float = 0.55
## Spin reload: turns the cylinder makes for each round loaded, and for the flourish after the last round.
@export var six_shooter_reload_spin_turns: float = 1.0
@export var six_shooter_reload_final_spin_turns: float = 2.5
## Innate base Bleed of the Six-Shooter: Bleed added per shot that hits (flat, every rarity).
@export var six_shooter_bleed_per_shot: float = 25.0
@export_subgroup("Machine Gun")
## Fully automatic with a set recoil pattern: per shot (sideways deg, x the kick up). Past the end the last 8 repeat.
@export var machine_gun_recoil_kick_deg: float = 0.9
@export var machine_gun_recoil_pattern: PackedVector2Array = PackedVector2Array([Vector2(0.0, 1.35), Vector2(0.0, 1.25), Vector2(0.1, 1.15),
		Vector2(0.2, 1.05), Vector2(0.35, 1.0), Vector2(0.4, 0.95), Vector2(0.3, 0.9), Vector2(0.1, 0.85), Vector2(-0.15, 0.8),
		Vector2(-0.35, 0.75), Vector2(-0.45, 0.72), Vector2(-0.35, 0.7), Vector2(-0.1, 0.7), Vector2(0.15, 0.7), Vector2(0.35, 0.7), Vector2(0.4, 0.7)])
@export var machine_gun_reload_time: float = 2.3
@export_subgroup("Shotgun")
## Click = spread: one pellet dead on the crosshair + the rest in a ring this wide (deg). Hold = slug.
@export var shotgun_pellets: int = 6
@export var shotgun_ring_deg: float = 5.0
@export var shotgun_recoil_kick_deg: float = 5.5
## Hold at least this long (s) to fire a slug instead.
@export var shotgun_slug_hold_time: float = 0.3
## Slug damage = this x a full spread (every pellet landing).
@export var shotgun_slug_damage_vs_spread: float = 2.0
@export var shotgun_slug_range: float = 30.0
@export var shotgun_slug_speed: float = 70.0
## Slug drop (m) by the end of its range: a little, less than an arrow.
@export var shotgun_slug_drop: float = 0.3
@export var shotgun_reload_time: float = 2.0
@export_subgroup("Sniper Rifle")
## Hold right click to scope in: camera field of view while scoped, how fast it zooms, aim sensitivity x FOV ratio.
@export var sniper_zoom_fov: float = 18.0
## Right click toggles zoom steps: x this multiple of the base zoom (1st click, 2nd click); 3rd click returns to hip fire.
@export var sniper_zoom_step1_mult: float = 1.5
@export var sniper_zoom_step2_mult: float = 2.2
@export var sniper_zoom_speed: float = 12.0
@export var sniper_scaled_sensitivity: bool = true
## Headshot damage multiplier (sniper only). Every enemy gets a rough head zone: the top of its model.
@export var sniper_headshot_multiplier: float = 3.0
## Head zone size = this x the enemy's model height (clamped), and a little leeway on top.
@export var sniper_head_size_of_height: float = 0.13
@export var sniper_head_radius_min: float = 0.15
@export var sniper_head_radius_max: float = 0.75
@export var sniper_head_leeway: float = 1.2
@export var sniper_recoil_kick_deg: float = 6.0
@export var sniper_reload_time: float = 2.6
## Scope overlay: dark rim outside a circle of this fraction of the screen height, plus fine reticle lines.
@export var scope_circle_fraction: float = 0.46
@export var scope_rim_color: Color = Color(0.0, 0.0, 0.0, 0.94)
@export var scope_line_color: Color = Color(0.05, 0.05, 0.05, 0.9)

@export_group("Grenade Rules")
## Standard blast radius (ft): about the area around Space Nomad when thrown at your feet. 1 ft = 0.3048 m.
@export var base_grenade_radius_feet: float = 6.0
@export var feet_to_meters: float = 0.3048
## Radius x base per throwable (frag, pipe bomb, dynamite, molotov = 1x).
@export var frag_radius_multiplier: float = 1.0
@export var pipe_bomb_radius_multiplier: float = 1.0
@export var dynamite_radius_multiplier: float = 1.0
@export var molotov_radius_multiplier: float = 1.0
@export var flashbang_radius_multiplier: float = 2.0
@export var incendiary_radius_multiplier: float = 2.0
@export var caltrops_radius_multiplier: float = 2.0
@export var smoke_radius_multiplier: float = 3.0
## Fired from the grenade launcher, every throwable goes off the moment it hits something.
@export var launcher_instant_activate: bool = true
@export_subgroup("Frag")
## Seconds after it first touches the floor before it explodes.
@export var frag_fuse_after_floor_hit: float = 1.2
@export_subgroup("Pipe Bomb")
@export var pipe_bomb_sticks_to_surface: bool = true
## The timer starts the moment you start charging the throw, and it goes off when it ends: in your hand or not.
@export var pipe_bomb_fuse_duration: float = 5.0
## After this many seconds the beeps speed up.
@export var pipe_bomb_fast_beep_threshold: float = 3.0
@export var pipe_bomb_beep_interval: float = 1.0
@export var pipe_bomb_fast_beep_interval: float = 0.3
@export var pipe_bomb_beep_volume_db: float = -6.0
## Space Nomad takes this much damage (HP) if inside its blast.
@export var pipe_bomb_self_damage_enabled: bool = true
@export var pipe_bomb_self_damage: float = 35.0
@export_subgroup("Dynamite")
@export var dynamite_sticks_to_surface: bool = true
@export var dynamite_fuse_after_floor_hit: float = 1.2
@export_subgroup("Flashbang")
@export var flashbang_explode_on_floor_touch: bool = true
## Stuns everything caught, bosses included.
@export var flashbang_stun_duration: float = 1.5
@export_subgroup("Smoke")
## While inside the cloud, nobody (player or enemy) can be hit: attacks miss.
@export var smoke_duration: float = 3.0
@export var smoke_blocks_hits: bool = true
@export_subgroup("Incendiary")
## Seconds after it first hits a surface before it bursts into fire.
@export var incendiary_fuse_duration: float = 1.5
## An incendiary touching a smoke cloud sets the whole cloud on fire.
@export var ignite_smoke_on_contact: bool = true
@export_subgroup("Molotov")
@export var molotov_explode_immediately: bool = true
@export_subgroup("Caltrops")
## The bag bursts on landing into this many mini caltrops, spread over the caltrops radius.
@export var caltrops_mini_count: int = 10
## Each mini caltrop's trigger radius (m), how much it slows (move speed x) and its damage (x weapon damage).
@export var caltrops_mini_radius: float = 0.45
@export var caltrops_slow_factor: float = 0.45
@export var caltrops_slow_seconds: float = 1.5
@export var caltrops_damage: float = 0.4

@export_group("Throwing Weapons (Category 7)")
## Tap = quick cast, hold = aim: a trajectory preview shows while held and the range grows to the max.
## Stack caps and allowed rarities: WeaponDrops.throwable_stack_max / min_rarity. Each throw uses one from the stack.
@export var tier_7_1_ids: PackedStringArray = PackedStringArray(["throwing_knife", "dart", "shuriken", "kunai"])
@export var tier_7_2_ids: PackedStringArray = PackedStringArray(["tomahawk", "chakram", "pilum"])
@export var tier_7_3_ids: PackedStringArray = PackedStringArray(["javelin", "throwing_club", "bolas"])
## 7.1 straight line (then drops off), 7.2 slight bow-style arc, 7.3 bigger grenade-style arc.
@export var tier_7_1_max_range_feet: float = 20.0
@export var tier_7_2_max_range_feet: float = 30.0
@export var tier_7_3_max_range_feet: float = 40.0
## Flight time to the aimed point = that tier's melee swing duration (s).
@export var tier_1_swing_duration: float = 0.65
@export var tier_2_swing_duration: float = 0.8
@export var tier_3_swing_duration: float = 1.15
## Quick cast lands at this fraction of the max range; holding reaches the max after throw7_full_draw_time (s).
@export var throw7_quick_range_fraction: float = 0.5
@export var throw7_full_draw_time: float = 1.0
## Arc gravity (m/s2): bigger = taller arc for the same flight time. 7.1 drops with tier_7_1_drop_gravity past its range.
## Dec 20: these fly dead straight (no arc, same speed and range as their tier) and only drop off past their range.
@export var tier_7_straight_ids: PackedStringArray = PackedStringArray(["chakram", "pilum", "throwing_club"])
@export var tier_7_2_arc_gravity: float = 7.0
@export var tier_7_3_arc_gravity: float = 16.0
@export var tier_7_1_drop_gravity: float = 22.0
## 7.1 damage (x weapon base): the dagger's.
@export var tier_7_1_damage: float = 1.0
@export var tomahawk_ricochet_radius_feet: float = 10.0
@export var tomahawk_ricochets: int = 1
## Chakram / throwing club: on a hit they pop up, then hurt whatever they fall onto.
@export var chakram_bounce_up_speed: float = 5.5
@export var chakram_bounce_forward_keep: float = 0.15
@export var throwing_club_stun_duration: float = 1.0
@export var pilum_max_pierce_targets: int = 2
@export var javelin_max_pierce_targets: int = 4
## Pilum / javelin hit width x the normal projectile hit radius (long shafts catch overlapping targets).
@export var pilum_hit_radius_scale: float = 1.15
@export var javelin_hit_radius_scale: float = 1.3
## Bolas: wraps everything within the base grenade radius (base_grenade_radius_feet), bosses included.
@export var bolas_stun_duration: float = 2.0

@export_group("Throwables (explosives)")
## These throw like the bow: a click lobs it just in front of you, holding throws it further. A glowing arc shows where it lands.
@export var throw_charge_ids: PackedStringArray = PackedStringArray(["frag_grenade", "pipe_bomb", "dynamite", "flashbang", "smoke_grenade", "incendiary_grenade", "molotov", "caltrops"])
## Click throw distance (m), gained per second held (m/s), and the cap as x each throwable's own range.
@export var throw_min_distance: float = 1.5
@export var throw_range_per_second: float = 7.0
@export var throw_max_range_scale: float = 1.0
@export var show_throw_arc: bool = true
@export var throw_arc_dots: int = 34
@export var throw_arc_dot_size: float = 0.055
@export var throw_arc_color: Color = Color(1.0, 0.55, 0.15, 0.95)
@export var throw_arc_land_color: Color = Color(1.0, 0.3, 0.1, 0.9)
## Longest flight (s) the arc preview follows.
@export var throw_arc_max_time: float = 3.0

@export_group("Crosshair (aimed weapons)")
## Shown while any weapon marked "aimed" (the bow) is equipped: a dot inside an empty circle.
@export var show_crosshair: bool = true
@export var crosshair_radius: float = 13.0
@export var crosshair_ring_width: float = 2.0
@export var crosshair_dot_radius: float = 2.4
@export var crosshair_color: Color = Color(1.0, 1.0, 1.0, 0.92)
@export var crosshair_outline_color: Color = Color(0.0, 0.0, 0.0, 0.55)
## The crosshair sits on the point the arrow would land at the current draw (true) or stays at screen centre (false).
@export var crosshair_follows_range: bool = true

@export_group("Chainsaw")
## Seconds of ripcord pulling before the chainsaw runs (no fuel used while pulling).
@export var chainsaw_ripcord_time: float = 1.0
## Seconds between damage ticks while running (the chainsaw's attack speed).
@export var chainsaw_tick_time: float = 0.3
## Length (m) of the straight cutting line in front of Space Nomad.
@export var chainsaw_reach: float = 2.6
## Width (m) of the cutting line.
@export var chainsaw_width: float = 1.0
## Damage of one tick (before rarity / element; the archetype damage x this).
@export var chainsaw_tick_damage_scale: float = 1.0
## Engine volume (dB) while running, and the ripcord pull's.
@export var chainsaw_engine_volume_db: float = -9.0
@export var chainsaw_ripcord_volume_db: float = -5.0

var _stuns: Dictionary = {}   # instance id -> {node, until, anims: Array}
var _stars: Dictionary = {}   # instance id -> {node, stars, until}  circling yellow stun stars
var _bleed: Dictionary = {}   # instance id -> {node, value, meter}
var _shake_cam: Camera3D
var _shake_base: Vector2 = Vector2.ZERO
static var _crack: AudioStreamWAV
static var _beep: AudioStreamWAV
static var _engine: AudioStreamWAV
static var _ripcord: AudioStreamWAV
static var _meter_shader: Shader

# ---------------------------------------------------------------- curves

## Value of a charge curve at `held` seconds: `quick` below quick_max_hold, ramps to the first point, then point to point.
## Recoil per shot for gun `id`, shot number `n` in the current burst: Vector2(sideways deg, up deg).
func recoil_of(id: String, n: int) -> Vector2:
	match id:
		"pistol":
			return Vector2(randf_range(-pistol_recoil_yaw_deg, pistol_recoil_yaw_deg), pistol_recoil_kick_deg)
		"six_shooter":
			return Vector2(randf_range(-six_shooter_recoil_yaw_deg, six_shooter_recoil_yaw_deg), six_shooter_recoil_kick_deg)
		"machine_gun":
			var pat := machine_gun_recoil_pattern
			if pat.is_empty():
				return Vector2(0.0, machine_gun_recoil_kick_deg)
			var i := n if n < pat.size() else pat.size() - mini(8, pat.size()) + (n - pat.size()) % mini(8, pat.size())
			return Vector2(pat[i].x, pat[i].y * machine_gun_recoil_kick_deg)
		"shotgun":
			return Vector2(randf_range(-0.6, 0.6), shotgun_recoil_kick_deg)
		"sniper_rifle":
			return Vector2(randf_range(-0.4, 0.4), sniper_recoil_kick_deg)
	return Vector2.ZERO

func reload_time_of(id: String) -> float:
	match id:
		"pistol": return pistol_reload_time
		"six_shooter": return six_shooter_reload_time_per_round
		"machine_gun": return machine_gun_reload_time
		"shotgun": return shotgun_reload_time
		"sniper_rifle": return sniper_reload_time
	return 1.5

## Shotgun slug overrides for the projectile (range, speed, small drop).
func slug_shot() -> Dictionary:
	var t := shotgun_slug_range / maxf(shotgun_slug_speed, 0.1)
	return {"range": shotgun_slug_range, "speed": shotgun_slug_speed, "gravity": 2.0 * shotgun_slug_drop / maxf(t * t, 0.0001), "no_loft": true}

## Rough head zone of an enemy for sniper headshots: Vector4(x, y, z, radius) in world space.
## An enemy can give its own with get_head_center() / meta "head_radius"; otherwise the top of its visible model.
## The height is measured once and cached (meta "sniper_head"), the zone then follows the enemy around.
func head_zone(t: Node3D) -> Vector4:
	var c: Vector3 = t.call("get_hit_center") if t.has_method("get_hit_center") else t.global_position + Vector3(0, 1, 0)
	if t.has_method("get_head_center"):
		var hc: Vector3 = t.call("get_head_center")
		return Vector4(hc.x, hc.y, hc.z, float(t.get_meta("head_radius", 0.3)))
	if not t.has_meta("sniper_head"):
		var box := AABB()
		var any := false
		for mi in t.find_children("*", "VisualInstance3D", true, false):
			var v := mi as VisualInstance3D
			if v == null or not v.is_visible_in_tree() or v is Light3D or v is GPUParticles3D or v is CPUParticles3D:
				continue
			var b := v.global_transform * v.get_aabb()
			box = b if not any else box.merge(b)
			any = true
		var h := box.end.y - t.global_position.y if any else (c.y - t.global_position.y) * 2.0
		h = maxf(h, 0.4)
		var r := clampf(h * sniper_head_size_of_height, sniper_head_radius_min, sniper_head_radius_max)
		t.set_meta("sniper_head", Vector2(h - r, r))
	var hr: Vector2 = t.get_meta("sniper_head")
	return Vector4(c.x, t.global_position.y + hr.x, c.z, hr.y * sniper_head_leeway)

## Category 7 tier of a weapon id (1, 2, 3) or 0.
func throw7_tier(id: String) -> int:
	if tier_7_1_ids.has(id):
		return 1
	if tier_7_2_ids.has(id):
		return 2
	if tier_7_3_ids.has(id):
		return 3
	return 0

## Flight plan of a category 7 throw held `held` s: {dist, time, gravity, straight, drop_gravity}. Launch is 1.25 m above
## the floor; arcs land back on the floor at `dist` after `time`.
func throw7_plan(id: String, held: float) -> Dictionary:
	var tier := throw7_tier(id)
	var max_ft: float = [0.0, tier_7_1_max_range_feet, tier_7_2_max_range_feet, tier_7_3_max_range_feet][tier]
	var max_m := max_ft * feet_to_meters
	var quick := max_m * throw7_quick_range_fraction
	var dist := quick if held < quick_max_hold else lerpf(quick, max_m, clampf(held / maxf(throw7_full_draw_time, 0.01), 0.0, 1.0))
	var t: float = [0.0, tier_1_swing_duration, tier_2_swing_duration, tier_3_swing_duration][tier]
	var g: float = [0.0, 0.0, tier_7_2_arc_gravity, tier_7_3_arc_gravity][tier]
	return {"dist": dist, "time": maxf(t, 0.05), "gravity": g, "straight": tier == 1 or tier_7_straight_ids.has(id), "drop_gravity": tier_7_1_drop_gravity, "launch_height": 1.25}

## Throw distance (m) for a throwable held `held` seconds; `own_range` = its archetype range.
func throw_distance(held: float, own_range: float) -> float:
	var cap := maxf(own_range * throw_max_range_scale, throw_min_distance)
	if held < quick_max_hold:
		return minf(throw_min_distance, cap)
	return minf(throw_min_distance + held * throw_range_per_second, cap)

## Bow range (m) after holding `held` seconds (quick click = min range).
func bow_range(held: float) -> float:
	if held < quick_max_hold:
		return bow_min_range
	return minf(bow_min_range + held * bow_range_per_second, bow_max_range)

## Bow shot overrides for the projectile: range, speed and a small drop.
func bow_shot(held: float) -> Dictionary:
	var r := bow_range(held)
	var k := clampf((r - bow_min_range) / maxf(bow_max_range - bow_min_range, 0.01), 0.0, 1.0)
	var spd := lerpf(bow_min_speed, bow_max_speed, k)
	var drop := lerpf(bow_min_drop, bow_max_drop, k)
	var t := r / maxf(spd, 0.1)
	return {"range": r, "speed": spd, "gravity": 2.0 * drop / maxf(t * t, 0.0001), "no_loft": true, "drop": drop}

func curve(points: PackedVector2Array, quick: float, held: float) -> float:
	if held < quick_max_hold or points.is_empty():
		return quick
	held = minf(held, charge_max_time)
	var first := points[0]
	if held <= first.x:
		return lerpf(quick, first.y, clampf((held - quick_max_hold) / maxf(first.x - quick_max_hold, 0.01), 0.0, 1.0))
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		if held <= b.x:
			return lerpf(a.y, b.y, clampf((held - a.x) / maxf(b.x - a.x, 0.01), 0.0, 1.0))
	return points[points.size() - 1].y

func whip_stun_chance(held: float, boss: bool) -> float:
	var c := curve(whip_charge_stun_points, whip_quick_stun_chance, held)
	return minf(c, whip_boss_stun_cap) if boss else c

func kusarigama_bleed(held: float, rarity: int) -> float:
	return curve(kusarigama_bleed_points, kusarigama_bleed_quick, held) + bleed_buildup_per_rarity * float(maxi(rarity - kusarigama_base_rarity, 0))

func bleed_burst(rarity: int) -> float:
	return maxf(bleed_burst_fraction + bleed_burst_per_rarity * float(rarity - kusarigama_base_rarity), 0.0)

func harpoon_fraction(rarity: int) -> float:
	if harpoon_hp_fraction.is_empty():
		return 0.2
	return harpoon_hp_fraction[clampi(rarity, 0, harpoon_hp_fraction.size() - 1)]

# ---------------------------------------------------------------- enemy info

static func is_boss(t: Node) -> bool:
	if t == null or not is_instance_valid(t):
		return false
	if t.get("is_boss") == true:
		return true
	var sc := t.get_script() as Script
	if sc != null:
		var f := sc.resource_path.get_file()
		if f.ends_with("_boss.gd") or f == "forest_monster.gd":
			return true
	var info: Variant = t.get_meta(&"enemy_body", {})
	return info is Dictionary and bool((info as Dictionary).get("pinned", false))

## The enemy's max HP (max_hp / max_health / boss_max_hp / hp_max), else the most HP it has been seen with.
static func max_hp_of(t: Node) -> float:
	for k in ["max_hp", "max_health", "boss_max_hp", "hp_max"]:
		var v: Variant = t.get(k)
		if (v is float or v is int) and float(v) > 0.0:
			return float(v)
	var hp: Variant = t.get("hp")
	var seen := float(t.get_meta(&"_spec_seen_hp", 0.0))
	if hp is float or hp is int:
		seen = maxf(seen, float(hp))
		t.set_meta(&"_spec_seen_hp", seen)
	return seen

static func _center(t: Node3D) -> Vector3:
	return t.call("get_hit_center") if t.has_method("get_hit_center") else t.global_position + Vector3(0.0, 1.0, 0.0)

func _elements() -> Node:
	return get_node_or_null("/root/Elements")

func _float(t: Node3D, text: String, col: Color) -> void:
	var el := _elements()
	if el != null and el.has_method("_float_text"):
		el.call("_float_text", _center(t) + Vector3(0.0, 0.9, 0.0), text, col)

## Damage that ignores the element triangle (a % of max HP); still the enemy's own take_hit (chips, EXIT, death).
func true_damage(t: Node3D, amount: float) -> void:
	if t == null or not is_instance_valid(t) or t.get("alive") == false or amount <= 0.0 or not t.has_method("take_hit"):
		return
	t.call("take_hit", amount)

# ---------------------------------------------------------------- stun

func stun(t: Node3D, duration: float) -> void:
	if t == null or not is_instance_valid(t) or t.get("alive") == false or duration <= 0.0:
		return
	var el := _elements()
	if el != null and bool(el.call("is_frozen", t)):
		return
	var id := t.get_instance_id()
	var until := Time.get_ticks_msec() + int(duration * 1000.0)
	if _stuns.has(id):
		_stuns[id]["until"] = maxi(int(_stuns[id]["until"]), until)
		return
	var anims: Array = []
	for a in t.find_children("*", "AnimationPlayer", true, false):
		anims.append([a, (a as AnimationPlayer).speed_scale])
		(a as AnimationPlayer).speed_scale = 0.0
	_stuns[id] = {"node": t, "until": until, "anims": anims}
	t.set_process(false)
	t.set_physics_process(false)
	_float(t, "STUNNED", Color(1.0, 0.92, 0.3))
	show_stun_stars(t, duration)

## Rule (user, Dec 16): every stunned enemy shows yellow stars circling its head, the Hivemind car's stun stars
## (same star mesh and material, from hivemind_enemy.gd).
func show_stun_stars(t: Node3D, duration: float) -> void:
	if t == null or not is_instance_valid(t) or duration <= 0.0:
		return
	var id := t.get_instance_id()
	var until := Time.get_ticks_msec() + int(duration * 1000.0)
	if _stars.has(id) and is_instance_valid(_stars[id]["stars"]):
		_stars[id]["until"] = maxi(int(_stars[id]["until"]), until)
		return
	var hive: Script = load("res://scripts/hivemind_enemy.gd")
	if hive.get("_star_mesh") == null:
		hive.call("_make_star")
	var mesh: Mesh = hive.get("_star_mesh")
	var mat: Material = hive.get("_star_mat")
	var ring := Node3D.new()
	ring.name = "StunStars"
	t.add_child(ring)
	for i in 4:
		var a := TAU * i / 4.0
		var s := MeshInstance3D.new()
		s.mesh = mesh
		s.material_override = mat
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.position = Vector3(cos(a), 0.0, sin(a)) * 0.55
		s.rotation.y = a
		s.scale = Vector3.ONE * 0.05
		ring.add_child(s)
	_stars[id] = {"node": t, "stars": ring, "until": until}

func _step_stars(delta: float) -> void:
	var now := Time.get_ticks_msec()
	var tt := float(now) / 1000.0
	for id in _stars.keys():
		var e: Dictionary = _stars[id]
		var t: Node3D = e["node"] if is_instance_valid(e["node"]) else null
		var ring: Node3D = e["stars"] if is_instance_valid(e["stars"]) else null
		if t == null or ring == null or t.get("alive") == false or now >= int(e["until"]):
			if ring != null:
				ring.queue_free()
			_stars.erase(id)
			continue
		ring.global_position = _center(t) + Vector3(0.0, 0.95, 0.0)
		ring.rotation.y += delta * 3.4
		var fade := clampf(float(int(e["until"]) - now) / 350.0, 0.05, 1.0)
		for i in ring.get_child_count():
			var s := ring.get_child(i) as Node3D
			s.rotation.y += delta * 4.5
			s.position.y = sin(tt * 4.0 + i * 2.1) * 0.07
			s.scale = Vector3.ONE * move_toward(s.scale.x, fade, delta * 7.0)

func _step_stuns() -> void:
	var now := Time.get_ticks_msec()
	for id in _stuns.keys():
		var s: Dictionary = _stuns[id]
		var t: Node = s["node"] if is_instance_valid(s["node"]) else null
		if t != null and now < int(s["until"]) and t.get("alive") != false:
			continue
		_stuns.erase(id)
		if t == null:
			continue
		for pair in s["anims"]:
			if is_instance_valid(pair[0]):
				(pair[0] as AnimationPlayer).speed_scale = float(pair[1])
		var el := _elements()
		if el == null or not bool(el.call("is_frozen", t)):
			t.set_process(true)
			t.set_physics_process(true)

# ---------------------------------------------------------------- bleed

## One hit of a Bleed-status weapon (called from weapon_archetype_combat.gd). Guns build less per bullet but burst harder.
func weapon_bleed_hit(t: Node3D, weapon_id: String, rarity: int) -> void:
	var gun := gun_ids.has(weapon_id)
	var amount := (gun_bleed_per_hit if gun else weapon_bleed_per_hit) + bleed_buildup_per_rarity * float(maxi(rarity - kusarigama_base_rarity, 0))
	if weapon_id == "six_shooter": # its own flat number; the other guns and Bleed weapons are unchanged
		amount = six_shooter_bleed_per_shot
	add_bleed(t, amount, bleed_burst(rarity) * (gun_bleed_burst_multiplier if gun else 1.0))

func add_bleed(t: Node3D, amount: float, burst_fraction: float) -> void:
	if t == null or not is_instance_valid(t) or t.get("alive") == false or amount <= 0.0:
		return
	var id := t.get_instance_id()
	var b: Dictionary = _bleed.get(id, {"node": t, "value": 0.0, "meter": null})
	b["value"] = float(b["value"]) + amount
	_bleed[id] = b
	if float(b["value"]) >= bleed_threshold:
		b["value"] = 0.0
		_bleed_burst(t, burst_fraction)
	_update_meter(b)

func _bleed_burst(t: Node3D, fraction: float) -> void:
	var c := _center(t)
	_float(t, "BLEED", Color(0.9, 0.04, 0.08))
	_blood_burst(t.get_parent() as Node3D if t.get_parent() is Node3D else t, c)
	true_damage(t, max_hp_of(t) * fraction)

func _blood_burst(parent: Node3D, pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = 42
	p.lifetime = 0.7
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.5
	p.gravity = Vector3(0.0, -12.0, 0.0)
	p.scale_amount_min = 0.05
	p.scale_amount_max = 0.13
	var q := SphereMesh.new()
	q.radius = 0.5
	q.height = 1.0
	q.radial_segments = 8
	q.rings = 4
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.0, 0.03)
	m.emission_enabled = true
	m.emission = Color(0.9, 0.02, 0.05)
	m.emission_energy_multiplier = 1.2
	m.roughness = 0.2
	m.metallic = 0.1
	q.material = m
	p.mesh = q
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.4).timeout.connect(p.queue_free)

func _update_meter(b: Dictionary) -> void:
	var t: Node3D = b["node"]
	var m: MeshInstance3D = b["meter"] if is_instance_valid(b["meter"]) else null
	var f := clampf(float(b["value"]) / maxf(bleed_threshold, 1.0), 0.0, 1.0)
	if not show_bleed_meter or f <= 0.0:
		if m != null:
			m.visible = false
		return
	if m == null:
		if _meter_shader == null:
			_meter_shader = Shader.new()
			_meter_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled;
uniform float fill = 0.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 uv = UV;
	float border = step(uv.x, 0.03) + step(0.97, uv.x) + step(uv.y, 0.16) + step(0.84, uv.y);
	float inner = step(uv.x - 0.03, fill * 0.94);
	vec3 blood = mix(vec3(0.45, 0.0, 0.02), vec3(1.0, 0.08, 0.1), uv.x);
	vec3 col = border > 0.0 ? vec3(0.08, 0.0, 0.01) : (inner > 0.0 ? blood * (1.1 - 0.35 * uv.y) : vec3(0.05, 0.02, 0.02));
	ALBEDO = col;
	ALPHA = border > 0.0 ? 0.95 : (inner > 0.0 ? 0.95 : 0.6);
}
"""
		var mat := ShaderMaterial.new()
		mat.shader = _meter_shader
		var quad := QuadMesh.new()
		quad.size = Vector2(0.7, 0.09)
		m = MeshInstance3D.new()
		m.name = "BleedMeter"
		m.mesh = quad
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		t.add_child(m)
		b["meter"] = m
	m.visible = true
	(m.material_override as ShaderMaterial).set_shader_parameter("fill", f)
	m.global_position = _center(t) + Vector3(0.0, 1.05, 0.0)

func _step_bleed(delta: float) -> void:
	for id in _bleed.keys():
		var b: Dictionary = _bleed[id]
		var t: Node3D = b["node"] if is_instance_valid(b["node"]) else null
		if t == null or t.get("alive") == false:
			if t != null and is_instance_valid(b["meter"]):
				(b["meter"] as Node).queue_free()
			_bleed.erase(id)
			continue
		if bleed_decay_per_second > 0.0 and float(b["value"]) > 0.0:
			b["value"] = maxf(float(b["value"]) - bleed_decay_per_second * delta, 0.0)
		_update_meter(b)

# ---------------------------------------------------------------- charge shake

## Shakes the camera for a charge held `held` seconds (0 = stop and restore).
func charge_shake(held: float, scale: float = 1.0) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if held <= charge_shake_delay or cam == null:
		stop_shake()
		return
	if _shake_cam != cam:
		stop_shake()
		_shake_cam = cam
		_shake_base = Vector2(cam.h_offset, cam.v_offset)
	var k := clampf((held - charge_shake_delay) / maxf(charge_max_time - charge_shake_delay, 0.1), 0.0, 1.0)
	var amp := charge_shake_max * k * k * scale
	cam.h_offset = _shake_base.x + randf_range(-amp, amp)
	cam.v_offset = _shake_base.y + randf_range(-amp, amp)

func stop_shake() -> void:
	if _shake_cam != null and is_instance_valid(_shake_cam):
		_shake_cam.h_offset = _shake_base.x
		_shake_cam.v_offset = _shake_base.y
	_shake_cam = null

# ---------------------------------------------------------------- harpoon uses

## Throws left on the harpoon item (kept on the item, "uses_left", so it carries between cars).
func harpoon_uses_left(item: Dictionary) -> int:
	return int(item.get("uses_left", harpoon_uses))

## Writes `key` = `value` onto the inventory item `item_id` (equipped copy + grid copy) and refreshes the inventory.
## value == null removes the item and unequips it (a broken / shattered harpoon).
func patch_item(player: Node, item_id: String, key: String, value: Variant, refresh_ui: bool = true) -> void:
	if not Engine.has_meta(INVENTORY_META_KEY):
		return
	var st: Dictionary = (Engine.get_meta(INVENTORY_META_KEY) as Dictionary).duplicate(true)
	var eq: Dictionary = st.get("equipped_weapon", {})
	if str(eq.get("id", "")) == item_id:
		st["equipped_weapon"] = {} if value == null else eq
		if value != null:
			eq[key] = value
	var grid: Array = st.get("grid", [])
	for i in grid.size():
		var it: Variant = grid[i]
		if it is Dictionary and str((it as Dictionary).get("id", "")) == item_id:
			if value == null:
				grid[i] = {}
			else:
				(it as Dictionary)[key] = value
	Engine.set_meta(INVENTORY_META_KEY, st)
	var ui: Variant = player.get("inventory_ui") if player != null and refresh_ui else null
	if ui is Object and (ui as Object).has_method("refresh_from_state"):
		(ui as Object).call("refresh_from_state", st, str(player.get("inventory_toggle_key")))

func shatter_fx(parent: Node3D, pos: Vector3, col: Color) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 26
	p.lifetime = 0.6
	p.explosiveness = 1.0
	p.spread = 180.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0.0, -14.0, 0.0)
	p.scale_amount_min = 0.03
	p.scale_amount_max = 0.08
	var shard := PrismMesh.new()
	shard.size = Vector3(0.6, 1.2, 0.2)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.7, 0.75, 0.8)
	m.metallic = 0.9
	m.roughness = 0.2
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 1.5
	shard.material = m
	p.mesh = shard
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)
	play_sound(_make_crack(), -6.0, 1.6) # sharp metal snap

# ---------------------------------------------------------------- sound

func play_sound(stream: AudioStream, db: float, pitch: float = 1.0) -> AudioStreamPlayer:
	var ap := AudioStreamPlayer.new()
	ap.stream = stream
	ap.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	ap.volume_db = db
	ap.pitch_scale = pitch
	add_child(ap)
	ap.finished.connect(ap.queue_free)
	ap.play()
	return ap

## Blast radius (m) of a throwable from the 6 ft rule.
func grenade_radius(id: String) -> float:
	var m := 1.0
	match id:
		"frag_grenade": m = frag_radius_multiplier
		"pipe_bomb": m = pipe_bomb_radius_multiplier
		"dynamite": m = dynamite_radius_multiplier
		"molotov": m = molotov_radius_multiplier
		"flashbang": m = flashbang_radius_multiplier
		"incendiary_grenade": m = incendiary_radius_multiplier
		"caltrops": m = caltrops_radius_multiplier
		"smoke_grenade": m = smoke_radius_multiplier
	return base_grenade_radius_feet * feet_to_meters * m

## Seconds between pipe bomb beeps once `elapsed` seconds of its timer have run.
func pipe_beep_interval(elapsed: float) -> float:
	return pipe_bomb_fast_beep_interval if elapsed >= pipe_bomb_fast_beep_threshold else pipe_bomb_beep_interval

## Pipe bomb beep: a short bright two-tone electronic chirp.
static func make_beep() -> AudioStreamWAV:
	if _beep != null:
		return _beep
	var rate := 44100
	var n := int(rate * 0.09)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / rate
		var env := smoothstep(0.0, 0.004, t) * exp(-t * 26.0)
		var sq := 1.0 if sin(TAU * 2350.0 * t) > 0.0 else -1.0
		s[i] = (sq * 0.35 + sin(TAU * 4700.0 * t) * 0.25) * env
	_beep = _wav(s, rate)
	return _beep

func play_beep() -> void:
	play_sound(make_beep(), pipe_bomb_beep_volume_db, 1.0)

## Hurts Space Nomad if `player` is within `radius` of `at` (pipe bomb rule).
func pipe_self_damage(player: Node3D, at: Vector3, radius: float) -> void:
	if not pipe_bomb_self_damage_enabled or player == null or not is_instance_valid(player):
		return
	if Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length() <= radius:
		var ph: Script = load("res://scripts/player_health.gd")
		ph.call("damage", pipe_bomb_self_damage)

func play_crack() -> void:
	play_sound(_make_crack(), whip_crack_volume_db, randf_range(0.94, 1.08))

func play_ripcord() -> void:
	play_sound(_make_ripcord(), chainsaw_ripcord_volume_db, randf_range(0.96, 1.04))

## A looping engine player (caller stops / frees it).
func make_engine_player() -> AudioStreamPlayer:
	var ap := AudioStreamPlayer.new()
	ap.stream = _make_engine()
	ap.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	ap.volume_db = chainsaw_engine_volume_db
	add_child(ap)
	return ap

static func _wav(samples: PackedFloat32Array, rate: int, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w

## Whip: a rising swish, then the supersonic crack (a very sharp broadband snap) with a short room tail.
static func _make_crack() -> AudioStreamWAV:
	if _crack != null:
		return _crack
	var rate := 44100
	var n := int(rate * 0.55)
	var s := PackedFloat32Array()
	s.resize(n)
	var crack_at := 0.17
	var lp := 0.0
	var hp_prev := 0.0
	var tail := 0.0
	for i in n:
		var t := float(i) / rate
		var noise := randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.08 + 0.25 * clampf(t / crack_at, 0.0, 1.0))
		var swish := lp * 0.35 * smoothstep(0.0, crack_at, t) * (1.0 if t < crack_at else exp(-(t - crack_at) * 60.0))
		var v := swish
		if t >= crack_at:
			var dt := t - crack_at
			var hp := noise - hp_prev
			v += hp * 1.3 * exp(-dt * 260.0)              # the snap itself
			v += sin(TAU * 2300.0 * dt) * 0.5 * exp(-dt * 140.0)
			v += sin(TAU * 820.0 * dt) * 0.25 * exp(-dt * 60.0)
			tail = lerpf(tail, noise, 0.3)
			v += tail * 0.22 * exp(-dt * 18.0)            # room tail
		hp_prev = noise
		s[i] = v
	_crack = _wav(s, rate)
	return _crack

## Ripcord: two quick cord zips and a sputtering two-stroke catch.
static func _make_ripcord() -> AudioStreamWAV:
	if _ripcord != null:
		return _ripcord
	var rate := 44100
	var n := int(rate * 1.0)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / rate
		var noise := randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.35)
		var v := 0.0
		for z in [[0.05, 0.22], [0.42, 0.22]]:
			var zt := t - float(z[0])
			if zt >= 0.0 and zt < float(z[1]):
				var k := zt / float(z[1])
				v += lp * 0.55 * sin(PI * k) * (0.6 + 0.4 * sin(TAU * (40.0 + 260.0 * k) * zt))
		if t > 0.7:
			var ct := t - 0.7
			var f := 38.0 + 30.0 * clampf(ct / 0.3, 0.0, 1.0)
			ph += f / rate
			var pulse := pow(maxf(sin(TAU * ph), 0.0), 6.0)
			v += (pulse * 0.8 + lp * 0.2 * pulse) * smoothstep(0.0, 0.08, ct)
		s[i] = v * 0.9
	_ripcord = _wav(s, rate)
	return _ripcord

## Two-stroke engine under load: firing pulses at ~95 Hz, buzzy chain whine and a bit of grit. Loops seamlessly.
static func _make_engine() -> AudioStreamWAV:
	if _engine != null:
		return _engine
	var rate := 44100
	var base := 95.0
	var n := int(rate * 20.0 / base) * 1 # 20 whole firing cycles -> seamless loop
	n = int(round(20.0 * rate / base))
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var cyc := fmod(t * base, 1.0)
		var pulse := exp(-cyc * 9.0) * (0.8 + 0.2 * sin(TAU * 3.0 * t * base / 20.0))
		var buzz := (fmod(t * base * 4.0, 1.0) * 2.0 - 1.0) * 0.22
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.2)
		s[i] = pulse * 0.7 + buzz + lp * 0.12 * (0.5 + pulse)
	_engine = _wav(s, rate, true)
	return _engine

func _process(delta: float) -> void:
	if not _stuns.is_empty():
		_step_stuns()
	if not _bleed.is_empty():
		_step_bleed(delta)
	if not _stars.is_empty():
		_step_stars(delta)

func _exit_tree() -> void:
	stop_shake()
