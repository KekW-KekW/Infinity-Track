extends RefCounted
## Black Knight Hall (knight_car_1): the ruined gothic cathedral inside the Knight boss car, modelled in code from the user's two
## reference pictures (the throne-room view with the knight on his throne, and the top-down floor plan). Hall-local metres; the car
## scales the whole hall by knight_arena_scale (everything this builder hands back is already in car space).
##   Plan   : a nave of worn flagstones with seven rows of wooden pews each side of the central aisle (some smashed), side aisles behind
##            arcades of clustered gothic piers, outer walls with tall stained-glass lancets between buttress walls, and at the north
##            end a stepped octagonal stone dais before a seven-sided apse, flanked by the altar chapel (west, with the lectern and
##            the EXIT door in its corner room) and the pipe-organ alcove (east). South: the great timber doors Space Nomad came in by.
##   Height : pointed arcade arches, a clerestory of smaller lancets, a ribbed pointed vault over the nave, rib-vaulted aisles and a
##            ribbed half-dome over the apse; chains hang from the vault and droop between the piers.
##   Light  : moody shafts of blizzard light through the windows (volumetric fog), flickering candelabras and pier sconces, a cold
##            violet glow round the throne. Several windows are smashed: outside is a total whiteout blizzard (blizzard.gdshader on a
##            shell round the hall), snow drives in through the holes and drifts on the floor below them.
##   Props  : the Black Knight's spired throne (sized to his seated pose), black ooze over the dais, the altar with candles and an open
##            book, the lectern, the pipe organ, iron candelabras, clay urns and broken pottery, rubble, fallen columns, broken planks.
## Built with the pirate geometry kit (bevelled blocks, lathes, tubes, chains) and the baked asylum stone / clay textures.

const Kit := preload("res://scripts/pirate_kit.gd")
const M := preload("res://scripts/asylum_materials.gd")
const DIR := "res://assets/knight_hall/"
const PROPS := "res://assets/asylum/props/"

# ---------------------------------------------------------------- layout (hall-local metres)
const NAVE_X := 6.0           # arcade / clerestory wall centre line
const WALL_T := 1.0
const OUT_X := 14.0           # inner face of the outer walls
const Z_S := 20.0             # inner face of the south wall
const Z_N := -16.0            # chancel line: the apse opens north of it
const Z_NN := -22.0           # inner face of the chapels' north wall
const APSE_R := 5.2
const APSE_H := 12.0
const ARCH_Z: Array[float] = [19.6, 16.0, 8.0, 0.0, -8.0, -16.0] # piers along the nave (19.6 = respond in the south wall)
const SPRING := 6.6           # arcade capitals
const STRING_Y := 11.4        # string course under the clerestory
const CLER_TOP := 16.2        # nave vault springs here
const VAULT_RISE := 7.3
const AISLE_APEX := 11.3      # crown of the aisle rib vaults (they spring from the arcade capitals)
const AISLE_WALL_H := 11.7    # the outer walls rise past the vault
const WIN_SILL := 2.0
const WIN_APEX := 8.4
const BAY_Z: Array[float] = [12.0, 4.0, -4.0, -12.0]
const BUTTRESS_Z: Array[float] = [16.0, 8.0, 0.0, -8.0, -16.0]
const DAIS_Z := -15.0
const DAIS := [[4.9, 3.7, 0.3], [4.1, 3.0, 0.6], [3.3, 2.3, 0.9]] # half x, half z, top y
const DAIS_TOP := 0.9
const THRONE_Z := -16.4
const PEW_Z: Array[float] = [11.4, 8.8, 6.2, 3.6, 1.0, -1.6, -4.2]
const PEW_X0 := 1.55
const PEW_X1 := 5.15
const EXIT_X := -12.0

var car: Node3D
var hall: Node3D
var throne_root: Node3D
var solids: StaticBody3D
var arena_scale: float = 1.0
## The Black Knight's standing height (the throne is built for his seated pose at this size).
var knight_scale: float = 3.4
var rng := RandomNumberGenerator.new()
var k: Kit
var flicker: Array = [] # [OmniLight3D, base energy, seed]
var flames: Array[MeshInstance3D] = []
var exit_doors: Array[Node3D] = []
var exit_seal_mat: StandardMaterial3D
var exit_light: OmniLight3D
var throne_glow: OmniLight3D
var ooze_mats: Array[ShaderMaterial] = []
var _props: Dictionary = {}
var _snow_tex: GradientTexture2D
var _time: float = 0.0

# ---------------------------------------------------------------- outputs (car space)
var throne_xf: Transform3D
var sword_plant: Vector3
var descend_to: Vector3
## Where the knight may walk during the fight (x, z) and what he walks round.
var boss_bounds: Rect2
var obstacles: Array = [] # [Vector2 centre, radius]
var obstacle_rects: Array[Rect2] = []
## [Vector3 position, yaw, variant] for the praying peasants.
var peasant_spots: Array = []
var exit_center: Vector3
var exit_label_pos: Vector3
var exit_yaw: float = 0.0
var player_start: Vector3
var hidden_chest_area: Rect2
## Hall-local ends of the chains hanging from the nave vault bosses (the chandeliers hang from these).
var chandelier_hooks: Array[Vector3] = []

func build(owner_car: Node3D, scale_v: float, knight_h: float) -> void:
	car = owner_car
	arena_scale = maxf(scale_v, 0.2)
	knight_scale = knight_h
	rng.seed = 4413
	M.register()
	_materials()
	k = Kit.new()
	hall = Node3D.new()
	hall.name = "KnightHall"
	hall.scale = Vector3.ONE * arena_scale
	car.add_child(hall)
	solids = StaticBody3D.new()
	solids.name = "HallSolids"
	hall.add_child(solids)
	_environment()
	_floor()
	k.commit(hall, false, "HallFloor")
	_dais()
	k.commit(hall, true, "HallDais")
	_arcades()
	k.commit(hall, true, "HallArcade")
	_nave_vault()
	k.commit(hall, false, "HallVault")
	_aisles()
	k.commit(hall, true, "HallAisles")
	_north_end()
	k.commit(hall, true, "HallNorth")
	_apse()
	k.commit(hall, true, "HallApse")
	_south_end()
	k.commit(hall, true, "HallSouth")
	_pews()
	k.commit(hall, true, "HallPews")
	_altar_chapel()
	_organ()
	k.commit(hall, true, "HallChancel")
	_lighting_props()
	k.commit(hall, true, "HallCandles")
	_chains()
	k.commit(hall, false, "HallChains")
	_debris()
	k.commit(hall, true, "HallDebris")
	_throne()
	_blizzard()
	_dust()
	_outputs()

## Flickers the candles and torches (the car calls this every frame).
func update(delta: float) -> void:
	_time += delta
	for row: Array in flicker:
		var l := row[0] as OmniLight3D
		if l == null or not is_instance_valid(l):
			continue
		var sd: float = row[2]
		var n := sin(_time * 7.3 + sd) * 0.5 + sin(_time * 13.1 + sd * 2.7) * 0.3 + sin(_time * 23.0 + sd * 5.1) * 0.2
		l.light_energy = float(row[1]) * (0.86 + 0.14 * n)

## Car-space point from a hall-local one.
func w(p: Vector3) -> Vector3:
	return p * arena_scale

# ---------------------------------------------------------------- materials / helpers

func _materials() -> void:
	var st := (M.get_mat(M.ASHLAR) as StandardMaterial3D).duplicate() as StandardMaterial3D
	st.albedo_color = Color(0.6, 0.58, 0.63)
	Kit._mats[&"kh_stone"] = st
	var sl := (M.get_mat(M.SLAB) as StandardMaterial3D).duplicate() as StandardMaterial3D
	sl.albedo_color = Color(0.5, 0.48, 0.52)
	Kit._mats[&"kh_slab"] = sl
	var rb := (M.get_mat(M.RUBBLE) as StandardMaterial3D).duplicate() as StandardMaterial3D
	rb.albedo_color = Color(0.46, 0.44, 0.49)
	Kit._mats[&"kh_rubble"] = rb
	var dk := st.duplicate() as StandardMaterial3D
	dk.albedo_color = Color(0.2, 0.19, 0.23)
	dk.metallic_specular = 0.65
	Kit._mats[&"kh_dark"] = dk
	var wax := StandardMaterial3D.new()
	wax.vertex_color_use_as_albedo = true
	wax.albedo_color = Color(0.88, 0.82, 0.68)
	wax.roughness = 0.5
	wax.backlight_enabled = true
	wax.backlight = Color(0.55, 0.35, 0.12)
	Kit._mats[&"kh_wax"] = wax
	var vio := StandardMaterial3D.new()
	vio.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vio.albedo_color = Color(1.2, 0.38, 2.4)
	Kit._mats[&"kh_violet"] = vio
	var snow := StandardMaterial3D.new()
	snow.vertex_color_use_as_albedo = true
	snow.albedo_color = Color(0.9, 0.93, 0.98)
	snow.roughness = 0.85
	snow.normal_enabled = true
	snow.normal_texture = load("res://assets/pirate/tex/sand_n.png")
	snow.normal_scale = 0.35
	snow.uv1_scale = Vector3(1.6, 1.6, 1.0)
	snow.rim_enabled = true
	snow.rim = 0.4
	Kit._mats[&"kh_snow"] = snow
	var shard := StandardMaterial3D.new()
	shard.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shard.vertex_color_use_as_albedo = true
	shard.vertex_color_is_srgb = true
	Kit._mats[&"kh_shard"] = shard
	var tar := StandardMaterial3D.new()
	tar.vertex_color_use_as_albedo = true
	tar.albedo_color = Color(0.008, 0.006, 0.012)
	tar.roughness = 0.2
	tar.metallic_specular = 0.7
	tar.emission_enabled = true
	tar.emission = Color(0.16, 0.03, 0.32)
	tar.emission_energy_multiplier = 0.06
	tar.rim_enabled = true
	tar.rim = 0.25
	tar.rim_tint = 0.6
	Kit._mats[&"kh_tar"] = tar
	var page := StandardMaterial3D.new()
	page.vertex_color_use_as_albedo = true
	page.albedo_color = Color(0.86, 0.8, 0.66)
	page.roughness = 0.9
	page.cull_mode = BaseMaterial3D.CULL_DISABLED
	Kit._mats[&"kh_page"] = page

func _tint(lo: float = 0.72, hi: float = 0.98) -> Color:
	var v := rng.randf_range(lo, hi)
	return Color(v * rng.randf_range(0.98, 1.03), v, v * rng.randf_range(0.97, 1.04))

func _box(m: StringName, pos: Vector3, size: Vector3, b: Basis = Basis.IDENTITY, bevel: float = 0.03, col: Color = Color(-1, 0, 0)) -> void:
	k.tint = col if col.r >= 0.0 else _tint()
	k.box(m, pos, size, b, 0, bevel)
	k.tint = Color(1, 1, 1)

func _solid_box(pos: Vector3, size: Vector3, b: Basis = Basis.IDENTITY) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = Transform3D(b, pos)
	solids.add_child(cs)

func _solid_cyl(pos: Vector3, r: float, h: float) -> void:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	cs.position = pos + Vector3(0, h * 0.5, 0)
	solids.add_child(cs)

func _solid_convex(pts: PackedVector3Array) -> void:
	var cs := CollisionShape3D.new()
	var sh := ConvexPolygonShape3D.new()
	sh.points = pts
	cs.shape = sh
	solids.add_child(cs)

## Obstacle circle for the knight (hall-local centre and radius).
func _ob(x: float, z: float, r: float) -> void:
	obstacles.append([Vector2(x, z) * arena_scale, r * arena_scale])

func _yaw_basis(dir: Vector3) -> Basis:
	return Basis(Vector3.UP, atan2(-dir.z, dir.x)) # local X along dir

func _light(pos: Vector3, col: Color, energy: float, rng_m: float, shadow: bool = false, flick: bool = true) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = 1.3
	l.shadow_enabled = shadow
	l.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	l.light_volumetric_fog_energy = 0.6
	l.position = pos
	hall.add_child(l)
	if flick:
		flicker.append([l, energy, rng.randf() * 50.0])
	return l

func _flame(pos: Vector3, h: float, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(h * 0.55, h)
	q.center_offset = Vector3(0, h * 0.5, 0)
	mi.mesh = q
	mi.material_override = M.flame(rng.randf() * 10.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	(parent if parent != null else hall).add_child(mi)
	flames.append(mi)
	return mi

func _prop(name: String) -> PackedScene:
	if not _props.has(name):
		var p := PROPS + name + ".fbx"
		_props[name] = load(p) if ResourceLoader.exists(p) else null
	return _props[name]

func _shader_mat(file: String, params: Dictionary) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load(DIR + file) as Shader
	for key: String in params:
		sm.set_shader_parameter(key, params[key])
	return sm

## Points along a pointed (two-centred) arch from `a` to `b` (same height), rising `rise` above them, in `n` steps per half.
static func pointed(a: Vector3, b: Vector3, rise: float, n: int) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var d := b - a
	d.y = 0.0
	var span := d.length()
	var hs := span * 0.5
	var dir := d / maxf(span, 0.0001)
	var off := (rise * rise - hs * hs) / (2.0 * hs)
	var r := hs + off
	var ta := atan2(rise, off)
	for i in n + 1:
		var t := ta * float(i) / n
		var along := r - r * cos(t) # from a towards the middle
		pts.append(a + dir * along + Vector3(0, r * sin(t), 0))
	for i in range(n - 1, -1, -1):
		var t := ta * float(i) / n
		var along := r - r * cos(t)
		pts.append(b - dir * along + Vector3(0, r * sin(t), 0))
	return pts

## Half-width of a pointed opening (span w, rising `rise` from its springing) `dy` above the springing.
static func head_half(w: float, rise: float, dy: float) -> float:
	if dy <= 0.0:
		return w * 0.5
	if dy >= rise:
		return 0.0
	var hs := w * 0.5
	var off := (rise * rise - hs * hs) / (2.0 * hs)
	var r := hs + off
	return maxf(sqrt(maxf(r * r - dy * dy, 0.0)) - off, 0.0)

# ---------------------------------------------------------------- environment

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.03, 0.04)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.44, 0.43, 0.52)
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.75
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.2
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0065
	env.volumetric_fog_albedo = Color(0.82, 0.82, 0.9)
	env.volumetric_fog_emission = Color(0.012, 0.01, 0.018)
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_length = 56.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.92
	env.adjustment_contrast = 1.06
	var we := WorldEnvironment.new()
	we.name = "HallEnvironment"
	we.environment = env
	car.add_child(we)

# ---------------------------------------------------------------- floor

