extends Node3D
## Shared base for the five "extra" train cars (casino_car_1, island_car_1, ikea_car_1, asylum_car_1, mario_car_1).
## It reuses the same systems the Cyber-Hive / Mirror / Treasure cars use, so each car script only describes its own theme:
##   - HealthHUD (health, OVER CHARGE bar: sprint / blade / swim / roll costs, DATA CHIPS counter, death flow)
##   - Laser Light Blade (slash arc + BladeSfx + hit marker, damage through Elements.blade_hit for the 1.5x element triangle)
##   - DataChips drops (enemies call DataChips.on_enemy_defeated), TrainCarWobble (node in each .tscn)
##   - Elements autoload shows the room-entry banner (car name + element) by itself for every car scene
##   - EXIT portal that stays locked until the car's goal is met (clear every enemy, or a casino round)
## Subclasses override: _init_theme(), _build_world(), _post_build(), _start_prompt(), _counter_text(), _process_car().
## Missing models fall back to code-built placeholders (see each car/enemy script for the optional .glb paths).

const BladeSfx := preload("res://scripts/blade_sfx.gd")
const BladeWall := preload("res://scripts/blade_wall.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const PlayerOvercharge := preload("res://scripts/player_overcharge.gd")
const HealthHUDScript := preload("res://scripts/health_hud.gd")
const DataChips := preload("res://scripts/data_chips.gd")
const HiddenChest := preload("res://scripts/hidden_chest.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"

## Floor doubled in length and width (original: half-width 6.5, z -27.7..17.6, exit at -25).
const CORRIDOR_HALF_WIDTH := 13.0
const Z_MIN := -73.0
const Z_MAX := 17.6
const WALL_H := 7.0
const EXIT_Z := -70.3
const SLASH_HALF_ANGLE_DEG := 70.0
## Layout scale vs. the original car: spots written for the old floor are mapped with _pv() / _pz().
const LAYOUT_SCALE := 2.0
const _HelperCheats := preload("res://scripts/cheats.gd")

@export_group("Helper Text")
## Objective / hint lines at the bottom of the screen ("CLEAR EVERY THREAT TO OPEN THE EXIT", "KEEP STRIKING") and the
## "do this" parts of the top counter. Off = hidden; only prompts a car marks as necessary (_set_key_prompt) still show.
## The ATTACK HINTS cheat also turns them back on.
@export var show_helper_prompts: bool = false
@export_group("Exit Banners")
## AREA COMPLETE // NEXT CAR centre text on exit. Off by default.
@export var show_area_complete_text: bool = false
## EXIT LOCKED // ... only shows when the player walks up to the locked exit, then fades away.
@export var exit_locked_text_hold: float = 1.2
@export var exit_locked_text_fade: float = 0.6
## EXIT UNLOCKED shows this long (the banner and the top counter), then fades away.
@export var exit_unlocked_text_hold: float = 0.5
@export var exit_unlocked_text_fade: float = 0.4
## How close to the locked exit door the player has to be (front distance, side half-width) to count as trying to leave.
@export var exit_attempt_distance: float = 1.6
@export var exit_attempt_half_width: float = 2.6
@export_group("Car")
## Dominant element shown in the room-entry banner ("None" = no element in the banner).
@export_enum("None", "Fire", "Water", "Earth", "Frozen", "Poison") var car_element: String = "None"
## Name shown in the room-entry banner.
@export var car_display_name: String = ""
@export_group("Laser Light Blade")
@export var blade_attack_cooldown: float = 0.65 # Dec 16: tier 1 speed (was 0.45)
@export var blade_damage: float = 1.0
@export var blade_reach: float = 2.76 # Dec 22: +15% (was 2.4)
@export var blade_hit_delay: float = 0.14
@export_range(0.0, 2.0, 0.01) var slash_sound_volume: float = 0.8
@export_range(0.0, 2.0, 0.01) var hit_marker_volume: float = 0.9
@export_range(0.0, 0.5, 0.01) var slash_pitch_variation: float = 0.12
@export var blade_anim_speed: float = 1.0
@export var blade_anim_names: PackedStringArray = PackedStringArray(["sword_regular_a", "sword_regular_b"])
@export_group("Flow")
@export var hub_scene_path: String = "res://scenes/hub.tscn"
## Car entered from the unlocked EXIT. Bare name or full res:// path; RunManager overrides this during a run. Empty returns to the hub.
@export var next_level_scene: String = ""
@export var exit_transition_delay: float = 0.65
@export var player_start: Vector3 = Vector3(0.0, 0.05, 14.0)

# ---- theme (set in _init_theme) ----
var car_title: String = "CAR"
var accent: Color = Color(0.22, 1.95, 2.35)
var sky_top: Color = Color(0.1, 0.12, 0.2)
var sky_horizon: Color = Color(0.3, 0.35, 0.5)
var fog_color: Color = Color(0.2, 0.25, 0.35)
var fog_density: float = 0.01
var light_color: Color = Color(1.0, 1.0, 1.0)
var light_energy: float = 0.7
var ambient_energy: float = 0.7
var wall_color: Color = Color(0.3, 0.3, 0.35)
var floor_color: Color = Color(0.1, 0.1, 0.12)
var hit_text_color: Color = Color(1.0, 0.85, 0.4)
var has_ceiling: bool = true

var player: CharacterBody3D
var project_font: Font
var arc_shader: Shader
var enemies: Array[Node3D] = []
var mobs_total: int = 0
var mobs_defeated: int = 0
var exit_locked: bool = true
var is_exiting: bool = false
var next_slash_time_msec: int = 0
var combo_index: int = 0
var pulse_time: float = 0.0
var exit_trigger: Area3D
var exit_blocker: StaticBody3D
var exit_sub_label: Label3D
var health_hud: CanvasLayer
var hud: CanvasLayer
var counter_label: Label
var prompt_label: Label
var banner_label: Label
var hit_label: Label
var entry_flash: ColorRect
var complete_label: Label
var hit_tween: Tween
var banner_tween: Tween
var world_root: Node3D

# ---------------------------------------------------------------- virtuals

func _init_theme() -> void:
	pass

func _build_world() -> void:
	_build_shell(true)

func _post_build() -> void:
	pass

func _start_prompt() -> String:
	return "LEFT CLICK TO SLASH"

## Text of the top counter while EXIT is locked.
func _counter_text() -> String:
	return "EXIT LOCKED // THREATS LEFT %d" % _mobs_left()

func _process_car(_delta: float) -> void:
	pass

## Where this car's small hidden chest sits (override per car; default: back corner behind the far end).
func _hidden_chest_pos() -> Vector3:
	return Vector3(-CORRIDOR_HALF_WIDTH + 1.6, 0.0, Z_MIN + 1.5)

func _spawn_hidden_chest() -> void:
	HiddenChest.spawn(self, _hidden_chest_pos(), 0.6, Rect2(-CORRIDOR_HALF_WIDTH + 1.5, Z_MIN + 1.5, (CORRIDOR_HALF_WIDTH - 1.5) * 2.0, (Z_MAX - 1.5) - (Z_MIN + 1.5)))

func _after_player_hit(_source: Node3D) -> void:
	pass

# ---------------------------------------------------------------- lifecycle

func _ready() -> void:
	_init_theme()
	_register_banner()
	BladeSfx.configure(slash_sound_volume, hit_marker_volume, slash_pitch_variation)
	player = get_node_or_null("Player") as CharacterBody3D
	if ResourceLoader.exists(FONT_PATH):
		project_font = load(FONT_PATH) as Font
	arc_shader = _make_arc_shader()
	_build_environment()
	world_root = Node3D.new()
	world_root.name = "CarWorld"
	add_child(world_root)
	_build_world()
	_build_exit()
	_build_hud()
	health_hud = HealthHUDScript.new()
	health_hud.name = "HealthHUD"
	add_child(health_hud)
	if player != null:
		player.global_position = player_start
		player.set("jump_enabled", true)
		if player.has_method("set_controls_enabled"):
			player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	_post_build()
	_spawn_hidden_chest()
	_update_counter()
	_set_prompt(_start_prompt())
	entry_flash.color = Color(0.0, 0.0, 0.0, 1.0)
	create_tween().tween_property(entry_flash, "color:a", 0.0, 0.8)

## Tells the Elements autoload (room-entry banner) this car's name + element; no edit to elements.gd needed.
func _register_banner() -> void:
	var key := scene_file_path.get_file().get_basename()
	if key == "":
		return
	var el := get_node_or_null("/root/Elements")
	if el == null:
		return
	if car_display_name != "":
		var names = el.get("car_names")
		if names is Dictionary:
			names[key] = car_display_name
	var elements = el.get("car_elements")
	if elements is Dictionary:
		if car_element != "None" and car_element != "":
			elements[key] = car_element
		else:
			elements.erase(key)

func _process(delta: float) -> void:
	pulse_time += delta
	if player == null or is_exiting or PlayerHealth.is_dead:
		return
	_process_car(delta)
	if not exit_locked and exit_trigger != null and exit_trigger.overlaps_body(player):
		_complete_car()

## Maps a z written for the original (shorter) floor onto the doubled floor, anchored at the entrance end.
func _pz(z: float) -> float:
	return Z_MAX - (Z_MAX - z) * LAYOUT_SCALE

## Maps an original-layout position onto the doubled floor (x and z doubled, y kept).
func _pv(v: Vector3) -> Vector3:
	return Vector3(v.x * LAYOUT_SCALE, v.y, _pz(v.z))

## Walkable rectangle for enemy bounds (same wall margins as the original car).
func _enemy_bounds() -> Rect2:
	var hx := CORRIDOR_HALF_WIDTH - 0.9
	return Rect2(-hx, Z_MIN + 1.7, hx * 2.0, (Z_MAX - 0.6) - (Z_MIN + 1.7))

# ---------------------------------------------------------------- materials / boxes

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

func _glow(col: Color, base: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = base
	m.roughness = 0.5
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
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

## Cylinder with optional solid collider (axis = Y).
func _add_cyl(parent: Node, pos: Vector3, radius: float, height: float, mat: Material, solid: bool, top_radius: float = -1.0) -> Node3D:
	var holder: Node3D
	if solid:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		cs.shape = shape
		sb.add_child(cs)
		holder = sb
	else:
		holder = Node3D.new()
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius if top_radius < 0.0 else top_radius
	cm.bottom_radius = radius
	cm.height = height
	mi.mesh = cm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if solid else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	holder.position = pos
	parent.add_child(holder)
	return holder

func _add_sphere(parent: Node, pos: Vector3, radius: float, mat: Material, squash: float = 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0 * squash
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _add_label3d(parent: Node, text: String, pos: Vector3, col: Color, size: int, pixel: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.modulate = col
	l.font_size = size
	l.pixel_size = pixel
	l.outline_size = 10
	if project_font != null:
		l.font = project_font
	parent.add_child(l)
	return l

func _add_light(parent: Node, pos: Vector3, col: Color, energy: float, rng: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.position = pos
	parent.add_child(l)
	return l

# ---------------------------------------------------------------- environment / shell

func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = sky_top
	sky_mat.sky_horizon_color = sky_horizon
	sky_mat.ground_horizon_color = sky_horizon
	sky_mat.ground_bottom_color = sky_top * 0.5
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = ambient_energy
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = fog_color
	env.fog_density = fog_density
	env.glow_enabled = true
	env.glow_bloom = 0.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-60.0, 30.0, 0.0)
	key.light_color = light_color
	key.light_energy = light_energy
	key.shadow_enabled = true
	add_child(key)

func _build_ground(mat: Material) -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var gmi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(64.0, (Z_MAX - Z_MIN) + 28.0)
	gmi.mesh = pm
	gmi.material_override = mat
	ground.add_child(gmi)
	ground.position = Vector3(0.0, 0.0, (Z_MAX + Z_MIN) * 0.5)
	var gcs := CollisionShape3D.new()
	var gshape := BoxShape3D.new()
	gshape.size = Vector3(64.0, 0.4, (Z_MAX - Z_MIN) + 28.0)
	gcs.shape = gshape
	gcs.position = Vector3(0.0, -0.2, 0.0)
	ground.add_child(gcs)
	world_root.add_child(ground)

## Floor, side walls, end walls, ceiling and accent trim strips.
func _build_shell(with_ground: bool) -> void:
	var wall := _std(wall_color, 0.7, 0.2)
	if with_ground:
		_build_ground(_std(floor_color, 0.4, 0.3))
	var length := Z_MAX - Z_MIN
	var zc := (Z_MAX + Z_MIN) * 0.5
	var trim := _neon(accent * 0.9)
	for side in [-1.0, 1.0]:
		var s: float = side
		_add_box(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH + 0.15), WALL_H * 0.5, zc), Vector3(0.3, WALL_H, length), wall, true)
		_add_box(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.03), 0.4, zc), Vector3(0.05, 0.08, length), trim, false)
		_add_box(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.03), WALL_H - 0.4, zc), Vector3(0.05, 0.08, length), trim, false)
	_add_box(world_root, Vector3(0.0, WALL_H * 0.5, Z_MAX + 0.15), Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, WALL_H, 0.3), wall, true)
	_add_box(world_root, Vector3(0.0, WALL_H * 0.5, Z_MIN - 0.15), Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, WALL_H, 0.3), wall, true)
	if has_ceiling:
		_add_box(world_root, Vector3(0.0, WALL_H + 0.15, zc), Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, 0.3, length + 0.6), wall, false)

