extends "res://scripts/car_base.gd"
## Backrooms Car (backrooms_car_1). A connecting car: three maze chambers of worn mono-yellow wallpaper partitions under a high
## drop ceiling of fluorescent troffers, I-beam trusses and pipe trays with cyan / magenta neon, linked by train gangways (round
## accordion bellows on steel collars, diamond-plate footplates over the coupling, caged lamps, haze); damp carpet with recessed
## grates, abandoned desks, cabinets, boxes and fallen ceiling. You come in through a gangway whose airlock is sealed behind you
## (its porthole shows the bellows running on into the dark toward the car you left); the green-lit EXIT door is in the far
## bulkhead, and the gangway behind it leads to the next car. connecting_car_mystery_intensity sets how hazy, dusty and restless
## the passages are (gangway lamps breathe; the lamp far down the other cars' bellows goes out now and then).
## The hall is built in code by scripts/backrooms_maze.gd (materials: backrooms_materials.gd).
##
## No-collision walls: every time the car loads, no_collision_wall_ratio (20%) of the maze partitions (the "backrooms_wall" list;
## hull, doors and walls with furniture against them are never in it) lose their collision, picked at random. They look like every
## other wall (no_collision_wall_hint lets them misprint for a split second now and then). Losing collision only ever opens more
## ways through, so the way from the entry to the EXIT always stays (it is checked after every roll). With
## no_collision_shuffle_interval > 0 the choice is rolled again that often (the lights stutter when it happens); a wall with
## anyone standing in it stays open until they are out.
##
## Creatures (scripts/backrooms_enemy.gd): Pale Stalkers (gaunt, pale, hollow-eyed, Mixamo body + zombie clips), Twisted Ones
## (black tendril-wrapped figures with a long swipe) and Smilers (living darkness with a glowing grin, waiting in dark alcoves).
## They find their way through the maze (and through the no-collision walls), collide with each other (enemy_body.gd), take the
## Laser Light Blade with its hit marker and the 1.5x element triangle, flash on hits and burst backrooms_chip_reward_min..max
## Data Chips. Clear them all to open the EXIT.

const Maze := preload("res://scripts/backrooms_maze.gd")
const Creature := preload("res://scripts/backrooms_enemy.gd")
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const SIGN_FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf"

## Which creature fills each slot as backrooms_creature_count goes up.
const ROSTER := [0, 2, 1, 0, 0, 2, 1, 0, 2, 0, 1, 0, 2, 0, 1, 0, 1] # Creature.Kind: 0 PALE, 1 SMILER, 2 TWISTED

@export_group("Backrooms Car")
## Size of the whole hall (walls, corridors, ceiling). Space Nomad and the creatures keep their size.
@export_range(0.8, 1.4, 0.01) var backrooms_car_scale: float = 1.0
## How strange the passages feel: haze in the hall and (thicker) in the gangways, dust hanging in the air, gangway lamps that
## slowly breathe, the far lamp beyond the airlock portholes going out now and then. 0 = clean air, steady lights.
@export_range(0.0, 1.0, 0.01) var connecting_car_mystery_intensity: float = 0.6
## Share of the maze partitions that have no collision (rounded, at least 1 while there are walls and the ratio is above 0).
@export_range(0.0, 1.0, 0.01) var no_collision_wall_ratio: float = 0.20
## Pick a new random set of no-collision walls every time the car loads. Off = the same set every time (no_collision_seed).
@export var randomize_no_collision_on_enter: bool = true
## Seconds between re-rolls of the no-collision walls while in the car. 0 = once per car entry.
@export var no_collision_shuffle_interval: float = 0.0
## Seed used when randomize_no_collision_on_enter is off.
@export var no_collision_seed: int = 1
## How often a no-collision wall's wallpaper misprints for a split second (0 = never; they look exactly like the others).
@export_range(0.0, 1.0, 0.01) var no_collision_wall_hint: float = 0.3
## Creatures in the car (Pale Stalkers, Twisted Ones and Smilers, mixed). EXIT opens when all are gone.
@export_range(0, 17) var backrooms_creature_count: int = 9
## Base speed of the creatures (m/s). Pale Stalkers sprint a little above it, Twisted Ones lurch below it, Smilers glide above it.
@export var creature_move_speed: float = 2.4
## Smiler speed as a multiple of creature_move_speed (2.2 x 2.4 = about 5.3 m/s, close to Space Nomad's run).
@export var smiler_speed_mult: float = 2.2
## How far (m) a Smiler can spot you. It only notices you when it can actually see you: you round a corner into its view.
## Walls block its sight, the no-collision ones too (they still look like walls), and standing close behind a wall does not wake it.
@export var smiler_sight_range: float = 12.0
## Hit points of a Pale Stalker (blade_damage 1.0 per slash, x1.5 with the element advantage). Twisted x1.8, Smiler x0.8.
@export var backrooms_creature_hp: float = 4.0
## Data Chips burst from each creature.
@export_range(0, 20) var backrooms_chip_reward_min: int = 1
@export_range(0, 20) var backrooms_chip_reward_max: int = 3
@export_enum("Fire", "Water", "Earth") var pale_element: String = "Water"
@export_enum("Fire", "Water", "Earth") var twisted_element: String = "Earth"
@export_enum("Fire", "Water", "Earth") var smiler_element: String = "Fire"

