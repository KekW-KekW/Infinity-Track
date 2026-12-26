extends Node
## Black Knight Hall cinematics (Dec 21). A child node of knight_car_1 that stages the fight without touching his moves.
##
## Entrance: the hall starts dark. Four beats of candles catch one after another down the nave; the fourth lights the dais and
## shows the knight on his throne. He wakes, stands, throws the greatsword aside, walks down and squares up bare-handed under
## his name card, then the fight starts. Skip with Space / Enter / Esc.
##
## Phase 2 (half health): after he has summoned and taken up the sword he raises it and drives it into the floor
## (knight_boss.gd, signal sword_plunged). The stained glass blows in window by window, the gust snuffs part of the candles,
## and the chandeliers come down one by one: the first in the cutscene, the rest during the fight after a groan of the chain
## and a sway. Each leaves burning wreckage that blocks the floor (for him too) and burns whoever stands in it.
##
## Every number is an export of knight_car_1.gd (groups "Cinematics" and "Chandelier Phase"), pushed here by name.

const PlayerHealth := preload("res://scripts/player_health.gd")
const CheatState := preload("res://scripts/cheats.gd")
const Kit := preload("res://scripts/pirate_kit.gd")
const M := preload("res://scripts/asylum_materials.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"
const TUNABLES := ["intro_start_delay", "candle_first_delay", "candle_interval", "reveal_hold_time", "dark_ambient_energy",
	"dark_window_light", "cinematic_bar_height", "cinematic_skippable", "window_blow_duration", "window_broken_amount",
	"gust_snuff_fraction", "chandelier_height", "chandelier_radius", "chandelier_light_energy", "chandelier_first_drop_delay",
	"chandelier_drop_interval", "chandelier_warning_time", "chandelier_impact_radius", "chandelier_impact_damage",
	"wreck_collision_radius", "wreck_burn_radius", "wreck_burn_damage", "wreck_burn_tick"]
# knight_boss.gd State values this script watches.
const ST_DORMANT := 0
const ST_DESCEND := 3
const ST_ROAR := 4
const ST_PACE := 5
const ST_TOSS := 10
const JEWEL := [Color(0.5, 0.2, 0.95), Color(0.2, 0.32, 0.95), Color(0.85, 0.14, 0.2), Color(0.98, 0.68, 0.2), Color(0.72, 0.7, 0.98), Color(0.15, 0.6, 0.4)]

var intro_enabled: bool = true
var intro_start_delay: float = 0.9
var candle_first_delay: float = 1.3
var candle_interval: float = 0.9
var reveal_hold_time: float = 1.8
var dark_ambient_energy: float = 0.1
var dark_window_light: float = 0.12
var cinematic_bar_height: float = 86.0
var cinematic_skippable: bool = true
var window_blow_duration: float = 1.3
var window_broken_amount: float = 0.85
var gust_snuff_fraction: float = 0.5
var chandelier_height: float = 7.4
var chandelier_radius: float = 1.25
var chandelier_light_energy: float = 2.4
var chandelier_first_drop_delay: float = 1.9
var chandelier_drop_interval: float = 9.0
var chandelier_warning_time: float = 1.6
var chandelier_impact_radius: float = 2.3
var chandelier_impact_damage: float = 0.2
var wreck_collision_radius: float = 0.9
var wreck_burn_radius: float = 1.7
var wreck_burn_damage: float = 0.04
var wreck_burn_tick: float = 0.6

var car: Node3D
var hall: RefCounted
var boss: Node3D
var player: CharacterBody3D
## True until the entrance has started: the car's own walk-up wake is held back meanwhile.
var holds_wake: bool = false
## True while a cutscene of this script has the camera.
var active: bool = false

var _root: Node3D # the scaled hall node
var _scale: float = 1.0
var _knight_h: float = 3.4
var _rng := RandomNumberGenerator.new()
var _time: float = 0.0
# lights
var _rows: Array = []       # {row, base, z, level}
var _flames: Array = []     # {node, z, lit}
var _spots: Array = []      # {l, base}
var _glass: Array = []      # {mi, mat, glow, broken}
var _env: Environment
var _amb_base: float = 1.0
var _amb_col: Color
var _throne_base: float = 0.6
var _dark: bool = false
# picture
var _layer: CanvasLayer
var _bar_top: ColorRect
var _bar_bottom: ColorRect
var _card: Control
var _cam: Camera3D
var _cam_cut: bool = true
var _cam_rate: float = 3.0
var _cam_shake: float = 0.0
var _want: Transform3D
var _want_fov: float = 50.0
# entrance
var _mode: int = 0 # 0 none, 1 entrance, 2 phase 2
var _step: int = 0
var _t: float = 0.0
var _wait: float = -1.0
var _band: int = 0
var _toss_side: float = 1.0
# phase 2
var _plunged: bool = false
var _plunge_at: Vector3
var _pt: float = 0.0
var _push: float = 0.0
var _cut_drop: Dictionary = {}
var _cut_drop_started: bool = false
# chandeliers / wreckage
var _chandeliers: Array = [] # {root, wheel, light, row, flames, floor (hall-local), state, t}
var _wrecks: Array = []      # {pos (car space), light}
var _drops_on: bool = false
var _next_drop: float = 0.0
var _burn_t: float = 0.0
var _fight_over: bool = false
var _snd: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []

func setup(car_node: Node3D, hall_ref: RefCounted, boss_node: Node3D, player_node: CharacterBody3D) -> void:
	car = car_node
	hall = hall_ref
	boss = boss_node
	player = player_node

func _ready() -> void:
	if car == null or hall == null:
		return
	_rng.seed = 90217
	_root = hall.get("hall") as Node3D
	_scale = float(hall.get("arena_scale"))
	_knight_h = float(car.get("knight_scale"))
	_build_chandeliers()
	_collect_lights()
	_build_picture()
	_make_sounds()
	if boss != null:
		if boss.has_signal("sword_plunged"):
			boss.connect("sword_plunged", _on_sword_plunged)
		boss.connect("defeated", _on_boss_defeated)
	if intro_enabled and boss != null and player != null:
		holds_wake = true
		_set_dark()
		_boss_shadowed(true) # a black shape on the throne until the dais candles catch
		_wait = intro_start_delay

# ---------------------------------------------------------------- helpers

## Car-space point from a hall-local one.
func _w(p: Vector3) -> Vector3:
	return p * _scale

func _boss_state() -> int:
	return int(boss.get("state")) if boss != null and is_instance_valid(boss) else ST_PACE

func _boss_look(frac: float) -> Vector3:
	return boss.global_position + Vector3(0.0, _knight_h * frac, 0.0)

func _shot(eye: Vector3, look: Vector3, fov: float, cut: bool = false, rate: float = 3.0) -> void:
	var dir := look - eye
	if dir.length_squared() < 0.0001:
		return
	_want = Transform3D(Basis.looking_at(dir, Vector3.UP), eye)
	_want_fov = fov
	_cam_rate = rate
	if cut:
		_cam_cut = true

func _shake(v: float) -> void:
	_cam_shake = maxf(_cam_shake, v)
	if car != null and car.has_method("_on_boss_shake"):
		car.call("_on_boss_shake", v)

func _hurt(fraction: float) -> bool:
	if _fight_over or player == null or PlayerHealth.is_dead or active:
		return false
	return PlayerHealth.damage(PlayerHealth.max_health * fraction)

# ---------------------------------------------------------------- lights

func _collect_lights() -> void:
	for row: Array in hall.get("flicker"):
		var l := row[0] as OmniLight3D
		if l == null:
			continue
		_rows.append({"row": row, "base": float(row[1]), "z": l.global_position.z / _scale, "level": 1.0})
	for f: MeshInstance3D in hall.get("flames"):
		if f != null and is_instance_valid(f):
			_flames.append({"node": f, "z": f.global_position.z / _scale, "lit": true})
	for c in _root.get_children():
		if c is SpotLight3D:
			_spots.append({"l": c, "base": (c as SpotLight3D).light_energy})
		elif c is MeshInstance3D:
			var sm := (c as MeshInstance3D).material_override as ShaderMaterial
			if sm != null and sm.shader != null and sm.shader.resource_path.ends_with("stained_glass.gdshader"):
				_glass.append({"mi": c, "mat": sm, "glow": float(sm.get_shader_parameter("glow")), "broken": float(sm.get_shader_parameter("broken"))})
	var we := car.get_node_or_null("HallEnvironment") as WorldEnvironment
	if we != null:
		_env = we.environment
		_amb_base = _env.ambient_light_energy
		_amb_col = _env.ambient_light_color
	var tg := hall.get("throne_glow") as OmniLight3D
	if tg != null:
		_throne_base = tg.light_energy

## Entrance: with `on` the knight gives off no light of his own (veins, eyes, aura, wisps out, plume near black), so in the
## dark hall he is only a darker shape on the throne. Off puts back the seated look knight_boss.gd starts with.
func _boss_shadowed(on: bool) -> void:
	if boss == null or not is_instance_valid(boss):
		return
	var armor := boss.get("_armor") as ShaderMaterial
	if armor != null:
		armor.set_shader_parameter("veins", 0.0 if on else 0.55)
	var eye := boss.get("_eye_mat") as StandardMaterial3D
	if eye != null:
		eye.albedo_color = Color(0, 0, 0) if on else Color(1.5, 0.45, 2.8) * 0.6
	var eye_light := boss.get("_eye_light") as OmniLight3D
	if eye_light != null:
		eye_light.light_energy = 0.0 if on else 0.5
	var glow := boss.get("_glow") as OmniLight3D
	if glow != null:
		glow.light_energy = 0.0 if on else 0.35
	var wisps := boss.get("_wisps") as CPUParticles3D
	if wisps != null:
		wisps.emitting = not on
	var hair := boss.get("_hair_mat") as ShaderMaterial
	if hair != null:
		hair.set_shader_parameter("root_color", Color(0.02, 0.002, 0.004) if on else Color(0.4, 0.012, 0.018))
		hair.set_shader_parameter("tip_color", Color(0.05, 0.006, 0.006) if on else Color(0.9, 0.09, 0.045))

func _band_of(z: float) -> int:
	return 0 if z >= 12.0 else (1 if z >= 4.0 else (2 if z >= -4.0 else 3))

func _set_row(i: int, level: float) -> void:
	var r: Dictionary = _rows[i]
	r["level"] = level
	(r["row"] as Array)[1] = float(r["base"]) * level

func _set_dark() -> void:
	_dark = true
	for i in _rows.size():
		_set_row(i, 0.0)
		((_rows[i]["row"] as Array)[0] as OmniLight3D).light_energy = 0.0
	for f: Dictionary in _flames:
		(f["node"] as MeshInstance3D).visible = false
		f["lit"] = false
	for s: Dictionary in _spots:
		(s["l"] as SpotLight3D).light_energy = float(s["base"]) * dark_window_light
	for g: Dictionary in _glass:
		(g["mat"] as ShaderMaterial).set_shader_parameter("glow", float(g["glow"]) * 0.3)
	if _env != null:
		_env.ambient_light_energy = dark_ambient_energy
	var tg := hall.get("throne_glow") as OmniLight3D
	if tg != null:
		tg.light_energy = 0.0

## Lights every candle of band `b` (0 = by the door ... 3 = the dais), rippling towards the throne.
func _ignite_band(b: int, instant: bool = false) -> void:
	var zs := [20.0, 12.0, 4.0, -4.0]
	for i in _rows.size():
		var r: Dictionary = _rows[i]
		if _band_of(float(r["z"])) != b or float(r["level"]) > 0.0:
			continue
		if instant:
			_set_row(i, 1.0)
			continue
		var d := clampf((float(zs[b]) - float(r["z"])) * 0.035, 0.0, 0.45) + _rng.randf() * 0.06
		var tw := create_tween()
		tw.tween_interval(d)
		tw.tween_method(func(v: float) -> void: _set_row(i, v), 0.0, 1.55, 0.14)
		tw.tween_method(func(v: float) -> void: _set_row(i, v), 1.55, 1.0, 0.5)
	for f: Dictionary in _flames:
		if bool(f["lit"]) or _band_of(float(f["z"])) != b:
			continue
		f["lit"] = true
		var node := f["node"] as MeshInstance3D
		if instant:
			node.visible = true
			continue
		var d2 := clampf((float(zs[b]) - float(f["z"])) * 0.035, 0.0, 0.45) + _rng.randf() * 0.06
		var keep := node.scale
		var tw2 := create_tween()
		tw2.tween_interval(d2)
		tw2.tween_callback(func() -> void:
			if is_instance_valid(node):
				node.visible = true
				node.scale = keep * 0.2)
		tw2.tween_property(node, "scale", keep * 1.5, 0.12)
		tw2.tween_property(node, "scale", keep, 0.3)
	if not instant:
		_sfx("ignite", -4.0 + float(b), 1.0 - 0.07 * float(b))

## Brings the moonlight, the glass and the ambient light to `level` (1 = the hall as it was built).
func _raise_hall(level: float, seconds: float) -> void:
	var tw := create_tween().set_parallel(true)
	for s: Dictionary in _spots:
		tw.tween_property(s["l"], "light_energy", lerpf(float(s["base"]) * dark_window_light, float(s["base"]), level), seconds)
	if _env != null:
		tw.tween_property(_env, "ambient_light_energy", lerpf(dark_ambient_energy, _amb_base, level), seconds)
	for g: Dictionary in _glass:
		var sm := g["mat"] as ShaderMaterial
		var from := float(sm.get_shader_parameter("glow"))
		var to := lerpf(float(g["glow"]) * 0.3, float(g["glow"]), level)
		tw.tween_method(func(v: float) -> void: sm.set_shader_parameter("glow", v), from, to, seconds)

func _light_everything() -> void:
	for b in 4:
		_ignite_band(b, true)
	var tg := hall.get("throne_glow") as OmniLight3D
	if tg != null and tg.light_energy < _throne_base:
		create_tween().tween_property(tg, "light_energy", _throne_base, 0.8)
	_raise_hall(1.0, 1.2)
	_dark = false

# ---------------------------------------------------------------- picture

func _build_picture() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "KnightCinematicLayer"
	_layer.layer = 7
	add_child(_layer)
	_bar_top = ColorRect.new()
	_bar_top.color = Color(0, 0, 0, 1)
	_bar_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_bar_top)
	_bar_bottom = ColorRect.new()
	_bar_bottom.color = Color(0, 0, 0, 1)
	_bar_bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bar_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_bar_bottom)
	# Name card: his name over a thin violet rule, low in the frame.
	_card = Control.new()
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.modulate.a = 0.0
	_layer.add_child(_card)
	var font: Font = load(FONT_PATH) as Font if ResourceLoader.exists(FONT_PATH) else null
	var name_l := Label.new()
	name_l.text = CheatState.display_name("THE BLACK KNIGHT")
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	name_l.offset_left = -520.0
	name_l.offset_right = 520.0
	name_l.offset_top = -236.0
	name_l.offset_bottom = -160.0
	if font != null:
		name_l.add_theme_font_override("font", font)
	name_l.add_theme_font_size_override("font_size", 58)
	name_l.add_theme_color_override("font_color", Color(0.96, 0.9, 1.0))
	name_l.add_theme_color_override("font_outline_color", Color(0.16, 0.03, 0.26))
	name_l.add_theme_constant_override("outline_size", 10)
	_card.add_child(name_l)
	var rule := ColorRect.new()
	rule.color = Color(0.72, 0.32, 1.0, 0.9)
	rule.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	rule.offset_left = -230.0
	rule.offset_right = 230.0
	rule.offset_top = -156.0
	rule.offset_bottom = -153.0
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(rule)

