extends RefCounted
## The circuit of the Go-Kart car (kart_car_1): corner list -> smooth centre line sampled every metre, with banking, hills, the racing line the
## rivals follow and how fast each metre of it can be taken. Everything (road mesh, barriers, karts, lights) is placed with point(s, d):
##   s = metres along the lap from the start line, d = metres sideways, + = left (towards the infield on the main straight).

## Corner points (x, z), corner radius and road height (m), in driving order. The start line is on the leg from the last point to the first.
const CORNERS := [
	[Vector2(66, -124), 36.0, 0.4],   # turn 1: long banked left
	[Vector2(2, -114), 25.0, 4.6],    # turn 2: left, uphill
	[Vector2(-8, -46), 26.0, 6.2],    # turn 3: right over the crest
	[Vector2(-86, -54), 30.0, 3.4],   # turn 4: left, downhill
	[Vector2(-80, 6), 46.0, 0.6],     # chicane in
	[Vector2(-55, 40), 42.0, 0.0],    # chicane out
	[Vector2(-64, 112), 31.0, 0.6],   # turn 7: left into the tunnel
	[Vector2(6, 128), 90.0, 1.6],     # tunnel kink
	[Vector2(73, 106), 32.0, 0.4],    # turn 8: left onto the main straight
]
const START_Z := 12.0

var width: float = 14.0
var half: float = 7.0
var bank_strength: float = 7.0
var bank_max: float = 0.27
var grip: float = 11.5         # sideways grip (m/s2) that decides corner speed
var brake: float = 20.0        # braking the speed profile allows for

var n: int = 0
var length: float = 0.0
var ds: float = 1.0
var pos := PackedVector2Array()
var dir := PackedVector2Array()
var kap := PackedFloat32Array()   # curvature, + = left
var bank := PackedFloat32Array()  # tan(bank), + = left side low
var alt := PackedFloat32Array()   # height of the low edge
var slope := PackedFloat32Array() # climb of the centre line
var line := PackedFloat32Array()  # racing line offset
var line_kap := PackedFloat32Array()
var limit := PackedFloat32Array() # speed the racing line can be taken at
var braking := PackedFloat32Array() # 0..1, where karts stand on the brakes
var turns: Array[Dictionary] = [] # {s0, s1, apex, side, tight}

func _init(road_width: float = 14.0, road_grip: float = 11.5) -> void:
	width = road_width
	half = road_width * 0.5
	grip = road_grip
	_centre_line()
	_heights()
	_racing_line()
	_profile()
	_find_turns()

# ---------------------------------------------------------------- queries

func wrap_i(i: int) -> int:
	return posmod(i, n)

func _lerp(a: PackedFloat32Array, s: float) -> float:
	var u := fposmod(s, length) / ds
	var i := int(u)
	return lerpf(a[i % n], a[(i + 1) % n], u - i)

func centre(s: float) -> Vector2:
	var u := fposmod(s, length) / ds
	var i := int(u)
	return pos[i % n].lerp(pos[(i + 1) % n], u - i)

func forward(s: float) -> Vector2:
	var u := fposmod(s, length) / ds
	var i := int(u)
	return dir[i % n].lerp(dir[(i + 1) % n], u - i).normalized()

func curvature(s: float) -> float:
	return _lerp(kap, s)

func bank_at(s: float) -> float:
	return _lerp(bank, s)

func line_at(s: float) -> float:
	return _lerp(line, s)

func limit_at(s: float) -> float:
	return _lerp(limit, s)

func height(s: float, d: float) -> float:
	var t := _lerp(bank, s)
	return _lerp(alt, s) + half * absf(t) - d * t

func point(s: float, d: float, lift: float = 0.0) -> Vector3:
	var f := forward(s)
	var p := centre(s) + Vector2(f.y, -f.x) * d
	return Vector3(p.x, height(s, d) + lift, p.y)

func normal(s: float) -> Vector3:
	var f := forward(s)
	var b := _lerp(bank, s)
	var fwd := Vector3(f.x, _lerp(slope, s), f.y)
	var left := Vector3(f.y, -b, -f.x)
	return left.cross(fwd).normalized() * -1.0

