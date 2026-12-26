extends Node
## Mirror Car (mirror_car_1) part 3: everything about breaking the illusion.
##   - Crack overlay: a full-screen glass pane (glass_cracks.gdshader). Each counted attack adds an impact; the rumble grows a web.
##   - Rumble: camera shake (Camera3D h/v offset, which train_car_wobble never touches), a rising low rumble with creaks and
##     crackle, glass tings, all synthesized once in the background when the car loads.
##   - Shatter: the last frame of the void is captured (HUD hidden for that one frame) and cut into Voronoi shards. The world is
##     swapped to the normal passenger car underneath, and the shards fall, spin and flip away in 2D, revealing it. Small 3D
##     glass pieces rain down inside the car at the same time. The shatter sound is synthesized (crash, thump, tinkles).
## All audio plays on the "SFX" bus (Master if it is missing), so the Settings SFX slider applies.

const SfxSynth := preload("res://scripts/sfx_synth.gd")
const CRACK_SHADER := "res://assets/mirror_car/shaders/glass_cracks.gdshader"
const RATE := 22050
const MAX_IMPACTS := 16

var car: Node3D
var layer: CanvasLayer
var crack_rect: ColorRect
var crack_mat: ShaderMaterial
var flash_rect: ColorRect
var shard_root: Node2D

var _impacts: Array = [] # Vector4: centre uv, radius, seed
var _impact_base_r: Array = []
var _stress: float = 0.0
var _growth: float = 0.0 # 0..1: how far the attacks so far have cracked the glass
var _sound_task: int = -1
var _rumble_stream: AudioStreamWAV
var _shatter_stream: AudioStreamWAV
var _crack_streams: Array = []
var _sound_rumble_len: float = 2.4
var _shards2d: Array = []    # {node, vel, spin, flip, flip_rate, grow, delay, life, age}
var _shards3d: Array = []    # {node, vel, spin, landed, age, life}
var _cells: Array = []       # PackedVector2Array per shard (canvas px)
var _cells_task: int = -1
var _cells_size: Vector2 = Vector2.ZERO
var _cells_count: int = 0
var _shake_cam: Camera3D
var _shake: float = 0.0
var _t: float = 0.0
var _rng := RandomNumberGenerator.new()

func setup(owner_car: Node3D, rumble_len: float) -> void:
	car = owner_car
	name = "ShatterFX"
	_rng.randomize()
	layer = CanvasLayer.new()
	layer.name = "MirrorGlassLayer"
	layer.layer = 5 # over the 3D view, under the car HUD (6) and the health / chips HUD (20)
	add_child(layer)
	crack_rect = ColorRect.new()
	crack_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	crack_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crack_mat = ShaderMaterial.new()
	crack_mat.shader = load(CRACK_SHADER)
	crack_rect.material = crack_mat
	layer.add_child(crack_rect)
	shard_root = Node2D.new()
	shard_root.name = "Shards"
	layer.add_child(shard_root)
	flash_rect = ColorRect.new()
	flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	layer.add_child(flash_rect)
	_push_impacts()
	_sound_rumble_len = maxf(rumble_len, 0.3)
	_sound_task = WorkerThreadPool.add_task(_build_sounds, false, "Mirror car shatter sounds")

func _exit_tree() -> void:
	for id in [_sound_task, _cells_task]:
		if id >= 0:
			WorkerThreadPool.wait_for_task_completion(id)
	_sound_task = -1
	_cells_task = -1

# ---------------------------------------------------------------- sounds (built off the main thread)

