extends Node
## Hub tall-train capture (dev tool, not part of gameplay). Run scenes/tools/hub_train_capture.tscn (F6, or from the command
## line): it loads the hub the way the game does after a run (no intro, Space Nomad standing on the platform), then flies its
## own camera to four fixed spots and saves 1600x900 PNGs to res://screenshots/hub_tall_train_01..04.png. Every step prints a
## "HUB CAPTURE" line (load time, frame rate, triangles, draw calls), then the tool quits. It never edits the hub, the train
## or any saved data.

const HUB_SCENE := "res://scenes/hub.tscn"
const OUT_DIR := "res://screenshots/"

## Size of the saved pictures (the window is resized to this).
@export var shot_size: Vector2i = Vector2i(1600, 900)
## Seconds to let the hub settle (snow, fades, shader compiles) before the first picture.
@export var settle_after_load: float = 4.0
## Seconds the camera rests at each spot before the picture is taken.
@export var settle_per_shot: float = 1.0
## Hide every HUD / menu layer so only the station is in the pictures.
@export var hide_hud: bool = true
## Seconds of frames counted at each spot for the frame-rate figure.
@export var fps_sample_seconds: float = 2.0
## Turn V-Sync off while the tool runs, so the frame rate shows what the GPU can do instead of the screen's refresh rate.
@export var unlock_vsync_for_fps: bool = true
## Field of view of the capture camera; 0 copies Space Nomad's own camera.
@export var camera_fov: float = 0.0
## How far the capture camera sees, in metres; 0 copies Space Nomad's own camera.
@export var camera_far: float = 0.0
## The four pictures: file name, where the camera stands and what it looks at.
@export var shots: Array[Dictionary] = [
	{"name": "hub_tall_train_01", "from": Vector3(2.2, 1.7, 5.5), "to": Vector3(-3.6, 2.5, 0.2)},
	{"name": "hub_tall_train_02", "from": Vector3(2.5, 2.0, -14.0), "to": Vector3(-3.6, 4.0, 20.0)},
	{"name": "hub_tall_train_03", "from": Vector3(14.0, 6.0, 8.0), "to": Vector3(-3.6, 5.0, 0.0)},
	{"name": "hub_tall_train_04", "from": Vector3(3.0, 3.0, 0.0), "to": Vector3(-3.6, 3.0, 300.0)},
]

var _hub: Node
var _cam: Camera3D

func _ready() -> void:
	# The hub reads these two flags in its own _ready: keep the window as it is, and skip the intro and main menu.
	Engine.set_meta("infinity_train_display_mode", "Windowed")
	Engine.set_meta("infinity_train_return_to_hub", true)
	if DisplayServer.get_name() != "headless":
		var win := get_window()
		if win.mode != Window.MODE_WINDOWED:
			win.mode = Window.MODE_WINDOWED
		win.size = shot_size
		if unlock_vsync_for_fps:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_run.call_deferred()

func _wait(secs: float) -> void:
	await get_tree().create_timer(secs, true, false, true).timeout

func _measure_fps(secs: float) -> float:
	var f0 := Engine.get_frames_drawn()
	var t0 := Time.get_ticks_usec()
	await _wait(secs)
	var dt := float(Time.get_ticks_usec() - t0) / 1000000.0
	return float(Engine.get_frames_drawn() - f0) / maxf(dt, 0.001)

func _hide_hud_layers() -> void:
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false

func _run() -> void:
	print("HUB CAPTURE gpu=", RenderingServer.get_video_adapter_name(), " driver=", DisplayServer.get_name(),
			" renderer=", ProjectSettings.get_setting("rendering/renderer/rendering_method"))
	var t0 := Time.get_ticks_msec()
	var packed := load(HUB_SCENE) as PackedScene
	var t1 := Time.get_ticks_msec()
	if packed == null:
		print("HUB CAPTURE FAILED: could not load ", HUB_SCENE)
		get_tree().quit(1)
		return
	_hub = packed.instantiate()
	var t2 := Time.get_ticks_msec()
	add_child(_hub)
	var t3 := Time.get_ticks_msec()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var t4 := Time.get_ticks_msec()
	print("HUB CAPTURE load: read scene ", t1 - t0, " ms, instantiate ", t2 - t1, " ms, hub _ready ", t3 - t2,
			" ms, first two frames ", t4 - t3, " ms, total ", t4 - t0, " ms")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var train := _hub.get_node_or_null("EndlessTrain")
	print("HUB CAPTURE hub_car_height_multiplier=", _hub.get("hub_car_height_multiplier"), " hub_car_spacing=", _hub.get("hub_car_spacing"),
			" open_door_center_offset=", _hub.get("open_door_center_offset"), " infinite_car_span_both_ways=", _hub.get("infinite_car_span_both_ways"),
			" train children=", train.get_child_count() if train != null else -1, " FarTrain present=", _hub.find_child("FarTrain", true, false) != null)

	_cam = Camera3D.new()
	_cam.name = "HubCaptureCamera"
	var pc := _hub.get_node_or_null("Player/CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if pc != null:
		_cam.fov = pc.fov
		_cam.near = pc.near
		_cam.far = pc.far
		_cam.attributes = pc.attributes
		_cam.environment = pc.environment
		print("HUB CAPTURE Space Nomad camera: fov=", pc.fov, " near=", pc.near, " far=", pc.far)
	if camera_fov > 0.0:
		_cam.fov = camera_fov
	if camera_far > 0.0:
		_cam.far = camera_far
	add_child(_cam)

	await _wait(settle_after_load)
	if hide_hud:
		_hide_hud_layers()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var fps_all: Array[float] = []
	for shot in shots:
		var from: Vector3 = shot["from"]
		var to: Vector3 = shot["to"]
		_cam.look_at_from_position(from, to, Vector3.UP)
		_cam.current = true
		await _wait(settle_per_shot)
		if get_viewport().get_camera_3d() != _cam:
			print("HUB CAPTURE WARNING: another camera took over, forcing the capture camera back")
			_cam.make_current()
		var fps := await _measure_fps(fps_sample_seconds)
		fps_all.append(fps)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := ProjectSettings.globalize_path(OUT_DIR + str(shot["name"]) + ".png")
		var err := img.save_png(path)
		print("HUB CAPTURE saved ", path, " ", img.get_width(), "x", img.get_height(), " err=", err, " fps=", snappedf(fps, 0.1),
				" tris=", int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
				" draw_calls=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
				" objects=", int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)))
	var lo := 0.0
	var avg := 0.0
	if not fps_all.is_empty():
		lo = fps_all.min()
		for f in fps_all:
			avg += f
		avg /= float(fps_all.size())
	print("HUB CAPTURE fps: lowest ", snappedf(lo, 0.1), ", average ", snappedf(avg, 0.1), " (v-sync ", "off" if unlock_vsync_for_fps else "on", ")")
	print("HUB CAPTURE done")
	get_tree().quit()
