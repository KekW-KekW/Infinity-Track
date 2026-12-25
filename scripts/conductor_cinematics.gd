extends Node3D
## Cindermaw "runaway engine" fight (Dec 20, conductor_car_1). One child node of the car ("ConductorCinematics"), made right
## after the boss is spawned:
##   * ENTRANCE cutscene: the shed is dark and quiet, the camera rides low beside the centre track. A headlamp snaps on at the
##     far end, the whistle screams, the far doors are thrown open and Cindermaw bursts in on the rails in a wall of steam,
##     brakes shrieking and wheels spraying sparks. Name card as it heaves up onto its legs and roars. Letterbox, HUD hidden,
##     skip with Space / Enter / Escape.
##   * PHASE 2 at its enrage threshold (half health): the boiler ruptures in a short cutscene, the ridge skylight glass blows
##     out, embers rain for the rest of the fight and the turntable in the middle of the floor starts turning (and reversing),
##     carrying Space Nomad round with it.
##   * USE: steam valves on standpipes along the walls. Slash the handwheel and a steam jet blasts across the shed: it scalds
##     and briefly stuns Cindermaw if it is level with that valve (circling yellow stars) and puts out burning coal it
##     crosses. A hanging coal hopper over the centre track can be dropped ONCE by slashing its release lever (lamp turns
##     green while the engine is under it): a direct hit buries and stuns it.
##   * HURTS: live side rails glow and crackle, then a runaway burning wagon thunders through on that track; spilled coal
##     beds burn whoever stands in them until a steam jet puts them out (falling embers relight them in phase 2).
## Cindermaw's own moves, damage, health and rewards are untouched. Every tunable below is mirrored by an export of the same
## name on conductor_car_1.gd (groups "Cinematics", "Rupture Phase", "Steam Valves", "Coal Hopper", "Live Rails",
## "Coal Beds"), pushed in before setup(). No floor markers anywhere: the cues are the rails, lamps, steam and sound.

const PlayerHealth := preload("res://scripts/player_health.gd")
const CheatState := preload("res://scripts/cheats.gd")
const Kit := preload("res://scripts/conductor_kit.gd")
const Mats := preload("res://scripts/conductor_materials.gd")
const Prop := preload("res://scripts/conductor_valve.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"
const TUNABLES: PackedStringArray = ["boss_intro_cinematic_enabled", "intro_dark_time", "intro_headlamp_time", "intro_run_time",
		"intro_run_start_distance", "intro_name_hold", "boss_intro_title", "boss_intro_subtitle", "cutscene_letterbox_height",
		"intro_darkness", "headlamp_energy",
		"rupture_phase_enabled", "rupture_cutscene_duration", "rupture_banner", "ember_rain_amount", "roof_glass_enabled",
		"turntable_enabled", "turntable_center_z", "turntable_radius", "turntable_deck_height", "turntable_speed_degrees",
		"turntable_reverse_interval", "turntable_carries_player",
		"steam_valves_enabled", "valve_jet_length", "valve_jet_half_width", "valve_boss_hit_half_width", "valve_blast_time",
		"valve_damage_fraction", "valve_stun_duration", "valve_recharge_time",
		"coal_hopper_enabled", "hopper_position_z", "hopper_hit_radius", "hopper_damage_fraction", "hopper_stun_duration",
		"live_rails_enabled", "train_interval", "train_interval_phase2", "live_rail_warn_time", "train_speed",
		"train_damage_fraction", "train_knockback", "train_lane_half_width",
		"coal_beds_enabled", "coal_bed_radius", "coal_beds_lit_at_start", "coal_burn_damage_fraction", "coal_burn_tick",
		"coal_bed_relight_time"]
## Steam valve standpipes: [x, z]. The jet blows across the shed toward the far wall.
const VALVE_SPOTS := [[-9.7, -19.5], [9.7, -16.5], [-9.7, -11.0], [9.7, 5.5]]
## Spilled coal beds: [x, z]. Each lies in the path of one valve's jet.
const BED_SPOTS := [[-4.2, -19.3], [4.0, -16.3], [-3.6, -11.2], [4.6, 5.8]]
const SKIRT := 0.9
const WAGON_LEN := 5.8
const RAKE := 2

var boss_intro_cinematic_enabled: bool = true
var intro_dark_time: float = 1.7
var intro_headlamp_time: float = 1.5
var intro_run_time: float = 1.7
var intro_run_start_distance: float = 26.0
var intro_name_hold: float = 3.8
## A cutscene is ended by force this many seconds after its script should have finished (never stuck).
var cutscene_failsafe_seconds: float = 3.0
var boss_intro_title: String = "CINDERMAW"
var boss_intro_subtitle: String = "ENGINE 13 // THE RUNAWAY"
var cutscene_letterbox_height: float = 86.0
var intro_darkness: float = 0.1
var headlamp_energy: float = 5.0
var rupture_phase_enabled: bool = true
var rupture_cutscene_duration: float = 5.6
var rupture_banner: String = "BOILER RUPTURE // THE TURNTABLE TURNS"
var ember_rain_amount: int = 140
var roof_glass_enabled: bool = true
var turntable_enabled: bool = true
var turntable_center_z: float = -3.0
var turntable_radius: float = 6.2
var turntable_deck_height: float = 0.28
var turntable_speed_degrees: float = 16.0
var turntable_reverse_interval: float = 9.0
var turntable_carries_player: bool = true
var steam_valves_enabled: bool = true
var valve_jet_length: float = 17.0
var valve_jet_half_width: float = 2.2
var valve_boss_hit_half_width: float = 4.5
var valve_blast_time: float = 1.4
var valve_damage_fraction: float = 0.04
var valve_stun_duration: float = 1.8
var valve_recharge_time: float = 12.0
var coal_hopper_enabled: bool = true
var hopper_position_z: float = 7.5
var hopper_hit_radius: float = 4.6
var hopper_damage_fraction: float = 0.12
var hopper_stun_duration: float = 3.2
var live_rails_enabled: bool = true
var train_interval: float = 11.0
var train_interval_phase2: float = 7.5
var live_rail_warn_time: float = 2.0
var train_speed: float = 38.0
var train_damage_fraction: float = 0.3
var train_knockback: float = 14.0
var train_lane_half_width: float = 1.5
var coal_beds_enabled: bool = true
var coal_bed_radius: float = 1.9
var coal_beds_lit_at_start: int = 2
var coal_burn_damage_fraction: float = 0.04
var coal_burn_tick: float = 0.6
var coal_bed_relight_time: float = 16.0

## True while a cutscene owns the camera.
var active: bool = false
var phase2: bool = false
var intro_done: bool = false

var car: Node3D
var player: CharacterBody3D
var boss: Node3D
var font: Font
var SM: Dictionary = {}
var hw: float = 11.0
var z0: float = -30.0
var z1: float = 18.0
var eave: float = 9.0
var ridge: float = 12.6

var _kind: String = ""
var _t: float = 0.0
var _time: float = 0.0
var _flags: Dictionary = {}
var _cam: Camera3D
var _from: Transform3D
var _from_fov: float = 60.0
var _shake: float = 0.0
var _kick_amt: float = 0.0
var _kick_live: bool = false
var _layer: CanvasLayer
var _bar_top: ColorRect
var _bar_bottom: ColorRect
var _card: Control
var _card_tween: Tween
var _boss_home: Vector3 = Vector3(0.0, 0.0, -15.0)
var _boss_scale: float = 1.0
var _boss_max_hp: float = 40.0
var _music_started: bool = true
# lighting
var _dark: float = 0.0
var _dark_goal: float = 0.0
var _mood: float = 0.0
var _mood_goal: float = 0.0
var _mood_applied: float = -1.0
var _sky: DirectionalLight3D
var _sky_base: float = 1.0
var _env: Environment
var _amb_base: float = 0.3
var _amb_col: Color = Color(0.42, 0.46, 0.55)
var _fog_col: Color = Color(0.3, 0.3, 0.33)
var _bg_base: float = 1.0
var _fog_e_base: float = 1.0
var _shaft_mats: Array = []
var _shaft_base: Array = []
var _lamp_lights: Array = []
# headlamp + doors
var _lamp_goal: float = 0.0
var _lamp_power: float = 0.0
var _lamp_spot: SpotLight3D
var _lens_mat: StandardMaterial3D
var _lamp_glare: MeshInstance3D
var _door_glare: MeshInstance3D
var _door_light: OmniLight3D
var _door_glare_goal: float = 0.0
var _door_glare_v: float = 0.0
var _door: float = 0.0
var _door_goal: float = 0.0
var _door_speed: float = 1.0
var _door_base: Array = []
var _steam_wall: CPUParticles3D
# roof + embers
var _glass: Node3D
var _glass_broken: Node3D
var _glass_gone: bool = false
var _shards: CPUParticles3D
var _ember_rain: CPUParticles3D
# turntable
var _deck: Node3D
var _tt_on: bool = false
var _tt_speed: float = 0.0
var _tt_dir: float = 1.0
var _tt_clock: float = 0.0
var _tt_lamp: StandardMaterial3D
var _tt_sparks: Array = []
# valves, hopper, beds, trains
var _valves: Array = []
var _hopper: Node3D
var _hopper_rig: Node3D
var _hopper_wreck: Node3D
var _hopper_prop: Node3D
var _hopper_lamp: StandardMaterial3D
var _hopper_state: int = 0
var _hopper_vy: float = 0.0
var _hopper_caught: bool = false
var _hopper_y: float = 7.3
var _beds: Array = []
var _burn_clock: float = 0.0
var _coal_mat: StandardMaterial3D
var _wagon: Node3D
var _rail_mats: Array = []
var _rail_lights: Array = []
var _rail_arcs: Array = []
var _rail_v: Array = [0.0, 0.0]
var _train_state: int = 0
var _train_t: float = 0.0
var _train_side: int = 0
var _train_z: float = 0.0
var _train_clock: float = 6.0
var _train_hit: bool = false
var _train_pierced: int = 0
var _snd: Dictionary = {}
var _ramps: Dictionary = {}

# ---------------------------------------------------------------- setup

## `dims`: the shed's size from the car {hw, z0, z1, eave, ridge, boss_start}.
func setup(car_node: Node3D, dims: Dictionary) -> void:
	car = car_node
	player = car.get("player") as CharacterBody3D
	boss = car.get("boss") as Node3D
	hw = float(dims.get("hw", hw))
	z0 = float(dims.get("z0", z0))
	z1 = float(dims.get("z1", z1))
	eave = float(dims.get("eave", eave))
	ridge = float(dims.get("ridge", ridge))
	_boss_home = dims.get("boss_start", _boss_home)
	var shed: RefCounted = car.get("shed")
	if shed != null:
		SM = shed.get("M")
	if SM.is_empty():
		SM = {"frame": Mats.steel(Color(0.15, 0.15, 0.155), 0.6, 0.0, 0.7, 0.5), "plate": Mats.steel(Color(0.2, 0.225, 0.24), 0.6, 1.5, 0.65, 0.5),
			"door": Mats.steel(Color(0.3, 0.12, 0.09), 0.5, 1.1, 0.6, 0.5), "hazard": Mats.hazard(0.5, 0.55), "rail": Mats.plain(Color(0.55, 0.53, 0.5), 0.28, 0.95),
			"rail_rust": Mats.steel(Color(0.3, 0.2, 0.14), 0.85, 0.0, 0.6, 0.6), "glass": Mats.glass(), "pipe": Mats.steel(Color(0.2, 0.27, 0.24), 0.55, 0.0, 0.7, 0.45),
			"red": Mats.steel(Color(0.5, 0.07, 0.05), 0.4, 0.0, 0.5, 0.5), "dark": Mats.plain(Color(0.03, 0.03, 0.035), 0.7, 0.4)}
	if ResourceLoader.exists(FONT_PATH):
		font = load(FONT_PATH) as Font
	if boss != null:
		_boss_scale = float(boss.get("model_scale"))
		_boss_max_hp = float(boss.get("max_hp"))
	_coal_mat = Mats.plain(Color(0.028, 0.028, 0.032), 0.78, 0.15)
	_build_ramps()
	_build_overlay()
	_find_lights()
	_build_door_fx()
	if boss != null:
		_build_headlamp()
	if roof_glass_enabled and bool(car.get("window_glass_visible")):
		_build_roof_glass()
	_build_ember_rain()
	if turntable_enabled:
		_build_turntable()
	if steam_valves_enabled:
		_build_valves()
	if coal_hopper_enabled:
		_build_hopper()
	if coal_beds_enabled:
		for i in BED_SPOTS.size():
			var s: Array = BED_SPOTS[i]
			_beds.append(_make_bed(Vector3(float(s[0]), 0.0, float(s[1])), coal_bed_radius, i < coal_beds_lit_at_start))
	if live_rails_enabled:
		_build_rails()
		_build_wagon()
	_train_clock = maxf(train_interval, 2.0) * 0.6
	_ignore_props.call_deferred()
	get_tree().create_timer(1.0).timeout.connect(_ignore_props)
	if boss != null:
		boss.set("rage_cinematic", rupture_phase_enabled)
		boss.connect("rage_started", _on_rage_started)
		boss.connect("defeated", _on_boss_defeated)

## Valves and the hopper lever are props, not enemies: click-move auto-attack and auto-firing totems leave them alone.
func _ignore_props() -> void:
	if not is_inside_tree():
		return
	var file := "conductor_valve.gd"
	var nodes: Array = [player]
	nodes.append_array(car.get_children())
	for n in nodes:
		if n == null or not is_instance_valid(n):
			continue
		for key in ["auto_attack_ignore_scripts", "relic_ignore_scripts"]:
			var v: Variant = n.get(key)
			if v is PackedStringArray and not (v as PackedStringArray).has(file):
				var list: PackedStringArray = v
				list.append(file)
				n.set(key, list)
	# The hidden chest may have landed on the turntable: lift it onto the deck.
	if _deck != null:
		for n in car.get_children():
			var scr := n.get_script() as Script
			if n is Node3D and scr != null and scr.resource_path.get_file() == "hidden_chest.gd":
				var p := (n as Node3D).global_position
				(n as Node3D).global_position.y = maxf(p.y, _deck_y(p))

func _boss_ok() -> bool:
	return boss != null and is_instance_valid(boss) and bool(boss.get("alive"))

func _can_play() -> bool:
	return car != null and player != null and not PlayerHealth.is_dead and not bool(car.get("is_exiting")) and _boss_ok()

## The fight is live: hazards may start.
func _fight_on() -> bool:
	return not active and _can_play() and (intro_done or int(boss.get("state")) != 0)

func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

# ---------------------------------------------------------------- small helpers (particles, lights, sound)

func _ramp(cols: Array) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, cols[0])
	g.set_color(1, cols[cols.size() - 1])
	for i in range(1, cols.size() - 1):
		g.add_point(float(i) / float(cols.size() - 1), cols[i])
	return g

