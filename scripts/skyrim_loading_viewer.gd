extends CanvasLayer
## Skyrim-style interactive 3D loading viewer (autoload "SkyrimLoadingViewer").
##
## Only shows while a car / scene / run is loading. Callers swap `get_tree().change_scene_to_file(path)` for
## `SkyrimLoadingViewer.change_scene(path)`: the target scene then loads on a background thread while a random enemy or
## boss model stands on a dark stone pedestal with rim lighting, a lore / tip line in the bottom-right and a thin progress
## bar. Drag with the mouse (or arrow keys / right stick) to spin and tilt it, scroll (or +/-, triggers) to zoom.
## When the scene is loaded and min_loading_display_time has passed, the scene is swapped in, the mouse mode is put back
## as it was, and the viewer fades out and frees its model. The door-into-the-light cutscene still plays after it.
##
## Models are baked, script-free copies of the real enemies and bosses (scripts/tools/loading_model_baker.gd writes them to
## loading_models_folder). They have no AI, physics or collision; they only render inside this viewer's own world.

const FONT_PATH := "res://fonts/frosty_ui.tres"
const CheatState := preload("res://scripts/cheats.gd")

## Master switch. Off = change_scene() is a plain change_scene_to_file() with no viewer.
@export var loading_viewer_enabled: bool = true
## Enemy and boss model scenes (baked .scn files). Missing or broken entries are skipped.
@export var enemy_and_boss_model_paths: Array[String] = []
## Also pick from every .scn / .tscn in loading_models_folder (so newly baked enemies show up with no list edit).
@export var include_models_folder: bool = true
@export var loading_models_folder: String = "res://assets/loading_screen/models/"
## Never show the same model on two loading screens in a row (when more than one is available).
@export var avoid_repeat_loading_model: bool = true

@export_group("Controls")
## Degrees of spin per pixel dragged.
@export_range(0.05, 2.0, 0.01) var loading_spin_sensitivity: float = 0.35
## Degrees of tilt per pixel dragged vertically.
@export_range(0.0, 2.0, 0.01) var loading_tilt_sensitivity: float = 0.2
## Camera tilt limits in degrees (looking down at the model is positive).
@export var loading_tilt_min: float = -8.0
@export var loading_tilt_max: float = 38.0
## Closest / farthest camera distance in metres (models are scaled to about 2 m tall, bosses a little taller).
@export_range(0.5, 20.0, 0.05) var loading_zoom_min: float = 2.0
@export_range(0.5, 30.0, 0.05) var loading_zoom_max: float = 7.5
## Distance change per mouse-wheel notch.
@export_range(0.05, 3.0, 0.05) var loading_zoom_step: float = 0.45
## Slow spin (degrees per second) when the player is not touching the model.
@export var loading_idle_rotate_speed: float = 14.0
## Seconds without input before the idle spin eases back in.
@export_range(0.0, 10.0, 0.1) var loading_idle_delay: float = 2.0
## How quickly a flicked spin slows down (higher = stops sooner).
@export_range(0.1, 20.0, 0.1) var loading_spin_damping: float = 3.0
## Degrees per second for arrow keys / stick.
@export var loading_key_spin_speed: float = 120.0

@export_group("Timing")
## Shortest time the viewer stays up, even when the scene was already cached.
@export_range(0.0, 15.0, 0.1) var min_loading_display_time: float = 2.5
@export_range(0.0, 2.0, 0.05) var loading_fade_in_time: float = 0.3
@export_range(0.0, 2.0, 0.05) var loading_fade_out_time: float = 0.45

@export_group("Look")
## Height in metres a normal enemy is scaled to on the pedestal; bosses use loading_boss_height.
@export var loading_enemy_height: float = 1.9
@export var loading_boss_height: float = 2.4
## Widest the narrow side of a model may be on the pedestal (metres; the pedestal top is 2 m across).
@export var loading_max_footprint: float = 1.4
@export var loading_background_color: Color = Color(0.012, 0.012, 0.016)
@export var loading_rim_light_color: Color = Color(0.78, 0.86, 1.0)
@export var loading_key_light_color: Color = Color(1.0, 0.86, 0.7)
@export var loading_text_color: Color = Color(0.86, 0.84, 0.8)
@export var loading_title_color: Color = Color(1.0, 0.95, 0.85)

