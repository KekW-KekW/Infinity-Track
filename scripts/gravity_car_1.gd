extends "res://scripts/car_base.gd"
## Gravity Car (gravity_car_1) -- a glass-hulled graviton cargo deck drifting past a ringed gas giant. Element tag: Earth
## (`gravity_element`).
## Loop: the deck runs in zero G (`low_gravity_scale` x normal: floaty jumps, slow falls), and the Cyber Eyes hover out of easy
## reach. Each of the three fight zones has a GRAVITON ANCHOR (gravity_anchor.gd). Slash a charged anchor and the whole deck
## gets a GRAVITY SURGE for `gravity_surge_duration` s: gravity snaps back to normal, every hovering enemy crashes to the deck
## stunned and stays grounded until zero G returns, then the anchors recharge. The station also surges by itself every
## `gravity_cycle_interval` s (with a warning) when `gravity_cycle_enabled` is on. In zero G hover pads and cargo stacks can be
## climbed, and the reverse-gravity lift carries Space Nomad up to the catwalk gallery; each summit holds a Data Chip cache.
## Enemies (gravity_enemy.gd), in a small group per zone: Cyber Eyes (telegraphed star shots), Graviton Pulsars (telegraphed
## ground slam) and the Warden, the big Cyber Eye (star fan + gravity pull). Clear them all to unlock EXIT.
## Only the player's `gravity` is touched, and it is restored when the car is left. Movement (move_accel / move_decel / speed
## cheat), OVER CHARGE, the Laser Light Blade, DATA CHIPS, the room-entry banner and train_car_wobble are untouched.
## Geometry kit: gravity_deck_builder.gd. Materials / shaders: gravity_materials.gd.

const GravityEnemy := preload("res://scripts/gravity_enemy.gd")
const GravityAnchor := preload("res://scripts/gravity_anchor.gd")
const Kit := preload("res://scripts/gravity_deck_builder.gd")
const Mats := preload("res://scripts/gravity_materials.gd")
const CheatState := preload("res://scripts/cheats.gd")
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const P7 := preload("res://scripts/graphics_kit/pair7_shapes.gd")

## Field colours: zero G (violet) and gravity surge (amber).
const CALM := Color(0.62, 0.3, 1.7)
const SURGE := Color(1.7, 0.62, 0.12)
## Fight zone centres along the car (an anchor stands at each).
const ZONE_Z := [-9.0, -34.0, -57.5]
## Cargo containers [x, y, z, w, h, d, yaw_deg, livery 0..2]; y > 0 = stacked on another.
const CARGO := [
	[-10.3, 0.0, 9.5, 2.4, 2.4, 5.0, 0.0, 0], [10.6, 0.0, 6.0, 2.4, 1.3, 2.4, 12.0, 1],
	[-10.0, 0.0, -4.0, 2.4, 2.4, 4.6, 0.0, 1], [-9.0, 0.0, -13.0, 2.6, 1.3, 2.6, 20.0, 2],
	[10.2, 0.0, -17.5, 2.6, 2.6, 6.0, 0.0, 2], [10.2, 2.6, -17.5, 2.6, 2.6, 6.0, 0.0, 0],
	[-4.0, 0.0, -22.0, 4.8, 2.4, 2.4, 8.0, 0], [4.5, 0.0, -24.5, 2.4, 1.3, 2.4, -15.0, 1],
	[-10.6, 0.0, -40.0, 2.4, 2.4, 5.0, 0.0, 2],
	[10.4, 0.0, -42.5, 2.6, 2.6, 5.2, 0.0, 1], [10.4, 2.6, -42.5, 2.6, 2.4, 5.2, 0.0, 2],
	[2.0, 0.0, -47.0, 5.0, 2.4, 2.4, -10.0, 2], [-5.5, 0.0, -49.5, 2.4, 1.3, 2.4, 25.0, 0],
	[10.3, 0.0, -55.0, 2.6, 2.6, 6.0, 0.0, 0], [10.0, 0.0, -63.0, 2.4, 1.3, 2.4, 10.0, 1],
]
## Hover pads [x, top_y, z, radius]: three-step climbs that only zero G can finish.
const PADS := [
	[6.0, 1.3, -3.0, 1.5], [9.0, 3.2, -7.5, 1.4], [7.4, 5.0, -12.6, 1.4],
	[7.0, 1.3, -29.5, 1.5], [10.0, 3.2, -33.5, 1.4], [7.6, 5.0, -38.2, 1.4],
	[-6.5, 1.3, -52.5, 1.5], [-9.5, 3.2, -56.5, 1.4], [-7.0, 5.0, -61.0, 1.8],
]
## Catwalk gallery on the left wall of zone 2 and the lift that reaches it.
const GALLERY_Y := 5.0
const GALLERY_X := [-12.5, -8.4]
const GALLERY_Z := [-44.0, -29.0]
const LIFT_POS := Vector3(-6.6, 0.0, -31.5)
const LIFT_RADIUS := 1.3
const LIFT_TOP := 6.6
## Data Chip caches on the three summits.
const CACHES := [Vector3(10.2, 5.2, -18.6), Vector3(-10.5, 5.0, -42.3), Vector3(-7.0, 5.0, -61.0)]