func _floor() -> void:
	var under := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(OUT_X * 2.0 + 2.0, Z_S - Z_NN + 4.0)
	under.mesh = pm
	under.material_override = M.get_mat(M.DIRT)
	under.position = Vector3(0, -0.06, (Z_S + Z_NN) * 0.5)
	hall.add_child(under)
	_solid_box(Vector3(0, -0.25, (Z_S + Z_NN) * 0.5 - 1.0), Vector3(OUT_X * 2.0 + 2.0, 0.5, Z_S - Z_NN + 6.0))
	_paving(-OUT_X, -1.45, Z_N, Z_S, Vector2(0.85, 1.5), Vector2(0.8, 1.2), 1.0)
	_paving(1.45, OUT_X, Z_N, Z_S, Vector2(0.85, 1.5), Vector2(0.8, 1.2), 1.0)
	# The processional way up the central aisle: long slabs laid lengthways, worn hollow down the middle.
	var z := Z_N
	while z < Z_S - 0.05:
		var l := minf(rng.randf_range(1.4, 2.2), Z_S - z)
		for x: float in [-0.72, 0.72]:
			_slab(Vector3(x, 0.0, z + l * 0.5), Vector2(1.44, l), 0.5)
		z += l
	for s: float in [-1.0, 1.0]:
		var xa := 4.6 if s > 0 else -OUT_X
		var xb := OUT_X if s > 0 else -4.6
		_paving(xa, xb, Z_NN, Z_N, Vector2(0.7, 1.2), Vector2(0.7, 1.0), 0.8)
	# Apse floor: slabs inside the apse circle only.
	_paving(-4.6, 4.6, Z_N - APSE_R, Z_N, Vector2(0.7, 1.2), Vector2(0.7, 1.0), 0.5, func(x: float, zz: float) -> bool: return Vector2(x, zz - Z_N).length() < APSE_R - 0.2)

func _paving(x0: float, x1: float, z0: float, z1: float, w_rng: Vector2, d_rng: Vector2, worn: float, test: Callable = Callable()) -> void:
	var z := z0
	while z < z1 - 0.05:
		var d := minf(rng.randf_range(d_rng.x, d_rng.y), z1 - z)
		if z1 - (z + d) < d_rng.x * 0.5:
			d = z1 - z
		var x := x0
		while x < x1 - 0.05:
			var wd := minf(rng.randf_range(w_rng.x, w_rng.y), x1 - x)
			if x1 - (x + wd) < w_rng.x * 0.45:
				wd = x1 - x
			var c := Vector3(x + wd * 0.5, 0.0, z + d * 0.5)
			if not test.is_valid() or bool(test.call(c.x, c.z)):
				_slab(c, Vector2(wd, d), worn)
			x += wd
		z += d

func _slab(c: Vector3, s: Vector2, worn: float) -> void:
	var gap := 0.03
	var th := 0.14
	var roll := rng.randf()
	var col := _tint(0.5, 0.88)
	if roll < 0.02 * worn:
		for i in 3:
			_box(&"kh_stone", c + Vector3(rng.randf_range(-s.x, s.x) * 0.3, -0.09, rng.randf_range(-s.y, s.y) * 0.3), Vector3(0.14, 0.08, 0.11) * rng.randf_range(0.7, 1.4), Basis.from_euler(Vector3(rng.randf(), rng.randf() * TAU, rng.randf())), 0.02, _tint(0.4, 0.6))
		return
	if roll < 0.1 * worn:
		var along_x := s.x > s.y
		var length := s.x if along_x else s.y
		var at := -length * 0.5
		var parts := 2
		for p in parts:
			var seg := length * rng.randf_range(0.4, 0.6) if p == 0 else length * 0.5 - at
			var mid := at + seg * 0.5
			var off := Vector3(mid, 0, 0) if along_x else Vector3(0, 0, mid)
			var size := Vector3(seg - gap * 1.5, th, s.y - gap) if along_x else Vector3(s.x - gap, th, seg - gap * 1.5)
			var tilt := Basis.from_euler(Vector3(rng.randf_range(-0.03, 0.03), rng.randf_range(-0.03, 0.03), rng.randf_range(-0.03, 0.03)))
			_box(&"kh_slab", c + off + Vector3(0, -th * 0.5 - rng.randf_range(0.0, 0.03), 0), size, tilt, 0.025, col * rng.randf_range(0.92, 1.05))
			at += seg
		return
	var tilt := Basis.from_euler(Vector3(rng.randf_range(-0.005, 0.005), rng.randf_range(-0.004, 0.004), rng.randf_range(-0.005, 0.005)))
	_box(&"kh_slab", c + Vector3(0, -th * 0.5 - rng.randf_range(0.0, 0.01), 0), Vector3(s.x - gap, th, s.y - gap), tilt, 0.03, col)

# ---------------------------------------------------------------- dais

func _dais() -> void:
	var prev_top := 0.0
	for i in DAIS.size():
		var row: Array = DAIS[i]
		var hx: float = row[0]
		var hz: float = row[1]
		var top: float = row[2]
		_octa_tier(hx, hz, 0.9, prev_top, top)
		prev_top = top
	# Walkable collider: one smooth stepped frustum (the steps are 0.3 m, a ramp keeps the player from snagging).
	var b: Array = DAIS[0]
	var t: Array = DAIS[2]
	var pts := PackedVector3Array()
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			pts.append(Vector3(sx * float(b[0]), -0.05, DAIS_Z + sz * float(b[1])))
			pts.append(Vector3(sx * float(t[0]), DAIS_TOP, DAIS_Z + sz * float(t[1])))
	_solid_convex(pts)
	# Black ooze seeping from the throne over the treads.
	_ooze(Vector3(0.0, DAIS_TOP + 0.012, THRONE_Z + 0.9), 5.6, 1.0, 0.0)
	_ooze(Vector3(-2.7, 0.612, DAIS_Z + 2.2), 2.2, 0.9, 3.0)
	_ooze(Vector3(2.9, 0.312, DAIS_Z + 3.0), 2.0, 0.8, 13.0)
	_ooze(Vector3(0.7, 0.012, DAIS_Z + 4.5), 2.4, 0.8, 17.0)
	_tendrils()

## Height of the dais top under (x, z).
func _dais_y(x: float, z: float) -> float:
	var y := 0.0
	for row: Array in DAIS:
		var hx: float = row[0]
		var hz: float = row[1]
		var dz := absf(z - DAIS_Z)
		if absf(x) <= hx and dz <= hz and absf(x) + dz <= hx + hz - 0.9:
			y = float(row[2])
	return y

## Ropes of black tar creeping from under the throne, down over the steps and out across the floor; many end in a curl that
## rears up off the stone, as in the throne-room picture.
func _tendrils() -> void:
	var u := knight_scale / 4.2
	var n := 13
	# Laid flat: the ropes are built in a squashed frame so they hug the stone like poured tar.
	var flat := 0.42
	var keep := k.xf
	k.xf = Transform3D(Basis.from_scale(Vector3(1.0, flat, 1.0)), Vector3.ZERO)
	for i in n:
		var a := lerpf(-2.05, 2.05, (float(i) + rng.randf_range(-0.35, 0.35)) / float(n - 1)) # 0 = straight down the steps
		var dir := Vector2(sin(a), cos(a))
		var side := Vector2(dir.y, -dir.x)
		var p := Vector2(sin(a) * 1.3 * u, THRONE_Z - 0.1 * u + cos(a) * 1.15 * u)
		var length := rng.randf_range(2.4, 5.8) * (1.0 if absf(a) < 1.25 else 0.55)
		var r0 := rng.randf_range(0.09, 0.17)
		var steps := maxi(int(length / 0.3), 4)
		var wob := rng.randf() * TAU
		var freq := rng.randf_range(5.0, 9.0)
		var amp := rng.randf_range(0.4, 0.8)
		var pts := PackedVector3Array()
		for j in steps + 1:
			var t := float(j) / steps
			var q := p + dir * length * t + side * sin(t * freq + wob) * amp * t
			pts.append(Vector3(q.x, (_dais_y(q.x, q.y) + 0.01) / flat, q.y))
		if rng.randf() < 0.6:
			var last := pts[pts.size() - 1]
			var prev := pts[pts.size() - 2]
			var d := (last - prev)
			d.y = 0.0
			d = d.normalized()
			var rc := rng.randf_range(0.16, 0.38)
			var turn := rng.randf_range(-0.5, 0.5)
			for m in range(1, 8):
				var ang := float(m) * 0.6
				var out := d.rotated(Vector3.UP, turn * float(m))
				pts.append(last + out * sin(ang) * rc + Vector3(0, (1.0 - cos(ang)) * rc / flat, 0))
		k.tint = Color(1, 1, 1)
		k.tube(&"kh_tar", Kit.smooth(pts, 3), r0, 0.02, 6)
	k.xf = keep

func _ooze(pos: Vector3, size: float, spread: float, sd: float) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	mi.mesh = pm
	var mat := _shader_mat("shadow_ooze.gdshader", {"mode": 0, "spread": spread, "seed": sd})
	ooze_mats.append(mat)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.rotation.y = rng.randf() * TAU
	hall.add_child(mi)

## One tier of the octagonal dais: a stone mass with dressed riser blocks and a moulded nosing on each of its eight edges.
func _octa_tier(hx: float, hz: float, c: float, y0: float, y1: float) -> void:
	var h := y1
	var cz := DAIS_Z
	k.tint = Color(0.62, 0.6, 0.62)
	k.box(&"kh_stone", Vector3(0, h * 0.5, cz), Vector3(hx * 2.0 - 0.1, h, (hz - c) * 2.0), Basis.IDENTITY, 0, 0.0)
	k.box(&"kh_stone", Vector3(0, h * 0.5, cz), Vector3((hx - c) * 2.0, h, hz * 2.0 - 0.1), Basis.IDENTITY, 0, 0.0)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var p := Vector3(sx * (hx - c), h * 0.5, cz + sz * (hz - c))
			var side := c / sqrt(2.0) * 2.0
			k.box(&"kh_stone", p, Vector3(side, h, side), Basis(Vector3.UP, PI * 0.25), 0, 0.0)
	k.tint = Color(1, 1, 1)
	var v := [Vector2(hx - c, hz), Vector2(hx, hz - c), Vector2(hx, -(hz - c)), Vector2(hx - c, -hz), Vector2(-(hx - c), -hz), Vector2(-hx, -(hz - c)), Vector2(-hx, hz - c), Vector2(-(hx - c), hz)]
	var rise := y1 - y0
	for i in 8:
		var a: Vector2 = v[i]
		var b2: Vector2 = v[(i + 1) % 8]
		var dir := Vector3(b2.x - a.x, 0, b2.y - a.y)
		var length := dir.length()
		dir /= length
		var outward := Vector3(dir.z, 0, -dir.x)
		var bas := _yaw_basis(dir)
		var at := 0.0
		while at < length - 0.05:
			var l := minf(rng.randf_range(0.55, 1.1), length - at)
			if length - (at + l) < 0.3:
				l = length - at
			var p := Vector3(a.x, 0, a.y + cz) + dir * (at + l * 0.5) + outward * 0.02
			_box(&"kh_stone", p + Vector3(0, y0 + rise * 0.5, 0), Vector3(l - 0.02, rise - 0.03, 0.16), bas, 0.03, _tint(0.55, 0.82))
			at += l
		var mid := Vector3((a.x + b2.x) * 0.5, y1 - 0.035, (a.y + b2.y) * 0.5 + cz) + outward * 0.05
		_box(&"kh_stone", mid, Vector3(length + 0.06, 0.07, 0.32), bas, 0.025, _tint(0.6, 0.8))

# ---------------------------------------------------------------- arcades + clerestory

func _arcades() -> void:
	for s: float in [-1.0, 1.0]:
		for i in ARCH_Z.size():
			var z: float = ARCH_Z[i]
			var respond := i == 0
			_pier(Vector3(s * NAVE_X, 0.0, z), s, respond)
			if not respond:
				_solid_cyl(Vector3(s * NAVE_X, 0.0, z), 0.82, SPRING)
				_ob(s * NAVE_X, z, 0.95)
		for i in ARCH_Z.size() - 1:
			_arcade_bay(s, ARCH_Z[i], ARCH_Z[i + 1])
		# String course and the clerestory with its lancets.
		var zc := (ARCH_Z[0] + ARCH_Z[ARCH_Z.size() - 1]) * 0.5
		var len_z: float = ARCH_Z[0] - ARCH_Z[ARCH_Z.size() - 1] + 1.0
		_box(&"kh_stone", Vector3(s * NAVE_X, STRING_Y + 0.12, zc), Vector3(WALL_T + 0.3, 0.24, len_z), Basis.IDENTITY, 0.04, _tint(0.6, 0.75))
		var opens: Array = []
		for i in range(1, ARCH_Z.size() - 1):
			var mz := (float(ARCH_Z[i]) + float(ARCH_Z[i + 1])) * 0.5
			opens.append({"c": -mz, "w": 1.7, "sill": STRING_Y + 0.85, "apex": CLER_TOP - 0.55})
		# Wall runs from south to north; "c" is measured along it, so z = -c.
		_wall(Vector3(s * NAVE_X, 0, ARCH_Z[0] + 0.5), Vector3(s * NAVE_X, 0, ARCH_Z[ARCH_Z.size() - 1] - 0.5), STRING_Y + 0.24, CLER_TOP, WALL_T, opens, -(ARCH_Z[0] + 0.5))
		for i in range(1, ARCH_Z.size() - 1):
			var mz := (float(ARCH_Z[i]) + float(ARCH_Z[i + 1])) * 0.5
			_window(Vector3(s * NAVE_X, 0, mz), Vector3(-s, 0, 0), 1.7, STRING_Y + 0.85, CLER_TOP - 0.55, WALL_T, [0.1, 0.45, 0.0, 0.3][i - 1] if s > 0 else [0.35, 0.0, 0.5, 0.15][i - 1], false, false)
		# Vault shafts rise from every pier up the clerestory to the springing of the nave ribs.
		for i in ARCH_Z.size():
			var z2: float = ARCH_Z[i]
			k.tint = _tint(0.65, 0.85)
			k.cyl(&"kh_stone", Vector3(s * (NAVE_X - WALL_T * 0.5 - 0.12), SPRING, z2), Vector3(s * (NAVE_X - WALL_T * 0.5 - 0.12), CLER_TOP, z2), 0.14, 0.14, 10, false)
			k.lathe(&"kh_stone", Vector3(s * (NAVE_X - WALL_T * 0.5 - 0.12), CLER_TOP - 0.35, z2), PackedVector2Array([Vector2(0.14, 0.0), Vector2(0.24, 0.22), Vector2(0.26, 0.35)]), 10)
			k.ring(&"kh_stone", Vector3(s * (NAVE_X - WALL_T * 0.5 - 0.12), STRING_Y + 0.12, z2), Vector3.UP, 0.16, 0.04, 10, 5)
		_solid_box(Vector3(s * NAVE_X, (SPRING + CLER_TOP) * 0.5 + 1.0, zc), Vector3(WALL_T, CLER_TOP - SPRING - 2.0, len_z))
		k.commit(hall, true, "HallArcade%s" % ("E" if s > 0 else "W"))

