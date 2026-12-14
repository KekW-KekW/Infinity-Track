extends Node
## Lava Car capture (dev tool, not part of gameplay). Run scenes/tools/lava_car_capture.tscn (F6, or from the command line):
## it loads lava_car_1, takes a shot from Space Nomad's own camera, then flies a camera through the course and frames one of
## each lava enemy kind, saving PNGs to res://screenshots/lava_car_*.png, then quits. It never edits the car or enemies.

const CAR_SCENE := "res://scenes/lava_car_1.tscn"
const OUT_DIR := "res://screenshots/"

var _car: Node3D
var _cam: Camera3D
var _queue: Array = []
var _t: float = 0.0
var _armed: bool = false

func _ready() -> void:
	_car = (load(CAR_SCENE) as PackedScene).instantiate() as Node3D
	add_child(_car)
	_cam = Camera3D.new()
	_cam.fov = 62.0
	add_child(_cam)
	_queue.append({"name": "lava_car_player_view", "wait": 3.5})
	var views := [
		["lava_car_start_wide", Vector3(0.0, 3.4, 16.5), Vector3(-2.0, 0.0, -6.0)],
		["lava_car_course_high", Vector3(10.5, 7.5, 4.0), Vector3(-2.0, 0.0, -24.0)],
		["lava_car_mid_low", Vector3(-11.0, 1.8, -30.0), Vector3(4.0, 0.5, -42.0)],
		["lava_car_exit_gate", Vector3(-3.0, 3.5, -50.0), Vector3(0.0, 2.0, -70.0)],
	]
	for v in views:
		_queue.append({"name": v[0], "pos": v[1], "look": v[2], "wait": 1.2})
	_queue.append({"name": "enemies", "wait": 0.1})

func _process(delta: float) -> void:
	if _queue.is_empty():
		get_tree().quit()
		return
	var job: Dictionary = _queue[0]
	if not _armed:
		_armed = true
		_t = 0.0
		if job["name"] == "enemies":
			_queue.pop_front()
			_queue_enemy_shots()
			_armed = false
			return
		if job.has("pos"):
			_cam.current = true
			_cam.global_position = job["pos"]
			_cam.look_at(job["look"], Vector3.UP)
		return
	_t += delta
	if _t < float(job["wait"]):
		return
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var path := ProjectSettings.globalize_path(OUT_DIR + str(job["name"]) + ".png")
	img.save_png(path)
	print("LAVA CAPTURE saved ", path)
	_queue.pop_front()
	_armed = false

func _queue_enemy_shots() -> void:
	var seen := {}
	for e in _car.get("enemies"):
		if not is_instance_valid(e):
			continue
		var k := str(e.get("kind"))
		if seen.has(k):
			continue
		seen[k] = true
		var c: Vector3 = e.global_position
		var fwd := Vector3(sin(e.rotation.y), 0.0, cos(e.rotation.y))
		var h := 3.2 if k == "brute" else 1.6
		_queue.append({"name": "lava_car_enemy_%s" % k, "pos": c + fwd * (h * 1.7) + Vector3(1.2, h * 0.8, 0.0), "look": c + Vector3(0.0, h * 0.45, 0.0), "wait": 0.8})
