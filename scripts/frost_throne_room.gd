extends Node3D
## Throne hall of the LORD OF SNOW (frost_car_1), built in code from the two reference pictures (top-down plan and hall view):
## a widened train car with a ribbed barrel vault (frosted skylights between the ribs), tall arched side windows with frost-ferned
## glass (the snowy village still rolls past outside), an icicle fringe under the cornice, six ice-bound pillars, frost banners,
## a cracked-ice deck with the cyan / magenta summoning circle and lanes (throne_floor.gdshader), grated side aisles, a
## hazard-striped entry gate with crates, cryo tubes in the four corners, two ice chandeliers, snow drifts, and the raised
## three-step dais on the left wall with the crystalline ice throne (spiked crystal back, steel frame, cyan rune inlays).
## Everything is hand-placed geometry from the mesh kit (lost_city_meshes.gd) with the frosted PBR shaders of the Broken Car
## (broken_car_materials.gd) plus the hall's own shaders in assets/frost_throne. Looks and collisions only: no rules live here.
## The car sets the vars below, calls build(), then reads throne_xf / halberd_rest / descend_to / obstacles for the boss and
## his guard, and drives set_awake() when he wakes.

const Kit := preload("res://scripts/lost_city_meshes.gd")
const Mats := preload("res://scripts/broken_car_materials.gd")
const Look := preload("res://scripts/frozen_look.gd")
const DIR := "res://assets/frost_throne/"

const CYAN := Color(0.25, 0.95, 1.0)
const MAGENTA := Color(1.0, 0.22, 0.85)
## Arch ribs of the vault (z). The pillars stand under 6.4, -3.3 and -18.1; the throne bay is -7.9 .. -13.1.
const RIBS := [15.2, 10.8, 6.4, 1.55, -3.3, -7.9, -13.1, -18.1, -22.7]
const PILLAR_Z := [6.4, -3.3, -18.1]
## Entry gate between the vestibule (player start) and the hall.
const GATE_Z := 12.6
const GATE_HALF := 3.2
const WALL_T := 0.5
const DOOR_W := 3.8
const DOOR_H := 3.9
const ARCH_N := 18
const HALF_N := 9
## Vault segments (of ARCH_N) that are frosted skylights, on each side.
const SKY_J := [4, 5, 12, 13]

var half_width: float = 8.0
var z_min: float = -27.7
var z_max: float = 17.6
## Middle of the exit bulkhead wall; the doors sit in its opening.
var exit_z: float = -23.8
var wall_h: float = 5.0
var vault_rise: float = 3.4
## Where the Lord of Snow's feet rest on the throne platform (he faces +x, out of the left wall).
var throne_pos: Vector3 = Vector3(-6.0, 0.9, -10.5)
## Lord of Snow model_scale: the throne is sized to his seated pose (measured at 4.2 m).
var throne_scale: float = 4.2
var rune_center: Vector2 = Vector2(1.2, -10.5)
var rune_radius: float = 4.6
var pillar_x: float = 5.8

## Round things for enemies to walk around: [Vector2 centre, radius].
var obstacles: Array = []
var floor_mat: ShaderMaterial
var throne_xf: Transform3D
var halberd_rest: Transform3D
var descend_to: Vector3

var _m: Kit
var _mats: Dictionary = {}
var _rune_light: OmniLight3D
var _throne_light: OmniLight3D
var _chandelier_lights: Array[OmniLight3D] = []
var _awake: float = 0.0
var _time: float = 0.0
var _icicles: Array = [] # [Vector3 top, length]

# ---------------------------------------------------------------- build

func build() -> void:
	var u := throne_scale / 4.2
	throne_xf = Transform3D(Basis(Vector3.UP, PI * 0.5), throne_pos)
	# Halberd planted beside his right hand (Mixamo right is -x), leaning in towards the throne.
	halberd_rest = throne_xf * Transform3D(Basis(Vector3(0, 0, 1), -0.07), Vector3(-1.45 * u, 0.0, 0.35 * u))
	descend_to = Vector3(-2.3, 0.0, throne_pos.z)
	_mats = _materials()
	_m = Kit.new(31)
	_floor()
	_side_wall(1.0)
	_side_wall(-1.0)
	_vault()
	_end_walls()
	_partition()
	_gate()
	for z: float in PILLAR_Z:
		_pillar(pillar_x, z)
		_pillar(-pillar_x, z)
	_dais()
	_throne(u)
	_railings()
	for c: Vector2 in [Vector2(-6.6, 10.4), Vector2(6.6, 10.4), Vector2(-6.6, -21.4), Vector2(6.6, -21.4)]:
		_cryo_tube(c.x, c.y)
	_chandelier(Vector3(rune_center.x, 0.0, rune_center.y))
	_chandelier(Vector3(0.0, 0.0, 3.0))
	_props()
	_drifts()
	_icicle_fringe()
	_banners()
	_commit()
	_collisions()
	_environment()
	_snowfall()
	set_awake(0.0)

func _materials() -> Dictionary:
	var d := {}
	d["hull"] = Mats.frosted("paint", {"scale": 0.5, "rust_amount": 0.05, "pen_amount": 0.5, "snow": 0.55, "frost": 0.38, "streaks": 0.3, "metal": 0.45})
	d["beam"] = Mats.frosted("paint", {"scale": 0.6, "rust_amount": 0.08, "pen_amount": 0.55, "snow": 0.7, "frost": 0.3, "metal": 0.55})
	d["frame"] = Mats.frosted("paint", {"scale": 0.7, "rust_amount": 0.06, "pen_amount": 0.45, "snow": 0.35, "frost": 0.3, "metal": 0.6})
	d["stone"] = Mats.frosted("concrete", {"scale": 0.45, "rust_amount": 0.0, "pen_amount": 0.6, "snow": 0.45, "frost": 0.35, "metal": 0.0})
	d["wood"] = Mats.frosted("wood", {"scale": 0.7, "rust_amount": 0.0, "pen_amount": 0.5, "snow": 0.7, "frost": 0.3, "metal": 0.0})
	d["cloth"] = Mats.frosted("concrete", {"scale": 0.9, "rust_amount": 0.0, "pen_amount": 0.35, "snow": 0.35, "frost": 0.2, "metal": 0.0, "normal_strength": 0.5})
	d["grate"] = Mats.shader("slots", {"tex_a": Mats.tex("paint_a"), "rust_a": Mats.tex("rust_a"), "grime": Mats.tex("grime")})
	d["glass"] = Mats.shader("glass", {"grime": Mats.tex("grime")})
	d["snow"] = Mats.snow()
	d["ice"] = Mats.ice({"glow": 0.12})
	d["iceglow"] = Mats.ice({"glow": 0.75})
	d["glow_c"] = Mats.glow(CYAN, 2.4)
	d["glow_m"] = Mats.glow(MAGENTA, 2.2)
	d["glow_w"] = Mats.glow(Color(0.85, 0.95, 1.0), 2.0)
	var dark := StandardMaterial3D.new()
	dark.vertex_color_use_as_albedo = true
	dark.roughness = 0.55
	dark.metallic = 0.6
	d["dark"] = dark
	var rubber := StandardMaterial3D.new()
	rubber.vertex_color_use_as_albedo = true
	rubber.roughness = 0.7
	d["rubber"] = rubber
	var hz := ShaderMaterial.new()
	hz.shader = load(DIR + "hazard.gdshader")
	hz.set_shader_parameter("grime", Mats.tex("grime"))
	d["hazard"] = hz
	return d

## Opaque geometry casts shadows from both sides (the vault and walls are single sheets), ice and lights do not, glass is apart.
func _commit() -> void:
	for a: String in ["hall", "fx", "glass", "window_glass"]: # window panes apart (ThroneWindowGlass) so the blizzard cutscene can shatter them
		var mi := MeshInstance3D.new()
		mi.name = "Throne" + a.capitalize()
		mi.mesh = _m.commit(a, _mats)
		match a:
			"hall":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
			_:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

# ---------------------------------------------------------------- small helpers

func _use(area_name: String, mat: String, c: Color = Color.WHITE) -> void:
	_m.area(area_name)
	_m.use(mat, c)

## Quad turned so its front faces `toward`.
func _q(a: Vector3, b: Vector3, c: Vector3, d: Vector3, toward: Vector3) -> void:
	if (c - a).cross(d - b).dot(toward) < 0.0:
		_m.quad(a, d, c, b)
	else:
		_m.quad(a, b, c, d)

