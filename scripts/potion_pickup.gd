extends Node3D
## An HP Stim-Pack dropped by a defeated enemy (DataChips.potion_drop_chance, 25% by default; see DataChips.roll_potion_for). Pops out, settles,
## magnetizes into Space Nomad (node named "Player") and adds one Stim-Pack to the count (stim_packs.gd; press V to inject it).
## This used to be the red health potion that healed half of max HP on pickup. If Space Nomad already carries the maximum,
## the pickup pays StimPacks.stim_full_pickup_chips Data Chips instead, so a drop is never wasted.

const PlayerHealth := preload("res://scripts/player_health.gd")
const StimPacks := preload("res://scripts/stim_packs.gd")
const StimPackModel := preload("res://scripts/stim_pack_model.gd")
const DataChips := preload("res://scripts/data_chips.gd")

var magnet_radius: float = 4.5
## Left from the instant health potion; no longer used (healing is StimPacks.stim_heal_amount per injection).
var heal_fraction: float = 0.5
var burst_velocity: Vector3 = Vector3.ZERO

@export_group("Stim-Pack Model")
## Size of the dropped injector (1 = 0.63 m tall).
@export var stim_model_scale: float = 0.78
## true: while carrying the maximum (6/6) the drop stays where it is (no magnet, no pickup) until a slot opens.
## false: the old behaviour, a pickup at 6/6 pays stim_full_pickup_chips Data Chips instead.
@export var stim_pickup_needs_free_slot: bool = true
## How far the injector leans while it spins, in degrees.
@export var stim_model_tilt_deg: float = 24.0
## Height (m) of the injector's centre above the floor once it has settled.
@export var stim_hover_height: float = 0.45
## Spin speed, radians per second.
@export var stim_spin_speed: float = 2.2
## Brightness of the green vial and readouts.
@export var stim_glow: float = 1.0
## Green light the vial casts on the floor around it (0 = none).
@export var stim_light_energy: float = 1.1
## Draw the injector on top of the sky beam so the beam's glare never hides the vial.
@export var stim_draw_over_beam: bool = true
@export_group("")

@export_group("Sky Beam")
## Bright red light beam that rises from the dropped health potion so it can be spotted from across the car.
## Only this potion pickup builds it (Data Chips and other drops have none). It is freed with the potion.
@export var beam_enabled: bool = true
## How far up the beam reaches, in metres. The upper half fades out into the sky / ceiling.
@export var beam_height: float = 60.0
## Beam colour.
@export var beam_color: Color = Color(1.0, 0.05, 0.1)
## Brightness of the beam. Values above 1 bloom when the car's environment has glow enabled.
@export var beam_intensity: float = 5.0
## How solid the beam, floor ring and red light are (1 = full strength, 0.25 = 75 percent transparent, 0 = invisible).
@export_range(0.0, 1.0, 0.01) var beam_opacity: float = 0.12
## How white-hot the thin center line is (0 = pure beam colour, 1 = almost white). Lower = less glare.
@export_range(0.0, 1.0, 0.01) var beam_core_whiteness: float = 0.15
## Radius (m) of the hot inner core of the beam.
@export var beam_core_radius: float = 0.09
## Radius (m) of the soft outer glow around the core.
@export var beam_glow_radius: float = 0.5
## How fast the beam throbs.
@export var beam_pulse_speed: float = 2.6
## How strongly the beam throbs (0 = steady).
@export_range(0.0, 1.0, 0.01) var beam_pulse_amount: float = 0.18
## Speed of the energy streaks that climb the beam.
@export var beam_rise_speed: float = 1.6
## Seconds for the beam to fade in once the potion has settled.
@export var beam_fade_in_time: float = 0.35
## Seconds for the beam to fade out once the potion starts flying to the player.
@export var beam_fade_out_time: float = 0.18
## Radius (m) of the pulsing red ring on the floor under the potion (0 = no ring).
@export var beam_ground_ring_radius: float = 0.9
## How far below the potion to look for the floor the beam and ring stand on.
@export var beam_floor_probe: float = 3.0
## How far above the potion that floor search starts.
@export var beam_floor_probe_up: float = 1.2
## Red light the beam casts on nearby floor / walls (0 = none).
@export var beam_light_energy: float = 2.2
@export var beam_light_range: float = 6.0
## Number of red sparks drifting up the beam (0 = none).
@export var beam_spark_count: int = 20
## Draw the beam on top of walls and props so it is never hidden.
@export var beam_through_walls: bool = false
@export_group("")

