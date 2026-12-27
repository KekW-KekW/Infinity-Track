extends Node3D
## Treasure Car mimic (treasure_car_1): a bio-mechanical chest with a gaping, fanged mouth, a lolling tongue, glaring pink eyes and
## articulated mechanical spider legs, built entirely in code (grounded 3D model, matches the Mimic reference picture).
## Behaviour: chases on its legs -> crouches (glowing telegraph) -> lunges/bites -> recovers (vulnerable window).
## Joins "blade_target" (alive / get_hit_center() / take_hit()). Tunables are set by treasure_car_1.gd BEFORE add_child.
## Optional custom model (replaces the code-built chest; front +Z, feet at y=0, ~1.2m tall): res://assets/enemies/treasure_mimic.glb

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D)

enum State { CHASE, TELEGRAPH, LUNGE, RECOVER }

const DataChips := preload("res://scripts/data_chips.gd")
const MODEL_PATH := "res://assets/enemies/treasure_mimic.glb"
const MODEL_HEIGHT := 1.2
## Floor area the Mimic stays inside (car-local metres). treasure_car_1.gd sets these from its hall size (vault_car_scale).
var field_x_limit: float = 5.9
var field_z_min: float = -26.5
var field_z_max: float = 17.0
const GOLD := Color(2.3, 1.6, 0.4)

var hp: float = 5.0
var max_hp: float = 5.0
var alive: bool = true
var player: Node3D = null
var contact_damage: float = 15.0
var move_speed: float = 3.2
var lunge_cooldown: float = 1.6
var lunge_speed: float = 11.0
## Uniform size multiplier pushed in by the car (mimic_scale).
var model_scale: float = 1.5
## Optional Callable(x: float, z: float) -> float giving the floor height under the Mimic (lets it step down off the pedestal).
var ground_fn: Callable = Callable()

var state: int = State.CHASE
var _t: float = 0.0
var _time: float = 0.0
var _scaler: Node3D
var _rig: Node3D
var _lid: Node3D
var _tongue: Node3D
var _use_model: bool = false
## true: spring straight into the telegraph (ambush from a dormant chest) instead of chasing first.
var start_ambush: bool = false
var _struck: bool = false
var _lunge_dir: Vector3 = Vector3.FORWARD
var _flash_entries: Array = []
var _flash_tween: Tween
var _tongue_mat: StandardMaterial3D
var _flesh_mat: StandardMaterial3D
var _eye_mat: StandardMaterial3D
var _mouth_light: OmniLight3D
var _legs: Array = []

## Body collision (enemy_body.gd): sized from the model once _ready() is done; pushes go through _clamp_field().
const EnemyBody := preload("res://scripts/enemy_body.gd")

func _ready() -> void:
	add_to_group("blade_target")
	EnemyBody.register(self)
	max_hp = maxf(max_hp, hp)
	_scaler = Node3D.new()
	_scaler.scale = Vector3.ONE * maxf(model_scale, 0.1)
	add_child(_scaler)
	_rig = Node3D.new()
	_scaler.add_child(_rig)
	_use_model = _attach_model()
	if not _use_model:
		_build_chest_mimic()
	_add_blob_shadow()
	_t = 0.0
	if start_ambush:
		state = State.TELEGRAPH
	_snap_to_ground()

# ---------------------------------------------------------------- build

