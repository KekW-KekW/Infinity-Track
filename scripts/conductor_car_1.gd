extends Node3D
## Conductor Boss Car (conductor_car_1), element FIRE. Soot-black engine-yard train car: scorched steel walls, rail tracks down the
## deck, amber/cyan neon, drifting steam, active train_car_wobble, and a locked EXIT bulkhead at the far end.
## One boss, THE CONDUCTOR ENGINE (conductor_boss.gd, tagged Fire): an original hovering runaway locomotive. Each boss attack deals
## boss_attack_damage_fraction of the player's max health, multiplied by Elements (Fire > Earth: x1.5 while the player's element is
## Earth). Water weapons deal 1.5x to it through Elements.blade_hit. Defeating it hides the boss bar, crashes it, drops
## conductor_boss_chip_min..max Data Chips and unlocks EXIT. Room-entry banner comes from the Elements autoload (car_elements).
## Contains one hidden chest (hidden_chest.gd). Same laser light blade as the other cars.
## Optional boss model: assets/enemies/conductor_engine*.glb (placeholder shapes are used when absent).

const CheatState := preload("res://scripts/cheats.gd")
const BladeSfx := preload("res://scripts/blade_sfx.gd")
const BladeWall := preload("res://scripts/blade_wall.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const HealthHUDScript := preload("res://scripts/health_hud.gd")
const DataChips := preload("res://scripts/data_chips.gd")
const BossScript := preload("res://scripts/conductor_boss.gd")
const HiddenChest := preload("res://scripts/hidden_chest.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"

const CORRIDOR_HALF_WIDTH := 6.5
const Z_MIN := -27.7
const Z_MAX := 17.6
const WALL_H := 7.0
const EXIT_Z := -25.0
const SLASH_HALF_ANGLE_DEG := 70.0
const CYAN := Color(0.22, 1.95, 2.35)
const MAGENTA := Color(2.35, 0.32, 1.85)
const AMBER := Color(2.4, 1.1, 0.25)

@export_group("Boss")
@export var conductor_boss_max_hp: float = 40.0
@export_enum("Fire", "Water", "Earth") var conductor_boss_element: String = "Fire"
## Glacial Slide speed in m/s (player sprints at about 10).
@export var conductor_charge_speed: float = 16.0
## Blizzard Slam shockwave / danger ring radius in metres.
@export var conductor_whistle_radius: float = 6.0
## Fraction of the player's max health removed by each main boss attack (before the element multiplier).
@export_range(0.01, 1.0, 0.01) var boss_attack_damage_fraction: float = 0.2
@export var boss_move_speed: float = 3.0
@export var boss_charge_time: float = 1.3
## Attack charge / wind-up speed multiplier (1.5 = charges take 1/1.5 as long).
@export var charge_speed_multiplier: float = 1.5
@export var boss_scale: float = 2.6
## Hover height of the engine above the deck in metres.
@export var boss_hover_height: float = 1.0
@export var boss_model_yaw_degrees: float = 0.0
@export_group("Rewards")
@export var conductor_boss_chip_min: int = 25
@export var conductor_boss_chip_max: int = 40
@export_group("Laser Light Blade")
@export var blade_attack_cooldown: float = 0.45
@export var blade_damage: float = 1.0
@export var blade_reach: float = 2.4
@export var blade_hit_delay: float = 0.14
@export_range(0.0, 2.0, 0.01) var slash_sound_volume: float = 0.8
@export_range(0.0, 2.0, 0.01) var hit_marker_volume: float = 0.9
@export_range(0.0, 0.5, 0.01) var slash_pitch_variation: float = 0.12
@export var blade_anim_speed: float = 1.0
@export var blade_anim_names: PackedStringArray = PackedStringArray(["sword_regular_a", "sword_regular_b"])
@export_group("Flow")
@export var hub_scene_path: String = "res://scenes/hub.tscn"
## Car entered from the unlocked EXIT (RunManager overrides this). Empty returns to the hub station.
@export var next_level_scene: String = ""
@export var exit_transition_delay: float = 0.65
@export var player_start: Vector3 = Vector3(0.0, 0.05, 14.0)

var player: CharacterBody3D
var project_font: Font
var arc_shader: Shader
var boss: Node3D
var exit_locked: bool = true
var is_exiting: bool = false
var next_slash_time_msec: int = 0
var combo_index: int = 0
var exit_trigger: Area3D
var exit_blocker: StaticBody3D
var exit_sub_label: Label3D
var exit_doors: Array[Node3D] = []
var hud: CanvasLayer
var prompt_label: Label
var banner_label: Label
var hit_label: Label
var entry_flash: ColorRect
var boss_bar_fill: ColorRect
var boss_bar_trail: ColorRect
var boss_bar_box: Control
var complete_label: Label
var hit_tween: Tween
var banner_tween: Tween

func _ready() -> void:
	BladeSfx.configure(slash_sound_volume, hit_marker_volume, slash_pitch_variation)
	player = get_node_or_null("Player") as CharacterBody3D
	if ResourceLoader.exists(FONT_PATH):
		project_font = load(FONT_PATH) as Font
	arc_shader = _make_arc_shader()
	_build_environment()
	_build_world()
	_build_exit()
	_build_hud()
	var health_hud: CanvasLayer = HealthHUDScript.new()
	health_hud.name = "HealthHUD"
	add_child(health_hud)
	if player != null:
		player.global_position = player_start
		player.set("jump_enabled", true)
		if player.has_method("set_controls_enabled"):
			player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	_spawn_boss()
	create_tween().tween_property(boss_bar_box, "modulate:a", 1.0, 0.8).set_delay(0.6)
	_set_prompt("LEFT CLICK TO SLASH // DEFEAT " + CheatState.display_name("THE CONDUCTOR ENGINE"))
	entry_flash.color = Color(0.06, 0.02, 0.01, 1.0)
	create_tween().tween_property(entry_flash, "color:a", 0.0, 0.8)

# ---------------------------------------------------------------- world

func _std(col: Color, rough: float = 0.6, metal: float = 0.3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _neon(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	return m

func _add_box(parent: Node, pos: Vector3, size: Vector3, mat: Material, solid: bool) -> Node3D:
	var holder: Node3D
	if solid:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		sb.add_child(cs)
		holder = sb
	else:
		holder = Node3D.new()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if solid else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	holder.position = pos
	parent.add_child(holder)
	return holder

func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.05, 0.03, 0.04)
	sky_mat.sky_horizon_color = Color(0.3, 0.14, 0.08)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.5, 0.35)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_bloom = 0.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.5, 0.28, 0.2)
	env.fog_density = 0.008
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-60.0, 30.0, 0.0)
	key.light_color = Color(1.0, 0.8, 0.6)
	key.light_energy = 0.6
	key.shadow_enabled = true
	add_child(key)
	for z in [10.0, -2.0, -14.0]:
		var l := OmniLight3D.new()
		l.light_color = Color(0.4, 0.85, 1.0) if z == -2.0 else Color(1.0, 0.55, 0.2)
		l.light_energy = 1.6
		l.omni_range = 14.0
		l.position = Vector3(0.0, 5.5, z)
		add_child(l)

