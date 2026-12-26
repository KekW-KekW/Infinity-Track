extends RefCounted
## Furnishings of the Ritual Car's chamber (ritual_chamber_builder.gd calls build()): the sealed entry door, hooded
## statues holding bowls of fire, banners, wheel chandeliers, braziers, the ring of rune stones, the four pylons round the
## sacrificial platform, the lectern where the sacrificial cleaver waits, candles, censers, gibbet cages and old bones.
## Everything is modelled with the shared geometry kit; `b` is the chamber builder (its kit, rng, lights and colliders).

const Kit := preload("res://scripts/pirate_kit.gd")

var b: RefCounted
var k: Kit
var rng: RandomNumberGenerator
var _flame_budget: int = 110

func build(builder: RefCounted) -> void:
	b = builder
	k = b.k
	rng = b.rng
	_entry_door()
	_statues()
	_banners()
	_chandeliers()
	_braziers()
	_stones()
	_pylons()
	_lectern()
	_hanging()
	_bones_about()
	k.at(Vector3.ZERO)

# ---------------------------------------------------------------- helpers

func _w(local: Vector3) -> Vector3:
	return k.xf * local

## Tapered block standing on `base` (kit-local): flat faces, so it shades like cut stone.
func frustum(m: StringName, base: Vector3, half_bottom: Vector2, half_top: Vector2, height: float, lean: Vector3 = Vector3.ZERO, col: Color = Color(1, 1, 1)) -> void:
	var keep := k.tint
	k.tint = col
	var top := base + Vector3(0, height, 0) + lean
	var bot: Array[Vector3] = [base + Vector3(-half_bottom.x, 0, -half_bottom.y), base + Vector3(half_bottom.x, 0, -half_bottom.y), base + Vector3(half_bottom.x, 0, half_bottom.y), base + Vector3(-half_bottom.x, 0, half_bottom.y)]
	var tp: Array[Vector3] = [top + Vector3(-half_top.x, 0, -half_top.y), top + Vector3(half_top.x, 0, -half_top.y), top + Vector3(half_top.x, 0, half_top.y), top + Vector3(-half_top.x, 0, half_top.y)]
	for i in 4:
		var j := (i + 1) % 4
		var n := (bot[j] - bot[i]).cross(tp[i] - bot[i]).normalized()
		if n.dot((bot[i] + bot[j]) * 0.5 - base) < 0.0:
			n = -n
		k.quad(m, bot[i], bot[j], tp[j], tp[i], n, Vector3.UP)
	k.quad(m, tp[0], tp[1], tp[2], tp[3], Vector3.UP, Vector3.RIGHT)
	k.tint = keep

## Flat-capped prism from an outline in the XY plane between z0 and z1 (the cleaver's blade).
static func prism(kit: Kit, m: StringName, outline: PackedVector2Array, z0: float, z1: float) -> void:
	var mid := Vector2.ZERO
	for p in outline:
		mid += p
	mid /= float(outline.size())
	for i in outline.size():
		var a := outline[i]
		var c := outline[(i + 1) % outline.size()]
		for z: float in [z0, z1]:
			var n := Vector3(0, 0, -1.0 if z == z0 else 1.0)
			kit.quad(m, Vector3(mid.x, mid.y, z), Vector3(a.x, a.y, z), Vector3(c.x, c.y, z), Vector3(c.x, c.y, z), n, Vector3.UP)
		var edge := Vector3(c.x - a.x, c.y - a.y, 0.0)
		var en := Vector3(edge.y, -edge.x, 0.0).normalized()
		if en.dot(Vector3(a.x - mid.x, a.y - mid.y, 0.0)) < 0.0:
			en = -en
		kit.quad(m, Vector3(a.x, a.y, z0), Vector3(c.x, c.y, z0), Vector3(c.x, c.y, z1), Vector3(a.x, a.y, z1), en, edge.normalized())

func _flame_at(local: Vector3, h: float, crimson: float, energy: float = 1.0) -> void:
	if _flame_budget <= 0:
		return
	_flame_budget -= 1
	b.flame(_w(local), h, crimson, energy)

## One candle standing on `p` (kit-local): wax, a melted foot, runs down the side, a wick and (lit) a flame.
func candle(p: Vector3, h: float, r: float, red: bool, lit: bool = true) -> void:
	var keep := k.tint
	k.tint = Color(0.5, 0.03, 0.04) if red else Color(0.86, 0.78, 0.62)
	k.cyl(&"rit_wax", p, p + Vector3(0, h, 0), r, r * 0.92, 8)
	k.ball(&"rit_wax", p + Vector3(0, 0.008, 0), Vector3(r * 1.9, 0.014, r * 1.9), 8, 4)
	for i in 3:
		var a := rng.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a)) * r
		var top := h * rng.randf_range(0.45, 0.95)
		k.cyl(&"rit_wax", p + d + Vector3(0, top - h * rng.randf_range(0.25, 0.5), 0), p + d + Vector3(0, top, 0), r * 0.26, r * 0.2, 5)
	k.tint = Color(1, 1, 1)
	k.cyl(&"rit_soot", p + Vector3(0, h, 0), p + Vector3(0, h + 0.02, 0), 0.004, 0.003, 4, false)
	k.tint = keep
	if lit:
		_flame_at(p + Vector3(0, h + 0.012, 0), rng.randf_range(0.12, 0.17), 0.12, 0.9)

func candles(center: Vector3, count: int, radius: float, with_light: bool = true) -> void:
	for i in count:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * radius
		candle(center + Vector3(cos(a) * d, 0, sin(a) * d), rng.randf_range(0.12, 0.5), rng.randf_range(0.03, 0.055), rng.randf() < 0.65, rng.randf() < 0.85)
	if with_light:
		b.light(_w(center + Vector3(0, 0.55, 0)), Color(1.0, 0.55, 0.25), 0.9, 4.5)

