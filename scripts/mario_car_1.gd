extends "res://scripts/car_base.gd"
## Warp Pipe Car (mario_car_1; the id is the project's own name) -- a SIDE-SCROLLING platform course. Element: Earth.
## The whole car is played on one plane and seen from the side by this car's own orthographic camera, with a flat pixel-art look:
## code-drawn tiles, pipes, boxes, walkers and backdrop (warp_pipe_art.gd, laid out by warp_pipe_level.gd) and a pixel filter over the
## 3D models. The layout, art and enemies are original (no licensed characters, levels, art or music).
##   - Run right (A/D, Shift sprints), jump with Space or W, to the EXIT gate at the far end of the line.
##   - Pipes: Tech Flytraps (the Biodome Forest's jungle_enemy.gd, reused as is) rise out of them, snap at anyone at their height
##     and sink back; touching one that is out bites too. They stay down while you stand on or right beside their pipe.
##   - Rail Crawlers (shroom_enemy.gd, reworked) patrol the ground.
##   - Data cache boxes break ONLY when you jump into them from below (the blade does nothing to them) and pop Data Chips.
##   - Overdrive boxes, hit the same way, double move speed for 10 s (HUD timer + spark trail; a second box refreshes the timer).
##   - The two pink warp pipes are linked: stand on one and press S to ride to the hidden sky deck (hidden chest) and back.
##   - Falling in a pit costs HP and puts you back on the last solid ground.
## Camera and movement changes are local to this car: player.gd is not edited. The car steers the player's own movement code onto
## the course plane each physics frame and uses its own Camera3D, so the next car gets the normal camera back with its own Player.

const Level := preload("res://scripts/warp_pipe_level.gd")
const Art := preload("res://scripts/warp_pipe_art.gd")
const MysteryBoxScript := preload("res://scripts/mystery_box.gd")
const WalkerScript := preload("res://scripts/shroom_enemy.gd")
const PlantScript := preload("res://scripts/jungle_enemy.gd")
const MarioGfx := preload("res://scripts/graphics_kit/mario_gfx.gd")

@export_group("Side View")
## Height of the view in metres (11.25 m = 180 art pixels, so 720p / 1080p / 1440p scale the art by whole numbers).
@export var view_height_m: float = 11.25
## Height of the middle of the view above the ground.
@export var camera_height: float = 4.125
## How far left of the middle of the screen Space Nomad is kept (m, down the line). The camera is locked onto them sideways at
## all times (no lag, no look-ahead), so they always stay this far left of centre whichever way they face. Only the very ends of
## the course stop the camera, so it never shows the empty space past the level.
@export var camera_player_offset: float = 2.5
## How quickly the camera catches up vertically (per second); the sideways follow is locked and instant.
@export var camera_follow_speed: float = 5.0
## Player height above which the camera starts to rise with them.
@export var camera_rise_start: float = 4.5
## Pixel filter: screen cells per metre over the whole 3D view (16 = chunky, 32 = finer, 0 = off). Keep it a multiple of 16.
@export_range(0, 64, 16) var pixel_cells_per_meter: int = 32
## How strongly the train-car wobble rocks the side view (1 = the same motion the normal camera gets; a flat side view shows the
## roll much more than the 3D camera does, so the default is half).
@export_range(0.0, 3.0, 0.05) var wobble_strength: float = 0.5
## W / Up Arrow also jumps in this car (Space always does).
@export var up_key_jumps: bool = true

@export_group("Platforming")
## Fall speed and jump strength used in this car only (the normal values are 9.8 and 5.6): about a 2.5 m jump.
@export var course_gravity: float = 24.0
@export var course_jump_velocity: float = 11.0
## HP lost when falling into a pit.
@export var pit_damage: float = 15.0
## How far below the ground a fall counts as "in the pit".
@export var pit_depth: float = 5.0
@export_enum("Reach the gate", "Clear every enemy") var exit_unlock_rule: int = 0
## Reach-the-gate rule: the EXIT unlocks when Space Nomad is this close to it (m).
@export var exit_unlock_distance: float = 14.0

@export_group("Rail Crawlers")
@export var walker_move_speed: float = 2.2
## Hits a Rail Crawler takes (blade_damage 1.0 per slash).
@export var walker_hp: float = 2.0
@export_enum("Fire", "Water", "Earth") var walker_element: String = "Earth"
@export var walker_contact_damage: float = 8.0
## Extra Data Chips on top of the normal drop.
@export var walker_bonus_chips: int = 1
## Distance at which a crawler turns to walk at the player.
@export var walker_notice_range: float = 5.0

@export_group("Pipe Flytraps")
## Height (m) the Tech Flytrap is scaled to so it fits inside its pipe.
@export var plant_height: float = 1.4
@export var plant_hp: float = 2.0
@export var plant_bite_damage: float = 20.0
@export var plant_snap_range: float = 2.4
@export var plant_attack_speed: float = 1.6
## Seconds a flytrap stays out of its pipe, and stays hidden inside it.
@export var plant_up_time: float = 3.4
@export var plant_down_time: float = 2.4
## Seconds to rise or sink.
@export var plant_move_time: float = 0.5
## A hidden flytrap stays down while Space Nomad is this close to its pipe (m along the course).
@export var plant_safe_distance: float = 1.8
## Running or jumping into a flytrap that is out bites too: how close (m along the course) counts as touching it.
@export var plant_touch_radius: float = 0.8

