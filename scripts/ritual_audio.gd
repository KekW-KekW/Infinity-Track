extends RefCounted
## Sounds of the Ritual Room, built in code like the rest of the project's effects (with the sfx_synth.gd toolbox): a voice
## for every Wildgrass creature that screams on each cut, wet chops, spurting blood, the idol's heartbeat, the gate.
##
##   var audio := RitualAudio.new()
##   audio.build_room(seed)            room effects, on a worker thread
##   audio.build_voice(kind, cuts, seed)  the chosen creature's screams (one per cut, the last one cut short), whimpers
##   audio.stream("scream_3")          AudioStreamWAV, or null while it is still being built
##
## Names: chop_flesh_0..2, chop_bone_0..2, spurt_0..1, squelch_0..2, thud, heart, gate, boon, bind, drop_0..2,
##        scream_<n>, death, whimper_0..3

const Synth := preload("res://scripts/sfx_synth.gd")
const RATE := 22050

## A creature's voice. pitch = Hz of the full scream; formant = throat size (above 1 = a smaller animal); rough = how
## hoarse; vib / vib_hz = wobble; breath = air in the voice; yowl = how far the vowel slides (a cat's "eeoow");
## gargle = bubbling.
const VOICES := {
	"cindrake": {"pitch": 640.0, "formant": 1.35, "rough": 0.5, "vib": 0.05, "vib_hz": 9.0, "breath": 0.12, "yowl": 0.2, "gargle": 0.0},
	"tidewyrm": {"pitch": 470.0, "formant": 1.15, "rough": 0.35, "vib": 0.07, "vib_hz": 7.0, "breath": 0.1, "yowl": 0.1, "gargle": 0.5},
	"cragback": {"pitch": 235.0, "formant": 0.8, "rough": 0.75, "vib": 0.04, "vib_hz": 6.0, "breath": 0.15, "yowl": 0.0, "gargle": 0.15},
	"rimewing": {"pitch": 780.0, "formant": 1.5, "rough": 0.3, "vib": 0.06, "vib_hz": 11.0, "breath": 0.2, "yowl": 0.15, "gargle": 0.0},
	"gloopcap": {"pitch": 520.0, "formant": 1.1, "rough": 0.3, "vib": 0.14, "vib_hz": 13.0, "breath": 0.08, "yowl": 0.3, "gargle": 0.7},
	"sootfist": {"pitch": 690.0, "formant": 1.3, "rough": 0.55, "vib": 0.05, "vib_hz": 8.0, "breath": 0.1, "yowl": 0.8, "gargle": 0.0},
	"jelliback": {"pitch": 590.0, "formant": 1.4, "rough": 0.25, "vib": 0.08, "vib_hz": 10.0, "breath": 0.12, "yowl": 0.2, "gargle": 0.3},
	"nibbloaf": {"pitch": 400.0, "formant": 1.15, "rough": 0.7, "vib": 0.05, "vib_hz": 7.5, "breath": 0.1, "yowl": 0.35, "gargle": 0.0},
	"chillump": {"pitch": 610.0, "formant": 1.25, "rough": 0.3, "vib": 0.09, "vib_hz": 9.5, "breath": 0.18, "yowl": 0.1, "gargle": 0.1},
	"wispaw": {"pitch": 830.0, "formant": 1.45, "rough": 0.8, "vib": 0.04, "vib_hz": 12.0, "breath": 0.14, "yowl": 0.5, "gargle": 0.0},
}

## Loudness the screams are levelled to (dBFS, weighted): above the room's other effects.
const SCREAM_LOUDNESS_DB := -11.0

## What the worker threads write into. The jobs are static and hold this (not the audio object), so a room that is
## left while a job still runs frees nothing the job is using.
class Bank extends RefCounted:
	var mutex := Mutex.new()
	var streams: Dictionary = {}
	var stop: bool = false # set when the room is left: the job ends after the sound it is on

	func put(name: String, s: AudioStreamWAV) -> void:
		mutex.lock()
		streams[name] = s
		mutex.unlock()

	func take(name: String) -> AudioStreamWAV:
		mutex.lock()
		var s: AudioStreamWAV = streams.get(name)
		mutex.unlock()
		return s

var _bank := Bank.new()
var _tasks: Array[int] = []

func stream(name: String) -> AudioStreamWAV:
	return _bank.take(name)

func build_room(seed_v: int) -> void:
	_tasks.append(WorkerThreadPool.add_task(_room_job.bind(_bank, seed_v)))

