extends "res://scripts/car_enemy_base.gd"
## Pirate Map enemies (island_car_1), built in code. Both are Water element (enemy_element is pushed in by the car).
##   Kind.CRAB (enemy_tide_crab):        sandy-shell Tide Crab. Scuttles sideways around the player, raises a claw (telegraph), pinches.
##   Crabs walk the terrain the car gives them (ground / keep_in / obstacles); without those they stay on y = 0 inside `bounds`.
##   Kind.SERPENT (enemy_lagoon_serpent): Lagoon Serpent lurking in a channel. Slides along the channel under the surface, rises when
##                                        the player gets close, rears back (telegraph glow) and lunges. Only hittable while surfaced.
## Optional models (replace the placeholder; front +Z, feet at y=0): res://assets/enemies/tide_crab.glb, lagoon_serpent.glb

enum Kind { CRAB, SERPENT }
enum State { WALK, TELEGRAPH, STRIKE, RECOVER, LURK, RISE, SINK, BUBBLE }

const Kit := preload("res://scripts/pirate_kit.gd")
const Tex := preload("res://scripts/island_textures.gd")
const MODEL_PATHS := ["res://assets/enemies/tide_crab.glb", "res://assets/enemies/lagoon_serpent.glb"]
const AQUA := Color(0.3, 1.6, 2.0)
const CORAL := Color(2.2, 0.8, 0.6)

var kind: int = Kind.CRAB
var move_speed: float = 2.8
var attack_cooldown: float = 1.2
var serpent_range: float = 7.0
## Tide Crab bubble shots: seconds between volleys (0 = never), damage, projectile speed (m/s), max range (m) and telegraph time (s).
var bubble_interval: float = 4.0
var bubble_damage: float = 8.0
var bubble_speed: float = 3.6
var bubble_range: float = 11.0
var bubble_telegraph: float = 0.8
## Crabs on uneven ground: func(x, z) -> height, func(pos) -> nearest allowed spot, and Vector3(x, z, radius) things to walk round.
var ground: Callable
var keep_in: Callable
var obstacles: Array = []
var _near: Array = []
var _bubble_cd: float = 2.0
var _bubbles: Array = []

var state: int = State.WALK
var _strafe_dir: float = 1.0
var _strafe_time: float = 2.0
var _struck: bool = false
var _dash_dir: Vector3 = Vector3.ZERO
var _claw_r: Node3D
var _legs: Array = []
var _claw_l: Node3D
var _eye_mat: StandardMaterial3D
var _surface: float = 0.0
var _segs: Array[MeshInstance3D] = []
var _head: Node3D
var _head_mat: StandardMaterial3D
var _jaw: Node3D
var _glow: OmniLight3D
var _spray: CPUParticles3D
var _rear: float = 0.0

func _ready() -> void:
	model_path = MODEL_PATHS[kind]
	model_height = 1.3 if kind == Kind.CRAB else 2.0
	spark_color = Color(0.5, 1.6, 2.4)
	if kind == Kind.CRAB:
		contact_damage = 10.0
		_hit_offset = Vector3(0.0, 0.7, 0.0)
		_strafe_dir = 1.0 if randf() < 0.5 else -1.0
		_strafe_time = randf_range(1.2, 2.2)
		state = State.WALK
	else:
		contact_damage = 14.0
		_hit_offset = Vector3(0.0, 0.3, 0.0)
		state = State.LURK
	for o: Vector3 in obstacles:
		if Vector2(o.x - position.x, o.y - position.z).length() < 34.0:
			_near.append(o)
	obstacles = []
	super._ready()

func _on_ready_done() -> void:
	if not _use_model and kind == Kind.CRAB:
		_merge_crab_parts()
	for mi: MeshInstance3D in _rig.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

## Performance: the crab is built from ~340 primitive parts, which drew as ~340 objects (and again for every shadow split).
## Bakes them into one mesh per material for the body and for each part that moves (leg pivots, pincers); looks unchanged.
## Every crab has the same shape, so the baked meshes are made once and shared; each crab keeps its own materials (hit flash, eye glow).
static var _baked: Dictionary = {} # root index -> ArrayMesh

func _merge_crab_parts() -> void:
	var roots: Array[Node3D] = [_rig]
	for l: Dictionary in _legs:
		roots.append(l["node"] as Node3D)
	for c: Node3D in [_claw_r, _claw_l]:
		if c != null:
			roots.append(c)
	for ri in roots.size():
		var r := roots[ri]
		var bake := not _baked.has(ri)
		var tools: Dictionary = {} # Material -> SurfaceTool (or null when the shared mesh already exists), in first-use order
		var parts: Array[MeshInstance3D] = []
		_gather_parts(r, Transform3D.IDENTITY, roots, tools, parts, bake)
		if parts.size() < 2:
			continue
		if bake:
			var mesh := ArrayMesh.new()
			for m: Material in tools:
				(tools[m] as SurfaceTool).commit(mesh)
			_baked[ri] = mesh
		var baked: ArrayMesh = _baked[ri]
		if baked.get_surface_count() != tools.size():
			continue # shape differs from the shared bake: keep the separate parts
		for p in parts:
			p.free()
		var mi := MeshInstance3D.new()
		mi.name = "Merged"
		mi.mesh = baked
		var mats := tools.keys()
		for q in mats.size():
			mi.set_surface_override_material(q, mats[q])
		r.add_child(mi)

func _gather_parts(node: Node3D, xf: Transform3D, roots: Array[Node3D], tools: Dictionary, parts: Array[MeshInstance3D], bake: bool) -> void:
	for c in node.get_children():
		if not (c is Node3D) or roots.has(c):
			continue
		var t := xf * (c as Node3D).transform
		var mi := c as MeshInstance3D
		if mi != null and mi.mesh != null and mi.visible and mi.get_child_count() == 0:
			for s in mi.mesh.get_surface_count():
				var m: Material = mi.material_override if mi.material_override != null else mi.mesh.surface_get_material(s)
				if not tools.has(m):
					var st: SurfaceTool = null
					if bake:
						st = SurfaceTool.new()
						st.begin(Mesh.PRIMITIVE_TRIANGLES)
					tools[m] = st
				if bake:
					(tools[m] as SurfaceTool).append_from(mi.mesh, s, t)
			parts.append(mi)
		elif mi == null:
			_gather_parts(c as Node3D, t, roots, tools, parts, bake)