const BEAM_SETTLE_TIME := 0.45

var _age: float = 0.0
var _speed: float = 0.0
var _collected: bool = false
var _player: Node3D
var _body: Node3D
var _ground_y: float = 0.0
var _vel: Vector3
static var _chime: AudioStreamWAV
var _beam: Node3D
var _beam_fade: float = 0.0
var _beam_drop: float = 0.3
var _beam_mats: Array[ShaderMaterial] = []
var _beam_light: OmniLight3D
var _beam_sparks: GPUParticles3D
static var _beam_shaders: Dictionary = {}

func _ready() -> void:
	_vel = burst_velocity
	_ground_y = global_position.y
	_body = Node3D.new()
	add_child(_body)
	# The HP Stim-Pack injector (stim_pack_model.gd), leaning as it spins.
	var injector := StimPackModel.build(stim_glow, stim_draw_over_beam)
	injector.scale = Vector3.ONE * stim_model_scale
	injector.rotation.z = deg_to_rad(stim_model_tilt_deg)
	_body.add_child(injector)
	if stim_light_energy > 0.0:
		var lamp := OmniLight3D.new()
		lamp.light_color = StimPacks.stim_color
		lamp.light_energy = stim_light_energy
		lamp.omni_range = 2.2
		lamp.position = Vector3(0.0, 0.1, 0.0)
		_body.add_child(lamp)
	_player = _find_player()

func _find_player() -> Node3D:
	var scene := get_tree().current_scene
	if scene == null:
		return null
	return scene.find_child("Player", true, false) as Node3D

func _physics_process(delta: float) -> void:
	if _collected:
		return
	_age += delta
	if _body != null:
		_body.rotation.y += delta * stim_spin_speed
		# Once settled, float the injector clear of the floor (drops can come to rest at, or just under, floor level).
		_stim_lift = move_toward(_stim_lift, _stim_lift_target(), delta * 1.6)
		_body.position.y = _stim_lift + sin(_age * 3.0) * 0.04
	if beam_enabled:
		_update_beam(delta)
	if _player == null or not is_instance_valid(_player):
		_player = _find_player()
	if _age < 0.45:
		_vel.y -= 11.0 * delta
		global_position += _vel * delta
		if global_position.y < _ground_y - 0.3:
			global_position.y = _ground_y - 0.3
			_vel = Vector3.ZERO
		return
	if stim_pickup_needs_free_slot and StimPacks.is_full():
		_speed = 0.0 # no open slot: stay put (it can still be grabbed once a stim is used)
		return
	if _player == null:
		if _age > 2.0:
			_collect()
		return
	if PlayerHealth.is_dead:
		return
	var to := _player.global_position + Vector3(0.0, 0.9, 0.0) - global_position
	var dist := to.length()
	if dist <= 0.6:
		_collect()
		return
	if dist <= magnet_radius or _age > 10.0:
		_speed = minf(_speed + 30.0 * delta, 20.0)
		global_position += to / maxf(dist, 0.001) * minf(_speed * delta, dist)
	else:
		_speed = 0.0

func _collect() -> void:
	if _collected:
		return
	_collected = true
	# One more Stim-Pack (no instant heal). At the carry limit it becomes a few Data Chips instead.
	if StimPacks.add(1) > 0:
		StimPacks.toast("HP Stim-Pack  %d/%d" % [StimPacks.count(), StimPacks.stim_pack_max])
	else:
		var chips := maxi(StimPacks.stim_full_pickup_chips, 0)
		if chips > 0:
			DataChips.add(chips)
			DataChips.note_picked_up(chips)
		StimPacks.toast("Stims full  +%d Data Chips" % chips)
	var ap := AudioStreamPlayer.new()
	ap.stream = _make_chime()
	ap.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	ap.volume_db = -6.0
	var host: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
	host.add_child(ap)
	ap.finished.connect(ap.queue_free)
	ap.play()
	queue_free()

