extends "res://scripts/car_base.gd"
## Biodome Forest (jungle_car_1, formerly the Forest / Jungle car): a glass-and-steel geodesic dome full of old forest, laid out after
## the owner's top-down picture and dressed after the interior one. Space Nomad comes in through the rusted airlock (amber lights) and
## leaves through the rock-framed EXIT bulkhead (cyan lights) at the far end.
##   biodome_layout.gd     the picture turned into metres: dome outline, stream, trails, clearings and every prop and enemy spot
##   biodome_terrain.gd    forest floor + collision, the brook with its waterfalls, the pond, the meadow outside
##   biodome_dome.gd       hexagonal glazing, curved ribs, ring trusses, curb, hanging moss and vines, the forest outside
##   biodome_props.gd      boulders, stepping stones, footbridges, logs, stumps, airlock, EXIT bulkhead, boundary
##   biodome_flora.gd      trees, ferns, grass, bushes, mushrooms, glowing flora, lily pads, wild flytraps
##   forest_monster.gd     the Forest Monster miniboss
## The original jungle enemies (jungle_enemy.gd: Tech Flytrap, Tech Flower, Tech Tick) keep their AI, element and tunables. EXIT opens
## once required_kills_to_unlock of them are down AND the Forest Monster is defeated.

const Layout := preload("res://scripts/biodome_layout.gd")
const Terrain := preload("res://scripts/biodome_terrain.gd")
const Dome := preload("res://scripts/biodome_dome.gd")
const Props := preload("res://scripts/biodome_props.gd")
const Flora := preload("res://scripts/biodome_flora.gd")
const Mats := preload("res://scripts/biodome_materials.gd")
const EnemyScript := preload("res://scripts/jungle_enemy.gd")
const MonsterScript := preload("res://scripts/forest_monster.gd")
const K_FLYTRAP := 0
const K_FLOWER := 1
const K_TICK := 2
const CYAN := Color(0.3, 1.9, 2.1)
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")