## Point of the vault cross-section: t = 0 at the +x springing, 1 at the -x springing.
func _arch(t: float) -> Vector2:
	var th := PI * t
	return Vector2(half_width * cos(th), wall_h + vault_rise * sin(th))

func _arch_y(x: float) -> float:
	var f := clampf(x / half_width, -1.0, 1.0)
	return wall_h + vault_rise * sqrt(maxf(1.0 - f * f, 0.0))

## Hexagonal ice spike from `base` along `dir`.
func _spike(base: Vector3, dir: Vector3, h: float, r: float, mat: String = "iceglow") -> void:
	_use("fx", mat)
	var up := dir.normalized()
	var side := up.cross(Vector3(0.3, 0.1, 0.9)).normalized()
	var b := Basis(side, up, side.cross(up)).orthonormalized()
	_m.push(Transform3D(b, base))
	_m.lathe(PackedVector2Array([Vector2(r * 0.75, -0.05), Vector2(r, h * 0.2), Vector2(r * 0.7, h * 0.68), Vector2(0.0, h)]), 6)
	_m.pop()

func _crystals(base: Vector3, size: float, seed_v: int, mat: String = "iceglow") -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	_spike(base, Vector3.UP, size, size * 0.17, mat)
	for k in rng.randi_range(3, 5):
		var a := TAU * float(k) / 4.0 + rng.randf_range(-0.5, 0.5)
		var lean := rng.randf_range(0.35, 0.85)
		var dir := Vector3(cos(a) * sin(lean), cos(lean), sin(a) * sin(lean))
		var h := size * rng.randf_range(0.4, 0.75)
		_spike(base + Vector3(cos(a), 0.0, sin(a)) * size * 0.08, dir, h, h * 0.18, mat)

## Soft snow mound centred on `pos` (sx / sz radii, sy height).
func _drift(pos: Vector3, sx: float, sy: float, sz: float, yaw: float = 0.0) -> void:
	_use("hall", "snow")
	_m.push(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sx, sy, sz)), pos))
	_m.lathe(PackedVector2Array([Vector2(1.0, -0.05), Vector2(0.92, 0.12), Vector2(0.7, 0.45), Vector2(0.38, 0.82), Vector2(0.0, 1.0)]), 14, true)
	_m.pop()

func _icicle(top: Vector3, length: float) -> void:
	_icicles.append([top, length])

## Crate of frosted planks in a steel frame, snow on the lid.
func _crate(pos: Vector3, size: Vector3, yaw: float) -> void:
	_m.push(Transform3D(Basis(Vector3.UP, yaw), pos))
	var h := size * 0.5
	_use("hall", "wood", Color(0.85, 0.82, 0.78))
	_m.box(Vector3(0.0, h.y, 0.0), size - Vector3(0.04, 0.04, 0.04), 0.02)
	_use("hall", "frame", Color(0.45, 0.52, 0.6))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_m.box(Vector3(sx * (h.x - 0.04), h.y, sz * (h.z - 0.04)), Vector3(0.1, size.y + 0.02, 0.1), 0.015)
		_m.box(Vector3(sx * (h.x - 0.04), 0.05, 0.0), Vector3(0.1, 0.1, size.z), 0.015)
		_m.box(Vector3(sx * (h.x - 0.04), size.y - 0.05, 0.0), Vector3(0.1, 0.1, size.z), 0.015)
		_m.box(Vector3(0.0, 0.05, sx * (h.z - 0.04)), Vector3(size.x, 0.1, 0.1), 0.015)
		_m.box(Vector3(0.0, size.y - 0.05, sx * (h.z - 0.04)), Vector3(size.x, 0.1, 0.1), 0.015)
	_use("hall", "snow")
	_m.push(Transform3D(Basis.from_scale(Vector3(h.x * 0.95, 0.12, h.z * 0.95)), Vector3(0.0, size.y, 0.0)))
	_m.lathe(PackedVector2Array([Vector2(1.0, 0.0), Vector2(0.8, 0.5), Vector2(0.0, 1.0)]), 10, true)
	_m.pop()
	_m.pop()

# ---------------------------------------------------------------- floor

