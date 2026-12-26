extends "res://scripts/car_base.gd"
## Lava Car (lava_car_1) -- volcanic platforming car. Element: Fire.
## A long arched train cavern of riveted steel ribs flooded with molten lava. Space Nomad crosses it by jumping between safe
## ground: basalt pillars, steel caisson posts and broken grated catwalks. Every `safe_platform_count` stretch ends on a
## larger safe platform (rock island or framed steel deck) where a small pack of volcanic enemies waits (lava_enemy.gd:
## Magma Frogs, Magma Brutes, Cinder Fiends). Clear the platform (its beacon turns cyan), jump on, repeat, up to the EXIT
## bulkhead at the far end, which opens once every enemy is down.
## Lava: touching it burns for `lava_touch_damage`, pops Space Nomad up and puts them back on the last safe platform they
## stood on (no soft-lock). A jump taken while sprinting with Over Charge gets `lava_jump_assist_impulse` extra lift.
## Kept from car_base.gd: Laser Light Blade (knife slash + hit marker, Elements 1.5x triangle incl. Earth / Poison colours),
## Over Charge HUD, DATA CHIPS counter, room-entry banner, EXIT flow. train_car_wobble stays a node in the .tscn.
## Geometry kit: lava_cavern_builder.gd. Materials / shaders: lava_materials.gd.

const LavaEnemy := preload("res://scripts/lava_enemy.gd")
const LavaMaterials := preload("res://scripts/lava_materials.gd")
const Kit := preload("res://scripts/lava_cavern_builder.gd")
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")

## Molten surface height; anything below LAVA_Y + 0.15 counts as touching lava.
const LAVA_Y := -1.1
## Hidden floor under the lava (stops a fall so the touch can be handled cleanly).
const LAVA_FLOOR_Y := -1.65
const SPRING_Y := 5.4
const RIB_SPACING := 6.0
## Fixed seed: the course has the same shape every visit (enemy picks stay random).
const LAYOUT_SEED := 90417
const RESPAWN_DELAY := 0.55

@export_group("Lava Car")
## Metres the entrance/exit rock lip is raised over the steel floor slab (stops the floor z-fighting through the rock).
@export_range(0.0, 0.2, 0.005) var rock_floor_offset: float = 0.03
## Overall room size (1 = standard car, 26 m wide, ~90 m long). Bigger = wider cavern and a longer run; platform sizes and jump
## gaps stay the same so every jump stays makeable.
@export_range(0.75, 1.6, 0.05) var lava_car_scale: float = 1.0
## Number of larger safe platforms (fight stops) between the entrance and the EXIT.
@export_range(2, 10) var safe_platform_count: int = 5
## Enemies placed on each safe platform (random between min and max, 0..4).
@export_range(0, 4) var enemies_per_platform_min: int = 2
@export_range(0, 4) var enemies_per_platform_max: int = 3
## How much of each platform the enemies are confined to (0 = anywhere on the platform, 1 = a tight third of it). Each platform
## picks a different zone (left, right, far, near, a corner, or everywhere), never the same one twice in a row.
@export_range(0.0, 1.0, 0.05) var enemy_spawn_zone_bias: float = 0.6
## Damage for each touch of the lava (then a respawn on the last safe platform).
@export var lava_touch_damage: float = 15.0
## Extra upward speed (m/s) added to a jump taken while sprinting with Over Charge (Shift). 0 = off.
@export var lava_jump_assist_impulse: float = 1.4
## Data Chips dropped by each defeated lava enemy (random between min and max).
@export_range(0, 6) var lava_chip_reward_min: int = 1
@export_range(0, 6) var lava_chip_reward_max: int = 3
@export_group("Lava Car Enemies")
## Multiplies every lava enemy's hit points (Frog 3, Fiend 3, Brute 7 at 1.0).
@export var enemy_hp_scale: float = 1.0
@export_enum("Fire", "Water", "Earth") var enemy_element: String = "Fire"

@export_group("Graphics Pass")
## Master switch and quality tier (0 off, 1 low, 2 medium, 3 high) for the Graphics Pass on this car (graphics_kit.gd). Visual only.
@export var graphics_pass_enabled: bool = true
@export_range(0, 3) var graphics_quality_tier: int = 2
@export_range(0.0, 1.0, 0.01) var color_grade_strength: float = 0.7
@export_range(0.0, 2.0, 0.05) var procedural_detail_density: float = 1.0
@export_range(0.0, 2.0, 0.05) var ambient_particle_amount: float = 1.0
@export_range(0.0, 1.0, 0.01) var enemy_rim_strength: float = 0.5
@export_range(0.0, 3.0, 0.05) var volumetric_fog_scale: float = 1.0

var _hw: float = CORRIDOR_HALF_WIDTH
var _z_end: float = Z_MIN
var _exit_z: float = EXIT_Z
var _za: float = 0.0
var _zb: float = 0.0
var _rng := RandomNumberGenerator.new()
var _platforms: Array = [] # {"rect": Rect2 (x, z), "top": float, "respawn": Vector3}
var _last_spawn_zone: int = -1
var _zones: Array = [] # {"rect", "top", "enemies": Array, "cleared": bool, "lamp_mat", "lamp_light"}
var _rib_z: Array[float] = []
var _chain_xf: Array = []
var _lava_lights: Array[OmniLight3D] = []
var _bubbles: Array = [] # {"mi": MeshInstance3D, "t": float, "dur": float, "r": float}
var _safe_point: Vector3 = Vector3(0.0, 0.05, 14.0)
var _respawning: bool = false
var _respawn_t: float = 0.0
var _assist_used: bool = false
var _flash_tween: Tween
var _door_l: Node3D
var _door_r: Node3D
var _gate_lamps: Array[StandardMaterial3D] = []
var _gate_light: OmniLight3D

func _init() -> void:
	car_element = "Fire"
	car_display_name = "ENTERING: LAVA CAR"

func _init_theme() -> void:
	car_title = "LAVA CAR"
	accent = Color(2.4, 0.8, 0.12)
	sky_top = Color(0.05, 0.015, 0.01)
	sky_horizon = Color(0.3, 0.08, 0.03)
	fog_color = Color(0.45, 0.15, 0.05)
	fog_density = 0.004
	light_color = Color(1.0, 0.62, 0.42)
	light_energy = 0.3
	ambient_energy = 0.4
	wall_color = Color(0.17, 0.12, 0.11)
	floor_color = Color(0.1, 0.07, 0.065)
	hit_text_color = Color(1.0, 0.55, 0.2)
	has_ceiling = true
	var s := clampf(lava_car_scale, 0.75, 1.6)
	_hw = CORRIDOR_HALF_WIDTH * s
	_z_end = Z_MAX - (Z_MAX - Z_MIN) * s
	_exit_z = _z_end + (EXIT_Z - Z_MIN)
	_za = Z_MAX - 8.5
	_zb = _z_end + 10.0

func _start_prompt() -> String:
	return "JUMP THE SAFE PLATFORMS // SPRINT-JUMP CLEARS WIDE GAPS"

func _counter_text() -> String:
	return "EXIT SEALED // VOLCANIC FOES LEFT %d" % _mobs_left()

func _hidden_chest_pos() -> Vector3:
	return Vector3(_hw - 2.0, 0.0, _z_end + 2.0)

func _spawn_hidden_chest() -> void:
	HiddenChest.spawn(self, _hidden_chest_pos(), 0.6, Rect2(-_hw + 1.5, _z_end + 1.5, (_hw - 1.5) * 2.0, (Z_MAX - 1.5) - (_z_end + 1.5)))

## Used by player.gd click-to-move auto-jump: true where standing would burn.
func is_damaging_at(p: Vector3) -> bool:
	return p.y < LAVA_Y + 0.3

# ---------------------------------------------------------------- environment

func _build_environment() -> void:
	super._build_environment()
	for c in get_children():
		if c is WorldEnvironment:
			var env := (c as WorldEnvironment).environment
			env.background_mode = Environment.BG_COLOR
			env.background_color = Color(0.03, 0.012, 0.008)
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color(0.55, 0.3, 0.2)
			env.ambient_light_energy = 0.32
			env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
			env.fog_light_color = fog_color
			env.fog_density = fog_density
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = 0.011
			env.volumetric_fog_albedo = Color(0.9, 0.62, 0.48)
			env.volumetric_fog_emission = Color(0.3, 0.07, 0.01)
			env.volumetric_fog_emission_energy = 0.5
			env.volumetric_fog_length = 52.0
			env.volumetric_fog_anisotropy = 0.35
			env.glow_enabled = true
			env.glow_intensity = 0.85
			env.glow_bloom = 0.06
			env.glow_hdr_threshold = 1.15
			env.ssao_enabled = true
			env.ssao_radius = 1.4
			env.ssao_intensity = 1.8
			env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
			env.tonemap_exposure = 1.05
		elif c is DirectionalLight3D:
			var key := c as DirectionalLight3D
			key.rotation_degrees = Vector3(-72.0, 25.0, 0.0)
			key.light_color = light_color
			key.light_energy = light_energy

