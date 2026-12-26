extends "res://scripts/asylum_courtyard.gd"
## Undead Asylum car (asylum_car_1), return visit only: the sunken canal vault under the courtyard that Space Nomad falls into when
## the central flagstones give way (scripts/asylum_demon_event.gd). Built with the courtyard's own kit, materials and helpers, so it
## reads as the same masonry one storey down. Hall-local metres, under the courtyard; floor at y = -canal_depth.
##   - A long vault running north-south: a paved central walk, a shallow water channel each side with dressed kerbs, side walks
##   - Both long walls are arcades of pointed arches over barred cells (iron grilles, a skull or bones behind some), torches on
##     the piers between them; a shallow stone barrel vault with transverse ribs springs off the wall tops
##   - In the middle the vault is broken open where the courtyard floor fell through: jagged ledges, cut masonry, daylight
##     falling down the shaft, the fallen slabs heaped below
##   - North end: an arched gate with a portcullis, the EXIT, opening onto stairs that climb toward daylight
##   - South end: culvert grates where the channels run out, a bricked-up arch
##   - Chains hang from the ribs, rubble lies along the walls, braziers either side of the gate
## The car scales the hall node, so everything here scales with asylum_car_scale too.
## Dec 21 rework (the Undead Demon's second phase is fought here): the vault is wider and longer, the side walks stand ankle
## deep in water, and the cells are real rooms behind the wall. Every other cell stands open (its grille swung back inside):
## those are the only shelter from the demon's sky dive. Each grille is its own node (cell_grilles) so the demon can rip one
## off (RIP_SIDE / RIP_BAY) to carry as a shield. The ring of vault round the shaft (hole grown by BREAK_GROW) is built as
## its own meshes (break_root) with a wider shaft behind it (wide_shaft): break_vault() brings it down when the dive lands.

# ---------------------------------------------------------------- layout (hall-local metres)
const CW := 12.0           # half-width (inner face of the side walls)
const CZ_N := -24.0       # inner face of the north wall (gate)
const CZ_S := 17.0        # inner face of the south wall (culverts)
const CH_IN := 7.6        # water channel, inner edge
const CH_OUT := 9.0       # water channel, outer edge
const CH_DEEP := 0.42      # channel bed below the floor
const WALL_T_C := 0.9
const SPRING_H := 3.9      # wall top / vault springing, above the floor
const CROWN_Y := -0.62     # vault crown (absolute): just under the courtyard floor
const BAYS_C := 8
const CELL_HW := 1.5      # cell opening half-width
const CELL_SPRING := 1.25  # cell arch springing, above the floor
const CELL_DEEP := 3.6     # cell depth behind the wall
const GATE_HW := 2.1
const GATE_SPRING := 2.9   # gate arch springing, above the floor
const PASSAGE_LEN := 9.0   # passage + stairs behind the gate
const STAIR_RISE := 2.8
const RIP_SIDE := 1.0      # the cell whose grille the demon tears off: east wall ...
const RIP_BAY := 3         # ... fourth bay from the south (level with the shaft)
const BREAK_GROW := 3.2    # how far round the shaft the vault comes down when the sky dive lands

var fy: float = -8.0
## The broken-open part of the vault (x, z rectangle, hall metres): the same rectangle as the courtyard hole.
var hole: Rect2
var portcullis: Node3D
var gate_light: OmniLight3D
var shaft: MeshInstance3D
var shaft_dust: GPUParticles3D
var water_mats: Array[StandardMaterial3D] = []
## Cell grilles by key ("E3" = east wall, bay 3; "W0" ...): Node3D at the hinge (south jamb), bars running along local -z.
var cell_grilles: Dictionary = {}
## Thin blockers across the barred cells' openings, same keys (freed when a grille is ripped off).
var cell_blockers: Dictionary = {}
## Open cells: Vector3(side, centre z, bay index).
var open_cells: Array[Vector3] = []
## Candle lights of the open cells (the event flares them while the demon is in the sky).
var cell_lights: Array[OmniLight3D] = []
## The vault ring that falls when the sky dive lands, the rectangle it covers, and the wider shaft shown after.
var break_root: Node3D
var break_rect: Rect2
var wide_shaft: Node3D
var _narrow_shaft: Array[MeshInstance3D] = []
var vault_broken: bool = false
var _vr: float = 0.0       # vault radius
var _vyc: float = 0.0      # vault centre height

func build_canal(owner_car: Node3D, root: Node3D, depth: float, hole_rect: Rect2) -> void:
	car = owner_car
	hall = root
	fy = -absf(depth)
	hole = hole_rect
	rng.seed = 9137
	M.register()
	k = Kit.new()
	solids = StaticBody3D.new()
	solids.name = "CanalSolids"
	hall.add_child(solids)
	var rise := CROWN_Y - (fy + SPRING_H)
	_vr = (CW * CW + rise * rise) / (2.0 * rise)
	_vyc = CROWN_Y - _vr
	_floor()
	k.commit(hall, false, "CanalFloor")
	for s: float in [-1.0, 1.0]:
		_side_wall(s)
		k.commit(hall, true, "CanalWall%s" % ("E" if s > 0 else "W"))
	break_rect = hole.grow(BREAK_GROW)
	_vault()
	k.commit(hall, true, "CanalVault")
	break_root = Node3D.new()
	break_root.name = "CanalVaultBreak"
	hall.add_child(break_root)
	_vault_break()
	k.commit(break_root, true, "CanalVaultBreak")
	_shaft_walls(hole)
	_narrow_shaft = k.commit(hall, true, "CanalShaft")
	wide_shaft = Node3D.new()
	wide_shaft.name = "CanalShaftWide"
	wide_shaft.visible = false
	hall.add_child(wide_shaft)
	_shaft_walls(break_rect)
	k.commit(wide_shaft, true, "CanalShaftWide")
	_north_gate()
	k.commit(hall, true, "CanalGate")
	_south_wall()
	k.commit(hall, true, "CanalSouth")
	_dressing()
	k.commit(hall, true, "CanalDressing")
	_water()
	_shaft_light()

## Height of the vault's underside above (x), hall metres.
func vault_y(x: float) -> float:
	return _vyc + sqrt(maxf(_vr * _vr - x * x, 0.0))

func _in_hole(x: float, z: float, pad: float = 0.0) -> bool:
	return x > hole.position.x - pad and x < hole.end.x + pad and z > hole.position.y - pad and z < hole.end.y + pad

func _in_break(x: float, z: float) -> bool:
	return break_rect.has_point(Vector2(x, z))

static func cell_key(s: float, idx: int) -> String:
	return ("E" if s > 0.0 else "W") + str(idx)

static func cell_open(_s: float, idx: int) -> bool:
	return idx % 2 == 0

## Centre z of bay `idx` (0 = southernmost).
static func bay_z(idx: int) -> float:
	var bay := (CZ_S - CZ_N) / BAYS_C
	return CZ_S - bay * (idx + 0.5)

## True when (x, z) (hall metres) is inside one of the open cells, behind the wall line.
func in_open_cell(x: float, z: float) -> bool:
	if absf(x) < CW + 0.25:
		return false
	for c: Vector3 in open_cells:
		if signf(x) == c.x and absf(z - c.y) < CELL_HW + 0.55:
			return true
	return false