@export_group("Boxes")
@export var mystery_box_min_chips: int = 2
@export var mystery_box_max_chips: int = 5
## Overdrive box: move speed multiplier and how long it lasts.
@export var speed_boost_multiplier: float = 2.0
@export var speed_boost_seconds: float = 10.0
@export var warp_cooldown: float = 0.8

@export_group("Graphics Pass")
## Graphics Pass (scripts/graphics_kit/mario_gfx.gd): visual-only extras. Off = the car looks exactly as before.
@export var graphics_pass_enabled: bool = true
## 0 off, 1 low, 2 medium, 3 high.
@export_range(0, 3) var graphics_quality_tier: int = 2
@export_range(0, 2) var particle_quality: int = 2
@export_range(0.0, 3.0, 0.05) var ambient_particle_amount: float = 1.0
@export_range(0.0, 3.0, 0.05) var foliage_density: float = 1.0
@export_range(0.0, 2.0, 0.05) var foliage_wind_strength: float = 0.4
@export_range(0.0, 3.0, 0.05) var volumetric_fog_scale: float = 1.0
@export_range(0.0, 1.5, 0.05) var god_ray_strength: float = 0.6
@export_range(0.0, 1.0, 0.05) var color_grade_strength: float = 0.7
@export_range(0.0, 2.0, 0.05) var glow_intensity: float = 0.8
@export_range(0.0, 4.0, 0.05) var glow_hdr_threshold: float = 1.0
@export_range(0.0, 1.0, 0.05) var bloom_cap_on_telegraphs: float = 0.4
@export var enemy_pbr_enabled: bool = true
@export_range(0.0, 1.0, 0.05) var enemy_rim_strength: float = 0.5
@export_range(0.0, 1.0, 0.05) var enemy_sss_strength: float = 0.3
@export_range(0.0, 3.0, 0.05) var enemy_emissive_scale: float = 1.3
@export_range(0.0, 2.0, 0.05) var enemy_particle_amount: float = 0.5
## Height scale of the decorative noise-displaced layers (ash drifts); the physics floor stays flat.
@export_range(0.0, 1.0, 0.05) var displace_strength: float = 0.35
@export var procedural_seed: int = 1337

var _cam: Camera3D
var _listener: AudioListener3D
var _cam_u: float = 0.0
var _cam_y: float = 0.0
var _cam_u0: float = 0.0
var _facing: float = 1.0 # +1 = down the line (screen right, world -z)
var _layers: Array = []
var _time: float = 0.0
var _pixel_mat: ShaderMaterial
var _wobble_arm: Node3D
var _pivot_cache: Node3D

var _pipes: Array = []
var _plants: Array = [] # each: {"e": enemy, "top": float, "u": float, "travel": float, "state": int, "t": float}
var _safe_pos: Vector3
var _warp_wait: float = 0.0
var _warp_flash: ColorRect
var _s_was_down: bool = false
var _on_warp_pipe: bool = false

var _boost_left: float = 0.0
var _boost_base_speed: float = 0.0
var _boost_base_accel: float = 0.0
var _boost_base_decel: float = 0.0
var _boost_label: Label
var _boost_bar: ColorRect
var _boost_bar_back: ColorRect
var _boost_trail: CPUParticles3D

var _gate_field: MeshInstance3D
var _gate_open_glow: MeshInstance3D

func _init() -> void:
	car_element = "Earth"
	car_display_name = "WARP PIPE CAR"
	blade_reach = 2.6

func _init_theme() -> void:
	car_title = "PIPE COURSE"
	accent = Color(0.25, 0.95, 1.0)
	sky_top = Color(0.05, 0.03, 0.14)
	sky_horizon = Color(0.78, 0.24, 0.52)
	fog_density = 0.0
	light_color = Color(1.0, 0.94, 0.9)
	light_energy = 1.35
	ambient_energy = 1.0
	floor_color = Color(0.44, 0.30, 0.70)
	hit_text_color = Color(1.0, 0.9, 0.3)
	has_ceiling = false

func _start_prompt() -> String:
	return "A / D  RUN   //   SPACE  JUMP   //   JUMP INTO BOXES FROM BELOW"

func _counter_text() -> String:
	if exit_unlock_rule == 1:
		return "EXIT LOCKED // THREATS LEFT %d" % _mobs_left()
	return _helper("EXIT LOCKED // REACH THE END OF THE LINE", "EXIT LOCKED")

## Deck-plate violet for the hidden chest's camouflage (hidden_chest.gd asks the car for it).
func _hidden_chest_material() -> Material:
	return _neon(Art.PAL["p"])

func _spawn_hidden_chest() -> void:
	HiddenChest.spawn(self, Level.pos(Level.CHEST_U, Level.CHEST_Y), PI * 0.5)

# ---------------------------------------------------------------- world

func _build_world() -> void:
	_flatten_lighting()
	var built := Level.build(world_root)
	_pipes = built["pipes"]
	_layers = Level.build_backdrop(world_root)
	for b in built["boxes"]:
		_spawn_box(b)

