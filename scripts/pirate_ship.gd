extends StaticBody3D
## Cyber-pirate galleon (pirate_ship_1) for island_car_1, modelled plank by plank with pirate_kit.gd:
##  - lofted hull in weathered planking with raised wales, riveted armour plates, gunports with run-out guns, brass steam nacelles
##  - fore deck, waist with bulwarks and deck guns, and a walkable quarterdeck (two stairways, rail, helm) over the captain's cabin
##  - stern gallery with lit windows, balcony and lanterns; cyber-skull figurehead under the bowsprit
##  - three masts with tops, yards, bellying patched sails (jolly roger on the main), shrouds with ratlines, stays, blocks and cables
## Bow points to -Z. Origin = waterline (y 0), main deck at y = DECK_Y (1.5), quarterdeck at QDECK_Y. Uniform scale (pirate_ship_3d_scale)
## is set by the car on this node, so collision scales with it. Everything you can bump into is solid; rigging is not. The waist is open
## on the starboard side at z -2, where the gangplank lands.
## Optional: drop a model at res://assets/props/pirate_ship.glb and it replaces the code-built visuals (collision is kept).

const Kit := preload("res://scripts/pirate_kit.gd")
const Props := preload("res://scripts/pirate_props.gd")
const World := preload("res://scripts/pirate_world.gd")
const MODEL_PATH := "res://assets/props/pirate_ship.glb"
const FONT_PATH := "res://fonts/frosty_ui.tres"
const DECK_Y := 1.5
const QDECK_Y := 2.3
const QZ := 3.3 # front edge of the quarterdeck
const STAIR_Z := 1.95 # foot of the stairs
const STAIR_X0 := 1.15
const STAIR_X1 := 1.95
const GAP_Z0 := -2.55 # boarding gap (starboard)
const GAP_Z1 := -1.45
const RAIL_H := 0.34
const Z0 := -8.4
const Z1 := 7.2
const Z_LEN := 15.6
const M := 3.0 # metres per unit at the default scale (keeps textures and props at real size)
const WHITE := Color(1, 1, 1)
const OAK := Color(0.82, 0.74, 0.66)
const TAR := Color(0.40, 0.34, 0.30)

var _vis: Node3D
var _lights: Array[OmniLight3D] = []
var _time: float = 0.0
var _rng := RandomNumberGenerator.new()

# ---------------------------------------------------------------- hull math

static func _beam(t: float) -> float:
	if t < 0.34:
		return 2.7 * pow(sin(t / 0.34 * PI * 0.5), 0.75)
	if t < 0.72:
		return 2.7 + 0.08 * sin((t - 0.34) / 0.38 * PI)
	return lerpf(2.7, 2.15, smoothstep(0.72, 1.0, t))

static func _keel(t: float) -> float:
	return lerpf(-0.25, -1.15, smoothstep(0.0, 0.4, t)) + 0.65 * smoothstep(0.75, 1.0, t)

static func _top(t: float) -> float:
	# Low waist amidships (flush with the deck), sweeping up to the bow and stepping up to the quarterdeck.
	var bow := pow(maxf(1.0 - t / 0.3, 0.0), 2.0) * 2.0
	var stern := (QDECK_Y - DECK_Y + 0.03) * smoothstep(0.685, 0.755, t) + 0.55 * pow(maxf((t - 0.76) / 0.24, 0.0), 1.6)
	return DECK_Y + bow + stern

## Point on the +X half of the hull: t 0..1 bow->stern, a 0..PI/2 keel->gunwale.
static func _hull_pt(t: float, a: float) -> Vector3:
	var yb := _keel(t)
	var yt := _top(t)
	return Vector3(_beam(t) * pow(sin(a), 0.85), yb + (yt - yb) * (1.0 - cos(a)), lerpf(Z0, Z1, t))

static func _hull_normal(t: float, a: float) -> Vector3:
	var e := 0.012
	var n := (_hull_pt(minf(t + e, 1.0), a) - _hull_pt(maxf(t - e, 0.0), a)).cross(_hull_pt(t, minf(a + 0.03, PI * 0.5)) - _hull_pt(t, maxf(a - 0.03, 0.0)))
	if n.length() < 0.00001:
		return Vector3(1.0, 0.0, 0.0)
	n = n.normalized()
	var p := _hull_pt(t, a)
	if n.dot(Vector3(p.x, p.y - (_keel(t) + _top(t)) * 0.5, 0.0)) < 0.0:
		n = -n
	return n

static func _a_at_height(t: float, y: float) -> float:
	var yb := _keel(t)
	var yt := _top(t)
	return acos(clampf(1.0 - (y - yb) / maxf(yt - yb, 0.01), -1.0, 1.0))

static func _side_x(t: float, y: float) -> float:
	return _hull_pt(t, _a_at_height(t, y)).x

static func _t_of(z: float) -> float:
	return clampf((z - Z0) / Z_LEN, 0.0, 1.0)

## Hull point at height y on side sg, pushed out by `off`.
static func _at_y(z: float, y: float, sg: float, off: float = 0.0) -> Vector3:
	var t := _t_of(z)
	var a := _a_at_height(t, y)
	var p := _hull_pt(t, a) + _hull_normal(t, a) * off
	return Vector3(p.x * sg, p.y, p.z)

# ---------------------------------------------------------------- walking the deck (for the crew)

## Walk height under a ship-space point.
static func local_height(x: float, z: float) -> float:
	if z >= QZ:
		return QDECK_Y
	var ax := absf(x)
	if z > STAIR_Z and ax > STAIR_X0 and ax < STAIR_X1:
		return lerpf(DECK_Y, QDECK_Y, (z - STAIR_Z) / (QZ - STAIR_Z))
	return DECK_Y

func deck_height(x: float, z: float) -> float:
	var p := global_transform.affine_inverse() * Vector3(x, 0.0, z)
	if p.z < Z0 or p.z > Z1 or absf(p.x) > _side_x(_t_of(p.z), DECK_Y) + 0.2:
		return global_position.y - 3.0
	return global_position.y + local_height(p.x, p.z) * scale.x

## Nearest spot a pirate may stand on: inside the bulwarks, not through the cabin wall.
func keep_on_deck(pos: Vector3) -> Vector3:
	var inv := global_transform.affine_inverse()
	var p := inv * pos
	var up := pos.y - global_position.y > (DECK_Y + QDECK_Y) * 0.5 * scale.x
	p.z = clampf(p.z, -6.3, 6.75)
	var on_stairs := absf(p.x) > STAIR_X0 + 0.08 and absf(p.x) < STAIR_X1 - 0.08
	if not on_stairs or (p.z < STAIR_Z + 0.3 and not up):
		if up:
			p.z = maxf(p.z, QZ + 0.14)
		elif not on_stairs:
			p.z = minf(p.z, STAIR_Z - 0.05 if absf(p.x) > STAIR_X0 - 0.1 else QZ - 0.16)
	elif p.z > STAIR_Z and p.z < QZ:
		p.x = signf(p.x) * clampf(absf(p.x), STAIR_X0 + 0.14, STAIR_X1 - 0.14)
	var lim := _side_x(_t_of(p.z), local_height(p.x, p.z)) - 0.24
	p.x = clampf(p.x, -lim, lim)
	var out := global_transform * p
	return Vector3(out.x, pos.y, out.z)

## Where to walk next to get from one deck spot to another (round by the stairs when the levels differ).
func route(from: Vector3, to: Vector3) -> Vector3:
	var inv := global_transform.affine_inverse()
	var a := inv * from
	var b := inv * to
	var mid := (DECK_Y + QDECK_Y) * 0.5
	var a_up := a.z > STAIR_Z and (a.z >= QZ or (absf(a.x) > STAIR_X0 and absf(a.x) < STAIR_X1 and a.y > mid))
	var b_up := b.z >= QZ - 0.25 and b.y > mid - 0.1
	var sg := 1.0 if a.x >= 0.0 else -1.0
	var sx := sg * (STAIR_X0 + STAIR_X1) * 0.5
	var on_stairs := absf(a.x) > STAIR_X0 and absf(a.x) < STAIR_X1 and a.z > STAIR_Z - 0.1 and a.z < QZ + 0.05
	if b_up and a.z < QZ:
		var q := Vector3(sx, 0, QZ + 0.4) if on_stairs or (absf(a.x - sx) < 0.2 and a.z < STAIR_Z + 0.2) else Vector3(sx, 0, STAIR_Z - 0.3)
		return global_transform * q
	if not b_up and (a_up or on_stairs):
		var q2 := Vector3(sx, 0, STAIR_Z - 0.4) if on_stairs or absf(a.x - sx) < 0.2 else Vector3(sx, 0, QZ + 0.3)
		return global_transform * q2
	return to

# ---------------------------------------------------------------- setup

func _ready() -> void:
	name = "pirate_ship_1"
	_rng.seed = 1717
	_vis = Node3D.new()
	_vis.name = "ShipVisual"
	add_child(_vis)
	_make_collision()
	if ResourceLoader.exists(MODEL_PATH):
		var ps := load(MODEL_PATH) as PackedScene
		if ps != null:
			_vis.add_child(ps.instantiate())
			return
	var k := Kit.new()
	k.uv_scale = M
	_hull(k)
	_decks(k)
	_bulwarks(k)
	_gunports(k)
	_quarterdeck(k)
	_stern(k)
	_bow(k)
	k.commit(_vis, true, "Ship")
	var r := Kit.new()
	r.uv_scale = M
	_rig(r)
	r.commit(_vis, true, "Rigging")
	var d := Kit.new()
	_deck_props(d)
	d.commit(_vis, true, "DeckProps")
	d.commit_solids(self)

func _shade(lo: float = 0.75, hi: float = 1.05, base: Color = OAK) -> Color:
	return base * Kit.shade(_rng, lo, hi)

## Real-size prop at a ship-space spot.
func _prop(k: Kit, pos: Vector3, yaw: float, body: Callable) -> void:
	k.xf = Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE / M), pos)
	body.call()
	k.xf = Transform3D.IDENTITY

