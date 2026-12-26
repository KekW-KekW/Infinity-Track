extends Node
## Gravity Car capture (dev tool, not part of gameplay). Run scenes/tools/gravity_car_capture.tscn (F6, or from the command
## line): it loads gravity_car_1, photographs the deck from Space Nomad's camera and a few fly-by angles, frames one of each
## enemy kind, triggers a gravity surge through the first Graviton Anchor (checks that the eyes drop), then defeats every
## enemy and checks that EXIT unlocks. Prints "GRAVITY CAPTURE" lines and saves PNGs to res://screenshots/gravity_car_*.png,
## then quits. It never edits the car or the enemies.

const CAR_SCENE := "res://scenes/gravity_car_1.tscn"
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
	_queue.append({"name": "gravity_car_player_view", "wait": 2.5})
	var views := [
		["gravity_car_entrance_wide", Vector3(4.5, 3.2, 16.0), Vector3(-1.0, 3.0, -8.0)],
		["gravity_car_anchor_pads", Vector3(-6.5, 2.4, -1.0), Vector3(5.0, 2.6, -11.0)],
		["gravity_car_planet_side", Vector3(6.0, 3.6, -22.0), Vector3(-13.0, 4.6, -30.0)],
		["gravity_car_lift_gallery", Vector3(2.5, 3.0, -26.0), Vector3(-9.0, 4.0, -35.0)],
		["gravity_car_high_view", Vector3(-10.0, 7.0, -30.0), Vector3(4.0, 1.0, -58.0)],
		["gravity_car_exit_gate", Vector3(-3.5, 2.6, -60.5), Vector3(0.5, 2.6, -70.0)],
	]
	for v in views:
		_queue.append({"name": v[0], "pos": v[1], "look": v[2], "wait": 1.0})
	if OS.has_environment("GRAVITY_CAPTURE_QUICK"): # first views only
		_queue.resize(4)
		return
	_queue.append({"name": "enemies", "wait": 0.1})
	_queue.append({"name": "surge", "wait": 0.1})
	_queue.append({"name": "gravity_car_surge", "pos": Vector3(-5.5, 2.2, -1.5), "look": Vector3(2.0, 1.2, -10.0), "wait": 2.6})
	_queue.append({"name": "clear", "wait": 0.1})
	_queue.append({"name": "gravity_car_exit_open", "pos": Vector3(-3.5, 2.6, -60.5), "look": Vector3(0.5, 2.6, -70.0), "wait": 1.2})

func _process(delta: float) -> void:
	if _queue.is_empty():
		get_tree().quit()
		return
	var job: Dictionary = _queue[0]
	if not _armed:
		_armed = true
		_t = 0.0
		match str(job["name"]):
			"enemies":
				_queue.pop_front()
				_queue_enemy_shots()
				_armed = false
				return
			"surge":
				_queue.pop_front()
				_armed = false
				var anchors := get_tree().get_nodes_in_group("blade_target").filter(func(n): return n.has_method("begin_surge"))
				print("GRAVITY CAPTURE anchors=", anchors.size(), " enemies=", (_car.get("enemies") as Array).size(), " mobs_total=", _car.get("mobs_total"))
				if not anchors.is_empty():
					anchors[0].call("take_hit", 1.0)
				return
			"clear":
				_queue.pop_front()
				_armed = false
				var grounded := 0
				for e in _car.get("enemies"):
					if is_instance_valid(e) and e.position.y < 1.0:
						grounded += 1
				print("GRAVITY CAPTURE surge: player gravity=", _car.get("player").get("gravity"), " grounded enemies=", grounded)
				for e in _car.get("enemies"):
					if is_instance_valid(e) and bool(e.get("alive")):
						e.call("take_hit", 999.0)
				print("GRAVITY CAPTURE exit_locked after clear=", _car.get("exit_locked"))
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
	print("GRAVITY CAPTURE saved ", path)
	_queue.pop_front()
	_armed = false

func _queue_enemy_shots() -> void:
	var seen := {}
	var shots: Array = []
	for e in _car.get("enemies"):
		if not is_instance_valid(e):
			continue
		var k := str(e.get("kind"))
		if seen.has(k):
			continue
		seen[k] = true
		var s := float(e.get("eye_scale"))
		var c: Vector3 = e.global_position + Vector3(0.0, 0.55 * s, 0.0)
		var fwd := Vector3(sin(e.rotation.y), 0.0, cos(e.rotation.y))
		var side := Vector3(fwd.z, 0.0, -fwd.x)
		shots.append({"name": "gravity_car_enemy_%s" % k, "pos": c + (fwd * 2.3 + side * 1.2 + Vector3(0.0, 0.5, 0.0)) * s, "look": c, "wait": 0.35})
	for i in shots.size():
		_queue.insert(i, shots[i])
