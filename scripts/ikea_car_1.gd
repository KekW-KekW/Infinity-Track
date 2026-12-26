extends "res://scripts/car_base.gd"
## IKEA / Showroom Car (ikea_car_1). Element: Earth. Built in code at load after the two reference pictures in references/
## (the wide showroom-and-warehouse view and the top-down floorplan):
##   - a high-bay warehouse hall (ikea_warehouse.gd): block-and-panel walls, steel roof trusses, frosted skylights with snow and
##     icicles, high-bay lamps, ducts, towering pallet racks of cardboard flat-packs down both long walls, yellow hanging aisle
##     signs, turnstiles at the entry end, checkout counters and a green-lit EXIT doorway at the far end, white path borders and
##     arrows winding over polished concrete
##   - staged showroom vignettes on wood platforms (this script): living room, bedroom, dining island, kitchen, study and a lounge
##     island, with half and full display walls, framed art, price placards and info kiosks, plus self-serve pallet stacks
##   - Murderous Mannequins (enemy_ikea_mannequin, mannequin_enemy.gd) posed among the furniture: frozen while Space Nomad looks at
##     them, sprinting at 3x speed round the displays (walkable grid: ikea_nav.gd) the moment he looks away
## Clear every mannequin to unlock EXIT. Materials: ikea_showroom_materials.gd. Furniture models: res://assets/furniture/
## (Quaternius "Furniture Pack - March 2019", CC0); lamps, plants, rugs, kitchen units, TVs, boxes are code-built.
## Tune from the Inspector, group "IKEA Car".

const MannequinScript := preload("res://scripts/mannequin_enemy.gd")
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const Mats := preload("res://scripts/ikea_showroom_materials.gd")
const Warehouse := preload("res://scripts/ikea_warehouse.gd")
const IkeaNav := preload("res://scripts/ikea_nav.gd")
const FURNITURE_DIR := "res://assets/furniture/"

## Mannequin spots, hall metres at ikea_car_scale 1: [x, z, facing yaw, pose, arm pose index]. `mannequin_count` of them are used,
## in this order.
const SPOTS := [
	[-9.74, -1.55, PI * 0.5, "sit", 0],      # living room sofa
	[7.5, 0.5, -PI * 0.5, "stand", 0],       # beside the bed
	[-8.65, -34.2, PI * 0.5, "stand", 1],    # kitchen, behind the island
	[0.45, -56.05, 0.0, "sit", 0],           # lounge sofa
	[9.5, -36.0, PI * 0.5, "reach", 0],      # study, reaching for the bookcase
	[7.0, -12.6, PI, "stride", 0],           # mid-stride in the aisle by the dining island
	[-9.25, -18.0, -PI * 0.5, "reach", 0],   # at the self-serve pallets
	[-7.4, -64.2, 0.0, "stand", 3],          # behind the checkout
	[8.0, -50.6, 0.3, "stride", 0],          # mid-stride beside the lounge
	[-9.2, -50.2, -PI * 0.5, "reach", 0],    # at the pallets across from it
]
const PRODUCT_NAMES := ["KLONK", "SNORLA", "BARDO", "FJALLA", "TRUMBO", "HOLMA", "VASKA", "GRUNDA", "PLYMA", "ESKO"]

@export_group("IKEA Car")
## Size of the whole showroom hall (walls, racks, furniture, layout). The player and the mannequins keep their own size.
@export_range(0.8, 1.5, 0.01) var ikea_car_scale: float = 1.0
@export_range(1, 10) var mannequin_count: int = 8
## Mannequins wake up when you come closer than this (metres); awake ones run at you whenever you are not looking at them.
@export var mannequin_aggro_range: float = 14.0
## Mannequin walking speed (m/s) before the unseen multiplier.
@export var mannequin_base_speed: float = 5.2
## An unseen mannequin sprints at mannequin_base_speed x this.
@export_range(0.5, 6.0, 0.1) var mannequin_unseen_speed_multiplier: float = 3.0
## Full width (degrees) of the camera cone that counts as looking at a mannequin. 110 covers a 16:9 screen corner to corner.
@export_range(10.0, 180.0, 1.0) var mannequin_fov_angle: float = 110.0
## Health of each mannequin (one Laser Light Blade slash = blade_damage 1.0, x1.5 with a Fire blade).
@export var mannequin_hp: float = 3.0
## Damage of one mannequin strike.
@export var mannequin_damage: float = 14.0
## Data Chips each defeated mannequin bursts into (random, inclusive).
@export_range(0, 20) var ikea_chip_reward_min: int = 1
@export_range(0, 20) var ikea_chip_reward_max: int = 3
## Seconds between a mannequin's swings.
@export var mannequin_attack_cooldown: float = 1.1
## Uniform size of every mannequin (1.0 = 1.8 m tall).
@export var mannequin_scale: float = 1.35
## Element of this car and its mannequins (Fire / Water / Earth). Earth: takes 1.5x from Fire, deals 1.5x to Water.
@export_enum("Fire", "Water", "Earth") var ikea_car_element: String = "Earth"

var mats: Mats
var wh: Warehouse
var nav: IkeaNav
var hall: Node3D
var _rng := RandomNumberGenerator.new()
var _furniture: Dictionary = {} # model name -> [PackedScene, AABB]
var _placards: int = 0

@export_group("Graphics Pass")
## Master switch and quality tier (0 off, 1 low, 2 medium, 3 high) for the whole Graphics Pass on this car (graphics_kit.gd).
@export var graphics_pass_enabled: bool = true
@export_range(0, 3) var graphics_quality_tier: int = 2
@export_range(0.0, 1.0, 0.01) var color_grade_strength: float = 0.7
@export_range(0.0, 1.5, 0.05) var god_ray_strength: float = 0.6
@export_range(0.0, 2.0, 0.05) var foliage_density: float = 1.0
@export_range(0.0, 2.0, 0.05) var procedural_detail_density: float = 1.0
@export_range(0.0, 2.0, 0.05) var ambient_particle_amount: float = 1.0
@export_range(0.0, 3.0, 0.05) var volumetric_fog_scale: float = 1.0
## Strength of the procedural surface bump / colour variation on plastered walls, steel and concrete (kept gentle so the showroom stays clean).
@export_range(0.0, 2.0, 0.05) var normal_bump_strength: float = 0.3
@export_range(0.0, 1.0, 0.01) var albedo_variation_strength: float = 0.1
@export_range(0.0, 1.0, 0.01) var enemy_rim_strength: float = 0.5
@export_range(0.0, 1.0, 0.01) var enemy_sss_strength: float = 0.3
@export_range(0.5, 3.0, 0.05) var enemy_emissive_scale: float = 1.3
@export_range(0.0, 1.0, 0.01) var enemy_particle_amount: float = 0.5
@export_range(0.0, 1.5, 0.05) var bloom_cap_on_telegraphs: float = 0.4

func _init() -> void:
	car_element = ikea_car_element
	car_display_name = "ENTERING: IKEA CAR"

func _init_theme() -> void:
	car_element = ikea_car_element
	car_title = "SHOWROOM"
	accent = Color(0.35, 1.5, 0.6)
	hit_text_color = Color(1.0, 0.8, 0.4)

func _start_prompt() -> String:
	return "MANNEQUINS RUSH YOU WHEN YOU LOOK AWAY // KEEP WATCHING AND CUT THEM DOWN"

