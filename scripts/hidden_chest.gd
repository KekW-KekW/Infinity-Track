extends Node3D
## A small hidden chest tucked away in a car. Walk up and press E: it drops one random-rarity armor piece or weapon
## (ShopManager.roll_armor_item / roll_weapon_item, 50/50) as a world pickup. Rolled with the HIDDEN-CHEST odds
## (ItemRarity.hidden_weight_*: more Common/Uncommon/Rare, fewer Epic/Legendary than normal; the Lucky cheat still overrides).
## Half the size of the Treasure car's chest (that one is scaled 1.6; this one 0.8).
## Spawn:  HiddenChest.spawn(car_node, Vector3(x, 0, z), yaw)
## It finds the player via the parent's `player` property (or a child named "Player") and shows its own floating prompt.
## A faint light-purple essence (wisps, motes, soft glow) drifts off it until it is opened; tune it under "Purple Essence".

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

@export_group("Purple Essence")
## Light-purple essence drifting off the chest. Chests are spawned from code, so edit the defaults here and every car picks them up.
@export var essence_enabled: bool = true
@export var essence_color: Color = Color(0.78, 0.64, 1.0)
## Overall brightness of the wisps, motes, glow and light together (0 = invisible).
@export_range(0.0, 4.0, 0.05) var essence_intensity: float = 1.0
## How much the essence covers what is behind it: 0 = pure glow (washes out to white on pale floors), 1 = solid colour.
@export_range(0.0, 1.0, 0.01) var essence_body: float = 0.8
## Number of tall drifting wisps alive at once.
@export_range(0, 40) var essence_wisp_count: int = 9
## Number of tiny sparkling motes alive at once.
@export_range(0, 60) var essence_mote_count: int = 10
## How high the essence drifts above the chest before it fades (metres).
@export var essence_rise_height: float = 1.1
## Seconds one wisp lives; longer = slower, lazier drift.
@export var essence_lifetime: float = 3.2
## Height of one wisp (metres); its width is half of this.
@export var essence_wisp_size: float = 0.55
## How much the wisps curl sideways as they rise.
@export_range(0.0, 1.5, 0.05) var essence_sway: float = 0.55
## Diameter of the soft glow hovering over the lid (metres).
@export var essence_glow_size: float = 1.0
## Brightness of that glow relative to essence_intensity.
@export_range(0.0, 1.0, 0.01) var essence_glow_strength: float = 0.3
## How strongly the glow breathes in and out (0 = steady).
@export_range(0.0, 1.0, 0.01) var essence_glow_pulse: float = 0.35
## Faint lavender light cast on the floor around the chest.
@export var essence_light_energy: float = 0.3
@export var essence_light_range: float = 2.2
## Seconds the essence takes to fade away once the chest is opened.
@export var essence_fade_time: float = 1.4
@export_group("")

var spawn_area: Rect2 = Rect2()
var opened: bool = false
var _body: StaticBody3D
var _player: Node3D
var _lid: Node3D
var _visual: Node3D
var _prompt: Label3D
var _essence: Node3D
var _essence_light: OmniLight3D
var _essence_mats: Array[ShaderMaterial] = []
var _essence_emitters: Array[GPUParticles3D] = []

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
	_build_essence()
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
	_release_essence()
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
	var sm := get_node_or_null("/root/ShopManager")
	if sm != null and sm.has_method("try_bonus_weapon_drop"): # 25% extra weapon from the full drop pool
		sm.call("try_bonus_weapon_drop", get_parent(), global_position + Vector3(0.8, 0.8, 0.0), "hidden_chest")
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

# ---------------------------------------------------------------- purple essence

## Shared by both essence shaders: camera-facing quad that keeps its own scale, a per-particle seed, and a soft fade where
## the quad meets the floor or the chest so nothing shows a hard cut line. Blending is glow plus a little cover (`body`),
## so the purple still reads on pale floors (snow, tiles) instead of washing out to white.
const ESSENCE_SHADER_HEAD := """shader_type spatial;
render_mode blend_premul_alpha, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.78, 0.64, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float body = 0.8;
uniform float soft_edge = 0.18;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
varying float v_seed;

void vertex() {
	v_seed = INSTANCE_CUSTOM.z * 37.0;
	mat4 m = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	m = m * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * m;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

float soft_depth(vec2 screen_uv, mat4 inv_proj, float frag_z) {
	float d = textureLod(depth_tex, screen_uv, 0.0).r;
	vec4 behind = inv_proj * vec4(screen_uv * 2.0 - 1.0, d, 1.0);
	behind.xyz /= behind.w;
	return clamp(1.0 - smoothstep(behind.z + soft_edge, behind.z, frag_z), 0.0, 1.0);
}
"""

