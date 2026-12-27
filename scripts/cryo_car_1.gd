extends "res://scripts/car_base.gd"
## Cryo Car (cryo_car_1): a long cryo-sleeper car laid out after the owner's top-down picture and drawn after the interior one.
##   cryo_car_builder.gd     the steel: diamond-plate deck, bays, dividers, ribs, frosted windows, black ice, snow drifts, icicles, cables
##   cryo_car_materials.gd   frosted steel / ice / snow / glass shaders (assets/cryo_car/shaders)
##   cryo_models.gd          code-built cryo-tank, Cryo-Tick and Cryo-Drone meshes
##   cryo_tank.gd            one tank: glowing fluid, frozen sleeper, the rattle -> crack -> shatter breakout
##   cryo_tick.gd / cryo_drone.gd / cryo_specimen.gd   the three enemies
## Rows of tanks line both walls. Walk near one (tank_breakout_trigger_radius) or past it and every live tank in that bay breaks open,
## one after another (tank_breakout_stagger_delay), letting out Cryo-Ticks and defrosted specimens; the ceiling drones of the bay
## drop down too. Black ice cuts Space Nomad's grip to ice_friction_multiplier; deep snow drifts slow and chill him.
## EXIT (the far bulkhead) stays locked until every threat in the car is defeated.

const Builder := preload("res://scripts/cryo_car_builder.gd")
const Mats := preload("res://scripts/cryo_car_materials.gd")
const Look := preload("res://scripts/frozen_look.gd")
const TankScript := preload("res://scripts/cryo_tank.gd")
const TickScript := preload("res://scripts/cryo_tick.gd")
const DroneScript := preload("res://scripts/cryo_drone.gd")
const SpecimenScript := preload("res://scripts/cryo_specimen.gd")
const INK_LAYER := 1 << 19
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const P7 := preload("res://scripts/graphics_kit/pair7_shapes.gd")
## Out-of-the-way spots for the hidden chest (x, z); pushed clear of tanks and props.
const CHEST_SPOTS := [[-8.0, 14.6], [8.0, 14.6], [-8.2, -12.6], [8.2, -26.6], [-8.2, -42.6], [8.2, -56.8]]

@export_group("Cryo Car")
## Element of the car, its enemies and the room-entry banner (the Laser Light Blade's 1.5x triangle uses it).
@export_enum("Fire", "Water", "Earth", "Frozen") var cryo_element: String = "Water"
## Cryo-tanks along the walls (16 = as in the picture; the live ones come first, then the sleepers, then one spare).
@export_range(0, 17) var cryo_tank_count: int = 16
## A bay's tanks break open when Space Nomad comes this close (metres) to one of them, or walks past it.
@export_range(1.0, 30.0, 0.5) var tank_breakout_trigger_radius: float = 8.0
## Seconds between one tank breaking open and the next in the same bay.
@export_range(0.0, 6.0, 0.05) var tank_breakout_stagger_delay: float = 1.2
## Grip left on black ice (1 = normal floor, 0.05 = almost frictionless). Also how well Cryo-Ticks turn on it.
@export_range(0.02, 1.0, 0.01) var ice_friction_multiplier: float = 0.2
## Thickness of the low rolling cryo-mist and of the burst from a broken tank (0 = none).
@export_range(0.0, 1.0, 0.05) var cryo_mist_density: float = 0.5
@export_group("Cryo Enemies")
## Cryo-Tick scuttle speed (m/s); its leap is 2.3x this.
@export_range(0.5, 14.0, 0.1) var cryo_tick_speed: float = 5.0
@export var cryo_tick_hp: float = 2.0
## Cryo-Ticks sleeping in each tick tank.
@export_range(0, 3) var cryo_ticks_per_tank: int = 2
## Hit points of a Cryo-Drone.
@export var cryo_drone_hp: float = 3.0
## Cryo-Drone hover speed (m/s); its dive is 3.2x this.
@export_range(0.5, 12.0, 0.1) var cryo_drone_speed: float = 3.4
## Cryo-Drones parked up among the ceiling pipes (up to 6).
@export_range(0, 6) var cryo_drone_count: int = 4
@export var cryo_specimen_hp: float = 4.0
## Walking speed of a thawed specimen (m/s); runners are 2.4x faster.
@export_range(0.3, 6.0, 0.1) var cryo_specimen_speed: float = 1.7
@export_group("Cryo Chips")
## Data Chips a defeated enemy drops after a slow kill.
@export_range(0, 12) var cryo_chip_reward_min: int = 1
## Data Chips a defeated enemy drops after a fast kill.
@export_range(0, 12) var cryo_chip_reward_max: int = 3
@export_group("Cryo Chill")
## Move speed multiplier inside the deep snow drifts.
@export_range(0.1, 1.0, 0.05) var cryo_chill_speed_mult: float = 0.6
@export var cryo_chill_damage: float = 2.0
## Chill stacks added to Space Nomad per snow-drift damage tick and per enemy hit. Stacks reach Elements.freeze_threshold = frozen solid.
@export_range(0, 10) var snow_chill_stacks_per_tick: int = 1
@export_range(0, 10) var enemy_chill_stacks_per_hit: int = 1
@export_range(0.1, 10.0, 0.1) var cryo_chill_ticks_per_second: float = 1.0
@export_group("Cryo Atmosphere")
## Brightness of the ceiling lamps.
@export_range(0.0, 4.0, 0.05) var lamp_brightness: float = 1.0
## Strength of the drawn ink outlines (0 = off).
@export_range(0.0, 1.0, 0.05) var ink_outline_strength: float = 0.55
@export_group("Cryo Blizzard")
## How thick the blizzard outside the windows is (0 = the old clear view of the icy void, 1 = a white-out you can't see through).
@export_range(0.0, 1.0, 0.05) var blizzard_strength: float = 1.0
## How fast the snow outside tears past the windows (m/s).
@export_range(2.0, 40.0, 0.5) var blizzard_wind_speed: float = 18.0