## Body collision (enemy_body.gd): the Lagoon Serpent keeps to its channel; crabs slide round it instead of shoving it.
func _body_pinned() -> bool:
	return kind == Kind.SERPENT

func _clamp_field() -> void:
	super._clamp_field()
	if kind != Kind.CRAB:
		return
	for o: Vector3 in _near:
		var d := Vector2(position.x - o.x, position.z - o.y)
		var r := o.z + 0.7
		if d.length() < r and d.length() > 0.001:
			d = d.normalized() * r
			position.x = o.x + d.x
			position.z = o.y + d.y
	if keep_in.is_valid():
		position = keep_in.call(position)
	if ground.is_valid():
		position.y = lerpf(position.y, float(ground.call(position.x, position.z)), 0.35)

func _can_be_hit() -> bool:
	return kind == Kind.CRAB or _surface > 0.6

func _build_placeholder() -> void:
	if kind == Kind.CRAB:
		_build_crab()
	else:
		_build_serpent()

## Limb (tapered rod) between two points, in `parent` space.
func _limb(parent: Node3D, a: Vector3, b: Vector3, r0: float, r1: float, mat: Material, segs: int = 8) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.bottom_radius = r0
	cm.top_radius = r1
	cm.height = a.distance_to(b)
	cm.radial_segments = segs
	cm.rings = 1
	var mi := _mesh(parent, cm, mat)
	var dir := (b - a).normalized()
	var bas := Basis(Quaternion(Vector3.UP, dir)) if dir.dot(Vector3.UP) > -0.999 else Basis(Vector3.RIGHT, PI)
	mi.transform = Transform3D(bas, (a + b) * 0.5)
	return mi

## Boxy armour segment between two points (w across, h tall).
func _beam(parent: Node3D, a: Vector3, b: Vector3, w: float, h: float, mat: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = Vector3(w, h, a.distance_to(b))
	var mi := _mesh(parent, bm, mat)
	var dir := (b - a).normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	mi.transform = Transform3D(Basis.looking_at(dir, up), (a + b) * 0.5)
	return mi

const CARAPACE_R := Vector3(0.55, 0.286, 0.55)
const CARAPACE_C := Vector3(0.0, 0.34, 0.0)

## Point + surface-aligned basis on the carapace dome (lon 0 = front, +PI/2 = +X side; lat = elevation).
func _dome(lon: float, lat: float, off: float = 0.0) -> Array:
	var d := Vector3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon))
	var n := Vector3(d.x / CARAPACE_R.x, d.y / CARAPACE_R.y, d.z / CARAPACE_R.z).normalized()
	var p := CARAPACE_C + d * CARAPACE_R + n * off
	return [p, Basis(Quaternion(Vector3.UP, n)), n]

func _hexplate(parent: Node3D, pos: Vector3, bas: Basis, r: float, mat: Material, rim: Material, yaw: float = 0.0, h: float = 0.03) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r * 1.04
	cm.height = h
	cm.radial_segments = 6
	cm.rings = 1
	var mi := _mesh(parent, cm, mat, pos)
	mi.basis = bas * Basis(Vector3.UP, yaw)
	var cr := CylinderMesh.new()
	cr.top_radius = r * 1.1
	cr.bottom_radius = r * 1.12
	cr.height = h * 0.6
	cr.radial_segments = 6
	cr.rings = 1
	var mo := _mesh(parent, cr, rim, pos - bas.y * h * 0.25)
	mo.basis = bas * Basis(Vector3.UP, yaw)

## Barnacle: small cone shell with a dark hole.
func _barnacle(parent: Node3D, pos: Vector3, bas: Basis, sc: float, shell_m: Material, hole_m: Material) -> void:
	var cm := CylinderMesh.new()
	cm.bottom_radius = 0.034 * sc
	cm.top_radius = 0.018 * sc
	cm.height = 0.05 * sc
	cm.radial_segments = 7
	cm.rings = 1
	var mi := _mesh(parent, cm, shell_m, pos + bas.y * 0.02 * sc)
	mi.basis = bas
	var hm := CylinderMesh.new()
	hm.bottom_radius = 0.016 * sc
	hm.top_radius = 0.016 * sc
	hm.height = 0.012 * sc
	hm.radial_segments = 6
	var hi := _mesh(parent, hm, hole_m, pos + bas.y * 0.05 * sc)
	hi.basis = bas

