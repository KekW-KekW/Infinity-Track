extends CanvasLayer
## Cheats (autoload "Cheats"). State is static so any script can read it without the autoload:
##   const CheatState := preload("res://scripts/cheats.gd")
##   CheatState.cheat_godmode / CheatState.cheat_one_punch_man / CheatState.one_punch_damage_value
## Godmode:      PlayerHealth.damage() returns false before armor/overshield is touched; HP reads as full (bar + vignette).
## 1 Punch Man:  Elements.blade_hit() swaps the blade damage for one_punch_damage_value (hit-flash/audio/chips unchanged).
## UI: the CHEATS tab in the Escape pause menu SETTINGS and in the Main Menu SETTINGS both use make_panel().
## A small HUD tag in the top-left shows while any cheat is on.

const FONT_PATH := "res://fonts/frosty_ui.tres"

static var cheat_godmode: bool = false
static var cheat_one_punch_man: bool = false
static var one_punch_damage_value: float = 999999.0
## Lucky: per-rarity spawn chance sliders (1-100, order Common..Legendary) that override ItemRarity.roll_tier().
## 1 = never spawns, 100 = always spawns (several at 100 take turns, Legendary first), in between = roll weight.
static var cheat_lucky: bool = false
static var lucky_chance: Array[int] = [50, 50, 50, 50, 50]
## Infinite Over Charge: PlayerOvercharge.drain() does nothing and the bar stays full.
static var cheat_infinite_overcharge: bool = false
## Free Door: any car's locked EXIT unlocks as soon as it is seen locked (no need to clear the enemies).
static var cheat_free_door: bool = false
## Get Anything: while on, the CHEATS tab shows weapon / rarity / element dropdowns and a GET button that puts that
## exact weapon (any shop / drop blade or any of the 46 archetype weapons) straight into the inventory.
static var cheat_get_anything: bool = false
## Element choices in the Get Anything element dropdown ("" = the weapon's own colours; ignored by the fixed-element blades).
static var get_anything_elements: Array[String] = ["", "Fire", "Water", "Earth", "Frozen", "Poison"]
## Free Shop: every Shop Car / vending machine listing costs 0 Data Chips (ShopManager.price_of() asks free_shop()).
static var cheat_free_shop: bool = false
## Unlimited Shop Purchases: sub-toggle under FREE SHOP (only shown / only works while Free Shop is on). Lifts the
## per-visit stock limit (max_purchases_per_item) so nothing sells out and the shop never closes. The Stim-Pack carry
## cap and a full inventory still apply (those are not shop limits).
static var cheat_unlimited_shop: bool = false
## Stock number ShopManager reports while Unlimited Shop Purchases is on (never counts down).
static var unlimited_shop_stock_value: int = 999

static func free_shop() -> bool:
	return cheat_free_shop

static func unlimited_shop() -> bool:
	return cheat_free_shop and cheat_unlimited_shop
## Speed: multiplies the player's walk / sprint / swim speed (and its acceleration, so the ramp-up feels the same). 1x - 5x.
static var cheat_speed: bool = false
## Deborah Wilson: every DISPLAYED stage / item / boss name reads "Deborah Wilson" (display time only, data is untouched).
## Can only be switched on from the Main Menu (locked while a run is active). Call CheatState.display_name(text) on shown names.
static var cheat_deborah_wilson: bool = false
const DEBORAH_NAME := "Deborah Wilson"

static func display_name(original: String) -> String:
	return DEBORAH_NAME if cheat_deborah_wilson else original
static var speed_multiplier_value: float = 2.0
## TP Room: while on, the CHEATS tab shows a dropdown of every train car; picking one teleports the player into it
## through RunManager.teleport_to_car() (same scene change the EXIT door uses). Only works while a run is active.
static var cheat_tp_room: bool = false
## Attack Hints: boss attack captions ("WINGED LUNGE // SPRINT OR ROLL OUT OF THE LANE") show only in the tutorial car
## unless this is on (for testing). Not a gameplay cheat: left out of any_active() / reset_cheats(). Boss cars ask
## CheatState.show_attack_hints() before setting an attack caption.
static var cheat_attack_hints: bool = false
const ATTACK_HINT_TUTORIAL_SCENE := "res://scenes/level_plane_1.tscn"