@export_group("Graphics Pass")
## Master switch and quality tier (0 off, 1 low, 2 medium, 3 high) for the whole Graphics Pass on this car (graphics_kit.gd).
@export var graphics_pass_enabled: bool = true
@export_range(0, 3) var graphics_quality_tier: int = 2
@export_range(0.0, 1.0, 0.01) var color_grade_strength: float = 0.7
@export_range(0.0, 2.0, 0.05) var volumetric_fog_scale: float = 1.0
@export_range(0.0, 2.0, 0.05) var foliage_density: float = 1.0
@export_range(0.0, 2.0, 0.05) var procedural_detail_density: float = 1.0
@export var procedural_seed: int = 1337
@export_range(0.0, 2.0, 0.05) var ambient_particle_amount: float = 1.0
@export_range(0, 2) var particle_quality: int = 2
@export_range(0.0, 1.0, 0.01) var enemy_rim_strength: float = 0.5
@export_range(0.0, 1.0, 0.01) var enemy_sss_strength: float = 0.3
@export_range(0.5, 3.0, 0.05) var enemy_emissive_scale: float = 1.3
@export_range(0.0, 1.0, 0.01) var enemy_particle_amount: float = 0.5
@export_range(0.0, 1.5, 0.05) var bloom_cap_on_telegraphs: float = 0.4
@export_range(1, 8) var max_shadowed_local_lights: int = 4
## Height (m) of the decorative noise-displaced frost crust mounds on the deck (visual only, no collision).
@export_range(0.0, 0.15, 0.005) var displace_strength: float = 0.06
## Instances of ice-crystal clusters along the walls (0 = none).
@export_range(0, 400) var ice_crystal_count: int = 90

var door_l: MeshInstance3D
var door_r: MeshInstance3D
var exit_light: OmniLight3D
var exit_count_label: Label3D
var _bld: Builder
var _mats: Dictionary = {}
var _tanks: Array[Dictionary] = []   # {node, bay, z, creatures}
var _drones: Array[Node3D] = []
var _lamps: Array[Dictionary] = []
var _warm: Array[Dictionary] = []
var _base_accel: float = 22.0
var _base_decel: float = 30.0
var _base_speed: float = 6.5
var _saved: bool = false
var _chill_accum: float = 0.0
var _banner_cd: float = 0.0

func _init() -> void:
	car_element = "Water"
	car_display_name = "ENTERING: CRYO CAR"
	player_start = Vector3(0.0, 0.05, 20.5)

func _init_theme() -> void:
	car_element = cryo_element
	car_title = "CRYO CAR"
	accent = Color(0.3, 1.7, 2.4)
	hit_text_color = Color(0.6, 0.9, 1.0)

func _ready() -> void:
	super._ready()
	_entry_banner()
	_graphics_pass.call_deferred()

## The room-entry banner in one line. The Elements autoload shows its own two-line banner two frames after a car loads; this one takes
## its place right after that.
func _entry_banner() -> void:
	for k in 4:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	var el := get_node_or_null("/root/Elements")
	if el != null and el.get("show_room_banner"):
		el.call("show_banner", "%s — ELEMENT: %s" % [car_display_name, cryo_element.to_upper()], "")

func _start_prompt() -> String:
	return "THE TANKS ARE WAKING // CLEAR EVERY THREAT TO OPEN THE EXIT"

func _counter_text() -> String:
	return "EXIT LOCKED // THREATS REMAINING %d" % _mobs_left()

func _update_counter() -> void:
	super._update_counter()
	if exit_count_label != null:
		exit_count_label.text = "ALL CLEAR" if not exit_locked else "THREATS REMAINING: %d" % _mobs_left()
	if exit_sub_label != null:
		exit_sub_label.text = "EXIT OPEN" if not exit_locked else "EXIT LOCKED"

func _exit_tree() -> void:
	_restore_player()

# ---------------------------------------------------------------- world

func _build_environment() -> void:
	var sky := Sky.new()
	sky.sky_material = Mats.void_sky()
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.6, 0.7)
	env.ambient_light_energy = 0.62
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.15
	env.tonemap_white = 3.2
	env.ssao_enabled = true
	env.ssao_radius = 1.0
	env.ssao_intensity = 2.2
	env.ssao_light_affect = 0.15
	env.glow_enabled = true
	env.glow_intensity = 0.85
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.0
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.006 + 0.012 * cryo_mist_density
	env.volumetric_fog_albedo = Color(0.78, 0.9, 1.0)
	env.volumetric_fog_emission = Color(0.01, 0.025, 0.035)
	env.volumetric_fog_emission_energy = 0.6
	env.volumetric_fog_length = 52.0
	env.volumetric_fog_anisotropy = 0.3
	env.volumetric_fog_ambient_inject = 0.25
	env.volumetric_fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.02
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

