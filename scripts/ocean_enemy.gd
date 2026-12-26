extends Node3D
## Ocean Car enemies (ocean_car_1), built entirely in code like jungle_enemy.gd.
##   Kind.SHARK (enemy_ocean_shark):       fast predator patrolling a lane. Locks on inside detect_range,
##                                         winds up (telegraph), then a straight high-damage charging bite.
##   Kind.EEL   (enemy_electric_eel):      serpentine ambusher weaving around a pillar. Inside aggro_range it
##                                         lights up (telegraph), lunges, and releases a shock burst of
##                                         radius shock_range.
## Both join the "blade_target" group (alive / get_hit_center() / hit_radius / take_hit()) so the laser light
## blade slash hits them. Tunables are pushed in by ocean_car_1.gd BEFORE add_child.

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D, damage: float)

enum Kind { SHARK, EEL }
enum State { PATROL, LOCK, CHARGE, RECOVER, WEAVE, TELEGRAPH, LUNGE }

var kind: int = Kind.SHARK
var hp: float = 4.0
var alive: bool = true
var player: Node3D = null
var hit_radius: float = 0.5

# Shared swim bounds (world space), set by the level.
var bounds_min: Vector3 = Vector3(-5.8, 0.8, -26.0)
var bounds_max: Vector3 = Vector3(5.8, 5.2, 16.5)

# Shark
var patrol_speed: float = 3.4
var detect_range: float = 13.0
var charge_speed: float = 15.0
var bite_damage: float = 30.0
var lane_points: PackedVector3Array = PackedVector3Array()

# Eel
var aggro_range: float = 8.0
var shock_range: float = 3.5
var shock_damage: float = 20.0
var anchor: Vector3 = Vector3.ZERO
var orbit_radius: float = 1.6

var state: int = State.PATROL
var _t: float = 0.0
var _time: float = 0.0
var _heading: Vector3 = Vector3(0, 0, -1)
var _lane_i: int = 0
var _cooldown: float = 0.0
var _charge_dir: Vector3 = Vector3(0, 0, -1)
var _charge_left: float = 0.0
var _bitten: bool = false
var _stagger: float = 0.0
var _flash_mats: Array = [] # [{mat, energy}]
var _rig: Node3D
var _tail: Node3D
var _eye_mat: StandardMaterial3D
var _glow_light: OmniLight3D
var _angle: float = 0.0
var _segs: Array[Node3D] = []
var _seg_pos: Array[Vector3] = []
var _hit_node: Node3D

const EEL_SEGMENTS := 11
const EEL_SPACING := 0.4

func _ready() -> void:
	add_to_group("blade_target")
	_rig = Node3D.new()
	add_child(_rig)
	if kind == Kind.SHARK:
		hp = 4.0
		hit_radius = 1.0
		_build_shark()
		state = State.PATROL
		if lane_points.size() == 0:
			lane_points = PackedVector3Array([position])
		_lane_i = 0
	else:
		hp = 2.0
		hit_radius = 0.55
		_build_eel()
		state = State.WEAVE
		_angle = randf() * TAU
		position = _weave_pos(_angle)
		for i in EEL_SEGMENTS:
			_seg_pos.append(position - Vector3(0, 0, 1) * EEL_SPACING * float(i))
		_place_segments()
	# Body collision (enemy_body.gd): a slab round the swimmer's middle, so fish at different depths pass over each other.
	var bh := 1.2 if kind == Kind.SHARK else 0.8
	EnemyBody.register(self, {"radius": hit_radius, "height": bh, "bottom": -bh * 0.5})

const EnemyBody := preload("res://scripts/enemy_body.gd")

## Eels weave round their pillar on a fixed path (solid, never shoved); sharks are pushed and stay inside the swim volume.
func _body_pinned() -> bool:
	return kind != Kind.SHARK

func _body_push(offset: Vector3) -> void:
	global_position = _clamp_pos(global_position + offset)

# ---------------------------------------------------------------- helpers

