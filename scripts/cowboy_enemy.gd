extends "res://scripts/car_enemy_base.gd"
## Robotic Cowboy of the Rusted Ranger Division (western_car_1, the Deadwood Terminal / Saloon Car).
## A Mixamo-rigged robot: the Space Nomad skeleton (spaceman_combat.glb, its own mesh hidden) drives a body sculpted in code
## and hung on the bones: weathered cowboy hat over a bronze / gunmetal skull faceplate with glowing orange-red optics, red
## neck bandana, tattered brown duster over a segmented chest, piston limbs, a gunbelt lined with glowing cyan energy shells
## and armoured boots with spinning heel spur rotors. Armed with the Six-Shooter (the same model the player holds).
## Fight: runs to a firing spot, stops, takes aim (the optics flare brighter: the only cue), fires 1-3 dodgeable energy
## rounds, and after 6 rounds stands reloading. Getting hit staggers it for a moment. Cover blocks its bullets.
## The car pushes the tunables below BEFORE add_child (car_base._spawn_enemy).
## Also holds Geo, the small mesh batcher the Western Car uses for its own architecture.

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const WeaponModels := preload("res://scripts/weapon_archetype_models.gd")

const BODY_SCENE := "res://assets/spaceman_3d/spaceman_combat.glb"
const GUNSHOT_SOUND := "res://sounds/gunshots/pistol.ogg"
const CLIP_DIR := "res://animations/item_anims/"

enum { ST_IDLE, ST_MOVE, ST_AIM, ST_FIRE, ST_RELOAD, ST_STAGGER }

@export_group("Robotic Cowboy")
## Height in metres to the top of the skull (the hat adds a little more).
@export var cowboy_height: float = 2.0
@export var move_speed: float = 4.6
## Wakes up when the player comes this close (or when it is hit).
@export var sight_range: float = 34.0
## Distance it likes to shoot from, plus / minus range_spread.
@export var preferred_range: float = 13.0
@export var range_spread: float = 4.0
@export var move_time_min: float = 0.8
@export var move_time_max: float = 1.7
## Seconds a hit interrupts it for, and the least time between two staggers.
@export var stagger_time: float = 0.32
@export var stagger_gap: float = 1.2
@export var death_time: float = 1.7
@export_group("Six-Shooter")
## Damage of one round that hits the player.
@export var shot_damage: float = 8.0
## Aim time before the first round of a burst (optics flare up) and before each further round.
@export var aim_time: float = 0.6
@export var burst_aim_time: float = 0.32
@export var shot_recover_time: float = 0.42
@export var burst_min: int = 1
@export var burst_max: int = 3
@export var cylinder_rounds: int = 6
@export var reload_time: float = 2.6
@export var bullet_speed: float = 34.0
@export var bullet_range: float = 60.0
@export var bullet_hit_radius: float = 0.5
@export var aim_spread_deg: float = 1.6
## Size of the revolver in the hand (1 = the model's own metres on the rig).
@export var gun_scale: float = 0.6
@export var gunshot_volume_db: float = -7.0
@export_group("Look")
@export var eye_color: Color = Color(1.0, 0.3, 0.06)
@export var eye_energy: float = 3.5
@export var eye_aim_energy: float = 9.0
@export var shell_color: Color = Color(0.25, 0.95, 1.0)
@export var bronze_color: Color = Color(0.62, 0.42, 0.2)
@export var gunmetal_color: Color = Color(0.2, 0.215, 0.24)
@export var duster_color: Color = Color(0.33, 0.22, 0.13)
@export var hat_color: Color = Color(0.36, 0.26, 0.17)
@export var bandana_color: Color = Color(0.62, 0.07, 0.05)
## Forward tip of the hat in degrees (negative = pushed back, so the faceplate and optics show while the head dips to aim).
@export var hat_tilt_deg: float = -8.0
## Brim reach at the sides, in rig units (the head is about 0.1).
@export var hat_brim_radius: float = 0.185
@export var spur_spin_speed: float = 9.0

var _skel: Skeleton3D
var _model_xf: Transform3D = Transform3D.IDENTITY
var _anim: AnimationPlayer
var _u: float = 1.0
var _lo: float = 0.0
var _mats: Dictionary = {}
var _sockets: Dictionary = {}
var _eye_mat: StandardMaterial3D
var _gun: Node3D
var _gun_cyl: Node3D
var _spurs: Array[Node3D] = []
var _look_rng := RandomNumberGenerator.new()
## The long duster tails hang rigidly from the hips; the seated saloon patrons (saloon_patron.gd) switch them off.
var _coat_tails: bool = true
var _reload_t: float = 0.0
var _reload_round: int = -1

var _c_idle: StringName = &""
var _c_rest: StringName = &""
var _c_shoot: StringName = &""
var _c_reload: StringName = &""
var _c_run: StringName = &""
var _c_hit: StringName = &""
var _c_death: StringName = &""

var _state: int = ST_IDLE
var _st_t: float = 0.0
var _aim_len: float = 0.6
var _move_to: Vector3 = Vector3.ZERO
var _move_time: float = 1.0
var _rounds: int = 6
var _burst_left: int = 0
var _last_stagger: float = -10.0

static var _shot_stream: AudioStream
static var _shot_checked: bool = false
static var _flash_mesh: SphereMesh
static var _flash_mats: Dictionary = {}
var _flash: MeshInstance3D
var _flash_tw: Tween

## Loads the gunshot once (called when a cowboy is built, so the first shot of the room does not hitch on the file load).
static func _warm_shot() -> void:
	if not _shot_checked:
		_shot_checked = true
		if ResourceLoader.exists(GUNSHOT_SOUND):
			_shot_stream = load(GUNSHOT_SOUND) as AudioStream

# ================================================================= Geo: mesh batcher (also used by western_car_1.gd)