## The dive has landed: the vault ring round the shaft is gone and the wider shaft shows the sky.
func break_vault() -> void:
	if vault_broken:
		return
	vault_broken = true
	break_root.visible = false
	wide_shaft.visible = true
	for mi in _narrow_shaft:
		if is_instance_valid(mi):
			mi.visible = false
	# The narrow column of light gives way to open daylight falling through the wider break.
	if shaft != null:
		shaft.visible = false
	var day := SpotLight3D.new()
	day.name = "ShaftDaylight"
	day.light_color = Color(0.74, 0.8, 0.95)
	day.light_energy = 0.0
	day.spot_range = absf(fy) + 8.0
	day.spot_angle = 46.0
	day.spot_angle_attenuation = 0.7
	day.spot_attenuation = 0.6
	day.shadow_enabled = true
	day.position = Vector3(break_rect.get_center().x, 4.0, break_rect.get_center().y)
	day.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	hall.add_child(day)
	day.create_tween().tween_property(day, "light_energy", 5.5, 1.6)

# ---------------------------------------------------------------- floor + channels

func _floor() -> void:
	# Dark earth bed under the paving (like the courtyard's), so joints, missing slabs and the floor under the cell grilles and
	# the portcullis show dirt instead of the bare void. Kept off the water channels so it never covers the water.
	_bed(-CH_IN, CH_IN, CZ_N - 1.0 - 2.6, CZ_S)
	for s: float in [-1.0, 1.0]:
		_bed(CH_OUT if s > 0 else -(CW + WALL_T_C + 0.1), CW + WALL_T_C + 0.1 if s > 0 else -CH_OUT, CZ_N, CZ_S)
	_paving(-CH_IN + 0.02, CH_IN - 0.02, CZ_N, CZ_S, fy, Vector2(1.0, 1.8), Vector2(0.9, 1.3), 1.4)
	for s: float in [-1.0, 1.0]:
		var xa := CH_OUT + 0.02 if s > 0 else -CW
		var xb := CW if s > 0 else -(CH_OUT + 0.02)
		_paving(xa, xb, CZ_N, CZ_S, fy, Vector2(0.6, 1.1), Vector2(0.55, 0.95), 1.8)
		# Channel: rubble bed, dressed kerb blocks down both edges.
		var cx := s * (CH_IN + CH_OUT) * 0.5
		k.tint = Color(0.32, 0.33, 0.3)
		k.box(M.RUBBLE, Vector3(cx, fy - CH_DEEP - 0.05, (CZ_N + CZ_S) * 0.5), Vector3(CH_OUT - CH_IN, 0.1, CZ_S - CZ_N + 0.6), Basis.IDENTITY, 0, 0.0)
		k.tint = Color(1, 1, 1)
		for edge: float in [CH_IN, CH_OUT]:
			var ex := s * edge + (s * 0.14 if edge == CH_IN else -s * 0.14)
			var z := CZ_N
			while z < CZ_S - 0.02:
				var l := minf(rng.randf_range(0.7, 1.3), CZ_S - z)
				_box(M.ASHLAR, Vector3(ex, fy - CH_DEEP * 0.5 - 0.02, z + l * 0.5), Vector3(0.28, CH_DEEP + 0.04, l - 0.02), Basis.IDENTITY, 0.03, _tint(0.45, 0.65))
				z += l
		# A few stones and silt humps showing through the water.
		for i in 9:
			var p := Vector3(cx + rng.randf_range(-0.55, 0.55), fy - CH_DEEP + 0.04, rng.randf_range(CZ_N + 1.0, CZ_S - 1.0))
			_box(M.ASHLAR, p, Vector3(rng.randf_range(0.15, 0.45), 0.12, rng.randf_range(0.12, 0.4)), Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, 0.0)), 0.03, _tint(0.3, 0.5))
	# One flat floor collider (water is walked through ankle deep: flush with the floor), out under the gate passage too.
	var zn := CZ_N - PASSAGE_LEN - 1.0
	_solid_box(Vector3(0, fy - 0.25, (zn + CZ_S + 1.0) * 0.5), Vector3((CW + WALL_T_C + CELL_DEEP + 1.0) * 2.0, 0.5, CZ_S + 1.0 - zn))
	# Water strips: their own thin bodies so footsteps splash there (RoomCharacterSfxManager reads footstep_surface).
	var wet := StaticBody3D.new()
	wet.name = "CanalWater"
	wet.set_meta("footstep_surface", "water")
	hall.add_child(wet)
	for s: float in [-1.0, 1.0]:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		# The channel and the flooded side walk beyond it, out to the back of the cells.
		var x_out := CW + WALL_T_C + CELL_DEEP
		sh.size = Vector3(x_out - CH_IN, 0.1, CZ_S - CZ_N)
		cs.shape = sh
		cs.position = Vector3(s * (CH_IN + x_out) * 0.5, fy - 0.048, (CZ_N + CZ_S) * 0.5)
		wet.add_child(cs)

func _bed(x0: float, x1: float, z0: float, z1: float) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "CanalBed"
	var pm := PlaneMesh.new()
	pm.size = Vector2(x1 - x0, z1 - z0)
	mi.mesh = pm
	mi.material_override = M.get_mat(M.DIRT)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3((x0 + x1) * 0.5, fy - 0.06, (z0 + z1) * 0.5)
	hall.add_child(mi)

func _water() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.035
	noise.fractal_octaves = 3
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 6.0
	nt.noise = noise
	for s: float in [-1.0, 1.0]:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.03, 0.045, 0.04, 0.9)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.12
		m.metallic = 0.0
		m.metallic_specular = 0.6
		m.normal_enabled = true
		m.normal_texture = nt
		m.normal_scale = 0.35
		m.uv1_scale = Vector3(0.6, 4.0, 1.0)
		water_mats.append(m)
		var mi := MeshInstance3D.new()
		mi.name = "CanalWaterSurface"
		var pm := PlaneMesh.new()
		pm.size = Vector2(CH_OUT - CH_IN, CZ_S - CZ_N + 1.4)
		mi.mesh = pm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(s * (CH_IN + CH_OUT) * 0.5, fy - 0.07, (CZ_N + CZ_S) * 0.5)
		hall.add_child(mi)
		# Standing water over the side walk and into the cells: a thin dark film a finger deep over the paving.
		var film := StandardMaterial3D.new()
		film.albedo_color = Color(0.03, 0.045, 0.04, 0.62)
		film.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		film.roughness = 0.08
		film.metallic_specular = 0.7
		film.normal_enabled = true
		film.normal_texture = nt
		film.normal_scale = 0.22
		film.uv1_scale = Vector3(1.6, 5.0, 1.0)
		water_mats.append(film)
		var x_out := CW + WALL_T_C + CELL_DEEP
		var fm := MeshInstance3D.new()
		fm.name = "CanalFloodFilm"
		var fpm := PlaneMesh.new()
		fpm.size = Vector2(x_out - CH_OUT - 0.1, CZ_S - CZ_N)
		fm.mesh = fpm
		fm.material_override = film
		fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fm.position = Vector3(s * (CH_OUT + 0.1 + x_out) * 0.5, fy + 0.055, (CZ_N + CZ_S) * 0.5)
		hall.add_child(fm)
	# Shallow pools on the central walk under the shaft and by the gate (rain and seep).
	var pools := [Vector3(-2.6, 9.5, 2.4), Vector3(3.4, -12.5, 2.0), Vector3(-4.6, -17.5, 1.6), Vector3(4.8, 12.6, 1.5), Vector3(0.6, -1.0, 3.0)]
	for pl: Vector3 in pools:
		var pm2 := StandardMaterial3D.new()
		pm2.albedo_color = Color(0.03, 0.045, 0.04, 0.55)
		pm2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pm2.roughness = 0.06
		pm2.metallic_specular = 0.75
		pm2.normal_enabled = true
		pm2.normal_texture = nt
		pm2.normal_scale = 0.18
		var pool := MeshInstance3D.new()
		pool.name = "CanalPool"
		var disc := CylinderMesh.new()
		disc.top_radius = pl.z
		disc.bottom_radius = pl.z
		disc.height = 0.004
		disc.radial_segments = 28
		pool.mesh = disc
		pool.material_override = pm2
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pool.position = Vector3(pl.x, fy + 0.012, pl.y)
		pool.scale = Vector3(1.0, 1.0, rng.randf_range(0.6, 0.9))
		pool.rotation.y = rng.randf() * TAU
		hall.add_child(pool)

