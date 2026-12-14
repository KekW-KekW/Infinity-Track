extends Node3D
## Breakable tutorial target: a corrupted power lock (stationary) or a security sentry drone
## (stationary or patrolling). Built entirely in code by tutorial_manager.gd.
## Drones also act as a hazard: touching the player emits `player_touched`.

signal destroyed(target: Node3D)
signal player_touched(target: Node3D)

enum Kind { LOCK, DRONE }

var kind: int = Kind.LOCK
var hp: float = 2.0
var patrol_half_width: float = 0.0
var patrol_speed: float = 2.2
var alive: bool = true

var _home: Vector3
var _time: float = 0.0
var _phase: float = 0.0
## Set by tutorial_manager for drones.
var model_path: String = ""
var model_scale: float = 1.0
var anim_speed: float = 1.0
## Techno statue visual for Stage 2 targets (set by tutorial_manager).
var statue_path: String = ""
var statue_max_height: float = 1.7
var statue_y_offset: float = 0.0
var statue_shake: float = 0.08
var statue_yaw_deg: float = 0.0
var _is_statue: bool = false
var _hit_center_y: float = 1.35
var _body: Node3D
var _base_scale: Vector3 = Vector3.ONE
var _flash_overlay: StandardMaterial3D
var _core_mat: StandardMaterial3D
var _base_emission: Color
var _flash_tween: Tween

func _ready() -> void:
	add_to_group("blade_target")
	_home = position
	_phase = randf() * TAU
	_build_visual()
	if kind == Kind.DRONE:
		_build_hazard_area()

func _build_visual() -> void:
	_core_mat = StandardMaterial3D.new()
	_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.08, 0.09, 0.13)
	dark.metallic = 0.75
	dark.roughness = 0.35

	if kind == Kind.LOCK and statue_path != "" and ResourceLoader.exists(statue_path) and _build_statue():
		return
	if kind == Kind.LOCK:
		_base_emission = Color(2.4, 0.22, 0.18)
		_core_mat.albedo_color = _base_emission
		var stand := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.16
		sm.bottom_radius = 0.24
		sm.height = 1.0
		sm.material = dark
		stand.mesh = sm
		stand.position = Vector3(0.0, 0.5, 0.0)
		add_child(stand)
		var lock_mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.55, 0.55, 0.55)
		bm.material = _core_mat
		lock_mi.mesh = bm
		_body = lock_mi
		_body.position = Vector3(0.0, 1.35, 0.0)
		_body.rotation = Vector3(0.6, 0.8, 0.0)
		add_child(_body)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.42
		tm.outer_radius = 0.5
		tm.material = dark
		ring.mesh = tm
		ring.position = Vector3(0.0, 1.35, 0.0)
		add_child(ring)
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.2, 0.15)
		lamp.light_energy = 1.6
		lamp.omni_range = 3.5
		lamp.position = Vector3(0.0, 1.35, 0.0)
		add_child(lamp)
	else:
		_base_emission = Color(2.4, 0.3, 0.25)
		_core_mat.albedo_color = _base_emission
		var ps: PackedScene = load(model_path) as PackedScene if (model_path != "" and ResourceLoader.exists(model_path)) else null
		if ps != null:
			_body = Node3D.new()
			_body.scale = Vector3.ONE * model_scale
			add_child(_body)
			var inst := ps.instantiate() as Node3D
			_body.add_child(inst)
			_flash_overlay = StandardMaterial3D.new()
			_flash_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_flash_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_flash_overlay.albedo_color = Color(1.0, 0.9, 0.8, 0.0)
			for n in inst.find_children("*", "MeshInstance3D", true, false):
				(n as MeshInstance3D).material_overlay = _flash_overlay
			var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if ap != null and ap.get_animation_list().size() > 0:
				var clip := ap.get_animation_list()[0]
				ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
				ap.play(clip)
				ap.speed_scale = anim_speed
		else:
			var body := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 0.42
			sph.height = 0.84
			sph.material = dark
			body.mesh = sph
			_body = body
			add_child(_body)
			var eye := MeshInstance3D.new()
			var em := SphereMesh.new()
			em.radius = 0.15
			em.height = 0.3
			em.material = _core_mat
			eye.mesh = em
			eye.position = Vector3(0.0, 0.04, 0.34)
			_body.add_child(eye)
			var halo := MeshInstance3D.new()
			var hm := TorusMesh.new()
			hm.inner_radius = 0.5
			hm.outer_radius = 0.58
			hm.material = _core_mat
			halo.mesh = hm
			_body.add_child(halo)
		_base_scale = _body.scale
		var lamp2 := OmniLight3D.new()
		lamp2.light_color = Color(1.0, 0.25, 0.2)
		lamp2.light_energy = 1.2
		lamp2.omni_range = 3.0
		add_child(lamp2)