## Clustered pier: octagonal plinth, moulded base, a drum-built core ringed by eight shafts with an annulet, a foliate capital and
## an octagonal abacus. `respond` = a half pier engaged in the south wall.
func _pier(b: Vector3, s: float, respond: bool) -> void:
	var h := SPRING
	var r := 0.5
	k.tint = _tint(0.58, 0.76)
	k.lathe(&"kh_stone", b, PackedVector2Array([Vector2(0.95, 0.0), Vector2(0.95, 0.42), Vector2(0.86, 0.48)]), 8)
	k.tint = _tint(0.62, 0.82)
	k.lathe(&"kh_stone", b + Vector3(0, 0.48, 0), PackedVector2Array([Vector2(0.84, 0.0), Vector2(0.86, 0.07), Vector2(0.74, 0.14), Vector2(0.7, 0.2), Vector2(0.74, 0.25), Vector2(0.62, 0.32)]), 16)
	var y := 0.8
	var top := h - 0.75
	while y < top - 0.05:
		var dh := minf(rng.randf_range(0.6, 0.95), top - y)
		k.tint = _tint(0.62, 0.88)
		k.cyl(&"kh_stone", b + Vector3(0, y, 0), b + Vector3(0, y + dh - 0.01, 0), r, r, 16, true)
		y += dh
	for i in 8:
		var a := TAU * float(i) / 8.0
		var off := Vector3(cos(a), 0, sin(a)) * (r + 0.06)
		k.tint = _tint(0.66, 0.9)
		k.cyl(&"kh_stone", b + off + Vector3(0, 0.78, 0), b + off + Vector3(0, top + 0.02, 0), 0.13, 0.13, 8, false)
		k.ring(&"kh_stone", b + off + Vector3(0, top * 0.55, 0), Vector3.UP, 0.14, 0.035, 8, 4)
	# Iron straps clamped round the cracked shafts.
	k.tint = Color(0.42, 0.4, 0.4)
	for by: float in [2.3, top * 0.55 + 1.1]:
		k.lathe(&"iron", b + Vector3(0, by, 0), PackedVector2Array([Vector2(0.72, 0.0), Vector2(0.745, 0.02), Vector2(0.745, 0.16), Vector2(0.72, 0.18)]), 16)
		for i in 8:
			var ba := TAU * (float(i) + 0.5) / 8.0
			k.ball(&"iron", b + Vector3(cos(ba) * 0.75, by + 0.09, sin(ba) * 0.75), Vector3(0.028, 0.028, 0.028), 6, 4)
	# Capital: a bell with a band of crockets (leaf knobs), then the abacus.
	k.tint = _tint(0.64, 0.84)
	k.lathe(&"kh_stone", b + Vector3(0, top, 0), PackedVector2Array([Vector2(0.66, 0.0), Vector2(0.7, 0.06), Vector2(0.68, 0.12), Vector2(0.78, 0.4), Vector2(0.92, 0.56)]), 16)
	for i in 12:
		var a := TAU * float(i) / 12.0 + 0.13
		k.tint = _tint(0.6, 0.8)
		k.ball(&"kh_stone", b + Vector3(cos(a) * 0.82, top + 0.42, sin(a) * 0.82), Vector3(0.11, 0.09, 0.11), 6, 4, Basis(Vector3.UP, -a))
	k.tint = _tint(0.6, 0.78)
	k.lathe(&"kh_stone", b + Vector3(0, top + 0.56, 0), PackedVector2Array([Vector2(1.0, 0.0), Vector2(1.02, 0.1), Vector2(0.98, 0.19)]), 8)
	k.tint = Color(1, 1, 1)
	if respond:
		_box(&"kh_stone", b + Vector3(0, h * 0.5, 0.55), Vector3(1.6, h, 0.6), Basis.IDENTITY, 0.03, _tint(0.6, 0.8))

## One pointed arch of the arcade (side s) between pier centres za > zb: voussoir ring with a hood moulding, and coursed spandrels up
## to the string course.
func _arcade_bay(s: float, za: float, zb: float) -> void:
	var x := s * NAVE_X
	var a := Vector3(x, SPRING, za - 0.95)
	var b := Vector3(x, SPRING, zb + 0.95)
	var span := a.z - b.z
	var rise := span * 0.72
	var depth := 0.5
	var inner := pointed(a, b, rise, 7)
	for i in inner.size() - 1:
		var p0 := inner[i]
		var p1 := inner[i + 1]
		var mid := (p0 + p1) * 0.5
		var t := (p1 - p0)
		var tl := t.length()
		var tz := t / tl
		var radial := mid - Vector3(x, SPRING, (a.z + b.z) * 0.5)
		radial -= tz * radial.dot(tz)
		radial = radial.normalized()
		var bas := Basis(Vector3.RIGHT, radial, Vector3.RIGHT.cross(radial)).orthonormalized()
		var key := i == inner.size() / 2 - 1 or i == inner.size() / 2
		_box(&"kh_stone", mid + radial * depth * 0.5, Vector3(WALL_T + (0.1 if key else 0.04), depth + (0.08 if key else 0.0), tl - 0.025), bas, 0.03, _tint(0.6, 0.88))
	# Hood moulding on both faces.
	var outer := PackedVector3Array()
	for p in inner:
		var c := Vector3(x, SPRING, (a.z + b.z) * 0.5)
		var rel := p - c
		var grow := rel.normalized() * (depth + 0.08) if rel.length() > 0.01 else Vector3.ZERO
		outer.append(p + Vector3(0, grow.y, grow.z))
	for f: float in [-1.0, 1.0]:
		var face := PackedVector3Array()
		for p in outer:
			face.append(p + Vector3(f * (WALL_T * 0.5 + 0.04), 0, 0))
		k.tint = _tint(0.6, 0.78)
		k.tube(&"kh_stone", face, 0.075, 0.075, 6)
	k.tint = Color(1, 1, 1)
	# Spandrels.
	var y := SPRING
	var zc := (a.z + b.z) * 0.5
	while y < STRING_Y - 0.02:
		var hc := minf(0.42, STRING_Y - y)
		var gap := head_half(span + depth * 2.0, rise + depth, y - SPRING)
		var segs: Array[Vector2] = []
		if gap > 0.05:
			segs.append(Vector2(zb, zc - gap))
			segs.append(Vector2(zc + gap, za))
		else:
			segs.append(Vector2(zb, za))
		for sg: Vector2 in segs:
			var z0 := sg.x
			while z0 < sg.y - 0.03:
				var l := minf(rng.randf_range(0.5, 1.15), sg.y - z0)
				if sg.y - (z0 + l) < 0.22:
					l = sg.y - z0
				_box(&"kh_stone", Vector3(x, y + hc * 0.5, z0 + l * 0.5), Vector3(WALL_T - 0.04, hc - 0.012, l - 0.012), Basis.IDENTITY, 0.025, _tint(0.56, 0.84))
				z0 += l
		y += hc

## Coursed ashlar wall along the line p0 -> p1 (centre line, floor level), y0..y1, with pointed openings. Each opening:
## {c: distance along the wall measured with the same origin as `c0` (so c - c0 = distance from p0), w, sill, apex, [spring]}.
func _wall(p0: Vector3, p1: Vector3, y0: float, y1: float, thick: float, openings: Array, c0: float = 0.0, solid: bool = false) -> void:
	var d := p1 - p0
	d.y = 0.0
	var length := d.length()
	var dir := d / length
	var bas := _yaw_basis(dir)
	var y := y0
	while y < y1 - 0.02:
		var hc := minf(rng.randf_range(0.4, 0.55), y1 - y)
		if y1 - (y + hc) < 0.2:
			hc = y1 - y
		var gaps: Array[Vector2] = []
		for o: Dictionary in openings:
			var ow: float = o["w"]
			var sill: float = o["sill"]
			var apex: float = o["apex"]
			var spring: float = o.get("spring", apex - 0.866 * ow)
			if y + hc <= sill + 0.001 or y >= apex:
				continue
			var half := head_half(ow, apex - spring, y - spring)
			if half > 0.04:
				var oc: float = float(o["c"]) - c0
				gaps.append(Vector2(oc - half, oc + half))
		gaps.sort_custom(func(g1: Vector2, g2: Vector2) -> bool: return g1.x < g2.x)
		var segs: Array[Vector2] = []
		var at := 0.0
		for g: Vector2 in gaps:
			if g.x > at:
				segs.append(Vector2(at, g.x))
			at = maxf(at, g.y)
		if at < length:
			segs.append(Vector2(at, length))
		for sg: Vector2 in segs:
			var u := sg.x
			while u < sg.y - 0.03:
				var l := minf(rng.randf_range(0.65, 1.35), sg.y - u)
				if sg.y - (u + l) < 0.25:
					l = sg.y - u
				var p := p0 + dir * (u + l * 0.5)
				_box(&"kh_stone", Vector3(p.x, y + hc * 0.5, p.z), Vector3(l - 0.014, hc - 0.014, thick - rng.randf_range(0.0, 0.04)), bas, 0.03, _tint(0.55, 0.86))
				u += l
		y += hc
	# Voussoirs round each pointed head, standing proud of both faces.
	for o: Dictionary in openings:
		var ow: float = o["w"]
		var apex: float = o["apex"]
		var spring: float = o.get("spring", apex - 0.866 * ow)
		if spring >= apex - 0.05:
			continue
		var oc: float = float(o["c"]) - c0
		var ca := p0 + dir * (oc - ow * 0.5)
		var cb := p0 + dir * (oc + ow * 0.5)
		var ring := pointed(Vector3(ca.x, spring, ca.z), Vector3(cb.x, spring, cb.z), apex - spring, 5)
		var mid_c := (ca + cb) * 0.5
		for i in ring.size() - 1:
			var q0 := ring[i]
			var q1 := ring[i + 1]
			var t := q1 - q0
			var tl := t.length()
			var tn := t / tl
			var radial := (((q0 + q1) * 0.5) - Vector3(mid_c.x, spring, mid_c.z))
			radial -= tn * radial.dot(tn)
			radial = radial.normalized()
			var xb := tn.cross(radial).normalized()
			var vb := Basis(xb, radial, tn)
			_box(&"kh_stone", (q0 + q1) * 0.5 + radial * 0.17, Vector3(thick + 0.08, 0.34, tl - 0.02), vb, 0.025, _tint(0.6, 0.85))
	if solid:
		var c := (p0 + p1) * 0.5
		_solid_box(Vector3(c.x, (y0 + y1) * 0.5, c.z), Vector3(length, y1 - y0, thick), bas)

## Stained-glass lancet in a wall opening: the glass (stained_glass.gdshader), its stone tracery (mullion, trefoil rings, rose),
## a splayed sill, and outside it a shaft of cold blizzard light falling into the hall. Broken windows let snow drive in.
func _window(c: Vector3, inward: Vector3, wdt: float, sill: float, apex: float, thick: float, broken: float, light: bool, shadow: bool) -> void:
	var h := apex - sill
	var spring := apex - 0.866 * wdt
	var xa := Vector3.UP.cross(inward).normalized()
	var bas := Basis(xa, Vector3.UP, inward)
	var glass := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(wdt, h)
	glass.mesh = q
	glass.material_override = _shader_mat("stained_glass.gdshader", {"width_m": wdt, "height_m": h, "broken": broken, "seed": rng.randf() * 40.0, "mullion": wdt > 1.3, "glow": 1.0 if broken < 0.5 else 0.9})
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.transform = Transform3D(bas, c + Vector3(0, sill + h * 0.5, 0))
	hall.add_child(glass)
	# Tracery.
	k.tint = _tint(0.62, 0.82)
	if wdt > 1.3:
		k.box(&"kh_stone", c + Vector3(0, (sill + spring) * 0.5 + 0.05, 0), Vector3(0.12, spring - sill + 0.1, 0.22), bas, 1, 0.02)
		var lw := wdt * 0.5
		for sd: float in [-1.0, 1.0]:
			k.ring(&"kh_stone", c + xa * sd * lw * 0.5 + Vector3(0, spring - lw * 0.15, 0), inward, lw * 0.42, 0.045, 14, 5)
		var rc := c + Vector3(0, spring + 0.45 * wdt, 0)
		k.ring(&"kh_stone", rc, inward, 0.28 * wdt, 0.05, 18, 5)
		for i in 3:
			var ang := PI * float(i) / 3.0
			var dv := (xa * sin(ang) + Vector3.UP * cos(ang)) * 0.28 * wdt
			k.cyl(&"kh_stone", rc - dv, rc + dv, 0.03, 0.03, 5, false)
	k.box(&"kh_stone", c + Vector3(0, sill - 0.08, 0) + inward * 0.06, Vector3(wdt + 0.36, 0.16, thick + 0.12), bas, 0, 0.03)
	k.tint = Color(1, 1, 1)
	if light:
		var sp := SpotLight3D.new()
		sp.light_color = Color(0.78, 0.78, 0.96)
		sp.light_energy = 5.0
		sp.spot_range = 26.0
		sp.spot_angle = 26.0
		sp.spot_attenuation = 0.9
		sp.light_volumetric_fog_energy = 3.2
		sp.shadow_enabled = shadow
		var from := c - inward * 3.0 + Vector3(0, apex + 2.5, 0)
		var to := c + inward * 7.0 + Vector3(0, 0.0, 0)
		sp.position = from
		hall.add_child(sp)
		sp.look_at_from_position(from, to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.FORWARD)
	if broken > 0.35:
		_snow_in(c + Vector3(0, sill + h * 0.35, 0), inward, xa, wdt, h * 0.5, broken)
		# Glass shards and a drift of snow under the hole.
		var foot := c + inward * (thick * 0.5 + 0.8)
		foot.y = 0.0
		if sill < 4.0:
			for i in int(10 + broken * 14):
				var p := foot + xa * rng.randf_range(-wdt * 0.6, wdt * 0.6) + inward * rng.randf_range(-0.5, 1.3)
				k.tint = [Color(0.45, 0.2, 0.85), Color(0.2, 0.3, 0.9), Color(0.8, 0.15, 0.2), Color(0.95, 0.65, 0.2), Color(0.7, 0.68, 0.95)][rng.randi() % 5]
				k.box(&"kh_shard", Vector3(p.x, 0.012, p.z), Vector3(rng.randf_range(0.04, 0.16), 0.01, rng.randf_range(0.03, 0.12)), Basis(Vector3.UP, rng.randf() * TAU), 0, 0.0)
			k.tint = Color(1, 1, 1)
			for i in 3:
				var p := foot + xa * rng.randf_range(-wdt * 0.4, wdt * 0.4) + inward * rng.randf_range(-0.6, 0.1)
				k.tint = Color(0.78, 0.82, 0.92)
				k.ball(&"kh_snow", Vector3(p.x, 0.0, p.z), Vector3(rng.randf_range(0.35, 0.6), rng.randf_range(0.04, 0.08) * (0.5 + broken), rng.randf_range(0.22, 0.4)), 10, 5, _yaw_basis(xa))
		k.tint = Color(0.8, 0.84, 0.93)
		k.box(&"kh_snow", c + Vector3(0, sill + 0.02, 0) + inward * 0.06, Vector3(wdt * 0.9, 0.05, thick * 0.9), bas, 0, 0.02)
		k.tint = Color(1, 1, 1)

func _snow_texture() -> GradientTexture2D:
	if _snow_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_snow_tex = GradientTexture2D.new()
		_snow_tex.gradient = g
		_snow_tex.fill = GradientTexture2D.FILL_RADIAL
		_snow_tex.fill_from = Vector2(0.5, 0.5)
		_snow_tex.fill_to = Vector2(1.0, 0.5)
		_snow_tex.width = 32
		_snow_tex.height = 32
	return _snow_tex