func _build_crab() -> void:
	# Techno-crab matching the reference art: domed carapace of overlapping hexagonal rusted-bronze / verdigris plates with rivets and
	# barnacles, jagged spikes, exhaust pipes with steam, glowing side vents and seam lines, a face with two big cyan cyber-eyes, ringed
	# antennae and a fanged plate mouth, servo collars at every limb root, segmented armoured legs with maroon claw tips, and two heavy
	# boxy pincers (piston collar, ribbed cyan vent, serrated maroon fingers, magenta cable).
	var shell := _mat(Color(1, 1, 1), 0.7, 0.5, Color(0.1, 0.6, 0.5), 0.05)
	shell.albedo_texture = Tex.rust_metal(91, Color(0.3, 0.5, 0.44), Color(0.5, 0.28, 0.14), Color(0.25, 0.62, 0.52), 0.35, 0.7, 3)
	shell.uv1_triplanar = true
	shell.uv1_scale = Vector3.ONE * 1.3
	var bronze := _mat(Color(1, 1, 1), 0.65, 0.55)
	bronze.albedo_texture = Tex.rust_metal(92, Color(0.5, 0.4, 0.28), Color(0.6, 0.34, 0.14), Color(0.28, 0.55, 0.45), 0.8, 0.3, 2)
	bronze.uv1_triplanar = true
	bronze.uv1_scale = Vector3.ONE * 1.6
	var barn := _mat(Color(0.6, 0.58, 0.46), 0.95, 0.0)
	var iron := _mat(Color(0.16, 0.17, 0.2), 0.5, 0.8)
	var grey := _mat(Color(0.42, 0.44, 0.47), 0.45, 0.85)
	var maroon := _mat(Color(0.42, 0.1, 0.2), 0.4, 0.5)
	var tooth := _mat(Color(0.75, 0.55, 0.55), 0.5, 0.2)
	var cy := _mat(Color(0.05, 0.1, 0.12), 0.3, 0.2, AQUA, 1.6)
	var mg := _mat(Color(0.1, 0.04, 0.1), 0.3, 0.2, Color(2.0, 0.4, 1.8), 1.6)
	var eye_cy := _mat(Color(0.0, 0.25, 0.3), 0.2, 0.0, Color(0.1, 0.9, 1.1), 1.2)
	var eye_mg := _mat(Color(0.25, 0.0, 0.2), 0.2, 0.0, Color(1.1, 0.15, 0.9), 1.2)
	var cable := _mat(Color(0.7, 0.2, 0.6), 0.6, 0.1)
	var steam := StandardMaterial3D.new()
	steam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	steam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	steam.albedo_color = Color(0.85, 0.92, 0.95, 0.14)
	_eye_mat = eye_cy
	_rig.scale = Vector3.ONE * 1.8
	# --- Carapace dome + belly skirt.
	_sphere(_rig, 0.55, shell, CARAPACE_C, 0.52)
	_sphere(_rig, 0.46, bronze, Vector3(0.0, 0.26, -0.05), 0.4)
	# Overlapping hex plates (alternating bronze / verdigris), skipping the face sector.
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var ring_defs := [[0.3, 9], [0.72, 7], [1.05, 4]]
	var ri := 0
	for rd in ring_defs:
		var lat: float = rd[0]
		var cnt: int = rd[1]
		for k in cnt:
			var lon := TAU * (float(k) + 0.5 * float(ri % 2)) / float(cnt)
			var dl := absf(wrapf(lon, -PI, PI))
			if dl < 1.0 and lat < 0.5:
				continue # the face
			var pd := _dome(lon, lat, 0.012)
			var rr := 0.17 - 0.03 * float(ri)
			_hexplate(_rig, pd[0], pd[1], rr, bronze if (k + ri) % 2 == 0 else shell, iron, rng.randf() * 1.0)
			if rng.randf() < 0.55:
				var bd := _dome(lon + 0.1, lat + 0.05, 0.03)
				_barnacle(_rig, bd[0], bd[1], rng.randf_range(0.8, 1.4), barn, iron)
	for k in 9: # belly skirt plates, bronze
		var pd := _dome(TAU * float(k) / 9.0 + 0.2, -0.32, 0.01)
		if absf(wrapf(TAU * float(k) / 9.0 + 0.2, -PI, PI)) < 0.8:
			continue
		_hexplate(_rig, pd[0], pd[1], 0.14, bronze if k % 2 == 0 else shell, iron, 0.3)
	# Jagged spikes: rear corners, front rim brow, back ridge.
	for sx in [-1.0, 1.0]:
		var s: float = sx
		_limb(_rig, Vector3(s * 0.4, 0.34, -0.38), Vector3(s * 0.78, 0.26, -0.72), 0.085, 0.005, bronze)
		_limb(_rig, Vector3(s * 0.5, 0.3, -0.12), Vector3(s * 0.8, 0.22, -0.2), 0.05, 0.004, bronze)
	for k in 5:
		var pd := _dome(-0.8 + 0.4 * float(k), 0.5, 0.0)
		var n: Vector3 = pd[2]
		_limb(_rig, pd[0], (pd[0] as Vector3) + n * 0.15 + Vector3(0, 0, 0.03), 0.04, 0.004, bronze)
	for k in 3:
		var pd := _dome(PI + (k - 1) * 0.35, 0.95, 0.0)
		var n: Vector3 = pd[2]
		_limb(_rig, pd[0], (pd[0] as Vector3) + n * 0.12, 0.035, 0.004, bronze)
	# Exhaust pipes (grey) with faint steam.
	var pipe_defs := [[Vector3(-0.3, 0.5, -0.22), Vector3(-0.08, 0.2, -0.04)], [Vector3(-0.12, 0.54, -0.34), Vector3(-0.02, 0.2, -0.08)], [Vector3(0.28, 0.5, -0.26), Vector3(0.07, 0.18, -0.05)]]
	for pdf in pipe_defs:
		var base: Vector3 = pdf[0]
		var dv: Vector3 = pdf[1]
		_limb(_rig, base, base + dv, 0.05, 0.045, grey)
		_cyl(_rig, 0.06, 0.03, iron, base + dv * 0.98).position = base + dv * 0.97
		for j in 3:
			var puff := _sphere(_rig, 0.05 + 0.035 * j, steam, base + dv * 1.1 + Vector3(0.02 * j, 0.1 * (j + 1), -0.03 * j))
			puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Glowing side vents (three slits) + thin seam lines.
	for sx in [-1.0, 1.0]:
		var s: float = sx
		_box(_rig, Vector3(0.03, 0.16, 0.16), iron, Vector3(s * 0.5, 0.3, -0.16)).rotation.y = s * 0.25
		for k in 3:
			_box(_rig, Vector3(0.02, 0.11, 0.022), cy, Vector3(s * 0.525, 0.3, -0.2 + 0.05 * k)).rotation.y = s * 0.25
	var seams := [[0.0, 0.05, 0.0, 1.35, cy], [-0.4, 0.25, -0.4, 1.2, mg], [0.4, 0.25, 0.4, 1.2, cy], [-1.0, 0.1, -0.8, 0.9, mg], [1.0, 0.1, 0.8, 0.9, cy]]
	for sm in seams:
		var prev: Array = []
		for k in 5:
			var f := float(k) / 4.0
			var q := _dome(lerpf(float(sm[0]), float(sm[2]), f), lerpf(float(sm[1]), float(sm[3]), f), 0.014)
			if not prev.is_empty():
				_limb(_rig, prev[0], q[0], 0.007, 0.007, sm[4], 5)
			prev = q
	# --- Face: two big cyan cyber-eyes in grey rings, small magenta / cyan lights, ringed antennae, fanged plate mouth.
	for sx in [-1.0, 1.0]:
		var s: float = sx
		var ep := Vector3(s * 0.17, 0.43, 0.5)
		_sphere(_rig, 0.1, iron, ep + Vector3(0, 0, -0.02), 0.9)
		var ring := TorusMesh.new()
		ring.inner_radius = 0.06
		ring.outer_radius = 0.1
		var rn := _mesh(_rig, ring, grey, ep + Vector3(0, 0, 0.03))
		rn.rotation.x = PI * 0.5
		_sphere(_rig, 0.065, eye_cy, ep + Vector3(0, 0, 0.05))
		_sphere(_rig, 0.022, iron, ep + Vector3(0, 0, 0.1))
		_sphere(_rig, 0.022, eye_mg, Vector3(s * 0.3, 0.42, 0.43))
		_sphere(_rig, 0.015, eye_cy, Vector3(s * 0.36, 0.4, 0.4))
		_sphere(_rig, 0.02, eye_mg, Vector3(s * 0.06, 0.36, 0.53))
		# Antenna: ringed, curving up and back.
		var ant := [Vector3(s * 0.08, 0.5, 0.48), Vector3(s * 0.1, 0.78, 0.42), Vector3(s * 0.16, 1.05, 0.22), Vector3(s * 0.24, 1.24, -0.08), Vector3(s * 0.32, 1.3, -0.38)]
		for k in 4:
			_limb(_rig, ant[k], ant[k + 1], 0.018 - 0.003 * k, 0.015 - 0.003 * k, bronze, 6)
			var mid: Vector3 = (ant[k] as Vector3).lerp(ant[k + 1], 0.5)
			_cyl(_rig, 0.024, 0.02, iron, mid)
	_sphere(_rig, 0.02, mg, Vector3(0.0, 0.5, 0.5))
	# Mouth: overlapping plates with fangs.
	for k in 5:
		var mx := -0.13 + 0.065 * float(k)
		var plate := _box(_rig, Vector3(0.07, 0.15, 0.03), bronze if k % 2 == 0 else shell, Vector3(mx, 0.22 - 0.012 * absf(float(k) - 2.0), 0.52 - 0.012 * absf(float(k) - 2.0)))
		plate.rotation.x = -0.25
		plate.rotation.z = (float(k) - 2.0) * 0.12
		_limb(_rig, Vector3(mx, 0.14, 0.52), Vector3(mx, 0.08, 0.55), 0.016, 0.003, tooth, 5)
	_box(_rig, Vector3(0.3, 0.03, 0.03), cy, Vector3(0.0, 0.31, 0.53))
	# --- 8 segmented armoured legs (4 per side): servo collar -> femur -> knee ball -> tibia -> maroon claw tip.
	for sx in [-1.0, 1.0]:
		var s: float = sx
		var li := 0
		for z in [-0.28, -0.1, 0.08, 0.26]:
			var pivot := Node3D.new()
			pivot.position = Vector3(s * 0.4, 0.3, float(z))
			_rig.add_child(pivot)
			var knee := Vector3(s * 0.38, 0.22, 0.0)
			var mid := Vector3(s * 0.5, -0.12, 0.03 * (1.0 if li < 2 else -1.0))
			var foot := Vector3(s * 0.56, -0.3, 0.06 * (1.0 if li < 2 else -1.0))
			var collar := _cyl(pivot, 0.075, 0.07, iron, Vector3(s * 0.03, 0.0, 0.0))
			collar.rotation.z = PI * 0.5
			_beam(pivot, Vector3(s * 0.04, 0.0, 0.0), knee, 0.075, 0.075, shell)
			_beam(pivot, knee * 0.25, knee * 0.6, 0.095, 0.095, bronze) # overlapping armour plate
			_beam(pivot, knee * 0.7, knee * 0.98, 0.09, 0.09, shell)
			_limb(pivot, knee * 0.15 + Vector3(0, 0.045, 0), knee * 0.9 + Vector3(0, 0.045, 0), 0.008, 0.008, cy if li % 2 == 0 else mg, 5) # glowing edge
			_sphere(pivot, 0.062, iron, knee)
			_beam(pivot, knee, mid, 0.06, 0.06, bronze if li % 2 == 0 else shell)
			_beam(pivot, knee.lerp(mid, 0.45), knee.lerp(mid, 0.8), 0.075, 0.075, shell if li % 2 == 0 else bronze)
			_sphere(pivot, 0.042, iron, mid)
			_limb(pivot, mid, foot + Vector3(s * 0.02, -0.05, 0.0), 0.04, 0.012, maroon, 5) # pointed claw tip
			if li % 2 == 1:
				var cp := _mesh(pivot, TorusMesh.new(), cable, knee * 0.5 + Vector3(0, -0.04, 0.05))
				(cp.mesh as TorusMesh).inner_radius = 0.05
				(cp.mesh as TorusMesh).outer_radius = 0.058
				cp.rotation.y = PI * 0.5
			_legs.append({"node": pivot, "side": s, "phase": float(li) * 1.4 + (0.0 if s > 0.0 else PI)})
			li += 1
	# --- Heavy articulated pincers (pivots keep the _claw_r / _claw_l contract: +Z forward, rotation.x lifts).
	for sx in [-1.0, 1.0]:
		var s: float = sx
		var arm := Node3D.new()
		arm.position = Vector3(0.5 * s, 0.38, 0.2)
		_rig.add_child(arm)
		var collar := _cyl(arm, 0.095, 0.1, iron, Vector3(0.0, 0.0, -0.02))
		collar.rotation.x = PI * 0.5
		_beam(arm, Vector3(0, 0.0, 0.0), Vector3(0, 0.03, 0.34), 0.13, 0.13, bronze) # upper arm
		_hexplate(arm, Vector3(0, 0.1, 0.2), Basis(), 0.07, shell, iron, 0.5)
		for zz in [0.1, 0.3]:
			var pc := _cyl(arm, 0.1, 0.045, grey, Vector3(0, 0.02, float(zz))) # piston collars
			pc.rotation.x = PI * 0.5
		_limb(arm, Vector3(0.12 * s, -0.04, 0.08), Vector3(0.13 * s, 0.0, 0.42), 0.022, 0.022, grey, 6) # hydraulic piston
		_sphere(arm, 0.075, iron, Vector3(0.0, 0.03, 0.36)) # wrist joint
		# Forearm: big boxy armour block with ribbed cyan vent + screws + barnacle.
		_box(arm, Vector3(0.3, 0.22, 0.34), bronze, Vector3(0.0, 0.04, 0.55))
		_box(arm, Vector3(0.26, 0.05, 0.3), shell, Vector3(0.0, 0.16, 0.55))
		_hexplate(arm, Vector3(0.0, 0.19, 0.55), Basis(), 0.1, shell, iron, 0.2)
		_box(arm, Vector3(0.02, 0.1, 0.2), iron, Vector3(0.155 * s, 0.05, 0.55))
		for k in 5:
			_box(arm, Vector3(0.026, 0.07, 0.02), cy, Vector3(0.16 * s, 0.05, 0.47 + 0.035 * k))
		for k in 2:
			_sphere(arm, 0.02, iron, Vector3(0.14 * s, 0.1 - 0.1 * float(k), 0.68))
		_barnacle(arm, Vector3(-0.05 * s, 0.2, 0.62), Basis(), 1.2, barn, iron)
		_barnacle(arm, Vector3(0.07 * s, 0.2, 0.46), Basis(), 0.9, barn, iron)
		# Serrated maroon fingers (fixed upper finger + lower finger) with jagged teeth and a glowing cyan edge line.
		var up_pts := [Vector3(0, 0.1, 0.68), Vector3(0, 0.15, 0.9), Vector3(0, 0.1, 1.08), Vector3(0, -0.0, 1.16)]
		var lo_pts := [Vector3(0, -0.03, 0.66), Vector3(0, -0.08, 0.88), Vector3(0, -0.02, 1.04), Vector3(0, 0.08, 1.12)]
		for k in 3:
			_limb(arm, up_pts[k], up_pts[k + 1], 0.075 - 0.02 * float(k), 0.055 - 0.02 * float(k) if k < 2 else 0.004, maroon)
			_limb(arm, lo_pts[k], lo_pts[k + 1], 0.07 - 0.02 * float(k), 0.05 - 0.02 * float(k) if k < 2 else 0.004, maroon)
		for k in 4: # jagged teeth along the inner edges
			var f := 0.2 + 0.2 * float(k)
			var ut: Vector3 = (up_pts[1] as Vector3).lerp(up_pts[3], f) + Vector3(0, -0.05, 0)
			var lt: Vector3 = (lo_pts[1] as Vector3).lerp(lo_pts[3], f) + Vector3(0, 0.05, 0)
			_limb(arm, ut + Vector3(0, 0.02, 0), ut + Vector3(0, -0.045, 0.02), 0.012, 0.003, tooth, 5)
			_limb(arm, lt + Vector3(0, -0.02, 0), lt + Vector3(0, 0.045, 0.02), 0.012, 0.003, tooth, 5)
		_limb(arm, Vector3(0.0, 0.0, 0.7) + Vector3(0, -0.075, 0.0), Vector3(0, -0.07, 1.0), 0.012, 0.01, cy, 5).position += Vector3(0.0, 0.0, 0.0)
		_box(arm, Vector3(0.015, 0.015, 0.3), mg, Vector3(0.0, 0.13, 0.9) + Vector3(0.05 * s, 0.0, 0.0))
		# Magenta cable looping from the wrist.
		var cpts := PackedVector3Array()
		for q in 7:
			var ff := float(q) / 6.0
			cpts.append(Vector3(0.1 * s + 0.07 * s * sin(ff * PI), 0.17 + 0.12 * sin(ff * PI), 0.34 + 0.3 * ff))
		for q in 6:
			_limb(arm, cpts[q], cpts[q + 1], 0.012, 0.012, cable, 5)
		if s < 0.0:
			_claw_l = arm
		else:
			_claw_r = arm

