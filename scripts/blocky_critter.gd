extends Node3D
## Blocky Car (blocky_car_1) pen animals: harmless scenery, not enemies (no blade target, no counter, no chips).
##   kind 0: a cream sheep built from clumped wool blocks, slate-grey face, curled horns.
##   kind 1: a russet long-haired cow: shaggy fringe over the eyes and along the flanks, long upswept horns.
## They graze and amble inside `area` (hall-local Rect2 x/z; the pen floor is open ground at y 0). Child of the scaled hall.

const BoxBatch := preload("res://scripts/blocky_box_batch.gd")

var kind: int = 0
var area: Rect2 = Rect2(0, 0, 1, 1)

var _legs: Array[Node3D] = []
var _head: Node3D
var _goal: Vector3
var _wait: float = 0.0
var _phase: float = 0.0
var _graze: float = 0.0
var _move: float = 0.0
var _time: float = 0.0
## Boxes per moving part, merged into one mesh each by _bake() (one draw call per part).
var _pending: Dictionary = {}
static var _shared_mat: StandardMaterial3D

func _ready() -> void:
	_time = randf() * 10.0
	_goal = position
	_wait = randf_range(1.0, 5.0)
	if kind == 0:
		_build_sheep()
	else:
		_build_cow()
	_bake()

func _bake() -> void:
	if _shared_mat == null:
		_shared_mat = StandardMaterial3D.new()
		_shared_mat.vertex_color_use_as_albedo = true
		_shared_mat.vertex_color_is_srgb = true
		_shared_mat.roughness = 0.95
	for part in _pending:
		var b := BoxBatch.new()
		for e in _pending[part]:
			b.add(e[0], e[1], e[2])
		var mi := MeshInstance3D.new()
		mi.mesh = b.commit(_shared_mat)
		(part as Node3D).add_child(mi)
	_pending.clear()

func _m(col: Color, rough: float = 0.95) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	return m

