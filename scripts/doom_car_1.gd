extends "res://scripts/car_base.gd"
## Doom Car (doom_car_1): a retro first-person shooter car. Everything in it is original (map, textures, enemies, weapon art,
## status bar, sounds): it takes the genre's feel, not any game's levels, monsters, sprites or sounds.
##
## Goal: you come in through a blast door in the reactor wing. That same door is the EXIT, and it stays sealed until you carry
## the green gem, which sits in a small side room at the far end of the base (reactor hall -> hub -> north corridor -> control
## room -> airlock -> gem wing). Pick the gem up, fight back to the door you came in by.
##
## View: first person for this car only. The existing player camera is pulled into Space Nomad's helmet (spring arm length 0,
## pivot at eye height), the body model is hidden and this script turns the view with the mouse, left / right and up / down.
## Nothing is changed in player.gd, and the next car loads its own player, so third person is back as soon as you leave.
## The Click-to-Move scheme cannot aim a gun, so the car switches to WASD + mouse while you are inside and puts it back after.
##
## Weapon: a pump shotgun (left mouse). 8 shells in the magazine, a big muzzle-flash burst on every shot, hitscan pellets.
## Every enemy drops 2 shells. The Laser Light Blade still works on the right mouse button (and is the fallback when the
## magazine is empty). Shotgun damage goes through Elements.blade_hit, so the 1.5x elemental rule applies to it too.
##
## Enemies (doom_enemy.gd): 2D billboard sprites, 2 HP each, no health bar. Slag Crawlers, Welder Drones, Cinder Acolytes.
## Map: doom_map.gd (grid floorplan, flat-shaded pixel textures, real wall collision). Art: doom_sprites.gd. HUD: doom_hud.gd.
## Unchanged from car_base: room-entry banner, train_car_wobble, Data Chips drops + HUD counter, stim packs, hidden chest.

const MapScript := preload("res://scripts/doom_map.gd")
const EnemyScript := preload("res://scripts/doom_enemy.gd")
const HudScript := preload("res://scripts/doom_hud.gd")
const Sprites := preload("res://scripts/doom_sprites.gd")
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const CheatState := preload("res://scripts/cheats.gd")
const CONTROL_SCHEME_META := "infinity_train_control_scheme"
const SFX_BUS := &"SFX"

# ---- layout (cell coordinates on the doom_map.gd grid: Vector2(column, row), cell centres, fractions allowed)
## The door you enter by and leave by: in the north wall of the entrance alcove.
const DOOR_CELL := Vector2(5.5, 18.5)
const START_CELL := Vector2(5.5, 20.4)
const GEM_CELL := Vector2(18.5, 7.0)
## Enemy spots in the order you meet them (the *_count exports take the first N of each list).
const CRAWLER_SPOTS := [Vector2(8, 27), Vector2(2, 31), Vector2(14, 32), Vector2(15, 20), Vector2(24, 18), Vector2(19, 12),
	Vector2(12, 12), Vector2(14, 7), Vector2(11, 23), Vector2(36, 12), Vector2(30, 33), Vector2(23, 46)]
const DRONE_SPOTS := [Vector2(6, 33), Vector2(17, 31), Vector2(18, 17), Vector2(25, 12), Vector2(23, 16), Vector2(12, 5),
	Vector2(22.5, 25.5), Vector2(30, 6), Vector2(14, 50)]
const ACOLYTE_SPOTS := [Vector2(16, 27), Vector2(29, 12), Vector2(30, 18), Vector2(13, 11), Vector2(15, 4),
	Vector2(12, 40), Vector2(16, 40), Vector2(14, 43)]
## Enemies that step out along the way back once the gem is taken: [kind, cell].
const AMBUSH_SPOTS := [[0, Vector2(12, 7)], [2, Vector2(13, 13)], [1, Vector2(26, 17)], [0, Vector2(15, 22)], [0, Vector2(16, 32)], [2, Vector2(5, 29)]]
## Shell caches lying in the dead ends.
const SHELL_CACHES := [Vector2(13.5, 1.6), Vector2(11, 22), Vector2(23, 25), Vector2(26.4, 6.5), Vector2(14, 50.6), Vector2(14, 41)]
const CRATE_CELLS := [Vector2(18, 26), Vector2(13, 32), Vector2(14, 14), Vector2(15, 14), Vector2(31, 13), Vector2(37, 20), Vector2(25, 33)]
const BARREL_SPOTS := [Vector2(11.2, 13.6), Vector2(12.1, 14.2), Vector2(11.4, 22.4), Vector2(17.6, 33.0), Vector2(30.6, 18.3), Vector2(1.6, 34.2), Vector2(36.3, 33.6)]
const LAMP_SPOTS := [Vector2(3.4, 19.4), Vector2(7.6, 19.4), Vector2(10.4, 38.6), Vector2(17.6, 38.6), Vector2(10.4, 43.4), Vector2(17.6, 43.4)]
const CHEST_SPOTS := [Vector2(25.3, 7.3), Vector2(6.2, 50.3), Vector2(11.4, 24.3), Vector2(13.3, 1.3)]