func _floor() -> void:
	var hw := half_width
	var pm := PlaneMesh.new()
	pm.size = Vector2(hw * 2.0, z_max - z_min)
	floor_mat = ShaderMaterial.new()
	floor_mat.shader = load(DIR + "throne_floor.gdshader")
	floor_mat.set_shader_parameter("grime", Mats.tex("grime"))
	floor_mat.set_shader_parameter("rune_center", rune_center)
	floor_mat.set_shader_parameter("rune_radius", rune_radius)
	floor_mat.set_shader_parameter("lane_length", GATE_Z - 0.6 - rune_center.y - rune_radius)
	floor_mat.set_shader_parameter("lane_length_back", rune_center.y - (exit_z + 0.9) - rune_radius)
	floor_mat.set_shader_parameter("side_seal", 4.9)
	var mi := MeshInstance3D.new()
	mi.name = "IceDeck"
	mi.mesh = pm
	mi.material_override = floor_mat
	mi.position = Vector3(0.0, 0.0, (z_max + z_min) * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# Grated side aisles (the throne dais breaks the left one), the vestibule and the exit gangway.
	var ax := hw - 0.16
	_grate(Vector2(ax - 1.1, ax), 9.2, -4.9)
	_grate(Vector2(ax - 1.1, ax), -16.1, -20.4)
	_grate(Vector2(-ax, -ax + 1.1), 9.2, -4.9, true)
	_grate(Vector2(-ax, -ax + 1.1), -16.1, -20.4, true)
	_grate(Vector2(-ax, ax), z_max - 0.16, GATE_Z + 0.2)
	_grate(Vector2(-ax, ax), exit_z - 0.35, z_min + 0.16)
	# Hazard band across the gate.
	_use("hall", "hazard")
	_m.box(Vector3(0.0, 0.01, GATE_Z - 0.32), Vector3(GATE_HALF * 2.0, 0.02, 0.42))
	_m.box(Vector3(0.0, 0.01, exit_z + 0.75), Vector3(DOOR_W + 0.6, 0.02, 0.42))

## Steel grating over a dark pit with a cyan conduit, framed by angle iron. x = (left, right), z from z0 down to z1.
func _grate(x: Vector2, z0: float, z1: float, conduit_left: bool = false) -> void:
	var y := 0.05
	_use("hall", "dark", Color(0.06, 0.08, 0.1))
	_q(Vector3(x.x, 0.012, z0), Vector3(x.y, 0.012, z0), Vector3(x.y, 0.012, z1), Vector3(x.x, 0.012, z1), Vector3.UP)
	_use("hall", "grate", Color(0.72, 0.8, 0.88))
	_q(Vector3(x.x, y, z0), Vector3(x.y, y, z0), Vector3(x.y, y, z1), Vector3(x.x, y, z1), Vector3.UP)
	_use("hall", "frame", Color(0.42, 0.5, 0.58))
	var zc := (z0 + z1) * 0.5
	var lz := absf(z0 - z1)
	_m.box(Vector3(x.x, y * 0.5, zc), Vector3(0.08, y + 0.02, lz))
	_m.box(Vector3(x.y, y * 0.5, zc), Vector3(0.08, y + 0.02, lz))
	_m.box(Vector3((x.x + x.y) * 0.5, y * 0.5, z0), Vector3(absf(x.y - x.x), y + 0.02, 0.08))
	_m.box(Vector3((x.x + x.y) * 0.5, y * 0.5, z1), Vector3(absf(x.y - x.x), y + 0.02, 0.08))
	if absf(x.y - x.x) < 2.0:
		_use("fx", "glow_c")
		var cx := lerpf(x.x, x.y, 0.3 if conduit_left else 0.7)
		_m.box(Vector3(cx, 0.03, zc), Vector3(0.04, 0.02, lz - 0.3))

# ---------------------------------------------------------------- walls

func _side_wall(s: float) -> void:
	var hw := half_width
	var xi := s * hw
	var inward := Vector3(-s, 0.0, 0.0)
	var edges: Array[float] = [z_max]
	for z: float in RIBS:
		edges.append(z)
	edges.append(z_min)
	_use("hall", "hull", Color(0.62, 0.72, 0.84))
	for i in edges.size() - 1:
		var za: float = edges[i]
		var zb: float = edges[i + 1]
		var zc := (za + zb) * 0.5
		var has_window := i >= 2 and i <= RIBS.size() - 1 and zc > exit_z + 1.0
		if not has_window:
			_wall_quad(xi, za, zb, 0.0, wall_h, inward)
			continue
		var great := s < 0.0 and absf(zc - throne_pos.z) < 1.0
		var r := 1.8 if great else 1.3
		var ys := 1.15 if great else 1.25
		var yc := wall_h - 0.5 - r
		_window(s, zc, za, zb, r, ys, yc)
	# Base board, chair rail, cornice and the neon strips the car always had.
	var zm := (z_max + z_min) * 0.5
	var ln := z_max - z_min
	_use("hall", "frame", Color(0.4, 0.48, 0.58))
	_m.box(Vector3(s * (hw - 0.08), 0.15, zm), Vector3(0.16, 0.3, ln))
	_m.box(Vector3(s * (hw - 0.04), 1.02, zm), Vector3(0.08, 0.08, ln), 0.02)
	_use("hall", "beam", Color(0.55, 0.64, 0.76))
	_m.box(Vector3(s * (hw - 0.18), wall_h - 0.13, zm), Vector3(0.36, 0.26, ln), 0.04)
	_m.box(Vector3(s * (hw - 0.1), wall_h - 0.34, zm), Vector3(0.2, 0.16, ln), 0.03)
	_use("fx", "glow_c")
	_m.box(Vector3(s * (hw - 0.165), 0.33, zm), Vector3(0.02, 0.035, ln))
	_use("fx", "glow_m")
	_m.box(Vector3(s * (hw - 0.205), wall_h - 0.44, zm), Vector3(0.02, 0.03, ln))
	# Pilasters under every rib, with a corbel and a cyan rune slot.
	for z: float in RIBS:
		_use("hall", "frame", Color(0.5, 0.6, 0.72))
		_m.box(Vector3(s * (hw - 0.15), wall_h * 0.5, z), Vector3(0.3, wall_h, 0.62), 0.03)
		_m.box(Vector3(s * (hw - 0.32), wall_h - 0.5, z), Vector3(0.34, 0.42, 0.72), 0.04)
		_m.box(Vector3(s * (hw - 0.2), 0.3, z), Vector3(0.42, 0.6, 0.74), 0.03)
		_use("fx", "glow_c")
		_m.box(Vector3(s * (hw - 0.305), 2.4, z), Vector3(0.012, 1.1, 0.07))
		_m.box(Vector3(s * (hw - 0.305), 2.4, z), Vector3(0.012, 0.07, 0.34))

func _wall_quad(x: float, za: float, zb: float, y0: float, y1: float, inward: Vector3) -> void:
	if absf(za - zb) < 0.001 or y1 - y0 < 0.001:
		return
	_q(Vector3(x, y0, za), Vector3(x, y0, zb), Vector3(x, y1, zb), Vector3(x, y1, za), inward)

## Tall arched window in a side wall bay: piers, sill wall, the spandrel over the arch, deep frosted reveals, steel frame with a
## mullion and transom, frost-ferned glass, snow on the sill and icicles under the arch.
func _window(s: float, zc: float, za: float, zb: float, r: float, ys: float, yc: float) -> void:
	var hw := half_width
	var xi := s * hw
	var xo := s * (hw + WALL_T)
	var inward := Vector3(-s, 0.0, 0.0)
	_use("hall", "hull", Color(0.62, 0.72, 0.84))
	_wall_quad(xi, za, zc + r, 0.0, wall_h, inward)
	_wall_quad(xi, zc - r, zb, 0.0, wall_h, inward)
	_wall_quad(xi, zc + r, zc - r, 0.0, ys, inward)
	var outline := PackedVector2Array() # (z, y), going round the opening
	outline.append(Vector2(zc - r, ys))
	outline.append(Vector2(zc + r, ys))
	for k in HALF_N + 1:
		var a := PI * float(k) / float(HALF_N)
		outline.append(Vector2(zc + r * cos(a), yc + r * sin(a)))
	for k in HALF_N:
		var p := outline[2 + k]
		var q := outline[3 + k]
		_q(Vector3(xi, p.y, p.x), Vector3(xi, q.y, q.x), Vector3(xi, wall_h, q.x), Vector3(xi, wall_h, p.x), inward)
	# Reveals, frosted steel.
	var mid := Vector2(zc, (ys + yc) * 0.5)
	_use("hall", "frame", Color(0.56, 0.66, 0.78))
	var n := outline.size()
	for k in n:
		var p := outline[k]
		var q := outline[(k + 1) % n]
		var e := (p + q) * 0.5
		var toward := Vector3(0.0, mid.y - e.y, mid.x - e.x)
		_q(Vector3(xi, p.y, p.x), Vector3(xo, p.y, p.x), Vector3(xo, q.y, q.x), Vector3(xi, q.y, q.x), toward)
	# Frame tube round the inner edge, mullion and transom in the glass plane.
	var ring := PackedVector3Array()
	for k in n + 1:
		var p := outline[k % n]
		ring.append(Vector3(s * (hw + 0.035), p.y, p.x))
	_use("hall", "frame", Color(0.38, 0.45, 0.54))
	_m.tube(ring, 0.065, 0.065, 6, false)
	var xg := s * (hw + WALL_T * 0.55)
	_m.beam(Vector3(xg, ys, zc), Vector3(xg, yc + r, zc), 0.07, 0.09, 0.01)
	_m.beam(Vector3(xg, yc, zc - r), Vector3(xg, yc, zc + r), 0.07, 0.09, 0.01)
	_m.beam(Vector3(xg, ys + (yc - ys) * 0.5, zc - r), Vector3(xg, ys + (yc - ys) * 0.5, zc + r), 0.05, 0.06, 0.01)
	# Glass: a fan from the middle, frost thick at the rim (vertex red = clear).
	_use("window_glass", "glass")
	var cpt := Vector3(xg + s * 0.01, (ys + yc + r) * 0.5, zc)
	var c_mid := Color(1.0, 1.0, 1.0, 1.0)
	var c_rim := Color(0.0, 1.0, 1.0, 1.0)
	for k in n:
		var p := outline[k]
		var q := outline[(k + 1) % n]
		var pa := Vector3(cpt.x, p.y, p.x)
		var pb := Vector3(cpt.x, q.y, q.x)
		_m.quad_c(cpt, pa, pb, pb, c_mid, c_rim, c_rim, c_rim, Vector2(0.5, 0.5), Vector2(0, 0), Vector2(1, 0), Vector2(1, 0))
	# Snow on the sill and icicles under the arch.
	_use("hall", "snow")
	_m.push(Transform3D(Basis.from_scale(Vector3(WALL_T * 0.5, 0.1, r * 0.95)), Vector3(s * (hw + WALL_T * 0.45), ys, zc)))
	_m.lathe(PackedVector2Array([Vector2(1.0, 0.0), Vector2(0.85, 0.6), Vector2(0.0, 1.0)]), 10, true)
	_m.pop()
	for k in 7:
		var a := PI * (0.15 + 0.7 * float(k) / 6.0)
		_icicle(Vector3(s * (hw + 0.05), yc + r * sin(a) - 0.02, zc + r * cos(a) * 0.95), 0.12 + 0.3 * sin(a) * randf_range(0.6, 1.0))

# ---------------------------------------------------------------- vault

func _vault() -> void:
	var edges: Array[float] = [z_max]
	for z: float in RIBS:
		edges.append(z)
	edges.append(z_min)
	var pts: Array[Vector2] = []
	for j in ARCH_N + 1:
		pts.append(_arch(float(j) / ARCH_N))
	for i in edges.size() - 1:
		var za: float = edges[i]
		var zb: float = edges[i + 1]
		var skylit := i >= 1 and i <= RIBS.size() - 1 and (za + zb) * 0.5 > exit_z
		for j in ARCH_N:
			var p := pts[j]
			var q := pts[j + 1]
			var toward := Vector3(-(p.x + q.x) * 0.5, wall_h + 0.5 - (p.y + q.y) * 0.5, 0.0)
			_use("hall", "hull", Color(0.58, 0.68, 0.8))
			if skylit and j in SKY_J:
				var a := za - 0.5
				var b := zb + 0.5
				_q(Vector3(p.x, p.y, za), Vector3(q.x, q.y, za), Vector3(q.x, q.y, a), Vector3(p.x, p.y, a), toward)
				_q(Vector3(p.x, p.y, b), Vector3(q.x, q.y, b), Vector3(q.x, q.y, zb), Vector3(p.x, p.y, zb), toward)
				_skylight(j, a, b)
			else:
				_q(Vector3(p.x, p.y, za), Vector3(q.x, q.y, za), Vector3(q.x, q.y, zb), Vector3(p.x, p.y, zb), toward)
	# Arch ribs, keystones and icicles.
	for z: float in RIBS:
		for j in ARCH_N:
			var a3 := _inset(pts[j], 0.15, z)
			var b3 := _inset(pts[j + 1], 0.15, z)
			_use("hall", "beam", Color(0.5, 0.6, 0.72))
			_m.beam(a3, b3, 0.46, 0.3, 0.03)
			if j > 1 and j < ARCH_N - 2 and randf() < 0.55:
				_icicle(_inset(pts[j], 0.3, z + randf_range(-0.15, 0.15)), randf_range(0.25, 0.9))
		_use("hall", "frame", Color(0.62, 0.7, 0.8))
		var top := _inset(_arch(0.5), 0.32, z)
		_m.box(top, Vector3(0.5, 0.42, 0.66), 0.05)
		_use("fx", "glow_c")
		_m.box(top - Vector3(0.0, 0.22, 0.0), Vector3(0.22, 0.02, 0.3))
	# Purlins along the car: crown and the skylight edges.
	for t: float in [0.5, 4.0 / ARCH_N, 6.0 / ARCH_N, 12.0 / ARCH_N, 14.0 / ARCH_N]:
		var p := _arch(t)
		_use("hall", "frame", Color(0.48, 0.56, 0.66))
		_m.beam(_inset(p, 0.1, z_max), _inset(p, 0.1, z_min), 0.24, 0.2, 0.02)
		for k in 22:
			if randf() < 0.5:
				_icicle(_inset(p, 0.2, randf_range(z_min + 1.0, z_max - 1.0)), randf_range(0.2, 0.6))
	_use("fx", "glow_c")
	_m.box(_inset(_arch(0.5), 0.205, (z_max + z_min) * 0.5), Vector3(0.05, 0.02, z_max - z_min - 0.4))

## Point on the vault moved in towards the car's axis by `d`.
func _inset(p: Vector2, d: float, z: float) -> Vector3:
	var n := Vector2(p.x / half_width, (p.y - wall_h) / vault_rise).normalized()
	return Vector3(p.x - n.x * d, p.y - n.y * d, z)

func _skylight(j: int, za: float, zb: float) -> void:
	var t0 := float(j) / ARCH_N
	var t1 := float(j + 1) / ARCH_N
	_use("glass", "glass")
	var grid: Array = []
	for iu in 3:
		var row: Array[Vector3] = []
		var pp := _arch(lerpf(t0, t1, float(iu) * 0.5))
		for iv in 3:
			row.append(Vector3(pp.x, pp.y, lerpf(za, zb, float(iv) * 0.5)))
		grid.append(row)
	for iu in 2:
		for iv in 2:
			var cols: Array[Color] = []
			for q: Vector2i in [Vector2i(iu, iv), Vector2i(iu + 1, iv), Vector2i(iu + 1, iv + 1), Vector2i(iu, iv + 1)]:
				cols.append(Color(1.0 if q == Vector2i(1, 1) else 0.0, 1.0, 1.0, 1.0))
			_m.quad_c(grid[iu][iv], grid[iu + 1][iv], grid[iu + 1][iv + 1], grid[iu][iv + 1], cols[0], cols[1], cols[2], cols[3], Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
	_use("hall", "frame", Color(0.4, 0.47, 0.56))
	var p0 := _arch(t0)
	var p1 := _arch(t1)
	var pm := _arch((t0 + t1) * 0.5)
	_m.beam(_inset(p0, 0.04, za), _inset(p1, 0.04, za), 0.1, 0.1, 0.01)
	_m.beam(_inset(p0, 0.04, zb), _inset(p1, 0.04, zb), 0.1, 0.1, 0.01)
	_m.beam(_inset(pm, 0.04, za), _inset(pm, 0.04, zb), 0.07, 0.08, 0.01)

# ---------------------------------------------------------------- ends

func _section(z0: float, thick: float, x0: float, x1: float, y_low: float) -> void:
	# Slice of the car's cross-section between x0 and x1 above y_low, extruded `thick` along +z from z0.
	var o := PackedVector2Array()
	o.append(Vector2(x0, y_low))
	o.append(Vector2(x1, y_low))
	o.append(Vector2(x1, _arch_y(x1) if absf(x1) < half_width else wall_h))
	for j in ARCH_N + 1:
		var p := _arch(float(j) / ARCH_N)
		if p.x < x1 - 0.01 and p.x > x0 + 0.01:
			o.append(p)
	o.append(Vector2(x0, _arch_y(x0) if absf(x0) < half_width else wall_h))
	_m.push(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, z0)))
	_m.prism(o, 0.0, thick)
	_m.pop()

