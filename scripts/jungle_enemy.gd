extends Node3D
## Jungle Car enemies (jungle_car_1), built entirely in code like tutorial_target.gd.
##   Kind.FLYTRAP (enemy_venus_flytrap): rooted ambusher. Player enters snap range -> jaws open (telegraph) -> lunge/snap.
##   Kind.FLOWER  (enemy_evil_flower):   rooted turret. Opens petals, charges, fires slow dodgeable spores on a cooldown.
##   Kind.TICK    (enemy_tick_monster):  lurks low in the underbrush; when startled it (and nearby ticks) rush and leap.
## All three join the "blade_target" group (alive / get_hit_center() / take_hit()) so the laser light blade slash hits them.
## Tunables are pushed in by jungle_car_1.gd BEFORE add_child (see the exported variables there).

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D)

enum Kind { FLYTRAP, FLOWER, TICK }
enum State { IDLE, TELEGRAPH, SNAP, RECOVER, OPENING, READY, CHARGE, LURK, STARTLE, RUSH, LEAP }

const SporeScript := preload("res://scripts/jungle_spore.gd")
const FIELD_X_LIMIT := 12.5 # doubled floor (was 6.0)
const FIELD_Z_MIN := -72.0 # doubled floor (was -26.5)
const FIELD_Z_MAX := 17.0

var kind: int = Kind.FLYTRAP
var hp: float = 2.0
var alive: bool = true
var player: Node3D = null

var snap_range: float = 2.8
var fire_cooldown: float = 2.8
var rush_speed: float = 7.0
var spore_speed: float = 4.2
var flower_range: float = 16.0
## Plant attack tuning (pushed in by jungle_car_1.gd before add_child).
var attack_speed: float = 1.0 # flytrap: divides telegraph/snap/recover times
var burst_count: int = 5 # flower: spores per burst
var burst_shot_interval: float = 0.45 # flower: seconds between shots inside a burst
var burst_pause: float = 3.0 # flower: seconds of silence after a burst
var _burst_shots: int = 0
var tick_startle_range: float = 5.5

## Tech model visuals (pushed in by jungle_car_1.gd before add_child).
var model_scale: float = 1.0
var anim_speed: float = 1.0

var state: int = State.IDLE

var _t: float = 0.0
var _time: float = 0.0
var _phase: float = 0.0
var _home: Vector3
var _rig: Node3D
var _hit_node: Node3D
var _flash_entries: Array = [] # [{mat, color, energy}]
var _flash_tween: Tween

# flytrap
var _neck: Node3D
var _head: Node3D
var _jaw_top: Node3D
var _jaw_bottom: Node3D
var _stalk_h: float = 1.5
var _lean: float = 0.0
var _open: float = 0.0
var _lean_target: float = 0.0
var _open_target: float = 0.0
var _lean_max: float = 1.1
var _snap_checked: bool = false
var _inner_mat: StandardMaterial3D

# flower
var _petal_pivots: Array[Node3D] = []
var _petal_open: float = 0.0
var _petal_target: float = 0.0
var _core_mat: StandardMaterial3D
var _core_light: OmniLight3D
var _flower_cd: float = 0.0
var _charge: float = 0.0

# tech model visuals (static glb, animated in code)
const MODEL_PATHS := [
	"res://assets/enemies/tech_flytrap.glb",
	"res://assets/enemies/tech_flower.glb",
	"res://assets/enemies/tech_tick.glb",
]
## Base self-light is 0: a white emission wash made the models look ghostly in the dark car.
## Yaw so each model's front faces local +Z. The flytrap mesh faces +X as authored (seen in a render).
const MODEL_YAW := [-PI * 0.5, 0.0, 0.0]
const MODEL_GLOW := 0.0
var _use_model: bool = false
var _model: Node3D
var _model_h: float = 1.0
var _model_mats: Array = []
var _overlay: StandardMaterial3D
var _model_meshes: Array = []
var _atime: float = 0.0
var _recoil: float = 0.0
var _glow_light: OmniLight3D

# tick
var _eye_mat: StandardMaterial3D
var _leap_cd: float = 0.0
var _leap_from: Vector3
var _leap_to: Vector3