@export_group("Gravity")
@export_enum("None", "Fire", "Water", "Earth") var gravity_element: String = "Earth"
## Player gravity multiplier in zero G (1.0 = normal).
@export_range(0.05, 1.0, 0.01) var low_gravity_scale: float = 0.35
## Seconds of zero G before the station surges by itself (slashing an anchor surges at once).
@export_range(1.0, 60.0, 0.5) var gravity_cycle_interval: float = 14.0
## Off = gravity only surges when a Graviton Anchor is slashed.
@export var gravity_cycle_enabled: bool = true
## Gravity multiplier during a surge.
@export_range(0.05, 3.0, 0.05) var normal_gravity_scale: float = 1.0
## How fast the scale blends between phases (per second).
@export var gravity_blend_speed: float = 2.5
## Seconds a gravity surge lasts (enemies stay grounded for all of it).
@export_range(1.0, 20.0, 0.5) var gravity_surge_duration: float = 6.0
## Seconds an anchor needs to recharge after a surge before it can be slashed again.
@export_range(0.0, 30.0, 0.5) var anchor_recharge_seconds: float = 7.0
## Warning time before an automatic surge.
@export_range(0.5, 5.0, 0.1) var gravity_warning_seconds: float = 1.5
## Upward speed inside the reverse-gravity lift (m/s). The lift only runs in zero G.
@export var lift_speed: float = 5.0
## Data Chips in each summit cache (0 = no caches).
@export_range(0, 12) var summit_chip_reward: int = 4
## Car height multiplier (2.0 = twice as tall as the standard car; hull, glazing and lights scale with it).
@export_range(1.6, 3.0, 0.1) var car_height_scale: float = 2.0
@export_group("Cyber Eyes")
## Small Cyber Eyes, shared out over the three zones.
@export_range(1, 14) var drift_drone_count: int = 7
@export var drift_drone_hp: float = 2.0
@export var drift_drone_speed: float = 3.2
## Height the small eyes float at (m).
@export var eye_hover_height: float = 3.5
## Seconds an eye's aim line shows before the shot (the telegraph).
@export_range(0.2, 2.0, 0.05) var eye_charge_time: float = 0.6
## Seconds a unit is stunned after a surge drops it.
@export var fall_stun_seconds: float = 1.0
## Number of Wardens (big Cyber Eyes); the first guards the last zone.
@export_range(0, 3) var big_eye_count: int = 1
@export var big_eye_hp: float = 12.0
@export var big_eye_scale: float = 2.8
@export var big_eye_speed: float = 2.2
@export var big_eye_hover_height: float = 5.5
## Stars per volley from a Warden (fanned sideways).
@export_range(1, 7) var big_eye_star_count: int = 3
@export var big_eye_star_damage: float = 9.0
@export var big_eye_chips: int = 6
## Speed the Warden's gravity pull drags Space Nomad at (m/s). 0 = no pull.
@export var warden_pull_speed: float = 3.0
@export_enum("Fire", "Water", "Earth") var gravity_enemy_element: String = "Earth"
@export var enemy_bonus_chips: int = 1
@export_group("Graviton Pulsars")
## Slamming Pulsars, placed in zones 2 and 3.
@export_range(0, 8) var slammer_count: int = 3
@export var slammer_hp: float = 4.0
@export var slammer_speed: float = 2.6
@export var slammer_hover_height: float = 4.2
@export var slam_damage: float = 14.0
## Radius of the shock ring (m).
@export var slam_radius: float = 3.4
## Seconds the warning ring shows before the slam.
@export_range(0.4, 3.0, 0.05) var slam_windup: float = 1.1
## Seconds a Pulsar stays embedded in the deck after a slam (open to the blade).
@export var slam_recover: float = 2.4
@export_group("Drone Stars")
## Seconds between each eye's shots (plus the telegraph).
@export_range(0.2, 10.0, 0.1) var star_fire_interval: float = 2.0
## Seconds a star takes to reach the locked spot (speed = distance / this).
@export_range(0.2, 5.0, 0.1) var star_flight_time: float = 1.0
@export var star_damage: float = 6.0
## Eyes only fire when the player is within this distance (m), so only the nearby group engages.
@export var star_range: float = 15.0
@export_range(0.04, 0.5, 0.01) var star_size: float = 0.12
@export_group("Space")
## Number of bright background stars seen through the glass hull.
@export_range(0, 4000) var star_field_count: int = 1800
## Slow drift rotation of the starfield (radians per second).
@export var star_field_drift: float = 0.02

@export_group("Graphics Pass")
## Master switch and quality tier (0 off, 1 low, 2 medium, 3 high) for the whole Graphics Pass on this car (graphics_kit.gd).
@export var graphics_pass_enabled: bool = true
@export_range(0, 3) var graphics_quality_tier: int = 2
@export_range(0.0, 1.0, 0.01) var color_grade_strength: float = 0.7
@export_range(0.0, 1.5, 0.05) var god_ray_strength: float = 0.6
@export_range(0.0, 2.0, 0.05) var volumetric_fog_scale: float = 1.0
@export_range(0.0, 2.0, 0.05) var foliage_density: float = 1.0
@export_range(0.0, 2.0, 0.05) var procedural_detail_density: float = 1.0
@export var procedural_seed: int = 1337
@export_range(0.0, 2.0, 0.05) var ambient_particle_amount: float = 1.0
@export_range(0, 2) var particle_quality: int = 2
@export_range(0.0, 1.0, 0.01) var emissive_fake_light_strength: float = 0.5
@export_range(0.0, 1.0, 0.01) var enemy_rim_strength: float = 0.5
@export_range(0.0, 1.0, 0.01) var enemy_sss_strength: float = 0.3
@export_range(0.5, 3.0, 0.05) var enemy_emissive_scale: float = 1.3
@export_range(0.0, 1.0, 0.01) var enemy_particle_amount: float = 0.5
@export_range(0.0, 1.5, 0.05) var bloom_cap_on_telegraphs: float = 0.4
@export_range(1, 8) var max_shadowed_local_lights: int = 4
## Loose bolts and scrap plates lying on the deck (0 = none). Visual only, no collision.
@export_range(0, 1000) var debris_count: int = 240

var _base_gravity: float = 9.8
var _saved: bool = false
var _scale_now: float = 1.0
var _surge_left: float = 0.0
var _calm_t: float = 0.0
var _warned: bool = false
var _surge_vis: float = 0.0
var _perf_last_surge: bool = false
var _perf_enemy_n: int = -1
var _perf_look_mix: float = -1.0
var _perf_status_text: String = ""
var _hgt: float = 14.0
var _m: Dictionary = {}
var _rib_z: Array = []
var _status_label: Label3D
var _starfield: Node3D
var _sun_dir: Vector3 = Vector3(0.79, 0.44, -0.42)
var _anchors: Array[Node3D] = []
var _lamps: Array[OmniLight3D] = []
var _floaters: Array = [] # {"node": Node3D, "y": float, "phase": float, "spin": Vector3}
var _dust: CPUParticles3D
var _lift_mat: ShaderMaterial
var _lift_fade: float = 1.0
var _lift_light: OmniLight3D
var _caches: Array = [] # {"pos": Vector3, "gem": Node3D, "light": OmniLight3D, "claimed": bool}
var _gate_jamb: StandardMaterial3D
var _gate_light: OmniLight3D

func _init() -> void:
	car_element = "Earth"
	car_display_name = "GRAVITY CAR"

