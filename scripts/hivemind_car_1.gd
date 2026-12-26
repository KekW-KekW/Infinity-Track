extends "res://scripts/car_base.gd"
## Hivemind Car (hivemind_car_1): a long, compartmentalised train car swallowed by a bio-mechanical hive, laid out after the owner's
## top-down picture and drawn after the street-level one.
##   hivemind_builder.gd    steel: walkway, side bays, alcoves, bulkheads, service channels, doors (positions read off the picture)
##   hivemind_materials.gd  steel and flesh materials; assets/hivemind/*.glb = sculpted webbing, brood clusters, creatures, barrel
##   hivemind_enemy.gd      Hivemind Host (middle platform), Tech-Ticks, Bio-Wasps;  hivemind_nav.gd  the map the ticks walk by
##   hivemind_barrel.gd     explodable yellow light barrels
## EXIT stays locked until the Host is dead and `required_clears_to_unlock` ticks / wasps have fallen. Everything worth tuning is below.

const HivemindScript := preload("res://scripts/hivemind_enemy.gd")
const BarrelScript := preload("res://scripts/hivemind_barrel.gd")
const Builder := preload("res://scripts/hivemind_builder.gd")
const Mats := preload("res://scripts/hivemind_materials.gd")
const Nav := preload("res://scripts/hivemind_nav.gd")
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const INK_LAYER := 1 << 19

## Barrels: picture y, picture x, deck height.
const BARRELS := [[800.0, 730.0], [785.0, 945.0], [785.0, 1372.0], [1145.0, 405.0], [1135.0, 622.0], [1145.0, 1372.0], [1085.0, 1600.0]]
## Tech-Ticks: wall side (0 = floor), picture y, picture x, height on the wall. The floor ones are where the picture shows them.
const TICK_SPOTS := [[0.0, 870.0, 845.0, 0.0], [-1.0, 0.0, 735.0, 1.3], [0.0, 1065.0, 530.0, 0.0], [0.0, 955.0, 1480.0, 0.0], [1.0, 0.0, 1120.0, 1.5], [0.0, 1080.0, 1470.0, 0.0], [1.0, 0.0, 330.0, 1.4], [-1.0, 0.0, 1480.0, 1.3], [0.0, 760.0, 490.0, 0.0], [0.0, 1170.0, 870.0, 0.0], [0.0, 770.0, 1120.0, 0.0], [-1.0, 0.0, 1640.0, 1.2]]
## Bio-Wasps: picture y, picture x, height.
const WASP_SPOTS := [[940.0, 530.0, 2.6], [1060.0, 760.0, 3.0], [850.0, 1000.0, 3.2], [1070.0, 1320.0, 2.9], [880.0, 1560.0, 3.1], [790.0, 610.0, 2.8], [1010.0, 1660.0, 3.0], [1120.0, 960.0, 3.2]]
## Hidden chest: out-of-the-way corners of the side bays (picture y, picture x).
const CHEST_SPOTS := [[668.0, 415.0], [1262.0, 940.0], [770.0, 700.0], [1170.0, 345.0], [1168.0, 1030.0], [765.0, 1650.0]]