func _bars(on: bool) -> void:
	var h := cinematic_bar_height if on else 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_bar_top, "offset_bottom", h, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_bar_bottom, "offset_top", -h, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _huds(on: bool) -> void:
	var hud := car.get("hud") as CanvasLayer
	if hud != null:
		hud.visible = on
	var hh := car.get_node_or_null("HealthHUD") as CanvasLayer
	if hh != null:
		hh.visible = on

func _begin_cutscene() -> void:
	active = true
	_bars(true)
	_huds(false)
	if player != null and player.has_method("set_controls_enabled") and not PlayerHealth.is_dead:
		player.call("set_controls_enabled", false, false)
		player.velocity = Vector3.ZERO
	var pcam := player.get("player_camera") as Camera3D if player != null else null
	_cam = Camera3D.new()
	_cam.name = "KnightCinematicCam"
	_cam.fov = 55.0
	car.add_child(_cam)
	if pcam != null:
		_cam.global_transform = pcam.global_transform
		_cam.fov = pcam.fov
	_want = _cam.global_transform
	_want_fov = _cam.fov
	_cam_cut = false
	_cam.make_current()

func _end_cutscene() -> void:
	active = false
	_mode = 0
	_bars(false)
	_huds(true)
	create_tween().tween_property(_card, "modulate:a", 0.0, 0.4)
	var pcam := player.get("player_camera") as Camera3D if player != null else null
	if pcam != null:
		pcam.make_current()
	if _cam != null:
		_cam.queue_free()
		_cam = null
	if player != null and player.has_method("set_controls_enabled") and not PlayerHealth.is_dead and not bool(car.get("is_exiting")):
		player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")

