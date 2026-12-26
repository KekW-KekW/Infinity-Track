extends RefCounted
## Purchase sounds for the Station Shop (user ask, Dec 16 9:46 PM PT).
##  - vend(): both vending machines (hub + grenade machine): keypad beep, coil motor whirr, product thunk into the PUSH flap.
##  - cha_ching(): the merchant tray (and the ammo crate refill): register key clack + drawer, bell "ching", coin jingle.
## Built in code (no sound files needed) and cached. Tunables are the vars below; play_* takes the timing of the vend animation.

const SFX_BUS := &"SFX"

## Overall loudness of each sound in dB.
static var vend_volume_db: float = -4.0
static var cha_ching_volume_db: float = -5.0
## Pitch of the register bell (Hz) and how long it rings (s).
static var bell_pitch_hz: float = 2350.0
static var bell_ring_seconds: float = 0.9
## Motor hum pitch (Hz) of the vending coil.
static var motor_pitch_hz: float = 96.0

static var _cache: Dictionary = {}

## Plays the vending sound on `host` (any node in the tree). turn = coil turn time, drop = fall time, so the thunk lands with the product.
static func play_vend(host: Node, turn: float = 0.35, drop: float = 0.55) -> void:
	var key := "vend_%d_%d" % [int(turn * 100.0), int(drop * 100.0)]
	if not _cache.has(key):
		_cache[key] = _make_vend(turn, drop)
	_play(host, _cache[key], vend_volume_db)

## Plays the register "cha-ching" on `host`.
static func play_cha_ching(host: Node) -> void:
	if not _cache.has("ching"):
		_cache["ching"] = _make_cha_ching()
	_play(host, _cache["ching"], cha_ching_volume_db)

static func _play(host: Node, stream: AudioStream, db: float) -> void:
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return
	var ap := AudioStreamPlayer.new()
	ap.stream = stream
	ap.volume_db = db
	ap.bus = SFX_BUS if AudioServer.get_bus_index(SFX_BUS) != -1 else &"Master"
	ap.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(ap)
	ap.finished.connect(ap.queue_free)
	ap.play()

# ---------------------------------------------------------------- synthesis

const RATE := 32000

static func _make_vend(turn: float, drop: float) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4417
	var t_motor := 0.07
	var t_land := t_motor + turn + drop
	var total := t_land + 0.55
	var b := _buf(total)
	# keypad confirm beep (two quick square-ish blips)
	_tone(b, 0.0, 0.045, 1760.0, 0.9, 0.18)
	_tone(b, 0.05, 0.03, 2350.0, 0.9, 0.12)
	# coil motor: buzzy hum with a little gear rattle, spun up and down around the coil turn
	var m_len := turn + 0.16
	var m0 := int(t_motor * RATE)
	var mn := int(m_len * RATE)
	var ph := 0.0
	for i in mn:
		if m0 + i >= b.size():
			break
		var t := float(i) / RATE
		var env := minf(t / 0.05, 1.0) * minf((m_len - t) / 0.08, 1.0)
		var f := motor_pitch_hz * (0.85 + 0.15 * minf(t / 0.08, 1.0))
		ph += TAU * f / RATE
		var v := 0.0
		for h in range(1, 9):
			v += sin(ph * h) / float(h) * (1.0 if h % 2 == 1 else 0.55)
		v *= 0.75 + 0.25 * sin(TAU * 21.0 * t)
		v += rng.randf_range(-1.0, 1.0) * 0.08
		b[m0 + i] += v * env * 0.22
	# coil spring ticks while it turns
	var ticks := 6
	for k in ticks:
		_clink(b, t_motor + turn * (float(k) + 0.5) / ticks, 0.03, 3100.0 + rng.randf_range(-300.0, 300.0), 0.07, rng)
	# the product tips off the coil (small scrape)
	_noise_burst(b, t_motor + turn, 0.09, 0.08, 0.02, rng, 0.6)
	# thunk into the bin + plastic PUSH flap rattle
	var l0 := int(t_land * RATE)
	for i in int(0.32 * RATE):
		if l0 + i >= b.size():
			break
		var t := float(i) / RATE
		var v := sin(TAU * 74.0 * t) * exp(-t * 22.0) * 0.95
		v += sin(TAU * 131.0 * t) * exp(-t * 30.0) * 0.5
		v += sin(TAU * 410.0 * t) * exp(-t * 55.0) * 0.25
		b[l0 + i] += v * minf(t / 0.002, 1.0)
	_noise_burst(b, t_land, 0.05, 0.6, 0.012, rng, 0.25)
	_noise_burst(b, t_land + 0.11, 0.035, 0.22, 0.008, rng, 0.45)
	_noise_burst(b, t_land + 0.19, 0.03, 0.12, 0.007, rng, 0.45)
	return _wav(b)

