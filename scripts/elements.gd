extends Node
## Elemental Affinity & Damage Multiplier system (autoload "Elements") + room-entry banner.
##
## Triangle: Fire > Earth, Earth > Water, Water > Fire (attacker deals `elemental_advantage_multiplier`).
## FROZEN (4th element, see the Frozen export group): Frozen > Earth and Fire > Frozen (both `frozen_advantage_multiplier`),
## Water vs Frozen is neutral. Frozen also brings Chill stacks -> Freeze -> Shatter (blade) and cold hazards for the player.
## Every other matchup deals `elemental_disadvantage_multiplier` (1.0 = normal damage).
## POISON (5th element, see the Earth & Poison export group): no advantage or disadvantage, a Poison hit always deals
## `poison_direct_multiplier`. The first Poison hit poisons the enemy: one fixed damage tick every `poison_tick_interval`
## seconds (the hit's damage x the weapon's rarity scale). Hitting a poisoned enemy again adds nothing to the tick.
## Car scripts call Elements.blade_hit(target, base_damage) instead of target.take_hit(base_damage) directly.
## Enemy element lookup order: target's own `enemy_element` property (add `var enemy_element := "Water"` to any
## new enemy script) -> enemy_elements["<script>:<KIND>"] -> enemy_elements["<script>"].
## Room banner: shown automatically for any car scene the game loads (RunManager order included).

