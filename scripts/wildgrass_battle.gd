extends Node
## Turn-based battle of the Wildgrass Car. The car hands over one wild creature; Space Nomad and the creature take turns
## until it is knocked out or caught with the Master Star. The player's turn is a menu (STRIKE, OVER CHARGE, BRACE,
## STIM-PACK, MASTER STAR); the creature answers with a basic attack or a signature move that takes one turn to charge.
## Damage uses the game's own rules: Laser Light Blade damage, weapon rarity bonus and the 1.5x elemental advantage both
## ways (Elements.get_multiplier). Every number below is pushed in by name from the car's exports.

signal finished(result: String, entry: Dictionary)
signal _picked(action: String)

const Creature := preload("res://scripts/wildgrass_creature.gd")
const SHIELD_SHADER := preload("res://assets/wildgrass_car/shaders/brace_shield.gdshader")
const Star := preload("res://scripts/master_star_model.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const PlayerOvercharge := preload("res://scripts/player_overcharge.gd")
const StimPacks := preload("res://scripts/stim_packs.gd")
const ItemRarity := preload("res://scripts/item_rarity.gd")
const CheatState := preload("res://scripts/cheats.gd")
const BladeSfx := preload("res://scripts/blade_sfx.gd")
const ACTIONS: Array[String] = ["strike", "overcharge", "brace", "stim", "star"]

var strike_damage_multiplier: float = 1.0
var overcharge_strike_multiplier: float = 2.2
var overcharge_recharge_turns: int = 2
var brace_damage_taken: float = 0.4
var brace_parry_stuns: bool = true
var creature_basic_damage: float = 4.0
var creature_signature_damage: float = 11.0
var creature_signature_chance: float = 0.34
var capture_hp_threshold: float = 0.35
var capture_chance_at_threshold: float = 0.6
var capture_chance_at_one_hp: float = 0.95
var failed_capture_keeps_star: bool = true
var poison_turn_fraction: float = 0.25
var poison_turns: int = 3
var frozen_hits_to_freeze: int = 3
var battle_distance: float = 4.6
var message_seconds: float = 0.9
var battle_text_speed: float = 70.0
var battle_camera_height: float = 1.75
var battle_camera_back: float = 2.7
var battle_camera_side: float = 2.1
var battle_camera_fov: float = 46.0
var capture_camera_distance: float = 3.3
var battle_sfx_db: float = -8.0

var car: Node3D
var player: CharacterBody3D
var active: bool = false
var entry: Dictionary = {}
var foe: Node3D
var foe_hp: float = 1.0
var foe_max: float = 1.0
var foe_charging: bool = false
var foe_stunned: int = 0
var foe_frozen: bool = false
var foe_chill: int = 0
var foe_poison_turns: int = 0
var foe_poison_tick: float = 0.0
var turns_since_signature: int = 1
var oc_wait: int = 0
var braced: bool = false
var caught: bool = false
var turn: int = 0
var _star_told: bool = false

var _layer: CanvasLayer
var _root: Control
var _plate: PanelContainer
var _name_label: Label
var _el_label: Label
var _status_label: Label
var _hp_fill: ColorRect
var _hp_lag: ColorRect
var _hp_text: Label
var _msg_label: Label
var _info_label: Label
var _menu: PanelContainer
var _buttons: Dictionary = {}
var _cam: Camera3D
var _cam_goal: Vector3
var _look_goal: Vector3
var _look: Vector3
var _shake: float = 0.0
var _home_p: Vector3
var _home_f: Vector3
var _dir: Vector3 = Vector3(0, 0, -1)
var _stars: Node3D
var _shield: MeshInstance3D
var _sfx: Dictionary = {}
var _font: Font

func _ready() -> void:
	set_process(false)

# ---------------------------------------------------------------- start / finish

func start(e: Dictionary) -> void:
	if active or player == null:
		return
	active = true
	entry = e
	foe = e["node"] as Node3D
	foe_max = float(e["hp"])
	foe_hp = foe_max
	foe_charging = false
	foe_stunned = 0
	foe_frozen = false
	foe_chill = 0
	foe_poison_turns = 0
	turns_since_signature = 1
	oc_wait = 0
	braced = false
	caught = false
	turn = 0
	_star_told = false
	_font = car.get("project_font") as Font
	if _layer == null:
		_build_ui()
		_build_sfx()
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	player.velocity = Vector3.ZERO
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_home_p = player.global_position
	var d := foe.global_position - _home_p
	d.y = 0.0
	_dir = d.normalized() if d.length() > 0.5 else Vector3(0, 0, -1)
	_home_f = _home_p + _dir * battle_distance
	_home_f.y = foe.global_position.y
	_face_player(_dir)
	_start_camera()
	set_process(true)
	_run()

func _run() -> void:
	await _intro()
	while active:
		turn += 1
		var act: String = await _choose()
		if not _alive():
			break
		braced = false
		await _do_player(act)
		if not _alive():
			break
		if caught:
			await _caught_outro()
			_finish("caught")
			return
		if foe_hp <= 0.0:
			await _knock_out()
			_finish("ko")
			return
		await _foe_turn()
		if not _alive():
			break
		await _end_of_turn()
		if not _alive():
			break
		if foe_hp <= 0.0:
			await _knock_out()
			_finish("ko")
			return
	_finish("abort")

func _alive() -> bool:
	return active and is_inside_tree() and not PlayerHealth.is_dead and is_instance_valid(foe)

func _finish(result: String) -> void:
	if not active:
		return
	active = false
	set_process(false)
	_set_stars(false)
	if _root != null:
		_root.visible = false
	if _cam != null:
		_cam.queue_free()
		_cam = null
	if is_instance_valid(player) and result != "abort":
		var pc := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
		if pc != null:
			pc.make_current()
		if player.has_method("set_controls_enabled"):
			player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	elif is_instance_valid(player):
		var pc2 := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
		if pc2 != null:
			pc2.make_current()
	finished.emit(result, entry)

func _wait(sec: float) -> void:
	await get_tree().create_timer(maxf(sec, 0.01), false).timeout

func _foe_name() -> String:
	return str(foe.call("display_name")) if is_instance_valid(foe) else "IT"

func _foe_element() -> String:
	return str(foe.call("element"))

func _weapon_element() -> String:
	var el := get_node_or_null("/root/Elements")
	return str(el.get("starting_weapon_element")) if el != null else ""

func _mult(attacker: String, defender: String) -> float:
	var el := get_node_or_null("/root/Elements")
	if el == null:
		return 1.0
	return float(el.call("get_multiplier", attacker, defender))

func _el_color(element: String) -> Color:
	var el := get_node_or_null("/root/Elements")
	return el.call("element_color", element) if el != null else Color(0.9, 0.9, 0.9)

# ---------------------------------------------------------------- the turn loop

func _intro() -> void:
	_root.visible = true
	_menu.visible = false
	_plate.modulate.a = 0.0
	_refresh_plate(true)
	foe.call("hop", 0.6, 0.5)
	var tw := create_tween()
	tw.tween_property(foe, "global_position", _home_f, 0.45).set_trans(Tween.TRANS_SINE)
	foe.rotation.y = atan2(-_dir.x, -_dir.z)
	_play("cry", _cry_pitch())
	await _say("%s steps out of the tall grass." % _foe_name())
	create_tween().tween_property(_plate, "modulate:a", 1.0, 0.3)
	var adv := _mult(_weapon_element(), _foe_element())
	if adv > 1.0:
		await _say("Your %s blade has the edge on %s. Hits land x%.1f." % [_weapon_element().to_upper(), _foe_element().to_upper(), adv])
	elif _mult(_foe_element(), _weapon_element()) > 1.0:
		await _say("%s has the edge on your %s blade. Its hits land harder." % [_foe_element().to_upper(), _weapon_element().to_upper()])

func _choose() -> String:
	var star_now := false
	if not _star_told and _star_state() == "ok":
		_star_told = true
		star_now = true
		await _say("%s is worn down. The MASTER STAR can hold it now." % _foe_name(), 0.5)
	_refresh_menu()
	_msg_label.text = "What will you do?"
	_msg_label.visible_ratio = 1.0
	_menu.visible = true
	var order: Array[String] = ACTIONS.duplicate()
	if star_now:
		order.push_front("star")
	for id in order:
		var b := _buttons[id] as Button
		if not b.disabled:
			b.grab_focus()
			_on_focus(id)
			break
	var a: String = await _picked
	_menu.visible = false
	_info_label.text = ""
	return a

func _do_player(act: String) -> void:
	match act:
		"strike":
			await _strike(1.0, false)
		"overcharge":
			oc_wait = overcharge_recharge_turns + 1
			PlayerOvercharge.drain(PlayerOvercharge.current_value())
			await _say("You pour the whole Over Charge into the blade.", 0.35)
			await _strike(overcharge_strike_multiplier, true)
		"brace":
			braced = true
			_show_shield(true)
			_play("brace")
			await _say("You plant your feet and brace.", 0.5)
		"stim":
			var res: Dictionary = StimPacks.try_use()
			if bool(res.get("ok", false)):
				_play("heal")
				_float_text(player.global_position + Vector3(0, 2.1, 0), "+%d" % int(float(res.get("healed", StimPacks.stim_heal_amount))), Color(1.0, 0.35, 0.35))
				await _say("You inject a Stim-Pack.", 0.6)
			else:
				await _say("The Stim-Pack will not fire.", 0.5)
		"star":
			await _throw_star()

func _strike(mult: float, heavy: bool) -> void:
	var from := _home_p
	var to := foe.global_position - _dir * (1.9 + float(foe.call("height")) * 0.25)
	to.y = from.y
	var tw := create_tween()
	tw.tween_property(player, "global_position", to, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tw.finished
	if not _alive():
		return
	var names: PackedStringArray = car.get("blade_anim_names")
	if names.size() > 0 and player.has_method("play_action_clip"):
		player.call("play_action_clip", StringName(names[turn % names.size()]), 1.0)
	BladeSfx.play_slash(car)
	if car.has_method("_spawn_slash_arc"):
		car.call("_spawn_slash_arc", float(player.get("slash_direction")) if player.get("slash_direction") != null else 1.0)
	await _wait(0.16)
	if not _alive():
		return
	var wel := _weapon_element()
	var el := get_node_or_null("/root/Elements")
	var adv := _mult(wel, _foe_element())
	if wel == "Poison" and el != null:
		adv = float(el.get("poison_direct_multiplier"))
	var dmg := float(car.get("blade_damage")) * strike_damage_multiplier * mult * adv * (1.0 + ItemRarity.total("damage_bonus") / 100.0)
	if CheatState.cheat_one_punch_man:
		dmg = foe_max * 10.0
	_hurt_foe(dmg, _el_color(wel) if adv > 1.0 else Color(1, 1, 1))
	BladeSfx.play_hit_marker(car)
	_shake = 0.22 if heavy else 0.1
	if heavy:
		Star.dust(car, foe.call("center"), Color(0.55, 0.9, 1.0), 26, 4.5)
	var back := create_tween()
	back.tween_interval(0.22)
	back.tween_property(player, "global_position", from, 0.22).set_trans(Tween.TRANS_SINE)
	if adv > 1.0 and wel != "Poison":
		await _say("ELEMENT ADVANTAGE  //  x%.1f" % adv, 0.45)
	else:
		await _wait(0.5)
	if not _alive() or foe_hp <= 0.0:
		return
	if wel == "Poison" and foe_poison_turns <= 0:
		foe_poison_turns = poison_turns
		foe_poison_tick = dmg * poison_turn_fraction
		await _say("%s is poisoned." % _foe_name(), 0.4)
	elif wel == "Frozen" and not foe_frozen:
		foe_chill += 1
		if foe_chill >= frozen_hits_to_freeze:
			foe_chill = 0
			foe_frozen = true
			foe.call("set_flash", 0.45, Color(0.6, 0.92, 1.0))
			foe.set("animate", false)
			await _say("%s freezes solid." % _foe_name(), 0.4)
	_refresh_plate()

func _hurt_foe(dmg: float, col: Color) -> void:
	foe_hp = maxf(foe_hp - dmg, 0.0)
	foe.call("flinch", col)
	_float_text(foe.call("center") + Vector3(0, float(foe.call("height")) * 0.6, 0), "-%s" % _num(dmg), col)
	_play("hit")
	_refresh_plate()

func _num(v: float) -> String:
	return str(int(round(v))) if absf(v - round(v)) < 0.05 else "%.1f" % v

func _foe_turn() -> void:
	if foe_frozen:
		foe_frozen = false
		await _say("%s is frozen and cannot move." % _foe_name(), 0.5)
		foe.call("set_flash", 0.0)
		foe.set("animate", true)
		_refresh_plate()
		return
	if foe_stunned > 0:
		foe_stunned -= 1
		await _say("%s is stunned." % _foe_name(), 0.5)
		if foe_stunned <= 0:
			_set_stars(false)
		_refresh_plate()
		return
	var info: Dictionary = Creature.info(str(foe.get("kind")))
	if foe_charging:
		foe_charging = false
		turns_since_signature = 0
		foe.call("set_charge", false)
		await _say("%s unleashes %s!" % [_foe_name(), str(info["signature"])], 0.2)
		await _signature_fx()
		if not _alive():
			return
		var parried := braced and brace_parry_stuns
		_hit_player(creature_signature_damage, true)
		if parried:
			foe_stunned = 1
			_set_stars(true)
			await _say("You hold your ground. %s reels." % _foe_name(), 0.5)
		else:
			await _wait(0.45)
		_refresh_plate()
		return
	turns_since_signature += 1
	if turns_since_signature >= 2 and randf() < creature_signature_chance:
		foe_charging = true
		foe.call("set_charge", true)
		_play("charge", _cry_pitch())
		_refresh_plate()
		await _say(str(info["charge"]) % _foe_name(), 0.6)
		return
	await _say("%s uses %s." % [_foe_name(), str(info["basic"])], 0.15)
	foe.call("crouch", 0.2)
	await _wait(0.22)
	if not _alive():
		return
	var near := _home_p + _dir * 1.5
	near.y = _home_f.y
	foe.call("stretch", 0.12)
	var tw := create_tween()
	tw.tween_property(foe, "global_position", near, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	if not _alive():
		return
	_hit_player(creature_basic_damage, false)
	var back := create_tween()
	back.tween_interval(0.12)
	back.tween_property(foe, "global_position", _home_f, 0.3).set_trans(Tween.TRANS_SINE)
	await _wait(0.6)

func _hit_player(base: float, big: bool) -> void:
	var dmg := base * _mult(_foe_element(), _weapon_element())
	if braced:
		dmg *= brace_damage_taken
	PlayerHealth._invuln_until_msec = 0 # a turn is never dodged by leftover i-frames
	var before := PlayerHealth.current_health()
	var landed := PlayerHealth.damage(dmg)
	var lost := before - PlayerHealth.current_health()
	var at := player.global_position + Vector3(0, 1.1, 0)
	Star.dust(car, at, _el_color(_foe_element()), 30 if big else 14, 4.0 if big else 2.6)
	_shake = 0.3 if big else 0.14
	_play("hit")
	if braced:
		_show_shield(false)
		_play("brace")
	if landed:
		_float_text(player.global_position + Vector3(0, 2.1, 0), "-%s" % _num(lost if lost > 0.0 else dmg), Color(1.0, 0.4, 0.35))
		if not PlayerHealth.is_dead and not braced and player.has_method("play_action_clip"):
			player.call("play_action_clip", &"hit_chest", 1.0)
	else:
		_float_text(player.global_position + Vector3(0, 2.1, 0), "BLOCKED", Color(0.7, 0.9, 1.0))

func _end_of_turn() -> void:
	_show_shield(false, true)
	if oc_wait > 0:
		oc_wait -= 1
	if foe_poison_turns > 0 and foe_hp > 0.0:
		foe_poison_turns -= 1
		_hurt_foe(foe_poison_tick, _el_color("Poison"))
		await _say("Poison eats at %s." % _foe_name(), 0.3)

func _knock_out() -> void:
	foe_charging = false
	_set_stars(false)
	_play("ko", _cry_pitch() * 0.7)
	var wait_t: float = foe.call("faint")
	await _say("%s is down." % _foe_name(), 0.2)
	Star.dust(car, foe.global_position + Vector3(0, 0.5, 0), _el_color(_foe_element()), 22, 2.6)
	await _wait(maxf(wait_t - 0.7, 0.3))

# ---------------------------------------------------------------- the Master Star

func capture_chance() -> float:
	var frac := foe_hp / maxf(foe_max, 0.001)
	if frac > capture_hp_threshold:
		return 0.0
	var k := 1.0 - clampf(frac / maxf(capture_hp_threshold, 0.001), 0.0, 1.0)
	return clampf(lerpf(capture_chance_at_threshold, capture_chance_at_one_hp, k), 0.0, 1.0)

func _throw_star() -> void:
	var chance := capture_chance()
	var ok := randf() < chance or CheatState.cheat_one_punch_man
	await _say("You raise the MASTER STAR.", 0.25)
	var star := Star.build(0.46)
	car.add_child(star)
	# it leaves Space Nomad's hand as the small black hole it is there, and swells on the way
	var in_hand := car.has_method("hand_star_position")
	var hand: Vector3 = car.call("hand_star_position") if in_hand else player.global_position + Vector3(0, 1.9, 0) + _dir * 0.3
	var small := clampf(float(car.get("hand_star_size")) / 0.46, 0.05, 1.0) if in_hand else 1.0
	if in_hand:
		car.call("show_hand_star", false)
	star.scale = Vector3.ONE * small
	var over: Vector3 = (foe.call("center") as Vector3) + Vector3(0, float(foe.call("height")) * 0.5 + 0.9, 0)
	star.global_position = hand
	var spin := create_tween().set_loops()
	spin.tween_property(star, "rotation:y", TAU, 1.6).from(0.0)
	_play("throw")
	var fly := create_tween()
	fly.tween_method(func(u: float) -> void:
		if is_instance_valid(star):
			star.global_position = hand.lerp(over, u) + Vector3(0, sin(u * PI) * 1.6, 0)
			star.scale = Vector3.ONE * lerpf(small, 1.0, u), 0.0, 1.0, 0.55)
	_look_goal = over - Vector3(0, 0.4, 0)
	# the camera closes in on the star for the catch
	var wide := _cam_goal
	var toward := wide - over
	toward.y = 0.0
	_cam_goal = over + toward.normalized() * minf(toward.length(), capture_camera_distance) + Vector3(0, 0.25, 0)
	await fly.finished
	if not _alive():
		star.queue_free()
		return
	# the creature is drawn up into the star
	foe.set("animate", false)
	foe.call("set_flash", 0.9, Star.GOLD)
	var rig := foe.get("rig") as Node3D
	var up := over.y - foe.global_position.y
	# the black hole draws it out long and thin on the way in
	var pull := create_tween().set_parallel(true)
	pull.tween_property(rig, "scale:x", 0.03, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	pull.tween_property(rig, "scale:z", 0.03, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	pull.tween_property(rig, "scale:y", 1.5, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	pull.tween_property(rig, "scale:y", 0.03, 0.2).set_delay(0.3).set_ease(Tween.EASE_IN)
	pull.tween_property(rig, "position:y", up / maxf(foe.scale.y, 0.01), 0.5).set_ease(Tween.EASE_IN)
	_play("draw")
	await pull.finished
	rig.visible = false
	Star.dust(car, over, Star.GOLD, 20, 2.4)
	var rest := Vector3(over.x, foe.global_position.y + 1.35, over.z)
	_look_goal = rest
	var drop := create_tween()
	drop.tween_property(star, "global_position", rest, 0.3).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	await drop.finished
	# five lights catch in its orbit one by one: all five and it holds
	var lit := 5 if ok else randi_range(1, 4)
	var tips := Star.tips(0.46)
	var lights: Array = []
	for i in lit:
		if not _alive():
			break
		var g := Star.small(0.09, Color(0.6, 1.0, 1.0))
		star.add_child(g)
		g.position = tips[i] * 1.15
		lights.append(g)
		_play("tick", 1.0 + 0.12 * i)
		var pulse := create_tween()
		pulse.tween_property(star, "scale", Vector3.ONE * 1.18, 0.09)
		pulse.tween_property(star, "scale", Vector3.ONE, 0.16)
		await _wait(0.42)
	if not _alive():
		star.queue_free()
		return
	spin.kill()
	if ok:
		caught = true
		_play("caught")
		Star.dust(car, rest, Star.GOLD, 46, 4.2)
		Star.dust(car, rest, Color(0.6, 1.0, 1.0), 24, 2.6)
		_shake = 0.12
		await _say("It holds. %s is yours." % _foe_name(), 0.7)
		var home := create_tween()
		home.tween_method(func(u: float) -> void:
			if is_instance_valid(star) and is_instance_valid(player):
				star.global_position = rest.lerp(player.global_position + Vector3(0, 1.3, 0), u) + Vector3(0, sin(u * PI) * 1.2, 0)
				star.scale = Vector3.ONE * (1.0 - 0.75 * u), 0.0, 1.0, 0.6)
		await home.finished
		if is_instance_valid(player):
			Star.dust(car, player.global_position + Vector3(0, 1.3, 0), Star.GOLD, 18, 2.0)
		star.queue_free()
		_cam_goal = wide
		return
	# it breaks out
	_cam_goal = wide
	_play("break")
	Star.dust(car, rest, Color(1.0, 0.5, 0.3), 30, 4.0)
	_shake = 0.18
	rig.visible = true
	rig.position.y = 0.0
	foe.call("set_flash", 0.0)
	foe.set("animate", true)
	foe.call("appear", 0.4)
	_play("cry", _cry_pitch())
	var keep := failed_capture_keeps_star
	var to_hand := keep and in_hand
	var back := create_tween()
	back.tween_method(func(u: float) -> void:
		if is_instance_valid(star) and is_instance_valid(player):
			var home: Vector3 = car.call("hand_star_position") if to_hand else player.global_position + Vector3(0, 1.5, 0)
			star.global_position = rest.lerp(home, u) + Vector3(0, sin(u * PI) * 1.4, 0)
			star.scale = Vector3.ONE * lerpf(1.0, small if to_hand else 0.3, u), 0.0, 1.0, 0.5)
	if to_hand: # it settles back into the hand
		back.tween_callback(func() -> void:
			if is_instance_valid(star):
				star.queue_free()
			if is_instance_valid(car):
				car.call("show_hand_star", true, true))
	_look_goal = _default_look()
	if keep:
		await _say("%s breaks out! The star spins back to your hand." % _foe_name(), 0.5)
	else:
		car.call("spend_star")
		await _say("%s breaks out! The star burns out." % _foe_name(), 0.5)
	if is_instance_valid(star):
		star.queue_free()

func _caught_outro() -> void:
	_look_goal = _default_look()
	await _wait(0.2)

# ---------------------------------------------------------------- creature signature moves

func _cry_pitch() -> float:
	var i := Creature.KINDS.find(str(foe.get("kind")))
	return [0.8, 1.3, 0.62, 1.55, 0.5, 1.0, 1.42, 0.72, 1.18, 0.9][clampi(i, 0, 9)]

func _signature_fx() -> void:
	var kind := str(foe.get("kind"))
	var col := _el_color(_foe_element())
	var from: Vector3 = foe.call("center")
	var to := player.global_position + Vector3(0, 1.0, 0)
	foe.call("hop", 0.5, 0.4)
	_play("cast", _cry_pitch())
	match kind:
		"cragback": # curls up and bowls itself at you
			var rig := foe.get("rig") as Node3D
			var near := _home_p + _dir * 1.4
			near.y = _home_f.y
			var roll := create_tween().set_parallel(true)
			roll.tween_property(foe, "global_position", near, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			roll.tween_property(rig, "rotation:x", TAU * 2.0, 0.38)
			await roll.finished
			if is_instance_valid(rig):
				rig.rotation.x = 0.0
			Star.dust(car, near + Vector3(0, 0.3, 0), Color(0.75, 0.62, 0.4), 30, 3.6)
			var back := create_tween()
			back.tween_interval(0.15)
			back.tween_property(foe, "global_position", _home_f, 0.4).set_trans(Tween.TRANS_SINE)
		"tidewyrm": # flings the tail drop up; it comes down as rain
			await _volley(1, col, from + Vector3(0, 0.6, 0), to + Vector3(0, 5.0, 0), 0.4, 0.3, 0.2)
			await _volley(9, col, to + Vector3(0, 5.0, 0), to, 0.0, 1.3, 0.45)
		"rimewing": # a fan of ice shards on a white gust
			Star.dust(car, from, Color(0.9, 0.97, 1.0), 26, 5.0)
			await _volley(11, col, from, to, 0.5, 1.5, 0.4)
		"gloopcap": # the cap coughs a slow cloud of spores
			await _volley(14, col, from + Vector3(0, 0.5, 0), to, 1.4, 1.2, 0.75)
		"sootfist": # crosses the ring in two bounds and swings from the hip
			var close := _home_p + _dir * 1.1
			close.y = _home_f.y
			var dash := create_tween()
			dash.tween_property(foe, "global_position", _home_f.lerp(close, 0.55), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			dash.tween_interval(0.07)
			dash.tween_property(foe, "global_position", close, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			await dash.finished
			foe.call("stretch", 0.12)
			Star.dust(car, to, Color(1.0, 0.6, 0.18), 34, 5.0)
			Star.dust(car, close + Vector3(0, 0.2, 0), Color(0.3, 0.26, 0.28), 14, 2.2)
			var home := create_tween()
			home.tween_interval(0.2)
			home.tween_property(foe, "global_position", _home_f, 0.36).set_trans(Tween.TRANS_SINE)
		"jelliback": # a drift of slow bubbles that all pop at once
			await _volley(8, Color(1.0, 0.6, 0.82), from + Vector3(0, 0.4, 0), to + Vector3(0, 0.7, 0), 0.9, 1.6, 0.95)
			Star.dust(car, to + Vector3(0, 0.4, 0), col, 30, 4.2)
		"nibbloaf": # three heavy pieces of fruit, lobbed underarm one after another
			for k in 3:
				await _volley(1, Color(0.95, 0.5, 0.2), from + Vector3(0, 0.2, 0), to, 2.9 - 0.5 * k, 0.35, 0.34)
		"chillump": # frost runs along the ground, then snaps up under you
			for k in 5:
				Star.dust(car, _home_f.lerp(_home_p, 0.18 + 0.18 * k) + Vector3(0, 0.15, 0), Color(0.9, 0.97, 1.0), 9, 1.5)
				await _wait(0.07)
			await _volley(7, col, _home_p + Vector3(0, 0.1, 0), to + Vector3(0, 0.6, 0), 0.0, 1.0, 0.16)
		"wispaw": # its wisps circle wide and come in from every side
			await _volley(5, col, from + Vector3(0, 0.7, 0), to, 2.2, 3.4, 0.85)
		_: # cindrake: three fireballs lobbed in high arcs
			await _volley(3, Color(1.0, 0.55, 0.15), from + Vector3(0, 0.3, 0), to, 2.4, 0.5, 0.55)

## `count` glowing motes travel from `from` to `to` on arcs `arc` metres high, scattered by `spread`, and pop on arrival.
func _volley(count: int, col: Color, from: Vector3, to: Vector3, arc: float, spread: float, time: float) -> void:
	for i in count:
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.09 if count > 4 else 0.17
		sm.height = sm.radius * 2.0
		sm.radial_segments = 10
		sm.rings = 6
		m.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = col.lerp(Color(1, 1, 1), 0.25) * 1.8
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		car.add_child(m)
		var off := Vector3(randf_range(-1, 1), randf_range(-0.4, 0.6), randf_range(-1, 1)) * spread * 0.5
		var a := from + off * 0.4
		var b := to + off
		var h := arc * randf_range(0.7, 1.2)
		m.global_position = a
		var tw := create_tween()
		tw.tween_interval(0.035 * i)
		tw.tween_method(func(u: float) -> void:
			if is_instance_valid(m):
				m.global_position = a.lerp(b, u) + Vector3(0, sin(u * PI) * h, 0), 0.0, 1.0, time * randf_range(0.85, 1.15))
		tw.tween_callback(func() -> void:
			if is_instance_valid(m):
				Star.dust(car, m.global_position, col, 6, 1.8)
				m.queue_free())
	await _wait(time + 0.035 * count + 0.05)

# ---------------------------------------------------------------- small effects

func _face_player(d: Vector3) -> void:
	var vis = player.get("visual")
	if vis is Node3D:
		(vis as Node3D).rotation.y = atan2(d.x, d.z)

func _float_text(at: Vector3, text: String, col: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = _font
	l.font_size = 72
	l.pixel_size = 0.0055
	l.modulate = col
	l.outline_size = 16
	l.outline_modulate = Color(0.02, 0.03, 0.05)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	car.add_child(l)
	l.global_position = at
	var tw := l.create_tween()
	tw.tween_property(l, "global_position:y", at.y + 0.9, 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.3).set_delay(0.5)
	tw.tween_callback(l.queue_free)

## Circling yellow stars over a stunned creature (the project's stun cue).
func _set_stars(on: bool) -> void:
	if not on:
		if _stars != null and is_instance_valid(_stars):
			_stars.queue_free()
		_stars = null
		return
	if _stars != null and is_instance_valid(_stars):
		return
	_stars = Node3D.new()
	_stars.name = "StunStars"
	foe.add_child(_stars)
	_stars.position = Vector3(0, float(Creature.info(str(foe.get("kind")))["height"]) + 0.25, 0)
	for i in 4:
		var s := Star.small(0.085)
		var a := TAU * float(i) / 4.0
		s.position = Vector3(cos(a) * 0.38, 0.0, sin(a) * 0.38)
		_stars.add_child(s)

func _show_shield(on: bool, quiet: bool = false) -> void:
	if not on:
		if _shield != null and is_instance_valid(_shield):
			var s := _shield
			_shield = null
			var tw := s.create_tween()
			if not quiet:
				(s.material_override as ShaderMaterial).set_shader_parameter("hit", 1.0)
			tw.tween_property(s, "scale", Vector3.ONE * (1.0 if quiet else 1.3), 0.22)
			tw.parallel().tween_property(s.material_override, "shader_parameter/alpha", 0.0, 0.22)
			tw.tween_callback(s.queue_free)
		return
	if _shield != null and is_instance_valid(_shield):
		return
	_shield = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.8
	sm.height = 1.85
	sm.radial_segments = 40
	sm.rings = 20
	_shield.mesh = sm
	var m := ShaderMaterial.new()
	m.shader = SHIELD_SHADER
	m.set_shader_parameter("tint", Color(0.35, 0.9, 1.0, 1.0))
	m.set_shader_parameter("alpha", 1.0)
	m.set_shader_parameter("hit", 0.0)
	_shield.material_override = m
	_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	car.add_child(_shield)
	_shield.global_position = player.global_position + Vector3(0, 0.88, 0)
	_shield.scale = Vector3.ONE * 0.6
	_shield.create_tween().tween_property(_shield, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# ---------------------------------------------------------------- camera

func _default_look() -> Vector3:
	return _home_p.lerp(_home_f, 0.6) + Vector3(0, 0.9, 0)

func _start_camera() -> void:
	var side := Vector3(_dir.z, 0.0, -_dir.x)
	var pos := _home_p - _dir * battle_camera_back + side * battle_camera_side
	if absf(pos.x) > 15.0:
		side = -side
		pos = _home_p - _dir * battle_camera_back + side * battle_camera_side
	_cam_goal = pos + Vector3(0, battle_camera_height, 0)
	_look_goal = _default_look()
	_look = _look_goal
	_cam = Camera3D.new()
	_cam.name = "BattleCam"
	_cam.fov = battle_camera_fov
	car.add_child(_cam)
	var cur := get_viewport().get_camera_3d()
	_cam.global_position = cur.global_position if cur != null else _cam_goal
	_cam.look_at(_look, Vector3.UP)
	_cam.make_current()

func _process(delta: float) -> void:
	if not active:
		return
	if PlayerHealth.is_dead:
		_finish("abort")
		return
	if _cam != null:
		_cam.global_position = _cam.global_position.lerp(_cam_goal, clampf(delta * 3.2, 0.0, 1.0))
		_look = _look.lerp(_look_goal, clampf(delta * 4.0, 0.0, 1.0))
		_cam.look_at(_look, Vector3.UP)
		_shake = maxf(_shake - delta * 0.9, 0.0)
		_cam.h_offset = randf_range(-1, 1) * _shake * 0.35
		_cam.v_offset = randf_range(-1, 1) * _shake * 0.35
	if _stars != null and is_instance_valid(_stars):
		_stars.rotation.y += delta * 5.0
	if _shield != null and is_instance_valid(_shield) and is_instance_valid(player):
		_shield.global_position = player.global_position + Vector3(0, 0.88, 0)

# ---------------------------------------------------------------- UI

func _box(col: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(5)
	s.set_content_margin_all(14)
	return s

func _label(size: int, col: Color) -> Label:
	var l := Label.new()
	if _font != null:
		l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.01, 0.03, 0.04))
	l.add_theme_constant_override("outline_size", 5)
	return l

func _build_ui() -> void:
	var accent := Color(0.45, 1.0, 0.7)
	var ink := Color(0.03, 0.07, 0.08, 0.9)
	_layer = CanvasLayer.new()
	_layer.name = "BattleUI"
	_layer.layer = 7
	add_child(_layer)
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_root)
	# creature plate, top centre
	_plate = PanelContainer.new()
	_plate.add_theme_stylebox_override("panel", _box(ink, accent * Color(1, 1, 1, 0.75)))
	_plate.anchor_left = 0.5
	_plate.anchor_right = 0.5
	_plate.offset_left = -290.0
	_plate.offset_right = 290.0
	_plate.offset_top = 56.0
	_plate.offset_bottom = 142.0
	_root.add_child(_plate)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 6)
	_plate.add_child(pv)
	var row := HBoxContainer.new()
	pv.add_child(row)
	_name_label = _label(26, Color(0.95, 1.0, 0.97))
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_name_label)
	_status_label = _label(16, Color(1.0, 0.86, 0.4))
	row.add_child(_status_label)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(14, 0)
	row.add_child(gap)
	_el_label = _label(18, Color(1, 1, 1))
	row.add_child(_el_label)
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(0, 18)
	pv.add_child(bar)
	var bg := ColorRect.new()
	bg.color = Color(0.0, 0.0, 0.0, 0.75)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.add_child(bg)
	_hp_lag = ColorRect.new()
	_hp_lag.color = Color(1.0, 0.92, 0.6, 0.85)
	_hp_lag.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.add_child(_hp_lag)
	_hp_fill = ColorRect.new()
	_hp_fill.color = accent
	_hp_fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.add_child(_hp_fill)
	var mark := ColorRect.new() # the capture line
	mark.color = Color(1.0, 0.82, 0.3)
	mark.anchor_left = capture_hp_threshold
	mark.anchor_right = capture_hp_threshold
	mark.anchor_bottom = 1.0
	mark.offset_left = -1.5
	mark.offset_right = 1.5
	mark.offset_top = -4.0
	mark.offset_bottom = 4.0
	bar.add_child(mark)
	_hp_text = _label(14, Color(0.85, 0.95, 0.9))
	_hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pv.add_child(_hp_text)
	# message box, bottom left
	var msg := PanelContainer.new()
	msg.add_theme_stylebox_override("panel", _box(ink, accent * Color(1, 1, 1, 0.75)))
	msg.anchor_left = 0.0
	msg.anchor_right = 0.6
	msg.anchor_top = 1.0
	msg.anchor_bottom = 1.0
	msg.offset_left = 232.0
	msg.offset_right = 80.0
	msg.offset_top = -226.0
	msg.offset_bottom = -110.0
	msg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(msg)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 8)
	msg.add_child(mv)
	_msg_label = _label(23, Color(0.95, 1.0, 0.97))
	_msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg_label.custom_minimum_size = Vector2(0, 52)
	mv.add_child(_msg_label)
	_info_label = _label(16, Color(0.62, 0.9, 0.78))
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mv.add_child(_info_label)
	# action menu, bottom right
	_menu = PanelContainer.new()
	_menu.add_theme_stylebox_override("panel", _box(ink, accent * Color(1, 1, 1, 0.75)))
	_menu.anchor_left = 1.0
	_menu.anchor_right = 1.0
	_menu.anchor_top = 1.0
	_menu.anchor_bottom = 1.0
	_menu.offset_left = -420.0
	_menu.offset_right = -28.0
	_menu.offset_top = -364.0
	_menu.offset_bottom = -110.0
	_menu.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(_menu)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 5)
	_menu.add_child(bv)
	var normal := _box(Color(0.06, 0.13, 0.13, 0.9), Color(0.2, 0.42, 0.36))
	normal.set_content_margin_all(7)
	var focus := _box(Color(0.12, 0.34, 0.26, 0.95), accent)
	focus.set_content_margin_all(7)
	var off := _box(Color(0.05, 0.07, 0.08, 0.8), Color(0.16, 0.2, 0.2))
	off.set_content_margin_all(7)
	for id in ACTIONS:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_ALL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if _font != null:
			b.add_theme_font_override("font", _font)
		b.add_theme_font_size_override("font_size", 21)
		b.add_theme_color_override("font_color", Color(0.86, 0.96, 0.92))
		b.add_theme_color_override("font_focus_color", Color(1, 1, 1))
		b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
		b.add_theme_color_override("font_disabled_color", Color(0.42, 0.5, 0.48))
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", focus)
		b.add_theme_stylebox_override("pressed", focus)
		b.add_theme_stylebox_override("focus", focus)
		b.add_theme_stylebox_override("disabled", off)
		b.pressed.connect(_on_pick.bind(id))
		b.focus_entered.connect(_on_focus.bind(id))
		b.mouse_entered.connect(_on_hover.bind(id))
		bv.add_child(b)
		_buttons[id] = b
	var hint := _label(13, Color(0.55, 0.75, 0.68))
	hint.text = "W / S  CHOOSE     E  CONFIRM"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(hint)
	_root.visible = false

func _star_state() -> String:
	if not bool(car.call("star_ready")):
		return "spent"
	if bool(car.call("owns_creature", str(foe.get("kind")))):
		return "owned"
	return "ok" if foe_hp / maxf(foe_max, 0.001) <= capture_hp_threshold else "healthy"

func _refresh_menu() -> void:
	var stims := StimPacks.count()
	(_buttons["strike"] as Button).text = "STRIKE"
	(_buttons["overcharge"] as Button).text = "OVER CHARGE" if oc_wait <= 0 else "OVER CHARGE  (%d)" % oc_wait
	(_buttons["overcharge"] as Button).disabled = oc_wait > 0
	(_buttons["brace"] as Button).text = "BRACE"
	(_buttons["stim"] as Button).text = "STIM-PACK  x%d" % stims
	(_buttons["stim"] as Button).disabled = stims <= 0 or PlayerHealth.current_health() >= PlayerHealth.max_health
	var st := _star_state()
	(_buttons["star"] as Button).text = "MASTER STAR  %d%%" % int(round(capture_chance() * 100.0)) if st == "ok" else "MASTER STAR"
	(_buttons["star"] as Button).disabled = st != "ok"

func _describe(id: String) -> String:
	match id:
		"strike":
			var adv := _mult(_weapon_element(), _foe_element())
			return "Laser Light Blade slash." + ("  %s beats %s: x%.1f." % [_weapon_element().to_upper(), _foe_element().to_upper(), adv] if adv > 1.0 else "")
		"overcharge":
			return "Spend the whole Over Charge bar on one heavy slash (x%.1f). Recharges for %d turns." % [overcharge_strike_multiplier, overcharge_recharge_turns] if oc_wait <= 0 \
				else "Over Charge is still building. %d more turn%s." % [oc_wait, "" if oc_wait == 1 else "s"]
		"brace":
			return "Take %d%% less this turn. Bracing a charged move stuns the creature." % int(round((1.0 - brace_damage_taken) * 100.0))
		"stim":
			return "Inject a Stim-Pack: +%d HP." % int(StimPacks.stim_heal_amount)
		"star":
			match _star_state():
				"spent":
					return "The Master Star is spent."
				"owned":
					return "%s already travels with you." % _foe_name()
				"healthy":
					return "Too strong to hold. Bring it below the gold mark (%d%% HP)." % int(round(capture_hp_threshold * 100.0))
			return "Throw the Master Star. One catch per car: the rest of the meadow leaves when it holds."
	return ""

func _on_focus(id: String) -> void:
	if _menu.visible:
		_info_label.text = _describe(id)
		_play("move")

func _on_hover(id: String) -> void:
	var b := _buttons[id] as Button
	if _menu.visible and not b.disabled:
		b.grab_focus()
	elif _menu.visible:
		_info_label.text = _describe(id)

func _on_pick(id: String) -> void:
	if not _menu.visible or (_buttons[id] as Button).disabled:
		return
	_play("pick")
	_picked.emit(id)

## For tests: choose an action as if its button was pressed.
func debug_pick(id: String) -> bool:
	if not active or _menu == null or not _menu.visible or (_buttons[id] as Button).disabled:
		return false
	_picked.emit(id)
	return true

func _unhandled_input(event: InputEvent) -> void:
	if not active or _menu == null or not _menu.visible:
		return
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	var step := 0
	match k.keycode:
		KEY_W:
			step = -1
		KEY_S:
			step = 1
		KEY_E:
			var f := get_viewport().gui_get_focus_owner() as Button
			if f != null and _buttons.values().has(f):
				get_viewport().set_input_as_handled()
				_on_pick(str(_buttons.find_key(f)))
			return
	if step == 0:
		return
	get_viewport().set_input_as_handled()
	var cur := get_viewport().gui_get_focus_owner()
	var i := maxi(ACTIONS.find(str(_buttons.find_key(cur))) if cur != null and _buttons.values().has(cur) else 0, 0)
	for n in ACTIONS.size():
		i = posmod(i + step, ACTIONS.size())
		var b := _buttons[ACTIONS[i]] as Button
		if not b.disabled:
			b.grab_focus()
			return

func _refresh_plate(instant: bool = false) -> void:
	if _plate == null or not is_instance_valid(foe):
		return
	var el := _foe_element()
	_name_label.text = _foe_name()
	_el_label.text = el.to_upper()
	_el_label.add_theme_color_override("font_color", _el_color(el).lightened(0.25))
	var bits: PackedStringArray = PackedStringArray()
	if foe_charging:
		bits.append("CHARGING")
	if foe_stunned > 0:
		bits.append("STUNNED")
	if foe_frozen:
		bits.append("FROZEN")
	elif foe_chill > 0:
		bits.append("CHILL %d/%d" % [foe_chill, frozen_hits_to_freeze])
	if foe_poison_turns > 0:
		bits.append("POISON %d" % foe_poison_turns)
	_status_label.text = "  ".join(bits)
	var frac := clampf(foe_hp / maxf(foe_max, 0.001), 0.0, 1.0)
	_hp_text.text = "%s / %s" % [_num(foe_hp), _num(foe_max)]
	_hp_fill.color = Color(1.0, 0.82, 0.3) if frac <= capture_hp_threshold else Color(0.45, 1.0, 0.7)
	if instant:
		_hp_fill.anchor_right = frac
		_hp_lag.anchor_right = frac
		return
	create_tween().tween_property(_hp_fill, "anchor_right", frac, 0.18)
	create_tween().tween_property(_hp_lag, "anchor_right", frac, 0.5).set_delay(0.25)

func _say(text: String, hold: float = -1.0) -> void:
	_msg_label.text = text
	_msg_label.visible_ratio = 0.0
	var dur := float(text.length()) / maxf(battle_text_speed, 1.0)
	var tw := create_tween()
	tw.tween_property(_msg_label, "visible_ratio", 1.0, dur)
	await _wait(dur + (message_seconds if hold < 0.0 else hold))

# ---------------------------------------------------------------- sounds (synthesised, no files)

func _tone(notes: Array, note_len: float, decay: float, noise: float = 0.0, sweep: float = 0.0) -> AudioStreamWAV:
	var rate := 22050
	var total := int(rate * note_len * notes.size())
	var data := PackedByteArray()
	data.resize(total * 2)
	var ph := 0.0
	for i in total:
		var ni := mini(i / int(rate * note_len), notes.size() - 1)
		var u := float(i % int(rate * note_len)) / (rate * note_len)
		var f := float(notes[ni]) * (1.0 + sweep * u)
		ph += TAU * f / rate
		var s := sin(ph) * 0.6 + sin(ph * 2.0) * 0.2 + (randf() * 2.0 - 1.0) * noise
		s *= exp(-u * decay) * minf(u * 60.0, 1.0)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

func _build_sfx() -> void:
	var defs := {
		"move": _tone([880.0], 0.05, 9.0),
		"pick": _tone([660.0, 990.0], 0.06, 6.0),
		"hit": _tone([140.0], 0.16, 9.0, 0.5, -0.5),
		"brace": _tone([420.0, 315.0], 0.09, 5.0, 0.15),
		"heal": _tone([523.0, 659.0, 784.0], 0.09, 4.0),
		"cry": _tone([520.0, 700.0, 430.0], 0.11, 3.0, 0.04, 0.3),
		"charge": _tone([220.0, 262.0, 311.0, 370.0], 0.12, 1.5, 0.05, 0.2),
		"cast": _tone([330.0, 660.0], 0.1, 4.0, 0.2, 0.6),
		"ko": _tone([392.0, 311.0, 233.0], 0.16, 3.0, 0.05, -0.2),
		"throw": _tone([700.0], 0.35, 3.0, 0.0, 1.2),
		"draw": _tone([300.0], 0.5, 1.0, 0.05, 2.0),
		"tick": _tone([1175.0], 0.12, 7.0),
		"caught": _tone([784.0, 988.0, 1175.0, 1568.0], 0.13, 2.5),
		"break": _tone([200.0], 0.3, 6.0, 0.7, -0.6),
	}
	for k in defs:
		var p := AudioStreamPlayer.new()
		p.stream = defs[k]
		p.volume_db = battle_sfx_db
		p.bus = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
		add_child(p)
		_sfx[k] = p

func _play(id: String, pitch: float = 1.0) -> void:
	var p := _sfx.get(id) as AudioStreamPlayer
	if p != null:
		p.pitch_scale = clampf(pitch, 0.3, 3.0)
		p.play()
