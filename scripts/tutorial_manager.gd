extends Node3D
## First Car Tutorial (level_plane_1): Laser Light Blade slash, 3-stage progression
## (laser barriers -> power locks -> sentry drones) and EXIT lock/unlock.
## Child of the level root, placed AFTER the Player node so its click handler runs before the player's.

const TargetScript := preload("res://scripts/tutorial_target.gd")
const BladeSfx := preload("res://scripts/blade_sfx.gd")
const BladeWall := preload("res://scripts/blade_wall.gd")
const BarrierScript := preload("res://scripts/tutorial_laser_barrier.gd")
const World := preload("res://scripts/trial_car_world.gd")
const CarMaterials := preload("res://scripts/trial_car_materials.gd")
const STATUE_MODEL := "res://assets/hub/techno_statue.glb"
const DRONE_MODEL := "res://assets/hub/drone_enemy.glb"
const FONT_PATH := "res://fonts/frosty_ui.tres"
const EXIT_SUB_TEXT_DEFAULT := "NEXT CAR // JUNGLE CAR"

@export_group("Tutorial Car")
## Size of the whole car: hull, props, stage spots, gate and doors (Space Nomad, the statues and the drones keep their own size).
@export_range(0.7, 1.5, 0.01) var tutorial_car_scale: float = 1.0
## Brightness of every cyan / magenta neon tube, lane marker and painted neon line in the car, and the light they throw.
@export_range(0.0, 3.0, 0.05) var tutorial_neon_intensity: float = 1.0

@export_group("Laser Light Blade")
## Minimum seconds between slashes.
@export var blade_attack_cooldown: float = 0.65 # Dec 16: tier 1 speed (was 0.45)
## Damage per slash hit (power locks have 2 HP, drones 3 HP).
@export var blade_damage: float = 1.0
## How far in front of the player (metres) a slash can connect.
@export var blade_reach: float = 2.4
## Seconds into the slash animation (at speed 1.0) when the hit is applied.
@export var blade_hit_delay: float = 0.14
## Blade audio (played on the SFX bus). Volumes are linear multipliers; pitch variation is +/- around 1.0.
@export_range(0.0, 2.0, 0.01) var slash_sound_volume: float = 0.8
@export_range(0.0, 2.0, 0.01) var hit_marker_volume: float = 0.9
@export_range(0.0, 0.5, 0.01) var slash_pitch_variation: float = 0.12

@export_group("Techno Statue (Stage 2 targets)")
## Statue is never taller than the player; this is the max height as a fraction of the player's height.
@export var techno_statue_max_height_ratio: float = 0.95
## Vertical offset of the statue from the car floor (metres).
@export var techno_statue_y_offset: float = 0.0
## Shudder distance (metres) when the statue is struck.
@export var techno_statue_hit_shake: float = 0.08
## Extra yaw (degrees) if the statue's red lens face does not point at the player.
@export var techno_statue_yaw_offset_deg: float = 0.0

@export_group("Sentry Drones")
## Scale of the `drone enemy` model (the model is ~1 m across at 1.0; hitbox is unchanged).
@export var drone_enemy_scale: float = 0.9
## Speed multiplier for drone hover bob, patrol sway and spin (and the model's own clip, if it ever has one).
@export var drone_enemy_anim_speed: float = 1.0

@export_group("Tutorial")
## Playback speed of the AutoSprite sword animations used for slashes.
@export var tutorial_anim_speed: float = 1.0
## Where the player returns after being hit by a laser barrier or drone.
@export var tutorial_checkpoint_pos: Vector3 = Vector3(0.0, 0.05, 14.0)
## AutoSprite animation clips cycled on each slash (from spaceman_combat.glb).
@export var tutorial_anim_names: PackedStringArray = PackedStringArray(["sword_regular_a", "sword_regular_b"])

## Half width of the car floor at tutorial_car_scale 1. The stage spots below are for scale 1 too, _at() scales them.
const CORRIDOR_HALF_WIDTH := 13.0
const STAGE1_CLEAR_Z := -18.6 # original -0.5, stretched
const GATE_Z := -35.6
const GATE_WIDTH := 19.2 # opening in the gate frame of trial_car_builder.gd
const LOCK_HP := 2.0
const DRONE_HP := 3.0
const SLASH_HALF_ANGLE_DEG := 70.0

var level: Node = null
var player: CharacterBody3D = null
var project_font: Font = null