@export_group("Doom Car")
@export_enum("Fire", "Water", "Earth") var doom_car_element: String = "Fire"
## Hit points of every enemy (the blade and one shotgun blast both deal 1; a point-blank blast deals 2).
@export var enemy_hp: float = 2.0
## Base walking speed of the enemies (Crawlers are faster, Acolytes slower).
@export var enemy_speed: float = 3.2
@export_range(0, 12) var crawler_count: int = 12
@export_range(0, 9) var drone_count: int = 9
@export_range(0, 8) var acolyte_count: int = 8
## Enemies that appear on the way back to the door once the gem is taken (0 = none).
@export_range(0, 6) var gem_ambush_count: int = 6
## Damage of a step on lava (the normal 0.7 s hit immunity spaces the ticks out).
@export var lava_damage: float = 8.0
@export_group("First Person View")
@export_range(50.0, 110.0, 1.0) var first_person_fov: float = 84.0
## Camera height above the feet.
@export var eye_height: float = 1.62
## Multiplies the player's own mouse sensitivity for this car.
@export var look_sensitivity_scale: float = 1.0
## How far up and down you can look, in degrees.
@export_range(10.0, 89.0, 1.0) var look_pitch_limit: float = 62.0
@export_group("Pump Shotgun")
@export_range(1, 24) var shotgun_magazine_size: int = 8
## Shells loaded when you enter the car.
@export_range(0, 24) var shotgun_start_shells: int = 8
## Shells every enemy drops.
@export_range(0, 8) var shells_per_enemy_drop: int = 2
## Shells in each cache lying around the base.
@export_range(0, 8) var shells_per_cache: int = 2
@export_range(1, 20) var shotgun_pellets: int = 8
## Half-angle of the pellet cone.
@export var shotgun_spread_degrees: float = 4.5
## Damage of a blast that lands at least one pellet.
@export var shotgun_damage: float = 1.0
## A blast that lands this many pellets on one enemy (point blank) deals shotgun_point_blank_bonus more.
@export_range(1, 20) var shotgun_point_blank_pellets: int = 5
@export var shotgun_point_blank_bonus: float = 1.0
@export var shotgun_range: float = 45.0
## Seconds between shots (the pump stroke).
@export var shotgun_fire_interval: float = 0.85
## Keep firing while the left mouse button is held.
@export var shotgun_hold_to_fire: bool = true
@export_range(0.0, 2.0, 0.01) var shotgun_volume: float = 0.9
@export_group("Muzzle Flash")
## Seconds the flash sprite stays on screen.
@export var muzzle_flash_time: float = 0.09
## Size of the flash sprite (1 = as drawn).
@export var muzzle_flash_scale: float = 1.0
## How strongly a shot lights up the room for an instant (0 = off).
@export_range(0.0, 2.0, 0.05) var muzzle_room_light: float = 0.9
@export_group("Status Bar")
## Height of the bottom status bar in canvas pixels (1280 x 720 canvas).
@export var status_bar_height: float = 104.0
## Screen pixels per art pixel for the shotgun.
@export var weapon_sprite_scale: float = 3.0
## How far the shotgun sways while walking.
@export var weapon_bob: float = 10.0
@export_group("Level Look")
## Overall brightness of the level.
@export var level_light: float = 1.0
## Orange light the lava throws on the floor and walls near it.
@export var lava_glow_strength: float = 0.75
## How dark the far end of a long room gets (1 = no dimming with distance).
@export_range(0.0, 1.0, 0.01) var distance_dim_floor: float = 0.32
## Seconds a prompt line stays on screen before it fades (0 = it stays).
@export var prompt_show_seconds: float = 8.0
## Metres within which you pick up shells and the gem.
@export var pickup_radius: float = 1.5

var map: MapScript
var shells: int = 8
var has_gem: bool = false
## 0..1 light of the last muzzle flash (the enemies read it so the flash lights them too).
var muzzle_light: float = 0.0

var _doom_hud: CanvasLayer
var _pivot: Node3D
var _cam: Camera3D
var _next_shot_msec: int = 0
var _pickups: Array = []   # {node, kind, amount, base_y, t}
var _bolts: Array = []     # {node, vel, life, damage, first}
var _flow_cell: Vector2i = Vector2i(-99, -99)
var _flow_ground: PackedInt32Array
var _flow_air: PackedInt32Array
var _door_halves: Array[Node3D] = []
var _door_lamp: StandardMaterial3D
var _prev_scheme = null
var _scheme_forced: bool = false
var _hint_until: float = 0.0
var _pump_sfx_at: float = -1.0
var _dry_prompted: bool = false
@export_group("Graphics Pass")
## Master switch of the graphics pass for this car (ember dust, light shafts, glow lights, enemy rim / shadow / embers, rubble).
@export var graphics_pass_enabled: bool = true
## 0 off, 1 low, 2 medium, 3 high.
@export_range(0, 3) var graphics_quality_tier: int = 2
## Multiplier on the rubble scattered on the floors.
@export var procedural_detail_density: float = 1.0
@export var procedural_seed: int = 1337
## Multiplier on the drifting embers and ash.
@export var ambient_particle_amount: float = 1.0
## How strongly the hot red-orange grade is applied, 0..1.
@export_range(0.0, 1.0, 0.01) var color_grade_strength: float = 0.7
## Cheap glow lights on the lamps and lava (strength multiplier).
@export var emissive_fake_light_strength: float = 0.5
## Strength of the visible light shafts under the ceiling fixtures (0 = none).
@export_range(0.0, 1.0, 0.01) var light_shaft_strength: float = 0.35
## Outline tint on the enemy sprites (0 = off) and the brightness of their fullbright pixels (eyes, fire; feeds the bloom).
@export_range(0.0, 1.0, 0.01) var enemy_rim_strength: float = 0.5
@export var enemy_emissive_scale: float = 1.3
## Soft contact shadow under every enemy (0 = off).
@export_range(0.0, 1.0, 0.01) var enemy_contact_shadow: float = 0.55
## The level is flat-shaded retro art: keep Filmic (not ACES) so its palette stays, and keep SSAO off (it has no lit surfaces).
@export var tonemap_aces_enabled: bool = false
@export var ssao_enabled: bool = false
@export var glow_intensity: float = 0.6
@export var glow_bloom: float = 0.08
@export var glow_hdr_threshold: float = 1.0

var _gem_sprite: Sprite3D
var _prompt_tween: Tween
static var _sounds: Dictionary = {}

func _init() -> void:
	car_element = "Fire"
	car_display_name = "ENTERING: DOOM CAR"

func _init_theme() -> void:
	car_element = doom_car_element
	car_title = "DOOM"
	accent = Color(2.4, 0.5, 0.15)
	sky_top = Color(0.03, 0.01, 0.01)
	sky_horizon = Color(0.12, 0.05, 0.03)
	fog_color = Color(0.2, 0.06, 0.03)
	fog_density = 0.0 # the level shader does its own distance dimming
	light_color = Color(1.0, 0.85, 0.75)
	light_energy = 0.8 # only the lit 3D pickups (Data Chips, stim packs, chest) use it: the level itself is flat-shaded
	ambient_energy = 1.0
	hit_text_color = Color(1.0, 0.6, 0.25)
	has_ceiling = true
	map = MapScript.new()
	map.light_scale = level_light
	map.lava_glow_strength = lava_glow_strength
	map.distance_dim_floor = distance_dim_floor
	map.gem_cell = GEM_CELL
	player_start = map.cell_pos(START_CELL, 0.05)
	# A gun needs mouse aim: use WASD + mouse while in this car, and give Click-to-Move back on the way out.
	if Engine.has_meta(CONTROL_SCHEME_META) and str(Engine.get_meta(CONTROL_SCHEME_META)) == "click":
		_prev_scheme = Engine.get_meta(CONTROL_SCHEME_META)
		_scheme_forced = true
		Engine.set_meta(CONTROL_SCHEME_META, "wasd")

