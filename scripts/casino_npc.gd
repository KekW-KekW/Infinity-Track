extends Node3D
## One person in the Casino Car (casino_car_1): a Mixamo character with its retargeted clip library from
## res://assets/casino_car/people/ (built by scripts/tools/build_casino_models.gd). Purely decorative: no collision, no AI;
## casino_crowd.gd tells it what to do. The node sits under the hips (a seated person's node goes on the chair seat) and faces
## its local +z.
## Seated clips: sit, tap, talk, laugh, win, cheer, clap, lose, angry, startle, stand_up. Standing clips: idle, drunk, laugh_stand,
## terrified, defeated, raise, die, deal. The robot dealer (ybot) has only the standing ones.

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const DIR := "res://assets/casino_car/people/"
## Seated hip height the chairs are built for (seat top 0.47 m).
const SEAT_HIP_Y := 0.575

var who := ""
var lib: AnimationLibrary
var anim: AnimationPlayer
var model: Node3D
var skel: Skeleton3D
var base_clip: StringName = &"sit"
var seated := true
var locked := false # scripted (the despair scene): ignores react()
var scale_k := 1.0
var _return_at := -1.0
var _clock := 0.0
var mats: Array[StandardMaterial3D] = []

## Loads character `name` at `height` metres. Returns false if its files are missing (the crowd then skips it).
func setup(name_: String, height: float, seated_: bool, clip: StringName, tint: Color = Color(1, 1, 1)) -> bool:
	who = name_
	seated = seated_
	var path := DIR + name_ + ".res"
	if not ResourceLoader.exists(path):
		return false
	lib = load(path)
	var scene := load(String(lib.get_meta("model"))) as PackedScene
	if scene == null:
		return false
	var inst := scene.instantiate() as Node3D
	model = MixamoModel.fit(inst, height)
	add_child(model)
	scale_k = model.scale.x
	for old in inst.find_children("*", "AnimationPlayer", true, false):
		old.free()
	skel = MixamoModel.skeleton_of(inst)
	anim = AnimationPlayer.new()
	inst.add_child(anim)
	anim.add_animation_library(&"", lib)
	anim.playback_default_blend_time = 0.3
	mats = MixamoModel.own_materials(inst)
	if tint != Color(1, 1, 1):
		for m in mats:
			m.albedo_color = m.albedo_color * tint
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if seated and lib.has_animation(&"sit"):
		var h0: Vector3 = lib.get_animation(&"sit").get_meta("hip0", Vector3(0, SEAT_HIP_Y, 0))
		model.position.y += clampf(SEAT_HIP_Y - h0.y * scale_k, -0.07, 0.07)
	set_base(clip)
	if anim.has_animation(clip):
		anim.seek(randf() * anim.get_animation(clip).length, true)
	return true

func has(clip: StringName) -> bool:
	return anim != null and anim.has_animation(clip)

func length(clip: StringName) -> float:
	return anim.get_animation(clip).length if has(clip) else 0.0

## Loops `clip` as the resting state.
func set_base(clip: StringName, blend: float = -1.0) -> void:
	base_clip = clip
	_return_at = -1.0
	play(clip, blend)

func play(clip: StringName, blend: float = -1.0) -> void:
	if has(clip):
		anim.play(clip, blend)

## A one-off reaction, then back to the resting loop. Ignored while scripted.
func react(clip: StringName, cut: float = 0.0) -> void:
	if locked or not has(clip):
		return
	play(clip)
	var l := length(clip)
	_return_at = _clock + maxf((l if cut <= 0.0 else minf(cut, l)) - 0.3, 0.3)

func busy() -> bool:
	return _return_at > _clock

func _process(delta: float) -> void:
	_clock += delta
	if _return_at > 0.0 and _clock >= _return_at:
		_return_at = -1.0
		if not locked:
			play(base_clip, 0.45)

## Where the clip leaves the hips, in this node's space (scaled).
func hip_end(clip: StringName) -> Vector3:
	if not has(clip):
		return Vector3.ZERO
	var v: Vector3 = anim.get_animation(clip).get_meta("hip_end", Vector3.ZERO)
	return v * scale_k

func hip_start(clip: StringName) -> Vector3:
	if not has(clip):
		return Vector3.ZERO
	var v: Vector3 = anim.get_animation(clip).get_meta("hip0", Vector3.ZERO)
	return v * scale_k

## A BoneAttachment3D following bone `short_name` (Mixamo name without prefix); null when the bone is missing.
func attach(short_name: String) -> BoneAttachment3D:
	if skel == null:
		return null
	var b := MixamoModel.bone(skel, short_name)
	if b < 0:
		return null
	var ba := BoneAttachment3D.new()
	ba.bone_name = skel.get_bone_name(b)
	skel.add_child(ba)
	return ba

func bone_global(short_name: String) -> Transform3D:
	if skel == null:
		return global_transform
	var b := MixamoModel.bone(skel, short_name)
	if b < 0:
		return global_transform
	return skel.global_transform * skel.get_bone_global_pose(b)

## Steps through `clip` (without showing it) to find which hand first comes within `reach` m (scaled) of bone `target`, and
## when. Returns {"hand", "time"} or {} if neither does in the first 6 s. Restores the current clip afterwards.
func sample_reach(clip: StringName, target: String, reach: float) -> Dictionary:
	if not has(clip) or skel == null:
		return {}
	var keep := anim.current_animation
	var keep_t := anim.current_animation_position if keep != "" else 0.0
	anim.play(clip, 0.0)
	var out := {}
	var t := 0.0
	while t <= minf(6.0, length(clip)) and out.is_empty():
		anim.seek(t, true)
		var head := bone_global(target).origin
		for hand: String in ["RightHand", "LeftHand"]:
			if bone_global(hand).origin.distance_to(head) < reach * scale_k:
				out = {"hand": hand, "time": t}
				break
		t += 0.1
	if keep != "":
		anim.play(keep, 0.0)
		anim.seek(keep_t, true)
	return out
