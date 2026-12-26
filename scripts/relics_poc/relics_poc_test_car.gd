extends "res://scripts/car_base.gd"
## TOTEM LAB: standalone sandbox for the relics_poc proof of concept (res://scenes/relics_poc_test.tscn).
## Run this scene on its own (F6 in the editor). It is NOT in RunManager's car pool, the hub does not lead to it and no
## live car references it, so the totem system stays out of the real game until it is approved.
##
## It is a normal car_base car (Space Nomad, Over Charge, Laser Light Blade + hit marker, elements, Stim-Packs, Data Chips,
## wobble, room banner, EXIT), plus one RelicsPoc node. The totem hooks are fed by OVERRIDING car_base functions here
## (_resolve_slash_hits, _spawn_slash_arc), so car_base.gd itself is not edited.
##
## In the lab:  all 16 totems stand on projector pads by the entrance (walk into one to install it),
##              then nine boss racks (five boss totems each, under the boss's name and emblem),
##              then three test strips (coolant channel = wet floor, debris field, vent hazard),
##              and Sparring Drones wait at the far end.
## Keys:  T drop the next totem at your feet   G install all 61   H empty the bar and boss rack   F9 totems on / off
##        B swap the boss rack to the next boss set of five
##        F toggle "cryo biome" (Water Cannon then freezes solid)   N reset the drones (counts as entering a new car)
##        hold TAB for the totem manifest (keys 1-4 or the mouse wheel turn its pages);
##        open the inventory (I) to hover totem slots for tooltips.
## Boss totem hooks fed from here, again only by overriding car_base functions: _try_slash (slash speed),
## _spawn_slash_arc (swing counter), _resolve_slash_hits (wider cleave arc), _on_enemy_hit_player (parry, barrier,
## Oathbound Seal, knockback immunity).

const RelicsPoc := preload("res://scripts/relics_poc/relics_poc_boss.gd") # relics_poc.gd + the 45 boss totems
const BossFx := preload("res://scripts/relics_poc/relic_boss_fx.gd")
const RelicDefs := preload("res://scripts/relics_poc/relic_defs.gd")
const RelicFx := preload("res://scripts/relics_poc/relic_fx.gd")
const DummyScript := preload("res://scripts/relics_poc/relic_test_dummy.gd")

const LAB_HALF_WIDTH := 12.0

@export_group("Totems POC Sandbox")
## The sandbox switches the (default-off) totem system on when it loads.
@export var enable_relics_on_start: bool = true
## Put all 16 totem pickups on pads near the entrance.
@export var lay_out_all_relics: bool = true
## Length of the lab hall in metres (the EXIT sits at its far end, open from the start).
@export var lab_length: float = 64.0
## Put the nine boss racks (45 boss totem pickups) behind the 16 totem pads.
@export var lay_out_boss_relics: bool = true
## Build the three test strips for zone totems (wet floor, debris, vent hazard).
@export var lab_test_strips: bool = true
## Damage per second of the vent hazard strip (sent through the totems' hazard hook, so the Survival Pelt halves it).
@export var lab_hazard_damage_per_second: float = 6.0
## Movement factor in the coolant channel (deep-water drag stand-in; the Peg-Leg Spring ignores it).
@export_range(0.1, 1.0, 0.05) var lab_wet_drag_factor: float = 0.6
## Tuck one of the game's own hidden chests into the far corner, for the Tricorn Bounty Compass to point at.
@export var lab_hidden_cache: bool = true
@export_range(0, 12) var dummy_count: int = 6
@export var dummy_hp: float = 60.0
@export var dummy_move_speed: float = 1.3
@export var dummy_contact_damage: float = 4.0
## Drones only come for Space Nomad inside this distance, so totems can be picked up in peace.
@export var dummy_chase_range: float = 14.0
@export var respawn_dummies_key: String = "N"
@export var frozen_biome_key: String = "F"

var relics: Node
var _lab_z_min: float = 0.0
var _help: Label
var _help_t: float = 0.0
var _snow: CPUParticles3D
var _dummy_serial: int = 0
var _lab_shader: Shader
var _hazard_t: float = 0.0
var _strip_shader: Shader

func _init() -> void:
	car_element = "None"
	car_display_name = "TOTEM LAB"

func _init_theme() -> void:
	car_title = "TOTEM LAB"
	accent = Color(0.22, 1.9, 2.3)
	sky_top = Color(0.01, 0.02, 0.04)
	sky_horizon = Color(0.04, 0.07, 0.11)
	fog_color = Color(0.05, 0.09, 0.14)
	fog_density = 0.012
	light_color = Color(0.75, 0.88, 1.0)
	light_energy = 0.35
	ambient_energy = 0.55
	hit_text_color = Color(0.7, 0.95, 1.0)

func _start_prompt() -> String:
	return "WALK INTO A TOTEM TO INSTALL IT // LEFT CLICK TO SLASH"

func _counter_text() -> String:
	return "TOTEMS POC // SANDBOX"