var stage: int = 1
var respawning: bool = false
var next_slash_time_msec: int = 0
var combo_index: int = 0

var barriers: Array[Area3D] = []
var locks: Array[Node3D] = []
var drones: Array[Node3D] = []
var locks_remaining: int = 0
var drones_remaining: int = 0

var gate_body: StaticBody3D
var gate_field: MeshInstance3D
var exit_blocker: StaticBody3D
var exit_shield: MeshInstance3D
var exit_sub_label: Label3D
var world: Node3D
var arc_shader: Shader

var hud: CanvasLayer
var prompt_label: Label
var counter_label: Label
var hit_label: Label
var banner_label: Label
var damage_flash: ColorRect
var hit_tween: Tween
var banner_tween: Tween

func _ready() -> void:
	BladeSfx.configure(slash_sound_volume, hit_marker_volume, slash_pitch_variation)
	level = get_parent()
	player = level.get_node_or_null("Player") as CharacterBody3D
	project_font = _load_project_font()
	arc_shader = _make_arc_shader()
	_build_corridor()
	_build_stage1()
	_build_stage2()
	_build_stage3()
	_build_exit_lock()
	_build_hud()
	call_deferred("_late_init")

func _late_init() -> void:
	if player != null:
		player.set("jump_enabled", true)
	if level != null and level.has_method("set_exit_locked"):
		level.call("set_exit_locked", true)
	_set_stage_prompt()
	_update_counter()

func _load_project_font() -> Font:
	if ResourceLoader.exists(FONT_PATH):
		var f := load(FONT_PATH) as Font
		if f != null:
			return f
	if FileAccess.file_exists(FONT_PATH):
		var ff := FontFile.new()
		ff.data = FileAccess.get_file_as_bytes(FONT_PATH)
		return ff
	return null

# ---------------------------------------------------------------- world building

func _car_scale() -> float:
	return clampf(tutorial_car_scale, 0.7, 1.5)

## A spot on the car floor, moved along with tutorial_car_scale. Heights stay, they belong to the player and the enemies.
func _at(x: float, y: float, z: float) -> Vector3:
	return Vector3(x * _car_scale(), y, z * _car_scale())

func _build_corridor() -> void:
	_scale_level_nodes()
	world = World.new()
	world.name = "TrialCar"
	world.set("car_scale", _car_scale())
	world.set("neon", maxf(tutorial_neon_intensity, 0.0))
	if level != null: # the tile sizes are set on the scene root
		for pair: Array in [["wall_tile", "techno_wall_tile_scale"], ["floor_tile", "techno_floor_tile_scale"], ["ceiling_tile", "techno_ceiling_tile_scale"], ["picture_neon", "techno_neon_emission"]]:
			var v: Variant = level.get(pair[1])
			if v != null:
				world.set(pair[0], float(v))
	add_child(world)
	world.call("build", level)
	world.call("add_ink", player)

## The nodes placed in the scene file follow tutorial_car_scale.
func _scale_level_nodes() -> void:
	var k := _car_scale()
	if level == null or is_equal_approx(k, 1.0):
		return
	for n: String in ["Ground", "ExitPortal", "ExitTrigger", "SpawnPoint"]:
		var node := level.get_node_or_null(n) as Node3D
		if node != null:
			node.position = Vector3(node.position.x * k, node.position.y, node.position.z * k)
	var portal := level.get_node_or_null("ExitPortal") as Node3D
	if portal != null:
		portal.scale = Vector3.ONE * k
	for n: String in ["Ground/CollisionShape3D", "ExitTrigger/CollisionShape3D"]:
		var cs := level.get_node_or_null(n) as CollisionShape3D
		if cs != null and cs.shape is BoxShape3D:
			var box := cs.shape.duplicate() as BoxShape3D
			box.size = Vector3(box.size.x * k, box.size.y, box.size.z * k)
			cs.shape = box

func _build_stage1() -> void:
	for z in [0.4, -6.6, -13.6]: # original 9.0 / 5.5 / 2.0, stretched
		var b := BarrierScript.new() as Area3D
		b.set("span_width", (CORRIDOR_HALF_WIDTH * 2.0 - 2.1) * _car_scale())
		b.position = _at(0.0, 0.0, z)
		add_child(b)
		b.connect("player_hit", _on_hazard_touched)
		barriers.append(b)

