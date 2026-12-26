extends Node
## Per-car exploration map (autoload "CarMap"). Press M (map_key) to pop the map up; press it again or Esc to close it.
## The game does not pause and no movement/attack input is used or blocked: the map only listens for M and Esc.
##
## Like the Totems autoload ("Relics") it attaches itself to any scene that contains a node named "Player" and does NOT edit
## cars, enemies or pickups: the car's floor/wall geometry is read from its static collision (car_map_state.gd), enemies come
## from the "blade_target" group, pickups are recognised by their script file (node_added hook). Everything is read-only.
## Hub, main menu and character select are skipped (map_disabled_scenes). Turn the whole thing off with car_map_enabled = false.

const State := preload("res://scripts/car_map/car_map_state.gd")
const View := preload("res://scripts/car_map/car_map_view.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")

@export_group("Car Map")
@export var car_map_enabled: bool = true
## Key that opens/closes the map (a name Godot understands, e.g. "M"). Tab is the inventory, I/V/G are taken too.
@export var map_key: String = "M"
## The map never pauses the game; kept as a switch for completeness (true = tree is paused while it is open).
@export var map_pauses_game: bool = false
## Share of the screen (width and height) the pop-up covers, centred.
@export_range(0.3, 0.98, 0.01) var map_screen_fraction: float = 0.75
## Opacity of the whole pop-up (the game stays visible behind it).
@export_range(0.2, 1.0, 0.01) var map_overlay_alpha: float = 0.92
## Extra dimming of the game screen behind the pop-up.
@export_range(0.0, 0.8, 0.01) var screen_dim_alpha: float = 0.25
@export var map_open_anim_time: float = 0.15
## "clean" = flat white floors, "detailed" = light grey with a 2 m grid, "textured" = steel deck plating with seams, rivets, tread and grime.
@export_enum("clean", "detailed", "textured") var map_style: String = "textured"
## 1 = the whole car fits on screen; higher zooms in (the view then centres on the car, or follows Space Nomad).
@export var map_zoom: float = 1.0
@export var map_follow_player: bool = false
@export var map_padding_m: float = 4.0
@export var show_close_hint: bool = true
@export var border_color: Color = Color(0.50, 0.12, 0.62)
@export_group("Reveal")
@export var reveal_radius_m: float = 14.0
@export_range(0.05, 1.0, 0.01) var reveal_softness: float = 0.35
@export var mask_resolution: int = 256
@export var geo_resolution: int = 512
@export var map_reveal_update_hz: float = 10.0
@export var map_marker_update_hz: float = 12.0
## Milliseconds per frame spent painting the car's geometry onto the map (spread over a few frames).
@export var raster_budget_ms: float = 3.0
## Seconds after entering a car before its geometry is read (cars build themselves in _ready/early frames).
@export var scan_delay: float = 0.5
@export_group("Player Arrow")
@export var player_arrow_color: Color = Color(0.55, 0.05, 0.65)
@export var player_arrow_outline_color: Color = Color(1, 1, 1)
@export var player_arrow_size: float = 22.0
@export_group("Markers")
@export var enemy_marker_color: Color = Color(0.93, 0.1, 0.12)
@export var boss_marker_scale: float = 2.0
@export var health_marker_color: Color = Color(0.1, 0.75, 0.3)
@export var item_marker_color: Color = Color(0.15, 0.45, 1.0)
@export var show_undiscovered_secret_chests: bool = false
## A secret chest counts as discovered once Space Nomad has been this close to it (or it was opened).
@export var secret_chest_discover_m: float = 3.5
@export var marker_size: float = 8.0
@export var enemy_pulse_near_player: bool = true
@export var enemy_pulse_range_m: float = 10.0
@export var show_exit_marker: bool = true
@export var show_legend: bool = false
@export_group("Cars")
## true: returning to a car in the same run shows what was explored before. The hub forgets everything.
@export var keep_map_when_returning: bool = true
@export var map_disabled_scenes: PackedStringArray = ["hub", "main", "character_select", "hub_starting_station"]
## car scene name -> Rect2(x, y, w, h) in projected map units (top-down: x, z). Empty = measured from the geometry.
@export var map_bounds_overrides: Dictionary = {}
## car scene name -> settings merged over default_car_config: proj ("xz" top-down, "zy"/"xy" side views),
## multi_floor, floor_height, include_meshes, disabled, reveal_radius_m.
@export var map_car_config: Dictionary = {}
## Built-in per-car settings (kept separate so map_car_config can be edited freely).
@export var default_car_config: Dictionary = {
	"mario_car_1": {"proj": "zy"}, # Warp Pipe side-scroller: course along z, height y
	"backrooms_car_1": {"include_meshes": true}, # maze walls are partly mesh-only
	"gravity_car_1": {"multi_floor": true, "floor_height": 5.0}, # deck + catwalk gallery
}
@export_group("Enemy and pickup recognition")
## "blade_target" members that are not enemies.
@export var non_enemy_scripts: PackedStringArray = ["asylum_bolt.gd", "conductor_valve.gd", "gravity_anchor.gd", "hivemind_barrel.gd",
	"jungle_spore.gd", "techno_angler_lure.gd", "weapon_archetype_projectile.gd", "tutorial_target.gd"]
