extends Node3D
## praying_peasant_npc: one of the poor faithful kneeling in the Black Knight Hall (knight_car_1). Purely atmospheric: it never
## joins "blade_target", never takes or deals damage and never touches the boss fight, Data Chips or the EXIT.
##   Model: one of the Mixamo townsfolk already in the project (animations/mixamo/casino). Their modern clothes are re-dyed
##          as a plain drab under-tunic and hose, the skin is grimed, and a rough sackcloth tunic with a long patched skirt, a
##          rope belt and a hood or headscarf is built over the top. No clip is used: the kneeling prayer is posed in code
##          (mixamo_pose.gd).
##   Pose : kneeling with hands clasped before the chin and head bowed, with a slow breathing rise and a gentle prayer sway.
##   Moods (the car calls set_mood): PRAY (default), COWER (the fight is on: hunched low, hands pressed to the brow, trembling),
##          RELIEF (the knight has fallen: back upright, face lifted). flinch() is a short startled jerk for a boss blow nearby.
##   Collision: a StaticBody3D cylinder round the kneeling body, so the player cannot walk through; the car also hands the boss
##          its position as an obstacle.
## The node stands on the floor at the peasant's knees and faces its local +Z (towards the altar or the throne).

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const Pose := preload("res://scripts/mixamo_pose.gd")
const Kit := preload("res://scripts/pirate_kit.gd")
## Tried in order after `model_path` when that one is missing.
const MODELS: Array[String] = [
	"res://animations/mixamo/casino/Martha.fbx",
	"res://animations/mixamo/casino/Leonard.fbx",
	"res://animations/mixamo/casino/Louise.fbx",
]
## Mesh-name fragments that mark a piece of clothing on those models (everything else is skin or hair).
const CLOTH_PARTS: Array[String] = ["shirt", "suit", "sweater", "collar", "jacket", "top", "dress", "pants", "trouser", "heel", "shoe", "boot"]
const SACK := &"kh_sackcloth"

enum Mood { PRAY, COWER, RELIEF }

## Which townsfolk body kneels under the tunic (a res:// path to a Mixamo model).
var model_path: String = MODELS[0]
## Standing height in metres.
var height: float = 1.68
## Multiplies skin and hair (grime and candle soot).
var tint: Color = Color(0.8, 0.72, 0.66)
## Sackcloth over-tunic and its skirt.
var tunic_color: Color = Color(0.42, 0.33, 0.23)
var hood_color: Color = Color(0.33, 0.27, 0.2)
## Sleeves and hose (the model's own clothes, re-dyed).
var under_color: Color = Color(0.27, 0.22, 0.17)
## true = a tight headscarf instead of the loose hood.
var headscarf: bool = false
## Seconds per breath / per prayer rock (each peasant gets its own rhythm).
var breath_period: float = 4.2
var seed_value: int = 1

var mood: int = Mood.PRAY
var _w_cower: float = 0.0
var _w_relief: float = 0.0
var _flinch: float = 0.0
var _t: float = 0.0
var _rig: Pose.Rig
var _inst: Node3D
var _holder: Node3D
var _ready_ok: bool = false
var _pray: Dictionary = {}
var _cower: Dictionary = {}
var _relief: Dictionary = {}
var _hips_drop_pray: float = 0.0
var _hips_drop_cower: float = 0.0
## Hips above the floor (metres) in the praying pose: the tunic skirt falls this far.
var _kneel_h: float = 0.48

func _ready() -> void:
	_t = float(seed_value) * 1.37
	_build_collision()
	var ps: PackedScene = null
	var tries: Array[String] = [model_path]
	tries.append_array(MODELS)
	for path in tries:
		if path != "" and ResourceLoader.exists(path):
			ps = load(path) as PackedScene
			if ps != null:
				break
	if ps == null:
		return
	_inst = ps.instantiate() as Node3D
	var skel := MixamoModel.skeleton_of(_inst)
	if skel == null:
		_inst.free()
		return
	for old in _inst.find_children("*", "AnimationPlayer", true, false):
		old.free()
	_holder = MixamoModel.fit(_inst, height)
	add_child(_holder)
	_dye()
	_rig = Pose.make_rig(skel, _inst, false)
	_define_poses()
	_dress(skel)
	_ready_ok = true
	_update_pose(0.0)