func _animate_legs() -> void:
	var amp := 0.3 if state == State.WALK else 0.05
	for l in _legs:
		var d: Dictionary = l
		var n := d["node"] as Node3D
		var ph: float = d["phase"]
		n.rotation.y = sin(_time * 11.0 + ph) * amp
		n.rotation.z = float(d["side"]) * maxf(sin(_time * 11.0 + ph), 0.0) * amp * 0.6

## Armoured sea serpent: overlapping ribbed plates down a long neck, webbed back fin, horned head with a working jaw.
const SEG_N := 17
const SEG_GAP := 0.21
static var _serpent_meshes: Array = []

static func _lathe_seg() -> ArrayMesh:
	var k := Kit.new()
	k.tint = Color(0.16, 0.78, 0.74)
	# One plate, axis +Z, front edge slipping under the plate ahead.
	var b := Basis(Vector3.RIGHT, PI * 0.5)
	k.lathe(&"brass", Vector3(0, 0, -0.16), PackedVector2Array([Vector2(0.30, 0.0), Vector2(0.345, 0.02), Vector2(0.34, 0.09), Vector2(0.305, 0.20), Vector2(0.27, 0.34)]), 18, b, 2.0, false)
	k.tint = Color(1, 1, 1)
	k.cyl(&"dark", Vector3(0, 0, -0.24), Vector3(0, 0, 0.24), 0.25, 0.25, 14, false) # bellows between plates
	k.tint = Color(0.90, 0.86, 0.66)
	for q in 3: # pale belly scutes
		k.box(&"bone", Vector3(0, -0.315, -0.10 + q * 0.085), Vector3(0.30 - q * 0.02, 0.05, 0.075), Basis(Vector3.RIGHT, 0.14), 0, 0.02)
	k.tint = Color(1, 1, 1)
	for sg: float in [-1.0, 1.0]:
		k.ball(&"neon_cyan", Vector3(sg * 0.335, 0.03, -0.08), Vector3(0.016, 0.03, 0.045), 8, 5)
		k.tint = Color(0.3, 0.8, 0.8)
		k.cyl(&"brass", Vector3(sg * 0.23, 0.22, -0.08), Vector3(sg * 0.33, 0.36, -0.22), 0.035, 0.004, 7)
		k.tint = Color(1, 1, 1)
	# Back fin: bony ray with a web swept toward the tail.
	k.cyl(&"bone", Vector3(0, 0.30, -0.04), Vector3(0, 0.66, -0.26), 0.022, 0.006, 6)
	for sd: float in [-1.0, 1.0]:
		k.quad(&"cloth", Vector3(0, 0.30, 0.02), Vector3(0, 0.30, -0.30), Vector3(0, 0.50, -0.38), Vector3(0, 0.65, -0.26), Vector3(sd, 0, 0), Vector3(0, 0, 1), Vector2.ZERO, Color(0.75, 0.20, 0.30))
	return k.one_mesh()