func _build_sounds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	# Rumble: low brown-noise roar swelling up, creaks and a crackle that thickens, a few tings near the end.
	var dur := _sound_rumble_len + 0.35
	var n := int(dur * RATE)
	var b := SfxSynth._filter(SfxSynth._brown(n, rng), RATE, SfxSynth.LP, 110.0, 0.9)
	var b2 := SfxSynth._filter(SfxSynth._brown(n, rng), RATE, SfxSynth.BP, 320.0, 1.2)
	for i in n:
		var t := float(i) / float(n)
		var env := pow(t, 1.6) * (1.0 - smoothstep(0.93, 1.0, t)) + 0.05
		var wob := 0.75 + 0.25 * sin(float(i) / RATE * TAU * (3.0 + t * 9.0))
		b[i] = b[i] * env * wob * 1.4 + b2[i] * env * env * 0.6
	b = SfxSynth._impulses_into(b, RATE, 0.25 * dur, 0.7 * dur, 70, 2600.0, 1.4, 0.18, rng, true)
	b = SfxSynth._impulses_into(b, RATE, 0.6 * dur, 0.38 * dur, 90, 4200.0, 2.0, 0.16, rng, false)
	for k in 3:
		b = SfxSynth._creak_into(b, RATE, dur * (0.2 + 0.25 * k), 0.5, 70.0 + 20.0 * k, 55.0, 4.0, 0.35, rng)
	for k in 5:
		var f := rng.randf_range(2600.0, 5200.0)
		b = SfxSynth._ring_into(b, RATE, dur * rng.randf_range(0.5, 0.95), 0.6, [f, f * 1.47, f * 2.31], 7.0, 0.12)
	_rumble_stream = SfxSynth.to_wav(b, RATE, false, 0.85, -15.0, 0.6)
	# Shatter: a bright crash, a deep thump, then dozens of pieces tinkling down for a second and a half.
	var sn := int(2.4 * RATE)
	var s := SfxSynth._buf(sn)
	s = SfxSynth._noise_into(s, RATE, 0.0, 0.7, SfxSynth.HP, 1800.0, 0.6, 0.0008, 7.0, 1.0, rng)
	s = SfxSynth._noise_into(s, RATE, 0.0, 0.35, SfxSynth.BP, 5200.0, 1.0, 0.0005, 12.0, 0.6, rng)
	s = SfxSynth._tone_into(s, RATE, 0.0, 0.5, 85.0, 42.0, 9.0, 0.9)
	s = SfxSynth._noise_into(s, RATE, 0.0, 0.4, SfxSynth.LP, 180.0, 0.8, 0.002, 10.0, 0.8, rng)
	s = SfxSynth._impulses_into(s, RATE, 0.02, 0.9, 160, 3600.0, 1.6, 0.35, rng, false)
	var tt := 0.04
	for k in 46:
		var f := rng.randf_range(2400.0, 8200.0)
		var amp := rng.randf_range(0.08, 0.28) * (1.0 - tt / 2.2)
		s = SfxSynth._ring_into(s, RATE, tt, rng.randf_range(0.12, 0.32), [f, f * rng.randf_range(1.35, 1.6)], rng.randf_range(10.0, 22.0), amp)
		tt += rng.randf_range(0.005, 0.06) * (1.0 + tt * 1.4)
		if tt > 2.1:
			break
	_shatter_stream = SfxSynth.to_wav(s, RATE, false, 0.89, -13.0, 0.5)
	# Per-attack crack: sharp snap and a short glassy ring.
	for k in 3:
		var c := SfxSynth._buf(int(0.6 * RATE))
		c = SfxSynth._noise_into(c, RATE, 0.0, 0.05, SfxSynth.HP, 2800.0, 0.7, 0.0003, 80.0, 0.9, rng)
		var f2 := rng.randf_range(3000.0, 4600.0)
		c = SfxSynth._ring_into(c, RATE, 0.0, 0.5, [f2, f2 * 1.42, f2 * 2.1], 9.0, 0.22)
		c = SfxSynth._impulses_into(c, RATE, 0.01, 0.18, 12, 3800.0, 2.0, 0.14, rng)
		_crack_streams.append(SfxSynth.to_wav(c, RATE, false, 0.89, -18.0, 0.3))

func _sounds_ready() -> bool:
	if _sound_task < 0:
		return true
	if WorkerThreadPool.is_task_completed(_sound_task):
		WorkerThreadPool.wait_for_task_completion(_sound_task)
		_sound_task = -1
		return true
	return false

func _play(stream: AudioStream, volume_linear: float, pitch: float = 1.0) -> AudioStreamPlayer:
	if stream == null or volume_linear <= 0.0001 or not is_inside_tree():
		return null
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	p.volume_db = linear_to_db(volume_linear)
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	return p

# ---------------------------------------------------------------- cracks

