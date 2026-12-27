extends Node3D
## Treasure Car (treasure_car_1): the high-security VAULT car. Entered from the previous car's EXIT; its own EXIT -- the round
## wheel-lock vault door at the far end -- leads to next_level_scene (set by RunManager) or back to the hub station.
## Hall (built in code at load: scripts/vault_car_builder.gd + vault_car_materials.gd, shaders in assets/vault_car/shaders/):
## riveted barrel-vault ceiling on brass ribs, steel trusses with hanging pendant lanterns, mezzanine walkways with railings,
## safe-deposit box walls and barred wheel-lock gates on both floors, the circular vault door with two defence turrets,
## consoles, tread-plate walkways with gold trim and live cyan circuit lines.
## Vault Cache on the central stepped dais: walk up and press E. With mimic_chance (50%) it is a TREASURE MIMIC; either way the
## player ALWAYS gets treasure_payout_chips Data Chips + a random-rarity equipment piece -- immediately from a real cache, or
## when the Mimic is defeated. The vault door (EXIT) unwinds and swings open once the cache is resolved.
##   Treasure Mimic (treasure_mimic.gd): hops after you, crouches (gold glow = telegraph), lunges, then is open to attack.
## Mini lockers (vault_mini_locker.gd): mini_locker_count of them on the lower walls. E opens one: latch + door swing, and a
## random mini_locker_min_credits..mini_locker_max_credits (inclusive) Data Chips go straight into DATA CHIPS. Once each per visit.
## Optional files (front +Z, feet at y=0): res://assets/items/treasure_chest.glb, res://assets/enemies/treasure_mimic.glb
##
## Tune from the Inspector on the root node: group "Vault Car" (hall scale, mini lockers) and "Treasure" (cache + Mimic).

