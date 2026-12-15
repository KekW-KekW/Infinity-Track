extends Node
## Weapon archetypes capture (dev tool, not part of gameplay). Run scenes/tools/weapon_archetypes_capture.tscn (F6, or from
## the command line): it opens the proving range, photographs both weapon boards, Space Nomad holding a few weapons, melee
## swings with their hitbox footprints, the Low / Medium / Big knockback comparison, the wall and drone-collision checks and
## the thrown / ordnance effects, then scraps enough drones to open the EXIT. It prints "WEAPON CAPTURE" lines with the
## measured numbers and saves PNGs to res://screenshots/weapon_archetypes_*.png, then quits. It never edits game files.
## Set WEAPON_CAPTURE_STAGE to a comma list (boards,hand,melee,knockback,ranged,exit) to run only some stages.

const RANGE_SCENE := "res://scenes/tools/weapon_archetypes_preview.tscn"
const OUT_DIR := "res://screenshots/"
const DataChips := preload("res://scripts/data_chips.gd")
const PlayerOvercharge := preload("res://scripts/player_overcharge.gd")

var _r: Node3D
var _cam: Camera3D
var _mgr: Node
var _player: CharacterBody3D

func _ready() -> void:
	_r = (load(RANGE_SCENE) as PackedScene).instantiate() as Node3D
	if OS.has_environment("WEAPON_CAPTURE_NO_BOARDS"):
		_r.set("build_boards", false)
	add_child(_r)
	_cam = Camera3D.new()
	_cam.fov = 60.0
	add_child(_cam)
	await _wait(1.2)
	_mgr = _r.get("mgr")
	_player = _r.get("player")
	var stages := OS.get_environment("WEAPON_CAPTURE_STAGE")
	if stages == "":
		stages = "boards,hand,melee,knockback,ranged,exit"
	for s in stages.split(","):
		print("WEAPON CAPTURE stage ", s)
		await call("_stage_" + s.strip_edges())
	get_tree().quit()

func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()

func _shot(shot_name: String, pos: Variant = null, look: Variant = null) -> void:
	if pos != null:
		_cam.current = true
		_cam.global_position = pos
		_cam.look_at(look, Vector3.UP)
	else:
		(_player.get_node("CameraPivot/SpringArm3D/Camera3D") as Camera3D).current = true
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var path := ProjectSettings.globalize_path(OUT_DIR + "weapon_archetypes_" + shot_name + ".png")
	get_viewport().get_texture().get_image().save_png(path)
	print("WEAPON CAPTURE saved ", path)

func _pose(pos: Vector3, facing: Vector3) -> void:
	_player.global_position = pos
	_player.velocity = Vector3.ZERO
	var yaw := atan2(facing.x, facing.z)
	(_player.get_node("Visual") as Node3D).rotation.y = yaw
	(_player.get_node("CameraPivot") as Node3D).rotation.y = yaw - PI

func _drones() -> Array:
	return (_r.get("dummies") as Array).filter(func(e): return is_instance_valid(e) and bool(e.get("alive")))

func _set_drones_visible(v: bool) -> void:
	for e in _drones():
		(e as Node3D).visible = v

func _attack(id: String) -> void:
	_r.call("select_weapon", id)
	_r.set("next_slash_time_msec", 0)
	_r.call("attack_now")

func _stage_boards() -> void:
	_set_drones_visible(false)
	_pose(Vector3(0.0, 0.05, 16.5), Vector3(0, 0, -1))
	# The boards are shot clean: every HUD layer is hidden for these frames and put back after.
	var hidden: Array = []
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if (n as CanvasLayer).visible:
			(n as CanvasLayer).visible = false
			hidden.append(n)
	await _shot("01_melee_board", Vector3(-7.2, 3.2, 6.5), Vector3(-13.0, 3.2, 6.5))
	await _shot("02_ranged_board", Vector3(6.6, 3.5, 6.5), Vector3(13.0, 3.5, 6.5))
	await _shot("03_melee_board_close", Vector3(-9.6, 4.3, 4.8), Vector3(-13.0, 4.2, 4.8))
	await _shot("04_melee_board_close_b", Vector3(-9.6, 1.85, 8.2), Vector3(-13.0, 1.8, 8.2))
	await _shot("05_ranged_board_close", Vector3(9.9, 4.7, 8.2), Vector3(13.0, 4.65, 8.2))
	await _shot("06_ranged_board_guns", Vector3(9.9, 1.9, 6.5), Vector3(13.0, 1.85, 6.5))
	for n in hidden:
		if is_instance_valid(n):
			(n as CanvasLayer).visible = true
	_set_drones_visible(true)

