extends RefCounted
## The idol of the Ritual Car (ritual_chamber_builder.gd calls build()): a horned colossus of black stone seated against
## the north wall. The EXIT gate runs between its shins and under its lap; its ribs stand open round a heart of fire, and
## it holds a bowl of red flame on each knee. Modelled with the shared geometry kit. `b` is the chamber builder, `p` the
## props builder (candles, skulls, bowls and the tapered block helper).

const Kit := preload("res://scripts/pirate_kit.gd")

const SEAT := 5.0                          # underside of the lap = top of the gate
const LAP_TOP := 6.3
const HIP := Vector3(2.2, 5.95, -34.6)     # mirrored in x for the other side
const KNEE := Vector3(3.0, 5.8, -31.55)
const SHIN_Z := -31.5
const HEART := Vector3(0.0, 8.45, -34.05)
const HEAD := Vector3(0.0, 12.0, -33.7)
const HEAD_TILT := 0.49                    # it looks down at the platform
const GATE_LEAF_Z := -32.5

var b: RefCounted
var p: RefCounted
var k: Kit
var rng: RandomNumberGenerator

func build(builder: RefCounted, props: RefCounted) -> void:
	b = builder
	p = props
	k = b.k
	rng = b.rng
	k.at(Vector3.ZERO)
	_throne()
	_gate()
	_legs()
	_torso()
	_heart()
	_arms()
	_head()
	_halo()
	_obelisks()
	_offerings()
	_colliders()
	k.at(Vector3.ZERO)
	k.tint = Color(1, 1, 1)
	b.heart_pos = HEART
	b.exit_label_pos = Vector3(0.0, 5.78, float(b.GATE_Z) + 0.07)

func _col(lo: float = 0.82, hi: float = 1.0) -> Color:
	var c: Color = b.tint(lo, hi)
	return c

# ---------------------------------------------------------------- throne, gate

func _throne() -> void:
	var zn: float = b.Z_N
	# two piers of black ashlar; the gate runs between them and the thighs rest on top
	for sx: float in [-1.0, 1.0]:
		var y := 0.0
		var course := 0
		for h: float in [1.35, 1.3, 1.25, 1.2]:
			var z := zn + 0.02
			var n := 3 if course % 2 == 0 else 2
			var l := (-32.3 - z) / float(n)
			for i in n:
				b.box(&"rit_stone", Vector3(sx * 3.2, y + h * 0.5, z + l * (float(i) + 0.5)), Vector3(2.4 - 0.03 * float(course % 2), h - 0.03, l - 0.03), Basis.IDENTITY, 0.06, _col(0.5, 0.75))
			y += h
			course += 1
	# the lap: one block of basalt over the gate, bound in brass
	b.box(&"rit_dark", Vector3(0, (SEAT + LAP_TOP) * 0.5, -32.95), Vector3(4.3, LAP_TOP - SEAT, 2.1), Basis.IDENTITY, 0.06, Color(0.95, 0.9, 0.9))
	var gz: float = b.GATE_Z
	for y: float in [SEAT + 0.07, LAP_TOP - 0.07]:
		k.box(&"rit_brass", Vector3(0, y, gz + 0.012), Vector3(4.3, 0.1, 0.05), Basis.IDENTITY, 0, 0.015)
	for sx: float in [-1.0, 1.0]:
		k.box(&"rit_brass", Vector3(sx * 1.55, (SEAT + LAP_TOP) * 0.5, gz + 0.012), Vector3(0.08, LAP_TOP - SEAT - 0.24, 0.05), Basis.IDENTITY, 1, 0.015)
		for i in 3:
			k.ball(&"rit_brass", Vector3(sx * 1.85, SEAT + 0.3 + 0.35 * float(i), gz + 0.02), Vector3(0.07, 0.07, 0.05), 8, 4)
	for i in 21: # dentils under the upper strip
		k.box(&"rit_dark", Vector3(-1.4 + 0.14 * float(i), LAP_TOP - 0.2, gz + 0.02), Vector3(0.08, 0.1, 0.06), Basis.IDENTITY, 0, 0.012)
	# fangs under the lap: the gate is a mouth
	for x: float in [-1.65, -1.1, -0.55, 0.0, 0.55, 1.1, 1.65]:
		var fl := 0.36 + 0.6 * pow(absf(x) / 1.65, 2.0)
		k.tint = Color(0.8, 0.74, 0.62)
		k.cyl(&"rit_bone", Vector3(x, SEAT + 0.02, gz - 0.28), Vector3(x * 0.97, SEAT - fl, gz - 0.2), 0.14, 0.008, 8, false)
	k.tint = Color(1, 1, 1)
	# the passage behind the wall and the door of red light at its end
	var z_end := zn - 2.6
	k.tint = Color(0.7, 0.7, 0.7)
	for sx: float in [-1.0, 1.0]:
		k.quad(&"rit_stone", Vector3(sx * 2.0, 0, z_end), Vector3(sx * 2.0, 0, zn + 0.05), Vector3(sx * 2.0, SEAT, zn + 0.05), Vector3(sx * 2.0, SEAT, z_end), Vector3(-sx, 0, 0), Vector3(0, 0, 1))
	k.quad(&"rit_stone", Vector3(-2.0, SEAT, z_end), Vector3(2.0, SEAT, z_end), Vector3(2.0, SEAT, -34.0), Vector3(-2.0, SEAT, -34.0), Vector3.DOWN, Vector3.RIGHT)
	k.tint = Color(1, 1, 1)
	k.quad(&"rit_soot", Vector3(-2.0, 0, z_end), Vector3(2.0, 0, z_end), Vector3(2.0, SEAT, z_end), Vector3(-2.0, SEAT, z_end), Vector3(0, 0, 1), Vector3.RIGHT)
	var arch: PackedVector3Array = b.pointed(Vector3(-1.78, 2.7, z_end + 0.1), Vector3(1.78, 2.7, z_end + 0.1), 1.98, 8)
	var frame := PackedVector3Array([Vector3(-1.78, 0, z_end + 0.1)])
	frame.append_array(arch)
	frame.append(Vector3(1.78, 0, z_end + 0.1))
	k.tube(&"rit_rib", frame, 0.11, 0.11, 6)
	var glass := MeshInstance3D.new()
	glass.name = "PassageDoor"
	var q := QuadMesh.new()
	q.size = Vector2(3.4, 4.6)
	glass.mesh = q
	var gm: ShaderMaterial = b.shader_mat("ritual_glass.gdshader", {"width_m": 3.4, "height_m": 4.6, "spring_m": 2.7, "seed": 7.3, "glow": 2.2})
	glass.material_override = gm
	b.glass_mats.append(gm)
	glass.position = Vector3(0, 2.3, z_end + 0.05)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.hall.add_child(glass)
	b.light(Vector3(0, 3.0, zn - 1.0), Color(1.0, 0.16, 0.1), 2.4, 8.0, false, false)

