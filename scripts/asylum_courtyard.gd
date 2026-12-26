extends RefCounted
## Undead Asylum car (asylum_car_1): the ruined prison courtyard, modelled in code from the two reference pictures
## (top-down floor plan + courtyard view toward the far door). Hall-local metres; the car scales the hall node by asylum_car_scale.
##   - Central courtyard of worn flagstone slabs (cracked, sunken and missing slabs, rubble mounds, a fallen column, scattered stones)
##   - Arcades of drum-built stone columns and voussoir arches on both long sides, a raised gallery walk behind them, and four
##     cell bays per side (arched openings, barred windows in the outer wall, torches, clay urns and jars, broken pots, bones)
##   - Upper storey of rubble walling with barred upper-cell windows, a corbelled cornice with an iron drain pipe
##   - North end: three steps up to a terrace, two great columns and iron braziers before the riveted iron double door (the EXIT)
##     under a skull-keyed archivolt, tiers of half-columns and a high arched window; stairs on both sides to raised balconies
##   - South end: the landing and the heavy timber doors Space Nomad came in through
## Built with the pirate geometry kit (bevelled blocks, lathes, chains) and the baked asylum textures (asylum_materials.gd).
## Exposes ground() / keep_in() / obstacles for the enemies and fills `torches`, `flames` for the car to flicker.
## Every clay urn / jar is its own breakable node (scripts/asylum_pot.gd, listed in `pots`) with a collider cut to its outline;
## the car breaks them with the blade. Dec 14 collision pass: stairs and steps collide along the middle of their treads (no
## sinking at the nosings, no floating in front of the first step), rubble mounds are low walkable domes instead of tall flat
## drums, the fallen column collides along its drums, and the swung-open cell gates are solid.

const Kit := preload("res://scripts/pirate_kit.gd")
const M := preload("res://scripts/asylum_materials.gd")
const Pot := preload("res://scripts/asylum_pot.gd")
const PROPS := "res://assets/asylum/props/"

# ---------------------------------------------------------------- layout (hall-local metres)
const CX := 10.0          # arcade column line (courtyard half-width)
const WALL_T := 0.9       # arcade / upper wall thickness
const GAL_X := 13.6       # cell front wall (inner face)
const CELL_FRONT_T := 0.6
const OUT_X := 21.0       # inner face of the outer walls
const Z_S := 26.0         # inner face of the south wall
const Z_N := -26.0        # inner face of the north wall
const GAL_Z0 := 22.0      # gallery / cell run, south end
const GAL_Z1 := -12.0     # gallery / cell run, north end
const BAYS := 4           # cells per side
const GAL_Y := 0.3        # gallery + cell floor
const LAND_Z := 20.2      # south landing edge (steps go down to z 19)
const LAND_Y := 0.45
const TER_Z0 := -12.0     # north steps start
const TER_Z1 := -13.5     # terrace edge
const TER_Y := 0.9
const BAL_Y := 3.4
const BAL_Z := -21.0      # balcony front edge
const BAL_X := 5.4        # balcony inner edge
const STAIR_X := 7.4      # stair inner edge (stairs run x 7.4..10)
const STAIR_Z0 := -13.8
const SPRING_Y := 4.35    # arcade springline (top of capitals)
const UPPER_TOP := 11.6   # top of the arcade's upper storey
const NORTH_TOP := 15.6
const DOOR_HW := 2.0      # exit door half-width
const DOOR_RECT := 3.8    # door rectangle height above the terrace
const COL_STEP := (GAL_Z0 - GAL_Z1) / 8.0
## Collision ramps of the steps (through the middle of the treads): north steps (3 x 0.3 m rise, 0.5 m treads), south steps
## (3 x 0.15 m, 0.42 m treads).
const TER_RAMP_Z0 := TER_Z0 + 0.25
const TER_RAMP_Z1 := TER_Z0 - 1.25
const LAND_RAMP_Z0 := 19.0 - 0.21
const LAND_RAMP_Z1 := 19.0 + 0.42 * 2.5

var car: Node3D
var hall: Node3D
var solids: StaticBody3D
var rng := RandomNumberGenerator.new()
var k: Kit
## Vector3(x, z, radius) in hall metres: things enemies walk round.
var obstacles: Array[Vector3] = []
var torches: Array[OmniLight3D] = []
var flames: Array[MeshInstance3D] = []
## Breakable clay urns and jars (asylum_pot.gd), in build order.
var pots: Array[Node3D] = []
var door_leaves: Array[Node3D] = []
var exit_glow: MeshInstance3D
var exit_light: OmniLight3D
var _props: Dictionary = {}
## Return visit only (asylum_car_1 sets these before build(); left unset the courtyard is built exactly as on the first visit):
## courtyard slabs whose centre passes hole_test(x, z) go into hole_kit instead of the paving, so the car can drop them when the
## floor gives way. hole_slabs / rim_slabs collect the slab rectangles in the hole and those touching hole_area around it, so the
## car can rebuild the floor collider with the hole in it. The random sequence is the same either way.
var hole_test: Callable
var hole_kit: Kit
var hole_area: Rect2
var hole_slabs: Array[Rect2] = []
var rim_slabs: Array[Rect2] = []
## The flat floor collider and the dark bed under the slabs (_ground()).
var ground_shape: CollisionShape3D
var ground_under: MeshInstance3D
## Where a rubble mound's collider meets the floor, as a share of the heap's radius.
var rubble_dome_foot: float = 0.9

func build(owner_car: Node3D, root: Node3D) -> void:
	car = owner_car
	hall = root
	rng.seed = 7351
	M.register()
	k = Kit.new()
	solids = StaticBody3D.new()
	solids.name = "AsylumSolids"
	hall.add_child(solids)
	_ground()
	_paving_all()
	k.commit(hall, false, "AsylumPaving")
	_arcades()
	_cells()
	_north_end()
	k.commit(hall, true, "AsylumNorth")
	_south_end()
	k.commit(hall, true, "AsylumSouth")
	_courtyard_ruin()
	k.commit(hall, true, "AsylumRuin")
	_pebbles()
	_ash_motes()

# ---------------------------------------------------------------- helpers

func _tint(lo: float = 0.72, hi: float = 0.98) -> Color:
	var v := rng.randf_range(lo, hi)
	return Color(v * rng.randf_range(0.98, 1.03), v, v * rng.randf_range(0.95, 1.01))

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

## Convex wedge: rises from y0 at `a` to y1 at `b` (points on the floor line), `half` wide across.
func _solid_ramp(a: Vector3, b: Vector3, half: float, y_base: float = -0.3) -> void:
	var d := Vector3(b.x - a.x, 0, b.z - a.z)
	var side := d.normalized().cross(Vector3.UP) * half
	var pts := PackedVector3Array()
	for p: Vector3 in [a, b]:
		for s: float in [-1.0, 1.0]:
			pts.append(Vector3(p.x, p.y, p.z) + side * s)
			pts.append(Vector3(p.x, y_base, p.z) + side * s)
	var cs := CollisionShape3D.new()
	var sh := ConvexPolygonShape3D.new()
	sh.points = pts
	cs.shape = sh
	solids.add_child(cs)

func _ob(x: float, z: float, r: float) -> void:
	obstacles.append(Vector3(x, z, r))

func _prop(name: String) -> PackedScene:
	if not _props.has(name):
		var p := PROPS + name + ".fbx"
		_props[name] = load(p) if ResourceLoader.exists(p) else null
	return _props[name]

## Places an imported prop; the prop pack's flat colours are swapped for the asylum bone / iron look.
func _place_prop(name: String, pos: Vector3, rot: Vector3, sc: float, mat: Material = null) -> Node3D:
	var ps := _prop(name)
	if ps == null:
		return null
	var n := ps.instantiate() as Node3D
	n.position = pos
	n.rotation = rot
	n.scale = Vector3.ONE * sc
	hall.add_child(n)
	if mat != null:
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			mi.material_override = mat
	return n