@export_group("Biodome Forest")
## Size of the whole dome and everything in it (1 = as laid out from the picture).
@export_range(0.7, 1.5, 0.05) var biodome_scale: float = 1.0
## How solid the hexagonal glass panes look (0 = clear, 1 = frosted).
@export_range(0.0, 1.0, 0.01) var biodome_dome_opacity: float = 0.22
## Brightness of the daylight scattered around inside the dome.
@export_range(0.0, 2.0, 0.05) var biodome_ambient_light: float = 0.65
## Thickness of the sunlit mist hanging under the glass (0 = none).
@export_range(0.0, 0.1, 0.002) var biodome_fog_density: float = 0.018
## How many of the original jungle enemies are placed (they fill the layout's spots in order; 12 = 3 flytraps, 3 flowers, 6 ticks).
@export_range(0, 18) var biodome_enemy_count: int = 12
## Data Chips a defeated jungle enemy drops after a slow kill.
@export_range(0, 12) var biodome_chip_reward_min: int = 1
## Data Chips a defeated jungle enemy drops after a fast kill.
@export_range(0, 12) var biodome_chip_reward_max: int = 3
@export_group("Forest Monster")
@export var forest_miniboss_hp: float = 30.0
## Size of the Forest Monster (1 = 3.4 m tall).
@export_range(0.5, 2.0, 0.05) var forest_miniboss_scale: float = 1.0
## Walking speed of the Forest Monster (m/s).
@export_range(0.5, 8.0, 0.1) var forest_miniboss_speed: float = 2.4
## Data Chips the Forest Monster bursts into when it falls.
@export_range(0, 40) var forest_miniboss_chip_reward_min: int = 6
@export_range(0, 40) var forest_miniboss_chip_reward_max: int = 10
## Attack speed of the Forest Monster (1 = original timing; higher = faster wind-ups and blows).
@export_range(0.5, 2.5, 0.05) var forest_miniboss_attack_speed: float = 1.2
## Show the floor warning markers (swipe wedge, leap circle, root lanes, spore spots). The shockwave ring always shows.
@export var forest_miniboss_show_markers: bool = false
## Degrees per second the Forest Monster turns toward Space Nomad while winding up any attack.
@export_range(30.0, 720.0, 5.0) var forest_miniboss_track_turn_speed: float = 240.0
## m/s it steps after Space Nomad while winding up the swipe (0 = stands still).
@export_range(0.0, 8.0, 0.1) var forest_miniboss_swipe_step_speed: float = 3.0
## Longest SLAM leap (m) and the clip seconds before landing when the leap stops following Space Nomad.
@export_range(3.0, 16.0, 0.5) var forest_miniboss_slam_max_leap: float = 9.0
@export_range(0.0, 1.0, 0.05) var forest_miniboss_slam_track_until: float = 0.2
## Degrees per second each root lane bends toward Space Nomad as it grows (0 = straight lanes).
@export_range(0.0, 240.0, 5.0) var forest_miniboss_root_homing: float = 70.0
## How far ahead of Space Nomad's movement the spore volley aims (0..1), and m/s the landing spots drift after him in flight.
@export_range(0.0, 1.0, 0.05) var forest_miniboss_spore_lead: float = 0.8
@export_range(0.0, 10.0, 0.1) var forest_miniboss_spore_homing: float = 3.0
@export_group("Enemy Difficulty")
## Distance at which a Venus Flytrap lunges
@export var flytrap_snap_range: float = 2.8
## Seconds between Evil Flower spore shots
@export var flower_fire_cooldown: float = 2.8
## Tick Monster rush speed
@export var tick_rush_speed: float = 7.0
## Jungle enemies that must be defeated (with the Forest Monster) before EXIT unlocks. Clamped to how many are placed.
@export var required_kills_to_unlock: int = 10
@export_group("Plant Attacks")
## Flytrap attack-speed multiplier: 1 = original tempo, 2 = twice as fast.
@export_range(0.25, 6.0, 0.05) var flytrap_attack_speed: float = 2.0
## Spores per Evil Flower burst
@export_range(1, 20, 1) var flower_burst_count: int = 5
## Seconds between spores inside one burst
@export_range(0.15, 3.0, 0.01) var flower_burst_shot_interval: float = 0.45
## Seconds of silence after a burst
@export_range(0.0, 10.0, 0.1) var flower_burst_pause: float = 3.0
## Evil Flower range (metres)
@export_range(1.0, 300.0, 1.0) var flower_range: float = 100.0
@export_group("Tech Enemy Visuals")
@export_range(0.05, 4.0, 0.01) var tech_tick_scale: float = 0.6
@export_range(0.05, 6.0, 0.01) var tech_flower_scale: float = 1.7
@export_range(0.05, 6.0, 0.01) var tech_flytrap_scale: float = 1.8
@export_range(0.1, 4.0, 0.05) var jungle_enemy_anim_speed: float = 1.0

var L: Layout
var props: Props
@export_group("Graphics Pass")
## Master switch and quality tier (0 off, 1 low, 2 medium, 3 high) for the whole Graphics Pass on this car (graphics_kit.gd).
@export var graphics_pass_enabled: bool = true
@export_range(0, 3) var graphics_quality_tier: int = 2
@export_range(0.0, 1.0, 0.01) var color_grade_strength: float = 0.7
@export_range(0.0, 1.5, 0.05) var god_ray_strength: float = 0.6
@export_range(0.0, 2.0, 0.05) var foliage_density: float = 1.0
@export_range(0.0, 1.0, 0.01) var foliage_wind_strength: float = 0.4
@export_range(0.0, 2.0, 0.05) var ambient_particle_amount: float = 1.0
@export_range(0.0, 1.0, 0.01) var enemy_rim_strength: float = 0.5
@export_range(0.5, 3.0, 0.05) var emission_energy_scale: float = 1.0
@export_range(0.5, 2.0, 0.05) var tonemap_exposure: float = 1.1
@export_range(0.0, 1.5, 0.05) var glow_intensity: float = 0.6
@export_range(0.0, 1.0, 0.01) var enemy_sss_strength: float = 0.3
@export_range(0.5, 3.0, 0.05) var enemy_emissive_scale: float = 1.3
@export_range(0.0, 1.0, 0.01) var enemy_particle_amount: float = 0.5
@export_range(0.0, 1.5, 0.05) var bloom_cap_on_telegraphs: float = 0.4