func skull(p: Vector3, bas: Basis, s: float = 1.0) -> void:
	var keep_xf := k.xf
	var keep := k.tint
	k.xf = k.xf * Transform3D(bas.scaled(Vector3.ONE * s), p)
	var v := rng.randf_range(0.72, 1.0)
	k.tint = Color(v, v * 0.96, v * 0.88)
	k.ball(&"rit_bone", Vector3(0, 0.1, -0.01), Vector3(0.1, 0.095, 0.12), 12, 7)
	k.ball(&"rit_bone", Vector3(0, 0.05, 0.075), Vector3(0.075, 0.06, 0.06), 10, 6)
	k.ball(&"rit_bone", Vector3(0, 0.015, 0.06), Vector3(0.06, 0.026, 0.055), 8, 5)
	k.box(&"rit_bone", Vector3(0, 0.03, 0.118), Vector3(0.075, 0.02, 0.012), Basis.IDENTITY, 0, 0.004)
	k.tint = Color(1, 1, 1)
	for sx: float in [-1.0, 1.0]:
		k.ball(&"rit_soot", Vector3(sx * 0.04, 0.085, 0.108), Vector3(0.03, 0.032, 0.02), 8, 5)
	k.ball(&"rit_soot", Vector3(0, 0.05, 0.13), Vector3(0.013, 0.02, 0.012), 6, 4)
	k.xf = keep_xf
	k.tint = keep

func bone(p: Vector3, bas: Basis, length: float) -> void:
	var keep := k.tint
	var v := rng.randf_range(0.7, 0.98)
	k.tint = Color(v, v * 0.95, v * 0.86)
	var a := p - bas.x * length * 0.5
	var c := p + bas.x * length * 0.5
	k.cyl(&"rit_bone", a, c, 0.016, 0.014, 6, false)
	for e: Vector3 in [a, c]:
		for sg: float in [-1.0, 1.0]:
			k.ball(&"rit_bone", e + bas.z * 0.014 * sg, Vector3(0.022, 0.022, 0.022), 6, 4)
	k.tint = keep

## A heap of old bones and skulls on the floor round `center` (kit-local).
func bone_pile(center: Vector3, radius: float, skulls: int, bones: int) -> void:
	for i in bones:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * radius
		bone(center + Vector3(cos(a) * d, 0.02 + rng.randf() * 0.1 * (1.0 - d / radius), sin(a) * d), Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.25, 0.25))), rng.randf_range(0.26, 0.5))
	for i in skulls:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * radius * 0.8
		skull(center + Vector3(cos(a) * d, rng.randf() * 0.14 * (1.0 - d / radius), sin(a) * d), Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.3), rng.randf() * TAU, rng.randf_range(-0.5, 0.5))), rng.randf_range(0.95, 1.25))

## Iron bowl on `p` (kit-local): coals, a flame and its light.
func fire_bowl(p: Vector3, r: float, flame_h: float, crimson: float, energy: float, range_m: float, shadow: bool = false) -> void:
	k.lathe(&"rit_iron", p, PackedVector2Array([Vector2(r * 0.22, 0.0), Vector2(r * 0.55, r * 0.08), Vector2(r * 0.92, r * 0.36), Vector2(r, r * 0.66), Vector2(r * 1.04, r * 0.7),
		Vector2(r * 0.94, r * 0.7), Vector2(r * 0.84, r * 0.42), Vector2(0.0, r * 0.3)]), 14)
	k.ball(&"rit_ember", p + Vector3(0, r * 0.5, 0), Vector3(r * 0.8, r * 0.12, r * 0.8), 10, 4)
	for i in 6:
		var a := rng.randf() * TAU
		var d := rng.randf() * r * 0.6
		k.tint = Color(0.05, 0.03, 0.03) if rng.randf() < 0.5 else Color(1, 1, 1)
		k.ball(&"rit_ember" if k.tint.r > 0.5 else &"rit_soot", p + Vector3(cos(a) * d, r * 0.56, sin(a) * d), Vector3(1, 0.8, 1) * r * rng.randf_range(0.1, 0.18), 6, 4)
	k.tint = Color(1, 1, 1)
	_flame_budget += 1
	_flame_at(p + Vector3(0, r * 0.5, 0), flame_h, crimson, 1.15)
	if r >= 0.5: # a big bowl burns with more than one tongue
		for i in 2:
			var a := rng.randf() * TAU
			b.flame(_w(p + Vector3(cos(a) * r * 0.42, r * 0.5, sin(a) * r * 0.42)), flame_h * rng.randf_range(0.55, 0.78), crimson, 1.0)
	if energy > 0.0:
		b.light(_w(p + Vector3(0, r + flame_h * 0.4, 0)), Color(1.0, 0.5, 0.22).lerp(Color(1.0, 0.17, 0.09), crimson), energy, range_m, shadow)

# ---------------------------------------------------------------- entry