func _update_camera(delta: float) -> void:
	if _cam == null:
		return
	if _cam_cut:
		_cam.global_transform = _want
		_cam.fov = _want_fov
		_cam_cut = false
	else:
		var k := 1.0 - exp(-delta * _cam_rate)
		_cam.global_transform = _cam.global_transform.interpolate_with(_want, k)
		_cam.fov = lerpf(_cam.fov, _want_fov, k)
	_cam_shake = maxf(_cam_shake - delta * 1.6, 0.0)
	var s := _cam_shake * _cam_shake * 0.22
	_cam.h_offset = s * (sin(_time * 61.0) + 0.6 * sin(_time * 97.0 + 1.3))
	_cam.v_offset = s * (sin(_time * 73.0 + 0.7) + 0.6 * sin(_time * 113.0))

func _input(event: InputEvent) -> void:
	if _mode != 1 or not cinematic_skippable:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
		get_viewport().set_input_as_handled()
		_finish_intro()

# ---------------------------------------------------------------- entrance

func _start_intro() -> void:
	_mode = 1
	_step = 0
	_t = 0.0
	_band = 0
	_begin_cutscene()

func _update_intro(delta: float) -> void:
	_t += delta
	var st := _boss_state()
	match _step:
		0: # down the dark nave: a beat of candles at a time
			var total := candle_first_delay + candle_interval * 3.0
			var u := clampf(_t / maxf(total, 0.1), 0.0, 1.0)
			var e := u * u * (3.0 - 2.0 * u)
			_shot(_w(Vector3(0.9, 2.2, 19.2).lerp(Vector3(0.45, 3.0, 10.5), e)), _w(Vector3(0.0, 3.1, -15.0)), 52.0, false, 2.4)
			if _band < 4 and _t >= candle_first_delay + candle_interval * float(_band):
				_ignite_band(_band)
				_band += 1
				if _band == 4:
					# The fourth beat is the dais: the throne's own glow comes up with it.
					var tg := hall.get("throne_glow") as OmniLight3D
					if tg != null:
						create_tween().tween_property(tg, "light_energy", _throne_base * 2.2, 0.9)
					_raise_hall(0.35, 1.6)
					_boss_shadowed(false)
					_sfx("reveal", 0.0, 1.0)
			if _band == 4 and _t >= total + 0.6:
				_step = 1
				_t = 0.0
				_cam_cut = true
		1: # on the throne
			var push := minf(_t * 0.28, 1.6)
			var seat := (hall.get("throne_xf") as Transform3D).origin
			_shot(seat + Vector3(2.5, 0.75, 7.4 - push) * _scale, seat + Vector3(0.0, _knight_h * 0.48, 0.5), 40.0, false, 3.0)
			if st != ST_DORMANT:
				_step = 2
				_t = 0.0
			elif _t >= reveal_hold_time:
				holds_wake = false
				boss.call("wake")
		2: # eyes flare, he stands
			var seat := (hall.get("throne_xf") as Transform3D).origin
			_shot(seat + Vector3(2.2, 0.65, 5.6) * _scale, _boss_look(0.6), 44.0, false, 2.2)
			if st == ST_TOSS:
				_step = 3
				_t = 0.0
				_cam_cut = true
				var tt: Vector3 = boss.get("_toss_target")
				_toss_side = -1.0 if tt.x > boss.global_position.x else 1.0
				_raise_hall(0.7, 2.0)
			elif st >= ST_DESCEND:
				_step = 4
				_t = 0.0
		3: # the sword goes: wide, from the side it is not thrown to
			var tt: Vector3 = boss.get("_toss_target")
			var bp := boss.global_position
			var mid := (bp + Vector3(0.0, _knight_h * 0.5, 0.0)).lerp(tt + Vector3(0.0, 0.8, 0.0), 0.45)
			_shot(Vector3(bp.x + _toss_side * 3.4 * _scale, 2.3, bp.z + 11.5 * _scale), mid, 58.0, false, 2.0)
			if st != ST_TOSS:
				_step = 4
				_t = 0.0
				_cam_cut = true
		4: # down the steps, seen from the floor
			var foot: Vector3 = hall.get("descend_to")
			_shot(foot + Vector3(-1.9, 0.7, 5.4) * _scale, _boss_look(0.58), 46.0, false, 3.0)
			if st == ST_ROAR:
				_step = 5
				_t = 0.0
				create_tween().tween_property(_card, "modulate:a", 1.0, 0.5)
				_sfx("reveal", 2.0, 0.7)
			elif st >= ST_PACE and st != ST_TOSS:
				_finish_intro()
		5: # the fighting stance, under his name
			var foot: Vector3 = hall.get("descend_to")
			_shot(foot + Vector3(1.6, 1.3, 6.2 - minf(_t * 0.25, 0.8)) * _scale, _boss_look(0.6), 44.0, false, 2.0)
			if st != ST_ROAR:
				_finish_intro()
	if _t > 30.0:
		_finish_intro()

