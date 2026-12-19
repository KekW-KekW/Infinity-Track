extends Node3D
## boss_effect_telegraphs (Dec 16): Elden Ring-style diegetic attack telegraphs shared by every boss room.
##
## Effects tell the player WHAT is coming and ROUGHLY where it will sweep, erupt or press, through the world
## itself: floor grit and cracks, rising embers / frost / stone dust, air streaks on the sweeping side, heat
## shimmer, gathering energy round a weapon or core, wing updrafts, falling rubble. They never draw exact
## landing circles, bullseyes or trajectory lines: every zone effect drifts off its true centre by
## position_vagueness and fades out softly, so it reads as "the floor over there is about to go", not as a hit box.
##
## Each boss creates one of these (BossFX.new()), adds it as a child, calls setup(), then calls the cue
## functions at the start of an attack's wind-up. Effects free themselves; stop_all() clears them (death, phase cut).

# ---------------------------------------------------------------- tunables (bosses push their own values via setup())
@export var telegraph_effects_enabled: bool = true
## Kept false: exact target circles / landing bullseyes / trajectory lines stay off. Bosses read this to keep their old markers hidden.
@export var show_exact_target_markers: bool = false
## Scales particle counts, glow and shimmer of every telegraph (0 = invisible, 1 = default, 2 = very loud).
@export_range(0.0, 2.0, 0.05) var telegraph_effect_intensity: float = 1.0
## Fraction of a zone's radius its effect centre is nudged off the real impact point, so cues hint instead of pinpoint.
@export_range(0.0, 0.8, 0.05) var position_vagueness: float = 0.3
## Small camera shake while a ground tremor builds (floor vibration). Restores the camera offset afterwards.
@export var camera_tremor_enabled: bool = true
@export var camera_tremor_strength: float = 0.03
## Screen-space heat haze / cold distortion round charging fire and frost moves.
@export var heat_shimmer_enabled: bool = true
## Hard cap on simultaneous telegraph effects (old ones finish early when exceeded).
@export var max_live_effects: int = 14

## Palettes per boss theme. a = bright glow, b = deep glow, dust = floor grit, light = OmniLight colour,
## rise = how strongly motes float up (negative falls), debris = "ember" | "crystal" | "pebble" | "ash" | "spray".
const THEMES := {
	"fire": {"a": Color(3.2, 1.2, 0.3), "b": Color(1.6, 0.35, 0.06), "dust": Color(0.24, 0.17, 0.13), "light": Color(1.0, 0.45, 0.15), "rise": 1.8, "debris": "ember", "shimmer": true},
	"frost": {"a": Color(1.5, 2.3, 3.0), "b": Color(0.55, 0.95, 1.5), "dust": Color(0.86, 0.93, 1.0), "light": Color(0.55, 0.8, 1.0), "rise": 0.5, "debris": "crystal", "shimmer": true},
	"earth": {"a": Color(0.14, 0.62, 0.18), "b": Color(0.03, 0.26, 0.07), "dust": Color(0.36, 0.31, 0.25), "light": Color(0.2, 0.5, 0.22), "rise": 0.9, "debris": "pebble", "shimmer": false},
	"shadow": {"a": Color(1.1, 0.45, 2.4), "b": Color(0.3, 0.06, 0.6), "dust": Color(0.12, 0.09, 0.14), "light": Color(0.55, 0.25, 1.0), "rise": 1.2, "debris": "ash", "shimmer": false},
	"demon": {"a": Color(2.6, 0.55, 0.15), "b": Color(0.6, 0.05, 0.05), "dust": Color(0.18, 0.15, 0.14), "light": Color(1.0, 0.3, 0.12), "rise": 1.5, "debris": "ash", "shimmer": true},
	"steam": {"a": Color(3.0, 1.4, 0.4), "b": Color(1.4, 0.3, 0.05), "dust": Color(0.55, 0.53, 0.52), "light": Color(1.0, 0.55, 0.2), "rise": 2.4, "debris": "ember", "shimmer": true},
	"sea": {"a": Color(1.8, 2.2, 2.4), "b": Color(2.4, 1.6, 0.4), "dust": Color(0.78, 0.86, 0.9), "light": Color(0.9, 0.85, 0.6), "rise": 0.7, "debris": "spray", "shimmer": false},
	"plasma_cyan": {"a": Color(0.55, 2.5, 3.5), "b": Color(0.12, 0.95, 1.9), "dust": Color(0.55, 0.88, 1.0), "light": Color(0.2, 0.88, 1.0), "rise": 1.1, "debris": "crystal", "shimmer": false},
	"solar_gold": {"a": Color(3.5, 2.45, 0.5), "b": Color(1.9, 0.95, 0.12), "dust": Color(0.52, 0.4, 0.18), "light": Color(1.0, 0.76, 0.2), "rise": 2.0, "debris": "ember", "shimmer": true},
	"crimson": {"a": Color(3.3, 0.3, 0.38), "b": Color(1.45, 0.05, 0.12), "dust": Color(0.32, 0.1, 0.12), "light": Color(1.0, 0.16, 0.22), "rise": 1.6, "debris": "ember", "shimmer": true},
	"ice_violet": {"a": Color(1.75, 1.1, 3.2), "b": Color(0.62, 0.28, 1.65), "dust": Color(0.76, 0.7, 0.98), "light": Color(0.62, 0.42, 1.0), "rise": 0.7, "debris": "crystal", "shimmer": true},
	"blizzard": {"a": Color(2.7, 2.9, 3.2), "b": Color(1.2, 1.45, 1.85), "dust": Color(0.94, 0.97, 1.0), "light": Color(0.85, 0.94, 1.0), "rise": 1.4, "debris": "crystal", "shimmer": true},
	"venom": {"a": Color(1.55, 3.1, 0.38), "b": Color(0.45, 1.35, 0.1), "dust": Color(0.32, 0.46, 0.2), "light": Color(0.52, 1.0, 0.22), "rise": 1.3, "debris": "ash", "shimmer": false},
	"amber": {"a": Color(3.1, 1.75, 0.26), "b": Color(1.45, 0.55, 0.06), "dust": Color(0.44, 0.3, 0.16), "light": Color(1.0, 0.58, 0.14), "rise": 1.5, "debris": "ember", "shimmer": true},
	"magenta": {"a": Color(3.1, 0.45, 2.55), "b": Color(1.4, 0.1, 1.15), "dust": Color(0.42, 0.16, 0.38), "light": Color(1.0, 0.22, 0.85), "rise": 1.2, "debris": "ember", "shimmer": false},
	"abyss": {"a": Color(1.55, 0.32, 2.95), "b": Color(0.26, 0.03, 0.58), "dust": Color(0.1, 0.07, 0.14), "light": Color(0.52, 0.18, 0.98), "rise": 1.3, "debris": "ash", "shimmer": false},
}