## Right-handed frame sitting on the road: X right, Y road normal, Z backwards (so -Z drives forward).
func frame(s: float, d: float, lift: float = 0.0) -> Transform3D:
	var f := forward(s)
	var up := normal(s)
	var back := -Vector3(f.x, _lerp(slope, s), f.y).normalized()
	var x := up.cross(back).normalized()
	return Transform3D(Basis(x, up, x.cross(up).normalized()), point(s, d, lift))

## Same spot, but standing upright (for posts, towers and boards).
func upright(s: float, d: float, lift: float = 0.0) -> Transform3D:
	var f := forward(s)
	var back := Vector3(-f.x, 0.0, -f.y)
	return Transform3D(Basis(Vector3.UP.cross(back), Vector3.UP, back), point(s, d, lift))

## Nearest spot of the lap to a world (x, z): Vector2(s, d).
func locate(p: Vector2) -> Vector2:
	var best := 0
	var bd := INF
	for i in range(0, n, 6):
		var q := pos[i].distance_squared_to(p)
		if q < bd:
			bd = q
			best = i
	for k in range(best - 5, best + 6):
		var i := wrap_i(k)
		var q := pos[i].distance_squared_to(p)
		if q < bd:
			bd = q
			best = i
	var f := dir[best]
	var r := p - pos[best]
	return Vector2(best * ds + clampf(r.dot(f), -0.5, 0.5), r.dot(Vector2(f.y, -f.x)))

# ---------------------------------------------------------------- building the lap

static func _smooth(a: PackedFloat32Array, passes: int) -> PackedFloat32Array:
	var m := a.size()
	for q in passes:
		var b := a.duplicate()
		for i in m:
			b[i] = a[i] * 0.5 + (a[(i + 1) % m] + a[(i + m - 1) % m]) * 0.25
		a = b
	return a

static func _resample(p: PackedVector2Array, count: int) -> PackedVector2Array:
	var m := p.size()
	var total := 0.0
	for i in m:
		total += p[i].distance_to(p[(i + 1) % m])
	var out := PackedVector2Array()
	var step := total / count
	var i := 0
	var run := 0.0
	for k in count:
		var want := step * k
		while i < m - 1 and run + p[i].distance_to(p[i + 1]) < want:
			run += p[i].distance_to(p[i + 1])
			i += 1
		var seg := p[i].distance_to(p[(i + 1) % m])
		out.append(p[i].lerp(p[(i + 1) % m], (want - run) / maxf(seg, 0.0001)))
	return out

func _centre_line() -> void:
	var raw := PackedVector2Array()
	var m := CORNERS.size()
	for k in m:
		var p: Vector2 = CORNERS[k][0]
		var u: Vector2 = (p - (CORNERS[(k + m - 1) % m][0] as Vector2)).normalized()
		var v: Vector2 = ((CORNERS[(k + 1) % m][0] as Vector2) - p).normalized()
		var r: float = CORNERS[k][1]
		var ang := u.angle_to(v)
		var t := r * tan(absf(ang) * 0.5)
		var a := p - u * t
		var nrm := Vector2(-u.y, u.x) * signf(ang)
		var c := a + nrm * r
		var steps := maxi(int(absf(ang) * r / 1.5), 3)
		for j in steps + 1:
			raw.append(c + (a - c).rotated(ang * float(j) / steps))
	n = 700
	var pts := _resample(raw, n)
	for q in 46: # eases straights into corners like a real track's transition curves
		var b := pts.duplicate()
		for i in n:
			b[i] = pts[i] * 0.5 + (pts[(i + 1) % n] + pts[(i + n - 1) % n]) * 0.25
		pts = b
	var total := 0.0
	for i in n:
		total += pts[i].distance_to(pts[(i + 1) % n])
	n = int(round(total))
	pts = _resample(pts, n)
	# Start line: the sample of the main straight nearest START_Z.
	var first := 0
	var bd := INF
	for i in n:
		var d := absf(pts[i].y - START_Z) + (1000.0 if pts[i].x < 40.0 else 0.0)
		if d < bd:
			bd = d
			first = i
	pos.resize(n)
	for i in n:
		pos[i] = pts[(first + i) % n]
	length = 0.0
	for i in n:
		length += pos[i].distance_to(pos[(i + 1) % n])
	ds = length / n
	dir.resize(n)
	kap.resize(n)
	for i in n:
		dir[i] = (pos[(i + 1) % n] - pos[(i + n - 1) % n]).normalized()
	for i in n:
		kap[i] = -dir[(i + n - 1) % n].angle_to(dir[(i + 1) % n]) / (2.0 * ds) # y points down the screen: left is negative
	kap = _smooth(kap, 10)

