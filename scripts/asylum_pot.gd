extends StaticBody3D
## Breakable clay pot / jar of the Undead Asylum car (asylum_car_1). The courtyard builder (asylum_courtyard.gd, _urn()) models
## each urn into its own node of this script, and the car (asylum_car_1.gd, _slash_pots()) breaks it when a Laser Light Blade
## swing reaches it. It is NOT in the "blade_target" group: no health bar, no relic on-hit effects, no click auto-attack, no loot.
## Breaking it: the collider switches off at once (the swing never bounces off a pot it just broke), the urn bursts into curved
## clay pieces cut from its own profile (outer glaze, dark inside, fresh light edges) that fly, tumble, bounce once and lie on the
## floor, a clay-dust puff and grit, a generated clay crash, and a jagged broken base stays standing where it was.
## Tunables are pushed in by the car from its "Undead Asylum - Clay Pots" exports.

const M := preload("res://scripts/asylum_materials.gd")
const Kit := preload("res://scripts/pirate_kit.gd")
const SFX_BUS := &"SFX"

static var _break_stream: AudioStreamWAV
static var _dust_mat: StandardMaterial3D

# ---- tunables (asylum_car_1.gd pushes its exports in) ----
## Slashes it takes to break (each earlier one rocks the pot).
var hits_to_break: int = 1
## Pieces a whole pot bursts into (a pot that is already broken makes about half).
var shard_count: int = 12
## How hard the pieces fly (m/s).
var shard_speed: float = 3.2
## Pull on the flying pieces (m/s^2).
var shard_gravity: float = 13.0
## Seconds the extra pieces stay on the floor before they sink away; the first shards_kept stay for good.
var shard_linger_time: float = 8.0
var shards_kept: int = 5
## Puffs in the dust cloud (0 = none).
var dust_amount: int = 26
## Volume of the crash (SFX bus). 1 = normal.
var break_volume: float = 0.9

# ---- set by the courtyard ----
var alive: bool = true
var kind: int = 0
var size: float = 1.0
var profile: PackedVector2Array
var yaw: float = 0.0
var tint: Color = Color(1, 1, 1)
## Collider size in hall metres (it matches the urn's own outline).
var radius: float = 0.3
var height: float = 1.0
## The courtyard and this pot's entry in its `obstacles` (enemies stop walking round a pot once it is gone).
var court: RefCounted
var obstacle_index: int = -1

const THICK := 0.028
var _hits: int = 0
var _meshes: Array[MeshInstance3D] = []
var _shards: Array[Dictionary] = []
var _shape: CollisionShape3D
var _rng := RandomNumberGenerator.new()
var _wobble_tw: Tween

## Called by the courtyard right after the urn's meshes were committed under this node.
func setup(meshes: Array[MeshInstance3D], prof: PackedVector2Array, kind_: int, sc: float, yaw_: float, tint_: Color) -> void:
	_meshes = meshes
	profile = prof
	kind = kind_
	size = sc
	yaw = yaw_
	tint = tint_
	var rmax := 0.0
	for p in prof:
		rmax = maxf(rmax, p.x)
	radius = rmax * sc
	height = (0.6 if kind == 3 else _top()) * sc # a broken jar: the shell plus the stubby rim shards, not the tall thin ones
	_shape = CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	_shape.shape = sh
	_shape.position = Vector3(0.0, height * 0.5, 0.0)
	add_child(_shape)
	_rng.seed = hash(Vector3i(roundi(position.x * 100.0), roundi(position.y * 100.0), roundi(position.z * 100.0)))
	set_process(false)

func get_hit_center() -> Vector3:
	return to_global(Vector3(0.0, height * 0.5, 0.0))

## A blade hit from `dir` (world, flat). Returns true when this hit broke the pot.
func hit(dir: Vector3) -> bool:
	if not alive:
		return false
	_hits += 1
	if _hits < maxi(hits_to_break, 1):
		_wobble(dir)
		_play(0.45, 1.5)
		return false
	shatter(dir)
	return true