@export_multiline var loading_lore_tips: PackedStringArray = [
	"Fire beats Earth, Earth beats Water and Water beats Fire. Hitting a weak element with your Laser Light Blade deals 1.5x damage.",
	"Frozen beats Earth, and Fire beats Frozen. Chill stacks slow a target until it freezes solid, and a frozen target shatters.",
	"Over Charge powers your sprints, dodge rolls and blade attacks. Watch the meter before you commit to a fight.",
	"A well-timed dodge roll makes the Space Nomad briefly untouchable. Roll through an attack, not away from it.",
	"Data Chips are dropped by defeated enemies. Spend them at the Station Shop that follows every Boss Car.",
	"Every car you enter adds a year to your age. Reach your maximum age and the run is over.",
	"Rare, Epic and Legendary gear can raise your maximum age, but only while you have it equipped.",
	"Each Boss Car you clear makes the enemies ahead tougher, and the loot that drops from them better.",
	"The EXIT only opens once a car's threats are dealt with. Look for the way forward when the room falls quiet.",
	"The train sways as it runs. Keep your footing near open doors and moving platforms.",
	"Not every chest is what it seems. In treasure-filled cars, keep your blade ready when you open the lid.",
	"Some enemies only move when they are not being watched. Keep your eyes on them.",
	"The Lord of Snow sleeps on his throne. His guards wake long before he does.",
	"Surge holds the reactor car. Its attacks hit hardest up close, so keep moving.",
]

var _busy := false
var _target := ""
var _elapsed := 0.0
var _phase := 0 # 0 idle, 1 loading, 2 swapping, 3 fading out
var _swap_frames := 0
var _progress := 0.0
var _shown_progress := 0.0
var _saved_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
var _was_paused := false
var _last_model := ""
var _model_path := ""
var _model_requested := false
var _model_boss := false
var _model_base_scale := Vector3.ONE
var _refit_frames := -1

# Stage
var _root: Control
var _fade: ColorRect
var _view: SubViewport
var _stage: Node3D
var _cam: Camera3D
var _turntable: Node3D
var _model_holder: Node3D
var _model: Node3D
var _model_center := Vector3(0.0, 1.0, 0.0)
var _model_height := 2.0
var _mist: Array[MeshInstance3D] = []

# UI
var _title: Label
var _tip: Label
var _bar_back: ColorRect
var _bar_fill: ColorRect
var _pct: Label
var _hint: Label

# Controls
var _yaw := 0.0
var _yaw_vel := 0.0
var _pitch := 12.0
var _pitch_target := 12.0
var _dist := 4.2
var _dist_target := 4.2
var _dragging := false
var _idle_timer := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	layer = 126 # above the door cutscene (120) and HUDs, below the pause overlay (128)
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_rng.randomize()
	set_process(false)


## Loads `path` behind the 3D loading viewer and switches to it. Drop-in for get_tree().change_scene_to_file(path).
func change_scene(path: String) -> Error:
	if _busy:
		return ERR_BUSY
	if not loading_viewer_enabled or DisplayServer.get_name() == "headless" or not ResourceLoader.exists(path):
		return get_tree().change_scene_to_file(path)
	var err := ResourceLoader.load_threaded_request(path, "PackedScene")
	if err != OK:
		return get_tree().change_scene_to_file(path)
	_busy = true
	_target = path
	_elapsed = 0.0
	_progress = 0.0
	_shown_progress = 0.0
	_swap_frames = 0
	_was_paused = get_tree().paused
	get_tree().paused = true # the old car freezes behind the viewer: nothing can hurt the player mid-load
	_saved_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show()
	_phase = 1
	set_process(true)
	return OK


func is_loading() -> bool:
	return _busy


# ---------------------------------------------------------------- flow