## Collects triangles per material key and commits one mesh per key. Every shape is given with its outward normals, and the
## winding is fixed from them, so nothing here depends on vertex order. `xf` is applied to everything added while it is set.
class Geo extends RefCounted:
	var xf: Transform3D = Transform3D.IDENTITY
	var _st: Dictionary = {}

	static func prof(a: Array, s: float = 1.0) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in range(0, a.size() - 1, 2):
			out.append(Vector2(float(a[i]), float(a[i + 1])) * s)
		return out

	func _tool(key: String) -> SurfaceTool:
		var s: SurfaceTool = _st.get(key)
		if s == null:
			s = SurfaceTool.new()
			s.begin(Mesh.PRIMITIVE_TRIANGLES)
			_st[key] = s
		return s

	func tri(key: String, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
		var s := _tool(key)
		var pa := xf * a
		var pb := xf * b
		var pc := xf * c
		var ma := (xf.basis * na).normalized()
		var mb := (xf.basis * nb).normalized()
		var mc := (xf.basis * nc).normalized()
		if (pc - pa).cross(pb - pa).dot(ma + mb + mc) < 0.0: # Godot front faces wind clockwise
			s.set_normal(ma)
			s.add_vertex(pa)
			s.set_normal(mc)
			s.add_vertex(pc)
			s.set_normal(mb)
			s.add_vertex(pb)
		else:
			s.set_normal(ma)
			s.add_vertex(pa)
			s.set_normal(mb)
			s.add_vertex(pb)
			s.set_normal(mc)
			s.add_vertex(pc)

	func quad(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
		tri(key, a, b, c, n, n, n)
		tri(key, a, c, d, n, n, n)

	func _face(key: String, o: Vector3, eu: Vector3, ev: Vector3, n: Vector3) -> void:
		quad(key, o - eu - ev, o + eu - ev, o + eu + ev, o - eu + ev, n)

	## Box of `size` centred on `c`, turned by `bs`.
	func box(key: String, c: Vector3, size: Vector3, bs: Basis = Basis.IDENTITY) -> void:
		var ax := bs.x * (size.x * 0.5)
		var ay := bs.y * (size.y * 0.5)
		var az := bs.z * (size.z * 0.5)
		_face(key, c + ax, ay, az, bs.x)
		_face(key, c - ax, ay, az, -bs.x)
		_face(key, c + ay, ax, az, bs.y)
		_face(key, c - ay, ax, az, -bs.y)
		_face(key, c + az, ax, ay, bs.z)
		_face(key, c - az, ax, ay, -bs.z)

	## Square bar from `a` to `b`: `w` wide, `h` thick along `up`.
	func beam(key: String, a: Vector3, b: Vector3, w: float, h: float, up: Vector3 = Vector3.UP) -> void:
		var d := b - a
		var ln := d.length()
		if ln < 0.0001:
			return
		var bx := d / ln
		var bz := bx.cross(up)
		if bz.length_squared() < 0.0001:
			bz = bx.cross(Vector3.RIGHT)
		bz = bz.normalized()
		var by := bz.cross(bx).normalized()
		box(key, (a + b) * 0.5, Vector3(ln, h, w), Basis(bx, by, bz))

	## Cylinder / cone from `a` to `b` (r1 < 0 = same radius both ends).
	func tube(key: String, a: Vector3, b: Vector3, r0: float, r1: float = -1.0, sides: int = 10, caps: bool = true) -> void:
		var rb := r0 if r1 < 0.0 else r1
		var d := b - a
		var ln := d.length()
		if ln < 0.00001:
			return
		var ay := d / ln
		var ax := ay.cross(Vector3.FORWARD)
		if ax.length_squared() < 0.0001:
			ax = ay.cross(Vector3.RIGHT)
		ax = ax.normalized()
		var az := ax.cross(ay)
		for i in sides:
			var t0 := TAU * float(i) / float(sides)
			var t1 := TAU * float(i + 1) / float(sides)
			var d0 := ax * cos(t0) + az * sin(t0)
			var d1 := ax * cos(t1) + az * sin(t1)
			tri(key, a + d0 * r0, b + d0 * rb, b + d1 * rb, d0, d0, d1)
			tri(key, a + d0 * r0, b + d1 * rb, a + d1 * r0, d0, d1, d1)
			if caps:
				if r0 > 0.0:
					tri(key, a, a + d1 * r0, a + d0 * r0, -ay, -ay, -ay)
				if rb > 0.0:
					tri(key, b, b + d0 * rb, b + d1 * rb, ay, ay, ay)

	## Surface of revolution around bs.y at `o`. `p` = (radius, height) pairs from the bottom up.
	func lathe(key: String, o: Vector3, p: PackedVector2Array, sides: int = 14, bs: Basis = Basis.IDENTITY) -> void:
		for k in p.size() - 1:
			var p0 := p[k]
			var p1 := p[k + 1]
			var sl := Vector2(p1.y - p0.y, p0.x - p1.x)
			if sl.length() < 0.0000001:
				continue
			sl = sl.normalized()
			for i in sides:
				var t0 := TAU * float(i) / float(sides)
				var t1 := TAU * float(i + 1) / float(sides)
				var d0 := bs.x * cos(t0) + bs.z * sin(t0)
				var d1 := bs.x * cos(t1) + bs.z * sin(t1)
				var n0 := d0 * sl.x + bs.y * sl.y
				var n1 := d1 * sl.x + bs.y * sl.y
				var a0 := o + d0 * p0.x + bs.y * p0.y
				var a1 := o + d1 * p0.x + bs.y * p0.y
				var c0 := o + d0 * p1.x + bs.y * p1.y
				var c1 := o + d1 * p1.x + bs.y * p1.y
				if p1.x > 0.0:
					tri(key, a0, c0, c1, n0, n0, n1)
				if p0.x > 0.0:
					tri(key, a0, c1, a1, n0, n1, n1)

	## Ball (sy squashes it along bs.y).
	func ball(key: String, c: Vector3, r: float, sy: float = 1.0, sides: int = 12, rings: int = 7, bs: Basis = Basis.IDENTITY) -> void:
		var p := PackedVector2Array()
		for i in rings + 1:
			var ph := PI * float(i) / float(rings)
			p.append(Vector2(sin(ph) * r, -cos(ph) * r * sy))
		lathe(key, c, p, sides, bs)

	## Round bar along a polyline (ropes, cables, neon tubes).
	func sweep(key: String, pts: PackedVector3Array, r: float, sides: int = 6, closed: bool = false) -> void:
		for i in pts.size() - 1:
			tube(key, pts[i], pts[i + 1], r, -1.0, sides, false)
		if closed and pts.size() > 2:
			tube(key, pts[pts.size() - 1], pts[0], r, -1.0, sides, false)

	## Flat shape `poly` (local XY) extruded `depth` along local Z and placed by `t`.
	func prism(key: String, poly: PackedVector2Array, depth: float, t: Transform3D) -> void:
		var n := poly.size()
		if n < 3:
			return
		var area := 0.0
		for i in n:
			var q0 := poly[i]
			var q1 := poly[(i + 1) % n]
			area += q0.x * q1.y - q1.x * q0.y
		var flip := -1.0 if area < 0.0 else 1.0
		var h := depth * 0.5
		var idx := Geometry2D.triangulate_polygon(poly)
		var nz := t.basis.z
		for k in range(0, idx.size() - 2, 3):
			var a := poly[idx[k]]
			var b := poly[idx[k + 1]]
			var c := poly[idx[k + 2]]
			tri(key, t * Vector3(a.x, a.y, h), t * Vector3(b.x, b.y, h), t * Vector3(c.x, c.y, h), nz, nz, nz)
			tri(key, t * Vector3(a.x, a.y, -h), t * Vector3(b.x, b.y, -h), t * Vector3(c.x, c.y, -h), -nz, -nz, -nz)
		for i in n:
			var e0 := poly[i]
			var e1 := poly[(i + 1) % n]
			var ed := e1 - e0
			if ed.length() < 0.000001:
				continue
			var en := t.basis * Vector3(ed.y * flip, -ed.x * flip, 0.0)
			quad(key, t * Vector3(e0.x, e0.y, -h), t * Vector3(e1.x, e1.y, -h), t * Vector3(e1.x, e1.y, h), t * Vector3(e0.x, e0.y, h), en)

	## Part of a ring around the Y axis through `c` (angle 0 = +Z, clockwise seen from above toward +X): top edge (r_top, y_top),
	## bottom edge (r_bot, y_bot). `zs` flattens it front to back. `rag` > 0 tears the bottom edge and leaves the odd slit.
	func arc_band(key: String, c: Vector3, r_top: float, y_top: float, r_bot: float, y_bot: float, a0: float, a1: float, n: int,
			zs: float = 1.0, thick: float = 0.0, rag: float = 0.0, rng: RandomNumberGenerator = null) -> void:
		var drop_prev := 0.0 if rng == null else rng.randf() * rag
		for i in n:
			var t0 := lerpf(a0, a1, float(i) / float(n))
			var t1 := lerpf(a0, a1, float(i + 1) / float(n))
			var d0 := Vector3(sin(t0), 0.0, cos(t0) * zs)
			var d1 := Vector3(sin(t1), 0.0, cos(t1) * zs)
			var drop_next := 0.0 if rng == null else rng.randf() * rag
			var slit := rng != null and rag > 0.0 and rng.randf() < 0.14
			var b0 := y_bot + drop_prev
			var b1 := y_bot + drop_next
			drop_prev = drop_next
			if slit:
				continue
			var nrm := d0 + d1
			var p00 := Vector3(c.x, y_top, c.z) + d0 * r_top
			var p10 := Vector3(c.x, y_top, c.z) + d1 * r_top
			var p01 := Vector3(c.x, b0, c.z) + d0 * r_bot
			var p11 := Vector3(c.x, b1, c.z) + d1 * r_bot
			quad(key, p00, p10, p11, p01, nrm)
			if thick > 0.0:
				quad(key, p00 - d0 * thick, p10 - d1 * thick, p11 - d1 * thick, p01 - d0 * thick, -nrm)

	## The finished mesh of one key (for meshes that are reused, e.g. tumbleweeds). Null if nothing was added.
	func mesh(key: String) -> ArrayMesh:
		var s: SurfaceTool = _st.get(key)
		if s == null:
			return null
		_st.erase(key)
		return s.commit()

	## One MeshInstance3D per material key under `parent`.
	func commit(parent: Node3D, mats: Dictionary, shadows: bool = true) -> void:
		for key in _st:
			var s: SurfaceTool = _st[key]
			var m := s.commit()
			if m == null or m.get_surface_count() == 0:
				continue
			var mi := MeshInstance3D.new()
			mi.name = "Geo_" + str(key)
			mi.mesh = m
			mi.material_override = mats.get(key)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mi)
		_st.clear()

## Bakes a model made of many small parts into one mesh per material (the 160-part revolver becomes about a dozen draw
## calls). Parts under `keep` (the spinning cylinder) are baked into `keep` instead, so it can still turn.
static func merge_parts(root: Node3D, keep: Node3D = null) -> void:
	if root == null:
		return
	if keep != null and is_instance_valid(keep) and keep != root:
		merge_parts(keep)
	var tools: Dictionary = {}
	var mats: Dictionary = {}
	var done: Array = []
	_merge_collect(root, root, keep, Transform3D.IDENTITY, tools, mats, done)
	for mi in done:
		var part: MeshInstance3D = mi
		if part.get_child_count() == 0:
			part.get_parent().remove_child(part)
			part.free()
		else:
			part.mesh = null
	for key in tools:
		var st: SurfaceTool = tools[key]
		var out := MeshInstance3D.new()
		out.name = "Merged%d" % out.get_instance_id()
		out.mesh = st.commit()
		out.material_override = mats[key]
		root.add_child(out)

static func _merge_collect(node: Node, root: Node3D, keep: Node3D, xf: Transform3D, tools: Dictionary, mats: Dictionary, done: Array) -> void:
	for c in node.get_children():
		if c == keep:
			continue
		var cx := xf
		if c is Node3D:
			cx = xf * (c as Node3D).transform
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null and (c as MeshInstance3D).visible:
			var mi := c as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s)
				var key := mat.get_instance_id() if mat != null else 0
				if not tools.has(key):
					tools[key] = SurfaceTool.new()
					mats[key] = mat
				(tools[key] as SurfaceTool).append_from(mi.mesh, s, cx)
			done.append(mi)
		_merge_collect(c, root, keep, cx, tools, mats, done)

