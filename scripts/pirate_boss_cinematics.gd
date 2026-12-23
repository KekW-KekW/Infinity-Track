extends Node3D
## Cyborg Pirate Captain cinematics (Dec 20, island_car_1). One child node of the car, created when he spawns:
##   * TELEPORT: Space Nomad is put at the fight start on the Corsair Camp island, facing the ship;
##   * ENTRANCE cutscene: the Captain bellows on the galleon's deck, leaps the channel, lands in the camp clearing and roars under a
##     name card while the sea rears up round the island (letterbox, HUD hidden, skip with Space / Enter / Escape);
##   * WAVE BARRIER: for the whole fight a ring of towering waves stands off the island's shore. Wading into it (or out along a
##     bridge) throws Space Nomad back onto the beach and costs wave_barrier_damage HP;
##   * PHASE 2 at his rage threshold: he calls the broadside, the galleon's guns answer, shells crater the clearing and leave burning
##     ground, and from then on surges of sea roll across the arena (jump or roll them), carrying lit powder kegs that go off
##     where they ground. A surge douses the fires it crosses.
##   * SWEPT AWAY: a wave that catches Space Nomad (a breaker coming down on the beach, or a tide surge) picks them up and carries
##     them, riding in it, to the far side of the arena.
## His own moves, damage, health and rewards are untouched. Every tunable below is mirrored by an export of the same name on
## island_car_1.gd (groups "Boss Cinematics", "Wave Barrier", "Tide Phase"), pushed in before setup().

