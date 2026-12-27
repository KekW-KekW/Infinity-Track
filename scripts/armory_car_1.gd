extends Node3D
## Armory Car (armory_car_1). The second shop: on the route map a Shop node asks "General Store" or "Armory" (route_map.gd).
## An arched industrial train car in gunmetal: steel ribs with amber strip lights, cyan strip lights along the walls and the
## roof spine, a grated walkway over a lit service trench. Left wall: pegboard gun racks and a hooded vendor behind a glass
## display counter. The guns on the pegboards are the game's real, buyable guns (weapon_archetype_models.gd), each rolled at
## a random valid rarity (ShopManager.armory_wall_stock): press E at a rack or at the vendor and the camera glides in on one
## gun at a time to inspect and buy it; a bought gun comes off the wall. Right wall: hanging armor and the holo bench, which is the ammo refill station (press E: ammo_crate_menu.gd,
## ShopManager group "Ammo Crate"). Military crates stand at both ends. The EXIT gate at the far end is always open.
## Hooks mirror shop_car_1.gd (next_level_scene, hub_scene_path, player_start, HealthHUD, shop music, TrainCarWobble in the scene).

const ShopGfx := preload("res://scripts/graphics_kit/shop_car_graphics.gd")
const HealthHUDScript := preload("res://scripts/health_hud.gd")
const VendingMenu := preload("res://scripts/vending_machine_menu.gd")
const AmmoMenu := preload("res://scripts/ammo_crate_menu.gd")
const ArmorMenu := preload("res://scripts/armor_wall_menu.gd") # armor wall: full set / refill screen
const WeaponDrops := preload("res://scripts/weapon_drops.gd") # WeaponDrops.manager().build_model = the real weapon models
const WeaponModels := preload("res://scripts/weapon_archetype_models.gd")
const TechnoSurfaces := preload("res://scripts/techno_surfaces.gd")
const Dressing := preload("res://scripts/armory_dressing.gd") # dressing pass: rack surrounds, sculpted armor, bench, reserve rack
const STATUE_MODEL := "res://assets/hub/techno_statue.glb"
const FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf" # same plain sign font as the Station Shop

const HALF_W := 5.0
const Z_MIN := -15.0
const Z_MAX := 15.0
const HEIGHT := 5.0
const ARCH_Y := 2.9 # where the straight wall ends and the arch starts
const EXIT_Z := -13.6
const WALK_HALF := 1.2 # half width of the grated walkway

@export var hub_scene_path: String = "res://scenes/hub.tscn"
## Car entered when the EXIT is walked into (RunManager overrides this per run). Empty = back to the hub.
@export var next_level_scene: String = ""
@export var exit_transition_delay: float = 0.65
@export var player_start: Vector3 = Vector3(0.0, 0.05, 11.0)

@export_group("Lighting")
@export var cyan_strip_color: Color = Color(0.25, 0.95, 1.0)
@export var amber_strip_color: Color = Color(1.0, 0.62, 0.16)
## Glow strength of the cyan / amber light strips themselves.
@export var cyan_strip_energy: float = 3.2
@export var amber_strip_energy: float = 2.8
## Brightness of the real lights behind the strips (cyan along the roof spine, amber at the racks and ribs).
@export var cyan_light_energy: float = 1.5
@export var amber_light_energy: float = 1.3
@export var ambient_color: Color = Color(0.34, 0.42, 0.5)
@export var ambient_energy: float = 0.42
@export var fog_density: float = 0.012
## Metres between the steel roof ribs.
@export var rib_spacing: float = 3.0

@export_group("Vendor Counter")
## Floor point under the centre of the glass counter (it runs along the left wall, glass facing the aisle).
@export var vendor_counter_position: Vector3 = Vector3(-2.7, 0.0, -4.0)
## Turn of the counter (degrees). 90 = glass front facing the aisle (+X).
@export var vendor_counter_yaw_deg: float = 90.0
@export var vendor_counter_scale: float = 1.0
## Vendor height in metres.
@export var vendor_height: float = 2.0
## Extra yaw (degrees) if the statue's face does not point at the aisle.
@export var vendor_yaw_offset_deg: float = 0.0
## How close (metres from the front of the counter) Space Nomad must stand for the "PRESS E" prompt.
@export var vendor_interact_range: float = 2.6
## Name on the sign and on the shop screen.
@export var vendor_title: String = "ARMORY"

@export_group("Ammo Station")
## The holo bench on the right wall: press E to refill ranged weapons (ShopManager group "Ammo Crate").
@export var ammo_station_enabled: bool = true
@export var ammo_station_position: Vector3 = Vector3(4.25, 0.0, -4.0)
## Turn of the bench (degrees). -90 = back against the right wall, front facing the aisle.
@export var ammo_station_yaw_deg: float = -90.0
@export var ammo_station_scale: float = 1.0
@export var ammo_station_interact_range: float = 2.0
@export var ammo_station_title: String = "AMMO REFILL"
@export var holo_color: Color = Color(0.3, 0.95, 1.0)
## Degrees per second the hologram turns.
@export var holo_spin_speed: float = 40.0
@export var holo_bob_height: float = 0.04

@export_group("Grenade Vending Machine")
## The black grenade vending machine from the General Store, on the left wall between the vendor's rack and the crates
## (stock: ShopManager group "Grenade Vending Machine").
@export var grenade_machine_enabled: bool = true
## Floor point under the centre of the machine.
@export var grenade_machine_position: Vector3 = Vector3(-4.36, 0.0, -8.28)
## Turn of the machine (degrees). 90 = back against the left wall, glass facing the aisle.
@export var grenade_machine_yaw_deg: float = 90.0
## Uniform scale of the machine (1.0 = 1.9 m tall).
@export var grenade_machine_scale: float = 1.0
## How close (metres from its front) Space Nomad must stand for its "PRESS E" prompt.
@export var grenade_machine_interact_range: float = 1.8
## Highest rarity its throwables can roll (0 Common .. 4 Legendary).
@export_range(0, 4) var grenade_machine_max_rarity: int = 1
## Name on the machine's header (3D sign and screen).
@export var grenade_machine_title: String = "GRENADES"

@export_group("Wall Guns")
## Size of the real guns hanging on the pegboards (the hand uses 1.4).
@export var wall_gun_scale: float = 1.4
@export var wall_pistol_scale: float = 1.5
## How close (metres from the spot in front of a wall gun) Space Nomad must stand for its "PRESS E TO INSPECT" prompt.
@export var wall_gun_interact_range: float = 1.5
## Inspect camera: metres from the wall for long guns / pistols, field of view, seconds per glide.
@export var inspect_distance_long: float = 2.3
@export var inspect_distance_pistol: float = 1.0
## How far the view is pushed sideways so the gun sits left of the info card (fraction of the camera distance).
@export var inspect_side_shift: float = 0.33
@export var inspect_fov: float = 50.0
@export var inspect_zoom_time: float = 0.55
## Seconds a bought gun takes to come off the wall.
@export var inspect_buy_time: float = 0.4
## Light on the gun being inspected.
@export var inspect_light_energy: float = 0.6

@export_group("Techno Surfaces")
## Walls, deck and roof use the project's techno textures (assets/Environment, techno_surfaces.gd). False = procedural plating.
@export var use_techno_textures: bool = true
@export var techno_wall_tile: float = 0.22
@export var techno_floor_tile: float = 0.3
@export var techno_ceiling_tile: float = 0.22
@export var techno_neon: float = 0.3

@export_group("Props")
@export var gun_racks_enabled: bool = true
@export var ceiling_hooks_enabled: bool = true
@export var hanging_armor_enabled: bool = true
@export var crates_enabled: bool = true
@export var crate_color: Color = Color(0.27, 0.31, 0.17)
@export_group("Armor Wall")
## Press E at the BODY ARMOR // HELMETS wall: buy a full armor set or refill health + Stim-Packs (armor_wall_menu.gd).
@export var armor_wall_menu_enabled: bool = true
@export var armor_wall_interact_range: float = 1.7
## Data Chips for the full set (helmet, necklace, body, gauntlet, boots; the whole set shares one rarity).
@export var armor_set_cost: int = 300
## Chances that the set is Rare / Epic / Legendary.
@export var armor_set_rare_chance: float = 70.0
@export var armor_set_epic_chance: float = 20.0
@export var armor_set_legendary_chance: float = 10.0
## Data Chips to refill health and every Stim-Pack.
@export var armor_refill_cost: int = 50
@export var armor_refill_overshield: bool = true
@export var armor_wall_title: String = "BODY ARMOR"
@export_group("Props")
## Detail pass (armory_dressing.gd): framed racks, sculpted armor, optics case, caged reserve rack, gunsmith bench.
@export var armory_dressing_enabled: bool = true

var player: CharacterBody3D
var font: Font
var is_exiting: bool = false
var exit_trigger: Area3D
var prompt_label: Label
var entry_flash: ColorRect
var _shop: CanvasLayer
var _counter: Node3D
var _keeper: Node3D
var _ammo_station: Node3D
var _grenade_machine: Node3D
var _holo: Node3D
var _prompt_target: String = ""
## Wall guns in wall order: {rack, local, id, pistol, hide_vendor, tag, node, pos, normal, price_label}.
var _wall_slots: Array = []
var _prompt_rack_i: int = -1
var _browse_i: int = -1
var _browse_busy: bool = false
var _browse_closing: bool = false
var _inspect_cam: Camera3D
var _prev_cam: Camera3D
var _inspect_light: OmniLight3D
var _inspect_tween: Tween
@export_group("Graphics Pass")
## Master switch for the Graphics Pass (scripts/graphics_kit/shop_car_graphics.gd). Visual only.
@export var graphics_pass_enabled: bool = true
## 0 off, 1 low (materials + dust), 2 medium (adds SSAO, volumetric light shafts, decals, SSS), 3 high.
@export_range(0, 3) var graphics_quality_tier: int = 2
@export var god_ray_strength: float = 0.6
@export var volumetric_fog_scale: float = 1.0
@export var emissive_fake_light_strength: float = 0.5
@export var ambient_particle_amount: float = 1.0
@export var foliage_density: float = 1.0
@export var procedural_detail_density: float = 1.0
@export var color_grade_strength: float = 0.7
@export var enemy_rim_strength: float = 0.5
@export var enemy_sss_strength: float = 0.3
@export var enemy_emissive_scale: float = 1.3
@export var enemy_particle_amount: float = 0.5

var _inspect_panel: PanelContainer
var _inspect_labels: Dictionary = {}
var _t: float = 0.0
var _tex_cache: Dictionary = {}
var _last_prompt_key: String = "<none>" # perf: non-vendor prompt text is only rewritten when the target changes

func _ready() -> void:
	player = get_node_or_null("Player") as CharacterBody3D
	if ResourceLoader.exists(FONT_PATH):
		font = load(FONT_PATH) as Font
	_build_environment()
	_build_room()
	_build_counter()
	_build_vendor()
	_mount_wall_guns()
	if ammo_station_enabled:
		_build_ammo_station()
	if grenade_machine_enabled:
		_build_grenade_machine()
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
	entry_flash.color = Color(0.0, 0.03, 0.05, 1.0)
	create_tween().tween_property(entry_flash, "color:a", 0.0, 0.7)
	ShopGfx.apply(self, "armory")

# ---------------------------------------------------------------- textures (procedural)

func _hash(x: int, y: int) -> float:
	var n: int = (x * 374761393 + y * 668265263) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n & 0xffff) / 65535.0

## Riveted gunmetal plating: panel seams, corner rivets, brushed streaks, scuffs and a few oil stains.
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

## Steel bar grating with see-through holes (alpha).
func _grate_tex() -> ImageTexture:
	if _tex_cache.has("grate"):
		return _tex_cache["grate"]
	var size := 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	for y in range(size):
		for x in range(size):
			var bx := x % 16
			var by := y % 32
			var bar := bx < 5 or by < 4
			var c := Color(0.2, 0.22, 0.25) * (0.85 + 0.3 * _hash(x / 3, y / 3))
			if bx == 0 or by == 0:
				c *= 1.5 # worn top edge
			if bx == 4 or by == 3:
				c *= 0.5
			c.a = 1.0 if bar else 0.0
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache["grate"] = tex
	return tex