static func _head_mesh() -> ArrayMesh:
	var k := Kit.new()
	var skin := Color(0.16, 0.78, 0.74)
	k.tint = skin
	k.ball(&"brass", Vector3(0, 0.06, -0.02), Vector3(0.27, 0.24, 0.34), 18, 10) # skull
	k.ball(&"brass", Vector3(0, 0.04, 0.34), Vector3(0.185, 0.125, 0.36), 16, 9) # snout
	k.ball(&"brass", Vector3(0, 0.12, 0.60), Vector3(0.11, 0.07, 0.10), 12, 7) # nose
	for sg: float in [-1.0, 1.0]:
		k.beam(&"brass", Vector3(sg * 0.19, 0.22, -0.10), Vector3(sg * 0.12, 0.17, 0.36), 0.07, 0.06, 0.02) # brow
		k.tint = Color(1, 1, 1)
		k.ball(&"dark", Vector3(sg * 0.185, 0.115, 0.17), Vector3(0.05, 0.055, 0.075), 12, 7)
		k.ball(&"neon_amber", Vector3(sg * 0.215, 0.12, 0.18), Vector3(0.03, 0.038, 0.048), 12, 7)
		k.ball(&"dark", Vector3(sg * 0.242, 0.12, 0.185), Vector3(0.006, 0.034, 0.010), 8, 5)
		k.ball(&"dark", Vector3(sg * 0.055, 0.17, 0.655), Vector3(0.018, 0.014, 0.022), 8, 5)
		# Swept horns, cheek frill.
		k.tube(&"bone", Kit.smooth(PackedVector3Array([Vector3(sg * 0.15, 0.22, -0.14), Vector3(sg * 0.25, 0.40, -0.30), Vector3(sg * 0.27, 0.50, -0.56), Vector3(sg * 0.20, 0.60, -0.80)])), 0.06, 0.008, 8)
		for q in 4:
			var a := -0.75 + q * 0.45
			var tip := Vector3(sg * (0.30 + 0.28 * cos(a)), 0.02 + 0.42 * sin(a), -0.42)
			k.cyl(&"bone", Vector3(sg * 0.22, 0.03 + 0.05 * q, -0.16), tip, 0.02, 0.004, 6)
			if q > 0:
				var b := a - 0.45
				var tip0 := Vector3(sg * (0.30 + 0.28 * cos(b)), 0.02 + 0.42 * sin(b), -0.42)
				for sd: float in [-1.0, 1.0]:
					k.quad(&"cloth", Vector3(sg * 0.22, 0.0 + 0.05 * q, -0.16), tip0 * Vector3(0.94, 0.94, 1), tip * Vector3(0.94, 0.94, 1), Vector3(sg * 0.22, 0.03 + 0.05 * q, -0.16), Vector3(0, 0, sd), Vector3.RIGHT, Vector2.ZERO, Color(0.75, 0.20, 0.30))
		# Upper fangs.
		for q in 6:
			var z := 0.62 - q * 0.075
			k.cyl(&"bone", Vector3(sg * (0.075 + q * 0.016), -0.02, z), Vector3(sg * (0.085 + q * 0.016), -0.02 - (0.15 if q == 1 else 0.075), z + 0.015), 0.020, 0.002, 6)
		k.tint = skin
	k.tint = Color(1, 1, 1)
	return k.one_mesh()

