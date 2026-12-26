extends Node
## Dev tool for the Conductor boss car: run scenes/tools/conductor_car_capture.tscn. Loads the car, photographs the shed and
## the sleeping engine, wakes it, forces each attack in turn (claw slam, leg stomp, furnace breath, rail charge), defeats it
## and checks the chip payout and the EXIT. Prints "CONDUCTOR CAPTURE" lines and saves screenshots/conductor_shed_*.png.
## Env: CONDUCTOR_CAPTURE_SCENE = another car scene path (cloud previews use a copy without the player model);
##      CONDUCTOR_CAPTURE_QUICK=1 = shed and sleeping-engine photos only.

const DEFAULT_SCENE := "res://scenes/conductor_car_1.tscn"
const OUT_DIR := "res://screenshots"
const PlayerHealth := preload("res://scripts/player_health.gd")

var car: Node3D
var boss: Node3D
var player: Node3D
var cam: Camera3D
var _shot: int = 0

func _ready() -> void:
	var path := OS.get_environment("CONDUCTOR_CAPTURE_SCENE")
	if path == "":
		path = DEFAULT_SCENE
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	car = (load(path) as PackedScene).instantiate() as Node3D
	add_child(car)
	boss = car.get("boss") as Node3D
	player = car.get("player") as Node3D
	cam = Camera3D.new()
	cam.fov = 62.0
	cam.far = 300.0
	add_child(cam)
	cam.make_current()
	_run.call_deferred()

func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()

func _look(from: Vector3, at: Vector3) -> void:
	cam.make_current()
	cam.global_position = from
	cam.look_at(at, Vector3.UP)

func _snap(label: String) -> void:
	_shot += 1
	if DisplayServer.get_name() == "headless": # logic-only run: no pictures
		return
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var file := "%s/conductor_shed_%02d_%s.png" % [OUT_DIR, _shot, label]
	var err := get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(file))
	print("CONDUCTOR CAPTURE shot %s (%s)" % [file, "ok" if err == OK else "error %d" % err])

func _place_player(p: Vector3) -> void:
	if player != null:
		player.global_position = p
		if player is CharacterBody3D:
			(player as CharacterBody3D).velocity = Vector3.ZERO

func _state() -> String:
	return "state=%s hp=%.1f pos=%s enraged=%s" % [str(boss.get("state")), float(boss.get("hp")), str(boss.global_position.snapped(Vector3.ONE * 0.1)), str(boss.get("is_enraged"))]

func _wait_state(want: int, limit: float) -> void:
	var t := 0.0
	while int(boss.get("state")) != want and t < limit:
		await get_tree().process_frame
		t += get_process_delta_time()

func _force(atk: int) -> void:
	await _wait_state(2, 8.0) # State.PACE
	PlayerHealth.heal(9999.0) # the stand-in player takes every hit on purpose
	boss.call("_begin_attack", atk, false)