func shatter(dir: Vector3 = Vector3.ZERO) -> void:
	if not alive:
		return
	alive = false
	# Out of the physics world at once, so the same swing's wall check and the player walk straight through.
	collision_layer = 0
	collision_mask = 0
	if _shape != null:
		_shape.set_deferred("disabled", true)
	if court != null and obstacle_index >= 0:
		var obs: Array[Vector3] = court.get("obstacles")
		if obstacle_index < obs.size():
			obs[obstacle_index] = Vector3(1.0e5, 1.0e5, 0.0)
	if _wobble_tw != null and _wobble_tw.is_valid():
		_wobble_tw.kill()
	for mi in _meshes:
		if is_instance_valid(mi):
			mi.queue_free()
	_meshes.clear()
	var push := dir
	push.y = 0.0
	push = push.normalized() if push.length_squared() > 0.0001 else Vector3.ZERO
	_build_stump()
	_spawn_shards(push)
	_spawn_dust()
	_play(break_volume, 1.0)
	set_process(true)

# ---------------------------------------------------------------- profile helpers (urn space, before scale)

func _top() -> float:
	var t := 0.0
	for p in profile:
		t = maxf(t, p.y)
	return t

## Radius of the outline at height y.
func _r_at(y: float) -> float:
	for i in range(1, profile.size()):
		var a := profile[i - 1]
		var b := profile[i]
		if b.y > a.y + 0.0001 and y >= a.y and y <= b.y:
			return lerpf(a.x, b.x, (y - a.y) / (b.y - a.y))
	return profile[profile.size() - 1].x if y > 0.0 else profile[1].x

func _model() -> Basis:
	return Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size)

## Point on the shell at angle a, height y, `inset` in from the glazed outside (pot-local, scaled).
func _shell(a: float, y: float, inset: float) -> Vector3:
	var r := maxf(_r_at(y) - inset, 0.01)
	return _model() * Vector3(cos(a) * r, y, sin(a) * r)

func _shell_normal(a: float, y: float) -> Vector3:
	var dr := (_r_at(y + 0.01) - _r_at(y - 0.01)) / 0.02
	return (Basis(Vector3.UP, yaw) * Vector3(cos(a), -dr, sin(a))).normalized()

# ---------------------------------------------------------------- the break

