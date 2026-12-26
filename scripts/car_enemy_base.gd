extends Node3D
## Shared enemy plumbing for island_enemy.gd, mannequin_enemy.gd, asylum_enemy.gd and shroom_enemy.gd (same contract as
## mirror_enemy.gd): joins "blade_target" with alive / get_hit_center() / take_hit(); emits defeated(enemy) and hit_player(source);
## drops Data Chips through the global DataChips system on death; flashes on hit. Tunables and `player` are pushed in by the car
## script BEFORE add_child. `enemy_element` ("Fire" / "Water" / "Earth") feeds the Elements autoload (1.5x triangle).
## Subclasses implement _build_placeholder(), _update_enemy(delta) and may override _can_be_hit() / _on_hit().

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D)

const DataChips := preload("res://scripts/data_chips.gd")
const EnemyBody := preload("res://scripts/enemy_body.gd")

## ---- Enemy-to-enemy body collision (enemy_body.gd). A solid upright cylinder that keeps enemies from overlapping each other; it
## is separate from blade hits (blade_target / get_hit_center) and from attacks, which never see it.
## Off = this enemy walks through other enemies (as before).
@export var enemy_collision_enabled: bool = true
## Multiplies the measured body radius (1 = the silhouette's footprint).
@export var enemy_collision_radius_scale: float = 1.0
## How quickly this enemy is eased out of others (per second). Overlap past a small limit is always removed at once.
@export var enemy_separation_push_strength: float = 14.0
## Fixed body size in metres (<= 0 = measured from the model when it spawns).
var body_radius: float = -1.0
var body_height: float = -1.0

## Getting hit makes this enemy hunt the player down: `aggroed` turns true and stays true. Subclasses that chase by range
## should treat `aggroed` as "always in range" (zone_enemy_base.gd does).
@export var aggro_on_hit: bool = true
var aggroed: bool = false

var hp: float = 3.0
var alive: bool = true
var player: Node3D = null
var contact_damage: float = 10.0
var enemy_element: String = ""
## Walkable rectangle (x_min, z_min, x_max, z_max) the enemy is clamped to.
var bounds: Rect2 = Rect2(-5.9, -26.5, 11.8, 43.5)
## Optional model: scene path + height in metres (front +Z, feet at y=0). Empty / missing = code-built placeholder.
var model_path: String = ""
var model_height: float = 1.8
var spark_color: Color = Color(0.7, 2.0, 2.4)

var _t: float = 0.0
var _time: float = 0.0
var _rig: Node3D
var _use_model: bool = false
var _flash_entries: Array = []
var _flash_tween: Tween
var _hit_offset: Vector3 = Vector3(0.0, 1.0, 0.0)

func _ready() -> void:
	add_to_group("blade_target")
	_rig = Node3D.new()
	add_child(_rig)
	_use_model = _attach_model()
	if not _use_model:
		_build_placeholder()
	_on_ready_done()
	EnemyBody.register(self)

func _build_placeholder() -> void:
	pass

## Body collision hooks (see enemy_body.gd). Override for dormant / scripted states.
func _body_active() -> bool:
	return true

func _body_pinned() -> bool:
	return false

## World-space push from a neighbouring enemy; stays on the enemy's own walkable ground through _clamp_field().
func _body_push(offset: Vector3) -> void:
	var par := get_parent() as Node3D
	position += par.global_basis.inverse() * offset if par != null else offset
	_clamp_field()

func _on_ready_done() -> void:
	pass

func _update_enemy(_delta: float) -> void:
	pass

func _can_be_hit() -> bool:
	return true

func _on_hit() -> void:
	pass

# ---------------------------------------------------------------- helpers

