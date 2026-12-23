extends Node3D
## Breaking waves for the Cyborg Pirate Captain fight (island_car_1). Made by pirate_boss_cinematics.gd beside the wave barrier.
## While the barrier stands, swells peel off the inside of the wave wall, roll in over the shallows, pitch over and crash on the
## beach in a burst of spray; a sheet of foam then runs up the sand and drains back. Looks and sound only: nothing in here moves
## or hurts anyone. The owner asks crest_swept() whether a breaker has just come down on Space Nomad and does the carrying
## itself. The owner sets the tunables below before setup() and flips `running` with the barrier. This node sits on the island
## centre, just under the sea surface, like the barrier ring.

const STEPS := 240 # shoreline samples round the island (1.5 degrees each)
const WASH_ROWS := 10
const WASH_SEA := 1.0 # the foam sheet starts this far out from the shoreline (m)
const CRASH_IN := 1.2 # the crest comes down this far inside the shoreline (m)
const COLLAPSE_TIME := 0.6
const WASH_UP := 1.0
const WASH_HOLD := 0.25
const WASH_DRAIN := 1.9
const FACE_LEAD := 1.0 # the steep face runs this far ahead of the crest line (m)
## Breaker cross-section, one unbroken line from the back of the swell, over the crest, round the lip (outer skin out to the tip,
## inner skin back) and down the hollow face to its foot: [offset out from the crest line (m), height share, crest 0..1, lip 0..1,
## inner skin 0/1]. All lip rows start on the crest; the shader rolls them over as the wave breaks.
const ROWS := [[5.4, 0.0, 0.0, 0.0, 0.0], [3.6, 0.18, 0.15, 0.0, 0.0], [2.4, 0.42, 0.4, 0.0, 0.0], [1.5, 0.68, 0.65, 0.0, 0.0],
		[0.8, 0.88, 0.85, 0.0, 0.0], [0.35, 0.97, 0.95, 0.0, 0.0], [0.0, 1.0, 1.0, 0.0, 0.0],
		[0.0, 1.0, 1.0, 0.17, 0.0], [0.0, 1.0, 1.0, 0.33, 0.0], [0.0, 1.0, 1.0, 0.5, 0.0], [0.0, 1.0, 1.0, 0.67, 0.0],
		[0.0, 1.0, 1.0, 0.83, 0.0], [0.0, 1.0, 1.0, 1.0, 0.0],
		[0.0, 1.0, 1.0, 1.0, 1.0], [0.0, 1.0, 1.0, 0.8, 1.0], [0.0, 1.0, 1.0, 0.6, 1.0], [0.0, 1.0, 1.0, 0.4, 1.0], [0.0, 1.0, 1.0, 0.2, 1.0],
		[-0.15, 0.94, 0.94, 0.0, 0.0], [-0.38, 0.8, 0.8, 0.0, 0.0], [-0.65, 0.62, 0.62, 0.0, 0.0], [-0.95, 0.42, 0.42, 0.0, 0.0],
		[-1.3, 0.24, 0.24, 0.0, 0.0], [-1.7, 0.11, 0.11, 0.0, 0.0], [-2.2, 0.04, 0.04, 0.0, 0.0], [-2.9, 0.0, 0.0, 0.0, 0.0]]

## Master switch, seconds between breakers (somewhere round the island), crest height (m), roll-in speed (m/s), width of one
## breaker (degrees of shoreline), how far the foam runs up the beach (m), crash loudness (dB) and water murk (0 clear .. 1 dark).
var enabled: bool = true
var interval: float = 1.0
var wave_height: float = 4.0
var wave_speed: float = 3.8
var arc_degrees: float = 56.0
var wash_reach: float = 6.0
var volume_db: float = -12.0
var murk: float = 0.8
## Breakers only start while this is true (the barrier is standing). Waves already rolling always finish.
var running: bool = false
## 1 = the normal sea. Higher = taller and more frequent (the tide phase).
var intensity: float = 1.0