## Peasant colours for the model: the clothing meshes lose their printed fabric and become plain drab cloth (keeping their
## folds), shoes turn to dark hide, skin and hair are grimed. Every mesh gets its own material copy, so nothing leaks to the
## same model used in other cars.
func _dye() -> void:
	for mi: MeshInstance3D in _inst.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var part := String(mi.name).to_lower()
		var cloth := false
		for frag in CLOTH_PARTS:
			if part.contains(frag):
				cloth = true
				break
		for si in mi.mesh.get_surface_count():
			var src := mi.get_active_material(si) as StandardMaterial3D
			if src == null:
				continue
			var m := src.duplicate() as StandardMaterial3D
			if cloth:
				m.albedo_texture = null
				if part.contains("heel") or part.contains("shoe") or part.contains("boot"):
					m.albedo_color = Color(0.1, 0.075, 0.055)
				elif part.contains("pants") or part.contains("trouser"):
					m.albedo_color = under_color * 0.72
				else:
					m.albedo_color = under_color
				m.albedo_color.a = 1.0
				m.metallic = 0.0
				m.metallic_texture = null
				m.roughness_texture = null
				m.roughness = 0.96
			else:
				m.albedo_color = Color(src.albedo_color.r * tint.r, src.albedo_color.g * tint.g, src.albedo_color.b * tint.b, src.albedo_color.a)
				m.roughness = maxf(m.roughness, 0.8)
			mi.set_surface_override_material(si, m)

## Coarse undyed sackcloth: the kit's canvas weave at a tighter scale, matte, coloured per vertex.
static func _sack() -> StringName:
	if not Kit._mats.has(SACK):
		var m := (Kit.mat(&"canvas") as StandardMaterial3D).duplicate() as StandardMaterial3D
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.backlight_enabled = false
		m.albedo_color = Color(1, 1, 1)
		m.roughness = 1.0
		m.metallic_specular = 0.2
		Kit._mats[SACK] = m
	return SACK

## Upright cylinder round the kneeling body (about 0.9 m deep with the feet tucked behind).
func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "PeasantBody"
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.42 * height / 1.68
	sh.height = 1.2 * height / 1.68
	cs.shape = sh
	cs.position = Vector3(0.0, sh.height * 0.5, -0.12 * height / 1.68)
	body.add_child(cs)
	add_child(body)

# ---------------------------------------------------------------- poses

## Direction sets in the character's space (+Y up, +Z facing, +X its left). Right side = mirror of the left.
func _define_poses() -> void:
	var legs := {
		"LeftUpLeg": Vector3(0.07, -0.9, 0.42), # thighs down and a little forward: sitting back towards the heels
		"LeftLeg": Vector3(0.0, -0.1, -1.0),    # shins flat on the floor behind the knees
		"LeftFoot": Vector3(0.0, -0.42, -0.9),  # feet stretched back, toes tucked
	}
	var pray_left := {
		"LeftArm": Vector3(-0.22, -0.74, 0.62),
		"LeftForeArm": Vector3(-0.5, 0.66, 0.45),
		"LeftHand": Vector3(-0.05, 0.95, 0.3),
	}
	var spine_pray := {
		"Spine": Vector3(0.0, 1.0, 0.12), "Spine1": Vector3(0.0, 1.0, 0.2), "Spine2": Vector3(0.0, 1.0, 0.26),
		"Neck": Vector3(0.0, 1.0, 0.5), "Head": Vector3(0.0, 0.72, 0.72),
	}
	_pray = _both(legs.merged(pray_left)).merged(spine_pray)
	var cower_left := {
		"LeftArm": Vector3(-0.3, -0.45, 0.85),
		"LeftForeArm": Vector3(-0.62, 0.62, 0.48),
		"LeftHand": Vector3(-0.3, 0.75, 0.6),
	}
	var legs_low := legs.duplicate()
	legs_low["LeftUpLeg"] = Vector3(0.12, -0.62, 0.78) # sunk right down onto the heels
	var spine_cower := {
		"Spine": Vector3(0.0, 0.9, 0.45), "Spine1": Vector3(0.0, 0.75, 0.66), "Spine2": Vector3(0.0, 0.62, 0.78),
		"Neck": Vector3(0.0, 0.45, 0.9), "Head": Vector3(0.0, 0.05, 1.0),
	}
	_cower = _both(legs_low.merged(cower_left)).merged(spine_cower)
	var spine_relief := {
		"Spine": Vector3(0.0, 1.0, 0.02), "Spine1": Vector3(0.0, 1.0, 0.0), "Spine2": Vector3(0.0, 1.0, -0.04),
		"Neck": Vector3(0.0, 1.0, 0.0), "Head": Vector3(0.0, 1.0, -0.25), # face lifted towards the windows
	}
	var relief_left := pray_left.duplicate()
	relief_left["LeftForeArm"] = Vector3(-0.48, 0.74, 0.45)
	_relief = _both(legs.merged(relief_left)).merged(spine_relief)
	_hips_drop_pray = _hips_drop(_pray["LeftUpLeg"])
	_hips_drop_cower = _hips_drop(_cower["LeftUpLeg"])
	if _rig.hips >= 0:
		var hips_y := _rig.skel.get_bone_global_rest(_rig.hips).origin.y
		_kneel_h = (hips_y + _hips_drop_pray - _rig.ground_y) * height / maxf(_rig.height, 0.001)