func _push_impacts() -> void:
	var arr := PackedVector4Array()
	for i in MAX_IMPACTS:
		if i < _impacts.size():
			var v: Vector4 = _impacts[i]
			arr.append(Vector4(v.x, v.y, float(_impact_base_r[i]) * (1.0 + _stress * 1.6), v.w))
		else:
			arr.append(Vector4(0.0, 0.0, 0.0, 0.0))
	crack_mat.set_shader_parameter("impacts", arr)
	crack_mat.set_shader_parameter("impact_count", mini(_impacts.size(), MAX_IMPACTS))
	crack_mat.set_shader_parameter("stress", maxf(_stress, _growth * 0.5))
	var vs := car.get_viewport().get_visible_rect().size if car != null and car.is_inside_tree() else Vector2(16.0, 9.0)
	crack_mat.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))

## One attack landed on the illusion: a new impact star, bigger as the count rises, and a glassy crack.
func add_impact(count: int, required: int, volume: float) -> void:
	# One crack that builds up: the first hit starts a star in the middle of the view, every hit after it makes that star
	# reach further, branches a new star off its tips and spreads the web of long cracks a little more.
	var prog := clampf(float(count) / float(maxi(required, 1)), 0.0, 1.0)
	_growth = prog
	if _impacts.is_empty():
		_impacts.append(Vector4(0.5, 0.47, 0.0, _rng.randf()))
		_impact_base_r.append(0.1)
	_impact_base_r[0] = 0.1 + 0.32 * prog
	if count > 1 and _impacts.size() < MAX_IMPACTS:
		var ang := _rng.randf() * TAU
		var reach: float = float(_impact_base_r[0]) * _rng.randf_range(0.55, 0.9)
		var c := Vector2(0.5, 0.47) + Vector2(cos(ang) * reach * 0.6, sin(ang) * reach)
		_impacts.append(Vector4(c.x, c.y, 0.0, _rng.randf()))
		_impact_base_r.append(0.05 + 0.1 * prog)
	_push_impacts()
	if _sounds_ready() and not _crack_streams.is_empty():
		_play(_crack_streams[_rng.randi() % _crack_streams.size()], volume * (0.55 + 0.45 * prog), _rng.randf_range(0.92, 1.1))
	# A small kick of the view per crack.
	_shake = maxf(_shake, 0.04 + 0.05 * prog)

# ---------------------------------------------------------------- rumble

func start_rumble(cam: Camera3D, volume: float) -> void:
	_shake_cam = cam
	if not _sounds_ready() and _sound_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_sound_task)
		_sound_task = -1
	_play(_rumble_stream, volume)

func set_stress(v: float) -> void:
	_stress = clampf(v, 0.0, 1.0)
	_push_impacts()

func _process(delta: float) -> void:
	_t += delta
	_update_shake(delta)
	_update_shards2d(delta)
	_update_shards3d(delta)

func _update_shake(delta: float) -> void:
	if _shake_cam == null or not is_instance_valid(_shake_cam):
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		if cam == null:
			return
		_shake_cam = cam
	var amp := _shake + 0.17 * _stress * _stress
	_shake = maxf(_shake - delta * 0.25, 0.0)
	if amp <= 0.0005:
		_shake_cam.h_offset = 0.0
		_shake_cam.v_offset = 0.0
		return
	_shake_cam.h_offset = (sin(_t * 47.0) * 0.6 + sin(_t * 23.0 + 1.7) * 0.4) * amp
	_shake_cam.v_offset = (sin(_t * 39.0 + 0.6) * 0.6 + sin(_t * 61.0) * 0.4) * amp

func stop_shake() -> void:
	_shake = 0.0
	_stress = 0.0
	if _shake_cam != null and is_instance_valid(_shake_cam):
		_shake_cam.h_offset = 0.0
		_shake_cam.v_offset = 0.0

# ---------------------------------------------------------------- Voronoi shards (computed off the main thread)

## Starts cutting the screen into `count` shards (done while the car rumbles).
func prepare_shards(count: int) -> void:
	_cells_size = car.get_viewport().get_visible_rect().size
	_cells_count = clampi(count, 8, 600)
	_cells_task = WorkerThreadPool.add_task(_build_cells, false, "Mirror car shards")