func _build_world() -> void:
	_bld = Builder.new()
	_bld.build(cryo_tank_count)
	_mats = Mats.car().duplicate()
	# the EXIT sign turns cyan when it opens: give this car instance its own copy so the cached one stays red
	_mats["exit"] = (_mats["exit"] as Material).duplicate()
	for a: String in _bld.m.areas:
		var mesh := _bld.m.commit(a, _mats)
		if mesh.get_surface_count() == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Cryo_" + a
		mi.mesh = mesh
		if a in ["floor", "glow", "blackice", "snow", "ice"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world_root.add_child(mi)
		if a == "door_l":
			door_l = mi
		elif a == "door_r":
			door_r = mi
	_build_collision()
	_build_tanks()
	_build_lights()
	_build_mist()
	_build_window_snow()
	_build_blizzard()
	_build_probes()
	_add_ink()

func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	for d: Dictionary in _bld.solids:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = d.size
		cs.shape = sh
		cs.transform = d.xf
		body.add_child(cs)
	for c: Dictionary in _bld.cylinders:
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = c.r
		sh.height = c.h
		cs.shape = sh
		cs.position = c.pos
		body.add_child(cs)
	world_root.add_child(body)

func _build_tanks() -> void:
	for i in _bld.tank_slots.size():
		var s: Dictionary = _bld.tank_slots[i]
		var t: Node3D = TankScript.new()
		t.name = "CryoTank%d" % i
		t.set("content", s.content)
		t.set("index", i)
		t.set("mist", cryo_mist_density)
		t.transform = s.xf
		world_root.add_child(t)
		t.connect("broke_open", _on_tank_broke_open)
		_tanks.append({"node": t, "bay": int(s.bay), "z": (s.xf as Transform3D).origin.z, "content": s.content, "creatures": []})

func _build_lights() -> void:
	var lamp_col := Color(0.78, 0.93, 1.0)
	for k in _bld.lamps.size():
		var p := _bld.lamps[k]
		var s := SpotLight3D.new()
		s.position = p + Vector3(0.0, -0.3, 0.0)
		s.rotation.x = -PI * 0.5
		s.light_color = lamp_col
		s.spot_range = 11.0
		s.spot_angle = 64.0
		s.spot_angle_attenuation = 0.7
		s.spot_attenuation = 0.85
		s.shadow_enabled = true
		s.shadow_bias = 0.05
		s.light_volumetric_fog_energy = 1.4
		world_root.add_child(s)
		_lamps.append({"spot": s, "seed": k * 5.17, "bad": k == 2})
	# cyan strip lights along the ceiling chamfers
	for k in _bld.strips.size():
		var l := _add_light(world_root, _bld.strips[k], Color(0.42, 0.9, 1.0), 1.1, 5.5)
		l.light_volumetric_fog_energy = 0.6
	# warm amber wall heaters / vents
	for k in _bld.heaters.size():
		var h: Dictionary = _bld.heaters[k]
		var l := _add_light(world_root, h.pos, Color(1.0, 0.56, 0.2), 1.6, 4.8)
		l.light_volumetric_fog_energy = 1.2
		_warm.append({"light": l, "e": 1.6, "seed": k * 2.3})
	for k in _bld.floor_heaters.size():
		var l := _add_light(world_root, _bld.floor_heaters[k], Color(1.0, 0.5, 0.16), 1.2, 3.2)
		_warm.append({"light": l, "e": 1.2, "seed": k * 3.9 + 1.0})
	# cold light from the void falling in through the frosted windows
	for w: Dictionary in _bld.windows:
		var s := SpotLight3D.new()
		var side: float = w.side
		s.position = (w.pos as Vector3) + Vector3(side * 1.2, 0.6, 0.0)
		s.basis = Basis.looking_at(Vector3(-side, -0.5, 0.0))
		s.light_color = Color(0.62, 0.8, 1.0)
		s.light_energy = 2.4 if w.broken else 1.4
		s.spot_range = 9.0
		s.spot_angle = 38.0
		s.light_volumetric_fog_energy = 2.5
		world_root.add_child(s)

## Low cryo-mist rolling over the deck: a thin fog layer plus big slow puffs.
func _build_mist() -> void:
	if cryo_mist_density <= 0.0:
		return
	var ze := Builder.z_exit()
	var span := Builder.Z0 - ze
	var v := FogVolume.new()
	v.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	v.size = Vector3(Builder.HW * 2.0, 1.1, span)
	v.position = Vector3(0.0, 0.25, (Builder.Z0 + ze) * 0.5)
	var fm := FogMaterial.new()
	fm.density = 0.55 * cryo_mist_density
	fm.albedo = Color(0.82, 0.93, 1.0)
	fm.emission = Color(0.02, 0.05, 0.07)
	fm.edge_fade = 0.6
	fm.height_falloff = 1.2
	v.material = fm
	world_root.add_child(v)
	var g := GPUParticles3D.new()
	g.name = "FloorMist"
	g.amount = int(40 + 120 * cryo_mist_density)
	g.lifetime = 9.0
	g.preprocess = 9.0
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.position = Vector3(0.0, 0.25, (Builder.Z0 + ze) * 0.5)
	g.visibility_aabb = AABB(Vector3(-11.0, -1.0, -span * 0.5 - 2.0), Vector3(22.0, 4.0, span + 4.0))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(Builder.HW - 0.8, 0.12, span * 0.5)
	pm.direction = Vector3(1.0, 0.0, 0.25)
	pm.spread = 180.0
	pm.flatness = 1.0
	pm.initial_velocity_min = 0.08
	pm.initial_velocity_max = 0.3
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.4
	pm.turbulence_noise_scale = 6.0
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.06
	pm.scale_min = 1.6
	pm.scale_max = 3.4
	var rt := GradientTexture1D.new()
	rt.gradient = Look.fade(0.16 + 0.12 * cryo_mist_density)
	pm.color_ramp = rt
	g.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1.4, 1.4)
	q.material = Look.puff_material(Color(0.82, 0.93, 1.0), true)
	g.draw_pass_1 = q
	world_root.add_child(g)