func _both(left: Dictionary) -> Dictionary:
	return left.merged(Pose.mirrored(left))

## How far the hips sink (skeleton units, negative) so the knees rest on the floor with the thigh along `thigh_dir`.
func _hips_drop(thigh_dir: Vector3) -> float:
	var hips := _rig.hips
	var up_leg := MixamoModel.bone(_rig.skel, "LeftUpLeg")
	var leg := MixamoModel.bone(_rig.skel, "LeftLeg")
	if hips < 0 or up_leg < 0 or leg < 0:
		return 0.0
	var hips_y := _rig.skel.get_bone_global_rest(hips).origin.y
	var up_y := _rig.skel.get_bone_global_rest(up_leg).origin.y
	var thigh := _rig.skel.get_bone_global_rest(leg).origin.distance_to(_rig.skel.get_bone_global_rest(up_leg).origin)
	var knee_r := _rig.height * 0.035 # kneecap above the floor
	var knee_y := _rig.ground_y + knee_r
	var want_hips := knee_y + thigh * absf(thigh_dir.normalized().y) + (hips_y - up_y)
	return want_hips - hips_y

func set_mood(m: int) -> void:
	mood = m

## A startled jerk (a boss blow landed close by).
func flinch(strength: float = 1.0) -> void:
	_flinch = maxf(_flinch, clampf(strength, 0.0, 1.0))

func _process(delta: float) -> void:
	if not _ready_ok:
		return
	_t += delta
	var k := clampf(delta * 2.2, 0.0, 1.0)
	_w_cower = lerpf(_w_cower, 1.0 if mood == Mood.COWER else 0.0, k)
	_w_relief = lerpf(_w_relief, 1.0 if mood == Mood.RELIEF else 0.0, k * 0.6)
	_flinch = maxf(_flinch - delta * 2.5, 0.0)
	_update_pose(delta)

func _update_pose(_delta: float) -> void:
	var dirs := Pose.mix(_pray, _cower, _w_cower)
	if _w_relief > 0.001:
		dirs = Pose.mix(dirs, _relief, _w_relief)
	var ph := TAU * _t / maxf(breath_period, 0.5)
	# Breathing: the chest rises and the head dips a touch on each breath; prayer sway: a slow forward rock of the whole torso.
	var breath := sin(ph) * 0.035
	var rock := sin(ph * 0.5 + 0.7) * 0.05 * (1.0 - _w_cower)
	Pose.bow(dirs, ["Spine", "Spine1"], rock * 0.6)
	Pose.bow(dirs, ["Spine2"], rock + breath * -0.6)
	Pose.bow(dirs, ["Neck", "Head"], rock + breath * 0.8)
	if _w_cower > 0.01:
		# Trembling while the fight rages.
		var tremble := (sin(_t * 31.0) * 0.5 + sin(_t * 47.0 + 1.3) * 0.5) * 0.018 * _w_cower
		Pose.bow(dirs, ["Spine2", "Neck", "Head", "LeftArm", "RightArm"], tremble)
	if _flinch > 0.0:
		Pose.bow(dirs, ["Spine1", "Spine2", "Neck", "Head"], _flinch * 0.35)
	var drop := lerpf(_hips_drop_pray, _hips_drop_cower, _w_cower)
	var back := -_rig.height * (0.04 + 0.05 * _w_cower) # hips settle back over the heels
	Pose.apply(_rig, dirs, Vector3(0.0, drop - _flinch * _rig.height * 0.01, back))

