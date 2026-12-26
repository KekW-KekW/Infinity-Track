extends Node
## relic_visual_attachments: shows the totems Space Nomad owns on the character.
##   - A totem that can be worn is mounted on a body socket (worn_socket_map): crowns and lenses on the helmet, bracers and
##     bucklers on the forearms, cores on the chest, packs on the back, charms at the hips, greaves and soles on the legs...
##     Each socket holds one totem. A socket follows its bone; when the rig has no bone of that name the closest bone is
##     used, and with no skeleton at all the body sockets are placed as offsets from the character's root.
##   - Every other totem (and any wearable whose sockets are all taken) is a tiny 3D model that floats, bobs and orbits
##     around Space Nomad. The floaters share rings evenly, so they never bunch up; past floating_ring_capacity a second,
##     wider and higher ring opens that turns the other way.
##   - A totem without a model of its own gets an auto-generated mini core tinted to it (auto_generate_fallback_3d_relics).
## The list of owned totems is read from the totem manager every frame, so a totem appears the moment it enters the Totems
## Slot, is put back on in the next car, and is gone on death or when a new run starts. Visuals only: no totem behaviour,
## drop rule or other script is changed. The models themselves are in relic_visual_models.gd.
##
## Added as a child of the "Relics" autoload (relics_live.gd). Change the values below to tune it.

const RelicDefs := preload("res://scripts/relics_poc/relic_defs.gd")
const ModelsScript := preload("res://scripts/relics_poc/relic_visual_models.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")

@export_group("Totem Visual Attachments")
## Master switch. false = no totem is shown on or around the character.
@export var relic_visual_attachments: bool = true
## true: a totem that can be worn is mounted on the body when one of its sockets is free. false: every totem floats.
@export var prefer_worn_attachment: bool = true
## true: a totem that has no model of its own floats as an auto-generated mini core in its colour. false: it is not shown.
@export var auto_generate_fallback_3d_relics: bool = true
## Size of worn totems (1 = as modelled for Space Nomad).
@export var worn_relic_scale: float = 1.0
## Take every totem visual off as soon as Space Nomad dies (the totems themselves are cleared when the hub loads).
@export var clear_on_death: bool = true
## Seconds a totem takes to pop in.
@export var appear_seconds: float = 0.35

@export_group("Floating Totems")
## Size of the floating minis (1 = the size they would have when worn).
@export var floating_relic_scale: float = 0.85
## Distance of the first ring of floaters from Space Nomad, in metres.
@export var floating_orbit_radius: float = 0.85
## Height of the first ring above Space Nomad's feet, in metres.
@export var floating_orbit_height: float = 1.2
## How fast the ring turns, in radians per second.
@export var floating_orbit_speed: float = 0.7
## Bobs per second (radians per second of the bob wave).
@export var floating_bob_speed: float = 2.0
## How far each floater bobs up and down, in metres.
@export var floating_bob_height: float = 0.07
## How fast each floater turns on the spot, in radians per second.
@export var floating_spin_speed: float = 0.9
## Floaters per ring. More than this opens another ring.
@export var floating_ring_capacity: int = 8
## How much wider each further ring is, in metres.
@export var floating_ring_spacing: float = 0.32
## How much higher each further ring is, in metres.
@export var floating_ring_rise: float = 0.3
## How tightly the rings follow Space Nomad (higher = stiffer; they trail a little behind a sprint).
@export var floating_follow_speed: float = 12.0
## Brightness of the soft glow behind each floater (0 = none).
@export var floating_halo_strength: float = 0.4