## The sandbox hides no loot.
func _spawn_hidden_chest() -> void:
	pass

func _enemy_bounds() -> Rect2:
	return Rect2(-LAB_HALF_WIDTH + 1.0, _lab_z_min + 4.5, (LAB_HALF_WIDTH - 1.0) * 2.0, (Z_MAX - 1.0) - (_lab_z_min + 4.5))

# ---------------------------------------------------------------- lab hall

func _panel_mat(base: Color, glow: Color, panel: float, glow_amount: float, floor_mode: float) -> ShaderMaterial:
	if _lab_shader == null:
		_lab_shader = Shader.new()
		_lab_shader.code = """shader_type spatial;
uniform vec3 base : source_color = vec3(0.09, 0.11, 0.14);
uniform vec3 glow : source_color = vec3(0.2, 0.85, 1.0);
uniform float panel = 2.0;
uniform float glow_amount = 0.6;
uniform float floor_mode = 0.0;
varying vec3 wpos;
varying vec3 wnrm;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 an = abs(wnrm);
	vec2 uv = an.y > 0.5 ? wpos.xz : (an.x > 0.5 ? wpos.zy : wpos.xy);
	vec2 cell = floor(uv / panel);
	vec2 f = fract(uv / panel);
	float edge = min(min(f.x, f.y), min(1.0 - f.x, 1.0 - f.y)) * panel;
	float seam = 1.0 - smoothstep(0.0, 0.03, edge);
	float bevel = smoothstep(0.03, 0.14, edge);
	float tone = 0.78 + 0.44 * hash(cell);
	// brushed steel streaks along each plate
	float streak = hash(vec2(floor(uv.y * 240.0), cell.x + cell.y * 3.0)) - 0.5;
	vec3 col = base * tone * (0.72 + 0.28 * bevel) + streak * 0.014;
	// corner rivets
	vec2 q = abs(f - 0.5);
	float rivet = 1.0 - smoothstep(0.016, 0.026, length(q - vec2(0.43)));
	col = mix(col, base * 2.4, rivet * 0.7);
	// some plates carry a glowing inset channel; the floor has guide lines on every other seam
	float lit = step(0.8, hash(cell + 7.3));
	float channel = (1.0 - smoothstep(0.0, 0.016, abs(f.y - 0.5))) * step(0.14, f.x) * step(f.x, 0.86);
	float guide = seam * step(0.5, fract(cell.x * 0.5 + 0.25)) * floor_mode;
	ALBEDO = col * (1.0 - seam * 0.65);
	METALLIC = 0.82;
	ROUGHNESS = mix(0.5, 0.34, bevel) + streak * 0.08;
	EMISSION = glow * (lit * channel * glow_amount + guide * 0.35);
}
"""
	var m := ShaderMaterial.new()
	m.shader = _lab_shader
	m.set_shader_parameter("base", base)
	m.set_shader_parameter("glow", glow)
	m.set_shader_parameter("panel", panel)
	m.set_shader_parameter("glow_amount", glow_amount)
	m.set_shader_parameter("floor_mode", floor_mode)
	return m

