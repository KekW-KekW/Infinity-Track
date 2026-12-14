extends CanvasLayer
## Live hook for the hotel doorway cutscene (animations/concept/car_door_hotel_light_concept). RunManager plays it each
## time a car is entered through normal play (never after a TP cheat). The car is paused underneath; any key or click skips.

const SCENE := "res://animations/concept/car_door_hotel_light_concept/car_door_hotel_light_concept.tscn"
const START_AT := 0.5 # the approved cut starts half a second in
const END_AT := 5.6
const SKIP_GUARD := 0.35 # ignore presses carried over from walking into the exit
const FADE_OUT := 0.35
const Tips := preload("res://scripts/cutscene_tips.gd")

## Set by RunManager before adding: the car just left is the tutorial car.
var from_tutorial := false

var _scene: Node3D
var _root: Control
var _age := 0.0
var _ending := false
var _was_paused := false


func _ready() -> void:
	layer = 120 # above the car HUDs, below the pause menu
	process_mode = Node.PROCESS_MODE_ALWAYS
	var packed := load(SCENE) as PackedScene
	if packed == null:
		queue_free()
		return
	_was_paused = get_tree().paused
	get_tree().paused = true

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var back := ColorRect.new()
	back.color = Color.BLACK
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(back)
	var box := SubViewportContainer.new()
	box.stretch = true
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(box)
	var view := SubViewport.new()
	view.own_world_3d = true # keeps its lights and sky out of the car, and the car's out of it
	view.msaa_3d = get_tree().root.msaa_3d
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	box.add_child(view)
	_scene = packed.instantiate() as Node3D
	_scene.set("stage_in_animations_only", false)
	_scene.set("start_time", START_AT)
	view.add_child(_scene)
	var tips := Tips.new()
	tips.from_tutorial = from_tutorial
	_root.add_child(tips) # child of the overlay, so it only exists during the cutscene and fades with it


func _input(event: InputEvent) -> void:
	# Added after the other autoloads, so it sees input first: nothing reaches the paused game or the pause menu.
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventJoypadButton and event.pressed)
	if pressed or event is InputEventKey:
		get_viewport().set_input_as_handled()
	if pressed and _age >= SKIP_GUARD:
		_finish()


func _process(delta: float) -> void:
	_age += delta
	if _age >= END_AT - START_AT:
		_finish()


func _finish() -> void:
	if _ending or _scene == null:
		return
	_ending = true
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_root, "modulate:a", 0.0, FADE_OUT)
	var music := _scene.get("_music") as AudioStreamPlayer
	if music != null:
		_scene.set_process(false) # stop the scene driving the volume while it fades
		tw.tween_property(music, "volume_db", -50.0, FADE_OUT)
	tw.chain().tween_callback(func() -> void:
		get_tree().paused = _was_paused
		queue_free()
	)