## Enemy scripts that count as bosses (any script ending in _boss.gd and the Relics boss scripts count too).
@export var extra_boss_scripts: PackedStringArray = ["forest_monster.gd"]
## Pickup script file -> marker kind ("health", "item", "chest", "secret_chest"). Other scripts with "pickup" in the name count as items.
@export var pickup_script_kinds: Dictionary = {
	"potion_pickup.gd": "health",
	"data_chip_pickup.gd": "item",
	"item_pickup.gd": "item",
	"chainsaw_fuel_pickup.gd": "item",
	"relic_pickup.gd": "item",
	"hidden_chest.gd": "secret_chest",
}

var _scene: Node
var _state: State
var _player: Node3D
var _layer: Dictionary = {}
var _view: View
var _open: bool = false
var _entered_msec: int = 0
var _scan_wait: float = 0.0
var _find_player_left: float = 0.0
var _saved: Dictionary = {}
var _reveal_acc: float = 0.0
var _marker_acc: float = 0.0
var _geo_acc: float = 0.0
var _pickups: Dictionary = {} # instance id -> {node, kind}
var _late_shapes: Array = [] # [{node, at_msec}]
var _discovered_chests: Dictionary = {}
var _script_kind_cache: Dictionary = {}
var _boss_files: Dictionary = {}
var _angle: float = 0.0
var _exit_node: Node3D
var _key_code: int = KEY_M
var _hooked: bool = false
var _player_was_dead: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # so the map can close itself when map_pauses_game is on; _paused_by_others() guards the rest
	process_priority = 95
	_register_action()
	_view = View.new()
	_view.build(self)
	add_child(_view)
	var rel := get_node_or_null("/root/Relics")
	if rel != null and rel.get("boss_script_sets") is Dictionary:
		for k in (rel.get("boss_script_sets") as Dictionary).keys():
			_boss_files[str(k)] = true

func _register_action() -> void:
	_key_code = OS.find_keycode_from_string(map_key.strip_edges())
	if _key_code == KEY_NONE:
		_key_code = KEY_M
	if not InputMap.has_action("car_map"):
		InputMap.add_action("car_map")
		var ev := InputEventKey.new()
		ev.physical_keycode = _key_code as Key
		InputMap.action_add_event("car_map", ev)

# ------------------------------------------------------------------ input (only the map key and Esc)

## The pause menu (or any other pause) holds the map's keys and updates; only the map's own pause (map_pauses_game) lets them through.
func _paused_by_others() -> bool:
	return get_tree().paused and not (map_pauses_game and _open)

func _input(event: InputEvent) -> void:
	if not car_map_enabled or not (event is InputEventKey) or _paused_by_others():
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo:
		return
	if _open and (k.keycode == KEY_ESCAPE or k.physical_keycode == KEY_ESCAPE):
		_set_open(false)
		get_viewport().set_input_as_handled()
		return
	if k.keycode == _key_code or k.physical_keycode == _key_code:
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit or focus is TextEdit:
			return # typing in a text field
		if _open:
			_set_open(false)
			get_viewport().set_input_as_handled()
		elif _can_open():
			_set_open(true)
			get_viewport().set_input_as_handled()

func _can_open() -> bool:
	return _state != null and _state.ready and _player != null and is_instance_valid(_player) and not _blocked()

## Boss intro cutscenes, the inventory, death screen: the map stays shut until Space Nomad has control again.
func _blocked() -> bool:
	if _player == null or not is_instance_valid(_player):
		return true
	var ce = _player.get("controls_enabled")
	if ce != null and not bool(ce):
		return true
	var inv = _player.get("inventory_open")
	if inv != null and bool(inv):
		return true
	return PlayerHealth.is_dead

