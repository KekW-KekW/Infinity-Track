extends "res://scripts/car_enemy_base.gd"
## Undead Asylum car enemies (asylum_car_1). Mixamo characters with clip libraries built by scripts/tools/build_asylum_models.gd:
##   Kind.HOLLOW   (enemy_asylum_hollow)   : "Prisoner B Styperek" in his striped rags, grey-skinned, iron cuffs and a trailing chain.
##                                          Shambles at you (zombie walk), lunges with a clawing two-hand attack after a clear wind-up.
##   Kind.KNIGHT   (enemy_undead_knight)   : "Paladin J Nordstrom" plate gone black and rusted, a tattered cape, a great sword. Advances
##                                          steadily, alternates a diagonal cleave and an overhead chop; the blade glows ember as it
##                                          winds up. Heavy armour: only every third blade hit makes it flinch. Hits drain OVER CHARGE.
##   Kind.CROSSBOW (enemy_asylum_crossbow) : "Knight D Pelegrini" (hooded crusader, faded tabard) with a heavy crossbow. Holds a ledge or
##                                          cell alcove: tracks you with an ember sight-line, then the line LOCKS and flares for a
##                                          moment before the bolt flies down that fixed lane (asylum_bolt.gd): sprint or roll out of it,
##                                          or slash the bolt aside. Steps to a new spot while it reloads.
## All three: blade_target via car_enemy_base (hit flash, 1.5x element triangle through Elements.blade_hit), solid enemy body
## (enemy_body.gd), their own 1..3 Data Chips burst on death, then a death clip and they sink away.
## The car pushes in before add_child: kind, hp, move_speed, telegraph_time, ..., ground / keep_in callables (car space), home.

enum Kind { HOLLOW, KNIGHT, CROSSBOW }
enum State { IDLE, ROUSE, CHASE, WINDUP, RECOVER, STAGGER, AIM, LOCK, RELOAD, DEAD }

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const Kit := preload("res://scripts/pirate_kit.gd")
const M := preload("res://scripts/asylum_materials.gd")
const BoltScript := preload("res://scripts/asylum_bolt.gd")
const DIR := "res://assets/asylum/crew/"
const FILES := ["hollow", "knight", "crossbow"]
const HEIGHTS := [1.8, 2.12, 1.86]
const WALK_REF := [0.62, 1.25, 1.2] # metres per second the walk clips cover at speed 1
const EMBER := Color(2.6, 0.85, 0.2)

var kind: int = Kind.HOLLOW
var move_speed: float = 2.2
var telegraph_time: float = 0.9
var strike_range: float = 2.0
var recover_time: float = 1.1
var aggro_range: float = 17.0
## Extra OVER CHARGE drained when this enemy lands a hit (the car adds it on top of its asylum_stamina_drain).
var overcharge_drain: float = 0.0
var chip_reward_min: int = 1
var chip_reward_max: int = 3
## Crossbow
var fire_interval: float = 3.2
var bolt_speed: float = 15.0
var aim_time: float = 1.15
var lock_time: float = 0.5
var bolt_damage: float = 12.0
var strafe_range: float = 1.4
## Pre-shot arrowhead glint (replaces the old aim line): a 4-point star at the loaded bolt's tip, shown only during the lock-in right before the bolt leaves.
var shine_size: float = 0.286 ## full width of the star in metres (mostly empty, so it reads small)
var shine_brightness: float = 1.0 ## peak strength (0..1), additive so it stays soft
var shine_distance: float = 0.02 ## small extra offset forward of the bolt tip along the aim direction
var shine_color: Color = Color(1.0, 0.93, 0.78) ## tint of the star arms and halo
var shine_light_energy: float = 0.35 ## peak energy of the small point light at the tip
var shine_light_range: float = 1.6 ## reach of that point light in metres
## func(x, z) -> float (car space): floor height. func(pos: Vector3, radius: float) -> Vector3: nearest allowed spot.
var ground: Callable
var keep_in: Callable
## Crossbowmen keep to their post: its car-space position (y = the ledge they stand on).
var home: Vector3 = Vector3.ZERO