@export_group("Worn Sockets")
## Socket name -> where it is on Space Nomad. "bone" is matched by name (the mixamorig prefix is ignored); "pos" is the
## socket's place on the model in its rest (T) pose, in rig units (X = Space Nomad's left, Y = up, Z = forward, the model
## is about 0.985 tall); "fwd" is the direction the mounted totem faces and "up" its top. "radius" is the limb radius for
## sockets a totem wraps around ("wrap": true, pos on the limb's axis) and the seat radius of the helmet crown.
@export var worn_socket_map: Dictionary = {
	"head_top": {"bone": "Head", "pos": Vector3(0.0, 0.955, -0.008), "fwd": Vector3(0, 0, 1), "up": Vector3(0, 1, 0), "radius": 0.088},
	"head_crest": {"bone": "Head", "pos": Vector3(0.0, 0.983, -0.008), "fwd": Vector3(0, 0, 1), "up": Vector3(0, 1, 0)},
	"brow": {"bone": "Head", "pos": Vector3(0.0, 0.955, 0.07), "fwd": Vector3(0, 0.55, 0.83), "up": Vector3(0, 1, 0)},
	"visor_l": {"bone": "Head", "pos": Vector3(0.055, 0.905, 0.098), "fwd": Vector3(0, 0, 1), "up": Vector3(0, 1, 0)},
	"visor_r": {"bone": "Head", "pos": Vector3(-0.055, 0.905, 0.098), "fwd": Vector3(0, 0, 1), "up": Vector3(0, 1, 0)},
	"head_l": {"bone": "Head", "pos": Vector3(0.149, 0.9, -0.005), "fwd": Vector3(1, 0, 0), "up": Vector3(0, 1, 0)},
	"head_r": {"bone": "Head", "pos": Vector3(-0.149, 0.9, -0.005), "fwd": Vector3(-1, 0, 0), "up": Vector3(0, 1, 0)},
	"head_back": {"bone": "Head", "pos": Vector3(0.0, 0.91, -0.12), "fwd": Vector3(0, 0, -1), "up": Vector3(0, 1, 0)},
	"collar": {"bone": "Spine2", "pos": Vector3(0.0, 0.775, 0.095), "fwd": Vector3(0, 0, 1), "up": Vector3(0, 1, 0)},
	"chest": {"bone": "Spine2", "pos": Vector3(0.0, 0.7, 0.1), "fwd": Vector3(0, 0, 1), "up": Vector3(0, 1, 0)},
	"back": {"bone": "Spine2", "pos": Vector3(0.0, 0.71, -0.136), "fwd": Vector3(0, 0, -1), "up": Vector3(0, 1, 0)},
	"back_l": {"bone": "Spine2", "pos": Vector3(0.065, 0.7, -0.125), "fwd": Vector3(0, 0, -1), "up": Vector3(0, 1, 0)},
	"back_r": {"bone": "Spine2", "pos": Vector3(-0.065, 0.7, -0.125), "fwd": Vector3(0, 0, -1), "up": Vector3(0, 1, 0)},
	"back_low": {"bone": "Spine", "pos": Vector3(0.0, 0.57, -0.1), "fwd": Vector3(0, 0, -1), "up": Vector3(0, 1, 0)},
	"shoulder_l": {"bone": "LeftArm", "pos": Vector3(0.185, 0.835, -0.02), "fwd": Vector3(0, 0, 1), "up": Vector3(0, 1, 0)},
	"shoulder_r": {"bone": "RightArm", "pos": Vector3(-0.185, 0.835, -0.02), "fwd": Vector3(0, 0, 1), "up": Vector3(0, 1, 0)},
	"arm_l": {"bone": "LeftArm", "pos": Vector3(0.19, 0.75, 0.076), "fwd": Vector3(0, 0, 1), "up": Vector3(-1, 0, 0)},
	"arm_r": {"bone": "RightArm", "pos": Vector3(-0.19, 0.75, 0.076), "fwd": Vector3(0, 0, 1), "up": Vector3(1, 0, 0)},
	"forearm_l": {"bone": "LeftForeArm", "pos": Vector3(0.35, 0.768, -0.012), "fwd": Vector3(0, 1, 0), "up": Vector3(-1, 0, 0), "radius": 0.047, "wrap": true},
	"forearm_r": {"bone": "RightForeArm", "pos": Vector3(-0.35, 0.768, -0.012), "fwd": Vector3(0, 1, 0), "up": Vector3(1, 0, 0), "radius": 0.047, "wrap": true},
	"hand_l": {"bone": "LeftHand", "pos": Vector3(0.456, 0.803, -0.027), "fwd": Vector3(0, 1, 0), "up": Vector3(-1, 0, 0)},
	"hand_r": {"bone": "RightHand", "pos": Vector3(-0.456, 0.803, -0.027), "fwd": Vector3(0, 1, 0), "up": Vector3(1, 0, 0)},
	"belt_front": {"bone": "Hips", "pos": Vector3(0.0, 0.505, 0.09), "fwd": Vector3(0, 0, 1), "up": Vector3(0, 1, 0)},
	"belt_back": {"bone": "Hips", "pos": Vector3(0.0, 0.5, -0.092), "fwd": Vector3(0, 0, -1), "up": Vector3(0, 1, 0)},
	"hip_l": {"bone": "Hips", "pos": Vector3(0.13, 0.5, -0.005), "fwd": Vector3(1, 0, 0), "up": Vector3(0, 1, 0)},
	"hip_r": {"bone": "Hips", "pos": Vector3(-0.13, 0.5, -0.005), "fwd": Vector3(-1, 0, 0), "up": Vector3(0, 1, 0)},
	"thigh_l": {"bone": "LeftUpLeg", "pos": Vector3(0.15, 0.39, -0.005), "fwd": Vector3(1, 0, 0), "up": Vector3(0, 1, 0)},
	"thigh_r": {"bone": "RightUpLeg", "pos": Vector3(-0.15, 0.39, -0.005), "fwd": Vector3(-1, 0, 0), "up": Vector3(0, 1, 0)},
	"shin_l": {"bone": "LeftLeg", "pos": Vector3(0.1, 0.2, 0.002), "fwd": Vector3(0, 0, 1), "up": Vector3(0, 1, 0), "radius": 0.06, "wrap": true},
	"shin_r": {"bone": "RightLeg", "pos": Vector3(-0.1, 0.2, 0.002), "fwd": Vector3(0, 0, 1), "up": Vector3(0, 1, 0), "radius": 0.06, "wrap": true},
	"heel_l": {"bone": "LeftFoot", "pos": Vector3(0.12, 0.06, -0.036), "fwd": Vector3(0, 0, -1), "up": Vector3(0, 1, 0)},
	"heel_r": {"bone": "RightFoot", "pos": Vector3(-0.12, 0.06, -0.036), "fwd": Vector3(0, 0, -1), "up": Vector3(0, 1, 0)},
	"foot_l": {"bone": "LeftFoot", "pos": Vector3(0.12, 0.0, 0.0425), "fwd": Vector3(0, 0, 1), "up": Vector3(0, 1, 0)},
	"foot_r": {"bone": "RightFoot", "pos": Vector3(-0.12, 0.0, 0.0425), "fwd": Vector3(0, 0, 1), "up": Vector3(0, 1, 0)},
}
## Totem id -> socket name, to move one totem ("float" = always floating, "a+b" = worn on two sockets at once).
## Totems not listed here use the socket list of relic_visual_models.gd MODELS.
@export var relic_socket_overrides: Dictionary = {}
## Totem id -> res:// path of a dedicated model scene, shown instead of the code-built model.
@export var relic_mesh_overrides: Dictionary = {}
## Scale of Space Nomad's model in the cars (SpacemanModel is 1.8x). Sizes the floaters, and places body sockets when
## the character has no skeleton.
@export var rig_model_scale: float = 1.8
## Rest height of Space Nomad's head bone, in rig units. A rig whose head is more than rig_height_tolerance away from
## this is not Space Nomad's: the sockets would not fit it, so all totems float around it instead.
@export var rig_head_height: float = 0.835
@export_range(0.0, 1.0, 0.01) var rig_height_tolerance: float = 0.2