func _init_theme() -> void:
	car_element = gravity_element
	car_title = "GRAVITY CAR"
	accent = Color(1.4, 0.8, 2.4)
	sky_top = Color(0.0, 0.0, 0.02)
	sky_horizon = Color(0.04, 0.03, 0.1)
	fog_color = Color(0.04, 0.03, 0.1)
	fog_density = 0.0
	light_color = Color(1.0, 0.93, 0.82)
	light_energy = 0.75
	ambient_energy = 0.55
	wall_color = Color(0.2, 0.2, 0.3)
	floor_color = Color(0.1, 0.1, 0.15)
	hit_text_color = Color(0.8, 0.7, 1.0)
	has_ceiling = true
	_hgt = WALL_H * clampf(car_height_scale, 1.6, 3.0)

func _start_prompt() -> String:
	return "ZERO G // SLASH A GRAVITON ANCHOR TO DROP THE CYBER EYES"

func _counter_text() -> String:
	var g := "SURGE %d" % int(ceilf(_surge_left)) if _surge_left > 0.0 else "ZERO G"
	return "EXIT LOCKED // EYES LEFT %d // %s" % [_mobs_left(), g]

func _hidden_chest_pos() -> Vector3:
	return Vector3(-CORRIDOR_HALF_WIDTH + 2.0, 0.0, Z_MIN + 2.0)

## Attack captions from the enemies: shown only where attack hints are allowed (tutorial car / ATTACK HINTS cheat).
func attack_hint(text: String) -> void:
	if CheatState.show_attack_hints():
		_show_banner(text)

# ---------------------------------------------------------------- environment

func _build_environment() -> void:
	super._build_environment()
	for c in get_children():
		if c is WorldEnvironment:
			var env := (c as WorldEnvironment).environment
			var sky := Sky.new()
			var sky_mat := Mats.sky()
			sky.sky_material = sky_mat
			env.background_mode = Environment.BG_SKY
			env.sky = sky
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color(0.42, 0.44, 0.72)
			env.ambient_light_energy = ambient_energy
			env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
			env.fog_enabled = false
			env.glow_enabled = true
			env.glow_intensity = 0.9
			env.glow_bloom = 0.08
			env.glow_hdr_threshold = 1.1
			env.ssao_enabled = true
			env.ssao_radius = 1.2
			env.ssao_intensity = 1.6
		elif c is DirectionalLight3D:
			# Low sun raking in through the right-hand glazing, so the hull girders stripe the deck with shadow.
			var sun := c as DirectionalLight3D
			sun.rotation_degrees = Vector3(-26.0, 118.0, 0.0)
			sun.directional_shadow_max_distance = 90.0
			sun.shadow_bias = 0.06
			_sun_dir = sun.basis.z.normalized()
	for c in get_children():
		if c is WorldEnvironment:
			var mat := (c as WorldEnvironment).environment.sky.sky_material as ShaderMaterial
			mat.set_shader_parameter("sun_dir", _sun_dir)

# ---------------------------------------------------------------- world

func _make_mats() -> void:
	_m = {
		"hull": Mats.hull(Color(0.2, 0.215, 0.29), 1.5),
		"hull_dark": Mats.hull(Color(0.075, 0.08, 0.11), 0.9, 0.55, 0.5),
		"hull_light": Mats.hull(Color(0.46, 0.48, 0.58), 0.8, 0.7, 0.32),
		"grate": Mats.hull(Color(0.16, 0.17, 0.22), 0.5, 0.6, 0.5),
		"hazard": Mats.hull(Color(0.9, 0.6, 0.06), 2.0, 0.2, 0.55, 0.5),
		"chrome": Mats.plain(Color(0.78, 0.8, 0.86), 0.18, 0.95),
		"copper": Mats.plain(Color(0.72, 0.42, 0.2), 0.3, 0.95),
		"deck": Mats.deck(),
		"glass": Mats.glass(),
		"strip": Mats.lamp(CALM, 2.2),
		"coil": Mats.lamp(CALM, 3.0),
		"lamp_white": Mats.lamp(Color(0.85, 0.9, 1.0), 3.0),
		"crate_0": Mats.hull(Color(0.5, 0.2, 0.15), 3.0, 0.35, 0.55),
		"crate_1": Mats.hull(Color(0.13, 0.3, 0.42), 3.0, 0.35, 0.55),
		"crate_2": Mats.hull(Color(0.38, 0.34, 0.19), 3.0, 0.35, 0.55),
	}
	(_m["deck"] as ShaderMaterial).set_shader_parameter("calm_color", Vector3(CALM.r, CALM.g, CALM.b) * 0.8)
	(_m["deck"] as ShaderMaterial).set_shader_parameter("surge_color", Vector3(SURGE.r, SURGE.g, SURGE.b) * 0.9)

func _build_world() -> void:
	_make_mats()
	var hw := CORRIDOR_HALF_WIDTH
	_rib_z.clear()
	for i in 11:
		_rib_z.append(lerpf(Z_MAX, Z_MIN, float(i) / 10.0))
	var kit := Kit.new()
	kit.mats = _m
	kit.collide_under(world_root, "DeckColliders")
	kit.build_hull(hw, Z_MIN, Z_MAX, _hgt, _rib_z)
	kit.build_hatch(Z_MAX)
	for c in CARGO:
		kit.push(Transform3D(Basis(Vector3.UP, deg_to_rad(float(c[6]))), Vector3(c[0], c[1], c[2])))
		kit.container(Vector3(c[3], c[4], c[5]), _m["crate_%d" % int(c[7])])
		kit.pop()
	for p in PADS:
		kit.push(Transform3D(Basis(Vector3.UP, float(p[0]) * 0.37), Vector3(p[0], p[1], p[2])))
		kit.hover_pad(float(p[3]))
		kit.pop()
	kit.gallery(GALLERY_X[0], GALLERY_X[1], GALLERY_Y, GALLERY_Z[0], GALLERY_Z[1], -1.0, Vector2(LIFT_POS.z - 1.8, LIFT_POS.z + 1.8))
	kit.push(Transform3D(Basis.IDENTITY, LIFT_POS))
	kit.lift_base(LIFT_RADIUS, LIFT_TOP, _hgt - 0.3)
	kit.pop()
	# Status sign hung under the second girder.
	var sign_z: float = _rib_z[1]
	for sx in [-2.3, 2.3]:
		kit.tube(_m["chrome"], Vector3(sx, _hgt - 0.5, sign_z), Vector3(sx, 7.85, sign_z), 0.03, -1.0, 6)
	kit.bevel_box(_m["hull_dark"], Vector3(0.0, 7.3, sign_z), Vector3(5.6, 1.1, 0.2), 0.07)
	kit.box(_m["strip"], Vector3(0.0, 6.72, sign_z + 0.05), Vector3(5.2, 0.04, 0.06))
	kit.commit(world_root, "GravityDeck")
	_status_label = _add_label3d(world_root, "", Vector3(0.0, 7.3, sign_z + 0.12), Color(1.0, 0.9, 1.0), 64, 0.011)
	_build_lights()
	_build_pad_thrusters()
	_build_lift_beam()
	_build_space()
	_build_anchors()
	_build_floaters()
	_build_dust()
	_build_caches()