const ELEMENT_FIRE := "Fire"
const ELEMENT_WATER := "Water"
const ELEMENT_EARTH := "Earth"
const ELEMENT_FROZEN := "Frozen"
const ELEMENT_POISON := "Poison"
const ItemRarity := preload("res://scripts/item_rarity.gd")
const CheatState := preload("res://scripts/cheats.gd")
const PlayerOvercharge := preload("res://scripts/player_overcharge.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"
const NO_BANNER_SCENES := [
	"res://scenes/hub.tscn",
	"res://scenes/main.tscn",
	"res://scenes/character_select.tscn",
]

## Element of the player's starting weapon (Laser Light Blade).
@export_enum("Fire", "Water", "Earth", "Frozen", "Poison") var starting_weapon_element: String = "Fire":
	set(value):
		starting_weapon_element = value
		_recolor_held_blades() # right away, even while the game is paused
@export_group("Frozen")
## Name of the Frozen element (matches the "Frozen" entry in the element enums of cars / weapons).
@export var frozen_element: String = "Frozen"
## Frozen deals this to Earth, and Fire deals this to Frozen (Water vs Frozen stays neutral).
@export var frozen_advantage_multiplier: float = 1.5
## Chill: movement AND attack speed multiplier at full stacks (scales from 1.0 at 0 stacks to this at freeze_threshold stacks).
@export_range(0.05, 1.0, 0.05) var chill_slow_factor: float = 0.6
## Seconds a Chill stack set lasts (refreshed by each new stack).
@export var chill_duration: float = 3.0
## Chill stacks a Frozen blade slash applies per hit.
@export_range(1, 10) var chill_stacks_per_hit: int = 1
## Chill stacks needed to Freeze a target solid.
@export_range(1, 20) var freeze_threshold: int = 4
## Seconds a frozen target is locked in place.
@export var frozen_stun_duration: float = 1.5
## Extra damage when the Laser Light Blade hits a frozen target (Shatter), added after the element multiplier.
@export var shatter_bonus_damage: float = 2.0
## After thawing, Space Nomad cannot be re-frozen for this many seconds (stops freeze-lock loops).
@export var freeze_immunity_duration: float = 2.0
## Ice Dagger (Rime Dagger): hits needed to freeze a target, by the equipped dagger's rarity (replaces freeze_threshold while
## it is equipped; other Frozen weapons and Space Nomad's own Chill keep freeze_threshold).
@export_range(1, 20) var ice_dagger_freeze_hits_common: int = 7
@export_range(1, 20) var ice_dagger_freeze_hits_uncommon: int = 6
@export_range(1, 20) var ice_dagger_freeze_hits_rare: int = 5
@export_range(1, 20) var ice_dagger_freeze_hits_epic: int = 4
@export_range(1, 20) var ice_dagger_freeze_hits_legend: int = 3
## Seconds a target frozen by the Ice Dagger stays locked in place (other freezes use frozen_stun_duration).
@export var ice_freeze_duration: float = 1.5
## Over Charge regen speed while chilled by cold / cryo hazards (1.0 = unaffected, 0.0 = no regen).
@export_range(0.0, 1.0, 0.05) var chill_overcharge_regen_factor: float = 0.4
## Crisp ice-blue used for Frozen banners and status text (the blade uses blade_color_frozen).
@export var frozen_color: Color = Color(0.55, 0.9, 1.0)
@export var shatter_volume_db: float = -2.0
@export_group("Blade Light Colors")
## Color of the blade glow, slash arc and sweep light per equipped weapon element.
@export var blade_color_fire: Color = Color(1.0, 0.1, 0.05)
@export var blade_color_water: Color = Color(0.05, 0.25, 1.0)
## Rich dark green.
@export var blade_color_earth: Color = Color(0.05, 0.45, 0.14)
## Neon light blue.
@export var blade_color_frozen: Color = Color(0.2, 0.85, 1.0)
@export_group("Earth & Poison")
## Rich dark green for Earth banners, advantage cues and status text (the Earth blade glow uses blade_color_earth).
@export var earth_element_color: Color = Color(0.05, 0.45, 0.14)
## Bright neon green for Poison banners, hit / tick cues, the HIT marker and the Poison blade glow.
@export var poison_element_color: Color = Color(0.35, 1.0, 0.05)
## Direct-hit damage multiplier of a Poison weapon, always used (Poison has no elemental advantage or disadvantage).
@export var poison_direct_multiplier: float = 1.0
## Seconds between Poison damage ticks on a poisoned enemy (further hits stack the damage but do not reset the timer).
@export var poison_tick_interval: float = 2.5
## Poison tick damage = the poisoning hit's damage x this, by the rarity of the weapon that applied it (all 1.0 = flat 1.0x).
@export var poison_rarity_scale_common: float = 1.0
@export var poison_rarity_scale_uncommon: float = 1.2
@export var poison_rarity_scale_rare: float = 1.5
@export var poison_rarity_scale_epic: float = 1.95
@export var poison_rarity_scale_legend: float = 2.3
@export_group("")
@export var elemental_advantage_multiplier: float = 1.5
## Multiplier for neutral / non-advantaged matchups.
@export var elemental_disadvantage_multiplier: float = 1.0
## Seconds the room-entry banner stays fully visible (fade in/out is extra).
@export var room_banner_duration: float = 2.6
@export var room_banner_fade: float = 0.5
@export var room_banner_font_size: int = 40
@export var show_room_banner: bool = true
@export var show_advantage_cue: bool = true

## Dominant element per car scene (file name without .tscn). Edit freely.
@export var car_elements: Dictionary = {
	"level_plane_1": "Earth",
	"jungle_car_1": "Earth",
	"ocean_car_1": "Water",
	"reactor_car_1": "Fire",
	"mirror_car_1": "Earth",
	"treasure_car_1": "Earth",
	"conductor_car_1": "Fire",
	"kart_car_1": "Fire",
	"knight_car_1": "Earth",
}
## Display names per car scene; missing ones are derived from the file name.
@export var car_names: Dictionary = {
	"level_plane_1": "LEVEL PLANE",
	"conductor_car_1": "CONDUCTOR CAR",
	"kart_car_1": "KART CAR",
	"knight_car_1": "KNIGHT CAR",
}
## Element per enemy: "<script>:<KIND>" beats "<script>".
@export var enemy_elements: Dictionary = {
	"jungle_enemy": "Earth",       # Tech Flytrap, Tech Flower, Tech Tick
	"mirror_enemy": "Earth",       # Mimic, Shard, Stalker, Prism Mimic
	"treasure_mimic": "Earth",
	"tutorial_target": "Earth",    # Trial Drone / Idle Tutorial Techno Statue
	"ocean_enemy": "Water",        # Techno Shark, Techno Eel
	"reactor_boss": "Fire",        # Surge
	"conductor_boss": "Fire",      # The Conductor Engine
	"knight_boss": "Earth",      # The Black Knight
	"cryo_enemy": "Frozen",      # Cryo-Tick, Glacier Drone, Permafrost Hound (cryo_car_1 also pushes them per enemy)
	"frost_boss": "Frozen",      # Lord of Snow
}

## Seeded element randomization (RunManager.start_new_run calls randomize_for_seed). Same seed = same elements.
@export var randomize_elements_by_seed: bool = true
## Elements a seed may assign (Frozen / Poison entries are never changed).
@export var seed_element_pool: Array[String] = ["Fire", "Water", "Earth"]
## Car scene -> the enemy script(s) that live in it; they get the car's rolled element so the banner matches.
@export var car_enemy_links: Dictionary = {
	"level_plane_1": ["tutorial_target"],
	"jungle_car_1": ["jungle_enemy"],
	"ocean_car_1": ["ocean_enemy"],
	"reactor_car_1": ["reactor_boss"],
	"mirror_car_1": ["mirror_enemy"],
	"treasure_car_1": ["treasure_mimic"],
	"conductor_car_1": ["conductor_boss"],
	"knight_car_1": ["knight_boss"],
}
var _default_car_elements: Dictionary = {}
var _default_enemy_elements: Dictionary = {}

func randomize_for_seed(run_seed: int) -> void:
	if _default_car_elements.is_empty():
		_default_car_elements = car_elements.duplicate()
		_default_enemy_elements = enemy_elements.duplicate()
	car_elements = _default_car_elements.duplicate()
	enemy_elements = _default_enemy_elements.duplicate()
	if not randomize_elements_by_seed or seed_element_pool.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	var keys: Array = _default_car_elements.keys()
	keys.sort()
	for key in keys:
		if str(_default_car_elements[key]) in [frozen_element, ELEMENT_POISON]:
			continue
		rng.seed = hash("%d:%s" % [run_seed, key])
		var e: String = seed_element_pool[rng.randi() % seed_element_pool.size()]
		car_elements[key] = e
		for en in car_enemy_links.get(key, []):
			if enemy_elements.has(en) and str(enemy_elements[en]) != frozen_element:
				enemy_elements[en] = e

var _font: Font
var _layer: CanvasLayer
var _box: VBoxContainer
var _label: Label
var _element_label: Label
var _count_label: Label
var _tween: Tween
var _last_banner_scene: Node  # banner shows once per loaded scene instance (not on every root child, e.g. blade SFX players)

func _ready() -> void:
	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font
	_layer = CanvasLayer.new()
	_layer.layer = 18
	add_child(_layer)
	_box = VBoxContainer.new()
	_box.anchor_left = 0.0
	_box.anchor_right = 1.0
	_box.offset_top = 115.0
	_box.offset_bottom = 215.0
	_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	_box.add_theme_constant_override("separation", 4)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.modulate.a = 0.0
	_layer.add_child(_box)
	_label = _make_line(room_banner_font_size)
	_element_label = _make_line(maxi(room_banner_font_size - 12, 16))
	_count_label = _make_line(maxi(room_banner_font_size - 12, 16))
	_count_label.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	get_tree().root.child_entered_tree.connect(_on_root_child_entered)
	_init_frozen()

func _make_line(size: int) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font != null:
		l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_box.add_child(l)
	return l

# ---------------------------------------------------------------- damage

func element_color(element: String) -> Color:
	match element:
		ELEMENT_FIRE: return Color(1.0, 0.2, 0.15)
		ELEMENT_WATER: return Color(0.25, 0.55, 1.0)
		ELEMENT_EARTH: return earth_element_color
		ELEMENT_FROZEN: return frozen_color
		ELEMENT_POISON: return poison_element_color
	return Color(0.9, 0.9, 0.9)

## True when `attacker` beats `defender` in the triangle.
func has_advantage(attacker: String, defender: String) -> bool:
	return (attacker == ELEMENT_FIRE and defender == ELEMENT_EARTH) \
		or (attacker == ELEMENT_EARTH and defender == ELEMENT_WATER) \
		or (attacker == ELEMENT_WATER and defender == ELEMENT_FIRE) \
		or (attacker == frozen_element and defender == ELEMENT_EARTH) \
		or (attacker == ELEMENT_FIRE and defender == frozen_element)

func get_multiplier(attacker: String, defender: String) -> float:
	if has_advantage(attacker, defender):
		if attacker == frozen_element or defender == frozen_element:
			return frozen_advantage_multiplier
		return elemental_advantage_multiplier
	return elemental_disadvantage_multiplier

## Element of an enemy / target node ("" if untagged).
## A target with `element_neutral = true` (e.g. the You boss) takes no elemental effect from anything: no 1.5x triangle,
## no Chill / Freeze / Shatter, no Poison.
func is_neutral(target: Node) -> bool:
	return target != null and is_instance_valid(target) and target.get("element_neutral") == true

func get_enemy_element(target: Node) -> String:
	if target == null:
		return ""
	var own = target.get("enemy_element")
	if own is String and own != "":
		return own
	var scr := target.get_script() as Script
	if scr == null:
		return ""
	var key := scr.resource_path.get_file().get_basename()
	var kind = target.get("kind")
	if kind is int:
		var consts := scr.get_script_constant_map()
		if consts.has("Kind") and consts["Kind"] is Dictionary:
			var kmap: Dictionary = consts["Kind"]
			for nm in kmap:
				if kmap[nm] == kind and enemy_elements.has("%s:%s" % [key, nm]):
					return str(enemy_elements["%s:%s" % [key, nm]])
	return str(enemy_elements.get(key, ""))

## Replacement for `target.take_hit(base_damage)` for the player's weapon. Returns the damage dealt.
## A Laser Light Blade hit has just been applied (relics listen here; nothing in this file depends on it).
signal blade_hit_landed(target: Node, damage: float)

func blade_hit(target: Node, base_damage: float) -> float:
	var def := get_enemy_element(target)
	var neutral := is_neutral(target)
	var poison := starting_weapon_element == ELEMENT_POISON and not neutral # Poison: fixed direct multiplier + stacking damage-over-time
	var mult := 1.0 if neutral else (poison_direct_multiplier if poison else get_multiplier(starting_weapon_element, def))
	var dmg := base_damage * mult * (1.0 + ItemRarity.total("damage_bonus") / 100.0) # armor/weapon rarity bonus
	var poison_hit_damage := dmg # the Poison tick base (before Shatter / cheats)
	var shatter := is_frozen(target) # striking a frozen target = Shatter (bonus damage + ice burst)
	if shatter:
		dmg += shatter_bonus_damage
	if CheatState.cheat_one_punch_man:
		dmg = CheatState.one_punch_damage_value # 1 Punch Man cheat: instant KO, hit flash/audio/chips still run via take_hit
	var center := Vector3.ZERO
	if show_advantage_cue and mult > 1.0 and not poison and target is Node3D and target.has_method("get_hit_center"):
		center = target.call("get_hit_center")
	var hit_pos := Vector3.ZERO
	if target is Node3D and target.has_method("get_hit_center"):
		hit_pos = target.call("get_hit_center")
	if shatter:
		_thaw(target) # unlock before take_hit so a lethal hit plays its normal death
	target.call("take_hit", dmg)
	if shatter:
		_spawn_shatter(hit_pos, dmg)
	elif starting_weapon_element == frozen_element:
		chill_target(target, chill_stacks_per_hit) # Frozen blade slashes apply Chill
	if poison:
		poison_target(target, poison_hit_damage)
	if show_advantage_cue and mult > 1.0 and not poison and target is Node3D:
		_spawn_cue(target as Node3D, center, def)
	blade_hit_landed.emit(target, dmg)
	return dmg

## Staff & Scroll spells (spell_system.gd): one spell bolt hitting `target`. Same advantage multiplier as the blade
## (Water on Fire = 1.5x) and the same Shatter on a frozen target. A Water spell that hits a Frost enemy, or one that is
## already Chilled, marks it and adds Chill stacks, so repeated hits Freeze it through chill_target(). Returns the damage dealt.
func spell_hit(target: Node, base_damage: float, spell_element: String, chill_stacks: int = 1) -> float:
	if target == null or not is_instance_valid(target) or not target.has_method("take_hit"):
		return 0.0
	var def := get_enemy_element(target)
	var mult := 1.0 if is_neutral(target) else get_multiplier(spell_element, def)
	var dmg := base_damage * mult
	var shatter := is_frozen(target)
	if shatter:
		dmg += shatter_bonus_damage
	if CheatState.cheat_one_punch_man:
		dmg = CheatState.one_punch_damage_value
	var hit_pos := Vector3.ZERO
	if target is Node3D:
		hit_pos = (target as Node3D).global_position + Vector3(0.0, 0.9, 0.0)
		if target.has_method("get_hit_center"):
			hit_pos = target.call("get_hit_center")
	var was_chilled := _status.has(target.get_instance_id())
	if shatter:
		_thaw(target) # unlock before take_hit so a lethal hit plays its normal death
	target.call("take_hit", dmg)
	if shatter:
		_spawn_shatter(hit_pos, dmg)
	elif spell_element == frozen_element and chill_stacks > 0 and is_instance_valid(target): # chill_stacks 0 = Frost cast by a non-honing staff: damage only
		chill_target(target, chill_stacks_per_hit) # Frost spell = a Frozen weapon hit: standard Chill / Freeze + frozen look
	elif spell_element == ELEMENT_WATER and (def == frozen_element or was_chilled) and is_instance_valid(target):
		if not was_chilled:
			_float_text(hit_pos + Vector3(0.0, 1.2, 0.0), "MARKED", frozen_color)
		chill_target(target, chill_stacks)
	if show_advantage_cue and mult > 1.0:
		_float_text(hit_pos + Vector3(0.0, 0.9, 0.0), "%s > %s  x%.1f" % [spell_element.to_upper(), def.to_upper(), mult], element_color(spell_element))
	return dmg

## Seconds the Lightning spell's shock holds an enemy still.
@export var shock_stun_duration: float = 0.3
var _shocked: Dictionary = {} # target instance id -> {node, until}

## Lightning spell shock: holds an enemy still for `duration` seconds (default shock_stun_duration) under circling stun stars.
## Frozen targets, bosses and freeze-immune enemies are not stunned.
func shock_target(target: Node, duration: float = -1.0) -> void:
	if target == null or not is_instance_valid(target) or target.get("alive") == false or is_frozen(target):
		return
	var scr := target.get_script() as Script
	if target.get("freeze_immune") == true or (scr != null and scr.resource_path.get_file().contains("boss")):
		return
	var dur := shock_stun_duration if duration < 0.0 else duration
	if dur <= 0.0:
		return
	var id := target.get_instance_id()
	var until := Time.get_ticks_msec() + int(dur * 1000.0)
	if _shocked.has(id):
		_shocked[id]["until"] = maxi(int(_shocked[id]["until"]), until)
		return
	_shocked[id] = {"node": target, "until": until}
	target.set_process(false)
	target.set_physics_process(false)
	if target is Node3D:
		_shock_stars(target as Node3D, dur)

func _tick_shock(now: int) -> void:
	for id in _shocked.keys():
		var n = _shocked[id]["node"]
		if not is_instance_valid(n):
			_shocked.erase(id)
			continue
		if now >= int(_shocked[id]["until"]) or n.get("alive") == false:
			_shocked.erase(id)
			if not is_frozen(n): # a target frozen meanwhile stays locked until it thaws
				n.set_process(true)
				n.set_physics_process(true)

## The Hivemind car's circling yellow stun stars over a shocked enemy.
func _shock_stars(target: Node3D, duration: float) -> void:
	var hive: Script = load("res://scripts/hivemind_enemy.gd")
	if hive == null:
		return
	if hive.get("_star_mesh") == null:
		hive.call("_make_star")
	var mesh := hive.get("_star_mesh") as Mesh
	if mesh == null:
		return
	var ring := Node3D.new()
	ring.name = "ShockStars"
	ring.top_level = true
	target.add_child(ring)
	var top := target.global_position + Vector3(0.0, 1.9, 0.0)
	if target.has_method("get_hit_center"):
		top = (target.call("get_hit_center") as Vector3) + Vector3(0.0, 0.95, 0.0)
	ring.global_position = top
	for i in 3:
		var star := MeshInstance3D.new()
		star.mesh = mesh
		star.material_override = hive.get("_star_mat") as Material
		var a := TAU * float(i) / 3.0
		star.position = Vector3(cos(a) * 0.35, 0.0, sin(a) * 0.35)
		ring.add_child(star)
	var tw := ring.create_tween()
	tw.tween_property(ring, "rotation:y", TAU * maxf(duration, 0.1) * 1.5, maxf(duration, 0.1))
	tw.tween_callback(ring.queue_free)

func _spawn_cue(target: Node3D, center: Vector3, def: String) -> void:
	if not is_instance_valid(target) or not target.is_inside_tree():
		return
	var l := Label3D.new()
	l.text = "%s > %s  x%.1f" % [starting_weapon_element.to_upper(), def.to_upper(), elemental_advantage_multiplier]
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0012
	l.font_size = 28
	l.outline_size = 10
	l.modulate = element_color(starting_weapon_element)
	if _font != null:
		l.font = _font
	target.get_tree().current_scene.add_child(l)
	l.global_position = center + Vector3(0, 0.9, 0)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "global_position:y", l.global_position.y + 1.0, 0.8)
	tw.tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)
	# Brief tint on the target's meshes' hit flash is left to each enemy; the label is the advantage cue.