## Set by a scene that keeps its own totem manager (any node with all_owned() and a `player`); otherwise the "Relics"
## autoload's manager, or the current scene's `relics` node (the Totem Lab), is used.
var manager_override: Node

var _models: RefCounted = ModelsScript.new()
var _player: Node3D
var _visual: Node3D
var _skel: Skeleton3D
var _rig_ok: bool = false
var _float_root: Node3D
var _shown: Dictionary = {} # totem id -> {"nodes": Array[Node3D], "sockets": PackedStringArray}
var _socket_owner: Dictionary = {} # socket name -> totem id
var _bone_nodes: Dictionary = {} # bone index -> BoneAttachment3D
var _floaters: Array[Dictionary] = []
var _moving: Array[Node3D] = [] # model parts that spin (meta tv_spin) or sway (meta tv_sway)
var _sig: String = ""
var _cfg: String = ""
var _t: float = 0.0
var _orbit: float = 0.0

func _ready() -> void:
	process_priority = 110 # after the totem manager (100): a totem picked up this frame is shown this frame

## Totem ids shown right now -> "worn:<sockets>" or "floating" (for tests and debugging).
func shown_state() -> Dictionary:
	var out: Dictionary = {}
	for id: String in _shown:
		var socks: PackedStringArray = _shown[id]["sockets"]
		out[id] = "floating" if socks.is_empty() else "worn:" + "+".join(socks)
	return out