class Breaker:
	var holder: Node3D
	var wave: MeshInstance3D
	var wave_mat: ShaderMaterial
	var wash: MeshInstance3D
	var wash_mat: ShaderMaterial
	var t: float = 0.0
	var roll: float = 1.0
	var dist: float = 5.0
	var height: float = 3.0
	var i0: int = 0
	var mid_i: int = 0
	var cols: int = 30
	var face_prev: float = 0.0 # where the face is, in metres out from the shoreline (last frame / now)
	var face_now: float = 0.0
	var standing: bool = false # tall enough to knock someone over
	var swept: bool = false
	var crashed: bool = false
	var line: PackedVector3Array = PackedVector3Array()
	var mid: Vector3 = Vector3.ZERO

var _ok: bool = false
var _water_local: float = 0.05
var _start_out: float = 4.7
var _shore: PackedFloat32Array = PackedFloat32Array()
var _wash_y: PackedFloat32Array = PackedFloat32Array()
var _foam: Texture2D
var _wave_shader: Shader
var _wash_shader: Shader
var _puff: QuadMesh
var _ramp: Gradient
var _crash_snd: AudioStreamWAV
var _clock: float = 0.6
var _live: Array[Breaker] = []
var _rng := RandomNumberGenerator.new()

## `center` = island centre (world), `shore` = Callable(angle) -> shoreline radius, `ground` = Callable(x, z) -> ground height,
## `start_out` = how far outside the shoreline the crest starts (inside the wave wall's body, so it grows out of the wall).
func setup(center: Vector3, water_y: float, shore: Callable, ground: Callable, start_out: float, foam: Texture2D) -> void:
	_rng.randomize()
	_foam = foam
	_start_out = maxf(start_out, 1.5)
	_water_local = water_y - position.y
	_shore.resize(STEPS)
	_wash_y.resize(STEPS * WASH_ROWS)
	for i in STEPS:
		var a := TAU * float(i) / float(STEPS)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var r := float(shore.call(a))
		_shore[i] = r
		for j in WASH_ROWS:
			var p := center + dir * (r + lerpf(WASH_SEA, -wash_reach, float(j) / float(WASH_ROWS - 1)))
			_wash_y[i * WASH_ROWS + j] = maxf(float(ground.call(p.x, p.z)), water_y) + 0.06 - position.y
	_make_shaders()
	_make_puff()
	_make_crash_sound()
	_ok = true

func _make_shaders() -> void:
	_wave_shader = Shader.new()
	_wave_shader.code = "
