extends Node
## Lets the 46 archetype weapons (weapon_archetypes_manager.gd) fight in every car. A car's _try_slash() starts with
##   if WeaponArchetypeCombat.intercept(self): return
## When the equipped weapon is an archetype item (inventory dictionary with an "archetype" key), this takes the attack:
## the weapon's own hitbox, reach, wind-up, knockback tier, projectiles and rarity / element, with damage still going through
## Elements.blade_hit (1.5x triangle, hit marker). Any other weapon (the Laser Light Blade, the elemental blades) returns
## false, and the car's own slash runs exactly as before.
## The node is created on the car the first time it is needed and lives as the car's child "WeaponArchetypeCombat".
##
## Dec 16 weapon overhaul (rules and numbers in weapon_specials.gd, child "WeaponSpecials"):
##   - WHIP / KUSARIGAMA: hold the attack button to charge (screen shake builds), release to strike. Whip = stun chance,
##     kusarigama = bleed buildup (or poison). Every whip lash cracks.
##   - CHAINSAW: hold to pull the ripcord for 1 s (no fuel), then it runs: a straight cutting line ticks damage every 0.3 s
##     while held and burns fuel (chainsaw_fuel.gd: 10 s tank + 1 reserve can).
##   - HARPOON: 5 throws, hooks and reels in a regular enemy for a % of its max HP plus its status; shatters on a boss.

const Manager := preload("res://scripts/weapon_archetypes_manager.gd")
const Fx := preload("res://scripts/weapon_archetype_projectile.gd")
const BladeSfx := preload("res://scripts/blade_sfx.gd")
const BladeWall := preload("res://scripts/blade_wall.gd")
const Specials := preload("res://scripts/weapon_specials.gd")
const ChainsawFuel := preload("res://scripts/chainsaw_fuel.gd")
const WeaponDrops := preload("res://scripts/weapon_drops.gd")
const INVENTORY_META_KEY := "infinity_train_inventory_state"
const NODE_NAME := "WeaponArchetypeCombat"
const CHARGE_WEAPONS := ["whip", "kusarigama", "boomerang", "bow", "shotgun"] # boomerang: hold = right curve, click = left; bow: hold = longer range; shotgun: hold = slug
const NO_SHAKE_CHARGE := ["boomerang", "bow", "shotgun"]
## Bullet guns: fire where the crosshair points and kick the aim up (recoil).
const BULLET_GUNS := ["pistol", "machine_gun", "shotgun", "sniper_rifle"]

## Swing clips used for melee archetypes when the car has none of its own (car_base.blade_anim_names wins).
@export var fallback_anim_names: PackedStringArray = PackedStringArray(["sword_regular_a", "sword_regular_b"])
## Rolling cancels any hold-to-charge (whip, kusarigama, boomerang, bow, shotgun slug, grenades, throwing weapons).
@export var cancel_charge_on_roll: bool = true
## Aimed weapons (bow, pistol, machine gun, shotgun, grenade launcher, sniper): crosshair the whole time one is equipped.
## Holding right click focuses (the sniper keeps its full scope): slight zoom, tighter spread, less recoil.
const FOCUS_WEAPONS := ["bow", "pistol", "machine_gun", "shotgun", "grenade_launcher", "sniper_rifle"]
@export var focus_fov_scale: float = 0.85
@export var focus_spread_scale: float = 0.5
@export var focus_recoil_reduction: float = 0.3
## Headshot damage x (sniper keeps WeaponSpecials.sniper_headshot_multiplier); same head zone as the sniper.
@export var pistol_headshot_multiplier: float = 2.0
@export var machine_gun_headshot_multiplier: float = 1.5
@export var shotgun_headshot_multiplier: float = 1.3
## Grenade launcher headshot: an extra impact hit of this much damage before the grenade does its normal thing.
@export var launcher_headshot_impact_damage: float = 0.5
## Hold the attack button to keep firing auto weapons (machine gun).
@export var auto_fire_on_hold: bool = true
## Whip lash clip (baked Animation on Space Nomad's rig). The first file that exists is used.
@export var whip_clip_paths: PackedStringArray = PackedStringArray(["res://animations/item_anims/whip_lash.res", "res://animations/item_anims/melee_downward.res"])
## Chainsaw ripcord pull clip. The first file that exists is used.
@export var ripcord_clip_paths: PackedStringArray = PackedStringArray(["res://animations/item_anims/chainsaw_ripcord.res", "res://animations/item_anims/pickup.res"])

var car: Node
var mgr: Node
var specials: Node
var _next_msec: int = 0
var _combo: int = 0
var _tick: int = 0
var _hit_frame: int = -1

# hold-to-charge
var _charge_id: String = ""
var _charge_item_id: String = ""
var _charge_start: int = 0
# chainsaw: 0 off, 1 ripcord, 2 running, 3 refuelling
var _saw: int = 0
var _saw_t: float = 0.0
var _saw_tick_t: float = 0.0
var _saw_item: String = ""
var _saw_engine: AudioStreamPlayer
# crosshair for aimed weapons (bow, guns)
var _crosshair: Control
var _arc: MultiMeshInstance3D
var _pipe_beep_t: float = 0.0
var _arc_land: MeshInstance3D
# guns: recoil still to settle back (rad), wait before it settles, shots in this burst, reload
var _recoil_left: float = 0.0
var _recoil_wait: float = 0.0
var _recoil_last_pitch: float = 0.0
var _burst: int = 0
var _reload_t: float = 0.0
var _reload_item: String = ""
var _reload_key_was: bool = false
# sniper scope
var _scope_k: float = 0.0
var _scope_base_fov: float = -1.0
var _scope_base_sens: float = -1.0
# harpoon thrown last (its hit is resolved here, see on_projectile_hit)
var _harpoon: Dictionary = {}

## The equipped weapon dictionary if it is an archetype item, else {}.
static func equipped_archetype() -> Dictionary:
	if not Engine.has_meta(INVENTORY_META_KEY):
		return {}
	var st: Variant = Engine.get_meta(INVENTORY_META_KEY)
	if not (st is Dictionary):
		return {}
	var eq: Variant = (st as Dictionary).get("equipped_weapon", {})
	if eq is Dictionary and str((eq as Dictionary).get("archetype", "")) != "":
		return eq
	return {}

## Call at the top of a car's _try_slash(). True = the archetype weapon handled this attack (the car must return).
static func intercept(the_car: Node) -> bool:
	var eq := equipped_archetype()
	if eq.is_empty() or the_car == null or not the_car.is_inside_tree():
		return false
	var c := the_car.get_node_or_null(NODE_NAME)
	if c == null:
		c = load("res://scripts/weapon_archetype_combat.gd").new()
		c.name = NODE_NAME
		c.set("car", the_car)
		the_car.add_child(c)
	c.call("try_attack")
	return true