## The door Space Nomad came in by, sealed behind: iron leaves under a pointed arch, a skull keystone, candles on the steps.
func _entry_door() -> void:
	k.at(Vector3(0, 0, b.Z_S))
	var hw := 1.9
	var h := 5.2
	# reveal and leaves
	for sx: float in [-1.0, 1.0]:
		k.tint = Color(0.75, 0.75, 0.75)
		k.quad(&"rit_stone", Vector3(sx * hw, 0, 0), Vector3(sx * hw, h, 0), Vector3(sx * hw, h, 0.55), Vector3(sx * hw, 0, 0.55), Vector3(-sx, 0, 0), Vector3.UP)
		k.tint = Color(0.5, 0.46, 0.46)
		k.box(&"rit_iron", Vector3(sx * hw * 0.5, h * 0.5, 0.5), Vector3(hw - 0.03, h, 0.14), Basis.IDENTITY, 1, 0.02)
		k.tint = Color(1, 1, 1)
		for y: float in [0.5, 1.9, 3.3, 4.7]:
			k.box(&"rit_brass", Vector3(sx * hw * 0.5, y, 0.42), Vector3(hw - 0.1, 0.16, 0.03), Basis.IDENTITY, 0, 0.012)
			for i in 5:
				k.ball(&"rit_iron", Vector3(sx * (0.25 + 0.36 * float(i)), y, 0.4), Vector3(0.035, 0.035, 0.03), 6, 4)
		k.ring(&"rit_iron", Vector3(sx * 0.32, 2.5, 0.36), Vector3(0, 0, 1), 0.16, 0.025, 14, 5)
		# jamb shafts
		k.lathe(&"rit_rib", Vector3(sx * (hw + 0.32), 0, -0.22), PackedVector2Array([Vector2(0.3, 0.0), Vector2(0.3, 0.3), Vector2(0.2, 0.42), Vector2(0.17, 0.5), Vector2(0.17, h - 0.5), Vector2(0.21, h - 0.42),
			Vector2(0.19, h - 0.34), Vector2(0.32, h - 0.05), Vector2(0.32, h + 0.08)]), 10)
	k.quad(&"rit_stone", Vector3(-hw, h, 0), Vector3(hw, h, 0), Vector3(hw, h, 0.55), Vector3(-hw, h, 0.55), Vector3.DOWN, Vector3.RIGHT)
	# pointed arch over the lintel with a great skull for a keystone
	var arch: PackedVector3Array = b.pointed(Vector3(-hw - 0.32, h + 0.08, -0.2), Vector3(hw + 0.32, h + 0.08, -0.2), 2.9, 9)
	k.tube(&"rit_rib", arch, 0.2, 0.2, 8)
	var inner: PackedVector3Array = b.pointed(Vector3(-hw + 0.25, h + 0.08, -0.08), Vector3(hw - 0.25, h + 0.08, -0.08), 2.3, 9)
	k.tube(&"rit_rib", inner, 0.09, 0.09, 6)
	k.box(&"rit_rib", Vector3(0, h + 0.08, -0.1), Vector3(hw * 2.0 + 1.1, 0.26, 0.4), Basis.IDENTITY, 0, 0.05)
	skull(Vector3(0, h + 0.5, -0.32), Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, 0.25), 5.2)
	k.tint = Color(1, 1, 1)
	# two braziers and a drift of candles
	for sx: float in [-1.0, 1.0]:
		_brazier(Vector3(sx * 4.3, 0, -1.3), 1.5, 0.55, 2.2, 0.15)
		candles(Vector3(sx * 2.75, 0, -0.75), 5, 0.42)
	k.at(Vector3.ZERO)

# ---------------------------------------------------------------- statues

func _statues() -> void:
	for s: float in [-1.0, 1.0]:
		for z: float in [13.5, 6.5, -0.5]:
			_statue(Vector3(s * 8.55, 0, z), -s * PI * 0.5)
	k.at(Vector3.ZERO)

func _robe_r(y: float) -> float:
	var prof: Array = [[0.0, 0.56], [0.12, 0.55], [0.7, 0.46], [1.35, 0.38], [1.65, 0.4], [1.9, 0.47], [2.02, 0.44]]
	for i in prof.size() - 1:
		if y <= float(prof[i + 1][0]):
			return lerpf(float(prof[i][1]), float(prof[i + 1][1]), inverse_lerp(float(prof[i][0]), float(prof[i + 1][0]), y))
	return 0.44

## A hooded figure on a plinth, head bowed over a bowl of fire held out in both hands.
func _statue(pos: Vector3, yaw: float) -> void:
	k.at(pos, yaw)
	var base := 0.9
	k.tint = b.tint(0.7, 0.9)
	k.box(&"rit_stone", Vector3(0, 0.25, 0), Vector3(1.4, 0.5, 1.4), Basis.IDENTITY, 0, 0.05)
	k.box(&"rit_rib", Vector3(0, 0.55, 0), Vector3(1.22, 0.12, 1.22), Basis.IDENTITY, 0, 0.04)
	k.box(&"rit_stone", Vector3(0, 0.75, 0), Vector3(1.1, 0.3, 1.1), Basis.IDENTITY, 0, 0.04)
	var dk := Color(0.8, 0.76, 0.78)
	k.tint = dk
	k.lathe(&"rit_rock", Vector3(0, base, 0), PackedVector2Array([Vector2(0.56, 0.0), Vector2(0.55, 0.12), Vector2(0.46, 0.7), Vector2(0.38, 1.35), Vector2(0.4, 1.65), Vector2(0.47, 1.9),
		Vector2(0.44, 2.02), Vector2(0.26, 2.12), Vector2(0.14, 2.16), Vector2(0.0, 2.17)]), 16)
	# drapery: ridges running down the robe
	for i in 11:
		var a := TAU * (float(i) + 0.3 * sin(float(i) * 2.1)) / 11.0
		var d := Vector3(cos(a), 0, sin(a))
		var pts := PackedVector3Array()
		for j in 6:
			var y := lerpf(0.03, 1.72, float(j) / 5.0)
			pts.append(Vector3(0, base + y, 0) + d * (_robe_r(y) - 0.012) + Vector3(-d.z, 0, d.x) * 0.03 * sin(y * 3.0 + float(i)))
		k.tube(&"rit_rock", pts, 0.05, 0.028, 5)
	k.ball(&"rit_rock", Vector3(0, base + 1.98, 0), Vector3(0.5, 0.2, 0.34), 12, 6)
	# hood, bowed
	var tilt := Basis(Vector3.RIGHT, 0.42)
	k.ball(&"rit_rock", Vector3(0, base + 2.36, 0.08), Vector3(0.3, 0.34, 0.34), 14, 8, tilt)
	k.ball(&"rit_rock", Vector3(0, base + 2.5, -0.2), Vector3(0.2, 0.2, 0.26), 10, 6, tilt)
	k.ring(&"rit_rock", Vector3(0, base + 2.27, 0.3), tilt * Vector3(0, -0.25, 1.0), 0.23, 0.055, 14, 6, 1.12)
	k.tint = Color(1, 1, 1)
	k.ball(&"rit_soot", Vector3(0, base + 2.27, 0.27), Vector3(0.2, 0.24, 0.1), 10, 6, tilt)
	for sx: float in [-1.0, 1.0]: # two coals deep in the hood
		k.ball(&"rit_glow", Vector3(sx * 0.07, base + 2.27, 0.33), Vector3(0.02, 0.014, 0.012), 6, 4)
	# sleeves and hands held out under the bowl
	k.tint = dk
	for sx: float in [-1.0, 1.0]:
		k.tube(&"rit_rock", Kit.smooth(PackedVector3Array([Vector3(sx * 0.42, base + 1.9, 0.0), Vector3(sx * 0.46, base + 1.5, 0.3), Vector3(sx * 0.24, base + 1.32, 0.62)]), 4), 0.17, 0.15, 8)
		k.ball(&"rit_rock", Vector3(sx * 0.2, base + 1.28, 0.7), Vector3(0.1, 0.06, 0.13), 8, 5)
	k.tint = Color(1, 1, 1)
	fire_bowl(Vector3(0, base + 1.33, 0.74), 0.36, 1.05, 0.3, 2.2, 8.5)
	# offerings on the plinth
	candle(Vector3(0.5, 0.9, 0.5), rng.randf_range(0.14, 0.3), 0.04, true)
	candle(Vector3(-0.5, 0.9, 0.52), rng.randf_range(0.1, 0.24), 0.045, rng.randf() < 0.5)
	if rng.randf() < 0.7:
		skull(Vector3(rng.randf_range(-0.2, 0.2), 0.9, 0.5), Basis(Vector3.UP, rng.randf_range(-0.6, 0.6)), 1.1)
	b.solid_cyl(pos, 0.75, 3.3)