static func show_attack_hints() -> bool:
	if cheat_attack_hints:
		return true
	var tree := Engine.get_main_loop() as SceneTree
	return tree != null and tree.current_scene != null and tree.current_scene.scene_file_path == ATTACK_HINT_TUTORIAL_SCENE

## 1.0 unless the Speed cheat is on. player.gd and ocean_swim.gd multiply their target speeds by this.
static func speed_mult() -> float:
	return clampf(speed_multiplier_value, 1.0, 5.0) if cheat_speed else 1.0
## When true, both cheats switch off every time a new run starts (RunManager.start_new_run). Variable only, no UI toggle.
static var reset_cheats_on_new_run: bool = false
## Godmode extra: while the player is moving, they pass through props/obstacles/barriers. Car shell (walls, floor, ceiling) stays solid.
static var godmode_noclip_on_move: bool = true
## A solid body whose collision box has a side at least this long (metres) counts as car structure (walls, floor, ceiling).
const STRUCTURE_MIN_SIDE := 6.0
const RESCAN_SECONDS := 0.5

var _label: Label
var _noclip_bodies: Array[PhysicsBody3D] = []
var _noclip_player: CharacterBody3D = null
var _rescan_left: float = 0.0
var _door_check_left: float = 0.0

static func any_active() -> bool:
	return cheat_godmode or cheat_one_punch_man or cheat_lucky or cheat_infinite_overcharge or cheat_free_door or cheat_free_shop or cheat_get_anything or cheat_speed or cheat_deborah_wilson or cheat_tp_room

static func reset_cheats() -> void:
	cheat_godmode = false
	cheat_one_punch_man = false
	cheat_lucky = false
	cheat_infinite_overcharge = false
	cheat_free_door = false
	cheat_free_shop = false
	cheat_unlimited_shop = false
	cheat_get_anything = false
	cheat_speed = false
	cheat_tp_room = false
	# cheat_deborah_wilson is deliberately not reset by a new run: it is a Main Menu-only setting.

static func status_text() -> String:
	var parts: Array[String] = []
	if cheat_godmode:
		parts.append("GODMODE")
	if cheat_one_punch_man:
		parts.append("1 PUNCH MAN")
	if cheat_lucky:
		parts.append("LUCKY")
	if cheat_infinite_overcharge:
		parts.append("INF OVER CHARGE")
	if cheat_deborah_wilson:
		parts.append("DEBORAH WILSON")
	if cheat_free_door:
		parts.append("FREE DOOR")
	if cheat_get_anything:
		parts.append("GET ANYTHING")
	if cheat_free_shop:
		parts.append("FREE SHOP" + (" (UNLIMITED)" if cheat_unlimited_shop else ""))
	if cheat_speed:
		parts.append("SPEED x%.1f" % speed_multiplier_value)
	if cheat_tp_room:
		parts.append("TP ROOM")
	return "CHEATS: " + " + ".join(parts) if not parts.is_empty() else ""

func _ready() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label = Label.new()
	_label.position = Vector2(18, 10)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.88))
	_label.add_theme_color_override("font_outline_color", Color(0.1, 0.0, 0.12, 0.95))
	_label.add_theme_constant_override("outline_size", 5)
	if ResourceLoader.exists(FONT_PATH):
		var f := load(FONT_PATH) as Font
		if f != null:
			_label.add_theme_font_override("font", f)
	_label.visible = false
	add_child(_label)

func _process(_delta: float) -> void:
	var t := status_text()
	_label.visible = t != ""
	if _label.visible:
		_label.text = t
		_label.modulate.a = 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.004)

# ---------------------------------------------------------------- godmode noclip on move

func _physics_process(delta: float) -> void:
	_tick_free_door(delta)
	var player := _find_player()
	if _noclip_player != null and player != _noclip_player:
		_clear_noclip() # scene changed
	var want := player != null and cheat_godmode and godmode_noclip_on_move and _is_moving(player)
	if not want:
		if not _noclip_bodies.is_empty():
			_clear_noclip()
		return
	_noclip_player = player
	_rescan_left -= delta
	if _rescan_left > 0.0 and not _noclip_bodies.is_empty():
		return
	_rescan_left = RESCAN_SECONDS
	for n in get_tree().current_scene.find_children("*", "PhysicsBody3D", true, false):
		var b := n as PhysicsBody3D
		if b == null or b == player or _noclip_bodies.has(b) or _is_structure(b):
			continue
		player.add_collision_exception_with(b)
		_noclip_bodies.append(b)