func _light(pos: Vector3, col: Color, energy: float, rng_m: float, shadow: bool = false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = 1.4
	l.shadow_enabled = shadow
	l.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID # half the shadow passes of a cube map
	l.position = pos
	hall.add_child(l)
	return l

func _flame(pos: Vector3, h: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(h * 0.55, h)
	q.center_offset = Vector3(0, h * 0.5, 0)
	mi.mesh = q
	mi.material_override = M.flame(rng.randf() * 10.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	hall.add_child(mi)
	flames.append(mi)
	return mi

# ---------------------------------------------------------------- ground + paving

func _ground() -> void:
	# Dark bed under the slabs (shows in the joints and where slabs are missing) and the one flat floor collider.
	var under := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(OUT_X * 2.0 + 2.0, Z_S - Z_N + 2.0)
	under.mesh = pm
	under.material_override = M.get_mat(M.DIRT)
	under.position = Vector3(0, -0.06, (Z_S + Z_N) * 0.5)
	hall.add_child(under)
	_solid_box(Vector3(0, -0.25, (Z_S + Z_N) * 0.5), Vector3(OUT_X * 2.0 + 2.0, 0.5, Z_S - Z_N + 2.0))
	ground_under = under
	ground_shape = solids.get_child(solids.get_child_count() - 1) as CollisionShape3D

## Lays flagstones in courses across a rectangle; top surface at `y`. Some slabs crack, sink or are gone.
func _paving(x0: float, x1: float, z0: float, z1: float, y: float, w_rng: Vector2, d_rng: Vector2, worn: float = 1.0) -> void:
	var z := z0
	while z < z1 - 0.05:
		var d := minf(rng.randf_range(d_rng.x, d_rng.y), z1 - z)
		if z1 - (z + d) < d_rng.x * 0.5:
			d = z1 - z
		var x := x0 + rng.randf_range(0.0, w_rng.x * 0.5) * (1.0 if rng.randf() < 0.5 else 0.0)
		if x > x0 + 0.01:
			_slab(Vector3((x0 + x) * 0.5, y, z + d * 0.5), Vector2(x - x0, d), worn)
		while x < x1 - 0.05:
			var w := minf(rng.randf_range(w_rng.x, w_rng.y), x1 - x)
			if x1 - (x + w) < w_rng.x * 0.45:
				w = x1 - x
			_slab(Vector3(x + w * 0.5, y, z + d * 0.5), Vector2(w, d), worn)
			x += w
		z += d

func _slab(c: Vector3, s: Vector2, worn: float) -> void:
	if not hole_test.is_valid() or c.y != 0.0:
		_slab_parts(c, s, worn)
		return
	var r := Rect2(c.x - s.x * 0.5, c.z - s.y * 0.5, s.x, s.y)
	if bool(hole_test.call(c.x, c.z)):
		hole_slabs.append(r)
		var keep := k
		k = hole_kit
		_slab_parts(c, s, worn)
		k = keep
		return
	if hole_area.intersects(r):
		rim_slabs.append(r)
	_slab_parts(c, s, worn)

func _slab_parts(c: Vector3, s: Vector2, worn: float) -> void:
	var gap := 0.03
	var th := 0.14
	var roll := rng.randf()
	if roll < 0.025 * worn:
		# Missing slab: a dark hollow full of grit and a few loose chips.
		for i in 3:
			_box(M.ASHLAR, c + Vector3(rng.randf_range(-s.x, s.x) * 0.3, -0.09, rng.randf_range(-s.y, s.y) * 0.3), Vector3(0.14, 0.08, 0.11) * rng.randf_range(0.7, 1.4), Basis.from_euler(Vector3(rng.randf(), rng.randf() * TAU, rng.randf())), 0.02, _tint(0.4, 0.6))
		return
	var col := _tint(0.55, 0.92)
	if roll < 0.11 * worn:
		# Cracked slab: two or three pieces, each settled at its own angle.
		var parts := 2 + rng.randi() % 2
		var along_x := s.x > s.y
		var length := s.x if along_x else s.y
		var at := -length * 0.5
		for p in parts:
			var seg := length / parts * rng.randf_range(0.8, 1.2) if p < parts - 1 else length * 0.5 - at
			var mid := at + seg * 0.5
			var off := Vector3(mid, 0, 0) if along_x else Vector3(0, 0, mid)
			var size := Vector3(seg - gap * 1.5, th, s.y - gap) if along_x else Vector3(s.x - gap, th, seg - gap * 1.5)
			var tilt := Basis.from_euler(Vector3(rng.randf_range(-0.035, 0.035), rng.randf_range(-0.03, 0.03), rng.randf_range(-0.035, 0.035)))
			_box(M.SLAB, c + off + Vector3(0, -th * 0.5 - rng.randf_range(0.0, 0.035), 0), size, tilt, 0.025, col * rng.randf_range(0.92, 1.05))
			at += seg
		return
	var sink := rng.randf_range(0.0, 0.012)
	var tilt := Basis.from_euler(Vector3(rng.randf_range(-0.006, 0.006), rng.randf_range(-0.004, 0.004), rng.randf_range(-0.006, 0.006)))
	_box(M.SLAB, c + Vector3(0, -th * 0.5 - sink, 0), Vector3(s.x - gap, th, s.y - gap), tilt, 0.03, col)

func _paving_all() -> void:
	_paving(-CX + 0.4, CX - 0.4, -12.0, 19.0, 0.0, Vector2(0.9, 1.7), Vector2(0.8, 1.25), 1.0)    # courtyard
	_paving(-CX + 0.4, CX - 0.4, -26.0, -13.5, TER_Y, Vector2(0.8, 1.5), Vector2(0.7, 1.1), 0.6) # terrace
	_paving(-CX + 0.4, CX - 0.4, 20.2, Z_S, LAND_Y, Vector2(0.8, 1.4), Vector2(0.7, 1.0), 0.5)  # landing
	for s: float in [-1.0, 1.0]:
		var xa := CX + 0.17 if s > 0 else -GAL_X
		var xb := GAL_X if s > 0 else -(CX + 0.17)
		_paving(xa, xb, GAL_Z1, GAL_Z0, GAL_Y, Vector2(0.6, 1.0), Vector2(0.6, 0.9), 0.4)
		# Cell floors (smaller, older slabs).
		var ca := GAL_X + CELL_FRONT_T if s > 0 else -OUT_X
		var cb := OUT_X if s > 0 else -(GAL_X + CELL_FRONT_T)
		_paving(ca, cb, GAL_Z1, GAL_Z0, GAL_Y, Vector2(0.5, 0.85), Vector2(0.5, 0.8), 1.6)
		# Gallery + cell floor collider, with a ramp up the stylobate edge.
		_solid_box(Vector3(s * (CX + (OUT_X - CX) * 0.5), GAL_Y - 0.25, (GAL_Z0 + GAL_Z1) * 0.5), Vector3(OUT_X - CX, 0.5, GAL_Z0 - GAL_Z1))
		_solid_ramp(Vector3(s * (CX - 0.8), 0.0, (GAL_Z0 + GAL_Z1) * 0.5), Vector3(s * (CX - 0.4), GAL_Y, (GAL_Z0 + GAL_Z1) * 0.5), (GAL_Z0 - GAL_Z1) * 0.5)
	# Terrace and landing colliders + their step ramps.
	# The ramps run through the middle of each tread (half a step in front of the first riser up to half a tread short of the
	# top), so feet neither sink into the nosings nor float in front of the steps; the flat top colliders meet them there.
	_solid_box(Vector3(0, TER_Y - 0.4, (TER_RAMP_Z1 + Z_N) * 0.5), Vector3(CX * 2.0, 0.8, TER_RAMP_Z1 - Z_N))
	_solid_ramp(Vector3(0, 0.0, TER_RAMP_Z0), Vector3(0, TER_Y, TER_RAMP_Z1), CX)
	_solid_box(Vector3(0, LAND_Y - 0.4, (LAND_RAMP_Z1 + Z_S) * 0.5), Vector3(CX * 2.0, 0.8, Z_S - LAND_RAMP_Z1))
	_solid_ramp(Vector3(0, 0.0, LAND_RAMP_Z0), Vector3(0, LAND_Y, LAND_RAMP_Z1), CX)
	# Masonry fill under the raised floors (shows only at joints and edges).
	k.tint = Color(0.45, 0.44, 0.43)
	k.box(M.RUBBLE, Vector3(0, (TER_Y - 0.14) * 0.5, (TER_Z1 + Z_N) * 0.5), Vector3(CX * 2.0 + 1.0, TER_Y - 0.14, TER_Z1 - Z_N), Basis.IDENTITY, 0, 0.0)
	k.box(M.RUBBLE, Vector3(0, (LAND_Y - 0.14) * 0.5, (LAND_Z + Z_S) * 0.5), Vector3(CX * 2.0 + 1.0, LAND_Y - 0.14, Z_S - LAND_Z), Basis.IDENTITY, 0, 0.0)
	for s: float in [-1.0, 1.0]:
		k.box(M.RUBBLE, Vector3(s * (CX + 0.17 + OUT_X) * 0.5, 0.08, (GAL_Z0 + GAL_Z1) * 0.5), Vector3(OUT_X - CX - 0.17, 0.16, GAL_Z0 - GAL_Z1), Basis.IDENTITY, 0, 0.0)
	k.tint = Color(1, 1, 1)
	# Visible steps: north (three risers), south landing (three), gallery stylobate curb.
	for i in 3:
		var y := TER_Y * (i + 1) / 3.0
		var z := TER_Z0 - 0.5 * i
		_course_row(M.ASHLAR, -CX + 0.4, CX - 0.4, Vector3(0, y * 0.5, z - 0.25), Vector2(y, 0.5), Vector2(0.9, 1.6))
	for i in 3:
		var y := LAND_Y * (i + 1) / 3.0
		var z := 19.0 + 0.42 * i
		_course_row(M.ASHLAR, -CX + 0.4, CX - 0.4, Vector3(0, y * 0.5, z + 0.21), Vector2(y, 0.42), Vector2(0.9, 1.6))
	for s: float in [-1.0, 1.0]:
		var x := s * (CX - 0.15)
		var z := GAL_Z1
		while z < GAL_Z0:
			var l := minf(rng.randf_range(0.8, 1.5), GAL_Z0 - z)
			_box(M.ASHLAR, Vector3(x, GAL_Y * 0.5 - 0.02, z + l * 0.5), Vector3(0.62, GAL_Y + 0.04, l - 0.02), Basis.IDENTITY, 0.035, _tint(0.62, 0.86))
			z += l

## One course of dressed blocks along X centred on `c` (size.x = height, size.y = depth), block lengths in `len_rng`.
func _course_row(m: StringName, x0: float, x1: float, c: Vector3, size: Vector2, len_rng: Vector2) -> void:
	var x := x0
	while x < x1 - 0.02:
		var l := minf(rng.randf_range(len_rng.x, len_rng.y), x1 - x)
		if x1 - (x + l) < len_rng.x * 0.4:
			l = x1 - x
		_box(m, Vector3(x + l * 0.5, c.y, c.z), Vector3(l - 0.015, size.x, size.y), Basis.IDENTITY, 0.03, _tint(0.6, 0.88))
		x += l

# ---------------------------------------------------------------- arcades

func _arcades() -> void:
	for s: float in [-1.0, 1.0]:
		for i in 9:
			var z := GAL_Z0 - COL_STEP * i
			_column(Vector3(s * CX, GAL_Y, z), SPRING_Y - GAL_Y, 0.36, i)
			_ob(s * CX, z, 0.62)
			_solid_cyl(Vector3(s * CX, 0.0, z), 0.5, SPRING_Y)
		for i in 8:
			var za := GAL_Z0 - COL_STEP * i
			var zb := za - COL_STEP
			_arch_bay(s, za, zb)
		# Upper storey above the arches: rubble walling between dressed string course, quoins and cornice.
		var y0 := SPRING_Y + COL_STEP * 0.5 + 0.55
		var zc := (GAL_Z0 + GAL_Z1) * 0.5
		var len_z := GAL_Z0 - GAL_Z1 + 0.6
		_box(M.ASHLAR, Vector3(s * CX, y0 + 0.14, zc), Vector3(WALL_T + 0.25, 0.28, len_z + 0.3), Basis.IDENTITY, 0.04, _tint(0.7, 0.82)) # string course
		k.tint = Color(0.95, 0.94, 0.92)
		k.box(M.RUBBLE, Vector3(s * CX, (y0 + 0.28 + UPPER_TOP) * 0.5, zc), Vector3(WALL_T, UPPER_TOP - y0 - 0.28, len_z), Basis.IDENTITY, 0, 0.0)
		k.tint = Color(1, 1, 1)
		for i in 9:
			var z := GAL_Z0 - COL_STEP * i
			# Pilaster strips over every column: dressed quoins.
			var y := y0 + 0.28
			var big := true
			while y < UPPER_TOP - 0.05:
				var h := minf(rng.randf_range(0.42, 0.6), UPPER_TOP - y)
				var w := 0.95 if big else 0.7
				_box(M.ASHLAR, Vector3(s * (CX - WALL_T * 0.5 - 0.06 * 0.5) + s * 0.0, y + h * 0.5, z), Vector3(WALL_T + 0.12, h - 0.012, w), Basis.IDENTITY, 0.035, _tint(0.66, 0.9))
				y += h
				big = not big
		for i in 8:
			var z := GAL_Z0 - COL_STEP * (i + 0.5)
			_upper_window(s, z, y0 + 1.25, i)
		_cornice(s, zc, len_z)
		# Drain pipe under the cornice (copper gone dark), on brackets.
		var px := s * (CX - WALL_T * 0.5 - 0.22)
		k.tint = Color(0.55, 0.42, 0.34)
		k.cyl(M.IRON, Vector3(px, UPPER_TOP - 0.55, GAL_Z0 + 0.3), Vector3(px, UPPER_TOP - 0.62, GAL_Z1 - 0.3), 0.075, 0.075, 8, false)
		k.tint = Color(1, 1, 1)
		for i in 9:
			var z := GAL_Z0 - COL_STEP * i
			_box(M.IRON, Vector3(px + s * 0.12, UPPER_TOP - 0.56, z), Vector3(0.26, 0.05, 0.05), Basis.IDENTITY, 0.01, Color(0.5, 0.45, 0.42))
		# Gallery ceiling (seen from below through the arches) with transverse ribs.
		var gx := s * (CX + (GAL_X - CX) * 0.5 + WALL_T * 0.25)
		k.tint = Color(0.6, 0.6, 0.6)
		k.box(M.RUBBLE, Vector3(gx, SPRING_Y + 1.95, zc), Vector3(GAL_X - CX, 0.3, len_z), Basis.IDENTITY, 0, 0.0)
		k.tint = Color(1, 1, 1)
		for i in 9:
			var z := GAL_Z0 - COL_STEP * i
			_box(M.ASHLAR, Vector3(gx, SPRING_Y + 1.7, z), Vector3(GAL_X - CX, 0.3, 0.42), Basis.IDENTITY, 0.04, _tint(0.55, 0.75))
		k.commit(hall, true, "AsylumArcade%s" % ("E" if s > 0 else "W"))

## Drum-built column on `base` (floor level) with plinth, moulded base, entasis shaft, necking and capital.
func _column(base: Vector3, h: float, r: float, idx: int) -> void:
	_box(M.ASHLAR, base + Vector3(0, 0.14, 0), Vector3(r * 2.7, 0.28, r * 2.7), Basis.IDENTITY, 0.04, _tint(0.6, 0.8))
	k.tint = _tint(0.68, 0.9)
	k.lathe(M.ASHLAR, base + Vector3(0, 0.28, 0), PackedVector2Array([Vector2(r * 1.25, 0.0), Vector2(r * 1.28, 0.06), Vector2(r * 1.22, 0.12), Vector2(r * 1.08, 0.16), Vector2(r * 1.12, 0.22), Vector2(r * 1.02, 0.28)]), 16)
	var cap_h := 0.62
	var y := 0.56
	var top := h - cap_h
	while y < top - 0.05:
		var dh := minf(rng.randf_range(0.55, 0.95), top - y)
		var t0 := y / top
		var t1 := (y + dh) / top
		k.tint = _tint(0.66, 0.92)
		k.cyl(M.ASHLAR, base + Vector3(0, y, 0), base + Vector3(0, y + dh - 0.01, 0), r * (1.0 - 0.08 * t0 * t0), r * (1.0 - 0.08 * t1 * t1), 14, true)
		y += dh
	k.tint = _tint(0.66, 0.88)
	k.lathe(M.ASHLAR, base + Vector3(0, top, 0), PackedVector2Array([Vector2(r * 0.94, 0.0), Vector2(r * 1.04, 0.05), Vector2(r * 1.04, 0.1), Vector2(r * 0.96, 0.12), Vector2(r * 1.1, 0.24), Vector2(r * 1.42, 0.38), Vector2(r * 1.5, 0.4)]), 16)
	_box(M.ASHLAR, base + Vector3(0, top + 0.51, 0), Vector3(r * 3.2, 0.22, r * 3.2), Basis.IDENTITY, 0.035, _tint(0.66, 0.86))
	k.tint = Color(1, 1, 1)

## One arch of an arcade side `s` between column centres za > zb: voussoir ring + coursed spandrels up to the string course.
func _arch_bay(s: float, za: float, zb: float) -> void:
	var zc := (za + zb) * 0.5
	var r := (za - zb) * 0.5 - 0.58 # clear radius, springing off the abacus
	var depth := 0.46                # voussoir depth
	var x := s * CX
	var n := 13
	for i in n:
		var a0 := PI * i / n
		var a1 := PI * (i + 1) / n
		var am := (a0 + a1) * 0.5
		var rm := r + depth * 0.5
		var arc := (r + depth * 0.5) * (a1 - a0)
		var pos := Vector3(x, SPRING_Y + sin(am) * rm, zc + cos(am) * rm)
		var b := Basis(Vector3.RIGHT, -(am - PI * 0.5))
		var key := i == n / 2
		_box(M.ASHLAR, pos, Vector3(WALL_T + (0.12 if key else 0.06), depth + (0.12 if key else 0.0), arc - 0.025), b, 0.035, _tint(0.64, 0.9))
	# Soffit (underside of the arch): thin band so the arch reads solid from below.
	# Spandrels: courses of blocks stopping at the arch's outer curve.
	var top := SPRING_Y + (za - zb) * 0.5 + 0.55
	var y := SPRING_Y
	var ro := r + depth
	while y < top - 0.02:
		var hc := minf(0.34, top - y)
		var ym := y + hc * 0.5 - SPRING_Y
		var gap := sqrt(maxf(ro * ro - ym * ym, 0.0)) if ym < ro else 0.0
		var segs: Array[Vector2] = []
		if gap > 0.0:
			segs.append(Vector2(zb, zc - gap))
			segs.append(Vector2(zc + gap, za))
		else:
			segs.append(Vector2(zb, za))
		for sg: Vector2 in segs:
			var z0 := sg.x
			while z0 < sg.y - 0.03:
				var l := minf(rng.randf_range(0.45, 1.05), sg.y - z0)
				if sg.y - (z0 + l) < 0.2:
					l = sg.y - z0
				_box(M.ASHLAR, Vector3(x, y + hc * 0.5, z0 + l * 0.5), Vector3(WALL_T - 0.04, hc - 0.012, l - 0.012), Basis.IDENTITY, 0.025, _tint(0.6, 0.86))
				z0 += l
		y += hc

## Small barred window of an upper cell: arched recess, iron grille, dark room behind (a few glow with a candle).
func _upper_window(s: float, z: float, y: float, idx: int) -> void:
	var x := s * (CX - WALL_T * 0.5)
	var w := 1.0
	var h := 1.45
	# Recess back (dark).
	k.tint = Color(1, 1, 1)
	_box(M.SOOT, Vector3(x + s * 0.32, y + h * 0.5, z), Vector3(0.05, h + 0.5, w), Basis.IDENTITY, 0.0, Color(1, 1, 1))
	# Reveals + sill + arched head of dressed stone.
	_box(M.ASHLAR, Vector3(x - s * 0.02, y - 0.09, z), Vector3(0.5, 0.18, w + 0.5), Basis.IDENTITY, 0.03, _tint(0.6, 0.8))
	for side: float in [-1.0, 1.0]:
		_box(M.ASHLAR, Vector3(x + s * 0.05, y + h * 0.4, z + side * (w * 0.5 + 0.12)), Vector3(0.62, h * 0.8, 0.24), Basis.IDENTITY, 0.03, _tint(0.62, 0.85))
	for i in 7:
		var a := PI * (i + 0.5) / 7.0
		var rr := w * 0.5 + 0.12
		_box(M.ASHLAR, Vector3(x + s * 0.05, y + h * 0.8 + sin(a) * rr, z + cos(a) * rr), Vector3(0.62, 0.24, 0.26), Basis(Vector3.RIGHT, -(a - PI * 0.5)), 0.025, _tint(0.62, 0.85))
	# Bars.
	k.tint = Color(0.8, 0.78, 0.78)
	for b in 5:
		var bz := z - w * 0.38 + b * w * 0.19
		k.cyl(M.IRON, Vector3(x + s * 0.12, y, bz), Vector3(x + s * 0.12, y + h * 0.95, bz), 0.022, 0.022, 6, false)
	k.cyl(M.IRON, Vector3(x + s * 0.12, y + h * 0.5, z - w * 0.5), Vector3(x + s * 0.12, y + h * 0.5, z + w * 0.5), 0.025, 0.025, 6, false)
	k.tint = Color(1, 1, 1)
	if idx % 3 == 1:
		var l := _light(Vector3(x + s * 0.6, y + 0.4, z), Color(1.0, 0.55, 0.22), 0.6, 2.2)
		torches.append(l)

func _cornice(s: float, zc: float, len_z: float) -> void:
	var face := s * (CX - WALL_T * 0.5)
	_box(M.ASHLAR, Vector3(s * CX - s * 0.18, UPPER_TOP + 0.12, zc), Vector3(WALL_T + 0.36, 0.24, len_z + 0.4), Basis.IDENTITY, 0.04, _tint(0.66, 0.8))
	_box(M.ASHLAR, Vector3(s * CX - s * 0.3, UPPER_TOP + 0.36, zc), Vector3(WALL_T + 0.6, 0.24, len_z + 0.6), Basis.IDENTITY, 0.04, _tint(0.6, 0.76))
	# Corbels (the dentil row under the cornice in the courtyard picture).
	var z := GAL_Z1 - 0.2
	while z < GAL_Z0 + 0.2:
		_box(M.ASHLAR, Vector3(face - s * 0.14, UPPER_TOP - 0.13, z), Vector3(0.28, 0.26, 0.16), Basis.IDENTITY, 0.02, _tint(0.55, 0.75))
		z += 0.42
	# Broken parapet blocks along the top.
	z = GAL_Z1
	while z < GAL_Z0:
		var l := rng.randf_range(0.7, 1.3)
		var hh := rng.randf_range(0.5, 0.9) if rng.randf() > 0.25 else rng.randf_range(0.15, 0.3)
		_box(M.ASHLAR, Vector3(s * CX, UPPER_TOP + 0.48 + hh * 0.5, z + l * 0.5), Vector3(WALL_T * 0.8, hh, l - 0.03), Basis.from_euler(Vector3(0, rng.randf_range(-0.03, 0.03), rng.randf_range(-0.02, 0.02))), 0.04, _tint(0.6, 0.82))
		z += l

# ---------------------------------------------------------------- cells

func _cells() -> void:
	var bay := (GAL_Z0 - GAL_Z1) / BAYS
	for s: float in [-1.0, 1.0]:
		# Outer wall and the cells' ceiling.
		var zc := (GAL_Z0 + GAL_Z1) * 0.5
		k.tint = Color(0.82, 0.8, 0.78)
		k.box(M.RUBBLE, Vector3(s * (OUT_X + 0.4), 3.4, zc), Vector3(0.8, 6.8, GAL_Z0 - GAL_Z1 + 1.0), Basis.IDENTITY, 0, 0.0)
		k.box(M.RUBBLE, Vector3(s * ((GAL_X + OUT_X) * 0.5 + CELL_FRONT_T * 0.5), 5.35, zc), Vector3(OUT_X - GAL_X - CELL_FRONT_T, 0.3, GAL_Z0 - GAL_Z1), Basis.IDENTITY, 0, 0.0)
		k.tint = Color(1, 1, 1)
		_solid_box(Vector3(s * (OUT_X + 0.4), 3.4, zc), Vector3(0.8, 6.8, GAL_Z0 - GAL_Z1 + 1.0))
		for i in BAYS + 1:
			var z := GAL_Z0 - bay * i
			# Cross wall between cells (rubble core with dressed quoins at the gallery end).
			var cx := s * ((GAL_X + OUT_X) * 0.5)
			k.tint = Color(0.78, 0.76, 0.74)
			k.box(M.RUBBLE, Vector3(cx, 2.7, z), Vector3(OUT_X - GAL_X, 5.4, 0.6), Basis.IDENTITY, 0, 0.0)
			k.tint = Color(1, 1, 1)
			_solid_box(Vector3(cx, 2.7, z), Vector3(OUT_X - GAL_X, 5.4, 0.6))
		for i in BAYS:
			var za := GAL_Z0 - bay * i
			var zb := za - bay
			_cell(s, za, zb, i)
		k.commit(hall, true, "AsylumCells%s" % ("E" if s > 0 else "W"))

func _cell(s: float, za: float, zb: float, idx: int) -> void:
	var zc := (za + zb) * 0.5
	var fx := s * (GAL_X + CELL_FRONT_T * 0.5)
	var open_hw := 1.7
	# Front wall: piers either side of a round-arched opening, dressed jambs and voussoirs.
	for side: float in [-1.0, 1.0]:
		var z_in := zc + side * open_hw
		var z_out := za - 0.3 if side > 0 else zb + 0.3
		var pz := (z_in + z_out) * 0.5
		var pl := absf(z_out - z_in)
		k.tint = Color(0.8, 0.78, 0.76)
		k.box(M.RUBBLE, Vector3(fx, 2.95, pz), Vector3(CELL_FRONT_T, 5.9, pl), Basis.IDENTITY, 0, 0.0)
		k.tint = Color(1, 1, 1)
		_solid_box(Vector3(fx, 2.95, pz), Vector3(CELL_FRONT_T, 5.9, pl))
		var y := GAL_Y
		var big := true
		while y < 3.1:
			var h := minf(rng.randf_range(0.4, 0.55), 3.1 - y)
			_box(M.ASHLAR, Vector3(fx, y + h * 0.5, z_in + side * (0.2 if big else 0.14)), Vector3(CELL_FRONT_T + 0.08, h - 0.012, 0.4 if big else 0.28), Basis.IDENTITY, 0.03, _tint(0.6, 0.86))
			y += h
			big = not big
	var n := 11
	for i in n:
		var a := PI * (i + 0.5) / n
		var rr := open_hw + 0.22
		_box(M.ASHLAR, Vector3(fx, 3.1 + sin(a) * rr, zc + cos(a) * rr), Vector3(CELL_FRONT_T + 0.08, 0.44, 0.5), Basis(Vector3.RIGHT, -(a - PI * 0.5)), 0.03, _tint(0.6, 0.86))
	k.tint = Color(0.78, 0.76, 0.74)
	k.box(M.RUBBLE, Vector3(fx, 5.45, zc), Vector3(CELL_FRONT_T, 0.9, open_hw * 2.0), Basis.IDENTITY, 0, 0.0)
	k.tint = Color(1, 1, 1)
	# Some cells keep a rusted barred gate: swung open, or torn off and lying in the gallery.
	var gate_mode := idx % 3
	if gate_mode == 0:
		_bar_gate(Vector3(fx - s * 0.25, GAL_Y, zc + open_hw - 0.05), s, open_hw * 2.0 - 0.1, 2.9, -s * 1.9)
		# The open gate stands in the cell: its bars are solid (they were walk-through).
		var gw := open_hw * 2.0 - 0.1
		var gb := Basis(Vector3.UP, -s * 1.9)
		_solid_box(Vector3(fx - s * 0.25, GAL_Y, zc + open_hw - 0.05) + gb * Vector3(0.0, 1.45, -gw * 0.5), Vector3(0.1, 2.9, gw), gb)
	elif gate_mode == 2:
		_bar_gate(Vector3(s * (GAL_X - 1.3), GAL_Y + 0.05, zc - 1.2), s, open_hw * 1.8, 2.6, 0.0, true)
	# Barred window in the outer wall with a cold glow behind it.
	var wx := s * (OUT_X - 0.02)
	var wy := 1.7
	_box(M.SKYLIGHT, Vector3(wx + s * 0.45, wy + 0.8, zc), Vector3(0.05, 2.1, 1.3), Basis.IDENTITY, 0.0, Color(0.42, 0.46, 0.55))
	for side: float in [-1.0, 1.0]:
		_box(M.ASHLAR, Vector3(wx + s * 0.1, wy + 0.55, zc + side * 0.8), Vector3(0.5, 1.7, 0.3), Basis.IDENTITY, 0.03, _tint(0.55, 0.78))
	_box(M.ASHLAR, Vector3(wx + s * 0.1, wy - 0.38, zc), Vector3(0.6, 0.16, 1.9), Basis.IDENTITY, 0.03, _tint(0.55, 0.78))
	for i in 7:
		var a := PI * (i + 0.5) / 7.0
		_box(M.ASHLAR, Vector3(wx + s * 0.1, wy + 1.4 + sin(a) * 0.82, zc + cos(a) * 0.82), Vector3(0.52, 0.26, 0.34), Basis(Vector3.RIGHT, -(a - PI * 0.5)), 0.02, _tint(0.55, 0.78))
	k.tint = Color(0.75, 0.72, 0.7)
	for b in 6:
		var bz := zc - 0.55 + b * 0.22
		k.cyl(M.IRON, Vector3(wx + s * 0.05, wy - 0.3, bz), Vector3(wx + s * 0.05, wy + 2.0, bz), 0.026, 0.026, 6, false)
	for yy: float in [wy + 0.3, wy + 1.2]:
		k.cyl(M.IRON, Vector3(wx + s * 0.03, yy, zc - 0.7), Vector3(wx + s * 0.03, yy, zc + 0.7), 0.03, 0.03, 6, false)
	k.tint = Color(1, 1, 1)
	_light(Vector3(wx - s * 0.6, wy + 0.9, zc), Color(0.6, 0.7, 0.9), 0.35, 3.2)
	# Torch on the cross wall.
	var tz := za - 0.32 if idx % 2 == 0 else zb + 0.32
	_wall_torch(Vector3(s * (OUT_X - 1.3), 2.5, tz), Vector3(0, 0, -1.0 if idx % 2 == 0 else 1.0))
	# Clutter: urns, broken jars, shards, a skull, bones, fallen stones, chains on the wall.
	var cx := s * (GAL_X + CELL_FRONT_T + (OUT_X - GAL_X - CELL_FRONT_T) * 0.5)
	var spots: Array[Vector3] = [Vector3(s * (OUT_X - 0.7), 0, za - 1.0), Vector3(s * (OUT_X - 1.3), 0, za - 1.4), Vector3(s * (OUT_X - 0.7), 0, zb + 1.1), Vector3(s * (GAL_X + 1.6), 0, zb + 0.9)]
	for i in spots.size():
		if rng.randf() < 0.8:
			var p: Vector3 = spots[i]
			_urn(Vector3(p.x, GAL_Y, p.z), rng.randi() % 4, rng.randf_range(0.8, 1.15))
	_shards(Vector3(cx + s * 0.6, GAL_Y, zc + rng.randf_range(-2.0, 2.0)), 5)
	_rubble_heap(Vector3(s * (OUT_X - 1.0), GAL_Y, zc + (1.6 if idx % 2 == 0 else -1.8)), 1.1, 0.45, false)
	if idx % 2 == 1:
		_place_prop("Skull2", Vector3(cx + s * 1.2, GAL_Y + 0.07, zc - 1.6), Vector3(0, rng.randf() * TAU, 0.3), 0.18, M.get_mat(M.BONE))
		_place_prop("Bone", Vector3(cx + s * 0.6, GAL_Y + 0.03, zc - 1.2), Vector3(0, rng.randf() * TAU, 0), 0.22, M.get_mat(M.BONE))
		_place_prop("Bone", Vector3(cx + s * 1.5, GAL_Y + 0.03, zc - 0.9), Vector3(0, rng.randf() * TAU, 0), 0.2, M.get_mat(M.BONE))
	# Shackles hanging from the outer wall.
	var sx := s * (OUT_X - 0.05)
	for side: float in [-1.0, 1.0]:
		var anchor := Vector3(sx, 2.6, zc + side * 1.6)
		_box(M.IRON, anchor, Vector3(0.08, 0.12, 0.12), Basis.IDENTITY, 0.01, Color(0.6, 0.55, 0.52))
		k.chain(anchor - Vector3(s * 0.06, 0, 0), anchor + Vector3(-s * 0.12, -1.0, side * -0.15), 0.12, 0.07, M.IRON)
		k.tint = Color(0.65, 0.6, 0.58)
		k.ring(M.IRON, anchor + Vector3(-s * 0.12, -1.1, side * -0.15), Vector3(0, 0, 1), 0.07, 0.018, 12, 5)
		k.tint = Color(1, 1, 1)

## Iron-barred cell gate: a frame with uprights and rails. `swing` turns it about its hinge; `fallen` lays it on the floor.
func _bar_gate(hinge: Vector3, s: float, w: float, h: float, swing: float, fallen: bool = false) -> void:
	var keep := k.xf
	var b := Basis(Vector3.UP, swing)
	if fallen:
		b = Basis(Vector3.UP, 0.4) * Basis(Vector3.RIGHT, -PI * 0.5 + 0.06)
	k.xf = Transform3D(b, hinge)
	k.tint = Color(0.72, 0.68, 0.66)
	for i in 8:
		var z := -i * w / 7.0
		k.cyl(M.IRON, Vector3(0, 0, z), Vector3(0, h, z), 0.024, 0.024, 6, false)
		if not fallen:
			k.cyl(M.IRON, Vector3(0, h, z), Vector3(0, h + 0.14, z), 0.03, 0.0, 6, false)
	for y: float in [0.15, h * 0.5, h - 0.05]:
		k.box(M.IRON, Vector3(0, y, -w * 0.5), Vector3(0.05, 0.07, w + 0.05), Basis.IDENTITY, 0, 0.01)
	k.tint = Color(1, 1, 1)
	k.xf = keep

func _wall_torch(pos: Vector3, out: Vector3) -> void:
	# Iron bracket, wooden haft with a pitch-soaked head, flame and a flickering light.
	_box(M.IRON, pos - out * 0.02 + Vector3(0, -0.15, 0), Vector3(0.12, 0.3, 0.12) if absf(out.z) > 0.5 else Vector3(0.12, 0.3, 0.12), Basis.IDENTITY, 0.01, Color(0.55, 0.5, 0.48))
	k.tint = Color(0.6, 0.55, 0.52)
	k.cyl(M.IRON, pos - out * 0.02 + Vector3(0, -0.1, 0), pos + out * 0.22 + Vector3(0, -0.05, 0), 0.02, 0.02, 6, false)
	k.ring(M.IRON, pos + out * 0.24, Vector3.UP, 0.06, 0.015, 10, 4)
	k.tint = Color(0.9, 0.85, 0.8)
	var haft_a := pos + out * 0.24 + Vector3(0, -0.35, 0) - out * 0.06
	var haft_b := pos + out * 0.34 + Vector3(0, 0.25, 0)
	k.cyl(M.WOOD, haft_a, haft_b, 0.03, 0.04, 6, true)
	k.tint = Color(0.35, 0.3, 0.27)
	k.cyl(M.ROPE, haft_b - (haft_b - haft_a).normalized() * 0.16, haft_b + Vector3(0, 0.02, 0), 0.06, 0.055, 7, true)
	k.tint = Color(1, 1, 1)
	_flame(haft_b + Vector3(0, -0.02, 0), 0.55)
	var l := _light(haft_b + out * 0.25 + Vector3(0, 0.25, 0), Color(1.0, 0.56, 0.22), 1.6, 7.5)
	torches.append(l)

## Clay storage jar. kind 0 tall amphora-ish, 1 round pot, 2 slender jar, 3 broken (open jagged top + inside).
func _urn(pos: Vector3, kind: int, sc: float) -> void:
	var prof: PackedVector2Array
	match kind:
		0:
			prof = PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.16, 0.0), Vector2(0.24, 0.08), Vector2(0.33, 0.35), Vector2(0.35, 0.6), Vector2(0.3, 0.88), Vector2(0.2, 1.02), Vector2(0.15, 1.08), Vector2(0.17, 1.14), Vector2(0.19, 1.16), Vector2(0.13, 1.17)])
		1:
			prof = PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.18, 0.0), Vector2(0.32, 0.12), Vector2(0.4, 0.32), Vector2(0.38, 0.52), Vector2(0.26, 0.68), Vector2(0.2, 0.72), Vector2(0.23, 0.77), Vector2(0.16, 0.78)])
		2:
			prof = PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.13, 0.0), Vector2(0.2, 0.15), Vector2(0.27, 0.55), Vector2(0.26, 0.95), Vector2(0.18, 1.22), Vector2(0.12, 1.3), Vector2(0.15, 1.36), Vector2(0.1, 1.37)])
		_:
			prof = PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.17, 0.0), Vector2(0.28, 0.1), Vector2(0.36, 0.35), Vector2(0.37, 0.52)])
	# Same random draws in the same order as before, so the rest of the courtyard is unchanged.
	var yaw := rng.randf() * TAU
	var tint := Color(rng.randf_range(0.75, 1.0), rng.randf_range(0.7, 0.95), rng.randf_range(0.68, 0.9))
	var pot := Pot.new()
	pot.name = "ClayPot%d" % pots.size()
	pot.position = pos
	hall.add_child(pot)
	var pk := Kit.new()
	pk.xf = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3.ZERO)
	pk.tint = tint
	pk.lathe(M.CLAY, Vector3.ZERO, prof, 16)
	if kind == 3:
		pk.lathe(M.CLAY_IN, Vector3.ZERO, prof, 16)
		# Jagged rim: a ring of shards standing up at uneven heights.
		for i in 9:
			var a := TAU * i / 9.0 + rng.randf() * 0.2
			var hgt := rng.randf_range(0.05, 0.3)
			var p := Vector3(cos(a) * 0.355, 0.52 + hgt * 0.5, sin(a) * 0.355)
			pk.box(M.CLAY, p, Vector3(0.035, hgt, 0.2), Basis(Vector3.UP, -a), 0, 0.01)
	pk.tint = Color(1, 1, 1)
	pot.setup(pk.commit(pot, true, "Pot"), prof, kind, sc, yaw, tint)
	pot.court = self
	pot.obstacle_index = obstacles.size()
	pots.append(pot)
	_ob(pos.x, pos.z, 0.36 * sc + 0.15)

