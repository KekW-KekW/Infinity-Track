extends Node3D
## Tiny star projectile fired by the Gravity Car's Drift Drones (gravity_enemy.gd).
## Flies in a straight line at a constant velocity chosen so it reaches the spot where the player stood when it was
## fired after exactly `flight_time` seconds (speed = distance / flight_time). Touching the player makes the firing
## drone emit hit_player(self); the car reads `contact_damage` from this node. Everything is pushed in before add_child.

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

func _ready() -> void:
	_star = MeshInstance3D.new()
	_star.mesh = _make_star_mesh(star_size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = star_color
	m.emission_enabled = true
	m.emission = star_color
	m.emission_energy_multiplier = 2.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_star.material_override = m
	_star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_star)
	var l := OmniLight3D.new()
	l.light_color = Color(0.8, 0.7, 1.0)
	l.light_energy = 0.5
	l.omni_range = 2.0
	add_child(l)

func _process(delta: float) -> void:
	_age += delta
	position += velocity * delta
	_star.rotation.z += delta * 9.0
	if player != null and is_instance_valid(player):
		var target := player.global_position + Vector3(0.0, 0.9, 0.0)
		if global_position.distance_to(target) <= hit_radius:
			if shooter != null and is_instance_valid(shooter) and bool(shooter.get("alive")):
				shooter.emit_signal("hit_player", self)
			queue_free()
			return
	if _age > flight_time * 1.8 or global_position.y < -0.2:
		queue_free()

## Flat five-point star in the XY plane.
func _make_star_mesh(size: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = []
	for i in 10:
		var r := size if i % 2 == 0 else size * 0.45
		var a := -PI * 0.5 + TAU * float(i) / 10.0
		pts.append(Vector3(cos(a) * r, sin(a) * r, 0.0))
	for i in 10:
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(pts[i])
		st.add_vertex(pts[(i + 1) % 10])
	return st.commit()