func _build_world() -> void:
	var root := Node3D.new()
	root.name = "ConductorCarWorld"
	add_child(root)
	var wall_mat := _std(Color(0.2, 0.2, 0.24), 0.45, 0.7)
	var ice_mat := _std(Color(0.35, 0.18, 0.1), 0.5, 0.6) # rusty plating zones
	var deck_mat := _std(Color(0.1, 0.1, 0.13), 0.5, 0.6)
	var snow_mat := _std(Color(0.25, 0.2, 0.18), 0.9, 0.2) # coal heaps

	# Deck: dark steel base with rusty plating zones, coal heaps and two rail tracks running the length of the car.
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var gmi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(64.0, 64.0)
	gmi.mesh = pm
	gmi.material_override = deck_mat
	ground.add_child(gmi)
	var gcs := CollisionShape3D.new()
	var gshape := BoxShape3D.new()
	gshape.size = Vector3(64.0, 0.4, 64.0)
	gcs.shape = gshape
	gcs.position = Vector3(0.0, -0.2, 0.0)
	ground.add_child(gcs)
	root.add_child(ground)
	for z in [10.0, -3.0, -16.0]:
		_add_box(root, Vector3(0.0, 0.01, z), Vector3(CORRIDOR_HALF_WIDTH * 1.6, 0.02, 7.0), ice_mat, false) # plating zone
	for d in [Vector3(-5.2, 0.12, 12.0), Vector3(4.9, 0.14, 2.0), Vector3(-4.6, 0.12, -9.0), Vector3(5.1, 0.16, -18.0), Vector3(-5.4, 0.14, -21.5)]:
		_add_box(root, d, Vector3(2.2, 0.24, 3.2), snow_mat, false) # coal heaps along the walls (decor)

	var length := Z_MAX - Z_MIN
	var zc := (Z_MAX + Z_MIN) * 0.5
	for side in [-1.0, 1.0]:
		var s: float = side
		_add_box(root, Vector3(s * (CORRIDOR_HALF_WIDTH + 0.15), WALL_H * 0.5, zc), Vector3(0.3, WALL_H, length), wall_mat, true)
		_add_box(root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.03), 0.4, zc), Vector3(0.05, 0.08, length), _neon(AMBER * 0.8), false)
		_add_box(root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.03), 4.6, zc), Vector3(0.05, 0.08, length), _neon(MAGENTA * 0.8), false)
		for z in [-22.0, -12.0, -2.0, 8.0, 15.0]: # riveted scorched ribs
			_add_box(root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.12), WALL_H * 0.5, z), Vector3(0.25, WALL_H, 0.5), _std(Color(0.3, 0.2, 0.18), 0.4, 0.7), false)
	_add_box(root, Vector3(0.0, WALL_H * 0.5, Z_MAX + 0.15), Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, WALL_H, 0.3), wall_mat, true)
	_add_box(root, Vector3(0.0, WALL_H * 0.5, Z_MIN - 0.15), Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, WALL_H, 0.3), wall_mat, true)
	_add_box(root, Vector3(0.0, WALL_H + 0.15, zc), Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, 0.3, length + 0.6), wall_mat, false)
	# Rail tracks down the deck (decor) with sleepers.
	var rail_mat := _std(Color(0.45, 0.45, 0.5), 0.3, 0.9)
	for rx in [-1.3, 1.3]:
		_add_box(root, Vector3(rx, 0.06, zc), Vector3(0.14, 0.12, length - 1.0), rail_mat, false)
	for sz in range(int(Z_MIN) + 2, int(Z_MAX) - 1, 2):
		_add_box(root, Vector3(0.0, 0.03, float(sz)), Vector3(3.2, 0.06, 0.3), _std(Color(0.2, 0.12, 0.08), 0.9, 0.0), false)
	# Hanging lamps and pipes along the ceiling (decor).
	for i in 8:
		_add_box(root, Vector3(0.0, WALL_H - 0.2, Z_MIN + 2.0 + float(i) * 5.4), Vector3(CORRIDOR_HALF_WIDTH * 1.6, 0.12, 0.12), _std(Color(0.2, 0.2, 0.24), 0.4, 0.8), false)
		_add_box(root, Vector3(0.0, WALL_H - 0.35, Z_MIN + 2.0 + float(i) * 5.4), Vector3(0.7, 0.1, 0.25), _neon(AMBER * 0.7), false)
	# Drifting steam.
	var snow := CPUParticles3D.new()
	snow.amount = 80
	snow.lifetime = 5.0
	snow.preprocess = 5.0
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(CORRIDOR_HALF_WIDTH, 0.1, length * 0.5)
	snow.position = Vector3(0.0, 0.2, zc)
	snow.direction = Vector3(0.0, 1.0, 0.0)
	snow.spread = 10.0
	snow.initial_velocity_min = 0.3
	snow.initial_velocity_max = 0.8
	snow.gravity = Vector3.ZERO
	var qm := QuadMesh.new()
	qm.size = Vector2(0.5, 0.5)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(1.0, 0.85, 0.75, 0.12)
	qm.material = sm
	snow.mesh = qm
	root.add_child(snow)
	HiddenChest.spawn(self, Vector3(-5.2, 0.0, -20.0), 0.6, Rect2(-CORRIDOR_HALF_WIDTH + 1.5, Z_MIN + 3.0, (CORRIDOR_HALF_WIDTH - 1.5) * 2.0, (Z_MAX - 4.0) - (Z_MIN + 3.0))) # one hidden chest, random spot