## Snow driving in through a hole: flakes blown inward and down, swirling in the draught.
func _snow_in(at: Vector3, inward: Vector3, along: Vector3, wdt: float, half_h: float, amount: float) -> void:
	var p := GPUParticles3D.new()
	p.amount = int(60 + amount * 140)
	p.lifetime = 4.5
	p.preprocess = 4.0
	p.visibility_aabb = AABB(Vector3(-8, -10, -8), Vector3(16, 14, 16))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(wdt * 0.4, half_h, 0.1)
	pm.direction = Vector3(0, -0.35, 1)
	pm.spread = 22.0
	pm.initial_velocity_min = 1.6
	pm.initial_velocity_max = 4.2
	pm.gravity = Vector3(0, -1.1, 0)
	pm.damping_min = 0.4
	pm.damping_max = 0.9
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2
	pm.turbulence_noise_scale = 2.2
	pm.scale_min = 0.6
	pm.scale_max = 1.5
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.06)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.albedo_texture = _snow_texture()
	qm.albedo_color = Color(0.95, 0.97, 1.0, 0.85)
	q.material = qm
	p.draw_pass_1 = q
	p.transform = Transform3D(Basis(along.normalized(), Vector3.UP, inward.normalized()), at)
	hall.add_child(p)

# ---------------------------------------------------------------- nave vault

## Height of a pointed arch (half-span hs, rising `rise`) above its springing, `d` from the centre line. 0 outside the span.
static func arc_y(d: float, hs: float, rise: float) -> float:
	var off := (rise * rise - hs * hs) / (2.0 * hs)
	var r := hs + off
	var dx := absf(d) + off # distance from the arc centre on the far side
	return sqrt(maxf(r * r - dx * dx, 0.0))

func _vault_point(x: float, z: float, half: float, spring: float, rise: float) -> Vector3:
	return Vector3(x, spring + arc_y(x, half, rise), z)

func _nave_vault() -> void:
	var half := NAVE_X - WALL_T * 0.5
	var z0 := Z_N
	var z1 := Z_S
	var f := func(u: float, v: float) -> Vector3:
		return _vault_point(lerpf(-half - 0.3, half + 0.3, u), lerpf(z0 - 0.3, z1 + 0.3, v), half, CLER_TOP, VAULT_RISE) # tucked into the walls
	# Normals face down into the hall (away from a point far overhead), so the vault is seen from below.
	k.tint = Color(0.5, 0.48, 0.52)
	k.surf(&"kh_rubble", 24, 36, f, Vector2(6.0, 12.0), Vector3(0, 1.0e5, (z0 + z1) * 0.5))
	k.tint = Color(1, 1, 1)
	# Transverse ribs over every pier pair, diagonal ribs across each bay, the ridge rib and carved bosses at the crossings.
	var zs: Array[float] = [Z_S]
	for z: float in ARCH_Z:
		zs.append(z)
	for z: float in zs:
		var pts := PackedVector3Array()
		for i in 25:
			var x := lerpf(-half, half, float(i) / 24.0)
			pts.append(_vault_point(x, z, half, CLER_TOP, VAULT_RISE) - Vector3(0, 0.12, 0))
		k.tint = _tint(0.62, 0.78)
		k.tube(&"kh_stone", pts, 0.17, 0.17, 6)
	for i in zs.size() - 1:
		var za: float = zs[i]
		var zb: float = zs[i + 1]
		for sgn: float in [-1.0, 1.0]:
			var pts := PackedVector3Array()
			for j in 25:
				var t := float(j) / 24.0
				var x := lerpf(-half, half, t) * sgn
				var z := lerpf(za, zb, t)
				pts.append(_vault_point(x, z, half, CLER_TOP, VAULT_RISE) - Vector3(0, 0.1, 0))
			k.tint = _tint(0.6, 0.76)
			k.tube(&"kh_stone", pts, 0.13, 0.13, 6)
		var mid := _vault_point(0.0, (za + zb) * 0.5, half, CLER_TOP, VAULT_RISE)
		k.tint = Color(0.5, 0.46, 0.4)
		k.lathe(&"kh_stone", mid - Vector3(0, 0.45, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.22, 0.05), Vector2(0.36, 0.2), Vector2(0.4, 0.38), Vector2(0.3, 0.45)]), 12)
		k.tint = Color(0.75, 0.6, 0.3)
		k.ring(&"gold", mid - Vector3(0, 0.3, 0), Vector3.UP, 0.33, 0.025, 14, 4)
	var ridge := PackedVector3Array()
	for i in 13:
		var z := lerpf(Z_S, Z_N, float(i) / 12.0)
		ridge.append(_vault_point(0.0, z, half, CLER_TOP, VAULT_RISE) - Vector3(0, 0.1, 0))
	k.tint = _tint(0.6, 0.76)
	k.tube(&"kh_stone", ridge, 0.12, 0.12, 6)
	k.tint = Color(1, 1, 1)

# ---------------------------------------------------------------- aisles

func _aisles() -> void:
	var broken_w := {12.0: 0.3, 4.0: 0.78, -4.0: 0.12, -12.0: 0.55, -19.0: 0.2}
	var broken_e := {12.0: 0.82, 4.0: 0.18, -4.0: 0.62, -12.0: 0.08, -19.0: 0.45}
	var edges: Array[float] = [Z_S, 16.0, 8.0, 0.0, -8.0, -16.0, Z_NN]
	for s: float in [-1.0, 1.0]:
		var x := s * (OUT_X + WALL_T * 0.5)
		var opens: Array = []
		var wz: Array[float] = []
		for z: float in BAY_Z:
			wz.append(z)
		wz.append(-19.0)
		for z: float in wz:
			opens.append({"c": -z, "w": 2.2, "sill": WIN_SILL, "apex": WIN_APEX})
		_wall(Vector3(x, 0, Z_S + WALL_T), Vector3(x, 0, Z_NN - WALL_T), 0.0, AISLE_WALL_H, WALL_T, opens, -(Z_S + WALL_T), true)
		var bmap: Dictionary = broken_e if s > 0 else broken_w
		var shadow_z := 4.0 if s < 0 else 12.0
		for z: float in wz:
			_window(Vector3(x, 0, z), Vector3(-s, 0, 0), 2.2, WIN_SILL, WIN_APEX, WALL_T, float(bmap[z]), true, z == shadow_z)
		# Buttress walls between the window bays (the chapel dividers on the plan), with sloped weathering and a wall shaft whose
		# capital carries the aisle vault's ribs.
		for z: float in BUTTRESS_Z:
			var bx := s * (OUT_X - 0.9)
			_box(&"kh_stone", Vector3(bx, 2.8, z), Vector3(1.8, 5.6, 0.7), Basis.IDENTITY, 0.04, _tint(0.58, 0.8))
			_box(&"kh_stone", Vector3(bx + s * 0.25, 5.95, z), Vector3(1.4, 0.7, 0.78), Basis(Vector3(0, 0, 1), s * 0.38), 0.04, _tint(0.58, 0.78))
			_solid_box(Vector3(bx, 2.8, z), Vector3(1.8, 5.6, 0.7))
			obstacle_rects.append(Rect2(Vector2(bx - 0.9 - 0.4, z - 0.35 - 0.4) * arena_scale, Vector2(1.8 + 0.8, 0.7 + 0.8) * arena_scale))
			var sx := s * (OUT_X - 0.16)
			k.tint = _tint(0.64, 0.84)
			k.cyl(&"kh_stone", Vector3(sx, 0.0, z), Vector3(sx, SPRING - 0.3, z), 0.16, 0.16, 8, true)
			k.lathe(&"kh_stone", Vector3(sx, SPRING - 0.34, z), PackedVector2Array([Vector2(0.16, 0.0), Vector2(0.27, 0.2), Vector2(0.3, 0.34)]), 10)
			k.tint = Color(1, 1, 1)
		for i in edges.size() - 1:
			_aisle_bay(s, edges[i], edges[i + 1], i == edges.size() - 2)
		k.commit(hall, true, "HallAisle%s" % ("E" if s > 0 else "W"))

## One bay of an aisle (side s, between z = za > zb): a pointed rib vault, the crossing of an arch across the aisle and an arch
## along it, springing from the arcade capitals and the wall shafts. `chapel` = the north bay, which runs in behind the apse.
func _aisle_bay(s: float, za: float, zb: float, chapel: bool) -> void:
	var xi := 2.2 if chapel else NAVE_X + WALL_T * 0.5
	var xo := OUT_X
	var cx := s * (xi + xo) * 0.5
	var hsx := (xo - xi) * 0.5
	var cz := (za + zb) * 0.5
	var hsz := (za - zb) * 0.5
	var rise := AISLE_APEX - SPRING
	var tuck := 0.3 # the web runs on into the walls
	var z_lo := zb - (tuck if zb <= Z_NN + 0.01 else 0.0)
	var z_hi := za + (tuck if za >= Z_S - 0.01 else 0.0)
	var hgt := func(x: float, z: float) -> float:
		return SPRING + maxf(arc_y(x - cx, hsx, rise), arc_y(z - cz, hsz, rise))
	var f := func(u: float, v: float) -> Vector3:
		var x := cx + lerpf(-hsx - tuck, hsx + tuck, u)
		var z := lerpf(z_lo, z_hi, v)
		return Vector3(x, float(hgt.call(x, z)), z)
	k.tint = Color(0.5, 0.48, 0.52)
	k.surf(&"kh_rubble", 14, 14, f, Vector2(3.0, 3.0), Vector3(cx, 1.0e5, cz))
	# Arch across the aisle at each end of the bay.
	for z: float in ([za, zb] if za >= Z_S - 0.01 else [zb]):
		var pts := PackedVector3Array()
		for i in 15:
			var x := cx + lerpf(-hsx, hsx, float(i) / 14.0)
			pts.append(Vector3(x, SPRING + arc_y(x - cx, hsx, rise) - 0.12, z))
		k.tint = _tint(0.6, 0.78)
		k.tube(&"kh_stone", pts, 0.15, 0.15, 6)
	# Wall arches along the aisle on both sides.
	for sd: float in [-1.0, 1.0]:
		var pts := PackedVector3Array()
		for i in 15:
			var z := lerpf(zb, za, float(i) / 14.0)
			pts.append(Vector3(cx + sd * (hsx - 0.06), SPRING + arc_y(z - cz, hsz, rise) - 0.08, z))
		k.tint = _tint(0.6, 0.76)
		k.tube(&"kh_stone", pts, 0.1, 0.1, 6)
	# Diagonal ribs along the groins, meeting at a carved boss.
	for sxd: float in [-1.0, 1.0]:
		for szd: float in [-1.0, 1.0]:
			var pts := PackedVector3Array()
			for i in 11:
				var t := float(i) / 10.0
				var x := cx + sxd * hsx * (1.0 - t)
				var z := cz + szd * hsz * (1.0 - t)
				pts.append(Vector3(x, float(hgt.call(x, z)) - 0.1, z))
			k.tint = _tint(0.58, 0.76)
			k.tube(&"kh_stone", pts, 0.11, 0.11, 6)
	k.tint = Color(0.5, 0.47, 0.44)
	k.lathe(&"kh_stone", Vector3(cx, AISLE_APEX - 0.4, cz), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.16, 0.04), Vector2(0.27, 0.16), Vector2(0.3, 0.3), Vector2(0.22, 0.38)]), 10)
	k.tint = Color(1, 1, 1)

# ---------------------------------------------------------------- north end: chapels, exit, apse

func _north_end() -> void:
	# North wall of the chapels, both sides; the EXIT door is in the west corner room.
	for s: float in [-1.0, 1.0]:
		var z := Z_NN - WALL_T * 0.5
		var xa := s * 2.2
		var xb := s * (OUT_X + WALL_T)
		var opens: Array = []
		if s < 0:
			opens.append({"c": absf(EXIT_X), "w": 2.5, "sill": 0.0, "apex": 4.7})
		else:
			opens.append({"c": 12.0, "w": 1.6, "sill": 2.4, "apex": 6.4})
		_wall(Vector3(xa, 0, z), Vector3(xb, 0, z), 0.0, AISLE_WALL_H, WALL_T, opens, absf(xa))
		if s > 0:
			_window(Vector3(12.0, 0, z), Vector3(0, 0, 1), 1.6, 2.4, 6.4, WALL_T, 0.68, true, false)
			_solid_box(Vector3((xa + xb) * 0.5, AISLE_WALL_H * 0.5, z), Vector3(absf(xb - xa), AISLE_WALL_H, WALL_T))
		else:
			# Collider in two pieces either side of the door.
			var d0 := absf(EXIT_X) - 1.25
			var d1 := absf(EXIT_X) + 1.25
			_solid_box(Vector3(-(2.2 + d0) * 0.5, AISLE_WALL_H * 0.5, z), Vector3(d0 - 2.2, AISLE_WALL_H, WALL_T))
			_solid_box(Vector3(-(d1 + OUT_X + WALL_T) * 0.5, AISLE_WALL_H * 0.5, z), Vector3(OUT_X + WALL_T - d1, AISLE_WALL_H, WALL_T))
			_solid_box(Vector3(EXIT_X, (4.7 + AISLE_WALL_H) * 0.5, z), Vector3(2.6, AISLE_WALL_H - 4.7, WALL_T))
		# Low cross wall splitting the corner room from the altar / organ chapel.
		_box(&"kh_stone", Vector3(s * 9.8, 2.2, Z_NN + 1.2), Vector3(0.6, 4.4, 2.4), Basis.IDENTITY, 0.04, _tint(0.58, 0.8))
		_box(&"kh_stone", Vector3(s * 9.8, 4.55, Z_NN + 1.2), Vector3(0.75, 0.3, 2.55), Basis.IDENTITY, 0.04, _tint(0.6, 0.78))
		_solid_box(Vector3(s * 9.8, 2.2, Z_NN + 1.2), Vector3(0.6, 4.4, 2.4))
	_exit_door()

