extends Node3D
## frost_town_passby: an occasional snowy, rundown village that the train rushes past outside frost_car_1.
## Spawned by frost_car_1.gd (which owns the exported tuning variables and passes them in). Layout (from the reference
## mood picture, no assets copied): winding snow road through the middle, central covered well in a small square,
## timber cabins on both sides, a gate arch at the north end, a covered wagon by the road, split-rail fences, bare trees
## and a frozen river behind the town. Everything is built from code primitives (no external assets).
## Local town space: +x points away from the track, z runs along the road. The whole town scrolls along the car (+z).

var passby_chance: float = 0.5
var passby_speed: float = 14.0
var distance_from_track: float = 8.0
var town_scale: float = 1.0
var snow_accumulation: float = 0.7
var track_half_width: float = 6.5
var z_min: float = -27.7
var z_max: float = 17.6
## Broken-car style outside world (telegraph poles + wires, drifts, pine forest, mountains) rushing past the windows.
var scenery_enabled: bool = true
## False = skip the snowfield / snow / scenery built beside the track (the host car already has its own outside).
var outdoors_enabled: bool = true
## Height of the ground the village sits on (Broken car's ground is lower than the deck).
var ground_y: float = 0.0
## 1 or -1 = village always passes on that side; 0 = random side.
var fixed_side: float = 0.0
var scenery_speed: float = 34.0
var scenery_density: float = 1.0

const SCROLL_Z_MIN := -170.0
const SCROLL_Z_MAX := 130.0
var _scroll_items: Array = []

const TOWN_HALF_X := 16.0
const SLAB_HALF_Z := 46.0
const GROUND_TOP := 0.1
const FIRST_CHECK_DELAY := 3.0
const CHECK_INTERVAL := 7.0

var rng := RandomNumberGenerator.new()
var town: Node3D = null
var timer: float = FIRST_CHECK_DELAY
var acc: float = 0.7
var mats: Dictionary = {}

func _ready() -> void:
	name = "frost_town_passby"
	rng.randomize()
	timer = FIRST_CHECK_DELAY
	if outdoors_enabled:
		_build_outdoors()

func _process(delta: float) -> void:
	for d in _scroll_items:
		var n: Node3D = d["n"]
		n.position.z += scenery_speed * delta
		var zmax: float = d["zmax"]
		if n.position.z > zmax:
			n.position.z -= zmax - float(d["zmin"])
	if town == null:
		timer -= delta
		if timer <= 0.0:
			timer = CHECK_INTERVAL
			if rng.randf() < clampf(passby_chance, 0.0, 1.0):
				_spawn_town()
		return
	town.position.z += absf(passby_speed) * delta
	if town.position.z - (SLAB_HALF_Z + 1.0) * town_scale > z_max:
		town.queue_free()
		town = null
		timer = CHECK_INTERVAL

# ---------------------------------------------------------------- helpers

