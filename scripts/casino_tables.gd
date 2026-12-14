extends Node3D
## The Casino Car's two gaming tables (casino_car_1), placed as in the top-down reference: the curved blackjack table top-left
## (its straight dealer edge against the -x wall side, the arc opening toward the aisle) and the long roulette table in the middle
## toward the exit, its wheel at the exit end. Everything here is visual: cards, chip stacks, the spinning rotor and ball. The car
## script keeps the player's games and payouts; casino_crowd.gd drives the NPC rounds through the helpers below.
## Built under the parlor hall node, so casino_car_scale scales it with the room. All positions are in table-local metres.

const Kit := preload("res://scripts/pirate_kit.gd")
const M := preload("res://scripts/casino_materials.gd")
const Prints := preload("res://scripts/casino_prints.gd")
const Parlor := preload("res://scripts/casino_parlor.gd")

## Hall placement (plan).
const BJ_POS := Vector3(-4.25, 0.0, 5.5)
const RL_POS := Vector3(0.9, 0.0, -4.1)
## Blackjack geometry: half-disc felt of radius BJ_R, straight dealer edge on local z = 0, players toward +z.
const BJ_R := 1.75
const TOP_Y := 0.8
const BJ_SEATS := 7
const BJ_SEAT_R := 2.32
## Roulette geometry: long axis on local z, wheel at the -z end.
const RL_HALF := Vector2(1.2, 3.0)
const FELT_MIN := Vector2(-1.05, -1.3)
const FELT_SIZE := Vector2(2.1, 4.2)
const WHEEL_C := Vector3(0.25, TOP_Y, -2.15)
const ROTOR_R := 0.5
const TRACK_R := 0.64
const POCKET_R := 0.34
const CARD_SIZE := Vector2(0.075, 0.105)
## Roulette seat of the despairing gambler: his chair is its own node so it can be pushed back.
const DESPAIR_SEAT := 1
const CHIP_R := 0.021
const CHIP_H := 0.0038
const CHIP_COLS := [Color(0.72, 0.05, 0.06), Color(0.05, 0.42, 0.16), Color(0.05, 0.05, 0.06), Color(0.1, 0.22, 0.68), Color(0.48, 0.1, 0.58), Color(0.85, 0.66, 0.2)]

signal spin_finished(num: int)

var bj_root: Node3D
var rl_root: Node3D
var rotor: Node3D
var despair_chair: Node3D
var ball: MeshInstance3D
var prints: Prints
var sign_font: Font
var history: Array[int] = []
var spinning := false
var rotor_speed := 0.45
var _spin_t := 0.0
var _spin_len := 6.5
var _spin_num := 0
var _ball_theta := 0.0
var _ball_speed := 0.0
var _ball_r := TRACK_R
var _ball_drop_from := 0.0
var _hist_labels: Array[Label3D] = []
var _marker: Node3D
var _chip_mesh: ArrayMesh
var _card_mesh: QuadMesh
var _card_mat: ShaderMaterial
var _rng := RandomNumberGenerator.new()
var shoe_mouth := Vector3(0.92, TOP_Y + 0.09, 0.34)
var discard_pos := Vector3(-0.95, TOP_Y + 0.05, 0.24)
var lights: Array[Light3D] = []
var sign_lights: Array[Light3D] = []

func build(p: Prints, font: Font) -> void:
	prints = p
	sign_font = font
	_rng.seed = 90210
	M.register()
	_chip_mesh = _make_chip_mesh()
	_card_mesh = QuadMesh.new()
	_card_mesh.size = CARD_SIZE
	_card_mat = M.card_mat(null)
	prints.paint(Vector2i(1664, 720), prints.cards, func(t: Texture2D) -> void: _card_mat.set_shader_parameter("atlas", t))
	_build_blackjack()
	_build_roulette()

# ================================================================ blackjack

func bj_seat_angle(i: int) -> float:
	return deg_to_rad(-72.0 + 24.0 * i)

static func _dir(a: float) -> Vector3:
	return Vector3(sin(a), 0.0, cos(a))

## Seat i: {pos, yaw} in bj_root space (a seated model's root goes at pos, facing yaw).
func bj_seat(i: int) -> Dictionary:
	var a := bj_seat_angle(i)
	return {"pos": _dir(a) * BJ_SEAT_R, "yaw": a + PI}

func bj_bet_pos(i: int) -> Vector3:
	return _dir(bj_seat_angle(i)) * BJ_R * 0.76 + Vector3(0, TOP_Y + 0.004, 0)

func bj_bank_pos(i: int) -> Vector3:
	var a := bj_seat_angle(i)
	return _dir(a) * BJ_R * 0.9 + _dir(a + PI * 0.5) * 0.12 + Vector3(0, TOP_Y + 0.004, 0)

func bj_card_pos(i: int, k: int) -> Vector3:
	var a := bj_seat_angle(i)
	return _dir(a) * BJ_R * 0.6 + _dir(a + PI * 0.5) * (k * 0.028 - 0.02) + _dir(a) * (k * -0.012) + Vector3(0, TOP_Y + 0.003 + k * 0.0012, 0)