func _exit_door() -> void:
	var z := Z_NN - WALL_T * 0.5
	var x := EXIT_X
	# Vestibule behind the door: a short dark passage to the next car's gangway.
	k.tint = Color(0.4, 0.38, 0.42)
	k.box(&"kh_stone", Vector3(x, -0.07, z - 2.2), Vector3(3.2, 0.14, 3.6), Basis.IDENTITY, 0, 0.02)
	for sd: float in [-1.0, 1.0]:
		k.box(&"kh_stone", Vector3(x + sd * 1.6, 2.6, z - 2.2), Vector3(0.4, 5.2, 3.6), Basis.IDENTITY, 0, 0.03)
	k.box(&"kh_stone", Vector3(x, 5.2, z - 2.2), Vector3(3.6, 0.4, 3.6), Basis.IDENTITY, 0, 0.03)
	k.box(&"iron", Vector3(x, 2.4, z - 3.9), Vector3(3.0, 4.8, 0.2), Basis.IDENTITY, 0, 0.03)
	k.tint = Color(1, 1, 1)
	for sd: float in [-1.0, 1.0]:
		_solid_box(Vector3(x + sd * 1.6, 2.6, z - 2.2), Vector3(0.4, 5.2, 3.6))
	_solid_box(Vector3(x, 2.4, z - 3.9), Vector3(3.0, 4.8, 0.2))
	exit_light = OmniLight3D.new()
	exit_light.light_color = Color(0.7, 0.3, 1.0)
	exit_light.light_energy = 0.5
	exit_light.omni_range = 4.5
	exit_light.position = Vector3(x, 2.6, z - 2.0)
	hall.add_child(exit_light)
	# Two iron-banded oak leaves on pivots at the jambs, closed; a violet seal runs across them while the knight lives.
	exit_seal_mat = StandardMaterial3D.new()
	exit_seal_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	exit_seal_mat.albedo_color = Color(1.2, 0.35, 2.4)
	var spring := 4.7 - 0.866 * 2.5
	for sd: float in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.name = "ExitLeaf%s" % ("R" if sd > 0 else "L")
		pivot.position = Vector3(x + sd * 1.22, 0.0, z + 0.05)
		hall.add_child(pivot)
		var lk := Kit.new()
		lk.tint = Color(0.55, 0.42, 0.32)
		for i in 5:
			var px := -sd * (0.12 + 0.24 * i)
			var top := spring + head_half(2.5, 4.7 - spring, 0.0) * 0.0
			var hh := spring + sqrt(maxf(0.0, 1.0 - pow(absf(absf(px) - 1.22) / 1.22, 2.0))) * (4.7 - spring) * 0.95 if true else top
			lk.box(&"timber", Vector3(px, hh * 0.5, 0.0), Vector3(0.23, hh, 0.12), Basis.IDENTITY, 1, 0.012)
		lk.tint = Color(0.5, 0.48, 0.5)
		for y: float in [0.6, 1.9, 3.1]:
			lk.box(&"iron", Vector3(-sd * 0.62, y, 0.075), Vector3(1.18, 0.1, 0.03), Basis.IDENTITY, 0, 0.008)
			for i in 4:
				lk.ball(&"iron", Vector3(-sd * (0.15 + 0.3 * i), y, 0.095), Vector3(0.025, 0.025, 0.015), 6, 3)
		lk.ring(&"iron", Vector3(-sd * 1.0, 1.35, 0.13), Vector3(0, 0, 1), 0.1, 0.018, 12, 4)
		lk.commit(pivot, true, "ExitLeaf")
		var seal := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(1.1, 0.05, 0.01)
		seal.mesh = sb
		seal.material_override = exit_seal_mat
		seal.position = Vector3(-sd * 0.62, 1.35, 0.09)
		seal.rotation.z = sd * 0.5
		pivot.add_child(seal)
		var seal2 := seal.duplicate() as MeshInstance3D
		seal2.rotation.z = -sd * 0.5
		pivot.add_child(seal2)
		exit_doors.append(pivot)
	exit_center = w(Vector3(x, 0.0, z))
	exit_label_pos = w(Vector3(x, 5.6, z + 0.6))
	exit_yaw = 0.0

func _apse() -> void:
	var c := Vector3(0, 0, Z_N)
	var n := 7
	var corners: Array[Vector3] = []
	for i in n + 1:
		var th := PI * float(i) / n
		corners.append(c + Vector3(cos(th), 0, -sin(th)) * APSE_R)
	for i in n:
		var a := corners[i]
		var b := corners[i + 1]
		var mid := (a + b) * 0.5
		var outward := (mid - c).normalized()
		outward.y = 0.0
		var opens: Array = []
		var has_window := i >= 2 and i <= 4
		var length := a.distance_to(b)
		if has_window:
			opens.append({"c": length * 0.5, "w": 1.6 if i != 3 else 1.8, "sill": 3.0, "apex": 10.0 if i != 3 else 10.8})
		var off := outward * WALL_T * 0.5
		_wall(a + off, b + off, 0.0, APSE_H, WALL_T, opens, 0.0, true)
		if has_window:
			_window(mid + off, -outward, 1.6 if i != 3 else 1.8, 3.0, 10.0 if i != 3 else 10.8, WALL_T, [0.15, 0.4, 0.05][i - 2], true, i == 3)
	# Corner shafts and the ribbed half-dome.
	var top := APSE_H + 4.4
	for i in range(1, n):
		var p := corners[i]
		k.tint = _tint(0.64, 0.84)
		k.cyl(&"kh_stone", p, p + Vector3(0, APSE_H, 0), 0.17, 0.17, 8, true)
	for i in n + 1:
		var th := PI * float(i) / n
		var pts := PackedVector3Array()
		for j in 13:
			var ph := PI * 0.5 * float(j) / 12.0
			pts.append(c + Vector3(cos(th) * APSE_R * cos(ph), APSE_H + (top - APSE_H) * sin(ph) - 0.1, -sin(th) * APSE_R * cos(ph)) * 0.985)
		k.tint = _tint(0.6, 0.76)
		k.tube(&"kh_stone", pts, 0.14, 0.14, 6)
	var f := func(u: float, v: float) -> Vector3:
		var th := PI * u
		var ph := PI * 0.5 * (0.02 + 0.98 * v)
		return c + Vector3(cos(th) * APSE_R * cos(ph), APSE_H + (top - APSE_H) * sin(ph), -sin(th) * APSE_R * cos(ph))
	k.tint = Color(0.46, 0.44, 0.5)
	k.surf(&"kh_rubble", 21, 10, f, Vector2(6.0, 3.0), c + Vector3(0, 1.0e5, 0))
	# Wall plate ring at the springing.
	for i in n:
		var a := corners[i]
		var b := corners[i + 1]
		var d := b - a
		_box(&"kh_stone", (a + b) * 0.5 + (((a + b) * 0.5) - c).normalized() * 0.3 + Vector3(0, APSE_H + 0.15, 0), Vector3(d.length() + 0.2, 0.3, 0.7), _yaw_basis(d.normalized()), 0.03, _tint(0.6, 0.76))
	# Chancel wall above the apse opening, closing the nave vault.
	_wall(Vector3(-NAVE_X - 0.5, 0, Z_N - 0.2), Vector3(NAVE_X + 0.5, 0, Z_N - 0.2), APSE_H, CLER_TOP + VAULT_RISE + 0.5, 0.8, [{"c": NAVE_X + 0.5, "w": APSE_R * 2.0, "sill": 0.0, "spring": APSE_H, "apex": top}], 0.0)
	k.tint = Color(1, 1, 1)

func _south_end() -> void:
	# Cold storm light spills in through the open doors and down the first bays of the nave, so the way in is readable.
	var door_light := SpotLight3D.new()
	door_light.name = "DoorLight"
	door_light.light_color = Color(0.74, 0.8, 1.0)
	door_light.light_energy = 8.0
	door_light.spot_range = 30.0
	door_light.spot_angle = 36.0
	door_light.spot_angle_attenuation = 0.8
	door_light.spot_attenuation = 0.35
	door_light.light_volumetric_fog_energy = 1.0
	door_light.shadow_enabled = true
	var door_from := Vector3(0.0, 3.6, Z_S + 1.6)
	door_light.transform = Transform3D(Basis.looking_at(Vector3(0.0, 0.4, Z_S - 10.0) - door_from, Vector3.UP), door_from)
	hall.add_child(door_light)
	var z := Z_S + WALL_T * 0.5
	var opens: Array = [
		{"c": OUT_X + WALL_T, "w": 3.2, "sill": 0.0, "apex": 5.9},
		{"c": OUT_X + WALL_T - 9.6, "w": 1.8, "sill": 2.2, "apex": 6.4},
		{"c": OUT_X + WALL_T + 9.6, "w": 1.8, "sill": 2.2, "apex": 6.4},
	]
	_wall(Vector3(-OUT_X - WALL_T, 0, z), Vector3(OUT_X + WALL_T, 0, z), 0.0, AISLE_WALL_H, WALL_T, opens, 0.0)
	_window(Vector3(-9.6, 0, z), Vector3(0, 0, -1), 1.8, 2.2, 6.4, WALL_T, 0.25, true, false)
	_window(Vector3(9.6, 0, z), Vector3(0, 0, -1), 1.8, 2.2, 6.4, WALL_T, 0.6, true, false)
	# Gable over the nave with a tall west lancet.
	_wall(Vector3(-NAVE_X - 0.5, 0, z), Vector3(NAVE_X + 0.5, 0, z), AISLE_WALL_H, CLER_TOP + VAULT_RISE + 0.5, WALL_T, [{"c": NAVE_X + 0.5, "w": 3.0, "sill": 13.2, "apex": 21.6}], 0.0)
	_window(Vector3(0, 0, z), Vector3(0, 0, -1), 3.0, 13.2, 21.6, WALL_T, 0.2, true, false)
	_solid_box(Vector3(-(OUT_X + 1.6 + 1.6) * 0.5 - 0.0, 6.0, z), Vector3(OUT_X + WALL_T - 1.6, 12.0, WALL_T))
	_solid_box(Vector3((OUT_X + 1.6 + 1.6) * 0.5, 6.0, z), Vector3(OUT_X + WALL_T - 1.6, 12.0, WALL_T))
	_solid_box(Vector3(0, 1.5, z + 0.2), Vector3(3.4, 3.0, 0.4)) # nobody walks back out into the storm
	_solid_box(Vector3(0, 8.5, z), Vector3(3.4, 6.0, WALL_T))
	# The great doors, thrown open outward (the way Space Nomad came in), with snow driving through.
	for sd: float in [-1.0, 1.0]:
		var hinge := Vector3(sd * 1.6, 0.0, z + 0.55)
		var lk := Kit.new()
		lk.xf = Transform3D(Basis(Vector3.UP, sd * -1.15), hinge)
		lk.tint = Color(0.5, 0.38, 0.28)
		for i in 7:
			var px := -sd * (0.11 + 0.225 * i)
			lk.box(&"timber", Vector3(px, 2.45, 0.0), Vector3(0.22, 4.9, 0.14), Basis.IDENTITY, 1, 0.012)
		lk.tint = Color(0.5, 0.48, 0.5)
		for y: float in [0.7, 2.4, 4.1]:
			lk.box(&"iron", Vector3(-sd * 0.8, y, 0.085), Vector3(1.55, 0.12, 0.03), Basis.IDENTITY, 0, 0.008)
		lk.commit(hall, true, "SouthDoor")
	_snow_in(Vector3(0, 2.4, z + 0.4), Vector3(0, 0, -1), Vector3(1, 0, 0), 3.0, 2.2, 1.0)
	for i in 5:
		k.tint = Color(0.78, 0.82, 0.92)
		k.ball(&"kh_snow", Vector3(rng.randf_range(-1.5, 1.5), 0.0, Z_S - rng.randf_range(0.1, 1.5)), Vector3(rng.randf_range(0.4, 0.8), rng.randf_range(0.05, 0.11), rng.randf_range(0.3, 0.5)), 10, 5, Basis(Vector3.UP, rng.randf() * TAU))
	k.tint = Color(1, 1, 1)

# ---------------------------------------------------------------- pews

func _pews() -> void:
	var kinds := [0, 1, 0, 0, 2, 0, 1, 0, 0, 2, 0, 0, 1, 0]
	var idx := 0
	for s: float in [-1.0, 1.0]:
		for z: float in PEW_Z:
			var cx := s * (PEW_X0 + PEW_X1) * 0.5
			var kind: int = kinds[idx % kinds.size()]
			idx += 1
			_pew(Vector3(cx, 0, z), PEW_X1 - PEW_X0, kind, s)
			_solid_box(Vector3(cx, 0.5, z + 0.02), Vector3(PEW_X1 - PEW_X0 + 0.1, 1.0, 0.72))
		var zmin: float = PEW_Z[PEW_Z.size() - 1] - 0.5
		var zmax: float = PEW_Z[0] + 0.5
		var x0 := PEW_X0 if s > 0 else -PEW_X1
		obstacle_rects.append(Rect2(Vector2(x0 - 0.3, zmin) * arena_scale, Vector2(PEW_X1 - PEW_X0 + 0.6, zmax - zmin) * arena_scale))

## One oak pew facing north (-z) centred on `c`: carved bench ends with poppyhead finials, seat on rails, a raked two-board back
## with a hymn-book shelf behind, and a kneeler in front. kind 1: back smashed through; kind 2: seat snapped and sagging.
func _pew(c: Vector3, length: float, kind: int, s: float) -> void:
	var keep := k.xf
	k.xf = Transform3D(Basis.IDENTITY, c)
	var wood := Color(0.52, 0.4, 0.3) * rng.randf_range(0.85, 1.05)
	var hl := length * 0.5
	for e: float in [-1.0, 1.0]:
		var ex := e * (hl - 0.035)
		k.tint = wood * 0.92
		k.box(&"timber", Vector3(ex, 0.48, 0.0), Vector3(0.07, 0.96, 0.66), Basis.IDENTITY, 1, 0.015)
		k.tint = wood * 0.55
		for f: float in [-1.0, 1.0]:
			k.box(&"timber", Vector3(ex + f * 0.037, 0.5, 0.0), Vector3(0.008, 0.5, 0.32), Basis.IDENTITY, 1, 0.0)
		k.tint = wood
		k.lathe(&"timber", Vector3(ex, 0.96, 0.18), PackedVector2Array([Vector2(0.05, 0.0), Vector2(0.06, 0.04), Vector2(0.035, 0.08), Vector2(0.07, 0.14), Vector2(0.04, 0.2), Vector2(0.0, 0.26)]), 8)
	k.tint = wood
	if kind == 2:
		var mid := rng.randf_range(-0.3, 0.3)
		for side: float in [-1.0, 1.0]:
			var piece := (hl - absf(mid - side * hl)) * 1.0
			var px := (mid + side * hl) * 0.5
			var drop := 0.14
			k.box(&"timber", Vector3(px, 0.45 - drop * 0.5, -0.02), Vector3(absf(side * hl - mid) - 0.02, 0.06, 0.42), Basis(Vector3(0, 0, 1), side * -0.16), 0, 0.01)
			piece = piece
	else:
		k.box(&"timber", Vector3(0, 0.45, -0.02), Vector3(length - 0.07, 0.06, 0.42), Basis.IDENTITY, 0, 0.012)
	k.tint = wood * 0.85
	for rz: float in [-0.2, 0.17]:
		k.box(&"timber", Vector3(0, 0.38, rz), Vector3(length - 0.1, 0.08, 0.05), Basis.IDENTITY, 0, 0.01)
	var rake := Basis(Vector3.RIGHT, -0.14)
	k.tint = wood
	if kind == 1:
		var brk := rng.randf_range(-0.4, 0.2)
		k.box(&"timber", Vector3(0, 0.62, 0.23), Vector3(length - 0.07, 0.15, 0.035), rake, 0, 0.01)
		k.box(&"timber", Vector3((-hl + brk) * 0.5, 0.84, 0.25), Vector3(brk + hl - 0.04, 0.15, 0.035), rake, 0, 0.01)
		k.box(&"timber", Vector3(brk + 0.5, 0.74, 0.32), Vector3(0.9, 0.14, 0.035), Basis.from_euler(Vector3(-0.5, 0.2, -0.45)), 0, 0.01)
		for i in 4:
			k.box(&"timber", Vector3(brk + rng.randf_range(-0.05, 0.08), 0.82 + rng.randf_range(-0.04, 0.05), 0.25), Vector3(0.18, 0.025, 0.02), Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf() * 2.0)), 0, 0.0)
		k.box(&"timber", Vector3(rng.randf_range(-0.4, 0.4), 0.02, 0.7), Vector3(1.3, 0.035, 0.15), Basis(Vector3.UP, rng.randf_range(-0.6, 0.6)), 0, 0.01)
	else:
		k.box(&"timber", Vector3(0, 0.62, 0.23), Vector3(length - 0.07, 0.15, 0.035), rake, 0, 0.01)
		k.box(&"timber", Vector3(0, 0.84, 0.26), Vector3(length - 0.07, 0.15, 0.035), rake, 0, 0.01)
		k.box(&"timber", Vector3(0, 0.95, 0.28), Vector3(length - 0.03, 0.06, 0.09), Basis.IDENTITY, 0, 0.015)
	k.tint = wood * 0.8
	k.box(&"timber", Vector3(0, 0.76, 0.33), Vector3(length - 0.12, 0.025, 0.12), Basis.IDENTITY, 0, 0.006)
	k.box(&"timber", Vector3(0, 0.12, -0.44), Vector3(length - 0.14, 0.07, 0.16), Basis.IDENTITY, 0, 0.012)
	k.tint = Color(1, 1, 1)
	k.xf = keep
	# Loose planks and splinters about the floor near broken pews.
	if kind != 0:
		for i in 2:
			k.tint = wood * 0.85
			var p := c + Vector3(rng.randf_range(-hl, hl), 0.02, rng.randf_range(0.7, 1.1))
			k.box(&"timber", p, Vector3(rng.randf_range(0.5, 1.1), 0.03, 0.13), Basis(Vector3.UP, rng.randf() * TAU), 0, 0.008)
		k.tint = Color(1, 1, 1)
	s = s