const MimicScript := preload("res://scripts/treasure_mimic.gd")
const BladeSfx := preload("res://scripts/blade_sfx.gd")
const BladeWall := preload("res://scripts/blade_wall.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const HealthHUDScript := preload("res://scripts/health_hud.gd")
const DataChips := preload("res://scripts/data_chips.gd")
const ItemRarity := preload("res://scripts/item_rarity.gd")
const ItemPickup := preload("res://scripts/item_pickup.gd")
const VaultBuilder := preload("res://scripts/vault_car_builder.gd")
const VaultMaterials := preload("res://scripts/vault_car_materials.gd")
const LockerScript := preload("res://scripts/vault_mini_locker.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"
const CHEST_MODEL_PATH := "res://assets/items/treasure_chest.glb"
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")

const SLASH_HALF_ANGLE_DEG := 70.0
const GOLD := Color(2.3, 1.6, 0.4)
## Stepped dais (at treasure_room_scale 1.0): flat top radius, foot radius, top height; its centre z (hall-local).
const DAIS_TOP_R := 2.1
const DAIS_FOOT_R := 3.0
const PEDESTAL_TOP := 0.48
const DAIS_Z := -9.0

@export_group("Helper Text")
## Objective / hint lines at the bottom of the screen. Off = hidden; only prompts marked necessary (_set_key_prompt)
## still show. The ATTACK HINTS cheat also turns them back on.
@export var show_helper_prompts: bool = false
@export_group("Vault Car")
## Size of the whole vault hall (walls, vaulted ceiling, mezzanines, vault door, turrets). 1.0 = reference layout.
## The dais/cache (treasure_room_scale), the mini lockers and the player keep their own size.
@export_range(0.8, 1.5, 0.01) var vault_car_scale: float = 1.0
## Interactive mini lockers on the lower walls (10 = one in every deposit-box bay; up to 30).
@export_range(0, 30, 1) var mini_locker_count: int = 10
## Each opened mini locker pays a random whole number of Data Chips from min to max (inclusive).
@export_range(1, 100, 1) var mini_locker_min_credits: int = 3
@export_range(1, 100, 1) var mini_locker_max_credits: int = 8
## Chance (0-1) that opening a mini locker also drops a health potion.
@export_range(0.0, 1.0, 0.01) var mini_locker_potion_chance: float = 0.3
## How close (m, to the locker door) Space Nomad must be for [E] to open a mini locker.
@export_range(0.6, 4.0, 0.05) var locker_interact_range: float = 1.7
@export_group("Treasure")
## Chance (0-1) that opening the central chest reveals a Mimic instead of the reward.
@export_range(0.0, 1.0, 0.01) var mimic_chance: float = 0.50
## Data Chips awarded (added straight to the global DATA CHIPS total) when the chest is NOT a Mimic.
@export var treasure_payout_chips: int = 50
## Random-rarity equipment pieces (armor or weapon, 50/50) paid out WITH the chips, for a real chest and for a beaten Mimic.
@export var treasure_equipment_pieces: int = 1
## Chance (0-1) that opening a real (non-Mimic) chest also drops a random totem (relic) next to the player. 0 = never.
@export_range(0.0, 1.0, 0.01) var chest_relic_chance: float = 0.30
## Distance at which E opens the chest.
@export var chest_interact_range: float = 2.8
## Extra Data Chips a defeated Mimic bursts out (on top of the guaranteed reward and its normal kill chips).
@export var mimic_bonus_chips: int = 8
@export var mimic_max_hp: float = 5.0
## A dormant Mimic chest springs its ambush when the player walks within this distance (m), presses E, or strikes it.
@export var mimic_detect_range: float = 3.4
## Speed of the Mimic's dash/bite lunge (m/s).
@export var mimic_lunge_speed: float = 11.0
## Seconds between the Mimic's attacks.
@export var mimic_attack_cooldown: float = 1.6
@export var mimic_move_speed: float = 3.2
## Size of the central vault set (stepped dais + chest). 1.0 = reference layout.
@export_range(0.5, 2.0, 0.01) var treasure_room_scale: float = 1.0
## Size of the Mimic that bursts out of the chest (1.0 = ~1.2 m tall chest on legs).
@export_range(0.5, 3.0, 0.01) var mimic_scale: float = 1.5
@export_group("Techno Surfaces (legacy: the vault now uses plated steel and brass, these are unused)")
@export_range(0.02, 2.0, 0.01) var techno_wall_tile_scale: float = 0.25
@export_range(0.02, 2.0, 0.01) var techno_floor_tile_scale: float = 0.2
@export_range(0.02, 2.0, 0.01) var techno_ceiling_tile_scale: float = 0.15
@export_range(0.0, 6.0, 0.05) var techno_neon_emission: float = 1.0
@export_group("Laser Light Blade")
@export var blade_attack_cooldown: float = 0.65 # Dec 16: tier 1 speed (was 0.45)
@export var blade_damage: float = 1.0
@export var blade_reach: float = 2.4
@export var blade_hit_delay: float = 0.14
@export_range(0.0, 2.0, 0.01) var slash_sound_volume: float = 0.8
@export_range(0.0, 2.0, 0.01) var hit_marker_volume: float = 0.9
@export_range(0.0, 0.5, 0.01) var slash_pitch_variation: float = 0.12
@export var blade_anim_speed: float = 1.0
@export var blade_anim_names: PackedStringArray = PackedStringArray(["sword_regular_a", "sword_regular_b"])
@export_group("Flow")
@export var hub_scene_path: String = "res://scenes/hub.tscn"
## Car entered from the unlocked EXIT. Bare name or full res:// path; empty returns to the hub station.
@export var next_level_scene: String = ""
@export var exit_transition_delay: float = 0.65
## Spawn point (x and z are multiplied by vault_car_scale).
@export var player_start: Vector3 = Vector3(0.0, 0.05, 14.0)

var player: CharacterBody3D
var project_font: Font
var arc_shader: Shader
var enemies: Array[Node3D] = []
## Each: {"pos": Vector3, "inward": Vector3, "root": Node3D, "lid": Node3D, "mimic": bool, "state": 0 closed / 1 opened / 2 mimic active / 3 mimic beaten}
var chests: Array = []
var chests_resolved: int = 0
var exit_locked: bool = true
var is_exiting: bool = false
var next_slash_time_msec: int = 0
var combo_index: int = 0
var pulse_time: float = 0.0
var exit_trigger: Area3D
var exit_blocker: StaticBody3D
var exit_title: Label3D
var exit_sub_label: Label3D
var hud: CanvasLayer
var counter_label: Label
var prompt_label: Label
var banner_label: Label
var hit_label: Label
var pickup_label: Label
var entry_flash: ColorRect
var complete_label: Label
var hit_tween: Tween
var banner_tween: Tween
var pickup_tween: Tween
var _near_chest: int = -1
var _vault_center: Vector3 = Vector3(0.0, 0.0, DAIS_Z)
## Vault hall
var mats: VaultMaterials
var hall: Node3D
var hall_out: Dictionary = {}
var _used_slots: Array = []
var lockers: Array[Node3D] = []
var lockers_opened: int = 0
var _near_locker: Node3D = null
var _door_opened: bool = false

func _ready() -> void:
	BladeSfx.configure(slash_sound_volume, hit_marker_volume, slash_pitch_variation)
	player = get_node_or_null("Player") as CharacterBody3D
	if ResourceLoader.exists(FONT_PATH):
		project_font = load(FONT_PATH) as Font
	arc_shader = _make_arc_shader()
	mats = VaultMaterials.new()
	_build_environment()
	_build_world()
	_build_chests()
	_build_lockers()
	_build_exit()
	_build_hud()
	var health_hud: CanvasLayer = HealthHUDScript.new()
	health_hud.name = "HealthHUD"
	add_child(health_hud)
	if player != null:
		player.global_position = Vector3(player_start.x * vault_car_scale, player_start.y, player_start.z * vault_car_scale)
		player.set("jump_enabled", true)
		if player.has_method("set_controls_enabled"):
			player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	_gfx_pass()
	_update_counter()
	_set_prompt("LEFT CLICK TO SLASH // E OPENS THE VAULT CACHE AND THE MINI LOCKERS")
	entry_flash.color = Color(1.0, 0.95, 0.8, 1.0)
	create_tween().tween_property(entry_flash, "color:a", 0.0, 0.8)
	_show_banner("ENTERING: VAULT / TREASURE CAR")

# ---------------------------------------------------------------- world

func _std(col: Color, rough: float = 0.6, metal: float = 0.3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _neon(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	return m

func _add_box(parent: Node, pos: Vector3, size: Vector3, mat: Material, solid: bool) -> Node3D:
	var holder: Node3D
	if solid:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		sb.add_child(cs)
		holder = sb
	else:
		holder = Node3D.new()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if solid else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	holder.position = pos
	parent.add_child(holder)
	return holder

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.022, 0.026)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.46, 0.49, 0.55)
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.6
	env.fog_enabled = true
	env.fog_light_color = Color(0.3, 0.32, 0.36)
	env.fog_density = 0.006
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-68.0, 28.0, 0.0)
	key.light_color = Color(0.86, 0.9, 1.0)
	key.light_energy = 0.38
	key.shadow_enabled = true
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key.directional_shadow_max_distance = 45.0
	add_child(key)

func _build_world() -> void:
	var s := vault_car_scale
	hall = Node3D.new()
	hall.name = "VaultHall"
	hall.scale = Vector3.ONE * s
	add_child(hall)
	var slots: Array = VaultBuilder.locker_slots()
	_used_slots = slots.slice(0, clampi(mini_locker_count, 0, slots.size()))
	hall_out = VaultBuilder.new().build(hall, mats, _used_slots, s)
	# box-projected reflections so the plated steel and brass pick up the lanterns and strip lights
	for zc in [-16.0, 6.5]:
		var probe := ReflectionProbe.new()
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.box_projection = true
		probe.interior = true
		probe.size = Vector3(14.0, 10.6, 23.0) * s
		probe.position = Vector3(0.0, 5.3, float(zc)) * s
		probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		add_child(probe)
	# dust motes drifting in the lantern light
	var motes := CPUParticles3D.new()
	motes.amount = 90
	motes.lifetime = 6.0
	motes.preprocess = 6.0
	motes.position = Vector3(0.0, 3.6, -5.0) * s
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(5.5, 3.0, 20.0) * s
	motes.gravity = Vector3(0.0, 0.04, 0.0)
	motes.direction = Vector3(0.0, 1.0, 0.0)
	motes.spread = 180.0
	motes.initial_velocity_min = 0.03
	motes.initial_velocity_max = 0.14
	var mm := SphereMesh.new()
	mm.radius = 0.014
	mm.height = 0.028
	mm.radial_segments = 6
	mm.rings = 3
	mm.material = _neon(Color(1.6, 1.35, 0.9))
	motes.mesh = mm
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(motes)

# ---------------------------------------------------------------- chest + dais

## One central treasure chest / vault cache. Whether it is a Mimic is rolled when the car loads (mimic_chance).
func _build_chests() -> void:
	_vault_center = Vector3(0.0, 0.0, DAIS_Z * vault_car_scale)
	var pos := _vault_center
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = 0.0
	holder.scale = Vector3.ONE * 1.6 * treasure_room_scale
	add_child(holder)
	var plinth := _build_pedestal(pos)
	plinth.name = "ChestPlinth"
	holder.position.y = PEDESTAL_TOP * treasure_room_scale
	var lid := _build_chest_visual(holder)
	var chest_body := StaticBody3D.new()
	chest_body.name = "ChestCollision"
	var chest_cs := CollisionShape3D.new()
	var chest_shape := BoxShape3D.new()
	chest_shape.size = Vector3(1.14, 0.8, 0.8)
	chest_cs.shape = chest_shape
	chest_cs.position = Vector3(0.0, 0.4, 0.0)
	chest_body.add_child(chest_cs)
	holder.add_child(chest_body)
	for i in 4:
		var l := OmniLight3D.new()
		l.light_color = [Color(1.0, 0.8, 0.35), Color(0.3, 0.9, 1.0), Color(1.0, 0.8, 0.35), Color(0.3, 0.9, 1.0)][i]
		l.light_energy = 0.9
		l.omni_range = 4.5
		l.position = pos + Vector3(cos(i * TAU / 4.0) * 2.4, 1.3, sin(i * TAU / 4.0) * 2.4) * treasure_room_scale
		add_child(l)
	var shaft := SpotLight3D.new()
	shaft.position = pos + Vector3(0.0, 8.4 * vault_car_scale, 0.0)
	shaft.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	shaft.light_color = Color(1.0, 0.86, 0.55)
	shaft.light_energy = 5.0
	shaft.spot_range = 11.0 * vault_car_scale
	shaft.spot_angle = 20.0
	shaft.shadow_enabled = true
	add_child(shaft)
	# Rolled now but invisible: a dormant Mimic looks exactly like the real chest until approached, opened or struck.
	chests.append({"pos": pos, "inward": Vector3(0.0, 0.0, 1.0), "root": holder, "lid": lid, "mimic": randf() < mimic_chance, "state": 0})

## Floor height under (x, z): the dais top inside its footprint, easing down its steps to the floor (used by the Mimic).
func _ground_height(x: float, z: float) -> float:
	var s := treasure_room_scale
	var d := Vector2(x - _vault_center.x, z - _vault_center.z).length()
	var r_in := DAIS_TOP_R * s
	var r_out := DAIS_FOOT_R * s
	var h := PEDESTAL_TOP * s
	if d <= r_in:
		return h
	if d >= r_out:
		return 0.0
	return lerpf(h, 0.0, (d - r_in) / (r_out - r_in))

## Vault chest from the reference picture: dark steel body, gold corner posts + straps, glowing cyan circuit inlay, domed lid with a
## golden keyhole plate and ring handles. Returns the hinged lid (rotated open by _open_chest).
func _build_chest_visual(holder: Node3D) -> Node3D:
	if ResourceLoader.exists(CHEST_MODEL_PATH):
		var ps := load(CHEST_MODEL_PATH) as PackedScene
		if ps != null:
			var inst := ps.instantiate() as Node3D
			if inst != null:
				holder.add_child(inst)
				return null
	var body := _std(Color(0.1, 0.14, 0.17), 0.45, 0.7)
	var gold := _std(Color(0.9, 0.68, 0.2), 0.25, 0.9)
	gold.emission_enabled = true
	gold.emission = GOLD
	gold.emission_energy_multiplier = 0.06
	var cyan := _neon(Color(0.35, 1.9, 2.3))
	_add_box(holder, Vector3(0.0, 0.3, 0.0), Vector3(1.1, 0.6, 0.75), body, false)
	# gold corner posts, base band and mid strap
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var px: float = sx
			var pz: float = sz
			_add_box(holder, Vector3(px * 0.52, 0.3, pz * 0.345), Vector3(0.12, 0.64, 0.12), gold, false)
	_add_box(holder, Vector3(0.0, 0.03, 0.0), Vector3(1.14, 0.07, 0.79), gold, false)
	_add_box(holder, Vector3(0.0, 0.54, 0.0), Vector3(1.14, 0.07, 0.79), gold, false)
	# cyan circuit inlay on the front and the sides
	for fx in [-0.3, 0.3]:
		_add_box(holder, Vector3(fx, 0.28, 0.381), Vector3(0.025, 0.34, 0.01), cyan, false)
		_add_box(holder, Vector3(fx * 1.6, 0.16, 0.381), Vector3(0.16, 0.025, 0.01), cyan, false)
		_add_box(holder, Vector3(fx * 1.6, 0.4, 0.381), Vector3(0.16, 0.025, 0.01), cyan, false)
		_add_box(holder, Vector3(fx * 1.18, 0.32, 0.381), Vector3(0.025, 0.14, 0.01), cyan, false)
	for sx2 in [-1.0, 1.0]:
		var sxx: float = sx2
		_add_box(holder, Vector3(sxx * 0.556, 0.3, 0.0), Vector3(0.01, 0.025, 0.4), cyan, false)
		_add_box(holder, Vector3(sxx * 0.556, 0.22, 0.12), Vector3(0.01, 0.15, 0.025), cyan, false)
		var ring := MeshInstance3D.new() # side ring handle
		var tm := TorusMesh.new()
		tm.inner_radius = 0.05
		tm.outer_radius = 0.075
		ring.mesh = tm
		ring.material_override = gold
		ring.rotation.z = PI * 0.5
		ring.position = Vector3(sxx * 0.575, 0.34, -0.12)
		holder.add_child(ring)
	# front lock plate with a glowing keyhole
	_add_box(holder, Vector3(0.0, 0.42, 0.385), Vector3(0.2, 0.3, 0.03), gold, false)
	_add_box(holder, Vector3(0.0, 0.45, 0.4), Vector3(0.06, 0.06, 0.02), cyan, false)
	_add_box(holder, Vector3(0.0, 0.39, 0.4), Vector3(0.025, 0.09, 0.02), cyan, false)
	# domed lid (hinged at the back top edge)
	var lid := Node3D.new()
	lid.position = Vector3(0.0, 0.6, -0.375)
	holder.add_child(lid)
	# Half-dome lid: a half-cylinder with a semi-circular cross-section (no round end discs), a closed underside, gold straps + end trim.
	var body_ds := body.duplicate() as StandardMaterial3D
	body_ds.cull_mode = BaseMaterial3D.CULL_DISABLED
	var gold_ds := gold.duplicate() as StandardMaterial3D
	gold_ds.cull_mode = BaseMaterial3D.CULL_DISABLED
	var lid_mesh := MeshInstance3D.new()
	lid_mesh.mesh = _half_cyl_mesh(1.1, 0.375, 0.22)
	lid_mesh.material_override = body_ds
	lid_mesh.position = Vector3(0.0, 0.0, 0.375)
	lid.add_child(lid_mesh)
	for bx in [-0.42, 0.42]:
		var band := MeshInstance3D.new()
		band.mesh = _half_cyl_mesh(0.12, 0.39, 0.235)
		band.material_override = gold_ds
		band.position = Vector3(bx, 0.0, 0.375)
		lid.add_child(band)
	for ex in [-0.55, 0.55]:
		var trim := MeshInstance3D.new()
		trim.mesh = _half_cyl_mesh(0.04, 0.385, 0.23)
		trim.material_override = gold_ds
		trim.position = Vector3(ex, 0.0, 0.375)
		lid.add_child(trim)
	_add_box(lid, Vector3(0.0, 0.006, 0.375), Vector3(1.06, 0.012, 0.74), body, false)
	_add_box(lid, Vector3(0.0, 0.222, 0.375), Vector3(0.8, 0.014, 0.025), cyan, false) # ridge light
	_add_box(lid, Vector3(0.0, 0.02, 0.77), Vector3(0.16, 0.2, 0.05), gold, false) # lid lock tab
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.8, 0.35)
	glow.light_energy = 0.6
	glow.omni_range = 3.0
	glow.position = Vector3(0.0, 1.0, 0.0)
	holder.add_child(glow)
	return lid

