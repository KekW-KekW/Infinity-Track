extends Node3D
## A small hidden chest tucked away in a car. Walk up and press E: it drops one random-rarity armor piece or weapon
## (ShopManager.roll_armor_item / roll_weapon_item, 50/50) as a world pickup. Rolled with the HIDDEN-CHEST odds
## (ItemRarity.hidden_weight_*: more Common/Uncommon/Rare, fewer Epic/Legendary than normal; the Lucky cheat still overrides).
## Half the size of the Treasure car's chest (that one is scaled 1.6; this one 0.8).
## Spawn:  HiddenChest.spawn(car_node, Vector3(x, 0, z), yaw)
## It finds the player via the parent's `player` property (or a child named "Player") and shows its own floating prompt.

const ItemRarity := preload("res://scripts/item_rarity.gd")
const ItemPickup := preload("res://scripts/item_pickup.gd")
const CHEST_MODEL_PATH := "res://assets/items/treasure_chest.glb"
const FONT_PATH := "res://fonts/frosty_ui.tres"
const GOLD := Color(2.3, 1.6, 0.4)
## Treasure car chest scale is 1.6; hidden chests are half of that.
const CHEST_SCALE := 0.8
## How far the chest is sunk into the floor, and the lowest chest origin allowed over water (its top then still sticks out).
## Fraction of the chest sunk into the floor (0.75 = only the top quarter shows); edit here and every car picks it up.
const SINK_FRACTION := 0.75
const CHEST_HEIGHT := 0.64 # approx. height of the chest at CHEST_SCALE
const SINK := SINK_FRACTION * CHEST_HEIGHT
const WATER_MIN_Y := -0.5

@export var interact_range: float = 1.9

var spawn_area: Rect2 = Rect2()
var opened: bool = false
var _body: StaticBody3D
var _player: Node3D
var _lid: Node3D
var _visual: Node3D
var _prompt: Label3D

## `area` (x, z rectangle in the car) turns on the random spot: each time the car loads, the chest relocates itself to a random
## valid floor spot inside it (not in walls/props/water, not near the start or the exit). `pos` is the fallback.
static func spawn(parent: Node, pos: Vector3, yaw: float = 0.0, area: Rect2 = Rect2()) -> Node3D:
	var c := Node3D.new()
	c.set_script(load("res://scripts/hidden_chest.gd"))
	c.name = "HiddenChest"
	c.position = pos
	c.rotation.y = yaw
	c.set("spawn_area", area)
	parent.add_child(c)
	return c

func _ready() -> void:
	if spawn_area.size != Vector2.ZERO:
		_begin_relocate.call_deferred()
	_visual = Node3D.new()
	_visual.scale = Vector3.ONE * CHEST_SCALE
	add_child(_visual)
	_build_visual()
	_apply_floor_material.call_deferred()
	_prompt = Label3D.new()
	_prompt.text = "PRESS E TO OPEN"
	_prompt.position = Vector3(0.0, 1.1, 0.0)
	_prompt.font_size = 48
	_prompt.pixel_size = 0.006
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.modulate = Color(1.0, 0.85, 0.4)
	_prompt.outline_size = 8
	if ResourceLoader.exists(FONT_PATH):
		_prompt.font = load(FONT_PATH) as Font
	_prompt.visible = false
	add_child(_prompt)