func bj_dealer_card_pos(k: int) -> Vector3:
	return Vector3(0.1 - k * 0.085, TOP_Y + 0.003 + k * 0.0012, 0.3)

func _build_blackjack() -> void:
	bj_root = Node3D.new()
	bj_root.name = "BlackjackTable"
	bj_root.position = BJ_POS
	bj_root.rotation.y = PI * 0.5
	add_child(bj_root)
	var k := Kit.new()
	var R := BJ_R
	var angs := []
	for i in BJ_SEATS:
		angs.append(bj_seat_angle(i))
	# felt (printed half disc)
	var felt := MeshInstance3D.new()
	felt.name = "Felt"
	felt.mesh = _half_disc(R, 48)
	felt.position.y = TOP_Y
	var fm := M.felt(null)
	felt.material_override = fm
	bj_root.add_child(felt)
	var use_bj := func(t: Texture2D) -> void:
		fm.set_shader_parameter("print_tex", t)
		fm.set_shader_parameter("has_print", 1.0)
	prints.paint(Vector2i(1024, 512), func(c: Control) -> void: prints.blackjack(c, angs), use_bj)
	# wooden rim round the arc, padded leather bumper on it, mahogany apron and a dark plinth
	var a0 := -PI * 0.5
	var a1 := PI * 0.5
	k.surf(M.WOOD, 40, 2, func(u: float, v: float) -> Vector3: return _dir(lerpf(a0, a1, u)) * lerpf(R - 0.01, R + 0.14, v) + Vector3(0, TOP_Y - 0.004, 0), Vector2(R * PI, 0.15))
	var bump := PackedVector3Array()
	for i in 41:
		bump.append(_dir(lerpf(a0 - 0.03, a1 + 0.03, i / 40.0)) * (R + 0.075) + Vector3(0, TOP_Y + 0.035, 0))
	k.tube(M.LEATHER_PLAIN, bump, 0.068, 0.068, 10)
	k.surf(M.WOOD, 40, 3, func(u: float, v: float) -> Vector3: return _dir(lerpf(a0, a1, u)) * (R + 0.14) + Vector3(0, lerpf(TOP_Y - 0.01, TOP_Y - 0.2, v), 0), Vector2(R * PI, 0.2), Vector3(0, 0.6, 0))
	k.surf(M.WOOD_DARK, 40, 2, func(u: float, v: float) -> Vector3: return _dir(lerpf(a0, a1, u)) * lerpf(R + 0.14, R - 0.25, v) + Vector3(0, TOP_Y - 0.2, 0), Vector2(R * PI, 0.4), Vector3(0, 5.0, 0))
	k.surf(M.WOOD_DARK, 40, 3, func(u: float, v: float) -> Vector3: return _dir(lerpf(a0, a1, u)) * (R - 0.25) + Vector3(0, lerpf(TOP_Y - 0.2, 0.06, v), 0), Vector2(R * PI, 0.6), Vector3(0, 0.4, 0))
	# brass footrail with posts, magenta neon kick strip at the base (wide view)
	var foot := PackedVector3Array()
	var glow := PackedVector3Array()
	for i in 33:
		var d := _dir(lerpf(a0 + 0.06, a1 - 0.06, i / 32.0))
		foot.append(d * (R - 0.02) + Vector3(0, 0.2, 0))
		glow.append(d * (R - 0.235) + Vector3(0, 0.035, 0))
	k.tube(M.BRASS, foot, 0.02, 0.02, 8)
	k.tube(M.NEON_MAGENTA, glow, 0.016, 0.016, 6)
	for i in 7:
		var d := _dir(lerpf(a0 + 0.06, a1 - 0.06, i / 6.0))
		k.cyl(M.BRASS, d * (R - 0.02) + Vector3(0, 0.2, 0), d * (R - 0.25) + Vector3(0, 0.25, 0), 0.012, 0.012, 6, false)
	# dealer's straight edge: rail, front panel, chip tray, shoe and discard holder
	k.box(M.WOOD, Vector3(0, TOP_Y - 0.01, -0.06), Vector3(2.0 * R + 0.28, 0.06, 0.12), Basis.IDENTITY, 0, 0.015)
	k.box(M.WOOD_DARK, Vector3(0, 0.42, -0.1), Vector3(2.0 * R + 0.2, 0.72, 0.05), Basis.IDENTITY, 0, 0.01)
	k.box(M.BRASS, Vector3(0, TOP_Y - 0.04, -0.125), Vector3(2.0 * R + 0.28, 0.025, 0.012), Basis.IDENTITY, 0, 0.004)
	k.box(M.BLACK, Vector3(0, TOP_Y - 0.005, 0.1), Vector3(0.76, 0.02, 0.17), Basis.IDENTITY, 0, 0.004)
	k.box(M.BRASS, Vector3(0, TOP_Y + 0.004, 0.19), Vector3(0.78, 0.012, 0.012), Basis.IDENTITY, 0, 0.003)
	k.box(M.BRASS, Vector3(0, TOP_Y + 0.004, 0.012), Vector3(0.78, 0.012, 0.012), Basis.IDENTITY, 0, 0.003)
	for e: float in [-1.0, 1.0]:
		k.box(M.BRASS, Vector3(e * 0.385, TOP_Y + 0.004, 0.1), Vector3(0.012, 0.012, 0.18), Basis.IDENTITY, 0, 0.003)
	for q in 8:
		var cs := stack(bj_root, Vector3(-0.315 + q * 0.09, TOP_Y - 0.003, 0.1), 14 + (q * 5) % 9, q, true)
		cs.name = "Tray%d" % q
	var shoe_b := Basis(Vector3.RIGHT, -0.18)
	k.box(M.BLACK, Vector3(0.92, TOP_Y + 0.055, 0.22), Vector3(0.14, 0.1, 0.26), shoe_b, 0, 0.012)
	k.box(M.PAPER, Vector3(0.92, TOP_Y + 0.07, 0.21), Vector3(0.1, 0.06, 0.22), shoe_b, 0, 0.002)
	k.box(M.ACRYLIC, Vector3(0.92, TOP_Y + 0.075, 0.34), Vector3(0.13, 0.08, 0.012), shoe_b, 0, 0.002)
	k.box(M.BRASS, Vector3(0.92, TOP_Y + 0.004, 0.22), Vector3(0.15, 0.01, 0.28), Basis.IDENTITY, 0, 0.003)
	k.box(M.ACRYLIC, discard_pos + Vector3(0, 0.02, 0), Vector3(0.1, 0.12, 0.13), Basis.IDENTITY, 0, 0.004)
	k.box(M.PAPER, discard_pos + Vector3(0, -0.01, 0), Vector3(0.08, 0.05, 0.11), Basis.IDENTITY, 0, 0.002)
	# placard
	k.box(M.BRASS, Vector3(-0.55, TOP_Y + 0.05, 0.08), Vector3(0.2, 0.1, 0.012), Basis(Vector3.RIGHT, -0.3), 0, 0.003)
	var pl := _label(bj_root, "MIN 1\nMAX 100", Vector3(-0.55, TOP_Y + 0.052, 0.088), Color(0.1, 0.05, 0.0), 26, 0.0016)
	pl.rotation.x = -0.3
	# stools (tub chairs) on the arc
	for i in BJ_SEATS:
		var s := bj_seat(i)
		Parlor.tub_chair(k, s["pos"], s["yaw"])
	k.commit(bj_root, true, "Blackjack")
	# collision: the half disc as one convex piece plus the stools
	var body := StaticBody3D.new()
	body.name = "BlackjackSolid"
	bj_root.add_child(body)
	var pts := PackedVector3Array()
	for i in 17:
		var d := _dir(lerpf(a0, a1, i / 16.0)) * (R + 0.16)
		pts.append(d)
		pts.append(d + Vector3(0, TOP_Y + 0.1, 0))
	for e: float in [-1.0, 1.0]:
		pts.append(Vector3(e * (R + 0.16), 0, -0.14))
		pts.append(Vector3(e * (R + 0.16), TOP_Y + 0.1, -0.14))
	var cvx := ConvexPolygonShape3D.new()
	cvx.points = pts
	var cs2 := CollisionShape3D.new()
	cs2.shape = cvx
	body.add_child(cs2)
	for i in BJ_SEATS:
		_cyl_shape(body, bj_seat(i)["pos"], 0.32, 0.85)
	_box_shape(body, Vector3(0, 0.9, -0.55), Vector3(0.6, 1.8, 0.45))
	# light over the felt and the hanging sign
	var sp := SpotLight3D.new()
	sp.position = Vector3(0, 3.2, 0.75)
	sp.rotation.x = -PI * 0.5
	sp.light_color = Color(1.0, 0.86, 0.66)
	sp.light_energy = 3.2
	sp.spot_range = 4.5
	sp.spot_angle = 44.0
	sp.spot_attenuation = 0.6
	sp.shadow_enabled = true
	sp.shadow_bias = 0.05
	bj_root.add_child(sp)
	lights.append(sp)
	_hanging_sign(bj_root, Vector3(0, 3.05, 0.85), 0.0, "BLACKJACK", M.NEON_CYAN, Color(0.35, 1.7, 2.0), 1.9)

