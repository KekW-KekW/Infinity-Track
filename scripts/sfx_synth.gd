extends RefCounted
## Procedural sound library used by room_character_sfx_manager.gd (autoload "RoomCharacterSfxManager").
## The project has very few recorded effects, so footsteps, foley, ambience beds and room accents are built here in code,
## the same way other scripts build their own AudioStreamWAV tones. Every function is static and touches no shared state,
## so the manager runs them on WorkerThreadPool threads (no hitch when a car loads).
## A real recording dropped into res://sounds/sfx/ always wins over these (see the README there).
##
##   SfxSynth.footstep(surface, foley_type, seed)  -> short one-shot
##   SfxSynth.cue(name, seed)                      -> character / progression one-shot (CUE_KINDS)
##   SfxSynth.accent(name, seed)                   -> room accent one-shot (ACCENT_KINDS)
##   SfxSynth.bed(name, seed)                      -> seamless looping ambience bed (BED_KINDS)

const ONE_SHOT_RATE := 22050
const BED_RATE := 16000
## Bed loop length in whole seconds (tonal layers use whole-number Hz so they repeat exactly).
const BED_SECONDS := 6
## Crossfade folded into the loop point of the noise layers.
const BED_FADE := 0.5

const SURFACES: PackedStringArray = ["metal", "wood", "stone", "tile", "carpet", "grass", "dirt", "snow", "sand", "water", "ice", "glass"]
const FOLEY_TYPES: PackedStringArray = ["armored", "light", "heavy"]
const CUE_KINDS: PackedStringArray = [
	"jump", "land", "roll", "roll_water", "swim_stroke", "sprint_start", "oc_empty", "oc_ready",
	"hurt_armored", "hurt_light", "shield_hit", "heartbeat", "death",
	"exit_unlock", "exit_lock", "exit_go", "room_enter", "chip_gain", "chest_open", "item_get", "rail_clack",
]
const ACCENT_KINDS: PackedStringArray = [
	"drip", "bubble", "chain", "metal_creak", "wood_creak", "chirp", "insect_trill", "rustle", "spore_puff",
	"chip_click", "card_riffle", "pa_chime", "cart_squeak", "joint_click", "distant_clank", "latch", "groan",
	"chitter", "squelch", "debris", "ice_crack", "hiss", "steam_burst", "arcade_bloop", "warp_whoosh", "wood_knock",
	"flicker_buzz", "gangway_clank", "distant_steps", "stone_echo", "coin_chime", "glass_ting", "torch_flare",
]
const BED_KINDS: PackedStringArray = [
	"train_hum", "rail_rumble", "wind", "wind_howl", "fluoro_buzz", "neon_hum", "machine_hum", "reactor_drone",
	"underwater", "forest_night", "crowd_murmur", "fire_crackle", "lava_bubble", "organic_throb", "room_tone",
	"steam_hiss", "ice_shimmer", "clock_tick", "birds_day",
]
## Cues that loop when played (the manager keeps one player for them).
const LOOPING_CUES: PackedStringArray = ["heartbeat"]

enum { LP, HP, BP }

# =====================================================================================================  buffers / conversion

## Loudness every built sound is levelled to before the manager's volumes apply (mix pass 2026-12-14), so a dense buzz and a
## soft tick with the same peak no longer differ by 10+ dB. Weighted RMS (see _weighted_loudness), in dBFS.
const ONE_SHOT_LOUDNESS_DB := -16.0
const BED_LOUDNESS_DB := -18.0