## The gate itself: two leaves of iron bars that slide into the piers. Closed, their brass halves make one slit-pupilled eye.
func _gate() -> void:
	for sx: float in [-1.0, 1.0]:
		var leaf := Node3D.new()
		leaf.name = "GateLeafE" if sx > 0.0 else "GateLeafW"
		leaf.position = Vector3(0, 0, GATE_LEAF_Z)
		b.hall.add_child(leaf)
		var g := Kit.new()
		for i in 5:
			var x := sx * (0.2 + 0.4 * float(i))
			g.cyl(&"rit_iron", Vector3(x, 0.0, 0), Vector3(x, SEAT - 0.02, 0), 0.05, 0.05, 6, false)
			for y: float in [0.6, 1.7, 3.3, 4.4]:
				g.ball(&"rit_iron", Vector3(x, y, 0.0), Vector3(0.08, 0.08, 0.08), 6, 4)
		for y: float in [0.6, 1.7, 3.3, 4.4]:
			g.box(&"rit_iron", Vector3(sx * 1.0, y, 0.0), Vector3(2.0, 0.11, 0.05), Basis.IDENTITY, 0, 0.012)
		# half of the eye
		var c := Vector3(0, 2.5, 0)
		var rim := PackedVector3Array()
		var iris := PackedVector3Array()
		for j in 13:
			var a := -PI * 0.5 + PI * float(j) / 12.0
			var d := Vector3(sx * cos(a), sin(a), 0)
			rim.append(c + d * 0.66)
			iris.append(c + d * 0.3)
		for j in 12:
			for z: float in [0.045, -0.045]:
				g.quad(&"rit_brass", c + Vector3(0, 0, z), rim[j] + Vector3(0, 0, z), rim[j + 1] + Vector3(0, 0, z), rim[j + 1] + Vector3(0, 0, z), Vector3(0, 0, signf(z)), Vector3.RIGHT)
		for j in rim.size():
			rim[j].z = 0.0
			iris[j].z = 0.05
		g.tube(&"rit_brass", rim, 0.06, 0.06, 6)
		g.tube(&"rit_iron", iris, 0.03, 0.03, 5)
		g.box(&"rit_glow", c + Vector3(sx * 0.022, 0, 0.05), Vector3(0.044, 0.5, 0.03), Basis.IDENTITY, 0, 0.004)
		g.commit(leaf, true, "Gate")
		b.gate_leaves.append(leaf)
	# the slot the leaves run in
	k.box(&"rit_iron", Vector3(0, 0.012, GATE_LEAF_Z), Vector3(4.0, 0.03, 0.2), Basis.IDENTITY, 0, 0.01)

