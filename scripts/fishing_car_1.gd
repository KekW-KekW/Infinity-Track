extends "res://scripts/car_base.gd"
## Fishing Car (fishing_car_1): a flooded, vaulted train hangar under an open night sky. The player starts on a wooden
## fishing dock with a rod already cast. After a quiet wait (fishing_phase_min..max seconds) something takes the bait:
## the Techno-Angler (techno_angler_boss.gd) bursts out of the water, still hooked on the line, and the fight is fought
## on the water surface (an invisible walk plane at the waterline). Killing it drops Data Chips and one totem from its
## own set and unlocks the EXIT.
##
## Built from: fishing_hangar_builder.gd (arena, sky, water), flooded_hangar_dock_mood.gd (dock, lantern, rod),
## fishing_water_fx.gd (ripples, splashes), techno_angler_model.gd + techno_angler_boss.gd (the fish).

const Hangar := preload("res://scripts/fishing_hangar_builder.gd")
const DockMood := preload("res://scripts/flooded_hangar_dock_mood.gd")
const WaterFx := preload("res://scripts/fishing_water_fx.gd")
const GraphicsPass := preload("res://scripts/fishing_graphics.gd")
const BossScript := preload("res://scripts/techno_angler_boss.gd")
const MeshKit := preload("res://scripts/biodome_mesh.gd")
const CYAN := Color(0.3, 0.95, 1.0)
const MAGENTA := Color(1.0, 0.25, 0.85)
const OCEAN_SOUND := "res://songs/ocean sound.mp3"

enum Phase { CALM, CUTSCENE, FIGHT, WON }

@export_group("Calm Fishing Phase")
## The bite comes after a random wait between these two (seconds). It keeps counting when the player leaves the dock.
@export var fishing_phase_min: float = 30.0
@export var fishing_phase_max: float = 60.0
## The last seconds before the bite: lantern turns cold, the bobber twitches, the rod tip dips, the water glows.
@export var bite_warning_seconds: float = 8.0
@export var eruption_cutscene_seconds: float = 3.5
@export var lantern_calm_color: Color = Color(1.0, 0.66, 0.3)
@export var lantern_bite_color: Color = Color(0.35, 0.95, 1.0)
## Optional curve for the amber-to-cyan shift (x = how far into the warning, y = mix). Empty = a smooth ease.
@export var lantern_color_shift_curve: Curve
## Where the bobber floats (and where the boss comes up).
@export var bobber_position: Vector3 = Vector3(1.4, 0.0, 0.6)
@export var wildlife_interval_min: float = 1.6
@export var wildlife_interval_max: float = 4.5
@export var firefly_count: int = 46
@export var calm_ambience_db: float = -17.0
## How far the calm ambience drops during the bite warning (dB).
@export var bite_ambience_duck_db: float = -18.0
@export var boss_name_text: String = "TECHNO-ANGLER"
@export var boss_subtitle_text: String = "THE ONE THAT TOOK THE BAIT"

@export_group("Water Walk")
## On: the player walks, sprints and rolls on the water surface. Off: the flood is a wading-depth floor.
@export var water_walk_enabled: bool = true
@export var footstep_ripple_size: float = 1.0
@export var footstep_stride: float = 1.15
@export var roll_splash_size: float = 2.2
@export var land_splash_size: float = 2.6
## The hangar walls push back gently before the hard wall is reached.
@export var soft_wall_margin: float = 1.6
@export var soft_wall_push: float = 9.0

@export_group("Techno-Angler")
## The design's HP figure. Blade hits in this game deal about 1, so it is converted: real HP = boss_hp * boss_hp_scale
## (1800 * 0.03 = 54, in line with the other bosses), and the global 1.5x enemy HP multiplier is applied on top.
@export var boss_hp: float = 1800.0
@export var boss_hp_scale: float = 0.03
@export var boss_scale: float = 1.0
@export var boss_chip_reward_min: int = 45
@export var boss_chip_reward_max: int = 60
## Totems dropped on the kill, from the Techno-Angler's own set (both names are kept; the larger wins).
@export var boss_relics_per_kill: int = 1
@export var relic_drop_count: int = 1
@export var track_lock_lead: float = 0.45
@export var enrage_hp_threshold: float = 0.5
@export var show_exact_target_markers: bool = false
@export var telegraph_effect_intensity: float = 1.0
@export var windup_charge_duration_multiplier: float = 1.0
@export var lure_snag_range: float = 14.0
@export var lure_snag_pull_distance: float = 4.0
@export var lure_snag_damage: float = 8.0
@export var breach_wake_speed: float = 9.0
@export var breach_damage: float = 18.0
@export var breach_foam_wall_radius: float = 3.5
@export var jaw_snap_damage: float = 16.0
@export var jaw_drag_impulse: float = 11.0
@export var vent_pulse_ring_count: int = 4
@export var vent_pulse_ring_speed: float = 6.5
@export var vent_pulse_damage: float = 12.0
@export var rod_reel_hp_threshold: float = 0.25
@export var rod_reel_pull_speed: float = 16.0
@export var tail_whip_damage: float = 24.0
@export var tail_whip_knockback: float = 14.0
@export var lure_weak_point_damage_multiplier: float = 2.0
@export var lure_stagger_seconds: float = 1.5
## Storm tint (cyan / magenta) blended over the calm moonlight: during phase 1, and at full in phase 2.
@export var storm_level_fight: float = 0.65
@export var storm_level_enraged: float = 1.0