# ---------------------------------------------------------------- side walls: arcades over barred cells

func _side_wall(s: float) -> void:
	var bay := (CZ_S - CZ_N) / BAYS_C
	var x_face := s * CW
	var xc := s * (CW + WALL_T_C * 0.5)
	var top := fy + SPRING_H
	for i in BAYS_C:
		var za := CZ_S - bay * i
		var zb := za - bay
		var zc := (za + zb) * 0.5
		# Coursed facing with the pointed cell opening left out.
		var y := fy
		while y < top - 0.02:
			var hc := minf(rng.randf_range(0.3, 0.4), top - y)
			var hw := _cell_half_width(y + hc * 0.5 - fy)
			var segs: Array[Vector2] = []
			if hw > 0.0:
				segs.append(Vector2(zb, zc - hw - 0.02))
				segs.append(Vector2(zc + hw + 0.02, za))
			else:
				segs.append(Vector2(zb, za))
			for sg: Vector2 in segs:
				var z0 := sg.x
				while z0 < sg.y - 0.03:
					var l := minf(rng.randf_range(0.45, 1.1), sg.y - z0)
					if sg.y - (z0 + l) < 0.22:
						l = sg.y - z0
					var low := y - fy < 1.0
					_box(M.ASHLAR, Vector3(xc, y + hc * 0.5, z0 + l * 0.5), Vector3(WALL_T_C - rng.randf_range(0.0, 0.05), hc - 0.014, l - 0.014), Basis.IDENTITY, 0.03, _tint(0.42, 0.6) if low else _tint(0.5, 0.78))
					z0 += l
			y += hc
		_cell_arch(s, zc)
		_canal_cell(s, zc, i)
	# Piers between the bays (and at both ends): projecting quoined pilasters with a corbel under each vault rib.
	for i in BAYS_C + 1:
		var z := CZ_S - bay * i
		var y := fy
		var big := true
		while y < top - 0.35:
			var h := minf(rng.randf_range(0.42, 0.58), top - 0.35 - y)
			_box(M.ASHLAR, Vector3(x_face - s * 0.14, y + h * 0.5, z), Vector3(0.36, h - 0.012, 0.95 if big else 0.72), Basis.IDENTITY, 0.035, _tint(0.5, 0.76))
			y += h
			big = not big
		_box(M.ASHLAR, Vector3(x_face - s * 0.24, top - 0.2, z), Vector3(0.62, 0.36, 1.05), Basis.IDENTITY, 0.04, _tint(0.55, 0.72))
		_solid_box(Vector3(x_face - s * 0.14, (fy + top) * 0.5, z), Vector3(0.36, top - fy, 0.95))
		if i > 0 and i < BAYS_C:
			_wall_torch(Vector3(x_face - s * 0.34, fy + 2.35, z), Vector3(-s, 0, 0))
	# The wall is solid between the cell openings and over them; every opening is a doorway (a barred cell has a thin blocker
	# across it instead, which goes when its grille is torn off).
	var open_hw := CELL_HW - 0.06
	var z_edge := CZ_S + 1.0
	for i in BAYS_C:
		var zc2 := CZ_S - bay * (i + 0.5)
		_solid_box(Vector3(xc, (fy + CROWN_Y) * 0.5, (z_edge + zc2 + open_hw) * 0.5), Vector3(WALL_T_C, CROWN_Y - fy, z_edge - (zc2 + open_hw)))
		z_edge = zc2 - open_hw
		var head := fy + CELL_SPRING + 1.75
		_solid_box(Vector3(xc, (head + CROWN_Y) * 0.5, zc2), Vector3(WALL_T_C, CROWN_Y - head, open_hw * 2.0))
		# The cell: back wall, both side walls, ceiling.
		var cell_h := CELL_SPRING + sqrt(3.0) * CELL_HW + 0.3
		var cx0 := s * (CW + WALL_T_C)
		var cx1 := s * (CW + WALL_T_C + CELL_DEEP)
		_solid_box(Vector3(cx1 + s * 0.2, fy + cell_h * 0.5, zc2), Vector3(0.4, cell_h, CELL_HW * 2.0 + 1.4))
		for e: float in [-1.0, 1.0]:
			_solid_box(Vector3((cx0 + cx1) * 0.5, fy + cell_h * 0.5, zc2 + e * (CELL_HW + 0.65)), Vector3(CELL_DEEP, cell_h, 0.3))
		_solid_box(Vector3((cx0 + cx1) * 0.5, fy + cell_h + 0.15, zc2), Vector3(CELL_DEEP, 0.3, CELL_HW * 2.0 + 1.6))
		if cell_open(s, i):
			open_cells.append(Vector3(s, zc2, i))
		else:
			var body := StaticBody3D.new()
			body.name = "CellBars" + cell_key(s, i)
			var bcs := CollisionShape3D.new()
			var bsh := BoxShape3D.new()
			bsh.size = Vector3(0.2, 3.6, open_hw * 2.0)
			bcs.shape = bsh
			body.add_child(bcs)
			body.position = Vector3(s * (CW + 0.32), fy + 1.8, zc2)
			hall.add_child(body)
			cell_blockers[cell_key(s, i)] = body
	_solid_box(Vector3(xc, (fy + CROWN_Y) * 0.5, (z_edge + CZ_N - 1.0) * 0.5), Vector3(WALL_T_C, CROWN_Y - fy, z_edge - (CZ_N - 1.0)))
	# Wall above the springing, behind the vault (closes the gap when looking up the shaft).
	k.tint = Color(0.5, 0.5, 0.5)
	k.box(M.RUBBLE, Vector3(xc, (top + CROWN_Y) * 0.5, (CZ_N + CZ_S) * 0.5), Vector3(WALL_T_C, CROWN_Y - top + 0.3, CZ_S - CZ_N + 2.0), Basis.IDENTITY, 0, 0.0)
	k.tint = Color(1, 1, 1)