# ---------------------------------------------------------------- exit

func _build_exit() -> void:
	var ex := Node3D.new()
	ex.name = "ExitPortal"
	ex.position = Vector3(0.0, 0.0, EXIT_Z + 1.2)
	add_child(ex)
	var metal := _std(Color(0.06, 0.08, 0.12), 0.4, 0.7)
	_add_box(ex, Vector3(-1.95, 2.0, 0.0), Vector3(0.36, 4.0, 0.42), metal, false)
	_add_box(ex, Vector3(1.95, 2.0, 0.0), Vector3(0.36, 4.0, 0.42), metal, false)
	_add_box(ex, Vector3(0.0, 4.12, 0.0), Vector3(4.36, 0.32, 0.46), metal, false)
	_add_box(ex, Vector3(-1.73, 1.98, 0.14), Vector3(0.075, 3.92, 0.1), _neon(accent), false)
	_add_box(ex, Vector3(1.73, 1.98, 0.14), Vector3(0.075, 3.92, 0.1), _neon(accent), false)
	var title := _add_label3d(ex, "EXIT", Vector3(0.0, 4.95, 0.12), accent, 124, 0.0062)
	title.outline_modulate = accent * 0.25
	title.outline_size = 14
	exit_sub_label = _add_label3d(ex, "LOCKED", Vector3(0.0, 4.3, 0.2), accent, 44, 0.0042)
	exit_sub_label.outline_size = 8
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	exit_trigger.position = Vector3(0.0, 1.9, EXIT_Z + 1.2)
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(3.6, 3.8, 2.2)
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = StaticBody3D.new()
	exit_blocker.name = "ExitBlocker"
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(4.6, 4.2, 0.6)
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = Vector3(0.0, 2.1, EXIT_Z + 2.4)
	var bmi := MeshInstance3D.new()
	var bq := QuadMesh.new()
	bq.size = Vector2(3.4, 3.9)
	bmi.mesh = bq
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(1.0, 0.15, 0.2, 0.35)
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bmi.material_override = sm
	bmi.position = Vector3(0.0, 0.0, 0.31)
	exit_blocker.add_child(bmi)
	add_child(exit_blocker)

