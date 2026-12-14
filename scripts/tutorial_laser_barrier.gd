extends Area3D
## Low neon laser bar spanning the car for tutorial stage 1. Jump over it (SPACE).
## Touching it emits `player_hit`. Call `deactivate()` once the stage is cleared.

signal player_hit(barrier: Area3D)

const Props := preload("res://scripts/trial_car_props.gd")
const Mats := preload("res://scripts/trial_car_materials.gd")
const BEAM_CODE := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint = vec3(1.0, 0.1, 0.12);
uniform float power = 1.0;
void fragment() {
	float y = abs(UV.y - 0.5) * 2.0;
	float core = 1.0 - smoothstep(0.06, 0.16, y);
	float halo = pow(max(1.0 - y, 0.0), 3.0);
	float run = 0.85 + 0.15 * sin(UV.x * 220.0 - TIME * 26.0) * sin(UV.x * 37.0 + TIME * 9.0);
	ALBEDO = mix(tint, vec3(1.0), core * 0.55) * 2.0;
	ALPHA = clamp((core + halo * 0.42) * run * power, 0.0, 1.0);
}
"""

@export var span_width: float = 12.4
@export var bar_height: float = 0.7

var active: bool = true
var _beam_mat: ShaderMaterial
var _lens_mat: StandardMaterial3D
var _beams: Array[Node3D] = []
var _glows: Array[OmniLight3D] = []

func _ready() -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(span_width, bar_height, 0.3)
	cs.shape = box
	cs.position = Vector3(0.0, bar_height * 0.5, 0.0)
	add_child(cs)

	var sh := Shader.new()
	sh.code = BEAM_CODE
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = sh
	_lens_mat = StandardMaterial3D.new()
	_lens_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lens_mat.albedo_color = Color(2.6, 0.25, 0.3)

	# an emitter post at each end
	var kit := Props.new().build_emitter(bar_height)
	var mats := Mats.make(1.0, 0.25, 0.2, 0.15, 1.0)
	mats["beam"] = _lens_mat
	for side: float in [-1.0, 1.0]:
		for part: String in ["post", "lens"]:
			var mi := MeshInstance3D.new()
			mi.mesh = kit.commit(part, mats)
			mi.position = Vector3(side * (span_width * 0.5 + 0.1), 0.0, 0.0)
			mi.rotation.y = 0.0 if side < 0.0 else PI
			add_child(mi)

	# three beams, each made of two crossed glowing sheets
	for h: float in [0.12, bar_height * 0.5, bar_height - 0.12]:
		for k in 2:
			var beam := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(span_width, 0.26)
			qm.material = _beam_mat
			beam.mesh = qm
			beam.position = Vector3(0.0, h, 0.0)
			beam.rotation.x = PI * 0.5 * k
			beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(beam)
			_beams.append(beam)

	for k in 3: # red light along the whole line
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.2, 0.25)
		glow.light_energy = 1.1
		glow.omni_range = 5.0
		glow.position = Vector3(span_width * (k - 1) / 3.0, bar_height, 0.2)
		add_child(glow)
		_glows.append(glow)

	body_entered.connect(_on_body_entered)

func _process(_delta: float) -> void:
	if active and _beam_mat != null:
		var pulse := 0.8 + 0.2 * sin(Time.get_ticks_msec() * 0.012)
		_beam_mat.set_shader_parameter("power", pulse)
		_lens_mat.albedo_color = Color(2.6 * pulse, 0.25, 0.3)

func _on_body_entered(body: Node3D) -> void:
	if active and body is CharacterBody3D:
		player_hit.emit(self)

func deactivate() -> void:
	if not active:
		return
	active = false
	set_deferred("monitoring", false)
	var safe := Color(0.1, 0.9, 1.0)
	_beam_mat.set_shader_parameter("tint", safe)
	_lens_mat.albedo_color = safe
	var tw := create_tween()
	tw.tween_interval(0.3)
	tw.tween_method(func(v: float) -> void: _beam_mat.set_shader_parameter("power", v), 1.0, 0.0, 0.25)
	tw.tween_callback(func() -> void:
		for n: Node3D in _beams:
			n.visible = false
		for g in _glows:
			g.visible = false
	)