## Free Door: unlocks the current car's exit through its own _unlock_exit() (same effects as clearing the car).
func _tick_free_door(delta: float) -> void:
	if not cheat_free_door:
		return
	_door_check_left -= delta
	if _door_check_left > 0.0:
		return
	_door_check_left = 0.4
	var scene := get_tree().current_scene
	if scene == null or scene.get("exit_locked") != true:
		return
	var target: Node = scene if scene.has_method("_unlock_exit") else null
	if target == null:
		for c in scene.get_children():
			if c.has_method("_unlock_exit"):
				target = c # e.g. the tutorial's TutorialManager
				break
	if target != null:
		target.call("_unlock_exit")
	elif scene.has_method("set_exit_locked"):
		scene.call("set_exit_locked", false)

func _find_player() -> CharacterBody3D:
	var scene := get_tree().current_scene
	return scene.get_node_or_null("Player") as CharacterBody3D if scene != null else null

func _is_moving(player: CharacterBody3D) -> bool:
	return Vector2(player.velocity.x, player.velocity.z).length() > 0.5

func _clear_noclip() -> void:
	for b in _noclip_bodies:
		if is_instance_valid(b) and is_instance_valid(_noclip_player):
			_noclip_player.remove_collision_exception_with(b)
	_noclip_bodies.clear()
	_noclip_player = null
	_rescan_left = 0.0

## Car shell: ground/platform, or a static body with a collision shape at least STRUCTURE_MIN_SIDE long in some direction.
func _is_structure(b: PhysicsBody3D) -> bool:
	if not (b is StaticBody3D or b is AnimatableBody3D):
		return false
	if b.name == &"Ground" or b.name == &"Platform":
		return true
	var sc := b.global_transform.basis.get_scale().abs()
	for cs in b.find_children("*", "CollisionShape3D", true, false):
		var shape := (cs as CollisionShape3D).shape
		if shape == null:
			continue
		if shape is WorldBoundaryShape3D or shape is HeightMapShape3D:
			return true
		var size := Vector3.ZERO
		if shape is BoxShape3D:
			size = (shape as BoxShape3D).size
		else:
			var dm := shape.get_debug_mesh()
			if dm != null:
				size = dm.get_aabb().size
		size *= sc
		if maxf(size.x, maxf(size.y, size.z)) >= STRUCTURE_MIN_SIDE:
			return true
	return false

## make_panel() inside a scroll container (mouse wheel + scrollbar), sized to about half the window height so the
## settings panel stays compact and every cheat / slider stays reachable. Used by the pause menu and Main Menu CHEATS tabs.
static func make_scroll_panel(font: Font, on_changed: Callable = Callable()) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	var h := 300.0
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		h = clampf((loop as SceneTree).root.get_visible_rect().size.y * 0.45, 200.0, 340.0)
	sc.custom_minimum_size = Vector2(500.0, h)
	var inner := make_panel(font, on_changed)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(inner)
	return sc