const PlayerHealth := preload("res://scripts/player_health.gd")
const CheatState := preload("res://scripts/cheats.gd")
const Kit := preload("res://scripts/pirate_kit.gd")
const Props := preload("res://scripts/pirate_props.gd")
const Breakers := preload("res://scripts/pirate_wave_breakers.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"
const FIRE_SHADER := "res://assets/pirate/shaders/fire.gdshader"
const FOAM_TEX := "res://assets/pirate/tex/foam.png"
const TUNABLES: PackedStringArray = ["teleport_player_to_fight", "fight_start_distance", "boss_intro_cinematic_enabled",
		"boss_intro_deck_time", "boss_intro_landing_hold", "boss_intro_title", "boss_intro_subtitle", "cutscene_letterbox_height",
		"wave_barrier_enabled", "wave_barrier_damage", "wave_barrier_offset", "wave_barrier_height", "wave_barrier_push_time", "wave_opacity", "wave_murk",
		"crashing_waves_enabled", "crashing_wave_interval", "crashing_wave_height", "crashing_wave_speed", "crashing_wave_arc_degrees",
		"crashing_wave_wash_reach", "crashing_wave_volume_db",
		"wave_carry_enabled", "wave_carry_speed", "wave_carry_arena_fraction", "wave_carry_wave_height", "wave_carry_ride_height",
		"wave_carry_release_speed",
		"tide_phase_enabled", "tide_cutscene_duration", "tide_banner", "broadside_shell_count", "fire_patch_radius",
		"fire_patch_lifetime", "fire_damage_fraction", "fire_tick", "surge_interval", "surge_speed", "surge_push_speed",
		"surge_height", "surge_warn_time", "surge_keg_count", "keg_fuse_time", "keg_blast_radius", "keg_damage_fraction"]

var teleport_player_to_fight: bool = true
var fight_start_distance: float = 8.0
var boss_intro_cinematic_enabled: bool = true
var boss_intro_deck_time: float = 2.8
var boss_intro_landing_hold: float = 4.2
var boss_intro_title: String = "CYBORG PIRATE CAPTAIN"
var boss_intro_subtitle: String = "SCOURGE OF THE NEON LAGOON"
var cutscene_letterbox_height: float = 86.0
var wave_barrier_enabled: bool = true
var wave_barrier_damage: float = 5.0
var wave_barrier_offset: float = 1.5
var wave_barrier_height: float = 6.5
## How solid the wave wall / surges look (1 = fully opaque, was 0.74 base) and how much they are clouded with murky green-grey.
var wave_opacity: float = 0.97
var wave_murk: float = 0.8
## Breaking waves (pirate_wave_breakers.gd): while the barrier stands, swells roll out of the wave wall and crash on the beach.
## Looks and sound only. Seconds between breakers (somewhere round the island), crest height (m), roll-in speed (m/s), width of
## one breaker (degrees of shoreline), how far the foam runs up the sand (m), crash loudness (dB).
var crashing_waves_enabled: bool = true
var crashing_wave_interval: float = 1.0
var crashing_wave_height: float = 4.0
var crashing_wave_speed: float = 3.8
var crashing_wave_arc_degrees: float = 56.0
var crashing_wave_wash_reach: float = 6.0
var crashing_wave_volume_db: float = -12.0
## Swept away: a wave that catches Space Nomad (a breaker on the beach, or a tide surge) carries them, riding in it, to the far
## side of the boss arena. Speed of the run a breaker sends across the island (m/s; a surge keeps its own surge_speed), how far
## past the arena's centre they are set down (share of its half width), height of that carrying wave and how high they ride in
## it (m), and the speed they are let go with (m/s). Off = breakers pass harmlessly and a surge only shoves (surge_push_speed).
var wave_carry_enabled: bool = true
var wave_carry_speed: float = 13.0
var wave_carry_arena_fraction: float = 0.85
var wave_carry_wave_height: float = 2.8
var wave_carry_ride_height: float = 0.9
var wave_carry_release_speed: float = 5.0
var wave_barrier_push_time: float = 0.55
var tide_phase_enabled: bool = true
var tide_cutscene_duration: float = 5.6
var tide_banner: String = "BROADSIDE // THE TIDE TURNS"
var broadside_shell_count: int = 5
var fire_patch_radius: float = 2.2
var fire_patch_lifetime: float = 14.0
var fire_damage_fraction: float = 0.04
var fire_tick: float = 0.6
var surge_interval: float = 7.0
var surge_speed: float = 10.0
var surge_push_speed: float = 13.0
var surge_height: float = 1.5
var surge_warn_time: float = 1.4
var surge_keg_count: int = 2
var keg_fuse_time: float = 2.4
var keg_blast_radius: float = 3.2
var keg_damage_fraction: float = 0.1

## True while a cutscene owns the camera.
var active: bool = false
var tide_started: bool = false

var car: Node3D
var player: CharacterBody3D
var boss: Node3D
var terrain: RefCounted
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
var _time: float = 0.0
var _water_y: float = -0.12
var _isle: Vector3 = Vector3.ZERO
var _isle_r: float = 36.0
var _arena: Vector3 = Vector3.ZERO
var _arena_r: float = 16.0
var _ship: Vector3 = Vector3.INF
var _ship_scale: float = 3.0
var _to_isle: Vector3 = Vector3(0.0, 0.0, -1.0) # flat, from the ship to the arena
var _side: Vector3 = Vector3(1.0, 0.0, 0.0)
var _start: Vector3 = Vector3.ZERO
var _tall: float = 3.2
var _shore: PackedFloat32Array = PackedFloat32Array()
var _barrier_on: bool = false
var _ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _ring_rise: float = 0.0
var _ring_goal: float = 0.0
var _spray: CPUParticles3D
var _breakers: Breakers
var _push: Dictionary = {}
var _push_cool: float = 0.0
var _carry: Dictionary = {}
var _carry_cool: float = 0.0
var _tails: Array = []
var _hazards_on: bool = false
var _surge_clock: float = 0.0
var _surges: Array = []
var _kegs: Array = []
var _fires: Array = []
var _shells: Array = []
var _fire_clock: float = 0.0
var _wave_shader: Shader
var _scorch_shader: Shader
var _keg_mesh: ArrayMesh
var _snd: Dictionary = {}
var _sfx: AudioStreamPlayer

# ---------------------------------------------------------------- setup

func setup(car_node: Node3D) -> void:
	car = car_node
	player = car.get("player") as CharacterBody3D
	boss = car.get("boss") as Node3D
	var world: RefCounted = car.get("world")
	terrain = world.get("terrain") if world != null else null
	_water_y = float(car.get("water_level_height"))
	if ResourceLoader.exists(FONT_PATH):
		font = load(FONT_PATH) as Font
	var islands: Array = car.get("islands")
	var isle: Dictionary = islands[1] if islands.size() > 1 else {"center": Vector3(0.0, 0.0, -150.0), "radius": 30.0}
	_isle = isle["center"]
	_isle_r = float(isle["radius"])
	var arena: Dictionary = car.call("_arena")
	_arena = arena["center"]
	_arena_r = (arena["bounds"] as Rect2).size.x * 0.5
	_ship = car.get("_ship_pos")
	_ship_scale = float(car.get("pirate_ship_3d_scale"))
	var d := (_arena - _ship) if _ship != Vector3.INF else Vector3(0.0, 0.0, -1.0)
	d.y = 0.0
	_to_isle = d.normalized() if d.length() > 0.5 else Vector3(0.0, 0.0, -1.0)
	_side = Vector3(-_to_isle.z, 0.0, _to_isle.x)
	_start = _arena + _to_isle * fight_start_distance
	_start.y = _ground(_start.x, _start.z) + 0.15
	_tall = 1.25 * float(boss.get("model_scale")) if boss != null else 3.2
	_make_shaders()
	_make_sounds()
	_build_overlay()
	_measure_shore()
	if wave_barrier_enabled:
		_build_ring()
	if boss != null:
		boss.set("intro_time", maxf(boss_intro_deck_time, 0.2))
		boss.connect("rage_started", _on_rage_started)
		boss.connect("defeated", _on_boss_defeated)

func _ground(x: float, z: float) -> float:
	return float(terrain.call("ground", x, z)) if terrain != null else 0.0

func _boss_ok() -> bool:
	return boss != null and is_instance_valid(boss) and bool(boss.get("alive"))

func _can_play() -> bool:
	return car != null and player != null and not PlayerHealth.is_dead and not bool(car.get("is_exiting")) and _boss_ok()

# ---------------------------------------------------------------- overlay

func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "PirateCinematicLayer"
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
	_card.offset_left = -560.0
	_card.offset_right = 560.0
	_card.offset_top = -250.0
	_card.offset_bottom = -110.0
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.modulate.a = 0.0
	_layer.add_child(_card)
	var title := _label(CheatState.display_name(boss_intro_title), 54, Color(0.7, 1.0, 1.0), Color(0.16, 0.02, 0.22), 10)
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_bottom = 74.0
	_card.add_child(title)
	for e: float in [-1.0, 1.0]:
		var rule := ColorRect.new()
		rule.color = Color(1.0, 0.35, 0.9, 0.9)
		rule.set_anchors_preset(Control.PRESET_CENTER_TOP)
		rule.offset_left = -250.0 if e < 0.0 else 16.0
		rule.offset_right = -16.0 if e < 0.0 else 250.0
		rule.offset_top = 82.0
		rule.offset_bottom = 84.0
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card.add_child(rule)
	var gem := ColorRect.new()
	gem.color = Color(0.4, 1.0, 1.0)
	gem.set_anchors_preset(Control.PRESET_CENTER_TOP)
	gem.offset_left = -5.0
	gem.offset_right = 5.0
	gem.offset_top = 78.0
	gem.offset_bottom = 88.0
	gem.rotation = PI * 0.25
	gem.pivot_offset = Vector2(5.0, 5.0)
	gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(gem)
	var sub := _label(boss_intro_subtitle, 22, Color(1.0, 0.55, 0.95), Color(0.1, 0.0, 0.14), 6)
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
	for key: String in ["hud", "health_hud"]:
		var h := car.get(key) as CanvasLayer
		if h != null:
			h.visible = on

# ---------------------------------------------------------------- cutscene plumbing

## Called by the car right after he is spawned on the deck.
func start_intro() -> void:
	_barrier_on = wave_barrier_enabled
	_ring_goal = 1.0
	if player != null and teleport_player_to_fight and not PlayerHealth.is_dead:
		player.global_position = _start
		player.velocity = Vector3.ZERO
	if not boss_intro_cinematic_enabled or active or not _can_play():
		return
	_begin("intro")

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
	_cam.name = "PirateCutsceneCam"
	_cam.far = 4000.0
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
	if _boss_ok():
		boss.call("cinematic_end")
	if kind == "tide":
		_enter_tide_state()
		if _boss_ok():
			car.call("_show_banner", tide_banner)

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
				_tide_step()
	_update_ring(delta)
	_update_barrier(delta)
	_update_shells(delta)
	_update_surges(delta)
	_update_carry(delta)
	_update_kegs(delta)
	_update_fires(delta)

# ---------------------------------------------------------------- entrance

## Shots follow his own states (pirate_boss.gd): INTRO on the deck -> LEAP across the channel -> landed (held for the roar).
func _intro_step() -> void:
	var st := int(boss.get("state"))
	var bp := boss.global_position
	if st == 0:
		# Low on the deck, looking up at him against the rigging.
		var k := smoothstep(0.0, boss_intro_deck_time, _t)
		var eye := bp + _to_isle * lerpf(7.5, 5.6, k) + _side * lerpf(2.6, 1.6, k) + Vector3(0.0, 0.7 + 0.5 * k, 0.0)
		_look(eye, bp + Vector3(0.0, _tall * 0.62, 0.0), lerpf(58.0, 50.0, k), smoothstep(0.0, 0.8, _t))
	elif st == 1:
		# From the clearing: he comes over the water at the camera.
		var eye := _start + _to_isle * 3.5 + _side * 3.0 + Vector3(0.0, 2.2, 0.0)
		_look(eye, bp + Vector3(0.0, _tall * 0.5, 0.0), 62.0)
	else:
		if _once("land"):
			_flags["land_t"] = _t
			_shake = 0.2
			boss.call("cinematic_begin", &"cry")
			_show_card(maxf(boss_intro_landing_hold - 1.6, 1.0))
			_play_sfx("boom", -4.0, 0.8)
			_play_sfx("roar", -6.0)
		var since := _t - float(_flags["land_t"])
		var to_p := _start - bp
		to_p.y = 0.0
		boss.rotation.y = lerp_angle(boss.rotation.y, atan2(to_p.x, to_p.z), 0.12)
		var hold := maxf(boss_intro_landing_hold, 1.0)
		if since < hold * 0.62:
			var k := clampf(since / (hold * 0.62), 0.0, 1.0)
			var eye := bp + _to_isle * lerpf(6.2, 7.4, k) - _side * 2.4 + Vector3(0.0, 0.9 + 0.3 * k, 0.0)
			_look(eye, bp + Vector3(0.0, _tall * 0.6, 0.0), lerpf(52.0, 58.0, k))
		else:
			# Pull up and back: the sea standing up round the island.
			var k := clampf((since - hold * 0.62) / (hold * 0.38), 0.0, 1.0)
			var eye := _arena + _to_isle * lerpf(16.0, 22.0, k) + _side * 6.0 + Vector3(0.0, lerpf(7.0, 11.0, k), 0.0)
			_look(eye, _arena - _to_isle * 8.0 + Vector3(0.0, 2.5, 0.0), 68.0)
		if since >= hold:
			_finish()
			return
	if _t > boss_intro_deck_time + boss_intro_landing_hold + 8.0:
		_finish()

# ---------------------------------------------------------------- wave barrier

## Outer shoreline of the fight island, one radius per 5 degrees (scanned inward from open water).
func _measure_shore() -> void:
	_shore.resize(72)
	for i in 72:
		var a := TAU * float(i) / 72.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		var r := _isle_r * 1.35
		while r > _isle_r * 0.35:
			var p := _isle + dir * r
			if _ground(p.x, p.z) > _water_y + 0.04:
				break
			r -= 0.5
		_shore[i] = r
	# Smooth single-sample spikes (rocks, piles) so the ring is a clean sweep.
	var out := PackedFloat32Array()
	out.resize(72)
	for i in 72:
		out[i] = (_shore[(i + 71) % 72] + _shore[i] * 2.0 + _shore[(i + 1) % 72]) * 0.25
	_shore = out

func _shore_r(angle: float) -> float:
	var f := fposmod(angle, TAU) / TAU * 72.0
	var i := int(f) % 72
	return lerpf(_shore[i], _shore[(i + 1) % 72], f - floor(f))

func _make_shaders() -> void:
	_wave_shader = Shader.new()
	_wave_shader.code = "
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque, specular_schlick_ggx;
uniform float rise = 1.0;
uniform float straight = 0.0;
uniform float opacity = 0.97;
uniform float murk = 0.8;
uniform sampler2D foam_tex : source_color, repeat_enable;
varying float crest;
varying float along;
void vertex() {
	float a = mix(atan(VERTEX.z, VERTEX.x), VERTEX.x * 0.21, straight);
	along = a;
	float swell = 0.84 + 0.11 * sin(a * 5.0 + TIME * 1.1) + 0.05 * sin(a * 11.0 - TIME * 1.9);
	crest = COLOR.r;
	VERTEX.y *= rise * swell;
	// the lip curls toward the land and breathes
	vec2 inward = mix(-normalize(VERTEX.xz), vec2(0.0, 1.0), straight);
	VERTEX.xz += inward * COLOR.g * rise * (0.9 + 0.5 * sin(TIME * 1.7 + a * 5.0));
}
void fragment() {
	vec2 uv = vec2(along * 3.0 + TIME * 0.05, UV.y * 2.0 - TIME * 0.35);
	float f = texture(foam_tex, uv).r;
	float f2 = texture(foam_tex, uv * 2.7 + vec2(0.3, TIME * 0.2)).r;
	float foam = smoothstep(0.78, 1.05, crest * 0.8 + f * 0.45) + 0.5 * smoothstep(0.8, 1.0, f2 * crest + 0.2 * (1.0 - UV.y));
	foam = clamp(foam, 0.0, 1.0);
	vec3 deep = vec3(0.02, 0.3, 0.4);
	vec3 teal = vec3(0.12, 0.72, 0.74);
	vec3 water = mix(deep, teal, smoothstep(0.1, 0.9, crest));
	water = mix(water, vec3(0.015, 0.06, 0.07), murk);
	ALBEDO = mix(water, vec3(0.92, 1.0, 1.0), foam);
	EMISSION = vec3(0.03, 0.4, 0.45) * (0.25 + crest) * (1.0 - foam) * 0.6 * (1.0 - murk * 0.7);
	ROUGHNESS = mix(0.08, 0.6, foam);
	SPECULAR = 0.7;
	ALPHA = clamp((opacity + foam * (1.0 - opacity)) * smoothstep(0.0, 0.08, rise), 0.0, 1.0);
}
"
	_scorch_shader = Shader.new()
	_scorch_shader.code = "
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float fade = 1.0;
uniform float seed = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), f.x), f.y); }
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float edge = 0.7 + 0.22 * vn(vec2(ang * 2.5 + seed, seed)) + 0.06 * vn(vec2(ang * 11.0, seed));
	float body = 1.0 - smoothstep(edge - 0.25, edge, r);
	float n = vn(p * 7.0 + seed) * 0.6 + vn(p * 19.0 + seed * 2.0) * 0.4;
	float ember = smoothstep(0.62, 0.9, n) * (0.6 + 0.4 * sin(TIME * 3.0 + n * 20.0));
	float crack = smoothstep(0.48, 0.52, n) * (1.0 - smoothstep(0.52, 0.6, n));
	ALBEDO = mix(vec3(0.03, 0.025, 0.02), vec3(0.12, 0.08, 0.05), n);
	EMISSION = (vec3(2.6, 0.7, 0.12) * ember + vec3(1.8, 0.4, 0.05) * crack * 0.8) * fade;
	ROUGHNESS = 0.9;
	ALPHA = body * clamp(0.8 + ember, 0.0, 1.0) * fade;
}
"