func _b(parent: Node3D, size: Vector3, mat: StandardMaterial3D, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	if not _pending.has(parent):
		_pending[parent] = []
	(_pending[parent] as Array).append([size, Transform3D(Basis.from_euler(rot), pos), mat.albedo_color])

func _leg(pos: Vector3, size: Vector3, mat: Material) -> void:
	var p := Node3D.new()
	p.position = pos
	add_child(p)
	_b(p, size, mat, Vector3(0.0, -size.y * 0.5, 0.0))
	_legs.append(p)

func _build_sheep() -> void:
	var wool := _m(Color(0.86, 0.83, 0.74))
	var wool2 := _m(Color(0.78, 0.75, 0.66))
	var face := _m(Color(0.22, 0.21, 0.22))
	var horn := _m(Color(0.62, 0.55, 0.42), 0.7)
	var hoof := _m(Color(0.16, 0.15, 0.15))
	for x in [-0.2, 0.2]:
		for z in [-0.28, 0.3]:
			_leg(Vector3(x, 0.42, z), Vector3(0.1, 0.42, 0.1), hoof)
	_b(self, Vector3(0.66, 0.46, 0.9), wool, Vector3(0.0, 0.66, 0.0))
	# Clumped fleece.
	var tufts := [Vector3(-0.22, 0.92, -0.25), Vector3(0.18, 0.9, 0.05), Vector3(-0.1, 0.93, 0.3), Vector3(0.25, 0.7, -0.3), Vector3(-0.32, 0.7, 0.12), Vector3(0.05, 0.86, -0.42), Vector3(0.3, 0.74, 0.32)]
	for i in tufts.size():
		_b(self, Vector3(0.26, 0.22, 0.26), wool if i % 2 == 0 else wool2, tufts[i])
	_head = Node3D.new()
	_head.position = Vector3(0.0, 0.8, 0.45)
	add_child(_head)
	_b(_head, Vector3(0.26, 0.28, 0.3), face, Vector3(0.0, 0.0, 0.16))
	_b(_head, Vector3(0.3, 0.12, 0.2), wool, Vector3(0.0, 0.16, 0.08))
	for sx in [-1.0, 1.0]:
		_b(_head, Vector3(0.12, 0.05, 0.06), face, Vector3(0.18 * sx, 0.05, 0.12))
		_b(_head, Vector3(0.08, 0.14, 0.14), horn, Vector3(0.15 * sx, 0.1, 0.02))
		_b(_head, Vector3(0.08, 0.08, 0.12), horn, Vector3(0.17 * sx, -0.02, 0.1))
		_b(_head, Vector3(0.025, 0.04, 0.02), _m(Color(0.95, 0.85, 0.4), 0.4), Vector3(0.08 * sx, 0.03, 0.31))

func _build_cow() -> void:
	var coat := _m(Color(0.58, 0.3, 0.15))
	var coat2 := _m(Color(0.47, 0.23, 0.11))
	var muzzle := _m(Color(0.32, 0.22, 0.18))
	var horn := _m(Color(0.86, 0.8, 0.66), 0.6)
	var tip := _m(Color(0.25, 0.22, 0.2), 0.6)
	var hoof := _m(Color(0.14, 0.1, 0.08))
	for x in [-0.26, 0.26]:
		for z in [-0.42, 0.42]:
			_leg(Vector3(x, 0.62, z), Vector3(0.17, 0.62, 0.17), hoof)
	_b(self, Vector3(0.82, 0.66, 1.3), coat, Vector3(0.0, 0.98, 0.0))
	# Shaggy fringe along the flanks and belly.
	for i in 6:
		var z := -0.55 + i * 0.22
		for sx in [-1.0, 1.0]:
			_b(self, Vector3(0.06, 0.34, 0.2), coat2 if i % 2 == 0 else coat, Vector3(0.42 * sx, 0.68, z), Vector3(0.0, 0.0, 0.12 * sx))
	_b(self, Vector3(0.6, 0.12, 1.1), coat2, Vector3(0.0, 0.62, 0.0))
	_b(self, Vector3(0.1, 0.5, 0.1), coat2, Vector3(0.0, 0.78, -0.68), Vector3(0.25, 0.0, 0.0))
	_head = Node3D.new()
	_head.position = Vector3(0.0, 1.06, 0.62)
	add_child(_head)
	_b(_head, Vector3(0.42, 0.4, 0.42), coat, Vector3(0.0, 0.0, 0.22))
	_b(_head, Vector3(0.44, 0.18, 0.1), coat2, Vector3(0.0, 0.1, 0.44)) # forelock over the eyes
	_b(_head, Vector3(0.32, 0.2, 0.16), muzzle, Vector3(0.0, -0.12, 0.46))
	for sx in [-1.0, 1.0]:
		_b(_head, Vector3(0.3, 0.07, 0.08), horn, Vector3(0.33 * sx, 0.14, 0.2), Vector3(0.0, 0.0, 0.25 * sx))
		_b(_head, Vector3(0.07, 0.2, 0.07), horn, Vector3(0.5 * sx, 0.28, 0.2), Vector3(0.0, 0.0, -0.3 * sx))
		_b(_head, Vector3(0.06, 0.08, 0.06), tip, Vector3(0.54 * sx, 0.42, 0.2), Vector3(0.0, 0.0, -0.3 * sx))
		_b(_head, Vector3(0.14, 0.06, 0.08), coat2, Vector3(0.25 * sx, 0.02, 0.18))

func _process(delta: float) -> void:
	_time += delta
	var to := _goal - position
	to.y = 0.0
	if _wait > 0.0:
		_wait -= delta
		_move = maxf(_move - delta * 3.0, 0.0)
		_graze = minf(_graze + delta * 1.5, 1.0)
		if _wait <= 0.0:
			_goal = Vector3(randf_range(area.position.x, area.end.x), position.y, randf_range(area.position.y, area.end.y))
	elif to.length() < 0.15:
		_wait = randf_range(3.0, 8.0)
	else:
		_graze = maxf(_graze - delta * 2.5, 0.0)
		_move = minf(_move + delta * 3.0, 1.0)
		var spd := 0.45 if kind == 0 else 0.35
		position += to.normalized() * spd * delta * _move
		rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), clampf(delta * 2.0, 0.0, 1.0))
	_phase += delta * 6.0 * _move
	for i in _legs.size():
		_legs[i].rotation.x = sin(_phase + (PI if i == 1 or i == 2 else 0.0)) * 0.4 * _move
	if _head != null:
		_head.rotation.x = lerpf(0.0, 0.75, _graze) + sin(_time * 5.0) * 0.04 * _graze
		_head.rotation.y = sin(_time * 0.4) * 0.2 * (1.0 - _graze)