func _process(delta: float) -> void:
	delta = minf(delta, 0.1) # a long load hitch must not fling the model
	_elapsed += delta
	_update_controls(delta)
	_update_mist(delta)
	_update_model_load()
	if _model != null and _refit_frames >= 0:
		_refit_frames += 1
		if _refit_frames == 3 or _refit_frames == 12:
			_fit_model(false)
		if _refit_frames >= 12:
			_refit_frames = -1
	match _phase:
		1:
			var prog := []
			var st := ResourceLoader.load_threaded_get_status(_target, prog)
			if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				_progress = clampf(float(prog[0]) if not prog.is_empty() else 0.0, 0.0, 1.0) * 0.9
			elif st == ResourceLoader.THREAD_LOAD_LOADED:
				_progress = 0.9
				if _elapsed >= min_loading_display_time:
					_swap_in()
			else:
				_progress = 0.9
				_fail_back()
		2:
			_swap_frames += 1
			_progress = 1.0
			if _swap_frames >= 3 and get_tree().current_scene != null:
				_phase = 3
				_fade_out()
	# Progress never jumps backwards and eases toward its value; time keeps it creeping on a cached load.
	var timed := clampf(_elapsed / maxf(min_loading_display_time, 0.01), 0.0, 1.0) * 0.9
	var want := minf(_progress, maxf(timed, 0.05)) if _phase == 1 else _progress
	_shown_progress = maxf(_shown_progress, lerpf(_shown_progress, want, 1.0 - exp(-6.0 * delta)))
	if _bar_fill != null:
		_bar_fill.size.x = _bar_back.size.x * _shown_progress
		_pct.text = "%d%%" % roundi(_shown_progress * 100.0)


func _swap_in() -> void:
	var packed := ResourceLoader.load_threaded_get(_target) as PackedScene
	if packed == null:
		_fail_back()
		return
	_phase = 2
	_dragging = false
	get_tree().paused = _was_paused
	Input.mouse_mode = _saved_mouse_mode # the new car / player sets its own mode from here on
	var err := get_tree().change_scene_to_packed(packed)
	if err != OK:
		push_error("[LoadingViewer] could not switch to %s (%s)" % [_target, error_string(err)])
		_phase = 3
		_fade_out()


func _fail_back() -> void:
	push_warning("[LoadingViewer] threaded load of %s failed, loading it directly" % _target)
	_phase = 2
	get_tree().paused = _was_paused
	Input.mouse_mode = _saved_mouse_mode
	get_tree().change_scene_to_file(_target)


func _fade_out() -> void:
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, maxf(loading_fade_out_time, 0.01))
	tw.tween_callback(_hide)


# ---------------------------------------------------------------- show / hide

func _show() -> void:
	if _root == null:
		_build()
	visible = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_root.modulate.a = 1.0
	_fade.color.a = 1.0
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, maxf(loading_fade_in_time, 0.01))
	_layout()
	_title.text = ""
	_tip.text = loading_lore_tips[_rng.randi() % loading_lore_tips.size()] if not loading_lore_tips.is_empty() else ""
	_yaw = _rng.randf_range(-35.0, 35.0)
	_yaw_vel = 0.0
	_pitch = 10.0
	_pitch_target = 10.0
	_idle_timer = loading_idle_delay
	_pick_model()


func _hide() -> void:
	visible = false
	set_process(false)
	_phase = 0
	_busy = false
	_dragging = false
	if _view != null:
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _model != null:
		_model.queue_free()
		_model = null
	if _model_requested and _model_path != "":
		ResourceLoader.load_threaded_get(_model_path) # collect it so the request does not linger
	_model_requested = false


# ---------------------------------------------------------------- models

func _candidate_paths() -> Array[String]:
	var out: Array[String] = []
	for p in enemy_and_boss_model_paths:
		if p.strip_edges() != "" and not out.has(p) and ResourceLoader.exists(p):
			out.append(p)
	if include_models_folder and loading_models_folder != "":
		var dir := loading_models_folder.trim_suffix("/") + "/"
		for f in DirAccess.get_files_at(dir):
			var file := f.trim_suffix(".remap")
			if file.ends_with(".scn") or file.ends_with(".tscn"):
				var p := dir + file
				if not out.has(p) and ResourceLoader.exists(p):
					out.append(p)
	return out