func _unlock_exit() -> void:
	if not exit_locked:
		return
	exit_locked = false
	if exit_blocker != null:
		exit_blocker.queue_free()
		exit_blocker = null
	_set_prompt("WALK INTO THE EXIT PORTAL")
	_show_banner("EXIT UNLOCKED")
	_update_counter()

func _try_unlock() -> void:
	if exit_locked and mobs_total > 0 and mobs_defeated >= mobs_total:
		_unlock_exit()

func _complete_car() -> void:
	is_exiting = true
	complete_label.visible = show_area_complete_text
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	if _resolve_next_level_path() == "":
		Engine.set_meta("infinity_train_return_to_hub", true)
	entry_flash.color = Color(0.0, 0.0, 0.0, 0.0)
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
	elif hub_scene_path != "" and ResourceLoader.exists(hub_scene_path):
		get_tree().change_scene_to_file(hub_scene_path)

# ---------------------------------------------------------------- enemies

## Spawns an enemy from `script`, pushing `props` onto it BEFORE add_child (like the other cars). Counts toward EXIT.
func _spawn_enemy(script: Script, props: Dictionary, pos: Vector3, yaw: float, node_name: String, counts: bool = true) -> Node3D:
	var e: Node3D = script.new()
	e.set("player", player)
	for k in props:
		e.set(k, props[k])
	e.position = pos
	e.rotation.y = yaw
	e.name = node_name
	add_child(e)
	e.connect("defeated", _on_enemy_defeated)
	e.connect("hit_player", _on_enemy_hit_player)
	enemies.append(e)
	if counts:
		mobs_total += 1
	return e