func _ready() -> void:
	add_to_group("blade_target")
	_home = position
	_phase = randf() * TAU
	_rig = Node3D.new()
	add_child(_rig)
	match kind:
		Kind.FLYTRAP:
			hp = 2.0
			_use_model = _attach_model()
			if _use_model:
				_build_flytrap_anchors()
			else:
				_build_flytrap()
		Kind.FLOWER:
			hp = 3.0
			_use_model = _attach_model()
			if _use_model:
				_build_flower_anchors()
			else:
				_build_flower()
		_:
			hp = 1.0
			add_to_group("jungle_tick")
			_use_model = _attach_model()
			if _use_model:
				_build_tick_anchors()
			else:
				_build_tick()
	reset_to_idle()
	EnemyBody.register(self)

## Body collision (enemy_body.gd): flytraps and flowers are rooted (solid, never shoved); a tick mid-leap follows its own arc.
const EnemyBody := preload("res://scripts/enemy_body.gd")

func _body_pinned() -> bool:
	return kind != Kind.TICK or state == State.LEAP

func _body_push(offset: Vector3) -> void:
	var par := get_parent() as Node3D
	var off := par.global_basis.inverse() * offset if par != null else offset
	position.x = clampf(position.x + off.x, -FIELD_X_LIMIT, FIELD_X_LIMIT)
	position.z = clampf(position.z + off.z, FIELD_Z_MIN, FIELD_Z_MAX)

# ---------------------------------------------------------------- helpers