# ---------------------------------------------------------------- altar chapel, organ

func _altar_chapel() -> void:
	var a := Vector3(-7.6, 0.0, Z_NN + 0.9)
	# Stone altar with a moulded mensa and a frayed crimson frontal.
	_box(&"kh_stone", a + Vector3(0, 0.12, 0), Vector3(2.5, 0.24, 1.25), Basis.IDENTITY, 0.03, _tint(0.55, 0.7))
	_box(&"kh_stone", a + Vector3(0, 0.6, 0), Vector3(2.1, 0.75, 0.9), Basis.IDENTITY, 0.03, _tint(0.6, 0.78))
	_box(&"kh_stone", a + Vector3(0, 1.03, 0), Vector3(2.35, 0.12, 1.1), Basis.IDENTITY, 0.03, _tint(0.62, 0.8))
	k.tint = Color(0.45, 0.06, 0.08)
	k.box(&"cloth", a + Vector3(0, 0.78, 0.57), Vector3(1.9, 0.5, 0.02), Basis.IDENTITY, 0, 0.0)
	k.box(&"cloth", a + Vector3(0, 1.1, 0.05), Vector3(2.2, 0.015, 1.08), Basis.IDENTITY, 0, 0.0)
	k.tint = Color(0.8, 0.62, 0.28)
	k.box(&"cloth", a + Vector3(0, 0.98, 0.585), Vector3(1.9, 0.06, 0.012), Basis.IDENTITY, 0, 0.0)
	k.tint = Color(1, 1, 1)
	_solid_box(a + Vector3(0, 0.55, 0), Vector3(2.5, 1.1, 1.25))
	_ob(a.x, a.z, 1.4)
	# Open book on a little stand, a gilt chalice, candles.
	_book(a + Vector3(0.15, 1.12, 0.05), 0.0, 0.42)
	k.tint = Color(0.85, 0.66, 0.3)
	k.lathe(&"gold", a + Vector3(-0.5, 1.12, 0.1), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.07, 0.0), Vector2(0.07, 0.015), Vector2(0.015, 0.04), Vector2(0.012, 0.12), Vector2(0.03, 0.14), Vector2(0.055, 0.2), Vector2(0.05, 0.24)]), 12)
	k.tint = Color(1, 1, 1)
	for i in 5:
		var px := -0.95 + i * 0.12 if i < 3 else 0.75 + (i - 3) * 0.16
		_candle(a + Vector3(px, 1.12, rng.randf_range(-0.25, 0.1)), rng.randf_range(0.1, 0.28))
	for sd: float in [-1.0, 1.0]:
		_candlestick(a + Vector3(sd * 1.0, 1.12, -0.25), 0.55)
	_light(a + Vector3(0, 1.8, 0.4), Color(1.0, 0.62, 0.3), 1.3, 6.0)
	# Lectern: carved oak pedestal and slanted desk with a great book.
	var l := Vector3(-5.4, 0.0, Z_NN + 3.3)
	k.tint = Color(0.48, 0.36, 0.27)
	k.lathe(&"timber", l, PackedVector2Array([Vector2(0.32, 0.0), Vector2(0.32, 0.08), Vector2(0.18, 0.14), Vector2(0.1, 0.3), Vector2(0.08, 0.9), Vector2(0.12, 0.98), Vector2(0.16, 1.05)]), 10)
	k.box(&"timber", l + Vector3(0, 1.12, 0), Vector3(0.62, 0.05, 0.46), Basis(Vector3.RIGHT, 0.38) * Basis(Vector3.UP, 0.0), 0, 0.012)
	k.box(&"timber", l + Vector3(0, 1.06, 0.2), Vector3(0.62, 0.05, 0.05), Basis.IDENTITY, 0, 0.01)
	k.tint = Color(1, 1, 1)
	_book(l + Vector3(0, 1.16, 0.0), 0.38, 0.5)
	_solid_cyl(l, 0.35, 1.2)
	_ob(l.x, l.z, 0.5)

func _book(p: Vector3, tilt: float, size: float) -> void:
	var b := Basis(Vector3.RIGHT, tilt)
	for sd: float in [-1.0, 1.0]:
		var pb := b * Basis(Vector3(0, 0, 1), sd * -0.12)
		k.tint = Color(0.35, 0.08, 0.07)
		k.box(&"leather", p + b * Vector3(sd * size * 0.26, 0.012, 0), Vector3(size * 0.5, 0.015, size * 0.68), pb, 0, 0.004)
		k.tint = Color(0.92, 0.86, 0.72)
		k.box(&"kh_page", p + b * Vector3(sd * size * 0.25, 0.04, 0), Vector3(size * 0.46, 0.04, size * 0.64), pb, 0, 0.004)
	k.tint = Color(1, 1, 1)

func _candle(p: Vector3, h: float) -> void:
	k.tint = Color(rng.randf_range(0.82, 0.95), rng.randf_range(0.76, 0.86), rng.randf_range(0.6, 0.72))
	var r := rng.randf_range(0.028, 0.045)
	k.cyl(&"kh_wax", p, p + Vector3(0, h, 0), r, r * 0.95, 8, true)
	for i in 2:
		var a := rng.randf() * TAU
		k.ball(&"kh_wax", p + Vector3(cos(a) * r, h - rng.randf_range(0.02, h * 0.6), sin(a) * r), Vector3(0.012, rng.randf_range(0.02, 0.05), 0.012), 5, 3)
	k.tint = Color(0.05, 0.04, 0.03)
	k.cyl(&"dark", p + Vector3(0, h, 0), p + Vector3(0, h + 0.02, 0), 0.004, 0.003, 4, false)
	k.tint = Color(1, 1, 1)
	_flame(p + Vector3(0, h + 0.005, 0), 0.09)

func _candlestick(p: Vector3, h: float) -> void:
	k.tint = Color(0.8, 0.62, 0.3)
	k.lathe(&"brass", p, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.11, 0.0), Vector2(0.11, 0.02), Vector2(0.05, 0.06), Vector2(0.025, 0.1), Vector2(0.02, h * 0.5), Vector2(0.04, h * 0.55), Vector2(0.02, h * 0.6), Vector2(0.02, h - 0.03), Vector2(0.06, h - 0.01), Vector2(0.05, h)]), 10)
	k.tint = Color(1, 1, 1)
	_candle(p + Vector3(0, h, 0), rng.randf_range(0.18, 0.3))

func _organ() -> void:
	var o := Vector3(7.8, 0.0, Z_NN + 0.75)
	var keep := k.xf
	k.xf = Transform3D(Basis.IDENTITY, o)
	var wood := Color(0.42, 0.3, 0.22)
	# Case and console.
	k.tint = wood
	k.box(&"timber", Vector3(0, 0.75, 0), Vector3(3.6, 1.5, 1.1), Basis.IDENTITY, 0, 0.02)
	k.box(&"timber", Vector3(0, 1.55, 0.05), Vector3(3.8, 0.12, 1.25), Basis.IDENTITY, 0, 0.02)
	k.box(&"timber", Vector3(0, 0.95, 0.75), Vector3(1.8, 0.1, 0.5), Basis.IDENTITY, 0, 0.015)
	k.box(&"timber", Vector3(0, 1.2, 0.62), Vector3(1.8, 0.4, 0.06), Basis(Vector3.RIGHT, -0.3), 0, 0.01)
	for mi in 2:
		var ky := 1.0 + mi * 0.11
		var kz := 0.82 - mi * 0.1
		k.tint = Color(0.9, 0.85, 0.72)
		k.box(&"bone", Vector3(0, ky, kz), Vector3(1.5, 0.025, 0.16), Basis.IDENTITY, 0, 0.003)
		k.tint = Color(0.08, 0.07, 0.07)
		for i in 21:
			if i % 7 == 2 or i % 7 == 6:
				continue
			k.box(&"dark", Vector3(-0.72 + i * 0.07, ky + 0.02, kz - 0.03), Vector3(0.035, 0.02, 0.09), Basis.IDENTITY, 0, 0.003)
	# Stop knobs either side of the manuals.
	for sd: float in [-1.0, 1.0]:
		for i in 6:
			k.tint = Color(0.88, 0.82, 0.7)
			k.cyl(&"bone", Vector3(sd * (0.98 + (i % 2) * 0.12), 1.12 + (i / 2) * 0.1, 0.66), Vector3(sd * (0.98 + (i % 2) * 0.12), 1.12 + (i / 2) * 0.1, 0.74), 0.025, 0.03, 6, true)
	# Bench.
	k.tint = wood * 0.9
	k.box(&"timber", Vector3(0, 0.5, 1.45), Vector3(1.6, 0.07, 0.38), Basis.IDENTITY, 0, 0.012)
	for sd: float in [-1.0, 1.0]:
		k.box(&"timber", Vector3(sd * 0.72, 0.25, 1.45), Vector3(0.06, 0.5, 0.34), Basis.IDENTITY, 1, 0.01)
	# Pipe facade: a central flat in a V and two towers, tin pipes with dark mouths, a carved crown.
	var pipe_col := Color(0.62, 0.62, 0.66)
	for i in 13:
		var t := absf(float(i) - 6.0) / 6.0
		var ph := lerpf(2.2, 4.4, t)
		var px := -1.3 + i * (2.6 / 12.0)
		_pipe(Vector3(px, 1.62, -0.15), ph, 0.075 + t * 0.03, pipe_col)
	for sd: float in [-1.0, 1.0]:
		k.tint = wood
		k.box(&"timber", Vector3(sd * 1.65, 3.4, -0.15), Vector3(0.12, 3.7, 0.8), Basis.IDENTITY, 1, 0.015)
		for i in 5:
			var ph := 4.6 - absf(float(i) - 2.0) * 0.35
			_pipe(Vector3(sd * (1.85 + i * 0.17), 1.62, -0.2), ph, 0.08, pipe_col * 0.95)
		k.tint = wood
		k.box(&"timber", Vector3(sd * 2.2, 0.8, -0.1), Vector3(0.8, 1.6, 0.9), Basis.IDENTITY, 0, 0.02)
		k.box(&"timber", Vector3(sd * 2.2, 6.5, -0.2), Vector3(0.95, 0.2, 0.8), Basis.IDENTITY, 0, 0.02)
		k.lathe(&"timber", Vector3(sd * 2.2, 6.6, -0.2), PackedVector2Array([Vector2(0.18, 0.0), Vector2(0.12, 0.2), Vector2(0.05, 0.55), Vector2(0.0, 0.75)]), 8)
	k.tint = wood
	k.box(&"timber", Vector3(0, 6.1, -0.15), Vector3(3.4, 0.22, 0.75), Basis.IDENTITY, 0, 0.02)
	k.lathe(&"timber", Vector3(0, 6.2, -0.15), PackedVector2Array([Vector2(0.22, 0.0), Vector2(0.14, 0.3), Vector2(0.06, 0.7), Vector2(0.0, 1.0)]), 8)
	k.tint = Color(1, 1, 1)
	k.xf = keep
	_solid_box(o + Vector3(0, 1.0, 0), Vector3(5.0, 2.0, 1.3))
	_solid_box(o + Vector3(0, 0.3, 1.45), Vector3(1.6, 0.6, 0.4))
	_ob(o.x, o.z + 0.4, 2.4)

func _pipe(base: Vector3, h: float, r: float, col: Color) -> void:
	k.tint = col
	k.cyl(&"steel", base, base + Vector3(0, 0.35, 0), r * 0.25, r, 10, false)
	k.cyl(&"steel", base + Vector3(0, 0.35, 0), base + Vector3(0, h, 0), r, r, 10, true)
	k.tint = Color(0.04, 0.035, 0.03)
	k.box(&"dark", base + Vector3(0, 0.55, r * 0.92), Vector3(r * 1.1, r * 1.3, 0.01), Basis.IDENTITY, 0, 0.0)
	k.tint = Color(1, 1, 1)

# ---------------------------------------------------------------- candelabras, sconces

func _lighting_props() -> void:
	for p: Vector3 in [Vector3(-4.6, 0, DAIS_Z + 4.2), Vector3(4.6, 0, DAIS_Z + 4.2), Vector3(-9.6, 0, Z_NN + 1.0), Vector3(5.6, 0, Z_NN + 1.3), Vector3(10.6, 0, Z_NN + 1.6), Vector3(-3.0, 0, Z_S - 1.4), Vector3(3.0, 0, Z_S - 1.4), Vector3(-12.6, 0, 18.4), Vector3(12.6, 0, -18.6)]:
		_candelabra(p)
	# Candle sconces on the piers, facing the nave and the aisles.
	for s: float in [-1.0, 1.0]:
		for z: float in [16.0, 8.0, 0.0, -8.0]:
			_sconce(Vector3(s * (NAVE_X - 0.95), 3.3, z), Vector3(-s, 0, 0))
		for z: float in [8.0, -8.0]:
			_sconce(Vector3(s * (NAVE_X + 0.95), 3.3, z), Vector3(s, 0, 0))
		for z: float in [16.0, 0.0, -16.0]:
			_sconce(Vector3(s * (OUT_X - 1.8 - 0.05), 3.1, z), Vector3(-s, 0, 0))