func _player_height() -> float:
	if player != null:
		var cs := player.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if cs != null and cs.shape is CylinderShape3D:
			return (cs.shape as CylinderShape3D).height
		if cs != null and cs.shape is CapsuleShape3D:
			return (cs.shape as CapsuleShape3D).height
	return 1.8

func _build_stage2() -> void:
	for x in [-7.2, 0.0, 7.2]:
		var t := TargetScript.new() as Node3D
		t.set("kind", 0)
		t.set("hp", LOCK_HP)
		t.set("statue_path", STATUE_MODEL)
		t.set("statue_max_height", _player_height() * techno_statue_max_height_ratio)
		t.set("statue_y_offset", techno_statue_y_offset)
		t.set("statue_shake", techno_statue_hit_shake)
		t.set("statue_yaw_deg", techno_statue_yaw_offset_deg)
		t.position = _at(x, 0.0, -29.6)
		add_child(t)
		t.connect("destroyed", _on_lock_destroyed)
		t.connect("destroyed", func(_n: Node3D) -> void: world.call("lock_broken", locks.find(t)))
		locks.append(t)
	locks_remaining = locks.size()

	gate_body = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(GATE_WIDTH, 3.4, 0.3) * _car_scale()
	cs.shape = shape
	gate_body.add_child(cs)
	gate_body.position = Vector3(0.0, 1.7, GATE_Z) * _car_scale()
	add_child(gate_body)
	gate_field = _make_field_quad(Vector2(GATE_WIDTH, 3.4) * _car_scale())
	gate_field.position = gate_body.position
	add_child(gate_field)

func _build_stage3() -> void:
	var specs := [
		{"pos": Vector3(-6.4, 1.15, -44.6), "patrol": 0.0},
		{"pos": Vector3(0.0, 1.25, -52.6), "patrol": 8.4},
		{"pos": Vector3(6.4, 1.15, -60.6), "patrol": 0.0},
	]
	for s in specs:
		var d := TargetScript.new() as Node3D
		d.set("kind", 1)
		d.set("hp", DRONE_HP)
		d.set("model_path", DRONE_MODEL)
		d.set("model_scale", drone_enemy_scale)
		d.set("anim_speed", drone_enemy_anim_speed)
		d.set("patrol_half_width", float(s["patrol"]) * _car_scale())
		var at: Vector3 = s["pos"]
		d.position = _at(at.x, at.y, at.z)
		add_child(d)
		d.connect("destroyed", _on_drone_destroyed)
		d.connect("player_touched", _on_hazard_touched)
		drones.append(d)
	drones_remaining = drones.size()

func _build_exit_lock() -> void:
	exit_blocker = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(4.6, 4.2, 0.6) * _car_scale()
	cs.shape = shape
	exit_blocker.add_child(cs)
	exit_blocker.position = Vector3(0.0, 2.1, -69.3) * _car_scale()
	add_child(exit_blocker)
	exit_shield = _make_field_quad(Vector2(3.42, 3.9) * _car_scale())
	exit_shield.position = Vector3(0.0, 1.98, -69.75) * _car_scale()
	add_child(exit_shield)
	if level != null:
		exit_sub_label = level.get_node_or_null("ExitPortal/SignBoard/ExitSubLabel") as Label3D
		if exit_sub_label != null and project_font != null:
			exit_sub_label.font = project_font

func _make_field_quad(size: Vector2) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	var mat: ShaderMaterial = CarMaterials.shader("field", {"size": size, "energy": lerpf(0.5, 1.0, clampf(tutorial_neon_intensity, 0.0, 1.0))})
	qm.material = mat
	mi.mesh = qm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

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

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.name = "TutorialHUD"
	hud.layer = 6
	add_child(hud)

	damage_flash = ColorRect.new()
	damage_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_flash.color = Color(1.0, 0.1, 0.12, 0.0)
	damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(damage_flash)

	counter_label = Label.new()
	counter_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	counter_label.offset_left = -480.0
	counter_label.offset_right = 480.0
	counter_label.offset_top = 40.0
	counter_label.offset_bottom = 100.0
	_style_label(counter_label, 28, Color(1.0, 0.35, 0.4), Color(0.1, 0.02, 0.05))
	hud.add_child(counter_label)
	counter_label.modulate.a = 0.0
	get_tree().process_frame.connect(_exit_text_tick)

	prompt_label = Label.new()
	prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_label.offset_left = -520.0
	prompt_label.offset_right = 520.0
	prompt_label.offset_top = -230.0
	prompt_label.offset_bottom = -170.0
	_style_label(prompt_label, 30, Color(0.32, 0.95, 1.0), Color(0.04, 0.06, 0.12))
	hud.add_child(prompt_label)

	banner_label = Label.new()
	banner_label.set_anchors_preset(Control.PRESET_CENTER)
	banner_label.offset_left = -520.0
	banner_label.offset_right = 520.0
	banner_label.offset_top = -180.0
	banner_label.offset_bottom = -120.0
	_style_label(banner_label, 38, Color(1.0, 0.55, 0.95), Color(0.15, 0.03, 0.14))
	banner_label.modulate.a = 0.0
	hud.add_child(banner_label)

	hit_label = Label.new()
	hit_label.text = "HIT"
	hit_label.set_anchors_preset(Control.PRESET_CENTER)
	hit_label.offset_left = -100.0
	hit_label.offset_right = 100.0
	hit_label.offset_top = -80.0
	hit_label.offset_bottom = -30.0
	_style_label(hit_label, 34, Color(1.0, 0.85, 0.4), Color(0.2, 0.05, 0.0))
	hit_label.modulate.a = 0.0
	hud.add_child(hit_label)

