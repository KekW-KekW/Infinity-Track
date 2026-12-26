extends Node3D
## Lord of Snow cinematics (Dec 20, frost_car_1). One child node of the car that owns:
##   * the ENTRANCE cutscene: when the last guard falls the camera pushes in on the frozen throne, the ice bursts off, he rises,
##     walks down the dais and roars under a name card (letterbox, HUD hidden, skip with Space / Enter / Escape);
##   * PHASE 2 at half health: he slams the halberd down, every arched window shatters and the blizzard blows through the hall;
##   * the arena change that follows: ceiling icicles that glint, creak and shed snow before they drop, and the frost patches
##     they leave on the deck (slow while you stand in them);
##   * extra hall dressing: rimed braziers with cold flames (snuffed by the blizzard) and icicle clusters under the vault ribs.
## His moves, damage, health, rewards and the EXIT flow are untouched. Every tunable below is mirrored by an export of the same
## name on frost_car_1.gd (groups "Cinematics" and "Blizzard Phase"), which pushes its values in before setup().

const Kit := preload("res://scripts/lost_city_meshes.gd")
const Mats := preload("res://scripts/broken_car_materials.gd")
const Look := preload("res://scripts/frozen_look.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const CheatState := preload("res://scripts/cheats.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"
const TUNABLES: PackedStringArray = ["intro_cinematic_enabled", "intro_wake_delay", "intro_max_duration", "intro_title", "intro_subtitle",
		"cutscene_letterbox_height", "phase2_enabled", "phase2_cutscene_duration", "phase2_banner", "blizzard_fog_density",
		"blizzard_snow_amount", "blizzard_wind_speed", "blizzard_wind_volume_db", "icicle_hazards_enabled", "icicle_interval",
		"icicle_volley", "icicle_warn_time", "icicle_fall_time", "icicle_radius", "icicle_damage_fraction", "icicle_chill_stacks",
		"frost_patches_enabled", "frost_patch_radius", "frost_patch_lifetime", "frost_patch_max", "frost_patch_slow_multiplier",
		"hall_dressing_enabled", "brazier_light_energy"]

var intro_cinematic_enabled: bool = true
var intro_wake_delay: float = 2.2
var intro_max_duration: float = 16.0
var intro_title: String = "THE LORD OF SNOW"
var intro_subtitle: String = "SOVEREIGN OF THE FROZEN THRONE"
var cutscene_letterbox_height: float = 86.0
var phase2_enabled: bool = true
var phase2_cutscene_duration: float = 5.4
var phase2_banner: String = "THE BLIZZARD BREAKS IN"
var blizzard_fog_density: float = 0.03
var blizzard_snow_amount: int = 700
var blizzard_wind_speed: float = 13.0
var blizzard_wind_volume_db: float = -13.0
var icicle_hazards_enabled: bool = true
var icicle_interval: float = 2.8
var icicle_volley: int = 2
var icicle_warn_time: float = 1.15
var icicle_fall_time: float = 0.42
var icicle_radius: float = 1.35
var icicle_damage_fraction: float = 0.08
var icicle_chill_stacks: int = 1
var frost_patches_enabled: bool = true
var frost_patch_radius: float = 2.1
var frost_patch_lifetime: float = 10.0
var frost_patch_max: int = 6
var frost_patch_slow_multiplier: float = 0.6
var hall_dressing_enabled: bool = true
var brazier_light_energy: float = 1.6

## True while a cutscene owns the camera (the car blocks the blade while it is).
var active: bool = false
var phase2_started: bool = false

var car: Node3D
var player: CharacterBody3D
var boss: Node3D
var room: Node3D
var font: Font

var _kind: String = ""
var _t: float = 0.0
var _flags: Dictionary = {}
var _cam: Camera3D
var _from: Transform3D
var _from_fov: float = 60.0
var _shake: float = 0.0
var _layer: CanvasLayer
var _bar_top: ColorRect
var _bar_bottom: ColorRect
var _card: Control
var _card_tween: Tween
var _p2_hit: float = 1.4
var _p2_dir: Vector3 = Vector3(1.0, 0.0, 0.0)
var _hw: float = 8.0
var _wall_h: float = 5.0
var _throne: Vector3 = Vector3(-6.0, 0.9, -10.5)
var _descend: Vector3 = Vector3(-2.3, 0.0, -10.5)
var _scale: float = 4.2
var _windows: Array = [] # {s, zc, r, ys, yc}
var _teeth: MeshInstance3D
var _sill_snow: MeshInstance3D
var _env: Environment
var _fog_base: float = 0.011
var _fog_col_base: Color = Color(0.5, 0.66, 0.85)
var _storm: CPUParticles3D
var _gusts: Array[CPUParticles3D] = []
var _storm_k: float = 0.0
var _storm_goal: float = 0.0
var _wind: AudioStreamPlayer
var _sfx_player: AudioStreamPlayer
var _snd: Dictionary = {}
var _braziers: Array = [] # {light, flame, smoke, base}
var _hazards_on: bool = false
var _icicle_clock: float = 0.0
var _icicles: Array = []
var _patches: Array = []
var _icicle_mesh: ArrayMesh
var _glint_mat: StandardMaterial3D
var _patch_shader: Shader
var _time: float = 0.0
var _shattered: bool = false

# ---------------------------------------------------------------- setup

func setup(car_node: Node3D) -> void:
	car = car_node
	player = car.get("player") as CharacterBody3D
	boss = car.get("boss") as Node3D
	room = car.get("room") as Node3D
	if ResourceLoader.exists(FONT_PATH):
		font = load(FONT_PATH) as Font
	if room != null:
		_hw = float(room.get("half_width"))
		_wall_h = float(room.get("wall_h"))
		_throne = room.get("throne_pos")
		_descend = room.get("descend_to")
		_scale = float(room.get("throne_scale"))
		for c in room.get_children():
			if c is WorldEnvironment:
				_env = (c as WorldEnvironment).environment
		if _env != null:
			_fog_base = _env.fog_density
			_fog_col_base = _env.fog_light_color
	_list_windows()
	_build_overlay()
	_make_sounds()
	if room != null:
		_build_window_wreck()
		if hall_dressing_enabled:
			_build_dressing()
	if boss != null:
		boss.connect("half_health", _on_half_health)
		boss.connect("defeated", _on_boss_defeated)
		boss.connect("shake", _on_boss_shake)

func _mat(key: String) -> Material:
	var d: Dictionary = room.get("_mats")
	return d.get(key) as Material

func _arch_y(x: float) -> float:
	return float(room.call("_arch_y", x)) if room != null else 7.0

## Same bay rule as frost_throne_room.gd _side_wall: which bays hold a window and how big it is.
func _list_windows() -> void:
	_windows.clear()
	if room == null:
		return
	var ribs: Array = room.get_script().get_script_constant_map().get("RIBS", [])
	var edges: Array[float] = [float(room.get("z_max"))]
	for z: float in ribs:
		edges.append(z)
	edges.append(float(room.get("z_min")))
	var exit_z := float(room.get("exit_z"))
	for s: float in [1.0, -1.0]:
		for i in edges.size() - 1:
			var zc := (edges[i] + edges[i + 1]) * 0.5
			if not (i >= 2 and i <= ribs.size() - 1 and zc > exit_z + 1.0):
				continue
			var great := s < 0.0 and absf(zc - _throne.z) < 1.0
			var r := 1.8 if great else 1.3
			_windows.append({"s": s, "zc": zc, "r": r, "ys": 1.15 if great else 1.25, "yc": _wall_h - 0.5 - r})

func _win_center(w: Dictionary) -> Vector3:
	return Vector3(float(w["s"]) * (_hw + 0.2), (float(w["ys"]) + float(w["yc"]) + float(w["r"])) * 0.5, float(w["zc"]))

# ---------------------------------------------------------------- overlay (letterbox + name card)

func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "FrostCinematicLayer"
	_layer.layer = 7
	add_child(_layer)
	_bar_top = ColorRect.new()
	_bar_top.color = Color(0.0, 0.0, 0.0, 1.0)
	_bar_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_bar_top.offset_bottom = 0.0
	_bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_bar_top)
	_bar_bottom = ColorRect.new()
	_bar_bottom.color = Color(0.0, 0.0, 0.0, 1.0)
	_bar_bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bar_bottom.offset_top = 0.0
	_bar_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_bar_bottom)
	_card = Control.new()
	_card.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_card.offset_left = -520.0
	_card.offset_right = 520.0
	_card.offset_top = -250.0
	_card.offset_bottom = -110.0
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.modulate.a = 0.0
	_layer.add_child(_card)
	var title := _label(CheatState.display_name(intro_title), 58, Color(0.86, 0.96, 1.0), Color(0.03, 0.1, 0.22), 10)
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_bottom = 74.0
	_card.add_child(title)
	for e: float in [-1.0, 1.0]:
		var rule := ColorRect.new()
		rule.color = Color(0.55, 0.92, 1.0, 0.85)
		rule.set_anchors_preset(Control.PRESET_CENTER_TOP)
		rule.offset_left = -230.0 if e < 0.0 else 14.0
		rule.offset_right = -14.0 if e < 0.0 else 230.0
		rule.offset_top = 82.0
		rule.offset_bottom = 84.0
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card.add_child(rule)
	var gem := ColorRect.new()
	gem.color = Color(0.8, 0.97, 1.0)
	gem.set_anchors_preset(Control.PRESET_CENTER_TOP)
	gem.offset_left = -5.0
	gem.offset_right = 5.0
	gem.offset_top = 78.0
	gem.offset_bottom = 88.0
	gem.rotation = PI * 0.25
	gem.pivot_offset = Vector2(5.0, 5.0)
	gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(gem)
	var sub := _label(intro_subtitle, 22, Color(0.55, 0.9, 1.0), Color(0.02, 0.06, 0.14), 6)
	sub.set_anchors_preset(Control.PRESET_TOP_WIDE)
	sub.offset_top = 94.0
	sub.offset_bottom = 128.0
	_card.add_child(sub)