func _mat(col: Color, rough: float = 0.5, emis: Color = Color(0, 0, 0, 1), emis_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = 0.1
	if emis_energy > 0.0:
		m.emission_enabled = true
		m.emission = emis
		m.emission_energy_multiplier = emis_energy
	_flash_mats.append({"mat": m, "energy": emis_energy, "color": emis})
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

func _player_center() -> Vector3:
	if player != null and is_instance_valid(player):
		return player.global_position + Vector3(0.0, 0.9, 0.0)
	return Vector3(1.0e6, 1.0e6, 1.0e6)

func _clamp_pos(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, bounds_min.x, bounds_max.x), clampf(p.y, bounds_min.y, bounds_max.y), clampf(p.z, bounds_min.z, bounds_max.z))

func _orient(dir: Vector3, speed: float, delta: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	_heading = _heading.slerp(dir.normalized(), clampf(speed * delta, 0.0, 1.0))
	if _heading.length_squared() < 0.0001:
		_heading = dir.normalized()
	var up := Vector3.UP if absf(_heading.y) < 0.97 else Vector3.RIGHT
	global_transform.basis = Basis.looking_at(_heading, up)

func get_hit_center() -> Vector3:
	if _hit_node != null and is_instance_valid(_hit_node):
		return _hit_node.global_position
	return global_position

# ---------------------------------------------------------------- build: shark

const TECHNO_SHARK_PATH := "res://assets/hub/techno shark 1.glb"

# Visual tuning, pushed in by ocean_car_1.gd (exported there).
var techno_shark_scale: float = 2.8
var techno_shark_anim_speed: float = 1.0
## Yaw (degrees) added to the model so its nose points along the swim direction. Try -90, 90 or 180.
var techno_shark_flip_offset: float = -90.0
# Tail turbine thruster attack (pushed in by ocean_car_1.gd).
var thruster_charge_time: float = 0.75
var thruster_lunge_speed: float = 22.0
var thruster_burst_duration: float = 0.5
var _tail_anchor: Node3D
var _tail_glow_mat: StandardMaterial3D
var _flame: CPUParticles3D
var _thruster_sfx: AudioStreamPlayer3D
var _glide_speed: float = 0.0
static var _thruster_stream: AudioStreamWAV
var _model_holder: Node3D

## Uses the AutoSprite "techno shark 1" model; falls back to the old built-in shark if it can't load.
func _build_shark() -> void:
	var ps: PackedScene = null
	if ResourceLoader.exists(TECHNO_SHARK_PATH):
		ps = load(TECHNO_SHARK_PATH) as PackedScene
	if ps == null:
		_build_shark_procedural()
		return
	_model_holder = Node3D.new()
	_model_holder.name = "TechnoShark"
	_model_holder.rotation.y = deg_to_rad(techno_shark_flip_offset)
	_model_holder.scale = Vector3.ONE * maxf(techno_shark_scale, 0.05)
	_rig.add_child(_model_holder)
	var inst := ps.instantiate() as Node3D
	_model_holder.add_child(inst)
	_hit_node = _model_holder
	# Per-instance material copies so the hit flash works (energy 0 = no glow at rest).
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for si in mi.mesh.get_surface_count():
			var orig := mi.get_active_material(si)
			if orig is StandardMaterial3D:
				var dup := (orig as StandardMaterial3D).duplicate() as StandardMaterial3D
				mi.set_surface_override_material(si, dup)
				_flash_mats.append({"mat": dup, "energy": 0.0, "color": Color(0, 0, 0, 1)})
	_glow_light = OmniLight3D.new()
	_glow_light.light_color = Color(1.0, 0.15, 0.1)
	_glow_light.light_energy = 0.0
	_glow_light.omni_range = 4.5
	_build_thruster()

## Rear tail-turbine thruster: charge glow, flame/bubble trail and a boost rumble (nose is -Z, tail is +Z).
func _build_thruster() -> void:
	var tail_z := 0.568 * maxf(techno_shark_scale, 0.05) + 0.1
	_tail_anchor = Node3D.new()
	_tail_anchor.position = Vector3(0.0, 0.0, tail_z)
	_rig.add_child(_tail_anchor)
	_glow_light.light_color = Color(0.3, 0.95, 1.0)
	_glow_light.position = Vector3(0.0, 0.0, tail_z + 0.3)
	_rig.add_child(_glow_light)
	var gm := SphereMesh.new()
	gm.radius = 0.28
	gm.height = 0.56
	_tail_glow_mat = StandardMaterial3D.new()
	_tail_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tail_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tail_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_tail_glow_mat.albedo_color = Color(0.3, 0.95, 1.0, 0.0)
	gm.material = _tail_glow_mat
	var gi := MeshInstance3D.new()
	gi.mesh = gm
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tail_anchor.add_child(gi)
	_flame = CPUParticles3D.new()
	_flame.emitting = false
	_flame.amount = 70
	_flame.lifetime = 0.8
	_flame.local_coords = false
	_flame.direction = Vector3(0.0, 0.0, 1.0)
	_flame.spread = 14.0
	_flame.initial_velocity_min = 2.5
	_flame.initial_velocity_max = 5.0
	_flame.gravity = Vector3(0.0, 0.4, 0.0)
	var fm := SphereMesh.new()
	fm.radius = 0.14
	fm.height = 0.28
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fmat.vertex_color_use_as_albedo = true
	fm.material = fmat
	_flame.mesh = fm
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	grad.colors = PackedColorArray([Color(0.3, 0.95, 1.0, 0.95), Color(1.0, 0.3, 0.9, 0.7), Color(0.6, 0.1, 0.8, 0.0)])
	_flame.color_ramp = grad
	_tail_anchor.add_child(_flame)
	_thruster_sfx = AudioStreamPlayer3D.new()
	_thruster_sfx.stream = _make_thruster_stream()
	_thruster_sfx.volume_db = -5.0
	_thruster_sfx.unit_size = 8.0
	_tail_anchor.add_child(_thruster_sfx)

## Procedural low rumble + noise whoosh (no audio asset needed).
func _make_thruster_stream() -> AudioStreamWAV:
	if _thruster_stream != null:
		return _thruster_stream
	var rate := 22050
	var n := int(rate * 0.7)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var lp := 0.0
	for i in n:
		var t := float(i) / float(rate)
		var env := minf(t / 0.05, 1.0) * exp(-t * 3.2)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.12
		var v := (lp * 1.6 + sin(TAU * 58.0 * t) * 0.5) * env
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	_thruster_stream = w
	return w

func _set_thruster(glow: float, flame_on: bool) -> void:
	if _tail_glow_mat != null:
		_tail_glow_mat.albedo_color.a = clampf(glow, 0.0, 1.0)
	if _flame != null:
		_flame.emitting = flame_on

func _build_shark_procedural() -> void:
	var skin := _mat(Color(0.30, 0.38, 0.46), 0.45)
	var belly := _mat(Color(0.82, 0.88, 0.92), 0.5)
	var fin_mat := _mat(Color(0.22, 0.29, 0.36), 0.5)
	_eye_mat = _mat(Color(0.05, 0.05, 0.05), 0.3, Color(1.0, 0.1, 0.1), 0.6)
	var tooth_mat := _mat(Color(0.95, 0.95, 0.9), 0.3)
	# Nose points toward -Z (Godot forward).
	var body := SphereMesh.new()
	body.radius = 0.55
	body.height = 1.1
	var bi := _mesh(_rig, body, skin, Vector3.ZERO)
	bi.scale = Vector3(1.0, 0.95, 2.9)
	_hit_node = bi
	var under := SphereMesh.new()
	under.radius = 0.5
	under.height = 1.0
	var ui := _mesh(_rig, under, belly, Vector3(0.0, -0.17, -0.05))
	ui.scale = Vector3(0.92, 0.7, 2.7)
	var snout := CylinderMesh.new()
	snout.top_radius = 0.0
	snout.bottom_radius = 0.38
	snout.height = 0.9
	var si := _mesh(_rig, snout, skin, Vector3(0.0, 0.0, -1.55))
	si.rotation.x = -PI * 0.5
	var dorsal := CylinderMesh.new()
	dorsal.top_radius = 0.0
	dorsal.bottom_radius = 0.28
	dorsal.height = 0.85
	var di := _mesh(_rig, dorsal, fin_mat, Vector3(0.0, 0.7, 0.1))
	di.scale = Vector3(0.25, 1.0, 1.0)
	di.rotation.x = 0.3
	for side in [-1.0, 1.0]:
		var s: float = side
		var pf := CylinderMesh.new()
		pf.top_radius = 0.0
		pf.bottom_radius = 0.22
		pf.height = 0.9
		var pi := _mesh(_rig, pf, fin_mat, Vector3(s * 0.62, -0.25, -0.55))
		pi.rotation = Vector3(0.0, 0.0, -s * 1.15)
		pi.scale = Vector3(1.0, 1.0, 0.3)
		var eye := SphereMesh.new()
		eye.radius = 0.07
		eye.height = 0.14
		_mesh(_rig, eye, _eye_mat, Vector3(s * 0.34, 0.14, -1.25))
		# Teeth row
		for i in 4:
			var tooth := CylinderMesh.new()
			tooth.top_radius = 0.0
			tooth.bottom_radius = 0.03
			tooth.height = 0.12
			var tt := _mesh(_rig, tooth, tooth_mat, Vector3(s * (0.08 + 0.07 * float(i)), -0.3, -1.6 + 0.05 * float(i)))
			tt.rotation.x = PI
	_tail = Node3D.new()
	_tail.position = Vector3(0.0, 0.0, 1.5)
	_rig.add_child(_tail)
	var tbase := CylinderMesh.new()
	tbase.top_radius = 0.28
	tbase.bottom_radius = 0.08
	tbase.height = 0.9
	var tb := _mesh(_tail, tbase, skin, Vector3(0.0, 0.0, 0.35))
	tb.rotation.x = PI * 0.5
	var fin_up := CylinderMesh.new()
	fin_up.top_radius = 0.0
	fin_up.bottom_radius = 0.3
	fin_up.height = 1.1
	var fu := _mesh(_tail, fin_up, fin_mat, Vector3(0.0, 0.35, 0.95))
	fu.scale = Vector3(0.18, 1.0, 1.0)
	fu.rotation.x = -0.45
	var fin_dn := CylinderMesh.new()
	fin_dn.top_radius = 0.0
	fin_dn.bottom_radius = 0.22
	fin_dn.height = 0.7
	var fd := _mesh(_tail, fin_dn, fin_mat, Vector3(0.0, -0.25, 0.9))
	fd.scale = Vector3(0.18, 1.0, 1.0)
	fd.rotation.x = PI + 0.45
	_glow_light = OmniLight3D.new()
	_glow_light.light_color = Color(1.0, 0.15, 0.1)
	_glow_light.light_energy = 0.0
	_glow_light.omni_range = 4.5
	_glow_light.position = Vector3(0.0, 0.1, -1.4)
	_rig.add_child(_glow_light)

# ---------------------------------------------------------------- build: eel

const TECHNO_EEL_PATH := "res://assets/hub/techno eel.glb"
const TECHNO_EEL_DIRS := ["res://assets/hub", "res://assets/enemies"]

# Visual tuning, pushed in by ocean_car_1.gd (exported there).
var techno_eel_scale: float = 2.0
var techno_eel_anim_speed: float = 1.0
## Yaw (degrees) added to the model so its head points along the swim direction. Try -90, 90 or 180.
var techno_eel_flip_offset: float = -90.0
var _eel_holder: Node3D
## Purple-blue color multiplier applied to the techno eel so it stands apart from the other sea creatures.
var techno_eel_tint: Color = Color(0.62, 0.5, 1.0)
## Soft purple-blue glow strength at rest (0 = no glow, tint only).
var techno_eel_tint_glow: float = 0.45

## Finds the techno eel .glb: the default path first, then any .glb with "eel" in its name.
func _find_techno_eel() -> String:
	if ResourceLoader.exists(TECHNO_EEL_PATH):
		return TECHNO_EEL_PATH
	for d in TECHNO_EEL_DIRS:
		for f in DirAccess.get_files_at(d):
			var n: String = f.trim_suffix(".import").trim_suffix(".remap")
			if n.to_lower().ends_with(".glb") and n.to_lower().contains("eel"):
				return d + "/" + n
	return ""

## Uses the AutoSprite "techno eel" model (static .glb, procedural swim); falls back to the old built-in eel.
func _build_eel() -> void:
	var path := _find_techno_eel()
	var ps: PackedScene = null
	if path != "":
		ps = load(path) as PackedScene
	if ps == null:
		_build_eel_procedural()
		return
	_eel_holder = Node3D.new()
	_eel_holder.name = "TechnoEel"
	_eel_holder.rotation.y = deg_to_rad(techno_eel_flip_offset)
	_eel_holder.scale = Vector3.ONE * maxf(techno_eel_scale, 0.05)
	_rig.add_child(_eel_holder)
	var inst := ps.instantiate() as Node3D
	_eel_holder.add_child(inst)
	_hit_node = _eel_holder
	# Per-instance material copies so the red/cyan hit flash works (energy 0 = no glow at rest).
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for si in mi.mesh.get_surface_count():
			var orig := mi.get_active_material(si)
			if orig is StandardMaterial3D:
				var dup := (orig as StandardMaterial3D).duplicate() as StandardMaterial3D
				dup.albedo_color = dup.albedo_color * techno_eel_tint
				var glow_col := Color(techno_eel_tint.r * 0.6, techno_eel_tint.g * 0.45, techno_eel_tint.b, 1.0)
				if techno_eel_tint_glow > 0.0:
					dup.emission_enabled = true
					dup.emission = glow_col
					dup.emission_energy_multiplier = techno_eel_tint_glow
				mi.set_surface_override_material(si, dup)
				_flash_mats.append({"mat": dup, "energy": maxf(techno_eel_tint_glow, 0.0), "color": glow_col})
	_glow_light = OmniLight3D.new()
	_glow_light.light_color = Color(0.55, 0.45, 1.0)
	_glow_light.light_energy = 0.4
	_glow_light.omni_range = 4.0
	add_child(_glow_light)

func _build_eel_procedural() -> void:
	var skin := _mat(Color(0.05, 0.14, 0.2), 0.35, Color(0.1, 0.6, 1.0), 0.5)
	var stripe := _mat(Color(0.2, 0.5, 0.7), 0.3, Color(0.3, 0.9, 1.0), 1.0)
	_eye_mat = _mat(Color(0.1, 0.1, 0.0), 0.3, Color(1.0, 0.95, 0.2), 1.2)
	# Head (this node's local origin, nose toward -Z).
	var head := SphereMesh.new()
	head.radius = 0.28
	head.height = 0.5
	var hi := _mesh(_rig, head, skin, Vector3.ZERO)
	hi.scale = Vector3(1.0, 0.8, 1.35)
	_hit_node = hi
	for side in [-1.0, 1.0]:
		var s: float = side
		var eye := SphereMesh.new()
		eye.radius = 0.06
		eye.height = 0.12
		_mesh(_rig, eye, _eye_mat, Vector3(s * 0.17, 0.1, -0.2))
	for i in range(1, EEL_SEGMENTS):
		var f := float(i) / float(EEL_SEGMENTS)
		var r := lerpf(0.25, 0.06, f)
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = r * 2.0
		var mi := MeshInstance3D.new()
		sm.material = stripe if i % 3 == 0 else skin
		mi.mesh = sm
		mi.top_level = true
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_segs.append(mi)
	_glow_light = OmniLight3D.new()
	_glow_light.light_color = Color(0.3, 0.9, 1.0)
	_glow_light.light_energy = 0.4
	_glow_light.omni_range = 4.0
	add_child(_glow_light)

func _weave_pos(a: float) -> Vector3:
	var r := orbit_radius + 0.45 * sin(a * 2.3)
	return _clamp_pos(anchor + Vector3(cos(a) * r, sin(a * 1.7) * 0.9, sin(a) * r))

func _place_segments() -> void:
	# Follow-the-leader body with a travelling sine ripple.
	var prev := global_position
	for i in _segs.size():
		var p: Vector3 = _seg_pos[i + 1]
		var dir := p - prev
		if dir.length_squared() < 0.0001:
			dir = Vector3(0, 0, 1)
		p = prev + dir.normalized() * EEL_SPACING
		_seg_pos[i + 1] = p
		prev = p
		var wiggle := Vector3.UP.cross(dir.normalized())
		_segs[i].global_position = p + wiggle * sin(_time * 7.0 - float(i) * 0.7) * 0.07 * float(i) * 0.4

# ---------------------------------------------------------------- reset / flash

func reset_to_idle() -> void:
	if not alive:
		return
	_t = 0.0
	_bitten = false
	_cooldown = 1.5
	state = State.PATROL if kind == Kind.SHARK else State.WEAVE

func _set_flash(col: Color, amount: float) -> void:
	for e in _flash_mats:
		var m: StandardMaterial3D = e["mat"]
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = amount

## Brief red -> cyan hit flash, then back to resting emission.
func _flash() -> void:
	_set_flash(Color(1.0, 0.2, 0.25), 2.5)
	var tw := create_tween()
	tw.tween_interval(0.06)
	tw.tween_callback(func() -> void: _set_flash(Color(0.2, 0.95, 1.0), 2.5))
	tw.tween_interval(0.07)
	tw.tween_callback(func() -> void:
		for e in _flash_mats:
			var m: StandardMaterial3D = e["mat"]
			var en: float = e["energy"]
			m.emission = e["color"]
			m.emission_energy_multiplier = en
			m.emission_enabled = en > 0.0
	)

func take_hit(dmg: float) -> void:
	if not alive:
		return
	preload("res://scripts/data_chips.gd").note_hit(self)
	hp -= dmg
	_flash()
	if hp <= 0.0:
		_die()
		return
	if kind == Kind.SHARK:
		_stagger = 0.45
		state = State.RECOVER
		_t = 0.0
		_charge_left = 0.0
		_glide_speed = 2.0
		_set_thruster(0.0, false)
		var away := global_position - _player_center()
		_heading = away.normalized() if away.length_squared() > 0.001 else _heading
	else:
		if state == State.TELEGRAPH:
			state = State.RECOVER
			_t = 0.0

func _die() -> void:
	alive = false
	remove_from_group("blade_target")
	preload("res://scripts/data_chips.gd").on_enemy_defeated(self)
	emit_signal("defeated", self)
	if _glow_light != null:
		_glow_light.light_energy = 0.0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "global_position", global_position + Vector3(0.0, -1.5, 0.0), 1.1).set_trans(Tween.TRANS_QUAD)
	if kind == Kind.SHARK:
		tw.tween_property(_rig, "rotation:z", PI, 0.9)
	tw.tween_property(_rig, "scale", Vector3.ONE * 0.05, 1.1).set_delay(0.3)
	for s in _segs:
		tw.tween_property(s, "scale", Vector3.ONE * 0.05, 1.0).set_delay(0.3)
	tw.chain().tween_callback(func() -> void:
		for s in _segs:
			if is_instance_valid(s):
				s.queue_free()
		queue_free()
	)