var state: int = State.IDLE
var _anim: AnimationPlayer
var _lib: AnimationLibrary
var _body_mats: Array[StandardMaterial3D] = []
var _weapon_mats: Array[StandardMaterial3D] = []
var _eye_mat: StandardMaterial3D
var _clip: StringName = &""
var _struck: bool = false
var _swing: StringName = &"cleave"
var _swings: int = 0
var _hits_taken: int = 0
var _stagger_cd: float = 0.0
var _muzzle: Node3D
var _loaded: Node3D
var _beam: MeshInstance3D
var _beam_mat: ShaderMaterial
static var _beam_shader: Shader
var _beam_light: OmniLight3D
var _lock_dir: Vector3 = Vector3.FORWARD
var _strafe_to: Vector3 = Vector3.ZERO
var _radius: float = 0.4
static var _gear: Dictionary = {}

func _ready() -> void:
	model_height = HEIGHTS[kind]
	spark_color = Color(2.2, 1.1, 0.45)
	_hit_offset = Vector3(0.0, model_height * 0.55, 0.0)
	_time = randf() * 5.0
	_radius = 0.42 if kind == Kind.KNIGHT else 0.34
	if kind == Kind.CROSSBOW:
		contact_damage = bolt_damage
		_strafe_to = home
	super._ready()

# ---------------------------------------------------------------- model + gear

func _attach_model() -> bool:
	var path: String = DIR + FILES[kind] + ".res"
	if not ResourceLoader.exists(path):
		return false
	_lib = load(path)
	var inst := (load(String(_lib.get_meta("model"))) as PackedScene).instantiate() as Node3D
	_rig.add_child(MixamoModel.fit(inst, model_height))
	for old in inst.find_children("*", "AnimationPlayer", true, false):
		old.free()
	_anim = AnimationPlayer.new()
	inst.add_child(_anim)
	_anim.add_animation_library(&"", _lib)
	_anim.playback_default_blend_time = 0.2
	_body_mats = MixamoModel.own_materials(inst)
	for m in _body_mats:
		match kind:
			Kind.KNIGHT: # blackened, rust-dulled plate
				m.albedo_color = Color(0.36, 0.33, 0.32)
				m.roughness = 0.62
				m.metallic_specular = 0.35
			Kind.HOLLOW: # grave-grey skin, filthy rags
				m.albedo_color = Color(0.66, 0.68, 0.63)
				m.roughness = 0.92
			_: # dust-faded tabard and hood
				m.albedo_color = Color(0.6, 0.54, 0.5)
				m.roughness = 0.88
		_flash_entries.append({"mat": m, "color": Color(0, 0, 0), "energy": 0.0})
	_eyes(inst)
	match kind:
		Kind.KNIGHT:
			_arm_knight(inst)
		Kind.HOLLOW:
			_arm_hollow(inst)
		Kind.CROSSBOW:
			_arm_crossbow(inst)
	_play(&"aim" if kind == Kind.CROSSBOW else &"idle")
	_anim.seek(randf() * _anim.current_animation_length, true)
	return true

## No crew files: a plain figure, so the car still works.
func _build_placeholder() -> void:
	var m := _mat(Color(0.3, 0.29, 0.28), 0.8)
	_cyl(_rig, 0.28, 1.5, m, Vector3(0, 0.75, 0), 0.22)
	_sphere(_rig, 0.18, m, Vector3(0, 1.66, 0))
	_eye_mat = _mat(Color(0.05, 0.02, 0.0), 0.5, 0.0, EMBER, 1.5)
	_box(_rig, Vector3(0.22, 0.04, 0.04), _eye_mat, Vector3(0, 1.68, 0.17))
	if kind == Kind.CROSSBOW:
		_muzzle = Node3D.new()
		_muzzle.position = Vector3(0.2, 1.4, 0.6)
		_rig.add_child(_muzzle)

## Hangs a mesh on a bone; `t` = where it belongs (metres, rig space) while the character stands in its rest (T) pose.
func _hang(inst: Node3D, bone_name: String, mesh: Mesh, t: Transform3D, from_bone: bool = true) -> MeshInstance3D:
	var skel := MixamoModel.skeleton_of(inst)
	var b := MixamoModel.bone(skel, bone_name)
	if b < 0:
		return null
	var holder := inst.get_parent() as Node3D
	var rest := holder.transform * MixamoModel.relative(skel, inst) * skel.get_bone_global_rest(b)
	if from_bone:
		t.origin += rest.origin
	var at := BoneAttachment3D.new()
	at.bone_name = skel.get_bone_name(b)
	skel.add_child(at)
	at.bone_idx = b
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = rest.affine_inverse() * t
	at.add_child(mi)
	return mi