func _counter_text() -> String:
	return "EXIT LOCKED // MANNEQUINS LEFT %d" % _mobs_left()

# ---------------------------------------------------------------- low-poly primitives

## Same as the base helper, but with segment counts sized to the part: the base meshes default to
## 64 sides, and this car places hundreds of rods, legs, lamps and pots.
func _add_cyl(parent: Node, pos: Vector3, radius: float, height: float, mat: Material, solid: bool, top_radius: float = -1.0) -> Node3D:
	var holder: Node3D = super(parent, pos, radius, height, mat, solid, top_radius)
	var r := maxf(radius, top_radius)
	for c in holder.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh is CylinderMesh:
			var cm := (c as MeshInstance3D).mesh as CylinderMesh
			cm.radial_segments = 6 if r < 0.05 else (10 if r < 0.2 else (16 if r < 0.6 else 24))
			cm.rings = 0
	return holder

func _add_sphere(parent: Node, pos: Vector3, radius: float, mat: Material, squash: float = 1.0) -> MeshInstance3D:
	var mi: MeshInstance3D = super(parent, pos, radius, mat, squash)
	var sm := mi.mesh as SphereMesh
	if sm:
		sm.radial_segments = 10 if radius < 0.2 else 16
		sm.rings = 5 if radius < 0.2 else 8
	return mi

## Store signage, placards, price tags and lane numbers use the plain sign font (JetBrains Mono, as the
## hub entrance sign does) instead of the frosty one. The room-entry banner is a 2D label and keeps the project font.
const SIGN_FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf"
var _sign_font: Font

func _add_label3d(parent: Node, text: String, pos: Vector3, col: Color, size: int, pixel: float) -> Label3D:
	var l: Label3D = super(parent, text, pos, col, size, pixel)
	if _sign_font == null and ResourceLoader.exists(SIGN_FONT_PATH):
		_sign_font = load(SIGN_FONT_PATH) as Font
	if _sign_font != null:
		l.font = _sign_font
	return l

# ---------------------------------------------------------------- environment

## Overcast daylight through the skylights plus warm high-bay lamps; a cool haze in the roof space.
func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.3, 0.32, 0.35)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.64, 0.68, 0.74)
	env.ambient_light_energy = 0.5
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.5
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.66, 0.72)
	env.fog_density = 0.007
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.15
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-64.0, 22.0, 0.0)
	key.light_color = Color(0.84, 0.89, 1.0)
	key.light_energy = 0.6
	key.shadow_enabled = true
	key.shadow_blur = 1.6
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key.directional_shadow_max_distance = 40.0
	add_child(key)

# ---------------------------------------------------------------- world

func _build_world() -> void:
	_rng.seed = 20261213
	mats = Mats.new()
	hall = Node3D.new()
	hall.name = "Showroom"
	hall.scale = Vector3.ONE * ikea_car_scale
	world_root.add_child(hall)
	wh = Warehouse.new()
	wh.build(self, mats, hall)
	_living_room()
	_bedroom()
	_dining_island()
	_kitchen()
	_study()
	_lounge_island()
	_self_serve()
	_columns()
	wh.finish()
	for zc in [2.0, -26.0, -54.0]:
		var probe := ReflectionProbe.new()
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.box_projection = true
		probe.interior = true
		probe.size = Vector3(Warehouse.HW * 2.0, Warehouse.ROOF_Y, 30.0)
		probe.position = Vector3(0.0, Warehouse.ROOF_Y * 0.5, float(zc))
		probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		hall.add_child(probe)

## The EXIT gate (car_base) moved into the green-lit doorway in the far wall.
func _build_exit() -> void:
	super._build_exit()
	var pz := (Warehouse.Z_S + 0.9) * ikea_car_scale
	var portal := get_node_or_null("ExitPortal") as Node3D
	if portal != null:
		portal.position.z = pz
	if exit_trigger != null:
		exit_trigger.position.z = pz
	if exit_blocker != null:
		exit_blocker.position.z = pz + 1.2

func _hidden_chest_pos() -> Vector3:
	return Vector3(10.2, 0.0, 12.0) * ikea_car_scale

func _spawn_hidden_chest() -> void:
	var s := ikea_car_scale
	var hx := (Warehouse.RACK_FRONT - 0.8) * s
	HiddenChest.spawn(self, _hidden_chest_pos(), -PI * 0.5, Rect2(-hx, -58.0 * s, hx * 2.0, 66.0 * s))

func _enemy_bounds() -> Rect2:
	var s := ikea_car_scale
	var hx := (Warehouse.RACK_FRONT - 0.35) * s
	return Rect2(-hx, (Warehouse.Z_S + 1.2) * s, hx * 2.0, (Warehouse.TURNSTILE_Z - 0.8 - Warehouse.Z_S - 1.2) * s)

# ---------------------------------------------------------------- placement helpers

## Holder on the showroom floor at (x, z) whose front (+Z) faces `yaw`.
func _place(x: float, z: float, yaw: float = 0.0) -> Node3D:
	var h := Node3D.new()
	h.position = Vector3(x, 0.0, z)
	h.rotation.y = yaw
	hall.add_child(h)
	return h

## Wood display platform with yellow tape round it.
func _platform(x0: float, z0: float, x1: float, z1: float) -> void:
	var c := Vector3((x0 + x1) * 0.5, 0.012, (z0 + z1) * 0.5)
	var size := Vector3(absf(x1 - x0), 0.024, absf(z1 - z0))
	_add_box(hall, c, size, mats.oak_floor, false)
	_add_box(hall, c + Vector3(0.0, -0.004, 0.0), size + Vector3(0.08, 0.0, 0.08), mats.steel_dark, false)
	wh.tape_rect(c.x, c.z, size.x + 0.3, size.z + 0.3)

## Display wall from a to b (x, z): plaster both sides, walnut skirting, birch cap. Solid.
func _wall(a: Vector2, b: Vector2, h: float, mat: Material = null) -> Node3D:
	var d := b - a
	var holder := Node3D.new()
	holder.position = Vector3((a.x + b.x) * 0.5, 0.0, (a.y + b.y) * 0.5)
	holder.rotation.y = atan2(-d.y, d.x)
	hall.add_child(holder)
	var wl := d.length()
	_add_box(holder, Vector3(0.0, h * 0.5, 0.0), Vector3(wl, h, 0.12), mat if mat != null else mats.plaster, true)
	_add_box(holder, Vector3(0.0, 0.06, 0.0), Vector3(wl + 0.01, 0.12, 0.15), mats.walnut, false)
	_add_box(holder, Vector3(0.0, h + 0.015, 0.0), Vector3(wl + 0.04, 0.03, 0.17), mats.birch, false)
	if h > 2.0:
		for e in [-0.5, 0.5]:
			_add_box(holder, Vector3(float(e) * wl, h * 0.5, 0.0), Vector3(0.05, h, 0.16), mats.white_trim, false)
	return holder

## Holder on a wall's face: `side` +1 = the wall's local +Z face, -1 = the other; t = 0..1 along the wall; y = height.
func _on_wall(wall: Node3D, wl: float, t: float, side: float, y: float) -> Node3D:
	var h := Node3D.new()
	h.position = Vector3((t - 0.5) * wl, y, side * 0.07)
	h.rotation.y = 0.0 if side > 0.0 else PI
	wall.add_child(h)
	return h

