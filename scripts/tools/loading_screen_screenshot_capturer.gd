extends Node
## Loading Screen Screenshot Capturer (dev tool, not part of gameplay).
##
## Run scenes/tools/loading_screen_screenshot_capturer.tscn (F6 in the editor, or from the command line). It loads each car in
## `car_scene_paths` on its own, finds the enemies and the boss in it, frames each one with its own camera (HUD, health bars,
## world text and the player hidden), and saves clean PNGs into `loading_screen_folder_path`:
##   loading_enemy_01.png, loading_enemy_02.png ...   one per distinct enemy kind (up to max_enemy_kinds_per_car per car)
##   loading_boss_01.png ...                          one per boss (any *_boss.gd script: the ones with their own big named bar)
##   loading_capture_index.txt                        which car / enemy each file shows, for review
##
## Nothing here is wired into the game: the door-open animation and the current loading behaviour are untouched. The PNGs
## only sit in the folder for review. It reads car/enemy state at runtime and never edits any car, enemy or boss script.
##
## Command-line extras (after `--`): --only=frost_car_1,reactor_car_1   capture just those cars
##                                    --append                           keep numbering after the files already in the folder

## Folder the screenshots are written to (created if missing).
@export var loading_screen_folder_path: String = "res://assets/loading_screen/"
## File name prefix: "<prefix>enemy_01.png", "<prefix>boss_01.png".
@export var screenshot_file_prefix: String = "loading_"
## Seconds each target is given to turn toward the camera and settle before its shot is taken.
@export_range(0.0, 10.0, 0.05) var capture_delay_per_shot: float = 0.9
@export var include_enemies: bool = true
@export var include_bosses: bool = true
## Hard cap on PNGs written in one run (enemies + bosses).
@export var max_screenshots_to_capture: int = 60

@export_group("Cars")
## Car scenes visited, in order.
@export var car_scene_paths: Array[String] = [
	"res://scenes/reactor_car_1.tscn",
	"res://scenes/frost_car_1.tscn",
	"res://scenes/conductor_car_1.tscn",
	"res://scenes/knight_car_1.tscn",
	"res://scenes/island_car_1.tscn",
	"res://scenes/lost_city_car_1.tscn",
	"res://scenes/broken_car_1.tscn",
	"res://scenes/cryo_car_1.tscn",
	"res://scenes/jungle_car_1.tscn",
	"res://scenes/ocean_car_1.tscn",
	"res://scenes/ikea_car_1.tscn",
	"res://scenes/asylum_car_1.tscn",
	"res://scenes/blocky_car_1.tscn",
	"res://scenes/backrooms_car_1.tscn",
	"res://scenes/hivemind_car_1.tscn",
	"res://scenes/mirror_car_1.tscn",
	"res://scenes/treasure_car_1.tscn",
	"res://scenes/cat_car_1.tscn",
	"res://scenes/lava_car_1.tscn",
	"res://scenes/gravity_car_1.tscn",
	"res://scenes/doom_car_1.tscn",
	"res://scenes/mario_car_1.tscn",
	"res://scenes/casino_car_1.tscn",
	"res://scenes/red_light_car_1.tscn",
	"res://scenes/kart_car_1.tscn",
]
## Distinct enemy kinds shot per car (kind = the enemy's script + its `kind` value or its name without the number).
@export var max_enemy_kinds_per_car: int = 3
## Seconds a car gets to finish building (threads, intro fades) before shots start.
@export var car_settle_time: float = 5.0
## Bosses that start asleep or off-stage: car method called to bring them in before the boss shot.
@export var boss_activation_methods: Dictionary = {
	"res://scenes/frost_car_1.tscn": "_wake_boss",
	"res://scenes/island_car_1.tscn": "_spawn_pirate_boss",
	"res://scenes/broken_car_1.tscn": "summon_abominable_snowman",
}
## Enemies that only appear on a trigger: car calls made before the enemy shots. Each entry is [method, args...]; a String
## arg starting with "=" is an expression run on the car (e.g. "=get('_vault_center')").
@export var enemy_activation_calls: Dictionary = {
	"res://scenes/mirror_car_1.tscn": [["_release_panel", 0], ["_release_panel", 1]],
	"res://scenes/treasure_car_1.tscn": [["_spawn_mimic", "=get('_vault_center') + Vector3(0.0, 0.0, 3.0)", Vector3(0.0, 0.0, 1.0)]],
	"res://scenes/cryo_car_1.tscn": [["_wake_bay", 0]],
}
## Seconds after those calls before the enemy shots (tank breakouts are staggered).
@export var enemy_activation_wait: float = 4.0
## Seconds a boss gets after being brought in (waking, landing, roaring) before its shot.
@export var boss_activation_wait: float = 7.0
## Scripts that are in the blade_target group but are not enemies.
@export var skip_script_names: PackedStringArray = ["mystery_box.gd", "jungle_spore.gd", "tutorial_target.gd", "hivemind_barrel.gd", "asylum_bolt.gd"]