func _build_lights() -> void:
	for i in range(1, _rib_z.size() - 1):
		var l := _add_light(world_root, Vector3(0.0, _hgt - 2.5, float(_rib_z[i])), Color(0.8, 0.86, 1.0), 1.5, 15.0)
		l.shadow_enabled = false
		_lamps.append(l)
	# Soft fill under the gallery and at the entrance hatch.
	_add_light(world_root, Vector3(-10.4, GALLERY_Y - 0.7, (GALLERY_Z[0] + GALLERY_Z[1]) * 0.5), Color(0.7, 0.5, 1.0), 1.0, 8.0)
	_add_light(world_root, Vector3(0.0, 3.2, Z_MAX - 1.6), Color(0.7, 0.6, 1.0), 1.2, 9.0)

## Glowing thruster wash under every hover pad (additive cones, one shared material).
func _build_pad_thrusters() -> void:
	var mat := Mats.energy(Color(0.5, 0.8, 2.2), 1.6, 0.6, -3.0)
	for p in PADS:
		var r := float(p[3])
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = r * 0.19
		cm.bottom_radius = 0.02
		cm.height = 1.1
		cm.cap_top = false
		cm.cap_bottom = false
		mi.mesh = cm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(p[0], float(p[1]) - 1.55, p[2])
		world_root.add_child(mi)
		var l := _add_light(world_root, Vector3(p[0], float(p[1]) - 1.3, p[2]), Color(0.45, 0.7, 1.0), 0.9, 4.0)
		l.shadow_enabled = false

func _build_lift_beam() -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = LIFT_RADIUS
	cm.bottom_radius = LIFT_RADIUS
	cm.height = LIFT_TOP
	cm.cap_top = false
	cm.cap_bottom = false
	mi.mesh = cm
	_lift_mat = Mats.energy(Color(0.5, 0.35, 1.8), 0.34, 1.0, 2.2)
	mi.material_override = _lift_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = LIFT_POS + Vector3(0.0, LIFT_TOP * 0.5, 0.0)
	world_root.add_child(mi)
	_lift_light = _add_light(world_root, LIFT_POS + Vector3(0.0, 2.2, 0.0), Color(0.6, 0.4, 1.0), 1.6, 7.0)
	var tag := _add_label3d(world_root, "GRAV LIFT", LIFT_POS + Vector3(0.0, LIFT_TOP + 0.75, 0.0), Color(0.8, 0.7, 1.0), 40, 0.0055)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED

## Deep space outside the glass: nebula sky (environment), a ringed gas giant on the left and the drifting star field.
func _build_space() -> void:
	var planet := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 170.0
	sm.height = 340.0
	sm.radial_segments = 96
	sm.rings = 48
	planet.mesh = sm
	planet.material_override = Mats.planet(_sun_dir)
	planet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	planet.position = Vector3(-640.0, -70.0, -190.0)
	planet.extra_cull_margin = 400.0
	add_child(planet)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 128
	var r0 := 215.0
	var r1 := 370.0
	for i in seg:
		var a0 := TAU * float(i) / float(seg)
		var a1 := TAU * float(i + 1) / float(seg)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		for v in [[d0 * r0, 0.0], [d1 * r0, 0.0], [d1 * r1, 1.0], [d0 * r0, 0.0], [d1 * r1, 1.0], [d0 * r1, 1.0]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v[1], 0.0))
			st.add_vertex(v[0])
	var ring := MeshInstance3D.new()
	ring.mesh = st.commit()
	ring.material_override = Mats.planet_ring()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = planet.position
	ring.rotation_degrees = Vector3(14.0, 0.0, 22.0)
	ring.extra_cull_margin = 600.0
	add_child(ring)
	_build_starfield()

## Starfield on a huge sphere around the player (billboard quads, unshaded). Slowly drifts to feel like deep space.
func _build_starfield() -> void:
	if star_field_count <= 0:
		return
	_starfield = Node3D.new()
	_starfield.name = "Starfield"
	add_child(_starfield)
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.disable_fog = true
	mat.albedo_color = Color(1.0, 1.0, 1.0)
	qm.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = qm
	mm.instance_count = star_field_count
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	for i in star_field_count:
		var dir := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var sz := (rng.randf_range(0.8, 2.6) if rng.randf() > 0.06 else rng.randf_range(3.0, 4.5)) * 2.4
		var b := Basis.IDENTITY.scaled(Vector3(sz, sz, sz))
		mm.set_instance_transform(i, Transform3D(b, dir * 900.0))
		var tint := rng.randf()
		var c := Color(0.85, 0.9, 1.0) if tint < 0.6 else (Color(1.0, 0.9, 0.7) if tint < 0.85 else Color(0.8, 0.7, 1.0))
		mm.set_instance_color(i, c * rng.randf_range(0.6, 1.4))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 1000.0
	_starfield.add_child(mmi)

func _build_anchors() -> void:
	for z in ZONE_Z:
		var a: Node3D = GravityAnchor.new()
		a.set("mats", _m)
		a.set("label_font", project_font)
		a.set("calm_color", CALM)
		a.set("surge_color", SURGE)
		a.set("beam_top", _hgt - 0.9)
		a.position = Vector3(0.0, 0.0, float(z))
		a.name = "GravitonAnchor"
		add_child(a)
		a.connect("triggered", _on_anchor_triggered)
		_anchors.append(a)