# ---------------------------------------------------------------- legs

func _legs() -> void:
	for sx: float in [-1.0, 1.0]:
		var hip := Vector3(sx * HIP.x, HIP.y, HIP.z)
		var knee := Vector3(sx * KNEE.x, KNEE.y, KNEE.z)
		var col := _col()
		k.tint = col
		k.tube(&"rit_idol", PackedVector3Array([hip, hip.lerp(knee, 0.5) + Vector3(0, 0.07, 0), knee]), 1.08, 0.9, 16)
		k.ball(&"rit_idol", knee, Vector3(0.97, 0.97, 0.97), 16, 9)
		# shin: one turned column, thick in the calf
		k.lathe(&"rit_idol", Vector3(sx * 3.0, 0, SHIN_Z), PackedVector2Array([Vector2(0.6, 0.5), Vector2(0.56, 0.8), Vector2(0.6, 1.2), Vector2(0.84, 3.0), Vector2(0.82, 4.0),
			Vector2(0.72, 5.0), Vector2(0.86, 5.6)]), 18)
		k.tint = Color(1, 1, 1)
		k.ring(&"rit_brass", Vector3(sx * 3.0, 0.95, SHIN_Z), Vector3.UP, 0.6, 0.11, 18, 6)
		k.ring(&"rit_brass", Vector3(sx * 3.0, 5.0, SHIN_Z), Vector3.UP, 0.75, 0.085, 18, 6)
		# boss on the knee
		k.lathe(&"rit_brass", knee + Vector3(0, -0.12, 0.84), PackedVector2Array([Vector2(0.52, 0.0), Vector2(0.52, 0.07), Vector2(0.4, 0.14), Vector2(0.2, 0.18), Vector2(0.11, 0.32), Vector2(0.0, 0.4)]), 16, Basis(Vector3.RIGHT, PI * 0.5))
		# greave plate with its runes
		b.box(&"rit_dark", Vector3(sx * 3.0, 2.85, SHIN_Z + 0.77), Vector3(0.62, 2.9, 0.3), Basis.IDENTITY, 0.05, Color(1, 1, 1))
		for y: float in [1.46, 4.24]:
			k.box(&"rit_brass", Vector3(sx * 3.0, y, SHIN_Z + 0.9), Vector3(0.66, 0.07, 0.08), Basis.IDENTITY, 0, 0.015)
		b.rune_band(Vector3(sx * 3.0, 1.6, SHIN_Z + 0.932), Vector3.RIGHT, Vector3.UP, 0.42, 2.5, 5, 60.0 + sx * 4.0, "ShinRunesE" if sx > 0.0 else "ShinRunesW")
		# foot: a wedge of stone and four clawed toes
		p.frustum(&"rit_idol", Vector3(sx * 3.0, 0, -31.0), Vector2(0.76, 1.05), Vector2(0.6, 0.62), 0.82, Vector3(0, 0, -0.38), col)
		for t in 4:
			var x := sx * 3.0 - 0.555 + 0.37 * float(t)
			b.box(&"rit_idol", Vector3(x, 0.2, -29.72), Vector3(0.33, 0.4, 0.66), Basis.IDENTITY, 0.09, col * rng.randf_range(0.9, 1.05))
			k.ball(&"rit_idol", Vector3(x, 0.36, -29.95), Vector3(0.17, 0.12, 0.2), 8, 5)
			k.cyl(&"rit_obsidian", Vector3(x, 0.27, -29.42), Vector3(x, 0.03, -28.95), 0.13, 0.01, 8, false)
	k.tint = Color(1, 1, 1)

# ---------------------------------------------------------------- pelvis, spine, ribs

