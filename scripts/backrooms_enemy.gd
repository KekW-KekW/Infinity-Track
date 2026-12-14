extends "res://scripts/car_enemy_base.gd"
## Backrooms Car creatures (backrooms_car_1), after the two reference pictures:
##   Kind.PALE    (enemy_backrooms_pale)    Pale Stalker: a tall, gaunt, hairless figure with waxy grey-white skin, black hollow eye
##                                          sockets, a hanging mouth and ribs standing out. Crouches behind partitions, screams
##                                          when it spots you, sprints, and claws after a short wind-up (the pupils flare).
##   Kind.TWISTED (enemy_backrooms_twisted) Twisted One: a black figure wound in wet vines, long tendril fingers trailing to its
##                                          knees, tendrils rising off its head and roots spreading from its feet. Lurches slowly
##                                          but swipes far; the fibres glow ember during the wind-up. Only every second hit
##                                          staggers it.
##   Kind.SMILER  (enemy_backrooms_smiler)  Smiler: living darkness waiting in a dark alcove, a white grin and two slits of eyes.
##                                          Glides out fast when you come near, the grin widening before it lunges.
## Pale and Twisted wear the Mixamo "Mannequin" body with clip libraries from scripts/tools/build_backrooms_models.gd; the
## Smiler is shader smoke. All of them find their way through the maze with the car's steer / keep_in / sight callables (and
## through the walls that have no collision), have a solid enemy body (enemy_body.gd), take the Laser Light Blade through
## Elements.blade_hit (1.5x triangle), flash on hits and burst chip_reward_min..max Data Chips.
## The car pushes in before add_child: kind, hp, move_speed, enemy_element, chip_reward_min/max, steer, keep_in, sight, home, bounds.

enum Kind { PALE, SMILER, TWISTED }
enum State { LURK, ROUSE, CHASE, WINDUP, STRIKE, RECOVER, STAGGER, DEAD }

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const Kit := preload("res://scripts/pirate_kit.gd")
const M := preload("res://scripts/backrooms_materials.gd")
const LIBS := ["res://assets/backrooms/crew/pale.res", "", "res://assets/backrooms/crew/twisted.res"]
const HEIGHTS := [2.05, 2.1, 2.35]
const EMBER := Color(2.4, 0.7, 0.3)

var kind: int = Kind.PALE
var move_speed: float = 2.4
var chip_reward_min: int = 1
var chip_reward_max: int = 3
## func(pos, target, radius) -> Vector3, func(pos, radius) -> Vector3, func(a, b) -> bool; all car space.
var steer: Callable
var keep_in: Callable
var sight: Callable
## func(a, b) -> bool like sight, but no-collision walls block it (they look solid). The Smiler wakes only on this.
var eyesight: Callable
var smiler_speed_mult: float = 2.2
var smiler_sight_range: float = 12.0
var home: Vector3 = Vector3.ZERO

var state: int = State.LURK
var aggro_range: float = 14.0
var notice_range: float = 4.5
var telegraph: float = 0.6
var strike_range: float = 1.8
var recover_time: float = 1.0
var speed_mult: float = 1.0
var lunge_speed: float = 0.0

var _anim: AnimationPlayer
var _lib: AnimationLibrary
var _clip: StringName = &""
var _body_mats: Array[StandardMaterial3D] = []
var _eye_mat: StandardMaterial3D
var _struck: bool = false
var _goal: Vector3 = Vector3.ZERO
var _steer_t: float = 0.0
var _hits: int = 0
var _swing: StringName = &"attack"
var _radius: float = 0.38
var _smoke: Array[ShaderMaterial] = []
var _grin_mat: StandardMaterial3D
var _grin_root: Node3D
var _tendril_mats: Array[ShaderMaterial] = []
var _glow_v: float = 0.0
static var _mesh_cache: Dictionary = {}