## Cargo pods adrift in zero G high over the deck (visual only): they bob and tumble, and sag on their tethers in a surge.
func _build_floaters() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4471
	for i in 9:
		var node := Node3D.new()
		node.position = Vector3(rng.randf_range(-9.0, 9.0), rng.randf_range(8.2, 10.6), lerpf(6.0, -64.0, float(i) / 8.0) + rng.randf_range(-2.0, 2.0))
		node.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
		world_root.add_child(node)
		var kit := Kit.new()
		kit.mats = _m
		var body: Material = _m["crate_%d" % (i % 3)]
		var s := rng.randf_range(0.7, 1.15)
		if i % 3 == 2:
			# Pressure tank: capsule with bands and a valve.
			kit.tube(body, Vector3(0.0, -0.6 * s, 0.0), Vector3(0.0, 0.6 * s, 0.0), 0.42 * s, -1.0, 14, false)
			kit.ball(body, Vector3(0.0, 0.6 * s, 0.0), 0.42 * s, 14, 5, Vector3.ONE, 0.0, 1.0)
			kit.ball(body, Vector3(0.0, -0.6 * s, 0.0), 0.42 * s, 14, 5, Vector3.ONE, -1.0, 0.0)
			for by in [-0.35, 0.35]:
				kit.ring(_m["chrome"], Transform3D(Basis.IDENTITY, Vector3(0.0, by * s, 0.0)), 0.43 * s, 0.03, 18, 6)
			kit.tube(_m["copper"], Vector3(0.0, 1.0 * s, 0.0), Vector3(0.0, 1.2 * s, 0.0), 0.07, -1.0, 8)
			kit.ring(_m["chrome"], Transform3D(Basis.IDENTITY, Vector3(0.0, 1.2 * s, 0.0)), 0.13, 0.02, 12, 6)
		else:
			kit.container(Vector3(1.1, 1.0, 1.5) * s, body, false)
		kit.commit(node, "Pod", false)
		_floaters.append({"node": node, "y": node.position.y, "phase": rng.randf() * TAU, "spin": Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(-0.25, 0.25), rng.randf_range(-0.2, 0.2))})

## Dust motes hanging in zero G; they rain down during a surge.
func _build_dust() -> void:
	_dust = CPUParticles3D.new()
	_dust.amount = 260
	_dust.lifetime = 9.0
	_dust.preprocess = 9.0
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(CORRIDOR_HALF_WIDTH - 1.0, 4.5, (Z_MAX - Z_MIN) * 0.5 - 2.0)
	_dust.position = Vector3(0.0, 5.0, (Z_MAX + Z_MIN) * 0.5)
	_dust.direction = Vector3.UP
	_dust.spread = 180.0
	_dust.initial_velocity_min = 0.03
	_dust.initial_velocity_max = 0.18
	_dust.gravity = Vector3(0.0, 0.05, 0.0)
	_dust.scale_amount_min = 0.5
	_dust.scale_amount_max = 1.4
	var qm := QuadMesh.new()
	qm.size = Vector2(0.035, 0.035)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.8, 0.75, 1.3, 0.7)
	qm.material = mat
	_dust.mesh = qm
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_root.add_child(_dust)

## Data Chip caches on the summits: a cradle with a spinning chip crystal. Reaching one pays out `summit_chip_reward` chips.
func _build_caches() -> void:
	if summit_chip_reward <= 0:
		return
	var gem_mat := Mats.plasma(Color(0.2, 1.5, 1.9), 1.4)
	for pos in CACHES:
		var p: Vector3 = pos
		var node := Node3D.new()
		node.position = p
		world_root.add_child(node)
		var kit := Kit.new()
		kit.mats = _m
		kit.yprism(_m["hull_dark"], Kit.ngon(0.34, 6), Vector3.ZERO, 0.0, 0.1, Kit.ngon(0.28, 6))
		for k in 3:
			var a := TAU * float(k) / 3.0
			var d := Vector3(cos(a), 0.0, sin(a))
			kit.beam(_m["hull_light"], d * 0.24 + Vector3(0.0, 0.1, 0.0), d * 0.3 + Vector3(0.0, 0.5, 0.0), 0.05, 0.07, 0.015)
		kit.ring(_m["copper"], Transform3D(Basis.IDENTITY, Vector3(0.0, 0.12, 0.0)), 0.2, 0.025, 14, 6)
		kit.commit(node, "Cradle", false)
		var gk := Kit.new()
		gk.yprism(gem_mat, Kit.ngon(0.17, 4), Vector3.ZERO, 0.0, 0.24, Kit.ngon(0.01, 4))
		gk.yprism(gem_mat, Kit.ngon(0.01, 4), Vector3.ZERO, -0.24, 0.0, Kit.ngon(0.17, 4))
		var gem_root := gk.commit(node, "Gem", false)
		gem_root.position = Vector3(0.0, 0.78, 0.0)
		var l := _add_light(node, Vector3(0.0, 0.8, 0.0), Color(0.3, 0.9, 1.0), 1.2, 4.5)
		_caches.append({"pos": p, "gem": gem_root, "light": l, "claimed": false})

# ---------------------------------------------------------------- exit gate

func _build_exit() -> void:
	var ex := Node3D.new()
	ex.name = "ExitPortal"
	ex.position = Vector3(0.0, 0.0, EXIT_Z + 1.2)
	add_child(ex)
	_gate_jamb = Mats.lamp(Color(2.2, 0.25, 0.3), 2.4)
	var kit := Kit.new()
	kit.mats = _m
	kit.collide_under(ex, "GateColliders")
	kit.exit_gate(_gate_jamb)
	for sx in [-2.25, 2.25]:
		kit.solid_box(Vector3(sx, 2.2, 0.0), Vector3(1.0, 4.4, 1.1))
	kit.solid_box(Vector3(0.0, 5.1, 0.0), Vector3(5.8, 1.4, 0.9))
	kit.commit(ex, "GateGeo")
	var title := _add_label3d(ex, "EXIT", Vector3(0.0, 5.3, 0.07), accent, 124, 0.0052)
	title.outline_modulate = accent * 0.25
	title.outline_size = 14
	exit_sub_label = _add_label3d(ex, "LOCKED", Vector3(0.0, 4.08, 0.3), accent, 44, 0.0042)
	exit_sub_label.outline_size = 8
	_gate_light = _add_light(ex, Vector3(0.0, 3.0, 1.6), Color(1.0, 0.25, 0.3), 1.6, 8.0)
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	exit_trigger.position = Vector3(0.0, 1.9, EXIT_Z + 1.2)
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(3.4, 3.8, 2.2)
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	# Locked: a red containment field across the opening.
	exit_blocker = StaticBody3D.new()
	exit_blocker.name = "ExitBlocker"
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(3.6, 4.2, 0.6)
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = Vector3(0.0, 2.1, EXIT_Z + 1.2 + 0.25)
	var bmi := MeshInstance3D.new()
	var bq := QuadMesh.new()
	bq.size = Vector2(3.5, 4.0)
	bmi.mesh = bq
	var field := Mats.energy(Color(1.8, 0.2, 0.25), 0.8, 0.0, 1.2)
	bmi.material_override = field
	bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bmi.position = Vector3(0.0, -0.1, -0.05)
	exit_blocker.add_child(bmi)
	add_child(exit_blocker)

