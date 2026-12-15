extends Node
## Lets the 46 archetype weapons (weapon_archetypes_manager.gd) fight in every car. A car's _try_slash() starts with
##   if WeaponArchetypeCombat.intercept(self): return
## When the equipped weapon is an archetype item (inventory dictionary with an "archetype" key), this takes the attack:
## the weapon's own hitbox, reach, wind-up, knockback tier, projectiles and rarity / element, with damage still going through
## Elements.blade_hit (1.5x triangle, hit marker). Any other weapon (the Laser Light Blade, the elemental blades) returns
## false, and the car's own slash runs exactly as before.
## The node is created on the car the first time it is needed and lives as the car's child "WeaponArchetypeCombat".

const Manager := preload("res://scripts/weapon_archetypes_manager.gd")
const Fx := preload("res://scripts/weapon_archetype_projectile.gd")
const BladeSfx := preload("res://scripts/blade_sfx.gd")
const BladeWall := preload("res://scripts/blade_wall.gd")
const INVENTORY_META_KEY := "infinity_train_inventory_state"
const NODE_NAME := "WeaponArchetypeCombat"

## Swing clips used for melee archetypes when the car has none of its own (car_base.blade_anim_names wins).
@export var fallback_anim_names: PackedStringArray = PackedStringArray(["sword_regular_a", "sword_regular_b"])
## Hold the attack button to keep firing auto weapons (machine gun, chainsaw).
@export var auto_fire_on_hold: bool = true

var car: Node
var mgr: Node
var _next_msec: int = 0
var _combo: int = 0
var _tick: int = 0
var _hit_frame: int = -1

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

func _player() -> Node3D:
	return car.get("player") as Node3D if car != null else null

func _sync(eq: Dictionary) -> String:
	var id := str(eq.get("archetype", ""))
	mgr.set("active_rarity", clampi(int(eq.get("rarity", 0)), 0, 4))
	mgr.set("active_element", str(eq.get("element", "")))
	return id if bool(mgr.call("has_weapon", id)) else ""

func try_attack() -> bool:
	var player := _player()
	if player == null or bool(car.get("is_exiting")):
		return false
	if not bool(player.get("controls_enabled")) or bool(player.get("is_sitting")) or bool(player.get("inventory_open")):
		return false
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	if DisplayServer.get_name() != "headless" and not click_scheme and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return false
	var id := _sync(equipped_archetype())
	var now := Time.get_ticks_msec()
	if id == "" or now < _next_msec:
		return false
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
		player.call("play_action_clip", StringName(anims[_combo % anims.size()]), float(t["anim_speed"]))
	_combo += 1
	_tick += 1
	if not auto or _tick % 4 == 1:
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
		_resolve(id, swing)
	else:
		get_tree().create_timer(wind).timeout.connect(_resolve.bind(id, swing))
	return true

func _process(_delta: float) -> void:
	if not auto_fire_on_hold or car == null or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	var id := _sync(equipped_archetype())
	if id != "" and bool(mgr.call("is_auto", id)):
		try_attack()

func _target_within(dist: float) -> bool:
	var player := _player()
	for n in get_tree().get_nodes_in_group("blade_target"):
		var t := n as Node3D
		if t != null and t.get("alive") != false and t.global_position.distance_to(player.global_position) <= dist:
			return true
	return false

func _resolve(id: String, swing: int) -> void:
	var player := _player()
	if player == null or not is_inside_tree() or bool(car.get("is_exiting")):
		return
	var facing: Vector3 = player.call("get_facing_direction")
	if bool(mgr.call("is_melee", id)):
		var origin := player.global_position + Vector3(0.0, 1.0, 0.0)
		var res: Dictionary = mgr.call("resolve_melee", id, car, player, origin, facing, swing)
		if not bool(res["hit_any"]) and not bool(mgr.call("is_auto", id)) \
				and BladeWall.try_bounce(car, player, origin, facing, minf(float(mgr.call("reach_of", id)), 3.0)):
			_next_msec = maxi(_next_msec, Time.get_ticks_msec() + int(BladeWall.bounce_lockout * 1000.0))
	else:
		mgr.call("fire", id, car, player, player.global_position + Vector3(0.0, 1.25, 0.0) + facing * 0.55, facing)

## The car's HIT marker, as its own slash shows it.
func _on_weapon_hit(_id: String, _target: Node3D, damage: float, info: Dictionary) -> void:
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