@export_group("Hivemind")
## Element of the whole hivemind and of the room-entry banner (Fire blade vs Earth = 1.5x).
@export_enum("Fire", "Water", "Earth") var hivemind_element: String = "Earth"
## Hit points of the Hivemind Host (blade_damage 1.0 per slash).
@export var hive_host_max_hp: float = 14.0
## Hit points of a Tech-Tick.
@export var creature_hp: float = 3.0
## Hit points of a Bio-Wasp.
@export var moth_hp: float = 2.0
## Tech-Tick rush speed (m/s). It crawls at 40% of this until provoked.
@export_range(0.5, 12.0, 0.1) var tick_speed: float = 3.6
## Bio-Wasp speed (m/s); its dive is 3.2x this.
@export_range(0.5, 12.0, 0.1) var wasp_speed: float = 4.2
## A Tech-Tick notices Space Nomad from this far (metres).
@export_range(2.0, 30.0, 0.5) var tick_aggro_range: float = 9.5
## Ticks / wasps that must fall, besides the Host, before EXIT opens (summoned wasps count). 0 = only the Host.
@export_range(0, 60) var required_clears_to_unlock: int = 10
## Seconds between Bio-Wasp reinforcements. The Host keeps summoning a new one this often until it is killed.
@export_range(0.5, 60.0, 0.5) var hivemind_spawn_interval: float = 5.0
## Cap on reinforcement wasps alive at once (a new one spawns as soon as a slot frees up while the Host lives).
@export_range(0, 30) var max_reinforcements: int = 8
@export_range(0, 1) var hivemind_host_count: int = 1
## Tech-Ticks placed in the car.
@export_range(0, 12) var hivemind_creature_count: int = 8
## Bio-Wasps placed in the car.
@export_range(0, 8) var hivemind_moth_count: int = 5
## Seconds between Host pulses (telegraphed ring that hurts, speeds up and wakes the hive).
@export var host_pulse_interval: float = 6.5
## Radius of that pulse (metres).
@export_range(1.0, 15.0, 0.1) var host_pulse_radius: float = 6.5
## Seconds every remaining Tech-Tick and Bio-Wasp is stunned (yellow stars) when the Host is defeated. 0 = no stun.
@export_range(0.0, 30.0, 0.5) var host_defeat_stun_seconds: float = 5.0
@export_group("Hivemind Barrels")
## Blast radius (metres) of a yellow light barrel, for both Space Nomad and the Hive.
@export_range(1.0, 12.0, 0.1) var barrel_explosion_radius: float = 4.5
## Damage to Space Nomad when caught in the blast (boss-run scaling and armor apply, like any enemy hit).
@export_range(0.0, 100.0, 1.0) var barrel_player_damage: float = 15.0
## Fraction of each Hive monster's MAX HP that a blast takes (0.5 = half).
@export_range(0.0, 1.0, 0.05) var barrel_hive_hp_ratio: float = 0.5
## Seconds between the slash and the blast, so you can get clear (0 = instant).
@export_range(0.0, 3.0, 0.05) var barrel_fuse_time: float = 0.6
## How hard a blast shakes the camera (0 = not at all).
@export_range(0.0, 1.0, 0.01) var barrel_shake: float = 0.22
@export_group("Hivemind Chips")
## Data Chips dropped by a slow kill.
@export_range(0, 12) var hive_chip_reward_min: int = 1
## Data Chips dropped by a fast kill.
@export_range(0, 12) var hive_chip_reward_max: int = 3
## Extra Data Chips thrown out when the Host falls.
@export_range(0, 12) var host_bonus_chips: int = 5
## Extra Data Chips when EXIT unlocks.
@export_range(0, 12) var cluster_bonus_chips: int = 3
@export_group("Hivemind Units")
## Global size multiplier for the Host / Tech-Tick / Bio-Wasp bodies (1.0 = as in the pictures: 4.9 m, 2.4 m, 1.6 m).
@export_range(0.25, 3.0, 0.05) var enemy_3d_match_scale: float = 1.0
@export var host_scale: float = 1.0
@export var creature_scale: float = 1.0
@export var moth_scale: float = 1.0
## Tick to turn a unit's 3D model 180 degrees if it faces away from Space Nomad.
@export var host_flip: bool = false
@export var creature_flip: bool = false
@export var moth_flip: bool = false
@export_group("Hivemind Atmosphere")
## Thickness of the fog that hangs in the car (0 = none).
@export_range(0.0, 0.1, 0.001) var hive_fog_density: float = 0.018
## Brightness of the caged roof lamps.
@export_range(0.0, 4.0, 0.05) var lamp_brightness: float = 1.0
## Strength of the drawn ink outlines (0 = off).
@export_range(0.0, 1.0, 0.05) var ink_outline_strength: float = 0.85

@export_group("Graphics Pass")
## Master switch of the graphics pass (grade, shadows budget, particles, debris, enemy accents). Visual only.
@export var graphics_pass_enabled: bool = true
## 0 off, 1 low, 2 medium, 3 high.
@export_range(0, 3) var graphics_quality_tier: int = 2
@export_range(0.0, 1.0, 0.05) var color_grade_strength: float = 0.7
@export_range(0.0, 1.5, 0.05) var god_ray_strength: float = 0.6
@export_range(0.0, 3.0, 0.05) var ambient_particle_amount: float = 1.0
## Density of the instanced floor debris (brood pebbles and glowing filaments).
@export_range(0.0, 3.0, 0.05) var foliage_density: float = 1.0
@export_range(0.0, 2.0, 0.05) var foliage_wind_strength: float = 0.5
@export_range(0.0, 1.0, 0.05) var enemy_particle_amount: float = 0.5
@export_range(0, 4) var max_shadowed_local_lights: int = 4
@export_range(0.0, 1.0, 0.05) var emissive_fake_light_strength: float = 0.5

var host_ref: Node3D = null
var host_down: bool = true
var nav: Nav
var door_l: MeshInstance3D
var door_r: MeshInstance3D
var exit_light: OmniLight3D
var exit_count_label: Label3D
var _reinf_alive: int = 0
var _reinf_timer: float = 0.0
var _cluster_bonus_given: bool = false
var _mats: Dictionary = {}
var _bld: Builder
var _lamps: Array[Dictionary] = []
var _soft: Array[Dictionary] = []
var _shake_tween: Tween