func _run() -> void:
	var hits := [0]
	boss.connect("hit_player", func(_s: Node3D, f: float) -> void: hits[0] += 1; print("CONDUCTOR CAPTURE player hit x%.2f" % f))
	await _wait(1.2)
	print("CONDUCTOR CAPTURE start fps=%d %s" % [Engine.get_frames_per_second(), _state()])
	_look(Vector3(1.6, 2.3, 17.0), Vector3(0.0, 2.6, -10.0))
	await _snap("entry")
	_look(Vector3(8.6, 6.2, 9.5), Vector3(-2.0, 1.0, -14.0))
	await _snap("overview")
	_look(Vector3(5.6, 2.0, -4.6), Vector3(0.0, 3.0, -12.0))
	await _snap("sleeping_engine")
	_look(Vector3(-8.5, 3.2, -11.0), Vector3(0.0, 2.4, -15.0))
	await _snap("engine_side")
	_look(Vector3(-3.0, 1.7, 9.0), Vector3(-10.5, 3.0, -3.0))
	await _snap("wall_breach")
	if OS.get_environment("CONDUCTOR_CAPTURE_QUICK") == "1":
		get_tree().quit()
		return
	# Wake it.
	boss.set("pace_time_min", 99.0)
	boss.set("pace_time_max", 99.0)
	_place_player(Vector3(0.0, 0.05, 2.0))
	await _wait(2.2)
	_look(Vector3(1.2, 1.9, 0.5), Vector3(0.0, 3.6, -9.0))
	await _snap("roar")
	await _wait_state(2, 6.0)
	print("CONDUCTOR CAPTURE awake %s" % _state())
	# Claw slam.
	var bp := boss.global_position
	_place_player(bp + Vector3(1.5, 0.05, 9.0))
	await _wait(0.3)
	await _force(0)
	await _wait(float(boss.call("_windup")) * 0.8)
	_look(player.global_position + Vector3(3.5, 2.2, 4.5), bp + Vector3(0.0, 3.4, 4.0))
	await _snap("claw_windup")
	await _wait_state(4, 3.0)
	await _wait(0.2)
	await _snap("claw_slam")
	print("CONDUCTOR CAPTURE after claw %s hits=%d" % [_state(), hits[0]])
	# Leg stomp (player beside a leg).
	await _wait_state(2, 6.0)
	bp = boss.global_position
	_place_player(bp + Vector3(6.4, 0.05, 1.0))
	await _wait(0.2)
	await _force(2)
	await _wait(float(boss.call("_windup")) * 0.85)
	_look(bp + Vector3(11.0, 2.6, 7.0), bp + Vector3(2.0, 2.2, 0.5))
	await _snap("stomp_windup")
	await _wait_state(4, 3.0)
	await _wait(0.35)
	await _snap("stomp_shockwave")
	print("CONDUCTOR CAPTURE after stomp %s hits=%d" % [_state(), hits[0]])
	# Furnace breath.
	await _wait_state(2, 6.0)
	bp = boss.global_position
	var fwd := Vector3(sin(boss.rotation.y), 0.0, cos(boss.rotation.y))
	_place_player(bp + fwd * 11.5 + Vector3(0.0, 0.05, 0.0))
	await _wait(0.2)
	await _force(1)
	await _wait_state(4, 4.0)
	await _wait(1.0)
	_look(bp + fwd * 9.0 + fwd.cross(Vector3.UP) * 8.0 + Vector3(0.0, 2.4, 0.0), bp + fwd * 6.0 + Vector3(0.0, 2.2, 0.0))
	await _snap("furnace_breath")
	print("CONDUCTOR CAPTURE after breath %s hits=%d" % [_state(), hits[0]])
	# Rail charge.
	await _wait_state(2, 8.0)
	bp = boss.global_position
	_place_player(Vector3(5.5, 0.05, 4.0))
	await _wait(0.2)
	await _force(3)
	await _wait(float(boss.call("_windup")) * 0.8)
	_look(Vector3(9.0, 3.0, 9.0), boss.global_position + Vector3(0.0, 2.5, 3.0))
	await _snap("charge_windup")
	await _wait_state(4, 4.0)
	await _wait(0.45)
	_look(Vector3(-2.5, 2.2, 6.0), boss.global_position + Vector3(0.0, 2.5, 2.0))
	await _snap("rail_charge")
	await _wait_state(5, 6.0)
	print("CONDUCTOR CAPTURE after charge %s hits=%d player=%s" % [_state(), hits[0], str(player.global_position.snapped(Vector3.ONE * 0.1))])
	# A blade-style hit below half health (enrage), then the kill.
	await _wait_state(2, 6.0)
	var hc: Vector3 = boss.call("get_hit_center")
	print("CONDUCTOR CAPTURE hit centre %s (player %s) in blade_target=%s" % [str(hc.snapped(Vector3.ONE * 0.1)), str(player.global_position.snapped(Vector3.ONE * 0.1)), str(boss.is_in_group("blade_target"))])
	PlayerHealth.heal(9999.0)
	boss.call("take_hit", float(boss.get("hp")) * 0.6)
	await _wait(0.6)
	bp = boss.global_position
	_look(Vector3(clampf(bp.x - 8.0, -9.0, 9.0), 2.6, clampf(bp.z + 4.0, -26.0, 14.0)), bp + Vector3(0.0, 3.0, 0.0))
	await _snap("enraged_front")
	boss.call("take_hit", 99999.0)
	await _wait(2.8)
	bp = (boss.get_node("Rig") as Node3D).global_position
	_look(Vector3(clampf(bp.x - 7.0, -9.0, 9.0), 3.2, bp.z + 9.5), bp + Vector3(0.0, 2.2, 0.0))
	await _snap("wreck")
	var chips := 0
	for c in car.get_children():
		var sc := c.get_script() as Script
		if sc != null and sc.resource_path.get_file() == "data_chip_pickup.gd":
			chips += 1
	print("CONDUCTOR CAPTURE defeated: exit_locked=%s chips=%d anchor=%s slain_text=%s" % [str(car.get("exit_locked")), chips, str(boss.global_position.snapped(Vector3.ONE * 0.1)), str(car.get_node_or_null("BossSlainText") != null or get_node_or_null("BossSlainText") != null)])
	_look(Vector3(2.5, 2.2, -19.0), Vector3(0.0, 2.8, -30.0))
	await _wait(0.8)
	await _snap("exit_open")
	_place_player(Vector3(0.0, 0.05, -30.4))
	await _wait(0.5)
	print("CONDUCTOR CAPTURE exit: is_exiting=%s player=%s" % [str(car.get("is_exiting")), str(player.global_position.snapped(Vector3.ONE * 0.1))])
	get_tree().quit()
