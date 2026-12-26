extends Node3D
## Magic Shop car: a riveted arched train car turned bazaar stall. Patched canvas tarps sag overhead around a floating cyan rune
## ring, lanterns hang between them and patterned rugs cover the deck. Left wall: wooden rack with the six real staves
## (StaffModels), cubby shelf with all ten scrolls and an alchemy table. Right wall: patchwork tent over a wooden counter with
## the hooded merchant, crystal jars, a brass register, the totems for sale and potion shelves. EXIT gate at the far end.
## Walk up to the rack, the scroll shelf or the counter and press E: the camera glides in on one ware at a time
## (A/D browse, E buy, Q back). Stock, prices and buying live in ShopManager (export group "Magic Shop").
## Everything is built in code; furniture is the project's assets/furniture models, the merchant a rigged Mixamo character.

const HealthHUDScript := preload("res://scripts/health_hud.gd")
const SpellSystem := preload("res://scripts/spell_system.gd")
const StaffModels := preload("res://scripts/staff_models.gd")
const RemedyChips := preload("res://scripts/data_chips.gd")
const RemedyHealth := preload("res://scripts/player_health.gd")
const RemedyStims := preload("res://scripts/stim_packs.gd")
const RemedySfx := preload("res://scripts/shop_purchase_sfx.gd")
const TentPass := preload("res://scripts/magic_shop_tent.gd") # medieval pavilion pass: canopy, hoops, valance, drapes, tapestry
const MixamoModel := preload("res://scripts/mixamo_model.gd")
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const RelicDefs := preload("res://scripts/relics_poc/relic_defs.gd")
const FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf" # same plain sign font as the other shops
const FURNITURE := "res://assets/furniture/"
const MERCHANT_LIB := "res://assets/pirate/crew/ganfaul.res" # Mixamo "Ganfaul" (robed old mage) + clip library with an idle
const STATUE_MODEL := "res://assets/hub/techno_statue.glb" # fallback merchant when the rigged one is missing

const HALF_W := 5.0
const Z_MIN := -15.0
const Z_MAX := 15.0
const HEIGHT := 5.0
const ARCH_Y := 2.9 # where the straight wall ends and the arch starts
const EXIT_Z := -13.6
const LEFT_X := -4.95 # left wall furniture line
const COUNTER_X := 2.75
const COUNTER_Z := 0.5
const COUNTER_TOP := 1.0

@export var hub_scene_path: String = "res://scenes/hub.tscn"
## Car entered when the EXIT is walked into (RunManager overrides this per run). Empty = back to the hub.
@export var next_level_scene: String = ""
@export var exit_transition_delay: float = 0.65
@export var player_start: Vector3 = Vector3(0.0, 0.05, 11.0)

@export_group("Graphics Pass")
## Master switch and quality tier (0 off, 1 low, 2 medium, 3 high) for the whole Graphics Pass on this car (graphics_kit.gd).
@export var graphics_pass_enabled: bool = true
@export_range(0, 3) var graphics_quality_tier: int = 2
@export_range(0.0, 1.0, 0.01) var color_grade_strength: float = 0.7
@export_range(0.0, 1.5, 0.05) var god_ray_strength: float = 0.6
## Scales the soft violet light-shaft haze (volumetric fog, Forward+ only). 0 = none.
@export_range(0.0, 3.0, 0.05) var volumetric_fog_scale: float = 1.0
@export_range(0.0, 2.0, 0.05) var foliage_density: float = 1.0
@export_range(0.0, 2.0, 0.05) var procedural_detail_density: float = 1.0
@export_range(0, 99999) var procedural_seed: int = 1337
@export_range(0.0, 2.0, 0.05) var ambient_particle_amount: float = 1.0
@export_range(0.0, 2.0, 0.05) var emissive_fake_light_strength: float = 0.5
@export_range(0.0, 1.0, 0.01) var enemy_rim_strength: float = 0.5
@export_range(0.0, 1.0, 0.01) var enemy_sss_strength: float = 0.3
@export_range(0.5, 3.0, 0.05) var enemy_emissive_scale: float = 1.3
@export_range(0.0, 1.0, 0.01) var enemy_particle_amount: float = 0.5
@export_range(0.0, 1.5, 0.05) var bloom_cap_on_telegraphs: float = 0.4

@export_group("Lighting")
@export var ambient_color: Color = Color(0.42, 0.36, 0.5)
@export_range(0.0, 2.0, 0.01) var ambient_energy: float = 0.5
@export_range(0.0, 0.05, 0.001) var fog_density: float = 0.006
@export var lantern_color: Color = Color(1.0, 0.72, 0.38)
@export_range(0.0, 6.0, 0.05) var lantern_light_energy: float = 1.7
@export_range(1.0, 14.0, 0.1) var lantern_light_range: float = 8.0
@export_range(0.0, 10.0, 0.1) var lantern_sway_degrees: float = 2.2
@export var rune_color: Color = Color(0.25, 0.95, 1.0)

## How fast the stars slide past the side windows (0 = still; negative = the other way) and how much slower the far layer moves.
@export_range(-1.0, 1.0, 0.01) var window_star_speed: float = 0.12
@export_range(0.0, 1.0, 0.01) var window_star_far_ratio: float = 0.35

@export_group("Rune Ring")
@export var rune_ring_position: Vector3 = Vector3(0.0, 3.75, 0.0)
@export_range(0.4, 3.0, 0.05) var rune_ring_radius: float = 1.45
@export_range(-90.0, 90.0, 1.0) var rune_ring_spin_speed: float = 14.0
@export_range(0.0, 0.4, 0.01) var rune_ring_bob_height: float = 0.07
@export_range(0.0, 8.0, 0.05) var rune_ring_light_energy: float = 2.2

@export_group("Canvas Tarps")
@export var tarp_color: Color = Color(0.66, 0.58, 0.45)
## How far the middle of each tarp hangs below its edges (metres).
@export_range(0.0, 1.6, 0.02) var tarp_sag: float = 0.7
@export_range(2.5, 4.6, 0.05) var tarp_edge_height: float = 3.75

@export_group("Remedy Box")
## Open box of vials on the stall counter: press E for full health and every HP Stim-Pack.
@export var remedy_box_enabled: bool = true
## Where it sits along the counter (metres from the counter's middle, towards the entry door).
@export var remedy_box_counter_offset: float = 1.22
@export var remedy_box_cost: int = 50
@export_range(0.6, 3.0, 0.05) var remedy_box_interact_range: float = 1.5
@export var remedy_box_title: String = "REMEDY BOX"
@export var remedy_vial_color: Color = Color(1.0, 0.12, 0.16)

@export_group("Tent")
## Big medieval tent look (magic_shop_tent.gd): striped canopy on wooden hoops along the car's arch, dagged valance,
## hung swags, tie-back drapes, door flaps at the EXIT. Off = the four loose tarps from before.
@export var tent_redesign_enabled: bool = true
## Dyes of the canopy stripes, repeated down the car (each is a patched canvas).
@export var tent_stripe_colors: Array[Color] = [Color(0.66, 0.58, 0.45), Color(0.46, 0.15, 0.17), Color(0.66, 0.58, 0.45), Color(0.2, 0.2, 0.44)]
## How far the canopy hangs between two hoops (metres).
@export_range(0.0, 1.0, 0.02) var tent_canopy_sag: float = 0.5
@export var tent_valance_color_a: Color = Color(0.5, 0.14, 0.16)
@export var tent_valance_color_b: Color = Color(0.17, 0.18, 0.42)
@export_range(0.1, 1.0, 0.02) var tent_valance_drop: float = 0.46
## Dyed tarps slung under the canopy.
@export var tent_swag_colors: Array[Color] = [Color(0.4, 0.2, 0.5), Color(0.14, 0.36, 0.4), Color(0.66, 0.46, 0.16), Color(0.5, 0.4, 0.3)]
@export_range(0.0, 1.6, 0.02) var tent_swag_sag: float = 0.85
@export var tent_drape_colors: Array[Color] = [Color(0.36, 0.15, 0.44), Color(0.12, 0.32, 0.38)]
@export var tapestry_enabled: bool = true
@export var tapestry_path: String = "res://assets/magic_shop/tapestry_cyber_knight_dragon.png"
## Centre of the tapestry on the wall (x picks the wall side).
@export var tapestry_position: Vector3 = Vector3(4.86, 1.5, 5.0)
@export_range(1.0, 4.5, 0.05) var tapestry_width: float = 2.7
@export_range(0.0, 4.0, 0.05) var tapestry_light_energy: float = 1.3

@export_group("Staff Rack")
@export var staff_rack_z: float = 2.0
@export_range(0.3, 0.9, 0.01) var staff_spacing: float = 0.56
## Size of the real staff models on the rack and how high their grip sits.
@export_range(0.6, 2.5, 0.05) var staff_display_scale: float = 1.5
@export_range(0.4, 1.4, 0.01) var staff_grip_height: float = 0.86
@export_range(0.0, 20.0, 0.5) var staff_lean_degrees: float = 7.0

@export_group("Scroll Shelf")
@export var scroll_shelf_z: float = -3.2
@export_range(0.15, 0.45, 0.01) var scroll_card_height: float = 0.3

@export_group("Merchant")
@export_range(1.0, 2.6, 0.01) var merchant_height: float = 2.25
## Where he stands behind the counter: sideways shift along it (so he shows between two totems) and the height of his wooden riser.
@export var merchant_side_shift: float = 0.38
@export_range(0.0, 0.6, 0.01) var merchant_riser_height: float = 0.22
@export var merchant_title: String = "MAGIC SHOP"
## Scale of the hood + goggles on the merchant's head (1 = fits a 1.8 m Mixamo character).
@export_range(0.5, 2.0, 0.01) var merchant_hood_scale: float = 1.0
@export var merchant_cloth_color: Color = Color(0.2, 0.13, 0.3)
@export_range(0.2, 0.8, 0.01) var totem_icon_height: float = 0.34
@export_range(0.3, 1.2, 0.01) var totem_spacing: float = 0.75

@export_group("Browsing")
## How close (metres) you must be to the rack / shelf / counter for the E prompt.
@export_range(0.8, 4.0, 0.05) var staff_interact_range: float = 2.3
@export_range(0.8, 4.0, 0.05) var scroll_interact_range: float = 2.0
@export_range(0.8, 4.0, 0.05) var counter_interact_range: float = 2.3
## Camera distance from a staff / scroll / totem while inspecting it.
@export_range(0.8, 5.0, 0.05) var inspect_distance_staff: float = 3.3
@export_range(0.4, 3.0, 0.05) var inspect_distance_scroll: float = 1.15
@export_range(0.4, 3.0, 0.05) var inspect_distance_totem: float = 1.25
## How far the ware sits left of centre (fraction of the distance) so the card on the right doesn't cover it.
@export_range(0.0, 0.6, 0.01) var inspect_side_shift: float = 0.33
@export_range(20.0, 90.0, 1.0) var inspect_fov: float = 50.0
@export_range(0.05, 2.0, 0.05) var inspect_zoom_time: float = 0.55
@export_range(0.05, 2.0, 0.05) var inspect_buy_time: float = 0.4
@export_range(0.0, 4.0, 0.05) var inspect_light_energy: float = 0.6

var player: CharacterBody3D
var font: Font
var is_exiting: bool = false
var exit_trigger: Area3D
var prompt_label: Label
var entry_flash: ColorRect
var _keeper: Node3D
var _keeper_anim: AnimationPlayer
var _rune_ring: Node3D
var _rune_inner: Node3D
var _lanterns: Array = []
## One entry per ware, same order as ShopManager.magic_stock(): {kind, pos, normal, dist, node, tag, gone}.
var _slots: Array = []
var _prompt_target: String = ""
var _browse_i: int = -1
var _browse_busy: bool = false
var _browse_closing: bool = false
var _inspect_cam: Camera3D
var _prev_cam: Camera3D
var _inspect_light: OmniLight3D
var _inspect_tween: Tween
var _inspect_panel: PanelContainer
var _inspect_labels: Dictionary = {}
var _t: float = 0.0
var _tex_cache: Dictionary = {}
var _remedy_msg: String = ""
var _remedy_msg_until: float = -1.0

func _ready() -> void:
	player = get_node_or_null("Player") as CharacterBody3D
	if ResourceLoader.exists(FONT_PATH):
		font = load(FONT_PATH) as Font
	var mgr := get_node_or_null("/root/ShopManager")
	var stock: Array = mgr.call("magic_stock") if mgr != null and mgr.has_method("magic_stock") else []
	_slots.resize(stock.size())
	_build_environment()
	var root := Node3D.new()
	root.name = "MagicShopRoom"
	add_child(root)
	_build_shell(root)
	_build_rugs(root)
	if tent_redesign_enabled:
		TentPass.build(self, root)
	else:
		_build_tarps(root)
	_build_rune_ring(root)
	_build_lanterns(root)
	_build_staff_rack(root, stock)
	_build_scroll_shelf(root, stock)
	_build_alchemy_corner(root)
	_build_tent_counter(root, stock)
	_build_merchant(root)
	_build_potion_shelves(root)
	_build_clutter(root)
	_build_exit()
	_build_hud()
	BossMusic.play_shop()
	var health_hud: CanvasLayer = HealthHUDScript.new()
	health_hud.name = "HealthHUD"
	add_child(health_hud)
	if player != null:
		player.global_position = player_start
		if player.has_method("set_controls_enabled"):
			player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	_graphics_pass(root)
	entry_flash.color = Color(0.03, 0.0, 0.05, 1.0)
	create_tween().tween_property(entry_flash, "color:a", 0.0, 0.7)

# ---------------------------------------------------------------- graphics pass (visual only)