## Perforated pegboard: a grid of dark holes in painted steel.
func _pegboard_tex() -> ImageTexture:
	if _tex_cache.has("peg"):
		return _tex_cache["peg"]
	var size := 256
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGB8)
	for y in range(size):
		for x in range(size):
			var c := Color(0.16, 0.18, 0.2) * (0.9 + 0.18 * _hash(x / 2, y / 2))
			var d := Vector2((x % 16) - 8, (y % 16) - 8).length()
			if d < 2.6:
				c = Color(0.015, 0.015, 0.02)
			elif d < 3.6:
				c *= 1.35
			if _hash(x / 21 + 3, y / 5 + 9) > 0.965:
				c *= 1.2
			c.a = 1.0
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache["peg"] = tex
	return tex

## Black / amber hazard chevrons, chipped.
func _hazard_tex() -> ImageTexture:
	if _tex_cache.has("hazard"):
		return _tex_cache["hazard"]
	var size := 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGB8)
	for y in range(size):
		for x in range(size):
			var stripe := ((x + y) / 16) % 2 == 0
			var c := (Color(0.95, 0.66, 0.08) if stripe else Color(0.05, 0.05, 0.055)) * (0.8 + 0.3 * _hash(x / 2, y / 2))
			if _hash(x / 5 + 11, y / 5 + 2) > 0.9:
				c = c.lerp(Color(0.2, 0.2, 0.21), 0.7) # chipped paint
			c.a = 1.0
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache["hazard"] = tex
	return tex

## Painted crate boards: slats with dark gaps, worn edges and scuffs.
func _crate_tex(base: Color) -> ImageTexture:
	var key := "crate_%s" % base.to_html()
	if _tex_cache.has(key):
		return _tex_cache[key]
	var size := 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGB8)
	for y in range(size):
		for x in range(size):
			var row := y / 32
			var c := base * (0.82 + 0.28 * _hash(row, 5)) * (0.86 + 0.22 * _hash(x / 9 + row * 13, y / 2))
			if y % 32 < 2:
				c = base * 0.25
			if _hash(x / 4 + 17, y / 4 + 3) > 0.94:
				c = c.lerp(Color(0.42, 0.4, 0.33), 0.55) # bare scuffs
			c.a = 1.0
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex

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

func _plate(col: Color = Color(0.2, 0.22, 0.25), panels: int = 2, scale_m: float = 0.4) -> StandardMaterial3D:
	return _tex_mat(_plate_tex(col, panels), scale_m, 0.48, 0.75)

## The project's techno texture for walls / deck / roof (triplanar), or `fallback` when switched off or the file is missing.
func _surface(paths: Array, tile: float, tint: Color, fallback: StandardMaterial3D) -> StandardMaterial3D:
	if not use_techno_textures:
		return fallback
	var tex := TechnoSurfaces.load_tex(paths)
	return TechnoSurfaces._triplanar_mat(tex, tile, tint, 0.6, techno_neon) if tex != null else fallback

func _steel() -> StandardMaterial3D:
	return _mat(Color(0.5, 0.52, 0.56), 0.32, 0.9)

func _gunmetal() -> StandardMaterial3D:
	return _mat(Color(0.11, 0.115, 0.13), 0.42, 0.8)

func _polymer() -> StandardMaterial3D:
	return _mat(Color(0.035, 0.036, 0.04), 0.7, 0.1)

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