# ---------------------------------------------------------------- banners

func _banners() -> void:
	for s: float in [-1.0, 1.0]:
		for i in [1, 2, 3]:
			_banner(Vector3(s * (b.HALF_W - 1.16), 7.5, b.RIB_Z[i]), -s * PI * 0.5, 1.3, 4.4)
	# two long ones either side of the idol
	for s: float in [-1.0, 1.0]:
		_banner(Vector3(s * 8.2, 8.2, b.Z_N + 0.5), 0.0, 1.6, 5.6)

func _banner(top: Vector3, yaw: float, w: float, h: float) -> void:
	var nx := 6
	var ny := 16
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	for j in ny + 1:
		for i in nx + 1:
			var fx := float(i) / float(nx)
			var fy := float(j) / float(ny)
			v.append(Vector3((fx - 0.5) * w, -fy * h, 0.0))
			n.append(Vector3(0, 0, 1))
			uv.append(Vector2(fx, fy))
	for j in ny:
		for i in nx:
			var a := j * (nx + 1) + i
			ix.append_array(PackedInt32Array([a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1]))
	var mi: MeshInstance3D = b.add_mesh(b.raw_mesh(v, n, uv, ix), b.shader_mat("ritual_banner.gdshader", {"seed": rng.randf() * 20.0}), "Banner", true)
	mi.position = top
	mi.rotation.y = yaw
	# pole, finials and the two arms that hold it off the stone
	k.at(top, yaw)
	k.cyl(&"rit_iron", Vector3(-w * 0.5 - 0.14, 0.04, 0), Vector3(w * 0.5 + 0.14, 0.04, 0), 0.035, 0.035, 8)
	for sx: float in [-1.0, 1.0]:
		k.lathe(&"rit_brass", Vector3(sx * (w * 0.5 + 0.14), 0.04, 0), PackedVector2Array([Vector2(0.0, -0.02), Vector2(0.06, 0.02), Vector2(0.04, 0.07), Vector2(0.0, 0.16)]), 8, Basis(Vector3.FORWARD, sx * PI * 0.5))
		k.cyl(&"rit_iron", Vector3(sx * w * 0.36, 0.04, 0), Vector3(sx * w * 0.36, 0.3, -0.5), 0.025, 0.025, 6, false)
	k.at(Vector3.ZERO)

# ---------------------------------------------------------------- chandeliers

func _chandeliers() -> void:
	for z: float in [13.5, 6.5, -0.5]:
		_chandelier(Vector3(0, b.SPRING + b.RISE - 1.1, z), 9.7, 1.75)

## Iron wheel of candles on a chain from the vault.
func _chandelier(hook: Vector3, y: float, r: float) -> void:
	k.at(Vector3.ZERO)
	var hub := Vector3(hook.x, y + 1.7, hook.z)
	k.chain(hook, hub, 0.0, 0.11, &"rit_iron")
	k.ball(&"rit_iron", hub, Vector3(0.1, 0.1, 0.1), 8, 5)
	var c := Vector3(hook.x, y, hook.z)
	k.ring(&"rit_iron", c, Vector3.UP, r, 0.06, 28, 6)
	k.ring(&"rit_iron", c + Vector3(0, 0.02, 0), Vector3.UP, r * 0.52, 0.04, 20, 5)
	for i in 6:
		var a := TAU * float(i) / 6.0
		var d := Vector3(cos(a), 0, sin(a))
		k.chain(hub, c + d * r, 0.12, 0.08, &"rit_iron")
		k.cyl(&"rit_iron", c + d * r * 0.52, c + d * r, 0.028, 0.028, 5, false)
	k.at(c)
	for i in 12:
		var a := TAU * (float(i) + 0.5) / 12.0
		var d := Vector3(cos(a), 0, sin(a))
		k.lathe(&"rit_iron", d * r + Vector3(0, 0.05, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.09, 0.02), Vector2(0.1, 0.05), Vector2(0.0, 0.05)]), 8)
		candle(d * r + Vector3(0, 0.1, 0), rng.randf_range(0.16, 0.32), 0.04, i % 3 != 0)
	b.light(c + Vector3(0, 0.5, 0), Color(1.0, 0.58, 0.28), 1.9, 10.0)
	k.at(Vector3.ZERO)