## Arcane-bazaar look: violet haze with amber lantern shafts, warm/violet split grade, PBR noise on the plain wood / steel / stone
## surfaces (textured and emissive ones are left alone), drifting dust and arcane motes, a pulsing glow under the rune ring,
## scattered crystal grit and chips on the deck, and a rim + soft accent on the merchant. Nothing here touches collision or stock.
func _graphics_pass(root: Node3D) -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c) or not is_inside_tree():
		return
	var we: WorldEnvironment = null
	for ch in get_children():
		if ch is WorldEnvironment:
			we = ch
	var env: Environment = we.environment if we != null else null
	if env != null and GKit._tier(c) >= 2 and float(c["volumetric_fog_scale"]) > 0.0 and ProjectSettings.get_setting("rendering/renderer/rendering_method", "forward_plus") == "forward_plus":
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.011
		env.volumetric_fog_albedo = Color(0.78, 0.7, 1.0)
		env.volumetric_fog_emission = Color(0.02, 0.012, 0.035)
		env.volumetric_fog_emission_energy = 1.0
		env.volumetric_fog_anisotropy = 0.55
		env.volumetric_fog_length = 40.0
	GKit.apply_world(self, c, env, null, {
		"brightness": 1.1, "contrast": 1.04, "saturation": 1.1, "shadow": Color(0.96, 0.92, 1.06), "high": Color(1.08, 1.0, 0.88),
		"glow_cap": 8.0, "fog_mul": 1.0})
	# emissive / unlit surfaces keep their exact look: mark them done before the PBR walk
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.get_surface_override_material(i)
			if m == null:
				m = mi.material_override if mi.material_override != null else mi.mesh.surface_get_material(i)
			if m is StandardMaterial3D and ((m as StandardMaterial3D).emission_enabled or (m as StandardMaterial3D).albedo_texture != null):
				m.set_meta("sdk_done", true)
	GKit.dress_meshes(self, c, root, PackedStringArray(["MagicMerchant"]), 160)
	GKit.cap_shadowed_lights(c, self)
	for l in find_children("*", "OmniLight3D", true, false):
		(l as OmniLight3D).light_volumetric_fog_energy = 1.4
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPDust", "amount": 110, "extents": Vector3(4.5, 2.2, 8.0), "size": 0.045, "lifetime": 9.0,
			"color": Color(1.0, 0.85, 0.6, 0.3), "velocity": Vector3(0.02, 0.015, 0.0), "turbulence": 0.35})
		GKit.ambient_particles(player, c, {"name": "GPMotes", "amount": 24, "extents": Vector3(4.5, 1.8, 8.0), "size": 0.05, "lifetime": 7.0,
			"color": Color(rune_color.r, rune_color.g, rune_color.b, 0.5), "velocity": Vector3(0.0, 0.05, 0.0), "turbulence": 0.7})
	GKit.fake_glow(root, c, rune_ring_position + Vector3(0.0, -0.5, 0.0), rune_color, 0.8, 5.0, 0.35)
	if _keeper != null:
		GKit.apply_enemy_look(_keeper, c, "enemy_cloth", rune_color, {"kind": "sparks", "color": Color(rune_color.r, rune_color.g, rune_color.b, 0.7), "height": 1.5, "amount": 0.6})
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var seed_: int = int(c["procedural_seed"])
	var grit := StandardMaterial3D.new()
	grit.albedo_color = Color(0.32, 0.3, 0.34)
	grit.roughness = 0.9
	GKit.make_sdk(self, c).apply_pbr_detail(grit, "grandstand_concrete", GKit.PBR["stone"][1])
	var shard := StandardMaterial3D.new()
	shard.albedo_color = Color(0.1, 0.2, 0.26)
	shard.emission_enabled = true
	shard.emission = rune_color
	shard.emission_energy_multiplier = 1.6
	shard.roughness = 0.2
	var area := Rect2(-HALF_W + 0.3, Z_MIN + 1.0, HALF_W * 2.0 - 0.6, Z_MAX - Z_MIN - 2.0)
	var keep_counter := func(lp: Vector3) -> bool:
		return not (lp.x > COUNTER_X - 1.4 and absf(lp.z - COUNTER_Z) < 3.6)
	GKit.scatter(root, c, GKit.blob_mesh(seed_ + 9, 0.05, 0.4, 0.55, 6, 8), grit, area, 200, seed_ + 3, 1.0, 3.0, Vector2(0.4, 1.0), keep_counter, true, 0.2)
	GKit.scatter(root, c, GKit.blob_mesh(seed_ + 21, 0.03, 0.55, 0.9, 5, 6), shard, Rect2(-1.9, -1.9, 3.8, 3.8), 40, seed_ + 5, 1.0, 3.0, Vector2(0.6, 1.3), Callable(), false, 0.2)

# ---------------------------------------------------------------- textures (procedural)

func _hash(x: int, y: int) -> float:
	var n: int = (x * 374761393 + y * 668265263) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n & 0xffff) / 65535.0

func _plate_tex(base: Color, panels: int) -> ImageTexture:
	var key := "plate_%s_%d" % [base.to_html(), panels]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var size := 256
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGB8)
	var ph := size / panels
	for y in range(size):
		for x in range(size):
			var px := x / ph
			var py := y / ph
			var lx := x % ph
			var ly := y % ph
			var tone := 0.86 + 0.24 * _hash(px + 3, py * 7 + 1)
			var brushed := 0.9 + 0.16 * _hash(x / 40 + py * 5, y) + 0.06 * _hash(x, y)
			var c := base * tone * brushed
			if _hash(x / 6 + 91, y / 23) > 0.975:
				c *= 1.25 # bright scratches
			if _hash(x / 17 + 7, y / 13 + 5) > 0.93:
				c *= 0.74 # oil stains
			if lx < 2 or ly < 2:
				c = base * 0.22 # seams
			elif lx < 4 or ly < 4:
				c = base * 1.28 # bevel highlight
			for rv in [Vector2i(9, 9), Vector2i(ph - 8, 9), Vector2i(9, ph - 8), Vector2i(ph - 8, ph - 8)]:
				var d := Vector2(lx - rv.x, ly - rv.y).length()
				if d < 3.2:
					c = base * (1.5 if d < 1.6 else 0.45)
			c.a = 1.0
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex

func _finish_tex(key: String, img: Image) -> ImageTexture:
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex

## Wooden planks: per-plank tone, long grain streaks, dark seams, knots and nail heads.
func _wood_tex(base: Color) -> ImageTexture:
	var key := "wood_" + base.to_html()
	if _tex_cache.has(key):
		return _tex_cache[key]
	var size := 256
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGB8)
	for y in range(size):
		for x in range(size):
			var plank := x / 32
			var lx := x % 32
			var oy := (y + plank * 71) % size
			var tone := 0.8 + 0.3 * _hash(plank + 5, 3)
			var grain := 0.86 + 0.2 * _hash(x, oy / 46 + plank * 9) + 0.08 * _hash(x / 2, oy)
			var c := base * tone * grain
			var kd := Vector2(lx - 16, (oy % 128) - 40 - plank * 7).length()
			if kd < 5.0 and plank % 3 == 1:
				c *= 0.55 + kd * 0.07 # knot
			if lx < 2:
				c = base * 0.2 # seam
			elif lx < 3:
				c *= 1.2
			if oy % 128 < 2:
				c = base * 0.28 # board end
			if Vector2(lx - 6, (oy % 128) - 8).length() < 1.8 or Vector2(lx - 26, (oy % 128) - 8).length() < 1.8:
				c = Color(0.16, 0.15, 0.15) # nails
			c.a = 1.0
			img.set_pixel(x, y, c)
	return _finish_tex(key, img)

## Woven canvas with sewn-on patches (lighter / darker cloth with stitched borders), stains and frayed threads.
func _canvas_tex(base: Color) -> ImageTexture:
	var key := "canvas_" + base.to_html()
	if _tex_cache.has(key):
		return _tex_cache[key]
	var size := 256
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGB8)
	var patches: Array = [Rect2i(18, 30, 70, 54), Rect2i(140, 12, 58, 80), Rect2i(96, 130, 88, 60), Rect2i(14, 170, 52, 62), Rect2i(200, 150, 44, 84)]
	var tints: Array = [Color(1.18, 1.1, 0.95), Color(0.72, 0.74, 0.8), Color(0.9, 0.7, 0.6), Color(1.08, 1.12, 1.0), Color(0.68, 0.62, 0.7)]
	for y in range(size):
		for x in range(size):
			var weave := 0.88 + 0.1 * float((x % 4 < 2) != (y % 4 < 2)) + 0.1 * _hash(x, y)
			var c := base * weave
			if _hash(x / 37 + 3, y / 29 + 8) > 0.86:
				c *= 0.84 # stains
			for k in patches.size():
				var r: Rect2i = patches[k]
				if r.has_point(Vector2i(x, y)):
					c = base * (tints[k] as Color) * weave
					var ex: int = mini(x - r.position.x, r.end.x - 1 - x)
					var ey: int = mini(y - r.position.y, r.end.y - 1 - y)
					var edge: int = mini(ex, ey)
					if edge == 4 and (x + y) % 7 < 4:
						c = Color(0.16, 0.12, 0.1) # stitches
					elif edge < 2:
						c *= 0.7
			c.a = 1.0
			img.set_pixel(x, y, c)
	return _finish_tex(key, img)

## Patchwork tent cloth: a quilt of coloured squares, each with its own weave pattern and stitched seams.
func _patchwork_tex() -> ImageTexture:
	var key := "patchwork"
	if _tex_cache.has(key):
		return _tex_cache[key]
	var size := 256
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGB8)
	var cols: Array = [Color(0.5, 0.2, 0.55), Color(0.16, 0.42, 0.5), Color(0.72, 0.5, 0.16), Color(0.6, 0.18, 0.2), Color(0.2, 0.26, 0.56), Color(0.26, 0.46, 0.26), Color(0.62, 0.34, 0.5), Color(0.5, 0.42, 0.34)]
	for y in range(size):
		for x in range(size):
			var px := x / 64
			var py := y / 64
			var lx := x % 64
			var ly := y % 64
			var base: Color = cols[int(_hash(px * 3 + 1, py * 5 + 2) * 7.99)]
			var style := int(_hash(px + 11, py + 17) * 3.99)
			var pat := 1.0
			match style:
				0: pat = 0.85 + 0.3 * float((lx / 8 + ly / 8) % 2) # checks
				1: pat = 0.85 + 0.3 * float(lx % 12 < 5) # stripes
				2: pat = 0.85 + 0.35 * float(absi(lx - 32) + absi(ly - 32) < 20) # diamond
				_: pat = 0.9 + 0.2 * float((lx + ly) % 10 < 4) # twill
			var c := base * pat * (0.9 + 0.14 * _hash(x, y))
			var edge: int = mini(mini(lx, 63 - lx), mini(ly, 63 - ly))
			if edge < 1:
				c = base * 0.3
			elif edge == 3 and (lx + ly) % 6 < 3:
				c = Color(0.9, 0.85, 0.7) # pale stitching
			c.a = 1.0
			img.set_pixel(x, y, c)
	return _finish_tex(key, img)

## Woven rug: layered borders, a row of diamond medallions and little zig-zag fill, in three colours.
func _rug_tex(c1: Color, c2: Color, c3: Color) -> ImageTexture:
	var key := "rug_%s_%s" % [c1.to_html(), c2.to_html()]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var w := 128
	var h := 256
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGB8)
	for y in range(h):
		for x in range(w):
			var edge: int = mini(mini(x, w - 1 - x), mini(y, h - 1 - y))
			var c := c1
			if edge < 4:
				c = c3 * 0.6
			elif edge < 9:
				c = c2
			elif edge < 12:
				c = c3
			elif edge < 20:
				c = c2 if (x + y) / 4 % 2 == 0 else c1 * 0.7 # zig-zag band
			elif edge < 22:
				c = c3
			else:
				var d: int = absi(x - w / 2) + absi((y % 64) - 32)
				if d < 8:
					c = c3
				elif d < 16:
					c = c2
				elif d < 20:
					c = c1 * 0.6
				elif d < 26:
					c = c3 * 0.85
				elif (x / 3 + y / 3) % 5 == 0:
					c = c2 * 0.8 # fleck fill
			c = c * (0.86 + 0.16 * _hash(x, y)) * (0.94 + 0.06 * float(y % 2))
			c.a = 1.0
			img.set_pixel(x, y, c)
	return _finish_tex(key, img)

## Deep-space view for the side windows: stars of mixed size and tint over a faint nebula.
func _star_tex() -> ImageTexture:
	var key := "stars"
	if _tex_cache.has(key):
		return _tex_cache[key]
	var size := 256
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGB8)
	for y in range(size):
		for x in range(size):
			var neb := 0.5 + 0.5 * sin(float(x) * 0.031 + sin(float(y) * 0.045) * 2.0)
			var c := Color(0.02 + 0.07 * neb * neb, 0.015 + 0.02 * neb, 0.05 + 0.09 * neb)
			var s := _hash(x, y)
			if s > 0.994:
				c = Color(1.3, 1.3, 1.5) if s > 0.998 else Color(0.8, 0.85, 1.0)
			elif _hash(x / 2 + 400, y / 2 + 7) > 0.997:
				c = Color(1.6, 1.3, 1.0)
			c.a = 1.0
			img.set_pixel(x, y, c)
	return _finish_tex(key, img)

# ---------------------------------------------------------------- materials + mesh helpers

