extends RefCounted
## Map data of ONE car (read-only view of the car's collision geometry + the player's explored mask).
##  - bounds: projected 2D rectangle the map covers (top-down "xz", or side views "zy" / "xy").
##  - entries: static collision shapes / CSG meshes found in the car, prepared once (world-space hull or faces).
##  - layers: one per floor ("multi floor" cars); each holds a floor image, a wall/prop image (both painted from the
##    entries, a few milliseconds per frame) and the explored mask (soft circles stamped around the player).
## Nothing here touches the car: it only reads nodes.

const MAX_FACES := 600000

var scene_key: String = ""
var car_name: String = ""
var proj: String = "xz"
var side_view: bool = false
var multi_floor: bool = false
var floor_height: float = 4.0
var floor_down: float = 2.5
var floor_up: float = 1.0
var solid_bottom_max: float = 1.7
var huge_entry_m: float = 400.0
var geo_resolution: int = 512
var mask_resolution: int = 256
var padding_m: float = 4.0
var reveal_radius_m: float = 14.0
var reveal_softness: float = 0.35

var ready: bool = false
var bounds: Rect2 = Rect2(-20, -20, 40, 40)
var geo_size: Vector2i = Vector2i(512, 512)
var mask_size: Vector2i = Vector2i(256, 256)
var entries: Array = []
var layers: Dictionary = {}
var scanned_shape_ids: Dictionary = {}
var grounded_y: float = 0.0
var no_geometry: bool = false

var _stamp: Image
var _stamp_radius_px: int = -1

# ------------------------------------------------------------------ projection

func project(p: Vector3) -> Vector2:
	match proj:
		"zy":
			return Vector2(p.z, -p.y)
		"xy":
			return Vector2(p.x, -p.y)
	return Vector2(p.x, p.z)

func project_dir(d: Vector3) -> Vector2:
	return project(d) if proj == "xz" else project(d)

func to_uv(p: Vector3) -> Vector2:
	var q := project(p)
	return Vector2((q.x - bounds.position.x) / maxf(bounds.size.x, 0.001), (q.y - bounds.position.y) / maxf(bounds.size.y, 0.001))

func px_per_m_geo() -> float:
	return float(geo_size.x) / maxf(bounds.size.x, 0.001)

func px_per_m_mask() -> float:
	return float(mask_size.x) / maxf(bounds.size.x, 0.001)

# ------------------------------------------------------------------ scanning the car

## Reads the car's static collision (and CSG) once. `scene` is the car root. Returns false if it has nothing to map.
func scan(scene: Node, player: Node3D, override_rect: Rect2 = Rect2(), include_meshes: bool = false) -> void:
	entries.clear()
	scanned_shape_ids.clear()
	for n in scene.find_children("*", "CollisionShape3D", true, false):
		add_shape_node(n as CollisionShape3D)
	for n in scene.find_children("*", "CSGShape3D", true, false):
		var c := n as CSGShape3D
		if c.get_parent() is CSGShape3D or not c.use_collision or not c.is_inside_tree():
			continue
		var meshes := c.get_meshes()
		var i := 0
		while i + 1 < meshes.size():
			var xf: Transform3D = meshes[i]
			var m: Mesh = meshes[i + 1]
			i += 2
			if m == null:
				continue
			var faces := (c.global_transform * xf) * m.get_faces()
			_add_faces_entry(faces, (c.global_transform * xf) * m.get_aabb())
	if entries.size() < 3 or include_meshes: # (almost) no collision found, or the car asks for it: use the visible meshes too
		for n in scene.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.mesh == null or not mi.is_visible_in_tree() or mi.get_parent() is CharacterBody3D:
				continue
			if mi.get_aabb().get_longest_axis_size() > huge_entry_m:
				continue
			var mf := mi.mesh.get_faces()
			if mf.size() > 60000:
				continue
			_add_faces_entry(mi.global_transform * mf, mi.global_transform * mi.mesh.get_aabb())
	_compute_bounds(player, override_rect)
	ready = true