func _set_stage_prompt() -> void:
	if prompt_label == null:
		return
	match stage:
		1:
			prompt_label.text = "WASD TO MOVE | SPACE TO JUMP"
		2:
			prompt_label.text = "Left Click to Slash with Laser Light Blade"
		3:
			prompt_label.text = "Destroy the Sentry Drones"
		_:
			prompt_label.text = ""

func _update_counter() -> void:
	var done := locks_remaining <= 0 and drones_remaining <= 0 and stage >= 4
	if counter_label != null:
		if done:
			counter_label.text = ""
			counter_label.add_theme_color_override("font_color", Color(0.3, 1.0, 0.9))
		else:
			counter_label.text = "EXIT LOCKED // LOCKS %d | DRONES %d" % [locks_remaining, drones_remaining]
	if exit_sub_label != null:
		exit_sub_label.text = EXIT_SUB_TEXT_DEFAULT if done else "LOCKED // LOCKS %d  DRONES %d" % [locks_remaining, drones_remaining]

func _show_banner(text: String) -> void:
	if banner_label == null:
		return
	banner_label.text = text
	if banner_tween != null and banner_tween.is_valid():
		banner_tween.kill()
	banner_label.modulate.a = 1.0
	banner_tween = create_tween()
	banner_tween.tween_interval(1.6)
	banner_tween.tween_property(banner_label, "modulate:a", 0.0, 0.5)

# ---------------------------------------------------------------- progression

func _process(_delta: float) -> void:
	if player == null or respawning:
		return
	if stage == 1 and player.global_position.z < STAGE1_CLEAR_Z * _car_scale():
		for b in barriers:
			b.call("deactivate")
		stage = 2
		_set_stage_prompt()
		_show_banner("MOVEMENT CLEAR")

func _on_lock_destroyed(_t: Node3D) -> void:
	locks_remaining = maxi(locks_remaining - 1, 0)
	if locks_remaining == 0:
		_open_gate()
		if stage < 3:
			stage = 3
			_set_stage_prompt()
		_show_banner("POWER LOCKS BROKEN // PATH CLEAR")
	_update_counter()

func _open_gate() -> void:
	if gate_body != null:
		gate_body.queue_free()
		gate_body = null
	if gate_field != null and is_instance_valid(gate_field):
		var gmat := (gate_field.mesh as QuadMesh).material as ShaderMaterial
		var tw := create_tween()
		tw.tween_method(func(v: float) -> void: gmat.set_shader_parameter("fade", v), 1.0, 0.0, 0.5)
		tw.tween_callback(gate_field.queue_free)
		gate_field = null

func _on_drone_destroyed(_t: Node3D) -> void:
	drones_remaining = maxi(drones_remaining - 1, 0)
	if drones_remaining == 0:
		_unlock_exit()
	_update_counter()

func _unlock_exit() -> void:
	stage = 4
	_set_stage_prompt()
	if exit_blocker != null:
		exit_blocker.queue_free()
		exit_blocker = null
	if exit_shield != null:
		var mat := (exit_shield.mesh as QuadMesh).material as ShaderMaterial
		var tw := create_tween()
		tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("fade", v), 1.0, 0.0, 0.6)
		tw.tween_callback(exit_shield.queue_free)
		exit_shield = null
	if level != null and level.has_method("set_exit_locked"):
		level.call("set_exit_locked", false)
	_show_banner("EXIT UNLOCKED")

