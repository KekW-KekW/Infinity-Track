extends "res://scripts/tools/loading_screen_screenshot_capturer.gd"
## Loading Model Baker (dev tool, not part of gameplay).
##
## Run scenes/tools/loading_model_baker.tscn. It visits the same cars as the screenshot capturer, finds the same enemies
## and bosses (same activation calls), and instead of a PNG it saves a script-free copy of each one's visible model as a
## .scn in `model_folder_path`. Those copies have no AI, scripts, physics, collision, sounds or health bars: they are only
## meshes, skeletons, materials and AnimationPlayers, for the 3D loading viewer (scripts/skyrim_loading_viewer.gd).
## A newly added enemy shows up in the viewer after re-running this with --only=<its_car> --append.
## Writes loading_models_index.txt (file, display name, car, source script). Never edits a car or enemy script.

## Where the baked model scenes go (the viewer reads every .scn here).
@export var model_folder_path: String = "res://assets/loading_screen/models/"
## Shown on the viewer instead of the node name. Key = enemy/boss script file name.
@export var display_name_by_script: Dictionary = {
	"reactor_boss.gd": "Surge",
	"frost_boss.gd": "The Lord of Snow",
	"conductor_boss.gd": "The Conductor Engine",
	"knight_boss.gd": "The Black Knight",
	"pirate_boss.gd": "Pirate Captain",
	"mutant_boss.gd": "The Mutant",
	"abominable_snowman_boss.gd": "Abominable Snowman",
	"treasure_mimic.gd": "Treasure Mimic",
	"mannequin_enemy.gd": "Murderous Mannequin",
	"forest_monster.gd": "Forest Monster",
	"asylum_demon_boss.gd": "Undead Demon",
}
## Scripts baked as bosses (big named bar) even though their file is not *_boss.gd.
@export var boss_like_scripts: PackedStringArray = ["forest_monster.gd"]

var _baked: Array[String] = []
var _names_used := {}


func _ready() -> void:
	loading_screen_folder_path = model_folder_path
	max_enemy_kinds_per_car = 6
	capture_delay_per_shot = 0.25
	max_screenshots_to_capture = 200
	capture_window_size = Vector2i(640, 360)
	skip_script_names = skip_script_names.duplicate()
	super._ready()


## Called by the capturer for every enemy / boss it would have photographed.
func _shoot(car: Node, t: Node3D, file: String) -> bool:
	var tree := get_tree()
	tree.paused = false
	await tree.process_frame
	if not is_instance_valid(t) or not is_instance_valid(car):
		return false
	var script_name := _script_name(t)
	var boss := file.contains("boss_") or boss_like_scripts.has(script_name)
	var car_key := car.scene_file_path.get_file().get_basename().trim_suffix("_1").trim_suffix("_car")
	var base := String(t.name).to_lower().trim_prefix("enemy_").trim_prefix("boss_").rstrip("0123456789_")
	if base.begins_with("@") or base == "":
		base = script_name.get_basename()
		if "kind" in t and t.get("kind") != null:
			base += "_" + str(t.get("kind")).to_lower()
	var out_name_base := base.trim_prefix(car_key + "_") if base.length() > car_key.length() + 1 else base
	var out_name := "%s_%s_%s" % ["boss" if boss else "enemy", car_key, out_name_base]
	if _names_used.has(out_name):
		return false
	_names_used[out_name] = true
	var nice := _display_name(t, script_name, base)
	var copy := _bake_copy(t)
	if copy == null:
		_log("  %s: nothing visible to bake" % out_name)
		return false
	copy.set_meta("loading_display_name", nice)
	copy.set_meta("loading_kind", "boss" if boss else "enemy")
	copy.set_meta("loading_source_car", car.scene_file_path)
	copy.set_meta("loading_source_script", script_name)
	var packed := PackedScene.new()
	var err := packed.pack(copy)
	copy.free()
	if err != OK:
		_log("  %s: pack failed (%s)" % [out_name, error_string(err)])
		return false
	var path := model_folder_path.path_join(out_name + ".scn")
	err = ResourceSaver.save(packed, path, ResourceSaver.FLAG_COMPRESS)
	var abs_path := ProjectSettings.globalize_path(path)
	if err != OK or not FileAccess.file_exists(abs_path):
		_log("  %s: save failed (%s)" % [out_name, error_string(err)])
		return false
	var size := FileAccess.get_file_as_bytes(abs_path).size()
	_written += 1
	_baked.append(path)
	_index_lines.append("%s.scn  name=%s  car=%s  (%s)  %d KB" % [out_name, nice, car.scene_file_path.get_file(), script_name, size / 1024])
	_log("  baked %s <- %s (%s) %d KB" % [out_name, t.name, script_name, size / 1024])
	return true


func _display_name(t: Node, script_name: String, base: String) -> String:
	if display_name_by_script.has(script_name):
		return String(display_name_by_script[script_name])
	if "display_name" in t and String(t.get("display_name")) != "":
		return String(t.get("display_name")).capitalize()
	var words := base.split("_", false)
	var out := PackedStringArray()
	for w in words:
		out.append(w if w in ["of", "the"] and not out.is_empty() else w.capitalize())
	return " ".join(out)