# ---------------------------------------------------------------- world

func _build_world() -> void:
	_rng.seed = LAYOUT_SEED
	var z := Z_MAX - 2.0
	while z > _z_end + 1.0:
		_rib_z.append(z)
		z -= RIB_SPACING
	_build_shell_arch()
	_build_lava()
	_build_course()
	_build_wall_bays()
	_build_overhead()
	_build_entrance_hatch()
	Kit.chain_multimesh(world_root, _chain_xf)
	_build_atmosphere()

func _rise() -> float:
	return _hw * 0.45

## Cross-section of the car: vertical walls up to SPRING_Y, then an elliptical arch. inset moves it toward the centre.
func _profile(inset: float) -> PackedVector2Array:
	var hw := _hw - inset
	var rise := _rise() - inset
	var pts := PackedVector2Array()
	pts.append(Vector2(-hw, LAVA_FLOOR_Y - 1.5))
	var steps := 22
	for i in steps + 1:
		var a := PI - PI * float(i) / float(steps)
		pts.append(Vector2(cos(a) * hw, SPRING_Y + sin(a) * rise))
	pts.append(Vector2(hw, LAVA_FLOOR_Y - 1.5))
	return pts

## Half-width of the arch (minus inset) at height y.
func _arch_x(y: float, inset: float) -> float:
	if y <= SPRING_Y:
		return _hw - inset
	var s := clampf((y - SPRING_Y) / maxf(_rise() - inset, 0.1), -1.0, 1.0)
	return cos(asin(s)) * (_hw - inset)

func _build_shell_arch() -> void:
	var skin := LavaMaterials.steel_material(false, Vector2(1.6, 1.15), 0.5)
	Kit.add_mesh(world_root, Kit.extrude_profile(_profile(0.0), _z_end, Z_MAX), skin, Transform3D.IDENTITY, false)
	var bulk := LavaMaterials.steel_material(false, Vector2(1.3, 1.6), 0.55, Color(0.17, 0.16, 0.155))
	var closed := _profile(0.0)
	Kit.add_mesh(world_root, Kit.profile_cap(closed, Z_MAX), bulk, Transform3D.IDENTITY, false)
	Kit.add_mesh(world_root, Kit.profile_cap(closed, _z_end), bulk, Transform3D.IDENTITY, false)
	var length := Z_MAX - _z_end
	var zc := (Z_MAX + _z_end) * 0.5
	for sd in [-1.0, 1.0]:
		Kit.collider_box(world_root, Transform3D(Basis.IDENTITY, Vector3(float(sd) * (_hw + 0.2), 6.0, zc)), Vector3(0.4, 16.0, length + 1.0))
	Kit.collider_box(world_root, Transform3D(Basis.IDENTITY, Vector3(0.0, 6.0, Z_MAX + 0.2)), Vector3(_hw * 2.0 + 1.0, 16.0, 0.4))
	Kit.collider_box(world_root, Transform3D(Basis.IDENTITY, Vector3(0.0, 6.0, _z_end - 0.2)), Vector3(_hw * 2.0 + 1.0, 16.0, 0.4))
	# Ribs: steel I-beams following the arch, with riveted foot plates at the lava line.
	var rib := LavaMaterials.steel_material(false, Vector2(2.4, 0.4), 0.55, Color(0.16, 0.15, 0.145))
	var beam := LavaMaterials.steel_material(true, Vector2(0.9, 2.6), 0.5, Color(0.16, 0.15, 0.145))
	var rib_profile := _profile(0.02)
	for rz in _rib_z:
		Kit.i_beam_rib(world_root, rib_profile, rz, 0.46, 0.38, rib, Vector2(0.0, SPRING_Y))
		for sd in [-1.0, 1.0]:
			var s: float = sd
			Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(s * (_hw - 0.5), LAVA_Y + 0.2, rz)), Vector3(0.7, 0.9, 0.8), beam)
			# knee brace from wall to rib under the springline
			var a := Vector3(s * (_hw - 0.05), SPRING_Y - 1.6, rz - 0.9)
			var b := Vector3(s * (_hw - 0.45), SPRING_Y - 0.2, rz)
			Kit.box(world_root, Transform3D(Kit.basis_y_along(b - a), (a + b) * 0.5), Vector3(0.12, a.distance_to(b), 0.12), beam)
			var a2 := Vector3(s * (_hw - 0.05), SPRING_Y - 1.6, rz + 0.9)
			Kit.box(world_root, Transform3D(Kit.basis_y_along(b - a2), (a2 + b) * 0.5), Vector3(0.12, a2.distance_to(b), 0.12), beam)
	# Purlins: lengthwise beams riding the arch between the ribs.
	for ang in [0.35, 0.75, 1.15, 1.57, 1.99, 2.39, 2.79]:
		var a3: float = ang
		var p := Vector2(cos(a3) * (_hw - 0.42), SPRING_Y + sin(a3) * (_rise() - 0.42))
		var bas := Basis(Vector3.BACK, a3 - PI * 0.5)
		Kit.box(world_root, Transform3D(bas, Vector3(p.x, p.y, zc)), Vector3(0.2, 0.14, length - 0.4), beam, false)
	# Cornice belt beams at the springline + longitudinal pipes with flanges.
	var iron := LavaMaterials.iron_material()
	var pipe_mat := LavaMaterials.steel_material(true, Vector2(3.0, 0.5), 0.6, Color(0.2, 0.17, 0.15))
	for sd in [-1.0, 1.0]:
		var s: float = sd
		Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(s * (_hw - 0.2), SPRING_Y - 0.05, zc)), Vector3(0.4, 0.22, length), beam)
		for pipe in [[0.32, SPRING_Y - 0.55, 0.15], [0.62, SPRING_Y - 0.62, 0.1], [0.3, SPRING_Y - 0.95, 0.09]]:
			var off: float = pipe[0]
			var py: float = pipe[1]
			var pr: float = pipe[2]
			var x := s * (_hw - off)
			Kit.cyl_between(world_root, Vector3(x, py, _z_end + 0.2), Vector3(x, py, Z_MAX - 0.2), pr, pipe_mat, 12)
			var fz := Z_MAX - 1.5
			while fz > _z_end + 0.5:
				Kit.cyl_between(world_root, Vector3(x, py, fz - 0.05), Vector3(x, py, fz + 0.05), pr + 0.04, iron, 12, false)
				fz -= 3.0

func _build_lava() -> void:
	var length := Z_MAX - _z_end
	var pm := PlaneMesh.new()
	pm.size = Vector2(_hw * 2.0, length)
	pm.subdivide_width = int(_hw * 2.0 / 1.4)
	pm.subdivide_depth = int(length / 1.4)
	var mi := Kit.add_mesh(world_root, pm, LavaMaterials.lava_material(), Transform3D(Basis.IDENTITY, Vector3(0.0, LAVA_Y, (Z_MAX + _z_end) * 0.5)), false)
	mi.name = "LavaSurface"
	var floor_body := Kit.collider_box(world_root, Transform3D(Basis.IDENTITY, Vector3(0.0, LAVA_FLOOR_Y - 0.5, (Z_MAX + _z_end) * 0.5)), Vector3(_hw * 2.0, 1.0, length))
	floor_body.name = "LavaFloor"
	# Under-lighting from the molten surface.
	var z := _za - 2.0
	var k := 0
	while z > _zb:
		var x := (_hw * 0.45) * (1.0 if k % 2 == 0 else -1.0)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.42, 0.1)
		l.light_energy = 1.7
		l.omni_range = 10.0
		l.omni_attenuation = 1.4
		l.position = Vector3(x, LAVA_Y + 0.7, z)
		l.set_meta("base", 1.7)
		world_root.add_child(l)
		_lava_lights.append(l)
		z -= 7.0
		k += 1
	# Bubble pool (lava domes that swell and pop).
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 16
	sm.rings = 8
	for i in 14:
		var b := MeshInstance3D.new()
		b.mesh = sm
		b.material_override = LavaMaterials.lava_material()
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.visible = false
		world_root.add_child(b)
		_bubbles.append({"mi": b, "t": randf_range(-2.0, 0.0), "dur": 1.0, "r": 0.3})

# ---------------------------------------------------------------- platforming course

func _register(rect: Rect2, top: float, respawn: Vector3) -> void:
	_platforms.append({"rect": rect, "top": top, "respawn": respawn})

