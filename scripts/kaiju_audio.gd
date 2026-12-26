extends RefCounted
## Kaiju Car: the sounds of the fight, synthesised once when the car loads (the project has no monster, collapse
## or storm recordings). Every function returns an AudioStreamWAV.

const RATE := 16000

static func _wav(data: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var peak := 0.001
	for v in data:
		peak = maxf(peak, absf(v))
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	var k := 0.92 / peak
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i] * k, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = data.size()
	return w

## Low-passed noise: `smooth` 0..1, higher = duller.
static func _noise(n: int, smooth: float, seed_value: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	for i in n:
		y += (rng.randf_range(-1.0, 1.0) - y) * (1.0 - smooth)
		out[i] = y
	return out

## The roar: a torn metallic shriek falling into a chest-deep growl.
static func roar(seconds: float = 3.2, seed_value: int = 11) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var grit := _noise(n, 0.55, seed_value)
	var slow := _noise(n, 0.9992, seed_value + 3)
	var p1 := 0.0
	var p2 := 0.0
	var p3 := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f_hi := lerpf(520.0, 210.0, pow(t, 0.6)) * (1.0 + 0.06 * sin(t * 90.0) + slow[i] * 3.0)
		var f_lo := lerpf(95.0, 46.0, t) * (1.0 + slow[i] * 2.0)
		p1 += f_hi / RATE
		p2 += f_hi * 1.498 / RATE
		p3 += f_lo / RATE
		var shriek := (fposmod(p1, 1.0) * 2.0 - 1.0) * 0.6 + sin(TAU * p2) * 0.4
		var growl := signf(sin(TAU * p3)) * 0.55 + sin(TAU * p3 * 0.5) * 0.6
		var rattle := 0.55 + 0.45 * sin(TAU * 31.0 * t * seconds + sin(t * 40.0))
		var env := smoothstep(0.0, 0.05, t) * pow(1.0 - t, 0.75)
		var mix := shriek * (1.0 - t) * 0.9 + growl * (0.35 + 0.65 * t) + grit[i] * (0.5 + 0.5 * t)
		out[i] = tanh(mix * rattle * 2.4) * env
	return _wav(out)

## A footfall: a deep thump with gravel in it.
static func thud(seconds: float = 1.1, seed_value: int = 5) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var grit := _noise(n, 0.82, seed_value)
	var ph := 0.0
	for i in n:
		var t := float(i) / float(n)
		ph += lerpf(78.0, 27.0, pow(t, 0.35)) / RATE
		out[i] = tanh((sin(TAU * ph) * 1.6 + grit[i] * 1.8 * exp(-t * 9.0)) * 1.5) * exp(-t * 4.2)
	return _wav(out)

## A building coming down: a long grinding rumble with cracks in it.
static func rumble(seconds: float = 3.4, seed_value: int = 7) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := _noise(n, 0.975, seed_value)
	var mid := _noise(n, 0.7, seed_value + 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 2
	var crack := 0.0
	for i in n:
		var t := float(i) / float(n)
		if rng.randf() < 0.0009 * (1.0 - t):
			crack = 1.0
		crack *= 0.9975
		var env := smoothstep(0.0, 0.08, t) * pow(1.0 - t, 1.3)
		out[i] = tanh((low[i] * 9.0 + mid[i] * (0.5 + crack * 2.5)) * 1.3) * env
	return _wav(out)

## Thunder: a crack, then the roll.
static func thunder(seconds: float = 3.6, seed_value: int = 9) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := _noise(n, 0.985, seed_value)
	var hi := _noise(n, 0.35, seed_value + 1)
	for i in n:
		var t := float(i) / float(n)
		var crack := hi[i] * exp(-t * 26.0) * 1.4
		var roll := low[i] * 11.0 * exp(-t * 2.6) * (0.55 + 0.45 * sin(t * 23.0 + sin(t * 9.0) * 2.0))
		out[i] = tanh(crack + roll)
	return _wav(out)

## The hyper beam while it burns (loops): a screaming chord over a roar of plasma.
static func beam_loop(seconds: float = 1.6, seed_value: int = 13) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var hiss := _noise(n, 0.3, seed_value)
	var low := _noise(n, 0.97, seed_value + 1)
	for i in n:
		var t := float(i) / float(RATE)
		var chord := sin(TAU * 220.0 * t) + sin(TAU * 331.0 * t) * 0.8 + sin(TAU * 663.0 * t + sin(TAU * 5.0 * t) * 2.0) * 0.6 + sin(TAU * 55.0 * t) * 1.2
		var edge := minf(float(i), float(n - i)) / (0.04 * RATE)
		out[i] = tanh((chord * 0.5 + hiss[i] * 0.9 + low[i] * 5.0) * 1.2) * clampf(edge, 0.0, 1.0)
	# cross-fade the ends so the loop has no click
	return _wav(out, true)

## Rain on the street (loops).
static func rain_loop(seconds: float = 2.4, seed_value: int = 17) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var hiss := _noise(n, 0.18, seed_value)
	var body := _noise(n, 0.9, seed_value + 1)
	var fade := int(0.12 * RATE)
	for i in n:
		out[i] = hiss[i] * 0.55 + body[i] * 1.6
	for i in fade:
		var k := float(i) / float(fade)
		out[i] = out[i] * k + out[n - fade + i] * (1.0 - k)
	out.resize(n - fade)
	return _wav(out, true)

## Steel and glass giving way: a car flattened, a span of the viaduct dropping.
static func crash(seconds: float = 1.3, seed_value: int = 21) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var hi := _noise(n, 0.2, seed_value)
	var low := _noise(n, 0.95, seed_value + 1)
	for i in n:
		var t := float(i) / float(n)
		var ring := sin(TAU * 412.0 * t * seconds) * 0.3 + sin(TAU * 1130.0 * t * seconds) * 0.2
		out[i] = tanh((hi[i] * exp(-t * 7.0) * 1.6 + low[i] * 7.0 * exp(-t * 4.0) + ring * exp(-t * 9.0)) * 1.4)
	return _wav(out)