## Framed print: walnut or white frame, off-white mat, two-tone abstract art.
func _frame(parent: Node3D, pos: Vector3, w: float, h: float, c1: Color, c2: Color, dark: bool = false) -> void:
	_add_box(parent, pos, Vector3(w + 0.08, h + 0.08, 0.035), mats.walnut if dark else mats.white_trim, false)
	_add_box(parent, pos + Vector3(0.0, 0.0, 0.012), Vector3(w, h, 0.03), mats.placard_paper, false)
	_add_box(parent, pos + Vector3(0.0, h * 0.1, 0.03), Vector3(w * 0.62, h * 0.48, 0.006), mats.std(c1, 0.9), false)
	_add_box(parent, pos + Vector3(w * 0.1, -h * 0.22, 0.033), Vector3(w * 0.4, h * 0.18, 0.006), mats.std(c2, 0.9), false)

## Wall price placard: white card, yellow band, red price flash, product name.
func _placard(parent: Node3D, pos: Vector3) -> void:
	var name_i := _placards % PRODUCT_NAMES.size()
	_placards += 1
	_add_box(parent, pos, Vector3(0.36, 0.5, 0.012), mats.placard_paper, false)
	_add_box(parent, pos + Vector3(0.0, -0.17, 0.007), Vector3(0.36, 0.1, 0.004), mats.tag_yellow, false)
	_add_box(parent, pos + Vector3(0.1, -0.05, 0.008), Vector3(0.12, 0.08, 0.004), mats.tag_red, false)
	for k in 3:
		_add_box(parent, pos + Vector3(-0.03, 0.07 - k * 0.035, 0.008), Vector3(0.26 - k * 0.04, 0.012, 0.003), mats.sign_black, false)
	var l := _add_label3d(parent, PRODUCT_NAMES[name_i], pos + Vector3(0.0, 0.16, 0.009), Color(0.05, 0.05, 0.05), 48, 0.0028)
	l.outline_size = 0
	l.double_sided = false
	var p := _add_label3d(parent, "%d.-" % [49 + 50 * _rng.randi_range(0, 11)], pos + Vector3(0.1, -0.05, 0.011), Color(1, 1, 1), 40, 0.0024)
	p.outline_size = 0
	p.double_sided = false

## Free-standing info kiosk: weighted base, post, tilted placard.
func _kiosk(x: float, z: float, yaw: float) -> void:
	var h := _place(x, z, yaw)
	_add_cyl(h, Vector3(0.0, 0.02, 0.0), 0.22, 0.04, mats.steel_dark, false)
	_add_cyl(h, Vector3(0.0, 0.55, 0.0), 0.025, 1.0, mats.chrome, true)
	var head := Node3D.new()
	head.position = Vector3(0.0, 1.1, 0.0)
	head.rotation.x = -0.45
	h.add_child(head)
	_add_box(head, Vector3.ZERO, Vector3(0.42, 0.56, 0.03), mats.steel_dark, false)
	_placard(head, Vector3(0.0, 0.0, 0.02))

## Chrome stanchions with a sagging blue rope between them, from a to b.
func _stanchions(a: Vector2, b: Vector2) -> void:
	var n := maxi(int(a.distance_to(b) / 2.2), 1)
	var prev := Vector3.ZERO
	for i in n + 1:
		var p2 := a.lerp(b, float(i) / float(n))
		var p := Vector3(p2.x, 0.0, p2.y)
		_add_cyl(hall, p + Vector3(0.0, 0.015, 0.0), 0.16, 0.03, mats.steel_dark, false)
		_add_cyl(hall, p + Vector3(0.0, 0.48, 0.0), 0.028, 0.95, mats.chrome, true)
		_add_sphere(hall, p + Vector3(0.0, 0.97, 0.0), 0.04, mats.chrome)
		if i > 0:
			var mid := (prev + p) * 0.5 + Vector3(0.0, 0.78, 0.0)
			wh.rod(hall, prev + Vector3(0.0, 0.9, 0.0), mid, 0.018, mats.rope_blue)
			wh.rod(hall, mid, p + Vector3(0.0, 0.9, 0.0), 0.018, mats.rope_blue)
		prev = p

func _pod_light(x: float, z: float, energy: float = 1.0) -> void:
	var l := _add_light(hall, Vector3(x, 2.7, z), Color(1.0, 0.84, 0.62), energy, 7.5)
	l.shadow_enabled = false

## Dome pendant hanging on a long cable from the roof truss chord.
func _pendant(x: float, y: float, z: float, r: float = 0.22) -> void:
	_add_cyl(hall, Vector3(x, (Warehouse.CHORD_Y + y) * 0.5, z), 0.006, Warehouse.CHORD_Y - y, mats.steel_dark, false)
	_add_cyl(hall, Vector3(x, y, z), r, r * 0.8, mats.std(Color(0.08, 0.08, 0.09), 0.35, 0.4), false, 0.05)
	_add_sphere(hall, Vector3(x, y - r * 0.35, z), r * 0.4, mats.bulb)

# ---------------------------------------------------------------- furniture

## Puts a furniture-pack model in `h`: uniform `sc`ale, footprint centred on `pos`, feet on the floor, front +Z turned by `yaw`.
## `solid_h` = height of its box collider in metres (0 = none). `fabric` recolours the upholstery of the sofas.
func _model(h: Node3D, model: String, sc: float, solid_h: float, pos := Vector3.ZERO, yaw: float = 0.0, fabric: Material = null) -> Node3D:
	if not _furniture.has(model):
		var ps := load(FURNITURE_DIR + model + ".fbx") as PackedScene
		if ps == null:
			push_warning("Furniture model missing: " + model)
			return null
		_furniture[model] = [ps, AABB()]
	var entry: Array = _furniture[model]
	var inst := (entry[0] as PackedScene).instantiate() as Node3D
	var meshes := inst.find_children("*", "MeshInstance3D", true, false)
	var bb: AABB = entry[1]
	if not bb.has_volume():
		for mi: MeshInstance3D in meshes:
			var xf := Transform3D.IDENTITY
			var n: Node = mi
			while n != null:
				if n is Node3D:
					xf = (n as Node3D).transform * xf
				n = n.get_parent()
			var part := xf * mi.get_aabb()
			bb = part if not bb.has_volume() else bb.merge(part)
		entry[1] = bb
	if fabric != null:
		for mi: MeshInstance3D in meshes:
			for i in mi.mesh.get_surface_count():
				if mi.mesh.surface_get_material(i).resource_name == "Sofa":
					mi.set_surface_override_material(i, fabric)
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	h.add_child(holder)
	var c := bb.get_center()
	inst.scale *= sc
	inst.position = (inst.position - Vector3(c.x, bb.position.y, c.z)) * sc
	holder.add_child(inst)
	if solid_h > 0.0:
		_block(holder, Vector3(0.0, solid_h * 0.5, 0.0), Vector3(bb.size.x * sc, solid_h, bb.size.z * sc))
	return holder

## Invisible box collider.
func _block(h: Node3D, pos: Vector3, size: Vector3) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	sb.position = pos
	sb.add_child(cs)
	h.add_child(sb)