# ================================================================= energy round

## One Six-Shooter round in flight. Stops on walls / props (cover works) and on the player.
class Bullet extends Node3D:
	var vel: Vector3 = Vector3.ZERO
	var reach: float = 60.0
	var hit_radius: float = 0.5
	var contact_damage: float = 8.0
	var tint: Color = Color(0.25, 0.95, 1.0)
	var car: Node
	var target: Node3D
	var _gone: float = 0.0
	# Perf: meshes and materials are built once and shared by every round / spark (was: new ones per shot).
	static var _body_mats: Dictionary = {}
	static var _spark_mats: Dictionary = {}
	static var _streak_mesh: CylinderMesh
	static var _head_mesh: SphereMesh

	func _ready() -> void:
		var mat: StandardMaterial3D = _body_mats.get(tint)
		if mat == null:
			mat = StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(tint.r * 1.6 + 0.2, tint.g * 2.2 + 0.2, tint.b * 2.4 + 0.2)
			_body_mats[tint] = mat
		var streak := MeshInstance3D.new()
		if _streak_mesh == null:
			_streak_mesh = CylinderMesh.new()
			_streak_mesh.top_radius = 0.012
			_streak_mesh.bottom_radius = 0.04
			_streak_mesh.height = 0.95
			_streak_mesh.radial_segments = 6
			_streak_mesh.rings = 1
		var cm := _streak_mesh
		streak.mesh = cm
		streak.material_override = mat
		streak.rotation.x = -PI * 0.5 # the thick end leads (-Z), the thin tail trails
		streak.position.z = 0.45
		streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(streak)
		var head := MeshInstance3D.new()
		if _head_mesh == null:
			_head_mesh = SphereMesh.new()
			_head_mesh.radius = 0.075
			_head_mesh.height = 0.15
			_head_mesh.radial_segments = 8
			_head_mesh.rings = 4
		head.mesh = _head_mesh
		head.material_override = mat
		head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(head)

	func _physics_process(delta: float) -> void:
		var from := global_position
		var step := vel * delta
		var to := from + step
		var tgt: Node3D = target if target != null and is_instance_valid(target) else null
		if tgt != null:
			var c := tgt.global_position + Vector3(0.0, 0.95, 0.0)
			var k := clampf((c - from).dot(step) / maxf(step.length_squared(), 0.000001), 0.0, 1.0)
			var close := from + step * k
			var off := c - close
			if absf(off.y) < 1.05 and Vector2(off.x, off.z).length() < hit_radius and not bool(tgt.get("is_rolling")):
				_strike(close)
				return
		var q := PhysicsRayQueryParameters3D.create(from, to)
		if tgt is CollisionObject3D:
			q.exclude = [(tgt as CollisionObject3D).get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var hp: Vector3 = hit["position"]
			_spark(hp)
			queue_free()
			return
		global_position = to
		_gone += step.length()
		if _gone >= reach:
			queue_free()

	func _strike(p: Vector3) -> void:
		global_position = p
		if car != null and is_instance_valid(car) and car.has_method("_on_enemy_hit_player"):
			car.call("_on_enemy_hit_player", self)
		_spark(p)
		queue_free()

	func _spark(p: Vector3) -> void:
		var par := get_parent()
		if par == null:
			return
		var fx := CPUParticles3D.new()
		fx.emitting = false
		fx.one_shot = true
		fx.explosiveness = 1.0
		fx.amount = 10
		fx.lifetime = 0.35
		fx.direction = -vel.normalized()
		fx.spread = 55.0
		fx.initial_velocity_min = 2.0
		fx.initial_velocity_max = 5.0
		fx.gravity = Vector3(0.0, -9.0, 0.0)
		var qm: QuadMesh
		var smat: StandardMaterial3D = _spark_mats.get(tint)
		if smat == null:
			smat = StandardMaterial3D.new()
			smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			smat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			smat.albedo_color = Color(tint.r * 2.0 + 0.3, tint.g * 2.0 + 0.3, tint.b * 2.0 + 0.3)
			_spark_mats[tint] = smat
		qm = QuadMesh.new() # the mesh carries the material, so each tint keeps its own quad; the material is shared
		qm.size = Vector2(0.07, 0.07)
		qm.material = smat
		fx.mesh = qm
		par.add_child(fx)
		fx.global_position = p
		fx.emitting = true
		fx.get_tree().create_timer(0.8).timeout.connect(fx.queue_free)

# ================================================================= build

## car_enemy_base calls this when no model_path is set: here it builds the rigged robot.
func _build_placeholder() -> void:
	_warm_shot()
	body_radius = 0.45
	body_height = cowboy_height
	_hit_offset = Vector3(0.0, cowboy_height * 0.58, 0.0)
	contact_damage = shot_damage
	spark_color = Color(2.2, 1.5, 0.6)
	_rounds = cylinder_rounds
	_look_rng.seed = int(get_instance_id()) * 7919 + 13
	var ps: PackedScene = (load(BODY_SCENE) as PackedScene) if ResourceLoader.exists(BODY_SCENE) else null
	var inst: Node3D = (ps.instantiate() as Node3D) if ps != null else null
	var skel: Skeleton3D = MixamoModel.skeleton_of(inst) if inst != null else null
	if skel == null:
		push_warning("cowboy_enemy: the rigged body %s is missing, this cowboy has no model" % BODY_SCENE)
		if inst != null:
			inst.free()
		return
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).visible = false # the skeleton only drives the robot parts
	_skel = skel
	_model_xf = MixamoModel.relative(skel, inst)
	_lo = INF
	for i in skel.get_bone_count():
		_lo = minf(_lo, (_model_xf * skel.get_bone_global_rest(i)).origin.y)
	var hips := _joint("Hips")
	var head := _joint("Head")
	var top := head.y + (head.y - hips.y) * 0.5
	_u = maxf(top - _lo, 0.001)
	var fit := cowboy_height / _u
	var holder := Node3D.new()
	holder.name = "CowboyRig"
	holder.scale = Vector3.ONE * fit
	holder.position.y = -_lo * fit
	holder.add_child(inst)
	_rig.add_child(holder)
	var aps := inst.find_children("*", "AnimationPlayer", true, false)
	_anim = (aps[0] as AnimationPlayer) if not aps.is_empty() else null
	_make_materials()
	_build_head()
	_build_torso()
	for side: float in [1.0, -1.0]:
		_build_arm("Left" if side > 0.0 else "Right", side)
		_build_leg("Left" if side > 0.0 else "Right", side)
	_build_gun()
	_setup_clips()
	_loop(_c_rest if _c_rest != &"" else _c_idle)