func _unlock_exit() -> void:
	var was_locked := exit_locked
	super._unlock_exit()
	if was_locked and _gate_jamb != null:
		_gate_jamb.emission = Color(0.25, 2.0, 1.7)
		_gate_jamb.albedo_color = Color(0.1, 0.5, 0.45)
		if _gate_light != null:
			_gate_light.light_color = Color(0.3, 1.0, 0.9)

# ---------------------------------------------------------------- enemies

func _zone_rect(zone: int) -> Rect2:
	var zc: float = ZONE_Z[clampi(zone, 0, ZONE_Z.size() - 1)]
	var z0 := maxf(zc - 8.0, Z_MIN + 5.5)
	var z1 := minf(zc + 8.0, Z_MAX - 6.0)
	# Zone 2 keeps clear of the catwalk gallery and the lift on the left wall, so nothing hovers through them.
	var x0 := float(GALLERY_X[1]) + 0.8 if zone == 1 else -11.4
	# The right edge stops short of the tall cargo stacks against the right wall.
	return Rect2(x0, z0, 8.6 - x0, z1 - z0)

func _unit_props(kind: String, zone: int) -> Dictionary:
	var big := kind == "warden"
	var slam := kind == "slammer"
	var iris := Color(0.2, 1.6, 2.4)
	if big:
		iris = Color(2.4, 0.5, 0.35)
	elif slam:
		iris = Color(2.2, 0.85, 0.2)
	return {
		"kind": kind, "is_big": big, "hint_sink": self,
		"hp": big_eye_hp if big else (slammer_hp if slam else drift_drone_hp),
		"enemy_element": gravity_enemy_element,
		"move_speed": big_eye_speed if big else (slammer_speed if slam else drift_drone_speed),
		"bounds": _zone_rect(zone),
		"star_fire_interval": star_fire_interval, "star_flight_time": star_flight_time,
		"star_damage": big_eye_star_damage if big else star_damage, "star_range": star_range,
		"star_size": star_size * (1.8 if big else 1.0), "star_count": big_eye_star_count if big else 1,
		"charge_time": eye_charge_time * (1.4 if big else 1.0),
		"hover_height": big_eye_hover_height if big else (slammer_hover_height if slam else eye_hover_height),
		"eye_scale": big_eye_scale if big else 1.0, "iris_color": iris,
		"fall_stun_seconds": fall_stun_seconds,
		"slam_damage": slam_damage, "slam_radius": slam_radius, "slam_windup": slam_windup, "slam_recover": slam_recover,
		"pull_speed": warden_pull_speed, "pull_interval": 7.0 if warden_pull_speed > 0.0 else 1.0e9,
	}

func _post_build() -> void:
	_graphics_pass.call_deferred()
	var zones := ZONE_Z.size()
	var plan: Array = [] # [kind, zone]
	for i in clampi(drift_drone_count, 1, 14):
		plan.append(["eye", i % zones])
	for i in slammer_count:
		plan.append(["slammer", 1 + (i % 2) if zones > 2 else zones - 1])
	for i in big_eye_count:
		plan.append(["warden", zones - 1 - (i % zones)])
	var per_zone := {}
	for item in plan:
		var zone: int = item[1]
		var n: int = per_zone.get(zone, 0)
		per_zone[zone] = n + 1
		var a := 0.9 + float(n) * 1.9 + float(zone)
		var radius := 4.5 + float(n % 3) * 1.6
		var rect := _zone_rect(zone)
		var pos := Vector3(cos(a) * radius, 0.0, float(ZONE_Z[zone]) + sin(a) * radius)
		if item[0] == "warden":
			pos = Vector3(0.0, 0.0, float(ZONE_Z[zone]) - 5.0)
		pos.x = clampf(pos.x, rect.position.x, rect.end.x)
		pos.z = clampf(pos.z, rect.position.y, rect.end.y)
		var e := _spawn_enemy(GravityEnemy, _unit_props(item[0], zone), pos, 0.0, "enemy_%s" % ("big_cyber_eye" if item[0] == "warden" else ("pulsar" if item[0] == "slammer" else "cyber_eye")))
		if item[0] == "warden":
			e.set_meta(&"big_eye", true)

func _on_enemy_defeated(e: Node3D) -> void:
	if is_instance_valid(e):
		var chips := big_eye_chips if e.has_meta(&"big_eye") else enemy_bonus_chips
		if chips > 0:
			_spawn_chip_burst(e.global_position + Vector3(0.0, 0.5, 0.0), chips)
	super._on_enemy_defeated(e)

# ---------------------------------------------------------------- gravity

func _exit_tree() -> void:
	if _saved and player != null and is_instance_valid(player):
		player.set("gravity", _base_gravity)

func _surging() -> bool:
	return _surge_left > 0.0

func _target_scale() -> float:
	return normal_gravity_scale if _surging() else low_gravity_scale

func _on_anchor_triggered(anchor: Node3D) -> void:
	if _surging() or is_exiting:
		return
	_start_surge(anchor)

func _start_surge(source: Node3D) -> void:
	_surge_left = maxf(gravity_surge_duration, 0.5)
	_calm_t = 0.0
	_warned = false
	for a in _anchors:
		if is_instance_valid(a):
			a.call("begin_surge", _surge_left, anchor_recharge_seconds, a == source)
	if _dust != null:
		_dust.gravity = Vector3(0.0, -7.0, 0.0)
	_show_banner("GRAVITY SURGE // EYES GROUNDED")
	_update_counter()

func _end_surge() -> void:
	_surge_left = 0.0
	if _dust != null:
		_dust.gravity = Vector3(0.0, 0.05, 0.0)
	_show_banner("ZERO G")
	_update_counter()