func _mat(col: Color, rough: float = 0.85, emis: Color = Color(0, 0, 0, 1), emis_energy: float = 0.0, double_sided: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	if emis_energy > 0.0:
		m.emission_enabled = true
		m.emission = emis
		m.emission_energy_multiplier = emis_energy
	if double_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flash_entries.append({"mat": m, "color": emis, "energy": emis_energy})
	return m

func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mesh.set("material", mat)
	mi.mesh = mesh
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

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
	var yaw := atan2(dir.x, dir.z)
	rotation.y = lerp_angle(rotation.y, yaw, clampf(speed * delta, 0.0, 1.0))

func _ease_to(current: float, target: float, speed: float, delta: float) -> float:
	return lerpf(current, target, 1.0 - exp(-speed * delta))

## Called by the level after a player respawn so nothing is mid-attack.
func reset_to_idle() -> void:
	if not alive:
		return
	position = _home
	_t = 0.0
	_snap_checked = false
	match kind:
		Kind.FLYTRAP:
			state = State.IDLE
			_lean_target = 0.0
			_open_target = 0.0
		Kind.FLOWER:
			state = State.IDLE
			_petal_target = 0.0
			_charge = 0.0
		_:
			state = State.LURK
			_leap_cd = 0.0
			if _rig != null:
				_rig.position = Vector3.ZERO
				_rig.scale = Vector3.ONE * 0.8

func get_hit_center() -> Vector3:
	if _hit_node != null and is_instance_valid(_hit_node):
		return _hit_node.global_position
	return global_position + Vector3(0.0, 0.6, 0.0)

# ---------------------------------------------------------------- tech model visuals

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

func _prep_model_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_model_meshes.append(mi)
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
				if src == null:
					continue
				var m := src.duplicate() as StandardMaterial3D
				if m.albedo_texture != null:
					# Keep the glb's own textured look: no emission at rest (it is only raised briefly by _set_glow).
					m.emission_enabled = false
					m.emission = Color(1.0, 1.0, 1.0)
					m.emission_texture = m.albedo_texture
					m.emission_energy_multiplier = 0.0
					_model_mats.append(m)
				else:
					# Untextured glb surfaces (vertex colour / flat colour) go black in the dark car: self-light them too.
					m.vertex_color_use_as_albedo = true
					m.emission_enabled = true
					m.emission = m.albedo_color.lightened(0.3)
					m.emission_energy_multiplier = 0.5
				mi.set_surface_override_material(i, m)
	for c in node.get_children():
		_prep_model_meshes(c)

## Instances the glb for this kind under _rig/_model (feet at y=0, centred on x/z, front toward +Z).
## Returns false (keeping the procedural fallback) if the file is missing or invalid.
func _attach_model() -> bool:
	var path: String = MODEL_PATHS[kind]
	if not ResourceLoader.exists(path):
		return false
	var ps := load(path) as PackedScene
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
	var s := maxf(model_scale, 0.01)
	_overlay = StandardMaterial3D.new()
	_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_overlay.albedo_color = Color(1.0, 0.75, 0.8, 0.0)
	_model = Node3D.new()
	_rig.add_child(_model)
	var holder := Node3D.new()
	holder.rotation.y = MODEL_YAW[kind]
	holder.scale = Vector3.ONE * s
	var c := bb.get_center()
	holder.position = -(holder.basis * Vector3(c.x, bb.position.y, c.z))
	_model.add_child(holder)
	holder.add_child(inst)
	_prep_model_meshes(inst)
	_model_h = bb.size.y * s
	return true

func _add_glow_light(parent: Node3D, col: Color, energy: float, rng: float) -> void:
	_glow_light = OmniLight3D.new()
	_glow_light.light_color = col
	_glow_light.light_energy = energy
	_glow_light.omni_range = rng
	parent.add_child(_glow_light)

func _build_flytrap_anchors() -> void:
	_stalk_h = clampf(snap_range * 0.55, 1.2, 2.6)
	var reach_h := clampf((snap_range * 0.85 - 0.9) / _stalk_h, 0.25, 0.95)
	_lean_max = asin(reach_h)
	# Unused by the model visuals, kept so the original state code can still write to them.
	_neck = Node3D.new()
	_jaw_top = Node3D.new()
	_jaw_bottom = Node3D.new()
	_rig.add_child(_neck)
	_rig.add_child(_jaw_top)
	_rig.add_child(_jaw_bottom)
	_head = Node3D.new()
	_head.position = Vector3(0.0, _model_h * 0.65, 0.0)
	_model.add_child(_head)
	_hit_node = _head
	_add_glow_light(_head, Color(1.0, 1.0, 1.0), 0.6, 3.5)

func _build_flower_anchors() -> void:
	# _head sits at the top of the scaled model: the hit centre and the spore spawn point.
	_head = Node3D.new()
	_head.position = Vector3(0.0, _model_h * 0.92, 0.0)
	_model.add_child(_head)
	_hit_node = _head
	_add_glow_light(_head, Color(1.0, 1.0, 1.0), 0.6, 4.0)

func _build_tick_anchors() -> void:
	var hn := Node3D.new()
	hn.position = Vector3(0.0, _model_h * 0.5, 0.0)
	_model.add_child(hn)
	_hit_node = hn

func _set_glow(col: Color, energy: float) -> void:
	for m in _model_mats:
		var sm := m as StandardMaterial3D
		# Fully off at rest so the original texture shows; only a faint accent while telegraphing/charging.
		sm.emission_enabled = energy > 0.02
		sm.emission = col
		sm.emission_energy_multiplier = energy

func _apply_overlay_flash(v: float) -> void:
	if _overlay == null:
		return
	_overlay.albedo_color = Color(1.0, 0.75, 0.8, v)
	# Only attach the overlay while flashing; an idle additive overlay would wash the model out.
	var mat: Material = _overlay if v > 0.001 else null
	for mi in _model_meshes:
		if is_instance_valid(mi):
			(mi as MeshInstance3D).material_overlay = mat

## Code-driven animation for the static glb, layered on the existing state machines.
## All frequencies run on _atime (scaled by anim_speed); gameplay timers are untouched.
func _animate_model(delta: float) -> void:
	var pitch := 0.0
	var roll := 0.0
	var yaw := 0.0
	var sc := Vector3.ONE
	var off := Vector3.ZERO
	match kind:
		Kind.FLYTRAP:
			var sway := sin(_atime * 1.3 + _phase)
			pitch = _lean * 0.6
			off.z = _lean * 0.45
			roll = sway * 0.03
			sc = Vector3(1.0 - _open * 0.05, 1.0 + _open * 0.18, 1.0 - _open * 0.05)
			if state == State.TELEGRAPH:
				roll += sin(_atime * 45.0) * 0.025
			elif state == State.SNAP:
				sc = Vector3(0.94, 0.92, 1.15)
			_set_glow(Color(1.0, 0.45, 0.75), MODEL_GLOW + maxf(_open - 0.5, 0.0) * 0.16)
			if _glow_light != null:
				_glow_light.light_color = Color(1.0, 1.0, 1.0).lerp(Color(1.0, 0.4, 0.7), _open)
				_glow_light.light_energy = 0.6 + _open * 0.6
		Kind.FLOWER:
			_recoil = move_toward(_recoil, 0.0, delta * 5.0)
			roll = sin(_atime * 1.4 + _phase) * 0.04
			pitch = sin(_atime * 1.1 + _phase * 1.7) * 0.03 + (1.0 - _petal_open) * 0.1
			var pulse := 0.5 + 0.5 * sin(_atime * 24.0)
			var grow := 1.0 + _petal_open * 0.06 + _charge * 0.12 * (0.6 + 0.4 * pulse)
			var bob := 1.0 + sin(_atime * 2.0 + _phase) * 0.012
			sc = Vector3(grow * (1.0 + _recoil * 0.12), grow * bob * (1.0 - _recoil * 0.18), grow * (1.0 + _recoil * 0.12))
			pitch -= _recoil * 0.2
			var col2 := Color(0.2, 1.0, 0.9).lerp(Color(1.0, 0.2, 0.85), _charge)
			_set_glow(col2, MODEL_GLOW + maxf(_charge - 0.3, 0.0) * 0.14)
			if _glow_light != null:
				_glow_light.light_color = Color(1.0, 1.0, 1.0).lerp(col2, _charge)
				_glow_light.light_energy = 0.6 + _charge * 1.0
		_:
			var spd := clampf(rush_speed / 7.0, 0.5, 2.0)
			match state:
				State.LURK:
					sc = Vector3(1.0, 0.9, 1.0)
					pitch = 0.05
					roll = sin(_atime * 7.0 + _phase) * 0.03 * maxf(0.0, sin(_atime * 0.9 + _phase))
				State.STARTLE:
					pitch = -0.4
					sc = Vector3(1.0, 1.0 + 0.1 * sin(_atime * 18.0), 1.0)
				State.RUSH:
					pitch = 0.08
					yaw = sin(_atime * 15.0 * spd) * 0.06
					roll = sin(_atime * 22.0 * spd) * 0.05
					sc = Vector3(1.0, 1.0, 1.05)
					off.y = absf(sin(_atime * 30.0 * spd)) * 0.02
				State.LEAP:
					var u := clampf(_t / 0.38, 0.0, 1.0)
					var sn := sin(u * PI)
					pitch = lerpf(-0.45, 0.45, u)
					sc = Vector3(1.0, 1.0 - 0.15 * sn, 1.0 + 0.25 * sn)
	var k := 1.0 - exp(-30.0 * delta)
	_model.position = _model.position.lerp(off, k)
	_model.rotation = _model.rotation.lerp(Vector3(pitch, yaw, roll), k)
	_model.scale = _model.scale.lerp(sc, k)

# ---------------------------------------------------------------- build: venus flytrap

func _build_flytrap() -> void:
	_stalk_h = clampf(snap_range * 0.55, 1.2, 2.6)
	# Pick the lean so the open jaws reach roughly 85% of snap_range.
	var reach_h := clampf((snap_range * 0.85 - 0.9) / _stalk_h, 0.25, 0.95)
	_lean_max = asin(reach_h)

	var stalk_mat := _mat(Color(0.05, 0.16, 0.07), 0.8)
	var jaw_mat := _mat(Color(0.08, 0.24, 0.10), 0.65, Color(0.0, 0.5, 0.35), 0.25, true)
	_inner_mat = _mat(Color(0.30, 0.02, 0.16), 0.5, Color(1.0, 0.1, 0.6), 0.5, true)
	var tooth_mat := _mat(Color(0.85, 0.95, 0.75), 0.4, Color(0.4, 0.8, 0.4), 0.2)

	# Mossy root mound.
	var mound := SphereMesh.new()
	mound.radius = 0.38
	mound.height = 0.5
	_mesh(_rig, mound, _mat(Color(0.03, 0.07, 0.04), 0.95), Vector3(0.0, 0.05, 0.0))

	_neck = Node3D.new()
	_rig.add_child(_neck)
	var sc := CylinderMesh.new()
	sc.top_radius = 0.08
	sc.bottom_radius = 0.15
	sc.height = _stalk_h
	_mesh(_neck, sc, stalk_mat, Vector3(0.0, _stalk_h * 0.5, 0.0))

	_head = Node3D.new()
	_head.position = Vector3(0.0, _stalk_h, 0.0)
	_neck.add_child(_head)
	_hit_node = _head

	_jaw_top = _make_jaw(jaw_mat, tooth_mat, false)
	_jaw_bottom = _make_jaw(jaw_mat, tooth_mat, true)
	_head.add_child(_jaw_top)
	_head.add_child(_jaw_bottom)

	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.15, 0.6)
	glow.light_energy = 0.35
	glow.omni_range = 2.8
	glow.position = Vector3(0.0, 0.1, 0.4)
	_head.add_child(glow)