@export_group("Graphics Pass")
## Master switch of the graphics pass for this car (colour grade, haze tuning, dust, floor litter, creature look, glow lights).
@export var graphics_pass_enabled: bool = true
## 0 off, 1 low, 2 medium, 3 high.
@export_range(0, 3) var graphics_quality_tier: int = 2
## Multiplier on how much floor litter (paper sheets, plaster chips) is scattered.
@export var procedural_detail_density: float = 1.0
## Multiplier on the drifting dust motes.
@export var ambient_particle_amount: float = 1.0
## How strongly the car's own colour grade (stale yellow, crushed teal shadows) is applied, 0..1.
@export_range(0.0, 1.0, 0.01) var color_grade_strength: float = 0.7
## Strength of the light shafts of the ceiling key light through the haze.
@export var god_ray_strength: float = 0.6
## Strength of the cheap glow lights (exit door).
@export var emissive_fake_light_strength: float = 0.5
## Fresnel rim on the creatures.
@export var enemy_rim_strength: float = 0.5
## Floor litter seed.
@export var procedural_seed: int = 1337
## ACES exposure (the car was tuned on Filmic; ACES reads darker, so the pass lifts it a little).
@export var tonemap_exposure: float = 1.12
## Bloom strength and the HDR level above which things bloom (only the tubes, neon and exit sign should).
@export var glow_intensity: float = 0.6
@export var glow_hdr_threshold: float = 1.05

var maze: Maze
var hall: Node3D
var ghost_walls: Array[int] = []
var _ghost_rng := RandomNumberGenerator.new()
var _shuffle_t: float = 0.0
var _stutter_t: float = 0.0
var _sign_font: Font

func _init() -> void:
	car_element = "None"
	car_display_name = "ENTERING: BACKROOMS CAR"

func _init_theme() -> void:
	car_title = "BACKROOMS"
	accent = Color(1.0, 0.86, 0.42)
	hit_text_color = Color(1.0, 0.95, 0.55)

func _start_prompt() -> String:
	return "THE WALLS ARE NOT ALL SOLID // CLEAR THE ENTITIES"

func _counter_text() -> String:
	return "EXIT LOCKED // ENTITIES LEFT %d" % _mobs_left()

## In-world signs use the plain font; the 2D banner and HUD keep the project font.
func _add_label3d(parent: Node, text: String, pos: Vector3, col: Color, size: int, pixel: float) -> Label3D:
	var l: Label3D = super(parent, text, pos, col, size, pixel)
	if _sign_font == null and ResourceLoader.exists(SIGN_FONT_PATH):
		_sign_font = load(SIGN_FONT_PATH) as Font
	if _sign_font != null:
		l.font = _sign_font
	return l

# ---------------------------------------------------------------- environment