## See-through additive hologram material.
func _holo_mat(alpha: float = 0.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(holo_color.r, holo_color.g, holo_color.b, alpha)
	return m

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

## Invisible solid box collider (local to `parent`).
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

## Thin beam between two points in the XY plane (its width runs along Z).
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

## Flat stencil text painted on a surface (no outline, no billboard).
func _stencil(parent: Node, text: String, pos: Vector3, px: float, col: Color, size: int = 48) -> Label3D:
	var l := _label3d(text, pos, size, col)
	l.pixel_size = px
	l.outline_size = 0
	parent.add_child(l)
	return l

func _light(parent: Node, pos: Vector3, col: Color, energy: float, rng: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	parent.add_child(l)
	return l

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.015, 0.02)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ambient_color
	env.ambient_light_energy = ambient_energy
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.08
	env.fog_enabled = true
	env.fog_light_color = Color(0.08, 0.16, 0.2)
	env.fog_density = fog_density
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

# ---------------------------------------------------------------- the car

## Point `i` of 10 along the roof arch on side `sx` (-1 left, 1 right): 0 = top of the wall, 10 = roof centre.
func _arch(sx: float, i: int, z: float, inset: float = 0.08) -> Vector3:
	var ang := float(i) / 10.0 * PI * 0.5
	return Vector3(sx * (HALF_W - inset) * cos(ang), ARCH_Y + (HEIGHT - 0.1 - ARCH_Y) * sin(ang), z)

func _build_room() -> void:
	var root := Node3D.new()
	root.name = "ArmoryCarWorld"
	add_child(root)
	var span := Z_MAX - Z_MIN
	var cz := (Z_MAX + Z_MIN) * 0.5
	var wall := _surface(TechnoSurfaces.WALL_PATHS, techno_wall_tile, Color(0.5, 0.55, 0.62), _plate(Color(0.19, 0.21, 0.24), 2, 0.4))
	var dark := _plate(Color(0.1, 0.11, 0.13), 2, 0.5)
	# Shell: side walls, end bulkheads, a flat cap above the arch.
	_box(root, Vector3(-HALF_W - 0.1, HEIGHT * 0.5, cz), Vector3(0.2, HEIGHT, span), wall, true)
	_box(root, Vector3(HALF_W + 0.1, HEIGHT * 0.5, cz), Vector3(0.2, HEIGHT, span), wall, true)
	_box(root, Vector3(0.0, HEIGHT * 0.5, Z_MAX + 0.1), Vector3(HALF_W * 2.0, HEIGHT, 0.2), wall, true)
	_box(root, Vector3(0.0, HEIGHT * 0.5, Z_MIN - 0.1), Vector3(HALF_W * 2.0, HEIGHT, 0.2), wall, true)
	_box(root, Vector3(0.0, HEIGHT + 0.2, cz), Vector3(HALF_W * 2.0, 0.2, span), dark, true)
	_build_floor(root)
	_build_arch(root)
	_build_wall_trim(root)
	_build_bulkhead(root)
	if gun_racks_enabled:
		_build_gun_racks(root)
	if hanging_armor_enabled:
		_build_hanging_armor(root)
	if crates_enabled:
		_build_crates(root)
	if ceiling_hooks_enabled:
		_build_ceiling_hooks(root)
	if armory_dressing_enabled:
		Dressing.build(self, root)

## Steel deck plates either side of a grated walkway; under the grate a service trench with pipes and cyan light.
func _build_floor(root: Node3D) -> void:
	var span := Z_MAX - Z_MIN
	var cz := (Z_MAX + Z_MIN) * 0.5
	var deck := _surface(TechnoSurfaces.FLOOR_PATHS, techno_floor_tile, Color(0.55, 0.6, 0.68), _plate(Color(0.15, 0.165, 0.19), 2, 0.5))
	var side_w := HALF_W - WALK_HALF
	for sx: float in [-1.0, 1.0]:
		_box(root, Vector3(sx * (WALK_HALF + side_w * 0.5), -0.1, cz), Vector3(side_w, 0.2, span), deck, true)
		# hazard edging with an amber strip light let into it
		_box(root, Vector3(sx * (WALK_HALF + 0.1), 0.004, cz), Vector3(0.2, 0.012, span), _tex_mat(_hazard_tex(), 1.6, 0.7, 0.2))
		_box(root, Vector3(sx * (WALK_HALF + 0.27), 0.006, cz), Vector3(0.05, 0.014, span), _glow(amber_strip_color, amber_strip_energy))
	# walkable (invisible) top of the trench
	_solid_block(root, Vector3(0.0, -0.1, cz), Vector3(WALK_HALF * 2.0, 0.2, span))
	var grate := _tex_mat(_grate_tex(), 2.2, 0.4, 0.85)
	grate.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	grate.alpha_scissor_threshold = 0.5
	grate.cull_mode = BaseMaterial3D.CULL_DISABLED
	_box(root, Vector3(0.0, -0.02, cz), Vector3(WALK_HALF * 2.0, 0.03, span), grate)
	var steel := _steel()
	var z := Z_MAX - 0.75
	while z > Z_MIN:
		_box(root, Vector3(0.0, -0.045, z), Vector3(WALK_HALF * 2.0, 0.05, 0.09), steel) # cross bearers under the grate
		z -= 1.5
	# the trench
	var pit := _mat(Color(0.03, 0.035, 0.04), 0.8, 0.3)
	_box(root, Vector3(0.0, -0.75, cz), Vector3(WALK_HALF * 2.0, 0.1, span), pit)
	for sx: float in [-1.0, 1.0]:
		_box(root, Vector3(sx * WALK_HALF, -0.4, cz), Vector3(0.06, 0.62, span), pit)
		_box(root, Vector3(sx * (WALK_HALF - 0.1), -0.62, cz), Vector3(0.05, 0.03, span), _glow(cyan_strip_color, cyan_strip_energy))
		_cyl(root, Vector3(sx * 0.62, -0.5, cz), 0.09, 0.09, span, _mat(Color(0.3, 0.2, 0.12), 0.5, 0.8), Vector3(90, 0, 0), 10)
		_cyl(root, Vector3(sx * 0.3, -0.58, cz), 0.05, 0.05, span, steel, Vector3(90, 0, 0), 8)
	z = Z_MAX - 2.0
	while z > Z_MIN:
		for sx: float in [-1.0, 1.0]:
			_cyl(root, Vector3(sx * 0.62, -0.5, z), 0.115, 0.115, 0.1, steel, Vector3(90, 0, 0), 10) # pipe flanges
		z -= 4.0
	for lz: float in [9.0, 0.0, -9.0]:
		_light(root, Vector3(0.0, -0.35, lz), cyan_strip_color, cyan_light_energy * 0.6, 4.5)

## Arched roof: curved plating, steel ribs with an amber light strip on each, and a cyan light spine along the top.
func _build_arch(root: Node3D) -> void:
	var span := Z_MAX - Z_MIN
	var cz := (Z_MAX + Z_MIN) * 0.5
	var roof := _surface(TechnoSurfaces.CEILING_PATHS, techno_ceiling_tile, Color(0.36, 0.4, 0.46), _plate(Color(0.13, 0.145, 0.17), 1, 0.3))
	for sx: float in [-1.0, 1.0]:
		for i in 10:
			var a := _arch(sx, i, cz, -0.06)
			var b := _arch(sx, i + 1, cz, -0.06)
			var d := b - a
			var panel := _box(root, (a + b) * 0.5, Vector3(d.length() + 0.08, 0.1, span), roof)
			panel.rotation.z = atan2(d.y, d.x)
	var rib := _gunmetal()
	var steel := _steel()
	var amber := _glow(amber_strip_color, amber_strip_energy)
	var z := Z_MAX - 1.5
	var n := 0
	while z > Z_MIN + 0.5:
		for sx: float in [-1.0, 1.0]:
			var prev := _arch(sx, 0, z)
			for i in range(1, 11):
				var p := _arch(sx, i, z)
				_beam(root, prev, p, 0.22, 0.36, rib)
				_beam(root, prev, p, 0.26, 0.07, amber) # light strip let into the rib
				if i % 2 == 0:
					for bz: float in [-0.13, 0.13]:
						_sph(root, p + Vector3(0, 0, bz), 0.045, steel, 0.6, 6) # bolt heads
				prev = p
			# wall post under the rib, with a footing
			_box(root, Vector3(sx * (HALF_W - 0.11), ARCH_Y * 0.5, z), Vector3(0.22, ARCH_Y, 0.36), rib)
			_box(root, Vector3(sx * (HALF_W - 0.14), ARCH_Y * 0.5, z), Vector3(0.24, ARCH_Y - 0.5, 0.07), amber)
			_box(root, Vector3(sx * (HALF_W - 0.2), 0.12, z), Vector3(0.4, 0.24, 0.56), steel)
		if n % 2 == 0:
			for sx: float in [-1.0, 1.0]:
				_light(root, Vector3(sx * 3.4, 3.5, z), amber_strip_color, amber_light_energy * 0.7, 6.0)
		n += 1
		z -= maxf(rib_spacing, 1.0)
	# cyan light spine in a steel housing along the roof centre, with cable trays either side
	_box(root, Vector3(0.0, HEIGHT - 0.2, cz), Vector3(0.5, 0.1, span), rib)
	_box(root, Vector3(0.0, HEIGHT - 0.27, cz), Vector3(0.16, 0.06, span - 0.6), _glow(cyan_strip_color, cyan_strip_energy))
	for sx: float in [-1.0, 1.0]:
		_box(root, Vector3(sx * 0.21, HEIGHT - 0.27, cz), Vector3(0.04, 0.09, span), steel)
		_cyl(root, Vector3(sx * 0.75, HEIGHT - 0.3, cz), 0.035, 0.035, span, _polymer(), Vector3(90, 0, 0), 8)
		_cyl(root, Vector3(sx * 0.86, HEIGHT - 0.33, cz), 0.025, 0.025, span, _mat(Color(0.5, 0.1, 0.08), 0.6, 0.1), Vector3(90, 0, 0), 8)
	for lz: float in [11.0, 5.0, -1.0, -7.0, -12.5]:
		_light(root, Vector3(0.0, HEIGHT - 0.9, lz), cyan_strip_color, cyan_light_energy, 8.5)

## Wall dressing: cyan strip light at the top of each wall, kick plates, conduit runs, vents and stencilled bay numbers.
func _build_wall_trim(root: Node3D) -> void:
	var span := Z_MAX - Z_MIN
	var cz := (Z_MAX + Z_MIN) * 0.5
	var steel := _steel()
	var dark := _gunmetal()
	for sx: float in [-1.0, 1.0]:
		var wx := sx * (HALF_W - 0.03)
		# cyan strip in a channel where the wall meets the arch
		_box(root, Vector3(sx * (HALF_W - 0.07), ARCH_Y - 0.06, cz), Vector3(0.14, 0.16, span), dark)
		_box(root, Vector3(sx * (HALF_W - 0.15), ARCH_Y - 0.06, cz), Vector3(0.03, 0.07, span), _glow(cyan_strip_color, cyan_strip_energy))
		# kick plate with an amber strip above it
		_box(root, Vector3(sx * (HALF_W - 0.06), 0.25, cz), Vector3(0.12, 0.5, span), _plate(Color(0.1, 0.11, 0.125), 4, 0.9))
		_box(root, Vector3(sx * (HALF_W - 0.125), 0.52, cz), Vector3(0.02, 0.035, span), _glow(amber_strip_color, amber_strip_energy * 0.8))
		# conduit runs with clamps
		for k in 3:
			_cyl(root, Vector3(wx - sx * 0.05, 2.56 - k * 0.09, cz), 0.028, 0.028, span, steel if k != 1 else _mat(Color(0.75, 0.5, 0.1), 0.5, 0.4), Vector3(90, 0, 0), 8)
		var z := Z_MAX - 3.0
		while z > Z_MIN + 1.0:
			_box(root, Vector3(wx - sx * 0.05, 2.47, z), Vector3(0.1, 0.32, 0.06), dark) # clamp
			z -= 3.0
	# louvred vents and bay numbers on the free wall sections
	for v in [[-1.0, 10.6, "BAY 01"], [1.0, 12.6, "BAY 02"], [1.0, -10.2, "BAY 03"], [-1.0, -10.4, "BAY 04"]]:
		var sx := float(v[0])
		var vz := float(v[1])
		var vent := Node3D.new()
		vent.position = Vector3(sx * (HALF_W - 0.02), 1.55, vz)
		vent.rotation_degrees.y = -90.0 * sx
		root.add_child(vent)
		_box(vent, Vector3(0, 0, 0.02), Vector3(1.1, 0.7, 0.04), dark)
		for k in 6:
			var slat := _box(vent, Vector3(0, -0.26 + k * 0.105, 0.06), Vector3(0.98, 0.07, 0.02), steel)
			slat.rotation_degrees.x = -32.0
		_stencil(vent, str(v[2]), Vector3(0, 0.55, 0.03), 0.0032, Color(0.85, 0.87, 0.9, 0.85))
		_stencil(vent, "// MUNITIONS DECK", Vector3(0, -0.5, 0.03), 0.0016, Color(1.0, 0.7, 0.25, 0.8))

## Entry bulkhead behind the player: a sealed pressure door in a hazard-striped frame.
func _build_bulkhead(root: Node3D) -> void:
	var b := Node3D.new()
	b.name = "EntryBulkhead"
	b.position = Vector3(0.0, 0.0, Z_MAX - 0.02)
	b.rotation_degrees.y = 180.0
	root.add_child(b)
	var dark := _gunmetal()
	var steel := _steel()
	_box(b, Vector3(0, 1.55, 0.05), Vector3(2.6, 3.1, 0.1), _plate(Color(0.16, 0.17, 0.2), 1, 0.6))
	for sx: float in [-1.0, 1.0]:
		_box(b, Vector3(sx * 1.4, 1.6, 0.1), Vector3(0.24, 3.2, 0.2), _tex_mat(_hazard_tex(), 1.4, 0.7, 0.2))
		_box(b, Vector3(sx * 0.02, 1.55, 0.12), Vector3(0.03, 3.0, 0.03), dark) # door split
		for k in 3:
			_box(b, Vector3(sx * 0.65, 0.6 + k * 0.95, 0.12), Vector3(0.9, 0.08, 0.05), steel) # lock bars
	_box(b, Vector3(0, 3.28, 0.1), Vector3(3.04, 0.24, 0.2), dark)
	_box(b, Vector3(0, 3.28, 0.21), Vector3(1.2, 0.07, 0.02), _glow(Color(1.0, 0.2, 0.15), 2.4)) # sealed = red
	_cyl(b, Vector3(0, 1.55, 0.16), 0.2, 0.2, 0.06, steel, Vector3(90, 0, 0), 16)
	_torus(b, Vector3(0, 1.55, 0.2), 0.2, 0.25, dark, Vector3(90, 0, 0))

# ---------------------------------------------------------------- real weapon models

## A real game weapon model (weapon_archetype_models.gd through the archetypes manager), centred on `pos`. Guns lie in the
## model's XY plane: barrel along -X, top toward +Y. rarity -1 = the plain finish; on_base rests the model's underside on `pos`.
func _weapon_model(parent: Node, id: String, pos: Vector3, sc: float = 1.0, rarity: int = -1, element: String = "", rot_deg: Vector3 = Vector3.ZERO, on_base: bool = false) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Weapon_" + id
	holder.position = pos
	holder.rotation_degrees = rot_deg
	parent.add_child(holder)
	var model: Node3D = WeaponDrops.manager().call("build_model", id, rarity, element)
	if model == null:
		return holder
	var bb := WeaponModels.bounds(model)
	var ctr := bb.get_center()
	model.scale = Vector3.ONE * sc
	model.position = -Vector3(ctr.x, bb.position.y if on_base else ctr.y, ctr.z) * sc
	holder.add_child(model)
	return holder

# ---------------------------------------------------------------- left wall: pegboard gun racks

func _build_gun_racks(root: Node3D) -> void:
	# [z, long guns top to bottom, side arms, behind the vendor]
	var layouts := [
		[6.2, ["machine_gun", "shotgun", "sniper_rifle"], ["pistol", "pistol", "pistol"], false],
		[1.4, ["grenade_launcher", "machine_gun", "shotgun"], ["pistol", "pistol", "pistol"], false],
		[-4.0, ["sniper_rifle", "grenade_launcher", "machine_gun"], [], true],
	]
	for l in layouts:
		_gun_rack(root, float(l[0]), l[1], l[2], bool(l[3]))

## One framed pegboard panel on the left wall at `z`: hook pairs and a spec tag for each long gun, a row of side arms, an
## amber picture light and an ammo shelf. The guns themselves are hung by _mount_wall_guns().
func _gun_rack(root: Node3D, z: float, long_guns: Array, side_arms: Array, behind_vendor: bool) -> void:
	var r := Node3D.new()
	r.name = "GunRack"
	r.position = Vector3(-HALF_W + 0.26, 0.0, z) # in front of the rib posts
	r.rotation_degrees.y = 90.0 # local +Z faces the aisle
	root.add_child(r)
	var w := 4.0
	var steel := WeaponModels.steel()
	var dark := _gunmetal()
	var peg := _tex_mat(_pegboard_tex(), 2.6, 0.6, 0.4)
	_box(r, Vector3(0, 1.75, 0.04), Vector3(w, 2.3, 0.05), peg)
	for sy: float in [0.58, 2.92]:
		_box(r, Vector3(0, sy, 0.06), Vector3(w + 0.12, 0.08, 0.1), dark)
	for sx: float in [-1.0, 1.0]:
		_box(r, Vector3(sx * (w * 0.5 + 0.02), 1.75, 0.06), Vector3(0.08, 2.42, 0.1), dark)
	# picture light: hooded amber tube over the panel
	_box(r, Vector3(0, 3.02, 0.2), Vector3(w - 0.4, 0.05, 0.22), dark)
	_box(r, Vector3(0, 2.985, 0.22), Vector3(w - 0.6, 0.03, 0.08), _glow(amber_strip_color, amber_strip_energy))
	_light(r, Vector3(0, 2.6, 0.9), amber_strip_color, amber_light_energy, 4.2)
	for i in long_guns.size():
		var gy := 2.55 - i * 0.58
		var gx := -0.5
		for hx: float in [-0.42, 0.3]:
			# J-hook: peg out of the board with an upturned tip
			WeaponModels.swp(r, WeaponModels.smooth(WeaponModels.V([gx + hx, gy - 0.1, 0.06, gx + hx, gy - 0.1, 0.2, gx + hx, gy - 0.085, 0.235, gx + hx, gy - 0.05, 0.24])), 0.009, steel)
			_cyl(r, Vector3(gx + hx, gy - 0.1, 0.068), 0.022, 0.022, 0.012, dark, Vector3(90, 0, 0), 10)
		_wall_slots.append({"rack": r, "local": Vector3(gx, gy, 0.16), "id": str(long_guns[i]), "pistol": false,
			"hide_vendor": behind_vendor, "tag": Vector3(1.42, gy, 0.075), "tag_w": 0.62})
	for i in side_arms.size():
		var px := -1.4 + i * 1.05
		WeaponModels.swp(r, WeaponModels.smooth(WeaponModels.V([px + 0.02, 0.9, 0.06, px + 0.02, 0.9, 0.17, px + 0.02, 0.915, 0.2, px + 0.02, 0.95, 0.205])), 0.008, steel)
		_cyl(r, Vector3(px + 0.02, 0.9, 0.068), 0.02, 0.02, 0.012, dark, Vector3(90, 0, 0), 10)
		_wall_slots.append({"rack": r, "local": Vector3(px, 0.98, 0.13), "id": str(side_arms[i]), "pistol": true,
			"hide_vendor": behind_vendor, "tag": Vector3(px + 0.5, 0.98, 0.075), "tag_w": 0.44})
	# ammo shelf along the bottom of the panel
	_box(r, Vector3(0, 0.56, 0.2), Vector3(w, 0.04, 0.3), _steel())
	for k in 7:
		var bx := -w * 0.5 + 0.35 + k * 0.55
		_box(r, Vector3(bx, 0.64, 0.2), Vector3(0.26, 0.12, 0.18), _mat(Color(0.3, 0.25, 0.1) if k % 2 == 0 else Color(0.14, 0.2, 0.26), 0.7, 0.1))
		_box(r, Vector3(bx, 0.64, 0.292), Vector3(0.18, 0.05, 0.004), _mat(Color(0.85, 0.82, 0.7), 0.8, 0.0))

## Hangs the visit's real guns on the hooks (ShopManager.armory_wall_stock rolls one per hook, random valid rarity) and
## fills in each spec tag: rarity-coloured light bar, name, price.
func _mount_wall_guns() -> void:
	var mgr := get_node_or_null("/root/ShopManager")
	if mgr == null or not mgr.has_method("armory_wall_stock"):
		return
	var ids: Array = []
	for s in _wall_slots:
		ids.append((s as Dictionary)["id"])
	var stock: Array = mgr.call("armory_wall_stock", ids)
	for i in _wall_slots.size():
		var s: Dictionary = _wall_slots[i]
		var rack: Node3D = s["rack"]
		var lp: Vector3 = s["local"]
		s["pos"] = rack.global_transform * lp
		s["normal"] = rack.global_transform.basis.z.normalized()
		var info: Dictionary = mgr.call("armory_wall_info", i) if i < stock.size() else {}
		var sold := info.is_empty() or bool(info.get("sold", false))
		var col: Color = info.get("color", Color(0.6, 0.62, 0.66))
		var tp: Vector3 = s["tag"]
		var tw := float(s["tag_w"])
		_box(rack, tp, Vector3(tw, 0.2, 0.014), _mat(Color(0.03, 0.04, 0.05), 0.4, 0.4))
		_box(rack, tp + Vector3(0, 0.082, 0.009), Vector3(tw - 0.06, 0.014, 0.004), _glow(col, 2.2))
		var nm := _stencil(rack, str(info.get("name", str(s["id"]).to_upper())), tp + Vector3(0, 0.03, 0.009), 0.0011, Color(0.92, 0.96, 1.0))
		nm.width = tw / 0.0011
		_stencil(rack, str(info.get("rarity_name", "")), tp + Vector3(0, -0.018, 0.009), 0.0009, col, 40)
		s["price_label"] = _stencil(rack, "SOLD" if sold else "%d CHIPS" % int(info.get("price", 0)), tp + Vector3(0, -0.062, 0.009), 0.0012, Color(1.0, 0.3, 0.25) if sold else amber_strip_color.lightened(0.3))
		if not sold:
			var item: Dictionary = (stock[i] as Dictionary).get("item", {})
			s["node"] = _weapon_model(rack, str(item.get("archetype", s["id"])), lp, wall_pistol_scale if bool(s["pistol"]) else wall_gun_scale, int(item.get("rarity", 0)), str(item.get("element", "")))

# ---------------------------------------------------------------- right wall: hanging armor

func _build_hanging_armor(root: Node3D) -> void:
	var a := Node3D.new()
	a.name = "ArmorRail"
	a.position = Vector3(HALF_W - 0.26, 0.0, 5.0) # in front of the rib posts
	a.rotation_degrees.y = -90.0 # local +Z faces the aisle
	root.add_child(a)
	var w := 6.4
	var steel := _steel()
	var dark := _gunmetal()
	# slatted backing wall and helmet shelf
	_box(a, Vector3(0, 1.8, 0.03), Vector3(w, 2.5, 0.05), _plate(Color(0.09, 0.1, 0.12), 4, 1.2))
	for k in 9:
		_box(a, Vector3(0, 0.75 + k * 0.27, 0.065), Vector3(w, 0.03, 0.02), dark)
	_box(a, Vector3(0, 3.02, 0.24), Vector3(w, 0.05, 0.42), steel)
	_box(a, Vector3(0, 2.985, 0.44), Vector3(w - 0.3, 0.025, 0.03), _glow(cyan_strip_color, cyan_strip_energy))
	# the rail
	_cyl(a, Vector3(0, 2.62, 0.36), 0.025, 0.025, w - 0.2, steel, Vector3(0, 0, 90), 10)
	for sx: float in [-1.0, 0.0, 1.0]:
		_box(a, Vector3(sx * (w * 0.5 - 0.2), 2.62, 0.2), Vector3(0.05, 0.05, 0.34), dark)
	var trims := [cyan_strip_color, amber_strip_color, Color(0.75, 0.4, 1.0), cyan_strip_color, amber_strip_color]
	for i in 5:
		var x := -w * 0.5 + 0.75 + i * 1.22
		_armor_set(a, Vector3(x, 0.0, 0.36), trims[i], i)
		_helmet(a, Vector3(x, 3.05, 0.24), trims[i], i)
	_light(a, Vector3(-1.6, 2.3, 1.2), cyan_strip_color, cyan_light_energy * 0.7, 4.5)
	_light(a, Vector3(1.6, 2.3, 1.2), amber_strip_color, amber_light_energy * 0.7, 4.5)

## A plate carrier on a hanger: chest and belly plates, shoulder guards, collar, side straps, lit trim; greaves hang below.
func _armor_set(parent: Node3D, pos: Vector3, trim: Color, variant: int) -> void:
	if armory_dressing_enabled:
		Dressing.armor_set(parent, pos, trim, variant)
		return
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees.y = -6.0 + variant * 3.0
	parent.add_child(n)
	var steel := _steel()
	var shell := _mat(Color(0.09, 0.1, 0.12) if variant % 2 == 0 else Color(0.2, 0.22, 0.17), 0.5, 0.55)
	var fabric := _mat(Color(0.04, 0.045, 0.05), 0.95, 0.0)
	var lit := _glow(trim, 2.0)
	# hanger
	_torus(n, Vector3(0, 2.66, 0), 0.03, 0.045, steel, Vector3(90, 0, 0))
	_cyl(n, Vector3(0, 2.56, 0), 0.008, 0.008, 0.14, steel, Vector3.ZERO, 6)
	_box(n, Vector3(0, 2.48, 0), Vector3(0.62, 0.03, 0.03), steel)
	# vest
	_box(n, Vector3(0, 2.1, 0), Vector3(0.52, 0.72, 0.16), fabric)
	_box(n, Vector3(0, 2.24, 0.09), Vector3(0.44, 0.34, 0.05), shell) # chest plate
	_box(n, Vector3(0, 1.93, 0.09), Vector3(0.38, 0.22, 0.045), shell) # belly plate
	_box(n, Vector3(0, 2.24, 0.118), Vector3(0.3, 0.014, 0.006), lit)
	_box(n, Vector3(0, 2.36, 0.118), Vector3(0.012, 0.1, 0.006), lit)
	for sx: float in [-1.0, 1.0]:
		var pad := _sph(n, Vector3(sx * 0.31, 2.4, 0.0), 0.14, shell, 0.62, 12) # shoulder guard
		pad.rotation_degrees.z = -sx * 18.0
		_box(n, Vector3(sx * 0.31, 2.36, 0.105), Vector3(0.1, 0.012, 0.006), lit)
		_box(n, Vector3(sx * 0.27, 2.0, 0.0), Vector3(0.03, 0.34, 0.18), fabric) # side strap
		_box(n, Vector3(sx * 0.14, 2.47, 0.02), Vector3(0.09, 0.05, 0.16), fabric) # shoulder strap
		for k in 2:
			_box(n, Vector3(sx * 0.12, 1.72 - k * 0.0, 0.1 + k * 0.0), Vector3(0.13, 0.15, 0.06), fabric) # mag pouches
	_box(n, Vector3(0, 2.5, -0.02), Vector3(0.26, 0.1, 0.14), shell) # collar
	# greaves hanging beneath on a strap
	_box(n, Vector3(0, 1.55, 0), Vector3(0.02, 0.3, 0.02), fabric)
	for sx: float in [-1.0, 1.0]:
		_cyl(n, Vector3(sx * 0.1, 1.22, 0.0), 0.07, 0.055, 0.42, shell, Vector3(0, 0, sx * 3.0), 10)
		_sph(n, Vector3(sx * 0.1, 1.44, 0.03), 0.075, shell, 0.8, 10)
		_box(n, Vector3(sx * 0.1, 1.22, 0.064), Vector3(0.012, 0.26, 0.006), lit)

## A combat helmet on the shelf: shell, brim, ear guards, lit visor.
func _helmet(parent: Node3D, pos: Vector3, trim: Color, variant: int) -> void:
	if armory_dressing_enabled:
		Dressing.helmet(parent, pos, trim, variant)
		return
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees.y = -12.0 + variant * 7.0
	parent.add_child(n)
	var shell := _mat(Color(0.1, 0.11, 0.13) if variant % 2 == 0 else Color(0.2, 0.22, 0.17), 0.45, 0.6)
	var dome := _sph(n, Vector3(0, 0.15, 0), 0.15, shell, 0.92, 14)
	dome.scale = Vector3(1.0, 1.0, 1.15)
	_box(n, Vector3(0, 0.07, 0.02), Vector3(0.3, 0.08, 0.32), shell)
	for sx: float in [-1.0, 1.0]:
		_box(n, Vector3(sx * 0.15, 0.08, -0.01), Vector3(0.03, 0.14, 0.16), shell)
	_box(n, Vector3(0, 0.1, 0.165), Vector3(0.24, 0.06, 0.03), _glow(trim, 2.4)) # visor
	_box(n, Vector3(0, 0.035, 0.17), Vector3(0.16, 0.06, 0.04), _polymer()) # jaw guard
	_cyl(n, Vector3(0.1, 0.26, -0.03), 0.006, 0.006, 0.16, _steel(), Vector3(-12, 0, 0), 6) # antenna

# ---------------------------------------------------------------- military crates

func _build_crates(root: Node3D) -> void:
	# [x, y, z, w, h, d, yaw, stencil]
	var list := [
		[3.7, 0.0, 12.6, 1.5, 0.8, 1.0, 6.0, "MUNITIONS"],
		[3.75, 0.8, 12.65, 1.2, 0.6, 0.9, -8.0, "FRAG x24"],
		[3.9, 0.0, 10.9, 1.0, 0.65, 1.0, -14.0, "9MM // 2000"],
		[-3.8, 0.0, 13.0, 1.7, 0.7, 1.0, -4.0, "CAR 999 STORES"],
		[-3.9, 0.7, 13.05, 1.1, 0.55, 0.8, 10.0, "12 GA"],
		[-3.85, 0.0, -9.6, 1.5, 0.8, 1.0, 5.0, "RIFLES // 6"],
		[-3.95, 0.8, -9.55, 1.3, 0.5, 0.85, -6.0, "FRAGILE OPTICS"],
		[-3.9, 0.0, -11.6, 1.0, 1.0, 1.0, 18.0, "HE 40MM"],
		[3.8, 0.0, -9.9, 1.6, 0.75, 1.0, -5.0, "MUNITIONS"],
		[3.85, 0.75, -9.85, 1.0, 0.6, 0.9, 9.0, ".50 CAL"],
		[3.9, 0.0, -11.8, 1.1, 0.7, 1.0, 12.0, "FUSES"],
	]
	for c in list:
		_mil_crate(root, Vector3(float(c[0]), float(c[1]), float(c[2])), Vector3(float(c[3]), float(c[4]), float(c[5])), float(c[6]), str(c[7]))
	# an open rifle case lying on the entry stack
	_weapon_model(root, "machine_gun", Vector3(3.9, 0.69, 10.9), 1.3, -1, "", Vector3(-90, 76, 0))

## Overhead hoist rails either side of the walkway with chains and steel hooks hanging at different lengths.
func _build_ceiling_hooks(root: Node3D) -> void:
	var steel := WeaponModels.steel()
	var dark := WeaponModels.dark()
	var span := Z_MAX - Z_MIN
	for sx: float in [-1.0, 1.0]:
		var rx := sx * 2.3
		_box(root, Vector3(rx, 4.42, 0.0), Vector3(0.1, 0.12, span - 1.0), _gunmetal()) # I-beam rail
		_box(root, Vector3(rx, 4.35, 0.0), Vector3(0.2, 0.025, span - 1.0), _gunmetal())
		var z := Z_MAX - 2.4
		var k := 0
		while z > Z_MIN + 2.0:
			_box(root, Vector3(rx, 4.56, z), Vector3(0.06, 0.2, 0.06), _gunmetal()) # hanger to the roof
			# every other bay gets a hook, except over the vendor's sign
			if k % 2 == 0 and not (sx < 0.0 and absf(z + 0.9 - vendor_counter_position.z) < 2.4):
				var drop := 0.45 + 0.35 * _hash(k, int(sx) + 5)
				var top := Vector3(rx, 4.3, z + 0.9)
				_box(root, top + Vector3(0, 0.03, 0), Vector3(0.24, 0.07, 0.12), dark) # trolley
				for wz: float in [-0.04, 0.04]:
					_cyl(root, top + Vector3(0, 0.07, wz), 0.03, 0.03, 0.22, steel, Vector3(0, 0, 90), 10)
				WeaponModels.chain(root, [top, top + Vector3(0, -drop * 0.5, 0.01), top + Vector3(0, -drop, 0)], 0.05, steel)
				var b := top + Vector3(0, -drop, 0)
				_cyl(root, b + Vector3(0, -0.03, 0), 0.022, 0.03, 0.06, dark, Vector3.ZERO, 10) # swivel
				WeaponModels.swp(root, WeaponModels.smooth(WeaponModels.V([b.x, b.y - 0.06, b.z, b.x, b.y - 0.16, b.z, b.x, b.y - 0.23, b.z + 0.05, b.x, b.y - 0.24, b.z + 0.11, b.x, b.y - 0.19, b.z + 0.15, b.x, b.y - 0.13, b.z + 0.14])), 0.016, steel, 0.006)
			k += 1
			z -= 3.0

## Olive military crate: slatted body, steel corner caps and strapping, lid with latches, rope handles, stencilled marks.
func _mil_crate(root: Node3D, pos: Vector3, size: Vector3, yaw: float, text: String) -> void:
	var c := Node3D.new()
	c.name = "MilitaryCrate"
	c.position = pos
	c.rotation_degrees.y = yaw
	root.add_child(c)
	var w := size.x
	var h := size.y
	var d := size.z
	var body := _tex_mat(_crate_tex(crate_color), 2.4, 0.75, 0.15)
	var lid_m := _tex_mat(_crate_tex(crate_color.darkened(0.25)), 2.4, 0.75, 0.15)
	var steel := _mat(Color(0.34, 0.35, 0.36), 0.45, 0.85)
	_box(c, Vector3(0, h * 0.5, 0), Vector3(w, h, d), body, true)
	_box(c, Vector3(0, h - 0.045, 0), Vector3(w + 0.03, 0.09, d + 0.03), lid_m)
	_box(c, Vector3(0, h - 0.1, 0), Vector3(w + 0.012, 0.012, d + 0.012), _mat(Color(0.02, 0.02, 0.02), 0.9, 0.0)) # lid seam
	for sx: float in [-1.0, 1.0]:
		# steel strapping round the body
		_box(c, Vector3(sx * w * 0.3, h * 0.5, 0), Vector3(0.07, h + 0.012, d + 0.014), steel)
		for sz: float in [-1.0, 1.0]:
			# corner caps top and bottom
			for sy: float in [0.06, h - 0.06]:
				_box(c, Vector3(sx * (w * 0.5 - 0.05), sy, sz * (d * 0.5 - 0.05)), Vector3(0.13, 0.13, 0.13), steel)
		# rope handle on each end
		_torus(c, Vector3(sx * (w * 0.5 + 0.02), h * 0.55, 0), 0.07, 0.095, _mat(Color(0.55, 0.47, 0.3), 0.95, 0.0), Vector3(0, 0, 90))
		_box(c, Vector3(sx * (w * 0.5 + 0.006), h * 0.62, 0), Vector3(0.014, 0.08, 0.26), steel)
		# latch on the front
		_box(c, Vector3(sx * w * 0.3, h - 0.11, d * 0.5 + 0.012), Vector3(0.06, 0.1, 0.02), _steel())
	var mark := _stencil(c, text, Vector3(0, h * 0.52, d * 0.5 + 0.009), 0.0026, Color(0.92, 0.86, 0.6, 0.9))
	mark.width = w * 0.55 / 0.0026
	_stencil(c, "LOT %03d  //  THIS SIDE UP" % (int(absf(pos.z) * 37.0 + w * 100.0) % 900 + 100), Vector3(0, h * 0.24, d * 0.5 + 0.009), 0.0011, Color(0.9, 0.86, 0.7, 0.75))
	_box(c, Vector3(-w * 0.5 + 0.2, h * 0.24, d * 0.5 + 0.006), Vector3(0.16, 0.1, 0.004), _tex_mat(_hazard_tex(), 6.0, 0.7, 0.1))

# ---------------------------------------------------------------- vendor counter (guns + grenades)

## Glass display counter along the left wall. Built with its front at local +Z, then turned to face the aisle.
func _build_counter() -> void:
	var c := Node3D.new()
	c.name = "ArmoryCounter"
	c.position = vendor_counter_position
	c.rotation_degrees.y = vendor_counter_yaw_deg
	c.scale = Vector3.ONE * vendor_counter_scale
	add_child(c)
	_counter = c
	var w := 4.6
	var d := 0.9
	var top := 1.08
	var steel := _steel()
	var dark := _gunmetal()
	_solid_block(c, Vector3(0, top * 0.5, 0), Vector3(w, top, d))
	# plinth with a cyan toe-kick light
	_box(c, Vector3(0, 0.14, 0), Vector3(w, 0.28, d), _plate(Color(0.12, 0.13, 0.15), 4, 1.1))
	_box(c, Vector3(0, 0.05, d * 0.5 + 0.004), Vector3(w - 0.1, 0.03, 0.012), _glow(cyan_strip_color, cyan_strip_energy))
	# solid back and ends, steel frame, glass front and top
	_box(c, Vector3(0, 0.66, -d * 0.5 + 0.03), Vector3(w, 0.78, 0.06), dark)
	for sx: float in [-1.0, 1.0]:
		_box(c, Vector3(sx * (w * 0.5 - 0.03), 0.66, 0), Vector3(0.06, 0.78, d), dark)
		for sz: float in [-1.0, 1.0]:
			_box(c, Vector3(sx * (w * 0.5 - 0.025), 0.66, sz * (d * 0.5 - 0.025)), Vector3(0.06, 0.8, 0.06), steel)
	for px: float in [-w / 6.0, w / 6.0]:
		_box(c, Vector3(px, 0.66, d * 0.5 - 0.02), Vector3(0.035, 0.78, 0.04), steel) # mullions
	_box(c, Vector3(0, 1.05, 0), Vector3(w + 0.04, 0.06, d + 0.04), steel) # top rim
	_box(c, Vector3(0, 1.052, 0.02), Vector3(w - 0.14, 0.064, d - 0.2), _glass(Color(0.6, 0.9, 1.0, 0.2))) # glass top
	_box(c, Vector3(0, 0.66, d * 0.5 - 0.012), Vector3(w - 0.1, 0.76, 0.012), _glass())
	_box(c, Vector3(0, 1.085, d * 0.5 + 0.022), Vector3(w, 0.022, 0.012), _glow(amber_strip_color, amber_strip_energy)) # amber edge light
	# lit display shelves inside
	var felt := _mat(Color(0.05, 0.06, 0.075), 0.95, 0.0)
	_box(c, Vector3(0, 0.3, 0.02), Vector3(w - 0.14, 0.03, d - 0.14), felt)
	var shelf := _box(c, Vector3(0, 0.66, -0.12), Vector3(w - 0.14, 0.02, 0.44), _glass(Color(0.7, 0.92, 1.0, 0.22)))
	shelf.rotation_degrees.x = 0.0
	_box(c, Vector3(0, 1.0, 0.3), Vector3(w - 0.2, 0.02, 0.03), _glow(Color(0.85, 0.96, 1.0), 3.0))
	_light(c, Vector3(-1.2, 0.85, 0.2), Color(0.8, 0.95, 1.0), 0.6, 1.8)
	_light(c, Vector3(1.2, 0.85, 0.2), Color(0.8, 0.95, 1.0), 0.6, 1.8)
	for i in 6: # real pistols leaning on angled stands
		var gx := -w * 0.5 + 0.5 + i * 0.72
		var st := _box(c, Vector3(gx, 0.345, 0.16), Vector3(0.5, 0.06, 0.2), _mat(Color(0.08, 0.09, 0.1), 0.6, 0.3))
		st.rotation_degrees.x = 18.0
		_weapon_model(c, "pistol", Vector3(gx, 0.47, 0.15), 1.3, -1, "", Vector3(-22, 0, 0))
	var nades := ["frag_grenade", "dynamite", "flashbang", "molotov", "smoke_grenade", "incendiary_grenade", "pipe_bomb", "frag_grenade", "molotov", "flashbang"]
	for i in nades.size(): # real grenades on the glass shelf
		_weapon_model(c, str(nades[i]), Vector3(-w * 0.5 + 0.45 + i * 0.41, 0.672, -0.14), 1.2, -1, "", Vector3.ZERO, true)
	# on the counter top: till terminal, a rifle on a mat, a tray of loose rounds
	var term := Node3D.new()
	term.position = Vector3(-1.55, 1.08, -0.1)
	term.rotation_degrees.y = 14.0
	c.add_child(term)
	_box(term, Vector3(0, 0.02, 0), Vector3(0.34, 0.04, 0.24), dark)
	_cyl(term, Vector3(0, 0.12, -0.04), 0.02, 0.03, 0.18, steel, Vector3.ZERO, 8)
	var scr := _box(term, Vector3(0, 0.3, 0.0), Vector3(0.46, 0.3, 0.03), dark)
	scr.rotation_degrees.x = -14.0
	var face := _box(scr, Vector3(0, 0, 0.017), Vector3(0.42, 0.26, 0.002), _glow(Color(0.9, 0.52, 0.1), 1.3))
	_stencil(face, vendor_title, Vector3(0, 0.05, 0.003), 0.0018, Color(0.1, 0.05, 0.0))
	_stencil(face, "GUNS  //  GRENADES", Vector3(0, -0.05, 0.003), 0.0008, Color(0.1, 0.05, 0.0))
	_box(c, Vector3(0.4, 1.085, 0.02), Vector3(1.2, 0.012, 0.5), _mat(Color(0.12, 0.05, 0.05), 0.95, 0.0)) # mat
	_weapon_model(c, "shotgun", Vector3(0.36, 1.12, 0.02), 1.2, -1, "", Vector3(-90, 6, 0))
	_box(c, Vector3(1.65, 1.095, 0.05), Vector3(0.36, 0.03, 0.26), dark)
	var brass := _mat(Color(0.75, 0.55, 0.2), 0.35, 0.9)
	for k in 12:
		_cyl(c, Vector3(1.52 + (k % 6) * 0.052, 1.14, -0.01 + (k / 6) * 0.11), 0.012, 0.012, 0.07, brass, Vector3.ZERO, 8)
	# hanging sign, angled toward the car entrance
	var sign := Node3D.new()
	sign.position = Vector3(0.0, 3.3, 0.2)
	sign.rotation_degrees.y = -38.0
	c.add_child(sign)
	_box(sign, Vector3(0, 0, -0.03), Vector3(2.5, 0.72, 0.06), dark)
	for sx: float in [-1.0, 1.0]:
		_cyl(sign, Vector3(sx * 1.0, 0.75, -0.03), 0.012, 0.012, 0.8, steel, Vector3.ZERO, 6)
		_box(sign, Vector3(sx * 1.2, 0, 0.004), Vector3(0.04, 0.6, 0.012), _glow(amber_strip_color, amber_strip_energy))
	for sy: float in [-0.32, 0.32]:
		_box(sign, Vector3(0, sy, 0.004), Vector3(2.4, 0.03, 0.012), _glow(amber_strip_color, amber_strip_energy))
	var title := _label3d(vendor_title, Vector3(0, 0, 0.012), 96, amber_strip_color.lightened(0.3))
	title.pixel_size = 0.0045
	title.outline_size = 6
	sign.add_child(title)
	_light(c, Vector3(0, 2.5, 1.0), amber_strip_color, amber_light_energy, 5.5)

func _collect_bounds(node: Node, xf: Transform3D, acc: Array) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		acc.append(xf * (node as MeshInstance3D).mesh.get_aabb())
	for ch in node.get_children():
		var cx := xf
		if ch is Node3D:
			cx = xf * (ch as Node3D).transform
		_collect_bounds(ch, cx, acc)

## The vendor is the project's techno statue model (same as the Station Shop keeper), scaled to vendor_height: hooded with a
## cyan-eyed mask, scarf, back cape and a bandolier, standing behind the counter.
func _build_vendor() -> void:
	_keeper = Node3D.new()
	_keeper.name = "ArmoryVendor"
	_keeper.position = Vector3(0.0, 0.0, -0.95)
	_counter.add_child(_keeper)
	var ps: PackedScene = load(STATUE_MODEL) as PackedScene if ResourceLoader.exists(STATUE_MODEL) else null
	if ps != null:
		var model := ps.instantiate() as Node3D
		_keeper.add_child(model)
		var boxes: Array = []
		_collect_bounds(model, Transform3D.IDENTITY, boxes)
		if not boxes.is_empty():
			var total: AABB = boxes[0]
			for i in range(1, boxes.size()):
				total = total.merge(boxes[i])
			var sc := vendor_height / maxf(total.size.y, 0.01)
			model.scale = Vector3.ONE * sc
			var ctr := total.get_center() * sc
			model.position = Vector3(-ctr.x, -total.position.y * sc, -ctr.z)
	_keeper.rotation.y = deg_to_rad(vendor_yaw_offset_deg) # faces local +Z = the aisle
	var h := vendor_height
	var cloth := _mat(Color(0.06, 0.065, 0.075), 0.95, 0.0)
	var trim := _glow(amber_strip_color, 1.6)
	var cloak := Node3D.new()
	cloak.name = "CloakAndHood"
	_keeper.add_child(cloak)
	# hood over the model's own head, a rolled scarf at the neck and a short cape down the back; the body is the model itself
	_sph(cloak, Vector3(0, h * 0.84, -0.03), h * 0.125, cloth, 1.15, 14)
	_cyl(cloak, Vector3(0, h * 0.94, -0.08), 0.0, h * 0.07, h * 0.16, cloth, Vector3(-20, 0, 0), 10)
	_torus(cloak, Vector3(0, h * 0.745, 0.0), h * 0.085, h * 0.125, cloth)
	_torus(cloak, Vector3(0, h * 0.75, 0.0), h * 0.122, h * 0.128, trim)
	WeaponModels.B(cloak, WeaponModels.P([-h * 0.13, h * 0.74, h * 0.13, h * 0.74, h * 0.17, h * 0.34, h * 0.06, h * 0.3, 0.0, h * 0.34, -h * 0.07, h * 0.29, -h * 0.17, h * 0.34]), 0.03, cloth, 0.008).position.z = -h * 0.12
	var mask := _sph(cloak, Vector3(0, h * 0.84, h * 0.07), h * 0.085, _mat(Color(0.02, 0.025, 0.03), 0.3, 0.6), 1.1, 12)
	mask.scale = Vector3(1.0, 1.0, 0.55)
	for ex: float in [-0.07, 0.07]:
		_sph(cloak, Vector3(ex * h * 0.5, h * 0.855, h * 0.098), h * 0.016, _glow(cyan_strip_color, 5.0), 1.0, 8)
	# bandolier of shells across the chest
	var brass := _mat(Color(0.75, 0.55, 0.2), 0.35, 0.9)
	for k in 7:
		_cyl(cloak, Vector3(-0.24 + k * 0.08, h * 0.66 - k * 0.035, h * 0.135), 0.016, 0.016, 0.07, brass, Vector3(0, 0, 0), 8)
	var strap := _box(cloak, Vector3(0, h * 0.605, h * 0.125), Vector3(0.62, 0.05, 0.02), _mat(Color(0.2, 0.13, 0.07), 0.8, 0.0))
	strap.rotation_degrees.z = -23.5
	_light(_keeper, Vector3(0.0, h * 0.8, 0.8), cyan_strip_color, 0.7, 3.2)

# ---------------------------------------------------------------- holo bench = ammo refill station

func _build_ammo_station() -> void:
	var s := Node3D.new()
	s.name = "AmmoStation"
	s.position = ammo_station_position
	s.rotation_degrees.y = ammo_station_yaw_deg
	s.scale = Vector3.ONE * ammo_station_scale
	add_child(s)
	_ammo_station = s
	var w := 3.0
	var d := 0.85
	var top := 0.95
	var steel := _steel()
	var dark := _gunmetal()
	_solid_block(s, Vector3(0, top * 0.5, 0), Vector3(w, top, d))
	# bench: slab top with a hazard lip, steel legs with cross braces, lower shelf of ammo cans
	_box(s, Vector3(0, top - 0.04, 0), Vector3(w, 0.08, d), _plate(Color(0.17, 0.18, 0.21), 4, 1.3))
	_box(s, Vector3(0, top - 0.04, d * 0.5 + 0.006), Vector3(w, 0.08, 0.012), _tex_mat(_hazard_tex(), 5.0, 0.7, 0.2))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(s, Vector3(sx * (w * 0.5 - 0.06), (top - 0.08) * 0.5, sz * (d * 0.5 - 0.06)), Vector3(0.08, top - 0.08, 0.08), dark)
		_box(s, Vector3(sx * (w * 0.5 - 0.06), 0.5, 0), Vector3(0.04, 0.04, d - 0.2), steel)
	_box(s, Vector3(0, 0.22, 0), Vector3(w - 0.14, 0.04, d - 0.1), steel)
	for k in 5:
		_ammo_can(s, Vector3(-w * 0.5 + 0.42 + k * 0.54, 0.24, 0.05), -6.0 + k * 5.0, k % 2 == 1)
	# back board with tool silhouettes and a cyan under-light
	_box(s, Vector3(0, 1.75, -d * 0.5 + 0.03), Vector3(w, 1.5, 0.05), _tex_mat(_pegboard_tex(), 2.6, 0.6, 0.4))
	_box(s, Vector3(0, 2.52, -d * 0.5 + 0.12), Vector3(w, 0.05, 0.22), dark)
	_box(s, Vector3(0, 2.485, -d * 0.5 + 0.16), Vector3(w - 0.3, 0.025, 0.06), _glow(cyan_strip_color, cyan_strip_energy))
	for k in 4: # cleaning rods / tools hanging on the board
		_cyl(s, Vector3(-1.2 + k * 0.16, 1.9, -d * 0.5 + 0.08), 0.008, 0.008, 0.7 - k * 0.08, steel, Vector3.ZERO, 6)
	for k in 3:
		_box(s, Vector3(0.95 + k * 0.17, 1.85 - k * 0.04, -d * 0.5 + 0.075), Vector3(0.05, 0.36 - k * 0.05, 0.03), _mat(Color(0.6, 0.12, 0.08), 0.5, 0.2))
	# holo emitter pad on the bench
	var pad := Vector3(0.0, top, 0.02)
	_cyl(s, pad + Vector3(0, 0.02, 0), 0.34, 0.38, 0.04, dark, Vector3.ZERO, 24)
	_torus(s, pad + Vector3(0, 0.045, 0), 0.27, 0.31, _glow(holo_color, 3.0))
	_cyl(s, pad + Vector3(0, 0.05, 0), 0.12, 0.12, 0.02, _glow(holo_color, 1.6), Vector3.ZERO, 16)
	for k in 3:
		var ang := k * TAU / 3.0
		_box(s, pad + Vector3(cos(ang) * 0.33, 0.06, sin(ang) * 0.33), Vector3(0.05, 0.08, 0.05), steel) # projector posts
	# projection cone and the hologram: a turning cartridge with scan rings and floating spec bars
	_cyl(s, pad + Vector3(0, 0.36, 0), 0.26, 0.1, 0.6, _holo_mat(0.05), Vector3.ZERO, 20)
	_holo = Node3D.new()
	_holo.name = "Hologram"
	_holo.position = pad + Vector3(0, 0.62, 0)
	s.add_child(_holo)
	var tilt := Node3D.new()
	tilt.rotation_degrees.z = 24.0
	_holo.add_child(tilt)
	_cyl(tilt, Vector3(0, -0.06, 0), 0.07, 0.07, 0.3, _holo_mat(0.32), Vector3.ZERO, 16) # case
	_cyl(tilt, Vector3(0, -0.225, 0), 0.08, 0.08, 0.03, _holo_mat(0.5), Vector3.ZERO, 16) # rim
	_cyl(tilt, Vector3(0, 0.12, 0), 0.05, 0.07, 0.06, _holo_mat(0.4), Vector3.ZERO, 16) # shoulder
	_cyl(tilt, Vector3(0, 0.24, 0), 0.0, 0.05, 0.18, _holo_mat(0.55), Vector3.ZERO, 16) # bullet
	for k in 3:
		_torus(_holo, Vector3(0, -0.2 + k * 0.2, 0), 0.2 - k * 0.02, 0.208 - k * 0.02, _holo_mat(0.6))
	for k in 4:
		var bar := _box(_holo, Vector3(0.34, 0.16 - k * 0.07, 0), Vector3(0.2 - k * 0.035, 0.022, 0.004), _holo_mat(0.6))
		bar.position.x += (0.2 - k * 0.035) * 0.5 - 0.1
	_light(s, pad + Vector3(0, 0.7, 0.3), holo_color, cyan_light_energy, 3.6)
	var title := _label3d(ammo_station_title, Vector3(0, 2.8, -d * 0.5 + 0.2), 72, holo_color.lightened(0.35))
	title.pixel_size = 0.004
	title.outline_size = 6
	s.add_child(title)
	# left of the pad: an open ammo can with a belt of rounds spilling out; right: a reloading press
	_ammo_can(s, Vector3(-1.05, top, 0.0), 12.0, false, true)
	var brass := _mat(Color(0.75, 0.55, 0.2), 0.35, 0.9)
	var tip := _mat(Color(0.65, 0.4, 0.22), 0.35, 0.85)
	for k in 12:
		var bp := Vector3(-0.82 + k * 0.03, top + 0.2 - minf(k, 6) * 0.03, 0.2 + k * 0.012)
		_cyl(s, bp, 0.011, 0.011, 0.06, brass, Vector3(80, 0, 0), 8)
		_cyl(s, bp + Vector3(0, 0.006, 0.04), 0.0, 0.011, 0.025, tip, Vector3(80, 0, 0), 8)
		_box(s, bp + Vector3(0.015, -0.002, -0.01), Vector3(0.022, 0.012, 0.03), _polymer()) # belt links
	var press := Node3D.new()
	press.position = Vector3(1.1, top, -0.05)
	s.add_child(press)
	_box(press, Vector3(0, 0.03, 0), Vector3(0.3, 0.06, 0.3), _mat(Color(0.5, 0.1, 0.08), 0.45, 0.5))
	for sx: float in [-1.0, 1.0]:
		_cyl(press, Vector3(sx * 0.09, 0.3, -0.05), 0.016, 0.016, 0.5, steel, Vector3.ZERO, 8)
	_box(press, Vector3(0, 0.55, -0.05), Vector3(0.26, 0.05, 0.12), _mat(Color(0.5, 0.1, 0.08), 0.45, 0.5))
	_cyl(press, Vector3(0, 0.3, -0.05), 0.03, 0.03, 0.2, steel, Vector3.ZERO, 10) # ram
	_cyl(press, Vector3(0, 0.44, -0.05), 0.045, 0.045, 0.1, dark, Vector3.ZERO, 10) # die
	var lever := _cyl(press, Vector3(0.2, 0.3, 0.12), 0.012, 0.012, 0.5, steel, Vector3(-35, 0, -20), 8)
	_sph(press, lever.position + Vector3(0.085, 0.2, 0.14), 0.035, _polymer(), 1.0, 10)
	for k in 5:
		_cyl(s, Vector3(1.38 + (k % 3) * 0.04, top + 0.035, 0.22 + (k / 3) * 0.05), 0.012, 0.012, 0.07, brass, Vector3.ZERO, 8)

## Olive steel ammo can: ribbed body, lid with a folding handle, latch, stencil. `open` leans the lid back.
func _ammo_can(parent: Node3D, pos: Vector3, yaw: float, tan_paint: bool = false, open: bool = false) -> void:
	var c := Node3D.new()
	c.position = pos
	c.rotation_degrees.y = yaw
	parent.add_child(c)
	var col := Color(0.42, 0.36, 0.22) if tan_paint else crate_color
	var olive := _mat(col, 0.62, 0.35)
	var olive_dark := _mat(col.darkened(0.3), 0.6, 0.4)
	var steel := _steel()
	var w := 0.4
	var h := 0.24
	var d := 0.2
	_box(c, Vector3(0, h * 0.5, 0), Vector3(w, h, d), olive)
	for k in 3:
		for sz: float in [-1.0, 1.0]:
			_box(c, Vector3(-w * 0.3 + k * w * 0.3, h * 0.45, sz * (d * 0.5 + 0.004)), Vector3(0.05, h * 0.62, 0.008), olive_dark)
	var lid := Node3D.new()
	lid.position = Vector3(0, h, -d * 0.5)
	lid.rotation_degrees.x = -105.0 if open else 0.0
	c.add_child(lid)
	_box(lid, Vector3(0, 0.02, d * 0.5), Vector3(w + 0.02, 0.04, d + 0.02), olive_dark)
	for hx: float in [-0.07, 0.07]:
		_box(lid, Vector3(hx, 0.055, d * 0.5), Vector3(0.016, 0.03, 0.03), steel)
	_box(lid, Vector3(0, 0.072, d * 0.5), Vector3(0.16, 0.014, 0.03), steel)
	_box(c, Vector3(w * 0.5 + 0.008, h - 0.04, 0), Vector3(0.016, 0.08, 0.07), steel) # latch
	_stencil(c, "AMMO", Vector3(0, h * 0.58, d * 0.5 + 0.01), 0.0018, Color(0.95, 0.82, 0.3))
	_stencil(c, "CAL .50  //  1 x 200", Vector3(0, h * 0.26, d * 0.5 + 0.01), 0.001, Color(0.9, 0.86, 0.7), 30)

# ---------------------------------------------------------------- grenade vending machine

## The all-black snack-style machine from the General Store (same look as shop_car_1.gd): lit glass bay with chrome coils
## holding grenades, green LED, keypad and bill slot in the right column, black PUSH flap below.
func _build_grenade_machine() -> void:
	var m := Node3D.new()
	m.name = "GrenadeVendingMachine"
	m.position = grenade_machine_position
	m.rotation_degrees.y = grenade_machine_yaw_deg
	m.scale = Vector3.ONE * grenade_machine_scale
	add_child(m)
	_grenade_machine = m
	var w := 0.95
	var h := 1.9
	var d := 0.8
	var fz := d * 0.5
	var black := _mat(Color(0.045, 0.047, 0.052), 0.42, 0.35)
	var satin := _mat(Color(0.08, 0.082, 0.09), 0.35, 0.5)
	var chrome := _mat(Color(0.86, 0.87, 0.9), 0.16, 1.0)
	var steel := _mat(Color(0.55, 0.57, 0.6), 0.3, 0.9)
	# body and feet
	_box(m, Vector3(0.0, 0.06 + h * 0.5, 0.0), Vector3(w, h, d), black, true)
	for fx: float in [-w * 0.5 + 0.08, w * 0.5 - 0.08]:
		for fzz: float in [-d * 0.5 + 0.08, d * 0.5 - 0.08]:
			_box(m, Vector3(fx, 0.03, fzz), Vector3(0.07, 0.06, 0.07), black)
	_box(m, Vector3(0.0, 0.06 + h + 0.02, 0.0), Vector3(w + 0.02, 0.04, d + 0.02), satin)
	# glass bay (left part of the front)
	var bx0 := -w * 0.5 + 0.06
	var bx1 := w * 0.5 - 0.3
	var bw := bx1 - bx0
	var bcx := (bx0 + bx1) * 0.5
	var by0 := 0.66
	var by1 := 1.84
	var bcy := (by0 + by1) * 0.5
	_box(m, Vector3(bcx, bcy, fz + 0.004), Vector3(bw, by1 - by0, 0.008), _mat(Color(0.1, 0.105, 0.115), 0.6, 0.2))
	_box(m, Vector3(bcx, by1 - 0.03, fz + 0.06), Vector3(bw - 0.04, 0.02, 0.02), _glow(Color(0.9, 0.96, 1.0), 4.0))
	_light(m, Vector3(bcx, by1 - 0.12, fz + 0.18), Color(0.88, 0.94, 1.0), 0.55, 1.6)
	for sx: float in [bx0 - 0.015, bx1 + 0.015]:
		_box(m, Vector3(sx, bcy, fz + 0.075), Vector3(0.03, by1 - by0 + 0.03, 0.15), black)
	_box(m, Vector3(bcx, by1 + 0.015, fz + 0.075), Vector3(bw + 0.06, 0.03, 0.15), black)
	_box(m, Vector3(bcx, by0 - 0.015, fz + 0.075), Vector3(bw + 0.06, 0.03, 0.15), black)
	# shelves with chrome coils, price tags and grenades
	var props := ["frag_grenade", "dynamite", "molotov", "flashbang"]
	var pi := 0
	for sy: float in [by0 + 0.06, by0 + 0.62]:
		_box(m, Vector3(bcx, sy, fz + 0.07), Vector3(bw, 0.015, 0.14), _mat(Color(0.2, 0.21, 0.23), 0.4, 0.7))
		_box(m, Vector3(bcx, sy - 0.02, fz + 0.141), Vector3(bw, 0.03, 0.004), _mat(Color(0.06, 0.06, 0.065), 0.5, 0.3))
		for k in 2:
			var cx := bx0 + bw * (0.25 + 0.5 * k)
			for ring in 6:
				var tor := _torus(m, Vector3(cx, sy + 0.075, fz + 0.015 + ring * 0.022), 0.058, 0.066, chrome, Vector3(90, 0, 0))
				tor.rotation_degrees.z = ring * 8.0
			_box(m, Vector3(cx, sy - 0.02, fz + 0.145), Vector3(0.07, 0.022, 0.004), _neon(Color(0.95, 0.95, 0.92)))
			_weapon_model(m, str(props[pi % props.size()]), Vector3(cx, sy + 0.01, fz + 0.08), 0.85, -1, "", Vector3.ZERO, true)
			pi += 1
	# glass pane with a reflection streak
	_box(m, Vector3(bcx, bcy, fz + 0.15), Vector3(bw, by1 - by0, 0.006), _glass(Color(0.75, 0.88, 1.0, 0.1)))
	var streak := _neon(Color(1, 1, 1, 0.12))
	streak.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var st := _box(m, Vector3(bcx - 0.1, bcy + 0.2, fz + 0.155), Vector3(0.05, 0.7, 0.002), streak)
	st.rotation_degrees.z = -22.0
	# right control column: LED, keypad, coin and bill slots
	var px := w * 0.5 - 0.15
	_box(m, Vector3(px, 1.36, fz + 0.012), Vector3(0.2, 0.5, 0.024), _mat(Color(0.13, 0.135, 0.15), 0.3, 0.7))
	_box(m, Vector3(px, 1.56, fz + 0.026), Vector3(0.15, 0.04, 0.006), _glow(Color(0.25, 1.0, 0.4), 2.2))
	for r in 4:
		for c in 3:
			_box(m, Vector3(px - 0.055 + c * 0.038, 1.47 - r * 0.042, fz + 0.03), Vector3(0.026, 0.03, 0.014), steel)
	_box(m, Vector3(px, 1.24, fz + 0.03), Vector3(0.12, 0.08, 0.02), _mat(Color(0.03, 0.03, 0.035), 0.5, 0.3))
	_box(m, Vector3(px, 1.24, fz + 0.041), Vector3(0.08, 0.008, 0.002), _glow(Color(0.25, 1.0, 0.4), 1.5))
	_box(m, Vector3(px + 0.04, 0.98, fz + 0.012), Vector3(0.05, 0.08, 0.024), steel)
	_box(m, Vector3(px, 0.46, fz + 0.012), Vector3(0.09, 0.07, 0.024), _mat(Color(0.1, 0.1, 0.11), 0.4, 0.5))
	# black lower front with the PUSH flap
	_box(m, Vector3(bcx, 0.56, fz + 0.04), Vector3(bw + 0.04, 0.1, 0.08), satin)
	_box(m, Vector3(bcx, 0.38, fz + 0.012), Vector3(bw - 0.04, 0.2, 0.024), _mat(Color(0.12, 0.125, 0.14), 0.35, 0.5))
	var push := _label3d("PUSH", Vector3(bcx, 0.38, fz + 0.026), 40, Color(0.32, 0.33, 0.36))
	push.pixel_size = 0.0022
	push.outline_size = 2
	m.add_child(push)
	_box(m, Vector3(0.0, 0.2, fz + 0.006), Vector3(w - 0.06, 0.006, 0.012), _mat(Color(0.02, 0.02, 0.022), 0.6, 0.2))
	# header sign
	var header := _label3d(grenade_machine_title, Vector3(0.0, 0.06 + h + 0.2, fz - 0.05), 52, Color(0.35, 1.0, 0.5))
	header.pixel_size = 0.004
	m.add_child(header)

func _grenade_front() -> Vector3:
	return _grenade_machine.global_transform * Vector3(0.0, 0.0, 0.4 + 0.5) if _grenade_machine != null else Vector3(INF, INF, INF)

# ---------------------------------------------------------------- exit gate + HUD

func _build_exit() -> void:
	var ex := Node3D.new()
	ex.name = "ExitPortal"
	ex.position = Vector3(0.0, 0.0, EXIT_Z)
	add_child(ex)
	# heavy steel gate frame with hazard jambs around the neon gate
	var dark := _gunmetal()
	var hazard := _tex_mat(_hazard_tex(), 1.4, 0.7, 0.2)
	for sx: float in [-1.0, 1.0]:
		_box(ex, Vector3(sx * 1.85, 2.05, -0.1), Vector3(0.5, 4.1, 0.5), dark)
		_box(ex, Vector3(sx * 1.85, 0.6, 0.16), Vector3(0.5, 1.2, 0.03), hazard)
		for k in 4:
			_sph(ex, Vector3(sx * 1.85, 1.6 + k * 0.7, 0.16), 0.05, _steel(), 0.6, 6)
	_box(ex, Vector3(0.0, 4.3, -0.1), Vector3(4.2, 0.5, 0.5), dark)
	_box(ex, Vector3(0.0, 4.02, 0.16), Vector3(3.2, 0.06, 0.03), hazard)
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
	hud.name = "ArmoryCarHUD"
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
	# gun inspect card (right side): name, rarity / element, stats, price, keys, message
	_inspect_panel = PanelContainer.new()
	_inspect_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_inspect_panel.anchor_left = 1.0
	_inspect_panel.anchor_right = 1.0
	_inspect_panel.anchor_top = 0.5
	_inspect_panel.anchor_bottom = 0.5
	_inspect_panel.offset_left = -470.0
	_inspect_panel.offset_right = -40.0
	_inspect_panel.offset_top = -190.0
	_inspect_panel.offset_bottom = 190.0
	_inspect_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.035, 0.05, 0.95)
	sb.border_color = cyan_strip_color
	sb.set_border_width_all(2)
	sb.border_width_left = 6
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(18.0)
	_inspect_panel.add_theme_stylebox_override("panel", sb)
	_inspect_labels["style"] = sb
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_inspect_panel.add_child(col)
	for d in [["count", 14, Color(0.6, 0.7, 0.78)], ["name", 30, Color.WHITE], ["kind", 17, cyan_strip_color], ["body", 15, Color(0.82, 0.88, 0.92)], ["price", 24, amber_strip_color.lightened(0.25)], ["msg", 18, Color(1.0, 0.4, 0.35)], ["keys", 14, Color(0.6, 0.7, 0.78)]]:
		var l := Label.new()
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_size_override("font_size", int(d[1]))
		l.add_theme_color_override("font_color", d[2])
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