func _ready() -> void:
	mgr = Manager.new()
	mgr.name = "WeaponArchetypesManager"
	add_child(mgr)
	mgr.connect("weapon_hit", _on_weapon_hit)
	specials = Specials.new()
	specials.name = "WeaponSpecials"
	add_child(specials)
	mgr.set("special_handler", self)
	mgr.call("set_archetype_value", "chainsaw", "cooldown", float(specials.get("chainsaw_tick_time")))
	for k in [["curve_time", "boomerang_curve_time"], ["curve_width", "boomerang_curve_width"], ["max_bounces", "boomerang_max_bounces"],
			["return_speed_scale", "boomerang_return_speed_scale"]]:
		mgr.call("set_archetype_value", "boomerang", k[0], specials.get(k[1]))
	for g in BULLET_GUNS:
		mgr.call("set_archetype_value", g, "aimed", true)
		mgr.call("set_archetype_value", g, "aim_3d", bool(specials.get("guns_fire_where_aimed")))
	mgr.call("set_archetype_value", "pistol", "cooldown", float(specials.get("pistol_fire_interval")))
	for g in ["pistol", "machine_gun", "shotgun"]: # guns go off the instant you click
		mgr.call("set_archetype_value", g, "windup", 0.0)
	mgr.call("set_archetype_value", "shotgun", "pellets", int(specials.get("shotgun_pellets")))
	mgr.call("set_archetype_value", "sniper_rifle", "headshots", true)
	for hs in [["pistol", pistol_headshot_multiplier], ["machine_gun", machine_gun_headshot_multiplier], ["shotgun", shotgun_headshot_multiplier]]:
		mgr.call("set_archetype_value", hs[0], "headshots", true)
		mgr.call("set_archetype_value", hs[0], "headshot_mult", hs[1])
	mgr.call("set_archetype_value", "grenade_launcher", "headshots", true)
	mgr.call("set_archetype_value", "grenade_launcher", "headshot_impact", launcher_headshot_impact_damage)
	for t in specials.get("throw_charge_ids"):
		mgr.call("set_archetype_value", str(t), "no_assist", true) # charged throws go where the arc shows
	_apply_grenade_rules()
	_apply_throw7_rules()
	mgr.set("headshot_multiplier", float(specials.get("sniper_headshot_multiplier")))
	var layer := CanvasLayer.new()
	layer.name = "AimCrosshair"
	layer.layer = 5
	add_child(layer)
	_crosshair = load("res://scripts/weapon_crosshair.gd").new()
	_crosshair.set("specials", specials)
	layer.add_child(_crosshair)

func _player() -> Node3D:
	return car.get("player") as Node3D if car != null else null

func _sync(eq: Dictionary) -> String:
	var id := str(eq.get("archetype", ""))
	mgr.set("active_rarity", clampi(int(eq.get("rarity", 0)), 0, 4))
	mgr.set("active_element", str(eq.get("element", "")))
	return id if bool(mgr.call("has_weapon", id)) else ""

func _can_act(player: Node3D) -> bool:
	if player == null or car.get("is_exiting") == true:
		return false
	if not bool(player.get("controls_enabled")) or bool(player.get("is_sitting")) or bool(player.get("inventory_open")):
		return false
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	if DisplayServer.get_name() != "headless" and not click_scheme and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return false
	return true

## Is the attack button (left mouse, or right mouse in the click-to-move scheme) held down?
func _attack_held() -> bool:
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT if click_scheme else MOUSE_BUTTON_LEFT)

func try_attack() -> bool:
	var player := _player()
	if not _can_act(player):
		return false
	var eq := equipped_archetype()
	var id := _sync(eq)
	var now := Time.get_ticks_msec()
	if id == "":
		return false
	if id == "chainsaw":
		return _saw_press(eq)
	if now < _next_msec:
		return false
	var gun := WeaponDrops.gun_of(eq)
	if not gun.is_empty():
		if _reload_t > 0.0:
			return false
		if int(gun["mag"]) <= 0:
			if int(gun["reserve"]) > 0:
				_start_reload(eq)
			elif _charge_id == "":
				_flash("OUT OF AMMO")
				_next_msec = now + 600
			return false
	if WeaponDrops.ammo_of(eq) == 0:
		if _charge_id == "":
			_flash("OUT OF ARROWS" if id == "bow" else "OUT OF AMMO")
			_next_msec = now + 600
		return false
	if id in CHARGE_WEAPONS or _is_throwable(id) or _is_t7(id):
		if cancel_charge_on_roll and bool(player.get("is_rolling")):
			return false
		if _charge_id == "":
			_charge_id = id
			_charge_item_id = str(eq.get("id", ""))
			_charge_start = now
		return true
	if id == "grenade_launcher":
		var loaded := str(eq.get("loaded", ""))
		if loaded == "":
			_flash("LOAD A GRENADE ONTO IT (INVENTORY)")
			_next_msec = now + 800
			return false
		var used := WeaponDrops.take_explosive(loaded, player)
		if used.is_empty():
			_flash("NO %s LEFT" % str(mgr.call("get_archetype", loaded).get("name", loaded)).to_upper())
			_next_msec = now + 800
			return false
		return _attack(id, {"payload": used})
	if id == "harpoon":
		var left: int = specials.call("harpoon_uses_left", eq)
		if left <= 0:
			specials.call("patch_item", player, str(eq.get("id", "")), "", null)
			_flash("HARPOON BROKEN")
			return false
		_harpoon = {"item": str(eq.get("id", "")), "rarity": int(eq.get("rarity", 0)), "status": str(eq.get("status", ""))}
		_attack(id, {})
		left -= 1
		specials.call("patch_item", player, str(eq.get("id", "")), "uses_left", left if left > 0 else null)
		if left <= 0:
			_flash("HARPOON BROKE")
		return true
	var fired := _attack(id, {})
	if fired and not gun.is_empty():
		_use_round(eq)
	return fired