## Half-width of a cell's pointed (equilateral) arch opening at height h above the floor; 0 = above the apex.
func _cell_half_width(h: float) -> float:
	if h <= CELL_SPRING:
		return CELL_HW
	var r := CELL_HW * 2.0
	var u := h - CELL_SPRING
	if u >= r:
		return 0.0
	return maxf(sqrt(r * r - u * u) - CELL_HW, 0.0)

## Voussoir ring round a cell's pointed arch, a shade proud of the wall face.
func _cell_arch(s: float, zc: float) -> void:
	var x := s * (CW + 0.36)
	var r := CELL_HW * 2.0
	var depth := 0.36
	for side: float in [-1.0, 1.0]:
		# Arc centred on the opposite springing point, from the springing (0) up to the apex.
		var cz := zc - side * CELL_HW
		var a_top := acos(CELL_HW / r)
		var n := 7
		for i in n:
			var a0 := lerpf(0.0, a_top, float(i) / n)
			var a1 := lerpf(0.0, a_top, float(i + 1) / n)
			var am := (a0 + a1) * 0.5
			var rm := r + depth * 0.5
			var pos := Vector3(x, fy + CELL_SPRING + sin(am) * rm, cz + side * cos(am) * rm)
			var arc := rm * (a1 - a0)
			var b := Basis(Vector3.RIGHT, PI * 0.5 - side * am)
			_box(M.ASHLAR, pos, Vector3(WALL_T_C + 0.1, depth, arc - 0.02), b, 0.03, _tint(0.5, 0.74))
	# Keystone.
	_box(M.ASHLAR, Vector3(x, fy + CELL_SPRING + sqrt(3.0) * CELL_HW + depth * 0.45, zc), Vector3(WALL_T_C + 0.16, depth + 0.16, 0.34), Basis.IDENTITY, 0.03, _tint(0.55, 0.75))

## Dark cell behind a grille: rubble walls, a little straw-coloured grit, sometimes a skull, bones or a slumped chain.
func _canal_cell(s: float, zc: float, idx: int) -> void:
	var x0 := s * (CW + WALL_T_C)
	var x1 := s * (CW + WALL_T_C + CELL_DEEP)
	var hw := CELL_HW + 0.5
	var h := CELL_SPRING + sqrt(3.0) * CELL_HW + 0.3
	k.tint = Color(0.32, 0.31, 0.3)
	k.box(M.RUBBLE, Vector3(x1 + s * 0.2, fy + h * 0.5, zc), Vector3(0.4, h, hw * 2.0 + 0.4), Basis.IDENTITY, 0, 0.0)
	for e: float in [-1.0, 1.0]:
		k.box(M.RUBBLE, Vector3((x0 + x1) * 0.5, fy + h * 0.5, zc + e * (hw + 0.15)), Vector3(CELL_DEEP, h, 0.3), Basis.IDENTITY, 0, 0.0)
	k.box(M.RUBBLE, Vector3((x0 + x1) * 0.5, fy + h + 0.15, zc), Vector3(CELL_DEEP, 0.3, hw * 2.0 + 0.6), Basis.IDENTITY, 0, 0.0)
	k.tint = Color(0.22, 0.21, 0.2)
	k.box(M.RUBBLE, Vector3((x0 + x1) * 0.5, fy + 0.02, zc), Vector3(CELL_DEEP, 0.04, hw * 2.0), Basis.IDENTITY, 0, 0.0)
	k.tint = Color(1, 1, 1)
	_cell_grille(s, zc, idx)
	match idx % 3:
		0:
			_place_prop("Skull", Vector3((x0 + x1) * 0.5 + s * 0.3, fy + 0.04, zc + rng.randf_range(-0.6, 0.6)), Vector3(0, rng.randf() * TAU, 0.3), 0.32, M.get_mat(M.BONE))
			_place_prop("Bone", Vector3((x0 + x1) * 0.5, fy + 0.03, zc + 0.4), Vector3(0, rng.randf() * TAU, PI * 0.5), 0.3, M.get_mat(M.BONE))
		1:
			k.tint = Color(0.5, 0.46, 0.44)
			k.chain(Vector3(x1 - s * 0.05, fy + 1.6, zc - 0.5), Vector3((x0 + x1) * 0.5, fy + 0.05, zc + 0.2), 0.3, 0.07, M.IRON)
			k.tint = Color(1, 1, 1)
		_:
			_place_prop("Skull2", Vector3((x0 + x1) * 0.5 + s * 0.4, fy + 0.04, zc - 0.5), Vector3(0, rng.randf() * TAU, 0.0), 0.3, M.get_mat(M.BONE))
	if cell_open(s, idx):
		# Candle stubs burn in the open cells: a warm glow in the doorway that marks them out as shelter.
		var cl := _light(Vector3((x0 + x1) * 0.5, fy + 1.1, zc), Color(1.0, 0.55, 0.22), 0.9, 4.6)
		torches.append(cl)
		cell_lights.append(cl)
		_flame(Vector3(x1 - s * 0.3, fy + 0.34, zc + 0.9), 0.24)
		_flame(Vector3(x1 - s * 0.45, fy + 0.2, zc - 1.0), 0.2)
		for cb: Vector3 in [Vector3(x1 - s * 0.3, 0.0, zc + 0.9), Vector3(x1 - s * 0.45, 0.0, zc - 1.0)]:
			k.tint = Color(0.82, 0.78, 0.66)
			k.cyl(M.BONE, Vector3(cb.x, fy + 0.04, cb.z), Vector3(cb.x, fy + (0.34 if cb.z > zc else 0.2), cb.z), 0.045, 0.035, 8, true)
			k.tint = Color(1, 1, 1)
		# A stone bench against the back wall.
		_box(M.ASHLAR, Vector3(x1 - s * 0.45, fy + 0.42, zc), Vector3(0.7, 0.16, 1.5), Basis.IDENTITY, 0.03, _tint(0.42, 0.6))
		for e2: float in [-1.0, 1.0]:
			_box(M.ASHLAR, Vector3(x1 - s * 0.45, fy + 0.19, zc + e2 * 0.55), Vector3(0.55, 0.34, 0.26), Basis.IDENTITY, 0.03, _tint(0.4, 0.56))