## A tall tendril that thins toward its tip and curls sideways as it climbs.
const ESSENCE_WISP_SHADER := ESSENCE_SHADER_HEAD + """
uniform float sway = 0.55;

float ess_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float ess_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(ess_hash(i), ess_hash(i + vec2(1.0, 0.0)), f.x), mix(ess_hash(i + vec2(0.0, 1.0)), ess_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float up = 1.0 - UV.y; // 0 at the foot of the wisp, 1 at its tip
	float t = TIME * 0.35;
	float bend = (ess_noise(vec2(v_seed, up * 2.2 - t)) - 0.5) * sway * up;
	bend += (ess_noise(vec2(v_seed + 9.0, up * 5.0 - t * 1.7)) - 0.5) * sway * 0.35 * up;
	float x = abs(UV.x - 0.5 + bend) * 2.0;
	float core = smoothstep(mix(0.42, 0.1, up), 0.0, x);
	float ends = smoothstep(0.0, 0.22, up) * smoothstep(1.0, 0.45, up);
	float breakup = mix(0.5, 1.0, ess_noise(vec2(UV.x * 3.0 + v_seed, up * 4.0 - t * 2.0)));
	float a = core * core * ends * breakup * COLOR.a * soft_depth(SCREEN_UV, INV_PROJECTION_MATRIX, VERTEX.z);
	ALBEDO = tint.rgb * intensity * a;
	ALPHA = a * body * min(intensity, 1.0);
}
"""

## A round soft glow that breathes; used for the motes and for the halo over the lid.
const ESSENCE_GLOW_SHADER := ESSENCE_SHADER_HEAD + """
uniform float pulse = 0.0;

void fragment() {
	float a = smoothstep(1.0, 0.0, length(UV - vec2(0.5)) * 2.0);
	float breathe = 1.0 - pulse * (0.5 + 0.5 * sin(TIME * 1.3 + v_seed));
	a = a * a * a * breathe * COLOR.a * soft_depth(SCREEN_UV, INV_PROJECTION_MATRIX, VERTEX.z);
	ALBEDO = tint.rgb * intensity * a;
	ALPHA = a * body * min(intensity, 1.0);
}
"""

func _essence_material(code: String, strength: float) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("tint", essence_color)
	m.set_shader_parameter("intensity", strength)
	m.set_shader_parameter("body", essence_body)
	_essence_mats.append(m)
	return m

## Slow upward drift with a gentle turbulent wander; each particle fades in, lingers, and fades out.
func _essence_process(rise_speed: float, extents: Vector3, scale_min: float, scale_max: float, wander: float) -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = extents
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = rise_speed * 0.7
	pm.initial_velocity_max = rise_speed * 1.15
	pm.gravity = Vector3.ZERO
	pm.scale_min = scale_min
	pm.scale_max = scale_max
	# Random per-particle value the shaders read as a seed (INSTANCE_CUSTOM.z).
	pm.anim_offset_min = 0.0
	pm.anim_offset_max = 1.0
	pm.turbulence_enabled = wander > 0.0
	pm.turbulence_noise_strength = wander
	pm.turbulence_noise_scale = 2.5
	pm.turbulence_noise_speed = Vector3(0.0, 0.15, 0.0)
	pm.turbulence_influence_min = 0.03
	pm.turbulence_influence_max = 0.09
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.65))
	grow.add_point(Vector2(1.0, 1.0))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	pm.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.22, 0.6, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	return pm

