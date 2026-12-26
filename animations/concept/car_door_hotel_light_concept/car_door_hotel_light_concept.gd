extends Node3D
## CONCEPT ONLY (not wired into the game). Hotel Doorway: the bulkhead car door opens into bright light and Space Nomad
## steps inside while "Hotel You Died" fades in. Framed after reference/door_reference.png.
## Preview: open car_door_hotel_light_concept.tscn and press F6 (Run Current Scene). Press R to replay.

@export var stage_in_animations_only: bool = true
@export var skip_enabled: bool = true
@export_range(0.2, 6.0, 0.05) var door_open_duration: float = 1.6
@export_range(0.5, 8.0, 0.05) var step_inside_duration: float = 2.6
## Camera rumble in metres. 0 = still.
@export_range(0.0, 0.08, 0.001) var subtle_camera_shake_intensity: float = 0.012
@export_range(0.0, 8.0, 0.1) var door_bright_light_intensity: float = 3.2
## Linear volume (0..1) on the Music bus, so the Settings slider applies too.
## Where in the song playback begins (and loops back to), in seconds.
@export_range(0.0, 30.0, 0.1) var hotel_music_start_offset: float = 1.5
@export_range(0.0, 1.0, 0.01) var hotel_music_volume: float = 0.8
@export_range(0.0, 6.0, 0.05) var hotel_music_fade_in: float = 1.5

const HOTEL_MUSIC := "res://Music/Hotel You Died.mp3"
const SPACEMAN := "res://assets/spaceman_3d/spaceman_combat.glb"
const CLOSED_HOLD := 0.35 # seconds on the closed door before the switch flips
const DOOR_W := 1.24
const DOOR_H := 2.78
const STEP_CLIP := &"concept/step"
const CAM_POS := Vector3(0.0, 2.0, 5.14)
const START_POS := Vector3(-0.36, 0.0, 1.0)
const END_POS := Vector3(-0.02, 0.0, -0.55)

var start_time := 0.0 # set by the live hook (scripts/door_cutscene.gd) before adding the scene
var _t := 0.0
var _cam: Camera3D
var _door: Node3D
var _actor: Node3D
var _anim: AnimationPlayer
var _walking := false
var _light_quad_mat: StandardMaterial3D
var _halo_mat: StandardMaterial3D
var _door_light: OmniLight3D
var _switch_mat: StandardMaterial3D
var _switch_light: OmniLight3D
var _fade: ColorRect
var _music: AudioStreamPlayer
var _music_started := false
var _skip_prompt: Label
var _noise := FastNoiseLite.new()
var _grime: NoiseTexture2D


func _ready() -> void:
	if stage_in_animations_only and get_tree().current_scene != self:
		set_process(false)
		return
	_noise.frequency = 1.0
	var elements := get_node_or_null("/root/Elements")
	if stage_in_animations_only and elements != null and elements.get("_layer") != null:
		(elements.get("_layer") as CanvasLayer).visible = false # no room banner over the preview
	_build_environment()
	_build_wall()
	_build_door()
	_build_fixtures()
	_build_actor()
	_build_overlay()
	_build_music()
	_t = start_time
	_apply(_t)


func _unhandled_input(event: InputEvent) -> void:
	var key: bool = event is InputEventKey and event.pressed and not event.echo
	if key and event.keycode == KEY_R:
		_t = 0.0
		_music.stop()
		_music_started = false
		_skip_prompt.visible = skip_enabled
	elif skip_enabled and _t < _end_time() and (key or (event is InputEventMouseButton and event.pressed)):
		_t = _end_time()
		_skip_prompt.visible = false


func _process(delta: float) -> void:
	_t += delta
	_apply(_t)


# ---------------------------------------------------------------- timeline