@export_group("Framing")
@export_range(20.0, 90.0, 1.0) var camera_fov: float = 50.0
## >1 leaves more room around the target.
@export_range(1.0, 4.0, 0.05) var framing_padding: float = 1.55
## Camera angles tried per target when something blocks the view.
@export_range(1, 16) var visibility_attempts: int = 8
## Share of the target that must be unblocked to accept an angle.
@export_range(0.0, 1.0, 0.05) var min_visible_fraction: float = 0.8
## Window size used while capturing (the PNG size). (0, 0) = keep the current window.
@export var capture_window_size: Vector2i = Vector2i(1920, 1080)
@export var run_on_ready: bool = true
@export var quit_when_done: bool = true

const PlayerHealth := preload("res://scripts/player_health.gd")
const DIRECTIONS := 16

var _cam: Camera3D
var _enemy_n: int = 0
var _boss_n: int = 0
var _written: int = 0
var _index_lines: PackedStringArray = []
var _busy: bool = false
var _keep_alive: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if run_on_ready:
		_start.call_deferred()

func _process(_delta: float) -> void:
	if _keep_alive:
		PlayerHealth.heal(10000.0)

## Moves this node to the root so it survives the car scene changes, then runs the capture.
func _start() -> void:
	var tree := get_tree()
	if get_parent() != tree.root:
		get_parent().remove_child(self)
		tree.root.add_child(self)
	await capture_enemy_and_boss_screenshots()
	if quit_when_done:
		tree.quit()

func capture_enemy_and_boss_screenshots() -> void:
	if _busy:
		return
	_busy = true
	var tree := get_tree()
	var dir_abs := ProjectSettings.globalize_path(loading_screen_folder_path)
	DirAccess.make_dir_recursive_absolute(dir_abs)
	if not DirAccess.dir_exists_absolute(dir_abs):
		push_error("[LoadingCapture] could not create " + dir_abs)
		_busy = false
		return
	var only := PackedStringArray()
	var append := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",", false)
		elif a == "--append":
			append = true
	if append:
		_enemy_n = _count_existing(dir_abs, "enemy_")
		_boss_n = _count_existing(dir_abs, "boss_")
	if capture_window_size != Vector2i.ZERO and DisplayServer.get_name() != "headless":
		get_window().mode = Window.MODE_WINDOWED
		get_window().size = capture_window_size
	_log("writing to %s (enemies %s, bosses %s, max %d)" % [dir_abs, include_enemies, include_bosses, max_screenshots_to_capture])
	_keep_alive = true
	for path in car_scene_paths:
		if _written >= max_screenshots_to_capture:
			break
		if not only.is_empty() and not only.has(path.get_file().get_basename()):
			continue
		await _capture_car(path)
	_keep_alive = false
	tree.paused = false
	_write_index(dir_abs, append)
	_log("done: %d screenshots (%d enemy, %d boss) in %s" % [_written, _enemy_n, _boss_n, dir_abs])
	_busy = false