# ---------------------------------------------------------------- stim-pack hover
var _stim_lift: float = 0.0
var _stim_floor_y: float = INF
var _stim_floor_checked: bool = false

## How far to raise the injector so its centre floats stim_hover_height above the floor under it. 0 while it is still
## popping out of the enemy or flying to the player.
func _stim_lift_target() -> float:
	if _age < BEAM_SETTLE_TIME or _speed > 0.0:
		return 0.0
	if not _stim_floor_checked:
		_stim_floor_checked = true
		var world := get_world_3d()
		if world != null:
			var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.2, global_position + Vector3.DOWN * 3.0)
			var skip: Array[RID] = []
			for _i in 6:
				query.exclude = skip
				var hit := world.direct_space_state.intersect_ray(query)
				if hit.is_empty():
					break
				var body: Object = hit.get("collider")
				if body is CharacterBody3D or body is RigidBody3D:
					skip.append(hit["rid"]) # enemies / the player / loose props are not floor
					continue
				_stim_floor_y = (hit["position"] as Vector3).y
				break
	if _stim_floor_y == INF:
		return 0.2
	return maxf(_stim_floor_y + stim_hover_height - global_position.y, 0.0)

# ---------------------------------------------------------------- sky beam
const BEAM_SHADER_CODE := """shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled, fog_disabled%s;
uniform vec4 beam_color : source_color = vec4(1.0, 0.05, 0.1, 1.0);
uniform float intensity = 5.0;
uniform float beam_height = 60.0;
uniform float fade = 1.0;
uniform float edge_power = 2.0;
uniform float hot_core = 0.0;
uniform float rise_speed = 1.6;
uniform float pulse_speed = 2.6;
uniform float pulse_amount = 0.18;
varying float h;
varying float wy;
void vertex() {
	wy = VERTEX.y + beam_height * 0.5;
	h = wy / beam_height;
}
void fragment() {
	float facing = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float rim = pow(facing, edge_power);
	float top = 1.0 - smoothstep(0.45, 1.0, h);
	float base = smoothstep(0.0, 0.12, wy);
	float streaks = 0.78 + 0.22 * sin(wy * 1.9 - TIME * rise_speed * 3.0) * sin(wy * 0.41 - TIME * rise_speed + 1.3);
	float pulse = 1.0 + pulse_amount * sin(TIME * pulse_speed);
	float a = clamp(rim * top * base * streaks * pulse * fade, 0.0, 1.0);
	vec3 col = mix(beam_color.rgb, vec3(1.0, 0.82, 0.78), hot_core * rim);
	ALBEDO = col * intensity;
	ALPHA = a;
}
"""

const BEAM_RING_SHADER_CODE := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled%s;
uniform vec4 beam_color : source_color = vec4(1.0, 0.05, 0.1, 1.0);
uniform float intensity = 5.0;
uniform float fade = 1.0;
uniform float pulse_speed = 2.6;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float pool = exp(-r * r * 7.0) * 0.9;
	float wave_r = fract(TIME * pulse_speed * 0.22);
	float wave = smoothstep(0.07, 0.0, abs(r - wave_r * 0.92)) * (1.0 - wave_r);
	float rim = smoothstep(0.035, 0.0, abs(r - 0.82)) * 0.55;
	float ticks = step(0.5, fract(atan(p.y, p.x) / TAU * 12.0 + TIME * 0.15));
	float a = (pool + wave + rim * (0.45 + 0.55 * ticks)) * smoothstep(1.0, 0.9, r) * fade;
	ALBEDO = beam_color.rgb * intensity * 0.6;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""

static func _beam_shader(code: String, through_walls: bool) -> Shader:
	var key := "%d:%s" % [code.hash(), through_walls]
	if _beam_shaders.has(key):
		return _beam_shaders[key]
	var sh := Shader.new()
	sh.code = code % (", depth_test_disabled" if through_walls else "")
	_beam_shaders[key] = sh
	return sh