func _label(text: String, size: int, col: Color, outline: Color, outline_px: int) -> Label:
	var l := Label.new()
	l.text = text
	if font != null:
		l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", outline)
	l.add_theme_constant_override("outline_size", outline_px)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _set_letterbox(on: bool) -> void:
	var h := cutscene_letterbox_height if on else 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_bar_top, "offset_bottom", h, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_bar_bottom, "offset_top", -h, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _show_card(hold: float) -> void:
	if _card_tween != null and _card_tween.is_valid():
		_card_tween.kill()
	_card_tween = create_tween()
	_card_tween.tween_property(_card, "modulate:a", 1.0, 0.7)
	_card_tween.tween_interval(hold)
	_card_tween.tween_property(_card, "modulate:a", 0.0, 0.8)

func _set_hud(on: bool) -> void:
	var h := car.get("hud") as CanvasLayer
	if h != null:
		h.visible = on
	var hh := car.get_node_or_null("HealthHUD")
	if hh is CanvasLayer:
		(hh as CanvasLayer).visible = on

# ---------------------------------------------------------------- cutscene plumbing

func _boss_ok() -> bool:
	return boss != null and is_instance_valid(boss) and bool(boss.get("alive"))

func _can_play() -> bool:
	return car != null and player != null and not PlayerHealth.is_dead and not bool(car.get("is_exiting")) and _boss_ok()

## Called by the car as he starts to wake. Returns how long the car should hold his wake-up back so the camera can
## push in on the sealed throne first (0 when no cutscene plays).
func start_intro() -> float:
	if not intro_cinematic_enabled or active or not _can_play():
		return 0.0
	_begin("intro")
	return maxf(intro_wake_delay, 0.0)

func _begin(kind: String) -> void:
	active = true
	_kind = kind
	_t = 0.0
	_flags.clear()
	_set_hud(false)
	_set_letterbox(true)
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	player.velocity = Vector3.ZERO
	var pcam := player.get("player_camera") as Camera3D
	_cam = Camera3D.new()
	_cam.name = "FrostCutsceneCam"
	add_child(_cam)
	if pcam != null:
		_cam.global_transform = pcam.global_transform
		_cam.fov = pcam.fov
	_from = _cam.global_transform
	_from_fov = _cam.fov
	_cam.make_current()

func _finish() -> void:
	if not active:
		return
	var kind := _kind
	active = false
	_kind = ""
	_set_hud(true)
	_set_letterbox(false)
	var pcam := player.get("player_camera") as Camera3D if player != null else null
	if pcam != null:
		pcam.make_current()
	if _cam != null:
		_cam.queue_free()
		_cam = null
	if player != null and player.has_method("set_controls_enabled") and not PlayerHealth.is_dead and not bool(car.get("is_exiting")):
		player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	if kind == "phase2":
		_enter_phase2_state()
		if _boss_ok():
			boss.call("cinematic_end")
			car.call("_show_banner", phase2_banner)

func _unhandled_input(event: InputEvent) -> void:
	if not active or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_SPACE or key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_finish()

func _look(eye: Vector3, target: Vector3, fov: float, blend: float = 1.0) -> void:
	if _cam == null:
		return
	var sh := Vector3.ZERO
	if _shake > 0.001:
		sh = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake
	var dir := (target + sh * 0.5) - (eye + sh)
	if dir.length_squared() < 0.0001 or absf(dir.normalized().y) > 0.995:
		return
	var xf := Transform3D(Basis.looking_at(dir, Vector3.UP), eye + sh)
	if blend < 1.0:
		xf = _from.interpolate_with(xf, blend)
		fov = lerpf(_from_fov, fov, blend)
	_cam.global_transform = xf
	_cam.fov = fov

func _on_boss_shake(strength: float) -> void:
	if active:
		_shake = maxf(_shake, strength * 0.09)

func _once(key: String) -> bool:
	if _flags.has(key):
		return false
	_flags[key] = true
	return true