# ---------------------------------------------------------------- hazards / respawn

func _on_hazard_touched(source: Node3D) -> void:
	if respawning or player == null:
		return
	respawning = true
	var away := player.global_position - source.global_position
	away.y = 0.0
	if away.length_squared() < 0.0001:
		away = Vector3(0.0, 0.0, 1.0)
	away = away.normalized()
	player.call("set_controls_enabled", false, false)
	damage_flash.color.a = 0.55
	_show_banner("HIT // RETURNING TO CHECKPOINT")
	var tw := create_tween()
	tw.tween_property(player, "global_position", player.global_position + away * 1.8, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.25)
	tw.tween_callback(_finish_respawn)

func _finish_respawn() -> void:
	if player == null:
		respawning = false
		return
	player.global_position = _at(tutorial_checkpoint_pos.x, tutorial_checkpoint_pos.y, tutorial_checkpoint_pos.z)
	player.velocity = Vector3.ZERO
	var pivot := player.get_node_or_null("CameraPivot") as Node3D
	if pivot != null:
		pivot.rotation.y = 0.0
	var vis := player.get_node_or_null("Visual") as Node3D
	if vis != null:
		vis.rotation.y = PI
	player.call("set_controls_enabled", true, false)
	var tw := create_tween()
	tw.tween_property(damage_flash, "color:a", 0.0, 0.45)
	respawning = false

# ---------------------------------------------------------------- Laser Light Blade

func _unhandled_input(event: InputEvent) -> void:
	# Click to Move scheme: left click walks, so the blade slash moves to right click.
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	var slash_button := MOUSE_BUTTON_RIGHT if click_scheme else MOUSE_BUTTON_LEFT
	if event is InputEventMouseButton and event.pressed and event.button_index == slash_button:
		_try_slash()

func _try_slash() -> void:
	if preload("res://scripts/weapon_archetype_combat.gd").intercept(self): # archetype weapons (weapon_archetypes_manager.gd) fight their own way
		return
	if player == null or respawning:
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
	var spd := maxf(tutorial_anim_speed, 0.05)
	if tutorial_anim_names.size() > 0:
		var clip := tutorial_anim_names[combo_index % tutorial_anim_names.size()]
		player.call("play_action_clip", StringName(clip), spd)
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
		_show_hit_confirm()

func _show_hit_confirm() -> void:
	if hit_label == null:
		return
	if hit_tween != null and hit_tween.is_valid():
		hit_tween.kill()
	hit_label.modulate.a = 1.0
	hit_label.scale = Vector2(1.3, 1.3)
	hit_label.pivot_offset = hit_label.size * 0.5
	hit_tween = create_tween()
	hit_tween.set_parallel(true)
	hit_tween.tween_property(hit_label, "scale", Vector2.ONE, 0.12)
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

# EXIT LOCKED text stays hidden; it only flashes when the player walks up to the locked exit.
@export_group("Exit Banners")
@export var exit_locked_text_hold: float = 1.2
@export var exit_locked_text_fade: float = 0.6
@export var exit_attempt_distance: float = 1.6
@export var exit_attempt_half_width: float = 2.6
var _exit_text_timer: float = 0.0
var _exit_was_near: bool = false

func _exit_text_tick() -> void:
	if counter_label == null or not is_instance_valid(counter_label):
		return
	if not counter_label.text.begins_with("EXIT") or not stage < 99 and (locks_remaining > 0 or drones_remaining > 0 or stage < 4):
		counter_label.modulate.a = 1.0 if counter_label.text != "" and not counter_label.text.begins_with("EXIT") else 0.0
		return
	var near := false
	var ref: Node3D = exit_blocker if is_instance_valid(exit_blocker) else exit_blocker
	if ref != null and player != null and is_instance_valid(player) and ref.is_inside_tree():
		var lp := ref.to_local(player.global_position)
		near = absf(lp.z) < exit_attempt_distance + 0.3 and absf(lp.x) < exit_attempt_half_width
	if near and not _exit_was_near:
		_exit_text_timer = exit_locked_text_hold + exit_locked_text_fade
	_exit_was_near = near
	_exit_text_timer = maxf(_exit_text_timer - get_process_delta_time(), 0.0)
	counter_label.modulate.a = clampf(_exit_text_timer / maxf(exit_locked_text_fade, 0.01), 0.0, 1.0)