func _make_materials() -> void:
	_mats["bronze"] = _mat(bronze_color, 0.42, 0.85)
	_mats["gun"] = _mat(gunmetal_color, 0.45, 0.85)
	_mats["dark"] = _mat(Color(0.07, 0.075, 0.085), 0.55, 0.6)
	_mats["coat"] = _mat(duster_color, 0.94, 0.0)
	_mats["hat"] = _mat(hat_color, 0.96, 0.0)
	_mats["leather"] = _mat(Color(0.2, 0.12, 0.07), 0.8, 0.0)
	_mats["chaps"] = _mat(Color(0.27, 0.18, 0.11), 0.88, 0.0)
	_mats["red"] = _mat(bandana_color, 0.9, 0.0)
	_mats["brass"] = _mat(Color(0.8, 0.58, 0.25), 0.3, 1.0)
	_mats["cyan"] = _mat(shell_color, 0.3, 0.0, shell_color, 3.0)
	_eye_mat = _mat(eye_color, 0.3, 0.0, eye_color, eye_energy)
	_mats["eye"] = _eye_mat
	for key in ["coat", "hat", "red"]: # cloth is seen from both sides (open coat, brim underside)
		(_mats[key] as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED

## Rest position of a Mixamo joint in model space (T-pose: +Z front, +X the character's left).
func _joint(short_name: String) -> Vector3:
	var i := MixamoModel.bone(_skel, short_name)
	if i < 0:
		return Vector3.ZERO
	return (_model_xf * _skel.get_bone_global_rest(i)).origin

## A node that follows bone `short_name`; parts added to it are written in rest-pose model space.
func _socket(short_name: String) -> Node3D:
	if _sockets.has(short_name):
		return _sockets[short_name]
	var i := MixamoModel.bone(_skel, short_name)
	var att := BoneAttachment3D.new()
	att.name = "Cowboy_" + short_name
	_skel.add_child(att)
	var rest := Node3D.new()
	rest.name = "Rest"
	if i >= 0:
		att.bone_idx = i
		rest.transform = (_model_xf * _skel.get_bone_global_rest(i)).affine_inverse()
	else:
		rest.transform = _model_xf.affine_inverse()
	att.add_child(rest)
	_sockets[short_name] = rest
	return rest

func _brim_pt(t: float, f: float) -> Vector3:
	var u := _u
	var r := lerpf(0.104, hat_brim_radius + 0.03 * cos(t) * cos(t), f) * u
	var y := (0.075 * sin(t) * sin(t) * pow(f, 1.6) - 0.02 * cos(t) * cos(t) * f) * u
	return Vector3(sin(t) * r * 0.96, y, cos(t) * r * 1.08)

func _build_head() -> void:
	var u := _u
	var neck := _joint("Neck")
	var head := _joint("Head")
	var g := Geo.new()
	var c := head + Vector3(0.0, 0.086 * u, 0.008 * u) # skull centre
	var r := 0.097 * u
	g.ball("gun", c + Vector3(0.0, 0.012 * u, -0.012 * u), r, 0.96, 14, 8) # cranium
	g.ball("bronze", c + Vector3(0.0, -0.006 * u, 0.02 * u), r * 0.92, 1.05, 14, 8) # faceplate
	g.box("gun", c + Vector3(0.0, 0.036 * u, 0.086 * u), Vector3(0.15, 0.024, 0.045) * u, Basis(Vector3.RIGHT, 0.25)) # brow ridge
	for sx: float in [-1.0, 1.0]:
		var e := c + Vector3(sx * 0.037 * u, 0.006 * u, 0.074 * u)
		g.tube("dark", e, e + Vector3(0.0, 0.0, 0.03 * u), 0.03 * u, 0.027 * u, 12) # socket
		g.tube("bronze", e + Vector3(0.0, 0.0, 0.024 * u), e + Vector3(0.0, 0.0, 0.034 * u), 0.033 * u, 0.03 * u, 12, false) # socket rim
		g.ball("eye", e + Vector3(0.0, 0.0, 0.027 * u), 0.019 * u, 1.0, 10, 6) # optic
		g.tube("gun", c + Vector3(sx * 0.086 * u, -0.004 * u, 0.0), c + Vector3(sx * 0.108 * u, -0.004 * u, 0.0), 0.034 * u, 0.027 * u, 12) # ear servo
		g.tube("bronze", c + Vector3(sx * 0.07 * u, -0.046 * u, 0.045 * u), c + Vector3(sx * 0.095 * u, -0.046 * u, 0.045 * u), 0.012 * u, -1.0, 8) # jaw bolt
		g.box("gun", c + Vector3(sx * 0.062 * u, -0.022 * u, 0.072 * u), Vector3(0.012, 0.05, 0.03) * u, Basis(Vector3.FORWARD, sx * 0.3)) # cheek strut
	g.prism("dark", Geo.prof([-0.014, 0.0, 0.014, 0.0, 0.0, -0.03], u), 0.014 * u, Transform3D(Basis.IDENTITY, c + Vector3(0.0, -0.012 * u, 0.107 * u))) # nasal vent
	g.box("bronze", c + Vector3(0.0, -0.072 * u, 0.045 * u), Vector3(0.105, 0.042, 0.1) * u, Basis(Vector3.RIGHT, -0.12)) # jaw
	g.box("gun", c + Vector3(0.0, -0.051 * u, 0.094 * u), Vector3(0.09, 0.008, 0.012) * u) # lip bar
	for i in 6:
		g.box("dark", c + Vector3((float(i) - 2.5) * 0.0145 * u, -0.07 * u, 0.097 * u), Vector3(0.006, 0.03, 0.01) * u) # teeth vents
	# hat: creased crown, band with a concho, wide brim curled up at the sides, tipped forward over the optics
	var crown := Basis.from_scale(Vector3(0.93, 1.0, 1.1))
	g.xf = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(hat_tilt_deg)), c + Vector3(0.0, 0.062 * u, -0.006 * u))
	g.lathe("hat", Vector3.ZERO, Geo.prof([0.108, 0.0, 0.106, 0.045, 0.098, 0.09, 0.086, 0.118, 0.06, 0.126, 0.034, 0.112, 0.0, 0.104], u), 16, crown)
	g.lathe("leather", Vector3.ZERO, Geo.prof([0.1085, 0.004, 0.112, 0.006, 0.111, 0.03, 0.107, 0.032], u), 16, crown)
	g.tube("brass", Vector3(0.0, 0.018 * u, 0.12 * u), Vector3(0.0, 0.018 * u, 0.129 * u), 0.012 * u, -1.0, 8)
	var seg := 30
	var th := Vector3(0.0, -0.007 * u, 0.0)
	for i in seg:
		var t0 := TAU * float(i) / float(seg)
		var t1 := TAU * float(i + 1) / float(seg)
		for k in 3:
			var f0 := float(k) / 3.0
			var f1 := float(k + 1) / 3.0
			var a := _brim_pt(t0, f0)
			var b := _brim_pt(t1, f0)
			var cc := _brim_pt(t1, f1)
			var d := _brim_pt(t0, f1)
			var nrm := (d - a).cross(b - a)
			if nrm.y < 0.0:
				nrm = -nrm
			g.quad("hat", a, b, cc, d, nrm)
			g.quad("hat", a + th, b + th, cc + th, d + th, -nrm)
		var o0 := _brim_pt(t0, 1.0)
		var o1 := _brim_pt(t1, 1.0)
		g.quad("hat", o0, o1, o1 + th, o0 + th, Vector3(sin(t0) + sin(t1), 0.0, cos(t0) + cos(t1)))
	g.xf = Transform3D.IDENTITY
	g.commit(_socket("Head"), _mats)
	# neck: ribbed column with two throat pistons
	var gn := Geo.new()
	gn.tube("dark", neck + Vector3(0.0, -0.02 * u, 0.0), head + Vector3(0.0, 0.03 * u, 0.0), 0.036 * u, 0.034 * u, 12)
	for i in 3:
		var ry := lerpf(neck.y, head.y + 0.02 * u, (float(i) + 0.5) / 3.0)
		gn.tube("gun", Vector3(neck.x, ry - 0.006 * u, neck.z), Vector3(neck.x, ry + 0.006 * u, neck.z), 0.042 * u, -1.0, 12)
	for sx: float in [-1.0, 1.0]:
		gn.tube("bronze", neck + Vector3(sx * 0.03 * u, -0.02 * u, 0.028 * u), head + Vector3(sx * 0.04 * u, 0.03 * u, 0.035 * u), 0.009 * u, -1.0, 6)
	gn.commit(_socket("Neck"), _mats)