## Point in the aisle in front of the counter / the bench (world space, y ignored).
func _vendor_stand() -> Vector3:
	return _counter.global_transform * Vector3(0.0, 0.0, 0.45 + 0.7) if _counter != null else Vector3(INF, INF, INF)

func _ammo_stand() -> Vector3:
	return _ammo_station.global_transform * Vector3(0.0, 0.0, 0.425 + 0.7) if _ammo_station != null else Vector3(INF, INF, INF)

func _process(delta: float) -> void:
	_t += delta
	if _keeper != null:
		_keeper.position.y = sin(_t * 1.4) * 0.015
	if _holo != null:
		_holo.rotation_degrees.y += holo_spin_speed * delta
		_holo.position.y = 0.95 + 0.62 + sin(_t * 1.8) * holo_bob_height
	if player == null or is_exiting:
		return
	var pp := Vector2(player.global_position.x, player.global_position.z)
	var vs := _vendor_stand()
	var cs := _ammo_stand()
	var vd := pp.distance_to(Vector2(vs.x, vs.z)) if _counter != null else INF
	var cd := pp.distance_to(Vector2(cs.x, cs.z)) if _ammo_station != null else INF
	var gs := _grenade_front()
	var gd := pp.distance_to(Vector2(gs.x, gs.z)) if _grenade_machine != null else INF
	_prompt_target = ""
	_prompt_rack_i = -1
	var best := INF
	for i in _wall_slots.size(): # the nearest gun still on the wall
		var ws: Dictionary = _wall_slots[i]
		if ws.get("node") == null:
			continue
		var stand: Vector3 = (ws["pos"] as Vector3) + (ws["normal"] as Vector3) * 1.2
		var wd := pp.distance_to(Vector2(stand.x, stand.z))
		if wd <= wall_gun_interact_range and wd < best:
			best = wd
			_prompt_target = "rack"
			_prompt_rack_i = i
	# armor wall (right wall, 6.4 m wide round z 5.0): distance to the strip of floor in front of it
	var ad := INF
	if armor_wall_menu_enabled and hanging_armor_enabled:
		ad = pp.distance_to(Vector2(HALF_W - 1.3, clampf(pp.y, 5.0 - 3.0, 5.0 + 3.0)))
	if vd <= vendor_interact_range and vd < best:
		best = vd
		_prompt_target = "vendor"
	if cd <= ammo_station_interact_range and cd < best:
		best = cd
		_prompt_target = "ammo"
	if gd <= grenade_machine_interact_range and gd < best:
		best = gd
		_prompt_target = "grenade"
	if ad <= armor_wall_interact_range and ad < best:
		best = ad
		_prompt_target = "armor"
	var free := _shop == null and _browse_i < 0 and not _browse_closing and bool(player.get("controls_enabled")) and not bool(player.get("inventory_open"))
	prompt_label.visible = _prompt_target != "" and free
	if _prompt_target != _last_prompt_key or _prompt_target == "vendor":
		_last_prompt_key = _prompt_target
		match _prompt_target:
			"ammo": prompt_label.text = "%s // PRESS E TO REFILL" % ammo_station_title
			"grenade": prompt_label.text = "%s // PRESS E TO BUY" % grenade_machine_title
			"armor": prompt_label.text = "%s // PRESS E FOR ARMOR SETS + REFILL" % armor_wall_title
			"rack": prompt_label.text = "GUN RACK // PRESS E TO INSPECT"
			_: prompt_label.text = ("%s // PRESS E TO BROWSE THE GUNS" if _next_unsold(-1, 1) >= 0 else "%s // GUNS SOLD OUT") % vendor_title
	if exit_trigger != null and exit_trigger.overlaps_body(player):
		_leave()

