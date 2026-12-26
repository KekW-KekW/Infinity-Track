extends Node3D
## Undead Asylum return visit (asylum_return_car_1): staging for the UNDEAD DEMON fight. Child "DemonCinematics" of the
## event node (scripts/asylum_demon_event.gd), which owns the phases and the boss; this script owns everything you see
## around them. All positions are hall metres unless they say otherwise (the car scales the hall node).
##   Entrance   The courtyard is quiet in the rain. Past intro_trigger_distance the cutscene starts: grit trickles off the
##              arcade, the clay pots rattle, a winged shadow crosses the flagstones, and the demon drops from the roofline
##              onto the spot in front of Space Nomad. The floor cracks under him, every pot within pot_shatter_radius
##              bursts, the portcullis behind Space Nomad slams down, and the name card comes up on the landing.
##   Pillars    Four free-standing stone pillars in the courtyard (phase 1 only). A WINGED LUNGE that runs into one
##              smashes it (drums tumble, a stump is left) and stuns him; each one spent is cover gone.
##   Floor break  At half health he is ENRAGED: he rears up and roars (the ember in his hide stays lit from here on),
##              rushes on his wings to the middle of the weak flagstones, raises the greataxe and holds it there while it
##              takes fire (floor_rumble_duration: light builds, sparks stream up the blade, glowing cracks creep out,
##              the floor judders), then slams it down and the whole middle of the hall drops to the cells with them.
##   Sky dive   While he is in the air the screen brightens the nearer he gets (dive_flash_max at impact, then a white
##              flash). On impact the vault ring round the shaft comes down, the floor is cratered, torches gutter.
## Letterbox, name card and cutscene camera follow the other boss rooms (skip with Space / Enter / Esc). Every number is
## pushed in by the car from its "Undead Demon: ..." export groups (TUNABLES).

const PlayerHealth := preload("res://scripts/player_health.gd")
const CheatState := preload("res://scripts/cheats.gd")
const Kit := preload("res://scripts/pirate_kit.gd")
const M := preload("res://scripts/asylum_materials.gd")
const Court := preload("res://scripts/asylum_courtyard.gd")
const Canal := preload("res://scripts/asylum_canal.gd")
const DemonScript := preload("res://scripts/asylum_demon_boss.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"
const TUNABLES: PackedStringArray = ["demon_intro_cinematic_enabled", "intro_trigger_distance", "intro_quiet_time", "intro_shadow_time",
	"intro_drop_height", "intro_land_distance", "intro_name_hold", "pot_shatter_radius", "demon_intro_title", "demon_intro_subtitle",
	"cutscene_letterbox_height", "rain_enabled", "rain_amount", "rain_volume", "pillars_enabled", "pillar_count", "pillar_height",
	"pillar_radius", "floor_break_cinematic_enabled", "dive_flash_max", "dive_flash_fade_time", "dive_breaks_vault",
	"dive_rubble_count"]
## Where the pillars stand (x, z): clear of the weak flagstones, the rubble mounds, the fallen column and the stump.
const PILLAR_SPOTS := [Vector2(-6.6, 3.0), Vector2(6.9, -4.0), Vector2(-5.6, 9.6), Vector2(6.4, 13.6)]
const GATE_Z := Court.Z_S - 0.72
const GATE_HW := 1.9
const GATE_H := 4.3
const SLAM_SPEED := 1.35 ## playback speed of the floor-breaking chop once the charge lets go

var demon_intro_cinematic_enabled: bool = true
var intro_trigger_distance: float = 5.0
var intro_quiet_time: float = 3.0
var intro_shadow_time: float = 1.8
var intro_drop_height: float = 20.0
var intro_land_distance: float = 7.0
var intro_name_hold: float = 3.4
var pot_shatter_radius: float = 9.0
var demon_intro_title: String = "UNDEAD DEMON"
var demon_intro_subtitle: String = "LAST WARDEN OF THE ASYLUM"
var cutscene_letterbox_height: float = 86.0
var rain_enabled: bool = true
var rain_amount: int = 1500
var rain_volume: float = 0.5
var pillars_enabled: bool = true
var pillar_count: int = 4
var pillar_height: float = 5.4
var pillar_radius: float = 0.55
var floor_break_cinematic_enabled: bool = true
var dive_flash_max: float = 0.85
var dive_flash_fade_time: float = 1.5
var dive_breaks_vault: bool = true
var dive_rubble_count: int = 46

var active: bool = false
var ev: Node
var car: Node3D
var hall: Node3D
var court: RefCounted
var canal: Canal
var hole: Rect2
var player: CharacterBody3D
var boss: Node3D
var font: Font
## Pillars: {"node", "body", "stump", "pos" (hall), "alive"} in PILLAR_SPOTS order.
var pillars: Array[Dictionary] = []

var _kind: String = ""
var _t: float = 0.0
var _time: float = 0.0
var _flags: Dictionary = {}
var _cam: Camera3D
var _shake: float = 0.0
var _layer: CanvasLayer
var _bar_top: ColorRect
var _bar_bottom: ColorRect
var _card: Control
var _card_tween: Tween
var _flash: ColorRect
var _flash_a: float = 0.0
var _rain: GPUParticles3D
var _shaft_rain: GPUParticles3D
var _rain_snd: AudioStreamPlayer
var _gate: Node3D
var _gate_up_y: float = 0.0
var _gate_down: bool = false
var _shadow: MeshInstance3D
var _land: Vector3 = Vector3.ZERO     # hall metres
var _touch_t: float = -1.0
var _rattle: Array = []               # [pot, base rotation]
var _pending_pots: Array = []         # [time, pot, dir]
var _pieces: Array[Dictionary] = []
var _break_center: Vector3 = Vector3.ZERO
var _stage: int = 0
var _stage_t: float = 0.0
var _charge_time: float = 2.6
var _axe_light: OmniLight3D
var _court_cracks: Array[Node] = []
static var _snd: Dictionary = {}
static var _dot: GradientTexture2D

# ---------------------------------------------------------------- setup

func setup(event: Node, car_node: Node3D, hall_node: Node3D, courtyard: RefCounted, canal_ref: Canal, hole_rect: Rect2) -> void:
	ev = event
	hole = hole_rect
	car = car_node
	hall = hall_node
	court = courtyard
	canal = canal_ref
	player = car.get("player") as CharacterBody3D
	boss = ev.get("boss") as Node3D
	if ResourceLoader.exists(FONT_PATH):
		font = load(FONT_PATH) as Font
	M.register()
	_build_overlay()
	_build_gate()
	_build_shadow()
	if rain_enabled:
		_build_rain()
	if pillars_enabled:
		_build_pillars()

func _g(p: Vector3) -> Vector3:
	return hall.to_global(p)

func _s() -> float:
	return hall.scale.x

func _boss_ok() -> bool:
	return boss != null and is_instance_valid(boss) and bool(boss.get("alive"))

func _can_play() -> bool:
	return player != null and is_instance_valid(player) and not PlayerHealth.is_dead and not bool(car.get("is_exiting"))

func _once(key: String) -> bool:
	if _flags.has(key):
		return false
	_flags[key] = true
	return true

func _player_hall() -> Vector3:
	return hall.to_local(player.global_position)

func _boss_hall() -> Vector3:
	return hall.to_local(boss.global_position)

# ---------------------------------------------------------------- overlay: letterbox, name card, dive glare

func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "DemonCinematicLayer"
	_layer.layer = 7
	add_child(_layer)
	_flash = ColorRect.new()
	_flash.name = "DiveGlare"
	_flash.color = Color(1.0, 0.94, 0.82, 0.0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_flash)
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
	_card.offset_left = -560.0
	_card.offset_right = 560.0
	_card.offset_top = -250.0
	_card.offset_bottom = -110.0
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.modulate.a = 0.0
	_layer.add_child(_card)
	var title := _label(CheatState.display_name(demon_intro_title), 58, Color(1.0, 0.86, 0.72), Color(0.2, 0.04, 0.02), 10)
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_bottom = 74.0
	_card.add_child(title)
	for e: float in [-1.0, 1.0]:
		var rule := ColorRect.new()
		rule.color = Color(0.86, 0.3, 0.12, 0.9)
		rule.set_anchors_preset(Control.PRESET_CENTER_TOP)
		rule.offset_left = -250.0 if e < 0.0 else 16.0
		rule.offset_right = -16.0 if e < 0.0 else 250.0
		rule.offset_top = 82.0
		rule.offset_bottom = 84.0
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card.add_child(rule)
	var gem := ColorRect.new()
	gem.color = Color(1.0, 0.7, 0.4)
	gem.set_anchors_preset(Control.PRESET_CENTER_TOP)
	gem.offset_left = -5.0
	gem.offset_right = 5.0
	gem.offset_top = 78.0
	gem.offset_bottom = 88.0
	gem.rotation = PI * 0.25
	gem.pivot_offset = Vector2(5.0, 5.0)
	gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(gem)
	var sub := _label(demon_intro_subtitle, 22, Color(0.96, 0.62, 0.42), Color(0.1, 0.02, 0.0), 6)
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
	_card_tween.tween_property(_card, "modulate:a", 1.0, 0.6)
	_card_tween.tween_interval(hold)
	_card_tween.tween_property(_card, "modulate:a", 0.0, 0.7)

func _set_hud(on: bool) -> void:
	var h := car.get("hud") as CanvasLayer
	if h != null:
		h.visible = on
	var hh := car.get_node_or_null("HealthHUD") as CanvasLayer
	if hh != null:
		hh.visible = on

# ---------------------------------------------------------------- cutscene plumbing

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
	_cam.name = "DemonCutsceneCam"
	_cam.far = 400.0
	add_child(_cam)
	if pcam != null:
		pcam.h_offset = 0.0
		pcam.v_offset = 0.0
		_cam.global_transform = pcam.global_transform
		_cam.fov = pcam.fov
	_cam.make_current()

func _finish() -> void:
	if not active:
		return
	var kind := _kind
	active = false
	_kind = ""
	_set_hud(true)
	_set_letterbox(false)
	if _card_tween != null and _card_tween.is_valid() and _card.modulate.a > 0.0 and kind != "intro":
		_card_tween.kill()
		_card_tween = create_tween()
		_card_tween.tween_property(_card, "modulate:a", 0.0, 0.3)
	var pcam := player.get("player_camera") as Camera3D if player != null else null
	if pcam != null:
		pcam.make_current()
	if _cam != null:
		_cam.queue_free()
		_cam = null
	if player != null and player.has_method("set_controls_enabled") and not PlayerHealth.is_dead and not bool(car.get("is_exiting")):
		player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	if kind == "intro":
		_finish_intro()
	elif kind == "break":
		ev.call("finish_floor_break")

func _unhandled_input(event: InputEvent) -> void:
	if not active or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_SPACE or key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_finish()

## Camera at `eye` looking at `target` (both hall metres), with the cutscene shake on top.
func _look(eye: Vector3, target: Vector3, fov: float) -> void:
	if _cam == null:
		return
	var sh := Vector3.ZERO
	if _shake > 0.001:
		sh = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake
	var e := _g(eye) + sh
	var dir := _g(target) + sh * 0.5 - e
	if dir.length_squared() < 0.0001 or absf(dir.normalized().y) > 0.995:
		return
	_cam.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), e)
	_cam.fov = fov