func _mat(col: Color, rough: float = 0.5, metal: float = 0.3, emis: Color = Color(0, 0, 0, 1), energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emis
		m.emission_energy_multiplier = energy
	_flash_entries.append({"mat": m, "color": emis if energy > 0.0 else Color(0, 0, 0, 1), "energy": energy})
	return m

func _put(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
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
	return _put(parent, bm, mat, pos)

func _sphere(parent: Node3D, radius: float, mat: Material, pos: Vector3, squash: float = 1.0) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0 * squash
	sm.radial_segments = 16
	sm.rings = 8
	return _put(parent, sm, mat, pos)

func _cyl(parent: Node3D, radius: float, height: float, mat: Material, pos: Vector3, top_radius: float = -1.0) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius
	cm.top_radius = radius if top_radius < 0.0 else top_radius
	cm.height = height
	cm.radial_segments = 14
	return _put(parent, cm, mat, pos)

func _capsule(parent: Node3D, radius: float, length: float, mat: Material, pos: Vector3) -> MeshInstance3D:
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = length
	var mi := _put(parent, cm, mat, pos)
	mi.rotation.x = PI * 0.5 # lie along Z
	return mi

## Box stretched between two points (long axis = local Z).
func _limb(parent: Node3D, a: Vector3, b: Vector3, thick: float, mat: Material) -> MeshInstance3D:
	var d := b - a
	var mi := _box(parent, Vector3(thick, thick, maxf(d.length(), 0.01)), mat, (a + b) * 0.5)
	var dn := d.normalized()
	var up := Vector3.UP if absf(dn.y) < 0.98 else Vector3.RIGHT
	mi.basis = Basis.looking_at(dn, up)
	return mi

## Fang: a cone. Tip up by default; flip = true points the tip down.
func _fang(parent: Node3D, pos: Vector3, h: float, r: float, mat: Material, flip: bool) -> void:
	var mi := _cyl(parent, r, h, mat, pos + Vector3(0.0, (-h * 0.5 if flip else h * 0.5), 0.0), 0.0)
	if flip:
		mi.rotation.x = PI

func _add_blob_shadow() -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.0, 0.0, 0.0, 0.42)
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 0.01
	cm.radial_segments = 20
	var mi := _put(_scaler, cm, m, Vector3(0.0, 0.012, 0.0))
	mi.scale = Vector3(1.0, 1.0, 0.8)

func _build_chest_mimic() -> void:
	var wood := _mat(Color(0.34, 0.19, 0.09), 0.8, 0.05)
	var wood_dark := _mat(Color(0.2, 0.11, 0.06), 0.85, 0.05)
	var steel := _mat(Color(0.56, 0.58, 0.62), 0.38, 0.85)
	var steel_dark := _mat(Color(0.26, 0.27, 0.3), 0.5, 0.8)
	var gold := _mat(Color(0.88, 0.67, 0.2), 0.3, 0.9, GOLD, 0.18)
	var tooth := _mat(Color(0.94, 0.88, 0.7), 0.35, 0.0)
	var cable := _mat(Color(0.09, 0.09, 0.11), 0.6, 0.3)
	var cable_red := _mat(Color(0.5, 0.05, 0.05), 0.6, 0.1)
	_flesh_mat = _mat(Color(0.5, 0.08, 0.15), 0.45, 0.0, Color(1.0, 0.12, 0.25), 0.9)
	_tongue_mat = _mat(Color(0.78, 0.22, 0.32), 0.35, 0.0, Color(1.0, 0.25, 0.4), 0.6)
	_eye_mat = _mat(Color(0.2, 0.02, 0.08), 0.3, 0.0, Color(1.0, 0.25, 0.7), 2.6)
	# --- chest body: rusty wood box, steel belts, gold corner posts with bolts.
	_box(_rig, Vector3(1.3, 0.62, 0.95), wood, Vector3(0.0, 0.51, 0.0))
	_box(_rig, Vector3(1.36, 0.08, 1.01), steel_dark, Vector3(0.0, 0.24, 0.0))
	_box(_rig, Vector3(1.34, 0.1, 0.99), steel, Vector3(0.0, 0.45, 0.0))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var px: float = sx
			var pz: float = sz
			_box(_rig, Vector3(0.15, 0.68, 0.15), gold, Vector3(px * 0.62, 0.51, pz * 0.43))
			_sphere(_rig, 0.035, steel, Vector3(px * 0.62, 0.7, pz * 0.43 + pz * 0.08))
			_sphere(_rig, 0.035, steel, Vector3(px * 0.62, 0.34, pz * 0.43 + pz * 0.08))
	for sx2 in [-0.25, 0.25]:
		_box(_rig, Vector3(0.1, 0.62, 0.02), steel, Vector3(sx2, 0.51, 0.485))
	_box(_rig, Vector3(0.22, 0.2, 0.03), gold, Vector3(0.0, 0.58, 0.49)) # front lock plate
	_box(_rig, Vector3(0.05, 0.1, 0.04), steel_dark, Vector3(0.0, 0.57, 0.5))
	# --- exposed machinery on the flanks: gears, a torn panel, cables.
	var gear := _cyl(_rig, 0.13, 0.05, gold, Vector3(-0.67, 0.5, 0.12))
	gear.rotation.z = PI * 0.5
	var gear2 := _cyl(_rig, 0.08, 0.05, steel, Vector3(-0.67, 0.36, -0.06))
	gear2.rotation.z = PI * 0.5
	_box(_rig, Vector3(0.04, 0.3, 0.4), steel_dark, Vector3(0.66, 0.5, -0.1))
	for i in 3:
		_limb(_rig, Vector3(0.68, 0.38 + i * 0.07, -0.25), Vector3(0.72, 0.28 + i * 0.1, 0.08), 0.022, cable_red if i == 1 else cable)
	# --- open mouth: flesh interior with a glow light.
	_box(_rig, Vector3(1.12, 0.05, 0.78), _flesh_mat, Vector3(0.0, 0.81, 0.0))
	_mouth_light = OmniLight3D.new()
	_mouth_light.light_color = Color(1.0, 0.25, 0.45)
	_mouth_light.light_energy = 0.9
	_mouth_light.omni_range = 3.2
	_mouth_light.position = Vector3(0.0, 1.0, 0.1)
	_rig.add_child(_mouth_light)
	# lower teeth: front row + both sides, with two big corner fangs.
	for i in 9:
		var x := -0.54 + i * 0.135
		var big := i == 1 or i == 7
		_fang(_rig, Vector3(x, 0.83, 0.4), 0.36 if big else (0.13 if i % 2 == 0 else 0.2), 0.045 if big else 0.032, tooth, false)
	for side in [-1.0, 1.0]:
		var sd: float = side
		for j in 5:
			_fang(_rig, Vector3(sd * 0.56, 0.83, -0.28 + j * 0.15), 0.12 + 0.05 * (j % 2), 0.03, tooth, false)
	# --- tongue: two capsule segments, animated.
	_tongue = Node3D.new()
	_tongue.position = Vector3(0.0, 0.88, -0.05)
	_rig.add_child(_tongue)
	_capsule(_tongue, 0.085, 0.5, _tongue_mat, Vector3(0.0, 0.0, 0.27))
	var tip := Node3D.new()
	tip.position = Vector3(0.0, 0.0, 0.52)
	tip.rotation.x = 0.55
	_tongue.add_child(tip)
	_capsule(tip, 0.07, 0.36, _tongue_mat, Vector3(0.0, 0.0, 0.17))
	# --- lid: hinged barrel with gold straps; underside carries the eyes, brow and upper teeth.
	_lid = Node3D.new()
	_lid.position = Vector3(0.0, 0.83, -0.47)
	_rig.add_child(_lid)
	var dome := Node3D.new()
	dome.position = Vector3(0.0, 0.0, 0.475)
	dome.scale = Vector3(1.0, 0.62, 1.0)
	_lid.add_child(dome)
	var barrel := _cyl(dome, 0.475, 1.3, wood, Vector3.ZERO)
	barrel.rotation.z = PI * 0.5
	for bx in [-0.5, 0.5]:
		var band := _cyl(dome, 0.49, 0.14, gold, Vector3(bx, 0.0, 0.0))
		band.rotation.z = PI * 0.5
	for ex in [-0.66, 0.66]:
		var cap := _cyl(dome, 0.46, 0.05, steel, Vector3(ex, 0.0, 0.0))
		cap.rotation.z = PI * 0.5
	_box(_lid, Vector3(1.12, 0.03, 0.84), _flesh_mat, Vector3(0.0, -0.01, 0.48)) # underside flesh
	for ex2 in [-0.29, 0.29]:
		_sphere(_lid, 0.075, _eye_mat, Vector3(ex2, -0.05, 0.66))
	for ex3 in [-1.0, 1.0]:
		var brow := _box(_lid, Vector3(0.24, 0.05, 0.06), steel_dark, Vector3(ex3 * 0.29, -0.0, 0.76))
		brow.rotation.z = ex3 * 0.35
	_box(_lid, Vector3(0.3, 0.025, 0.2), steel, Vector3(0.0, -0.03, 0.85)) # underside latch plate
	for i in 9:
		var ux := -0.54 + i * 0.135
		var ubig := i == 1 or i == 7
		_fang(_lid, Vector3(ux, -0.02, 0.9), 0.36 if ubig else (0.14 if i % 2 == 0 else 0.22), 0.045 if ubig else 0.032, tooth, true)
	for side2 in [-1.0, 1.0]:
		var sd2: float = side2
		for j2 in 5:
			_fang(_lid, Vector3(sd2 * 0.56, -0.02, 0.25 + j2 * 0.15), 0.12 + 0.05 * (j2 % 2), 0.03, tooth, true)
	# lid straps + cables to the body
	_limb(_rig, Vector3(-0.5, 0.88, -0.42), Vector3(-0.48, 0.7, -0.3), 0.03, cable)
	_limb(_rig, Vector3(0.5, 0.88, -0.42), Vector3(0.52, 0.66, -0.34), 0.03, cable_red)
	# --- six articulated mechanical spider legs (gold armour on the thigh, steel shin, three claws).
	var joint := steel
	var z_slots := [-0.28, 0.0, 0.28]
	for side3 in [-1.0, 1.0]:
		var s: float = side3
		for k in 3:
			var zs: float = z_slots[k]
			var zdir: float = [-1.0, 0.0, 1.0][k]
			var leg := Node3D.new()
			leg.position = Vector3(s * 0.62, 0.5, zs)
			_rig.add_child(leg)
			var knee := Vector3(s * 0.46, 0.42, zdir * 0.2)
			var foot := Vector3(s * 0.88, -0.5, zdir * 0.62)
			_sphere(leg, 0.09, gold, Vector3.ZERO)
			_limb(leg, Vector3.ZERO, knee, 0.1, gold)
			_sphere(leg, 0.075, joint, knee)
			_limb(leg, knee, foot, 0.065, steel)
			_limb(leg, knee * 0.5 + Vector3(0.0, 0.02, 0.0), knee * 0.5 + (foot - knee) * 0.25, 0.04, steel_dark)
			for c in 3:
				var claw_dir := (float(c) - 1.0) * 0.07
				var claw := _cyl(leg, 0.025, 0.2, steel, foot + Vector3(s * 0.04, 0.0, claw_dir * 2.0 + zdir * 0.04), 0.0)
				claw.rotation.x = PI
				claw.position.y = foot.y + 0.1
			_legs.append({"node": leg, "phase": float(k) * 2.1 + (0.0 if s < 0.0 else PI), "side": s})

func _collect_bounds(node: Node, xf: Transform3D, acc: Array) -> void:
	var t := xf
	if node is Node3D:
		t = xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		acc.append(t * (node as MeshInstance3D).mesh.get_aabb())
	for c in node.get_children():
		_collect_bounds(c, t, acc)

func _attach_model() -> bool:
	if not ResourceLoader.exists(MODEL_PATH):
		return false
	var ps := load(MODEL_PATH) as PackedScene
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
	for i in range(1, acc.size()):
		bb = bb.merge(acc[i])
	var s := MODEL_HEIGHT / maxf(bb.size.y, 0.001)
	var holder := Node3D.new()
	holder.scale = Vector3.ONE * s
	var c := bb.get_center()
	holder.position = -Vector3(c.x, bb.position.y, c.z) * s
	holder.add_child(inst)
	_rig.add_child(holder)
	return true

# ---------------------------------------------------------------- helpers

func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, 0.7 * maxf(model_scale, 0.1), 0.0)