func _build_world() -> void:
	_lab_z_min = Z_MAX - maxf(lab_length, 24.0)
	var length := Z_MAX - _lab_z_min
	var zc := (Z_MAX + _lab_z_min) * 0.5
	var cyan := Color(0.2, 0.85, 1.0)
	var magenta := Color(1.0, 0.3, 0.9)
	var wall := _panel_mat(Color(0.085, 0.1, 0.13), cyan, 2.0, 1.3, 0.0)
	var floor_mat := _panel_mat(Color(0.06, 0.07, 0.09), cyan, 2.0, 0.5, 1.0)
	var ceil_mat := _panel_mat(Color(0.05, 0.06, 0.08), magenta, 3.0, 0.9, 0.0)
	var rib := _std(Color(0.05, 0.06, 0.08), 0.4, 0.85)
	var hw := LAB_HALF_WIDTH
	_add_box(world_root, Vector3(0.0, -0.25, zc), Vector3(hw * 2.0 + 1.0, 0.5, length + 1.0), floor_mat, true)
	for side in [-1.0, 1.0]:
		var s: float = side
		_add_box(world_root, Vector3(s * (hw + 0.25), WALL_H * 0.5, zc), Vector3(0.5, WALL_H, length + 1.0), wall, true)
		# skirting and cornice light rails (cyan left, magenta right, like the sheet's trim)
		var rail := _neon(cyan * 1.6 if s < 0.0 else magenta * 1.6)
		_add_box(world_root, Vector3(s * (hw - 0.04), 0.22, zc), Vector3(0.06, 0.05, length - 0.6), rail, false)
		_add_box(world_root, Vector3(s * (hw - 0.04), WALL_H - 0.5, zc), Vector3(0.06, 0.05, length - 0.6), rail, false)
		_add_box(world_root, Vector3(s * (hw - 0.1), 0.11, zc), Vector3(0.2, 0.22, length), rib, false)
		# structural ribs with a status strip each
		var z := Z_MAX - 3.0
		var i := 0
		while z > _lab_z_min + 1.0:
			_add_box(world_root, Vector3(s * (hw - 0.22), WALL_H * 0.5, z), Vector3(0.44, WALL_H, 0.5), rib, false)
			_add_box(world_root, Vector3(s * (hw - 0.47), 2.4, z), Vector3(0.04, 1.6, 0.1), _neon((cyan if i % 2 == 0 else magenta) * 1.4), false)
			_add_box(world_root, Vector3(s * (hw - 0.6), WALL_H - 0.25, z), Vector3(1.2, 0.3, 0.42), rib, false) # haunch under the roof beam
			z -= 6.0
			i += 1
	_add_box(world_root, Vector3(0.0, WALL_H * 0.5, Z_MAX + 0.25), Vector3(hw * 2.0 + 1.0, WALL_H, 0.5), wall, true)
	_add_box(world_root, Vector3(0.0, WALL_H * 0.5, _lab_z_min - 0.25), Vector3(hw * 2.0 + 1.0, WALL_H, 0.5), wall, true)
	_add_box(world_root, Vector3(0.0, WALL_H + 0.2, zc), Vector3(hw * 2.0 + 1.0, 0.4, length + 1.0), ceil_mat, false)
	# roof beams with lamp bars
	var bz := Z_MAX - 3.0
	while bz > _lab_z_min + 1.0:
		_add_box(world_root, Vector3(0.0, WALL_H - 0.2, bz), Vector3(hw * 2.0, 0.4, 0.5), rib, false)
		_add_box(world_root, Vector3(0.0, WALL_H - 0.43, bz), Vector3(5.0, 0.06, 0.22), _neon(Color(0.75, 0.95, 1.0) * 1.5), false)
		_add_light(world_root, Vector3(0.0, WALL_H - 1.0, bz), Color(0.7, 0.9, 1.0), 2.2, 13.0)
		bz -= 6.0
	# sign over the totem racks
	var title := _add_label3d(world_root, "TOTEMS // TECHNO COMBAT & UTILITY AUGMENTS", Vector3(0.0, 4.9, Z_MAX - 0.02), Color(0.92, 0.97, 1.0), 120, 0.0052)
	title.rotation.y = PI
	var sub := _add_label3d(world_root, "INFINITY TRACK // EQUIPMENT MANIFEST // PROOF OF CONCEPT", Vector3(0.0, 4.2, Z_MAX - 0.02), cyan, 60, 0.0042)
	sub.rotation.y = PI
	# sparring ring markings where the drones wait
	var ring_center := Vector3(0.0, 0.012, _lab_z_min + 11.0)
	for r in [3.0, 6.0]:
		var rr: float = r
		var mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = rr - 0.04
		tm.outer_radius = rr + 0.04
		tm.rings = 64
		tm.ring_segments = 4
		mi.mesh = tm
		mi.material_override = _neon(magenta * 0.9 if rr > 4.0 else cyan * 0.9)
		mi.scale.y = 0.1
		mi.position = ring_center
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world_root.add_child(mi)

## car_base builds the EXIT at the end of a full-length car; the lab is shorter, so the same gate is moved up to its far wall.
func _build_exit() -> void:
	super._build_exit()
	var dz := (_lab_z_min + 2.7) - EXIT_Z
	for n in [get_node_or_null("ExitPortal"), exit_trigger, exit_blocker]:
		if n != null:
			(n as Node3D).position.z += dz

func _post_build() -> void:
	relics = RelicsPoc.new()
	relics.name = "RelicsPoc"
	relics.call("setup", self, player)
	relics.set("poc_debug_keys_enabled", true)
	relics.set("relics_poc_enabled", enable_relics_on_start)
	add_child(relics)
	if lay_out_all_relics:
		var ids := RelicDefs.ids()
		for i in ids.size():
			var pad: Node3D = relics.call("spawn_pickup", ids[i], Vector3(-8.75 + (i % 8) * 2.5, 0.0, 9.5 - (i / 8) * 3.0))
			if pad != null:
				pad.set("pickup_radius", 0.9)
	if lay_out_boss_relics:
		_build_boss_racks()
	if lab_test_strips:
		_build_test_strips()
	if lab_hidden_cache and ResourceLoader.exists("res://assets/items/treasure_chest.glb"):
		HiddenChest.spawn(self, Vector3(-LAB_HALF_WIDTH + 1.7, 0.0, _lab_z_min + 1.9), 0.6)
	_spawn_dummies()
	relics.call("notify_car_entered")
	_open_exit_quietly()
	_build_help()

## Sandbox: the EXIT is open from the start (leave whenever you like). Same result as car_base._unlock_exit(), minus its
## banner, which would sit on top of the room-entry banner.
func _open_exit_quietly() -> void:
	exit_locked = false
	if exit_blocker != null:
		exit_blocker.queue_free()
		exit_blocker = null
	_update_counter()

