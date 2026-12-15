extends Node
## Preview tool for the Warp Pipe car (mario_car_1): run scenes/tools/warp_pipe_capture.tscn. It loads the car, parks Space Nomad at
## a few spots along the course and saves screenshots/warp_pipe_<name>.png, then quits.

const Level := preload("res://scripts/warp_pipe_level.gd")
const CAR_SCENE := "res://scenes/mario_car_1.tscn"
## [u, y, name, action]: action "" / "boost" (overdrive on) / "air" (mid-jump under a box) / "slash".
const SHOTS := [
	[4.0, 0.05, "01_start", ""],
	[19.0, 0.05, "02_boxes_and_pipe", ""],
	[27.0, 0.05, "03_crawler_and_warp_pipe", "slash"],
	[48.0, 7.05, "04_sky_deck_chest", ""],
	[80.0, 3.05, "05_ziggurat", ""],
	[113.0, 0.05, "06_overdrive", "boost"],
	[134.0, 1.05, "07_pit_crossing", ""],
	[160.0, 4.05, "08_last_climb", ""],
	[170.0, 0.05, "09_exit_gate", ""],
]
@export var settle_frames: int = 10

func _ready() -> void:
	var car: Node3D = (load(CAR_SCENE) as PackedScene).instantiate()
	add_child(car)
	await get_tree().process_frame
	var player := car.get_node("Player") as CharacterBody3D
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://screenshots"))
	for s in SHOTS:
		player.global_position = Level.pos(float(s[0]), float(s[1]))
		player.velocity = Vector3.ZERO
		car.set("_cam_u", float(s[0]) + 2.5)
		if str(s[3]) == "boost":
			car.call("_start_boost")
		for i in settle_frames:
			await get_tree().process_frame
		if str(s[3]) == "slash":
			car.call("_spawn_slash_arc", 1.0)
			for i in 2:
				await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := "res://screenshots/warp_pipe_%s.png" % str(s[2])
		img.save_png(ProjectSettings.globalize_path(path))
		print("saved ", path, " player=", player.global_position, " floor=", player.is_on_floor())
	get_tree().quit()