func _process(delta: float) -> void:
	_time += delta
	_shake = move_toward(_shake, 0.0, delta * 0.3)
	if active:
		if not _can_play():
			_finish()
		else:
			_t += delta
			if _kind == "intro":
				_intro_step()
			else:
				_phase2_step()
	_update_storm(delta)
	_update_braziers()
	_update_icicles(delta)
	_update_patches(delta)

# ---------------------------------------------------------------- entrance

## Shots follow his own wake states (frost_boss.gd): sealed / cracking -> rising -> walking down the dais -> roar.
func _intro_step() -> void:
	var st := int(boss.get("state"))
	var bp := boss.global_position
	var u := _scale / 4.2
	var head := bp + Vector3(0.0, 3.35 * u, 0.0)
	if st <= 1:
		# Push in on the frozen throne from the hall floor.
		var k := smoothstep(0.0, intro_wake_delay + 1.4, _t)
		var eye := Vector3(_throne.x + 11.5, 1.5, _throne.z + 3.4).lerp(Vector3(_throne.x + 7.4, 2.0, _throne.z + 1.3), k)
		_look(eye, _throne + Vector3(0.0, 1.75 * u, 0.0), lerpf(58.0, 46.0, k), smoothstep(0.0, 1.0, _t))
	elif st == 2:
		if _once("rise"):
			_flags["rise_t"] = _t
		var k := clampf((_t - float(_flags["rise_t"])) / 3.5, 0.0, 1.0)
		var eye := Vector3(_throne.x + 7.2, 0.55 + 0.5 * k, _throne.z + 3.4 - 0.6 * k)
		_look(eye, bp.lerp(head, 0.62), 52.0)
	elif st == 3:
		if _once("walk"):
			_flags["walk_t"] = _t
		var k := clampf((_t - float(_flags["walk_t"])) / 4.0, 0.0, 1.0)
		var eye := Vector3(_descend.x + 6.4 - 0.6 * k, 0.9, _descend.z - 2.6)
		_look(eye, bp + Vector3(0.0, 2.2 * u, 0.0), 54.0)
	elif st == 4:
		if _once("roar"):
			_flags["roar_t"] = _t
			_show_card(2.0)
		var k := clampf((_t - float(_flags["roar_t"])) / 3.0, 0.0, 1.0)
		var eye := Vector3(_descend.x + 6.6 + 1.3 * k, 1.0 + 0.25 * k, _descend.z + 1.7)
		_look(eye, bp + Vector3(0.0, 2.75 * u, 0.0), lerpf(56.0, 64.0, k))
	else:
		_finish()
		return
	if _t >= intro_max_duration:
		_finish()

# ---------------------------------------------------------------- phase 2 cutscene

func _on_half_health() -> void:
	if not phase2_enabled or phase2_started:
		return
	phase2_started = true
	if active or not _can_play():
		# No clean moment for a cutscene (dead, leaving, or the entrance is still on screen): change the hall without one.
		_shatter_windows()
		_enter_phase2_state()
		return
	_begin("phase2")
	var bp := boss.global_position
	var to_mid := Vector3(1.0, 0.0, -6.0) - Vector3(bp.x, 0.0, bp.z)
	_p2_dir = to_mid.normalized() if to_mid.length() > 1.5 else Vector3(1.0, 0.0, 0.0)
	var hit := float(boss.call("cinematic_begin", &"slam", 1.0))
	_p2_hit = clampf(hit, 0.7, 2.6)
	create_tween().tween_property(boss, "rotation:y", _near_angle(boss.rotation.y, atan2(_p2_dir.x, _p2_dir.z)), 0.35)

func _near_angle(from: float, to: float) -> float:
	return from + wrapf(to - from, -PI, PI)

func _clamp_eye(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, -_hw + 1.0, _hw - 1.0), p.y, clampf(p.z, -26.5, 11.6))

func _phase2_step() -> void:
	var bp := boss.global_position
	var u := _scale / 4.2
	var side := Vector3(-_p2_dir.z, 0.0, _p2_dir.x)
	if _t < _p2_hit + 0.12:
		# Low and close as the halberd comes up.
		var k := clampf(_t / _p2_hit, 0.0, 1.0)
		var eye := _clamp_eye(bp + _p2_dir * lerpf(8.4, 7.2, k) + side * 2.0 + Vector3(0.0, 1.2, 0.0))
		_look(eye, bp + Vector3(0.0, 2.5 * u, 0.0), lerpf(60.0, 54.0, k), smoothstep(0.0, 0.7, _t))
	else:
		if _once("slam"):
			_flags["slam_t"] = _t
			_shake = 0.22
			car.call("_add_shake", 1.0)
			boss.call("_frost_ring", bp, 15.0, false)
			boss.call("_sfx_impact", "hit", 4.0)
			Look.burst(car, bp + Vector3(0.0, 0.4, 0.0), true)
			_shatter_windows()
		var since := _t - float(_flags["slam_t"])
		if since > 0.75 and _once("roar"):
			boss.call("cinematic_play", &"roar", 1.0)
			boss.call("_sfx", "roar", 4.0)
			_shake = maxf(_shake, 0.1)
		var k := clampf(since / maxf(phase2_cutscene_duration - _p2_hit, 0.5), 0.0, 1.0)
		var eye := _clamp_eye(bp + _p2_dir * lerpf(8.2, 10.0, k) - side * 1.2 + Vector3(0.0, lerpf(2.6, 3.4, k), 0.0))
		_look(eye, bp + Vector3(0.0, 2.6 * u, 0.0), lerpf(66.0, 72.0, k))
	if _t >= phase2_cutscene_duration:
		_finish()

func _on_boss_defeated(_b: Node3D) -> void:
	if active:
		_finish()
	_hazards_on = false
	for d: Dictionary in _icicles:
		if is_instance_valid(d["node"]):
			(d["node"] as Node).queue_free()
	_icicles.clear()
	for p: Dictionary in _patches:
		p["life"] = minf(float(p["life"]), 1.0) if not bool(p["forever"]) else 1.0
		p["forever"] = false
	if phase2_started:
		_storm_goal = 0.35 # the storm eases once he falls

# ---------------------------------------------------------------- windows