# ---------------------------------------------------------------- braziers

func _braziers() -> void:
	k.at(Vector3.ZERO)
	for s: float in [-1.0, 1.0]:
		_brazier(Vector3(s * 8.7, 0, -6.0), 1.9, 0.68, 3.2, 0.6)
		_brazier(Vector3(s * 8.7, 0, -22.0), 1.9, 0.68, 3.2, 0.8)

## Tripod brazier, `h` to the bowl.
func _brazier(p: Vector3, h: float, r: float, energy: float, crimson: float = 0.6) -> void:
	for i in 3:
		var a := TAU * float(i) / 3.0 + 0.4
		var d := Vector3(cos(a), 0, sin(a))
		k.tube(&"rit_iron", Kit.smooth(PackedVector3Array([p + d * 0.62, p + d * 0.34 + Vector3(0, h * 0.4, 0), p + d * 0.2 + Vector3(0, h * 0.75, 0), p + d * 0.42 + Vector3(0, h, 0)]), 4), 0.04, 0.035, 6)
		k.ball(&"rit_iron", p + d * 0.62 + Vector3(0, 0.03, 0), Vector3(0.075, 0.04, 0.075), 6, 4)
	k.ring(&"rit_iron", p + Vector3(0, h * 0.42, 0), Vector3.UP, 0.33, 0.022, 14, 5)
	k.ring(&"rit_iron", p + Vector3(0, h * 0.76, 0), Vector3.UP, 0.21, 0.022, 12, 5)
	fire_bowl(p + Vector3(0, h - 0.06, 0), r, r * 2.4, crimson, energy, 11.0)
	b.solid_cyl(_w(p), 0.55, h + 0.4)

# ---------------------------------------------------------------- the ring of stones

func _stones() -> void:
	for i in 8:
		var a := deg_to_rad(22.5 + 45.0 * float(i))
		var p: Vector3 = b.ALTAR + Vector3(sin(a), 0, cos(a)) * b.STONE_R
		_stone(p, a + PI, i)
	k.at(Vector3.ZERO)

## A leaning menhir, rough-hewn; only the face turned to the platform is dressed flat and cut with runes that burn when
## the rite begins.
func _stone(p: Vector3, yaw: float, idx: int) -> void:
	k.at(p, yaw)
	var h := rng.randf_range(3.6, 4.6)
	var hx := rng.randf_range(0.66, 0.8)
	var hz := rng.randf_range(0.3, 0.37)
	var lean := Vector3(rng.randf_range(-0.14, 0.14), 0, rng.randf_range(-0.04, 0.14))
	var s1 := rng.randf() * TAU
	var s2 := rng.randf() * TAU
	var slant := rng.randf_range(-0.4, 0.4)
	var top_taper := rng.randf_range(0.62, 0.74)
	var col: Color = b.tint(0.7, 0.95)
	# u runs round the stone (the seam is at the back), v up it; the last tenth of v closes the broken top
	var pf := func(u: float, v: float) -> Vector3:
		var a := u * TAU - PI * 0.5
		var ca := cos(a)
		var sa := sin(a)
		var body := minf(v / 0.9, 1.0)
		var cap := maxf(v - 0.9, 0.0) / 0.1
		var r := 1.0 / pow(pow(absf(ca) / hx, 4.0) + pow(absf(sa) / hz, 4.0), 0.25)
		var rough := 0.07 * sin(3.0 * a + s1 + body * h * 1.3) + 0.05 * sin(5.0 * a - body * h * 2.1 + s2) + 0.03 * sin(9.0 * a + body * h * 3.7)
		rough *= 1.0 - 0.85 * pow(maxf(sa, 0.0), 3.0)
		r *= lerpf(1.0, top_taper, pow(body, 1.4)) * cos(cap * PI * 0.5) * (1.0 + rough)
		var y := body * h + sin(cap * PI * 0.5) * 0.3 * (1.0 + 0.5 * sin(a * 2.0 + s2)) + slant * ca * r * body * body
		return Vector3(ca * r + lean.x * body, 0.1 + y, sa * r + lean.z * body)
	k.tint = col
	k.surf(&"rit_rock", 30, 16, pf, Vector2(4.0, h), Vector3(lean.x * 0.5, 0.1 + h * 0.5, lean.z * 0.5))
	# footing of wedged blocks
	b.box(&"rit_stone", Vector3(0, 0.1, 0), Vector3(hx * 2.0 + 0.5, 0.26, hz * 2.0 + 0.5), Basis(Vector3.UP, rng.randf_range(-0.08, 0.08)), 0.05, col * 0.85)
	for i in 4:
		var a := rng.randf() * TAU
		b.box(&"rit_stone", Vector3(cos(a) * (hx + 0.35), 0.08, sin(a) * (hz + 0.4)), Vector3(0.3, 0.2, 0.24) * rng.randf_range(0.7, 1.3), Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4)), 0.04, col * 0.8)
	# an iron hoop hammered round it, with a ring
	var hoop := PackedVector3Array()
	var hv := 0.9 * rng.randf_range(0.66, 0.76)
	for i in 30:
		var q: Vector3 = pf.call(float(i) / 30.0, hv)
		var axis := Vector3(lean.x * hv / 0.9, q.y, lean.z * hv / 0.9)
		hoop.append(axis + (q - axis) * 1.03)
	k.tint = Color(1, 1, 1)
	k.tube(&"rit_iron", hoop, 0.035, 0.035, 5, true)
	var front: Vector3 = pf.call(0.5, hv)
	k.ring(&"rit_iron", front + Vector3(0, -0.11, 0.07), Vector3.RIGHT, 0.09, 0.02, 10, 5)
	# the rune face looks at the platform (kit-local +Z)
	var f0: Vector3 = pf.call(0.5, 0.9 * 0.13)
	var f1: Vector3 = pf.call(0.5, 0.9 * 0.6)
	b.rune_band(_w(f0 + Vector3(0, 0, 0.022)), k.xf.basis * Vector3.RIGHT, k.xf.basis * (f1 - f0).normalized(), 0.62, f0.distance_to(f1), 5, 10.0 + float(idx) * 3.7, "StoneRunes%d" % idx)
	candles(Vector3(rng.randf_range(-0.3, 0.3), 0, hz + 0.75), 3, 0.3, idx % 2 == 0)
	if idx % 2 == 1:
		bone_pile(Vector3(rng.randf_range(-0.5, 0.5), 0, -hz - 0.7), 0.6, 2, 5)
	b.solid_box(_w(Vector3(lean.x * 0.5, 0.1 + h * 0.5, lean.z * 0.5)), Vector3(hx * 2.0, h, hz * 2.0 + 0.2), k.xf.basis)