func _shards(pos: Vector3, n: int) -> void:
	for i in n:
		var p := pos + Vector3(rng.randf_range(-0.7, 0.7), 0.02, rng.randf_range(-0.7, 0.7))
		k.tint = Color(rng.randf_range(0.7, 0.95), rng.randf_range(0.65, 0.85), rng.randf_range(0.6, 0.8))
		k.box(M.CLAY, p, Vector3(rng.randf_range(0.1, 0.24), 0.025, rng.randf_range(0.06, 0.18)), Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))), 0, 0.008)
	k.tint = Color(1, 1, 1)

## Mound of fallen masonry: big dressed blocks at the core, broken chunks round it. `solid` adds a collider + enemy obstacle.
func _rubble_heap(c: Vector3, radius: float, height: float, solid: bool = true) -> void:
	var count := int(10 + radius * radius * 9.0)
	for i in count:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * radius
		var hh := height * (1.0 - d / radius) * rng.randf_range(0.5, 1.0)
		var sz := Vector3(rng.randf_range(0.18, 0.6), rng.randf_range(0.12, 0.35), rng.randf_range(0.15, 0.45)) * (1.4 if d < radius * 0.4 and rng.randf() < 0.4 else 1.0)
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5)))
		_box(M.ASHLAR, c + Vector3(cos(a) * d, hh * 0.6 + sz.y * 0.3, sin(a) * d), sz, b, 0.03, _tint(0.5, 0.85))
	# Dust skirt.
	for i in int(radius * 10.0):
		var a := rng.randf() * TAU
		var d := radius * rng.randf_range(0.7, 1.25)
		_box(M.ASHLAR, c + Vector3(cos(a) * d, 0.03, sin(a) * d), Vector3(rng.randf_range(0.06, 0.16), 0.06, rng.randf_range(0.05, 0.14)), Basis.from_euler(Vector3(rng.randf(), rng.randf() * TAU, rng.randf())), 0.015, _tint(0.5, 0.75))
	if solid:
		_solid_dome(c, radius, height)
		_ob(c.x, c.z, radius * 0.85)