# ---------------------------------------------------------------- brains

func _physics_process(delta: float) -> void:
	if not alive:
		return
	_time += delta
	_t += delta
	_cooldown = maxf(_cooldown - delta, 0.0)
	if kind == Kind.SHARK:
		_shark_step(delta)
	else:
		_eel_step(delta)

func _shark_step(delta: float) -> void:
	if _tail != null:
		var wag_rate := 3.0 if state == State.PATROL else (14.0 if state == State.CHARGE else 6.0)
		_tail.rotation.y = sin(_time * wag_rate) * 0.35
	if _model_holder != null:
		# Static model: procedural swim motion. Faster and harder while charging.
		var ph := _time * (3.0 if state == State.PATROL else (14.0 if state == State.CHARGE else 6.0)) * techno_shark_anim_speed
		_model_holder.rotation.y = deg_to_rad(techno_shark_flip_offset) + sin(ph) * 0.16
		_model_holder.rotation.z = sin(ph + 1.0) * 0.06
	var pc := _player_center()
	match state:
		State.PATROL:
			if _eye_mat != null:
				_eye_mat.emission_energy_multiplier = 0.6
			if _glow_light != null:
				_glow_light.light_energy = 0.0
			var wp := lane_points[_lane_i]
			var to := wp - global_position
			if to.length() < 1.2:
				_lane_i = (_lane_i + 1) % lane_points.size()
			else:
				_orient(to, 2.2, delta)
				global_position = _clamp_pos(global_position + _heading * patrol_speed * delta)
			if _targetable() and _cooldown <= 0.0 and global_position.distance_to(pc) < detect_range:
				state = State.LOCK
				_t = 0.0
		State.LOCK:
			# Telegraph: turn to face the player, glow red and shudder.
			var to2 := pc - global_position
			_orient(to2, 7.0, delta)
			var k := clampf(_t / maxf(thruster_charge_time, 0.05), 0.0, 1.0)
			_set_thruster(0.15 + 0.85 * k * (0.7 + 0.3 * sin(_time * 40.0)), false)
			if _eye_mat != null:
				_eye_mat.emission_energy_multiplier = 0.6 + 4.0 * k
			if _glow_light != null:
				_glow_light.light_energy = 2.5 * k
			_rig.position = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * 0.04 * k
			if not _targetable():
				state = State.PATROL
				_rig.position = Vector3.ZERO
				_set_thruster(0.0, false)
			elif _t >= thruster_charge_time:
				_rig.position = Vector3.ZERO
				_charge_dir = (pc - global_position).normalized()
				_charge_left = thruster_burst_duration if _model_holder != null else 1.15
				_bitten = false
				_glide_speed = 0.0
				if _thruster_sfx != null:
					_thruster_sfx.pitch_scale = randf_range(0.92, 1.08)
					_thruster_sfx.play()
				state = State.CHARGE
				_t = 0.0
		State.CHARGE:
			_orient(_charge_dir, 12.0, delta)
			var burst := charge_speed
			if _model_holder != null:
				# Sudden jet burst: ramps to full thrust in ~0.08 s.
				burst = thruster_lunge_speed * clampf(_t / 0.08, 0.0, 1.0)
				_set_thruster(1.0, true)
			_glide_speed = burst
			global_position = _clamp_pos(global_position + _charge_dir * burst * delta)
			_charge_left -= delta
			var mouth := global_position + _charge_dir * 1.5
			if not _bitten and _targetable() and mouth.distance_to(pc) < 1.35:
				_bitten = true
				emit_signal("hit_player", self, bite_damage)
			if _charge_left <= 0.0 or (_bitten and _t > 0.25):
				_set_thruster(0.0, false)
				state = State.RECOVER
				_t = 0.0
		State.RECOVER:
			if _eye_mat != null:
				_eye_mat.emission_energy_multiplier = lerpf(_eye_mat.emission_energy_multiplier, 0.6, 4.0 * delta)
			if _glow_light != null:
				_glow_light.light_energy = lerpf(_glow_light.light_energy, 0.0, 5.0 * delta)
			# Decelerate from the burst so the player can dodge and counter-attack.
			_glide_speed = move_toward(_glide_speed, 0.3, 12.0 * delta)
			_set_thruster(0.0, false)
			global_position = _clamp_pos(global_position + _heading * _glide_speed * delta)
			# Peel away from walls instead of nosing into them.
			var p := global_position
			if p.x <= bounds_min.x + 0.1 or p.x >= bounds_max.x - 0.1 or p.z <= bounds_min.z + 0.1 or p.z >= bounds_max.z - 0.1:
				_orient(Vector3.ZERO - Vector3(p.x, 0.0, p.z), 3.0, delta)
			if _t >= 1.3 + _stagger:
				_stagger = 0.0
				_cooldown = 1.2
				state = State.PATROL
				# Rejoin the nearest lane point so it doesn't cut through walls.
				var best := 0
				var bd := 1.0e9
				for i in lane_points.size():
					var d := global_position.distance_to(lane_points[i])
					if d < bd:
						bd = d
						best = i
				_lane_i = best

