extends Node
## The blood of a Ritual Room sacrifice, worn for the rest of the run.
##
## One of these lives under the scene tree's root from the first sacrifice on (ritual_car_1.gd calls ensure()), so it
## survives every car change. It finds Space Nomad in whatever scene is running and lays the Ritual Room's own blood
## overlay (blood_spatter.gdshader) over the body and the worn gear again, on top of the rim-light overlay the player
## script puts there. When the run ends RitualBlessing.reset() clears blood_on_player; the stain is then taken off
## and this node frees itself.

const Blessing := preload("res://scripts/ritual_blessing.gd")
const SHADER := "res://assets/ritual_car/shaders/blood_spatter.gdshader"
const NODE_NAME := "RitualBloodStain"

## Seconds between looks for a new player model or newly worn gear.
static var scan_interval: float = 0.4
## Seconds the stain takes to reach a new amount (a second sacrifice). In a new car it is there from the first frame.
static var settle_time: float = 1.2
## Blood on the weapon in hand as well (false = body and worn gear only).
static var stain_held_weapon: bool = false
## Colours and look of the worn blood (see blood_spatter.gdshader).
static var blood_color: Color = Color(0.4, 0.012, 0.02)
static var blood_dark_color: Color = Color(0.13, 0.0, 0.008)
static var self_light: float = 0.22
static var pattern_scale: float = 1.0
## Worn gear is made of small pieces: its pattern is finer, and the overlay sits a hair off the surface (m).
static var gear_pattern_scale: float = 3.5
static var gear_push: float = 0.0015

var _skin_mat: ShaderMaterial
var _rigid_mat: ShaderMaterial
var _amount: float = 0.0
var _scan_in: float = 0.0
var _visual_id: int = 0
## [mesh instance id, material] for every mesh the stain was laid on.
var _worn: Array = []

## Makes sure the stain node exists (call after a sacrifice). Safe to call again.
static func ensure(tree: SceneTree) -> void:
	if tree == null or tree.root == null or tree.root.has_node(NODE_NAME):
		return
	var n := Node.new()
	n.set_script(load("res://scripts/ritual_blood_stain.gd"))
	n.name = NODE_NAME
	tree.root.add_child.call_deferred(n)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var sh := load(SHADER) as Shader
	_skin_mat = ShaderMaterial.new()
	_skin_mat.shader = sh
	_skin_mat.set_shader_parameter("uv_space", 1.0)
	_rigid_mat = ShaderMaterial.new()
	_rigid_mat.shader = sh
	_rigid_mat.set_shader_parameter("uv_space", 0.0)
	for m: ShaderMaterial in [_skin_mat, _rigid_mat]:
		m.set_shader_parameter("blood_col", Vector3(blood_color.r, blood_color.g, blood_color.b))
		m.set_shader_parameter("blood_dark", Vector3(blood_dark_color.r, blood_dark_color.g, blood_dark_color.b))
		m.set_shader_parameter("self_light", self_light)
		m.set_shader_parameter("pattern_scale", pattern_scale)
	_rigid_mat.set_shader_parameter("pattern_scale", gear_pattern_scale)
	_rigid_mat.set_shader_parameter("push", gear_push)
	_set_amount(0.0)

func _process(delta: float) -> void:
	var want := clampf(Blessing.blood_on_player, 0.0, 1.0)
	if want <= 0.0:
		_take_off()
		queue_free()
		return
	if not is_equal_approx(_amount, want):
		_set_amount(move_toward(_amount, want, delta / maxf(settle_time, 0.01)))
	_scan_in -= delta
	if _scan_in > 0.0:
		return
	_scan_in = scan_interval
	var visual := _player_visual()
	if visual == null:
		return
	if visual.get_instance_id() != _visual_id:
		# a new car, a new Space Nomad: the blood is on from the start
		_visual_id = visual.get_instance_id()
		_worn.clear()
		_set_amount(want)
	_lay_on(visual)

func _set_amount(v: float) -> void:
	_amount = v
	_skin_mat.set_shader_parameter("amount", v)
	_rigid_mat.set_shader_parameter("amount", v)

func _player_visual() -> Node3D:
	var scene := get_tree().current_scene
	if scene == null:
		return null
	var player := scene.get_node_or_null("Player")
	if player == null:
		return null
	return player.get("visual") as Node3D

func _lay_on(visual: Node3D) -> void:
	var player := visual.get_parent()
	var held: Node = null
	if not stain_held_weapon and player != null:
		held = player.get("weapon_grip_mount") as Node
	for n in visual.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() == 0 or not mi.is_visible_in_tree():
			continue
		if held != null and (mi == held or held.is_ancestor_of(mi)):
			continue
		var m := _material_for(mi)
		if m == null or _wears(mi):
			continue
		var over := mi.material_overlay
		if over == null:
			mi.material_overlay = m
		else:
			# the player's own rim-light overlay (or a passing effect) stays; the blood is drawn after it
			var last := over
			var steps := 0
			while last.next_pass != null and steps < 8:
				last = last.next_pass
				steps += 1
			if last.next_pass != null:
				continue
			last.next_pass = m
		_worn.append([mi.get_instance_id(), m])

## The body takes the pattern from its UVs (it must not swim as the skin bends); worn gear on a bone takes it from its
## own space. Anything else under the model (effects, floating pieces) is left clean.
func _material_for(mi: MeshInstance3D) -> ShaderMaterial:
	if mi.skin != null:
		var am := mi.mesh as ArrayMesh
		if am == null or (am.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV) == 0:
			return null
		return _skin_mat
	var p := mi.get_parent()
	while p != null and not (p is Skeleton3D):
		if p is BoneAttachment3D:
			return _rigid_mat
		p = p.get_parent()
	return null

func _wears(mi: MeshInstance3D) -> bool:
	var m := mi.material_overlay
	var steps := 0
	while m != null and steps < 10:
		if m == _skin_mat or m == _rigid_mat:
			return true
		m = m.next_pass
		steps += 1
	return false

func _take_off() -> void:
	for e in _worn:
		var mi := instance_from_id(e[0]) as MeshInstance3D
		if mi == null:
			continue
		var mine: Material = e[1]
		if mi.material_overlay == mine:
			mi.material_overlay = null
			continue
		var m := mi.material_overlay
		var steps := 0
		while m != null and steps < 10:
			if m.next_pass == mine:
				m.next_pass = null
				break
			m = m.next_pass
			steps += 1
	_worn.clear()