## Low convex mound collider following a rubble heap's outline (was a tall flat-topped drum: you clipped into the outer stones
## and stood on air at its rim). Its flanks stay under ~37 degrees, so Space Nomad walks up onto the heap.
func _solid_dome(c: Vector3, radius: float, height: float) -> void:
	var pts := PackedVector3Array()
	var rings := [Vector2(rubble_dome_foot * radius, -0.05), Vector2(0.65 * radius, 0.28 * height + 0.05), Vector2(0.3 * radius, 0.55 * height + 0.1)]
	for rg: Vector2 in rings:
		for i in 12:
			var a := TAU * i / 12.0
			pts.append(c + Vector3(cos(a) * rg.x, rg.y, sin(a) * rg.x))
	pts.append(c + Vector3(0.0, 0.65 * height + 0.15, 0.0))
	var cs := CollisionShape3D.new()
	var sh := ConvexPolygonShape3D.new()
	sh.points = pts
	cs.shape = sh
	solids.add_child(cs)

# ---------------------------------------------------------------- north end (exit)

func _north_end() -> void:
	# The terrace's side masses: stairs up to the balconies, solid masonry under them.
	for s: float in [-1.0, 1.0]:
		# Solid block under balcony + stairs.
		var bx := s * (BAL_X + CX) * 0.5
		k.tint = Color(0.82, 0.8, 0.78)
		k.box(M.RUBBLE, Vector3(bx, (TER_Y + BAL_Y) * 0.5 - 0.1, (BAL_Z + Z_N) * 0.5), Vector3(CX - BAL_X, BAL_Y - TER_Y - 0.2, BAL_Z - Z_N), Basis.IDENTITY, 0, 0.0)
		k.tint = Color(1, 1, 1)
		_solid_box(Vector3(bx, (TER_Y + BAL_Y) * 0.5 - 0.1, (BAL_Z + Z_N) * 0.5), Vector3(CX - BAL_X, BAL_Y - TER_Y - 0.2, BAL_Z - Z_N))
		# Balcony slab (walkable top) with a moulded edge.
		_box(M.ASHLAR, Vector3(bx, BAL_Y - 0.2, (BAL_Z + Z_N) * 0.5), Vector3(CX - BAL_X + 0.2, 0.3, BAL_Z - Z_N + 0.2), Basis.IDENTITY, 0.05, _tint(0.62, 0.78))
		_solid_box(Vector3(bx, BAL_Y - 0.15, (BAL_Z + Z_N) * 0.5), Vector3(CX - BAL_X + 0.2, 0.3, BAL_Z - Z_N + 0.2))
		_paving(minf(s * BAL_X, s * CX) + 0.05, maxf(s * BAL_X, s * CX) - 0.05, Z_N, BAL_Z, BAL_Y + 0.001, Vector2(0.6, 1.0), Vector2(0.6, 0.9), 0.3)
		# Stair flight against the side mass: steps from the terrace up to the balcony.
		var steps := 10
		var run := (STAIR_Z0 - BAL_Z) / steps
		var rise := (BAL_Y - TER_Y) / steps
		var sx := s * (STAIR_X + CX) * 0.5
		for i in steps:
			var z := STAIR_Z0 - run * (i + 0.5)
			var top := TER_Y + rise * (i + 1)
			_box(M.ASHLAR, Vector3(sx, top - rise * 0.5 - 0.02, z), Vector3(CX - STAIR_X, rise + 0.04, run + 0.04), Basis.IDENTITY, 0.03, _tint(0.6, 0.85))
			# fill under each step down to the terrace (rubble side face)
			k.tint = Color(0.75, 0.73, 0.7)
			k.box(M.RUBBLE, Vector3(sx, (TER_Y + top - rise) * 0.5, z), Vector3(CX - STAIR_X - 0.02, maxf(top - rise - TER_Y, 0.02), run), Basis.IDENTITY, 0, 0.0)
			k.tint = Color(1, 1, 1)
		# Collision through the middle of the treads: from half a tread in front of the first riser to half a tread short of the
		# balcony, then flat at balcony height for the last half tread.
		_solid_ramp(Vector3(sx, TER_Y, STAIR_Z0 + run * 0.5), Vector3(sx, BAL_Y, BAL_Z + run * 0.5), (CX - STAIR_X) * 0.5, TER_Y - 0.2)
		_solid_box(Vector3(sx, BAL_Y - 0.15, BAL_Z + run * 0.25 + 0.05), Vector3(CX - STAIR_X, 0.3, run * 0.5 + 0.1))
		# Balustrade along the inner side of the stairs and round the balcony.
		_balustrade(Vector3(s * (STAIR_X + 0.15), TER_Y, STAIR_Z0 - 0.3), Vector3(s * (STAIR_X + 0.15), BAL_Y, BAL_Z + 0.2))
		_balustrade(Vector3(s * (STAIR_X + 0.15), BAL_Y, BAL_Z + 0.15), Vector3(s * (BAL_X + 0.15), BAL_Y, BAL_Z + 0.15))
		_balustrade(Vector3(s * (BAL_X + 0.15), BAL_Y, BAL_Z + 0.15), Vector3(s * (BAL_X + 0.15), BAL_Y, Z_N + 0.4))
		# Great column and brazier beside the door.
		_column(Vector3(s * 3.5, TER_Y, -24.4), 7.6 - TER_Y, 0.5, 0)
		_solid_cyl(Vector3(s * 3.5, TER_Y, -24.4), 0.66, 7.0)
		_ob(s * 3.5, -24.4, 0.8)
		_brazier(Vector3(s * 3.0, TER_Y, -19.6))
		# Urns along the terrace foot (as in the floor plan's top corners).
		_urn(Vector3(s * 6.6, TER_Y, -14.4), 1, 1.0)
		_urn(Vector3(s * 6.0, TER_Y, -15.3), 3, 0.9)
	_north_wall()
	_exit_door()