func _build_torso() -> void:
	var u := _u
	var hips := _joint("Hips")
	var spine := _joint("Spine")
	var spine2 := _joint("Spine2")
	var neck := _joint("Neck")
	var arm_l := _joint("LeftArm")
	var knee := _joint("LeftLeg")
	var flat := Basis.from_scale(Vector3(1.0, 1.0, 0.76))
	var cy0 := spine2.y - 0.035 * u # chest bottom
	var cy1 := neck.y - 0.005 * u # chest top
	var cz := spine2.z
	var wy0 := hips.y + 0.03 * u # waist
	# ---- chest (Spine2): gunmetal barrel, bronze pectoral plates, vent core, collar, exhausts, bandana, coat yoke
	var g := Geo.new()
	g.lathe("gun", Vector3(0.0, 0.0, cz), Geo.prof([0.0, cy0, 0.105 * u, cy0, 0.13 * u, lerpf(cy0, cy1, 0.45), 0.128 * u, lerpf(cy0, cy1, 0.75), 0.085 * u, cy1, 0.0, cy1]), 16, flat)
	for sx: float in [-1.0, 1.0]:
		var pec := Geo.prof([0.008 * sx, 0.055, 0.1 * sx, 0.05, 0.118 * sx, -0.005, 0.085 * sx, -0.06, 0.008 * sx, -0.045], u)
		g.prism("bronze", pec, 0.03 * u, Transform3D(Basis(Vector3.UP, 0.25 * sx) * Basis(Vector3.RIGHT, -0.08), Vector3(0.0, lerpf(cy0, cy1, 0.6), cz + 0.082 * u)))
		g.tube("gun", Vector3(sx * 0.055 * u, lerpf(cy0, cy1, 0.5), cz - 0.09 * u), Vector3(sx * 0.068 * u, cy1 + 0.05 * u, cz - 0.118 * u), 0.015 * u, 0.012 * u, 8) # exhaust stack
		g.tube("bronze", Vector3(sx * 0.0665 * u, cy1 + 0.036 * u, cz - 0.114 * u), Vector3(sx * 0.068 * u, cy1 + 0.05 * u, cz - 0.118 * u), 0.0165 * u, -1.0, 8)
	g.box("dark", Vector3(0.0, lerpf(cy0, cy1, 0.55), cz + 0.094 * u), Vector3(0.022, 0.11, 0.02) * u) # core slot
	g.box("eye", Vector3(0.0, lerpf(cy0, cy1, 0.55), cz + 0.101 * u), Vector3(0.006, 0.07, 0.008) * u)
	for i in 3:
		g.box("dark", Vector3(0.0, cy0 + (0.012 + 0.016 * float(i)) * u, cz + 0.09 * u), Vector3(0.12, 0.007, 0.02) * u) # belly vents
	g.box("gun", Vector3(0.0, arm_l.y - 0.004 * u, cz - 0.01 * u), Vector3(absf(arm_l.x) * 2.0 + 0.02 * u, 0.05 * u, 0.1 * u)) # shoulder yoke
	g.lathe("gun", Vector3(0.0, 0.0, cz), Geo.prof([0.06 * u, cy1 - 0.004 * u, 0.088 * u, cy1 - 0.002 * u, 0.09 * u, cy1 + 0.012 * u, 0.06 * u, cy1 + 0.016 * u]), 14) # collar ring
	g.box("dark", Vector3(0.0, lerpf(cy0, cy1, 0.5), cz - 0.098 * u), Vector3(0.06, 0.2, 0.035) * u) # spine housing
	# red bandana: wrap, a flap over the chest plates, knot and two tails at the back
	g.lathe("red", Vector3(0.0, 0.0, neck.z + 0.004 * u), Geo.prof([0.05 * u, cy1, 0.082 * u, cy1 + 0.006 * u, 0.086 * u, cy1 + 0.028 * u, 0.06 * u, cy1 + 0.045 * u]), 14, Basis.from_scale(Vector3(1.0, 1.0, 0.95)))
	g.prism("red", Geo.prof([-0.085, 0.0, 0.085, 0.0, 0.014, -0.125, -0.022, -0.1], u), 0.012 * u, Transform3D(Basis(Vector3.RIGHT, -0.32), Vector3(0.0, cy1 + 0.014 * u, cz + 0.082 * u)))
	var knot := Vector3(0.03 * u, cy1 + 0.022 * u, cz - 0.088 * u)
	g.ball("red", knot, 0.02 * u, 1.0, 8, 5)
	g.box("red", knot + Vector3(0.012 * u, -0.06 * u, -0.022 * u), Vector3(0.03, 0.13, 0.006) * u, Basis(Vector3.RIGHT, 0.35))
	g.box("red", knot + Vector3(-0.012 * u, -0.045 * u, -0.03 * u), Vector3(0.026, 0.1, 0.006) * u, Basis(Vector3.RIGHT, 0.62) * Basis(Vector3.FORWARD, 0.3))
	# duster: stand-up collar and shoulder yoke, open at the front
	var coat_c := Vector3(0.0, 0.0, cz - 0.008 * u)
	g.arc_band("coat", coat_c, 0.13 * u, cy1 + 0.052 * u, 0.112 * u, cy1 - 0.004 * u, 0.75, TAU - 0.75, 14, 0.9, 0.008 * u)
	g.arc_band("coat", coat_c, 0.114 * u, cy1 - 0.002 * u, 0.172 * u, arm_l.y - 0.075 * u, 0.62, TAU - 0.62, 16, 0.8, 0.008 * u)
	g.arc_band("coat", coat_c, 0.172 * u, arm_l.y - 0.075 * u, 0.155 * u, cy0 - 0.01 * u, 0.62, TAU - 0.62, 16, 0.8, 0.008 * u)
	for sx: float in [-1.0, 1.0]: # lapels folded back along the open edges
		g.box("coat", Vector3(sx * 0.098 * u, lerpf(cy0, cy1, 0.5), cz + 0.1 * u), Vector3(0.05 * u, (cy1 - cy0) * 0.95, 0.008 * u), Basis(Vector3.UP, sx * 0.75))
	g.commit(_socket("Spine2"), _mats)
	# ---- abdomen: four black segments, two on each spine bone, the coat running down over them
	var ga := Geo.new()
	var gb := Geo.new()
	for i in 4:
		var y0 := lerpf(wy0, cy0, float(i) / 4.0)
		var y1 := lerpf(wy0, cy0, float(i + 1) / 4.0)
		var gg := gb if i < 2 else ga
		gg.lathe("dark", Vector3(0.0, 0.0, spine.z), Geo.prof([0.0, y0, 0.092 * u, y0, 0.104 * u, (y0 + y1) * 0.5, 0.092 * u, y1, 0.0, y1]), 14, flat)
		gg.box("bronze", Vector3(0.0, (y0 + y1) * 0.5, spine.z + 0.08 * u), Vector3(0.02, (y1 - y0) * 0.55 / u, 0.01) * u)
	ga.arc_band("coat", Vector3(0.0, 0.0, spine.z - 0.006 * u), 0.156 * u, cy0, 0.15 * u, lerpf(wy0, cy0, 0.5), 0.62, TAU - 0.62, 16, 0.8, 0.008 * u)
	gb.arc_band("coat", Vector3(0.0, 0.0, spine.z - 0.006 * u), 0.152 * u, lerpf(wy0, cy0, 0.55), 0.15 * u, wy0 - 0.01 * u, 0.7, TAU - 0.7, 16, 0.8, 0.008 * u)
	ga.commit(_socket("Spine1"), _mats)
	gb.commit(_socket("Spine"), _mats)
	# ---- hips: pelvis, slanted gunbelt with glowing cyan shells, buckle, tattered coat tails
	var gh := Geo.new()
	gh.lathe("gun", Vector3(0.0, 0.0, hips.z), Geo.prof([0.0, hips.y - 0.06 * u, 0.075 * u, hips.y - 0.06 * u, 0.112 * u, hips.y - 0.01 * u, 0.108 * u, hips.y + 0.035 * u, 0.0, hips.y + 0.035 * u]), 14, flat)
	gh.prism("bronze", Geo.prof([-0.04, 0.03, 0.04, 0.03, 0.03, -0.05, 0.0, -0.075, -0.03, -0.05], u), 0.02 * u, Transform3D(Basis.IDENTITY, Vector3(0.0, hips.y - 0.02 * u, hips.z + 0.084 * u)))
	var belt := Basis(Vector3.FORWARD, deg_to_rad(7.0)) * Basis.from_scale(Vector3(1.0, 1.0, 0.8))
	var belt_o := Vector3(0.0, hips.y + 0.012 * u, hips.z)
	gh.lathe("leather", belt_o, Geo.prof([0.118, -0.02, 0.126, -0.016, 0.126, 0.016, 0.118, 0.02], u), 16, belt)
	for i in 13:
		var ang := deg_to_rad(-96.0 + 16.0 * float(i))
		if absf(ang) < 0.2:
			continue # the buckle sits here
		var p := belt_o + belt * Vector3(sin(ang) * 0.131 * u, 0.0, cos(ang) * 0.131 * u)
		gh.tube("cyan", p + Vector3(0.0, -0.014 * u, 0.0), p + Vector3(0.0, 0.012 * u, 0.0), 0.0075 * u, -1.0, 6)
		gh.tube("brass", p + Vector3(0.0, 0.012 * u, 0.0), p + Vector3(0.0, 0.02 * u, 0.0), 0.0082 * u, 0.005 * u, 6)
		gh.tube("brass", p + Vector3(0.0, -0.02 * u, 0.0), p + Vector3(0.0, -0.014 * u, 0.0), 0.0085 * u, -1.0, 6)
	gh.box("brass", belt_o + Vector3(0.0, 0.0, 0.105 * u), Vector3(0.05, 0.04, 0.012) * u)
	gh.box("bronze", belt_o + Vector3(0.0, 0.0, 0.112 * u), Vector3(0.022, 0.022, 0.006) * u, Basis(Vector3.FORWARD, PI * 0.25))
	var tail_c := Vector3(0.0, 0.0, hips.z - 0.006 * u)
	var hem := minf(knee.y - 0.07 * u, hips.y - 0.3 * u)
	if _coat_tails:
		gh.arc_band("coat", tail_c, 0.152 * u, wy0, 0.185 * u, hips.y - 0.15 * u, 0.95, TAU - 0.95, 14, 0.86, 0.008 * u)
		gh.arc_band("coat", tail_c, 0.185 * u, hips.y - 0.15 * u, 0.222 * u, hem, 0.95, TAU - 0.95, 14, 0.9, 0.008 * u, 0.075 * u, _look_rng)
	gh.commit(_socket("Hips"), _mats)