## Wave cross-section rows: [offset out from the shoreline, height share, crest 0..1, lip curl in metres].
const WAVE_ROWS := [[-1.5, 0.0, 0.0, 0.0], [0.6, 0.22, 0.25, 0.0], [2.2, 0.62, 0.6, 0.15], [3.4, 0.94, 0.95, 0.45], [4.0, 1.0, 1.0, 0.7],
		[4.9, 0.86, 0.8, 0.4], [6.4, 0.45, 0.4, 0.0], [9.5, 0.0, 0.05, 0.0]]

func _wave_mat(straight: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _wave_shader
	m.set_shader_parameter("straight", 1.0 if straight else 0.0)
	m.set_shader_parameter("rise", 0.0)
	m.set_shader_parameter("opacity", wave_opacity)
	m.set_shader_parameter("murk", wave_murk)
	if ResourceLoader.exists(FOAM_TEX):
		m.set_shader_parameter("foam_tex", load(FOAM_TEX))
	return m

func _build_ring() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 144
	var rows := WAVE_ROWS.size()
	for i in n + 1:
		var a := TAU * float(i % n) / float(n)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var base := _shore_r(a) + wave_barrier_offset
		for j in rows:
			var q: Array = WAVE_ROWS[j]
			st.set_color(Color(float(q[2]), float(q[3]), 0.0))
			st.set_uv(Vector2(float(i) / float(n) * 40.0, float(j) / float(rows - 1)))
			st.add_vertex(dir * (base + float(q[0])) + Vector3(0.0, float(q[1]) * wave_barrier_height, 0.0))
	for i in n:
		for j in rows - 1:
			var a0 := i * rows + j
			var b0 := (i + 1) * rows + j
			for idx: int in [a0, b0, a0 + 1, b0, b0 + 1, a0 + 1]:
				st.add_index(idx)
	st.generate_normals()
	_ring_mat = _wave_mat(false)
	_ring = MeshInstance3D.new()
	_ring.name = "WaveBarrier"
	_ring.mesh = st.commit()
	_ring.material_override = _ring_mat
	_ring.position = Vector3(_isle.x, _water_y - 0.05, _isle.z)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring)
	_spray = CPUParticles3D.new()
	_spray.name = "WaveSpray"
	_spray.amount = 220
	_spray.lifetime = 1.7
	_spray.emitting = false
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_spray.emission_ring_axis = Vector3.UP
	var avg := 0.0
	for r in _shore:
		avg += r
	avg /= 72.0
	_spray.emission_ring_radius = avg + wave_barrier_offset + 5.0
	_spray.emission_ring_inner_radius = avg + wave_barrier_offset + 1.5
	_spray.emission_ring_height = 1.0
	_spray.position = Vector3(_isle.x, _water_y + wave_barrier_height * 0.8, _isle.z)
	_spray.direction = Vector3.UP
	_spray.spread = 50.0
	_spray.initial_velocity_min = 1.5
	_spray.initial_velocity_max = 5.0
	_spray.gravity = Vector3(0.0, -6.0, 0.0)
	_spray.scale_amount_min = 0.8
	_spray.scale_amount_max = 2.6
	_spray.color = Color(0.9, 1.0, 1.0, 0.4)
	_spray.color_ramp = _fade_ramp()
	_spray.mesh = _puff_quad(false)
	_spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_spray)
	if crashing_waves_enabled:
		_breakers = Breakers.new()
		_breakers.name = "WaveBreakers"
		_breakers.interval = crashing_wave_interval
		_breakers.wave_height = crashing_wave_height
		_breakers.wave_speed = crashing_wave_speed
		_breakers.arc_degrees = crashing_wave_arc_degrees
		_breakers.wash_reach = crashing_wave_wash_reach
		_breakers.volume_db = crashing_wave_volume_db
		_breakers.murk = wave_murk
		_breakers.position = _ring.position
		add_child(_breakers)
		# crests start inside the body of the wave wall, so each breaker grows out of its face
		var foam: Texture2D = load(FOAM_TEX) as Texture2D if ResourceLoader.exists(FOAM_TEX) else null
		_breakers.setup(_isle, _water_y, _shore_r, _ground, wave_barrier_offset + 3.2, foam)