func _balustrade(a: Vector3, b: Vector3) -> void:
	var d := b - a
	var flat := Vector3(d.x, 0, d.z)
	var l := flat.length()
	var n := maxi(int(l / 0.32), 2)
	var dir := flat / l
	var yaw_b := Basis(Vector3.UP, atan2(dir.x, dir.z))
	for i in n + 1:
		var t := float(i) / n
		var p := a + d * t
		if i % 6 == 0 or i == n:
			_box(M.ASHLAR, p + Vector3(0, 0.5, 0), Vector3(0.28, 1.0, 0.28), yaw_b, 0.03, _tint(0.6, 0.82))
		else:
			k.tint = _tint(0.62, 0.86)
			k.lathe(M.ASHLAR, p + Vector3(0, 0.08, 0), PackedVector2Array([Vector2(0.07, 0.0), Vector2(0.07, 0.06), Vector2(0.05, 0.1), Vector2(0.09, 0.32), Vector2(0.1, 0.4), Vector2(0.05, 0.62), Vector2(0.06, 0.72), Vector2(0.07, 0.78)]), 8)
	k.tint = Color(1, 1, 1)
	# Hand rail and base rail (follow the slope on stairs).
	var mid := (a + b) * 0.5
	var rail_l := d.length()
	var pitch := atan2(d.y, l)
	var rb := yaw_b * Basis(Vector3.RIGHT, -pitch)
	_box(M.ASHLAR, mid + Vector3(0, 0.95, 0), Vector3(0.24, 0.14, rail_l + 0.2), rb, 0.03, _tint(0.6, 0.8))
	_box(M.ASHLAR, mid + Vector3(0, 0.05, 0), Vector3(0.22, 0.12, rail_l), rb, 0.02, _tint(0.55, 0.75))
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.24, 1.0, rail_l)
	cs.shape = sh
	cs.transform = Transform3D(rb, mid + Vector3(0, 0.5, 0))
	solids.add_child(cs)