## The bottom of the urn stays where it stood: its foot, and above it a ring of clay broken off at uneven heights (a jagged,
## sawtooth edge with the dark inside and the light fresh breaks showing).
func _build_stump() -> void:
	var cut := _top() * (0.17 if kind == 3 else 0.2)
	var low := cut * 0.45
	var sp := PackedVector2Array()
	for p in profile:
		if p.y < low:
			sp.append(p)
	sp.append(Vector2(_r_at(low), low))
	if sp.size() < 3:
		return
	var sk := Kit.new()
	sk.xf = Transform3D(_model(), Vector3.ZERO)
	sk.tint = tint
	sk.lathe(M.CLAY, Vector3.ZERO, sp, 16)
	sk.lathe(M.CLAY_IN, Vector3.ZERO, sp, 16)
	sk.tint = Color(1, 1, 1)
	sk.commit(self, true, "PotStump")
	var n := 14
	var tops: Array[float] = []
	for j in n:
		tops.append(cut * (_rng.randf_range(0.95, 1.9) if j % 2 == 0 else _rng.randf_range(0.6, 1.05)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in n:
		var a0 := TAU * j / n
		var a1 := TAU * (j + 1) / n
		var ca: Array[float] = [a0, a1, a1, a0]
		var cy: Array[float] = [low, low, minf(tops[(j + 1) % n], _top() * 0.42), minf(tops[j], _top() * 0.42)]
		_shard_into(st, ca, cy, Vector3.ZERO)
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = "PotStumpRim"
	mi.mesh = st.commit()
	mi.material_override = M.get_mat(M.CLAY)
	add_child(mi)

func _spawn_shards(push: Vector3) -> void:
	var y_cut := _top() * (0.17 if kind == 3 else 0.2)
	var y_top := 0.52 if kind == 3 else _top()
	var rows := 2 if kind == 3 else 3
	var total := maxi(shard_count / 2, 4) if kind == 3 else maxi(shard_count, 4)
	var cols := maxi(3, int(round(float(total) / rows)))
	var gs := global_basis.get_scale().x
	var base_y := global_position.y
	var keep_left := shards_kept
	var mat := M.get_mat(M.CLAY)
	var order: Array[int] = []
	for i in rows * cols:
		order.append(i)
	for i in range(order.size() - 1, 0, -1): # shuffle, so the pieces that stay come from all over the pot
		var j := _rng.randi() % (i + 1)
		var t := order[i]
		order[i] = order[j]
		order[j] = t
	for idx in order:
		var r := idx / cols
		var c := idx % cols
		var cell_a := TAU / cols
		var cell_y := (y_top - y_cut) / rows
		var a0 := cell_a * c + (cell_a * 0.5 if r % 2 == 1 else 0.0)
		var y0 := y_cut + cell_y * r
		# Jagged corners: each piece gets its own slightly skewed outline.
		var ca: Array[float] = []
		var cy: Array[float] = []
		for k in 4:
			var u := 1.0 if k == 1 or k == 2 else 0.0
			var v := 1.0 if k >= 2 else 0.0
			ca.append(a0 + cell_a * (u + _rng.randf_range(-0.16, 0.16)))
			cy.append(clampf(y0 + cell_y * (v + _rng.randf_range(-0.2, 0.2)), y_cut * 0.8, y_top))
		var am := (ca[0] + ca[1] + ca[2] + ca[3]) * 0.25
		var ym := (cy[0] + cy[1] + cy[2] + cy[3]) * 0.25
		var centre := _shell(am, ym, THICK * size * 0.5)
		var mesh := _shard_mesh(ca, cy, centre)
		var mi := MeshInstance3D.new()
		mi.name = "PotShard"
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = centre
		add_child(mi)
		var out := (Basis(Vector3.UP, yaw) * Vector3(cos(am), 0.0, sin(am))).normalized()
		var shell_n := _shell_normal(am, ym) # it lies flat on this face (a shoulder piece is curved up, not just outward)
		var height_t := (ym - y_cut) / maxf(y_top - y_cut, 0.01)
		var spd := shard_speed * _rng.randf_range(0.7, 1.2)
		var vel := out * spd * _rng.randf_range(0.5, 1.0) + push * spd * _rng.randf_range(0.25, 0.65) + Vector3.UP * spd * _rng.randf_range(0.35, 0.75) * (0.6 + height_t * 0.7)
		var keep := keep_left > 0
		keep_left -= 1
		_shards.append({
			"mi": mi, "vel": vel * gs, "axis": Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized(),
			"spin": _rng.randf_range(6.0, 15.0), "state": 0, "t": 0.0, "bounces": 0, "keep": keep,
			"n": shell_n, "floor": base_y, "gs": gs, "q0": Quaternion(), "q1": Quaternion(),
		})

## One curved piece of the shell between the four (angle, height) corners: glazed outside, dark inside, light broken edges.
func _shard_mesh(ca: Array[float], cy: Array[float], centre: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_shard_into(st, ca, cy, centre)
	st.generate_tangents()
	return st.commit()

func _shard_into(st: SurfaceTool, ca: Array[float], cy: Array[float], centre: Vector3) -> void:
	const SUB := 3
	var inset := THICK * size
	var col_out := tint
	var col_in := Color(tint.r * 0.52, tint.g * 0.36, tint.b * 0.28)
	var col_edge := Color(minf(tint.r * 1.08, 1.0), tint.g * 0.86, tint.b * 0.72)
	var rmax := 0.0
	for p in profile:
		rmax = maxf(rmax, p.x)
	var around := maxf(1.0, roundf(TAU * rmax * 1.4))
	var param := func(u: float, v: float) -> Vector2:
		var a := lerpf(lerpf(ca[0], ca[1], u), lerpf(ca[3], ca[2], u), v)
		var y := lerpf(lerpf(cy[0], cy[1], u), lerpf(cy[3], cy[2], u), v)
		return Vector2(a, y)
	var uv_of := func(ay: Vector2) -> Vector2:
		return Vector2(ay.y * 1.4, ay.x / TAU * around)
	# Outside and inside.
	for side in 2:
		var ins := 0.0 if side == 0 else inset
		var sgn := 1.0 if side == 0 else -1.0
		var col := col_out if side == 0 else col_in
		for i in SUB:
			for j in SUB:
				var q: Array[Vector2] = [param.call(float(i) / SUB, float(j) / SUB), param.call(float(i + 1) / SUB, float(j) / SUB), param.call(float(i + 1) / SUB, float(j + 1) / SUB), param.call(float(i) / SUB, float(j + 1) / SUB)]
				var pts: Array[Vector3] = []
				var nrm: Array[Vector3] = []
				for ay in q:
					pts.append(_shell(ay.x, ay.y, ins) - centre)
					nrm.append(_shell_normal(ay.x, ay.y) * sgn)
				_tri(st, pts[0], pts[1], pts[2], nrm[0], nrm[1], nrm[2], uv_of.call(q[0]), uv_of.call(q[1]), uv_of.call(q[2]), col)
				_tri(st, pts[0], pts[2], pts[3], nrm[0], nrm[2], nrm[3], uv_of.call(q[0]), uv_of.call(q[2]), uv_of.call(q[3]), col)
	# Broken edges round the outline.
	var loop: Array[Vector2] = []
	for i in SUB:
		loop.append(Vector2(float(i) / SUB, 0.0))
	for j in SUB:
		loop.append(Vector2(1.0, float(j) / SUB))
	for i in SUB:
		loop.append(Vector2(1.0 - float(i) / SUB, 1.0))
	for j in SUB:
		loop.append(Vector2(0.0, 1.0 - float(j) / SUB))
	for e in loop.size():
		var pa: Vector2 = param.call(loop[e].x, loop[e].y)
		var pb: Vector2 = param.call(loop[(e + 1) % loop.size()].x, loop[(e + 1) % loop.size()].y)
		var o0 := _shell(pa.x, pa.y, 0.0) - centre
		var o1 := _shell(pb.x, pb.y, 0.0) - centre
		var i0 := _shell(pa.x, pa.y, inset) - centre
		var i1 := _shell(pb.x, pb.y, inset) - centre
		var mid := (o0 + o1 + i0 + i1) * 0.25
		var n := (o1 - o0).cross(i0 - o0).normalized()
		if n.dot(mid) < 0.0:
			n = -n
		var e_uv := Vector2(float(e) * 0.05, 0.0)
		_tri(st, o0, o1, i1, n, n, n, e_uv, e_uv + Vector2(0.05, 0), e_uv + Vector2(0.05, 0.03), col_edge)
		_tri(st, o0, i1, i0, n, n, n, e_uv, e_uv + Vector2(0.05, 0.03), e_uv + Vector2(0, 0.03), col_edge)

## One triangle, wound so its front face agrees with the wanted normal (Godot: front normal = (a - c) x (a - b)).
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, col: Color) -> void:
	var face := (a - c).cross(a - b)
	if face.dot(na + nb + nc) < 0.0:
		var tv := b
		b = c
		c = tv
		var tn := nb
		nb = nc
		nc = tn
		var tu := ub
		ub = uc
		uc = tu
	for v in [[a, na, ua], [b, nb, ub], [c, nc, uc]]:
		st.set_color(col)
		st.set_normal(v[1])
		st.set_uv(v[2])
		st.add_vertex(v[0])

func _spawn_dust() -> void:
	if dust_amount <= 0:
		return
	if _dust_mat == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 64
		gt.height = 64
		_dust_mat = StandardMaterial3D.new()
		_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_dust_mat.vertex_color_use_as_albedo = true
		_dust_mat.albedo_texture = gt
		_dust_mat.roughness = 1.0
		_dust_mat.disable_receive_shadows = true
	var p := CPUParticles3D.new()
	p.name = "PotDust"
	p.one_shot = true
	p.amount = dust_amount
	p.lifetime = 1.4
	p.explosiveness = 0.9
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius * 0.8
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.5
	p.gravity = Vector3(0.0, -0.5, 0.0)
	p.damping_min = 1.6
	p.damping_max = 2.6
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.45))
	sc.add_point(Vector2(1.0, 1.5))
	p.scale_amount_curve = sc
	var ramp := Gradient.new()
	var dc := Color(0.5 * tint.r, 0.4 * tint.g, 0.33 * tint.b)
	ramp.set_color(0, Color(dc.r, dc.g, dc.b, 0.42))
	ramp.set_color(1, Color(dc.r, dc.g, dc.b, 0.0))
	p.color_ramp = ramp
	var q := QuadMesh.new()
	q.size = Vector2(0.34, 0.34) * size
	q.material = _dust_mat
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = Vector3(0.0, height * 0.4, 0.0)
	add_child(p)
	p.emitting = true
	# Grit: little clay chips kicked out with the shards.
	var g2 := CPUParticles3D.new()
	g2.name = "PotGrit"
	g2.one_shot = true
	g2.amount = 18
	g2.lifetime = 0.55
	g2.explosiveness = 1.0
	g2.local_coords = false
	g2.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	g2.emission_sphere_radius = radius * 0.6
	g2.direction = Vector3.UP
	g2.spread = 70.0
	g2.initial_velocity_min = 1.6
	g2.initial_velocity_max = 3.4
	g2.gravity = Vector3(0.0, -12.0, 0.0)
	g2.angular_velocity_min = -720.0
	g2.angular_velocity_max = 720.0
	g2.scale_amount_min = 0.5
	g2.scale_amount_max = 1.2
	var bm := BoxMesh.new()
	bm.size = Vector3(0.035, 0.012, 0.028)
	bm.material = M.get_mat(M.CLAY)
	g2.mesh = bm
	g2.color = tint
	g2.position = Vector3(0.0, height * 0.45, 0.0)
	add_child(g2)
	g2.emitting = true
	get_tree().create_timer(2.2).timeout.connect(_free_fx.bind(p, g2))

