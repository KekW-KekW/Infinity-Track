extends RefCounted
## Hand-modelled pirate props for island_car_1, built from pirate_kit.gd parts. Every function appends to the kit at its current `k.xf`
## (feet at y 0) and registers simple colliders in k.solids where the prop should block the player.

const Kit := preload("res://scripts/pirate_kit.gd")
const WHITE := Color(1, 1, 1)

static func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s * 7919 + 13
	return r

## Runs `body` with the kit moved to pos / basis inside the current transform.
static func sub(k: Kit, pos: Vector3, b: Basis, body: Callable) -> void:
	var keep := k.xf
	k.xf = k.xf * Transform3D(b, pos)
	body.call()
	k.xf = keep

static func yaw(a: float) -> Basis:
	return Basis(Vector3.UP, a)

# ---------------------------------------------------------------- cargo

## Coopered barrel: individual staves with a belly, riveted hoops, recessed planked head and a bung. 0.95 m tall at s = 1.
static func barrel(k: Kit, s: float = 1.0, sd: int = 1, open: bool = false, solid: bool = true) -> void:
	var rng := _rng(sd)
	var h := 0.95 * s
	var rb := 0.28 * s
	var rm := 0.37 * s
	var staves := 14
	var base := Kit.shade(rng, 0.75, 1.1)
	for i in staves:
		var a0 := TAU * float(i) / staves
		var a1 := TAU * (float(i) + 0.94) / staves
		var lift := rng.randf_range(-0.004, 0.004) * s
		k.tint = base * rng.randf_range(0.82, 1.14)
		var pf := func(u: float, v: float) -> Vector3:
			var r := lerpf(rb, rm, sin(PI * u)) + lift
			var a := lerpf(a0, a1, v)
			return Vector3(cos(a) * r, u * h, sin(a) * r)
		k.surf(&"timber", 6, 2, pf, Vector2(h / 1.4, 0.16), Vector3(0, h * 0.5, 0))
	k.tint = WHITE
	k.lathe(&"dark", Vector3.ZERO, PackedVector2Array([Vector2(rb * 0.985, 0.02 * s), Vector2(lerpf(rb, rm, 0.71) * 0.985, h * 0.25), Vector2(rm * 0.985, h * 0.5), Vector2(lerpf(rb, rm, 0.71) * 0.985, h * 0.75), Vector2(rb * 0.985, h * 0.98)]), 28)
	for y: float in [0.045, 0.24, 0.76, 0.955]:
		var r := lerpf(rb, rm, sin(PI * y)) + 0.007 * s
		k.lathe(&"iron", Vector3(0, h * y, 0), PackedVector2Array([Vector2(r - 0.012 * s, -0.024 * s), Vector2(r, -0.024 * s), Vector2(r, 0.024 * s), Vector2(r - 0.012 * s, 0.024 * s)]), 18, Basis.IDENTITY, 2.0, false)
		k.ball(&"iron", Vector3(0, h * y, r + 0.003 * s), Vector3.ONE * 0.011 * s, 6, 4)
	if not open:
		for i in 4:
			var w := rb * 2.0 / 4.0
			var x := -rb + w * (float(i) + 0.5)
			var l := 2.0 * sqrt(maxf(rb * rb - x * x, 0.0)) * 0.95
			k.tint = base * rng.randf_range(0.8, 1.05)
			k.box(&"timber", Vector3(x, h * 0.965, 0), Vector3(w * 0.96, 0.02 * s, l), Basis.IDENTITY, 2, 0.004 * s)
	k.tint = WHITE
	k.cyl(&"timber", Vector3(0, h * 0.5, rm - 0.01 * s), Vector3(0, h * 0.5, rm + 0.025 * s), 0.028 * s, 0.024 * s, 8)
	if solid:
		k.solid_cyl(Vector3.ZERO, rm * 1.02, h)

## Nailed cargo crate with a frame, diagonal brace and corner irons.
static func crate(k: Kit, size: Vector3 = Vector3(0.9, 0.8, 0.9), sd: int = 1, solid: bool = true) -> void:
	var rng := _rng(sd)
	var base := Kit.shade(rng, 0.8, 1.15)
	var f := 0.075
	k.box(&"dark", Vector3(0, size.y * 0.5, 0), size - Vector3.ONE * 0.09)
	for face in 4:
		var b := yaw(face * PI * 0.5)
		var w := size.x if face % 2 == 0 else size.z
		var d := size.z if face % 2 == 0 else size.x
		var ph := (size.y - f * 2.0) / 5.0
		for i in 5:
			k.tint = base * rng.randf_range(0.78, 1.15)
			k.box(&"timber", b * Vector3(rng.randf_range(-0.006, 0.006), f + ph * (i + 0.5), d * 0.5 - 0.035), Vector3(w - 0.03, ph * 0.95, 0.03), b, 0, 0.006)
		k.tint = base * 0.88
		for sy: float in [f * 0.5, size.y - f * 0.5]:
			k.box(&"timber", b * Vector3(0, sy, d * 0.5 - 0.012), Vector3(w, f, 0.05), b, 0, 0.008)
		for sx: float in [-1.0, 1.0]:
			k.box(&"timber", b * Vector3(sx * (w - f) * 0.5, size.y * 0.5, d * 0.5 - 0.008), Vector3(f, size.y - f * 2.0, 0.052), b, 1, 0.008)
		var hw := w * 0.5 - f
		var hh := size.y * 0.5 - f
		var ang := atan2(hh, hw)
		k.box(&"timber", b * Vector3(0, size.y * 0.5, d * 0.5 - 0.014), Vector3(Vector2(hw, hh).length() * 1.93, f * 0.85, 0.034), b * Basis(Vector3.BACK, ang * (1.0 if face % 2 == 0 else -1.0)), 0, 0.006)
		k.tint = WHITE
		for sx: float in [-1.0, 1.0]:
			for sy: float in [0.05, size.y - 0.05]:
				k.box(&"iron", b * Vector3(sx * (w * 0.5 - 0.05), sy, d * 0.5 + 0.015), Vector3(0.11, 0.11, 0.012), b, 0, 0.004)
				k.ball(&"iron", b * Vector3(sx * (w * 0.5 - 0.05), sy, d * 0.5 + 0.023), Vector3.ONE * 0.012, 6, 4)
	for i in 5:
		k.tint = base * rng.randf_range(0.85, 1.15)
		k.box(&"timber", Vector3(0, size.y - 0.005, -size.z * 0.5 + size.z * (i + 0.5) / 5.0), Vector3(size.x, 0.03, size.z / 5.0 * 0.95), Basis.IDENTITY, 0, 0.006)
	k.tint = WHITE
	if solid:
		k.solid_box(Vector3(0, size.y * 0.5, 0), size)

## Coil of rope lying flat.
static func rope_coil(k: Kit, r: float = 0.3, turns: int = 4) -> void:
	var pts := PackedVector3Array()
	var rr := 0.028
	for i in turns * 16:
		var f := float(i) / 16.0
		var a := f * TAU
		pts.append(Vector3(cos(a) * r, rr + f * rr * 1.7, sin(a) * r))
	k.tube(&"rope", pts, rr, rr, 5)
	k.tube(&"rope", PackedVector3Array([Vector3(r, rr, 0), Vector3(r * 1.5, rr, 0.16), Vector3(r * 2.1, rr, 0.30), Vector3(r * 2.4, rr, 0.22)]), rr, rr, 5)

static func sack(k: Kit, sd: int = 1) -> void:
	var rng := _rng(sd)
	k.tint = Color(0.62, 0.50, 0.34) * rng.randf_range(0.8, 1.1)
	k.lathe(&"cloth", Vector3.ZERO, PackedVector2Array([Vector2(0.02, 0.0), Vector2(0.2, 0.0), Vector2(0.27, 0.08), Vector2(0.28, 0.24), Vector2(0.22, 0.40), Vector2(0.08, 0.49), Vector2(0.065, 0.52), Vector2(0.13, 0.60), Vector2(0.10, 0.62)]), 12, Basis(Vector3.RIGHT, rng.randf_range(-0.15, 0.15)))
	k.tint = WHITE
	k.ring(&"rope", Vector3(0, 0.50, 0), Vector3.UP, 0.075, 0.014, 10, 4)

# ---------------------------------------------------------------- light