func _mat(col: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

func _build_visual() -> void:
	if ResourceLoader.exists(CHEST_MODEL_PATH):
		var ps := load(CHEST_MODEL_PATH) as PackedScene
		if ps != null:
			var inst := ps.instantiate() as Node3D
			if inst != null:
				_visual.add_child(inst)
				return
	var wood := _mat(Color(0.32, 0.17, 0.08), 0.7, 0.1)
	var gold := _mat(Color(0.9, 0.68, 0.2), 0.25, 0.9)
	gold.emission_enabled = true
	gold.emission = GOLD
	gold.emission_energy_multiplier = 0.25
	_box(_visual, Vector3(0.0, 0.3, 0.0), Vector3(1.1, 0.6, 0.75), wood)
	_box(_visual, Vector3(-0.3, 0.3, 0.0), Vector3(0.14, 0.62, 0.79), gold)
	_box(_visual, Vector3(0.3, 0.3, 0.0), Vector3(0.14, 0.62, 0.79), gold)
	_box(_visual, Vector3(0.0, 0.58, 0.0), Vector3(1.14, 0.06, 0.79), gold)
	_lid = Node3D.new()
	_lid.position = Vector3(0.0, 0.6, -0.375)
	_visual.add_child(_lid)
	_box(_lid, Vector3(0.0, 0.1, 0.375), Vector3(1.1, 0.2, 0.75), wood)
	_box(_lid, Vector3(-0.3, 0.1, 0.375), Vector3(0.14, 0.22, 0.79), gold)
	_box(_lid, Vector3(0.3, 0.1, 0.375), Vector3(0.14, 0.22, 0.79), gold)
	_box(_lid, Vector3(0.0, 0.0, 0.76), Vector3(0.14, 0.18, 0.06), gold)
	# Solid so it can't be walked through (small footprint).
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.1, 0.6, 0.75) * CHEST_SCALE
	cs.shape = sh
	cs.position = Vector3(0.0, 0.3 * CHEST_SCALE, 0.0)
	sb.add_child(cs)
	_body = sb
	add_child(sb)

func _find_player() -> Node3D:
	var par := get_parent()
	if par != null:
		var p = par.get("player")
		if p is Node3D:
			return p
		var n := par.get_node_or_null("Player")
		if n is Node3D:
			return n
	return null

func _is_near() -> bool:
	if _player == null or not is_instance_valid(_player):
		_player = _find_player()
	if _player == null:
		return false
	var d := Vector2(_player.global_position.x - global_position.x, _player.global_position.z - global_position.z).length()
	return d <= interact_range

func _process(_delta: float) -> void:
	if opened or _prompt == null:
		return
	_prompt.visible = _is_near()

func _unhandled_input(event: InputEvent) -> void:
	if opened:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E and _is_near():
		var pl := _player
		if pl != null and (not bool(pl.get("controls_enabled")) or bool(pl.get("inventory_open"))):
			return
		open()