func _build_cells() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var w := _cells_size.x
	var h := _cells_size.y
	var c := Vector2(w, h) * 0.5
	var sites := PackedVector2Array()
	for i in _cells_count:
		if i < _cells_count * 0.45:
			# Denser, smaller pieces round the centre where the blows landed.
			var ang := rng.randf() * TAU
			var r := pow(rng.randf(), 1.6) * h * 0.42
			sites.append(c + Vector2(cos(ang), sin(ang)) * r)
		else:
			sites.append(Vector2(rng.randf() * w, rng.randf() * h))
	var rect := PackedVector2Array([Vector2(-2, -2), Vector2(w + 2, -2), Vector2(w + 2, h + 2), Vector2(-2, h + 2)])
	var out: Array = []
	for i in sites.size():
		var si := sites[i]
		var near: Array = []
		for j in sites.size():
			if j != i:
				near.append([si.distance_squared_to(sites[j]), j])
		near.sort_custom(func(a, b): return a[0] < b[0])
		var poly := rect
		for k in mini(near.size(), 26):
			var sj := sites[int(near[k][1])]
			poly = _clip_half(poly, (si + sj) * 0.5, sj - si)
			if poly.size() < 3:
				break
		if poly.size() >= 3:
			out.append(poly)
	_cells = out

## Keeps the part of `poly` on the side of the line through `mid` facing away from `nrm`.
static func _clip_half(poly: PackedVector2Array, mid: Vector2, nrm: Vector2) -> PackedVector2Array:
	var res := PackedVector2Array()
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var da := (a - mid).dot(nrm)
		var db := (b - mid).dot(nrm)
		if da <= 0.0:
			res.append(a)
		if (da <= 0.0) != (db <= 0.0):
			res.append(a + (b - a) * (da / (da - db)))
	return res

## Grabs the current frame without the HUD (all other canvas layers hidden for that one frame), with the cracks on it.
func capture_view() -> Texture2D:
	var hidden: Array[CanvasLayer] = []
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var cl := n as CanvasLayer
		if cl != layer and cl.visible:
			cl.visible = false
			hidden.append(cl)
	await RenderingServer.frame_post_draw
	var img: Image = null
	var vt := get_viewport().get_texture()
	if vt != null:
		img = vt.get_image()
	for cl in hidden:
		if is_instance_valid(cl):
			cl.visible = true
	if img == null or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)

## The frame breaks: the shards (captured picture) cover the screen exactly, then fall away from the centre outwards.
func shatter(tex: Texture2D, shard_gravity: float, volume: float) -> void:
	if _cells_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_cells_task)
		_cells_task = -1
	if not _sounds_ready() and _sound_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_sound_task)
		_sound_task = -1
	crack_rect.visible = false
	stop_shake()
	_play(_shatter_stream, volume)
	var vs := car.get_viewport().get_visible_rect().size
	var tex_scale := Vector2.ONE
	if tex != null:
		tex_scale = Vector2(tex.get_width(), tex.get_height()) / vs
	var centre := vs * 0.5
	var g_px := shard_gravity * vs.y / 7.0
	for poly in _cells:
		var pts: PackedVector2Array = poly
		var cen := Vector2.ZERO
		for p in pts:
			cen += p
		cen /= float(pts.size())
		var local := PackedVector2Array()
		var uv := PackedVector2Array()
		for p in pts:
			local.append(p - cen)
			uv.append(p * tex_scale)
		var node := Node2D.new()
		node.position = cen
		shard_root.add_child(node)
		var pg := Polygon2D.new()
		pg.polygon = local
		if tex != null:
			pg.texture = tex
			pg.uv = uv
		else:
			pg.color = Color(0.7, 0.85, 1.0, 0.8)
		node.add_child(pg)
		var edge := Line2D.new()
		var loop := local.duplicate()
		loop.append(local[0])
		edge.points = loop
		edge.width = 1.6
		edge.default_color = Color(0.92, 0.97, 1.0, 0.75)
		edge.joint_mode = Line2D.LINE_JOINT_SHARP
		node.add_child(edge)
		var off := cen - centre
		var dist := off.length() / (vs.y * 0.5)
		var out_dir := off.normalized() if off.length() > 1.0 else Vector2.UP
		var toward := _rng.randf() < 0.22
		_shards2d.append({
			"node": node,
			"vel": out_dir * _rng.randf_range(60.0, 340.0) * (0.6 + dist) + Vector2(_rng.randf_range(-60.0, 60.0), _rng.randf_range(-260.0, -40.0)),
			"spin": _rng.randf_range(-4.0, 4.0),
			"flip": 0.0,
			"flip_rate": _rng.randf_range(-7.0, 7.0),
			"grow": _rng.randf_range(1.2, 2.6) if toward else _rng.randf_range(-0.35, 0.05),
			"delay": 0.06 + dist * 0.16 + _rng.randf_range(0.0, 0.05),
			"life": _rng.randf_range(0.7, 1.0) if toward else _rng.randf_range(1.1, 1.7),
			"age": 0.0,
			"g": g_px,
		})
	flash_rect.color = Color(1.0, 1.0, 1.0, 0.55)
	create_tween().tween_property(flash_rect, "color:a", 0.0, 0.35)