## Iron grille filling a cell's arch: square bars up to the arch curve, three straps, spiked foot, two hinge straps. Its own
## node, hinged on the south jamb: shut across a barred cell, swung back into an open one.
func _cell_grille(s: float, zc: float, idx: int) -> void:
	var node := Node3D.new()
	node.name = "CellGrille" + cell_key(s, idx)
	node.position = Vector3(s * (CW + 0.32), fy, zc + CELL_HW)
	hall.add_child(node)
	var gk := Kit.new()
	gk.tint = Color(0.55, 0.5, 0.48) if idx % 2 == 0 else Color(0.62, 0.52, 0.45)
	var n := 13
	for i in n:
		var lz := -(0.1 + (CELL_HW * 2.0 - 0.2) * i / (n - 1))
		var d := absf(lz + CELL_HW)
		var r := CELL_HW * 2.0
		var h := CELL_SPRING + sqrt(maxf(r * r - pow(CELL_HW + d, 2.0), 0.0)) - 0.05
		gk.box(M.IRON, Vector3(0, h * 0.5, lz), Vector3(0.05, h, 0.05), Basis.IDENTITY, 0, 0.008)
		gk.cyl(M.IRON, Vector3(0, 0.0, lz), Vector3(0, -0.08, lz), 0.03, 0.0, 4, false)
	for yy: float in [0.35, 1.2, CELL_SPRING + 0.9]:
		var hw := _cell_half_width(yy) - 0.05
		gk.box(M.IRON, Vector3(s * 0.02, yy, -CELL_HW), Vector3(0.06, 0.08, hw * 2.0), Basis.IDENTITY, 0, 0.01)
	# Lock plate and ring on the latch side, hinge knuckles on the jamb side.
	gk.tint = Color(0.44, 0.4, 0.38)
	gk.box(M.IRON, Vector3(-s * 0.03, 1.2, -CELL_HW * 2.0 + 0.24), Vector3(0.05, 0.3, 0.24), Basis.IDENTITY, 0, 0.012)
	gk.ring(M.IRON, Vector3(-s * 0.07, 1.1, -CELL_HW * 2.0 + 0.24), Vector3(1, 0, 0), 0.07, 0.014, 12, 5)
	for hy: float in [0.35, 1.2]:
		gk.cyl(M.IRON, Vector3(0, hy - 0.09, -0.04), Vector3(0, hy + 0.09, -0.04), 0.045, 0.045, 8, true)
	gk.tint = Color(1, 1, 1)
	gk.commit(node, true, "Grille")
	if cell_open(s, idx):
		node.rotation.y = -s * deg_to_rad(80.0 + 4.0 * (idx % 3))
	cell_grilles[cell_key(s, idx)] = node

# ---------------------------------------------------------------- vault

func _vault() -> void:
	var zn := CZ_N - 0.3
	var zs := CZ_S + 0.3
	var hx0 := hole.position.x
	var hx1 := hole.end.x
	var hz0 := hole.position.y
	var hz1 := hole.end.y
	var out := Vector3(0, 60.0, 0)
	var shade := func(_u: float, _v: float) -> Color:
		return _tint(0.62, 0.8)
	# Four pieces round the ring that comes down later (break_rect): north, south, and the two strips beside it.
	hx0 = maxf(break_rect.position.x, -CW)
	hx1 = minf(break_rect.end.x, CW)
	hz0 = break_rect.position.y
	hz1 = break_rect.end.y
	_vault_piece(-CW, CW, zn, hz0, out, shade)
	_vault_piece(-CW, CW, hz1, zs, out, shade)
	_vault_piece(-CW, hx0, hz0, hz1, out, shade)
	_vault_piece(hx1, CW, hz0, hz1, out, shade)
	_vault_ribs(false)

## The ring between the shaft and break_rect: its own meshes, so break_vault() can take it away.
func _vault_break() -> void:
	var out := Vector3(0, 60.0, 0)
	var shade := func(_u: float, _v: float) -> Color:
		return _tint(0.6, 0.78)
	var bx0 := maxf(break_rect.position.x, -CW)
	var bx1 := minf(break_rect.end.x, CW)
	var bz0 := break_rect.position.y
	var bz1 := break_rect.end.y
	_vault_piece(bx0, bx1, bz0, hole.position.y, out, shade)
	_vault_piece(bx0, bx1, hole.end.y, bz1, out, shade)
	_vault_piece(bx0, hole.position.x, hole.position.y, hole.end.y, out, shade)
	_vault_piece(hole.end.x, bx1, hole.position.y, hole.end.y, out, shade)
	_vault_ribs(true)
	# Fill between the vault and the courtyard bed over the ring (what shows when you look up past the lip).
	k.tint = Color(0.42, 0.4, 0.38)
	for r: Rect2 in [Rect2(bx0, bz0, bx1 - bx0, hole.position.y - bz0), Rect2(bx0, hole.end.y, bx1 - bx0, bz1 - hole.end.y),
			Rect2(bx0, hole.position.y, hole.position.x - bx0, hole.size.y), Rect2(hole.end.x, hole.position.y, bx1 - hole.end.x, hole.size.y)]:
		if r.size.x > 0.1 and r.size.y > 0.1:
			k.box(M.RUBBLE, Vector3(r.get_center().x, -0.2, r.get_center().y), Vector3(r.size.x, 0.16, r.size.y), Basis.IDENTITY, 0, 0.0)
	k.tint = Color(1, 1, 1)

func _vault_ribs(in_break: bool) -> void:
	# Transverse ribs on every pier and between: dressed voussoirs, broken off where the shaft cut through.
	var bay := (CZ_S - CZ_N) / BAYS_C
	for i in BAYS_C * 2 + 1:
		var z := CZ_S - bay * 0.5 * i
		var n := 24
		for q in n:
			var x0 := lerpf(-CW, CW, float(q) / n)
			var x1 := lerpf(-CW, CW, float(q + 1) / n)
			var xm := (x0 + x1) * 0.5
			if _in_hole(xm, z, 0.25) or _in_break(xm, z) != in_break:
				continue
			var y0 := vault_y(x0)
			var y1 := vault_y(x1)
			var mid := Vector3(xm, (y0 + y1) * 0.5 - 0.2, z)
			var b := Basis(Vector3.BACK, atan2(y1 - y0, x1 - x0))
			var broken := _in_hole(xm, z, 1.1)
			_box(M.ASHLAR, mid + (Vector3(0, -rng.randf_range(0.0, 0.1), 0) if broken else Vector3.ZERO), Vector3(Vector2(x1 - x0, y1 - y0).length() - 0.03, 0.42, 0.5), b * (Basis.from_euler(Vector3(rng.randf_range(-0.15, 0.15), 0, rng.randf_range(-0.2, 0.2))) if broken else Basis.IDENTITY), 0.03, _tint(0.52, 0.72))

func _vault_piece(x0: float, x1: float, z0: float, z1: float, out: Vector3, shade: Callable) -> void:
	if x1 - x0 < 0.05 or z1 - z0 < 0.05:
		return
	var nu := maxi(int((x1 - x0) / 0.6), 2)
	var nv := maxi(int((z1 - z0) / 1.5), 1)
	k.tint = Color(1, 1, 1)
	var pf := func(u: float, v: float) -> Vector3:
		var x := lerpf(x0, x1, u)
		return Vector3(x, vault_y(x), lerpf(z0, z1, v))
	k.surf(M.RUBBLE, nu, nv, pf, Vector2(x1 - x0, z1 - z0) * 0.9, out, shade)