## Caged ship's lantern. Origin = its centre; hangs from a ring 0.34 above.
static func lantern(k: Kit, pos: Vector3, s: float = 1.0) -> void:
	sub(k, pos, Basis.from_scale(Vector3.ONE * s), func() -> void:
		k.lathe(&"iron", Vector3(0, -0.22, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.12, 0.0), Vector2(0.14, 0.03), Vector2(0.12, 0.06), Vector2(0.0, 0.06)]), 10)
		k.lathe(&"neon_amber", Vector3(0, -0.15, 0), PackedVector2Array([Vector2(0.05, 0.0), Vector2(0.085, 0.06), Vector2(0.085, 0.2), Vector2(0.05, 0.27)]), 8)
		k.lathe(&"iron", Vector3(0, 0.12, 0), PackedVector2Array([Vector2(0.15, 0.0), Vector2(0.13, 0.03), Vector2(0.06, 0.10), Vector2(0.05, 0.13), Vector2(0.07, 0.14), Vector2(0.02, 0.18), Vector2(0.0, 0.18)]), 10)
		for i in 6:
			var a := TAU * i / 6.0
			var d := Vector3(cos(a), 0, sin(a))
			k.cyl(&"iron", d * 0.115 + Vector3(0, -0.17, 0), d * 0.125 + Vector3(0, 0.125, 0), 0.008, 0.008, 5, false)
		k.ring(&"iron", Vector3(0, -0.02, 0), Vector3.UP, 0.12, 0.007, 12, 4)
		k.ring(&"iron", Vector3(0, 0.33, 0), Vector3.RIGHT, 0.04, 0.008, 10, 4))

## Leaning timber post with an iron arm, a hanging lantern and a wound neon cable. Returns the lantern position in kit space.
static func lantern_post(k: Kit, h: float = 2.9, sd: int = 1) -> Vector3:
	var rng := _rng(sd)
	var top := Vector3(rng.randf_range(-0.1, 0.1), h, rng.randf_range(-0.1, 0.1))
	k.tint = Kit.shade(rng, 0.65, 0.9)
	k.cyl(&"timber", Vector3(0, -0.4, 0), top, 0.11, 0.085, 9)
	k.tint = WHITE
	k.lathe(&"iron", top - Vector3(0, 0.12, 0), PackedVector2Array([Vector2(0.1, 0.0), Vector2(0.1, 0.12), Vector2(0.0, 0.2)]), 9)
	var arm := top + Vector3(0.62, -0.1, 0)
	k.tube(&"iron", PackedVector3Array([top - Vector3(0, 0.5, 0), top + Vector3(0.25, -0.2, 0), arm]), 0.018, 0.014, 5)
	k.cyl(&"iron", top - Vector3(0, 0.1, 0), arm, 0.02, 0.016, 5)
	lantern(k, arm - Vector3(0, 0.36, 0))
	var coil := PackedVector3Array()
	for i in 34:
		var f := float(i) / 33.0
		var a := f * TAU * 4.0
		coil.append(Vector3(0, 0.1 + f * (h - 0.8), 0) + top * Vector3(1, 0, 1) * f + Vector3(cos(a), 0, sin(a)) * lerpf(0.122, 0.1, f))
	k.tube(&"neon_cyan" if sd % 2 == 0 else &"neon_magenta", coil, 0.011, 0.011, 4)
	k.solid_cyl(Vector3.ZERO, 0.14, h)
	return k.xf * (arm - Vector3(0, 0.36, 0))

# ---------------------------------------------------------------- guns

## Ship's gun on a truck carriage, muzzle toward +Z. Cast iron with brass bands and glowing plasma coils.
static func cannon(k: Kit, s: float = 1.0, coil: StringName = &"neon_cyan", sd: int = 1, solid: bool = true) -> void:
	var rng := _rng(sd)
	sub(k, Vector3.ZERO, Basis.from_scale(Vector3.ONE * s), func() -> void:
		var along := Basis(Vector3.RIGHT, PI * 0.5 - 0.06)
		var bc := Vector3(0, 0.62, -0.62)
		k.lathe(&"iron", bc, PackedVector2Array([Vector2(0.0, -0.16), Vector2(0.045, -0.15), Vector2(0.055, -0.11), Vector2(0.03, -0.07), Vector2(0.05, -0.04), Vector2(0.17, 0.0), Vector2(0.215, 0.05), Vector2(0.215, 0.11), Vector2(0.195, 0.12), Vector2(0.185, 0.52), Vector2(0.20, 0.53), Vector2(0.20, 0.59), Vector2(0.17, 0.60), Vector2(0.135, 1.42), Vector2(0.15, 1.45), Vector2(0.17, 1.55), Vector2(0.165, 1.62), Vector2(0.095, 1.62), Vector2(0.085, 1.2), Vector2(0.0, 1.2)]), 18, along)
		for y: float in [0.30, 0.95]:
			var r := 0.205 if y < 0.5 else 0.172
			k.lathe(&"brass", bc, PackedVector2Array([Vector2(0.15, y), Vector2(r, y), Vector2(r, y + 0.05), Vector2(0.15, y + 0.05)]), 18, along)
		for y: float in [0.70, 0.78, 0.86]:
			k.ring(coil, bc + along * Vector3(0, y, 0), along.y, 0.174 - (y - 0.7) * 0.045, 0.012, 16, 4)
		k.lathe(coil, bc, PackedVector2Array([Vector2(0.08, 1.30), Vector2(0.0, 1.305)]), 12, along)
		k.cyl(&"iron", Vector3(-0.31, 0.66, -0.02), Vector3(0.31, 0.66, -0.02), 0.055, 0.055, 10)
		for sx: float in [-1.0, 1.0]:
			k.tint = Kit.shade(rng, 0.7, 0.95)
			var x := sx * 0.235
			k.box(&"timber", Vector3(x, 0.40, 0.10), Vector3(0.085, 0.34, 0.52), Basis.IDENTITY, 2, 0.015)
			k.box(&"timber", Vector3(x, 0.335, -0.32), Vector3(0.085, 0.22, 0.34), Basis.IDENTITY, 2, 0.015)
			k.box(&"timber", Vector3(x, 0.275, -0.62), Vector3(0.085, 0.12, 0.28), Basis.IDENTITY, 2, 0.015)
			k.tint = WHITE
			k.box(&"iron", Vector3(x, 0.60, -0.02), Vector3(0.095, 0.03, 0.2), Basis.IDENTITY, 2, 0.006)
			for z: float in [-0.55, 0.22]:
				k.tint = Kit.shade(rng, 0.6, 0.85)
				k.cyl(&"timber", Vector3(sx * 0.29, 0.155, z), Vector3(sx * 0.38, 0.155, z), 0.15, 0.15, 14)
				k.tint = WHITE
				k.ring(&"iron", Vector3(sx * 0.335, 0.155, z), Vector3.RIGHT, 0.15, 0.014, 14, 4)
				k.cyl(&"iron", Vector3(sx * 0.27, 0.155, z), Vector3(sx * 0.41, 0.155, z), 0.035, 0.03, 8)
			k.ring(&"iron", Vector3(sx * 0.29, 0.34, -0.45), Vector3.RIGHT, 0.04, 0.009, 10, 4)
		for z: float in [-0.55, 0.22]:
			k.box(&"timber", Vector3(0, 0.155, z), Vector3(0.56, 0.1, 0.11), Basis.IDENTITY, 0, 0.012)
		k.box(&"timber", Vector3(0, 0.23, -0.2), Vector3(0.42, 0.05, 0.85), Basis.IDENTITY, 2, 0.01)
		k.box(&"timber", Vector3(0, 0.36, -0.56), Vector3(0.16, 0.16, 0.24), Basis(Vector3.RIGHT, 0.2), 2, 0.012)
		k.tube(&"rope", PackedVector3Array([Vector3(-0.29, 0.34, -0.45), Vector3(-0.25, 0.2, -0.85), Vector3(0, 0.12, -1.0), Vector3(0.25, 0.2, -0.85), Vector3(0.29, 0.34, -0.45)]), 0.02, 0.02, 5))
	if solid:
		k.solid_box(Vector3(0, 0.45, 0.05) * s, Vector3(0.78, 0.9, 1.75) * s)