## One attack of weapon `id`. extra: {"charge": seconds held} for the charge weapons.
func _attack(id: String, extra: Dictionary) -> bool:
	var player := _player()
	var now := Time.get_ticks_msec()
	player.call("face_camera_forward")
	var facing: Vector3 = player.call("get_facing_direction")
	var auto: bool = mgr.call("is_auto", id)
	var acting := now < int(player.get("action_clip_until_msec"))
	var anims: PackedStringArray = car.get("blade_anim_names") if car.get("blade_anim_names") != null else fallback_anim_names
	if anims.is_empty():
		anims = fallback_anim_names
	var play_clip := not (auto and acting)
	var t: Dictionary = mgr.call("begin_attack", id, player, facing, play_clip)
	var el := get_node_or_null("/root/Elements")
	var cd_mult: float = el.call("attack_cooldown_mult") if el != null else 1.0
	_next_msec = now + int(maxf(float(t["cooldown"]) * cd_mult, 0.03) * 1000.0)
	if play_clip:
		var whip_clip := _clip("whip_lash", whip_clip_paths) if id == "whip" else &""
		var gun_clip := &""
		if id in BULLET_GUNS:
			gun_clip = _clip("pistol_shoot", specials.get("pistol_shoot_clip_paths")) if id == "pistol" \
				else _clip("rifle_shoot", specials.get("rifle_shoot_clip_paths"))
		if gun_clip != &"":
			var gl: float = (player.get("anim_player") as AnimationPlayer).get_animation(gun_clip).length
			player.call("play_action_clip", gun_clip, clampf(gl / maxf(float(t["cooldown"]) * 1.6, 0.25), 1.0, 3.0))
		elif whip_clip != &"":
			var clip_len: float = (player.get("anim_player") as AnimationPlayer).get_animation(whip_clip).length
			player.call("play_action_clip", whip_clip, clip_len / maxf(float(t["cooldown"]) * 0.85, 0.3))
		else:
			player.call("play_action_clip", StringName(anims[_combo % anims.size()]), float(t["anim_speed"]))
	_combo += 1
	_tick += 1
	if id != "whip" and (not auto or _tick % 4 == 1):
		BladeSfx.play_slash(car)
	var swing := int(t["swing"])
	var wind := float(t["windup"])
	if bool(mgr.call("is_melee", id)) and bool(mgr.get("show_swing_trails")) and (not auto or _tick % 3 == 1):
		var d: Dictionary = mgr.call("get_archetype", id)
		var hb: Dictionary = mgr.call("hitbox_of", id, swing)
		if str(d["hitbox"]) == "hybrid" and not _target_within(float(hb["reach"]) + 0.4):
			hb = {"shape": "lane", "reach": float(hb["lane_reach"]), "width": float(hb["width"])}
		Fx.fx_swing(car as Node3D, player.global_position + Vector3(0.0, 1.0, 0.0), facing, hb, mgr.call("trail_color", id),
			float(player.call("get_slash_arc_roll")), float(player.get("slash_direction")), clampf(wind + 0.16, 0.14, 0.6), bool(d.get("lash", false)))
	if wind <= 0.01:
		_resolve(id, swing, extra)
	else:
		get_tree().create_timer(wind).timeout.connect(_resolve.bind(id, swing, extra))
	return true

func _process(delta: float) -> void:
	if car == null:
		return
	if _charge_id != "":
		_step_charge()
	if _saw != 0:
		_step_saw(delta)
	_step_crosshair()
	_step_arc()
	_step_recoil(delta)
	_step_reload(delta)
	_step_scope(delta)
	if not auto_fire_on_hold or not _attack_held():
		return
	var id := _sync(equipped_archetype())
	if id != "" and id != "chainsaw" and bool(mgr.call("is_auto", id)):
		try_attack()

func _target_within(dist: float) -> bool:
	var player := _player()
	for n in get_tree().get_nodes_in_group("blade_target"):
		var t := n as Node3D
		if t != null and t.get("alive") != false and t.global_position.distance_to(player.global_position) <= dist:
			return true
	return false

func _resolve(id: String, swing: int, extra: Dictionary = {}) -> void:
	var player := _player()
	if player == null or not is_inside_tree() or car.get("is_exiting") == true:
		return
	var facing: Vector3 = player.call("get_facing_direction")
	if id == "whip":
		specials.call("play_crack")
	if bool(mgr.call("is_melee", id)):
		var origin := player.global_position + Vector3(0.0, 1.0, 0.0)
		var res: Dictionary = mgr.call("resolve_melee", id, car, player, origin, facing, swing)
		if extra.has("charge"):
			_apply_charge_effects(id, res.get("hits", []), float(extra["charge"]))
		elif id == "battleaxe":
			var eq := equipped_archetype()
			if str(eq.get("status", "")) == "bleed":
				var r := int(eq.get("rarity", 3))
				var amount := float(specials.get("battleaxe_bleed_per_hit")) + float(specials.get("bleed_buildup_per_rarity")) * float(maxi(r - int(specials.get("battleaxe_base_rarity")), 0))
				for t in res.get("hits", []):
					specials.call("add_bleed", t, amount, specials.call("bleed_burst", r))
		if not bool(res["hit_any"]) and not bool(mgr.call("is_auto", id)) \
				and BladeWall.try_bounce(car, player, origin, facing, minf(float(mgr.call("reach_of", id)), 3.0)):
			_next_msec = maxi(_next_msec, Time.get_ticks_msec() + int(BladeWall.bounce_lockout * 1000.0))
	else:
		mgr.set("next_curve_side", float(extra.get("curve", -1.0)))
		if extra.has("bow"):
			mgr.set("next_projectile_overrides", specials.call("bow_shot", float(extra["bow"])))
		if extra.has("t7"):
			var plan: Dictionary = specials.call("throw7_plan", id, float(extra["t7"]))
			plan["t7"] = true
			mgr.set("next_projectile_overrides", plan)
		if extra.has("throw"):
			var ov := {"lob_distance": _throw_distance(id, float(extra["throw"]))}
			if id == "pipe_bomb": # its timer started when the charge did
				ov["fuse_left"] = float(specials.get("pipe_bomb_fuse_duration")) - float(extra["throw"])
			mgr.set("next_projectile_overrides", ov)
		var muzzle := player.global_position + Vector3(0.0, 1.25, 0.0) + facing * 0.55
		var dir := facing
		if id in BULLET_GUNS and bool(specials.get("guns_fire_where_aimed")):
			dir = _gun_aim_dir(player, muzzle, facing)
		if id == "shotgun":
			if bool(extra.get("slug", false)):
				mgr.set("next_slug_damage_scale", float(specials.get("shotgun_slug_damage_vs_spread")) * float(specials.get("shotgun_pellets")))
				mgr.set("next_projectile_overrides", specials.call("slug_shot"))
			else:
				mgr.set("next_pellet_ring_deg", float(specials.get("shotgun_ring_deg")) * (focus_spread_scale if _focusing() else 1.0))
		if extra.has("payload"):
			mgr.set("next_launcher_payload", extra["payload"])
		var base_spread: Variant = mgr.call("get_archetype", id).get("spread")
		if base_spread != null and _focusing(): # focus: tighter spread for this shot only
			mgr.call("set_archetype_value", id, "spread", float(base_spread) * focus_spread_scale)
		mgr.call("fire", id, car, player, muzzle, dir)
		if base_spread != null:
			mgr.call("set_archetype_value", id, "spread", base_spread)
		mgr.set("next_projectile_overrides", {})
		mgr.set("next_launcher_payload", {})
		if id in BULLET_GUNS:
			_kick(id)