func _light(pos: Vector3, col: Color, energy: float, r: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = r
	l.position = pos
	l.distance_fade_enabled = true
	l.distance_fade_begin = 70.0
	l.distance_fade_length = 20.0
	l.set_meta("base", energy)
	_vis.add_child(l)
	_lights.append(l)

# ---------------------------------------------------------------- collision

func _make_collision() -> void:
	var k := Kit.new()
	for sg: float in [-1.0, 1.0]:
		k.surf(&"hull", 34, 12, func(u: float, v: float) -> Vector3:
			var p := _hull_pt(u, v * PI * 0.5)
			return Vector3(p.x * sg, p.y, p.z), Vector2(1, 1), Vector3(-sg * 1000.0, 0.6, 0))
	_deck_surface(k, &"hull", DECK_Y, Z0, QZ + 0.1)
	_deck_surface(k, &"hull", QDECK_Y, QZ, Z1)
	k.quad(&"hull", Vector3(-2.2, -0.4, Z1), Vector3(2.2, -0.4, Z1), Vector3(2.2, 3.6, Z1), Vector3(-2.2, 3.6, Z1), Vector3.BACK, Vector3.RIGHT)
	var sh := k.mesh_of(&"hull").create_trimesh_shape() as ConcavePolygonShape3D
	sh.backface_collision = true
	var cs := CollisionShape3D.new()
	cs.name = "HullShape"
	cs.shape = sh
	add_child(cs)
	var s := Kit.new()
	# Cabin front, between and beside the stairs.
	s.solid_box(Vector3(0, (DECK_Y + QDECK_Y) * 0.5, QZ + 0.06), Vector3(STAIR_X0 * 2.0, QDECK_Y - DECK_Y, 0.12))
	for sg: float in [-1.0, 1.0]:
		s.solid_box(Vector3(sg * (STAIR_X1 + 0.40), 1.95, QZ + 0.06), Vector3(0.80, 0.9, 0.12))
		# Stairs: one smooth ramp, with a stringer wall on the inboard side.
		var sx := sg * (STAIR_X0 + STAIR_X1) * 0.5
		# One convex wedge: up the stairs, over the deck edge and gently down into the quarterdeck, so there is no lip to catch on.
		s.solid_profile(sx - (STAIR_X1 - STAIR_X0) * 0.5, sx + (STAIR_X1 - STAIR_X0) * 0.5, PackedVector2Array([Vector2(STAIR_Z - 0.03, DECK_Y - 0.01), Vector2(QZ - 0.14, QDECK_Y + 0.014), Vector2(QZ + 0.34, QDECK_Y - 0.008), Vector2(QZ + 0.30, DECK_Y - 0.1), Vector2(STAIR_Z, DECK_Y - 0.1)]))
		var dy := QDECK_Y - DECK_Y
		var dz := QZ - STAIR_Z
		for ex: float in [STAIR_X0, STAIR_X1]: # plumb stringer walls: a tilted box would lean out over the deck beside it
			var zf := STAIR_Z - 0.1
			var zt := QZ + 0.1
			s.solid_profile(sg * ex - 0.025, sg * ex + 0.025, PackedVector2Array([Vector2(zf, DECK_Y - 0.05), Vector2(zf, DECK_Y + 0.28), Vector2(zt, DECK_Y + 0.28 + dy * (zt - zf) / dz), Vector2(zt, DECK_Y - 0.05)]))
		# Quarterdeck rail: front runs (open at the stairs) and sides.
		s.solid_box(Vector3(sg * 0.6, QDECK_Y + 0.17, QZ + 0.04), Vector3(1.15, RAIL_H, 0.05))
		s.solid_box(Vector3(sg * (STAIR_X1 + 0.36), QDECK_Y + 0.17, QZ + 0.04), Vector3(0.72, RAIL_H, 0.05))
	# Bulwarks all round, following the hull (gap for the gangplank).
	for sg: float in [-1.0, 1.0]:
		var z := -7.6
		while z < Z1 - 0.05:
			var z2 := minf(z + 0.5, Z1)
			if sg > 0.0 and z < GAP_Z0 and z2 > GAP_Z0:
				z2 = GAP_Z0
			if sg > 0.0 and z >= GAP_Z0 - 0.01 and z < GAP_Z1 - 0.01:
				z = GAP_Z1
				continue
			var y := QDECK_Y if z >= QZ - 0.01 else (DECK_Y if z < 2.4 else lerpf(DECK_Y, QDECK_Y, (z - 2.4) / 0.9))
			var a := _at_y(z, y, sg, -0.05)
			var b := _at_y(z2, y, sg, -0.05)
			a.y = y + 0.2
			b.y = y + 0.2
			var d := (b - a).normalized()
			s.solid_box((a + b) * 0.5, Vector3(0.1, 0.5, a.distance_to(b) + 0.06), Basis(Vector3.UP.cross(d).normalized(), Vector3.UP, d))
			z = z2
	s.solid_box(Vector3(0, QDECK_Y + 0.2, Z1 - 0.06), Vector3(4.2, 0.5, 0.1))
	for mz: float in [-4.6, -0.7, 4.4]:
		s.solid_cyl(Vector3(0, DECK_Y, mz), 0.20, 5.0)
	s.commit_solids(self)

## Planked deck following the hull sides at height y. Slight camber shows in the light, not in the collision.
func _deck_surface(k: Kit, m: StringName, y: float, za: float, zb: float) -> void:
	k.surf(m, 30, 10, func(u: float, v: float) -> Vector3:
		var z := lerpf(za, zb, u)
		var x := maxf(_side_x(_t_of(z), y) - 0.02, 0.0)
		return Vector3(lerpf(-x, x, v), y, z), Vector2((zb - za) * M / 2.4, 5.4 * M / 2.4))

# ---------------------------------------------------------------- hull

## Raised strip of hull skin between two heights (wale, plate, trim) with proper edges.
func _strake(k: Kit, m: StringName, z0: float, z1: float, y0: Callable, y1: Callable, off: float, sg: float, seg: int = 24) -> void:
	var tile := float(Kit.TILE.get(m, 1.0))
	var len_u := (z1 - z0) * M / tile
	var outer := func(u: float, v: float) -> Vector3:
		var z := lerpf(z0, z1, u)
		return _at_y(z, lerpf(y0.call(z), y1.call(z), v), sg, off)
	k.surf(m, seg, 2, outer, Vector2(len_u, maxf(0.1, (y1.call(0.0) - y0.call(0.0)) * M / tile)), Vector3(-sg * 1000.0, 0.5, 0))
	for e: float in [0.0, 1.0]:
		k.surf(m, seg, 1, func(u: float, v: float) -> Vector3:
			var z := lerpf(z0, z1, u)
			return _at_y(z, lerpf(y0.call(z), y1.call(z), e), sg, off * v), Vector2(len_u, 0.05), Vector3(0, 100.0 if e == 0.0 else -100.0, 0))

func _hull(k: Kit) -> void:
	for sg: float in [-1.0, 1.0]:
		k.tint = Color(0.80, 0.70, 0.62)
		k.surf(&"hull", 64, 22, func(u: float, v: float) -> Vector3:
			var p := _hull_pt(u, v * PI * 0.5)
			return Vector3(p.x * sg, p.y, p.z), Vector2(Z_LEN * M / 2.4, 4.6 * M / 2.4), Vector3(-sg * 1000.0, 0.6, 0), func(u: float, v: float) -> Color:
			var y := _hull_pt(u, v * PI * 0.5).y
			var c := Color(0.82, 0.72, 0.64).lerp(Color(0.30, 0.34, 0.28), 1.0 - smoothstep(-0.02, 0.16, y)) # weed below the waterline
			return c * lerpf(0.86, 1.0, smoothstep(0.1, 0.6, y)))
		# Wales: heavy rubbing strakes, tarred black, and painted topside bands.
		for w: Array in [[0.46, 0.60, 0.055], [1.34, 1.45, 0.06]]:
			k.tint = TAR
			_strake(k, &"timber", -7.9, 7.15, func(_z: float) -> float: return w[0], func(_z: float) -> float: return w[1], w[2], sg, 44)
		k.tint = Color(0.62, 0.15, 0.10)
		_strake(k, &"timber", -7.2, 7.1, func(_z: float) -> float: return 1.22, func(_z: float) -> float: return 1.33, 0.022, sg, 44)
		# Riveted armour along the waterline and at bow and stern: separate plates, no two alike.
		k.tint = WHITE
		var z := -6.9
		while z < 6.4:
			var w := _rng.randf_range(0.85, 1.35)
			var lo := 0.02 + _rng.randf_range(-0.03, 0.03)
			var hi := 0.40 + _rng.randf_range(-0.03, 0.02)
			k.tint = Kit.shade(_rng, 0.62, 1.0)
			_plate(k, z, minf(z + w, 6.6), lo, hi, sg)
			z += w + 0.025
		for b: Array in [[-7.3, -6.45], [-6.40, -5.6], [5.0, 5.7], [5.75, 6.6]]:
			k.tint = Kit.shade(_rng, 0.6, 1.0)
			_plate(k, b[0], b[1], 0.66, 1.18, sg)
		k.tint = WHITE
		# Glowing conduit between the wales and gold gunwale beading.
		var line := PackedVector3Array()
		for i in 41:
			line.append(_at_y(lerpf(-6.6, 6.9, i / 40.0), 0.635, sg, 0.045))
		k.tube(&"neon_cyan", line, 0.014, 0.014, 5)
		for i in range(0, 41, 4):
			k.ring(&"brass", line[i], Vector3.BACK, 0.028, 0.012, 8, 4)
	# Keel and stem post.
	k.tint = TAR
	var keel := PackedVector3Array()
	for i in 20:
		keel.append(Vector3(0, _keel(i / 19.0) - 0.03, lerpf(Z0 + 0.1, Z1, i / 19.0)))
	k.tube(&"timber", keel, 0.11, 0.11, 6)
	k.tube(&"timber", Kit.smooth(PackedVector3Array([Vector3(0, -0.4, Z0 + 0.25), Vector3(0, 0.5, Z0 - 0.05), Vector3(0, 1.6, Z0 - 0.12), Vector3(0, 2.6, Z0 - 0.2), Vector3(0, 3.3, Z0 - 0.35)])), 0.13, 0.10, 8)
	k.tint = WHITE

func _plate(k: Kit, z0: float, z1: float, y0: float, y1: float, sg: float) -> void:
	_strake(k, &"iron", z0, z1, func(_z: float) -> float: return y0, func(_z: float) -> float: return y1, 0.032, sg, 5)
	var n := maxi(int((z1 - z0) / 0.2), 2)
	for i in n + 1:
		for y: float in [y0 + 0.035, y1 - 0.035]:
			var p := _at_y(lerpf(z0 + 0.035, z1 - 0.035, float(i) / n), y, sg, 0.034)
			k.ball(&"iron", p, Vector3(0.008, 0.014, 0.014), 6, 4)

# ---------------------------------------------------------------- decks and bulwarks

func _decks(k: Kit) -> void:
	k.tint = Color(0.92, 0.84, 0.74)
	_deck_surface(k, &"deck", DECK_Y, Z0 + 0.1, QZ + 0.1)
	_deck_surface(k, &"deck", QDECK_Y, QZ - 0.02, Z1)
	# Waterway: dark margin plank where deck meets hull.
	k.tint = TAR
	for sg: float in [-1.0, 1.0]:
		for run: Array in [[-7.5, QZ, DECK_Y], [QZ, Z1 - 0.05, QDECK_Y]]:
			var seg := 30 if float(run[1]) < 4.0 else 12
			for i in seg:
				var z0 := lerpf(run[0], run[1], float(i) / seg)
				var z1 := lerpf(run[0], run[1], float(i + 1) / seg)
				if sg > 0.0 and z1 > GAP_Z0 and z0 < GAP_Z1:
					continue
				var a := _at_y(z0, run[2], sg, -0.10)
				var b := _at_y(z1, run[2], sg, -0.10)
				k.beam(&"timber", Vector3(a.x, float(run[2]) + 0.012, z0), Vector3(b.x, float(run[2]) + 0.012, z1), 0.13, 0.03, 0.008)
	k.tint = WHITE
	# Cargo hatch: coaming flush enough to walk over, iron-strapped grating with light from below.
	for x in 9:
		k.tint = _shade(0.6, 0.85)
		k.box(&"timber", Vector3(-0.56 + x * 0.14, DECK_Y + 0.004, 0.55), Vector3(0.05, 0.016, 1.1), Basis.IDENTITY, 2, 0.004)
	for z in 9:
		k.tint = _shade(0.6, 0.85)
		k.box(&"timber", Vector3(0, DECK_Y + 0.006, 0.02 + z * 0.133), Vector3(1.16, 0.014, 0.05), Basis.IDENTITY, 0, 0.004)
	k.tint = WHITE
	k.quad(&"neon_cyan", Vector3(-0.56, DECK_Y + 0.001, 0.0), Vector3(0.56, DECK_Y + 0.001, 0.0), Vector3(0.56, DECK_Y + 0.001, 1.1), Vector3(-0.56, DECK_Y + 0.001, 1.1), Vector3.UP, Vector3.RIGHT, Vector2.ZERO, Color(0.03, 0.03, 0.04))

func _bulwarks(k: Kit) -> void:
	for sg: float in [-1.0, 1.0]:
		# Inner planking of the high bow and stern sides.
		for run: Array in [[-7.95, -3.9], [2.5, QZ], [QZ, 7.15]]:
			var floor_y := QDECK_Y if float(run[0]) >= QZ else DECK_Y
			k.tint = Color(0.60, 0.16, 0.11) if floor_y == DECK_Y else Color(0.70, 0.62, 0.54)
			k.surf(&"hull", 16, 4, func(u: float, v: float) -> Vector3:
				var z := lerpf(run[0], run[1], u)
				var t := _t_of(z)
				return _at_y(z, lerpf(minf(floor_y, _top(t)), _top(t), v), sg, -0.07), Vector2((float(run[1]) - float(run[0])) * M / 2.4, 0.35), Vector3(sg * 100.0, 2.0, 0))
		# Waist: post-and-plank bulwark standing on the rim.
		var z := -4.05
		while z < 2.62:
			var z2 := z + 0.42
			var gap := sg > 0.0 and z2 > GAP_Z0 + 0.02 and z < GAP_Z1 - 0.02
			var a := _at_y(z, DECK_Y - 0.005, sg, -0.06)
			var b := _at_y(z2, DECK_Y - 0.005, sg, -0.06)
			if not gap:
				k.tint = _shade(0.7, 0.95, TAR * 1.5)
				k.box(&"timber", a + Vector3(0, 0.17, 0), Vector3(0.075, 0.36, 0.075), Basis.IDENTITY, 1, 0.01)
				for q in 3:
					k.tint = _shade(0.72, 1.05, Color(0.78, 0.68, 0.58))
					k.beam(&"timber", a + Vector3(sg * 0.03, 0.065 + q * 0.094, 0), b + Vector3(sg * 0.03, 0.065 + q * 0.094, 0), 0.032, 0.088, 0.008)
				k.tint = Color(0.60, 0.16, 0.11)
				k.beam(&"timber", a + Vector3(sg * 0.055, 0.30, 0), b + Vector3(sg * 0.055, 0.30, 0), 0.02, 0.05, 0.005)
			z = z2
		# Cap rail: one broad moulded plank all round.
		var cap := PackedVector3Array()
		for i in 61:
			var zz := lerpf(-7.95, 7.15, i / 60.0)
			var top := _top(_t_of(zz))
			var y := top + (0.34 if zz > -4.1 and zz < 2.6 else 0.34 * (smoothstep(-4.7, -4.1, zz) if zz < 0.0 else 1.0 - smoothstep(2.6, 3.2, zz)))
			cap.append(_at_y(zz, top, sg, -0.03) * Vector3(1, 0, 1) + Vector3(0, y + 0.01, 0))
		for i in 60:
			var mid := (cap[i].z + cap[i + 1].z) * 0.5
			if sg > 0.0 and mid > GAP_Z0 - 0.05 and mid < GAP_Z1 + 0.05:
				continue
			k.tint = _shade(0.8, 1.0, Color(0.62, 0.5, 0.40))
			k.beam(&"timber", cap[i], cap[i + 1], 0.17, 0.045, 0.012)
			k.tint = WHITE
			k.beam(&"brass", cap[i] + Vector3(sg * 0.083, -0.012, 0), cap[i + 1] + Vector3(sg * 0.083, -0.012, 0), 0.012, 0.018, 0.003)
		# Belaying pins along the rail with coiled line.
		for zz: float in [-3.75, -3.0, 0.15, 1.55, 2.2]:
			var p := _at_y(zz, DECK_Y, sg, -0.15)
			for q in 4:
				var o := p + Vector3(0, 0.30, (q - 1.5) * 0.085)
				k.tint = _shade(0.7, 1.0)
				k.lathe(&"timber", o - Vector3(0, 0.09, 0), PackedVector2Array([Vector2(0.009, 0.0), Vector2(0.010, 0.1), Vector2(0.016, 0.115), Vector2(0.011, 0.15), Vector2(0.015, 0.19), Vector2(0.0, 0.2)]), 7)
				k.tint = WHITE
				if q % 2 == 0:
					for c in 3:
						k.ring(&"rope", o + Vector3(sg * -0.012, -0.075 - c * 0.012, 0), Vector3.RIGHT, 0.055 + c * 0.006, 0.010, 10, 4, 1.35)
	# Gangway posts with lanterns either side of the boarding gap.
	for gz: float in [GAP_Z0 - 0.02, GAP_Z1 + 0.02]:
		var p := _at_y(gz, DECK_Y, 1.0, -0.06)
		k.tint = Color(0.6, 0.5, 0.4)
		k.box(&"timber", p + Vector3(0, 0.32, 0), Vector3(0.11, 0.70, 0.11), Basis.IDENTITY, 1, 0.015)
		k.tint = WHITE
		k.lathe(&"brass", p + Vector3(0, 0.67, 0), PackedVector2Array([Vector2(0.075, 0.0), Vector2(0.075, 0.02), Vector2(0.03, 0.04), Vector2(0.05, 0.09), Vector2(0.0, 0.14)]), 10)

# ---------------------------------------------------------------- guns

func _gunports(k: Kit) -> void:
	for sg: float in [-1.0, 1.0]:
		for cz: float in [-4.6, -3.1, -0.6, 0.9, 2.4, 3.9]:
			var p := _at_y(cz, 0.95, sg, 0.0)
			var n := _hull_normal(_t_of(cz), _a_at_height(_t_of(cz), 0.95))
			n.x *= sg
			var b := Basis(n.cross(Vector3.UP).normalized() * -1.0, Vector3.UP, n)
			b = Basis(Vector3.UP.cross(n).normalized(), n.cross(Vector3.UP.cross(n)).normalized(), n)
			k.xf = Transform3D(b, p)
			k.box(&"dark", Vector3(0, 0, -0.02), Vector3(0.40, 0.36, 0.1))
			k.tint = Color(0.62, 0.15, 0.10)
			for e: Array in [[Vector3(0, 0.205, 0.04), Vector3(0.50, 0.05, 0.09)], [Vector3(0, -0.205, 0.04), Vector3(0.50, 0.05, 0.09)], [Vector3(-0.225, 0, 0.04), Vector3(0.05, 0.36, 0.09)], [Vector3(0.225, 0, 0.04), Vector3(0.05, 0.36, 0.09)]]:
				k.box(&"timber", e[0], e[1], Basis.IDENTITY, 0, 0.008)
			# Lid triced up, with strap hinges and lanyard.
			var lb := Basis(Vector3.RIGHT, -1.05)
			var lo := Vector3(0, 0.225, 0.08)
			k.tint = _shade(0.7, 0.9, Color(0.62, 0.5, 0.42))
			k.box(&"timber", lo + lb * Vector3(0, -0.19, 0.02) * Vector3(1, -1, 1) * Vector3(1, -1, 1), Vector3(0.42, 0.38, 0.035), lb, 0, 0.008)
			k.tint = WHITE
			for hx: float in [-0.13, 0.13]:
				k.box(&"iron", lo + lb * Vector3(hx, -0.17, 0.042), Vector3(0.035, 0.34, 0.012), lb, 1, 0.004)
				k.rope(lo + lb * Vector3(hx, -0.34, 0.05), Vector3(hx * 0.6, 0.62, 0.04), 0.0, 0.007, &"rope", 2, 4)
			# Run-out gun with plasma coils.
			k.lathe(&"iron", Vector3(0, -0.02, -0.05), PackedVector2Array([Vector2(0.115, 0.0), Vector2(0.098, 0.42), Vector2(0.112, 0.44), Vector2(0.122, 0.50), Vector2(0.118, 0.545), Vector2(0.066, 0.545), Vector2(0.06, 0.35), Vector2(0.0, 0.35)]), 16, Basis(Vector3.RIGHT, PI * 0.5 + 0.03))
			for q in 2:
				k.ring(&"neon_cyan", Vector3(0, -0.025, 0.20 + q * 0.06), Vector3.BACK, 0.110, 0.008, 16, 4)
			k.xf = Transform3D.IDENTITY
		# Steam nacelle: brass turbine, glowing fan, pipes and exhaust.
		var tx := _side_x(_t_of(5.4), 0.62) * sg
		var ax := Basis(Vector3.BACK, -sg * PI * 0.5)
		k.lathe(&"brass", Vector3(tx - sg * 0.1, 0.62, 5.4), PackedVector2Array([Vector2(0.40, 0.0), Vector2(0.52, 0.1), Vector2(0.54, 0.55), Vector2(0.60, 0.58), Vector2(0.60, 0.68), Vector2(0.52, 0.72), Vector2(0.46, 0.72), Vector2(0.44, 0.6), Vector2(0.0, 0.6)]), 26, ax)
		k.lathe(&"iron", Vector3(tx - sg * 0.1, 0.62, 5.4), PackedVector2Array([Vector2(0.56, 0.22), Vector2(0.575, 0.22), Vector2(0.575, 0.30), Vector2(0.56, 0.30)]), 26, ax)
		for q in 9:
			var ang := TAU * q / 9.0
			k.box(&"steel", Vector3(tx + sg * 0.53, 0.62 + sin(ang) * 0.25, 5.4 + cos(ang) * 0.25), Vector3(0.02, 0.38, 0.14), Basis(Vector3.RIGHT, -ang + PI * 0.5) * Basis(Vector3.UP, 0.6), 1, 0.004)
		k.ring(&"neon_magenta", Vector3(tx + sg * 0.61, 0.62, 5.4), Vector3.RIGHT, 0.50, 0.016, 28, 5)
		k.ball(&"brass", Vector3(tx + sg * 0.55, 0.62, 5.4), Vector3(0.13, 0.10, 0.10), 14, 8)
		for q in 12:
			var ang := TAU * q / 12.0
			k.ball(&"brass", Vector3(tx + sg * 0.585, 0.62 + sin(ang) * 0.565, 5.4 + cos(ang) * 0.565), Vector3.ONE * 0.018, 6, 4)
		k.tube(&"brass", Kit.smooth(PackedVector3Array([Vector3(tx + sg * 0.2, 1.05, 5.1), Vector3(tx + sg * 0.22, 1.35, 5.0), Vector3(tx + sg * 0.18, 1.5, 4.6), Vector3(tx + sg * 0.08, 1.5, 3.9)])), 0.06, 0.06, 10)
		k.tube(&"iron", Kit.smooth(PackedVector3Array([Vector3(tx + sg * 0.25, 1.05, 5.65), Vector3(tx + sg * 0.3, 1.6, 5.75), Vector3(tx + sg * 0.42, 2.0, 6.0), Vector3(tx + sg * 0.50, 2.2, 6.3)])), 0.055, 0.075, 10)
		_light(Vector3(tx + sg * 1.1, 0.75, 5.4), Color(1.0, 0.35, 0.9), 0.8, 5.0)

# ---------------------------------------------------------------- quarterdeck and cabin

static func _baluster(k: Kit, p: Vector3, h: float, m: StringName = &"timber") -> void:
	k.lathe(m, p, PackedVector2Array([Vector2(0.020, 0.0), Vector2(0.020, h * 0.12), Vector2(0.011, h * 0.2), Vector2(0.024, h * 0.42), Vector2(0.012, h * 0.68), Vector2(0.018, h * 0.8), Vector2(0.013, h * 0.9), Vector2(0.020, h)]), 8)

func _rail(k: Kit, a: Vector3, b: Vector3, h: float = RAIL_H) -> void:
	var n := maxi(int(a.distance_to(b) / 0.15), 1)
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		if i == 0 or i == n:
			k.tint = Color(0.6, 0.48, 0.38)
			k.box(&"timber", p + Vector3(0, h * 0.5 + 0.015, 0), Vector3(0.07, h + 0.09, 0.07), Basis.IDENTITY, 1, 0.01)
			k.tint = WHITE
			k.ball(&"brass", p + Vector3(0, h + 0.085, 0), Vector3(0.038, 0.04, 0.038), 10, 6)
		else:
			k.tint = _shade(0.8, 1.0, Color(0.78, 0.62, 0.48))
			_baluster(k, p, h)
	k.tint = Color(0.60, 0.46, 0.36)
	k.beam(&"timber", a + Vector3(0, h + 0.01, 0), b + Vector3(0, h + 0.01, 0), 0.085, 0.038, 0.01)
	k.beam(&"timber", a + Vector3(0, 0.012, 0), b + Vector3(0, 0.012, 0), 0.07, 0.024, 0.006)
	k.tint = WHITE

## Leaded window with lit panes: w x h, facing +Z in the current transform.
func _window(k: Kit, c: Vector3, w: float, h: float, arched: bool = true) -> void:
	k.quad(&"neon_amber", c + Vector3(-w, -h, 0) * 0.5, c + Vector3(w, -h, 0) * 0.5, c + Vector3(w, h, 0) * 0.5, c + Vector3(-w, h, 0) * 0.5, Vector3.BACK, Vector3.RIGHT, Vector2.ZERO, Color(0.62, 0.55, 0.45))
	for i in range(1, 3):
		k.box(&"dark", c + Vector3(-w * 0.5 + w * i / 3.0, 0, 0.008), Vector3(0.012, h, 0.012), Basis.IDENTITY, 1, 0.002)
	for i in range(1, 4):
		k.box(&"dark", c + Vector3(0, -h * 0.5 + h * i / 4.0, 0.008), Vector3(w, 0.012, 0.012), Basis.IDENTITY, 0, 0.002)
	for sx: float in [-1.0, 1.0]:
		k.box(&"gold", c + Vector3(sx * (w * 0.5 + 0.02), 0, 0.015), Vector3(0.045, h + 0.06, 0.05), Basis.IDENTITY, 1, 0.008)
	k.box(&"gold", c + Vector3(0, -h * 0.5 - 0.02, 0.02), Vector3(w + 0.12, 0.045, 0.07), Basis.IDENTITY, 0, 0.008)
	if arched:
		for i in 7:
			var a := PI * (i + 0.5) / 7.0
			k.box(&"gold", c + Vector3(cos(a) * (w * 0.5 + 0.01), h * 0.5 + sin(a) * 0.06, 0.02), Vector3(0.05, 0.085, 0.05), Basis(Vector3.BACK, a), 1, 0.008)
	else:
		k.box(&"gold", c + Vector3(0, h * 0.5 + 0.02, 0.02), Vector3(w + 0.09, 0.045, 0.06), Basis.IDENTITY, 0, 0.008)

func _quarterdeck(k: Kit) -> void:
	# Cabin front: vertical panelling, door, windows.
	for i in 23:
		var x := -2.42 + i * 0.22
		if absf(x) < 0.28:
			continue
		k.tint = _shade(0.75, 1.05, Color(0.72, 0.58, 0.46))
		k.box(&"timber", Vector3(x, (DECK_Y + QDECK_Y) * 0.5, QZ), Vector3(0.212, QDECK_Y - DECK_Y, 0.05), Basis.IDENTITY, 1, 0.008)
	k.tint = Color(0.5, 0.4, 0.32)
	k.box(&"timber", Vector3(0, QDECK_Y - 0.035, QZ - 0.025), Vector3(5.1, 0.09, 0.12), Basis.IDENTITY, 0, 0.015)
	k.box(&"timber", Vector3(0, DECK_Y + 0.03, QZ - 0.02), Vector3(2.3, 0.07, 0.09), Basis.IDENTITY, 0, 0.012)
	k.tint = WHITE
	k.box(&"brass", Vector3(0, QDECK_Y + 0.006, QZ - 0.088), Vector3(5.1, 0.022, 0.014), Basis.IDENTITY, 0, 0.003)
	k.box(&"neon_cyan", Vector3(0, QDECK_Y - 0.095, QZ - 0.075), Vector3(2.2, 0.012, 0.012), Basis.IDENTITY, 0, 0.002)
	# Door with a carved skull over it.
	for i in 4:
		k.tint = _shade(0.7, 0.95, Color(0.50, 0.16, 0.11))
		k.box(&"timber", Vector3(-0.165 + i * 0.11, DECK_Y + 0.33, QZ - 0.012), Vector3(0.105, 0.62, 0.04), Basis.IDENTITY, 1, 0.006)
	k.tint = WHITE
	for y: float in [0.14, 0.50]:
		k.box(&"iron", Vector3(0, DECK_Y + y, QZ - 0.037), Vector3(0.44, 0.045, 0.012), Basis.IDENTITY, 0, 0.004)
	k.ring(&"brass", Vector3(0.14, DECK_Y + 0.31, QZ - 0.05), Vector3.BACK, 0.03, 0.007, 12, 5)
	k.tint = Color(0.5, 0.4, 0.32)
	for sx: float in [-1.0, 1.0]:
		k.box(&"timber", Vector3(sx * 0.26, DECK_Y + 0.34, QZ - 0.02), Vector3(0.07, 0.68, 0.085), Basis.IDENTITY, 1, 0.01)
	k.tint = WHITE
	Props.skull(k, Vector3(0, QDECK_Y - 0.165, QZ - 0.06), Basis(Vector3.UP, PI), 0.42, &"neon_magenta")
	for sx: float in [-1.0, 1.0]:
		Props.sub(k, Vector3(sx * 0.70, DECK_Y + 0.44, QZ - 0.03), Basis(Vector3.UP, PI), func() -> void: _window(k, Vector3.ZERO, 0.42, 0.36))
	# Stairs.
	var n := 7
	for sg: float in [-1.0, 1.0]:
		var sx := sg * (STAIR_X0 + STAIR_X1) * 0.5
		var w := STAIR_X1 - STAIR_X0
		for i in n:
			var f := (i + 0.5) / n
			var y := lerpf(DECK_Y, QDECK_Y, float(i + 1) / n)
			var z := lerpf(STAIR_Z, QZ, f)
			k.tint = _shade(0.75, 1.05, Color(0.78, 0.66, 0.54))
			k.box(&"timber", Vector3(sx, y - 0.018 - 0.055, z), Vector3(w - 0.03, 0.034, (QZ - STAIR_Z) / n * 1.18), Basis.IDENTITY, 0, 0.008)
			k.tint = _shade(0.5, 0.7, Color(0.6, 0.5, 0.42))
			k.box(&"timber", Vector3(sx, y - 0.11, z + 0.08), Vector3(w - 0.04, 0.10, 0.02), Basis.IDENTITY, 0, 0.004)
			k.tint = WHITE
			k.box(&"brass", Vector3(sx, y - 0.052, z - (QZ - STAIR_Z) / n * 0.58), Vector3(w - 0.06, 0.012, 0.012), Basis.IDENTITY, 0, 0.003)
		k.tint = Color(0.52, 0.42, 0.34)
		for ex: float in [STAIR_X0, STAIR_X1]:
			k.beam(&"timber", Vector3(sg * ex, DECK_Y + 0.02, STAIR_Z - 0.05), Vector3(sg * ex, QDECK_Y + 0.02, QZ - 0.02), 0.045, 0.15, 0.01)
			var lo := Vector3(sg * ex, DECK_Y, STAIR_Z - 0.04)
			var hi := Vector3(sg * ex, QDECK_Y, QZ - 0.02)
			for i in 6:
				var p := lo.lerp(hi, (i + 0.5) / 6.0)
				k.tint = _shade(0.8, 1.0, Color(0.78, 0.62, 0.48))
				_baluster(k, p + Vector3(0, 0.05, 0), RAIL_H - 0.05)
			k.tint = Color(0.60, 0.46, 0.36)
			k.beam(&"timber", lo + Vector3(0, RAIL_H + 0.03, -0.02), hi + Vector3(0, RAIL_H + 0.03, 0.02), 0.075, 0.036, 0.01)
			k.box(&"timber", lo + Vector3(0, 0.21, 0), Vector3(0.08, 0.46, 0.08), Basis.IDENTITY, 1, 0.012)
			k.tint = WHITE
			k.ball(&"brass", lo + Vector3(0, 0.47, 0), Vector3(0.045, 0.047, 0.045), 12, 7)
		# Front rail in two runs.
		_rail(k, Vector3(sg * 0.02, QDECK_Y, QZ + 0.04), Vector3(sg * (STAIR_X0 - 0.02), QDECK_Y, QZ + 0.04))
		_rail(k, Vector3(sg * (STAIR_X1 + 0.02), QDECK_Y, QZ + 0.04), Vector3(sg * 2.52, QDECK_Y, QZ + 0.04))
		# Side rail above the hull top.
		for i in 4:
			var z0 := lerpf(QZ + 0.04, Z1 - 0.08, i / 4.0)
			var z1 := lerpf(QZ + 0.04, Z1 - 0.08, (i + 1) / 4.0)
			var a := _at_y(z0, _top(_t_of(z0)), sg, -0.06)
			var b := _at_y(z1, _top(_t_of(z1)), sg, -0.06)
			_rail(k, a + Vector3(0, 0.02, 0), b + Vector3(0, 0.02, 0), 0.26)
	# Helm: carved binnacle, twin-rimmed wheel, compass glow.
	var hp := Vector3(0, QDECK_Y, 5.35)
	k.tint = Color(0.52, 0.40, 0.32)
	for sz: float in [-0.13, 0.13]:
		k.box(&"timber", hp + Vector3(0, 0.20, sz), Vector3(0.16, 0.40, 0.06), Basis.IDENTITY, 1, 0.012)
	k.box(&"timber", hp + Vector3(0, 0.02, 0), Vector3(0.36, 0.04, 0.42), Basis.IDENTITY, 2, 0.01)
	k.tint = WHITE
	k.cyl(&"brass", hp + Vector3(0, 0.36, -0.2), hp + Vector3(0, 0.36, 0.17), 0.045, 0.045, 14)
	var wc := hp + Vector3(0, 0.36, 0.19)
	k.tint = Color(0.62, 0.44, 0.32)
	k.ring(&"timber", wc, Vector3.BACK, 0.215, 0.024, 28, 8)
	k.ring(&"timber", wc, Vector3.BACK, 0.085, 0.02, 18, 8)
	for i in 8:
		var a := TAU * i / 8.0 + 0.2
		var d := Vector3(cos(a), sin(a), 0)
		k.lathe(&"timber", wc + d * 0.05, PackedVector2Array([Vector2(0.012, 0.0), Vector2(0.017, 0.06), Vector2(0.011, 0.12), Vector2(0.013, 0.19), Vector2(0.018, 0.215), Vector2(0.011, 0.235), Vector2(0.017, 0.275), Vector2(0.0, 0.30)]), 7, Kit._up_to(d))
	k.tint = WHITE
	k.ring(&"brass", wc + Vector3(0, 0, 0.024), Vector3.BACK, 0.215, 0.006, 28, 4)
	k.lathe(&"brass", hp + Vector3(0.0, 0.0, -0.46), PackedVector2Array([Vector2(0.09, 0.0), Vector2(0.07, 0.04), Vector2(0.05, 0.2), Vector2(0.09, 0.27), Vector2(0.10, 0.33), Vector2(0.08, 0.33), Vector2(0.0, 0.32)]), 14)
	k.lathe(&"neon_cyan", hp + Vector3(0, 0.322, -0.46), PackedVector2Array([Vector2(0.07, 0.0), Vector2(0.0, 0.012)]), 14)
	k.solid_box(hp + Vector3(0, 0.2, -0.1), Vector3(0.45, 0.5, 0.9))
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.45, 0.5, 0.9)
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.position = hp + Vector3(0, 0.25, -0.1)
	add_child(cs)
	k.solids.clear()

