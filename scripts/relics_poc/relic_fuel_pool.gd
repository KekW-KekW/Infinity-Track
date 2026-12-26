extends Node3D
## Gasoline totem (sheet 05): a spilled fuel pool on the floor. It sits there harmless until a Fire attack lands inside it
## (RelicsPoc.notify_fire_attack), then burns for `burn_duration`, ticking Damage Over Time on every enemy AND Space Nomad
## standing in it. A burning pool also lights any other pool it touches.
## The manager (relics_poc.gd) fills in the values; enemies and damage go through its duck-typed calls.

const RelicFx := preload("res://scripts/relics_poc/relic_fx.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")

var manager: Node
var player: Node3D
var radius: float = 1.8
var pool_lifetime: float = 14.0
var burn_duration: float = 5.0
var burn_tick: float = 0.5
var enemy_dot: float = 0.7
var player_dot: float = 4.0
var player_tick: float = 1.0
var burning: bool = false

var _mat: ShaderMaterial
var _age: float = 0.0
var _burn_t: float = 0.0
var _tick_t: float = 0.0
var _player_t: float = 0.0
var _fade: float = 0.0
var _flames: CPUParticles3D
var _light: OmniLight3D
var _dying: bool = false

func _ready() -> void:
	add_to_group("relic_fuel_pool")
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.0, radius * 2.0)
	mi.mesh = pm
	_mat = ShaderMaterial.new()
	_mat.shader = _pool_shader()
	_mat.set_shader_parameter("seed", randf() * 40.0)
	_mat.set_shader_parameter("fade", 0.0)
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

static var _shader: Shader