func _init() -> void:
	car_element = "Earth"
	car_display_name = "ENTERING: HIVEMIND CAR"
	player_start = Vector3(0.0, 0.05, 14.0)

func _init_theme() -> void:
	car_element = hivemind_element
	car_title = "HIVEMIND"
	accent = Color(1.9, 0.75, 1.6)
	hit_text_color = Color(1.0, 0.75, 0.2)

func _ready() -> void:
	super._ready()
	_entry_banner()

## The room-entry banner in one line, as the owner worded it. The Elements autoload shows its own two-line banner two frames after a car
## loads, so this one takes its place right after that (before it has faded in).
func _entry_banner() -> void:
	for k in 4:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	var el := get_node_or_null("/root/Elements")
	if el != null and el.get("show_room_banner"):
		el.call("show_banner", "%s — ELEMENT: %s" % [car_display_name, hivemind_element.to_upper()], "")

func _start_prompt() -> String:
	return "DESTROY THE HIVEMIND HOST"

func _threats_left() -> int:
	return (0 if host_down else 1) + maxi(required_clears_to_unlock - _clears(), 0)

## Fallen ticks and wasps.
func _clears() -> int:
	return mobs_defeated - (1 if host_down and host_ref != null else 0)

func _counter_text() -> String:
	return "EXIT LOCKED // THREATS REMAINING %d // HOST %s" % [_threats_left(), "DOWN" if host_down else "ALIVE"]

func _update_counter() -> void:
	super._update_counter()
	if exit_count_label != null:
		exit_count_label.text = "UNLOCKED" if not exit_locked else "THREATS REMAINING: %d" % _threats_left()
	if exit_sub_label != null:
		exit_sub_label.text = "EXIT" if not exit_locked else "EXIT LOCKED"

# ---------------------------------------------------------------- world

func _build_environment() -> void:
	var sky_mat := Mats.shader("space", {"noise": Mats.tex("ink")})
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.52, 0.53, 0.58)
	env.ambient_light_energy = 0.72
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.25
	env.tonemap_white = 3.0
	env.ssao_enabled = true
	env.ssao_radius = 1.0
	env.ssao_intensity = 2.4
	env.ssao_light_affect = 0.2
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.0
	env.volumetric_fog_enabled = hive_fog_density > 0.0
	env.volumetric_fog_density = hive_fog_density
	env.volumetric_fog_albedo = Color(0.8, 0.68, 0.78)
	env.volumetric_fog_emission = Color(0.035, 0.016, 0.032)
	env.volumetric_fog_emission_energy = 0.5
	env.volumetric_fog_length = 56.0
	env.volumetric_fog_anisotropy = 0.35
	env.volumetric_fog_ambient_inject = 0.2
	env.volumetric_fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

func _build_world() -> void:
	_bld = Builder.new()
	_bld.build()
	_mats = Mats.steel()
	for a: String in _bld.m.areas:
		if a in ["main", "lamp"]:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Steel_" + a
		mi.mesh = _bld.m.commit(a, _mats)
		if a in ["walls", "roof", "alcoves", "ends"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world_root.add_child(mi)
		if a == "door_l":
			door_l = mi
		elif a == "door_r":
			door_r = mi
	_add_organics()
	_build_collision()
	_build_lights()
	_build_fog()
	_build_spores()
	for q: Array in BARRELS:
		_build_barrel(_floor_at(q[0], q[1]))
	_add_ink()

## World position on the floor or deck under a spot of the picture.
func _floor_at(py: float, px: float) -> Vector3:
	var p := Vector3(Builder.wx(py), 0.0, Builder.wz(px))
	p.y = Builder.FLOOR
	for d in _bld.decks:
		if Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), d):
			p.y = 0.0
	return p

func _add_organics() -> void:
	var skins := Mats.organic()
	for file: String in ["hive_webs", "hive_broods"]:
		var parts := Mats.parts(file)
		for n: String in parts:
			var kind := n.get_slice("_", n.get_slice_count("_") - 1)
			var mi := MeshInstance3D.new()
			mi.name = n
			mi.mesh = parts[n]
			mi.material_override = skins.get(kind, skins["resin"])
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if file == "hive_broods" and kind == "resin" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			world_root.add_child(mi)

func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	var rails := StaticBody3D.new()
	rails.name = "Handrails"
	for set_: Array in [[body, _bld.solids], [rails, _bld.rails]]:
		for d: Dictionary in set_[1]:
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = d.size
			cs.shape = sh
			cs.transform = d.xf
			set_[0].add_child(cs)
	for h in _bld.hulls:
		var cs := CollisionShape3D.new()
		var sh := ConvexPolygonShape3D.new()
		sh.points = h
		cs.shape = sh
		body.add_child(cs)
	for q: Array in Builder.LUMPS:
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = q[2]
		sh.height = q[3] + 1.0
		cs.shape = sh
		cs.position = Vector3(Builder.wx(q[0]), Builder.FLOOR + (q[3] - 1.0) * 0.5, Builder.wz(q[1]))
		body.add_child(cs)
	world_root.add_child(body)
	world_root.add_child(rails)
	var arm := player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D if player != null else null
	if arm != null: # the camera looks over the handrails instead of jumping in front of them
		arm.add_excluded_object(rails.get_rid())