var flora: Flora
var dome: Dome
var monster: Node3D
var sun: DirectionalLight3D
var exit_status_label: Label3D
var kills: int = 0
var required_kills: int = 0
var _jungle: Array[Node3D] = []

func _init() -> void:
	car_element = "Earth"
	car_display_name = "ENTERING: BIODOME FOREST"

func _init_theme() -> void:
	car_element = "Earth"
	car_title = "BIODOME FOREST"
	accent = CYAN
	hit_text_color = Color(0.75, 1.0, 0.6)

func _start_prompt() -> String:
	return "LEFT CLICK TO SLASH // CLEAR THE FOREST AND FELL THE FOREST MONSTER TO OPEN THE EXIT"

func _counter_text() -> String:
	var boss := "FOREST MONSTER DOWN" if monster == null or not bool(monster.get("alive")) else "FOREST MONSTER AWAITS"
	return "EXIT LOCKED // KILLS %d/%d // %s" % [mini(kills, required_kills), required_kills, boss]

func _update_counter() -> void:
	super._update_counter()
	if exit_sub_label != null:
		exit_sub_label.text = "EXIT OPEN" if not exit_locked else "EXIT LOCKED"
	if exit_status_label != null:
		if not exit_locked:
			exit_status_label.text = "ALL CLEAR"
		else:
			var left := maxi(required_kills - kills, 0) + (1 if monster != null and bool(monster.get("alive")) else 0)
			exit_status_label.text = "THREATS REMAINING: %d" % left

# ---------------------------------------------------------------- world

func _build_environment() -> void:
	var sky := Sky.new()
	var sm := Mats.shader("sky", {"noise_tex": Mats.tex("foam.png")})
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = biodome_ambient_light
	env.ambient_light_sky_contribution = 0.85
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.fog_enabled = biodome_fog_density > 0.0
	env.fog_light_color = Color(0.74, 0.82, 0.78)
	env.fog_density = biodome_fog_density * 0.2
	env.fog_sky_affect = 0.1
	env.fog_aerial_perspective = 0.3
	env.volumetric_fog_enabled = biodome_fog_density > 0.0
	env.volumetric_fog_density = biodome_fog_density
	env.volumetric_fog_albedo = Color(0.86, 0.92, 0.86)
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 48.0
	env.volumetric_fog_sky_affect = 0.0
	env.volumetric_fog_ambient_inject = 0.25
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.glow_enabled = true
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# the scene's old MoonLight becomes the sun pouring through the glass
	sun = get_node_or_null("MoonLight") as DirectionalLight3D
	if sun == null:
		sun = DirectionalLight3D.new()
		add_child(sun)
	sun.transform = Transform3D.IDENTITY
	sun.rotation_degrees = Vector3(-50.0, -32.0, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.8)
	sun.light_energy = 1.2
	sun.light_volumetric_fog_energy = 1.4
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	sun.directional_shadow_blend_splits = true

func _build_world() -> void:
	L = Layout.new(biodome_scale, 17.0)
	Terrain.new(L).build(world_root)
	dome = Dome.new(L, biodome_dome_opacity)
	dome.build(world_root)
	props = Props.new(L)
	props.build(world_root)
	flora = Flora.new(L, props.solids)
	flora.build(world_root, dome)
	player_start = props.start_pos