func _torso() -> void:
	k.tint = _col()
	k.ball(&"rit_idol", Vector3(0, 6.05, -34.7), Vector3(2.8, 1.05, 1.25), 20, 10)
	for sx: float in [-1.0, 1.0]:
		k.ball(&"rit_idol", Vector3(sx * 2.05, 6.8, -34.6), Vector3(0.95, 0.95, 0.5), 14, 8, Basis(Vector3.BACK, sx * 0.35))
	var prev := Vector3.ZERO
	for i in 10:
		var t := float(i) / 9.0
		var c := Vector3(0, lerpf(6.95, 10.75, t), lerpf(-35.0, -34.8, t) + 0.22 * sin(PI * t))
		if i > 0:
			k.tint = Color(0.5, 0.45, 0.45)
			k.cyl(&"rit_idol", prev, c, 0.3, 0.3, 10, false)
		k.tint = _col(0.8, 1.0)
		k.ball(&"rit_idol", c, Vector3(0.45, 0.19, 0.45), 12, 6)
		for sx: float in [-1.0, 1.0]:
			k.cyl(&"rit_idol", c, c + Vector3(sx * 0.72, 0.06, -0.1), 0.12, 0.04, 6, false)
		prev = c
	# seven pairs of ribs: the lower five torn open, their tips sharpened, the upper two still meeting at the breastbone
	var widths: Array[float] = [1.7, 2.1, 2.4, 2.58, 2.55, 2.3, 1.85]
	for i in 7:
		var y := 7.4 + 0.47 * float(i)
		var w := widths[i]
		var closed := i >= 5
		for sx: float in [-1.0, 1.0]:
			var tip := Vector3(sx * w * 0.42, y - 0.45, -33.3 - 0.03 * float(i))
			if closed:
				tip = Vector3(sx * 0.22, y - 0.38, -33.4)
			var pts := Kit.smooth(PackedVector3Array([Vector3(sx * 0.3, y + 0.18, -35.0), Vector3(sx * w * 0.72, y + 0.15, -35.25), Vector3(sx * w, y, -34.5),
				Vector3(sx * w * 0.86, y - 0.24, -33.75), tip]), 5)
			k.tint = _col()
			k.tube(&"rit_idol", pts, 0.21, 0.2 if closed else 0.07, 8)
			if not closed:
				var dir := (pts[pts.size() - 1] - pts[pts.size() - 3]).normalized()
				k.tint = Color(1, 1, 1)
				k.cyl(&"rit_obsidian", tip - dir * 0.05, tip + dir * 0.42, 0.085, 0.006, 6, false)
	k.tint = _col()
	k.ball(&"rit_idol", Vector3(0, 9.78, -33.4), Vector3(0.42, 0.64, 0.2), 10, 7)
	for x: float in [-0.22, 0.04, 0.26]: # where the breastbone snapped
		k.cyl(&"rit_idol", Vector3(x, 9.32, -33.4), Vector3(x * 1.2, 8.98 + absf(x) * 0.5, -33.38), 0.12, 0.01, 6, false)
	k.tint = Color(1, 1, 1)