func add_shake(v: float) -> void:
	_shake = maxf(_shake, v)

func _process(delta: float) -> void:
	_time += delta
	_shake = move_toward(_shake, 0.0, delta * 0.4)
	if active:
		if not _can_play():
			_finish()
		else:
			_t += delta
			if _kind == "intro":
				_intro_step(delta)
			elif _kind == "break":
				_break_step(delta)
	_update_pots(delta)
	_update_pieces(delta)
	_update_glare(delta)
	_update_rain()

# ---------------------------------------------------------------- entrance

## Where he will land: intro_land_distance up the walk from Space Nomad, kept on the open flagstones.
func _pick_landing() -> Vector3:
	var pp := _player_hall()
	return Vector3(clampf(pp.x * 0.4, -2.0, 2.0), 0.0, clampf(pp.z - intro_land_distance, Court.TER_Z0 + 4.0, 15.0))

func start_intro() -> void:
	_land = _pick_landing()
	_touch_t = -1.0
	if not demon_intro_cinematic_enabled or not _can_play():
		# No cutscene: he simply drops in; the landing still cracks the floor, breaks the pots and shuts the gate.
		_flags.clear()
		_drop_boss()
		return
	_begin("intro")
	_gather_rattle()

func _gather_rattle() -> void:
	_rattle.clear()
	for pot: Node3D in court.get("pots"):
		if is_instance_valid(pot) and bool(pot.get("alive")):
			_rattle.append([pot, pot.rotation])

func _drop_boss() -> void:
	if boss == null or not is_instance_valid(boss) or int(boss.get("state")) != DemonScript.State.WAITING:
		return
	var from := Vector3(_land.x + 1.5, intro_drop_height, _land.z - 5.0)
	ev.call("drop_boss_into_courtyard", from, _land)