func _build_exit() -> void:
	var z: float = props.exit_z
	var ex := Node3D.new()
	ex.name = "ExitBulkhead"
	ex.position = props.exit_sign_pos
	add_child(ex)
	var title := _add_label3d(ex, "EXIT", Vector3(0.0, 0.25, 0.0), CYAN, 96, 0.0062)
	title.outline_modulate = Color(0.0, 0.08, 0.1)
	title.outline_size = 14
	exit_sub_label = _add_label3d(ex, "EXIT LOCKED", Vector3(0.0, -0.34, 0.05), Color(2.2, 0.75, 0.2), 56, 0.0045)
	exit_sub_label.outline_modulate = Color(0.1, 0.03, 0.0)
	exit_sub_label.outline_size = 10
	exit_status_label = _add_label3d(ex, "", Vector3(0.0, 0.85, 0.05), Color(1.6, 1.9, 1.5), 52, 0.0045)
	exit_status_label.outline_modulate = Color(0.02, 0.06, 0.02)
	exit_status_label.outline_size = 10
	# the sign hangs on the boulder lintel: draw it over the rocks so it reads from the clearing
	for lb: Label3D in [title, exit_sub_label, exit_status_label]:
		lb.no_depth_test = true
		lb.render_priority = 2
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	exit_trigger.position = Vector3(0.0, 1.7, z - 1.9)
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(2.4, 3.0, 1.6)
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = StaticBody3D.new()
	exit_blocker.name = "ExitBlocker"
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(3.2, 3.6, 0.5)
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = Vector3(0.0, 1.8, z - 0.1)
	add_child(exit_blocker)