func _spawn_dummies() -> void:
	var elements := ["Earth", "Water", "Fire", "Frozen", "Earth", "Water"]
	var center_z := _lab_z_min + 11.0
	for i in dummy_count:
		var a := TAU * float(i) / float(maxi(dummy_count, 1))
		var r := 3.0 if i % 2 == 0 else 5.5
		var pos := Vector3(cos(a) * r, 0.0, center_z + sin(a) * r)
		_dummy_serial += 1
		_spawn_enemy(DummyScript, {
			"max_hp": dummy_hp, "move_speed": dummy_move_speed, "contact_damage": dummy_contact_damage,
			"chase_range": dummy_chase_range, "enemy_element": elements[i % elements.size()], "bounds": _enemy_bounds(),
		}, pos, 0.0, "SparringDrone_%d" % _dummy_serial, false)

func _respawn_dummies() -> void:
	for e in enemies:
		if is_instance_valid(e) and not e.is_queued_for_deletion():
			e.remove_from_group("blade_target")
			e.set("alive", false)
			e.queue_free()
	enemies.clear()
	_spawn_dummies()
	if relics != null:
		relics.call("notify_car_entered")
	_show_banner("DRONES RESET")

# ---------------------------------------------------------------- boss racks and test strips

## Nine racks in a 3 x 3 block: five pickup pads each under a gantry with the boss's emblem, name and car.
func _build_boss_racks() -> void:
	var steel := _std(Color(0.06, 0.07, 0.09), 0.38, 0.88)
	var bosses: Array = RelicDefs.BOSSES
	for b in bosses.size():
		var boss: Dictionary = bosses[b]
		var col: Color = boss["color"]
		var center := Vector3(-7.4 + float(b % 3) * 7.4, 0.0, 3.0 - float(b / 3) * 4.5)
		var rack := Node3D.new()
		rack.name = "BossRack_%s" % str(boss["id"])
		rack.position = center
		world_root.add_child(rack)
		var neon := _neon(col * 1.5)
		# gantry: two posts with feet and collars, a header beam with a light strip, hangers for the sign
		for side in [-1.0, 1.0]:
			var s: float = side
			_add_cyl(rack, Vector3(s * 3.45, 1.45, -0.95), 0.06, 2.9, steel, false)
			_add_cyl(rack, Vector3(s * 3.45, 0.05, -0.95), 0.2, 0.1, steel, false)
			_add_cyl(rack, Vector3(s * 3.45, 0.7, -0.95), 0.085, 0.06, neon, false)
			_add_cyl(rack, Vector3(s * 3.45, 2.2, -0.95), 0.085, 0.06, neon, false)
			_add_box(rack, Vector3(s * 3.05, 2.72, -0.95), Vector3(0.9, 0.05, 0.05), steel, false).rotation.z = s * 0.5
		_add_box(rack, Vector3(0.0, 2.95, -0.95), Vector3(7.1, 0.16, 0.22), steel, false)
		_add_box(rack, Vector3(0.0, 2.85, -0.95), Vector3(6.6, 0.035, 0.06), neon, false)
		_add_box(rack, Vector3(0.0, 2.4, -0.97), Vector3(4.7, 0.78, 0.05), _panel_mat(Color(0.05, 0.06, 0.08), col, 0.8, 0.5, 0.0), false)
		_add_box(rack, Vector3(0.0, 2.81, -0.94), Vector3(4.7, 0.03, 0.03), neon, false)
		_add_box(rack, Vector3(0.0, 1.99, -0.94), Vector3(4.7, 0.03, 0.03), neon, false)
		_add_label3d(rack, "%02d." % int(boss["num"]), Vector3(-1.15, 2.66, -0.93), col, 34, 0.004)
		_add_label3d(rack, str(boss["name"]), Vector3(0.55, 2.47, -0.93), Color(0.94, 0.98, 1.0), 64 if str(boss["name"]).length() < 16 else 46, 0.004)
		_add_label3d(rack, str(boss["car"]), Vector3(0.55, 2.15, -0.93), col, 34, 0.004)
		# boss emblem (cut from the sheet) on a small holo plate at the left of the sign
		var em := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.72, 0.72)
		em.mesh = qm
		var emat := StandardMaterial3D.new()
		emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		emat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		emat.albedo_texture = RelicDefs.emblem(str(boss["id"]))
		emat.cull_mode = BaseMaterial3D.CULL_DISABLED
		em.material_override = emat
		em.position = Vector3(-1.75, 2.4, -0.92)
		em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rack.add_child(em)
		# floor bay around the five pads
		for z in [-0.8, 0.8]:
			var zz: float = z
			_add_box(rack, Vector3(0.0, 0.012, zz), Vector3(6.9, 0.012, 0.04), neon, false)
		for side in [-1.0, 1.0]:
			var s2: float = side
			_add_box(rack, Vector3(s2 * 3.45, 0.012, 0.0), Vector3(0.04, 0.012, 1.64), neon, false)
		_add_light(rack, Vector3(0.0, 2.2, 0.2), col, 0.9, 5.5)
		var ids: Array[String] = RelicDefs.boss_set(str(boss["id"]))
		for i in ids.size():
			var pad: Node3D = relics.call("spawn_pickup", ids[i], center + Vector3(-2.9 + float(i) * 1.45, 0.0, 0.0))
			if pad != null:
				pad.set("pickup_radius", 0.62)
				pad.call("set_label_style", 30, 380.0)