func _rug(h: Node3D, w: float, d: float, c1: Color, c2: Color) -> void:
	_add_box(h, Vector3(0.0, 0.03, 0.0), Vector3(w, 0.012, d), mats.cloth(c1), false)
	_add_box(h, Vector3(0.0, 0.038, 0.0), Vector3(w - 0.4, 0.006, d - 0.4), mats.cloth(c2), false)
	_add_box(h, Vector3(0.0, 0.043, 0.0), Vector3(w - 0.9, 0.006, d - 0.9), mats.cloth(c1.lightened(0.12)), false)

func _sofa(h: Node3D, model: String, fabric: Material) -> void:
	if model != "Sofa3":
		_model(h, model, 0.65, 0.5, Vector3.ZERO, 0.0, fabric)
		return
	# L-shaped: seat along the wall + the chaise on its +X end.
	_model(h, model, 0.65, 0.0, Vector3(0.0, 0.0, 0.45), 0.0, fabric)
	_block(h, Vector3(0.0, 0.25, 0.0), Vector3(2.6, 0.5, 1.0))
	_block(h, Vector3(0.87, 0.25, 0.85), Vector3(0.86, 0.5, 0.95))

func _cushions(h: Node3D, n: int, width: float, cols: Array) -> void:
	for i in n:
		var x := -width * 0.5 + (i + 0.5) * width / n
		var c := _add_box(h, Vector3(x, 0.62, -0.18), Vector3(0.42, 0.38, 0.12), mats.cloth(cols[i % cols.size()]), false)
		c.rotation = Vector3(-0.25, _rng.randf_range(-0.2, 0.2), _rng.randf_range(-0.12, 0.12))

func _armchair(h: Node3D, fabric: Material) -> void:
	_model(h, "Sofa_individual", 0.68, 0.5, Vector3.ZERO, 0.0, fabric)

func _coffee_table(h: Node3D) -> void:
	_model(h, "Table2", 0.52, 0.43, Vector3.ZERO, PI * 0.5)
	for i in 3:
		_add_box(h, Vector3(-0.3, 0.45 + i * 0.03, 0.05), Vector3(0.3 - i * 0.03, 0.03, 0.22), mats.std([Color(0.8, 0.3, 0.25), Color(0.3, 0.5, 0.65), Color(0.9, 0.8, 0.4)][i], 0.8), false)
	_add_cyl(h, Vector3(0.3, 0.52, 0.0), 0.07, 0.18, mats.std(Color(0.9, 0.9, 0.85), 0.3), false)
	_add_sphere(h, Vector3(0.3, 0.68, 0.0), 0.11, mats.std(Color(0.3, 0.6, 0.3), 0.9), 0.9)

func _bookcase(h: Node3D, ht: float, books: bool = true) -> void:
	_model(h, "Bookcase_Books" if books else "Bookcase", ht / 3.37, ht, Vector3(0.0, 0.0, 0.1))

func _floor_lamp(h: Node3D, scale_y: float = 1.0) -> void:
	_add_cyl(h, Vector3(0.0, 0.02, 0.0), 0.17, 0.04, mats.steel_dark, false)
	_add_cyl(h, Vector3(0.0, 0.85 * scale_y, 0.0), 0.02, 1.7 * scale_y, mats.steel_dark, false)
	_add_cyl(h, Vector3(0.0, 1.75 * scale_y, 0.0), 0.3, 0.34, mats.glow(Color(1.7, 1.45, 0.95), Color(1, 0.95, 0.82), 0.9), false, 0.19)
	var l := _add_light(h, Vector3(0.0, 1.8 * scale_y, 0.0), Color(1.0, 0.88, 0.66), 0.6, 4.0)
	l.shadow_enabled = false

func _plant(h: Node3D, sc: float = 1.0) -> void:
	_add_cyl(h, Vector3(0.0, 0.2 * sc, 0.0), 0.2 * sc, 0.4 * sc, mats.std(Color(0.88, 0.86, 0.8), 0.5), false, 0.25 * sc)
	_add_cyl(h, Vector3(0.0, 0.39 * sc, 0.0), 0.19 * sc, 0.03, mats.std(Color(0.25, 0.17, 0.1), 1.0), false)
	var leaf := mats.std(Color(0.22, 0.5, 0.25), 0.8)
	for i in 7:
		var a := i * TAU / 7.0
		var lf := _add_sphere(h, Vector3(cos(a) * 0.17 * sc, (0.62 + 0.09 * (i % 3)) * sc, sin(a) * 0.17 * sc), 0.2 * sc, leaf, 1.5)
		lf.rotation = Vector3(cos(a) * 0.4, 0.0, -sin(a) * 0.4)
	_add_sphere(h, Vector3(0.0, 0.88 * sc, 0.0), 0.22 * sc, leaf, 1.3)

func _bed(h: Node3D) -> void:
	_model(h, "BedDouble", 0.58, 0.5, Vector3(0.0, 0.0, 0.15))
	# throw blanket and pillows over the pack model's mattress
	_add_box(h, Vector3(0.0, 0.53, 0.55), Vector3(1.5, 0.03, 0.7), mats.cloth(Color(0.55, 0.5, 0.42)), false)
	for px in [-0.35, 0.35]:
		var p := _add_box(h, Vector3(float(px), 0.6, -0.72), Vector3(0.55, 0.14, 0.32), mats.cloth(Color(0.95, 0.94, 0.92)), false)
		p.rotation.x = -0.35

func _nightstand(h: Node3D) -> void:
	_model(h, "NightStand", 1.04, 0.53)
	_add_cyl(h, Vector3(0.0, 0.58, 0.0), 0.06, 0.1, mats.brass, false)
	_add_cyl(h, Vector3(0.0, 0.74, 0.0), 0.15, 0.2, mats.glow(Color(1.6, 1.35, 0.9), Color(1, 0.95, 0.85), 0.9), false, 0.1)

func _wardrobe(h: Node3D, model: String) -> void:
	_model(h, model, 0.8, 2.3 if model == "Closet" else 1.8, Vector3(0.0, 0.0, 0.16))

func _desk(h: Node3D) -> void:
	_model(h, "Desk", 0.84, 0.77)
	_add_box(h, Vector3(0.2, 1.05, -0.2), Vector3(0.62, 0.36, 0.03), mats.steel_dark, false)
	_add_box(h, Vector3(0.2, 1.05, -0.18), Vector3(0.56, 0.3, 0.01), mats.glow(Color(0.35, 0.6, 0.9), Color(0.2, 0.3, 0.4), 0.8), false)
	_add_box(h, Vector3(0.2, 0.9, -0.2), Vector3(0.05, 0.25, 0.04), mats.chrome, false)
	_add_box(h, Vector3(0.2, 0.785, 0.15), Vector3(0.45, 0.015, 0.16), mats.steel_dark, false)
	_add_cyl(h, Vector3(0.75, 0.82, -0.2), 0.05, 0.1, mats.brass, false)
	_add_cyl(h, Vector3(0.75, 0.98, -0.2), 0.1, 0.16, mats.glow(Color(1.6, 1.4, 1.0), Color(1, 0.95, 0.85), 0.8), false, 0.06)