func _curve(a: float, b: float, c: float) -> Curve:
	var cv := Curve.new()
	cv.add_point(Vector2(0.0, a))
	cv.add_point(Vector2(0.5, b))
	cv.add_point(Vector2(1.0, c))
	return cv

func _build_ramps() -> void:
	_ramps["fire"] = _ramp([Color(1.0, 0.9, 0.55, 0.9), Color(1.0, 0.45, 0.08, 0.8), Color(0.7, 0.1, 0.02, 0.0)])
	_ramps["spark"] = _ramp([Color(1.0, 0.97, 0.75, 1.0), Color(1.0, 0.55, 0.12, 1.0), Color(0.9, 0.2, 0.02, 0.0)])
	_ramps["steam"] = _ramp([Color(0.92, 0.93, 0.96, 0.0), Color(0.88, 0.89, 0.93, 0.42), Color(0.82, 0.83, 0.88, 0.0)])
	_ramps["smoke"] = _ramp([Color(0.2, 0.12, 0.08, 0.0), Color(0.07, 0.065, 0.06, 0.6), Color(0.05, 0.05, 0.05, 0.0)])
	_ramps["ember"] = _ramp([Color(1.0, 0.85, 0.4, 0.0), Color(1.0, 0.5, 0.1, 1.0), Color(0.85, 0.15, 0.02, 0.0)])
	_ramps["coal"] = _ramp([Color(0.05, 0.05, 0.055, 1.0), Color(0.04, 0.04, 0.045, 1.0), Color(0.03, 0.03, 0.03, 0.0)])
	_ramps["glass"] = _ramp([Color(0.85, 0.95, 1.0, 1.0), Color(0.6, 0.75, 0.85, 0.9), Color(0.5, 0.6, 0.7, 0.0)])
	_ramps["arc"] = _ramp([Color(0.9, 0.97, 1.0, 1.0), Color(1.0, 0.75, 0.3, 1.0), Color(1.0, 0.3, 0.05, 0.0)])

func _emitter(parent: Node3D, pos: Vector3, amount: int, life: float, dir: Vector3, spread: float, v0: float, v1: float, size: float,
		ramp: String, additive: bool, grav: Vector3 = Vector3.ZERO, grow: Curve = null, streak: bool = false) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(amount, 1)
	p.lifetime = life
	p.local_coords = false
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = v0
	p.initial_velocity_max = v1
	p.gravity = grav
	p.color_ramp = _ramps[ramp]
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	if grow != null:
		p.scale_amount_curve = grow
	var qm := QuadMesh.new()
	qm.size = Vector2(size * 0.18, size) if streak else Vector2(size, size)
	qm.material = Mats.sprite(additive, streak)
	p.mesh = qm
	if streak:
		p.particle_flag_align_y = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = pos
	parent.add_child(p)
	return p

## One-shot burst at a world position. kind: "spark", "steam", "smoke", "coal", "glass".
func _burst(pos: Vector3, kind: String, amount: int, speed: float, size: float = 0.0) -> void:
	var p: CPUParticles3D
	match kind:
		"spark":
			p = _emitter(self, Vector3.ZERO, amount, 0.8, Vector3.UP, 80.0, speed * 0.3, speed, 0.34 if size <= 0.0 else size, "spark", true, Vector3(0.0, -13.0, 0.0), null, true)
		"coal":
			p = _emitter(self, Vector3.ZERO, amount, 1.3, Vector3.UP, 70.0, speed * 0.3, speed, 0.3 if size <= 0.0 else size, "coal", false, Vector3(0.0, -16.0, 0.0))
		"glass":
			p = _emitter(self, Vector3.ZERO, amount, 1.6, Vector3.DOWN, 60.0, speed * 0.2, speed, 0.5 if size <= 0.0 else size, "glass", true, Vector3(0.0, -12.0, 0.0), null, true)
		"smoke":
			p = _emitter(self, Vector3.ZERO, amount, 2.2, Vector3.UP, 80.0, speed * 0.2, speed, 2.4 if size <= 0.0 else size, "smoke", false, Vector3(0.0, 0.8, 0.0), _curve(0.4, 1.0, 1.7))
		_:
			p = _emitter(self, Vector3.ZERO, amount, 1.7, Vector3.UP, 80.0, speed * 0.2, speed, 2.2 if size <= 0.0 else size, "steam", false, Vector3(0.0, 0.9, 0.0), _curve(0.35, 1.0, 1.9))
	p.one_shot = true
	p.explosiveness = 0.92
	p.emitting = false
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(3.2).timeout.connect(p.queue_free)

func _flash(pos: Vector3, energy: float, rng: float, col: Color = Color(1.0, 0.6, 0.25), time: float = 0.4) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, time)
	tw.tween_callback(l.queue_free)

func _tone(f0: float, f1: float, dur: float, noise: float, harm: float = 0.15) -> AudioStreamWAV:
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

const SOUNDS := {"clunk": [95.0, 48.0, 0.3, 0.5, 0.3], "boom": [85.0, 28.0, 1.0, 0.9, 0.3], "screech": [2500.0, 1500.0, 1.5, 0.35, 0.4],
		"hiss": [1100.0, 220.0, 1.3, 1.0, 0.0], "rumble": [42.0, 64.0, 2.0, 0.65, 0.3], "glass": [3200.0, 1300.0, 0.9, 1.0, 0.0],
		"clang": [330.0, 170.0, 0.55, 0.35, 0.5], "grind": [150.0, 85.0, 1.7, 0.8, 0.3], "whistle": [640.0, 940.0, 1.7, 0.12, 0.35],
		"click": [1400.0, 600.0, 0.09, 0.5, 0.2]}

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

func _banner(text: String) -> void:
	if car != null and car.has_method("_show_banner"):
		car.call("_show_banner", text)

## Small shake of the player's own camera (impacts outside cutscenes).
func _kick(amount: float) -> void:
	_kick_amt = maxf(_kick_amt, amount)

func _update_kick(delta: float) -> void:
	var pcam := player.get("player_camera") as Camera3D if player != null and is_instance_valid(player) else null
	if pcam == null:
		return
	if _kick_amt > 0.002 and not active:
		pcam.h_offset = randf_range(-1.0, 1.0) * _kick_amt
		pcam.v_offset = randf_range(-1.0, 1.0) * _kick_amt
		_kick_live = true
		_kick_amt = move_toward(_kick_amt, 0.0, delta * 0.7)
	elif _kick_live:
		_kick_live = false
		_kick_amt = 0.0
		pcam.h_offset = 0.0
		pcam.v_offset = 0.0

## Flat damage to Space Nomad from an arena hazard (share of max health), with the car's own hit banner.
func _hurt_player(fraction: float, shove: Vector3) -> bool:
	if player == null or PlayerHealth.is_dead or bool(car.get("is_exiting")):
		return false
	var dmg := PlayerHealth.max_health * fraction
	if not PlayerHealth.damage(dmg):
		return false
	_banner("HIT // -%d HP" % int(round(dmg)))
	player.velocity += shove
	if not PlayerHealth.is_dead and shove.length_squared() > 1.0 and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)
	return true

# ---------------------------------------------------------------- overlay

func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "ConductorCinematicLayer"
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
	var title := _label(CheatState.display_name(boss_intro_title), 58, Color(1.0, 0.84, 0.58), Color(0.22, 0.04, 0.0), 10)
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_bottom = 74.0
	_card.add_child(title)
	for e: float in [-1.0, 1.0]:
		var rule := ColorRect.new()
		rule.color = Color(1.0, 0.42, 0.08, 0.9)
		rule.set_anchors_preset(Control.PRESET_CENTER_TOP)
		rule.offset_left = -250.0 if e < 0.0 else 16.0
		rule.offset_right = -16.0 if e < 0.0 else 250.0
		rule.offset_top = 82.0
		rule.offset_bottom = 84.0
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card.add_child(rule)
	var gem := ColorRect.new()
	gem.color = Color(1.0, 0.8, 0.4)
	gem.set_anchors_preset(Control.PRESET_CENTER_TOP)
	gem.offset_left = -5.0
	gem.offset_right = 5.0
	gem.offset_top = 78.0
	gem.offset_bottom = 88.0
	gem.rotation = PI * 0.25
	gem.pivot_offset = Vector2(5.0, 5.0)
	gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(gem)
	var sub := _label(boss_intro_subtitle, 22, Color(1.0, 0.6, 0.3), Color(0.12, 0.02, 0.0), 6)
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

# ---------------------------------------------------------------- lighting mood

func _find_lights() -> void:
	_sky = car.get_node_or_null("Skylight") as DirectionalLight3D
	if _sky != null:
		_sky_base = _sky.light_energy
	for c in car.get_children():
		if c is WorldEnvironment:
			_env = (c as WorldEnvironment).environment
	if _env != null:
		_amb_base = _env.ambient_light_energy
		_amb_col = _env.ambient_light_color
		_fog_col = _env.fog_light_color
		_bg_base = _env.background_energy_multiplier
		_fog_e_base = _env.fog_light_energy
	for key in ["_pendants", "_floor_lights"]:
		var arr: Variant = car.get(key)
		if arr is Array:
			_lamp_lights.append_array(arr)
	var world := car.get_node_or_null("ConductorCarWorld")
	if world != null:
		for c in world.get_children():
			var mi := c as MeshInstance3D
			if mi != null and mi.mesh is QuadMesh and mi.material_override is ShaderMaterial:
				var m := mi.material_override as ShaderMaterial
				if m.get_shader_parameter("power") != null and not _shaft_mats.has(m):
					_shaft_mats.append(m)
					_shaft_base.append(float(m.get_shader_parameter("power")))

