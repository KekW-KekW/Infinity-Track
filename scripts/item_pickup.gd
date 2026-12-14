extends Node3D
## A dropped armor/weapon item lying in the world: floating billboard icon with a rarity-colored outline
## (Common gray, Uncommon green, Rare red, Epic purple, Legend gold; colors + width are exported on health_hud.gd).
## Walk close and it flies into Space Nomad and lands in the first free inventory cell.
## Spawn:  ItemPickup.spawn(parent_node, world_position, item_dictionary)
## `item` is an inventory dictionary (see shop_manager.gd / item_rarity.gd): needs type, slot/icon_path, rarity.

const ItemRarity := preload("res://scripts/item_rarity.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const ARMOR_ICONS := {
	"head": "res://assets/ui/armor/helmet.png",
	"neck": "res://assets/ui/armor/necklace.png",
	"body": "res://assets/ui/armor/chest.png",
	"wrist": "res://assets/ui/armor/gauntlet.png",
	"foot": "res://assets/ui/armor/boot.png",
}
const SHADER_CODE := """shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_opaque;
uniform sampler2D icon : source_color, filter_linear;
uniform vec4 outline_color : source_color = vec4(1.0);
uniform float outline_px = 6.0;
uniform float pulse = 1.0;
const float INNER = 0.78;
float alpha_at(vec2 uv) {
	vec2 q = (uv - 0.5) / INNER + 0.5;
	if (q.x < 0.0 || q.x > 1.0 || q.y < 0.0 || q.y > 1.0) { return 0.0; }
	return smoothstep(0.25, 0.6, texture(icon, q).a);
}
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec4 c = texture(icon, (UV - 0.5) / INNER + 0.5);
	float inside = alpha_at(UV);
	float w = outline_px / 256.0 * INNER;
	float ring = 0.0;
	for (int i = 0; i < 16; i++) {
		float a = float(i) * 0.3926991;
		vec2 d = vec2(cos(a), sin(a));
		ring = max(ring, alpha_at(UV + d * w));
		ring = max(ring, alpha_at(UV + d * w * 0.5));
	}
	vec3 col = mix(outline_color.rgb * (1.2 + 0.5 * pulse), c.rgb, inside);
	ALBEDO = col;
	ALPHA = max(inside, ring);
}
"""

var item: Dictionary = {}
var magnet_radius: float = 3.0
var burst_velocity: Vector3 = Vector3.ZERO

var _age: float = 0.0
var _collected: bool = false
var _player: Node3D
var _mat: ShaderMaterial
var _quad: MeshInstance3D
var _base_y: float = 0.0
var _vel: Vector3

static func spawn(parent: Node, pos: Vector3, item_data: Dictionary) -> Node3D:
	var p := Node3D.new()
	p.set_script(load("res://scripts/item_pickup.gd"))
	p.set("item", item_data)
	p.set("burst_velocity", Vector3(randf_range(-1.0, 1.0), randf_range(2.4, 3.4), randf_range(-1.0, 1.0)))
	parent.add_child(p)
	p.global_position = pos
	return p

func _ready() -> void:
	_vel = burst_velocity
	_base_y = global_position.y
	var tier := int(item.get("rarity", 0))
	var col := ItemRarity.outline_color(tier)
	var path := str(item.get("icon_path", ""))
	if path == "":
		path = str(ARMOR_ICONS.get(str(item.get("slot", "")), ""))
	var tex: Texture2D = null
	if path != "":
		tex = load(path) as Texture2D
		if tex == null and FileAccess.file_exists(path):
			var img := Image.load_from_file(path)
			if img != null:
				tex = ImageTexture.create_from_image(img)
	var sh := Shader.new()
	sh.code = SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	if tex != null:
		_mat.set_shader_parameter("icon", tex)
	_mat.set_shader_parameter("outline_color", col)
	_mat.set_shader_parameter("outline_px", ItemRarity.pickup_outline_width)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.9, 0.9)
	_quad = MeshInstance3D.new()
	_quad.mesh = qm
	_quad.material_override = _mat
	_quad.position = Vector3(0.0, 0.6, 0.0)
	add_child(_quad)
	var lamp := OmniLight3D.new()
	lamp.light_color = col
	lamp.light_energy = 0.7
	lamp.omni_range = 2.0
	lamp.position = Vector3(0.0, 0.6, 0.0)
	add_child(lamp)

func _find_player() -> Node3D:
	var scene := get_tree().current_scene
	return scene.find_child("Player", true, false) as Node3D if scene != null else null

func _physics_process(delta: float) -> void:
	if _collected:
		return
	_age += delta
	_mat.set_shader_parameter("pulse", 0.5 + 0.5 * sin(_age * 4.0))
	if _age < 0.5:
		_vel.y -= 11.0 * delta
		global_position += _vel * delta
		if global_position.y < _base_y:
			global_position.y = _base_y
			_vel = Vector3.ZERO
		return
	_quad.position.y = 0.6 + sin(_age * 2.5) * 0.08
	if _player == null or not is_instance_valid(_player):
		_player = _find_player()
	if _player == null or PlayerHealth.is_dead:
		return
	var target := _player.global_position + Vector3(0.0, 0.9, 0.0)
	var to := target - (global_position + Vector3(0.0, 0.6, 0.0))
	var dist := to.length()
	if dist < 0.5:
		_collect()
	elif dist < magnet_radius:
		global_position += to.normalized() * (3.0 + (magnet_radius - dist) * 4.0) * delta

func _collect() -> void:
	var sm := get_node_or_null("/root/ShopManager")
	if sm == null or not sm.has_method("add_item_to_inventory") or not bool(sm.call("add_item_to_inventory", item)):
		_age = 0.5 # inventory full: stay on the ground and retry after the player steps away
		return
	_collected = true
	queue_free()