func build_voice(kind: String, cuts: int, seed_v: int) -> void:
	_tasks.append(WorkerThreadPool.add_task(_voice_job.bind(_bank, kind, cuts, seed_v)))

## Waits for every sound still being built.
func wait_all() -> void:
	for t in _tasks:
		WorkerThreadPool.wait_for_task_completion(t)
	_tasks.clear()

## The room is being left: stop the jobs after the sound they are on and hand their threads back.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE: # (no calls on self here: the object is already on its way out)
		_bank.stop = true
		for t in _tasks:
			WorkerThreadPool.wait_for_task_completion(t)
		_tasks.clear()

static func _room_job(bank: Bank, seed_v: int) -> void:
	for i in 3:
		if bank.stop:
			return
		bank.put("chop_flesh_%d" % i, Synth.to_wav(chop(false, seed_v + i), RATE, false, 0.89, -13.0))
		bank.put("chop_bone_%d" % i, Synth.to_wav(chop(true, seed_v + 10 + i), RATE, false, 0.89, -12.0))
		bank.put("squelch_%d" % i, Synth.to_wav(squelch(seed_v + 20 + i), RATE, false, 0.89, -16.0))
		bank.put("drop_%d" % i, Synth.to_wav(drops(seed_v + 30 + i), RATE, false, 0.89, -22.0))
	for i in 2:
		if bank.stop:
			return
		bank.put("spurt_%d" % i, Synth.to_wav(spurt(seed_v + 40 + i, 2.2), RATE, false, 0.89, -17.0))
	if bank.stop:
		return
	bank.put("thud", Synth.to_wav(thud(seed_v + 50), RATE, false, 0.89, -12.0))
	bank.put("heart", Synth.to_wav(heartbeat(seed_v + 51), RATE, false, 0.89, -13.0))
	if bank.stop:
		return
	bank.put("gate", Synth.to_wav(gate(seed_v + 52), RATE, false, 0.89, -14.0, 1.0))
	bank.put("boon", Synth.to_wav(boon(seed_v + 53), RATE, false, 0.89, -14.0, 1.0))
	bank.put("bind", Synth.accent("chain", seed_v + 54))

static func _voice_job(bank: Bank, kind: String, cuts: int, seed_v: int) -> void:
	for i in maxi(cuts - 1, 1):
		if bank.stop:
			return
		var strain := float(i) / maxf(float(cuts - 2), 1.0)
		var secs := lerpf(1.0, 1.55, strain) + 0.2 * sin(float(seed_v + i) * 1.7)
		bank.put("scream_%d" % i, Synth.to_wav(scream(kind, strain, seed_v + i * 13, secs), RATE, false, 0.92, SCREAM_LOUDNESS_DB))
		if i < 4:
			bank.put("whimper_%d" % i, Synth.to_wav(scream(kind, 0.35 + 0.15 * i, seed_v + 100 + i, 0.55 + 0.1 * i, true), RATE, false, 0.89, -19.0))
	if bank.stop:
		return
	bank.put("death", Synth.to_wav(death(kind, seed_v + 200), RATE, false, 0.92, SCREAM_LOUDNESS_DB))

# ---------------------------------------------------------------------------------------------------- voice