func _update_mood(delta: float) -> void:
	_dark = move_toward(_dark, _dark_goal, delta * (0.8 if _dark_goal < _dark else 5.0))
	_mood = move_toward(_mood, _mood_goal, delta * 0.6)
	var key := _dark * 10.0 + _mood
	if is_equal_approx(key, _mood_applied):
		return
	_mood_applied = key
	var dim := lerpf(1.0, clampf(intro_darkness, 0.0, 1.0), _dark)
	if _sky != null:
		_sky.light_energy = _sky_base * dim * lerpf(1.0, 0.75, _mood)
		_sky.light_color = Color(0.78, 0.86, 1.0).lerp(Color(1.0, 0.72, 0.55), _mood)
	if _env != null:
		_env.ambient_light_energy = _amb_base * lerpf(1.0, maxf(intro_darkness, 0.25), _dark) * lerpf(1.0, 1.15, _mood)
		_env.ambient_light_color = _amb_col.lerp(Color(0.66, 0.4, 0.3), _mood)
		_env.fog_light_color = _fog_col.lerp(Color(0.44, 0.24, 0.16), _mood)
		_env.background_energy_multiplier = _bg_base * lerpf(1.0, maxf(intro_darkness, 0.02) * 1.5, _dark)
		_env.fog_light_energy = _fog_e_base * lerpf(1.0, maxf(intro_darkness, 0.02) * 2.0, _dark)
	for l in _lamp_lights:
		if is_instance_valid(l):
			(l as Light3D).visible = _dark < 0.55 and not bool((l as Light3D).get_meta("under_deck", false))
	for i in _shaft_mats.size():
		(_shaft_mats[i] as ShaderMaterial).set_shader_parameter("power", float(_shaft_base[i]) * dim)
		(_shaft_mats[i] as ShaderMaterial).set_shader_parameter("color", Vector3(0.72, 0.8, 0.95).lerp(Vector3(1.0, 0.62, 0.4), _mood))

# ---------------------------------------------------------------- headlamp, far doors, steam wall

func _glare_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.no_depth_test = false
	m.albedo_color = col
	m.albedo_texture = Mats._soft_dot()
	return m

func _glare(parent: Node3D, pos: Vector3, size: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	mi.mesh = qm
	mi.material_override = _glare_mat(col)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.visible = false
	parent.add_child(mi)
	return mi

## A brass-rimmed headlamp bolted to the top of the smokebox, lit from the entrance on.
func _build_headlamp() -> void:
	var body := boss.get("_body") as Node3D
	if body == null:
		return
	var lamp := Node3D.new()
	lamp.name = "Headlamp"
	lamp.position = Vector3(0.0, 4.46, 4.25)
	body.add_child(lamp)
	var brass := Mats.steel(Color(0.62, 0.45, 0.16), 0.25, 0.0, 0.9, 0.35)
	_lens_mat = Mats.lamp(Color(1.0, 0.93, 0.74), 0.0)
	var k = Kit.new()
	k.no_shadow(_lens_mat)
	k.bevel_box(SM["frame"], Vector3(0.0, 0.06, 0.0), Vector3(0.62, 0.12, 0.7), 0.03)
	for s in [-1.0, 1.0]:
		k.beam(SM["frame"], Vector3(s * 0.2, 0.1, -0.2), Vector3(s * 0.24, 0.42, -0.05), 0.06, 0.05, 0.01)
		k.bolt(brass, Vector3(s * 0.24, 0.12, 0.26), 0.03)
		k.bolt(brass, Vector3(s * 0.24, 0.12, -0.26), 0.03)
	k.tube(SM["frame"], Vector3(0.0, 0.46, -0.3), Vector3(0.0, 0.46, 0.22), 0.3, 0.33, 18)
	k.tube(SM["frame"], Vector3(0.0, 0.46, -0.42), Vector3(0.0, 0.46, -0.3), 0.14, 0.3, 14)
	k.ring(brass, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.46, 0.23)), 0.335, 0.035, 22, 6)
	k.ring(brass, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.46, 0.02)), 0.335, 0.02, 22, 5)
	k.disc(_lens_mat, Vector3(0.0, 0.46, 0.235), Vector3(0.0, 0.0, 1.0), 0.3, 18)
	# Visor hood and a little vent chimney.
	k.ring(SM["frame"], Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.47, 0.3)), 0.36, 0.03, 16, 4, PI * 0.08, PI * 0.92)
	k.tube(brass, Vector3(0.0, 0.76, -0.08), Vector3(0.0, 0.93, -0.08), 0.07, 0.05, 8)
	k.tube(SM["frame"], Vector3(0.0, 0.93, -0.08), Vector3(0.0, 0.96, -0.08), 0.1, 0.1, 8)
	k.commit(lamp, "HeadlampGeo")
	_lamp_spot = SpotLight3D.new()
	_lamp_spot.light_color = Color(1.0, 0.9, 0.7)
	_lamp_spot.light_energy = 0.0
	_lamp_spot.spot_range = 34.0
	_lamp_spot.spot_angle = 24.0
	_lamp_spot.spot_attenuation = 0.9
	_lamp_spot.light_volumetric_fog_energy = 3.0
	_lamp_spot.position = Vector3(0.0, 0.46, 0.3)
	_lamp_spot.rotation = Vector3(deg_to_rad(-9.0), PI, 0.0)
	lamp.add_child(_lamp_spot)
	_lamp_glare = _glare(lamp, Vector3(0.0, 0.46, 0.34), 2.6, Color(1.0, 0.9, 0.68, 0.0))

func _update_headlamp(delta: float) -> void:
	if _lamp_spot == null or not is_instance_valid(_lamp_spot):
		return
	var goal := _lamp_goal if _boss_ok() else 0.0
	_lamp_power = move_toward(_lamp_power, goal, delta * (6.0 if goal > _lamp_power else 0.8))
	var flick := 0.93 + 0.07 * sin(_time * 31.0) * sin(_time * 5.3)
	_lamp_spot.light_energy = headlamp_energy * _lamp_power * flick
	_lens_mat.emission_energy_multiplier = 6.0 * _lamp_power * flick
	_lamp_glare.visible = _lamp_power > 0.02
	(_lamp_glare.material_override as StandardMaterial3D).albedo_color.a = 0.55 * _lamp_power * flick

func _build_door_fx() -> void:
	var doors: Variant = car.get("exit_doors")
	if doors is Array:
		for d in (doors as Array):
			_door_base.append((d as Node3D).position.x)
	_door_glare = _glare(self, Vector3(0.0, 3.0, z0 + 0.45), 5.0, Color(1.0, 0.9, 0.68, 0.0))
	_door_light = OmniLight3D.new()
	_door_light.light_color = Color(1.0, 0.88, 0.66)
	_door_light.light_energy = 0.0
	_door_light.omni_range = 20.0
	_door_light.light_volumetric_fog_energy = 4.0
	_door_light.position = Vector3(0.0, 3.0, z0 + 0.8)
	add_child(_door_light)
	_steam_wall = _emitter(self, Vector3(0.0, 2.8, z0 + 1.2), 110, 2.6, Vector3(0.0, 0.12, 1.0), 26.0, 5.0, 15.0, 4.6, "steam", false, Vector3(0.0, 0.5, 0.0), _curve(0.4, 1.0, 1.9))
	_steam_wall.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_steam_wall.emission_box_extents = Vector3(5.0, 2.8, 1.0)
	_steam_wall.emitting = false

func _update_doors(delta: float) -> void:
	_door_glare_v = move_toward(_door_glare_v, _door_glare_goal, delta * (14.0 if _door_glare_goal > _door_glare_v else 3.0))
	if _door_glare != null:
		var flick := 0.9 + 0.1 * sin(_time * 37.0)
		_door_glare.visible = _door_glare_v > 0.02
		(_door_glare.material_override as StandardMaterial3D).albedo_color.a = 0.85 * _door_glare_v * flick
		_door_light.light_energy = 5.0 * _door_glare_v * flick
	if is_equal_approx(_door, _door_goal):
		return
	var was := _door
	_door = move_toward(_door, _door_goal, delta * _door_speed)
	if _door_goal <= 0.0 and _door <= 0.0 and was > 0.0:
		_play("clang", 2.0)
		_burst(Vector3(0.0, 0.3, z0 + 0.4), "spark", 24, 5.0)
	_apply_doors()

func _apply_doors() -> void:
	if not bool(car.get("exit_locked")):
		return # the boss is down and the car has opened them for good
	var doors: Variant = car.get("exit_doors")
	if not (doors is Array):
		return
	var arr: Array = doors
	for i in mini(arr.size(), _door_base.size()):
		var d := arr[i] as Node3D
		if d == null or not is_instance_valid(d):
			continue
		var base := float(_door_base[i])
		d.position.x = base + signf(base) * 2.1 * _door

# ---------------------------------------------------------------- cutscene plumbing

## Called by the car right after it spawned the boss.
func start_intro() -> void:
	if not boss_intro_cinematic_enabled or active or not _can_play():
		return
	boss.position = Vector3(_boss_home.x, _boss_home.y, _boss_home.z - maxf(intro_run_start_distance, 4.0))
	boss.visible = false
	boss.call("cinematic_begin", true)
	_dark = 1.0
	_dark_goal = 1.0
	_music_started = false
	if car.get_tree().root.has_node("BossMusic"):
		car.get_tree().root.get_node("BossMusic").call("stop", 0.1)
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
	_cam.name = "ConductorCutsceneCam"
	_cam.far = 400.0
	add_child(_cam)
	if pcam != null:
		pcam.h_offset = 0.0
		pcam.v_offset = 0.0
		_cam.global_transform = pcam.global_transform
		_cam.fov = pcam.fov
	_from = _cam.global_transform
	_from_fov = _cam.fov
	_cam.make_current()

func _start_music() -> void:
	if _music_started:
		return
	_music_started = true
	if _boss_ok() and car.get_tree().root.has_node("BossMusic"):
		car.get_tree().root.get_node("BossMusic").call("play")

func _finish() -> void:
	if not active:
		return
	var kind := _kind
	active = false
	_kind = ""
	_set_hud(true)
	_set_letterbox(false)
	if _card_tween != null and _card_tween.is_valid() and _card.modulate.a > 0.0:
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
		intro_done = true
		_dark_goal = 0.0
		_door_glare_goal = 0.0
		_steam_wall.emitting = false
		_door_goal = 0.0
		_door_speed = 5.0
		_lamp_goal = 1.0
		if not _flags.has("stop"): # skipped before it arrived
			_dark = minf(_dark, 0.3)
		if _boss_ok():
			boss.visible = true
			boss.position = Vector3(_boss_home.x, _deck_y(_boss_home), _boss_home.z)
			boss.rotation.y = 0.0
			boss.call("cinematic_end")
		_start_music()
	else:
		if _boss_ok():
			boss.call("_set_glow", 0.0)
			boss.call("cinematic_end") # overheats here (enraged)
		_enter_phase2()
		if _boss_ok():
			_banner(rupture_banner)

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
	eye.x = clampf(eye.x, -hw + 1.2, hw - 1.2)
	eye.z = clampf(eye.z, z0 + 1.5, z1 - 1.5)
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
	_shake = move_toward(_shake, 0.0, delta * 0.35)
	if active:
		if not _can_play():
			_finish()
		else:
			_t += delta
			# Failsafe: a cutscene can never outlast its own script by more than cutscene_failsafe_seconds.
			var limit := (maxf(intro_dark_time, 0.1) + maxf(intro_headlamp_time, 0.3) + maxf(intro_run_time, 0.4) + maxf(intro_name_hold, 1.5)) if _kind == "intro" else maxf(rupture_cutscene_duration, 2.0)
			if _t > limit + cutscene_failsafe_seconds:
				_finish()
				return
			if _kind == "intro":
				_intro_step()
			else:
				_rupture_step()
	_update_mood(delta)
	_update_headlamp(delta)
	_update_doors(delta)
	_update_kick(delta)
	_update_turntable(delta)
	_update_valves(delta)
	_update_hopper(delta)
	_update_beds(delta)
	_update_train(delta)

# ---------------------------------------------------------------- entrance

func _mouth() -> Vector3:
	var body := boss.get("_body") as Node3D
	return body.to_global(Vector3(0.0, 2.2, 5.7)) if body != null else boss.global_position + Vector3(0.0, 2.2, 5.7)