func _finish_intro() -> void:
	if _mode != 1:
		return
	holds_wake = false
	if boss != null and is_instance_valid(boss):
		_boss_shadowed(false)
	_light_everything()
	_end_cutscene()
	if boss != null and is_instance_valid(boss) and _boss_state() == ST_DORMANT:
		boss.call("wake")

# ---------------------------------------------------------------- phase 2

## Called by the car when his half-health cutscene starts. True = this script stages it (bars, camera, player hold).
func phase2_started() -> bool:
	if boss == null or PlayerHealth.is_dead:
		return false
	if _dark:
		_light_everything()
	_mode = 2
	_plunged = false
	_pt = 0.0
	_push = 0.0
	_cut_drop = {}
	_cut_drop_started = false
	_begin_cutscene()
	return true

## Called by the car when his cutscene ends. True = handled here.
func phase2_finished() -> bool:
	if _mode != 2:
		return false
	_end_cutscene()
	_drops_on = true
	_next_drop = chandelier_drop_interval * 0.6
	return true

func _update_phase2(delta: float) -> void:
	var step := int(boss.get("_cut_step"))
	var bp := boss.global_position
	var fwd := Vector3(sin(boss.rotation.y), 0.0, cos(boss.rotation.y))
	if not _plunged:
		if step < 4:
			# The summon and the pick-up: the car's own three-quarter shot, pushing in.
			_push += delta * 0.35
			_want = car.call("_knight_shot", _push)
			_want_fov = 50.0
			_cam_rate = 3.0
		else:
			# The blade goes up: from the floor in front of him, looking up its length.
			var base: Transform3D = car.call("_knight_shot", 0.0)
			var out := base.origin - bp
			out.y = 0.0
			var eye := bp + out.normalized() * 7.6 * _scale + Vector3(0.0, 2.1, 0.0)
			_shot(eye, _boss_look(0.9), 58.0, false, 4.0)
		return
	_pt += delta
	if _pt < 0.55:
		return
	if not _cut_drop.is_empty() and _pt >= chandelier_first_drop_delay:
		if not _cut_drop_started:
			_cut_drop_started = true
			_cam_cut = true
			_start_drop(_cut_drop, 0.55)
		var fl := _w(_cut_drop["floor"] as Vector3)
		var away := 1.0 if fl.x <= 0.0 else -1.0
		_shot(fl + Vector3(away * 1.1, 1.3, 5.4) * _scale, fl + Vector3(0.0, 3.0 * _scale, 0.0), 60.0, false, 3.0)
	else:
		# Down the length of the nave while the windows go, one after another.
		if _pt - delta < 0.55:
			_cam_cut = true
		_shot(_w(Vector3(-0.6, 7.4, 18.4)), _w(Vector3(0.2, 8.6, -10.0)), 66.0, false, 3.0)

func _on_sword_plunged(at: Vector3) -> void:
	_plunged = true
	_plunge_at = at
	_pt = 0.0
	_shake(1.0)
	_sfx("crash", 2.0, 0.8)
	_blow_windows(at)
	_cut_drop = _pick_chandelier(true)

## Every pane goes, nearest the sword first; the gust that follows snuffs part of the candles.
func _blow_windows(from: Vector3) -> void:
	var order: Array = []
	var far := 0.01
	for g: Dictionary in _glass:
		var d := ((g["mi"] as MeshInstance3D).global_position - from).length()
		far = maxf(far, d)
		order.append([d, g])
	var shards := Kit.new()
	for row: Array in order:
		var g: Dictionary = row[1]
		var mi := g["mi"] as MeshInstance3D
		var delay := 0.12 + window_blow_duration * float(row[0]) / far
		var tw := create_tween()
		tw.tween_interval(delay)
		tw.tween_callback(_shatter.bind(g))
		# Shards that stay on the floor under the opening.
		var q := mi.mesh as QuadMesh
		var inward := mi.transform.basis.z.normalized()
		var along := mi.transform.basis.x.normalized()
		var foot := mi.position + inward * 0.9
		for i in 16:
			var p := foot + along * _rng.randf_range(-q.size.x * 0.6, q.size.x * 0.6) + inward * _rng.randf_range(-0.2, 2.6)
			shards.tint = JEWEL[_rng.randi() % JEWEL.size()]
			shards.box(&"kh_shard", Vector3(p.x, 0.013, p.z), Vector3(_rng.randf_range(0.05, 0.2), 0.01, _rng.randf_range(0.04, 0.14)), Basis(Vector3.UP, _rng.randf() * TAU), 0, 0.0)
	var holder := Node3D.new()
	holder.name = "BlownGlass"
	holder.visible = false
	_root.add_child(holder)
	shards.commit(holder, false, "BlownGlass")
	var tw2 := create_tween()
	tw2.tween_interval(window_blow_duration * 0.6)
	tw2.tween_callback(func() -> void: holder.visible = true)
	tw2.tween_interval(window_blow_duration * 0.5)
	tw2.tween_callback(_gust)
	# Colder, harder light once the weather is inside.
	if _env != null:
		var tw3 := create_tween().set_parallel(true)
		tw3.tween_property(_env, "ambient_light_color", _amb_col.lerp(Color(0.4, 0.5, 0.78), 0.6), 2.0)
		tw3.tween_property(_env, "volumetric_fog_density", _env.volumetric_fog_density * 1.6, 2.5)
	for s: Dictionary in _spots:
		create_tween().tween_property(s["l"], "light_energy", float(s["base"]) * 1.3, 1.5)

func _shatter(g: Dictionary) -> void:
	var mi := g["mi"] as MeshInstance3D
	if mi == null or not is_instance_valid(mi):
		return
	var sm := g["mat"] as ShaderMaterial
	var from := float(sm.get_shader_parameter("broken"))
	var to := maxf(from, window_broken_amount)
	create_tween().tween_method(func(v: float) -> void: sm.set_shader_parameter("broken", v), from, to, 0.16)
	var q := mi.mesh as QuadMesh
	# A burst of coloured glass thrown into the hall.
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 110
	p.lifetime = 1.3
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(q.size.x * 0.42, q.size.y * 0.42, 0.05)
	p.direction = Vector3(0, 0.15, 1)
	p.spread = 34.0
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 15.0
	p.gravity = Vector3(0, -15.0, 0)
	p.angular_velocity_min = -540.0
	p.angular_velocity_max = 540.0
	p.scale_amount_min = 0.35
	p.scale_amount_max = 1.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8, 1.0])
	ramp.colors = PackedColorArray([JEWEL[0] * 1.2, JEWEL[1] * 1.2, JEWEL[2] * 1.2, JEWEL[3] * 1.2, JEWEL[4] * 1.1, JEWEL[5] * 1.2])
	p.color_initial_ramp = ramp
	var qm := QuadMesh.new()
	qm.size = Vector2(0.045, 0.085)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.material = mat
	p.mesh = qm
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.transform = mi.transform
	_root.add_child(p)
	p.emitting = true
	get_tree().create_timer(3.0).timeout.connect(p.queue_free)
	# The flash of the night outside through the hole.
	var fl := OmniLight3D.new()
	fl.light_color = Color(0.75, 0.8, 1.0)
	fl.light_energy = 7.0
	fl.omni_range = 9.0
	fl.position = mi.position + mi.transform.basis.z.normalized() * 0.8
	_root.add_child(fl)
	var tw := create_tween()
	tw.tween_property(fl, "light_energy", 0.0, 0.55)
	tw.tween_callback(fl.queue_free)
	if from <= 0.35 and hall.has_method("_snow_in"):
		hall.call("_snow_in", mi.position - Vector3(0, q.size.y * 0.15, 0), mi.transform.basis.z.normalized(), mi.transform.basis.x.normalized(), q.size.x, q.size.y * 0.5, to)
	_sfx("glass", -3.0, _rng.randf_range(0.85, 1.25))
	_shake(0.35)