func _exit_tree() -> void:
	if _scheme_forced and Engine.has_meta(CONTROL_SCHEME_META) and str(Engine.get_meta(CONTROL_SCHEME_META)) == "wasd":
		Engine.set_meta(CONTROL_SCHEME_META, _prev_scheme)
	_scheme_forced = false

func _start_prompt() -> String:
	return "LEFT CLICK: SHOTGUN // RIGHT CLICK: LIGHT BLADE // FIND THE GREEN GEM"

func _counter_text() -> String:
	return _helper("EXIT SEALED // FIND THE GREEN GEM", "EXIT SEALED")

func _update_counter() -> void:
	if counter_label != null:
		if exit_locked:
			counter_label.text = _counter_text()
		else:
			counter_label.text = _helper("GEM HELD // RETURN TO THE DOOR YOU CAME IN BY", "GEM HELD")
			counter_label.add_theme_color_override("font_color", Color(0.45, 1.0, 0.55))
	if exit_sub_label != null:
		exit_sub_label.text = "OPEN" if not exit_locked else _helper("SEALED\nNEEDS THE GREEN GEM", "SEALED")
		exit_sub_label.modulate = Color(0.4, 1.0, 0.5) if not exit_locked else Color(1.0, 0.35, 0.25)

## Prompts sit near the crosshair in this car, so each one fades out after prompt_show_seconds instead of staying up.
func _apply_prompt(text: String) -> void:
	super._apply_prompt(text)
	if prompt_label == null:
		return
	if _prompt_tween != null and _prompt_tween.is_valid():
		_prompt_tween.kill()
	prompt_label.modulate.a = 1.0
	if prompt_show_seconds > 0.0:
		_prompt_tween = create_tween()
		_prompt_tween.tween_interval(prompt_show_seconds)
		_prompt_tween.tween_property(prompt_label, "modulate:a", 0.0, 0.8)

## Click-to-move ground probe hook (player.gd): lava is a hazard.
func is_damaging_at(point: Vector3) -> bool:
	return map != null and map.is_lava(point)

# ---------------------------------------------------------------- world

func _build_world() -> void:
	map.build(world_root)
	map.add_block(Vector2(15.5, 29.5), Vector3(3.4, 1.0, 3.4), "wall_tech", "wall_console", false) # briefing table (T cells)
	map.add_block(GEM_CELL, Vector3(0.9, 0.8, 0.9), "wall_tech", "floor_gem", false) # gem plinth
	for cc in CRATE_CELLS:
		map.add_block(cc, Vector3(1.5, 1.5, 1.5), "crate", "crate", true)
	map.add_floor_decal(Vector2(14, 41), 9.0, "sigil")
	map.commit_props()
	for cc in BARREL_SPOTS:
		_add_deco("barrel", cc, 0.036)
	for cc in LAMP_SPOTS:
		_add_deco("lamp", cc, 0.045)

func _add_deco(sheet: String, cc: Vector2, pixel: float) -> void:
	var s := EnemyScript.make_sprite(sheet, pixel)
	var p: Vector3 = map.cell_pos(cc)
	s.position += p
	(s.material_override as ShaderMaterial).set_shader_parameter("light", map.light_at(p))
	world_root.add_child(s)

func _flat_mat(col: Color, tex: Texture2D = null) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	if tex != null:
		m.albedo_texture = tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m

## The entrance door is the EXIT: a split blast door set in the alcove's north wall. Sealed (red lamp) until the gem is held,
## then the halves slide apart on a bright doorway and walking into it leaves the car.
func _build_exit() -> void:
	var ex := Node3D.new()
	ex.name = "ExitPortal"
	ex.position = map.cell_pos(DOOR_CELL) # the wall plane north of the alcove; +z is into the room
	add_child(ex)
	var frame := _flat_mat(Color(0.1, 0.1, 0.13))
	_add_box(ex, Vector3(-1.75, 1.7, 0.12), Vector3(0.3, 3.4, 0.3), frame, false)
	_add_box(ex, Vector3(1.75, 1.7, 0.12), Vector3(0.3, 3.4, 0.3), frame, false)
	_add_box(ex, Vector3(0.0, 3.3, 0.12), Vector3(3.8, 0.3, 0.3), frame, false)
	# the bright doorway behind the door halves
	var glow := MeshInstance3D.new()
	var gq := QuadMesh.new()
	gq.size = Vector2(3.2, 3.2)
	glow.mesh = gq
	glow.material_override = _flat_mat(Color(1.2, 1.6, 1.5))
	glow.position = Vector3(0.0, 1.6, 0.03)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ex.add_child(glow)
	var door_light: Color = map.light_at(map.cell_pos(START_CELL))
	for side in [-1.0, 1.0]:
		var s: float = side
		var half := MeshInstance3D.new()
		var hq := QuadMesh.new()
		hq.size = Vector2(1.6, 3.2)
		half.mesh = hq
		var dm := _flat_mat(Color(door_light.r, door_light.g, door_light.b), Sprites.tex("door"))
		dm.uv1_scale = Vector3(0.5, 1.0, 1.0) # each leaf shows its half of the door art
		dm.uv1_offset = Vector3(0.0 if s < 0.0 else 0.5, 0.0, 0.0)
		half.material_override = dm
		half.position = Vector3(s * 0.8, 1.6, 0.1)
		half.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ex.add_child(half)
		_door_halves.append(half)
	_door_lamp = _flat_mat(Color(2.2, 0.25, 0.15))
	_add_box(ex, Vector3(0.0, 3.3, 0.3), Vector3(1.6, 0.14, 0.06), _door_lamp, false)
	var title := _add_label3d(ex, "EXIT", Vector3(0.0, 3.62, 0.2), Color(1.0, 0.75, 0.35), 96, 0.0042)
	title.outline_size = 12
	exit_sub_label = _add_label3d(ex, "SEALED", Vector3(0.0, 2.1, 0.24), Color(1.0, 0.35, 0.25), 56, 0.0046)
	exit_sub_label.outline_size = 8
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	exit_trigger.position = ex.position + Vector3(0.0, 1.6, 0.7)
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(3.0, 3.0, 1.3)
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = null # the door sits in a solid wall; the trigger is only read once the gem unlocks it