func _intro_step() -> void:
	var t1 := maxf(intro_dark_time, 0.1)
	var t2 := t1 + maxf(intro_headlamp_time, 0.3)
	var run := maxf(intro_run_time, 0.4)
	var t3 := t2 + run
	var hold := maxf(intro_name_hold, 1.5)
	var ze := _boss_home.z
	var zb := ze - maxf(intro_run_start_distance, 4.0)
	if _t < t2:
		# Low beside the centre track, creeping toward the dark far end.
		var k := _t / t2
		_look(Vector3(1.9, 0.42, lerpf(ze + 20.0, ze + 13.5, k)), Vector3(0.0, lerpf(2.1, 2.9, k), z0), lerpf(54.0, 46.0, k))
		if _t >= t1:
			if _once("lamp"):
				_door_glare_goal = 1.0
				_door_goal = 0.2
				_door_speed = 1.6
				_play("clunk", 2.0)
				_play("click", 0.0)
				_shake = 0.02
			if _t >= t1 + minf(0.45, intro_headlamp_time * 0.4) and _once("whistle"):
				_play("whistle", 3.0)
				_burst(Vector3(0.0, 1.2, z0 + 0.6), "steam", 26, 4.0)
		return
	if _t < t3:
		if _once("burst"):
			_door_goal = 1.0
			_door_speed = 14.0
			_door_glare_goal = 0.0
			_dark_goal = 0.0
			_lamp_goal = 1.0
			_steam_wall.emitting = true
			boss.visible = true
			_shake = 0.3
			_play("boom", 4.0)
			_start_music()
			for s in [-1.0, 0.0, 1.0]:
				_burst(Vector3(float(s) * 2.0, 2.6, z0 + 0.5), "spark", 70, 15.0)
			_burst(Vector3(0.0, 2.5, z0 + 1.0), "smoke", 30, 7.0, 3.4)
			_flash(Vector3(0.0, 3.0, z0 + 2.0), 9.0, 22.0, Color(1.0, 0.75, 0.45), 0.9)
		var u := clampf((_t - t2) / run, 0.0, 1.0)
		var z := lerpf(zb, ze, 1.0 - pow(1.0 - u, 2.4))
		boss.position = Vector3(_boss_home.x, _boss_home.y, z)
		var braking := u > 0.3 and u < 0.985
		boss.set("cinematic_sparks", braking)
		if braking:
			_shake = maxf(_shake, 0.07)
			if _once("brake"):
				_play("screech", 2.0)
		if u > 0.6:
			_steam_wall.emitting = false
		_look(Vector3(2.5, 0.4, ze + 11.5), boss.position + Vector3(0.0, 2.7, 3.2), 60.0)
		return
	# Stopped: it heaves up onto its legs and roars under the name card.
	if _once("stop"):
		boss.position = Vector3(_boss_home.x, _boss_home.y, ze)
		boss.set("cinematic_tucked", false)
		boss.set("cinematic_sparks", false)
		_steam_wall.emitting = false
		_door_goal = 0.0
		_door_speed = 2.6
		_shake = 0.12
		_show_card(maxf(hold - 1.6, 1.0))
		_play("hiss", 0.0)
		for s in [-1.0, 1.0]:
			_burst(boss.position + Vector3(float(s) * 2.2, 0.6, 3.0), "steam", 18, 4.0)
	var since := _t - t3
	if since > 0.9 and _once("roar"):
		boss.set("cinematic_roar", true)
		boss.call("_sfx", "roar")
		boss.call("_burst", _mouth(), 70, 12.0)
		_shake = 0.16
	if since > hold - 0.8:
		boss.set("cinematic_roar", false)
	var k2 := smoothstep(0.0, hold, since)
	var bp := boss.position
	_look(bp + Vector3(lerpf(2.5, 4.8, k2), lerpf(0.4, 1.7, k2), lerpf(11.5, 13.4, k2)), bp + Vector3(0.0, lerpf(2.7, 3.5, k2), 3.3), lerpf(60.0, 50.0, k2))
	if since >= hold:
		_finish()

# ---------------------------------------------------------------- phase 2: boiler rupture

func _on_rage_started() -> void:
	if not _can_play() or active:
		if _boss_ok():
			boss.call("cinematic_end")
		_enter_phase2()
		return
	_begin("rupture")

func _rupture_step() -> void:
	var total := maxf(rupture_cutscene_duration, 2.0)
	var a := total * 0.3
	var b := total * (0.64 if turntable_enabled else 1.0)
	var bp := boss.global_position
	var fwd := Vector3(sin(boss.rotation.y), 0.0, cos(boss.rotation.y))
	var right := Vector3(fwd.z, 0.0, -fwd.x)
	var body := boss.get("_body") as Node3D
	if _t < a:
		# The plates glow, seams spit steam.
		var k := _t / a
		_look(bp + fwd * lerpf(11.0, 9.4, k) + right * 3.8 + Vector3(0.0, 1.0, 0.0), bp + fwd * 2.0 + Vector3(0.0, 3.2, 0.0), lerpf(56.0, 48.0, k), smoothstep(0.0, 0.45, _t))
		boss.call("_set_glow", k * 0.34)
		_shake = maxf(_shake, 0.05 * k)
		if k > 0.25 and _once("seam1") and body != null:
			_burst(body.to_global(Vector3(1.4, 3.6, 1.5)), "steam", 26, 6.0)
			_play("hiss", -2.0, 1.3)
		if k > 0.6 and _once("seam2") and body != null:
			_burst(body.to_global(Vector3(-1.4, 3.4, -0.5)), "steam", 26, 6.0)
			_burst(body.to_global(Vector3(-1.4, 3.4, -0.5)), "spark", 30, 8.0)
	elif _t < b:
		if _once("blow"):
			var top := body.to_global(Vector3(0.0, 4.6, 0.6)) if body != null else bp + Vector3(0.0, 4.6, 0.0)
			boss.set("cinematic_roar", true)
			boss.call("_sfx", "roar")
			boss.call("_set_glow", 0.1)
			_play("boom", 5.0)
			_shake = 0.42
			_mood_goal = 1.0
			_burst(top, "spark", 150, 18.0)
			_burst(top, "smoke", 34, 8.0, 3.6)
			_burst(top, "steam", 40, 12.0, 3.0)
			_flash(top, 14.0, 26.0, Color(1.0, 0.6, 0.25), 1.0)
			var col := _emitter(self, top, 90, 0.9, Vector3.UP, 9.0, 12.0, 24.0, 1.7, "fire", true, Vector3(0.0, 2.0, 0.0), _curve(0.6, 1.0, 0.3))
			col.one_shot = true
			col.explosiveness = 0.6
			get_tree().create_timer(2.4).timeout.connect(col.queue_free)
		var k := (_t - a) / maxf(b - a, 0.1)
		if k > 0.22 and _once("glass"):
			_shatter_glass()
		var zc := clampf(bp.z, z0 + 9.0, z1 - 9.0)
		# From the floor in front of it, tilting up to the skylights as they go.
		_look(Vector3(1.3, 1.15, zc + 11.0), Vector3(0.0, lerpf(5.5, 11.4, smoothstep(0.0, 0.55, k)), zc - 1.5), 70.0)
	else:
		if _once("table"):
			boss.set("cinematic_roar", false)
			_start_turntable()
		var k := (_t - b) / maxf(total - b, 0.1)
		var c := Vector3(0.0, 0.3, turntable_center_z)
		_look(c + Vector3(lerpf(8.6, 7.2, k), lerpf(4.0, 5.2, k), lerpf(9.8, 8.2, k)), c, 58.0)
	if _t >= total:
		_finish()

## Everything the rupture leaves behind (also reached when the cutscene is skipped or could not play).
func _enter_phase2() -> void:
	if phase2:
		return
	phase2 = true
	_mood_goal = 1.0
	_shatter_glass()
	_start_turntable()
	for i in _beds.size():
		var bed: Dictionary = _beds[i]
		if not bool(bed["burning"]):
			bed["relight"] = 1.5 + 1.3 * float(i)
	_train_clock = minf(_train_clock, 3.0)

func _on_boss_defeated(_b: Node3D = null) -> void:
	if active:
		_finish()
	_tt_on = false
	if _ember_rain != null:
		_ember_rain.emitting = false
	for bed in _beds:
		_set_bed(bed, false, true)
	if _hopper_prop != null:
		_hopper_prop.set("alive", false)
	for v in _valves:
		((v as Dictionary)["node"] as Node3D).set("alive", false)

# ---------------------------------------------------------------- ridge skylights and ember rain

## A glazed laylight under the roof along both sides of the ridge: iron glazing bars and sooty panes lit by the sky. The
## rupture blows the panes out (the bars and a few jagged teeth of glass stay).
func _build_roof_glass() -> void:
	var rise := ridge - eave
	var kf = Kit.new()
	var kg = Kit.new()
	var kb = Kit.new()
	var glass: Material = SM["glass"]
	kg.no_shadow(glass)
	kb.no_shadow(glass)
	var u0 := 0.56
	var u1 := 0.9
	var z := z0 + 6.0
	while z < z1 - 6.0 - 0.01:
		for s: float in [-1.0, 1.0]:
			var hint := Vector3(-s * rise, -hw, 0.0).normalized()
			for half in 2:
				var za := z + 0.35 + 2.75 * float(half)
				var zb := za + 2.55
				var a := Vector3(s * hw * (1.0 - u0), eave + rise * u0 - 0.06, za)
				var b := Vector3(a.x, a.y, zb)
				var c := Vector3(s * hw * (1.0 - u1), eave + rise * u1 - 0.06, zb)
				var d := Vector3(c.x, c.y, za)
				kg.quad(glass, a, b, c, d, hint)
				kf.beam(SM["frame"], a, b, 0.07, 0.08, 0.01)
				kf.beam(SM["frame"], d, c, 0.07, 0.08, 0.01)
				kf.beam(SM["frame"], a, d, 0.07, 0.08, 0.01)
				kf.beam(SM["frame"], b, c, 0.07, 0.08, 0.01)
				kf.beam(SM["frame"], a.lerp(b, 0.5), d.lerp(c, 0.5), 0.04, 0.05)
				kf.beam(SM["frame"], a.lerp(d, 0.5), b.lerp(c, 0.5), 0.04, 0.05)
				# Teeth left in the frame after the blast.
				kb.tri(glass, a, a.lerp(b, 0.34), a.lerp(d, 0.3), hint)
				kb.tri(glass, b, b.lerp(a, 0.2), b.lerp(c, 0.36), hint)
				kb.tri(glass, c, c.lerp(d, 0.4), c.lerp(b, 0.18), hint)
				kb.tri(glass, d, d.lerp(c, 0.22), d.lerp(a, 0.42), hint)
				kb.tri(glass, a.lerp(b, 0.5), a.lerp(b, 0.72), a.lerp(c, 0.5).lerp(a.lerp(b, 0.6), 0.6), hint)
				kb.tri(glass, d.lerp(c, 0.3), d.lerp(c, 0.55), a.lerp(c, 0.5).lerp(d.lerp(c, 0.4), 0.55), hint)
		z += 6.0
	kf.commit(self, "RoofGlazingBars")
	_glass = kg.commit(self, "RoofGlass", false)
	_glass_broken = kb.commit(self, "RoofGlassBroken", false)
	_glass_broken.visible = false
	var zc := (z0 + z1) * 0.5
	_shards = _emitter(self, Vector3(0.0, eave + rise * 0.72, zc), 260, 1.7, Vector3.DOWN, 40.0, 2.0, 9.0, 0.26, "glass", true, Vector3(0.0, -11.0, 0.0), null, true)
	_shards.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_shards.emission_box_extents = Vector3(hw * 0.42, 0.4, (z1 - z0) * 0.5 - 7.0)
	_shards.one_shot = true
	_shards.explosiveness = 0.8
	_shards.emitting = false

func _build_ember_rain() -> void:
	var zc := (z0 + z1) * 0.5
	_ember_rain = _emitter(self, Vector3(0.0, eave + 1.6, zc), ember_rain_amount, 4.6, Vector3(0.15, -1.0, 0.1), 16.0, 1.2, 3.2, 0.085, "ember", true, Vector3(0.0, -1.4, 0.0), _curve(1.0, 0.9, 0.3))
	_ember_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_ember_rain.emission_box_extents = Vector3(hw - 1.5, 0.5, (z1 - z0) * 0.5 - 1.5)
	_ember_rain.emitting = false

func _shatter_glass() -> void:
	if _glass_gone:
		return
	_glass_gone = true
	if _glass != null and is_instance_valid(_glass):
		_glass.queue_free()
		_glass = null
		_glass_broken.visible = true
		_shards.restart()
		_shards.emitting = true
		_play("glass", 3.0)
		_kick(0.12)
	if _ember_rain != null and ember_rain_amount > 0:
		_ember_rain.emitting = true

# ---------------------------------------------------------------- turntable

## Height of the turntable deck (and its ramped skirt) above the shed floor at a world position.
func _deck_y(p: Vector3) -> float:
	if _deck == null:
		return 0.0
	var d := _flat(p, Vector3(0.0, 0.0, turntable_center_z))
	return turntable_deck_height * (1.0 - smoothstep(turntable_radius, turntable_radius + SKIRT, d))