func _end_walls() -> void:
	var hw := half_width
	_use("hall", "hull", Color(0.58, 0.68, 0.8))
	_section(z_max, 0.3, -hw, hw, 0.0)
	_section(z_min - 0.3, 0.3, -hw, hw, 0.0)
	# The door Space Nomad came in by (sealed behind them) and the far door of the gangway.
	for e: Array in [[z_max, -1.0], [z_min, 1.0]]:
		var z: float = e[0]
		var f: float = e[1]
		_use("hall", "frame", Color(0.34, 0.4, 0.48))
		_m.box(Vector3(0.0, 1.55, z + f * 0.06), Vector3(2.4, 3.1, 0.12), 0.02)
		_use("hall", "hazard")
		for sx: float in [-1.0, 1.0]:
			_m.box(Vector3(sx * 1.38, 1.65, z + f * 0.12), Vector3(0.36, 3.3, 0.24), 0.02)
		_m.box(Vector3(0.0, 3.42, z + f * 0.12), Vector3(3.12, 0.3, 0.24), 0.02)
		_use("hall", "dark", Color(0.12, 0.15, 0.18))
		_m.box(Vector3(0.0, 1.55, z + f * 0.13), Vector3(0.05, 3.0, 0.04))
		_use("fx", "glow_c" if f < 0.0 else "glow_m")
		_m.box(Vector3(0.0, 2.25, z + f * 0.125), Vector3(1.4, 0.16, 0.02))
		_m.box(Vector3(0.0, 3.85, z + f * 0.1), Vector3(0.5, 0.12, 0.08))

## Exit bulkhead wall across the car with the door opening (the car adds the sliding doors, labels and trigger).
func _partition() -> void:
	var hw := half_width
	var dw := DOOR_W * 0.5
	var z0 := exit_z - 0.3
	_use("hall", "hull", Color(0.54, 0.62, 0.74))
	_section(z0, 0.6, -hw, -dw, 0.0)
	_section(z0, 0.6, dw, hw, 0.0)
	_section(z0, 0.6, -dw, dw, DOOR_H)
	var zf := exit_z + 0.3
	_use("hall", "frame", Color(0.4, 0.48, 0.58))
	for sx: float in [-1.0, 1.0]:
		_m.box(Vector3(sx * (dw + 0.32), (DOOR_H + 0.4) * 0.5, zf + 0.16), Vector3(0.6, DOOR_H + 0.4, 0.32), 0.04)
		_m.box(Vector3(sx * (dw + 0.32), 0.22, zf + 0.22), Vector3(0.78, 0.44, 0.44), 0.04)
		# Pipes up the bulkhead.
		_use("hall", "dark", Color(0.3, 0.36, 0.42))
		_m.tube(PackedVector3Array([Vector3(sx * (dw + 1.2), 0.0, zf + 0.1), Vector3(sx * (dw + 1.2), 4.9, zf + 0.1), Vector3(sx * (dw + 2.0), 5.6, zf + 0.1)]), 0.09, 0.09, 8, false)
		_m.tube(PackedVector3Array([Vector3(sx * (dw + 1.45), 0.0, zf + 0.1), Vector3(sx * (dw + 1.45), 4.7, zf + 0.1), Vector3(sx * (dw + 2.3), 5.5, zf + 0.1)]), 0.06, 0.06, 8, false)
		_use("hall", "frame", Color(0.4, 0.48, 0.58))
		_use("hall", "hazard")
		_m.box(Vector3(sx * (dw + 0.06), DOOR_H * 0.5, exit_z + 0.32), Vector3(0.12, DOOR_H, 0.08))
	_use("hall", "frame", Color(0.4, 0.48, 0.58))
	_m.box(Vector3(0.0, DOOR_H + 0.4, zf + 0.16), Vector3(DOOR_W + 1.24, 0.6, 0.32), 0.04)
	_use("fx", "glow_m")
	_m.box(Vector3(0.0, DOOR_H + 0.12, zf + 0.33), Vector3(DOOR_W, 0.04, 0.02))
	for k in 9:
		_icicle(Vector3(randf_range(-dw - 0.5, dw + 0.5), DOOR_H + 0.1, zf + 0.25), randf_range(0.15, 0.55))