func _mobs_left() -> int:
	return maxi(mobs_total - mobs_defeated, 0)

func _on_enemy_defeated(_e: Node3D) -> void:
	mobs_defeated += 1
	_update_counter()
	_try_unlock()

func _on_enemy_hit_player(source: Node3D) -> void:
	if is_exiting or player == null or PlayerHealth.is_dead:
		return
	var dmg := 10.0
	var d = source.get("contact_damage")
	if d != null:
		dmg = float(d)
	if not PlayerHealth.damage(dmg):
		return
	_show_banner("HIT // -%d HP" % int(dmg))
	var away := player.global_position - source.global_position
	away.y = 0.0
	if away.length_squared() > 0.0001:
		player.velocity += away.normalized() * 5.0
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)
	_after_player_hit(source)

func _spawn_chip_burst(origin: Vector3, count: int) -> void:
	for i in count:
		var chip := Node3D.new()
		chip.set_script(load(DataChips.PICKUP_SCRIPT_PATH))
		chip.set("magnet_radius", DataChips.chip_magnet_radius)
		chip.set("is_magenta", i % 2 == 1)
		add_child(chip)
		var ang := randf() * TAU
		chip.global_position = origin + Vector3(cos(ang) * 0.3, 0.1, sin(ang) * 0.3)
		chip.set("burst_velocity", Vector3(cos(ang) * randf_range(1.2, 3.2), randf_range(2.4, 4.2), sin(ang) * randf_range(1.2, 3.2)))