func _set_open(open: bool) -> void:
	if open == _open:
		return
	_open = open
	if open:
		_push_layer_to_view()
		_collect_markers()
		_update_view_frame(0.0)
		_view.open_view()
		if map_pauses_game:
			get_tree().paused = true
	else:
		_view.close_view()
		if map_pauses_game:
			get_tree().paused = false

# ------------------------------------------------------------------ scene handling

func _process(delta: float) -> void:
	if not car_map_enabled:
		if _open:
			_set_open(false)
		return
	if _paused_by_others():
		return
	var scene := get_tree().current_scene
	if scene != _scene:
		_enter_scene(scene)
	if _scene == null:
		return
	if _player == null or not is_instance_valid(_player):
		if _find_player_left > 0.0:
			_find_player_left -= delta
			_player = _scene.find_child("Player", true, false) as Node3D
			if _player != null:
				_begin_state()
		return
	if _state == null:
		return
	if _open and _blocked():
		_set_open(false)
	_late_shape_tick()
	if not _state.ready:
		_scan_wait -= delta
		if _scan_wait <= 0.0:
			var grounded := true
			if _player is CharacterBody3D:
				grounded = (_player as CharacterBody3D).is_on_floor()
			if grounded or _scan_wait < -3.0:
				_do_scan()
		return
	_track_floor()
	if not _layer.is_empty() and not bool(_layer["done"]):
		_state.raster(_layer, int(raster_budget_ms * 1000.0))
	_reveal_acc += delta
	var rev_step := 1.0 / maxf(map_reveal_update_hz, 0.5)
	if _reveal_acc >= rev_step:
		_reveal_acc = 0.0
		_reveal_tick()
	_geo_acc += delta
	if _geo_acc >= 0.25:
		_geo_acc = 0.0
		if not _layer.is_empty():
			_state.flush_textures(_layer, true)
	if _open:
		_marker_acc += delta
		if _marker_acc >= 1.0 / maxf(map_marker_update_hz, 1.0):
			_marker_acc = 0.0
			_collect_markers()
		_update_view_frame(delta)

func _enter_scene(scene: Node) -> void:
	# leaving the old car
	if _open:
		_view.close_view(true)
		_open = false
		if map_pauses_game:
			get_tree().paused = false
	if _state != null and keep_map_when_returning and _state.ready:
		_saved[_state.scene_key] = _state
	_unhook()
	_scene = scene
	_state = null
	_player = null
	_layer = {}
	_pickups.clear()
	_late_shapes.clear()
	_discovered_chests.clear()
	_exit_node = null
	_find_player_left = 0.0
	if scene == null or not (scene is Node3D):
		return
	var key := scene.scene_file_path.get_file().get_basename()
	if key == "":
		return
	if key == "hub" or key == "main":
		_saved.clear() # a new run starts from a clean slate
	if map_disabled_scenes.has(key):
		return
	var cfg := _car_config(key)
	if bool(cfg.get("disabled", false)):
		return
	_player = scene.find_child("Player", true, false) as Node3D
	if _player == null:
		_find_player_left = 4.0 # some cars add Space Nomad a moment later
		return
	_begin_state()

func _begin_state() -> void:
	var key := _scene.scene_file_path.get_file().get_basename()
	var cfg := _car_config(key)
	_hook()
	_scan_pickups()
	_exit_node = _find_exit()
	if keep_map_when_returning and _saved.has(key):
		_state = _saved[key]
		_state.car_name = _car_name(key)
		_enter_layer(true)
		return
	_state = State.new()
	_state.scene_key = key
	_state.car_name = _car_name(key)
	_state.proj = str(cfg.get("proj", "xz"))
	_state.side_view = _state.proj != "xz"
	_state.multi_floor = bool(cfg.get("multi_floor", false))
	_state.floor_height = float(cfg.get("floor_height", 4.0))
	_state.geo_resolution = geo_resolution
	_state.mask_resolution = mask_resolution
	_state.padding_m = map_padding_m
	_state.reveal_radius_m = float(cfg.get("reveal_radius_m", reveal_radius_m))
	_state.reveal_softness = reveal_softness
	_scan_wait = scan_delay
	_state.grounded_y = _player.global_position.y

func _do_scan() -> void:
	var key := _state.scene_key
	var cfg := _car_config(key)
	var ov := Rect2()
	if map_bounds_overrides.has(key) and map_bounds_overrides[key] is Rect2:
		ov = map_bounds_overrides[key]
	_state.grounded_y = _player.global_position.y
	_state.scan(_scene, _player, ov, bool(cfg.get("include_meshes", false)))
	_enter_layer(true)