# ---------------------------------------------------------------- stern gallery

func _stern(k: Kit) -> void:
	var z := Z1 + 0.01
	# Transom planking follows the hull's last section, closed at the top by a carved taffrail.
	var rows := 26
	var yb := _keel(1.0)
	var yt := _top(1.0)
	for i in rows:
		var y0 := lerpf(yb, yt + 0.35, float(i) / rows)
		var y1 := lerpf(yb, yt + 0.35, float(i + 1) / rows)
		var ym := (y0 + y1) * 0.5
		var hw := _side_x(1.0, minf(ym, yt)) * (1.0 if ym <= yt else 1.0 - 0.35 * pow((ym - yt) / 0.35, 2.0))
		if hw < 0.1:
			continue
		k.tint = _shade(0.72, 1.0, Color(0.74, 0.62, 0.52)) if ym > 0.1 else _shade(0.7, 0.9, Color(0.34, 0.36, 0.30))
		k.box(&"timber", Vector3(0, ym, z), Vector3(hw * 2.0, (y1 - y0) * 0.965, 0.07), Basis.IDENTITY, 0, 0.008)
	k.tint = WHITE
	# Two rows of gallery windows with pilasters, over a balcony.
	for i in 5:
		_window(k, Vector3(-1.36 + i * 0.68, 2.10, z + 0.05), 0.44, 0.50)
	for i in 4:
		_window(k, Vector3(-0.99 + i * 0.66, 1.22, z + 0.05), 0.36, 0.34, false)
	for i in 6:
		k.lathe(&"gold", Vector3(-1.70 + i * 0.68, 1.76, z + 0.06), PackedVector2Array([Vector2(0.06, 0.0), Vector2(0.06, 0.05), Vector2(0.035, 0.08), Vector2(0.045, 0.35), Vector2(0.032, 0.62), Vector2(0.06, 0.66), Vector2(0.06, 0.72)]), 10)
	for y: float in [1.50, 2.56]:
		k.tint = Color(0.55, 0.14, 0.10)
		k.box(&"timber", Vector3(0, y, z + 0.06), Vector3(3.9 if y > 2.0 else 3.8, 0.10, 0.12), Basis.IDENTITY, 0, 0.02)
		k.tint = WHITE
		k.box(&"gold", Vector3(0, y + 0.06, z + 0.09), Vector3(3.9, 0.025, 0.14), Basis.IDENTITY, 0, 0.006)
		k.box(&"gold", Vector3(0, y - 0.06, z + 0.09), Vector3(3.8, 0.02, 0.12), Basis.IDENTITY, 0, 0.006)
	# Balcony.
	for i in 5:
		k.tint = _shade(0.7, 1.0)
		k.box(&"timber", Vector3(0, 1.68, z + 0.14 + i * 0.105), Vector3(3.7, 0.04, 0.10), Basis.IDENTITY, 0, 0.008)
	for i in 5:
		var x := -1.5 + i * 0.75
		k.tint = Color(0.5, 0.4, 0.33)
		k.tube(&"timber", Kit.smooth(PackedVector3Array([Vector3(x, 1.12, z + 0.04), Vector3(x, 1.32, z + 0.12), Vector3(x, 1.5, z + 0.34), Vector3(x, 1.65, z + 0.56)])), 0.05, 0.035, 7)
	_rail(k, Vector3(-1.82, 1.70, z + 0.60), Vector3(1.82, 1.70, z + 0.60), 0.30)
	_rail(k, Vector3(-1.82, 1.70, z + 0.12), Vector3(-1.82, 1.70, z + 0.60), 0.30)
	_rail(k, Vector3(1.82, 1.70, z + 0.12), Vector3(1.82, 1.70, z + 0.60), 0.30)
	# Carved crest: skull and crossed cutlasses, gold scrolls.
	Props.skull(k, Vector3(0, yt - 0.12, z + 0.10), Basis.IDENTITY, 1.5, &"neon_magenta")
	for sg: float in [-1.0, 1.0]:
		Props.sub(k, Vector3(sg * -0.42, yt - 0.28, z + 0.10), Basis(Vector3.BACK, sg * -0.95) * Basis(Vector3.UP, PI * 0.5) * Basis.from_scale(Vector3.ONE * 1.25), func() -> void: Props.cutlass(k, 0.78, &"neon_cyan"))
		var scroll := PackedVector3Array()
		for i in 26:
			var f := i / 25.0
			var a := f * TAU * 1.7
			var r := 0.30 * (1.0 - f * 0.85)
			scroll.append(Vector3(sg * (1.25 + cos(a) * r), yt - 0.05 + sin(a) * r * 0.7, z + 0.08))
		k.tube(&"gold", scroll, 0.032, 0.014, 6)
	# Rudder with pintles.
	k.tint = TAR
	k.box(&"timber", Vector3(0, -0.22, z + 0.22), Vector3(0.12, 1.75, 0.42), Basis.IDENTITY, 1, 0.02)
	k.tint = WHITE
	for y: float in [-0.8, -0.25, 0.3]:
		k.box(&"iron", Vector3(0, y, z + 0.16), Vector3(0.16, 0.07, 0.5), Basis.IDENTITY, 2, 0.008)
	# Great stern lanterns.
	for x: float in [-1.75, 0.0, 1.75]:
		var lp := Vector3(x, yt + (0.95 if x == 0.0 else 0.62), z + 0.14)
		k.tube(&"brass", Kit.smooth(PackedVector3Array([Vector3(x, yt - 0.1, z + 0.02), Vector3(x, yt + 0.12, z + 0.16), lp - Vector3(0, 0.16, 0)])), 0.025, 0.018, 7)
		Props.lantern(k, lp, 0.72)
		_light(lp, Color(1.0, 0.72, 0.36), 1.4, 8.0)
	var label := Label3D.new()
	label.text = "DREADNOUGHT"
	if ResourceLoader.exists(FONT_PATH):
		label.font = load(FONT_PATH)
	label.font_size = 96
	label.pixel_size = 0.0022
	label.modulate = Color(1.0, 0.80, 0.42)
	label.outline_size = 18
	label.outline_modulate = Color(0.10, 0.04, 0.02)
	label.position = Vector3(0, 0.84, z + 0.06)
	label.double_sided = false
	_vis.add_child(label)