func _dining_table(h: Node3D) -> void:
	_model(h, "Table", 0.93, 0.77)
	for side in [-1.0, 1.0]:
		var sd: float = side
		for i in 2:
			_model(h, "Chair", 0.95, 0.0, Vector3(sd * 0.88, 0.0, -0.55 + i * 1.1), -sd * PI * 0.5)
	for i in 4:
		var px := -0.28 if i % 2 == 0 else 0.28
		_add_cyl(h, Vector3(px, 0.785, -0.7 + (i / 2) * 1.4), 0.11, 0.02, mats.white_trim, false)
	_add_cyl(h, Vector3(0.0, 0.84, 0.0), 0.07, 0.16, mats.std(Color(0.3, 0.45, 0.6), 0.3), false)
	for k in 5:
		var st := _add_cyl(h, Vector3(_rng.randf_range(-0.04, 0.04), 1.05, _rng.randf_range(-0.04, 0.04)), 0.006, 0.42, mats.std(Color(0.3, 0.25, 0.18), 0.9), false)
		st.rotation = Vector3(_rng.randf_range(-0.3, 0.3), 0.0, _rng.randf_range(-0.3, 0.3))

func _sideboard(h: Node3D) -> void:
	for sx in [-0.5, 0.5]:
		_model(h, "ShortCloset", 0.6, 1.36, Vector3(sx, 0.0, 0.07))
	for i in 5:
		_add_cyl(h, Vector3(-0.7 + i * 0.35, 1.42, 0.05), 0.07, 0.24, mats.std(Color(0.9, 0.9, 0.85) if i % 2 == 0 else Color(0.35, 0.5, 0.6), 0.4), false)

func _tv_unit(h: Node3D) -> void:
	_add_box(h, Vector3(0.0, 0.25, 0.0), Vector3(1.8, 0.5, 0.45), mats.birch, true)
	for i in 3:
		_add_box(h, Vector3(-0.6 + i * 0.6, 0.25, 0.228), Vector3(0.56, 0.42, 0.01), mats.white_trim, false)
	_add_box(h, Vector3(0.0, 0.53, -0.05), Vector3(0.36, 0.04, 0.2), mats.steel_dark, false)
	_add_box(h, Vector3(0.0, 0.62, -0.05), Vector3(0.05, 0.16, 0.04), mats.steel_dark, false)
	_add_box(h, Vector3(0.0, 1.0, -0.05), Vector3(1.3, 0.76, 0.05), mats.steel_dark, false)
	_add_box(h, Vector3(0.0, 1.0, -0.02), Vector3(1.24, 0.7, 0.01), mats.screen_dark, false)
	_add_box(h, Vector3(0.65, 0.58, 0.05), Vector3(0.12, 0.12, 0.12), mats.std(Color(0.85, 0.4, 0.3), 0.6), false)

func _kitchen_run(h: Node3D, length: float, doors: int) -> void:
	var front := mats.cloth(Color(0.32, 0.46, 0.45))
	_add_box(h, Vector3(0.0, 0.45, 0.0), Vector3(length, 0.9, 0.62), mats.counter_white, true)
	for i in doors:
		var dx := -length * 0.5 + (i + 0.5) * (length / doors)
		_add_box(h, Vector3(dx, 0.45, 0.32), Vector3(length / doors - 0.04, 0.82, 0.03), front, false)
		_add_box(h, Vector3(dx, 0.78, 0.35), Vector3(0.22, 0.02, 0.03), mats.chrome, false)
	_add_box(h, Vector3(0.0, 0.92, 0.02), Vector3(length + 0.04, 0.05, 0.68), mats.walnut, false)
	_add_box(h, Vector3(0.0, 1.9, -0.13), Vector3(length, 0.75, 0.36), mats.counter_white, false)
	for i in doors:
		var ux := -length * 0.5 + (i + 0.5) * (length / doors)
		_add_box(h, Vector3(ux, 1.9, 0.06), Vector3(length / doors - 0.04, 0.7, 0.03), mats.birch, false)
	_add_cyl(h, Vector3(-length * 0.3, 1.02, -0.1), 0.02, 0.2, mats.chrome, false)
	_add_box(h, Vector3(-length * 0.3, 0.95, 0.05), Vector3(0.5, 0.01, 0.4), mats.chrome, false)
	_add_box(h, Vector3(length * 0.28, 0.955, 0.0), Vector3(0.6, 0.015, 0.5), mats.steel_dark, false)
	for bx in [-0.15, 0.15]:
		for bz in [-0.12, 0.12]:
			_add_cyl(h, Vector3(length * 0.28 + bx, 0.97, bz), 0.07, 0.01, mats.chrome, false)

func _fridge(h: Node3D) -> void:
	_add_box(h, Vector3(0.0, 0.95, 0.0), Vector3(0.85, 1.9, 0.7), mats.chrome, true)
	_add_box(h, Vector3(0.0, 1.35, 0.36), Vector3(0.8, 0.02, 0.02), mats.steel_dark, false)
	_add_box(h, Vector3(0.3, 1.55, 0.38), Vector3(0.03, 0.5, 0.04), mats.steel_dark, false)
	_add_box(h, Vector3(0.3, 0.9, 0.38), Vector3(0.03, 0.6, 0.04), mats.steel_dark, false)

func _island(h: Node3D) -> void:
	_add_box(h, Vector3(0.0, 0.45, 0.0), Vector3(2.4, 0.9, 0.95), mats.cloth(Color(0.32, 0.46, 0.45)), true)
	_add_box(h, Vector3(0.0, 0.92, 0.0), Vector3(2.5, 0.06, 1.05), mats.birch, false)
	for i in 3:
		_model(h, "Stool", 1.2, 0.0, Vector3(-0.8 + i * 0.8, 0.0, 0.85))
	_add_cyl(h, Vector3(0.5, 1.02, 0.0), 0.14, 0.14, mats.white_trim, false)
	for k in 3:
		_add_sphere(h, Vector3(0.45 + k * 0.08, 1.1, 0.03 * k), 0.05, mats.std(Color(0.85, 0.3, 0.15), 0.5))
	_add_box(h, Vector3(-0.6, 0.96, 0.1), Vector3(0.4, 0.03, 0.28), mats.walnut, false)

# ---------------------------------------------------------------- showroom vignettes

func _living_room() -> void:
	var x0 := -10.6
	var x1 := -3.6
	var z0 := 3.6
	var z1 := -7.6
	_platform(x0 + 0.1, z0 - 0.1, x1 - 0.1, z1 + 0.1)
	var back := _wall(Vector2(x0, z0), Vector2(x0, z1), 2.7)
	_wall(Vector2(x0, z0), Vector2(-6.4, z0), 2.7)
	_wall(Vector2(-6.4, z0), Vector2(-3.9, z0), 1.1)
	var south := _wall(Vector2(x0, z1), Vector2(-3.9, z1), 2.7)
	_rug(_place(-7.3, -2.0), 3.6, 4.4, Color(0.62, 0.55, 0.45), Color(0.9, 0.86, 0.78))
	var sofa := _place(-10.0, -2.0, PI * 0.5)
	_sofa(sofa, "Sofa", mats.cloth(Color(0.86, 0.82, 0.74)))
	_cushions(sofa, 3, 1.8, [Color(0.85, 0.65, 0.25), Color(0.4, 0.5, 0.55), Color(0.85, 0.65, 0.25)])
	_coffee_table(_place(-7.6, -2.0, PI * 0.5))
	_armchair(_place(-5.5, 1.3, atan2(-2.1, -3.3)), mats.cloth(Color(0.88, 0.85, 0.78)))
	_armchair(_place(-5.6, -5.4, atan2(-1.9, 3.4)), mats.cloth(Color(0.5, 0.56, 0.52)))
	_floor_lamp(_place(-10.05, 0.8))
	_plant(_place(-10.05, -5.0), 1.0)
	_bookcase(_place(-8.9, z0 - 0.3, PI), 2.1)
	_tv_unit(_place(-8.0, z1 + 0.32, 0.0))
	_plant(_place(-4.4, 2.9), 0.8)
	# three prints over the sofa, placards on the walls
	var wall_len := absf(z1 - z0)
	for k in 3:
		var t := (z0 - (-1.0 - k * 1.0)) / wall_len
		var f := _on_wall(back, wall_len, t, 1.0, 1.85)
		_frame(f, Vector3.ZERO, 0.55, 0.72, [Color(0.55, 0.42, 0.3), Color(0.35, 0.45, 0.5), Color(0.62, 0.5, 0.38)][k], Color(0.85, 0.8, 0.7), true)
	_placard(_on_wall(south, absf(-3.9 - x0), 0.88, 1.0, 1.35), Vector3.ZERO)
	_pod_light(-7.4, -2.0)