func _unlock_exit() -> void:
	if not exit_locked:
		return
	super._unlock_exit()
	_set_prompt("THE EXIT IS OPEN // WALK THROUGH THE BULKHEAD")
	exit_sub_label.modulate = CYAN
	exit_sub_label.outline_modulate = Color(0.0, 0.1, 0.14)
	var tw := create_tween().set_parallel(true)
	if props.exit_door_l != null:
		tw.tween_property(props.exit_door_l, "position:x", -1.45, 1.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	if props.exit_door_r != null:
		tw.tween_property(props.exit_door_r, "position:x", 1.45, 1.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	for l in props.exit_lights:
		tw.tween_property(l, "light_energy", 3.0, 0.8)
	for m in props.exit_strips:
		tw.tween_property(m, "emission_energy_multiplier", 5.0, 0.8)

# ---------------------------------------------------------------- enemies

func _post_build() -> void:
	DataChips.min_data_chips_drop = mini(biodome_chip_reward_min, biodome_chip_reward_max)
	DataChips.max_data_chips_drop = maxi(biodome_chip_reward_min, biodome_chip_reward_max)
	if health_hud != null:
		health_hud.set("min_data_chips_drop", DataChips.min_data_chips_drop)
		health_hud.set("max_data_chips_drop", DataChips.max_data_chips_drop)
	var start := props.start_pos
	var n := clampi(biodome_enemy_count, 0, Layout.ENEMY_SPOTS.size())
	for i in n:
		var s: Array = Layout.ENEMY_SPOTS[i]
		var kind: int = s[0]
		var p := L.w(s[1], s[2])
		p.y = L.height(p.x, p.z)
		var yaw := atan2(start.x - p.x, start.z - p.z)
		var e := _spawn_enemy(EnemyScript, {
			"kind": kind, "snap_range": flytrap_snap_range, "fire_cooldown": flower_fire_cooldown, "attack_speed": flytrap_attack_speed,
			"burst_count": flower_burst_count, "burst_shot_interval": flower_burst_shot_interval, "burst_pause": flower_burst_pause,
			"flower_range": flower_range, "rush_speed": tick_rush_speed, "model_scale": [tech_flytrap_scale, tech_flower_scale, tech_tick_scale][kind],
			"anim_speed": jungle_enemy_anim_speed,
		}, p, yaw, ["enemy_venus_flytrap", "enemy_evil_flower", "enemy_tick_monster"][kind])
		_jungle.append(e)
	required_kills = clampi(required_kills_to_unlock, 1, _jungle.size()) if _jungle.size() > 0 else 0
	var hp := L.wv(Layout.BOSS_HOME)
	hp.y = L.height(hp.x, hp.z)
	monster = _spawn_enemy(MonsterScript, {
		"layout": L, "solids": props.solids, "max_hp": forest_miniboss_hp, "hp": forest_miniboss_hp, "monster_scale": forest_miniboss_scale,
		"move_speed": forest_miniboss_speed, "font": project_font,
		"attack_speed": forest_miniboss_attack_speed, "show_attack_markers": forest_miniboss_show_markers,
		"track_turn_speed": forest_miniboss_track_turn_speed, "swipe_step_speed": forest_miniboss_swipe_step_speed,
		"slam_max_leap": forest_miniboss_slam_max_leap, "slam_track_until": forest_miniboss_slam_track_until,
		"root_homing": forest_miniboss_root_homing, "spore_lead": forest_miniboss_spore_lead, "spore_homing": forest_miniboss_spore_homing,
	}, hp, atan2(start.x - hp.x, start.z - hp.z), "forest_monster")
	_update_counter()
	_graphics_pass.call_deferred()

func _on_enemy_defeated(e: Node3D) -> void:
	mobs_defeated += 1
	if e == monster:
		var lo := mini(forest_miniboss_chip_reward_min, forest_miniboss_chip_reward_max)
		var hi := maxi(forest_miniboss_chip_reward_min, forest_miniboss_chip_reward_max)
		_spawn_chip_burst(e.global_position + Vector3(0.0, 1.2, 0.0), randi_range(lo, hi))
		_show_banner("FOREST MONSTER FELLED")
	else:
		kills += 1
	_update_counter()
	_try_unlock()

func _try_unlock() -> void:
	if exit_locked and kills >= required_kills and (monster == null or not bool(monster.get("alive"))):
		_unlock_exit()

## Jungle hits keep their old weights (flytrap snap 25, tick 10, spores 15); the Forest Monster says what its blow was worth.
func _on_enemy_hit_player(source: Node3D) -> void:
	if is_exiting or player == null or PlayerHealth.is_dead:
		return
	var dmg := 15.0
	if source == monster:
		dmg = float(monster.get("contact_damage"))
	else:
		var k = source.get("kind")
		if k != null:
			dmg = 25.0 if int(k) == K_FLYTRAP else (10.0 if int(k) == K_TICK else 15.0)
	if not PlayerHealth.damage(dmg):
		return
	_show_banner("HIT // -%d HP" % int(dmg))
	var away := player.global_position - source.global_position
	away.y = 0.0
	if away.length_squared() > 0.0001:
		player.velocity += away.normalized() * (7.0 if source == monster else 5.0)
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)
	_after_player_hit(source)

## Tech Ticks run on flat code-driven paths: keep them on the forest floor, out of trunks and boulders, and at ground height.
func _process_car(delta: float) -> void:
	for e in _jungle:
		if not is_instance_valid(e) or not bool(e.get("alive")):
			continue
		var p := e.position
		if int(e.get("kind")) == K_TICK:
			if not L.walkable(p.x, p.z, 0.3):
				var c := Vector3(0.0, p.y, L.zc())
				var inward := (c - p)
				inward.y = 0.0
				p += inward.normalized() * 0.12 * (delta * 60.0) # was 0.12 per frame: now frame-rate independent (same speed at 60 fps)
			for s: Array in props.solids:
				var sc: Vector3 = s[0]
				var d := Vector2(p.x - sc.x, p.z - sc.z)
				var r: float = float(s[1]) + 0.35
				if d.length() < r and d.length() > 0.001:
					var push := d.normalized() * (r - d.length())
					p.x += push.x
					p.z += push.y
		p.y = L.height(p.x, p.z)
		e.position = p

# ---------------------------------------------------------------- hidden chest

func _hidden_chest_pos() -> Vector3:
	var p := L.wv(Layout.CHEST_SPOT)
	return Vector3(p.x, L.height(p.x, p.z) - HiddenChest.SINK, p.z)

func _spawn_hidden_chest() -> void:
	HiddenChest.spawn(self, _hidden_chest_pos(), 2.1)

# ---------------------------------------------------------------- graphics pass (visual only)

## Dome-forest look: green-teal grade with warm light shafts, PBR upgrade of the plain materials, pollen and fireflies around the
## player, instanced ground cover and pebbles on the real collision floor, and PBR / rim / spore accents on every enemy.
func _graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c) or not is_inside_tree():
		return
	var we: WorldEnvironment = null
	for ch in get_children():
		if ch is WorldEnvironment:
			we = ch
	GKit.apply_world(self, c, we.environment if we != null else null, sun, {
		"brightness": 1.04, "contrast": 1.08, "saturation": 1.12, "shadow": Color(0.86, 1.0, 0.97), "high": Color(1.06, 1.0, 0.86),
		"god_ray": 1.5, "glow_cap": 8.0, "fog_mul": 1.0})
	GKit.dress_meshes(self, c, world_root, PackedStringArray(["Player"]))
	GKit.cap_shadowed_lights(c, self)
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPPollen", "amount": 150, "extents": Vector3(9, 3.5, 9), "size": 0.07, "lifetime": 8.0,
			"color": Color(1.0, 0.95, 0.6, 0.32), "velocity": Vector3(0.05, 0.03, 0.02), "turbulence": 0.5})
		GKit.ambient_particles(player, c, {"name": "GPFireflies", "amount": 26, "extents": Vector3(10, 2.5, 10), "size": 0.13, "lifetime": 6.0,
			"color": Color(0.55, 1.0, 0.7, 0.9), "velocity": Vector3(0.0, 0.02, 0.0), "turbulence": 0.9})
	# ground cover needs the floor collision to exist in the physics space
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree() or world_root == null:
		return
	var accept := func(lp: Vector3) -> bool:
		if not L.walkable(lp.x, lp.z, 0.2):
			return false
		var sn := L.stream_near(lp.x, lp.z)
		return float(sn[0]) > float(sn[2]) + 0.9
	var area := Rect2(-16.0 * L.s, (Layout.Z_EXIT + 1.5) * L.s, 32.0 * L.s, 62.0 * L.s)
	var seed_ := int(c["procedural_seed"])
	GKit.scatter(world_root, c, GKit.grass_mesh(seed_, 8, 0.26, 0.03), GKit.sway_material(c, Color(0.06, 0.2, 0.05), Color(0.42, 0.62, 0.2)), area, 1100, seed_ + 1, 30.0, 60.0, Vector2(0.7, 1.4), accept)
	GKit.scatter(world_root, c, GKit.grass_mesh(seed_ + 5, 5, 0.5, 0.05), GKit.sway_material(c, Color(0.05, 0.22, 0.1), Color(0.3, 0.7, 0.35), 1.3, 0.15), area, 120, seed_ + 2, 30.0, 60.0, Vector2(0.7, 1.3), accept)
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.4, 0.42, 0.38)
	rock_mat.roughness = 0.92
	GKit.make_sdk(self, c).apply_pbr_detail(rock_mat, "grandstand_concrete", GKit.PBR["stone"][1])
	GKit.scatter(world_root, c, GKit.blob_mesh(seed_ + 9, 0.16, 0.4, 0.6), rock_mat, area, 120, seed_ + 3, 30.0, 60.0, Vector2(0.5, 1.6), accept, true, 0.3)
	# enemies and the miniboss (shared enemy base scripts are untouched: only the materials are mutated)
	for e in _jungle:
		if is_instance_valid(e):
			GKit.apply_enemy_look(e, c, "enemy_cyber", Color(0.4, 1.0, 0.6), {"kind": "spores", "color": Color(0.7, 1.0, 0.5, 0.6), "height": 0.9})
	if monster != null and is_instance_valid(monster):
		GKit.apply_enemy_look(monster, c, "enemy_bark", Color(0.6, 1.0, 0.4), {"kind": "spores", "color": Color(0.6, 1.0, 0.4, 0.5), "height": 1.4, "amount": 1.5})