func _fade_ramp() -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	return g

var _puff_tex: GradientTexture2D

func _puff_quad(additive: bool) -> QuadMesh:
	if _puff_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
		_puff_tex = GradientTexture2D.new()
		_puff_tex.gradient = g
		_puff_tex.fill = GradientTexture2D.FILL_RADIAL
		_puff_tex.fill_from = Vector2(0.5, 0.5)
		_puff_tex.fill_to = Vector2(0.5, 0.0)
		_puff_tex.width = 64
		_puff_tex.height = 64
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _puff_tex
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var qm := QuadMesh.new()
	qm.material = mat
	return qm

func _update_ring(delta: float) -> void:
	if _ring == null:
		return
	_ring_rise = move_toward(_ring_rise, _ring_goal, delta / 2.2)
	_ring.visible = _ring_rise > 0.01
	_ring_mat.set_shader_parameter("rise", _ring_rise)
	_spray.emitting = _ring_rise > 0.5
	if _breakers != null:
		# breakers come once the wall is up, stop when he falls, and run taller and closer together in the tide phase
		_breakers.running = _barrier_on and _ring_rise > 0.7 and _boss_ok()
		_breakers.intensity = clampf(_ring_rise, 1.0, 1.5)

## In the waves = past the shoreline by wave_barrier_offset (wading out, swimming, or out along a bridge).
func _update_barrier(delta: float) -> void:
	_push_cool = maxf(_push_cool - delta, 0.0)
	if player == null:
		return
	if not _push.is_empty():
		_push["t"] = float(_push["t"]) + delta
		var k := clampf(float(_push["t"]) / maxf(wave_barrier_push_time, 0.1), 0.0, 1.0)
		var a: Vector3 = _push["from"]
		var b: Vector3 = _push["to"]
		player.global_position = a.lerp(b, k) + Vector3(0.0, sin(k * PI) * 2.2, 0.0)
		player.velocity = Vector3.ZERO
		if k >= 1.0:
			_push.clear()
			_push_cool = 0.3
		return
	if not _barrier_on or active or _push_cool > 0.0 or not _carry.is_empty() or PlayerHealth.is_dead or bool(car.get("is_exiting")):
		return
	var rel := player.global_position - _isle
	rel.y = 0.0
	var dist := rel.length()
	if dist < _isle_r * 0.3:
		return
	var ang := atan2(rel.z, rel.x)
	var shore := _shore_r(ang)
	if dist <= shore + wave_barrier_offset:
		return
	var dir := rel / dist
	var land := _isle + dir * maxf(shore - 3.0, 1.0)
	land.y = maxf(_ground(land.x, land.z), _water_y) + 0.2
	_push = {"from": player.global_position, "to": land, "t": 0.0}
	_play_sfx("roar", -5.0, 1.25)
	_splash(player.global_position, 2.0)
	if PlayerHealth.damage(wave_barrier_damage):
		car.call("_show_banner", "THE WAVES THROW YOU BACK // -%d HP" % int(round(wave_barrier_damage)))
	else:
		car.call("_show_banner", "THE WAVES THROW YOU BACK")

func _splash(at: Vector3, size: float) -> void:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 26
	p.lifetime = 1.0
	p.direction = Vector3.UP
	p.spread = 45.0
	p.initial_velocity_min = 3.0 * size
	p.initial_velocity_max = 6.5 * size
	p.gravity = Vector3(0.0, -14.0, 0.0)
	p.scale_amount_min = 0.5 * size
	p.scale_amount_max = 1.3 * size
	p.color = Color(0.9, 1.0, 1.0, 0.55)
	p.color_ramp = _fade_ramp()
	p.mesh = _puff_quad(false)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = at
	add_child(p)
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)

# ---------------------------------------------------------------- phase 2: the broadside

func _on_rage_started() -> void:
	if not tide_phase_enabled or tide_started:
		return
	tide_started = true
	if active or not _can_play():
		_fire_broadside(0.0)
		_enter_tide_state()
		return
	_begin("tide")
	boss.call("cinematic_begin", &"cry")
	var to_ship := -_to_isle
	create_tween().tween_property(boss, "rotation:y", boss.rotation.y + wrapf(atan2(to_ship.x, to_ship.z) - boss.rotation.y, -PI, PI), 0.5)
	_play_sfx("roar", -6.0, 0.9)

func _tide_step() -> void:
	var bp := boss.global_position
	var d := maxf(tide_cutscene_duration, 3.0)
	var t1 := d * 0.27
	var t2 := d * 0.56
	if _t >= t1 * 0.75 and _once("fire"):
		_fire_broadside(d * 0.36)
	if _t < t1:
		# He turns to the ship and calls the guns.
		var k := clampf(_t / t1, 0.0, 1.0)
		var eye := bp - _to_isle * lerpf(6.4, 5.4, k) + _side * 2.2 + Vector3(0.0, 0.9, 0.0)
		_look(eye, bp + Vector3(0.0, _tall * 0.6, 0.0), lerpf(56.0, 50.0, k), smoothstep(0.0, 0.7, _t))
	elif _t < t2:
		# Over his shoulder: the galleon's side lights up.
		var k := clampf((_t - t1) / (t2 - t1), 0.0, 1.0)
		var eye := bp + _to_isle * 5.5 - _side * 2.6 + Vector3(0.0, _tall * 0.9 + 0.6 * k, 0.0)
		var ship_at := (_ship if _ship != Vector3.INF else bp - _to_isle * 40.0) + Vector3(0.0, 6.0, 0.0)
		_look(eye, ship_at, lerpf(50.0, 44.0, k))
	else:
		# High over the clearing as the shells land.
		var k := clampf((_t - t2) / (d - t2), 0.0, 1.0)
		var eye := _arena + _side * lerpf(15.0, 17.0, k) + _to_isle * 9.0 + Vector3(0.0, lerpf(10.0, 12.5, k), 0.0)
		_look(eye, _arena + Vector3(0.0, 1.0, 0.0), 64.0)
	if _t >= d:
		_finish()

## Muzzle flashes along the galleon's island-side rail and shells arcing in. `flight` 0 = land at once (no cutscene).
func _fire_broadside(flight: float) -> void:
	var n := maxi(broadside_shell_count, 1)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var bp := boss.global_position if _boss_ok() else _arena
	var pp := player.global_position if player != null else _arena
	for i in n:
		# Spread round the clearing, never on top of him or Space Nomad.
		var at := _arena
		for attempt in 12:
			var a := TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / float(n)
			var r := rng.randf_range(0.35, 0.85) * _arena_r
			at = _arena + Vector3(cos(a) * r, 0.0, sin(a) * r)
			if Vector2(at.x - bp.x, at.z - bp.z).length() > 4.5 and Vector2(at.x - pp.x, at.z - pp.z).length() > 4.5:
				break
		at.y = _ground(at.x, at.z)
		if flight <= 0.0 or _ship == Vector3.INF:
			_shell_impact(at, true)
			continue
		var gun := _ship + _to_isle * (2.4 * _ship_scale) + _side * ((float(i) - float(n - 1) * 0.5) * 1.6 * _ship_scale) + Vector3(0.0, 1.1 * _ship_scale, 0.0)
		var delay := 0.12 * float(i) + rng.randf_range(0.0, 0.08)
		get_tree().create_timer(delay).timeout.connect(_launch_shell.bind(gun, at, flight - delay * 0.5))