func _manager() -> Node:
	if manager_override != null and is_instance_valid(manager_override):
		return manager_override
	var live := get_parent()
	if live != null and "manager" in live:
		var m = live.get("manager")
		if m is Node and is_instance_valid(m) and (m as Node).is_inside_tree():
			return m as Node
	var scene := get_tree().current_scene
	if scene != null and "relics" in scene:
		var r = scene.get("relics")
		if r is Node and is_instance_valid(r) and (r as Node).has_method("all_owned"):
			return r as Node
	return null

func _process(delta: float) -> void:
	_t += delta
	var mgr := _manager()
	var player: Node3D = null
	if mgr != null:
		var p = mgr.get("player")
		if p is Node3D and is_instance_valid(p) and (p as Node3D).is_inside_tree():
			player = p as Node3D
	if not is_instance_valid(_player) or player != _player:
		_bind(player)
	var cfg := "%s|%s|%.3f" % [prefer_worn_attachment, auto_generate_fallback_3d_relics, worn_relic_scale]
	if cfg != _cfg: # a setting was changed while playing: build everything again
		_cfg = cfg
		_clear_shown()
	var want: Array[String] = []
	if relic_visual_attachments and _player != null and mgr != null and mgr.get("relics_poc_enabled") != false and not (clear_on_death and PlayerHealth.is_dead):
		for id in (mgr.call("all_owned") as Array):
			want.append(str(id))
	var sig := ",".join(PackedStringArray(want))
	if sig != _sig:
		_sig = sig
		_sync(want)
	_animate(delta)

# ---------------------------------------------------------------- the character

func _bind(player: Node3D) -> void:
	_clear_shown()
	for n: Variant in _bone_nodes.values():
		if is_instance_valid(n):
			(n as Node).queue_free()
	_bone_nodes.clear()
	if is_instance_valid(_float_root):
		_float_root.queue_free()
	_float_root = null
	_player = player
	_visual = null
	_skel = null
	_rig_ok = false
	_sig = ""
	if player == null:
		return
	_visual = player.get_node_or_null("Visual") as Node3D
	var found := (_visual if _visual != null else player).find_children("*", "Skeleton3D", true, false)
	if not found.is_empty():
		_skel = found[0] as Skeleton3D
		var head := _find_bone("Head")
		if head >= 0 and rig_head_height > 0.0:
			_rig_ok = absf(_skel.get_bone_global_rest(head).origin.y / rig_head_height - 1.0) <= rig_height_tolerance
	_float_root = Node3D.new()
	_float_root.name = "TotemFloaters"
	_float_root.top_level = true
	player.add_child(_float_root)
	_float_root.global_transform = Transform3D(player.global_basis.orthonormalized(), player.global_position)