## Pyramid of round shot in a brass rack.
static func shot_pile(k: Kit, n: int = 3, r: float = 0.095) -> void:
	for lv in n:
		var m := n - lv
		for i in m:
			for j in m:
				k.ball(&"iron", Vector3((i - (m - 1) * 0.5) * r * 2.02, r + lv * r * 1.45, (j - (m - 1) * 0.5) * r * 2.02), Vector3.ONE * r, 10, 6)
	var w := n * r * 2.1
	for a in 4:
		var b := yaw(a * PI * 0.5)
		k.box(&"brass", b * Vector3(0, r * 0.35, w * 0.5), Vector3(w + 0.03, r * 0.5, 0.025), b, 0, 0.005)

# ---------------------------------------------------------------- treasure

static func skull(k: Kit, pos: Vector3, b: Basis, s: float, eyes: StringName = &"dark") -> void:
	sub(k, pos, b * Basis.from_scale(Vector3.ONE * s), func() -> void:
		k.ball(&"bone", Vector3(0, 0.20, -0.04), Vector3(0.145, 0.14, 0.175), 14, 9)
		k.ball(&"bone", Vector3(0, 0.10, 0.07), Vector3(0.095, 0.085, 0.085), 12, 7)
		k.ball(&"bone", Vector3(0, 0.205, 0.105), Vector3(0.12, 0.024, 0.045), 10, 5)
		for sx: float in [-1.0, 1.0]:
			k.ball(&"dark", Vector3(sx * 0.052, 0.155, 0.118), Vector3(0.037, 0.035, 0.025), 10, 6)
			if eyes != &"dark":
				k.ball(eyes, Vector3(sx * 0.052, 0.155, 0.135), Vector3(0.017, 0.017, 0.012), 8, 5)
			k.ball(&"bone", Vector3(sx * 0.094, 0.115, 0.085), Vector3(0.024, 0.02, 0.05), 8, 5)
			k.ball(&"bone", Vector3(sx * 0.07, 0.02, 0.035), Vector3(0.018, 0.055, 0.03), 8, 5)
		k.ball(&"dark", Vector3(0, 0.105, 0.15), Vector3(0.016, 0.026, 0.012), 8, 5)
		k.ball(&"bone", Vector3(0, -0.025, 0.075), Vector3(0.078, 0.028, 0.06), 10, 5)
		for i in 6:
			var x := -0.045 + i * 0.018
			k.box(&"bone", Vector3(x, 0.038, 0.142 - absf(x) * 0.5), Vector3(0.015, 0.03, 0.014), Basis.IDENTITY, 0, 0.004)
			k.box(&"bone", Vector3(x, 0.004, 0.130 - absf(x) * 0.5), Vector3(0.014, 0.024, 0.014), Basis.IDENTITY, 0, 0.004))

static func crossbones(k: Kit, pos: Vector3, b: Basis, s: float) -> void:
	for sg: float in [-1.0, 1.0]:
		var d := b * Vector3(cos(0.6), sg * sin(0.6), 0) * 0.3 * s
		k.cyl(&"bone", pos - d, pos + d, 0.022 * s, 0.022 * s, 7)
		for e: float in [-1.0, 1.0]:
			for q: float in [-1.0, 1.0]:
				k.ball(&"bone", pos + d * e + b * Vector3(0, q * 0.022, 0) * s, Vector3.ONE * 0.034 * s, 7, 5)

## Spilled hoard: coin-covered mound with loose coins, ingots, chalices and cut gems.
static func gold_pile(k: Kit, r: float = 0.8, h: float = 0.35, sd: int = 1, coins: int = 420) -> void:
	var rng := _rng(sd)
	var hf := func(x: float, z: float) -> float:
		var d := Vector2(x, z).length() / r
		return h * pow(maxf(1.0 - d * d, 0.0), 1.3) * (1.0 + 0.18 * sin(x * 9.0 + sd) * cos(z * 8.0))
	var pf := func(u: float, v: float) -> Vector3:
		var a := u * TAU
		return Vector3(cos(a) * v * r, hf.call(cos(a) * v * r, sin(a) * v * r) - 0.015, sin(a) * v * r)
	k.tint = Color(0.55, 0.38, 0.2)
	k.surf(&"gold", 20, 6, pf, Vector2(4, 2))
	for i in coins:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * r * 1.12
		var p := Vector3(cos(a) * d, 0, sin(a) * d)
		p.y = float(hf.call(p.x, p.z)) + 0.004
		var tilt := Basis(Vector3(rng.randf_range(-1, 1), 0.01, rng.randf_range(-1, 1)).normalized(), rng.randf_range(0.0, 0.75))
		k.tint = WHITE * rng.randf_range(0.75, 1.1)
		k.lathe(&"gold", p, PackedVector2Array([Vector2(0.044, 0.0), Vector2(0.046, 0.010), Vector2(0.0, 0.0105)]), 9, tilt)
	k.tint = WHITE
	for i in 3:
		var a := rng.randf() * TAU
		var p := Vector3(cos(a), 0, sin(a)) * r * rng.randf_range(0.2, 0.7)
		p.y = hf.call(p.x, p.z)
		k.lathe(&"gold", p, PackedVector2Array([Vector2(0.05, 0.0), Vector2(0.015, 0.02), Vector2(0.013, 0.08), Vector2(0.05, 0.11), Vector2(0.062, 0.18), Vector2(0.055, 0.18), Vector2(0.04, 0.115), Vector2(0.0, 0.1)]), 12, Basis(Vector3(cos(a), 0, 1).normalized(), rng.randf_range(0.2, 1.3)))
		k.box(&"gold", Vector3(-p.z, float(hf.call(-p.z, p.x)) + 0.02, p.x), Vector3(0.17, 0.045, 0.075), yaw(a) * Basis(Vector3.RIGHT, 0.2), 0, 0.014)
	var cuts := [Color(0.9, 0.04, 0.10), Color(0.03, 0.65, 0.25), Color(0.08, 0.25, 0.95), Color(0.6, 0.1, 0.85), Color(0.5, 0.95, 1.0)]
	for i in 12:
		var a := rng.randf() * TAU
		var p := Vector3(cos(a), 0, sin(a)) * r * rng.randf_range(0.1, 0.95)
		p.y = float(hf.call(p.x, p.z)) + 0.02
		k.tint = cuts[i % 5]
		k.lathe(&"gem", p, PackedVector2Array([Vector2(0.0, -0.03), Vector2(0.032, 0.0), Vector2(0.02, 0.014), Vector2(0.0, 0.014)]), 6, Basis(Vector3(1, 0, 0.4).normalized(), rng.randf_range(-0.6, 0.6)))
	k.tint = WHITE

## Iron-bound treasure chest, lid open, front toward +Z, heaped with gold.
static func chest(k: Kit, s: float = 1.0, sd: int = 1) -> void:
	sub(k, Vector3.ZERO, Basis.from_scale(Vector3.ONE * s), func() -> void:
		var rng := _rng(sd)
		var w := 1.0
		var d := 0.62
		var h := 0.46
		for i in 4:
			var y := h * (i + 0.5) / 4.0
			for sg: float in [-1.0, 1.0]:
				k.tint = Kit.shade(rng, 0.65, 0.95)
				k.box(&"timber", Vector3(0, y, sg * (d * 0.5 - 0.02)), Vector3(w, h / 4.0 * 0.97, 0.04), Basis.IDENTITY, 0, 0.006)
				k.box(&"timber", Vector3(sg * (w * 0.5 - 0.02), y, 0), Vector3(0.04, h / 4.0 * 0.97, d - 0.06), Basis.IDENTITY, 2, 0.006)
		k.box(&"timber", Vector3(0, 0.02, 0), Vector3(w - 0.04, 0.04, d - 0.04))
		k.tint = WHITE
		for x: float in [-0.46, -0.17, 0.17, 0.46]:
			for sg: float in [-1.0, 1.0]:
				k.box(&"brass", Vector3(x, h * 0.5, sg * d * 0.5), Vector3(0.06, h + 0.02, 0.014), Basis.IDENTITY, 1, 0.004)
				for y: float in [0.06, 0.23, 0.40]:
					k.ball(&"brass", Vector3(x, y, sg * (d * 0.5 + 0.009)), Vector3.ONE * 0.012, 6, 4)
		# Barrel-vault lid, hinged at the back.
		sub(k, Vector3(0, h, -d * 0.5), Basis(Vector3.RIGHT, -1.75), func() -> void:
			for i in 7:
				var a := PI * (i + 0.5) / 7.0
				var p := Vector3(0, sin(a) * 0.24, d * 0.5 - cos(a) * d * 0.5)
				k.tint = Kit.shade(rng, 0.65, 0.95)
				k.box(&"timber", p, Vector3(w, 0.035, 0.145), Basis(Vector3.RIGHT, -atan2(0.24 * cos(a), d * 0.5 * sin(a))), 0, 0.006)
			k.tint = WHITE
			for x: float in [-0.46, -0.17, 0.17, 0.46]:
				var pts := PackedVector3Array()
				for i in 9:
					var a := PI * i / 8.0
					pts.append(Vector3(x, sin(a) * 0.262, d * 0.5 - cos(a) * (d * 0.5 + 0.02)))
				k.tube(&"brass", pts, 0.02, 0.02, 4))
		skull(k, Vector3(0, h * 0.42, d * 0.5 + 0.01), Basis.IDENTITY, 0.42, &"neon_magenta")
		sub(k, Vector3(0, h - 0.1, 0), Basis.from_scale(Vector3(1.0, 1.0, 0.62)), func() -> void: gold_pile(k, 0.44, 0.24, sd, 170)))
	k.solid_box(Vector3(0, 0.3, 0) * s, Vector3(1.02, 0.62, 0.66) * s)

