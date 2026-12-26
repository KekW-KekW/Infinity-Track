extends Node
## Test-only capture: godot --path . res://scripts/tools/cap.tscn -- jungle|ocean <prefix> [off]
var _car: Node
var _prefix := ""
var _cam: Camera3D
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var kind: String = a[0]
	_prefix = a[1]
	get_window().size = Vector2i(1280, 720)
	_car = (load("res://scenes/%s_car_1.tscn" % kind) as PackedScene).instantiate()
	if a.has("off"):
		_car.set("graphics_pass_enabled", false)
	add_child(_car)
	_run(kind)
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
func _find(prefix: String) -> Node3D:
	for n in _car.find_children(prefix + "*", "Node3D", true, false):
		return n as Node3D
	return null
func _run(kind: String) -> void:
	await _frames(100)
	_save("01")
	for l in _car.find_children("*", "CanvasLayer", true, false):
		if String(l.name) != "PixelFilter":
			(l as CanvasLayer).visible = false
	var pl := _car.get("player") as Node3D
	var p := pl.global_position
	print("PLAYER ", p)
	_cam = Camera3D.new()
	_cam.fov = 70.0
	add_child(_cam)
	var shots := [
		["02", p + Vector3(5, 1.6, 6), p + Vector3(-2, 1.0, -8)],
		["03", p + Vector3(-6, 1.2, 2), p + Vector3(4, 1.5, -10)],
		["04", p + Vector3(0, 0.8, -4), p + Vector3(3, 0.6, -14)],
		["06", p + Vector3(0, 6, 12), p + Vector3(0, 1.5, -10)],
	]
	var names: Array = ["enemy_venus_flytrap", "enemy_evil_flower", "enemy_tick_monster", "forest_monster"] if kind == "jungle" else ["enemy_ocean_shark", "enemy_electric_eel"]
	var target: Node3D = null
	for nm in names:
		target = _find(nm)
		if target != null:
			break
	if target != null:
		print("ENEMY ", target.name, " ", target.global_position)
		var tp := target.global_position
		var dir := (p - tp).normalized()
		dir.y = 0.0
		if dir.length() < 0.1:
			dir = Vector3(0, 0, 1)
		shots.insert(3, ["05", tp + dir * 3.0 + Vector3(0, 1.3, 0), tp + Vector3(0, 1.0, 0)])
	else:
		print("NO ENEMY FOUND")
	for s in shots:
		_cam.global_position = s[1]
		_cam.look_at(s[2])
		_cam.make_current()
		await _frames(30)
		if s[0] == "05" and target != null:
			for i in 40:
				var tp2 := target.global_position
				var d2 := Vector3(_cam.global_position.x - tp2.x, 0, _cam.global_position.z - tp2.z).normalized()
				_cam.global_position = tp2 + d2 * 3.0 + Vector3(0, 1.0, 0)
				_cam.look_at(tp2 + Vector3(0, 0.3, 0))
				await get_tree().process_frame
		_save(s[0])
	print("GP_DONE fps=", Engine.get_frames_per_second())
	get_tree().quit()
func _save(n: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_jpg(ProjectSettings.globalize_path("res://screenshots/%s_%s.jpg" % [_prefix, n]), 0.9)
	print("SAVED ", n)