func _bone_key(n: String) -> String:
	return n.to_lower().replace("mixamorig", "").replace(":", "").replace("_", "").replace(".", "")

func _find_bone(bone: String) -> int:
	if _skel == null or bone == "":
		return -1
	var idx := _skel.find_bone(bone)
	if idx >= 0:
		return idx
	var key := _bone_key(bone)
	for b in _skel.get_bone_count():
		if _bone_key(_skel.get_bone_name(b)) == key:
			return b
	return -1

## The bone whose rest position is nearest to a point of the rest-pose model.
func _closest_bone(pos: Vector3) -> int:
	var best := -1
	var best_d := INF
	for b in _skel.get_bone_count():
		var d := _skel.get_bone_global_rest(b).origin.distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = b
	return best

func _bone_node(bone: int) -> BoneAttachment3D:
	var have: Variant = _bone_nodes.get(bone)
	if have != null and is_instance_valid(have):
		return have as BoneAttachment3D
	var att := BoneAttachment3D.new()
	att.name = "TotemBone_%d" % bone
	_skel.add_child(att)
	att.bone_idx = bone
	_bone_nodes[bone] = att
	return att

## Socket frame on the rest-pose model: +Z = the socket's "fwd", +Y = its "up".
func _frame(def: Dictionary) -> Transform3D:
	var z := Vector3(def.get("fwd", Vector3(0, 0, 1))).normalized()
	var up := Vector3(def.get("up", Vector3.UP))
	var x := up.cross(z)
	if x.length_squared() < 0.0001:
		x = Vector3.RIGHT.cross(z) if absf(z.x) < 0.9 else Vector3.UP.cross(z)
	x = x.normalized()
	return Transform3D(Basis(x, z.cross(x), z), Vector3(def.get("pos", Vector3.ZERO)))

## A node that sits in the socket and moves with its bone. null when the socket cannot be placed on this character.
func _socket_node(sock: String) -> Node3D:
	var def: Dictionary = worn_socket_map.get(sock, {})
	if def.is_empty():
		return null
	var frame := _frame(def)
	var holder := Node3D.new()
	holder.name = "TotemSocket_" + sock
	if _skel != null:
		var bone := _find_bone(str(def.get("bone", "")))
		if bone < 0:
			bone = _closest_bone(frame.origin)
		if bone < 0:
			holder.free()
			return null
		_bone_node(bone).add_child(holder)
		holder.transform = _skel.get_bone_global_rest(bone).affine_inverse() * frame
		return holder
	# no skeleton: body sockets become offsets from the character's root; limbs have nothing to follow
	var key := _bone_key(str(def.get("bone", "")))
	if not (key.begins_with("head") or key.begins_with("spine") or key.begins_with("hips") or key.begins_with("neck")):
		holder.free()
		return null
	(_visual if _visual != null else _player).add_child(holder)
	holder.transform = Transform3D(Basis.from_scale(Vector3.ONE * rig_model_scale), Vector3.ZERO) * frame
	return holder

# ---------------------------------------------------------------- which totem goes where

func _sync(want: Array[String]) -> void:
	for id: String in _shown.keys():
		if not want.has(id):
			_remove(id)
	for id in want:
		if not _shown.has(id):
			_show(id)

func _custom_scene(id: String) -> PackedScene:
	var path := str(relic_mesh_overrides.get(id, ""))
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as PackedScene

func _side(sock: String) -> String:
	return "l" if sock.ends_with("_l") else ("r" if sock.ends_with("_r") else "")

## The sockets a totem will be worn on: its first option whose sockets all exist and are free. Empty = it floats.
func _pick_sockets(id: String) -> PackedStringArray:
	var options: Array = _models.call("sockets_of", id)
	if relic_socket_overrides.has(id):
		var o := str(relic_socket_overrides[id])
		options = [] if (o == "" or o == "float") else [o]
	if _skel != null and not _rig_ok:
		return PackedStringArray()
	for opt: Variant in options:
		var socks := str(opt).split("+", false)
		var ok := not socks.is_empty()
		for s in socks:
			if not worn_socket_map.has(s) or _socket_owner.has(s):
				ok = false
		if ok:
			return socks
	return PackedStringArray()