func _intro_step(_delta: float) -> void:
	var pp := _player_hall()
	var q := maxf(intro_quiet_time, 0.4)
	var sh := maxf(intro_shadow_time, 0.3)
	if _t < q:
		# The quiet: grit trickling off the arcade, the pots beginning to rattle.
		var u := _t / q
		if _once("grit"):
			_trickle(Vector3(10.6, 9.5, pp.z - 3.4), 6.5)
			_trickle(Vector3(-10.4, 9.5, pp.z - 8.0), 6.5)
			_sfx("debris", Vector3(10.6, 2.0, pp.z - 3.0), -4.0)
		if u > 0.35 and _once("grit2"):
			_trickle(Vector3(_land.x + 1.2, 13.0, _land.z + 0.6), 7.0)
			_sfx("stone_echo", _land, -6.0)
		_rattle_pots(u)
		if u < 0.55:
			# Low beside the pots on the gallery, looking along them through the rain.
			var side := _near_pot_side(pp)
			_look(Vector3(side * 8.9, 0.85, pp.z + 0.6 - u * 0.8), Vector3(side * 11.6, 0.75, pp.z - 5.5), 40.0)
		else:
			# Behind Space Nomad: the empty hall ahead.
			var v := (u - 0.55) / 0.45
			_look(Vector3(pp.x + 2.1, 2.5 + 0.4 * v, pp.z + 5.2 - 0.6 * v), Vector3(pp.x * 0.3, 3.2, pp.z - 16.0), 50.0)
		return
	if _t < q + sh:
		# The shadow crosses the flagstones between Space Nomad and the spot he will land on.
		var u2 := (_t - q) / sh
		if _once("shadow"):
			_shadow.visible = true
			_play("wing", 0.0)
			_sfx("groan", _land, -3.0)
		_rattle_pots(1.0)
		var mid_z := lerpf(pp.z, _land.z, 0.55)
		_shadow.position = Vector3(lerpf(-15.0, 15.0, u2), 0.05, mid_z + 2.4 * sin(u2 * PI) - 1.2)
		_shadow.rotation.y = 0.35 - 0.5 * u2
		_look(Vector3(pp.x - 1.4, 6.6, pp.z + 3.4), Vector3(_shadow.position.x * 0.45, 0.0, mid_z), 52.0)
		return
	# He drops.
	if _once("drop"):
		_shadow.visible = false
		_drop_boss()
		_play("wing", 2.0, 0.8)
	if not _boss_ok():
		_finish()
		return
	var bp := _boss_hall()
	var since := _time - _touch_t if _touch_t >= 0.0 else -1.0
	if since >= 0.45 and since < 1.5:
		# Cut away: the portcullis comes down behind Space Nomad.
		if _once("gate"):
			slam_gate()
		_look(Vector3(pp.x * 0.3 + 1.8, 1.9, minf(pp.z + 1.0, 20.5)), Vector3(0.0, Court.LAND_Y + 1.9, GATE_Z), 46.0)
		return
	if since < 0.0:
		# Low on the flagstones in front of the landing spot, looking up as he comes down.
		_look(Vector3(_land.x + 2.6, 0.55, _land.z + 5.0), Vector3(bp.x, clampf(bp.y, 0.0, 9.0) + 2.0, bp.z), 58.0)
	else:
		# Slow push round him through the landing and the roar, the name card up.
		var o := clampf((since - 1.5) / 4.5, 0.0, 1.0)
		var ang := 0.5 - 0.55 * o
		var dist := 7.4 - 1.6 * o
		_look(bp + Vector3(sin(ang) * dist, 1.3 + 0.5 * o, cos(ang) * dist), bp + Vector3(0.0, 2.7, 0.0), 50.0)
	if since > 1.5 and int(boss.get("state")) == DemonScript.State.CHASE:
		_finish()
	elif _t > q + sh + 14.0:
		_finish()

## The event tells us when his feet meet the floor (boss signal touched_down), cutscene or not.
func on_touchdown() -> void:
	var bp := _boss_hall()
	if not _flags.has("touched_intro") and int(ev.get("phase")) <= 1:
		_flags["touched_intro"] = true
		_touch_t = _time
		add_shake(0.22)
		_court_cracks.append_array(_crack_burst(hall, Vector3(bp.x, 0.0, bp.z), 4.6, false))
		_shatter_pots(bp)
		if active and _kind == "intro":
			_show_card(intro_name_hold)
		else:
			slam_gate()
			_show_card(intro_name_hold)

func _finish_intro() -> void:
	_shadow.visible = false
	for r: Array in _rattle:
		if is_instance_valid(r[0]) and bool((r[0] as Node).get("alive")):
			(r[0] as Node3D).rotation = r[1]
	_rattle.clear()
	if _once("drop"): # skipped before he dropped
		_drop_boss()
	slam_gate()
	ev.call("intro_finished")

func _near_pot_side(pp: Vector3) -> float:
	var best := 1.0
	var best_d := 1.0e9
	for pot: Node3D in court.get("pots"):
		if not is_instance_valid(pot) or not bool(pot.get("alive")):
			continue
		var d := Vector2(pot.position.x, pot.position.z).distance_to(Vector2(signf(pot.position.x) * 11.4, pp.z - 5.5))
		if d < best_d:
			best_d = d
			best = signf(pot.position.x)
	return best

func _rattle_pots(amount: float) -> void:
	var a := 0.02 + 0.07 * clampf(amount, 0.0, 1.0)
	for i in _rattle.size():
		var pot := _rattle[i][0] as Node3D
		if not is_instance_valid(pot) or not bool(pot.get("alive")):
			continue
		var base: Vector3 = _rattle[i][1]
		pot.rotation = base + Vector3(sin(_time * 31.0 + i * 1.7), 0.0, sin(_time * 37.0 + i * 2.9)) * a
	if amount > 0.2 and int(_time * 7.0) != int((_time - get_process_delta_time()) * 7.0):
		_play("rattle", -9.0 + 5.0 * amount, randf_range(0.9, 1.3))

## Every pot near the landing bursts, nearest first.
func _shatter_pots(bp: Vector3) -> void:
	for pot: Node3D in court.get("pots"):
		if not is_instance_valid(pot) or not bool(pot.get("alive")):
			continue
		var d := Vector3(pot.position.x - bp.x, 0.0, pot.position.z - bp.z)
		if d.length() <= pot_shatter_radius:
			_pending_pots.append([_time + d.length() * 0.035, pot, d.normalized()])

func _update_pots(_delta: float) -> void:
	if _pending_pots.is_empty():
		return
	for i in range(_pending_pots.size() - 1, -1, -1):
		var e: Array = _pending_pots[i]
		if _time >= float(e[0]):
			var pot := e[1] as Node3D
			if is_instance_valid(pot) and bool(pot.get("alive")):
				pot.call("shatter", hall.global_basis * (e[2] as Vector3))
			_pending_pots.remove_at(i)

# ---------------------------------------------------------------- the gate behind you