## The EXIT depends on the gem, not on clearing the enemies.
func _try_unlock() -> void:
	if exit_locked and has_gem:
		_unlock_exit()

func _unlock_exit() -> void:
	if not exit_locked:
		return
	super._unlock_exit()
	_set_prompt("GREEN GEM HELD // GO BACK TO THE DOOR YOU CAME IN BY")
	_show_banner("EXIT UNSEALED")
	if _door_lamp != null:
		_door_lamp.albedo_color = Color(0.3, 2.2, 0.6)
	for i in _door_halves.size():
		var half := _door_halves[i]
		create_tween().tween_property(half, "position:x", half.position.x + (-1.45 if i == 0 else 1.45), 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

## The hidden chest takes this as its camouflage skin: the base's own floor plate.
func _hidden_chest_material() -> Material:
	return _flat_mat(Color(0.75, 0.72, 0.7), Sprites.tex("floor_plate"))

func _spawn_hidden_chest() -> void:
	var cc: Vector2 = CHEST_SPOTS[randi() % CHEST_SPOTS.size()]
	HiddenChest.spawn(self, map.cell_pos(cc), randf() * TAU)

# ---------------------------------------------------------------- setup after the base car is built

func _post_build() -> void:
	shells = clampi(shotgun_start_shells, 0, shotgun_magazine_size)
	_setup_first_person()
	_doom_hud = HudScript.new()
	_doom_hud.name = "DoomHUD"
	_doom_hud.set("bar_height", status_bar_height)
	_doom_hud.set("weapon_scale", weapon_sprite_scale)
	_doom_hud.set("flash_scale", muzzle_flash_scale)
	_doom_hud.set("flash_time", muzzle_flash_time)
	_doom_hud.set("magazine_size", shotgun_magazine_size)
	_doom_hud.set("weapon_bob", weapon_bob)
	_doom_hud.set("pump_delay", shotgun_fire_interval * 0.28)
	_doom_hud.set("pump_time", shotgun_fire_interval * 0.36)
	_doom_hud.set("player", player)
	add_child(_doom_hud)
	_doom_hud.layer = 5 # under the car's own prompts / fade (layer 6) and the normal HUD (layer 20)
	_doom_hud.call("set_shells", shells)
	_lift_bottom_hud(health_hud, status_bar_height)
	if prompt_label != null: # the default spot is where the shotgun is drawn: move the prompt above the crosshair
		prompt_label.set_anchors_preset(Control.PRESET_CENTER)
		prompt_label.offset_left = -560.0
		prompt_label.offset_right = 560.0
		prompt_label.offset_top = -116.0
		prompt_label.offset_bottom = -84.0
		prompt_label.add_theme_font_size_override("font_size", 20)
	_spawn_group(EnemyScript.Kind.CRAWLER, CRAWLER_SPOTS, crawler_count, "enemy_doom_crawler")
	_spawn_group(EnemyScript.Kind.DRONE, DRONE_SPOTS, drone_count, "enemy_doom_drone")
	_spawn_group(EnemyScript.Kind.ACOLYTE, ACOLYTE_SPOTS, acolyte_count, "enemy_doom_acolyte")
	if shells_per_cache > 0:
		for cc in SHELL_CACHES:
			_add_pickup("shells", map.cell_pos(cc), shells_per_cache)
	_add_pickup("gem", map.cell_pos(GEM_CELL), 1)
	_build_sounds()
	Sprites.tex("puff") # perf: build the bolt / puff sprite sheets now, not on the first shot
	Sprites.tex("bolts")
	_graphics_pass()

func _setup_first_person() -> void:
	if player == null:
		return
	_pivot = player.get_node_or_null("CameraPivot") as Node3D
	var arm := player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
	_cam = player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if _pivot == null or arm == null or _cam == null:
		return
	_pivot.position = Vector3(0.0, eye_height, 0.0)
	_pivot.rotation = Vector3(0.0, PI, 0.0) # the door is behind you: look into the base
	arm.spring_length = 0.0
	arm.collision_mask = 0
	_cam.fov = first_person_fov
	_cam.near = 0.05
	player.set("min_pitch_deg", -look_pitch_limit)
	player.set("max_pitch_deg", look_pitch_limit)
	var visual := player.get_node_or_null("Visual") as Node3D
	if visual != null:
		visual.visible = false # no body in front of the lens; the blade's slash arc, sound and hit marker still play

## Moves every bottom-anchored block of the normal HUD (HP / OVER CHARGE bars, STIMS plate) up by `dy` so it sits on top of
## the status bar instead of under it. Top-anchored parts (DATA CHIPS) and full-screen ones (vignette) are left alone.
func _lift_bottom_hud(node: Node, dy: float) -> void:
	if node == null:
		return
	for ch in node.get_children():
		var c := ch as Control
		if c != null and c.anchor_top >= 0.99 and c.anchor_bottom >= 0.99:
			c.offset_top -= dy
			c.offset_bottom -= dy
			continue
		_lift_bottom_hud(ch, dy)

func _spawn_group(kind: int, spots: Array, count: int, base_name: String) -> void:
	for i in mini(count, spots.size()):
		_spawn_one(kind, spots[i], "%s_%d" % [base_name, i], false)

func _spawn_one(kind: int, cc: Vector2, node_name: String, awake: bool) -> Node3D:
	var spot: Vector2 = map.nearest_walkable(cc, kind == EnemyScript.Kind.DRONE)
	var props := {
		"kind": kind,
		"car": self,
		"hp": maxf(enemy_hp, 1.0),
		"move_speed": enemy_speed,
		"enemy_element": doom_car_element,
		"start_awake": awake,
	}
	return _spawn_enemy(EnemyScript, props, map.cell_pos(spot), 0.0, node_name)

# ---------------------------------------------------------------- input: look, shoot, slash

## Turns the first-person view. Positive yaw = look right, positive pitch = look down (radians).
func look(yaw: float, pitch: float) -> void:
	if _pivot == null:
		return
	var lim := deg_to_rad(look_pitch_limit)
	_pivot.rotation.y -= yaw
	_pivot.rotation.x = clampf(_pivot.rotation.x - pitch, -lim, lim)

func _can_act() -> bool:
	if player == null or is_exiting or PlayerHealth.is_dead:
		return false
	return bool(player.get("controls_enabled")) and not bool(player.get("is_sitting")) and not bool(player.get("inventory_open"))

func _input(event: InputEvent) -> void:
	# Mouse look is handled here, ahead of player.gd, so left / right always turns the view in this car.
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and _can_act():
		var sens := float(player.get("mouse_sensitivity")) * look_sensitivity_scale
		look(event.relative.x * sens, event.relative.y * sens)
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if shells > 0:
				fire_shotgun()
			else:
				_dry_fire()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_try_slash()

func _aim_ready() -> bool:
	return _can_act() and _cam != null and (DisplayServer.get_name() == "headless" or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)

func _dry_fire() -> void:
	if not _aim_ready() or Time.get_ticks_msec() < _next_shot_msec:
		return
	_next_shot_msec = Time.get_ticks_msec() + 300
	_play("click", shotgun_volume)
	if not _dry_prompted:
		_dry_prompted = true
		_set_key_prompt("OUT OF SHELLS // RIGHT CLICK: LIGHT BLADE")
	_try_slash() # empty magazine: the click swings the blade instead

## One blast: spends a shell, shows the flash, and resolves the pellets. Returns true if it fired.
func fire_shotgun() -> bool:
	if not _aim_ready() or shells <= 0:
		return false
	var now := Time.get_ticks_msec()
	if now < _next_shot_msec:
		return false
	_next_shot_msec = now + int(maxf(shotgun_fire_interval, 0.1) * 1000.0)
	shells -= 1
	_doom_hud.call("set_shells", shells)
	_doom_hud.call("fire")
	muzzle_light = muzzle_room_light
	_play("blast", shotgun_volume, randf_range(0.94, 1.06))
	_pump_sfx_at = pulse_time + shotgun_fire_interval * 0.3
	var origin := _cam.global_position
	var basis := _cam.global_basis
	var space := get_world_3d().direct_space_state
	var cone := tan(deg_to_rad(maxf(shotgun_spread_degrees, 0.0)))
	var targets := get_tree().get_nodes_in_group("blade_target")
	var hits: Dictionary = {}
	var puffs := 0
	for i in maxi(shotgun_pellets, 1):
		var ang := randf() * TAU
		var rad := 0.0 if i == 0 else sqrt(randf()) * cone # the first pellet flies dead centre
		var dir := (-basis.z + basis.x * cos(ang) * rad + basis.y * sin(ang) * rad * 0.7).normalized()
		var reach := shotgun_range
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * shotgun_range)
		q.exclude = [player.get_rid()]
		var wall := space.intersect_ray(q)
		if not wall.is_empty():
			reach = origin.distance_to(wall["position"])
		var best: Node3D = null
		for n in targets:
			var t := n as Node3D
			if t == null or not bool(t.get("alive")) or not t.has_method("get_hit_center"):
				continue
			var c: Vector3 = t.call("get_hit_center")
			var along := (c - origin).dot(dir)
			if along < 0.15 or along > reach:
				continue
			var p := origin + dir * along
			var hr = t.get("hit_radius")
			var hh = t.get("hit_half_height")
			if Vector2(p.x - c.x, p.z - c.z).length() <= (float(hr) if hr != null else 0.6) and absf(p.y - c.y) <= (float(hh) if hh != null else 0.9):
				best = t
				reach = along
		if best != null:
			hits[best] = int(hits.get(best, 0)) + 1
		elif not wall.is_empty() and puffs < 5:
			puffs += 1
			_spawn_puff(wall["position"] + (wall["normal"] as Vector3) * 0.08)
	for t in hits.keys():
		if not is_instance_valid(t):
			continue
		var dmg := shotgun_damage + (shotgun_point_blank_bonus if int(hits[t]) >= shotgun_point_blank_pellets else 0.0)
		Elements.blade_hit(t, dmg)
	if not hits.is_empty():
		BladeSfx.play_hit_marker(self)
		if hit_tween != null and hit_tween.is_valid():
			hit_tween.kill()
		Elements.sync_hit_marker(hit_label)
		hit_label.modulate.a = 1.0
		hit_tween = create_tween()
		hit_tween.tween_property(hit_label, "modulate:a", 0.0, 0.3).set_delay(0.1)
	return true