var theme: String = "fire"
var _live: Array = [] ## {root, t, dur, kind, ...}
var _cam: Camera3D
var _cam_base := Vector2.ZERO
var _cam_shaking := false
var _soft_tex: GradientTexture2D
var _streak_tex: GradientTexture2D
var _mats: Dictionary = {}
static var _ripple_shader: Shader
static var _shimmer_shader: Shader
static var _sfx_cache: Dictionary = {}
var _sfx_voices: Array[AudioStreamPlayer3D] = []
var _sfx_idx: int = 0

func setup(theme_name: String, enabled: bool, intensity: float, exact_markers: bool = false) -> void:
	theme = theme_name if THEMES.has(theme_name) else "fire"
	telegraph_effects_enabled = enabled
	telegraph_effect_intensity = intensity
	show_exact_target_markers = exact_markers

func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_soft_tex = _radial_tex(64, 64)
	_streak_tex = _radial_tex(16, 96)

func _active() -> bool:
	return telegraph_effects_enabled and telegraph_effect_intensity > 0.01 and is_inside_tree()

func _pal(th: String) -> Dictionary:
	return THEMES.get(th if th != "" else theme, THEMES["fire"])

func theme_light(th: String) -> Color:
	return (_pal(th).get("light", Color(1.0, 0.5, 0.2)) as Color)

func _n(base: float) -> int:
	return maxi(int(round(base * telegraph_effect_intensity)), 1)

# ======================================================================== public cues

## Floor about to erupt / be slammed / ripple out: cracked-floor grit, rising theme motes (embers, frost, stone
## dust), soft broken ground ripples, a low glow and a faint floor vibration. at = rough centre (it is blurred).
func ground_tremor(at: Vector3, radius: float, dur: float, th: String = "", floor_y: float = NAN) -> void:
	if not _active():
		return
	var p := _pal(th)
	var c := _vague(at, radius)
	c.y = (at.y if is_nan(floor_y) else floor_y) + 0.04
	var root := _root(c)
	# broken ripples + spreading cracks
	var plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE * radius * 2.6
	plane.mesh = pm
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := ShaderMaterial.new()
	sm.shader = _get_ripple_shader()
	sm.set_shader_parameter("dust_col", Color(p.dust.r, p.dust.g, p.dust.b, 1.0))
	sm.set_shader_parameter("glow_col", p.b)
	sm.set_shader_parameter("seed", randf() * 50.0)
	sm.set_shader_parameter("strength", 0.0)
	plane.material_override = sm
	root.add_child(plane)
	# floor grit kicked up in a loose ring
	var grit := _emitter(_n(30), 1.3, Color(p.dust.r, p.dust.g, p.dust.b, 0.28), 0.75, false)
	grit.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	grit.emission_ring_axis = Vector3.UP
	grit.emission_ring_radius = radius * 0.95
	grit.emission_ring_inner_radius = radius * 0.15
	grit.emission_ring_height = 0.1
	grit.direction = Vector3.UP
	grit.spread = 25.0
	grit.initial_velocity_min = 0.4
	grit.initial_velocity_max = 1.4
	grit.gravity = Vector3(0.0, -0.6, 0.0)
	grit.scale_amount_curve = _grow_curve()
	root.add_child(grit)
	# theme motes: embers / frost crystals / stone chips / ash that hop out of the cracks
	var motes := _debris(p, _n(26), 0.9)
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	motes.emission_ring_axis = Vector3.UP
	motes.emission_ring_radius = radius * 0.8
	motes.emission_ring_inner_radius = 0.0
	motes.emission_ring_height = 0.05
	motes.direction = Vector3.UP
	motes.spread = 18.0
	motes.initial_velocity_min = 1.0 + 0.8 * p.rise
	motes.initial_velocity_max = 2.4 + 1.2 * p.rise
	motes.gravity = Vector3(0.0, -6.0 + 3.0 * p.rise, 0.0)
	root.add_child(motes)
	var light := _light(p.light, radius * 1.6)
	light.position = Vector3(0.0, 0.6, 0.0)
	root.add_child(light)
	_track(root, dur, "tremor", {"mat": sm, "grit": grit, "motes": motes, "light": light, "shake": true})

## A weapon / claw / tail sweep is coming on one side: air displacement streaks and swirling dust/snow/ash
## travel along the arc the blow will cover. dir = facing, side = +1 right-to-left sweep / -1 the other way,
## radius = reach, arc_deg = how wide. Low and diffuse: it hints at the lane, never outlines it.
func sweep_air(origin: Vector3, dir: Vector3, side: float, radius: float, arc_deg: float, dur: float, th: String = "", height: float = 1.0) -> void:
	if not _active():
		return
	var p := _pal(th)
	var f := Vector3(dir.x, 0.0, dir.z)
	f = f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD
	var root := _root(Vector3(origin.x, origin.y, origin.z))
	var pts := PackedVector3Array()
	var nrm := PackedVector3Array()
	var half := deg_to_rad(arc_deg) * 0.5
	var steps := 18
	for i in steps:
		var u := float(i) / float(steps - 1)
		var a := lerpf(-half, half, u) * signf(side if side != 0.0 else 1.0)
		var d := f.rotated(Vector3.UP, a)
		for k in 2:
			var r := radius * randf_range(0.45, 1.05)
			pts.append(d * r + Vector3(0.0, height * randf_range(0.2, 1.1), 0.0))
			# tangent along the sweep direction
			nrm.append(d.rotated(Vector3.UP, -PI * 0.5 * signf(side if side != 0.0 else 1.0)))
	var streaks := _streaks(p, _n(40), 0.45, Color(p.dust.r * 1.4, p.dust.g * 1.4, p.dust.b * 1.4, 0.55))
	streaks.emission_shape = CPUParticles3D.EMISSION_SHAPE_DIRECTED_POINTS
	streaks.emission_points = pts
	streaks.emission_normals = nrm
	streaks.initial_velocity_min = 4.0
	streaks.initial_velocity_max = 8.0
	streaks.spread = 8.0
	root.add_child(streaks)
	var swirl := _emitter(_n(24), 1.0, Color(p.dust.r, p.dust.g, p.dust.b, 0.3), 0.6, false)
	swirl.emission_shape = CPUParticles3D.EMISSION_SHAPE_DIRECTED_POINTS
	swirl.emission_points = pts
	swirl.emission_normals = nrm
	swirl.initial_velocity_min = 1.0
	swirl.initial_velocity_max = 2.5
	swirl.tangential_accel_min = 1.0
	swirl.tangential_accel_max = 3.0
	swirl.gravity = Vector3(0.0, 0.3, 0.0)
	swirl.scale_amount_curve = _grow_curve()
	root.add_child(swirl)
	var glints := _debris(p, _n(12), 0.7)
	glints.emission_shape = CPUParticles3D.EMISSION_SHAPE_DIRECTED_POINTS
	glints.emission_points = pts
	glints.emission_normals = nrm
	glints.initial_velocity_min = 2.0
	glints.initial_velocity_max = 4.0
	glints.gravity = Vector3(0.0, -1.0 + p.rise, 0.0)
	root.add_child(glints)
	_track(root, dur, "sweep", {"streaks": streaks, "swirl": swirl, "glints": glints})