## Indoors: no sky. Warm flat fill, SSAO in the corners, a soft key from straight above for the partitions' contact shadows,
## glow for the tubes and neon, and a thin yellow haze down the long view.
func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.027, 0.018)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.66, 0.6, 0.42)
	env.ambient_light_energy = 0.3
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 1.1
	env.ssao_intensity = 1.7
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.05
	var m := clampf(connecting_car_mystery_intensity, 0.0, 1.0)
	env.fog_enabled = true
	env.fog_light_color = Color(0.6, 0.55, 0.38)
	env.fog_density = 0.006 + 0.01 * m
	env.fog_sky_affect = 0.0
	# Volumetric haze: a thin layer through the hall that the troffers light up, and the gangways' own fog volumes.
	env.volumetric_fog_enabled = m > 0.01
	env.volumetric_fog_density = 0.0035 * m
	env.volumetric_fog_albedo = Color(0.85, 0.8, 0.66)
	env.volumetric_fog_length = 40.0
	env.volumetric_fog_ambient_inject = 0.12
	env.volumetric_fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.92
	env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.name = "CeilingKey"
	key.rotation_degrees = Vector3(-74.0, 24.0, 0.0)
	key.light_color = Color(1.0, 0.95, 0.78)
	key.light_energy = 0.36
	key.light_specular = 0.2
	key.shadow_enabled = true
	key.shadow_blur = 1.6
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key.directional_shadow_max_distance = 34.0
	add_child(key)

# ---------------------------------------------------------------- world

func _build_world() -> void:
	hall = Node3D.new()
	hall.name = "BackroomsHall"
	hall.scale = Vector3.ONE * backrooms_car_scale
	world_root.add_child(hall)
	maze = Maze.new()
	maze.mystery = clampf(connecting_car_mystery_intensity, 0.0, 1.0)
	maze.build(self, hall)
	player_start = maze.start_point * backrooms_car_scale
	_set_hint(no_collision_wall_hint)
	if randomize_no_collision_on_enter:
		_ghost_rng.randomize()
	else:
		_ghost_rng.seed = no_collision_seed
	reroll_no_collision_walls()

func _set_hint(v: float) -> void:
	var m := Maze.M.get_mat(Maze.M.PARTITION) as ShaderMaterial
	if m != null:
		m.set_shader_parameter("ghost_hint", v)

## Picks which partitions lose collision: a fresh shuffle of the eligible list, the first no_collision_wall_ratio of it. Walls
## someone stands in right now are kept open (and counted) so a re-roll never shuts anyone inside a wall.
func reroll_no_collision_walls() -> void:
	if maze == null:
		return
	var pool := maze.eligible_walls()
	var n := 0
	if not pool.is_empty() and no_collision_wall_ratio > 0.0:
		# The share is of every interior partition; walls with furniture against them are just never picked.
		n = clampi(roundi(maze.walls.size() * no_collision_wall_ratio), 1, pool.size())
	for i in range(pool.size() - 1, 0, -1):
		var j := _ghost_rng.randi_range(0, i)
		var t := pool[i]
		pool[i] = pool[j]
		pool[j] = t
	var chosen := {}
	for idx in _walls_occupied():
		if ghost_walls.has(idx):
			chosen[idx] = true
	for idx in pool:
		if chosen.size() >= n:
			break
		chosen[idx] = true
	maze.set_ghosts(chosen)
	ghost_walls.clear()
	for idx in chosen:
		ghost_walls.append(int(idx))
	if not maze.reachable(Maze.cell_of(maze.start_point), Vector2i(Maze.ROWS - 1, Maze.DOOR_COL)):
		push_warning("Backrooms Car: no way from the entry to the EXIT after the no-collision roll")

func _walls_occupied() -> Array[int]:
	var out: Array[int] = []
	var s := backrooms_car_scale
	var who: Array[Node3D] = []
	if player != null:
		who.append(player)
	for e in enemies:
		if is_instance_valid(e) and bool(e.get("alive")):
			who.append(e)
	for n in who:
		for idx in maze.walls_touching(n.global_position / s, 0.45):
			if not out.has(idx):
				out.append(idx)
	return out

# ---------------------------------------------------------------- creature navigation (car space)

## Next point a creature at `p` should walk toward to reach `target` (around solid walls).
func steer_to(p: Vector3, target: Vector3, radius: float) -> Vector3:
	var s := backrooms_car_scale
	var q := maze.steer(p / s, target / s, radius / s) * s
	return Vector3(q.x, p.y, q.z)

func keep_enemy_in(p: Vector3, radius: float) -> Vector3:
	var s := backrooms_car_scale
	var q := maze.keep_in(p / s, radius / s) * s
	return Vector3(q.x, p.y, q.z)