## Cut faces round the broken shaft (vault + fill + the courtyard bed), with jagged blocks hanging off the lip.
func _shaft_walls(rect: Rect2) -> void:
	var hx0 := maxf(rect.position.x, -CW + 0.3)
	var hx1 := minf(rect.end.x, CW - 0.3)
	var hz0 := rect.position.y
	var hz1 := rect.end.y
	k.tint = Color(0.5, 0.48, 0.46)
	for x: float in [hx0, hx1]:
		var s := signf(x)
		var yb := vault_y(x) - 0.12
		k.box(M.RUBBLE, Vector3(x + s * 0.2, (yb - 0.03) * 0.5, (hz0 + hz1) * 0.5), Vector3(0.4, -0.03 - yb, hz1 - hz0 + 0.4), Basis.IDENTITY, 0, 0.0)
	var step := 0.6
	for z: float in [hz0, hz1]:
		var s := -1.0 if z == hz0 else 1.0
		var x := hx0 - 0.2
		while x < hx1 + 0.2:
			var xm := x + step * 0.5
			var yb := vault_y(xm) - 0.12
			k.box(M.RUBBLE, Vector3(xm, (yb - 0.03) * 0.5, z + s * 0.2), Vector3(step + 0.02, -0.03 - yb, 0.4), Basis.IDENTITY, 0, 0.0)
			x += step
	k.tint = Color(1, 1, 1)
	# Jagged lip: broken voussoirs and fill stones sticking out into the shaft and hanging below the vault line.
	var perim := 2.0 * ((hx1 - hx0) + (hz1 - hz0))
	var count := int(perim * 2.2)
	for i in count:
		var t := rng.randf() * perim
		var p: Vector3
		var inward: Vector3
		if t < hx1 - hx0:
			p = Vector3(hx0 + t, 0, hz0)
			inward = Vector3(0, 0, 1)
		elif t < 2.0 * (hx1 - hx0):
			p = Vector3(hx0 + t - (hx1 - hx0), 0, hz1)
			inward = Vector3(0, 0, -1)
		elif t < 2.0 * (hx1 - hx0) + (hz1 - hz0):
			p = Vector3(hx0, 0, hz0 + t - 2.0 * (hx1 - hx0))
			inward = Vector3(1, 0, 0)
		else:
			p = Vector3(hx1, 0, hz0 + t - 2.0 * (hx1 - hx0) - (hz1 - hz0))
			inward = Vector3(-1, 0, 0)
		var vy := vault_y(p.x)
		var y := lerpf(vy - 0.25, -0.2, pow(rng.randf(), 1.6))
		var sz := Vector3(rng.randf_range(0.25, 0.75), rng.randf_range(0.18, 0.45), rng.randf_range(0.25, 0.6))
		var stick := rng.randf_range(0.0, 0.5) * (1.0 if y < vy + 0.4 else 0.4)
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.6, 0.6), rng.randf() * TAU, rng.randf_range(-0.6, 0.6)))
		_box(M.ASHLAR if rng.randf() < 0.6 else M.RUBBLE, p + inward * stick + Vector3(0, y, 0), sz, b, 0.03, _tint(0.42, 0.72))

# ---------------------------------------------------------------- north: the gate (EXIT) and the stair up

func _north_gate() -> void:
	var zf := CZ_N
	var t := 1.0
	var r := GATE_HW
	# Coursed wall up to the vault, the gate's round arch left open.
	var y := fy
	while y < CROWN_Y - 0.05:
		var hc := minf(rng.randf_range(0.32, 0.42), CROWN_Y - y)
		var hy := y + hc * 0.5 - fy
		var hw := GATE_HW if hy < GATE_SPRING else (sqrt(maxf(r * r - pow(hy - GATE_SPRING, 2.0), 0.0)) if hy - GATE_SPRING < r else 0.0)
		var segs: Array[Vector2] = []
		if hw > 0.0:
			segs.append(Vector2(-CW, -hw - 0.02))
			segs.append(Vector2(hw + 0.02, CW))
		else:
			segs.append(Vector2(-CW, CW))
		for sg: Vector2 in segs:
			var x0 := sg.x
			while x0 < sg.y - 0.03:
				var l := minf(rng.randf_range(0.5, 1.15), sg.y - x0)
				if sg.y - (x0 + l) < 0.22:
					l = sg.y - x0
				var xm := x0 + l * 0.5
				if y < vault_y(absf(xm) + l * 0.5) + 0.1:
					_box(M.ASHLAR, Vector3(xm, y + hc * 0.5, zf - t * 0.5), Vector3(l - 0.014, hc - 0.014, t), Basis.IDENTITY, 0.03, _tint(0.45, 0.72))
				x0 += l
		y += hc
	# Archivolt: two rings of voussoirs and a skull keystone (like the courtyard door above).
	for ring_i in 2:
		var rr := r + 0.22 + ring_i * 0.42
		var n := 15 + ring_i * 2
		for i in n:
			var a0 := PI * i / n
			var a1 := PI * (i + 1) / n
			var am := (a0 + a1) * 0.5
			var key := i == n / 2 and ring_i == 0
			var pos := Vector3(cos(am) * rr, fy + GATE_SPRING + sin(am) * rr, zf + 0.06 + ring_i * 0.05)
			_box(M.ASHLAR, pos, Vector3(rr * (a1 - a0) - 0.02, 0.42 + (0.14 if key else 0.0), t + 0.14), Basis(Vector3.BACK, am - PI * 0.5), 0.03, _tint(0.5, 0.78))
	_place_prop("Skull", Vector3(0, fy + GATE_SPRING + r + 0.42, zf + 0.42), Vector3(0, 0, 0), 0.55, M.get_mat(M.BONE))
	# Jambs: big dressed blocks either side.
	for s: float in [-1.0, 1.0]:
		var yy := fy
		var big := true
		while yy < fy + GATE_SPRING - 0.05:
			var h := minf(rng.randf_range(0.5, 0.65), fy + GATE_SPRING - yy)
			_box(M.ASHLAR, Vector3(s * (GATE_HW + (0.3 if big else 0.22)), yy + h * 0.5, zf + 0.04), Vector3(0.6 if big else 0.44, h - 0.014, t + 0.12), Basis.IDENTITY, 0.035, _tint(0.5, 0.75))
			yy += h
			big = not big
	# Solid: wall either side of the gate and over it (the gate itself is the car's EXIT blocker until it opens).
	for s: float in [-1.0, 1.0]:
		_solid_box(Vector3(s * (GATE_HW + (CW - GATE_HW) * 0.5 + 0.2), (fy + CROWN_Y) * 0.5, zf - t * 0.5), Vector3(CW - GATE_HW + 0.4, CROWN_Y - fy, t))
	_solid_box(Vector3(0, (fy + GATE_SPRING + r + CROWN_Y) * 0.5, zf - t * 0.5), Vector3(GATE_HW * 2.0 + 0.2, CROWN_Y - (fy + GATE_SPRING + r), t))
	# Portcullis in its slot (its own node so the car can raise it).
	portcullis = Node3D.new()
	portcullis.name = "CanalPortcullis"
	portcullis.position = Vector3(0, fy, zf - t * 0.5)
	hall.add_child(portcullis)
	var pk := Kit.new()
	var ph := GATE_SPRING + r + 0.4
	pk.tint = Color(0.5, 0.45, 0.42)
	var bars := 13
	for i in bars:
		var x := -GATE_HW + 0.12 + (GATE_HW * 2.0 - 0.24) * i / (bars - 1)
		pk.box(M.IRON, Vector3(x, ph * 0.5 + 0.1, 0), Vector3(0.07, ph, 0.07), Basis.IDENTITY, 0, 0.01)
		pk.cyl(M.IRON, Vector3(x, 0.1, 0), Vector3(x, -0.12, 0), 0.05, 0.0, 4, false)
	var yb := 0.35
	while yb < ph:
		pk.box(M.IRON, Vector3(0, yb, 0.05), Vector3(GATE_HW * 2.0 + 0.2, 0.07, 0.06), Basis.IDENTITY, 0, 0.01)
		yb += 0.42
	pk.tint = Color(0.62, 0.54, 0.48)
	var rx := -GATE_HW + 0.12
	while rx < GATE_HW:
		var ry := 0.35
		while ry < ph:
			pk.ball(M.IRON, Vector3(rx, ry, 0.09), Vector3(0.035, 0.035, 0.025), 6, 3)
			ry += 0.42
		rx += (GATE_HW * 2.0 - 0.24) / (bars - 1)
	pk.tint = Color(1, 1, 1)
	pk.commit(portcullis, true, "Portcullis")
	# Behind it: a short passage, then stairs climbing north toward pale daylight.
	var zb := zf - t
	var z_stair := zb - 2.6
	k.tint = Color(0.55, 0.53, 0.5)
	for s: float in [-1.0, 1.0]:
		k.box(M.RUBBLE, Vector3(s * (GATE_HW + 0.3), fy + 3.4, zb - PASSAGE_LEN * 0.5), Vector3(0.6, 6.8, PASSAGE_LEN), Basis.IDENTITY, 0, 0.0)
		_solid_box(Vector3(s * (GATE_HW + 0.3), fy + 3.4, zb - PASSAGE_LEN * 0.5), Vector3(0.6, 6.8, PASSAGE_LEN))
	k.box(M.RUBBLE, Vector3(0, fy + GATE_SPRING + r + 0.6, zb - PASSAGE_LEN * 0.5), Vector3(GATE_HW * 2.0 + 1.2, 0.4, PASSAGE_LEN), Basis.IDENTITY, 0, 0.0)
	k.tint = Color(1, 1, 1)
	_paving(-GATE_HW, GATE_HW, z_stair, zb, fy, Vector2(0.7, 1.2), Vector2(0.6, 0.9), 0.8)
	var steps := 12
	var run := (PASSAGE_LEN - 2.6) / steps
	for i in steps:
		var sy := STAIR_RISE * (i + 1) / steps
		var sz := z_stair - run * (i + 0.5)
		_course_row(M.ASHLAR, -GATE_HW, GATE_HW, Vector3(0, fy + sy * 0.5, sz), Vector2(sy, run), Vector2(0.8, 1.5))
	_solid_ramp(Vector3(0, fy, z_stair), Vector3(0, fy + STAIR_RISE, z_stair - PASSAGE_LEN + 2.6), GATE_HW, fy - 0.3)
	# Daylight at the top of the stair: a pale glowing doorway and the light it throws down the steps.
	var glow := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(GATE_HW * 2.0, 3.6)
	glow.mesh = q
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = Color(0.85, 0.88, 0.95)
	glow.material_override = gm
	glow.position = Vector3(0, fy + STAIR_RISE + 1.8, zb - PASSAGE_LEN + 0.05)
	hall.add_child(glow)
	exit_glow = glow
	_solid_box(Vector3(0, fy + 3.4, zb - PASSAGE_LEN - 0.15), Vector3(GATE_HW * 2.0 + 1.0, 6.8, 0.3))
	gate_light = _light(Vector3(0, fy + STAIR_RISE + 1.6, zb - PASSAGE_LEN + 1.6), Color(0.78, 0.84, 1.0), 0.35, 9.0)
	# Braziers either side of the gate.
	for s: float in [-1.0, 1.0]:
		_brazier(Vector3(s * 3.9, fy, zf + 1.4))