## One scream. strain 0 = the first shocked shriek .. 1 = the hoarse, breaking screams near the end.
## soft = a whimper: lower, falling, broken into sobs.
static func scream(kind: String, strain: float, seed_v: int, seconds: float, soft: bool = false) -> PackedFloat32Array:
	var v: Dictionary = VOICES.get(kind, VOICES["cindrake"])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var n := int(seconds * RATE)
	var src := Synth._buf(n)
	var pitch: float = float(v["pitch"]) * rng.randf_range(0.95, 1.07) * lerpf(1.06, 0.9, strain) * (0.74 if soft else 1.0)
	var rough: float = clampf(float(v["rough"]) * (0.55 + 0.9 * strain), 0.0, 1.0) * (0.5 if soft else 1.0)
	var vib: float = float(v["vib"]) * (1.6 if soft else 1.0)
	var vib_hz: float = float(v["vib_hz"]) * rng.randf_range(0.9, 1.15)
	var breath: float = float(v["breath"]) + 0.12 * strain + (0.1 if soft else 0.0)
	var gargle: float = v["gargle"]
	var ph := rng.randf()
	var ph_sub := 0.0
	var ph_vib := rng.randf() * TAU
	var ph_rough := 0.0
	var ph_garg := 0.0
	var jit := 0.0
	var crack_left := 0
	var crack_mul := 1.0
	var crack_rate := (0.0 if soft else (0.7 + 2.6 * strain)) / RATE
	var peak_at := rng.randf_range(0.14, 0.32)
	var cracks := [1.5, 0.5, 1.33, 0.67]
	for i in n:
		var u := float(i) / n
		var t := float(i) / RATE
		# the pitch leaps up, swells to a peak, then sags as the breath runs out (a whimper only falls)
		var contour := lerpf(0.5, 1.0, smoothstep(0.0, 0.055, t))
		if soft:
			contour *= lerpf(1.08, 0.72, u)
		else:
			var dp := (u - peak_at) / 0.2
			contour *= (1.0 + 0.15 * exp(-dp * dp)) * lerpf(1.0, 0.76, smoothstep(0.55, 1.0, u))
		ph_vib += TAU * vib_hz / RATE
		jit = jit * 0.996 + (rng.randf() - 0.5) * 0.012 * (0.4 + 2.0 * rough)
		if crack_left > 0:
			crack_left -= 1
		elif rng.randf() < crack_rate:
			crack_left = int(rng.randf_range(0.025, 0.09) * RATE)
			crack_mul = cracks[rng.randi() % 4]
		var f := pitch * contour * (1.0 + sin(ph_vib) * vib * (0.35 + 0.9 * u) + jit)
		if crack_left > 0:
			f *= crack_mul
		ph += f / RATE
		if ph >= 1.0:
			ph -= 1.0
		ph_sub += f * 0.5 / RATE
		if ph_sub >= 1.0:
			ph_sub -= 1.0
		# a pressed, strained voice: a sharp-edged pulse with a growl an octave under it
		var saw := 2.0 * ph - 1.0
		var pulse := saw * (0.55 + 0.45 * absf(saw))
		ph_rough += TAU * (62.0 + 26.0 * sin(t * 7.3)) / RATE
		var grit := 1.0 - rough * 0.55 * (0.5 + 0.5 * sin(ph_rough))
		ph_garg += TAU * (19.0 + 9.0 * sin(t * 3.1)) / RATE
		var bub := 1.0 - gargle * 0.6 * maxf(sin(ph_garg), 0.0)
		src[i] = (pulse + (2.0 * ph_sub - 1.0) * rough * 0.8) * grit * bub + (rng.randf() * 2.0 - 1.0) * breath
	# the throat: three resonances; a yowl slides the vowel from "eh" down toward "ow"
	var fs: float = v["formant"]
	var yowl: float = v["yowl"]
	var blocks := n / 64 + 1
	var c1 := PackedFloat32Array()
	var c2 := PackedFloat32Array()
	c1.resize(blocks)
	c2.resize(blocks)
	for b in blocks:
		var slide := yowl * smoothstep(0.12, 0.92, float(b) / blocks)
		c1[b] = lerpf(1020.0, 610.0, slide) * fs * (1.0 + 0.08 * strain)
		c2[b] = lerpf(1880.0, 1040.0, slide) * fs
	var out := Synth._buf(n)
	out = Synth._add(out, Synth._filter_curve(src, RATE, Synth.BP, c1, 4.0), 1.0)
	out = Synth._add(out, Synth._filter_curve(src, RATE, Synth.BP, c2, 5.0), 0.78)
	out = Synth._add(out, Synth._filter(src, RATE, Synth.BP, minf(3350.0 * fs, 9000.0), 6.0), 0.42)
	out = Synth._add(out, Synth._filter(src, RATE, Synth.HP, 5200.0, 0.7), 0.07)
	# loudness over time: a hard attack, a shaking body, the voice giving out (and cutting out, when strained)
	var peak := 0.0001
	for x in out:
		peak = maxf(peak, absf(x))
	var gaps := []
	if not soft and strain > 0.45:
		for k in rng.randi_range(1, 2):
			gaps.append([rng.randf_range(0.3, 0.8), rng.randf_range(0.02, 0.045)])
	var sobs := rng.randf_range(4.5, 6.5)
	var drive := (1.5 if soft else 2.3 + 1.2 * strain) / peak
	var shake_hz := rng.randf_range(27.0, 41.0)
	for i in n:
		var u := float(i) / n
		var t := float(i) / RATE
		var env := minf(t / 0.01, 1.0) * (1.0 - smoothstep(0.82, 1.0, u))
		env *= 1.0 - (0.05 + 0.1 * strain) * (0.5 + 0.5 * sin(TAU * shake_hz * t))
		if soft:
			env *= 0.25 + 0.75 * pow(maxf(sin(TAU * sobs * t), 0.0), 1.5)
		for g: Array in gaps: # the voice catches: a short dip, never a dead stop
			var d := absf(u - float(g[0]))
			env *= 0.3 + 0.7 * smoothstep(float(g[1]) * 0.3, float(g[1]), d)
		out[i] = tanh(out[i] * drive * env)
	return out