## Iron portcullis in guide rails over the entry door: hangs raised until the demon lands, then drops.
func _build_gate() -> void:
	var k := Kit.new()
	var y0 := Court.LAND_Y
	# Guide rails: iron channels up both jambs, stone corbels carrying a winch beam, the chain drum.
	k.tint = Color(0.42, 0.39, 0.37)
	for s: float in [-1.0, 1.0]:
		var x := s * (GATE_HW + 0.14)
		k.box(M.IRON, Vector3(x, y0 + GATE_H, GATE_Z), Vector3(0.1, GATE_H * 2.0, 0.26), Basis.IDENTITY, 0, 0.012)
		k.box(M.IRON, Vector3(x - s * 0.07, y0 + GATE_H, GATE_Z - 0.1), Vector3(0.05, GATE_H * 2.0, 0.05), Basis.IDENTITY, 0, 0.008)
		k.box(M.IRON, Vector3(x - s * 0.07, y0 + GATE_H, GATE_Z + 0.1), Vector3(0.05, GATE_H * 2.0, 0.05), Basis.IDENTITY, 0, 0.008)
		for cy: float in [1.4, 3.6, 5.8, 8.0]:
			k.box(M.IRON, Vector3(x + s * 0.02, y0 + cy, GATE_Z), Vector3(0.2, 0.09, 0.34), Basis.IDENTITY, 0, 0.012)
			k.ball(M.IRON, Vector3(x - s * 0.02, y0 + cy, GATE_Z - 0.18), Vector3(0.035, 0.035, 0.03), 6, 3)
	k.tint = Color(0.66, 0.64, 0.6)
	for s: float in [-1.0, 1.0]:
		k.box(M.ASHLAR, Vector3(s * (GATE_HW + 0.3), y0 + GATE_H * 2.0 + 0.2, GATE_Z + 0.2), Vector3(0.5, 0.42, 0.9), Basis.IDENTITY, 0, 0.04)
	k.tint = Color(0.5, 0.44, 0.38)
	k.box(M.WOOD, Vector3(0.0, y0 + GATE_H * 2.0 + 0.55, GATE_Z), Vector3(GATE_HW * 2.0 + 1.3, 0.3, 0.34), Basis.IDENTITY, 0, 0.03)
	k.cyl(M.WOOD, Vector3(-0.8, y0 + GATE_H * 2.0 + 0.2, GATE_Z), Vector3(0.8, y0 + GATE_H * 2.0 + 0.2, GATE_Z), 0.16, 0.16, 12, true)
	k.tint = Color(1, 1, 1)
	var fixed := Node3D.new()
	fixed.name = "EntryGateGuides"
	hall.add_child(fixed)
	k.commit(fixed, true, "GateGuides")
	_gate = Node3D.new()
	_gate.name = "EntryPortcullis"
	_gate_up_y = y0 + GATE_H + 0.15
	_gate.position = Vector3(0.0, _gate_up_y, GATE_Z)
	hall.add_child(_gate)
	var g := Kit.new()
	g.tint = Color(0.5, 0.45, 0.42)
	var bars := 11
	for i in bars:
		var x := -GATE_HW + 0.1 + (GATE_HW * 2.0 - 0.2) * i / (bars - 1)
		g.box(M.IRON, Vector3(x, GATE_H * 0.5, 0.0), Vector3(0.075, GATE_H, 0.075), Basis(Vector3.UP, PI * 0.25), 0, 0.01)
		g.cyl(M.IRON, Vector3(x, 0.02, 0.0), Vector3(x, -0.2, 0.0), 0.055, 0.0, 4, false)
	var yb := 0.3
	while yb < GATE_H:
		g.box(M.IRON, Vector3(0.0, yb, 0.05), Vector3(GATE_HW * 2.0, 0.08, 0.06), Basis.IDENTITY, 0, 0.01)
		for i in bars:
			var x2 := -GATE_HW + 0.1 + (GATE_HW * 2.0 - 0.2) * i / (bars - 1)
			g.ball(M.IRON, Vector3(x2, yb, 0.09), Vector3(0.036, 0.036, 0.026), 6, 3)
		yb += 0.5
	g.tint = Color(0.44, 0.4, 0.38)
	for s: float in [-1.0, 1.0]:
		g.chain(Vector3(s * 0.7, GATE_H, 0.0), Vector3(s * 0.7, GATE_H * 2.0 - _gate_up_y + Court.LAND_Y + 0.2, 0.0), 0.0, 0.11, M.IRON)
	g.tint = Color(1, 1, 1)
	g.commit(_gate, true, "Portcullis")

func slam_gate() -> void:
	if _gate_down or _gate == null:
		return
	_gate_down = true
	var tw := create_tween()
	tw.tween_property(_gate, "position:y", Court.LAND_Y, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(_gate_hit)
	tw.tween_property(_gate, "position:y", Court.LAND_Y + 0.07, 0.07)
	tw.tween_property(_gate, "position:y", Court.LAND_Y, 0.09)
	_play("chain_run", -2.0)

func _gate_hit() -> void:
	_play("clang", 2.0)
	_sfx("chain", Vector3(0.0, 1.0, GATE_Z), 4.0)
	add_shake(0.12)
	ev.call("_add_shake", 0.55)
	_puff(Vector3(0.0, Court.LAND_Y + 0.1, GATE_Z - 0.3), 40, Vector3(1.8, 0.1, 0.3), 2.2, 0.8, Color(0.6, 0.57, 0.52, 0.4), 1.4)

# ---------------------------------------------------------------- winged shadow, grit, cracks

func _build_shadow() -> void:
	_shadow = MeshInstance3D.new()
	_shadow.name = "WingShadow"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A bat-winged outline, 13 m across: body lozenge and two scalloped wings.
	var body := [Vector2(0.0, 2.2), Vector2(0.9, 0.4), Vector2(0.5, -2.4), Vector2(-0.5, -2.4), Vector2(-0.9, 0.4)]
	for i in body.size():
		var a: Vector2 = body[i]
		var b: Vector2 = body[(i + 1) % body.size()]
		for v: Vector2 in [Vector2.ZERO, b, a]:
			st.set_color(Color(0, 0, 0, 0.62))
			st.add_vertex(Vector3(v.x, 0.0, v.y))
	for s: float in [-1.0, 1.0]:
		var wing := [Vector2(0.7, 1.0), Vector2(3.4, 2.6), Vector2(6.6, 1.3), Vector2(5.2, 0.2), Vector2(4.6, -1.1), Vector2(3.3, -0.3), Vector2(2.6, -1.6), Vector2(1.6, -0.6), Vector2(0.6, -1.4)]
		for i in wing.size() - 1:
			var a2: Vector2 = wing[i]
			var b2: Vector2 = wing[i + 1]
			var tri := [Vector2(0.6, 0.0), a2, b2] if s > 0.0 else [Vector2(0.6, 0.0), b2, a2]
			for v2: Vector2 in tri:
				st.set_color(Color(0, 0, 0, 0.55 if v2.x < 5.0 else 0.4))
				st.add_vertex(Vector3(v2.x * s, 0.0, v2.y))
	_shadow.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	_shadow.material_override = m
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.visible = false
	hall.add_child(_shadow)

static func soft_dot() -> GradientTexture2D:
	if _dot == null:
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
		_dot.width = 32
		_dot.height = 32
	return _dot

func _dust_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = soft_dot()
	return m

## A thin fall of grit and dust from `top` (hall metres), `life` seconds long.
func _trickle(top: Vector3, life: float) -> void:
	var p := CPUParticles3D.new()
	p.amount = 70
	p.lifetime = 1.6
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.35, 0.05, 0.35)
	p.direction = Vector3.DOWN
	p.spread = 6.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.0
	p.gravity = Vector3(0.0, -9.0, 0.0)
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.2
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.7, 0.66, 0.6, 0.55), Color(0.6, 0.57, 0.52, 0.0)])
	p.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(0.12, 0.12)
	q.material = _dust_mat()
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = top
	hall.add_child(p)
	get_tree().create_timer(life).timeout.connect(func() -> void:
		if is_instance_valid(p):
			p.emitting = false)
	get_tree().create_timer(life + 3.0).timeout.connect(p.queue_free)

func _puff(at: Vector3, n: int, box: Vector3, speed: float, size: float, col: Color, life: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = maxi(n, 1)
	p.lifetime = life
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.direction = Vector3.UP
	p.spread = 75.0
	p.initial_velocity_min = speed * 0.3
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, -1.2, 0.0)
	p.damping_min = 1.2
	p.damping_max = 2.6
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	var g := Gradient.new()
	g.colors = PackedColorArray([col, Color(col.r, col.g, col.b, 0.0)])
	p.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = _dust_mat()
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = at
	hall.add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 3.0).timeout.connect(p.queue_free)

