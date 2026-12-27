extends Node3D
## Crossbow bolt (quarrel) loosed by the Asylum Crossbowman (enemy_asylum_crossbow, asylum_undead.gd). Flies straight along the lane the
## crossbowman locked on (no homing): sprint or roll out of the lane (a dodge roll passes through it), or slash it out of the air with
## the Laser Light Blade, which deflects it (it joins "blade_target" like jungle_spore.gd; no `hp`, so it gets no health bar).
## Stone stops it: it sticks where it lands and fades. Never counts toward the EXIT.

signal hit_player(source: Node3D)

const PlayerHealth := preload("res://scripts/player_health.gd")

var alive: bool = true
var velocity: Vector3 = Vector3.ZERO
var player: Node3D = null
var contact_damage: float = 12.0
var max_range: float = 46.0
## Who fired it (hit_player is re-emitted as if from the crossbowman, so the car's knock-back points away from the shooter).
var shooter: Node3D = null

var _travel: float = 0.0
var _stuck: float = -1.0
var _trail: MeshInstance3D
var _mats: Array[StandardMaterial3D] = []
var _rq: PhysicsRayQueryParameters3D
## Meshes and materials are the same for every bolt and never changed, so they are built once and shared (no per-shot allocations).
static var _shared: Array = []
static var _trail_mesh: Mesh
static var _trail_mat: StandardMaterial3D
static var _spark_mesh: QuadMesh

func _ready() -> void:
	add_to_group("blade_target")
	_build()
	if velocity.length_squared() > 0.0001:
		look_at(global_position + velocity, Vector3.UP if absf(velocity.normalized().y) < 0.98 else Vector3.RIGHT)

func _mat(c: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	_mats.append(m)
	return m

func _part(mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

## Built along -Z (look_at's forward): ash shaft, square iron head, three leather vanes, and a faint ember streak behind it.
func _build() -> void:
	if not _shared.is_empty():
		for sp in _shared:
			_part(sp[0], sp[1], sp[2], sp[3])
		_trail = MeshInstance3D.new()
		_trail.mesh = _trail_mesh
		_trail.material_override = _trail_mat
		_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_trail.position = Vector3(0, 0, 0.9)
		_trail.rotation = Vector3(PI * 0.5, 0, 0)
		add_child(_trail)
		return
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.012
	shaft.bottom_radius = 0.012
	shaft.height = 0.42
	shaft.radial_segments = 6
	shaft.rings = 1
	_part(shaft, _mat(Color(0.42, 0.3, 0.18), 0.8, 0.0), Vector3(0, 0, 0.0), Vector3(PI * 0.5, 0, 0))
	var head := CylinderMesh.new()
	head.top_radius = 0.0
	head.bottom_radius = 0.028
	head.height = 0.09
	head.radial_segments = 4
	head.rings = 1
	_part(head, _mat(Color(0.32, 0.3, 0.3), 0.45, 0.85), Vector3(0, 0, -0.25), Vector3(-PI * 0.5, 0, 0))
	var vane := BoxMesh.new()
	vane.size = Vector3(0.004, 0.05, 0.11)
	var vm := _mat(Color(0.25, 0.12, 0.08), 0.9, 0.0)
	for i in 3:
		var a := TAU * i / 3.0
		var mi := _part(vane, vm, Vector3(cos(a) * 0.022, sin(a) * 0.022, 0.15), Vector3(0, 0, a + PI * 0.5))
		mi.rotation = Vector3(0, 0, a - PI * 0.5)
	_trail = MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.0
	tm.bottom_radius = 0.022
	tm.height = 1.4
	tm.radial_segments = 6
	tm.rings = 1
	_trail.mesh = tm
	var trm := StandardMaterial3D.new()
	trm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	trm.albedo_color = Color(1.0, 0.45, 0.15, 0.35)
	_trail.material_override = trm
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.position = Vector3(0, 0, 0.9)
	_trail.rotation = Vector3(PI * 0.5, 0, 0)
	add_child(_trail)
	for ch in get_children():
		if ch is MeshInstance3D and ch != _trail:
			var mi3 := ch as MeshInstance3D
			_shared.append([mi3.mesh, mi3.material_override, mi3.position, mi3.rotation])
	_trail_mesh = tm
	_trail_mat = trm

func get_hit_center() -> Vector3:
	return global_position

## Laser Light Blade: knocks the bolt aside (no damage to anyone, no chips).
func take_hit(_damage: float) -> void:
	if not alive:
		return
	alive = false
	remove_from_group("blade_target")
	_spark()
	var away := -velocity.normalized() * 6.0 + Vector3(randf_range(-2.0, 2.0), 4.0, randf_range(-2.0, 2.0))
	velocity = away
	_trail.visible = false
	var tw := create_tween()
	tw.tween_interval(0.5)
	tw.tween_property(self, "scale", Vector3.ONE * 0.01, 0.2)
	tw.tween_callback(queue_free)

func _spark() -> void:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 18
	p.lifetime = 0.4
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -8.0, 0)
	if _spark_mesh == null:
		_spark_mesh = QuadMesh.new()
		_spark_mesh.size = Vector2(0.05, 0.05)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.albedo_color = Color(2.4, 1.4, 0.5)
		_spark_mesh.material = m
	p.mesh = _spark_mesh
	get_parent().add_child(p)
	p.global_position = global_position
	p.emitting = true
	get_tree().create_timer(0.8).timeout.connect(p.queue_free)

func _physics_process(delta: float) -> void:
	if _stuck >= 0.0:
		_stuck += delta
		if _stuck > 4.0:
			queue_free()
		return
	var step := velocity * delta
	if not alive:
		velocity += Vector3(0, -12.0, 0) * delta
		global_position += step
		return
	var from := global_position
	var to := from + step
	# Player: closest approach of this frame's segment to the body's centre line.
	if player != null and is_instance_valid(player) and not PlayerHealth.is_dead:
		var pc := player.global_position + Vector3(0, 0.95, 0)
		var seg := to - from
		var t := clampf((pc - from).dot(seg) / maxf(seg.length_squared(), 0.000001), 0.0, 1.0)
		var near := from + seg * t
		var dv := pc - near
		var flat := Vector2(dv.x, dv.z).length()
		if flat < 0.42 and absf(dv.y) < 0.95 and not PlayerHealth.is_roll_invulnerable():
			hit_player.emit(shooter if shooter != null and is_instance_valid(shooter) else self)
			queue_free()
			return
	# Stone: stick in it.
	var space := get_world_3d().direct_space_state
	if _rq == null:
		_rq = PhysicsRayQueryParameters3D.new()
		_rq.collision_mask = 1
		if player is CollisionObject3D:
			_rq.exclude = [(player as CollisionObject3D).get_rid()]
	_rq.from = from
	_rq.to = to + step.normalized() * 0.2
	var res := space.intersect_ray(_rq)
	if not res.is_empty():
		global_position = (res["position"] as Vector3) - step.normalized() * 0.12
		_stick()
		return
	global_position = to
	_travel += step.length()
	if _travel > max_range:
		queue_free()

func _stick() -> void:
	_stuck = 0.0
	alive = false
	remove_from_group("blade_target")
	_trail.visible = false
	var tw := create_tween()
	tw.tween_interval(3.2)
	tw.tween_property(self, "scale", Vector3.ONE * 0.01, 0.6)