## The base car's sun and sky are tuned for 3D rooms. Here the art is unshaded pixel work, so the few 3D models (Space Nomad, the
## flytraps, chips) get a flat, even light from the camera side and the image keeps its exact colours.
func _flatten_lighting() -> void:
	for c in get_children():
		if c is DirectionalLight3D:
			var sun := c as DirectionalLight3D
			sun.rotation_degrees = Vector3(-28.0, 62.0, 0.0)
			sun.shadow_enabled = false
		elif c is WorldEnvironment:
			var env := (c as WorldEnvironment).environment
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color(0.86, 0.80, 0.95)
			env.ambient_light_energy = 0.85
			env.fog_enabled = false
			env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
			env.glow_bloom = 0.0

func _spawn_box(b: Dictionary) -> void:
	var box: StaticBody3D = MysteryBoxScript.new()
	var speed := str(b["kind"]) == "S"
	box.set("kind", "speed" if speed else "chips")
	box.set("player", player)
	box.set("min_chips", mystery_box_min_chips)
	box.set("max_chips", mystery_box_max_chips)
	box.set("depth", Level.DEPTH)
	box.set("face_x", Level.X_BOX)
	box.name = "OverdriveBox" if speed else "CacheBox"
	box.position = Level.pos(float(b["u"]) + 0.5, float(b["y"]) + 0.5)
	world_root.add_child(box, true)
	if speed:
		box.connect("bumped", _on_speed_box_bumped)

# ---------------------------------------------------------------- exit gate (side view)

## Same EXIT flow as every car (exit_trigger / exit_blocker / exit_sub_label drive car_base's lock, unlock and transition), drawn for
## the side view: a gate frame facing the camera at the end of the line with an energy field across it while it is locked.
func _build_exit() -> void:
	var ex := Node3D.new()
	ex.name = "ExitPortal"
	ex.position = Level.pos(Level.EXIT_U, 0.0)
	add_child(ex)
	var gate_tex := Art.gate()
	Level.sprite(ex, gate_tex, 0.0, 0.0, 0.0).position = Vector3(Level.X_TILE + 0.03, 3.0, 0.0) # 5 m x 6 m, centred on the gate
	_gate_open_glow = _field_quad(ex, Color(0.25, 0.95, 1.0, 0.55))
	_gate_open_glow.visible = false
	var title := _add_label3d(ex, "EXIT", Vector3(0.2, 7.4, 0.0), accent, 124, 0.0085)
	title.rotation.y = PI * 0.5
	title.outline_modulate = Color(0.02, 0.08, 0.12)
	title.outline_size = 14
	exit_sub_label = _add_label3d(ex, "LOCKED", Vector3(0.2, 6.42, 0.0), Color(1.0, 0.86, 0.26), 64, 0.0062)
	exit_sub_label.rotation.y = PI * 0.5
	exit_sub_label.outline_size = 8
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	exit_trigger.position = Level.pos(Level.EXIT_U, 2.0)
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(Level.DEPTH, 4.0, 2.2)
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = StaticBody3D.new()
	exit_blocker.name = "ExitBlocker"
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(Level.DEPTH, 12.0, 0.5)
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = Level.pos(Level.EXIT_U - 1.9, 6.0)
	add_child(exit_blocker)
	_gate_field = _field_quad(exit_blocker, Color(1.0, 0.2, 0.3, 0.6))
	_gate_field.position = Vector3(Level.X_TILE + 0.05, 2.375 - 6.0, -1.9) # back over the gate opening