# ---------------------------------------------------------------- room banner

func _on_root_child_entered(node: Node) -> void:
	if node == self or node is Window or node == _layer:
		return
	_check_scene.call_deferred()

func _check_scene() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var scene := get_tree().current_scene
	if scene == null or not show_room_banner:
		return
	if scene == _last_banner_scene:
		return
	var path := scene.scene_file_path
	if path == "" or NO_BANNER_SCENES.has(path):
		return
	_last_banner_scene = scene
	var key := path.get_file().get_basename()
	var element := str(car_elements.get(key, ""))
	if element == "":
		element = _dominant_enemy_element()
	show_banner(str(car_names.get(key, _derive_name(key))), element)

func _derive_name(key: String) -> String:
	var parts := key.split("_")
	var out: Array[String] = []
	for p in parts:
		if not p.is_valid_int():
			out.append(p.to_upper())
	if out.size() > 0 and out[-1] != "PLANE" and out[-1] != "CAR":
		out.append("CAR")
	return " ".join(out)

func _dominant_enemy_element() -> String:
	var counts := {}
	for n in get_tree().get_nodes_in_group("blade_target"):
		var e := get_enemy_element(n)
		if e != "":
			counts[e] = int(counts.get(e, 0)) + 1
	var best := ""
	var best_n := 0
	for e in counts:
		if counts[e] > best_n:
			best = e
			best_n = counts[e]
	return best