## The heart: its own mesh (the shader swells it on every beat), hung in the ribs on arteries, with the light that throws
## the shadows of the ribs down the hall.
func _heart() -> void:
	var hk := Kit.new()
	hk.ball(&"rit_blood", Vector3(0, 0, 0), Vector3(0.62, 0.74, 0.58), 28, 18)
	hk.ball(&"rit_blood", Vector3(-0.28, 0.42, 0.05), Vector3(0.4, 0.4, 0.4), 20, 12)
	hk.ball(&"rit_blood", Vector3(0.3, 0.36, -0.05), Vector3(0.36, 0.34, 0.36), 20, 12)
	hk.ball(&"rit_blood", Vector3(0.06, -0.5, 0.04), Vector3(0.36, 0.42, 0.36), 20, 12)
	hk.cyl(&"rit_blood", Vector3(0.08, 0.5, -0.05), Vector3(0.12, 0.95, -0.16), 0.18, 0.15, 12, false)
	hk.cyl(&"rit_blood", Vector3(-0.3, 0.6, 0.0), Vector3(-0.42, 0.95, -0.08), 0.12, 0.1, 10, false)
	var mi := MeshInstance3D.new()
	mi.name = "IdolHeart"
	mi.mesh = hk.mesh_of(&"rit_blood")
	b.heart_mat = b.shader_mat("idol_heart.gdshader")
	mi.material_override = b.heart_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = HEART
	b.hall.add_child(mi)
	b.heart = mi
	var l := OmniLight3D.new()
	l.name = "HeartLight"
	l.light_color = Color(1.0, 0.2, 0.08)
	l.light_energy = 2.2
	l.omni_range = 26.0
	l.omni_attenuation = 1.1
	l.shadow_enabled = true
	l.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	l.shadow_bias = 0.08
	l.light_volumetric_fog_energy = 1.6
	l.position = HEART
	b.hall.add_child(l)
	b.heart_light = l
	# arteries
	k.tint = Color(1, 1, 1)
	k.tube(&"rit_blood", Kit.smooth(PackedVector3Array([HEART + Vector3(0.1, 0.9, -0.12), HEART + Vector3(0.2, 1.5, -0.4), Vector3(0.0, 10.4, -34.72)]), 5), 0.16, 0.1, 8)
	k.tube(&"rit_blood", Kit.smooth(PackedVector3Array([HEART + Vector3(-0.4, 0.9, -0.06), HEART + Vector3(-0.7, 1.35, -0.2), Vector3(-0.3, 10.1, -33.55)]), 5), 0.11, 0.07, 7)
	k.tube(&"rit_blood", Kit.smooth(PackedVector3Array([HEART + Vector3(0.0, -0.8, 0.0), HEART + Vector3(0.12, -1.25, -0.5), Vector3(0.0, 6.95, -34.9)]), 5), 0.13, 0.08, 8)
	for sx: float in [-1.0, 1.0]:
		k.tube(&"rit_blood", Kit.smooth(PackedVector3Array([HEART + Vector3(sx * 0.5, 0.15, 0.0), HEART + Vector3(sx * 1.35, 0.5, -0.4), Vector3(sx * 2.25, 8.75, -34.72)]), 5), 0.09, 0.05, 6)
		k.tube(&"rit_blood", Kit.smooth(PackedVector3Array([HEART + Vector3(sx * 0.4, -0.35, 0.05), HEART + Vector3(sx * 1.1, -0.55, -0.3), Vector3(sx * 1.85, 7.6, -34.62)]), 5), 0.07, 0.04, 6)

# ---------------------------------------------------------------- arms

func _arms() -> void:
	for sx: float in [-1.0, 1.0]:
		var sh := Vector3(sx * 3.45, 10.35, -34.7)
		var el := Vector3(sx * 4.15, 7.45, -34.35)
		var wr := Vector3(sx * 3.25, 7.22, -32.45)
		var col := _col()
		k.tint = col
		k.tube(&"rit_idol", Kit.smooth(PackedVector3Array([Vector3(sx * 0.3, 10.25, -33.5), Vector3(sx * 1.8, 10.62, -34.0), sh]), 4), 0.2, 0.27, 8)
		k.ball(&"rit_idol", sh, Vector3(1.02, 0.96, 1.02), 16, 9)
		k.tube(&"rit_idol", PackedVector3Array([sh, sh.lerp(el, 0.5) + Vector3(sx * 0.08, 0, 0), el]), 0.74, 0.58, 14)
		k.ball(&"rit_idol", el, Vector3(0.66, 0.66, 0.66), 12, 7)
		k.tube(&"rit_idol", PackedVector3Array([el, el.lerp(wr, 0.5) + Vector3(0, 0.05, 0), wr]), 0.6, 0.44, 14)
		k.tint = Color(1, 1, 1)
		k.ring(&"rit_brass", sh.lerp(el, 0.42), el - sh, 0.7, 0.1, 16, 6)
		k.ring(&"rit_brass", el.lerp(wr, 0.3), wr - el, 0.575, 0.08, 14, 6)
		k.ring(&"rit_brass", el.lerp(wr, 0.86), wr - el, 0.49, 0.09, 14, 6)
		# spikes on the shoulder
		var spikes: Array = [[Vector3(sx * 0.6, 0.8, 0.0), 1.05], [Vector3(sx * 0.93, 0.3, 0.2), 0.85], [Vector3(sx * 0.25, 0.85, 0.45), 0.75]]
		for row: Array in spikes:
			var d := (row[0] as Vector3).normalized()
			k.cyl(&"rit_obsidian", sh + d * 0.85, sh + d * (0.85 + float(row[1])), 0.2, 0.01, 8, false)
			k.ring(&"rit_brass", sh + d * 0.98, d, 0.19, 0.035, 10, 5)
		# the hand lies open on the knee, a bowl of fire in the palm
		var palm := Vector3(sx * 3.05, 6.93, -31.62)
		k.tint = col
		k.tube(&"rit_idol", PackedVector3Array([wr, palm + Vector3(0, 0.05, -0.42)]), 0.44, 0.36, 10)
		k.ball(&"rit_idol", palm, Vector3(0.56, 0.19, 0.66), 12, 6)
		for f in 4:
			var fx := palm.x - 0.39 + 0.26 * float(f)
			var pts := Kit.smooth(PackedVector3Array([Vector3(fx, 6.95, -31.15), Vector3(fx, 6.98, -30.78), Vector3(fx, 7.32, -30.62), Vector3(fx, 7.62, -30.8)]), 4)
			k.tint = col
			k.tube(&"rit_idol", pts, 0.13, 0.1, 7)
			k.tint = Color(1, 1, 1)
			k.cyl(&"rit_obsidian", pts[pts.size() - 1], pts[pts.size() - 1] + Vector3(0, 0.3, -0.22), 0.1, 0.008, 6, false)
		var thumb := Kit.smooth(PackedVector3Array([palm + Vector3(sx * 0.42, 0.02, -0.15), palm + Vector3(sx * 0.76, 0.12, 0.08), palm + Vector3(sx * 0.8, 0.48, 0.2), palm + Vector3(sx * 0.64, 0.7, 0.2)]), 4)
		k.tint = col
		k.tube(&"rit_idol", thumb, 0.15, 0.11, 7)
		k.tint = Color(1, 1, 1)
		k.cyl(&"rit_obsidian", thumb[thumb.size() - 1], thumb[thumb.size() - 1] + Vector3(-sx * 0.2, 0.28, 0.0), 0.11, 0.008, 6, false)
		p.fire_bowl(Vector3(palm.x, 7.08, -31.58), 0.6, 1.5, 1.0, 3.4, 12.0)