## Builds one jaw half. Local frame: hinge at (0,0,-0.35); the dome sits forward of the hinge.
func _make_jaw(jaw_mat: Material, tooth_mat: Material, flipped: bool) -> Node3D:
	var hinge := Node3D.new()
	hinge.position = Vector3(0.0, 0.0, -0.35)
	var body := Node3D.new() # flipped about Z for the lower jaw (keeps +Z forward)
	if flipped:
		body.rotation.z = PI
	hinge.add_child(body)
	var dome := SphereMesh.new()
	dome.radius = 0.5
	dome.height = 1.0
	dome.is_hemisphere = true
	_mesh(body, dome, jaw_mat, Vector3(0.0, 0.0, 0.35))
	var disc := CylinderMesh.new()
	disc.top_radius = 0.49
	disc.bottom_radius = 0.49
	disc.height = 0.01
	_mesh(body, disc, _inner_mat, Vector3(0.0, 0.005, 0.35))
	for i in range(-3, 4):
		var ang := float(i) * 0.38
		var tooth := CylinderMesh.new()
		tooth.top_radius = 0.0
		tooth.bottom_radius = 0.045
		tooth.height = 0.2
		var ti := _mesh(body, tooth, tooth_mat, Vector3(0.46 * sin(ang), -0.1, 0.35 + 0.46 * cos(ang)))
		ti.rotation.z = PI # tip points down (toward the other jaw)
	return hinge

