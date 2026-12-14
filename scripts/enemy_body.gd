extends Node
## Enemy-to-enemy body collision. Enemies here are scripted Node3Ds that move by setting `position`, not physics bodies, so the
## physics engine cannot keep them apart. Each enemy instead gets a solid body: an upright cylinder (CylinderShape3D on an Area3D
## child called "EnemyBody", on the ENEMY_BODY_LAYER layer and mask) sized to its silhouette, and this solver pushes overlapping
## bodies apart every frame, after all enemies have moved. Bigger bodies shove smaller ones; pinned bodies (bosses, rooted plants,
## enemies in a scripted move such as climbing out of a tank) never move but still block. Vertical ranges count, so a flying drone
## passes over a crawler.
##
## The body is kept out of every other system on purpose: the Area3D neither monitors nor can be detected, and rays and shape queries
## skip areas by default, so the Laser Light Blade, hit markers, mannequin sight lines, click-to-move and ground probes see exactly
## what they saw before. Blade hits still use the "blade_target" group and get_hit_center(), never this shape.
##
## Use: EnemyBody.register(enemy) from the enemy's _ready() (car_enemy_base.gd does this for every enemy built on it). Optional
## duck-typed hooks on the enemy, all read every frame:
##   alive (bool)                       dead enemies stop colliding at once
##   _body_active() -> bool             false = no body right now (dormant in a tank, clinging to a wall, ...)
##   _body_pinned() -> bool             true = solid but immovable this frame (also automatic while an Ice freeze has its
##                                      processing switched off)
##   _body_push(offset: Vector3)        applies a world-space push and keeps the enemy on its walkable ground (default: move, then
##                                      _clamp_field() if the enemy has one)
##   enemy_collision_enabled, enemy_collision_radius_scale, enemy_separation_push_strength, body_radius, body_height
##                                      per-enemy tuning (car_enemy_base.gd exposes them); missing = the defaults below.
## Turn it on with "Visible Collision Shapes" in the editor's Debug menu to see every body.

## Master switch for all enemies (each enemy also has its own enemy_collision_enabled).
static var enemy_collision_enabled: bool = true
## Multiplies every body radius (each enemy also has its own enemy_collision_radius_scale).
static var enemy_collision_radius_scale: float = 1.0
## How quickly overlapping enemies are eased apart (per second). Higher = stiffer crowds, lower = softer, squishier crowds.
static var enemy_separation_push_strength: float = 14.0
## Overlap allowed for an instant (fraction of the two radii) before the rest is removed in the same frame: the "never morph" limit.
static var max_overlap_fraction: float = 0.12
## Fastest a push may move an enemy (m/s), so a pile-up spreads out over a few frames instead of launching anyone.
static var max_push_speed: float = 9.0

## Physics layer 20 ("enemy_body"); nothing else in the project uses it.
const ENEMY_BODY_LAYER := 1 << 19
const GROUP := &"enemy_body"
const SHAPE_NAME := &"EnemyBody"
const SOLVER_NAME := &"EnemyBodySolver"
const DEFAULT_RADIUS := 0.35
const DEFAULT_HEIGHT := 1.6
const ITERATIONS := 2

static var _solver: Node = null

## Gives `enemy` a solid body. opts: radius, height (fixed size; else measured from the visible meshes when it spawns), bottom (y
## of the body's base, local), pinned (always immovable, e.g. bosses).
static func register(enemy: Node3D, opts: Dictionary = {}) -> void:
	if enemy == null or enemy.has_meta(&"enemy_body"):
		return
	var info := {
		"radius": float(opts.get("radius", -1.0)),
		"height": float(opts.get("height", -1.0)),
		"bottom": float(opts.get("bottom", 0.0)),
		"pinned": bool(opts.get("pinned", false)),
		"sized": false,
	}
	enemy.set_meta(&"enemy_body", info)
	enemy.add_to_group(GROUP)
	_ensure_solver(enemy)
	# Size it once the whole _ready() chain (models, scale, rig tweaks) has run: still before its first move.
	_measure.call_deferred(enemy)

static func _ensure_solver(from: Node) -> void:
	if _solver != null and is_instance_valid(_solver):
		return
	var tree := from.get_tree() if from.is_inside_tree() else Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var s: Node = (load("res://scripts/enemy_body.gd") as GDScript).new()
	s.name = SOLVER_NAME
	_solver = s
	tree.root.add_child.call_deferred(s)

# ---------------------------------------------------------------- sizing