# ---------------------------------------------------------------- bow and figurehead

func _bow(k: Kit) -> void:
	var tip := Vector3(0.0, 3.75, -12.4)
	var root := Vector3(0.0, 2.35, -7.0)
	k.tint = Color(0.66, 0.54, 0.44)
	k.cyl(&"timber", root, tip, 0.17, 0.07, 14)
	k.tint = WHITE
	for f: float in [0.2, 0.27, 0.5, 0.75, 0.97]:
		var p := root.lerp(tip, f)
		k.ring(&"iron" if f < 0.9 else &"brass", p, (tip - root).normalized(), lerpf(0.17, 0.07, f) + 0.004, 0.018, 14, 5)
	for q in 5:
		k.ring(&"rope", root.lerp(tip, 0.30 + q * 0.008), (tip - root).normalized(), 0.145, 0.018, 12, 4)
	# Bobstay chains, netting under the sprit.
	k.chain(root.lerp(tip, 0.72), Vector3(0, 0.55, Z0 - 0.02), 0.10, 0.045)
	k.chain(root.lerp(tip, 0.5), Vector3(0, 0.95, Z0 - 0.05), 0.06, 0.04)
	for sg: float in [-1.0, 1.0]:
		for q in 9:
			var f := 0.22 + q * 0.07
			k.rope(root.lerp(tip, f), Vector3(sg * lerpf(0.95, 0.08, q / 8.0), lerpf(2.75, 3.35, q / 8.0), lerpf(-7.4, -11.0, q / 8.0)), 0.06, 0.008, &"rope", 4, 4)
		k.rope(Vector3(sg * 0.98, 2.78, -7.3), root.lerp(tip, 0.85), 0.12, 0.016, &"rope", 8, 5)
		# Head rails sweeping down to the figurehead.
		for h: float in [0.0, 0.28]:
			var p := PackedVector3Array()
			for i in 12:
				var f := i / 11.0
				p.append(Vector3(sg * lerpf(1.05, 0.16, pow(f, 0.8)), lerpf(2.35, 1.55, f) - h - 0.28 * sin(PI * f), lerpf(-7.35, -8.95, f)))
			k.tint = Color(0.56, 0.15, 0.10) if h == 0.0 else Color(0.55, 0.45, 0.36)
			k.tube(&"timber", p, 0.05, 0.035, 7)
			k.tint = WHITE
			var g := PackedVector3Array()
			for v in p:
				g.append(v + Vector3(sg * 0.035, 0.03, 0))
			k.tube(&"gold", g, 0.012, 0.009, 5)
		# Anchor catted at the bow, chain to the hawse.
		Props.sub(k, _at_y(-6.1, 0.55, sg, 0.16), Basis(Vector3.UP, sg * 0.62) * Basis(Vector3.UP, PI * 0.5) * Basis.from_scale(Vector3.ONE * 0.52), func() -> void: Props.anchor(k, 1.0))
		k.chain(_at_y(-6.1, 1.60, sg, 0.16), _at_y(-6.9, 1.75, sg, 0.04), 0.14, 0.045)
		k.ring(&"iron", _at_y(-6.95, 1.75, sg, 0.02), _hull_normal(_t_of(-6.95), 1.2) * Vector3(sg, 1, 1), 0.10, 0.028, 14, 6)
		k.tint = Color(0.5, 0.42, 0.35)
		var rim := _at_y(-6.1, _top(_t_of(-6.1)), sg) + Vector3(0, 0.08, 0)
		k.beam(&"timber", rim + Vector3(sg * -0.30, 0.0, 0), rim + Vector3(sg * 0.42, 0.10, -0.06), 0.13, 0.13, 0.015)
		k.tint = WHITE
	# Cyber skull figurehead: weathered bone, one live magenta eye, one cyan lens, steel crown and cables.
	var sc := 3.9
	Props.sub(k, Vector3(0, 0.95, -9.0), Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -0.12), func() -> void:
		k.uv_scale = 1.0
		Props.skull(k, Vector3.ZERO, Basis.IDENTITY, sc, &"neon_magenta")
		k.ring(&"neon_cyan", Vector3(0.052, 0.155, 0.142) * sc, Vector3.BACK, 0.033 * sc, 0.004 * sc, 22, 5)
		k.ring(&"steel", Vector3(0.052, 0.155, 0.136) * sc, Vector3.BACK, 0.041 * sc, 0.007 * sc, 22, 6)
		for q in 7:
			var a := -0.9 + q * 0.3
			k.cyl(&"brass", Vector3(sin(a) * 0.135, 0.275 + 0.03 * cos(a), -0.02) * sc, Vector3(sin(a) * 0.19, 0.275 + 0.14 * cos(a * 0.6), -0.05) * sc, 0.012 * sc, 0.0015 * sc, 8)
		k.ring(&"brass", Vector3(0, 0.272, -0.03) * sc, Vector3(0, 1, 0.1), 0.142 * sc, 0.012 * sc, 26, 6)
		for sg: float in [-1.0, 1.0]:
			k.cyl(&"steel", Vector3(sg * 0.14, 0.16, -0.02) * sc, Vector3(sg * 0.165, 0.16, -0.02) * sc, 0.035 * sc, 0.03 * sc, 14)
			k.tube(&"neon_cyan" if sg > 0.0 else &"neon_magenta", Kit.smooth(PackedVector3Array([Vector3(sg * 0.16, 0.15, -0.03) * sc, Vector3(sg * 0.21, 0.06, -0.12) * sc, Vector3(sg * 0.17, -0.02, -0.22) * sc, Vector3(sg * 0.12, 0.05, -0.32) * sc])), 0.008 * sc, 0.008 * sc, 6)
			k.tube(&"iron", Kit.smooth(PackedVector3Array([Vector3(sg * 0.15, 0.19, -0.04) * sc, Vector3(sg * 0.23, 0.13, -0.14) * sc, Vector3(sg * 0.18, 0.05, -0.30) * sc])), 0.010 * sc, 0.010 * sc, 6)
		k.uv_scale = M)
	_light(Vector3(0, 1.6, -10.6), Color(1.0, 0.35, 0.95), 1.6, 7.0)