func _process_car(delta: float) -> void:
	if not _saved:
		_base_gravity = float(player.get("gravity"))
		_scale_now = low_gravity_scale
		_saved = true
	if _surging():
		var before := int(ceilf(_surge_left))
		_surge_left -= delta
		if _surge_left <= 0.0:
			_end_surge()
		elif int(ceilf(_surge_left)) != before:
			_update_counter()
	elif gravity_cycle_enabled and exit_locked:
		_calm_t += delta
		if not _warned and _calm_t >= gravity_cycle_interval - gravity_warning_seconds:
			_warned = true
			_show_banner("GRAVITY SHIFT INCOMING")
		if _calm_t >= gravity_cycle_interval:
			_start_surge(null)
	var surging := _surging()
	if surging != _perf_last_surge or enemies.size() != _perf_enemy_n: # only push the flag when it changed
		_perf_last_surge = surging
		_perf_enemy_n = enemies.size()
		for e in enemies:
			if is_instance_valid(e):
				e.set("gravity_normal", surging)
	_scale_now = move_toward(_scale_now, _target_scale(), gravity_blend_speed * delta)
	player.set("gravity", _base_gravity * _scale_now)
	_update_lift(delta, surging)
	_update_look(delta, surging)
	_update_caches(delta)
	if _starfield != null:
		_starfield.global_position = player.global_position
		_starfield.rotation.y += star_field_drift * delta
		_starfield.rotation.x += star_field_drift * 0.4 * delta

## Reverse-gravity lift: inside the column (zero G only) Space Nomad is carried up to the gallery.
func _update_lift(delta: float, surging: bool) -> void:
	_lift_fade = move_toward(_lift_fade, 0.08 if surging else 1.0, delta * 2.5)
	if _lift_mat != null:
		_lift_mat.set_shader_parameter("fade", _lift_fade)
	if _lift_light != null:
		_lift_light.light_energy = 1.6 * _lift_fade
	if surging or lift_speed <= 0.0:
		return
	var p := player.global_position
	if Vector2(p.x - LIFT_POS.x, p.z - LIFT_POS.z).length() <= LIFT_RADIUS and p.y < LIFT_TOP + 2.5:
		# Rise at lift_speed, ease off near the top and hold there, so stepping onto the gallery is easy.
		var want := clampf((LIFT_TOP - p.y) * 2.5, -1.5, lift_speed)
		player.velocity.y = move_toward(player.velocity.y, want, 40.0 * delta)

## Everything that shows the gravity state: deck seams, strip lights, field coils, work lamps, drifting cargo, status sign.
func _update_look(delta: float, surging: bool) -> void:
	_surge_vis = move_toward(_surge_vis, 1.0 if surging else 0.0, delta * 3.0)
	var mix := _surge_vis
	if _warned and not surging: # warning blink before an automatic surge
		mix = maxf(mix, 0.5 + 0.5 * sin(pulse_time * 16.0))
	var col := CALM.lerp(SURGE, mix)
	var look_changed := mix > 0.0 or mix != _perf_look_mix # steady zero G: nothing to update on the deck, strips, coils or lamps
	if look_changed:
		_perf_look_mix = mix
		(_m["deck"] as ShaderMaterial).set_shader_parameter("surge", mix)
		var strip := _m["strip"] as StandardMaterial3D
		strip.emission = col
		strip.emission_energy_multiplier = 2.2 + 1.2 * mix
		var coil := _m["coil"] as StandardMaterial3D
		coil.emission = col
		coil.emission_energy_multiplier = 3.0 + (2.0 + 1.5 * sin(pulse_time * 14.0)) * mix
		var lamp_col := Color(0.8, 0.86, 1.0).lerp(Color(1.0, 0.78, 0.55), mix)
		for i in _lamps.size():
			_lamps[i].light_color = lamp_col
			_lamps[i].light_energy = 1.5 + 0.5 * mix * sin(pulse_time * 11.0 + float(i))
	for f in _floaters:
		var n := f["node"] as Node3D
		var ph: float = f["phase"]
		n.position.y = float(f["y"]) + sin(pulse_time * 0.7 + ph) * 0.35 - _surge_vis * 1.6
		var spin: Vector3 = f["spin"]
		n.rotation += spin * delta * (1.0 - _surge_vis)
	if _status_label != null:
		var status := ("GRAVITY SURGE" if surging else "ZERO G") + "  x%.2f" % _scale_now
		if status != _perf_status_text: # Label3D text only when it changes
			_perf_status_text = status
			_status_label.text = status
		if look_changed:
			_status_label.modulate = Color(col.r, col.g, col.b).clamp().lightened(0.3)
	_gp_pulse(col)

func _update_caches(delta: float) -> void:
	for c in _caches:
		if c["claimed"]:
			continue
		var gem := c["gem"] as Node3D
		gem.rotation.y += delta * 1.8
		gem.position.y = 0.78 + sin(pulse_time * 2.0) * 0.06
		var p: Vector3 = c["pos"]
		if player.global_position.distance_to(p) < 1.5:
			c["claimed"] = true
			gem.visible = false
			(c["light"] as OmniLight3D).light_energy = 0.0
			_spawn_chip_burst(p + Vector3(0.0, 0.7, 0.0), summit_chip_reward)
			_show_banner("DATA CACHE // +%d CHIPS" % summit_chip_reward)

# ---------------------------------------------------------------- graphics pass (visual only)

var _gp_glows: Array[OmniLight3D] = []
var _gp_glow_e: Array[float] = []