# ---------------------------------------------------------------- whip / kusarigama charge

func _step_charge() -> void:
	var eq := equipped_archetype()
	if str(eq.get("id", "")) != _charge_item_id or not _can_act(_player()):
		_charge_id = ""
		specials.call("stop_shake")
		return
	if cancel_charge_on_roll and bool(_player().get("is_rolling")): # a roll drops any charge (user, Dec 17); click again to restart
		_charge_id = ""
		specials.call("stop_shake")
		_flash("CHARGE CANCELLED")
		return
	var held := float(Time.get_ticks_msec() - _charge_start) / 1000.0
	if _charge_id == "pipe_bomb" and _step_pipe_in_hand(held):
		return
	if _attack_held():
		if not _charge_id in NO_SHAKE_CHARGE and not _is_throwable(_charge_id) and not _is_t7(_charge_id):
			specials.call("charge_shake", held)
		return
	specials.call("stop_shake")
	var id := _charge_id
	_charge_id = ""
	_sync(eq)
	if id == "boomerang":
		_attack(id, {"curve": 1.0 if held >= float(specials.get("boomerang_hold_time")) else -1.0})
		return
	if id == "shotgun":
		if _attack(id, {"slug": held >= float(specials.get("shotgun_slug_hold_time"))}):
			_use_round(eq)
		return
	if _is_throwable(id):
		if _attack(id, {"throw": held}):
			_use_throwable(eq) # every grenade / caltrops thrown uses one piece of the stack; the last one leaves the inventory
		return
	if _is_t7(id):
		if _attack(id, {"t7": held}):
			_use_throwable(eq)
		return
	if id == "bow":
		_attack(id, {"bow": held})
		var left := WeaponDrops.ammo_of(eq)
		if left > 0:
			specials.call("patch_item", _player(), _charge_item_id, "ammo", left - 1)
		return
	_attack(id, {"charge": held, "rarity": int(eq.get("rarity", 0)), "status": str(eq.get("status", ""))})

func _apply_charge_effects(id: String, hits: Array, held: float) -> void:
	var eq := equipped_archetype()
	var rarity := int(eq.get("rarity", 0))
	for t in hits:
		var e := t as Node3D
		if e == null or not is_instance_valid(e) or e.get("alive") == false:
			continue
		match id:
			"whip":
				if randf() < float(specials.call("whip_stun_chance", held, Specials.is_boss(e))):
					specials.call("stun", e, float(specials.get("whip_stun_duration")))
			"kusarigama":
				var build: float = specials.call("kusarigama_bleed", held, rarity)
				if str(eq.get("status", "bleed")) == "poison":
					var el := get_node_or_null("/root/Elements")
					if el != null:
						var base: float = float(mgr.call("damage_of", id)) * (1.0 + float(specials.get("kusarigama_poison_charge_scale")) * build / 10.0)
						el.call("poison_target", e, base, rarity)
				else:
					specials.call("add_bleed", e, build, specials.call("bleed_burst", rarity))

# ---------------------------------------------------------------- chainsaw

func _saw_press(eq: Dictionary) -> bool:
	if _saw != 0 or Time.get_ticks_msec() < _next_msec:
		return true
	var item := str(eq.get("id", ""))
	if ChainsawFuel.fuel(item) <= 0.0 and ChainsawFuel.reserve(item) <= 0:
		_flash("NO FUEL")
		return false
	_saw_item = item
	_saw = 1
	_saw_t = 0.0
	var player := _player()
	var clip := _clip("chainsaw_ripcord", ripcord_clip_paths)
	if clip != &"":
		var clip_len: float = (player.get("anim_player") as AnimationPlayer).get_animation(clip).length
		player.call("play_action_clip", clip, clip_len / maxf(float(specials.get("chainsaw_ripcord_time")), 0.2))
	specials.call("play_ripcord")
	return true

func _step_saw(delta: float) -> void:
	var eq := equipped_archetype()
	if str(eq.get("id", "")) != _saw_item or not _attack_held() or not _can_act(_player()):
		_saw_stop()
		return
	_sync(eq)
	_saw_t += delta
	match _saw:
		1: # ripcord: no fuel used
			if _saw_t >= float(specials.get("chainsaw_ripcord_time")):
				_saw_t = 0.0
				if ChainsawFuel.fuel(_saw_item) <= 0.0:
					_saw = 3
				else:
					_saw_run()
		3: # pouring the reserve can in
			if _saw_t >= ChainsawFuel.refuel_time:
				_saw_t = 0.0
				if ChainsawFuel.refuel_from_reserve(_saw_item):
					_saw_run()
				else:
					_flash("NO FUEL")
					_saw_stop()
		2: # running
			if not ChainsawFuel.burn(_saw_item, delta):
				_saw_engine_stop()
				_saw_t = 0.0
				if ChainsawFuel.reserve(_saw_item) > 0:
					_flash("REFUELING")
					_saw = 3
				else:
					_flash("OUT OF FUEL")
					_saw_stop()
				return
			_saw_tick_t -= delta
			if _saw_tick_t <= 0.0:
				var el := get_node_or_null("/root/Elements")
				var cd_mult: float = el.call("attack_cooldown_mult") if el != null else 1.0
				_saw_tick_t = float(mgr.call("cooldown_of", "chainsaw")) * cd_mult
				_saw_cut()

func _saw_run() -> void:
	_saw = 2
	_saw_tick_t = 0.0
	if _saw_engine == null:
		_saw_engine = specials.call("make_engine_player")
		_saw_engine.play()

func _saw_cut() -> void:
	var player := _player()
	player.call("face_camera_forward")
	var facing: Vector3 = player.call("get_facing_direction")
	var t: Dictionary = mgr.call("begin_attack", "chainsaw", player, facing, false)
	var origin := player.global_position + Vector3(0.0, 1.0, 0.0)
	_tick += 1
	if bool(mgr.get("show_swing_trails")) and _tick % 2 == 1:
		Fx.fx_swing(car as Node3D, origin, facing, mgr.call("hitbox_of", "chainsaw", int(t.get("swing", 0))), mgr.call("trail_color", "chainsaw"),
			0.0, 1.0, 0.3, false)
	mgr.call("resolve_melee", "chainsaw", car, player, origin, facing, int(t.get("swing", 0)))