## Builds the cheat toggles for a settings page (fresh each call, so it always shows the current state).
## on_changed (optional) is called after any toggle, e.g. to refresh the CHEATS tab indicator.
static func make_panel(font: Font, on_changed: Callable = Callable()) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 11)
	box.add_child(_toggle(font, "GODMODE", "FULL HP, NO DAMAGE + NOCLIP WHILE MOVING", cheat_godmode, func(on: bool) -> void:
		cheat_godmode = on
		if on_changed.is_valid():
			on_changed.call()
	))
	box.add_child(_toggle(font, "1 PUNCH MAN", "EVERY ATTACK DEALS %d" % int(one_punch_damage_value), cheat_one_punch_man, func(on: bool) -> void:
		cheat_one_punch_man = on
		if on_changed.is_valid():
			on_changed.call()
	))
	# LUCKY: toggle + one 1-100 slider per rarity (sliders only show while it is on).
	var lucky_sliders := VBoxContainer.new()
	lucky_sliders.add_theme_constant_override("separation", 4)
	lucky_sliders.visible = cheat_lucky
	box.add_child(_toggle(font, "LUCKY", "SET EACH RARITY'S SPAWN CHANCE: 1 = NEVER, 100 = ALWAYS", cheat_lucky, func(on: bool) -> void:
		cheat_lucky = on
		lucky_sliders.visible = on
		if on_changed.is_valid():
			on_changed.call()
	))
	box.add_child(lucky_sliders)
	box.add_child(_age_row(font))
	var rm_node: Node = Engine.get_main_loop().root.get_node_or_null("RunManager") if Engine.get_main_loop() is SceneTree else null
	var in_run: bool = rm_node != null and bool(rm_node.get("run_active"))
	var dw := _toggle(font, "DEBORAH WILSON", "ALL STAGE / ITEM / BOSS NAMES BECOME DEBORAH WILSON" + ("  (LOCKED: MAIN MENU ONLY)" if in_run else ""), cheat_deborah_wilson, func(on: bool) -> void:
		cheat_deborah_wilson = on
		if on_changed.is_valid():
			on_changed.call()
	)
	if in_run:
		for b in dw.find_children("*", "CheckButton", true, false):
			(b as CheckButton).disabled = true
	box.add_child(dw)
	var speed_row := HBoxContainer.new()
	speed_row.add_theme_constant_override("separation", 10)
	speed_row.visible = cheat_speed
	box.add_child(_toggle(font, "SPEED", "MULTIPLIES WALK, SPRINT AND SWIM SPEED (1x - 5x)", cheat_speed, func(on: bool) -> void:
		cheat_speed = on
		speed_row.visible = on
		if on_changed.is_valid():
			on_changed.call()
	))
	var sp_lbl := Label.new()
	sp_lbl.text = "SPEED"
	sp_lbl.custom_minimum_size = Vector2(120, 0)
	sp_lbl.add_theme_font_size_override("font_size", 14)
	sp_lbl.add_theme_color_override("font_color", Color(0.24, 0.94, 1.0))
	if font != null:
		sp_lbl.add_theme_font_override("font", font)
	speed_row.add_child(sp_lbl)
	var sp_slider := HSlider.new()
	sp_slider.min_value = 1.0
	sp_slider.max_value = 5.0
	sp_slider.step = 0.1
	sp_slider.value = speed_multiplier_value
	sp_slider.custom_minimum_size = Vector2(220, 20)
	sp_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	speed_row.add_child(sp_slider)
	var sp_val := Label.new()
	sp_val.custom_minimum_size = Vector2(50, 0)
	sp_val.text = "%.1fx" % sp_slider.value
	sp_val.add_theme_font_size_override("font_size", 14)
	sp_val.add_theme_color_override("font_color", Color(0.88, 0.97, 1.0))
	speed_row.add_child(sp_val)
	sp_slider.value_changed.connect(func(x: float) -> void:
		speed_multiplier_value = x
		sp_val.text = "%.1fx" % x
		if on_changed.is_valid():
			on_changed.call()
	)
	box.add_child(speed_row)
	box.add_child(_toggle(font, "INFINITE OVER CHARGE", "SPRINT, SWIM BOOST AND SLASHES COST NOTHING", cheat_infinite_overcharge, func(on: bool) -> void:
		cheat_infinite_overcharge = on
		if on_changed.is_valid():
			on_changed.call()
	))
	box.add_child(_toggle(font, "FREE DOOR", "EXIT DOOR OPENS EVEN IF ENEMIES ARE ALIVE", cheat_free_door, func(on: bool) -> void:
		cheat_free_door = on
		if on_changed.is_valid():
			on_changed.call()
	))
	# FREE SHOP: toggle + an UNLIMITED SHOP PURCHASES sub-toggle that only shows while Free Shop is on.
	var shop_sub := VBoxContainer.new()
	shop_sub.visible = cheat_free_shop
	var shop_indent := MarginContainer.new()
	shop_indent.add_theme_constant_override("margin_left", 28)
	shop_indent.add_child(_toggle(font, "UNLIMITED SHOP PURCHASES", "NO STOCK LIMIT: BUY ANY ITEM AS MANY TIMES AS YOU LIKE", cheat_unlimited_shop, func(on: bool) -> void:
		cheat_unlimited_shop = on
		if on_changed.is_valid():
			on_changed.call()
	))
	shop_sub.add_child(shop_indent)
	box.add_child(_toggle(font, "FREE SHOP", "SHOP CAR AND VENDING MACHINE ITEMS COST 0 CREDITS", cheat_free_shop, func(on: bool) -> void:
		cheat_free_shop = on
		shop_sub.visible = on
		if on_changed.is_valid():
			on_changed.call()
	))
	box.add_child(shop_sub)
	box.add_child(_toggle(font, "ATTACK HINTS", "SHOW BOSS ATTACK / DODGE CAPTIONS OUTSIDE THE TUTORIAL (TESTING)", cheat_attack_hints, func(on: bool) -> void:
		cheat_attack_hints = on
		if on_changed.is_valid():
			on_changed.call()
	))
	box.add_child(_tp_room_section(font, on_changed))
	box.add_child(_get_anything_section(font, on_changed))
	var names := ["COMMON", "UNCOMMON", "RARE", "EPIC", "LEGENDARY"]
	var cols := [Color(0.5, 0.5, 0.5), Color(0.0, 1.0, 0.4), Color(1.0, 0.16, 0.29), Color(0.69, 0.15, 1.0), Color(1.0, 0.84, 0.0)]
	for i in 5:
		lucky_sliders.add_child(_lucky_row(font, names[i], cols[i], i))
	return box