func _inside_platform(x: float, z: float, margin: float = 0.0) -> bool:
	for pl in _platforms:
		if (pl["rect"] as Rect2).grow(margin).has_point(Vector2(x, z)):
			return true
	return false

func _build_course() -> void:
	var rock := LavaMaterials.rock_material()
	var steel := LavaMaterials.steel_material(true, Vector2(0.9, 2.4), 0.5, Color(0.17, 0.16, 0.155))
	var start_rect := Rect2(-_hw, _za, _hw * 2.0, Z_MAX - _za)
	var exit_rect := Rect2(-_hw, _z_end, _hw * 2.0, _zb - _z_end)
	_build_ledge(start_rect, true, rock)
	_build_ledge(exit_rect, false, rock)
	var n := clampi(safe_platform_count, 2, 10)
	var span := _za - _zb
	var dz := clampf(span / float(n) * 0.36, 4.5, 6.5)
	var conn := (span - dz * float(n)) / float(n + 1)
	if conn < 1.6:
		dz = maxf((span - 1.6 * float(n + 1)) / float(n), 3.5)
		conn = (span - dz * float(n)) / float(n + 1)
	var heights := [0.5, 1.1, 0.3, 1.3, 0.7, 0.2, 1.2, 0.6, 1.4, 0.4]
	var prev := {"rect": start_rect, "top": 0.0}
	var z := _za
	for i in n:
		var near := z - conn
		var far := near - dz
		var w := clampf(dz * 1.25 + _rng.randf_range(-0.5, 1.0), 6.0, minf(9.5, _hw * 2.0 - 4.0))
		var max_x := maxf(_hw - w * 0.5 - 1.5, 0.0)
		var side := -1.0 if i % 2 == 0 else 1.0
		var cx := side * _rng.randf_range(0.55, 1.0) * max_x
		var top: float = heights[i % heights.size()]
		var rect := Rect2(cx - w * 0.5, far, w, dz)
		_build_zone(i, rect, top, "rock" if i % 2 == 0 else "deck", rock, steel)
		var cur := {"rect": rect, "top": top}
		_build_connector(prev, cur, i, rock, steel)
		prev = cur
		z = far
	_build_connector(prev, {"rect": exit_rect, "top": 0.0}, n, rock, steel)
	# Low basalt stumps and shards scattered through the lava lake (away from the route).
	for i in 26:
		var x := _rng.randf_range(-_hw + 1.2, _hw - 1.2)
		var zz := _rng.randf_range(_zb + 1.0, _za - 1.0)
		if _inside_platform(x, zz, 2.6):
			continue
		var r := _rng.randf_range(0.35, 0.9)
		var top2 := LAVA_Y + _rng.randf_range(0.05, 0.45)
		var ol := Kit.rock_outline(r, r * _rng.randf_range(0.6, 1.0), 2.2, 8, _rng, 0.2)
		Kit.rock(world_root, Vector3(x, top2, zz), ol, top2 - LAVA_FLOOR_Y + 0.8, _rng, rock, true, 1.3, _rng.randf() * TAU)

## Entrance / exit shelf: riveted steel floor from wall to wall with a jagged basalt lip on the lava side. Top at y = 0.
func _build_ledge(rect: Rect2, is_start: bool, rock: Material) -> void:
	var floor_mat := LavaMaterials.steel_material(true, Vector2(1.2, 1.2), 0.4, Color(0.15, 0.14, 0.135))
	var lip_z := rect.position.y + 1.0 if is_start else rect.end.y - 1.0
	var slab_z0 := lip_z if is_start else rect.position.y
	var slab_z1 := rect.end.y if is_start else lip_z
	var slab_c := Vector3(0.0, -0.4, (slab_z0 + slab_z1) * 0.5)
	var slab_size := Vector3(_hw * 2.0, 0.8, slab_z1 - slab_z0)
	Kit.box(world_root, Transform3D(Basis.IDENTITY, slab_c), slab_size, floor_mat)
	Kit.collider_box(world_root, Transform3D(Basis.IDENTITY, slab_c), slab_size)
	# bulkhead face under the slab down into the lava
	Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(0.0, (LAVA_FLOOR_Y - 0.8) * 0.5, lip_z)), Vector3(_hw * 2.0, -LAVA_FLOOR_Y + 0.8, 0.3), floor_mat)
	var ol := Kit.rock_outline(_hw - 0.4, 1.5, 2.8, 40, _rng, 0.07)
	Kit.rock(world_root, Vector3(0.0, rock_floor_offset, lip_z), ol, -LAVA_FLOOR_Y + 1.2, _rng, rock, true, 1.12)
	for i in 10:
		Kit.rubble(world_root, Vector3(_rng.randf_range(-_hw + 1.0, _hw - 1.0), 0.0, lip_z + _rng.randf_range(-0.5, 0.6) * (1.0 if is_start else -1.0)), _rng.randf_range(0.1, 0.22), _rng, rock)
	# grated catwalk strip + railing along the back wall side
	var back_z := rect.end.y - 1.4 if is_start else rect.position.y + 1.4
	Kit.grating(world_root, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.006, back_z)), _hw * 2.0 - 0.4, 2.2)
	var hz := LavaMaterials.hazard_material()
	var edge_z := back_z + (-1.15 if is_start else 1.15)
	Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.012, edge_z)), Vector3(_hw * 2.0 - 0.4, 0.02, 0.12), hz, false)
	for sd in [-1.0, 1.0]:
		var s: float = sd
		Kit.railing(world_root, Vector3(s * (_hw - 0.4), 0.0, rect.position.y + 0.6), Vector3(s * (_hw - 0.4), 0.0, rect.end.y - 0.6), 1.0, false)
	if is_start:
		_register(rect, 0.0, Vector3(0.0, 0.05, Z_MAX - 3.5))
	else:
		_register(rect, 0.0, Vector3(0.0, 0.05, _zb - 1.5))

func _build_zone(i: int, rect: Rect2, top: float, kind: String, rock: Material, steel: Material) -> void:
	var c := Vector3(rect.get_center().x, top, rect.get_center().y)
	if kind == "rock":
		var ol := Kit.rock_outline(rect.size.x * 0.5, rect.size.y * 0.5, 3.6, 24, _rng, 0.045)
		Kit.rock(world_root, c, ol, top - LAVA_FLOOR_Y + 1.2, _rng, rock, true, 1.16)
		for k in 7:
			var a := _rng.randf() * TAU
			var p := Vector3(c.x + cos(a) * rect.size.x * 0.43, top, c.z + sin(a) * rect.size.y * 0.42)
			Kit.rubble(world_root, p, _rng.randf_range(0.12, 0.26), _rng, rock)
		# fallen shards leaning against the island in the lava
		for k in 4:
			var a2 := _rng.randf() * TAU
			var p2 := Vector3(c.x + cos(a2) * (rect.size.x * 0.5 + 0.4), LAVA_Y + 0.25, c.z + sin(a2) * (rect.size.y * 0.5 + 0.4))
			Kit.rock(world_root, p2, Kit.rock_outline(0.5, 0.35, 2.0, 7, _rng, 0.25), 1.4, _rng, rock, false, 1.2, _rng.randf() * TAU)
	else:
		_build_deck(c, rect.size.x, rect.size.y, steel, true)
	_register(rect.grow(-0.2), top, Vector3(c.x, top + 0.05, rect.end.y - 1.0))
	# Beacon post on the near corner: red while enemies remain, cyan once the platform is cleared.
	var bx := rect.position.x + 1.1 if i % 2 == 0 else rect.end.x - 1.1
	var bp := Vector3(bx, top, rect.end.y - 0.9)
	var iron := LavaMaterials.iron_material()
	Kit.cyl_between(world_root, bp, bp + Vector3(0.0, 1.7, 0.0), 0.05, iron, 8)
	Kit.cyl_between(world_root, bp, bp + Vector3(0.0, 0.06, 0.0), 0.16, iron, 10)
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(1.0, 0.2, 0.1)
	lamp.emission_enabled = true
	lamp.emission = Color(2.4, 0.25, 0.08)
	lamp.emission_energy_multiplier = 3.0
	var sm := SphereMesh.new()
	sm.radius = 0.13
	sm.height = 0.26
	Kit.add_mesh(world_root, sm, lamp, Transform3D(Basis.IDENTITY, bp + Vector3(0.0, 1.82, 0.0)), false)
	for k in 4:
		var a3 := TAU * float(k) / 4.0
		var o := Vector3(cos(a3), 0.0, sin(a3)) * 0.16
		Kit.cyl_between(world_root, bp + Vector3(0.0, 1.66, 0.0) + o, bp + Vector3(0.0, 1.98, 0.0) + o, 0.015, iron, 6, false)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.14
	tm.outer_radius = 0.18
	Kit.add_mesh(world_root, tm, iron, Transform3D(Basis.IDENTITY, bp + Vector3(0.0, 1.98, 0.0)), false)
	var ll := OmniLight3D.new()
	ll.light_color = Color(1.0, 0.25, 0.1)
	ll.light_energy = 1.2
	ll.omni_range = 4.0
	ll.position = bp + Vector3(0.0, 1.85, 0.0)
	world_root.add_child(ll)
	_zones.append({"rect": rect, "top": top, "enemies": [], "cleared": false, "lamp_mat": lamp, "lamp_light": ll})

