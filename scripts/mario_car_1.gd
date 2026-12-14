extends "res://scripts/car_base.gd"
## Warp-Pipe Platform Car (mario_car_1; the id is the project's own name -- the car itself is an ORIGINAL pipe-and-mushroom platform
## course with no licensed characters, names, art or music). Element: Earth.
## Bright sunny course: floating crate platforms (jump up, Data Chips on top), Warp Pipes in linked pairs (jump onto a pipe's rim to be
## sent to its partner) and Shroom Walkers (enemy_shroom_walker, shroom_enemy.gd) that march and hop along their lanes and drop Data
## Chips. Clear every Shroom Walker to unlock EXIT.
## Tune from the Inspector: shroom_move_speed, shroom_count, shroom_hp, shroom_element, shroom_bonus_chips, pipe_warp_cooldown.
## Optional model files (front +Z, feet at y=0): res://assets/enemies/shroom_walker.glb

const MysteryBoxScript := preload("res://scripts/mystery_box.gd")
const ShroomScript := preload("res://scripts/shroom_enemy.gd")

## Lanes: [x, z_start, z_end] -- each Shroom Walker patrols one lane segment along z.
const LANES := [
	[-4.2, 12.0, -2.0], [4.2, 8.0, -8.0], [-1.4, 2.0, -12.0], [1.6, -4.0, -20.0], [-4.4, -8.0, -21.0], [4.0, -14.0, -22.0],
	[0.0, 14.0, 6.0], [-3.0, -3.0, -16.0],
]
## Warp pipes: [x, z, pair id]. Two pipes sharing a pair id are linked.
const PIPES := [
	[-5.2, 14.0, 0], [5.2, -14.0, 0],
	[5.2, 6.0, 1], [-5.2, -19.0, 1],
]
## Floating platforms: [x, z, y-top, width, depth]. Tops stay under the 1.6 m jump height.
const PLATFORMS := [
	[-3.2, 10.0, 0.9, 2.4, 1.6], [0.0, 4.0, 1.2, 2.0, 1.6], [3.0, -1.0, 0.9, 2.4, 1.6],
	[-2.6, -8.0, 1.2, 2.0, 1.6], [2.0, -12.0, 0.9, 2.4, 1.6], [-1.0, -17.0, 1.2, 2.4, 1.6],
]

@export_group("Warp Pipe Course")
## Patrol speed (m/s) of Shroom Walkers.
@export var shroom_move_speed: float = 2.4
@export_range(1, 8) var shroom_count: int = 6
## Hits a Shroom Walker takes (blade_damage 1.0 per slash).
@export var shroom_hp: float = 2.0
@export_enum("Fire", "Water", "Earth") var shroom_element: String = "Earth"
## Extra Data Chips dropped on top of the normal 1-3 when a Shroom Walker is defeated.
@export var shroom_bonus_chips: int = 1
@export var shroom_hop_height: float = 0.35
## Seconds before a warp pipe can send the player again.
@export var pipe_warp_cooldown: float = 1.2
## Data Chips resting on each floating platform.
@export var platform_chips: int = 2
## Floating brown Mystery Boxes: hit with the blade or jump into one from below to break it and pop out Data Chips.
@export_range(0, 16) var mystery_box_count: int = 8
@export var mystery_box_min_chips: int = 2
@export var mystery_box_max_chips: int = 5
## Height (m) of a box's underside; the default is reachable by a normal jump.
@export var mystery_box_height: float = 2.3

var pipe_nodes: Array = [] # each: {"pos": Vector3, "pair": int, "trigger": Area3D}
var _warp_ready_at_msec: int = 0
var _warp_flash: ColorRect
var _warp_wait_leave: Area3D

func _init() -> void:
	car_element = "Earth"
	car_display_name = "WARP PIPE CAR"

func _init_theme() -> void:
	car_title = "PIPE COURSE"
	accent = Color(1.9, 1.5, 0.3)
	sky_top = Color(0.3, 0.6, 1.0)
	sky_horizon = Color(0.8, 0.92, 1.0)
	fog_color = Color(0.7, 0.85, 1.0)
	fog_density = 0.004
	light_color = Color(1.0, 0.97, 0.85)
	light_energy = 1.0
	ambient_energy = 1.0
	wall_color = Color(0.5, 0.75, 0.95)
	floor_color = Color(0.35, 0.72, 0.28)
	hit_text_color = Color(1.0, 0.9, 0.3)
	has_ceiling = false