# ---------------------------------------------------------------- pylons round the platform

func _pylons() -> void:
	for i in 4:
		var a := PI * 0.25 + PI * 0.5 * float(i)
		var d := Vector3(sin(a), 0, cos(a))
		var p: Vector3 = b.ALTAR + d * b.POST_R + Vector3(0, b.DAIS_TOP, 0)
		k.at(p, a + PI)
		frustum(&"rit_dark", Vector3.ZERO, Vector2(0.36, 0.36), Vector2(0.3, 0.3), 0.34, Vector3.ZERO, Color(0.9, 0.9, 0.9))
		k.box(&"rit_brass", Vector3(0, 0.36, 0), Vector3(0.52, 0.05, 0.52), Basis.IDENTITY, 0, 0.015)
		frustum(&"rit_dark", Vector3(0, 0.38, 0), Vector2(0.2, 0.2), Vector2(0.13, 0.13), 1.75, Vector3.ZERO, Color(1.2, 1.1, 1.1))
		k.box(&"rit_brass", Vector3(0, 2.15, 0), Vector3(0.36, 0.06, 0.36), Basis.IDENTITY, 0, 0.015)
		k.box(&"rit_brass", Vector3(0, 0.98, 0), Vector3(0.39, 0.05, 0.39), Basis.IDENTITY, 0, 0.012)
		k.box(&"rit_brass", Vector3(0, 1.82, 0), Vector3(0.325, 0.04, 0.325), Basis.IDENTITY, 0, 0.012)
		k.box(&"rit_dark", Vector3(0, 2.24, 0), Vector3(0.44, 0.12, 0.44), Basis.IDENTITY, 0, 0.03)
		fire_bowl(Vector3(0, 2.3, 0), 0.3, 0.75, 1.0, 1.2, 5.5)
		# ring for the binding chain, and an old shackle hanging from it
		var ring_l := Vector3(0, 1.62, 0.2)
		k.ring(&"rit_iron", ring_l, Vector3.RIGHT, 0.085, 0.02, 10, 5)
		b.post_tops.append(_w(ring_l))
		k.chain(ring_l - Vector3(0, 0.08, 0), Vector3(0.05, 0.55, 0.32), 0.0, 0.055, &"rit_iron")
		k.ring(&"rit_iron", Vector3(0.05, 0.47, 0.32), Vector3(0, 0, 1), 0.07, 0.018, 10, 5)
		b.rune_band(_w(Vector3(0, 0.55, 0.19)), k.xf.basis * Vector3.RIGHT, k.xf.basis * Vector3(0, 1.75, -0.07).normalized(), 0.2, 0.95, 3, 40.0 + float(i) * 5.0, "PylonRunes%d" % i)
		b.solid_cyl(p, 0.32, 2.6)
	k.at(Vector3.ZERO)

# ---------------------------------------------------------------- lectern and the cleaver

func _lectern() -> void:
	var rel := Vector3(-3.5, 0.0, 1.1)
	var p: Vector3 = b.ALTAR + rel + Vector3(0, b.DAIS_TOP, 0)
	k.at(p, atan2(-rel.x, -rel.z)) # its sloped face turned to the platform
	frustum(&"rit_dark", Vector3.ZERO, Vector2(0.4, 0.34), Vector2(0.26, 0.22), 0.9, Vector3.ZERO, Color(1.1, 1.0, 1.0))
	k.box(&"rit_brass", Vector3(0, 0.5, 0), Vector3(0.66, 0.05, 0.56), Basis.IDENTITY, 0, 0.015)
	var slope := Basis(Vector3.RIGHT, 0.32)
	var top := Transform3D(slope, Vector3(0, 1.0, 0.03))
	k.box(&"rit_dark", top.origin, Vector3(0.98, 0.1, 0.62), slope, 0, 0.03)
	k.box(&"rit_dark", top * Vector3(0, 0.0, 0.32), Vector3(0.98, 0.16, 0.07), slope, 0, 0.02)
	# a runner of red cloth over the slab, hanging down in front
	k.tint = Color(1.0, 0.85, 0.85)
	k.box(&"rit_cloth", top * Vector3(0, 0.056, 0.0), Vector3(0.62, 0.012, 0.6), slope, 0, 0.004)
	k.box(&"rit_cloth", top * Vector3(0, -0.2, 0.362), Vector3(0.62, 0.5, 0.012), slope, 0, 0.004)
	k.tint = Color(1, 1, 1)
	# two brass forks hold the blade clear of the cloth
	var rest_h := 0.17
	for fx: float in [-0.3, 0.2]:
		k.cyl(&"rit_brass", top * Vector3(fx, 0.05, 0.02), top * Vector3(fx, rest_h - 0.05, 0.02), 0.014, 0.012, 6, false)
		k.ball(&"rit_brass", top * Vector3(fx, 0.062, 0.02), Vector3(0.034, 0.012, 0.034), 8, 4, slope)
		for sz: float in [-1.0, 1.0]:
			k.cyl(&"rit_brass", top * Vector3(fx, rest_h - 0.055, 0.02), top * Vector3(fx, rest_h + 0.02, 0.02 + sz * 0.05), 0.011, 0.007, 5, false)
	skull(Vector3(0.62, 0.0, 0.12), Basis(Vector3.UP, 0.5), 1.1)
	candles(Vector3(-0.66, 0, 0.08), 4, 0.2, false)
	b.solid_cyl(p, 0.45, 1.15)
	b.blade_rest = Node3D.new()
	b.blade_rest.name = "CleaverRest"
	b.hall.add_child(b.blade_rest)
	var cleaver := build_cleaver()
	b.blade_rest.add_child(cleaver)
	# lying across the forks: flat of the blade up, tip to the right, edge up the slope
	var lay := slope * Basis(Vector3.RIGHT, -PI * 0.5) * Basis(Vector3(0, 0, 1), -PI * 0.5)
	b.blade_rest.transform = Transform3D(k.xf.basis * lay, _w(top * Vector3(-0.44, rest_h - 0.012, 0.02)))
	b.light(_w(Vector3(0, 1.7, 0.35)), Color(1.0, 0.3, 0.16), 0.7, 3.0, false, false)
	k.at(Vector3.ZERO)