func _spawn_puff(pos: Vector3) -> void:
	var s := EnemyScript.make_sprite("puff", 0.03)
	s.position = pos
	(s.material_override as ShaderMaterial).set_shader_parameter("min_light", 0.8)
	add_child(s)
	var tw := create_tween()
	tw.tween_interval(0.07)
	tw.tween_callback(func() -> void: s.frame = 1)
	tw.tween_interval(0.08)
	tw.tween_callback(func() -> void: s.frame = 2)
	tw.tween_interval(0.1)
	tw.tween_callback(s.queue_free)

# ---------------------------------------------------------------- enemies: steering, bolts, drops

## Direction (flat, not normalised) an enemy should move in to reach Space Nomad: straight when the way is clear, otherwise
## one cell along the flow field.
func steer(e: Node3D, sees: bool) -> Vector3:
	var air := int(e.get("kind")) == EnemyScript.Kind.DRONE
	var to_p := player.global_position - e.global_position
	to_p.y = 0.0
	if sees and (to_p.length() < 3.0 or _clear_run(e.global_position, player.global_position, air)):
		return to_p
	var from: Vector2i = map.world_to_cell(e.global_position)
	var dist := _flow_air if air else _flow_ground
	if dist.is_empty():
		return to_p
	var nxt: Vector2i = map.next_step(dist, from, air)
	if nxt == from:
		return to_p
	var target: Vector3 = map.cell_pos(Vector2(nxt)) - e.global_position
	target.y = 0.0
	return target