## Zero-G cargo-hold look: indigo grade with warm sun shafts through the glazing, a thin volumetric haze, drifting dust, glints and
## tumbling scrap around Space Nomad, loose hardware and plate scrap lying on the deck, fake glow under every hover pad that follows the
## calm/surge colour, and PBR / rim / spark accents on every Cyber Eye, Pulsar and Warden.
func _graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c) or not is_inside_tree():
		return
	var env: Environment = null
	var sun: DirectionalLight3D = null
	for ch in get_children():
		if ch is WorldEnvironment:
			env = (ch as WorldEnvironment).environment
		elif ch is DirectionalLight3D:
			sun = ch
	if env != null and GKit.SDK.forward_plus() and not env.volumetric_fog_enabled:
		# a very thin haze so the low sun reads as shafts through the glass; kept low so no hazard or telegraph is hidden
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0045
		env.volumetric_fog_albedo = Color(0.74, 0.74, 1.0)
		env.volumetric_fog_emission = Color(0.02, 0.012, 0.05)
		env.volumetric_fog_emission_energy = 0.5
		env.volumetric_fog_length = 70.0
		env.volumetric_fog_anisotropy = 0.55
		env.volumetric_fog_ambient_inject = 0.0
		env.volumetric_fog_sky_affect = 0.0
	GKit.apply_world(self, c, env, sun, {
		"brightness": 1.02, "contrast": 1.07, "saturation": 1.06, "shadow": Color(0.84, 0.86, 1.1), "high": Color(1.07, 1.0, 0.9),
		"god_ray": 2.2, "glow_cap": 8.0, "fog_mul": 1.0})
	GKit.dress_meshes(self, c, world_root, PackedStringArray(["Player"]))
	GKit.cap_shadowed_lights(c, self)
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPZeroGDust", "amount": 150, "extents": Vector3(10, 4.0, 10), "size": 0.045, "lifetime": 10.0,
			"color": Color(0.8, 0.75, 1.0, 0.45), "velocity": Vector3(0.015, 0.012, 0.02), "turbulence": 0.3, "range": 45.0})
		GKit.ambient_particles(player, c, {"name": "GPSparkGlint", "amount": 22, "extents": Vector3(9, 3.0, 9), "size": 0.08, "lifetime": 4.0,
			"color": Color(1.0, 0.75, 0.4, 0.9), "velocity": Vector3.ZERO, "turbulence": 0.2, "range": 30.0})
		_gp_scrap_cloud(c)
	# glow under each hover pad: follows the deck's calm / surge colour (see _gp_pulse)
	for p in PADS:
		var l := GKit.fake_glow(world_root, c, Vector3(float(p[0]), float(p[1]) + 0.35, float(p[2])), CALM, 0.9, 5.5)
		if l != null:
			_gp_glows.append(l)
			_gp_glow_e.append(l.light_energy)
	# enemies and the Warden (shared enemy base scripts untouched: only the materials are mutated)
	for e in enemies:
		if not is_instance_valid(e):
			continue
		if e.has_meta(&"big_eye"):
			GKit.apply_enemy_look(e, c, "enemy_cyber", Color(1.0, 0.55, 1.0), {"kind": "sparks", "color": Color(1.0, 0.6, 1.0, 0.8), "height": 0.5, "amount": 1.5})
		elif String(e.name).begins_with("enemy_pulsar"):
			GKit.apply_enemy_look(e, c, "enemy_armor", Color(1.0, 0.65, 0.3), {"kind": "embers", "color": Color(1.0, 0.6, 0.25, 0.8), "height": 0.4})
		else:
			GKit.apply_enemy_look(e, c, "enemy_cyber", Color(0.75, 0.55, 1.0), {"kind": "sparks", "color": Color(0.8, 0.6, 1.0, 0.8), "height": 0.5})
	# loose hardware needs the deck collision to exist in the physics space
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree() or world_root == null:
		return
	var area := Rect2(-CORRIDOR_HALF_WIDTH + 0.5, Z_MIN + 1.0, CORRIDOR_HALF_WIDTH * 2.0 - 1.0, Z_MAX - Z_MIN - 2.0)
	var seed_ := int(c["procedural_seed"])
	var sdk := GKit.make_sdk(self, c)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.5, 0.52, 0.6)
	steel.metallic = 0.85
	steel.roughness = 0.38
	steel.cull_mode = BaseMaterial3D.CULL_DISABLED
	sdk.apply_pbr_detail(steel, "rail_painted_metal", {"chip": 0.35, "rough": 0.38, "bump": 1.0, "rim": 0.6})
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.72, 0.5, 0.24)
	brass.metallic = 0.9
	brass.roughness = 0.34
	brass.cull_mode = BaseMaterial3D.CULL_DISABLED
	sdk.apply_pbr_detail(brass, "rail_painted_metal", {"chip": 0.2, "rough": 0.34, "bump": 0.8, "rim": 0.5})
	var n := maxi(debris_count / 4, 1)
	for v in 2:
		GKit.scatter(world_root, c, P7.hex_bolt(seed_ + 3 + v, 0.03 + 0.01 * v, 0.07), brass if v == 1 else steel, area, n, seed_ + 13 + v, 0.8, 1.6,
			Vector2(0.7, 1.5), Callable(), false, 0.0)
		GKit.scatter(world_root, c, P7.scrap_plate(seed_ + 23 + v, 0.16, 0.012, 6), steel, area, n, seed_ + 33 + v, 0.8, 1.6,
			Vector2(0.6, 1.6), Callable(), false, 0.0)

## Scrap plates tumbling slowly through the zero-G air around Space Nomad (a GPUParticles3D that follows the player).
func _gp_scrap_cloud(c: Dictionary) -> void:
	if int(c["graphics_quality_tier"]) < 2 or float(c["ambient_particle_amount"]) <= 0.0:
		return
	var g := GPUParticles3D.new()
	g.name = "GPScrapCloud"
	g.amount = int(26.0 * float(c["ambient_particle_amount"]))
	g.lifetime = 14.0
	g.preprocess = 14.0
	g.local_coords = false
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.visibility_range_end = 40.0
	g.visibility_aabb = AABB(Vector3(-16, -8, -16), Vector3(32, 16, 32))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(11.0, 4.0, 11.0)
	pm.direction = Vector3.ZERO
	pm.spread = 180.0
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.12
	pm.gravity = Vector3(0.0, 0.01, 0.0)
	pm.angular_velocity_min = -90.0
	pm.angular_velocity_max = 90.0
	pm.scale_min = 0.8
	pm.scale_max = 1.8
	g.process_material = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.47, 0.56)
	mat.metallic = 0.85
	mat.roughness = 0.4
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	g.draw_pass_1 = P7.scrap_plate(int(c["procedural_seed"]) + 91, 0.2, 0.014, 6)
	g.material_override = mat
	player.add_child(g)

## Keeps the pad glows in step with the deck: violet at zero G, amber during a surge.
func _gp_pulse(col: Color) -> void:
	for i in _gp_glows.size():
		var l := _gp_glows[i]
		if is_instance_valid(l):
			l.light_color = Color(col.r, col.g, col.b).clamp()
			l.light_energy = _gp_glow_e[i] * (0.85 + 0.15 * sin(pulse_time * 2.0 + float(i)))