## The last sound: a scream that the blade cuts off, then blood in the windpipe.
static func death(kind: String, seed_v: int) -> PackedFloat32Array:
	var cry := scream(kind, 0.9, seed_v, 0.9)
	var cut := int(0.24 * RATE)
	var tail := gurgle(seed_v + 7, 1.5)
	var out := Synth._buf(cut + tail.size())
	var fade := int(0.006 * RATE)
	for i in cut:
		out[i] = cry[i] * (1.0 if i < cut - fade else float(cut - i) / fade)
	out = Synth._add(out, tail, 0.75, cut - fade)
	return out

static func gurgle(seed_v: int, seconds: float) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var n := int(seconds * RATE)
	var b := Synth._buf(n)
	var nz := Synth._filter(Synth._brown(n, rng), RATE, Synth.LP, 560.0, 1.3)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += TAU * (15.0 + 7.0 * sin(t * 5.1) + 3.0 * sin(t * 13.0)) / RATE
		b[i] = nz[i] * pow(maxf(sin(ph), 0.0), 3.0) * exp(-2.0 * t) * minf(t / 0.01, 1.0) * 3.2
	for k in 8:
		var at := rng.randf_range(0.02, seconds * 0.7)
		var f := rng.randf_range(150.0, 270.0)
		b = Synth._tone_into(b, RATE, at, 0.07, f, f * 0.55, 42.0, 0.55 * exp(-1.8 * at))
	b = Synth._impulses_into(b, RATE, 0.0, seconds * 0.8, 34, 900.0, 1.5, 0.1, rng)
	return b

# ---------------------------------------------------------------------------------------------------- the butcher's work