func _build_turntable() -> void:
	var r := turntable_radius
	var h := turntable_deck_height
	var c := Vector3(0.0, 0.0, turntable_center_z)
	_tt_lamp = Mats.lamp(Color(1.0, 0.5, 0.08), 0.5)
	# Fixed part: the ramped hazard skirt, its kerb ring, eight rim beacons, and the collider (a low cone frustum, so
	# Space Nomad walks up onto the deck).
	var ks = Kit.new()
	ks.no_shadow(_tt_lamp)
	var seg := 48
	for i in seg:
		var a0 := TAU * float(i) / float(seg)
		var a1 := TAU * float(i + 1) / float(seg)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		ks.quad(SM["hazard"] if i % 2 == 0 else SM["plate"], c + d0 * (r + 0.05) + Vector3(0.0, h, 0.0), c + d1 * (r + 0.05) + Vector3(0.0, h, 0.0),
			c + d1 * (r + SKIRT) + Vector3(0.0, 0.004, 0.0), c + d0 * (r + SKIRT) + Vector3(0.0, 0.004, 0.0), Vector3.UP)
	ks.ring(SM["frame"], Transform3D(Basis.IDENTITY, c + Vector3(0.0, h - 0.01, 0.0)), r + 0.06, 0.045, 64, 6)
	ks.ring(SM["rail_rust"], Transform3D(Basis.IDENTITY, c + Vector3(0.0, 0.01, 0.0)), r + SKIRT, 0.03, 64, 5)
	for i in 8:
		var a := TAU * (float(i) + 0.5) / 8.0
		var p := c + Vector3(cos(a), 0.0, sin(a)) * (r + SKIRT + 0.32)
		ks.tube(SM["frame"], p, p + Vector3(0.0, 0.07, 0.0), 0.2, 0.16, 12)
		ks.ball(_tt_lamp, p + Vector3(0.0, 0.07, 0.0), 0.11, 10, 5, Vector3(1.0, 1.2, 1.0), 0.0, 1.0)
		for q in 3:
			var qa := TAU * float(q) / 3.0
			var qd := Vector3(cos(qa), 0.0, sin(qa))
			ks.pipe(SM["frame"], PackedVector3Array([p + qd * 0.14 + Vector3(0.0, 0.05, 0.0), p + qd * 0.14 + Vector3(0.0, 0.16, 0.0), p + Vector3(0.0, 0.23, 0.0)]), 0.012, 4)
	ks.commit(self, "TurntableSkirt")
	var body := StaticBody3D.new()
	body.name = "TurntableCollision"
	var shape := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for i in 24:
		var a := TAU * float(i) / 24.0
		pts.append(Vector3(cos(a) * (r + SKIRT), -0.2, sin(a) * (r + SKIRT)))
		pts.append(Vector3(cos(a) * (r + SKIRT), 0.0, sin(a) * (r + SKIRT)))
		pts.append(Vector3(cos(a) * r, h, sin(a) * r))
	shape.points = pts
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	body.position = c
	add_child(body)
	# Turning part: the plated deck with its own rail sections, seams, bolts, gratings, a pivot cap and stencils.
	_deck = Node3D.new()
	_deck.name = "TurntableDeck"
	_deck.position = c
	add_child(_deck)
	var deck_mat := Mats.steel(Color(0.2, 0.21, 0.225), 0.5, 1.3, 0.7, 0.5)
	var k = Kit.new()
	k.yprism(deck_mat, Kit.ngon(r, 64), Vector3.ZERO, 0.02, h)
	var top := h + 0.004
	for i in 12:
		var a := TAU * float(i) / 12.0
		var d := Vector3(cos(a), 0.0, sin(a))
		k.box(SM["dark"], d * (r * 0.5 + 0.55) + Vector3(0.0, top, 0.0), Vector3(0.035, 0.006, r - 1.3), 0.0, Basis(Vector3.UP, -a + PI * 0.5))
	for rr in [1.15, r * 0.52, r - 0.28]:
		k.ring(SM["frame"], Transform3D(Basis.IDENTITY, Vector3(0.0, top - 0.012, 0.0)), float(rr), 0.03, 64, 4)
	for i in 48:
		var a := TAU * float(i) / 48.0
		k.bolt(SM["rail_rust"], Vector3(cos(a), 0.0, sin(a)) * (r - 0.5) + Vector3(0.0, top - 0.006, 0.0), 0.04)
	for i in 16:
		var a := TAU * float(i) / 16.0
		k.bolt(SM["rail_rust"], Vector3(cos(a), 0.0, sin(a)) * 0.9 + Vector3(0.0, top + 0.03, 0.0), 0.045)
	# Pivot cap.
	k.yprism(SM["frame"], Kit.ngon(1.05, 16), Vector3.ZERO, h, h + 0.035, Kit.ngon(0.98, 16))
	k.yprism(SM["rail_rust"], Kit.ngon(0.42, 12), Vector3.ZERO, h + 0.035, h + 0.07, Kit.ngon(0.36, 12))
	# Rail sections matching the three tracks while the table is at rest.
	for tx: float in [-5.5, 0.0, 5.5]:
		for s: float in [-1.0, 1.0]:
			var rx := tx + s * 0.75
			if absf(rx) > r - 0.5:
				continue
			var half := sqrt(maxf((r - 0.18) * (r - 0.18) - rx * rx, 0.01))
			k.box(SM["rail_rust"], Vector3(rx, top + 0.012, 0.0), Vector3(0.15, 0.024, half * 2.0))
			k.box(SM["rail_rust"], Vector3(rx, top + 0.045, 0.0), Vector3(0.07, 0.05, half * 2.0), 0.008)
			k.box(SM["rail"], Vector3(rx, top + 0.071, 0.0), Vector3(0.05, 0.004, half * 2.0))
			var zz := -half + 0.3
			while zz < half - 0.2:
				k.box(SM["rail_rust"], Vector3(rx, top + 0.008, zz), Vector3(0.26, 0.016, 0.16))
				zz += 0.9
	# Hazard wedges and two inspection gratings (off-centre, so the turn reads at a glance).
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.5
		k.box(SM["hazard"], Vector3(cos(a), 0.0, sin(a)) * (r - 1.15) + Vector3(0.0, top, 0.0), Vector3(1.7, 0.006, 0.5), 0.0, Basis(Vector3.UP, -a + PI * 0.5))
	for g in [Vector3(2.75, 0.0, -2.6), Vector3(-2.75, 0.0, 3.0)]:
		k.box(SM["dark"], g + Vector3(0.0, top, 0.0), Vector3(1.3, 0.008, 1.9))
		for i in 9:
			k.box(SM["frame"], g + Vector3(-0.56 + 0.14 * float(i), top + 0.012, 0.0), Vector3(0.05, 0.02, 1.8))
		for s: float in [-1.0, 1.0]:
			k.box(SM["frame"], g + Vector3(0.0, top + 0.012, s * 0.92), Vector3(1.34, 0.022, 0.07))
	# A locking-pin housing and a worn red arrow plate by the rim.
	k.bevel_box(SM["red"], Vector3(0.0, top + 0.02, r - 0.75), Vector3(0.9, 0.04, 0.5), 0.015)
	k.tube(SM["rail"], Vector3(-0.2, top + 0.06, r - 0.75), Vector3(0.2, top + 0.06, r - 0.75), 0.05, 0.05, 8)
	k.commit(_deck, "DeckGeo")
	for q in [["13", Vector3(-2.9, top + 0.004, -1.2), 150, 0.4], ["TURNTABLE", Vector3(2.6, top + 0.004, 2.3), 64, -1.2]]:
		var l := Label3D.new()
		l.text = str(q[0])
		l.font_size = int(q[2])
		l.pixel_size = 0.008
		l.modulate = Color(0.85, 0.66, 0.16, 0.7)
		l.outline_size = 0
		l.shaded = true
		l.double_sided = false
		if font != null:
			l.font = font
		l.rotation = Vector3(-PI * 0.5, float(q[3]), 0.0)
		l.position = q[1]
		_deck.add_child(l)
	for i in 2:
		var a := PI * float(i) + 0.8
		var sp := _emitter(self, c + Vector3(cos(a), 0.0, sin(a)) * (r + 0.05) + Vector3(0.0, h, 0.0), 30, 0.5, Vector3(0.0, 1.0, 0.0), 50.0, 2.0, 6.0, 0.24, "spark", true, Vector3(0.0, -12.0, 0.0), null, true)
		sp.emitting = false
		_tt_sparks.append(sp)
	# Floor beacons the deck now covers: their lights stay off.
	for l in _lamp_lights:
		if is_instance_valid(l) and (l as Node3D).global_position.y < 1.0 and _flat((l as Node3D).global_position, c) < r:
			(l as Light3D).set_meta("under_deck", true)
			(l as Light3D).visible = false

func _start_turntable() -> void:
	if _deck == null or _tt_on or not turntable_enabled:
		return
	_tt_on = true
	_tt_clock = 0.0
	_play("grind", 3.0)
	_kick(0.08)
	for sp in _tt_sparks:
		(sp as CPUParticles3D).emitting = true

func _update_turntable(delta: float) -> void:
	if _deck == null:
		return
	var c := Vector3(0.0, 0.0, turntable_center_z)
	var goal := 0.0
	if _tt_on and _boss_ok():
		_tt_clock += delta
		if turntable_reverse_interval > 0.0 and _tt_clock >= turntable_reverse_interval:
			_tt_clock = 0.0
			_tt_dir = -_tt_dir
			_play("grind", -4.0, 1.15)
		goal = turntable_speed_degrees * _tt_dir
	_tt_speed = move_toward(_tt_speed, goal, 14.0 * delta)
	var turning := absf(_tt_speed) > 0.05
	for sp in _tt_sparks:
		(sp as CPUParticles3D).emitting = turning and absf(_tt_speed - goal) > 0.5
	_tt_lamp.emission_energy_multiplier = (1.2 + 2.6 * (0.5 + 0.5 * sin(_time * 9.0))) if turning else 0.5
	if turning:
		var ang := deg_to_rad(_tt_speed) * delta
		_deck.rotation.y += ang
		if turntable_carries_player and not active and player != null and is_instance_valid(player) and player.is_on_floor():
			var rel := player.global_position - c
			if Vector2(rel.x, rel.z).length() < turntable_radius and rel.y < turntable_deck_height + 0.6:
				var turned := rel.rotated(Vector3.UP, ang)
				player.global_position = Vector3(c.x + turned.x, player.global_position.y, c.z + turned.z)
	# The engine rides up onto the deck instead of wading through it.
	if _boss_ok() and boss.visible and not (active and _kind == "intro"):
		boss.position.y = lerpf(boss.position.y, _boss_home.y + _deck_y(boss.position), clampf(10.0 * delta, 0.0, 1.0))

# ---------------------------------------------------------------- steam valves