## Every weapon's hold stance, front three-quarter view: screenshots/weapon_holds/<nn>_<id>.png
func _stage_holds() -> void:
	_set_drones_visible(false)
	_r.set("show_hitbox_overlay", false)
	_pose(Vector3(0.0, 0.05, 15.0), Vector3(0, 0, -1))
	var hidden: Array = []
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if (n as CanvasLayer).visible:
			(n as CanvasLayer).visible = false
			hidden.append(n)
	var only := OS.get_environment("WEAPON_CAPTURE_HOLDS")
	var ids: Array = _mgr.call("all_ids")
	for i in ids.size():
		var id: String = ids[i]
		if only != "" and not (id in only.split(",")):
			continue
		_r.call("select_weapon", id)
		await _wait(0.5)
		await _shot("hold_%02d_%s" % [i + 1, id], Vector3(2.1 if bool(_mgr.call("is_melee", id)) else -2.1, 1.5, 13.7), Vector3(0.0, 1.1, 15.0)) # weapon-hand side for melee
	for n in hidden:
		if is_instance_valid(n):
			(n as CanvasLayer).visible = true
	_set_drones_visible(true)

## Every weapon on the Rarity Rack (Common to Legendary): screenshots/weapon_archetypes_rarity_<nn>_<id>.png.
## WEAPON_CAPTURE_IDS=katana,bow limits the weapons.
func _stage_rarity() -> void:
	_set_drones_visible(false)
	_r.set("rarity_rack_spin_speed", 0.0)
	_pose(Vector3(-9.0, 0.05, 4.0), Vector3(0, 0, -1))
	var hidden: Array = []
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if (n as CanvasLayer).visible:
			(n as CanvasLayer).visible = false
			hidden.append(n)
	var only := OS.get_environment("WEAPON_CAPTURE_IDS")
	var ids: Array = _mgr.call("all_ids")
	for i in ids.size():
		var id: String = ids[i]
		if only != "" and not (id in only.split(",")):
			continue
		_r.call("select_weapon", id)
		await _wait(0.7)
		for slot in _r.get("_rack"):
			(slot["holder"] as Node3D).rotation.y = 0.0 # broadside to the camera
		_cam.fov = 34.0
		await _shot("rarity_%02d_%s" % [i + 1, id], Vector3(0.0, 1.8, 8.7), Vector3(0.0, 1.55, 16.4))
		if OS.get_environment("WEAPON_CAPTURE_ELEMENTS") != "":
			var keep := int(_mgr.get("active_rarity"))
			_mgr.set("active_rarity", 2) # elements shown at Rare
			_r.call("set_rack_mode", "element")
			await _wait(0.5)
			for slot in _r.get("_rack"):
				(slot["holder"] as Node3D).rotation.y = 0.0
			await _shot("element_%02d_%s" % [i + 1, id], Vector3(0.0, 1.8, 8.7), Vector3(0.0, 1.55, 16.4))
			_mgr.set("active_rarity", keep)
			_r.call("set_rack_mode", "rarity")
		_cam.fov = 75.0
	for n in hidden:
		if is_instance_valid(n):
			(n as CanvasLayer).visible = true
	_set_drones_visible(true)

func _stage_hand() -> void:
	_pose(Vector3(0.0, 0.05, 15.0), Vector3(0, 0, -1))
	for id in ["greatsword", "scythe", "chainsaw", "machine_gun"]:
		_r.call("select_weapon", id)
		await _wait(0.4)
		await _shot("hand_" + id, Vector3(1.5, 1.55, 12.9), Vector3(0.0, 1.15, 15.0))
	_r.call("select_weapon", "katana")
	await _wait(0.3)
	await _shot("07_range_player_view")