func _car_config(key: String) -> Dictionary:
	var c: Dictionary = {}
	if default_car_config.has(key):
		c.merge(default_car_config[key], true)
	if map_car_config.has(key):
		c.merge(map_car_config[key], true)
	return c

func _car_name(key: String) -> String:
	var el := get_node_or_null("/root/Elements")
	var nm := ""
	if el != null:
		var names = el.get("car_names")
		if names is Dictionary and (names as Dictionary).has(key):
			nm = str(names[key])
		elif el.has_method("_derive_name"):
			nm = str(el.call("_derive_name", key))
	nm = nm.strip_edges()
	if nm.to_upper().begins_with("ENTERING:"):
		nm = nm.substr(9).strip_edges()
	if nm == "":
		nm = key.replace("_1", "").replace("_", " ").to_upper()
	return nm

func _find_exit() -> Node3D:
	var e = _scene.get("exit_trigger")
	if e is Node3D:
		return e
	return null

# ------------------------------------------------------------------ floors / reveal

func _track_floor() -> void:
	var on_floor := true
	if _player is CharacterBody3D:
		on_floor = (_player as CharacterBody3D).is_on_floor()
	if on_floor:
		_state.grounded_y = _player.global_position.y
	var id := _state.layer_id_for(_state.grounded_y)
	if _layer.is_empty() or int(_layer["id"]) != id:
		_enter_layer(false)

func _enter_layer(force_view: bool) -> void:
	var id := _state.layer_id_for(_state.grounded_y)
	_layer = _state.ensure_layer(id, _state.grounded_y)
	if _open or force_view:
		_push_layer_to_view()

func _reveal_tick() -> void:
	if _layer.is_empty():
		return
	_state.stamp(_layer, _player.global_position)
	_state.flush_textures(_layer, false)

func _fallback_blobs() -> bool:
	return not _layer.is_empty() and bool(_layer["done"]) and not bool(_layer["painted"])

func _push_layer_to_view() -> void:
	if _state == null or _layer.is_empty():
		return
	_view.title_text = _state.car_name
	_view.set_map(_layer, _state, _state.bounds.size.x / maxf(_state.bounds.size.y, 0.001), _fallback_blobs())

# ------------------------------------------------------------------ markers

func _collect_markers() -> void:
	var out: Array = []
	if _state == null or _layer.is_empty():
		_view.markers = out
		return
	var ppos := _player.global_position
	var floor_half := _state.floor_height * 0.62
	var ref_y: float = _layer["ref_y"]
	# enemies and bosses
	for n in get_tree().get_nodes_in_group("blade_target"):
		var e := n as Node3D
		if e == null or not e.is_inside_tree() or not e.is_visible_in_tree():
			continue
		var file := _script_file(e)
		if non_enemy_scripts.has(file):
			continue
		var alive = e.get("alive")
		if alive != null and not bool(alive):
			continue
		var hp = e.get("hp")
		if hp != null and float(hp) <= 0.0:
			continue
		var gp := e.global_position
		if _state.multi_floor and absf(gp.y - ref_y) > floor_half:
			continue
		var uv := _state.to_uv(gp)
		if _state.explored_at(_layer, uv) < 0.4:
			continue
		var boss := file.ends_with("_boss.gd") or extra_boss_scripts.has(file) or _boss_files.has(file)
		out.append({"uv": uv, "kind": "boss" if boss else "enemy", "near": gp.distance_to(ppos) < enemy_pulse_range_m})
	# pickups and chests
	var gone: Array = []
	for id in _pickups:
		var rec: Dictionary = _pickups[id]
		var p := rec["node"] as Node3D
		if p == null or not is_instance_valid(p) or not p.is_inside_tree():
			gone.append(id)
			continue
		var kind: String = rec["kind"]
		if kind == "secret_chest" or kind == "chest":
			if kind == "secret_chest" and not show_undiscovered_secret_chests:
				if not _discovered_chests.has(id):
					var op = p.get("opened")
					if (op != null and bool(op)) or p.global_position.distance_to(ppos) <= secret_chest_discover_m:
						_discovered_chests[id] = true
					else:
						continue
			kind = "item"
		if not p.visible:
			continue
		var gp2 := p.global_position
		if _state.multi_floor and absf(gp2.y - ref_y) > floor_half:
			continue
		var uv2 := _state.to_uv(gp2)
		if _state.explored_at(_layer, uv2) < 0.4:
			continue
		out.append({"uv": uv2, "kind": kind})
	for id in gone:
		_pickups.erase(id)
	if show_exit_marker and _exit_node != null and is_instance_valid(_exit_node):
		var xuv := _state.to_uv(_exit_node.global_position)
		if _state.explored_at(_layer, xuv) >= 0.4:
			out.append({"uv": xuv, "kind": "exit"})
	_view.markers = out