## Snow blowing in through the shattered windows.
func _build_window_snow() -> void:
	for w: Dictionary in _bld.windows:
		if not w.broken:
			continue
		var side: float = w.side
		var g := GPUParticles3D.new()
		g.amount = 90
		g.lifetime = 2.6
		g.preprocess = 2.6
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.position = (w.pos as Vector3) + Vector3(side * 0.2, 0.0, 0.0)
		g.visibility_aabb = AABB(Vector3(-6.0, -4.0, -4.0), Vector3(12.0, 7.0, 8.0))
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(0.1, 0.7, 1.0)
		pm.direction = Vector3(-side, -0.2, 0.0)
		pm.spread = 20.0
		pm.initial_velocity_min = 2.2
		pm.initial_velocity_max = 4.2
		pm.gravity = Vector3(0.0, -1.6, 0.0)
		pm.damping_min = 0.6
		pm.damping_max = 1.2
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 0.8
		pm.turbulence_noise_scale = 2.0
		pm.scale_min = 0.5
		pm.scale_max = 1.0
		g.process_material = pm
		var q := QuadMesh.new()
		q.size = Vector2(0.05, 0.05)
		q.material = Look.puff_material(Color(0.95, 0.98, 1.0), true)
		g.draw_pass_1 = q
		world_root.add_child(g)

## A heavy blizzard outside the windows: sheets of driven snow one behind another (the last one a solid white-out) along both sides
## of the hull, and flakes racing past just outside each window. The steel hides all of it except through the windows.
func _build_blizzard() -> void:
	if blizzard_strength <= 0.0:
		return
	var ze := Builder.z_exit()
	var z_mid := (Builder.Z0 + ze) * 0.5
	var length := Builder.Z0 - ze + 100.0
	# depth outside the wall (m), pattern size, white-out, driven snow, draw order
	var sheets := [[0.8, 0.7, 0.22, 0.75, -7], [2.2, 1.0, 0.35, 0.7, -8], [5.0, 1.6, 0.5, 0.6, -9], [11.0, 2.6, 2.0, 0.4, -10]]
	for side: float in [-1.0, 1.0]:
		for sh: Array in sheets:
			var d: float = sh[0]
			var h := 10.0 + d * 3.0
			var mi := MeshInstance3D.new()
			mi.name = "Blizzard"
			var q := QuadMesh.new()
			q.size = Vector2(length + d * 8.0, h)
			mi.mesh = q
			mi.position = Vector3(side * (Builder.HW + d), 2.4, z_mid)
			mi.rotation.y = PI * 0.5
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var sm := Mats.shader("blizzard_outside", {"noise": Mats.tex("grime"), "pattern": sh[1], "haze": sh[2], "streaks": sh[3],
				"strength": blizzard_strength, "wind": blizzard_wind_speed, "fall": blizzard_wind_speed * 0.22})
			sm.render_priority = sh[4]
			mi.material_override = sm
			world_root.add_child(mi)
	# flakes whipping past just outside each window
	var flake := StandardMaterial3D.new()
	flake.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flake.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flake.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	flake.billboard_keep_scale = true
	flake.vertex_color_use_as_albedo = true
	flake.albedo_texture = Look.puff_texture()
	flake.albedo_color = Color(0.95, 0.98, 1.0)
	flake.disable_fog = true
	flake.render_priority = -6
	for w: Dictionary in _bld.windows:
		var side: float = w.side
		var g := GPUParticles3D.new()
		g.name = "BlizzardFlakes"
		g.amount = int(260 * blizzard_strength) + 20
		g.lifetime = 1.0
		g.preprocess = 1.0
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.position = (w.pos as Vector3) + Vector3(side * 2.4, 0.0, -6.0)
		g.visibility_aabb = AABB(Vector3(-3.0, -6.0, -10.0), Vector3(6.0, 12.0, 40.0))
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(1.6, 3.0, 9.0)
		pm.direction = Vector3(0.0, -0.22, 1.0)
		pm.spread = 6.0
		pm.initial_velocity_min = blizzard_wind_speed * 0.75
		pm.initial_velocity_max = blizzard_wind_speed * 1.2
		pm.gravity = Vector3.ZERO
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 1.2
		pm.turbulence_noise_scale = 3.0
		pm.turbulence_influence_min = 0.05
		pm.turbulence_influence_max = 0.15
		pm.scale_min = 0.6
		pm.scale_max = 1.4
		var rt := GradientTexture1D.new()
		rt.gradient = Look.fade(0.9)
		pm.color_ramp = rt
		g.process_material = pm
		var fq := QuadMesh.new()
		fq.size = Vector2(0.42, 0.045)
		fq.material = flake
		g.draw_pass_1 = fq
		world_root.add_child(g)