func _model_for(id: String, custom: PackedScene, radius: float) -> Node3D:
	if custom != null:
		var inst := custom.instantiate() as Node3D
		if inst != null:
			return inst
	var col := RelicDefs.color_of(id)
	if bool(_models.call("has_model", id)):
		return _models.call("build", id, col, radius) as Node3D
	return _models.call("build_core", id, col, RelicDefs.is_boss(id)) as Node3D

func _show(id: String) -> void:
	var custom := _custom_scene(id)
	var own_model: bool = custom != null or bool(_models.call("has_model", id))
	var rec := {"nodes": [], "sockets": PackedStringArray()}
	_shown[id] = rec
	if not own_model and not auto_generate_fallback_3d_relics:
		return
	if prefer_worn_attachment and own_model:
		var socks := _pick_sockets(id)
		var holders: Array[Node3D] = []
		for s in socks:
			var h := _socket_node(s)
			if h == null:
				break
			holders.append(h)
		if not socks.is_empty() and holders.size() == socks.size():
			var first: String = socks[0]
			for i in socks.size():
				var def: Dictionary = worn_socket_map[socks[i]]
				var radius := float(def.get("radius", 0.0))
				var model := _model_for(id, custom, radius)
				if bool(def.get("wrap", false)) and (custom != null or not bool(_models.call("is_wrap", id))):
					model.position.z += radius # a flat-backed model on a limb: out to the limb's surface
				var flip := _side(socks[i]) != "" and _side(first) != "" and _side(socks[i]) != _side(first)
				model.scale = Vector3(-1.0 if flip else 1.0, 1.0, 1.0) * worn_relic_scale
				holders[i].add_child(model)
				_pop_in(holders[i])
				_collect_moving(model)
				_socket_owner[socks[i]] = id
				(rec["nodes"] as Array).append(holders[i])
			rec["sockets"] = socks
			return
		for h in holders:
			h.free()
	_add_floater(id, rec, _model_for(id, custom, 0.0))

func _remove(id: String) -> void:
	var rec: Dictionary = _shown.get(id, {})
	_shown.erase(id)
	for n: Variant in rec.get("nodes", []):
		if is_instance_valid(n):
			(n as Node).queue_free()
	for s: String in _socket_owner.keys():
		if _socket_owner[s] == id:
			_socket_owner.erase(s)
	for i in range(_floaters.size() - 1, -1, -1):
		if _floaters[i]["id"] == id:
			_floaters.remove_at(i)

func _clear_shown() -> void:
	for id: String in _shown.keys():
		_remove(id)
	_shown.clear()
	_socket_owner.clear()
	_floaters.clear()
	_moving.clear()
	_sig = ""

func _pop_in(n: Node3D) -> void:
	if appear_seconds <= 0.0:
		return
	var full := n.scale
	n.scale = full * 0.05
	var tw := n.create_tween()
	tw.tween_property(n, "scale", full, appear_seconds).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _collect_moving(root: Node3D) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and (n.has_meta("tv_spin") or n.has_meta("tv_sway")):
			n.set_meta("tv_base", (n as Node3D).rotation)
			_moving.append(n as Node3D)
		stack.append_array(n.get_children())

# ---------------------------------------------------------------- floaters