## Wrought-iron floor candelabrum: tripod feet, a knopped stem and five arms of guttering candles.
func _candelabra(p: Vector3) -> void:
	var h := 1.7
	k.tint = Color(0.45, 0.43, 0.45)
	for i in 3:
		var a := TAU * float(i) / 3.0 + 0.4
		var foot := p + Vector3(cos(a) * 0.38, 0.02, sin(a) * 0.38)
		k.tube(&"iron", PackedVector3Array([p + Vector3(0, 0.3, 0), p + Vector3(cos(a) * 0.2, 0.12, sin(a) * 0.2), foot]), 0.022, 0.018, 5)
		k.ball(&"iron", foot, Vector3(0.04, 0.025, 0.04), 6, 3)
	k.lathe(&"iron", p + Vector3(0, 0.28, 0), PackedVector2Array([Vector2(0.06, 0.0), Vector2(0.03, 0.06), Vector2(0.025, h * 0.45), Vector2(0.06, h * 0.48), Vector2(0.025, h * 0.52), Vector2(0.022, h - 0.35)]), 8)
	var top := p + Vector3(0, h - 0.1, 0)
	for i in 5:
		var a := TAU * float(i) / 5.0
		var r := 0.0 if i == 4 else 0.32
		var cp := top + Vector3(cos(a) * r, 0.0 if i < 4 else 0.12, sin(a) * r)
		if i < 4:
			k.tube(&"iron", PackedVector3Array([top + Vector3(0, -0.22, 0), top + Vector3(cos(a) * r * 0.55, -0.18, sin(a) * r * 0.55), cp - Vector3(0, 0.04, 0)]), 0.016, 0.016, 5)
		k.lathe(&"iron", cp - Vector3(0, 0.05, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.06, 0.02), Vector2(0.065, 0.05), Vector2(0.04, 0.05)]), 8)
		_candle(cp, rng.randf_range(0.12, 0.3))
	k.tint = Color(1, 1, 1)
	_light(top + Vector3(0, 0.45, 0), Color(1.0, 0.6, 0.28), 1.5, 6.5)
	_solid_cyl(p, 0.3, h)
	_ob(p.x, p.z, 0.45)

func _sconce(p: Vector3, out: Vector3) -> void:
	k.tint = Color(0.45, 0.43, 0.45)
	k.box(&"iron", p - out * 0.02, Vector3(0.06, 0.32, 0.18) if absf(out.x) > 0.5 else Vector3(0.18, 0.32, 0.06), Basis.IDENTITY, 0, 0.01)
	k.tube(&"iron", PackedVector3Array([p, p + out * 0.2 + Vector3(0, -0.08, 0), p + out * 0.34 + Vector3(0, 0.02, 0)]), 0.016, 0.016, 5)
	k.lathe(&"iron", p + out * 0.34, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.08, 0.02), Vector2(0.085, 0.05), Vector2(0.06, 0.05)]), 8)
	k.tint = Color(1, 1, 1)
	_candle(p + out * 0.34 + Vector3(0, 0.05, 0), rng.randf_range(0.14, 0.26))
	_light(p + out * 0.6 + Vector3(0, 0.4, 0), Color(1.0, 0.58, 0.26), 1.1, 5.0)

# ---------------------------------------------------------------- chains

func _chains() -> void:
	k.tint = Color(0.4, 0.38, 0.38)
	# Great chains drooping across the nave from pier to pier, as in the throne-room picture.
	for z: float in [8.0, 0.0, -8.0]:
		k.chain(Vector3(-NAVE_X + 0.6, 10.6, z), Vector3(NAVE_X - 0.6, 10.6, z), 2.4, 0.12, &"iron")
	k.chain(Vector3(-NAVE_X + 0.6, 9.8, 12.0), Vector3(-NAVE_X + 0.6, 10.2, 4.0), 1.6, 0.11, &"iron")
	k.chain(Vector3(NAVE_X - 0.6, 10.0, -4.0), Vector3(NAVE_X - 0.6, 9.6, -12.0), 1.8, 0.11, &"iron")
	# Hanging chains from the vault bosses; two still carry the iron rings of fallen chandeliers.
	var half := NAVE_X - WALL_T * 0.5
	for row: Array in [[4.0, 10.5, true], [-4.0, 12.5, false], [12.0, 13.0, false], [-12.0, 9.8, true]]:
		var z: float = row[0]
		var top := _vault_point(0.0, z, half, CLER_TOP, VAULT_RISE) - Vector3(0, 0.5, 0)
		var bottom := Vector3(rng.randf_range(-0.3, 0.3), float(row[1]), z)
		k.chain(top, bottom, 0.0, 0.11, &"iron")
		chandelier_hooks.append(bottom)
		if bool(row[2]):
			k.ring(&"iron", bottom + Vector3(0, -0.6, 0), Vector3.UP, 1.1, 0.05, 20, 6)
			for i in 4:
				var a := TAU * float(i) / 4.0
				k.tube(&"iron", PackedVector3Array([bottom, bottom + Vector3(cos(a) * 1.1, -0.6, sin(a) * 1.1)]), 0.02, 0.02, 4)
	# Aisle chains and a few lying on the floor.
	for s: float in [-1.0, 1.0]:
		k.chain(Vector3(s * 10.25, AISLE_APEX - 0.4, 4.0), Vector3(s * 10.3, 7.2, 4.0), 0.0, 0.09, &"iron")
		k.chain(Vector3(s * 10.25, AISLE_APEX - 0.4, -12.0), Vector3(s * 10.2, 6.3, -12.0), 0.0, 0.09, &"iron")
	for row: Array in [[Vector3(-4.8, 0.04, -9.2), Vector3(-2.6, 0.04, -7.8)], [Vector3(3.4, 0.04, 14.6), Vector3(5.2, 0.04, 16.8)], [Vector3(-9.4, 0.04, 9.6), Vector3(-7.6, 0.04, 11.4)]]:
		k.chain(row[0], row[1], 0.0, 0.09, &"iron")
	k.tint = Color(1, 1, 1)

# ---------------------------------------------------------------- debris

func _urn(pos: Vector3, kind: int, sc: float) -> void:
	var prof: PackedVector2Array
	match kind:
		0:
			prof = PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.16, 0.0), Vector2(0.24, 0.08), Vector2(0.33, 0.35), Vector2(0.35, 0.6), Vector2(0.3, 0.88), Vector2(0.2, 1.02), Vector2(0.15, 1.08), Vector2(0.17, 1.14), Vector2(0.19, 1.16), Vector2(0.13, 1.17)])
		1:
			prof = PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.18, 0.0), Vector2(0.32, 0.12), Vector2(0.4, 0.32), Vector2(0.38, 0.52), Vector2(0.26, 0.68), Vector2(0.2, 0.72), Vector2(0.23, 0.77), Vector2(0.16, 0.78)])
		_:
			prof = PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.17, 0.0), Vector2(0.28, 0.1), Vector2(0.36, 0.35), Vector2(0.37, 0.52)])
	var keep := k.xf
	k.xf = Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), pos)
	k.tint = Color(rng.randf_range(0.75, 1.0), rng.randf_range(0.7, 0.95), rng.randf_range(0.68, 0.9))
	k.lathe(M.CLAY, Vector3.ZERO, prof, 16)
	if kind == 2:
		k.lathe(M.CLAY_IN, Vector3.ZERO, prof, 16)
		for i in 9:
			var a := TAU * i / 9.0 + rng.randf() * 0.2
			var hgt := rng.randf_range(0.05, 0.3)
			k.box(M.CLAY, Vector3(cos(a) * 0.355, 0.52 + hgt * 0.5, sin(a) * 0.355), Vector3(0.035, hgt, 0.2), Basis(Vector3.UP, -a), 0, 0.01)
	k.tint = Color(1, 1, 1)
	k.xf = keep
	_solid_cyl(pos, 0.36 * sc, 1.1 * sc)
	_ob(pos.x, pos.z, 0.4 * sc + 0.15)

func _shards(pos: Vector3, n: int) -> void:
	for i in n:
		var p := pos + Vector3(rng.randf_range(-0.7, 0.7), 0.02, rng.randf_range(-0.7, 0.7))
		k.tint = Color(rng.randf_range(0.7, 0.95), rng.randf_range(0.65, 0.85), rng.randf_range(0.6, 0.8))
		k.box(M.CLAY, p, Vector3(rng.randf_range(0.1, 0.24), 0.025, rng.randf_range(0.06, 0.18)), Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))), 0, 0.008)
	k.tint = Color(1, 1, 1)

func _rubble_heap(c: Vector3, radius: float, height: float) -> void:
	var count := int(10 + radius * radius * 9.0)
	for i in count:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * radius
		var hh := height * (1.0 - d / radius) * rng.randf_range(0.5, 1.0)
		var sz := Vector3(rng.randf_range(0.18, 0.55), rng.randf_range(0.12, 0.32), rng.randf_range(0.15, 0.42))
		_box(&"kh_stone", c + Vector3(cos(a) * d, hh * 0.6 + sz.y * 0.3, sin(a) * d), sz, Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5))), 0.03, _tint(0.5, 0.82))
	for i in int(radius * 10.0):
		var a := rng.randf() * TAU
		var d := radius * rng.randf_range(0.7, 1.25)
		_box(&"kh_stone", c + Vector3(cos(a) * d, 0.03, sin(a) * d), Vector3(rng.randf_range(0.06, 0.16), 0.06, rng.randf_range(0.05, 0.14)), Basis.from_euler(Vector3(rng.randf(), rng.randf() * TAU, rng.randf())), 0.015, _tint(0.5, 0.75))
	_solid_cyl(c + Vector3(0, -0.1, 0), radius * 0.7, height + 0.1)
	_ob(c.x, c.z, radius * 0.85)

## A column fallen across the aisle in its drums, from its broken stump.
func _fallen_column(base: Vector3, dir: Vector3, n_drums: int) -> void:
	var r := 0.48
	_box(&"kh_stone", base + Vector3(0, 0.2, 0), Vector3(1.5, 0.4, 1.5), Basis.IDENTITY, 0.04, _tint(0.55, 0.75))
	k.tint = _tint(0.6, 0.8)
	k.cyl(&"kh_stone", base + Vector3(0, 0.4, 0), base + Vector3(0, 1.3, 0), r, r, 14, true)
	k.tint = Color(1, 1, 1)
	for i in 5:
		_box(&"kh_stone", base + Vector3(rng.randf_range(-0.3, 0.3), 1.35, rng.randf_range(-0.3, 0.3)), Vector3(0.3, 0.16, 0.25), Basis.from_euler(Vector3(rng.randf(), rng.randf() * TAU, rng.randf())), 0.02, _tint(0.55, 0.8))
	var d := dir.normalized()
	var at := 1.1
	for i in n_drums:
		var l := rng.randf_range(0.8, 1.05)
		var p0 := base + d * at + Vector3(0, r, 0) + Vector3(rng.randf_range(-0.06, 0.06), 0, rng.randf_range(-0.06, 0.06))
		var p1 := p0 + (d + Vector3(rng.randf_range(-0.08, 0.08), 0, rng.randf_range(-0.08, 0.08))).normalized() * l
		k.tint = _tint(0.6, 0.82)
		k.cyl(&"kh_stone", p0, p1, r, r, 14, true)
		at += l + rng.randf_range(0.04, 0.2)
	k.tint = Color(1, 1, 1)
	var length := at
	var mid := base + d * (length * 0.5 + 0.5)
	_solid_box(mid + Vector3(0, r, 0), Vector3(length, r * 2.0, r * 2.0), _yaw_basis(d))
	var steps := int(length / 1.2) + 1
	for i in steps:
		var p := base + d * (float(i) * 1.2 + 0.4)
		_ob(p.x, p.z, 0.75)

func _debris() -> void:
	# Clay urns along the outer walls and in the corner rooms, as the plan shows; several knocked over and smashed.
	var urns := [
		[Vector3(-13.2, 0, 18.8), 0, 0.95], [Vector3(-12.5, 0, 19.1), 2, 0.8], [Vector3(13.1, 0, 18.6), 1, 1.0],
		[Vector3(-13.3, 0, 10.0), 1, 0.9], [Vector3(-13.2, 0, 1.1), 0, 1.0], [Vector3(-13.0, 0, -6.9), 2, 0.85],
		[Vector3(13.2, 0, 9.2), 0, 1.0], [Vector3(13.3, 0, 1.2), 2, 0.9], [Vector3(13.1, 0, -9.0), 1, 0.85],
		[Vector3(-13.2, 0, -20.9), 0, 1.0], [Vector3(-10.9, 0, -21.1), 1, 0.85], [Vector3(13.2, 0, -21.0), 2, 0.95],
		[Vector3(12.0, 0, -20.6), 0, 0.9], [Vector3(-13.3, 0, -14.8), 1, 0.9], [Vector3(13.2, 0, -14.9), 0, 0.95],
	]
	for u: Array in urns:
		_urn(u[0], int(u[1]), float(u[2]))
		if int(u[1]) == 2:
			_shards((u[0] as Vector3) + Vector3(0.6, 0, 0.3), 9)
	_shards(Vector3(-12.6, 0, -1.6), 10)
	_shards(Vector3(12.8, 0, 5.0), 8)
	_shards(Vector3(11.6, 0, -19.4), 8)
	# Rubble fallen from the walls under the worst windows, and round the fallen columns.
	_rubble_heap(Vector3(-12.6, 0, 3.4), 0.9, 0.5)
	_rubble_heap(Vector3(12.7, 0, 13.0), 0.8, 0.45)
	_rubble_heap(Vector3(12.6, 0, -4.8), 0.7, 0.4)
	_rubble_heap(Vector3(-13.0, 0, -18.0), 0.75, 0.42)
	_fallen_column(Vector3(-11.2, 0, -2.8), Vector3(0.35, 0, -1.0), 4)
	_fallen_column(Vector3(11.4, 0, 9.8), Vector3(-0.3, 0, 1.0), 3)
	_ob(-11.2, -2.8, 1.0)
	_ob(11.4, 9.8, 1.0)
	# A toppled stone saint's plinth by the east aisle (the statue on the plan lies smashed beside it).
	_box(&"kh_stone", Vector3(12.4, 0.45, -1.2), Vector3(0.9, 0.9, 0.9), Basis.IDENTITY, 0.04, _tint(0.55, 0.75))
	_rubble_heap(Vector3(11.7, 0, -0.4), 0.55, 0.35)
	# Broken planks strewn by the pews and the doors.
	for i in 14:
		var p := Vector3(rng.randf_range(-5.5, 5.5), 0.02, rng.randf_range(-6.0, 14.5))
		if absf(p.x) < 1.3:
			p.x = 1.3 * signf(p.x + 0.01)
		k.tint = Color(0.5, 0.38, 0.28) * rng.randf_range(0.75, 1.0)
		k.box(&"timber", p, Vector3(rng.randf_range(0.4, 1.2), 0.035, rng.randf_range(0.1, 0.16)), Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3(0, 0, 1), rng.randf_range(-0.05, 0.05)), 0, 0.008)
	k.tint = Color(1, 1, 1)
	# Old skulls and bones of earlier challengers at the foot of the dais.
	var skull := _prop("Skull")
	for row: Array in [[Vector3(-3.6, 0.0, DAIS_Z + 4.9), 0.6], [Vector3(2.9, 0.0, DAIS_Z + 5.4), -1.2], [Vector3(4.4, 0.32, DAIS_Z + 3.0), 2.1]]:
		if skull != null:
			var n := skull.instantiate() as Node3D
			n.position = row[0]
			n.rotation = Vector3(rng.randf_range(-0.3, 0.3), float(row[1]), rng.randf_range(-0.4, 0.4))
			n.scale = Vector3.ONE * 0.32
			hall.add_child(n)
			for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
				mi.material_override = M.get_mat(M.BONE)

