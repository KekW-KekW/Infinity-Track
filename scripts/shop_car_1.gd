extends Node3D
## Station Shop Car (shop_car_1). RunManager puts it on every `ShopManager.shop_car_interval`-th car (5, 10, ...).
## A warm, cluttered curio-merchant train car: weathered timber, riveted arched ribs, hanging lanterns and charms,
## woven rugs, cabinets full of jars and scrolls. A hooded, masked shopkeeper (the project's techno statue model)
## stands behind a patched-awning booth. Walk up and press E and he lifts his tray of wares (shop_merchant_menu.gd:
## 3 totems, 3 armor, 6 weapons, HP Vial; stock and prices on ShopManager, group "Merchant Display"). Beside the booth stands
## a little black grenade vending machine (vending_machine_menu.gd, machine "grenade": 4 random throwables, ShopManager
## group "Grenade Vending Machine"). The EXIT portal at the far end is always open.

const ShopGfx := preload("res://scripts/graphics_kit/shop_car_graphics.gd")
const HealthHUDScript := preload("res://scripts/health_hud.gd")
const ShopMenu := preload("res://scripts/shop_merchant_menu.gd") # the merchant tray (totems, 6 weapons, HP Vial)
const VendingMenu := preload("res://scripts/vending_machine_menu.gd")
const AmmoMenu := preload("res://scripts/ammo_crate_menu.gd")
const STATUE_MODEL := "res://assets/hub/techno_statue.glb"
const FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf" # plain sign font in the shop (user, Dec 16), not the frosty one

const HALF_W := 5.0
const Z_MIN := -15.0
const Z_MAX := 15.0
const HEIGHT := 5.0
const EXIT_Z := -13.6

@export var hub_scene_path: String = "res://scenes/hub.tscn"
## Car entered when the EXIT is walked into (RunManager overrides this per run). Empty = back to the hub.
@export var next_level_scene: String = ""
@export var exit_transition_delay: float = 0.65
@export var player_start: Vector3 = Vector3(0.0, 0.05, 11.0)
@export_group("Shop car tuning")
## Uniform scale of the car interior (walls, floor, cabinets, rugs, hanging decor). 1.0 = original size.
@export var shop_car_scale: float = 1.0
## Where the merchant booth stands (booth origin, centre of its platform).
@export var booth_position: Vector3 = Vector3(0.0, 0.0, -6.0)
## Uniform scale of the booth, counter, awning and shopkeeper together.
@export var booth_scale: float = 1.0
## How close (metres from the counter) Space Nomad must stand for the "PRESS E" prompt.
@export var merchant_interact_range: float = 3.6
@export_group("Shopkeeper")
## Shopkeeper height in metres (before booth_scale).
@export var shopkeeper_height: float = 2.0
## Extra yaw (degrees) if the statue's face does not point at the player.
@export var shopkeeper_yaw_offset_deg: float = 0.0

@export_group("Grenade Vending Machine")
## Puts the little grenade vending machine beside the merchant booth. Off since Dec 19: guns and grenades are sold in the
## Armory car (armory_car_1.gd) instead; true brings the machine back here.
@export var grenade_machine_enabled: bool = false
## Floor point under the centre of the machine.
@export var grenade_machine_position: Vector3 = Vector3(4.36, 0.0, -0.55)
## Turn of the machine (degrees). -90 = back against the right wall, glass facing the aisle; 0 = facing the car entrance.
@export var grenade_machine_yaw_deg: float = -90.0
## Uniform scale of the machine (1.0 = 1.9 m tall).
@export var grenade_machine_scale: float = 1.0
## How close (metres from its front) Space Nomad must stand for its "PRESS E" prompt.
@export var grenade_machine_interact_range: float = 1.8
## Highest rarity its throwables can roll (0 Common .. 4 Legendary), like the hub machine's max_rarity.
@export_range(0, 4) var grenade_machine_max_rarity: int = 1
## Name on the machine's header (3D sign and screen).
@export var grenade_machine_title: String = "GRENADES"

@export_group("Melee Vending Machine")
## Puts the black melee-throwables vending machine against the left wall (ShopManager group "Melee Vending Machine": knives,
## axes, spears; no grenades). Same look and screen as the grenade machine.
@export var melee_machine_enabled: bool = true
## Floor point under the centre of the machine (left wall gap between the two cabinets).
@export var melee_machine_position: Vector3 = Vector3(-4.36, 0.0, -0.8)
## Turn of the machine (degrees). 90 = back against the left wall, glass facing the aisle.
@export var melee_machine_yaw_deg: float = 90.0
## Uniform scale of the machine (1.0 = 1.9 m tall).
@export var melee_machine_scale: float = 1.0
## How close (metres from its front) Space Nomad must stand for its "PRESS E" prompt.
@export var melee_machine_interact_range: float = 1.8
## Highest rarity its throwables can roll (0 Common .. 4 Legendary).
@export_range(0, 4) var melee_machine_max_rarity: int = 1
## Name on the machine's header (3D sign and screen).
@export var melee_machine_title: String = "MELEE"

@export_group("Ammo Crate")
## Puts the ammo crate on the shop counter (press E at it to refill ranged weapons, ShopManager group "Ammo Crate").
@export var ammo_crate_enabled: bool = true
## Where the crate sits, in booth space (the counter top is at y 1.18, its front edge at z 1.1).
@export var ammo_crate_offset: Vector3 = Vector3(1.1, 1.18, 0.62)
## Turn of the crate on the counter (degrees).
@export var ammo_crate_yaw_deg: float = -10.0
## How close (metres from the counter in front of the crate) Space Nomad must stand for its "PRESS E" prompt.
@export var ammo_crate_interact_range: float = 1.4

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

var player: CharacterBody3D
var _ammo_crate: Node3D
var _grenade_machine: Node3D
var _melee_machine: Node3D
var _prompt_target: String = ""
var font: Font
var is_exiting: bool = false
var exit_trigger: Area3D
var prompt_label: Label
var entry_flash: ColorRect
var _shop: CanvasLayer
var _keeper: Node3D
var _t: float = 0.0
var _tex_cache: Dictionary = {}
var _ink_mat: StandardMaterial3D
var _flames: Array = []
var _last_prompt_target: String = "<none>" # perf: prompt text is only rewritten when the target changes

func _ready() -> void:
	player = get_node_or_null("Player") as CharacterBody3D
	if ResourceLoader.exists(FONT_PATH):
		font = load(FONT_PATH) as Font
	_build_environment()
	_build_room()
	_build_booth()
	_build_shopkeeper()
	if grenade_machine_enabled:
		_build_grenade_machine()
	if melee_machine_enabled:
		_build_melee_machine()
	if ammo_crate_enabled:
		_build_ammo_crate()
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
	entry_flash.color = Color(0.05, 0.03, 0.0, 1.0)
	create_tween().tween_property(entry_flash, "color:a", 0.0, 0.7)
	ShopGfx.apply(self, "shop")

# ---------------------------------------------------------------- textures (procedural, hand-painted feel)

func _hash(x: int, y: int) -> float:
	var n: int = (x * 374761393 + y * 668265263) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n & 0xffff) / 65535.0

## Weathered timber planks. `across` = index of the axis that runs across the planks (0 = x, 1 = y of the image).
func _planks_tex(base: Color, rows: int, vertical: bool) -> ImageTexture:
	var key := "planks_%s_%d_%s" % [base.to_html(), rows, str(vertical)]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var size := 256
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGB8)
	var rh := size / rows
	for y in range(size):
		for x in range(size):
			var a := x if vertical else y
			var b := y if vertical else x
			var row := a / rh
			var t := float(a % rh) / float(rh)
			var tone := 0.82 + 0.3 * _hash(row, 7)
			var seam := t < 0.045 or t > 0.975
			var off := int(_hash(row, 3) * size)
			if absi(b - off) < 2:
				seam = true
			var grain := 0.78 + 0.4 * _hash(b / 28 + row * 11, a / 2) * 0.7 + 0.25 * _hash(b / 5, a)
			var c := base * tone * grain
			if _hash(x / 9, y / 9) > 0.96:
				c *= 0.7 # knots / stains
			if seam:
				c = Color(0.05, 0.03, 0.02)
			c.a = 1.0
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex

func _rug_tex(c1: Color, c2: Color, c3: Color) -> ImageTexture:
	var key := "rug_%s_%s_%s" % [c1.to_html(), c2.to_html(), c3.to_html()]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var size := 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGB8)
	var pal := [c1, c2, c3, Color(0.93, 0.78, 0.5), Color(0.12, 0.08, 0.1)]
	for y in range(size):
		for x in range(size):
			var u := absf(float(x) / size - 0.5) * 2.0
			var v := absf(float(y) / size - 0.5) * 2.0
			var m := maxf(u, v)
			var d := u + v
			var c: Color
			if m > 0.9:
				c = pal[4]
			elif m > 0.8:
				c = pal[3]
			elif m > 0.62:
				c = pal[0] if int(float(x + y) / 8.0) % 2 == 0 else pal[1]
			elif m > 0.54:
				c = pal[3]
			elif d < 0.5:
				c = pal[2] if d > 0.25 else pal[3]
			elif d < 0.75:
				c = pal[1]
			else:
				c = pal[0]
			c = c * (0.85 + 0.2 * _hash(x, y))
			c.a = 1.0
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex

func _patch_tex(palette: Array) -> ImageTexture:
	var key := "patch_%d" % palette.size()
	for p in palette:
		key += (p as Color).to_html()
	if _tex_cache.has(key):
		return _tex_cache[key]
	var size := 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGB8)
	for y in range(size):
		for x in range(size):
			var cx := x / 32
			var cy := y / 32
			var c: Color = palette[int(_hash(cx, cy) * 97.0) % palette.size()]
			c = c * (0.85 + 0.25 * _hash(x / 2, y / 2))
			var lx := x % 32
			var ly := y % 32
			if lx < 2 or ly < 2:
				c = Color(0.18, 0.12, 0.08)
			elif (lx == 4 or ly == 4) and (x + y) % 6 < 3:
				c = c * 0.6 # stitches
			c.a = 1.0
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex

# ---------------------------------------------------------------- build helpers

func _mat(col: Color, rough: float = 0.6, metal: float = 0.3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _wood(col: Color = Color(0.55, 0.36, 0.2), rows: int = 4, scale_m: float = 0.5, vertical: bool = false) -> StandardMaterial3D:
	var m := _mat(Color.WHITE, 0.85, 0.0)
	m.albedo_texture = _planks_tex(col, rows, vertical)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * scale_m
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func _brass() -> StandardMaterial3D:
	return _mat(Color(0.72, 0.52, 0.2), 0.4, 0.8)

func _iron() -> StandardMaterial3D:
	return _mat(Color(0.16, 0.15, 0.15), 0.55, 0.7)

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

func _ink() -> StandardMaterial3D:
	if _ink_mat == null:
		_ink_mat = StandardMaterial3D.new()
		_ink_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ink_mat.albedo_color = Color(0.04, 0.025, 0.02)
		_ink_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	return _ink_mat

## Box mesh (optionally solid). `ink` adds a dark hand-inked outline shell around it.
func _box(parent: Node, pos: Vector3, size: Vector3, mat: Material, solid: bool, ink: bool = false) -> Node3D:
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
	if ink:
		var om := MeshInstance3D.new()
		var ob := BoxMesh.new()
		ob.size = size + Vector3.ONE * 0.06
		ob.material = _ink()
		om.mesh = ob
		holder.add_child(om)
	holder.position = pos
	parent.add_child(holder)
	return holder

## Invisible solid box collider (local to `parent`), so open frames and thin legs can't be walked through.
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
	mesh.material = mat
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

## Thin beam between two points in the XY plane (rib width runs along Z).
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

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.02, 0.015)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.42, 0.28)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.fog_enabled = true
	env.fog_light_color = Color(0.32, 0.2, 0.1)
	env.fog_density = 0.012
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

# ---------------------------------------------------------------- the car

func _build_room() -> void:
	var root := Node3D.new()
	root.name = "ShopCarWorld"
	root.scale = Vector3.ONE * shop_car_scale
	add_child(root)
	var span := Z_MAX - Z_MIN
	var cz := (Z_MAX + Z_MIN) * 0.5
	# Shell: plank floor (planks run along the car), dark ceiling, timber walls.
	_box(root, Vector3(0.0, -0.1, cz), Vector3(HALF_W * 2.0, 0.2, span), _wood(Color(0.42, 0.29, 0.18), 5, 0.35, true), true)
	_box(root, Vector3(0.0, HEIGHT + 0.1, cz), Vector3(HALF_W * 2.0, 0.2, span), _wood(Color(0.3, 0.2, 0.12), 4, 0.4), true)
	var wall := _wood(Color(0.42, 0.28, 0.17), 6, 0.45)
	_box(root, Vector3(-HALF_W - 0.1, HEIGHT * 0.5, cz), Vector3(0.2, HEIGHT, span), wall, true)
	_box(root, Vector3(HALF_W + 0.1, HEIGHT * 0.5, cz), Vector3(0.2, HEIGHT, span), wall, true)
	_box(root, Vector3(0.0, HEIGHT * 0.5, Z_MAX + 0.1), Vector3(HALF_W * 2.0, HEIGHT, 0.2), wall, true)
	_box(root, Vector3(0.0, HEIGHT * 0.5, Z_MIN - 0.1), Vector3(HALF_W * 2.0, HEIGHT, 0.2), wall, true)
	_build_ribs(root)
	_build_windows(root)
	_build_rugs(root)
	_build_furniture(root)
	_build_hanging_decor(root)
	_build_lanterns(root)

## Arched, riveted iron ribs spanning the ceiling, plus a dark iron skirting at the wall base.
func _build_ribs(root: Node3D) -> void:
	var iron := _iron()
	var brass := _brass()
	var z := Z_MAX - 1.2
	while z > Z_MIN + 0.5:
		for sx in [-1.0, 1.0]:
			var prev := Vector3(sx * (HALF_W - 0.08), 2.9, z)
			for i in range(1, 11):
				var ang := float(i) / 10.0 * PI * 0.5
				var p := Vector3(sx * (HALF_W - 0.08) * cos(ang), 2.9 + (HEIGHT - 0.1 - 2.9) * sin(ang), z)
				_beam(root, prev, p, 0.2, 0.34, iron)
				_sph(root, p, 0.1, brass, 0.6, 6)
				prev = p
		# Straight vertical post under each rib on both walls.
		for sx in [-1.0, 1.0]:
			_box(root, Vector3(sx * (HALF_W - 0.1), 1.45, z), Vector3(0.2, 2.9, 0.34), iron, false)
		z -= 3.6
	# Wall-base skirting.
	var span := Z_MAX - Z_MIN
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(sx * (HALF_W - 0.08), 0.22, (Z_MAX + Z_MIN) * 0.5), Vector3(0.16, 0.44, span), _wood(Color(0.3, 0.19, 0.11), 2, 0.5), false)

func _build_windows(root: Node3D) -> void:
	var frame := _mat(Color(0.2, 0.17, 0.14), 0.5, 0.7)
	var pane := _neon(Color(0.07, 0.12, 0.18))
	for sx in [-1.0, 1.0]:
		for z in [11.0, 4.0, -3.0, -10.5]:
			var x: float = sx * (HALF_W - 0.14)
			_box(root, Vector3(x, 2.1, z), Vector3(0.06, 1.5, 1.7), pane, false)
			_box(root, Vector3(x - sx * 0.03, 2.1, z), Vector3(0.1, 1.64, 0.09), frame, false)
			for dz in [-0.85, 0.85]:
				_box(root, Vector3(x - sx * 0.03, 2.1, z + dz), Vector3(0.1, 1.64, 0.1), frame, false)
			for dy in [-0.8, 0.8]:
				_box(root, Vector3(x - sx * 0.03, 2.1 + dy, z), Vector3(0.1, 0.1, 1.8), frame, false)
			for dz in [-0.85, 0.85]:
				for dy in [-0.8, 0.8]:
					_sph(root, Vector3(x - sx * 0.1, 2.1 + dy, z + dz), 0.05, _brass(), 1.0, 6)

func _build_rugs(root: Node3D) -> void:
	var rugs := [
		[Vector3(0.0, 0.012, 9.5), Vector2(3.4, 4.8), 4.0, Color(0.62, 0.2, 0.16), Color(0.15, 0.38, 0.4), Color(0.8, 0.55, 0.22)],
		[Vector3(-0.8, 0.016, 3.3), Vector2(2.6, 3.6), -8.0, Color(0.16, 0.36, 0.42), Color(0.55, 0.18, 0.2), Color(0.85, 0.65, 0.3)],
		[Vector3(0.5, 0.012, -2.6), Vector2(3.0, 2.0), 12.0, Color(0.5, 0.22, 0.18), Color(0.2, 0.3, 0.38), Color(0.78, 0.5, 0.25)],
		[Vector3(0.0, 0.012, -11.3), Vector2(3.6, 2.4), 0.0, Color(0.2, 0.4, 0.38), Color(0.6, 0.22, 0.2), Color(0.85, 0.62, 0.26)],
	]
	for r in rugs:
		var m := _mat(Color.WHITE, 0.95, 0.0)
		m.albedo_texture = _rug_tex(r[3], r[4], r[5])
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3((r[1] as Vector2).x, 0.025, (r[1] as Vector2).y)
		bm.material = m
		mi.mesh = bm
		mi.position = r[0]
		mi.rotation_degrees.y = r[2]
		root.add_child(mi)