## Script-free copy of what `t` shows, standing at the origin (its own scale kept).
func _bake_copy(t: Node3D) -> Node3D:
	var dup := t.duplicate(0) as Node # no scripts, signals or groups
	if dup == null:
		return null
	var root := _strip(dup) as Node3D
	if root == null:
		return null
	root.name = String(t.name).rstrip("0123456789_")
	root.transform = Transform3D(Basis.from_scale(t.global_basis.get_scale()), Vector3.ZERO)
	var meshes := 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		n.scene_file_path = ""
		if n != root:
			n.owner = root
		if n is GeometryInstance3D:
			meshes += 1
		stack.append_array(n.get_children())
	if meshes == 0:
		root.free()
		return null
	return root


## Removes everything that is not a visual (collision, sound, AI helpers, health bars, world text, hidden parts) and turns
## physics bodies / areas into plain Node3Ds. Returns the (possibly replaced) node, or null when it was removed.
func _strip(n: Node) -> Node:
	for c in n.get_children():
		var kept := _strip(c)
		if kept == null:
			n.remove_child(c)
			c.free()
	if _drop(n):
		return null
	if n is CollisionObject3D or (n is Node3D and n.get_class() != "Node3D" and not _keep_class(n)):
		var plain := Node3D.new()
		plain.name = n.name
		plain.transform = (n as Node3D).transform
		plain.visible = (n as Node3D).visible
		for c in n.get_children():
			n.remove_child(c)
			plain.add_child(c)
		var parent := n.get_parent()
		if parent != null:
			var idx := n.get_index()
			parent.remove_child(n)
			parent.add_child(plain)
			parent.move_child(plain, idx)
		n.free()
		return plain
	return n


func _keep_class(n: Node) -> bool:
	return n is GeometryInstance3D or n is Skeleton3D or n is BoneAttachment3D or n is Light3D or n is Decal \
		or n is Marker3D


func _drop(n: Node) -> bool:
	if String(n.name).begins_with("EnemyHealthBar"):
		return true
	if n is Label3D or n is CollisionShape3D or n is CollisionPolygon3D or n is AudioStreamPlayer3D or n is RayCast3D \
			or n is ShapeCast3D or n is Camera3D or n is NavigationAgent3D or n is NavigationObstacle3D \
			or n is VisibleOnScreenNotifier3D or n is RemoteTransform3D or n is AnimationTree or n is SkeletonModifier3D \
			or n is PhysicalBoneSimulator3D or n is SkeletonIK3D:
		return true
	if n is Node3D:
		if not (n as Node3D).visible:
			return true
		if (n is GPUParticles3D and not (n as GPUParticles3D).emitting) or (n is CPUParticles3D and not (n as CPUParticles3D).emitting):
			return true
		return false
	return not (n is AnimationPlayer)


func _write_index(dir_abs: String, append: bool) -> void:
	var path := ProjectSettings.globalize_path(model_folder_path).path_join("loading_models_index.txt")
	var f: FileAccess
	if append and FileAccess.file_exists(path):
		f = FileAccess.open(path, FileAccess.READ_WRITE)
		if f != null:
			f.seek_end()
	else:
		f = FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_line("Baked loading-viewer models (scripts/tools/loading_model_baker.gd). File  name  car  (script)  size")
	if f == null:
		_log("could not write " + path)
		return
	for l in _index_lines:
		f.store_line(l)
	f.close()
	_log("baked %d models" % _baked.size())


## The Undead Demon only exists on a return visit to the asylum (RunManager.asylum_completed) and drops in through the floor
## when the player walks up the courtyard: load the car a second time as a return visit and drop him straight in.
func _capture_car(path: String) -> void:
	await super(path)
	if not include_bosses or not path.ends_with("asylum_car_1.tscn"):
		return
	var tree := get_tree()
	var rm := get_node_or_null("/root/RunManager")
	if rm == null or not ("asylum_completed" in rm):
		return
	rm.set("asylum_completed", true)
	rm.set("skip_cutscenes", true)
	var return_path := path.get_base_dir().path_join("asylum_return_car_1.tscn") # the return visit is its own car now
	_log("loading %s (return visit, Undead Demon)" % return_path)
	if tree.change_scene_to_file(return_path) == OK:
		await tree.process_frame
		await tree.process_frame
		var car := tree.current_scene
		await _wait(car_settle_time)
		var ev: Node = car.get("demon_event") if is_instance_valid(car) and "demon_event" in car else null
		var player := car.get("player") as Node3D if is_instance_valid(car) and "player" in car else null
		if ev != null and player != null and ev.has_method("_drop_demon"):
			ev.call("_drop_demon", player)
			await _wait(boss_activation_wait)
			var b := ev.get("boss") as Node3D
			if b != null and _usable(b):
				_boss_n += 1
				if not await _shoot(car, b, "%sboss_%02d.png" % [screenshot_file_prefix, _boss_n]):
					_boss_n -= 1
		else:
			_log("  no demon event on the return visit")
	rm.set("asylum_completed", false)
	tree.paused = false