## A charge / dash / beam / projectile is coming roughly down a lane: dust and air pushed ahead along the
## first part of the path (scattered, never a line). length is shortened and widened on purpose.
func lane_gust(origin: Vector3, dir: Vector3, length: float, width: float, dur: float, th: String = "") -> void:
	if not _active():
		return
	var p := _pal(th)
	var f := Vector3(dir.x, 0.0, dir.z)
	f = f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD
	var side := f.cross(Vector3.UP)
	var root := _root(origin)
	var pts := PackedVector3Array()
	var nrm := PackedVector3Array()
	for i in 40:
		var along := randf_range(0.5, length * 0.6)
		var off := randf_range(-1.0, 1.0) * width * 1.6
		pts.append(f * along + side * off + Vector3(0.0, randf_range(0.1, 1.2), 0.0))
		nrm.append((f + side * randf_range(-0.15, 0.15)).normalized())
	var streaks := _streaks(p, _n(34), 0.5, Color(p.dust.r * 1.3, p.dust.g * 1.3, p.dust.b * 1.3, 0.45))
	streaks.emission_shape = CPUParticles3D.EMISSION_SHAPE_DIRECTED_POINTS
	streaks.emission_points = pts
	streaks.emission_normals = nrm
	streaks.initial_velocity_min = 5.0
	streaks.initial_velocity_max = 10.0
	streaks.spread = 6.0
	root.add_child(streaks)
	var dust := _emitter(_n(20), 1.2, Color(p.dust.r, p.dust.g, p.dust.b, 0.28), 0.7, false)
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_DIRECTED_POINTS
	dust.emission_points = pts
	dust.emission_normals = nrm
	dust.initial_velocity_min = 0.6
	dust.initial_velocity_max = 1.8
	dust.gravity = Vector3(0.0, 0.2, 0.0)
	dust.scale_amount_curve = _grow_curve()
	root.add_child(dust)
	_track(root, dur, "lane", {"streaks": streaks, "dust": dust})

## Energy gathers on the boss: motes spiral inward to a weapon / core / limb, a glow swells and (fire/frost)
## the air shimmers. Attach to a node (weapon, bone attachment, the boss) so it follows. size ~ effect radius.
func charge(anchor: Node3D, offset: Vector3, dur: float, th: String = "", size: float = 1.0) -> Node3D:
	if not _active() or anchor == null or not is_instance_valid(anchor):
		return null
	var p := _pal(th)
	var root := Node3D.new()
	anchor.add_child(root)
	root.position = offset
	_cull_extra()
	var gather := _emitter(_n(46), 0.7, p.a, 0.14 * clampf(size, 0.6, 2.5), true)
	gather.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	gather.emission_sphere_radius = 1.4 * size
	gather.direction = Vector3.UP
	gather.spread = 180.0
	gather.initial_velocity_min = 0.0
	gather.initial_velocity_max = 0.3
	gather.radial_accel_min = -9.0 * size
	gather.radial_accel_max = -6.0 * size
	gather.tangential_accel_min = 2.0 * size
	gather.tangential_accel_max = 4.0 * size
	gather.gravity = Vector3.ZERO
	gather.scale_amount_curve = _shrink_curve()
	root.add_child(gather)
	var haze := _emitter(_n(16), 1.0, Color(p.b.r, p.b.g, p.b.b, 0.35), 0.6 * size, true)
	haze.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	haze.emission_sphere_radius = 0.35 * size
	haze.initial_velocity_min = 0.1
	haze.initial_velocity_max = 0.5
	haze.spread = 180.0
	haze.gravity = Vector3(0.0, 0.4 * p.rise, 0.0)
	haze.scale_amount_curve = _grow_curve()
	root.add_child(haze)
	var light := _light(p.light, 4.0 * size)
	root.add_child(light)
	var shim: MeshInstance3D = null
	if heat_shimmer_enabled and p.shimmer:
		shim = _shimmer(1.6 * size)
		root.add_child(shim)
	_track(root, dur, "charge", {"gather": gather, "haze": haze, "light": light, "shim": shim, "size": size})
	return root

## Glowing air currents wrapping a weapon edge / claw / cutlass: a thin swirl that brightens into a glint.
func edge_glint(anchor: Node3D, offset: Vector3, dur: float, th: String = "", length: float = 1.2) -> Node3D:
	if not _active() or anchor == null or not is_instance_valid(anchor):
		return null
	var p := _pal(th)
	var root := Node3D.new()
	anchor.add_child(root)
	root.position = offset
	_cull_extra()
	var curl := _streaks(p, _n(24), 0.35, Color(p.a.r * 0.6, p.a.g * 0.6, p.a.b * 0.6, 0.8))
	curl.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	curl.emission_box_extents = Vector3(0.12, length * 0.5, 0.12)
	curl.direction = Vector3.UP
	curl.spread = 180.0
	curl.initial_velocity_min = 0.3
	curl.initial_velocity_max = 0.8
	curl.tangential_accel_min = 3.0
	curl.tangential_accel_max = 6.0
	curl.orbit_velocity_min = 0.6
	curl.orbit_velocity_max = 1.2
	curl.gravity = Vector3.ZERO
	root.add_child(curl)
	var star := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.9, 0.9)
	star.mesh = qm
	star.material_override = _glow_mat(p.a, true)
	star.scale = Vector3.ONE * 0.01
	star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(star)
	_track(root, dur, "glint", {"curl": curl, "star": star})
	return root