func _launch_shell(gun: Vector3, at: Vector3, flight: float) -> void:
	_flash(gun, Color(1.0, 0.7, 0.35), 9.0, 30.0, 0.35)
	_burst(gun, Color(1.0, 0.75, 0.4, 0.9), 14, 0.5, 4.0, 2.5, true)
	_burst(gun, Color(0.55, 0.55, 0.6, 0.5), 10, 2.2, 2.0, 4.0, false)
	_play_sfx("boom", -7.0, randf_range(0.85, 1.1))
	var ball: MeshInstance3D = boss.call("_plasma_ball", Color(2.4, 1.1, 0.3)) if _boss_ok() else MeshInstance3D.new()
	ball.scale = Vector3.ONE * 1.6
	add_child(ball)
	ball.global_position = gun
	_shells.append({"node": ball, "from": gun, "to": at, "t": 0.0, "dur": maxf(flight, 0.4)})

func _update_shells(delta: float) -> void:
	if _shells.is_empty():
		return
	var keep: Array = []
	for s: Dictionary in _shells:
		s["t"] = float(s["t"]) + delta
		var k := clampf(float(s["t"]) / float(s["dur"]), 0.0, 1.0)
		var a: Vector3 = s["from"]
		var b: Vector3 = s["to"]
		var node := s["node"] as Node3D
		node.global_position = a.lerp(b, k) + Vector3(0.0, sin(k * PI) * 14.0, 0.0)
		if k < 1.0:
			keep.append(s)
			continue
		node.queue_free()
		_shell_impact(b, true)
	_shells = keep

func _shell_impact(at: Vector3, long_fire: bool) -> void:
	_explosion(at, 1.0)
	if active:
		_shake = maxf(_shake, 0.14)
	_add_fire(at, fire_patch_radius, fire_patch_lifetime * (1.6 if long_fire else 1.0))

func _flash(at: Vector3, col: Color, energy: float, reach: float, time: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = reach
	l.position = at
	add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, time)
	tw.tween_callback(l.queue_free)

func _burst(at: Vector3, col: Color, amount: int, life: float, speed: float, size: float, additive: bool) -> void:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = amount
	p.lifetime = life
	p.direction = Vector3.UP
	p.spread = 80.0 if additive else 40.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, 1.5 if not additive else -2.0, 0.0)
	p.scale_amount_min = size * 0.5
	p.scale_amount_max = size
	p.color = col
	p.color_ramp = _fade_ramp()
	p.mesh = _puff_quad(additive)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = at
	add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 0.6).timeout.connect(p.queue_free)

func _explosion(at: Vector3, size: float) -> void:
	var c := at + Vector3(0.0, 0.6, 0.0)
	_flash(c + Vector3(0.0, 0.8, 0.0), Color(1.0, 0.62, 0.25), 10.0 * size, 16.0 * size, 0.45)
	_burst(c, Color(1.0, 0.8, 0.45, 0.95), 22, 0.55, 7.0 * size, 3.4 * size, true)
	_burst(c, Color(1.0, 0.4, 0.12, 0.8), 16, 0.8, 4.5 * size, 2.6 * size, true)
	_burst(c, Color(0.2, 0.19, 0.2, 0.6), 14, 2.4, 3.0 * size, 4.5 * size, false)
	# flung grit
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 28
	p.lifetime = 1.1
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 5.0 * size
	p.initial_velocity_max = 12.0 * size
	p.gravity = Vector3(0.0, -18.0, 0.0)
	var sm := SphereMesh.new()
	sm.radius = 0.05
	sm.height = 0.1
	sm.radial_segments = 5
	sm.rings = 3
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.albedo_color = Color(2.4, 1.2, 0.35)
	sm.material = em
	p.mesh = sm
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.6
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = c
	add_child(p)
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)
	_play_sfx("boom", -3.0, randf_range(0.7, 0.95))

func _enter_tide_state() -> void:
	if _hazards_on or not _boss_ok():
		return
	_hazards_on = true
	_surge_clock = surge_interval * 0.45
	_ring_goal = 1.25 # the sea stands higher from here on

func _on_boss_defeated(_b: Node3D) -> void:
	if active:
		_finish()
	_hazards_on = false
	_barrier_on = false
	_ring_goal = 0.0
	for k: Dictionary in _kegs:
		if is_instance_valid(k["node"]):
			(k["node"] as Node).queue_free()
	_kegs.clear()
	for f: Dictionary in _fires:
		f["life"] = minf(float(f["life"]), 1.5)
	for s: Dictionary in _surges:
		s["dying"] = true

# ---------------------------------------------------------------- burning ground

func _add_fire(at: Vector3, radius: float, life: float) -> void:
	var holder := Node3D.new()
	holder.position = Vector3(at.x, _ground(at.x, at.z), at.z)
	add_child(holder)
	var mat := ShaderMaterial.new()
	mat.shader = _scorch_shader
	mat.set_shader_parameter("seed", randf() * 30.0)
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.5, radius * 2.5)
	var scorch := MeshInstance3D.new()
	scorch.mesh = pm
	scorch.material_override = mat
	scorch.position.y = 0.06
	scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(scorch)
	var flames: Array = []
	if ResourceLoader.exists(FIRE_SHADER):
		var sh: Shader = load(FIRE_SHADER)
		for q in 6:
			var a := TAU * float(q) / 5.0 + randf() * 0.6
			var r := 0.0 if q == 0 else radius * randf_range(0.35, 0.7)
			var fm := ShaderMaterial.new()
			fm.shader = sh
			if ResourceLoader.exists(FOAM_TEX):
				fm.set_shader_parameter("soft", load(FOAM_TEX))
			fm.set_shader_parameter("seed", randf() * 9.0)
			var qm := QuadMesh.new()
			var s := randf_range(0.8, 1.3) if q > 0 else 1.6
			qm.size = Vector2(0.95 * s, 1.4 * s)
			var mi := MeshInstance3D.new()
			mi.mesh = qm
			mi.material_override = fm
			mi.position = Vector3(cos(a) * r, 0.62 * s, sin(a) * r)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(mi)
			flames.append(mi)
	var sparks := CPUParticles3D.new()
	sparks.amount = 18
	sparks.lifetime = 1.5
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = radius * 0.6
	sparks.direction = Vector3.UP
	sparks.spread = 20.0
	sparks.initial_velocity_min = 1.0
	sparks.initial_velocity_max = 3.0
	sparks.gravity = Vector3(0.4, 1.5, 0.1)
	var sm := SphereMesh.new()
	sm.radius = 0.02
	sm.height = 0.04
	sm.radial_segments = 4
	sm.rings = 2
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.albedo_color = Color(2.6, 1.3, 0.3)
	sm.material = em
	sparks.mesh = sm
	sparks.position.y = 0.4
	holder.add_child(sparks)
	var smoke := CPUParticles3D.new()
	smoke.amount = 10
	smoke.lifetime = 3.0
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = radius * 0.4
	smoke.direction = Vector3.UP
	smoke.spread = 12.0
	smoke.initial_velocity_min = 1.2
	smoke.initial_velocity_max = 2.4
	smoke.gravity = Vector3(0.8, 0.6, 0.0)
	smoke.scale_amount_min = 1.4
	smoke.scale_amount_max = 3.4
	smoke.color = Color(0.16, 0.15, 0.16, 0.4)
	smoke.color_ramp = _fade_ramp()
	smoke.mesh = _puff_quad(false)
	smoke.position.y = 1.6
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(smoke)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 3.0
	light.omni_range = radius * 4.0
	light.position.y = 1.3
	holder.add_child(light)
	_fires.append({"node": holder, "mat": mat, "light": light, "flames": flames, "sparks": sparks, "smoke": smoke, "r": radius, "life": life,
			"at": holder.position, "seed": randf() * 10.0})