# ---------------------------------------------------------------- head

func _head() -> void:
	for i in 3:
		var t := float(i) / 2.0
		k.tint = _col(0.8, 1.0)
		k.ball(&"rit_idol", Vector3(0, lerpf(10.95, 11.5, t), lerpf(-34.7, -34.25, t)), Vector3(0.4, 0.2, 0.4), 10, 6)
	k.tint = Color(0.5, 0.45, 0.45)
	k.cyl(&"rit_idol", Vector3(0, 10.75, -34.8), Vector3(0, 11.6, -34.15), 0.27, 0.27, 8, false)
	var keep := k.xf
	k.xf = Transform3D(Basis(Vector3.RIGHT, HEAD_TILT), HEAD)
	var bone_col := Color(0.92, 0.85, 0.8)
	k.tint = bone_col
	k.ball(&"rit_idol", Vector3(0, 0.3, -0.2), Vector3(1.12, 1.0, 1.3), 20, 11)
	# brow, bridge of the nose, cheekbones, upper jaw
	k.tube(&"rit_idol", Kit.smooth(PackedVector3Array([Vector3(-1.02, 0.26, 0.66), Vector3(-0.56, 0.54, 1.0), Vector3(0, 0.4, 1.1), Vector3(0.56, 0.54, 1.0), Vector3(1.02, 0.26, 0.66)]), 5), 0.17, 0.17, 8)
	k.cyl(&"rit_idol", Vector3(0, 0.38, 1.1), Vector3(0, -0.06, 1.2), 0.13, 0.1, 8, false)
	for sx: float in [-1.0, 1.0]:
		k.tube(&"rit_idol", Kit.smooth(PackedVector3Array([Vector3(sx * 1.04, 0.0, 0.42), Vector3(sx * 0.9, -0.2, 0.84), Vector3(sx * 0.46, -0.36, 1.06), Vector3(sx * 0.2, -0.3, 1.14)]), 4), 0.17, 0.12, 8)
	k.ball(&"rit_idol", Vector3(0, -0.6, 0.76), Vector3(0.62, 0.34, 0.5), 14, 7)
	# sockets and the nose are holes; a coal burns in each eye
	k.tint = Color(1, 1, 1)
	for sx: float in [-1.0, 1.0]:
		k.ball(&"rit_soot", Vector3(sx * 0.5, 0.1, 1.0), Vector3(0.36, 0.23, 0.13), 12, 7, Basis(Vector3.BACK, sx * 0.32))
		k.ball(&"rit_glow", Vector3(sx * 0.5, 0.08, 1.12), Vector3(0.06, 0.16, 0.04), 8, 6)
		k.ball(&"rit_soot", Vector3(sx * 0.085, -0.3, 1.13), Vector3(0.1, 0.2, 0.1), 8, 5, Basis(Vector3.BACK, -sx * 0.3))
		var eye: OmniLight3D = b.light(k.xf * Vector3(sx * 0.5, 0.05, 1.45), Color(1.0, 0.24, 0.08), 1.1, 6.5, false, false)
		b.eye_lights.append(eye)
	k.ball(&"rit_ember", Vector3(0, -1.05, 0.25), Vector3(0.34, 0.3, 0.3), 10, 6) # fire in the throat
	# teeth
	k.tint = Color(0.82, 0.76, 0.64)
	for j in range(-4, 5):
		var fang := absi(j) == 3
		var x := 0.125 * float(j)
		var z := 1.22 - 0.03 * float(j * j)
		k.cyl(&"rit_bone", Vector3(x, -0.82, z - 0.05), Vector3(x * 1.04, -1.5 if fang else -1.04, z + 0.02), 0.1 if fang else 0.06, 0.01, 7, false)
	# the jaw hangs open
	k.tint = bone_col
	var jaw := Kit.smooth(PackedVector3Array([Vector3(-0.86, -0.46, 0.02), Vector3(-0.82, -1.3, 0.22), Vector3(-0.46, -1.66, 0.84), Vector3(0, -1.76, 1.02), Vector3(0.46, -1.66, 0.84),
		Vector3(0.82, -1.3, 0.22), Vector3(0.86, -0.46, 0.02)]), 5)
	k.tube(&"rit_idol", jaw, 0.17, 0.17, 8)
	k.ball(&"rit_idol", Vector3(0, -1.82, 1.0), Vector3(0.3, 0.2, 0.2), 8, 5)
	k.tint = Color(0.82, 0.76, 0.64)
	for j in range(-3, 4):
		var fang := absi(j) == 3
		var x := 0.135 * float(j)
		var z := 1.02 - 0.035 * float(j * j)
		var y := -1.7 + 0.03 * float(absi(j))
		k.cyl(&"rit_bone", Vector3(x, y, z), Vector3(x, y + (0.52 if fang else 0.24), z + 0.03), 0.085 if fang else 0.055, 0.01, 7, false)
	# horns: ridged bone, tipped black
	for sx: float in [-1.0, 1.0]:
		var hp := Kit.smooth(PackedVector3Array([Vector3(sx * 0.9, 0.75, -0.25), Vector3(sx * 1.75, 1.05, -0.6), Vector3(sx * 2.45, 1.75, -0.55), Vector3(sx * 2.65, 2.5, -0.05), Vector3(sx * 2.3, 3.0, 0.75)]), 6)
		var cut := hp.size() - 5
		var lower := hp.slice(0, cut + 1)
		var upper := hp.slice(cut)
		var r_cut := lerpf(0.42, 0.03, float(cut) / float(hp.size() - 1))
		k.tint = Color(0.6, 0.5, 0.43)
		k.tube(&"rit_bone", lower, 0.42, r_cut, 10)
		k.tint = Color(1, 1, 1)
		k.tube(&"rit_obsidian", upper, r_cut, 0.012, 10)
		k.tint = Color(0.36, 0.28, 0.25)
		for j in range(2, cut, 2):
			var f := float(j) / float(hp.size() - 1)
			k.ring(&"rit_bone", hp[j], hp[j + 1] - hp[j - 1], lerpf(0.42, 0.03, f) + 0.012, 0.05 * (1.0 - f * 0.5), 10, 5)
		k.tint = Color(1, 1, 1)
		k.ring(&"rit_brass", hp[1], hp[2] - hp[0], 0.45, 0.075, 12, 6)
		# a lesser horn below each
		var sp := Kit.smooth(PackedVector3Array([Vector3(sx * 1.0, 0.1, -0.2), Vector3(sx * 1.55, -0.05, 0.1), Vector3(sx * 1.75, 0.2, 0.7)]), 4)
		k.tint = Color(0.6, 0.5, 0.43)
		k.tube(&"rit_bone", sp, 0.2, 0.012, 8)
	# crest of spines over the crown
	k.tint = Color(1, 1, 1)
	for i in 4:
		var a := -0.5 + 0.5 * float(i)
		var base := Vector3(0, 0.3 + cos(a) * 0.98, -0.2 + sin(a) * -1.26)
		k.cyl(&"rit_obsidian", base, base + Vector3(0, cos(a), -sin(a) - 0.25).normalized() * (0.55 - 0.07 * float(i)), 0.13, 0.008, 6, false)
	k.xf = keep
	k.tint = Color(1, 1, 1)