func _bedroom() -> void:
	var x0 := 10.6
	var z0 := 3.6
	var z1 := -7.6
	_platform(3.7, z0 - 0.1, x0 - 0.1, z1 + 0.1)
	var back := _wall(Vector2(x0, z0), Vector2(x0, z1), 2.7)
	_wall(Vector2(x0, z0), Vector2(6.0, z0), 2.7)
	_wall(Vector2(6.0, z0), Vector2(3.9, z0), 1.1)
	var south := _wall(Vector2(x0, z1), Vector2(3.9, z1), 2.7)
	_rug(_place(7.0, -2.0), 3.4, 3.6, Color(0.55, 0.62, 0.6), Color(0.92, 0.9, 0.84))
	_bed(_place(9.45, -2.0, -PI * 0.5))
	_nightstand(_place(10.2, -3.6, -PI * 0.5))
	_nightstand(_place(10.2, -0.4, -PI * 0.5))
	_wardrobe(_place(9.3, z0 - 0.35, PI), "Closet")
	_wardrobe(_place(7.6, z0 - 0.35, PI), "ShortCloset")
	var dresser := _place(8.3, z1 + 0.35, 0.0)
	_model(dresser, "ShortCloset", 0.8, 1.2, Vector3(0.0, 0.0, 0.05))
	for sx in [-0.4, 0.4]:
		_model(_place(6.6 + float(sx), -2.0, -PI * 0.5), "Stool", 0.9, 0.5)
	_plant(_place(4.4, -6.8), 1.0)
	var basket := _add_cyl(_place(5.4, -6.9), Vector3(0.0, 0.2, 0.0), 0.22, 0.4, mats.std(Color(0.7, 0.58, 0.4), 0.9), false, 0.25)
	_add_box(basket, Vector3(0.0, 0.2, 0.0), Vector3(0.3, 0.1, 0.25), mats.cloth(Color(0.9, 0.88, 0.85)), false)
	var wall_len := absf(z1 - z0)
	for k in 3:
		var t := (z0 - (-1.0 - k * 1.0)) / wall_len
		var f := _on_wall(back, wall_len, t, -1.0, 1.9)
		_frame(f, Vector3.ZERO, 0.5, 0.65, [Color(0.4, 0.35, 0.3), Color(0.55, 0.45, 0.38), Color(0.3, 0.32, 0.35)][k], Color(0.8, 0.75, 0.65), true)
	# mirror over the dresser, placard by the opening
	var m_holder := _on_wall(south, absf(3.9 - x0), (x0 - 8.3) / absf(3.9 - x0), -1.0, 1.75)
	_add_box(m_holder, Vector3.ZERO, Vector3(0.7, 0.9, 0.03), mats.walnut, false)
	_add_box(m_holder, Vector3(0.0, 0.0, 0.017), Vector3(0.6, 0.8, 0.01), mats.std(Color(0.8, 0.84, 0.86), 0.04, 1.0), false)
	_placard(_on_wall(south, absf(3.9 - x0), 0.9, -1.0, 1.35), Vector3.ZERO)
	_pod_light(7.4, -2.0)

func _dining_island() -> void:
	var hx := 3.8
	var z0 := -11.8
	var z1 := -24.6
	_platform(-hx + 0.1, z0 - 0.1, hx - 0.1, z1 + 0.1)
	var back := _wall(Vector2(-hx, z1), Vector2(hx, z1), 2.7)
	_wall(Vector2(hx, z1), Vector2(hx, -18.0), 2.7)
	_wall(Vector2(-hx, z1), Vector2(-hx, -19.0), 1.1)
	_wall(Vector2(-hx, z0), Vector2(-1.0, z0), 1.1)
	_rug(_place(0.0, -17.6), 3.4, 4.2, Color(0.7, 0.55, 0.35), Color(0.92, 0.88, 0.78))
	_dining_table(_place(0.0, -17.6))
	# wooden bar with two black dome pendants over the table, like the reference
	_add_box(hall, Vector3(0.0, 2.45, -17.6), Vector3(0.08, 0.06, 2.6), mats.birch, false)
	for cz in [-16.4, -18.8]:
		_add_cyl(hall, Vector3(0.0, (Warehouse.CHORD_Y + 2.45) * 0.5, float(cz)), 0.006, Warehouse.CHORD_Y - 2.45, mats.steel_dark, false)
	for pz in [-17.0, -18.2]:
		_add_cyl(hall, Vector3(0.0, 2.15, float(pz)), 0.006, 0.6, mats.steel_dark, false)
		_add_cyl(hall, Vector3(0.0, 1.8, float(pz)), 0.24, 0.2, mats.std(Color(0.07, 0.07, 0.08), 0.35, 0.4), false, 0.06)
		_add_sphere(hall, Vector3(0.0, 1.72, float(pz)), 0.08, mats.bulb)
	var l := _add_light(hall, Vector3(0.0, 1.6, -17.6), Color(1.0, 0.84, 0.6), 1.2, 6.0)
	l.shadow_enabled = false
	_sideboard(_place(0.0, z1 + 0.35, 0.0))
	var wall_len := hx * 2.0
	for k in 2:
		_frame(_on_wall(back, wall_len, 0.38 + k * 0.24, 1.0, 1.95), Vector3.ZERO, 0.6, 0.8, [Color(0.6, 0.66, 0.6), Color(0.75, 0.6, 0.45)][k], Color(0.9, 0.85, 0.75), false)
	_placard(_on_wall(back, wall_len, 0.85, 1.0, 1.35), Vector3.ZERO)
	_plant(_place(-3.1, z1 + 0.6), 1.1)
	_plant(_place(3.1, z0 - 0.6), 0.9)
	_kiosk(-2.4, z0 - 0.7, 0.0)
	_bookcase(_place(hx - 0.32, -21.2, -PI * 0.5), 2.0, false)