func _strip_mat(mode: int, tint: Color) -> ShaderMaterial:
	if _strip_shader == null:
		_strip_shader = Shader.new()
		_strip_shader.code = """shader_type spatial;
uniform int mode = 0; // 0 coolant (wet), 1 vent grate (hazard), 2 cracked slab (debris)
uniform vec3 tint : source_color = vec3(0.2, 0.8, 1.0);
uniform vec2 size = vec2(6.0, 3.5);
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec2 p = (UV - 0.5) * size;
	vec2 e = size * 0.5 - abs(p);
	float edge = min(e.x, e.y);
	if (mode == 0) {
		float w = noise(p * 2.2 + vec2(TIME * 0.35, TIME * 0.2)) + noise(p * 4.7 - vec2(TIME * 0.25, 0.0)) * 0.5;
		float caustic = pow(1.0 - abs(sin(w * 6.0)), 6.0);
		float rim = 1.0 - smoothstep(0.0, 0.35, edge);
		ALBEDO = mix(vec3(0.01, 0.05, 0.07), tint * 0.25, w * 0.35);
		ROUGHNESS = 0.06;
		METALLIC = 0.4;
		EMISSION = tint * (caustic * 0.55 + rim * 0.5);
		NORMAL_MAP = vec3(0.5 + (noise(p * 5.0 + TIME * 0.6) - 0.5) * 0.25, 0.5 + (noise(p * 5.0 - TIME * 0.5 + 9.0) - 0.5) * 0.25, 1.0);
	} else if (mode == 1) {
		vec2 g = fract(p * vec2(2.2, 7.0));
		float slot = step(0.12, g.x) * step(g.x, 0.88) * step(0.3, g.y) * step(g.y, 0.7);
		float heat = 0.55 + 0.45 * sin(TIME * 3.0 + floor(p.x * 2.2) * 1.7);
		float stripe = step(0.5, fract((p.x + p.y) * 1.6)) * (1.0 - smoothstep(0.16, 0.2, edge));
		vec3 steel = vec3(0.07, 0.075, 0.085) * (0.8 + 0.4 * hash(floor(p * vec2(2.2, 7.0))));
		ALBEDO = mix(mix(steel, vec3(0.01), slot), mix(vec3(0.02), vec3(0.95, 0.7, 0.05), stripe), step(edge, 0.2));
		ROUGHNESS = 0.45;
		METALLIC = 0.85;
		EMISSION = tint * slot * heat * 1.6 * step(0.2, edge);
	} else {
		float n = noise(p * 1.3) * 0.6 + noise(p * 4.0) * 0.4;
		float crack = 1.0 - smoothstep(0.0, 0.05, abs(noise(p * 1.7 + 4.0) - 0.5)) ;
		crack = max(crack, 1.0 - smoothstep(0.0, 0.035, abs(noise(p * 3.1 - 7.0) - 0.5)));
		ALBEDO = mix(vec3(0.16, 0.16, 0.17), vec3(0.3, 0.29, 0.28), n) * (1.0 - crack * 0.75);
		ROUGHNESS = 0.92;
		EMISSION = tint * crack * 0.12;
	}
}
"""
	var m := ShaderMaterial.new()
	m.shader = _strip_shader
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("tint", tint)
	return m