## Exports above with the same name on the boss are pushed into it by name.
const BOSS_VARS: PackedStringArray = ["boss_scale", "track_lock_lead", "enrage_hp_threshold", "show_exact_target_markers",
	"telegraph_effect_intensity", "windup_charge_duration_multiplier", "lure_snag_range", "lure_snag_pull_distance",
	"lure_snag_damage", "breach_wake_speed", "breach_damage", "breach_foam_wall_radius", "jaw_snap_damage", "jaw_drag_impulse",
	"vent_pulse_ring_count", "vent_pulse_ring_speed", "vent_pulse_damage", "rod_reel_hp_threshold", "rod_reel_pull_speed",
	"tail_whip_damage", "tail_whip_knockback", "lure_weak_point_damage_multiplier", "lure_stagger_seconds"]

@export_group("Graphics Pass")
@export var graphics_pass_enabled: bool = true
## 0 off, 1 low, 2 medium, 3 high.
@export_range(0, 3) var graphics_quality_tier: int = 2
@export var volumetric_fog_density: float = 0.012
@export var god_ray_strength: float = 0.6
@export var color_grade_strength: float = 0.7
@export var foliage_density: float = 1.0
@export var ambient_particle_amount: float = 1.0
@export var enemy_rim_strength: float = 0.5

var hangar: RefCounted
var dock: Node3D
var water_fx: Node3D
var boss: Node3D
var boss_bar: Control
var phase: Phase = Phase.CALM

var _fish_time: float = 40.0
var _fish_t: float = 0.0
var _warn: float = 0.0
var _bobber: Node3D
var _bobber_at: Vector3
var _bobber_pull: float = 0.0
var _line: MeshInstance3D
var _line_mesh: ImmediateMesh
var _line_mat: StandardMaterial3D
var _strand_mesh: ImmediateMesh
var _wild_t: float = 2.0
var _fish_mesh: ArrayMesh
var _jumpers: Array = [] # {node, from, to, t, dur, h}
var _storm: float = 0.0
var _storm_sent: float = -1.0
var _storm_to: float = 0.0
var _cut_t: float = 0.0
var _cut_step: int = 0
var _cut_cam: Camera3D
var _bars: Array[ColorRect] = []
var _name_card: Control
var _boss_fill: ColorRect
var _boss_trail: ColorRect
var _boss_flash: ColorRect
var _boss_hp_f: float = 1.0
var _shake_tween: Tween
var _ambience: AudioStreamPlayer
var _thunder: AudioStreamPlayer
var _was_floor: bool = true
var _was_rolling: bool = false
var _step_from: Vector3
var _rewarded: bool = false

func _init_theme() -> void:
	car_title = "FISHING CAR"
	car_display_name = "FISHING CAR"
	car_element = "Water"
	accent = Color(0.3, 1.7, 2.1)
	sky_top = Color(0.01, 0.02, 0.06)
	sky_horizon = Color(0.05, 0.1, 0.18)
	fog_color = Color(0.07, 0.15, 0.2)
	fog_density = 0.008
	light_color = Color(0.62, 0.76, 1.0)
	light_energy = 0.5
	ambient_energy = 1.0
	has_ceiling = false
	player_start = Vector3(0.0, 0.62, 14.5)

func _counter_text() -> String:
	return "EXIT LOCKED // SOMETHING IS ON THE LINE" if phase != Phase.CALM else "EXIT LOCKED // THE LINE IS STILL OUT"

func _start_prompt() -> String:
	return ""

# ---------------------------------------------------------------- world

func _build_world() -> void:
	var we: WorldEnvironment = null
	var key: DirectionalLight3D = null
	for c in get_children():
		if c is WorldEnvironment:
			we = c
		elif c is DirectionalLight3D:
			key = c
	hangar = Hangar.new()
	hangar.set("water_walk", water_walk_enabled)
	hangar.call("build", world_root, we, key)
	dock = DockMood.new()
	dock.name = "FishingDock"
	dock.set("lantern_calm_color", lantern_calm_color)
	dock.set("lantern_bite_color", lantern_bite_color)
	dock.position = Vector3(0.0, 0.0, Hangar.BANK_Z)
	world_root.add_child(dock)
	water_fx = WaterFx.new()
	water_fx.name = "WaterFx"
	world_root.add_child(water_fx)
	_bobber_at = Vector3(bobber_position.x, 0.0, bobber_position.z)
	_build_bobber()
	_build_line()
	_build_fireflies()
	_fish_mesh = _make_fish_mesh()
	mobs_total = 1 # the catch
	_fish_time = randf_range(minf(fishing_phase_min, fishing_phase_max), maxf(fishing_phase_min, fishing_phase_max))