## Public API: any car (e.g. new ones) can call Elements.show_banner("FROST CAR", "Water") or register in car_elements.
func show_banner(car_name: String, element: String) -> void:
	_label.text = CheatState.display_name(car_name)
	_label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	_element_label.text = ("ELEMENT: %s" % element.to_upper()) if element != "" else ""
	_element_label.visible = element != ""
	var rm := get_node_or_null("/root/RunManager")
	var n: int = int(rm.get("cars_entered")) if rm != null and rm.get("run_active") == true else 0
	_count_label.text = "CAR %d" % n
	_count_label.visible = n > 0
	_element_label.add_theme_color_override("font_color", element_color(element))
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_box.modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(_box, "modulate:a", 1.0, room_banner_fade)
	_tween.tween_interval(room_banner_duration)
	_tween.tween_property(_box, "modulate:a", 0.0, room_banner_fade)


# ---------------------------------------------------------------- Frozen: Chill / Freeze / Shatter

var player_chill_stacks: int = 0
var _status: Dictionary = {}  # target instance id -> {node, stacks, until, frozen_until, immune_until, base_speed}
var _chill_mat: StandardMaterial3D
var _frozen_mat: StandardMaterial3D
var _sfx: AudioStreamPlayer
var _shatter_stream: AudioStreamWAV
var _player_chill_until_msec: int = 0
var _player_frozen_until_msec: int = 0
var _player_freeze_immune_until_msec: int = 0
var _blade_light: OmniLight3D
var _sync_cd: float = 0.0