func _free_fx(a: Node, b: Node) -> void:
	for n in [a, b]:
		if is_instance_valid(n):
			n.queue_free()

func _wobble(dir: Vector3) -> void:
	var local := global_basis.orthonormalized().inverse() * dir
	local.y = 0.0
	if local.length_squared() < 0.0001:
		local = Vector3.FORWARD
	var axis := local.normalized().cross(Vector3.DOWN).normalized()
	if _wobble_tw != null and _wobble_tw.is_valid():
		_wobble_tw.kill()
	_wobble_tw = create_tween()
	_wobble_tw.tween_method(_wobble_step.bind(axis), 0.0, 1.0, 0.45)

## Rocks the urn about its foot: a quick decaying sway away from the blade.
func _wobble_step(t: float, axis: Vector3) -> void:
	var ang := sin(t * TAU * 2.0) * 0.16 * (1.0 - t)
	for mi in _meshes:
		if is_instance_valid(mi):
			mi.basis = Basis(axis, ang)

# ---------------------------------------------------------------- flying pieces

func _process(delta: float) -> void:
	var busy := false
	for s: Dictionary in _shards:
		var mi := s["mi"] as MeshInstance3D
		if not is_instance_valid(mi):
			continue
		var gs: float = s["gs"]
		match int(s["state"]):
			0: # flying
				busy = true
				var v: Vector3 = s["vel"]
				v.y -= shard_gravity * gs * delta
				var p := mi.global_position + v * delta
				var fl := _floor_below(p, float(s["floor"]))
				s["floor"] = fl
				mi.global_position = p
				mi.global_rotate(s["axis"], float(s["spin"]) * delta)
				if p.y <= fl + 0.012 * gs and v.y < 0.0:
					p.y = fl + 0.012 * gs
					mi.global_position = p
					if -v.y > 1.4 * gs and int(s["bounces"]) < 1:
						v = Vector3(v.x * 0.45, -v.y * 0.28, v.z * 0.45)
						s["spin"] = float(s["spin"]) * 0.5
						s["bounces"] = 1
					else:
						s["state"] = 1
						s["t"] = 0.0
						var b := mi.global_basis.orthonormalized()
						var n_now := (b * (s["n"] as Vector3)).normalized()
						var target := Vector3.UP if _rng.randf() < 0.6 else Vector3.DOWN
						var q0 := Quaternion(b)
						s["q0"] = q0
						s["q1"] = (Quaternion(Vector3.UP, _rng.randf() * TAU) * Quaternion(n_now, target) * q0).normalized()
				s["vel"] = v
			1: # settling flat onto the floor
				busy = true
				s["t"] = float(s["t"]) + delta
				var k := clampf(float(s["t"]) / 0.12, 0.0, 1.0)
				var q := (s["q0"] as Quaternion).slerp(s["q1"], k)
				mi.global_transform = Transform3D(Basis(q).scaled(Vector3.ONE * gs), mi.global_position)
				if k >= 1.0:
					s["state"] = 2
					s["t"] = 0.0
			2: # lying there
				if bool(s["keep"]):
					continue
				busy = true
				s["t"] = float(s["t"]) + delta
				if float(s["t"]) > shard_linger_time:
					var f := clampf((float(s["t"]) - shard_linger_time) / 1.2, 0.0, 1.0)
					mi.scale = Vector3.ONE * (1.0 - f * 0.8)
					mi.global_position.y -= 0.05 * gs * delta
					if f >= 1.0:
						mi.queue_free()
	if not busy:
		set_process(false)