# ---------------------------------------------------------------- masts, sails, rigging

func _square_sail(mat: Material, z: float, y_top: float, w_top: float, w_bot: float, h: float, belly: float, yaw: float = 0.0) -> void:
	var mi := World.cloth(_vis, mat, 22, 18, Vector2(w_bot * M, h * M), func(u: float, v: float) -> Vector3:
		var w := lerpf(w_top, w_bot, v)
		var b := sin(PI * clampf(v * 0.94 + 0.03, 0.0, 1.0)) * (1.0 - pow(absf(u * 2.0 - 1.0), 2.2))
		var foot := 0.16 * (1.0 - pow(absf(u * 2.0 - 1.0), 2.0)) * smoothstep(0.75, 1.0, v) # roached foot
		# Soft vertical folds between the reef points.
		var fold := 0.025 * sin(u * 26.0) * (1.0 - v) * (1.0 - v)
		return Vector3((u - 0.5) * w, -v * h + foot, -b * belly - 0.10 * v + fold), func(u: float, v: float) -> float:
		return sin(PI * u) * sin(PI * clampf(v, 0.0, 1.0)))
	mi.position = Vector3(0, y_top, z)
	mi.rotation.y = yaw

func _yard(k: Kit, z: float, y: float, w: float, r: float) -> void:
	k.tint = Color(0.60, 0.50, 0.42)
	for sg: float in [-1.0, 1.0]:
		k.cyl(&"timber", Vector3(0, y, z), Vector3(sg * w * 0.5, y, z), r, r * 0.55, 10)
	k.tint = WHITE
	k.ring(&"iron", Vector3(0, y, z), Vector3.RIGHT, r * 1.05, 0.02, 12, 5)
	var n := int(w / 0.3)
	for i in n:
		var x := -w * 0.46 + w * 0.92 * i / (n - 1)
		k.ring(&"rope", Vector3(x, y, z), Vector3.RIGHT, r * lerpf(1.1, 0.75, absf(x) / (w * 0.5)), 0.009, 8, 4)
	for sg: float in [-1.0, 1.0]: # foot ropes
		k.rope(Vector3(sg * 0.1, y - 0.05, z + 0.04), Vector3(sg * w * 0.47, y, z + 0.04), 0.22, 0.009, &"rope", 8, 4)
		k.ball(&"timber", Vector3(sg * w * 0.48, y - 0.09, z), Vector3(0.035, 0.05, 0.028), 8, 6)