func _init_frozen() -> void:
	_chill_mat = _overlay_mat(Color(0.55, 0.85, 1.0, 0.28), 0.8)
	_frozen_mat = _overlay_mat(Color(0.88, 0.97, 1.0, 0.62), 1.6)
	_sfx = AudioStreamPlayer.new()
	add_child(_sfx)

func _overlay_mat(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.roughness = 0.1
	m.emission_enabled = true
	m.emission = Color(c.r, c.g, c.b)
	m.emission_energy_multiplier = energy
	return m

## Movement / attack-speed multiplier for a number of Chill stacks (threshold < 0 = freeze_threshold).
func _factor_for(stacks: int, threshold: int = -1) -> float:
	var t := freeze_threshold if threshold < 0 else threshold
	return lerpf(1.0, chill_slow_factor, clampf(float(stacks) / maxf(float(t), 1.0), 0.0, 1.0))

## Rarity tier (0 Common .. 4 Legendary) of the equipped Ice Dagger (Rime Dagger), or -1 when it is not the equipped weapon.
func ice_dagger_tier() -> int:
	if not Engine.has_meta(ItemRarity.INVENTORY_META_KEY):
		return -1
	var st: Variant = Engine.get_meta(ItemRarity.INVENTORY_META_KEY)
	if not (st is Dictionary):
		return -1
	var w: Variant = (st as Dictionary).get("equipped_weapon", {})
	if not (w is Dictionary):
		return -1
	var eq := w as Dictionary
	if str(eq.get("element", "")) != frozen_element or not str(eq.get("id", "")).begins_with("weapon_rime_dagger"):
		return -1
	return clampi(int(eq.get("rarity", 0)), 0, 4)

## Hits needed to freeze an enemy with the equipped weapon: the Ice Dagger's per-rarity count, else freeze_threshold.
func enemy_freeze_threshold() -> int:
	match ice_dagger_tier():
		0: return maxi(ice_dagger_freeze_hits_common, 1)
		1: return maxi(ice_dagger_freeze_hits_uncommon, 1)
		2: return maxi(ice_dagger_freeze_hits_rare, 1)
		3: return maxi(ice_dagger_freeze_hits_epic, 1)
		4: return maxi(ice_dagger_freeze_hits_legend, 1)
	return freeze_threshold

func is_frozen(target: Node) -> bool:
	if target == null or not is_instance_valid(target) or is_neutral(target):
		return false
	var st: Dictionary = _status.get(target.get_instance_id(), {})
	return not st.is_empty() and Time.get_ticks_msec() < int(st["frozen_until"])

## Adds Chill stacks to an enemy (slows its `move_speed`). Reaching enemy_freeze_threshold() freezes it for `frozen_stun_duration`
## (Ice Dagger: its rarity's hit count, frozen for `ice_freeze_duration`).
## Targets with `freeze_immune = true` (e.g. the Lord of Snow) are chilled but never frozen.
func chill_target(target: Node, stacks: int = 1) -> void:
	if stacks <= 0 or target == null or not is_instance_valid(target) or is_neutral(target):
		return
	if target.get("alive") == false:
		return
	var now := Time.get_ticks_msec()
	var id := target.get_instance_id()
	var st: Dictionary = _status.get(id, {})
	if st.is_empty():
		st = {"node": target, "stacks": 0, "until": 0, "frozen_until": 0, "immune_until": 0, "base_speed": -1.0}
		var ms = target.get("move_speed")
		if ms is float:
			st["base_speed"] = ms
		_status[id] = st
		_set_overlay(target, _chill_mat)
	if now < int(st["frozen_until"]):
		return
	var threshold := enemy_freeze_threshold()
	st["stacks"] = int(st["stacks"]) + stacks
	st["until"] = now + int(chill_duration * 1000.0)
	if int(st["stacks"]) >= threshold:
		if target.get("freeze_immune") == true or now < int(st["immune_until"]):
			st["stacks"] = maxi(threshold - 1, 0)
		else:
			_freeze(target, st, now, ice_freeze_duration if ice_dagger_tier() >= 0 else frozen_stun_duration)
			return
	if float(st["base_speed"]) >= 0.0:
		target.set("move_speed", float(st["base_speed"]) * _factor_for(int(st["stacks"]), threshold))

func _freeze(target: Node, st: Dictionary, now: int, duration: float) -> void:
	st["frozen_until"] = now + int(maxf(duration, 0.05) * 1000.0)
	st["immune_until"] = int(st["frozen_until"]) + int(freeze_immunity_duration * 1000.0)
	st["stacks"] = 0
	target.set_process(false)  # locks movement / attacks in place; blade_target group + take_hit keep working
	target.set_physics_process(false)
	_set_overlay(target, _frozen_mat)
	if target is Node3D:
		var pos := (target as Node3D).global_position + Vector3(0.0, 1.6, 0.0)
		if target.has_method("get_hit_center"):
			pos = (target.call("get_hit_center") as Vector3) + Vector3(0.0, 0.9, 0.0)
		_float_text(pos, "FROZEN", frozen_color)
	_play_ice(1.5, -8.0)

## Ends all Chill / Freeze on a target (called on thaw, shatter, expiry and death).
func _thaw(target: Node) -> void:
	if target == null or not is_instance_valid(target):
		return
	var id := target.get_instance_id()
	var st: Dictionary = _status.get(id, {})
	if st.is_empty():
		return
	_release(target, st)

func _release(target: Node, st: Dictionary) -> void:
	_status.erase(target.get_instance_id())
	target.set_process(true)
	target.set_physics_process(true)
	_set_overlay(target, null)
	if float(st["base_speed"]) >= 0.0:
		target.set("move_speed", float(st["base_speed"]))

func _set_overlay(node: Node, mat: Material) -> void:
	for m in node.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).material_overlay = mat