func _unhandled_input(event: InputEvent) -> void:
	if prompt_label != null and prompt_label.visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		get_viewport().set_input_as_handled()
		_open_shop()

func _open_shop() -> void:
	var mgr := get_node_or_null("/root/ShopManager")
	if mgr == null or _shop != null or _browse_i >= 0 or _browse_closing:
		return
	if _prompt_target == "rack" or _prompt_target == "vendor":
		_begin_browse(_prompt_rack_i if _prompt_target == "rack" else _next_unsold(-1, 1))
		return
	if _prompt_target == "ammo":
		_shop = AmmoMenu.new()
		_shop.name = "AmmoStationMenu"
	elif _prompt_target == "armor":
		_shop = ArmorMenu.new()
		_shop.name = "ArmorWallMenu"
		_shop.set("set_cost", armor_set_cost)
		_shop.set("rare_chance", armor_set_rare_chance)
		_shop.set("epic_chance", armor_set_epic_chance)
		_shop.set("legendary_chance", armor_set_legendary_chance)
		_shop.set("refill_cost", armor_refill_cost)
		_shop.set("refill_overshield", armor_refill_overshield)
		_shop.set("title_text", armor_wall_title)
	elif _prompt_target == "grenade":
		_shop = VendingMenu.new()
		_shop.name = "GrenadeVendingMenu"
		_shop.set("machine", "grenade") # ShopManager group "Grenade Vending Machine"
		_shop.set("max_rarity", grenade_machine_max_rarity)
		_shop.set("title_text", grenade_machine_title)
	else:
		return
	_shop.set("manager", mgr)
	add_child(_shop)
	_shop.connect("closed", func() -> void:
		_shop.queue_free()
		_shop = null)
	_shop.call("open", player)