func _flat_to_player() -> Vector3:
	if player == null:
		return Vector3.ZERO
	var d := player.global_position - global_position
	d.y = 0.0
	return d

func _face(dir: Vector3, speed: float, delta: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	var target := atan2(dir.x, dir.z)
	rotation.y = lerp_angle(rotation.y, target, clampf(speed * delta, 0.0, 1.0))

func _clamp_field() -> void:
	position.x = clampf(position.x, -field_x_limit, field_x_limit)
	position.z = clampf(position.z, field_z_min, field_z_max)

func _snap_to_ground() -> void:
	if ground_fn.is_valid():
		position.y = float(ground_fn.call(position.x, position.z))

func _set_lid(angle_deg: float) -> void:
	if _lid != null:
		_lid.rotation.x = deg_to_rad(-angle_deg)

func _set_glow(k: float) -> void:
	if _flash_tween != null and _flash_tween.is_running():
		return # let the hit-flash play out
	if _tongue_mat != null:
		_tongue_mat.emission_energy_multiplier = 0.6 + 2.4 * k
	if _flesh_mat != null:
		_flesh_mat.emission_energy_multiplier = 0.9 + 2.2 * k
	if _eye_mat != null:
		_eye_mat.emission_energy_multiplier = 2.6 + 3.0 * k
	if _mouth_light != null:
		_mouth_light.light_energy = 0.9 + 1.6 * k

func _animate_legs(walking: bool, delta: float = 1.0 / 60.0) -> void:
	var ease_k := 1.0 - pow(0.7, delta * 60.0) # was a fixed 0.3 per frame: now the same easing at any frame rate
	for l in _legs:
		var n := l["node"] as Node3D
		if walking:
			var w := sin(_time * 9.0 + float(l["phase"]))
			n.rotation.y = w * 0.3
			n.position.y = 0.5 + maxf(0.0, w) * 0.07
		else:
			n.rotation.y = lerpf(n.rotation.y, 0.0, ease_k)
			n.position.y = lerpf(n.position.y, 0.5, ease_k)

func _process(delta: float) -> void:
	if not alive:
		return
	_time += delta
	_t += delta
	var to := _flat_to_player()
	var reach := 1.1 * maxf(model_scale, 0.1)
	match state:
		State.CHASE:
			_face(to, 8.0, delta)
			var dist := to.length()
			if dist > reach:
				position += to.normalized() * move_speed * delta
			# Skitter on the legs + chomp while moving; the tongue wags.
			_rig.position.y = absf(sin(_time * 9.0)) * 0.07
			_set_lid(48.0 + 14.0 * sin(_time * 7.0))
			_animate_legs(true, delta)
			_set_glow(0.0)
			if _tongue != null:
				_tongue.rotation.x = 0.1 * sin(_time * 5.0)
			if _t >= lunge_cooldown and dist < 5.5:
				state = State.TELEGRAPH
				_t = 0.0
		State.TELEGRAPH:
			_face(to, 12.0, delta)
			_rig.position.y = 0.0
			var k := minf(_t / 0.5, 1.0)
			_rig.scale = Vector3(1.0 + 0.1 * _t, 1.0 - 0.18 * k, 1.0 + 0.1 * _t)
			_set_lid(48.0 + 30.0 * k)
			_animate_legs(false, delta)
			_set_glow(k)
			if _tongue != null:
				_tongue.rotation.x = -0.2 * k
			if _t >= 0.5:
				_lunge_dir = to.normalized() if to.length_squared() > 0.0001 else Vector3.FORWARD
				_struck = false
				state = State.LUNGE
				_t = 0.0
				_rig.scale = Vector3.ONE
		State.LUNGE:
			position += _lunge_dir * lunge_speed * delta
			_rig.position.y = sin(clampf(_t / 0.35, 0.0, 1.0) * PI) * 0.9
			_set_lid(86.0 - 40.0 * clampf(_t / 0.3, 0.0, 1.0)) # the bite snaps shut at the end of the lunge
			if not _struck and player != null and global_position.distance_to(player.global_position) < 1.15 * maxf(model_scale, 0.1) + 0.3:
				_struck = true
				hit_player.emit(self)
			if _t >= 0.35:
				state = State.RECOVER
				_t = 0.0
				_rig.position.y = 0.0
		State.RECOVER:
			_set_lid(36.0)
			_animate_legs(false, delta)
			_set_glow(0.0)
			if _t >= 0.9:
				state = State.CHASE
				_t = 0.0
	_clamp_field()
	_snap_to_ground()

func take_hit(damage: float) -> void:
	if not alive:
		return
	DataChips.note_hit(self)
	hp -= damage
	_flash()
	_spark_burst(false)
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
		if base_e <= 0.0 and v <= 0.0:
			continue
		m.emission_enabled = true
		m.emission = base_c.lerp(Color(1.0, 1.0, 1.0), v)
		m.emission_energy_multiplier = base_e + v * 3.0

static var _spark_mesh: BoxMesh # shared by every burst (perf: no per-hit mesh/material allocation)

func _spark_burst(big: bool) -> void:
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
	if _spark_mesh == null:
		_spark_mesh = BoxMesh.new()
		_spark_mesh.size = Vector3(0.08, 0.08, 0.08)
		var mm := StandardMaterial3D.new()
		mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mm.albedo_color = GOLD
		_spark_mesh.material = mm
	p.mesh = _spark_mesh
	get_parent().add_child(p)
	p.global_position = get_hit_center()
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)

func _die() -> void:
	alive = false
	remove_from_group("blade_target")
	_spark_burst(true)
	DataChips.on_enemy_defeated(self)
	defeated.emit(self)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