static func _measure(enemy: Node3D) -> void:
	if not is_instance_valid(enemy) or not enemy.is_inside_tree() or not enemy.has_meta(&"enemy_body"):
		return
	var info: Dictionary = enemy.get_meta(&"enemy_body")
	var own_r := _num(enemy, &"body_radius", -1.0)
	var own_h := _num(enemy, &"body_height", -1.0)
	var r: float = own_r if own_r > 0.0 else float(info["radius"])
	var h: float = own_h if own_h > 0.0 else float(info["height"])
	var bottom: float = float(info["bottom"])
	if r <= 0.0 or h <= 0.0:
		var frame := Transform3D(enemy.global_basis.orthonormalized(), enemy.global_position).affine_inverse()
		var acc: Array = []
		_collect(enemy, frame, acc)
		if acc.is_empty():
			if not enemy.is_visible_in_tree():
				return # hidden until it deploys / is summoned: the solver measures it the first frame it shows
			r = DEFAULT_RADIUS if r <= 0.0 else r
			h = DEFAULT_HEIGHT if h <= 0.0 else h
		else:
			var bb: AABB = acc[0]
			var lo := minf(bb.size.x, bb.size.z)
			var hi := maxf(bb.size.x, bb.size.z)
			if r <= 0.0:
				# Most of the narrow side plus a little of the long side: long creatures get a bit more room, and a model whose
				# rest pose has its arms out (Mixamo T-pose) does not get a body as wide as its arm span.
				r = 0.5 * lerpf(lo, hi, 0.25)
				r = maxf(r, minf(bb.size.y * 0.15, 0.5 * hi))
				# Upright walkers: weapons, ice crystals and claws stick out past the torso, so cap the body at a fifth of the height
				# (shoulder width). Bosses keep their full measured size.
				if not bool(info["pinned"]) and bb.size.y >= 1.2 and bb.size.y > 1.5 * lo:
					r = minf(r, 0.2 * bb.size.y)
				r = clampf(r, 0.15, 3.5)
			if h <= 0.0:
				h = maxf(bb.size.y, 0.4)
				bottom = bb.position.y
	info["radius"] = r
	info["height"] = h
	info["bottom"] = bottom
	info["sized"] = true
	_make_shape(enemy, info)

static func _collect(node: Node, frame: Transform3D, acc: Array) -> void:
	if node.name == &"EnemyHealthBar" or node is CPUParticles3D or node is GPUParticles3D or node is Light3D:
		return
	if node is Node3D and not (node as Node3D).visible:
		return
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		var bb: AABB = (frame * mi.global_transform) * mi.get_aabb()
		if bb.size.length() < 30.0: # skip ground decals / telegraph rings that happen to be visible at spawn
			if acc.is_empty():
				acc.append(bb)
			else:
				acc[0] = (acc[0] as AABB).merge(bb)
	for c in node.get_children():
		_collect(c, frame, acc)

static func _make_shape(enemy: Node3D, info: Dictionary) -> void:
	var area := enemy.get_node_or_null(NodePath(SHAPE_NAME)) as Area3D
	if area == null:
		area = Area3D.new()
		area.name = SHAPE_NAME
		area.monitoring = false
		area.monitorable = false
		area.collision_layer = ENEMY_BODY_LAYER
		area.collision_mask = ENEMY_BODY_LAYER
		area.input_ray_pickable = false
		var cs := CollisionShape3D.new()
		cs.shape = CylinderShape3D.new()
		area.add_child(cs)
		enemy.add_child(area)
	var cs2 := area.get_child(0) as CollisionShape3D
	var cyl := cs2.shape as CylinderShape3D
	# The enemy's own scale (e.g. mannequin model_scale) is already in the measured size; undo it so the shape is not scaled twice.
	var k := enemy.global_basis.get_scale()
	var sx := maxf(absf(k.x), 0.001)
	var sy := maxf(absf(k.y), 0.001)
	cyl.radius = float(info["radius"]) * _radius_scale(enemy) / sx
	cyl.height = float(info["height"]) / sy
	cs2.position = Vector3(0.0, (float(info["bottom"]) + float(info["height"]) * 0.5) / sy, 0.0)

# ---------------------------------------------------------------- solver

func _init() -> void:
	process_priority = 1000 # after every enemy has moved this frame
	process_mode = Node.PROCESS_MODE_PAUSABLE

func _exit_tree() -> void:
	if _solver == self:
		_solver = null

static func _num(n: Object, prop: StringName, fallback: float) -> float:
	var v: Variant = n.get(prop)
	return float(v) if v != null else fallback

static func _radius_scale(enemy: Node) -> float:
	return enemy_collision_radius_scale * _num(enemy, &"enemy_collision_radius_scale", 1.0)