# ---------------------------------------------------------------- exit

func _build_exit() -> void:
	var ex := Node3D.new()
	ex.name = "ExitBulkhead"
	ex.position = Vector3(0.0, 0.0, EXIT_Z + 1.2)
	add_child(ex)
	var metal := _std(Color(0.35, 0.45, 0.58), 0.4, 0.7)
	_add_box(ex, Vector3(-2.35, 2.0, 0.0), Vector3(0.4, 4.0, 0.5), metal, false)
	_add_box(ex, Vector3(2.35, 2.0, 0.0), Vector3(0.4, 4.0, 0.5), metal, false)
	_add_box(ex, Vector3(0.0, 4.12, 0.0), Vector3(5.1, 0.34, 0.54), metal, false)
	for sx in [-1.0, 1.0]: # two bulkhead door halves that slide apart when unlocked
		var half := _add_box(ex, Vector3(sx * 0.95, 1.95, 0.0), Vector3(1.9, 3.9, 0.3), _std(Color(0.5, 0.62, 0.74), 0.3, 0.7), false)
		_add_box(half, Vector3(-sx * 0.6, 0.0, 0.17), Vector3(0.1, 3.4, 0.05), _neon(MAGENTA * 0.8), false)
		exit_doors.append(half)
	var title := Label3D.new()
	title.position = Vector3(0.0, 4.95, 0.12)
	title.pixel_size = 0.0062
	title.modulate = Color(1.9, 0.6, 1.7)
	title.outline_modulate = Color(0.35, 0.15, 0.6)
	title.text = "EXIT"
	title.font_size = 124
	title.outline_size = 14
	if project_font != null:
		title.font = project_font
	ex.add_child(title)
	exit_sub_label = Label3D.new()
	exit_sub_label.position = Vector3(0.0, 4.3, 0.2)
	exit_sub_label.pixel_size = 0.0042
	exit_sub_label.modulate = Color(0.32, 1.85, 2.25)
	exit_sub_label.text = "LOCKED // BOSS"
	exit_sub_label.font_size = 44
	if project_font != null:
		exit_sub_label.font = project_font
	ex.add_child(exit_sub_label)
	exit_trigger = Area3D.new()
	exit_trigger.position = Vector3(0.0, 1.9, EXIT_Z + 1.2)
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(3.6, 3.8, 2.2)
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = StaticBody3D.new()
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(4.6, 4.2, 0.6)
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = Vector3(0.0, 2.1, EXIT_Z + 2.4)
	add_child(exit_blocker)