## Jagged teeth of frosted glass left in every frame plus the snow the storm heaps on the sills: built hidden, shown on the shatter.
func _build_window_wreck() -> void:
	var m := Kit.new(911)
	var rng := RandomNumberGenerator.new()
	rng.seed = 912
	for w: Dictionary in _windows:
		var s := float(w["s"])
		var zc := float(w["zc"])
		var r := float(w["r"])
		var ys := float(w["ys"])
		var yc := float(w["yc"])
		var x := s * (_hw + 0.5 * 0.55 + 0.012)
		var mid := Vector2(zc, (ys + yc + r) * 0.5)
		var outline := PackedVector2Array([Vector2(zc - r, ys), Vector2(zc + r, ys)])
		for k in 13:
			var a := PI * float(k) / 12.0
			outline.append(Vector2(zc + r * cos(a), yc + r * sin(a)))
		m.area("glass")
		m.use("glass", Color(0.0, 1.0, 1.0, 1.0))
		var n := outline.size()
		for k in n:
			var p := outline[k]
			var q := outline[(k + 1) % n]
			var cuts := maxi(int(p.distance_to(q) / 0.22), 1)
			for c in cuts:
				if rng.randf() < 0.22:
					continue
				var a := p.lerp(q, float(c) / float(cuts))
				var b := p.lerp(q, float(c + 1) / float(cuts))
				var e := (a + b) * 0.5
				var tip := e.lerp(mid, rng.randf_range(0.1, 0.42)) + Vector2(rng.randf_range(-0.07, 0.07), rng.randf_range(-0.07, 0.07))
				var va := Vector3(x, a.y, a.x)
				var vb := Vector3(x, b.y, b.x)
				var vt := Vector3(x + s * rng.randf_range(-0.03, 0.03), tip.y, tip.x)
				m.tri(va, vb, vt)
				m.tri(vb, va, vt)
		# Wind-packed snow spilling over the sill and down the wall.
		m.area("snow")
		m.use("snow")
		m.push(Transform3D(Basis.from_scale(Vector3(0.55, 0.28, r * 0.9)), Vector3(s * (_hw - 0.1), ys - 0.02, zc)))
		m.lathe(PackedVector2Array([Vector2(1.0, -0.1), Vector2(0.9, 0.2), Vector2(0.6, 0.62), Vector2(0.0, 1.0)]), 12, true)
		m.pop()
		m.push(Transform3D(Basis.from_scale(Vector3(0.95, 0.42, r * 1.25)), Vector3(s * (_hw - 0.5), 0.0, zc + rng.randf_range(-0.3, 0.3))))
		m.lathe(PackedVector2Array([Vector2(1.0, -0.05), Vector2(0.9, 0.14), Vector2(0.66, 0.5), Vector2(0.34, 0.84), Vector2(0.0, 1.0)]), 14, true)
		m.pop()
	_teeth = MeshInstance3D.new()
	_teeth.name = "BrokenWindowGlass"
	_teeth.mesh = m.commit("glass", {"glass": _mat("glass")})
	_teeth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_teeth.visible = false
	room.add_child(_teeth)
	_sill_snow = MeshInstance3D.new()
	_sill_snow.name = "BlizzardSnow"
	_sill_snow.mesh = m.commit("snow", {"snow": _mat("snow")})
	_sill_snow.visible = false
	room.add_child(_sill_snow)

func _glass_node() -> MeshInstance3D:
	return room.get_node_or_null("Throne" + "window_glass".capitalize()) as MeshInstance3D if room != null else null

func _shard_mesh() -> ArrayMesh:
	var m := Kit.new(5)
	m.use("ice")
	m.tri(Vector3(-0.06, -0.09, 0.0), Vector3(0.07, -0.05, 0.0), Vector3(0.0, 0.13, 0.0))
	m.tri(Vector3(0.07, -0.05, 0.0), Vector3(-0.06, -0.09, 0.0), Vector3(0.0, 0.13, 0.0))
	return m.commit("main", {"ice": Mats.ice({"glow": 0.4})})

func _shatter_windows() -> void:
	if _shattered or room == null:
		return
	_shattered = true
	phase2_started = true
	var glass := _glass_node()
	if glass != null:
		glass.visible = false
	if _teeth != null:
		_teeth.visible = true
	if _sill_snow != null:
		_sill_snow.visible = true
		_sill_snow.scale = Vector3(1.0, 0.05, 1.0)
		create_tween().tween_property(_sill_snow, "scale:y", 1.0, 6.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_play_sfx("shatter", -2.0)
	var shard := _shard_mesh()
	for w: Dictionary in _windows:
		var s := float(w["s"])
		var at := _win_center(w)
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 0.92
		p.amount = 46 if float(w["r"]) > 1.5 else 30
		p.lifetime = 1.5
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(0.05, float(w["r"]) * 0.8, float(w["r"]) * 0.8)
		p.direction = Vector3(-s, 0.15, 0.0)
		p.spread = 32.0
		p.initial_velocity_min = 4.0
		p.initial_velocity_max = 13.0
		p.gravity = Vector3(0.0, -12.0, 0.0)
		p.angular_velocity_min = -700.0
		p.angular_velocity_max = 700.0
		p.angle_max = 360.0
		p.scale_amount_min = 0.7
		p.scale_amount_max = 2.6
		p.mesh = shard
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.position = at
		add_child(p)
		p.emitting = true
		get_tree().create_timer(3.0).timeout.connect(p.queue_free)
		Look.burst(car, at - Vector3(s * 0.6, 0.0, 0.0), true)
	_storm_goal = 1.0
	_start_storm()
	for b: Dictionary in _braziers:
		b["lit"] = false
		(b["flame"] as CPUParticles3D).emitting = false
		(b["smoke"] as CPUParticles3D).emitting = true

# ---------------------------------------------------------------- blizzard

func _streak_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis in 2:
		var w := Vector3(0.028, 0.0, 0.0) if axis == 0 else Vector3(0.0, 0.0, 0.028)
		var pts := [-w + Vector3(0, -0.38, 0), w + Vector3(0, -0.38, 0), w + Vector3(0, 0.38, 0), -w + Vector3(0, 0.38, 0)]
		var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uvs[i])
			st.add_vertex(pts[i])
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = Look.puff_texture()
	mat.albedo_color = Color(0.93, 0.97, 1.0, 0.8)
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh

func _start_storm() -> void:
	if _storm != null:
		return
	var z_mid := -5.6
	_storm = CPUParticles3D.new()
	_storm.name = "Blizzard"
	_storm.amount = maxi(blizzard_snow_amount, 8)
	_storm.lifetime = (_hw * 2.0 + 2.0) / maxf(blizzard_wind_speed, 1.0)
	_storm.preprocess = 0.0
	_storm.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_storm.emission_box_extents = Vector3(0.6, 3.4, 19.5)
	_storm.position = Vector3(_hw + 0.4, 3.3, z_mid)
	_storm.direction = Vector3(-1.0, -0.1, 0.12)
	_storm.spread = 9.0
	_storm.initial_velocity_min = blizzard_wind_speed * 0.75
	_storm.initial_velocity_max = blizzard_wind_speed * 1.3
	_storm.gravity = Vector3(-2.0, -1.6, 0.6)
	_storm.set_particle_flag(CPUParticles3D.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	_storm.scale_amount_min = 0.5
	_storm.scale_amount_max = 1.4
	_storm.color_ramp = Look.fade(0.85)
	_storm.mesh = _streak_mesh()
	_storm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_storm)
	# Powder boiling in through each broken frame.
	for w: Dictionary in _windows:
		var s := float(w["s"])
		var g := CPUParticles3D.new()
		g.amount = 14 if s > 0.0 else 7
		g.lifetime = 1.5
		g.randomness = 0.4
		g.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		g.emission_box_extents = Vector3(0.1, float(w["r"]) * 0.7, float(w["r"]) * 0.7)
		g.position = _win_center(w)
		g.direction = Vector3(-s, -0.12, 0.1)
		g.spread = 22.0
		g.initial_velocity_min = 2.2 if s > 0.0 else 0.8
		g.initial_velocity_max = 6.5 if s > 0.0 else 2.2
		g.gravity = Vector3(-1.5, -0.5, 0.4)
		g.scale_amount_min = 0.9
		g.scale_amount_max = 2.6
		g.color = Color(0.9, 0.95, 1.0, 0.22)
		g.color_ramp = Look.fade(1.0)
		var qm := QuadMesh.new()
		qm.material = Look.puff_material(Color(1.0, 1.0, 1.0, 1.0))
		g.mesh = qm
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(g)
		_gusts.append(g)
	var fall := room.get_node_or_null("Snowfall") as CPUParticles3D
	if fall != null:
		fall.gravity = Vector3(-2.6, -0.7, 0.3)
	if _wind == null and DisplayServer.get_name() != "headless":
		_wind = AudioStreamPlayer.new()
		_wind.stream = _snd.get("wind")
		_wind.volume_db = -60.0
		add_child(_wind)
		_wind.play()