## Framed steel deck on trestle legs (fight platform or caisson cap). c = top centre.
func _build_deck(c: Vector3, w: float, d: float, steel: Material, rails: bool) -> void:
	var holder := StaticBody3D.new()
	holder.position = c
	world_root.add_child(holder)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(w, 0.3, d)
	cs.shape = sh
	cs.position = Vector3(0.0, -0.15, 0.0)
	holder.add_child(cs)
	Kit.grating(holder, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.006, 0.0)), w - 0.1, d - 0.1)
	# perimeter channels + joists
	for sd in [-1.0, 1.0]:
		var s: float = sd
		Kit.box(holder, Transform3D(Basis.IDENTITY, Vector3(s * (w * 0.5 - 0.06), -0.17, 0.0)), Vector3(0.14, 0.34, d), steel)
		Kit.box(holder, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.17, s * (d * 0.5 - 0.06))), Vector3(w, 0.34, 0.14), steel)
	var j := -d * 0.5 + 1.0
	while j < d * 0.5 - 0.5:
		Kit.box(holder, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.16, j)), Vector3(w - 0.2, 0.12, 0.08), steel, false)
		j += 1.0
	# hazard edges on the open (jump) ends
	var hz := LavaMaterials.hazard_material()
	for sd in [-1.0, 1.0]:
		Kit.box(holder, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.006, float(sd) * (d * 0.5 - 0.09))), Vector3(w - 0.2, 0.02, 0.14), hz, false)
	# legs into the lava, braced
	var nx := maxi(int(ceil(w / 3.4)), 1)
	var nz := maxi(int(ceil(d / 3.4)), 1)
	var bottom := LAVA_FLOOR_Y - c.y - 0.4
	var legs: Array = []
	for ix in nx + 1:
		for iz in nz + 1:
			if ix != 0 and ix != nx and iz != 0 and iz != nz:
				continue
			var lp := Vector3(lerpf(-w * 0.5 + 0.2, w * 0.5 - 0.2, float(ix) / float(nx)), 0.0, lerpf(-d * 0.5 + 0.2, d * 0.5 - 0.2, float(iz) / float(nz)))
			Kit.box(holder, Transform3D(Basis.IDENTITY, Vector3(lp.x, (bottom - 0.3) * 0.5, lp.z)), Vector3(0.2, -bottom - 0.3, 0.2), steel)
			legs.append(lp)
	for a in legs.size():
		for b in range(a + 1, legs.size()):
			var pa: Vector3 = legs[a]
			var pb: Vector3 = legs[b]
			var same_side := (absf(pa.x - pb.x) < 0.01 or absf(pa.z - pb.z) < 0.01)
			if not same_side or pa.distance_to(pb) > 3.6:
				continue
			var hi := -0.4
			var lo := maxf(bottom * 0.75, -2.6)
			var p0 := Vector3(pa.x, hi, pa.z)
			var p1 := Vector3(pb.x, lo, pb.z)
			Kit.box(holder, Transform3D(Kit.basis_y_along(p1 - p0), (p0 + p1) * 0.5), Vector3(0.07, p0.distance_to(p1), 0.07), steel, false)
			var p2 := Vector3(pb.x, hi, pb.z)
			var p3 := Vector3(pa.x, lo, pa.z)
			Kit.box(holder, Transform3D(Kit.basis_y_along(p3 - p2), (p2 + p3) * 0.5), Vector3(0.07, p2.distance_to(p3), 0.07), steel, false)
	if rails:
		for sd in [-1.0, 1.0]:
			var s2: float = sd
			Kit.railing(world_root, c + Vector3(s2 * (w * 0.5 - 0.1), 0.0, d * 0.5 - 0.35), c + Vector3(s2 * (w * 0.5 - 0.1), 0.0, -d * 0.5 + 0.35), 1.0, true)

func _build_connector(a: Dictionary, b: Dictionary, idx: int, rock: Material, steel: Material) -> void:
	var ra: Rect2 = a["rect"]
	var rb: Rect2 = b["rect"]
	var p := Vector3(clampf(rb.get_center().x, ra.position.x + 1.2, ra.end.x - 1.2), float(a["top"]), ra.position.y)
	var q := Vector3(clampf(p.x, rb.position.x + 1.2, rb.end.x - 1.2), float(b["top"]), rb.end.y)
	var d := Vector2(q.x - p.x, q.z - p.z).length()
	if d < 1.0:
		return
	var style := idx % 4
	if style == 1 and d > 5.0:
		_build_bridge(p, q, steel)
	else:
		_build_stones(p, q, d, style, rock, steel)

## Stepping pillars / caisson posts along the line p -> q. style 2 = uneven heights, style 3 = fewer, wider gaps.
func _build_stones(p: Vector3, q: Vector3, d: float, style: int, rock: Material, steel: Material) -> void:
	var r_avg := 1.2 if style == 3 else 0.95
	var g_target := 3.2 if style == 3 else 1.9
	var gmax := 4.0 if style == 3 else 3.0
	var k := maxi(int(round((d - g_target) / (2.0 * r_avg + g_target))), 0)
	while k < 14 and (d - float(k) * 2.0 * r_avg) / float(k + 1) > gmax:
		k += 1
	while k > 0 and (d - float(k) * 2.0 * r_avg) / float(k + 1) < 1.0:
		k -= 1
	if k == 0:
		return
	var dir := Vector3(q.x - p.x, 0.0, q.z - p.z).normalized()
	var perp := Vector3(-dir.z, 0.0, dir.x)
	var gap := (d - float(k) * 2.0 * r_avg) / float(k + 1)
	for j in k:
		var along := gap * float(j + 1) + r_avg * float(2 * j + 1)
		var t := along / d
		var c := p + dir * along + perp * _rng.randf_range(-0.55, 0.55)
		var top := lerpf(p.y, q.y, t)
		if style == 2:
			top += _rng.randf_range(-0.3, 0.3)
		top = clampf(top, LAVA_Y + 0.8, 2.2)
		c.y = top
		var r := r_avg * _rng.randf_range(0.88, 1.1)
		if j % 3 == 2:
			_build_deck(c, r * 1.6, r * 1.6, steel, false)
			_register(Rect2(c.x - r * 0.8, c.z - r * 0.8, r * 1.6, r * 1.6), top, Vector3(c.x, top + 0.05, c.z))
		else:
			var ol := Kit.rock_outline(r, r * _rng.randf_range(0.78, 1.0), 2.0, 9, _rng, 0.15)
			Kit.rock(world_root, c, ol, top - LAVA_FLOOR_Y + 1.0, _rng, rock, true, 1.24, _rng.randf() * TAU)
			for m in 2:
				var a := _rng.randf() * TAU
				Kit.rock(world_root, Vector3(c.x + cos(a) * r * 1.15, LAVA_Y + 0.15, c.z + sin(a) * r * 1.15), Kit.rock_outline(0.35, 0.28, 2.0, 6, _rng, 0.25), 0.9, _rng, rock, false, 1.2, _rng.randf() * TAU)
			_register(Rect2(c.x - r * 0.72, c.z - r * 0.72, r * 1.44, r * 1.44), top, Vector3(c.x, top + 0.05, c.z))

## Grated catwalk from p to q with its middle section torn out (jump the gap).
func _build_bridge(p: Vector3, q: Vector3, steel: Material) -> void:
	var flat := Vector3(q.x - p.x, 0.0, q.z - p.z)
	var fd := flat.normalized()
	var d := flat.length()
	var gap := clampf(d * 0.22, 1.8, 2.6)
	var mid := p.lerp(q, 0.5)
	var hd := (q - p).normalized()
	var a_end := mid - hd * gap * 0.5
	var b_start := mid + hd * gap * 0.5
	var p0 := p - fd * 0.4
	var q0 := q + fd * 0.4
	_bridge_half(p0, a_end, steel)
	_bridge_half(b_start, q0, steel)
	Kit.broken_end(world_root, a_end, fd, 2.0, steel, _rng)
	Kit.broken_end(world_root, b_start, -fd, 2.0, steel, _rng)
	_register(Rect2(minf(p0.x, a_end.x) - 0.9, minf(p0.z, a_end.z), absf(p0.x - a_end.x) + 1.8, absf(p0.z - a_end.z)), (p.y + a_end.y) * 0.5, p + fd * 0.6 + Vector3(0.0, 0.05, 0.0))
	_register(Rect2(minf(q0.x, b_start.x) - 0.9, minf(q0.z, b_start.z), absf(q0.x - b_start.x) + 1.8, absf(q0.z - b_start.z)), (q.y + b_start.y) * 0.5, b_start + fd * 0.8 + Vector3(0.0, 0.05, 0.0))