func _build_lights() -> void:
	var lamp := _bld.m.commit("lamp", _mats)
	for k in _bld.lamps.size():
		var p := _bld.lamps[k]
		var mi := MeshInstance3D.new()
		mi.mesh = lamp
		mi.position = p
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world_root.add_child(mi)
		var s := SpotLight3D.new()
		s.position = p + Vector3(0.0, -0.75, 0.0)
		s.rotation.x = -PI * 0.5
		s.light_color = Color(1.0, 0.88, 0.68)
		s.spot_range = 10.0
		s.spot_angle = 68.0
		s.spot_angle_attenuation = 0.6
		s.spot_attenuation = 0.8
		s.shadow_enabled = true
		s.shadow_bias = 0.05
		s.light_volumetric_fog_energy = 1.6
		world_root.add_child(s)
		var o := _add_light(world_root, p + Vector3(0.0, -0.5, 0.0), Color(1.0, 0.86, 0.66), 1.0, 9.5)
		o.light_volumetric_fog_energy = 0.5
		_lamps.append({"mesh": mi, "spot": s, "omni": o, "seed": k * 7.31, "bad": k in [1, 4, 6]})
	# cyan and pink light from the brood clusters and the strips under the walkway
	var broods := [[722.0, 518.0, 0], [1208.0, 837.0, 1], [792.0, 1531.0, 0], [783.0, 325.0, 1], [690.0, 618.0, 1], [1168.0, 1072.0, 0], [1152.0, 1590.0, 1], [1084.0, 318.0, 0]]
	for q: Array in broods:
		var side := signf(Builder.wx(q[0]))
		var cyan: bool = q[2] == 0
		var l := _add_light(world_root, Vector3(Builder.wx(q[0]) - side * 1.7, 0.9, Builder.wz(q[1])), Color(0.5, 0.9, 1.0) if cyan else Color(1.0, 0.5, 0.82), 1.1, 6.0)
		_soft.append({"light": l, "e": 1.1, "seed": q[1]})
	for k in _bld.strips.size():
		if k % 2 == 0:
			var l := _add_light(world_root, _bld.strips[k] + Vector3(signf(_bld.strips[k].x) * 0.5, -0.35, 0.0), Color(1.0, 0.25, 0.75), 1.0, 3.0)
			_soft.append({"light": l, "e": 1.0, "seed": float(k)})
	for a: Array in Builder.ALCOVES: # nebula light falling in through the bay windows
		var s := SpotLight3D.new()
		s.position = Vector3(a[0] * 15.5, 4.2, Builder.wz((a[6] + a[7]) * 0.5))
		s.basis = Basis.looking_at(Vector3(-a[0], -0.55, 0.0))
		s.light_color = Color(0.72, 0.4, 1.0)
		s.light_energy = 3.5
		s.spot_range = 13.0
		s.spot_angle = 40.0
		s.light_volumetric_fog_energy = 4.0
		world_root.add_child(s)

func _build_fog() -> void:
	if hive_fog_density <= 0.0:
		return
	var za := Builder.wz(Builder.END_A)
	var zb := Builder.wz(Builder.END_B)
	for side: float in [-1.0, 1.0]: # the channels breathe purple
		var v := FogVolume.new()
		v.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
		v.size = Vector3(2.4, 1.7, za - zb)
		v.position = Vector3(side * 3.0, -1.2, (za + zb) * 0.5)
		var fm := FogMaterial.new()
		fm.density = 0.3
		fm.albedo = Color(0.75, 0.35, 0.8)
		fm.emission = Color(0.07, 0.02, 0.06)
		fm.edge_fade = 0.5
		fm.height_falloff = 0.6
		v.material = fm
		world_root.add_child(v)