# ---------------------------------------------------------------- one car

func _capture_car(path: String) -> void:
	var tree := get_tree()
	tree.paused = false
	if not ResourceLoader.exists(path):
		_log("skip %s: no such scene" % path)
		return
	var rm := get_node_or_null("/root/RunManager")
	if rm != null and "skip_cutscenes" in rm:
		rm.set("skip_cutscenes", true) # no door cutscene for these loads
	_log("loading " + path)
	var err := tree.change_scene_to_file(path)
	if err != OK:
		_log("skip %s: load failed (%s)" % [path, error_string(err)])
		return
	await tree.process_frame
	await tree.process_frame
	var car := tree.current_scene
	if car == null or car.scene_file_path != path:
		_log("skip %s: scene did not come up" % path)
		return
	_cam = Camera3D.new()
	_cam.name = "LoadingCaptureCamera"
	_cam.fov = camera_fov
	_cam.far = 600.0
	car.add_child(_cam)
	var player := car.get("player") as Node3D if "player" in car else null
	if player != null and player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	await _wait(car_settle_time)
	if not is_instance_valid(car):
		return
	var key := path.get_file().get_basename()
	if include_enemies:
		var calls: Array = enemy_activation_calls.get(path, [])
		for c in calls:
			_call_on_car(car, c)
		if not calls.is_empty():
			await _wait(enemy_activation_wait)
		var done := {}
		var done_scripts := {}
		for e in _enemy_targets(car):
			if done.size() >= max_enemy_kinds_per_car or _written >= max_screenshots_to_capture:
				break
			var kind := _kind_key(e)
			if done.has(kind) or not _usable(e) or (kind.ends_with("|@") and done_scripts.has(_script_name(e))):
				continue
			done[kind] = true
			done_scripts[_script_name(e)] = true
			_enemy_n += 1
			var file := "%senemy_%02d.png" % [screenshot_file_prefix, _enemy_n]
			if await _shoot(car, e, file):
				_index_lines.append("%s  car=%s  enemy=%s  (%s)" % [file, key, e.name, _script_name(e)])
			else:
				_enemy_n -= 1
	if include_bosses and _written < max_screenshots_to_capture and is_instance_valid(car):
		var method: String = boss_activation_methods.get(path, "")
		if method != "" and car.has_method(method):
			car.call(method)
			await _wait(boss_activation_wait)
		for b in _boss_targets(car):
			if _written >= max_screenshots_to_capture:
				break
			if not _usable(b):
				continue
			_boss_n += 1
			var file := "%sboss_%02d.png" % [screenshot_file_prefix, _boss_n]
			if await _shoot(car, b, file):
				_index_lines.append("%s  car=%s  boss=%s  (%s)" % [file, key, b.name, _script_name(b)])
			else:
				_boss_n -= 1
	tree.paused = false

func _enemy_targets(car: Node) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var seen := {}
	var pool: Array = []
	if "enemies" in car and car.get("enemies") is Array:
		pool.append_array(car.get("enemies"))
	pool.append_array(get_tree().get_nodes_in_group("blade_target"))
	for n in pool:
		var e := n as Node3D
		if e == null or not is_instance_valid(e) or seen.has(e) or not car.is_ancestor_of(e):
			continue
		seen[e] = true
		var s := _script_name(e)
		if s == "" or s.ends_with("_boss.gd") or skip_script_names.has(s):
			continue
		out.append(e)
	return out

func _boss_targets(car: Node) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var b := car.get("boss") as Node3D if "boss" in car else null
	if b != null and is_instance_valid(b) and _script_name(b).ends_with("_boss.gd"):
		out.append(b)
	for n in get_tree().get_nodes_in_group("blade_target"):
		var e := n as Node3D
		if e != null and is_instance_valid(e) and not out.has(e) and car.is_ancestor_of(e) and _script_name(e).ends_with("_boss.gd"):
			out.append(e)
	return out