# ---------------------------------------------------------------- wall gun inspect + buy (camera glides in on one gun at a time)

## Next gun still on the wall after `from` in direction `step` (wraps). -1 = none left.
func _next_unsold(from: int, step: int) -> int:
	var n := _wall_slots.size()
	for k in range(1, n + 1):
		var i := posmod(from + step * k, n)
		if (_wall_slots[i] as Dictionary).get("node") != null:
			return i
	return -1

func _inspect_xform(i: int) -> Transform3D:
	var s: Dictionary = _wall_slots[i]
	var target: Vector3 = s["pos"]
	var dist := inspect_distance_pistol if bool(s["pistol"]) else inspect_distance_long
	target += Vector3.UP.cross(s["normal"] as Vector3).normalized() * dist * inspect_side_shift # gun left, card right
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
		_inspect_light = _light(self, Vector3.ZERO, Color(1.0, 0.97, 0.9), inspect_light_energy, 2.6)
	_inspect_cam.fov = _prev_cam.fov
	_inspect_cam.global_transform = _prev_cam.global_transform
	_inspect_cam.make_current()
	_inspect_light.visible = true
	_inspect_panel.visible = true
	prompt_label.visible = false
	(_inspect_labels["msg"] as Label).text = ""
	_focus_gun(i)