func _process(delta: float) -> void:
	if not enemy_collision_enabled or delta <= 0.0:
		return
	var bodies: Array = []
	for n in get_tree().get_nodes_in_group(GROUP):
		var e := n as Node3D
		if e == null or not e.is_inside_tree() or not e.is_visible_in_tree():
			continue
		var info: Dictionary = e.get_meta(&"enemy_body", {})
		if info.is_empty():
			continue
		if not bool(info.get("sized", false)):
			_measure(e)
			if not bool(info.get("sized", false)):
				continue
		var al: Variant = e.get(&"alive")
		if al != null and not bool(al):
			continue
		var own: Variant = e.get(&"enemy_collision_enabled")
		if own != null and not bool(own):
			continue
		if e.has_method(&"_body_active") and not bool(e.call(&"_body_active")):
			continue
		var pinned: bool = bool(info["pinned"]) or (e.has_method(&"_body_pinned") and bool(e.call(&"_body_pinned")))
		# Frozen solid by an Ice blade (Elements turns its processing off): a block of ice, not something to shove.
		pinned = pinned or (not e.is_processing() and not e.is_physics_processing())
		var r: float = float(info["radius"]) * _radius_scale(e)
		var h: float = float(info["height"])
		var gp := e.global_position
		bodies.append({
			"e": e, "r": r, "y0": gp.y + float(info["bottom"]), "h": h,
			"pinned": pinned, "w": 0.0 if pinned else 1.0 / maxf(r * r * h, 0.01),
			"k": _num(e, &"enemy_separation_push_strength", enemy_separation_push_strength),
			"id": e.get_instance_id(),
		})
	if bodies.size() < 2:
		return
	for _it in ITERATIONS:
		if not _solve_once(bodies, delta / float(ITERATIONS)):
			break

## One relaxation pass over every pair. Returns false once nothing overlaps.
func _solve_once(bodies: Array, dt: float) -> bool:
	var count := bodies.size()
	var pos: Array[Vector2] = []
	var push: Array[Vector2] = []
	pos.resize(count)
	push.resize(count)
	for i in count:
		var gp: Vector3 = (bodies[i]["e"] as Node3D).global_position
		pos[i] = Vector2(gp.x, gp.z)
		bodies[i]["y0"] = gp.y + float((bodies[i]["e"] as Node3D).get_meta(&"enemy_body")["bottom"])
		push[i] = Vector2.ZERO
	var any := false
	for i in count:
		var a: Dictionary = bodies[i]
		for j in range(i + 1, count):
			var b: Dictionary = bodies[j]
			if a["pinned"] and b["pinned"]:
				continue
			var reach: float = float(a["r"]) + float(b["r"])
			var d := pos[i] - pos[j]
			if absf(d.x) >= reach or absf(d.y) >= reach:
				continue
			# Upright cylinders: they only touch where their heights overlap.
			if float(a["y0"]) >= float(b["y0"]) + float(b["h"]) or float(b["y0"]) >= float(a["y0"]) + float(a["h"]):
				continue
			var dist := d.length()
			if dist >= reach:
				continue
			any = true
			var dir: Vector2
			if dist > 0.0001:
				dir = d / dist
			else: # spawned on the same spot: split along a fixed, pair-specific direction
				var ang := float((int(a["id"]) * 7919 + int(b["id"]) * 104729) % 6283) * 0.001
				dir = Vector2(cos(ang), sin(ang))
			var overlap := reach - dist
			var k := (float(a["k"]) + float(b["k"])) * 0.5
			var corr := overlap * (1.0 - exp(-maxf(k, 0.0) * dt))
			corr = maxf(corr, overlap - reach * max_overlap_fraction)
			var wa: float = a["w"]
			var wb: float = b["w"]
			var ws := wa + wb
			push[i] += dir * corr * (wa / ws)
			push[j] -= dir * corr * (wb / ws)
	if not any:
		return false
	var cap := max_push_speed * dt
	for i in count:
		var p := push[i]
		if p == Vector2.ZERO:
			continue
		var e: Node3D = bodies[i]["e"]
		if not is_instance_valid(e):
			continue
		var off := Vector3(p.x, 0.0, p.y).limit_length(maxf(cap, float(bodies[i]["r"]) * 0.25))
		apply_push(e, off)
	return true

## Moves `e` by a world-space offset and keeps it on its walkable ground.
static func apply_push(e: Node3D, off: Vector3) -> void:
	if e.has_method(&"_body_push"):
		e.call(&"_body_push", off)
		return
	e.global_position += off
	if e.has_method(&"_clamp_field"):
		e.call(&"_clamp_field")