# ---------------------------------------------------------------- throne

## The Black Knight's throne, built in his own frame (u = his height against 4.2 m, the size the seated pose was measured at), not
## scaled with the arena: dark stone plinth and seat with a crimson cushion, armrests ending in carved skulls, a towering back of
## gothic tracery with violet-glowing lancet slits, flanking pinnacles with crockets and spires, and a crown of iron spikes.
func _throne() -> void:
	throne_root = Node3D.new()
	throne_root.name = "BlackKnightThrone"
	var origin := w(Vector3(0.0, DAIS_TOP, THRONE_Z))
	throne_xf = Transform3D(Basis.IDENTITY, origin)
	throne_root.transform = throne_xf
	car.add_child(throne_root)
	var u := knight_scale / 4.2
	var t := Kit.new()
	t.xf = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * u), Vector3.ZERO)
	var dark := Color(0.5, 0.48, 0.55)
	var skull_ps := _prop("Skull")
	t.tint = dark
	t.box(&"kh_dark", Vector3(0.0, 0.12, -0.2), Vector3(2.6, 0.24, 2.1), Basis.IDENTITY, 0, 0.04)
	t.box(&"kh_dark", Vector3(0.0, 0.58, -0.04), Vector3(1.8, 0.72, 1.5), Basis.IDENTITY, 0, 0.05)
	t.box(&"kh_dark", Vector3(0.0, 0.97, -0.04), Vector3(1.9, 0.08, 1.56), Basis.IDENTITY, 0, 0.02)
	t.tint = Color(0.42, 0.05, 0.07)
	t.box(&"cloth", Vector3(0.0, 1.03, -0.08), Vector3(1.5, 0.07, 1.3), Basis.IDENTITY, 0, 0.03)
	t.box(&"cloth", Vector3(0.0, 0.7, 0.73), Vector3(1.3, 0.6, 0.02), Basis.IDENTITY, 0, 0.0)
	for sx: float in [-1.0, 1.0]:
		t.tint = dark
		t.box(&"kh_dark", Vector3(sx * 0.98, 0.72, -0.06), Vector3(0.3, 1.44, 1.48), Basis.IDENTITY, 0, 0.04)
		t.box(&"kh_dark", Vector3(sx * 0.98, 1.48, 0.0), Vector3(0.42, 0.1, 1.62), Basis.IDENTITY, 0, 0.03)
		# Front post: a carved skull block on a little column.
		t.box(&"kh_dark", Vector3(sx * 0.98, 1.6, 0.68), Vector3(0.34, 0.26, 0.3), Basis.IDENTITY, 0, 0.05)
		if skull_ps != null:
			var sk := skull_ps.instantiate() as Node3D
			sk.position = Vector3(sx * 0.98, 1.73, 0.74) * u
			sk.rotation = Vector3(-0.1, sx * -0.12, 0.0)
			sk.scale = Vector3.ONE * 0.5 * u
			throne_root.add_child(sk)
			for mi: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
				mi.material_override = M.get_mat(M.BONE)
		else:
			t.tint = Color(0.62, 0.6, 0.66)
			t.ball(&"kh_dark", Vector3(sx * 0.98, 1.66, 0.78), Vector3(0.13, 0.15, 0.12), 10, 6)
			t.tint = Color(0.08, 0.07, 0.09)
			for ex: float in [-0.05, 0.05]:
				t.ball(&"dark", Vector3(sx * 0.98 + ex, 1.68, 0.885), Vector3(0.03, 0.035, 0.02), 6, 4)
		# Pinnacles: square shafts with crockets, spires and finials.
		t.tint = dark
		t.box(&"kh_dark", Vector3(sx * 1.08, 2.6, -0.88), Vector3(0.32, 5.0, 0.42), Basis.IDENTITY, 1, 0.03)
		t.lathe(&"kh_dark", Vector3(sx * 1.08, 5.1, -0.88), PackedVector2Array([Vector2(0.24, 0.0), Vector2(0.24, 0.12), Vector2(0.16, 0.18), Vector2(0.1, 0.7), Vector2(0.03, 1.15), Vector2(0.0, 1.3)]), 4)
		for i in 4:
			var y := 5.35 + i * 0.22
			t.ball(&"kh_dark", Vector3(sx * 1.08 + 0.12 - i * 0.025, y, -0.88), Vector3(0.05, 0.04, 0.04), 5, 3)
			t.ball(&"kh_dark", Vector3(sx * 1.08 - 0.12 + i * 0.025, y, -0.88), Vector3(0.05, 0.04, 0.04), 5, 3)
		t.tint = Color(0.5, 0.48, 0.52)
		t.lathe(&"iron", Vector3(sx * 1.08, 6.38, -0.88), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.05, 0.05), Vector2(0.0, 0.32)]), 6)
		# Secondary spires on the outer shoulders.
		t.tint = dark
		t.box(&"kh_dark", Vector3(sx * 1.42, 1.9, -0.82), Vector3(0.22, 3.6, 0.3), Basis.IDENTITY, 1, 0.03)
		t.lathe(&"kh_dark", Vector3(sx * 1.42, 3.7, -0.82), PackedVector2Array([Vector2(0.16, 0.0), Vector2(0.1, 0.1), Vector2(0.06, 0.5), Vector2(0.0, 0.85)]), 4)
	# The tall back: a panel with three recessed lancets (violet light leaking through slits), a gabled top and a central spire.
	t.tint = dark
	t.box(&"kh_dark", Vector3(0.0, 2.65, -0.9), Vector3(1.86, 3.3, 0.3), Basis.IDENTITY, 0, 0.04)
	for i in 3:
		var lx := (float(i) - 1.0) * 0.55
		var lh := 2.1 if i == 1 else 1.7
		t.tint = Color(0.18, 0.17, 0.2)
		t.box(&"kh_dark", Vector3(lx, 1.45 + lh * 0.5, -0.74), Vector3(0.38, lh, 0.03), Basis.IDENTITY, 0, 0.0)
		var head := pointed(Vector3(lx - 0.19, 1.45 + lh, -0.72), Vector3(lx + 0.19, 1.45 + lh, -0.72), 0.34, 4)
		t.tint = dark
		t.tube(&"kh_dark", head, 0.035, 0.035, 5)
		for sd: float in [-1.0, 1.0]:
			t.box(&"kh_dark", Vector3(lx + sd * 0.2, 1.45 + lh * 0.5, -0.72), Vector3(0.05, lh, 0.06), Basis.IDENTITY, 1, 0.01)
		t.tint = Color(1, 1, 1)
		t.box(&"kh_violet", Vector3(lx, 1.6 + lh * 0.45, -0.725), Vector3(0.025, lh * 0.7, 0.01), Basis.IDENTITY, 0, 0.0)
	var gable := [Vector3(-0.98, 4.3, -0.9), Vector3(0.0, 5.5, -0.9), Vector3(0.98, 4.3, -0.9)]
	t.tint = dark
	for i in 2:
		var a: Vector3 = gable[i]
		var b: Vector3 = gable[i + 1]
		var d := b - a
		t.box(&"kh_dark", (a + b) * 0.5, Vector3(d.length() + 0.1, 0.24, 0.34), Basis(Vector3(0, 0, 1), atan2(d.y, d.x)), 0, 0.03)
	t.box(&"kh_dark", Vector3(0.0, 4.75, -0.9), Vector3(1.2, 0.9, 0.26), Basis.IDENTITY, 0, 0.02)
	t.ring(&"kh_dark", Vector3(0.0, 4.72, -0.74), Vector3(0, 0, 1), 0.3, 0.045, 16, 5)
	t.tint = Color(1, 1, 1)
	t.ball(&"kh_violet", Vector3(0.0, 4.72, -0.76), Vector3(0.12, 0.12, 0.03), 10, 5)
	t.tint = dark
	t.lathe(&"kh_dark", Vector3(0.0, 5.45, -0.9), PackedVector2Array([Vector2(0.2, 0.0), Vector2(0.13, 0.15), Vector2(0.08, 0.8), Vector2(0.02, 1.5), Vector2(0.0, 1.7)]), 4)
	# Crown of iron spikes along the top of the back.
	t.tint = Color(0.45, 0.43, 0.46)
	for i in 9:
		var a := lerpf(-0.85, 0.85, float(i) / 8.0)
		var base := Vector3(a, 4.32 + (0.98 - absf(a)) * 1.2, -0.76)
		var dir := Vector3(a * 0.35, 1.0, 0.25).normalized()
		t.cyl(&"iron", base, base + dir * (0.35 + 0.25 * (1.0 - absf(a))), 0.035, 0.0, 5, false)
	t.tint = Color(1, 1, 1)
	t.commit(throne_root, true, "Throne")
	# Collider: the seat block and the back (in car space).
	var body := StaticBody3D.new()
	body.name = "ThroneSolid"
	throne_root.add_child(body)
	for row: Array in [[Vector3(0.0, 0.6, -0.1) * u, Vector3(2.6, 1.6, 1.9) * u], [Vector3(0.0, 2.6, -0.9) * u, Vector3(2.6, 5.2, 0.5) * u]]:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = row[1]
		cs.shape = sh
		cs.position = row[0]
		body.add_child(cs)
	# The greatsword stands planted on the dais at his right hand (Mixamo right = -x), leaning in to the hilt.
	sword_plant = throne_xf * (Vector3(-1.22, 0.0, 1.0) * u)
	# Cold violet light pooling round the throne.
	throne_glow = OmniLight3D.new()
	throne_glow.light_color = Color(0.62, 0.3, 1.0)
	throne_glow.light_energy = 0.6
	throne_glow.omni_range = 7.0 * u + 2.0
	throne_glow.shadow_enabled = true
	throne_glow.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	throne_glow.light_volumetric_fog_energy = 0.9
	throne_glow.position = Vector3(0.0, 2.2 * u, 1.6 * u)
	throne_root.add_child(throne_glow)
	var back_glow := OmniLight3D.new()
	back_glow.light_color = Color(0.55, 0.22, 1.0)
	back_glow.light_energy = 0.6
	back_glow.omni_range = 5.0 * u
	back_glow.position = Vector3(0.0, 3.6 * u, -1.6 * u)
	throne_root.add_child(back_glow)
	# Pale key light from high in the nave, as if through the gable window: it picks the black plate, the steel of the sword and
	# the red plume out of the violet gloom without lighting the haze.
	var key := SpotLight3D.new()
	key.name = "ThroneKey"
	key.light_color = Color(0.84, 0.87, 1.0)
	key.light_energy = 5.5
	key.spot_range = 16.0 * u + 4.0
	key.spot_angle = 20.0
	key.spot_angle_attenuation = 0.7
	key.spot_attenuation = 0.6
	key.light_specular = 1.3
	key.light_volumetric_fog_energy = 0.05
	key.shadow_enabled = true
	var key_from := Vector3(2.4, 8.4, 8.6) * u
	key.transform = Transform3D(Basis.looking_at(Vector3(0.0, 2.2, 0.2) * u - key_from, Vector3.UP), key_from)
	throne_root.add_child(key)

# ---------------------------------------------------------------- blizzard + dust

func _blizzard() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Blizzard"
	var bm := BoxMesh.new()
	var sx := (OUT_X + WALL_T) * 2.0 + 7.0
	var sz := (Z_S - Z_NN) + 14.0
	bm.size = Vector3(sx, 36.0, sz)
	bm.flip_faces = true
	mi.mesh = bm
	mi.material_override = _shader_mat("blizzard.gdshader", {"brightness": 0.74, "haze_color": Color(0.7, 0.72, 0.82), "deep_color": Color(0.42, 0.45, 0.58)})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0.0, 15.0, (Z_S + Z_NN) * 0.5 - 1.0)
	hall.add_child(mi)

func _dust() -> void:
	var p := GPUParticles3D.new()
	p.name = "DustMotes"
	p.amount = 360
	p.lifetime = 16.0
	p.preprocess = 16.0
	p.visibility_aabb = AABB(Vector3(-14, -2, -22), Vector3(28, 18, 44))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(OUT_X - 1.0, 4.0, (Z_S - Z_NN) * 0.5 - 1.0)
	pm.direction = Vector3(0.1, 1, 0.05)
	pm.spread = 40.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.2
	pm.gravity = Vector3(0, -0.02, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.4
	pm.turbulence_noise_scale = 4.0
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.025, 0.025)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.albedo_texture = _snow_texture()
	qm.albedo_color = Color(1.0, 0.95, 0.88, 0.24)
	q.material = qm
	p.draw_pass_1 = q
	p.position = Vector3(0, 4.5, (Z_S + Z_NN) * 0.5)
	hall.add_child(p)

# ---------------------------------------------------------------- outputs

func _outputs() -> void:
	descend_to = w(Vector3(0.0, 0.0, DAIS_Z + float((DAIS[0] as Array)[1]) + 1.3))
	boss_bounds = Rect2(Vector2(-OUT_X + 1.6, DAIS_Z + float((DAIS[0] as Array)[1]) + 0.6) * arena_scale, Vector2((OUT_X - 1.6) * 2.0, Z_S - 1.6 - (DAIS_Z + float((DAIS[0] as Array)[1]) + 0.6)) * arena_scale)
	player_start = w(Vector3(0.0, 0.05, Z_S - 2.6))
	hidden_chest_area = Rect2(Vector2(-11.2, 4.2) * arena_scale, Vector2(3.2, 10.0) * arena_scale)
	# Peasants: before the altar, in the west aisle, by the east arcade near the front; three more places for larger counts.
	var throne_flat := Vector2(0.0, THRONE_Z)
	var spots := [
		[Vector3(-7.6, 0.0, Z_NN + 2.75), PI, 0],
		[Vector3(-8.7, 0.0, 2.3), 0.0, 1],
		[Vector3(8.8, 0.0, -6.2), 0.0, 2],
		[Vector3(8.6, 0.0, 3.0), 0.0, 1],
		[Vector3(-8.6, 0.0, 13.4), 0.0, 2],
		[Vector3(9.0, 0.0, -12.5), 0.0, 0],
	]
	for i in spots.size():
		var row: Array = spots[i]
		var p: Vector3 = row[0]
		var yaw: float = row[1]
		if i > 0:
			var to := throne_flat - Vector2(p.x, p.z)
			yaw = atan2(to.x, to.y)
		peasant_spots.append([w(p), yaw, int(row[2])])