static func _jaw_mesh() -> ArrayMesh:
	var k := Kit.new()
	k.tint = Color(0.16, 0.78, 0.74)
	k.ball(&"brass", Vector3(0, -0.05, 0.30), Vector3(0.155, 0.055, 0.36), 14, 7)
	k.tint = Color(1, 1, 1)
	k.ball(&"cloth", Vector3(0, -0.015, 0.28), Vector3(0.09, 0.03, 0.26), 10, 6)
	for sg: float in [-1.0, 1.0]:
		for q in 5:
			k.cyl(&"bone", Vector3(sg * (0.07 + q * 0.017), -0.03, 0.56 - q * 0.08), Vector3(sg * (0.07 + q * 0.015), 0.06 + (0.05 if q == 0 else 0.0), 0.57 - q * 0.08), 0.017, 0.002, 6)
	return k.one_mesh()

func _build_serpent() -> void:
	if _serpent_meshes.is_empty():
		_serpent_meshes = [_lathe_seg(), _head_mesh(), _jaw_mesh()]
	_head = Node3D.new()
	_rig.add_child(_head)
	var skull := MeshInstance3D.new()
	skull.mesh = _serpent_meshes[1]
	_head.add_child(skull)
	_jaw = Node3D.new()
	_jaw.position = Vector3(0, -0.07, 0.02)
	_head.add_child(_jaw)
	var jm := MeshInstance3D.new()
	jm.mesh = _serpent_meshes[2]
	_jaw.add_child(jm)
	for i in SEG_N:
		var seg := MeshInstance3D.new()
		seg.mesh = _serpent_meshes[0]
		_rig.add_child(seg)
		_segs.append(seg)
	# Throat glow: flares as the strike telegraph.
	_head_mat = _mat(Color(0.05, 0.2, 0.22), 0.3, 0.2, AQUA, 0.5)
	_sphere(_head, 0.10, _head_mat, Vector3(0.0, -0.05, 0.16), 0.5)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(0.3, 1.0, 1.0)
	_glow.light_energy = 0.4
	_glow.omni_range = 4.0
	_glow.position = Vector3(0, 0, 0.5)
	_head.add_child(_glow)
	# Foam ring where the neck breaks the surface.
	_spray = CPUParticles3D.new()
	_spray.amount = 46
	_spray.lifetime = 0.9
	_spray.local_coords = false
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_spray.emission_ring_axis = Vector3.UP
	_spray.emission_ring_radius = 0.55
	_spray.emission_ring_inner_radius = 0.3
	_spray.emission_ring_height = 0.05
	_spray.direction = Vector3.UP
	_spray.spread = 40.0
	_spray.initial_velocity_min = 0.8
	_spray.initial_velocity_max = 2.6
	_spray.gravity = Vector3(0, -7.0, 0)
	_spray.scale_amount_min = 0.4
	_spray.scale_amount_max = 1.1
	var qm := SphereMesh.new()
	qm.radius = 0.035
	qm.height = 0.07
	qm.radial_segments = 6
	qm.rings = 3
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.92, 0.98, 1.0, 0.75)
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.roughness = 0.2
	qm.material = fm
	_spray.mesh = qm
	_spray.position = Vector3(0, 0.35, -0.7)
	_spray.emitting = false
	_rig.add_child(_spray)