func _clear_run(a: Vector3, b: Vector3, air: bool) -> bool:
	var d := b - a
	d.y = 0.0
	var n := maxi(ceili(d.length() / 0.7), 1)
	for i in range(1, n):
		if map.blocked(a + d * (float(i) / float(n)), 0.5, air):
			return false
	return true

## Attack captions only show where attack hints are allowed (tutorial car / ATTACK HINTS cheat).
func enemy_telegraph(e: Node3D) -> void:
	if not CheatState.show_attack_hints() or pulse_time < _hint_until:
		return
	_hint_until = pulse_time + 3.0
	match int(e.get("kind")):
		EnemyScript.Kind.DRONE:
			_show_banner("ATTACK // WELDER SPARK    DODGE TIP // STRAFE SIDEWAYS")
		EnemyScript.Kind.ACOLYTE:
			_show_banner("ATTACK // THROWN EMBER    DODGE TIP // SIDESTEP OR BREAK ITS AIM")
		_:
			_show_banner("ATTACK // CRAWLER BITE    DODGE TIP // BACK OFF, THEN BLAST IT")

func spawn_bolt(_from_enemy: Node3D, from: Vector3, speed: float, damage: float, spark: bool) -> void:
	if player == null:
		return
	var aim := player.global_position + Vector3(0.0, 1.1, 0.0)
	var dir := (aim - from).normalized()
	var s := EnemyScript.make_sprite("bolts", 0.04, 2 if spark else 0)
	(s.material_override as ShaderMaterial).set_shader_parameter("min_light", 1.0)
	add_child(s)
	s.global_position = from
	_bolts.append({"node": s, "vel": dir * speed, "life": 5.0, "damage": damage, "first": 2 if spark else 0})
	_play("bolt", 0.5, 1.3 if spark else 0.8)

func _bolt_hit(damage: float, from: Vector3) -> void:
	if is_exiting or PlayerHealth.is_dead or not PlayerHealth.damage(damage):
		return
	_show_banner("HIT // -%d HP" % int(damage))
	var away := player.global_position - from
	away.y = 0.0
	if away.length_squared() > 0.0001:
		player.velocity += away.normalized() * 3.0
	_after_player_hit(null)

func _after_player_hit(_source: Node3D) -> void:
	if _doom_hud != null:
		_doom_hud.call("show_ouch")

func _on_enemy_defeated(e: Node3D) -> void:
	super._on_enemy_defeated(e)
	if shells_per_enemy_drop > 0 and is_instance_valid(e):
		var p := e.global_position
		p.y = 0.0
		if map.is_lava(p): # a drone shot down over lava: its shells land on the nearest safe floor
			var c: Vector2i = map.world_to_cell(p)
			p = map.cell_pos(map.nearest_walkable(Vector2(c), false))
		_add_pickup("shells", p, shells_per_enemy_drop)
	if _doom_hud != null:
		_doom_hud.call("show_happy", 0.9)

func _add_pickup(kind: String, pos: Vector3, amount: int) -> void:
	var s: Sprite3D = EnemyScript.make_sprite("gem" if kind == "gem" else "shells", 0.034 if kind == "gem" else 0.03)
	var base_y := (1.0 if kind == "gem" else 0.12) + s.position.y
	(s.material_override as ShaderMaterial).set_shader_parameter("min_light", 0.75)
	(s.material_override as ShaderMaterial).set_shader_parameter("light", map.light_at(pos))
	add_child(s)
	s.global_position = Vector3(pos.x, base_y, pos.z)
	if kind == "gem":
		_gem_sprite = s
	_pickups.append({"node": s, "kind": kind, "amount": amount, "base_y": base_y, "t": randf() * 4.0})

func _take_gem() -> void:
	has_gem = true
	_doom_hud.call("set_gem", true)
	_doom_hud.call("show_happy", 2.2)
	map.set_gem_glow(0.0)
	_play("gem", 0.9)
	_try_unlock()
	_show_banner("GREEN GEM ACQUIRED // THE EXIT IS UNSEALED")
	for i in mini(gem_ambush_count, AMBUSH_SPOTS.size()):
		var a: Array = AMBUSH_SPOTS[i]
		var e := _spawn_one(int(a[0]), a[1], "enemy_doom_ambush_%d" % i, true)
		_spawn_puff(e.global_position + Vector3(0.0, 1.2, 0.0))

# ---------------------------------------------------------------- per frame

func _process_car(delta: float) -> void:
	# flow fields follow Space Nomad's cell
	var pc: Vector2i = map.world_to_cell(player.global_position)
	if pc != _flow_cell:
		_flow_cell = pc
		_flow_ground = map.flow(pc, false)
		_flow_air = map.flow(pc, true)
	if shotgun_hold_to_fire and shells > 0 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		fire_shotgun()
	if _pump_sfx_at >= 0.0 and pulse_time >= _pump_sfx_at:
		_pump_sfx_at = -1.0
		_play("pump", shotgun_volume * 0.8)
	if muzzle_light > 0.0:
		muzzle_light = maxf(muzzle_light - delta * 7.0, 0.0)
		map.set_flash(muzzle_light)
	if player.is_on_floor() and map.is_lava(player.global_position):
		if PlayerHealth.damage(lava_damage):
			_show_banner("LAVA // -%d HP" % int(lava_damage))
			_after_player_hit(null)
	_update_pickups(delta)
	_update_bolts(delta)

func _update_pickups(delta: float) -> void:
	var pp := player.global_position
	for i in range(_pickups.size() - 1, -1, -1):
		var pk: Dictionary = _pickups[i]
		var s := pk["node"] as Sprite3D
		pk["t"] = float(pk["t"]) + delta
		s.position.y = float(pk["base_y"]) + sin(float(pk["t"]) * 3.0) * 0.07
		var is_gem := str(pk["kind"]) == "gem"
		if is_gem:
			s.frame = int(float(pk["t"]) * 7.0) % 4
		if Vector2(pp.x - s.position.x, pp.z - s.position.z).length() > pickup_radius or absf(pp.y - (s.position.y - float(pk["base_y"]))) > 2.5:
			continue
		if is_gem:
			_pickups.remove_at(i)
			s.queue_free()
			_take_gem()
		elif shells < shotgun_magazine_size:
			shells = mini(shells + int(pk["amount"]), shotgun_magazine_size)
			_doom_hud.call("set_shells", shells)
			_play("pickup", 0.7)
			_pickups.remove_at(i)
			s.queue_free()

