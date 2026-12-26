extends Node3D

const PROJECT_FONT := "res://fonts/frosty_ui.tres"
const HealthHUDScript := preload("res://scripts/health_hud.gd")

@export var hub_scene_path: String = "res://scenes/hub.tscn"
## Car entered when the unlocked EXIT is walked into. A bare name ("jungle_car_1") or a full res:// path both work.
## Leave empty to return to the hub station instead.
@export var next_level_scene: String = ""
@export var exit_transition_delay: float = 0.65

@export_group("Techno Surfaces")
## Wall texture repeats per metre (world-space; 0.25 = one tile every 4 m).
@export_range(0.02, 2.0, 0.01) var techno_wall_tile_scale: float = 0.25
## Floor texture repeats per metre (0.2 = one tile every 5 m).
@export_range(0.02, 2.0, 0.01) var techno_floor_tile_scale: float = 0.2
## Ceiling texture repeats per metre.
@export_range(0.02, 2.0, 0.01) var techno_ceiling_tile_scale: float = 0.15
## Glow of the texture's cyan/magenta neon lines (emission energy; keep low, bloom is on).
@export_range(0.0, 6.0, 0.05) var techno_neon_emission: float = 1.0

var is_exiting: bool = false
## Locked until the tutorial (TutorialManager) clears all stages. Set via set_exit_locked().
var exit_locked: bool = false
## "SKIP TUTORIAL" door that appears behind the player on entering this car (built in _build_skip_door).
const SKIP_DOOR_Z := 19.7 # in front of the rear wall, far enough back that the camera starts inside the car
const SKIP_HINT := "WALK INTO THE DOOR BEHIND YOU TO SKIP TUTORIAL CAR"
const ROOM_BANNER := "ENTERING: TRIAL CAR — TUTORIAL"
const START_PITCH_DEG := -13.0
var skip_trigger: Area3D
var skip_door_ready: bool = false

@onready var spawn_point: Marker3D = $SpawnPoint
@onready var player: CharacterBody3D = $Player
@onready var exit_trigger: Area3D = $ExitTrigger
@onready var hint_label: Label = $UI/HintLabel
@onready var complete_label: Label = $UI/CompleteLabel
@onready var entry_flash: ColorRect = $UI/EntryFlash

func _ready() -> void:
	# Children are already ready here: TutorialManager has built the car with the tile sizes above.
	_register_banner()
	for l: Label in [hint_label, complete_label]:
		if l != null and ResourceLoader.exists(PROJECT_FONT):
			l.add_theme_font_override("font", load(PROJECT_FONT) as Font)
	if spawn_point != null and player != null:
		player.global_transform = spawn_point.global_transform
		var pivot := player.get_node_or_null("CameraPivot") as Node3D
		if pivot != null: # look down the car, not at the ceiling
			pivot.rotation.x = deg_to_rad(START_PITCH_DEG)
	if player != null and player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")

	var health_hud: CanvasLayer = HealthHUDScript.new()
	health_hud.name = "HealthHUD"
	add_child(health_hud)

	if exit_trigger != null:
		exit_trigger.body_entered.connect(_on_exit_body_entered)
	_build_skip_door()

	if entry_flash != null:
		entry_flash.color = Color(1.0, 0.93, 0.78, 1.0)
		var tw := create_tween()
		tw.tween_property(entry_flash, "color:a", 0.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## The room-entry banner is shown by the Elements autoload for every car; this only gives the car its name there.
func _register_banner() -> void:
	var el := get_node_or_null("/root/Elements")
	if el == null:
		return
	var names: Variant = el.get("car_names")
	if names is Dictionary:
		(names as Dictionary)["level_plane_1"] = ROOM_BANNER

func _car_scale() -> float:
	var tm := get_node_or_null("TutorialManager")
	return float(tm.call("_car_scale")) if tm != null and tm.has_method("_car_scale") else 1.0

## Clones the EXIT portal look, turns it around and puts it behind the spawn point. Works even while EXIT is locked
## and leads to the same next car (RunManager's first random car) as the real exit.
func _build_skip_door() -> void:
	var src := get_node_or_null("ExitPortal") as Node3D
	if src == null or player == null:
		return
	var door := src.duplicate() as Node3D
	door.name = "SkipTutorialDoor"
	add_child(door)
	var k := _car_scale()
	door.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * k), Vector3(0.0, 0.0, SKIP_DOOR_Z * k))
	var title := door.get_node_or_null("SignBoard/ExitTitleLabel") as Label3D
	if title != null:
		title.text = "SKIP"
	var sub := door.get_node_or_null("SignBoard/ExitSubLabel") as Label3D
	if sub != null:
		sub.text = "SKIP TUTORIAL"
	skip_trigger = Area3D.new()
	skip_trigger.name = "SkipTrigger"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.4, 4.0, 1.4) * k
	cs.shape = box
	skip_trigger.add_child(cs)
	add_child(skip_trigger)
	skip_trigger.position = Vector3(0.0, 1.9, SKIP_DOOR_Z) * k
	# The shutter rolls up a moment after the player arrives.
	var tw := create_tween()
	tw.tween_interval(0.8)
	_roll_shutter(door, 0.02, 0.6, tw)
	tw.tween_callback(func(): skip_door_ready = true)
	_show_skip_hint()