func _ready() -> void:
	model_height = HEIGHTS[kind]
	_time = randf() * 5.0
	match kind:
		Kind.PALE:
			contact_damage = 12.0
			telegraph = 0.55
			strike_range = 1.75
			recover_time = 0.9
			speed_mult = 1.15
			aggro_range = 15.0
			lunge_speed = 4.0
			spark_color = Color(2.0, 1.9, 1.7)
			body_radius = 0.36
		Kind.TWISTED:
			contact_damage = 17.0
			telegraph = 0.85
			strike_range = 2.6
			recover_time = 1.25
			speed_mult = 0.8
			aggro_range = 13.0
			lunge_speed = 2.0
			spark_color = Color(1.6, 0.5, 0.3)
			body_radius = 0.42
		_:
			contact_damage = 14.0
			telegraph = 0.5
			strike_range = 1.7
			recover_time = 1.1
			speed_mult = smiler_speed_mult
			aggro_range = smiler_sight_range
			notice_range = 0.0 # never wakes through a wall just because you are close; it has to see you
			lunge_speed = 7.0
			spark_color = Color(2.2, 2.2, 2.2)
			body_radius = 0.42
	body_height = model_height * 0.9
	_radius = body_radius
	_hit_offset = Vector3(0.0, model_height * (0.68 if kind == Kind.SMILER else 0.55), 0.0)
	if home == Vector3.ZERO:
		home = position
	_goal = position
	super._ready()

# ================================================================= looks

func _attach_model() -> bool:
	if kind == Kind.SMILER:
		_build_smiler()
		return true
	var path: String = LIBS[kind]
	if not ResourceLoader.exists(path):
		return false
	_lib = load(path)
	var inst := (load(String(_lib.get_meta("model"))) as PackedScene).instantiate() as Node3D
	var holder := MixamoModel.fit(inst, model_height)
	holder.scale *= Vector3(0.86, 1.0, 0.86) if kind == Kind.PALE else Vector3(0.8, 1.0, 0.8)
	_rig.add_child(holder)
	for old in inst.find_children("*", "AnimationPlayer", true, false):
		old.free()
	_anim = AnimationPlayer.new()
	inst.add_child(_anim)
	_anim.add_animation_library(&"", _lib)
	_anim.playback_default_blend_time = 0.2
	_body_mats = MixamoModel.own_materials(inst)
	for m in _body_mats:
		m.albedo_texture = null
		m.normal_enabled = false
		if kind == Kind.PALE: # waxy, bloodless skin
			m.albedo_color = Color(0.8, 0.79, 0.75)
			m.roughness = 0.5
			m.rim_enabled = true
			m.rim = 0.35
			m.rim_tint = 0.6
		else: # wet black fibre
			m.albedo_color = Color(0.035, 0.03, 0.034)
			m.roughness = 0.38
			m.metallic_specular = 0.7
		_flash_entries.append({"mat": m, "color": Color(0, 0, 0), "energy": 0.0})
	if kind == Kind.PALE:
		_gaunt(inst)
		_dress_pale(inst)
	else:
		_dress_twisted(inst)
	_play(&"idle")
	_anim.seek(randf() * _anim.current_animation_length, true)
	return true

## Pale Stalker proportions: a narrow chest, stick-thin limbs and over-long forearms and fingers. The clips only carry
## rotations (and the hip position), so these pose scales stay put while they play.
func _gaunt(inst: Node3D) -> void:
	var skel := MixamoModel.skeleton_of(inst)
	if skel == null:
		return
	var scales := {
		"Spine2": Vector3(0.84, 1.0, 0.78),
		"LeftArm": Vector3(0.78, 1.0, 0.78), "RightArm": Vector3(0.78, 1.0, 0.78),
		"LeftForeArm": Vector3(0.85, 1.2, 0.85), "RightForeArm": Vector3(0.85, 1.2, 0.85),
		"LeftUpLeg": Vector3(0.76, 1.0, 0.76), "RightUpLeg": Vector3(0.76, 1.0, 0.76),
		"LeftLeg": Vector3(0.85, 1.0, 0.85), "RightLeg": Vector3(0.85, 1.0, 0.85),
	}
	for bone_name: String in scales:
		var b := MixamoModel.bone(skel, bone_name)
		if b >= 0:
			skel.set_bone_pose_scale(b, scales[bone_name])

## No library file: a plain figure, so the car still works.
func _build_placeholder() -> void:
	var m := _mat(Color(0.75, 0.74, 0.7) if kind == Kind.PALE else Color(0.04, 0.03, 0.03), 0.6)
	_cyl(_rig, 0.2, model_height * 0.75, m, Vector3(0, model_height * 0.4, 0), 0.16)
	_sphere(_rig, 0.15, m, Vector3(0, model_height * 0.88, 0))
	_eye_mat = _neon_mat(Color(1.2, 1.2, 1.1))
	_box(_rig, Vector3(0.18, 0.03, 0.03), _eye_mat, Vector3(0, model_height * 0.9, 0.13))