func _saw_engine_stop() -> void:
	if _saw_engine != null and is_instance_valid(_saw_engine):
		_saw_engine.stop()
		_saw_engine.queue_free()
	_saw_engine = null

func _saw_stop() -> void:
	_saw_engine_stop()
	if _saw != 0:
		_next_msec = maxi(_next_msec, Time.get_ticks_msec() + 150)
	_saw = 0
	_saw_t = 0.0

# ---------------------------------------------------------------- harpoon

## Called by the manager for every projectile hit. True = handled here (the harpoon).
func on_projectile_hit(id: String, target: Node3D, thrower: Node3D) -> bool:
	if id != "harpoon":
		return false
	if target == null or not is_instance_valid(target) or target.get("alive") == false:
		return true
	var rarity := int(_harpoon.get("rarity", 0))
	var status := str(_harpoon.get("status", ""))
	if Specials.is_boss(target):
		# Bosses can't be harpooned: the harpoon shatters and is gone.
		specials.call("shatter_fx", car as Node3D, target.call("get_hit_center") if target.has_method("get_hit_center") else target.global_position, Color(0.6, 0.9, 1.0))
		var item := str(_harpoon.get("item", ""))
		if item != "":
			specials.call("patch_item", _player(), item, "", null)
		_flash("HARPOON SHATTERED")
		return true
	var dmg: float = Specials.max_hp_of(target) * float(specials.call("harpoon_fraction", rarity))
	mgr.emit_signal("weapon_hit", id, target, dmg, {"tier": "medium", "ranged": true})
	BladeSfx.play_hit_marker(self)
	specials.call("true_damage", target, dmg)
	if not is_instance_valid(target) or target.get("alive") == false:
		return true
	mgr.call("apply_pull", target, thrower, "medium", 1.0)
	var el := get_node_or_null("/root/Elements")
	match status:
		"chill":
			if el != null:
				var stacks: int = int(el.call("enemy_freeze_threshold")) if bool(specials.get("harpoon_chill_freezes")) else 1
				el.call("chill_target", target, stacks)
		"bleed":
			specials.call("add_bleed", target, float(specials.get("harpoon_bleed_buildup")), specials.call("bleed_burst", rarity))
		"poison":
			if el != null:
				el.call("poison_target", target, float(mgr.call("damage_of", id)), rarity)
	return true

## Yellow stun stars over any enemy a weapon stuns (the flashbang calls this through the manager).
# ---------------------------------------------------------------- guns: aim, recoil, magazines

## Screen point the crosshair marks: screen centre, or the mouse in the click-to-move scheme.
func _aim_screen_point() -> Vector2:
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	return get_viewport().get_mouse_position() if click_scheme else get_viewport().get_visible_rect().size * 0.5