## Clear line between two points (x/z) through the maze.
func can_see(a: Vector3, b: Vector3) -> bool:
	var s := backrooms_car_scale
	return maze.seg_clear(Vector2(a.x, a.z) / s, Vector2(b.x, b.z) / s)

## Eyesight: like can_see, but the no-collision walls block it too (they look like every other wall).
func can_see_visual(a: Vector3, b: Vector3) -> bool:
	var s := backrooms_car_scale
	return maze.seg_clear(Vector2(a.x, a.z) / s, Vector2(b.x, b.z) / s, true)

func _enemy_bounds() -> Rect2:
	var s := backrooms_car_scale
	return Rect2(Maze.X0 * s, (Maze.Z_TOP - Maze.ROWS * Maze.CELL) * s, -Maze.X0 * 2.0 * s, Maze.ROWS * Maze.CELL * s)

func _hidden_chest_pos() -> Vector3:
	return Maze.cell_center(19, 0) * backrooms_car_scale

func _spawn_hidden_chest() -> void:
	var s := backrooms_car_scale
	var z0 := Maze.Z_TOP - Maze.CHAMBERS[0] * Maze.CELL - 1.0
	var z1 := Maze.Z_TOP - (Maze.CHAMBERS[2] + Maze.CHAMBER_ROWS) * Maze.CELL + 1.0
	HiddenChest.spawn(self, _hidden_chest_pos(), PI * 0.5, Rect2((Maze.X0 + 1.0) * s, z1 * s, (-Maze.X0 - 1.0) * 2.0 * s, (z0 - z1) * s))

# ---------------------------------------------------------------- exit

## The EXIT is the green-lit steel door in the far bulkhead of the last chamber: the blocker fills its doorway, the trigger sits
## in the gangway behind it. "EXIT" glows on the box sign above; the line under it counts the entities left.
func _build_exit() -> void:
	var s := backrooms_car_scale
	var door_z := maze.exit_door_z * s
	var ex := Node3D.new()
	ex.name = "ExitPortal"
	add_child(ex)
	if maze.exit_sign_anchor != null:
		ex.position = maze.exit_sign_anchor.position * s
	var title := _add_label3d(ex, "EXIT", Vector3(0.0, 0.0, 0.015), Color(0.92, 1.0, 0.94), 96, 0.0042 * s)
	title.outline_modulate = Color(0.02, 0.25, 0.06)
	title.outline_size = 6
	exit_sub_label = _add_label3d(ex, "", Vector3(0.0, -0.95 * s, 0.25 * s), Color(1.6, 0.5, 0.4), 44, 0.0042 * s)
	exit_sub_label.outline_modulate = Color(0.08, 0.02, 0.0)
	exit_sub_label.outline_size = 8
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	exit_trigger.position = maze.exit_trigger_point * s
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(2.2, 3.0, 1.6) * s
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = StaticBody3D.new()
	exit_blocker.name = "ExitBlocker"
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(Maze.CELL + 0.2, 3.4, 0.4) * s
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = Vector3(0.0, 1.7 * s, door_z)
	add_child(exit_blocker)

func _update_counter() -> void:
	super._update_counter()
	if exit_sub_label != null:
		if exit_locked:
			var n := _mobs_left()
			exit_sub_label.text = "LOCKED // %d ENTITIES" % n if n != 1 else "LOCKED // 1 ENTITY"
		else:
			exit_sub_label.text = "OPEN"
			exit_sub_label.modulate = Color(0.5, 1.8, 0.7)

func _unlock_exit() -> void:
	if not exit_locked:
		return
	super._unlock_exit()
	_set_prompt("THE EXIT DOOR IS OPEN // WALK THROUGH")
	if maze != null:
		var tw := create_tween().set_parallel(true)
		maze.open_exit(tw)

# ---------------------------------------------------------------- creatures