## Mesh placed on a bone; `t` = where it belongs (metres, rig space) while the body stands in its rest pose.
func _hang(inst: Node3D, bone_name: String, mesh: Mesh, t: Transform3D, mat: Material = null) -> MeshInstance3D:
	var skel := MixamoModel.skeleton_of(inst)
	var b := MixamoModel.bone(skel, bone_name)
	if b < 0:
		return null
	var holder := inst.get_parent() as Node3D
	var rest := holder.transform * MixamoModel.relative(skel, inst) * skel.get_bone_global_rest(b)
	var at := BoneAttachment3D.new()
	at.bone_name = skel.get_bone_name(b)
	skel.add_child(at)
	at.bone_idx = b
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if mat != null:
		mi.material_override = mat
	mi.transform = rest.affine_inverse() * t
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	at.add_child(mi)
	return mi

func _rest(inst: Node3D, bone_name: String) -> Vector3:
	var skel := MixamoModel.skeleton_of(inst)
	var b := MixamoModel.bone(skel, bone_name)
	if b < 0:
		return Vector3.ZERO
	var holder := inst.get_parent() as Node3D
	return (holder.transform * MixamoModel.relative(skel, inst) * skel.get_bone_global_rest(b)).origin

func _cached(id: String, build: Callable) -> ArrayMesh:
	if not _mesh_cache.has(id):
		M.register_creature_mats()
		var k := Kit.new()
		build.call(k)
		_mesh_cache[id] = k.one_mesh()
	return _mesh_cache[id]

## Pale Stalker: black eye sockets with pinpoint pupils, a long hanging mouth, ribs and spine knuckles, long fingers.
func _dress_pale(inst: Node3D) -> void:
	var head := _rest(inst, "Head")
	var top := _rest(inst, "HeadTop_End")
	var hh := top.y - head.y if top != Vector3.ZERO else 0.2
	var fz := head.z + hh * 0.52
	var socket := StandardMaterial3D.new()
	socket.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	socket.albedo_color = Color(0.0, 0.0, 0.0)
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_eye_mat.albedo_color = Color(0.9, 0.9, 0.85)
	var sock := SphereMesh.new()
	sock.radius = hh * 0.17
	sock.height = hh * 0.26
	sock.radial_segments = 12
	sock.rings = 6
	var pup := SphereMesh.new()
	pup.radius = hh * 0.025
	pup.height = hh * 0.05
	pup.radial_segments = 6
	pup.rings = 3
	for sx: float in [-1.0, 1.0]:
		var ep := Vector3(sx * hh * 0.2, head.y + hh * 0.45, fz)
		_hang(inst, "Head", sock, Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 1.25, 0.5)), ep), socket)
		_hang(inst, "Head", pup, Transform3D(Basis.IDENTITY, ep + Vector3(0.0, -hh * 0.03, hh * 0.05)), _eye_mat)
	var mouth := SphereMesh.new()
	mouth.radius = hh * 0.13
	mouth.height = hh * 0.5
	mouth.radial_segments = 12
	mouth.rings = 6
	_hang(inst, "Head", mouth, Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 1.0, 0.45)), Vector3(0.0, head.y + hh * 0.02, fz - hh * 0.04)), socket)
	var skin := _body_mats[0] if not _body_mats.is_empty() else null
	var ribs := _cached("pale_ribs", func(k: Kit) -> void:
		k.tint = Color(1, 1, 1)
		for i in 5:
			var y := -i * 0.055
			var w := 0.13 - i * 0.008
			for sx: float in [-1.0, 1.0]:
				var pts := Kit.smooth(PackedVector3Array([Vector3(sx * 0.02, y, 0.0), Vector3(sx * w * 0.6, y - 0.01, -0.012), Vector3(sx * w, y - 0.03, -0.06)]), 3)
				k.tube(M.DRYWALL, pts, 0.011, 0.007, 5))
	var sp := _rest(inst, "Spine2")
	var chest_z := sp.z + 0.11
	var rm := _hang(inst, "Spine2", ribs, Transform3D(Basis.IDENTITY, Vector3(0.0, sp.y + 0.02, chest_z)), skin)
	var knuck := _cached("pale_spine", func(k: Kit) -> void:
		k.tint = Color(1, 1, 1)
		for i in 7:
			k.ball(M.DRYWALL, Vector3(0.0, -i * 0.06, 0.0), Vector3(0.022, 0.018, 0.02), 6, 3))
	_hang(inst, "Spine1", knuck, Transform3D(Basis.IDENTITY, Vector3(0.0, sp.y + 0.05, sp.z - 0.1)), skin)
	var claw := _cached("pale_claws", func(k: Kit) -> void:
		k.tint = Color(1, 1, 1)
		for i in 4:
			var z := -0.03 + i * 0.02
			k.cyl(M.DRYWALL, Vector3(0.0, 0.0, z), Vector3(0.17, -0.03, z * 1.4), 0.008, 0.002, 5, false))
	for side in ["Left", "Right"]:
		var hp := _rest(inst, side + "Hand")
		var sgn := -1.0 if side == "Right" else 1.0
		_hang(inst, side + "Hand", claw, Transform3D(Basis(Vector3.UP, 0.0 if sgn > 0.0 else PI), hp + Vector3(sgn * 0.07, -0.01, 0.0)), skin)
	if rm != null:
		rm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Twisted One: vines spiralling down every limb, tendril fingers, a crown of tendrils, roots from the feet.