func _update_shards2d(delta: float) -> void:
	for i in range(_shards2d.size() - 1, -1, -1):
		var d: Dictionary = _shards2d[i]
		var node: Node2D = d["node"]
		d["age"] = float(d["age"]) + delta
		var t := float(d["age"]) - float(d["delay"])
		if t < 0.0:
			continue
		var v: Vector2 = d["vel"]
		v.y += float(d["g"]) * delta
		d["vel"] = v
		node.position += v * delta
		node.rotation += float(d["spin"]) * delta
		d["flip"] = float(d["flip"]) + float(d["flip_rate"]) * delta
		var s := maxf(1.0 + float(d["grow"]) * t, 0.05)
		node.scale = Vector2(cos(float(d["flip"])) * s, s)
		var life: float = d["life"]
		node.modulate.a = 1.0 - smoothstep(life * 0.6, life, t)
		if t >= life:
			node.queue_free()
			_shards2d.remove_at(i)

# ---------------------------------------------------------------- 3D glass rain inside the revealed car

func rain_glass(parent: Node3D, centre: Vector3, area: Vector2, top_y: float, count: int, shard_gravity: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.95, 1.0, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.metallic = 0.7
	mat.roughness = 0.04
	mat.emission_enabled = true
	mat.emission = Color(0.6, 0.85, 1.0)
	mat.emission_energy_multiplier = 0.35
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in count:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var sz := _rng.randf_range(0.04, 0.16)
		var pts := [Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), 0.0) * sz,
			Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), 0.0) * sz,
			Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), 0.0) * sz]
		for p in pts:
			st.set_normal(Vector3(0, 0, 1))
			st.add_vertex(p)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		mi.global_position = centre + Vector3(_rng.randf_range(-area.x, area.x), top_y - _rng.randf_range(0.0, 0.6), _rng.randf_range(-area.y, area.y))
		mi.rotation = Vector3(_rng.randf() * TAU, _rng.randf() * TAU, _rng.randf() * TAU)
		_shards3d.append({"node": mi, "vel": Vector3(_rng.randf_range(-0.8, 0.8), _rng.randf_range(-1.5, 0.5), _rng.randf_range(-0.8, 0.8)),
			"spin": Vector3(_rng.randf_range(-9, 9), _rng.randf_range(-9, 9), _rng.randf_range(-9, 9)), "landed": false,
			"age": -_rng.randf_range(0.0, 0.45), "life": _rng.randf_range(2.6, 4.0), "g": shard_gravity, "mat": mat})

func _update_shards3d(delta: float) -> void:
	for i in range(_shards3d.size() - 1, -1, -1):
		var d: Dictionary = _shards3d[i]
		var mi: MeshInstance3D = d["node"]
		if not is_instance_valid(mi):
			_shards3d.remove_at(i)
			continue
		d["age"] = float(d["age"]) + delta
		var age: float = d["age"]
		if age < 0.0:
			mi.visible = false
			continue
		mi.visible = true
		if not bool(d["landed"]):
			var v: Vector3 = d["vel"]
			v.y -= float(d["g"]) * delta
			d["vel"] = v
			mi.position += v * delta
			mi.rotation += (d["spin"] as Vector3) * delta
			if mi.global_position.y <= 0.012:
				var p := mi.global_position
				p.y = 0.012
				mi.global_position = p
				if absf(v.y) > 2.5:
					d["vel"] = Vector3(v.x * 0.4, -v.y * 0.25, v.z * 0.4)
					d["spin"] = (d["spin"] as Vector3) * 0.3
				else:
					d["landed"] = true
					mi.rotation = Vector3(PI * 0.5, mi.rotation.y, 0.0)
		var life: float = d["life"]
		if age > life * 0.7:
			mi.transparency = smoothstep(life * 0.7, life, age)
		if age >= life:
			mi.queue_free()
			_shards3d.remove_at(i)