# ---------------------------------------------------------------- update

func _update_enemy(delta: float) -> void:
	if kind == Kind.CRAB:
		_update_crab(delta)
	else:
		_update_serpent(delta)

func _update_crab(delta: float) -> void:
	_update_bubbles(delta)
	_animate_legs()
	var to_p := _flat_to_player()
	var dist := to_p.length()
	var swing := sin(_time * 10.0) * 0.12
	match state:
		State.WALK:
			_face(to_p, 5.0, delta)
			if _claw_r != null:
				_claw_r.rotation.y = swing
				_claw_l.rotation.y = -swing
			if _targetable() and dist > 0.1:
				var dir := to_p.normalized()
				var tangent := Vector3(-dir.z, 0.0, dir.x) * _strafe_dir
				var radial := dir * clampf((dist - 2.2) * 0.9, -1.0, 1.0)
				position += (tangent * 0.8 + radial).normalized() * move_speed * delta
				_clamp_field()
				_bubble_cd -= delta
				if bubble_interval > 0.0 and _bubble_cd <= 0.0 and dist > 3.4 and dist <= bubble_range:
					state = State.BUBBLE
					_t = 0.0
				elif _t >= _strafe_time and dist <= 2.9:
					state = State.TELEGRAPH
					_t = 0.0
				elif _t >= _strafe_time:
					_strafe_dir = -_strafe_dir
					_t = 0.0
		State.BUBBLE:
			_face(to_p, 8.0, delta)
			# Telegraph: both claws lift and the eyes flash aqua, then a slow bubble floats out.
			if _claw_r != null:
				_claw_r.rotation.x = lerpf(_claw_r.rotation.x, -0.7, clampf(10.0 * delta, 0.0, 1.0))
				_claw_l.rotation.x = lerpf(_claw_l.rotation.x, -0.7, clampf(10.0 * delta, 0.0, 1.0))
			if _eye_mat != null:
				_eye_mat.emission_energy_multiplier = 1.2 + 5.0 * absf(sin(_t * 18.0))
			if _t >= bubble_telegraph:
				_shoot_bubble()
				if _claw_r != null:
					_claw_r.rotation.x = 0.0
					_claw_l.rotation.x = 0.0
				if _eye_mat != null:
					_eye_mat.emission_energy_multiplier = 1.2
				_bubble_cd = bubble_interval * randf_range(0.85, 1.15)
				state = State.RECOVER
				_t = 0.0
		State.TELEGRAPH:
			_face(to_p, 8.0, delta)
			if _claw_r != null:
				_claw_r.rotation.x = lerpf(_claw_r.rotation.x, -1.1, clampf(14.0 * delta, 0.0, 1.0))
			if _eye_mat != null:
				_eye_mat.emission_energy_multiplier = 1.2 + 5.0 * absf(sin(_t * 26.0))
			if _t >= 0.5:
				state = State.STRIKE
				_t = 0.0
				_struck = false
				if _eye_mat != null:
					_eye_mat.emission_energy_multiplier = 1.2
		State.STRIKE:
			if _claw_r != null:
				_claw_r.rotation.x = 0.5
			if not _struck and _t >= 0.06:
				_struck = true
				var fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
				var now := _flat_to_player()
				if _targetable() and now.length() <= 2.7 and (now.length() < 1.2 or now.normalized().dot(fwd) > 0.3) and _player_pos().y < global_position.y + 1.6:
					hit_player.emit(self)
			if _t >= 0.25:
				state = State.RECOVER
				_t = 0.0
		State.RECOVER:
			if _claw_r != null:
				_claw_r.rotation.x = lerpf(_claw_r.rotation.x, 0.0, clampf(8.0 * delta, 0.0, 1.0))
			if _t >= attack_cooldown:
				state = State.WALK
				_t = 0.0
				_strafe_time = randf_range(1.2, 2.2)
				_strafe_dir = 1.0 if randf() < 0.5 else -1.0