func _script_file(n: Node) -> String:
	var s := n.get_script() as Script
	if s == null:
		return ""
	return s.resource_path.get_file()

func _kind_for_script(s: Script) -> String:
	var id := s.get_instance_id()
	if _script_kind_cache.has(id):
		return _script_kind_cache[id]
	var file := s.resource_path.get_file()
	var kind := ""
	if pickup_script_kinds.has(file):
		kind = str(pickup_script_kinds[file])
	elif file.contains("pickup"):
		kind = "health" if (file.contains("potion") or file.contains("stim") or file.contains("heal")) else "item"
	elif file.contains("chest"):
		kind = "chest"
	_script_kind_cache[id] = kind
	return kind

func _on_node_added(n: Node) -> void:
	if n is CollisionShape3D:
		_late_shapes.append({"node": n, "at": Time.get_ticks_msec() + 300})
		return
	if not (n is Node3D):
		return
	var s := n.get_script() as Script
	if s == null:
		return
	var kind := _kind_for_script(s)
	if kind != "":
		_pickups[n.get_instance_id()] = {"node": n, "kind": kind}

func _scan_pickups() -> void:
	for n in _scene.find_children("*", "Node3D", true, false):
		var s := n.get_script() as Script
		if s == null:
			continue
		var kind := _kind_for_script(s)
		if kind != "":
			_pickups[n.get_instance_id()] = {"node": n, "kind": kind}

## Static shapes that a car adds after the first scan are added to the map's geometry (inside its bounds).
func _late_shape_tick() -> void:
	if _late_shapes.is_empty() or _state == null or not _state.ready:
		return
	var now := Time.get_ticks_msec()
	var keep: Array = []
	for rec in _late_shapes:
		var n = rec["node"]
		if not is_instance_valid(n):
			continue
		if now < int(rec["at"]):
			keep.append(rec)
			continue
		_state.add_shape_node(n as CollisionShape3D)
	_late_shapes = keep
	for lid in _state.layers:
		var l: Dictionary = _state.layers[lid]
		if l["cursor"] < _state.entries.size():
			l["done"] = false

func _hook() -> void:
	if not _hooked:
		get_tree().node_added.connect(_on_node_added)
		_hooked = true

func _unhook() -> void:
	if _hooked:
		if get_tree().node_added.is_connected(_on_node_added):
			get_tree().node_added.disconnect(_on_node_added)
		_hooked = false

# ------------------------------------------------------------------ view frame (every frame while open)

func _update_view_frame(delta: float) -> void:
	if _state == null or _layer.is_empty():
		return
	var uv := _state.to_uv(_player.global_position)
	_view.player_uv = uv
	# facing from the player's model (+Z is forward), projected onto the map plane
	var dir3 := Vector3.ZERO
	var vis = _player.get("visual")
	if vis is Node3D:
		dir3 = (vis as Node3D).global_transform.basis.z
	elif _player is CharacterBody3D:
		dir3 = (_player as CharacterBody3D).velocity
	var d2 := _state.project(dir3)
	if d2.length() > 0.05:
		var target := atan2(d2.x, -d2.y)
		_angle = target if delta <= 0.0 else lerp_angle(_angle, target, 1.0 - exp(-18.0 * delta))
	_view.player_angle = _angle
	# region shown (zoom / follow)
	var z := maxf(map_zoom, 0.25)
	var size := Vector2.ONE / z
	var center := Vector2(0.5, 0.5)
	if map_follow_player:
		center = uv
	var pos := center - size * 0.5
	if size.x < 1.0:
		pos.x = clampf(pos.x, 0.0, 1.0 - size.x)
	if size.y < 1.0:
		pos.y = clampf(pos.y, 0.0, 1.0 - size.y)
	_view.set_region(pos, size)
	if _view.mat != null:
		_view.mat.set_shader_parameter("fallback_blobs", _fallback_blobs())
	_view.frame_update(delta)
	if _view.is_open and not _layer.is_empty():
		_state.flush_textures(_layer, true)