## Wings / thrusters / a howl push air upward: a rising column of dust, ash or snow with a slow spiral.
func updraft(at: Vector3, radius: float, dur: float, th: String = "") -> void:
	if not _active():
		return
	var p := _pal(th)
	var root := _root(at)
	var col := _emitter(_n(36), 1.6, Color(p.dust.r, p.dust.g, p.dust.b, 0.32), 0.75, false)
	col.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	col.emission_ring_axis = Vector3.UP
	col.emission_ring_radius = radius
	col.emission_ring_inner_radius = radius * 0.3
	col.emission_ring_height = 0.2
	col.direction = Vector3.UP
	col.spread = 12.0
	col.initial_velocity_min = 3.0
	col.initial_velocity_max = 6.0
	col.tangential_accel_min = 1.5
	col.tangential_accel_max = 3.0
	col.radial_accel_min = -1.5
	col.radial_accel_max = -0.5
	col.gravity = Vector3(0.0, 1.0, 0.0)
	col.scale_amount_curve = _grow_curve()
	root.add_child(col)
	var motes := _debris(p, _n(22), 1.4)
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	motes.emission_ring_axis = Vector3.UP
	motes.emission_ring_radius = radius * 0.9
	motes.emission_ring_inner_radius = 0.0
	motes.emission_ring_height = 0.3
	motes.direction = Vector3.UP
	motes.spread = 20.0
	motes.initial_velocity_min = 4.0
	motes.initial_velocity_max = 8.0
	motes.gravity = Vector3(0.0, 0.5, 0.0)
	root.add_child(motes)
	_track(root, dur, "updraft", {"col": col, "motes": motes})

## Rubble, grit and dust sifting down from above (ceilings shaking, a body falling from the sky).
func falling_debris(at: Vector3, radius: float, height: float, dur: float, th: String = "") -> void:
	if not _active():
		return
	var p := _pal(th)
	var c := _vague(at, radius)
	var root := _root(Vector3(c.x, at.y + height, c.z))
	var dust := _emitter(_n(32), 2.2, Color(p.dust.r, p.dust.g, p.dust.b, 0.28), 0.85, false)
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(radius, 0.3, radius)
	dust.direction = Vector3.DOWN
	dust.spread = 10.0
	dust.initial_velocity_min = 0.5
	dust.initial_velocity_max = 1.5
	dust.gravity = Vector3(0.0, -1.6, 0.0)
	dust.scale_amount_curve = _grow_curve()
	root.add_child(dust)
	var rocks := _debris({"a": p.a, "b": p.b, "dust": p.dust, "debris": "pebble"}, _n(24), 1.8)
	rocks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rocks.emission_box_extents = Vector3(radius * 0.8, 0.2, radius * 0.8)
	rocks.direction = Vector3.DOWN
	rocks.spread = 5.0
	rocks.initial_velocity_min = 0.0
	rocks.initial_velocity_max = 1.0
	rocks.gravity = Vector3(0.0, -9.8, 0.0)
	root.add_child(rocks)
	_track(root, dur, "debris", {"dust": dust, "rocks": rocks, "shake": true})

## Heavy air pressure building under something about to land from above: grit pressed flat and blown outward,
## a dark pressure haze and a low thrum. at = rough area (blurred).
func air_pressure(at: Vector3, radius: float, dur: float, th: String = "") -> void:
	if not _active():
		return
	var p := _pal(th)
	var c := _vague(at, radius)
	var root := _root(Vector3(c.x, at.y + 0.05, c.z))
	var blow := _emitter(_n(36), 0.9, Color(p.dust.r, p.dust.g, p.dust.b, 0.32), 0.65, false)
	blow.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	blow.emission_ring_axis = Vector3.UP
	blow.emission_ring_radius = radius * 0.6
	blow.emission_ring_inner_radius = 0.0
	blow.emission_ring_height = 0.1
	blow.direction = Vector3(1.0, 0.05, 0.0)
	blow.spread = 180.0
	blow.flatness = 0.95
	blow.initial_velocity_min = 2.0
	blow.initial_velocity_max = 5.0
	blow.radial_accel_min = 2.0
	blow.radial_accel_max = 5.0
	blow.gravity = Vector3.ZERO
	blow.scale_amount_curve = _grow_curve()
	root.add_child(blow)
	var down := _streaks(p, _n(30), 0.8, Color(p.dust.r * 1.5, p.dust.g * 1.5, p.dust.b * 1.5, 0.4))
	down.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	down.emission_box_extents = Vector3(radius * 0.8, 0.2, radius * 0.8)
	down.position = Vector3(0.0, 6.0, 0.0)
	down.direction = Vector3.DOWN
	down.spread = 6.0
	down.initial_velocity_min = 4.0
	down.initial_velocity_max = 7.0
	down.gravity = Vector3.ZERO
	root.add_child(down)
	_track(root, dur, "pressure", {"blow": blow, "down": down, "shake": true})

## Sharp spinning lock-on flare + orbiting sparks on a visor, muzzle, weapon tip or chest core (no floor geometry).
func halo_flare(anchor: Node3D, offset: Vector3, dur: float, th: String = "", size: float = 1.0, spin_speed: float = 7.5) -> Node3D:
	if not _active() or anchor == null or not is_instance_valid(anchor):
		return null
	var p := _pal(th)
	var root := Node3D.new()
	anchor.add_child(root)
	root.position = offset
	_cull_extra()
	var star_a := MeshInstance3D.new()
	var qm_a := QuadMesh.new()
	qm_a.size = Vector2(1.45 * size, 0.22 * size)
	star_a.mesh = qm_a
	star_a.material_override = _glow_mat(p.a, true)
	star_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(star_a)
	var star_b := MeshInstance3D.new()
	var qm_b := QuadMesh.new()
	qm_b.size = Vector2(0.22 * size, 1.45 * size)
	star_b.mesh = qm_b
	star_b.material_override = _glow_mat(p.b, true)
	star_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(star_b)
	var ring := _emitter(_n(22), 0.45, p.a, 0.12 * clampf(size, 0.5, 2.4), true)
	ring.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	ring.emission_ring_axis = Vector3.FORWARD
	ring.emission_ring_radius = 0.55 * size
	ring.emission_ring_inner_radius = 0.42 * size
	ring.emission_ring_height = 0.05
	ring.orbit_velocity_min = 0.8
	ring.orbit_velocity_max = 1.5
	ring.gravity = Vector3.ZERO
	root.add_child(ring)
	var light := _light(p.light, 3.6 * size)
	root.add_child(light)
	_track(root, dur, "halo", {"sa": star_a, "sb": star_b, "light": light, "spin": spin_speed, "size": size})
	return root