static func bottle(k: Kit, pos: Vector3, b: Basis = Basis.IDENTITY, sd: int = 0) -> void:
	k.tint = [WHITE, Color(2.6, 1.0, 0.45), Color(0.6, 1.4, 2.2)][sd % 3]
	k.lathe(&"glass", pos, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.045, 0.0), Vector2(0.05, 0.02), Vector2(0.05, 0.15), Vector2(0.02, 0.2), Vector2(0.016, 0.28), Vector2(0.021, 0.285), Vector2(0.021, 0.3), Vector2(0.0, 0.3)]), 10, b)
	k.tint = WHITE

static func mug(k: Kit, pos: Vector3) -> void:
	k.lathe(&"timber", pos, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.05, 0.0), Vector2(0.044, 0.12), Vector2(0.036, 0.12), Vector2(0.036, 0.09), Vector2(0.0, 0.09)]), 10)
	k.ring(&"iron", pos + Vector3(0, 0.03, 0), Vector3.UP, 0.049, 0.005, 10, 4)
	k.ring(&"iron", pos + Vector3(0.06, 0.06, 0), Vector3.BACK, 0.03, 0.007, 8, 4)

# ---------------------------------------------------------------- camp

## Ridge tent in patched sailcloth, open toward +Z, with poles, guy lines, pegs and a bedroll.
static func tent(k: Kit, sd: int = 1) -> void:
	var l := 3.2
	var w := 1.45
	var h := 2.0
	var cloth: Color = [WHITE, Color(0.86, 0.62, 0.50), Color(0.66, 0.78, 0.80)][sd % 3]
	for sg: float in [-1.0, 1.0]:
		var pf := func(u: float, v: float) -> Vector3:
			var y := lerpf(h - 0.10 * sin(PI * u), 0.04, v)
			var x := sg * (w * v - 0.16 * sin(PI * v) + 0.05 * sin(u * 9.0 + sd) * v)
			return Vector3(x, y, (u - 0.5) * l)
		k.tint = cloth
		k.surf(&"canvas", 12, 8, pf, Vector2(l / 3.0, 0.8), Vector3(0, -2, 0))
		# Back wall and a rolled door flap.
		var bf := func(u: float, v: float) -> Vector3:
			return Vector3(sg * u * w * v * 0.96, lerpf(h - 0.06, 0.03, v), -l * 0.5 + 0.05 + 0.06 * sin(v * 5.0))
		k.surf(&"canvas", 4, 8, bf, Vector2(0.45, 0.7), Vector3(0, 1, 5))
		k.tube(&"canvas", PackedVector3Array([Vector3(sg * 0.05, h - 0.1, l * 0.5), Vector3(sg * w * 0.42, h * 0.52, l * 0.5 + 0.05), Vector3(sg * w * 0.92, 0.1, l * 0.5)]), 0.07, 0.1, 7)
		k.tint = WHITE
		for z: float in [-0.5, 0.0, 0.5]:
			var a := Vector3(sg * w * 0.62, h * 0.30, z * l)
			var b := Vector3(sg * (w + 0.75), 0.02, z * l * 1.15)
			k.rope(a, b, 0.03, 0.010, &"rope", 3, 4)
			k.cyl(&"timber", b + Vector3(sg * 0.05, 0.14, 0), b + Vector3(-sg * 0.05, -0.12, 0), 0.022, 0.012, 6)
	for z: float in [-0.5, 0.5]:
		for sg: float in [-1.0, 1.0]:
			k.cyl(&"timber", Vector3(sg * 0.72, 0, z * l * 1.02), Vector3(-sg * 0.10, h + 0.28, z * l * 1.02), 0.045, 0.035, 7)
		k.ring(&"rope", Vector3(0, h + 0.06, z * l * 1.02), Vector3.BACK, 0.07, 0.016, 10, 4)
	k.cyl(&"timber", Vector3(0, h, -l * 0.56), Vector3(0, h, l * 0.56), 0.035, 0.035, 7)
	k.tint = Color(0.42, 0.20, 0.16)
	k.box(&"cloth", Vector3(-0.35, 0.06, -0.2), Vector3(0.72, 0.1, 1.9), Basis.IDENTITY, 2, 0.04)
	k.tint = Color(0.75, 0.68, 0.54)
	k.ball(&"cloth", Vector3(-0.35, 0.16, -0.98), Vector3(0.28, 0.09, 0.16), 10, 6)
	k.tint = WHITE
	lantern(k, Vector3(0, h - 0.5, 0.3), 0.8)
	for sg: float in [-1.0, 1.0]:
		k.solid_box(Vector3(sg * w * 0.72, 0.5, 0), Vector3(0.5, 1.0, l))
	k.solid_box(Vector3(0, 0.9, -l * 0.5), Vector3(w * 1.6, 1.8, 0.25))
	sub(k, Vector3(0.55, 0, -0.7), yaw(0.4), func() -> void: crate(k, Vector3(0.5, 0.42, 0.5), sd + 5, false))

## Stone-ringed fire pit: charred logs, embers, tripod and cauldron. The car adds the flame particles.
static func fire_pit(k: Kit, sd: int = 1, pot: bool = true) -> void:
	var rng := _rng(sd)
	for i in 11:
		var a := TAU * i / 11.0
		k.tint = Kit.shade(rng, 0.6, 1.0)
		k.ball(&"rock", Vector3(cos(a), 0, sin(a)) * 0.62 + Vector3(0, 0.06, 0), Vector3(rng.randf_range(0.13, 0.19), rng.randf_range(0.10, 0.16), rng.randf_range(0.12, 0.17)), 7, 5, yaw(rng.randf() * 3.0))
	k.tint = WHITE
	k.lathe(&"dark", Vector3.ZERO, PackedVector2Array([Vector2(0.6, 0.01), Vector2(0.3, 0.06), Vector2(0.0, 0.08)]), 12)
	for i in 6:
		var a := TAU * i / 6.0 + 0.2
		k.tint = Color(0.18, 0.15, 0.13)
		k.cyl(&"timber", Vector3(cos(a), 0, sin(a)) * 0.48 + Vector3(0, 0.07, 0), Vector3(cos(a + 2.6), 0, sin(a + 2.6)) * 0.06 + Vector3(0, 0.42, 0), 0.06, 0.04, 7)
	k.tint = WHITE
	for i in 16:
		var a := rng.randf() * TAU
		k.ball(&"neon_red" if i % 2 == 0 else &"neon_amber", Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.02, 0.34) + Vector3(0, 0.08, 0), Vector3(0.045, 0.02, 0.04), 6, 4)
	if pot:
		var apex := Vector3(0, 1.75, 0)
		for i in 3:
			var a := TAU * i / 3.0 + 0.5
			k.cyl(&"timber", Vector3(cos(a), 0, sin(a)) * 0.95, apex + Vector3(cos(a), 0, sin(a)) * -0.09 + Vector3(0, 0.15, 0), 0.035, 0.026, 6)
		k.ring(&"rope", apex, Vector3.UP, 0.055, 0.02, 10, 4)
		k.chain(apex, Vector3(0, 1.02, 0), 0.0, 0.035)
		k.lathe(&"iron", Vector3(0, 0.62, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.14, 0.01), Vector2(0.24, 0.10), Vector2(0.26, 0.22), Vector2(0.21, 0.32), Vector2(0.24, 0.35), Vector2(0.21, 0.35), Vector2(0.18, 0.31), Vector2(0.0, 0.29)]), 14)
		k.ring(&"iron", Vector3(0, 0.96, 0), Vector3.BACK, 0.2, 0.012, 14, 4)
	k.solid_cyl(Vector3.ZERO, 0.72, 0.6)