func add_shape_node(cs: CollisionShape3D) -> void:
	if cs == null or cs.disabled or cs.shape == null or not cs.is_inside_tree():
		return
	var id := cs.get_instance_id()
	if scanned_shape_ids.has(id):
		return
	var parent := cs.get_parent()
	if not (parent is StaticBody3D or parent is AnimatableBody3D):
		return
	if (parent as CollisionObject3D).collision_layer == 0:
		return
	scanned_shape_ids[id] = true
	var sh := cs.shape
	var xf := cs.global_transform
	var pts := PackedVector3Array()
	if sh is BoxShape3D:
		var h: Vector3 = (sh as BoxShape3D).size * 0.5
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					pts.append(xf * Vector3(h.x * sx, h.y * sy, h.z * sz))
	elif sh is CylinderShape3D or sh is CapsuleShape3D:
		var r: float = sh.get("radius")
		var hh: float = float(sh.get("height")) * 0.5
		for i in 12:
			var a := TAU * float(i) / 12.0
			var ring := Vector3(cos(a) * r, 0.0, sin(a) * r)
			pts.append(xf * (ring + Vector3(0, hh, 0)))
			pts.append(xf * (ring - Vector3(0, hh, 0)))
	elif sh is SphereShape3D:
		var r2: float = (sh as SphereShape3D).radius
		for i in 12:
			var a2 := TAU * float(i) / 12.0
			pts.append(xf * Vector3(cos(a2) * r2, 0.0, sin(a2) * r2))
		pts.append(xf * Vector3(0, r2, 0))
		pts.append(xf * Vector3(0, -r2, 0))
	elif sh is ConvexPolygonShape3D:
		pts = xf * (sh as ConvexPolygonShape3D).points
	elif sh is ConcavePolygonShape3D:
		var cp := sh as ConcavePolygonShape3D
		var fc := cp.get_faces()
		if fc.size() > MAX_FACES * 3:
			return
		_add_faces_entry(xf * fc, xf * cp.get_debug_mesh().get_aabb())
		return
	else:
		return
	_add_hull_entry(pts)

func _add_hull_entry(pts: PackedVector3Array) -> void:
	if pts.size() < 3:
		return
	var top := -INF
	var bottom := INF
	var p2 := PackedVector2Array()
	for p in pts:
		top = maxf(top, p.y)
		bottom = minf(bottom, p.y)
		p2.append(project(p))
	var hull := Geometry2D.convex_hull(p2)
	if hull.size() < 3:
		# a flat sliver (a side view of a wall, say): keep it as a thin polygon around its points
		hull = p2
	var r := Rect2(hull[0], Vector2.ZERO)
	for q in hull:
		r = r.expand(q)
	entries.append({"hull": hull, "top": top, "bottom": bottom, "rect": r})

func _add_faces_entry(faces: PackedVector3Array, world_aabb: AABB) -> void:
	if faces.size() < 3 or faces.size() > MAX_FACES * 3:
		return
	var corners := [world_aabb.position, world_aabb.end]
	var r := Rect2(project(corners[0]), Vector2.ZERO).expand(project(corners[1]))
	r = r.expand(project(Vector3(world_aabb.position.x, world_aabb.end.y, world_aabb.position.z)))
	r = r.expand(project(Vector3(world_aabb.end.x, world_aabb.position.y, world_aabb.end.z)))
	entries.append({"faces": faces, "top": world_aabb.end.y, "bottom": world_aabb.position.y, "rect": r})

func _compute_bounds(player: Node3D, override_rect: Rect2) -> void:
	var have := false
	var r := Rect2()
	if override_rect.size.x > 0.0 and override_rect.size.y > 0.0:
		r = override_rect
		have = true
	else:
		for e in entries:
			var er: Rect2 = e["rect"]
			if maxf(er.size.x, er.size.y) > huge_entry_m:
				continue
			if not have:
				r = er
				have = true
			else:
				r = r.merge(er)
	no_geometry = not have
	if not have:
		var pp := project(player.global_position) if player != null else Vector2.ZERO
		r = Rect2(pp - Vector2(60, 60), Vector2(120, 120))
	r = r.grow(padding_m)
	if r.size.x < 8.0:
		r = r.grow_individual((8.0 - r.size.x) * 0.5, 0, (8.0 - r.size.x) * 0.5, 0)
	if r.size.y < 8.0:
		r = r.grow_individual(0, (8.0 - r.size.y) * 0.5, 0, (8.0 - r.size.y) * 0.5)
	bounds = r
	var longest := maxf(r.size.x, r.size.y)
	geo_size = Vector2i(maxi(8, int(round(geo_resolution * r.size.x / longest))), maxi(8, int(round(geo_resolution * r.size.y / longest))))
	mask_size = Vector2i(maxi(8, int(round(mask_resolution * r.size.x / longest))), maxi(8, int(round(mask_resolution * r.size.y / longest))))