## Opens the chest and drops one random armor/weapon piece rolled with the hidden-chest odds. Returns the item (or {}).
func open() -> Dictionary:
	if opened:
		return {}
	opened = true
	if _prompt != null:
		_prompt.visible = false
	if _lid != null:
		create_tween().tween_property(_lid, "rotation:x", deg_to_rad(-110.0), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		var tw := create_tween()
		tw.tween_property(_visual, "scale", _visual.scale * 1.15, 0.1)
		tw.tween_property(_visual, "scale", _visual.scale, 0.15)
	var item := _roll_item()
	if item.is_empty():
		return {}
	ItemPickup.spawn(get_parent(), global_position + Vector3(0.0, 0.8, 0.0), item)
	var par := get_parent()
	if par != null and par.has_method("_show_banner"):
		par.call("_show_banner", "HIDDEN CHEST // %s %s" % [ItemRarity.name_of(int(item.get("rarity", 0))).to_upper(), str(item.get("name", "ITEM")).to_upper()])
	return item

func _roll_item() -> Dictionary:
	var sm := get_node_or_null("/root/ShopManager")
	if sm == null:
		return {}
	var item: Dictionary = {}
	ItemRarity.use_hidden_chest_odds = true
	# Always a weapon or an armor piece, 50/50 (falls back to the other kind only if its pool is empty).
	var order: Array[String] = ["roll_weapon_item", "roll_armor_item"]
	if randf() < 0.5:
		order.reverse()
	for m in order:
		if sm.has_method(m):
			item = sm.call(m)
			if not item.is_empty():
				break
	ItemRarity.use_hidden_chest_odds = false
	return item

# ---------------------------------------------------------------- random placement

func _begin_relocate() -> void:
	visible = false
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var fallback := global_position
	var space := get_world_3d().direct_space_state
	var par := get_parent()
	var avoid: Array[Vector3] = []
	var ps = par.get("player_start") if par != null else null
	if ps is Vector3:
		avoid.append(ps)
	elif _find_player() != null:
		avoid.append(_find_player().global_position)
	var ex = par.get("exit_trigger") if par != null else null
	if ex is Node3D:
		avoid.append((ex as Node3D).global_position)
	var sphere := SphereShape3D.new()
	sphere.radius = 0.8
	var excl: Array[RID] = []
	if _body != null:
		excl.append(_body.get_rid())
	for _i in 120:
		var p := Vector3(randf_range(spawn_area.position.x, spawn_area.end.x), 0.0, randf_range(spawn_area.position.y, spawn_area.end.y))
		var near := false
		for a in avoid:
			if Vector2(p.x - a.x, p.z - a.z).length() < (14.0 if a == avoid[0] else 7.0):
				near = true
		if near:
			continue
		# Floor check: the first thing hit from above must be ground-level floor (rejects water/seabed, platforms, props).
		var rq := PhysicsRayQueryParameters3D.create(Vector3(p.x, 4.0, p.z), Vector3(p.x, -2.0, p.z))
		rq.exclude = excl
		var hit := space.intersect_ray(rq)
		if hit.is_empty():
			continue
		var fy: float = (hit["position"] as Vector3).y
		# Ground-level floor, or a lagoon bed under shallow water (the chest is raised so it sticks out of the water).
		if not (absf(fy) <= 0.15 or (fy >= -0.6 and fy <= -0.3)):
			continue
		# Clearance check: nothing solid (walls, props, trees, pipes) around the chest.
		var sq := PhysicsShapeQueryParameters3D.new()
		sq.shape = sphere
		sq.transform = Transform3D(Basis(), Vector3(p.x, 1.0, p.z))
		sq.exclude = excl
		if not space.intersect_shape(sq, 1).is_empty():
			continue
		# Sunk slightly into the floor; over lagoon water, raised just enough that the top pokes out above the surface.
		global_position = Vector3(p.x, maxf(fy - SINK, WATER_MIN_Y), p.z)
		rotation.y = randf() * TAU
		visible = true
		return
	global_position = Vector3(fallback.x, fallback.y - SINK, fallback.z)
	visible = true

# ---------------------------------------------------------------- floor texture

## Gives the whole chest the same material as the car's floor (the car can supply one with `_hidden_chest_material()`).
func _apply_floor_material() -> void:
	var mat: Material = null
	var par := get_parent()
	if par != null and par.has_method("_hidden_chest_material"):
		mat = par.call("_hidden_chest_material") as Material
	if mat == null:
		var g: Node = par.find_child("Ground", true, false) if par != null else null
		if g == null and par != null and par.get_parent() != null:
			g = par.get_parent().find_child("Ground", true, false)
		if g != null:
			for c in g.get_children():
				if c is MeshInstance3D:
					var mi := c as MeshInstance3D
					mat = mi.material_override
					if mat == null and mi.mesh != null:
						mat = mi.mesh.surface_get_material(0) if mi.mesh.get_surface_count() > 0 else null
						if mat == null and mi.mesh is PrimitiveMesh:
							mat = (mi.mesh as PrimitiveMesh).material
					break
	if mat == null and par != null:
		var fc = par.get("floor_color")
		if fc is Color:
			var m := StandardMaterial3D.new()
			m.albedo_color = fc
			mat = m
	if mat == null:
		return
	_override_meshes(_visual, mat)

func _override_meshes(n: Node, mat: Material) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_override = mat
	for c in n.get_children():
		_override_meshes(c, mat)