func _start_prompt() -> String:
	return "JUMP ONTO A WARP PIPE TO WARP // CLEAR THE SHROOM WALKERS"

func _counter_text() -> String:
	return "EXIT LOCKED // SHROOMS LEFT %d" % _mobs_left()

func _build_world() -> void:
	_build_shell(true)
	# Checkerboard lawn stripes.
	var stripe := _std(Color(0.3, 0.64, 0.24), 0.9, 0.0)
	var z := Z_MAX - 1.0
	while z > Z_MIN + 1.0:
		_add_box(world_root, Vector3(0.0, 0.012, z), Vector3(CORRIDOR_HALF_WIDTH * 2.0 - 0.4, 0.02, 1.4), stripe, false)
		z -= 2.8
	# Painted hills + clouds on the far end and ceiling-less sky.
	var hill := _std(Color(0.3, 0.7, 0.35), 0.9, 0.0)
	for hp in [Vector3(-3.5, 0.0, Z_MIN + 0.6), Vector3(3.0, 0.0, Z_MIN + 0.6)]:
		_add_sphere(world_root, Vector3(hp.x * LAYOUT_SCALE, hp.y, hp.z), 2.6, hill, 1.0)
	var cloud := _neon(Color(1.0, 1.0, 1.0))
	for i in 5:
		var c := Node3D.new()
		c.position = Vector3((-4.0 + i * 2.2) * LAYOUT_SCALE, 6.0 + (i % 2) * 0.6, 12.0 - i * 18.0)
		world_root.add_child(c)
		_add_sphere(c, Vector3.ZERO, 0.8, cloud, 0.6)
		_add_sphere(c, Vector3(0.9, -0.1, 0.0), 0.6, cloud, 0.6)
		_add_sphere(c, Vector3(-0.9, -0.1, 0.0), 0.6, cloud, 0.6)
	# Platforms.
	var crate := _std(Color(0.95, 0.6, 0.15), 0.6, 0.0)
	var crate_trim := _std(Color(0.55, 0.3, 0.08), 0.7, 0.0)
	for p in PLATFORMS:
		var top: float = p[2]
		var w: float = p[3]
		var d: float = p[4]
		var px: float = float(p[0]) * LAYOUT_SCALE
		var pzz: float = _pz(float(p[1]))
		var h := _add_box(world_root, Vector3(px, top - 0.25, pzz), Vector3(w, 0.5, d), crate, true)
		_add_box(h, Vector3(0.0, 0.2, 0.0), Vector3(w + 0.08, 0.1, d + 0.08), crate_trim, false)
		_add_box(world_root, Vector3(px, top * 0.5 - 0.25, pzz), Vector3(0.3, top - 0.5, 0.3), crate_trim, true)
	# Pipes.
	var pipe_mat := _std(Color(0.1, 0.7, 0.75), 0.35, 0.2)
	var rim_mat := _std(Color(0.05, 0.5, 0.58), 0.3, 0.3)
	for pp in PIPES:
		var pos := _pv(Vector3(float(pp[0]), 0.0, float(pp[1])))
		_add_cyl(world_root, pos + Vector3(0.0, 0.6, 0.0), 0.7, 1.2, pipe_mat, true)
		_add_cyl(world_root, pos + Vector3(0.0, 1.28, 0.0), 0.85, 0.26, rim_mat, true)
		_add_cyl(world_root, pos + Vector3(0.0, 1.42, 0.0), 0.55, 0.04, _neon(Color(0.0, 0.0, 0.0)), false)
		var tr := Area3D.new()
		tr.position = pos + Vector3(0.0, 1.7, 0.0)
		var cs := CollisionShape3D.new()
		var shp := CylinderShape3D.new()
		shp.radius = 0.55
		shp.height = 0.8
		cs.shape = shp
		tr.add_child(cs)
		world_root.add_child(tr)
		pipe_nodes.append({"pos": pos, "pair": int(pp[2]), "trigger": tr})
		_add_label3d(world_root, "WARP %s" % char(65 + int(pp[2])), pos + Vector3(0.0, 2.7, 0.0), accent, 64, 0.01).billboard = BaseMaterial3D.BILLBOARD_ENABLED