func _pick_model() -> void:
	var paths := _candidate_paths()
	_model_path = ""
	_model_requested = false
	if paths.is_empty():
		return # empty pedestal: tips and progress still work
	if avoid_repeat_loading_model and paths.size() > 1:
		paths.erase(_last_model)
	_model_path = paths[_rng.randi() % paths.size()]
	_last_model = _model_path
	if ResourceLoader.load_threaded_request(_model_path, "PackedScene") == OK:
		_model_requested = true
	else:
		_model_path = ""


func _update_model_load() -> void:
	if not _model_requested:
		return
	var st := ResourceLoader.load_threaded_get_status(_model_path)
	if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	_model_requested = false
	var packed := ResourceLoader.load_threaded_get(_model_path) as PackedScene if st == ResourceLoader.THREAD_LOAD_LOADED else null
	if packed == null:
		push_warning("[LoadingViewer] model %s did not load" % _model_path)
		_try_other_model()
		return
	var m := packed.instantiate() as Node3D
	if m == null:
		_try_other_model()
		return
	_place_model(m)


## A broken slot never leaves the pedestal empty when another model is available.
func _try_other_model() -> void:
	var bad := _model_path
	var paths := _candidate_paths()
	paths.erase(bad)
	if paths.is_empty():
		return
	_model_path = paths[_rng.randi() % paths.size()]
	_last_model = _model_path
	_model_requested = ResourceLoader.load_threaded_request(_model_path, "PackedScene") == OK


func _place_model(m: Node3D) -> void:
	if _model != null:
		_model.queue_free()
	_model = m
	_model_holder.add_child(m)
	m.process_mode = Node.PROCESS_MODE_ALWAYS
	_model_boss = String(m.get_meta("loading_kind", "enemy")) == "boss"
	var nm := String(m.get_meta("loading_display_name", ""))
	_title.text = (CheatState.display_name(nm) if _model_boss else nm).to_upper()
	_model_base_scale = m.scale
	_play_idle(m)
	_fit_model(true)
	_refit_frames = 0


## Scales the model to a standard size and stands it on the pedestal top, centred. Run again a few frames in, once
## skeletons and idle animations have posed (a skinned mesh's box is only right after that).
func _fit_model(first: bool) -> void:
	var m := _model
	m.scale = _model_base_scale
	m.position = Vector3.ZERO
	var box := _visual_box(m)
	var target_h := loading_boss_height if _model_boss else loading_enemy_height
	var size_ref := maxf(box.size.y, maxf(box.size.x, box.size.z) * 0.75)
	var s := target_h / maxf(size_ref, 0.01)
	# Small, chunky enemies (drones, eyes, crawlers) would come out as big as a person: keep their footprint inside the pedestal.
	s = minf(s, loading_max_footprint / maxf(minf(box.size.x, box.size.z), 0.01))
	m.scale = _model_base_scale * s
	box = _visual_box(m)
	var top := _pedestal_top()
	m.position = Vector3(-box.get_center().x, top - box.position.y, -box.get_center().z)
	box = _visual_box(m)
	_model_height = box.size.y
	_model_center = Vector3(0.0, maxf(box.position.y + box.size.y * 0.5, top + target_h * 0.36), 0.0)
	# Frame at least a full-height figure, so a small enemy looks small next to the pedestal instead of filling the screen.
	var standard := AABB(Vector3(-0.4, top, -0.4), Vector3(0.8, target_h, 0.8))
	var fit := maxf(_fit_distance(box), _fit_distance(standard))
	_dist_target = clampf(fit, loading_zoom_min, loading_zoom_max)
	if first:
		_dist = _dist_target + 0.8 # small push-in as it appears


func _play_idle(m: Node) -> void:
	var stack: Array[Node] = [m]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is AnimationPlayer:
			var ap := n as AnimationPlayer
			var pick := ""
			for a in ap.get_animation_list():
				var low := String(a).to_lower()
				if low.contains("idle") or low.contains("breath"):
					pick = a
					break
			if pick != "":
				var anim := ap.get_animation(pick)
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
				ap.play(pick)
		stack.append_array(n.get_children())