shader_type spatial;
// Solid water (alpha scissor, so it sorts cleanly against the see-through wave wall) that melts away as lace once it has broken.
render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx, shadows_disabled;
uniform float travel = 0.0;   // metres rolled in toward the island
uniform float rise = 1.0;     // 0..1 height
uniform float curl = 0.0;     // 0..1 the lip rolling over
uniform float collapse = 0.0; // 0..1 fallen into white water
uniform float dissolve = 0.0; // 0..1 melting away
uniform float reach = 1.0;    // radius of the rolling lip (m)
uniform float murk = 0.8;
uniform float seed = 0.0;
uniform float straight = 0.0; // 1 = a straight wave running toward local +z (make_runner) instead of a ring closing on the centre
uniform sampler2D foam_tex : source_color, repeat_enable;
varying float crest;
varying float fallen;
varying float lipped;
void vertex() {
	vec2 dir = mix(VERTEX.xz / max(length(VERTEX.xz), 0.001), vec2(0.0, -1.0), straight);
	float a = mix(atan(VERTEX.z, VERTEX.x), VERTEX.x * 0.03, straight);
	crest = COLOR.r;
	float ends = COLOR.b;
	float lip = COLOR.g;
	float is_lip = step(0.01, lip);
	// A crest line is never even, and it does not break all at once.
	float lump = 0.87 + 0.09 * sin(a * 9.0 + seed) + 0.04 * sin(a * 22.0 - seed * 1.7 + TIME * 0.9);
	float local = clamp(collapse * 1.4 - 0.4 * (0.5 + 0.5 * sin(a * 13.0 + seed * 2.3)), 0.0, 1.0);
	fallen = local;
	float c = curl * ends * (0.78 + 0.22 * sin(a * 7.0 + seed * 1.3));
	lipped = is_lip * c;
	float r = reach * rise * lump;
	// the top of the wave outruns its foot (the face stands up and hollows), then the lip rolls over and down in front of it
	float lean = crest * crest * crest * c * r * 1.7;
	float phi = lip * c * 2.6 + local * lip * 0.9;
	float rho = r * mix(1.0, 0.78, COLOR.a);
	vec2 arc = (vec2(sin(phi), cos(phi)) * rho - vec2(0.0, r)) * is_lip * (1.0 - local);
	float h = VERTEX.y * rise * lump * ends + arc.y * ends;
	// broken: it drops into a low, lumpy bore of white water that runs on up the beach
	float churn = 0.13 + 0.06 * sin(a * 40.0 + seed * 3.0 + TIME * 6.0) + 0.04 * sin(a * 17.0 - TIME * 4.0 + crest * 6.0);
	VERTEX.xz -= dir * (travel + lean * (1.0 - local) + arc.x + local * reach * 1.6);
	VERTEX.y = h * mix(1.0, churn, local);
	vec3 n_lip = (vec3(-dir.x, 0.0, -dir.y) * sin(phi) + vec3(0.0, cos(phi), 0.0)) * (1.0 - 2.0 * COLOR.a);
	NORMAL = normalize(mix(mix(NORMAL, n_lip, is_lip), vec3(0.0, 1.0, 0.0), local * 0.7));
}
void fragment() {
	vec2 uv = vec2(UV.x + seed, UV.y * 2.0 - TIME * 0.45);
	float f = texture(foam_tex, uv).r;
	float f2 = texture(foam_tex, uv * 2.7 + vec2(0.3, TIME * 0.22)).r;
	float foam = smoothstep(0.78, 1.05, crest * (0.8 + 0.2 * curl) + f * 0.45) + 0.5 * smoothstep(0.8, 1.0, f2 * crest + 0.2 * (1.0 - UV.y));
	// streaks dragged down the face as it steepens, a torn white lip, then everything churns white
	foam += curl * 0.6 * smoothstep(0.5, 0.9, f2) * smoothstep(0.15, 0.6, crest);
	foam = max(foam, lipped * (0.55 + 0.6 * max(f, f2)));
	foam = clamp(max(foam, fallen * (0.7 + 0.3 * max(f, f2))), 0.0, 1.0);
	vec3 deep = vec3(0.02, 0.3, 0.4);
	vec3 teal = vec3(0.12, 0.72, 0.74);
	vec3 water = mix(deep, teal, smoothstep(0.1, 0.9, crest));
	water = mix(water, vec3(0.015, 0.06, 0.07), murk);
	// white water is not flat white: shadowed blue-grey between the bright lace
	vec3 white = mix(vec3(0.92, 1.0, 1.0), mix(vec3(0.74, 0.88, 0.9), vec3(0.96, 1.0, 1.0), smoothstep(0.08, 0.7, max(f, f2))), max(fallen, lipped * 0.6));
	ALBEDO = mix(water, white, foam);
	// (froth scatters light, so its shadowed side never goes grey)
	EMISSION = vec3(0.03, 0.4, 0.45) * (0.25 + crest) * (1.0 - foam) * 0.6 * (1.0 - murk * 0.7) + vec3(0.16, 0.19, 0.2) * foam * max(fallen, lipped);
	ROUGHNESS = mix(0.08, 0.6, foam);
	SPECULAR = 0.7;
	// lit from whichever side it is seen
	vec3 n = normalize(NORMAL);
	NORMAL = dot(n, VIEW) < 0.0 ? -n : n;
	// white water is lace with the ground showing through, and the lace thins until nothing is left
	float lace = max(f, f2 * 0.8);
	float need = max(fallen * 0.16, dissolve * 1.15 - 0.12);
	ALPHA = clamp(0.52 + (lace - need) * 4.0, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
"
	_wash_shader = Shader.new()
	_wash_shader.code = "
shader_type spatial;
// The sheet of foam a broken wave sends up the beach. UV.y: 0 at the sea edge, 1 at the top of the run. UV.x: along the shore.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float front = 0.0; // 0..1 how far up the beach the water has run
uniform float drain = 0.0; // 0..1 sliding back and soaking away
uniform float murk = 0.8;
uniform float seed = 0.0;
uniform sampler2D foam_tex : source_color, repeat_enable;
varying float ends;
void vertex() {
	ends = COLOR.b;
}
void fragment() {
	float blot = smoothstep(0.05, 0.5, texture(foam_tex, vec2(UV.x * 0.23 + seed * 0.37, 0.31)).b);
	float slip = drain * 0.28;
	vec2 uv = vec2(UV.x + seed, UV.y * 0.9);
	float lace = texture(foam_tex, uv + vec2(0.0, slip - front * 0.5)).r;
	float lace2 = texture(foam_tex, uv * 2.1 + vec2(0.4, slip * 1.6 - front * 0.8)).r;
	float l = max(lace, lace2 * 0.8);
	// ragged leading edge: some tongues run further than others
	float lead = front * mix(0.55, 1.0, blot) * smoothstep(0.0, 0.5, ends) + (lace2 - 0.3) * 0.05 * front;
	float inside = 1.0 - smoothstep(lead - 0.03, lead + 0.005, UV.y);
	float rim = smoothstep(lead - 0.2, lead - 0.02, UV.y) * inside;
	float thin = clamp(drain * 1.3 - l * 0.4, 0.0, 1.0); // bubbles burst, the lace goes last
	float foam = rim * (0.62 + 0.6 * l) * (1.0 - smoothstep(0.0, 0.7, drain));
	foam += inside * smoothstep(0.2 + 0.55 * thin, 0.72 + 0.28 * thin, l) * (1.0 - thin);
	foam = clamp(foam, 0.0, 1.0);
	float film = inside * (1.0 - drain * drain) * 0.5;
	vec3 water = mix(vec3(0.05, 0.42, 0.45), vec3(0.015, 0.06, 0.07), murk);
	ALBEDO = mix(water, vec3(0.93, 0.98, 0.98), foam);
	ROUGHNESS = mix(0.06, 0.7, foam);
	SPECULAR = 0.6;
	ALPHA = clamp(max(foam, film), 0.0, 1.0) * smoothstep(0.0, 0.14, UV.y);
}
"

func _make_puff() -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.65, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0.1), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	_puff = QuadMesh.new()
	_puff.material = mat
	_ramp = Gradient.new()
	_ramp.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	_ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])