## The sacrificial cleaver. Grip at the origin, blade along +Y, cutting edge toward -X (the same way the Laser Light Blade
## sits in Space Nomad's hand). About 0.85 units long.
static func build_cleaver() -> Node3D:
	var root := Node3D.new()
	root.name = "SacrificialCleaver"
	var kit := Kit.new()
	# grip: bone wound with cord, a brass pommel cap with a spike
	kit.tint = Color(0.86, 0.8, 0.66)
	kit.lathe(&"rit_bone", Vector3(0, -0.13, 0), PackedVector2Array([Vector2(0.024, 0.0), Vector2(0.027, 0.03), Vector2(0.022, 0.1), Vector2(0.021, 0.17), Vector2(0.026, 0.24), Vector2(0.024, 0.26)]), 10)
	kit.tint = Color(0.35, 0.05, 0.05)
	for i in 6:
		kit.ring(&"rit_cloth", Vector3(0, -0.085 + 0.028 * float(i), 0), Vector3.UP, 0.0245, 0.006, 10, 4)
	kit.tint = Color(1, 1, 1)
	kit.lathe(&"rit_brass", Vector3(0, -0.165, 0), PackedVector2Array([Vector2(0.0, -0.05), Vector2(0.012, -0.015), Vector2(0.032, 0.0), Vector2(0.034, 0.03), Vector2(0.026, 0.04)]), 10)
	# guard: a brass bar with two obsidian horns
	kit.box(&"rit_brass", Vector3(-0.01, 0.14, 0), Vector3(0.15, 0.028, 0.042), Basis.IDENTITY, 0, 0.008)
	for sx: float in [-1.0, 1.0]:
		kit.cyl(&"rit_obsidian", Vector3(-0.01 + sx * 0.075, 0.14, 0), Vector3(-0.01 + sx * 0.13, 0.19, 0), 0.014, 0.001, 6, false)
	# blade: a heavy black cleaver, the belly swelling toward the tip
	var outline := PackedVector2Array([Vector2(0.03, 0.155), Vector2(0.04, 0.36), Vector2(0.045, 0.6), Vector2(0.03, 0.69), Vector2(-0.02, 0.735), Vector2(-0.085, 0.725),
		Vector2(-0.135, 0.66), Vector2(-0.15, 0.52), Vector2(-0.14, 0.38), Vector2(-0.115, 0.27), Vector2(-0.075, 0.21), Vector2(-0.07, 0.175), Vector2(-0.03, 0.155)])
	prism(kit, &"rit_obsidian", outline, -0.009, 0.009)
	# the spine is thicker
	kit.box(&"rit_obsidian", Vector3(0.036, 0.42, 0), Vector3(0.02, 0.5, 0.026), Basis.IDENTITY, 1, 0.006)
	# a line of fire along the cutting edge
	var edge := PackedVector3Array()
	for i in range(4, 12):
		edge.append(Vector3(outline[i].x - 0.002, outline[i].y, 0))
	kit.tube(&"rit_glow", Kit.smooth(edge, 3), 0.006, 0.004, 4)
	# blood groove, a hole near the tip with a ring through it, three rune dots
	kit.box(&"rit_soot", Vector3(-0.03, 0.44, 0.0095), Vector3(0.016, 0.36, 0.003), Basis.IDENTITY, 1, 0.001)
	kit.box(&"rit_soot", Vector3(-0.03, 0.44, -0.0095), Vector3(0.016, 0.36, 0.003), Basis.IDENTITY, 1, 0.001)
	kit.ring(&"rit_brass", Vector3(0.012, 0.665, 0), Vector3(1, 0, 0.2), 0.03, 0.005, 12, 4)
	# five runes burn in each flat of the blade (strokes in a cell 1 wide and 1.5 tall)
	var runes: Array = [
		[[0.2, 0.0, 0.2, 1.5], [0.2, 1.5, 0.9, 1.05], [0.2, 0.95, 0.8, 0.55]],
		[[0.15, 0.0, 0.5, 1.5], [0.5, 1.5, 0.85, 0.0]],
		[[0.5, 0.0, 0.5, 1.5], [0.5, 0.8, 0.05, 1.45], [0.5, 0.8, 0.95, 1.45]],
		[[0.15, 0.0, 0.15, 1.5], [0.85, 0.0, 0.85, 1.5], [0.15, 1.5, 0.85, 0.45], [0.85, 1.5, 0.15, 0.45]],
		[[0.5, 0.0, 0.5, 1.5], [0.5, 1.5, 0.08, 0.95], [0.5, 1.5, 0.92, 0.95]],
	]
	for i in runes.size():
		var cell := Vector2(-0.103, 0.292 + 0.07 * float(i))
		for st: Array in runes[i]:
			var p0 := cell + Vector2(float(st[0]), float(st[1])) * 0.034
			var p1 := cell + Vector2(float(st[2]), float(st[3])) * 0.034
			var mid := (p0 + p1) * 0.5
			for z: float in [-0.0098, 0.0098]:
				kit.box(&"rit_glow", Vector3(mid.x, mid.y, z), Vector3(p0.distance_to(p1) + 0.004, 0.0048, 0.0022), Basis(Vector3(0, 0, 1), (p1 - p0).angle()), 0, 0.0)
	kit.commit(root, false, "Cleaver")
	return root