static func log_seat(k: Kit, l: float = 1.7, sd: int = 1) -> void:
	var rng := _rng(sd)
	k.tint = Kit.shade(rng, 0.7, 1.0)
	k.cyl(&"bark", Vector3(-l * 0.5, 0.2, 0), Vector3(l * 0.5, 0.2, 0), 0.22, 0.2, 10)
	for sg: float in [-1.0, 1.0]:
		k.cyl(&"timber", Vector3(sg * l * 0.5, 0.2, 0), Vector3(sg * (l * 0.5 + 0.012), 0.2, 0), 0.19, 0.18, 10)
	k.tint = WHITE
	k.solid_box(Vector3(0, 0.2, 0), Vector3(l, 0.4, 0.4))

## Captain's table: chart, dagger, candle, bottles, mugs.
static func map_table(k: Kit, sd: int = 1) -> void:
	var rng := _rng(sd)
	for i in 5:
		k.tint = Kit.shade(rng, 0.7, 1.05)
		k.box(&"timber", Vector3(0, 0.8, -0.4 + i * 0.2), Vector3(1.9, 0.05, 0.194), Basis.IDENTITY, 0, 0.008)
	for x: float in [-0.75, 0.75]:
		for sg: float in [-1.0, 1.0]:
			k.beam(&"timber", Vector3(x, 0, sg * 0.4), Vector3(x, 0.78, -sg * 0.26), 0.08, 0.06)
		k.beam(&"timber", Vector3(x, 0.72, -0.42), Vector3(x, 0.72, 0.42), 0.07, 0.07)
	k.beam(&"timber", Vector3(-0.75, 0.39, 0), Vector3(0.75, 0.39, 0), 0.07, 0.05)
	k.tint = Color(0.72, 0.58, 0.34)
	k.surf(&"cloth", 10, 2, func(u: float, v: float) -> Vector3:
		return Vector3((u - 0.5) * 0.95, 0.832 + 0.05 * pow(absf(u - 0.5) * 2.0, 6.0), (v - 0.5) * 0.62), Vector2(0.5, 0.4))
	k.tint = Color(0.30, 0.09, 0.05)
	for i in 9:
		k.box(&"cloth", Vector3(-0.32 + i * 0.075, 0.838, 0.12 * sin(i * 0.9)), Vector3(0.04, 0.003, 0.012), yaw(-0.6 * cos(i * 0.9)), 0, 0.001)
	for sg: float in [-1.0, 1.0]:
		k.box(&"cloth", Vector3(0.36, 0.839, 0.06), Vector3(0.11, 0.003, 0.018), yaw(sg * PI * 0.25), 0, 0.001)
	k.tint = WHITE
	k.cyl(&"steel", Vector3(0.2, 0.83, -0.16), Vector3(0.22, 1.02, -0.2), 0.004, 0.014, 4)
	k.cyl(&"leather", Vector3(0.22, 1.02, -0.2), Vector3(0.232, 1.12, -0.22), 0.014, 0.014, 6)
	k.ball(&"brass", Vector3(0.234, 1.13, -0.222), Vector3.ONE * 0.018, 6, 4)
	bottle(k, Vector3(-0.7, 0.825, -0.22), Basis.IDENTITY, 1)
	bottle(k, Vector3(-0.62, 0.87, 0.25), Basis(Vector3.BACK, PI * 0.5), 0)
	mug(k, Vector3(0.72, 0.825, 0.2))
	mug(k, Vector3(-0.45, 0.825, -0.3))
	k.lathe(&"bone", Vector3(0.6, 0.825, -0.28), PackedVector2Array([Vector2(0.05, 0.0), Vector2(0.025, 0.02), Vector2(0.022, 0.11), Vector2(0.0, 0.11)]), 8)
	k.ball(&"neon_amber", Vector3(0.6, 0.96, -0.28), Vector3(0.01, 0.028, 0.01), 6, 5)
	k.solid_box(Vector3(0, 0.45, 0), Vector3(1.9, 0.9, 1.0))

# ---------------------------------------------------------------- shore

## Clinker-built rowing boat, bow toward +Z, with ribs, thwarts and oars. Pose it with k.xf.
static func rowboat(k: Kit, sd: int = 1, oars: bool = true) -> void:
	var rng := _rng(sd)
	var l := 3.9
	var bw := func(t: float) -> float: # half beam, stern 0 .. bow 1
		return 0.72 * pow(clampf(1.0 - pow(maxf(t - 0.35, 0.0) / 0.65, 2.2), 0.0, 1.0), 0.75) * lerpf(0.72, 1.0, smoothstep(0.0, 0.35, t))
	var sheer := func(t: float) -> float: return 0.62 + 0.28 * pow(absf(t - 0.42) * 1.6, 2.2)
	var hull := func(t: float, a: float, inset: float) -> Vector3: # a 0 keel .. 1 gunwale
		var b := maxf(float(bw.call(t)) - inset, 0.0)
		var keel := 0.10 + 0.22 * pow(maxf(t - 0.6, 0.0) / 0.4, 2.0) + inset
		return Vector3(b * pow(sin(a * PI * 0.5), 0.72), lerpf(keel, sheer.call(t), 1.0 - cos(a * PI * 0.5)), (t - 0.5) * l)
	var strakes := 6
	var paint: Color = [Color(0.62, 0.24, 0.17), Color(0.28, 0.50, 0.55), Color(0.80, 0.72, 0.52)][sd % 3]
	for sg: float in [-1.0, 1.0]:
		for i in strakes:
			k.tint = (paint if i >= strakes - 2 else Color(0.95, 0.9, 0.85)) * rng.randf_range(0.85, 1.1)
			var a0 := float(i) / strakes
			var a1 := float(i + 1.08) / strakes
			var pf := func(u: float, v: float) -> Vector3:
				var p: Vector3 = hull.call(u, minf(lerpf(a0, a1, v), 1.0), 0.0)
				return Vector3(sg * (p.x + 0.018 * (1.0 - v)), p.y, p.z)
			k.surf(&"timber", 16, 2, pf, Vector2(l / 1.4, 0.16), Vector3(0, 1.0, 0))
		k.tint = Color(0.72, 0.66, 0.6)
		k.surf(&"timber", 16, 5, func(u: float, v: float) -> Vector3:
			var p: Vector3 = hull.call(u, v, 0.035)
			return Vector3(sg * p.x, p.y, p.z), Vector2(l / 1.4, 0.7), Vector3(0, -9, 0))
		var rim := PackedVector3Array()
		for i in 17:
			var p: Vector3 = hull.call(i / 16.0, 1.0, 0.0)
			rim.append(Vector3(sg * p.x, p.y + 0.01, p.z))
		k.tint = Color(0.6, 0.5, 0.42)
		k.tube(&"timber", rim, 0.035, 0.035, 6)
		for i in 7:
			var rib := PackedVector3Array()
			for j in 7:
				var p: Vector3 = hull.call(0.08 + i * 0.125, j / 6.0, 0.05)
				rib.append(Vector3(sg * p.x, p.y, p.z))
			k.tube(&"timber", rib, 0.022, 0.018, 4)
	k.tint = Color(0.8, 0.7, 0.6)
	for t: float in [0.22, 0.48, 0.72]:
		k.box(&"timber", Vector3(0, 0.43, (t - 0.5) * l), Vector3(float(bw.call(t)) * 1.8, 0.04, 0.24), Basis.IDENTITY, 0, 0.01)
	k.box(&"timber", Vector3(0, 0.40, -l * 0.5), Vector3(float(bw.call(0.0)) * 1.75, 0.55, 0.06), Basis.IDENTITY, 0, 0.01)
	k.beam(&"timber", Vector3(0, 0.07, -l * 0.5), Vector3(0, 0.12, l * 0.36), 0.07, 0.1)
	k.tube(&"timber", PackedVector3Array([Vector3(0, 0.10, l * 0.3), Vector3(0, 0.28, l * 0.44), Vector3(0, 0.65, l * 0.5), Vector3(0, 1.02, l * 0.515)]), 0.05, 0.04, 6)
	if oars:
		for sg: float in [-1.0, 1.0]:
			var a := Vector3(sg * 0.22, 0.48, -1.3)
			var b := Vector3(sg * 0.34, 0.52, 1.15)
			k.cyl(&"timber", a, b, 0.022, 0.024, 7)
			k.box(&"timber", b + Vector3(0, 0.0, 0.26), Vector3(0.15, 0.022, 0.55), Basis.IDENTITY, 2, 0.008)
	k.tint = WHITE
	sub(k, Vector3(0.1, 0.16, 0.9), Basis.IDENTITY, func() -> void: rope_coil(k, 0.17, 3))
	k.solid_box(Vector3(0, 0.4, 0), Vector3(1.35, 0.8, 3.6))