func _brazier(pos: Vector3) -> void:
	# Three splayed iron legs, a ring-banded bowl of coals, a high fire.
	k.tint = Color(0.6, 0.55, 0.52)
	for i in 3:
		var a := TAU * i / 3.0 + 0.3
		var foot := pos + Vector3(cos(a) * 0.55, 0.0, sin(a) * 0.55)
		k.cyl(M.IRON, foot, pos + Vector3(cos(a) * 0.22, 0.95, sin(a) * 0.22), 0.035, 0.03, 6, true)
		k.ball(M.IRON, foot + Vector3(0, 0.03, 0), Vector3(0.06, 0.04, 0.06), 6, 3)
	k.lathe(M.IRON, pos + Vector3(0, 0.9, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.12, 0.0), Vector2(0.32, 0.1), Vector2(0.45, 0.28), Vector2(0.5, 0.36), Vector2(0.47, 0.37), Vector2(0.42, 0.3), Vector2(0.0, 0.25)]), 16)
	k.ring(M.IRON, pos + Vector3(0, 1.24, 0), Vector3.UP, 0.5, 0.025, 18, 5)
	k.ring(M.IRON, pos + Vector3(0, 0.6, 0), Vector3.UP, 0.27, 0.02, 14, 4)
	k.tint = Color(1, 1, 1)
	for i in 9:
		var a := rng.randf() * TAU
		var d := rng.randf() * 0.3
		k.tint = Color(0.25, 0.12, 0.07)
		k.ball(M.SOOT, pos + Vector3(cos(a) * d, 1.2, sin(a) * d), Vector3(0.09, 0.06, 0.08), 6, 3)
	k.tint = Color(1, 1, 1)
	var glow := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.36
	sm.height = 0.18
	glow.mesh = sm
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = Color(2.4, 0.8, 0.2)
	glow.material_override = gm
	glow.position = pos + Vector3(0, 1.2, 0)
	hall.add_child(glow)
	_flame(pos + Vector3(-0.08, 1.15, 0.05), 1.25)
	_flame(pos + Vector3(0.12, 1.15, -0.06), 0.95)
	_flame(pos + Vector3(0.0, 1.15, 0.12), 0.8)
	torches.append(_light(pos + Vector3(0, 1.9, 0), Color(1.0, 0.52, 0.2), 3.0, 11.0, true))
	_solid_cyl(pos, 0.5, 1.3)
	_ob(pos.x, pos.z, 0.75)

func _north_wall() -> void:
	var zf := Z_N # wall face
	var t := 1.2
	var cz := zf - t * 0.5
	# Wall mass (rubble) on both sides of the door, and above it.
	k.tint = Color(0.88, 0.86, 0.84)
	for s: float in [-1.0, 1.0]:
		var x0 := DOOR_HW + 0.6
		k.box(M.RUBBLE, Vector3(s * (x0 + OUT_X) * 0.5, NORTH_TOP * 0.5, cz), Vector3(OUT_X - x0, NORTH_TOP, t), Basis.IDENTITY, 0, 0.0)
	var y_a := TER_Y + DOOR_RECT
	k.box(M.RUBBLE, Vector3(0, (y_a + 8.96) * 0.5, cz), Vector3((DOOR_HW + 0.6) * 2.0, 8.96 - y_a, t), Basis.IDENTITY, 0, 0.0)
	k.tint = Color(1, 1, 1)
	for s: float in [-1.0, 1.0]:
		_solid_box(Vector3(s * (DOOR_HW + 0.6 + OUT_X) * 0.5, NORTH_TOP * 0.5, cz), Vector3(OUT_X - DOOR_HW - 0.6, NORTH_TOP, t))
	# Door surround: jamb blocks, two rings of voussoirs (archivolt), skull keystone.
	var spring := TER_Y + DOOR_RECT
	for s: float in [-1.0, 1.0]:
		var y := TER_Y
		var big := true
		while y < spring - 0.02:
			var h := minf(rng.randf_range(0.42, 0.56), spring - y)
			_box(M.ASHLAR, Vector3(s * (DOOR_HW + (0.32 if big else 0.24)), y + h * 0.5, zf + 0.02), Vector3(0.64 if big else 0.48, h - 0.012, t + 0.1), Basis.IDENTITY, 0.035, _tint(0.66, 0.9))
			y += h
			big = not big
	for ring in 2:
		var rr := DOOR_HW + 0.3 + ring * 0.52
		var n := 15 + ring * 4
		for i in n:
			var a := PI * (i + 0.5) / n
			var key := i == n / 2
			_box(M.ASHLAR, Vector3(cos(a) * rr, spring + sin(a) * rr, zf + 0.05 + ring * 0.12), Vector3(0.6 * (rr * PI / n) / 0.6 - 0.025, 0.5 + (0.1 if key else 0.0), t * 0.5 + ring * 0.25), Basis(Vector3.BACK, a - PI * 0.5), 0.035, _tint(0.6, 0.88))
	# Tympanum (fill between door top and arch) in dark rubble with an iron grille fan.
	k.tint = Color(0.55, 0.53, 0.5)
	k.box(M.RUBBLE, Vector3(0, spring + DOOR_HW * 0.45, zf - 0.25), Vector3(DOOR_HW * 2.0, DOOR_HW * 0.9, 0.3), Basis.IDENTITY, 0, 0.0)
	k.tint = Color(1, 1, 1)
	_box(M.ASHLAR, Vector3(0, spring + 0.1, zf + 0.05), Vector3(DOOR_HW * 2.0 + 0.2, 0.22, 0.5), Basis.IDENTITY, 0.03, _tint(0.6, 0.78)) # lintel
	var skull := _place_prop("Skull2", Vector3(0, spring + DOOR_HW + 1.05 + 0.05, zf + 0.55), Vector3(0.15, 0, 0), 0.42, M.get_mat(M.BONE))
	if skull == null:
		k.tint = Color(0.75, 0.7, 0.6)
		k.ball(M.BONE, Vector3(0, spring + DOOR_HW + 1.1, zf + 0.5), Vector3(0.2, 0.22, 0.2), 10, 6)
		k.tint = Color(1, 1, 1)
	# Entablature bands across the wall at 7.6 and 13.9; half-columns between them and below.
	for yb: float in [7.6, 13.9]:
		_box(M.ASHLAR, Vector3(0, yb + 0.15, zf + 0.12), Vector3(OUT_X * 2.0, 0.3, 0.3), Basis.IDENTITY, 0.04, _tint(0.66, 0.8))
		_box(M.ASHLAR, Vector3(0, yb + 0.42, zf + 0.22), Vector3(OUT_X * 2.0, 0.24, 0.5), Basis.IDENTITY, 0.04, _tint(0.6, 0.76))
		var x := -OUT_X + 0.2
		while x < OUT_X:
			_box(M.ASHLAR, Vector3(x, yb - 0.1, zf + 0.12), Vector3(0.16, 0.2, 0.26), Basis.IDENTITY, 0.015, _tint(0.55, 0.72))
			x += 0.45
	for s: float in [-1.0, 1.0]:
		for xh: float in [3.2 + 1.3, 3.2 + 2.4]:
			if xh < BAL_X:
				_half_column(Vector3(s * xh, TER_Y, zf), 7.6 - TER_Y, 0.2)
			else:
				_half_column(Vector3(s * xh, BAL_Y, zf), 7.6 - BAL_Y, 0.2)
		for xh: float in [4.0, 5.4, 7.0, 8.6]:
			_half_column(Vector3(s * xh, 8.05, zf), 13.9 - 8.05, 0.2)
	# High arched window: deep reveal opening onto pale sky, with a great relieving arch round it.
	var wy := 9.2
	var whw := 1.45
	var wrect := 2.4
	_box(M.SKYLIGHT, Vector3(0, wy + (wrect + whw) * 0.5, zf - t - 0.05), Vector3(whw * 2.0 + 0.4, wrect + whw + 0.4, 0.05), Basis.IDENTITY, 0.0, Color(0.82, 0.86, 0.92))
	k.tint = Color(0.6, 0.58, 0.56)
	k.tint = Color(1, 1, 1)
	for s: float in [-1.0, 1.0]:
		_box(M.ASHLAR, Vector3(s * (whw + 0.2), wy + wrect * 0.5, zf - t * 0.5 + 0.05), Vector3(0.4, wrect, t + 0.1), Basis.IDENTITY, 0.03, _tint(0.62, 0.84))
	_box(M.ASHLAR, Vector3(0, wy - 0.12, zf - t * 0.5 + 0.1), Vector3(whw * 2.0 + 0.8, 0.24, t + 0.25), Basis.IDENTITY, 0.03, _tint(0.6, 0.8))
	for i in 11:
		var a := PI * (i + 0.5) / 11.0
		var rr := whw + 0.22
		_box(M.ASHLAR, Vector3(cos(a) * rr, wy + wrect + sin(a) * rr, zf - t * 0.5 + 0.05), Vector3(0.62, 0.44, t + 0.1), Basis(Vector3.BACK, a - PI * 0.5), 0.03, _tint(0.62, 0.86))
	for i in 21:
		var a := PI * (i + 0.5) / 21.0
		var rr := 3.6
		_box(M.ASHLAR, Vector3(cos(a) * rr, wy + wrect - 0.2 + sin(a) * rr, zf + 0.15), Vector3(0.58, 0.62, 0.55), Basis(Vector3.BACK, a - PI * 0.5), 0.035, _tint(0.6, 0.86))
	# Wall pieces flanking the window inside the opening above the door (the window is cut through the upper wall).
	k.tint = Color(0.86, 0.84, 0.82)
	for s: float in [-1.0, 1.0]:
		k.box(M.RUBBLE, Vector3(s * (whw + 0.4 + DOOR_HW + 0.6) * 0.5, (8.96 + NORTH_TOP) * 0.5, cz), Vector3(DOOR_HW + 0.6 - whw - 0.4, NORTH_TOP - 8.96, t), Basis.IDENTITY, 0, 0.0)
	k.box(M.RUBBLE, Vector3(0, (wy + wrect + whw + 0.45 + NORTH_TOP) * 0.5, cz), Vector3(whw * 2.0 + 0.8, NORTH_TOP - (wy + wrect + whw + 0.45), t), Basis.IDENTITY, 0, 0.0)
	k.tint = Color(1, 1, 1)
	# Broken crenellations along the top.
	var x := -OUT_X
	while x < OUT_X:
		var l := rng.randf_range(0.8, 1.4)
		if rng.randf() > 0.3:
			_box(M.ASHLAR, Vector3(x + l * 0.5, NORTH_TOP + 0.4, zf - t * 0.5), Vector3(l - 0.25, rng.randf_range(0.4, 0.9), t * 0.9), Basis.IDENTITY, 0.04, _tint(0.6, 0.8))
		x += l
	# Corner masses behind the galleries at the north end (x 10..21, z -12..-26).
	for s: float in [-1.0, 1.0]:
		k.tint = Color(0.84, 0.82, 0.8)
		k.box(M.RUBBLE, Vector3(s * (CX + OUT_X) * 0.5 + s * 0.25, UPPER_TOP * 0.5, (GAL_Z1 + Z_N) * 0.5 - 0.2), Vector3(OUT_X - CX - 0.5, UPPER_TOP, GAL_Z1 - Z_N - 0.4), Basis.IDENTITY, 0, 0.0)
		k.tint = Color(1, 1, 1)
		_solid_box(Vector3(s * (CX + OUT_X) * 0.5 + s * 0.25, UPPER_TOP * 0.5, (GAL_Z1 + Z_N) * 0.5 - 0.2), Vector3(OUT_X - CX - 0.5, UPPER_TOP, GAL_Z1 - Z_N - 0.4))
		_cornice_n(s)