func _visual_box(root: Node3D) -> AABB:
	var box := AABB()
	var have := false
	var stack: Array[Node] = [root]
	var inv := _turntable.global_transform.affine_inverse()
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and not (n as Node3D).visible:
			continue
		if n is GeometryInstance3D and not (n is GPUParticles3D or n is CPUParticles3D or n is Label3D):
			var g := n as GeometryInstance3D
			var b := _skinned_box(g, inv) if _is_skinned(g) else inv * g.global_transform * g.get_aabb()
			if b.size.length() > 0.0001:
				box = b if not have else box.merge(b)
				have = true
		stack.append_array(n.get_children())
	if not have:
		box = AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 1.8, 1.0))
	return box


## A skinned mesh reports its bind-pose (T-pose) box: measure the posed skeleton instead.
func _is_skinned(g: GeometryInstance3D) -> bool:
	return g is MeshInstance3D and (g as MeshInstance3D).skin != null and _skeleton_of(g as MeshInstance3D) != null


func _skeleton_of(mi: MeshInstance3D) -> Skeleton3D:
	return mi.get_node_or_null(mi.skeleton) as Skeleton3D if not mi.skeleton.is_empty() else null


func _skinned_box(g: GeometryInstance3D, inv: Transform3D) -> AABB:
	var sk := _skeleton_of(g as MeshInstance3D)
	var xf := inv * sk.global_transform
	var box := AABB()
	for i in sk.get_bone_count():
		var p := xf * sk.get_bone_global_pose(i).origin
		box = AABB(p, Vector3.ZERO) if i == 0 else box.expand(p)
	var pad := maxf(box.size.y, 0.3) * 0.06 # bones sit inside the skin
	return box.grow(pad)


func _fit_distance(box: AABB) -> float:
	var half_v := tan(deg_to_rad(_cam.fov * 0.5))
	var vp := _view.size
	var aspect := float(vp.x) / maxf(float(vp.y), 1.0)
	var h := box.size.y * 0.5
	var w := maxf(box.size.x, box.size.z) * 0.5
	return maxf(h / half_v, w / (half_v * aspect)) * 1.45 + w


func _pedestal_top() -> float:
	return 0.42


# ---------------------------------------------------------------- controls

func _input(event: InputEvent) -> void:
	if not visible or _phase != 1:
		if visible:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
			if mb.pressed:
				_yaw_vel = 0.0
			_idle_timer = 0.0
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(-loading_zoom_step * maxf(mb.factor, 1.0))
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(loading_zoom_step * maxf(mb.factor, 1.0))
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		var dyaw := mm.relative.x * loading_spin_sensitivity
		_yaw += dyaw
		_yaw_vel = lerpf(_yaw_vel, dyaw / maxf(get_process_delta_time(), 0.008), 0.5)
		_pitch_target = clampf(_pitch_target + mm.relative.y * loading_tilt_sensitivity, loading_tilt_min, loading_tilt_max)
		_idle_timer = 0.0
	elif event is InputEventKey and event.pressed:
		var k := (event as InputEventKey).keycode
		if k == KEY_EQUAL or k == KEY_PLUS or k == KEY_KP_ADD:
			_zoom(-loading_zoom_step)
		elif k == KEY_MINUS or k == KEY_KP_SUBTRACT:
			_zoom(loading_zoom_step)
	# Nothing reaches the paused car or the pause menu while loading.
	get_viewport().set_input_as_handled()


func _zoom(amount: float) -> void:
	_dist_target = clampf(_dist_target + amount, loading_zoom_min, loading_zoom_max)
	_idle_timer = 0.0