## Direction from the muzzle to whatever is under the crosshair (pitch included).
func _gun_aim_dir(player: Node3D, muzzle: Vector3, facing: Vector3) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return facing
	var sp := _aim_screen_point()
	var o := cam.project_ray_origin(sp)
	var n := cam.project_ray_normal(sp)
	var far := o + n * float(specials.get("gun_aim_max_distance"))
	var point := far
	var q := PhysicsRayQueryParameters3D.create(o, far)
	if player is CollisionObject3D:
		q.exclude = [(player as CollisionObject3D).get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		point = hit["position"]
	var v := point - muzzle
	if v.length() < 1.5 or Vector3(v.x, 0.0, v.z).normalized().dot(facing) < 0.2:
		v = n # target behind / beside the muzzle: just follow the camera
	return v.normalized()

## Recoil: kick the camera aim up (and a little sideways); it settles back unless the player already dragged it down.
func _kick(id: String) -> void:
	var player := _player()
	var pivot := player.get("camera_pivot") as Node3D if player != null else null
	if pivot == null:
		return
	if _recoil_left <= 0.0:
		_burst = 0
	var r: Vector2 = specials.call("recoil_of", id, _burst)
	if _focusing():
		r *= 1.0 - focus_recoil_reduction
	_burst += 1
	var room := deg_to_rad(float(specials.get("recoil_max_climb_deg"))) - _recoil_left
	var up := clampf(deg_to_rad(r.y), 0.0, maxf(room, 0.0))
	var lo := deg_to_rad(float(player.get("min_pitch_deg"))) if player.get("min_pitch_deg") != null else -1.4
	var hi := deg_to_rad(float(player.get("max_pitch_deg"))) if player.get("max_pitch_deg") != null else 1.4
	var before := pivot.rotation.x
	pivot.rotation.x = clampf(before + up, lo, hi)
	pivot.rotation.y -= deg_to_rad(r.x)
	_recoil_left += pivot.rotation.x - before
	_recoil_last_pitch = pivot.rotation.x
	_recoil_wait = float(specials.get("recoil_recover_delay"))

func _step_recoil(delta: float) -> void:
	if _recoil_left <= 0.0:
		return
	var player := _player()
	var pivot := player.get("camera_pivot") as Node3D if player != null else null
	if pivot == null:
		_recoil_left = 0.0
		return
	if pivot.rotation.x < _recoil_last_pitch: # the player pulled down: that counts as recovered
		_recoil_left = maxf(_recoil_left - (_recoil_last_pitch - pivot.rotation.x), 0.0)
	if _recoil_wait > 0.0:
		_recoil_wait -= delta
	else:
		var r := minf(_recoil_left, deg_to_rad(float(specials.get("recoil_recover_speed_deg"))) * delta)
		pivot.rotation.x -= r
		_recoil_left -= r
	_recoil_last_pitch = pivot.rotation.x

## One round out of the loaded magazine (inventory UI is not rebuilt per shot).
func _use_round(eq: Dictionary) -> void:
	var g := WeaponDrops.gun_of(eq)
	if g.is_empty():
		return
	var left := maxi(int(g["mag"]) - 1, 0)
	specials.call("patch_item", _player(), str(eq.get("id", "")), "mag", left, false)
	if left == 0 and int(g["reserve"]) <= 0:
		_flash("OUT OF AMMO")

func _start_reload(eq: Dictionary) -> void:
	var g := WeaponDrops.gun_of(eq)
	if g.is_empty() or _reload_t > 0.0 or int(g["reserve"]) <= 0 or int(g["mag"]) >= int(g["size"]):
		return
	var id := str(eq.get("archetype", ""))
	_reload_t = maxf(float(specials.call("reload_time_of", id)), 0.1)
	_reload_item = str(eq.get("id", ""))
	_flash("RELOADING")
	var player := _player()
	var clip := _clip("pistol_reload", specials.get("pistol_reload_clip_paths")) if id == "pistol" \
		else _clip("rifle_reload", specials.get("rifle_reload_clip_paths"))
	if clip != &"" and player != null:
		var cl: float = (player.get("anim_player") as AnimationPlayer).get_animation(clip).length
		player.call("play_action_clip", clip, cl / _reload_t)

func _step_reload(delta: float) -> void:
	var eq := equipped_archetype()
	var key_down := Input.is_physical_key_pressed(int(specials.get("reload_key")))
	if key_down and not _reload_key_was and _reload_t <= 0.0 and _can_act(_player()):
		_start_reload(eq)
	_reload_key_was = key_down
	if _reload_t <= 0.0:
		return
	if str(eq.get("id", "")) != _reload_item: # swapped weapons: reload cancelled
		_reload_t = 0.0
		return
	_reload_t -= delta
	if _reload_t > 0.0:
		return
	_reload_t = 0.0
	var g := WeaponDrops.gun_of(eq)
	if g.is_empty():
		return
	var take := mini(int(g["size"]) - int(g["mag"]), int(g["reserve"]))
	specials.call("patch_item", _player(), _reload_item, "reserve", int(g["reserve"]) - take, false)
	specials.call("patch_item", _player(), _reload_item, "mag", int(g["mag"]) + take)

## Right click held with an aimed weapon (the focus / sniper scope).
func _focusing() -> bool:
	return _scope_k > 0.5 and str(equipped_archetype().get("archetype", "")) in FOCUS_WEAPONS

## Sniper scope: hold right click (mouse-look scheme) to zoom the camera in; aim sensitivity follows the zoom.
func _step_scope(delta: float) -> void:
	var player := _player()
	var cam := get_viewport().get_camera_3d()
	if player == null or cam == null:
		return
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	var want := not click_scheme and str(equipped_archetype().get("archetype", "")) in FOCUS_WEAPONS \
		and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and _can_act(player)
	var sniper := str(equipped_archetype().get("archetype", "")) == "sniper_rifle"
	if want and _scope_k <= 0.0:
		_scope_base_fov = cam.fov
		_scope_base_sens = float(player.get("mouse_sensitivity")) if player.get("mouse_sensitivity") != null else -1.0
	if _scope_k <= 0.0 and not want:
		return
	_scope_k = move_toward(_scope_k, 1.0 if want else 0.0, delta * float(specials.get("sniper_zoom_speed")) * 0.25)
	var fov := lerpf(_scope_base_fov, float(specials.get("sniper_zoom_fov")) if sniper else _scope_base_fov * focus_fov_scale, ease(_scope_k, -1.8))
	cam.fov = fov
	if _scope_base_sens > 0.0:
		player.set("mouse_sensitivity", _scope_base_sens * (fov / _scope_base_fov if bool(specials.get("sniper_scaled_sensitivity")) else 1.0))
	if _scope_k <= 0.0:
		cam.fov = _scope_base_fov
		if _scope_base_sens > 0.0:
			player.set("mouse_sensitivity", _scope_base_sens)

# ---------------------------------------------------------------- throwables: hold for distance, arc preview

## Grenade Rules (WeaponSpecials): 6 ft based blast radii, flashbang stun, smoke time, caltrops damage / slow.
func _apply_grenade_rules() -> void:
	for g in ["frag_grenade", "pipe_bomb", "dynamite", "flashbang", "smoke_grenade", "incendiary_grenade", "molotov", "caltrops"]:
		mgr.call("set_archetype_value", g, "radius", float(specials.call("grenade_radius", g)) / maxf(float(mgr.get("explosion_radius_multiplier")), 0.01))
	mgr.call("set_archetype_value", "flashbang", "stun", float(specials.get("flashbang_stun_duration")))
	mgr.call("set_archetype_value", "smoke_grenade", "zone_time", float(specials.get("smoke_duration")))
	mgr.call("set_archetype_value", "caltrops", "count", 1) # one bag; it bursts into caltrops_mini_count on landing
	mgr.call("set_archetype_value", "caltrops", "effect", "trap") # launcher round bursts into caltrops on contact
	mgr.call("set_archetype_value", "caltrops", "mini_radius", float(specials.get("caltrops_mini_radius")))
	mgr.call("set_archetype_value", "caltrops", "damage", float(specials.get("caltrops_damage")))
	mgr.call("set_archetype_value", "caltrops", "snare_factor", float(specials.get("caltrops_slow_factor")))
	mgr.call("set_archetype_value", "caltrops", "snare", float(specials.get("caltrops_slow_seconds")))

## Flashbang: a real stun for everything caught, bosses included (with the yellow stars).
func flash_stun(t: Node3D, duration: float) -> void:
	specials.call("stun", t, duration)

## Pipe bomb in hand: its timer runs from the start of the charge, beeping (faster after the threshold). If it runs
## out before you let go, it goes off in your hand. Returns true when it blew up.
func _step_pipe_in_hand(held: float) -> bool:
	var total := float(specials.get("pipe_bomb_fuse_duration"))
	if held < 0.05:
		_pipe_beep_t = 0.0
	_pipe_beep_t -= get_process_delta_time()
	if _pipe_beep_t <= 0.0:
		_pipe_beep_t = float(specials.call("pipe_beep_interval", held))
		specials.call("play_beep")
	if held < total:
		return false
	_charge_id = ""
	var player := _player()
	var at := player.global_position + Vector3(0.0, 1.0, 0.0)
	var radius := float(mgr.call("radius_of", "pipe_bomb"))
	mgr.call("explode", "pipe_bomb", car, at, player)
	var held_eq := equipped_archetype()
	if str(held_eq.get("archetype", "")) == "pipe_bomb":
		_use_throwable(held_eq) # it went off in your hand: that piece is gone too
	Fx.fx_explosion(car as Node3D, at, radius, mgr.call("strip_color", "pipe_bomb", 0))
	specials.call("pipe_self_damage", player, at, radius)
	_flash("PIPE BOMB WENT OFF IN YOUR HAND")
	_next_msec = Time.get_ticks_msec() + int(float(mgr.call("get_archetype", "pipe_bomb").get("cooldown", 0.9)) * 1000.0)
	return true

## Category 7 throwing weapons: tunables from WeaponSpecials onto the archetype table.
func _apply_throw7_rules() -> void:
	# Pilum is a tier 7.3 throwable (javelin's arc, range and swing time): moved at runtime, weapon_specials.gd untouched.
	var t72 := PackedStringArray()
	for tid in specials.get("tier_7_2_ids"):
		if str(tid) != "pilum":
			t72.append(str(tid))
	specials.set("tier_7_2_ids", t72)
	var t73: PackedStringArray = specials.get("tier_7_3_ids")
	if not t73.has("pilum"):
		t73.append("pilum")
	specials.set("tier_7_3_ids", t73)
	for id in specials.get("tier_7_1_ids"):
		mgr.call("set_archetype_value", str(id), "damage", float(specials.get("tier_7_1_damage")))
	for id in ["throwing_knife", "dart", "shuriken", "kunai", "tomahawk", "chakram", "pilum", "javelin", "throwing_club", "bolas"]:
		mgr.call("set_archetype_value", id, "no_assist", true) # they fly where the preview shows
	mgr.call("set_archetype_value", "pilum", "pierce", maxi(int(specials.get("pilum_max_pierce_targets")) - 1, 0))
	mgr.call("set_archetype_value", "javelin", "pierce", maxi(int(specials.get("javelin_max_pierce_targets")) - 1, 0))
	mgr.call("set_archetype_value", "pilum", "hit_radius_scale", float(specials.get("pilum_hit_radius_scale")))
	mgr.call("set_archetype_value", "javelin", "hit_radius_scale", float(specials.get("javelin_hit_radius_scale")))
	mgr.call("set_archetype_value", "chakram", "pierce", 0) # pops up on its first hit instead
	mgr.call("set_archetype_value", "throwing_club", "pierce", 0)
	mgr.call("set_archetype_value", "bolas", "pierce", 0)

func _is_t7(id: String) -> bool:
	return id != "" and int(specials.call("throw7_tier", id)) > 0

## One throwing weapon off the equipped stack; the last one leaves your hand for good.
func _use_throwable(eq: Dictionary) -> void:
	var left := WeaponDrops.count_of(eq) - 1
	specials.call("patch_item", _player(), str(eq.get("id", "")), "count", left if left > 0 else null)
	if left <= 0:
		_flash("OUT OF %s" % str(eq.get("name", "THROWABLES")).to_upper())

func _is_throwable(id: String) -> bool:
	return id != "" and (specials.get("throw_charge_ids") as PackedStringArray).has(id)

func _throw_distance(id: String, held: float) -> float:
	return float(specials.call("throw_distance", held, float(mgr.call("get_archetype", id).get("range", 10.0))))

## The arc preview: glowing beads along the same flight the projectile will take (same lob maths), and a ring where it lands.
func _step_arc() -> void:
	var player := _player()
	var id := _sync(equipped_archetype()) if player != null else ""
	var t7 := _is_t7(id)
	var show := bool(specials.get("show_throw_arc")) and (_is_throwable(id) or (t7 and _charge_id == id)) and _can_act(player)
	if not show:
		if _arc != null:
			_arc.visible = false
			_arc_land.visible = false
		return
	if _arc == null:
		_build_arc()
	var held := float(Time.get_ticks_msec() - _charge_start) / 1000.0 if _charge_id == id else 0.0
	var dist := _throw_distance(id, held) if not t7 else 0.0
	var cam := get_viewport().get_camera_3d()
	var fwd: Vector3 = -cam.global_transform.basis.z if cam != null else player.call("get_facing_direction")
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
	var d: Dictionary = mgr.call("get_archetype", id)
	var ang := deg_to_rad(float(d.get("lob_angle", 38.0)))
	var pm := float(mgr.get("projectile_speed_multiplier"))
	var g := 14.0 * pm * pm # = weapon_archetype_projectile.gd LOB_GRAVITY
	var v := sqrt(maxf(dist, 1.0) * 14.0 / maxf(sin(2.0 * ang), 0.1)) * pm
	var vel := (fwd * cos(ang) + Vector3.UP * sin(ang)) * v
	var straight_until := -1.0
	var drop_g := 0.0
	if t7: # same flight as weapon_archetype_projectile.gd _setup_throw7
		var plan: Dictionary = specials.call("throw7_plan", id, held)
		var tt := float(plan["time"])
		g = float(plan["gravity"])
		vel = fwd * (float(plan["dist"]) / tt)
		if bool(plan["straight"]):
			straight_until = float(plan["dist"])
			drop_g = float(plan["drop_gravity"])
		else:
			vel.y = (0.5 * g * tt * tt - float(plan["launch_height"])) / tt
	var pos := player.global_position + Vector3(0.0, 1.25, 0.0) + fwd * 0.55
	var flown := 0.0
	var space := player.get_world_3d().direct_space_state
	var pts: Array[Vector3] = [pos]
	var land := Vector3.INF
	var land_n := Vector3.UP
	var dt := 1.0 / 60.0
	var t := 0.0
	while t < float(specials.get("throw_arc_max_time")):
		if straight_until > 0.0 and flown >= straight_until:
			g = drop_g
			straight_until = -1.0
		var nv := vel - Vector3(0.0, g * dt, 0.0)
		var np := pos + nv * dt
		var q := PhysicsRayQueryParameters3D.create(pos, np)
		if player is CollisionObject3D:
			q.exclude = [(player as CollisionObject3D).get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			land = hit["position"]
			land_n = hit["normal"]
			pts.append(land)
			break
		pts.append(np)
		flown += pos.distance_to(np)
		pos = np
		vel = nv
		t += dt
	var n := maxi(int(specials.get("throw_arc_dots")), 2)
	var mm := _arc.multimesh
	mm.instance_count = n
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
	var s := float(specials.get("throw_arc_dot_size"))
	for k in n:
		var target := total * float(k) / float(n - 1)
		var acc := 0.0
		var p := pts[pts.size() - 1]
		for i in range(1, pts.size()):
			var seg := pts[i].distance_to(pts[i - 1])
			if acc + seg >= target:
				p = pts[i - 1].lerp(pts[i], (target - acc) / maxf(seg, 0.0001))
				break
			acc += seg
		var sc := s * lerpf(0.6, 1.15, float(k) / float(n - 1)) # beads swell toward the landing point
		mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * sc), p))
	_arc.visible = true
	_arc_land.visible = land != Vector3.INF
	if _arc_land.visible:
		var up := land_n.normalized()
		var side := up.cross(Vector3.FORWARD) if absf(up.dot(Vector3.FORWARD)) < 0.95 else up.cross(Vector3.RIGHT)
		var r := clampf(float(mgr.call("radius_of", id)), 0.5, 6.0)
		if t7:
			r = float(specials.call("grenade_radius", "frag_grenade")) if id == "bolas" else 0.35
		var pulse := 1.0 + 0.06 * sin(Time.get_ticks_msec() * 0.008)
		_arc_land.global_transform = Transform3D(Basis(side.normalized(), up, side.cross(up).normalized()).scaled(Vector3(r, 1.0, r) * pulse), land + up * 0.04)