func _dress_twisted(inst: Node3D) -> void:
	_eye_mat = null
	var segs := [["LeftArm", "LeftForeArm"], ["LeftForeArm", "LeftHand"], ["RightArm", "RightForeArm"], ["RightForeArm", "RightHand"],
		["LeftUpLeg", "LeftLeg"], ["LeftLeg", "LeftFoot"], ["RightUpLeg", "RightLeg"], ["RightLeg", "RightFoot"], ["Spine", "Neck"]]
	var phase := 0.0
	for sg in segs:
		var a := _rest(inst, sg[0])
		var b := _rest(inst, sg[1])
		if a == Vector3.ZERO or b == Vector3.ZERO:
			continue
		var id := "tw_%s_%s" % [sg[0], sg[1]]
		var thick := 0.085 if sg[0] == "Spine" else 0.05
		var mesh := _cached(id, func(k: Kit) -> void:
			k.tint = Color(1, 1, 1)
			var axis := (b - a)
			var l := axis.length()
			var dir := axis / l
			var up := Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT
			var u := dir.cross(up).normalized()
			var v := dir.cross(u)
			for vine in 3:
				var pts := PackedVector3Array()
				var off := TAU * vine / 3.0
				for i in 13:
					var f := i / 12.0
					var ang := off + f * TAU * 1.3
					pts.append(a + dir * (f * l * 1.05 - 0.02) + (u * cos(ang) + v * sin(ang)) * thick * (0.9 + 0.3 * sin(f * 9.0 + vine)))
				k.tube(&"br_tendril", pts, 0.022, 0.016, 5))
		var mat := M.tendril()
		mat.set_shader_parameter("sway", 0.006)
		mat.set_shader_parameter("phase", phase)
		phase += 1.3
		_tendril_mats.append(mat)
		_hang(inst, sg[0], mesh, Transform3D.IDENTITY, mat)
	# Tendril fingers and long trailers from each hand, hanging down when the arm hangs.
	for side in ["Left", "Right"]:
		var hp := _rest(inst, side + "Hand")
		var sgn := -1.0 if side == "Right" else 1.0
		var fing := _cached("tw_fingers_" + side, func(k: Kit) -> void:
			k.tint = Color(1, 1, 1)
			for i in 5:
				var z := -0.05 + i * 0.025
				var l := 0.45 + 0.35 * float((i * 7) % 5) / 4.0
				var pts := Kit.smooth(PackedVector3Array([hp + Vector3(sgn * 0.06, 0.0, z), hp + Vector3(sgn * (0.06 + l * 0.45), -0.03, z * 1.6), hp + Vector3(sgn * (0.06 + l * 0.8), -0.1, z * 2.2 - 0.04), hp + Vector3(sgn * (0.06 + l), -0.22, z * 2.6 + 0.02)]), 4)
				k.tube(&"br_tendril", pts, 0.014, 0.003, 5))
		var fm := M.tendril()
		fm.set_shader_parameter("sway", 0.05)
		fm.set_shader_parameter("phase", phase)
		phase += 2.1
		_tendril_mats.append(fm)
		_hang(inst, side + "Hand", fing, Transform3D.IDENTITY, fm)
	var head := _rest(inst, "Head")
	var crown := _cached("tw_crown", func(k: Kit) -> void:
		k.tint = Color(1, 1, 1)
		for i in 7:
			var ang := -1.3 + i * (2.6 / 6.0)
			var base := head + Vector3(sin(ang) * 0.08, 0.1, -0.02 + cos(ang) * 0.03)
			var tip := base + Vector3(sin(ang) * 0.3, 0.35 + 0.15 * float(i % 3), -0.25 - 0.1 * float(i % 2))
			var pts := Kit.smooth(PackedVector3Array([base, base.lerp(tip, 0.4) + Vector3(0, 0.08, 0.05), tip]), 4)
			k.tube(&"br_tendril", pts, 0.022, 0.003, 5)
		k.ball(&"br_tendril", head + Vector3(0, 0.08, 0.0), Vector3(0.12, 0.14, 0.13), 10, 6))
	var cm := M.tendril()
	cm.set_shader_parameter("sway", 0.04)
	_tendril_mats.append(cm)
	_hang(inst, "Head", crown, Transform3D.IDENTITY, cm)
	for side in ["Left", "Right"]:
		var fp := _rest(inst, side + "Foot")
		var roots := _cached("tw_roots_" + side, func(k: Kit) -> void:
			k.tint = Color(1, 1, 1)
			for i in 4:
				var ang := TAU * i / 4.0 + 0.4
				var pts := Kit.smooth(PackedVector3Array([fp + Vector3(0, -0.02, 0), fp + Vector3(cos(ang) * 0.15, -fp.y + 0.03, sin(ang) * 0.15), fp + Vector3(cos(ang) * 0.32, -fp.y + 0.01, sin(ang) * 0.32)]), 3)
				k.tube(&"br_tendril", pts, 0.02, 0.004, 5))
		var rmat := M.tendril()
		rmat.set_shader_parameter("sway", 0.0)
		_tendril_mats.append(rmat)
		_hang(inst, side + "Foot", roots, Transform3D.IDENTITY, rmat)

