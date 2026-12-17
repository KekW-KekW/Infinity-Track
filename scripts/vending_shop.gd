extends Node3D
## Vending machine on the hub station platform (child of the hub scene root, next to BenchNote).
## Walk up and press E to open the vending machine screen (vending_machine_menu.gd): 1 random totem, 2 random armor pieces
## and 1 random weapon behind the glass (counts and prices on ShopManager, group "Vending Machine"). Its armor and weapons
## never roll above `max_rarity` (default 1 = Common / Uncommon only).

const ShopMenu := preload("res://scripts/vending_machine_menu.gd")
const FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf" # plain sign font in the shop (user, Dec 16), not the frosty one

## World position in front of the machine (the VendingPillarCol box in hub.tscn is centred at x 0.31, z -1.8).
@export var machine_position: Vector3 = Vector3(0.31, 0.0, -1.2)
## Horizontal distance (m) from machine_position at which the prompt appears.
@export var interact_range: float = 2.4
## Highest rarity the machine can sell: 0 Common, 1 Uncommon, 2 Rare, 3 Epic, 4 Legendary. Keep below 2 so it never sells Rare or Legendary.
@export_range(0, 4) var max_rarity: int = 1
@export var prompt_text: String = "VENDING MACHINE // PRESS E TO SHOP"

var hub: Node = null
var player: Node = null
var _shop: CanvasLayer = null
var _prompt_label: Label

func _ready() -> void:
	hub = get_parent()
	player = hub.get_node_or_null("Player")
	var layer := CanvasLayer.new()
	layer.layer = 15
	add_child(layer)
	_prompt_label = Label.new()
	_prompt_label.text = prompt_text
	_prompt_label.anchor_left = 0.0
	_prompt_label.anchor_right = 1.0
	_prompt_label.anchor_top = 0.56
	_prompt_label.anchor_bottom = 0.63
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(FONT_PATH):
		_prompt_label.add_theme_font_override("font", load(FONT_PATH) as Font)
	_prompt_label.add_theme_font_size_override("font_size", 26)
	_prompt_label.add_theme_color_override("font_color", Color(0.55, 1.0, 1.0))
	_prompt_label.add_theme_color_override("font_outline_color", Color(0.0, 0.05, 0.1, 1.0))
	_prompt_label.add_theme_constant_override("outline_size", 14)
	_prompt_label.visible = false
	layer.add_child(_prompt_label)

func _gameplay_active() -> bool:
	return hub != null and hub.get("state") == hub.HubState.GAMEPLAY and not bool(hub.get("is_boarding"))

func _in_range() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var p: Vector3 = (player as Node3D).global_position
	return Vector2(p.x - machine_position.x, p.z - machine_position.z).length() <= interact_range

func _process(_delta: float) -> void:
	var free := _shop == null and player != null and is_instance_valid(player) \
		and bool(player.get("controls_enabled")) and not bool(player.get("inventory_open"))
	_prompt_label.visible = free and _gameplay_active() and _in_range()

func _unhandled_input(event: InputEvent) -> void:
	if _prompt_label.visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		get_viewport().set_input_as_handled()
		_open_shop()

func _open_shop() -> void:
	var mgr := get_node_or_null("/root/ShopManager")
	if mgr == null or _shop != null:
		return
	_shop = ShopMenu.new()
	_shop.name = "VendingShopMenu"
	_shop.set("manager", mgr)
	_shop.set("max_rarity", max_rarity)
	add_child(_shop)
	_shop.connect("closed", func() -> void:
		_shop.queue_free()
		_shop = null)
	_shop.call("open", player)