func _kitchen() -> void:
	var x0 := -10.6
	var z0 := -28.4
	var z1 := -40.0
	_platform(x0 + 0.1, z0 - 0.1, -3.7, z1 + 0.1)
	var back := _wall(Vector2(x0, z0), Vector2(x0, z1), 2.7)
	var north := _wall(Vector2(x0, z0), Vector2(-5.0, z0), 2.7)
	_wall(Vector2(x0, z1), Vector2(-7.0, z1), 2.7)
	_wall(Vector2(-7.0, z1), Vector2(-3.9, z1), 1.1)
	# tiled backsplash between the counters and the wall cabinets
	_add_box(hall, Vector3(x0 + 0.075, 1.3, -34.0), Vector3(0.02, 0.76, 10.0), mats.tile_white, false)
	_kitchen_run(_place(x0 + 0.38, -36.7, PI * 0.5), 3.8, 3)
	_kitchen_run(_place(x0 + 0.38, -30.9, PI * 0.5), 2.6, 2)
	_fridge(_place(x0 + 0.42, -33.55, PI * 0.5))
	_island(_place(-7.0, -34.2, PI * 0.5))
	_pendant(-7.0, 2.3, -33.5, 0.2)
	_pendant(-7.0, 2.3, -34.9, 0.2)
	# breakfast nook by the opening
	var nook := _place(-5.0, -30.2)
	_model(nook, "Table2", 0.7, 0.72, Vector3.ZERO, 0.0)
	_model(nook, "Chair", 0.95, 0.0, Vector3(0.0, 0.0, -0.75), 0.0)
	_model(nook, "Chair", 0.95, 0.0, Vector3(0.0, 0.0, 0.75), PI)
	_plant(_place(-4.4, z1 + 0.6), 0.9)
	_placard(_on_wall(north, absf(-5.0 - x0), 0.85, -1.0, 1.35), Vector3.ZERO)
	_frame(_on_wall(north, absf(-5.0 - x0), 0.55, -1.0, 1.9), Vector3.ZERO, 0.7, 0.5, Color(0.8, 0.55, 0.3), Color(0.3, 0.45, 0.4), false)
	_pod_light(-7.2, -34.2)

func _study() -> void:
	var x0 := 10.6
	var z0 := -28.4
	var z1 := -40.0
	_platform(3.7, z0 - 0.1, x0 - 0.1, z1 + 0.1)
	var back := _wall(Vector2(x0, z0), Vector2(x0, z1), 2.7)
	_wall(Vector2(x0, z0), Vector2(3.9, z0), 1.1)
	var south := _wall(Vector2(x0, z1), Vector2(5.0, z1), 2.7)
	_rug(_place(7.4, -34.2), 3.4, 4.2, Color(0.3, 0.33, 0.38), Color(0.8, 0.8, 0.75))
	_desk(_place(10.05, -33.0, -PI * 0.5))
	_model(_place(9.1, -33.0, PI * 0.5 + 0.35), "OfficeChair", 0.95, 0.0)
	_bookcase(_place(10.28, -30.2, -PI * 0.5), 2.3)
	_bookcase(_place(10.28, -36.0, -PI * 0.5), 2.3)
	_bookcase(_place(10.28, -37.6, -PI * 0.5), 2.3, false)
	_bookcase(_place(7.6, z1 + 0.3, 0.0), 2.1)
	_armchair(_place(5.2, -37.6, atan2(1.0, 1.0)), mats.cloth(Color(0.72, 0.45, 0.32)))
	_floor_lamp(_place(4.4, -39.2))
	_plant(_place(4.4, -29.2), 1.0)
	var wall_len := absf(z1 - z0)
	_frame(_on_wall(back, wall_len, (z0 - (-33.0)) / wall_len, -1.0, 1.95), Vector3.ZERO, 1.2, 0.7, Color(0.5, 0.58, 0.5), Color(0.85, 0.6, 0.35), true)
	_placard(_on_wall(south, absf(5.0 - x0), 0.85, -1.0, 1.35), Vector3.ZERO)
	_pod_light(7.4, -34.2)

func _lounge_island() -> void:
	var hx := 4.2
	var z0 := -42.6
	var z1 := -57.4
	_platform(-hx + 0.1, z0 - 0.1, hx - 0.1, z1 + 0.1)
	var back := _wall(Vector2(-hx, z1), Vector2(hx, z1), 2.7)
	for s in [-1.0, 1.0]:
		var sx: float = s
		_wall(Vector2(sx * hx, z1), Vector2(sx * hx, -52.0), 2.7)
		_wall(Vector2(sx * hx, -52.0), Vector2(sx * hx, -48.0), 1.1)
	_rug(_place(0.0, -52.6), 4.6, 4.2, Color(0.45, 0.5, 0.58), Color(0.9, 0.87, 0.8))
	var sofa := _place(0.0, z1 + 0.62, 0.0)
	_sofa(sofa, "Sofa3", mats.cloth(Color(0.86, 0.82, 0.74)))
	_cushions(sofa, 4, 2.4, [Color(0.85, 0.65, 0.25), Color(0.95, 0.93, 0.88), Color(0.8, 0.45, 0.4)])
	_coffee_table(_place(-0.3, -54.0, 0.0))
	_armchair(_place(-2.7, -51.4, atan2(1.2, -1.4)), mats.cloth(Color(0.9, 0.87, 0.8)))
	_tv_unit(_place(-hx + 0.35, -54.2, PI * 0.5))
	_floor_lamp(_place(3.6, -55.0))
	var side_t := _place(2.4, -56.4)
	_model(side_t, "Stool", 0.9, 0.5)
	_plant(_place(3.6, -50.6), 1.2)
	_bookcase(_place(3.2, z1 + 0.3, 0.0), 2.0)
	var wall_len := hx * 2.0
	for k in 3:
		_frame(_on_wall(back, wall_len, 0.36 + k * 0.12, 1.0, 1.95), Vector3.ZERO, 0.5, 0.65, [Color(0.6, 0.5, 0.4), Color(0.4, 0.5, 0.55), Color(0.7, 0.62, 0.5)][k], Color(0.88, 0.84, 0.75), true)
	_placard(_on_wall(back, wall_len, 0.15, 1.0, 1.35), Vector3.ZERO)
	_kiosk(2.6, z0 - 0.7, 0.0)
	_pod_light(0.0, -52.0)

## Self-serve pallet stacks of flat-packs in front of the racks, with rope lines and price boards.
func _self_serve() -> void:
	for p in [[-10.35, -13.4], [-10.35, -14.9], [-10.35, -21.0], [-10.35, -22.5], [10.35, -14.0], [10.35, -20.6], [10.35, -22.1],
			[-10.35, -44.6], [-10.35, -46.1], [-10.35, -54.4], [10.35, -45.0], [10.35, -53.6], [10.35, -55.1]]:
		wh.pallet_stack(float(p[0]), float(p[1]), _rng.randf_range(-0.06, 0.06), _rng.randi_range(4, 9))
	_stanchions(Vector2(9.4, -15.6), Vector2(9.4, -19.8))
	_stanchions(Vector2(-9.5, -47.2), Vector2(-9.5, -53.4))
	for k in [[-10.0, -16.6, PI * 0.5], [10.0, -46.6, -PI * 0.5]]:
		_kiosk(float(k[0]), float(k[1]), float(k[2]))
	# signs over the branches of the route
	wh.hang_sign(Vector3(-6.9, 4.8, -12.4), 3.4, "DINING", 0)
	wh.hang_sign(Vector3(6.9, 4.8, -12.4), 3.6, "SELF SERVE", 0)
	wh.hang_sign(Vector3(0.0, 5.0, -27.6), 3.8, "KITCHENS", 0)
	wh.hang_sign(Vector3(-7.0, 4.8, -43.4), 3.6, "CHECKOUT", 0)
	wh.hang_sign(Vector3(7.0, 4.8, -43.4), 3.6, "CHECKOUT", 0)
	wh.hang_sign(Vector3(-3.3, 4.6, 5.2), 3.6, "LIVING", 1)
	wh.hang_sign(Vector3(3.3, 4.6, 5.2), 3.6, "BEDROOMS", 2)