static func anchor(k: Kit, s: float = 1.0) -> void:
	sub(k, Vector3.ZERO, Basis.from_scale(Vector3.ONE * s), func() -> void:
		k.cyl(&"iron", Vector3(0, 0, 0), Vector3(0, 1.9, 0), 0.075, 0.055, 8)
		k.ring(&"iron", Vector3(0, 2.02, 0), Vector3.BACK, 0.13, 0.028, 14, 6)
		k.cyl(&"timber", Vector3(-0.62, 1.68, 0), Vector3(0.62, 1.68, 0), 0.06, 0.06, 8)
		for sg: float in [-1.0, 1.0]:
			var arm := PackedVector3Array()
			for i in 8:
				var a := i / 7.0 * 1.25
				arm.append(Vector3(sg * sin(a) * 0.8, 0.8 - cos(a) * 0.8, 0))
			k.tube(&"iron", arm, 0.08, 0.05, 7)
			k.lathe(&"iron", arm[7], PackedVector2Array([Vector2(0.15, -0.14), Vector2(0.11, 0.05), Vector2(0.0, 0.26)]), 4, Basis(Vector3.BACK, -sg * 0.35)))

static func lobster_pot(k: Kit, sd: int = 1) -> void:
	var rng := _rng(sd)
	k.tint = Kit.shade(rng, 0.8, 1.1)
	for i in 5:
		var pts := PackedVector3Array()
		for j in 9:
			var a := PI * j / 8.0
			pts.append(Vector3(-0.4 + i * 0.2, sin(a) * 0.4, cos(a) * 0.28))
		k.tube(&"timber", pts, 0.015, 0.015, 4)
	for j in 9:
		var a := PI * j / 8.0
		k.beam(&"timber", Vector3(-0.42, sin(a) * 0.41, cos(a) * 0.29), Vector3(0.42, sin(a) * 0.41, cos(a) * 0.29), 0.03, 0.012, 0.003)
	k.tint = WHITE
	for i in 8:
		k.rope(Vector3(-0.4 + i * 0.1, 0.02, 0.28), Vector3(-0.35 + i * 0.1, 0.02, -0.28), -0.42, 0.005, &"rope", 8, 3)

## Plank jetty on piles from the shore (z 0) out along +Z, with bollards and rope. Deck top at y = h.
static func jetty(k: Kit, l: float, w: float, h: float, sd: int = 1, pile_depth: float = 2.6) -> void:
	var rng := _rng(sd)
	for i in int(l / 0.26):
		k.tint = Kit.shade(rng, 0.62, 1.05)
		k.box(&"timber", Vector3(rng.randf_range(-0.05, 0.05), h - 0.035 + rng.randf_range(-0.006, 0.006), (i + 0.5) * 0.26), Vector3(w + rng.randf_range(-0.06, 0.12), 0.065, 0.235), yaw(rng.randf_range(-0.02, 0.02)), 0, 0.012)
	k.tint = Color(0.6, 0.56, 0.52)
	for sg: float in [-1.0, 1.0]:
		k.beam(&"timber", Vector3(sg * w * 0.38, h - 0.16, 0), Vector3(sg * w * 0.38, h - 0.16, l), 0.14, 0.18)
	var spans := int(l / 2.4)
	for i in spans + 1:
		var z := l * float(i) / spans
		for sg: float in [-1.0, 1.0]:
			var px := sg * (w * 0.5 + 0.1)
			k.tint = Color(0.55, 0.5, 0.46)
			k.cyl(&"timber", Vector3(px, h - pile_depth, z), Vector3(px, h + (0.75 if i % 2 == 0 else 0.18), z), 0.13, 0.115, 9)
			k.tint = Color(0.35, 0.42, 0.30) # weed line
			k.cyl(&"timber", Vector3(px, h - pile_depth, z), Vector3(px, h - 0.42, z), 0.137, 0.133, 9, false)
			k.tint = WHITE
			if i % 2 == 0:
				k.ring(&"rope", Vector3(px, h + 0.5, z), Vector3.UP, 0.125, 0.022, 10, 4)
				if i + 2 <= spans:
					k.rope(Vector3(px, h + 0.5, z), Vector3(px, h + 0.5, l * float(i + 2) / spans), 0.18, 0.022)
				k.solid_cyl(Vector3(px, h - 0.1, z), 0.14, 0.85)
	k.tint = WHITE
	k.solid_box(Vector3(0, h - 0.15, l * 0.5), Vector3(l, 0.3, w), yaw(PI * 0.5))

## Driftwood totem with a carved tiki face and glowing eyes, facing +Z.
static func tiki(k: Kit, h: float = 2.6, sd: int = 1, glow: StringName = &"neon_cyan") -> void:
	var rng := _rng(sd)
	k.tint = Kit.shade(rng, 0.7, 0.95)
	k.lathe(&"timber", Vector3(0, -0.3, 0), PackedVector2Array([Vector2(0.30, 0.0), Vector2(0.28, 0.5), Vector2(0.33, 0.62), Vector2(0.35, h * 0.55), Vector2(0.31, h * 0.75), Vector2(0.36, h * 0.8), Vector2(0.34, h + 0.2), Vector2(0.20, h + 0.3), Vector2(0.0, h + 0.3)]), 12)
	var fy := h * 0.55
	for sg: float in [-1.0, 1.0]:
		k.ball(&"timber", Vector3(sg * 0.13, fy + 0.18, 0.28), Vector3(0.13, 0.15, 0.10), 10, 6)
		k.ball(&"dark", Vector3(sg * 0.13, fy + 0.18, 0.355), Vector3(0.085, 0.10, 0.04), 10, 6)
		k.ball(glow, Vector3(sg * 0.13, fy + 0.18, 0.385), Vector3(0.042, 0.055, 0.02), 8, 5)
		k.beam(&"timber", Vector3(sg * 0.02, fy + 0.30, 0.34), Vector3(sg * 0.30, fy + 0.42, 0.24), 0.10, 0.08)
		k.ball(&"timber", Vector3(sg * 0.36, fy + 0.05, 0.05), Vector3(0.08, 0.2, 0.13), 8, 6)
		k.ring(&"brass", Vector3(sg * 0.40, fy - 0.19, 0.06), Vector3.RIGHT, 0.07, 0.012, 12, 4)
	k.ball(&"timber", Vector3(0, fy + 0.02, 0.36), Vector3(0.085, 0.16, 0.10), 8, 6)
	k.box(&"dark", Vector3(0, fy - 0.27, 0.30), Vector3(0.40, 0.17, 0.12), Basis.IDENTITY, 0, 0.04)
	for i in 7:
		k.box(&"bone", Vector3(-0.165 + i * 0.055, fy - 0.225 - (0.075 if i % 2 == 1 else 0.0), 0.365), Vector3(0.045, 0.075, 0.03), Basis.IDENTITY, 1, 0.008)
	var plume := [Color(0.60, 0.07, 0.04), Color(0.03, 0.30, 0.26), Color(0.70, 0.38, 0.05)]
	for i in 9:
		var a := -PI * 0.15 + PI * 1.3 * i / 8.0
		var d := Vector3(cos(a) * 0.5, 1.0, sin(a) * -0.2).normalized()
		k.tint = plume[i % 3]
		k.ball(&"cloth", Vector3(cos(a) * 0.26, h - 0.02, -0.06) + d * 0.3, Vector3(0.05, 0.34, 0.02), 6, 6, Basis(Quaternion(Vector3.UP, d)))
	k.tint = WHITE
	k.solid_cyl(Vector3.ZERO, 0.4, h)