func _post_build() -> void:
	_build_boss_bar()
	_build_cutscene_ui()
	_spawn_boss()
	GraphicsPass.apply(self, hangar, boss)
	_step_from = player.global_position if player != null else Vector3.ZERO
	if ResourceLoader.exists(OCEAN_SOUND):
		_ambience = AudioStreamPlayer.new()
		_ambience.name = "CalmAmbience"
		_ambience.stream = load(OCEAN_SOUND)
		_ambience.volume_db = calm_ambience_db
		_ambience.bus = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
		add_child(_ambience)
		_ambience.finished.connect(_ambience.play)
		_ambience.play()
	_thunder = AudioStreamPlayer.new()
	_thunder.name = "BiteThunder"
	_thunder.stream = _make_thunder()
	_thunder.volume_db = 2.0
	_thunder.bus = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
	add_child(_thunder)

func _hidden_chest_pos() -> Vector3:
	return Vector3(-9.5, Hangar.BANK_Y, 21.6)

func _spawn_hidden_chest() -> void:
	HiddenChest.spawn(self, _hidden_chest_pos(), 0.6, Rect2(-14.0, 20.4, 28.0, 2.6))

func _spawn_boss() -> void:
	boss = BossScript.new()
	boss.name = "TechnoAngler"
	for v in BOSS_VARS:
		boss.set(v, get(v))
	boss.set("max_hp", maxf(boss_hp * boss_hp_scale, 1.0))
	boss.set("relic_drop_count", maxi(boss_relics_per_kill, relic_drop_count))
	boss.set("player", player)
	boss.set("water_fx", water_fx)
	boss.set("islands", hangar.get("islands"))
	boss.set("underglow", Callable(self, "_boss_underglow"))
	boss.set("bounds", Rect2(-13.5, -58.0, 27.0, 57.0)) # stays clear of the dock
	add_child(boss)
	boss.global_position = _bobber_at
	enemies.append(boss)
	boss.connect("hit_player", _on_boss_hit_player)
	boss.connect("impact", _shake)
	boss.connect("hp_changed", _on_boss_hp_changed)
	boss.connect("attack_started", _on_boss_attack_started)
	boss.connect("enraged_started", _on_boss_enraged)
	boss.connect("defeated", _on_boss_defeated)
	boss.connect("sunk", _on_boss_sunk)

func _boss_underglow(at: Vector3, strength: float, radius: float) -> void:
	hangar.call("set_underglow", at, strength, radius)

func _build_bobber() -> void:
	_bobber = Node3D.new()
	_bobber.name = "Bobber"
	world_root.add_child(_bobber)
	_bobber.position = _bobber_at
	var red: Array = []
	Hangar.lathe_into(red, [Vector2(0.0, 0.17), Vector2(0.05, 0.16), Vector2(0.085, 0.11), Vector2(0.095, 0.05), Vector2(0.09, 0.0)], 14, Transform3D.IDENTITY)
	var white: Array = []
	Hangar.lathe_into(white, [Vector2(0.09, 0.0), Vector2(0.085, -0.05), Vector2(0.06, -0.11), Vector2(0.02, -0.15), Vector2(0.0, -0.16)], 14, Transform3D.IDENTITY)
	var stem: Array = []
	Hangar.lathe_into(stem, [Vector2(0.0, 0.42), Vector2(0.008, 0.41), Vector2(0.008, 0.17), Vector2(0.016, 0.17), Vector2(0.016, 0.15)], 6, Transform3D.IDENTITY)
	Hangar.lathe_into(stem, [Vector2(0.097, 0.012), Vector2(0.102, 0.0), Vector2(0.097, -0.012)], 14, Transform3D.IDENTITY)
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.85, 0.12, 0.1)
	rm.roughness = 0.35
	rm.emission_enabled = true
	rm.emission = Color(0.9, 0.15, 0.1)
	rm.emission_energy_multiplier = 0.25
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.92, 0.92, 0.86)
	wm.roughness = 0.4
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.1, 0.1, 0.11)
	sm.metallic = 0.4
	sm.roughness = 0.5
	for pair in [[red, rm], [white, wm], [stem, sm]]:
		var mi := MeshInstance3D.new()
		mi.mesh = MeshKit.commit(pair[0], pair[1])
		_bobber.add_child(mi)

func _build_line() -> void:
	_line_mesh = ImmediateMesh.new()
	_line = MeshInstance3D.new()
	_line.name = "FishingLine"
	_line.mesh = _line_mesh
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_line_mat = StandardMaterial3D.new()
	_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_mat.vertex_color_use_as_albedo = true
	_line_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_line.material_override = _line_mat
	world_root.add_child(_line)
	_strand_mesh = ImmediateMesh.new()
	var s := MeshInstance3D.new()
	s.name = "ReelStrand"
	s.mesh = _strand_mesh
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := _line_mat.duplicate() as StandardMaterial3D
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	s.material_override = m
	world_root.add_child(s)