## Where the car puts its EXIT trigger: in the passage just behind the portcullis.
func exit_trigger_pos() -> Vector3:
	return Vector3(0, fy + 1.9, CZ_N - 2.2)

# ---------------------------------------------------------------- south: culverts + bricked-up arch

func _south_wall() -> void:
	var zf := CZ_S
	var t := 1.0
	var y := fy
	while y < CROWN_Y - 0.05:
		var hc := minf(rng.randf_range(0.32, 0.42), CROWN_Y - y)
		var x0 := -CW
		while x0 < CW - 0.03:
			var l := minf(rng.randf_range(0.5, 1.15), CW - x0)
			if CW - (x0 + l) < 0.22:
				l = CW - x0
			var xm := x0 + l * 0.5
			var cul := absf(absf(xm) - (CH_IN + CH_OUT) * 0.5) < (CH_OUT - CH_IN) * 0.5 + 0.1 and y < fy + 0.8
			if not cul and y < vault_y(absf(xm) + l * 0.5) + 0.1:
				_box(M.ASHLAR, Vector3(xm, y + hc * 0.5, zf + t * 0.5), Vector3(l - 0.014, hc - 0.014, t), Basis.IDENTITY, 0.03, _tint(0.42, 0.68))
			x0 += l
		y += hc
	_solid_box(Vector3(0, (fy + CROWN_Y) * 0.5, zf + t * 0.5), Vector3(CW * 2.0 + 2.0, CROWN_Y - fy, t))
	# Culvert mouths where the channels run out under the wall: arched heads, grates, darkness behind.
	for s: float in [-1.0, 1.0]:
		var cx := s * (CH_IN + CH_OUT) * 0.5
		var w := (CH_OUT - CH_IN) * 0.5 + 0.1
		for i in 7:
			var a := PI * (i + 0.5) / 7.0
			_box(M.ASHLAR, Vector3(cx + cos(a) * (w + 0.12), fy + 0.4 + sin(a) * (w * 0.6 + 0.12), zf + 0.05), Vector3(0.26, 0.22, t + 0.1), Basis(Vector3.BACK, a - PI * 0.5), 0.03, _tint(0.45, 0.65))
		_box(M.SOOT, Vector3(cx, fy, zf + 0.9), Vector3(w * 2.0, 1.6, 0.1), Basis.IDENTITY, 0.0, Color(1, 1, 1))
		k.tint = Color(0.48, 0.44, 0.42)
		for b in 7:
			var bx := cx - w + 0.1 + (w * 2.0 - 0.2) * b / 6.0
			k.box(M.IRON, Vector3(bx, fy - 0.05, zf + 0.25), Vector3(0.05, 1.0, 0.05), Basis.IDENTITY, 0, 0.008)
		k.box(M.IRON, Vector3(cx, fy + 0.3, zf + 0.22), Vector3(w * 2.0, 0.07, 0.06), Basis.IDENTITY, 0, 0.01)
		k.tint = Color(1, 1, 1)
	# Bricked-up arch in the middle: rubble infill inside a ring of voussoirs.
	var r := 2.6
	for i in 13:
		var a0 := PI * i / 13.0
		var a1 := PI * (i + 1) / 13.0
		var am := (a0 + a1) * 0.5
		_box(M.ASHLAR, Vector3(cos(am) * (r + 0.2), fy + 1.6 + sin(am) * (r + 0.2), zf - 0.06), Vector3((r + 0.2) * (a1 - a0) - 0.02, 0.4, 0.3), Basis(Vector3.BACK, am - PI * 0.5), 0.03, _tint(0.5, 0.72))
	k.tint = Color(0.6, 0.57, 0.54)
	k.box(M.RUBBLE, Vector3(0, fy + 1.6 + r * 0.45, zf - 0.04), Vector3(r * 1.8, r * 0.9, 0.12), Basis.IDENTITY, 0, 0.0)
	k.box(M.RUBBLE, Vector3(0, fy + 0.8, zf - 0.04), Vector3(r * 2.0, 1.6, 0.12), Basis.IDENTITY, 0, 0.0)
	k.tint = Color(1, 1, 1)
	for s: float in [-1.0, 1.0]:
		_wall_torch(Vector3(s * 3.4, fy + 2.4, zf - 0.08), Vector3(0, 0, -1))