func _unlock_exit() -> void:
	exit_locked = false
	if exit_blocker != null:
		exit_blocker.queue_free()
		exit_blocker = null
	for i in exit_doors.size():
		var d := exit_doors[i]
		var dir := -1.0 if d.position.x < 0.0 else 1.0
		create_tween().tween_property(d, "position:x", d.position.x + dir * 1.7, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if exit_sub_label != null:
		exit_sub_label.text = "NEXT CAR" if _resolve_next_level_path() != "" else "RETURN TO STATION"
	_set_prompt("WALK INTO THE EXIT")
	_show_banner("EXIT UNLOCKED")

# ---------------------------------------------------------------- boss

func _spawn_boss() -> void:
	boss = BossScript.new()
	boss.name = "enemy_conductor_engine"
	boss.set("player", player)
	boss.set("enemy_element", conductor_boss_element)
	boss.set("max_hp", conductor_boss_max_hp)
	boss.set("move_speed", boss_move_speed)
	boss.set("charge_time", boss_charge_time / maxf(charge_speed_multiplier, 0.1))
	boss.set("charge_speed", conductor_charge_speed)
	boss.set("whistle_radius", conductor_whistle_radius)
	boss.set("model_scale", boss_scale)
	boss.set("hover_height", boss_hover_height)
	boss.set("model_yaw_deg", boss_model_yaw_degrees)
	boss.set("bounds_x", CORRIDOR_HALF_WIDTH - 0.8)
	boss.position = Vector3(0.0, 0.0, -20.0)
	add_child(boss)
	boss.connect("defeated", _on_boss_defeated)
	boss.connect("hit_player", _on_boss_hit_player)
	boss.connect("hp_changed", _on_boss_hp_changed)
	boss.connect("attack_started", _on_boss_attack_started)
	BossMusic.play()

func _on_boss_hp_changed(hp: float, max_hp: float) -> void:
	var f := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	if boss_bar_fill != null:
		boss_bar_fill.anchor_right = f
	if boss_bar_trail != null:
		var tw := create_tween()
		tw.tween_interval(0.25)
		tw.tween_property(boss_bar_trail, "anchor_right", f, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _on_boss_attack_started(attack_name: String) -> void:
	if CheatState.show_attack_hints(): # boss attack captions: tutorial only unless the ATTACK HINTS cheat is on
		_set_prompt("%s // DODGE: SHIFT-SPRINT OR JUMP" % attack_name)

func _on_boss_hit_player(_src: Node3D, fraction: float) -> void:
	if is_exiting or player == null or PlayerHealth.is_dead:
		return
	# Fire attacks deal the element multiplier against the player's element (Fire > Earth = 1.5x).
	var mult := Elements.get_multiplier(conductor_boss_element, Elements.starting_weapon_element)
	var dmg := PlayerHealth.max_health * boss_attack_damage_fraction * fraction * mult
	if not PlayerHealth.damage(dmg):
		return
	_show_banner("HIT // -%d HP" % int(round(dmg)))
	var away := player.global_position - boss.global_position
	away.y = 0.0
	if away.length_squared() > 0.0001:
		player.velocity += away.normalized() * 7.0
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)

func _on_boss_defeated(b: Node3D) -> void:
	BossMusic.stop()
	_show_banner(CheatState.display_name("CONDUCTOR ENGINE") + " DEFEATED")
	if boss_bar_box != null:
		boss_bar_box.visible = false
	_spawn_chip_reward(b.global_position + Vector3(0.0, 1.0, 0.0))
	_unlock_exit()

func _spawn_chip_reward(origin: Vector3) -> void:
	var lo := mini(conductor_boss_chip_min, conductor_boss_chip_max)
	var hi := maxi(conductor_boss_chip_min, conductor_boss_chip_max)
	var count := randi_range(lo, hi)
	for i in count:
		var chip := Node3D.new()
		chip.set_script(load(DataChips.PICKUP_SCRIPT_PATH))
		chip.set("magnet_radius", DataChips.chip_magnet_radius)
		chip.set("is_magenta", i % 2 == 1)
		add_child(chip)
		var ang := randf() * TAU
		chip.global_position = origin + Vector3(cos(ang) * 0.3, 0.1, sin(ang) * 0.3)
		chip.set("burst_velocity", Vector3(cos(ang) * randf_range(1.2, 3.8), randf_range(2.4, 4.6), sin(ang) * randf_range(1.2, 3.8)))

# ---------------------------------------------------------------- HUD

func _style_label(l: Label, size: int, col: Color, outline: Color) -> void:
	if project_font != null:
		l.add_theme_font_override("font", project_font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", outline)
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _make_label(top: float, bottom: float, size: int, col: Color, outline: Color, preset: int) -> Label:
	var l := Label.new()
	l.set_anchors_preset(preset)
	l.offset_left = -520.0
	l.offset_right = 520.0
	l.offset_top = top
	l.offset_bottom = bottom
	_style_label(l, size, col, outline)
	hud.add_child(l)
	return l

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.name = "ConductorHUD"
	hud.layer = 6
	add_child(hud)
	entry_flash = ColorRect.new()
	entry_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	entry_flash.color = Color(0, 0, 0, 0)
	entry_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(entry_flash)
	# Boss bar: wide, top centre, clear of the top-right AGE / DATA CHIPS counters.
	boss_bar_box = Control.new()
	boss_bar_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_bar_box.offset_left = -240.0
	boss_bar_box.offset_right = 240.0
	boss_bar_box.offset_top = 22.0
	boss_bar_box.offset_bottom = 96.0
	boss_bar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_box.modulate.a = 0.0
	hud.add_child(boss_bar_box)
	var name_l := Label.new()
	name_l.text = CheatState.display_name("CONDUCTOR ENGINE")
	name_l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	name_l.offset_bottom = 38.0
	_style_label(name_l, 30, Color(1.0, 0.82, 0.55), Color(0.35, 0.1, 0.02))
	boss_bar_box.add_child(name_l)
	var frame := ColorRect.new()
	frame.color = Color(1.0, 0.65, 0.3, 0.9)
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_top = 42.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_box.add_child(frame)
	var back := ColorRect.new()
	back.color = Color(0.08, 0.03, 0.02, 0.95)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.offset_top = 45.0
	back.offset_left = 3.0
	back.offset_right = -3.0
	back.offset_bottom = -3.0
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_box.add_child(back)
	boss_bar_trail = ColorRect.new()
	boss_bar_trail.color = Color(1.0, 0.95, 0.8, 0.9)
	boss_bar_trail.anchor_right = 1.0
	boss_bar_trail.anchor_bottom = 1.0
	boss_bar_trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(boss_bar_trail)
	boss_bar_fill = ColorRect.new()
	boss_bar_fill.color = Color(1.0, 0.4, 0.1)
	boss_bar_fill.anchor_right = 1.0
	boss_bar_fill.anchor_bottom = 1.0
	boss_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(boss_bar_fill)
	prompt_label = _make_label(-230.0, -170.0, 26, Color(1.0, 0.75, 0.4), Color(0.12, 0.05, 0.02), Control.PRESET_CENTER_BOTTOM)
	banner_label = _make_label(-180.0, -120.0, 38, Color(1.0, 0.85, 0.6), Color(0.25, 0.1, 0.05), Control.PRESET_CENTER)
	banner_label.modulate.a = 0.0
	hit_label = _make_label(-80.0, -30.0, 34, Color(1.0, 0.85, 0.4), Color(0.2, 0.05, 0.0), Control.PRESET_CENTER)
	hit_label.text = "HIT"
	hit_label.offset_left = -100.0
	hit_label.offset_right = 100.0
	hit_label.modulate.a = 0.0
	complete_label = _make_label(-36.0, 36.0, 34, Color(0.9, 1.0, 0.95), Color(0.24, 0.94, 1.0), Control.PRESET_CENTER)
	complete_label.text = "AREA COMPLETE // RETURNING TO STATION" if _resolve_next_level_path() == "" else "AREA COMPLETE // NEXT CAR"
	complete_label.visible = false

func _set_prompt(text: String) -> void:
	prompt_label.text = text

func _show_banner(text: String) -> void:
	banner_label.text = text
	if banner_tween != null and banner_tween.is_valid():
		banner_tween.kill()
	banner_label.modulate.a = 1.0
	banner_tween = create_tween()
	banner_tween.tween_interval(1.6)
	banner_tween.tween_property(banner_label, "modulate:a", 0.0, 0.5)

# ---------------------------------------------------------------- exit flow

func _process(_delta: float) -> void:
	if player == null or is_exiting or exit_locked or PlayerHealth.is_dead:
		return
	if exit_trigger != null and exit_trigger.overlaps_body(player):
		_complete_car()

func _complete_car() -> void:
	is_exiting = true
	complete_label.visible = true
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	if _resolve_next_level_path() == "":
		Engine.set_meta("infinity_train_return_to_hub", true)
	entry_flash.color = Color(1.0, 0.9, 0.75, 0.0)
	var tw := create_tween()
	tw.tween_property(entry_flash, "color:a", 1.0, maxf(exit_transition_delay, 0.15))
	tw.tween_callback(_go_next)

func _resolve_next_level_path() -> String:
	var n := next_level_scene.strip_edges()
	if n == "":
		return ""
	if not n.begins_with("res://"):
		n = "res://scenes/%s%s" % [n, "" if n.ends_with(".tscn") else ".tscn"]
	return n if ResourceLoader.exists(n) else ""

func _go_next() -> void:
	var p := _resolve_next_level_path()
	if p != "":
		SkyrimLoadingViewer.change_scene(p) # 3D loading viewer while the next car loads
	else:
		_return_to_hub_station()

func _return_to_hub_station() -> void:
	if hub_scene_path != "" and ResourceLoader.exists(hub_scene_path):
		get_tree().change_scene_to_file(hub_scene_path)

# ---------------------------------------------------------------- Laser Light Blade

func _make_arc_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform float progress = 0.0;
uniform float dir = 1.0;
uniform vec3 tint = vec3(1.0, 0.55, 0.28);
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.x, -p.y);
	float head = dir * mix(-1.45, 1.45, progress);
	float t = (head - a) * dir;
	float mask = step(0.0, t) * (1.0 - smoothstep(0.0, 1.2, t));
	float ring = smoothstep(0.52, 0.64, r) * (1.0 - smoothstep(0.84, 0.97, r));
	float alpha = ring * mask * (1.0 - progress * progress);
	ALBEDO = tint * 2.6; // blend_mix keeps the element color readable on bright floors too
	ALPHA = clamp(alpha, 0.0, 1.0);
}
"""
	return sh

func _unhandled_input(event: InputEvent) -> void:
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	var slash_button := MOUSE_BUTTON_RIGHT if click_scheme else MOUSE_BUTTON_LEFT
	if event is InputEventMouseButton and event.pressed and event.button_index == slash_button:
		_try_slash()

func _try_slash() -> void:
	if player == null or is_exiting:
		return
	if not bool(player.get("controls_enabled")) or bool(player.get("is_sitting")) or bool(player.get("inventory_open")):
		return
	if str(player.get("equipped_weapon_id")) == "":
		return
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	if DisplayServer.get_name() != "headless" and not click_scheme and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var now := Time.get_ticks_msec()
	if now < next_slash_time_msec:
		return
	next_slash_time_msec = now + int(maxf(blade_attack_cooldown, 0.05) * 1000.0)
	player.call("face_camera_forward")
	var spd := maxf(blade_anim_speed, 0.05)
	if blade_anim_names.size() > 0:
		player.call("play_action_clip", StringName(blade_anim_names[combo_index % blade_anim_names.size()]), spd)
	combo_index += 1
	BladeSfx.play_slash(self)
	_spawn_slash_arc(float(player.get("slash_direction")))
	get_tree().create_timer(maxf(blade_hit_delay, 0.0) / spd).timeout.connect(_resolve_slash_hits)

func _resolve_slash_hits() -> void:
	if player == null or not is_inside_tree():
		return
	var facing: Vector3 = player.call("get_facing_direction")
	var origin := player.global_position + Vector3(0.0, 1.0, 0.0)
	var cos_limit := cos(deg_to_rad(SLASH_HALF_ANGLE_DEG))
	var hit_any := false
	for n in get_tree().get_nodes_in_group("blade_target"):
		var t := n as Node3D
		if t == null or not bool(t.get("alive")):
			continue
		var to: Vector3 = (t.call("get_hit_center") as Vector3) - origin
		if absf(to.y) > 1.8:
			continue
		var flat := Vector3(to.x, 0.0, to.z)
		var dist := flat.length()
		if dist - 0.4 > blade_reach:
			continue
		if dist > 0.9 and flat.normalized().dot(facing) < cos_limit:
			continue
		if BladeWall.blocked(self, player, origin, t): # a wall between you and it: the blade cannot reach
			continue
		Elements.blade_hit(t, blade_damage)
		hit_any = true
	if not hit_any and BladeWall.try_bounce(self, player, origin, facing, blade_reach): # swung into a wall: it bounces off
		next_slash_time_msec = maxi(next_slash_time_msec, Time.get_ticks_msec() + int(BladeWall.bounce_lockout * 1000.0))
	if hit_any:
		BladeSfx.play_hit_marker(self)
		if hit_tween != null and hit_tween.is_valid():
			hit_tween.kill()
		hit_label.modulate.a = 1.0
		hit_tween = create_tween()
		hit_tween.tween_property(hit_label, "modulate:a", 0.0, 0.3).set_delay(0.1)

func _spawn_slash_arc(dir_sign: float) -> void:
	var facing: Vector3 = player.call("get_facing_direction")
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.global_position = player.global_position + Vector3(0.0, 1.0, 0.0) + facing * 0.35
	pivot.rotation.y = atan2(-facing.x, -facing.z)
	pivot.rotation.z = float(player.call("get_slash_arc_roll"))
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(4.4, 4.4)
	var mat := ShaderMaterial.new()
	mat.shader = arc_shader
	mat.set_shader_parameter("dir", dir_sign)
	mat.set_shader_parameter("tint", Elements.slash_tint())
	mat.set_shader_parameter("progress", 0.0)
	qm.material = mat
	mi.mesh = qm
	mi.rotation.x = -PI * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi)
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("progress", v), 0.0, 1.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN) # keeps pace with the blade
	tw.tween_callback(pivot.queue_free)