func _bridge_half(a: Vector3, b: Vector3, steel: Material) -> void:
	Kit.walkway(world_root, a, b, 2.0, steel)
	var r := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized().cross(Vector3.UP).normalized()
	for sd in [-1.0, 1.0]:
		Kit.railing(world_root, a + r * (0.94 * float(sd)), b + r * (0.94 * float(sd)), 1.0, true)
	var length := a.distance_to(b)
	var n := maxi(int(length / 2.6), 1)
	for k in n:
		var t := (float(k) + 0.6) / float(n)
		var pt := a.lerp(b, t) + Vector3(0.0, -0.28, 0.0)
		if _inside_platform(pt.x, pt.z, 0.3):
			continue
		Kit.trestle(world_root, pt, LAVA_FLOOR_Y - 0.4, r, 0.85, steel)

# ---------------------------------------------------------------- walls: lava falls, glowing breaches, sluices, neon

func _build_wall_bays() -> void:
	var frame_mat := LavaMaterials.steel_material(true, Vector2(0.8, 1.4), 0.55, Color(0.15, 0.14, 0.135))
	var hot := LavaMaterials.rock_material(true)
	var rock := LavaMaterials.rock_material()
	var iron := LavaMaterials.iron_material()
	var cyan := Color(0.25, 1.7, 2.4)
	var magenta := Color(2.2, 0.3, 1.5)
	for bi in _rib_z.size() - 1:
		var zb := (_rib_z[bi] + _rib_z[bi + 1]) * 0.5
		var in_course := zb < _za - 1.0 and zb > _zb + 1.0
		for sd in [-1.0, 1.0]:
			var s: float = sd
			var pattern := (bi + (0 if s < 0.0 else 1)) % 3
			# neon rail trim above the springline (cyan / magenta alternating), light on every other bay
			var tube_col := cyan if (bi + (0 if s < 0.0 else 1)) % 2 == 0 else magenta
			var ty := SPRING_Y + 0.55
			var tx := s * (_arch_x(ty, 0.0) - 0.28)
			Kit.cyl_between(world_root, Vector3(tx, ty, zb - 1.3), Vector3(tx, ty, zb + 1.3), 0.045, LavaMaterials.neon_material(tube_col, 3.2), 8, false)
			Kit.cyl_between(world_root, Vector3(tx, ty, zb - 1.38), Vector3(tx, ty, zb + 1.38), 0.075, LavaMaterials.tube_glass_material(), 10, false)
			for e in [-1.0, 1.0]:
				var ez: float = zb + float(e) * 1.42
				Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(tx + s * 0.12, ty, ez)), Vector3(0.26, 0.16, 0.08), iron, false)
			if bi % 2 == 0:
				var nl := OmniLight3D.new()
				nl.light_color = Color(tube_col.r, tube_col.g, tube_col.b).clamp() * 0.9 + Color(0.1, 0.1, 0.1)
				nl.light_energy = 0.9
				nl.omni_range = 4.5
				nl.position = Vector3(tx - s * 0.3, ty - 0.1, zb)
				world_root.add_child(nl)
			# wall-side drape chain between ribs
			var cy_ch := SPRING_Y + 1.5
			var cx := s * (_arch_x(cy_ch, 0.5))
			Kit.chain_links(_chain_xf, Vector3(cx, cy_ch, _rib_z[bi] - 0.3), Vector3(cx, cy_ch, _rib_z[bi + 1] + 0.3), _rng.randf_range(0.6, 1.2))
			if not in_course:
				continue
			if pattern == 0:
				_build_breach(s, zb, true, frame_mat, hot, rock)
			elif pattern == 2:
				_build_breach(s, zb, false, frame_mat, hot, rock)
			elif bi % 4 == 1:
				_build_sluice(s, zb, frame_mat)
			else:
				_build_pipe_drop(s, zb)

## Octagonal riveted port in the wall opening onto glowing magma rock; with_fall pours a lava fall into the lake.
func _build_breach(s: float, zb: float, with_fall: bool, frame_mat: Material, hot: Material, rock: Material) -> void:
	var cy := 3.0
	var hwz := 1.75
	var hy := 1.85
	var ch := 0.6
	var xw := s * (_hw - 0.25)
	var pts := [Vector2(-hwz + ch, hy), Vector2(hwz - ch, hy), Vector2(hwz, hy - ch), Vector2(hwz, -hy + ch), Vector2(hwz - ch, -hy), Vector2(-hwz + ch, -hy), Vector2(-hwz, -hy + ch), Vector2(-hwz, hy - ch)]
	for i in 8:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % 8]
		var m := (a + b) * 0.5
		var ed := (b - a)
		var zaxis := Vector3(0.0, ed.y, ed.x).normalized()
		var xaxis := Vector3(1.0, 0.0, 0.0)
		var yaxis := zaxis.cross(xaxis)
		Kit.box(world_root, Transform3D(Basis(xaxis, yaxis, zaxis), Vector3(xw, cy + m.y, zb + m.x)), Vector3(0.42, 0.32, ed.length() + 0.12), frame_mat)
	# recessed magma rock inside the port
	var bas := Basis(Vector3.BACK, PI * 0.5 * s)
	var ol := Kit.rock_outline(hy - 0.1, hwz - 0.1, 2.6, 16, _rng, 0.1)
	var data := Kit.rock_prism(ol, 0.8, _rng, 1.05, 2, 0.3, 0.2)
	Kit.add_mesh(world_root, data["mesh"], hot, Transform3D(bas, Vector3(s * (_hw - 0.02), cy, zb)), false)
	for k in 4:
		Kit.rubble(world_root, Vector3(s * (_hw - 0.35), cy - hy + 0.05, zb + _rng.randf_range(-1.1, 1.1)), _rng.randf_range(0.14, 0.26), _rng, hot)
	# rock bank at the wall foot, half sunk in the lava
	Kit.rock(world_root, Vector3(s * (_hw - 0.7), LAVA_Y + 0.3, zb), Kit.rock_outline(0.8, 1.7, 2.4, 12, _rng, 0.15), 1.6, _rng, rock, true, 1.2)
	var gl := OmniLight3D.new()
	gl.light_color = Color(1.0, 0.45, 0.12)
	gl.light_energy = 2.4 if with_fall else 1.4
	gl.omni_range = 7.0 if with_fall else 5.0
	gl.position = Vector3(s * (_hw - 1.4), cy - 0.5 if not with_fall else LAVA_Y + 1.0, zb)
	world_root.add_child(gl)
	if with_fall:
		var lip := Vector3(s * (_hw - 0.42), cy - hy + 0.1, zb)
		Kit.lava_fall(world_root, lip, Vector3(-s, 0.0, 0.0), 1.4, LAVA_Y - 0.15)
		var base := Vector3(s * (_hw - 1.45), LAVA_Y + 0.05, zb)
		Kit.splash(world_root, base, 1.4)
		Kit.steam(world_root, base + Vector3(0.0, 0.6, 0.0), 0.5, 12, 1.3)

## Broken sluice pipe sticking out of the wall high up, pouring a tall lava fall down the wall into the lake.
func _build_sluice(s: float, zb: float, frame_mat: Material) -> void:
	var y := SPRING_Y - 1.4
	var a := Vector3(s * (_hw + 0.1), y, zb)
	var b := Vector3(s * (_hw - 1.1), y - 0.15, zb)
	var pipe := LavaMaterials.steel_material(true, Vector2(2.0, 0.6), 0.75, Color(0.2, 0.16, 0.14))
	Kit.cyl_between(world_root, a, b, 0.42, pipe, 16)
	Kit.cyl_between(world_root, b, b + (b - a).normalized() * 0.12, 0.5, LavaMaterials.iron_material(), 16)
	Kit.cyl_between(world_root, a.lerp(b, 0.35), a.lerp(b, 0.35) + (b - a).normalized() * 0.1, 0.5, LavaMaterials.iron_material(), 16)
	Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(s * (_hw - 0.3), y + 0.7, zb)), Vector3(0.5, 0.6, 1.2), frame_mat)
	Kit.lava_fall(world_root, b + Vector3(0.0, -0.3, 0.0), Vector3(-s, 0.0, 0.0), 0.7, LAVA_Y - 0.15)
	var base := Vector3(s * (_hw - 2.1), LAVA_Y + 0.05, zb)
	Kit.splash(world_root, base, 0.9)
	Kit.steam(world_root, base + Vector3(0.0, 0.6, 0.0), 0.6, 14, 1.4)
	var gl := OmniLight3D.new()
	gl.light_color = Color(1.0, 0.48, 0.12)
	gl.light_energy = 2.6
	gl.omni_range = 8.0
	gl.position = base + Vector3(0.0, 1.4, 0.0)
	world_root.add_child(gl)