## The wind through the broken windows puts out part of the candles, so the fires on the floor carry the light.
func _gust() -> void:
	if gust_snuff_fraction <= 0.0:
		return
	for i in _rows.size():
		var l := (_rows[i]["row"] as Array)[0] as OmniLight3D
		if l == null or not is_instance_valid(l) or bool(l.get_meta("keep_lit", false)):
			continue
		if _rng.randf() < gust_snuff_fraction:
			create_tween().tween_method(func(v: float) -> void: _set_row(i, v), float(_rows[i]["level"]), 0.0, _rng.randf_range(0.2, 0.9))
	for f: Dictionary in _flames:
		var node := f["node"] as MeshInstance3D
		if node == null or not is_instance_valid(node) or bool(node.get_meta("keep_lit", false)):
			continue
		if _rng.randf() < gust_snuff_fraction:
			var tw := create_tween()
			tw.tween_property(node, "scale", node.scale * Vector3(1.6, 0.2, 1.0), _rng.randf_range(0.15, 0.6))
			tw.tween_callback(func() -> void: node.visible = false)

# ---------------------------------------------------------------- chandeliers

func _build_chandeliers() -> void:
	var hooks: Array = []
	var listed = hall.get("chandelier_hooks")
	if listed is Array:
		for h: Vector3 in listed:
			if h.z > -10.0:
				hooks.append(h)
	# Two more over the open floor before the dais, on chains of their own from the vault.
	var half := float(hall.NAVE_X) - float(hall.WALL_T) * 0.5
	for x: float in [-3.4, 3.4]:
		var top: Vector3 = hall.call("_vault_point", x, -7.6, half, float(hall.CLER_TOP), float(hall.VAULT_RISE))
		hooks.append(top - Vector3(0.0, 0.4, 0.0))
	for hk: Vector3 in hooks:
		_build_chandelier(hk)

func _build_chandelier(hook: Vector3) -> void:
	var R := chandelier_radius
	var crown_h := R * 1.45
	var root := Node3D.new()
	root.name = "Chandelier"
	root.position = Vector3(hook.x, 0.0, hook.z)
	_root.add_child(root)
	var k := Kit.new()
	# The chain it hangs from (stays behind when the wheel goes).
	k.tint = Color(0.4, 0.38, 0.38)
	k.chain(Vector3(0.0, hook.y, 0.0), Vector3(0.0, chandelier_height + crown_h, 0.0), 0.0, 0.1, &"iron")
	k.commit(root, false, "ChandelierChain")
	var wheel := Node3D.new()
	wheel.name = "Wheel"
	wheel.position = Vector3(0.0, chandelier_height, 0.0)
	root.add_child(wheel)
	var flames: Array = []
	var iron := Color(0.44, 0.42, 0.44)
	k.tint = iron
	# Two-tier wrought-iron wheel: outer band with a top rail, inner ring, hub with a drop finial.
	k.ring(&"iron", Vector3.ZERO, Vector3.UP, R, 0.05, 30, 6)
	k.ring(&"iron", Vector3(0, 0.17, 0), Vector3.UP, R, 0.028, 30, 5)
	k.ring(&"iron", Vector3(0, 0.34, 0), Vector3.UP, R * 0.5, 0.036, 20, 6)
	k.lathe(&"iron", Vector3(0, -0.62, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.035, 0.05), Vector2(0.02, 0.14), Vector2(0.085, 0.24), Vector2(0.11, 0.32), Vector2(0.06, 0.42), Vector2(0.045, 0.62), Vector2(0.1, 0.7), Vector2(0.1, 0.78), Vector2(0.04, 0.84), Vector2(0.035, 1.0)]), 10)
	k.ring(&"iron", Vector3(0, crown_h, 0), Vector3.UP, 0.13, 0.03, 12, 6)
	for i in 8:
		var a := TAU * float(i) / 8.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		var rim := dir * R
		k.tint = iron
		# Spoke: hub up to the inner ring, then out and down to the band.
		k.tube(&"iron", PackedVector3Array([Vector3(0, 0.3, 0), dir * R * 0.5 + Vector3(0, 0.34, 0), dir * R * 0.78 + Vector3(0, 0.2, 0), rim]), 0.024, 0.02, 5)
		# Scroll under the spoke and posts between band and rail.
		k.tube(&"iron", PackedVector3Array([dir * R * 0.5 + Vector3(0, 0.34, 0), dir * R * 0.62 + Vector3(0, 0.02, 0), dir * R * 0.8 + Vector3(0, -0.1, 0), dir * R * 0.92 + Vector3(0, -0.02, 0)]), 0.014, 0.01, 5)
		for j in 3:
			var a2 := a + TAU / 8.0 * (float(j) + 0.5) / 3.0
			var pp := Vector3(cos(a2), 0.0, sin(a2)) * R
			k.cyl(&"iron", pp, pp + Vector3(0, 0.17, 0), 0.012, 0.012, 4, false)
		# Spike under the band and the candle cup on a short bracket outside it.
		k.cyl(&"iron", rim + Vector3(0, -0.04, 0), rim + Vector3(0, -0.3, 0), 0.03, 0.0, 6, false)
		var cup := dir * (R + 0.16) + Vector3(0, 0.12, 0)
		k.tube(&"iron", PackedVector3Array([rim, dir * (R + 0.1) + Vector3(0, -0.05, 0), cup - Vector3(0, 0.04, 0)]), 0.016, 0.016, 5)
		k.lathe(&"iron", cup - Vector3(0, 0.05, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.075, 0.02), Vector2(0.085, 0.055), Vector2(0.055, 0.055)]), 8)
		flames.append(_candle(k, wheel, cup + Vector3(0, 0.005, 0), _rng.randf_range(0.16, 0.34)))
		k.tint = iron
		if i % 2 == 0:
			k.chain(Vector3(0, crown_h, 0), rim + Vector3(0, 0.17, 0), 0.0, 0.07, &"iron")
			var cup2 := dir.rotated(Vector3.UP, TAU / 16.0) * R * 0.5 + Vector3(0, 0.4, 0)
			k.lathe(&"iron", cup2 - Vector3(0, 0.03, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.06, 0.015), Vector2(0.07, 0.04), Vector2(0.045, 0.04)]), 8)
			flames.append(_candle(k, wheel, cup2 + Vector3(0, 0.01, 0), _rng.randf_range(0.2, 0.38)))
	k.tint = Color(1, 1, 1)
	k.commit(wheel, true, "ChandelierWheel")
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.3)
	light.light_energy = chandelier_light_energy
	light.omni_range = 11.0
	light.omni_attenuation = 1.2
	light.light_volumetric_fog_energy = 0.8
	light.position = Vector3(0.0, 0.45, 0.0)
	wheel.add_child(light)
	var row := [light, chandelier_light_energy, _rng.randf() * 50.0]
	(hall.get("flicker") as Array).append(row)
	_chandeliers.append({"root": root, "wheel": wheel, "light": light, "row": row, "flames": flames, "floor": Vector3(hook.x, 0.0, hook.z), "state": 0, "t": 0.0, "warn": chandelier_warning_time})