## TP ROOM: toggle + a dropdown listing every car (RunManager.car_pool plus the shop car). Picking one teleports there.
static func _tp_room_section(font: Font, on_changed: Callable) -> Control:
	var rm: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("RunManager") if Engine.get_main_loop() is SceneTree else null
	var active: bool = rm != null and bool(rm.get("run_active"))
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", 4)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.visible = cheat_tp_room
	var paths: Array[String] = []
	if rm != null:
		for p in rm.get("car_pool"):
			if ResourceLoader.exists(str(p)) and not paths.has(str(p)):
				paths.append(str(p))
		var sm := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("ShopManager")
		var shop := str(sm.get("shop_car_scene")) if sm != null else ""
		if shop != "" and ResourceLoader.exists(shop) and not paths.has(shop):
			paths.append(shop)
	var drop := OptionButton.new()
	drop.custom_minimum_size = Vector2(260, 30)
	drop.add_item("SELECT A CAR..." if active else "START A RUN FIRST")
	drop.add_item("RELOAD CURRENT ROOM (RESET MOBS / DROPS / MIMIC)")
	for p in paths:
		drop.add_item(p.get_file().get_basename().trim_suffix("_1").trim_suffix("_car").replace("_", " ").to_upper() + " CAR")
	drop.disabled = not active
	drop.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if font != null:
		drop.add_theme_font_override("font", font)
	drop.item_selected.connect(func(idx: int) -> void:
		if idx <= 0 or idx > paths.size() + 1:
			return
		rm.call("teleport_to_car", "" if idx == 1 else paths[idx - 2])
		drop.select(0)
	)
	row.add_child(drop)
	section.add_child(_toggle(font, "TP ROOM", "PICK ANY TRAIN CAR FROM A DROPDOWN AND TELEPORT INTO IT (DURING A RUN)", cheat_tp_room, func(on: bool) -> void:
		cheat_tp_room = on
		row.visible = on
		if on_changed.is_valid():
			on_changed.call()
	))
	section.add_child(row)
	return section

