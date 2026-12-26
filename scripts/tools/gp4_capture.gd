extends Node
## Graphics Pass capture tool (test only, not part of the game). Run as a scene:
##   godot --path <project> res://scripts/tools/gp4_capture.tscn -- asylum|mario <out_prefix> [off]
## Loads the car on its own, waits for it to settle, then saves 1280x720 JPGs of fixed viewpoints. "off" = graphics_pass_enabled false.
var _kind := ""
var _prefix := ""
var _off := false
var _car: Node
var _cam: Camera3D

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() < 2:
		push_error("usage: -- asylum|mario <prefix> [off]")
		get_tree().quit()
		return
	_kind = a[0]
	_prefix = a[1]
	_off = a.has("off")
	get_window().size = Vector2i(1280, 720)
	var path := "res://scenes/asylum_car_1.tscn" if _kind == "asylum" else "res://scenes/mario_car_1.tscn"
	_car = (load(path) as PackedScene).instantiate()
	if _off:
		_car.set("graphics_pass_enabled", false)
	add_child(_car)
	_run()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _run() -> void:
	await _frames(120)
	for l in _car.find_children("*", "CanvasLayer", true, false):
		if String(l.name) != "PixelFilter":
			(l as CanvasLayer).visible = false
	var shots: Array = []
	if _kind == "asylum":
		_cam = Camera3D.new()
		_cam.fov = 70.0
		add_child(_cam)
		# [name, cam position, look-at]
		shots = [
			["01_overview", Vector3(0, 6.5, 23.5), Vector3(0, 2.5, -8)],
			["02_ground", Vector3(5.5, 1.0, 5), Vector3(9.5, 0.1, 0)],
			["03_enemy", Vector3(3.2, 1.9, 0.5), Vector3(3.2, 1.3, -6)],
			["04_shafts", Vector3(-8, 2.0, 17), Vector3(6, 4.5, -6)],
			["05_torches", Vector3(0, 2.6, -5), Vector3(0, 2.2, -18)],
			["06_north_door", Vector3(-3, 2.0, -9), Vector3(0, 3, -24)],
		]
		for s in shots:
			_cam.global_position = s[1]
			_cam.look_at(s[2])
			_cam.make_current()
			await _frames(25)
			_save(s[0])
	else:
		var player := _car.get("player") as Node3D
		# [name, u, y]
		shots = [["01_start", 6.0, 0.5], ["02_pipe", 19.0, 0.5], ["03_lamp", 35.0, 0.5], ["04_boxes", 110.0, 0.5], ["05_overdrive", 141.0, 0.5], ["06_gate", 171.0, 0.5]]
		var Level = load("res://scripts/warp_pipe_level.gd")
		for s in shots:
			player.global_position = Level.pos(float(s[1]), float(s[2]))
			player.velocity = Vector3.ZERO
			await _frames(40)
			_save(s[0])
	print("GP_CAPTURE_DONE ", _kind, " ", _prefix)
	get_tree().quit()

func _save(n: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var out := ProjectSettings.globalize_path("res://screenshots/%s_%s.jpg" % [_prefix, n])
	img.save_jpg(out, 0.9)
	print("SAVED ", out)