func _mat(col: Color, rough: float = 0.6, metal: float = 0.3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _tex_mat(tex: Texture2D, scale_m: float, rough: float, metal: float) -> StandardMaterial3D:
	var m := _mat(Color.WHITE, rough, metal)
	m.albedo_texture = tex
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * scale_m
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func _glow(col: Color, energy: float = 1.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.3
	return m

func _neon(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	return m

func _glass(tint: Color = Color(0.7, 0.92, 1.0, 0.14)) -> StandardMaterial3D:
	var g := StandardMaterial3D.new()
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.albedo_color = tint
	g.roughness = 0.04
	g.metallic = 0.35
	g.cull_mode = BaseMaterial3D.CULL_DISABLED
	return g

func _box(parent: Node, pos: Vector3, size: Vector3, mat: Material, solid: bool = false) -> Node3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	var holder: Node3D = mi
	if solid:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		sb.add_child(cs)
		sb.add_child(mi)
		holder = sb
	holder.position = pos
	parent.add_child(holder)
	return holder

func _solid_block(parent: Node, pos: Vector3, size: Vector3) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	sb.position = pos
	parent.add_child(sb)

func _mesh_node(parent: Node, mesh: Mesh, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mesh.set("material", mat)
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _cyl(parent: Node, pos: Vector3, r_top: float, r_bot: float, h: float, mat: Material, rot_deg: Vector3 = Vector3.ZERO, seg: int = 12) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	return _mesh_node(parent, cm, pos, mat, rot_deg)

func _sph(parent: Node, pos: Vector3, r: float, mat: Material, squash: float = 1.0, seg: int = 14) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0 * squash
	sm.radial_segments = seg
	sm.rings = maxi(seg / 2, 2)
	return _mesh_node(parent, sm, pos, mat)

func _torus(parent: Node, pos: Vector3, r_in: float, r_out: float, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = r_in
	t.outer_radius = r_out
	t.rings = 24
	t.ring_segments = 8
	return _mesh_node(parent, t, pos, mat, rot_deg)

func _beam(parent: Node, a: Vector3, b: Vector3, thick: float, width: float, mat: Material) -> void:
	var d := b - a
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(thick, width, d.length())
	bm.material = mat
	mi.mesh = bm
	mi.transform = Transform3D(Basis.looking_at(d.normalized(), Vector3(0, 0, 1)), (a + b) * 0.5)
	parent.add_child(mi)

func _label3d(text: String, pos: Vector3, size: int, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.006
	l.outline_size = 12
	l.modulate = col
	if font != null:
		l.font = font
	l.position = pos
	return l

func _light(parent: Node, pos: Vector3, col: Color, energy: float, rng: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	parent.add_child(l)
	return l

func _collect_bounds(node: Node, xf: Transform3D, acc: Array) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		acc.append(xf * (node as MeshInstance3D).mesh.get_aabb())
	for ch in node.get_children():
		var cx := xf
		if ch is Node3D:
			cx = xf * (ch as Node3D).transform
		_collect_bounds(ch, cx, acc)

## Cloth / card material mapped by the mesh's own UVs, visible from both sides.
func _uv_mat(tex: Texture2D, rough: float = 0.92, tint: Color = Color.WHITE) -> StandardMaterial3D:
	var m := _mat(tint, rough, 0.0)
	m.albedo_texture = tex
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func _wood(base: Color = Color(0.42, 0.27, 0.15), scale_m: float = 0.9) -> StandardMaterial3D:
	return _tex_mat(_wood_tex(base), scale_m, 0.78, 0.0)

func _brass() -> StandardMaterial3D:
	return _mat(Color(0.78, 0.58, 0.24), 0.32, 0.9)

func _iron() -> StandardMaterial3D:
	return _mat(Color(0.13, 0.13, 0.15), 0.5, 0.8)

func _cloth_mat(col: Color) -> StandardMaterial3D:
	var m := _mat(col, 0.95, 0.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## Additive unshaded glow sheet (rune glyphs, halos).
func _add_mat(col: Color, tex: Texture2D = null) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = col
	m.albedo_texture = tex
	return m

## Hanging cloth between four corners (p00-p10 one edge, p01-p11 the other): sags `sag` metres in the middle of the
## p00->p10 direction, with small ripples. UVs repeat `uv` times.
func _cloth(parent: Node, p00: Vector3, p10: Vector3, p01: Vector3, p11: Vector3, sag: float, mat: Material, uv: Vector2 = Vector2.ONE, ripple: float = 0.03, nu: int = 14, nv: int = 8) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = []
	for j in nv + 1:
		var v := float(j) / float(nv)
		for i in nu + 1:
			var u := float(i) / float(nu)
			var p: Vector3 = p00.lerp(p10, u).lerp(p01.lerp(p11, u), v)
			p.y -= sag * sin(PI * u) * (0.82 + 0.18 * cos(v * TAU)) + ripple * sin(u * 17.0 + v * 9.0)
			pts.append(p)
	for j in nv:
		for i in nu:
			var a: int = j * (nu + 1) + i
			for k: int in [a, a + 1, a + nu + 1, a + 1, a + nu + 2, a + nu + 1]:
				st.set_uv(Vector2(float(k % (nu + 1)) / float(nu) * uv.x, float(k / (nu + 1)) / float(nv) * uv.y))
				st.add_vertex(pts[k])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	mi.mesh = mesh
	parent.add_child(mi)
	return mi

## Row of triangular cloth pennants hanging from the line a->b, cycling through `cols`.
func _pennants(parent: Node, a: Vector3, b: Vector3, n: int, drop: float, cols: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var p0 := a.lerp(b, float(i) / float(n))
		var p1 := a.lerp(b, float(i + 1) / float(n))
		var tip := (p0 + p1) * 0.5 - Vector3(0.0, drop * (0.85 + 0.3 * _hash(i, 77)), 0.0)
		st.set_color(cols[i % cols.size()] as Color)
		st.add_vertex(p0)
		st.add_vertex(p1)
		st.add_vertex(tip)
	st.generate_normals()
	var m := _cloth_mat(Color.WHITE)
	m.vertex_color_use_as_albedo = true
	var mi := MeshInstance3D.new()
	var mesh := st.commit()
	mesh.surface_set_material(0, m)
	mi.mesh = mesh
	parent.add_child(mi)

## One of the project's furniture models (assets/furniture), scaled to `height` with its base centred on `pos`.
## Its front faces +Z before `yaw_deg`. Returns the holder (meta "size" = fitted bounds), or null when the file is missing.
func _model(parent: Node, file: String, height: float, pos: Vector3, yaw_deg: float, solid: bool = true) -> Node3D:
	var path := FURNITURE + file
	var ps: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = yaw_deg
	parent.add_child(holder)
	holder.add_child(inst)
	var boxes: Array = []
	_collect_bounds(inst, inst.transform, boxes)
	if boxes.is_empty():
		return holder
	var total: AABB = boxes[0]
	for i in range(1, boxes.size()):
		total = total.merge(boxes[i])
	var sc := height / maxf(total.size.y, 0.001)
	var c := total.get_center()
	inst.transform = Transform3D(Basis().scaled(Vector3.ONE * sc), -Vector3(c.x, total.position.y, c.z) * sc) * inst.transform
	holder.set_meta("size", total.size * sc)
	if solid:
		_solid_block(holder, Vector3(0.0, height * 0.5, 0.0), total.size * sc)
	return holder

## Wooden crate: plank faces, darker corner posts, iron corner caps, a rope handle side.
func _crate(parent: Node, pos: Vector3, size: Vector3, yaw: float, base: Color = Color(0.4, 0.27, 0.16)) -> Node3D:
	var c := Node3D.new()
	c.position = pos
	c.rotation_degrees.y = yaw
	parent.add_child(c)
	_box(c, Vector3(0.0, size.y * 0.5, 0.0), size, _wood(base, 1.4), true)
	var trim := _wood(base * 0.6, 1.4)
	var iron := _iron()
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(c, Vector3(sx * (size.x * 0.5 - 0.02), size.y * 0.5, sz * (size.z * 0.5 - 0.02)), Vector3(0.07, size.y + 0.02, 0.07), trim)
			for sy: float in [0.03, size.y - 0.03]:
				_box(c, Vector3(sx * (size.x * 0.5 - 0.015), sy, sz * (size.z * 0.5 - 0.015)), Vector3(0.1, 0.06, 0.1), iron)
	for sy: float in [0.05, size.y - 0.05]:
		_box(c, Vector3(0.0, sy, size.z * 0.5 + 0.005), Vector3(size.x, 0.07, 0.02), trim)
		_box(c, Vector3(0.0, sy, -size.z * 0.5 - 0.005), Vector3(size.x, 0.07, 0.02), trim)
	_box(c, Vector3(0.0, size.y + 0.012, 0.0), Vector3(size.x + 0.04, 0.025, size.z + 0.04), trim)
	return c

## Rolled scroll lying along +X: parchment roll with darker end grain, wooden rods with brass caps and a ribbon band.
func _scroll_roll(parent: Node, pos: Vector3, length: float, radius: float, ribbon: Color, rot_deg: Vector3 = Vector3.ZERO) -> Node3D:
	var s := Node3D.new()
	s.position = pos
	s.rotation_degrees = rot_deg
	parent.add_child(s)
	var paper := _mat(Color(0.86, 0.78, 0.6), 0.9, 0.0)
	_cyl(s, Vector3.ZERO, radius, radius, length, paper, Vector3(0, 0, 90), 10)
	_cyl(s, Vector3.ZERO, radius * 0.45, radius * 0.45, length + 0.012, _mat(Color(0.5, 0.42, 0.3), 0.9, 0.0), Vector3(0, 0, 90), 8)
	_cyl(s, Vector3.ZERO, radius * 0.22, radius * 0.22, length + 0.09, _wood(Color(0.3, 0.18, 0.1)), Vector3(0, 0, 90), 6)
	for sx: float in [-1.0, 1.0]:
		_sph(s, Vector3(sx * (length * 0.5 + 0.05), 0.0, 0.0), radius * 0.32, _brass(), 1.0, 8)
	_cyl(s, Vector3.ZERO, radius * 1.06, radius * 1.06, length * 0.16, _glow(ribbon, 0.5), Vector3(0, 0, 90), 10)
	return s

## Potion bottle. shape 0 round flask, 1 tall phial, 2 squat jar: tinted glass, glowing liquid, neck, cork.
func _bottle(parent: Node, pos: Vector3, col: Color, shape: int, sc: float = 1.0) -> void:
	var b := Node3D.new()
	b.position = pos
	b.scale = Vector3.ONE * sc
	parent.add_child(b)
	var glass := _glass(Color(col.r, col.g, col.b, 0.3))
	var liquid := _glow(col, 1.1)
	var cork := _mat(Color(0.55, 0.4, 0.25), 0.9, 0.0)
	match shape:
		0:
			_sph(b, Vector3(0, 0.07, 0), 0.07, glass, 0.95, 12)
			_sph(b, Vector3(0, 0.058, 0), 0.058, liquid, 0.8, 10)
			_cyl(b, Vector3(0, 0.16, 0), 0.018, 0.024, 0.07, glass, Vector3.ZERO, 8)
			_cyl(b, Vector3(0, 0.205, 0), 0.02, 0.018, 0.03, cork, Vector3.ZERO, 8)
		1:
			_cyl(b, Vector3(0, 0.09, 0), 0.036, 0.042, 0.18, glass, Vector3.ZERO, 10)
			_cyl(b, Vector3(0, 0.07, 0), 0.03, 0.036, 0.13, liquid, Vector3.ZERO, 10)
			_cyl(b, Vector3(0, 0.205, 0), 0.016, 0.03, 0.05, glass, Vector3.ZERO, 8)
			_cyl(b, Vector3(0, 0.24, 0), 0.018, 0.016, 0.03, cork, Vector3.ZERO, 8)
		_:
			_cyl(b, Vector3(0, 0.055, 0), 0.06, 0.066, 0.11, glass, Vector3.ZERO, 12)
			_cyl(b, Vector3(0, 0.045, 0), 0.053, 0.058, 0.08, liquid, Vector3.ZERO, 12)
			_cyl(b, Vector3(0, 0.122, 0), 0.05, 0.05, 0.025, cork, Vector3.ZERO, 12)
	_torus(b, Vector3(0, 0.004, 0), 0.02, 0.05, _mat(Color(0.1, 0.08, 0.07), 0.8, 0.0)) # ring it stands on

## Glass jar of glowing crystal shards with a brass lid.
func _crystal_jar(parent: Node, pos: Vector3, col: Color, h: float = 0.3) -> void:
	var j := Node3D.new()
	j.position = pos
	parent.add_child(j)
	_cyl(j, Vector3(0, h * 0.5, 0), 0.085, 0.09, h, _glass(Color(0.8, 0.9, 1.0, 0.16)), Vector3.ZERO, 14)
	_cyl(j, Vector3(0, h + 0.012, 0), 0.07, 0.092, 0.03, _brass(), Vector3.ZERO, 14)
	_sph(j, Vector3(0, h + 0.04, 0), 0.02, _brass(), 1.0, 8)
	_cyl(j, Vector3(0, 0.008, 0), 0.095, 0.095, 0.016, _brass(), Vector3.ZERO, 14)
	var gem := _glow(col, 1.8)
	for k in 5:
		var pm := PrismMesh.new()
		pm.size = Vector3(0.045, h * (0.45 + 0.4 * _hash(k, 12)), 0.045)
		var ang := float(k) * 1.26
		var mi := _mesh_node(j, pm, Vector3(cos(ang) * 0.035, pm.size.y * 0.5 + 0.02, sin(ang) * 0.035), gem, Vector3(-12.0 + 24.0 * _hash(k, 3), ang * 57.3, -12.0 + 24.0 * _hash(k, 5)))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Small price / name tag.
func _tag(parent: Node, text: String, pos: Vector3, yaw_deg: float, col: Color, size: int = 30) -> Label3D:
	var l := _label3d(text, pos, size, col)
	l.pixel_size = 0.0022
	l.outline_size = 8
	l.rotation_degrees.y = yaw_deg
	parent.add_child(l)
	return l

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.01, 0.02)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ambient_color
	env.ambient_light_energy = ambient_energy
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.75
	env.glow_bloom = 0.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.14, 0.1, 0.2)
	env.fog_density = fog_density
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

# ---------------------------------------------------------------- the car

## Point `i` of 10 along the roof arch on side `sx` (-1 left, 1 right): 0 = top of the wall, 10 = roof centre.
func _arch(sx: float, i: int, z: float, inset: float = 0.08) -> Vector3:
	var ang := float(i) / 10.0 * PI * 0.5
	return Vector3(sx * (HALF_W - inset) * cos(ang), ARCH_Y + (HEIGHT - 0.1 - ARCH_Y) * sin(ang), z)

## Pushes a furniture model (from _model, already yawed to face the room) back against the side wall `sx`.
func _against_wall(holder: Node3D, sx: float) -> void:
	if holder != null and holder.has_meta("size"):
		holder.position.x = sx * (HALF_W - (holder.get_meta("size") as Vector3).z * 0.5 - 0.04)

## Riveted grey shell: plated deck, walls, arched roof with ribs, copper pipe runs, kick rails and starfield windows.
func _build_shell(root: Node3D) -> void:
	var span := Z_MAX - Z_MIN
	var cz := (Z_MAX + Z_MIN) * 0.5
	var wall := _tex_mat(_plate_tex(Color(0.34, 0.36, 0.4), 2), 0.4, 0.5, 0.7)
	var roof := _tex_mat(_plate_tex(Color(0.24, 0.25, 0.29), 1), 0.3, 0.5, 0.7)
	var deck := _tex_mat(_plate_tex(Color(0.15, 0.155, 0.18), 2), 0.35, 0.58, 0.6)
	var rib := _mat(Color(0.2, 0.21, 0.24), 0.45, 0.8)
	var steel := _mat(Color(0.5, 0.52, 0.56), 0.32, 0.9)
	var copper := _mat(Color(0.72, 0.4, 0.22), 0.35, 0.9)
	_box(root, Vector3(0.0, -0.25, cz), Vector3(HALF_W * 2.0 + 0.6, 0.5, span + 0.6), deck, true)
	for sx: float in [-1.0, 1.0]:
		_box(root, Vector3(sx * (HALF_W + 0.15), (ARCH_Y + 0.2) * 0.5, cz), Vector3(0.3, ARCH_Y + 0.2, span + 0.6), wall, true)
		_box(root, Vector3(sx * (HALF_W - 0.04), 0.16, cz), Vector3(0.08, 0.32, span), rib) # kick rail
		_box(root, Vector3(sx * (HALF_W - 0.03), 1.05, cz), Vector3(0.06, 0.1, span), rib) # waist rail
		_box(root, Vector3(sx * (HALF_W - 0.03), ARCH_Y - 0.06, cz), Vector3(0.06, 0.12, span), rib)
		for k in 30:
			_sph(root, Vector3(sx * (HALF_W - 0.065), 1.05, Z_MIN + 0.5 + float(k)), 0.03, steel, 0.6, 6) # rivets
		for i in 10: # roof plates following the arch
			var a := _arch(sx, i, cz, -0.06)
			var b := _arch(sx, i + 1, cz, -0.06)
			var d := b - a
			var panel := _box(root, (a + b) * 0.5, Vector3(d.length() + 0.08, 0.1, span), roof)
			panel.rotation.z = atan2(d.y, d.x)
	for ez: float in [Z_MIN - 0.15, Z_MAX + 0.15]:
		_box(root, Vector3(0.0, HEIGHT * 0.5, ez), Vector3(HALF_W * 2.0 + 0.6, HEIGHT + 0.2, 0.3), wall, true)
	# ribs with bolt heads and wall posts
	var z := Z_MAX - 2.5
	while z > Z_MIN + 0.5:
		for sx: float in [-1.0, 1.0]:
			var prev := _arch(sx, 0, z)
			for i in range(1, 11):
				var p := _arch(sx, i, z)
				_beam(root, prev, p, 0.2, 0.34, rib)
				if i % 2 == 0:
					for bz: float in [-0.12, 0.12]:
						_sph(root, p + Vector3(0, -0.06, bz), 0.04, steel, 0.6, 6)
				prev = p
			_box(root, Vector3(sx * (HALF_W - 0.1), ARCH_Y * 0.5, z), Vector3(0.2, ARCH_Y, 0.34), rib)
			_box(root, Vector3(sx * (HALF_W - 0.18), 0.12, z), Vector3(0.36, 0.24, 0.5), steel)
		z -= 5.0
	# copper pipe runs under the roof with flanges, hangers and a valve wheel
	for pd: Array in [[-1.35, 4.6, 0.07], [1.35, 4.6, 0.07], [2.2, 4.3, 0.05], [-2.45, 4.18, 0.04]]:
		var px: float = pd[0]
		var py: float = pd[1]
		var pr: float = pd[2]
		_cyl(root, Vector3(px, py, cz), pr, pr, span, copper, Vector3(90, 0, 0), 10)
		var fz := Z_MAX - 1.2
		while fz > Z_MIN:
			_cyl(root, Vector3(px, py, fz), pr * 1.5, pr * 1.5, 0.08, steel, Vector3(90, 0, 0), 10)
			_box(root, Vector3(px, py + pr + 0.1, fz + 0.3), Vector3(0.03, 0.2, 0.03), rib)
			fz -= 3.7
	_torus(root, Vector3(2.2, 4.12, 4.6), 0.07, 0.1, _mat(Color(0.6, 0.12, 0.1), 0.5, 0.4), Vector3(0, 0, 0))
	_cyl(root, Vector3(2.2, 4.2, 4.6), 0.012, 0.012, 0.16, steel)
	# starfield windows in riveted frames
	# moving starfield: two star layers sliding past at different speeds (parallax), so the train reads as travelling
	var star_shader := Shader.new()
	star_shader.code = """shader_type spatial;
render_mode unshaded;
uniform sampler2D stars : source_color, repeat_enable, filter_linear_mipmap;
uniform float speed = 0.12;
uniform float tile = 0.5;
uniform float far_ratio = 0.35;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	vec2 uv = vec2(lp.z, -lp.y) * tile;
	vec3 far = texture(stars, uv * 0.7 + vec2(TIME * speed * far_ratio, 0.31)).rgb;
	vec3 near = texture(stars, uv * 1.3 + vec2(TIME * speed, 0.0)).rgb;
	ALBEDO = far * 0.8 + max(near - vec3(0.12), vec3(0.0)) * 1.3;
}"""
	var stars := ShaderMaterial.new()
	stars.shader = star_shader
	stars.set_shader_parameter("stars", _star_tex())
	stars.set_shader_parameter("speed", window_star_speed)
	stars.set_shader_parameter("far_ratio", window_star_far_ratio)
	for wd: Array in [[-1.0, 10.0], [1.0, 8.2], [-1.0, -9.6], [1.0, -11.2]]:
		var sx: float = wd[0]
		var wz: float = wd[1]
		var w := Node3D.new()
		w.position = Vector3(sx * (HALF_W - 0.02), 1.85, wz)
		root.add_child(w)
		_box(w, Vector3.ZERO, Vector3(0.03, 1.15, 1.7), stars)
		_box(w, Vector3(-sx * 0.02, 0.0, 0.0), Vector3(0.02, 1.15, 1.7), _glass(Color(0.6, 0.8, 1.0, 0.1)))
		for sy: float in [-1.0, 1.0]:
			_box(w, Vector3(-sx * 0.03, sy * 0.62, 0.0), Vector3(0.1, 0.12, 1.94), rib)
			_box(w, Vector3(-sx * 0.03, 0.0, sy * 0.91), Vector3(0.1, 1.36, 0.12), rib)
			for k in 6:
				_sph(w, Vector3(-sx * 0.085, sy * 0.62, -0.8 + float(k) * 0.32), 0.028, steel, 0.6, 6)
		_box(w, Vector3(-sx * 0.03, 0.0, 0.0), Vector3(0.06, 1.15, 0.05), rib) # mullion
		_box(w, Vector3(-sx * 0.1, -0.72, 0.0), Vector3(0.2, 0.05, 1.9), _wood(Color(0.35, 0.22, 0.12))) # sill

## Patterned rugs over the deck: woven top, dark underlay and tassel fringes on the short ends.
func _build_rugs(root: Node3D) -> void:
	var rugs: Array = [
		[Vector3(0.1, 0.0, 6.4), Vector2(2.7, 4.4), 3.0, Color(0.55, 0.13, 0.12), Color(0.82, 0.62, 0.25), Color(0.1, 0.12, 0.3)],
		[Vector3(-0.35, 0.0, 0.4), Vector2(2.9, 4.8), -4.0, Color(0.1, 0.34, 0.38), Color(0.85, 0.75, 0.5), Color(0.5, 0.14, 0.2)],
		[Vector3(0.2, 0.0, -6.6), Vector2(2.6, 4.2), 5.0, Color(0.36, 0.16, 0.45), Color(0.8, 0.6, 0.3), Color(0.08, 0.2, 0.3)],
		[Vector3(-2.6, 0.0, -2.9), Vector2(1.5, 2.6), 88.0, Color(0.5, 0.3, 0.12), Color(0.85, 0.8, 0.6), Color(0.4, 0.1, 0.12)],
		[Vector3(1.55, 0.0, 0.6), Vector2(1.3, 2.4), -2.0, Color(0.14, 0.18, 0.42), Color(0.8, 0.5, 0.25), Color(0.6, 0.6, 0.55)]]
	var cream := _mat(Color(0.82, 0.76, 0.6), 0.95, 0.0)
	for k in rugs.size():
		var rd: Array = rugs[k]
		var size: Vector2 = rd[1]
		var r := Node3D.new()
		r.position = (rd[0] as Vector3) + Vector3(0.0, 0.006 + 0.007 * float(k), 0.0)
		r.rotation_degrees.y = float(rd[2])
		root.add_child(r)
		_box(r, Vector3(0.0, 0.0, 0.0), Vector3(size.x + 0.04, 0.012, size.y + 0.04), _mat((rd[5] as Color) * 0.5, 0.95, 0.0))
		var pm := PlaneMesh.new()
		pm.size = size
		_mesh_node(r, pm, Vector3(0.0, 0.008, 0.0), _uv_mat(_rug_tex(rd[3], rd[4], rd[5]), 0.96))
		var n := int(size.x / 0.09)
		for sz: float in [-1.0, 1.0]:
			for i in n:
				var fx := -size.x * 0.5 + (float(i) + 0.5) * size.x / float(n)
				_box(r, Vector3(fx, 0.002, sz * (size.y * 0.5 + 0.08)), Vector3(0.035, 0.008, 0.15), cream)

## Patched canvas tarps slung wall to wall under the roof, a few with a second darker swag layered over them.
func _build_tarps(root: Node3D) -> void:
	var rope := _mat(Color(0.5, 0.42, 0.3), 0.95, 0.0)
	var bands: Array = [[7.6, 11.4], [3.4, 6.6], [-6.6, -2.6], [-11.4, -7.6]]
	for k in bands.size():
		var z0: float = bands[k][0]
		var z1: float = bands[k][1]
		var tint := Color(1.0, 1.0, 1.0).lerp(Color(0.8, 0.86, 0.95), _hash(k, 4))
		var eh := tarp_edge_height
		var lift := 0.12 * (_hash(k, 9) - 0.5)
		_cloth(root, Vector3(-4.4, eh + lift, z0), Vector3(4.4, eh - lift, z0 + 0.2), Vector3(-4.4, eh - lift, z1), Vector3(4.4, eh + lift, z1 - 0.15),
			tarp_sag * (0.85 + 0.3 * _hash(k, 2)), _uv_mat(_canvas_tex(tarp_color), 0.95, tint), Vector2(3.0, 1.4), 0.035, 18, 8)
		for sx: float in [-1.0, 1.0]: # tie ropes up to the wall rail
			for tz: float in [z0, z1]:
				_cyl(root, Vector3(sx * 4.62, eh + 0.02, tz), 0.012, 0.012, 0.5, rope, Vector3(0, 0, sx * 62.0), 5)
				_torus(root, Vector3(sx * 4.86, eh + 0.14, tz), 0.025, 0.045, _iron(), Vector3(90, 0, 0))
		if k % 2 == 0:
			_cloth(root, Vector3(-4.4, eh - 0.15, z0 + 0.5), Vector3(0.4, 4.5, z0 + 0.1), Vector3(-4.4, eh - 0.15, z1 + 0.7), Vector3(0.4, 4.5, z1 + 0.4),
				tarp_sag * 0.6, _uv_mat(_canvas_tex(Color(0.42, 0.36, 0.44)), 0.95), Vector2(2.0, 1.2), 0.03, 12, 6)
		else:
			_cloth(root, Vector3(4.4, eh - 0.15, z0 - 0.3), Vector3(-0.3, 4.5, z0 - 0.6), Vector3(4.4, eh - 0.15, z1 - 0.5), Vector3(-0.3, 4.5, z1 - 0.2),
				tarp_sag * 0.6, _uv_mat(_canvas_tex(Color(0.5, 0.4, 0.3)), 0.95), Vector2(2.0, 1.2), 0.03, 12, 6)

## Floating cyan rune ring under the roof: three glowing bands, the ten spell glyphs between them and a soft halo.
func _build_rune_ring(root: Node3D) -> void:
	_rune_ring = Node3D.new()
	_rune_ring.name = "RuneRing"
	_rune_ring.position = rune_ring_position
	_rune_ring.rotation_degrees = Vector3(4.0, 0.0, 3.0)
	root.add_child(_rune_ring)
	var r := rune_ring_radius
	var glow := _glow(rune_color, 2.6)
	_torus(_rune_ring, Vector3.ZERO, r - 0.05, r, glow)
	_torus(_rune_ring, Vector3.ZERO, r * 0.68 - 0.03, r * 0.68, glow)
	for k in 20: # tick marks between the two outer bands
		var ang := float(k) / 20.0 * TAU
		var tick := _box(_rune_ring, Vector3(cos(ang), 0.0, sin(ang)) * r * 0.955, Vector3(0.012, 0.012, 0.06), glow)
		tick.rotation.y = -ang + PI * 0.5
	_rune_inner = Node3D.new()
	_rune_ring.add_child(_rune_inner)
	_torus(_rune_inner, Vector3.ZERO, r * 0.4 - 0.02, r * 0.4, glow)
	var ids := SpellSystem.SCROLL_IDS
	for k in ids.size():
		var path := "res://assets/spells/symbol_%s.png" % ids[k]
		if not ResourceLoader.exists(path):
			continue
		var ang := float(k) / float(ids.size()) * TAU
		var qm := QuadMesh.new()
		qm.size = Vector2.ONE * r * 0.24
		var q := _mesh_node(_rune_ring, qm, Vector3(cos(ang), 0.0, sin(ang)) * r * 0.84, _add_mat(Color(rune_color.r, rune_color.g, rune_color.b, 0.95) * 1.4, load(path) as Texture2D), Vector3(-90.0, -rad_to_deg(ang) + 90.0, 0.0))
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 6: # star lines inside the inner band
		var a0 := float(k) / 6.0 * TAU
		var a1 := a0 + TAU / 3.0
		var p0 := Vector3(cos(a0), 0.0, sin(a0)) * r * 0.39
		var p1 := Vector3(cos(a1), 0.0, sin(a1)) * r * 0.39
		var line := _box(_rune_inner, (p0 + p1) * 0.5, Vector3(0.012, 0.012, p0.distance_to(p1)), glow)
		line.rotation.y = atan2(p1.x - p0.x, p1.z - p0.z)
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0.22))
	grad.set_color(1, Color(1, 1, 1, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var hm := QuadMesh.new()
	hm.size = Vector2.ONE * r * 3.2
	_mesh_node(_rune_ring, hm, Vector3(0.0, -0.03, 0.0), _add_mat(rune_color, gt), Vector3(-90, 0, 0))
	_light(_rune_ring, Vector3(0.0, -0.5, 0.0), rune_color, rune_ring_light_energy, 9.0)

## Brass cage lanterns on chains between the tarps, plus a small one inside the tent.
func _build_lanterns(root: Node3D) -> void:
	for ld: Array in [[0.0, 7.1, 3.15, 1.0], [0.0, -7.1, 3.15, 1.0], [-2.0, 12.6, 3.0, 1.0], [2.0, -12.2, 3.0, 1.0], [-2.6, -0.4, 3.2, 0.8], [COUNTER_X + 0.35, COUNTER_Z + 1.0, 2.75, 0.6]]:
		var x: float = ld[0]
		var top := ARCH_Y + (HEIGHT - 0.1 - ARCH_Y) * sin(acos(clampf(absf(x) / (HALF_W - 0.08), 0.0, 1.0))) - 0.08
		var body_y: float = ld[2]
		var sc: float = ld[3]
		var pivot := Node3D.new()
		pivot.position = Vector3(x, top, float(ld[1]))
		root.add_child(pivot)
		_lanterns.append(pivot)
		var drop := top - body_y
		_cyl(pivot, Vector3(0, -drop * 0.5, 0), 0.012, 0.012, drop, _iron(), Vector3.ZERO, 5)
		for c in int(drop / 0.16):
			_torus(pivot, Vector3(0, -0.1 - float(c) * 0.16, 0), 0.016, 0.03, _iron(), Vector3(90, float(c % 2) * 90.0, 0))
		var l := Node3D.new()
		l.position = Vector3(0, -drop, 0)
		l.scale = Vector3.ONE * sc
		pivot.add_child(l)
		var brass := _brass()
		_torus(l, Vector3(0, 0.06, 0), 0.03, 0.05, brass, Vector3(90, 0, 0))
		_cyl(l, Vector3(0, -0.02, 0), 0.03, 0.15, 0.12, brass, Vector3.ZERO, 8)
		_cyl(l, Vector3(0, -0.1, 0), 0.17, 0.17, 0.03, brass, Vector3.ZERO, 8)
		_cyl(l, Vector3(0, -0.28, 0), 0.1, 0.12, 0.32, _glow(lantern_color, 2.4), Vector3.ZERO, 8)
		_cyl(l, Vector3(0, -0.28, 0), 0.125, 0.14, 0.33, _glass(Color(1.0, 0.85, 0.6, 0.18)), Vector3.ZERO, 8)
		for k in 4:
			var ang := float(k) * PI * 0.5 + PI * 0.25
			_box(l, Vector3(cos(ang) * 0.145, -0.28, sin(ang) * 0.145), Vector3(0.018, 0.34, 0.018), brass)
		_torus(l, Vector3(0, -0.28, 0), 0.135, 0.155, brass)
		_cyl(l, Vector3(0, -0.46, 0), 0.15, 0.1, 0.05, brass, Vector3.ZERO, 8)
		_sph(l, Vector3(0, -0.51, 0), 0.03, brass, 1.0, 8)
		_light(l, Vector3(0, -0.3, 0), lantern_color, lantern_light_energy * sc, lantern_light_range * (0.6 + 0.4 * sc))

# ---------------------------------------------------------------- left wall: staff rack, scroll shelf, alchemy table

## Wooden rack with the six real staves (StaffModels) leaning in it, a header sign and a purple curtain swag above.
func _build_staff_rack(root: Node3D, stock: Array) -> void:
	var rack := Node3D.new()
	rack.name = "StaffRack"
	rack.position = Vector3(LEFT_X, 0.0, staff_rack_z)
	root.add_child(rack)
	var w := staff_spacing * 6.0 + 0.3
	var wood := _wood()
	var dark := _wood(Color(0.26, 0.16, 0.09))
	var brass := _brass()
	_solid_block(rack, Vector3(0.3, 1.0, 0.0), Vector3(0.6, 2.0, w))
	_box(rack, Vector3(0.32, 0.06, 0.0), Vector3(0.5, 0.12, w), dark) # foot tray
	_box(rack, Vector3(0.575, 0.1, 0.0), Vector3(0.03, 0.2, w + 0.04), wood) # tray front board (price tags)
	for sz: float in [-1.0, 1.0]:
		_box(rack, Vector3(0.06, 1.05, sz * w * 0.5), Vector3(0.1, 2.1, 0.1), wood)
		_beam(rack, Vector3(0.56, 0.0, sz * w * 0.5), Vector3(0.1, 1.95, sz * w * 0.5), 0.08, 0.08, wood) # A-frame leg
		_beam(rack, Vector3(0.36, 0.85, sz * w * 0.5), Vector3(0.08, 0.85, sz * w * 0.5), 0.06, 0.06, dark)
		_sph(rack, Vector3(0.06, 2.13, sz * w * 0.5), 0.07, brass, 1.0, 8)
	for sy: float in [0.5, 1.1, 1.9]:
		_box(rack, Vector3(0.03, sy, 0.0), Vector3(0.03, 0.17, w), dark) # back slats
	_box(rack, Vector3(0.1, 1.62, 0.0), Vector3(0.07, 0.07, w + 0.16), wood) # rail the staves lean on
	_box(rack, Vector3(0.1, 2.02, 0.0), Vector3(0.05, 0.26, w * 0.62), dark) # header sign
	_tag(rack, "STAVES", Vector3(0.13, 2.02, 0.0), 90.0, Color(1.0, 0.86, 0.5), 76)
	_pennants(rack, Vector3(0.13, 1.88, -w * 0.31), Vector3(0.13, 1.88, w * 0.31), 9, 0.13, [Color(0.5, 0.2, 0.55), Color(0.78, 0.6, 0.2), Color(0.16, 0.42, 0.5)])
	var mgr := get_node_or_null("/root/ShopManager")
	for i in mini(6, stock.size()):
		var e: Dictionary = stock[i]
		if str(e.get("kind", "")) != "staff":
			continue
		var el := str((e.get("item", {}) as Dictionary).get("staff", "Fire"))
		var zi := (float(i) - 2.5) * staff_spacing
		var col: Color = StaffModels.color_of(el)
		_torus(rack, Vector3(0.32, 0.125, zi), 0.035, 0.06, brass) # socket ring
		for pz: float in [-0.07, 0.07]:
			_cyl(rack, Vector3(0.17, 1.62, zi + pz), 0.012, 0.012, 0.16, brass, Vector3(0, 0, 90), 6) # rail pegs
		var holder := Node3D.new()
		holder.position = Vector3(0.32, staff_grip_height, zi)
		holder.rotation_degrees.z = staff_lean_degrees # head leans back onto the rail
		rack.add_child(holder)
		var staff := StaffModels.build(el)
		staff.rotation_degrees.y = 90.0 # show its profile to the aisle
		staff.scale = Vector3.ONE * staff_display_scale
		holder.add_child(staff)
		var price := int(mgr.call("magic_price", i)) if mgr != null else 0
		var tag := _tag(rack, "%s  %d" % [el.to_upper(), price], Vector3(0.592, 0.1, zi), 90.0, col.lightened(0.3), 24)
		_slots[i] = {"kind": "staff", "pos": rack.position + Vector3(0.24, 1.38, zi), "normal": Vector3(1, 0, 0), "dist": inspect_distance_staff, "node": holder, "tag": tag, "gone": false}
	# curtain swag on a rod above the rack, with a tail at each end
	var cloth := _cloth_mat(Color(0.3, 0.13, 0.36))
	_cyl(rack, Vector3(0.5, 2.92, 0.0), 0.02, 0.02, w + 0.8, wood, Vector3(90, 0, 0), 6)
	for sz: float in [-1.0, 1.0]:
		_box(rack, Vector3(0.25, 2.92, sz * (w * 0.5 + 0.3)), Vector3(0.5, 0.04, 0.04), _iron())
		_sph(rack, Vector3(0.5, 2.92, sz * (w * 0.5 + 0.42)), 0.045, brass, 1.0, 8)
		_cloth(rack, Vector3(0.5, 2.92, sz * (w * 0.5 + 0.1)), Vector3(0.5, 2.92, sz * (w * 0.5 + 0.36)), Vector3(0.48, 2.05, sz * (w * 0.5 + 0.16)), Vector3(0.48, 2.05, sz * (w * 0.5 + 0.3)), 0.0, cloth, Vector2.ONE, 0.02, 4, 6)
	_cloth(rack, Vector3(0.5, 2.93, -w * 0.5 - 0.3), Vector3(0.5, 2.93, w * 0.5 + 0.3), Vector3(0.04, 3.05, -w * 0.5 - 0.3), Vector3(0.04, 3.05, w * 0.5 + 0.3), 0.38, cloth, Vector2.ONE, 0.02, 16, 5)
	_cloth(rack, Vector3(0.52, 2.93, -w * 0.5 - 0.3), Vector3(0.52, 2.93, 0.0), Vector3(0.52, 2.7, -w * 0.5 - 0.3), Vector3(0.52, 2.7, 0.0), 0.3, _cloth_mat(Color(0.62, 0.45, 0.16)), Vector2.ONE, 0.01, 10, 3)
	_cloth(rack, Vector3(0.52, 2.93, 0.0), Vector3(0.52, 2.93, w * 0.5 + 0.3), Vector3(0.52, 2.7, 0.0), Vector3(0.52, 2.7, w * 0.5 + 0.3), 0.3, _cloth_mat(Color(0.62, 0.45, 0.16)), Vector2.ONE, 0.01, 10, 3)

## Cubby shelf over a cabinet: one cubby per scroll with its art card and rolled copies, price on the board under it.
func _build_scroll_shelf(root: Node3D, stock: Array) -> void:
	var shelf := Node3D.new()
	shelf.name = "ScrollShelf"
	shelf.position = Vector3(LEFT_X, 0.0, scroll_shelf_z)
	root.add_child(shelf)
	var w := 2.7
	var d := 0.5
	var wood := _wood()
	var dark := _wood(Color(0.27, 0.17, 0.1))
	var brass := _brass()
	_solid_block(shelf, Vector3(d * 0.5, 1.0, 0.0), Vector3(d, 2.0, w))
	_box(shelf, Vector3(d * 0.5, 0.425, 0.0), Vector3(d, 0.85, w), dark)
	_box(shelf, Vector3(d * 0.5 + 0.01, 0.04, 0.0), Vector3(d + 0.04, 0.08, w + 0.04), wood)
	for c in 5: # cabinet doors with knobs
		var dz := (float(c) - 2.0) * 0.5
		_box(shelf, Vector3(d + 0.008, 0.45, dz), Vector3(0.02, 0.64, 0.44), wood)
		_box(shelf, Vector3(d + 0.02, 0.45, dz), Vector3(0.012, 0.5, 0.3), dark)
		_sph(shelf, Vector3(d + 0.035, 0.5, dz + 0.17), 0.022, brass, 1.0, 8)
	_box(shelf, Vector3(d * 0.5 + 0.02, 0.875, 0.0), Vector3(d + 0.08, 0.05, w + 0.08), wood)
	_box(shelf, Vector3(0.015, 1.4, 0.0), Vector3(0.03, 1.0, w), dark) # back
	for sz: float in [-1.0, 1.0]:
		_box(shelf, Vector3(d * 0.5 - 0.02, 1.4, sz * (w * 0.5 - 0.03)), Vector3(d - 0.04, 1.04, 0.06), wood)
	for by: float in [1.4, 1.9]:
		_box(shelf, Vector3(d * 0.5 - 0.02, by, 0.0), Vector3(d - 0.04, 0.045, w), wood)
	for dv: float in [-0.75, -0.25, 0.25, 0.75]:
		_box(shelf, Vector3(d * 0.5 - 0.03, 1.4, dv), Vector3(d - 0.08, 1.0, 0.03), wood)
	_box(shelf, Vector3(0.08, 2.1, 0.0), Vector3(0.05, 0.3, w * 0.6), dark)
	_tag(shelf, "SCROLLS", Vector3(0.11, 2.1, 0.0), 90.0, Color(1.0, 0.86, 0.5), 76)
	_crate(shelf, Vector3(0.26, 1.925, -0.95), Vector3(0.4, 0.3, 0.55), 4.0)
	for k in 5: # loose rolls stacked on top
		_scroll_roll(shelf, Vector3(0.26, 1.975 + 0.09 * float(k / 3), 0.75 + 0.11 * float(k % 3) - 0.05 * float(k / 3)), 0.34, 0.048, Color(0.6, 0.2, 0.2).lerp(Color(0.2, 0.4, 0.7), _hash(k, 6)), Vector3(0, 8.0 * (_hash(k, 1) - 0.5), 0))
	var mgr := get_node_or_null("/root/ShopManager")
	var n := 0
	for i in stock.size():
		var e: Dictionary = stock[i]
		if str(e.get("kind", "")) != "scroll" or n >= 10:
			continue
		var id := str(e.get("id", ""))
		var col: Color = SpellSystem.scroll_colors.get(id, Color.WHITE)
		var cz := (float(n % 5) - 2.0) * 0.5
		var cy := 1.66 - float(n / 5) * 0.5
		n += 1
		var node := Node3D.new()
		node.position = Vector3(d - 0.1, cy, cz)
		shelf.add_child(node)
		_scroll_roll(node, Vector3(-0.12, -0.185, 0.13), 0.26, 0.048, col)
		_scroll_roll(node, Vector3(-0.14, -0.185, 0.02), 0.24, 0.044, col, Vector3(0, 6, 0))
		_scroll_roll(node, Vector3(-0.13, -0.1, 0.08), 0.25, 0.046, col, Vector3(0, -5, 0))
		var path := "res://assets/spells/scroll_%s.png" % id
		if ResourceLoader.exists(path):
			var tex := load(path) as Texture2D
			var card := Sprite3D.new()
			card.texture = tex
			card.pixel_size = scroll_card_height / maxf(float(tex.get_height()), 1.0)
			card.position = Vector3(0.06, 0.02, -0.1)
			card.rotation_degrees = Vector3(0.0, 90.0, 0.0)
			card.shaded = false
			node.add_child(card)
		_light(node, Vector3(0.12, 0.05, 0.0), col, 0.12, 0.7)
		var price := int(mgr.call("magic_price", i)) if mgr != null else 0
		var tag := _tag(shelf, "%s  %d" % [str(SpellSystem.SCROLL_NAMES.get(id, id)).to_upper(), price], Vector3(d + 0.005, cy - 0.262, cz), 90.0, col.lightened(0.35), 20)
		_slots[i] = {"kind": "scroll", "pos": shelf.position + Vector3(d, cy - 0.03, cz), "normal": Vector3(1, 0, 0), "dist": inspect_distance_scroll, "node": node, "tag": tag, "gone": false}

## Alchemy table (assets/furniture Table) with a big green flask on a burner, phials, mortar and an open book.
func _build_alchemy_corner(root: Node3D) -> void:
	var top := 0.85
	var table := _model(root, "Table.fbx", top, Vector3(-4.2, 0.0, -7.4), 90.0)
	if table == null: # model missing: plain wooden bench instead
		table = Node3D.new()
		table.position = Vector3(-4.4, 0.0, -7.4)
		root.add_child(table)
		_box(table, Vector3(0, top - 0.03, 0), Vector3(1.6, 0.06, 0.8), _wood(), true)
		for sx: float in [-0.7, 0.7]:
			for sz: float in [-0.32, 0.32]:
				_box(table, Vector3(sx, (top - 0.06) * 0.5, sz), Vector3(0.08, top - 0.06, 0.08), _wood(Color(0.27, 0.17, 0.1)))
	else:
		_against_wall(table, -1.0)
	var t := Node3D.new() # table-top dressing, world aligned
	t.position = table.position + Vector3(0.0, top, 0.0)
	root.add_child(t)
	var iron := _iron()
	# burner tripod with a blue flame under the big flask
	for k in 3:
		var ang := float(k) * TAU / 3.0
		_cyl(t, Vector3(cos(ang) * 0.07, 0.07, sin(ang) * 0.07), 0.008, 0.008, 0.15, iron, Vector3(sin(ang) * 14.0, 0, -cos(ang) * 14.0), 5)
	_torus(t, Vector3(0, 0.14, 0), 0.05, 0.065, iron)
	_cyl(t, Vector3(0, 0.03, 0), 0.03, 0.04, 0.06, _brass(), Vector3.ZERO, 8)
	_cyl(t, Vector3(0, 0.09, 0), 0.004, 0.022, 0.07, _glow(Color(0.3, 0.6, 1.0), 2.5), Vector3.ZERO, 6)
	_bottle(t, Vector3(0, 0.14, 0), Color(0.3, 1.0, 0.35), 0, 1.9)
	_light(t, Vector3(0.15, 0.35, 0.0), Color(0.35, 1.0, 0.4), 0.9, 3.2)
	_bottle(t, Vector3(0.05, 0.0, 0.3), Color(0.7, 0.3, 1.0), 1)
	_bottle(t, Vector3(-0.06, 0.0, 0.38), Color(1.0, 0.5, 0.15), 1, 0.85)
	_bottle(t, Vector3(0.1, 0.0, -0.3), Color(0.3, 0.7, 1.0), 2)
	# mortar and pestle
	_cyl(t, Vector3(-0.08, 0.04, -0.3), 0.065, 0.04, 0.08, _mat(Color(0.5, 0.5, 0.48), 0.8, 0.0), Vector3.ZERO, 10)
	_cyl(t, Vector3(-0.06, 0.1, -0.29), 0.012, 0.018, 0.14, _mat(Color(0.6, 0.6, 0.58), 0.7, 0.0), Vector3(0, 0, -28), 6)
	# open book
	for sz: float in [-1.0, 1.0]:
		var page := _box(t, Vector3(0.16, 0.022, 0.02 + sz * 0.075), Vector3(0.2, 0.02, 0.15), _mat(Color(0.88, 0.82, 0.66), 0.9, 0.0))
		page.rotation_degrees.x = sz * 7.0
	_box(t, Vector3(0.16, 0.008, 0.02), Vector3(0.22, 0.012, 0.32), _mat(Color(0.35, 0.1, 0.12), 0.8, 0.0))
	# sacks and a crate on the floor beside the table
	_crate(root, Vector3(-4.35, 0.0, -8.75), Vector3(0.8, 0.6, 0.8), 6.0)
	_crystal_jar(root, Vector3(-4.35, 0.63, -8.7), Color(0.4, 1.0, 0.5), 0.26)

# ---------------------------------------------------------------- right wall: tent, counter, merchant, potions

## Peaked patchwork tent over a panelled wooden counter with a cloth runner, the totems for sale, crystal jars and a brass register.
func _build_tent_counter(root: Node3D, stock: Array) -> void:
	var counter := Node3D.new()
	counter.name = "TentCounter"
	counter.position = Vector3(COUNTER_X, 0.0, COUNTER_Z)
	root.add_child(counter)
	var l := 4.2
	var wood := _wood()
	var dark := _wood(Color(0.26, 0.16, 0.09))
	var brass := _brass()
	_solid_block(counter, Vector3(0.0, 0.5, 0.0), Vector3(0.8, 1.0, l))
	_box(counter, Vector3(0.0, 0.05, 0.0), Vector3(0.78, 0.1, l), dark)
	_box(counter, Vector3(0.0, 0.5, 0.0), Vector3(0.7, 0.84, l - 0.08), wood)
	_box(counter, Vector3(0.0, COUNTER_TOP - 0.04, 0.0), Vector3(0.88, 0.08, l + 0.12), dark)
	for k in 8: # framed front panels
		var pz := -l * 0.5 + 0.04 + float(k) * (l - 0.08) / 7.0
		_box(counter, Vector3(-0.36, 0.5, pz), Vector3(0.03, 0.8, 0.07), dark)
		if k < 7:
			_sph(counter, Vector3(-0.375, 0.5, pz + (l - 0.08) / 14.0), 0.03, brass, 0.5, 8)
	for sy: float in [0.14, 0.86]:
		_box(counter, Vector3(-0.36, sy, 0.0), Vector3(0.03, 0.07, l - 0.08), dark)
	# cloth runner over the top, hanging down the front with a pennant hem
	var runner := _uv_mat(_rug_tex(Color(0.34, 0.14, 0.42), Color(0.82, 0.62, 0.25), Color(0.1, 0.3, 0.36)), 0.95)
	_cloth(counter, Vector3(-0.445, COUNTER_TOP + 0.004, -1.2), Vector3(0.44, COUNTER_TOP + 0.004, -1.2), Vector3(-0.445, COUNTER_TOP + 0.004, 1.2), Vector3(0.44, COUNTER_TOP + 0.004, 1.2), 0.0, runner, Vector2(0.37, 1.0), 0.002, 4, 6)
	_cloth(counter, Vector3(-0.447, COUNTER_TOP + 0.004, -1.2), Vector3(-0.452, 0.5, -1.2), Vector3(-0.447, COUNTER_TOP + 0.004, 1.2), Vector3(-0.452, 0.5, 1.2), 0.0, runner, Vector2(0.21, 1.0), 0.0, 3, 6)
	_pennants(counter, Vector3(-0.453, 0.5, -1.2), Vector3(-0.453, 0.5, 1.2), 10, 0.15, [Color(0.82, 0.62, 0.25), Color(0.34, 0.14, 0.42)])
	# totems for sale: carved stand, brass ring, floating icon
	var mgr := get_node_or_null("/root/ShopManager")
	var relic_is: Array[int] = []
	for i in stock.size():
		if str((stock[i] as Dictionary).get("kind", "")) == "relic":
			relic_is.append(i)
	for k in relic_is.size():
		var i := relic_is[k]
		var id := str((stock[i] as Dictionary).get("id", ""))
		var def := RelicDefs.get_def(id)
		var col: Color = def.get("color", rune_color)
		var tz := (float(k) - float(relic_is.size() - 1) * 0.5) * totem_spacing
		_cyl(counter, Vector3(-0.1, COUNTER_TOP + 0.035, tz), 0.09, 0.12, 0.06, dark, Vector3.ZERO, 10)
		_torus(counter, Vector3(-0.1, COUNTER_TOP + 0.07, tz), 0.075, 0.095, brass)
		_cyl(counter, Vector3(-0.1, COUNTER_TOP + 0.072, tz), 0.07, 0.07, 0.006, _glow(col, 1.6), Vector3.ZERO, 12)
		var node := Node3D.new()
		node.position = Vector3(-0.1, COUNTER_TOP + 0.12 + totem_icon_height * 0.5, tz)
		counter.add_child(node)
		var tex := RelicDefs.icon(id)
		if tex != null:
			var icon := Sprite3D.new()
			icon.texture = tex
			icon.pixel_size = totem_icon_height / maxf(float(tex.get_height()), 1.0)
			icon.rotation_degrees.y = -90.0
			icon.shaded = false
			node.add_child(icon)
		else:
			_sph(node, Vector3.ZERO, totem_icon_height * 0.35, _glow(col, 1.5))
		_torus(node, Vector3.ZERO, totem_icon_height * 0.6, totem_icon_height * 0.6 + 0.008, _glow(col, 2.0), Vector3(0, 0, 90))
		_light(node, Vector3(-0.2, 0.0, 0.0), col, 0.25, 1.2)
		_box(counter, Vector3(-0.37, COUNTER_TOP + 0.04, tz), Vector3(0.02, 0.075, 0.5), dark) # price plaque
		var price := int(mgr.call("magic_price", i)) if mgr != null else 0
		var tag := _tag(counter, "%s  %d" % [str(def.get("name", id)).to_upper(), price], Vector3(-0.383, COUNTER_TOP + 0.04, tz), -90.0, col.lightened(0.35), 18)
		_slots[i] = {"kind": "relic", "pos": counter.position + node.position, "normal": Vector3(-1, 0, 0), "dist": inspect_distance_totem, "node": node, "tag": tag, "gone": false, "base_y": node.position.y, "phase": float(k) * 1.7}
	if remedy_box_enabled:
		_build_remedy_box(counter)
	# crystal jars
	_crystal_jar(counter, Vector3(0.05, COUNTER_TOP, -1.78), Color(0.7, 0.3, 1.0), 0.36)
	_crystal_jar(counter, Vector3(-0.14, COUNTER_TOP, -1.5), Color(0.3, 0.6, 1.0), 0.27)
	_crystal_jar(counter, Vector3(0.2, COUNTER_TOP, -1.42), Color(1.0, 0.4, 0.8), 0.2)
	# brass cash register
	var reg := Node3D.new()
	reg.position = Vector3(0.05, COUNTER_TOP, 1.7)
	counter.add_child(reg)
	_box(reg, Vector3(0, 0.05, 0), Vector3(0.36, 0.1, 0.4), dark)
	_box(reg, Vector3(0, 0.17, 0), Vector3(0.3, 0.16, 0.34), brass)
	_box(reg, Vector3(-0.04, 0.31, 0), Vector3(0.2, 0.14, 0.3), brass)
	_cyl(reg, Vector3(-0.04, 0.39, 0), 0.1, 0.1, 0.3, brass, Vector3(90, 0, 0), 12)
	_box(reg, Vector3(-0.145, 0.33, 0), Vector3(0.01, 0.09, 0.22), _glow(Color(1.0, 0.8, 0.4), 0.9)) # price window
	_box(reg, Vector3(-0.155, 0.17, 0), Vector3(0.012, 0.1, 0.26), _mat(Color(0.5, 0.36, 0.14), 0.4, 0.9))
	for ky in 3:
		for kz in 4:
			_cyl(reg, Vector3(0.1 + float(ky) * 0.03, 0.27 + float(ky) * 0.035, -0.105 + float(kz) * 0.07), 0.02, 0.02, 0.02, _mat(Color(0.9, 0.88, 0.8), 0.5, 0.0), Vector3(0, 0, -35), 8)
	_cyl(reg, Vector3(0.02, 0.2, 0.2), 0.012, 0.012, 0.08, brass, Vector3(90, 0, 0), 6)
	_cyl(reg, Vector3(0.02, 0.25, 0.24), 0.01, 0.01, 0.12, brass, Vector3.ZERO, 6)
	_sph(reg, Vector3(0.02, 0.32, 0.24), 0.025, _mat(Color(0.3, 0.1, 0.1), 0.5, 0.0), 1.0, 8)
	# the tent: four poles, ridge beam, two sagging patchwork slopes, pennant valances
	var zr := l * 0.5 + 0.45
	var ridge := Vector3(0.85, 3.5, 0.0)
	var eave_f := Vector3(-0.85, 2.55, 0.0)
	var eave_b := Vector3(HALF_W - COUNTER_X - 0.08, 2.85, 0.0)
	var patch := _uv_mat(_patchwork_tex(), 0.95)
	for sz: float in [-1.0, 1.0]:
		var oz := Vector3(0, 0, sz * zr)
		_cyl(counter, Vector3(eave_f.x, eave_f.y * 0.5, sz * zr), 0.04, 0.05, eave_f.y, wood, Vector3.ZERO, 8)
		_cyl(counter, Vector3(ridge.x, ridge.y * 0.5, sz * zr), 0.045, 0.055, ridge.y, wood, Vector3.ZERO, 8)
		_sph(counter, ridge + oz + Vector3(0, 0.07, 0), 0.07, brass, 1.0, 8)
		_cyl(counter, Vector3(eave_f.x, 0.04, sz * zr), 0.1, 0.12, 0.08, _iron(), Vector3.ZERO, 8)
		_cyl(counter, Vector3(ridge.x, 0.04, sz * zr), 0.1, 0.12, 0.08, _iron(), Vector3.ZERO, 8)
		_pennants(counter, ridge + oz, eave_f + oz, 7, 0.24, [Color(0.6, 0.18, 0.2), Color(0.72, 0.5, 0.16), Color(0.2, 0.26, 0.56)])
		_pennants(counter, ridge + oz, eave_b + oz, 5, 0.22, [Color(0.26, 0.46, 0.26), Color(0.5, 0.2, 0.55)])
	_cyl(counter, ridge, 0.04, 0.04, zr * 2.0 + 0.2, wood, Vector3(90, 0, 0), 8)
	_cyl(counter, eave_f, 0.03, 0.03, zr * 2.0 + 0.2, wood, Vector3(90, 0, 0), 8)
	_cloth(counter, ridge - Vector3(0, 0, zr), eave_f - Vector3(0, 0, zr), ridge + Vector3(0, 0, zr), eave_f + Vector3(0, 0, zr), 0.14, patch, Vector2(2.0, 5.0), 0.02, 8, 14)
	_cloth(counter, ridge - Vector3(0, 0, zr), eave_b - Vector3(0, 0, zr), ridge + Vector3(0, 0, zr), eave_b + Vector3(0, 0, zr), 0.1, patch, Vector2(1.5, 5.0), 0.02, 6, 14)
	_pennants(counter, eave_f - Vector3(0, 0.02, zr), eave_f + Vector3(0, -0.02, zr), 16, 0.3, [Color(0.5, 0.2, 0.55), Color(0.72, 0.5, 0.16), Color(0.16, 0.42, 0.5), Color(0.6, 0.18, 0.2)])
	_tag(counter, merchant_title, Vector3(eave_f.x - 0.05, eave_f.y + 0.2, 0.0), -90.0, Color(1.0, 0.86, 0.5), 110)

## Open remedy box on the counter: dovetailed wooden case with brass corners, the lid propped back on a stay, a velvet
## tray holding two rows of corked red vials, a wax-sealed label and a soft red glow.
func _build_remedy_box(counter: Node3D) -> void:
	var b := Node3D.new()
	b.name = "RemedyBox"
	b.position = Vector3(-0.08, COUNTER_TOP + 0.004, remedy_box_counter_offset)
	b.rotation_degrees.y = 6.0
	counter.add_child(b)
	var wood := _wood(Color(0.33, 0.2, 0.1), 2.2)
	var dark := _wood(Color(0.2, 0.12, 0.07), 2.2)
	var brass := _brass()
	var velvet := _mat(Color(0.32, 0.04, 0.08), 0.95, 0.0)
	var w := 0.34 # across the counter (x), d along it (z)
	var d := 0.46
	var h := 0.15
	_box(b, Vector3(0, 0.012, 0), Vector3(w, 0.024, d), dark)
	for sx: float in [-1.0, 1.0]:
		_box(b, Vector3(sx * (w * 0.5 - 0.011), h * 0.5, 0), Vector3(0.022, h, d), wood)
	for sz: float in [-1.0, 1.0]:
		_box(b, Vector3(0, h * 0.5, sz * (d * 0.5 - 0.011)), Vector3(w, h, 0.022), wood)
		for sx: float in [-1.0, 1.0]: # brass corner straps
			_box(b, Vector3(sx * (w * 0.5 - 0.004), h * 0.5, sz * (d * 0.5 - 0.004)), Vector3(0.03, h + 0.006, 0.03), brass)
	_box(b, Vector3(0, 0.05, 0), Vector3(w - 0.05, 0.03, d - 0.05), velvet)
	_box(b, Vector3(-w * 0.5 - 0.004, h * 0.55, 0), Vector3(0.008, 0.05, 0.07), brass) # lock plate
	_sph(b, Vector3(-w * 0.5 - 0.01, h * 0.55, 0), 0.012, _iron(), 1.0, 6)
	# lid propped open on the merchant's side
	var lid := Node3D.new()
	lid.position = Vector3(w * 0.5, h, 0)
	lid.rotation_degrees.z = -112.0
	b.add_child(lid)
	_box(lid, Vector3(-w * 0.5, 0.02, 0), Vector3(w, 0.04, d), wood)
	_box(lid, Vector3(-w * 0.5, -0.004, 0), Vector3(w - 0.05, 0.012, d - 0.05), velvet)
	for sz: float in [-1.0, 1.0]:
		_box(lid, Vector3(-w * 0.5, 0.02, sz * (d * 0.5 - 0.004)), Vector3(w + 0.006, 0.046, 0.012), brass)
		_cyl(b, Vector3(w * 0.5, h, sz * d * 0.3), 0.012, 0.012, 0.06, brass, Vector3(90, 0, 0), 8) # hinges
	_beam(b, Vector3(0.1, h - 0.02, d * 0.5 - 0.03), Vector3(0.235, h + 0.17, d * 0.5 - 0.03), 0.008, 0.012, brass) # lid stay
	# two rows of vials in the tray
	var glass := _glass(Color(1.0, 0.6, 0.6, 0.25))
	var liquid := _glow(remedy_vial_color, 2.2)
	var cork := _mat(Color(0.55, 0.4, 0.24), 0.9, 0.0)
	for r in 2:
		for k in 5:
			var p := Vector3(-0.065 + float(r) * 0.13, 0.065, -0.17 + float(k) * 0.085)
			var tilt := Vector3(6.0 * (_hash(k, r + 40) - 0.5), 0.0, 8.0 * (_hash(k + 9, r) - 0.5))
			_cyl(b, p + Vector3(0, 0.05, 0), 0.02, 0.022, 0.1, liquid, tilt, 8)
			_cyl(b, p + Vector3(0, 0.06, 0), 0.026, 0.028, 0.13, glass, tilt, 8)
			_cyl(b, p + Vector3(0, 0.135, 0), 0.014, 0.014, 0.03, glass, tilt, 8)
			_cyl(b, p + Vector3(0, 0.158, 0), 0.016, 0.013, 0.024, cork, tilt, 8)
	# label card with a wax seal, leaning on the front
	var card := _box(b, Vector3(-w * 0.5 - 0.03, 0.06, 0.0), Vector3(0.004, 0.11, 0.26), _mat(Color(0.86, 0.8, 0.64), 0.9, 0.0))
	card.rotation_degrees.z = -14.0
	_sph(b, Vector3(-w * 0.5 - 0.045, 0.03, 0.1), 0.016, _mat(Color(0.6, 0.06, 0.08), 0.5, 0.0), 0.5, 8)
	var t := _tag(b, "REMEDIES", Vector3(-w * 0.5 - 0.052, 0.064, 0.0), -90.0, Color(0.36, 0.06, 0.06), 15)
	t.outline_size = 0
	t.rotation_degrees.x = 14.0
	_light(b, Vector3(-0.05, 0.3, 0.0), remedy_vial_color, 0.5, 1.6)

## Full health and every HP Stim-Pack for remedy_box_cost Data Chips. The result shows on the prompt line.
func _use_remedy_box() -> void:
	var full := RemedyHealth.current_health() >= RemedyHealth.max_health - 0.5 and RemedyStims.is_full()
	if RemedyHealth.is_dead:
		return
	if full:
		_remedy_msg = "%s // ALREADY FULL" % remedy_box_title
	elif RemedyChips.balance < remedy_box_cost:
		_remedy_msg = "%s // NOT ENOUGH CHIPS (%d)" % [remedy_box_title, remedy_box_cost]
	else:
		RemedyChips.spend(remedy_box_cost)
		RemedyHealth.heal(RemedyHealth.max_health)
		RemedyHealth.refill_overshield()
		RemedyStims.add(RemedyStims.stim_pack_max)
		RemedySfx.play_cha_ching(self)
		_remedy_msg = "HEALTH FULL // STIMS %d/%d" % [RemedyStims.count(), RemedyStims.stim_pack_max]
	_remedy_msg_until = _t + 2.2

## The merchant: rigged Mixamo mage playing its idle clip behind the counter, dressed with a hood, brass goggles, scarf and
## cape on its bones. Falls back to the techno statue when the rigged character is missing.
func _build_merchant(root: Node3D) -> void:
	_keeper = Node3D.new()
	_keeper.name = "MagicMerchant"
	_keeper.position = Vector3(COUNTER_X + 1.05, merchant_riser_height, COUNTER_Z + merchant_side_shift)
	if merchant_riser_height > 0.0:
		_box(root, Vector3(COUNTER_X + 1.05, merchant_riser_height * 0.5, COUNTER_Z + merchant_side_shift), Vector3(0.9, merchant_riser_height, 1.2), _wood(Color(0.3, 0.19, 0.1)))
	_keeper.rotation_degrees.y = -90.0 # faces the aisle
	root.add_child(_keeper)
	var lib: AnimationLibrary = load(MERCHANT_LIB) as AnimationLibrary if ResourceLoader.exists(MERCHANT_LIB) else null
	var model_path := str(lib.get_meta("model", "")) if lib != null else ""
	var ps: PackedScene = load(model_path) as PackedScene if model_path != "" and ResourceLoader.exists(model_path) else null
	var inst: Node3D = ps.instantiate() as Node3D if ps != null else null
	if inst == null or MixamoModel.skeleton_of(inst) == null:
		if inst != null:
			inst.free()
		_build_statue_merchant()
		return
	_keeper.add_child(MixamoModel.fit(inst, merchant_height))
	for old in inst.find_children("*", "AnimationPlayer", true, false):
		old.free()
	_keeper_anim = AnimationPlayer.new()
	inst.add_child(_keeper_anim)
	_keeper_anim.add_animation_library(&"", lib)
	_keeper_anim.playback_default_blend_time = 0.3
	for clip: String in ["idle", "aim"]:
		if lib.has_animation(StringName(clip)):
			_keeper_anim.play(StringName(clip))
			_keeper_anim.animation_finished.connect(func(_n: StringName) -> void: _keeper_anim.play(StringName(clip)))
			break
	_dress_merchant(inst)

func _dress_merchant(inst: Node3D) -> void:
	var skel := MixamoModel.skeleton_of(inst)
	var s := maxf(MixamoModel.relative(skel, _keeper).basis.get_scale().x, 0.0001)
	var cloth := _cloth_mat(merchant_cloth_color)
	var trim := _cloth_mat(merchant_cloth_color.lightened(0.25))
	var brass := _brass()
	var hb := MixamoModel.bone(skel, "Head")
	if hb >= 0:
		var att := BoneAttachment3D.new()
		skel.add_child(att)
		att.bone_name = skel.get_bone_name(hb)
		var h := Node3D.new() # metres, head bone space: +Y up, +Z out of the face
		h.scale = Vector3.ONE * merchant_hood_scale / s
		att.add_child(h)
		var cap := SphereMesh.new()
		cap.radius = 0.15
		cap.height = 0.16
		cap.is_hemisphere = true
		_mesh_node(h, cap, Vector3(0.0, 0.1, -0.01), cloth) # hood crown down to the brow
		_sph(h, Vector3(0.0, 0.05, -0.075), 0.14, cloth, 1.1, 12) # back of the hood
		_cyl(h, Vector3(0.0, 0.24, -0.13), 0.0, 0.07, 0.2, cloth, Vector3(-55, 0, 0), 8) # drooping peak
		_torus(h, Vector3(0.0, 0.1, 0.0), 0.135, 0.158, trim) # brim roll
		_torus(h, Vector3(0.0, 0.085, 0.01), 0.125, 0.14, _mat(Color(0.25, 0.15, 0.08), 0.7, 0.0)) # goggle strap
		for sx: float in [-1.0, 1.0]:
			_torus(h, Vector3(sx * 0.045, 0.085, 0.125), 0.026, 0.04, brass, Vector3(90, 0, 0))
			_cyl(h, Vector3(sx * 0.045, 0.085, 0.118), 0.03, 0.03, 0.02, brass, Vector3(90, 0, 0), 10)
			_cyl(h, Vector3(sx * 0.045, 0.085, 0.13), 0.026, 0.026, 0.008, _glow(rune_color, 2.2), Vector3(90, 0, 0), 10)
		_box(h, Vector3(0.0, 0.085, 0.125), Vector3(0.03, 0.012, 0.012), brass)
	var sb := MixamoModel.bone(skel, "Spine2")
	if sb >= 0:
		var att2 := BoneAttachment3D.new()
		skel.add_child(att2)
		att2.bone_name = skel.get_bone_name(sb)
		var c := Node3D.new()
		c.scale = Vector3.ONE / s
		att2.add_child(c)
		_sph(c, Vector3(0.0, 0.13, -0.02), 0.25, cloth, 0.5, 12) # shoulder mantle
		_torus(c, Vector3(0.0, 0.2, 0.02), 0.07, 0.13, trim) # scarf
		_box(c, Vector3(0.05, 0.08, 0.13), Vector3(0.07, 0.22, 0.02), trim) # scarf tail
		_cloth(c, Vector3(-0.22, 0.14, -0.13), Vector3(0.22, 0.14, -0.13), Vector3(-0.27, -0.75, -0.2), Vector3(0.27, -0.75, -0.2), -0.04, cloth, Vector2.ONE, 0.01, 8, 6) # cape
		_sph(c, Vector3(0.0, 0.13, 0.11), 0.03, _glow(rune_color, 1.8), 1.0, 8) # clasp gem

func _build_statue_merchant() -> void:
	var ps: PackedScene = load(STATUE_MODEL) as PackedScene if ResourceLoader.exists(STATUE_MODEL) else null
	if ps == null:
		return
	var model := ps.instantiate() as Node3D
	_keeper.add_child(model)
	var boxes: Array = []
	_collect_bounds(model, Transform3D.IDENTITY, boxes)
	if boxes.is_empty():
		return
	var total: AABB = boxes[0]
	for i in range(1, boxes.size()):
		total = total.merge(boxes[i])
	var sc := merchant_height / maxf(total.size.y, 0.01)
	model.scale = Vector3.ONE * sc
	model.position = Vector3(-total.get_center().x * sc, -total.position.y * sc, -total.get_center().z * sc)

## Potion shelves on the wall behind the merchant: three boards on brackets, rows of coloured bottles, crates below.
func _build_potion_shelves(root: Node3D) -> void:
	var unit := Node3D.new()
	unit.name = "PotionShelves"
	unit.position = Vector3(HALF_W - 0.02, 0.0, COUNTER_Z)
	root.add_child(unit)
	var wood := _wood()
	var dark := _wood(Color(0.26, 0.16, 0.09))
	var cols: Array = [Color(1.0, 0.25, 0.3), Color(0.3, 0.6, 1.0), Color(0.4, 1.0, 0.45), Color(0.8, 0.35, 1.0), Color(1.0, 0.75, 0.2), Color(0.25, 1.0, 0.9)]
	_box(unit, Vector3(-0.03, 1.65, 0.0), Vector3(0.04, 1.75, 3.7), dark)
	var row := 0
	for sy: float in [1.05, 1.6, 2.15]:
		_box(unit, Vector3(-0.19, sy, 0.0), Vector3(0.32, 0.04, 3.7), wood)
		_box(unit, Vector3(-0.345, sy + 0.035, 0.0), Vector3(0.02, 0.05, 3.7), dark) # lip
		for bz: float in [-1.6, -0.55, 0.55, 1.6]:
			_beam(unit, Vector3(-0.05, sy - 0.22, bz), Vector3(-0.3, sy - 0.02, bz), 0.03, 0.04, dark)
		for k in 10:
			var h := _hash(k + row * 13, 31)
			if h < 0.12:
				continue # a gap on the shelf
			_bottle(unit, Vector3(-0.2 + 0.05 * (_hash(k, row) - 0.5), sy + 0.02, -1.62 + float(k) * 0.36), cols[int(h * 5.99)], int(_hash(k * 3, row + 2) * 2.99), 0.9 + 0.3 * _hash(k, row + 5))
		row += 1
	_crate(unit, Vector3(-0.45, 0.0, -1.1), Vector3(0.7, 0.6, 0.9), 0.0)
	_crate(unit, Vector3(-0.45, 0.0, 1.0), Vector3(0.7, 0.72, 1.0), 0.0)
	_crystal_jar(unit, Vector3(-0.45, 0.635, -1.1), Color(0.3, 0.9, 1.0), 0.24)
	_light(unit, Vector3(-0.9, 2.2, 0.0), Color(1.0, 0.8, 0.6), 0.8, 4.5)

## Bookcases, crates, barrel, scroll basket and the stool in front of the counter.
func _build_clutter(root: Node3D) -> void:
	_against_wall(_model(root, "Bookcase_Books.fbx", 2.3, Vector3(4.4, 0.0, -4.3), -90.0), 1.0)
	_against_wall(_model(root, "Bookcase_Books.fbx", 2.3, Vector3(-4.4, 0.0, 7.0), 90.0), -1.0)
	_bottle(root, Vector3(4.55, 2.3, -4.0), Color(0.8, 0.35, 1.0), 0, 1.3)
	_bottle(root, Vector3(4.55, 2.3, -4.55), Color(1.0, 0.75, 0.2), 1, 1.2)
	_crystal_jar(root, Vector3(-4.55, 2.3, 7.2), Color(0.3, 0.6, 1.0), 0.3)
	_model(root, "Stool.fbx", 0.55, Vector3(1.75, 0.0, 2.35), 20.0, false)
	# basket of scrolls in front of the counter
	var basket := Node3D.new()
	basket.position = Vector3(1.8, 0.0, -1.35)
	root.add_child(basket)
	var straw := _tex_mat(_canvas_tex(Color(0.62, 0.48, 0.26)), 3.0, 0.95, 0.0)
	_cyl(basket, Vector3(0, 0.2, 0), 0.3, 0.24, 0.4, straw, Vector3.ZERO, 14)
	for ry: float in [0.06, 0.2, 0.39]:
		_torus(basket, Vector3(0, ry, 0), 0.25 + ry * 0.14, 0.285 + ry * 0.14, _mat(Color(0.45, 0.33, 0.16), 0.9, 0.0))
	_solid_block(basket, Vector3(0, 0.2, 0), Vector3(0.5, 0.4, 0.5))
	for k in 7:
		var ang := float(k) * 0.9
		var rr := 0.13 * float(k % 3) / 2.0 + 0.04
		_scroll_roll(basket, Vector3(cos(ang) * rr, 0.42 + 0.05 * _hash(k, 8), sin(ang) * rr), 0.4, 0.045, SpellSystem.scroll_colors.get(SpellSystem.SCROLL_IDS[k], Color.WHITE), Vector3(0, ang * 57.3, 78.0 + 20.0 * _hash(k, 2)))
	# crates by the doors and the exit, barrel with a jar
	_crate(root, Vector3(-4.3, 0.0, 11.6), Vector3(0.95, 0.8, 0.95), 4.0)
	_crate(root, Vector3(-4.32, 0.83, 11.55), Vector3(0.6, 0.5, 0.6), -12.0)
	_crate(root, Vector3(4.25, 0.0, 10.6), Vector3(1.0, 0.7, 1.0), -5.0)
	_crate(root, Vector3(4.3, 0.0, 12.0), Vector3(0.8, 1.0, 0.8), 8.0)
	_crate(root, Vector3(-4.2, 0.0, -11.3), Vector3(1.0, 0.9, 1.0), -6.0)
	_crate(root, Vector3(-4.25, 0.93, -11.35), Vector3(0.65, 0.45, 0.65), 15.0)
	_crate(root, Vector3(4.2, 0.0, -9.2), Vector3(0.9, 0.8, 1.1), 3.0)
	var burlap := _tex_mat(_canvas_tex(Color(0.55, 0.45, 0.3)), 3.0, 0.95, 0.0)
	for sd: Array in [[3.5, -10.5, 0.36], [3.9, -10.9, 0.3], [-3.5, 12.4, 0.33]]:
		var sack := _sph(root, Vector3(float(sd[0]), float(sd[2]) * 0.62, float(sd[1])), float(sd[2]), burlap, 0.62, 12)
		sack.scale = Vector3(1.0, 1.0, 1.2)
		_cyl(root, Vector3(float(sd[0]), float(sd[2]) * 1.24, float(sd[1])), 0.07, 0.04, 0.1, burlap, Vector3.ZERO, 8)
	var barrel := Node3D.new()
	barrel.position = Vector3(4.35, 0.0, -7.4)
	root.add_child(barrel)
	_cyl(barrel, Vector3(0, 0.45, 0), 0.3, 0.3, 0.9, _wood(Color(0.36, 0.22, 0.12), 2.0), Vector3.ZERO, 14)
	_cyl(barrel, Vector3(0, 0.45, 0), 0.345, 0.345, 0.5, _wood(Color(0.36, 0.22, 0.12), 2.0), Vector3.ZERO, 14)
	for hy: float in [0.1, 0.32, 0.58, 0.8]:
		_torus(barrel, Vector3(0, hy, 0), 0.3, 0.35 if hy > 0.2 and hy < 0.7 else 0.32, _iron())
	_solid_block(barrel, Vector3(0, 0.45, 0), Vector3(0.65, 0.9, 0.65))
	_crystal_jar(barrel, Vector3(0.0, 0.9, 0.0), Color(0.7, 0.3, 1.0), 0.3)

func _build_exit() -> void:
	var ex := Node3D.new()
	ex.name = "ExitPortal"
	ex.position = Vector3(0.0, 0.0, EXIT_Z)
	add_child(ex)
	var rib := _mat(Color(0.2, 0.21, 0.24), 0.45, 0.8)
	var brass := _brass()
	for sx: float in [-1.0, 1.0]:
		_box(ex, Vector3(sx * 1.85, 2.05, -0.1), Vector3(0.5, 4.1, 0.5), rib)
		_box(ex, Vector3(sx * 1.85, 0.3, 0.17), Vector3(0.56, 0.6, 0.06), _wood(Color(0.3, 0.19, 0.1)))
		for k in 5:
			_sph(ex, Vector3(sx * 1.85, 1.0 + float(k) * 0.7, 0.16), 0.05, brass, 0.6, 6)
	_box(ex, Vector3(0.0, 4.3, -0.1), Vector3(4.2, 0.5, 0.5), rib)
	_pennants(ex, Vector3(-1.6, 4.05, 0.18), Vector3(1.6, 4.05, 0.18), 9, 0.26, [Color(0.5, 0.2, 0.55), Color(0.72, 0.5, 0.16), Color(0.16, 0.42, 0.5)])
	var neon := _neon(Color(0.32, 1.85, 2.25))
	_box(ex, Vector3(-1.4, 1.9, 0.0), Vector3(0.2, 3.8, 0.2), neon)
	_box(ex, Vector3(1.4, 1.9, 0.0), Vector3(0.2, 3.8, 0.2), neon)
	_box(ex, Vector3(0.0, 3.8, 0.0), Vector3(3.0, 0.2, 0.2), neon)
	var field := _neon(Color(0.2, 1.1, 1.4, 0.35))
	field.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_box(ex, Vector3(0.0, 1.9, 0.0), Vector3(2.6, 3.6, 0.05), field)
	ex.add_child(_label3d("EXIT", Vector3(0.0, 4.32, 0.17), 64, Color(0.55, 1.0, 1.0)))
	_light(ex, Vector3(0.0, 2.0, 1.2), Color(0.3, 0.9, 1.0), 1.4, 6.0)
	exit_trigger = Area3D.new()
	exit_trigger.position = Vector3(0.0, 1.9, EXIT_Z + 0.4)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(2.8, 3.8, 1.2)
	cs.shape = sh
	exit_trigger.add_child(cs)
	add_child(exit_trigger)

func _build_hud() -> void:
	var hud := CanvasLayer.new()
	hud.name = "MagicShopCarHUD"
	hud.layer = 6
	add_child(hud)
	entry_flash = ColorRect.new()
	entry_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	entry_flash.color = Color(0, 0, 0, 0)
	entry_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(entry_flash)
	prompt_label = Label.new()
	prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_label.anchor_left = 0.0
	prompt_label.anchor_right = 1.0
	prompt_label.offset_top = -150.0
	prompt_label.offset_bottom = -100.0
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_label.add_theme_font_size_override("font_size", 28)
	prompt_label.add_theme_color_override("font_color", Color(0.55, 1.0, 1.0))
	prompt_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	prompt_label.add_theme_constant_override("outline_size", 8)
	if font != null:
		prompt_label.add_theme_font_override("font", font)
	prompt_label.visible = false
	hud.add_child(prompt_label)
	# inspect card (right side): which ware, name, kind, details, price, message, keys
	_inspect_panel = PanelContainer.new()
	_inspect_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_inspect_panel.anchor_left = 1.0
	_inspect_panel.anchor_right = 1.0
	_inspect_panel.anchor_top = 0.5
	_inspect_panel.anchor_bottom = 0.5
	_inspect_panel.offset_left = -480.0
	_inspect_panel.offset_right = -40.0
	_inspect_panel.offset_top = -210.0
	_inspect_panel.offset_bottom = 210.0
	_inspect_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.025, 0.06, 0.95)
	sb.border_color = rune_color
	sb.set_border_width_all(2)
	sb.border_width_left = 6
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(18.0)
	_inspect_panel.add_theme_stylebox_override("panel", sb)
	_inspect_labels["style"] = sb
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_inspect_panel.add_child(col)
	for d: Array in [["count", 14, Color(0.7, 0.66, 0.8)], ["name", 30, Color.WHITE], ["kind", 16, rune_color], ["body", 14, Color(0.86, 0.84, 0.92)], ["price", 24, Color(1.0, 0.82, 0.4)], ["msg", 18, Color(1.0, 0.4, 0.35)], ["keys", 14, Color(0.7, 0.66, 0.8)]]:
		var l := Label.new()
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_size_override("font_size", int(d[1]))
		l.add_theme_color_override("font_color", d[2] as Color)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		l.add_theme_constant_override("outline_size", 4)
		if font != null:
			l.add_theme_font_override("font", font)
		if str(d[0]) == "body":
			l.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.add_child(l)
		_inspect_labels[str(d[0])] = l
	(_inspect_labels["keys"] as Label).text = "A / D  BROWSE      E  BUY      Q  BACK"
	_inspect_panel.visible = false
	hud.add_child(_inspect_panel)

# ---------------------------------------------------------------- interaction

func _slot(i: int) -> Dictionary:
	return _slots[i] if i >= 0 and i < _slots.size() and _slots[i] is Dictionary else {}

## The ware of `kind` still for sale that is closest to the player. -1 = none left.
func _nearest_of(kind: String) -> int:
	var best := -1
	var best_d := INF
	for i in _slots.size():
		var s := _slot(i)
		if s.is_empty() or bool(s["gone"]) or str(s["kind"]) != kind:
			continue
		var d := player.global_position.distance_to(s["pos"] as Vector3)
		if d < best_d:
			best_d = d
			best = i
	return best

func _process(delta: float) -> void:
	_t += delta
	if _rune_ring != null:
		_rune_ring.rotation.y += deg_to_rad(rune_ring_spin_speed) * delta
		_rune_ring.position.y = rune_ring_position.y + sin(_t * 0.9) * rune_ring_bob_height
		_rune_inner.rotation.y -= deg_to_rad(rune_ring_spin_speed) * 2.4 * delta
	for k in _lanterns.size():
		var lp := _lanterns[k] as Node3D
		lp.rotation.z = deg_to_rad(lantern_sway_degrees) * sin(_t * 0.8 + float(k) * 1.3)
		lp.rotation.x = deg_to_rad(lantern_sway_degrees) * 0.6 * sin(_t * 0.63 + float(k) * 2.1)
	for i in _slots.size():
		var s := _slot(i)
		if not s.is_empty() and str(s["kind"]) == "relic" and not bool(s["gone"]):
			var tn := s["node"] as Node3D
			tn.position.y = float(s["base_y"]) + sin(_t * 1.6 + float(s["phase"])) * 0.018
			tn.rotation.y = sin(_t * 0.7 + float(s["phase"])) * 0.25
	if player == null or is_exiting:
		return
	var pp := player.global_position
	_prompt_target = ""
	var best := INF
	for zd: Array in [["staff", LEFT_X + 1.8, staff_rack_z, staff_spacing * 3.0, staff_interact_range], ["scroll", LEFT_X + 1.7, scroll_shelf_z, 1.25, scroll_interact_range], ["relic", COUNTER_X - 1.2, COUNTER_Z, 1.9, counter_interact_range]]:
		var d := Vector2(pp.x - float(zd[1]), maxf(absf(pp.z - float(zd[2])) - float(zd[3]), 0.0)).length()
		if d <= float(zd[4]) and d < best:
			best = d
			_prompt_target = str(zd[0])
	if remedy_box_enabled: # the box wins over the totems when you stand right at it
		var bd := Vector2(pp.x - (COUNTER_X - 0.9), pp.z - (COUNTER_Z + remedy_box_counter_offset)).length()
		if bd <= remedy_box_interact_range and bd - 1.0 < best:
			_prompt_target = "remedy"
	var free := _browse_i < 0 and not _browse_closing and bool(player.get("controls_enabled")) and not bool(player.get("inventory_open"))
	prompt_label.visible = _prompt_target != "" and free
	if prompt_label.visible:
		var left := _nearest_of(_prompt_target) >= 0
		match _prompt_target:
			"remedy":
				if _t < _remedy_msg_until:
					prompt_label.text = _remedy_msg
				elif remedy_box_cost > 0:
					prompt_label.text = "%s // PRESS E: FULL HEALTH + ALL VIALS (%d CHIPS)" % [remedy_box_title, remedy_box_cost]
				else:
					prompt_label.text = "%s // PRESS E: FULL HEALTH + ALL VIALS" % remedy_box_title
			"staff": prompt_label.text = "STAFF RACK // PRESS E TO BROWSE" if left else "STAFF RACK // SOLD OUT"
			"scroll": prompt_label.text = "SCROLL SHELF // PRESS E TO BROWSE"
			_: prompt_label.text = ("%s // PRESS E TO SEE THE TOTEMS" if left else "%s // TOTEMS SOLD OUT") % merchant_title
	if exit_trigger != null and exit_trigger.overlaps_body(player):
		_leave()

func _unhandled_input(event: InputEvent) -> void:
	if prompt_label != null and prompt_label.visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		get_viewport().set_input_as_handled()
		if _prompt_target == "remedy":
			_use_remedy_box()
		elif _browse_i < 0 and not _browse_closing:
			_begin_browse(_nearest_of(_prompt_target))

# ---------------------------------------------------------------- inspect + buy (camera glides in on one ware at a time)

## Next ware still for sale after `from` in direction `step` (wraps through staves, scrolls, totems). -1 = none left.
func _next_unsold(from: int, step: int) -> int:
	var n := _slots.size()
	for k in range(1, n + 1):
		var i := posmod(from + step * k, n)
		var s := _slot(i)
		if not s.is_empty() and not bool(s["gone"]):
			return i
	return -1

func _inspect_xform(i: int) -> Transform3D:
	var s := _slot(i)
	var target: Vector3 = s["pos"]
	var dist: float = s["dist"]
	target += Vector3.UP.cross(s["normal"] as Vector3).normalized() * dist * inspect_side_shift # ware left, card right
	var eye: Vector3 = target + (s["normal"] as Vector3) * dist + Vector3(0.0, 0.05, 0.0)
	return Transform3D(Basis.looking_at(target - eye, Vector3.UP), eye)

func _begin_browse(i: int) -> void:
	if i < 0 or player == null:
		return
	_prev_cam = get_viewport().get_camera_3d()
	if _prev_cam == null:
		return
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	if _inspect_cam == null:
		_inspect_cam = Camera3D.new()
		_inspect_cam.name = "InspectCamera"
		add_child(_inspect_cam)
		_inspect_light = _light(self, Vector3.ZERO, Color(1.0, 0.95, 0.9), inspect_light_energy, 2.8)
	_inspect_cam.fov = _prev_cam.fov
	_inspect_cam.global_transform = _prev_cam.global_transform
	_inspect_cam.make_current()
	_inspect_light.visible = true
	_inspect_panel.visible = true
	prompt_label.visible = false
	(_inspect_labels["msg"] as Label).text = ""
	_focus(i)

## Glides the camera to ware `i` and fills in its card.
func _focus(i: int) -> void:
	_browse_i = i
	var s := _slot(i)
	if _inspect_tween != null and _inspect_tween.is_valid():
		_inspect_tween.kill()
	_inspect_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_inspect_tween.tween_property(_inspect_cam, "global_transform", _inspect_xform(i), maxf(inspect_zoom_time, 0.05))
	_inspect_tween.tween_property(_inspect_cam, "fov", inspect_fov, maxf(inspect_zoom_time, 0.05))
	_inspect_light.global_position = (s["pos"] as Vector3) + (s["normal"] as Vector3) * 0.9 + Vector3(0.0, 0.35, 0.0)
	_refresh_card()

func _refresh_card() -> void:
	var mgr := get_node_or_null("/root/ShopManager")
	if mgr == null or _browse_i < 0:
		return
	var info: Dictionary = mgr.call("magic_info", _browse_i)
	var kind := str(info.get("kind", ""))
	var col: Color = info.get("color", Color.WHITE)
	var nth := 0
	var total := 0
	for i in _slots.size():
		var s := _slot(i)
		if not s.is_empty() and str(s["kind"]) == kind:
			total += 1
			if i <= _browse_i:
				nth += 1
	(_inspect_labels["style"] as StyleBoxFlat).border_color = col
	(_inspect_labels["count"] as Label).text = "%s %d / %d" % [{"staff": "STAFF", "scroll": "SCROLL", "relic": "TOTEM"}.get(kind, "ITEM"), nth, total]
	(_inspect_labels["name"] as Label).text = str(info.get("name", ""))
	var kl := _inspect_labels["kind"] as Label
	kl.text = str(info.get("kind_line", ""))
	kl.add_theme_color_override("font_color", col.lightened(0.2))
	(_inspect_labels["body"] as Label).text = str(info.get("body", ""))
	(_inspect_labels["price"] as Label).text = "SOLD" if bool(info.get("sold", false)) else "%d DATA CHIPS   (YOU HAVE %d)" % [int(info.get("price", 0)), int(info.get("balance", 0))]

func _browse_step(step: int) -> void:
	if _browse_busy:
		return
	var n := _next_unsold(_browse_i, step)
	if n >= 0 and n != _browse_i:
		(_inspect_labels["msg"] as Label).text = ""
		_focus(n)

## Buys the ware in view. A staff or totem lifts off its stand toward the camera and is gone; scrolls stay stocked.
func _browse_buy() -> void:
	var mgr := get_node_or_null("/root/ShopManager")
	if mgr == null or _browse_busy or _browse_i < 0:
		return
	var s := _slot(_browse_i)
	var res: Dictionary = mgr.call("buy_magic", _browse_i)
	var ok := bool(res.get("ok", false))
	var msg := _inspect_labels["msg"] as Label
	msg.text = ("BOUGHT // %s" % str(res.get("msg", ""))) if ok else str(res.get("msg", ""))
	msg.add_theme_color_override("font_color", Color(0.4, 1.0, 0.55) if ok else Color(1.0, 0.4, 0.35))
	if not ok:
		return
	var node := s.get("node") as Node3D
	_browse_busy = true
	if str(s["kind"]) == "scroll": # shelf stays stocked: the cubby just gives a little hop
		_refresh_card()
		if node != null:
			var hop := create_tween()
			hop.tween_property(node, "scale", Vector3.ONE * 1.12, 0.09)
			hop.tween_property(node, "scale", Vector3.ONE, 0.14)
			await hop.finished
		_browse_busy = false
		return
	s["gone"] = true
	var tag := s.get("tag") as Label3D
	if tag != null:
		tag.text = "SOLD"
		tag.modulate = Color(1.0, 0.3, 0.25)
	_refresh_card()
	if node != null:
		var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_property(node, "global_position", node.global_position + (s["normal"] as Vector3) * 0.7 + Vector3(0.0, 0.12, 0.0), maxf(inspect_buy_time, 0.05))
		tw.tween_property(node, "scale", Vector3.ONE * 0.02, maxf(inspect_buy_time, 0.05))
		await tw.finished
		node.queue_free()
	await get_tree().create_timer(0.35).timeout
	_browse_busy = false
	if _browse_i < 0:
		return
	var n := _next_unsold(_browse_i, 1)
	if n >= 0:
		_focus(n)
	else:
		_end_browse()

## Glides the camera back behind Space Nomad and hands the controls back.
func _end_browse() -> void:
	if _browse_i < 0 or _browse_closing:
		return
	_browse_i = -1
	_browse_closing = true
	_inspect_panel.visible = false
	_inspect_light.visible = false
	if _inspect_tween != null and _inspect_tween.is_valid():
		_inspect_tween.kill()
	if _prev_cam != null and is_instance_valid(_prev_cam):
		_inspect_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_inspect_tween.tween_property(_inspect_cam, "global_transform", _prev_cam.global_transform, maxf(inspect_zoom_time, 0.05))
		_inspect_tween.tween_property(_inspect_cam, "fov", _prev_cam.fov, maxf(inspect_zoom_time, 0.05))
		await _inspect_tween.finished
		_prev_cam.make_current()
	_browse_closing = false
	if player != null and not is_exiting and player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")

## While a ware is being inspected every key belongs to the inspect view (handled here, before the pause menu sees Esc).
func _input(event: InputEvent) -> void:
	if _browse_i < 0 or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	get_viewport().set_input_as_handled()
	match (event as InputEventKey).keycode:
		KEY_A, KEY_LEFT, KEY_W, KEY_UP: _browse_step(-1)
		KEY_D, KEY_RIGHT, KEY_S, KEY_DOWN: _browse_step(1)
		KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: _browse_buy()
		KEY_Q, KEY_ESCAPE, KEY_BACKSPACE: _end_browse()

# ---------------------------------------------------------------- exit flow

func _resolve_next_level_path() -> String:
	var n := next_level_scene.strip_edges()
	if n == "":
		return ""
	if not n.begins_with("res://"):
		n = "res://scenes/%s%s" % [n, "" if n.ends_with(".tscn") else ".tscn"]
	return n if ResourceLoader.exists(n) else ""

func _leave() -> void:
	if is_exiting:
		return
	is_exiting = true
	prompt_label.visible = false
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	if _resolve_next_level_path() == "":
		Engine.set_meta("infinity_train_return_to_hub", true)
	entry_flash.color = Color(0.84, 0.96, 1.0, 0.0)
	var tw := create_tween()
	tw.tween_property(entry_flash, "color:a", 1.0, maxf(exit_transition_delay, 0.15))
	tw.tween_callback(_go_next)

func _go_next() -> void:
	var p := _resolve_next_level_path()
	if p != "":
		SkyrimLoadingViewer.change_scene(p) # 3D loading viewer while the next car loads
	elif hub_scene_path != "" and ResourceLoader.exists(hub_scene_path):
		get_tree().change_scene_to_file(hub_scene_path)