## Cracked flagstones round `c` (hall metres): jagged black fissures running out from the blow, and broken slab pieces
## heaved up along them. `glow` = the fissures smoulder (the sky dive's crater).
func _crack_burst(parent: Node3D, c: Vector3, radius: float, glow: bool) -> Array[Node]:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(c.x) * 131.0 + absf(c.z) * 71.0 + radius * 13.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var arms := 9 + int(radius)
	for i in arms:
		var ang := TAU * (i + rng.randf_range(-0.3, 0.3)) / arms
		_crack_arm(st, rng, Vector2(c.x, c.z), ang, radius * rng.randf_range(0.6, 1.0), 0.16, 0)
	# Ring fractures part-way out.
	for ring_i in 2:
		var rr := radius * (0.32 + 0.3 * ring_i)
		var a0 := rng.randf() * TAU
		var segs := 26
		var prev := Vector2.ZERO
		for j in segs + 1:
			var a := a0 + TAU * j / segs
			var r := rr * rng.randf_range(0.9, 1.1)
			var pt := Vector2(c.x + cos(a) * r, c.z + sin(a) * r)
			if j > 0 and rng.randf() < 0.72:
				_crack_seg(st, prev, pt, 0.05, 0.05)
			prev = pt
	var mi := MeshInstance3D.new()
	mi.name = "FloorCracks"
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.015, 0.013, 0.012)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow:
		m.albedo_color = Color(2.2, 0.62, 0.14)
		create_tween().tween_property(m, "albedo_color", Color(0.05, 0.02, 0.012), 9.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0.0, c.y + 0.022, 0.0)
	parent.add_child(mi)
	# Slab pieces heaved up out of the floor.
	var k := Kit.new()
	for i in int(radius * 3.2):
		var a2 := rng.randf() * TAU
		var d := radius * rng.randf_range(0.18, 0.7)
		var sz := Vector3(rng.randf_range(0.35, 0.95), rng.randf_range(0.1, 0.16), rng.randf_range(0.3, 0.8))
		var tilt := Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4)))
		k.tint = Color(1, 1, 1) * rng.randf_range(0.5, 0.85)
		k.box(M.SLAB, Vector3(c.x + cos(a2) * d, c.y + 0.05 + sz.y * 0.5 + rng.randf_range(0.0, 0.1), c.z + sin(a2) * d), sz, tilt, 0, 0.025)
	for i in int(radius * 7.0):
		var a3 := rng.randf() * TAU
		var d2 := radius * sqrt(rng.randf()) * 0.95
		k.tint = Color(1, 1, 1) * rng.randf_range(0.45, 0.8)
		k.box(M.ASHLAR, Vector3(c.x + cos(a3) * d2, c.y + 0.05, c.z + sin(a3) * d2), Vector3(rng.randf_range(0.08, 0.24), rng.randf_range(0.06, 0.14), rng.randf_range(0.08, 0.2)),
			Basis.from_euler(Vector3(rng.randf(), rng.randf() * TAU, rng.randf())), 0, 0.015)
	k.tint = Color(1, 1, 1)
	var holder := Node3D.new()
	holder.name = "FloorBreakage"
	parent.add_child(holder)
	k.commit(holder, true, "Breakage")
	return [mi, holder]

func _crack_arm(st: SurfaceTool, rng: RandomNumberGenerator, from: Vector2, ang: float, length: float, width: float, depth: int) -> void:
	var p := from
	var left := length
	var w := width
	while left > 0.05:
		var step := minf(rng.randf_range(0.35, 0.8), left)
		ang += rng.randf_range(-0.45, 0.45)
		var q := p + Vector2(cos(ang), sin(ang)) * step
		var w2 := maxf(w * (left - step) / maxf(left, 0.01), 0.012)
		_crack_seg(st, p, q, w, w2)
		if depth < 2 and rng.randf() < 0.3:
			_crack_arm(st, rng, q, ang + rng.randf_range(0.5, 1.1) * (1.0 if rng.randf() < 0.5 else -1.0), left * rng.randf_range(0.3, 0.55), w2 * 0.8, depth + 1)
		p = q
		w = w2
		left -= step

func _crack_seg(st: SurfaceTool, a: Vector2, b: Vector2, wa: float, wb: float) -> void:
	var d := b - a
	if d.length_squared() < 0.00001:
		return
	var n := Vector2(-d.y, d.x).normalized()
	var a0 := a + n * wa * 0.5
	var a1 := a - n * wa * 0.5
	var b0 := b + n * wb * 0.5
	var b1 := b - n * wb * 0.5
	for v: Vector2 in [a0, b0, a1, a1, b0, b1]:
		st.add_vertex(Vector3(v.x, 0.0, v.y))

# ---------------------------------------------------------------- rain

func _build_rain() -> void:
	_rain = _rain_emitter(Vector3(0.0, 15.0, 0.0), Vector3(Court.CX + 3.0, 0.3, (Court.Z_S - Court.Z_N) * 0.5), maxi(rain_amount, 16), 0.7)
	_rain.name = "CourtyardRain"
	_rain.emitting = true
	# Down the shaft into the cells, once the floor is open.
	_shaft_rain = _rain_emitter(Vector3(hole.get_center().x, 15.0, hole.get_center().y), Vector3(hole.size.x * 0.46, 0.3, hole.size.y * 0.46),
		maxi(rain_amount / 6, 8), (15.0 - canal.fy) / 21.0)
	_shaft_rain.name = "ShaftRain"
	_shaft_rain.emitting = false
	if DisplayServer.get_name() != "headless" and rain_volume > 0.0:
		_rain_snd = AudioStreamPlayer.new()
		_rain_snd.stream = _rain_loop()
		_rain_snd.volume_db = linear_to_db(clampf(rain_volume, 0.001, 2.0)) - 16.0
		if AudioServer.get_bus_index(&"SFX") >= 0:
			_rain_snd.bus = &"SFX"
		add_child(_rain_snd)
		_rain_snd.play()

func _rain_emitter(at: Vector3, extents: Vector3, amount: int, life: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.visibility_aabb = AABB(Vector3(-extents.x - 2.0, -26.0, -extents.z - 2.0), Vector3(extents.x * 2.0 + 4.0, 28.0, extents.z * 2.0 + 4.0))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = extents
	pm.direction = Vector3(0.06, -1.0, 0.03)
	pm.spread = 1.5
	pm.initial_velocity_min = 19.0
	pm.initial_velocity_max = 23.0
	pm.gravity = Vector3.ZERO
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.014, 0.62)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.78, 0.83, 0.9, 0.3)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	q.material = m
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = at
	hall.add_child(p)
	return p