## Three floor strips between the racks and the drones, each registered with the totems as a zone:
## coolant channel ("wet"), debris field ("debris") and vent hazard ("hazard").
func _build_test_strips() -> void:
	var z := -11.0
	var half := Vector2(3.0, 1.75)
	var steel := _std(Color(0.06, 0.07, 0.09), 0.38, 0.88)
	var defs := [
		{"kind": "wet", "x": -7.4, "tint": Color(0.2, 0.8, 1.0), "title": "COOLANT CHANNEL", "note": "WET FLOOR // DRAGS MOVEMENT"},
		{"kind": "debris", "x": 0.0, "tint": Color(0.3, 0.9, 0.8), "title": "DEBRIS FIELD", "note": "RUBBLE UNDERFOOT"},
		{"kind": "hazard", "x": 7.4, "tint": Color(1.0, 0.42, 0.08), "title": "VENT HAZARD", "note": "%d DAMAGE / SECOND" % int(lab_hazard_damage_per_second)},
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 4107
	for i in defs.size():
		var d: Dictionary = defs[i]
		var tint: Color = d["tint"]
		var center := Vector3(float(d["x"]), 0.0, z)
		var strip := Node3D.new()
		strip.name = "TestStrip_%s" % str(d["kind"])
		strip.position = center
		world_root.add_child(strip)
		var plane := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = half * 2.0
		plane.mesh = pm
		var mat := _strip_mat(i if i < 1 else (2 if str(d["kind"]) == "debris" else 1), tint)
		mat.set_shader_parameter("size", half * 2.0)
		plane.material_override = mat
		plane.position.y = 0.015
		plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		strip.add_child(plane)
		# kerb frame with a light line
		for zz in [-1.0, 1.0]:
			var sz: float = zz
			_add_box(strip, Vector3(0.0, 0.03, sz * (half.y + 0.06)), Vector3(half.x * 2.0 + 0.24, 0.06, 0.12), steel, false)
			_add_box(strip, Vector3(0.0, 0.065, sz * (half.y + 0.06)), Vector3(half.x * 2.0, 0.012, 0.03), _neon(tint * 1.4), false)
		for xx in [-1.0, 1.0]:
			var sx: float = xx
			_add_box(strip, Vector3(sx * (half.x + 0.06), 0.03, 0.0), Vector3(0.12, 0.06, half.y * 2.0), steel, false)
		# floor caption on the near kerb
		var title := _add_label3d(strip, "%s // %s" % [str(d["title"]), str(d["note"])], Vector3(0.0, 0.02, half.y + 0.45), tint, 44, 0.004)
		title.rotation.x = -PI * 0.5
		match str(d["kind"]):
			"wet":
				var drip := CPUParticles3D.new()
				drip.amount = 14
				drip.lifetime = 1.2
				drip.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
				drip.emission_box_extents = Vector3(half.x * 0.9, 0.01, half.y * 0.9)
				drip.direction = Vector3.UP
				drip.spread = 10.0
				drip.initial_velocity_min = 0.2
				drip.initial_velocity_max = 0.5
				drip.gravity = Vector3(0.0, 0.3, 0.0)
				drip.color_ramp = RelicFx._ramp(Color(0.8, 1.0, 1.0, 0.0), Color(tint.r, tint.g, tint.b, 0.5), Color(tint.r, tint.g, tint.b, 0.0))
				drip.mesh = RelicFx.particle_quad(0.05, true)
				drip.position.y = 0.05
				strip.add_child(drip)
				_add_light(strip, Vector3(0.0, 0.8, 0.0), tint, 0.8, 4.5)
			"debris":
				var rock := _std(Color(0.2, 0.2, 0.21), 0.95, 0.05)
				var rebar := _std(Color(0.25, 0.13, 0.08), 0.7, 0.7)
				for k in 22:
					var chunk := MeshInstance3D.new()
					var sm := SphereMesh.new()
					var r := rng.randf_range(0.07, 0.2)
					sm.radius = r
					sm.height = r * rng.randf_range(0.9, 1.5)
					sm.radial_segments = 5 + rng.randi() % 3
					sm.rings = 2 + rng.randi() % 2
					chunk.mesh = sm
					chunk.material_override = rock
					chunk.position = Vector3(rng.randf_range(-half.x * 0.9, half.x * 0.9), r * 0.35, rng.randf_range(-half.y * 0.85, half.y * 0.85))
					chunk.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
					chunk.scale = Vector3(rng.randf_range(0.8, 1.5), rng.randf_range(0.5, 0.9), rng.randf_range(0.8, 1.4))
					strip.add_child(chunk)
				for k in 5:
					var bar := _add_cyl(strip, Vector3(rng.randf_range(-half.x * 0.8, half.x * 0.8), 0.05, rng.randf_range(-half.y * 0.7, half.y * 0.7)), 0.018, rng.randf_range(0.5, 1.1), rebar, false)
					bar.rotation = Vector3(PI * 0.5 + rng.randf_range(-0.25, 0.25), rng.randf() * TAU, 0.0)
			"hazard":
				var steam := CPUParticles3D.new()
				steam.amount = 26
				steam.lifetime = 1.4
				steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
				steam.emission_box_extents = Vector3(half.x * 0.85, 0.01, half.y * 0.8)
				steam.direction = Vector3.UP
				steam.spread = 12.0
				steam.initial_velocity_min = 0.8
				steam.initial_velocity_max = 1.8
				steam.gravity = Vector3(0.0, 0.6, 0.0)
				steam.scale_amount_min = 0.6
				steam.scale_amount_max = 1.5
				steam.color_ramp = RelicFx._ramp(Color(1.0, 0.7, 0.3, 0.0), Color(0.9, 0.5, 0.25, 0.16), Color(0.5, 0.45, 0.42, 0.0))
				steam.mesh = RelicFx.particle_quad(0.5, false)
				steam.position.y = 0.1
				strip.add_child(steam)
				_add_light(strip, Vector3(0.0, 0.7, 0.0), tint, 1.2, 4.5)
		if relics != null and relics.has_method("register_zone"):
			relics.call("register_zone", str(d["kind"]), center, half)

func _tick_strips(delta: float) -> void:
	if relics == null or player == null or not relics.has_method("zone_at") or PlayerHealth.is_dead:
		return
	var body := player as CharacterBody3D
	if body == null or not body.is_on_floor():
		return
	var kind := str(relics.call("zone_at", player.global_position))
	if kind == "wet" and not bool(relics.call("ignores_water_drag")) and player.has_method("apply_slow"):
		player.call("apply_slow", lab_wet_drag_factor, 0.15)
	if kind == "hazard" and zone_is_vent():
		_hazard_t -= delta
		if _hazard_t <= 0.0:
			_hazard_t = 0.5
			if bool(relics.call("hazard_damage", lab_hazard_damage_per_second * 0.5)):
				RelicFx.float_text(self, player.global_position + Vector3(0.0, 2.3, 0.0), "VENT BURN", Color(1.0, 0.5, 0.15), 24)
	else:
		_hazard_t = 0.0

## True while Space Nomad is on the vent strip itself (a totem fuel pool also reads as "hazard", but burns by itself).
func zone_is_vent() -> bool:
	var p := player.global_position
	return absf(p.x - 7.4) <= 3.0 and absf(p.z + 11.0) <= 1.75

# ---------------------------------------------------------------- totem hooks (car_base overrides, no edits to car_base.gd)

## Slash speed totems: the swing's animation runs faster and its cooldown is divided by the totems' multiplier.
func _try_slash() -> void:
	if relics == null or not relics.has_method("attack_speed_multiplier"):
		super._try_slash()
		return
	var mult := maxf(float(relics.call("attack_speed_multiplier")), 0.1)
	var before := next_slash_time_msec
	var base_speed := blade_anim_speed
	blade_anim_speed = base_speed * mult
	super._try_slash()
	blade_anim_speed = base_speed
	if next_slash_time_msec != before and absf(mult - 1.0) > 0.001: # a swing really started
		var now := Time.get_ticks_msec()
		next_slash_time_msec = now + int(float(next_slash_time_msec - now) / mult)

## Proto Arm reach + on-hit totems: wrap the normal slash hit test. Boss totems can also widen the cleave arc.
func _resolve_slash_hits() -> void:
	var base_reach := blade_reach
	var extra_arc := 0.0
	if relics != null:
		blade_reach = base_reach + float(relics.call("melee_reach_bonus"))
		if relics.has_method("melee_arc_bonus_degrees"):
			extra_arc = float(relics.call("melee_arc_bonus_degrees"))
		relics.call("melee_swing_begin")
	super._resolve_slash_hits()
	if extra_arc > 0.0:
		_resolve_wide_arc(extra_arc)
	blade_reach = base_reach
	if relics != null:
		relics.call("melee_swing_end")

## The same hit test as car_base, for the band just outside its 70 degree half-angle.
func _resolve_wide_arc(extra_deg: float) -> void:
	if player == null or not is_inside_tree():
		return
	var facing: Vector3 = player.call("get_facing_direction")
	var origin := player.global_position + Vector3(0.0, 1.0, 0.0)
	var inner := cos(deg_to_rad(SLASH_HALF_ANGLE_DEG))
	var outer := cos(deg_to_rad(minf(SLASH_HALF_ANGLE_DEG + extra_deg, 180.0)))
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
		if dist <= 0.9 or dist - 0.4 > blade_reach:
			continue
		var d := flat.normalized().dot(facing)
		if d >= inner or d < outer or BladeWall.blocked(self, player, origin, t):
			continue
		Elements.blade_hit(t, blade_damage)
		hit_any = true
	if hit_any:
		BladeSfx.play_hit_marker(self)
		if hit_tween != null and hit_tween.is_valid():
			hit_tween.kill()
		Elements.sync_hit_marker(hit_label)
		hit_label.modulate.a = 1.0
		hit_tween = create_tween()
		hit_tween.tween_property(hit_label, "modulate:a", 0.0, 0.3).set_delay(0.1)

## Enemy hits go past the boss totems first (Shadow Parry, frost barrier, Oathbound Seal), and the shove is undone
## while a totem makes Space Nomad immune to knockback.
func _on_enemy_hit_player(source: Node3D) -> void:
	if relics == null or not relics.has_method("player_hit_incoming") or source == null or PlayerHealth.is_dead:
		super._on_enemy_hit_player(source)
		return
	var raw = source.get("contact_damage")
	var dmg := float(raw) if (raw is float or raw is int) else 10.0
	var final := float(relics.call("player_hit_incoming", source, dmg))
	if final <= 0.0:
		return
	var hp_before := PlayerHealth.current_health()
	var vel_before := player.velocity
	if raw is float or raw is int:
		source.set("contact_damage", final)
	super._on_enemy_hit_player(source)
	if is_instance_valid(source) and (raw is float or raw is int) and absf(float(source.get("contact_damage")) - final) < 0.0001:
		source.set("contact_damage", raw)
	if bool(relics.call("knockback_immune")):
		player.velocity = vel_before
	relics.call("player_hit_resolved", source, hp_before - PlayerHealth.current_health())

## Proto Arm: the slash arc is drawn as long as the reach really is. Also the boss totems' once-per-swing hook.
func _spawn_slash_arc(dir_sign: float) -> void:
	super._spawn_slash_arc(dir_sign)
	if relics == null:
		return
	var pivot := get_child(get_child_count() - 1) as Node3D # the arc car_base just added
	var bonus := float(relics.call("melee_reach_bonus"))
	if bonus > 0.0 and blade_reach > 0.0 and pivot != null:
		pivot.scale = Vector3.ONE * ((blade_reach + bonus) / blade_reach)
	if relics.has_method("notify_swing"):
		relics.call("notify_swing", blade_reach, blade_damage)

# ---------------------------------------------------------------- sandbox keys / help plate

func _is_key(event: InputEventKey, key_name: String) -> bool:
	var code := OS.find_keycode_from_string(key_name)
	return code != KEY_NONE and (event.keycode == code or event.physical_keycode == code)

func _unhandled_input(event: InputEvent) -> void:
	super._unhandled_input(event)
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var ev := event as InputEventKey
	if _is_key(ev, respawn_dummies_key):
		_respawn_dummies()
	elif _is_key(ev, frozen_biome_key) and relics != null:
		_set_cryo(not bool(relics.get("force_frozen_biome")))

func _set_cryo(on: bool) -> void:
	relics.set("force_frozen_biome", on)
	_show_banner("CRYO BIOME ON // WATER CANNON FREEZES" if on else "CRYO BIOME OFF")
	if on and _snow == null:
		_snow = CPUParticles3D.new()
		_snow.amount = 260
		_snow.lifetime = 5.0
		_snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_snow.emission_box_extents = Vector3(LAB_HALF_WIDTH, 0.2, (Z_MAX - _lab_z_min) * 0.5)
		_snow.direction = Vector3.DOWN
		_snow.spread = 12.0
		_snow.initial_velocity_min = 0.8
		_snow.initial_velocity_max = 1.6
		_snow.gravity = Vector3(0.3, -0.4, 0.0)
		_snow.mesh = RelicFx.particle_quad(0.05, false)
		_snow.position = Vector3(0.0, WALL_H - 0.6, (Z_MAX + _lab_z_min) * 0.5)
		world_root.add_child(_snow)
	if _snow != null:
		_snow.emitting = on
	for we in find_children("*", "WorldEnvironment", false, false):
		var env := (we as WorldEnvironment).environment
		if env != null:
			env.fog_light_color = Color(0.35, 0.55, 0.7) if on else fog_color
			env.fog_density = 0.03 if on else fog_density

func _build_help() -> void:
	_help = Label.new()
	_help.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_help.offset_left = -330.0
	_help.offset_right = -28.0
	_help.offset_top = 128.0
	_help.offset_bottom = 378.0
	_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if project_font != null:
		_help.add_theme_font_override("font", project_font)
	_help.add_theme_font_size_override("font_size", 14)
	_help.add_theme_color_override("font_color", Color(0.7, 0.92, 1.0))
	_help.add_theme_color_override("font_outline_color", Color(0.0, 0.03, 0.06, 0.95))
	_help.add_theme_constant_override("outline_size", 5)
	_help.add_theme_constant_override("line_spacing", 3)
	hud.add_child(_help)
	_refresh_help()

func _refresh_help() -> void:
	if _help == null or relics == null:
		return
	var on := bool(relics.get("relics_poc_enabled"))
	var top := 128.0
	_help.offset_top = top
	_help.offset_bottom = top + 250.0
	_help.text = "\n".join(PackedStringArray([
		"TOTEMS POC // SANDBOX",
		"[%s]  DROP NEXT TOTEM" % str(relics.get("poc_test_spawn_key")),
		"[%s]  INSTALL ALL %d" % [str(relics.get("poc_grant_all_key")), RelicDefs.all_ids().size()],
		"[%s]  NEXT BOSS SET OF 5" % str(relics.get("poc_boss_set_key")),
		"[%s]  EMPTY BAR + BOSS RACK" % str(relics.get("poc_clear_key")),
		"[%s]  RESET DRONES // NEW CAR" % respawn_dummies_key,
		"[%s]  CRYO BIOME: %s" % [frozen_biome_key, "ON" if bool(relics.get("force_frozen_biome")) else "OFF"],
		"[%s]  TOTEMS: %s" % [str(relics.get("poc_toggle_key")), "ONLINE" if on else "OFFLINE"],
		"[TAB]  MANIFEST // 1-4 PAGES",
		"[%s]  INVENTORY: TOTEM BAR" % str(player.get("inventory_toggle_key")).to_upper(),
	]))

func _process_car(delta: float) -> void:
	_tick_strips(delta)
	_help_t -= delta
	if _help_t <= 0.0:
		_help_t = 0.25
		_refresh_help()