# ---------------------------------------------------------------- entry gate

func _gate() -> void:
	var hw := half_width
	for s: float in [-1.0, 1.0]:
		var x0 := s * GATE_HALF
		var x1 := s * hw
		_use("hall", "hull", Color(0.56, 0.66, 0.78))
		_m.box(Vector3((x0 + x1) * 0.5, 1.5, GATE_Z), Vector3(hw - GATE_HALF, 3.0, 0.3), 0.03)
		_use("hall", "frame", Color(0.42, 0.5, 0.6))
		_m.box(Vector3((x0 + x1) * 0.5, 3.06, GATE_Z), Vector3(hw - GATE_HALF + 0.1, 0.14, 0.42), 0.03)
		for k in 3:
			var xr := lerpf(x0, x1, 0.25 + 0.25 * float(k))
			_m.box(Vector3(xr, 1.5, GATE_Z), Vector3(0.12, 2.9, 0.4), 0.02)
		_use("hall", "hazard")
		_m.box(Vector3(x0 + s * 0.15, 1.6, GATE_Z), Vector3(0.36, 3.2, 0.46), 0.03)
		_use("fx", "glow_c")
		_m.box(Vector3((x0 + x1) * 0.5, 2.85, GATE_Z - 0.16), Vector3(hw - GATE_HALF - 0.4, 0.04, 0.02))
		for k in 6:
			_icicle(Vector3(lerpf(x0, x1, randf()), 2.98, GATE_Z + randf_range(-0.18, 0.18)), randf_range(0.12, 0.4))
	# Gantry over the gate.
	_use("hall", "beam", Color(0.48, 0.57, 0.68))
	_m.box(Vector3(0.0, 4.35, GATE_Z), Vector3(hw * 2.0 - 0.4, 0.34, 0.4), 0.04)
	_use("fx", "glow_m")
	_m.box(Vector3(0.0, 4.15, GATE_Z - 0.21), Vector3(hw * 2.0 - 1.0, 0.03, 0.02))
	for k in 16:
		_icicle(Vector3(randf_range(-hw + 0.6, hw - 0.6), 4.17, GATE_Z + randf_range(-0.15, 0.15)), randf_range(0.2, 0.75))
	# Crates and cargo in the vestibule.
	_crate(Vector3(-6.4, 0.05, 16.3), Vector3(1.4, 1.1, 1.2), 0.1)
	_crate(Vector3(-6.5, 1.15, 16.25), Vector3(1.0, 0.8, 0.9), -0.25)
	_crate(Vector3(-4.9, 0.05, 16.6), Vector3(1.1, 0.9, 1.0), 0.4)
	_crate(Vector3(6.3, 0.05, 16.1), Vector3(1.5, 1.2, 1.3), -0.12)
	_crate(Vector3(6.6, 0.05, 14.4), Vector3(0.9, 0.8, 0.9), 0.55)
	_crate(Vector3(5.6, 0.05, -25.8), Vector3(1.2, 1.0, 1.1), 0.3)
	_crate(Vector3(-6.2, 0.05, -26.0), Vector3(1.3, 1.1, 1.0), -0.2)

# ---------------------------------------------------------------- pillars

func _pillar(x: float, z: float) -> void:
	var s := signf(x)
	_use("hall", "frame", Color(0.6, 0.7, 0.82))
	_m.push(Transform3D(Basis(Vector3.UP, PI / 8.0), Vector3(x, 0.0, z)))
	_m.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.9, 0.0), Vector2(0.9, 0.36), Vector2(0.82, 0.44), Vector2(0.0, 0.44)]), 8)
	_m.pop()
	_m.push(Transform3D(Basis.IDENTITY, Vector3(x, 0.0, z)))
	_m.lathe(PackedVector2Array([Vector2(0.7, 0.44), Vector2(0.72, 0.52), Vector2(0.62, 0.6), Vector2(0.52, 0.66)]), 18, true)
	_m.lathe(PackedVector2Array([Vector2(0.52, 0.66), Vector2(0.49, 2.4), Vector2(0.46, 4.15)]), 18, true)
	_m.lathe(PackedVector2Array([Vector2(0.46, 4.15), Vector2(0.56, 4.3), Vector2(0.72, 4.52), Vector2(0.86, 4.7), Vector2(0.0, 4.72)]), 18, true)
	_m.box(Vector3(0.0, 4.82, 0.0), Vector3(1.85, 0.2, 1.85), 0.04)
	# Strut from the capital up to the vault rib, so the pillar carries the roof.
	var rib_y := _arch_y(x) - 0.5
	_m.lathe(PackedVector2Array([Vector2(0.42, 4.92), Vector2(0.3, 5.1), Vector2(0.28, rib_y - 0.35), Vector2(0.42, rib_y - 0.1), Vector2(0.5, rib_y)]), 12, true)
	_m.pop()
	_use("hall", "beam", Color(0.5, 0.6, 0.72))
	_m.beam(Vector3(x + s * 0.8, 4.82, z), Vector3(s * (half_width - 0.35), 4.82, z), 0.36, 0.32, 0.03)
	_use("fx", "glow_c")
	_m.cyl(Vector3(x, 1.0, z), 0.505, 0.05, 18)
	_m.cyl(Vector3(x, 3.6, z), 0.478, 0.05, 18)
	# Ice that has grown up the shaft, crystals round the base and on the capital, snow heaped at the foot.
	_use("fx", "ice")
	var rng := RandomNumberGenerator.new()
	rng.seed = int(x * 13.0 + z * 7.0)
	_m.push(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(x, 0.0, z)))
	_m.lathe(PackedVector2Array([Vector2(0.6, 0.55), Vector2(0.64, 0.9), Vector2(0.6, 1.5), Vector2(0.55, 2.05), Vector2(0.5, 2.3)]), 7)
	_m.pop()
	for k in 3:
		var a := rng.randf() * TAU
		_crystals(Vector3(x + cos(a) * 0.85, 0.3, z + sin(a) * 0.85), rng.randf_range(0.45, 0.8), rng.randi())
	_crystals(Vector3(x - s * 0.55, 4.9, z + rng.randf_range(-0.4, 0.4)), 0.5, rng.randi())
	for k in 5:
		var a := TAU * float(k) / 5.0 + rng.randf()
		_icicle(Vector3(x + cos(a) * 0.8, 4.7, z + sin(a) * 0.8), rng.randf_range(0.2, 0.55))
	_drift(Vector3(x, 0.0, z), 1.25, 0.28, 1.15, rng.randf() * TAU)
	obstacles.append([Vector2(x, z), 0.95])

# ---------------------------------------------------------------- dais and throne

func _dais() -> void:
	var hw := half_width
	var tz := throne_pos.z
	# [front x, half length along z, top]
	var tiers := [[-3.3, 4.1, 0.3], [-3.9, 3.5, 0.6], [-4.5, 2.9, 0.9]]
	for t: Array in tiers:
		var fx: float = t[0]
		var hz: float = t[1]
		var top: float = t[2]
		_use("hall", "stone", Color(0.6, 0.68, 0.78))
		_m.box_mm(Vector3(-hw + 0.1, 0.0, tz - hz), Vector3(fx, top, tz + hz), 0.03)
		_use("fx", "ice")
		_m.box(Vector3(fx - 0.04, top + 0.015, tz), Vector3(0.12, 0.07, hz * 2.0 + 0.04), 0.02)
		for e: float in [-1.0, 1.0]:
			_m.box(Vector3((fx - hw) * 0.5, top + 0.015, tz + e * (hz - 0.04)), Vector3(hw + fx, 0.07, 0.12), 0.02)
		_use("fx", "glow_c")
		_m.box(Vector3(fx + 0.004, top - 0.1, tz), Vector3(0.01, 0.025, hz * 2.0 - 0.3))
		# Navy runner over the tread and riser.
		_use("hall", "cloth", Color(0.18, 0.26, 0.42))
		_m.box(Vector3(fx - 0.3, top + 0.012, tz), Vector3(0.62, 0.025, 1.7))
		_m.box(Vector3(fx + 0.012, top - 0.15, tz), Vector3(0.025, 0.3, 1.7))
		_use("hall", "frame", Color(0.75, 0.8, 0.86))
		for e: float in [-1.0, 1.0]:
			_m.box(Vector3(fx - 0.3, top + 0.02, tz + e * 0.86), Vector3(0.62, 0.03, 0.05))
		_drift(Vector3(fx - 0.35, top, tz + hz - 0.45), 0.5, 0.12, 0.45)
		_drift(Vector3(fx - 0.5, top, tz - hz + 0.4), 0.6, 0.1, 0.4)
	obstacles.append([Vector2(-6.4, tz - 2.2), 3.0])
	obstacles.append([Vector2(-6.4, tz + 2.2), 3.0])