# ---------------------------------------------------------------- clothes

## Bone attachment whose "content" child works in world metres (the holder's scale undone), facing the bone's own axes.
func _attach(skel: Skeleton3D, short: String) -> Node3D:
	var b := MixamoModel.bone(skel, short)
	if b < 0:
		return null
	var at := BoneAttachment3D.new()
	at.bone_name = skel.get_bone_name(b)
	skel.add_child(at)
	var content := Node3D.new()
	content.name = "content"
	var xf := MixamoModel.relative(skel, _holder)
	content.scale = Vector3.ONE / maxf(_holder.scale.y * xf.basis.get_scale().y, 0.0001)
	at.add_child(content)
	return content

## Sackcloth tunic over the chest (rides the upper spine), its long skirt pooling on the floor round the knees and back over
## the calves (rides the hips), sewn-on patches, a rope belt, and a hood or a knotted headscarf. Sizes in metres for a 1.68 m
## peasant.
func _dress(skel: Skeleton3D) -> void:
	var s := height / 1.68
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + seed_value * 17
	var sack := _sack()
	var chest := _attach(skel, "Spine1")
	var hips := _attach(skel, "Hips")
	var head := _attach(skel, "Head")
	var k := Kit.new()
	if chest != null:
		k.tint = tunic_color
		# Barrel of rough cloth from the waist up over the ribs, open at the neck.
		var prof := PackedVector2Array()
		for q: Vector2 in [Vector2(0.15, -0.13), Vector2(0.165, 0.0), Vector2(0.17, 0.12), Vector2(0.16, 0.24), Vector2(0.118, 0.31), Vector2(0.074, 0.33)]:
			prof.append(q * s)
		var squash := Basis.from_scale(Vector3(1.1, 1.0, 0.78))
		k.lathe(sack, Vector3.ZERO, prof, 14, squash)
		# Cap sleeves over the shoulders.
		for side: float in [-1.0, 1.0]:
			k.ball(sack, Vector3(side * 0.155 * s, 0.238 * s, -0.01 * s), Vector3(0.066, 0.05, 0.064) * s, 8, 5)
		# A patch sewn over the ribs, off to one side.
		var pa := rng.randf_range(0.5, 1.1) * (1.0 if rng.randf() < 0.5 else -1.0)
		var py := rng.randf_range(-0.02, 0.1) * s
		k.tint = tunic_color * Color(0.72, 0.7, 0.74)
		var chest_patch := func(u: float, v: float) -> Vector3:
			var a := pa + (u - 0.5) * 0.62
			var r := 0.172 * s
			return squash * Vector3(sin(a) * r, py + (0.5 - v) * 0.1 * s, cos(a) * r)
		k.surf(sack, 4, 3, chest_patch, Vector2(0.4, 0.3), Vector3.ZERO)
		k.commit(chest, true, "Tunic")
	if hips != null:
		# Skirt: from the waist it widens forward over the thighs and trails back over the calves and feet, ending in a torn hem
		# just off the floor. Rows run down the cloth, columns go round it.
		var drop := _kneel_h + 0.06 * s - 0.012 * s
		var n := 22
		var rows := 7
		var tears := PackedFloat32Array()
		for i in n:
			tears.append((rng.randf() * 0.035 + (0.03 if i % 4 == 1 else 0.0)) * s)
		var skirt := func(u: float, v: float, lift: float) -> Vector3:
			var a := TAU * u
			var rx := lerpf(0.178, 0.285, pow(v, 0.8)) * s + lift
			var rz := lerpf(0.142, 0.43, pow(v, 1.1)) * s + lift
			var zc := 0.01 * s - 0.06 * s * pow(v, 1.4)
			var fold := sin(a * 7.0 + float(seed_value)) * 0.012 * s * v # soft vertical folds, deeper towards the hem
			return Vector3(sin(a) * (rx + fold), 0.06 * s - v * drop, zc + cos(a) * (rz + fold))
		var pts := PackedVector3Array()
		var nrm := PackedVector3Array()
		var uvs := PackedVector2Array()
		var cols := PackedColorArray()
		for j in rows + 1:
			var v := float(j) / rows
			for i in n + 1:
				var p: Vector3 = skirt.call(float(i) / n, v, 0.0)
				if j == rows:
					p.y += tears[i % n]
				pts.append(p)
				uvs.append(Vector2(float(i) / n * 2.4, v * 0.9))
				# Floor dirt soaks up from the hem.
				var dirt := lerpf(1.0, 0.55, pow(v, 2.2))
				cols.append(Color(tunic_color.r * dirt * 0.94, tunic_color.g * dirt * 0.92, tunic_color.b * dirt * 0.9))
		var w := n + 1
		for j in rows + 1:
			for i in w:
				var du := pts[j * w + (i + 1) % n] - pts[j * w + (i + n - 1) % n]
				var dv := pts[mini(j + 1, rows) * w + i] - pts[maxi(j - 1, 0) * w + i]
				var nn := dv.cross(du)
				nrm.append(nn.normalized() if nn.length_squared() > 1.0e-12 else Vector3.FORWARD)
		k.patch(sack, rows, n, pts, nrm, uvs, cols)
		# Two patches on the skirt.
		for q in 2:
			var u0 := rng.randf()
			var v0 := rng.randf_range(0.25, 0.6)
			k.tint = tunic_color * (Color(0.7, 0.68, 0.74) if q == 0 else Color(1.12, 1.08, 0.98))
			var skirt_patch := func(u: float, v: float) -> Vector3:
				return skirt.call(u0 + (u - 0.5) * 0.09, v0 + (v - 0.5) * 0.2, 0.004 * s)
			k.surf(sack, 4, 4, skirt_patch, Vector2(0.4, 0.4), Vector3(0.0, -0.2 * s, -0.05 * s))
		# Knotted rope belt with a hanging end.
		k.tint = Color(0.5, 0.42, 0.3)
		k.ring(&"rope", Vector3(0.0, 0.04 * s, 0.01 * s), Vector3.UP, 0.172 * s, 0.014 * s, 18, 5, 0.82)
		k.tube(&"rope", PackedVector3Array([Vector3(0.05, 0.03, 0.15) * s, Vector3(0.06, -0.08, 0.175) * s, Vector3(0.05, -0.2, 0.19) * s]), 0.012 * s, 0.01 * s, 5)
		k.commit(hips, true, "TunicSkirt")
		k.tint = Color(1, 1, 1)
	if head != null:
		k.tint = hood_color
		var c := Vector3(0.0, 0.085, -0.005) * s
		var open_half := 0.62 if not headscarf else 0.95 # face opening (radians either side of the nose)
		var reach := 2.25 if not headscarf else 1.75     # how far down the back it falls
		var f := func(u: float, v: float) -> Vector3:
			var az := lerpf(open_half, TAU - open_half, u)
			var phi := lerpf(0.06, reach, v)
			var r := (0.128 + (0.05 * smoothstep(1.45, 2.25, phi) if not headscarf else 0.006)) * s
			var droop := 0.0 if phi < 1.6 else (phi - 1.6) * 0.09 * s
			return c + Vector3(sin(phi) * sin(az) * r, cos(phi) * r * 1.12 - droop, sin(phi) * cos(az) * r * 1.04)
		k.surf(sack, 16, 9, f, Vector2(0.9, 0.6), c)
		if headscarf:
			# Knot at the nape with two short tails.
			k.ball(sack, c + Vector3(0.0, -0.08, -0.12) * s, Vector3(0.035, 0.03, 0.03) * s, 7, 4)
			for side: float in [-1.0, 1.0]:
				k.tube(sack, PackedVector3Array([c + Vector3(side * 0.01, -0.09, -0.13) * s, c + Vector3(side * 0.04, -0.17, -0.15) * s, c + Vector3(side * 0.05, -0.24, -0.13) * s]), 0.02 * s, 0.008 * s, 5)
		k.commit(head, true, "Hood")
		k.tint = Color(1, 1, 1)