## Rolls a door's shutter up (0.02) or down (1.0). Appends to `tw` when given.
func _roll_shutter(door: Node, to: float, seconds: float, tw: Tween = null) -> void:
	var shutter := door.get_node_or_null("Shutter") as Node3D if door != null else null
	if shutter == null:
		return
	if tw == null:
		tw = create_tween()
	tw.tween_property(shutter, "scale:y", to, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)

## Small line at the bottom of the screen for the first seconds.
func _show_skip_hint() -> void:
	var ui := get_node_or_null("UI")
	if ui == null or hint_label == null:
		return
	var l := hint_label.duplicate() as Label
	l.name = "SkipHint"
	l.text = SKIP_HINT
	l.offset_left = -460.0
	l.offset_right = 460.0
	l.offset_top = -166.0 # under the stage prompt, clear of the HP and Over Charge bars
	l.offset_bottom = -130.0
	l.modulate.a = 0.0
	l.visible = true
	ui.add_child(l)
	var tw := create_tween()
	tw.tween_interval(1.0)
	tw.tween_property(l, "modulate:a", 1.0, 0.4)
	tw.tween_interval(8.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.8)
	tw.tween_callback(l.queue_free)

func _on_skip_door_entered() -> void:
	if is_exiting:
		return
	is_exiting = true
	if hint_label != null:
		hint_label.visible = false
	if player != null and player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	var fade_dur := maxf(exit_transition_delay, 0.15)
	if entry_flash != null:
		entry_flash.color = Color(0.84, 0.96, 1.0, 0.0)
		var tw := create_tween()
		tw.tween_property(entry_flash, "color:a", 1.0, fade_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_callback(_go_next)
	else:
		_go_next()

func set_exit_locked(locked: bool) -> void:
	if exit_locked and not locked:
		_roll_shutter(get_node_or_null("ExitPortal"), 0.02, 0.9)
	exit_locked = locked
	if locked and hint_label != null:
		hint_label.visible = false

func _process(_delta: float) -> void:
	if not is_exiting and player != null and exit_trigger != null and hint_label != null:
		var dist := player.global_position.distance_to(exit_trigger.global_position)
		hint_label.visible = dist < 7.5 and not exit_locked
	if skip_door_ready and not is_exiting and player != null and skip_trigger != null and skip_trigger.overlaps_body(player):
		_on_skip_door_entered()
		return
	if not is_exiting and not exit_locked and player != null and exit_trigger != null and exit_trigger.overlaps_body(player):
		_on_exit_body_entered(player)

func _on_exit_body_entered(body: Node3D) -> void:
	if is_exiting or exit_locked or body != player:
		return
	is_exiting = true
	if hint_label != null:
		hint_label.visible = false
	if complete_label != null:
		complete_label.visible = false  # AREA COMPLETE text removed
	if player != null and player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)

	# Going to the next car, not the hub: the hub-return flag is only set when falling back to the hub.
	var next_path := _resolve_next_level_path()
	if next_path == "":
		Engine.set_meta("infinity_train_return_to_hub", true)

	var fade_dur := maxf(exit_transition_delay, 0.15)
	if entry_flash != null:
		entry_flash.color = Color(0.84, 0.96, 1.0, 0.0)
		var tw := create_tween()
		tw.tween_property(entry_flash, "color:a", 1.0, fade_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_callback(_go_next)
	else:
		_go_next()

func _resolve_next_level_path() -> String:
	var n := next_level_scene.strip_edges()
	if n == "":
		return ""
	if not n.begins_with("res://"):
		n = "res://scenes/%s%s" % [n, "" if n.ends_with(".tscn") else ".tscn"]
	return n if ResourceLoader.exists(n) else ""

## Run state (blade/inventory + selected character in Engine meta, PlayerHealth statics, notes meta, wobble overlay meta)
## lives outside the scene, so a plain scene change carries it into the next car.
func _go_next() -> void:
	var p := _resolve_next_level_path()
	if p != "":
		SkyrimLoadingViewer.change_scene(p) # 3D loading viewer while the next car loads
	else:
		_return_to_hub_station()

func _return_to_hub_station() -> void:
	if hub_scene_path != "" and ResourceLoader.exists(hub_scene_path):
		get_tree().change_scene_to_file(hub_scene_path)