func _cornice_n(s: float) -> void:
	# The side wall faces above the stairs / balconies (x = +-10 for z -12..-26) carry the same cornice as the arcades.
	var zc := (GAL_Z1 + Z_N) * 0.5
	_box(M.ASHLAR, Vector3(s * (CX + 0.1), UPPER_TOP + 0.2, zc), Vector3(0.5, 0.3, GAL_Z1 - Z_N), Basis.IDENTITY, 0.04, _tint(0.6, 0.78))
	for z0: float in [-13.0, -17.0]:
		_wall_torch(Vector3(s * (CX + 0.02), BAL_Y + 1.6 if z0 < -16.0 else TER_Y + 2.2, z0), Vector3(-s, 0, 0))

func _half_column(base: Vector3, h: float, r: float) -> void:
	k.tint = _tint(0.62, 0.86)
	k.box(M.ASHLAR, base + Vector3(0, 0.12, 0.12), Vector3(r * 2.8, 0.24, r * 1.6), Basis.IDENTITY, 0, 0.03)
	var y := 0.24
	while y < h - 0.4:
		var dh := minf(rng.randf_range(0.6, 1.0), h - 0.4 - y)
		k.tint = _tint(0.64, 0.9)
		k.cyl(M.ASHLAR, base + Vector3(0, y, 0.05), base + Vector3(0, y + dh - 0.01, 0.05), r, r * 0.97, 10, true)
		y += dh
	k.tint = _tint(0.62, 0.84)
	k.box(M.ASHLAR, base + Vector3(0, h - 0.2, 0.1), Vector3(r * 3.0, 0.4, r * 1.8), Basis.IDENTITY, 0, 0.03)
	k.tint = Color(1, 1, 1)

## The EXIT: a riveted iron-plated double door in the north wall. The leaves are separate nodes so the car can swing them open.
func _exit_door() -> void:
	var zf := Z_N
	var w := DOOR_HW
	var h := DOOR_RECT + DOOR_HW * 0.2
	# What lies beyond: a pale lit passage (seen when the doors open).
	var beyond := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(w * 2.0 + 0.4, DOOR_RECT + DOOR_HW + 0.4)
	beyond.mesh = q
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(0.05, 0.05, 0.06)
	beyond.material_override = bm
	beyond.position = Vector3(0, TER_Y + (DOOR_RECT + DOOR_HW) * 0.5, zf - 2.6)
	hall.add_child(beyond)
	exit_glow = beyond
	# Passage walls (dark) so the opened door shows depth.
	k.tint = Color(0.5, 0.48, 0.46)
	for s: float in [-1.0, 1.0]:
		k.box(M.RUBBLE, Vector3(s * (w + 0.25), TER_Y + 3.0, zf - 1.5), Vector3(0.5, 6.0, 2.4), Basis.IDENTITY, 0, 0.0)
	k.box(M.RUBBLE, Vector3(0, TER_Y - 0.1, zf - 1.5), Vector3(w * 2.0, 0.2, 2.4), Basis.IDENTITY, 0, 0.0)
	k.tint = Color(1, 1, 1)
	# The passage is walkable once the doors open: floor at terrace height, side walls, a back stop.
	for s: float in [-1.0, 1.0]:
		_solid_box(Vector3(s * (w + 0.25), TER_Y + 3.0, zf - 1.5), Vector3(0.5, 6.0, 2.4))
	_solid_box(Vector3(0, TER_Y - 0.3, zf - 1.5), Vector3(w * 2.0, 0.6, 3.2))
	_solid_box(Vector3(0, TER_Y + 3.0, zf - 2.75), Vector3(w * 2.0 + 1.0, 6.0, 0.3))
	exit_light = _light(Vector3(0, TER_Y + 2.4, zf - 1.6), Color(0.75, 0.82, 1.0), 0.0, 8.0)
	# The two leaves.
	for s: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.name = "ExitDoorLeaf%s" % ("R" if s > 0 else "L")
		hinge.position = Vector3(s * w, TER_Y, zf + 0.06)
		hall.add_child(hinge)
		door_leaves.append(hinge)
		var dk := Kit.new()
		var lw := w - 0.02
		var cxl := -s * lw * 0.5
		dk.tint = Color(0.5, 0.48, 0.47)
		dk.box(M.IRON, Vector3(cxl, h * 0.5, 0), Vector3(lw, h, 0.14), Basis.IDENTITY, 0, 0.02)
		# Raised panels 2 x 3 with studded borders.
		for row in 3:
			for col in 2:
				var px := cxl + (col - 0.5) * lw * 0.48
				var py := h * (0.18 + row * 0.31)
				dk.tint = Color(0.42, 0.4, 0.4)
				dk.box(M.IRON, Vector3(px, py, 0.08), Vector3(lw * 0.4, h * 0.25, 0.05), Basis.IDENTITY, 0, 0.02)
				dk.tint = Color(0.36, 0.34, 0.34)
				dk.box(M.IRON, Vector3(px, py, 0.115), Vector3(lw * 0.26, h * 0.15, 0.03), Basis.IDENTITY, 0, 0.015)
				for sx in 3:
					for sy in 3:
						if sx == 1 and sy == 1:
							continue
						dk.tint = Color(0.6, 0.56, 0.54)
						dk.ball(M.IRON, Vector3(px + (sx - 1) * lw * 0.17, py + (sy - 1) * h * 0.105, 0.115), Vector3(0.026, 0.026, 0.018), 6, 3)
		# Straps and rivets.
		for yy: float in [h * 0.03, h * 0.97]:
			dk.tint = Color(0.38, 0.36, 0.35)
			dk.box(M.IRON, Vector3(cxl, yy, 0.09), Vector3(lw, 0.12, 0.04), Basis.IDENTITY, 0, 0.01)
		dk.tint = Color(0.38, 0.36, 0.35)
		dk.box(M.IRON, Vector3(-s * 0.06, h * 0.5, 0.09), Vector3(0.12, h, 0.04), Basis.IDENTITY, 0, 0.01)
		dk.box(M.IRON, Vector3(-s * (lw - 0.06), h * 0.5, 0.09), Vector3(0.12, h, 0.04), Basis.IDENTITY, 0, 0.01)
		# Ring pull.
		dk.tint = Color(0.62, 0.56, 0.5)
		dk.ring(M.IRON, Vector3(-s * (lw - 0.35), h * 0.47, 0.16), Vector3(0, 0, 1), 0.13, 0.022, 16, 5)
		dk.ball(M.IRON, Vector3(-s * (lw - 0.35), h * 0.47 + 0.13, 0.14), Vector3(0.06, 0.06, 0.04), 8, 4)
		dk.tint = Color(1, 1, 1)
		dk.commit(hinge, true, "ExitDoor")
	# The arched head above the leaves: fixed iron grille fan.
	k.tint = Color(0.45, 0.43, 0.42)
	for i in 7:
		var a := PI * (i + 1) / 8.0
		k.cyl(M.IRON, Vector3(0, TER_Y + h, zf + 0.02), Vector3(cos(a) * w * 0.98, TER_Y + DOOR_RECT + sin(a) * w * 0.98, zf + 0.02), 0.03, 0.03, 6, false)
	k.ring(M.IRON, Vector3(0, TER_Y + DOOR_RECT, zf + 0.02), Vector3(0, 0, 1), w * 0.98, 0.045, 24, 5)
	k.tint = Color(1, 1, 1)
	# Torches either side of the door.
	for s: float in [-1.0, 1.0]:
		_wall_torch(Vector3(s * (DOOR_HW + 1.3), TER_Y + 2.6, zf + 0.04), Vector3(0, 0, 1))

# ---------------------------------------------------------------- south end (entry)

func _south_end() -> void:
	var zf := Z_S
	var t := 1.2
	k.tint = Color(0.86, 0.84, 0.82)
	for s: float in [-1.0, 1.0]:
		k.box(M.RUBBLE, Vector3(s * (2.6 + OUT_X) * 0.5, 6.0, zf + t * 0.5), Vector3(OUT_X - 2.6, 12.0, t), Basis.IDENTITY, 0, 0.0)
		_solid_box(Vector3(s * (2.6 + OUT_X) * 0.5, 6.0, zf + t * 0.5), Vector3(OUT_X - 2.6, 12.0, t))
		# Corner masses behind the galleries at the south end.
		k.box(M.RUBBLE, Vector3(s * (CX + OUT_X) * 0.5 + s * 0.25, UPPER_TOP * 0.5, (GAL_Z0 + Z_S) * 0.5 + 0.2), Vector3(OUT_X - CX - 0.5, UPPER_TOP, Z_S - GAL_Z0 - 0.4), Basis.IDENTITY, 0, 0.0)
		_solid_box(Vector3(s * (CX + OUT_X) * 0.5 + s * 0.25, UPPER_TOP * 0.5, (GAL_Z0 + Z_S) * 0.5 + 0.2), Vector3(OUT_X - CX - 0.5, UPPER_TOP, Z_S - GAL_Z0 - 0.4))
	k.box(M.RUBBLE, Vector3(0, (LAND_Y + 4.6 + 12.0) * 0.5, zf + t * 0.5), Vector3(5.2, 12.0 - LAND_Y - 4.6, t), Basis.IDENTITY, 0, 0.0)
	k.tint = Color(1, 1, 1)
	_solid_box(Vector3(0, 2.6, zf - 0.38), Vector3(5.2, 5.2, 0.4)) # just in front of the door leaves, so the camera never ends up inside them
	# Door frame of dressed stone with a flat arch, timber double door with iron straps and big rivets (closed behind you).
	for s: float in [-1.0, 1.0]:
		var y := LAND_Y
		while y < LAND_Y + 4.2:
			var h := rng.randf_range(0.45, 0.6)
			_box(M.ASHLAR, Vector3(s * 2.25, y + h * 0.5, zf - 0.02), Vector3(0.7, h - 0.012, t + 0.12), Basis.IDENTITY, 0.035, _tint(0.62, 0.88))
			y += h
	for i in 9:
		var x := -2.0 + i * 0.5
		_box(M.ASHLAR, Vector3(x, LAND_Y + 4.5, zf - 0.03), Vector3(0.48, 0.65, t + 0.14), Basis(Vector3.BACK, -x * 0.06), 0.035, _tint(0.62, 0.88))
	for s: float in [-1.0, 1.0]:
		var dk := Kit.new()
		var cx := s * 0.95
		dk.tint = Color(0.75, 0.68, 0.62)
		var x := cx - 0.95
		while x < cx + 0.94:
			dk.box(M.WOOD, Vector3(x + 0.13, LAND_Y + 2.1, zf - 0.1), Vector3(0.25, 4.2, 0.12), Basis.IDENTITY, 1, 0.015)
			x += 0.27
		dk.tint = Color(0.5, 0.47, 0.45)
		for yy: float in [0.5, 2.0, 3.6]:
			dk.box(M.IRON, Vector3(cx, LAND_Y + yy, zf - 0.17), Vector3(1.85, 0.16, 0.03), Basis.IDENTITY, 0, 0.01)
			var rx := cx - 0.85
			while rx < cx + 0.86:
				dk.ball(M.IRON, Vector3(rx, LAND_Y + yy, zf - 0.19), Vector3(0.035, 0.035, 0.025), 6, 3)
				rx += 0.21
		dk.tint = Color(0.6, 0.55, 0.5)
		dk.ring(M.IRON, Vector3(s * 0.25, LAND_Y + 1.9, zf - 0.21), Vector3(0, 0, 1), 0.14, 0.022, 14, 5)
		dk.tint = Color(1, 1, 1)
		dk.commit(hall, true, "EntryDoor")
	# Torches and urns on the landing (the near corners of the courtyard picture).
	for s: float in [-1.0, 1.0]:
		_wall_torch(Vector3(s * 3.4, LAND_Y + 2.5, zf - 0.04), Vector3(0, 0, -1))
		_urn(Vector3(s * 4.6, LAND_Y, 24.8), 0, 1.05)
		_urn(Vector3(s * 5.4, LAND_Y, 24.4), 1, 0.95)
		_urn(Vector3(s * 8.4, LAND_Y, 24.9), 2, 1.0)
		_urn(Vector3(s * 7.6, LAND_Y, 24.5), 3, 0.9)
		_shards(Vector3(s * 6.6, LAND_Y, 23.8), 4)