# ---- cabinets, shelves and clutter

func _jar(parent: Node, pos: Vector3, rng: RandomNumberGenerator) -> void:
	var cols := [Color(0.35, 0.9, 0.45), Color(0.9, 0.35, 0.75), Color(0.35, 0.8, 1.0), Color(1.0, 0.7, 0.25), Color(0.95, 0.4, 0.3)]
	var c: Color = cols[rng.randi() % cols.size()]
	var h := rng.randf_range(0.2, 0.34)
	var r := rng.randf_range(0.06, 0.1)
	_cyl(parent, pos + Vector3(0, h * 0.5, 0), r, r, h, _glow(c * 0.8, 0.9), Vector3.ZERO, 8)
	_cyl(parent, pos + Vector3(0, h + 0.025, 0), r * 0.7, r * 0.7, 0.05, _mat(Color(0.35, 0.22, 0.12), 0.8, 0.0), Vector3.ZERO, 8)

func _book_row(parent: Node, pos: Vector3, count: int, rng: RandomNumberGenerator, along_z: bool) -> void:
	var cols := [Color(0.5, 0.15, 0.12), Color(0.15, 0.3, 0.4), Color(0.2, 0.4, 0.22), Color(0.45, 0.32, 0.12), Color(0.3, 0.15, 0.3)]
	var off := 0.0
	for i in range(count):
		var w := rng.randf_range(0.05, 0.09)
		var h := rng.randf_range(0.22, 0.34)
		var sz := Vector3(0.2, h, w)
		if not along_z:
			sz = Vector3(w, h, 0.2)
		var p := pos + (Vector3(0, h * 0.5, off + w * 0.5) if along_z else Vector3(off + w * 0.5, h * 0.5, 0))
		_box(parent, p, sz, _mat(cols[rng.randi() % cols.size()], 0.8, 0.0), false)
		off += w + 0.005

## Tall cabinet against a side wall. `side` = -1 (left wall) / +1 (right wall); the open shelves face the aisle.
func _cabinet(root: Node3D, z: float, side: float, w: float, h: float, rng: RandomNumberGenerator) -> void:
	var d := 0.75
	var cx: float = side * (HALF_W - d * 0.5 - 0.05)
	var face: float = -side # direction toward the aisle
	var wood := _wood(Color(0.5, 0.32, 0.18), 5, 0.6)
	var dark := _wood(Color(0.34, 0.21, 0.12), 4, 0.6)
	var cab := Node3D.new()
	cab.name = "Cabinet"
	cab.position = Vector3(cx, 0.0, z)
	root.add_child(cab)
	# Full-height collider so the open upper shelving can't be walked through.
	_solid_block(cab, Vector3(0, h * 0.5, 0), Vector3(d, h, w))
	# Lower doored body (solid) + upper open shelving frame.
	_box(cab, Vector3(0, 0.55, 0), Vector3(d, 1.1, w), wood, true, true)
	_box(cab, Vector3(face * (d * 0.5 + 0.015), 0.55, -w * 0.25), Vector3(0.03, 0.9, w * 0.46), dark, false)
	_box(cab, Vector3(face * (d * 0.5 + 0.015), 0.55, w * 0.25), Vector3(0.03, 0.9, w * 0.46), dark, false)
	for sz in [-0.06, 0.06]:
		_sph(cab, Vector3(face * (d * 0.5 + 0.05), 0.6, sz), 0.035, _brass(), 1.0, 6)
	_box(cab, Vector3(face * 0.04, 1.14, 0), Vector3(d + 0.1, 0.07, w + 0.1), dark, false, true)
	var top_h := h - 1.18
	_box(cab, Vector3(-face * (d * 0.5 - 0.03), 1.18 + top_h * 0.5, 0), Vector3(0.06, top_h, w), dark, false)
	for sz in [-w * 0.5 + 0.03, w * 0.5 - 0.03]:
		_box(cab, Vector3(0, 1.18 + top_h * 0.5, sz), Vector3(d - 0.1, top_h, 0.06), wood, false, true)
	_box(cab, Vector3(0, h + 0.03, 0), Vector3(d + 0.08, 0.07, w + 0.08), dark, false, true)
	var tiers := 3
	for i in range(tiers):
		var sy: float = 1.18 + float(i) * top_h / tiers + 0.02
		if i > 0:
			_box(cab, Vector3(0, sy, 0), Vector3(d - 0.08, 0.04, w - 0.08), wood, false)
		var n := int(w / 0.28)
		for k in range(n):
			var pz: float = -w * 0.5 + 0.2 + k * (w - 0.4) / maxf(n - 1, 1)
			var pos := Vector3(face * 0.02, sy + 0.02, pz)
			match rng.randi() % 4:
				0, 1: _jar(cab, pos, rng)
				2: _book_row(cab, pos + Vector3(-0.08 * 0, 0, -0.06), 3, rng, true)
				3:
					var sc := _cyl(cab, pos + Vector3(0, 0.12, 0), 0.05, 0.05, 0.3, _mat(Color(0.85, 0.75, 0.55), 0.9, 0.0), Vector3(90, 0, 0), 8)
					sc.rotation_degrees = Vector3(0, 0, 0)
	# Crown clutter: a chest and rolled scrolls on top.
	_box(cab, Vector3(0, h + 0.2, 0), Vector3(0.5, 0.26, 0.5), _wood(Color(0.42, 0.26, 0.14), 3, 0.6), false, true)
	_box(cab, Vector3(0, h + 0.2, 0), Vector3(0.52, 0.04, 0.52), _brass(), false)

func _crate(root: Node3D, pos: Vector3, size: Vector3, yaw: float) -> void:
	var n := _box(root, pos + Vector3(0, size.y * 0.5, 0), size, _wood(Color(0.46, 0.3, 0.17), 3, 0.7), true, true)
	n.rotation_degrees.y = yaw
	for dx in [-1.0, 1.0]:
		var band := _box(n, Vector3(dx * size.x * 0.4, 0, 0), Vector3(0.06, size.y + 0.03, size.z + 0.03), _iron(), false)
		band.rotation = Vector3.ZERO

