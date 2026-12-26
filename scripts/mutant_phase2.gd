extends Node3D
## The Mutant, phase 2 (Dec 21). A child node of lost_city_car_1.
##
## The lit street lamp nearest him stands here as its own node (the street builder leaves it out when the phase is on). At half
## health mutant_boss.gd bounds over to it, tears it out of the pavement and fights on with it: longer reach, harder blows, no
## grab while his hand is full. This script stages that as a short cutscene, keeps the lamp post in his fist, and floods the
## street from the broken main under the lamp: the water spreads out over the road, and the lamp's live cable shocks it in
## pulses. Each pulse is warned by arcs crawling over the water; be out of it or off the ground when it goes.
##
## Every number is an export of lost_city_car_1.gd (group "Mutant Phase 2"), pushed here by name.

const PlayerHealth := preload("res://scripts/player_health.gd")
const Kit := preload("res://scripts/lost_city_meshes.gd")
const Props := preload("res://scripts/lost_city_props.gd")
const MixamoModel := preload("res://scripts/mixamo_model.gd")
const TUNABLES := ["flood_radius", "flood_grow_time", "flood_offset", "shock_first_delay", "shock_interval", "shock_warning_time",
	"shock_duration", "shock_damage", "lamp_grip_rotation_degrees", "lamp_grip_offset", "held_lamp_height", "held_lamp_scale", "held_lamp_spark_energy", "phase2_bar_height"]