## Half-disc felt mesh with UV (0..1) over the printed layout: u along local x, v out along +z.
func _half_disc(R: float, n: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var c := Vector3.ZERO
	for i in n:
		var aa := -PI * 0.5 + PI * i / n
		var bb := -PI * 0.5 + PI * (i + 1) / n
		var p1 := _dir(aa) * R
		var p2 := _dir(bb) * R
		for p: Vector3 in [c, p2, p1]:
			st.set_uv(Vector2((p.x + R) / (2.0 * R), p.z / R))
			st.add_vertex(p)
	st.generate_tangents()
	return st.commit()

# ================================================================ roulette

## Roulette seats: {pos, yaw} in rl_root space.
func rl_seats() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for z: float in [2.2, 1.0, -0.2]:
		out.append({"pos": Vector3(1.78, 0, z), "yaw": -PI * 0.5})
	for z: float in [2.2, 1.0]:
		out.append({"pos": Vector3(-1.78, 0, z), "yaw": PI * 0.5})
	for x: float in [-0.5, 0.5]:
		out.append({"pos": Vector3(x, 0, 3.58), "yaw": PI})
	return out

## Layout UV (casino_prints) -> rl_root space on the felt.
func rl_felt_pos(uv: Vector2) -> Vector3:
	return Vector3(FELT_MIN.x + uv.x * FELT_SIZE.x, TOP_Y + 0.006, FELT_MIN.y + uv.y * FELT_SIZE.y)

func rl_number_pos(n: int) -> Vector3:
	return rl_felt_pos(Prints.roulette_cell_uv(n))

func rl_colour_pos(red: bool) -> Vector3:
	return rl_felt_pos(Prints.roulette_colour_uv(red))

## Where a seat keeps its own chips on the rail.
func rl_bank_pos(seat: Dictionary) -> Vector3:
	var p: Vector3 = seat["pos"]
	var inward := Vector3(-signf(p.x), 0, 0) if absf(p.x) > 1.0 else Vector3(0, 0, -1)
	return Vector3(clampf(p.x, -1.0, 1.0), TOP_Y + 0.004, clampf(p.z, -1.2, 2.85)) + inward * 0.04 + Vector3(0.0 if absf(p.x) > 1.0 else 0.12, 0, 0.12 if absf(p.x) > 1.0 else 0.0)

func _build_roulette() -> void:
	rl_root = Node3D.new()
	rl_root.name = "RouletteTable"
	rl_root.position = RL_POS
	add_child(rl_root)
	var k := Kit.new()
	var hx := RL_HALF.x
	var hz := RL_HALF.y
	# cabinet, wooden top, padded rail, amber neon under the lip, brass kick plate
	k.box(M.WOOD_DARK, Vector3(0, 0.39, 0), Vector3(hx * 2.0 - 0.2, 0.74, hz * 2.0 - 0.2), Basis.IDENTITY, 2, 0.03)
	k.box(M.WOOD, Vector3(0, TOP_Y - 0.03, 0), Vector3(hx * 2.0 + 0.1, 0.06, hz * 2.0 + 0.1), Basis.IDENTITY, 2, 0.02)
	k.box(M.WOOD, Vector3(0, TOP_Y - 0.12, 0), Vector3(hx * 2.0 - 0.02, 0.14, hz * 2.0 - 0.02), Basis.IDENTITY, 2, 0.02)
	k.tube(M.LEATHER_PLAIN, Parlor.round_rect(Vector3(0, TOP_Y + 0.03, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), hx + 0.02, hz + 0.02, 0.3, 6), 0.06, 0.06, 10, true)
	k.tube(M.NEON_AMBER, Parlor.round_rect(Vector3(0, TOP_Y - 0.2, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), hx - 0.06, hz - 0.06, 0.2, 4), 0.016, 0.016, 6, true)
	k.tube(M.BRASS, Parlor.round_rect(Vector3(0, 0.06, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), hx - 0.08, hz - 0.08, 0.15, 4), 0.025, 0.025, 6, true)
	k.tube(M.NEON_MAGENTA, Parlor.round_rect(Vector3(0, 0.02, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), hx - 0.04, hz - 0.04, 0.15, 4), 0.012, 0.012, 6, true)
	# printed layout
	var felt := MeshInstance3D.new()
	felt.name = "Layout"
	var pm := PlaneMesh.new()
	pm.size = FELT_SIZE
	felt.mesh = pm
	felt.position = Vector3(FELT_MIN.x + FELT_SIZE.x * 0.5, TOP_Y + 0.002, FELT_MIN.y + FELT_SIZE.y * 0.5)
	var fm := M.felt(null)
	felt.material_override = fm
	rl_root.add_child(felt)
	var use_rl := func(t: Texture2D) -> void:
		fm.set_shader_parameter("print_tex", t)
		fm.set_shader_parameter("has_print", 1.0)
	prints.paint(Vector2i(1024, 2048), prints.roulette, use_rl)
	# felt round the wheel too (plain)
	var felt2 := MeshInstance3D.new()
	var pm2 := PlaneMesh.new()
	pm2.size = Vector2(FELT_SIZE.x, 1.62)
	felt2.mesh = pm2
	felt2.position = Vector3(0, TOP_Y + 0.001, -2.13)
	felt2.material_override = M.felt(null)
	rl_root.add_child(felt2)
	# wheel bowl: wooden outer, polished ball track, brass deflectors
	k.lathe(M.WOOD, WHEEL_C, PackedVector2Array([Vector2(0.0, -0.01), Vector2(0.75, -0.01), Vector2(0.77, 0.03), Vector2(0.77, 0.16), Vector2(0.735, 0.19), Vector2(0.7, 0.19)]), 40)
	k.lathe(M.WOOD_DARK, WHEEL_C, PackedVector2Array([Vector2(0.7, 0.19), Vector2(0.66, 0.16), Vector2(0.6, 0.12), Vector2(0.53, 0.09), Vector2(0.505, 0.075), Vector2(0.0, 0.075)]), 40)
	k.ring(M.BRASS, WHEEL_C + Vector3(0, 0.19, 0), Vector3.UP, 0.72, 0.012, 40, 5)
	for i in 8:
		var a := i * TAU / 8.0 + 0.2
		var d := Vector3(cos(a), 0, sin(a))
		k.box(M.BRASS, WHEEL_C + d * 0.58 + Vector3(0, 0.115, 0), Vector3(0.05, 0.012, 0.018), Basis(Vector3.UP, -a) * Basis(Vector3.FORWARD, 0.4), 0, 0.004)
	# croupier's chip rack and the history display
	k.box(M.WOOD_DARK, Vector3(-0.82, TOP_Y + 0.02, -0.55), Vector3(0.26, 0.04, 0.6), Basis.IDENTITY, 0, 0.01)
	for q in 6:
		stack(rl_root, Vector3(-0.88 + (q % 2) * 0.1, TOP_Y + 0.04, -0.75 + (q / 2) * 0.18), 18 + q * 3, q + 2, true)
	k.cyl(M.BRASS, Vector3(1.0, TOP_Y, -2.85), Vector3(1.0, TOP_Y + 0.6, -2.85), 0.02, 0.02, 8, true)
	k.box(M.BLACK, Vector3(1.0, TOP_Y + 0.78, -2.85), Vector3(0.06, 0.4, 0.26), Basis.IDENTITY, 0, 0.012)
	k.box(M.BRASS, Vector3(1.0, TOP_Y + 0.99, -2.85), Vector3(0.07, 0.025, 0.28), Basis.IDENTITY, 0, 0.005)
	for i in 6:
		var hl := _label(rl_root, "", Vector3(1.034, TOP_Y + 0.92 - i * 0.055, -2.85), Color(1, 1, 1), 40, 0.0011)
		hl.rotation.y = PI * 0.5
		_hist_labels.append(hl)
	# chairs
	var seats := rl_seats()
	for i in seats.size():
		if i == DESPAIR_SEAT:
			continue
		Parlor.tub_chair(k, seats[i]["pos"], seats[i]["yaw"])
	k.commit(rl_root, true, "Roulette")
	despair_chair = Node3D.new()
	despair_chair.name = "DespairChair"
	despair_chair.position = seats[DESPAIR_SEAT]["pos"]
	despair_chair.rotation.y = seats[DESPAIR_SEAT]["yaw"]
	rl_root.add_child(despair_chair)
	var ck := Kit.new()
	Parlor.tub_chair(ck, Vector3.ZERO, 0.0)
	ck.commit(despair_chair, true, "Chair")
	# rotor (spins), ball
	rotor = Node3D.new()
	rotor.name = "Rotor"
	rotor.position = WHEEL_C + Vector3(0, 0.08, 0)
	rl_root.add_child(rotor)
	var disc := MeshInstance3D.new()
	disc.mesh = _rotor_disc(ROTOR_R, 48)
	var wm := StandardMaterial3D.new()
	wm.roughness = 0.25
	wm.metallic_specular = 0.7
	disc.material_override = wm
	rotor.add_child(disc)
	prints.paint(Vector2i(1024, 1024), prints.wheel, func(t: Texture2D) -> void: wm.albedo_texture = t)
	var rk := Kit.new()
	rk.lathe(M.BRASS, Vector3(0, 0.004, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.07, 0.0), Vector2(0.055, 0.04), Vector2(0.016, 0.07), Vector2(0.014, 0.15), Vector2(0.026, 0.16), Vector2(0.0, 0.175)]), 16)
	for q in 4:
		var a := q * PI * 0.5 + PI * 0.25
		var d := Vector3(cos(a), 0, sin(a))
		rk.cyl(M.BRASS, Vector3(0, 0.13, 0), d * 0.13 + Vector3(0, 0.12, 0), 0.008, 0.008, 6, false)
		rk.ball(M.BRASS, d * 0.135 + Vector3(0, 0.12, 0), Vector3(0.018, 0.018, 0.018), 8, 5)
	var step := TAU / Prints.WHEEL_ORDER.size()
	for i in Prints.WHEEL_ORDER.size():
		var a := -PI * 0.5 + (i - 0.5) * step
		var d := Vector3(cos(a), 0, sin(a))
		rk.box(M.BRASS, d * 0.34 + Vector3(0, 0.012, 0), Vector3(0.1, 0.018, 0.004), Basis(Vector3.UP, -a), 0, 0.002)
	rk.ring(M.BRASS, Vector3(0, 0.01, 0), Vector3.UP, 0.39, 0.006, 48, 4)
	rk.ring(M.BRASS, Vector3(0, 0.01, 0), Vector3.UP, 0.29, 0.006, 40, 4)
	rk.commit(rotor, false, "Rotor")
	ball = MeshInstance3D.new()
	ball.name = "Ball"
	var bm := SphereMesh.new()
	bm.radius = 0.012
	bm.height = 0.024
	bm.radial_segments = 10
	bm.rings = 6
	ball.mesh = bm
	ball.material_override = M.get_mat(M.WHITE)
	rl_root.add_child(ball)
	_place_ball_on_track(1.0)
	# winning-number marker (dolly)
	_marker = Node3D.new()
	var mk := Kit.new()
	mk.lathe(M.ACRYLIC, Vector3.ZERO, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.03, 0.0), Vector2(0.03, 0.01), Vector2(0.012, 0.02), Vector2(0.012, 0.07), Vector2(0.02, 0.08), Vector2(0.0, 0.085)]), 12)
	mk.lathe(M.NEON_GOLD, Vector3(0, 0.085, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.016, 0.004), Vector2(0.0, 0.016)]), 8)
	mk.commit(_marker, false, "Dolly")
	_marker.visible = false
	rl_root.add_child(_marker)
	# collision
	var body := StaticBody3D.new()
	body.name = "RouletteSolid"
	rl_root.add_child(body)
	_box_shape(body, Vector3(0, 0.45, 0), Vector3(hx * 2.0 + 0.2, 0.9, hz * 2.0 + 0.2))
	for s in rl_seats():
		_cyl_shape(body, s["pos"], 0.32, 0.85)
	_box_shape(body, Vector3(1.0, 0.9, -2.85), Vector3(0.12, 1.8, 0.3))
	# lights + sign
	for z: float in [-1.6, 1.4]:
		var sp := SpotLight3D.new()
		sp.position = Vector3(0, 3.3, z)
		sp.rotation.x = -PI * 0.5
		sp.light_color = Color(1.0, 0.86, 0.66)
		sp.light_energy = 2.8
		sp.spot_range = 4.6
		sp.spot_angle = 42.0
		sp.spot_attenuation = 0.6
		sp.shadow_enabled = z < 0.0
		sp.shadow_bias = 0.05
		rl_root.add_child(sp)
		lights.append(sp)
	_hanging_sign(rl_root, Vector3(0, 3.25, 0.4), PI * 0.5, "ROULETTE", M.NEON_MAGENTA, Color(2.2, 0.5, 1.7), 1.9)
	_set_history_labels()