## The cleaver landing: a thump, a wet smack, flesh parting; with `bone`, the crack of it.
static func chop(bone: bool, seed_v: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var b := Synth._buf(int(0.46 * RATE))
	b = Synth._tone_into(b, RATE, 0.0, 0.2, rng.randf_range(105.0, 130.0), 46.0, 20.0, 1.0)
	b = Synth._noise_into(b, RATE, 0.0, 0.09, Synth.LP, 1400.0, 0.8, 0.001, 38.0, 0.9, rng)
	b = Synth._swish_into(b, RATE, 0.015, 0.24, Synth.BP, 1700.0, 420.0, 1.6, 0.55, rng, 0.15)
	b = Synth._impulses_into(b, RATE, 0.03, 0.22, 24, 700.0, 1.2, 0.1, rng)
	if bone:
		b = Synth._impulses_into(b, RATE, 0.012, 0.03, 4, 2600.0, 2.5, 0.42, rng)
		b = Synth._ring_into(b, RATE, 0.012, 0.09, [rng.randf_range(1350.0, 1700.0), rng.randf_range(2300.0, 2700.0), 3900.0], 70.0, 0.26)
		b = Synth._tone_into(b, RATE, 0.012, 0.06, 420.0, 180.0, 60.0, 0.4)
	return b

## Blood leaving an artery: hissing pulses that weaken, with the patter of it landing.
static func spurt(seed_v: int, seconds: float) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var n := int(seconds * RATE)
	var nz := Synth._filter(Synth._filter(Synth._pink(n, rng), RATE, Synth.HP, 900.0, 0.7), RATE, Synth.LP, 6500.0, 0.7)
	for i in n:
		var t := float(i) / RATE
		var beat := pow(maxf(sin(TAU * 2.7 * t), 0.0), 2.0)
		nz[i] *= exp(-2.4 * t / seconds) * (0.18 + 0.9 * beat) * minf(t / 0.008, 1.0)
	return Synth._impulses_into(nz, RATE, 0.15, seconds * 0.85, int(40.0 * seconds), 2300.0, 1.4, 0.035, rng, true)

## A few drops hitting stone.
static func drops(seed_v: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var b := Synth._buf(int(0.5 * RATE))
	for k in rng.randi_range(2, 5):
		var at := rng.randf_range(0.0, 0.36)
		var f := rng.randf_range(900.0, 1900.0)
		b = Synth._tone_into(b, RATE, at, 0.05, f, f * 1.6, 70.0, rng.randf_range(0.3, 0.8), 0.001)
		b = Synth._noise_into(b, RATE, at, 0.03, Synth.BP, 2600.0, 1.2, 0.001, 90.0, 0.25, rng)
	return b

## A cut-off part landing.
static func squelch(seed_v: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var b := Synth._buf(int(0.34 * RATE))
	b = Synth._tone_into(b, RATE, 0.0, 0.16, rng.randf_range(80.0, 105.0), 48.0, 24.0, 0.9)
	b = Synth._noise_into(b, RATE, 0.0, 0.1, Synth.LP, 650.0, 0.8, 0.002, 30.0, 0.7, rng)
	b = Synth._impulses_into(b, RATE, 0.01, 0.16, 18, 520.0, 1.3, 0.12, rng)
	b = Synth._swish_into(b, RATE, 0.02, 0.2, Synth.BP, 1100.0, 380.0, 1.4, 0.3, rng, 0.2)
	return b

## The body dropping onto its stumps, or falling over.
static func thud(seed_v: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var b := Synth._buf(int(0.6 * RATE))
	b = Synth._tone_into(b, RATE, 0.0, 0.34, 74.0, 36.0, 11.0, 1.0)
	b = Synth._noise_into(b, RATE, 0.0, 0.16, Synth.LP, 320.0, 0.8, 0.002, 18.0, 0.9, rng)
	b = Synth._impulses_into(b, RATE, 0.02, 0.2, 20, 480.0, 1.2, 0.1, rng)
	return b

# ---------------------------------------------------------------------------------------------------- the room

## The idol's heart: two deep thumps.
static func heartbeat(seed_v: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var b := Synth._buf(int(0.95 * RATE))
	b = Synth._tone_into(b, RATE, 0.0, 0.4, 62.0, 38.0, 9.0, 1.0, 0.012)
	b = Synth._tone_into(b, RATE, 0.25, 0.42, 52.0, 34.0, 8.0, 0.72, 0.012)
	b = Synth._noise_into(b, RATE, 0.0, 0.2, Synth.LP, 150.0, 0.8, 0.01, 12.0, 0.6, rng)
	b = Synth._noise_into(b, RATE, 0.25, 0.2, Synth.LP, 130.0, 0.8, 0.01, 11.0, 0.45, rng)
	return b

## The gate between the idol's shins grinding open.
static func gate(seed_v: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var secs := 2.6
	var n := int(secs * RATE)
	var b := Synth._filter(Synth._brown(n, rng), RATE, Synth.LP, 240.0, 0.9)
	var scrape := Synth._filter(Synth._white(n, rng), RATE, Synth.BP, 820.0, 1.1)
	for i in n:
		var t := float(i) / RATE
		var env := minf(t / 0.12, 1.0) * (1.0 - smoothstep(2.1, 2.3, t))
		var judder := 0.55 + 0.45 * absf(sin(TAU * 11.0 * t + 2.0 * sin(TAU * 1.3 * t)))
		b[i] = (b[i] * 2.4 + scrape[i] * 0.22) * env * judder
	b = Synth._creak_into(b, RATE, 0.1, 1.9, 38.0, 64.0, 520.0, 0.5, rng)
	b = Synth._creak_into(b, RATE, 0.5, 1.5, 55.0, 90.0, 1300.0, 0.2, rng)
	b = Synth._tone_into(b, RATE, 2.2, 0.35, 66.0, 34.0, 10.0, 1.3)
	b = Synth._noise_into(b, RATE, 2.2, 0.2, Synth.LP, 500.0, 0.8, 0.002, 16.0, 0.9, rng)
	return b

## The idol's gift taking hold: a swelling chord with a struck bell on top.
static func boon(seed_v: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var secs := 3.0
	var n := int(secs * RATE)
	var b := Synth._buf(n)
	var notes := [110.0, 164.8, 220.0, 329.6, 440.0, 554.4]
	for k in notes.size():
		var f: float = notes[k]
		var det := rng.randf_range(0.996, 1.004)
		var amp := 0.5 / (1.0 + 0.5 * k)
		for i in n:
			var t := float(i) / RATE
			var env := smoothstep(0.0, 1.3 + 0.12 * k, t) * (1.0 - smoothstep(2.2, 3.0, t))
			b[i] += (sin(TAU * f * t) + 0.5 * sin(TAU * f * det * 2.0 * t)) * amp * env
	b = Synth._ring_into(b, RATE, 1.45, 1.4, [880.0, 1318.5, 1760.0, 2637.0], 3.2, 0.5)
	var air := Synth._filter(Synth._white(n, rng), RATE, Synth.HP, 5200.0, 0.7)
	for i in n:
		var t2 := float(i) / RATE
		b[i] += air[i] * 0.05 * smoothstep(0.3, 1.6, t2) * (1.0 - smoothstep(1.8, 2.9, t2))
	return b