const CYAN := Color(0.3, 0.95, 1.0)
const WATER_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;
uniform float fill = 0.0;    // how far the water has spread (0..1 of the disc)
uniform float charge = 0.0;  // arcs crawling over it before a pulse
uniform float flash = 0.0;   // the pulse itself
uniform float seed = 0.0;
vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}
// Distance to the nearest cell border: thin bright lines that wander as the cell points drift.
float cell_edge(vec2 x, float t) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	vec2 mg = vec2(0.0);
	vec2 mr = vec2(0.0);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash2(n + g + seed);
			o = 0.5 + 0.5 * sin(t + 6.2831 * o);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < md) { md = d; mr = r; mg = g; }
		}
	}
	md = 8.0;
	for (int j = -2; j <= 2; j++) {
		for (int i = -2; i <= 2; i++) {
			vec2 g = mg + vec2(float(i), float(j));
			vec2 o = hash2(n + g + seed);
			o = 0.5 + 0.5 * sin(t + 6.2831 * o);
			vec2 r = g + o - f;
			if (dot(mr - r, mr - r) > 0.00001) {
				md = min(md, dot(0.5 * (mr + r), normalize(r - mr)));
			}
		}
	}
	return md;
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	// A ragged shoreline that creeps outward.
	float shore = fill * (0.86 + 0.07 * sin(ang * 5.0 + seed) + 0.05 * sin(ang * 11.0 - seed * 2.0) + 0.02 * sin(ang * 23.0));
	float body = smoothstep(shore, shore - 0.1, r);
	float rings = sin(r * 46.0 - TIME * 2.6) * 0.5 + 0.5;
	float rings2 = sin(length(p - vec2(0.3, -0.2)) * 60.0 - TIME * 3.4) * 0.5 + 0.5;
	ALBEDO = mix(vec3(0.012, 0.022, 0.026), vec3(0.05, 0.085, 0.095), rings * 0.35 + rings2 * 0.2);
	ROUGHNESS = 0.04 + 0.1 * rings2;
	METALLIC = 0.35;
	SPECULAR = 0.9;
	NORMAL_MAP = normalize(vec3(0.5 + (rings - 0.5) * 0.16, 0.5 + (rings2 - 0.5) * 0.16, 1.0));
	float e = cell_edge(p * 5.5, TIME * 2.2);
	float web = smoothstep(0.07, 0.0, e);
	float crawl = web * smoothstep(0.0, 0.25, charge) * (0.55 + 0.45 * sin(TIME * 37.0 + r * 20.0));
	EMISSION = vec3(0.3, 0.95, 1.0) * (crawl * charge * 3.2 + flash * (1.6 + web * 5.0));
	ALPHA = body * (0.8 + 0.2 * flash);
}
"""

var flood_radius: float = 7.0
var flood_grow_time: float = 7.0
var flood_offset: Vector3 = Vector3(3.2, 0.0, 0.0)
var shock_first_delay: float = 4.0
var shock_interval: float = 5.0
var shock_warning_time: float = 1.3
var shock_duration: float = 0.5
var shock_damage: float = 0.12
var lamp_grip_rotation_degrees: Vector3 = Vector3(0.0, 0.0, 90.0)
var lamp_grip_offset: Vector3 = Vector3(0.0, 0.0, 0.0)
var held_lamp_height: float = 4.6
## Size of the post in his hands (1 = the street lamp's real size). Bigger reads better against his bulk.
var held_lamp_scale: float = 1.7
## Brightness of the shorting lamp head while he swings it. 0 = dead lamp.
var held_lamp_spark_energy: float = 3.2
var phase2_bar_height: float = 86.0

var car: Node3D
var boss: Node3D
var player: CharacterBody3D
var city: Node3D
var mats: Dictionary = {}
var lamp: Dictionary = {} # builder.boss_lamp: pos, yaw, light (city-local)
var active: bool = false

var _scale: float = 1.0
var _time: float = 0.0
var _rng := RandomNumberGenerator.new()
var _standing: Node3D
var _lamp_light: SpotLight3D
var _held: Node3D
var _held_on: bool = false
var _held_glow: OmniLight3D
var _skel: Skeleton3D
var _hand: int = -1
var _pool: MeshInstance3D
var _pool_mat: ShaderMaterial
var _pool_at := Vector3.ZERO # world centre of the water
var _fill: float = 0.0
var _flooding: bool = false
var _pulse_t: float = 0.0
var _pulse_state: int = 0 # 0 waiting, 1 warning, 2 live
var _shocked: bool = false
var _cable_tip := Vector3.ZERO
var _cable_sparks: CPUParticles3D
var _cable_light: OmniLight3D
var _pool_light: OmniLight3D
var _bolts: MeshInstance3D
var _fight_over: bool = false
# cutscene
var _layer: CanvasLayer
var _bar_top: ColorRect
var _bar_bottom: ColorRect
var _cam: Camera3D
var _cam_cut: bool = false
var _want: Transform3D
var _want_fov: float = 55.0
var _cam_shake: float = 0.0
var _ct: float = 0.0
var _snd: Dictionary = {}
var _voices: Array[AudioStreamPlayer3D] = []
var _gush: AudioStreamPlayer3D

func setup(car_node: Node3D, boss_node: Node3D, player_node: CharacterBody3D, city_node: Node3D, city_mats: Dictionary, lamp_row: Dictionary) -> void:
	car = car_node
	boss = boss_node
	player = player_node
	city = city_node
	mats = city_mats
	lamp = lamp_row

func _ready() -> void:
	if car == null or boss == null or city == null or lamp.is_empty():
		return
	_rng.seed = 5512
	_scale = city.scale.x
	_build_standing_lamp()
	_build_picture()
	_make_sounds()
	var foot := _lamp_world()
	boss.set("lamp_at", foot)
	boss.set("lamp_stand", foot + Vector3(0.78 * float(boss.get("boss_scale")), 0.0, 0.0))
	boss.set("lamp_phase_enabled", true)
	boss.connect("phase2_started", _on_phase2_started)
	boss.connect("lamp_ripped", _on_lamp_ripped)
	boss.connect("phase2_finished", _on_phase2_finished)
	boss.connect("defeated", _on_boss_defeated)
	boss.connect("impact", func(strength: float, _seconds: float) -> void: _cam_shake = maxf(_cam_shake, strength * 3.0))

func _lamp_world() -> Vector3:
	return city.global_transform * (lamp["pos"] as Vector3)

# ---------------------------------------------------------------- the lamp

func _mesh(kit: Kit, area_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = kit.commit(area_name, mats)
	return mi

## The street lamp as it stood in the baked street: same model, its own light and collision, so it can come out.
func _build_standing_lamp() -> void:
	_standing = Node3D.new()
	_standing.name = "BossLamp"
	_standing.position = lamp["pos"]
	_standing.rotation.y = float(lamp.get("yaw", 0.0))
	city.add_child(_standing)
	var kit := Kit.new(8817)
	var props := Props.new(kit)
	kit.area("boss_lamp")
	props.lamp(true, 6.2, 2.3, false)
	_standing.add_child(_mesh(kit, "boss_lamp"))
	var body := StaticBody3D.new()
	body.name = "Solid"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.36, 3.0, 0.36)
	shape.shape = box
	shape.position = Vector3(0.0, 1.5, 0.0)
	body.add_child(shape)
	_standing.add_child(body)
	_lamp_light = SpotLight3D.new()
	_lamp_light.light_color = Color(1.0, 0.74, 0.42)
	_lamp_light.light_energy = 7.0
	_lamp_light.spot_range = 9.5
	_lamp_light.spot_angle = 52.0
	_lamp_light.spot_attenuation = 0.8
	_lamp_light.position = lamp["light"]
	_lamp_light.rotation_degrees.x = -90.0
	_lamp_light.distance_fade_enabled = true
	_lamp_light.distance_fade_begin = 60.0
	city.add_child(_lamp_light)

## The lamp post as he carries it: the post snapped short above the arm, the head hanging dead, and the lump of footing and
## rebar that came up with it. Its origin is where his fist closes, a metre above the foot.
func _build_held_lamp() -> Node3D:
	var node := Node3D.new()
	node.name = "MutantLampPost"
	var kit := Kit.new(8818)
	var props := Props.new(kit)
	var grip := 1.05
	kit.area("held")
	kit.at(Vector3(0.0, -grip, 0.0))
	props.lamp(false, held_lamp_height, 1.5, true)
	# The footing that came out with it: broken concrete round the base plate, rebar sticking out, a tail of cable.
	kit.use("concrete", Color(0.72, 0.7, 0.66))
	for i in 7:
		var a := TAU * float(i) / 7.0 + _rng.randf_range(-0.3, 0.3)
		kit.rock(Vector3(cos(a) * _rng.randf_range(0.1, 0.26), -_rng.randf_range(0.02, 0.3), sin(a) * _rng.randf_range(0.1, 0.26)), Vector3(_rng.randf_range(0.2, 0.38), _rng.randf_range(0.18, 0.34), _rng.randf_range(0.2, 0.36)))
	kit.use("rustmetal", Color(0.4, 0.26, 0.2, 0.9))
	for i in 5:
		var a := _rng.randf() * TAU
		kit.rebar_rod(Vector3(cos(a) * 0.12, -0.1, sin(a) * 0.12), Vector3(cos(a) * 0.6, -1.0, sin(a) * 0.6).normalized(), _rng.randf_range(0.35, 0.7), 0.3)
	kit.cable(Vector3(0.05, -0.05, 0.0), Vector3(0.5, -0.9, 0.3), 0.25, 0.03, 8)
	kit.cable(Vector3(-0.04, -0.05, 0.05), Vector3(-0.35, -0.7, -0.4), 0.2, 0.025, 8)
	kit.pop()
	node.add_child(_mesh(kit, "held"))
	# The head still shorts on whatever charge is left in it: a stuttering glow and a spit of sparks at the lantern.
	var head := Vector3(1.35, held_lamp_height - grip - 0.25, 0.0)
	_held_glow = OmniLight3D.new()
	_held_glow.position = head + Vector3(0.0, -0.25, 0.0)
	_held_glow.light_color = Color(0.55, 0.92, 1.0)
	_held_glow.light_energy = held_lamp_spark_energy
	_held_glow.omni_range = 5.0
	_held_glow.shadow_enabled = false
	node.add_child(_held_glow)
	var sp := CPUParticles3D.new()
	sp.position = head
	sp.amount = 22
	sp.lifetime = 0.45
	sp.explosiveness = 0.6
	sp.local_coords = false
	sp.direction = Vector3(0, -1, 0)
	sp.spread = 80.0
	sp.initial_velocity_min = 1.0
	sp.initial_velocity_max = 4.5
	sp.gravity = Vector3(0, -9.0, 0)
	sp.scale_amount_min = 0.5
	sp.scale_amount_max = 1.0
	var sm := BoxMesh.new()
	sm.size = Vector3(0.035, 0.035, 0.16)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(0.7, 0.97, 1.0)
	smat.emission_enabled = true
	smat.emission = Color(0.6, 0.95, 1.0)
	smat.emission_energy_multiplier = 3.0
	sm.material = smat
	sp.mesh = sm
	sp.emitting = held_lamp_spark_energy > 0.0
	node.add_child(sp)
	return node

## What is left in the pavement: the torn collar of the post, the hole, and the live cable arcing over the water.
func _build_stump() -> void:
	var node := Node3D.new()
	node.name = "LampStump"
	node.position = lamp["pos"]
	city.add_child(node)
	var kit := Kit.new(8819)
	kit.area("stump")
	kit.use("rustmetal", Color(0.3, 0.28, 0.26, 0.8))
	# Torn sheet-metal teeth round the hole where the base plate sheared.
	for i in 9:
		var a := TAU * float(i) / 9.0
		var out := Vector3(cos(a), 0.0, sin(a))
		var h := _rng.randf_range(0.08, 0.3)
		kit.beam(out * 0.15, out * _rng.randf_range(0.16, 0.26) + Vector3(0, h, 0), 0.07, 0.012)
	kit.use("concrete", Color(0.6, 0.58, 0.55))
	for i in 10:
		var a := _rng.randf() * TAU
		var rr := _rng.randf_range(0.3, 1.1)
		kit.rock(Vector3(cos(a) * rr, 0.03, sin(a) * rr), Vector3(_rng.randf_range(0.12, 0.34), _rng.randf_range(0.07, 0.18), _rng.randf_range(0.12, 0.3)))
	for i in 5:
		var a := TAU * float(i) / 5.0 + 0.3
		kit.slab(Vector3(cos(a) * 0.55, 0.05, sin(a) * 0.55), _rng.randf_range(0.26, 0.4), _rng.randf_range(0.2, 0.3), 0.07, a, _rng.randf_range(0.2, 0.5), _rng.randf_range(-0.2, 0.2))
	# The supply cable, whipped up out of the hole and hanging over the kerb.
	var tip := Vector3(1.25, 0.42, 0.35)
	kit.cable(Vector3(0.0, -0.05, 0.0), Vector3(0.45, 0.95, 0.1), -0.25, 0.035, 8)
	kit.cable(Vector3(0.45, 0.95, 0.1), tip, 0.18, 0.035, 8)
	kit.use("neon", Color(0.5, 0.95, 1.0, 0.0))
	kit.cyl(tip + Vector3(0.0, -0.02, 0.0), 0.02, 0.07, 6)
	node.add_child(_mesh(kit, "stump"))
	_cable_tip = city.global_transform * (lamp["pos"] as Vector3 + tip)
	_cable_sparks = CPUParticles3D.new()
	_cable_sparks.amount = 34
	_cable_sparks.lifetime = 0.55
	_cable_sparks.explosiveness = 0.5
	_cable_sparks.direction = Vector3(0.3, 0.6, 0.1)
	_cable_sparks.spread = 70.0
	_cable_sparks.initial_velocity_min = 1.5
	_cable_sparks.initial_velocity_max = 5.5
	_cable_sparks.gravity = Vector3(0, -9.0, 0)
	var g := Gradient.new()
	g.set_color(0, Color(2.2, 3.4, 3.6, 1.0))
	g.set_color(1, Color(0.3, 0.9, 1.4, 0.0))
	_cable_sparks.color_ramp = g
	_cable_sparks.mesh = _dot_mesh(0.05, true)
	_cable_sparks.position = tip
	node.add_child(_cable_sparks)
	_cable_light = OmniLight3D.new()
	_cable_light.light_color = CYAN
	_cable_light.light_energy = 1.2
	_cable_light.omni_range = 5.0
	_cable_light.position = tip + Vector3(0, 0.3, 0)
	node.add_child(_cable_light)
	# The main: a column of water out of the hole, falling back as spray.
	var jet := CPUParticles3D.new()
	jet.amount = 150
	jet.lifetime = 1.25
	jet.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	jet.emission_sphere_radius = 0.12
	jet.direction = Vector3(0.12, 1.0, 0.0)
	jet.spread = 9.0
	jet.initial_velocity_min = 6.0
	jet.initial_velocity_max = 8.5
	jet.gravity = Vector3(0, -11.0, 0)
	jet.scale_amount_min = 0.7
	jet.scale_amount_max = 2.2
	var jg := Gradient.new()
	jg.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	jg.colors = PackedColorArray([Color(0.75, 0.85, 0.9, 0.75), Color(0.7, 0.8, 0.86, 0.45), Color(0.7, 0.8, 0.86, 0.0)])
	jet.color_ramp = jg
	jet.mesh = _dot_mesh(0.2, false)
	jet.position = Vector3(0, 0.1, 0)
	node.add_child(jet)
	var mist := CPUParticles3D.new()
	mist.amount = 26
	mist.lifetime = 2.6
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	mist.emission_sphere_radius = 0.9
	mist.direction = Vector3.UP
	mist.spread = 60.0
	mist.initial_velocity_min = 0.3
	mist.initial_velocity_max = 1.0
	mist.gravity = Vector3(0.3, 0.1, 0)
	mist.scale_amount_min = 5.0
	mist.scale_amount_max = 11.0
	var mg := Gradient.new()
	mg.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	mg.colors = PackedColorArray([Color(0.7, 0.8, 0.85, 0.0), Color(0.7, 0.8, 0.85, 0.12), Color(0.7, 0.8, 0.85, 0.0)])
	mist.color_ramp = mg
	mist.mesh = _dot_mesh(0.2, false)
	mist.position = Vector3(0, 1.6, 0)
	node.add_child(mist)
	if _snd.has("gush"):
		_gush = AudioStreamPlayer3D.new()
		_gush.stream = _snd["gush"]
		_gush.volume_db = -9.0
		_gush.unit_size = 9.0
		_gush.max_distance = 45.0
		node.add_child(_gush)
		_gush.play()

func _dot_mesh(size: float, add: bool) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = t
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m
	return q

func _build_pool() -> void:
	_pool_at = _lamp_world() + flood_offset * _scale
	_pool_at.y = 0.035 * _scale
	_pool = MeshInstance3D.new()
	_pool.name = "FloodWater"
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE * flood_radius * 2.0 * _scale
	pm.subdivide_width = 1
	pm.subdivide_depth = 1
	_pool.mesh = pm
	var sh := Shader.new()
	sh.code = WATER_SHADER
	_pool_mat = ShaderMaterial.new()
	_pool_mat.shader = sh
	_pool_mat.set_shader_parameter("seed", 3.7)
	_pool.material_override = _pool_mat
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pool)
	_pool.global_position = _pool_at
	_pool_light = OmniLight3D.new()
	_pool_light.light_color = CYAN
	_pool_light.light_energy = 0.0
	_pool_light.omni_range = flood_radius * 1.6 * _scale
	_pool_light.omni_attenuation = 0.8
	add_child(_pool_light)
	_pool_light.global_position = _pool_at + Vector3(0.0, 1.4, 0.0)
	_bolts = MeshInstance3D.new()
	_bolts.name = "WaterArcs"
	_bolts.mesh = ImmediateMesh.new()
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(1.6, 3.0, 3.4)
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bolts.material_override = bm
	_bolts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolts.visible = false
	add_child(_bolts)
	_bolts.global_transform = Transform3D.IDENTITY

## Forked arcs from the cable out across the water, redrawn every few frames while a pulse is live.
func _draw_bolts(count: int, width: float) -> void:
	var im := _bolts.mesh as ImmediateMesh
	im.clear_surfaces()
	var reach := flood_radius * _fill * _scale * 0.85
	if reach < 0.5:
		return
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in count:
		var a := _rng.randf() * TAU
		var to := _pool_at + Vector3(cos(a), 0.0, sin(a)) * reach * _rng.randf_range(0.45, 1.0)
		var from := Vector3(_cable_tip.x, _pool_at.y + 0.05, _cable_tip.z)
		var prev := from
		var n := 9
		for i in range(1, n + 1):
			var u := float(i) / float(n)
			var p := from.lerp(to, u)
			var side := Vector3(-(to.z - from.z), 0.0, to.x - from.x).normalized()
			p += side * _rng.randf_range(-0.55, 0.55) * sin(u * PI)
			p.y = _pool_at.y + 0.05
			var d := (p - prev).normalized()
			var w := Vector3(-d.z, 0.0, d.x) * width * (1.0 - u * 0.6)
			for v: Vector3 in [prev - w, prev + w, p + w, prev - w, p + w, p - w]:
				im.surface_add_vertex(v)
			prev = p
	im.surface_end()

# ---------------------------------------------------------------- events

func _on_phase2_started() -> void:
	if PlayerHealth.is_dead:
		return
	active = true
	_ct = 0.0
	_bars(true)
	_huds(false)
	if player != null and player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
		player.velocity = Vector3.ZERO
	var pcam := player.get("player_camera") as Camera3D if player != null else null
	if pcam == null and player != null:
		pcam = player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	_cam = Camera3D.new()
	_cam.name = "MutantPhase2Cam"
	car.add_child(_cam)
	if pcam != null:
		_cam.global_transform = pcam.global_transform
		_cam.fov = pcam.fov
	_want = _cam.global_transform
	_want_fov = _cam.fov
	_cam.make_current()

func _on_lamp_ripped() -> void:
	# The standing lamp goes dark and comes away in his fist.
	if _standing != null:
		_standing.queue_free()
		_standing = null
	if _lamp_light != null:
		var tw := create_tween()
		tw.tween_property(_lamp_light, "light_energy", 12.0, 0.05)
		tw.tween_property(_lamp_light, "light_energy", 0.0, 0.25)
		tw.tween_callback(_lamp_light.queue_free)
	_held = _build_held_lamp()
	add_child(_held)
	_held_on = true
	_skel = MixamoModel.skeleton_of(boss.get("_rig"))
	_hand = int(boss.get("_palm"))
	_place_held()
	_build_stump()
	_build_pool()
	_flooding = true
	_pulse_t = shock_first_delay
	_pulse_state = 0
	_cam_shake = 1.0
	_cam_cut = true
	_sfx("zap", _cable_tip, 0.0, 0.8)

func _on_phase2_finished() -> void:
	if not active:
		return
	active = false
	_bars(false)
	_huds(true)
	var pcam := player.get("player_camera") as Camera3D if player != null else null
	if pcam == null and player != null:
		pcam = player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if pcam != null:
		pcam.make_current()
	if _cam != null:
		_cam.queue_free()
		_cam = null
	if player != null and player.has_method("set_controls_enabled") and not PlayerHealth.is_dead and not bool(car.get("is_exiting")):
		player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")

func _on_boss_defeated(_b: Node3D) -> void:
	_fight_over = true
	if active:
		_on_phase2_finished()
	# The lamp post drops out of his hand and the cable dies.
	if _held != null and _held_on:
		_held_on = false
		var at := _held.global_position
		var lie := Transform3D((Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.FORWARD, PI * 0.5)).scaled(Vector3.ONE * held_lamp_scale), Vector3(at.x, _pool_at.y + 0.2, at.z))
		var from := _held.global_transform
		var tw := create_tween()
		tw.tween_method(func(u: float) -> void: _held.global_transform = from.interpolate_with(lie, u), 0.0, 1.0, 0.55).set_ease(Tween.EASE_IN)
	if _cable_sparks != null:
		_cable_sparks.emitting = false
	if _cable_light != null:
		create_tween().tween_property(_cable_light, "light_energy", 0.0, 1.0)
	if _pool_mat != null:
		_pool_mat.set_shader_parameter("charge", 0.0)
		_pool_mat.set_shader_parameter("flash", 0.0)
	if _bolts != null:
		_bolts.visible = false

## Keeps the lamp post in his right fist: the post runs across the palm like a club.
func _place_held() -> void:
	if _held == null or not _held_on or boss == null or not is_instance_valid(boss):
		return
	if _skel == null or _hand < 0:
		_held.global_transform = Transform3D(Basis(Vector3.UP, boss.rotation.y), boss.global_position + Vector3(0.0, 2.0, 0.0))
		return
	var hx := _skel.global_transform * _skel.get_bone_global_pose(_hand)
	var b := hx.basis.orthonormalized() * Basis.from_euler(lamp_grip_rotation_degrees * PI / 180.0)
	_held.global_transform = Transform3D(b.scaled(Vector3.ONE * held_lamp_scale), hx.origin + b * lamp_grip_offset)
	if _held_glow != null:
		# Mains flicker: mostly lit, with hard drop-outs.
		var f := sin(_time * 47.0) * sin(_time * 13.3 + 1.7)
		_held_glow.light_energy = held_lamp_spark_energy * (0.25 if f > 0.55 else 0.75 + 0.25 * sin(_time * 31.0))

# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	_time += delta
	if car == null or boss == null:
		return
	_place_held()
	_update_cutscene(delta)
	if _flooding and _pool_mat != null:
		_fill = minf(_fill + delta / maxf(flood_grow_time, 0.1), 1.0)
		_pool_mat.set_shader_parameter("fill", _fill)
	if _pool_mat == null or _fight_over:
		return
	# The cable spits all the time; every so often it finds the water.
	if _cable_light != null:
		_cable_light.light_energy = (1.0 + 1.4 * absf(sin(_time * 31.0)) * absf(sin(_time * 7.3))) * (1.0 + 2.0 * float(_pulse_state > 0))
	_pulse_t -= delta
	match _pulse_state:
		0:
			if _pulse_t <= 0.0 and not active:
				_pulse_state = 1
				_pulse_t = shock_warning_time
				_sfx("crackle", _cable_tip, -2.0, 1.0)
		1:
			var u := 1.0 - clampf(_pulse_t / maxf(shock_warning_time, 0.05), 0.0, 1.0)
			_pool_mat.set_shader_parameter("charge", u)
			_pool_light.light_energy = 0.8 * u * (0.6 + 0.4 * sin(_time * 40.0))
			if _pulse_t <= 0.0:
				_pulse_state = 2
				_pulse_t = shock_duration
				_shocked = false
				_bolts.visible = true
				_sfx("zap", _pool_at, 3.0, 1.0)
				if car.has_method("_shake"):
					car.call("_shake", 0.1, 0.4)
		2:
			var f := clampf(_pulse_t / maxf(shock_duration, 0.05), 0.0, 1.0)
			_pool_mat.set_shader_parameter("charge", 1.0)
			_pool_mat.set_shader_parameter("flash", 0.5 + 0.5 * f)
			_pool_light.light_energy = 5.0 * (0.4 + 0.6 * f)
			if Engine.get_process_frames() % 2 == 0:
				_draw_bolts(6, 0.07 * _scale)
			if not _shocked and _player_in_water():
				_shocked = true
				_shock_player()
			if _pulse_t <= 0.0:
				_pulse_state = 0
				_pulse_t = shock_interval
				_bolts.visible = false
				_pool_mat.set_shader_parameter("charge", 0.0)
				_pool_mat.set_shader_parameter("flash", 0.0)
				_pool_light.light_energy = 0.0

## In the water = inside what has spread so far, and with their feet on the ground.
func _player_in_water() -> bool:
	if player == null or PlayerHealth.is_dead:
		return false
	var d := Vector2(player.global_position.x - _pool_at.x, player.global_position.z - _pool_at.z).length()
	return d <= flood_radius * _fill * _scale * 0.88 and player.is_on_floor()

func _shock_player() -> void:
	var dmg := PlayerHealth.max_health * shock_damage
	if not PlayerHealth.damage(dmg):
		return
	if car.has_method("_show_banner"):
		car.call("_show_banner", "SHOCKED // -%d HP" % int(round(dmg)))
	if player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)

# ---------------------------------------------------------------- cutscene

func _build_picture() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "MutantPhase2Layer"
	_layer.layer = 7
	add_child(_layer)
	_bar_top = ColorRect.new()
	_bar_top.color = Color(0, 0, 0, 1)
	_bar_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_bar_top)
	_bar_bottom = ColorRect.new()
	_bar_bottom.color = Color(0, 0, 0, 1)
	_bar_bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bar_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_bar_bottom)

func _bars(on: bool) -> void:
	var h := phase2_bar_height if on else 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_bar_top, "offset_bottom", h, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_bar_bottom, "offset_top", -h, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _huds(on: bool) -> void:
	for key: String in ["hud", "health_hud"]:
		var l := car.get(key) as CanvasLayer
		if l != null:
			l.visible = on

func _shot(eye: Vector3, look: Vector3, fov: float) -> void:
	if (look - eye).length_squared() < 0.001:
		return
	_want = Transform3D(Basis.looking_at(look - eye, Vector3.UP), eye)
	_want_fov = fov

func _update_cutscene(delta: float) -> void:
	if not active or _cam == null or not is_instance_valid(boss):
		return
	_ct += delta
	var foot := _lamp_world()
	var k := float(boss.get("boss_scale"))
	var chest := boss.global_position + Vector3(0.0, 1.1 * k, 0.0)
	if not bool(boss.get("armed_lamp")):
		# The bound across the street and his hands closing on the post: from the road, looking up the lamp.
		_shot(foot + Vector3(7.4, 1.3, 5.2) * _scale, chest.lerp(foot + Vector3(0.0, 2.6 * _scale, 0.0), 0.5), 58.0)
	else:
		# It comes out; he turns with it and roars as the main goes up behind him.
		_shot(foot + Vector3(8.6, 1.0, -4.4) * _scale + Vector3(0.0, minf(_ct * 0.12, 0.8), 0.0), chest + Vector3(0.0, 0.5 * k, 0.0), 60.0)
	if _cam_cut:
		_cam.global_transform = _want
		_cam.fov = _want_fov
		_cam_cut = false
	else:
		var w := 1.0 - exp(-delta * 3.2)
		_cam.global_transform = _cam.global_transform.interpolate_with(_want, w)
		_cam.fov = lerpf(_cam.fov, _want_fov, w)
	_cam_shake = maxf(_cam_shake - delta * 1.8, 0.0)
	var s := minf(_cam_shake, 1.0)
	s = s * s * 0.2
	_cam.h_offset = s * (sin(_time * 61.0) + 0.6 * sin(_time * 97.0 + 1.3))
	_cam.v_offset = s * (sin(_time * 73.0 + 0.7) + 0.6 * sin(_time * 113.0))

# ---------------------------------------------------------------- sound

func _tone(f0: float, f1: float, dur: float, noise: float, decay: float, buzz: float = 0.0, loop: bool = false) -> AudioStreamWAV:
	var rate := 22050
	var n := int(dur * float(rate))
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph := 0.0
	var lp := 0.0
	var r := RandomNumberGenerator.new()
	r.seed = int(f0 * 131.0 + dur * 977.0)
	for i in n:
		var u := float(i) / float(n)
		var f := lerpf(f0, f1, u)
		ph += TAU * f / float(rate)
		lp = lerpf(lp, r.randf_range(-1.0, 1.0), clampf(f / 2500.0, 0.03, 1.0))
		var s := sin(ph) * (1.0 - noise) + lp * noise
		if buzz > 0.0:
			s *= 1.0 - buzz + buzz * signf(sin(ph * 0.5)) * (0.6 + 0.4 * r.randf())
		if not loop:
			s *= pow(1.0 - u, decay) * minf(float(i) / 40.0, 1.0)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 28000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = n
	return w

func _make_sounds() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_snd["crackle"] = _tone(900.0, 2600.0, 1.3, 0.75, 0.3, 0.8)  # arcs gathering on the water
	_snd["zap"] = _tone(140.0, 70.0, 0.7, 0.55, 1.2, 0.9)        # the pulse
	_snd["gush"] = _tone(700.0, 700.0, 1.6, 1.0, 0.0, 0.0, true)  # the main, looping
	for i in 3:
		var v := AudioStreamPlayer3D.new()
		v.unit_size = 14.0
		v.max_distance = 70.0
		add_child(v)
		_voices.append(v)

func _sfx(key: String, at: Vector3, db: float, pitch: float) -> void:
	if not _snd.has(key) or _voices.is_empty():
		return
	var pick := _voices[0]
	for v in _voices:
		if not v.playing:
			pick = v
			break
	pick.stream = _snd[key]
	pick.volume_db = db - 4.0
	pick.pitch_scale = pitch
	pick.global_position = at
	pick.play()