## One reflection probe per bay so the ice, glass and wet steel pick up the lamps and the tanks.
func _build_probes() -> void:
	var zs := [Builder.Z0]
	for d: float in Builder.DIVIDERS:
		zs.append(Builder.wz(d))
	zs.append(Builder.z_exit())
	for k in zs.size() - 1:
		var p := ReflectionProbe.new()
		var z0: float = zs[k]
		var z1: float = zs[k + 1]
		p.position = Vector3(0.0, 2.6, (z0 + z1) * 0.5)
		p.size = Vector3(Builder.HW * 2.0 + 0.4, Builder.YC + 0.4, absf(z0 - z1) + 0.6)
		p.box_projection = true
		p.interior = true
		p.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		p.update_mode = ReflectionProbe.UPDATE_ONCE
		p.max_distance = 30.0
		world_root.add_child(p)

func _add_ink() -> void:
	if player == null or ink_outline_strength <= 0.0:
		return
	var cam := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if cam == null:
		return
	var q := MeshInstance3D.new()
	q.name = "InkOutline"
	var qm := QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	q.mesh = qm
	var sm := Mats.shader("ink_outline", {"strength": ink_outline_strength})
	sm.render_priority = -100
	q.material_override = sm
	q.layers = INK_LAYER
	q.extra_cull_margin = 16384.0
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position.z = -1.0
	cam.add_child(q)

# ---------------------------------------------------------------- exit bulkhead

func _build_exit() -> void:
	var z := Builder.z_exit()
	var ex := Node3D.new()
	ex.name = "ExitBulkhead"
	ex.position = Vector3(0.0, 0.0, z)
	add_child(ex)
	if door_l != null:
		door_l.position = ex.position
	if door_r != null:
		door_r.position = ex.position
	var sign_l := _add_label3d(ex, "EXIT", Vector3(0.0, Builder.DOOR_H + 1.0, 0.53), Color(2.6, 2.4, 2.3), 44, 0.0062)
	sign_l.outline_modulate = Color(0.25, 0.0, 0.0)
	sign_l.outline_size = 6
	exit_count_label = _add_label3d(ex, "", Vector3(0.0, Builder.DOOR_H + 1.55, 0.66), Color(2.2, 1.4, 0.4), 52, 0.0062)
	exit_count_label.outline_modulate = Color(0.1, 0.03, 0.0)
	exit_count_label.outline_size = 12
	exit_sub_label = _add_label3d(ex, "EXIT LOCKED", Vector3(0.0, Builder.DOOR_H + 2.05, 0.66), Color(2.4, 0.3, 0.2), 72, 0.0062)
	exit_sub_label.outline_modulate = Color(0.12, 0.0, 0.02)
	exit_sub_label.outline_size = 14
	exit_light = _add_light(ex, Vector3(0.0, 3.0, 1.8), Color(1.0, 0.2, 0.14), 1.2, 6.5)
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	exit_trigger.position = Vector3(0.0, 1.7, z - 0.9)
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(Builder.DOOR_HW * 2.0 - 0.2, 3.2, 1.4)
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = StaticBody3D.new()
	exit_blocker.name = "ExitBlocker"
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(Builder.DOOR_HW * 2.0 + 0.1, Builder.DOOR_H, 0.5)
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = Vector3(0.0, Builder.DOOR_H * 0.5, z + 0.05)
	add_child(exit_blocker)