func _build_arc() -> void:
	var col: Color = specials.get("throw_arc_color")
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.5
	mat.no_depth_test = false
	mat.rim_enabled = false
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 10
	sphere.rings = 6
	sphere.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sphere
	_arc = MultiMeshInstance3D.new()
	_arc.name = "ThrowArc"
	_arc.multimesh = mm
	_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arc.top_level = true
	add_child(_arc)
	# landing ring: thin glowing torus (outer) + faint filled disc showing the blast area
	var lc: Color = specials.get("throw_arc_land_color")
	var ring_mat := mat.duplicate() as StandardMaterial3D
	ring_mat.albedo_color = lc
	ring_mat.emission = lc
	var torus := TorusMesh.new()
	torus.inner_radius = 0.94
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 6
	torus.material = ring_mat
	_arc_land = MeshInstance3D.new()
	_arc_land.name = "ThrowArcLanding"
	_arc_land.mesh = torus
	_arc_land.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arc_land.top_level = true
	add_child(_arc_land)
	var disc_mat := ring_mat.duplicate() as StandardMaterial3D
	disc_mat.albedo_color = Color(lc.r, lc.g, lc.b, 0.16)
	disc_mat.emission_energy_multiplier = 0.6
	var disc := CylinderMesh.new()
	disc.top_radius = 0.94
	disc.bottom_radius = 0.94
	disc.height = 0.01
	disc.radial_segments = 40
	disc.material = disc_mat
	var dmi := MeshInstance3D.new()
	dmi.mesh = disc
	dmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arc_land.add_child(dmi)