func _update_fires(delta: float) -> void:
	if _fires.is_empty():
		return
	_fire_clock -= delta
	var tick := _fire_clock <= 0.0
	if tick:
		_fire_clock = maxf(fire_tick, 0.1)
	var keep: Array = []
	var burned := false
	for f: Dictionary in _fires:
		f["life"] = float(f["life"]) - delta
		var fade := clampf(float(f["life"]) / 1.5, 0.0, 1.0)
		if fade <= 0.0:
			(f["node"] as Node).queue_free()
			continue
		keep.append(f)
		(f["mat"] as ShaderMaterial).set_shader_parameter("fade", fade)
		(f["light"] as OmniLight3D).light_energy = 3.0 * fade * (0.8 + 0.2 * sin(_time * 11.0 + float(f["seed"])))
		for mi: MeshInstance3D in f["flames"]:
			mi.scale = Vector3(1.0, fade, 1.0)
			# flames are flat cards: turn them to the camera round the vertical
			var cam := get_viewport().get_camera_3d()
			if cam != null:
				var to := cam.global_position - mi.global_position
				mi.rotation.y = atan2(to.x, to.z)
		if fade < 1.0:
			(f["sparks"] as CPUParticles3D).emitting = false
			(f["smoke"] as CPUParticles3D).emitting = false
		if tick and not burned and fade > 0.6 and player != null and not active and not PlayerHealth.is_dead and _carry.is_empty():
			var at: Vector3 = f["at"]
			var p := player.global_position
			if Vector2(p.x - at.x, p.z - at.z).length() < float(f["r"]) and p.y < at.y + 1.3:
				burned = true
				var dmg := PlayerHealth.max_health * fire_damage_fraction
				if PlayerHealth.damage(dmg):
					car.call("_show_banner", "BURNING // -%d HP" % int(round(dmg)))
	_fires = keep

# ---------------------------------------------------------------- surges + powder kegs