func _eel_step(delta: float) -> void:
	if _eel_holder != null:
		# Static model: procedural undulation. Faster while winding up and lunging.
		var rate := 4.0
		if state == State.TELEGRAPH:
			rate = 16.0
		elif state == State.LUNGE:
			rate = 22.0
		var ph := _time * rate * techno_eel_anim_speed
		_eel_holder.rotation.y = deg_to_rad(techno_eel_flip_offset) + sin(ph) * 0.22
		_eel_holder.rotation.z = sin(ph + 1.2) * 0.12
	var pc := _player_center()
	match state:
		State.WEAVE:
			if _glow_light != null:
				_glow_light.light_energy = lerpf(_glow_light.light_energy, 0.4, 4.0 * delta)
			_angle += delta * 0.9
			var target := _weave_pos(_angle)
			var step := target - global_position
			global_position = global_position + step * clampf(3.0 * delta, 0.0, 1.0)
			_orient(step, 5.0, delta)
			if _targetable() and _cooldown <= 0.0 and global_position.distance_to(pc) < aggro_range:
				state = State.TELEGRAPH
				_t = 0.0
		State.TELEGRAPH:
			_orient(pc - global_position, 6.0, delta)
			var k := clampf(_t / 0.95, 0.0, 1.0)
			var flicker := 0.6 + 0.4 * sin(_time * 55.0)
			if _glow_light != null:
				_glow_light.light_energy = (1.0 + 7.0 * k) * flicker
				_glow_light.omni_range = lerpf(4.0, 7.0, k)
			if _eye_mat != null:
				_eye_mat.emission_energy_multiplier = 1.2 + 5.0 * k
			for e in _flash_mats:
				var m: StandardMaterial3D = e["mat"]
				if float(e["energy"]) > 0.0:
					m.emission_energy_multiplier = float(e["energy"]) * (1.0 + 4.0 * k * flicker)
			if not _targetable():
				state = State.WEAVE
				_restore_glow()
			elif _t >= 0.95:
				_charge_dir = (pc - global_position).normalized()
				_charge_left = 0.25
				state = State.LUNGE
				_t = 0.0
		State.LUNGE:
			_orient(_charge_dir, 14.0, delta)
			global_position = _clamp_pos(global_position + _charge_dir * 8.0 * delta)
			_charge_left -= delta
			if _charge_left <= 0.0:
				_release_shock()
				state = State.RECOVER
				_t = 0.0
		State.RECOVER:
			_restore_glow()
			var back := _weave_pos(_angle) - global_position
			global_position = global_position + back * clampf(1.2 * delta, 0.0, 1.0)
			_orient(back, 3.0, delta)
			if _t >= 1.6:
				_cooldown = 1.0
				state = State.WEAVE
	_place_segments()

func _restore_glow() -> void:
	for e in _flash_mats:
		var m: StandardMaterial3D = e["mat"]
		m.emission_energy_multiplier = float(e["energy"])
	if _glow_light != null:
		_glow_light.omni_range = 4.0

func _release_shock() -> void:
	# Expanding electric ring/sphere; damage is decided at the instant of release.
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.4, 0.9, 1.0, 0.55)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.material = mat
	ball.mesh = sm
	ball.top_level = true
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ball)
	ball.global_position = global_position
	var final_scale := maxf(shock_range, 0.5) * 2.0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ball, "scale", Vector3.ONE * final_scale, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.3)
	tw.chain().tween_callback(ball.queue_free)
	if _targetable() and global_position.distance_to(_player_center()) <= shock_range:
		emit_signal("hit_player", self, shock_damage)