# ------------------------------------------------------------------ layers

func layer_id_for(y: float) -> int:
	return int(round(y / floor_height)) if multi_floor else 0

func ensure_layer(id: int, ref_y: float) -> Dictionary:
	if layers.has(id):
		return layers[id]
	var l := {
		"id": id, "ref_y": ref_y, "cursor": 0, "tri": 0, "painted": false, "done": false,
		"geo_dirty": true, "mask_dirty": true,
		"floor_img": Image.create(geo_size.x, geo_size.y, false, Image.FORMAT_L8),
		"solid_img": Image.create(geo_size.x, geo_size.y, false, Image.FORMAT_L8),
		"mask_img": Image.create(mask_size.x, mask_size.y, false, Image.FORMAT_RGBA8),
	}
	(l["floor_img"] as Image).fill(Color(0, 0, 0))
	(l["solid_img"] as Image).fill(Color(0, 0, 0))
	(l["mask_img"] as Image).fill(Color(1, 1, 1, 0))
	l["floor_tex"] = ImageTexture.create_from_image(l["floor_img"])
	l["solid_tex"] = ImageTexture.create_from_image(l["solid_img"])
	l["mask_tex"] = ImageTexture.create_from_image(l["mask_img"])
	layers[id] = l
	return l

func flush_textures(l: Dictionary, geo: bool = true) -> void:
	if geo and l["geo_dirty"]:
		(l["floor_tex"] as ImageTexture).update(l["floor_img"])
		(l["solid_tex"] as ImageTexture).update(l["solid_img"])
		l["geo_dirty"] = false
	if l["mask_dirty"]:
		(l["mask_tex"] as ImageTexture).update(l["mask_img"])
		l["mask_dirty"] = false

# ------------------------------------------------------------------ painting the geometry

## Paints queued entries into the layer for at most `budget_usec`. Returns true while work remains.
func raster(l: Dictionary, budget_usec: int) -> bool:
	var t0 := Time.get_ticks_usec()
	var ref_y: float = l["ref_y"]
	var changed := false
	while l["cursor"] < entries.size():
		var e: Dictionary = entries[l["cursor"]]
		if e.has("hull"):
			_raster_hull(l, e, ref_y)
			l["cursor"] += 1
			changed = true
		else:
			if _raster_faces(l, e, ref_y, t0, budget_usec):
				l["cursor"] += 1
				l["tri"] = 0
			changed = true
		if Time.get_ticks_usec() - t0 > budget_usec:
			break
	if changed:
		l["geo_dirty"] = true
	l["done"] = l["cursor"] >= entries.size()
	return not l["done"]

func _raster_hull(l: Dictionary, e: Dictionary, ref_y: float) -> void:
	var top: float = e["top"]
	var bottom: float = e["bottom"]
	var cls := 1
	if side_view:
		cls = 1
	elif top < ref_y - floor_down or bottom > ref_y + solid_bottom_max:
		return
	elif top > ref_y + floor_up:
		cls = 2
	_fill_poly(l, e["hull"], cls)

## Returns true when the whole entry was painted.
func _raster_faces(l: Dictionary, e: Dictionary, ref_y: float, t0: int, budget: int) -> bool:
	var faces: PackedVector3Array = e["faces"]
	var i: int = l["tri"]
	var n := faces.size()
	var poly := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	while i + 2 < n:
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		i += 3
		var miny := minf(a.y, minf(b.y, c.y))
		var maxy := maxf(a.y, maxf(b.y, c.y))
		var cls := 0
		if side_view:
			cls = 1
		else:
			var nrm := (b - a).cross(c - a)
			var len := nrm.length()
			if len < 0.00001:
				continue
			var ny := absf(nrm.y) / len
			if ny > 0.6:
				var y := (a.y + b.y + c.y) / 3.0
				if y >= ref_y - floor_down and y <= ref_y + floor_up:
					cls = 1
				elif y > ref_y + floor_up and y < ref_y + solid_bottom_max:
					cls = 2
			elif maxy > ref_y + 0.4 and miny < ref_y + solid_bottom_max:
				cls = 2
		if cls != 0:
			poly[0] = project(a)
			poly[1] = project(b)
			poly[2] = project(c)
			_fill_poly(l, poly, cls)
		if (i / 3) % 64 == 0 and Time.get_ticks_usec() - t0 > budget:
			l["tri"] = i
			return false
	return true