func _build_valves() -> void:
	var ks = Kit.new()
	ks.collide_under(self, "ValveCollision")
	var brass := Mats.steel(Color(0.6, 0.44, 0.16), 0.3, 0.0, 0.9, 0.35)
	for i in VALVE_SPOTS.size():
		var q: Array = VALVE_SPOTS[i]
		var x := float(q[0])
		var z := float(q[1])
		var s := signf(x) # which wall
		var inward := Vector3(-s, 0.0, 0.0)
		var base := Vector3(x, 0.0, z)
		# Standpipe: bolted base flange, riser, tee, a flared nozzle pointing across the shed, feed pipe back to the wall.
		ks.yprism(SM["frame"], Kit.ngon(0.34, 8), base, 0.0, 0.06)
		for b in 8:
			var ba := TAU * (float(b) + 0.5) / 8.0
			ks.bolt(SM["rail_rust"], base + Vector3(cos(ba) * 0.27, 0.06, sin(ba) * 0.27), 0.035)
		ks.tube(SM["pipe"], base + Vector3(0.0, 0.06, 0.0), base + Vector3(0.0, 1.62, 0.0), 0.15, 0.15, 12)
		for fy in [0.5, 1.05]:
			ks.tube(SM["pipe"], base + Vector3(0.0, float(fy) - 0.03, 0.0), base + Vector3(0.0, float(fy) + 0.03, 0.0), 0.21, 0.21, 12)
		ks.ball(SM["pipe"], base + Vector3(0.0, 1.62, 0.0), 0.2, 12, 6)
		ks.tube(SM["pipe"], base + Vector3(0.0, 1.62, 0.0), base + Vector3(0.0, 1.62, 0.0) + inward * 0.55, 0.13, 0.13, 12)
		ks.tube(brass, base + Vector3(0.0, 1.62, 0.0) + inward * 0.55, base + Vector3(0.0, 1.62, 0.0) + inward * 0.95, 0.13, 0.26, 14, false)
		ks.ring(brass, Transform3D(Basis(Vector3(0.0, 0.0, 1.0), PI * 0.5), base + Vector3(0.0, 1.62, 0.0) + inward * 0.95), 0.26, 0.025, 18, 5)
		ks.disc(SM["dark"], base + Vector3(0.0, 1.62, 0.0) + inward * 0.6, inward, 0.125, 12)
		ks.pipe(SM["pipe"], PackedVector3Array([base + Vector3(0.0, 0.32, 0.0), base + Vector3(s * 0.6, 0.32, 0.0), base + Vector3(s * (hw - absf(x) - 0.25), 0.32, 0.0),
			base + Vector3(s * (hw - absf(x) - 0.25), 3.4, 0.0)]), 0.09, 8)
		# Pressure gauge on a swan neck.
		ks.pipe(brass, PackedVector3Array([base + Vector3(0.0, 1.78, 0.0), base + Vector3(0.0, 2.02, 0.0), base + Vector3(0.0, 2.1, 0.0) + inward * 0.08]), 0.025, 6)
		ks.tube(brass, base + Vector3(0.0, 2.1, 0.0) + inward * 0.06, base + Vector3(0.0, 2.1, 0.0) + inward * 0.13, 0.13, 0.13, 14)
		ks.disc(Mats.plain(Color(0.85, 0.82, 0.72), 0.5, 0.0), base + Vector3(0.0, 2.1, 0.0) + inward * 0.132, inward, 0.115, 14)
		ks.beam(SM["red"], base + Vector3(0.0, 2.1, 0.0) + inward * 0.136, base + Vector3(0.0, 2.19, 0.05) + inward * 0.136, 0.012, 0.004)
		# Hazard collar and the pilot lamp that shows the valve is under pressure.
		ks.tube(SM["hazard"], base + Vector3(0.0, 0.7, 0.0), base + Vector3(0.0, 0.92, 0.0), 0.165, 0.165, 12, false)
		var lamp := Mats.lamp(Color(0.55, 1.0, 0.85), 2.4)
		ks.no_shadow(lamp)
		ks.tube(SM["frame"], base + Vector3(0.0, 1.82, 0.0) - inward * 0.12, base + Vector3(0.0, 1.9, 0.0) - inward * 0.12, 0.06, 0.06, 8)
		ks.ball(lamp, base + Vector3(0.0, 1.9, 0.0) - inward * 0.12, 0.07, 8, 4, Vector3.ONE, 0.0, 1.0)
		ks.solid_cyl(base + Vector3(0.0, 0.9, 0.0), 0.3, 1.8)
		# The handwheel is the slashable part.
		var node: Node3D = Prop.new()
		node.name = "SteamValve%d" % i
		node.set("kind", "valve")
		node.set("index", i)
		node.set("hit_height", 1.2)
		node.position = base + inward * 0.42
		add_child(node)
		var wheel := Node3D.new()
		wheel.position = Vector3(0.0, 1.2, 0.0) - inward * 0.12
		wheel.rotation.y = 0.0 if s < 0.0 else PI
		node.add_child(wheel)
		var kw = Kit.new()
		kw.ring(SM["red"], Transform3D(Basis(Vector3(0.0, 0.0, 1.0), PI * 0.5), Vector3.ZERO), 0.3, 0.035, 22, 6)
		for sp in 4:
			var sa := PI * float(sp) / 4.0
			kw.tube(SM["red"], Vector3(0.0, cos(sa), sin(sa)) * -0.29, Vector3(0.0, cos(sa), sin(sa)) * 0.29, 0.022, 0.022, 6)
		kw.ball(brass, Vector3.ZERO, 0.07, 8, 5)
		kw.tube(SM["frame"], Vector3(-0.32, 0.0, 0.0), Vector3(0.0, 0.0, 0.0), 0.035, 0.035, 8)
		kw.commit(wheel, "WheelGeo")
		var jet := _emitter(self, base + Vector3(0.0, 1.62, 0.0) + inward * 1.0, 150, 0.95, inward, 7.0, valve_jet_length * 0.9, valve_jet_length * 1.25, 1.5, "steam", false, Vector3(0.0, 1.2, 0.0), _curve(0.25, 1.0, 2.6))
		jet.emitting = false
		node.connect("struck", _on_prop_struck)
		_valves.append({"node": node, "wheel": wheel, "jet": jet, "lamp": lamp, "x": x, "z": z, "dir": inward, "state": 0, "t": 0.0, "hit": false})
	ks.commit(self, "ValveGeo")

func _on_prop_struck(prop: Node3D) -> void:
	if active:
		return
	if str(prop.get("kind")) == "hopper":
		_release_hopper()
		return
	var i := int(prop.get("index"))
	if i < 0 or i >= _valves.size():
		return
	var v: Dictionary = _valves[i]
	if int(v["state"]) != 0:
		return
	v["state"] = 1
	v["t"] = 0.0
	v["hit"] = false
	prop.set("alive", false)
	(v["jet"] as CPUParticles3D).emitting = true
	_play("hiss", 3.0)
	_kick(0.05)

func _update_valves(delta: float) -> void:
	for item in _valves:
		var v: Dictionary = item
		var st := int(v["state"])
		var lamp := v["lamp"] as StandardMaterial3D
		if st == 0:
			lamp.emission_energy_multiplier = 2.2 + 0.6 * sin(_time * 3.0 + float(v["z"]))
			continue
		v["t"] = float(v["t"]) + delta
		var t := float(v["t"])
		if st == 1:
			(v["wheel"] as Node3D).rotate_object_local(Vector3.RIGHT, delta * 16.0 * maxf(1.0 - t / maxf(valve_blast_time, 0.1), 0.15))
			lamp.emission_energy_multiplier = 0.4 + 3.0 * absf(sin(_time * 24.0))
			_valve_blast(v)
			if t >= valve_blast_time:
				v["state"] = 2
				v["t"] = 0.0
				(v["jet"] as CPUParticles3D).emitting = false
		else:
			lamp.emission_energy_multiplier = 0.04
			if t >= valve_recharge_time:
				v["state"] = 0
				if _boss_ok():
					(v["node"] as Node3D).set("alive", true)
					_burst((v["node"] as Node3D).global_position + Vector3(0.0, 1.7, 0.0), "steam", 8, 1.5, 0.8)

## While a jet blows: scald and stun the engine once if it is level with the valve, douse burning coal in the jet.
func _valve_blast(v: Dictionary) -> void:
	var z := float(v["z"])
	var x := float(v["x"])
	var dir := v["dir"] as Vector3
	if not bool(v["hit"]) and _boss_ok() and absf(boss.global_position.z - z) < valve_boss_hit_half_width:
		v["hit"] = true
		var at := Vector3(boss.global_position.x, 2.4, z)
		_burst(at, "steam", 40, 9.0, 3.0)
		boss.call("take_hit", _boss_max_hp * valve_damage_fraction)
		if _boss_ok() and bool(boss.call("stun", valve_stun_duration)):
			_banner("STEAM BLAST // " + CheatState.display_name("CINDERMAW") + " STUNNED")
	for bed in _beds:
		var b: Dictionary = bed
		if not bool(b["burning"]):
			continue
		var p := b["pos"] as Vector3
		var along := (p.x - x) * dir.x
		if along > 0.0 and along < valve_jet_length and absf(p.z - z) < valve_jet_half_width + float(b["r"]) * 0.6:
			_set_bed(b, false, true)

# ---------------------------------------------------------------- hanging coal hopper