func _update_storm(delta: float) -> void:
	if _storm == null:
		return
	_storm_k = move_toward(_storm_k, _storm_goal, delta / 2.5)
	var gust := 0.85 + 0.15 * sin(_time * 0.9) + 0.1 * sin(_time * 2.3 + 1.0)
	if _env != null:
		_env.fog_density = lerpf(_fog_base, blizzard_fog_density, _storm_k) * lerpf(1.0, gust, 0.35)
		_env.fog_light_color = _fog_col_base.lerp(Color(0.74, 0.84, 0.96), _storm_k)
	_storm.speed_scale = lerpf(0.5, 1.0, _storm_k) * gust
	for g in _gusts:
		g.speed_scale = lerpf(0.4, 1.0, _storm_k)
	if _wind != null:
		_wind.volume_db = lerpf(-50.0, blizzard_wind_volume_db, _storm_k) + 2.5 * (gust - 0.85)

## Hazards start (after the cutscene, or at once when there was none).
func _enter_phase2_state() -> void:
	_shatter_windows()
	if _hazards_on or not _boss_ok():
		return
	_hazards_on = true
	_icicle_clock = icicle_interval * 0.55
	if frost_patches_enabled:
		# Rime creeping in from the windward wall: these stay for the rest of the fight.
		for at: Vector3 in [Vector3(5.0, 0.0, 3.9), Vector3(5.3, 0.0, -5.6), Vector3(5.0, 0.0, -15.6)]:
			_add_patch(at, frost_patch_radius * 1.15, -1.0)

# ---------------------------------------------------------------- icicles

func _make_icicle_mesh() -> ArrayMesh:
	var m := Kit.new(77)
	m.use("ice")
	m.push(Transform3D(Basis(Vector3.RIGHT, PI), Vector3.ZERO))
	m.lathe(PackedVector2Array([Vector2(0.17, -0.06), Vector2(0.2, 0.12), Vector2(0.15, 0.55), Vector2(0.09, 1.15), Vector2(0.035, 1.7), Vector2(0.0, 2.0)]), 7)
	for k in 4:
		var a := TAU * float(k) / 4.0 + 0.5
		m.push(Transform3D(Basis(Vector3(sin(a), 0.0, cos(a)), 0.2), Vector3(cos(a) * 0.14, 0.0, sin(a) * 0.14)))
		m.lathe(PackedVector2Array([Vector2(0.07, -0.04), Vector2(0.06, 0.25), Vector2(0.025, 0.62), Vector2(0.0, 0.85)]), 5)
		m.pop()
	m.pop()
	return m.commit("main", {"ice": Mats.ice({"glow": 0.5})})

func _spawn_icicle(at: Vector3) -> void:
	if _icicle_mesh == null:
		_icicle_mesh = _make_icicle_mesh()
		_glint_mat = StandardMaterial3D.new()
		_glint_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glint_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glint_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_glint_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_glint_mat.albedo_texture = Look.puff_texture()
		_glint_mat.albedo_color = Color(0.7, 0.95, 1.0, 1.0)
	var top := _arch_y(at.x) - 0.12
	var node := Node3D.new()
	node.position = Vector3(at.x, top, at.z)
	add_child(node)
	var mi := MeshInstance3D.new()
	mi.mesh = _icicle_mesh
	mi.scale = Vector3(0.35, 0.35, 0.35)
	mi.rotation.y = randf() * TAU
	node.add_child(mi)
	var glint := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.5, 1.5)
	qm.material = _glint_mat
	glint.mesh = qm
	glint.position = Vector3(0.0, -1.0, 0.0)
	glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(glint)
	var light := OmniLight3D.new()
	light.light_color = Color(0.6, 0.92, 1.0)
	light.light_energy = 0.0
	light.omni_range = 5.0
	light.position = Vector3(0.0, -1.2, 0.0)
	node.add_child(light)
	# Loose snow shaken off the vault, trickling down to where it will land.
	var dust := CPUParticles3D.new()
	dust.amount = 26
	dust.lifetime = 1.15
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	dust.emission_sphere_radius = 0.3
	dust.direction = Vector3.DOWN
	dust.spread = 6.0
	dust.initial_velocity_min = 2.0
	dust.initial_velocity_max = 4.0
	dust.gravity = Vector3(0.0, -7.0, 0.0)
	dust.scale_amount_min = 0.12
	dust.scale_amount_max = 0.34
	dust.color = Color(0.92, 0.97, 1.0, 0.75)
	dust.color_ramp = Look.fade(1.0)
	var dq := QuadMesh.new()
	dq.material = Look.puff_material(Color(1.0, 1.0, 1.0, 1.0))
	dust.mesh = dq
	dust.position = Vector3(0.0, -0.4, 0.0)
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(dust)
	_play_sfx("creak", -7.0, randf_range(0.85, 1.2))
	_icicles.append({"node": node, "mesh": mi, "glint": glint, "light": light, "dust": dust, "t": 0.0, "top": top, "at": at, "fell": false})

func _pick_icicle_spot(near_player: bool) -> Vector3:
	var p := player.global_position if player != null else Vector3.ZERO
	for attempt in 8:
		var off := Vector2.from_angle(randf() * TAU) * (randf_range(0.0, 1.1) if near_player else randf_range(2.5, 8.5))
		var x := clampf(p.x + off.x, -_hw + 1.6, _hw - 1.6)
		var z := clampf(p.z + off.y, -22.5, 11.4)
		# Not over the dais / throne.
		if x < -2.9 and absf(z - _throne.z) < 4.6:
			continue
		return Vector3(x, 0.0, z)
	return Vector3(clampf(p.x, -2.5, _hw - 1.6), 0.0, clampf(p.z, -22.5, 11.4))