func _update_controls(delta: float) -> void:
	if _cam == null:
		return
	# Keys / stick
	var spin := 0.0
	var tilt := 0.0
	var zoom := 0.0
	if _phase == 1:
		if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
			spin -= 1.0
		if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
			spin += 1.0
		if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
			tilt -= 1.0
		if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
			tilt += 1.0
		for pad in Input.get_connected_joypads():
			var rx := Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X)
			var ry := Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y)
			var lx := Input.get_joy_axis(pad, JOY_AXIS_LEFT_X)
			spin += rx if absf(rx) > 0.2 else (lx if absf(lx) > 0.2 else 0.0)
			tilt += ry if absf(ry) > 0.2 else 0.0
			zoom += Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT) - Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT)
	if absf(spin) > 0.01 or absf(tilt) > 0.01 or absf(zoom) > 0.1:
		_idle_timer = 0.0
		_yaw_vel = clampf(spin, -1.0, 1.0) * loading_key_spin_speed
		_pitch_target = clampf(_pitch_target + tilt * 60.0 * delta, loading_tilt_min, loading_tilt_max)
		if absf(zoom) > 0.1:
			_dist_target = clampf(_dist_target + zoom * 3.0 * delta, loading_zoom_min, loading_zoom_max)
	else:
		_idle_timer += delta
	# Spin inertia: a flick keeps turning and slows down, then the slow idle turn takes over.
	if not _dragging:
		var rest := loading_idle_rotate_speed if _idle_timer >= loading_idle_delay else 0.0
		if absf(spin) > 0.01:
			rest = _yaw_vel
		_yaw_vel = lerpf(_yaw_vel, rest, 1.0 - exp(-loading_spin_damping * delta))
		_yaw += _yaw_vel * delta
	_turntable.rotation.y = deg_to_rad(_yaw)
	_pitch = lerpf(_pitch, _pitch_target, 1.0 - exp(-8.0 * delta))
	_dist = lerpf(_dist, _dist_target, 1.0 - exp(-7.0 * delta))
	# Camera orbits in pitch only; zooming in also looks a little higher (toward the head).
	var near_t := inverse_lerp(loading_zoom_max, loading_zoom_min, _dist)
	var look := _model_center + Vector3(0.0, _model_height * 0.18 * clampf(near_t, 0.0, 1.0), 0.0)
	var p := deg_to_rad(_pitch)
	_cam.position = look + Vector3(0.0, sin(p), cos(p)) * _dist
	_cam.look_at(look, Vector3.UP)


func _update_mist(delta: float) -> void:
	for i in _mist.size():
		var m := _mist[i]
		m.position.x += sin(_elapsed * 0.11 + i * 1.7) * delta * 0.12


# ---------------------------------------------------------------- building

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var back := ColorRect.new()
	back.color = loading_background_color
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(back)
	var box := SubViewportContainer.new()
	box.stretch = true
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(box)
	_view = SubViewport.new()
	_view.own_world_3d = true # its own lights, fog and model: nothing leaks into the car, nothing from the car shows here
	_view.msaa_3d = Viewport.MSAA_4X
	_view.positional_shadow_atlas_size = 2048
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	box.add_child(_view)
	_build_stage()
	_build_ui()
	get_viewport().size_changed.connect(_layout)


