extends StaticBody3D
## Floating brown Mystery Box for mario_car_1 (original design: weathered brown crate with a glowing teal techno rune, not a "?" block).
## Breaks when Space Nomad slashes it (joins "blade_target": alive / get_hit_center / take_hit) or bumps it from below while jumping,
## and pops out `min_chips`..`max_chips` Data Chips. Pushed in by the car before add_child.

signal broken(box: Node3D)

const DataChips := preload("res://scripts/data_chips.gd")
const SIZE := 1.0

var alive: bool = true
var player: Node3D = null
var min_chips: int = 2
var max_chips: int = 5

var _time: float = 0.0
var _base_y: float = 0.0
var _mesh_root: Node3D

func _ready() -> void:
	add_to_group("blade_target")
	_base_y = position.y
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3.ONE * SIZE
	cs.shape = shape
	add_child(cs)
	_mesh_root = Node3D.new()
	add_child(_mesh_root)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.28, 0.13)
	wood.roughness = 0.85
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.28, 0.16, 0.07)
	trim.roughness = 0.8
	var neon := StandardMaterial3D.new()
	neon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	neon.albedo_color = Color(0.2, 1.8, 1.9)
	_box(Vector3.ONE * SIZE, wood, Vector3.ZERO)
	for sx in [-0.5, 0.5]:
		for sz in [-0.5, 0.5]:
			_box(Vector3(0.1, SIZE + 0.04, 0.1), trim, Vector3(sx, 0.0, sz))
	for sy in [-0.5, 0.5]:
		for sz in [-0.5, 0.5]:
			_box(Vector3(SIZE + 0.04, 0.1, 0.1), trim, Vector3(0.0, sy, sz))
	# Techno rune on all four sides: a ring-and-bar glyph.
	for a in 4:
		var face := Node3D.new()
		face.rotation.y = a * PI * 0.5
		_mesh_root.add_child(face)
		var f := Node3D.new()
		f.position = Vector3(0.0, 0.0, 0.52)
		face.add_child(f)
		_box_in(f, Vector3(0.42, 0.06, 0.03), neon, Vector3(0.0, 0.17, 0.0))
		_box_in(f, Vector3(0.42, 0.06, 0.03), neon, Vector3(0.0, -0.17, 0.0))
		_box_in(f, Vector3(0.06, 0.4, 0.03), neon, Vector3(-0.18, 0.0, 0.0))
		_box_in(f, Vector3(0.06, 0.4, 0.03), neon, Vector3(0.18, 0.0, 0.0))
		_box_in(f, Vector3(0.1, 0.1, 0.03), neon, Vector3.ZERO)
	var l := OmniLight3D.new()
	l.light_color = Color(0.3, 1.0, 1.0)
	l.light_energy = 0.5
	l.omni_range = 3.0
	add_child(l)

func _box(size: Vector3, mat: Material, pos: Vector3) -> void:
	_box_in(_mesh_root, size, mat, pos)

func _box_in(parent: Node3D, size: Vector3, mat: Material, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

func get_hit_center() -> Vector3:
	return global_position

func _physics_process(delta: float) -> void:
	if not alive:
		return
	_time += delta
	position.y = _base_y + sin(_time * 2.0 + _base_y) * 0.06
	_mesh_root.rotation.y = sin(_time * 1.3) * 0.08
	if player == null or not is_instance_valid(player):
		return
	# Bumped from below: head rises into the underside while moving up.
	var pp := player.global_position
	if Vector2(pp.x - global_position.x, pp.z - global_position.z).length() < 0.75:
		var head := pp.y + 1.8
		var bottom := global_position.y - SIZE * 0.5
		var vy: float = (player.get("velocity") as Vector3).y if player.get("velocity") != null else 0.0
		if vy > 0.5 and head >= bottom - 0.15 and head <= bottom + 0.5:
			take_hit(99.0)

func take_hit(_damage: float) -> void:
	if not alive:
		return
	alive = false
	remove_from_group("blade_target")
	var n := randi_range(mini(min_chips, max_chips), maxi(min_chips, max_chips))
	var parent := get_parent()
	for i in n:
		var chip := Node3D.new()
		chip.set_script(load(DataChips.PICKUP_SCRIPT_PATH))
		chip.set("magnet_radius", DataChips.chip_magnet_radius)
		chip.set("is_magenta", i % 2 == 1)
		chip.position = global_position
		parent.add_child(chip)
		var ang := randf() * TAU
		chip.set("burst_velocity", Vector3(cos(ang) * randf_range(1.0, 2.6), randf_range(2.6, 4.2), sin(ang) * randf_range(1.0, 2.6)))
	_shards(parent)
	broken.emit(self)
	queue_free()

func _shards(parent: Node) -> void:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 24
	p.lifetime = 0.8
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0.0, -9.0, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.12, 0.12, 0.12)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.45, 0.28, 0.13)
	bm.material = m
	p.mesh = bm
	parent.add_child(p)
	p.global_position = global_position
	p.emitting = true
	p.get_tree().create_timer(1.2).timeout.connect(p.queue_free)