func _usable(e: Node3D) -> bool:
	if not is_instance_valid(e) or not e.is_inside_tree() or not e.is_visible_in_tree():
		return false
	if "alive" in e and not bool(e.get("alive")):
		return false
	return true

func _script_name(n: Node) -> String:
	var s := n.get_script() as Script
	return s.resource_path.get_file() if s != null else ""

func _kind_key(e: Node3D) -> String:
	if "kind" in e and e.get("kind") != null:
		return "%s|kind %s" % [_script_name(e), str(e.get("kind"))]
	# A name Godot auto-renamed ("@Node3D@123") is a repeat of a name already used by the same script.
	if String(e.name).begins_with("@"):
		return _script_name(e) + "|@"
	return _script_name(e) + "|" + String(e.name).rstrip("0123456789_")

# ---------------------------------------------------------------- one shot

## Frames `t`, lets it turn toward the hidden player standing at the camera, freezes the game, hides UI clutter and saves the PNG.
func _shoot(car: Node, t: Node3D, file: String) -> bool:
	var tree := get_tree()
	tree.paused = false
	var player := car.get("player") as Node3D if "player" in car else null
	var box := _visual_box(t)
	var dir := _best_direction(car, t, box)
	var cam_pos := _camera_spot(car, t, box, dir)
	if player != null:
		player.visible = false
		player.global_position = Vector3(cam_pos.x, t.global_position.y + 0.05, cam_pos.z)
		if player is CharacterBody3D:
			(player as CharacterBody3D).velocity = Vector3.ZERO
	_aim(cam_pos, box.get_center())
	await _wait(capture_delay_per_shot)
	if not is_instance_valid(t) or not is_instance_valid(car):
		return false
	tree.paused = true
	_hide_clutter()
	box = _visual_box(t)
	# Walls without collision (Backrooms) or props can still hide the target: test what the camera really sees and try
	# other angles until enough of the target is in view.
	var dirs := _directions_by_clearance(car, t, box)
	dirs.erase(dir)
	dirs.push_front(dir)
	var best_dir := dir
	var best_vis := 0.0
	var best_q := -1.0
	var want := _wanted_distance(box)
	for i in mini(dirs.size(), visibility_attempts):
		cam_pos = _camera_spot(car, t, box, dirs[i])
		_aim(cam_pos, box.get_center())
		var vis := await _visible_fraction(t)
		# Quality: how much is in view, marked down when a wall forced the camera closer than the framing wants.
		var room := clampf(cam_pos.distance_to(box.get_center()) / want, 0.3, 1.0)
		var q := vis * room + room * 0.01
		if q > best_q + 0.01:
			best_q = q
			best_vis = vis
			best_dir = dirs[i]
		if vis >= min_visible_fraction and room >= 0.8:
			break
	cam_pos = _camera_spot(car, t, box, best_dir)
	_aim(cam_pos, box.get_center())
	var img := await _grab()
	tree.paused = false
	if img == null or img.is_empty():
		_log("  %s: empty frame" % file)
		return false
	var abs_path := ProjectSettings.globalize_path(loading_screen_folder_path).path_join(file)
	var err := img.save_png(abs_path)
	if err != OK or not FileAccess.file_exists(abs_path):
		_log("  %s: save failed (%s)" % [file, error_string(err)])
		return false
	_written += 1
	_log("  saved %s <- %s (%s) dist %.1f, %d%% in view" % [file, t.name, _script_name(t), cam_pos.distance_to(box.get_center()), roundi(best_vis * 100.0)])
	return true

func _grab() -> Image:
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()