# ---------------------------------------------------------------- build: evil flower

func _build_flower() -> void:
	var stalk_mat := _mat(Color(0.05, 0.14, 0.08), 0.8)
	var petal_mat := _mat(Color(0.20, 0.03, 0.24), 0.6, Color(0.9, 0.15, 0.8), 0.45, true)
	var thorn_mat := _mat(Color(0.7, 0.9, 0.6), 0.5, Color(0.3, 0.9, 0.5), 0.2)
	_core_mat = _mat(Color(0.05, 0.3, 0.3), 0.4, Color(0.2, 1.0, 0.9), 1.5)

	var mound := SphereMesh.new()
	mound.radius = 0.34
	mound.height = 0.4
	_mesh(_rig, mound, _mat(Color(0.03, 0.07, 0.04), 0.95), Vector3(0.0, 0.03, 0.0))

	var sc := CylinderMesh.new()
	sc.top_radius = 0.06
	sc.bottom_radius = 0.12
	sc.height = 1.3
	_mesh(_rig, sc, stalk_mat, Vector3(0.0, 0.65, 0.0))
	# Thorns up the stalk.
	for i in 5:
		var th := CylinderMesh.new()
		th.top_radius = 0.0
		th.bottom_radius = 0.03
		th.height = 0.16
		var ti := _mesh(_rig, th, thorn_mat, Vector3(0.1 * (1.0 if i % 2 == 0 else -1.0), 0.25 + 0.2 * float(i), 0.0))
		ti.rotation.z = -PI * 0.5 * (1.0 if i % 2 == 0 else -1.0)

	_head = Node3D.new()
	_head.position = Vector3(0.0, 1.35, 0.0)
	_rig.add_child(_head)
	_hit_node = _head
	var core := SphereMesh.new()
	core.radius = 0.2
	core.height = 0.4
	_mesh(_head, core, _core_mat)

	for i in 8:
		var pivot := Node3D.new()
		pivot.rotation.y = float(i) * TAU / 8.0
		_head.add_child(pivot)
		var pm := BoxMesh.new()
		pm.size = Vector3(0.3, 0.03, 0.75)
		_mesh(pivot, pm, petal_mat, Vector3(0.0, 0.0, 0.42))
		_petal_pivots.append(pivot)

	_core_light = OmniLight3D.new()
	_core_light.light_color = Color(0.3, 1.0, 0.8)
	_core_light.light_energy = 0.5
	_core_light.omni_range = 4.0
	_core_light.position = Vector3(0.0, 0.15, 0.0)
	_head.add_child(_core_light)
	_apply_petals()