func _update_icicles(delta: float) -> void:
	if _hazards_on and icicle_hazards_enabled and not active and _boss_ok() and player != null and not PlayerHealth.is_dead:
		_icicle_clock -= delta
		if _icicle_clock <= 0.0:
			_icicle_clock = maxf(icicle_interval, 0.4) * randf_range(0.85, 1.2)
			for k in maxi(icicle_volley, 1):
				_spawn_icicle(_pick_icicle_spot(k == 0))
	var keep: Array = []
	for d: Dictionary in _icicles:
		var node := d["node"] as Node3D
		if not is_instance_valid(node):
			continue
		d["t"] = float(d["t"]) + delta
		var t := float(d["t"])
		var mi := d["mesh"] as MeshInstance3D
		var warn := maxf(icicle_warn_time, 0.1)
		if t < warn:
			# Grows, shivers and glints.
			var k := t / warn
			var sc := lerpf(0.35, 1.0, smoothstep(0.0, 0.8, k))
			mi.scale = Vector3(sc, sc, sc)
			mi.position = Vector3(sin(t * 61.0), 0.0, cos(t * 53.0)) * 0.018 * k
			var pulse := 0.5 + 0.5 * sin(t * 17.0)
			(d["glint"] as MeshInstance3D).scale = Vector3.ONE * (0.25 + 0.75 * k) * (0.7 + 0.3 * pulse)
			(d["light"] as OmniLight3D).light_energy = 2.2 * k * (0.6 + 0.4 * pulse)
			keep.append(d)
			continue
		if not bool(d["fell"]):
			d["fell"] = true
			(d["dust"] as CPUParticles3D).emitting = false
			(d["glint"] as MeshInstance3D).visible = false
			_play_sfx("snap", -8.0, randf_range(0.9, 1.15))
		var f := clampf((t - warn) / maxf(icicle_fall_time, 0.05), 0.0, 1.0)
		node.position.y = lerpf(float(d["top"]), 1.9, f * f)
		if f < 1.0:
			keep.append(d)
			continue
		_icicle_impact(d["at"])
		node.queue_free()
	_icicles = keep

func _icicle_impact(at: Vector3) -> void:
	Look.burst(car, at + Vector3(0.0, 0.5, 0.0), true)
	car.call("_add_shake", 0.22)
	_play_sfx("smash", -6.0, randf_range(0.9, 1.1))
	# Broken stump of crystals that melts back into the deck.
	var stump := Node3D.new()
	stump.position = at
	add_child(stump)
	Look.add_crystals(stump, Vector3.ZERO, Vector3(0.0, randf() * TAU, 0.0), 0.75, randi() % 3)
	var tw := stump.create_tween()
	tw.tween_interval(2.6)
	tw.tween_property(stump, "scale", Vector3(1.0, 0.02, 1.0), 1.2)
	tw.tween_callback(stump.queue_free)
	if frost_patches_enabled:
		_add_patch(at, frost_patch_radius, frost_patch_lifetime)
	if player == null or PlayerHealth.is_dead or bool(car.get("is_exiting")):
		return
	var gap := Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length()
	if gap > icicle_radius or player.global_position.y > 2.4:
		return
	var mult := float(Elements.get_multiplier(str(car.get("frost_boss_element")), Elements.starting_weapon_element))
	var dmg := PlayerHealth.max_health * icicle_damage_fraction * mult
	if not PlayerHealth.damage(dmg):
		return # rolled through it
	car.call("_show_banner", "ICICLE // -%d HP // CHILLED" % int(round(dmg)))
	if player.has_method("apply_slow"):
		player.call("apply_slow", float(car.get("chilled_slow_multiplier")), 1.5)
	if icicle_chill_stacks > 0:
		Elements.chill_player(player, icicle_chill_stacks)
	var flash := car.get("chill_flash") as ColorRect
	if flash != null:
		flash.color = car.get("frost_flash_color")
		create_tween().tween_property(flash, "color:a", 0.0, 0.6)
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)

# ---------------------------------------------------------------- frost patches

const PATCH_SHADER := "
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_schlick_ggx;
uniform float grow = 1.0;
uniform float fade = 1.0;
uniform float seed = 0.0;
vec2 h2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	float a = h2(i).x; float b = h2(i + vec2(1.0, 0.0)).x; float c = h2(i + vec2(0.0, 1.0)).x; float d = h2(i + vec2(1.0, 1.0)).x;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y); }
// distance to the nearest voronoi cell border: the crack lines in the ice sheet
float cracks(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); float d1 = 8.0; float d2 = 8.0;
	for (int y = -1; y <= 1; y++) { for (int x = -1; x <= 1; x++) { vec2 g = vec2(float(x), float(y));
		float d = length(g + h2(i + g) - f); if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; } } }
	return d2 - d1; }
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float ang = atan(p.y, p.x);
	float r = length(p);
	float edge = grow * (0.74 + 0.2 * vn(vec2(ang * 2.2 + seed, seed)) + 0.07 * vn(vec2(ang * 9.0, seed * 3.0)));
	float body = 1.0 - smoothstep(edge - 0.2, edge, r);
	vec2 q = p * 3.4 + seed;
	float c = cracks(q);
	float line = 1.0 - smoothstep(0.0, 0.07, c);
	float ferns = vn(q * 5.0) * vn(q * 11.0 + 3.0);
	float rim = smoothstep(edge - 0.42, edge - 0.05, r);
	vec3 ice = mix(vec3(0.36, 0.56, 0.72), vec3(0.82, 0.93, 1.0), clamp(ferns * 1.6 + rim * 0.7, 0.0, 1.0));
	ALBEDO = mix(ice, vec3(0.95, 0.99, 1.0), line * 0.8);
	EMISSION = vec3(0.1, 0.42, 0.6) * (line * 0.9 + rim * 0.25 + 0.06) * fade;
	ROUGHNESS = mix(0.08, 0.5, ferns);
	METALLIC = 0.1;
	SPECULAR = 0.7;
	ALPHA = body * fade * clamp(0.62 + line * 0.3 + rim * 0.3 + ferns * 0.25, 0.0, 0.95);
}
"

func _add_patch(at: Vector3, radius: float, life: float) -> void:
	if _patch_shader == null:
		_patch_shader = Shader.new()
		_patch_shader.code = PATCH_SHADER
	if life > 0.0:
		var timed := 0
		var oldest := -1
		for i in _patches.size():
			if not bool(_patches[i]["forever"]) and float(_patches[i]["life"]) > 0.8:
				timed += 1
				if oldest < 0:
					oldest = i
		if timed >= maxi(frost_patch_max, 1) and oldest >= 0:
			_patches[oldest]["life"] = minf(float(_patches[oldest]["life"]), 0.8)
	var mat := ShaderMaterial.new()
	mat.shader = _patch_shader
	mat.set_shader_parameter("seed", randf() * 40.0)
	mat.set_shader_parameter("grow", 0.05)
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.0, radius * 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = mat
	mi.position = Vector3(at.x, 0.04 + 0.004 * float(_patches.size() % 5), at.z)
	mi.rotation.y = randf() * TAU
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var mist := Look.mist(mi, Vector3(0.0, 0.25, 0.0), radius * 0.6, 8)
	_patches.append({"node": mi, "mat": mat, "mist": mist, "r": radius, "grow": 0.05, "life": life, "forever": life <= 0.0, "at": at})