## Flat rotor disc with the printed pocket ring: UV x -> +X, UV y -> +Z (matches Prints.pocket_angle).
func _rotor_disc(R: float, n: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in n:
		var a := TAU * i / n
		var b := TAU * (i + 1) / n
		for p: Vector3 in [Vector3.ZERO, Vector3(cos(a), 0, sin(a)) * R, Vector3(cos(b), 0, sin(b)) * R]:
			st.set_uv(Vector2(p.x / (2.0 * R) + 0.5, p.z / (2.0 * R) + 0.5))
			st.add_vertex(p)
	st.generate_tangents()
	return st.commit()

# ================================================================ wheel motion

func _process(delta: float) -> void:
	if rotor == null:
		return
	rotor.rotation.y += rotor_speed * delta
	if not spinning:
		return
	_spin_t += delta
	var drop_at := _spin_len - 1.6
	if _spin_t < drop_at:
		_ball_speed = lerpf(_ball_speed, 2.6, delta * 0.55)
		_ball_theta -= _ball_speed * delta
		_ball_r = TRACK_R
		_place_ball(_ball_theta, _ball_r, 0.13)
		_ball_drop_from = _ball_theta
	elif _spin_t < _spin_len:
		var f := clampf((_spin_t - drop_at) / 1.6, 0.0, 1.0)
		var target := _pocket_theta(_spin_num)
		# take the short way round from where the ball left the track, rattle on the way in
		var diff := wrapf(target - _ball_drop_from, -PI, PI)
		if diff > 0.0:
			diff -= TAU
		var e := 1.0 - pow(1.0 - f, 3.0)
		_ball_theta = _ball_drop_from + diff * e
		_ball_r = lerpf(TRACK_R, POCKET_R, e)
		var hop := absf(sin(f * PI * 5.0)) * 0.018 * (1.0 - f)
		_place_ball(_ball_theta, _ball_r, lerpf(0.13, 0.095, e) + hop)
	else:
		spinning = false
		rotor_speed = 0.45
		_seat_ball(_spin_num)
		history.push_front(_spin_num)
		if history.size() > 6:
			history.resize(6)
		_set_history_labels()
		_marker.position = rl_number_pos(_spin_num)
		_marker.visible = true
		spin_finished.emit(_spin_num)

## Bowl-frame angle (atan2(z, x)) of pocket `num` right now.
func _pocket_theta(num: int) -> float:
	return Prints.pocket_angle(num) - rotor.rotation.y

func _place_ball(theta: float, r: float, y: float) -> void:
	if ball.get_parent() != rl_root:
		ball.reparent(rl_root, false)
	ball.position = WHEEL_C + Vector3(cos(theta) * r, y, sin(theta) * r)

func _place_ball_on_track(theta: float) -> void:
	_place_ball(theta, TRACK_R, 0.13)

func _seat_ball(num: int) -> void:
	var a := Prints.pocket_angle(num)
	ball.reparent(rotor, false)
	ball.position = Vector3(cos(a), 0, sin(a)) * POCKET_R + Vector3(0, 0.016, 0)

## Launches the ball; it lands on `num` after `dur` seconds and emits spin_finished.
func spin(num: int, dur: float = 6.5) -> void:
	_spin_num = num
	_spin_len = maxf(dur, 2.5)
	_spin_t = 0.0
	_ball_speed = 11.0
	_ball_theta = _rng.randf() * TAU
	rotor_speed = 1.6
	spinning = true
	_marker.visible = false
	var tw := create_tween()
	tw.tween_property(self, "rotor_speed", 0.7, _spin_len)

## A random pocket number of the given colour ("RED", "BLACK" or "" for any).
func random_number(colour: String = "") -> int:
	while true:
		var n := _rng.randi_range(0, 36)
		if colour == "" or (n != 0 and Prints.is_red(n) == (colour == "RED")):
			return n
	return 0

func _set_history_labels() -> void:
	for i in _hist_labels.size():
		var l := _hist_labels[i]
		if i < history.size():
			var n := history[i]
			l.text = str(n)
			l.modulate = Color(0.3, 1.6, 0.5) if n == 0 else (Color(2.0, 0.25, 0.2) if Prints.is_red(n) else Color(1.4, 1.4, 1.4))
			l.position.z = -2.85 + (0.06 if Prints.is_red(n) else -0.06)
		else:
			l.text = ""

# ================================================================ chips and cards

## A stack of chips as one MultiMesh (up to 40); `scatter` lays mixed colours, otherwise a single colour chosen by `colour`.
func stack(parent: Node3D, pos: Vector3, n: int, colour: int, single: bool = false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _chip_mesh
	mm.instance_count = 40
	var base: Color = CHIP_COLS[colour % CHIP_COLS.size()]
	for i in 40:
		var j := Vector3(_rng.randf_range(-0.0015, 0.0015), i * CHIP_H + CHIP_H * 0.5, _rng.randf_range(-0.0015, 0.0015))
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), j))
		var c: Color = base if single or _rng.randf() < 0.6 else CHIP_COLS[_rng.randi() % CHIP_COLS.size()]
		mm.set_instance_color(i, c)
	mm.visible_instance_count = clampi(n, 0, 40)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = M.chip_mat()
	mi.position = pos
	parent.add_child(mi)
	return mi