func _post_build() -> void:
	# Warp flash overlay.
	_warp_flash = ColorRect.new()
	_warp_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_warp_flash.color = Color(1, 1, 1, 0)
	_warp_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_warp_flash)
	var n := clampi(shroom_count, 1, LANES.size())
	for i in n:
		var ln: Array = LANES[i]
		var z0: float = _pz(float(ln[1]))
		var z1: float = _pz(float(ln[2]))
		var props := {
			"hp": shroom_hp,
			"move_speed": shroom_move_speed,
			"hop_height": shroom_hop_height,
			"enemy_element": shroom_element,
			"bounds": Rect2(-(CORRIDOR_HALF_WIDTH - 0.7), minf(z0, z1), (CORRIDOR_HALF_WIDTH - 0.7) * 2.0, absf(z1 - z0)),
		}
		var e := _spawn_enemy(ShroomScript, props, Vector3(float(ln[0]) * LAYOUT_SCALE, 0.0, lerpf(z0, z1, 0.3)), 0.0, "enemy_shroom_walker")
		e.set("march_dir", -1.0 if z1 < z0 else 1.0)
	_spawn_mystery_boxes()
	# Data Chips resting on the platforms.
	for p in PLATFORMS:
		for k in platform_chips:
			var chip := Node3D.new()
			chip.set_script(load(DataChips.PICKUP_SCRIPT_PATH))
			chip.set("magnet_radius", DataChips.chip_magnet_radius)
			chip.set("is_magenta", k % 2 == 1)
			chip.position = Vector3(float(p[0]) * LAYOUT_SCALE + (k - (platform_chips - 1) * 0.5) * 0.6, float(p[2]) + 0.35, _pz(float(p[1])))
			add_child(chip)

func _spawn_mystery_boxes() -> void:
	var xs := [-3.0, 2.5, -1.0, 3.8, -3.8, 0.8, 3.0, -2.0]
	for i in mystery_box_count:
		var t := 0.0 if mystery_box_count <= 1 else float(i) / float(mystery_box_count - 1)
		var b: Node3D = MysteryBoxScript.new()
		b.set("player", player)
		b.set("min_chips", mystery_box_min_chips)
		b.set("max_chips", mystery_box_max_chips)
		b.name = "MysteryBox%d" % (i + 1)
		b.position = Vector3(float(xs[i % xs.size()]) * LAYOUT_SCALE, mystery_box_height + 0.5, _pz(lerpf(11.0, -21.0, t)))
		add_child(b)

func _on_enemy_defeated(e: Node3D) -> void:
	if shroom_bonus_chips > 0 and is_instance_valid(e):
		_spawn_chip_burst(e.global_position + Vector3(0.0, 0.4, 0.0), shroom_bonus_chips)
	super._on_enemy_defeated(e)

func _process_car(_delta: float) -> void:
	if Time.get_ticks_msec() < _warp_ready_at_msec:
		return
	if _warp_wait_leave != null:
		if _warp_wait_leave.overlaps_body(player):
			return # still standing on the arrival pipe: step off before it can warp again
		_warp_wait_leave = null
	for pn in pipe_nodes:
		var tr: Area3D = pn["trigger"]
		if tr.overlaps_body(player):
			_warp_from(pn)
			return

func _warp_from(src: Dictionary) -> void:
	for pn in pipe_nodes:
		if pn != src and int(pn["pair"]) == int(src["pair"]):
			var dest: Vector3 = pn["pos"]
			player.global_position = dest + Vector3(0.0, 1.6, 0.0)
			player.velocity = Vector3(0.0, 2.0, 0.0)
			_warp_wait_leave = pn["trigger"]
			_warp_ready_at_msec = Time.get_ticks_msec() + int(pipe_warp_cooldown * 1000.0)
			_show_banner("WARP!")
			_warp_flash.color = Color(1.0, 1.0, 0.8, 0.8)
			create_tween().tween_property(_warp_flash, "color:a", 0.0, 0.4)
			return