func _update_patches(delta: float) -> void:
	if _patches.is_empty():
		return
	var keep: Array = []
	var p := player.global_position if player != null else Vector3(999.0, 0.0, 999.0)
	for d: Dictionary in _patches:
		var mat := d["mat"] as ShaderMaterial
		d["grow"] = move_toward(float(d["grow"]), 1.0, delta / 1.1)
		mat.set_shader_parameter("grow", float(d["grow"]))
		var fade := 1.0
		if not bool(d["forever"]):
			d["life"] = float(d["life"]) - delta
			fade = clampf(float(d["life"]), 0.0, 1.0)
		mat.set_shader_parameter("fade", fade)
		if fade <= 0.0:
			(d["node"] as Node).queue_free()
			continue
		keep.append(d)
		var at: Vector3 = d["at"]
		var reach := float(d["r"]) * float(d["grow"]) * 0.86
		if fade > 0.4 and p.y < 0.7 and Vector2(p.x - at.x, p.z - at.z).length() < reach and not PlayerHealth.is_dead:
			if player.has_method("apply_slow"):
				player.call("apply_slow", frost_patch_slow_multiplier, 0.3)
	_patches = keep

# ---------------------------------------------------------------- hall dressing

func _build_dressing() -> void:
	var m := Kit.new(613)
	var rng := RandomNumberGenerator.new()
	rng.seed = 614
	# Icicle clusters under the vault ribs: the ones that come down in the blizzard.
	var ribs: Array = room.get_script().get_script_constant_map().get("RIBS", [])
	m.area("fx")
	m.use("ice")
	for z: float in ribs:
		for x: float in [-5.2, -2.7, 0.0, 2.7, 5.2]:
			var cx := x + rng.randf_range(-0.5, 0.5)
			for k in rng.randi_range(3, 6):
				var px := cx + rng.randf_range(-0.42, 0.42)
				var pz := z + rng.randf_range(-0.2, 0.2)
				var l := rng.randf_range(0.35, 1.5) if k > 0 else rng.randf_range(1.2, 1.9)
				var r := clampf(l * 0.085, 0.03, 0.13)
				m.push(Transform3D(Basis(Vector3.RIGHT, PI), Vector3(px, _arch_y(px) - 0.32, pz)))
				m.lathe(PackedVector2Array([Vector2(r, -0.1), Vector2(r * 0.8, l * 0.3), Vector2(r * 0.36, l * 0.74), Vector2(0.0, l)]), 6)
				m.pop()
	# Rimed braziers: wrought tripod, hammered bowl, glowing ice coals, icicles off the rim.
	var spots: Array[Vector3] = [Vector3(-2.55, 0.0, _throne.z + 4.75), Vector3(-2.55, 0.0, _throne.z - 4.75), Vector3(4.1, 0.0, 11.2), Vector3(-4.1, 0.0, 11.2)]
	for at: Vector3 in spots:
		m.push(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), at))
		m.area("hall")
		m.use("dark", Color(0.11, 0.13, 0.17))
		for k in 3:
			var a := TAU * float(k) / 3.0
			var foot := Vector3(cos(a) * 0.5, 0.0, sin(a) * 0.5)
			var knee := Vector3(cos(a) * 0.2, 0.62, sin(a) * 0.2)
			var top := Vector3(cos(a) * 0.4, 1.12, sin(a) * 0.4)
			m.tube(PackedVector3Array([foot, foot.lerp(knee, 0.55) + Vector3(0, 0.02, 0), knee, knee.lerp(top, 0.5) + Vector3(cos(a), 0.0, sin(a)) * 0.03, top]), 0.035, 0.028, 6)
			m.box(foot + Vector3(0.0, 0.02, 0.0), Vector3(0.16, 0.04, 0.16), 0.01)
			# scroll between the legs
			var a2 := TAU * float(k + 1) / 3.0
			var knee2 := Vector3(cos(a2) * 0.2, 0.62, sin(a2) * 0.2)
			m.tube(PackedVector3Array([knee, (knee + knee2) * 0.5 + Vector3(0.0, -0.12, 0.0), knee2]), 0.018, 0.018, 5)
		var hoop := PackedVector3Array()
		for k in 17:
			var a := TAU * float(k) / 16.0
			hoop.append(Vector3(cos(a) * 0.2, 0.62, sin(a) * 0.2))
		m.tube(hoop, 0.024, 0.024, 5, false)
		m.push(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.98, 0.0)))
		m.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.2, 0.02), Vector2(0.36, 0.1), Vector2(0.45, 0.24), Vector2(0.47, 0.3), Vector2(0.43, 0.3), Vector2(0.4, 0.25), Vector2(0.0, 0.16)]), 16, true)
		m.pop()
		m.use("frame", Color(0.72, 0.8, 0.9))
		var lip := PackedVector3Array()
		for k in 21:
			var a := TAU * float(k) / 20.0
			lip.append(Vector3(cos(a) * 0.46, 1.285, sin(a) * 0.46))
		m.tube(lip, 0.03, 0.03, 6, false)
		for k in 6:
			var a := TAU * (float(k) + 0.5) / 6.0
			m.box(Vector3(cos(a) * 0.45, 1.18, sin(a) * 0.45), Vector3(0.06, 0.08, 0.06), 0.012)
		m.area("fx")
		m.use("iceglow")
		for k in 7:
			m.rock(Vector3(rng.randf_range(-0.24, 0.24), 1.2 + rng.randf_range(0.0, 0.07), rng.randf_range(-0.24, 0.24)), Vector3(rng.randf_range(0.1, 0.19), rng.randf_range(0.08, 0.14), rng.randf_range(0.1, 0.18)))
		m.use("ice")
		for k in 11:
			var a := rng.randf() * TAU
			var l := rng.randf_range(0.1, 0.5)
			m.push(Transform3D(Basis(Vector3.RIGHT, PI), Vector3(cos(a) * 0.46, 1.27, sin(a) * 0.46)))
			m.lathe(PackedVector2Array([Vector2(0.028, 0.0), Vector2(0.02, l * 0.4), Vector2(0.0, l)]), 5)
			m.pop()
		m.area("hall")
		m.use("snow")
		m.push(Transform3D(Basis.from_scale(Vector3(0.78, 0.13, 0.78)), Vector3(0.1, 0.0, -0.06)))
		m.lathe(PackedVector2Array([Vector2(1.0, -0.05), Vector2(0.9, 0.2), Vector2(0.6, 0.6), Vector2(0.0, 1.0)]), 12, true)
		m.pop()
		m.pop()
		_brazier_fx(at)
	var mats: Dictionary = room.get("_mats")
	for a: String in ["hall", "fx"]:
		var mi := MeshInstance3D.new()
		mi.name = "FrostDressing" + a.capitalize()
		mi.mesh = m.commit(a, mats)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if a == "hall" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		room.add_child(mi)

