extends StaticBody3D
## Explodable yellow light barrel of hivemind_car_1: a dented yellow drum with a biohazard label and a glowing amber light window
## (assets/hivemind/hive_barrel.glb). The car pushes the values in. Joins "blade_target" (alive / get_hit_center / take_hit), so a Laser Light Blade slash sets it off; another barrel's blast
## does too (ignite). The light window flashes and a ring marks the blast radius for `fuse_time` seconds, then it blows up and emits `exploded`.
## The car applies the damage. It has no `hp` on purpose: no health bar, no boss-run scaling, and it never counts toward EXIT.

signal exploded(barrel: Node3D)

const Mats := preload("res://scripts/hivemind_materials.gd")
const SFX_BUS := &"SFX"
const RADIUS := 0.62
const HEIGHT := 1.42

var alive: bool = true
var explosion_radius: float = 4.5
var fuse_time: float = 0.6
## Read by the car's shared "enemy hit the player" code.
var contact_damage: float = 15.0
var volume_db: float = -6.0 # mix pass 2026-12-14: was 0 (boom peaked at 0 dBFS)
## The glowing light window; flashes while the fuse burns.
var cap: Node3D

## Turn of the drum (radians); null = random.
var facing: Variant = null

const LIGHT_ANGLE := 0.3 * TAU # where the light window sits on the drum
var _glow: OmniLight3D
var _fuse_left: float = -1.0
var _hot: StandardMaterial3D
var _ring: MeshInstance3D
var _light: OmniLight3D

static var _boom: AudioStreamWAV
static var _ball_sh: Shader

func _ready() -> void:
	add_to_group("blade_target")
	add_to_group("hivemind_barrel")
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = RADIUS
	shape.height = HEIGHT
	cs.shape = shape
	cs.position.y = HEIGHT * 0.5
	add_child(cs)
	_build_drum()
	set_process(false)

static var _drum: Dictionary = {}
static var _skins: Dictionary = {}

func _build_drum() -> void:
	if _drum.is_empty():
		_drum = Mats.parts("hive_barrel")
		var skin := StandardMaterial3D.new()
		skin.albedo_texture = Mats.tex("barrel")
		skin.metallic = 0.25
		skin.roughness = 0.5
		var steel := StandardMaterial3D.new()
		steel.albedo_color = Color(0.33, 0.27, 0.2)
		steel.metallic = 0.5
		steel.roughness = 0.55
		var lid := StandardMaterial3D.new()
		lid.albedo_color = Color(0.62, 0.42, 0.08)
		lid.metallic = 0.3
		lid.roughness = 0.5
		var rubber := StandardMaterial3D.new()
		rubber.albedo_color = Color(0.07, 0.065, 0.07)
		rubber.roughness = 0.6
		_skins = {"skin": skin, "lid": lid, "trim": steel, "hose": rubber, "light": Mats.glow(Color(1.0, 0.68, 0.16), 3.0)}
	var body := Node3D.new()
	body.rotation.y = randf() * TAU if facing == null else float(facing)
	add_child(body)
	for n: String in _drum:
		var mi := MeshInstance3D.new()
		mi.mesh = _drum[n]
		mi.material_override = _skins.get(n)
		var holder: Node3D = body
		if n == "light":
			cap = Node3D.new()
			body.add_child(cap)
			holder = cap
		holder.add_child(mi)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.66, 0.2)
	_glow.light_energy = 1.5
	_glow.omni_range = 3.4
	_glow.position = Vector3(sin(LIGHT_ANGLE), 0.0, cos(LIGHT_ANGLE)) * 1.0 + Vector3(0.0, 0.85, 0.0)
	body.add_child(_glow)

func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, 0.9, 0.0)

func take_hit(_damage: float) -> void:
	ignite(fuse_time)

## Lights the fuse. `delay` 0 = blows up on the next frame.
func ignite(delay: float) -> void:
	if not alive:
		return
	alive = false
	remove_from_group("blade_target")
	_fuse_left = maxf(delay, 0.0)
	_hot = StandardMaterial3D.new()
	_hot.albedo_color = Color(0.4, 0.15, 0.02)
	_hot.emission_enabled = true
	_hot.emission = Color(2.4, 0.8, 0.1)
	if cap != null:
		for m in cap.find_children("*", "MeshInstance3D", true, false):
			(m as MeshInstance3D).material_override = _hot
	_ring = _zone(Color(1.0, 0.5, 0.1), 0.3)
	_ring.scale = Vector3(explosion_radius, 1.0, explosion_radius)
	_ring.position.y = 0.06
	add_child(_ring)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.55, 0.15)
	_light.omni_range = explosion_radius
	_light.position.y = 1.9
	add_child(_light)
	_glow.visible = false
	set_process(true)

func _process(delta: float) -> void:
	_fuse_left -= delta
	var blink := 0.5 + 0.5 * sin(_fuse_left * 45.0)
	_hot.emission_energy_multiplier = 1.5 + 5.0 * blink
	_light.light_energy = 1.0 + 3.0 * blink
	if _fuse_left <= 0.0:
		set_process(false)
		_explode()

func _explode() -> void:
	_blast_fx()
	exploded.emit(self)
	queue_free()