func _update_bolts(delta: float) -> void:
	var chest := player.global_position + Vector3(0.0, 1.1, 0.0)
	for i in range(_bolts.size() - 1, -1, -1):
		var b: Dictionary = _bolts[i]
		var s := b["node"] as Sprite3D
		b["life"] = float(b["life"]) - delta
		s.global_position += (b["vel"] as Vector3) * delta
		s.frame = int(b["first"]) + (int(pulse_time * 14.0) % 2)
		var centre := s.global_position
		var gone: bool = float(b["life"]) <= 0.0 or map.blocked(centre, 0.12, true) or centre.y < 0.05
		if not gone and centre.distance_to(chest) < 0.8:
			_bolt_hit(float(b["damage"]), centre - (b["vel"] as Vector3))
			gone = true
		if gone:
			_spawn_puff(centre)
			s.queue_free()
			_bolts.remove_at(i)

# ---------------------------------------------------------------- sounds (synthesised here, nothing sampled)

func _play(sound: String, volume: float, pitch: float = 1.0) -> void:
	if not _sounds.has(sound) or volume <= 0.001 or not is_inside_tree():
		return
	var p := AudioStreamPlayer.new()
	p.stream = _sounds[sound]
	p.bus = SFX_BUS if AudioServer.get_bus_index(SFX_BUS) != -1 else &"Master"
	p.volume_db = linear_to_db(volume)
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

static func _wav(samples: PackedFloat32Array, rate: int = 22050) -> AudioStreamWAV:
	var peak := 0.001
	for v in samples:
		peak = maxf(peak, absf(v))
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i] / peak * 0.9, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = bytes
	return w

static func _build_sounds() -> void:
	if not _sounds.is_empty():
		return
	var rate := 22050.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261214
	# shotgun blast: a crack of noise over a falling low thump, with a short rumbling tail
	var blast := PackedFloat32Array()
	blast.resize(int(rate * 0.7))
	var lp := 0.0
	var lp2 := 0.0
	for i in blast.size():
		var t := i / rate
		var n := rng.randf_range(-1.0, 1.0)
		lp += (n - lp) * lerpf(0.75, 0.08, clampf(t * 5.0, 0.0, 1.0))
		lp2 += (n - lp2) * 0.03
		var thump := sin(TAU * (95.0 * t - 60.0 * t * t)) * exp(-t * 11.0)
		blast[i] = lp * exp(-t * 16.0) * 1.2 + thump * 0.9 + lp2 * exp(-t * 5.0) * 0.8
	_sounds["blast"] = _wav(blast)
	# pump: two short metallic clacks
	var pump := PackedFloat32Array()
	pump.resize(int(rate * 0.3))
	for i in pump.size():
		var t := i / rate
		var v := 0.0
		for k in 2:
			var tt: float = t - [0.0, 0.14][k]
			if tt >= 0.0:
				v += (rng.randf_range(-1.0, 1.0) * 0.7 + sin(TAU * [1450.0, 1050.0][k] * tt) * 0.5) * exp(-tt * 55.0)
		pump[i] = v
	_sounds["pump"] = _wav(pump)
	var click := PackedFloat32Array()
	click.resize(int(rate * 0.06))
	for i in click.size():
		var t := i / rate
		click[i] = (rng.randf_range(-1.0, 1.0) * 0.4 + sin(TAU * 2100.0 * t)) * exp(-t * 110.0)
	_sounds["click"] = _wav(click)
	var pickup := PackedFloat32Array()
	pickup.resize(int(rate * 0.2))
	for i in pickup.size():
		var t := i / rate
		var f := 620.0 if t < 0.08 else 930.0
		pickup[i] = (1.0 if sin(TAU * f * t) > 0.0 else -1.0) * 0.5 * exp(-fmod(t, 0.08) * 22.0)
	_sounds["pickup"] = _wav(pickup)
	var gem := PackedFloat32Array()
	gem.resize(int(rate * 0.9))
	for i in gem.size():
		var t := i / rate
		var v := 0.0
		for k in 4:
			var tt: float = t - k * 0.11
			if tt >= 0.0:
				var f: float = [523.25, 659.25, 783.99, 1046.5][k]
				v += (sin(TAU * f * tt) + 0.4 * sin(TAU * f * 2.0 * tt)) * exp(-tt * 6.0)
		gem[i] = v
	_sounds["gem"] = _wav(gem)
	var bolt := PackedFloat32Array()
	bolt.resize(int(rate * 0.22))
	for i in bolt.size():
		var t := i / rate
		bolt[i] = (sin(TAU * (760.0 * t - 1300.0 * t * t)) * 0.8 + rng.randf_range(-1.0, 1.0) * 0.25) * exp(-t * 14.0)
	_sounds["bolt"] = _wav(bolt)

# ---------------------------------------------------------------- graphics pass (visual only)

const SHAFT_SHADER := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 tint : source_color = vec3(1.0, 0.62, 0.32);
uniform float strength = 0.35;
varying float h;
void vertex() { h = VERTEX.y + 0.5; }
void fragment() {
	float edge = pow(clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.5);
	float a = strength * smoothstep(0.0, 1.0, h) * edge * (0.7 + 0.3 * sin(TIME * 1.3 + h * 6.0));
	ALBEDO = tint;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""

## Hot red-orange grade with bloom on the molten texels, drifting embers, glow lights on the lamps and lava, faint light shafts under
## the ceiling fixtures, floor rubble, and for the enemy sprites: a rim outline, brighter fullbright pixels, a soft contact shadow
## and a few themed embers. The level itself stays flat-shaded retro art.
func _graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c):
		return
	var env: Environment = null
	for we in find_children("*", "WorldEnvironment", false, false):
		env = (we as WorldEnvironment).environment
	var sun: DirectionalLight3D = null
	for d in find_children("*", "DirectionalLight3D", false, false):
		sun = d as DirectionalLight3D
	GKit.apply_world(self, c, env, sun, {
		"brightness": 1.0, "contrast": 1.08, "saturation": 1.08,
		"shadow": Color(1.0, 0.88, 0.84), "high": Color(1.06, 1.0, 0.92), "glow_cap": 5.0})
	if player != null:
		var anchor := Node3D.new()
		anchor.name = "GPEmberAnchor"
		anchor.position = Vector3(0.0, 1.5, 0.0)
		player.add_child(anchor)
		GKit.ambient_particles(anchor, c, {"name": "GPEmbers", "amount": 70, "extents": Vector3(7.0, 1.6, 7.0), "size": 0.035,
			"lifetime": 8.0, "color": Color(1.0, 0.5, 0.18, 0.55), "velocity": Vector3(0.0, 0.18, 0.0), "turbulence": 0.6, "range": 26.0})
		GKit.ambient_particles(anchor, c, {"name": "GPAsh", "amount": 50, "extents": Vector3(8.0, 1.6, 8.0), "size": 0.05,
			"lifetime": 10.0, "color": Color(0.7, 0.62, 0.58, 0.22), "additive": false, "velocity": Vector3(0.03, -0.02, 0.0), "turbulence": 0.4, "range": 26.0})
	_graphics_glow_and_shafts(c)
	for e in enemies:
		if is_instance_valid(e):
			_graphics_enemy(e, c)
	_graphics_rubble(c)