# ---------------------------------------------------------------- the courtyard itself

func _courtyard_ruin() -> void:
	# Rubble mounds where the floor plan shows them: north-east by the terrace steps, east middle, south-west.
	_rubble_heap(Vector3(6.6, 0.0, -9.0), 2.2, 0.9)
	_rubble_heap(Vector3(8.2, 0.0, -10.8), 1.2, 0.6)
	_rubble_heap(Vector3(7.4, 0.0, 1.6), 1.7, 0.75)
	_rubble_heap(Vector3(-6.4, 0.0, 14.2), 2.0, 0.85)
	_rubble_heap(Vector3(-8.2, 0.0, 12.4), 1.0, 0.45)
	_rubble_heap(Vector3(-7.6, 0.0, -10.4), 1.0, 0.5)
	# A fallen column on the west side, broken into drums, and its stump still standing in the arcade line gap.
	var base := Vector3(-6.8, 0.0, -4.6)
	var dir := Vector3(0.62, 0.0, -0.78).normalized()
	var at := 0.0
	for i in 4:
		var l := rng.randf_range(0.8, 1.15)
		var p := base + dir * (at + l * 0.5) + Vector3(rng.randf_range(-0.08, 0.08), 0.36, rng.randf_range(-0.1, 0.1))
		var d2 := (dir + Vector3(rng.randf_range(-0.15, 0.15), 0, rng.randf_range(-0.15, 0.15))).normalized()
		k.tint = _tint(0.62, 0.84)
		k.cyl(M.ASHLAR, p - d2 * l * 0.5, p + d2 * l * 0.5, 0.36, 0.35, 14, true)
		_solid_box(p, Vector3(0.68, 0.7, l), Basis.looking_at(d2, Vector3.UP)) # this drum, lying on the paving
		at += l + rng.randf_range(0.05, 0.25)
	k.tint = Color(1, 1, 1)
	k.tint = _tint(0.6, 0.8)
	k.lathe(M.ASHLAR, base + dir * (at + 0.4) + Vector3(0, 0.0, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.5, 0.0), Vector2(0.55, 0.12), Vector2(0.36, 0.3), Vector2(0.0, 0.3)]), 14, Basis(Vector3.FORWARD, 1.2))
	k.tint = Color(1, 1, 1)
	_box(M.ASHLAR, base + dir * (at + 0.8) + Vector3(0.0, 0.22, 0.3), Vector3(1.1, 0.22, 1.1), Basis.from_euler(Vector3(0.5, 0.6, 0.2)), 0.04, _tint(0.6, 0.8))
	# The toppled base (a disc on its edge) and the loose block beside it collide as they lie.
	var tb := Basis(Vector3.FORWARD, 1.2)
	var cs_b := CollisionShape3D.new()
	var sh_b := CylinderShape3D.new()
	sh_b.radius = 0.53
	sh_b.height = 0.3
	cs_b.shape = sh_b
	cs_b.transform = Transform3D(tb, base + dir * (at + 0.4) + tb * Vector3(0.0, 0.15, 0.0))
	solids.add_child(cs_b)
	_solid_box(base + dir * (at + 0.8) + Vector3(0.0, 0.22, 0.3), Vector3(1.1, 0.22, 1.1), Basis.from_euler(Vector3(0.5, 0.6, 0.2)))
	for i in 3:
		var p := base + dir * (0.8 + i * 1.1)
		_ob(p.x, p.z, 0.6)
	_rubble_heap(base + dir * 2.2 + Vector3(0.7, 0, 0.4), 0.9, 0.3, false)
	# Broken column stump standing in the courtyard (cover).
	var stump := Vector3(3.2, 0.0, 8.6)
	_box(M.ASHLAR, stump + Vector3(0, 0.14, 0), Vector3(1.05, 0.28, 1.05), Basis.IDENTITY, 0.04, _tint(0.6, 0.8))
	k.tint = _tint(0.64, 0.86)
	k.cyl(M.ASHLAR, stump + Vector3(0, 0.28, 0), stump + Vector3(0, 1.05, 0), 0.38, 0.37, 14, true)
	k.tint = _tint(0.62, 0.82)
	k.cyl(M.ASHLAR, stump + Vector3(0, 1.06, 0), stump + Vector3(0.04, 1.62, 0.02), 0.37, 0.36, 14, true)
	k.tint = Color(1, 1, 1)
	_solid_cyl(stump, 0.5, 1.6)
	_ob(stump.x, stump.z, 0.7)
	_rubble_heap(stump + Vector3(0.9, 0, -0.4), 0.7, 0.25, false)
	# Urns along both galleries, singly and in clusters, some broken (as the floor plan shows along the arcades).
	var urn_spots := [Vector3(-11.4, 0, 15.5), Vector3(-11.2, 0, 4.1), Vector3(-11.6, 0, 2.9), Vector3(-11.3, 0, -6.4), Vector3(11.5, 0, 12.6), Vector3(11.3, 0, 11.5), Vector3(11.6, 0, -1.0), Vector3(11.2, 0, -2.2), Vector3(11.4, 0, -9.0), Vector3(-11.5, 0, 19.6), Vector3(11.4, 0, 20.0)]
	for i in urn_spots.size():
		var p: Vector3 = urn_spots[i]
		_urn(Vector3(p.x, GAL_Y, p.z), [0, 1, 3, 2, 1, 3, 0, 2, 3, 1, 0][i], rng.randf_range(0.85, 1.15))
		if i % 3 == 2:
			_shards(Vector3(p.x - signf(p.x) * 0.6, GAL_Y, p.z + 0.5), 4)
	# Torches on the gallery side of a few arcade columns, lighting the walk.
	for s: float in [-1.0, 1.0]:
		for i: int in [1, 4, 7]:
			var z := GAL_Z0 - COL_STEP * (i + 0.5)
			_wall_torch(Vector3(s * (GAL_X - 0.02), 2.6, z + (1.95 if i % 2 == 0 else -1.95)), Vector3(-s, 0, 0))

# ---------------------------------------------------------------- scatter + atmosphere

## Thousands of small stones and grit scattered over the paving (one MultiMesh, no collision).
func _pebbles() -> void:
	var pk := Kit.new()
	pk.tint = Color(0.6, 0.58, 0.56)
	pk.box(M.ASHLAR, Vector3.ZERO, Vector3(1.0, 0.6, 0.8), Basis.from_euler(Vector3(0.2, 0.3, 0.1)), 0, 0.2)
	var mesh := pk.one_mesh()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	var pts: Array[Transform3D] = []
	var cols: Array[Color] = []
	var heaps := [Vector2(6.6, -9.0), Vector2(7.4, 1.6), Vector2(-6.4, 14.2), Vector2(-4.5, -6.5), Vector2(3.2, 8.6)]
	for i in 2600:
		var x: float
		var z: float
		if i < 1100:
			var h: Vector2 = heaps[i % heaps.size()]
			var a := rng.randf() * TAU
			var d := rng.randf_range(0.8, 4.2) * sqrt(rng.randf())
			x = h.x + cos(a) * d * 1.3
			z = h.y + sin(a) * d
		else:
			x = rng.randf_range(-CX + 0.5, CX - 0.5)
			z = rng.randf_range(-12.0, 19.0)
		x = clampf(x, -CX + 0.45, CX - 0.45)
		var s := rng.randf_range(0.025, 0.09) * (1.0 if rng.randf() > 0.1 else 2.0)
		var b := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)).scaled(Vector3(s, s * rng.randf_range(0.5, 1.0), s))
		var v := rng.randf_range(0.25, 0.75)
		if hole_test.is_valid() and hole_area.has_point(Vector2(x, z)) and bool(hole_test.call(x, z)):
			continue # return visit: nothing lies over the part of the floor that gives way
		pts.append(Transform3D(b, Vector3(x, s * 0.2, z)))
		cols.append(Color(v, v * 0.98, v * 0.95))
	mm.instance_count = pts.size()
	for i in pts.size():
		mm.set_instance_transform(i, pts[i])
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Pebbles"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hall.add_child(mmi)

## Pale ash drifting down through the open courtyard (the falling specks in the courtyard picture).
func _ash_motes() -> void:
	var p := GPUParticles3D.new()
	p.name = "AshMotes"
	p.amount = 420
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.visibility_aabb = AABB(Vector3(-CX - 2, -2, -16), Vector3(CX * 2 + 4, 18, 40))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(CX, 0.5, 17.0)
	pm.direction = Vector3(0.15, -1, 0.05)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 0.9
	pm.gravity = Vector3(0, -0.05, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 3.0
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.035, 0.035)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.albedo_color = Color(0.9, 0.92, 0.95, 0.55)
	q.material = qm
	p.draw_pass_1 = q
	p.position = Vector3(0, 12.0, 3.0)
	hall.add_child(p)

# ---------------------------------------------------------------- enemy footing (hall metres)

## Height of the walkable floor under (x, z).
func ground(x: float, z: float) -> float:
	if z <= TER_RAMP_Z1:
		return TER_Y
	if z < TER_RAMP_Z0:
		return lerpf(0.0, TER_Y, (TER_RAMP_Z0 - z) / (TER_RAMP_Z0 - TER_RAMP_Z1))
	if z >= LAND_RAMP_Z1:
		return LAND_Y
	if z > LAND_RAMP_Z0 and absf(x) < CX - 0.4:
		return lerpf(0.0, LAND_Y, (z - LAND_RAMP_Z0) / (LAND_RAMP_Z1 - LAND_RAMP_Z0))
	var ax := absf(x)
	if ax >= CX - 0.4:
		return GAL_Y
	if ax > CX - 0.8:
		return lerpf(0.0, GAL_Y, (ax - (CX - 0.8)) / 0.4)
	return 0.0

## Nearest allowed spot for a walking enemy: courtyard, galleries (not the cells), terrace (not the stairs), landing.
func keep_in(p: Vector3, radius: float) -> Vector3:
	var x := p.x
	var z := p.z
	z = clampf(z, Z_N + 1.6 + radius, Z_S - 1.4 - radius)
	var lim := CX - 0.5 - radius
	if z < GAL_Z1 - 0.3 - radius:
		lim = (STAIR_X - 0.25 - radius) if z < STAIR_Z0 + 0.4 else (CX - 0.5 - radius)
	elif z < GAL_Z0 - 0.3 - radius:
		lim = GAL_X - 0.4 - radius
	x = clampf(x, -lim, lim)
	for o: Vector3 in obstacles:
		var d := Vector2(x - o.x, z - o.y)
		var r := o.z + radius
		if d.length_squared() < r * r:
			var l := d.length()
			d = d / l if l > 0.002 else Vector2.RIGHT
			x = o.x + d.x * r
			z = o.y + d.y * r
	return Vector3(x, p.y, z)