func _build_hopper() -> void:
	var hz := hopper_position_z
	_hopper_y = 7.3
	var top_y := 10.75
	# Fixed: two carrier girders between the trusses, the release line to a lever stand by the left wall.
	var ks = Kit.new()
	ks.collide_under(self, "HopperStandCollision")
	var bay_a := floorf((hz - z0) / 6.0) * 6.0 + z0
	for s: float in [-1.0, 1.0]:
		ks.ibeam(SM["red"], Vector3(s * 1.25, top_y, bay_a), Vector3(s * 1.25, top_y, bay_a + 6.0), 0.26, 0.4, 0.04)
		ks.bevel_box(SM["frame"], Vector3(s * 1.25, top_y - 0.28, hz), Vector3(0.4, 0.2, 0.5), 0.03)
	ks.ibeam(SM["frame"], Vector3(-1.5, top_y - 0.36, hz), Vector3(1.5, top_y - 0.36, hz), 0.2, 0.26, 0.03)
	var stand := Vector3(-9.5, 0.0, hz - 0.2)
	ks.cable(SM["dark"], Vector3(-1.4, top_y - 0.4, hz), Vector3(stand.x + 0.2, 8.6, stand.z), 0.9, 0.02, 12)
	ks.tube(SM["dark"], Vector3(stand.x + 0.2, 8.6, stand.z), Vector3(stand.x + 0.2, 1.72, stand.z), 0.016, 0.016, 5)
	ks.tube(SM["rail"], Vector3(stand.x + 0.2, 8.72, stand.z - 0.12), Vector3(stand.x + 0.2, 8.72, stand.z + 0.12), 0.14, 0.14, 12)
	ks.yprism(SM["frame"], Kit.ngon(0.4, 8), stand, 0.0, 0.07)
	ks.beam(SM["frame"], stand + Vector3(0.0, 0.07, 0.0), stand + Vector3(0.0, 1.55, 0.0), 0.2, 0.2, 0.03)
	ks.bevel_box(SM["red"], stand + Vector3(0.0, 1.5, 0.0), Vector3(0.36, 0.5, 0.36), 0.04)
	ks.box(SM["hazard"], stand + Vector3(0.0, 0.5, 0.0), Vector3(0.24, 0.5, 0.24))
	_hopper_lamp = Mats.lamp(Color(1.0, 0.55, 0.1), 2.0)
	ks.no_shadow(_hopper_lamp)
	ks.tube(SM["frame"], stand + Vector3(0.0, 1.75, 0.0), stand + Vector3(0.0, 1.84, 0.0), 0.09, 0.09, 8)
	ks.ball(_hopper_lamp, stand + Vector3(0.0, 1.84, 0.0), 0.1, 10, 5, Vector3(1.0, 1.2, 1.0), 0.0, 1.0)
	ks.solid_cyl(stand + Vector3(0.0, 0.9, 0.0), 0.3, 1.8)
	ks.commit(self, "HopperStandGeo")
	# The release lever (slashable).
	_hopper_prop = Prop.new()
	_hopper_prop.name = "HopperRelease"
	_hopper_prop.set("kind", "hopper")
	_hopper_prop.set("hit_height", 1.35)
	_hopper_prop.position = stand + Vector3(0.36, 0.0, 0.0)
	add_child(_hopper_prop)
	var kl = Kit.new()
	kl.beam(SM["rail"], Vector3(-0.16, 1.5, 0.0), Vector3(0.2, 1.72, 0.0), 0.05, 0.05, 0.01)
	kl.ball(SM["red"], Vector3(0.22, 1.74, 0.0), 0.075, 10, 6)
	kl.tube(SM["frame"], Vector3(-0.2, 1.5, -0.06), Vector3(-0.2, 1.5, 0.06), 0.05, 0.05, 8)
	kl.commit(_hopper_prop, "LeverGeo")
	_hopper_prop.connect("struck", _on_prop_struck)
	# The hopper: a riveted bin over a funnel, ribs, rim, chute gate, a heaped load of coal.
	_hopper = Node3D.new()
	_hopper.name = "CoalHopper"
	_hopper.position = Vector3(0.0, _hopper_y, hz)
	add_child(_hopper)
	var body_mat := Mats.steel(Color(0.2, 0.16, 0.13), 0.75, 1.0, 0.65, 0.55)
	var ember := Mats.lamp(Color(1.0, 0.35, 0.06), 1.6)
	var k = Kit.new()
	k.no_shadow(ember)
	k.yprism(body_mat, Kit.rect(1.2, 1.2), Vector3.ZERO, 0.0, 1.1, Kit.rect(3.3, 3.3))
	k.yprism(body_mat, Kit.rect(3.3, 3.3), Vector3.ZERO, 1.1, 2.45)
	for y in [1.1, 1.78, 2.45]:
		for s: float in [-1.0, 1.0]:
			k.beam(SM["frame"], Vector3(-1.72, float(y), s * 1.68), Vector3(1.72, float(y), s * 1.68), 0.1, 0.12, 0.015)
			k.beam(SM["frame"], Vector3(s * 1.68, float(y), -1.72), Vector3(s * 1.68, float(y), 1.72), 0.1, 0.12, 0.015)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			k.beam(SM["frame"], Vector3(sx * 1.67, 1.1, sz * 1.67), Vector3(sx * 1.67, 2.5, sz * 1.67), 0.14, 0.14, 0.02)
			k.beam(SM["frame"], Vector3(sx * 0.62, 0.0, sz * 0.62), Vector3(sx * 1.67, 1.1, sz * 1.67), 0.1, 0.1, 0.015)
			for e in [-0.55, 0.55]:
				k.beam(SM["frame"], Vector3(sx * 1.69, 1.16, float(e)), Vector3(sx * 1.69, 2.4, float(e)), 0.07, 0.05)
				k.beam(SM["frame"], Vector3(float(e), 1.16, sz * 1.69), Vector3(float(e), 2.4, sz * 1.69), 0.05, 0.07)
			# Lifting lug and hanger chain to the carrier.
			k.bevel_box(SM["rail_rust"], Vector3(sx * 1.4, 2.56, sz * 1.4), Vector3(0.16, 0.22, 0.16), 0.02)
	for s: float in [-1.0, 1.0]:
		k.box(SM["hazard"], Vector3(0.0, 1.44, s * 1.665), Vector3(3.0, 0.32, 0.02))
		k.box(SM["hazard"], Vector3(s * 1.665, 1.44, 0.0), Vector3(0.02, 0.32, 3.0))
		# Chute gate: two flaps and the latch bar the release line pulls.
		k.box(SM["rail_rust"], Vector3(s * 0.3, -0.03, 0.0), Vector3(0.6, 0.05, 1.24), 0.0, Basis(Vector3(0.0, 0.0, 1.0), s * 0.08))
	k.tube(SM["rail"], Vector3(-0.75, -0.09, 0.0), Vector3(0.75, -0.09, 0.0), 0.04, 0.04, 8)
	k.ball(_coal_mat, Vector3(0.0, 2.38, 0.0), 1.55, 14, 5, Vector3(1.0, 0.42, 1.0), 0.0, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 713
	for i in 46:
		var p := Vector3(rng.randf_range(-1.45, 1.45), 0.0, rng.randf_range(-1.45, 1.45))
		p.y = 2.42 + 0.6 * maxf(1.0 - p.length() / 1.6, 0.0)
		k.bevel_box(ember if i % 9 == 0 else _coal_mat, p, Vector3.ONE * rng.randf_range(0.16, 0.34), 0.04, Basis.from_euler(Vector3(rng.randf() * 3.0, rng.randf() * 3.0, 0.0)))
	k.commit(_hopper, "HopperGeo")
	for q in [[Vector3(0.0, 1.9, 1.69), 0.0], [Vector3(0.0, 1.9, -1.69), PI]]:
		var l := Label3D.new()
		l.text = "COAL  13"
		l.font_size = 96
		l.pixel_size = 0.006
		l.modulate = Color(0.85, 0.8, 0.7, 0.75)
		l.outline_size = 0
		l.shaded = true
		if font != null:
			l.font = font
		l.position = q[0]
		l.rotation.y = float(q[1])
		_hopper.add_child(l)
	# Hanger chains (hidden the moment it is let go).
	_hopper_rig = Node3D.new()
	_hopper_rig.position = Vector3(0.0, 0.0, hz)
	add_child(_hopper_rig)
	var kc = Kit.new()
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var a := Vector3(sx * 1.4, _hopper_y + 2.66, sz * 1.4)
			var b := Vector3(sx * 1.25, top_y - 0.38, sz * 0.12)
			var n := 9
			for j in n:
				var p0 := a.lerp(b, float(j) / float(n))
				var p1 := a.lerp(b, (float(j) + 0.78) / float(n))
				kc.tube(SM["rail_rust"], p0, p1, 0.035, 0.035, 5)
	kc.commit(_hopper_rig, "HopperChains")
	# What is left on the floor after the drop: split plates of the bin.
	_hopper_wreck = Node3D.new()
	_hopper_wreck.position = Vector3(0.0, 0.0, hz)
	_hopper_wreck.visible = false
	add_child(_hopper_wreck)
	var kw = Kit.new()
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.4
		var d := Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(2.4, 3.6)
		kw.bevel_box(body_mat, d + Vector3(0.0, 0.05, 0.0), Vector3(rng.randf_range(1.0, 1.9), 0.05, rng.randf_range(0.8, 1.5)), 0.02,
			Basis.from_euler(Vector3(rng.randf_range(-0.12, 0.12), rng.randf() * 6.0, rng.randf_range(-0.1, 0.1))))
		kw.beam(SM["frame"], d + Vector3(-0.6, 0.1, 0.3), d + Vector3(0.7, 0.06, -0.2), 0.1, 0.1, 0.015)
	kw.commit(_hopper_wreck, "HopperWreckGeo")

func _boss_under_hopper() -> bool:
	return _boss_ok() and boss.visible and _flat(boss.global_position, Vector3(0.0, 0.0, hopper_position_z)) < hopper_hit_radius

func _release_hopper() -> void:
	if _hopper == null or _hopper_state != 0:
		return
	_hopper_state = 1
	_hopper_vy = 0.0
	_hopper_caught = false
	_hopper_prop.set("alive", false)
	_hopper_rig.visible = false
	_play("clunk", 3.0)
	_burst(_hopper.global_position + Vector3(0.0, 2.6, 0.0), "spark", 30, 6.0)

func _update_hopper(delta: float) -> void:
	if _hopper == null:
		return
	if _hopper_state == 0:
		var under := _boss_under_hopper()
		_hopper_lamp.emission = Color(0.25, 1.0, 0.35) if under else Color(1.0, 0.55, 0.1)
		_hopper_lamp.emission_energy_multiplier = (2.2 + 2.2 * absf(sin(_time * 8.0))) if under else 1.6
		_hopper.rotation.z = sin(_time * 0.7) * 0.012
		return
	if _hopper_state != 1:
		return
	_hopper_lamp.emission_energy_multiplier = 0.03
	_hopper_vy += 46.0 * delta
	_hopper.position.y -= _hopper_vy * delta
	_hopper.rotation.z = move_toward(_hopper.rotation.z, 0.1, delta * 0.4)
	if not _hopper_caught and _boss_under_hopper():
		_hopper_caught = true
		boss.call("stun", hopper_stun_duration) # stops it dead under the falling bin
	var land := (4.3 * _boss_scale + _deck_y(_hopper.position)) if (_hopper_caught and _boss_ok()) else 0.0
	if _hopper.position.y > land:
		return
	# Impact: the bin splits and buries whatever is under it in coal.
	_hopper_state = 2
	_hopper.visible = false
	_hopper_wreck.visible = true
	var at := Vector3(0.0, land + 0.6, hopper_position_z)
	_burst(at, "coal", 120, 11.0, 0.42)
	_burst(at, "smoke", 46, 7.0, 3.8)
	_burst(at, "spark", 80, 12.0)
	_flash(at + Vector3(0.0, 1.0, 0.0), 8.0, 16.0)
	_play("boom", 5.0, 0.9)
	_kick(0.3)
	if _hopper_caught and _boss_ok():
		boss.call("take_hit", _boss_max_hp * hopper_damage_fraction)
		if _boss_ok():
			boss.call("stun", hopper_stun_duration)
			_banner("COAL HOPPER // DIRECT HIT")
	if coal_beds_enabled:
		_beds.append(_make_bed(Vector3(0.0, 0.0, hopper_position_z), coal_bed_radius * 1.25, true))

# ---------------------------------------------------------------- burning coal beds

func _make_bed(pos: Vector3, r: float, lit: bool) -> Dictionary:
	var node := Node3D.new()
	node.name = "CoalBed"
	node.position = pos
	add_child(node)
	var ember := Mats.lamp(Color(1.0, 0.33, 0.05), 0.2)
	var k = Kit.new()
	k.no_shadow(ember)
	k.ball(_coal_mat, Vector3.ZERO, r * 0.92, 16, 4, Vector3(1.0, 0.13, 1.0), 0.0, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(pos.x * 31.0 + pos.z * 17.0) + 5
	for i in 44:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * r * 1.05
		var p := Vector3(cos(a) * d, 0.0, sin(a) * d)
		p.y = 0.13 * r * 0.92 * sqrt(maxf(1.0 - pow(d / (r * 0.95), 2.0), 0.0)) + 0.03
		k.bevel_box(ember if i % 4 == 0 else _coal_mat, p, Vector3.ONE * rng.randf_range(0.1, 0.26), 0.03, Basis.from_euler(Vector3(rng.randf() * 3.0, rng.randf() * 3.0, 0.0)))
	k.commit(node, "CoalGeo")
	var scorch := Mats.scorch()
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(r * 3.0, r * 3.0)
	mi.mesh = pm
	mi.material_override = scorch
	mi.position.y = 0.012
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	var fire := _emitter(node, Vector3(0.0, 0.2, 0.0), 30, 0.85, Vector3.UP, 16.0, 0.8, 2.3, 0.95, "fire", true, Vector3(0.0, 1.6, 0.0), _curve(0.7, 1.0, 0.15))
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fire.emission_box_extents = Vector3(r * 0.62, 0.05, r * 0.62)
	var smoke := _emitter(node, Vector3(0.0, 0.9, 0.0), 12, 2.6, Vector3.UP, 14.0, 0.8, 1.6, 1.5, "smoke", false, Vector3(0.0, 0.4, 0.0), _curve(0.4, 1.0, 1.8))
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.45, 0.12)
	light.omni_range = r * 3.2
	light.position.y = 0.8
	node.add_child(light)
	var bed := {"node": node, "pos": pos, "r": r, "burning": not lit, "relight": -1.0, "ember": ember, "scorch": scorch, "fire": fire, "smoke": smoke, "light": light}
	_set_bed(bed, lit, false)
	return bed

func _set_bed(bed: Dictionary, on: bool, puff: bool) -> void:
	if bool(bed["burning"]) == on:
		return
	bed["burning"] = on
	(bed["fire"] as CPUParticles3D).emitting = on
	(bed["smoke"] as CPUParticles3D).emitting = on
	(bed["ember"] as StandardMaterial3D).emission_energy_multiplier = 2.6 if on else 0.12
	(bed["scorch"] as ShaderMaterial).set_shader_parameter("heat", 1.0 if on else 0.12)
	(bed["light"] as OmniLight3D).light_energy = 2.2 if on else 0.0
	var pos := bed["pos"] as Vector3
	if on:
		bed["relight"] = -1.0
		if puff:
			_burst(pos + Vector3(0.0, 0.3, 0.0), "spark", 30, 5.0)
	else:
		bed["relight"] = maxf(coal_bed_relight_time, 1.0)
		if puff:
			_burst(pos + Vector3(0.0, 0.4, 0.0), "steam", 22, 3.0, 2.0)
			_play("hiss", -6.0, 1.4)

func _update_beds(delta: float) -> void:
	if _beds.is_empty():
		return
	var in_fire := false
	var live := _fight_on()
	for item in _beds:
		var bed: Dictionary = item
		if bool(bed["burning"]):
			(bed["light"] as OmniLight3D).light_energy = 2.2 * (0.82 + 0.18 * sin(_time * 19.0 + (bed["pos"] as Vector3).x) * sin(_time * 6.1))
			if live and _flat(player.global_position, bed["pos"]) < float(bed["r"]) and player.global_position.y < 1.1:
				in_fire = true
		elif phase2 and live and float(bed["relight"]) > 0.0:
			# Falling embers set it alight again.
			bed["relight"] = float(bed["relight"]) - delta
			if float(bed["relight"]) <= 0.0:
				_set_bed(bed, true, true)
	if not in_fire:
		_burn_clock = minf(_burn_clock, coal_burn_tick * 0.5)
		return
	_burn_clock += delta
	if _burn_clock >= coal_burn_tick:
		_burn_clock = 0.0
		_hurt_player(coal_burn_damage_fraction, Vector3.ZERO)

# ---------------------------------------------------------------- live rails and the runaway wagon

func _build_rails() -> void:
	var a := z0 + 1.9
	var b := z1 - 1.6
	for side in 2:
		var tx := -5.5 if side == 0 else 5.5
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(1.0, 0.62, 0.22, 0.0)
		m.disable_receive_shadows = true
		var k = Kit.new()
		k.no_shadow(m)
		for s: float in [-1.0, 1.0]:
			k.box(m, Vector3(tx + s * 0.75, 0.2, (a + b) * 0.5), Vector3(0.1, 0.035, b - a))
			k.box(m, Vector3(tx + s * 0.75, 0.1, (a + b) * 0.5), Vector3(0.3, 0.01, b - a))
		var geo: Node3D = k.commit(self, "LiveRail%d" % side, false)
		geo.visible = false
		_rail_mats.append({"mat": m, "geo": geo})
		var lights: Array = []
		for i in 3:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.6, 0.25)
			l.light_energy = 0.0
			l.omni_range = 9.0
			l.position = Vector3(tx, 0.7, lerpf(a, b, (float(i) + 0.5) / 3.0))
			add_child(l)
			lights.append(l)
		_rail_lights.append(lights)
		var arcs := _emitter(self, Vector3(tx, 0.22, (a + b) * 0.5), 90, 0.45, Vector3.UP, 70.0, 1.0, 4.5, 0.2, "arc", true, Vector3(0.0, -9.0, 0.0), null, true)
		arcs.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		arcs.emission_box_extents = Vector3(0.8, 0.02, (b - a) * 0.5)
		arcs.emitting = false
		_rail_arcs.append(arcs)