## Share of the target that is not hidden behind something else (0..1). The target is painted a flat marker colour and
## rendered twice, once with the scene and once alone: marker pixels with the scene / marker pixels alone.
func _visible_fraction(t: Node3D) -> float:
	const TARGET_BIT := 1 << 19
	const W := 192
	const H := 108
	var geos: Array[GeometryInstance3D] = []
	var stack: Array[Node] = [t]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D or n is MultiMeshInstance3D:
			geos.append(n)
		stack.append_array(n.get_children())
	var mark := StandardMaterial3D.new()
	mark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mark.albedo_color = Color(1.0, 0.0, 1.0)
	mark.disable_fog = true
	mark.cull_mode = BaseMaterial3D.CULL_DISABLED
	var old_mat: Array[Material] = []
	for g in geos:
		old_mat.append(g.material_override)
		g.material_override = mark
		g.layers |= TARGET_BIT
	var full := await _grab()
	var old_mask := _cam.cull_mask
	_cam.cull_mask = TARGET_BIT
	var only := await _grab()
	_cam.cull_mask = old_mask
	for i in geos.size():
		if is_instance_valid(geos[i]):
			geos[i].material_override = old_mat[i]
			geos[i].layers &= ~TARGET_BIT
	for img: Image in [full, only]:
		img.convert(Image.FORMAT_RGB8)
		img.resize(W, H, Image.INTERPOLATE_NEAREST)
	var covered := 0
	var seen := 0
	for y in H:
		for x in W:
			if not _is_mark(only.get_pixel(x, y)):
				continue
			covered += 1
			if _is_mark(full.get_pixel(x, y)):
				seen += 1
	if covered < 20:
		return 0.0
	return float(seen) / float(covered)

func _is_mark(c: Color) -> bool:
	return c.r > 0.45 and c.b > 0.45 and c.g < 0.3 and absf(c.r - c.b) < 0.3

func _aim(pos: Vector3, at: Vector3) -> void:
	_cam.global_position = pos
	if not pos.is_equal_approx(at):
		var up := Vector3.UP if absf((at - pos).normalized().y) < 0.98 else Vector3.FORWARD
		_cam.look_at(at, up)
	_cam.make_current()

## World-space box around the target's visible geometry (falls back to a 1 m box above its origin).
func _visual_box(t: Node3D) -> AABB:
	var box := AABB()
	var have := false
	var stack: Array[Node] = [t]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and not (n as Node3D).visible:
			continue
		if String(n.name).begins_with("EnemyHealthBar"):
			continue
		if n is GeometryInstance3D and not (n is Label3D or n is SpriteBase3D or n is GPUParticles3D or n is CPUParticles3D):
			var g := n as GeometryInstance3D
			var b := g.global_transform * g.get_aabb()
			if b.size.length() > 0.001 and b.size.length() < 60.0:
				box = b if not have else box.merge(b)
				have = true
		stack.append_array(n.get_children())
	if not have:
		box = AABB(t.global_position + Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 1.8, 1.0))
	return box

func _radius(box: AABB) -> float:
	return clampf(box.size.length() * 0.5, 0.35, 14.0)

## Distance that fits the target's height (vertical FOV) and its width (horizontal FOV at the capture aspect).
func _wanted_distance(box: AABB) -> float:
	var half_v := tan(deg_to_rad(camera_fov * 0.5))
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(vp.y, 1.0)
	var half_h := half_v * aspect
	var h := clampf(box.size.y, 0.3, 24.0) * 0.5
	var w := clampf(maxf(box.size.x, box.size.z), 0.3, 24.0) * 0.5
	return maxf(maxf(h / half_v, w / half_h) * framing_padding + w * 0.5, 1.2)

## Horizontal direction (from the target) with the clearest line for the camera; ties go to the target's own facing.
func _best_direction(car: Node, t: Node3D, box: AABB) -> Vector3:
	return _directions_by_clearance(car, t, box)[0]

## All test directions, clearest first.
func _directions_by_clearance(car: Node, t: Node3D, box: AABB) -> Array[Vector3]:
	var want := _wanted_distance(box)
	var face := t.global_basis.z
	face.y = 0.0
	face = face.normalized() if face.length() > 0.01 else Vector3.BACK
	var scored: Array = []
	for i in DIRECTIONS:
		var d := face.rotated(Vector3.UP, TAU * float(i) / float(DIRECTIONS))
		var free := _clearance(car, t, box, d, want)
		scored.append([minf(free, want) * 10.0 + d.dot(face), d])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out: Array[Vector3] = []
	for s in scored:
		out.append(s[1])
	return out