## Spiked iron halo on the wall behind the head, chained to the shoulders.
func _halo() -> void:
	var c := Vector3(0, 12.2, -35.25)
	k.ring(&"rit_iron", c, Vector3(0, 0, 1), 2.15, 0.1, 40, 6)
	k.ring(&"rit_iron", c, Vector3(0, 0, 1), 1.8, 0.055, 36, 5)
	for i in 16:
		var a := TAU * float(i) / 16.0
		var d := Vector3(sin(a), cos(a), 0)
		var tall := i % 2 == 0
		k.cyl(&"rit_iron", c + d * 1.8, c + d * 2.15, 0.04, 0.04, 5, false)
		k.cyl(&"rit_iron", c + d * 2.2, c + d * (2.2 + (0.75 if tall else 0.4)), 0.11 if tall else 0.08, 0.006, 6, false)
		k.ball(&"rit_brass", c + d * 2.15 + Vector3(0, 0, 0.1), Vector3(0.09, 0.09, 0.07), 6, 4)
	for sx: float in [-1.0, 1.0]:
		k.chain(c + Vector3(sx * 1.55, -1.5, 0), Vector3(sx * 3.1, 11.15, -34.9), 0.35, 0.13, &"rit_iron")

# ---------------------------------------------------------------- around it

func _obelisks() -> void:
	for sx: float in [-1.0, 1.0]:
		var base := Vector3(sx * 6.4, 0, -34.55)
		b.box(&"rit_stone", base + Vector3(0, 0.3, 0), Vector3(1.7, 0.6, 1.7), Basis.IDENTITY, 0.06, _col(0.6, 0.8))
		b.box(&"rit_rib", base + Vector3(0, 0.68, 0), Vector3(1.4, 0.16, 1.4), Basis.IDENTITY, 0.05, Color(0.8, 0.8, 0.8))
		p.frustum(&"rit_dark", base + Vector3(0, 0.76, 0), Vector2(0.55, 0.55), Vector2(0.32, 0.32), 8.2, Vector3.ZERO, Color(1.05, 1.0, 1.0))
		p.frustum(&"rit_brass", base + Vector3(0, 8.96, 0), Vector2(0.32, 0.32), Vector2(0.012, 0.012), 0.85, Vector3.ZERO, Color(1, 1, 1))
		b.rune_band(base + Vector3(0, 1.3, 0.55), Vector3.RIGHT, Vector3(0, 8.2, -0.23).normalized(), 0.5, 6.8, 11, 70.0 + sx * 3.0, "ObeliskRunesE" if sx > 0.0 else "ObeliskRunesW")
		b.solid_box(base + Vector3(0, 2.5, 0), Vector3(1.7, 5.0, 1.7))

