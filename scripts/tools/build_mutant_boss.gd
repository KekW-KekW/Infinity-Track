extends SceneTree
## Builds the Mutant boss files used by mutant_boss.gd from the Mixamo "Mutant" downloads. Run again after changing a file in
## res://animations/mixamo/mutant/ (import first):
##   godot --headless --path . --import
##   godot --headless --path . --script res://scripts/tools/build_mutant_boss.gd
## Writes assets/enemies/mutant/mutant_clips.res (all 21 clips in one library) and mutant_crystals.png (which parts glow).
## Clips that travel or turn are baked in place; the travel / turn is stored as metadata and replayed by the boss itself, so he
## really ends up where the animation puts him:  "travel" = [from s, to s, metres]   "turn" = [from s, to s, degrees]

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const SRC := "res://animations/mixamo/mutant/"
const OUT := "res://assets/enemies/mutant/"
const FPS := 30.0

## name: [file, loops, travel, turn]
const CLIPS := {
	"breathe": ["Mutant Breathing Idle", true, [], []],
	"stretch": ["Mutant Idle Stretching", false, [], []],
	"stretch_long": ["Mutant Idle Stretching Breathing", false, [], []],
	"roar": ["Mutant Roaring", false, [], []],
	"flex": ["Mutant Flexing Muscles", false, [], []],
	"walk": ["Mutant Walking", true, [0.0, 1.43, 1.74], []],
	"run": ["Mutant Run", true, [0.0, 0.87, 1.91], []],
	"turn_r45": ["Mutant Right Turn 45", false, [], [0.15, 1.2, -45.0]],
	"turn_r90": ["Mutant Right Turn 90", false, [], [0.35, 1.7, -90.0]],
	"step_r45": ["Mutant Right Turn 45 Game Blend", false, [], []],
	"step_l45": ["Mutant Left Turn 45 Game Blend", false, [], []],
	"punch": ["Mutant Punch", false, [], []],
	"swipe": ["Mutant Swiping", false, [], []],
	"leap": ["Mutant Jump Attack", false, [0.42, 1.52, 1.55], []],
	"leap_ready": ["Mutant Jump Attack To Ready", false, [0.42, 1.52, 1.55], []],
	"stomp": ["Mutant Jumping", false, [], []],
	"hop": ["Mutant Jumping Game Blend", false, [], []],
	"dying": ["Mutant Dying", false, [], []],
	# Dec 15, exported from Mixamo on the Mutant body (in place, no baking needed):
	"grab_slam": ["Mutant Grab And Slam", false, [], []],
	"stomp_hard": ["Mutant Hard Floor Stomp", false, [], []],
	"smash": ["Mutant Overhead Smash", false, [], []], # Mixamo "Zombie Attack" (overhead two-hand)
}

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var body: Node = (load(SRC + "Mutant.fbx") as PackedScene).instantiate()
	var skel := MixamoModel.skeleton_of(body)
	var hips := skel.get_bone_name(MixamoModel.bone(skel, "Hips"))
	var lib := AnimationLibrary.new()
	var failed := 0
	for key: String in CLIPS:
		var row: Array = CLIPS[key]
		var path: String = SRC + String(row[0]) + ".fbx"
		if not ResourceLoader.exists(path):
			printerr("missing: ", path)
			failed += 1
			continue
		var scene: Node = (load(path) as PackedScene).instantiate()
		var src: Animation = _longest(scene)
		var a: Animation = src.duplicate(true)
		_bake(a, hips, row[2], row[3])
		a.loop_mode = Animation.LOOP_LINEAR if row[1] else Animation.LOOP_NONE
		if not (row[2] as Array).is_empty():
			a.set_meta("travel", row[2])
		if not (row[3] as Array).is_empty():
			a.set_meta("turn", row[3])
		lib.add_animation(StringName(key), a)
		print("%-13s %.2f s  %d tracks" % [key, a.length, a.get_track_count()])
		scene.free()
	body.free()
	if ResourceSaver.save(lib, OUT + "mutant_clips.res", ResourceSaver.FLAG_COMPRESS) != OK:
		failed += 1
	_crystal_mask()
	quit(failed)

func _longest(scene: Node) -> Animation:
	var out: Animation = null
	for p: AnimationPlayer in scene.find_children("*", "AnimationPlayer", true, false):
		for n in p.get_animation_list():
			var a := p.get_animation(n)
			if out == null or a.length > out.length:
				out = a
	return out

func _bake(a: Animation, hips: String, travel: Array, turn: Array) -> void:
	if travel.is_empty() and turn.is_empty():
		return
	var pt := -1
	var rt := -1
	for i in a.get_track_count():
		if String(a.track_get_path(i)).ends_with(":" + hips):
			if a.track_get_type(i) == Animation.TYPE_POSITION_3D:
				pt = i
			elif a.track_get_type(i) == Animation.TYPE_ROTATION_3D:
				rt = i
	var n := int(ceil(a.length * FPS))
	var pos: Array[Vector3] = []
	var rot: Array[Quaternion] = []
	for k in n + 1:
		var t := minf(k / FPS, a.length)
		var z := 0.0
		var yaw := 0.0
		if not travel.is_empty():
			z = clampf(inverse_lerp(travel[0], travel[1], t), 0.0, 1.0) * float(travel[2])
		if not turn.is_empty():
			yaw = deg_to_rad(float(turn[2])) * smoothstep(float(turn[0]), float(turn[1]), t)
		var inv := Quaternion(Vector3.UP, -yaw)
		pos.append(inv * (a.position_track_interpolate(pt, t) - Vector3(0.0, 0.0, z)))
		rot.append((inv * a.rotation_track_interpolate(rt, t)).normalized())
	for track in [pt, rt]:
		for k in range(a.track_get_key_count(track) - 1, -1, -1):
			a.track_remove_key(track, k)
	for k in n + 1:
		var t := minf(k / FPS, a.length)
		a.position_track_insert_key(pt, t, pos[k])
		a.rotation_track_insert_key(rt, t, rot[k])

## White where the skin texture is crystal cyan, black elsewhere, tinted by the texture so the facets stay visible.
func _crystal_mask() -> void:
	var img := (load(SRC + "Mutant_0.png") as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	img.resize(1024, 1024, Image.INTERPOLATE_LANCZOS)
	var out := Image.create(1024, 1024, false, Image.FORMAT_RGB8)
	for y in 1024:
		for x in 1024:
			var c := img.get_pixel(x, y)
			var cyan := minf(c.g, c.b) - c.r
			var k := smoothstep(0.10, 0.24, cyan) * smoothstep(0.2, 0.42, c.v)
			out.set_pixel(x, y, Color(c.r * 0.4, c.g, c.b) * k)
	out.save_png(ProjectSettings.globalize_path(OUT + "mutant_crystals.png"))