func _pose_serpent(delta: float, target_surface: float) -> void:
	_surface = move_toward(_surface, target_surface, delta * 2.2)
	_hit_offset = Vector3(0.0, lerpf(0.3, 1.5, _surface), 0.0)
	# Swan-neck curve from the head down into the water, then a low hump trailing away behind.
	if _head == null:
		return
	_rear = move_toward(_rear, 1.0 if state == State.TELEGRAPH else (-0.8 if state == State.STRIKE else 0.0), delta * (3.0 if state != State.STRIKE else 9.0))
	var prev := Vector3.ZERO
	for i in SEG_N + 1:
		var s := i * SEG_GAP
		var neck := 1.0 - smoothstep(0.35, 2.1, s)
		var up := lerpf(-1.15, -0.55 + 2.15 * neck + 0.50 * exp(-pow((s - 2.85) / 0.42, 2.0)), _surface)
		var z := -0.10 - s * 0.35 - 0.55 * smoothstep(0.8, 2.0, s) - 1.2 * maxf(s - 2.0, 0.0) * 0.6 - _rear * 0.40 * neck + 0.30 * sin(s * 2.1) * neck
		var p := Vector3(sin(_time * 2.6 - s * 2.0) * (0.06 + 0.07 * s) * _surface, up + 0.04 * sin(_time * 2.0 - s) * _surface, z)
		if i == 0:
			_head.position = p + Vector3(0, 0.04, 0.10)
			_head.rotation = Vector3(0.10 - _rear * 0.35 + 0.05 * sin(_time * 1.7), 0.10 * sin(_time * 1.3), 0.06 * sin(_time * 2.1))
		else:
			var d := (prev - p).normalized()
			var thick := lerpf(0.84, 0.45, smoothstep(0.45, 1.0, s / (SEG_N * SEG_GAP)))
			var b := Basis.looking_at(-d, Vector3(0.0, d.z, -d.y))
			_segs[i - 1].transform = Transform3D(b.scaled_local(Vector3(thick, thick, maxf(prev.distance_to(p) * 4.4, 0.6))), (p + prev) * 0.5)
		prev = p
	_jaw.rotation.x = 0.10 + 0.05 * sin(_time * 2.2) + 0.55 * clampf(absf(_rear), 0.0, 1.0)
	if _glow != null:
		_glow.light_energy = 0.4 * _surface + 1.6 * maxf(_rear, 0.0)
	if _spray != null:
		_spray.emitting = _surface > 0.15 and _surface < 0.98 or state == State.STRIKE

func _update_serpent(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	match state:
		State.LURK:
			_pose_serpent(delta, 0.0)
			if _targetable():
				# Slide along the channel to line up with the player.
				var gx := clampf(_player_pos().x, bounds.position.x, bounds.end.x)
				position.x = move_toward(position.x, gx, move_speed * delta)
				_face(Vector3(0.0, 0.0, -1.0 if _player_pos().z < global_position.z else 1.0), 4.0, delta)
				if dist <= serpent_range and _t >= 1.0:
					state = State.RISE
					_t = 0.0
		State.RISE:
			_pose_serpent(delta, 1.0)
			_face(to_p, 6.0, delta)
			if _surface >= 0.99 and _t >= 0.5:
				state = State.TELEGRAPH
				_t = 0.0
		State.TELEGRAPH:
			_pose_serpent(delta, 1.0)
			_face(to_p, 9.0, delta)
			if _head_mat != null:
				_head_mat.emission_energy_multiplier = 0.5 + 5.0 * absf(sin(_t * 24.0))
			if _t >= 0.6:
				_dash_dir = to_p.normalized() if dist > 0.01 else Vector3(sin(rotation.y), 0.0, cos(rotation.y))
				state = State.STRIKE
				_t = 0.0
				_struck = false
				if _head_mat != null:
					_head_mat.emission_energy_multiplier = 0.5
		State.STRIKE:
			_pose_serpent(delta, 1.0)
			position += _dash_dir * 11.0 * delta
			_clamp_field()
			if not _struck and _targetable() and _flat_to_player().length() < 1.5 and _player_pos().y < global_position.y + 1.8:
				_struck = true
				hit_player.emit(self)
			if _t >= 0.3 or _struck:
				state = State.RECOVER
				_t = 0.0
		State.RECOVER:
			_pose_serpent(delta, 1.0)
			if _t >= attack_cooldown:
				state = State.SINK
				_t = 0.0
		State.SINK:
			_pose_serpent(delta, 0.0)
			if _surface <= 0.01:
				state = State.LURK
				_t = 0.0

func reset_to_idle() -> void:
	super.reset_to_idle()
	state = State.WALK if kind == Kind.CRAB else State.LURK

# ---------------------------------------------------------------- bubble shots

func _shoot_bubble() -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.28
	sm.height = 0.56
	mi.mesh = sm
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.5, 0.9, 1.0, 0.45)
	m.roughness = 0.05
	m.metallic = 0.3
	m.emission_enabled = true
	m.emission = Color(0.3, 0.9, 1.0)
	m.emission_energy_multiplier = 0.8
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(mi)
	var origin := global_position + Vector3(0.0, 0.6, 0.0) + Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * 0.6
	mi.global_position = origin
	var target := _player_pos() + Vector3(0.0, 1.0, 0.0)
	var dir := (target - origin).normalized()
	_bubbles.append({"node": mi, "vel": dir * bubble_speed, "age": 0.0, "start": origin})

func _update_bubbles(delta: float) -> void:
	for i in range(_bubbles.size() - 1, -1, -1):
		var b: Dictionary = _bubbles[i]
		var n: MeshInstance3D = b["node"]
		if not is_instance_valid(n):
			_bubbles.remove_at(i)
			continue
		b["age"] = float(b["age"]) + delta
		n.global_position += (b["vel"] as Vector3) * delta
		n.scale = Vector3.ONE * (1.0 + 0.06 * sin(float(b["age"]) * 9.0))
		var hit := false
		if _targetable():
			var pc := _player_pos() + Vector3(0.0, 0.9, 0.0)
			hit = n.global_position.distance_to(pc) < 0.85
		if hit:
			var keep := contact_damage
			contact_damage = bubble_damage
			hit_player.emit(self)
			contact_damage = keep
			_pop_bubble(n)
			_bubbles.remove_at(i)
		elif float(b["age"]) > 6.0 or (n.global_position - (b["start"] as Vector3)).length() > bubble_range + 4.0 or n.global_position.y < -1.0:
			_pop_bubble(n)
			_bubbles.remove_at(i)

func _pop_bubble(n: MeshInstance3D) -> void:
	var tw := n.create_tween()
	tw.set_parallel(true)
	tw.tween_property(n, "scale", Vector3.ONE * 2.0, 0.15)
	var m := n.material_override as StandardMaterial3D
	if m != null:
		tw.tween_property(m, "albedo_color:a", 0.0, 0.15)
	tw.chain().tween_callback(n.queue_free)

func _die() -> void:
	for b in _bubbles:
		if is_instance_valid(b["node"]):
			_pop_bubble(b["node"])
	_bubbles.clear()
	super._die()