## Vertical pipe run from the springline down into the lava, with an elbow, valve wheel and pressure gauge.
func _build_pipe_drop(s: float, zb: float) -> void:
	var pipe := LavaMaterials.steel_material(true, Vector2(2.0, 0.5), 0.6, Color(0.2, 0.17, 0.15))
	var iron := LavaMaterials.iron_material()
	var x := s * (_hw - 0.45)
	var top := Vector3(x, SPRING_Y - 0.62, zb + 0.6)
	var bot := Vector3(x, LAVA_Y - 0.4, zb + 0.6)
	Kit.cyl_between(world_root, top, bot, 0.13, pipe, 12)
	Kit.cyl_between(world_root, Vector3(x, 1.4, zb + 0.6), Vector3(x, 1.5, zb + 0.6), 0.18, iron, 12, false)
	var wheel := TorusMesh.new()
	wheel.inner_radius = 0.2
	wheel.outer_radius = 0.25
	Kit.add_mesh(world_root, wheel, iron, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x - s * 0.28, 1.9, zb + 0.6)))
	Kit.cyl_between(world_root, Vector3(x - s * 0.1, 1.9, zb + 0.6), Vector3(x - s * 0.3, 1.9, zb + 0.6), 0.03, iron, 6)
	var gauge := CylinderMesh.new()
	gauge.top_radius = 0.16
	gauge.bottom_radius = 0.16
	gauge.height = 0.08
	Kit.add_mesh(world_root, gauge, iron, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x - s * 0.2, 2.6, zb - 0.4)))
	var face := CylinderMesh.new()
	face.top_radius = 0.13
	face.bottom_radius = 0.13
	face.height = 0.01
	Kit.add_mesh(world_root, face, LavaMaterials.neon_material(Color(1.0, 0.75, 0.35), 0.8), Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x - s * 0.245, 2.6, zb - 0.4)), false)
	Kit.cyl_between(world_root, Vector3(x, 2.6, zb - 0.4), Vector3(x - s * 0.16, 2.6, zb - 0.4), 0.04, iron, 6)
	Kit.steam(world_root, Vector3(x - s * 0.3, 2.65, zb - 0.4), 0.08, 6, 0.6)

# ---------------------------------------------------------------- overhead gantry, chains, hooks

func _build_overhead() -> void:
	var beam := LavaMaterials.steel_material(true, Vector2(0.9, 2.6), 0.5, Color(0.15, 0.14, 0.135))
	var yg := SPRING_Y + _rise() - 1.9
	var length := Z_MAX - _z_end
	var zc := (Z_MAX + _z_end) * 0.5
	for sd in [-1.0, 1.0]:
		var x := float(sd) * 2.4
		Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(x, yg, zc)), Vector3(0.09, 0.5, length - 0.4), beam)
		Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(x, yg + 0.25, zc)), Vector3(0.34, 0.06, length - 0.4), beam)
		Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(x, yg - 0.25, zc)), Vector3(0.34, 0.06, length - 0.4), beam)
	var span := _arch_x(yg, 0.45) * 2.0
	for rz in _rib_z:
		Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(0.0, yg + 0.15, rz)), Vector3(span, 0.34, 0.22), beam)
	# trolley + chain + hook on some bays, chain loops on others
	for bi in _rib_z.size() - 1:
		var zb := (_rib_z[bi] + _rib_z[bi + 1]) * 0.5
		var x2 := 2.4 if bi % 2 == 0 else -2.4
		if bi % 3 != 2:
			var top := Vector3(x2, yg - 0.3, zb + _rng.randf_range(-1.5, 1.5))
			Kit.box(world_root, Transform3D(Basis.IDENTITY, top + Vector3(0.0, 0.12, 0.0)), Vector3(0.5, 0.22, 0.6), beam)
			var hang := _rng.randf_range(1.6, 3.8)
			Kit.chain_links(_chain_xf, top, top + Vector3(0.0, -hang, 0.0), 0.0)
			Kit.hook(world_root, top + Vector3(0.0, -hang - 0.05, 0.0), 1.3)
		else:
			Kit.chain_links(_chain_xf, Vector3(-2.4, yg - 0.3, zb - 1.0), Vector3(2.4, yg - 0.3, zb + 0.6), 1.6)
		# chain swag from the gantry out to the wall
		if bi % 2 == 1:
			var sx := 1.0 if bi % 4 == 1 else -1.0
			var wy := SPRING_Y + 2.4
			Kit.chain_links(_chain_xf, Vector3(sx * 2.4, yg - 0.3, zb), Vector3(sx * _arch_x(wy, 0.45), wy, zb - 1.2), 1.3)

func _build_entrance_hatch() -> void:
	var frame := LavaMaterials.steel_material(true, Vector2(0.8, 1.2), 0.45, Color(0.15, 0.14, 0.135))
	var door := LavaMaterials.steel_material(true, Vector2(0.7, 0.9), 0.35, Color(0.2, 0.19, 0.18))
	var z := Z_MAX - 0.2
	Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.6, z)), Vector3(2.6, 3.2, 0.12), door)
	for sd in [-1.0, 1.0]:
		Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(float(sd) * 1.55, 1.75, z - 0.1)), Vector3(0.5, 3.5, 0.3), frame)
	Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.55, z - 0.1)), Vector3(3.6, 0.45, 0.3), frame)
	Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.6, z - 0.08)), Vector3(0.06, 3.1, 0.06), LavaMaterials.iron_material(), false)
	Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.55, z - 0.27)), Vector3(3.0, 0.08, 0.05), LavaMaterials.hazard_material(), false)
	var lamp := LavaMaterials.neon_material(Color(2.4, 0.3, 0.1), 3.0)
	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	Kit.add_mesh(world_root, sm, lamp, Transform3D(Basis.IDENTITY, Vector3(1.55, 3.0, z - 0.3)), false)

# ---------------------------------------------------------------- atmosphere

func _build_atmosphere() -> void:
	var mid := (_za + _zb) * 0.5
	Kit.embers(world_root, Vector3(0.0, LAVA_Y + 0.5, mid), Vector3(_hw - 1.0, 0.4, (_za - _zb) * 0.5), 320)
	Kit.embers(world_root, Vector3(0.0, 4.0, mid), Vector3(_hw - 2.0, 2.5, (_za - _zb) * 0.5), 120)
	for i in 7:
		var x := _rng.randf_range(-_hw + 2.0, _hw - 2.0)
		var z := _rng.randf_range(_zb + 2.0, _za - 2.0)
		if _inside_platform(x, z, 1.5):
			continue
		Kit.steam(world_root, Vector3(x, LAVA_Y + 0.4, z), 0.8, 10, 1.0)

# ---------------------------------------------------------------- exit bulkhead