## Height of the floor under a flying piece (it may land on a lower floor than the pot stood on, e.g. off the terrace).
func _floor_below(p: Vector3, fallback: float) -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0.0, 0.35, 0.0), p + Vector3(0.0, -6.0, 0.0))
	q.collide_with_areas = false
	var ex: Array[RID] = [get_rid()]
	for i in 3:
		q.exclude = ex
		var r := space.intersect_ray(q)
		if r.is_empty():
			return fallback
		if r["collider"] is StaticBody3D:
			return (r["position"] as Vector3).y
		ex.append(r["rid"]) # a character or an enemy: look past it
	return fallback

# ---------------------------------------------------------------- sound (no pottery audio in the project: generated once)

func _play(volume: float, pitch_mult: float) -> void:
	if volume <= 0.001:
		return
	var a := AudioStreamPlayer3D.new()
	a.stream = _break_sound()
	a.bus = SFX_BUS if AudioServer.get_bus_index(SFX_BUS) != -1 else &"Master"
	a.volume_db = linear_to_db(volume)
	a.pitch_scale = clampf(1.08 / maxf(size, 0.3), 0.8, 1.35) * pitch_mult * randf_range(0.93, 1.07)
	a.unit_size = 6.0
	a.max_distance = 45.0
	a.position = Vector3(0.0, height * 0.4, 0.0)
	add_child(a)
	a.play()
	a.finished.connect(a.queue_free)