## Glides the camera to wall gun `i` and fills in its card.
func _focus_gun(i: int) -> void:
	_browse_i = i
	var s: Dictionary = _wall_slots[i]
	if _keeper != null:
		_keeper.visible = not bool(s["hide_vendor"]) # the vendor stands in front of his own rack
	if _inspect_tween != null and _inspect_tween.is_valid():
		_inspect_tween.kill()
	_inspect_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_inspect_tween.tween_property(_inspect_cam, "global_transform", _inspect_xform(i), maxf(inspect_zoom_time, 0.05))
	_inspect_tween.tween_property(_inspect_cam, "fov", inspect_fov, maxf(inspect_zoom_time, 0.05))
	_inspect_light.global_position = (s["pos"] as Vector3) + (s["normal"] as Vector3) * 0.8 + Vector3(0.0, 0.35, 0.0)
	_refresh_card()

func _refresh_card() -> void:
	var mgr := get_node_or_null("/root/ShopManager")
	if mgr == null or _browse_i < 0:
		return
	var info: Dictionary = mgr.call("armory_wall_info", _browse_i)
	var col: Color = info.get("color", Color.WHITE)
	var left := 0
	for s in _wall_slots:
		if (s as Dictionary).get("node") != null:
			left += 1
	(_inspect_labels["style"] as StyleBoxFlat).border_color = col
	(_inspect_labels["count"] as Label).text = "WALL GUN %d / %d   //   %d LEFT" % [_browse_i + 1, _wall_slots.size(), left]
	(_inspect_labels["name"] as Label).text = str(info.get("name", ""))
	var kind := _inspect_labels["kind"] as Label
	kind.text = "%s  //  %s" % [str(info.get("rarity_name", "")), str(info.get("element", "")).to_upper() if str(info.get("element", "")) != "" else "NO ELEMENT"]
	kind.add_theme_color_override("font_color", col)
	(_inspect_labels["body"] as Label).text = str(info.get("body", ""))
	(_inspect_labels["price"] as Label).text = "SOLD" if bool(info.get("sold", false)) else "%d DATA CHIPS   (YOU HAVE %d)" % [int(info.get("price", 0)), int(info.get("balance", 0))]