## The crystalline ice throne in the boss's frame (u = his scale against 4.2 m): ice seat on a steel plinth, armrests with crystal
## finials, a tall ice back with a cyan sigil and a fan of glowing crystal spikes.
func _throne(u: float) -> void:
	_m.push(Transform3D(throne_xf.basis.scaled(Vector3.ONE * u), throne_xf.origin))
	_use("hall", "frame", Color(0.42, 0.5, 0.6))
	_m.box(Vector3(0.0, 0.12, -0.15), Vector3(2.6, 0.24, 2.0), 0.04)
	_use("fx", "ice")
	_m.box(Vector3(0.0, 0.58, -0.02), Vector3(1.95, 0.72, 1.5), 0.06)
	_use("hall", "frame", Color(0.55, 0.62, 0.72))
	_m.box(Vector3(0.0, 0.98, -0.02), Vector3(2.02, 0.1, 1.54), 0.03)
	_use("hall", "cloth", Color(0.16, 0.23, 0.4))
	_m.box(Vector3(0.0, 1.05, -0.08), Vector3(1.6, 0.06, 1.3), 0.025)
	for sx: float in [-1.0, 1.0]:
		_use("fx", "ice")
		_m.box(Vector3(sx * 1.04, 0.76, -0.05), Vector3(0.34, 1.4, 1.45), 0.05)
		_use("hall", "frame", Color(0.55, 0.62, 0.72))
		_m.box(Vector3(sx * 1.04, 1.5, -0.02), Vector3(0.44, 0.09, 1.58), 0.03)
		_m.box(Vector3(sx * 1.04, 0.36, 0.72), Vector3(0.44, 0.72, 0.08), 0.02)
	_use("fx", "ice")
	_m.box(Vector3(0.0, 2.4, -0.84), Vector3(2.1, 2.8, 0.3), 0.06)
	_use("hall", "frame", Color(0.45, 0.52, 0.62))
	_m.box(Vector3(0.0, 2.4, -1.02), Vector3(2.3, 3.0, 0.08), 0.02)
	for sx: float in [-1.0, 1.0]:
		_m.box(Vector3(sx * 1.08, 2.4, -0.84), Vector3(0.1, 2.85, 0.36), 0.02)
	_use("fx", "glow_c")
	for sx: float in [-1.0, 1.0]:
		_m.box(Vector3(sx * 0.82, 2.25, -0.68), Vector3(0.025, 2.1, 0.01))
	var dia := [Vector3(0.0, 3.55, -0.68), Vector3(0.32, 3.1, -0.68), Vector3(0.0, 2.65, -0.68), Vector3(-0.32, 3.1, -0.68)]
	for k in 4:
		_m.beam(dia[k], dia[(k + 1) % 4], 0.035, 0.012)
	_use("fx", "glow_m")
	_m.box(Vector3(0.0, 3.1, -0.68), Vector3(0.1, 0.1, 0.012))
	_m.pop()
	for sx: float in [-1.0, 1.0]:
		_spike(throne_xf * (Vector3(sx * 1.04, 1.54, 0.62) * u), throne_xf.basis * Vector3(sx * 0.15, 1.0, 0.25), 0.55 * u, 0.09 * u)
		_spike(throne_xf * (Vector3(sx * 1.04, 1.54, -0.6) * u), throne_xf.basis * Vector3(sx * 0.3, 1.0, -0.2), 0.4 * u, 0.07 * u)
	# Crystal fan rising behind the back.
	var spikes := [[0.0, 3.6, 2.6, 0.38, 0.0], [0.55, 3.4, 2.0, 0.28, 0.14], [-0.55, 3.4, 2.0, 0.28, -0.14], [1.0, 3.0, 1.55, 0.24, 0.3], [-1.0, 3.0, 1.55, 0.24, -0.3], [1.35, 2.3, 1.15, 0.2, 0.5], [-1.35, 2.3, 1.15, 0.2, -0.5], [0.3, 3.2, 1.3, 0.16, 0.25], [-0.3, 3.2, 1.3, 0.16, -0.25]]
	for q: Array in spikes:
		var base := Vector3(float(q[0]), float(q[1]), -0.95) * u
		var dir := Vector3(sin(float(q[4])), cos(float(q[4])), -0.12)
		_spike(throne_xf * base, throne_xf.basis * dir, float(q[2]) * u, float(q[3]) * u)
	for k in 7:
		var a := lerpf(-1.1, 1.1, float(k) / 6.0)
		_spike(throne_xf * (Vector3(sin(a) * 1.0, 1.2 + cos(a) * 0.8, -1.05) * u), throne_xf.basis * Vector3(sin(a) * 1.3, 0.6, -0.7), randf_range(0.5, 0.9) * u, 0.12 * u, "ice")
	Look.mist(self, throne_xf * Vector3(0.0, 0.2, 0.6), 1.6 * u, 16)

func _railings() -> void:
	var hw := half_width
	for e: float in [-1.0, 1.0]:
		var z := throne_pos.z + e * 2.75
		var x0 := -hw + 0.4
		var x1 := -4.75
		var y := 0.9
		_use("hall", "frame", Color(0.5, 0.58, 0.68))
		for k in 4:
			var x := lerpf(x0, x1, float(k) / 3.0)
			_m.cyl(Vector3(x, y, z), 0.05, 0.95, 8)
			_m.lathe(PackedVector2Array([Vector2(0.0, y + 0.95), Vector2(0.07, y + 0.98), Vector2(0.0, y + 1.06)]), 8)
		_m.tube(PackedVector3Array([Vector3(x0, y + 0.92, z), Vector3(x1, y + 0.92, z)]), 0.04, 0.04, 8, true)
		_m.tube(PackedVector3Array([Vector3(x0, y + 0.45, z), Vector3(x1, y + 0.45, z)]), 0.025, 0.025, 6, true)
		for k in 8:
			_icicle(Vector3(randf_range(x0, x1), y + 0.88, z), randf_range(0.1, 0.35))

# ---------------------------------------------------------------- cryo tubes, chandeliers, banners

func _cryo_tube(x: float, z: float) -> void:
	_m.push(Transform3D(Basis.IDENTITY, Vector3(x, 0.0, z)))
	_use("hall", "frame", Color(0.44, 0.52, 0.62))
	_m.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.86, 0.0), Vector2(0.86, 0.3), Vector2(0.74, 0.42), Vector2(0.66, 0.5), Vector2(0.0, 0.5)]), 16)
	_m.lathe(PackedVector2Array([Vector2(0.0, 2.6), Vector2(0.68, 2.6), Vector2(0.78, 2.72), Vector2(0.78, 2.92), Vector2(0.5, 3.1), Vector2(0.0, 3.12)]), 16)
	for k in 4:
		var a := TAU * float(k) / 4.0 + PI * 0.25
		_m.box(Vector3(cos(a) * 0.66, 1.55, sin(a) * 0.66), Vector3(0.08, 2.15, 0.08), 0.01)
	_use("fx", "glow_c")
	_m.cyl(Vector3(0.0, 0.5, 0.0), 0.64, 0.04, 16)
	_m.cyl(Vector3(0.0, 2.56, 0.0), 0.64, 0.04, 16)
	_use("fx", "iceglow")
	_m.lathe(PackedVector2Array([Vector2(0.0, 0.52), Vector2(0.5, 0.52), Vector2(0.5, 1.75), Vector2(0.38, 1.82), Vector2(0.0, 1.86)]), 12)
	_m.pop()
	_crystals(Vector3(x, 1.8, z), 0.55, int(x * 5.0 + z))
	_use("glass", "glass", Color(0.55, 1.0, 1.0, 1.0))
	_m.push(Transform3D(Basis.IDENTITY, Vector3(x, 0.0, z)))
	_m.lathe(PackedVector2Array([Vector2(0.6, 0.5), Vector2(0.6, 2.6)]), 18, true)
	_m.pop()
	# Pipes up into the vault.
	var s := signf(x)
	_use("hall", "dark", Color(0.3, 0.36, 0.42))
	_m.tube(PackedVector3Array([Vector3(x, 3.05, z), Vector3(x, 4.2, z), Vector3(x + s * 0.6, 4.6, z), Vector3(s * (half_width - 0.2), 4.6, z)]), 0.09, 0.09, 8, false)
	_drift(Vector3(x, 0.0, z), 1.1, 0.22, 1.1)
	obstacles.append([Vector2(x, z), 0.95])
	var l := OmniLight3D.new()
	l.light_color = Color(0.45, 0.9, 1.0)
	l.light_energy = 1.1
	l.omni_range = 4.5
	l.position = Vector3(x - s * 0.9, 1.5, z)
	add_child(l)