func _fill_poly(l: Dictionary, poly: PackedVector2Array, cls: int) -> void:
	var img: Image = l["floor_img"] if cls == 1 else l["solid_img"]
	var sx := float(geo_size.x) / bounds.size.x
	var sy := float(geo_size.y) / bounds.size.y
	var ymin := INF
	var ymax := -INF
	var pp := PackedVector2Array()
	for q in poly:
		var v := Vector2((q.x - bounds.position.x) * sx, (q.y - bounds.position.y) * sy)
		pp.append(v)
		ymin = minf(ymin, v.y)
		ymax = maxf(ymax, v.y)
	if ymax < 0.0 or ymin > float(geo_size.y) or pp.size() < 3:
		return
	var row0 := maxi(0, int(floor(ymin)))
	var row1 := mini(geo_size.y - 1, int(floor(ymax)))
	var n := pp.size()
	var white := Color(1, 1, 1)
	for row in range(row0, row1 + 1):
		var yc := clampf(float(row) + 0.5, ymin, ymax)
		var xmin := INF
		var xmax := -INF
		for k in n:
			var p0 := pp[k]
			var p1 := pp[(k + 1) % n]
			if (p0.y <= yc and p1.y > yc) or (p1.y <= yc and p0.y > yc):
				var x := p0.x + (yc - p0.y) / (p1.y - p0.y) * (p1.x - p0.x)
				xmin = minf(xmin, x)
				xmax = maxf(xmax, x)
			elif absf(p0.y - yc) < 0.0001 and absf(p1.y - yc) < 0.0001:
				xmin = minf(xmin, minf(p0.x, p1.x))
				xmax = maxf(xmax, maxf(p0.x, p1.x))
		if xmin > xmax: # thin sliver: use the vertex extent of this row band
			for k in n:
				xmin = minf(xmin, pp[k].x)
				xmax = maxf(xmax, pp[k].x)
		var x0 := maxi(0, int(floor(xmin)))
		var x1 := mini(geo_size.x - 1, int(floor(xmax)))
		if x1 >= x0:
			img.fill_rect(Rect2i(x0, row, x1 - x0 + 1, 1), white)
			l["painted"] = true if cls == 1 else l["painted"]

# ------------------------------------------------------------------ explored mask

func _make_stamp(radius_px: int) -> void:
	_stamp_radius_px = radius_px
	var size := radius_px * 2 + 1
	_stamp = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var soft := clampf(reveal_softness, 0.02, 1.0)
	for y in size:
		for x in size:
			var d := Vector2(x - radius_px, y - radius_px).length() / float(radius_px)
			var a := clampf((1.0 - d) / soft, 0.0, 1.0)
			_stamp.set_pixel(x, y, Color(1, 1, 1, a))

## Reveals the area around `world_pos` in the layer. Returns true if the mask changed.
func stamp(l: Dictionary, world_pos: Vector3) -> bool:
	var rpx := maxi(2, int(round(reveal_radius_m * px_per_m_mask())))
	if rpx != _stamp_radius_px or _stamp == null:
		_make_stamp(rpx)
	var q := project(world_pos)
	var px := Vector2i(int(round((q.x - bounds.position.x) / bounds.size.x * float(mask_size.x))), int(round((q.y - bounds.position.y) / bounds.size.y * float(mask_size.y))))
	(l["mask_img"] as Image).blend_rect(_stamp, Rect2i(0, 0, _stamp.get_width(), _stamp.get_height()), px - Vector2i(rpx, rpx))
	l["mask_dirty"] = true
	return true

## 0..1 explored value at a UV (0 outside the map).
func explored_at(l: Dictionary, uv: Vector2) -> float:
	if uv.x < 0.0 or uv.y < 0.0 or uv.x >= 1.0 or uv.y >= 1.0:
		return 0.0
	return (l["mask_img"] as Image).get_pixel(int(uv.x * mask_size.x), int(uv.y * mask_size.y)).a