func _beam_column(radius_bottom: float, radius_top: float, edge_power: float, hot_core: float, gain: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius_bottom
	mesh.top_radius = radius_top
	mesh.height = beam_height
	mesh.radial_segments = 24
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	var mat := ShaderMaterial.new()
	mat.shader = _beam_shader(BEAM_SHADER_CODE, beam_through_walls)
	mat.set_shader_parameter(&"beam_color", beam_color)
	mat.set_shader_parameter(&"intensity", beam_intensity * gain)
	mat.set_shader_parameter(&"beam_height", beam_height)
	mat.set_shader_parameter(&"edge_power", edge_power)
	mat.set_shader_parameter(&"hot_core", hot_core)
	mat.set_shader_parameter(&"rise_speed", beam_rise_speed)
	mat.set_shader_parameter(&"pulse_speed", beam_pulse_speed)
	mat.set_shader_parameter(&"pulse_amount", beam_pulse_amount)
	mat.set_shader_parameter(&"fade", 0.0)
	mesh.material = mat
	_beam_mats.append(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = Vector3(0.0, beam_height * 0.5, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0
	_beam.add_child(mi)

func _build_beam() -> void:
	# Stand the beam on the floor under the potion (the potion itself hovers a little above it).
	var has_floor := false
	_beam_drop = 0.3
	var world := get_world_3d()
	if world != null and beam_floor_probe > 0.0:
		# Probe from above the potion so the floor is still found when the bottle rests slightly inside it.
		var from := global_position + Vector3.UP * beam_floor_probe_up
		var query := PhysicsRayQueryParameters3D.create(from, global_position + Vector3.DOWN * beam_floor_probe)
		var skip: Array[RID] = []
		for _i in 6:
			query.exclude = skip
			var hit := world.direct_space_state.intersect_ray(query)
			if hit.is_empty():
				break
			var body: Object = hit.get("collider")
			if body is CharacterBody3D or body is RigidBody3D:
				skip.append(hit["rid"])  # enemies / the player / loose props are not floor
				continue
			has_floor = true
			_beam_drop = global_position.y - (hit["position"] as Vector3).y - 0.03
			break
	_beam = Node3D.new()
	_beam.name = "HealthBeam"
	_beam.top_level = true  # stays upright in world space and ignores the bottle's spin/bob
	add_child(_beam)
	_beam.global_transform = Transform3D(Basis.IDENTITY, global_position - Vector3(0.0, _beam_drop, 0.0))
	# Hot core, soft outer glow, and a wide faint haze so the column still reads from far away.
	_beam_column(beam_core_radius, beam_core_radius * 0.6, 1.2, beam_core_whiteness, 1.0)
	_beam_column(beam_glow_radius, beam_glow_radius * 0.55, 3.0, 0.0, 0.45)
	_beam_column(beam_glow_radius * 2.4, beam_glow_radius * 1.2, 5.0, 0.0, 0.12)
	if has_floor and beam_ground_ring_radius > 0.0:
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * beam_ground_ring_radius * 2.0
		var rmat := ShaderMaterial.new()
		rmat.shader = _beam_shader(BEAM_RING_SHADER_CODE, beam_through_walls)
		rmat.set_shader_parameter(&"beam_color", beam_color)
		rmat.set_shader_parameter(&"intensity", beam_intensity)
		rmat.set_shader_parameter(&"pulse_speed", beam_pulse_speed)
		rmat.set_shader_parameter(&"fade", 0.0)
		plane.material = rmat
		_beam_mats.append(rmat)
		var ring := MeshInstance3D.new()
		ring.mesh = plane
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_beam.add_child(ring)
	if beam_light_energy > 0.0:
		_beam_light = OmniLight3D.new()
		_beam_light.light_color = beam_color
		_beam_light.light_energy = 0.0
		_beam_light.omni_range = beam_light_range
		_beam_light.omni_attenuation = 1.4
		_beam_light.shadow_enabled = false
		_beam_light.position = Vector3(0.0, 0.9, 0.0)
		_beam.add_child(_beam_light)
	if beam_spark_count > 0:
		_beam_sparks = GPUParticles3D.new()
		_beam_sparks.amount = beam_spark_count
		_beam_sparks.lifetime = 1.8
		_beam_sparks.preprocess = 0.6
		_beam_sparks.local_coords = true
		_beam_sparks.visibility_aabb = AABB(Vector3(-1.5, -0.5, -1.5), Vector3(3.0, 9.0, 3.0))
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_radius = beam_glow_radius * 0.8
		pm.emission_ring_inner_radius = beam_core_radius
		pm.emission_ring_height = 0.2
		pm.direction = Vector3.UP
		pm.spread = 6.0
		pm.initial_velocity_min = 1.4
		pm.initial_velocity_max = 3.4
		pm.gravity = Vector3.ZERO
		pm.scale_min = 0.5
		pm.scale_max = 1.3
		var grad := Gradient.new()
		grad.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
		grad.add_point(0.15, Color(1.0, 1.0, 1.0, 1.0))
		grad.set_color(grad.get_point_count() - 1, Color(1.0, 1.0, 1.0, 0.0))
		var ramp := GradientTexture1D.new()
		ramp.gradient = grad
		pm.color_ramp = ramp
		_beam_sparks.process_material = pm
		var quad := QuadMesh.new()
		quad.size = Vector2(0.11, 0.11)
		var dot_grad := Gradient.new()
		dot_grad.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
		dot_grad.add_point(0.35, Color(1.0, 1.0, 1.0, 0.45))
		dot_grad.set_color(dot_grad.get_point_count() - 1, Color(1.0, 1.0, 1.0, 0.0))
		var dot := GradientTexture2D.new()
		dot.gradient = dot_grad
		dot.width = 32
		dot.height = 32
		dot.fill = GradientTexture2D.FILL_RADIAL
		dot.fill_from = Vector2(0.5, 0.5)
		dot.fill_to = Vector2(1.0, 0.5)
		var qm := StandardMaterial3D.new()
		qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		qm.billboard_keep_scale = true
		qm.vertex_color_use_as_albedo = true
		qm.albedo_texture = dot
		var spark_col := beam_color.lerp(Color(1.0, 0.55, 0.35), 0.35)
		qm.albedo_color = Color(spark_col.r * 2.0, spark_col.g * 2.0, spark_col.b * 2.0, 1.0)
		qm.no_depth_test = beam_through_walls
		quad.material = qm
		_beam_sparks.draw_pass_1 = quad
		_beam_sparks.emitting = false
		_beam.add_child(_beam_sparks)

func _update_beam(delta: float) -> void:
	if _age < BEAM_SETTLE_TIME:
		return
	if _beam == null:
		_build_beam()
	_beam.global_position = global_position - Vector3(0.0, _beam_drop, 0.0)
	# Shine while the potion waits on the floor; fade away as it flies into the player.
	var target := 0.0 if _speed > 0.0 else 1.0
	var fade_time := beam_fade_in_time if target > _beam_fade else beam_fade_out_time
	_beam_fade = move_toward(_beam_fade, target, delta / maxf(fade_time, 0.001))
	for mat in _beam_mats:
		mat.set_shader_parameter(&"fade", _beam_fade * beam_opacity)
	if _beam_light != null:
		_beam_light.light_energy = beam_light_energy * _beam_fade * beam_opacity
	if _beam_sparks != null:
		_beam_sparks.emitting = target > 0.5

static func _make_chime() -> AudioStreamWAV:
	if _chime != null:
		return _chime
	var rate := 22050
	var n := int(rate * 0.35)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(rate)
		var f := 523.3 if t < 0.1 else (659.3 if t < 0.2 else 784.0)
		var env := minf(t / 0.005, 1.0) * exp(-t * 7.0)
		data.encode_s16(i * 2, int(clampf(sin(TAU * f * t) * 0.5 * env, -1.0, 1.0) * 24000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	_chime = w
	return w