func _unlock_exit() -> void:
	if not exit_locked:
		return
	super._unlock_exit()
	_set_prompt("THE EXIT IS OPEN")
	var cyan := Color(0.5, 2.3, 2.5)
	exit_sub_label.modulate = cyan
	exit_sub_label.outline_modulate = Color(0.0, 0.1, 0.14)
	exit_count_label.modulate = cyan
	exit_count_label.outline_modulate = Color(0.0, 0.1, 0.14)
	exit_light.light_color = Color(0.25, 0.95, 1.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(exit_light, "light_energy", 4.0, 0.5)
	tw.tween_property(exit_light, "omni_range", 11.0, 0.5)
	tw.tween_property(_mats["exit"], "albedo_color", Color(0.5, 1.9, 2.0), 0.6)
	if door_l != null:
		tw.tween_property(door_l, "position:x", -Builder.DOOR_HW - 0.05, 1.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	if door_r != null:
		tw.tween_property(door_r, "position:x", Builder.DOOR_HW + 0.05, 1.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

# ---------------------------------------------------------------- enemies

func _post_build() -> void:
	# first-use stutter: the tank rattle and shatter sounds are synthesised on first use, so build them now while the room loads
	TankScript._rattle()
	TankScript._shatter_sound()
	# Data Chips per kill (HealthHUD set its own defaults in its _ready, which ran first)
	DataChips.min_data_chips_drop = mini(cryo_chip_reward_min, cryo_chip_reward_max)
	DataChips.max_data_chips_drop = maxi(cryo_chip_reward_min, cryo_chip_reward_max)
	if health_hud != null:
		health_hud.set("min_data_chips_drop", DataChips.min_data_chips_drop)
		health_hud.set("max_data_chips_drop", DataChips.max_data_chips_drop)
	var ice := Callable(self, "is_on_ice")
	var n_tick := 0
	var n_spec := 0
	for td: Dictionary in _tanks:
		var tank: Node3D = td.node
		match String(td.content):
			"T":
				for k in cryo_ticks_per_tank:
					var e := _spawn_enemy(TickScript, {
						"hp": maxf(cryo_tick_hp, 0.5), "enemy_element": cryo_element, "move_speed": cryo_tick_speed,
						"ice_check": ice, "ice_grip": ice_friction_multiplier,
					}, tank.position, 0.0, "enemy_cryo_tick_%d" % n_tick)
					e.global_transform = tank.call("slot_transform", k)
					(td.creatures as Array).append(e)
					n_tick += 1
			"S":
				var e := _spawn_enemy(SpecimenScript, {
					"kind": SpecimenScript.Kind.RUNNER if n_spec % 3 == 2 else SpecimenScript.Kind.SHAMBLER,
					"hp": maxf(cryo_specimen_hp, 0.5), "enemy_element": cryo_element, "move_speed": cryo_specimen_speed,
				}, tank.position, 0.0, "enemy_cryo_specimen_%d" % int(tank.get("index")))
				e.global_transform = tank.call("slot_transform", 0)
				(td.creatures as Array).append(e)
				n_spec += 1
	for i in mini(cryo_drone_count, _bld.drone_docks.size()):
		var p := _bld.drone_docks[i]
		var d := _spawn_enemy(DroneScript, {
			"hp": maxf(cryo_drone_hp, 0.5), "enemy_element": cryo_element, "move_speed": cryo_drone_speed,
		}, p, PI if p.z < 0.0 else 0.0, "enemy_cryo_drone_%d" % i)
		_drones.append(d)
	if mobs_total == 0:
		_unlock_exit.call_deferred()

## True on a black-ice patch (Space Nomad and the Cryo-Ticks lose grip there).
func is_on_ice(p: Vector3) -> bool:
	var q := Vector2(p.x, p.z)
	if _perf_ice_bounds.size() != _bld.ice_polys.size(): # bounding boxes built once: most queries (player + every tick, every frame) skip the polygon test
		_perf_ice_bounds.clear()
		for poly: PackedVector2Array in _bld.ice_polys:
			var r := Rect2(poly[0], Vector2.ZERO) if poly.size() > 0 else Rect2()
			for v: Vector2 in poly:
				r = r.expand(v)
			_perf_ice_bounds.append(r.grow(0.01))
	for i in _bld.ice_polys.size():
		if _perf_ice_bounds[i].has_point(q) and Geometry2D.is_point_in_polygon(q, _bld.ice_polys[i]):
			return true
	return false

func _in_drift(p: Vector3) -> bool:
	for d: Vector3 in _bld.drift_zones:
		if Vector2(p.x - d.x, p.z - d.y).length() < d.z:
			return true
	return false

## Used by player.gd click-to-move auto-jump: true if standing at point `p` would take chill damage.
func is_damaging_at(p: Vector3) -> bool:
	return cryo_chill_damage > 0.0 and _bld != null and _in_drift(p)

## Breaks every still-sealed live tank in bay `bay` open, nearest first, and drops that bay's drones.
func _wake_bay(bay: int) -> void:
	var pp := player.global_position
	var list: Array[Dictionary] = []
	for td: Dictionary in _tanks:
		if td.bay == bay and td.content != "D" and not bool((td.node as Node3D).call("is_triggered")):
			list.append(td)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a.node as Node3D).global_position.distance_squared_to(pp) < (b.node as Node3D).global_position.distance_squared_to(pp))
	for k in list.size():
		(list[k].node as Node3D).call("breakout", k * tank_breakout_stagger_delay)
	var j := 0
	for d in _drones:
		if is_instance_valid(d) and bool(d.get("alive")) and Builder.bay_of(d.position.z) == bay:
			d.call("deploy", 0.6 + j * tank_breakout_stagger_delay * 0.7)
			j += 1

func _on_tank_broke_open(tank: Node3D) -> void:
	for td: Dictionary in _tanks:
		if td.node != tank:
			continue
		var list: Array = td.creatures
		for k in list.size():
			var e: Node3D = list[k]
			if not is_instance_valid(e) or not bool(e.get("alive")):
				continue
			if e.get_script() == SpecimenScript:
				e.call("emerge", tank.call("front_point", 0.0), 0.15, tank.global_rotation.y)
			else:
				e.call("emerge", tank.call("front_point", -0.6 + 1.2 * k), 0.1 + 0.35 * k)

func _after_player_hit(_source: Node3D) -> void:
	if enemy_chill_stacks_per_hit > 0:
		Elements.chill_player(player, enemy_chill_stacks_per_hit)

# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	_flicker()
	_gp_update_shadows(delta)
	super._process(delta)

func _flicker() -> void:
	for d in _lamps:
		var t: float = pulse_time + d.seed
		var v := 0.95 + 0.05 * sin(t * 11.0)
		if d.bad: # one tube keeps failing
			if fmod(t * 0.17, 1.0) > 0.78:
				v = 0.15 if sin(t * 41.0) + sin(t * 27.0) > 0.4 else 0.95
		elif fmod(t * 0.063, 1.0) > 0.97:
			v = 0.3 if sin(t * 53.0) > 0.0 else 1.0
		d.spot.light_energy = 6.0 * v * lamp_brightness
	for d in _warm:
		d.light.light_energy = d.e * (0.82 + 0.18 * sin(pulse_time * 2.3 + d.seed) + 0.06 * sin(pulse_time * 9.1 + d.seed * 2.0))

func _process_car(delta: float) -> void:
	_save_player()
	_banner_cd = maxf(_banner_cd - delta, 0.0)
	var pp := player.global_position
	var grounded := pp.y < 0.4
	var on_ice := grounded and is_on_ice(pp)
	var in_snow := grounded and _in_drift(pp)
	# black ice: cut grip; deep snow: slow down. Both come back as soon as Space Nomad steps off.
	var grip := clampf(ice_friction_multiplier, 0.02, 1.0) if on_ice else 1.0
	player.set("move_accel", _base_accel * grip)
	player.set("move_decel", _base_decel * grip)
	player.set("move_speed", _base_speed * (cryo_chill_speed_mult if in_snow else 1.0))
	# tank breakouts: close to a live tank, or past it
	if bool(player.get("controls_enabled")):
		for td: Dictionary in _tanks:
			if td.content == "D" or bool((td.node as Node3D).call("is_triggered")):
				continue
			var tp := (td.node as Node3D).global_position
			if Vector2(tp.x - pp.x, tp.z - pp.z).length() < tank_breakout_trigger_radius or pp.z < float(td.z) - 1.5:
				_wake_bay(td.bay)
	_chill(delta, in_snow)

func _chill(delta: float, in_snow: bool) -> void:
	if not in_snow:
		_chill_accum = 0.0
		return
	if _chill_accum <= 0.0:
		if PlayerHealth.is_roll_invulnerable():
			return # mid-roll: the chill waits and lands as soon as the roll's i-frames end
		if snow_chill_stacks_per_tick > 0:
			Elements.chill_player(player, snow_chill_stacks_per_tick)
		if cryo_chill_damage > 0.0:
			PlayerHealth._invuln_until_msec = 0
			if PlayerHealth.damage(cryo_chill_damage) and _banner_cd <= 0.0:
				_show_banner("CHILL // FROSTBITE")
				_banner_cd = 1.0
		_chill_accum = 1.0 / maxf(cryo_chill_ticks_per_second, 0.01)
	else:
		_chill_accum -= delta

func _save_player() -> void:
	if _saved or player == null:
		return
	_base_accel = float(player.get("move_accel"))
	_base_decel = float(player.get("move_decel"))
	_base_speed = float(player.get("move_speed"))
	_saved = true

func _restore_player() -> void:
	if not _saved or player == null or not is_instance_valid(player):
		return
	player.set("move_accel", _base_accel)
	player.set("move_decel", _base_decel)
	player.set("move_speed", _base_speed)

# ---------------------------------------------------------------- hidden chest

func _hidden_chest_pos() -> Vector3:
	var q: Array = CHEST_SPOTS[randi() % CHEST_SPOTS.size()]
	var p := Builder.keep_out(Vector3(q[0], 0.0, q[1]), 0.8)
	return Vector3(p.x, -HiddenChest.SINK, p.z)

func _spawn_hidden_chest() -> void:
	HiddenChest.spawn(self, _hidden_chest_pos(), randf() * TAU)

func _hidden_chest_material() -> Material:
	return _mats.get("prop", null)

# ---------------------------------------------------------------- graphics pass (visual only)

var _gp_cfg: Dictionary = {}
var _perf_ice_bounds: Array[Rect2] = []
var _gp_shadow_t: float = 0.0

## Cold cryo-bay look: teal-steel grade with warm heater highlights, ACES + soft SSAO, diamond dust and frost glints around Space
## Nomad, frost-crust mounds (noise displaced), ice-crystal clusters and frozen scrap on the real deck, and PBR / rim / steam accents
## on every Cryo-Tick, Cryo-Drone and specimen. Only the four lamps nearest to the player keep their shadow maps.
func _graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c) or not is_inside_tree():
		return
	_gp_cfg = c
	var we: WorldEnvironment = null
	for ch in get_children():
		if ch is WorldEnvironment:
			we = ch
	GKit.apply_world(self, c, we.environment if we != null else null, null, {
		"brightness": 1.02, "contrast": 1.06, "saturation": 0.97, "shadow": Color(0.82, 0.94, 1.1), "high": Color(1.05, 1.0, 0.93),
		"glow_cap": 8.0, "fog_mul": 1.0})
	GKit.dress_meshes(self, c, world_root, PackedStringArray(["Player"]))
	_gp_update_shadows(10.0)
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPDiamondDust", "amount": 170, "extents": Vector3(9, 3.0, 9), "size": 0.05, "lifetime": 9.0,
			"color": Color(0.8, 0.95, 1.0, 0.5), "velocity": Vector3(0.02, -0.025, 0.03), "turbulence": 0.35, "range": 40.0})
		GKit.ambient_particles(player, c, {"name": "GPFrostGlint", "amount": 30, "extents": Vector3(8, 2.5, 8), "size": 0.1, "lifetime": 3.5,
			"color": Color(0.6, 1.0, 1.0, 0.9), "velocity": Vector3.ZERO, "turbulence": 0.1, "range": 30.0})
	for e in enemies:
		if not is_instance_valid(e):
			continue
		var sc: Script = e.get_script()
		if sc == TickScript:
			GKit.apply_enemy_look(e, c, "enemy_armor", Color(0.45, 0.95, 1.0), {"kind": "steam", "color": Color(0.8, 0.95, 1.0, 0.5), "height": 0.5})
		elif sc == DroneScript:
			GKit.apply_enemy_look(e, c, "enemy_cyber", Color(0.5, 0.95, 1.0), {"kind": "sparks", "color": Color(0.5, 0.95, 1.0, 0.8), "height": 0.3})
		else:
			GKit.apply_enemy_look(e, c, "enemy_flesh", Color(0.6, 0.9, 1.0), {"kind": "steam", "color": Color(0.85, 0.95, 1.0, 0.45), "height": 1.0})
	# ground detail needs the deck collision to exist in the physics space
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree() or world_root == null:
		return
	_gp_scatter(c)