## Where a bone sits in the rest pose (rig space, metres).
func _rest_pos(inst: Node3D, bone_name: String) -> Vector3:
	var skel := MixamoModel.skeleton_of(inst)
	var b := MixamoModel.bone(skel, bone_name)
	if b < 0:
		return Vector3.ZERO
	var holder := inst.get_parent() as Node3D
	return (holder.transform * MixamoModel.relative(skel, inst) * skel.get_bone_global_rest(b)).origin

func _gear_mesh(id: String, build: Callable) -> ArrayMesh:
	if not _gear.has(id):
		M.register()
		var k := Kit.new()
		build.call(k)
		_gear[id] = k.one_mesh()
	return _gear[id]

func _eyes(inst: Node3D) -> void:
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var col: Color = [Color(1.4, 1.5, 1.2), EMBER, EMBER][kind]
	_eye_mat.albedo_color = col
	var sm := SphereMesh.new()
	sm.radius = 0.016 if kind != Kind.KNIGHT else 0.02
	sm.height = sm.radius * 1.4
	sm.radial_segments = 8
	sm.rings = 4
	sm.material = _eye_mat
	var head := _rest_pos(inst, "Head")
	var top := _rest_pos(inst, "HeadTop_End")
	var hh := top.y - head.y if top != Vector3.ZERO else model_height * 0.1
	var fwd: float = [0.095, 0.12, 0.1][kind]
	for sx: float in [-1.0, 1.0]:
		_hang(inst, "Head", sm, Transform3D(Basis.IDENTITY, Vector3(sx * 0.034, head.y + hh * 0.42, head.z + fwd)), false)

## Great sword in the right hand (the Claymore from the RPG prop pack, darkened), and a ragged cape from the shoulders.
func _arm_knight(inst: Node3D) -> void:
	var p := "res://assets/asylum/props/Claymore.fbx"
	if ResourceLoader.exists(p):
		var sw := (load(p) as PackedScene).instantiate() as Node3D
		var src: MeshInstance3D = null
		for mi: MeshInstance3D in sw.find_children("*", "MeshInstance3D", true, false):
			src = mi
			break
		if src != null:
			var mx := MixamoModel.relative(src, sw)
			var s := 1.45 / 6.6
			# Blade along +Y in the prop; held in the fist with the blade out of the thumb side, grip at the palm.
			var fist := Transform3D(Basis(Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)), Vector3(-0.085, -0.03, 0.0))
			var t := fist * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), Vector3(0, -0.55 * s, 0)) * mx
			var mi := _hang(inst, "RightHand", src.mesh, t)
			if mi != null:
				for i in src.mesh.get_surface_count():
					var base := src.mesh.surface_get_material(i) as StandardMaterial3D
					var m := (base.duplicate() as StandardMaterial3D) if base != null else StandardMaterial3D.new()
					m.albedo_color = m.albedo_color.lerp(Color(0.3, 0.3, 0.32), 0.75)
					m.roughness = 0.5
					m.metallic = 0.7
					mi.set_surface_override_material(i, m)
					_weapon_mats.append(m)
					_flash_entries.append({"mat": m, "color": Color(0, 0, 0), "energy": 0.0})
		sw.free()
	var cape := _gear_mesh("knight_cape", _build_cape)
	var sp := _rest_pos(inst, "Spine2")
	var neck := _rest_pos(inst, "Neck")
	_hang(inst, "Spine2", cape, Transform3D(Basis.IDENTITY, Vector3(0, neck.y - 0.02, sp.z - 0.17)), false)