func _build_arm(sd: String, s: float) -> void:
	var u := _u
	var a := _joint(sd + "Arm")
	var e := _joint(sd + "ForeArm")
	var w := _joint(sd + "Hand")
	var outw := Vector3(s, 0.0, 0.0)
	# upper arm: torn duster sleeve under a bronze shoulder plate
	var g := Geo.new()
	g.tube("coat", a, a.lerp(e, 0.84), 0.056 * u, 0.05 * u, 10)
	g.tube("coat", a.lerp(e, 0.78), a.lerp(e, 0.84 + 0.08 * _look_rng.randf()), 0.051 * u, 0.06 * u, 7, false) # frayed cuff
	g.ball("bronze", a + Vector3(s * 0.004 * u, 0.018 * u, 0.0), 0.07 * u, 0.72, 12, 6)
	g.tube("gun", a + Vector3(0.0, 0.0, -0.062 * u), a + Vector3(0.0, 0.0, 0.062 * u), 0.02 * u, -1.0, 8)
	g.commit(_socket(sd + "Arm"), _mats)
	# forearm: elbow joint, twin pistons round a dark core, bronze bracer
	var g2 := Geo.new()
	g2.ball("dark", e, 0.04 * u, 1.0, 10, 6)
	g2.tube("gun", e + Vector3(0.0, 0.0, -0.05 * u), e + Vector3(0.0, 0.0, 0.05 * u), 0.016 * u, -1.0, 8)
	g2.tube("dark", e, w, 0.024 * u, 0.02 * u, 8)
	for oy: float in [-1.0, 1.0]:
		g2.tube("gun", e + Vector3(0.0, oy * 0.022 * u, 0.0), w + Vector3(0.0, oy * 0.018 * u, 0.0), 0.013 * u, -1.0, 6)
	g2.tube("bronze", e.lerp(w, 0.38), e.lerp(w, 0.93), 0.043 * u, 0.035 * u, 10)
	g2.tube("gun", e.lerp(w, 0.36), e.lerp(w, 0.42), 0.046 * u, -1.0, 10)
	g2.tube("gun", e.lerp(w, 0.88), e.lerp(w, 0.95), 0.039 * u, -1.0, 10)
	g2.commit(_socket(sd + "ForeArm"), _mats)
	# hand: a loose fist of jointed fingers (the right one closes round the revolver grip)
	var g3 := Geo.new()
	g3.ball("dark", w, 0.03 * u, 1.0, 8, 5)
	g3.box("gun", w + outw * 0.045 * u, Vector3(0.07, 0.03, 0.066) * u)
	g3.box("bronze", w + outw * 0.04 * u + Vector3(0.0, 0.017 * u, 0.0), Vector3(0.055, 0.008, 0.05) * u)
	for i in 4:
		var kz := (float(i) - 1.5) * 0.017 * u
		var k0 := w + outw * 0.08 * u + Vector3(0.0, 0.0, kz)
		var k1 := k0 + outw * 0.026 * u + Vector3(0.0, -0.02 * u, 0.0)
		var k2 := k1 - outw * 0.006 * u + Vector3(0.0, -0.03 * u, 0.0)
		var k3 := k2 - outw * 0.026 * u + Vector3(0.0, -0.008 * u, 0.0)
		g3.tube("dark", k0, k1, 0.0085 * u, -1.0, 6)
		g3.tube("dark", k1, k2, 0.008 * u, -1.0, 6)
		g3.tube("dark", k2, k3, 0.0075 * u, -1.0, 6)
		g3.ball("bronze", k0, 0.0105 * u, 1.0, 6, 4)
	g3.tube("dark", w + outw * 0.03 * u + Vector3(0.0, -0.008 * u, 0.034 * u), w + outw * 0.065 * u + Vector3(0.0, -0.03 * u, 0.04 * u), 0.0095 * u, -1.0, 6) # thumb
	g3.commit(_socket(sd + "Hand"), _mats)