func _chandelier(at: Vector3) -> void:
	var y := wall_h + 1.25
	var c := Vector3(at.x, y, at.z)
	var crown := Vector3(at.x, _arch_y(at.x) - 0.1, at.z)
	var ring := PackedVector3Array()
	for k in 25:
		var a := TAU * float(k) / 24.0
		ring.append(c + Vector3(cos(a) * 1.25, 0.0, sin(a) * 1.25))
	_use("hall", "frame", Color(0.62, 0.68, 0.76))
	_m.tube(ring, 0.06, 0.06, 6, false)
	var inner := PackedVector3Array()
	for k in 17:
		var a := TAU * float(k) / 16.0
		inner.append(c + Vector3(cos(a) * 0.6, 0.45, sin(a) * 0.6))
	_m.tube(inner, 0.04, 0.04, 6, false)
	for k in 6:
		var a := TAU * float(k) / 6.0
		var p := c + Vector3(cos(a) * 1.25, 0.0, sin(a) * 1.25)
		_m.tube(PackedVector3Array([p, c + Vector3(cos(a) * 0.6, 0.45, sin(a) * 0.6), c + Vector3(0.0, 0.9, 0.0)]), 0.03, 0.03, 5, false)
		_m.cable(c + Vector3(cos(a) * 0.6, 0.45, sin(a) * 0.6), crown, 0.05, 0.02, 8, Color(0.3, 0.34, 0.4))
	for k in 12:
		var a := TAU * (float(k) + 0.5) / 12.0
		var p := c + Vector3(cos(a) * 1.25, 0.06, sin(a) * 1.25)
		_use("hall", "frame", Color(0.62, 0.68, 0.76))
		_m.cyl(p, 0.06, 0.08, 6)
		_use("fx", "glow_w")
		_m.push(Transform3D(Basis.IDENTITY, p + Vector3(0.0, 0.08, 0.0)))
		_m.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.04, 0.05), Vector2(0.0, 0.18)]), 6)
		_m.pop()
		_spike(p - Vector3(0.0, 0.02, 0.0), Vector3.DOWN, randf_range(0.35, 0.75), 0.05)
	_spike(c + Vector3(0.0, 0.1, 0.0), Vector3.DOWN, 1.3, 0.2)
	for k in 5:
		var a := TAU * float(k) / 5.0
		_spike(c + Vector3(cos(a) * 0.3, 0.1, sin(a) * 0.3), Vector3(cos(a) * 0.35, -1.0, sin(a) * 0.35), 0.8, 0.12)
	var l := OmniLight3D.new()
	l.light_color = Color(0.75, 0.92, 1.0)
	l.light_energy = 1.5
	l.omni_range = 11.0
	l.position = c - Vector3(0.0, 0.6, 0.0)
	add_child(l)
	_chandelier_lights.append(l)

func _banners() -> void:
	var shader := load(DIR + "banner.gdshader") as Shader
	var spots := [] # [position of the rod's middle, facing, seed]
	for z: float in [-7.9, -13.1]:
		for s: float in [-1.0, 1.0]:
			spots.append([Vector3(s * (half_width - 0.62), 4.55, z), Vector3(-s, 0.0, 0.0)])
	for sx: float in [-1.0, 1.0]:
		spots.append([Vector3(sx * 3.6, 4.4, exit_z + 0.5), Vector3(0.0, 0.0, 1.0)])
	for s: float in [-1.0, 1.0]:
		spots.append([Vector3(s * (half_width - 0.62), 4.55, 1.55), Vector3(-s, 0.0, 0.0)])
	for i in spots.size():
		var at: Vector3 = spots[i][0]
		var face: Vector3 = spots[i][1]
		var qm := QuadMesh.new()
		qm.size = Vector2(1.25, 2.6)
		qm.subdivide_depth = 10
		qm.subdivide_width = 2
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("grime", Mats.tex("grime"))
		mat.set_shader_parameter("seed", float(i) * 1.37)
		mat.set_shader_parameter("sway", 0.6)
		var mi := MeshInstance3D.new()
		mi.mesh = qm
		mi.material_override = mat
		mi.transform = Transform3D(Basis(Vector3.UP, atan2(face.x, face.z)), at - Vector3(0.0, 1.35, 0.0))
		add_child(mi)
		# Rod with finials, held out from the wall on two brackets.
		var side := Vector3.UP.cross(face).normalized()
		_use("hall", "frame", Color(0.66, 0.72, 0.8))
		_m.tube(PackedVector3Array([at - side * 0.78, at + side * 0.78]), 0.03, 0.03, 6, true)
		for e: float in [-1.0, 1.0]:
			_m.push(Transform3D(Basis.IDENTITY, at + side * e * 0.82))
			_m.lathe(PackedVector2Array([Vector2(0.0, -0.06), Vector2(0.06, 0.0), Vector2(0.0, 0.08)]), 8)
			_m.pop()
			_m.beam(at + side * e * 0.55, at + side * e * 0.55 - face * 0.6 + Vector3(0.0, 0.25, 0.0), 0.04, 0.04)

# ---------------------------------------------------------------- props, drifts, icicles

func _props() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	_m.rng.seed = 405
	# Ice rubble fallen from the vault.
	for p: Vector3 in [Vector3(4.3, 0.1, 8.6), Vector3(-4.6, 0.12, -0.4), Vector3(3.9, 0.1, -19.8), Vector3(-2.5, 0.1, 9.9), Vector3(6.4, 0.1, -6.2), Vector3(-3.6, 0.1, -20.6)]:
		_use("fx", "ice")
		for k in rng.randi_range(2, 4):
			_m.rock(p + Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.5, 0.5)), Vector3(rng.randf_range(0.25, 0.6), rng.randf_range(0.2, 0.4), rng.randf_range(0.25, 0.55)))
	# Crystal clusters breaking out of the deck along the walls.
	for p: Vector3 in [Vector3(7.2, 0.0, 4.0), Vector3(-7.2, 0.0, 3.6), Vector3(7.3, 0.0, -15.5), Vector3(-7.25, 0.0, -16.3), Vector3(7.1, 0.0, -1.0)]:
		_crystals(p, rng.randf_range(0.6, 1.1), rng.randi())

func _drifts() -> void:
	var hw := half_width
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	# Along the walls, heaped against the pilasters, and in the corners.
	for z: float in RIBS:
		for s: float in [-1.0, 1.0]:
			if s < 0.0 and absf(z - throne_pos.z) < 4.0:
				continue
			_drift(Vector3(s * (hw - 0.45), 0.0, z + rng.randf_range(-0.6, 0.6)), rng.randf_range(0.7, 1.1), rng.randf_range(0.25, 0.42), rng.randf_range(1.0, 1.8))
	for c: Vector2 in [Vector2(-hw + 0.6, GATE_Z - 0.6), Vector2(hw - 0.6, GATE_Z - 0.6), Vector2(-hw + 0.6, exit_z + 0.9), Vector2(hw - 0.6, exit_z + 0.9), Vector2(-hw + 0.8, z_max - 0.7), Vector2(hw - 0.8, z_max - 0.9)]:
		_drift(Vector3(c.x, 0.0, c.y), rng.randf_range(1.0, 1.5), rng.randf_range(0.35, 0.55), rng.randf_range(0.9, 1.3), rng.randf() * TAU)
	# Snow on the cornice tops.
	for s: float in [-1.0, 1.0]:
		var z := z_max - 1.0
		while z > z_min + 1.0:
			var l := rng.randf_range(1.2, 2.6)
			_drift(Vector3(s * (hw - 0.2), wall_h, z - l * 0.5), 0.18, rng.randf_range(0.05, 0.1), l * 0.5)
			z -= l + rng.randf_range(0.4, 1.6)