func _browse_step(step: int) -> void:
	if _browse_busy:
		return
	var n := _next_unsold(_browse_i, step)
	if n >= 0 and n != _browse_i:
		(_inspect_labels["msg"] as Label).text = ""
		_focus_gun(n)

## Buys the gun in view: it lifts off its hooks toward the camera and is gone from the wall for good.
func _browse_buy() -> void:
	var mgr := get_node_or_null("/root/ShopManager")
	if mgr == null or _browse_busy or _browse_i < 0:
		return
	var s: Dictionary = _wall_slots[_browse_i]
	var res: Dictionary = mgr.call("buy_armory_wall", _browse_i)
	var msg := _inspect_labels["msg"] as Label
	msg.text = ("BOUGHT // %s" % str(res.get("msg", ""))) if bool(res.get("ok", false)) else str(res.get("msg", ""))
	msg.add_theme_color_override("font_color", Color(0.4, 1.0, 0.55) if bool(res.get("ok", false)) else Color(1.0, 0.4, 0.35))
	if not bool(res.get("ok", false)):
		return
	_browse_busy = true
	var gun := s.get("node") as Node3D
	s["node"] = null
	var pl := s.get("price_label") as Label3D
	if pl != null:
		pl.text = "SOLD"
		pl.modulate = Color(1.0, 0.3, 0.25)
	_refresh_card()
	if gun != null:
		var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_property(gun, "global_position", gun.global_position + (s["normal"] as Vector3) * 0.7 + Vector3(0.0, 0.12, 0.0), maxf(inspect_buy_time, 0.05))
		tw.tween_property(gun, "scale", Vector3.ONE * 0.02, maxf(inspect_buy_time, 0.05))
		await tw.finished
		gun.queue_free()
	await get_tree().create_timer(0.35).timeout
	_browse_busy = false
	if _browse_i < 0:
		return
	var n := _next_unsold(_browse_i, 1)
	if n >= 0:
		_focus_gun(n)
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
	if _keeper != null:
		_keeper.visible = true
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

## While a wall gun is being inspected every key belongs to the inspect view (handled here, before the pause menu sees Esc).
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
