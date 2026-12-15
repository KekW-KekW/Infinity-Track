extends SceneTree
## Builds the Lord of Snow clip library used by frost_boss.gd from the Mixamo downloads in res://animations/mixamo/lord_of_snow/
## (character "Paladin J Nordstrom" plus Great Sword / sitting / spell clips, all downloaded on that body). Run again after changing a file there (import first):
##   godot --headless --path . --import
##   godot --headless --path . --script res://scripts/tools/build_lord_of_snow.gd
## Writes assets/enemies/lord_of_snow/lord_of_snow_clips.res. Metadata on the library: "model" (character scene), "height" (rest
## height in model units, same measure as MixamoModel.fit). Clips that walk or leap are baked in place; how far they travel is stored
## as "travel" = [from s, to s, distance in model units] and the boss moves itself. "hit" = the moment the blade lands (fastest
## right-hand speed for swings, lowest point after the leap for the slam).

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const SRC := "res://animations/mixamo/lord_of_snow/"
const OUT := "res://assets/enemies/lord_of_snow/"
const MODEL := SRC + "Paladin J Nordstrom.fbx"
const FPS := 30.0

## name: [file, loops, bake travel, find hit]
const CLIPS := {
	"throne": ["Sitting Idle", true, false, ""],
	"rise": ["Sit To Stand", false, true, ""],
	"idle": ["Great Sword Idle", true, false, ""],
	"walk": ["Great Sword Walk", true, true, ""],
	# Dec 15 overhaul: clips downloaded from Mixamo on the Paladin J Nordstrom body itself (no retarget needed).
	"cleave": ["Great Sword Power Slash", false, true, "swing"],
	"sweep": ["Standing Melee Attack 360 Low", false, true, "swing"],
	"sweep_alt": ["Standing Melee Attack Horizontal", false, true, "swing"],
	"slam": ["Great Sword Jump Attack", false, true, "slam"],
	"cast": ["Great Sword Casting", false, true, "swing"],
	"ground_cast": ["Standing 2H Magic Area Attack 01", false, true, "slam"],
	"nova": ["Standing 2H Magic Area Attack 02", false, true, "swing"],
	"slide": ["Great Sword Slide Attack", false, true, "swing"],
	"roar": ["Standing Taunt Battlecry", false, false, ""],
	"death": ["Two Handed Sword Death", false, false, ""],
}

var _body: Node3D
var _skel: Skeleton3D
var _player: AnimationPlayer
var _lib: AnimationLibrary
var _failed := 0
var _frames := 0

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_body = (load(MODEL) as PackedScene).instantiate() as Node3D
	root.add_child(_body)
	_skel = MixamoModel.skeleton_of(_body)
	for p in _body.find_children("*", "AnimationPlayer", true, false):
		p.free()
	_player = AnimationPlayer.new()
	_body.add_child(_player)
	_lib = AnimationLibrary.new()
	_lib.set_meta("model", MODEL)
	_lib.set_meta("height", _rest_height())
	var hips := _skel.get_bone_name(MixamoModel.bone(_skel, "Hips"))
	for key: String in CLIPS:
		var row: Array = CLIPS[key]
		var path: String = SRC + String(row[0]) + ".fbx"
		if not ResourceLoader.exists(path):
			printerr("missing: ", path)
			_failed += 1
			continue
		var scene: Node = (load(path) as PackedScene).instantiate()
		var a: Animation = _longest(scene).duplicate(true)
		scene.free()
		a.loop_mode = Animation.LOOP_LINEAR if row[1] else Animation.LOOP_NONE
		if row[2]:
			_bake_in_place(a, hips)
		_lib.add_animation(StringName(key), a)
	_player.add_animation_library(&"", _lib)
	# Hit times need the posed skeleton, which only updates once the body is in the tree.
	process_frame.connect(_measure)