func _heights() -> void:
	alt.resize(n)
	var keys: Array = []
	for c: Array in CORNERS:
		keys.append([locate(c[0]).x, c[2]])
	keys.append([0.0, 0.0])
	keys.append([length - 60.0, 0.0])
	keys.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var m := keys.size()
	for i in n:
		var s := i * ds
		var k := 0
		while k < m - 1 and float(keys[k + 1][0]) <= s:
			k += 1
		var a: Array = keys[k]
		var b: Array = keys[(k + 1) % m]
		var s1 := float(b[0]) + (length if k == m - 1 else 0.0)
		alt[i] = lerpf(a[1], b[1], smoothstep(0.0, 1.0, (s - float(a[0])) / maxf(s1 - float(a[0]), 0.01)))
	alt = _smooth(alt, 60)
	bank.resize(n)
	for i in n:
		bank[i] = clampf(kap[i] * bank_strength, -bank_max, bank_max)
	bank = _smooth(bank, 50)
	slope.resize(n)
	for i in n:
		var a := (i + n - 1) % n
		var b := (i + 1) % n
		slope[i] = (alt[b] + half * absf(bank[b]) - alt[a] - half * absf(bank[a])) / (2.0 * ds)

## Widest, straightest way round inside the road: relaxes the line until its bends are as gentle as the width allows.
func _racing_line() -> void:
	var m := n / 5
	var c := PackedVector2Array()
	var w := PackedVector2Array()
	var o := PackedFloat32Array()
	for k in m:
		var s := length * k / m
		var f := forward(s)
		c.append(centre(s))
		w.append(Vector2(f.y, -f.x))
		o.append(0.0)
	var lim := half - 1.7
	for q in 500:
		for k in m:
			var a := (k + m - 1) % m
			var b := (k + 1) % m
			var a2 := (k + m - 2) % m
			var b2 := (k + 2) % m
			var t := ((c[a] + w[a] * o[a] + c[b] + w[b] * o[b]) * 4.0 - (c[a2] + w[a2] * o[a2]) - (c[b2] + w[b2] * o[b2])) / 6.0
			o[k] = clampf((t - c[k]).dot(w[k]), -lim, lim)
	line.resize(n)
	for i in n:
		var u := float(i) / n * m
		var k := int(u)
		line[i] = lerpf(o[k % m], o[(k + 1) % m], u - k)
	line = _smooth(line, 12)

func _profile() -> void:
	line_kap.resize(n)
	var p := PackedVector2Array()
	for i in n:
		p.append(pos[i] + Vector2(dir[i].y, -dir[i].x) * line[i])
	for i in n:
		var a := p[(i + n - 4) % n]
		var b := p[i]
		var c := p[(i + 4) % n]
		line_kap[i] = -(b - a).angle_to(c - b) / maxf((c - a).length() * 0.5, 0.01)
	line_kap = _smooth(line_kap, 14)
	limit.resize(n)
	for i in n:
		limit[i] = minf(sqrt(grip * (1.0 + 2.0 * absf(bank[i])) / maxf(absf(line_kap[i]), 0.002)), 90.0)
	for q in 2: # brake in time for what comes next
		for k in range(n - 1, -1, -1):
			var nx := limit[(k + 1) % n]
			limit[k] = minf(limit[k], sqrt(nx * nx + 2.0 * brake * ds))
	braking.resize(n)
	for i in n:
		braking[i] = clampf((limit[i] - limit[(i + 6) % n]) / 2.2, 0.0, 1.0) * clampf((44.0 - limit[i]) / 10.0, 0.0, 1.0)
	braking = _smooth(braking, 16)

func _find_turns() -> void:
	var i := 0
	while i < n:
		if absf(kap[i]) > 0.0115:
			var j := i
			var apex := i
			while j < n and absf(kap[j]) > 0.0115 and signf(kap[j]) == signf(kap[i]):
				if absf(kap[j]) > absf(kap[apex]):
					apex = j
				j += 1
			if (j - i) * ds > 8.0:
				turns.append({"s0": i * ds, "s1": j * ds, "apex": apex * ds, "side": signf(kap[i]), "tight": absf(kap[apex])})
			i = j
		else:
			i += 1