func _stage_melee() -> void:
	for id in ["katana", "greatsword", "lance", "sledgehammer", "whip", "scythe"]:
		_r.call("reset_dummies", false)
		_pose(Vector3(0.0, 0.05, 13.5), Vector3(0, 0, -1))
		await _wait(0.5)
		var before := {}
		for e in _drones():
			before[e] = (e as Node3D).global_position
		_attack(id)
		var oc := snappedf(PlayerOvercharge.current_value(), 0.1)
		await _wait(float(_mgr.call("windup_of", id)) + 0.1)
		await _shot("swing_" + id, Vector3(4.6, 5.0, 17.2), Vector3(0.0, 0.6, 10.6))
		await _wait(0.85)
		var moved: Array = []
		for e in before:
			if is_instance_valid(e):
				var d: float = ((e as Node3D).global_position - (before[e] as Vector3)).length()
				if d > 0.05:
					moved.append(snappedf(d, 0.01))
		print("WEAPON CAPTURE melee ", id, " tier=", _mgr.call("tier_of", id), " drones moved (m)=", moved,
			" over charge right after the swing=", oc)
		if id in ["greatsword", "sledgehammer"]:
			await _shot("after_" + id, Vector3(4.6, 5.0, 17.2), Vector3(0.0, 0.6, 9.6))

func _stage_knockback() -> void:
	_r.call("select_weapon", "")
	_r.call("reset_dummies", false)
	_pose(Vector3(0.0, 0.05, 15.5), Vector3(0, 0, -1))
	var ds := _drones()
	# 1. Tier comparison: the same shove direction, three tiers, side by side.
	var row := [ds[0], ds[1], ds[2]]
	var xs := [0.0, -3.0, 3.0]
	for i in 3:
		(row[i] as Node3D).position = Vector3(xs[i], 0.0, 11.0)
		row[i].set("post", Vector3(xs[i], 0.0, 11.0))
	await _wait(0.4)
	_shove(row[1], Vector3(0, 0, -1), "low")
	_shove(row[0], Vector3(0, 0, -1), "medium")
	_shove(row[2], Vector3(0, 0, -1), "big")
	await _wait(1.0)
	for i in 3:
		print("WEAPON CAPTURE tier ", ["medium", "low", "big"][i], " slid ", snappedf(11.0 - (row[i] as Node3D).position.z, 0.01), " m")
	await _shot("08_knockback_tiers", Vector3(0.0, 6.2, 16.6), Vector3(0.0, 0.4, 8.4))
	# 2. Wall: a Big shove straight at the right wall must stop short of it.
	var w := ds[6] as Node3D
	_shove(w, Vector3(1, 0, 0), "big", 2.0)
	# 3. Pack: a Big shove through two other drones must not pass through or stack on them.
	var pack := [ds[3], ds[4], ds[5]]
	_shove(pack[0], Vector3(0, 0, -1), "big", 1.5)
	var min_gap := 99.0
	var t := 0.0
	while t < 1.1:
		await get_tree().process_frame
		t += get_process_delta_time()
		for a in pack:
			for b in pack:
				if a != b:
					min_gap = minf(min_gap, (a as Node3D).global_position.distance_to((b as Node3D).global_position))
	print("WEAPON CAPTURE wall: drone x=", snappedf(w.global_position.x, 0.01), " (wall face at 13.0, body radius 0.42)")
	print("WEAPON CAPTURE pack: closest two drones got = ", snappedf(min_gap, 0.01), " m (bodies touch at 0.84)")
	await _shot("09_knockback_pack_and_wall", Vector3(-1.5, 5.5, 14.5), Vector3(-6.0, 0.5, 6.5))
	await _shot("10_knockback_wall_stop", Vector3(8.0, 3.2, 16.5), Vector3(12.0, 0.9, 12.4))
	var home := [Vector3(0.0, 0.0, 11.2), Vector3(-2.1, 0.0, 10.6), Vector3(2.1, 0.0, 10.6)]
	for i in 3:
		row[i].set("post", home[i])