func _build_fireflies() -> void:
	if firefly_count <= 0:
		return
	var spots: Array = [[Vector3(0.0, 1.6, 13.0), Vector3(5.0, 1.2, 6.0)]]
	for isl in hangar.get("islands"):
		spots.append([(isl[0] as Vector3) + Vector3(0, 1.8, 0), Vector3(float(isl[1]) + 1.0, 1.4, float(isl[1]) + 1.0)])
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.07)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 32
	gt.height = 32
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.vertex_color_use_as_albedo = true
	fm.albedo_texture = gt
	fm.albedo_color = Color(0.85, 1.0, 0.45)
	q.material = fm
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.5, 0.8, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.25), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	for sp in spots:
		var p := CPUParticles3D.new()
		p.name = "Fireflies"
		p.amount = maxi(firefly_count / spots.size(), 4)
		p.lifetime = 6.0
		p.preprocess = 6.0
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = sp[1]
		p.direction = Vector3.UP
		p.spread = 180.0
		p.gravity = Vector3.ZERO
		p.initial_velocity_min = 0.08
		p.initial_velocity_max = 0.35
		p.tangential_accel_min = -0.3
		p.tangential_accel_max = 0.3
		p.scale_amount_min = 0.7
		p.scale_amount_max = 1.5
		p.color_ramp = ramp
		p.mesh = q
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world_root.add_child(p)
		p.position = sp[0]

## A small silver fish for the jumps: a lofted spindle body with a forked tail and a dorsal fin.
func _make_fish_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var secs := [[-0.17, 0.0, 0.0], [-0.14, 0.018, 0.026], [-0.07, 0.03, 0.05], [0.02, 0.028, 0.046], [0.1, 0.014, 0.026], [0.15, 0.005, 0.012]]
	var sides := 8
	for i in secs.size() - 1:
		for k in sides:
			var a0 := TAU * k / sides
			var a1 := TAU * (k + 1) / sides
			var s0: Array = secs[i]
			var s1: Array = secs[i + 1]
			var q := [Vector3(cos(a0) * s0[1], sin(a0) * s0[2], s0[0]), Vector3(cos(a1) * s0[1], sin(a1) * s0[2], s0[0]),
				Vector3(cos(a1) * s1[1], sin(a1) * s1[2], s1[0]), Vector3(cos(a0) * s1[1], sin(a0) * s1[2], s1[0])]
			for v in [0, 1, 2, 0, 2, 3]:
				var p: Vector3 = q[v]
				st.set_color(Color(0.55, 0.62, 0.7).lerp(Color(0.92, 0.95, 1.0), clampf(0.5 - p.y * 14.0, 0.0, 1.0)))
				st.add_vertex(p)
	for tri in [[Vector3(0, 0, 0.14), Vector3(0, 0.07, 0.24), Vector3(0, 0.0, 0.2)], [Vector3(0, 0, 0.14), Vector3(0, 0.0, 0.2), Vector3(0, -0.07, 0.24)],
			[Vector3(0, 0.045, -0.04), Vector3(0, 0.085, 0.04), Vector3(0, 0.04, 0.06)]]:
		for v in tri:
			st.set_color(Color(0.45, 0.6, 0.7))
			st.add_vertex(v)
	st.generate_normals()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.metallic = 0.5
	m.roughness = 0.3
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(m)
	return st.commit()

## A low rolling boom for the bite, made in code (no file needed).
func _make_thunder() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 2.4)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var env := exp(-t * 1.7) * minf(t * 60.0, 1.0)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.035)
		var s := (sin(TAU * (46.0 - t * 9.0) * t) * 0.6 + sin(TAU * 31.0 * t) * 0.35 + lp * 1.6) * env
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

# ---------------------------------------------------------------- HUD

func _build_boss_bar() -> void:
	boss_bar = Control.new()
	boss_bar.name = "BossBar"
	boss_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_bar.offset_left = -300.0
	boss_bar.offset_right = 300.0
	boss_bar.offset_top = -60.0
	boss_bar.offset_bottom = 2.0
	boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar.modulate.a = 0.0
	boss_bar.visible = false
	hud.add_child(boss_bar)
	var title := Label.new()
	title.text = boss_name_text
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_bottom = 34.0
	_style_label(title, 28, Color(0.55, 1.0, 1.0), Color(0.03, 0.1, 0.12))
	boss_bar.add_child(title)
	var frame := _bar_rect(boss_bar, Color(0.02, 0.03, 0.035, 0.95))
	frame.offset_top = 37.0
	var rim := _bar_rect(frame, Color(0.55, 0.36, 0.16))
	_inset(rim)
	var back := _bar_rect(rim, Color(0.04, 0.045, 0.05))
	_inset(back)
	_boss_trail = _bar_rect(back, Color(1.0, 0.9, 0.72))
	_boss_fill = _bar_rect(back, Color(0.1, 0.72, 0.8))
	var shine := _bar_rect(_boss_fill, Color(0.55, 1.0, 1.0, 0.45))
	shine.anchor_bottom = 0.35
	_boss_flash = _bar_rect(back, Color(1.0, 1.0, 1.0, 0.0))
	for k in range(1, 4):
		var tick := _bar_rect(back, Color(0.02, 0.03, 0.035, 0.8))
		tick.anchor_left = k * 0.25
		tick.anchor_right = k * 0.25
		tick.offset_left = -1.0
		tick.offset_right = 1.0