# ---------------------------------------------------------------- counter / HUD

func _update_counter() -> void:
	if counter_label != null:
		if not exit_locked:
			counter_label.text = "" # the centre banner is the only EXIT UNLOCKED text
			counter_label.add_theme_color_override("font_color", Color(0.3, 1.0, 0.9))
		else:
			counter_label.text = _counter_text()
	if exit_sub_label != null:
		exit_sub_label.text = "LEAVE THE %s" % car_title if not exit_locked else "LOCKED"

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
	hud.name = "CarHUD"
	hud.layer = 6
	add_child(hud)
	entry_flash = ColorRect.new()
	entry_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	entry_flash.color = Color(0, 0, 0, 0)
	entry_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(entry_flash)
	var dark := accent * 0.15
	dark.a = 1.0
	counter_label = _make_label(40.0, 100.0, 28, accent.lightened(0.3), dark, Control.PRESET_CENTER_TOP)
	prompt_label = _make_label(-230.0, -170.0, 26, accent, dark, Control.PRESET_CENTER_BOTTOM)
	banner_label = _make_label(-180.0, -120.0, 38, accent.lightened(0.5), dark, Control.PRESET_CENTER)
	banner_label.modulate.a = 0.0
	hit_label = _make_label(-80.0, -30.0, 34, hit_text_color, Color(0.2, 0.05, 0.0), Control.PRESET_CENTER)
	hit_label.text = "HIT"
	hit_label.offset_left = -100.0
	hit_label.offset_right = 100.0
	hit_label.modulate.a = 0.0
	complete_label = _make_label(-36.0, 36.0, 34, Color(0.9, 1.0, 0.95), accent, Control.PRESET_CENTER)
	complete_label.text = "AREA COMPLETE // NEXT CAR"
	complete_label.visible = false
	counter_label.modulate.a = 0.0 # EXIT texts are shown only on demand (see _exit_text_tick)
	get_tree().process_frame.connect(_exit_text_tick)