## Smiler: stacked sheets of living dark smoke around a dark core, a glowing grin with teeth gaps and two slit eyes.
func _build_smiler() -> void:
	var core := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.38
	cap.height = 1.7
	core.mesh = cap
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.albedo_color = Color(0.005, 0.004, 0.005)
	core.material_override = cm
	core.position = Vector3(0.0, 1.05, -0.12)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rig.add_child(core)
	var sheets := [[Vector3(0, 1.1, -0.1), Vector2(1.7, 2.4)], [Vector3(-0.25, 0.8, 0.0), Vector2(1.3, 1.7)], [Vector3(0.3, 1.3, -0.2), Vector2(1.4, 2.0)],
		[Vector3(0, 1.75, 0.05), Vector2(1.2, 1.1)], [Vector3(0.1, 0.45, 0.1), Vector2(1.6, 1.0)], [Vector3(-0.15, 1.5, -0.3), Vector2(1.9, 2.2)]]
	for i in sheets.size():
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = sheets[i][1]
		var mat := M.smoke()
		mat.set_shader_parameter("seed", float(i) * 3.7 + randf() * 10.0)
		mat.render_priority = i
		qm.material = mat
		mi.mesh = qm
		mi.position = sheets[i][0]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rig.add_child(mi)
		_smoke.append(mat)
	_grin_root = Node3D.new()
	_grin_root.position = Vector3(0.0, 1.62, 0.34)
	_rig.add_child(_grin_root)
	_grin_mat = StandardMaterial3D.new()
	_grin_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_grin_mat.albedo_color = Color(1.6, 1.58, 1.5)
	_grin_mat.no_depth_test = false
	_grin_mat.render_priority = 10
	_flash_entries.append({"mat": _grin_mat, "color": Color(0, 0, 0), "energy": 0.0})
	var gap := StandardMaterial3D.new()
	gap.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gap.albedo_color = Color(0.0, 0.0, 0.0)
	gap.render_priority = 11
	var grin := MeshInstance3D.new()
	grin.mesh = _crescent(0.34, 0.13, 0.05, 24)
	grin.material_override = _grin_mat
	grin.position = Vector3(0.0, -0.14, 0.0)
	_grin_root.add_child(grin)
	for i in 13:
		var x := -0.29 + i * (0.58 / 12.0)
		var curve := 0.14 * (1.0 - pow(x / 0.34, 2.0))
		var tooth := MeshInstance3D.new()
		var bm := QuadMesh.new()
		bm.size = Vector2(0.008, 0.07 + curve * 0.4)
		tooth.mesh = bm
		tooth.material_override = gap
		tooth.position = Vector3(x, -0.14 - curve * 0.62 + 0.03, 0.004)
		_grin_root.add_child(tooth)
	var lip := MeshInstance3D.new()
	lip.mesh = _crescent(0.3, 0.028, 0.01, 20)
	lip.material_override = gap
	lip.position = Vector3(0.0, -0.165, 0.005)
	_grin_root.add_child(lip)
	_eye_mat = _grin_mat
	for sx: float in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		eye.mesh = _crescent(0.09, 0.035, 0.01, 12)
		eye.material_override = _grin_mat
		eye.position = Vector3(sx * 0.15, 0.08, 0.0)
		eye.rotation.z = sx * 0.25
		eye.scale = Vector3(1.0, -1.0, 1.0)
		_grin_root.add_child(eye)
	for c in _grin_root.get_children():
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_set_smiler_awake(0.0)