## A dull clay crack and the body's short "tonk", a gritty crumble, then the pieces clattering on stone.
static func _break_sound() -> AudioStreamWAV:
	if _break_stream != null:
		return _break_stream
	var rate := 22050
	var n := int(rate * 0.95)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4127
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / rate
		var noise := rng.randf_range(-1.0, 1.0)
		lp += (noise - lp) * 0.35
		lp2 += (noise - lp2) * 0.06
		var crack := (noise * 0.6 + lp * 0.6) * exp(-t * 85.0)
		var body := (sin(TAU * 360.0 * t) * 0.55 + sin(TAU * 690.0 * t + 0.4) * 0.35 + sin(TAU * 1240.0 * t + 1.1) * 0.22) * exp(-t * 30.0)
		var crumble := lp2 * 2.2 * exp(-t * 10.0) * minf(t / 0.01, 1.0)
		buf[i] = crack + body * 0.75 + crumble * 0.45
	for k in 24:
		var start := 0.05 + pow(rng.randf(), 1.5) * 0.72
		var f := rng.randf_range(1300.0, 3900.0)
		var dec := rng.randf_range(55.0, 120.0)
		var amp := rng.randf_range(0.1, 0.36) * (1.0 - start * 0.8)
		var s0 := int(start * rate)
		for j in int(rate * 0.08):
			var i := s0 + j
			if i >= n:
				break
			var tt := float(j) / rate
			buf[i] += amp * exp(-tt * dec) * (sin(TAU * f * tt) * 0.65 + rng.randf_range(-0.35, 0.35))
	var peak := 0.001
	for v in buf:
		peak = maxf(peak, absf(v))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(buf[i] / peak * 0.9, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	_break_stream = w
	return w