static func _make_cha_ching() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9031
	var total := 0.12 + bell_ring_seconds + 0.2
	var b := _buf(total)
	# "cha": register key clack + the drawer rolling open
	_noise_burst(b, 0.0, 0.035, 0.75, 0.006, rng, 0.55)
	var d0 := int(0.03 * RATE)
	for i in int(0.14 * RATE):
		var t := float(i) / RATE
		var env := minf(t / 0.02, 1.0) * exp(-t * 14.0)
		var rumble := rng.randf_range(-1.0, 1.0) * (0.6 + 0.4 * sin(TAU * 38.0 * t))
		b[d0 + i] += rumble * env * 0.22 + sin(TAU * 180.0 * t) * env * 0.12
	_noise_burst(b, 0.15, 0.03, 0.45, 0.004, rng, 0.35) # drawer hits its stop
	# "ching": bright bell with inharmonic partials
	var t_bell := 0.11
	var partials := [[1.0, 1.0, 4.2], [2.02, 0.55, 6.0], [2.76, 0.42, 7.5], [4.07, 0.28, 10.0], [5.4, 0.18, 13.0], [0.5, 0.2, 5.0]]
	var bn := int(bell_ring_seconds * RATE)
	var b0 := int(t_bell * RATE)
	var dec := 0.9 / maxf(bell_ring_seconds, 0.1)
	for i in bn:
		if b0 + i >= b.size():
			break
		var t := float(i) / RATE
		var v := 0.0
		for p in partials:
			v += sin(TAU * bell_pitch_hz * float(p[0]) * t * (1.0 + 0.002 * sin(TAU * 5.0 * t))) * float(p[1]) * exp(-t * float(p[2]) * dec)
		b[b0 + i] += v * minf(t / 0.0015, 1.0) * 0.55
	# coins jingling in the till
	for k in 7:
		_clink(b, 0.16 + rng.randf_range(0.0, 0.35), 0.06, rng.randf_range(4200.0, 6800.0), 0.12 * rng.randf_range(0.5, 1.0), rng)
	return _wav(b)

# ---------------------------------------------------------------- helpers

static func _buf(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b

static func _tone(b: PackedFloat32Array, at: float, dur: float, f: float, square: float, amp: float) -> void:
	var s := int(at * RATE)
	for i in int(dur * RATE):
		if s + i >= b.size():
			return
		var t := float(i) / RATE
		var v := sin(TAU * f * t) + square * sin(TAU * f * 3.0 * t) / 3.0
		b[s + i] += v * amp * minf(t / 0.003, 1.0) * minf((dur - t) / 0.008, 1.0)

static func _clink(b: PackedFloat32Array, at: float, dur: float, f: float, amp: float, rng: RandomNumberGenerator) -> void:
	var s := int(at * RATE)
	var r := rng.randf_range(1.38, 1.52)
	for i in int(dur * RATE):
		if s + i >= b.size():
			return
		var t := float(i) / RATE
		var e := exp(-t * 70.0)
		b[s + i] += (sin(TAU * f * t) + 0.6 * sin(TAU * f * r * t) + 0.3 * sin(TAU * f * 2.7 * t)) * e * amp * minf(t / 0.0008, 1.0)

## Filtered noise click; tone 0..1 = dark..bright.
static func _noise_burst(b: PackedFloat32Array, at: float, dur: float, amp: float, decay_s: float, rng: RandomNumberGenerator, tone: float) -> void:
	var s := int(at * RATE)
	var lp := 0.0
	var a := clampf(tone, 0.02, 1.0)
	for i in int(dur * RATE):
		if s + i >= b.size():
			return
		var t := float(i) / RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * a
		b[s + i] += lp * amp * exp(-t / maxf(decay_s, 0.001)) * minf(t / 0.0006, 1.0)

static func _wav(b: PackedFloat32Array) -> AudioStreamWAV:
	var peak := 0.0001
	for v in b:
		peak = maxf(peak, absf(v))
	var data := PackedByteArray()
	data.resize(b.size() * 2)
	for i in b.size():
		data.encode_s16(i * 2, int(clampf(b[i] / peak * 0.88, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w