# ---------------------------------------------------------------- hanging things

func _hanging() -> void:
	k.at(Vector3.ZERO)
	for s: float in [-1.0, 1.0]:
		for z: float in [-8.0, -20.0]:
			_censer(Vector3(s * 4.6, b.vault_y(4.6) - 0.25, z), 6.4)
		_cage(Vector3(s * 7.3, b.vault_y(7.3) - 0.25, b.ALTAR.z), 5.2)

## Smoking brass censer on a long chain.
func _censer(hook: Vector3, y: float) -> void:
	var top := Vector3(hook.x, y + 0.95, hook.z)
	k.ring(&"rit_iron", hook, Vector3.RIGHT, 0.12, 0.03, 10, 5)
	k.chain(hook, top, 0.0, 0.085, &"rit_iron")
	k.ring(&"rit_brass", top, Vector3.RIGHT, 0.07, 0.014, 10, 5)
	var c := Vector3(hook.x, y, hook.z)
	k.lathe(&"rit_brass", c, PackedVector2Array([Vector2(0.0, -0.1), Vector2(0.05, -0.05), Vector2(0.11, 0.0), Vector2(0.27, 0.12), Vector2(0.31, 0.26), Vector2(0.27, 0.38), Vector2(0.29, 0.41), Vector2(0.25, 0.44)]), 14)
	k.lathe(&"rit_glow", c + Vector3(0, 0.44, 0), PackedVector2Array([Vector2(0.24, 0.0), Vector2(0.22, 0.06)]), 14)
	k.lathe(&"rit_brass", c + Vector3(0, 0.5, 0), PackedVector2Array([Vector2(0.25, 0.0), Vector2(0.27, 0.03), Vector2(0.2, 0.14), Vector2(0.08, 0.26), Vector2(0.05, 0.36), Vector2(0.0, 0.4)]), 14)
	for i in 3:
		var a := TAU * float(i) / 3.0
		k.chain(top, c + Vector3(cos(a) * 0.3, 0.4, sin(a) * 0.3), 0.02, 0.05, &"rit_brass")
	b.light(c + Vector3(0, 0.3, 0), Color(1.0, 0.2, 0.1), 0.8, 4.5)

## Gibbet cage with what is left of its last guest.
func _cage(hook: Vector3, y: float) -> void:
	var c := Vector3(hook.x, y, hook.z)
	var top := c + Vector3(0, 2.25, 0)
	k.ring(&"rit_iron", hook, Vector3.RIGHT, 0.14, 0.03, 10, 5)
	k.chain(hook, top, 0.0, 0.11, &"rit_iron")
	for ry: float in [0.0, 0.85, 1.7]:
		k.ring(&"rit_iron", c + Vector3(0, ry, 0), Vector3.UP, 0.46, 0.028, 16, 5)
	for i in 10:
		var a := TAU * float(i) / 10.0
		var d := Vector3(cos(a), 0, sin(a))
		k.cyl(&"rit_iron", c + d * 0.46, c + d * 0.46 + Vector3(0, 1.7, 0), 0.016, 0.016, 5, false)
		k.cyl(&"rit_iron", c + d * 0.46 + Vector3(0, 1.7, 0), top, 0.016, 0.014, 5, false)
	k.lathe(&"rit_iron", c - Vector3(0, 0.03, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.47, 0.0), Vector2(0.47, 0.03), Vector2(0.0, 0.03)]), 16)
	# slumped bones
	k.at(c, rng.randf() * TAU)
	skull(Vector3(0.05, 0.62, 0.16), Basis.from_euler(Vector3(0.5, 0.3, 0.2)), 1.15)
	k.tint = Color(0.84, 0.78, 0.66)
	k.cyl(&"rit_bone", Vector3(0, 0.08, -0.05), Vector3(0.03, 0.58, 0.1), 0.025, 0.02, 6, false)
	for i in 5:
		var ry := 0.2 + 0.075 * float(i)
		for sx: float in [-1.0, 1.0]:
			k.tube(&"rit_bone", Kit.smooth(PackedVector3Array([Vector3(0.01, ry + 0.06, 0.0), Vector3(sx * 0.15, ry + 0.02, 0.08), Vector3(sx * 0.1, ry - 0.03, 0.2)]), 3), 0.011, 0.007, 5)
	k.tint = Color(1, 1, 1)
	bone(Vector3(0.2, 0.05, 0.1), Basis.from_euler(Vector3(0, 0.6, 0.1)), 0.42)
	bone(Vector3(-0.15, 0.04, -0.12), Basis.from_euler(Vector3(0, 2.1, 0.0)), 0.4)
	bone(Vector3(0.3, -0.25, 0.25), Basis.from_euler(Vector3(0, 0.3, 1.3)), 0.46)
	k.at(Vector3.ZERO)

# ---------------------------------------------------------------- bones

func _bones_about() -> void:
	k.at(Vector3.ZERO)
	var spots: Array = [[-9.4, 12.2, 1.0, 5, 12], [9.7, 16.0, 1.1, 5, 12], [-10.0, -11.3, 0.8, 4, 9], [10.0, -16.8, 0.8, 4, 9], [-9.7, -33.6, 1.3, 7, 16], [9.6, -33.8, 1.3, 7, 16],
		[-7.6, -19.3, 0.7, 3, 7], [7.4, -8.6, 0.7, 3, 7]]
	for s: Array in spots:
		bone_pile(Vector3(float(s[0]), 0, float(s[1])), float(s[2]), int(s[3]), int(s[4]))