func _stage_ranged() -> void:
	_r.call("reset_dummies", false)
	_pose(Vector3(0.0, 0.05, 15.5), Vector3(0, 0, -1))
	await _wait(0.5)
	# Light thrown blades in flight.
	for id in ["boomerang", "chakram", "tomahawk"]:
		_attack(id)
		await _wait(float(_mgr.call("windup_of", id)) + 0.1)
	await _wait(0.1)
	await _shot("11_thrown_in_flight", Vector3(3.0, 2.3, 15.2), Vector3(0.0, 1.2, 12.4))
	await _wait(1.8)
	_r.call("reset_dummies", false)
	await _wait(0.4)
	# Shotgun up close, then at range: Medium, then Low.
	var d0 := _drones()[0] as Node3D
	_pose(Vector3(0.0, 0.05, 14.0), Vector3(0, 0, -1))
	var z0 := d0.global_position.z
	_attack("shotgun")
	await _wait(0.16)
	await _shot("12_shotgun_blast", Vector3(3.4, 2.6, 15.6), Vector3(0.0, 1.0, 11.6))
	await _wait(0.8)
	print("WEAPON CAPTURE shotgun close (2.8 m): drone slid ", snappedf(z0 - d0.global_position.z, 0.01), " m")
	_r.call("reset_dummies", false)
	_pose(Vector3(0.0, 0.05, 17.3), Vector3(0, 0, -1))
	await _wait(0.4)
	z0 = d0.global_position.z
	_attack("shotgun")
	await _wait(1.0)
	print("WEAPON CAPTURE shotgun far (6.1 m): drone slid ", snappedf(z0 - d0.global_position.z, 0.01), " m")
	# Harpoon pull.
	_r.call("reset_dummies", false)
	await _wait(0.3)
	z0 = d0.global_position.z
	_attack("harpoon")
	await _wait(0.5)
	await _shot("13_harpoon_pull", Vector3(3.6, 2.8, 16.8), Vector3(0.0, 1.0, 12.6))
	await _wait(0.6)
	print("WEAPON CAPTURE harpoon: drone pulled ", snappedf(d0.global_position.z - z0, 0.01), " m toward the player")
	# Frag grenade into the melee trio: wait for the blast.
	_r.call("reset_dummies", false)
	_pose(Vector3(0.0, 0.05, 17.5), Vector3(0, 0, -1))
	await _wait(0.4)
	_attack("frag_grenade")
	var waited := 0.0
	while waited < 5.0 and not _any_knocked():
		await get_tree().process_frame
		waited += get_process_delta_time()
	await _shot("14_frag_explosion", Vector3(5.0, 3.6, 16.6), Vector3(0.0, 0.8, 10.6))
	await _wait(1.0)
	var flung: Array = []
	for e in _drones():
		var off: float = ((e as Node3D).position - (e.get("post") as Vector3)).length()
		if off > 0.1:
			flung.append(snappedf(off, 0.01))
	print("WEAPON CAPTURE frag: fuse+flight ", snappedf(waited, 0.01), " s, drones flung (m)=", flung)
	await _shot("15_frag_aftermath", Vector3(5.0, 4.6, 16.6), Vector3(0.0, 0.5, 9.0))
	# Area denial: molotov fire patch, smoke cloud and caltrops.
	_r.call("reset_dummies", false)
	_pose(Vector3(-2.0, 0.05, 15.5), Vector3(-0.42, 0, -0.9))
	await _wait(0.3)
	_attack("molotov")
	_pose(Vector3(2.0, 0.05, 15.5), Vector3(0.05, 0, -1))
	await _wait(0.2)
	_attack("smoke_grenade")
	_pose(Vector3(0.0, 0.05, 14.4), Vector3(0, 0, -1))
	await _wait(0.2)
	_attack("caltrops")
	await _wait(2.6)
	await _shot("16_fire_smoke_caltrops", Vector3(0.5, 5.6, 17.4), Vector3(0.0, 0.4, 10.6))

## A bare shove with no damage (the drone is told it was hit, so it does not hover straight back to its post).
func _shove(e: Node3D, dir: Vector3, tier: String, scale: float = 1.0) -> void:
	e.set("_since_hit", 0.0)
	_mgr.call("apply_knockback", e, dir, tier, scale)

func _any_knocked() -> bool:
	for e in _drones():
		if bool(_mgr.call("is_knocked_back", e)):
			return true
	return false

func _stage_exit() -> void:
	var chips := DataChips.balance
	var need := int(_r.get("dummies_to_unlock_exit"))
	for i in need:
		var ds := _drones()
		if ds.is_empty():
			break
		ds[0].call("take_hit", 9999.0)
		await _wait(0.2)
	await _wait(1.5)
	print("WEAPON CAPTURE exit_locked after ", need, " scrapped drones = ", _r.get("exit_locked"),
		", data chips on the floor/collected since = ", DataChips.balance - chips, " (+ drops in the room)")
	await _shot("17_exit_unlocked", Vector3(2.0, 3.0, -60.0), Vector3(0.0, 2.6, -69.0))