func _graphics_glow_and_shafts(c: Dictionary) -> void:
	for cc in LAMP_SPOTS:
		GKit.fake_glow(world_root, c, map.cell_pos(cc, 1.6), Color(1.0, 0.72, 0.42), 1.0, 6.0, 0.35)
	# lava: a few glow lights, spaced out so the light count stays small
	var picked: Array[Vector2] = []
	for r in map.H:
		for col in map.W:
			if map.chars[map.idx(col, r)] != 126 or picked.size() >= 6:
				continue
			var p := Vector2(col + 0.5, r + 0.5)
			var far := true
			for q in picked:
				if q.distance_to(p) < 7.0:
					far = false
					break
			if far:
				picked.append(p)
	for p in picked:
		GKit.fake_glow(world_root, c, map.cell_pos(p, 0.8), Color(1.0, 0.4, 0.12), 1.3, 7.0, 0.5)
	if light_shaft_strength <= 0.0 or int(c["graphics_quality_tier"]) < 2:
		return
	var spots: Array[Transform3D] = []
	for r in map.H:
		for col in map.W:
			var i: int = map.idx(col, r)
			if map.fixture[i] == 0:
				continue
			var ch: float = map.ceil_h[i]
			var pos: Vector3 = map.cell_pos(Vector2(col + 0.5, r + 0.5), ch * 0.5)
			spots.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, ch, 1.0)), pos))
	if spots.is_empty():
		return
	var cone := CylinderMesh.new()  # unit height, narrow at the fixture, wide at the floor
	cone.top_radius = 0.12
	cone.bottom_radius = 1.1
	cone.height = 1.0
	cone.radial_segments = 16
	cone.rings = 1
	var sh := Shader.new()
	sh.code = SHAFT_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("strength", light_shaft_strength * 0.5)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cone
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, spots[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "GPLightShafts"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 40.0
	world_root.add_child(mmi)

func _graphics_enemy(e: Node3D, c: Dictionary) -> void:
	var rim_col := Color(1.0, 0.45, 0.2)
	var ember_col := Color(1.0, 0.5, 0.15, 0.6)
	match int(e.get("kind")):
		EnemyScript.Kind.DRONE:
			rim_col = Color(0.3, 0.85, 1.0)
			ember_col = Color(0.4, 0.9, 1.0, 0.6)
		EnemyScript.Kind.ACOLYTE:
			rim_col = Color(0.9, 0.3, 0.3)
			ember_col = Color(1.0, 0.25, 0.2, 0.6)
	var smat := e.get("_smat") as ShaderMaterial
	if smat != null:
		smat.set_shader_parameter("rim_color", Vector3(rim_col.r, rim_col.g, rim_col.b))
		smat.set_shader_parameter("rim", clampf(float(c["enemy_rim_strength"]) * 0.5, 0.0, 1.0))
		smat.set_shader_parameter("glow_boost", 1.45 * float(c["enemy_emissive_scale"]))
	if enemy_contact_shadow > 0.0 and int(c["graphics_quality_tier"]) >= 2:
		var d := Decal.new()
		d.name = "GPContactShadow"
		d.size = Vector3(1.5, 3.0, 1.5)
		d.position = Vector3(0.0, 0.6, 0.0)
		d.texture_albedo = GKit.soft_dot()
		d.modulate = Color(0.0, 0.0, 0.0, enemy_contact_shadow)
		d.upper_fade = 0.2
		d.lower_fade = 0.6
		d.distance_fade_enabled = true # perf: far enemies' contact shadows are not drawn
		d.distance_fade_begin = 22.0
		d.distance_fade_length = 6.0
		e.add_child(d)
	GKit.apply_enemy_look(e, c, "enemy_flesh", rim_col, {"kind": "embers", "color": ember_col, "amount": 0.7, "height": 1.0})

## Cinder chunks on the walkable floor (one MultiMesh, pixel-art texture so it matches the flat-shaded level).
func _graphics_rubble(c: Dictionary) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_instance_valid(world_root) or map == null:
		return
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = Sprites.tex("wall_rust")
	m.albedo_color = Color(0.5, 0.42, 0.4)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 1.5
	var door := map.cell_pos(DOOR_CELL)
	var accept := func(lp: Vector3) -> bool:
		var cell: Vector2i = map.world_to_cell(lp)
		if not map.inside(cell.x, cell.y) or not map.walkable(cell.x, cell.y, false) or map.chars[map.idx(cell.x, cell.y)] == 126:
			return false
		if map.blocked_cell[map.idx(cell.x, cell.y)] != 0:
			return false
		return Vector2(lp.x - door.x, lp.z - door.z).length() > 3.0 and Vector2(lp.x - player_start.x, lp.z - player_start.z).length() > 2.5
	var area := Rect2(-38.0, -52.0, 76.0, 104.0)
	var mi := GKit.scatter(world_root, c, GKit.blob_mesh(procedural_seed + 3, 0.07, 0.5, 0.5, 6, 8), m, area, int(380.0 * procedural_detail_density), procedural_seed, 3.0, 6.0, Vector2(0.5, 1.8), accept, false, 0.3)
	if mi != null:
		mi.name = "GPCinderRubble"