## Box around every mesh of a model, in the model's own space.
func _bounds(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var n := item[0] as Node
		var xf := item[1] as Transform3D
		var mi := n as MeshInstance3D
		if mi != null and mi.mesh != null:
			var box := xf * mi.mesh.get_aabb()
			out = box if first else out.merge(box)
			first = false
		for c in n.get_children():
			if c is Node3D:
				stack.append([c, xf * (c as Node3D).transform])
	return out

func _add_floater(id: String, rec: Dictionary, model: Node3D) -> void:
	if not is_instance_valid(_float_root):
		model.free()
		return
	var pivot := Node3D.new()
	pivot.name = "Floating_" + id
	var spin := Node3D.new()
	pivot.add_child(spin)
	spin.add_child(model)
	var box := _bounds(model)
	model.position = -box.get_center() # worn models are built from their back face: turn them around their middle
	if floating_halo_strength > 0.0:
		var size := maxf(box.get_longest_axis_size(), 0.06) * 2.6 * rig_model_scale * floating_relic_scale
		pivot.add_child(_models.call("halo_quad", RelicDefs.color_of(id), size, floating_halo_strength) as Node3D)
	_float_root.add_child(pivot)
	_collect_moving(model)
	(rec["nodes"] as Array).append(pivot)
	_floaters.append({"id": id, "pivot": pivot, "spin": spin, "ang": NAN, "rad": 0.0, "born": _t})

func _animate(delta: float) -> void:
	for i in range(_moving.size() - 1, -1, -1):
		var n := _moving[i]
		if not is_instance_valid(n):
			_moving.remove_at(i)
			continue
		if n.has_meta("tv_spin"):
			var sp: Vector3 = n.get_meta("tv_spin")
			if sp.length_squared() > 0.0:
				n.rotate_object_local(sp.normalized(), deg_to_rad(sp.length()) * delta)
		else:
			var sw: Vector3 = n.get_meta("tv_sway") # (axis 0/1/2, degrees, speed)
			var base: Vector3 = n.get_meta("tv_base")
			base[int(sw.x)] += deg_to_rad(sw.y) * sin(_t * sw.z)
			n.rotation = base
	if not is_instance_valid(_float_root) or not is_instance_valid(_player):
		return
	var pos := _float_root.global_position
	var target := _player.global_position
	if pos.distance_squared_to(target) > 16.0 or floating_follow_speed <= 0.0:
		pos = target # teleported (a new car, a warp): no long glide across the room
	else:
		pos = pos.lerp(target, 1.0 - exp(-floating_follow_speed * delta))
	_float_root.global_transform = Transform3D(_player.global_basis.orthonormalized(), pos)
	_float_root.visible = _visual == null or _visual.is_visible_in_tree()
	_orbit = fmod(_orbit + floating_orbit_speed * delta, TAU)
	var count := _floaters.size()
	var per_ring := maxi(floating_ring_capacity, 1)
	var smooth := 1.0 - exp(-6.0 * delta)
	var full_scale := rig_model_scale * floating_relic_scale
	for i in count:
		var f := _floaters[i]
		var ring := i / per_ring
		var in_ring := mini(per_ring, count - ring * per_ring)
		var slot_ang := TAU * float(i % per_ring) / float(in_ring) + 0.7 * float(ring)
		var slot_rad := floating_orbit_radius + floating_ring_spacing * float(ring)
		if is_nan(float(f["ang"])): # new: fly out from Space Nomad to its place
			f["ang"] = slot_ang
			f["rad"] = slot_rad * 0.25
		f["ang"] = lerp_angle(float(f["ang"]), slot_ang, smooth) # the others make room smoothly
		f["rad"] = lerpf(float(f["rad"]), slot_rad, smooth)
		var a := float(f["ang"]) + _orbit * (1.0 if ring % 2 == 0 else -1.0)
		var y := floating_orbit_height + floating_ring_rise * float(ring) + sin(_t * floating_bob_speed + float(i) * 1.7) * floating_bob_height
		var pivot := f["pivot"] as Node3D
		var spin := f["spin"] as Node3D
		pivot.position = Vector3(cos(a) * float(f["rad"]), y, sin(a) * float(f["rad"]))
		spin.rotate_y(floating_spin_speed * delta)
		var grow := 1.0 if appear_seconds <= 0.0 else clampf((_t - float(f["born"])) / appear_seconds, 0.0, 1.0)
		spin.scale = Vector3.ONE * full_scale * (0.05 + 0.95 * smoothstep(0.0, 1.0, grow))