static func ladder(k: Kit, a: Vector3, b: Vector3, w: float = 0.5) -> void:
	var d := (b - a).normalized()
	var side := d.cross(Vector3.UP).normalized()
	if side.length() < 0.5:
		side = Vector3.RIGHT
	for sg: float in [-1.0, 1.0]:
		k.beam(&"timber", a + side * sg * w * 0.5, b + side * sg * w * 0.5, 0.06, 0.07)
	var n := int(a.distance_to(b) / 0.32)
	for i in n:
		var p := a.lerp(b, (i + 0.6) / n)
		k.cyl(&"timber", p - side * w * 0.56, p + side * w * 0.56, 0.024, 0.024, 6)

## Four-legged lookout with braces, railed platform, palm-thatch roof, ladder, spyglass and a neon beacon.
static func lookout(k: Kit, h: float = 5.6, sd: int = 1) -> void:
	var rng := _rng(sd)
	var c: Array[Vector3] = [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]
	for i in 4:
		k.tint = Kit.shade(rng, 0.7, 0.95)
		var d := c[i]
		var e := c[(i + 1) % 4]
		k.cyl(&"timber", d * 1.55 - Vector3(0, 0.8, 0), d * 1.12 + Vector3(0, h + 2.3, 0), 0.14, 0.10, 9)
		for lv in 2:
			var y0 := 0.4 + lv * h * 0.46
			var y1 := y0 + h * 0.42
			var r0 := lerpf(1.55, 1.12, y0 / (h + 2.3))
			var r1 := lerpf(1.55, 1.12, y1 / (h + 2.3))
			k.beam(&"timber", d * r0 + Vector3(0, y0, 0), e * r1 + Vector3(0, y1, 0), 0.09, 0.07)
			k.beam(&"timber", e * r0 + Vector3(0, y0, 0), d * r1 + Vector3(0, y1, 0), 0.09, 0.07)
			k.beam(&"timber", d * r1 * 1.04 + Vector3(0, y1, 0), e * r1 * 1.04 + Vector3(0, y1, 0), 0.11, 0.1)
			k.ring(&"rope", d * r1 + Vector3(0, y1, 0), Vector3.UP, 0.14, 0.024, 10, 4)
		for y: float in [0.5, 0.95]:
			if i != 2:
				k.beam(&"timber", d * 1.22 + Vector3(0, h + y, 0), e * 1.22 + Vector3(0, h + y, 0), 0.07, 0.06)
	for i in 10:
		k.tint = Kit.shade(rng, 0.65, 1.05)
		k.box(&"timber", Vector3(0, h, -1.33 + i * 0.296), Vector3(3.0, 0.07, 0.275), Basis.IDENTITY, 0, 0.012)
	# Thatch: overlapping rows of bundles on a pyramid.
	var top := Vector3(0, h + 3.5, 0)
	for lv in 5:
		for i in 26:
			var a := TAU * (i + (lv % 2) * 0.5) / 26.0
			var dir := Vector3(cos(a), 0, sin(a))
			var r := lerpf(0.35, 1.75, lv / 5.0)
			k.tint = Color(0.50, 0.36, 0.16) * rng.randf_range(0.65, 1.15)
			var p0 := top + dir * r * 0.55 - Vector3(0, r * 0.62, 0)
			var p1 := top + dir * (r + 0.55) - Vector3(0, (r + 0.5) * 0.8 + rng.randf_range(0.0, 0.12), 0)
			k.beam(&"cloth", p0, p1, 0.30, 0.025, 0.008)
	k.tint = WHITE
	ladder(k, Vector3(0.1, 0, 2.35), Vector3(0.1, h + 0.5, 1.28), 0.55)
	k.cyl(&"brass", Vector3(-0.2, h + 1.15, -1.0), Vector3(-0.35, h + 1.3, -1.75), 0.05, 0.075, 10)
	k.cyl(&"iron", top, top + Vector3(0, 1.3, 0), 0.035, 0.02, 6)
	for y: float in [0.35, 0.6, 0.85]:
		k.ring(&"neon_magenta", top + Vector3(0, y, 0), Vector3.UP, 0.22 - y * 0.12, 0.016, 14, 4)
	k.ball(&"neon_cyan", top + Vector3(0, 1.36, 0), Vector3.ONE * 0.07, 10, 6)
	lantern(k, Vector3(0.9, h + 1.9, 0.9), 1.1)
	for i in 4:
		k.solid_cyl(c[i] * 1.5, 0.2, h)

## Skeleton of a wrecked brig half sunk in the sand: keel, curved ribs, torn planking, broken mast with a rag of sail.
static func wreck(k: Kit, sd: int = 1) -> void:
	var rng := _rng(sd)
	var l := 15.0
	var dark := Color(0.62, 0.58, 0.54)
	k.tint = dark
	k.beam(&"timber", Vector3(0, -0.1, -l * 0.5), Vector3(0, 0.1, l * 0.45), 0.42, 0.5, 0.05)
	k.tube(&"timber", PackedVector3Array([Vector3(0, 0.0, l * 0.43), Vector3(0, 0.7, l * 0.50), Vector3(0, 2.1, l * 0.55), Vector3(0, 3.6, l * 0.57)]), 0.24, 0.16, 7)
	var rib_pt := func(z: float, a: float, sg: float) -> Vector3:
		var t := z / l + 0.5
		var b := 2.9 * pow(clampf(sin(PI * clampf(t * 0.82 + 0.16, 0.0, 1.0)), 0.0, 1.0), 0.7)
		return Vector3(sg * b * pow(sin(a * PI * 0.5), 0.7), 3.5 * (1.0 - cos(a * PI * 0.5)) + 0.1, z)
	for i in 14:
		var z := -l * 0.46 + i * l * 0.9 / 13.0
		for sg: float in [-1.0, 1.0]:
			var cut := rng.randf_range(0.55, 1.0) if rng.randf() < 0.75 else rng.randf_range(0.25, 0.5)
			var pts := PackedVector3Array()
			for j in 9:
				pts.append(rib_pt.call(z, cut * j / 8.0, sg))
			k.tint = dark * rng.randf_range(0.8, 1.15)
			k.tube(&"timber", pts, 0.16, 0.09, 6)
			if i % 3 == 0 and cut > 0.5:
				k.solid_box(rib_pt.call(z, 0.45, sg), Vector3(0.5, 1.6, 0.5))
	for sg: float in [-1.0, 1.0]:
		for row in 8:
			var a := 0.12 + row * 0.095
			var z := -l * 0.46
			while z < l * 0.40:
				var seg := rng.randf_range(1.6, 4.2)
				if rng.randf() < (0.72 if sg < 0.0 else 0.42) - row * 0.045:
					var pa: Vector3 = rib_pt.call(z, a, sg)
					var pb: Vector3 = rib_pt.call(minf(z + seg, l * 0.42), a, sg)
					k.tint = dark * rng.randf_range(0.75, 1.2)
					var out := Vector3(sg * 0.14, 0, 0)
					k.beam(&"timber", pa + out, pb + out, 0.36, 0.05, 0.012, sg * (0.35 + a * 1.0))
				z += seg
	k.tint = dark
	var mast_top := Vector3(4.6, 3.3, -2.8)
	k.cyl(&"timber", Vector3(0.1, 0.2, -0.5), mast_top, 0.24, 0.15, 10)
	for q in 5:
		var a := TAU * q / 5.0
		k.cyl(&"timber", mast_top - Vector3(0.1, 0.06, -0.05), mast_top + Vector3(0.45 + 0.12 * cos(a * 2.0), 0.25 + 0.1 * cos(a), 0.12 * sin(a) - 0.2), 0.05, 0.004, 5)
	k.cyl(&"timber", Vector3(3.0, 2.3, -4.2), Vector3(3.9, 2.7, 0.4), 0.09, 0.07, 8)
	k.tint = Color(0.85, 0.82, 0.76)
	k.surf(&"canvas", 12, 8, func(u: float, v: float) -> Vector3:
		var top := Vector3(3.05, 2.3, -4.0).lerp(Vector3(3.85, 2.66, 0.2), u)
		var drop := 2.1 * (0.72 + 0.28 * sin(u * 11.0 + 1.0)) # ragged hem
		return top + Vector3(0.16 * sin(v * 4.0 + u * 5.0), -v * drop, 0.1 * sin(v * 7.0)), Vector2(1.5, 0.8), Vector3(0, 2, -2))
	k.tint = WHITE
	k.rope(mast_top, Vector3(0, 3.5, l * 0.56), 0.9, 0.03)
	k.rope(mast_top, Vector3(5.6, 0.02, 1.5), 0.2, 0.03)
	k.solid_box(Vector3(0, 0.1, 0), Vector3(0.7, 0.7, l * 0.92))