func _build_cape(k: Kit) -> void:
	var rows := 7
	var cols := 8
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var pts := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cv := PackedColorArray()
	var cut := PackedFloat32Array()
	for c in cols + 1:
		cut.append(rng.randf_range(0.65, 1.0))
	for r in rows + 1:
		for c in cols + 1:
			var u := float(c) / cols
			var v := float(r) / rows
			var w := lerpf(0.42, 0.62, v)
			var len_v := v * 1.25 * (lerpf(1.0, cut[c], v * v))
			var x := (u - 0.5) * 2.0 * w
			var z := -0.05 - v * 0.18 - (1.0 - pow((u - 0.5) * 2.0, 2.0)) * 0.08 + sin(u * 9.0 + v * 4.0) * 0.025 * v
			pts.append(Vector3(x, -len_v, z))
			nrm.append(Vector3(0, 0.15, -1).normalized())
			uvs.append(Vector2(u * 1.2, v * 1.6))
			var shade := 0.2 * (1.0 - v * 0.4)
			cv.append(Color(shade * 1.35, shade * 0.62, shade * 0.55))
	k.patch(&"canvas", rows, cols, pts, nrm, uvs, cv)

## Iron cuffs on both wrists, a length of chain hanging from the left one.
func _arm_hollow(inst: Node3D) -> void:
	var cuff := _gear_mesh("cuff", func(k: Kit) -> void:
		k.tint = Color(0.55, 0.5, 0.48)
		k.ring(M.IRON, Vector3.ZERO, Vector3(1, 0, 0), 0.052, 0.016, 14, 5)
		k.ring(M.IRON, Vector3(0, -0.07, 0), Vector3(0, 0, 1), 0.022, 0.007, 8, 4))
	var chain := _gear_mesh("cuff_chain", func(k: Kit) -> void:
		k.tint = Color(0.5, 0.46, 0.44)
		k.chain(Vector3(0, -0.08, 0), Vector3(-0.05, -0.62, 0.06), 0.05, 0.06, M.IRON))
	for side in ["Left", "Right"]:
		_hang(inst, side + "Hand", cuff, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.0)))
	_hang(inst, "LeftHand", chain, Transform3D(Basis.IDENTITY, Vector3.ZERO))

## Heavy crossbow (timber stock, iron prod, cord, a loaded quarrel) held like a rifle; the muzzle node marks where bolts leave.
func _arm_crossbow(inst: Node3D) -> void:
	var bow := _gear_mesh("crossbow", func(k: Kit) -> void:
		k.tint = Color(0.75, 0.62, 0.5)
		k.beam(M.WOOD, Vector3(0, 0, -0.42), Vector3(0, 0.0, 0.34), 0.055, 0.075, 0.012)
		k.beam(M.WOOD, Vector3(0, -0.02, -0.42), Vector3(0, -0.08, -0.62), 0.05, 0.11, 0.015) # butt
		k.tint = Color(0.5, 0.47, 0.46)
		var prod := Kit.smooth(PackedVector3Array([Vector3(-0.36, 0.0, 0.2), Vector3(-0.18, 0.01, 0.31), Vector3(0, 0.01, 0.35), Vector3(0.18, 0.01, 0.31), Vector3(0.36, 0.0, 0.2)]), 4)
		k.tube(M.IRON, prod, 0.018, 0.012, 6)
		k.box(M.IRON, Vector3(0, 0.0, 0.33), Vector3(0.09, 0.06, 0.07), Basis.IDENTITY, 0, 0.01)
		k.ring(M.IRON, Vector3(0, -0.03, 0.42), Vector3(1, 0, 0), 0.06, 0.009, 10, 4) # stirrup
		k.box(M.IRON, Vector3(0, -0.06, -0.08), Vector3(0.012, 0.09, 0.03), Basis(Vector3.RIGHT, 0.4), 0, 0.004) # trigger lever
		k.tint = Color(0.8, 0.75, 0.66)
		k.tube(M.ROPE, PackedVector3Array([Vector3(-0.355, 0.0, 0.205), Vector3(0, 0.02, -0.02), Vector3(0.355, 0.0, 0.205)]), 0.004, 0.004, 4))
	var loaded := _gear_mesh("crossbow_bolt", func(k: Kit) -> void:
		k.tint = Color(0.7, 0.55, 0.4)
		k.cyl(M.WOOD, Vector3(0, 0.035, -0.01), Vector3(0, 0.035, 0.36), 0.009, 0.009, 5, false)
		k.tint = Color(0.45, 0.43, 0.42)
		k.cyl(M.IRON, Vector3(0, 0.035, 0.36), Vector3(0, 0.035, 0.43), 0.018, 0.0, 4, false))
	# Barrel along the fingers, sights up: the stock runs back along the forearm to the shoulder.
	var t := Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), Vector3(-0.07, -0.03, 0.03)) * Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3.ZERO)
	var mi := _hang(inst, "RightHand", bow, t)
	if mi != null:
		var l := MeshInstance3D.new()
		l.mesh = loaded
		mi.add_child(l)
		_loaded = l
		_muzzle = Node3D.new()
		_muzzle.position = Vector3(0, 0.035, 0.45)
		mi.add_child(_muzzle)
	_beam = MeshInstance3D.new()
	var bm := QuadMesh.new()
	bm.size = Vector2(1.0, 1.0)
	_beam.mesh = bm
	var sh: Shader = _beam_shader if _beam_shader != null else Shader.new() # compiled once, shared by every crossbowman
	if sh.code == "":
		sh.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.93, 0.78, 1.0);