## Wide inward-spiraling wind streaks + motes sucked into a mouth, chest or palm (roar/breath/vacuum/grab/nova tell).
func vortex_pull(anchor: Node3D, offset: Vector3, dur: float, th: String = "", radius: float = 2.2) -> Node3D:
	if not _active() or anchor == null or not is_instance_valid(anchor):
		return null
	var p := _pal(th)
	var root := Node3D.new()
	anchor.add_child(root)
	root.position = offset
	_cull_extra()
	var pull := _streaks(p, _n(34), 0.55, Color(p.a.r * 0.75, p.a.g * 0.75, p.a.b * 0.75, 0.75))
	pull.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	pull.emission_sphere_radius = radius
	pull.initial_velocity_min = 0.1
	pull.initial_velocity_max = 0.4
	pull.radial_accel_min = -14.0 * clampf(radius * 0.5, 0.6, 2.5)
	pull.radial_accel_max = -9.0 * clampf(radius * 0.5, 0.6, 2.5)
	pull.tangential_accel_min = 3.5
	pull.tangential_accel_max = 6.5
	pull.gravity = Vector3.ZERO
	root.add_child(pull)
	var core := _emitter(_n(18), 0.6, p.b, 0.45 * clampf(radius * 0.45, 0.5, 2.0), true)
	core.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	core.emission_sphere_radius = 0.25 * radius
	core.gravity = Vector3.ZERO
	core.scale_amount_curve = _grow_curve()
	root.add_child(core)
	var light := _light(p.light, radius * 2.2)
	root.add_child(light)
	_track(root, dur, "vortex", {"pull": pull, "light": light})
	return root

## Directional crackling sparks & vapor jetting along a cocked limb, claw or blade in the plane of the upcoming strike.
func limb_arc_sparks(anchor: Node3D, offset: Vector3, jet_dir: Vector3, dur: float, th: String = "", span: float = 1.1) -> Node3D:
	if not _active() or anchor == null or not is_instance_valid(anchor):
		return null
	var p := _pal(th)
	var root := Node3D.new()
	anchor.add_child(root)
	root.position = offset
	_cull_extra()
	var jd := jet_dir.normalized() if jet_dir.length_squared() > 0.001 else Vector3.UP
	var sparks := _debris(p, _n(26), 0.5)
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	sparks.emission_box_extents = Vector3(0.16, span * 0.45, 0.16)
	sparks.direction = jd
	sparks.spread = 28.0
	sparks.initial_velocity_min = 1.8
	sparks.initial_velocity_max = 4.2
	sparks.gravity = Vector3(0.0, -3.5 + p.rise, 0.0)
	root.add_child(sparks)
	var trail := _streaks(p, _n(20), 0.35, Color(p.a.r * 0.7, p.a.g * 0.7, p.a.b * 0.7, 0.7))
	trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	trail.emission_box_extents = Vector3(0.14, span * 0.45, 0.14)
	trail.direction = jd
	trail.spread = 16.0
	trail.initial_velocity_min = 2.5
	trail.initial_velocity_max = 5.5
	root.add_child(trail)
	var light := _light(p.light, 2.8 * clampf(span, 0.6, 2.2))
	root.add_child(light)
	_track(root, dur, "limb", {"sparks": sparks, "light": light})
	return root

## Multi-beat silhouette pulse on the boss body (2 quick beats = fast combo, 3-4 accelerating beats = heavy slam/leap).
func body_aura_pulse(anchor: Node3D, height: float, dur: float, th: String = "", beats: int = 3) -> Node3D:
	if not _active() or anchor == null or not is_instance_valid(anchor):
		return null
	var p := _pal(th)
	var root := Node3D.new()
	anchor.add_child(root)
	root.position = Vector3(0.0, height * 0.5, 0.0)
	_cull_extra()
	var aura := _emitter(_n(28), 0.65, Color(p.a.r, p.a.g, p.a.b, 0.55), clampf(height * 0.28, 0.35, 1.4), true)
	aura.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	aura.emission_box_extents = Vector3(height * 0.22, height * 0.42, height * 0.22)
	aura.direction = Vector3.UP
	aura.spread = 35.0
	aura.initial_velocity_min = 0.6
	aura.initial_velocity_max = 1.8
	aura.gravity = Vector3(0.0, 0.8 * p.rise, 0.0)
	aura.scale_amount_curve = _grow_curve()
	root.add_child(aura)
	var light := _light(p.light, maxf(height * 2.2, 3.5))
	root.add_child(light)
	_track(root, dur, "pulse", {"aura": aura, "light": light, "beats": maxi(beats, 1)})
	return root

## Distinct procedural 3D wind-up audio tell (cached per preset, skipped in headless mode).
## Presets: "whine_rise", "metallic_scrape", "hydraulic_hiss", "sub_rumble", "feral_snarl", "bellow_inhale", "frost_chime", "fuse_sizzle".
func windup_sfx(at_world: Vector3, preset: String, pitch: float = 1.0, db: float = -5.0) -> void:
	if not _active() or DisplayServer.get_name() == "headless":
		return
	if _sfx_voices.is_empty():
		for k in 3:
			var ap := AudioStreamPlayer3D.new()
			ap.unit_size = 14.0
			ap.max_db = 2.0
			ap.bus = &"SFX" if AudioServer.get_bus_index("SFX") >= 0 else &"Master"
			add_child(ap)
			_sfx_voices.append(ap)
	if not _sfx_cache.has(preset):
		_sfx_cache[preset] = _synth_preset(preset)
	var v := _sfx_voices[_sfx_idx % _sfx_voices.size()]
	_sfx_idx += 1
	v.global_position = at_world
	v.stream = _sfx_cache[preset]
	v.pitch_scale = clampf(pitch, 0.35, 2.6)
	v.volume_db = db
	v.play()