func _apply(t: float) -> void:
	var open_at := CLOSED_HOLD
	var walk_at := open_at + door_open_duration * 0.85
	var open := smoothstep(0.0, 1.0, clampf((t - open_at) / door_open_duration, 0.0, 1.0))
	var walk := clampf((t - walk_at) / step_inside_duration, 0.0, 1.0)

	_door.position.x = -DOOR_W * 1.02 * open
	var lit := door_bright_light_intensity * open
	_light_quad_mat.emission_energy_multiplier = 0.35 + lit
	_door_light.light_energy = lit * 1.15
	_halo_mat.albedo_color.a = 0.30 * open * clampf(door_bright_light_intensity / 3.2, 0.0, 1.5)

	var switched := t >= open_at - 0.25
	var sw_col := Color(1.0, 0.72, 0.1) if switched else Color(1.0, 0.16, 0.08)
	_switch_mat.albedo_color = sw_col
	_switch_mat.emission = sw_col
	_switch_light.light_color = sw_col

	_actor.position = START_POS.lerp(END_POS, smoothstep(0.0, 1.0, walk))
	if _anim != null:
		var moving := walk > 0.0 and walk < 0.97
		if moving != _walking:
			_walking = moving
			if moving:
				_anim.play(STEP_CLIP, 0.35, 0.42)
			else:
				_anim.play(&"idle", 0.35)

	_fade.color.a = smoothstep(0.62, 1.0, walk)

	if open > 0.0 and not _music_started and _music.stream != null:
		_music_started = true
		_music.play(hotel_music_start_offset + maxf(t - open_at, 0.0))
	if t >= _end_time():
		_skip_prompt.visible = false
	if _music.playing:
		var k := 1.0 if hotel_music_fade_in <= 0.0 else clampf((t - open_at) / hotel_music_fade_in, 0.0, 1.0)
		_music.volume_db = linear_to_db(maxf(hotel_music_volume * k, 0.0001))

	# Moving-train rumble: slow sway plus a fine jitter and a soft rail-joint bump.
	var a := subtle_camera_shake_intensity
	var bump := exp(-fmod(t, 1.35) * 14.0) * sin(t * 48.0)
	var off := Vector3(
		_noise.get_noise_2d(t * 9.0, 0.0) * a + sin(t * 1.7) * a * 0.6,
		_noise.get_noise_2d(t * 11.0, 40.0) * a + bump * a * 0.9,
		0.0)
	var push := Vector3(0.0, -0.12, -0.55) * smoothstep(0.0, 1.0, walk)
	_cam.position = CAM_POS + push + off
	_cam.rotation = Vector3(0.0, 0.0, _noise.get_noise_2d(t * 5.0, 90.0) * a * 0.25)


# ---------------------------------------------------------------- scene

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.025, 0.04)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.55, 0.72)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, -28.0, 0.0)
	sun.light_color = Color(0.72, 0.76, 0.95)
	sun.light_energy = 0.55
	sun.shadow_enabled = true
	add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_cam.position = CAM_POS
	add_child(_cam)
	_cam.current = true
	var n := FastNoiseLite.new()
	n.frequency = 0.02
	n.fractal_octaves = 4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.78, 0.78, 0.8))
	ramp.set_color(1, Color(1, 1, 1))
	_grime = NoiseTexture2D.new()
	_grime.width = 512
	_grime.height = 512
	_grime.seamless = true
	_grime.noise = n
	_grime.color_ramp = ramp


func _metal(col: Color, rough: float = 0.48, metal: float = 0.35) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.albedo_texture = _grime
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.55
	m.roughness = rough
	m.metallic = metal
	return m