func _brazier_fx(at: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(0.45, 0.85, 1.0)
	light.light_energy = brazier_light_energy
	light.omni_range = 6.5
	light.omni_attenuation = 1.4
	light.position = at + Vector3(0.0, 1.9, 0.0)
	add_child(light)
	var flame := CPUParticles3D.new()
	flame.amount = 22
	flame.lifetime = 0.75
	flame.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flame.emission_sphere_radius = 0.2
	flame.direction = Vector3.UP
	flame.spread = 12.0
	flame.initial_velocity_min = 0.7
	flame.initial_velocity_max = 1.6
	flame.gravity = Vector3(0.0, 1.4, 0.0)
	flame.scale_amount_min = 0.3
	flame.scale_amount_max = 0.62
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.7))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1.0, 0.15))
	flame.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.7, 1.0])
	ramp.colors = PackedColorArray([Color(0.9, 1.0, 1.0, 0.0), Color(0.75, 0.97, 1.0, 0.85), Color(0.2, 0.6, 1.0, 0.5), Color(0.1, 0.25, 0.8, 0.0)])
	flame.color_ramp = ramp
	var qm := QuadMesh.new()
	var fm := Look.puff_material(Color(1.0, 1.0, 1.0, 1.0))
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.material = fm
	flame.mesh = qm
	flame.position = at + Vector3(0.0, 1.3, 0.0)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flame)
	var smoke := CPUParticles3D.new()
	smoke.emitting = false
	smoke.amount = 8
	smoke.lifetime = 2.2
	smoke.direction = Vector3(-0.8, 1.0, 0.1)
	smoke.spread = 14.0
	smoke.initial_velocity_min = 0.5
	smoke.initial_velocity_max = 1.1
	smoke.gravity = Vector3(-1.6, 0.3, 0.0)
	smoke.scale_amount_min = 0.4
	smoke.scale_amount_max = 1.0
	smoke.color = Color(0.75, 0.82, 0.9, 0.2)
	smoke.color_ramp = Look.fade(1.0)
	var sq := QuadMesh.new()
	sq.material = Look.puff_material(Color(1.0, 1.0, 1.0, 1.0))
	smoke.mesh = sq
	smoke.position = at + Vector3(0.0, 1.35, 0.0)
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(smoke)
	# Something solid to walk round, and the boss steers round it too.
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.42
	cyl.height = 1.3
	shape.shape = cyl
	body.position = at + Vector3(0.0, 0.65, 0.0)
	body.add_child(shape)
	add_child(body)
	if boss != null and boss.get("obstacles") is Array:
		(boss.get("obstacles") as Array).append([Vector2(at.x, at.z), 0.5])
	_braziers.append({"light": light, "flame": flame, "smoke": smoke, "lit": true, "seed": randf() * 10.0})

func _update_braziers() -> void:
	for b: Dictionary in _braziers:
		var light := b["light"] as OmniLight3D
		var s := float(b["seed"])
		if bool(b["lit"]):
			light.light_energy = brazier_light_energy * (0.82 + 0.12 * sin(_time * 9.0 + s) + 0.08 * sin(_time * 23.0 + s * 2.0))
		else:
			light.light_energy = move_toward(light.light_energy, brazier_light_energy * 0.12, 0.05)

# ---------------------------------------------------------------- sound (code-made, like the boss's own)

func _wav(dur: float, loop: bool, fn: Callable) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v := float(fn.call(i, float(i) / float(n), rate))
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = n
	return w

func _make_sounds() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.max_polyphony = 6
	add_child(_sfx_player)
	var st := {"lp": 0.0, "lp2": 0.0, "ph": 0.0}
	# Window glass: a bright crash with ringing splinters.
	_snd["shatter"] = _wav(1.5, false, func(i: int, u: float, rate: int) -> float:
		var nz := randf() - 0.5
		st["lp"] = lerpf(float(st["lp"]), nz, 0.55)
		var ring := sin(TAU * 3100.0 * i / rate) * 0.18 + sin(TAU * 4700.0 * i / rate) * 0.12 + sin(TAU * 6900.0 * i / rate) * 0.08
		var tinkle := (1.0 if randf() < 0.004 + 0.03 * (1.0 - u) else 0.0) * (randf() - 0.5) * 2.0
		return ((nz - float(st["lp"])) * 1.7 * pow(1.0 - u, 3.0) + ring * pow(1.0 - u, 2.0) + tinkle * 0.5 * (1.0 - u)) * minf(u * 200.0, 1.0))
	# Ice creaking under strain before it lets go.
	_snd["creak"] = _wav(1.0, false, func(i: int, u: float, rate: int) -> float:
		st["ph"] = float(st["ph"]) + TAU * lerpf(210.0, 520.0, u * u) / rate
		var tick := 1.0 if fmod(float(i), lerpf(900.0, 240.0, u)) < 30.0 else 0.0
		return (sin(float(st["ph"])) * 0.25 + tick * (randf() - 0.5) * 1.3) * minf(u * 20.0, 1.0) * (1.0 - u * 0.6))
	_snd["snap"] = _wav(0.22, false, func(_i: int, u: float, _rate: int) -> float:
		return (randf() - 0.5) * 2.0 * pow(1.0 - u, 5.0))
	_snd["smash"] = _wav(0.8, false, func(i: int, u: float, rate: int) -> float:
		var nz := randf() - 0.5
		st["lp2"] = lerpf(float(st["lp2"]), nz, 0.2)
		return (float(st["lp2"]) * 2.6 * pow(1.0 - u, 2.0) + (nz - float(st["lp2"])) * 0.9 * pow(1.0 - u, 5.0) + sin(TAU * lerpf(120.0, 40.0, u) * i / rate) * 0.5 * pow(1.0 - u, 3.0)))
	# Wind: slow-swelling low-passed noise with a thin whistle, looped.
	var wst := {"a": 0.0, "b": 0.0}
	_snd["wind"] = _wav(4.0, true, func(i: int, u: float, rate: int) -> float:
		var nz := randf() - 0.5
		wst["a"] = lerpf(float(wst["a"]), nz, 0.045)
		wst["b"] = lerpf(float(wst["b"]), nz, 0.3)
		var swell := 0.7 + 0.3 * sin(TAU * u * 2.0)
		var whistle := sin(TAU * (640.0 + 60.0 * sin(TAU * u * 3.0)) * i / rate) * 0.035 * (0.5 + 0.5 * sin(TAU * u))
		var edge := minf(minf(u, 1.0 - u) * 40.0, 1.0) * 0.25 + 0.75
		return (float(wst["a"]) * 5.2 * swell + (float(wst["b"]) - float(wst["a"])) * 0.5 + whistle) * edge)

func _play_sfx(key: String, db: float, pitch: float = 1.0) -> void:
	if _sfx_player == null or not _snd.has(key):
		return
	_sfx_player.stream = _snd[key]
	_sfx_player.volume_db = db
	_sfx_player.pitch_scale = pitch
	_sfx_player.play()