static func set_stack(mi: MultiMeshInstance3D, n: int) -> void:
	if is_instance_valid(mi):
		mi.multimesh.visible_instance_count = clampi(n, 0, 40)

static func stack_count(mi: MultiMeshInstance3D) -> int:
	return mi.multimesh.visible_instance_count if is_instance_valid(mi) else 0

## Slides a stack to `to` (same parent space) over `dur` seconds with a small lift.
func slide(mi: MultiMeshInstance3D, to: Vector3, dur: float = 0.5) -> Tween:
	var from := mi.position
	var move := func(f: float) -> void:
		if is_instance_valid(mi):
			mi.position = from.lerp(to, f) + Vector3(0, sin(f * PI) * 0.06, 0)
	var tw := create_tween()
	tw.tween_method(move, 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return tw

## Deals card `face` (0..51) from the shoe to `to` (bj_root space). Face down cards show their back.
func deal_card(face: int, to: Vector3, yaw: float, face_up: bool, delay: float = 0.0) -> MeshInstance3D:
	var c := MeshInstance3D.new()
	c.mesh = _card_mesh
	c.material_override = _card_mat
	c.set_instance_shader_parameter("face", face)
	c.position = shoe_mouth
	c.rotation = Vector3(PI * 0.5, 0.15, 0.0)
	c.visible = delay <= 0.0
	bj_root.add_child(c)
	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void: c.visible = true)
	var from := shoe_mouth
	var move := func(f: float) -> void:
		if is_instance_valid(c):
			c.position = from.lerp(to, f) + Vector3(0, sin(f * PI) * 0.05, 0)
	tw.tween_method(move, 0.0, 1.0, 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(c, "rotation", Vector3(-PI * 0.5 if face_up else PI * 0.5, yaw, 0.0), 0.38)
	return c

func flip_card(c: MeshInstance3D) -> void:
	if is_instance_valid(c):
		var tw := create_tween()
		tw.tween_property(c, "position:y", c.position.y + 0.05, 0.12)
		tw.parallel().tween_property(c, "rotation:x", -PI * 0.5, 0.25)
		tw.tween_property(c, "position:y", c.position.y, 0.12)

## Gathers cards into the discard holder and frees them.
func sweep_cards(cards: Array) -> void:
	var i := 0
	for c: MeshInstance3D in cards:
		if not is_instance_valid(c):
			continue
		var tw := create_tween()
		tw.tween_interval(i * 0.06)
		tw.tween_property(c, "position", discard_pos + Vector3(0, 0.04, 0), 0.4).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(c.queue_free)
		i += 1

## Chip mesh: UV2.x = 0 on the faces, 1 on the edge (chip.gdshader).
func _make_chip_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 18
	var h := CHIP_H * 0.5
	for i in n:
		var a := TAU * i / n
		var b := TAU * (i + 1) / n
		var pa := Vector3(cos(a), 0, sin(a)) * CHIP_R
		var pb := Vector3(cos(b), 0, sin(b)) * CHIP_R
		for side: float in [1.0, -1.0]:
			var y := Vector3(0, h * side, 0)
			_tri(st, [y, pa + y, pb + y], Vector3(0, side, 0), false)
		var na := Vector3(cos(a), 0, sin(a))
		var nb := Vector3(cos(b), 0, sin(b))
		var q := [pa + Vector3(0, h, 0), pb + Vector3(0, h, 0), pb - Vector3(0, h, 0), pa - Vector3(0, h, 0)]
		var qn := [na, nb, nb, na]
		var qu := [float(i) / n, float(i + 1) / n, float(i + 1) / n, float(i) / n]
		for tri: Array in [[0, 1, 2], [0, 2, 3]]:
			var pts: Array = [q[tri[0]], q[tri[1]], q[tri[2]]]
			var flip: bool = (pts[1] - pts[0]).cross(pts[2] - pts[0]).dot(na + nb) > 0.0
			var order: Array = [0, 2, 1] if flip else [0, 1, 2]
			for o: int in order:
				var idx: int = tri[o]
				st.set_normal(qn[idx])
				st.set_uv(Vector2(qu[idx], 0.5))
				st.set_uv2(Vector2(1, 0))
				st.add_vertex(q[idx])
	return st.commit()

func _tri(st: SurfaceTool, p: Array, n: Vector3, _edge: bool) -> void:
	var a: Vector3 = p[0]
	var b: Vector3 = p[1]
	var c: Vector3 = p[2]
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	for v: Vector3 in [a, b, c]:
		st.set_normal(n)
		st.set_uv(Vector2(v.x / (2.0 * CHIP_R) + 0.5, v.z / (2.0 * CHIP_R) + 0.5))
		st.set_uv2(Vector2(0, 0))
		st.add_vertex(v)

# ================================================================ helpers

func _label(parent: Node3D, text: String, pos: Vector3, col: Color, size: int, pixel: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.modulate = col
	l.font_size = size
	l.pixel_size = pixel
	l.outline_size = 0
	if sign_font != null:
		l.font = sign_font
	parent.add_child(l)
	return l

func _box_shape(body: Node3D, pos: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	body.add_child(cs)

func _cyl_shape(body: Node3D, pos: Vector3, r: float, h: float) -> void:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	cs.position = pos + Vector3(0, h * 0.5, 0)
	body.add_child(cs)

## Lightbox sign on chains: dark glass faces, brass frame, a neon border and glowing lettering on both faces.
func _hanging_sign(parent: Node3D, c: Vector3, yaw: float, text: String, neon: StringName, text_col: Color, w: float) -> void:
	var holder := Node3D.new()
	holder.position = c
	holder.rotation.y = yaw
	parent.add_child(holder)
	var k := Kit.new()
	var h := 0.5
	k.box(M.SIGN_GLASS, Vector3.ZERO, Vector3(w, h, 0.12), Basis.IDENTITY, 0, 0.02)
	k.box(M.BRASS, Vector3(0, h * 0.5 + 0.015, 0), Vector3(w + 0.06, 0.03, 0.14), Basis.IDENTITY, 0, 0.008)
	k.box(M.BRASS, Vector3(0, -h * 0.5 - 0.015, 0), Vector3(w + 0.06, 0.03, 0.14), Basis.IDENTITY, 0, 0.008)
	for e: float in [-1.0, 1.0]:
		k.box(M.BRASS, Vector3(e * (w * 0.5 + 0.015), 0, 0), Vector3(0.03, h + 0.06, 0.14), Basis.IDENTITY, 0, 0.008)
		k.tube(neon, Parlor.round_rect(Vector3(0, 0, e * 0.075), Vector3(1, 0, 0), Vector3(0, 1, 0), w * 0.5 - 0.06, h * 0.5 - 0.06, 0.08, 4), 0.012, 0.012, 5, true)
	# chains to the vault, straight up (the hall's up is the sign's up)
	var hall_pos := (parent.transform * c)
	var top_y := Parlor.WALL_TOP + Parlor.RISE * sqrt(maxf(1.0 - pow(hall_pos.x / Parlor.HW, 2.0), 0.0)) - 0.05
	for e: float in [-1.0, 1.0]:
		var a := Vector3(e * (w * 0.5 - 0.15), h * 0.5 + 0.03, 0)
		k.chain(a, a + Vector3(0, top_y - c.y - h * 0.5, 0), 0.0, 0.04, M.BRASS)
	k.commit(holder, false, "Sign")
	for e: float in [-1.0, 1.0]:
		var l := _label(holder, text, Vector3(0, 0, e * 0.064), text_col, 110, 0.0026)
		l.rotation.y = 0.0 if e > 0.0 else PI
	var sl := OmniLight3D.new()
	sl.light_color = M.NEON_COLORS[neon]
	sl.light_energy = 0.8
	sl.omni_range = 3.0
	holder.add_child(sl)
	sign_lights.append(sl)