## GET ANYTHING: toggle + weapon / rarity / element dropdowns and a GET button. Builds the item the same way the drop
## pool does (ShopManager blades or WeaponDrops.make_item), forces the picked rarity through ItemRarity.roll_item (the
## Lucky cheat's 100% slot, restored right after) and adds it with ShopManager.add_item_to_inventory().
static func _get_anything_section(font: Font, on_changed: Callable) -> Control:
	var tree := Engine.get_main_loop() as SceneTree
	var sm: Node = tree.root.get_node_or_null("ShopManager") if tree != null else null
	var weapon_drops: Script = load("res://scripts/weapon_drops.gd")
	# Each entry: {"label", "blade": Dictionary} or {"label", "arch": id}.
	var entries: Array[Dictionary] = []
	if sm != null:
		for b in (sm.get("elemental_weapon_pool") as Array) + (sm.get("drop_only_weapon_pool") as Array):
			entries.append({"label": "%s (%s)" % [str(b.get("name", "BLADE")).to_upper(), str(b.get("element", "")).to_upper()], "blade": b})
	if weapon_drops != null:
		var mgr: Node = weapon_drops.call("manager")
		for id in weapon_drops.call("archetype_ids"):
			entries.append({"label": str(mgr.call("element_name", id, "")).to_upper(), "arch": str(id)})
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", 4)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	body.visible = cheat_get_anything
	var weapon_drop := OptionButton.new()
	weapon_drop.custom_minimum_size = Vector2(320, 30)
	for e in entries:
		weapon_drop.add_item(str(e["label"]))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var rarity_drop := OptionButton.new()
	rarity_drop.custom_minimum_size = Vector2(130, 30)
	for i in 5:
		rarity_drop.add_item(["COMMON", "UNCOMMON", "RARE", "EPIC", "LEGENDARY"][i])
	rarity_drop.select(4)
	var element_drop := OptionButton.new()
	element_drop.custom_minimum_size = Vector2(110, 30)
	for el in get_anything_elements:
		element_drop.add_item("NO ELEMENT" if el == "" else el.to_upper())
	var get_btn := Button.new()
	get_btn.text = "GET"
	get_btn.custom_minimum_size = Vector2(70, 30)
	var msg := Label.new()
	msg.add_theme_font_size_override("font_size", 12)
	msg.add_theme_color_override("font_color", Color(0.72, 0.82, 0.95))
	for c in [weapon_drop, rarity_drop, element_drop, get_btn]:
		(c as Control).mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if font != null:
			(c as Control).add_theme_font_override("font", font)
	get_btn.pressed.connect(func() -> void:
		var idx := weapon_drop.selected
		if sm == null or idx < 0 or idx >= entries.size():
			return
		var scene := tree.current_scene
		if scene == null or scene.get_node_or_null("Player") == null:
			msg.text = "LOAD INTO THE HUB OR A CAR FIRST"
			return
		var e: Dictionary = entries[idx]
		var item: Dictionary
		if e.has("arch"):
			item = weapon_drops.call("make_item", str(e["arch"]), get_anything_elements[element_drop.selected])
		else:
			item = (e["blade"] as Dictionary).duplicate(true)
			item["type"] = "weapon"
			item["id"] = "%s_%d_%d" % [item.get("id", "weapon"), Time.get_ticks_msec(), randi() % 1000]
			item["model_path"] = "res://assets/weapons/laser_light_blade.glb"
			item["icon_path"] = "res://assets/weapons/laser_light_blade.jpg"
			item["category"] = "RIGHT HAND // %s" % str(item.get("element", "")).to_upper()
		if item.is_empty():
			return
		_roll_forced_rarity(item, rarity_drop.selected)
		if bool(sm.call("add_item_to_inventory", item)):
			msg.text = "ADDED: %s %s" % [rarity_drop.get_item_text(rarity_drop.selected), str(item.get("name", "WEAPON")).to_upper()]
		else:
			msg.text = "INVENTORY FULL"
	)
	row.add_child(rarity_drop)
	row.add_child(element_drop)
	row.add_child(get_btn)
	body.add_child(weapon_drop)
	body.add_child(row)
	body.add_child(msg)
	section.add_child(_toggle(font, "GET ANYTHING", "PICK ANY WEAPON IN THE GAME AT ANY RARITY AND ADD IT TO YOUR INVENTORY", cheat_get_anything, func(on: bool) -> void:
		cheat_get_anything = on
		body.visible = on
		if on_changed.is_valid():
			on_changed.call()
	))
	section.add_child(body)
	return section

## Rolls item's rarity stats at exactly `tier` by borrowing the Lucky cheat's "100 = always" slot, then restores Lucky.
static func _roll_forced_rarity(item: Dictionary, tier: int) -> void:
	var was_on := cheat_lucky
	var was_chance := lucky_chance.duplicate()
	cheat_lucky = true
	for i in 5:
		lucky_chance[i] = 100 if i == tier else 1
	load("res://scripts/item_rarity.gd").call("roll_item", item)
	cheat_lucky = was_on
	lucky_chance = was_chance