func _camera_spot(car: Node, t: Node3D, box: AABB, dir: Vector3) -> Vector3:
	var want := _wanted_distance(box)
	var free := _clearance(car, t, box, dir, want)
	var dist := clampf(free - 0.35, 0.8, want)
	var lift := _radius(box) * 0.18
	return box.get_center() + dir * dist + Vector3(0.0, lift, 0.0)

## How far the camera can back away from the target's centre along `dir` before hitting level geometry.
func _clearance(car: Node, t: Node3D, box: AABB, dir: Vector3, want: float) -> float:
	var space := (car as Node3D).get_world_3d().direct_space_state if car is Node3D else t.get_world_3d().direct_space_state
	var from := box.get_center()
	var to := from + dir * (want + 0.4) + Vector3(0.0, _radius(box) * 0.18, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = _exclude_rids(car, t)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return want + 0.4
	return from.distance_to(hit["position"])

func _exclude_rids(car: Node, t: Node3D) -> Array[RID]:
	var out: Array[RID] = []
	var roots: Array[Node] = [t]
	var player := car.get("player") as Node if "player" in car else null
	if player != null:
		roots.append(player)
	while not roots.is_empty():
		var n: Node = roots.pop_back()
		if n is CollisionObject3D:
			out.append((n as CollisionObject3D).get_rid())
		roots.append_array(n.get_children())
	return out

## Hides HUDs (every CanvasLayer), floating enemy health bars and all world text for a clean frame.
func _hide_clutter() -> void:
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n == self:
			continue
		if n is CanvasLayer:
			(n as CanvasLayer).visible = false
			continue
		if n is Label3D or (n is Node3D and String(n.name).begins_with("EnemyHealthBar")):
			(n as Node3D).visible = false
			continue
		stack.append_array(n.get_children())

# ---------------------------------------------------------------- helpers

func _call_on_car(car: Node, entry: Array) -> void:
	if entry.is_empty() or not car.has_method(String(entry[0])):
		_log("  activation %s: no such method" % [entry])
		return
	var args: Array = []
	for a in entry.slice(1):
		if a is String and (a as String).begins_with("="):
			var ex := Expression.new()
			if ex.parse((a as String).substr(1)) != OK:
				_log("  activation arg %s: %s" % [a, ex.get_error_text()])
				return
			a = ex.execute([], car)
			if ex.has_execute_failed():
				_log("  activation arg %s failed" % [a])
				return
		args.append(a)
	car.callv(String(entry[0]), args)

func _wait(sec: float) -> void:
	var t := 0.0
	while t < sec:
		await get_tree().process_frame
		t += get_process_delta_time()

func _count_existing(dir_abs: String, kind: String) -> int:
	var n := 0
	for f in DirAccess.get_files_at(dir_abs):
		if f.begins_with(screenshot_file_prefix + kind) and f.ends_with(".png"):
			n = maxi(n, int(f.get_basename().trim_prefix(screenshot_file_prefix + kind)))
	return n

func _write_index(dir_abs: String, append: bool) -> void:
	var path := dir_abs.path_join(screenshot_file_prefix + "capture_index.txt")
	var f: FileAccess
	if append and FileAccess.file_exists(path):
		f = FileAccess.open(path, FileAccess.READ_WRITE)
		if f != null:
			f.seek_end()
	else:
		f = FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_line("Loading screen captures (for review; not used by the game yet). File  car  target  (script)")
	if f == null:
		_log("could not write " + path)
		return
	for l in _index_lines:
		f.store_line(l)
	f.close()

func _log(msg: String) -> void:
	print("[LoadingCapture] ", msg)