## Code-made crash: the thump of the falling lip, then a long hiss of foam.
func _make_crash_sound() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var rate := 22050
	var n := int(rate * 2.1)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lo := 0.0
	var mid := 0.0
	for i in n:
		var u := float(i) / float(n)
		var nz := randf() - 0.5
		lo = lerpf(lo, nz, 0.045)
		mid = lerpf(mid, nz, 0.3)
		var thump := minf(u * 40.0, 1.0) * pow(1.0 - u, 5.0)
		var hiss := smoothstep(0.0, 0.1, u) * pow(1.0 - u, 1.8) * (0.85 + 0.15 * sin(u * 23.0))
		data.encode_s16(i * 2, int(clampf(lo * 5.5 * thump + mid * 1.1 * hiss + nz * 0.1 * hiss, -1.0, 1.0) * 30000.0))
	_crash_snd = AudioStreamWAV.new()
	_crash_snd.format = AudioStreamWAV.FORMAT_16_BITS
	_crash_snd.mix_rate = rate
	_crash_snd.data = data

func _dir(i: int) -> Vector3:
	var a := TAU * float(i % STEPS) / float(STEPS)
	return Vector3(cos(a), 0.0, sin(a))

func _wave_mesh(i0: int, cols: int, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := ROWS.size()
	for c in cols + 1:
		var idx := (i0 + c) % STEPS
		var dir := _dir(idx)
		var u := float(c) / float(cols)
		var ends := smoothstep(0.0, 0.22, minf(u, 1.0 - u))
		var base := _shore[idx] + _start_out
		for j in rows:
			var q: Array = ROWS[j]
			st.set_color(Color(float(q[2]), float(q[3]), ends, float(q[4])))
			st.set_uv(Vector2(float(c) * 0.22, float(j) / float(rows - 1)))
			st.add_vertex(dir * (base + float(q[0])) + Vector3(0.0, float(q[1]) * height, 0.0))
	for c in cols:
		for j in rows - 1:
			var a0 := c * rows + j
			var b0 := (c + 1) * rows + j
			for k: int in [a0, a0 + 1, b0, b0, a0 + 1, b0 + 1]:
				st.add_index(k)
	st.generate_normals()
	return st.commit()

## A straight stretch of breaker for the owner to drive itself (the wave that carries Space Nomad across the island): the crest
## lies along local x and it travels toward local +z. Returns [MeshInstance3D (not in the tree yet), its ShaderMaterial]; set
## the material's rise / curl / collapse / dissolve (0..1) to play it.
func make_runner(length: float, height: float) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := ROWS.size()
	var cols := clampi(int(length / 0.7), 8, 48)
	for c in cols + 1:
		var u := float(c) / float(cols)
		var ends := smoothstep(0.0, 0.3, minf(u, 1.0 - u))
		for j in rows:
			var q: Array = ROWS[j]
			st.set_color(Color(float(q[2]), float(q[3]), ends, float(q[4])))
			st.set_uv(Vector2(u * length * 0.25, float(j) / float(rows - 1)))
			st.add_vertex(Vector3((u - 0.5) * length, float(q[1]) * height, -float(q[0])))
	for c in cols:
		for j in rows - 1:
			var a0 := c * rows + j
			var b0 := (c + 1) * rows + j
			for k: int in [a0, a0 + 1, b0, b0, a0 + 1, b0 + 1]:
				st.add_index(k)
	st.generate_normals()
	var mat := ShaderMaterial.new()
	mat.shader = _wave_shader
	mat.set_shader_parameter("straight", 1.0)
	mat.set_shader_parameter("murk", murk)
	mat.set_shader_parameter("seed", _rng.randf() * 40.0)
	mat.set_shader_parameter("reach", height * 0.26)
	mat.set_shader_parameter("rise", 0.0)
	mat.set_shader_parameter("foam_tex", _foam)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = height * 2.0
	return [mi, mat]

func _wash_mesh(i0: int, cols: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in cols + 1:
		var idx := (i0 + c) % STEPS
		var dir := _dir(idx)
		var u := float(c) / float(cols)
		var ends := smoothstep(0.0, 0.3, minf(u, 1.0 - u))
		for j in WASH_ROWS:
			var v := float(j) / float(WASH_ROWS - 1)
			st.set_color(Color(1.0, 1.0, ends))
			st.set_uv(Vector2(float(c) * 0.19, v))
			st.set_normal(Vector3.UP)
			st.add_vertex(dir * (_shore[idx] + lerpf(WASH_SEA, -wash_reach, v)) + Vector3(0.0, _wash_y[idx * WASH_ROWS + j], 0.0))
	for c in cols:
		for j in WASH_ROWS - 1:
			var a0 := c * WASH_ROWS + j
			var b0 := (c + 1) * WASH_ROWS + j
			for k: int in [a0, a0 + 1, b0, b0, a0 + 1, b0 + 1]:
				st.add_index(k)
	return st.commit()

## A stretch of shore with no breaker on it right now (-1 = the whole shoreline is busy).
func _free_stretch(cols: int) -> int:
	for attempt in 8:
		var i0 := _rng.randi_range(0, STEPS - 1)
		var mid := i0 + cols / 2
		var clear := true
		for b: Breaker in _live:
			var d := absi(posmod(mid - b.mid_i + STEPS / 2, STEPS) - STEPS / 2)
			if d < (cols + b.cols) / 2 - 2:
				clear = false
				break
		if clear:
			return i0
	return -1

## Starts one breaker. `at_angle` (radians round the island centre) picks the middle of it; leave it out for a free stretch.
func spawn(at_angle: float = NAN) -> bool:
	if not _ok:
		return false
	var cols := clampi(int(round(arc_degrees * _rng.randf_range(0.8, 1.2) / (360.0 / float(STEPS)))), 8, STEPS / 2)
	var i0 := _free_stretch(cols) if is_nan(at_angle) else posmod(int(round(at_angle / TAU * float(STEPS))) - cols / 2, STEPS)
	if i0 < 0:
		return false
	var b := Breaker.new()
	b.cols = cols
	b.i0 = i0
	b.mid_i = (i0 + cols / 2) % STEPS
	b.face_now = _start_out - FACE_LEAD
	b.face_prev = b.face_now
	b.height = maxf(wave_height, 0.3) * clampf(intensity, 0.5, 2.0) * _rng.randf_range(0.85, 1.15)
	b.dist = _start_out + CRASH_IN
	b.roll = b.dist / maxf(wave_speed, 0.5)
	b.holder = Node3D.new()
	add_child(b.holder)
	var seed_v := _rng.randf() * 40.0
	b.wave_mat = ShaderMaterial.new()
	b.wave_mat.shader = _wave_shader
	b.wave_mat.set_shader_parameter("murk", murk)
	b.wave_mat.set_shader_parameter("seed", seed_v)
	b.wave_mat.set_shader_parameter("reach", b.height * 0.26)
	b.wave_mat.set_shader_parameter("rise", 0.0)
	b.wave_mat.set_shader_parameter("foam_tex", _foam)
	b.wave = MeshInstance3D.new()
	b.wave.mesh = _wave_mesh(i0, cols, b.height)
	b.wave.material_override = b.wave_mat
	b.wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the shader moves it a long way from where the mesh was built
	b.wave.extra_cull_margin = b.dist + wash_reach + b.height * 2.0
	b.holder.add_child(b.wave)
	b.wash_mat = ShaderMaterial.new()
	b.wash_mat.shader = _wash_shader
	b.wash_mat.set_shader_parameter("murk", murk)
	b.wash_mat.set_shader_parameter("seed", seed_v * 0.7)
	b.wash_mat.set_shader_parameter("foam_tex", _foam)
	b.wash = MeshInstance3D.new()
	b.wash.mesh = _wash_mesh(i0, cols)
	b.wash.material_override = b.wash_mat
	b.wash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.wash.visible = false
	b.holder.add_child(b.wash)
	# where the crest comes down: spray rises along this line
	for c in range(2, cols - 1):
		var idx := (i0 + c) % STEPS
		b.line.append(_dir(idx) * (_shore[idx] - CRASH_IN - 0.4) + Vector3(0.0, _water_local + 0.3, 0.0))
	b.mid = _dir(b.mid_i) * (_shore[b.mid_i] - CRASH_IN) + Vector3(0.0, _water_local + 0.5, 0.0)
	_live.append(b)
	return true

## True, once per breaker, when a standing breaker's face has just come down on this point (or the point has walked into it).
## `local` = the point's position relative to the island centre.
func crest_swept(local: Vector3) -> bool:
	if not _ok or _live.is_empty():
		return false
	var f := fposmod(atan2(local.z, local.x), TAU) / TAU * float(STEPS)
	var i := int(f) % STEPS
	var out := Vector2(local.x, local.z).length() - lerpf(_shore[i], _shore[(i + 1) % STEPS], f - floor(f))
	for b: Breaker in _live:
		if b.swept or not b.standing:
			continue
		# not under the low, tapering ends
		var c := posmod(i - b.i0, STEPS)
		var margin := maxi(int(float(b.cols) * 0.14), 2)
		if c < margin or c > b.cols - margin:
			continue
		if out >= b.face_now and out <= maxf(b.face_prev, b.face_now + 2.2):
			b.swept = true
			return true
	return false

func _process(delta: float) -> void:
	if running and enabled and _ok and interval > 0.0:
		_clock -= delta
		if _clock <= 0.0:
			_clock = interval / clampf(intensity, 0.5, 2.0) * _rng.randf_range(0.7, 1.35) if spawn() else 0.3
	if _live.is_empty():
		return
	var keep: Array[Breaker] = []
	for b: Breaker in _live:
		b.t += delta
		var k := clampf(b.t / b.roll, 0.0, 1.0)
		var tc := b.t - b.roll
		var fall := clampf(tc / COLLAPSE_TIME, 0.0, 1.0)
		var gone := clampf((tc - COLLAPSE_TIME * 0.55) / 1.4, 0.0, 1.0)
		# it rolls in, and once it has broken the white water runs on up the beach
		var run := clampf(tc / (COLLAPSE_TIME + 1.3), 0.0, 1.0)
		var travel := b.dist * lerpf(k, k * k, 0.25) + wash_reach * 0.5 * (1.0 - (1.0 - run) * (1.0 - run))
		b.face_prev = b.face_now
		b.face_now = _start_out - travel - FACE_LEAD
		b.standing = k > 0.3 and tc < COLLAPSE_TIME
		if gone < 1.0:
			# it shoals as it comes in: taller and steeper, then the lip goes over
			b.wave_mat.set_shader_parameter("travel", travel)
			b.wave_mat.set_shader_parameter("rise", smoothstep(0.0, 0.35, k) * lerpf(0.72, 1.0, smoothstep(0.25, 0.9, k)))
			b.wave_mat.set_shader_parameter("curl", smoothstep(0.4, 1.0, k))
			b.wave_mat.set_shader_parameter("collapse", fall * fall * (3.0 - 2.0 * fall))
			b.wave_mat.set_shader_parameter("dissolve", gone)
		elif b.wave.visible:
			b.wave.visible = false
		if tc >= 0.0:
			if not b.crashed:
				b.crashed = true
				_crash(b)
			var up := clampf((tc - 0.12) / WASH_UP, 0.0, 1.0)
			b.wash.visible = up > 0.0
			b.wash_mat.set_shader_parameter("front", 1.0 - pow(1.0 - up, 2.4))
			b.wash_mat.set_shader_parameter("drain", clampf((tc - 0.12 - WASH_UP - WASH_HOLD) / WASH_DRAIN, 0.0, 1.0))
			if tc > 0.12 + WASH_UP + WASH_HOLD + WASH_DRAIN:
				b.holder.queue_free()
				continue
		keep.append(b)
	_live = keep

func _crash(b: Breaker) -> void:
	var s := b.height / 4.0
	# the cloud of spray thrown up along the line, drifting inland
	var n := float(b.line.size())
	var plume := _spray(b, int(clampf(n * 5.0, 30.0, 320.0)), 1.5, 0.82)
	plume.direction = Vector3.UP
	plume.spread = 34.0
	plume.initial_velocity_min = 2.5 * s
	plume.initial_velocity_max = 8.5 * s
	plume.gravity = Vector3(0.0, -11.0, 0.0)
	plume.radial_accel_min = -7.0
	plume.radial_accel_max = -3.0
	plume.scale_amount_min = 1.1 * s
	plume.scale_amount_max = 3.2 * s
	plume.color = Color(0.93, 1.0, 1.0, 0.2)
	plume.emitting = true
	# flung droplets
	var drops := _spray(b, int(clampf(n * 6.0, 30.0, 360.0)), 1.2, 0.9)
	drops.direction = Vector3.UP
	drops.spread = 42.0
	drops.initial_velocity_min = 4.0 * s
	drops.initial_velocity_max = 12.0 * s
	drops.gravity = Vector3(0.0, -16.0, 0.0)
	drops.radial_accel_min = -9.0
	drops.radial_accel_max = -4.0
	drops.scale_amount_min = 0.07
	drops.scale_amount_max = 0.24
	drops.color = Color(0.95, 1.0, 1.0, 0.85)
	drops.emitting = true
	# the mist that hangs over the white water
	var mist := _spray(b, int(clampf(n * 1.6, 12.0, 90.0)), 2.6, 0.6)
	mist.direction = Vector3.UP
	mist.spread = 60.0
	mist.initial_velocity_min = 0.6
	mist.initial_velocity_max = 2.4 * s
	mist.gravity = Vector3(0.0, -1.2, 0.0)
	mist.radial_accel_min = -2.5
	mist.radial_accel_max = -0.5
	mist.scale_amount_min = 3.0 * s
	mist.scale_amount_max = 6.0 * s
	mist.color = Color(0.9, 0.98, 1.0, 0.09)
	mist.emitting = true
	if _crash_snd != null:
		var p := AudioStreamPlayer3D.new()
		p.stream = _crash_snd
		p.volume_db = volume_db + _rng.randf_range(-2.0, 1.0)
		p.pitch_scale = _rng.randf_range(0.8, 1.12)
		p.unit_size = 18.0
		p.max_distance = 140.0
		p.position = b.mid
		b.holder.add_child(p)
		p.play()

func _spray(b: Breaker, amount: int, life: float, burst: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = burst
	p.amount = amount
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	p.emission_points = b.line
	p.color_ramp = _ramp
	p.mesh = _puff
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# drawn after the see-through wave wall behind it
	p.sorting_offset = 90.0
	b.holder.add_child(p)
	return p