func _build_exit() -> void:
	super._build_exit()
	var dz := _exit_z - EXIT_Z
	var portal := get_node_or_null("ExitPortal") as Node3D
	if portal != null:
		portal.position.z += dz
	if exit_trigger != null:
		exit_trigger.position.z += dz
	if exit_blocker != null:
		exit_blocker.position.z += dz
	var frame := LavaMaterials.steel_material(true, Vector2(0.8, 1.4), 0.45, Color(0.15, 0.14, 0.135))
	var door := LavaMaterials.steel_material(true, Vector2(0.6, 1.0), 0.3, Color(0.21, 0.2, 0.19))
	var hz := LavaMaterials.hazard_material()
	var gz := _exit_z + 1.2
	for sd in [-1.0, 1.0]:
		var s: float = sd
		Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(s * 2.75, 2.7, gz)), Vector3(0.8, 5.4, 1.0), frame)
		Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(s * 2.75, 1.0, gz + 0.52)), Vector3(0.82, 2.0, 0.04), hz, false)
	Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(0.0, 5.75, gz)), Vector3(6.3, 0.8, 1.0), frame)
	# cyan backlight behind the doors (shows when they part)
	var glow := LavaMaterials.neon_material(Color(0.3, 1.6, 2.2), 2.4)
	Kit.box(world_root, Transform3D(Basis.IDENTITY, Vector3(0.0, 2.1, _exit_z - 0.35)), Vector3(4.0, 4.2, 0.05), glow, false)
	_door_l = Node3D.new()
	_door_r = Node3D.new()
	for pair in [[_door_l, -1.0], [_door_r, 1.0]]:
		var dn := pair[0] as Node3D
		var s2: float = pair[1]
		dn.position = Vector3(s2 * 1.05, 2.15, _exit_z + 0.25)
		world_root.add_child(dn)
		Kit.box(dn, Transform3D.IDENTITY, Vector3(2.1, 4.3, 0.22), door)
		Kit.box(dn, Transform3D(Basis.IDENTITY, Vector3(-s2 * 0.98, 0.0, 0.12)), Vector3(0.12, 4.3, 0.03), hz, false)
		for k in 3:
			Kit.box(dn, Transform3D(Basis.IDENTITY, Vector3(0.0, -1.4 + 1.4 * float(k), 0.13)), Vector3(1.9, 0.08, 0.04), LavaMaterials.iron_material(), false)
	for sd in [-1.0, 1.0]:
		var lamp := StandardMaterial3D.new()
		lamp.albedo_color = Color(1.0, 0.2, 0.1)
		lamp.emission_enabled = true
		lamp.emission = Color(2.4, 0.25, 0.08)
		lamp.emission_energy_multiplier = 3.0
		_gate_lamps.append(lamp)
		var sm := SphereMesh.new()
		sm.radius = 0.14
		sm.height = 0.28
		Kit.add_mesh(world_root, sm, lamp, Transform3D(Basis.IDENTITY, Vector3(float(sd) * 2.75, 5.0, gz + 0.56)), false)
	_gate_light = OmniLight3D.new()
	_gate_light.light_color = Color(1.0, 0.25, 0.1)
	_gate_light.light_energy = 1.6
	_gate_light.omni_range = 6.0
	_gate_light.position = Vector3(0.0, 4.6, gz + 1.0)
	world_root.add_child(_gate_light)