## A rake of two burning mineral wagons: riveted tapered bodies, frames, wheelsets, buffers, heaped glowing coal.
func _build_wagon() -> void:
	_wagon = Node3D.new()
	_wagon.name = "RunawayWagons"
	_wagon.visible = false
	add_child(_wagon)
	var body_mat := Mats.steel(Color(0.17, 0.13, 0.11), 0.8, 1.2, 0.6, 0.55)
	var ember := Mats.lamp(Color(1.0, 0.36, 0.06), 3.0)
	var tail := Mats.lamp(Color(1.0, 0.1, 0.04), 4.0)
	var k = Kit.new()
	k.no_shadow(ember)
	k.no_shadow(tail)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1313
	var total := WAGON_LEN * float(RAKE) + 0.7 * float(RAKE - 1)
	for w in RAKE:
		var cz := -total * 0.5 + WAGON_LEN * 0.5 + float(w) * (WAGON_LEN + 0.7)
		k.push(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, cz)))
		var hl := WAGON_LEN * 0.5
		# Underframe, axle guards, wheelsets.
		for s: float in [-1.0, 1.0]:
			k.ibeam(SM["frame"], Vector3(s * 0.92, 0.82, -hl), Vector3(s * 0.92, 0.82, hl), 0.14, 0.24, 0.03)
		for e: float in [-1.0, 1.0]:
			k.beam(SM["frame"], Vector3(-1.1, 0.82, e * (hl - 0.06)), Vector3(1.1, 0.82, e * (hl - 0.06)), 0.14, 0.3, 0.02)
			var az := e * 1.75
			k.tube(SM["rail_rust"], Vector3(-0.95, 0.47, az), Vector3(0.95, 0.47, az), 0.07, 0.07, 8)
			for s: float in [-1.0, 1.0]:
				k.tube(SM["rail_rust"], Vector3(s * 0.69, 0.47, az), Vector3(s * 0.81, 0.47, az), 0.47, 0.47, 18)
				k.tube(SM["rail"], Vector3(s * 0.66, 0.47, az), Vector3(s * 0.69, 0.47, az), 0.52, 0.52, 18)
				k.tube(ember, Vector3(s * 0.812, 0.47, az), Vector3(s * 0.82, 0.47, az), 0.3, 0.3, 12)
				k.bevel_box(SM["frame"], Vector3(s * 0.95, 0.62, az), Vector3(0.08, 0.5, 0.5), 0.02)
			# Buffers and a drawhook.
			for s: float in [-1.0, 1.0]:
				k.tube(SM["frame"], Vector3(s * 0.8, 0.95, e * hl), Vector3(s * 0.8, 0.95, e * (hl + 0.28)), 0.08, 0.08, 8)
				k.tube(SM["rail"], Vector3(s * 0.8, 0.95, e * (hl + 0.28)), Vector3(s * 0.8, 0.95, e * (hl + 0.33)), 0.2, 0.2, 12)
			k.bevel_box(SM["rail_rust"], Vector3(0.0, 0.9, e * (hl + 0.14)), Vector3(0.1, 0.16, 0.3), 0.02)
		# Tapered body, end stanchions, side ribs, top rim, hazard flashes.
		var prof := PackedVector2Array([Vector2(-0.85, 0.94), Vector2(0.85, 0.94), Vector2(1.3, 2.5), Vector2(-1.3, 2.5)])
		k.prism(body_mat, prof, Transform3D.IDENTITY, -hl + 0.12, hl - 0.12)
		for s: float in [-1.0, 1.0]:
			for j in 5:
				var rz := lerpf(-hl + 0.3, hl - 0.3, float(j) / 4.0)
				k.beam(SM["frame"], Vector3(s * 0.88, 0.94, rz), Vector3(s * 1.34, 2.52, rz), 0.09, 0.07, 0.01, Vector3(0.0, 0.0, 1.0))
			k.beam(SM["frame"], Vector3(s * 1.33, 2.52, -hl + 0.1), Vector3(s * 1.33, 2.52, hl - 0.1), 0.1, 0.1, 0.015)
			k.box(SM["hazard"], Vector3(s * 1.13, 1.78, 0.0), Vector3(0.02, 0.3, 1.4), 0.0, Basis(Vector3(0.0, 0.0, 1.0), -s * 0.275))
		for e: float in [-1.0, 1.0]:
			k.beam(SM["frame"], Vector3(-1.33, 2.52, e * (hl - 0.12)), Vector3(1.33, 2.52, e * (hl - 0.12)), 0.1, 0.1, 0.015)
			for s: float in [-1.0, 1.0]:
				k.beam(SM["frame"], Vector3(s * 0.5, 0.94, e * (hl - 0.1)), Vector3(s * 0.5, 2.5, e * (hl - 0.1)), 0.08, 0.08, 0.01)
		# Heaped coal, glowing through.
		k.ball(_coal_mat, Vector3(0.0, 2.44, 0.0), 1.0, 14, 5, Vector3(1.22, 0.55, hl - 0.25), 0.0, 1.0)
		for i in 40:
			var p := Vector3(rng.randf_range(-1.1, 1.1), 0.0, rng.randf_range(-hl + 0.4, hl - 0.4))
			p.y = 2.5 + 0.5 * maxf(1.0 - absf(p.x) / 1.2, 0.0)
			k.bevel_box(ember if i % 3 == 0 else _coal_mat, p, Vector3.ONE * rng.randf_range(0.16, 0.36), 0.04, Basis.from_euler(Vector3(rng.randf() * 3.0, rng.randf() * 3.0, 0.0)))
		k.pop()
	# Tail lamp on the last wagon, ram plate on the first.
	k.ball(tail, Vector3(0.0, 1.5, -total * 0.5 - 0.05), 0.12, 10, 6)
	k.bevel_box(SM["rail_rust"], Vector3(0.0, 1.0, total * 0.5 + 0.36), Vector3(2.3, 0.5, 0.08), 0.03)
	k.commit(_wagon, "WagonGeo")
	for w in RAKE:
		var cz := -total * 0.5 + WAGON_LEN * 0.5 + float(w) * (WAGON_LEN + 0.7)
		var f := _emitter(_wagon, Vector3(0.0, 2.9, cz), 46, 0.7, Vector3(0.0, 1.0, -0.6), 18.0, 2.0, 5.0, 1.5, "fire", true, Vector3(0.0, 2.0, 0.0), _curve(0.7, 1.0, 0.15))
		f.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		f.emission_box_extents = Vector3(0.9, 0.1, WAGON_LEN * 0.4)
		_emitter(_wagon, Vector3(0.0, 3.3, cz), 26, 1.8, Vector3.UP, 20.0, 1.0, 2.5, 2.2, "smoke", false, Vector3(0.0, 0.6, 0.0), _curve(0.4, 1.0, 1.8))
		for s: float in [-1.0, 1.0]:
			_emitter(_wagon, Vector3(s * 0.75, 0.08, cz - 1.75), 26, 0.4, Vector3(0.0, 0.5, -1.0), 30.0, 4.0, 11.0, 0.28, "spark", true, Vector3(0.0, -14.0, 0.0), null, true)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.45, 0.12)
		l.light_energy = 4.0
		l.omni_range = 9.0
		l.position = Vector3(0.0, 3.2, cz)
		_wagon.add_child(l)

func _set_wagon_fx(on: bool) -> void:
	for c in _wagon.get_children():
		if c is CPUParticles3D:
			(c as CPUParticles3D).emitting = on

func _update_train(delta: float) -> void:
	if _wagon == null:
		return
	var total := WAGON_LEN * float(RAKE) + 0.7 * float(RAKE - 1)
	for side in 2:
		var goal := 1.0 if (_train_state != 0 and _train_side == side) else 0.0
		var was := float(_rail_v[side])
		var v := move_toward(was, goal, delta * (1.0 / maxf(live_rail_warn_time, 0.2) if goal > was else 1.6))
		_rail_v[side] = v
		if is_equal_approx(v, 0.0) and is_equal_approx(was, 0.0):
			continue
		var pulse := 0.6 + 0.4 * sin(_time * (8.0 + 22.0 * v))
		var rm: Dictionary = _rail_mats[side]
		(rm["geo"] as Node3D).visible = v > 0.01
		(rm["mat"] as StandardMaterial3D).albedo_color = Color(1.0, lerpf(0.45, 0.8, v), lerpf(0.12, 0.5, v), clampf(v * v * 1.2 * pulse, 0.0, 1.0))
		for l in (_rail_lights[side] as Array):
			(l as OmniLight3D).light_energy = 2.6 * v * pulse
		(_rail_arcs[side] as CPUParticles3D).emitting = v > 0.25 and _train_state != 0
	match _train_state:
		0:
			if not _fight_on():
				return
			_train_clock -= delta
			if _train_clock > 0.0:
				return
			# Mostly the side Space Nomad is on.
			var near := 0 if player.global_position.x < 0.0 else 1
			_train_side = near if randf() < 0.65 else 1 - near
			_train_state = 1
			_train_t = 0.0
			_play("rumble", 2.0)
		1:
			_train_t += delta
			if _train_t >= live_rail_warn_time:
				_train_state = 2
				_train_z = z0 - total * 0.5 - 6.0
				_train_hit = false
				_train_pierced = 0
				_wagon.position = Vector3(-5.5 if _train_side == 0 else 5.5, 0.0, _train_z)
				_wagon.visible = true
				_set_wagon_fx(true)
				_play("whistle", 0.0, 0.7)
		2:
			var tx := -5.5 if _train_side == 0 else 5.5
			_train_z += train_speed * delta
			_wagon.position = Vector3(tx, _deck_y(Vector3(tx, 0.0, _train_z)), _train_z)
			var front := _train_z + total * 0.5
			if _train_pierced == 0 and front >= z0:
				_train_pierced = 1
				_burst(Vector3(tx, 1.8, z0 + 0.6), "spark", 70, 14.0)
				_burst(Vector3(tx, 1.8, z0 + 0.8), "steam", 24, 7.0, 3.0)
				_play("boom", 0.0, 1.3)
				_kick(0.1)
			elif _train_pierced == 1 and front >= z1:
				_train_pierced = 2
				_burst(Vector3(tx, 1.8, z1 - 0.6), "spark", 70, 14.0)
				_burst(Vector3(tx, 1.8, z1 - 0.8), "smoke", 20, 6.0)
			if not _train_hit and player != null and not PlayerHealth.is_dead and not active:
				var p := player.global_position
				if absf(p.x - tx) < train_lane_half_width and p.y < 2.4 and absf(p.z - _train_z) < total * 0.5 + train_speed * delta:
					_train_hit = true
					var out := 1.0 if p.x >= tx else -1.0
					if absf(tx + out * 3.0) > hw - 2.0:
						out = -out # toward the middle of the shed, not into the wall
					if _hurt_player(train_damage_fraction, Vector3(out * train_knockback, 3.5, train_speed * 0.2)):
						_kick(0.22)
						_burst(p + Vector3(0.0, 1.0, 0.0), "spark", 30, 8.0)
			if _train_z - total * 0.5 > z1 + 4.0:
				_train_state = 0
				_wagon.visible = false
				_set_wagon_fx(false)
				_train_clock = maxf(train_interval_phase2 if phase2 else train_interval, 2.0) * randf_range(0.8, 1.2)