func _m(key: String, col: Color, rough: float = 0.95, metal: float = 0.0) -> StandardMaterial3D:
	if mats.has(key):
		return mats[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	mats[key] = m
	return m

func _snow() -> StandardMaterial3D: return _m("snow", Color(0.93, 0.96, 1.0))
func _timber() -> StandardMaterial3D: return _m("timber", Color(0.3, 0.21, 0.14))
func _timber_old() -> StandardMaterial3D: return _m("timber_old", Color(0.37, 0.33, 0.29))
func _thatch() -> StandardMaterial3D: return _m("thatch", Color(0.42, 0.36, 0.25))
func _shingle() -> StandardMaterial3D: return _m("shingle", Color(0.21, 0.18, 0.16))
func _void() -> StandardMaterial3D: return _m("void", Color(0.02, 0.02, 0.03))
func _road() -> StandardMaterial3D: return _m("road", Color(0.4, 0.36, 0.33))
func _stone() -> StandardMaterial3D: return _m("stone", Color(0.45, 0.46, 0.49))
func _canvas() -> StandardMaterial3D: return _m("canvas", Color(0.55, 0.5, 0.43))
func _ice() -> StandardMaterial3D: return _m("ice", Color(0.6, 0.8, 0.9), 0.08, 0.1)
func _icicle() -> StandardMaterial3D: return _m("icicle", Color(0.8, 0.95, 1.0), 0.1)

func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, shadow: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _cyl(parent: Node3D, pos: Vector3, top: float, bottom: float, h: float, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = h
	cm.radial_segments = 8
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _prism(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = size
	mi.mesh = pm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _blob(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 10
	sm.rings = 5
	mi.mesh = sm
	mi.material_override = mat
	mi.scale = size
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _road_x(z: float) -> float:
	return 3.0 * sin(z * 0.17)

func _rr(a: float, b: float) -> float:
	return rng.randf_range(a, b)

# ---------------------------------------------------------------- outdoors (static, always present)

func _build_outdoors() -> void:
	var outdoors := Node3D.new()
	outdoors.name = "TrackSideSnow"
	add_child(outdoors)
	var zc: float = (z_min + z_max) * 0.5
	for side in [-1.0, 1.0]:
		var s: float = side
		# Snowfield beside the track so the windows never show the bare deck plane.
		_box(outdoors, Vector3(s * (track_half_width + 66.0), 0.0, zc), Vector3(132.0, 0.1, 160.0), _m("field", Color(0.84, 0.9, 0.96)))
		# Snow falling outside the windows.
		var snow := CPUParticles3D.new()
		snow.amount = 420
		snow.lifetime = 7.0
		snow.preprocess = 7.0
		snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		snow.emission_box_extents = Vector3(24.0, 0.1, 32.0)
		snow.position = Vector3(s * (track_half_width + 24.0), 10.0, zc)
		snow.direction = Vector3(0.0, -1.0, 0.0)
		snow.spread = 14.0
		snow.initial_velocity_min = 1.0
		snow.initial_velocity_max = 1.9
		snow.gravity = Vector3(-s * 1.2, -0.3, 0.0)
		var qm := QuadMesh.new()
		qm.size = Vector2(0.1, 0.1)
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		sm.albedo_color = Color(1.0, 1.0, 1.0)
		qm.material = sm
		snow.mesh = qm
		outdoors.add_child(snow)
	if scenery_enabled:
		_build_scenery(outdoors)

## Same outside look as the Broken car: wires and poles, snow drifts, a pine forest and far mountains, all scrolling
## past at train speed. Built on the same plane as the snowfield so the village still sits on it.
func _build_scenery(parent: Node3D) -> void:
	var scenery := Node3D.new()
	scenery.name = "OutsideScenery"
	parent.add_child(scenery)
	var snow := _snow()
	var rock := _m("rock", Color(0.35, 0.38, 0.46), 0.9)
	var pole_mat := _m("pole", Color(0.3, 0.22, 0.16), 0.9)
	var wire_mat := _m("wire", Color(0.05, 0.05, 0.06), 0.5, 0.2)
	var bark := _m("bark", Color(0.25, 0.17, 0.12), 0.9)
	var green := _m("pine_green", Color(0.1, 0.26, 0.18), 0.9)
	var dens: float = clampf(scenery_density, 0.0, 2.0)
	var span: float = SCROLL_Z_MAX - SCROLL_Z_MIN
	var zmid: float = (SCROLL_Z_MAX + SCROLL_Z_MIN) * 0.5
	for side in [-1.0, 1.0]:
		var s: float = side
		var pole_x: float = s * (track_half_width + 3.5)
		# Telegraph wires + poles.
		for wy in [5.5, 6.1]:
			for wx in [-0.9, 0.0, 0.9]:
				_box(scenery, Vector3(pole_x + float(wx), float(wy), zmid), Vector3(0.025, 0.025, span * 1.4), wire_mat)
		for i in 16:
			var holder := Node3D.new()
			holder.position = Vector3(pole_x, GROUND_TOP, SCROLL_Z_MIN + float(i) * (span / 16.0))
			scenery.add_child(holder)
			_box(holder, Vector3(0.0, 4.4, 0.0), Vector3(0.3, 8.8, 0.3), pole_mat)
			_box(holder, Vector3(0.0, 8.3, 0.0), Vector3(3.0, 0.16, 0.16), pole_mat)
			_box(holder, Vector3(0.0, 8.9, 0.0), Vector3(3.0, 0.16, 0.16), pole_mat)
			_box(holder, Vector3(0.0, 8.95, 0.0), Vector3(0.5, 0.14, 0.5), snow)
			_scroll(holder, SCROLL_Z_MIN, SCROLL_Z_MAX)
		# Low snow drifts and rocks just past the poles.
		for i in int(14.0 * dens):
			var holder := Node3D.new()
			holder.position = Vector3(s * _rr(track_half_width + 1.5, track_half_width + 6.0), GROUND_TOP, _rr(SCROLL_Z_MIN, SCROLL_Z_MAX))
			scenery.add_child(holder)
			_blob(holder, Vector3.ZERO, Vector3(_rr(1.5, 3.5), _rr(0.6, 1.4), _rr(1.5, 3.5)), snow if i % 4 != 0 else rock)
			_scroll(holder, SCROLL_Z_MIN, SCROLL_Z_MAX)
		# Pine forest: behind the village (near) and far away (mid).
		for i in int(30.0 * dens):
			_pine(scenery, Vector3(s * _rr(80.0, 130.0), GROUND_TOP, _rr(SCROLL_Z_MIN, SCROLL_Z_MAX)), _rr(6.0, 12.0), bark, green, snow, SCROLL_Z_MIN, SCROLL_Z_MAX)
		for i in int(35.0 * dens):
			_pine(scenery, Vector3(s * _rr(140.0, 250.0), GROUND_TOP, _rr(-450.0, 300.0)), _rr(14.0, 26.0), bark, green, snow, -450.0, 300.0)
		# Far mountains.
		for i in 5:
			var holder := Node3D.new()
			var r: float = _rr(70.0, 140.0)
			var h: float = _rr(70.0, 150.0)
			holder.position = Vector3(s * _rr(280.0, 440.0), GROUND_TOP, -450.0 + float(i) * (750.0 / 5.0))
			scenery.add_child(holder)
			_cyl(holder, Vector3(0.0, h * 0.5, 0.0), r * 0.5, r, h, rock)
			_cyl(holder, Vector3(0.0, h * 0.8, 0.0), r * 0.2, r * 0.42, h * 0.42, snow)
			_scroll(holder, -450.0, 300.0)

func _scroll(n: Node3D, zmin: float, zmax: float) -> void:
	_scroll_items.append({"n": n, "zmin": zmin, "zmax": zmax})

func _pine(parent: Node3D, pos: Vector3, h: float, bark: Material, green: Material, snow: Material, zmin: float, zmax: float) -> void:
	var holder := Node3D.new()
	holder.position = pos
	parent.add_child(holder)
	_cyl(holder, Vector3(0.0, h * 0.1, 0.0), h * 0.04, h * 0.04, h * 0.2, bark)
	for i in 3:
		var r: float = h * (0.3 - 0.08 * float(i))
		var ch: float = h * 0.42
		var y: float = h * (0.18 + 0.27 * float(i)) + ch * 0.5
		_cyl(holder, Vector3(0.0, y, 0.0), 0.01, r, ch, green if i < 2 else snow)
		_cyl(holder, Vector3(0.0, y + ch * 0.12, 0.0), 0.01, r * 0.82, ch * 0.8, snow)
	_scroll(holder, zmin, zmax)

# ---------------------------------------------------------------- spawning

func _spawn_town() -> void:
	acc = clampf(snow_accumulation, 0.0, 1.0)
	town_scale = maxf(town_scale, 0.1)
	town = Node3D.new()
	town.name = "Town"
	var side: float = fixed_side if fixed_side != 0.0 else (1.0 if rng.randf() < 0.5 else -1.0)
	town.scale = Vector3.ONE * town_scale
	town.position = Vector3(side * (track_half_width + maxf(distance_from_track, 0.0) + TOWN_HALF_X * town_scale), ground_y, z_min - (SLAB_HALF_Z + 1.0) * town_scale)
	if side < 0.0:
		town.rotation.y = PI
	add_child(town)
	_build_town(town)

func _build_town(root: Node3D) -> void:
	# Ground slab (snow) with drifts.
	_box(root, Vector3(14.0, GROUND_TOP * 0.5, 0.0), Vector3(62.0, GROUND_TOP, SLAB_HALF_Z * 2.0), _snow())
	for i in int(8.0 + 22.0 * acc):
		var h: float = 0.25 + 0.6 * acc * _rr(0.5, 1.1)
		_blob(root, Vector3(_rr(-15.0, 16.0), GROUND_TOP, _rr(-26.0, 26.0)), Vector3(_rr(1.5, 3.8), h, _rr(1.2, 3.0)), _snow())
	_build_road(root)
	_build_well(root, Vector3(0.0, GROUND_TOP, 0.0))
	_build_gate(root)
	_build_cabins(root)
	_build_cart(root, Vector3(6.6, GROUND_TOP, 10.5), 0.35)
	_build_fences(root)
	_build_trees(root)
	_build_river(root)

# ---------------------------------------------------------------- road and square

func _build_road(root: Node3D) -> void:
	var z: float = -27.0
	while z < 27.0:
		var p0 := Vector3(_road_x(z), GROUND_TOP + 0.03, z)
		var p1 := Vector3(_road_x(z + 3.0), GROUND_TOP + 0.03, z + 3.0)
		var d := p1 - p0
		_box(root, (p0 + p1) * 0.5, Vector3(4.2, 0.06, d.length() + 0.4), _road(), Vector3(0.0, atan2(d.x, d.z), 0.0))
		# Packed-snow patches and ruts on the road.
		if rng.randf() < 0.6:
			_box(root, Vector3(_road_x(z) + _rr(-1.4, 1.4), GROUND_TOP + 0.065, z + _rr(0.0, 3.0)), Vector3(_rr(0.8, 1.8), 0.02 + 0.03 * acc, _rr(1.0, 2.4)), _snow(), Vector3(0.0, _rr(-0.3, 0.3), 0.0))
		z += 3.0
	var sq := _cyl(root, Vector3(0.0, GROUND_TOP + 0.04, 0.0), 6.5, 6.5, 0.08, _road())
	sq.name = "TownSquare"
	for i in int(2.0 + 5.0 * acc):
		var ang: float = _rr(0.0, TAU)
		var rad: float = _rr(2.5, 6.0)
		_blob(root, Vector3(cos(ang) * rad, GROUND_TOP + 0.05, sin(ang) * rad), Vector3(_rr(1.0, 2.0), 0.1 + 0.2 * acc, _rr(0.8, 1.6)), _snow())

# ---------------------------------------------------------------- well

func _build_well(root: Node3D, pos: Vector3) -> void:
	var w := Node3D.new()
	w.name = "CoveredWell"
	w.position = pos
	root.add_child(w)
	_cyl(w, Vector3(0.0, 0.35, 0.0), 0.95, 1.0, 0.7, _stone())
	_cyl(w, Vector3(0.0, 0.71, 0.0), 0.62, 0.62, 0.02, _void())
	_blob(w, Vector3(0.0, 0.7, 0.0), Vector3(2.1, 0.18 + 0.25 * acc, 2.1), _snow())
	for sx in [-1.0, 1.0]:
		var sxf: float = sx
		_box(w, Vector3(sxf * 0.8, 1.5, 0.0), Vector3(0.16, 1.6, 0.16), _timber_old(), Vector3(0.0, 0.0, sxf * _rr(0.0, 0.07)))
	_cyl(w, Vector3(0.0, 1.55, 0.0), 0.07, 0.07, 1.7, _timber(), Vector3(0.0, 0.0, PI * 0.5))
	_cyl(w, Vector3(0.2, 1.1, 0.0), 0.015, 0.015, 0.9, _m("rope", Color(0.35, 0.3, 0.22)))
	_cyl(w, Vector3(0.2, 0.62, 0.0), 0.14, 0.11, 0.2, _timber())
	var broken: int = rng.randi_range(0, 1)
	for k in 2:
		var sd: float = 1.0 if k == 0 else -1.0
		var tilt: float = 0.62
		var drop: float = 0.0
		if k == broken:
			tilt = 0.95
			drop = 0.25
		var sl := Node3D.new()
		sl.position = Vector3(sd * 0.48, 2.55 - drop, 0.0)
		sl.rotation.z = -sd * tilt
		w.add_child(sl)
		_box(sl, Vector3.ZERO, Vector3(1.3, 0.1, 2.2), _shingle(), Vector3.ZERO, true)
		_box(sl, Vector3(0.0, 0.07 + 0.06 * acc, 0.0), Vector3(1.2, 0.04 + 0.14 * acc, 2.1), _snow())
	for i in 4:
		_cyl(w, Vector3(_rr(-0.6, 0.6), 2.1, _rr(-0.9, 0.9)), 0.04, 0.0, _rr(0.3, 0.7), _icicle())

# ---------------------------------------------------------------- gate arch

func _build_gate(root: Node3D) -> void:
	var tz: float = -23.0
	var g := Node3D.new()
	g.name = "GateArch"
	g.position = Vector3(_road_x(tz), GROUND_TOP, tz)
	g.rotation.y = atan2(3.0 * 0.17 * cos(tz * 0.17), 1.0)
	root.add_child(g)
	for sx in [-1.0, 1.0]:
		var sxf: float = sx
		var lean: float = _rr(-0.03, 0.03)
		if sxf > 0.0 and rng.randf() < 0.5:
			lean = 0.09
		_box(g, Vector3(sxf * 2.6, 2.1, 0.0), Vector3(0.38, 4.2, 0.38), _timber_old(), Vector3(0.0, 0.0, lean), true)
		_blob(g, Vector3(sxf * 2.6, 0.05, 0.0), Vector3(1.6, 0.3 + 0.4 * acc, 1.6), _snow())
	_box(g, Vector3(0.0, 4.1, 0.0), Vector3(6.0, 0.4, 0.4), _timber(), Vector3(0.0, 0.0, 0.03), true)
	_box(g, Vector3(0.0, 3.5, 0.0), Vector3(5.2, 0.22, 0.25), _timber_old(), Vector3(0.0, 0.0, -0.04))
	_box(g, Vector3(0.0, 4.35 + 0.05 * acc, 0.0), Vector3(6.1, 0.1 + 0.3 * acc, 0.5), _snow())
	for sd in [-1.0, 1.0]:
		var sdf: float = sd
		var sl := Node3D.new()
		sl.position = Vector3(0.0, 4.75, sdf * 0.28)
		sl.rotation.x = sdf * 0.7
		g.add_child(sl)
		_box(sl, Vector3.ZERO, Vector3(6.4, 0.1, 0.9), _shingle())
		_box(sl, Vector3(0.0, 0.06 + 0.08 * acc, 0.0), Vector3(6.3, 0.05 + 0.15 * acc, 0.8), _snow())
	# Hanging sign dangling from one chain.
	var sign_pivot := Node3D.new()
	sign_pivot.position = Vector3(-1.2, 3.4, 0.0)
	sign_pivot.rotation.z = 0.5
	g.add_child(sign_pivot)
	_box(sign_pivot, Vector3(0.0, -0.45, 0.0), Vector3(1.3, 0.55, 0.06), _timber_old())
	for i in 7:
		_cyl(g, Vector3(_rr(-2.6, 2.6), 3.8, 0.0), 0.05, 0.0, _rr(0.3, 0.9), _icicle())

# ---------------------------------------------------------------- cabins

func _build_cabins(root: Node3D) -> void:
	# Track-side (west) cabins face +x toward the road, far-side (east) cabins face -x.
	_cabin(root, Vector3(-9.5, 0.0, -14.0), PI * 0.5 + 0.15, 6.0, 4.6, 2.8, 2.0, true)
	_cabin(root, Vector3(-10.5, 0.0, -3.0), PI * 0.5 - 0.1, 6.5, 5.0, 3.0, 2.2, false)
	_cabin(root, Vector3(-9.0, 0.0, 8.0), PI * 0.5 + 0.25, 5.5, 4.4, 2.7, 1.9, true)
	_cabin(root, Vector3(-10.5, 0.0, 19.0), PI * 0.5, 6.0, 4.8, 2.8, 2.0, false)
	_cabin(root, Vector3(9.5, 0.0, -15.0), -PI * 0.5 - 0.2, 6.2, 4.6, 2.9, 2.1, false)
	_cabin(root, Vector3(11.5, 0.0, -5.5), -PI * 0.5 + 0.1, 7.0, 5.0, 3.0, 2.3, true)
	_cabin(root, Vector3(11.0, 0.0, 2.5), -PI * 0.5, 5.4, 4.2, 2.7, 1.9, false)
	_cabin(root, Vector3(10.5, 0.0, 19.5), -PI * 0.5 - 0.15, 6.0, 4.6, 2.8, 2.0, true)

func _cabin(root: Node3D, pos: Vector3, yaw: float, w: float, d: float, h: float, rh: float, thatch: bool) -> void:
	var c := Node3D.new()
	c.name = "Cabin"
	c.position = pos + Vector3(0.0, GROUND_TOP, 0.0)
	c.rotation.y = yaw
	root.add_child(c)
	_box(c, Vector3(0.0, h * 0.5, 0.0), Vector3(w, h, d), _timber(), Vector3.ZERO, true)
	for i in 5: # log courses
		_box(c, Vector3(0.0, 0.25 + float(i) * h / 5.0, 0.0), Vector3(w + 0.12, 0.07, d + 0.12), _timber_old())
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var cxf: float = cx
			var czf: float = cz
			_box(c, Vector3(cxf * w * 0.5, h * 0.5, czf * d * 0.5), Vector3(0.26, h, 0.26), _timber_old())
	# Door, sometimes hanging open.
	var dx: float = w * 0.2
	_box(c, Vector3(dx, 1.0, d * 0.5 + 0.02), Vector3(1.0, 2.0, 0.08), _void())
	for fx in [-0.55, 0.55]:
		var fxf: float = fx
		_box(c, Vector3(dx + fxf, 1.05, d * 0.5 + 0.05), Vector3(0.12, 2.1, 0.12), _timber_old())
	if rng.randf() < 0.55:
		var hinge := Node3D.new()
		hinge.position = Vector3(dx - 0.5, 1.0, d * 0.5 + 0.06)
		hinge.rotation.y = _rr(0.6, 1.3)
		c.add_child(hinge)
		_box(hinge, Vector3(0.47, 0.0, 0.0), Vector3(0.94, 1.9, 0.06), _timber_old())
	_blob(c, Vector3(dx, 0.05, d * 0.5 + 0.6), Vector3(1.8, 0.25 + 0.5 * acc, 1.1), _snow())
	# Windows: front, both sides.
	_window(c, Vector3(-w * 0.27, h * 0.58, d * 0.5 + 0.03), false)
	_window(c, Vector3(w * 0.5 + 0.03, h * 0.58, 0.0), true)
	_window(c, Vector3(-w * 0.5 - 0.03, h * 0.58, 0.0), true)
	# Gable ends.
	_prism(c, Vector3(0.0, h + rh * 0.5, 0.0), Vector3(d, rh, w - 0.1), _timber_old(), Vector3(0.0, PI * 0.5, 0.0))
	var collapse_side: int = rng.randi_range(0, 3) # 0/1 = that slope has sagged, 2/3 = both intact
	_roof_slope(c, 1.0, w, d, h, rh, thatch, collapse_side == 0)
	_roof_slope(c, -1.0, w, d, h, rh, thatch, collapse_side == 1)
	# Crooked chimney.
	var ch := _box(c, Vector3(w * 0.25, h + rh + 0.15, -d * 0.12), Vector3(0.6, 1.7, 0.6), _stone(), Vector3(0.0, 0.0, _rr(-0.15, 0.15)), true)
	_box(ch, Vector3(0.0, 0.9, 0.0), Vector3(0.7, 0.1 + 0.2 * acc, 0.7), _snow())
	# Drifts piled against the walls.
	for i in int(2.0 + 4.0 * acc):
		var onx: bool = rng.randf() < 0.5
		var spot := Vector3(_rr(-w * 0.5, w * 0.5), 0.05, (d * 0.5 + 0.3) * (1.0 if rng.randf() < 0.5 else -1.0))
		if onx:
			spot = Vector3((w * 0.5 + 0.3) * (1.0 if rng.randf() < 0.5 else -1.0), 0.05, _rr(-d * 0.5, d * 0.5))
		_blob(c, spot, Vector3(_rr(1.4, 2.6), 0.3 + 0.6 * acc, _rr(1.0, 1.8)), _snow())

func _window(c: Node3D, pos: Vector3, side: bool) -> void:
	var sz := Vector3(0.9, 0.85, 0.08)
	if side:
		sz = Vector3(0.08, 0.85, 0.9)
	_box(c, pos, sz, _void())
	var sill_sz := Vector3(1.1, 0.05 + 0.1 * acc, 0.25)
	if side:
		sill_sz = Vector3(0.25, 0.05 + 0.1 * acc, 1.1)
	_box(c, pos + Vector3(0.0, -0.45, 0.0), sill_sz, _snow())
	var r: float = rng.randf()
	if r < 0.55: # boarded up
		for i in 3:
			if side:
				_box(c, pos + Vector3(0.05 * signf(pos.x), (float(i) - 1.0) * 0.26, 0.0), Vector3(0.06, 0.13, 1.15), _timber_old(), Vector3(_rr(-0.35, 0.35), 0.0, 0.0))
			else:
				_box(c, pos + Vector3(0.0, (float(i) - 1.0) * 0.26, 0.05), Vector3(1.15, 0.13, 0.06), _timber_old(), Vector3(0.0, 0.0, _rr(-0.35, 0.35)))
	elif r < 0.8: # shutter hanging off one hinge
		if side:
			_box(c, pos + Vector3(0.05 * signf(pos.x), 0.0, 0.45), Vector3(0.05, 0.85, 0.45), _timber_old(), Vector3(0.9, 0.0, 0.0))
		else:
			_box(c, pos + Vector3(0.45, 0.0, 0.05), Vector3(0.45, 0.85, 0.05), _timber_old(), Vector3(0.0, 0.0, 0.9))
	# else: bare broken window

func _roof_slope(c: Node3D, sd: float, w: float, d: float, h: float, rh: float, thatch: bool, collapse: bool) -> void:
	var a: float = atan2(rh, d * 0.5)
	var slen: float = sqrt(pow(d * 0.5, 2.0) + rh * rh) + 0.55
	var sl := Node3D.new()
	sl.position = Vector3(0.0, h + rh * 0.5 + 0.05, sd * d * 0.25)
	sl.rotation.x = sd * a
	if collapse:
		sl.rotation.x += sd * 0.22
		sl.position.y -= 0.45
		sl.rotation.z = _rr(-0.08, 0.08)
	c.add_child(sl)
	var rm: StandardMaterial3D = _thatch() if thatch else _shingle()
	_box(sl, Vector3.ZERO, Vector3(w + 0.6, 0.25, slen), rm, Vector3.ZERO, true)
	var st: float = 0.08 + 0.5 * acc * _rr(0.7, 1.1)
	_box(sl, Vector3(0.0, 0.125 + st * 0.5, 0.0), Vector3(w + 0.5, st, slen * 0.94), _snow())
	var top: float = 0.125 + st
	for i in rng.randi_range(1, 2): # holes with broken rafters
		var hx: float = _rr(-w * 0.3, w * 0.3)
		var hz: float = _rr(-slen * 0.25, slen * 0.25)
		_box(sl, Vector3(hx, top + 0.015, hz), Vector3(_rr(0.6, 1.2), 0.05, _rr(0.5, 0.9)), _void(), Vector3(0.0, _rr(-0.4, 0.4), 0.0))
		_box(sl, Vector3(hx, top + 0.12, hz), Vector3(0.1, 0.1, 1.3), _timber_old(), Vector3(_rr(-0.5, 0.5), _rr(-0.6, 0.6), 0.0))
	for i in 3: # missing planks
		_box(sl, Vector3(_rr(-w * 0.45, w * 0.45), top + 0.012, _rr(-slen * 0.3, slen * 0.3)), Vector3(0.12, 0.03, _rr(0.8, 1.6)), _void())
	# Icicles along the lower eave.
	var ze: float = sd * (d * 0.25 + slen * 0.5 * cos(a))
	var ye: float = h + rh * 0.5 + 0.05 - slen * 0.5 * sin(a) - (0.45 if collapse else 0.0)
	for i in int(4.0 + 5.0 * rng.randf()):
		var ilen: float = _rr(0.3, 0.95)
		_cyl(c, Vector3(_rr(-w * 0.5, w * 0.5), ye - ilen * 0.5 - 0.02, ze), 0.05, 0.0, ilen, _icicle())

# ---------------------------------------------------------------- covered wagon

func _build_cart(root: Node3D, pos: Vector3, yaw: float) -> void:
	var c := Node3D.new()
	c.name = "CoveredWagon"
	c.position = pos
	c.rotation.y = yaw
	root.add_child(c)
	_box(c, Vector3(0.0, 0.85, 0.0), Vector3(1.7, 0.14, 3.4), _timber(), Vector3.ZERO, true)
	for sx in [-1.0, 1.0]:
		var sxf: float = sx
		_box(c, Vector3(sxf * 0.85, 1.1, 0.0), Vector3(0.08, 0.4, 3.4), _timber_old())
		for wz in [-1.0, 1.0]:
			var wzf: float = wz
			if sxf > 0.0 and wzf > 0.0:
				continue # this wheel is broken off and lying in the snow
			_cyl(c, Vector3(sxf * 0.95, 0.55, wzf * 1.0), 0.55, 0.55, 0.1, _timber(), Vector3(0.0, 0.0, PI * 0.5))
	_cyl(c, Vector3(1.9, 0.14, 1.3), 0.55, 0.55, 0.1, _timber(), Vector3(0.0, 0.0, 0.1))
	_prism(c, Vector3(0.0, 1.95, 0.0), Vector3(1.9, 1.2, 3.0), _canvas(), Vector3(0.0, 0.0, 0.05))
	_prism(c, Vector3(0.0, 2.3, 0.0), Vector3(1.05, 0.5 + 0.1 * acc, 3.1), _snow(), Vector3(0.0, 0.0, 0.05))
	_box(c, Vector3(0.0, 1.5, 1.52), Vector3(1.2, 0.9, 0.05), _void())
	for i in 3: # drawbar and crates
		_box(c, Vector3(0.0, 0.7, 2.6), Vector3(0.12, 0.12, 2.0), _timber_old(), Vector3(_rr(0.0, 0.15), 0.0, 0.0))
	_box(c, Vector3(-2.0, 0.35, 0.6), Vector3(0.8, 0.7, 0.8), _timber_old(), Vector3(0.0, 0.4, 0.0))
	_box(c, Vector3(-2.0, 0.78, 0.6), Vector3(0.9, 0.08 + 0.15 * acc, 0.9), _snow(), Vector3(0.0, 0.4, 0.0))
	_cyl(c, Vector3(-2.2, 0.45, -0.7), 0.4, 0.4, 0.9, _timber())
	_cyl(c, Vector3(-2.2, 0.92, -0.7), 0.36, 0.36, 0.06 + 0.2 * acc, _snow())
	_blob(c, Vector3(0.0, 0.1, 0.0), Vector3(3.2, 0.3 + 0.4 * acc, 4.4), _snow())

# ---------------------------------------------------------------- fences

func _build_fences(root: Node3D) -> void:
	_fence(root, Vector3(-15.5, 0.0, -25.0), Vector3(-15.5, 0.0, 25.0), false)
	_fence(root, Vector3(15.5, 0.0, -25.0), Vector3(15.5, 0.0, 25.0), false)
	_fence(root, Vector3(-15.5, 0.0, -25.0), Vector3(15.5, 0.0, -25.0), true)
	_fence(root, Vector3(-15.5, 0.0, 25.0), Vector3(15.5, 0.0, 25.0), true)

func _fence(root: Node3D, a: Vector3, b: Vector3, gap_road: bool) -> void:
	var total: float = a.distance_to(b)
	var n: int = maxi(1, int(total / 2.2))
	var dir: Vector3 = (b - a).normalized()
	var seg: float = total / float(n)
	var yaw: float = atan2(dir.x, dir.z)
	for i in n + 1:
		var p: Vector3 = a + dir * seg * float(i)
		if gap_road and absf(p.x - _road_x(p.z)) < 4.0:
			continue
		var ph: float = 1.3
		var lean: float = _rr(-0.12, 0.12)
		var roll: float = rng.randf()
		if roll < 0.12:
			ph = _rr(0.5, 0.8) # snapped post
		elif roll < 0.3:
			lean = _rr(0.3, 0.45) * (1.0 if rng.randf() < 0.5 else -1.0)
		_box(root, Vector3(p.x, GROUND_TOP + ph * 0.5, p.z), Vector3(0.16, ph, 0.16), _timber_old(), Vector3(0.0, yaw, lean))
		if acc > 0.2:
			_box(root, Vector3(p.x, GROUND_TOP + ph + 0.03, p.z), Vector3(0.24, 0.05 + 0.12 * acc, 0.24), _snow())
	for i in n:
		var mid: Vector3 = a + dir * seg * (float(i) + 0.5)
		if gap_road and absf(mid.x - _road_x(mid.z)) < 4.0:
			continue
		for ry in [0.55, 0.98]:
			var ryf: float = ry
			var r: float = rng.randf()
			if r < 0.18:
				continue # missing rail
			if r < 0.3: # fallen rail
				_box(root, Vector3(mid.x + _rr(-0.4, 0.4), GROUND_TOP + 0.1, mid.z + _rr(-0.4, 0.4)), Vector3(0.08, 0.1, seg), _timber_old(), Vector3(0.0, yaw + _rr(-0.6, 0.6), 0.0))
			else:
				_box(root, Vector3(mid.x, GROUND_TOP + ryf, mid.z), Vector3(0.08, 0.1, seg + 0.05), _timber_old(), Vector3(_rr(-0.06, 0.06), yaw, 0.0))

# ---------------------------------------------------------------- trees

func _build_trees(root: Node3D) -> void:
	var spots: Array[Vector2] = [
		Vector2(-14.0, -20.0), Vector2(-13.0, 12.0), Vector2(14.0, -18.0), Vector2(15.0, 8.0),
		Vector2(13.0, 23.0), Vector2(-5.0, 22.5), Vector2(5.0, -23.0), Vector2(-14.0, 3.0), Vector2(17.5, -4.0),
	]
	for sp in spots:
		_tree(root, Vector3(sp.x, GROUND_TOP, sp.y), _rr(4.0, 6.5))

func _tree(root: Node3D, pos: Vector3, hgt: float) -> void:
	var t := Node3D.new()
	t.name = "BareTree"
	t.position = pos
	root.add_child(t)
	_cyl(t, Vector3(0.0, hgt * 0.5, 0.0), 0.09, 0.24, hgt, _m("trunk", Color(0.2, 0.15, 0.12)))
	_blob(t, Vector3(0.0, 0.05, 0.0), Vector3(2.2, 0.25 + 0.4 * acc, 2.2), _snow())
	for i in rng.randi_range(5, 7):
		var piv := Node3D.new()
		piv.position = Vector3(0.0, _rr(hgt * 0.4, hgt * 0.95), 0.0)
		piv.rotation = Vector3(0.0, _rr(0.0, TAU), _rr(0.6, 1.2))
		t.add_child(piv)
		var bl: float = _rr(1.2, 2.5)
		_cyl(piv, Vector3(0.0, bl * 0.5, 0.0), 0.02, 0.06, bl, _m("trunk", Color(0.2, 0.15, 0.12)))
		if acc > 0.25 and rng.randf() < 0.7:
			_cyl(piv, Vector3(0.0, bl * 0.45, 0.04), 0.045 + 0.03 * acc, 0.07 + 0.04 * acc, bl * 0.8, _snow())

# ---------------------------------------------------------------- frozen river

func _build_river(root: Node3D) -> void:
	var z: float = -SLAB_HALF_Z
	while z < SLAB_HALF_Z:
		var x0: float = 21.0 + 3.0 * sin(z * 0.12 + 1.0)
		var x1: float = 21.0 + 3.0 * sin((z + 6.0) * 0.12 + 1.0)
		var d := Vector3(x1 - x0, 0.0, 6.0)
		_box(root, Vector3((x0 + x1) * 0.5, GROUND_TOP + 0.015, z + 3.0), Vector3(6.5, 0.03, d.length() + 0.5), _ice(), Vector3(0.0, atan2(d.x, d.z), 0.0))
		# Snowy banks and cracks in the ice.
		_blob(root, Vector3((x0 + x1) * 0.5 - 3.6, GROUND_TOP, z + 3.0), Vector3(1.8, 0.2 + 0.3 * acc, 6.5), _snow())
		_blob(root, Vector3((x0 + x1) * 0.5 + 3.6, GROUND_TOP, z + 3.0), Vector3(1.8, 0.2 + 0.3 * acc, 6.5), _snow())
		if rng.randf() < 0.7:
			_box(root, Vector3((x0 + x1) * 0.5 + _rr(-2.0, 2.0), GROUND_TOP + 0.035, z + _rr(0.0, 6.0)), Vector3(0.05, 0.01, _rr(1.5, 3.5)), _m("crack", Color(0.3, 0.5, 0.62), 0.3), Vector3(0.0, _rr(-1.0, 1.0), 0.0))
		z += 6.0