func _surge_mesh(length: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 40
	var rows := WAVE_ROWS.size()
	for i in n + 1:
		var x := (float(i) / float(n) - 0.5) * length
		var taper := smoothstep(0.0, 0.18, 0.5 - absf(float(i) / float(n) - 0.5))
		for j in rows:
			var q: Array = WAVE_ROWS[j]
			st.set_color(Color(float(q[2]), float(q[3]) * 0.4, 0.0))
			st.set_uv(Vector2(float(i) / float(n) * 10.0, float(j) / float(rows - 1)))
			# local +z is the direction of travel; the steep face leads
			st.add_vertex(Vector3(x, float(q[1]) * height * taper, 2.0 - float(q[0]) * 0.55))
	for i in n:
		for j in rows - 1:
			var a0 := i * rows + j
			var b0 := (i + 1) * rows + j
			for idx: int in [a0, b0, a0 + 1, b0, b0 + 1, a0 + 1]:
				st.add_index(idx)
	st.generate_normals()
	return st.commit()

## Foam torn off the crest of a travelling wave (local +z = its direction of travel).
func _crest_foam(length: float, height: float) -> CPUParticles3D:
	var foam := CPUParticles3D.new()
	foam.amount = clampi(int(length * 1.6), 16, 60)
	foam.lifetime = 0.9
	foam.local_coords = false
	foam.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	foam.emission_box_extents = Vector3(length * 0.45, 0.2, 0.5)
	foam.position = Vector3(0.0, height * 0.8, 1.2)
	foam.direction = Vector3.UP
	foam.spread = 40.0
	foam.initial_velocity_min = 1.0
	foam.initial_velocity_max = 3.5
	foam.gravity = Vector3(0.0, -7.0, 0.0)
	foam.scale_amount_min = 0.5
	foam.scale_amount_max = 1.5
	foam.color = Color(0.92, 1.0, 1.0, 0.5)
	foam.color_ramp = _fade_ramp()
	foam.mesh = _puff_quad(false)
	foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return foam

## A straight travelling wave with foam flying off its crest, running along `dir` (local +z). Returns [node, material].
func _wave_runner(length: float, height: float, dir: Vector3) -> Array:
	var node := Node3D.new()
	node.rotation.y = atan2(dir.x, dir.z)
	add_child(node)
	var mat := _wave_mat(true)
	var mi := MeshInstance3D.new()
	mi.mesh = _surge_mesh(length, height)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	node.add_child(_crest_foam(length, height))
	return [node, mat]

func _spawn_surge() -> void:
	var a := randf() * TAU
	var dir := Vector3(cos(a), 0.0, sin(a))
	var reach := _arena_r + 9.0
	var length := _arena_r * 2.0 + 6.0
	var runner := _wave_runner(length, surge_height, dir)
	var node := runner[0] as Node3D
	var mat := runner[1] as ShaderMaterial
	node.position = _arena - dir * reach + Vector3(0.0, 0.05, 0.0)
	var kegs: Array = []
	for k in maxi(surge_keg_count, 0):
		var keg := _make_keg()
		node.add_child(keg)
		var lat := randf_range(-0.7, 0.7) * _arena_r
		keg.position = Vector3(lat, surge_height * 0.55, 1.6)
		kegs.append({"node": keg, "drop": reach + randf_range(-0.75, 0.6) * _arena_r, "lat": lat})
	_play_sfx("roar", -8.0, randf_range(0.9, 1.1))
	_surges.append({"node": node, "mat": mat, "dir": dir, "s": -reach, "reach": reach, "half": length * 0.5, "warn": maxf(surge_warn_time, 0.1), "rise": 0.0,
			"hit": false, "kegs": kegs, "dying": false})

func _update_surges(delta: float) -> void:
	if _hazards_on and not active and _boss_ok() and player != null and not PlayerHealth.is_dead and surge_interval > 0.0:
		_surge_clock -= delta
		if _surge_clock <= 0.0:
			_surge_clock = surge_interval * randf_range(0.85, 1.2)
			_spawn_surge()
	if _surges.is_empty():
		return
	var keep: Array = []
	for s: Dictionary in _surges:
		var node := s["node"] as Node3D
		var dir: Vector3 = s["dir"]
		var ending := bool(s["dying"]) or float(s["s"]) > float(s["reach"]) - 5.0
		s["rise"] = move_toward(float(s["rise"]), 0.0 if ending else 1.0, delta / (0.5 if ending else float(s["warn"])))
		(s["mat"] as ShaderMaterial).set_shader_parameter("rise", float(s["rise"]))
		if float(s["warn"]) > 0.0:
			s["warn"] = float(s["warn"]) - delta # gathering at the shore before it runs
		else:
			var before := float(s["s"])
			s["s"] = before + surge_speed * delta
			var now := float(s["s"])
			node.position = _arena + dir * now + Vector3(0.0, 0.05, 0.0)
			# the face catches Space Nomad and carries them off (jumping clear or rolling through dodges it)
			if not bool(s["hit"]) and player != null and not active and not PlayerHealth.is_dead:
				var rel := player.global_position - _arena
				var along := rel.x * dir.x + rel.z * dir.z
				var lat := absf(-rel.x * dir.z + rel.z * dir.x)
				if before + 1.5 < along and along <= now + 1.5 and lat < float(s["half"]):
					s["hit"] = true
					var feet := player.global_position.y - _ground(player.global_position.x, player.global_position.z)
					var rolling := bool(player.get("is_rolling"))
					if feet < surge_height * 0.75 and not rolling:
						_splash(player.global_position, 1.3)
						car.call("_show_banner", "SWEPT BY THE SURGE")
						if wave_carry_enabled and _carry.is_empty() and _push.is_empty():
							_begin_carry(dir, s)
						else:
							player.velocity += dir * surge_push_speed + Vector3(0.0, 3.5, 0.0)
			# kegs ground where the water leaves them
			var held: Array = []
			for k: Dictionary in s["kegs"]:
				if now + float(s["reach"]) < float(k["drop"]):
					held.append(k)
					continue
				var keg := k["node"] as Node3D
				var at := keg.global_position
				node.remove_child(keg)
				add_child(keg)
				at.y = _ground(at.x, at.z) + 0.38
				keg.global_position = at
				keg.rotation = Vector3(PI * 0.5, randf() * TAU, 0.0)
				_arm_keg(keg)
			s["kegs"] = held
			# the water douses any fire it crosses
			for f: Dictionary in _fires:
				var fat: Vector3 = f["at"]
				var fr := fat - _arena
				var fa := fr.x * dir.x + fr.z * dir.z
				if before < fa and fa <= now and float(f["life"]) > 1.5:
					f["life"] = 1.5
					_burst(fat + Vector3(0.0, 0.8, 0.0), Color(0.85, 0.9, 0.95, 0.5), 12, 1.6, 2.5, 3.5, false)
		if float(s["rise"]) <= 0.0 and ending:
			for k: Dictionary in s["kegs"]:
				(k["node"] as Node).queue_free()
			node.queue_free()
			continue
		keep.append(s)
	_surges = keep

# ---------------------------------------------------------------- swept away

## A wave running along `dir` picks Space Nomad up and carries them to the far side of the arena. `surge` = the tide surge doing
## the carrying; empty = a breaker caught them on the beach, and a wave of its own runs them across the island.
func _begin_carry(dir: Vector3, surge: Dictionary) -> void:
	var side := Vector3(-dir.z, 0.0, dir.x)
	var rel := player.global_position - _arena
	var along := rel.x * dir.x + rel.z * dir.z
	# set down on the far side, and never short of a real ride
	var end := maxf(_arena_r * clampf(wave_carry_arena_fraction, 0.1, 1.0), along + 6.0)
	if not surge.is_empty():
		end = minf(end, float(surge["reach"]) - 5.5) # before the surge itself sinks away
	# they drift toward the middle of the wave's path, and are always set down on dry land well inside the wave barrier
	var lat := rel.x * side.x + rel.z * side.z
	var lat_goal := clampf(lat, -_arena_r * 0.5, _arena_r * 0.5)
	for i in 24:
		var p := _arena + dir * end + side * lat_goal
		var from_isle := p - _isle
		if end <= along + 2.0 or Vector2(from_isle.x, from_isle.z).length() < _shore_r(atan2(from_isle.z, from_isle.x)) - 3.0:
			break
		end -= 1.0
	_carry = {"dir": dir, "side": side, "lat": lat, "lat_goal": lat_goal, "along": along, "end": end, "surge": surge, "t": 0.0,
			"y": player.global_position.y}
	if surge.is_empty():
		# a breaker of its own to ride: a curling crest that folds over them all the way across
		var length := 14.0
		var runner: Array = _breakers.make_runner(length, wave_carry_wave_height)
		var node := Node3D.new()
		node.rotation.y = atan2(dir.x, dir.z)
		add_child(node)
		node.add_child(runner[0] as Node3D)
		var foam := _crest_foam(length, wave_carry_wave_height)
		node.add_child(foam)
		_carry["node"] = node
		_carry["mat"] = runner[1]
		_carry["foam"] = foam
		_carry["rise"] = 0.0
		_place_runner(node, dir, side, along, lat)
	# white water boiling round them while they ride
	var churn := CPUParticles3D.new()
	churn.amount = 36
	churn.lifetime = 0.7
	churn.local_coords = false
	churn.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	churn.emission_sphere_radius = 0.8
	churn.direction = Vector3.UP
	churn.spread = 65.0
	churn.initial_velocity_min = 1.2
	churn.initial_velocity_max = 4.2
	churn.gravity = Vector3(0.0, -9.0, 0.0)
	churn.scale_amount_min = 0.5
	churn.scale_amount_max = 1.5
	churn.color = Color(0.93, 1.0, 1.0, 0.32)
	churn.color_ramp = _fade_ramp()
	churn.mesh = _puff_quad(false)
	churn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	churn.position = player.global_position
	add_child(churn)
	_carry["churn"] = churn
	_play_sfx("roar", -5.0, 1.1)

func _place_runner(node: Node3D, dir: Vector3, side: Vector3, along: float, lat: float) -> void:
	var p := _arena + dir * (along - 1.5) + side * lat
	node.position = Vector3(p.x, maxf(_ground(p.x, p.z), _water_y) - 0.06, p.z)

func _update_carry(delta: float) -> void:
	_carry_cool = maxf(_carry_cool - delta, 0.0)
	# a carrying wave that has let go runs on a little, falls into white water and melts away
	if not _tails.is_empty():
		var keep: Array = []
		for w: Dictionary in _tails:
			var wt := float(w["t"]) + delta
			w["t"] = wt
			w["along"] = float(w["along"]) + wave_carry_speed * maxf(1.0 - wt / 1.2, 0.0) * delta
			var wm := w["mat"] as ShaderMaterial
			wm.set_shader_parameter("collapse", smoothstep(0.0, 0.5, wt))
			wm.set_shader_parameter("dissolve", clampf((wt - 0.3) / 1.1, 0.0, 1.0))
			_place_runner(w["node"] as Node3D, w["dir"], w["side"], float(w["along"]), float(w["lat"]))
			if wt >= 1.5:
				(w["node"] as Node).queue_free()
			else:
				keep.append(w)
		_tails = keep
	if player == null:
		return
	if _carry.is_empty():
		# a breaker coming down on the beach picks them up (rolling through it dodges)
		if not wave_carry_enabled or _breakers == null or not _barrier_on or active or not _push.is_empty() or _carry_cool > 0.0 \
				or PlayerHealth.is_dead or bool(car.get("is_exiting")):
			return
		if not _breakers.crest_swept(player.global_position - _isle) or bool(player.get("is_rolling")):
			return
		var to_arena := _arena - player.global_position
		to_arena.y = 0.0
		if to_arena.length() < 1.0:
			return
		_splash(player.global_position, 1.8)
		car.call("_show_banner", "SWEPT AWAY BY THE WAVES")
		_begin_carry(to_arena.normalized(), {})
		return
	var dir: Vector3 = _carry["dir"]
	var side: Vector3 = _carry["side"]
	var surge: Dictionary = _carry["surge"]
	var t := float(_carry["t"]) + delta
	_carry["t"] = t
	var along := float(_carry["along"])
	var dropped := active or PlayerHealth.is_dead or bool(car.get("is_exiting"))
	if not surge.is_empty():
		if bool(surge["dying"]) or not is_instance_valid(surge["node"]):
			dropped = true
		else:
			along = maxf(along, float(surge["s"]) + 1.5)
	else:
		along += wave_carry_speed * delta
	# drift toward the middle of the wave's path, so the far side is still inside the arena
	var lat := move_toward(float(_carry["lat"]), float(_carry["lat_goal"]), 6.0 * delta)
	_carry["along"] = along
	_carry["lat"] = lat
	if _carry.has("node"):
		_carry["rise"] = move_toward(float(_carry["rise"]), 1.0, delta / 0.25)
		var cm := _carry["mat"] as ShaderMaterial
		cm.set_shader_parameter("rise", float(_carry["rise"]))
		cm.set_shader_parameter("curl", 0.78 + 0.12 * sin(t * 3.1))
		_place_runner(_carry["node"] as Node3D, dir, side, along, lat)
	var at := _arena + dir * along + side * lat
	var ride := maxf(_ground(at.x, at.z), _water_y) + wave_carry_ride_height + 0.12 * sin(t * 7.0)
	at.y = lerpf(float(_carry["y"]), ride, clampf(delta * 10.0, 0.0, 1.0))
	_carry["y"] = at.y
	# the water puts out any fire it crosses
	for f: Dictionary in _fires:
		var fat: Vector3 = f["at"]
		if float(f["life"]) > 1.5 and Vector2(fat.x - at.x, fat.z - at.z).length() < float(f["r"]) + 1.5:
			f["life"] = 1.5
			_burst(fat + Vector3(0.0, 0.8, 0.0), Color(0.85, 0.9, 0.95, 0.5), 12, 1.6, 2.5, 3.5, false)
	var churn := _carry["churn"] as CPUParticles3D
	churn.position = at + Vector3(0.0, 0.3, 0.0)
	if not dropped and along < float(_carry["end"]):
		player.global_position = at
		player.velocity = Vector3.ZERO
		return
	# set down (or dropped where they are when a cutscene, death or the exit cuts the ride short)
	churn.emitting = false
	get_tree().create_timer(1.0).timeout.connect(churn.queue_free)
	if _carry.has("node"):
		(_carry["foam"] as CPUParticles3D).emitting = false
		_tails.append({"node": _carry["node"], "mat": _carry["mat"], "t": 0.0, "dir": dir, "side": side, "along": along, "lat": lat})
	_carry.clear()
	_carry_cool = 1.2
	_push_cool = maxf(_push_cool, 0.3)
	if not dropped:
		player.global_position = at
		player.velocity = dir * wave_carry_release_speed + Vector3(0.0, 2.5, 0.0)
		_splash(at, 1.4)

func _make_keg() -> Node3D:
	if _keg_mesh == null:
		var k := Kit.new()
		Props.barrel(k, 0.85, 31, false, false)
		_keg_mesh = k.one_mesh()
	var holder := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _keg_mesh
	mi.position = Vector3(0.0, -0.4, 0.0)
	holder.add_child(mi)
	# powder band + fuse
	var band := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.3
	tm.outer_radius = 0.345
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.75, 0.08, 0.1)
	bm.emission_enabled = true
	bm.emission = Color(1.0, 0.15, 0.1)
	bm.emission_energy_multiplier = 0.6
	tm.material = bm
	band.mesh = tm
	holder.add_child(band)
	holder.set_meta("band", bm)
	return holder