func _top_platform(k: Kit, z: float, y: float) -> void:
	for i in 9:
		k.tint = _shade(0.65, 1.0)
		var x := -0.64 + i * 0.16
		var half := sqrt(maxf(0.74 * 0.74 - x * x, 0.02))
		k.box(&"timber", Vector3(x, y, z), Vector3(0.152, 0.035, half * 2.0), Basis.IDENTITY, 2, 0.006)
	k.tint = Color(0.55, 0.44, 0.36)
	k.ring(&"timber", Vector3(0, y + 0.02, z), Vector3.UP, 0.74, 0.032, 24, 6)
	k.ring(&"timber", Vector3(0, y + 0.40, z), Vector3.UP, 0.80, 0.028, 24, 6)
	for i in 14:
		var a := TAU * i / 14.0
		_baluster(k, Vector3(cos(a) * 0.75, y + 0.03, z + sin(a) * 0.75), 0.36)
	for i in 4:
		var a := TAU * i / 4.0 + PI * 0.25
		k.beam(&"timber", Vector3(0, y - 0.45, z), Vector3(cos(a) * 0.64, y - 0.03, z + sin(a) * 0.64), 0.06, 0.07, 0.01)
	k.tint = WHITE

func _rig(k: Kit) -> void:
	var cloth := Color(0.90, 0.82, 0.68)
	var masts: Array = [
		{"z": -4.6, "h": 9.6, "r": 0.17, "course": [5.1, 4.6, 5.2, 3.3], "top": [8.0, 3.3, 4.4, 2.6], "nest": 5.7},
		{"z": -0.7, "h": 11.6, "r": 0.19, "course": [6.0, 5.2, 6.0, 4.0], "top": [9.6, 3.7, 5.0, 3.2], "nest": 6.7},
		{"z": 4.4, "h": 8.4, "r": 0.14, "course": [6.0, 3.3, 3.9, 2.6], "top": [], "nest": 0.0},
	]
	var tops: Array[Vector3] = []
	for mi in masts.size():
		var md: Dictionary = masts[mi]
		var z: float = md["z"]
		var h: float = md["h"]
		var r: float = md["r"]
		var base_y := QDECK_Y if z > QZ else DECK_Y
		var head := Vector3(0, DECK_Y + h, z)
		tops.append(head)
		k.tint = Color(0.72, 0.60, 0.48)
		k.cyl(&"timber", Vector3(0, base_y - 0.2, z), Vector3(0, DECK_Y + h * 0.62, z), r, r * 0.74, 16)
		k.cyl(&"timber", Vector3(0, DECK_Y + h * 0.56, z - 0.13), head, r * 0.56, r * 0.32, 12)
		k.tint = WHITE
		for i in 9:
			var f := 0.06 + i * 0.065
			k.lathe(&"iron", Vector3(0, DECK_Y + h * f, z), PackedVector2Array([Vector2(r * 0.8, -0.03), Vector2(r * lerpf(1.04, 0.82, f), -0.03), Vector2(r * lerpf(1.04, 0.82, f), 0.03), Vector2(r * 0.8, 0.03)]), 16, Basis.IDENTITY, 2.0, false)
		for i in 7:
			k.ring(&"rope", Vector3(0, base_y + 0.62 + i * 0.022, z), Vector3.UP, r * 1.05, 0.014, 14, 4)
		k.lathe(&"brass", head, PackedVector2Array([Vector2(r * 0.5, 0.0), Vector2(r * 0.55, 0.04), Vector2(0.03, 0.07), Vector2(0.07, 0.15), Vector2(0.0, 0.24)]), 12)
		# Fife rail with coiled halyards round the mast foot.
		if z < QZ:
			k.tint = Color(0.55, 0.45, 0.37)
			for sg: float in [-1.0, 1.0]:
				k.box(&"timber", Vector3(sg * 0.34, base_y + 0.15, z + 0.30), Vector3(0.07, 0.34, 0.07), Basis.IDENTITY, 1, 0.01)
			k.box(&"timber", Vector3(0, base_y + 0.30, z + 0.30), Vector3(0.86, 0.045, 0.08), Basis.IDENTITY, 0, 0.01)
			k.tint = WHITE
			for i in 5:
				for c in 3:
					k.ring(&"rope", Vector3(-0.28 + i * 0.14, base_y + 0.17 - c * 0.012, z + 0.355), Vector3.BACK, 0.05 + c * 0.006, 0.009, 10, 4, 1.5)
		var co: Array = md["course"]
		var y_c: float = DECK_Y + float(co[0])
		_yard(k, z - r - 0.05, y_c, float(co[2]) + 0.5, 0.085)
		var main := mi == 1
		var cm := World.make_sail_mat(0.95 if main else 0.0, cloth if mi != 2 else Color(0.62, 0.17, 0.12), Color(0.10, 0.06, 0.07), 0.22, 0.35, 0.62, 1.25, Vector2(0.5, 0.48))
		_square_sail(cm, z - r - 0.10, y_c - 0.06, co[1], co[2], co[3], 0.85)
		if not (md["top"] as Array).is_empty():
			var tp: Array = md["top"]
			var y_t: float = DECK_Y + float(tp[0])
			_yard(k, z - 0.22, y_t, float(tp[2]) + 0.1, 0.065)
			_square_sail(World.make_sail_mat(0.95 if mi == 0 else 0.0, cloth if mi == 0 else Color(0.62, 0.17, 0.12), Color(0.12, 0.07, 0.07) if mi == 0 else Color(0.9, 0.85, 0.7), 0.22, 0.35, 0.6, 1.3, Vector2(0.5, 0.48)), z - 0.26, y_t - 0.05, tp[1], tp[2], tp[3], 0.7)
			# Sheets and braces.
			for sg: float in [-1.0, 1.0]:
				k.rope(Vector3(sg * float(tp[2]) * 0.5, y_t - float(tp[3]), z - 0.36), Vector3(sg * float(co[2]) * 0.5, y_c, z - r - 0.05), 0.02, 0.011, &"rope", 3, 4)
				k.rope(Vector3(sg * float(tp[2]) * 0.5, y_t, z - 0.22), head - Vector3(0, 0.3, 0), 0.0, 0.010, &"rope", 2, 4)
		for sg: float in [-1.0, 1.0]:
			k.rope(Vector3(sg * (float(co[2]) + 0.4) * 0.5, y_c, z - r), Vector3(0, DECK_Y + h * 0.74, z), 0.0, 0.011, &"rope", 2, 4)
			var foot := _at_y(z + 1.6, _top(_t_of(z + 1.6)), sg, -0.05) + Vector3(0, 0.3, 0)
			k.rope(Vector3(sg * float(co[2]) * 0.5, y_c - float(co[3]), z - r - 0.2), foot, 0.10, 0.013, &"rope", 6, 4)
			k.rope(Vector3(sg * (float(co[2]) + 0.4) * 0.5, y_c, z - r), _at_y(z + 2.6, _top(_t_of(z + 2.6)), sg, -0.05) + Vector3(0, 0.3, 0), 0.14, 0.010, &"rope", 6, 4)
		if float(md["nest"]) > 0.0:
			_top_platform(k, z, DECK_Y + float(md["nest"]))
			Props.lantern(k, Vector3(0.62, DECK_Y + float(md["nest"]) + 0.58, z - 0.5), 0.5)
		# Shrouds: five lines a side with ratlines, deadeyes and chainplates.
		for sg: float in [-1.0, 1.0]:
			var hi := Vector3(sg * 0.10, DECK_Y + (float(md["nest"]) if float(md["nest"]) > 0.0 else h * 0.72) - 0.08, z)
			var feet: Array[Vector3] = []
			for i in 5:
				var fz := z - 0.15 + i * 0.36
				if z > 4.0:
					fz = z - 0.5 + i * 0.36
				var ft := _t_of(fz)
				var f := _at_y(fz, _top(ft), sg, 0.10)
				var rail_y := 0.36 if fz > -4.1 and fz < 2.7 else 0.10
				var foot := f + Vector3(0, rail_y, 0)
				feet.append(foot)
				k.rope(foot + Vector3(0, 0.26, 0), hi, 0.0, 0.017, &"rope", 2, 5)
				for y: float in [0.0, 0.22]:
					k.tint = Color(0.35, 0.28, 0.22)
					k.ball(&"timber", foot + Vector3(0, y, 0), Vector3(0.028, 0.05, 0.05), 10, 6)
				k.tint = WHITE
				for q: float in [-0.02, 0.0, 0.02]:
					k.cyl(&"rope", foot + Vector3(0, 0.03, q), foot + Vector3(0, 0.2, q), 0.006, 0.006, 4, false)
				k.beam(&"iron", foot - Vector3(0, 0.02, 0), _at_y(fz, _top(ft) - 0.42, sg, 0.03), 0.03, 0.014, 0.003)
			for i in range(1, 24):
				var f := i / 24.0
				var a := (feet[0] + Vector3(0, 0.26, 0)).lerp(hi, f)
				var b := (feet[4] + Vector3(0, 0.26, 0)).lerp(hi, f)
				if a.distance_to(b) > 0.12:
					k.rope(a, b, 0.012, 0.007, &"rope", 4, 4)
			k.tint = TAR
			k.beam(&"timber", feet[0] + Vector3(sg * -0.02, -0.02, -0.15), feet[4] + Vector3(sg * -0.02, -0.02, 0.15), 0.16, 0.05, 0.01)
			k.tint = WHITE
	# Fore-and-aft stays.
	var tip := Vector3(0.0, 3.75, -12.4)
	var root := Vector3(0.0, 2.35, -7.0)
	for s: Array in [[tops[0], tip, 0.15], [tops[0] - Vector3(0, 3.2, 0), root.lerp(tip, 0.72), 0.1], [tops[1], tops[0] - Vector3(0, 0.6, 0), 0.15], [tops[1] - Vector3(0, 3.6, 0), Vector3(0, DECK_Y + 0.8, -4.3), 0.1], [tops[2], tops[1] - Vector3(0, 3.4, 0), 0.15], [tops[2], Vector3(0.0, 3.6, 7.1), 0.1]]:
		k.rope(s[0], s[1], s[2], 0.018, &"rope", 8, 5)
	# Jibs on the fore stays.
	var jib := World.make_sail_mat(0.0, cloth, Color.BLACK, 0.2, 0.35, 0.5, 1.0, Vector2(0.5, 0.5))
	for j: Array in [[tip + Vector3(0, 0.0, 0.35), tops[0] - Vector3(0, 1.5, 0.2), Vector3(0.30, 3.55, -6.1)], [root.lerp(tip, 0.66) + Vector3(0, 0.05, 0), tops[0] - Vector3(0, 4.2, 0.2), Vector3(0.22, 3.1, -5.4)]]:
		var a: Vector3 = j[0]
		var b: Vector3 = j[1]
		var c: Vector3 = j[2]
		World.cloth(_vis, jib, 14, 16, Vector2(a.distance_to(c), a.distance_to(b)) * M, func(u: float, v: float) -> Vector3:
			var luff := b.lerp(a, v)
			var leech := b.lerp(c, v)
			var p := luff.lerp(leech, u)
			return p + Vector3(0.75 * sin(PI * u) * sin(PI * clampf(v * 0.9 + 0.05, 0, 1)), 0, 0), func(u: float, v: float) -> float: return sin(PI * u) * sin(PI * v))
	# Lantern strings and live cables slung between the masts.
	for s: Array in [[tops[0] - Vector3(0, 3.9, 0), tops[1] - Vector3(0, 4.9, 0), 0.55, &"neon_cyan"], [tops[1] - Vector3(0, 4.9, 0), tops[2] - Vector3(0, 2.0, 0), 0.6, &"neon_magenta"]]:
		var pts := Kit.sag_line(s[0], s[1], s[2], 14)
		k.tube(s[3], pts, 0.010, 0.010, 4)
		for i in range(1, 14, 2):
			k.cyl(&"iron", pts[i], pts[i] - Vector3(0, 0.05, 0), 0.016, 0.022, 6)
			k.ball(&"neon_amber", pts[i] - Vector3(0, 0.085, 0), Vector3(0.028, 0.036, 0.028), 8, 5)
	# Colours: black ensign at the stern, pennants at the mast heads.
	var black := World.make_sail_mat(1.0, Color(0.085, 0.08, 0.09), Color(0.92, 0.88, 0.76), 0.0, 1.6, 0.62, 1.6, Vector2(0.48, 0.5))
	var red := World.make_sail_mat(1.0, Color(0.42, 0.05, 0.04), Color(0.92, 0.88, 0.76), 0.0, 1.6, 0.62, 1.6, Vector2(0.48, 0.5))
	for f: Array in [[tops[1] + Vector3(0, 0.0, 0.05), 2.3, 1.35, black], [tops[0] + Vector3(0, -0.05, 0.05), 1.5, 0.9, red], [tops[2] + Vector3(0, -0.05, 0.05), 1.5, 0.9, black]]:
		var fl: float = f[1]
		var fh: float = f[2]
		var mi2 := World.cloth(_vis, f[3], 18, 10, Vector2(fl, fh) * M, func(u: float, v: float) -> Vector3:
			return Vector3(0.16 * sin(u * 7.5 + v * 1.2) * u, -v * fh * (1.0 - 0.12 * u) - 0.10 * u, -u * fl), func(u: float, _v: float) -> float: return u)
		mi2.position = f[0]
		mi2.rotation.y = 0.35