## Glowing spores drifting through the whole car.
func _build_spores() -> void:
	var za := Builder.wz(Builder.END_A)
	var zb := Builder.wz(Builder.END_B)
	for k in 2:
		var g := GPUParticles3D.new()
		g.name = "Spores%d" % k
		g.amount = 260
		g.lifetime = 11.0
		g.preprocess = 11.0
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.position = Vector3(0.0, 1.9, (za + zb) * 0.5)
		g.visibility_aabb = AABB(Vector3(-14.0, -4.0, (zb - za) * 0.5 - 2.0), Vector3(28.0, 9.0, za - zb + 4.0))
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(9.5, 2.4, (za - zb) * 0.5)
		pm.direction = Vector3(0.1, 1.0, 0.2)
		pm.spread = 60.0
		pm.initial_velocity_min = 0.03
		pm.initial_velocity_max = 0.18
		pm.gravity = Vector3(0.0, 0.008, 0.02)
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 0.35
		pm.turbulence_noise_scale = 4.0
		pm.turbulence_influence_min = 0.03
		pm.turbulence_influence_max = 0.09
		pm.scale_min = 0.35
		pm.scale_max = 1.0
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.5, 0.8, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
		var rt := GradientTexture1D.new()
		rt.gradient = ramp
		pm.color_ramp = rt
		g.process_material = pm
		var dot := GradientTexture2D.new()
		dot.fill = GradientTexture2D.FILL_RADIAL
		dot.fill_from = Vector2(0.5, 0.5)
		dot.fill_to = Vector2(0.5, 0.0)
		var dg := Gradient.new()
		dg.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
		dg.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
		dot.gradient = dg
		dot.width = 32
		dot.height = 32
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.vertex_color_use_as_albedo = true
		mat.albedo_texture = dot
		mat.albedo_color = Color(0.4, 1.4, 1.5) if k == 0 else Color(1.7, 0.7, 1.4)
		var q := QuadMesh.new()
		q.size = Vector2(0.06, 0.06)
		q.material = mat
		g.draw_pass_1 = q
		world_root.add_child(g)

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
	var z := Builder.wz(Builder.END_B)
	var ex := Node3D.new()
	ex.name = "ExitBulkhead"
	ex.position = Vector3(0.0, 0.0, z)
	add_child(ex)
	door_l.position = ex.position
	door_r.position = ex.position
	exit_sub_label = _add_label3d(ex, "EXIT LOCKED", Vector3(0.0, 5.42, 0.75), Color(2.4, 0.3, 0.2), 96, 0.0062)
	exit_sub_label.outline_modulate = Color(0.12, 0.0, 0.02)
	exit_sub_label.outline_size = 14
	exit_count_label = _add_label3d(ex, "", Vector3(0.0, 4.9, 0.75), Color(2.2, 1.4, 0.4), 64, 0.0062)
	exit_count_label.outline_modulate = Color(0.1, 0.03, 0.0)
	exit_count_label.outline_size = 12
	exit_light = _add_light(ex, Vector3(0.0, 3.4, 2.4), Color(1.0, 0.2, 0.14), 0.9, 6.0)
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	exit_trigger.position = Vector3(0.0, 1.9, z + 0.75)
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(3.3, 3.8, 1.1)
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = StaticBody3D.new()
	exit_blocker.name = "ExitBlocker"
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(4.6, 4.2, 0.9)
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = Vector3(0.0, 2.1, z + 0.35)
	add_child(exit_blocker)

func _try_unlock() -> void:
	if not exit_locked or not host_down:
		return
	var left := 0
	for e in enemies:
		if is_instance_valid(e) and bool(e.get("alive")):
			left += 1
	if _threats_left() <= 0 or left == 0:
		_unlock_exit()

