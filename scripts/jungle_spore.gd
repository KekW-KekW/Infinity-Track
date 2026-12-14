extends Node3D
## Slow toxic spore / thorn bolt fired by the Evil Flower (enemy_evil_flower) in jungle_car_1.
## Flies in a straight line (no homing). The player can dodge it, jump it, or slice it with the
## laser light blade (it joins the "blade_target" group). Walls and cover pop it.

signal hit_player(source: Node3D)

var alive: bool = true
var hp: float = 1.0
var velocity: Vector3 = Vector3.ZERO
var player: Node3D = null

var _life: float = 9.0
var _spin: Node3D

func _ready() -> void:
	add_to_group("blade_target")
	add_to_group("jungle_spore")
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.55, 2.2, 0.35)
	_spin = Node3D.new()
	add_child(_spin)
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.17
	sm.height = 0.34
	sm.material = glow
	core.mesh = sm
	_spin.add_child(core)
	var thorn_mat := StandardMaterial3D.new()
	thorn_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	thorn_mat.albedo_color = Color(2.2, 0.35, 1.6)
	for dir in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var th := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.045
		cm.height = 0.2
		cm.material = thorn_mat
		th.mesh = cm
		var d: Vector3 = dir
		th.position = d * 0.24
		# Cylinder tip points along +Y; rotate it to point along `d`.
		if absf(d.y) > 0.5:
			th.rotation.x = 0.0 if d.y > 0.0 else PI
		elif absf(d.x) > 0.5:
			th.rotation.z = -PI * 0.5 * signf(d.x)
		else:
			th.rotation.x = PI * 0.5 * signf(d.z)
		th.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_spin.add_child(th)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(0.5, 1.0, 0.3)
	lamp.light_energy = 0.9
	lamp.omni_range = 3.5
	lamp.shadow_enabled = false
	add_child(lamp)

func get_hit_center() -> Vector3:
	return global_position

func take_hit(_damage: float) -> void:
	if not alive:
		return
	_pop()

func _process(delta: float) -> void:
	if not alive:
		return
	_life -= delta
	if _life <= 0.0:
		_pop()
		return
	if _spin != null:
		_spin.rotation += Vector3(3.1, 4.3, 0.0) * delta
	var step := velocity * delta
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + step)
	if player is CollisionObject3D:
		q.exclude = [(player as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_pop()
		return
	global_position += step
	if player != null and is_instance_valid(player):
		var to := player.global_position - global_position
		var flat := Vector2(to.x, to.z).length()
		var rel_y := global_position.y - player.global_position.y
		if flat < 0.6 and rel_y > -0.1 and rel_y < 1.9:
			hit_player.emit(self)
			_pop()

func _pop() -> void:
	alive = false
	remove_from_group("blade_target")
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 16
	p.lifetime = 0.45
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0.0, -4.0, 0.0)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.07, 0.07)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(0.7, 2.4, 0.5)
	qm.material = mat
	p.mesh = qm
	get_parent().add_child(p)
	p.global_position = global_position
	p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)
	queue_free()