func _glow(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _node(bm, pos, mat, parent)


func _node(mesh: Mesh, pos: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	(parent if parent != null else self).add_child(mi)
	return mi


## Outline of a rounded rectangle, counter-clockwise, centred on the origin.
func _round_outline(w: float, h: float, r: float, segs: int = 8) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var centers := [Vector2(w * 0.5 - r, h * 0.5 - r), Vector2(-w * 0.5 + r, h * 0.5 - r),
		Vector2(-w * 0.5 + r, -h * 0.5 + r), Vector2(w * 0.5 - r, -h * 0.5 + r)]
	for c in 4:
		for i in segs + 1:
			var a := (float(c) + float(i) / segs) * PI * 0.5
			pts.append((centers[c] as Vector2) + Vector2(cos(a), sin(a)) * r)
	return pts


## Extruded rounded plate (inner empty) or ring (inner = a smaller outline with the same point count). Front face at +depth.
func _rounded(outer: PackedVector2Array, inner: PackedVector2Array, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := func(a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
		# Godot treats clockwise triangles as front faces.
		var flip := (b - a).cross(c - a).dot(n) > 0.0
		for v in ([a, c, b] if flip else [a, b, c]):
			st.set_normal(n)
			st.add_vertex(v)
	var count := outer.size()
	for i in count:
		var j := (i + 1) % count
		var o0 := Vector3(outer[i].x, outer[i].y, depth)
		var o1 := Vector3(outer[j].x, outer[j].y, depth)
		var edge := outer[j] - outer[i]
		var side := Vector3(edge.y, -edge.x, 0.0).normalized()
		var back := Vector3(0.0, 0.0, depth)
		tri.call(o0, o1, o1 - back, side)
		tri.call(o0, o1 - back, o0 - back, side)
		if inner.is_empty():
			tri.call(Vector3(0.0, 0.0, depth), o0, o1, Vector3.BACK)
		else:
			var i0 := Vector3(inner[i].x, inner[i].y, depth)
			var i1 := Vector3(inner[j].x, inner[j].y, depth)
			tri.call(o0, o1, i1, Vector3.BACK)
			tri.call(o0, i1, i0, Vector3.BACK)
			tri.call(i0, i1, i1 - back, -side)
			tri.call(i0, i1 - back, i0 - back, -side)
	return st.commit()


func _build_wall() -> void:
	var wall := _metal(Color(0.31, 0.35, 0.45))
	var seam := _metal(Color(0.04, 0.05, 0.08), 0.8, 0.2)
	var hw := DOOR_W * 0.5
	# Wall plates around the doorway (front face at z = 0).
	_box(Vector3(5.4, 5.4, 0.16), Vector3(-hw - 2.7, 2.7, -0.08), wall)
	_box(Vector3(5.4, 5.4, 0.16), Vector3(hw + 2.7, 2.7, -0.08), wall)
	_box(Vector3(DOOR_W, 5.4 - DOOR_H, 0.16), Vector3(0.0, DOOR_H + (5.4 - DOOR_H) * 0.5, -0.08), wall)
	for x in [-4.1, -2.6, -1.17, 1.15, 1.63, 3.0, 4.4]:
		_box(Vector3(0.016, 5.4, 0.006), Vector3(x, 2.7, 0.002), seam)
	for x in [-0.64, 0.52]:
		_box(Vector3(0.016, 2.4, 0.006), Vector3(x, 4.2, 0.002), seam)
	var rivet := SphereMesh.new()
	rivet.radius = 0.018
	rivet.height = 0.03
	var rivet_mat := _metal(Color(0.2, 0.25, 0.36))
	for y in [1.22, 3.66]:
		for sx in [-1.0, 1.0]:
			_box(Vector3(4.4, 0.016, 0.006), Vector3(sx * (2.2 + 0.8), y, 0.002), seam)
			for i in 9:
				_node(rivet, Vector3(sx * (0.95 + i * 0.47), y + 0.07, 0.004), rivet_mat)
	# Porthole rings at the edges of the frame.
	var ring := TorusMesh.new()
	ring.inner_radius = 0.17
	ring.outer_radius = 0.26
	for x in [-1.72, 2.02]:
		var r := _node(ring, Vector3(x, 2.44, 0.02), _metal(Color(0.34, 0.4, 0.52), 0.3, 0.6))
		r.rotation.x = PI * 0.5
		var glass := CylinderMesh.new()
		glass.top_radius = 0.18
		glass.bottom_radius = 0.18
		glass.height = 0.02
		var g := _node(glass, Vector3(x, 2.44, 0.012), _metal(Color(0.03, 0.05, 0.1), 0.1, 0.8))
		g.rotation.x = PI * 0.5
	_box(Vector3(11.0, 0.1, 5.0), Vector3(0.0, -0.05, 2.4), _metal(Color(0.12, 0.14, 0.2), 0.55, 0.5))


func _build_door() -> void:
	var hw := DOOR_W * 0.5
	var frame_mat := _metal(Color(0.39, 0.44, 0.55), 0.34, 0.55)
	var frame := _node(_rounded(_round_outline(DOOR_W + 0.3, DOOR_H + 0.46, 0.3),
		_round_outline(DOOR_W, DOOR_H, 0.16), 0.09), Vector3(0.0, DOOR_H * 0.5, 0.0), frame_mat)
	frame.name = "DoorFrame"
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.085, 1.75, 0.07), Vector3(sx * (hw + 0.2), 0.88, 0.04), frame_mat)

	# Sliding door slab, recessed behind the wall plates so it disappears into the left pocket.
	_door = Node3D.new()
	_door.name = "SlidingDoor"
	add_child(_door)
	var slab := _metal(Color(0.34, 0.39, 0.51), 0.4, 0.45)
	_box(Vector3(DOOR_W + 0.04, DOOR_H + 0.04, 0.07), Vector3(0.0, DOOR_H * 0.5, -0.135), slab, _door)
	_node(_rounded(_round_outline(DOOR_W - 0.2, DOOR_H - 0.22, 0.14), PackedVector2Array(), 0.02),
		Vector3(0.0, DOOR_H * 0.5, -0.1), _metal(Color(0.37, 0.42, 0.54), 0.36, 0.5), _door)
	var groove := _metal(Color(0.07, 0.09, 0.15), 0.7, 0.3)
	_box(Vector3(0.018, 1.0, 0.012), Vector3(0.40, 0.75, -0.078), groove, _door)
	_box(Vector3(0.018, 0.5, 0.012), Vector3(0.40, 1.89, -0.078), groove, _door)
	var jog := _box(Vector3(0.018, 0.45, 0.012), Vector3(0.34, 1.45, -0.078), groove, _door)
	jog.rotation.z = -0.27
	_box(Vector3(0.45, 0.028, 0.012), Vector3(0.0, DOOR_H - 0.17, -0.078), _glow(Color(1.0, 0.82, 0.55), 1.6), _door)

	# The bright car light waiting behind the door.
	_light_quad_mat = _glow(Color(1.0, 0.93, 0.76), 0.35)
	_light_quad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_light_quad_mat.albedo_color = Color(1.0, 0.93, 0.76)
	var q := QuadMesh.new()
	q.size = Vector2(DOOR_W + 0.5, DOOR_H + 0.3)
	_node(q, Vector3(0.0, DOOR_H * 0.5, -0.78), _light_quad_mat)
	var reveal := _metal(Color(0.62, 0.55, 0.42), 0.5, 0.2)
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.06, DOOR_H, 0.6), Vector3(sx * (hw + 0.06), DOOR_H * 0.5, -0.48), reveal)

	_door_light = OmniLight3D.new()
	_door_light.position = Vector3(0.0, 1.7, 0.35)
	_door_light.light_color = Color(1.0, 0.82, 0.52)
	_door_light.omni_range = 4.2
	add_child(_door_light)

	# Soft warm halo spilling over the frame once the door is open.
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	_halo_mat = StandardMaterial3D.new()
	_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_halo_mat.albedo_texture = gt
	_halo_mat.albedo_color = Color(1.0, 0.8, 0.45, 0.0)
	var hq := QuadMesh.new()
	hq.size = Vector2(3.0, 4.6)
	var halo := _node(hq, Vector3(0.0, 1.5, 0.12), _halo_mat)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_fixtures() -> void:
	# Overhead light above the door.
	var housing := _metal(Color(0.5, 0.5, 0.55), 0.3, 0.6)
	_node(_rounded(_round_outline(0.8, 0.46, 0.17), PackedVector2Array(), 0.13), Vector3(-0.02, 3.3, 0.0), housing)
	_node(_rounded(_round_outline(0.66, 0.16, 0.079), PackedVector2Array(), 0.02), Vector3(-0.02, 3.27, 0.13),
		_glow(Color(1.0, 0.88, 0.66), 2.2))
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(-0.02, 3.12, 0.36)
	lamp.light_color = Color(1.0, 0.76, 0.48)
	lamp.light_energy = 0.9
	lamp.omni_range = 1.7
	add_child(lamp)

	# Side panel switch.
	_node(_rounded(_round_outline(0.25, 0.4, 0.04), PackedVector2Array(), 0.06), Vector3(0.97, 1.66, 0.0),
		_metal(Color(0.3, 0.33, 0.42), 0.35, 0.6))
	_box(Vector3(0.15, 0.27, 0.02), Vector3(0.97, 1.66, 0.065), _metal(Color(0.08, 0.09, 0.13), 0.5, 0.4))
	_switch_mat = _glow(Color(1.0, 0.16, 0.08), 2.6)
	_box(Vector3(0.08, 0.075, 0.02), Vector3(0.97, 1.72, 0.085), _switch_mat)
	_box(Vector3(0.09, 0.05, 0.02), Vector3(0.97, 1.6, 0.085), _metal(Color(0.6, 0.62, 0.68), 0.3, 0.7))
	_switch_light = OmniLight3D.new()
	_switch_light.position = Vector3(0.88, 1.66, 0.25)
	_switch_light.light_energy = 0.5
	_switch_light.omni_range = 0.9
	add_child(_switch_light)

	# Red glow pooled low on the door, as in the reference.
	var red := OmniLight3D.new()
	red.position = Vector3(0.42, 0.95, 0.4)
	red.light_color = Color(1.0, 0.2, 0.2)
	red.light_energy = 1.1
	red.omni_range = 1.5
	add_child(red)


