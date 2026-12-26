extends Node
## Dev tool: EXIT LOCKED / EXIT UNLOCKED banners and the boss totem pickup flash, in backrooms_car_1 (car_base).
## Saves res://screenshots/exit_banner_*.png and totem_flash_*.png. Does not edit any game data.
const CAR_SCENE := "res://scenes/backrooms_car_1.tscn"
var _car: Node3D

func _wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout

func _save(n: String) -> void:
	await RenderingServer.frame_post_draw
	var p := ProjectSettings.globalize_path("res://screenshots/" + n + ".png")
	get_viewport().get_texture().get_image().save_png(p)
	print("EXIT CAPTURE saved ", p)

func _ready() -> void:
	_car = (load(CAR_SCENE) as PackedScene).instantiate() as Node3D
	get_tree().root.add_child.call_deferred(_car)
	await get_tree().process_frame
	get_tree().current_scene = _car
	_run.call_deferred()

func _run() -> void:
	await _wait(2.5)
	var player := _car.get_node("Player") as Node3D
	var ref: Node3D = _car.get("exit_blocker") if is_instance_valid(_car.get("exit_blocker")) else _car.get("exit_trigger")
	print("EXIT CAPTURE locked=", _car.get("exit_locked"), " ref=", ref)
	player.global_position = ref.to_global(Vector3(0, 0, 3.5))
	await _wait(0.3)
	player.global_position = ref.to_global(Vector3(0, 0.1, 0.6))
	await _wait(0.4)
	await _save("exit_banner_locked")
	_car.set("mobs_defeated", _car.get("mobs_total"))
	_car.call("_unlock_exit")
	await _wait(0.15)
	await _save("exit_banner_unlocked")
	await _wait(2.0)
	var rel: Node = get_node("/root/Relics").get("manager")
	if rel != null:
		rel.set("relics_poc_enabled", true)
		print("EXIT CAPTURE relic add=", rel.call("add_relic", "capacitor_core"))
		await _wait(0.35)
		await _save("totem_flash_shield_bar")
	# AREA COMPLETE check
	_car.call("_complete_car")
	await _wait(0.3)
	print("EXIT CAPTURE complete_label visible=", (_car.get("complete_label") as Control).visible)
	get_tree().quit()