# ---------------------------------------------------------------- VFX / SFX (parented on the car so they outlive the barrel)

## Glowing floor ring of radius 1 (see pulse_ring.gdshader).
func _zone(col: Color, fill: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	mi.mesh = pm
	mi.material_override = Mats.shader("pulse_ring", {"col": col, "fill": fill, "width": 0.03})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Plasma shell: hot churning rim with arcs running over it, see-through middle, so the fight stays readable through the blast.
static func _ball_shader() -> Shader:
	if _ball_sh == null:
		_ball_sh = Shader.new()
		_ball_sh.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform float fade = 1.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.8);
	float n = sin(lp.x * 9.0 + TIME * 14.0) * sin(lp.y * 11.0 - TIME * 17.0) * sin(lp.z * 10.0 + TIME * 11.0);
	float heat = clamp(0.1 + rim * 0.9 + n * 0.3, 0.0, 1.0);
	float arc = 1.0 - abs(sin(lp.x * 5.0 + sin(lp.y * 7.0 + TIME * 23.0) * 1.6 + sin(lp.z * 6.0 - TIME * 19.0) * 1.4));
	arc = smoothstep(0.86, 1.0, arc);
	ALBEDO = mix(mix(vec3(1.0, 0.22, 0.03), vec3(1.0, 0.8, 0.35), heat), vec3(0.9, 0.95, 1.0), arc * 0.8) * 1.7;
	ALPHA = clamp(heat + arc * 0.55, 0.0, 1.0) * fade;
}
"""
	return _ball_sh

func _blast_fx() -> void:
	var fx := Node3D.new()
	fx.name = "BarrelBlast"
	get_parent().add_child(fx)
	fx.global_position = global_position
	# Flash.
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.7, 0.3)
	flash.light_energy = 14.0
	flash.omni_range = explosion_radius * 2.2
	flash.position.y = 1.4
	fx.add_child(flash)
	# Fireball and a floor shockwave that both grow to exactly the blast radius.
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	ball.mesh = sm
	var ball_mat := ShaderMaterial.new()
	ball_mat.shader = _ball_shader()
	ball.material_override = ball_mat
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball.position.y = 0.7
	ball.scale = Vector3.ONE * 0.4
	fx.add_child(ball)
	var wave := _zone(Color(1.0, 0.75, 0.35), 0.5)
	var wave_mat := wave.material_override as ShaderMaterial
	wave.scale = Vector3(0.2, 1.0, 0.2)
	wave.position.y = 0.08
	fx.add_child(wave)
	var full := Vector3(explosion_radius, 1.0, explosion_radius)
	var tw := fx.create_tween().set_parallel(true)
	tw.tween_property(flash, "light_energy", 0.0, 0.45)
	tw.tween_property(ball, "scale", Vector3.ONE * explosion_radius, 0.28).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: ball_mat.set_shader_parameter("fade", v), 1.0, 0.0, 0.42)
	tw.tween_property(wave, "scale", full, 0.3).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: wave_mat.set_shader_parameter("alpha", v), 1.3, 0.0, 0.6)
	_particles(fx, 60, 0.3, Color(1.0, 0.6, 0.15), 9.0, -6.0, 0.7, true) # sparks / fire
	_particles(fx, 18, 0.28, Color(0.16, 0.16, 0.19), 7.0, -14.0, 0.9, false) # casing shards
	var snd := AudioStreamPlayer3D.new()
	snd.stream = _boom_stream()
	snd.bus = SFX_BUS if AudioServer.get_bus_index(SFX_BUS) != -1 else &"Master"
	snd.volume_db = volume_db
	snd.unit_size = 14.0
	snd.pitch_scale = randf_range(0.92, 1.08)
	snd.position.y = 1.0
	fx.add_child(snd)
	snd.play()
	fx.get_tree().create_timer(2.0).timeout.connect(fx.queue_free)

func _particles(parent: Node3D, n: int, size: float, col: Color, speed: float, grav: float, life: float, glow: bool) -> void:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = n
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.6
	p.direction = Vector3.UP
	p.spread = 100.0
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, grav, 0.0)
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = shrink
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * size * (0.6 if glow else 1.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	if glow:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = col * 2.0
	bm.material = m
	p.mesh = bm
	p.position.y = 0.9
	parent.add_child(p)
	p.emitting = true

## Explosion sound generated in code (the project has no explosion file): a low thump under fading, muffled noise.
static func _boom_stream() -> AudioStreamWAV:
	if _boom != null:
		return _boom
	var rate := 22050
	var n := int(rate * 1.1)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var low := 0.0
	var phase := 0.0
	for i in n:
		var t := float(i) / rate
		low = lerpf(low, rng.randf_range(-1.0, 1.0), lerpf(0.55, 0.06, clampf(t * 3.0, 0.0, 1.0)))
		phase += TAU * (38.0 + 90.0 * exp(-t * 14.0)) / rate
		var s := low * 1.5 * exp(-t * 4.5) + sin(phase) * 0.85 * exp(-t * 5.5)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 30000.0))
	_boom = AudioStreamWAV.new()
	_boom.format = AudioStreamWAV.FORMAT_16_BITS
	_boom.mix_rate = rate
	_boom.data = data
	return _boom
