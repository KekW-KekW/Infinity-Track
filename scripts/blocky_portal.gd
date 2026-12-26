extends Node3D
## Blocky Car (blocky_car_1) EXIT: the portal inside the Underkeep's rune gate (hall-local, child of the scaled hall).
## Sealed: a dim violet lattice hums in the opening and the four pylon crystals around the altar light one by one as the car's
## mobs fall (set_progress). Open (open()): a pixelated swirl of teal and violet with drifting stars, a brighter light, motes,
## and a rising chime. The car owns the EXIT trigger and blocker; this node is only the look and the sound.

## Opening size in metres (the gate's inner octagon: 3 wide, 4.5 tall, top corners notched).
var width: float = 3.0
var height: float = 4.5
var pylon_spots: Array[Vector3] = []

var power: float = 0.0
var _mat: ShaderMaterial
var _light: OmniLight3D
var _motes: CPUParticles3D
var _crystals: Array[MeshInstance3D] = []
var _crystal_mats: Array[StandardMaterial3D] = []
var _crystal_lights: Array[OmniLight3D] = []
var _lit: int = 0
var _time: float = 0.0
var _sfx: AudioStreamPlayer

const SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
uniform float power = 0.0;
uniform vec2 px = vec2(24.0, 36.0);
uniform vec2 size_m = vec2(3.0, 4.5);
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
vec2 rot(vec2 v, float a) { float c = cos(a); float s = sin(a); return vec2(c * v.x - s * v.y, s * v.x + c * v.y); }
void fragment() {
	vec2 uv = (floor(UV * px) + 0.5) / px;
	vec2 c = uv - vec2(0.5);
	if (uv.y < 0.5 / size_m.y && abs(c.x) * size_m.x > size_m.x * 0.5 - 0.5) { discard; }
	vec2 m = c * size_m;
	m.y = -m.y;
	float r = length(m);
	float a = atan(m.y, m.x);
	float t = TIME;
	float e = min(size_m.x * 0.5 - abs(m.x), min(size_m.y * 0.5 - m.y, size_m.y * 0.5 + m.y));
	float edge = 1.0 - smoothstep(0.0, 0.4, e);
	// Sealed: a dim lattice drifting upward.
	float grid = max(step(0.84, fract(uv.x * 7.0)), step(0.88, fract(uv.y * 10.0 - t * 0.12)));
	float pulse = 0.5 + 0.5 * sin(t * 1.6 + uv.y * 6.0);
	vec3 locked = vec3(0.07, 0.02, 0.12) + vec3(0.55, 0.16, 0.95) * grid * (0.25 + 0.15 * pulse) + vec3(0.7, 0.25, 1.2) * edge * 0.6;
	float la = 0.3 + 0.25 * grid + 0.3 * edge;
	// Open: twin swirls, a bright core, spiralling stars.
	float sw = 0.5 + 0.5 * sin(a * 3.0 + r * 2.4 - t * 2.6);
	float sw2 = 0.5 + 0.5 * sin(a * 5.0 - r * 3.2 + t * 1.8);
	vec3 col = vec3(0.015, 0.025, 0.09);
	col += vec3(0.1, 0.85, 1.0) * pow(sw, 3.0) * 0.9;
	col += vec3(0.75, 0.25, 1.5) * pow(sw2, 4.0) * 0.75;
	col += vec3(0.7, 1.4, 1.6) * (1.0 - smoothstep(0.0, 1.2, r)) * 0.45;
	vec2 sm = rot(m, t * 0.5 / (0.5 + r)) * 3.2;
	vec2 cell = floor(sm);
	float h = hash(cell);
	vec2 f = fract(sm) - 0.5;
	float star = step(0.82, h) * step(length(f), 0.22) * (0.55 + 0.45 * sin(t * (2.0 + h * 5.0) + h * 30.0));
	col += vec3(1.8, 1.8, 2.2) * star;
	col += vec3(0.5, 1.6, 1.9) * edge * 0.9;
	ALBEDO = mix(locked, col, power);
	ALPHA = clamp(mix(la, 0.95, power), 0.0, 1.0);
}
"""

func build() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(width, height)
	_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	_mat.shader = sh
	_mat.set_shader_parameter("size_m", Vector2(width, height))
	_mat.set_shader_parameter("px", Vector2(width * 8.0, height * 8.0))
	var mi := MeshInstance3D.new()
	mi.name = "PortalSurface"
	mi.mesh = q
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.65, 0.3, 1.0)
	_light.light_energy = 0.9
	_light.omni_range = 9.0
	_light.omni_attenuation = 1.3
	_light.light_cull_mask = 1 | (1 << 3)
	add_child(_light)
	_motes = CPUParticles3D.new()
	_motes.amount = 36
	_motes.lifetime = 2.4
	_motes.emitting = false
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_motes.emission_box_extents = Vector3(width * 0.42, height * 0.42, 0.15)
	_motes.direction = Vector3.UP
	_motes.spread = 60.0
	_motes.gravity = Vector3.ZERO
	_motes.initial_velocity_min = 0.2
	_motes.initial_velocity_max = 0.7
	_motes.orbit_velocity_min = 0.05
	_motes.orbit_velocity_max = 0.15
	var mb := BoxMesh.new()
	mb.size = Vector3.ONE * 0.07
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_color = Color(0.9, 1.9, 2.1)
	mb.material = mm
	_motes.mesh = mb
	add_child(_motes)
	_build_pylons()
	_sfx = AudioStreamPlayer.new()
	_sfx.stream = _make_chime()
	_sfx.volume_db = -3.0
	_sfx.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	add_child(_sfx)

## A floating crystal over each pylon (spots in hall space; this node's position is set before build), dark until its quarter of
## the mobs is cleared.
func _build_pylons() -> void:
	var cm := BoxMesh.new()
	cm.size = Vector3(0.34, 0.34, 0.34)
	for p in pylon_spots:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.16, 0.12, 0.2)
		m.roughness = 0.3
		m.metallic = 0.2
		m.emission_enabled = true
		m.emission = Color(0.5, 0.25, 0.8)
		m.emission_energy_multiplier = 0.25
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = m
		mi.rotation = Vector3(PI * 0.25, 0.0, PI * 0.25)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = p - position + Vector3(0.0, 0.45, 0.0)
		add_child(mi)
		_crystals.append(mi)
		_crystal_mats.append(m)
		var l := OmniLight3D.new()
		l.light_color = Color(0.3, 1.0, 0.95)
		l.light_energy = 0.0
		l.omni_range = 4.0
		l.light_cull_mask = 1 | (1 << 3)
		l.position = mi.position
		add_child(l)
		_crystal_lights.append(l)

## f = share of mobs cleared (0..1): one more pylon crystal lights per quarter.
func set_progress(f: float) -> void:
	var want := clampi(int(floor(f * float(_crystals.size()) + 0.0001)), 0, _crystals.size())
	while _lit < want:
		var i := _lit
		_lit += 1
		var m := _crystal_mats[i]
		var tw := create_tween().set_parallel(true)
		tw.tween_property(m, "emission", Color(0.35, 1.9, 1.8), 0.6)
		tw.tween_property(m, "emission_energy_multiplier", 2.2, 0.6)
		tw.tween_property(_crystal_lights[i], "light_energy", 1.2, 0.6)
	if _light != null and power < 0.01:
		_light.light_energy = 0.9 + 0.5 * f

func open() -> void:
	set_progress(1.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "power", 1.0, 2.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_light, "light_energy", 3.2, 2.0)
	tw.tween_property(_light, "light_color", Color(0.4, 0.95, 1.0), 2.0)
	tw.tween_property(_light, "omni_range", 12.0, 2.0)
	_motes.emitting = true
	if _sfx != null:
		_sfx.play()

func _process(delta: float) -> void:
	_time += delta
	if _mat != null:
		_mat.set_shader_parameter("power", power)
	for i in _crystals.size():
		var c := _crystals[i]
		c.rotation.y += delta * (1.6 if i < _lit else 0.4)
		c.position.y = pylon_spots[i].y - position.y + 0.45 + sin(_time * 1.8 + i * 1.6) * 0.06

## Rising four-note chime over a low swell and a shimmer, made in code (no audio files): the portal-open cue.
func _make_chime() -> AudioStreamWAV:
	var rate := 22050
	var dur := 1.9
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var notes := [659.25, 830.61, 987.77, 1318.5]
	var seed_v := 12345
	for i in n:
		var t := float(i) / float(rate)
		var v := 0.0
		for k in notes.size():
			var t0 := 0.12 * k
			if t >= t0:
				var tt := t - t0
				var env := minf(tt / 0.008, 1.0) * exp(-tt * 3.2)
				var fq: float = notes[k]
				v += (sin(TAU * fq * tt) + 0.35 * sin(TAU * fq * 2.0 * tt) + 0.12 * sin(TAU * fq * 3.01 * tt)) * env * 0.22
		var sweep := 70.0 + 110.0 * minf(t / 1.2, 1.0)
		v += sin(TAU * sweep * t + 3.0 * sin(TAU * 0.7 * t)) * 0.28 * minf(t / 0.3, 1.0) * exp(-t * 1.4)
		seed_v = (seed_v * 1103515245 + 12345) & 0x7fffffff
		var noise := float(seed_v % 2000) / 1000.0 - 1.0
		v += noise * 0.05 * sin(PI * minf(t / 1.6, 1.0)) * (0.5 + 0.5 * sin(TAU * 9.0 * t))
		v = clampf(v, -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w