uniform float strength = 0.0;
uniform float spin = 0.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float cs = cos(spin);
	float sn = sin(spin);
	p = vec2(p.x * cs - p.y * sn, p.x * sn + p.y * cs);
	float r = length(p);
	float s1 = pow(max(0.0, 1.0 - abs(p.x) * 18.0), 2.0) * pow(max(0.0, 1.0 - abs(p.y)), 3.0);
	float s2 = pow(max(0.0, 1.0 - abs(p.y) * 18.0), 2.0) * pow(max(0.0, 1.0 - abs(p.x)), 3.0);
	float star = s1 + s2;
	float core = smoothstep(0.10, 0.0, r);
	float glow = pow(max(0.0, 1.0 - r), 4.0) * 0.35;
	float fade = smoothstep(1.0, 0.75, r);
	ALBEDO = mix(tint.rgb, vec3(1.0), core);
	ALPHA = clamp((star + core + glow) * fade * strength, 0.0, 1.0);
}
"""
	_beam_shader = sh
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = sh
	_beam_mat.set_shader_parameter("strength", 0.0)
	_beam.material_override = _beam_mat
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.top_level = true
	_beam.visible = false
	_beam_light = OmniLight3D.new()
	_beam_light.shadow_enabled = false
	_beam_light.light_color = Color(1.0, 0.95, 0.85)
	_beam_light.omni_range = shine_light_range
	_beam_light.light_energy = 0.0
	_beam.add_child(_beam_light)
	add_child(_beam)

# ---------------------------------------------------------------- animation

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

func _glow(v: float) -> void:
	var col := EMBER * 0.35 if kind == Kind.KNIGHT else Color(0.8, 0.25, 0.08)
	MixamoModel.glow(_body_mats, col, 0.06 * v)
	for m in _weapon_mats:
		m.emission_enabled = v > 0.001
		m.emission = EMBER
		m.emission_energy_multiplier = 2.4 * v
	if _eye_mat != null:
		_eye_mat.albedo_color = ([Color(1.4, 1.5, 1.2), EMBER, EMBER][kind] as Color) * (1.0 + v * 2.5)

# ---------------------------------------------------------------- brain

func _update_enemy(delta: float) -> void:
	_stagger_cd = maxf(_stagger_cd - delta, 0.0)
	var to_p := _flat_to_player()
	var dist := to_p.length()
	if kind == Kind.CROSSBOW:
		_crossbow(delta, to_p, dist)
		return
	match state:
		State.IDLE:
			_play(&"idle")
			if _targetable() and dist < aggro_range:
				_rouse()
		State.ROUSE:
			_face(to_p, 4.0, delta)
			if _t >= (1.15 if kind == Kind.HOLLOW else 1.3):
				state = State.CHASE
				_t = 0.0
		State.CHASE:
			_face(to_p, 3.2 if kind == Kind.HOLLOW else 2.4, delta)
			if not _targetable():
				_play(&"idle")
				return
			if dist > strike_range * 0.8:
				var sp := move_speed
				position += to_p.normalized() * sp * delta
				_clamp_field()
				_play(&"walk", sp / float(WALK_REF[kind]))
			else:
				_play(&"idle")
			if dist <= strike_range and _t > 0.25:
				_begin_swing()
		State.WINDUP:
			_face(to_p, 2.2 if kind == Kind.HOLLOW else 1.6, delta)
			var f := clampf(_t / telegraph_time, 0.0, 1.0)
			_glow(f * f)
			if kind == Kind.KNIGHT and dist > strike_range * 0.7:
				position += to_p.normalized() * move_speed * 0.35 * delta # keeps pressing in while it raises the blade
				_clamp_field()
			if _t >= telegraph_time and not _struck:
				_struck = true
				_strike(to_p)
				state = State.RECOVER
				_t = 0.0
		State.RECOVER:
			if _anim != null:
				_anim.speed_scale = 1.0
			if _t > 0.25:
				_glow(0.0)
			if _t >= recover_time:
				state = State.CHASE
				_t = 0.0
		State.STAGGER:
			if _t >= 0.55:
				state = State.CHASE
				_t = 0.0

func _rouse() -> void:
	state = State.ROUSE
	_t = 0.0
	if kind == Kind.KNIGHT:
		_play(&"roar", 1.8, true)
	elif randf() < 0.6:
		_play(&"scream", 1.9, true)
	else:
		state = State.CHASE

func _begin_swing() -> void:
	state = State.WINDUP
	_t = 0.0
	_struck = false
	if kind == Kind.KNIGHT:
		_swing = &"cleave" if _swings % 2 == 0 else &"overhead"
		_swings += 1
	else:
		_swing = &"attack"
	# Timed so the blow lands on the frame the hit resolves.
	_play(_swing, _strike_time(_swing) / maxf(telegraph_time, 0.1), true)

func _strike(to_p: Vector3) -> void:
	if _anim != null:
		_anim.speed_scale = 1.1
	var fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	var d := to_p.length()
	if _targetable() and d <= strike_range + 0.35 and (d < 1.0 or to_p.normalized().dot(fwd) > 0.2) and absf(_player_pos().y - global_position.y) < 1.8:
		hit_player.emit(self)

# ---------------------------------------------------------------- crossbow

func _crossbow(delta: float, to_p: Vector3, dist: float) -> void:
	match state:
		State.IDLE:
			_play(&"aim", 0.6)
			_beam_off()
			if _targetable() and dist < aggro_range:
				state = State.RELOAD
				_t = fire_interval # first shot comes after a normal aim, not at once
		State.AIM:
			_face(to_p, 5.0, delta)
			_play(&"aim", 0.8)
			var target := _player_pos() + Vector3(0, 0.95, 0)
			var from := _muzzle_pos()
			_lock_dir = (target - from).normalized()
			_beam_off() # no aim line any more
			if not _targetable():
				state = State.RELOAD
				_t = 0.0
				_beam_off()
			elif _t >= aim_time:
				state = State.LOCK
				_t = 0.0
		State.LOCK:
			# The lane is fixed now: the line flares and stops following you.
			var from := _muzzle_pos()
			_beam_show(from, from + _lock_dir * 40.0, clampf(_t / lock_time, 0.0, 1.0) * (0.8 + 0.2 * sin(_t * 30.0)), true)
			_glow(clampf(_t / lock_time, 0.0, 1.0))
			if _t >= lock_time:
				_fire()
				state = State.RELOAD
				_t = 0.0
		State.RELOAD:
			_glow(0.0)
			var rest := maxf(fire_interval - aim_time - lock_time, 0.6)
			var to_spot := _strafe_to - position
			to_spot.y = 0.0
			if to_spot.length() > 0.12 and _t > 0.35:
				_face(to_spot, 6.0, delta)
				position += to_spot.normalized() * minf(move_speed, to_spot.length() / maxf(delta, 0.001)) * delta
				_clamp_field()
				_play(&"walk", move_speed / float(WALK_REF[kind]))
			else:
				_face(to_p, 4.0, delta)
				_play(&"aim", 0.6)
			if _loaded != null and _t > rest * 0.5:
				_loaded.visible = true
			if _t >= rest and _targetable():
				state = State.AIM
				_t = 0.0
		State.STAGGER:
			_beam_off()
			if _t >= 0.5:
				state = State.RELOAD
				_t = 0.0

func _muzzle_pos() -> Vector3:
	if _muzzle != null and _muzzle.is_inside_tree():
		return _muzzle.global_position
	return global_position + Vector3(0, model_height * 0.75, 0) + Vector3(sin(rotation.y), 0, cos(rotation.y)) * 0.5

func _beam_show(from: Vector3, to: Vector3, a: float, _locked: bool) -> void:
	# Brief 4-point glint at the loaded bolt's tip (falls back to the muzzle), building as the shot nears.
	if _beam == null:
		return
	var d := to - from
	if d.length() < 0.05:
		return
	var aa := clampf(a, 0.0, 1.0)
	var tip := from
	if _loaded != null and is_instance_valid(_loaded) and _loaded.is_inside_tree():
		tip = _loaded.to_global(Vector3(0.0, 0.035, 0.43)) # quarrel head tip in the "crossbow_bolt" mesh
	var sz := shine_size * (0.55 + 0.45 * aa)
	_beam.visible = true
	_beam.global_transform = Transform3D(Basis().scaled(Vector3(sz, sz, sz)), tip + d.normalized() * shine_distance)
	_beam_mat.set_shader_parameter("tint", shine_color)
	_beam_mat.set_shader_parameter("strength", shine_brightness * aa)
	_beam_mat.set_shader_parameter("spin", aa * 0.6)
	if _beam_light != null:
		_beam_light.omni_range = shine_light_range
		_beam_light.light_energy = shine_light_energy * aa

func _beam_off() -> void:
	if _beam != null:
		_beam.visible = false
		if _beam_light != null:
			_beam_light.light_energy = 0.0

func _fire() -> void:
	_beam_off()
	_play(&"fire", 1.0, true)
	if _loaded != null:
		_loaded.visible = false
	var b: Node3D = BoltScript.new()
	b.set("velocity", _lock_dir * bolt_speed)
	b.set("player", player)
	b.set("contact_damage", bolt_damage)
	b.set("shooter", self)
	var parent := get_parent()
	parent.add_child(b)
	b.global_position = _muzzle_pos()
	b.look_at(b.global_position + _lock_dir, Vector3.UP if absf(_lock_dir.y) < 0.98 else Vector3.RIGHT)
	b.connect("hit_player", _on_bolt_hit)
	# Next post: a short sidestep within its alcove / ledge.
	var side := Vector3(cos(rotation.y), 0, -sin(rotation.y)) * randf_range(-strafe_range, strafe_range)
	_strafe_to = home + side
	_strafe_to.y = home.y

# ---------------------------------------------------------------- body, damage, death

func _body_active() -> bool:
	return alive

func _body_pinned() -> bool:
	return state == State.IDLE or kind == Kind.CROSSBOW and state != State.RELOAD

func _clamp_field() -> void:
	if kind == Kind.CROSSBOW:
		var off := position - home
		off.y = 0.0
		if off.length() > strafe_range + 0.2:
			off = off.normalized() * (strafe_range + 0.2)
		position = Vector3(home.x + off.x, home.y, home.z + off.z)
		return
	if keep_in.is_valid():
		position = keep_in.call(position, _radius)
	if ground.is_valid():
		position.y = lerpf(position.y, float(ground.call(position.x, position.z)), 0.4)

func _on_hit() -> void:
	_hits_taken += 1
	if state == State.IDLE:
		_rouse()
		return
	if hp <= 0.0:
		return
	var flinch := _stagger_cd <= 0.0 and state != State.WINDUP and state != State.LOCK
	if kind == Kind.KNIGHT:
		flinch = flinch and _hits_taken % 3 == 0 # plate shrugs off most cuts
	if flinch:
		state = State.STAGGER
		_t = 0.0
		_stagger_cd = 1.4
		_glow(0.0)
		_play(&"hit", 2.2, true)

func reset_to_idle() -> void:
	super.reset_to_idle()
	_glow(0.0)
	_beam_off()
	if state != State.IDLE and state != State.DEAD:
		state = State.RELOAD if kind == Kind.CROSSBOW else State.CHASE

## Its own chip burst (chip_reward_min..max), then the death clip; DataChips skips its own roll because the chips are already out.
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
	_beam_off()
	_glow(0.0)
	_spark_burst(true)
	DataChips.on_enemy_defeated(self)
	defeated.emit(self)
	var tw := create_tween()
	if _anim == null:
		tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.22)
	else:
		var clip: StringName = &"die"
		if _lib.has_animation(&"die_b") and randf() < 0.5:
			clip = &"die_b"
		_play(clip, 1.3, true)
		tw.tween_interval(_lib.get_animation(clip).length / 1.3 + 0.8)
		tw.tween_property(_rig, "position:y", -1.0, 1.0).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)

func _on_bolt_hit(_src: Node3D) -> void:
	hit_player.emit(self)