static func _synth_preset(preset: String) -> AudioStreamWAV:
	var rate := 22050
	var dur := 0.65
	var f0 := 180.0
	var f1 := 480.0
	var noise := 0.25
	var fm_hz := 0.0
	var fm_depth := 0.0
	var harm2 := 0.25
	var harm3 := 0.0
	var curve_pow := 1.0
	match preset:
		"whine_rise":
			dur = 0.72; f0 = 240.0; f1 = 1180.0; noise = 0.08; harm2 = 0.35; curve_pow = 1.8
		"metallic_scrape":
			dur = 0.52; f0 = 680.0; f1 = 1420.0; noise = 0.45; harm2 = 0.5; harm3 = 0.4; fm_hz = 46.0; fm_depth = 0.22
		"hydraulic_hiss":
			dur = 0.55; f0 = 520.0; f1 = 160.0; noise = 1.35; harm2 = 0.15; curve_pow = 0.6
		"sub_rumble":
			dur = 0.8; f0 = 58.0; f1 = 118.0; noise = 0.45; harm2 = 0.45; fm_hz = 13.0; fm_depth = 0.55
		"feral_snarl":
			dur = 0.5; f0 = 115.0; f1 = 175.0; noise = 0.55; harm2 = 0.4; harm3 = 0.25; fm_hz = 29.0; fm_depth = 0.65
		"bellow_inhale":
			dur = 0.85; f0 = 82.0; f1 = 235.0; noise = 0.75; harm2 = 0.35; harm3 = 0.2; fm_hz = 9.0; fm_depth = 0.35
		"frost_chime":
			dur = 0.6; f0 = 1050.0; f1 = 1760.0; noise = 0.18; harm2 = 0.45; harm3 = 0.5; fm_hz = 22.0; fm_depth = 0.18
		"fuse_sizzle":
			dur = 0.58; f0 = 820.0; f1 = 620.0; noise = 1.5; harm2 = 0.2; fm_hz = 64.0; fm_depth = 0.8
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph := 0.0
	var lp := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = preset.hash()
	for i in n:
		var u := float(i) / float(n)
		var f := lerpf(f0, f1, pow(u, curve_pow))
		ph += TAU * f / float(rate)
		var env := minf(u * 10.0, 1.0) * pow(1.0 - u, 0.55)
		lp = lerpf(lp, rng.randf_range(-0.5, 0.5), 0.28)
		var mod := 1.0 - fm_depth * 0.5 * (1.0 + sin(TAU * fm_hz * float(i) / float(rate))) if fm_hz > 0.0 else 1.0
		var sig := (sin(ph) * 0.52 + sin(ph * 2.01) * harm2 + sin(ph * 3.47) * harm3) * mod + lp * noise
		data.encode_s16(i * 2, int(clampf(tanh(sig * 1.25) * env, -1.0, 1.0) * 28000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

## Cancels every live telegraph (boss died, a cutscene started).
func stop_all() -> void:
	for e: Dictionary in _live:
		if is_instance_valid(e.root):
			(e.root as Node).queue_free()
	_live.clear()
	_restore_cam()

## Stops one effect returned by charge()/edge_glint() early (the attack released).
func release(root: Node3D) -> void:
	for e: Dictionary in _live:
		if e.root == root:
			e.t = maxf(e.t, e.dur)

# ======================================================================== update

func _process(delta: float) -> void:
	var shake := 0.0
	for i in range(_live.size() - 1, -1, -1):
		var e: Dictionary = _live[i]
		if not is_instance_valid(e.root):
			_live.remove_at(i)
			continue
		e.t += delta
		var u := clampf(e.t / maxf(e.dur, 0.01), 0.0, 1.0)
		var ramp := u * u * (3.0 - 2.0 * u) # builds toward the strike
		var I := telegraph_effect_intensity
		match e.kind:
			"tremor":
				(e.mat as ShaderMaterial).set_shader_parameter("strength", ramp * clampf(I, 0.0, 1.5) if u < 1.0 else 0.0)
				(e.mat as ShaderMaterial).set_shader_parameter("t", e.t)
				(e.grit as CPUParticles3D).speed_scale = 0.4 + 1.4 * ramp
				(e.motes as CPUParticles3D).speed_scale = 0.3 + 1.6 * ramp
				(e.light as OmniLight3D).light_energy = (0.3 + 1.6 * ramp) * I * (0.8 + 0.2 * sin(e.t * 37.0))
				shake = maxf(shake, ramp)
			"charge":
				(e.gather as CPUParticles3D).speed_scale = 0.6 + 1.2 * ramp
				(e.light as OmniLight3D).light_energy = (0.4 + 3.2 * ramp) * I * (0.85 + 0.15 * sin(e.t * 25.0))
				if e.shim != null and is_instance_valid(e.shim):
					((e.shim as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("strength", ramp * I)
					((e.shim as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("t", e.t)
				(e.root as Node3D).scale = Vector3.ONE * (0.85 + 0.3 * ramp)
			"glint":
				var s: float = 0.01 if u < 0.7 else sin(clampf((u - 0.7) / 0.3, 0.0, 1.0) * PI) * 1.2 * I
				(e.star as Node3D).scale = Vector3.ONE * maxf(s, 0.01)
				(e.star as Node3D).rotation.z = e.t * 4.0
			"debris", "pressure":
				if e.get("shake", false):
					shake = maxf(shake, ramp * 0.7)
			"halo":
				var sp: float = float(e.get("spin", 7.5))
				var sz: float = (0.35 + 0.95 * ramp) * I
				(e.sa as Node3D).rotation.z = e.t * sp
				(e.sb as Node3D).rotation.z = e.t * sp
				(e.sa as Node3D).scale = Vector3.ONE * maxf(sz, 0.02)
				(e.sb as Node3D).scale = Vector3.ONE * maxf(sz, 0.02)
				(e.light as OmniLight3D).light_energy = (0.5 + 2.8 * ramp) * I
			"vortex":
				(e.pull as CPUParticles3D).speed_scale = 0.7 + 1.5 * ramp
				(e.light as OmniLight3D).light_energy = (0.4 + 3.0 * ramp) * I * (0.85 + 0.15 * sin(e.t * 22.0))
			"limb":
				(e.sparks as CPUParticles3D).speed_scale = 0.6 + 1.4 * ramp
				(e.light as OmniLight3D).light_energy = (0.4 + 2.4 * ramp) * I
			"pulse":
				var b_cnt := float(e.get("beats", 3))
				var beat := 0.5 + 0.5 * sin(u * u * b_cnt * TAU)
				(e.aura as CPUParticles3D).speed_scale = 0.6 + 1.4 * beat
				(e.light as OmniLight3D).light_energy = (0.35 + 3.1 * beat * (0.45 + 0.55 * ramp)) * I
		if e.t >= e.dur and not e.get("ending", false):
			_finish(e)
		if e.get("ending", false) and e.t >= e.dur + e.get("tail", 1.2):
			(e.root as Node).queue_free()
			_live.remove_at(i)
	_apply_shake(shake)

func _finish(e: Dictionary) -> void:
	e.ending = true
	var tail := 0.2
	for n in (e.root as Node).get_children():
		if n is CPUParticles3D:
			(n as CPUParticles3D).emitting = false
			tail = maxf(tail, (n as CPUParticles3D).lifetime)
		elif n is OmniLight3D:
			var tw := (n as Node).create_tween()
			tw.tween_property(n, "light_energy", 0.0, 0.15)
		elif n is MeshInstance3D:
			(n as Node3D).visible = false
	e.tail = tail + 0.1

func _apply_shake(amount: float) -> void:
	if not camera_tremor_enabled or amount <= 0.001:
		_restore_cam()
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	if not _cam_shaking or cam != _cam:
		_restore_cam()
		_cam = cam
		_cam_base = Vector2(cam.h_offset, cam.v_offset)
		_cam_shaking = true
	var a := camera_tremor_strength * amount * telegraph_effect_intensity
	cam.h_offset = _cam_base.x + randf_range(-a, a)
	cam.v_offset = _cam_base.y + randf_range(-a, a)

func _restore_cam() -> void:
	if _cam_shaking and is_instance_valid(_cam):
		_cam.h_offset = _cam_base.x
		_cam.v_offset = _cam_base.y
	_cam_shaking = false

func _exit_tree() -> void:
	_restore_cam()

# ======================================================================== builders

func _root(at: Vector3) -> Node3D:
	_cull_extra()
	var r := Node3D.new()
	var host: Node = get_parent().get_parent() if get_parent() != null and get_parent().get_parent() != null else get_parent()
	if host == null:
		host = self
	host.add_child(r)
	r.global_position = at
	return r

func _cull_extra() -> void:
	while _live.size() >= max_live_effects and not _live.is_empty():
		var old: Dictionary = _live.pop_front()
		if is_instance_valid(old.root):
			(old.root as Node).queue_free()

func _track(root: Node3D, dur: float, kind: String, data: Dictionary) -> void:
	data.root = root
	data.t = 0.0
	data.dur = maxf(dur, 0.05)
	data.kind = kind
	_live.append(data)

func _vague(at: Vector3, radius: float) -> Vector3:
	var a := randf() * TAU
	var d := radius * position_vagueness * sqrt(randf())
	return at + Vector3(cos(a) * d, 0.0, sin(a) * d)

func _radial_tex(w: int, h: int) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = w
	t.height = h
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0) if h > w else Vector2(1.0, 0.5)
	return t

func _glow_mat(col: Color, additive: bool, tex: Texture2D = null) -> StandardMaterial3D:
	var key := "%s|%s|%s" % [col, additive, tex]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES if tex != _streak_tex else BaseMaterial3D.BILLBOARD_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	m.albedo_texture = tex if tex != null else _soft_tex
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.disable_receive_shadows = true
	_mats[key] = m
	return m

func _fade_ramp(col: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(col.r, col.g, col.b, 0.0))
	g.set_color(1, Color(col.r, col.g, col.b, 0.0))
	g.add_point(0.18, Color(col.r, col.g, col.b, 1.0))
	g.add_point(0.7, Color(col.r, col.g, col.b, 0.7))
	return g

func _grow_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.4))
	c.add_point(Vector2(1.0, 1.0))
	return c

func _shrink_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 1.0))
	c.add_point(Vector2(1.0, 0.2))
	return c

func _emitter(amount: int, life: float, col: Color, size: float, additive: bool) -> CPUParticles3D:
	var e := CPUParticles3D.new()
	e.amount = amount
	e.lifetime = life
	e.randomness = 0.5
	e.local_coords = false
	e.emitting = true
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE * size
	qm.material = _glow_mat(Color(1, 1, 1, 1) if additive else Color(1, 1, 1, col.a), additive)
	e.mesh = qm
	e.color = Color(col.r, col.g, col.b, 1.0)
	e.color_ramp = _fade_ramp(Color(1, 1, 1))
	e.scale_amount_min = 0.6
	e.scale_amount_max = 1.3
	e.angle_min = 0.0
	e.angle_max = 360.0
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return e

## Long soft streaks that align to their velocity (air displacement). Two crossed quads so they read from any side.
func _streaks(p: Dictionary, amount: int, life: float, col: Color) -> CPUParticles3D:
	var e := CPUParticles3D.new()
	e.amount = amount
	e.lifetime = life
	e.randomness = 0.6
	e.local_coords = false
	e.particle_flag_align_y = true
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 2:
		var ax := Vector3(0.04, 0.0, 0.0) if k == 0 else Vector3(0.0, 0.0, 0.04)
		var up := Vector3(0.0, 0.55, 0.0)
		var v := [-ax - up, ax - up, ax + up, -ax + up]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[idx])
			st.add_vertex(v[idx])
	var mesh := st.commit()
	mesh.surface_set_material(0, _glow_mat(Color(1, 1, 1, col.a), true, _streak_tex))
	e.mesh = mesh
	e.color = Color(col.r, col.g, col.b, 1.0)
	e.color_ramp = _fade_ramp(Color(1, 1, 1))
	e.scale_amount_min = 0.6
	e.scale_amount_max = 1.4
	e.gravity = Vector3.ZERO
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return e