func _build_stage() -> void:
	_stage = Node3D.new()
	_stage.name = "LoadingStage"
	_view.add_child(_stage)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = loading_background_color
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.34, 0.4)
	env.ambient_light_energy = 0.22
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.018, 0.019, 0.024)
	env.fog_density = 0.075
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.88
	env.adjustment_contrast = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	_stage.add_child(we)

	_cam = Camera3D.new()
	_cam.fov = 38.0
	_cam.near = 0.05
	_cam.far = 120.0
	_stage.add_child(_cam)
	_cam.current = true

	# Floor: dark, faintly glossy, fading into the fog.
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.03, 0.03, 0.034)
	floor_mat.roughness = 0.55
	floor_mat.metallic_specular = 0.6
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(80.0, 80.0)
	var floor_mi := MeshInstance3D.new()
	floor_mi.mesh = floor_mesh
	floor_mi.material_override = floor_mat
	_stage.add_child(floor_mi)

	# Pedestal: weathered stone drum with a dark bronze band and a worn top slab.
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.11, 0.105, 0.1)
	stone.roughness = 0.9
	var stone_tex := NoiseTexture2D.new()
	var n := FastNoiseLite.new()
	n.frequency = 0.035
	n.fractal_octaves = 5
	stone_tex.noise = n
	stone_tex.seamless = true
	stone_tex.width = 256
	stone_tex.height = 256
	stone.albedo_texture = stone_tex
	stone.uv1_scale = Vector3(3.0, 1.0, 1.0)
	stone.albedo_color = Color(0.13, 0.125, 0.12)
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color(0.22, 0.16, 0.1)
	bronze.metallic = 0.85
	bronze.roughness = 0.38
	var base := CylinderMesh.new()
	base.top_radius = 1.18
	base.bottom_radius = 1.3
	base.height = 0.2
	base.radial_segments = 48
	_add_mesh(base, stone, Vector3(0.0, 0.1, 0.0))
	var drum := CylinderMesh.new()
	drum.top_radius = 1.02
	drum.bottom_radius = 1.08
	drum.height = 0.16
	drum.radial_segments = 48
	_add_mesh(drum, stone, Vector3(0.0, 0.28, 0.0))
	var band := TorusMesh.new()
	band.inner_radius = 1.03
	band.outer_radius = 1.09
	band.rings = 48
	band.ring_segments = 8
	_add_mesh(band, bronze, Vector3(0.0, 0.205, 0.0))
	var slab := CylinderMesh.new()
	slab.top_radius = 1.0
	slab.bottom_radius = 1.04
	slab.height = 0.06
	slab.radial_segments = 48
	var slab_mat := stone.duplicate() as StandardMaterial3D
	slab_mat.albedo_color = Color(0.085, 0.082, 0.08)
	slab_mat.roughness = 0.75
	_add_mesh(slab, slab_mat, Vector3(0.0, 0.39, 0.0))

	_turntable = Node3D.new()
	_turntable.name = "Turntable"
	_stage.add_child(_turntable)
	_model_holder = Node3D.new()
	_turntable.add_child(_model_holder)

	# Three-point lighting with strong cool rims from behind.
	var key := SpotLight3D.new()
	key.light_color = loading_key_light_color
	key.light_energy = 3.8
	key.spot_range = 14.0
	key.spot_angle = 30.0
	key.spot_attenuation = 0.6
	key.shadow_enabled = true
	_stage.add_child(key)
	key.position = Vector3(-2.6, 4.6, 3.4)
	key.look_at(Vector3(0.0, 1.1, 0.0), Vector3.UP)
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.45, 0.5, 0.65)
	fill.light_energy = 0.35
	fill.omni_range = 9.0
	_stage.add_child(fill)
	fill.position = Vector3(3.0, 1.6, 3.0)
	for side in [-1.0, 1.0]:
		var rim := SpotLight3D.new()
		rim.light_color = loading_rim_light_color
		rim.light_energy = 9.0
		rim.spot_range = 12.0
		rim.spot_angle = 26.0
		rim.spot_attenuation = 0.5
		_stage.add_child(rim)
		rim.position = Vector3(2.4 * side, 3.2, -3.0)
		rim.look_at(Vector3(0.0, 1.3, 0.0), Vector3.UP)
	var top := SpotLight3D.new()
	top.light_color = Color(0.9, 0.92, 1.0)
	top.light_energy = 0.7
	top.spot_range = 10.0
	top.spot_angle = 22.0
	_stage.add_child(top)
	top.position = Vector3(0.0, 6.5, 0.4)
	top.look_at(Vector3(0.0, 0.0, 0.0), Vector3.FORWARD)

	# Low drifting mist: soft noise sheets on the floor and behind the pedestal.
	var mist_shader := Shader.new()
	mist_shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform float strength = 0.12;
