extends "res://scripts/car_base.gd"
## Testing Room (testing_room_1), cheat-only. It is NOT in RunManager.car_pool, so a run never rolls it; the only way in is the
## TP ROOM cheat list (cheats.gd TESTING_ROOM_SCENE). A clean-room weapons test lab inside a train car:
##   - Test enemies on a hazard-ringed spawn pad (a normal zombie at the start). Every test enemy and summoned boss has an
##     unlimited HP pool (never dies, drops nothing) and pops a floating damage number on every hit.
##   - Six big red buttons along the left wall (walk up, press E): HOLD / CHASE (enemies stand still or come at you),
##     ELEMENT (cycles None / Fire / Water / Earth / Frozen / Poison on every test enemy and the boss), ENEMY TYPE (swaps them
##     for the next enemy in ENEMY_ROSTER), ADD ENEMY (one more, up to max_test_enemies), REMOVE ENEMY (the newest one vanishes, down to none) and SUMMON BOSS (brings out the next
##     boss in BOSS_ROSTER: Surge, Lord of Snow, Cindermaw, Black Knight, The Mutant, Pirate Captain, Abominable Snowman,
##     Undead Demon, then NO BOSS).
##   - Open test floor behind it with range markers every range_marker_step metres (for SPEED / sprint / roll checks).
##   - Panelled lab walls, console banks with live screens, overhead gantry beams and light panels (all shader-built).
## EXIT is open from the start (nothing to clear); leaving carries on with the run like any other car.
## Tune from the Inspector: zombie_* / damage_number_* exports, range markers, light levels.

const _RoomCheats := preload("res://scripts/cheats.gd")

@export_group("Test Enemies")
## Every test enemy and boss here has an unlimited HP pool (never dies, drops nothing) and shows a floating damage number per hit.
## How many enemies are out at the start, and the most the ADD ENEMY button can bring out.
@export_range(1, 12) var start_enemy_count: int = 1
@export_range(1, 24) var max_test_enemies: int = 12
## Which roster entry is out at the start (ENEMY TYPE button cycles through the roster, see ENEMY_ROSTER).
@export var start_enemy_index: int = 0
## Element at the start (the ELEMENT button cycles None, Fire, Water, Earth, Frozen, Poison).
@export_enum("None", "Fire", "Water", "Earth", "Frozen", "Poison") var zombie_element: String = "Earth"
@export var zombie_move_speed: float = 1.7
## Where enemies come out (z: entrance is +17.6, the player starts at 14). Extra enemies spread around it.
@export var zombie_spawn: Vector3 = Vector3(0.0, 0.0, 0.0)
@export var enemy_spread_radius: float = 3.0
@export var show_damage_numbers: bool = true
@export var damage_number_lifetime: float = 0.9
@export var damage_number_color: Color = Color(1.0, 0.86, 0.35)
@export var damage_number_size: int = 72
## Colour of the spawn pad ring.
@export var pad_color: Color = Color(0.08, 0.36, 0.1)
@export_group("Test Bosses")
## True = summoned bosses have an unlimited HP pool too. False = their normal HP (boss_normal_hp) so they can be killed.
@export var boss_unlimited_hp: bool = true
@export var boss_normal_hp: float = 60.0
## Where bosses are summoned (the Conductor engine is pushed further back, it is huge).
@export var boss_spawn: Vector3 = Vector3(0.0, 0.0, -22.0)
## Boss hits on Space Nomad: fraction of max HP per full-strength hit (same default as the boss cars).
@export var boss_attack_damage_fraction: float = 0.2
@export var mutant_slam_damage: float = 30.0
@export_group("Control Buttons")
## The big red buttons along the left wall. Walk up and press E.
@export var button_interact_range: float = 2.4
@export var button_x: float = -10.6
@export var button_first_z: float = 12.0
@export var button_spacing: float = 3.4
@export var button_color: Color = Color(1.0, 0.05, 0.04)
@export_group("Test Floor")
## Range markers on the floor every N metres from the gallery (0 = none).
@export var range_marker_step: float = 10.0
@export var spot_light_energy: float = 3.2
@export var ceiling_light_energy: float = 1.4
@export var screen_scroll_speed: float = 0.35

var _screens: Array[ShaderMaterial] = []

func _init() -> void:
	car_element = "None"
	car_display_name = "TESTING ROOM"

func _init_theme() -> void:
	car_title = "TESTING ROOM"
	accent = Color(0.3, 1.6, 2.2)
	sky_top = Color(0.02, 0.03, 0.05)
	sky_horizon = Color(0.06, 0.08, 0.11)
	fog_color = Color(0.05, 0.08, 0.11)
	fog_density = 0.008
	light_color = Color(0.85, 0.92, 1.0)
	light_energy = 0.25
	ambient_energy = 0.45
	wall_color = Color(0.2, 0.22, 0.25)
	floor_color = Color(0.1, 0.11, 0.12)
	hit_text_color = Color(1.0, 0.86, 0.35)

func _spawn_hidden_chest() -> void:
	pass # test room: no secret chest

func _start_prompt() -> String:
	return "TESTING ROOM // CHEATS ONLY"

# ---------------------------------------------------------------- shaders