static func _pool_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform float burn = 0.0;
uniform float fade = 1.0;
uniform float seed = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	// ragged spill outline
	float blob = 0.8 + 0.12 * (noise(p * 2.2 + seed) - 0.5) * 2.0 + 0.05 * noise(p * 7.0 + seed * 2.0);
	float inside = 1.0 - smoothstep(blob - 0.07, blob, r);
	float n = noise(p * 5.0 + vec2(TIME * 0.12, seed));
	// amber fuel with an oily rainbow sheen and a bright wet rim
	vec3 oil = mix(vec3(0.13, 0.07, 0.01), vec3(0.5, 0.3, 0.05), n);
	vec3 sheen = 0.5 + 0.5 * cos(6.28318 * (n * 1.5 + r + vec3(0.0, 0.33, 0.67)));
	oil = mix(oil, sheen, 0.2 * smoothstep(0.4, 0.9, n));
	float rim = smoothstep(blob - 0.22, blob - 0.05, r) * inside;
	oil += vec3(0.9, 0.6, 0.15) * rim * 0.3;
	// flames licking across the surface once lit
	float f = noise(p * 4.0 + vec2(0.0, -TIME * 2.2) + seed) * noise(p * 9.0 + vec2(TIME * 1.3, -TIME * 3.0));
	float flame = smoothstep(0.1, 0.32, f);
	vec3 fire = mix(vec3(1.0, 0.2, 0.02), vec3(1.0, 0.85, 0.3), smoothstep(0.2, 0.5, f)) * (0.9 + 1.0 * f);
	// burning: the fuel chars dark and tongues of flame run over it
	ALBEDO = mix(oil, mix(oil * 0.5, fire, flame), burn);
	ALPHA = inside * fade * mix(0.72, 0.95, burn);
}
"""
	return _shader

## A Fire attack reached the pool. Returns true if this call lit it.
func ignite() -> bool:
	if burning or _dying:
		return false
	burning = true
	_burn_t = 0.0
	_tick_t = 0.0
	_flames = CPUParticles3D.new()
	_flames.amount = int(clampf(radius * 10.0, 14.0, 50.0))
	_flames.lifetime = 0.8
	_flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_flames.emission_ring_axis = Vector3.UP
	_flames.emission_ring_height = 0.05
	_flames.emission_ring_radius = radius * 0.74
	_flames.emission_ring_inner_radius = 0.0
	_flames.direction = Vector3.UP
	_flames.spread = 14.0
	_flames.initial_velocity_min = 1.2
	_flames.initial_velocity_max = 3.0
	_flames.gravity = Vector3(0.0, 2.0, 0.0)
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.9, 0.45, 0.5))
	g.set_color(1, Color(0.6, 0.05, 0.0, 0.0))
	g.add_point(0.4, Color(1.0, 0.42, 0.08, 0.42))
	_flames.color_ramp = g
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.5))
	sc.add_point(Vector2(0.25, 1.0))
	sc.add_point(Vector2(1.0, 0.1))
	_flames.scale_amount_curve = sc
	_flames.mesh = RelicFx.particle_quad(0.17, true)
	add_child(_flames)
	_flames.position.y = 0.05
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.5, 0.15)
	_light.light_energy = 1.4
	_light.omni_range = radius * 1.6
	_light.position.y = 0.9
	add_child(_light)
	RelicFx.float_text(get_parent(), global_position + Vector3(0.0, 1.4, 0.0), "FUEL IGNITED", Color(1.0, 0.55, 0.15), 30)
	return true

## True when a horizontal position is inside the spill.
func contains(pos: Vector3, pad: float = 0.0) -> bool:
	var d := pos - global_position
	return Vector2(d.x, d.z).length() <= radius * 0.8 + pad and absf(d.y) < 2.2

func _process(delta: float) -> void:
	_age += delta
	if _dying:
		_fade = maxf(_fade - delta * 1.6, 0.0)
		_mat.set_shader_parameter("fade", _fade)
		if _light != null:
			_light.light_energy = 1.4 * _fade
		if _fade <= 0.0:
			queue_free()
		return
	_fade = minf(_fade + delta * 3.0, 1.0) # spreads out when spilled
	_mat.set_shader_parameter("fade", _fade)
	if not burning:
		if _age >= pool_lifetime:
			_die()
		return
	_burn_t += delta
	_mat.set_shader_parameter("burn", clampf(_burn_t * 4.0, 0.0, 1.0))
	if _light != null:
		_light.light_energy = 1.3 + sin(_burn_t * 23.0) * 0.25 + sin(_burn_t * 37.0) * 0.15
	if manager != null and is_instance_valid(manager):
		_tick_t -= delta
		if _tick_t <= 0.0:
			_tick_t = maxf(burn_tick, 0.05)
			var list: Array = manager.call("get_enemies")
			for e in list:
				var en := e as Node3D
				if en != null and is_instance_valid(en) and contains(en.global_position, 0.3):
					manager.call("deal_damage", en, enemy_dot, "Fire", "gasoline")
			# fire spreads to any other spill it touches
			for other in get_tree().get_nodes_in_group("relic_fuel_pool"):
				var o := other as Node3D
				if o != null and o != self and o.global_position.distance_to(global_position) < (radius + float(o.get("radius"))) * 0.8:
					o.call("ignite")
		_player_t -= delta
		if _player_t <= 0.0 and player != null and is_instance_valid(player) and contains(player.global_position):
			_player_t = maxf(player_tick, 0.1)
			# boss totems (Survival Pelt, frost barrier) get a say when the manager offers hazard_damage()
			var burned: bool = bool(manager.call("hazard_damage", player_dot)) if manager != null and is_instance_valid(manager) and manager.has_method("hazard_damage") else PlayerHealth.damage(player_dot)
			if burned:
				RelicFx.float_text(get_parent(), player.global_position + Vector3(0.0, 2.3, 0.0), "BURNING -%d" % int(round(player_dot)), Color(1.0, 0.5, 0.15), 26)
	if _burn_t >= burn_duration:
		_die()

func _die() -> void:
	_dying = true
	if _flames != null:
		_flames.emitting = false