func _offerings() -> void:
	# fat candles burnt down along the edge of the lap, skulls heaped behind them
	for i in 11:
		var x := -1.9 + 0.38 * float(i) + rng.randf_range(-0.08, 0.08)
		p.candle(Vector3(x, LAP_TOP, -32.08 - rng.randf() * 0.22), rng.randf_range(0.25, 0.7), rng.randf_range(0.06, 0.1), rng.randf() < 0.75)
	b.light(Vector3(0, LAP_TOP + 0.8, -31.9), Color(1.0, 0.4, 0.18), 1.4, 6.0)
	for i in 8:
		p.skull(Vector3(rng.randf_range(-1.7, 1.7), LAP_TOP + rng.randf_range(0.0, 0.12), rng.randf_range(-33.3, -32.6)), Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.3), rng.randf_range(-0.9, 0.9), rng.randf_range(-0.4, 0.4))), rng.randf_range(1.7, 2.6))
	for sx: float in [-1.0, 1.0]:
		p.candles(Vector3(sx * 1.74, 0, -30.5), 6, 0.28)
		p.bone_pile(Vector3(sx * 4.55, 0, -30.2), 0.9, 6, 12)
		p.candles(Vector3(sx * 4.45, 0, -31.1), 4, 0.3, false)

func _colliders() -> void:
	var zn: float = b.Z_N
	for sx: float in [-1.0, 1.0]:
		b.solid_box(Vector3(sx * 3.2, 2.9, (zn + SHIN_Z + 0.86) * 0.5), Vector3(2.4, 5.8, SHIN_Z + 0.86 - zn))
		b.solid_box(Vector3(sx * 3.0, 0.45, -30.2), Vector3(1.75, 0.9, 2.3))
		b.solid_box(Vector3(sx * 2.5, SEAT * 0.5, zn - 1.5), Vector3(1.0, SEAT, 3.6))
	b.solid_box(Vector3(0, SEAT * 0.5, zn - 3.1), Vector3(6.0, SEAT, 1.0))
	b.solid_box(Vector3(0, SEAT + 0.5, zn - 1.5), Vector3(6.0, 1.0, 3.6))