## Crosshair: visible while an "aimed" weapon is equipped; sits where the arrow would land at the current draw.
func _step_crosshair() -> void:
	if _crosshair == null:
		return
	var player := _player()
	var id := str(equipped_archetype().get("archetype", ""))
	var d: Dictionary = mgr.call("get_archetype", id) if id != "" and bool(mgr.call("has_weapon", id)) else {}
	var show := bool(specials.get("show_crosshair")) and (bool(d.get("aimed", false)) or id in FOCUS_WEAPONS) and player != null and _can_act(player)
	_crosshair.visible = show
	if not show:
		return
	var held := float(Time.get_ticks_msec() - _charge_start) / 1000.0 if _charge_id == "bow" else 0.0
	var shot: Dictionary = specials.call("bow_shot", held)
	var cam := get_viewport().get_camera_3d()
	var at := _aim_screen_point()
	if id in BULLET_GUNS or id == "grenade_launcher":
		_crosshair.set("scope_k", _scope_k if id == "sniper_rifle" else 0.0) # only the sniper gets the scope overlay
		_crosshair.call("place", at, 0.0)
		return
	if cam != null and bool(specials.get("crosshair_follows_range")):
		var fwd := -cam.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
		var origin := player.global_position + Vector3(0.0, 1.25, 0.0) + fwd * 0.55
		var point := origin + fwd * float(shot["range"]) - Vector3(0.0, float(shot["drop"]), 0.0)
		if not cam.is_position_behind(point):
			at = cam.unproject_position(point)
	_crosshair.call("place", at, clampf(held / maxf((float(specials.get("bow_max_range")) - float(specials.get("bow_min_range"))) / maxf(float(specials.get("bow_range_per_second")), 0.01), 0.01), 0.0, 1.0) if _charge_id == "bow" else 0.0)

func show_stun_stars(t: Node3D, duration: float) -> void:
	specials.call("show_stun_stars", t, duration)

# ---------------------------------------------------------------- helpers

## Adds a baked clip file to Space Nomad's AnimationPlayer (library "weapon_fx") and returns its name, or &"" if none exists.
func _clip(clip_name: String, paths: PackedStringArray) -> StringName:
	var player := _player()
	var ap := player.get("anim_player") as AnimationPlayer if player != null else null
	if ap == null:
		return &""
	var full := StringName("weapon_fx/" + clip_name)
	if ap.has_animation(full):
		return full
	for p in paths:
		if ResourceLoader.exists(p):
			var a := load(p) as Animation
			if a == null:
				continue
			if not ap.has_animation_library(&"weapon_fx"):
				ap.add_animation_library(&"weapon_fx", AnimationLibrary.new())
			ap.get_animation_library(&"weapon_fx").add_animation(StringName(clip_name), a)
			return full
	return &""

## Short message on the car's HIT marker label ("NO FUEL", "HARPOON SHATTERED").
func _flash(text: String) -> void:
	var hit_label := car.get("hit_label") as Label if car != null else null
	if hit_label == null:
		return
	var tw: Variant = car.get("hit_tween")
	if tw is Tween and (tw as Tween).is_valid():
		(tw as Tween).kill()
	hit_label.text = text
	hit_label.modulate.a = 1.0
	var nt := car.create_tween()
	nt.tween_property(hit_label, "modulate:a", 0.0, 0.5).set_delay(0.6)
	car.set("hit_tween", nt)

## The car's HIT marker, as its own slash shows it.
func _on_weapon_hit(id: String, target: Node3D, damage: float, info: Dictionary) -> void:
	# Bleed-status weapons build bleed on every hit (battleaxe / kusarigama / harpoon do it in their own code paths).
	if damage > 0.0 and id != "battleaxe" and id != "kusarigama" and id != "harpoon":
		var beq := equipped_archetype()
		if str(beq.get("status", "")) == "bleed" and str(beq.get("archetype", "")) == id:
			specials.call("weapon_bleed_hit", target, id, int(beq.get("rarity", 0)))
	var hit_label := car.get("hit_label") as Label if car != null else null
	if _hit_frame == Engine.get_process_frames() or hit_label == null:
		return
	_hit_frame = Engine.get_process_frames()
	var tw: Variant = car.get("hit_tween")
	if tw is Tween and (tw as Tween).is_valid():
		(tw as Tween).kill()
	var el := get_node_or_null("/root/Elements")
	if el != null and el.has_method("sync_hit_marker"):
		el.call("sync_hit_marker", hit_label)
	hit_label.text = "CRIT" if bool(info.get("crit", false)) else ("STUN" if damage <= 0.0 else "HIT")
	hit_label.modulate.a = 1.0
	var nt := car.create_tween()
	nt.tween_property(hit_label, "modulate:a", 0.0, 0.3).set_delay(0.1)
	car.set("hit_tween", nt)

func _exit_tree() -> void:
	if _scope_k > 0.0: # leave the camera as we found it
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		if cam != null and _scope_base_fov > 0.0:
			cam.fov = _scope_base_fov
		var p := _player()
		if p != null and _scope_base_sens > 0.0:
			p.set("mouse_sensitivity", _scope_base_sens)
	_saw_engine_stop()