## Helper / objective prompt: hidden unless show_helper_prompts (or the ATTACK HINTS cheat) is on.
func _set_prompt(text: String) -> void:
	_apply_prompt(text if _helpers_on() else "")

## A prompt the player truly needs (an E / S key at the spot it works, WRONG WAY): always shown.
func _set_key_prompt(text: String) -> void:
	_apply_prompt(text)

func _apply_prompt(text: String) -> void:
	if prompt_label != null:
		prompt_label.text = text

func _helpers_on() -> bool:
	return show_helper_prompts or _HelperCheats.cheat_attack_hints

## Counter / sign text: the full hint when helper text is on, otherwise the plain status.
func _helper(with_hint: String, plain: String) -> String:
	return with_hint if _helpers_on() else plain

func _show_banner(text: String) -> void:
	if banner_label == null:
		return
	banner_label.text = text
	if banner_tween != null and banner_tween.is_valid():
		banner_tween.kill()
	banner_label.modulate.a = 1.0
	banner_tween = create_tween()
	var is_unlock := text == "EXIT UNLOCKED"
	banner_tween.tween_interval(exit_unlocked_text_hold if is_unlock else 1.6)
	banner_tween.tween_property(banner_label, "modulate:a", 0.0, exit_unlocked_text_fade if is_unlock else 0.5)

var _exit_text_timer: float = 0.0
var _exit_text_total: float = 1.0
var _exit_was_locked: bool = true
var _exit_was_near: bool = false

## Drives the top counter's alpha: any "EXIT ..." text is hidden except right after trying to leave a locked exit
## (EXIT LOCKED) or right after the exit opens (EXIT UNLOCKED). Other counter texts stay always visible.
func _exit_text_tick() -> void:
	if counter_label == null or not is_instance_valid(counter_label):
		return
	var dt := get_process_delta_time()
	if not counter_label.text.begins_with("EXIT"):
		counter_label.modulate.a = 1.0
		return
	if exit_locked:
		_exit_was_locked = true
		var near := false
		var ref: Node3D = exit_blocker if is_instance_valid(exit_blocker) else exit_trigger
		if ref != null and player != null and is_instance_valid(player) and ref.is_inside_tree():
			var lp := ref.to_local(player.global_position)
			near = absf(lp.z) < exit_attempt_distance + 0.3 and absf(lp.x) < exit_attempt_half_width
		if near and not _exit_was_near:
			_exit_text_timer = exit_locked_text_hold + exit_locked_text_fade
			_exit_text_total = exit_locked_text_fade
		_exit_was_near = near
	elif _exit_was_locked:
		_exit_was_locked = false
		_exit_was_near = false
		_exit_text_timer = exit_unlocked_text_hold + exit_unlocked_text_fade
		_exit_text_total = exit_unlocked_text_fade
	_exit_text_timer = maxf(_exit_text_timer - dt, 0.0)
	counter_label.modulate.a = clampf(_exit_text_timer / maxf(_exit_text_total, 0.01), 0.0, 1.0)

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
	if preload("res://scripts/weapon_archetype_combat.gd").intercept(self): # archetype weapons (weapon_archetypes_manager.gd) fight their own way
		return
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
	next_slash_time_msec = now + int(maxf(blade_attack_cooldown * Elements.attack_cooldown_mult(), 0.05) * 1000.0)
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
		Elements.sync_hit_marker(hit_label)
		hit_label.modulate.a = 1.0
		hit_tween = create_tween()
		hit_tween.tween_property(hit_label, "modulate:a", 0.0, 0.3).set_delay(0.1)
	_update_counter()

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