## Half-cylinder along X: semi-circular (elliptical) profile rz x ry in the Z/Y plane, flat underside, closed end caps.
func _half_cyl_mesh(length: float, rz: float, ry: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 16
	var hx := length * 0.5
	for i in n:
		var a0 := PI * float(i) / n
		var a1 := PI * float(i + 1) / n
		var p0 := Vector2(rz * cos(a0), ry * sin(a0)) # (z, y)
		var p1 := Vector2(rz * cos(a1), ry * sin(a1))
		var v00 := Vector3(-hx, p0.y, p0.x)
		var v10 := Vector3(hx, p0.y, p0.x)
		var v01 := Vector3(-hx, p1.y, p1.x)
		var v11 := Vector3(hx, p1.y, p1.x)
		for v in [v00, v10, v11, v00, v11, v01]:
			st.add_vertex(v)
		for sx in [-1.0, 1.0]: # end caps (fan from the axis)
			var cx: float = sx * hx
			for v2 in [Vector3(cx, 0.0, 0.0), Vector3(cx, p0.y, p0.x), Vector3(cx, p1.y, p1.x)]:
				st.add_vertex(v2)
	st.generate_normals()
	return st.commit()

## Flat ring in the XZ plane facing up.
func _ring_mesh(r0: float, r1: float, seg: int = 96) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in seg:
		var a0 := TAU * float(i) / seg
		var a1 := TAU * float(i + 1) / seg
		var p0 := Vector3(cos(a0) * r0, 0.0, sin(a0) * r0)
		var p1 := Vector3(cos(a1) * r0, 0.0, sin(a1) * r0)
		var p2 := Vector3(cos(a1) * r1, 0.0, sin(a1) * r1)
		var p3 := Vector3(cos(a0) * r1, 0.0, sin(a0) * r1)
		for v in [p0, p2, p1, p0, p3, p2]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v.x, v.z))
			st.add_vertex(v)
	return st.commit()