func _build_leg(sd: String, s: float) -> void:
	var u := _u
	var hj := _joint(sd + "UpLeg")
	var k := _joint(sd + "Leg")
	var an := _joint(sd + "Foot")
	var sole := _lo
	# thigh: leather chaps over the frame, bronze plate, holster on the right
	var g := Geo.new()
	g.ball("dark", hj, 0.052 * u, 1.0, 10, 6)
	g.tube("chaps", hj + Vector3(0.0, -0.01 * u, 0.0), k + Vector3(0.0, 0.03 * u, 0.0), 0.064 * u, 0.052 * u, 10)
	g.box("bronze", hj.lerp(k, 0.48) + Vector3(0.0, 0.0, 0.052 * u), Vector3(0.068, 0.12, 0.018) * u)
	g.box("gun", hj.lerp(k, 0.48) + Vector3(s * 0.056 * u, 0.0, 0.0), Vector3(0.016, 0.1, 0.05) * u)
	if s < 0.0:
		var hc := hj.lerp(k, 0.42) + Vector3(s * 0.08 * u, 0.0, 0.006 * u)
		g.box("leather", hc, Vector3(0.03, 0.15, 0.072) * u, Basis(Vector3.RIGHT, 0.12))
		g.box("leather", hc + Vector3(-s * 0.03 * u, 0.045 * u, 0.0), Vector3(0.09, 0.018, 0.13) * u) # thigh strap
		g.box("brass", hc + Vector3(s * 0.017 * u, 0.03 * u, 0.0), Vector3(0.004, 0.022, 0.022) * u)
	g.commit(_socket(sd + "UpLeg"), _mats)
	# shin: knee joint and cap, gunmetal greave with a bronze guard and a calf piston
	var g2 := Geo.new()
	g2.ball("gun", k, 0.05 * u, 1.0, 10, 6)
	g2.ball("bronze", k + Vector3(0.0, 0.0, 0.028 * u), 0.04 * u, 1.1, 10, 6)
	g2.tube("gun", k + Vector3(0.0, -0.03 * u, 0.0), an + Vector3(0.0, 0.05 * u, 0.0), 0.05 * u, 0.04 * u, 10)
	g2.box("bronze", k.lerp(an, 0.5) + Vector3(0.0, 0.0, 0.04 * u), Vector3(0.05, 0.15, 0.02) * u)
	g2.tube("dark", k + Vector3(0.0, -0.03 * u, -0.04 * u), an + Vector3(0.0, 0.06 * u, -0.034 * u), 0.012 * u, -1.0, 6)
	g2.commit(_socket(sd + "Leg"), _mats)
	# armoured boot with the heel spur
	var foot := _socket(sd + "Foot")
	var g3 := Geo.new()
	g3.ball("dark", an, 0.038 * u, 1.0, 8, 5)
	g3.tube("leather", an + Vector3(0.0, -0.012 * u, 0.0), an + Vector3(0.0, 0.075 * u, 0.0), 0.052 * u, 0.05 * u, 10)
	g3.tube("bronze", an + Vector3(0.0, 0.066 * u, 0.0), an + Vector3(0.0, 0.08 * u, 0.0), 0.054 * u, -1.0, 10)
	g3.box("dark", Vector3(an.x, sole + 0.008 * u, an.z + 0.02 * u), Vector3(0.078, 0.016, 0.13) * u)
	g3.box("gun", Vector3(an.x, sole + 0.03 * u, an.z - 0.022 * u), Vector3(0.07, 0.05, 0.06) * u)
	g3.box("leather", Vector3(an.x, sole + 0.04 * u, an.z + 0.03 * u), Vector3(0.07, 0.05, 0.1) * u, Basis(Vector3.RIGHT, 0.2))
	g3.box("bronze", Vector3(an.x, sole + 0.045 * u, an.z - 0.052 * u), Vector3(0.076, 0.012, 0.012) * u) # spur band
	g3.tube("bronze", Vector3(an.x, sole + 0.045 * u, an.z - 0.05 * u), Vector3(an.x, sole + 0.05 * u, an.z - 0.1 * u), 0.008 * u, -1.0, 6)
	# armoured toe cap: part of the boot itself (this rig's toe joint sits ahead of the foot, so parts hung on it float off the boot)
	var tz := an.z + 0.092 * u
	g3.box("gun", Vector3(an.x, sole + 0.03 * u, tz), Vector3(0.07, 0.048, 0.052) * u)
	g3.box("dark", Vector3(an.x, sole + 0.008 * u, tz), Vector3(0.078, 0.016, 0.062) * u)
	g3.ball("bronze", Vector3(an.x, sole + 0.03 * u, tz + 0.022 * u), 0.034 * u, 0.7, 8, 5)
	g3.commit(foot, _mats)
	var rotor := Node3D.new()
	rotor.name = "SpurRotor"
	rotor.position = Vector3(an.x, sole + 0.05 * u, an.z - 0.105 * u)
	foot.add_child(rotor)
	var star := PackedVector2Array()
	for i in 16:
		var ang := TAU * float(i) / 16.0
		var rr := (0.042 if i % 2 == 0 else 0.02) * u
		star.append(Vector2(cos(ang) * rr, sin(ang) * rr))
	var gr := Geo.new()
	gr.prism("bronze", star, 0.006 * u, Transform3D(Basis(Vector3(0.0, 0.0, -1.0), Vector3(0.0, 1.0, 0.0), Vector3(1.0, 0.0, 0.0)), Vector3.ZERO))
	gr.tube("cyan", Vector3(-0.007 * u, 0.0, 0.0), Vector3(0.007 * u, 0.0, 0.0), 0.012 * u, -1.0, 8)
	gr.commit(rotor, _mats)
	_spurs.append(rotor)

## The Six-Shooter in the right fist: barrel along the fingers, grip through the fist (same model the player holds).
func _build_gun() -> void:
	var u := _u
	var w := _joint("RightHand")
	var fist := w + Vector3(-0.072 * u, -0.03 * u, 0.0)
	var gun := WeaponModels.build("six_shooter", shell_color, Color(0.6, 0.95, 1.0), 2.6)
	if gun == null:
		return
	var gb := Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, -1.0, 0.0)).scaled(Vector3.ONE * gun_scale * u)
	gun.transform = Transform3D(gb, fist + gb * Vector3(-0.055, 0.045, 0.0))
	_gun_cyl = gun.get_node_or_null("Cylinder") as Node3D
	merge_parts(gun, _gun_cyl)
	_socket("RightHand").add_child(gun)
	_gun = gun

# ================================================================= animation

func _first(names: Array) -> StringName:
	if _anim == null:
		return &""
	for n in names:
		if _anim.has_animation(StringName(str(n))):
			return StringName(str(n))
	return &""

## A baked item clip (animations/item_anims) added to this cowboy's own library, else the first fallback the rig has.
func _clip(file: String, fallbacks: Array) -> StringName:
	if _anim == null:
		return &""
	var path := CLIP_DIR + file + ".res"
	if ResourceLoader.exists(path):
		var a := load(path) as Animation
		if a != null:
			if not _anim.has_animation_library(&"cowboy"):
				_anim.add_animation_library(&"cowboy", AnimationLibrary.new())
			var lib := _anim.get_animation_library(&"cowboy")
			if not lib.has_animation(StringName(file)):
				lib.add_animation(StringName(file), a)
			return StringName("cowboy/" + file)
	return _first(fallbacks)

func _setup_clips() -> void:
	_c_rest = _first(["idle"])
	_c_idle = _clip("pistol_idle", ["idle"])
	_c_shoot = _clip("pistol_shoot", ["punch_jab"])
	_c_reload = _clip("pistol_reload", ["crouch_idle", "idle"])
	_c_run = _first(["sprint", "sprint_loop", "run", "walk"]) # the importer drops the "_loop" suffix
	_c_hit = _first(["hit_chest"])
	_c_death = _first(["death"])

func _loop(clip: StringName, speed: float = 1.0) -> void:
	if _anim == null or clip == &"":
		return
	if not _anim.is_playing() or StringName(_anim.current_animation) != clip:
		_anim.play(clip, 0.18, speed)

func _once(clip: StringName, speed: float = 1.0) -> void:
	if _anim == null or clip == &"":
		return
	_anim.stop()
	_anim.play(clip, 0.06, speed)

func _clip_len(clip: StringName) -> float:
	if _anim == null or clip == &"" or not _anim.has_animation(clip):
		return 1.0
	return maxf(_anim.get_animation(clip).length, 0.05)

func _eye(v: float) -> void:
	if _eye_mat != null:
		_eye_mat.emission_energy_multiplier = v

# ================================================================= behaviour

func _body_active() -> bool:
	return alive

func reset_to_idle() -> void:
	_t = 0.0
	_enter(ST_IDLE)

func _enter(st: int) -> void:
	_state = st
	_st_t = 0.0

func _begin_aim(t: float) -> void:
	_enter(ST_AIM)
	_aim_len = maxf(t, 0.05)

func _begin_move() -> void:
	_enter(ST_MOVE)
	_move_time = randf_range(move_time_min, move_time_max)
	var pp := _player_pos()
	var away := position - pp
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3(0.0, 0.0, 1.0)
	var ang := deg_to_rad(randf_range(35.0, 85.0)) * (1.0 if randf() < 0.5 else -1.0)
	var want := pp + away.normalized().rotated(Vector3.UP, ang) * maxf(preferred_range + randf_range(-range_spread, range_spread), 3.0)
	want.x = clampf(want.x, bounds.position.x, bounds.end.x)
	want.z = clampf(want.z, bounds.position.y, bounds.end.y)
	want.y = position.y
	_move_to = want