func _side_table(root: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> void:
	var t := Node3D.new()
	t.position = pos
	root.add_child(t)
	var wood := _wood(Color(0.44, 0.28, 0.16), 3, 0.7)
	_box(t, Vector3(0, 0.82, 0), Vector3(1.1, 0.08, 0.8), wood, true, true)
	_solid_block(t, Vector3(0, 0.4, 0), Vector3(1.1, 0.8, 0.8))
	for sx in [-0.5, 0.5]:
		for sz in [-0.34, 0.34]:
			_box(t, Vector3(sx, 0.4, sz), Vector3(0.08, 0.8, 0.08), wood, false)
	var cloth := _mat(Color.WHITE, 0.95, 0.0)
	cloth.albedo_texture = _patch_tex([Color(0.55, 0.2, 0.22), Color(0.4, 0.2, 0.4), Color(0.7, 0.45, 0.2)])
	_box(t, Vector3(0, 0.875, 0), Vector3(0.9, 0.012, 0.9 * 0.7), cloth, false)
	_jar(t, Vector3(-0.3, 0.88, 0.1), rng)
	_jar(t, Vector3(0.0, 0.88, -0.15), rng)
	_book_row(t, Vector3(0.2, 0.88, 0.1), 3, rng, false)

func _build_furniture(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	# Left wall (-x) and right wall (+x): tall cabinets, kept clear of the booth/exit end.
	_cabinet(root, 12.2, -1.0, 2.0, 3.0, rng)
	_cabinet(root, 12.2, 1.0, 2.0, 3.4, rng)
	_cabinet(root, 7.4, -1.0, 2.2, 3.5, rng)
	_cabinet(root, 6.9, 1.0, 1.8, 2.9, rng)
	_cabinet(root, 1.0, -1.0, 2.2, 3.2, rng)
	_cabinet(root, 1.2, 1.0, 2.0, 3.6, rng)
	_cabinet(root, -2.4, -1.0, 1.8, 3.0, rng)
	_cabinet(root, -2.2, 1.0, 1.8, 3.3, rng)
	_side_table(root, Vector3(-3.9, 0.0, 9.6), rng)
	_side_table(root, Vector3(3.95, 0.0, 4.0), rng)
	_crate(root, Vector3(-4.2, 0.0, -9.8), Vector3(0.9, 0.8, 0.9), 15.0)
	_crate(root, Vector3(-4.2, 0.8, -9.8), Vector3(0.6, 0.55, 0.6), -10.0)
	_crate(root, Vector3(4.2, 0.0, -10.4), Vector3(1.0, 0.7, 0.8), -8.0)
	_crate(root, Vector3(4.15, 0.0, -9.0), Vector3(0.7, 0.55, 0.7), 20.0)
	# Barrel by the right wall.
	_cyl(root, Vector3(4.2, 0.45, 9.0), 0.36, 0.3, 0.9, _wood(Color(0.4, 0.26, 0.14), 4, 0.7, true), Vector3.ZERO, 14)
	for hy in [-0.25, 0.25]:
		_cyl(root, Vector3(4.2, 0.45 + hy, 9.0), 0.37, 0.37, 0.05, _iron(), Vector3.ZERO, 14)
	var bsb := StaticBody3D.new()
	bsb.position = Vector3(4.2, 0.45, 9.0)
	var bcs := CollisionShape3D.new()
	var bsh := CylinderShape3D.new()
	bsh.radius = 0.36
	bsh.height = 0.9
	bcs.shape = bsh
	bsb.add_child(bcs)
	root.add_child(bsb)

func _build_hanging_decor(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var cord := _mat(Color(0.12, 0.08, 0.05), 0.9, 0.0)
	var cols := [Color(0.3, 0.85, 0.9), Color(1.0, 0.7, 0.3), Color(0.8, 0.4, 0.95), Color(0.5, 0.95, 0.5), Color(0.95, 0.4, 0.4)]
	for i in range(26):
		var x := rng.randf_range(-3.8, 3.8)
		var z := rng.randf_range(-12.5, 13.5)
		var top_y := HEIGHT - 0.55 * (1.0 - absf(x) / HALF_W * 0.0) - (absf(x) / HALF_W) * (absf(x) / HALF_W) * 0.9 + 0.5
		var len := rng.randf_range(0.35, 1.4)
		_cyl(root, Vector3(x, top_y - len * 0.5, z), 0.008, 0.008, len, cord, Vector3.ZERO, 3)
		var end := Vector3(x, top_y - len, z)
		var c: Color = cols[rng.randi() % cols.size()]
		match rng.randi() % 4:
			0:
				var cry := _sph(root, end - Vector3(0, 0.12, 0), 0.07, _glow(c, 1.4), 2.2, 4)
				cry.rotation_degrees.y = 45.0
			1:
				_sph(root, end - Vector3(0, 0.08, 0), 0.07, _glow(c * 0.9, 0.9), 1.0, 10)
			2:
				_cyl(root, end - Vector3(0, 0.1, 0), 0.08, 0.0, 0.2, _brass(), Vector3.ZERO, 6)
			3:
				var ring := TorusMesh.new()
				ring.inner_radius = 0.05
				ring.outer_radius = 0.075
				_mesh_node(root, ring, end - Vector3(0, 0.08, 0), _brass(), Vector3(90, rng.randf_range(0, 90), 0))
	# Dreamcatchers: ring + web + feathers.
	for dc in [[Vector3(-4.7, 3.4, 9.2), 90.0], [Vector3(4.7, 3.5, -1.0), -90.0], [Vector3(-4.7, 3.2, -7.5), 90.0], [Vector3(4.7, 3.3, 7.8), -90.0]]:
		var g := Node3D.new()
		g.position = dc[0]
		g.rotation_degrees.y = dc[1]
		root.add_child(g)
		var ring := TorusMesh.new()
		ring.inner_radius = 0.2
		ring.outer_radius = 0.24
		_mesh_node(g, ring, Vector3.ZERO, _mat(Color(0.55, 0.38, 0.2), 0.8, 0.0), Vector3(90, 0, 0))
		for a in range(3):
			var web := _box(g, Vector3.ZERO, Vector3(0.4, 0.012, 0.012), _mat(Color(0.8, 0.75, 0.6), 0.9, 0.0), false)
			web.rotation_degrees.z = a * 60.0
		for f in range(3):
			var fx := (f - 1) * 0.12
			_cyl(g, Vector3(fx, -0.32, 0.0), 0.012, 0.012, 0.18, cord, Vector3.ZERO, 3)
			_sph(g, Vector3(fx, -0.46, 0.0), 0.045, _mat(cols[(f + 1) % cols.size()], 0.8, 0.0), 2.6, 6)

func _lantern(parent: Node, pos: Vector3, drop: float, energy: float = 1.4, rng: float = 7.0) -> void:
	var l := Node3D.new()
	l.position = pos
	parent.add_child(l)
	_cyl(l, Vector3(0, drop * 0.5, 0), 0.008, 0.008, drop, _mat(Color(0.1, 0.07, 0.05)), Vector3.ZERO, 3)
	var y := 0.0
	_box(l, Vector3(0, y - 0.05, 0), Vector3(0.28, 0.05, 0.28), _iron(), false)
	_box(l, Vector3(0, y - 0.3, 0), Vector3(0.22, 0.38, 0.22), _glow(Color(1.0, 0.72, 0.32), 2.6), false)
	for sx in [-0.12, 0.12]:
		for sz in [-0.12, 0.12]:
			_box(l, Vector3(sx, y - 0.3, sz), Vector3(0.03, 0.42, 0.03), _iron(), false)
	_box(l, Vector3(0, y - 0.54, 0), Vector3(0.28, 0.05, 0.28), _iron(), false)
	_cyl(l, Vector3(0, y + 0.03, 0), 0.02, 0.17, 0.1, _iron(), Vector3.ZERO, 6)
	_light(l, Vector3(0, y - 0.3, 0), Color(1.0, 0.68, 0.34), energy, rng)

func _build_lanterns(root: Node3D) -> void:
	for z in [10.5, 3.0, -2.2, -11.8]:
		_lantern(root, Vector3(0.0, 4.0 + 0.2, z), 0.8, 1.5, 8.5)
	# Candle clusters on cabinet tops give extra warm pools.
	_light(root, Vector3(-4.2, 3.0, 7.4), Color(1.0, 0.6, 0.3), 0.7, 4.0)
	_light(root, Vector3(4.2, 3.4, 1.2), Color(1.0, 0.6, 0.3), 0.7, 4.0)

# ---------------------------------------------------------------- the merchant booth

func _potion(parent: Node, pos: Vector3, col: Color, r: float) -> void:
	_sph(parent, pos + Vector3(0, r, 0), r, _glow(col, 1.2), 1.0, 12)
	_cyl(parent, pos + Vector3(0, r * 2.0 + 0.05, 0), r * 0.28, r * 0.28, 0.14, _mat(col * 0.7, 0.3, 0.0), Vector3.ZERO, 8)
	_cyl(parent, pos + Vector3(0, r * 2.0 + 0.15, 0), r * 0.32, r * 0.32, 0.05, _mat(Color(0.4, 0.26, 0.14), 0.8, 0.0), Vector3.ZERO, 8)

func _candle(parent: Node, pos: Vector3, h: float) -> void:
	_cyl(parent, pos + Vector3(0, h * 0.5, 0), 0.04, 0.045, h, _mat(Color(0.93, 0.88, 0.7), 0.9, 0.0), Vector3.ZERO, 8)
	var f := _sph(parent, pos + Vector3(0, h + 0.05, 0), 0.03, _glow(Color(1.0, 0.8, 0.35), 4.0), 1.8, 6)
	_flames.append(f)

func _build_booth() -> void:
	var booth := Node3D.new()
	booth.name = "ShopBooth"
	booth.position = booth_position
	booth.scale = Vector3.ONE * booth_scale
	add_child(booth)
	var wood := _wood(Color(0.5, 0.32, 0.18), 4, 0.6)
	var dark := _wood(Color(0.32, 0.2, 0.11), 4, 0.6)
	var brass := _brass()
	var iron := _iron()
	# Rug-covered platform.
	_box(booth, Vector3(0.0, 0.06, -0.6), Vector3(5.2, 0.12, 3.0), dark, false, true)
	var rm := _mat(Color.WHITE, 0.95, 0.0)
	rm.albedo_texture = _rug_tex(Color(0.58, 0.2, 0.17), Color(0.17, 0.36, 0.4), Color(0.82, 0.6, 0.24))
	_box(booth, Vector3(0.0, 0.13, -0.5), Vector3(4.4, 0.02, 2.4), rm, false)
	# Counter: planked body with inset panels, brass brackets, overhanging top.
	_box(booth, Vector3(0.0, 0.55, 0.6), Vector3(3.6, 1.1, 0.8), wood, true, true)
	for px in [-1.2, 0.0, 1.2]:
		_box(booth, Vector3(px, 0.5, 1.012), Vector3(1.0, 0.7, 0.03), dark, false)
		_box(booth, Vector3(px, 0.5, 1.03), Vector3(0.78, 0.02, 0.02), brass, false)
	for sx in [-1.8, 1.8]:
		_box(booth, Vector3(sx, 0.55, 1.03), Vector3(0.14, 1.1, 0.06), iron, false)
		for sy in [0.12, 0.98]:
			_sph(booth, Vector3(sx, sy, 1.08), 0.04, brass, 1.0, 6)
	_box(booth, Vector3(0.0, 1.13, 0.62), Vector3(3.9, 0.1, 1.0), dark, true, true)
	# Patched teal cloth runner draped across the top and down the front.
	var cloth := _mat(Color.WHITE, 0.95, 0.0)
	cloth.albedo_texture = _patch_tex([Color(0.2, 0.42, 0.44), Color(0.5, 0.25, 0.25), Color(0.65, 0.52, 0.32)])
	_box(booth, Vector3(0.4, 1.188, 0.62), Vector3(1.5, 0.012, 0.8), cloth, false)
	_box(booth, Vector3(0.4, 0.93, 1.125), Vector3(1.5, 0.5, 0.012), cloth, false)
	# Hanging keys & medallions on the counter front.
	for k in range(5):
		var kx := -1.5 + k * 0.28
		_cyl(booth, Vector3(kx, 0.9, 1.06), 0.004, 0.004, 0.3, iron, Vector3.ZERO, 3)
		_cyl(booth, Vector3(kx, 0.72, 1.07), 0.06 if k % 2 == 0 else 0.035, 0.06 if k % 2 == 0 else 0.035, 0.02, brass, Vector3(90, 0, 0), 12)
	# Counter props.
	_potion(booth, Vector3(-1.45, 1.18, 0.7), Color(0.75, 0.4, 0.95), 0.1)
	_potion(booth, Vector3(-1.2, 1.18, 0.78), Color(0.4, 0.9, 1.0), 0.075)
	_potion(booth, Vector3(-0.95, 1.18, 0.55), Color(1.0, 0.72, 0.3), 0.14)
	_candle(booth, Vector3(-1.7, 1.18, 0.35), 0.28)
	_candle(booth, Vector3(-1.55, 1.18, 0.3), 0.18)
	_light(booth, Vector3(-1.6, 1.75, 0.45), Color(1.0, 0.7, 0.35), 0.9, 3.5)
	_cyl(booth, Vector3(-0.55, 1.22, 0.85), 0.045, 0.045, 0.5, _mat(Color(0.88, 0.8, 0.6), 0.9, 0.0), Vector3(0, 0, 90), 8)
	_cyl(booth, Vector3(-0.5, 1.26, 0.7), 0.045, 0.045, 0.45, _mat(Color(0.8, 0.7, 0.5), 0.9, 0.0), Vector3(0, 0, 90), 8)
	for c in range(4):
		_cyl(booth, Vector3(0.05 + c * 0.07, 1.2, 0.95 - c * 0.02), 0.035, 0.035, 0.012, _glow(Color(1.0, 0.8, 0.3), 0.8), Vector3.ZERO, 8)
	# Brass scales (right of centre; moved in a little so the ammo crate fits beside the cauldron).
	var sx0 := 0.5
	_cyl(booth, Vector3(sx0, 1.18 + 0.02, 0.6), 0.1, 0.12, 0.04, brass, Vector3.ZERO, 10)
	_cyl(booth, Vector3(sx0, 1.18 + 0.32, 0.6), 0.016, 0.016, 0.6, brass, Vector3.ZERO, 6)
	_box(booth, Vector3(sx0, 1.18 + 0.62, 0.6), Vector3(0.7, 0.02, 0.02), brass, false)
	for dx in [-0.33, 0.33]:
		_cyl(booth, Vector3(sx0 + dx, 1.18 + 0.4, 0.6), 0.003, 0.003, 0.4, iron, Vector3.ZERO, 3)
		_cyl(booth, Vector3(sx0 + dx, 1.18 + 0.2, 0.6), 0.11, 0.07, 0.03, brass, Vector3.ZERO, 12)
	# Cauldron with a green glow.
	var cx := 1.65
	_sph(booth, Vector3(cx, 1.18 + 0.28, 0.6), 0.27, iron, 1.0, 14)
	_cyl(booth, Vector3(cx, 1.18 + 0.43, 0.6), 0.2, 0.2, 0.02, _glow(Color(0.4, 1.0, 0.5), 2.0), Vector3.ZERO, 12)
	for a in range(3):
		var ang := a * TAU / 3.0
		_cyl(booth, Vector3(cx + cos(ang) * 0.17, 1.18 + 0.04, 0.6 + sin(ang) * 0.17), 0.025, 0.035, 0.12, iron, Vector3.ZERO, 5)
	_light(booth, Vector3(cx, 1.9, 0.6), Color(0.4, 1.0, 0.55), 0.7, 2.6)
	# Back wall with shelving, jars and books on either side of the shopkeeper.
	_box(booth, Vector3(0.0, 2.1, -1.9), Vector3(5.0, 4.2, 0.2), dark, true, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for side in [-1.0, 1.0]:
		for sy in [1.3, 2.1, 2.9]:
			_box(booth, Vector3(side * 1.75, sy, -1.65), Vector3(1.3, 0.06, 0.4), wood, false, true)
			for k in range(4):
				var p := Vector3(side * 1.75 - 0.5 + k * 0.33, sy + 0.03, -1.65)
				if (k + int(sy * 10)) % 3 == 0:
					_book_row(booth, p + Vector3(-0.08, 0, 0), 3, rng, false)
				else:
					_jar(booth, p, rng)
	# Corner posts, side shelf under the awning, and a crate at the right end.
	for sx in [-2.45, 2.45]:
		_box(booth, Vector3(sx, 1.9, 1.15), Vector3(0.2, 3.8, 0.2), dark, true, true)
		_box(booth, Vector3(sx, 1.9, -1.78), Vector3(0.2, 3.8, 0.2), dark, true, true)
		for sy in [0.2, 3.4]:
			_box(booth, Vector3(sx, sy, 1.15), Vector3(0.26, 0.14, 0.26), iron, false)
		_beam(booth, Vector3(sx, 3.0, 1.15), Vector3(sx * 0.82, 3.6, 1.15), 0.12, 0.12, dark)
	_box(booth, Vector3(0.0, 3.85, -0.5), Vector3(5.2, 0.18, 3.0), dark, false, true)
	_box(booth, Vector3(2.0, 0.35, -1.0), Vector3(0.7, 0.7, 0.7), wood, true, true)
	# Patched fabric awning: three tilted panels + scalloped hem.
	var panel_cols := [Color(0.78, 0.7, 0.55), Color(0.3, 0.55, 0.55), Color(0.62, 0.3, 0.28)]
	for i in range(3):
		var am := _mat(Color.WHITE, 0.95, 0.0)
		am.albedo_texture = _patch_tex([panel_cols[i], panel_cols[(i + 1) % 3], Color(0.6, 0.45, 0.3), Color(0.35, 0.5, 0.45)])
		am.cull_mode = BaseMaterial3D.CULL_DISABLED
		var px := -1.75 + i * 1.75
		var pan := _box(booth, Vector3(px, 3.55, 0.45), Vector3(1.75, 0.05, 2.0), am, false)
		pan.rotation_degrees.x = 24.0 - i * 4.0
		pan.rotation_degrees.z = (i - 1) * 3.0
		for f in range(5):
			var flap := MeshInstance3D.new()
			var pm := PrismMesh.new()
			pm.size = Vector3(0.34, 0.26, 0.03)
			pm.material = am
			flap.mesh = pm
			flap.position = Vector3(px - 0.7 + f * 0.35, 3.25 - i * 0.03, 1.38 + i * 0.01 - 0.03)
			flap.rotation_degrees = Vector3(0, 0, 180.0)
			booth.add_child(flap)
	# Lanterns: one hanging from the awning, one on the right post bracket.
	_lantern(booth, Vector3(-1.1, 3.5, 0.55), 0.35, 1.6, 6.0)
	_lantern(booth, Vector3(2.25, 3.25, 1.2), 0.15, 1.2, 4.5)
	# Hanging charms from the awning front.
	for k in range(6):
		var hx := -2.0 + k * 0.8
		_cyl(booth, Vector3(hx, 3.1, 1.3), 0.005, 0.005, 0.3, iron, Vector3.ZERO, 3)
		var cc: Color = [Color(0.35, 0.9, 0.9), Color(1.0, 0.7, 0.3), Color(0.8, 0.4, 0.95)][k % 3]
		_sph(booth, Vector3(hx, 2.88, 1.3), 0.06, _glow(cc, 1.2), 2.0, 4)
	booth.add_child(_label3d("SHOP", Vector3(0.0, 3.05, 1.35), 64, Color(1.0, 0.85, 0.5)))

func _collect_bounds(node: Node, xf: Transform3D, acc: Array) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var a := xf * (node as MeshInstance3D).mesh.get_aabb()
		acc.append(a)
	for c in node.get_children():
		var cx := xf
		if c is Node3D:
			cx = xf * (c as Node3D).transform
		_collect_bounds(c, cx, acc)

## The shopkeeper is the project's techno statue model, scaled to `shopkeeper_height`, hooded and masked, standing
## behind the counter (child of the booth, so booth_scale and booth_position move it too).
func _build_shopkeeper() -> void:
	_keeper = Node3D.new()
	_keeper.name = "Shopkeeper"
	_keeper.position = Vector3(0.0, 0.12, -0.6)
	get_node("ShopBooth").add_child(_keeper)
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
	var sc := shopkeeper_height / maxf(total.size.y, 0.01)
	model.scale = Vector3.ONE * sc
	var c := total.get_center() * sc
	model.position = Vector3(-c.x, -total.position.y * sc, -c.z)
	_keeper.rotation.y = deg_to_rad(shopkeeper_yaw_offset_deg) # faces +Z (toward the player) by default
	_dress_keeper(shopkeeper_height)
	var glow := OmniLight3D.new()
	glow.position = Vector3(0.0, shopkeeper_height * 0.8, 0.8)
	glow.light_color = Color(1.0, 0.62, 0.35)
	glow.light_energy = 0.8
	glow.omni_range = 3.5
	_keeper.add_child(glow)

## Patchwork cloak + hood over the statue, dark mask opening with two glowing eyes.
func _dress_keeper(h: float) -> void:
	var cloak_m := _mat(Color.WHITE, 0.95, 0.0)
	cloak_m.albedo_texture = _patch_tex([Color(0.35, 0.24, 0.15), Color(0.28, 0.2, 0.14), Color(0.3, 0.3, 0.3), Color(0.4, 0.3, 0.2)])
	var cloak := Node3D.new()
	cloak.name = "CloakAndHood"
	_keeper.add_child(cloak)
	# Cloak: wide at the shoulders, tapering to the hem.
	_cyl(cloak, Vector3(0, h * 0.46, -0.02), h * 0.14, h * 0.2, h * 0.52, cloak_m, Vector3.ZERO, 14)
	_sph(cloak, Vector3(0, h * 0.72, -0.02), h * 0.17, cloak_m, 0.55, 14)
	# Hood: rounded shell over the head with a hanging peak.
	_sph(cloak, Vector3(0, h * 0.84, -0.03), h * 0.125, cloak_m, 1.15, 14)
	_cyl(cloak, Vector3(0, h * 0.94, -0.08), 0.0, h * 0.07, h * 0.16, cloak_m, Vector3(-20, 0, 0), 10)
	# Mask: dark oval with two glowing eyes, set into the hood opening.
	var mask := _sph(cloak, Vector3(0, h * 0.84, h * 0.07), h * 0.085, _mat(Color(0.05, 0.04, 0.05), 0.4, 0.2), 1.1, 12)
	mask.scale = Vector3(1.0, 1.0, 0.55)
	for ex in [-0.07, 0.07]:
		_sph(cloak, Vector3(ex * h * 0.5, h * 0.855, h * 0.098), h * 0.016, _glow(Color(1.0, 0.9, 0.5), 5.0), 1.0, 8)
	# Pouch strap with brass trinkets across the chest.
	for k in range(4):
		_cyl(cloak, Vector3(-0.2 + k * 0.13, h * 0.6, h * 0.14), 0.02, 0.02, 0.03, _brass(), Vector3(90, 0, 0), 8)

# ---------------------------------------------------------------- grenade vending machine

## A little all-black snack-style vending machine (after the user's reference photo): lit glass bay with chrome spiral coils
## holding throwables, green LED, keypad and bill slot in the right column, black PUSH flap below.
func _build_grenade_machine() -> void:
	_grenade_machine = _build_vending_machine("GrenadeVendingMachine", grenade_machine_position, grenade_machine_yaw_deg, grenade_machine_scale, grenade_machine_title, ["frag", "dynamite", "molotov", "pipe"])

## The melee throwables machine: the same black machine body, coils holding knives / axes / spears.
func _build_melee_machine() -> void:
	_melee_machine = _build_vending_machine("MeleeVendingMachine", melee_machine_position, melee_machine_yaw_deg, melee_machine_scale, melee_machine_title, ["knife", "axe", "spear", "shuriken"])

func _build_vending_machine(node_name: String, pos: Vector3, yaw_deg: float, scl: float, title: String, props: Array) -> Node3D:
	var m := Node3D.new()
	m.name = node_name
	m.position = pos
	m.rotation_degrees.y = yaw_deg
	m.scale = Vector3.ONE * scl
	add_child(m)
	var w := 0.95
	var h := 1.9
	var d := 0.8
	var fz := d * 0.5
	var black := _mat(Color(0.045, 0.047, 0.052), 0.42, 0.35)
	var satin := _mat(Color(0.08, 0.082, 0.09), 0.35, 0.5)
	var chrome := _mat(Color(0.86, 0.87, 0.9), 0.16, 1.0)
	var steel := _mat(Color(0.55, 0.57, 0.6), 0.3, 0.9)
	# body and feet
	_box(m, Vector3(0.0, 0.06 + h * 0.5, 0.0), Vector3(w, h, d), black, true, true)
	for fx in [-w * 0.5 + 0.08, w * 0.5 - 0.08]:
		for fzz in [-d * 0.5 + 0.08, d * 0.5 - 0.08]:
			_box(m, Vector3(fx, 0.03, fzz), Vector3(0.07, 0.06, 0.07), black, false)
	_box(m, Vector3(0.0, 0.06 + h + 0.02, 0.0), Vector3(w + 0.02, 0.04, d + 0.02), satin, false)
	# glass bay (left part of the front)
	var bx0 := -w * 0.5 + 0.06
	var bx1 := w * 0.5 - 0.3
	var bw := bx1 - bx0
	var bcx := (bx0 + bx1) * 0.5
	var by0 := 0.66
	var by1 := 1.84
	var bcy := (by0 + by1) * 0.5
	_box(m, Vector3(bcx, bcy, fz + 0.004), Vector3(bw, by1 - by0, 0.008), _mat(Color(0.1, 0.105, 0.115), 0.6, 0.2), false)
	_box(m, Vector3(bcx, by1 - 0.03, fz + 0.06), Vector3(bw - 0.04, 0.02, 0.02), _glow(Color(0.9, 0.96, 1.0), 4.0), false)
	_light(m, Vector3(bcx, by1 - 0.12, fz + 0.18), Color(0.88, 0.94, 1.0), 0.55, 1.6)
	# side walls of the bay and the window frame
	for sx in [bx0 - 0.015, bx1 + 0.015]:
		_box(m, Vector3(sx, bcy, fz + 0.075), Vector3(0.03, by1 - by0 + 0.03, 0.15), black, false)
	_box(m, Vector3(bcx, by1 + 0.015, fz + 0.075), Vector3(bw + 0.06, 0.03, 0.15), black, false)
	_box(m, Vector3(bcx, by0 - 0.015, fz + 0.075), Vector3(bw + 0.06, 0.03, 0.15), black, false)
	# shelves with chrome coils and price tags
	var shelf_y := [by0 + 0.06, by0 + 0.62]
	var pi := 0
	for sy in shelf_y:
		_box(m, Vector3(bcx, sy, fz + 0.07), Vector3(bw, 0.015, 0.14), _mat(Color(0.2, 0.21, 0.23), 0.4, 0.7), false)
		_box(m, Vector3(bcx, sy - 0.02, fz + 0.141), Vector3(bw, 0.03, 0.004), _mat(Color(0.06, 0.06, 0.065), 0.5, 0.3), false)
		for k in 2:
			var cx := bx0 + bw * (0.25 + 0.5 * k)
			for ring in 6:
				var t := TorusMesh.new()
				t.inner_radius = 0.058
				t.outer_radius = 0.066
				t.rings = 16
				t.ring_segments = 6
				var tor := _mesh_node(m, t, Vector3(cx, sy + 0.075, fz + 0.015 + ring * 0.022), chrome, Vector3(90, 0, 0))
				tor.rotation_degrees.z = ring * 8.0
			_box(m, Vector3(cx, sy - 0.02, fz + 0.145), Vector3(0.07, 0.022, 0.004), _neon(Color(0.95, 0.95, 0.92)), false)
			_grenade_prop(m, str(props[pi % props.size()]), Vector3(cx, sy + 0.08, fz + 0.08))
			pi += 1
	# glass pane
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.75, 0.88, 1.0, 0.1)
	glass.roughness = 0.04
	glass.metallic = 0.3
	_box(m, Vector3(bcx, bcy, fz + 0.15), Vector3(bw, by1 - by0, 0.006), glass, false)
	var streak := _neon(Color(1, 1, 1, 0.12))
	streak.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var st := _box(m, Vector3(bcx - 0.1, bcy + 0.2, fz + 0.155), Vector3(0.05, 0.7, 0.002), streak, false)
	st.rotation_degrees.z = -22.0
	# right control column
	var px := w * 0.5 - 0.15
	_box(m, Vector3(px, 1.36, fz + 0.012), Vector3(0.2, 0.5, 0.024), _mat(Color(0.13, 0.135, 0.15), 0.3, 0.7), false)
	_box(m, Vector3(px, 1.56, fz + 0.026), Vector3(0.15, 0.04, 0.006), _glow(Color(0.25, 1.0, 0.4), 2.2), false)
	for r in 4:
		for c in 3:
			_box(m, Vector3(px - 0.055 + c * 0.038, 1.47 - r * 0.042, fz + 0.03), Vector3(0.026, 0.03, 0.014), steel, false)
	_box(m, Vector3(px, 1.24, fz + 0.03), Vector3(0.12, 0.08, 0.02), _mat(Color(0.03, 0.03, 0.035), 0.5, 0.3), false)
	_box(m, Vector3(px, 1.24, fz + 0.041), Vector3(0.08, 0.008, 0.002), _glow(Color(0.25, 1.0, 0.4), 1.5), false)
	_box(m, Vector3(px + 0.04, 0.98, fz + 0.012), Vector3(0.05, 0.08, 0.024), steel, false)
	_box(m, Vector3(px, 0.46, fz + 0.012), Vector3(0.09, 0.07, 0.024), _mat(Color(0.1, 0.1, 0.11), 0.4, 0.5), false)
	# black lower front with the PUSH flap
	_box(m, Vector3(bcx, 0.56, fz + 0.04), Vector3(bw + 0.04, 0.1, 0.08), satin, false)
	_box(m, Vector3(bcx, 0.38, fz + 0.012), Vector3(bw - 0.04, 0.2, 0.024), _mat(Color(0.12, 0.125, 0.14), 0.35, 0.5), false)
	var push := _label3d("PUSH", Vector3(bcx, 0.38, fz + 0.026), 40, Color(0.32, 0.33, 0.36))
	push.pixel_size = 0.0022
	push.outline_size = 2
	m.add_child(push)
	_box(m, Vector3(0.0, 0.2, fz + 0.006), Vector3(w - 0.06, 0.006, 0.012), _mat(Color(0.02, 0.02, 0.022), 0.6, 0.2), false)
	# header sign
	var sign := _label3d(title, Vector3(0.0, 0.06 + h + 0.2, fz - 0.05), 52, Color(0.35, 1.0, 0.5))
	sign.pixel_size = 0.004 if title.length() <= 10 else 0.0026 # a long title shrinks to stay over the machine
	m.add_child(sign)
	return m

## Small throwable props on the coils (decoration; the real stock is on the screen).
func _grenade_prop(parent: Node3D, kind: String, pos: Vector3) -> void:
	match kind:
		"frag":
			_sph(parent, pos + Vector3(0, 0.04, 0), 0.04, _mat(Color(0.22, 0.3, 0.16), 0.6, 0.3), 1.15, 10)
			_cyl(parent, pos + Vector3(0, 0.09, 0), 0.014, 0.016, 0.02, _mat(Color(0.5, 0.5, 0.52), 0.3, 0.9), Vector3.ZERO, 8)
			_box(parent, pos + Vector3(0.018, 0.07, 0.02), Vector3(0.01, 0.05, 0.012), _mat(Color(0.5, 0.5, 0.52), 0.3, 0.9), false)
		"dynamite":
			for k in 3:
				_cyl(parent, pos + Vector3(-0.022 + k * 0.022, 0.045, 0), 0.011, 0.011, 0.09, _mat(Color(0.75, 0.12, 0.08), 0.6, 0.0), Vector3.ZERO, 8)
			_cyl(parent, pos + Vector3(0, 0.045, 0), 0.036, 0.036, 0.012, _mat(Color(0.1, 0.1, 0.1), 0.6, 0.0), Vector3.ZERO, 10)
		"knife":
			_box(parent, pos + Vector3(0, 0.05, 0), Vector3(0.016, 0.1, 0.004), _mat(Color(0.78, 0.8, 0.84), 0.2, 1.0), false)
			_box(parent, pos + Vector3(0, 0.0, 0), Vector3(0.012, 0.045, 0.012), _mat(Color(0.12, 0.1, 0.09), 0.7, 0.1), false)
		"axe":
			_box(parent, pos + Vector3(0, 0.05, 0), Vector3(0.012, 0.1, 0.012), _wood(Color(0.4, 0.26, 0.14), 3, 0.7), false)
			_box(parent, pos + Vector3(0.028, 0.085, 0), Vector3(0.05, 0.04, 0.008), _mat(Color(0.7, 0.72, 0.76), 0.25, 1.0), false)
		"spear":
			_box(parent, pos + Vector3(0, 0.06, 0), Vector3(0.008, 0.12, 0.008), _wood(Color(0.45, 0.3, 0.16), 3, 0.7), false)
			_box(parent, pos + Vector3(0, 0.13, 0), Vector3(0.022, 0.04, 0.006), _mat(Color(0.78, 0.8, 0.84), 0.2, 1.0), false)
		"shuriken":
			for k in 2:
				var st := _box(parent, pos + Vector3(0, 0.04, 0), Vector3(0.07, 0.014, 0.005), _mat(Color(0.7, 0.72, 0.76), 0.25, 1.0), false)
				st.rotation_degrees.z = 45.0 + k * 90.0
		"molotov":
			_cyl(parent, pos + Vector3(0, 0.035, 0), 0.026, 0.028, 0.07, _glow(Color(1.0, 0.55, 0.15), 0.6), Vector3.ZERO, 10)
			_cyl(parent, pos + Vector3(0, 0.085, 0), 0.01, 0.014, 0.035, _mat(Color(0.3, 0.45, 0.3, 1.0), 0.2, 0.0), Vector3.ZERO, 8)
			_cyl(parent, pos + Vector3(0, 0.11, 0), 0.008, 0.008, 0.02, _mat(Color(0.85, 0.8, 0.7), 0.9, 0.0), Vector3.ZERO, 6)
		_:
			_cyl(parent, pos + Vector3(0, 0.035, 0), 0.022, 0.022, 0.08, _mat(Color(0.45, 0.46, 0.48), 0.35, 0.9), Vector3(0, 0, 90), 10)
			for ex in [-0.042, 0.042]:
				_cyl(parent, pos + Vector3(ex, 0.035, 0), 0.026, 0.026, 0.014, _mat(Color(0.3, 0.31, 0.33), 0.35, 0.9), Vector3(0, 0, 90), 10)

# ---------------------------------------------------------------- ammo crate

## A generic olive-drab ammo crate on the counter: ribbed steel body, darker lid with a carry handle, latches, stencilled
## markings, and a few loose cartridges beside it.
func _build_ammo_crate() -> void:
	var c := Node3D.new()
	c.name = "AmmoCrate"
	c.position = ammo_crate_offset
	c.rotation_degrees.y = ammo_crate_yaw_deg
	get_node("ShopBooth").add_child(c)
	_ammo_crate = c
	var olive := _mat(Color(0.27, 0.31, 0.17), 0.62, 0.35)
	var olive_dark := _mat(Color(0.19, 0.22, 0.12), 0.6, 0.4)
	var steel := _mat(Color(0.5, 0.5, 0.48), 0.35, 0.9)
	var w := 0.42
	var h := 0.22
	var d := 0.24
	_box(c, Vector3(0, h * 0.5, 0), Vector3(w, h, d), olive, false, true)
	for k in 3: # pressed ribs on the front and back
		var rx := -w * 0.3 + k * w * 0.3
		for sz in [-1.0, 1.0]:
			_box(c, Vector3(rx, h * 0.45, sz * (d * 0.5 + 0.004)), Vector3(0.05, h * 0.62, 0.008), olive_dark, false)
	_box(c, Vector3(0, h + 0.022, 0), Vector3(w + 0.02, 0.044, d + 0.02), olive_dark, false, true)
	_box(c, Vector3(0, h - 0.004, 0), Vector3(w + 0.012, 0.012, d + 0.012), _mat(Color(0.08, 0.08, 0.07), 0.8, 0.0), false)
	# carry handle on the lid
	for hx in [-0.07, 0.07]:
		_box(c, Vector3(hx, h + 0.06, 0), Vector3(0.016, 0.03, 0.03), steel, false)
	_box(c, Vector3(0, h + 0.078, 0), Vector3(0.16, 0.014, 0.03), steel, false)
	# latches on the ends
	for sx in [-1.0, 1.0]:
		_box(c, Vector3(sx * (w * 0.5 + 0.008), h - 0.03, 0), Vector3(0.016, 0.07, 0.07), steel, false)
		_box(c, Vector3(sx * (w * 0.5 + 0.017), h - 0.05, 0), Vector3(0.008, 0.03, 0.05), _mat(Color(0.35, 0.35, 0.33), 0.4, 0.9), false)
	# stencilled markings on the front
	var mark := _label3d("AMMO", Vector3(0, h * 0.58, d * 0.5 + 0.01), 48, Color(0.95, 0.82, 0.3))
	mark.pixel_size = 0.0019
	mark.outline_size = 0
	mark.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	c.add_child(mark)
	var lot := _label3d("CAL .50  //  1 x 200", Vector3(0, h * 0.26, d * 0.5 + 0.01), 30, Color(0.9, 0.86, 0.7))
	lot.pixel_size = 0.0011
	lot.outline_size = 0
	lot.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	c.add_child(lot)
	# loose cartridges beside the crate
	var brass := _brass()
	var tip := _mat(Color(0.65, 0.42, 0.25), 0.35, 0.85)
	for k in 3:
		var bp := Vector3(-w * 0.5 - 0.06 - k * 0.03, 0.012, 0.06 - k * 0.045)
		var shell := _cyl(c, bp, 0.011, 0.011, 0.055, brass, Vector3(0, 20.0 * k, 90), 8)
		shell.rotation_degrees = Vector3(0, 30.0 * k, 90)
		var t := _cyl(c, bp + Vector3(0.0, 0.0, 0.0), 0.0, 0.011, 0.022, tip, Vector3.ZERO, 8)
		t.transform = shell.transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.038, 0))

## Point in front of the counter where Space Nomad stands to use the crate (world space, y ignored).
func _ammo_crate_stand() -> Vector3:
	if _ammo_crate == null:
		return Vector3(INF, INF, INF)
	var booth := get_node("ShopBooth") as Node3D
	return booth.global_transform * Vector3(ammo_crate_offset.x, 0.0, 1.1)

func _grenade_front() -> Vector3:
	if _grenade_machine == null:
		return Vector3(INF, INF, INF)
	return _grenade_machine.global_transform * Vector3(0.0, 0.0, 0.4 + 0.5)

func _melee_front() -> Vector3:
	if _melee_machine == null:
		return Vector3(INF, INF, INF)
	return _melee_machine.global_transform * Vector3(0.0, 0.0, 0.4 + 0.5)

func _build_exit() -> void:
	var ex := Node3D.new()
	ex.name = "ExitPortal"
	ex.position = Vector3(0.0, 0.0, EXIT_Z)
	add_child(ex)
	var neon := _neon(Color(0.32, 1.85, 2.25))
	_box(ex, Vector3(-1.4, 1.9, 0.0), Vector3(0.2, 3.8, 0.2), neon, false)
	_box(ex, Vector3(1.4, 1.9, 0.0), Vector3(0.2, 3.8, 0.2), neon, false)
	_box(ex, Vector3(0.0, 3.8, 0.0), Vector3(3.0, 0.2, 0.2), neon, false)
	var field := _neon(Color(0.2, 1.1, 1.4))
	(field as StandardMaterial3D).albedo_color.a = 0.35
	(field as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_box(ex, Vector3(0.0, 1.9, 0.0), Vector3(2.6, 3.6, 0.05), field, false)
	ex.add_child(_label3d("EXIT", Vector3(0.0, 4.4, 0.0), 64, Color(0.55, 1.0, 1.0)))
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
	hud.name = "ShopCarHUD"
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
	hud.add_child(prompt_label)

# ---------------------------------------------------------------- interaction

func _process(delta: float) -> void:
	_t += delta
	if _keeper != null:
		_keeper.position.y = 0.12 + sin(_t * 1.4) * 0.015
	for i in range(_flames.size()):
		(_flames[i] as Node3D).scale = Vector3.ONE * (1.0 + 0.18 * sin(_t * 9.0 + i * 2.1))
	if player == null or is_exiting:
		return
	var md := player.global_position.distance_to(booth_position + Vector3(0.0, 0.0, 0.6 * booth_scale))
	var gd := Vector2(player.global_position.x - _grenade_front().x, player.global_position.z - _grenade_front().z).length() if _grenade_machine != null else INF
	var mmd := Vector2(player.global_position.x - _melee_front().x, player.global_position.z - _melee_front().z).length() if _melee_machine != null else INF
	var cs := _ammo_crate_stand()
	var cd := Vector2(player.global_position.x - cs.x, player.global_position.z - cs.z).length() if _ammo_crate != null else INF
	# the nearest thing in range wins (the crate measures from the counter edge in front of it, the merchant from the counter centre)
	_prompt_target = ""
	var best := INF
	if md <= merchant_interact_range and md < best:
		best = md
		_prompt_target = "merchant"
	if gd <= grenade_machine_interact_range and gd < best:
		best = gd
		_prompt_target = "grenade"
	if mmd <= melee_machine_interact_range and mmd < best:
		best = mmd
		_prompt_target = "melee"
	if cd <= ammo_crate_interact_range and cd < best:
		best = cd
		_prompt_target = "ammo"
	var free := _shop == null and bool(player.get("controls_enabled")) and not bool(player.get("inventory_open"))
	prompt_label.visible = _prompt_target != "" and free
	if _prompt_target != _last_prompt_target:
		_last_prompt_target = _prompt_target
		match _prompt_target:
			"grenade": prompt_label.text = "%s // PRESS E TO BUY" % grenade_machine_title
			"melee": prompt_label.text = "%s // PRESS E TO BUY" % melee_machine_title
			"ammo": prompt_label.text = "AMMO CRATE // PRESS E TO REFILL"
			_: prompt_label.text = "SHOPKEEPER // PRESS E TO SHOP"
	if exit_trigger != null and exit_trigger.overlaps_body(player):
		_leave()

func _unhandled_input(event: InputEvent) -> void:
	if prompt_label != null and prompt_label.visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		get_viewport().set_input_as_handled()
		_open_shop()

func _open_shop() -> void:
	var mgr := get_node_or_null("/root/ShopManager")
	if mgr == null or _shop != null:
		return
	if _prompt_target == "ammo":
		_shop = AmmoMenu.new()
		_shop.name = "AmmoCrateMenu"
	elif _prompt_target == "grenade":
		_shop = VendingMenu.new()
		_shop.name = "GrenadeVendingMenu"
		_shop.set("machine", "grenade")
		_shop.set("max_rarity", grenade_machine_max_rarity)
		_shop.set("title_text", grenade_machine_title)
	elif _prompt_target == "melee":
		_shop = VendingMenu.new()
		_shop.name = "MeleeVendingMenu"
		_shop.set("machine", "melee")
		_shop.set("max_rarity", melee_machine_max_rarity)
		_shop.set("title_text", melee_machine_title)
	else:
		_shop = ShopMenu.new()
		_shop.name = "ShopMenu"
	_shop.set("manager", mgr)
	add_child(_shop)
	_shop.connect("closed", func() -> void:
		_shop.queue_free()
		_shop = null)
	_shop.call("open", player)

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