func _build_statue() -> bool:
	var ps := load(statue_path) as PackedScene
	if ps == null:
		return false
	_is_statue = true
	_base_emission = Color(2.4, 0.22, 0.18)
	_core_mat.albedo_color = _base_emission
	_body = Node3D.new()
	add_child(_body)
	var inst := ps.instantiate() as Node3D
	_body.add_child(inst)
	# Measure the model so it can be clamped to the player's height and sit flush on the floor.
	var box := AABB()
	var first := true
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var local_aabb: AABB = (inst.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
		box = local_aabb if first else box.merge(local_aabb)
		first = false
	var sc := 1.0
	if box.size.y > 0.001:
		sc = minf(1.0, statue_max_height / box.size.y)
	inst.position = Vector3(-(box.position.x + box.size.x * 0.5), -box.position.y, -(box.position.z + box.size.z * 0.5))
	_body.scale = Vector3.ONE * sc
	_body.position = Vector3(0.0, statue_y_offset, 0.0)
	_body.rotation.y = deg_to_rad(statue_yaw_deg)
	_hit_center_y = box.size.y * sc * 0.5 + statue_y_offset
	_flash_overlay = StandardMaterial3D.new()
	_flash_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_overlay.albedo_color = Color(1.0, 0.25, 0.2, 0.0)
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).material_overlay = _flash_overlay
	_base_scale = _body.scale
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.2, 0.15)
	lamp.light_energy = 1.2
	lamp.omni_range = 3.0
	lamp.position = Vector3(0.0, _hit_center_y, 0.9)
	add_child(lamp)
	return true

func _build_hazard_area() -> void:
	var area := Area3D.new()
	area.name = "TouchHazard"
	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.85
	cs.shape = shape
	area.add_child(cs)
	add_child(area)
	area.body_entered.connect(func(body: Node3D) -> void:
		if alive and body is CharacterBody3D:
			player_touched.emit(self)
	)

func _process(delta: float) -> void:
	if not alive:
		return
	_time += delta
	if kind == Kind.LOCK and _is_statue:
		pass
	elif kind == Kind.LOCK:
		if _body != null:
			_body.rotation.y += delta * 1.4
			_body.position.y = 1.35 + sin(_time * 2.0 + _phase) * 0.05
	else:
		var pos := _home
		pos.y += sin(_time * 2.4 * anim_speed + _phase) * 0.12
		if patrol_half_width > 0.0:
			pos.x += sin(_time * patrol_speed * anim_speed / maxf(patrol_half_width, 0.1) + _phase) * patrol_half_width
		position = pos
		if _body != null:
			_body.rotation.y += delta * 1.1 * anim_speed

## Center used for blade reach/cone checks (world space).
func get_hit_center() -> Vector3:
	return global_position + (Vector3(0.0, _hit_center_y, 0.0) if kind == Kind.LOCK else Vector3.ZERO)

func take_hit(damage: float) -> void:
	if not alive:
		return
	preload("res://scripts/data_chips.gd").note_hit(self)
	hp -= damage
	_flash()
	_spark_burst(false)
	if hp <= 0.0:
		_break()

func _flash() -> void:
	if _core_mat == null:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_core_mat.albedo_color = Color(4.0, 4.0, 4.0)
	_flash_tween = create_tween()
	_flash_tween.tween_property(_core_mat, "albedo_color", _base_emission, 0.16)
	if _flash_overlay != null:
		_flash_overlay.albedo_color = Color(1.0, 0.25, 0.2, 0.75)
		if _is_statue:
			# red -> cyan -> clear
			_flash_tween.parallel().tween_property(_flash_overlay, "albedo_color", Color(0.2, 0.95, 1.0, 0.5), 0.08)
			_flash_tween.tween_property(_flash_overlay, "albedo_color:a", 0.0, 0.12)
		else:
			_flash_tween.parallel().tween_property(_flash_overlay, "albedo_color:a", 0.0, 0.18)
	if _is_statue and _body != null:
		var rest := Vector3(0.0, statue_y_offset, 0.0)
		var jit := statue_shake
		var shake := create_tween()
		for i in 4:
			var k := 1.0 - float(i) / 4.0
			shake.tween_property(_body, "position", rest + Vector3(randf_range(-jit, jit) * k, 0.0, randf_range(-jit, jit) * k), 0.03)
		shake.tween_property(_body, "position", rest, 0.03)
	elif _body != null:
		_body.scale = _base_scale * 1.25
		_flash_tween.parallel().tween_property(_body, "scale", _base_scale, 0.16)

func _spark_burst(big: bool) -> void:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 38 if big else 14
	p.lifetime = 0.5
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.5 if big else 3.5
	p.gravity = Vector3(0.0, -7.0, 0.0)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.07, 0.07)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(3.0, 1.4, 0.5)
	qm.material = mat
	p.mesh = qm
	get_parent().add_child(p)
	p.global_position = get_hit_center()
	p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)

func _break() -> void:
	alive = false
	remove_from_group("blade_target")
	_spark_burst(true)
	preload("res://scripts/data_chips.gd").on_enemy_defeated(self)
	destroyed.emit(self)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