uniform vec4 tint : source_color = vec4(0.32, 0.34, 0.4, 1.0);
uniform float seed = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { float a = 0.5; float s = 0.0; for (int i = 0; i < 5; i++) { s += a * vn(p); p *= 2.03; a *= 0.5; } return s; }
void fragment() {
	vec2 p = UV * vec2(3.0, 1.5) + vec2(TIME * 0.025 + seed, TIME * 0.008);
	float n = fbm(p + fbm(p * 0.7 - TIME * 0.02));
	vec2 e = min(UV, 1.0 - UV);
	float edge = smoothstep(0.0, 0.3, e.x) * smoothstep(0.0, 0.4, e.y);
	ALBEDO = tint.rgb;
	ALPHA = clamp((n - 0.35) * 1.6, 0.0, 1.0) * edge * strength;
}
"""
	var sheets := [
		[Vector3(0.0, 0.05, 0.0), Vector2(14.0, 9.0), Vector3(-90.0, 0.0, 0.0), 0.16],
		[Vector3(0.0, 1.2, -3.2), Vector2(12.0, 3.0), Vector3.ZERO, 0.07],
		[Vector3(-1.5, 0.7, -1.8), Vector2(8.0, 1.8), Vector3(0.0, 18.0, 0.0), 0.08],
		[Vector3(1.8, 0.5, 1.6), Vector2(7.0, 1.2), Vector3(0.0, -12.0, 0.0), 0.05],
	]
	for i in sheets.size():
		var sdat: Array = sheets[i]
		var mat := ShaderMaterial.new()
		mat.shader = mist_shader
		mat.set_shader_parameter("strength", sdat[3])
		mat.set_shader_parameter("seed", float(i) * 3.7)
		var q := QuadMesh.new()
		q.size = sdat[1]
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_stage.add_child(mi)
		mi.position = sdat[0]
		mi.rotation_degrees = sdat[2]
		_mist.append(mi)


func _add_mesh(mesh: Mesh, mat: Material, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	_stage.add_child(mi)
	mi.position = pos


func _build_ui() -> void:
	var font := load(FONT_PATH) as Font
	# Soft vignette so the corners fall away to black.
	var vig := ColorRect.new()
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vs := Shader.new()
	vs.code = """
shader_type canvas_item;
void fragment() {
	vec2 d = UV - 0.5;
	float v = smoothstep(0.35, 0.85, length(d * vec2(1.25, 1.0)));
	COLOR = vec4(0.0, 0.0, 0.0, v * 0.85);
}
"""
	var vm := ShaderMaterial.new()
	vm.shader = vs
	vig.material = vm
	_root.add_child(vig)

	_title = _make_label(font, 30, loading_title_color, HORIZONTAL_ALIGNMENT_RIGHT)
	_tip = _make_label(font, 19, loading_text_color, HORIZONTAL_ALIGNMENT_RIGHT)
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bar_back = ColorRect.new()
	_bar_back.color = Color(1.0, 1.0, 1.0, 0.12)
	_bar_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bar_back)
	_bar_fill = ColorRect.new()
	_bar_fill.color = Color(0.92, 0.88, 0.78, 0.85)
	_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_back.add_child(_bar_fill)
	_pct = _make_label(font, 14, Color(loading_text_color, 0.6), HORIZONTAL_ALIGNMENT_RIGHT)
	_hint = _make_label(font, 14, Color(loading_text_color, 0.42), HORIZONTAL_ALIGNMENT_LEFT)
	_hint.text = "DRAG TO ROTATE   ·   SCROLL TO ZOOM"

	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_fade)


func _make_label(font: Font, size: int, col: Color, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	if font != null:
		l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(l)
	return l


## Bottom-right text block (title, tip, progress line) and a quiet controls hint bottom-left, scaled to the window height.
func _layout() -> void:
	if _root == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var k := vp.y / 720.0
	var margin := Vector2(48.0, 40.0) * k
	var w := minf(vp.x * 0.4, 560.0 * k)
	_title.add_theme_font_size_override("font_size", roundi(30.0 * k))
	_tip.add_theme_font_size_override("font_size", roundi(18.0 * k))
	_pct.add_theme_font_size_override("font_size", roundi(13.0 * k))
	_hint.add_theme_font_size_override("font_size", roundi(13.0 * k))
	var bar_h := maxf(2.0, 2.0 * k)
	_bar_back.size = Vector2(w, bar_h)
	_bar_back.position = Vector2(vp.x - margin.x - w, vp.y - margin.y - bar_h)
	_bar_fill.size = Vector2(_bar_back.size.x * _shown_progress, bar_h)
	_pct.size = Vector2(w, 20.0 * k)
	_pct.position = Vector2(_bar_back.position.x, _bar_back.position.y - 24.0 * k)
	_tip.size = Vector2(w, 90.0 * k)
	_tip.position = Vector2(_bar_back.position.x, _pct.position.y - 92.0 * k)
	_tip.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_title.size = Vector2(w, 40.0 * k)
	_title.position = Vector2(_bar_back.position.x, _tip.position.y - 36.0 * k)
	_hint.size = Vector2(vp.x * 0.4, 20.0 * k)
	_hint.position = Vector2(margin.x, vp.y - margin.y - 16.0 * k)