func _post_build() -> void:
	var s := backrooms_car_scale
	var used := [0, 0, 0]
	var spots := [Maze.PALE_SPOTS, Maze.SMILER_SPOTS, Maze.TWISTED_SPOTS]
	var names := ["enemy_backrooms_pale", "enemy_backrooms_smiler", "enemy_backrooms_twisted"]
	var hp_mult := [1.0, 0.8, 1.8]
	var elements := [pale_element, smiler_element, twisted_element]
	var count := clampi(backrooms_creature_count, 0, ROSTER.size())
	for i in count:
		var kind: int = ROSTER[i]
		var list: Array = spots[kind]
		if used[kind] >= list.size():
			continue
		var cell: Vector2i = list[used[kind]]
		used[kind] += 1
		var np: Vector2 = maze.nav_point[cell.x * Maze.COLS + cell.y]
		var pos := Vector3(np.x, 0.0, np.y) * s
		var props := {
			"kind": kind,
			"hp": maxf(backrooms_creature_hp * hp_mult[kind], 1.0),
			"move_speed": creature_move_speed,
			"enemy_element": elements[kind],
			"chip_reward_min": backrooms_chip_reward_min,
			"chip_reward_max": backrooms_chip_reward_max,
			"steer": Callable(self, "steer_to"),
			"keep_in": Callable(self, "keep_enemy_in"),
			"sight": Callable(self, "can_see"),
			"eyesight": Callable(self, "can_see_visual"),
			"smiler_speed_mult": smiler_speed_mult,
			"smiler_sight_range": smiler_sight_range,
			"home": pos,
			"bounds": _enemy_bounds(),
		}
		_spawn_enemy(Creature, props, pos, randf() * TAU, "%s_%d" % [names[kind], used[kind] - 1])
	_graphics_pass()

# ---------------------------------------------------------------- per frame

func _process_car(delta: float) -> void:
	if maze == null:
		return
	_animate_gangways()
	for f in maze.faulty:
		var t: float = pulse_time + float(f["seed"])
		var on := 1.0
		var cyc := fmod(t, 7.3)
		if cyc < 0.9:
			on = 0.15 if fmod(t * 23.0, 1.0) < 0.45 else 1.0
		elif cyc < 1.05:
			on = 0.0
		var hum := 1.0 + 0.04 * sin(t * 47.0)
		(f["mat"] as ShaderMaterial).set_shader_parameter("energy", 2.6 * on * hum)
		(f["light"] as OmniLight3D).light_energy = float(f["base"]) * on * hum
	if no_collision_shuffle_interval > 0.0:
		_shuffle_t += delta
		if _shuffle_t >= no_collision_shuffle_interval:
			_shuffle_t = 0.0
			reroll_no_collision_walls()
			_stutter_t = 0.35
	if _stutter_t > 0.0:
		_stutter_t = maxf(_stutter_t - delta, 0.0)
		var k := 1.0 if _stutter_t <= 0.0 else (0.25 if fmod(_stutter_t * 30.0, 1.0) < 0.5 else 0.8)
		for i in maze.lights.size():
			maze.lights[i].light_energy = maze.light_base[i] * k

## Gangway lamps breathe slowly (deeper with connecting_car_mystery_intensity); the lamps far down the other cars' bellows,
## seen through the airlock portholes, go out for a few seconds now and then and stutter back.
func _animate_gangways() -> void:
	var m := clampf(connecting_car_mystery_intensity, 0.0, 1.0)
	for g in maze.gangway_lights:
		var l := g["light"] as OmniLight3D
		if l == null:
			continue
		var ph := float(g["phase"])
		var v := 1.0 - m * 0.45 * (0.5 + 0.5 * sin(pulse_time * 0.6 + ph))
		if bool(g["far"]) and m > 0.05:
			var cyc := fmod(pulse_time + ph * 7.0, 13.0)
			var dark := 1.0 + 3.0 * m
			if cyc < dark:
				v = 0.0
			elif cyc < dark + 0.5:
				v *= 0.2 if fmod(cyc * 17.0, 1.0) < 0.5 else 1.0
		l.light_energy = float(g["base"]) * v

# ---------------------------------------------------------------- graphics pass (visual only)