func _apply_petals() -> void:
	# Closed = petals nearly vertical (bud). Open = spread out.
	var ang := lerpf(-1.35, -0.12, _petal_open)
	for p in _petal_pivots:
		p.rotation.x = ang

# ---------------------------------------------------------------- build: tick monster

func _build_tick() -> void:
	var body_mat := _mat(Color(0.09, 0.05, 0.07), 0.35)
	var abd_mat := _mat(Color(0.18, 0.04, 0.10), 0.4, Color(0.8, 0.05, 0.3), 0.4)
	var leg_mat := _mat(Color(0.05, 0.03, 0.04), 0.5)
	_eye_mat = _mat(Color(0.2, 0.0, 0.1), 0.3, Color(1.0, 0.1, 0.7), 0.8)

	var body := SphereMesh.new()
	body.radius = 0.17
	body.height = 0.3
	var bi := _mesh(_rig, body, body_mat, Vector3(0.0, 0.26, 0.08))
	bi.scale = Vector3(1.0, 0.75, 1.3)
	var abd := SphereMesh.new()
	abd.radius = 0.23
	abd.height = 0.4
	var ai := _mesh(_rig, abd, abd_mat, Vector3(0.0, 0.27, -0.2))
	ai.scale = Vector3(1.0, 0.8, 1.2)
	_hit_node = bi
	for side in [-1.0, 1.0]:
		var s: float = side
		var eye := SphereMesh.new()
		eye.radius = 0.035
		eye.height = 0.07
		_mesh(_rig, eye, _eye_mat, Vector3(0.07 * s, 0.3, 0.3))
		for i in 4:
			var leg := CylinderMesh.new()
			leg.top_radius = 0.012
			leg.bottom_radius = 0.018
			leg.height = 0.36
			var dir := Vector3(s * 0.7, -0.7, 0.0)
			var base := Vector3(s * 0.15, 0.26, 0.24 - float(i) * 0.12)
			var li := _mesh(_rig, leg, leg_mat, base + dir * 0.18)
			li.rotation.z = -s * 2.356
			li.rotation.y = (float(i) - 1.5) * 0.18 * s

# ---------------------------------------------------------------- update

func _process(delta: float) -> void:
	if not alive:
		return
	_time += delta
	_atime += delta * anim_speed
	_t += delta
	match kind:
		Kind.FLYTRAP:
			_update_flytrap(delta)
		Kind.FLOWER:
			_update_flower(delta)
		_:
			_update_tick(delta)
	if _use_model and alive and _model != null:
		_animate_model(delta)