func _process(delta: float) -> void:
	var now := Time.get_ticks_msec()
	for id in _status.keys():
		var st: Dictionary = _status[id]
		var n = st["node"]
		if not is_instance_valid(n):
			_status.erase(id)
			continue
		var fu := int(st["frozen_until"])
		if n.get("alive") == false or (fu > 0 and now >= fu) or (fu == 0 and now >= int(st["until"])):
			_release(n, st)
	if now > _player_chill_until_msec:
		player_chill_stacks = 0
	_tick_poison(delta)
	_tick_shock(now)
	_sync_cd -= delta
	if _sync_cd <= 0.0:
		_sync_cd = 0.4
		_sync_blade_visuals()

# ---------------------------------------------------------------- Frozen: player-side Chill

## Cold hit / hazard on Space Nomad: adds Chill stacks (slows movement + attack speed, slows Over Charge regen).
## At `freeze_threshold` stacks Space Nomad is frozen for `frozen_stun_duration` (then immune for `freeze_immunity_duration`).
func chill_player(player: Node3D, stacks: int = 1) -> void:
	if stacks <= 0 or player == null or not is_instance_valid(player):
		return
	var now := Time.get_ticks_msec()
	if now > _player_chill_until_msec:
		player_chill_stacks = 0
	if now < _player_frozen_until_msec:
		return
	player_chill_stacks += stacks
	_player_chill_until_msec = now + int(chill_duration * 1000.0)
	PlayerOvercharge.apply_regen_multiplier(chill_overcharge_regen_factor, chill_duration)
	if player_chill_stacks >= freeze_threshold:
		if now < _player_freeze_immune_until_msec:
			player_chill_stacks = maxi(freeze_threshold - 1, 0)
		else:
			_player_chill_until_msec = 0
			_player_frozen_until_msec = now + int(frozen_stun_duration * 1000.0)
			_player_freeze_immune_until_msec = _player_frozen_until_msec + int(freeze_immunity_duration * 1000.0)
			player_chill_stacks = 0
			if player.has_method("apply_slow"):
				player.call("apply_slow", 0.05, frozen_stun_duration)
				player.set("_slow_until_msec", _player_frozen_until_msec)  # cap the lock to the stun time, not the longest chill
			_float_text(player.global_position + Vector3(0.0, 2.3, 0.0), "FROZEN!", Color(0.9, 0.98, 1.0))
			_play_ice(1.3, -6.0)
			return
	if player.has_method("apply_slow"):
		player.call("apply_slow", _factor_for(player_chill_stacks), chill_duration)
	_float_text(player.global_position + Vector3(0.0, 2.3, 0.0), "CHILL x%d" % player_chill_stacks, frozen_color)

