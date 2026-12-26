extends SceneTree
## Builds the Abominable Snowman's own clip library (assets/enemies/abominable/yeti_clips.res) for abominable_snowman_boss.gd:
##   godot --headless --path . --import
##   godot --headless --path . --script res://scripts/tools/build_abominable_moves.gd
## Every clip he plays lives in this one file, so later changes to the Mutant boss's library (assets/enemies/mutant/mutant_clips.res)
## cannot change him. Clips:
##   slam       Mixamo "Zombie Overhead Two-Hand Attack" on the Mutant: both fists high overhead, then hammered into the deck (Frost Slam)
##   throw      Mixamo "Picking Up Object And Throwing" on the Mutant: scoops from the deck, heaves it up, hurls overhand (Ice Boulders)
##   howl       Mixamo "Zombie Screaming" on the Mutant: hunched, chest-out scream (Howling Charge wind-up)
##   slam_leap  the old grounded Mutant Jump Attack (built by build_abominable_snowman.gd); kept as a fallback
##   breathe, walk, run, leap, roar, swipe, dying   copied from the Mutant library (Mixamo Mutant clips)
## The three new FBX files were exported from Mixamo on the "Mutant" character itself, so they need no retargeting.

const SRC := "res://animations/mixamo/abominable/"
const MUTANT_CLIPS := "res://assets/enemies/mutant/mutant_clips.res"
const OUT := "res://assets/enemies/abominable/yeti_clips.res"
const NEW := {"slam": "Yeti Overhead Smash", "throw": "Yeti Boulder Throw", "howl": "Yeti Howl"}
const FROM_MUTANT := ["breathe", "walk", "run", "leap", "roar", "swipe", "dying"]
const LOOPS := ["breathe", "walk", "run"]

func _init() -> void:
	var lib := AnimationLibrary.new()
	var failed := 0
	var old := load(OUT) as AnimationLibrary if ResourceLoader.exists(OUT) else null
	if old != null:
		var leap_slam := &"slam_leap" if old.has_animation(&"slam_leap") else &"slam"
		if old.has_animation(leap_slam) and (leap_slam == &"slam_leap" or not old.has_animation(&"howl")):
			lib.add_animation(&"slam_leap", old.get_animation(leap_slam).duplicate(true))
	var mut := load(MUTANT_CLIPS) as AnimationLibrary
	for key: String in FROM_MUTANT:
		if mut != null and mut.has_animation(StringName(key)):
			lib.add_animation(StringName(key), mut.get_animation(StringName(key)).duplicate(true))
		elif old != null and old.has_animation(StringName(key)):
			lib.add_animation(StringName(key), old.get_animation(StringName(key)).duplicate(true))
		else:
			printerr("missing clip: ", key)
			failed += 1
	for key: String in NEW:
		var path: String = SRC + String(NEW[key]) + ".fbx"
		if not ResourceLoader.exists(path):
			printerr("missing: ", path)
			failed += 1
			continue
		var scene: Node = (load(path) as PackedScene).instantiate()
		var a: Animation = _longest(scene).duplicate(true)
		a.loop_mode = Animation.LOOP_NONE
		lib.add_animation(StringName(key), a)
		scene.free()
	for key: String in LOOPS:
		if lib.has_animation(StringName(key)):
			lib.get_animation(StringName(key)).loop_mode = Animation.LOOP_LINEAR
	for n in lib.get_animation_list():
		print("%-10s %.2f s  %d tracks" % [n, lib.get_animation(n).length, lib.get_animation(n).get_track_count()])
	if ResourceSaver.save(lib, OUT, ResourceSaver.FLAG_COMPRESS) != OK:
		failed += 1
	print("build finished, errors: ", failed)
	quit(failed)

func _longest(scene: Node) -> Animation:
	var out: Animation = null
	for p: AnimationPlayer in scene.find_children("*", "AnimationPlayer", true, false):
		for n in p.get_animation_list():
			var a := p.get_animation(n)
			if out == null or a.length > out.length:
				out = a
	return out