## Theme debris: glowing embers, tumbling frost crystals, faceted stone chips, drifting ash or sea spray.
func _debris(p: Dictionary, amount: int, life: float) -> CPUParticles3D:
	var kind: String = p.get("debris", "ember")
	var e := CPUParticles3D.new()
	e.amount = amount
	e.lifetime = life
	e.randomness = 0.5
	e.local_coords = false
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match kind:
		"crystal":
			var pm := PrismMesh.new()
			pm.size = Vector3(0.07, 0.16, 0.07)
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.8, 0.93, 1.0, 0.85)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.metallic_specular = 1.0
			m.roughness = 0.05
			m.emission_enabled = true
			m.emission = Color(0.45, 0.75, 1.0)
			m.emission_energy_multiplier = 1.4
			m.rim_enabled = true
			m.rim = 0.8
			pm.material = m
			e.mesh = pm
			e.angular_velocity_min = -360.0
			e.angular_velocity_max = 360.0
			e.particle_flag_rotate_y = true
		"pebble":
			var sm := SphereMesh.new()
			sm.radius = 0.06
			sm.height = 0.09
			sm.radial_segments = 6
			sm.rings = 3
			var m2 := StandardMaterial3D.new()
			m2.albedo_color = Color(p.dust.r * 0.9, p.dust.g * 0.9, p.dust.b * 0.9)
			m2.roughness = 0.95
			m2.emission_enabled = true
			m2.emission = Color(p.b.r, p.b.g, p.b.b) * 0.25
			sm.material = m2
			e.mesh = sm
			e.scale_amount_min = 0.5
			e.scale_amount_max = 1.8
			e.particle_flag_rotate_y = true
			e.angular_velocity_min = -200.0
			e.angular_velocity_max = 200.0
		"ash":
			var qm := QuadMesh.new()
			qm.size = Vector2(0.09, 0.09)
			qm.material = _glow_mat(Color(1, 1, 1, 0.9), false)
			e.mesh = qm
			e.color = Color(p.b.r * 0.5 + 0.05, p.b.g * 0.4 + 0.04, p.b.b * 0.5 + 0.05, 1.0)
			e.color_ramp = _fade_ramp(Color(1, 1, 1))
			e.tangential_accel_min = 0.5
			e.tangential_accel_max = 2.0
		"spray":
			var qm2 := QuadMesh.new()
			qm2.size = Vector2(0.12, 0.12)
			qm2.material = _glow_mat(Color(1, 1, 1, 0.75), false)
			e.mesh = qm2
			e.color = Color(0.85, 0.95, 1.0, 1.0)
			e.color_ramp = _fade_ramp(Color(1, 1, 1))
		_:
			var qm3 := QuadMesh.new()
			qm3.size = Vector2(0.07, 0.07)
			qm3.material = _glow_mat(Color(1, 1, 1, 1), true)
			e.mesh = qm3
			e.color = p.a
			e.color_ramp = _fade_ramp(Color(1, 1, 1))
	e.scale_amount_min = minf(e.scale_amount_min, 0.6)
	e.scale_amount_max = maxf(e.scale_amount_max, 1.2)
	return e