## Multiplier on a car's blade_attack_cooldown (>= 1.0 while Space Nomad is chilled -> slower attacks).
func attack_cooldown_mult() -> float:
	var now := Time.get_ticks_msec()
	if now < _player_frozen_until_msec:
		return 3.0
	if now < _player_chill_until_msec:
		return clampf(1.0 / _factor_for(player_chill_stacks), 1.0, 3.0)
	return 1.0

# ---------------------------------------------------------------- Frozen: visuals / audio

## Blade light color for the equipped weapon element (visual only, no effect on damage).
func blade_light_color() -> Color:
	match starting_weapon_element:
		ELEMENT_WATER: return blade_color_water
		ELEMENT_EARTH: return blade_color_earth
		ELEMENT_POISON: return poison_element_color
	if starting_weapon_element == frozen_element:
		return blade_color_frozen
	return blade_color_fire

## blade_light_color() as a linear shader vec3 (slash arc + blade edge glow).
func slash_tint() -> Vector3:
	var c := blade_light_color().srgb_to_linear()
	return Vector3(c.r, c.g, c.b)

## Recolours a car's "HIT" marker label (ice-white for a Frozen weapon, neon green for Poison, original colour otherwise).
func sync_hit_marker(label: Control) -> void:
	if label == null:
		return
	if not label.has_meta("el_orig_color"):
		label.set_meta("el_orig_color", label.get_theme_color("font_color"))
	var c: Color = label.get_meta("el_orig_color")
	if starting_weapon_element == frozen_element:
		c = Color(0.85, 0.97, 1.0)
	elif starting_weapon_element == ELEMENT_POISON:
		c = poison_element_color
	label.add_theme_color_override("font_color", c)

## Keeps the held blade's edge light + plasma glow in sync with the equipped weapon element.
func _sync_blade_visuals() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	if _blade_light == null or not is_instance_valid(_blade_light):
		_blade_light = scene.find_child("LaserEdgeLight", true, false) as OmniLight3D
		if _blade_light == null:
			return
	_tint_blade(_blade_light)

## Recolors the held blade as soon as the weapon element changes (a just-replaced blade may still exist until the frame ends).
func _recolor_held_blades() -> void:
	if not is_inside_tree() or get_tree().current_scene == null:
		return
	for n in get_tree().current_scene.find_children("LaserEdgeLight", "OmniLight3D", true, false):
		_tint_blade(n as OmniLight3D)

func _tint_blade(light: OmniLight3D) -> void:
	light.light_color = blade_light_color()
	var holder := light.get_parent()
	if holder == null:
		return
	for n in holder.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var sm := mi.get_surface_override_material(s) as ShaderMaterial
			if sm != null:
				sm.set_shader_parameter("glow_color", slash_tint())

func _float_text(pos: Vector3, text: String, col: Color) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0012
	l.font_size = 30
	l.outline_size = 10
	l.modulate = col
	if _font != null:
		l.font = _font
	scene.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "global_position:y", pos.y + 1.0, 0.8)
	tw.tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)

func _spawn_shatter(pos: Vector3, dmg: float) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 44
	p.lifetime = 0.7
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.5
	p.gravity = Vector3(0.0, -9.0, 0.0)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.1, 0.1)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(0.8, 0.96, 1.0)
	qm.material = mat
	p.mesh = qm
	scene.add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)
	_float_text(pos + Vector3(0.0, 0.8, 0.0), "SHATTER! %d" % int(round(dmg)), Color(0.85, 0.98, 1.0))
	_play_ice(1.0, shatter_volume_db)

## Glassy crack generated in code (no audio asset needed).
func _play_ice(pitch: float, volume_db: float) -> void:
	if _sfx == null:
		return
	if _shatter_stream == null:
		var rate := 22050
		var n := int(rate * 0.35)
		var data := PackedByteArray()
		data.resize(n * 2)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for i in n:
			var t := float(i) / rate
			var env := exp(-t * 14.0)
			var tone := sin(TAU * (2600.0 + 1800.0 * sin(t * 90.0)) * t)
			var s := clampf((rng.randf_range(-1.0, 1.0) * 0.6 + tone * 0.4) * env, -1.0, 1.0)
			data.encode_s16(i * 2, int(s * 30000.0))
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.mix_rate = rate
		w.stereo = false
		w.data = data
		_shatter_stream = w
	_sfx.stream = _shatter_stream
	_sfx.pitch_scale = pitch
	_sfx.volume_db = volume_db
	_sfx.play()


# ---------------------------------------------------------------- Poison: stacking damage-over-time