## One guttering candle with its flame (the flame joins the hall's list so the entrance can light it).
func _candle(k: Kit, parent: Node3D, p: Vector3, h: float) -> MeshInstance3D:
	k.tint = Color(_rng.randf_range(0.82, 0.95), _rng.randf_range(0.76, 0.86), _rng.randf_range(0.6, 0.72))
	var r := _rng.randf_range(0.034, 0.05)
	k.cyl(&"kh_wax", p, p + Vector3(0, h, 0), r, r * 0.95, 8, true)
	for i in 3:
		var a := _rng.randf() * TAU
		k.ball(&"kh_wax", p + Vector3(cos(a) * r, h - _rng.randf_range(0.02, h * 0.7), sin(a) * r), Vector3(0.014, _rng.randf_range(0.03, 0.07), 0.014), 5, 3)
	var fh := 0.13
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(fh * 0.55, fh)
	q.center_offset = Vector3(0, fh * 0.5, 0)
	mi.mesh = q
	mi.material_override = M.flame(_rng.randf() * 10.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = p + Vector3(0, h + 0.005, 0)
	parent.add_child(mi)
	(hall.get("flames") as Array).append(mi)
	return mi

## The next one to go: in the cutscene the one furthest from Space Nomad, in the fight the one nearest.
func _pick_chandelier(for_cutscene: bool) -> Dictionary:
	var best: Dictionary = {}
	var best_d := -1.0
	for ch: Dictionary in _chandeliers:
		if int(ch["state"]) != 0:
			continue
		var fl := _w(ch["floor"] as Vector3)
		var d := Vector2(fl.x - player.global_position.x, fl.z - player.global_position.z).length() if player != null else 0.0
		if for_cutscene:
			# Not on top of him or of the player: it has to be seen to fall.
			var db := Vector2(fl.x - boss.global_position.x, fl.z - boss.global_position.z).length()
			if db < 3.5 * _scale or d < chandelier_impact_radius * _scale + 1.0:
				continue
			# Prefer the nave ones: they sit in the long shot.
			var score := d + (6.0 if absf((ch["floor"] as Vector3).x) < 1.0 else 0.0)
			if score > best_d:
				best_d = score
				best = ch
		elif best_d < 0.0 or d < best_d:
			best_d = d
			best = ch
	return best

func _start_drop(ch: Dictionary, warn: float) -> void:
	if ch.is_empty() or int(ch["state"]) != 0:
		return
	ch["state"] = 1
	ch["t"] = 0.0
	ch["warn"] = warn
	_sfx("creak", 0.0, _rng.randf_range(0.85, 1.1))
	# Dust and grit shaken out of the vault.
	var wheel := ch["wheel"] as Node3D
	var p := CPUParticles3D.new()
	p.amount = 40
	p.lifetime = 1.2
	p.one_shot = true
	p.explosiveness = 0.3
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.25
	p.direction = Vector3.DOWN
	p.spread = 14.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.0
	p.gravity = Vector3(0, -6.0, 0)
	p.color = Color(0.7, 0.66, 0.62, 0.7)
	p.mesh = _puff_mesh(0.07)
	p.position = Vector3(0.0, chandelier_radius * 1.45 + 0.4, 0.0)
	wheel.add_child(p)
	p.emitting = true

func _update_chandeliers(delta: float) -> void:
	for ch: Dictionary in _chandeliers:
		var state := int(ch["state"])
		if state != 1 and state != 2:
			continue
		var wheel := ch["wheel"] as Node3D
		ch["t"] = float(ch["t"]) + delta
		var t := float(ch["t"])
		if state == 1:
			# The chain groans and the wheel swings; its candles gutter.
			var amp := 0.05 + 0.1 * clampf(t / maxf(float(ch["warn"]), 0.1), 0.0, 1.0)
			wheel.rotation = Vector3(sin(t * 5.3) * amp, wheel.rotation.y + delta * 0.6, sin(t * 4.1 + 1.0) * amp)
			(ch["row"] as Array)[1] = chandelier_light_energy * (0.55 + 0.45 * absf(sin(t * 17.0)))
			if t >= float(ch["warn"]):
				ch["state"] = 2
				ch["t"] = 0.0
				_sfx("snap", 0.0, 1.0)
		else:
			var drop := chandelier_height - 0.25
			var y := chandelier_height - 0.5 * 16.0 * t * t
			wheel.position.y = maxf(y, chandelier_height - drop)
			wheel.rotation.x += delta * 0.9
			wheel.rotation.z -= delta * 0.5
			if y <= chandelier_height - drop:
				_crash(ch)

func _crash(ch: Dictionary) -> void:
	ch["state"] = 3
	var wheel := ch["wheel"] as Node3D
	var fl := ch["floor"] as Vector3
	for f in ch["flames"]:
		(hall.get("flames") as Array).erase(f)
	(hall.get("flicker") as Array).erase(ch["row"])
	wheel.queue_free()
	_shake(0.9)
	_sfx("crash", 3.0, _rng.randf_range(0.9, 1.1))
	_impact_fx(fl)
	_build_wreck(fl)
	# Anyone under it takes the weight of it.
	if player != null:
		var at := _w(fl)
		var gap := Vector2(player.global_position.x - at.x, player.global_position.z - at.z)
		if gap.length() <= chandelier_impact_radius * _scale and _hurt(chandelier_impact_damage):
			var away := Vector3(gap.x, 0.0, gap.y)
			player.velocity += (away.normalized() if away.length() > 0.05 else Vector3.BACK) * 9.0
			if player.has_method("play_action_clip"):
				player.call("play_action_clip", &"hit_chest", 1.0)

func _puff_mesh(size: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = hall.call("_snow_texture") if hall.has_method("_snow_texture") else null
	q.material = m
	return q

func _impact_fx(fl: Vector3) -> void:
	# Sparks thrown out along the floor, and a ring of dust.
	var sp := CPUParticles3D.new()
	sp.one_shot = true
	sp.explosiveness = 1.0
	sp.amount = 90
	sp.lifetime = 1.1
	sp.direction = Vector3.UP
	sp.spread = 80.0
	sp.initial_velocity_min = 3.0
	sp.initial_velocity_max = 10.0
	sp.gravity = Vector3(0, -12.0, 0)
	sp.scale_amount_min = 0.4
	sp.scale_amount_max = 1.2
	var ramp := Gradient.new()
	ramp.set_color(0, Color(3.0, 1.9, 0.7, 1.0))
	ramp.set_color(1, Color(1.6, 0.3, 0.05, 0.0))
	sp.color_ramp = ramp
	sp.mesh = _puff_mesh(0.07)
	sp.position = fl + Vector3(0, 0.3, 0)
	_root.add_child(sp)
	sp.emitting = true
	get_tree().create_timer(2.0).timeout.connect(sp.queue_free)
	var du := CPUParticles3D.new()
	du.one_shot = true
	du.explosiveness = 0.9
	du.amount = 46
	du.lifetime = 1.8
	du.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	du.emission_ring_axis = Vector3.UP
	du.emission_ring_radius = chandelier_radius
	du.emission_ring_inner_radius = chandelier_radius * 0.6
	du.emission_ring_height = 0.1
	du.direction = Vector3.UP
	du.spread = 85.0
	du.initial_velocity_min = 1.0
	du.initial_velocity_max = 3.6
	du.gravity = Vector3(0, 0.3, 0)
	du.damping_min = 1.5
	du.damping_max = 2.5
	du.scale_amount_min = 6.0
	du.scale_amount_max = 14.0
	var r2 := Gradient.new()
	r2.set_color(0, Color(0.5, 0.46, 0.44, 0.5))
	r2.set_color(1, Color(0.3, 0.28, 0.28, 0.0))
	du.color_ramp = r2
	du.mesh = _puff_mesh(0.12)
	du.position = fl + Vector3(0, 0.2, 0)
	_root.add_child(du)
	du.emitting = true
	get_tree().create_timer(3.0).timeout.connect(du.queue_free)

## Burning wreckage where a chandelier came down: the snapped wheel, its chain, spilt candles, split flagstones and fire.
func _build_wreck(fl: Vector3) -> void:
	var R := chandelier_radius
	var node := Node3D.new()
	node.name = "ChandelierWreck"
	node.position = fl
	node.rotation.y = _rng.randf() * TAU
	_root.add_child(node)
	# Scorched floor.
	var scorch := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE * wreck_burn_radius * 2.3
	scorch.mesh = pm
	var sg := Gradient.new()
	sg.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	sg.colors = PackedColorArray([Color(0.02, 0.015, 0.012, 0.92), Color(0.04, 0.03, 0.025, 0.7), Color(0.05, 0.04, 0.03, 0.0)])
	var st := GradientTexture2D.new()
	st.gradient = sg
	st.fill = GradientTexture2D.FILL_RADIAL
	st.fill_from = Vector2(0.5, 0.5)
	st.fill_to = Vector2(1.0, 0.5)
	var sm := StandardMaterial3D.new()
	sm.albedo_texture = st
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.roughness = 1.0
	scorch.material_override = sm
	scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scorch.position = Vector3(0, 0.02, 0)
	node.add_child(scorch)
	var k := Kit.new()
	var iron := Color(0.36, 0.33, 0.33)
	k.tint = iron
	# The band, snapped in two: the larger part flat and buckled, the smaller reared up on its spokes.
	var arc_a := PackedVector3Array()
	for i in 15:
		var a := deg_to_rad(215.0) * float(i) / 14.0
		arc_a.append(Vector3(cos(a) * R * 1.03, 0.06 + 0.07 * absf(sin(a * 2.3)), sin(a) * R * 0.94))
	k.tube(&"iron", arc_a, 0.05, 0.05, 6)
	var lean := Basis(Vector3(1, 0, 0.3).normalized(), deg_to_rad(38.0))
	var arc_b := PackedVector3Array()
	for i in 9:
		var a := deg_to_rad(232.0 + 108.0 * float(i) / 8.0)
		arc_b.append(lean * Vector3(cos(a) * R, 0.0, sin(a) * R) + Vector3(0.15, 0.5, -0.1))
	k.tube(&"iron", arc_b, 0.05, 0.05, 6)
	k.tube(&"iron", PackedVector3Array([arc_b[2], Vector3(0.1, 0.3, -0.25), Vector3(0.0, 0.08, 0.0)]), 0.024, 0.02, 5)
	k.tube(&"iron", PackedVector3Array([arc_b[6], Vector3(0.25, 0.34, -0.3), Vector3(0.1, 0.07, -0.05)]), 0.024, 0.02, 5)
	# Inner ring thrown clear, the hub on its side, bent spokes.
	k.ring(&"iron", Vector3(-0.35, 0.09, 0.3), (Vector3.UP + Vector3(0.25, 0, 0.12)).normalized(), R * 0.5, 0.036, 18, 6)
	k.lathe(&"iron", Vector3(0.2, 0.1, 0.15), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.035, 0.05), Vector2(0.085, 0.24), Vector2(0.11, 0.32), Vector2(0.06, 0.42), Vector2(0.045, 0.62), Vector2(0.1, 0.7), Vector2(0.04, 0.84)]), 10, Basis(Vector3.RIGHT, deg_to_rad(82.0)))
	for i in 6:
		var a := _rng.randf() * TAU
		var d := Vector3(cos(a), 0.0, sin(a))
		var from := d * _rng.randf_range(0.15, 0.5)
		k.tube(&"iron", PackedVector3Array([from + Vector3(0, 0.05, 0), from + d * R * 0.3 + Vector3(0, _rng.randf_range(0.05, 0.32), 0), from + d * R * _rng.randf_range(0.5, 0.75) + Vector3(0, 0.04, 0)]), 0.024, 0.018, 5)
	# The chain it hung from, heaped where it landed.
	var prev := Vector3(0.3, 0.05, -0.2)
	for i in 4:
		var a := _rng.randf() * TAU
		var nxt := Vector3(cos(a), 0.0, sin(a)) * _rng.randf_range(0.4, R * 1.15)
		nxt.y = 0.05
		k.chain(prev, nxt, 0.0, 0.07, &"iron")
		prev = nxt
	# Split flagstones heaved up around the impact.
	for i in 9:
		var a := TAU * float(i) / 9.0 + _rng.randf_range(-0.25, 0.25)
		var rr := R * _rng.randf_range(0.55, 1.25)
		k.tint = Color(0.5, 0.48, 0.52) * _rng.randf_range(0.6, 1.0)
		var b := Basis(Vector3.UP, a) * Basis(Vector3.FORWARD, _rng.randf_range(0.15, 0.6)) * Basis(Vector3.RIGHT, _rng.randf_range(-0.3, 0.3))
		k.box(&"kh_slab", Vector3(cos(a) * rr, _rng.randf_range(0.04, 0.12), sin(a) * rr), Vector3(_rng.randf_range(0.3, 0.6), _rng.randf_range(0.07, 0.12), _rng.randf_range(0.22, 0.46)), b, 0, 0.02)
	for i in 14:
		var a := _rng.randf() * TAU
		var rr := R * _rng.randf_range(0.3, 1.5)
		k.tint = Color(0.46, 0.44, 0.49) * _rng.randf_range(0.6, 1.0)
		k.ball(&"kh_rubble", Vector3(cos(a) * rr, 0.03, sin(a) * rr), Vector3(_rng.randf_range(0.04, 0.11), _rng.randf_range(0.03, 0.07), _rng.randf_range(0.04, 0.1)), 6, 4, Basis(Vector3.UP, _rng.randf() * TAU))
	# Spilt candles and wax.
	for i in 11:
		var a := _rng.randf() * TAU
		var rr := R * _rng.randf_range(0.25, 1.45)
		var p := Vector3(cos(a) * rr, 0.045, sin(a) * rr)
		var along := Vector3(cos(a * 3.1), 0.0, sin(a * 3.1))
		var len := _rng.randf_range(0.12, 0.3)
		k.tint = Color(_rng.randf_range(0.82, 0.95), _rng.randf_range(0.76, 0.86), _rng.randf_range(0.6, 0.72))
		k.cyl(&"kh_wax", p, p + along * len, 0.042, 0.04, 8, true)
		if i % 2 == 0:
			k.ball(&"kh_wax", p + along * len * 0.5 - Vector3(0, 0.035, 0), Vector3(_rng.randf_range(0.08, 0.16), 0.012, _rng.randf_range(0.06, 0.12)), 8, 3)
	k.tint = Color(1, 1, 1)
	k.commit(node, true, "ChandelierWreck")
	# Fire: crossed flame sheets of different heights along the wreck, embers and smoke above.
	for i in 6:
		var a := TAU * float(i) / 6.0 + _rng.randf_range(-0.4, 0.4)
		var rr := 0.0 if i == 0 else R * _rng.randf_range(0.35, 0.95)
		var h := _rng.randf_range(0.9, 1.5) if i == 0 else _rng.randf_range(0.45, 1.05)
		for turn: float in [0.0, PI * 0.5]:
			var mi := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(h * 0.62, h)
			q.center_offset = Vector3(0, h * 0.5, 0)
			mi.mesh = q
			mi.material_override = M.flame(_rng.randf() * 10.0, 0.85)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = Vector3(cos(a) * rr, 0.04, sin(a) * rr)
			mi.rotation.y = turn + a
			node.add_child(mi)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.2)
	light.light_energy = 0.0
	light.omni_range = 10.0
	light.omni_attenuation = 1.2
	light.shadow_enabled = true
	light.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	light.light_volumetric_fog_energy = 1.2
	light.position = Vector3(0, 1.0, 0)
	light.set_meta("keep_lit", true)
	node.add_child(light)
	(hall.get("flicker") as Array).append([light, 3.4, _rng.randf() * 50.0])
	var em := CPUParticles3D.new()
	em.amount = 36
	em.lifetime = 2.2
	em.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	em.emission_sphere_radius = R * 0.7
	em.direction = Vector3.UP
	em.spread = 18.0
	em.initial_velocity_min = 0.8
	em.initial_velocity_max = 2.6
	em.gravity = Vector3(0, 0.6, 0)
	var er := Gradient.new()
	er.set_color(0, Color(3.0, 1.5, 0.4, 1.0))
	er.set_color(1, Color(1.2, 0.2, 0.05, 0.0))
	em.color_ramp = er
	em.mesh = _puff_mesh(0.045)
	em.position = Vector3(0, 0.4, 0)
	node.add_child(em)
	var smk := CPUParticles3D.new()
	smk.amount = 18
	smk.lifetime = 3.6
	smk.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smk.emission_sphere_radius = R * 0.5
	smk.direction = Vector3.UP
	smk.spread = 10.0
	smk.initial_velocity_min = 0.7
	smk.initial_velocity_max = 1.5
	smk.gravity = Vector3(0, 0.4, 0)
	smk.scale_amount_min = 5.0
	smk.scale_amount_max = 11.0
	var sr := Gradient.new()
	sr.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	sr.colors = PackedColorArray([Color(0.1, 0.08, 0.08, 0.0), Color(0.1, 0.09, 0.09, 0.28), Color(0.12, 0.11, 0.12, 0.0)])
	smk.color_ramp = sr
	smk.mesh = _puff_mesh(0.14)
	smk.position = Vector3(0, 1.1, 0)
	node.add_child(smk)
	# It blocks the floor: for Space Nomad a solid, for the knight one more thing to walk round.
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = wreck_collision_radius
	cyl.height = 0.9
	shape.shape = cyl
	shape.position = Vector3(0, 0.45, 0)
	body.add_child(shape)
	node.add_child(body)
	var at := _w(fl)
	(hall.get("obstacles") as Array).append([Vector2(at.x, at.z), (wreck_collision_radius + 0.55) * _scale])
	_wrecks.append({"pos": at, "node": node})

# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	_time += delta
	if car == null or hall == null:
		return
	if _wait >= 0.0 and _mode == 0:
		_wait -= delta
		if _wait < 0.0:
			if holds_wake and boss != null and is_instance_valid(boss) and _boss_state() == ST_DORMANT and not PlayerHealth.is_dead:
				_start_intro()
			else:
				holds_wake = false
				if boss != null and is_instance_valid(boss):
					_boss_shadowed(false)
				_light_everything()
	if _mode == 1:
		_update_intro(delta)
	elif _mode == 2 and boss != null and is_instance_valid(boss):
		_update_phase2(delta)
	_update_camera(delta)
	_update_chandeliers(delta)
	if _fight_over or player == null or PlayerHealth.is_dead:
		return
	# The rest come down one at a time while the fight goes on.
	if _drops_on and not active:
		_next_drop -= delta
		if _next_drop <= 0.0:
			var ch := _pick_chandelier(false)
			if ch.is_empty():
				_drops_on = false
			else:
				_start_drop(ch, chandelier_warning_time)
				_next_drop = chandelier_drop_interval
	# Standing in the fire burns.
	if not _wrecks.is_empty() and not active:
		_burn_t -= delta
		if _burn_t <= 0.0:
			_burn_t = wreck_burn_tick
			for wr: Dictionary in _wrecks:
				var at: Vector3 = wr["pos"]
				if Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length() <= wreck_burn_radius * _scale and player.global_position.y < 2.2:
					_hurt(wreck_burn_damage)
					break