func _unlock_exit() -> void:
	var was_locked := exit_locked
	super._unlock_exit()
	if not was_locked or exit_locked:
		return
	for m in _gate_lamps:
		m.albedo_color = Color(0.2, 0.9, 1.0)
		m.emission = Color(0.3, 1.8, 2.4)
	if _gate_light != null:
		_gate_light.light_color = Color(0.3, 0.9, 1.0)
	var tw := create_tween().set_parallel(true)
	if _door_l != null:
		tw.tween_property(_door_l, "position:x", -3.1, 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	if _door_r != null:
		tw.tween_property(_door_r, "position:x", 3.1, 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)

# ---------------------------------------------------------------- enemies

func _post_build() -> void:
	_safe_point = player_start
	var lo := clampi(mini(enemies_per_platform_min, enemies_per_platform_max), 0, 4)
	var hi := clampi(maxi(enemies_per_platform_min, enemies_per_platform_max), 0, 4)
	var n := _zones.size()
	var hp_table := {"frog": 3.0, "brute": 7.0, "fiend": 3.0}
	for zi in n:
		var zone: Dictionary = _zones[zi]
		var rect: Rect2 = zone["rect"]
		var count := randi_range(lo, hi)
		var t := float(zi) / float(maxi(n - 1, 1))
		var kinds := _pick_kinds(count, t, rect)
		var spots := _enemy_spots(rect, float(zone["top"]), kinds)
		for k in spots.size():
			var kind: String = kinds[k]
			var props := {
				"kind": kind,
				"hp": float(hp_table[kind]) * maxf(enemy_hp_scale, 0.1),
				"enemy_element": enemy_element,
				"bounds": rect.grow(-0.9),
				"aggro_range": 8.5 if kind == "brute" else 10.0,
				"move_speed": 2.2,
			}
			var e := _spawn_enemy(LavaEnemy, props, spots[k], 0.0, "enemy_lava_%s_%d_%d" % [kind, zi, k])
			e.set_meta(&"_chips_dropped", true) # this car drops its own 1-3 chips (lava_chip_reward_min / max)
			(zone["enemies"] as Array).append(e)
		if (zone["enemies"] as Array).is_empty():
			_mark_zone_cleared(zone)
	_graphics_pass.call_deferred()
	if mobs_total == 0:
		_unlock_exit.call_deferred()

func _pick_kinds(count: int, t: float, rect: Rect2) -> Array:
	var out: Array = []
	var brute_ok := t >= 0.3 and count >= 2 and rect.size.x >= 6.5 and rect.size.y >= 4.4
	for k in count:
		if k == 0 and brute_ok and randf() < 0.75:
			out.append("brute")
		elif t > 0.15 and randf() < 0.4:
			out.append("fiend")
		else:
			out.append("frog")
	return out

## Spread-out spawn points on the platform, kept back from the edge the player arrives on.
func _enemy_spots(rect: Rect2, top: float, kinds: Array) -> Array:
	var area := Rect2(rect.position.x + 1.2, rect.position.y + 1.0, rect.size.x - 2.4, rect.size.y - 2.8)
	if area.size.x < 0.5 or area.size.y < 0.5:
		area = rect.grow(-0.9)
	# Mix it up: each platform confines its enemies to a different part of the platform (0 all, 1 left, 2 right, 3 far, 4 near, 5-8 corners).
	var zone_pick := randi() % 9
	while zone_pick == _last_spawn_zone:
		zone_pick = randi() % 9
	_last_spawn_zone = zone_pick
	var frac := lerpf(1.0, 0.4, clampf(enemy_spawn_zone_bias, 0.0, 1.0))
	var sx := area.size.x * frac
	var sy := area.size.y * frac
	var zx := area.position.x
	var zy := area.position.y
	var zw := area.size.x
	var zh := area.size.y
	if zone_pick == 1 or zone_pick == 5 or zone_pick == 6:
		zx = area.position.x
		zw = sx
	elif zone_pick == 2 or zone_pick == 7 or zone_pick == 8:
		zx = area.end.x - sx
		zw = sx
	if zone_pick == 3 or zone_pick == 5 or zone_pick == 7:
		zy = area.position.y
		zh = sy
	elif zone_pick == 4 or zone_pick == 6 or zone_pick == 8:
		zy = area.end.y - sy
		zh = sy
	area = Rect2(zx, zy, zw, zh)
	var out: Array = []
	for k in kinds.size():
		var best := Vector3(area.get_center().x, top, area.get_center().y)
		var best_d := -1.0
		for tries in 30:
			var p := Vector3(randf_range(area.position.x, area.end.x), top, randf_range(area.position.y, area.end.y))
			var dmin := 99.0
			for o in out:
				dmin = minf(dmin, Vector2(p.x - (o as Vector3).x, p.z - (o as Vector3).z).length())
			if dmin > best_d:
				best_d = dmin
				best = p
			if dmin > (2.6 if kinds[k] == "brute" else 2.0):
				break
		out.append(best)
	return out

func _on_enemy_defeated(e: Node3D) -> void:
	if is_instance_valid(e):
		var n := randi_range(mini(lava_chip_reward_min, lava_chip_reward_max), maxi(lava_chip_reward_min, lava_chip_reward_max))
		var origin := e.global_position + Vector3(0.0, 0.7, 0.0)
		_drop_chips(origin, n)
		DataChips._maybe_drop_potion(self, origin)
	var last := mobs_defeated + 1 >= mobs_total
	for zone in _zones:
		if bool(zone["cleared"]):
			continue
		var all_down := true
		for en in zone["enemies"]:
			if is_instance_valid(en) and en != e and bool(en.get("alive")):
				all_down = false
				break
		if all_down:
			_mark_zone_cleared(zone)
			if not last:
				var done := 0
				for z2 in _zones:
					done += 1 if bool(z2["cleared"]) else 0
				_show_banner("PLATFORM CLEARED // %d / %d" % [done, _zones.size()])
	super._on_enemy_defeated(e)

## Chip burst kept tight so the pickups land on the platform instead of in the lava.
func _drop_chips(origin: Vector3, count: int) -> void:
	for i in count:
		var chip := Node3D.new()
		chip.set_script(load(DataChips.PICKUP_SCRIPT_PATH))
		chip.set("magnet_radius", DataChips.chip_magnet_radius)
		chip.set("is_magenta", i % 2 == 1)
		add_child(chip)
		var ang := randf() * TAU
		chip.global_position = origin + Vector3(cos(ang) * 0.2, 0.1, sin(ang) * 0.2)
		chip.set("burst_velocity", Vector3(cos(ang) * randf_range(0.5, 1.3), randf_range(2.6, 3.8), sin(ang) * randf_range(0.5, 1.3)))

func _mark_zone_cleared(zone: Dictionary) -> void:
	zone["cleared"] = true
	var m := zone["lamp_mat"] as StandardMaterial3D
	if m != null:
		m.albedo_color = Color(0.2, 0.9, 1.0)
		m.emission = Color(0.3, 1.8, 2.4)
	var l := zone["lamp_light"] as OmniLight3D
	if l != null:
		l.light_color = Color(0.3, 0.9, 1.0)

# ---------------------------------------------------------------- per-frame: lava, respawn, jump assist, ambience

func _process_car(delta: float) -> void:
	var pulse := 1.0 + sin(pulse_time * 2.3) * 0.1 + sin(pulse_time * 5.7) * 0.04
	LavaMaterials.lava_material().set_shader_parameter("pulse", pulse)
	for l in _lava_lights:
		l.light_energy = float(l.get_meta("base")) * (0.86 + 0.14 * sin(pulse_time * 3.1 + l.position.z * 0.7))
	_update_bubbles(delta)
	if _respawning:
		_respawn_t -= delta
		if _respawn_t <= 0.0:
			_finish_respawn()
		return
	_update_safe_point()
	_update_jump_assist()
	if player.global_position.y < LAVA_Y + 0.15:
		_touch_lava()

func _update_safe_point() -> void:
	if not player.is_on_floor():
		return
	var p := player.global_position
	for pl in _platforms:
		if (pl["rect"] as Rect2).grow(0.3).has_point(Vector2(p.x, p.z)) and absf(p.y - float(pl["top"])) < 0.6:
			_safe_point = pl["respawn"]
			return

func _update_jump_assist() -> void:
	if player.is_on_floor():
		_assist_used = false
		return
	if _assist_used or lava_jump_assist_impulse <= 0.0:
		return
	var jv := float(player.get("jump_velocity"))
	var v := player.velocity
	if v.y > jv - 1.2 and v.y <= jv + 0.05 and Input.is_physical_key_pressed(KEY_SHIFT) and PlayerOvercharge.can_boost() and Vector2(v.x, v.z).length() > 3.0:
		player.velocity.y += lava_jump_assist_impulse
		_assist_used = true
		Kit.burst(self, player.global_position + Vector3(0.0, 0.5, 0.0), Color(0.3, 0.9, 1.0), 18, 2.2, 0.08)

func _touch_lava() -> void:
	_respawning = true
	_respawn_t = RESPAWN_DELAY
	PlayerHealth._invuln_until_msec = 0 # lava always lands (godmode is still handled inside damage())
	var hurt := PlayerHealth.damage(lava_touch_damage)
	Kit.burst(self, player.global_position + Vector3(0.0, 0.3, 0.0), Color(1.0, 0.45, 0.1), 44, 5.5, 0.15)
	_show_banner("LAVA // -%d HP" % int(lava_touch_damage) if hurt else "LAVA")
	player.velocity = Vector3(0.0, 7.0, 0.0)
	if hurt and not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	entry_flash.color = Color(1.0, 0.35, 0.05, 0.0)
	_flash_tween = create_tween()
	_flash_tween.tween_property(entry_flash, "color:a", 0.45, 0.25)

func _finish_respawn() -> void:
	_respawning = false
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_property(entry_flash, "color:a", 0.0, 0.4)
	if PlayerHealth.is_dead or is_exiting:
		return
	player.global_position = _safe_point
	player.velocity = Vector3.ZERO
	for e in enemies:
		if is_instance_valid(e) and bool(e.get("alive")) and e.has_method("reset_to_idle"):
			e.call("reset_to_idle")

func _update_bubbles(delta: float) -> void:
	for b in _bubbles:
		var mi := b["mi"] as MeshInstance3D
		b["t"] = float(b["t"]) + delta
		var t := float(b["t"])
		if t < 0.0:
			continue
		if not mi.visible:
			var x := randf_range(-_hw + 1.0, _hw - 1.0)
			var z := randf_range(_zb + 1.0, _za - 1.0)
			if _inside_platform(x, z, 0.8):
				b["t"] = -0.2
				continue
			mi.position = Vector3(x, LAVA_Y - 0.05, z)
			b["dur"] = randf_range(0.7, 1.4)
			b["r"] = randf_range(0.15, 0.45)
			mi.visible = true
		var k := t / float(b["dur"])
		var r := float(b["r"]) * sin(minf(k, 1.0) * PI * 0.5)
		mi.scale = Vector3(r, r * 0.75, r)
		if k >= 1.0:
			mi.visible = false
			Kit.burst(world_root, mi.position + Vector3(0.0, 0.15, 0.0), Color(1.0, 0.45, 0.08), 10, 2.6, 0.08)
			b["t"] = -randf_range(0.3, 2.0)

# ---------------------------------------------------------------- graphics pass (visual only)

## Hot cavern grade (ember highlights, cool soot shadows, bloom capped so lava never hides a hazard edge), drifting ash and
## heat motes around the player, instanced obsidian shards and glowing clinker on the platform tops (no collision), and PBR /
## rim / ember accents on the volcanic mobs. Lava, rock and steel already have their own shaders, so those are left alone.
func _graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c) or not is_inside_tree():
		return
	var we: WorldEnvironment = null
	var key: DirectionalLight3D = null
	for ch in get_children():
		if ch is WorldEnvironment:
			we = ch
		elif ch is DirectionalLight3D:
			key = ch
	GKit.apply_world(self, c, we.environment if we != null else null, key, {
		"brightness": 1.03, "contrast": 1.1, "saturation": 1.1, "shadow": Color(0.92, 0.96, 1.04), "high": Color(1.1, 1.0, 0.86),
		"glow_cap": 6.0, "fog_mul": 1.0})
	GKit.cap_shadowed_lights(c, self)
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPAsh", "amount": 130, "extents": Vector3(10, 4.0, 10), "size": 0.07, "lifetime": 9.0,
			"color": Color(0.22, 0.2, 0.2, 0.5), "additive": false, "velocity": Vector3(0.05, 0.06, 0.0), "turbulence": 0.6})
		GKit.ambient_particles(player, c, {"name": "GPHeatMotes", "amount": 60, "extents": Vector3(10, 3.0, 10), "size": 0.05, "lifetime": 5.0,
			"color": Color(1.0, 0.5, 0.15, 0.85), "velocity": Vector3(0.0, 0.35, 0.0), "turbulence": 0.9})
	for e in enemies:
		if not is_instance_valid(e):
			continue
		var k := String(e.get("kind"))
		if k == "brute":
			GKit.apply_enemy_look(e, c, "enemy_armor", Color(1.0, 0.5, 0.2), {"kind": "embers", "color": Color(1.0, 0.45, 0.1, 0.7), "height": 1.4})
		elif k == "fiend":
			GKit.apply_enemy_look(e, c, "enemy_flesh", Color(1.0, 0.45, 0.15), {"kind": "embers", "color": Color(1.0, 0.5, 0.15, 0.7), "height": 1.0})
		else:
			GKit.apply_enemy_look(e, c, "enemy_slime", Color(1.0, 0.55, 0.2), {"kind": "steam", "color": Color(1.0, 0.7, 0.4, 0.4), "height": 0.5})
	# instanced shards on the platform tops: needs the platform colliders in the physics space
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree() or world_root == null:
		return
	var seed_ := int(c["procedural_seed"])
	var accept := func(lp: Vector3) -> bool:
		return lp.y > LAVA_Y + 0.5 and _inside_platform(lp.x, lp.z, -0.5) and lp.distance_to(_safe_point) > 1.6
	var area := Rect2(-_hw, _z_end, _hw * 2.0, Z_MAX - _z_end)
	var shard := StandardMaterial3D.new()
	shard.albedo_color = Color(0.07, 0.065, 0.07)
	shard.roughness = 0.25
	shard.metallic = 0.3
	shard.resource_name = "obsidian"
	GKit.make_sdk(self, c).apply_pbr_detail(shard, "grandstand_concrete", {"freq": 0.08, "bump": 1.4, "rough": 0.3, "rvar": 0.5})
	GKit.scatter(world_root, c, GKit.blob_mesh(seed_ + 21, 0.14, 0.55, 0.55, 6, 8), shard, area, 200, seed_ + 22, SPRING_Y + 8.0, 16.0, Vector2(0.5, 1.5), accept, true, 0.35)
	var clinker := StandardMaterial3D.new()
	clinker.albedo_color = Color(0.1, 0.04, 0.02)
	clinker.emission_enabled = true
	clinker.emission = Color(1.0, 0.32, 0.06)
	clinker.emission_energy_multiplier = 1.6
	GKit.scatter(world_root, c, GKit.blob_mesh(seed_ + 31, 0.07, 0.5, 0.5, 5, 7), clinker, area, 70, seed_ + 32, SPRING_Y + 8.0, 16.0, Vector2(0.5, 1.2), accept, false, 0.3)