var _poison: Dictionary = {}  # target instance id -> {node, base, mult, t, fx}
var _poison_quad: QuadMesh

## Rarity tier (0 Common .. 4 Legendary) of the equipped weapon (0 when none is equipped, e.g. the starting blade).
func equipped_weapon_tier() -> int:
	if not Engine.has_meta(ItemRarity.INVENTORY_META_KEY):
		return 0
	var st: Variant = Engine.get_meta(ItemRarity.INVENTORY_META_KEY)
	if not (st is Dictionary):
		return 0
	var w: Variant = (st as Dictionary).get("equipped_weapon", {})
	if not (w is Dictionary):
		return 0
	return clampi(int((w as Dictionary).get("rarity", 0)), 0, 4)

## poison_rarity_scale_* for a rarity tier (0 Common .. 4 Legendary).
func poison_rarity_scale(tier: int) -> float:
	match tier:
		1: return poison_rarity_scale_uncommon
		2: return poison_rarity_scale_rare
		3: return poison_rarity_scale_epic
		4: return poison_rarity_scale_legend
	return poison_rarity_scale_common

## Current Poison tick damage on a target (0 if it is not poisoned).
func poison_tick_damage(target: Node) -> float:
	if target == null or not is_instance_valid(target):
		return 0.0
	var st: Dictionary = _poison.get(target.get_instance_id(), {})
	return 0.0 if st.is_empty() else float(st["base"]) * float(st["mult"])

## Poisons an enemy: one fixed tick of `hit_damage` x the rarity scale of `tier` (-1 = the equipped weapon's rarity) every
## poison_tick_interval seconds until it dies. Hitting an already poisoned enemy changes nothing (no stacking, no timer reset).
func poison_target(target: Node, hit_damage: float, tier: int = -1) -> void:
	if target == null or not is_instance_valid(target) or not target.has_method("take_hit") or is_neutral(target):
		return
	if target.get("alive") == false:
		return
	var id := target.get_instance_id()
	if _poison.has(id):
		return
	var t := equipped_weapon_tier() if tier < 0 else tier
	_poison[id] = {"node": target, "base": hit_damage, "mult": poison_rarity_scale(t), "t": maxf(poison_tick_interval, 0.1), "fx": _spawn_poison_fx(target)}
	_float_text(_poison_pos(target), "POISONED", poison_element_color)

## Ticks every poisoned enemy. A tick goes through the enemy's own take_hit (hit flash, death, Data Chips) but plays no
## HIT marker sound; the cue is a neon-green burst + damage number.
func _tick_poison(delta: float) -> void:
	for id in _poison.keys():
		var st: Dictionary = _poison[id]
		var n = st["node"]
		if not is_instance_valid(n) or n.get("alive") == false:
			_end_poison(id)
			continue
		var fx = st["fx"]
		if fx != null and is_instance_valid(fx) and n is Node3D:
			(fx as Node3D).global_position = _poison_center(n)
		st["t"] = float(st["t"]) - delta
		if float(st["t"]) > 0.0:
			continue
		st["t"] = float(st["t"]) + maxf(poison_tick_interval, 0.1)
		var dmg := float(st["base"]) * float(st["mult"])
		var pos := _poison_pos(n)
		n.call("take_hit", dmg)
		_poison_burst(pos - Vector3(0.0, 0.9, 0.0))
		_float_text(pos, "POISON %d" % int(round(dmg)), poison_element_color)
		if not is_instance_valid(n) or n.get("alive") == false:
			_end_poison(id)

func _end_poison(id: int) -> void:
	var st: Dictionary = _poison.get(id, {})
	_poison.erase(id)
	if st.is_empty():
		return
	var fx = st["fx"]
	if fx != null and is_instance_valid(fx):
		(fx as CPUParticles3D).emitting = false
		get_tree().create_timer(1.2).timeout.connect((fx as Node).queue_free)

func _poison_center(target: Node) -> Vector3:
	if target.has_method("get_hit_center"):
		return target.call("get_hit_center")
	if target is Node3D:
		return (target as Node3D).global_position + Vector3(0.0, 1.0, 0.0)
	return Vector3.ZERO

func _poison_pos(target: Node) -> Vector3:
	return _poison_center(target) + Vector3(0.0, 0.9, 0.0)

func _poison_mesh() -> QuadMesh:
	if _poison_quad == null:
		_poison_quad = QuadMesh.new()
		_poison_quad.size = Vector2(0.09, 0.09)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		_poison_quad.material = mat
	return _poison_quad

func _poison_ramp() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(poison_element_color, 0.95))
	g.set_color(1, Color(poison_element_color, 0.0))
	return g

## Neon-green wisps that follow a poisoned enemy (kept in the scene, not under the enemy, so enemy nodes stay untouched).
func _spawn_poison_fx(target: Node) -> CPUParticles3D:
	var scene := get_tree().current_scene
	if scene == null or not (target is Node3D):
		return null
	var p := CPUParticles3D.new()
	p.amount = 12
	p.lifetime = 1.1
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.45
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 0.9
	p.gravity = Vector3.ZERO
	p.color_ramp = _poison_ramp()
	p.mesh = _poison_mesh()
	scene.add_child(p)
	p.global_position = _poison_center(target)
	p.emitting = true
	return p

func _poison_burst(pos: Vector3) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 26
	p.lifetime = 0.6
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0.0, -2.0, 0.0)
	p.color_ramp = _poison_ramp()
	p.mesh = _poison_mesh()
	scene.add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)