## Stale-yellow grade + haze tuning + light shafts, drifting dust, floor litter, glow lights at the exit and PBR / rim on the
## creatures. Never touches collision, AI, damage or timing; every helper returns at once when graphics_pass_enabled is off.
func _graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c):
		return
	var env: Environment = null
	for we in find_children("*", "WorldEnvironment", false, false):
		env = (we as WorldEnvironment).environment
	var sun := get_node_or_null("CeilingKey") as DirectionalLight3D
	GKit.apply_world(self, c, env, sun, {
		"brightness": 1.03, "contrast": 1.06, "saturation": 0.9,
		"shadow": Color(0.86, 0.9, 0.8), "high": Color(1.06, 1.02, 0.88),
		"fog_mul": 1.25, "fog_emission": Color(1.0, 0.9, 0.55), "fog_emission_energy": 0.12,
		"god_ray": 1.8, "glow_cap": 6.0})
	GKit.cap_shadowed_lights(c, hall)
	GKit.dress_meshes(self, c, hall, PackedStringArray(), 40)
	if player != null:
		var anchor := Node3D.new()
		anchor.name = "GPDustAnchor"
		anchor.position = Vector3(0.0, 1.5, 0.0)
		player.add_child(anchor)
		GKit.ambient_particles(anchor, c, {"name": "GPDust", "amount": 90, "extents": Vector3(7.0, 1.4, 7.0), "size": 0.04,
			"lifetime": 9.0, "color": Color(1.0, 0.93, 0.66, 0.32), "velocity": Vector3(0.02, 0.01, 0.0), "turbulence": 0.5, "range": 28.0})
	if maze.exit_sign_anchor != null:
		GKit.fake_glow(self, c, maze.exit_sign_anchor.position * backrooms_car_scale + Vector3(0.0, -0.4, 1.4) * backrooms_car_scale,
			Color(0.45, 1.0, 0.6), 0.9, 5.5 * backrooms_car_scale, 0.0)
	for e in enemies:
		if not is_instance_valid(e):
			continue
		match int(e.get("kind")):
			0: GKit.apply_enemy_look(e, c, "enemy_flesh", Color(0.75, 0.88, 0.95), {"kind": "spores", "color": Color(0.85, 0.9, 0.8, 0.5), "amount": 0.6, "height": 1.4})
			2: GKit.apply_enemy_look(e, c, "enemy_cloth", Color(0.6, 0.45, 0.7), {"kind": "drips", "color": Color(0.1, 0.08, 0.1, 0.6), "amount": 0.5, "height": 1.0})
			_: GKit.apply_enemy_look(e, c, "enemy_cloth", Color(1.0, 0.85, 0.4), {"kind": "sparks", "color": Color(1.0, 0.85, 0.4, 0.5), "amount": 0.4, "height": 1.2})
	_scatter_litter(c)

## Paper sheets and plaster chips on the carpet (MultiMesh, two draw calls). Waits for the floor colliders so every piece sits on
## the real floor, and keeps clear of walls, the entry and the doorway.
func _scatter_litter(c: Dictionary) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_instance_valid(hall) or maze == null:
		return
	var area := Rect2(Maze.X0 + 0.5, Maze.Z_TOP - Maze.ROWS * Maze.CELL + 0.5, -Maze.X0 * 2.0 - 1.0, Maze.ROWS * Maze.CELL - 1.0)
	var start: Vector3 = maze.start_point
	var accept := func(lp: Vector3) -> bool:
		if lp.y > 0.15 or Vector2(lp.x - start.x, lp.z - start.z).length() < 2.5:
			return false
		var q: Vector3 = maze.keep_in(lp, 0.3)
		return Vector2(q.x - lp.x, q.z - lp.z).length() < 0.03
	var paper := PlaneMesh.new()
	paper.size = Vector2(0.3, 0.21)
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.82, 0.78, 0.62)
	pm.roughness = 0.92
	pm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := GKit.scatter(hall, c, paper, pm, area, int(130.0 * procedural_detail_density), procedural_seed, 2.0, 4.0, Vector2(0.7, 1.2), accept, false, 0.06)
	if mi != null:
		mi.name = "GPPaperLitter"
		mi.position.y = 0.012
	var chip := GKit.blob_mesh(procedural_seed + 7, 0.05, 0.5, 0.45, 6, 8)
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.74, 0.7, 0.58)
	cm.roughness = 0.97
	var mc := GKit.scatter(hall, c, chip, cm, area, int(170.0 * procedural_detail_density), procedural_seed + 1, 2.0, 4.0, Vector2(0.5, 1.6), accept, false, 0.3)
	if mc != null:
		mc.name = "GPPlasterChips"