## AGE: slider + [-] / [+] buttons that set the run's age through RunManager.add_age() (HUD label refreshes there).
## Reaching the death age kills the player the normal old-age way unless a never-die-of-old-age necklace is worn.
## The slider applies when released; the buttons apply immediately. Only works while a run is active.
static func _age_row(font: Font) -> Control:
	var rm: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("RunManager") if Engine.get_main_loop() is SceneTree else null
	var active: bool = rm != null and bool(rm.get("run_active"))
	var cur: int = int(rm.get("age")) if active else 0
	var top: int = (int(rm.get("death_age")) + 40) if rm != null else 100
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var l := Label.new()
	l.text = "AGE"
	l.custom_minimum_size = Vector2(70, 0)
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", Color(0.24, 0.94, 1.0))
	if font != null:
		l.add_theme_font_override("font", font)
	row.add_child(l)
	var minus := Button.new()
	minus.text = "-"
	minus.custom_minimum_size = Vector2(34, 30)
	var sl := HSlider.new()
	sl.min_value = 1
	sl.max_value = top
	sl.step = 1
	sl.value = clampi(cur, 1, top)
	sl.custom_minimum_size = Vector2(180, 20)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var plus := Button.new()
	plus.text = "+"
	plus.custom_minimum_size = Vector2(34, 30)
	var v := Label.new()
	v.custom_minimum_size = Vector2(110, 0)
	v.add_theme_font_size_override("font_size", 14)
	v.add_theme_color_override("font_color", Color(0.88, 0.97, 1.0))
	v.text = str(cur) if active else "START A RUN"
	sl.editable = active
	minus.disabled = not active
	plus.disabled = not active
	minus.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	plus.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var apply := func(target: int) -> void:
		var now: int = int(rm.get("age"))
		target = clampi(target, 1, top)
		if target != now:
			rm.call("add_age", target - now)
		var shown: int = int(rm.get("age"))
		sl.set_value_no_signal(shown)
		v.text = str(shown)
	minus.pressed.connect(func() -> void: apply.call(int(rm.get("age")) - 1))
	plus.pressed.connect(func() -> void: apply.call(int(rm.get("age")) + 1))
	sl.value_changed.connect(func(x: float) -> void:
		if active:
			v.text = str(int(x))
	)
	sl.drag_ended.connect(func(_changed: bool) -> void:
		if active:
			apply.call(int(sl.value))
	)
	row.add_child(minus)
	row.add_child(sl)
	row.add_child(plus)
	row.add_child(v)
	return row

static func _lucky_row(font: Font, title: String, col: Color, idx: int) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var l := Label.new()
	l.text = title
	l.custom_minimum_size = Vector2(120, 0)
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", col)
	if font != null:
		l.add_theme_font_override("font", font)
	row.add_child(l)
	var sl := HSlider.new()
	sl.min_value = 1
	sl.max_value = 100
	sl.step = 1
	sl.value = lucky_chance[idx]
	sl.custom_minimum_size = Vector2(220, 20)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(sl)
	var v := Label.new()
	v.custom_minimum_size = Vector2(40, 0)
	v.text = str(int(sl.value))
	v.add_theme_font_size_override("font_size", 14)
	v.add_theme_color_override("font_color", Color(0.88, 0.97, 1.0))
	row.add_child(v)
	sl.value_changed.connect(func(x: float) -> void:
		lucky_chance[idx] = int(x)
		v.text = str(int(x))
	)
	return row

static func _toggle(font: Font, title: String, sub: String, value: bool, cb: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.custom_minimum_size = Vector2(330, 0)
	row.add_child(texts)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 18)
	t.add_theme_color_override("font_color", Color(0.24, 0.94, 1.0))
	if font != null:
		t.add_theme_font_override("font", font)
	texts.add_child(t)
	var s := Label.new()
	s.text = sub
	s.add_theme_font_size_override("font_size", 12)
	s.add_theme_color_override("font_color", Color(0.72, 0.82, 0.95))
	texts.add_child(s)
	var cb_btn := CheckButton.new()
	cb_btn.text = "ON" if value else "OFF"
	cb_btn.button_pressed = value
	cb_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cb_btn.add_theme_font_size_override("font_size", 14)
	cb_btn.toggled.connect(func(on: bool) -> void:
		cb_btn.text = "ON" if on else "OFF"
		cb.call(on)
	)
	row.add_child(cb_btn)
	return row
