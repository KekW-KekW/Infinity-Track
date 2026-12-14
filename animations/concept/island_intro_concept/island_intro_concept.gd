extends Node3D
## CONCEPT ONLY (not wired into the game). Island intro: archipelago overview, lagoon and bridges, Techno Crab,
## cyber-pirate galleon, then Space Nomad facing the Cyborg Pirate Captain on deck.
## It films an instance of the real island car (its scripts are not changed; its own cutscene is switched off here).
## Preview: open island_intro_concept.tscn and press F6 (Run Current Scene). Press R to replay the camera.

@export var stage_in_animations_only: bool = true
@export var skip_enabled: bool = true
@export_range(8.0, 60.0, 0.5) var island_intro_pan_duration: float = 18.0

const CAR := "res://scenes/island_car_1.tscn"
const BossScript := preload("res://scripts/pirate_boss.gd")
## Shot end points as fractions of island_intro_pan_duration.
const CUTS := [0.24, 0.42, 0.58, 0.79, 1.0]

var car: Node3D
var _cam: Camera3D
var _flash: ColorRect
var _skip_prompt: Label
var _crab: Node3D
var _captain: Node3D
var _nomad: CharacterBody3D
var _ship_pos := Vector3.ZERO
var _t := 0.0
var _shot := -1


func _ready() -> void:
	set_process(false)
	if stage_in_animations_only and get_tree().current_scene != self:
		return
	var elements := get_node_or_null("/root/Elements")
	if elements != null and elements.get("_layer") != null:
		(elements.get("_layer") as CanvasLayer).visible = false # no room banner over the preview
	car = (load(CAR) as PackedScene).instantiate() as Node3D
	car.set("intro_cutscene_enabled", false)
	car.set("crab_bubble_interval", 0.0) # nobody shoots during a cinematic
	add_child(car)
	_ship_pos = car.get("_ship_pos")
	_stage_cast()
	for layer in car.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	_cam = Camera3D.new()
	_cam.far = 4000.0
	add_child(_cam)
	_cam.current = true
	var ui := CanvasLayer.new()
	ui.layer = 20
	add_child(ui)
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	ui.add_child(_flash)
	_skip_prompt = _make_skip_prompt(ui)
	_apply(0.0)
	set_process(true)


func _stage_cast() -> void:
	var scale_s: float = car.get("pirate_ship_3d_scale")
	var deck_y := 1.5 * scale_s + 0.05
	_nomad = car.get_node_or_null("Player") as CharacterBody3D
	if _nomad != null:
		_nomad.call("set_controls_enabled", false, false)
		_nomad.global_position = _ship_pos + Vector3(1.6, deck_y, -0.6 * scale_s)
		(_nomad.get_node("Visual") as Node3D).rotation.y = PI # facing the captain
	_captain = BossScript.new()
	_captain.name = "ConceptPirateCaptain"
	_captain.set("player", null)
	_captain.set("model_scale", car.get("pirate_boss_3d_scale"))
	_captain.set("deck_start", _ship_pos + Vector3(0.0, deck_y, -2.6 * scale_s))
	add_child(_captain)
	_captain.process_mode = Node.PROCESS_MODE_DISABLED # pose only, no attacks
	# Hero crab: the first-island Tide Crab closest to the ship.
	var best := INF
	for n in car.find_children("enemy_tide_crab*", "Node3D", true, false):
		var d := (n as Node3D).global_position.distance_to(_ship_pos)
		if d < best:
			best = d
			_crab = n


func _unhandled_input(event: InputEvent) -> void:
	var key: bool = event is InputEventKey and event.pressed and not event.echo
	if key and event.keycode == KEY_R:
		_t = 0.0
		_shot = -1
		_skip_prompt.visible = skip_enabled
	elif skip_enabled and _t < island_intro_pan_duration and (key or (event is InputEventMouseButton and event.pressed)):
		_t = island_intro_pan_duration
		_skip_prompt.visible = false


func _process(delta: float) -> void:
	_t += delta
	_apply(_t)
	if _t >= island_intro_pan_duration:
		_skip_prompt.visible = false
	# no enemy health bars in the cinematic (they are added by the EnemyHealthBars autoload)
	for bar in car.find_children("EnemyHealthBar", "Node3D", true, false):
		(bar as Node3D).visible = false
	_flash.color.a = move_toward(_flash.color.a, 0.0, delta * 3.0)


func _apply(t: float) -> void:
	var u := clampf(t / island_intro_pan_duration, 0.0, 1.0)
	var shot := 0
	while shot < CUTS.size() - 1 and u >= CUTS[shot]:
		shot += 1
	var from_u: float = 0.0 if shot == 0 else CUTS[shot - 1]
	var k := smoothstep(0.0, 1.0, (u - from_u) / (float(CUTS[shot]) - from_u))
	if shot != _shot:
		_shot = shot
		_flash.color.a = 0.75

	var islands: Array = car.get("islands")
	var channels: Array = car.get("channels")
	var far_z: float = (islands[islands.size() - 1]["center"] as Vector3).z
	var ch_z: float = channels[0]["z"]
	var bx: float = car.call("_bridge_x", 0)
	var deck := _captain.position
	match shot:
		0: # the whole archipelago from the air
			_look(Vector3(150, 92, 85).lerp(Vector3(165, 108, 0), k), Vector3(0, 0, far_z * 0.36).lerp(Vector3(0, 0, far_z * 0.52), k), 60.0)
		1: # low over the turquoise lagoon along the second bridge
			var z2: float = channels[channels.size() - 1]["z"]
			var bx2: float = car.call("_bridge_x", channels.size() - 1)
			_look(Vector3(bx2 + 20, 7.0, z2 + 34).lerp(Vector3(bx2 + 9, 4.5, z2 + 6), k), Vector3(bx2, 0.5, z2 - 4).lerp(Vector3(bx2, 0.5, z2 - 30), k), 58.0)
		2: # Techno Crab close-up
			var c := _crab.global_position if _crab != null else Vector3(bx, 0.0, ch_z + 30.0)
			var a := lerpf(0.5, 1.35, k)
			var yaw := _crab.global_rotation.y if _crab != null else 0.0
			var dir := Vector3(sin(yaw + a - 0.9), 0.0, cos(yaw + a - 0.9))
			_look(c + dir * lerpf(5.6, 4.4, k) + Vector3(0, 2.3, 0), c + Vector3(0, 0.7, 0), 48.0)
		3: # the cyber-pirate galleon
			_look(_ship_pos + Vector3(62, 10, -34).lerp(Vector3(52, 22, 26), k), _ship_pos + Vector3(0, 8.0, -2.0), 55.0)
		4: # over Space Nomad's shoulder to the captain
			var n := _nomad.global_position if _nomad != null else deck
			_look((n + Vector3(2.2, 3.4, 5.6)).lerp(n + Vector3(1.6, 2.7, 3.7), k), deck.lerp(n, 0.25) + Vector3(0, 2.0, 0), 55.0)


## Same skip hint as the game intro; left out of recorded videos.
func _make_skip_prompt(layer: CanvasLayer) -> Label:
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	l.offset_left = -310.0
	l.offset_top = -46.0
	l.offset_right = -24.0
	l.offset_bottom = -16.0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.text = "PRESS ANY KEY OR CLICK TO SKIP >>"
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color(0.68, 0.90, 1.0, 0.82))
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.10, 0.9))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.visible = skip_enabled and not OS.has_feature("movie")
	layer.add_child(l)
	return l


func _look(from: Vector3, to: Vector3, fov: float) -> void:
	_cam.fov = fov
	_cam.look_at_from_position(from, to, Vector3.UP)