## Icicle fringe under the cornice of both walls, then every icicle collected while building as one ice surface.
func _icicle_fringe() -> void:
	var hw := half_width
	for s: float in [-1.0, 1.0]:
		var z := z_max - 0.3
		while z > z_min + 0.3:
			var long := randf() < 0.18
			_icicle(Vector3(s * (hw - 0.32), wall_h - 0.27, z), randf_range(0.6, 1.2) if long else randf_range(0.12, 0.5))
			z -= randf_range(0.18, 0.5)
	_use("fx", "ice")
	for q: Array in _icicles:
		var top: Vector3 = q[0]
		var l: float = q[1]
		var r := clampf(l * 0.1, 0.025, 0.09)
		_m.push(Transform3D(Basis(Vector3.RIGHT, PI), top))
		_m.lathe(PackedVector2Array([Vector2(r, 0.0), Vector2(r * 0.7, l * 0.35), Vector2(r * 0.3, l * 0.75), Vector2(0.0, l)]), 5)
		_m.pop()

# ---------------------------------------------------------------- collisions

func _solid_box(center: Vector3, size: Vector3) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	sb.position = center
	add_child(sb)

func _solid_cyl(at: Vector3, r: float, h: float) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = r
	cy.height = h
	cs.shape = cy
	sb.add_child(cs)
	sb.position = at + Vector3(0.0, h * 0.5, 0.0)
	add_child(sb)

func _collisions() -> void:
	var hw := half_width
	var ln := z_max - z_min
	var zm := (z_max + z_min) * 0.5
	_solid_box(Vector3(0.0, -0.2, zm), Vector3(64.0, 0.4, 64.0))
	for s: float in [-1.0, 1.0]:
		_solid_box(Vector3(s * (hw + 0.25), 6.0, zm), Vector3(0.5, 12.0, ln + 1.0))
		_solid_box(Vector3(s * (GATE_HALF + hw) * 0.5, 1.5, GATE_Z), Vector3(hw - GATE_HALF, 3.0, 0.4))
		_solid_box(Vector3(s * (hw + DOOR_W * 0.5) * 0.5, 6.0, exit_z), Vector3(hw - DOOR_W * 0.5, 12.0, 0.6))
	_solid_box(Vector3(0.0, 6.0, z_max + 0.15), Vector3(hw * 2.0 + 1.0, 12.0, 0.3))
	_solid_box(Vector3(0.0, 6.0, z_min - 0.15), Vector3(hw * 2.0 + 1.0, 12.0, 0.3))
	_solid_box(Vector3(0.0, (DOOR_H + 12.0) * 0.5, exit_z), Vector3(DOOR_W, 12.0 - DOOR_H, 0.6))
	for z: float in PILLAR_Z:
		_solid_cyl(Vector3(pillar_x, 0.0, z), 0.75, 5.0)
		_solid_cyl(Vector3(-pillar_x, 0.0, z), 0.75, 5.0)
	var tz := throne_pos.z
	for t: Array in [[-3.3, 4.1, 0.3], [-3.9, 3.5, 0.6], [-4.5, 2.9, 0.9]]:
		var fx: float = t[0]
		_solid_box(Vector3((fx - hw) * 0.5, float(t[2]) * 0.5, tz), Vector3(fx + hw, float(t[2]), float(t[1]) * 2.0))
	var u := throne_scale / 4.2
	_solid_box(throne_xf * (Vector3(0.0, 1.9, -0.3) * u), Vector3(1.9 * u, 3.8 * u, 2.6 * u))
	for e: float in [-1.0, 1.0]:
		_solid_box(Vector3((-hw + 0.4 - 4.75) * 0.5, 1.4, tz + e * 2.75), Vector3(hw - 0.4 - 4.75, 1.0, 0.12))
	for c: Vector2 in [Vector2(-6.6, 10.4), Vector2(6.6, 10.4), Vector2(-6.6, -21.4), Vector2(6.6, -21.4)]:
		_solid_cyl(Vector3(c.x, 0.0, c.y), 0.82, 3.1)
	for c: Array in [[Vector3(-6.4, 0.0, 16.3), Vector3(1.4, 2.0, 1.2)], [Vector3(-4.9, 0.0, 16.6), Vector3(1.1, 0.9, 1.0)], [Vector3(6.3, 0.0, 16.1), Vector3(1.5, 1.2, 1.3)], [Vector3(6.6, 0.0, 14.4), Vector3(0.9, 0.8, 0.9)]]:
		var p: Vector3 = c[0]
		var sz: Vector3 = c[1]
		_solid_box(p + Vector3(0.0, sz.y * 0.5, 0.0), sz)

# ---------------------------------------------------------------- light and air

func _environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.02, 0.05, 0.1)
	sky_mat.sky_horizon_color = Color(0.1, 0.17, 0.26)
	sky_mat.ground_bottom_color = Color(0.05, 0.07, 0.1)
	sky_mat.ground_horizon_color = Color(0.1, 0.17, 0.26)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.56, 0.74)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.1
	env.ssao_enabled = true
	env.ssao_radius = 1.1
	env.ssao_intensity = 2.0
	env.ssao_light_affect = 0.15
	env.fog_enabled = true
	env.fog_light_color = Color(0.5, 0.66, 0.85)
	env.fog_density = 0.011
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# Cold moonlight in through the right-hand windows and skylights.
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.transform = Transform3D(Basis.looking_at(Vector3(-0.62, -0.62, 0.28), Vector3.UP), Vector3.ZERO)
	moon.light_color = Color(0.7, 0.84, 1.0)
	moon.light_energy = 1.1
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 45.0
	add_child(moon)
	_rune_light = OmniLight3D.new()
	_rune_light.light_color = Color(0.35, 0.9, 1.0)
	_rune_light.omni_range = 9.0
	_rune_light.position = Vector3(rune_center.x, 1.4, rune_center.y)
	add_child(_rune_light)
	_throne_light = OmniLight3D.new()
	_throne_light.light_color = Color(1.0, 0.35, 0.9)
	_throne_light.omni_range = 7.0
	_throne_light.position = throne_xf * (Vector3(0.0, 4.2, -1.6) * (throne_scale / 4.2))
	add_child(_throne_light)
	var front := OmniLight3D.new()
	front.light_color = Color(0.6, 0.85, 1.0)
	front.light_energy = 0.9
	front.omni_range = 8.0
	front.position = throne_xf * Vector3(0.0, 3.2, 3.2)
	add_child(front)
	var gate := OmniLight3D.new()
	gate.light_color = Color(0.7, 0.85, 1.0)
	gate.light_energy = 1.2
	gate.omni_range = 9.0
	gate.position = Vector3(0.0, 3.6, GATE_Z + 2.4)
	add_child(gate)
	var ex := OmniLight3D.new()
	ex.light_color = Color(1.0, 0.35, 0.9)
	ex.light_energy = 1.4
	ex.omni_range = 7.0
	ex.position = Vector3(0.0, DOOR_H + 0.6, exit_z + 1.6)
	add_child(ex)

func _snowfall() -> void:
	var snow := CPUParticles3D.new()
	snow.name = "Snowfall"
	snow.amount = 260
	snow.lifetime = 7.0
	snow.preprocess = 7.0
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(half_width - 0.5, 0.1, (z_max - z_min) * 0.5)
	snow.position = Vector3(0.0, wall_h + 2.6, (z_max + z_min) * 0.5)
	snow.direction = Vector3(0.0, -1.0, 0.0)
	snow.spread = 14.0
	snow.initial_velocity_min = 0.6
	snow.initial_velocity_max = 1.2
	snow.gravity = Vector3(0.15, -0.3, 0.0)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.06, 0.06)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.albedo_texture = Look.puff_texture()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.95, 0.98, 1.0, 0.9)
	qm.material = sm
	snow.mesh = qm
	add_child(snow)

# ---------------------------------------------------------------- waking

## 0 while he sleeps (runes dim and slow), 1 once he is up: the circle blazes and the throne glows magenta.
func set_awake(v: float) -> void:
	_awake = clampf(v, 0.0, 1.0)
	_apply_glow()

func _process(delta: float) -> void:
	_time += delta
	_apply_glow()

func _apply_glow() -> void:
	var breathe := 0.5 + 0.5 * sin(_time * 1.3)
	if floor_mat != null:
		floor_mat.set_shader_parameter("rune_power", lerpf(0.35 + 0.1 * breathe, 1.25, _awake))
	if _rune_light != null:
		_rune_light.light_energy = lerpf(0.5 + 0.2 * breathe, 2.4, _awake)
	if _throne_light != null:
		_throne_light.light_energy = lerpf(0.5, 1.8 + 0.4 * breathe, _awake)