func _mat(col: Color, rough: float = 0.5, metal: float = 0.1, emis: Color = Color(0, 0, 0, 1), energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emis
		m.emission_energy_multiplier = energy
	_flash_entries.append({"mat": m, "color": emis, "energy": energy})
	return m

func _neon_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	return m

func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _box(parent: Node3D, size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _mesh(parent, bm, mat, pos)

func _sphere(parent: Node3D, radius: float, mat: Material, pos: Vector3, squash: float = 1.0) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0 * squash
	return _mesh(parent, sm, mat, pos)

func _cyl(parent: Node3D, radius: float, height: float, mat: Material, pos: Vector3, top_radius: float = -1.0) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius
	cm.top_radius = radius if top_radius < 0.0 else top_radius
	cm.height = height
	return _mesh(parent, cm, mat, pos)

func _targetable() -> bool:
	return player != null and is_instance_valid(player) and bool(player.get("controls_enabled"))

func _player_pos() -> Vector3:
	if player != null and is_instance_valid(player):
		return player.global_position
	return Vector3(1.0e6, 0.0, 1.0e6)

func _flat_to_player() -> Vector3:
	var p := _player_pos() - global_position
	p.y = 0.0
	return p

func _face(dir: Vector3, speed: float, delta: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), clampf(speed * delta, 0.0, 1.0))

func _clamp_field() -> void:
	position.x = clampf(position.x, bounds.position.x, bounds.end.x)
	position.z = clampf(position.z, bounds.position.y, bounds.end.y)

func get_hit_center() -> Vector3:
	return global_position + _hit_offset

## Called by a car after a player respawn so nothing is mid-attack.
func reset_to_idle() -> void:
	_t = 0.0

# ---------------------------------------------------------------- optional glb model

func _collect_bounds(node: Node, xf: Transform3D, acc: Array) -> void:
	var cur := xf
	if node is Node3D:
		cur = xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var bb: AABB = cur * (node as MeshInstance3D).get_aabb()
		if acc.is_empty():
			acc.append(bb)
		else:
			acc[0] = (acc[0] as AABB).merge(bb)
	for c in node.get_children():
		_collect_bounds(c, cur, acc)

func _attach_model() -> bool:
	if model_path == "" or not ResourceLoader.exists(model_path):
		return false
	var ps := load(model_path) as PackedScene
	if ps == null:
		return false
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return false
	var acc: Array = []
	_collect_bounds(inst, Transform3D.IDENTITY, acc)
	if acc.is_empty():
		inst.free()
		return false
	var bb: AABB = acc[0]
	var s: float = model_height / maxf(bb.size.y, 0.001)
	var holder := Node3D.new()
	holder.scale = Vector3.ONE * s
	var c := bb.get_center()
	holder.position = -Vector3(c.x, bb.position.y, c.z) * s
	holder.add_child(inst)
	_rig.add_child(holder)
	return true

# ---------------------------------------------------------------- update / damage

func _process(delta: float) -> void:
	if not alive:
		return
	_time += delta
	_t += delta
	_update_enemy(delta)

func take_hit(damage: float) -> void:
	if not alive or not _can_be_hit():
		return
	DataChips.note_hit(self)
	if aggro_on_hit:
		aggroed = true
	hp -= damage
	_flash()
	_spark_burst(false)
	_on_hit()
	if hp <= 0.0:
		_die()

func _flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_method(_apply_flash, 1.0, 0.0, 0.18)

func _apply_flash(v: float) -> void:
	for e in _flash_entries:
		var m := e["mat"] as StandardMaterial3D
		if m == null:
			continue
		var base_c: Color = e["color"]
		var base_e: float = e["energy"]
		m.emission_enabled = true
		m.emission = base_c.lerp(Color(1.0, 1.0, 1.0), v)
		m.emission_energy_multiplier = base_e + v * 3.0

func _spark_burst(big: bool) -> void:
	if get_parent() == null:
		return
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 40 if big else 14
	p.lifetime = 0.55
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.5 if big else 3.5
	p.gravity = Vector3(0.0, -7.0, 0.0)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.08, 0.08)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = spark_color
	qm.material = mat
	p.mesh = qm
	get_parent().add_child(p)
	p.global_position = get_hit_center()
	p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)

func _die() -> void:
	alive = false
	remove_from_group("blade_target")
	_spark_burst(true)
	DataChips.on_enemy_defeated(self)
	defeated.emit(self)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