## loud_target_db < 0: level to that weighted loudness (loudest `window` seconds; 0 = whole sound), never above peak_target.
## loud_target_db = 0: plain peak normalize to peak_target.
static func to_wav(buf: PackedFloat32Array, rate: int, loop: bool = false, peak_target: float = 0.89, loud_target_db: float = 0.0, window: float = 0.4) -> AudioStreamWAV:
	var peak := 0.0001
	for v in buf:
		peak = maxf(peak, absf(v))
	var g := peak_target / peak
	if loud_target_db < 0.0:
		var loud := _weighted_loudness(buf, rate, window)
		g = minf(db_to_linear(loud_target_db) / maxf(loud, 0.000001), g)
	var data := PackedByteArray()
	data.resize(buf.size() * 2)
	for i in buf.size():
		data.encode_s16(i * 2, int(clampf(buf[i] * g, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = buf.size()
	return w

## Rough ear weighting: sub-bass counts less (high-pass 100 Hz) and the 2-5 kHz presence band counts more, like loudness
## meters do. Returns the linear RMS of the loudest `window` seconds (0 = the whole sound).
static func _weighted_loudness(buf: PackedFloat32Array, rate: int, window: float) -> float:
	var w := _filter(buf, rate, HP, 100.0, 0.707)
	w = _add(w, _filter(buf, rate, BP, 3000.0, 0.7), 0.6)
	var n := w.size()
	var win := n if window <= 0.0 else clampi(int(window * rate), 1, n)
	var sum := 0.0
	for i in win:
		sum += w[i] * w[i]
	var best := sum
	for i in range(win, n): # sliding window
		sum += w[i] * w[i] - w[i - win] * w[i - win]
		best = maxf(best, sum)
	return sqrt(maxf(best, 0.0) / float(win))

static func _buf(n: int) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(maxi(n, 1))
	b.fill(0.0)
	return b

static func _white(n: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var b := _buf(n)
	for i in n:
		b[i] = rng.randf() * 2.0 - 1.0
	return b

static func _brown(n: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var b := _buf(n)
	var y := 0.0
	for i in n:
		y = (y + 0.02 * (rng.randf() * 2.0 - 1.0)) / 1.02
		b[i] = y * 3.5
	return b

static func _pink(n: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var b := _buf(n)
	var b0 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	for i in n:
		var w := rng.randf() * 2.0 - 1.0
		b0 = 0.99765 * b0 + w * 0.0990460
		b1 = 0.96300 * b1 + w * 0.2965164
		b2 = 0.57000 * b2 + w * 1.0526913
		b[i] = (b0 + b1 + b2 + w * 0.1848) * 0.25
	return b

## dst += src * gain, starting at sample `offset`. Returns dst (always reassign: b = _add(b, ...)).
static func _add(dst: PackedFloat32Array, src: PackedFloat32Array, gain: float, offset: int = 0) -> PackedFloat32Array:
	var m := mini(src.size(), dst.size() - offset)
	for i in m:
		dst[offset + i] += src[i] * gain
	return dst

static func _mul(dst: PackedFloat32Array, env: PackedFloat32Array) -> PackedFloat32Array:
	for i in mini(dst.size(), env.size()):
		dst[i] *= env[i]
	return dst

## Folds the last `fade` samples over the first ones (equal power) so a noise layer loops without a seam. src has n + fade samples.
static func _loopify(src: PackedFloat32Array, n: int, fade: int) -> PackedFloat32Array:
	var out := _buf(n)
	for i in n:
		out[i] = src[i]
	for i in mini(fade, src.size() - n):
		var t := float(i) / float(fade)
		out[i] = src[i] * sqrt(t) + src[n + i] * sqrt(1.0 - t)
	return out

# =====================================================================================================  filters

static func _coeffs(type: int, rate: int, f: float, q: float) -> PackedFloat32Array:
	var w0 := TAU * clampf(f, 15.0, rate * 0.45) / float(rate)
	var cw := cos(w0)
	var alpha := sin(w0) / (2.0 * maxf(q, 0.05))
	var a0 := 1.0 + alpha
	var c := PackedFloat32Array([0.0, 0.0, 0.0, -2.0 * cw / a0, (1.0 - alpha) / a0])
	match type:
		LP:
			c[0] = (1.0 - cw) * 0.5 / a0
			c[1] = (1.0 - cw) / a0
			c[2] = c[0]
		HP:
			c[0] = (1.0 + cw) * 0.5 / a0
			c[1] = -(1.0 + cw) / a0
			c[2] = c[0]
		_:
			c[0] = alpha / a0
			c[1] = 0.0
			c[2] = -alpha / a0
	return c

static func _filter(src: PackedFloat32Array, rate: int, type: int, f: float, q: float = 0.707) -> PackedFloat32Array:
	var c := _coeffs(type, rate, f, q)
	var b0 := c[0]
	var b1 := c[1]
	var b2 := c[2]
	var a1 := c[3]
	var a2 := c[4]
	var out := _buf(src.size())
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for i in src.size():
		var x := src[i]
		var y := b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		out[i] = y
	return out

## Time-varying filter: curve holds one cutoff per `block` samples.
static func _filter_curve(src: PackedFloat32Array, rate: int, type: int, curve: PackedFloat32Array, q: float, block: int = 64) -> PackedFloat32Array:
	var out := _buf(src.size())
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	var b0 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	var a1 := 0.0
	var a2 := 0.0
	for i in src.size():
		if i % block == 0:
			var c := _coeffs(type, rate, curve[mini(i / block, curve.size() - 1)], q)
			b0 = c[0]
			b1 = c[1]
			b2 = c[2]
			a1 = c[3]
			a2 = c[4]
		var x := src[i]
		var y := b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		out[i] = y
	return out

static func _glide_curve(n: int, f0: float, f1: float, block: int = 64) -> PackedFloat32Array:
	var count := n / block + 1
	var c := PackedFloat32Array()
	c.resize(count)
	for i in count:
		var t := float(i) / maxf(float(count - 1), 1.0)
		c[i] = f0 * pow(f1 / f0, t)
	return c

## Periodic sweep between f_lo and f_hi with `cycles` whole cycles over n samples (+ extra tail samples keep the same phase).
static func _wave_curve(total: int, n: int, f_lo: float, f_hi: float, cycles: float, phase: float, block: int = 64) -> PackedFloat32Array:
	var count := total / block + 1
	var c := PackedFloat32Array()
	c.resize(count)
	for i in count:
		var t := float(i * block) / float(n)
		c[i] = lerpf(f_lo, f_hi, 0.5 + 0.5 * sin(TAU * cycles * t + phase))
	return c

# =====================================================================================================  building blocks

## Sine glide f0 -> f1 with attack and exponential decay.
static func _tone_into(b: PackedFloat32Array, rate: int, at: float, dur: float, f0: float, f1: float, decay: float, amp: float, attack: float = 0.002) -> PackedFloat32Array:
	var s := int(at * rate)
	var n := int(dur * rate)
	var ph := 0.0
	for i in n:
		var idx := s + i
		if idx >= b.size():
			break
		var t := float(i) / rate
		ph += TAU * lerpf(f0, f1, float(i) / n) / rate
		b[idx] += sin(ph) * minf(t / attack, 1.0) * exp(-decay * t) * amp
	return b

## Decaying inharmonic partials (bells, metal rings). Partial k has amplitude 1/(k+1) and decays a bit faster.
static func _ring_into(b: PackedFloat32Array, rate: int, at: float, dur: float, freqs: Array, decay: float, amp: float) -> PackedFloat32Array:
	var s := int(at * rate)
	var n := int(dur * rate)
	for k in freqs.size():
		var f: float = freqs[k]
		var a := amp / float(k + 1)
		var d := decay * (1.0 + 0.35 * k)
		var w := TAU * f / rate
		for i in n:
			var idx := s + i
			if idx >= b.size():
				break
			var t := float(i) / rate
			b[idx] += sin(w * i) * minf(t / 0.001, 1.0) * exp(-d * t) * a
	return b

## Filtered noise burst with attack + exponential decay.
static func _noise_into(b: PackedFloat32Array, rate: int, at: float, dur: float, type: int, f: float, q: float, attack: float, decay: float, amp: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(dur * rate)
	var nz := _filter(_white(n, rng), rate, type, f, q)
	for i in n:
		var t := float(i) / rate
		nz[i] *= minf(t / maxf(attack, 0.0005), 1.0) * exp(-decay * t)
	return _add(b, nz, amp, int(at * rate))

## Filtered noise that glides f0 -> f1 under a swell envelope (whooshes, swishes).
static func _swish_into(b: PackedFloat32Array, rate: int, at: float, dur: float, type: int, f0: float, f1: float, q: float, amp: float, rng: RandomNumberGenerator, peak_at: float = 0.4) -> PackedFloat32Array:
	var n := int(dur * rate)
	var nz := _filter_curve(_white(n, rng), rate, type, _glide_curve(n, f0, f1), q)
	for i in n:
		var t := float(i) / n
		var e := t / peak_at if t < peak_at else (1.0 - t) / (1.0 - peak_at)
		nz[i] *= e * e
	return _add(b, nz, amp, int(at * rate))

## `count` random impulses over `span` seconds, band-passed once: crackle, crunch, grit, chips.
static func _impulses_into(b: PackedFloat32Array, rate: int, at: float, span: float, count: int, f: float, q: float, amp: float, rng: RandomNumberGenerator, swell: bool = false) -> PackedFloat32Array:
	var n := int((span + 0.05) * rate)
	var imp := _buf(n)
	var span_n := int(span * rate)
	for k in count:
		var pos := rng.randi_range(0, maxi(span_n - 1, 0))
		var a := rng.randf_range(0.4, 1.0)
		if swell:
			var t := float(pos) / maxf(span_n, 1)
			a *= sin(PI * t)
		imp[pos] += a * (1.0 if rng.randf() < 0.5 else -1.0)
	var out := _filter(imp, rate, BP, f, q)
	return _add(b, out, amp * 6.0, int(at * rate))

## Classic creak: a jittery low buzz through a resonant band-pass.
static func _creak_into(b: PackedFloat32Array, rate: int, at: float, dur: float, f0: float, f1: float, res: float, amp: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(dur * rate)
	var src := _buf(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / n
		var f := lerpf(f0, f1, t) * (1.0 + 0.25 * (rng.randf() - 0.5))
		ph += f / rate
		if ph >= 1.0:
			ph -= 1.0
			src[i] = 1.0
		src[i] *= sin(PI * t)
	return _add(b, _filter(src, rate, BP, res, 3.0), amp * 4.0, int(at * rate))

# =====================================================================================================  footsteps

static func footstep(surface: String, foley: String, seed: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var rate := ONE_SHOT_RATE
	var is_long := surface in ["grass", "dirt", "snow", "sand", "water"]
	var b := _buf(int((0.42 if is_long else 0.3) * rate))
	var p := rng.randf_range(0.92, 1.08)
	var heel := 1.0
	match foley:
		"armored":
			heel = 1.2
		"heavy":
			heel = 1.6
		"light":
			heel = 0.6
	if surface in ["carpet", "sand", "snow", "grass"]:
		heel *= 0.7
	if surface == "water":
		heel *= 0.5
	b = _tone_into(b, rate, 0.0, 0.12, 95.0 * p, 55.0 * p, 38.0, 0.55 * heel)
	b = _noise_into(b, rate, 0.0, 0.09, LP, 420.0 * p, 0.7, 0.002, 45.0, 0.5 * heel, rng)
	match surface:
		"metal":
			b = _noise_into(b, rate, 0.004, 0.12, BP, 2600.0 * p, 4.0, 0.001, 40.0, 0.5, rng)
			b = _ring_into(b, rate, 0.004, 0.22, [1750.0 * p, 2630.0 * p, 4120.0 * p], 22.0, 0.16)
		"wood":
			b = _noise_into(b, rate, 0.003, 0.1, BP, 750.0 * p, 2.5, 0.001, 55.0, 0.6, rng)
			b = _tone_into(b, rate, 0.003, 0.1, 210.0 * p, 180.0 * p, 45.0, 0.3)
		"stone":
			b = _noise_into(b, rate, 0.003, 0.07, BP, 1500.0 * p, 1.2, 0.001, 75.0, 0.55, rng)
			b = _impulses_into(b, rate, 0.01, 0.04, 6, 3000.0 * p, 2.0, 0.15, rng)
		"tile":
			b = _noise_into(b, rate, 0.002, 0.03, HP, 2800.0 * p, 0.7, 0.0005, 160.0, 0.6, rng)
			b = _ring_into(b, rate, 0.002, 0.12, [2200.0 * p, 3350.0 * p], 55.0, 0.12)
		"carpet":
			b = _noise_into(b, rate, 0.004, 0.14, LP, 600.0 * p, 0.7, 0.004, 22.0, 0.45, rng)
		"grass":
			b = _impulses_into(b, rate, 0.01, 0.17, 14, 2500.0 * p, 1.5, 0.25, rng, true)
			b = _swish_into(b, rate, 0.0, 0.22, HP, 1600.0, 2400.0, 0.7, 0.2, rng, 0.3)
		"dirt":
			b = _impulses_into(b, rate, 0.01, 0.12, 10, 1100.0 * p, 1.3, 0.3, rng, true)
			b = _noise_into(b, rate, 0.004, 0.12, LP, 900.0 * p, 0.7, 0.003, 30.0, 0.3, rng)
		"snow":
			b = _impulses_into(b, rate, 0.005, 0.22, 34, 1800.0 * p, 1.0, 0.3, rng, true)
			b = _noise_into(b, rate, 0.01, 0.2, LP, 1200.0 * p, 0.7, 0.03, 14.0, 0.25, rng)
		"sand":
			b = _swish_into(b, rate, 0.0, 0.24, HP, 1500.0, 2600.0, 0.7, 0.35, rng, 0.25)
		"water":
			b = _noise_into(b, rate, 0.0, 0.3, BP, 1100.0 * p, 0.8, 0.012, 14.0, 0.7, rng)
			b = _tone_into(b, rate, 0.06, 0.05, 380.0 * p, 900.0 * p, 30.0, 0.2)
			b = _tone_into(b, rate, 0.13, 0.05, 420.0 * p, 1000.0 * p, 30.0, 0.15)
		"ice":
			b = _noise_into(b, rate, 0.002, 0.03, HP, 3200.0 * p, 0.7, 0.0005, 150.0, 0.55, rng)
			b = _ring_into(b, rate, 0.002, 0.2, [3100.0 * p, 4650.0 * p], 35.0, 0.15)
		"glass":
			b = _noise_into(b, rate, 0.002, 0.025, HP, 3000.0 * p, 0.7, 0.0005, 170.0, 0.4, rng)
			b = _ring_into(b, rate, 0.002, 0.25, [2900.0 * p, 4380.0 * p], 28.0, 0.12)
	match foley:
		"armored":
			var t := rng.randf_range(0.015, 0.035)
			b = _ring_into(b, rate, t, 0.12, [3150.0 * p, 4720.0 * p], 55.0, 0.11)
			b = _noise_into(b, rate, t, 0.02, BP, 5200.0, 2.0, 0.0005, 200.0, 0.1, rng)
		"heavy":
			b = _tone_into(b, rate, 0.0, 0.16, 62.0 * p, 40.0 * p, 22.0, 0.4)
	return to_wav(b, rate, false, 0.89, ONE_SHOT_LOUDNESS_DB)

# =====================================================================================================  character / progression cues

static func cue(name: String, seed: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var r := ONE_SHOT_RATE
	var b: PackedFloat32Array
	match name:
		"jump":
			b = _buf(int(0.3 * r))
			b = _swish_into(b, r, 0.0, 0.22, BP, 700.0, 1700.0, 1.2, 0.6, rng, 0.35)
			b = _ring_into(b, r, 0.02, 0.1, [3150.0, 4720.0], 60.0, 0.08)
		"land":
			b = _buf(int(0.45 * r))
			b = _tone_into(b, r, 0.0, 0.3, 75.0, 42.0, 16.0, 1.0)
			b = _noise_into(b, r, 0.0, 0.3, LP, 500.0, 0.7, 0.002, 18.0, 0.6, rng)
			b = _ring_into(b, r, 0.012, 0.15, [2900.0, 4300.0], 40.0, 0.08)
		"roll":
			b = _buf(int(0.5 * r))
			b = _swish_into(b, r, 0.0, 0.42, BP, 450.0, 1300.0, 1.0, 0.7, rng, 0.45)
			b = _impulses_into(b, r, 0.05, 0.3, 7, 3600.0, 6.0, 0.18, rng)
			b = _tone_into(b, r, 0.3, 0.15, 80.0, 50.0, 30.0, 0.35)
		"roll_water":
			b = _buf(int(0.6 * r))
			b = _swish_into(b, r, 0.0, 0.55, BP, 350.0, 900.0, 0.9, 0.8, rng, 0.4)
			for k in 4:
				b = _tone_into(b, r, 0.12 + k * 0.07, 0.05, 350.0 + k * 60.0, 900.0, 30.0, 0.15)
		"swim_stroke":
			b = _buf(int(0.6 * r))
			b = _swish_into(b, r, 0.0, 0.55, BP, 380.0, 820.0, 0.8, 0.8, rng, 0.45)
			b = _tone_into(b, r, 0.3, 0.05, 330.0, 800.0, 35.0, 0.12)
		"sprint_start":
			b = _buf(int(0.35 * r))
			b = _tone_into(b, r, 0.0, 0.3, 220.0, 660.0, 6.0, 0.35, 0.03)
			b = _tone_into(b, r, 0.0, 0.3, 440.0, 1320.0, 7.0, 0.12, 0.03)
			b = _swish_into(b, r, 0.0, 0.3, HP, 1500.0, 4000.0, 0.7, 0.15, rng, 0.6)
		"oc_empty":
			b = _buf(int(0.65 * r))
			b = _tone_into(b, r, 0.0, 0.6, 700.0, 120.0, 3.0, 0.45, 0.01)
			b = _tone_into(b, r, 0.0, 0.6, 1050.0, 180.0, 4.0, 0.15, 0.01)
			b = _noise_into(b, r, 0.0, 0.4, BP, 2000.0, 3.0, 0.01, 8.0, 0.1, rng)
		"oc_ready":
			b = _buf(int(0.3 * r))
			b = _tone_into(b, r, 0.0, 0.1, 880.0, 880.0, 25.0, 0.4)
			b = _tone_into(b, r, 0.09, 0.15, 1320.0, 1320.0, 20.0, 0.4)
		"hurt_armored":
			b = _buf(int(0.55 * r))
			b = _tone_into(b, r, 0.0, 0.25, 95.0, 55.0, 22.0, 0.9)
			b = _noise_into(b, r, 0.0, 0.15, LP, 1500.0, 0.7, 0.001, 40.0, 0.6, rng)
			b = _ring_into(b, r, 0.003, 0.5, [610.0, 1150.0, 1730.0, 2440.0], 9.0, 0.35)
		"hurt_light":
			b = _buf(int(0.35 * r))
			b = _tone_into(b, r, 0.0, 0.2, 110.0, 60.0, 26.0, 0.8)
			b = _noise_into(b, r, 0.0, 0.18, BP, 900.0, 1.0, 0.002, 30.0, 0.5, rng)
		"shield_hit":
			b = _buf(int(0.32 * r))
			var zap := _filter(_white(int(0.25 * r), rng), r, BP, 3000.0, 1.5)
			for i in zap.size():
				var t := float(i) / r
				zap[i] *= (1.0 if fmod(t * 60.0, 1.0) < 0.5 else 0.35) * exp(-12.0 * t)
			b = _add(b, zap, 0.6)
			b = _tone_into(b, r, 0.0, 0.25, 1200.0, 380.0, 10.0, 0.4)
		"heartbeat":
			b = _buf(r) # exactly 1 s: loops at 60 bpm, the manager speeds it up with pitch
			b = _tone_into(b, r, 0.0, 0.25, 58.0, 40.0, 16.0, 1.0, 0.006)
			b = _tone_into(b, r, 0.26, 0.25, 52.0, 38.0, 18.0, 0.7, 0.006)
			b = _noise_into(b, r, 0.0, 0.08, LP, 200.0, 0.7, 0.004, 40.0, 0.25, rng)
			return to_wav(b, r, true, 0.8, ONE_SHOT_LOUDNESS_DB)
		"death":
			b = _buf(int(1.6 * r))
			for k in 5:
				b = _ring_into(b, r, rng.randf_range(0.0, 0.4), 0.2, [rng.randf_range(2400.0, 4200.0), rng.randf_range(4400.0, 6000.0)], 40.0, 0.12)
			b = _tone_into(b, r, 0.35, 0.5, 80.0, 38.0, 9.0, 1.0)
			b = _noise_into(b, r, 0.35, 0.4, LP, 700.0, 0.7, 0.002, 12.0, 0.7, rng)
			b = _tone_into(b, r, 0.2, 1.3, 600.0, 60.0, 2.2, 0.3, 0.02)
		"exit_unlock":
			b = _buf(int(1.2 * r))
			b = _tone_into(b, r, 0.0, 0.2, 90.0, 55.0, 25.0, 0.8)
			b = _ring_into(b, r, 0.0, 0.3, [420.0, 910.0, 1480.0], 16.0, 0.3)
			b = _ring_into(b, r, 0.18, 0.8, [659.3, 1318.5, 1977.8], 5.0, 0.35)
			b = _ring_into(b, r, 0.36, 0.8, [987.8, 1975.5, 2963.3], 5.0, 0.35)
		"exit_lock":
			b = _buf(int(0.9 * r))
			b = _swish_into(b, r, 0.0, 0.3, BP, 1800.0, 500.0, 1.2, 0.35, rng, 0.6)
			b = _tone_into(b, r, 0.25, 0.3, 85.0, 48.0, 16.0, 1.0)
			b = _ring_into(b, r, 0.25, 0.5, [330.0, 760.0, 1210.0], 10.0, 0.3)
			b = _tone_into(b, r, 0.4, 0.45, 330.0, 220.0, 6.0, 0.15, 0.02)
		"exit_go":
			b = _buf(int(0.95 * r))
			b = _swish_into(b, r, 0.0, 0.9, BP, 280.0, 2600.0, 0.9, 0.8, rng, 0.7)
			b = _tone_into(b, r, 0.0, 0.85, 60.0, 90.0, 2.5, 0.4, 0.3)
		"room_enter":
			b = _buf(int(1.0 * r))
			b = _tone_into(b, r, 0.0, 0.25, 80.0, 50.0, 20.0, 0.8)
			b = _ring_into(b, r, 0.0, 0.25, [380.0, 870.0], 18.0, 0.18)
			b = _swish_into(b, r, 0.05, 0.85, HP, 3000.0, 1800.0, 0.7, 0.45, rng, 0.12)
		"chip_gain":
			b = _buf(int(0.3 * r))
			b = _noise_into(b, r, 0.0, 0.01, HP, 5000.0, 0.7, 0.0003, 300.0, 0.2, rng)
			b = _ring_into(b, r, 0.0, 0.25, [1568.0, 3136.0], 18.0, 0.4)
			b = _ring_into(b, r, 0.05, 0.25, [2093.0, 4186.0], 16.0, 0.35)
		"chest_open":
			b = _buf(int(1.2 * r))
			b = _creak_into(b, r, 0.0, 0.55, 140.0, 220.0, 900.0, 0.6, rng)
			b = _tone_into(b, r, 0.5, 0.15, 90.0, 60.0, 25.0, 0.5)
			var notes := [1046.5, 1318.5, 1568.0, 2093.0]
			for k in notes.size():
				b = _ring_into(b, r, 0.55 + k * 0.07, 0.5, [notes[k], notes[k] * 2.0], 9.0, 0.22)
		"item_get":
			b = _buf(int(0.8 * r))
			var arp := [523.3, 659.3, 784.0, 1046.5]
			for k in arp.size():
				b = _ring_into(b, r, k * 0.06, 0.5, [arp[k], arp[k] * 2.0, arp[k] * 3.0], 8.0, 0.3)
			b = _swish_into(b, r, 0.0, 0.6, HP, 4000.0, 7000.0, 0.7, 0.08, rng, 0.3)
		"rail_clack":
			b = _buf(int(0.35 * r))
			var p := rng.randf_range(0.93, 1.07)
			b = _tone_into(b, r, 0.0, 0.25, 72.0 * p, 48.0 * p, 28.0, 0.8)
			b = _noise_into(b, r, 0.0, 0.12, LP, 520.0, 0.7, 0.001, 40.0, 0.6, rng)
			b = _ring_into(b, r, 0.0, 0.3, [420.0 * p, 910.0 * p, 1480.0 * p], 18.0, 0.14)
		_:
			return null
	return to_wav(b, r, false, 0.89, ONE_SHOT_LOUDNESS_DB)

# =====================================================================================================  room accents

static func accent(name: String, seed: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var r := ONE_SHOT_RATE
	var b: PackedFloat32Array
	var p := rng.randf_range(0.88, 1.12)
	match name:
		"drip":
			b = _buf(int(0.7 * r))
			for k in 4: # plink plus a few cave echoes
				b = _tone_into(b, r, k * 0.13, 0.08, 1100.0 * p, 2300.0 * p, 45.0, 0.6 * pow(0.4, k))
		"bubble":
			b = _buf(int(0.8 * r))
			var t := 0.0
			for k in rng.randi_range(3, 7):
				var f := rng.randf_range(260.0, 520.0)
				b = _tone_into(b, r, t, 0.06, f, f * 2.4, 32.0, rng.randf_range(0.3, 0.6))
				t += rng.randf_range(0.04, 0.12)
		"chain":
			b = _buf(int(0.9 * r))
			for k in rng.randi_range(6, 11):
				b = _ring_into(b, r, rng.randf_range(0.0, 0.6), 0.2, [rng.randf_range(2200.0, 3400.0), rng.randf_range(3600.0, 5200.0)], 38.0, rng.randf_range(0.15, 0.35))
			b = _impulses_into(b, r, 0.0, 0.6, 18, 2800.0, 3.0, 0.12, rng)
		"metal_creak":
			var d := rng.randf_range(0.8, 1.4)
			b = _buf(int((d + 0.1) * r))
			b = _creak_into(b, r, 0.0, d, 70.0 * p, 120.0 * p, 600.0 * p, 0.7, rng)
			b = _creak_into(b, r, 0.0, d, 70.0 * p, 120.0 * p, 1400.0 * p, 0.25, rng)
		"wood_creak":
			var d := rng.randf_range(0.5, 0.9)
			b = _buf(int((d + 0.1) * r))
			b = _creak_into(b, r, 0.0, d, 160.0 * p, 300.0 * p, 1100.0 * p, 0.7, rng)
		"chirp":
			b = _buf(int(0.6 * r))
			var t := 0.0
			for k in rng.randi_range(2, 4):
				var f := rng.randf_range(2600.0, 4200.0)
				b = _tone_into(b, r, t, 0.07, f, f * rng.randf_range(1.15, 1.45), 22.0, 0.5, 0.004)
				t += rng.randf_range(0.08, 0.14)
		"insect_trill":
			b = _buf(int(0.9 * r))
			var f := rng.randf_range(4000.0, 5200.0)
			for i in int(0.8 * r):
				var t := float(i) / r
				var gate := 1.0 if fmod(t * 24.0, 1.0) < 0.45 else 0.0
				b[i] = sin(TAU * f * t) * gate * sin(PI * t / 0.8) * 0.5
		"rustle":
			b = _buf(int(0.8 * r))
			b = _swish_into(b, r, 0.0, 0.7, HP, 1400.0, 2200.0, 0.7, 0.4, rng, 0.4)
			b = _impulses_into(b, r, 0.0, 0.6, 16, 2400.0, 1.5, 0.2, rng, true)
		"spore_puff":
			b = _buf(int(0.5 * r))
			b = _swish_into(b, r, 0.0, 0.4, LP, 1600.0, 500.0, 0.7, 0.7, rng, 0.15)
			b = _tone_into(b, r, 0.0, 0.2, 140.0, 90.0, 18.0, 0.2)
		"chip_click":
			b = _buf(int(0.45 * r))
			var t := 0.0
			for k in rng.randi_range(2, 5):
				b = _noise_into(b, r, t, 0.02, BP, 3200.0 * p, 3.0, 0.0003, 260.0, 0.6, rng)
				b = _ring_into(b, r, t, 0.05, [2700.0 * p], 90.0, 0.1)
				t += rng.randf_range(0.04, 0.09)
		"card_riffle":
			b = _buf(int(0.6 * r))
			var t := 0.0
			var gap := 0.03
			while t < 0.5:
				b = _noise_into(b, r, t, 0.012, BP, 2600.0, 1.5, 0.0003, 300.0, 0.4, rng)
				t += gap
				gap = maxf(gap * 0.93, 0.012)
		"pa_chime":
			b = _buf(int(1.8 * r))
			b = _ring_into(b, r, 0.0, 1.2, [659.3, 1318.5, 1977.8], 3.0, 0.5)
			b = _ring_into(b, r, 0.55, 1.2, [523.3, 1046.5, 1569.8], 3.0, 0.5)
		"cart_squeak":
			b = _buf(int(0.7 * r))
			for k in 2:
				var f := rng.randf_range(1300.0, 1800.0)
				for i in int(0.22 * r):
					var t := float(i) / r
					var idx := int((k * 0.3) * r) + i
					b[idx] += sin(TAU * (f + 120.0 * sin(TAU * 14.0 * t)) * t) * sin(PI * t / 0.22) * 0.35
		"joint_click":
			b = _buf(int(0.3 * r))
			b = _noise_into(b, r, 0.0, 0.02, BP, 2000.0 * p, 4.0, 0.0003, 150.0, 0.7, rng)
			b = _noise_into(b, r, rng.randf_range(0.06, 0.12), 0.02, BP, 1700.0 * p, 4.0, 0.0003, 150.0, 0.5, rng)
		"distant_clank":
			b = _buf(int(1.5 * r))
			b = _ring_into(b, r, 0.0, 1.4, [180.0 * p, 410.0 * p, 690.0 * p, 1010.0 * p], 3.5, 0.6)
			b = _noise_into(b, r, 0.0, 0.1, LP, 800.0, 0.7, 0.001, 30.0, 0.3, rng)
			b = _filter(b, r, LP, 1500.0, 0.7)
		"latch":
			b = _buf(int(0.45 * r))
			b = _noise_into(b, r, 0.0, 0.02, BP, 3000.0, 3.0, 0.0003, 200.0, 0.5, rng)
			b = _tone_into(b, r, 0.08, 0.15, 110.0, 70.0, 30.0, 0.6)
			b = _ring_into(b, r, 0.08, 0.3, [520.0 * p, 1190.0 * p, 1830.0 * p], 14.0, 0.3)
		"groan":
			b = _buf(int(1.4 * r))
			var f := rng.randf_range(85.0, 130.0)
			var src := _buf(int(1.3 * r))
			var ph := 0.0
			for i in src.size():
				var t := float(i) / r
				ph += (f * (1.0 - 0.15 * t) * (1.0 + 0.03 * sin(TAU * 5.0 * t))) / r
				src[i] = (fmod(ph, 1.0) * 2.0 - 1.0) * sin(PI * t / 1.3)
			b = _add(b, _filter(src, r, BP, 520.0, 2.0), 0.9)
			b = _add(b, _filter(src, r, BP, 900.0, 3.0), 0.4)
		"chitter":
			b = _buf(int(0.55 * r))
			var t := 0.0
			for k in rng.randi_range(14, 24):
				b = _noise_into(b, r, t, 0.012, BP, rng.randf_range(2200.0, 3200.0), 5.0, 0.0003, 260.0, 0.5, rng)
				t += rng.randf_range(0.012, 0.03)
		"squelch":
			b = _buf(int(0.7 * r))
			b = _swish_into(b, r, 0.0, 0.6, LP, 1200.0, 300.0, 1.5, 0.8, rng, 0.25)
			b = _tone_into(b, r, 0.0, 0.4, 200.0, 85.0, 6.0, 0.25, 0.02)
		"debris":
			b = _buf(int(1.0 * r))
			var t := 0.0
			var gap := 0.05
			for k in rng.randi_range(6, 10):
				b = _noise_into(b, r, t, 0.05, BP, rng.randf_range(1100.0, 2600.0), 2.0, 0.0005, 70.0, rng.randf_range(0.3, 0.7), rng)
				t += gap
				gap *= rng.randf_range(1.05, 1.35)
			b = _tone_into(b, r, 0.0, 0.2, 90.0, 55.0, 20.0, 0.4)
		"ice_crack":
			b = _buf(int(0.9 * r))
			b = _noise_into(b, r, 0.0, 0.05, HP, 2500.0, 0.7, 0.0003, 90.0, 0.8, rng)
			b = _ring_into(b, r, 0.0, 0.8, [3100.0 * p, 4400.0 * p, 5300.0 * p], 6.0, 0.25)
			b = _impulses_into(b, r, 0.02, 0.25, 10, 3500.0, 2.0, 0.15, rng)
		"hiss":
			b = _buf(int(1.0 * r))
			b = _swish_into(b, r, 0.0, 0.9, HP, 3500.0, 2800.0, 0.7, 0.5, rng, 0.15)
		"steam_burst":
			b = _buf(int(1.3 * r))
			b = _swish_into(b, r, 0.0, 1.2, HP, 2400.0, 1800.0, 0.7, 0.8, rng, 0.1)
			b = _swish_into(b, r, 0.0, 1.0, LP, 200.0, 120.0, 0.7, 0.4, rng, 0.2)
		"arcade_bloop":
			b = _buf(int(0.25 * r))
			var ph := 0.0
			for i in int(0.2 * r):
				var t := float(i) / r
				ph += lerpf(300.0, 900.0, t / 0.2) * p / r
				b[i] = (1.0 if fmod(ph, 1.0) < 0.5 else -1.0) * exp(-8.0 * t) * 0.3
			b = _filter(b, r, LP, 3500.0, 0.7)
		"warp_whoosh":
			b = _buf(int(0.55 * r))
			var ph := 0.0
			for i in int(0.45 * r):
				var t := float(i) / r
				ph += (lerpf(820.0, 180.0, t / 0.45) * (1.0 + 0.06 * sin(TAU * 18.0 * t))) / r
				b[i] = (1.0 if fmod(ph, 1.0) < 0.5 else -1.0) * sin(PI * t / 0.45) * 0.25
			b = _filter(b, r, LP, 3000.0, 0.7)
		"wood_knock":
			b = _buf(int(0.45 * r))
			for k in 2:
				b = _noise_into(b, r, k * 0.17, 0.06, BP, 650.0 * p, 3.0, 0.0005, 60.0, 0.6, rng)
				b = _tone_into(b, r, k * 0.17, 0.08, 240.0 * p, 200.0 * p, 40.0, 0.35)
		"flicker_buzz":
			b = _buf(int(0.8 * r))
			for i in int(0.7 * r):
				var t := float(i) / r
				var on := 1.0 if sin(TAU * 9.0 * t + 3.0 * sin(TAU * 2.3 * t)) > 0.2 else 0.0
				var saw := fmod(t * 120.0, 1.0) * 2.0 - 1.0
				b[i] = saw * on * 0.3 * sin(PI * t / 0.7)
			b = _filter(b, r, LP, 2500.0, 0.7)
		"gangway_clank":
			b = _buf(int(0.9 * r))
			b = _tone_into(b, r, 0.0, 0.25, 80.0, 50.0, 18.0, 0.7)
			b = _ring_into(b, r, 0.0, 0.5, [300.0 * p, 720.0 * p, 1180.0 * p], 9.0, 0.35)
			b = _ring_into(b, r, 0.14, 0.4, [330.0 * p, 760.0 * p], 11.0, 0.2)
			b = _impulses_into(b, r, 0.05, 0.4, 8, 2600.0, 4.0, 0.1, rng)
		"distant_steps":
			b = _buf(int(2.6 * r))
			for k in rng.randi_range(4, 6):
				var t := k * rng.randf_range(0.42, 0.5)
				b = _tone_into(b, r, t, 0.1, 90.0, 55.0, 38.0, 0.4)
				b = _noise_into(b, r, t, 0.06, BP, 1400.0, 1.2, 0.001, 70.0, 0.3, rng)
			b = _filter(b, r, LP, 1800.0, 0.7)
		"stone_echo":
			b = _buf(int(1.2 * r))
			for k in 5:
				var a := pow(0.5, k)
				b = _noise_into(b, r, k * 0.19, 0.07, BP, 1400.0 * p, 1.2, 0.001, 70.0, 0.6 * a, rng)
				b = _tone_into(b, r, k * 0.19, 0.1, 90.0, 55.0, 38.0, 0.4 * a)
		"coin_chime":
			b = _buf(int(0.8 * r))
			b = _ring_into(b, r, 0.0, 0.7, [1250.0 * p, 2680.0 * p, 3900.0 * p], 7.0, 0.4)
		"glass_ting":
			b = _buf(int(1.4 * r))
			var f := rng.randf_range(2800.0, 4200.0)
			b = _ring_into(b, r, 0.0, 1.3, [f, f * 1.51, f * 2.27], 3.5, 0.35)
		"torch_flare":
			b = _buf(int(0.9 * r))
			b = _swish_into(b, r, 0.0, 0.8, LP, 300.0, 900.0, 0.7, 0.7, rng, 0.25)
			b = _impulses_into(b, r, 0.0, 0.7, 14, 2600.0, 1.5, 0.2, rng, true)
		_:
			return null
	return to_wav(b, r, false, 0.89, ONE_SHOT_LOUDNESS_DB)

# =====================================================================================================  ambience beds (seamless loops)

## Builds `n + fade` samples of a noise texture and folds the tail over the head.
static func _noise_layer(kind: int, n: int, fade: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	match kind:
		1:
			return _pink(n + fade, rng)
		2:
			return _brown(n + fade, rng)
	return _white(n + fade, rng)

static func _periodic_env(n: int, total: int, cycles: Array, depth: Array, base: float) -> PackedFloat32Array:
	var e := _buf(total)
	for i in total:
		var t := float(i) / float(n)
		var v := base
		for k in cycles.size():
			v += float(depth[k]) * sin(TAU * float(cycles[k]) * t + k * 1.7)
		e[i] = maxf(v, 0.0)
	return e

static func bed(name: String, seed: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var r := BED_RATE
	var n := BED_SECONDS * r
	var fade := int(BED_FADE * r)
	var total := n + fade
	# `noise` gets loopified, `tonal` is built exactly periodic (whole-number Hz over whole seconds).
	var noise := _buf(total)
	var tonal := _buf(n)
	match name:
		"train_hum":
			noise = _add(noise, _filter(_noise_layer(2, n, fade, rng), r, LP, 220.0), 1.0)
			noise = _add(noise, _filter(_noise_layer(1, n, fade, rng), r, BP, 700.0, 0.8), 0.12)
			for i in n:
				var t := float(i) / r
				tonal[i] = 0.05 * sin(TAU * 50.0 * t) + 0.03 * sin(TAU * 100.0 * t)
		"rail_rumble":
			var rum := _filter(_noise_layer(2, n, fade, rng), r, LP, 130.0)
			rum = _mul(rum, _periodic_env(n, total, [3, 7], [0.25, 0.1], 0.75))
			noise = _add(noise, rum, 1.4)
			noise = _add(noise, _filter(_noise_layer(0, n, fade, rng), r, BP, 1800.0, 1.0), 0.02)
		"wind":
			var w := _filter_curve(_noise_layer(1, n, fade, rng), r, BP, _wave_curve(total, n, 380.0, 720.0, 2.0, 0.0), 0.9)
			noise = _add(noise, _mul(w, _periodic_env(n, total, [1, 2, 5], [0.3, 0.2, 0.08], 0.6)), 1.0)
		"wind_howl":
			var w := _filter_curve(_noise_layer(1, n, fade, rng), r, BP, _wave_curve(total, n, 420.0, 950.0, 1.0, 0.5), 6.0)
			noise = _add(noise, _mul(w, _periodic_env(n, total, [1, 3], [0.3, 0.15], 0.65)), 2.0)
			noise = _add(noise, _filter(_noise_layer(1, n, fade, rng), r, BP, 600.0, 0.7), 0.4)
		"fluoro_buzz":
			for i in n:
				var t := float(i) / r
				var v := 0.0
				for k in range(1, 14):
					v += sin(TAU * 120.0 * k * t) / float(k)
				# Rare dips where a tube stutters (whole loop stays periodic).
				var dip := 1.0 - 0.6 * maxf(0.0, sin(TAU * 1.0 * t) - 0.96) * 25.0
				tonal[i] = v * 0.12 * clampf(dip, 0.2, 1.0)
			noise = _add(noise, _filter(_noise_layer(0, n, fade, rng), r, HP, 3000.0), 0.03)
		"neon_hum":
			for i in n:
				var t := float(i) / r
				tonal[i] = 0.25 * sin(TAU * 60.0 * t) + 0.12 * sin(TAU * 180.0 * t) + 0.06 * sin(TAU * 300.0 * t)
			noise = _add(noise, _filter(_noise_layer(0, n, fade, rng), r, HP, 4500.0), 0.05)
		"machine_hum":
			for i in n:
				var t := float(i) / r
				tonal[i] = 0.25 * sin(TAU * 55.0 * t) + 0.15 * sin(TAU * 110.0 * t) + 0.08 * sin(TAU * 165.0 * t) + 0.03 * sin(TAU * 440.0 * t)
			noise = _add(noise, _filter(_noise_layer(2, n, fade, rng), r, LP, 300.0), 0.6)
		"reactor_drone":
			for i in n:
				var t := float(i) / r
				var pulse := 0.7 + 0.3 * sin(TAU * 0.5 * t)
				tonal[i] = (0.3 * sin(TAU * 41.0 * t) + 0.3 * sin(TAU * 41.5 * t) + 0.15 * sin(TAU * 82.0 * t) + 0.05 * sin(TAU * 246.0 * t)) * pulse
			noise = _add(noise, _filter(_noise_layer(2, n, fade, rng), r, LP, 400.0), 0.5)
		"underwater":
			var cur := _filter(_noise_layer(2, n, fade, rng), r, LP, 260.0)
			noise = _add(noise, _mul(cur, _periodic_env(n, total, [1, 2], [0.3, 0.15], 0.7)), 1.2)
			noise = _add(noise, _filter_curve(_noise_layer(1, n, fade, rng), r, BP, _wave_curve(total, n, 450.0, 800.0, 1.0, 1.0), 1.5), 0.2)
		"forest_night":
			for i in n:
				var t := float(i) / r
				var ft := fmod(t, 1.0) # cricket: three chirps every second
				if ft < 0.18 and fmod(ft, 0.06) < 0.03:
					tonal[i] = sin(TAU * 3800.0 * t) * 0.25
			# Cicada: band of noise pulsing at 30 Hz under a slow swell (both whole cycles over the loop).
			var cic := _filter(_noise_layer(0, n, fade, rng), r, BP, 4200.0, 4.0)
			var cic_env := _buf(total)
			for i in total:
				var t := float(i) / r
				cic_env[i] = (1.0 if fmod(t * 30.0, 1.0) < 0.5 else 0.25) * (0.6 + 0.4 * sin(TAU * t / 6.0))
			noise = _add(noise, _mul(cic, cic_env), 0.9)
			noise = _add(noise, _filter(_noise_layer(1, n, fade, rng), r, BP, 500.0, 0.8), 0.25)
		"crowd_murmur":
			for band in [[350.0, 1.2], [700.0, 1.5], [1300.0, 1.8]]:
				var v := _filter(_noise_layer(0, n, fade, rng), r, BP, band[0], band[1])
				var env := _filter(_white(total, rng), r, LP, 4.0)
				for i in total:
					env[i] = clampf(0.5 + env[i] * 18.0, 0.05, 1.2)
				noise = _add(noise, _mul(v, env), 0.7)
		"fire_crackle":
			noise = _add(noise, _filter(_noise_layer(2, n, fade, rng), r, LP, 380.0), 0.9)
			var cr := _buf(total)
			for k in 140:
				cr[rng.randi_range(0, total - 1)] = rng.randf_range(-1.0, 1.0)
			noise = _add(noise, _filter(cr, r, BP, 2600.0, 1.2), 5.0)
		"lava_bubble":
			noise = _add(noise, _filter(_noise_layer(2, n, fade, rng), r, LP, 200.0), 1.0)
			for k in 26:
				var at := rng.randf_range(0.0, float(total) / r - 0.3)
				noise = _tone_into(noise, r, at, 0.22, rng.randf_range(70.0, 120.0), rng.randf_range(180.0, 300.0), 14.0, rng.randf_range(0.2, 0.45), 0.01)
		"organic_throb":
			for i in n:
				var t := float(i) / r
				var ph := fmod(t, 1.0)
				tonal[i] = sin(TAU * 45.0 * t) * (exp(-9.0 * ph) + 0.6 * exp(-11.0 * maxf(ph - 0.22, 0.0)) * (1.0 if ph > 0.22 else 0.0)) * 0.5
			var wet := _filter(_noise_layer(1, n, fade, rng), r, LP, 800.0)
			noise = _add(noise, _mul(wet, _periodic_env(n, total, [6], [0.3], 0.6)), 0.5)
		"room_tone":
			noise = _add(noise, _filter(_noise_layer(2, n, fade, rng), r, LP, 400.0), 0.8)
			noise = _add(noise, _filter(_noise_layer(1, n, fade, rng), r, LP, 1200.0), 0.15)
		"steam_hiss":
			var h := _filter(_noise_layer(0, n, fade, rng), r, HP, 2500.0)
			var env := _filter(_white(total, rng), r, LP, 2.0)
			for i in total:
				env[i] = clampf(0.4 + env[i] * 25.0, 0.05, 1.3)
			noise = _add(noise, _mul(h, env), 0.5)
			noise = _add(noise, _filter(_noise_layer(2, n, fade, rng), r, LP, 150.0), 0.6)
		"ice_shimmer":
			noise = _add(noise, _filter(_noise_layer(1, n, fade, rng), r, HP, 2500.0), 0.08)
			for k in 18:
				var f := rng.randf_range(2600.0, 5200.0)
				noise = _ring_into(noise, r, rng.randf_range(0.0, float(n) / r - 0.2), 1.4, [f, f * 1.5], 3.0, rng.randf_range(0.05, 0.14))
		"clock_tick":
			for s in BED_SECONDS:
				tonal = _noise_into(tonal, r, float(s), 0.03, BP, 2800.0, 3.0, 0.0003, 180.0, 0.5, rng)
				tonal = _tone_into(tonal, r, float(s), 0.05, 900.0, 850.0, 70.0, 0.12)
		"birds_day":
			noise = _add(noise, _filter(_noise_layer(1, n, fade, rng), r, BP, 450.0, 0.7), 0.25)
			for k in 9:
				var t := rng.randf_range(0.0, float(n) / r - 0.6)
				for j in rng.randi_range(2, 4):
					var f := rng.randf_range(2600.0, 4400.0)
					noise = _tone_into(noise, r, t, 0.08, f, f * rng.randf_range(1.1, 1.4), 20.0, 0.12, 0.004)
					t += rng.randf_range(0.08, 0.15)
		_:
			return null
	var out := _loopify(noise, n, fade)
	for i in n:
		out[i] += tonal[i]
	return to_wav(out, r, true, 0.7, BED_LOUDNESS_DB, 0.0)