func _update_flytrap(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	var sway := sin(_atime * 1.3 + _phase) * 0.05
	match state:
		State.IDLE:
			_lean_target = sway
			_open_target = 0.04 + 0.03 * sin(_atime * 2.0 + _phase)
			if _targetable():
				_face(to_p, 2.0, delta)
				if dist <= snap_range:
					state = State.TELEGRAPH
					_t = 0.0
		State.TELEGRAPH:
			# Rear back and open wide: the readable "dodge now" window.
			_face(to_p, 3.0, delta)
			_lean_target = -0.45
			_open_target = 1.0
			_pulse_inner(1.0 + 0.6 * sin(_time * 30.0))
			if _t >= maxf(0.7 / _atk(), 0.25):
				state = State.SNAP
				_t = 0.0
				_snap_checked = false
		State.SNAP:
			_lean_target = _lean_max
			_open_target = 0.0
			_pulse_inner(2.0)
			if not _snap_checked and _t >= 0.06 / _atk():
				_snap_checked = true
				_check_bite(to_p, dist)
			if _t >= 0.3 / _atk():
				state = State.RECOVER
				_t = 0.0
		State.RECOVER:
			_lean_target = _lean_max * 0.6
			_open_target = 0.0
			_pulse_inner(0.5)
			if _t >= 0.4 / _atk():
				_lean_target = sway
			if _t >= 1.2 / _atk():
				state = State.IDLE
				_t = 0.0
	var lean_speed := (40.0 if state == State.SNAP else 6.0) * _atk()
	var open_speed := (30.0 if state == State.SNAP else 7.0) * _atk()
	_lean = _ease_to(_lean, _lean_target, lean_speed, delta)
	_open = _ease_to(_open, _open_target, open_speed, delta)
	if not _use_model:
		_neck.rotation.x = _lean
		_jaw_top.rotation.x = -_open * 0.9
		_jaw_bottom.rotation.x = _open * 0.35

func _atk() -> float:
	return maxf(attack_speed, 0.1)

func _flower_charge_time() -> float:
	return clampf(burst_shot_interval * 0.6, 0.15, 0.9)

func _pulse_inner(energy: float) -> void:
	if _inner_mat != null:
		_inner_mat.emission_energy_multiplier = energy

func _check_bite(to_p: Vector3, dist: float) -> void:
	if not _targetable():
		return
	if _player_pos().y > 1.6:
		return
	var forward := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	var in_cone := dist < 1.3 or (dist > 0.01 and to_p.normalized().dot(forward) > 0.88)
	if in_cone and dist <= snap_range * 0.85 + 0.4:
		hit_player.emit(self)

func _update_flower(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	var in_range := _targetable() and dist <= flower_range
	match state:
		State.IDLE:
			_petal_target = 0.0
			_charge = _ease_to(_charge, 0.0, 6.0, delta)
			_burst_shots = 0
			if in_range:
				state = State.OPENING
				_t = 0.0
		State.OPENING:
			_petal_target = 1.0
			_face(to_p, 4.0, delta)
			if not in_range:
				state = State.IDLE
			elif _t >= 0.6:
				state = State.READY
				_t = 0.0
				_flower_cd = minf(fire_cooldown, 1.0)
		State.READY:
			_petal_target = 1.0
			_face(to_p, 4.0, delta)
			_charge = _ease_to(_charge, 0.15, 4.0, delta)
			_flower_cd -= delta
			if not in_range:
				state = State.IDLE
			elif _flower_cd <= 0.0:
				state = State.CHARGE
				_t = 0.0
		State.CHARGE:
			_petal_target = 1.0
			_face(to_p, 2.5, delta)
			var ct := _flower_charge_time()
			_charge = clampf(_t / ct, 0.0, 1.0)
			if not in_range:
				state = State.IDLE
			elif _t >= ct:
				_fire_spore()
				_recoil = 1.0
				_charge = 0.0
				state = State.READY
				_t = 0.0
				_burst_shots += 1
				if _burst_shots >= maxi(burst_count, 1):
					_burst_shots = 0
					_flower_cd = maxf(burst_pause, 0.0)
				else:
					_flower_cd = maxf(burst_shot_interval - ct, 0.0)
	_petal_open = _ease_to(_petal_open, _petal_target, 6.0, delta)
	if _use_model:
		return # model glow/pulse handled in _animate_model
	_apply_petals()
	_head.rotation.x = lerpf(0.0, 0.85, _petal_open)
	var col := Color(0.2, 1.0, 0.9).lerp(Color(1.0, 0.2, 0.85), _charge)
	_core_mat.emission = col
	_core_mat.emission_energy_multiplier = 1.5 + _charge * 5.0
	_core_light.light_color = col
	_core_light.light_energy = 0.5 + _charge * 2.2
	_head.scale = Vector3.ONE * (1.0 + _charge * 0.18)

func _fire_spore() -> void:
	if player == null or not is_instance_valid(player) or not _targetable():
		return
	var spore: Node3D = SporeScript.new()
	var from := _head.global_position + Vector3(0.0, 0.1, 0.0)
	var target := player.global_position + Vector3(0.0, 0.9, 0.0)
	var dir := (target - from).normalized()
	spore.set("velocity", dir * spore_speed)
	spore.set("player", player)
	spore.set("_life", flower_range / maxf(spore_speed, 0.1) + 2.0)
	get_parent().add_child(spore)
	spore.global_position = from + dir * 0.4
	spore.connect("hit_player", func(src: Node3D) -> void: hit_player.emit(src))

func startle() -> void:
	if alive and kind == Kind.TICK and state == State.LURK:
		state = State.STARTLE
		_t = 0.0
		if _eye_mat != null:
			_eye_mat.emission_energy_multiplier = 4.0
		for other in get_tree().get_nodes_in_group("jungle_tick"):
			var o := other as Node3D
			if o != null and o != self and bool(o.get("alive")) and int(o.get("state")) == State.LURK:
				if o.global_position.distance_to(global_position) < 8.0:
					o.call("startle")

func _update_tick(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	_leap_cd -= delta
	if not _targetable() and state != State.LURK:
		reset_to_idle()
		return
	match state:
		State.LURK:
			_rig.scale = _rig.scale.lerp(Vector3.ONE * 0.8, 1.0 - exp(-6.0 * delta))
			_rig.rotation.z = sin(_atime * 7.0 + _phase) * 0.04 * maxf(0.0, sin(_atime * 0.9 + _phase))
			if _eye_mat != null:
				_eye_mat.emission_energy_multiplier = 0.5 + 0.4 * sin(_time * 3.0 + _phase)
			if _targetable() and dist < tick_startle_range:
				startle()
		State.STARTLE:
			_face(to_p, 12.0, delta)
			_rig.position.y = absf(sin(_t * 18.0)) * 0.18
			_rig.scale = Vector3.ONE
			if _t >= 0.35:
				state = State.RUSH
				_t = 0.0
		State.RUSH:
			_face(to_p, 14.0, delta)
			if dist > 22.0:
				state = State.LURK
				return
			var dir := to_p.normalized() if dist > 0.01 else Vector3.ZERO
			var np := position + dir * rush_speed * delta
			np.x = clampf(np.x, -FIELD_X_LIMIT, FIELD_X_LIMIT)
			np.z = clampf(np.z, FIELD_Z_MIN, FIELD_Z_MAX)
			position = np
			_rig.position.y = absf(sin(_atime * 30.0)) * 0.05
			_rig.rotation.z = sin(_atime * 40.0) * 0.08
			if dist < 0.55 and _player_pos().y < 1.0:
				hit_player.emit(self)
			elif dist < 2.0 and _leap_cd <= 0.0:
				state = State.LEAP
				_t = 0.0
				_leap_from = position
				_leap_to = position + to_p
				_leap_to.x = clampf(_leap_to.x, -FIELD_X_LIMIT, FIELD_X_LIMIT)
		State.LEAP:
			var u := clampf(_t / 0.38, 0.0, 1.0)
			var p := _leap_from.lerp(_leap_to, u)
			position = Vector3(p.x, 0.0, p.z)
			_rig.position.y = sin(u * PI) * 0.9
			_rig.rotation.z = 0.0
			var pd := _flat_to_player().length()
			var player_h := _player_pos().y - global_position.y
			if pd < 0.7 and player_h < 0.9 + 0.1 and _rig.position.y < 1.2:
				if _rig.position.y - player_h < 1.5:
					hit_player.emit(self)
					state = State.RUSH
					_leap_cd = 1.0
					_t = 0.0
					_rig.position.y = 0.0
					return
			if u >= 1.0:
				state = State.RUSH
				_leap_cd = 1.0
				_t = 0.0
				_rig.position.y = 0.0

# ---------------------------------------------------------------- damage

func take_hit(damage: float) -> void:
	if not alive:
		return
	# Ticks ignore hits during their brief startle hop so the swarm reads before it dies.
	preload("res://scripts/data_chips.gd").note_hit(self)
	hp -= damage
	_flash()
	_spark_burst(false)
	if state == State.LURK and kind == Kind.TICK:
		startle()
	if hp <= 0.0:
		_die()

func _flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	if _use_model:
		_flash_tween.tween_method(_apply_overlay_flash, 0.9, 0.0, 0.18)
	else:
		_flash_tween.tween_method(_apply_flash, 1.0, 0.0, 0.18)
	if _rig != null:
		_rig.scale = Vector3.ONE * 1.2
		_flash_tween.parallel().tween_property(_rig, "scale", Vector3.ONE, 0.18)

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

func _spark_color() -> Color:
	match kind:
		Kind.FLYTRAP:
			return Color(1.0, 0.3, 0.8)
		Kind.FLOWER:
			return Color(0.5, 1.4, 1.2)
		_:
			return Color(1.4, 0.5, 0.9)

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
	var qm := QuadMesh.new()
	qm.size = Vector2(0.08, 0.08)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = _spark_color() * 2.0
	qm.material = mat
	p.mesh = qm
	get_parent().add_child(p)
	p.global_position = get_hit_center()
	p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)

func _die() -> void:
	alive = false
	remove_from_group("blade_target")
	remove_from_group("jungle_tick")
	_spark_burst(true)
	preload("res://scripts/data_chips.gd").on_enemy_defeated(self)
	defeated.emit(self)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