func _gp_scatter(c: Dictionary) -> void:
	var ze := Builder.z_exit()
	var area := Rect2(-Builder.HW + 0.3, ze + 1.0, Builder.HW * 2.0 - 0.6, Builder.Z0 - ze - 2.0)
	var seed_ := int(c["procedural_seed"])
	var sdk := GKit.make_sdk(self, c)
	var tank_xz: Array[Vector2] = []
	for td: Dictionary in _tanks:
		var tp := (td.node as Node3D).global_position
		tank_xz.append(Vector2(tp.x, tp.z))
	var near_wall := func(lp: Vector3) -> bool:
		var gp := world_root.to_global(lp)
		if absf(lp.x) < Builder.HW - 1.7 or lp.z > Builder.Z0 - 4.0 or lp.z < ze + 3.0 or is_on_ice(gp):
			return false
		for t: Vector2 in tank_xz:
			if t.distance_to(Vector2(gp.x, gp.z)) < 1.9:
				return false
		return true
	var crust_ok := func(lp: Vector3) -> bool:
		var gp := world_root.to_global(lp)
		return absf(lp.x) > Builder.HW - 2.4 and not is_on_ice(gp) and not _in_drift(gp) and lp.z < Builder.Z0 - 3.0
	var chips_ok := func(lp: Vector3) -> bool:
		return not is_on_ice(world_root.to_global(lp))
	# translucent-looking ice: glossy, faintly emissive, rimmed
	var ice := StandardMaterial3D.new()
	ice.albedo_color = Color(0.66, 0.88, 1.0)
	ice.roughness = 0.14
	ice.emission_enabled = true
	ice.emission = Color(0.25, 0.65, 0.95)
	ice.emission_energy_multiplier = 0.5
	ice.cull_mode = BaseMaterial3D.CULL_DISABLED
	sdk.apply_pbr_detail(ice, "grandstand_concrete", {"rough": 0.14, "rvar": 0.5, "bump": 1.0, "alb": 0.4, "rim": 1.0, "rim_tint": 0.5})
	var crust := StandardMaterial3D.new()
	crust.albedo_color = Color(0.86, 0.93, 1.0)
	crust.cull_mode = BaseMaterial3D.CULL_DISABLED
	sdk.apply_pbr_detail(crust, "grass_infield", {"freq": 0.05, "type": "perlin", "rough": 0.8, "bump": 1.4, "sss": 0.8, "rim": 0.4, "alb": 0.25})
	var shard := StandardMaterial3D.new()
	shard.albedo_color = Color(0.78, 0.9, 1.0)
	shard.cull_mode = BaseMaterial3D.CULL_DISABLED
	sdk.apply_pbr_detail(shard, "rail_painted_metal", {"rough": 0.4, "bump": 0.8, "chip": 0.3})
	var strips: Array[Rect2] = [Rect2(-Builder.HW + 0.3, ze + 1.0, 1.8, Builder.Z0 - ze - 2.0), Rect2(Builder.HW - 2.1, ze + 1.0, 1.8, Builder.Z0 - ze - 2.0)]
	var per := maxi(ice_crystal_count / 6, 1)
	for v in 3:
		var crystal := P7.crystal_cluster(seed_ + 21 + v, 5, 0.34 + 0.06 * v, 0.12)
		var mound := P7.noise_mound(seed_ + 41 + v, Vector2(1.7, 1.0), displace_strength, 16, 4, 1.0)
		for si in 2:
			GKit.scatter(world_root, c, crystal, ice, strips[si], per, seed_ + 31 + v * 2 + si, 0.6, 1.2, Vector2(0.6, 1.3), near_wall, true, 0.05)
			GKit.scatter(world_root, c, mound, crust, strips[si], 5, seed_ + 51 + v * 2 + si, 0.6, 1.2, Vector2(0.8, 1.6), crust_ok, false, 0.0)
		GKit.scatter(world_root, c, P7.scrap_plate(seed_ + 61 + v, 0.14, 0.012, 6), shard, area, 150, seed_ + 71 + v, 0.6, 1.2,
			Vector2(0.5, 1.4), chips_ok, false, 0.0)

## Only the lamps nearest to the player keep their shadow maps (max_shadowed_local_lights).
func _gp_update_shadows(delta: float) -> void:
	if _gp_cfg.is_empty() or player == null:
		return
	_gp_shadow_t += delta
	if _gp_shadow_t < 0.4:
		return
	_gp_shadow_t = 0.0
	var pp := player.global_position
	var order: Array = _lamps.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a.spot as Node3D).global_position.distance_squared_to(pp) < (b.spot as Node3D).global_position.distance_squared_to(pp))
	for i in order.size():
		(order[i].spot as SpotLight3D).shadow_enabled = i < int(_gp_cfg["max_shadowed_local_lights"])