## Flat crescent (a smile) in the XY plane facing +Z: width `w`, depth `d` of the lower arc, `t` = thickness at the tips.
static func _crescent(w: float, d: float, t: float, n: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	for i in n:
		var x0 := lerpf(-w, w, float(i) / n)
		var x1 := lerpf(-w, w, float(i + 1) / n)
		var lo0 := -d * (1.0 - pow(x0 / w, 2.0)) - t * 0.5
		var lo1 := -d * (1.0 - pow(x1 / w, 2.0)) - t * 0.5
		var hi0 := -d * 0.35 * (1.0 - pow(x0 / w, 2.0)) + t * 0.5
		var hi1 := -d * 0.35 * (1.0 - pow(x1 / w, 2.0)) + t * 0.5
		st.add_vertex(Vector3(x0, hi0, 0.0))
		st.add_vertex(Vector3(x1, hi1, 0.0))
		st.add_vertex(Vector3(x1, lo1, 0.0))
		st.add_vertex(Vector3(x0, hi0, 0.0))
		st.add_vertex(Vector3(x1, lo1, 0.0))
		st.add_vertex(Vector3(x0, lo0, 0.0))
	return st.commit()

func _set_smiler_awake(v: float) -> void:
	for m in _smoke:
		m.set_shader_parameter("density", lerpf(0.75, 1.0, v))
	if _grin_mat != null:
		_grin_mat.albedo_color = Color(1.6, 1.58, 1.5) * lerpf(0.35, 1.0, v)
	if _grin_root != null:
		_grin_root.scale = Vector3(lerpf(0.85, 1.0, v), lerpf(0.8, 1.0, v), 1.0)

# ================================================================= animation + telegraph

func _play(clip: StringName, speed: float = 1.0, restart: bool = false) -> void:
	if _anim == null or not _lib.has_animation(clip):
		return
	if _clip != clip or restart:
		if restart:
			_anim.stop(true)
		_anim.play(clip)
		_clip = clip
	_anim.speed_scale = speed

func _strike_time(clip: StringName) -> float:
	return float(_lib.get_animation(clip).get_meta("strike", 0.6)) if _lib != null and _lib.has_animation(clip) else 0.6

## Wind-up glow, 0..1: pale pupils flare, tendril fibres burn ember, the Smiler's grin widens.
func _glow(v: float) -> void:
	_glow_v = v
	match kind:
		Kind.PALE:
			if _eye_mat != null:
				_eye_mat.albedo_color = Color(0.9, 0.9, 0.85).lerp(Color(3.0, 2.8, 2.4), v)
		Kind.TWISTED:
			for m in _tendril_mats:
				m.set_shader_parameter("glow", v * 3.0)
		_:
			if _grin_root != null:
				_grin_root.scale = Vector3(1.0 + v * 0.35, 1.0 + v * 0.5, 1.0)

func _apply_flash(v: float) -> void:
	super._apply_flash(v)
	for m in _smoke:
		m.set_shader_parameter("flash", v * 0.6)
	for m in _tendril_mats:
		m.set_shader_parameter("flash", v * 0.8)

# ================================================================= brain

func _update_enemy(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	match state:
		State.LURK:
			_play(&"idle", 0.8)
			position = position.lerp(home, clampf(delta * 0.5, 0.0, 1.0)) if position.distance_to(home) > 0.05 else position
			if kind == Kind.SMILER:
				_face_dir(to_p, 1.5, delta)
			if kind == Kind.SMILER:
				if _targetable() and dist < aggro_range and _eyes_on_player():
					_rouse()
			elif _targetable() and (dist < notice_range or (dist < aggro_range and _sees_player())):
				_rouse()
		State.ROUSE:
			_face_dir(to_p, 5.0, delta)
			if kind == Kind.SMILER:
				_set_smiler_awake(clampf(_t / 0.5, 0.0, 1.0))
			if _t >= (0.5 if kind == Kind.SMILER else 1.05):
				_enter(State.CHASE)
		State.CHASE:
			if not _targetable():
				_play(&"idle")
				return
			_steer_t -= delta
			if _steer_t <= 0.0 and steer.is_valid():
				_steer_t = 0.18
				_goal = steer.call(position, _player_pos(), _radius)
			var to_g := _goal - position
			to_g.y = 0.0
			var spd := move_speed * speed_mult
			if kind == Kind.TWISTED: # lurching: surges and stalls
				spd *= 0.75 + 0.45 * maxf(sin(_time * 3.1), 0.0)
			if to_g.length() > 0.05 and dist > strike_range * 0.7:
				var step := to_g.normalized() * minf(spd * delta, to_g.length())
				position += step
				_clamp_field()
				_face_dir(to_g, 7.0, delta)
			else:
				_face_dir(to_p, 7.0, delta)
			_play_move(spd)
			if dist <= strike_range and _sees_player():
				_begin_windup()
		State.WINDUP:
			_face_dir(to_p, 6.0, delta)
			_glow(clampf(_t / telegraph, 0.0, 1.0))
			if lunge_speed > 0.0 and _t > telegraph * 0.6 and dist > 0.9:
				position += Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * lunge_speed * delta
				_clamp_field()
			if _t >= telegraph:
				_strike()
		State.STRIKE:
			if _t >= 0.25:
				_glow(0.0)
				_enter(State.RECOVER)
		State.RECOVER:
			if _anim != null and (_clip == _swing) and not _anim.is_playing():
				_play(&"idle")
			if _t >= recover_time:
				_enter(State.CHASE)
		State.STAGGER:
			if _t >= 0.45:
				_enter(State.CHASE)
	if kind == Kind.SMILER and _grin_root != null and state != State.WINDUP:
		_grin_root.position.y = 1.62 + sin(_time * 1.7) * 0.03

func _face_dir(dir: Vector3, speed: float, delta: float) -> void:
	_face(dir, speed, delta)

func _sees_player() -> bool:
	if not sight.is_valid():
		return true
	return bool(sight.call(position, _player_pos()))

## Eyesight check from the head, wall-aware (no-collision walls block it too). Falls back to sight.
func _eyes_on_player() -> bool:
	if eyesight.is_valid():
		return bool(eyesight.call(position, _player_pos()))
	return _sees_player()

func _enter(s: int) -> void:
	state = s
	_t = 0.0

func _rouse() -> void:
	_enter(State.ROUSE)
	if kind == Kind.SMILER:
		return
	_play(&"scream", 1.2, true)

func _play_move(spd: float) -> void:
	if _anim == null:
		return
	var h := model_height / 1.8
	if kind == Kind.PALE:
		_play(&"run", clampf(spd / (3.4 * h), 0.6, 1.8))
	else:
		_play(&"walk", clampf(spd / (0.75 * h), 0.6, 2.4))

func _begin_windup() -> void:
	_enter(State.WINDUP)
	_struck = false
	if _anim == null:
		return
	_swing = &"attack"
	if kind == Kind.TWISTED and randf() < 0.35 and _lib.has_animation(&"attack_b"):
		_swing = &"attack_b"
	# Time the clip so its fastest frame lands exactly when the wind-up ends.
	var st := _strike_time(_swing)
	_play(_swing, clampf(st / maxf(telegraph, 0.1), 0.4, 3.0), true)

func _strike() -> void:
	_enter(State.STRIKE)
	if _struck:
		return
	_struck = true
	var fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	var now := _flat_to_player()
	if _targetable() and now.length() <= strike_range + 0.4 and (now.length() < 1.0 or now.normalized().dot(fwd) > 0.2) and _player_pos().y - global_position.y < 1.8 and _sees_player():
		hit_player.emit(self)
	if _anim != null:
		_anim.speed_scale = 1.0

func _on_hit() -> void:
	_hits += 1
	if state == State.LURK or state == State.ROUSE:
		if kind == Kind.SMILER:
			_set_smiler_awake(1.0)
		_enter(State.CHASE)
		return
	var staggers := kind != Kind.TWISTED or _hits % 2 == 0
	if staggers and hp > 0.0 and state != State.STRIKE:
		_glow(0.0)
		_enter(State.STAGGER)
		_play(&"hit", 1.4, true)
		var back := -_flat_to_player().normalized() * (0.35 if kind != Kind.SMILER else 0.8)
		position += back
		_clamp_field()

func _clamp_field() -> void:
	if keep_in.is_valid():
		position = keep_in.call(position, _radius)
	position.x = clampf(position.x, bounds.position.x, bounds.end.x)
	position.z = clampf(position.z, bounds.position.y, bounds.end.y)
	position.y = 0.0

func _body_active() -> bool:
	return alive

func reset_to_idle() -> void:
	super.reset_to_idle()
	_glow(0.0)
	if state != State.LURK and state != State.DEAD:
		_enter(State.CHASE)

## Its own chip burst (chip_reward_min..max), then the death: Mixamo bodies play a death clip and sink, the Smiler dissolves.
func _die() -> void:
	if alive and is_inside_tree() and chip_reward_max > 0 and not has_meta(&"_chips_dropped"):
		set_meta(&"_chips_dropped", true)
		var lo := mini(chip_reward_min, chip_reward_max)
		var hi := maxi(chip_reward_min, chip_reward_max)
		var count := randi_range(maxi(lo, 0), maxi(hi, 0))
		var origin := get_hit_center()
		var parent: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
		for i in count:
			var chip := Node3D.new()
			chip.set_script(load(DataChips.PICKUP_SCRIPT_PATH))
			chip.set("magnet_radius", DataChips.chip_magnet_radius)
			chip.set("is_magenta", i % 2 == 1)
			parent.add_child(chip)
			var ang := randf() * TAU
			chip.global_position = origin + Vector3(cos(ang) * 0.25, 0.1, sin(ang) * 0.25)
			chip.set("burst_velocity", Vector3(cos(ang) * randf_range(1.2, 2.4), randf_range(2.2, 3.6), sin(ang) * randf_range(1.2, 2.4)))
		DataChips._maybe_drop_potion(parent, origin)
	alive = false
	state = State.DEAD
	remove_from_group("blade_target")
	_glow(0.0)
	_spark_burst(true)
	DataChips.on_enemy_defeated(self)
	defeated.emit(self)
	var tw := create_tween()
	if kind == Kind.SMILER:
		tw.set_parallel(true)
		for m in _smoke:
			tw.tween_method(func(v: float) -> void: m.set_shader_parameter("dissolve", v), 0.0, 1.0, 0.7)
		if _grin_mat != null:
			tw.tween_property(_grin_mat, "albedo_color", Color(0, 0, 0), 0.5)
		if _grin_root != null:
			tw.tween_property(_grin_root, "scale", Vector3(1.6, 0.2, 1.0), 0.5)
		tw.chain().tween_callback(queue_free)
		return
	if _anim == null:
		tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.22)
	else:
		var clip: StringName = &"die"
		if _lib.has_animation(&"die_b") and randf() < 0.5:
			clip = &"die_b"
		_play(clip, 1.3, true)
		tw.tween_interval(_lib.get_animation(clip).length / 1.3 + 0.6)
		tw.tween_property(_rig, "position:y", -1.2, 1.0).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