func _light(col: Color, rng: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 0.0
	l.omni_range = rng
	l.shadow_enabled = false
	return l

func _shimmer(size: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE * size
	mi.mesh = qm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := ShaderMaterial.new()
	sm.shader = _get_shimmer_shader()
	sm.set_shader_parameter("strength", 0.0)
	mi.material_override = sm
	return mi

static func _get_ripple_shader() -> Shader:
	if _ripple_shader != null:
		return _ripple_shader
	_ripple_shader = Shader.new()
	_ripple_shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 dust_col : source_color = vec4(0.3, 0.25, 0.2, 1.0);
uniform vec4 glow_col = vec4(1.5, 0.4, 0.1, 1.0);
uniform float strength = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
vec2 hash2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) { float v = 0.0; float a = 0.5; for (int i = 0; i < 4; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; } return v; }
// distance to the nearest Voronoi cell border = jagged cracks
float cracks(vec2 p) {
	vec2 n = floor(p); vec2 f = fract(p);
	float d1 = 8.0; float d2 = 8.0;
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 g = vec2(float(i), float(j));
		vec2 o = hash2(n + g);
		float d = length(g + o - f);
		if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
	}
	return d2 - d1;
}
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float n = fbm(uv * 2.5 + seed);
	float r = length(uv) + (n - 0.5) * 0.45;
	// broken ripples: rings torn apart by noise so they never read as a clean circle
	float rip = pow(0.5 + 0.5 * sin(r * 20.0 - t * 8.0), 5.0);
	rip *= smoothstep(0.35, 0.75, fbm(uv * 4.0 - seed + vec2(t * 0.3)));
	// cracks creep outward as the tremor builds
	vec2 w = uv * 3.2 + vec2(seed) + (vec2(fbm(uv * 3.0 + 7.0), fbm(uv * 3.0 - 3.0)) - 0.5) * 0.6;
	float c = 1.0 - smoothstep(0.0, 0.07, cracks(w));
	c *= smoothstep(strength * 0.95 + 0.05, strength * 0.45, r);
	c *= smoothstep(0.25, 0.55, noise(uv * 6.0 + seed));
	float edge = smoothstep(0.95, 0.35, r);
	float a = (rip * 0.32 + c * 0.75) * edge * strength;
	float pulse = 0.65 + 0.35 * sin(t * 14.0 + n * 6.0);
	ALBEDO = mix(dust_col.rgb, glow_col.rgb * pulse, c * 0.8);
	ALPHA = clamp(a, 0.0, 1.0);
}
"""
	return _ripple_shader

static func _get_shimmer_shader() -> Shader:
	if _shimmer_shader != null:
		return _shimmer_shader
	_shimmer_shader = Shader.new()
	_shimmer_shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength = 0.0;
uniform float t = 0.0;
void vertex() {
	// camera-facing quad that keeps the node's scale
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float m = smoothstep(1.0, 0.15, length(uv));
	vec2 off = vec2(sin(uv.y * 17.0 + t * 9.0) + sin(uv.y * 5.0 - t * 4.0), cos(uv.x * 13.0 - t * 7.0)) * 0.005 * strength * m;
	ALBEDO = textureLod(screen_tex, SCREEN_UV + off, 0.0).rgb;
	ALPHA = m * clamp(strength, 0.0, 1.0);
}
"""
	return _shimmer_shader