# ---------------------------------------------------------------- Space Nomad

func _build_actor() -> void:
	_actor = Node3D.new()
	_actor.name = "SpaceNomad"
	_actor.position = START_POS
	add_child(_actor)
	var model := (load(SPACEMAN) as PackedScene).instantiate() as Node3D
	model.scale = Vector3.ONE * 2.0
	model.rotation.y = PI # back to the camera, facing the door
	_actor.add_child(model)
	_anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim != null:
		if _anim.has_animation(&"idle"):
			_anim.get_animation(&"idle").loop_mode = Animation.LOOP_LINEAR
		_build_step_clip()
		_anim.play(&"idle")
	var rim := OmniLight3D.new()
	rim.position = Vector3(0.55, 1.2, -0.35)
	rim.light_color = Color(1.0, 0.45, 0.35)
	rim.light_energy = 0.8
	rim.omni_range = 1.3
	_actor.add_child(rim)


## Walking step: legs from "sprint" (played slowly), upper body held in the "idle" pose.
## Built on a copy at runtime; the imported model is not modified.
func _build_step_clip() -> void:
	if not (_anim.has_animation(&"sprint") and _anim.has_animation(&"idle")):
		return
	var idle := _anim.get_animation(&"idle")
	var step := _anim.get_animation(&"sprint").duplicate(true) as Animation
	step.loop_mode = Animation.LOOP_LINEAR
	for i in range(step.get_track_count() - 1, -1, -1):
		if _is_upper_body(str(step.track_get_path(i))):
			step.remove_track(i)
	for i in idle.get_track_count():
		if _is_upper_body(str(idle.track_get_path(i))):
			var at := step.get_track_count()
			idle.copy_track(i, step)
			for key in range(step.track_get_key_count(at) - 1, 0, -1):
				step.track_remove_key(at, key)
	var lib := AnimationLibrary.new()
	lib.add_animation(&"step", step)
	_anim.add_animation_library(&"concept", lib)


func _is_upper_body(path: String) -> bool:
	for part in ["Spine", "Neck", "Head", "Shoulder", "Arm", "Hand"]:
		if path.contains(part):
			return true
	return false


# ---------------------------------------------------------------- overlay / audio

func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_fade = ColorRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.color = Color(1.0, 0.96, 0.84, 0.0)
	layer.add_child(_fade)
	_skip_prompt = _make_skip_prompt(layer)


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


func _end_time() -> float:
	return CLOSED_HOLD + door_open_duration * 0.85 + step_inside_duration


func _build_music() -> void:
	if AudioServer.get_bus_index("Music") == -1:
		AudioServer.add_bus()
		var i := AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(i, "Music")
		AudioServer.set_bus_send(i, "Master")
	_music = AudioStreamPlayer.new()
	_music.name = "HotelMusic"
	_music.bus = &"Music"
	var stream := load(HOTEL_MUSIC) as AudioStreamMP3
	if stream != null:
		stream = stream.duplicate() as AudioStreamMP3
		stream.loop = true
		stream.loop_offset = hotel_music_start_offset
		_music.stream = stream
	add_child(_music)