func _unlock_exit() -> void:
	if not exit_locked:
		return
	super._unlock_exit()
	_set_prompt("THE EXIT IS OPEN")
	var cyan := Color(0.25, 0.95, 1.0)
	exit_sub_label.modulate = Color(0.5, 2.3, 2.5)
	exit_sub_label.outline_modulate = Color(0.0, 0.1, 0.14)
	exit_count_label.modulate = Color(0.5, 2.3, 2.5)
	exit_count_label.outline_modulate = Color(0.0, 0.1, 0.14)
	exit_light.light_color = cyan
	(_mats["doorlight"] as StandardMaterial3D).albedo_color = cyan * 2.6
	var glow: StandardMaterial3D = _mats["doorglow"]
	var tw := create_tween().set_parallel(true)
	tw.tween_property(exit_light, "light_energy", 4.5, 0.5)
	tw.tween_property(exit_light, "omni_range", 12.0, 0.5)
	tw.tween_property(glow, "albedo_color", Color(0.7, 2.6, 2.9), 0.6)
	tw.tween_property(door_l, "position:x", -1.62, 1.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(door_r, "position:x", 1.62, 1.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

# ---------------------------------------------------------------- explodable yellow light barrels

func _build_barrel(pos: Vector3) -> void:
	var b := BarrelScript.new()
	b.explosion_radius = barrel_explosion_radius
	b.fuse_time = barrel_fuse_time
	b.contact_damage = barrel_player_damage
	b.position = pos
	# the light window looks towards the walkway
	b.facing = (PI * 0.5 if pos.x < 0.0 else -PI * 0.5) - BarrelScript.LIGHT_ANGLE + 0.5
	world_root.add_child(b)
	b.exploded.connect(_on_barrel_exploded)

func _on_barrel_exploded(barrel: Node3D) -> void:
	var c := barrel.global_position
	if nav != null:
		nav.open_up(c, BarrelScript.RADIUS + 0.4)
	if player != null and barrel_shake > 0.0:
		var near := clampf(1.0 - c.distance_to(player.global_position) / (barrel_explosion_radius * 4.0), 0.0, 1.0)
		_shake(barrel_shake * near, 0.6)
	var hit_any := false
	for n in get_tree().get_nodes_in_group("hivemind_unit"):
		var e := n as Node3D
		if e == null or not bool(e.get("alive")) or not _in_blast(c, e.global_position):
			continue
		e.call("take_hit", float(e.get("max_hp")) * barrel_hive_hp_ratio)
		hit_any = true
	if hit_any:
		BladeSfx.play_hit_marker(self)
		if hit_tween != null and hit_tween.is_valid():
			hit_tween.kill()
		hit_label.modulate.a = 1.0
		hit_tween = create_tween()
		hit_tween.tween_property(hit_label, "modulate:a", 0.0, 0.3).set_delay(0.1)
		_update_counter()
	if player != null and _in_blast(c, player.global_position):
		_on_enemy_hit_player(barrel) # shared hurt path: damage, banner, knockback
	for o in get_tree().get_nodes_in_group("hivemind_barrel"):
		if o != barrel and _in_blast(c, (o as Node3D).global_position):
			o.call("ignite", 0.15) # chain reaction

func _in_blast(center: Vector3, p: Vector3) -> bool:
	return Vector2(p.x - center.x, p.z - center.z).length() <= barrel_explosion_radius

## Shakes only the camera's lens offset, so it adds to the train wobble instead of fighting it.
func _shake(strength: float, seconds: float) -> void:
	var cam := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D if player != null else null
	if cam == null or strength <= 0.0:
		return
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	_shake_tween = create_tween()
	_shake_tween.tween_method(func(left: float) -> void:
		var t := Time.get_ticks_msec() * 0.001
		cam.h_offset = sin(t * 61.0) * strength * left * left
		cam.v_offset = sin(t * 47.0 + 1.3) * strength * left * left, 1.0, 0.0, seconds)

# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	_flicker()
	super._process(delta)

func _flicker() -> void:
	for d in _lamps:
		var t: float = pulse_time + d.seed
		var v := 0.94 + 0.06 * sin(t * 13.0)
		if d.bad: # dying tubes: short stutters, then steady for a while
			var phase := fmod(t * 0.19, 1.0)
			if phase > 0.72:
				v = 0.12 if sin(t * 37.0) + sin(t * 23.0) > 0.35 else 0.95
		elif fmod(t * 0.071, 1.0) > 0.965:
			v = 0.25 if sin(t * 51.0) > 0.0 else 1.0
		v *= lamp_brightness
		d.spot.light_energy = 7.5 * v
		d.omni.light_energy = 2.6 * v
		d.mesh.set_instance_shader_parameter(&"level", v)
	for d in _soft:
		d.light.light_energy = d.e * (0.8 + 0.25 * sin(pulse_time * 1.7 + d.seed))

func _process_car(delta: float) -> void:
	_reinf_timer += delta
	if not host_down and _reinf_timer >= hivemind_spawn_interval:
		# Only restart the timer on a real spawn, so a freed slot is refilled right away while the Host lives.
		if _spawn_reinforcement():
			_reinf_timer = 0.0

# ---------------------------------------------------------------- enemies

func _enemy_bounds() -> Rect2:
	var z0 := Builder.wz(Builder.END_B) + 2.0
	var z1 := Builder.wz(Builder.END_A) - 2.0
	return Rect2(-12.6, z0, 25.2, z1 - z0)

func _unit_props(k: int) -> Dictionary:
	var props := {
		"kind": k,
		"enemy_element": hivemind_element,
		"bounds": _enemy_bounds(),
		"nav": nav,
		"pulse_interval": host_pulse_interval,
		"pulse_radius": host_pulse_radius,
		"aggro_range": tick_aggro_range,
		"chip_min": hive_chip_reward_min,
		"chip_max": hive_chip_reward_max,
		"enemy_3d_match_scale": enemy_3d_match_scale,
	}
	match k:
		HivemindScript.Kind.HOST:
			props["hp"] = maxf(hive_host_max_hp, 1.0)
			props["unit_scale"] = host_scale
			props["unit_flip"] = host_flip
		HivemindScript.Kind.MOTH:
			props["hp"] = maxf(moth_hp, 1.0)
			props["move_speed"] = wasp_speed
			props["unit_scale"] = moth_scale
			props["unit_flip"] = moth_flip
		_:
			props["hp"] = maxf(creature_hp, 1.0)
			props["move_speed"] = tick_speed
			props["unit_scale"] = creature_scale
			props["unit_flip"] = creature_flip
	return props

func _post_build() -> void:
	_graphics_pass()
	if player != null: # click-to-move must not auto-swing at a barrel you are just walking past
		var skip: PackedStringArray = player.get("auto_attack_ignore_scripts")
		skip.append("hivemind_barrel.gd")
		player.set("auto_attack_ignore_scripts", skip)
	_build_nav()
	if hivemind_host_count > 0:
		host_ref = _spawn_enemy(HivemindScript, _unit_props(HivemindScript.Kind.HOST), Vector3(0.0, 0.0, Builder.wz(Builder.PLAT.x)), 0.0, "enemy_hivemind_host")
		var trunk := StaticBody3D.new()
		trunk.name = "HostTrunk"
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 1.85 * host_scale * enemy_3d_match_scale
		sh.height = 4.0
		cs.shape = sh
		trunk.add_child(cs)
		var hs := CollisionShape3D.new() # the head, above Space Nomad: keeps the camera out of it
		var hc := CylinderShape3D.new()
		hc.radius = 2.5 * host_scale * enemy_3d_match_scale
		hc.height = 3.4
		hs.shape = hc
		hs.position.y = 2.0
		trunk.add_child(hs)
		trunk.position = host_ref.position + Vector3(0.0, 2.0, 0.0)
		world_root.add_child(trunk)
	host_down = hivemind_host_count == 0
	for i in mini(hivemind_creature_count, TICK_SPOTS.size()):
		var q: Array = TICK_SPOTS[i]
		var props := _unit_props(HivemindScript.Kind.CREATURE)
		var p: Vector3
		if q[0] == 0.0:
			p = nav.nearest_free(_floor_at(q[1], q[2]))
			p.y = nav.height(p)
		else:
			p = Vector3(q[0] * (Builder.HW - 0.12), q[3], Builder.wz(q[2]))
			props["wall_side"] = q[0]
		_spawn_enemy(HivemindScript, props, p, PI * 0.3 * i, "enemy_tech_tick_%d" % i)
	for i in mini(hivemind_moth_count, WASP_SPOTS.size()):
		var q: Array = WASP_SPOTS[i]
		_spawn_enemy(HivemindScript, _unit_props(HivemindScript.Kind.MOTH), Vector3(Builder.wx(q[0]), q[2], Builder.wz(q[1])), PI * 0.2 * i, "enemy_bio_wasp_%d" % i)

func _build_nav() -> void:
	nav = Nav.new()
	var blocks: Array[Dictionary] = []
	for q: Array in Builder.LUMPS:
		blocks.append({"xf": Transform3D(Basis.IDENTITY, Vector3(Builder.wx(q[0]), 0.0, Builder.wz(q[1]))), "size": Vector3(q[2], 1.0, q[2]) * 1.5})
	if hivemind_host_count > 0:
		blocks.append({"xf": Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, Builder.wz(Builder.PLAT.x))), "size": Vector3(3.0, 1.0, 3.0)})
	for b in get_tree().get_nodes_in_group("hivemind_barrel"):
		blocks.append({"xf": Transform3D(Basis.IDENTITY, b.position), "size": Vector3(0.8, 1.0, 0.8)})
	nav.build(_bld, blocks, 0.55)