# ---------------------------------------------------------------- arms and hats

## Cutlass (grip at the origin, blade up +Y, edge toward +Z) with a hot energy edge.
static func cutlass(k: Kit, l: float = 0.78, edge: StringName = &"neon_cyan", width: float = 0.052) -> void:
	var cv := func(t: float) -> Vector3: return Vector3(0, 0.10 + t * l, -0.16 * l * t * t)
	var n := 8
	for i in n:
		var t0 := float(i) / n
		var t1 := float(i + 1) / n
		var p0: Vector3 = cv.call(t0)
		var p1: Vector3 = cv.call(t1)
		var w0 := width * (1.0 + 0.25 * sin(t0 * 3.0)) * (1.0 - pow(t0, 7.0))
		var w1 := width * (1.0 + 0.25 * sin(t1 * 3.0)) * (1.0 - pow(t1, 7.0))
		for sg: float in [-1.0, 1.0]:
			k.quad(&"steel", p0 + Vector3(sg * 0.006, 0, -w0 * 0.5), p1 + Vector3(sg * 0.006, 0, -w1 * 0.5), p1 + Vector3(0, 0, w1 * 0.5), p0 + Vector3(0, 0, w0 * 0.5), Vector3(sg, 0, 0.25).normalized(), Vector3.UP)
		k.quad(&"steel", p0 + Vector3(-0.006, 0, -w0 * 0.5), p0 + Vector3(0.006, 0, -w0 * 0.5), p1 + Vector3(0.006, 0, -w1 * 0.5), p1 + Vector3(-0.006, 0, -w1 * 0.5), Vector3.FORWARD, Vector3.UP)
		k.cyl(edge, p0 + Vector3(0, 0, w0 * 0.5), p1 + Vector3(0, 0, w1 * 0.5), width * 0.12, width * 0.12, 5, false)
	k.lathe(&"leather", Vector3(0, -0.07, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.016, 0.0), Vector2(0.02, 0.08), Vector2(0.016, 0.15)]), 8)
	for i in 5:
		k.ring(&"brass", Vector3(0, -0.05 + i * 0.028, 0), Vector3.UP, 0.0195, 0.003, 8, 4)
	k.ball(&"brass", Vector3(0, -0.085, 0), Vector3(0.026, 0.022, 0.026), 8, 6)
	k.lathe(&"brass", Vector3(0, 0.08, 0.012), PackedVector2Array([Vector2(0.0, 0.014), Vector2(0.05, 0.004), Vector2(0.066, -0.012), Vector2(0.058, -0.012), Vector2(0.0, 0.004)]), 14)
	k.tube(&"brass", PackedVector3Array([Vector3(0, 0.07, 0.07), Vector3(0, 0.02, 0.092), Vector3(0, -0.05, 0.07), Vector3(0, -0.085, 0.01)]), 0.007, 0.007, 5)

## Boarding axe (grip at the origin, head up +Y, edge toward +Z).
static func axe(k: Kit, l: float = 0.85, edge: StringName = &"neon_magenta") -> void:
	k.lathe(&"timber", Vector3(0, -0.22, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.024, 0.0), Vector2(0.018, 0.1), Vector2(0.02, l), Vector2(0.0, l)]), 8)
	var y := l - 0.32
	for sg: float in [-1.0, 1.0]:
		k.quad(&"steel", Vector3(sg * 0.024, y - 0.05, -0.02), Vector3(sg * 0.024, y + 0.05, -0.02), Vector3(0.0, y + 0.13, 0.2), Vector3(0.0, y - 0.15, 0.2), Vector3(sg, 0, 0.12).normalized(), Vector3.BACK)
	k.quad(&"steel", Vector3(-0.024, y + 0.05, -0.02), Vector3(0.024, y + 0.05, -0.02), Vector3(0, y + 0.13, 0.2), Vector3(0, y + 0.13, 0.2), Vector3(0, 1, -0.4).normalized(), Vector3.BACK)
	k.quad(&"steel", Vector3(-0.024, y - 0.05, -0.02), Vector3(0.024, y - 0.05, -0.02), Vector3(0, y - 0.15, 0.2), Vector3(0, y - 0.15, 0.2), Vector3(0, -1, -0.4).normalized(), Vector3.BACK)
	k.box(&"iron", Vector3(0, y, 0), Vector3(0.056, 0.11, 0.06), Basis.IDENTITY, 1, 0.008)
	k.cyl(&"iron", Vector3(0, y, -0.02), Vector3(0, y, -0.16), 0.022, 0.003, 6)
	k.tube(edge, PackedVector3Array([Vector3(0, y - 0.15, 0.2), Vector3(0, y - 0.05, 0.222), Vector3(0, y + 0.05, 0.22), Vector3(0, y + 0.13, 0.2)]), 0.006, 0.006, 5)
	for i in 4:
		k.ring(&"leather", Vector3(0, -0.12 + i * 0.03, 0), Vector3.UP, 0.021, 0.006, 8, 4)

## Plasma flintlock (grip at the origin, barrel toward +Z). Muzzle at z 0.36, y 0.07.
static func pistol(k: Kit, glow: StringName = &"neon_cyan") -> void:
	k.tube(&"timber", PackedVector3Array([Vector3(0, -0.09, -0.06), Vector3(0, -0.02, -0.02), Vector3(0, 0.04, 0.04), Vector3(0, 0.05, 0.2)]), 0.024, 0.016, 8)
	k.ball(&"brass", Vector3(0, -0.10, -0.065), Vector3(0.03, 0.022, 0.03), 8, 6)
	k.lathe(&"steel", Vector3(0, 0.07, -0.01), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.021, 0.0), Vector2(0.016, 0.28), Vector2(0.023, 0.35), Vector2(0.025, 0.37), Vector2(0.014, 0.37), Vector2(0.012, 0.3), Vector2(0.0, 0.3)]), 10, Basis(Vector3.RIGHT, PI * 0.5))
	for z: float in [0.06, 0.10, 0.14]:
		k.ring(glow, Vector3(0, 0.07, z), Vector3.BACK, 0.0215, 0.004, 10, 4)
	k.tube(&"brass", PackedVector3Array([Vector3(0, 0.02, 0.04), Vector3(0, -0.035, 0.055), Vector3(0, -0.03, 0.09), Vector3(0, 0.03, 0.10)]), 0.004, 0.004, 4)
	k.tube(&"steel", PackedVector3Array([Vector3(0.02, 0.07, 0.0), Vector3(0.022, 0.115, -0.02), Vector3(0.022, 0.12, 0.015)]), 0.008, 0.006, 5)

## Tricorn hat, brim resting at y 0, front point toward +Z.
static func tricorn(k: Kit, r: float = 0.13, cloth: Color = Color(0.10, 0.075, 0.07), trim: StringName = &"gold") -> void:
	k.tint = cloth
	k.lathe(&"cloth", Vector3.ZERO, PackedVector2Array([Vector2(r, 0.0), Vector2(r * 1.02, r * 0.35), Vector2(r * 0.9, r * 0.78), Vector2(r * 0.5, r * 0.98), Vector2(0.0, r * 1.0)]), 18)
	var rim := func(a: float) -> Vector3: # three folded-up sides, three points
		var fold := 0.5 + 0.5 * cos(a * 3.0) # 1 at the points
		var rr := r * lerpf(1.22, 2.15, pow(fold, 1.4))
		return Vector3(sin(a) * rr, r * lerpf(0.98, 0.22, pow(fold, 0.8)), cos(a) * rr)
	k.surf(&"cloth", 48, 4, func(u: float, v: float) -> Vector3:
		var a := u * TAU
		var inn := Vector3(sin(a) * r * 0.98, 0.0, cos(a) * r * 0.98)
		var mid := Vector3(sin(a), 0, cos(a)) * r * 1.5 - Vector3(0, r * 0.05, 0)
		var o: Vector3 = rim.call(a)
		return inn.lerp(mid, v).lerp(mid.lerp(o, v), v), Vector2(3, 0.4))
	var pts := PackedVector3Array()
	for i in 48:
		pts.append(rim.call(TAU * i / 48.0))
	k.tint = WHITE
	k.tube(trim, pts, r * 0.045, r * 0.045, 5, true)