func _mesh_node(parent: Node, mesh: Mesh, mat: Material, pos: Vector3, shadow: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## Central stepped dais from the reference: three round steel tiers with brass nosings and glowing gold edges, a
## gold-trimmed stair block at the front, and gold / cyan rings with spokes inlaid in the floor around it.
## Collision is one gentle cone ramp (the player walks up the steps; there is no step-up in player.gd).
func _build_pedestal(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.scale = Vector3.ONE * treasure_room_scale
	add_child(root)
	var pb := StaticBody3D.new()
	pb.name = "PedestalCollision"
	root.add_child(pb)
	var cs := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for i in 32:
		var a := TAU * float(i) / 32.0
		pts.append(Vector3(cos(a) * DAIS_FOOT_R, 0.0, sin(a) * DAIS_FOOT_R))
		pts.append(Vector3(cos(a) * DAIS_TOP_R, PEDESTAL_TOP, sin(a) * DAIS_TOP_R))
	shape.points = pts
	cs.shape = shape
	pb.add_child(cs)
	for t in [[3.0, 0.16], [2.55, 0.32], [2.1, 0.48]]:
		var r: float = t[0]
		var top: float = t[1]
		var cm := CylinderMesh.new()
		cm.top_radius = r
		cm.bottom_radius = r
		cm.height = top
		cm.radial_segments = 96
		cm.rings = 1
		_mesh_node(root, cm, mats.wall_dark, Vector3(0.0, top * 0.5, 0.0), true)
		var nose := TorusMesh.new()
		nose.inner_radius = r - 0.07
		nose.outer_radius = r + 0.015
		nose.rings = 96
		nose.ring_segments = 8
		_mesh_node(root, nose, mats.brass_plain, Vector3(0.0, top - 0.02, 0.0))
		_mesh_node(root, _ring_mesh(r - 0.17, r - 0.12), mats.glow_gold, Vector3(0.0, top + 0.003, 0.0))
	# top: brass ring, cyan circuit ring, bolted plate
	_mesh_node(root, _ring_mesh(1.86, 1.98), mats.brass_plain, Vector3(0.0, PEDESTAL_TOP + 0.004, 0.0))
	_mesh_node(root, _ring_mesh(1.55, 1.59), mats.glow_cyan, Vector3(0.0, PEDESTAL_TOP + 0.005, 0.0))
	for k in 16:
		var a := TAU * float(k) / 16.0
		var bolt := CylinderMesh.new()
		bolt.top_radius = 0.035
		bolt.bottom_radius = 0.04
		bolt.height = 0.03
		bolt.radial_segments = 6
		_mesh_node(root, bolt, mats.brass_plain, Vector3(cos(a) * 1.72, PEDESTAL_TOP + 0.015, sin(a) * 1.72))
	# front stair block (toward the entry), gold-trimmed like the reference
	for k in 3:
		var h := 0.16 * float(k + 1)
		var z0 := 3.05 - 0.42 * float(k)
		var z1 := 2.0 - 0.3 * float(k)
		var blk := _mesh_node(root, _box(Vector3(1.5, h, z0 - z1)), mats.wall_dark, Vector3(0.0, h * 0.5, (z0 + z1) * 0.5), true)
		blk.name = "DaisStep%d" % k
		_mesh_node(root, _box(Vector3(1.56, 0.04, 0.07)), mats.brass_plain, Vector3(0.0, h - 0.02, z0 - 0.02))
		_mesh_node(root, _box(Vector3(1.4, 0.008, 0.03)), mats.glow_gold, Vector3(0.0, h + 0.004, z0 - 0.1))
		for e in [-1.0, 1.0]:
			_mesh_node(root, _box(Vector3(0.06, h + 0.02, z0 - z1)), mats.brass_plain, Vector3(float(e) * 0.78, h * 0.5, (z0 + z1) * 0.5))
	# floor inlay rings + spokes round the dais
	_mesh_node(root, _ring_mesh(3.3, 3.38), mats.glow_gold, Vector3(0.0, 0.012, 0.0))
	_mesh_node(root, _ring_mesh(3.38, 3.6), mats.brass_plain, Vector3(0.0, 0.01, 0.0))
	_mesh_node(root, _ring_mesh(4.02, 4.07), mats.glow_cyan, Vector3(0.0, 0.012, 0.0))
	_mesh_node(root, _ring_mesh(4.5, 4.56), mats.glow_gold, Vector3(0.0, 0.012, 0.0))
	_mesh_node(root, _ring_mesh(4.56, 4.68), mats.brass_plain, Vector3(0.0, 0.01, 0.0))
	for k in 16:
		var a := TAU * float(k) / 16.0 + TAU / 32.0
		var sp := _mesh_node(root, _box(Vector3(0.06, 0.014, 0.9)), mats.brass_plain, Vector3(cos(a) * 4.05, 0.011, sin(a) * 4.05))
		sp.rotation.y = atan2(cos(a), sin(a))
	for k in 4:
		var a := TAU * float(k) / 4.0 + PI * 0.25
		var dl := _mesh_node(root, _box(Vector3(0.05, 0.014, 1.3)), mats.glow_gold, Vector3(cos(a) * 5.33, 0.013, sin(a) * 5.33))
		dl.rotation.y = atan2(cos(a), sin(a))
	# overhead lamp housing for the light shaft on the cache
	var lamp_y := 8.45 * vault_car_scale / treasure_room_scale
	var hous := CylinderMesh.new()
	hous.top_radius = 0.22
	hous.bottom_radius = 0.42
	hous.height = 0.3
	hous.radial_segments = 16
	_mesh_node(root, hous, mats.brass_plain, Vector3(0.0, lamp_y + 0.1, 0.0))
	var lens := CylinderMesh.new()
	lens.top_radius = 0.36
	lens.bottom_radius = 0.36
	lens.height = 0.02
	lens.radial_segments = 16
	_mesh_node(root, lens, mats.glow_warm, Vector3(0.0, lamp_y - 0.05, 0.0))
	return root

func _box(size: Vector3) -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = size
	return bm

# ---------------------------------------------------------------- mini lockers

func _build_lockers() -> void:
	var s := vault_car_scale
	var n := 0
	for slot in _used_slots:
		var d: Dictionary = slot
		var side := float(d["side"])
		var lk: Node3D = LockerScript.new()
		n += 1
		lk.name = "MiniLocker%02d" % n
		lk.set("locker_number", n)
		lk.set("min_credits", mini_locker_min_credits)
		lk.set("max_credits", mini_locker_max_credits)
		lk.set("potion_chance", mini_locker_potion_chance)
		lk.set("interact_range", locker_interact_range)
		lk.set("mats", mats)
		lk.set("font", project_font)
		lk.position = Vector3(side * (VaultBuilder.HW - 0.06) * s, VaultBuilder.LOCKER_Y, float(d["z"]) * s)
		lk.rotation.y = PI * 0.5 if side < 0.0 else -PI * 0.5
		add_child(lk)
		lk.connect("opened_locker", _on_locker_opened)
		lockers.append(lk)

func _nearest_locker() -> Node3D:
	if player == null:
		return null
	var best: Node3D = null
	var bd := INF
	for lk in lockers:
		if not is_instance_valid(lk) or bool(lk.get("is_open")):
			continue
		var d := float(lk.call("distance_to", player.global_position))
		if d <= locker_interact_range and d < bd:
			best = lk
			bd = d
	return best

func _on_locker_opened(_locker: Node3D, amount: int) -> void:
	lockers_opened += 1
	_play_chime()
	_show_pickup("+%d DATA CHIPS" % amount)
	_near_chest = -2
	_near_locker = null
	_update_counter()

# ---------------------------------------------------------------- chests

## Extra reach when treasure_room_scale > 1 (the pedestal is wider, so the player stands farther from the chest).
func _vault_reach_bonus() -> float:
	return maxf(0.0, (treasure_room_scale - 1.0) * 2.6)

func _nearest_closed_chest() -> int:
	if player == null:
		return -1
	for i in chests.size():
		var c: Dictionary = chests[i]
		if int(c["state"]) != 0:
			continue
		var cp: Vector3 = c["pos"]
		if Vector2(player.global_position.x - cp.x, player.global_position.z - cp.z).length() <= chest_interact_range + _vault_reach_bonus():
			return i
	return -1

func _open_chest(idx: int) -> void:
	var c: Dictionary = chests[idx]
	var pos: Vector3 = c["pos"]
	var inward: Vector3 = c["inward"]
	var root := c["root"] as Node3D
	if bool(c["mimic"]):
		_reveal_mimic(idx)
		return
	c["state"] = 1
	var lid := c["lid"] as Node3D
	if lid != null:
		create_tween().tween_property(lid, "rotation:x", deg_to_rad(-110.0), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		var tw := create_tween()
		tw.tween_property(root, "scale", root.scale * 1.15, 0.1)
		tw.tween_property(root, "scale", root.scale, 0.15)
	_grant_reward(pos + Vector3(0.0, 1.0, 0.0) + inward * 0.4, "")
	if randf() < chest_relic_chance and get_node_or_null("/root/Relics") != null:
		get_node("/root/Relics").call("drop_chest_relic", pos)
	chests_resolved += 1
	_update_counter()
	_try_unlock()

func _reveal_mimic(idx: int) -> void:
	var c: Dictionary = chests[idx]
	if int(c["state"]) != 0:
		return
	c["mimic"] = true
	c["state"] = 2
	_show_banner("IT'S A MIMIC!")
	var root := c["root"] as Node3D
	if is_instance_valid(root):
		root.queue_free()
	var m := _spawn_mimic(c["pos"], c["inward"])
	m.set_meta("chest_idx", idx)

func _play_chime() -> void:
	var chip_script: GDScript = load(DataChips.PICKUP_SCRIPT_PATH)
	var ap := AudioStreamPlayer.new()
	ap.stream = chip_script.call("_make_chime")
	ap.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	ap.volume_db = -3.0
	add_child(ap)
	ap.finished.connect(ap.queue_free)
	ap.play()

func _spawn_mimic(pos: Vector3, inward: Vector3) -> Node3D:
	var e: Node3D = MimicScript.new()
	e.set("player", player)
	e.set("hp", mimic_max_hp)
	e.set("start_ambush", true)
	e.set("move_speed", mimic_move_speed)
	e.set("lunge_speed", mimic_lunge_speed)
	e.set("lunge_cooldown", mimic_attack_cooldown)
	e.set("max_hp", mimic_max_hp)
	e.set("model_scale", mimic_scale)
	e.set("ground_fn", Callable(self, "_ground_height"))
	e.set("field_x_limit", (VaultBuilder.HW - 1.0) * vault_car_scale)
	e.set("field_z_min", (VaultBuilder.Z_MIN + 2.2) * vault_car_scale)
	e.set("field_z_max", (VaultBuilder.Z_MAX - 0.8) * vault_car_scale)
	e.position = pos
	e.rotation.y = atan2(inward.x, inward.z)
	e.name = "enemy_treasure_mimic"
	add_child(e)
	e.connect("defeated", _on_enemy_defeated)
	e.connect("hit_player", _on_enemy_hit_player)
	enemies.append(e)
	_gfx_mimic(e)
	return e

func _spawn_chip_burst(origin: Vector3, count: int) -> void:
	for i in count:
		var chip := Node3D.new()
		chip.set_script(load(DataChips.PICKUP_SCRIPT_PATH))
		chip.set("magnet_radius", DataChips.chip_magnet_radius)
		chip.set("is_magenta", i % 2 == 1)
		add_child(chip)
		var ang := randf() * TAU
		chip.global_position = origin + Vector3(cos(ang) * 0.3, 0.1, sin(ang) * 0.3)
		chip.set("burst_velocity", Vector3(cos(ang) * randf_range(1.2, 3.2), randf_range(2.4, 4.2), sin(ang) * randf_range(1.2, 3.2)))

func _on_enemy_defeated(e: Node3D) -> void:
	if e.has_meta("chest_idx"):
		var c: Dictionary = chests[int(e.get_meta("chest_idx"))]
		c["state"] = 3
		chests_resolved += 1
		_spawn_chip_burst(e.global_position + Vector3(0.0, 0.5, 0.0), mimic_bonus_chips)
		_grant_reward(e.global_position + Vector3(0.0, 1.0, 0.0), "MIMIC SLAIN // ")
	_update_counter()
	_try_unlock()

func _on_enemy_hit_player(source: Node3D) -> void:
	if is_exiting or player == null or PlayerHealth.is_dead:
		return
	var dmg := 10.0
	var d = source.get("contact_damage")
	if d != null:
		dmg = float(d)
	if not PlayerHealth.damage(dmg):
		return
	_show_banner("HIT // -%d HP" % int(dmg))
	var away := player.global_position - source.global_position
	away.y = 0.0
	if away.length_squared() > 0.0001:
		player.velocity += away.normalized() * 5.0
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)

func _threats_left() -> int:
	var n := 0
	for e in enemies:
		if is_instance_valid(e) and bool(e.get("alive")):
			n += 1
	return n

# ---------------------------------------------------------------- exit (the vault door)

func _build_exit() -> void:
	exit_trigger = hall_out.get("exit_trigger") as Area3D
	exit_blocker = hall_out.get("exit_blocker") as StaticBody3D
	var anchor := hall_out.get("exit_anchor") as Node3D
	if anchor == null:
		anchor = self
	exit_title = Label3D.new()
	exit_title.position = Vector3(0.0, 0.55, 0.0)
	exit_title.pixel_size = 0.0062
	exit_title.modulate = Color(2.6, 0.3, 0.25)
	exit_title.outline_modulate = Color(0.4, 0.03, 0.03)
	exit_title.text = "EXIT"
	exit_title.font_size = 124
	exit_title.outline_size = 14
	if project_font != null:
		exit_title.font = project_font
	anchor.add_child(exit_title)
	exit_sub_label = Label3D.new()
	exit_sub_label.position = Vector3(0.0, -0.1, 0.05)
	exit_sub_label.pixel_size = 0.0042
	exit_sub_label.modulate = Color(2.2, 1.6, 0.5)
	exit_sub_label.text = "LOCKED // OPEN THE VAULT CACHE"
	exit_sub_label.font_size = 44
	if project_font != null:
		exit_sub_label.font = project_font
	anchor.add_child(exit_sub_label)

func _unlock_exit() -> void:
	exit_locked = false
	if exit_blocker != null:
		exit_blocker.queue_free()
		exit_blocker = null
	if exit_title != null:
		exit_title.modulate = Color(0.5, 2.4, 0.9)
		exit_title.outline_modulate = Color(0.02, 0.3, 0.1)
	_open_vault_door()
	_set_prompt("WALK THROUGH THE OPEN VAULT DOOR")
	_show_banner("EXIT UNLOCKED // VAULT DOOR OPENING")
	_update_counter()

## Unwinds the handwheel (gears turn with it), pulls the locking bolts in, then swings the door open on its hinge.
func _open_vault_door() -> void:
	if _door_opened:
		return
	_door_opened = true
	var wheel := hall_out.get("door_wheel") as Node3D
	var pivot := hall_out.get("door_pivot") as Node3D
	if wheel == null or pivot == null:
		return
	var tw := create_tween()
	tw.tween_property(wheel, "rotation:z", wheel.rotation.z - TAU * 1.25, 1.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var gi := 0
	for g in hall_out.get("door_gears", []):
		var gear := g as Node3D
		create_tween().tween_property(gear, "rotation:z", gear.rotation.z + (TAU * 2.0 if gi % 2 == 0 else -TAU * 2.6), 1.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		gi += 1
	tw.tween_callback(_retract_bolts)
	tw.tween_interval(0.45)
	tw.tween_property(pivot, "rotation:y", deg_to_rad(-96.0), 2.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	var tl := hall_out.get("tunnel_light") as OmniLight3D
	if tl != null:
		create_tween().tween_property(tl, "light_energy", 2.2, 2.4).set_delay(1.7)
	var tg := hall_out.get("tunnel_glow") as ShaderMaterial
	if tg != null:
		create_tween().tween_method(func(v: float) -> void: tg.set_shader_parameter("power", v), 0.25, 0.8, 2.4).set_delay(1.7)

func _retract_bolts() -> void:
	for b in hall_out.get("door_bolts", []):
		var slide := b as Node3D
		create_tween().tween_property(slide, "position:x", -0.45, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func _try_unlock() -> void:
	if exit_locked and chests_resolved >= chests.size() and _threats_left() == 0:
		_unlock_exit()

func _update_counter() -> void:
	var lk := "LOCKERS %d/%d" % [lockers_opened, lockers.size()]
	if counter_label != null:
		if not exit_locked:
			counter_label.text = ""
			counter_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.5))
		else:
			counter_label.text = ("EXIT LOCKED // OPEN THE VAULT CACHE | THREATS %d | %s" if _helpers_on() else "EXIT LOCKED | THREATS %d | %s") % [_threats_left(), lk]
	if exit_sub_label != null:
		exit_sub_label.text = "LEAVE THE VAULT" if not exit_locked else "LOCKED // OPEN THE VAULT CACHE"

# ---------------------------------------------------------------- HUD

func _style_label(l: Label, size: int, col: Color, outline: Color) -> void:
	if project_font != null:
		l.add_theme_font_override("font", project_font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", outline)
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _make_label(top: float, bottom: float, size: int, col: Color, outline: Color, preset: int) -> Label:
	var l := Label.new()
	l.set_anchors_preset(preset)
	l.offset_left = -520.0
	l.offset_right = 520.0
	l.offset_top = top
	l.offset_bottom = bottom
	_style_label(l, size, col, outline)
	hud.add_child(l)
	return l

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.name = "TreasureHUD"
	hud.layer = 6
	add_child(hud)
	entry_flash = ColorRect.new()
	entry_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	entry_flash.color = Color(0, 0, 0, 0)
	entry_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(entry_flash)
	counter_label = _make_label(40.0, 100.0, 28, Color(1.0, 0.9, 0.5), Color(0.18, 0.1, 0.02), Control.PRESET_CENTER_TOP)
	counter_label.modulate.a = 0.0
	get_tree().process_frame.connect(_exit_text_tick)
	prompt_label = _make_label(-230.0, -170.0, 26, Color(1.0, 0.8, 0.3), Color(0.15, 0.08, 0.02), Control.PRESET_CENTER_BOTTOM)
	banner_label = _make_label(-180.0, -120.0, 38, Color(1.0, 0.95, 0.7), Color(0.25, 0.14, 0.02), Control.PRESET_CENTER)
	banner_label.modulate.a = 0.0
	hit_label = _make_label(-80.0, -30.0, 34, Color(1.0, 0.85, 0.4), Color(0.2, 0.05, 0.0), Control.PRESET_CENTER)
	hit_label.text = "HIT"
	hit_label.offset_left = -100.0
	hit_label.offset_right = 100.0
	hit_label.modulate.a = 0.0
	pickup_label = _make_label(-300.0, -244.0, 36, Color(0.55, 1.0, 1.0), Color(0.0, 0.1, 0.14), Control.PRESET_CENTER_BOTTOM)
	pickup_label.pivot_offset = Vector2(520.0, 28.0)
	pickup_label.modulate.a = 0.0
	complete_label = _make_label(-36.0, 36.0, 34, Color(1.0, 0.97, 0.85), Color(1.0, 0.7, 0.2), Control.PRESET_CENTER)
	complete_label.text = "AREA COMPLETE // LEAVING THE VAULT"
	complete_label.visible = false

## Helper / objective prompt: hidden unless show_helper_prompts (or the ATTACK HINTS cheat) is on.
func _set_prompt(text: String) -> void:
	_set_key_prompt(text if _helpers_on() else "")

## A prompt the player truly needs: always shown.
func _set_key_prompt(text: String) -> void:
	if prompt_label != null:
		prompt_label.text = text

func _helpers_on() -> bool:
	return show_helper_prompts or preload("res://scripts/cheats.gd").cheat_attack_hints

func _show_banner(text: String) -> void:
	if banner_label == null:
		return
	banner_label.text = text
	if banner_tween != null and banner_tween.is_valid():
		banner_tween.kill()
	banner_label.modulate.a = 1.0
	banner_tween = create_tween()
	banner_tween.tween_interval(1.6)
	banner_tween.tween_property(banner_label, "modulate:a", 0.0, 0.5)

# ---------------------------------------------------------------- per-frame / exit flow

func _show_pickup(text: String) -> void:
	if pickup_label == null:
		return
	pickup_label.text = text
	if pickup_tween != null and pickup_tween.is_valid():
		pickup_tween.kill()
	pickup_label.modulate.a = 1.0
	pickup_label.scale = Vector2.ONE * 1.25
	pickup_tween = create_tween()
	pickup_tween.tween_property(pickup_label, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pickup_tween.tween_interval(1.0)
	pickup_tween.tween_property(pickup_label, "modulate:a", 0.0, 0.4)

## Turret heads sweep, pendant lanterns sway gently with the carriage.
func _animate_props() -> void:
	var heads: Array = hall_out.get("turret_heads", [])
	for i in heads.size():
		var h := heads[i] as Node3D
		if h != null:
			h.rotation.y = sin(pulse_time * 0.45 + float(i) * 1.7) * 0.42
	var lanterns: Array = hall_out.get("lanterns", [])
	for i in lanterns.size():
		var l := lanterns[i] as Node3D
		if l != null:
			l.rotation.x = sin(pulse_time * 0.9 + float(i) * 0.8) * 0.022
			l.rotation.z = sin(pulse_time * 0.7 + float(i) * 1.3) * 0.016

func _process(delta: float) -> void:
	pulse_time += delta
	_animate_props()
	if player == null or is_exiting or PlayerHealth.is_dead:
		return
	if not exit_locked and exit_trigger != null and exit_trigger.overlaps_body(player):
		_complete_car()
		return
	for i in chests.size():
		var c: Dictionary = chests[i]
		if int(c["state"]) == 0 and bool(c["mimic"]):
			var cp: Vector3 = c["pos"]
			if Vector2(player.global_position.x - cp.x, player.global_position.z - cp.z).length() <= mimic_detect_range + _vault_reach_bonus():
				_reveal_mimic(i)
				return
	var near := _nearest_closed_chest()
	var near_locker := _nearest_locker()
	if near >= 0 and near_locker != null:
		if float(near_locker.call("distance_to", player.global_position)) < _chest_distance(near):
			near = -1
		else:
			near_locker = null
	for lk in lockers:
		if is_instance_valid(lk):
			lk.call("set_near", lk == near_locker)
	if near != _near_chest or near_locker != _near_locker:
		_near_chest = near
		_near_locker = near_locker
		if near_locker != null:
			_set_key_prompt("PRESS E TO OPEN LOCKER %02d" % int(near_locker.get("locker_number")))
		elif near >= 0:
			_set_key_prompt("PRESS E TO OPEN THE VAULT CACHE")
		elif exit_locked:
			_set_prompt("WALK TO THE VAULT CACHE // MINI LOCKERS PAY DATA CHIPS")
		else:
			_set_prompt("WALK THROUGH THE OPEN VAULT DOOR")

func _chest_distance(idx: int) -> float:
	var cp: Vector3 = chests[idx]["pos"]
	return Vector2(player.global_position.x - cp.x, player.global_position.z - cp.z).length()

func _try_interact() -> void:
	if player == null or is_exiting or PlayerHealth.is_dead:
		return
	if not bool(player.get("controls_enabled")) or bool(player.get("inventory_open")):
		return
	var idx := _nearest_closed_chest()
	var lk := _nearest_locker()
	if lk != null and (idx < 0 or float(lk.call("distance_to", player.global_position)) < _chest_distance(idx)):
		lk.call("open")
		_near_chest = -2 # force the prompt to refresh next frame
		return
	if idx >= 0:
		_open_chest(idx)
		_near_chest = -2 # force the prompt to refresh next frame

func _complete_car() -> void:
	is_exiting = true
	complete_label.visible = false  # AREA COMPLETE text removed
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	if _resolve_next_level_path() == "":
		Engine.set_meta("infinity_train_return_to_hub", true)
	entry_flash.color = Color(1.0, 0.94, 0.75, 0.0)
	var tw := create_tween()
	tw.tween_property(entry_flash, "color:a", 1.0, maxf(exit_transition_delay, 0.15))
	tw.tween_callback(_go_next)

func _resolve_next_level_path() -> String:
	var n := next_level_scene.strip_edges()
	if n == "":
		return ""
	if not n.begins_with("res://"):
		n = "res://scenes/%s%s" % [n, "" if n.ends_with(".tscn") else ".tscn"]
	return n if ResourceLoader.exists(n) else ""

func _go_next() -> void:
	var p := _resolve_next_level_path()
	if p != "":
		SkyrimLoadingViewer.change_scene(p) # 3D loading viewer while the next car loads
	elif hub_scene_path != "" and ResourceLoader.exists(hub_scene_path):
		get_tree().change_scene_to_file(hub_scene_path)

# ---------------------------------------------------------------- Laser Light Blade

func _make_arc_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform float progress = 0.0;
uniform float dir = 1.0;
uniform vec3 tint = vec3(1.0, 0.55, 0.28);
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.x, -p.y);
	float head = dir * mix(-1.45, 1.45, progress);
	float t = (head - a) * dir;
	float mask = step(0.0, t) * (1.0 - smoothstep(0.0, 1.2, t));
	float ring = smoothstep(0.52, 0.64, r) * (1.0 - smoothstep(0.84, 0.97, r));
	float alpha = ring * mask * (1.0 - progress * progress);
	ALBEDO = tint * 2.6; // blend_mix keeps the element color readable on bright floors too
	ALPHA = clamp(alpha, 0.0, 1.0);
}
"""
	return sh

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		_try_interact()
		return
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	var slash_button := MOUSE_BUTTON_RIGHT if click_scheme else MOUSE_BUTTON_LEFT
	if event is InputEventMouseButton and event.pressed and event.button_index == slash_button:
		_try_slash()

func _try_slash() -> void:
	if preload("res://scripts/weapon_archetype_combat.gd").intercept(self): # archetype weapons (weapon_archetypes_manager.gd) fight their own way
		return
	if player == null or is_exiting:
		return
	if not bool(player.get("controls_enabled")) or bool(player.get("is_sitting")) or bool(player.get("inventory_open")):
		return
	if str(player.get("equipped_weapon_id")) == "":
		return
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	if DisplayServer.get_name() != "headless" and not click_scheme and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var now := Time.get_ticks_msec()
	if now < next_slash_time_msec:
		return
	next_slash_time_msec = now + int(maxf(blade_attack_cooldown, 0.05) * 1000.0)
	for i in chests.size():
		var c: Dictionary = chests[i]
		if int(c["state"]) == 0 and bool(c["mimic"]):
			var cp: Vector3 = c["pos"]
			if Vector2(player.global_position.x - cp.x, player.global_position.z - cp.z).length() <= blade_reach + 1.4:
				_reveal_mimic(i)
	player.call("face_camera_forward")
	var spd := maxf(blade_anim_speed, 0.05)
	if blade_anim_names.size() > 0:
		player.call("play_action_clip", StringName(blade_anim_names[combo_index % blade_anim_names.size()]), spd)
	combo_index += 1
	BladeSfx.play_slash(self)
	_spawn_slash_arc(float(player.get("slash_direction")))
	get_tree().create_timer(maxf(blade_hit_delay, 0.0) / spd).timeout.connect(_resolve_slash_hits)

func _resolve_slash_hits() -> void:
	if player == null or not is_inside_tree():
		return
	var facing: Vector3 = player.call("get_facing_direction")
	var origin := player.global_position + Vector3(0.0, 1.0, 0.0)
	var cos_limit := cos(deg_to_rad(SLASH_HALF_ANGLE_DEG))
	var hit_any := false
	for n in get_tree().get_nodes_in_group("blade_target"):
		var t := n as Node3D
		if t == null or not bool(t.get("alive")):
			continue
		var to: Vector3 = (t.call("get_hit_center") as Vector3) - origin
		if absf(to.y) > 1.8:
			continue
		var flat := Vector3(to.x, 0.0, to.z)
		var dist := flat.length()
		if dist - 0.4 > blade_reach:
			continue
		if dist > 0.9 and flat.normalized().dot(facing) < cos_limit:
			continue
		if BladeWall.blocked(self, player, origin, t): # a wall between you and it: the blade cannot reach
			continue
		Elements.blade_hit(t, blade_damage)
		hit_any = true
	if not hit_any and BladeWall.try_bounce(self, player, origin, facing, blade_reach): # swung into a wall: it bounces off
		next_slash_time_msec = maxi(next_slash_time_msec, Time.get_ticks_msec() + int(BladeWall.bounce_lockout * 1000.0))
	if hit_any:
		BladeSfx.play_hit_marker(self)
		if hit_tween != null and hit_tween.is_valid():
			hit_tween.kill()
		hit_label.modulate.a = 1.0
		hit_tween = create_tween()
		hit_tween.tween_property(hit_label, "modulate:a", 0.0, 0.3).set_delay(0.1)
	_update_counter()

var _arc_quad: QuadMesh # shared by every slash arc (perf: no per-swing mesh allocation)

func _spawn_slash_arc(dir_sign: float) -> void:
	var facing: Vector3 = player.call("get_facing_direction")
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.global_position = player.global_position + Vector3(0.0, 1.0, 0.0) + facing * 0.35
	pivot.rotation.y = atan2(-facing.x, -facing.z)
	pivot.rotation.z = float(player.call("get_slash_arc_roll"))
	var mi := MeshInstance3D.new()
	if _arc_quad == null:
		_arc_quad = QuadMesh.new()
		_arc_quad.size = Vector2(4.4, 4.4)
	var mat := ShaderMaterial.new()
	mat.shader = arc_shader
	mat.set_shader_parameter("dir", dir_sign)
	mat.set_shader_parameter("tint", Elements.slash_tint())
	mat.set_shader_parameter("progress", 0.0)
	mi.mesh = _arc_quad
	mi.material_override = mat
	mi.rotation.x = -PI * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi)
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("progress", v), 0.0, 1.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN) # keeps pace with the blade
	tw.tween_callback(pivot.queue_free)

## The guaranteed payout, for a real chest AND for a beaten Mimic: treasure_payout_chips Data Chips (counter pulses) plus
## treasure_equipment_pieces random-rarity equipment pieces (each is armor or a weapon, 50/50).
func _grant_reward(at: Vector3, prefix: String) -> void:
	DataChips.add(treasure_payout_chips)
	_play_chime()
	var got: Array[String] = []
	for _a in treasure_equipment_pieces:
		var label := _drop_equipment(at)
		if label != "":
			got.append(label)
	var sm := get_node_or_null("/root/ShopManager")
	if sm != null and sm.has_method("try_bonus_weapon_drop"): # 25% extra weapon from the full drop pool
		var bonus: Dictionary = sm.call("try_bonus_weapon_drop", self, at + Vector3(0.9, 0.0, 0.0), "chest")
		if not bonus.is_empty():
			got.append("%s %s" % [ItemRarity.name_of(int(bonus.get("rarity", 0))).to_upper(), str(bonus.get("name", "WEAPON")).to_upper()])
	_show_banner("%s+%d DATA CHIPS%s" % [prefix, treasure_payout_chips, "" if got.is_empty() else " // " + " + ".join(got)])

func _drop_equipment(at: Vector3) -> String:
	var sm := get_node_or_null("/root/ShopManager")
	if sm == null:
		return ""
	var item: Dictionary = {}
	if randf() < 0.5 and sm.has_method("roll_weapon_item"):
		item = sm.call("roll_weapon_item")
	if item.is_empty() and sm.has_method("roll_armor_item"):
		item = sm.call("roll_armor_item")
	if item.is_empty():
		return ""
	ItemPickup.spawn(self, at, item)
	return "%s %s" % [ItemRarity.name_of(int(item.get("rarity", 0))).to_upper(), str(item.get("name", "ITEM")).to_upper()]

# EXIT LOCKED text stays hidden; it only flashes when the player walks up to the locked exit.
@export_group("Exit Banners")
@export var exit_locked_text_hold: float = 1.2
@export var exit_locked_text_fade: float = 0.6
@export var exit_attempt_distance: float = 1.6
@export var exit_attempt_half_width: float = 2.6
var _exit_text_timer: float = 0.0
var _exit_was_near: bool = false

func _exit_text_tick() -> void:
	if counter_label == null or not is_instance_valid(counter_label):
		return
	if not counter_label.text.begins_with("EXIT") or not exit_locked:
		counter_label.modulate.a = 1.0 if counter_label.text != "" and not counter_label.text.begins_with("EXIT") else 0.0
		return
	var near := false
	var ref: Node3D = exit_blocker if is_instance_valid(exit_blocker) else exit_trigger
	if ref != null and player != null and is_instance_valid(player) and ref.is_inside_tree():
		var lp := ref.to_local(player.global_position)
		near = absf(lp.z) < exit_attempt_distance + 0.3 and absf(lp.x) < exit_attempt_half_width
	if near and not _exit_was_near:
		_exit_text_timer = exit_locked_text_hold + exit_locked_text_fade
	_exit_was_near = near
	_exit_text_timer = maxf(_exit_text_timer - get_process_delta_time(), 0.0)
	counter_label.modulate.a = clampf(_exit_text_timer / maxf(exit_locked_text_fade, 0.01), 0.0, 1.0)

# ---------------------------------------------------------------- Graphics Pass (visual only)

@export_group("Graphics Pass")
## Master switch for every Graphics Pass layer in this car (tier 0 = off as well).
@export var graphics_pass_enabled: bool = true
## 0 off, 1 low, 2 medium, 3 high.
@export_range(0, 3) var graphics_quality_tier: int = 2
## Strength of the per-car colour grade (cool shadows, gold highlights).
@export_range(0.0, 1.0, 0.05) var color_grade_strength: float = 0.7
## Multiplier for the dais spotlight shaft and lantern light cones.
@export_range(0.0, 1.5, 0.05) var god_ray_strength: float = 0.6
## Multiplier for glow lights cast by emissive trims and the vault door.
@export_range(0.0, 2.0, 0.05) var emissive_fake_light_strength: float = 0.5
## Multiplier for the gold-dust particle layer.
@export_range(0.0, 3.0, 0.05) var ambient_particle_amount: float = 1.0
## Multiplier for spilled coins and other procedural floor detail.
@export_range(0.0, 3.0, 0.05) var procedural_detail_density: float = 1.0
## Volumetric haze in the vault hall (Forward+ only): lets the dais spotlight and lantern cones read as light shafts.
@export_range(0.0, 0.05, 0.0005) var vault_fog_density: float = 0.007
## Seed for the coin scatter.
@export var procedural_seed: int = 1337
## Enemy look strength (Treasure Mimic): rim light and emissive scale.
@export_range(0.0, 2.0, 0.05) var enemy_rim_strength: float = 0.5
@export_range(0.0, 3.0, 0.05) var enemy_emissive_scale: float = 1.3

func _gfx_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c):
		return
	var env: Environment = null
	var key: DirectionalLight3D = null
	for n in get_children():
		if n is WorldEnvironment:
			env = (n as WorldEnvironment).environment
		elif n is DirectionalLight3D and key == null:
			key = n as DirectionalLight3D
	if env != null and GKit.SDK.forward_plus() and vault_fog_density > 0.0:
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = vault_fog_density
		env.volumetric_fog_albedo = Color(0.92, 0.84, 0.68)
		env.volumetric_fog_anisotropy = 0.6
		env.volumetric_fog_length = 70.0
		env.volumetric_fog_ambient_inject = 0.15
	GKit.apply_world(self, c, env, key, {
		"brightness": 1.0, "contrast": 1.1, "saturation": 1.1,
		"shadow": Color(0.8, 0.92, 1.12), "high": Color(1.1, 1.0, 0.84),
		"glow_cap": 6.0, "god_ray": 1.3, "fog_mul": 1.0})
	if env != null:
		env.glow_intensity = minf(env.glow_intensity, 0.6)
		env.glow_hdr_threshold = maxf(env.glow_hdr_threshold, 1.2)
	# The shaft over the dais keeps its shadow (cone through the haze); extra local lights lose theirs past the budget.
	GKit.cap_shadowed_lights(c, self)
	# Dais, chest and consoles outside the shader-built hall: PBR layers (the hall already has its own plate-steel / brass maps).
	GKit.dress_meshes(self, c, self, PackedStringArray(["VaultHall"]), 40)
	# Gold dust drifting in the lantern light (an addition to the existing dust motes).
	GKit.ambient_particles(player, c, {"name": "GPGoldDust", "amount": 140, "extents": Vector3(6.0, 3.0, 10.0),
		"size": 0.028, "lifetime": 10.0, "color": Color(1.0, 0.84, 0.5, 0.5), "additive": true,
		"velocity": Vector3(0.0, 0.02, 0.0), "turbulence": 0.3, "range": 35.0})
	if exit_trigger != null and is_instance_valid(exit_trigger) and exit_trigger.is_inside_tree():
		GKit.fake_glow(self, c, exit_trigger.global_position + Vector3(0.0, 1.4, 1.6), Color(0.3, 0.92, 1.0), 0.8, 5.0, 0.3)
	_gfx_coins(c)

## Spilled gold coins along the deposit-box walls (one MultiMesh, visual only, kept off the dais, the aisle and the exit).
func _gfx_coins(c: Dictionary) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var s := vault_car_scale
	var k := GKit.make_sdk(self, c)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.82, 0.6, 0.2)
	gold.metallic = 1.0
	gold.roughness = 0.38
	GKit._pbr_apply(k, gold, "painted_metal", {"uv": 4.0, "alb": 0.3, "bump": 0.3, "chip": 0.0, "ao": 0.0, "rough": 0.38})
	var coin := CylinderMesh.new()
	coin.top_radius = 0.032
	coin.bottom_radius = 0.032
	coin.height = 0.006
	coin.radial_segments = 14
	coin.rings = 1
	var hw := VaultBuilder.HW * s
	var area := Rect2(-hw + 0.8, (VaultBuilder.Z_MIN + 3.5) * s, hw * 2.0 - 1.6, (VaultBuilder.Z_MAX - VaultBuilder.Z_MIN - 7.0) * s)
	var dais_c := Vector2(_vault_center.x, _vault_center.z)
	var keep := func(lp: Vector3) -> bool:
		return absf(lp.x) > 3.4 * s and Vector2(lp.x, lp.z).distance_to(dais_c) > 5.0 * s
	var mm := GKit.scatter(self, c, coin, gold, area, 70, procedural_seed + 5, 1.0, 2.0, Vector2(0.8, 1.2), keep, false, 0.25)
	if mm != null:
		mm.name = "GPSpilledCoins"

## Treasure Mimic: plated-armor PBR, gold rim light, hotter emissive eyes/seams, a few capped gold sparks.
func _gfx_mimic(e: Node3D) -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c):
		return
	GKit.apply_enemy_look(e, c, "enemy_armor", Color(1.0, 0.78, 0.3), {"kind": "sparks", "color": Color(1.0, 0.8, 0.3)})