func _inset(r: ColorRect) -> void:
	r.offset_left = 2.0
	r.offset_right = -2.0
	r.offset_top = 2.0
	r.offset_bottom = -2.0

func _bar_rect(parent: Control, col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r

func _build_cutscene_ui() -> void:
	for top in [true, false]:
		var b := ColorRect.new()
		b.color = Color(0, 0, 0, 1)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		b.offset_top = 0.0 if top else 0.0
		b.offset_bottom = 0.0
		b.set_meta("top", top)
		hud.add_child(b)
		_bars.append(b)
	_name_card = Control.new()
	_name_card.name = "BossNameCard"
	_name_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_name_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_card.modulate.a = 0.0
	hud.add_child(_name_card)
	var nm := Label.new()
	nm.text = boss_name_text
	nm.set_anchors_preset(Control.PRESET_CENTER)
	nm.offset_left = -600.0
	nm.offset_right = 600.0
	nm.offset_top = 96.0
	nm.offset_bottom = 176.0
	_style_label(nm, 64, Color(0.7, 1.0, 1.0), Color(0.02, 0.08, 0.12))
	_name_card.add_child(nm)
	var rule := ColorRect.new()
	rule.color = Color(0.4, 0.95, 1.0, 0.8)
	rule.set_anchors_preset(Control.PRESET_CENTER)
	rule.offset_left = -230.0
	rule.offset_right = 230.0
	rule.offset_top = 180.0
	rule.offset_bottom = 182.0
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_card.add_child(rule)
	var sub := Label.new()
	sub.text = boss_subtitle_text
	sub.set_anchors_preset(Control.PRESET_CENTER)
	sub.offset_left = -600.0
	sub.offset_right = 600.0
	sub.offset_top = 188.0
	sub.offset_bottom = 226.0
	_style_label(sub, 24, Color(1.0, 0.6, 0.95), Color(0.1, 0.02, 0.1))
	_name_card.add_child(sub)

func _letterbox(on: bool, dur: float = 0.35) -> void:
	for b in _bars:
		var h := 86.0 if on else 0.0
		var tw := create_tween()
		if bool(b.get_meta("top")):
			tw.tween_property(b, "offset_bottom", h, dur)
		else:
			tw.tween_property(b, "offset_top", -h, dur)

# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	super._process(delta)
	# things that must keep moving even while the player is dead or leaving
	_update_line(delta)
	_step_jumpers(delta)
	_storm = move_toward(_storm, _storm_to, delta * 0.7)
	# the storm state only touches shader/env parameters when it changes; the flicker only runs while a storm is up
	if _storm != _storm_sent:
		_storm_sent = _storm
		hangar.call("set_storm", _storm)
	if _storm > 0.0:
		hangar.call("storm_pulse", _storm, pulse_time)

func _process_car(delta: float) -> void:
	match phase:
		Phase.CALM:
			_calm_tick(delta)
		Phase.CUTSCENE:
			_cutscene_tick(delta)
		Phase.FIGHT:
			if boss != null and is_instance_valid(boss):
				dock.call("aim_rod", boss.call("mouth_global"), delta)
				dock.call("set_rod_bend", float(boss.get("line_tension")) * 0.9)
		Phase.WON:
			dock.call("set_rod_bend", 0.0)
	_water_walk_tick(delta)

func _warn_mix(f: float) -> float:
	f = clampf(f, 0.0, 1.0)
	if lantern_color_shift_curve != null:
		return clampf(lantern_color_shift_curve.sample(f), 0.0, 1.0)
	return f * f * (3.0 - 2.0 * f)

func _calm_tick(delta: float) -> void:
	_fish_t += delta
	var left := _fish_time - _fish_t
	_warn = _warn_mix(1.0 - left / maxf(bite_warning_seconds, 0.01)) if left < bite_warning_seconds else 0.0
	dock.call("set_lantern_mix", _warn)
	dock.call("aim_rod", _bobber_at, delta)
	# the bobber rides the ripples; near the bite it twitches and the rod tip dips with it
	var twitch := 0.0
	if _warn > 0.0:
		var beat := fmod(pulse_time * (1.2 + _warn * 2.2), 1.0)
		twitch = _warn * maxf(0.0, 1.0 - beat * 4.0)
		if beat < delta * (1.2 + _warn * 2.2) * 1.5:
			water_fx.call("ring", _bobber_at, 0.5 + _warn * 0.9, 0.9, CYAN, 0.7 + _warn, 0.12)
	_bobber_pull = twitch
	_bobber.position = _bobber_at + Vector3(0, 0.02 * sin(pulse_time * 1.7) - twitch * 0.13, 0)
	_bobber.rotation = Vector3(0.1 * sin(pulse_time * 1.1) + twitch * 0.3, 0, 0.08 * sin(pulse_time * 0.9))
	dock.call("set_rod_bend", twitch * 0.35)
	hangar.call("set_underglow", _bobber_at + Vector3(0, 0, -1.5), _warn * 0.85, 4.5)
	if _ambience != null:
		_ambience.volume_db = calm_ambience_db + bite_ambience_duck_db * _warn
	_wildlife_tick(delta)
	if left <= 0.0:
		_start_bite()

func _wildlife_tick(delta: float) -> void:
	_wild_t -= delta
	if _wild_t > 0.0:
		return
	_wild_t = randf_range(wildlife_interval_min, wildlife_interval_max) * (1.0 + _warn * 2.0) # it goes quiet before the bite
	var at := Vector3(randf_range(-14.0, 14.0), 0.0, randf_range(-48.0, 5.0))
	at = hangar.call("clear_of_islands", at, 1.5)
	if absf(at.x) < 3.2 and at.z > 6.0:
		at.x = 4.5 * signf(at.x + 0.01)
	if randf() < 0.4:
		_jump_fish(at)
	else:
		water_fx.call("ring", at, randf_range(0.5, 1.1), randf_range(1.2, 2.0), Color(0.6, 0.85, 1.0), 0.6, 0.1)

func _jump_fish(at: Vector3) -> void:
	var a := randf() * TAU
	var span := randf_range(0.9, 1.8)
	var n := MeshInstance3D.new()
	n.mesh = _fish_mesh
	n.scale = Vector3.ONE * randf_range(1.1, 1.9)
	world_root.add_child(n)
	var to := at + Vector3(cos(a), 0.0, sin(a)) * span
	_jumpers.append({"node": n, "from": at, "to": to, "t": 0.0, "dur": randf_range(0.55, 0.8), "h": randf_range(0.5, 1.0)})
	water_fx.call("step_splash", at, 1.0, Color(0.6, 0.9, 1.0))

func _step_jumpers(delta: float) -> void:
	for i in range(_jumpers.size() - 1, -1, -1):
		var j: Dictionary = _jumpers[i]
		j["t"] = float(j["t"]) + delta
		var f := float(j["t"]) / float(j["dur"])
		var n: Node3D = j["node"]
		if f >= 1.0:
			water_fx.call("step_splash", j["to"], 1.2, Color(0.6, 0.9, 1.0))
			n.queue_free()
			_jumpers.remove_at(i)
			continue
		var from: Vector3 = j["from"]
		var to: Vector3 = j["to"]
		var p := from.lerp(to, f)
		p.y = sin(f * PI) * float(j["h"])
		var dirv := (to - from).normalized()
		n.position = p
		var vel := (dirv + Vector3(0, cos(f * PI) * float(j["h"]) * 2.2, 0)).normalized()
		n.look_at_from_position(p, p - vel, Vector3.UP) # the mesh's nose is on -Z... tail on +Z
		n.rotate_object_local(Vector3.FORWARD, f * 2.0)

# ---------------------------------------------------------------- the bite

func _start_bite() -> void:
	phase = Phase.CUTSCENE
	_cut_t = 0.0
	_cut_step = 0
	_update_counter()
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	player.velocity = Vector3.ZERO
	_letterbox(true)
	if health_hud != null:
		health_hud.visible = false
	_cut_cam = Camera3D.new()
	_cut_cam.name = "BiteCam"
	_cut_cam.fov = 58.0
	add_child(_cut_cam)
	_cut_cam.global_position = Vector3(-3.6, 2.5, 13.6)
	_cut_cam.look_at(_bobber_at + Vector3(0.6, 1.2, 0.0), Vector3.UP)
	_cut_cam.make_current()
	dock.call("set_lantern_mix", 1.0)
	dock.call("set_rod_bend", 1.0)
	water_fx.call("ring", _bobber_at, 2.2, 0.6, CYAN, 2.0, 0.1)
	water_fx.call("droplets", _bobber_at, 14, 3.0)
	if _ambience != null:
		create_tween().tween_property(_ambience, "volume_db", -60.0, 0.5)

func _cutscene_tick(delta: float) -> void:
	_cut_t += delta
	var total := maxf(eruption_cutscene_seconds, 1.6)
	var strike := minf(0.95, total * 0.3) # the rod is bent double, the line sings, then the water blows
	dock.call("set_rod_bend", 1.0)
	if _cut_step == 0:
		var f := clampf(_cut_t / strike, 0.0, 1.0)
		_bobber_pull = 1.0
		_bobber.position = _bobber_at + Vector3(0, -0.25 - f * 0.6, 0)
		dock.call("aim_rod", _bobber_at, delta)
		hangar.call("set_underglow", _bobber_at, 0.9 + f * 1.6, lerpf(4.5, 2.5, f))
		if _cut_t >= strike:
			_cut_step = 1
			_bobber.visible = false
			_storm_to = storm_level_fight
			_storm = maxf(_storm, 0.35)
			_thunder.play()
			water_fx.call("column", _bobber_at, 2.8, 6.0, 1.3)
			boss.call("erupt", _bobber_at, maxf(total - strike - 0.35, 1.0))
			hangar.call("set_underglow", _bobber_at, 0.0, 3.0)
	else:
		# the camera rides up with the leap
		var m: Vector3 = boss.call("mouth_global")
		var want := m.lerp(boss.global_position + Vector3(0, 2.2, 0), 0.5)
		var cur := -_cut_cam.global_transform.basis.z
		var to := (want - _cut_cam.global_position).normalized()
		_cut_cam.look_at(_cut_cam.global_position + cur.lerp(to, clampf(delta * 5.0, 0.0, 1.0)), Vector3.UP)
		_cut_cam.global_position = _cut_cam.global_position.lerp(Vector3(-4.6, 3.1, 15.2), clampf(delta * 1.2, 0.0, 1.0))
		dock.call("aim_rod", m, delta)
		if _cut_step == 1 and _cut_t >= strike + (total - strike) * 0.42:
			_cut_step = 2
			var tw := create_tween()
			tw.tween_property(_name_card, "modulate:a", 1.0, 0.35)
			tw.tween_interval(maxf(total - _cut_t - 0.5, 0.6) + 1.2)
			tw.tween_property(_name_card, "modulate:a", 0.0, 0.7)
		if _cut_t >= total:
			_end_bite()

func _end_bite() -> void:
	phase = Phase.FIGHT
	_letterbox(false, 0.5)
	if _cut_cam != null:
		_cut_cam.queue_free()
		_cut_cam = null
	var cam := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if cam != null:
		cam.make_current()
	if health_hud != null:
		health_hud.visible = true
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	BossMusic.play()
	boss_bar.visible = true
	var tw := create_tween().set_parallel(true)
	tw.tween_property(boss_bar, "modulate:a", 1.0, 0.6)
	tw.tween_property(boss_bar, "offset_top", 12.0, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(boss_bar, "offset_bottom", 74.0, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	create_tween().tween_property(counter_label, "position:y", 78.0, 0.5)

# ---------------------------------------------------------------- the rod line

## Rod tip to the bobber, later to the Techno-Angler's mouth: sags when slack, straight and glowing when taut.
func _update_line(_delta: float) -> void:
	if _line_mesh == null or dock == null:
		return
	_line_mesh.clear_surfaces()
	_strand_mesh.clear_surfaces()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var a: Vector3 = dock.call("rod_tip_global")
	var b := _bobber.global_position + Vector3(0, 0.15, 0)
	var tension := 0.25 + _bobber_pull * 0.75
	var glow := 0.0
	var fighting := boss != null and is_instance_valid(boss) and (phase == Phase.FIGHT or (phase == Phase.CUTSCENE and _cut_step > 0))
	if fighting and bool(boss.get("alive")) or (phase == Phase.WON and boss != null and is_instance_valid(boss) and boss.is_processing()):
		b = boss.call("mouth_global")
		tension = float(boss.get("line_tension"))
		glow = float(boss.get("line_glow"))
	elif phase == Phase.WON:
		tension = 0.1
	var span := a.distance_to(b)
	var sag := (1.0 - clampf(tension, 0.0, 1.0)) * minf(span * 0.22, 3.2)
	_ribbon(_line_mesh, a, b, sag, 0.018 + glow * 0.03, Color(0.82, 0.9, 0.95, 0.75).lerp(Color(0.6, 1.0, 1.0, 1.0), glow), cam, true)
	if fighting and float(boss.get("reel_pull")) > 0.01:
		_ribbon(_strand_mesh, boss.call("mouth_global"), player.global_position + Vector3(0, 1.0, 0), 0.0, 0.05, Color(0.5, 1.0, 1.0, 1.0), cam, false)

func _ribbon(im: ImmediateMesh, a: Vector3, b: Vector3, sag: float, width: float, col: Color, cam: Camera3D, dip: bool) -> void:
	var n := 20
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in n + 1:
		var f := float(i) / n
		var p := a.lerp(b, f)
		p.y -= sin(f * PI) * sag
		if dip:
			p.y = maxf(p.y, minf(b.y, -0.05)) # a slack line lies on the water instead of hanging through it
		var view := (cam.global_position - p).normalized()
		var side := (b - a).cross(view).normalized() * width * clampf(0.12 + 0.05 * cam.global_position.distance_to(p), 0.2, 1.6)
		im.surface_set_color(col)
		im.surface_add_vertex(p - side)
		im.surface_set_color(col)
		im.surface_add_vertex(p + side)
	im.surface_end()

# ---------------------------------------------------------------- water walk

func _on_water(p: Vector3) -> bool:
	return water_walk_enabled and p.y < 0.2

func _water_walk_tick(delta: float) -> void:
	var p := player.global_position
	var on_floor := player.is_on_floor()
	var rolling := bool(player.get("is_rolling"))
	if _on_water(p):
		if on_floor and not _was_floor:
			water_fx.call("step_splash", p, land_splash_size * footstep_ripple_size)
			_step_from = p
		elif rolling and not _was_rolling:
			water_fx.call("step_splash", p, roll_splash_size * footstep_ripple_size)
			_step_from = p
		elif on_floor and Vector2(p.x - _step_from.x, p.z - _step_from.z).length() >= footstep_stride * (1.6 if rolling else 1.0):
			water_fx.call("step_splash", p, (1.5 if rolling else 1.0) * footstep_ripple_size)
			_step_from = p
	else:
		_step_from = p
	_was_floor = on_floor
	_was_rolling = rolling
	# soft barrier in front of the hangar walls
	var lim_x: float = Hangar.HW - 1.0
	var over := absf(p.x) - (lim_x - soft_wall_margin)
	if over > 0.0:
		player.velocity.x -= signf(p.x) * soft_wall_push * clampf(over / soft_wall_margin, 0.0, 1.0) * delta * 6.0
	var over_z := (Hangar.ZF + 1.6 + soft_wall_margin) - p.z
	if over_z > 0.0 and absf(p.x) > 4.6:
		player.velocity.z += soft_wall_push * clampf(over_z / soft_wall_margin, 0.0, 1.0) * delta * 6.0

# ---------------------------------------------------------------- boss events

func _on_boss_hit_player(src: Node3D, damage: float) -> void:
	if is_exiting or player == null or PlayerHealth.is_dead:
		return
	var dmg := damage * Elements.get_multiplier(car_element, Elements.starting_weapon_element)
	if not PlayerHealth.damage(dmg):
		return
	_show_banner("HIT // -%d HP" % int(round(dmg)))
	var away := player.global_position - src.global_position
	away.y = 0.0
	var kb := float(src.get("last_hit_knockback")) if src.get("last_hit_knockback") != null else 6.0
	if away.length_squared() > 0.0001 and kb > 0.0:
		player.velocity += away.normalized() * kb
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)
	water_fx.call("step_splash", player.global_position, 2.0)

func _on_boss_attack_started(attack: String) -> void:
	if _HelperCheats.show_attack_hints(): # boss attack captions: tutorial only unless the ATTACK HINTS cheat is on
		_set_prompt("%s // ROLL CLEAR" % attack if attack != "REACTOR VENT" else "REACTOR VENT // JUMP OR ROLL THE RINGS")

func _on_boss_hp_changed(hp: float, max_hp: float) -> void:
	if _boss_fill == null:
		return
	var f := clampf(hp / maxf(max_hp, 0.01), 0.0, 1.0)
	_boss_fill.anchor_right = f
	if f < _boss_hp_f:
		_boss_flash.color.a = 0.6
		create_tween().tween_property(_boss_flash, "color:a", 0.0, 0.2)
		var tw := create_tween()
		tw.tween_interval(0.25)
		tw.tween_property(_boss_trail, "anchor_right", f, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_boss_trail.anchor_right = f
	_boss_hp_f = f

func _on_boss_enraged() -> void:
	_storm_to = storm_level_enraged
	_boss_fill.color = Color(0.85, 0.25, 0.8)
	_thunder.pitch_scale = 1.25
	_thunder.play()

func _on_boss_defeated(_b: Node3D) -> void:
	if _rewarded:
		return
	_rewarded = true
	phase = Phase.WON
	BossMusic.stop()
	_storm_to = 0.0
	mobs_defeated += 1
	var n := randi_range(mini(boss_chip_reward_min, boss_chip_reward_max), maxi(boss_chip_reward_min, boss_chip_reward_max))
	var at: Vector3 = boss.call("get_hit_center")
	_spawn_chip_burst(Vector3(at.x, 1.2, at.z), n)
	create_tween().tween_property(boss_bar, "modulate:a", 0.0, 1.2)
	_show_banner("%s LANDED" % boss_name_text)
	_update_counter()
	_try_unlock()
	if _ambience != null:
		_ambience.play()
		create_tween().tween_property(_ambience, "volume_db", calm_ambience_db, 4.0)

## It is gone: the bobber pops back up where it went down and the lantern warms again.
func _on_boss_sunk() -> void:
	_bobber_at = Vector3(boss.global_position.x, 0.0, boss.global_position.z)
	_bobber.position = _bobber_at
	_bobber.rotation = Vector3.ZERO
	_bobber.visible = true
	_bobber_pull = 0.0
	water_fx.call("ring", _bobber_at, 1.2, 1.2, CYAN, 1.0, 0.1)
	create_tween().tween_method(func(v: float) -> void: dock.call("set_lantern_mix", v), 1.0, 0.0, 3.0)

## Shakes only the camera's lens offset, so it adds to the train wobble instead of fighting it.
func _shake(strength: float, seconds: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	_shake_tween = create_tween()
	_shake_tween.tween_method(func(left: float) -> void:
		if not is_instance_valid(cam):
			return
		var t := Time.get_ticks_msec() * 0.001
		cam.h_offset = sin(t * 61.0) * strength * left * left
		cam.v_offset = sin(t * 47.0 + 1.3) * strength * left * left, 1.0, 0.0, maxf(seconds, 0.05))

func _exit_tree() -> void:
	if phase == Phase.FIGHT:
		BossMusic.stop(0.0)