func _on_boss_defeated(_b: Node3D) -> void:
	_fight_over = true
	_drops_on = false
	if _mode != 0:
		_end_cutscene()

# ---------------------------------------------------------------- sound

func _tone(f0: float, f1: float, dur: float, noise: float, decay: float, ring: float = 0.0) -> AudioStreamWAV:
	var rate := 22050
	var n := int(dur * float(rate))
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph := 0.0
	var lp := 0.0
	var r := RandomNumberGenerator.new()
	r.seed = int(f0 * 131.0 + dur * 977.0)
	for i in n:
		var u := float(i) / float(n)
		var f := lerpf(f0, f1, u)
		ph += TAU * f / float(rate)
		var nz := r.randf_range(-1.0, 1.0)
		lp = lerpf(lp, nz, clampf(f / 3000.0 + ring, 0.02, 1.0))
		var s := sin(ph) * (1.0 - noise) + lp * noise
		if ring > 0.0:
			s += sin(ph * 2.76) * 0.3 + sin(ph * 5.4) * 0.2
		s *= pow(1.0 - u, decay) * minf(float(i) / 60.0, 1.0)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

func _make_sounds() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_snd["ignite"] = _tone(180.0, 70.0, 0.5, 0.85, 2.2)          # a wick catching: a soft rush of air
	_snd["reveal"] = _tone(58.0, 40.0, 2.2, 0.25, 1.4)           # low swell under the reveal
	_snd["glass"] = _tone(3400.0, 5200.0, 0.7, 0.75, 2.6, 0.5)   # a pane going
	_snd["creak"] = _tone(210.0, 150.0, 1.2, 0.35, 0.6, 0.12)    # the chain taking the strain
	_snd["snap"] = _tone(900.0, 300.0, 0.18, 0.6, 2.0, 0.3)      # a link letting go
	_snd["crash"] = _tone(95.0, 32.0, 1.1, 0.7, 1.8, 0.08)       # iron on stone
	for i in 4:
		var v := AudioStreamPlayer.new()
		v.bus = "Master"
		add_child(v)
		_voices.append(v)

func _sfx(key: String, db: float, pitch: float = 1.0) -> void:
	if not _snd.has(key) or _voices.is_empty():
		return
	var pick := _voices[0]
	for v in _voices:
		if not v.playing:
			pick = v
			break
	pick.stream = _snd[key]
	pick.volume_db = db - 8.0
	pick.pitch_scale = pitch
	pick.play()