func _essence_emitter(count: int, life: float, quad: Vector2, anchor_foot: bool, mat: ShaderMaterial, pm: ParticleProcessMaterial) -> void:
	if count <= 0:
		return
	var qm := QuadMesh.new()
	qm.size = quad
	if anchor_foot:
		qm.center_offset = Vector3(0.0, quad.y * 0.5, 0.0)
	qm.material = mat
	var p := GPUParticles3D.new()
	p.amount = count
	p.lifetime = maxf(life, 0.2)
	p.preprocess = p.lifetime # already drifting when the car loads
	p.randomness = 0.7
	p.local_coords = true # follows the chest when it relocates to its random spot
	p.process_material = pm
	p.draw_pass_1 = qm
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var reach := essence_rise_height + essence_wisp_size + 1.0
	p.visibility_aabb = AABB(Vector3(-1.5, -0.5, -1.5), Vector3(3.0, reach + 0.5, 3.0))
	_essence.add_child(p)
	_essence_emitters.append(p)

func _build_essence() -> void:
	if not essence_enabled or essence_intensity <= 0.0:
		return
	_essence = Node3D.new()
	_essence.name = "Essence"
	# Sits on the lid: the part of the chest that still shows when it is sunk into the floor.
	_essence.position = Vector3(0.0, CHEST_HEIGHT, 0.0)
	add_child(_essence)
	var life := maxf(essence_lifetime, 0.2)
	var footprint := Vector3(0.5, 0.03, 0.32) * CHEST_SCALE
	# Wisps: tall curling tendrils rising off the lid.
	var wisp_mat := _essence_material(ESSENCE_WISP_SHADER, essence_intensity * 0.55)
	wisp_mat.set_shader_parameter("sway", essence_sway)
	var wisp_speed := maxf(essence_rise_height - essence_wisp_size * 0.5, 0.1) / life
	_essence_emitter(essence_wisp_count, life, Vector2(essence_wisp_size * 0.5, essence_wisp_size), true, wisp_mat, _essence_process(wisp_speed, footprint, 0.7, 1.15, 0.35))
	# Motes: tiny twinkling specks that wander a little higher and wider.
	var mote_mat := _essence_material(ESSENCE_GLOW_SHADER, essence_intensity * 1.1)
	mote_mat.set_shader_parameter("pulse", 0.6)
	var mote_life := life * 0.8
	_essence_emitter(essence_mote_count, mote_life, Vector2(0.07, 0.07), false, mote_mat, _essence_process(essence_rise_height * 1.15 / mote_life, footprint * Vector3(1.25, 1.0, 1.25), 0.5, 1.3, 0.9))
	# Halo: one soft breathing glow hovering just over the lid.
	if essence_glow_strength > 0.0 and essence_glow_size > 0.0:
		var halo_mat := _essence_material(ESSENCE_GLOW_SHADER, essence_intensity * essence_glow_strength)
		halo_mat.set_shader_parameter("pulse", essence_glow_pulse)
		var hq := QuadMesh.new()
		hq.size = Vector2.ONE * essence_glow_size
		hq.material = halo_mat
		var halo := MeshInstance3D.new()
		halo.mesh = hq
		halo.position = Vector3(0.0, 0.14, 0.0)
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_essence.add_child(halo)
	# Faint lavender light on the floor around the chest.
	if essence_light_energy > 0.0 and essence_light_range > 0.0:
		_essence_light = OmniLight3D.new()
		_essence_light.light_color = essence_color
		_essence_light.light_energy = essence_light_energy * essence_intensity
		_essence_light.omni_range = essence_light_range
		_essence_light.omni_attenuation = 1.6
		_essence_light.shadow_enabled = false
		_essence_light.position = Vector3(0.0, 0.3, 0.0)
		_essence.add_child(_essence_light)

## The chest has been found: stop feeding the essence and let what is left fade out.
func _release_essence() -> void:
	if _essence == null or not is_instance_valid(_essence):
		return
	for p in _essence_emitters:
		p.emitting = false
	var gone := _essence
	_essence = null
	var tw := create_tween().set_parallel(true)
	var secs := maxf(essence_fade_time, 0.05)
	for m in _essence_mats:
		tw.tween_property(m, "shader_parameter/intensity", 0.0, secs)
	if _essence_light != null:
		tw.tween_property(_essence_light, "light_energy", 0.0, secs)
	tw.chain().tween_callback(gone.queue_free)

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