## Rain on stone: a soft looping hiss.
static func _rain_loop() -> AudioStreamWAV:
	if _snd.has("rain"):
		return _snd["rain"]
	var rate := 22050
	var n := rate * 3
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 90211
	var lp := 0.0
	var hp := 0.0
	for i in n:
		var w := rng.randf_range(-1.0, 1.0)
		lp += (w - lp) * 0.32
		hp += (lp - hp) * 0.02
		var v := (lp - hp) * 0.55
		var edge := minf(minf(float(i), float(n - i)) / 2200.0, 1.0) # eased ends so the loop point is silent
		data.encode_s16(i * 2, int(clampf(v * (0.35 + 0.65 * edge), -1.0, 1.0) * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = n
	s.data = data
	_snd["rain"] = s
	return s

## The floor has opened: rain falls down the shaft too.
func on_floor_open() -> void:
	if _shaft_rain != null:
		_shaft_rain.emitting = true

func _update_rain() -> void:
	if _rain_snd == null or player == null or not is_instance_valid(player):
		return
	# Muffled once Space Nomad is under the vault.
	var below := _player_hall().y < -2.0
	var want := (linear_to_db(clampf(rain_volume, 0.001, 2.0)) - 16.0) - (12.0 if below else 0.0)
	_rain_snd.volume_db = lerpf(_rain_snd.volume_db, want, 0.03)

# ---------------------------------------------------------------- pillars (phase 1)

func _build_pillars() -> void:
	var n := clampi(pillar_count, 0, PILLAR_SPOTS.size())
	for i in n:
		var sp: Vector2 = PILLAR_SPOTS[i]
		var node := Node3D.new()
		node.name = "DemonPillar%d" % i
		node.position = Vector3(sp.x, 0.0, sp.y)
		hall.add_child(node)
		var shaft := Node3D.new()
		shaft.name = "Shaft"
		node.add_child(shaft)
		# The courtyard's own drum-built column, with a broken length of entablature left on its capital.
		court.call("_column", Vector3.ZERO, pillar_height, pillar_radius, i)
		var ck: Kit = court.get("k")
		var rr := pillar_radius
		ck.tint = Color(0.66, 0.64, 0.6)
		ck.box(M.ASHLAR, Vector3(0.0, pillar_height + 0.42, 0.1), Vector3(rr * 3.0, 0.5, rr * 4.4), Basis.from_euler(Vector3(0.0, 0.3 + i * 0.9, 0.03)), 0, 0.045)
		ck.box(M.ASHLAR, Vector3(0.12, pillar_height + 0.86, -0.2), Vector3(rr * 2.2, 0.36, rr * 2.4), Basis.from_euler(Vector3(0.05, 0.9 + i * 0.6, -0.06)), 0, 0.04)
		ck.tint = Color(1, 1, 1)
		ck.commit(shaft, true, "Pillar")
		# What is left after he runs into it: the base and a split drum.
		var stump := Node3D.new()
		stump.name = "Stump"
		stump.visible = false
		node.add_child(stump)
		var sk := Kit.new()
		sk.tint = Color(0.62, 0.6, 0.56)
		sk.box(M.ASHLAR, Vector3(0.0, 0.14, 0.0), Vector3(rr * 2.7, 0.28, rr * 2.7), Basis.IDENTITY, 0, 0.04)
		sk.cyl(M.ASHLAR, Vector3(0.0, 0.28, 0.0), Vector3(0.05, 0.78, 0.03), rr * 1.05, rr * 0.98, 14, true)
		sk.tint = Color(0.5, 0.48, 0.45)
		sk.box(M.RUBBLE, Vector3(0.05, 0.84, 0.0), Vector3(rr * 1.3, 0.2, rr * 1.1), Basis.from_euler(Vector3(0.3, 0.7, 0.2)), 0, 0.03)
		sk.tint = Color(1, 1, 1)
		sk.commit(stump, true, "Stump")
		var body := StaticBody3D.new()
		body.name = "PillarBody"
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = rr * 1.2
		sh.height = pillar_height
		cs.shape = sh
		cs.position = Vector3(0.0, pillar_height * 0.5, 0.0)
		body.add_child(cs)
		node.add_child(body)
		pillars.append({"node": node, "shaft": shaft, "stump": stump, "body": body, "pos": Vector3(sp.x, 0.0, sp.y), "alive": true})

## Boss signal pillar_smashed: the drums come apart along the way he was going and tumble over the flagstones.
func smash_pillar(i: int, dir_hall: Vector3) -> void:
	if i < 0 or i >= pillars.size() or not bool(pillars[i].alive):
		return
	var pl := pillars[i]
	pl.alive = false
	(pl.shaft as Node3D).visible = false
	(pl.stump as Node3D).visible = true
	(pl.body as Node).queue_free()
	var base: Vector3 = pl.pos
	var dir := Vector3(dir_hall.x, 0.0, dir_hall.z)
	dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	var rng := RandomNumberGenerator.new()
	rng.seed = 5501 + i * 17
	var y := 0.9
	var idx := 0
	while y < pillar_height - 0.3:
		var dh := minf(rng.randf_range(0.6, 0.95), pillar_height - 0.3 - y)
		var k := Kit.new()
		k.tint = Color(1, 1, 1) * rng.randf_range(0.6, 0.85)
		k.cyl(M.ASHLAR, Vector3(0.0, -dh * 0.5, 0.0), Vector3(0.0, dh * 0.5, 0.0), pillar_radius, pillar_radius * 0.97, 14, true)
		var hgt := y + dh * 0.5
		# Higher drums are thrown further: the pillar falls along his charge.
		var v := dir * (2.0 + hgt * 1.5 + rng.randf_range(-0.5, 0.8)) + Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(0.5, 2.6), rng.randf_range(-1.2, 1.2))
		_add_piece(k.one_mesh(), base + Vector3(0.0, hgt, 0.0), 0.04 * idx, v, pillar_radius * 0.95, 0.0, true)
		y += dh
		idx += 1
	for j in 3: # capital and the entablature blocks
		var k2 := Kit.new()
		k2.tint = Color(1, 1, 1) * rng.randf_range(0.6, 0.82)
		var sz := Vector3(pillar_radius * rng.randf_range(1.8, 2.8), rng.randf_range(0.3, 0.5), pillar_radius * rng.randf_range(1.8, 3.2))
		k2.box(M.ASHLAR, Vector3.ZERO, sz, Basis.IDENTITY, 0, 0.04)
		_add_piece(k2.one_mesh(), base + Vector3(0.0, pillar_height + 0.2 + 0.4 * j, 0.0), 0.05 * (idx + j),
			dir * (4.0 + pillar_height * 1.3 + j * 0.8) + Vector3(rng.randf_range(-1.0, 1.0), 2.0, rng.randf_range(-1.0, 1.0)), sz.y * 0.5, 0.0, false)
	for j in 16:
		var k3 := Kit.new()
		k3.tint = Color(1, 1, 1) * rng.randf_range(0.5, 0.8)
		var sz2 := Vector3(rng.randf_range(0.14, 0.4), rng.randf_range(0.1, 0.26), rng.randf_range(0.12, 0.36))
		k3.box(M.ASHLAR if j % 3 != 0 else M.RUBBLE, Vector3.ZERO, sz2, Basis.IDENTITY, 0, 0.02)
		_add_piece(k3.one_mesh(), base + Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(0.6, pillar_height), rng.randf_range(-0.4, 0.4)), rng.randf_range(0.0, 0.2),
			dir * rng.randf_range(1.5, 7.0) + Vector3(rng.randf_range(-2.5, 2.5), rng.randf_range(1.0, 4.5), rng.randf_range(-2.5, 2.5)), sz2.y * 0.5, 0.0, false)
	_puff(base + Vector3(0.0, 1.6, 0.0), 70, Vector3(0.7, 1.6, 0.7), 4.5, 1.6, Color(0.64, 0.6, 0.55, 0.42), 2.2)
	_sfx("debris", base, 8.0)
	_sfx("stone_echo", base, 6.0)
	_play("boom", 0.0)
	ev.call("_add_shake", 0.9)