func _arm_keg(keg: Node3D) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.45, 0.15)
	light.light_energy = 1.0
	light.omni_range = 5.0
	light.position = Vector3(0.0, 0.6, 0.0)
	keg.add_child(light)
	var fuse := CPUParticles3D.new()
	fuse.amount = 16
	fuse.lifetime = 0.4
	fuse.direction = Vector3.UP
	fuse.spread = 50.0
	fuse.initial_velocity_min = 1.0
	fuse.initial_velocity_max = 2.6
	fuse.gravity = Vector3(0.0, -5.0, 0.0)
	var sm := SphereMesh.new()
	sm.radius = 0.025
	sm.height = 0.05
	sm.radial_segments = 4
	sm.rings = 2
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.albedo_color = Color(2.8, 1.8, 0.6)
	sm.material = em
	fuse.mesh = sm
	fuse.position = Vector3(0.0, 0.0, -0.45)
	keg.add_child(fuse)
	_play_sfx("hiss", -9.0)
	_kegs.append({"node": keg, "light": light, "t": 0.0})

func _update_kegs(delta: float) -> void:
	if _kegs.is_empty():
		return
	var keep: Array = []
	for k: Dictionary in _kegs:
		var keg := k["node"] as Node3D
		if not is_instance_valid(keg):
			continue
		k["t"] = float(k["t"]) + delta
		var u := clampf(float(k["t"]) / maxf(keg_fuse_time, 0.2), 0.0, 1.0)
		var blink := 0.5 + 0.5 * sin(float(k["t"]) * lerpf(8.0, 34.0, u))
		(k["light"] as OmniLight3D).light_energy = lerpf(0.8, 4.0, u) * (0.4 + 0.6 * blink)
		var bm := keg.get_meta("band") as StandardMaterial3D
		if bm != null:
			bm.emission_energy_multiplier = lerpf(0.6, 6.0, u) * blink
		keg.scale = Vector3.ONE * (1.0 + 0.06 * u * blink)
		if u < 1.0:
			keep.append(k)
			continue
		var at := keg.global_position
		keg.queue_free()
		_explosion(at - Vector3(0.0, 0.3, 0.0), 1.15)
		_add_fire(at, fire_patch_radius, fire_patch_lifetime)
		if player != null and not PlayerHealth.is_dead and not active:
			var p := player.global_position
			if Vector2(p.x - at.x, p.z - at.z).length() < keg_blast_radius and absf(p.y - at.y) < 3.0:
				var dmg := PlayerHealth.max_health * keg_damage_fraction
				if PlayerHealth.damage(dmg):
					car.call("_show_banner", "POWDER KEG // -%d HP" % int(round(dmg)))
					var away := p - at
					away.y = 0.0
					if away.length_squared() > 0.001:
						player.velocity += away.normalized() * 9.0 + Vector3(0.0, 3.0, 0.0)
	_kegs = keep

# ---------------------------------------------------------------- sound (code-made)

func _wav(dur: float, fn: Callable) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(float(fn.call(i, float(i) / float(n), rate)), -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

func _make_sounds() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_sfx = AudioStreamPlayer.new()
	_sfx.max_polyphony = 8
	add_child(_sfx)
	var st := {"a": 0.0, "b": 0.0}
	_snd["boom"] = _wav(1.1, func(i: int, u: float, rate: int) -> float:
		var nz := randf() - 0.5
		st["a"] = lerpf(float(st["a"]), nz, 0.12)
		return (float(st["a"]) * 3.4 * pow(1.0 - u, 2.2) + sin(TAU * lerpf(95.0, 34.0, u) * i / rate) * 0.7 * pow(1.0 - u, 2.6) + nz * 0.7 * pow(1.0 - u, 9.0)) * minf(u * 300.0, 1.0))
	_snd["roar"] = _wav(2.2, func(_i: int, u: float, _rate: int) -> float:
		var nz := randf() - 0.5
		st["b"] = lerpf(float(st["b"]), nz, 0.07 + 0.2 * u)
		return (float(st["b"]) * 4.6 + nz * 0.25 * u) * sin(PI * u) * (0.8 + 0.2 * sin(u * 40.0)))
	_snd["hiss"] = _wav(2.3, func(_i: int, u: float, _rate: int) -> float:
		var nz := randf() - 0.5
		return nz * (0.35 + 0.35 * u) * minf(u * 30.0, 1.0) * (0.7 + 0.3 * sin(u * 300.0)))

func _play_sfx(key: String, db: float, pitch: float = 1.0) -> void:
	if _sfx == null or not _snd.has(key):
		return
	_sfx.stream = _snd[key]
	_sfx.volume_db = db
	_sfx.pitch_scale = pitch
	_sfx.play()