## The energy field that fills the gate opening (3 m x 4.75 m), scrolled in _process.
func _field_quad(parent: Node3D, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(3.0, 4.75)
	mi.mesh = qm
	var m := Art.mat(Art.field(), false, true)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	m.uv1_scale = Vector3(3.0, 4.75, 1.0)
	mi.material_override = m
	mi.rotation.y = PI * 0.5
	mi.position = Vector3(Level.X_TILE + 0.05, 2.375, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _unlock_exit() -> void:
	var was_locked := exit_locked
	super._unlock_exit()
	if was_locked and _gate_open_glow != null:
		_gate_open_glow.visible = true

# ---------------------------------------------------------------- setup after the HUD exists

func _post_build() -> void:
	_setup_player()
	_setup_camera()
	_setup_pixel_filter()
	_build_boost_hud()
	_warp_flash = ColorRect.new()
	_warp_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_warp_flash.color = Color(1, 1, 1, 0)
	_warp_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_warp_flash)
	_spawn_walkers()
	_spawn_plants()
	for c in Level.CHIPS:
		var chip := Node3D.new()
		chip.set_script(load(DataChips.PICKUP_SCRIPT_PATH))
		chip.set("magnet_radius", 2.2)
		chip.set("is_magenta", int(float(c[0]) * 2.0) % 2 == 1)
		chip.position = Level.pos(float(c[0]), float(c[1]))
		add_child(chip)
	MarioGfx.apply(self) # Graphics Pass (visual only)

func _setup_player() -> void:
	if player == null:
		return
	player.global_position = Level.pos(Level.u_of(player_start.z), player_start.y)
	_safe_pos = player.global_position
	player.set("gravity", course_gravity)
	player.set("jump_velocity", course_jump_velocity)
	player.set("jump_enabled", true)
	var vis := player.get_node_or_null("Visual") as Node3D
	if vis != null:
		vis.rotation.y = PI # face down the line
	_wobble_arm = player.get_node_or_null("CameraPivot/SpringArm3D") as Node3D

func _setup_camera() -> void:
	_cam = Camera3D.new()
	_cam.name = "SideCamera"
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = view_height_m / _view_zoom()
	_cam.near = 0.5
	_cam.far = 140.0
	_cam.rotation.y = PI * 0.5 # looks along -x; screen right is world -z (down the line)
	add_child(_cam)
	_cam_u = _clamp_cam_u(Level.u_of(player.global_position.z) + camera_player_offset if player != null else 8.0)
	_cam_u0 = _cam_u
	_cam_y = camera_height
	_cam.position = Vector3(40.0, _cam_y, Level.z_of(_cam_u))
	_cam.make_current()
	_listener = AudioListener3D.new()
	_listener.name = "SideListener"
	_listener.rotation.y = PI * 0.5
	add_child(_listener)
	_listener.make_current()
	_update_backdrop()

## The pixel filter magnifies the picture by this much to leave room for the wobble's roll at the screen edges; the camera sees
## that much more, so what ends up on screen is exactly view_height_m tall.
func _view_zoom() -> float:
	return 0.975 if wobble_strength > 0.0 else 1.0

func _view_half_width() -> float:
	var vs := get_viewport().get_visible_rect().size
	return view_height_m * 0.5 * (vs.x / maxf(vs.y, 1.0))

func _clamp_cam_u(u: float) -> float:
	var hw := _view_half_width()
	var lo := Level.VIEW_U_MIN + hw
	var hi := Level.VIEW_U_MAX - hw
	return clampf(u, lo, maxf(lo, hi))

## Full-screen filter under every HUD layer: snaps the 3D view to square cells (the pixel look for the models) and carries the
## train-car wobble as a small roll and shift of the picture, so the pixel grid itself stays crisp.
func _setup_pixel_filter() -> void:
	var layer := CanvasLayer.new()
	layer.name = "PixelFilter"
	layer.layer = -5
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable;
uniform float cells_y = 360.0; // cells across the view height; 0 = no pixel snap
uniform float roll = 0.0;
uniform vec2 shift = vec2(0.0);
uniform float zoom = 1.0;
void fragment() {
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 p = SCREEN_UV * res - res * 0.5;
	float c = cos(roll);
	float s = sin(roll);
	p = vec2(c * p.x - s * p.y, s * p.x + c * p.y) * zoom + shift;
	if (cells_y > 0.5) {
		float cell = res.y / cells_y;
		p = (floor(p / cell) + 0.5) * cell;
	}
	vec2 uv = clamp((p + res * 0.5) / res, vec2(0.001), vec2(0.999));
	COLOR = vec4(texture(screen_tex, uv).rgb, 1.0);
}
"""
	_pixel_mat = ShaderMaterial.new()
	_pixel_mat.shader = sh
	rect.material = _pixel_mat
	layer.add_child(rect)

func _build_boost_hud() -> void:
	_boost_label = _make_label(104.0, 140.0, 26, Color(1.0, 0.86, 0.26), Color(0.3, 0.05, 0.25), Control.PRESET_CENTER_TOP)
	_boost_label.visible = false
	_boost_bar_back = ColorRect.new()
	_boost_bar_back.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boost_bar_back.offset_left = -152.0
	_boost_bar_back.offset_right = 152.0
	_boost_bar_back.offset_top = 142.0
	_boost_bar_back.offset_bottom = 154.0
	_boost_bar_back.color = Color(0.12, 0.03, 0.14, 0.9)
	_boost_bar_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boost_bar_back.visible = false
	hud.add_child(_boost_bar_back)
	_boost_bar = ColorRect.new()
	_boost_bar.position = Vector2(2.0, 2.0)
	_boost_bar.size = Vector2(300.0, 8.0)
	_boost_bar.color = Color(1.0, 0.27, 0.75)
	_boost_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boost_bar_back.add_child(_boost_bar)
	# spark trail behind Space Nomad while boosted
	_boost_trail = CPUParticles3D.new()
	_boost_trail.name = "OverdriveTrail"
	_boost_trail.emitting = false
	_boost_trail.amount = 28
	_boost_trail.lifetime = 0.45
	_boost_trail.spread = 25.0
	_boost_trail.initial_velocity_min = 1.0
	_boost_trail.initial_velocity_max = 3.0
	_boost_trail.gravity = Vector3.ZERO
	_boost_trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_boost_trail.emission_box_extents = Vector3(0.05, 0.7, 0.2)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.1875, 0.1875)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = true
	qm.material = m
	_boost_trail.mesh = qm
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.9, 0.3))
	grad.set_color(1, Color(1.0, 0.27, 0.75, 0.0))
	_boost_trail.color_ramp = grad
	add_child(_boost_trail)

# ---------------------------------------------------------------- enemies

func _spawn_walkers() -> void:
	for w in Level.WALKERS:
		var props := {
			"hp": walker_hp, "move_speed": walker_move_speed, "enemy_element": walker_element, "contact_damage": walker_contact_damage,
			"notice_range": walker_notice_range, "face_x": Level.X_ENTITY,
			"patrol_z_min": Level.z_of(float(w[2])), "patrol_z_max": Level.z_of(float(w[1])),
		}
		_spawn_enemy(WalkerScript, props, Level.pos(float(w[0]), 0.0), 0.0, "enemy_shroom_walker", exit_unlock_rule == 1)

func _spawn_plants() -> void:
	var n := 0
	for p in _pipes:
		if int(p["kind"]) != 1:
			continue
		var top: float = p["top"]
		var e := _spawn_enemy(PlantScript, {
			"kind": 0, "snap_range": plant_snap_range, "attack_speed": plant_attack_speed, "model_scale": 1.0, "anim_speed": 1.0,
		}, Level.pos(float(p["u"]), top), PI, "enemy_venus_flytrap", exit_unlock_rule == 1)
		var rm := get_node_or_null("/root/RunManager") # hp is set after spawn here, so RunManager's spawn-time multiplier is re-applied
		e.set("hp", plant_hp * (float(rm.get("enemy_hp_multiplier")) if rm != null and rm.get("enemy_hp_multiplier") != null else 1.0))
		# Scale the whole enemy so it stands plant_height tall and can hide inside its pipe.
		var h := 1.9
		if bool(e.get("_use_model")):
			h = maxf(float(e.get("_model_h")), 0.1)
		elif e.get("_stalk_h") != null:
			h = float(e.get("_stalk_h")) + 0.5
		var want := minf(plant_height, float(p["h"]) - 0.1)
		e.scale = Vector3.ONE * (want / h)
		var st := {"e": e, "top": top, "u": float(p["u"]), "travel": want + 0.1, "state": 0, "t": 0.6 + 0.9 * float(n % 3), "cd": 0.0}
		_plants.append(st)
		_set_plant_out(st, 0.0)
		n += 1

## k: 0 = hidden inside the pipe, 1 = fully out. A hidden flytrap cannot see, bite or be slashed. Out of its pipe it only goes for
## Space Nomad when they are up at its own height (beside a short pipe, or mid-jump): its lunge cannot reach the ground below a
## tall pipe, so standing there is safe.
func _set_plant_out(st: Dictionary, k: float) -> void:
	var e: Node3D = st["e"]
	var top: float = st["top"]
	e.position.y = top - float(st["travel"]) * (1.0 - k)
	var active := k > 0.55
	e.visible = k > 0.02
	var py := player.global_position.y
	var level := py + 1.8 > top - 0.1 and py < top + float(st["travel"]) + 0.3
	e.set("player", player if (active and level) else null)
	if active and bool(e.get("alive")):
		if not e.is_in_group("blade_target"):
			e.add_to_group("blade_target")
	elif e.is_in_group("blade_target"):
		e.remove_from_group("blade_target")

func _update_plants(delta: float) -> void:
	var pu := Level.u_of(player.global_position.z)
	for i in range(_plants.size() - 1, -1, -1):
		var st: Dictionary = _plants[i]
		var e: Node3D = st["e"]
		if not is_instance_valid(e) or not bool(e.get("alive")):
			_plants.remove_at(i)
			continue
		st["t"] = float(st["t"]) - delta
		var move := maxf(plant_move_time, 0.05)
		match int(st["state"]):
			0: # hidden
				if not bool(st.get("hid", false)): # nothing changes while it stays hidden, so apply it once
					_set_plant_out(st, 0.0)
					st["hid"] = true
				if float(st["t"]) <= 0.0 and absf(pu - float(st["u"])) > plant_safe_distance:
					st["state"] = 1
					st["hid"] = false
					st["t"] = move
			1: # rising
				_set_plant_out(st, 1.0 - clampf(float(st["t"]) / move, 0.0, 1.0))
				if float(st["t"]) <= 0.0:
					st["state"] = 2
					st["t"] = plant_up_time
			2: # out: only sinks back between attacks (jungle_enemy State.IDLE = 0)
				_set_plant_out(st, 1.0)
				# Touching it bites too (jungle_enemy's own snap never lands on someone airborne above 1.6 m).
				st["cd"] = maxf(float(st["cd"]) - delta, 0.0)
				var py := player.global_position.y
				var top: float = st["top"]
				if float(st["cd"]) <= 0.0 and absf(pu - float(st["u"])) < plant_touch_radius and py < top + float(st["travel"]) * 0.85 and py + 1.8 > top + 0.25:
					st["cd"] = 1.0
					_on_enemy_hit_player(e)
				if float(st["t"]) <= 0.0 and int(e.get("state")) == 0:
					st["state"] = 3
					st["t"] = move
			_: # sinking
				_set_plant_out(st, clampf(float(st["t"]) / move, 0.0, 1.0))
				if float(st["t"]) <= 0.0:
					st["state"] = 0
					st["t"] = plant_down_time

func _on_enemy_defeated(e: Node3D) -> void:
	if walker_bonus_chips > 0 and is_instance_valid(e) and e.get_script() == WalkerScript:
		_spawn_chip_burst(e.global_position + Vector3(0.0, 0.4, 0.0), walker_bonus_chips)
	super._on_enemy_defeated(e)

## Same hit flow as car_base, with the flytrap's own bite damage (jungle_enemy.gd carries no contact_damage of its own).
func _on_enemy_hit_player(source: Node3D) -> void:
	if source == null or source.get_script() != PlantScript:
		super._on_enemy_hit_player(source)
		return
	if is_exiting or player == null or PlayerHealth.is_dead:
		return
	if not PlayerHealth.damage(plant_bite_damage):
		return
	_show_banner("HIT // -%d HP" % int(plant_bite_damage))
	var away := player.global_position - source.global_position
	away.y = 0.0
	away.x = 0.0
	if away.length_squared() > 0.0001:
		player.velocity += away.normalized() * 5.0
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)

# ---------------------------------------------------------------- movement on the course plane

func _pressed(a: Key, b: Key) -> bool:
	return Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b)

## Runs before the Player's own physics step (parent first). player.gd turns WASD into a direction through its camera pivot's yaw,
## so the car sets that yaw each frame to make A/D run along the course and nothing push off its plane. With only W or S held there
## is nothing for player.gd to walk toward, so the car runs a short stand-in step (gravity, stop, jump) for those frames instead.
func _physics_process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var p := player
	if absf(p.global_position.x - Level.LANE_X) > 0.0001:
		p.global_position.x = Level.LANE_X
	p.velocity.x = 0.0
	if _pivot_cache == null or not is_instance_valid(_pivot_cache):
		_pivot_cache = p.get_node_or_null("CameraPivot") as Node3D
	var pivot := _pivot_cache
	if pivot == null or is_exiting or PlayerHealth.is_dead or not bool(p.get("controls_enabled")):
		p.set_physics_process(true)
		return
	var right := _pressed(KEY_D, KEY_RIGHT)
	var left := _pressed(KEY_A, KEY_LEFT)
	var up := _pressed(KEY_W, KEY_UP)
	var down := _pressed(KEY_S, KEY_DOWN)
	var h := (1.0 if right else 0.0) - (1.0 if left else 0.0)
	var v := (1.0 if down else 0.0) - (1.0 if up else 0.0)
	var clicking := bool(p.get("has_click_target"))
	if h != 0.0:
		_facing = signf(h)
	elif clicking:
		var ct: Vector3 = p.get("click_target")
		if absf(ct.z - p.global_position.z) > 0.2:
			_facing = 1.0 if ct.z < p.global_position.z else -1.0
	var face_angle := PI if _facing > 0.0 else 0.0
	var busy := clicking or bool(p.get("is_rolling")) or bool(p.get("inventory_open")) or bool(p.get("is_sitting"))
	if h != 0.0 or v == 0.0 or busy:
		# yaw that maps the held keys onto the facing direction, at full length even with W or S held too
		pivot.rotation.y = face_angle - (atan2(h, v) if h != 0.0 else PI)
		p.set_physics_process(true)
		if up_key_jumps and up and not busy and p.is_on_floor():
			p.velocity.y = float(p.get("jump_velocity"))
	else:
		pivot.rotation.y = face_angle - PI
		p.set_physics_process(false)
		_stand_in_step(p, delta, up and up_key_jumps)
	_update_warp(p, down)

## One physics frame of "no sideways input" for the player (only W or S held): fall, slow to a stop, jump.
func _stand_in_step(p: CharacterBody3D, delta: float, jump_key: bool) -> void:
	if not p.is_on_floor():
		p.velocity.y -= float(p.get("gravity")) * delta
	p.velocity.z = move_toward(p.velocity.z, 0.0, float(p.get("move_decel")) * delta)
	p.velocity.x = 0.0
	if p.is_on_floor() and (jump_key or Input.is_physical_key_pressed(KEY_SPACE)):
		p.velocity.y = float(p.get("jump_velocity"))
	if Time.get_ticks_msec() >= int(p.get("action_clip_until_msec")):
		var jump_anim: StringName = p.get("jump_anim")
		p.call("_play_clip", jump_anim if (not p.is_on_floor() and jump_anim != &"") else p.get("idle_anim"))
	var vis := p.get_node_or_null("Visual") as Node3D
	if vis != null: # ease the run lean out, as player.gd does when standing
		vis.rotation.x = lerpf(vis.rotation.x, 0.0, 1.0 - exp(-10.0 * delta))
		p.set("_lean", vis.rotation.x)
	p.move_and_slide()

## Click-to-Move scheme: a left click walks to that spot along the course (the side view has no floor to click on).
func _unhandled_input(event: InputEvent) -> void:
	super._unhandled_input(event)
	if player == null or _cam == null:
		return
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	if click_scheme and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not bool(player.get("controls_enabled")) or bool(player.get("inventory_open")):
			return
		var wp := _cam.project_position(event.position, 40.0)
		player.set("click_target", Vector3(Level.LANE_X, player.global_position.y, wp.z))
		player.set("has_click_target", true)
		player.set("click_stuck_time", 0.0)
		player.set("_click_auto_attacked", false)

## The blade swings the way Space Nomad faces along the course (player.gd faces "camera forward", which the car points there).
func _try_slash() -> void:
	if player != null:
		var pivot := player.get_node_or_null("CameraPivot") as Node3D
		if pivot != null:
			pivot.rotation.y = (PI if _facing > 0.0 else 0.0) - PI
	super._try_slash()

## Slash arc for the side view: the same arc shader and timing as car_base, stood upright so it reads as a sweep in front of
## Space Nomad instead of lying edge-on to the camera.
func _spawn_slash_arc(dir_sign: float) -> void:
	var fz := -1.0 if _facing > 0.0 else 1.0
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(4.6, 4.6)
	var mat := ShaderMaterial.new()
	mat.shader = arc_shader
	mat.set_shader_parameter("dir", dir_sign)
	mat.set_shader_parameter("tint", Elements.slash_tint())
	mat.set_shader_parameter("progress", 0.0)
	qm.material = mat
	mi.mesh = qm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# quad normal toward the camera (+x), its top edge toward the facing side: the arc is centred on the facing direction
	mi.global_transform = Transform3D(Basis(Vector3(0.0, fz, 0.0), Vector3(0.0, 0.0, fz), Vector3(1.0, 0.0, 0.0)),
		player.global_position + Vector3(0.7, 1.0, fz * 0.35))
	var tw := create_tween()
	tw.tween_method(func(val: float) -> void: mat.set_shader_parameter("progress", val), 0.0, 1.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)

# ---------------------------------------------------------------- warp pipes

func _warp_pipe_under(p: CharacterBody3D) -> Dictionary:
	if not p.is_on_floor():
		return {}
	var pu := Level.u_of(p.global_position.z)
	for pipe in _pipes:
		if int(pipe["kind"]) == 2 and absf(pu - float(pipe["u"])) < 0.75 and absf(p.global_position.y - float(pipe["top"])) < 0.2:
			return pipe
	return {}

func _update_warp(p: CharacterBody3D, down: bool) -> void:
	var pipe := _warp_pipe_under(p)
	var on_pipe := not pipe.is_empty()
	if on_pipe != _on_warp_pipe:
		_on_warp_pipe = on_pipe
		if on_pipe:
			_set_key_prompt("PRESS S TO RIDE THE WARP PIPE")
		else:
			_set_prompt(_start_prompt() if exit_locked else "WALK INTO THE EXIT PORTAL")
	var pressed := down and not _s_was_down
	_s_was_down = down
	_warp_wait = maxf(_warp_wait - get_physics_process_delta_time(), 0.0)
	if not on_pipe or not pressed or _warp_wait > 0.0:
		return
	for other in _pipes:
		if other != pipe and int(other["kind"]) == 2 and int(other["warp"]) == int(pipe["warp"]):
			p.global_position = Level.pos(float(other["u"]), float(other["top"]) + 0.05)
			p.velocity = Vector3(0.0, 4.0, 0.0)
			_safe_pos = p.global_position
			_warp_wait = warp_cooldown
			_cam_u = _clamp_cam_u(float(other["u"]))
			_show_banner("WARP!")
			_warp_flash.color = Color(1.0, 0.8, 0.95, 0.85)
			create_tween().tween_property(_warp_flash, "color:a", 0.0, 0.45)
			return

# ---------------------------------------------------------------- overdrive (speed boost)

func _on_speed_box_bumped(_box: Node3D) -> void:
	_start_boost()

## Doubles move speed for speed_boost_seconds. Stack-safe: the base speed is captured only when no boost is running, so a second
## box just refills the timer. health_hud.gd owns the walk / sprint speed (it rewrites player.move_speed from its own base every
## frame), so the boost scales that base; sprinting still multiplies on top as usual.
func _start_boost() -> void:
	if health_hud == null or player == null:
		return
	if _boost_left <= 0.0:
		var base = health_hud.get("_base_speed")
		if base == null:
			return
		_boost_base_speed = float(base)
		_boost_base_accel = float(player.get("move_accel"))
		_boost_base_decel = float(player.get("move_decel"))
		var k := maxf(speed_boost_multiplier, 1.0)
		health_hud.set("_base_speed", _boost_base_speed * k)
		player.set("move_accel", _boost_base_accel * k)
		player.set("move_decel", _boost_base_decel * k)
	_boost_left = maxf(speed_boost_seconds, 0.1)
	_boost_label.visible = true
	_boost_bar_back.visible = true
	_boost_trail.emitting = true
	_show_banner("OVERDRIVE // SPEED x%s" % str(snappedf(speed_boost_multiplier, 0.1)).trim_suffix(".0"))

func _end_boost() -> void:
	if _boost_left <= 0.0 and not _boost_label.visible:
		return
	_boost_left = 0.0
	if health_hud != null and is_instance_valid(health_hud):
		health_hud.set("_base_speed", _boost_base_speed)
	if player != null and is_instance_valid(player):
		player.set("move_accel", _boost_base_accel)
		player.set("move_decel", _boost_base_decel)
	_boost_label.visible = false
	_boost_bar_back.visible = false
	_boost_trail.emitting = false

func _update_boost(delta: float) -> void:
	if _boost_left <= 0.0:
		return
	_boost_left -= delta
	if _boost_left <= 0.0:
		_end_boost()
		_show_banner("OVERDRIVE SPENT")
		return
	_boost_label.text = "OVERDRIVE x%s  //  %.1f s" % [str(snappedf(speed_boost_multiplier, 0.1)).trim_suffix(".0"), _boost_left]
	_boost_bar.size.x = 300.0 * clampf(_boost_left / maxf(speed_boost_seconds, 0.1), 0.0, 1.0)
	var warn := _boost_left < 3.0 and fmod(_boost_left, 0.4) < 0.2
	_boost_bar.color = Color(1.0, 0.86, 0.26) if warn else Color(1.0, 0.27, 0.75)
	_boost_trail.global_position = player.global_position + Vector3(0.3, 0.9, 0.0)
	_boost_trail.direction = Vector3(0.0, 0.1, _facing) # sparks stream out behind

func _exit_tree() -> void:
	if _boost_left > 0.0:
		_end_boost()

# ---------------------------------------------------------------- per-frame

func _process(delta: float) -> void:
	super._process(delta)
	_time += delta
	_update_camera(delta)
	if _gate_field != null and is_instance_valid(_gate_field):
		(_gate_field.material_override as StandardMaterial3D).uv1_offset.y = fmod(_time * 0.6, 1.0)
	if _gate_open_glow != null and _gate_open_glow.visible:
		(_gate_open_glow.material_override as StandardMaterial3D).uv1_offset.y = fmod(-_time * 1.2, 1.0)

func _process_car(delta: float) -> void:
	_update_plants(delta)
	_update_boost(delta)
	var pu := Level.u_of(player.global_position.z)
	# last solid ground, for the pit respawn
	if player.is_on_floor() and absf(player.global_position.y) < 0.2 and Level.over_ground(pu, 1.2):
		_safe_pos = Vector3(Level.LANE_X, 0.05, player.global_position.z)
	if player.global_position.y < -pit_depth:
		_fell_in_pit()
	if exit_locked and exit_unlock_rule == 0 and pu >= Level.EXIT_U - exit_unlock_distance:
		_unlock_exit()

func _fell_in_pit() -> void:
	var hurt := PlayerHealth.damage(pit_damage)
	if PlayerHealth.is_dead:
		return
	player.global_position = _safe_pos
	player.velocity = Vector3.ZERO
	_show_banner("FELL OFF THE LINE // -%d HP" % int(pit_damage) if hurt else "BACK ON THE LINE")

func _update_camera(delta: float) -> void:
	if _cam == null or player == null or not is_instance_valid(player):
		return
	var art_px := 1.0 / float(Art.PX)
	var target_u := _clamp_cam_u(Level.u_of(player.global_position.z) + camera_player_offset)
	var target_y := camera_height + maxf(player.global_position.y - camera_rise_start, 0.0) * 0.9
	var k := 1.0 - exp(-camera_follow_speed * delta)
	_cam_u = target_u # locked on the player sideways: no easing, so they never drift off their spot on screen
	_cam_y = lerpf(_cam_y, target_y, k)
	# whole art pixels only, so the tile art never shimmers as it scrolls
	_cam.position = Vector3(40.0, snappedf(_cam_y, art_px), Level.z_of(snappedf(_cam_u, art_px)))
	if _listener != null:
		_listener.position = Vector3(6.0, _cam.position.y, _cam.position.z)
	_update_backdrop()
	if _pixel_mat != null:
		var zoom := _view_zoom()
		_cam.size = view_height_m / zoom
		var src_px_per_m := float(get_window().size.y) / maxf(_cam.size, 0.1)
		_pixel_mat.set_shader_parameter("cells_y", _cam.size * float(pixel_cells_per_meter))
		var roll := 0.0
		var shift := Vector2.ZERO
		if _wobble_arm != null and is_instance_valid(_wobble_arm):
			# train_car_wobble.gd rocks the player's spring arm; read it and rock the side view by the same amounts
			roll = _wobble_arm.rotation.z * wobble_strength
			shift = Vector2(_wobble_arm.position.x, _wobble_arm.position.y + tan(_wobble_arm.rotation.x) * 4.6) * src_px_per_m * wobble_strength
		_pixel_mat.set_shader_parameter("roll", roll)
		_pixel_mat.set_shader_parameter("shift", shift)
		_pixel_mat.set_shader_parameter("zoom", zoom)

## Parallax: each backdrop layer follows the camera by its factor (1 = glued to the view, lower = slides past sooner).
func _update_backdrop() -> void:
	if _cam == null:
		return
	var art_px := 1.0 / float(Art.PX)
	var cam_u := Level.u_of(_cam.position.z)
	var mid_u := (Level.VIEW_U_MIN + Level.VIEW_U_MAX) * 0.5
	for l in _layers:
		var node: Node3D = l["node"]
		var f: float = l["factor"]
		var u := 0.0
		if l.has("pinned"): # the sun: fixed on screen, drifting slightly as the car travels
			u = cam_u + float(l["offset"]) - (cam_u - _cam_u0) * (1.0 - f)
		elif l.has("offset"): # clouds: spaced along a loop that wraps well off screen
			var rel := float(l["offset"]) - float(l["drift"]) * _time + (cam_u - _cam_u0) * f - cam_u
			u = cam_u + fposmod(rel + 30.0, 133.0) - 30.0
		else:
			u = cam_u * f + mid_u * (1.0 - f)
		node.position.z = Level.z_of(snappedf(u, art_px))
		if bool(l["follow_y"]):
			node.position.y = _cam.position.y