## A loose stone: falls from `at` (hall metres) with velocity `v`, comes to rest on floor height `rest_floor` + half_h.
## `roll` = a drum: lands on its side.
func _add_piece(mesh: Mesh, at: Vector3, delay: float, v: Vector3, half_h: float, rest_floor: float, roll: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	hall.add_child(mi)
	_pieces.append({"node": mi, "delay": delay, "v": v, "half": half_h, "floor": rest_floor, "roll": roll,
		"spin": Vector3(randf_range(-4.0, 4.0), randf_range(-2.0, 2.0), randf_range(-4.0, 4.0)), "bounced": false})

func _update_pieces(delta: float) -> void:
	if _pieces.is_empty():
		return
	for i in range(_pieces.size() - 1, -1, -1):
		var pc := _pieces[i]
		pc.delay = float(pc.delay) - delta
		if float(pc.delay) > 0.0:
			continue
		var mi: MeshInstance3D = pc.node
		if not is_instance_valid(mi):
			_pieces.remove_at(i)
			continue
		var v: Vector3 = pc.v
		v.y -= 22.0 * delta
		mi.position += v * delta
		mi.rotation += (pc.spin as Vector3) * delta
		var rest := float(pc.floor) + float(pc.half)
		if mi.position.y <= rest:
			mi.position.y = rest
			if not bool(pc.bounced) and absf(v.y) > 3.0:
				pc.bounced = true
				v = Vector3(v.x * 0.45, -v.y * 0.22, v.z * 0.45)
				pc.spin = (pc.spin as Vector3) * 0.4
				if randf() < 0.4:
					_puff(mi.position, 8, Vector3(0.2, 0.05, 0.2), 1.6, 0.7, Color(0.6, 0.57, 0.52, 0.4), 1.0)
					_sfx("debris", mi.position, -3.0)
			else:
				if bool(pc.roll):
					mi.rotation = Vector3(PI * 0.5, mi.rotation.y, 0.0)
				else:
					mi.rotation = Vector3(snappedf(mi.rotation.x, PI * 0.5) + randf_range(-0.12, 0.12), mi.rotation.y, snappedf(mi.rotation.z, PI * 0.5) + randf_range(-0.12, 0.12))
				_pieces.remove_at(i)
				continue
		pc.v = v

# ---------------------------------------------------------------- the floor break (half health)

func start_floor_break(center_hall: Vector3) -> void:
	_break_center = center_hall
	_stage = 0
	_stage_t = 0.0
	_flags.clear()
	if _axe_light == null:
		_axe_light = OmniLight3D.new()
		_axe_light.name = "AxeChargeLight"
		_axe_light.light_color = Color(1.0, 0.5, 0.16)
		_axe_light.omni_attenuation = 1.2
		_axe_light.shadow_enabled = true
		_axe_light.visible = false
		add_child(_axe_light)
	if not floor_break_cinematic_enabled or not _can_play():
		ev.call("finish_floor_break")
		return
	_begin("break")
	ev.call("place_player_on_weak_floor")

func _break_step(delta: float) -> void:
	if not _boss_ok():
		_finish()
		return
	var bp := _boss_hall()
	var pp := _player_hall()
	var c := _break_center
	var to_p := Vector3(pp.x - bp.x, 0.0, pp.z - bp.z)
	to_p = to_p.normalized() if to_p.length_squared() > 0.01 else Vector3(0, 0, 1)
	var side := Vector3(to_p.z, 0.0, -to_p.x)
	var head := bp + Vector3(0.0, 3.5 * _demon_k(), 0.0)
	# 1. ENRAGED: he rears up where he stands and roars; the camera pushes in under his jaw.
	if _stage == 0:
		if _once("enrage"):
			boss.call("hold_enrage")
			_stage_t = _t
		var u := clampf((_t - _stage_t) / 2.1, 0.0, 1.0)
		boss.call("hold_face", ev.call("_hp", pp) - boss.position, delta)
		if u > 0.42 and _once("roar_burst"):
			boss.call("hold_roar_burst")
			add_shake(0.35)
			_play("boom", 1.0, 1.2)
		if u > 0.42:
			add_shake(0.07)
		_look(bp + to_p * (6.4 - 2.6 * u) + side * (2.2 - 0.8 * u) + Vector3(0.0, 1.0 + 0.3 * u, 0.0), head - Vector3(0.0, 0.5 * u, 0.0), 50.0 - 8.0 * u)
		if u >= 1.0:
			_stage = 1
			_stage_t = _t
			_play("wing", 2.0, 0.8)
		return
	# 2. One wing-borne rush to the middle of the weak flagstones, seen from the side.
	if _stage == 1:
		var there: bool = boss.call("hold_dash", ev.call("_hp", c), delta, 17.0)
		_look(c + Vector3(9.5, 2.4, 6.5), bp.lerp(c, 0.5) + Vector3(0.0, 2.2, 0.0), 54.0)
		if there or _t - _stage_t > 2.0:
			_stage = 2
			_stage_t = _t
			_charge_time = maxf(float(ev.get("rumble_duration")), 1.2)
			boss.call("hold_charge_axe", _charge_time)
			ev.call("strike_floor") # the floor starts to rumble and judder under the gathering blow
			_axe_light.visible = true
			_axe_light.light_energy = 0.0
			_play("wing", -2.0, 0.6)
		return
	var since := _t - _stage_t
	var clip_t := float(boss.call("hold_clip_time"))
	var release_at := _charge_time - (DemonScript.CLEAVE_HIT - DemonScript.CLEAVE_TOP) / SLAM_SPEED
	boss.call("hold_face", ev.call("_hp", pp) - boss.position, delta)
	_axe_light.global_position = boss.call("axe_tip_position")
	# 3. The axe is overhead and held there, taking fire: light builds, the cracks creep out from his feet.
	if _stage == 2:
		var u2 := clampf(since / maxf(release_at, 0.1), 0.0, 1.0)
		if clip_t >= DemonScript.CLEAVE_TOP:
			boss.call("hold_anim_speed", 0.0)
		_axe_light.light_energy = 14.0 * u2 * u2 * (0.9 + 0.1 * sin(_time * 31.0))
		_axe_light.omni_range = 7.0 + 9.0 * u2
		add_shake(0.03 + 0.09 * u2)
		for i in 3:
			if u2 > 0.18 + 0.27 * i and _once("creep%d" % i):
				_court_cracks.append_array(_crack_burst(hall, Vector3(bp.x, 0.0, bp.z), 2.2 + 1.5 * i, true))
				_play("boom", -6.0 + 2.0 * i, 1.5 - 0.2 * i)
		# Slow rising arc round him from beside Space Nomad, tightening on the axe.
		var ang := -0.5 + 0.9 * u2
		var dir := to_p.rotated(Vector3.UP, ang)
		var k := _demon_k()
		_look(bp + dir * (13.5 - 2.5 * u2) * k + Vector3(0.0, 1.0 + 2.2 * u2, 0.0), bp + Vector3(0.0, (3.6 + 0.6 * u2) * k, 0.0), 60.0 - 4.0 * u2)
		if since >= release_at:
			_stage = 3
			boss.call("hold_anim_speed", SLAM_SPEED)
			_play("wing", 3.0, 1.3)
		return
	# 4. It comes down. The whole middle of the floor goes with it.
	_look(c + to_p * 9.5 + side * 4.0 + Vector3(0.0, 4.6, 0.0), c + Vector3(0.0, 0.6, 0.0), 56.0)
	if clip_t >= DemonScript.CLEAVE_HIT or since > _charge_time + 1.0:
		if _once("strike"):
			_axe_light.light_energy = 30.0
			create_tween().tween_property(_axe_light, "light_energy", 0.0, 0.5)
			add_shake(0.45)
			_play("boom", 6.0, 0.8)
			boss.call("hold_slam_burst")
			_flags["strike_t"] = _t
		elif _t - float(_flags["strike_t"]) > 0.16:
			_finish() # -> the event drops the floor now, and the fall is watched from Space Nomad's own camera

func _demon_k() -> float:
	return float(boss.get("boss_scale")) if boss != null and is_instance_valid(boss) else 1.0

## The event calls this the moment the floor goes (the cutscene camera lets go so the fall is seen from behind).
func on_collapse() -> void:
	if _axe_light != null:
		create_tween().tween_property(_axe_light, "light_energy", 0.0, 0.4)
	on_floor_open()
	for n in _court_cracks: # the cracked flagstones go down with the floor
		if is_instance_valid(n):
			n.queue_free()
	_court_cracks.clear()
	if active and _kind == "break":
		_flags["collapsed"] = true
		_finish()

# ---------------------------------------------------------------- the sky dive: glare, then the vault comes down

func _update_glare(delta: float) -> void:
	var want := 0.0
	if _boss_ok() and boss.has_method("dive_closeness"):
		var c := float(boss.call("dive_closeness"))
		want = pow(clampf(c, 0.0, 1.0), 1.5) * clampf(dive_flash_max, 0.0, 1.0)
	if want >= _flash_a:
		_flash_a = lerpf(_flash_a, want, clampf(delta * 6.0, 0.0, 1.0))
	else:
		_flash_a = move_toward(_flash_a, want, delta / maxf(dive_flash_fade_time, 0.1))
	if absf(_flash.color.a - _flash_a) > 0.001:
		_flash.color.a = _flash_a

## Boss signal dive_landed (`at` in hall metres): white-out, crater, and the vault ring round the shaft falls in.
func on_dive_landed(at: Vector3) -> void:
	_flash_a = 1.0
	_flash.color.a = 1.0
	_play("boom", 6.0, 0.8)
	var fy := canal.fy
	_crack_burst(hall, Vector3(at.x, fy, at.z), 6.5, true)
	_puff(Vector3(at.x, fy + 0.6, at.z), 90, Vector3(2.5, 0.3, 2.5), 8.0, 2.2, Color(0.66, 0.6, 0.52, 0.5), 2.6)
	if not dive_breaks_vault or canal.vault_broken:
		return
	canal.break_vault()
	on_floor_open()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7713
	var br := canal.break_rect
	for i in maxi(dive_rubble_count, 0):
		var x := 0.0
		var z := 0.0
		for tries in 8:
			x = rng.randf_range(maxf(br.position.x, -Canal.CW + 0.6), minf(br.end.x, Canal.CW - 0.6))
			z = rng.randf_range(br.position.y, br.end.y)
			if not hole.grow(-0.4).has_point(Vector2(x, z)):
				break
		var k := Kit.new()
		k.tint = Color(1, 1, 1) * rng.randf_range(0.42, 0.74)
		var big := i % 5 == 0
		var sz := Vector3(rng.randf_range(0.35, 0.9), rng.randf_range(0.24, 0.5), rng.randf_range(0.35, 0.8)) * (1.5 if big else 1.0)
		k.box(M.ASHLAR if i % 3 != 0 else M.RUBBLE, Vector3.ZERO, sz, Basis.IDENTITY, 0, 0.035)
		_add_piece(k.one_mesh(), Vector3(x, canal.vault_y(x) - 0.2, z), rng.randf_range(0.0, 0.9),
			Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(-1.0, 0.5), rng.randf_range(-1.2, 1.2)), sz.y * 0.5, fy, false)
	# Rib voussoirs: long dressed blocks.
	for i in 10:
		var k2 := Kit.new()
		k2.tint = Color(1, 1, 1) * rng.randf_range(0.5, 0.72)
		k2.box(M.ASHLAR, Vector3.ZERO, Vector3(rng.randf_range(0.7, 1.1), 0.42, 0.5), Basis.IDENTITY, 0, 0.04)
		var x2 := rng.randf_range(maxf(br.position.x, -Canal.CW + 1.0), minf(br.end.x, Canal.CW - 1.0))
		var z2 := br.position.y if i % 2 == 0 else br.end.y
		z2 += rng.randf_range(-0.4, 0.4)
		_add_piece(k2.one_mesh(), Vector3(x2, canal.vault_y(x2) - 0.3, z2), rng.randf_range(0.1, 1.2), Vector3(rng.randf_range(-0.8, 0.8), 0.0, rng.randf_range(-0.8, 0.8)), 0.21, fy, false)
	_puff(Vector3(br.get_center().x, canal.vault_y(0.0) - 0.8, br.get_center().y), 110, Vector3(br.size.x * 0.5, 0.4, br.size.y * 0.5), 3.0, 2.6, Color(0.6, 0.57, 0.52, 0.42), 3.4)
	_sfx("debris", Vector3(at.x, fy + 3.0, at.z), 10.0)
	_sfx("stone_echo", Vector3(at.x, fy + 3.0, at.z), 8.0)
	_sfx("groan", Vector3(at.x, fy + 4.0, at.z), 6.0)

