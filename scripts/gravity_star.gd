extends Node3D
## Star projectile fired by the Gravity Car's Cyber Eyes (gravity_enemy.gd).
## Flies in a straight line at a constant velocity chosen so it reaches the spot the eye locked onto after exactly
## `flight_time` seconds (speed = distance / flight_time). Touching the player makes the firing eye emit hit_player(self); the
## car reads `contact_damage` from this node. It bursts on cargo, hover pads and walls, so cover works. Everything is pushed
## in before add_child. The star is a faceted 3D throwing star with a hot core, a lens-flare halo and a spark trail.

const Mats := preload("res://scripts/gravity_materials.gd")

var velocity: Vector3 = Vector3.ZERO
var flight_time: float = 1.0
var contact_damage: float = 6.0
var hit_radius: float = 0.7
var star_size: float = 0.12
var star_color: Color = Color(1.6, 1.4, 2.4)
var player: Node3D = null
var shooter: Node3D = null

var _age: float = 0.0
var _star: MeshInstance3D
var _done: bool = false

static var _perf_assets: Dictionary = {}

## Mesh, materials and shader are built once per star colour and size, then shared by every star that is fired.
func _assets() -> Dictionary:
	var key := "%s|%s" % [star_color, star_size]
	if _perf_assets.has(key):
		return _perf_assets[key]
	var a := {}
	a["mesh"] = _make_star_mesh(star_size)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(clampf(star_color.r, 0.0, 1.0), clampf(star_color.g, 0.0, 1.0), clampf(star_color.b, 0.0, 1.0))
	m.metallic = 0.6
	m.roughness = 0.25
	m.emission_enabled = true
	m.emission = star_color
	m.emission_energy_multiplier = 2.2
	a["mat"] = m
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE * star_size * 9.0
	a["halo_mesh"] = qm
	a["halo_mat"] = Mats.halo(star_color, 1.3)
	var pm := QuadMesh.new()
	pm.size = Vector2.ONE * star_size * 0.7
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pmat.vertex_color_use_as_albedo = true
	pmat.albedo_color = star_color
	pm.material = pmat
	a["trail_mesh"] = pm
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 1.0, 1.0, 0.9))
	ramp.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	a["ramp"] = ramp
	var bq := QuadMesh.new()
	bq.size = Vector2.ONE * star_size * 0.6
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	bmat.albedo_color = star_color
	bq.material = bmat
	a["burst_mesh"] = bq
	_perf_assets[key] = a
	return a

func _ready() -> void:
	var assets := _assets()
	_star = MeshInstance3D.new()
	_star.mesh = assets["mesh"]
	_star.material_override = assets["mat"]
	_star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_star)
	if velocity.length_squared() > 0.0001:
		var dir := velocity.normalized()
		var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
		_star.basis = Basis.looking_at(dir, up)
	var halo := MeshInstance3D.new()
	halo.mesh = assets["halo_mesh"]
	halo.material_override = assets["halo_mat"]
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)
	var trail := CPUParticles3D.new()
	trail.amount = 18
	trail.lifetime = 0.35
	trail.local_coords = false
	trail.direction = Vector3.ZERO
	trail.spread = 180.0
	trail.initial_velocity_min = 0.1
	trail.initial_velocity_max = 0.5
	trail.gravity = Vector3.ZERO
	trail.scale_amount_min = 0.4
	trail.scale_amount_max = 1.0
	trail.mesh = assets["trail_mesh"]
	trail.color_ramp = assets["ramp"]
	add_child(trail)
	var l := OmniLight3D.new()
	l.light_color = Color(clampf(star_color.r, 0.0, 1.0), clampf(star_color.g, 0.0, 1.0), clampf(star_color.b, 0.0, 1.0))
	l.light_energy = 0.6
	l.omni_range = 2.4
	add_child(l)

func _process(delta: float) -> void:
	if _done:
		return
	_age += delta
	var from := global_position
	position += velocity * delta
	_star.rotate_object_local(Vector3(0.0, 0.0, 1.0), delta * 11.0)
	if player != null and is_instance_valid(player):
		var target := player.global_position + Vector3(0.0, 0.9, 0.0)
		if global_position.distance_to(target) <= hit_radius:
			if shooter != null and is_instance_valid(shooter) and bool(shooter.get("alive")):
				shooter.emit_signal("hit_player", self)
			_burst()
			return
	if _blocked(from, global_position) or global_position.y < -0.2:
		_burst()
		return
	if _age > flight_time * 1.8:
		queue_free()

## True when solid scenery (cargo, a hover pad, the hull) lies between the last two positions.
func _blocked(from: Vector3, to: Vector3) -> bool:
	if not is_inside_tree() or from.distance_squared_to(to) < 0.000001:
		return false
	var q := PhysicsRayQueryParameters3D.create(from, to)
	if player is CollisionObject3D:
		q.exclude = [(player as CollisionObject3D).get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _burst() -> void:
	_done = true
	var parent := get_parent()
	if parent != null:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 1.0
		p.amount = 12
		p.lifetime = 0.35
		p.spread = 180.0
		p.initial_velocity_min = 1.5
		p.initial_velocity_max = 3.5
		p.gravity = Vector3.ZERO
		p.mesh = _assets()["burst_mesh"]
		parent.add_child(p)
		p.global_position = global_position
		p.emitting = true
		get_tree().create_timer(0.8).timeout.connect(p.queue_free)
	queue_free()

## Faceted five-point star: every arm is a ridge that falls away to both rims, front and back.
func _make_star_mesh(size: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = []
	for i in 10:
		var r := size if i % 2 == 0 else size * 0.42
		var a := -PI * 0.5 + TAU * float(i) / 10.0
		pts.append(Vector3(cos(a) * r, sin(a) * r, 0.0))
	for side in [1.0, -1.0]:
		var apex := Vector3(0.0, 0.0, size * 0.3 * float(side))
		for i in 10:
			var a := pts[i]
			var b := pts[(i + 1) % 10]
			var n := (b - apex).cross(a - apex)
			if n.dot(apex) < 0.0:
				var t := a
				a = b
				b = t
				n = -n
			n = n.normalized()
			st.set_normal(n)
			st.add_vertex(apex)
			st.set_normal(n)
			st.add_vertex(a)
			st.set_normal(n)
			st.add_vertex(b)
	return st.commit()