# ---------------------------------------------------------------- deck dressing

func _deck_props(k: Kit) -> void:
	# Broadside guns, run up to the bulwark.
	for sg: float in [-1.0, 1.0]:
		for gz: float in [-3.35, -0.15, 1.2]:
			var p := _at_y(gz, DECK_Y, sg, -0.46)
			_prop(k, Vector3(p.x, DECK_Y, gz), sg * PI * 0.5, func() -> void:
				Props.cannon(k, 1.25, &"neon_cyan" if sg < 0.0 else &"neon_magenta", int(gz * 10.0)))
			_prop(k, Vector3(p.x - sg * 0.02, DECK_Y, gz + 0.36), 0.2, func() -> void: Props.shot_pile(k, 2, 0.1))
	# Capstan on the fore deck.
	_prop(k, Vector3(0, DECK_Y, -6.0), 0.3, func() -> void:
		k.tint = Color(0.6, 0.48, 0.38)
		k.lathe(&"timber", Vector3.ZERO, PackedVector2Array([Vector2(0.62, 0.0), Vector2(0.62, 0.08), Vector2(0.40, 0.12), Vector2(0.34, 0.55), Vector2(0.46, 0.82), Vector2(0.50, 0.84), Vector2(0.50, 1.04), Vector2(0.42, 1.08), Vector2(0.0, 1.1)]), 16)
		k.tint = WHITE
		for y: float in [0.86, 1.02]:
			k.lathe(&"brass", Vector3(0, y, 0), PackedVector2Array([Vector2(0.48, -0.02), Vector2(0.52, -0.02), Vector2(0.52, 0.02), Vector2(0.48, 0.02)]), 18, Basis.IDENTITY, 2.0, false)
		for i in 5:
			k.ring(&"rope", Vector3(0, 0.24 + i * 0.05, 0), Vector3.UP, 0.40 - 0.008 * i, 0.028, 18, 5)
		for i in 4:
			var a := TAU * i / 4.0
			var d := Vector3(cos(a), 0, sin(a))
			k.tint = Color(0.7, 0.58, 0.46)
			k.cyl(&"timber", d * 0.3 + Vector3(0, 0.94, 0), d * 1.35 + Vector3(0, 0.94, 0), 0.05, 0.035, 8)
			k.tint = WHITE
		k.solid_cyl(Vector3.ZERO, 0.62, 1.1))
	# Lashed cargo in corners that leave the middle of the deck clear.
	for q: Array in [[-1.25, -6.15, 1.0, 1], [-1.52, -5.72, 0.9, 2], [1.32, -6.0, 1.05, 3], [-1.95, 2.75, 0.0, 0]]:
		if q[3] == 0:
			continue
		_prop(k, Vector3(q[0], DECK_Y, q[1]), q[3], func() -> void: Props.barrel(k, q[2], q[3] + 100))
	_prop(k, Vector3(1.62, DECK_Y, -5.45), 0.2, func() -> void: Props.crate(k, Vector3(1.0, 0.85, 1.0), 104))
	_prop(k, Vector3(1.60, DECK_Y + 0.86 / M, -5.45), 0.55, func() -> void: Props.crate(k, Vector3(0.7, 0.6, 0.7), 105))
	_prop(k, Vector3(0.62, DECK_Y, -4.2), 0.9, func() -> void: Props.rope_coil(k, 0.30, 4))
	_prop(k, Vector3(-0.60, DECK_Y, -0.35), 0.1, func() -> void: Props.rope_coil(k, 0.26, 4))
	_prop(k, Vector3(0.68, DECK_Y, 3.06), PI, func() -> void: Props.barrel(k, 0.95, 108))
	_prop(k, Vector3(0.96, DECK_Y, 3.10), 2.6, func() -> void: Props.barrel(k, 0.8, 109, true))
	_prop(k, Vector3(-0.72, DECK_Y, 3.0), PI - 0.1, func() -> void: Props.crate(k, Vector3(1.1, 0.8, 0.8), 110))
	# Quarterdeck: chart table, chest, lanterns on the rail.
	_prop(k, Vector3(-1.35, QDECK_Y, 5.9), PI * 0.5, func() -> void: Props.map_table(k, 9))
	_prop(k, Vector3(1.45, QDECK_Y, 6.35), -PI * 0.5 - 0.3, func() -> void: Props.chest(k, 0.95, 12))
	_prop(k, Vector3(1.7, QDECK_Y, 5.6), 0.4, func() -> void: Props.barrel(k, 0.9, 112))
	for sg: float in [-1.0, 1.0]:
		var lp := Vector3(sg * STAIR_X0, QDECK_Y + RAIL_H + 0.24, QZ + 0.04)
		_prop(k, lp, 0.0, func() -> void: Props.lantern(k, Vector3.ZERO, 1.0))
		_light(lp, Color(1.0, 0.72, 0.36), 1.1, 7.0)
	for gz: float in [GAP_Z0 - 0.02, GAP_Z1 + 0.02]:
		var p := _at_y(gz, DECK_Y, 1.0, -0.06)
		_prop(k, p + Vector3(0, 0.96, 0), 0.0, func() -> void: Props.lantern(k, Vector3.ZERO, 0.9))
	_light(_at_y(-2.0, DECK_Y, 1.0, -0.06) + Vector3(0, 1.1, 0), Color(1.0, 0.72, 0.36), 1.2, 7.0)

# ---------------------------------------------------------------- animation

func _process(delta: float) -> void:
	_time += delta
	for i in _lights.size():
		_lights[i].light_energy = float(_lights[i].get_meta("base")) * (0.88 + 0.12 * sin(_time * 7.0 + i * 2.0) * sin(_time * 3.1 + i))