func _spawn_reinforcement() -> bool:
	if host_ref == null or not is_instance_valid(host_ref) or not bool(host_ref.get("alive")):
		return false
	if _reinf_alive >= max_reinforcements or is_exiting:
		return false
	var ang := randf() * TAU
	var p := host_ref.position + Vector3(cos(ang) * 2.3, 3.6, sin(ang) * 2.3)
	host_ref.call("call_wasp")
	var e := _spawn_enemy(HivemindScript, _unit_props(HivemindScript.Kind.MOTH), p, ang, "enemy_bio_wasp_r%d" % mobs_total)
	e.set_meta(&"hm_reinforcement", true)
	_reinf_alive += 1
	_update_counter()
	return true

func _on_enemy_defeated(e: Node3D) -> void:
	if e.has_meta(&"hm_reinforcement"):
		_reinf_alive = maxi(_reinf_alive - 1, 0)
	var origin: Vector3 = e.call("get_hit_center")
	if int(e.get("kind")) == HivemindScript.Kind.HOST:
		host_down = true
		_show_banner("HIVEMIND HOST DOWN")
		_set_prompt("CLEAR THE CAR TO OPEN THE EXIT")
		_shake(0.2, 0.9)
		_spawn_chip_burst(origin, host_bonus_chips)
		for n in enemies:
			if is_instance_valid(n) and n != e and n.has_method("stun"):
				n.call("stun", host_defeat_stun_seconds)
	elif int(e.get("kind")) == HivemindScript.Kind.CREATURE: # the others nearby notice
		for n in enemies:
			if is_instance_valid(n) and n != e and n.position.distance_to(e.position) < 6.0:
				n.call("provoke")
	enemies.erase(e)
	super._on_enemy_defeated(e)
	if not exit_locked and not _cluster_bonus_given:
		_cluster_bonus_given = true
		_spawn_chip_burst(origin, cluster_bonus_chips)