const FLOOR_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec3 base_col : source_color = vec3(0.11, 0.12, 0.135);
uniform vec3 seam_col : source_color = vec3(0.03, 0.035, 0.04);
uniform vec3 grid_col : source_color = vec3(0.25, 1.3, 1.9);
uniform float tile = 2.0;
uniform float grid_every = 4.0;
varying vec3 wp;
float h(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p){ vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
void vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment(){
	vec2 p = wp.xz;
	vec2 t = fract(p / tile);
	vec2 id = floor(p / tile);
	float seam = 1.0 - smoothstep(0.0, 0.012, min(min(t.x, 1.0-t.x), min(t.y, 1.0-t.y)));
	float var_ = h(id) * 0.06;
	float brushed = n(vec2(p.x * 40.0, p.y * 1.5)) * 0.05;
	float scuff = smoothstep(0.55, 0.9, n(p * 0.6)) * 0.07;
	vec2 g = abs(fract(p / grid_every + 0.5) - 0.5) * grid_every;
	float grid = 1.0 - smoothstep(0.0, 0.03, min(g.x, g.y));
	vec2 bolt = abs(t - 0.5);
	float bolts = 1.0 - smoothstep(0.035, 0.05, length(abs(t - 0.5) - vec2(0.42)));
	ALBEDO = mix(base_col * (1.0 + var_ + brushed - scuff), seam_col, seam) + bolts * 0.08;
	ROUGHNESS = 0.42 + scuff * 3.0 + seam * 0.4;
	METALLIC = 0.65 - seam * 0.5;
	EMISSION = grid_col * grid * 0.35;
}
"""

const WALL_SHADER := """
shader_type spatial;
uniform vec3 panel_col : source_color = vec3(0.2, 0.22, 0.25);
uniform vec3 seam_col : source_color = vec3(0.04, 0.045, 0.05);
uniform vec3 line_col : source_color = vec3(0.3, 1.6, 2.2);
uniform float panel_w = 3.0;
varying vec3 wp;
varying vec3 wn;
float h(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p){ vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
void vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = abs((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
void fragment(){
	float u = wn.x > 0.5 ? wp.z : wp.x;
	float v = wp.y;
	if (wn.y > 0.5) { u = wp.x; v = wp.z; }
	float pu = fract(u / panel_w);
	float bands = (v < 1.2 ? 0.0 : (v < 4.4 ? 1.0 : 2.0));
	float pv = v < 1.2 ? v / 1.2 : (v < 4.4 ? (v - 1.2) / 3.2 : (v - 4.4) / 2.6);
	float seam = 1.0 - smoothstep(0.0, 0.01, min(pu, 1.0 - pu)) ;
	seam = max(seam, 1.0 - smoothstep(0.0, 0.02, min(pv, 1.0 - pv)));
	float inset = smoothstep(0.03, 0.05, min(pu, 1.0 - pu)) * smoothstep(0.05, 0.08, min(pv, 1.0 - pv));
	vec2 rp = vec2(pu, pv);
	float rivet = 0.0;
	for (int k = 0; k < 4; k++) {
		vec2 c = vec2(k < 2 ? 0.06 : 0.94, (k % 2 == 0) ? 0.1 : 0.9);
		rivet = max(rivet, 1.0 - smoothstep(0.008, 0.014, length((rp - c) * vec2(panel_w, 1.0) * 0.6)));
	}
	float grime = smoothstep(1.6, 0.0, v) * 0.35 + smoothstep(0.5, 0.85, n(vec2(u, v) * 1.3)) * 0.12;
	float tone = h(vec2(floor(u / panel_w), bands)) * 0.07;
	vec3 col = panel_col * (0.92 + tone + inset * 0.08 - grime);
	col = mix(col, seam_col, seam);
	col += rivet * 0.12;
	float stripe = (1.0 - smoothstep(0.0, 0.03, abs(v - 1.2))) * (wn.y > 0.5 ? 0.0 : 1.0);
	ALBEDO = col;
	ROUGHNESS = 0.55 + grime * 0.6 - rivet * 0.3;
	METALLIC = 0.55;
	EMISSION = line_col * stripe * 0.9;
}
"""

const HAZARD_SHADER := """
shader_type spatial;
uniform vec3 a_col : source_color = vec3(1.0, 0.72, 0.05);
uniform vec3 b_col : source_color = vec3(0.03, 0.03, 0.035);
varying vec3 wp;
float h(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment(){
	float s = step(0.5, fract((wp.x + wp.z + wp.y) * 2.2));
	float wear = step(0.82, h(floor(wp.xz * 18.0)));
	ALBEDO = mix(b_col, a_col * (0.85 + 0.15 * h(floor(wp.xz * 4.0))), s * (1.0 - wear * 0.7));
	ROUGHNESS = 0.6;
	METALLIC = 0.2;
}
"""

const SCREEN_SHADER := """
shader_type spatial;
render_mode unshaded;
uniform vec3 tint : source_color = vec3(0.3, 1.5, 2.0);
uniform float scroll = 0.0;
uniform float seed = 0.0;
float h(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453); }
void fragment(){
	vec2 uv = UV;
	float row = floor((uv.y + scroll) * 14.0);
	float len_ = 0.25 + 0.65 * h(vec2(row, 1.0));
	float text = step(uv.x, len_) * step(0.25, fract((uv.y + scroll) * 14.0)) * step(0.3, h(vec2(floor(uv.x * 30.0), row)));
	float graph = 1.0 - smoothstep(0.0, 0.015, abs(uv.y - 0.78 - 0.08 * sin(uv.x * 18.0 + scroll * 20.0 + seed)));
	float scan = 0.85 + 0.15 * sin(uv.y * 240.0);
	float frame = step(0.03, uv.x) * step(uv.x, 0.97) * step(0.04, uv.y) * step(uv.y, 0.96);
	vec3 c = tint * (text * 0.55 + graph * 1.2) * scan * frame + tint * 0.05;
	ALBEDO = c;
}
"""

func _shader_mat(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

# ---------------------------------------------------------------- world

func _build_world() -> void:
	var floor_mat := _shader_mat(FLOOR_SHADER)
	floor_mat.set_shader_parameter("grid_col", Vector3(accent.r, accent.g, accent.b))
	var wall_mat := _shader_mat(WALL_SHADER)
	wall_mat.set_shader_parameter("line_col", Vector3(accent.r, accent.g, accent.b))
	var hazard := _shader_mat(HAZARD_SHADER)
	var steel := _std(Color(0.14, 0.15, 0.17), 0.35, 0.85)
	var steel_dark := _std(Color(0.06, 0.065, 0.075), 0.5, 0.75)
	var trim := _neon(accent * 0.9)
	_build_ground(floor_mat)
	var length := Z_MAX - Z_MIN
	var zc := (Z_MAX + Z_MIN) * 0.5
	# Shell: panelled walls, ceiling, end walls.
	for side in [-1.0, 1.0]:
		var s: float = side
		_add_box(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH + 0.15), WALL_H * 0.5, zc), Vector3(0.3, WALL_H, length), wall_mat, true)
		_add_box(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.1), 0.12, zc), Vector3(0.2, 0.24, length), steel_dark, false) # kick plate
		_add_box(world_root, Vector3(s * (CORRIDOR_HALF_WIDTH - 0.03), WALL_H - 0.4, zc), Vector3(0.05, 0.08, length), trim, false)
	_add_box(world_root, Vector3(0.0, WALL_H * 0.5, Z_MAX + 0.15), Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, WALL_H, 0.3), wall_mat, true)
	_add_box(world_root, Vector3(0.0, WALL_H * 0.5, Z_MIN - 0.15), Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, WALL_H, 0.3), wall_mat, true)
	_add_box(world_root, Vector3(0.0, WALL_H + 0.15, zc), Vector3(CORRIDOR_HALF_WIDTH * 2.0 + 0.6, 0.3, length + 0.6), wall_mat, false)
	# Wall pilasters + overhead gantry beams every 9 m, light panels between them.
	var z := Z_MAX - 4.0
	var i := 0
	while z > Z_MIN + 2.0:
		for side in [-1.0, 1.0]:
			var s: float = side
			var px := s * (CORRIDOR_HALF_WIDTH - 0.35)
			_add_box(world_root, Vector3(px, WALL_H * 0.5, z), Vector3(0.5, WALL_H, 0.7), steel, true)
			_add_box(world_root, Vector3(px - s * 0.26, WALL_H * 0.5, z), Vector3(0.04, WALL_H - 1.0, 0.12), trim, false)
			_add_box(world_root, Vector3(px - s * 0.1, 0.35, z), Vector3(0.7, 0.7, 0.9), steel_dark, false) # footing
		var beam := _add_box(world_root, Vector3(0.0, WALL_H - 0.35, z), Vector3(CORRIDOR_HALF_WIDTH * 2.0, 0.4, 0.5), steel_dark, false)
		beam.name = "Gantry%d" % i
		for k in 7: # beam bolt flanges
			_add_box(world_root, Vector3(-CORRIDOR_HALF_WIDTH + 2.0 + k * 3.7, WALL_H - 0.56, z), Vector3(0.18, 0.06, 0.56), steel, false)
		if z - 4.5 > Z_MIN + 2.0:
			for lx in [-6.0, 0.0, 6.0]:
				var lz := z - 4.5
				_add_box(world_root, Vector3(lx, WALL_H - 0.05, lz), Vector3(2.6, 0.08, 1.1), steel_dark, false)
				_add_box(world_root, Vector3(lx, WALL_H - 0.1, lz), Vector3(2.4, 0.03, 0.9), _neon(Color(0.85, 0.95, 1.0) * 1.6), false)
			_add_light(world_root, Vector3(0.0, WALL_H - 0.8, z - 4.5), Color(0.85, 0.94, 1.0), ceiling_light_energy, 13.0)
		# Console bank against alternate walls.
		if i % 2 == 1:
			_build_console(Vector3((1.0 if i % 4 == 1 else -1.0) * (CORRIDOR_HALF_WIDTH - 0.9), 0.0, z - 4.5), steel, steel_dark, i)
		z -= 9.0
		i += 1
	# Test zombie spawn pad.
	_build_test_pad(Vector3(zombie_spawn.x, 0.0, zombie_spawn.z), hazard, steel, pad_color)
	_add_label3d(world_root, "TEST SUBJECT", Vector3(0.0, 5.2, zombie_spawn.z - 6.0), accent, 110, 0.011).outline_modulate = accent * 0.2
	# Range markers along the open test floor.
	if range_marker_step > 0.0:
		var d := range_marker_step
		while zombie_spawn.z - d > EXIT_Z + 6.0:
			var mz := zombie_spawn.z - d
			_add_box(world_root, Vector3(0.0, 0.006, mz), Vector3(CORRIDOR_HALF_WIDTH * 2.0 - 1.2, 0.01, 0.12), _neon(accent * 0.55), false)
			for side in [-1.0, 1.0]:
				var lbl := _add_label3d(world_root, "%dM" % int(d), Vector3(side * (CORRIDOR_HALF_WIDTH - 2.6), 0.02, mz + 0.6), accent, 96, 0.01)
				lbl.rotation.x = -PI * 0.5
			d += range_marker_step
	# Signage.
	var sign_ := _add_label3d(world_root, "CHEAT TEST LAB // AUTHORISED PERSONNEL ONLY", Vector3(0.0, 5.4, Z_MAX - 0.05), accent, 64, 0.009)
	sign_.rotation.y = PI
	_add_label3d(world_root, "TEST FLOOR", Vector3(0.0, 5.4, Z_MIN + 0.4), accent, 110, 0.012)

func _build_console(pos: Vector3, steel: Material, steel_dark: Material, idx: int) -> void:
	var c := Node3D.new()
	c.position = pos
	c.rotation.y = -PI * 0.5 if pos.x > 0.0 else PI * 0.5
	world_root.add_child(c)
	_add_box(c, Vector3(0.0, 0.5, 0.0), Vector3(3.4, 1.0, 0.9), steel_dark, true)
	var desk := _add_box(c, Vector3(0.0, 1.08, 0.12), Vector3(3.4, 0.08, 0.9), steel, false)
	desk.rotation.x = -0.25
	for k in 12: # key rows
		var kmat := _glow(accent * 0.8 if k % 5 != 0 else Color(2.0, 0.6, 0.2), Color(0.05, 0.05, 0.06), 0.8)
		var key := _add_box(c, Vector3(-1.3 + (k % 6) * 0.5, 1.14 + (k / 6) * 0.02, 0.05 + (k / 6) * 0.22), Vector3(0.3, 0.03, 0.12), kmat, false)
		key.rotation.x = -0.25
	_add_box(c, Vector3(0.0, 1.9, -0.4), Vector3(3.2, 1.3, 0.12), steel_dark, false)
	for k in 2:
		var scr := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.45, 1.1)
		scr.mesh = q
		var sm := _shader_mat(SCREEN_SHADER)
		sm.set_shader_parameter("tint", Vector3(accent.r, accent.g, accent.b) if k == 0 else Vector3(1.6, 0.9, 0.3))
		sm.set_shader_parameter("seed", float(idx * 3 + k))
		scr.material_override = sm
		scr.position = Vector3(-0.78 + k * 1.56, 1.9, -0.33)
		scr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.add_child(scr)
		_screens.append(sm)
	var glow := _add_light(c, Vector3(0.0, 1.9, 0.6), accent.clamp(Color(0, 0, 0), Color(1, 1, 1)), 0.6, 4.0)
	glow.shadow_enabled = false

func _build_test_pad(pos: Vector3, hazard: Material, steel: Material, col: Color) -> void:
	_add_cyl(world_root, pos + Vector3(0.0, 0.04, 0.0), 1.25, 0.08, hazard, false)
	_add_cyl(world_root, pos + Vector3(0.0, 0.06, 0.0), 1.02, 0.08, steel, false)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.98
	tm.outer_radius = 1.04
	ring.mesh = tm
	ring.material_override = _glow(col * 1.6, col * 0.3, 2.0)
	ring.position = pos + Vector3(0.0, 0.1, 0.0)
	ring.scale = Vector3(1.0, 0.3, 1.0)
	world_root.add_child(ring)
	var sp := SpotLight3D.new()
	sp.position = pos + Vector3(0.0, WALL_H - 0.6, 0.6)
	sp.rotation.x = -PI * 0.5 + 0.1
	sp.spot_range = WALL_H + 1.0
	sp.spot_angle = 22.0
	sp.light_energy = spot_light_energy
	sp.light_color = Color(1.0, 0.97, 0.92).lerp(col.clamp(Color(0, 0, 0), Color(1, 1, 1)), 0.25)
	sp.shadow_enabled = true
	world_root.add_child(sp)

# ---------------------------------------------------------------- test enemies

## ENEMY TYPE roster: [label, script, props]. Only enemies that work on a flat floor without their own car's terrain/nav.
const ENEMY_ROSTER := [
	["ZOMBIE SHAMBLER", "res://scripts/zombie_enemy.gd", {"kind": 0}],
	["ZOMBIE RUNNER", "res://scripts/zombie_enemy.gd", {"kind": 1}],
	["ZOMBIE BRUTE", "res://scripts/zombie_enemy.gd", {"kind": 2}],
	["ASYLUM HOLLOW", "res://scripts/asylum_undead.gd", {"kind": 0, "move_speed": 2.2, "telegraph_time": 0.5, "strike_range": 1.7, "recover_time": 1.0, "aggro_range": 40.0, "contact_damage": 10.0}],
	["UNDEAD KNIGHT", "res://scripts/asylum_undead.gd", {"kind": 1, "move_speed": 1.6, "telegraph_time": 0.8, "strike_range": 2.5, "recover_time": 1.3, "aggro_range": 40.0, "contact_damage": 18.0}],
	["PIRATE CUTLASS", "res://scripts/pirate_crew_enemy.gd", {"role": 0, "look": 0, "wears_hat": true, "pose": &"idle", "aggro_range": 40.0, "contact_damage": 10.0}],
	["PIRATE AXEMAN", "res://scripts/pirate_crew_enemy.gd", {"role": 1, "look": 2, "wears_hat": false, "pose": &"idle", "aggro_range": 40.0, "contact_damage": 12.0}],
	["PIRATE GUNNER", "res://scripts/pirate_crew_enemy.gd", {"role": 2, "look": 1, "wears_hat": false, "pose": &"aim", "aggro_range": 40.0, "contact_damage": 8.0}],
	["TIDE CRAB", "res://scripts/island_enemy.gd", {"kind": 0, "move_speed": 2.0}],
	["VENUS FLYTRAP", "res://scripts/jungle_enemy.gd", {"kind": 0}],
	["EVIL FLOWER", "res://scripts/jungle_enemy.gd", {"kind": 1}],
	["TICK MONSTER", "res://scripts/jungle_enemy.gd", {"kind": 2}],
]
const ELEMENT_CYCLE := ["None", "Fire", "Water", "Earth", "Frozen", "Poison"]
## BOSS button cycle: [label, script]. The last entry sends the boss away.
const BOSS_ROSTER := [
	["SURGE", "res://scripts/reactor_boss.gd"],
	["LORD OF SNOW", "res://scripts/frost_boss.gd"],
	["CINDERMAW", "res://scripts/conductor_boss.gd"],
	["BLACK KNIGHT", "res://scripts/knight_boss.gd"],
	["THE MUTANT", "res://scripts/mutant_boss.gd"],
	["PIRATE CAPTAIN", "res://scripts/pirate_boss.gd"],
	["ABOMINABLE SNOWMAN", "res://scripts/abominable_snowman_boss.gd"],
	["UNDEAD DEMON", "res://scripts/asylum_demon_boss.gd"],
	["NO BOSS", ""],
]
const NavScript := preload("res://scripts/testing_room_nav.gd")
## HP pool of a test enemy / boss with unlimited HP (refilled after every hit, so it never reaches 0).
const POOL := 1000000000.0

var _test_enemies: Array[Node3D] = []
var _enemy_index: int = 0
var _element_index: int = 0
var _hold: bool = false
var _anchors: Dictionary = {} # instance id -> Vector3 held position
var _boss: Node3D
var _boss_index: int = -1
var _boss_last_hp: float = 0.0
var _buttons: Array[Dictionary] = []
var _near_button: int = -1

func _post_build() -> void:
	_enemy_index = posmod(start_enemy_index, ENEMY_ROSTER.size())
	_element_index = maxi(ELEMENT_CYCLE.find(zombie_element), 0)
	for i in clampi(start_enemy_count, 1, max_test_enemies):
		_spawn_test_enemy()
	_build_buttons()
	_refresh_buttons()
	# Nothing to clear: EXIT is open from the start.
	exit_locked = false
	if exit_blocker != null:
		exit_blocker.queue_free()
		exit_blocker = null

func _element() -> String:
	var el: String = ELEMENT_CYCLE[_element_index]
	return "" if el == "None" else el

func _enemy_spot(i: int) -> Vector3:
	if i == 0:
		return zombie_spawn
	var a := float(i) * 2.39996 # golden angle spiral around the pad
	var r := enemy_spread_radius * sqrt(float(i) / float(maxi(max_test_enemies, 1)) + 0.25)
	return zombie_spawn + Vector3(cos(a) * r, 0.0, sin(a) * r)

func _spawn_test_enemy() -> void:
	if _test_enemies.size() >= max_test_enemies:
		return
	var entry: Array = ENEMY_ROSTER[_enemy_index]
	var scr := load(str(entry[1])) as Script
	if scr == null:
		return
	var props := {
		"hp": 1.0,
		"move_speed": zombie_move_speed,
		"enemy_element": _element(),
		"bounds": _enemy_bounds(),
		"home": _enemy_spot(_test_enemies.size()),
	}
	props.merge(entry[2], true)
	var e := _spawn_enemy(scr, props, _enemy_spot(_test_enemies.size()), 0.0, "enemy_test_%d" % _test_enemies.size(), false)
	e.set("hp", POOL)
	e.set("max_hp", POOL)
	_test_enemies.append(e)
	_anchors[e.get_instance_id()] = e.global_position

## REMOVE ENEMY: the newest test enemy vanishes in a puff (no death, no drops). Down to none.
func _remove_test_enemy() -> void:
	while not _test_enemies.is_empty() and not is_instance_valid(_test_enemies.back()):
		_test_enemies.pop_back()
	if _test_enemies.is_empty():
		return
	var e: Node3D = _test_enemies.pop_back()
	_anchors.erase(e.get_instance_id())
	enemies.erase(e)
	e.remove_from_group("blade_target")
	e.set("alive", false)
	e.set_process(false)
	var tw := e.create_tween()
	tw.tween_property(e, "scale", Vector3.ONE * 0.05, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(e.queue_free)

func _swap_enemy_type() -> void:
	var n := _test_enemies.size()
	for e in _test_enemies:
		if is_instance_valid(e):
			e.remove_from_group("blade_target")
			enemies.erase(e)
			e.queue_free()
	_test_enemies.clear()
	_anchors.clear()
	_enemy_index = (_enemy_index + 1) % ENEMY_ROSTER.size()
	for i in n:
		_spawn_test_enemy()

func _apply_element() -> void:
	var el := _element()
	for e in _test_enemies:
		if is_instance_valid(e):
			e.set("enemy_element", el)
	if _boss != null and is_instance_valid(_boss):
		_boss.set("enemy_element", el)

func _set_hold(on: bool) -> void:
	_hold = on
	_anchors.clear()
	for e in _test_enemies:
		if is_instance_valid(e):
			_anchors[e.get_instance_id()] = e.global_position
	if _boss != null and is_instance_valid(_boss):
		_anchors[_boss.get_instance_id()] = _boss.global_position

## Unlimited HP + damage numbers for every test enemy, and HOLD keeps them where they stood.
func _tick_test_enemies() -> void:
	for e in _test_enemies:
		if not is_instance_valid(e):
			continue
		var hp := float(e.get("hp"))
		if hp < POOL:
			_pop_number(e, POOL - hp)
			e.set("hp", POOL)
		if _hold:
			_pin(e)
	if _hold and _boss != null and is_instance_valid(_boss):
		_pin(_boss)

func _pin(n: Node3D) -> void:
	var id := n.get_instance_id()
	if not _anchors.has(id):
		_anchors[id] = n.global_position
	var a: Vector3 = _anchors[id]
	n.global_position = Vector3(a.x, n.global_position.y, a.z)

func _pop_number(target: Node3D, amount: float) -> void:
	if not show_damage_numbers or amount <= 0.0:
		return
	var l := Label3D.new()
	l.text = str(int(round(amount))) if absf(amount - round(amount)) < 0.05 else "%.1f" % amount
	l.font_size = damage_number_size
	l.pixel_size = 0.005
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.modulate = damage_number_color
	l.outline_size = 12
	l.outline_modulate = Color(0.1, 0.02, 0.0, 0.9)
	if project_font != null:
		l.font = project_font
	add_child(l)
	var c: Vector3 = target.call("get_hit_center") if target.has_method("get_hit_center") else target.global_position + Vector3(0.0, 1.5, 0.0)
	l.global_position = c + Vector3(randf_range(-0.3, 0.3), 1.0, randf_range(-0.1, 0.1))
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "global_position:y", l.global_position.y + 1.1, damage_number_lifetime).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, damage_number_lifetime * 0.5).set_delay(damage_number_lifetime * 0.5)
	tw.chain().tween_callback(l.queue_free)

# ---------------------------------------------------------------- test bosses

func _summon_next_boss() -> void:
	_dismiss_boss()
	_boss_index = (_boss_index + 1) % BOSS_ROSTER.size()
	var entry: Array = BOSS_ROSTER[_boss_index]
	if str(entry[1]) == "":
		var bm := get_node_or_null("/root/BossMusic")
		if bm != null and bm.has_method("stop"):
			bm.call("stop")
		return
	var scr := load(str(entry[1])) as Script
	if scr == null:
		return
	var b: Node3D = scr.new()
	b.name = "boss_test_%d" % _boss_index
	b.set("player", player)
	var hp := POOL if boss_unlimited_hp else maxf(boss_normal_hp, 1.0)
	b.set("max_hp", hp)
	b.set("hp", hp)
	b.set("relic_drop_count", 0)
	var el := _element()
	if el != "":
		b.set("enemy_element", el)
	var room := Rect2(-CORRIDOR_HALF_WIDTH + 1.6, EXIT_Z + 4.0, (CORRIDOR_HALF_WIDTH - 1.6) * 2.0, 12.0 - (EXIT_Z + 4.0))
	var at := boss_spawn
	var wake := ""
	match _boss_index:
		0: # Surge
			b.set("bounds_x", CORRIDOR_HALF_WIDTH - 0.8)
		1: # Lord of Snow
			b.set("bounds", room)
			b.set("obstacles", [])
			b.set("descend_to", at + Vector3(0.0, 0.0, 3.0))
			b.set("halberd_rest", Transform3D(Basis(), at + Vector3(1.4, 0.0, 0.0)))
			wake = "wake"
		2: # Cindermaw
			var scale_ := float(b.get("model_scale")) if b.get("model_scale") != null else 1.0
			var half := 5.7 * scale_
			at = Vector3(0.0, 0.0, maxf(boss_spawn.z - 10.0, Z_MIN + 3.0 + half))
			b.set("bounds_x", CORRIDOR_HALF_WIDTH - 3.0)
			b.set("bounds_z_min", Z_MIN + 2.2 + half)
			b.set("bounds_z_max", 12.0 - half)
			b.set("arena_rect", Rect2(-CORRIDOR_HALF_WIDTH + 1.6, Z_MIN + 1.0, (CORRIDOR_HALF_WIDTH - 1.6) * 2.0, (Z_MAX - 2.5) - (Z_MIN + 1.0)))
			b.set("limb_rect", Rect2(-CORRIDOR_HALF_WIDTH + 0.8, Z_MIN + 0.8, (CORRIDOR_HALF_WIDTH - 0.8) * 2.0, (Z_MAX - Z_MIN) - 1.6))
			var lanes: Array[float] = [-6.0, 0.0, 6.0]
			b.set("lanes", lanes)
		3: # Black Knight
			b.set("bounds", room)
			b.set("obstacles", [])
			var rects: Array[Rect2] = []
			b.set("obstacle_rects", rects)
			b.set("descend_to", at + Vector3(0.0, 0.0, 3.0))
			b.set("sword_plant", at + Vector3(1.5, 0.0, 2.0))
			wake = "wake"
		4: # The Mutant
			var scale_ := float(b.get("boss_scale")) if b.get("boss_scale") != null else 2.2
			var nav: RefCounted = NavScript.new()
			nav.call("build_open", Rect2(room.position, room.size), 0.4 * scale_)
			var pnav: RefCounted = NavScript.new()
			pnav.call("build_open", Rect2(room.position, room.size), 0.45)
			b.set("nav", nav)
			b.set("player_nav", pnav)
			at = nav.call("nearest_free", at)
			wake = "wake"
		5: # Pirate Captain
			b.set("bounds", room)
			b.set("arena_start", at)
			b.set("deck_start", at)
		6: # Abominable Snowman
			b.set("bounds", room)
			b.set("obstacles", [])
			b.set("landing_spot", at)
			wake = "summon"
		7: # Undead Demon
			b.set("bounds", room)
			b.set("obstacles", [])
			b.set("floor_y", 0.0)
			b.set("sky_hole", Rect2(at.x - 4.0, at.z - 6.0, 8.0, 12.0))
			b.set("sky_ceiling_y", WALL_H)
			wake = "drop_in"
	if _boss_index in [1, 3]:
		b.transform = Transform3D(Basis(), at)
	else:
		b.position = at
	add_child(b)
	_boss = b
	_boss_last_hp = hp
	_anchors[b.get_instance_id()] = at
	b.connect("hit_player", _on_test_boss_hit)
	if b.has_signal("slam_hit_player"):
		b.connect("slam_hit_player", _on_test_boss_flat_hit)
	if b.has_signal("slammed"):
		b.connect("slammed", _on_test_boss_slammed)
	b.connect("hp_changed", _on_test_boss_hp)
	b.connect("defeated", _on_test_boss_defeated)
	match wake:
		"wake", "summon":
			b.call_deferred(wake)
		"drop_in":
			b.call_deferred("drop_in", at + Vector3(0.0, 16.0, 3.0), at)
	var bm := get_node_or_null("/root/BossMusic")
	if bm != null and bm.has_method("play"):
		bm.call("play")
	_show_banner(_RoomCheats.display_name(str(entry[0])))

func _dismiss_boss() -> void:
	if _boss != null and is_instance_valid(_boss):
		_anchors.erase(_boss.get_instance_id())
		_boss.remove_from_group("blade_target")
		_boss.queue_free()
	_boss = null

func _boss_mult(src: Node) -> float:
	var el := str(src.get("enemy_element")) if src != null and src.get("enemy_element") != null else ""
	return Elements.get_multiplier(el, Elements.starting_weapon_element) if el != "" else 1.0

## hit_player: Surge sends (source); Snowman / Demon send (source, flat damage); the rest (source, fraction of a full hit).
func _on_test_boss_hit(src: Node3D, amount: float = -1.0) -> void:
	if is_exiting or player == null or PlayerHealth.is_dead:
		return
	var dmg: float
	if amount < 0.0:
		dmg = PlayerHealth.max_health * boss_attack_damage_fraction * float(src.get("hit_damage_multiplier") if src.get("hit_damage_multiplier") != null else 1.0)
	elif _boss_index == 6 or _boss_index == 7:
		dmg = amount * _boss_mult(src)
	else:
		dmg = PlayerHealth.max_health * boss_attack_damage_fraction * amount * _boss_mult(src)
	if PlayerHealth.damage(dmg):
		_show_banner("HIT // -%d HP" % int(round(dmg)))

func _on_test_boss_flat_hit(_src: Node3D, amount: float) -> void:
	if not is_exiting and player != null and not PlayerHealth.is_dead and PlayerHealth.damage(amount):
		_show_banner("HIT // -%d HP" % int(round(amount)))

func _on_test_boss_slammed(src: Node3D) -> void:
	_on_test_boss_flat_hit(src, mutant_slam_damage * _boss_mult(src))

func _on_test_boss_hp(hp: float, max_hp: float) -> void:
	if _boss == null or not is_instance_valid(_boss):
		return
	_pop_number(_boss, _boss_last_hp - hp)
	if boss_unlimited_hp and hp > 0.0:
		_boss.set("hp", max_hp)
		_boss_last_hp = max_hp
	else:
		_boss_last_hp = hp

func _on_test_boss_defeated(_b: Variant = null) -> void:
	_boss = null
	var bm := get_node_or_null("/root/BossMusic")
	if bm != null and bm.has_method("stop"):
		bm.call("stop")

# ---------------------------------------------------------------- big red buttons

const BUTTON_DEFS := [
	["hold", "HOLD / CHASE"],
	["element", "ELEMENT"],
	["type", "ENEMY TYPE"],
	["add", "ADD ENEMY"],
	["remove", "REMOVE ENEMY"],
	["boss", "SUMMON BOSS"],
]

func _build_buttons() -> void:
	var steel := _std(Color(0.13, 0.14, 0.16), 0.35, 0.85)
	var steel_dark := _std(Color(0.05, 0.055, 0.065), 0.5, 0.75)
	var hazard := _shader_mat(HAZARD_SHADER)
	var chrome := _std(Color(0.75, 0.77, 0.8), 0.15, 1.0)
	for i in BUTTON_DEFS.size():
		var root := Node3D.new()
		root.position = Vector3(button_x, 0.0, button_first_z - i * button_spacing)
		root.rotation.y = PI * 0.5 # faces +x, into the room
		world_root.add_child(root)
		# Hex pedestal: plinth, hazard band, column, angled top plate.
		_hex(root, 0.62, 0.62, 0.14, steel_dark, Vector3(0.0, 0.07, 0.0))
		_hex(root, 0.5, 0.5, 0.12, hazard, Vector3(0.0, 0.2, 0.0))
		_hex(root, 0.42, 0.36, 0.78, steel, Vector3(0.0, 0.65, 0.0))
		for k in 6: # corner ribs
			var a := TAU * (k + 0.5) / 6.0
			_add_box(root, Vector3(cos(a) * 0.4, 0.65, sin(a) * 0.4), Vector3(0.05, 0.74, 0.05), chrome, false).rotation.y = -a
		var top := Node3D.new()
		top.position = Vector3(0.0, 1.08, 0.0)
		top.rotation.x = -0.32 # tilted toward the player
		root.add_child(top)
		_hex(top, 0.55, 0.5, 0.1, steel_dark, Vector3.ZERO)
		var bezel := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.27
		tm.outer_radius = 0.34
		bezel.mesh = tm
		bezel.material_override = chrome
		bezel.position = Vector3(0.0, 0.06, 0.0)
		top.add_child(bezel)
		var cap := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.28
		sm.height = 0.3
		sm.is_hemisphere = true
		cap.mesh = sm
		var red := StandardMaterial3D.new()
		red.albedo_color = button_color
		red.roughness = 0.12
		red.metallic = 0.0
		red.clearcoat_enabled = true
		red.clearcoat = 1.0
		red.rim_enabled = true
		red.rim = 0.5
		red.emission_enabled = true
		red.emission = button_color
		red.emission_energy_multiplier = 0.9
		cap.material_override = red
		cap.position = Vector3(0.0, 0.06, 0.0)
		top.add_child(cap)
		var glow := _add_light(root, Vector3(0.6, 1.4, 0.0), Color(1.0, 0.15, 0.1), 0.8, 3.0)
		glow.shadow_enabled = false
		var title := _add_label3d(root, str(BUTTON_DEFS[i][1]), Vector3(0.0, 2.05, 0.0), Color(1.0, 0.25, 0.2), 64, 0.0055)
		title.outline_modulate = Color(0.15, 0.0, 0.0, 0.95)
		title.rotation.y = -PI * 0.5
		var state := _add_label3d(root, "", Vector3(0.0, 1.7, 0.0), Color(0.95, 0.97, 1.0), 44, 0.0045)
		state.outline_modulate = Color(0.0, 0.0, 0.0, 0.9)
		state.rotation.y = -PI * 0.5
		_buttons.append({"id": str(BUTTON_DEFS[i][0]), "root": root, "cap": cap, "mat": red, "state": state, "title": str(BUTTON_DEFS[i][1])})

## Hexagonal prism (6-sided cylinder).
func _hex(parent: Node3D, bottom: float, top: float, height: float, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = bottom
	cm.top_radius = top
	cm.height = height
	cm.radial_segments = 6
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _refresh_buttons() -> void:
	for b in _buttons:
		var lbl := b["state"] as Label3D
		match str(b["id"]):
			"hold":
				lbl.text = "ENEMIES HOLD STILL" if _hold else "ENEMIES CHASE YOU"
			"element":
				lbl.text = str(ELEMENT_CYCLE[_element_index]).to_upper()
				lbl.modulate = _element_label_color(str(ELEMENT_CYCLE[_element_index]))
			"type":
				lbl.text = str(ENEMY_ROSTER[_enemy_index][0])
			"add", "remove":
				lbl.text = "%d / %d OUT" % [_test_enemies.size(), max_test_enemies]
			"boss":
				var nxt: Array = BOSS_ROSTER[(_boss_index + 1) % BOSS_ROSTER.size()]
				var cur := str(BOSS_ROSTER[_boss_index][0]) if _boss_index >= 0 and _boss != null and is_instance_valid(_boss) else "NONE"
				lbl.text = "OUT: %s\nNEXT: %s" % [cur, str(nxt[0])]

func _element_label_color(el: String) -> Color:
	match el:
		"Fire": return Color(1.0, 0.4, 0.1)
		"Water": return Color(0.25, 0.6, 1.0)
		"Earth": return Color(0.1, 0.42, 0.14)
		"Frozen": return Color(0.65, 0.93, 1.0)
		"Poison": return Color(0.45, 1.0, 0.05)
	return Color(0.95, 0.97, 1.0)

func _press_button(i: int) -> void:
	var b: Dictionary = _buttons[i]
	match str(b["id"]):
		"hold":
			_set_hold(not _hold)
		"element":
			_element_index = (_element_index + 1) % ELEMENT_CYCLE.size()
			_apply_element()
		"type":
			_swap_enemy_type()
		"add":
			_spawn_test_enemy()
		"remove":
			_remove_test_enemy()
		"boss":
			_summon_next_boss()
	_refresh_buttons()
	var cap := b["cap"] as MeshInstance3D
	var mat := b["mat"] as StandardMaterial3D
	var tw := create_tween()
	tw.tween_property(cap, "position:y", -0.04, 0.06)
	tw.parallel().tween_property(mat, "emission_energy_multiplier", 4.0, 0.06)
	tw.tween_property(cap, "position:y", 0.06, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mat, "emission_energy_multiplier", 0.9, 0.3)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E and _near_button >= 0:
		if player != null and bool(player.get("controls_enabled")) and not PlayerHealth.is_dead and not is_exiting:
			_press_button(_near_button)
			get_viewport().set_input_as_handled()
			return
	super._unhandled_input(event)

func _tick_buttons() -> void:
	var best := -1
	var best_d := button_interact_range
	for i in _buttons.size():
		var r := _buttons[i]["root"] as Node3D
		var d := Vector2(r.global_position.x - player.global_position.x, r.global_position.z - player.global_position.z).length()
		if d < best_d:
			best_d = d
			best = i
	if best != _near_button:
		_near_button = best
		_set_key_prompt("" if best < 0 else "E // %s" % str(_buttons[best]["title"]))
	if _buttons.size() > 4 and _boss == null:
		pass

func _process_car(delta: float) -> void:
	for k in _screens.size():
		var sm := _screens[k]
		sm.set_shader_parameter("scroll", pulse_time * screen_scroll_speed * (1.0 + 0.3 * (k % 3)))
	_tick_test_enemies()
	_tick_buttons()