# ---------------------------------------------------------------- chains, rubble, bones

func _dressing() -> void:
	# Chains hanging from the ribs, some ending in hooks or open shackles; two swags between ribs.
	var bay := (CZ_S - CZ_N) / BAYS_C
	var spots := [Vector2(-3.4, CZ_S - bay * 0.5), Vector2(4.2, CZ_S - bay * 1.0), Vector2(-10.4, -10.0), Vector2(10.6, -4.3),
		Vector2(2.8, -12.9), Vector2(-2.2, -15.6), Vector2(-10.4, 6.2), Vector2(10.3, 9.4), Vector2(-5.6, -20.4), Vector2(5.2, 13.8)]
	for sp: Vector2 in spots:
		if _in_hole(sp.x, sp.y, 0.6):
			continue
		var top := Vector3(sp.x, vault_y(sp.x) - 0.38, sp.y)
		var length := rng.randf_range(1.4, 3.2)
		var bottom := top - Vector3(0, length, 0)
		k.tint = Color(0.5, 0.46, 0.44)
		k.chain(top, bottom, 0.0, 0.12, M.IRON)
		if rng.randf() < 0.6:
			var hook := PackedVector3Array([bottom, bottom + Vector3(0, -0.25, 0), bottom + Vector3(0.12, -0.38, 0), bottom + Vector3(0.22, -0.26, 0), bottom + Vector3(0.2, -0.16, 0)])
			k.tube(M.IRON, Kit.smooth(hook, 3), 0.035, 0.015, 6)
		else:
			k.ring(M.IRON, bottom + Vector3(0, -0.14, 0), Vector3(0, 0, 1), 0.13, 0.028, 14, 5)
		k.tint = Color(1, 1, 1)
	k.tint = Color(0.46, 0.42, 0.4)
	k.chain(Vector3(-6.0, vault_y(6.0) - 0.35, -16.1), Vector3(-1.0, vault_y(1.0) - 0.35, -16.1), 1.1, 0.11, M.IRON)
	k.chain(Vector3(1.6, vault_y(1.6) - 0.35, 9.6), Vector3(7.4, vault_y(7.4) - 0.35, 9.6), 0.9, 0.11, M.IRON)
	k.tint = Color(1, 1, 1)
	# Rubble along the walls (cover, and things the demon has to go round).
	_rubble_heap(Vector3(-10.7, fy, -14.6), 1.2, 0.8)
	_rubble_heap(Vector3(10.8, fy, 4.6), 1.1, 0.65)
	_rubble_heap(Vector3(-10.9, fy, 9.3), 0.9, 0.55)
	_rubble_heap(Vector3(10.8, fy, -19.8), 1.0, 0.6)
	# A fallen column drum by the south wall.
	k.tint = _tint(0.55, 0.72)
	k.cyl(M.ASHLAR, Vector3(-3.4, fy + 0.38, 15.4), Vector3(-1.9, fy + 0.4, 15.9), 0.38, 0.37, 14, true)
	k.tint = Color(1, 1, 1)
	_solid_cyl(Vector3(-2.65, fy, 15.65), 0.6, 0.78)
	_ob(-2.65, 15.65, 0.85)
	# Bones washed up along the channel kerbs.
	for i in 6:
		var s := -1.0 if i % 2 == 0 else 1.0
		_place_prop("Bone", Vector3(s * (CH_OUT + 0.5), fy + 0.03, rng.randf_range(CZ_N + 2.0, CZ_S - 2.0)), Vector3(0, rng.randf() * TAU, PI * 0.5), 0.3, M.get_mat(M.BONE))

# ---------------------------------------------------------------- daylight down the shaft

## Pale column of light and drifting dust under the broken vault; hidden until the floor gives way.
func _shaft_light() -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 tint = vec3(0.62, 0.66, 0.75);
uniform float strength = 0.06;
varying float hgt;
void vertex() { hgt = VERTEX.y + 0.5; }
void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fade = smoothstep(0.0, 0.45, hgt) * mix(0.55, 1.0, hgt);
	ALBEDO = tint * strength * fade * pow(facing, 3.0);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	shaft = MeshInstance3D.new()
	shaft.name = "ShaftLight"
	var bm := BoxMesh.new()
	var top := vault_y(0.0)
	bm.size = Vector3(hole.size.x * 0.55, top - fy, hole.size.y * 0.55)
	shaft.mesh = bm
	shaft.material_override = m
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shaft.position = Vector3(hole.get_center().x + 0.6, (top + fy) * 0.5, hole.get_center().y - 0.4)
	shaft.rotation = Vector3(0.0, 0.0, -0.06)
	shaft.visible = false
	hall.add_child(shaft)
	shaft_dust = GPUParticles3D.new()
	shaft_dust.name = "ShaftDust"
	shaft_dust.amount = 160
	shaft_dust.lifetime = 9.0
	shaft_dust.preprocess = 9.0
	shaft_dust.emitting = false
	shaft_dust.visibility_aabb = AABB(Vector3(-hole.size.x, -(top - fy), -hole.size.y), Vector3(hole.size.x * 2.0, (top - fy) * 2.0, hole.size.y * 2.0))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(hole.size.x * 0.4, (top - fy) * 0.5, hole.size.y * 0.4)
	pm.direction = Vector3(0.1, -1, 0.05)
	pm.spread = 40.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.2
	pm.gravity = Vector3(0, -0.02, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.4
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	shaft_dust.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.025, 0.025)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.albedo_color = Color(1.0, 0.96, 0.9, 0.2)
	var dot_g := Gradient.new()
	dot_g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var dot := GradientTexture2D.new()
	dot.gradient = dot_g
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 16
	dot.height = 16
	qm.albedo_texture = dot
	q.material = qm
	shaft_dust.draw_pass_1 = q
	shaft_dust.position = shaft.position
	hall.add_child(shaft_dust)

# ---------------------------------------------------------------- footing for the demon (hall metres)

## Canal floor the demon may stand on (x, z rectangle), clear of the walls, piers and the gate.
func arena_rect(margin: float) -> Rect2:
	return Rect2(-CW + 0.5 + margin, CZ_N + 1.0 + margin, (CW - 0.5 - margin) * 2.0, (CZ_S - CZ_N) - 2.0 - margin * 2.0)