# ---------------------------------------------------------------- hidden chest

func _hidden_chest_pos() -> Vector3:
	var q: Array = CHEST_SPOTS[randi() % CHEST_SPOTS.size()]
	return Vector3(Builder.wx(q[0]), Builder.FLOOR - HiddenChest.SINK, Builder.wz(q[1]))

## A random corner of the side bays, sunk into the floor like in the other cars.
func _spawn_hidden_chest() -> void:
	HiddenChest.spawn(self, _hidden_chest_pos(), randf() * TAU)

func _hidden_chest_material() -> Material:
	return Mats.shader("hull", {"tex_a": Mats._train("paint_a"), "tex_n": Mats._train("paint_n"), "rust_a": Mats._train("rust_a"), "grime": Mats._train("grime"), "pen": Mats.tex("hull_ink"), "rust_amount": 0.45})

# ---------------------------------------------------------------- graphics pass (visual only)

func _graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c):
		return
	var env: Environment = null
	for n in get_children():
		if n is WorldEnvironment:
			env = (n as WorldEnvironment).environment
	# sickly violet grade: cool shadows, warm pink highlights; keeps the existing contrast
	GKit.apply_world(self, c, env, null, {"brightness": 1.0, "contrast": 1.16, "saturation": 1.1, "shadow": Color(0.88, 0.84, 1.06),
			"high": Color(1.08, 0.98, 1.04), "fog_mul": 1.0, "glow_cap": 5.0})
	GKit.cap_shadowed_lights(c, world_root)
	GKit.dress_meshes(self, c, world_root)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_instance_valid(player):
		return
	GKit.ambient_particles(player, c, {"name": "GPPollen", "amount": 150, "extents": Vector3(7.0, 2.6, 9.0), "size": 0.05, "lifetime": 8.0,
			"color": Color(0.95, 0.82, 1.0, 0.32), "velocity": Vector3(0.03, 0.05, 0.0), "turbulence": 0.3, "range": 40.0})
	_gp_floor_debris(c)
	if host_ref != null and is_instance_valid(host_ref):
		GKit.fake_glow(world_root, c, host_ref.position + Vector3(0.0, 2.6, 0.0), Color(1.0, 0.4, 0.85), 1.1, 8.0, 0.35)
	for e in enemies:
		if is_instance_valid(e):
			GKit.apply_enemy_look(e, c, "enemy_flesh", Color(1.0, 0.55, 0.9), {"kind": "spores", "color": Color(0.7, 1.0, 1.0, 0.5), "amount": 0.8, "height": 0.9})

## Brood pebbles and bioluminescent filaments strewn over the floor (MultiMesh, no collision), kept off the walkway and the host's platform.
func _gp_floor_debris(c: Dictionary) -> void:
	var za := Builder.wz(Builder.END_A)
	var zb := Builder.wz(Builder.END_B)
	var plat_z := Builder.wz(Builder.PLAT.x)
	var area := Rect2(-Builder.HW + 0.5, minf(za, zb) + 1.0, (Builder.HW - 0.5) * 2.0, absf(za - zb) - 2.0)
	var keep := func(lp: Vector3) -> bool:
		return absf(lp.x) > Builder.DECK + 0.2 and Vector2(lp.x, lp.z - plat_z).length() > Builder.PLAT_R + 1.5
	var sdk := GKit.make_sdk(self, c)
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.36, 0.2, 0.3)
	pm.roughness = 0.35
	pm.emission_enabled = true
	pm.emission = Color(0.7, 0.12, 0.5)
	pm.emission_energy_multiplier = 0.25
	GKit._pbr_apply(sdk, pm, "stone", {"rough": 0.4})
	GKit.scatter(world_root, c, GKit.blob_mesh(int(c["procedural_seed"]), 0.1, 0.45, 0.6), pm, area, 260, int(c["procedural_seed"]), 3.0, 8.0, Vector2(0.5, 1.5), keep, true)
	var fm := GKit.sway_material(c, Color(0.14, 0.05, 0.16), Color(0.35, 1.0, 1.0), 1.0, 0.9)
	GKit.scatter(world_root, c, GKit.grass_mesh(int(c["procedural_seed"]) + 3, 6, 0.38, 0.018), fm, area, 320, int(c["procedural_seed"]) + 7, 3.0, 8.0, Vector2(0.7, 1.4), keep)