func _begin_reload() -> void:
	_enter(ST_RELOAD)
	_eye(eye_energy)
	_reload_round = -1 # _reload_t is kept: a reload that a hit interrupted carries on where it was

## The reload is done one round at a time: for each of the cylinder's rounds the reload clip plays once and the cylinder
## clicks on one chamber; when the last one is in, the cylinder is spun shut.
func _update_reload(delta: float) -> void:
	_reload_t += delta
	var n := maxi(cylinder_rounds, 1)
	var per := maxf(reload_time, 0.2) / float(n)
	var r := mini(int(_reload_t / per), n - 1)
	if r != _reload_round:
		_reload_round = r
		var ln := _clip_len(_c_reload)
		_once(_c_reload, maxf(ln / per, 1.0))
		if _gun_cyl != null and is_instance_valid(_gun_cyl):
			var tw := _gun_cyl.create_tween()
			tw.tween_interval(minf(ln, per) * 0.55)
			tw.tween_property(_gun_cyl, "rotation:x", _gun_cyl.rotation.x + TAU / 6.0, 0.14)
	elif _anim != null and not _anim.is_playing():
		_loop(_c_idle) # waiting for the next round
	if _reload_t >= reload_time:
		_reload_t = 0.0
		_rounds = cylinder_rounds
		if _gun_cyl != null and is_instance_valid(_gun_cyl): # spin it shut
			var tw2 := _gun_cyl.create_tween()
			tw2.tween_property(_gun_cyl, "rotation:x", _gun_cyl.rotation.x + TAU * 2.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_begin_move()

func _update_enemy(delta: float) -> void:
	for r in _spurs:
		r.rotation.x += delta * spur_spin_speed * (2.6 if _state == ST_MOVE else 1.0)
	_st_t += delta
	var to := _flat_to_player()
	var dist := to.length()
	if not _targetable():
		if _state != ST_IDLE:
			_enter(ST_IDLE)
		_eye(eye_energy)
		_loop(_c_rest if _c_rest != &"" else _c_idle)
		return
	match _state:
		ST_IDLE:
			_loop(_c_rest if _c_rest != &"" else _c_idle)
			if aggroed or dist <= sight_range:
				aggroed = true
				_burst_left = randi_range(burst_min, maxi(burst_max, burst_min))
				_begin_aim(aim_time + randf() * 0.5)
		ST_MOVE:
			var d := _move_to - position
			d.y = 0.0
			if d.length() < 0.5 or _st_t >= _move_time:
				_burst_left = randi_range(burst_min, maxi(burst_max, burst_min))
				_begin_aim(aim_time)
			else:
				position += d.normalized() * move_speed * delta
				_clamp_field()
				_face(d, 10.0, delta)
				_loop(_c_run)
		ST_AIM:
			_face(to, 12.0, delta)
			_loop(_c_idle)
			_eye(lerpf(eye_energy, eye_aim_energy, clampf(_st_t / _aim_len, 0.0, 1.0)))
			if _st_t >= _aim_len:
				_fire()
		ST_FIRE:
			_face(to, 8.0, delta)
			if _st_t >= shot_recover_time:
				_eye(eye_energy)
				if _rounds <= 0:
					_begin_reload()
				elif _burst_left > 0:
					_begin_aim(burst_aim_time)
				else:
					_begin_move()
		ST_RELOAD:
			_update_reload(delta)
		ST_STAGGER:
			if _st_t >= stagger_time:
				if _rounds <= 0:
					_begin_reload() # an empty gun stays empty: back to the reload
				else:
					_begin_move()

func _fire() -> void:
	if _rounds <= 0: # six-round check: never a shot from an empty cylinder
		_begin_reload()
		return
	_enter(ST_FIRE)
	_rounds -= 1
	_burst_left -= 1
	_once(_c_shoot, 1.4)
	var par := get_parent()
	if par == null:
		return
	var muzzle := global_position + Vector3(0.0, cowboy_height * 0.72, 0.0) + global_basis.z * 0.7
	if _gun != null and is_instance_valid(_gun):
		muzzle = _gun.global_transform * Vector3(-0.41, 0.064, 0.0)
	var dir := (_player_pos() + Vector3(0.0, 1.0, 0.0) - muzzle).normalized()
	dir = dir.rotated(Vector3.UP, deg_to_rad(randf_range(-aim_spread_deg, aim_spread_deg)))
	var side := dir.cross(Vector3.UP)
	if side.length_squared() > 0.0001:
		dir = dir.rotated(side.normalized(), deg_to_rad(randf_range(-aim_spread_deg, aim_spread_deg) * 0.5))
	var b := Bullet.new()
	b.name = "CowboyRound"
	b.vel = dir * bullet_speed
	b.reach = bullet_range
	b.hit_radius = bullet_hit_radius
	b.contact_damage = shot_damage
	b.tint = shell_color
	b.car = par
	b.target = player
	par.add_child(b)
	var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
	b.global_transform = Transform3D(Basis.looking_at(dir, up), muzzle)
	_muzzle_flash(par, muzzle)
	_gunshot(par, muzzle)
	if _gun_cyl != null and is_instance_valid(_gun_cyl): # the cylinder indexes one chamber
		var tw := _gun_cyl.create_tween()
		tw.tween_property(_gun_cyl, "rotation:x", _gun_cyl.rotation.x + TAU / 6.0, 0.1)

## Perf: one flash (mesh + light) per enemy is built on the first shot and re-triggered afterwards, instead of a new
## mesh, material, OmniLight3D and tween per shot. It is top_level, so it behaves as if parented to the car, and it is
## freed together with the enemy.
func _muzzle_flash(_par: Node, at: Vector3) -> void:
	if _flash == null or not is_instance_valid(_flash):
		_flash = MeshInstance3D.new()
		if _flash_mesh == null:
			_flash_mesh = SphereMesh.new()
			_flash_mesh.radius = 0.17
			_flash_mesh.height = 0.34
			_flash_mesh.radial_segments = 8
			_flash_mesh.rings = 4
		_flash.mesh = _flash_mesh
		var mat: StandardMaterial3D = _flash_mats.get(shell_color)
		if mat == null:
			mat = StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(shell_color.r * 1.5 + 1.0, shell_color.g * 2.0 + 0.6, shell_color.b * 2.2 + 0.4)
			_flash_mats[shell_color] = mat
		_flash.material_override = mat
		_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flash.top_level = true
		_flash.visible = false
		var li := OmniLight3D.new()
		li.light_color = shell_color.lerp(Color(1.0, 0.8, 0.5), 0.4)
		li.light_energy = 2.4
		li.omni_range = 6.0
		_flash.add_child(li)
		add_child(_flash)
	if _flash_tw != null and _flash_tw.is_valid():
		_flash_tw.kill()
	_flash.global_position = at
	_flash.scale = Vector3.ONE
	_flash.visible = true
	_flash_tw = _flash.create_tween()
	_flash_tw.tween_property(_flash, "scale", Vector3.ONE * 0.1, 0.08)
	_flash_tw.tween_callback(_flash.hide)

func _gunshot(par: Node, at: Vector3) -> void:
	_warm_shot()
	if _shot_stream == null:
		return
	var sp := AudioStreamPlayer3D.new()
	sp.stream = _shot_stream
	sp.volume_db = gunshot_volume_db
	sp.unit_size = 16.0
	sp.max_distance = 110.0
	sp.pitch_scale = randf_range(0.92, 1.06)
	par.add_child(sp)
	sp.global_position = at
	sp.finished.connect(sp.queue_free)
	sp.play()

func _on_hit() -> void:
	if not alive or _time - _last_stagger < stagger_gap:
		return
	_last_stagger = _time
	_enter(ST_STAGGER)
	_eye(eye_energy)
	_once(_c_hit, 1.6)

func _die() -> void:
	alive = false
	remove_from_group("blade_target")
	_spark_burst(true)
	DataChips.on_enemy_defeated(self)
	defeated.emit(self)
	_eye(0.15)
	var wait := 0.0
	if _c_death != &"" and _anim != null:
		_once(_c_death, 1.0)
		wait = minf(death_time, _clip_len(_c_death) + 0.25)
	var tw := create_tween()
	if wait > 0.0:
		tw.tween_interval(wait)
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