## Steel I-beam columns carrying the roof trusses, painted yellow at the bottom.
func _columns() -> void:
	for c in [[-4.6, -9.4], [4.6, -9.4], [-4.6, -27.4], [4.6, -27.4], [-4.9, -57.4], [4.9, -57.4]]:
		var x: float = c[0]
		var z: float = c[1]
		var h := Warehouse.CHORD_Y
		_block(hall, Vector3(x, h * 0.5, z), Vector3(0.32, h, 0.32))
		for f in [-0.135, 0.135]:
			_add_box(hall, Vector3(x, h * 0.5, z + float(f)), Vector3(0.3, h, 0.03), mats.steel_dark, false)
			_add_box(hall, Vector3(x, 0.75, z + float(f)), Vector3(0.31, 1.5, 0.035), mats.safety_yellow, false)
		_add_box(hall, Vector3(x, h * 0.5, z), Vector3(0.02, h, 0.24), mats.steel_dark, false)
		_add_box(hall, Vector3(x, 0.01, z), Vector3(0.5, 0.02, 0.5), mats.steel_dark, false)

# ---------------------------------------------------------------- mannequins

func _post_build() -> void:
	var s := ikea_car_scale
	if player != null:
		player.global_position = Vector3(player_start.x * s, player_start.y, player_start.z * s)
	nav = IkeaNav.new()
	var body_r := 0.3 * mannequin_scale
	nav.build(hall, Rect2(-Warehouse.HW * s, Warehouse.Z_S * s - 0.5, Warehouse.HW * 2.0 * s, (Warehouse.Z_N - Warehouse.Z_S) * s + 1.0), body_r)
	var n := clampi(mannequin_count, 1, SPOTS.size())
	for i in n:
		var sp: Array = SPOTS[i]
		var props := {
			"hp": mannequin_hp,
			"aggro_range": mannequin_aggro_range,
			"base_speed": mannequin_base_speed,
			"unseen_speed_multiplier": mannequin_unseen_speed_multiplier,
			"fov_angle": mannequin_fov_angle,
			"attack_cooldown": mannequin_attack_cooldown,
			"strike_damage": mannequin_damage,
			"chip_reward_min": ikea_chip_reward_min,
			"chip_reward_max": ikea_chip_reward_max,
			"model_scale": mannequin_scale,
			"pose_kind": str(sp[3]),
			"pose_index": int(sp[4]),
			"sit_height": 0.45 * s,
			"enemy_element": ikea_car_element,
			"bounds": _enemy_bounds(),
			"nav": nav,
		}
		_spawn_enemy(MannequinScript, props, Vector3(float(sp[0]) * s, 0.0, float(sp[1]) * s), float(sp[2]), "enemy_ikea_mannequin")
	_graphics_pass.call_deferred()

func _gp_env_and_sun() -> Array:
	var we: WorldEnvironment = null
	var key: DirectionalLight3D = null
	for ch in get_children():
		if ch is WorldEnvironment:
			we = ch
		elif ch is DirectionalLight3D:
			key = ch
	return [we.environment if we != null else null, key]

# ---------------------------------------------------------------- graphics pass (visual only)

## Overcast-showroom look: cool daylight grade with warm lamp pools, cold shafts through the frosted skylights with drifting dust
## and snow flakes, PBR upgrade of concrete / steel / wood / cardboard, slush and cardboard scraps scattered on the concrete aisles
## (not on the white path markings' collision, just decor), fake glow under the high-bay lamps, and PBR + rim on the mannequins.
func _graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c) or not is_inside_tree():
		return
	var es := _gp_env_and_sun()
	var env: Environment = es[0]
	var sun_l: DirectionalLight3D = es[1]
	if env != null and int(c["graphics_quality_tier"]) >= 2 and GKit.SDK.forward_plus():
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.008
		env.volumetric_fog_albedo = Color(0.85, 0.9, 1.0)
		env.volumetric_fog_length = 50.0
		env.volumetric_fog_anisotropy = 0.6
	GKit.apply_world(self, c, env, sun_l, {
		"brightness": 1.02, "contrast": 1.08, "saturation": 1.04, "shadow": Color(0.9, 0.96, 1.05), "high": Color(1.05, 1.0, 0.94),
		"god_ray": 3.0, "glow_cap": 8.0, "fog_mul": 1.0, "fog_emission": Color(0.25, 0.28, 0.34), "fog_emission_energy": 0.2})
	GKit.dress_meshes(self, c, hall, PackedStringArray(["Player"]), 80)
	GKit.cap_shadowed_lights(c, self)
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPDust", "amount": 110, "extents": Vector3(9, 3.5, 11), "size": 0.05, "lifetime": 10.0,
			"color": Color(1.0, 0.97, 0.9, 0.35), "velocity": Vector3(0.02, -0.01, 0.0), "turbulence": 0.5})
		GKit.ambient_particles(player, c, {"name": "GPSnowDrift", "amount": 50, "extents": Vector3(9, 4.0, 11), "size": 0.06, "lifetime": 11.0,
			"color": Color(0.95, 0.98, 1.0, 0.5), "velocity": Vector3(0.0, -0.06, 0.0), "turbulence": 0.3})
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree() or hall == null:
		return
	var seed_ := int(c["procedural_seed"])
	var s := ikea_car_scale
	var slush_mat := StandardMaterial3D.new()
	slush_mat.albedo_color = Color(0.82, 0.86, 0.9)
	slush_mat.roughness = 0.35
	GKit.make_sdk(self, c).apply_pbr_detail(slush_mat, "grandstand_concrete", GKit.PBR["stone"][1])
	var card_mat := StandardMaterial3D.new()
	card_mat.albedo_color = Color(0.55, 0.4, 0.26)
	card_mat.roughness = 0.9
	GKit.make_sdk(self, c).apply_pbr_detail(card_mat, "rail_wood", GKit.PBR["wood"][1])
	var area := Rect2(-Warehouse.HW + 0.6, Warehouse.Z_S + 0.6, Warehouse.HW * 2.0 - 1.2, Warehouse.Z_N - Warehouse.Z_S - 1.2)
	var slush_area := Rect2(area.position.x, area.end.y - 8.0, area.size.x, 8.0)  # entry end, tracked in from the snow
	GKit.scatter(hall, c, GKit.blob_mesh(seed_ + 31, 0.14, 0.3, 0.25), slush_mat, slush_area, 90, seed_ + 32, 6.0, 10.0, Vector2(0.6, 1.8), Callable(), false, 0.0)
	var scrap := BoxMesh.new()
	scrap.size = Vector3(0.14, 0.012, 0.09)
	GKit.scatter(hall, c, scrap, card_mat, area, 70, seed_ + 33, 6.0, 10.0, Vector2(0.7, 1.6), Callable(), false, 0.0)
	for m in enemies:
		if is_instance_valid(m):
			GKit.apply_enemy_look(m, c, "enemy_cloth", Color(0.8, 0.95, 0.6))