func _measure() -> void:
	_frames += 1
	if _frames < 2:
		return
	process_frame.disconnect(_measure)
	var hand := MixamoModel.bone(_skel, "RightHand")
	for key: String in CLIPS:
		var row: Array = CLIPS[key]
		if not _lib.has_animation(StringName(key)):
			continue
		var a := _lib.get_animation(StringName(key))
		var mode: String = row[3]
		if mode != "" and hand >= 0:
			a.set_meta("hit", _hit_time(key, a, hand, mode))
		print("%-7s %.2f s  travel=%s  hit=%s" % [key, a.length, str(a.get_meta("travel", [])), str(a.get_meta("hit", "-"))])
	_player.stop()
	if ResourceSaver.save(_lib, OUT + "lord_of_snow_clips.res", ResourceSaver.FLAG_COMPRESS) != OK:
		_failed += 1
	quit(_failed)

func _rest_height() -> float:
	var xf := MixamoModel.relative(_skel, _body)
	var lo := INF
	var hi := -INF
	for i in _skel.get_bone_count():
		var y := (xf * _skel.get_bone_global_rest(i)).origin.y
		lo = minf(lo, y)
		hi = maxf(hi, y)
	if MixamoModel.bone(_skel, "HeadTop_End") < 0:
		hi += (hi - lo) * 0.07
	return hi - lo

func _hand_at(key: String, t: float, hand: int) -> Vector3:
	_player.play(StringName(key))
	_player.seek(t, true)
	_player.advance(0.0)
	return MixamoModel.relative(_skel, _body) * _skel.get_bone_global_pose(hand).origin

func _hit_time(key: String, a: Animation, hand: int, mode: String) -> float:
	var n := int(a.length * FPS)
	var pts: Array[Vector3] = []
	for k in n + 1:
		pts.append(_hand_at(key, minf(k / FPS, a.length), hand))
	var best := 0
	if mode == "swing":
		var top := -1.0
		for k in range(1, pts.size() - 1):
			var v := pts[k + 1].distance_to(pts[k - 1])
			if k > n * 0.2 and v > top:
				top = v
				best = k
	else: # slam: highest raise first, then the lowest point after it
		var hi := 0
		for k in pts.size():
			if pts[k].y > pts[hi].y:
				hi = k
		best = hi
		for k in range(hi, pts.size()):
			if pts[k].y < pts[best].y:
				best = k
	return snappedf(best / FPS, 0.01)

func _longest(scene: Node) -> Animation:
	var out: Animation = null
	for p: AnimationPlayer in scene.find_children("*", "AnimationPlayer", true, false):
		for nm in p.get_animation_list():
			var an := p.get_animation(nm)
			if out == null or an.length > out.length:
				out = an
	return out

## Removes the hips' ground travel (start to end, straight line) so the clip plays on the spot; keeps sway and bob.
func _bake_in_place(a: Animation, hips: String) -> void:
	var pt := -1
	for i in a.get_track_count():
		if a.track_get_type(i) == Animation.TYPE_POSITION_3D and String(a.track_get_path(i)).ends_with(":" + hips):
			pt = i
	if pt < 0 or a.track_get_key_count(pt) < 2:
		return
	var p0: Vector3 = a.track_get_key_value(pt, 0)
	var p1: Vector3 = a.track_get_key_value(pt, a.track_get_key_count(pt) - 1)
	var drift := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
	# Travel happens where the hips actually move; find the span holding 10%..90% of it.
	var t_from := 0.0
	var t_to := a.length
	var d := drift.length()
	if d > 0.001:
		var dir := drift / d
		var found_from := false
		for k in a.track_get_key_count(pt):
			var p: Vector3 = a.track_get_key_value(pt, k)
			var u := (p - p0).dot(dir) / d
			if not found_from and u > 0.1:
				t_from = a.track_get_key_time(pt, k)
				found_from = true
			if u < 0.9:
				t_to = a.track_get_key_time(pt, mini(k + 1, a.track_get_key_count(pt) - 1))
		a.set_meta("travel", [t_from, t_to, d])
	for k in a.track_get_key_count(pt):
		var p: Vector3 = a.track_get_key_value(pt, k)
		var u := 0.0
		if d > 0.001: # exactly the forward progress, so the feet stay planted when the boss replays the travel
			u = clampf((p - p0).dot(drift / d) / d, 0.0, 1.0)
		a.track_set_key_value(pt, k, Vector3(p.x - drift.x * u, p.y, p.z - drift.z * u))
