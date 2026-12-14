extends Node
## Black Knight Hall capture (dev tool, not part of gameplay). Run scenes/tools/knight_car_capture.tscn (F6, or from the command
## line): it loads knight_car_1, photographs the hall, the seated knight and the praying peasants, then walks the fight through
## (wake on approach, a blow on the boss bar, an attack wind-up, defeat, EXIT) and saves PNGs to
## res://screenshots/knight_hall_*.png. Every check prints a "KNIGHT CAPTURE" line, then the tool quits. It never edits the car,
## the boss or any saved data, and it keeps Space Nomad away from the chips so nothing is collected.

const CAR_SCENE := "res://scenes/knight_car_1.tscn"
const OUT_DIR := "res://screenshots/"

var _car: Node3D
var _cam: Camera3D
var _player: Node3D
var _attacks: PackedStringArray = PackedStringArray()

func _ready() -> void:
	_car = (load(CAR_SCENE) as PackedScene).instantiate() as Node3D
	add_child(_car)
	_cam = Camera3D.new()
	_cam.fov = 62.0
	_cam.far = 200.0
	add_child(_cam)
	_run.call_deferred()

func _wait(secs: float) -> void:
	await get_tree().create_timer(secs, true, false, true).timeout

## Saves what the screen shows now (HUD included).
func _save(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var path := ProjectSettings.globalize_path(OUT_DIR + n + ".png")
	img.save_png(path)
	print("KNIGHT CAPTURE saved ", path)

## A shot from the tool's own flying camera.
func _fly(n: String, from: Vector3, to: Vector3, fov: float = 62.0, settle: float = 0.5) -> void:
	_cam.fov = fov
	_cam.current = true
	_cam.look_at_from_position(from, to, Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.FORWARD)
	await _wait(settle)
	await _save(n)

## A shot through Space Nomad's own camera, as the game shows it.
func _player_view(n: String, settle: float = 0.5) -> void:
	_cam.current = false
	var pc := _player.get("player_camera") as Camera3D if _player != null else null
	if pc != null:
		pc.make_current()
	await _wait(settle)
	await _save(n)

func _run() -> void:
	await _wait(2.2)
	_player = _car.get_node_or_null("Player") as Node3D
	var hall = _car.get("hall")
	var boss: Node3D = _car.get("boss")
	var peasants: Array = _car.get("peasants")
	if hall == null or boss == null or _player == null:
		print("KNIGHT CAPTURE FAILED: hall=", hall != null, " boss=", boss != null, " player=", _player != null)
		get_tree().quit(1)
		return
	var s: float = _car.get("knight_arena_scale")
	var names = get_node("/root/Elements").get("car_names") if has_node("/root/Elements") else {}
	print("KNIGHT CAPTURE ready: banner=\"", names.get("knight_car_1", "?"), "\" boss hp=", boss.get("hp"), "/", boss.get("max_hp"), " peasants=", peasants.size(), " exit_locked=", _car.get("exit_locked"), " player=", _player.global_position)
	boss.connect("attack_started", func(n: String) -> void: _attacks.append(n))
	await _player_view("knight_hall_01_player_entry", 0.6)
	var th: Vector3 = hall.throne_xf.origin
	await _fly("knight_hall_02_nave", Vector3(0.0, 2.2, 16.2) * s, Vector3(0.0, 4.5, -16.0) * s, 70.0)
	await _fly("knight_hall_03_throne", Vector3(-2.4, 1.9, -6.2) * s, th + Vector3(0.6, 2.6, 0.0) * s)
	await _fly("knight_hall_04_knight", th + Vector3(-2.6, 2.6, 5.6) * s, th + Vector3(0.0, 2.0, 0.0) * s, 45.0)
	await _fly("knight_hall_05_knight_side", th + Vector3(4.2, 2.4, 3.0) * s, th + Vector3(0.0, 2.1, 0.2) * s, 45.0)
	await _fly("knight_hall_06_west_aisle", Vector3(-9.6, 2.0, 15.0) * s, Vector3(-10.5, 3.2, -8.0) * s, 70.0)
	await _fly("knight_hall_07_altar_exit", Vector3(-9.0, 2.0, -14.2) * s, Vector3(-7.4, 1.1, -21.5) * s)
	await _fly("knight_hall_08_organ", Vector3(9.4, 2.2, -13.6) * s, Vector3(7.8, 3.4, -21.5) * s, 66.0)
	await _fly("knight_hall_09_vault", Vector3(0.0, 1.8, 6.0) * s, Vector3(0.0, 22.0, -2.0) * s, 80.0)
	for i in peasants.size():
		var p := peasants[i] as Node3D
		var fwd := Vector3(sin(p.rotation.y), 0.0, cos(p.rotation.y))
		var side := Vector3(fwd.z, 0.0, -fwd.x)
		await _fly("knight_hall_10_peasant_%d" % (i + 1), p.global_position + side * 2.1 - fwd * 0.5 + Vector3(0.0, 1.15, 0.0), p.global_position + Vector3(0.0, 0.75, 0.0), 40.0)
	# The fight: walk up to the dais, and he rises.
	_player.global_position = Vector3(0.5, 0.05, -6.5) * s
	await _player_view("knight_hall_11_wake_player_view", 1.4)
	await _fly("knight_hall_12_rising", th + Vector3(-3.4, 2.8, 7.0) * s, th + Vector3(0.0, 2.2, 0.0) * s, 50.0, 1.6)
	var waited := 0.0
	while is_instance_valid(boss) and bool(boss.get("dormant")) and waited < 25.0:
		await _wait(0.25)
		waited += 0.25
	print("KNIGHT CAPTURE fighting after ", waited + 3.0, " s: state=", boss.get("state"), " bar visible=", (_car.get("boss_bar_box") as Control).visible)
	var hp0: float = boss.get("hp")
	boss.call("take_hit", hp0 * 0.4)
	await _player_view("knight_hall_13_boss_bar_player_view", 0.6)
	print("KNIGHT CAPTURE after a blow: hp=", boss.get("hp"), "/", boss.get("max_hp"))
	# Wait for his next attack and catch the wind-up marker.
	var seen := _attacks.size()
	waited = 0.0
	while _attacks.size() == seen and waited < 12.0:
		await _wait(0.1)
		waited += 0.1
	var bp: Vector3 = boss.global_position
	await _fly("knight_hall_14_windup", bp + Vector3(-5.0, 3.6, 6.0) * s, bp + Vector3(0.6, 1.4, 1.0) * s, 60.0, 0.45)
	if not peasants.is_empty():
		var pc := peasants[0] as Node3D
		await _fly("knight_hall_15_peasant_cowering", pc.global_position + Vector3(1.6, 1.1, 1.7), pc.global_position + Vector3(0.0, 0.6, 0.0), 40.0, 0.3)
	# Step well back before the kill so the chips stay on the floor, then end it.
	_player.global_position = hall.player_start
	await _wait(0.2)
	bp = boss.global_position
	boss.call("take_hit", 99999.0)
	await _wait(0.1)
	var chips := 0
	for c in _car.get_children():
		var sc := c.get_script() as Script
		if sc != null and sc.resource_path.ends_with("data_chip_pickup.gd"):
			chips += 1
	print("KNIGHT CAPTURE defeated: exit_locked=", _car.get("exit_locked"), " chips dropped=", chips, " attacks seen=", _attacks)
	await _fly("knight_hall_16_defeat", bp + Vector3(-4.5, 2.6, 6.5) * s, bp + Vector3(0.0, 1.0, 0.0) * s, 60.0, 2.3)
	await _wait(4.0)
	var ec: Vector3 = hall.exit_center
	await _fly("knight_hall_17_exit_open", ec + Vector3(0.5, 1.8, 4.4) * s, ec + Vector3(0.0, 2.0, 0.0) * s, 70.0)
	print("KNIGHT CAPTURE done")
	get_tree().quit()