# ---------------------------------------------------------------- sound

static func _tone(f0: float, f1: float, dur: float, noise: float, harm: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(f0 * 7.0 + f1 * 3.0)
	for i in n:
		var u := float(i) / float(n)
		phase += TAU * lerpf(f0, f1, u * u) / rate
		var env := minf(u * 14.0, 1.0) * pow(1.0 - u, 0.6)
		var v := (sin(phase) * 0.55 + sin(phase * 1.5) * harm + sin(phase * 2.02) * harm + rng.randf_range(-0.5, 0.5) * noise) * env * 0.6
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

const SOUNDS := {"boom": [80.0, 26.0, 1.1, 0.9, 0.3], "clang": [310.0, 150.0, 0.7, 0.35, 0.5], "wing": [150.0, 60.0, 0.9, 1.0, 0.0],
	"rattle": [900.0, 520.0, 0.12, 0.7, 0.2], "chain_run": [420.0, 260.0, 0.36, 0.9, 0.3]}

func _play(kind: String, db: float = 0.0, pitch: float = 1.0) -> void:
	if DisplayServer.get_name() == "headless" or not SOUNDS.has(kind):
		return
	if not _snd.has(kind):
		var q: Array = SOUNDS[kind]
		_snd[kind] = _tone(float(q[0]), float(q[1]), float(q[2]), float(q[3]), float(q[4]))
	var a := AudioStreamPlayer.new()
	a.stream = _snd[kind]
	a.volume_db = db - 4.0
	a.pitch_scale = pitch * randf_range(0.96, 1.04)
	if AudioServer.get_bus_index(&"SFX") >= 0:
		a.bus = &"SFX"
	add_child(a)
	a.finished.connect(a.queue_free)
	a.play()

func _sfx(accent: String, hall_pos: Vector3, db: float) -> void:
	var mgr := get_node_or_null("/root/RoomCharacterSfxManager")
	if mgr != null and mgr.has_method("play_accent"):
		mgr.call("play_accent", accent, _g(hall_pos), db)
