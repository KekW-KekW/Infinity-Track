extends "res://scripts/car_base.gd"
## Western Car, "CAR 404: DEADWOOD TERMINAL / SALOON CAR" (western_car_1).
## Twice a standard car both ways: 52 m wide and 181 m long, with a 25 m dusty main street between two raised boardwalks.
## Arched corrugated-metal / timber hull with steel ribs, clerestory windows, roof skylights with light shafts, tie-beam
## trusses, draped cables and hanging lanterns; riveted bulkheads with swinging saloon gangway doors at both ends.
## Left of the street (as you walk in): crate yard, stairs up to the balcony, the two-story THE LAST STOP SALOON with its
## bar, the card hall (green-felt poker tables, piano) and the saloon's back room with the Six-Shooter strongbox.
## Right of the street: GENERAL STORE and GUNSMITH stalls, the JAIL / MARSHAL office with barred cells, the freight wagon and
## crates. Robotic Cowboys (cowboy_enemy.gd) hold the street; a tumbleweed rolls through every few seconds.
## Everything is built in code (meshes batched per bay / building by the Geo batcher in cowboy_enemy.gd).

const CowboyScript := preload("res://scripts/cowboy_enemy.gd")
const PatronScript := preload("res://scripts/saloon_patron.gd")
const Geo := CowboyScript.Geo
const WeaponDrops := preload("res://scripts/weapon_drops.gd")
const WeaponModels := preload("res://scripts/weapon_archetype_models.gd")
const ItemPickupScript := preload("res://scripts/item_pickup.gd")
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")

## Hull half width (a standard car is 13) and its two ends (a standard car ends at -73).
const HW := 26.0
const ZA := 17.6
const ZB := -163.6
const BAYS := 15
const BAY := 12.08
## Boardwalk: inner edge, height, building fronts and backs.
const DECK_X := 12.6
const D := 0.34
const FRONT := 16.0
const BACK := 25.3
const STORY := 4.6
## Hull section: vertical walls to SPRING_H, then a flattened arch RISE higher.
const SPRING_H := 7.0
const RISE := 8.0
const ARCH_SEG := 26
const ARCH_EXP := 0.6
const TIE_Y := 11.6
## The base car's EXIT gate (portal, trigger, blocker) moved to the far end of the doubled car.
const EXIT_SHIFT := -90.6
const EXIT_PORTAL_Z := -159.7
const EXIT_WALL_Z := -160.15
const CREAM := Color(0.95, 0.84, 0.6)
const WARM := Color(1.0, 0.72, 0.4)

const SKULL := [0.0, 0.42, 0.2, 0.44, 0.33, 0.36, 0.36, 0.2, 0.3, 0.05, 0.19, -0.14, 0.15, -0.4, 0.11, -0.62, 0.0, -0.69]
const HORN := [0.33, 0.37, 0.56, 0.37, 0.8, 0.47, 0.95, 0.68, 0.97, 0.98, 0.86, 0.74, 0.7, 0.58, 0.5, 0.5, 0.34, 0.47]
const EYE := [0.1, 0.2, 0.17, 0.27, 0.25, 0.22, 0.24, 0.12, 0.15, 0.1]
const NOSE := [0.04, -0.46, 0.06, -0.58]

@export_group("Robotic Cowboys")
## Cowboys standing out in the open street. Most of the car's enemies are the townsfolk below.
@export var cowboy_count: int = 2
@export var cowboy_hp: float = 3.0
## Damage of one cowboy round.
@export var cowboy_shot_damage: float = 8.0
## Every gun in the car is a Six-Shooter: this many rounds, then a reload that takes this many seconds.
@export var cowboy_cylinder_rounds: int = 6
@export var cowboy_reload_time: float = 20.0
## Half width of the strip of street the cowboys fight in (street props stand outside it).
@export var cowboy_street_half_width: float = 8.6
@export_group("Saloon Patrons")
## Robots sitting and drinking in front of the saloon. When the player comes close (or hits one) they drop the drink,
## get up, draw a Six-Shooter and fight; they count for the EXIT.
@export var patrons_enabled: bool = true
## How many of the eight seats are taken.
@export_range(0, 8, 1) var patron_count: int = 8
## Standing height of a patron in metres (each one varies a little around it; the cowboys are 2.0).
@export var patron_height: float = 1.9
## A seated patron gets up and fights when the player comes this close.
@export var patron_wake_range: float = 13.0
## Workers (barkeep, shopkeeper, gunsmith, deputy) and customers standing inside the buildings; they fight too.
@export var townsfolk_enabled: bool = true
@export var townsfolk_wake_range: float = 11.0
@export_group("Tumbleweed Hazard")
## Seconds between tumbleweeds.
@export var tumbleweed_interval: float = 3.0
@export var tumbleweed_damage: float = 5.0
@export var tumbleweed_speed_min: float = 6.0
@export var tumbleweed_speed_max: float = 9.5
@export var tumbleweed_radius: float = 0.62
## A tumbleweed starts this far from the player (metres) and rolls off in a random direction.
@export var tumbleweed_spawn_min: float = 7.0
@export var tumbleweed_spawn_max: float = 16.0
@export var tumbleweed_lifetime: float = 14.0
@export var tumbleweed_max_alive: int = 8
@export_group("Saloon Chest")
## Rarity odds of the Six-Shooter in the back-of-saloon strongbox (they are normalised, so they need not total 100).
@export var chest_odds_uncommon: float = 64.0
@export var chest_odds_rare: float = 28.0
@export var chest_odds_epic: float = 5.0
@export var chest_odds_legend: float = 3.0
@export var chest_interact_range: float = 2.6
@export_group("Atmosphere")
@export var lantern_light_energy: float = 2.3
@export var lantern_light_range: float = 14.0
@export var neon_light_energy: float = 2.2
@export_range(0.0, 0.6, 0.01) var light_shaft_strength: float = 0.1
## Half width of the dusty dirt strip down the middle of the plank street.
@export var street_dust_half_width: float = 8.5
@export_group("Graphics Pass")
## Master switch for the Graphics Pass layers in this car (visual only).
@export var graphics_pass_enabled: bool = true
## 0 off, 1 low, 2 medium, 3 high.
@export_range(0, 3, 1) var graphics_quality_tier: int = 2
@export var foliage_density: float = 1.0
@export var foliage_wind_strength: float = 0.4
@export var ambient_particle_amount: float = 1.0
@export var emissive_fake_light_strength: float = 0.5
@export var god_ray_strength: float = 0.6
@export var volumetric_fog_scale: float = 1.0
@export var color_grade_strength: float = 0.7
@export var enemy_rim_strength: float = 0.5
@export var procedural_seed: int = 1337
## Thin warm dust haze (volumetric fog) in the hull; kept low so the street and the cowboys always read.
@export var gp_haze_density: float = 0.0028
@export_group("Swinging Doors")
@export var door_swing_stiffness: float = 26.0
@export var door_swing_damping: float = 3.2
@export var door_push_strength: float = 7.0

const WOOD_CODE := """
shader_type spatial;
uniform vec3 col_a : source_color = vec3(0.4, 0.28, 0.17);
uniform vec3 col_b : source_color = vec3(0.25, 0.16, 0.1);
uniform vec3 dust_col : source_color = vec3(0.66, 0.53, 0.37);
uniform vec3 paint_col : source_color = vec3(0.45, 0.12, 0.08);
uniform float plank_w = 0.3;
uniform float plank_len = 4.0;
uniform float horizontal = 0.0;
uniform float floor_cross = 0.0;
uniform float dust = 0.2;
uniform float street_half = 0.0;
uniform float paint = 0.0;
uniform float rough = 0.86;
varying vec3 wp;
varying vec3 wn;
float h21(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vn(p);
		p = p * 2.03 + vec2(17.1, 9.3);
		a *= 0.5;
	}
	return s;
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 an = abs(wn);
	vec2 uv;
	if (an.y > 0.7) {
		uv = mix(vec2(wp.x, wp.z), vec2(wp.z, wp.x), floor_cross);
	} else if (an.x > an.z) {
		uv = mix(vec2(wp.z, wp.y), vec2(wp.y, wp.z), horizontal);
	} else {
		uv = mix(vec2(wp.x, wp.y), vec2(wp.y, wp.x), horizontal);
	}
	float u = uv.x / plank_w;
	float id = floor(u);
	float fu = fract(u);
	float v = (uv.y + h21(vec2(id, 3.7)) * plank_len) / plank_len;
	float jid = floor(v);
	float fv = fract(v);
	float tone = h21(vec2(id, jid));
	vec3 c = mix(col_b, col_a, tone);
	float grain = fbm(vec2(u * 6.0 + tone * 20.0, uv.y * 0.9));
	c *= 0.76 + 0.44 * grain;
	c *= 0.9 + 0.16 * vn(vec2(u * 28.0, uv.y * 0.35 + id));
	if (paint > 0.0) {
		float pm = smoothstep(0.85 - paint, 1.1 - paint, fbm(uv * 1.7 + 5.0) * 0.7 + tone * 0.2 + 0.3 * vn(vec2(u * 3.0, uv.y * 0.5)));
		c = mix(c, paint_col * (0.72 + 0.4 * grain), pm);
	}
	float gap = smoothstep(0.0, 0.035, fu) * smoothstep(0.0, 0.035, 1.0 - fu);
	float joint = smoothstep(0.0, 0.006, fv) * smoothstep(0.0, 0.006, 1.0 - fv);
	c *= mix(0.22, 1.0, gap * joint);
	vec2 nq = vec2((abs(fu - 0.5) - 0.3) * plank_w, min(fv, 1.0 - fv) * plank_len - 0.07);
	c *= mix(0.4, 1.0, smoothstep(0.011, 0.02, length(nq)));
	float up = step(0.7, wn.y);
	float d = dust * smoothstep(0.35, 0.75, fbm(wp.xz * 0.35 + 3.0)) * up;
	vec3 dc = dust_col;
	if (street_half > 0.0) {
		float edge = street_half * (0.8 + 0.4 * fbm(vec2(wp.z * 0.12, 1.3)));
		float st = (1.0 - smoothstep(edge - 2.5, edge + 0.6, abs(wp.x))) * up;
		d = max(d, st * (0.7 + 0.3 * fbm(wp.xz * 1.3)));
		dc = dust_col * (0.8 + 0.32 * fbm(vec2(wp.x * 2.2, wp.z * 0.08))) * (0.9 + 0.2 * vn(wp.xz * 9.0));
	}
	c = mix(c, dc, clamp(d, 0.0, 1.0));
	ALBEDO = c;
	ROUGHNESS = rough;
	METALLIC = 0.0;
}
"""

const METAL_CODE := """
shader_type spatial;
uniform vec3 col : source_color = vec3(0.4, 0.4, 0.38);
uniform vec3 rust_col : source_color = vec3(0.4, 0.2, 0.09);
uniform vec3 axis = vec3(0.0, 0.0, 1.0);
uniform float pitch = 0.36;
uniform float ridge = 0.6;
uniform float rust = 0.5;
uniform float seam = 3.0;
uniform float rivets = 0.0;
varying vec3 wp;
varying vec3 wn;
float h21(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vn(p);
		p = p * 2.03 + vec2(17.1, 9.3);
		a *= 0.5;
	}
	return s;
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 an = abs(wn);
	float a = dot(wp, axis);
	float b = mix(wp.y, wp.x + wp.z - a, an.y * an.y);
	float ph = a * 6.28318 / pitch;
	vec3 c = col * (0.9 + 0.1 * sin(ph) * step(0.01, ridge));
	float n1 = fbm(vec2(a * 0.7, b * 0.2));
	float n2 = fbm(vec2(a * 2.9 + 7.0, b * 1.3 + 3.0));
	c *= 0.82 + 0.36 * n2;
	float r = smoothstep(0.7 - rust * 0.34, 0.92 - rust * 0.3, n1 * 0.7 + n2 * 0.42);
	float rv = 0.0;
	if (seam > 0.0) {
		float da = (0.5 - abs(fract(a / seam) - 0.5)) * seam;
		float sb = seam * 1.3;
		float db = (0.5 - abs(fract(b / sb) - 0.5)) * sb;
		float near = min(da, db);
		c *= 1.0 - 0.5 * (1.0 - smoothstep(0.0, 0.035, near));
		r = max(r, (1.0 - smoothstep(0.0, 0.35, near)) * smoothstep(0.35, 0.75, n2) * rust);
		if (rivets > 0.5) {
			float ra = length(vec2(da - 0.13, (fract(b / 0.32) - 0.5) * 0.32));
			float rb = length(vec2(db - 0.13, (fract(a / 0.32) - 0.5) * 0.32));
			rv = 1.0 - smoothstep(0.028, 0.045, min(ra, rb));
		}
	}
	c = mix(c, rust_col * (0.65 + 0.7 * n2), r);
	c = mix(c, c * 1.35 + vec3(0.04), rv);
	ALBEDO = c;
	METALLIC = mix(0.78, 0.08, r);
	ROUGHNESS = clamp(mix(0.48, 0.95, r) - 0.12 * rv, 0.05, 1.0);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(axis, 0.0)).xyz * (cos(ph) * ridge));
}
"""

const SHAFT_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 col : source_color = vec3(1.0, 0.86, 0.6);
uniform float strength = 0.1;
uniform float top_y = 15.0;
uniform vec2 centre = vec2(0.9, 7.4); // x, y of the shaft's middle
uniform float lean = 0.1;
uniform vec2 half_size = vec2(3.9, 2.7); // across the car, along the car
uniform float first_z = -0.5;
uniform float step_z = 24.0;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
}
void fragment() {
	float h = clamp(wp.y / top_y, 0.0, 1.0);
	float f = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.5);
	float mote = 0.8 + 0.2 * sin(wp.y * 1.7 + wp.x * 2.3 + wp.z * 1.1 + TIME * 0.4);
	// fade each face out toward the sides of the shaft so it reads as a soft beam, not a slab
	vec2 d = wp.xy - centre;
	float lx = abs(d.x * cos(lean) + d.y * sin(lean)) / half_size.x;
	float lz = abs(mod(wp.z - first_z + step_z * 0.5, step_z) - step_z * 0.5) / half_size.y;
	float ex = 1.0 - smoothstep(0.25, 1.0, lx);
	float ez = 1.0 - smoothstep(0.25, 1.0, lz);
	vec3 an = abs(wn);
	float edge = an.z > 0.6 ? ex : (an.y > 0.8 ? ex * ez : ez);
	ALBEDO = col;
	ALPHA = strength * f * mix(0.3, 1.0, h) * mote * edge;
}
"""

var _mats: Dictionary = {}
var _col: StaticBody3D
var _wood_shader: Shader
var _metal_shader: Shader
var _rng := RandomNumberGenerator.new()
var _doors: Array = []
var _tumbles: Array = []
var _tumble_meshes: Array = []
var _tumble_t: float = 0.0
var _chest: Node3D
var _chest_lid: Node3D
var _chest_gun: Node3D
var _chest_open: bool = false
var _chest_prompt: bool = false
var _e_was_down: bool = false

# ================================================================= tumbleweed

## One rolling tumbleweed. The car checks it against the player; `contact_damage` is what car_base reads on a hit.
class Tumbleweed extends Node3D:
	var vel: Vector3 = Vector3.ZERO
	var radius: float = 0.62
	var contact_damage: float = 5.0
	var life: float = 14.0
	var half_x: float = 9.0
	var z_lo: float = -150.0
	var z_hi: float = 14.0
	var spent: bool = false
	var ball: Node3D
	var _age: float = 0.0
	var _hop: float = 0.0

	func _process(delta: float) -> void:
		_age += delta
		position.x += vel.x * delta
		position.z += vel.z * delta
		if absf(position.x) > half_x:
			position.x = signf(position.x) * half_x
			vel.x = -vel.x
		if position.z < z_lo:
			position.z = z_lo
			vel.z = absf(vel.z)
		elif position.z > z_hi:
			position.z = z_hi
			vel.z = -absf(vel.z)
		var speed := vel.length()
		_hop += delta * (2.2 + speed * 0.3)
		position.y = radius * 0.92 + absf(sin(_hop)) * radius * 0.45
		if ball != null and speed > 0.01:
			ball.rotate(Vector3.UP.cross(vel).normalized(), speed * delta / maxf(radius, 0.05))
		var left := life - _age
		if left < 0.6:
			scale = Vector3.ONE * maxf(left / 0.6, 0.01)
		if left <= 0.0:
			queue_free()

# ================================================================= car_base hooks

func _init_theme() -> void:
	car_title = "SALOON CAR"
	if car_display_name == "":
		car_display_name = "DEADWOOD TERMINAL"
	accent = Color(0.3, 1.9, 2.2)
	sky_top = Color(0.42, 0.33, 0.24)
	sky_horizon = Color(0.85, 0.66, 0.42)
	fog_color = Color(0.55, 0.42, 0.28)
	fog_density = 0.0045
	light_color = Color(1.0, 0.87, 0.68)
	light_energy = 0.95
	ambient_energy = 0.6
	hit_text_color = Color(1.0, 0.8, 0.4)

func _counter_text() -> String:
	return "EXIT LOCKED // RANGERS LEFT %d" % _mobs_left()

func _enemy_bounds() -> Rect2:
	var hx := cowboy_street_half_width
	return Rect2(-hx, EXIT_WALL_Z + 6.0, hx * 2.0, (ZA - 3.0) - (EXIT_WALL_Z + 6.0))

func _hidden_chest_pos() -> Vector3:
	return Vector3(cowboy_street_half_width - 0.5, 0.0, EXIT_WALL_Z + 6.0)

func _spawn_hidden_chest() -> void:
	var hx := cowboy_street_half_width
	HiddenChest.spawn(self, _hidden_chest_pos(), 0.6, Rect2(-hx, EXIT_WALL_Z + 5.0, hx * 2.0, (ZA - 4.0) - (EXIT_WALL_Z + 5.0)))

## The base EXIT gate is built for a standard car: move it to the far bulkhead of this doubled one.
func _build_exit() -> void:
	super._build_exit()
	var shift := Vector3(0.0, 0.0, EXIT_SHIFT)
	var ex := get_node_or_null("ExitPortal") as Node3D
	if ex != null:
		ex.position += shift
	if exit_trigger != null:
		exit_trigger.position += shift
	if exit_blocker != null:
		exit_blocker.position += shift

func _build_world() -> void:
	_rng.seed = 404
	_make_materials()
	_col = StaticBody3D.new()
	_col.name = "WesternCollision"
	world_root.add_child(_col)
	_build_floor()
	_build_hull()
	_build_bulkhead(ZA, -1.0, false)
	_build_bulkhead(EXIT_WALL_Z, 1.0, true)
	_yard_left()
	_stairs_and_balcony()
	_saloon()
	_card_hall()
	_back_room()
	_general_store()
	_gunsmith()
	_jail()
	_freight_yard()
	_build_street()
	_patron_furniture()

func _post_build() -> void:
	for i in 3:
		_tumble_meshes.append(_tumble_mesh(900 + i * 17))
	for spot in [Vector3(-11.6, 0.0, -27.0), Vector3(11.4, 0.0, -57.5), Vector3(-11.0, 0.0, -112.0)]: # resting ones
		var mi := MeshInstance3D.new()
		mi.mesh = _tumble_meshes[_rng.randi() % _tumble_meshes.size()]
		mi.material_override = _mats["twig"]
		mi.scale = Vector3.ONE * tumbleweed_radius * 0.9
		mi.position = spot + Vector3(0.0, tumbleweed_radius * 0.8, 0.0)
		world_root.add_child(mi)
	_tumble_t = tumbleweed_interval
	_spawn_patrons()
	_spawn_townsfolk()
	var rect := _enemy_bounds()
	var n := maxi(cowboy_count, 0)
	for i in n:
		var f := (float(i) + 0.5) / float(n)
		var z := lerpf(-14.0, EXIT_WALL_Z + 14.0, f)
		var x := (1.0 if i % 2 == 0 else -1.0) * lerpf(2.0, cowboy_street_half_width - 1.2, fposmod(float(i) * 0.37 + 0.2, 1.0))
		var cprops := _gun_props()
		cprops["bounds"] = rect
		_spawn_enemy(CowboyScript, cprops,
			Vector3(x, 0.0, z), 0.0, "RoboticCowboy%d" % (i + 1))
	_graphics_pass()

func _process_car(delta: float) -> void:
	_update_doors(delta)
	_update_tumbleweeds(delta)
	_update_chest()

# ================================================================= materials / small helpers

func _m(col: Color, rough: float = 0.7, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _em(col: Color, energy: float, albedo: Color = Color(0.03, 0.03, 0.03)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = 0.35
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m

func _wood(a: Color, b: Color, plank_w: float, plank_len: float, extra: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _wood_shader
	m.set_shader_parameter("col_a", a)
	m.set_shader_parameter("col_b", b)
	m.set_shader_parameter("plank_w", plank_w)
	m.set_shader_parameter("plank_len", plank_len)
	m.set_shader_parameter("dust", 0.0)
	for k in extra:
		m.set_shader_parameter(k, extra[k])
	return m

func _metal(col: Color, rust_col: Color, extra: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _metal_shader
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("rust_col", rust_col)
	for k in extra:
		m.set_shader_parameter(k, extra[k])
	return m

func _make_materials() -> void:
	_wood_shader = Shader.new()
	_wood_shader.code = WOOD_CODE
	_metal_shader = Shader.new()
	_metal_shader.code = METAL_CODE
	var shaft_shader := Shader.new()
	shaft_shader.code = SHAFT_CODE
	var bare_a := Color(0.42, 0.3, 0.19)
	var bare_b := Color(0.27, 0.185, 0.115)
	_mats["floor"] = _wood(Color(0.4, 0.28, 0.17), Color(0.24, 0.16, 0.1), 0.34, 5.2, {"dust": 0.3, "street_half": street_dust_half_width})
	_mats["deck"] = _wood(Color(0.44, 0.33, 0.22), Color(0.28, 0.2, 0.13), 0.27, 4.4, {"floor_cross": 1.0, "dust": 0.22})
	_mats["boards"] = _wood(Color(0.3, 0.2, 0.12), Color(0.18, 0.12, 0.075), 0.3, 3.0)
	_mats["timber"] = _wood(Color(0.2, 0.135, 0.085), Color(0.12, 0.08, 0.05), 0.55, 6.0)
	_mats["siding"] = _wood(bare_a, bare_b, 0.24, 4.6, {"horizontal": 1.0})
	_mats["red"] = _wood(bare_a, bare_b, 0.24, 4.6, {"horizontal": 1.0, "paint": 0.62, "paint_col": Color(0.42, 0.11, 0.07)})
	_mats["green"] = _wood(bare_a, bare_b, 0.24, 4.6, {"horizontal": 1.0, "paint": 0.55, "paint_col": Color(0.2, 0.33, 0.27)})
	_mats["grey"] = _wood(bare_a, bare_b, 0.24, 4.6, {"horizontal": 1.0, "paint": 0.55, "paint_col": Color(0.3, 0.34, 0.38)})
	_mats["tan"] = _wood(bare_a, bare_b, 0.24, 4.6, {"horizontal": 1.0, "paint": 0.5, "paint_col": Color(0.55, 0.42, 0.22)})
	_mats["crate"] = _wood(Color(0.62, 0.47, 0.29), Color(0.46, 0.33, 0.2), 0.17, 2.0)
	_mats["signboard"] = _wood(Color(0.17, 0.11, 0.07), Color(0.11, 0.075, 0.045), 0.3, 5.0, {"horizontal": 1.0})
	_mats["metal"] = _metal(Color(0.4, 0.4, 0.38), Color(0.4, 0.2, 0.09), {"pitch": 0.36, "ridge": 0.6, "rust": 0.55, "seam": 3.02})
	_mats["tin"] = _metal(Color(0.5, 0.5, 0.48), Color(0.45, 0.22, 0.1), {"pitch": 0.19, "ridge": 0.6, "rust": 0.75, "seam": 2.2})
	_mats["plate"] = _metal(Color(0.33, 0.34, 0.35), Color(0.38, 0.19, 0.09), {"axis": Vector3(1.0, 0.0, 0.0), "ridge": 0.0, "rust": 0.5, "seam": 2.6, "rivets": 1.0})
	_mats["steel"] = _metal(Color(0.17, 0.165, 0.16), Color(0.33, 0.16, 0.08), {"ridge": 0.0, "rust": 0.6, "seam": 0.0})
	var shaft := ShaderMaterial.new()
	shaft.shader = shaft_shader
	shaft.set_shader_parameter("strength", light_shaft_strength)
	shaft.set_shader_parameter("top_y", SPRING_H + RISE)
	shaft.set_shader_parameter("centre", Vector2(0.9, (SPRING_H + RISE - 0.16) * 0.5))
	shaft.set_shader_parameter("half_size", Vector2(4.6 * 0.85, 3.2 * 0.85))
	shaft.set_shader_parameter("first_z", ZA - BAY * 1.5)
	shaft.set_shader_parameter("step_z", BAY * 2.0)
	_mats["shaft"] = shaft
	_mats["iron"] = _m(Color(0.1, 0.1, 0.11), 0.55, 0.8)
	_mats["pipe"] = _m(Color(0.2, 0.22, 0.21), 0.5, 0.8)
	_mats["copper"] = _m(Color(0.62, 0.33, 0.18), 0.4, 0.9)
	_mats["brass"] = _m(Color(0.8, 0.58, 0.25), 0.3, 1.0)
	_mats["gold"] = _m(Color(0.95, 0.72, 0.25), 0.25, 1.0)
	_mats["cable"] = _m(Color(0.035, 0.035, 0.04), 0.8, 0.0)
	_mats["walnut"] = _m(Color(0.2, 0.115, 0.065), 0.55, 0.0)
	_mats["oak"] = _m(Color(0.4, 0.27, 0.15), 0.7, 0.0)
	_mats["barrel"] = _m(Color(0.36, 0.23, 0.12), 0.75, 0.0)
	_mats["crate_d"] = _m(Color(0.33, 0.23, 0.13), 0.85, 0.0)
	_mats["door"] = _m(Color(0.3, 0.19, 0.11), 0.7, 0.0)
	_mats["chest"] = _m(Color(0.23, 0.14, 0.08), 0.65, 0.0)
	_mats["felt"] = _m(Color(0.07, 0.36, 0.17), 0.95, 0.0)
	_mats["rope"] = _m(Color(0.6, 0.48, 0.3), 0.95, 0.0)
	_mats["canvas"] = _m(Color(0.72, 0.66, 0.52), 0.95, 0.0)
	_mats["leather"] = _m(Color(0.25, 0.14, 0.08), 0.8, 0.0)
	_mats["ivory"] = _m(Color(0.92, 0.88, 0.76), 0.4, 0.0)
	_mats["ebony"] = _m(Color(0.03, 0.03, 0.035), 0.35, 0.0)
	_mats["paper"] = _m(Color(0.8, 0.72, 0.52), 0.9, 0.0)
	_mats["straw"] = _m(Color(0.72, 0.58, 0.28), 0.95, 0.0)
	_mats["twig"] = _m(Color(0.5, 0.39, 0.22), 0.95, 0.0)
	_mats["mirror"] = _m(Color(0.75, 0.8, 0.82), 0.06, 1.0)
	_mats["water"] = _m(Color(0.12, 0.2, 0.22), 0.08, 0.3)
	_mats["cloth_r"] = _m(Color(0.55, 0.1, 0.08), 0.95, 0.0)
	_mats["cloth_b"] = _m(Color(0.14, 0.24, 0.42), 0.95, 0.0)
	_mats["can_r"] = _m(Color(0.6, 0.14, 0.1), 0.45, 0.3)
	_mats["can_y"] = _m(Color(0.75, 0.58, 0.16), 0.45, 0.3)
	_mats["can_b"] = _m(Color(0.16, 0.3, 0.5), 0.45, 0.3)
	_mats["apple"] = _m(Color(0.62, 0.12, 0.08), 0.5, 0.0)
	_mats["chip_r"] = _m(Color(0.7, 0.1, 0.1), 0.5, 0.0)
	_mats["chip_b"] = _m(Color(0.1, 0.2, 0.6), 0.5, 0.0)
	_mats["bottle_g"] = _m(Color(0.08, 0.3, 0.14), 0.12, 0.2)
	_mats["bottle_a"] = _m(Color(0.45, 0.22, 0.05), 0.12, 0.2)
	_mats["bottle_c"] = _m(Color(0.6, 0.72, 0.75), 0.1, 0.3)
	_mats["glass"] = _em(Color(1.0, 0.72, 0.38), 1.6, Color(0.5, 0.36, 0.2))
	_mats["sky"] = _em(Color(1.0, 0.93, 0.78), 2.3, Color(0.8, 0.75, 0.62))
	_mats["flame"] = _em(Color(1.0, 0.62, 0.2), 4.0, Color(0.6, 0.4, 0.15))
	_mats["cyan"] = _em(Color(0.25, 0.95, 1.0), 3.0)
	_mats["neon_c"] = _em(Color(0.25, 0.95, 1.0), 4.0)
	_mats["neon_r"] = _em(Color(1.0, 0.16, 0.12), 4.0)

func _T(p: Vector3, yaw: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), p)

func _node(node_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	world_root.add_child(n, true)
	return n

func _solid_basis(c: Vector3, size: Vector3, bs: Basis) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = Transform3D(bs.orthonormalized(), c)
	_col.add_child(cs)

func _solid(c: Vector3, size: Vector3) -> void:
	_solid_basis(c, size, Basis.IDENTITY)

func _solid_cyl(c: Vector3, r: float, h: float) -> void:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	cs.position = c
	_col.add_child(cs)

func _lamp(pos: Vector3, energy: float = -1.0, reach: float = -1.0, col: Color = WARM) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = lantern_light_energy if energy < 0.0 else energy
	l.omni_range = lantern_light_range if reach < 0.0 else reach
	l.position = pos
	world_root.add_child(l)
	return l

## Sign lettering in the project font. `face` is the way the text looks; it is sized to fit width x height metres.
func _text(text: String, pos: Vector3, face: Vector3, width: float, height: float, col: Color, lit: bool = true) -> Label3D:
	var l := Label3D.new()
	l.text = text
	if project_font != null:
		l.font = project_font
	l.font_size = 96
	var lines := text.split("\n")
	var longest := 1
	for ln in lines:
		longest = maxi(longest, ln.length())
	l.pixel_size = minf(width / (float(longest) * 0.7 * 96.0), height / (float(lines.size()) * 1.25 * 96.0))
	l.modulate = col
	l.outline_size = 14
	l.outline_modulate = Color(col.r * 0.1, col.g * 0.1, col.b * 0.1, 1.0)
	l.shaded = not lit
	l.double_sided = false
	l.position = pos + face.normalized() * 0.03
	l.rotation.y = atan2(face.x, face.z)
	world_root.add_child(l)
	return l

# ================================================================= hull

## Cross-section of the hull from the right wall foot over the roof to the left wall foot, `inset` metres inside the skin.
func _profile(inset: float = 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var hw := HW - inset
	pts.append(Vector2(hw, 0.0))
	for i in ARCH_SEG + 1:
		var a := PI * float(i) / float(ARCH_SEG)
		var cx := cos(a)
		pts.append(Vector2(signf(cx) * pow(absf(cx), ARCH_EXP) * hw, SPRING_H + pow(maxf(sin(a), 0.0), ARCH_EXP) * (RISE - inset)))
	pts.append(Vector2(-hw, 0.0))
	return pts

func _inward(p0: Vector2, p1: Vector2) -> Vector3:
	var n := Vector3(-(p1.y - p0.y), p1.x - p0.x, 0.0)
	var mid := (p0 + p1) * 0.5
	if n.dot(Vector3(-mid.x, 6.0 - mid.y, 0.0)) < 0.0:
		n = -n
	return n.normalized()

func _roof_y(x: float) -> float:
	var c := pow(clampf(absf(x) / HW, 0.0, 1.0), 1.0 / ARCH_EXP)
	return SPRING_H + RISE * pow(sqrt(maxf(1.0 - c * c, 0.0)), ARCH_EXP)

func _roof_x(y: float) -> float:
	var sv := pow(clampf((y - SPRING_H) / RISE, 0.0, 1.0), 1.0 / ARCH_EXP)
	return HW * pow(sqrt(maxf(1.0 - sv * sv, 0.0)), ARCH_EXP)

func _build_floor() -> void:
	var g := Geo.new()
	g.quad("floor", Vector3(-HW, 0.0, ZA + 3.6), Vector3(HW, 0.0, ZA + 3.6), Vector3(HW, 0.0, ZB - 0.5), Vector3(-HW, 0.0, ZB - 0.5), Vector3.UP)
	g.commit(_node("Floor"), _mats, false)
	var zc := (ZA + ZB) * 0.5
	var ln := ZA - ZB
	_solid(Vector3(0.0, -0.5, zc), Vector3(HW * 2.0 + 6.0, 1.0, ln + 12.0))
	var slope := atan2(D, 0.95)
	var run := Vector2(0.95, D).length()
	for s: float in [-1.0, 1.0]:
		_solid(Vector3(s * (HW + 0.5), 8.0, zc), Vector3(1.0, 16.0, ln + 8.0))
		_solid(Vector3(s * (DECK_X + HW) * 0.5, D - 0.5, zc), Vector3(HW - DECK_X, 1.0, ln))
		# the boardwalk edge is a ramp for the player's flat collider (the step board is only what you see)
		var rb := Basis(Vector3(0.0, 0.0, 1.0), slope * s)
		_solid_basis(Vector3(s * (DECK_X - 0.475), D * 0.5, zc) - rb.y * 0.1, Vector3(run, 0.2, ln), rb)

func _rib(g: Geo, z: float) -> void:
	var web := _profile(0.27)
	var flange := _profile(0.52)
	var zax := Vector3(0.0, 0.0, 1.0)
	for k in web.size() - 1:
		g.beam("steel", Vector3(web[k].x, web[k].y, z), Vector3(web[k + 1].x, web[k + 1].y, z), 0.54, 0.12, zax)
		g.beam("steel", Vector3(flange[k].x, flange[k].y, z), Vector3(flange[k + 1].x, flange[k + 1].y, z), 0.07, 0.5, zax)
	for s: float in [-1.0, 1.0]:
		g.box("steel", Vector3(s * (HW - 0.45), D + 0.2, z), Vector3(0.9, 0.4, 0.8))

## Timber tie-beam truss under the roof at a rib.
func _truss(g: Geo, z: float) -> void:
	var hx := _roof_x(TIE_Y) - 0.6
	g.beam("timber", Vector3(-hx, TIE_Y, z), Vector3(hx, TIE_Y, z), 0.36, 0.46)
	g.beam("timber", Vector3(0.0, TIE_Y + 0.23, z), Vector3(0.0, _roof_y(0.0) - 0.6, z), 0.3, 0.3)
	g.box("iron", Vector3(0.0, TIE_Y, z), Vector3(0.6, 0.56, 0.42))
	for s: float in [-1.0, 1.0]:
		g.beam("timber", Vector3(s * 12.0, TIE_Y + 0.23, z), Vector3(s * 12.0, _roof_y(12.0) - 0.6, z), 0.26, 0.26)
		g.beam("timber", Vector3(s * 0.3, TIE_Y + 0.3, z), Vector3(s * 11.8, _roof_y(12.0) - 1.1, z), 0.2, 0.24)
		g.beam("timber", Vector3(s * 12.2, TIE_Y + 0.3, z), Vector3(s * hx * 0.8, _roof_y(hx * 0.8) - 0.95, z), 0.2, 0.24)
		g.beam("timber", Vector3(s * (hx - 2.6), TIE_Y - 0.15, z), Vector3(s * (_roof_x(TIE_Y - 2.4) - 0.6), TIE_Y - 2.4, z), 0.2, 0.22)
		g.box("iron", Vector3(s * 12.0, TIE_Y, z), Vector3(0.5, 0.56, 0.42))
		g.box("iron", Vector3(s * (hx - 0.2), TIE_Y, z), Vector3(0.5, 0.6, 0.44))

func _clerestory(g: Geo, s: float, zm: float) -> void:
	var w := _profile(0.08)
	var hz := 3.6
	var zax := Vector3(0.0, 0.0, 1.0)
	for k in [2, 3]:
		var p0 := Vector2(w[k].x * s, w[k].y)
		var p1 := Vector2(w[k + 1].x * s, w[k + 1].y)
		g.quad("sky", Vector3(p0.x, p0.y, zm + hz), Vector3(p1.x, p1.y, zm + hz), Vector3(p1.x, p1.y, zm - hz), Vector3(p0.x, p0.y, zm - hz), _inward(p0, p1))
		for i in 5:
			var z := zm - hz + 2.0 * hz * float(i) / 4.0
			g.beam("iron", Vector3(p0.x, p0.y, z), Vector3(p1.x, p1.y, z), 0.1, 0.12, zax)
	for k in [2, 3, 4]:
		var p := Vector2(w[k].x * s, w[k].y)
		g.beam("iron", Vector3(p.x, p.y, zm + hz + 0.06), Vector3(p.x, p.y, zm - hz - 0.06), 0.16, 0.12)

func _skylight(g: Geo, zm: float) -> void:
	var y := SPRING_H + RISE - 0.16
	var hx := 4.6
	var hz := 3.2
	g.quad("sky", Vector3(-hx, y, zm + hz), Vector3(hx, y, zm + hz), Vector3(hx, y, zm - hz), Vector3(-hx, y, zm - hz), Vector3.DOWN)
	for i in 5:
		var x := -hx + 2.0 * hx * float(i) / 4.0
		g.box("iron", Vector3(x, y - 0.05, zm), Vector3(0.14, 0.14, hz * 2.0 + 0.14))
	for i in 3:
		g.box("iron", Vector3(0.0, y - 0.05, zm - hz + hz * float(i)), Vector3(hx * 2.0 + 0.14, 0.14, 0.14))
	g.box("shaft", Vector3(0.9, y * 0.5, zm), Vector3(hx * 1.7, y, hz * 1.7), Basis(Vector3(0.0, 0.0, 1.0), 0.1))

func _build_hull() -> void:
	var prof := _profile(0.0)
	var purl := _profile(0.44)
	var n := prof.size()
	for b in BAYS:
		var z0 := ZA - BAY * float(b)
		var z1 := z0 - BAY
		var zm := (z0 + z1) * 0.5
		var g := Geo.new() # shell: casts no shadow, so the car's own "sun" light reads as daylight through the roof
		var gd := Geo.new() # boardwalk under this bay
		for k in n - 1:
			var p0 := prof[k]
			var p1 := prof[k + 1]
			g.quad("metal", Vector3(p0.x, p0.y, z0), Vector3(p1.x, p1.y, z0), Vector3(p1.x, p1.y, z1), Vector3(p0.x, p0.y, z1), _inward(p0, p1))
		_rib(g, z0)
		_truss(g, z0)
		if b == BAYS - 1:
			_rib(g, z1)
		if b % 2 == 0:
			_clerestory(g, 1.0, zm)
			_clerestory(g, -1.0, zm)
			g.beam("timber", Vector3(0.0, SPRING_H + RISE - 0.45, z0), Vector3(0.0, SPRING_H + RISE - 0.45, z1), 0.3, 0.36)
		else:
			_skylight(g, zm)
		for i in [3, 6, 9, 11]:
			for s: float in [-1.0, 1.0]:
				var p := purl[i + 1]
				g.beam("timber", Vector3(p.x * s, p.y, z0), Vector3(p.x * s, p.y, z1), 0.26, 0.3)
		for cx: float in [-7.5, 8.5]:
			var pts := PackedVector3Array()
			var sag := 1.2 + 0.6 * float((b + (1 if cx > 0.0 else 0)) % 2)
			for i in 9:
				var f := float(i) / 8.0
				pts.append(Vector3(cx + sin(f * PI) * 0.4, TIE_Y - 0.3 - sin(f * PI) * sag, lerpf(z0, z1, f)))
			g.sweep("cable", pts, 0.05, 5)
		for s: float in [-1.0, 1.0]:
			g.box("boards", Vector3(s * (HW - 0.1), 1.4, zm), Vector3(0.14, 2.8, BAY))
			g.box("timber", Vector3(s * (HW - 0.14), 2.86, zm), Vector3(0.24, 0.12, BAY))
			g.tube("pipe", Vector3(s * (HW - 0.3), 6.3, z0), Vector3(s * (HW - 0.3), 6.3, z1), 0.09, -1.0, 8, false)
			g.tube("copper", Vector3(s * (HW - 0.26), 6.62, z0), Vector3(s * (HW - 0.26), 6.62, z1), 0.05, -1.0, 6, false)
			g.box("iron", Vector3(s * (HW - 0.2), 6.42, zm), Vector3(0.3, 0.62, 0.12))
			gd.box("deck", Vector3(s * (DECK_X + HW) * 0.5, D - 0.05, zm), Vector3(HW - DECK_X, 0.1, BAY))
			gd.box("timber", Vector3(s * (DECK_X + 0.07), D - 0.2, zm), Vector3(0.14, 0.28, BAY))
			gd.box("deck", Vector3(s * (DECK_X - 0.27), 0.14, zm), Vector3(0.5, 0.06, BAY))
			for i in 4:
				var z := z0 - BAY * (float(i) + 0.5) / 4.0
				gd.box("timber", Vector3(s * (DECK_X - 0.27), 0.055, z), Vector3(0.46, 0.11, 0.14))
		# hanging lantern under the truss (a lit one at every rib, left and right in turn)
		if b > 0:
			var lx := -6.0 if b % 2 == 0 else 6.0
			var flame := _lantern(g, Vector3(lx, TIE_Y - 0.23, z0), 3.3, 1.7)
			_lamp(flame)
		g.commit(_node("HullBay%d" % b), _mats, false)
		gd.commit(_node("DeckBay%d" % b), _mats, true)

## Riveted steel end wall with an arched gangway doorway, saloon doors and a short dark vestibule behind it.
## `nz` is the way its room face looks (-1 at the entrance, +1 at the exit).
func _build_bulkhead(zf: float, nz: float, is_exit: bool) -> void:
	var g := Geo.new()
	var dw := 1.8
	var zax := Vector3(0.0, 0.0, 1.0)
	var poly := _profile(0.0)
	var notch := PackedVector2Array([Vector2(-dw, 0.0)])
	for i in 9:
		var a := PI - PI * float(i) / 8.0
		notch.append(Vector2(cos(a) * dw, 3.3 + sin(a) * 0.75))
	notch.append(Vector2(dw, 0.0))
	poly.append_array(notch)
	g.prism("plate", poly, 0.4, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, zf - nz * 0.2)))
	for i in notch.size() - 1:
		g.beam("plate", Vector3(notch[i].x, notch[i].y, zf + nz * 0.05), Vector3(notch[i + 1].x, notch[i + 1].y, zf + nz * 0.05), 0.34, 0.5, zax)
	for s: float in [-1.0, 1.0]:
		var x0 := dw + 0.7
		g.box("boards", Vector3(s * (x0 + HW) * 0.5, 1.3, zf + nz * 0.07), Vector3(HW - x0, 2.6, 0.14))
		g.box("timber", Vector3(s * (x0 + HW) * 0.5, 2.66, zf + nz * 0.1), Vector3(HW - x0, 0.12, 0.22))
		g.tube("pipe", Vector3(s * 6.0, 2.7, zf + nz * 0.2), Vector3(s * 6.0, 9.4, zf + nz * 0.2), 0.1, -1.0, 8)
		g.tube("pipe", Vector3(s * 6.0, 9.4, zf + nz * 0.2), Vector3(s * 13.0, 9.4, zf + nz * 0.2), 0.1, -1.0, 8)
		g.lathe("iron", Vector3(s * 6.0, 4.4, zf + nz * 0.32), Geo.prof([0.16, -0.02, 0.21, -0.02, 0.21, 0.02, 0.16, 0.02, 0.16, -0.02]), 10, Basis(Vector3.RIGHT, zax, Vector3.UP))
		g.tube("copper", Vector3(s * (dw + 0.9), 5.3, zf + nz * 0.14), Vector3(s * HW, 5.3, zf + nz * 0.14), 0.05, -1.0, 6, false)
		# wall lantern on a bracket beside the doorway
		g.beam("iron", Vector3(s * 3.1, 3.75, zf + nz * 0.05), Vector3(s * 3.1, 3.75, zf + nz * 0.62), 0.05, 0.05)
		_lantern(g, Vector3(s * 3.1, 3.74, zf + nz * 0.58), 0.22, 0.9)
		# vestibule walls
		var zb := zf - nz * 0.4
		var ze := zf - nz * 3.4
		g.quad("steel", Vector3(s * dw, 0.0, zb), Vector3(s * dw, 4.1, zb), Vector3(s * dw, 4.1, ze), Vector3(s * dw, 0.0, ze), Vector3(-s, 0.0, 0.0))
		_solid(Vector3(s * (dw + 0.3), 2.1, (zb + ze) * 0.5), Vector3(0.6, 4.2, 3.2))
		_solid(Vector3(s * (HW + dw) * 0.5, 8.0, zf - nz * 0.2), Vector3(HW - dw, 16.0, 0.4))
	var zb2 := zf - nz * 0.4
	var ze2 := zf - nz * 3.4
	g.quad("steel", Vector3(-dw, 4.1, zb2), Vector3(dw, 4.1, zb2), Vector3(dw, 4.1, ze2), Vector3(-dw, 4.1, ze2), Vector3.DOWN)
	g.quad("plate", Vector3(-dw, 0.0, ze2), Vector3(dw, 0.0, ze2), Vector3(dw, 4.1, ze2), Vector3(-dw, 4.1, ze2), Vector3(0.0, 0.0, nz))
	var port := Basis(Vector3.RIGHT, Vector3(0.0, 0.0, nz), Vector3.UP)
	g.lathe("iron", Vector3(0.0, 2.5, ze2), Geo.prof([0.34, 0.0, 0.46, 0.0, 0.46, 0.07, 0.34, 0.07]), 14, port)
	g.lathe("sky", Vector3(0.0, 2.5, ze2), Geo.prof([0.34, 0.03, 0.0, 0.03]), 14, port)
	_solid(Vector3(0.0, 10.05, zf - nz * 0.2), Vector3(dw * 2.0, 12.0, 0.4))
	_solid(Vector3(0.0, 2.1, ze2 - nz * 0.3), Vector3(dw * 2.0 + 1.2, 4.2, 0.6))
	_lamp(Vector3(0.0, 4.5, zf + nz * 1.4), lantern_light_energy * 0.8, 9.0)
	if is_exit:
		# ranch gate framing the EXIT portal, with the red and cyan skull signs either side
		for s: float in [-1.0, 1.0]:
			g.box("timber", Vector3(s * 3.3, 3.3, zf + nz * 0.75), Vector3(0.42, 6.6, 0.42))
			g.beam("timber", Vector3(s * 3.3, 5.0, zf + nz * 0.75), Vector3(s * 1.9, 6.35, zf + nz * 0.75), 0.2, 0.2, zax)
			_solid(Vector3(s * 3.3, 3.3, zf + nz * 0.75), Vector3(0.5, 6.6, 0.5))
		g.box("timber", Vector3(0.0, 6.55, zf + nz * 0.75), Vector3(8.4, 0.44, 0.46))
		g.box("iron", Vector3(0.0, 6.55, zf + nz * 0.75), Vector3(0.7, 0.5, 0.5))
		_bull_skull(Vector3(-8.6, 6.1, zf + nz * 0.5), Vector3(0.0, 0.0, nz), 2.3, "neon_r", Color(1.0, 0.2, 0.15))
		_bull_skull(Vector3(8.6, 6.1, zf + nz * 0.5), Vector3(0.0, 0.0, nz), 2.3, "neon_c", Color(0.25, 0.95, 1.0))
	else:
		g.box("signboard", Vector3(0.0, 5.3, zf + nz * 0.1), Vector3(6.4, 1.5, 0.1))
		_text("CAR 404\nDEADWOOD TERMINAL", Vector3(0.0, 5.3, zf + nz * 0.16), Vector3(0.0, 0.0, nz), 5.8, 1.3, CREAM)
	g.commit(_node("BulkheadExit" if is_exit else "BulkheadEntrance"), _mats, false)
	_batwing(Vector3(0.0, 0.0, zf - nz * 0.2), 0.0, 1.62, 0.75, 2.45)

# ================================================================= building parts

func _post(g: Geo, base: Vector3, h: float, w: float = 0.22, solid: bool = true) -> void:
	g.box("timber", base + Vector3.UP * (h * 0.5), Vector3(w, h, w))
	g.box("timber", base + Vector3.UP * 0.12, Vector3(w + 0.1, 0.24, w + 0.1))
	g.box("timber", base + Vector3.UP * (h - 0.1), Vector3(w + 0.12, 0.14, w + 0.12))
	if solid:
		_solid(base + Vector3.UP * (h * 0.5), Vector3(w + 0.06, h, w + 0.06))

func _wall_piece(g: Geo, key: String, a: Vector3, bs: Basis, u0: float, u1: float, v0: float, v1: float, th: float, solid: bool) -> void:
	var c := a + bs.x * ((u0 + u1) * 0.5) + Vector3.UP * ((v0 + v1) * 0.5)
	g.box(key, c, Vector3(u1 - u0, v1 - v0, th), bs)
	if solid:
		_solid_basis(c, Vector3(u1 - u0, v1 - v0, th + 0.1), bs)

## Board wall from `a` to `b` (its foot line), `h` tall. `holes` (in order along the wall) are
## [centre along the wall, width, bottom, top, kind]: kind 0 open doorway, 1 lit window, 2 iron bars, 3 closed plank door.
func _wall(g: Geo, key: String, a: Vector3, b: Vector3, h: float, holes: Array = [], th: float = 0.16) -> void:
	var d := b - a
	var ln := d.length()
	var ax := d / ln
	var bs := Basis(ax, Vector3.UP, ax.cross(Vector3.UP))
	var cur := 0.0
	for hole in holes:
		var c: float = hole[0]
		var w: float = hole[1]
		var y0: float = hole[2]
		var y1: float = hole[3]
		var kind: int = hole[4]
		var u0 := c - w * 0.5
		var u1 := c + w * 0.5
		if u0 > cur + 0.01:
			_wall_piece(g, key, a, bs, cur, u0, 0.0, h, th, true)
		if y0 > 0.02:
			_wall_piece(g, key, a, bs, u0, u1, 0.0, y0, th, false)
		if y1 < h - 0.02:
			_wall_piece(g, key, a, bs, u0, u1, y1, h, th, false)
		var mid := a + ax * c + Vector3.UP * ((y0 + y1) * 0.5)
		var hh := y1 - y0
		for e: float in [-1.0, 1.0]:
			g.box("timber", mid + ax * (e * w * 0.5), Vector3(0.14, hh + 0.14, th + 0.1), bs)
		g.box("timber", mid + Vector3.UP * (hh * 0.5), Vector3(w + 0.28, 0.16, th + 0.14), bs)
		if y0 > 0.02:
			g.box("timber", mid - Vector3.UP * (hh * 0.5), Vector3(w + 0.24, 0.1, th + 0.24), bs)
		if kind == 1:
			g.box("glass", mid, Vector3(w, hh, 0.03), bs)
			g.box("timber", mid, Vector3(0.05, hh, 0.07), bs)
			g.box("timber", mid, Vector3(w, 0.05, 0.07), bs)
		elif kind == 2:
			var nb := maxi(int(w / 0.17), 2)
			for i in nb:
				var p := a + ax * (u0 + (float(i) + 0.5) / float(nb) * w)
				g.tube("iron", p + Vector3.UP * y0, p + Vector3.UP * y1, 0.028, -1.0, 6, false)
			for f: float in [0.25, 0.75]:
				g.box("iron", a + ax * c + Vector3.UP * lerpf(y0, y1, f), Vector3(w, 0.06, 0.03), bs)
		elif kind == 3:
			g.box("door", mid, Vector3(w - 0.04, hh - 0.02, 0.07), bs)
			for f: float in [0.15, 0.5, 0.85]:
				g.box("walnut", a + ax * c + Vector3.UP * lerpf(y0, y1, f), Vector3(w - 0.1, 0.14, 0.11), bs)
			g.box("brass", mid + ax * (w * 0.36), Vector3(0.05, 0.16, 0.16), bs)
		if kind != 0:
			_solid_basis(a + ax * c + Vector3.UP * (h * 0.5), Vector3(w, h, th + 0.1), bs)
		cur = u1
	if cur < ln - 0.01:
		_wall_piece(g, key, a, bs, cur, ln, 0.0, h, th, true)

## Posts and a header beam along an open shop front on side `s`.
func _open_front(g: Geo, s: float, z0: float, z1: float, n: int) -> void:
	for i in n + 1:
		_post(g, Vector3(s * FRONT, D, lerpf(z0, z1, float(i) / float(n))), STORY - D, 0.28)
	g.box("timber", Vector3(s * FRONT, STORY - 0.2, (z0 + z1) * 0.5), Vector3(0.3, 0.4, absf(z0 - z1)))

func _ceiling(g: Geo, s: float, z0: float, z1: float, y: float = STORY) -> void:
	var xm := s * (FRONT + BACK) * 0.5
	var zm := (z0 + z1) * 0.5
	var ln := absf(z0 - z1)
	g.box("boards", Vector3(xm, y - 0.06, zm), Vector3(BACK - FRONT + 0.2, 0.12, ln))
	g.box("tin", Vector3(xm, y + 0.03, zm), Vector3(BACK - FRONT + 0.3, 0.06, ln + 0.1))
	var n := maxi(int(ln / 3.0), 1)
	for i in n + 1:
		g.box("timber", Vector3(xm, y - 0.24, lerpf(z0, z1, float(i) / float(n))), Vector3(BACK - FRONT, 0.24, 0.16))

## Corrugated tin porch roof from the building front out to posts at the boardwalk edge.
func _awning(g: Geo, s: float, z0: float, z1: float, y_wall: float = 4.05, y_edge: float = 3.35) -> void:
	var xi := s * (FRONT - 0.05)
	var xo := s * (DECK_X + 0.15)
	var zm := (z0 + z1) * 0.5
	var ln := absf(z0 - z1)
	g.beam("tin", Vector3(xi, y_wall, zm), Vector3(xo, y_edge, zm), ln, 0.05)
	g.box("timber", Vector3(xo, y_edge - 0.12, zm), Vector3(0.07, 0.3, ln))
	g.box("timber", Vector3(xi, y_wall - 0.1, zm), Vector3(0.12, 0.2, ln))
	var n := maxi(int(ln / 5.5), 1)
	for i in n + 1:
		var z := lerpf(z0, z1, float(i) / float(n))
		g.beam("timber", Vector3(xi, y_wall - 0.1, z), Vector3(xo, y_edge - 0.1, z), 0.1, 0.14)
		_post(g, Vector3(xo + s * 0.1, D, z), y_edge - 0.1 - D, 0.2)
		g.beam("timber", Vector3(xo + s * 0.1, y_edge - 0.9, z), Vector3(xo + s * 0.9, y_edge - 0.05 + 0.17, z), 0.08, 0.1)

## False front above a shop with an optional painted sign.
func _parapet(g: Geo, key: String, s: float, z0: float, z1: float, y0: float, y1: float, text: String, crown: float = 0.0) -> void:
	var x := s * FRONT
	var zm := (z0 + z1) * 0.5
	var ln := absf(z0 - z1)
	g.box(key, Vector3(x, (y0 + y1) * 0.5, zm), Vector3(0.18, y1 - y0, ln))
	g.box("timber", Vector3(x - s * 0.08, y1 + 0.08, zm), Vector3(0.42, 0.16, ln + 0.3))
	g.box("timber", Vector3(x - s * 0.04, y0 + 0.07, zm), Vector3(0.3, 0.14, ln + 0.1))
	if crown > 0.0:
		g.box(key, Vector3(x, y1 + crown * 0.5, zm), Vector3(0.18, crown, ln * 0.46))
		g.box("timber", Vector3(x - s * 0.08, y1 + crown + 0.08, zm), Vector3(0.42, 0.16, ln * 0.46 + 0.3))
	if text != "":
		var bw := minf(ln * 0.8, float(text.length()) * 0.95 + 1.0)
		var bh := (y1 - y0 + crown) * 0.6
		var yc := (y0 + y1 + crown) * 0.5 + 0.05
		g.box("signboard", Vector3(x - s * 0.12, yc, zm), Vector3(0.08, bh, bw))
		for e: float in [-1.0, 1.0]:
			g.box("walnut", Vector3(x - s * 0.14, yc + e * bh * 0.5, zm), Vector3(0.1, 0.1, bw + 0.1))
			g.box("walnut", Vector3(x - s * 0.14, yc, zm + e * bw * 0.5), Vector3(0.1, bh + 0.1, 0.1))
		_text(text, Vector3(x - s * 0.17, yc, zm), Vector3(-s, 0.0, 0.0), bw * 0.88, bh * 0.78, CREAM)

func _railing(g: Geo, a: Vector3, b: Vector3, h: float = 1.05) -> void:
	var d := b - a
	var ln := d.length()
	var ax := d / ln
	var bs := Basis(ax, Vector3.UP, ax.cross(Vector3.UP))
	var c := (a + b) * 0.5
	g.box("walnut", c + Vector3.UP * h, Vector3(ln, 0.07, 0.12), bs)
	g.box("walnut", c + Vector3.UP * 0.14, Vector3(ln, 0.06, 0.08), bs)
	var n := maxi(int(ln / 0.3), 1)
	for i in n:
		var p := a + ax * ((float(i) + 0.5) / float(n) * ln)
		g.lathe("walnut", p + Vector3.UP * 0.17, Geo.prof([0.022, 0.0, 0.03, 0.12, 0.045, 0.3, 0.025, 0.5, 0.04, 0.7, 0.022, h - 0.2]), 5)
	_solid_basis(c + Vector3.UP * (h * 0.5), Vector3(ln, h, 0.12), bs)

## Shop / bar counter from `a` to `b`; `cust` points at the customer side (brass foot rail).
func _counter(g: Geo, a: Vector3, b: Vector3, cust: Vector3) -> void:
	var d := b - a
	var ln := d.length()
	var ax := d / ln
	var bs := Basis(ax, Vector3.UP, ax.cross(Vector3.UP))
	var c := (a + b) * 0.5
	g.box("boards", c + Vector3.UP * 0.53, Vector3(ln, 1.06, 0.62), bs)
	g.box("walnut", c + Vector3.UP * 1.1, Vector3(ln + 0.1, 0.08, 0.9), bs)
	g.box("walnut", c + Vector3.UP * 0.06 + cust * 0.33, Vector3(ln, 0.12, 0.06), bs)
	var n := maxi(int(ln / 1.4), 1)
	for i in n:
		var u := (float(i) + 0.5) / float(n) * ln - ln * 0.5
		g.box("walnut", c + ax * u + Vector3.UP * 0.58 + cust * 0.32, Vector3(ln / float(n) - 0.3, 0.7, 0.03), bs)
	g.tube("brass", a + cust * 0.55 + Vector3.UP * 0.2, b + cust * 0.55 + Vector3.UP * 0.2, 0.035, -1.0, 8)
	for i in n + 1:
		var p := a + ax * (ln * float(i) / float(n)) + Vector3.UP * 0.2
		g.tube("brass", p + cust * 0.31, p + cust * 0.55, 0.02, -1.0, 6)
	_solid_basis(c + Vector3.UP * 0.57, Vector3(ln, 1.14, 0.9), bs)

func _bottles(g: Geo, a: Vector3, b: Vector3, count: int) -> void:
	for i in count:
		var p := a.lerp(b, (float(i) + 0.5 + _rng.randf_range(-0.25, 0.25)) / float(count))
		var h := _rng.randf_range(0.26, 0.4)
		var r := _rng.randf_range(0.038, 0.055)
		var key: String = ["bottle_g", "bottle_a", "bottle_c", "bottle_a"][_rng.randi() % 4]
		g.lathe(key, p, Geo.prof([0.0, 0.0, r, 0.0, r, h * 0.55, r * 0.38, h * 0.74, r * 0.38, h, 0.0, h]), 7)

## Wall shelving along `a` to `b`, opening toward `face`. kind 0 = store goods, 1 = bottles, 2 = ammo tins and boxes.
func _shelves(g: Geo, a: Vector3, b: Vector3, face: Vector3, rows: int, kind: int, h: float = 2.6) -> void:
	var d := b - a
	var ln := d.length()
	var ax := d / ln
	var bs := Basis(ax, Vector3.UP, ax.cross(Vector3.UP))
	var c := (a + b) * 0.5
	g.box("walnut", c + face * 0.02 + Vector3.UP * (h * 0.5), Vector3(ln, h, 0.04), bs)
	var bays := maxi(int(ln / 2.4), 1)
	for i in bays + 1:
		g.box("walnut", a + ax * (ln * float(i) / float(bays)) + face * 0.2 + Vector3.UP * (h * 0.5), Vector3(0.06, h, 0.4), bs)
	for r in rows + 1:
		var y := 0.12 + (h - 0.2) * float(r) / float(rows)
		g.box("walnut", c + face * 0.2 + Vector3.UP * y, Vector3(ln, 0.04, 0.4), bs)
		if r == rows:
			break
		if kind == 1:
			_bottles(g, a + face * 0.2 + Vector3.UP * (y + 0.02), b + face * 0.2 + Vector3.UP * (y + 0.02), int(ln / 0.3))
			continue
		var count := int(ln / 0.36)
		for i in count:
			var p := a + ax * ((float(i) + 0.5) / float(count) * ln) + face * (0.2 + _rng.randf_range(-0.05, 0.05)) + Vector3.UP * (y + 0.02)
			var roll := _rng.randf()
			if roll < 0.14:
				continue
			if kind == 2:
				if roll < 0.6:
					g.box("crate_d", p + Vector3.UP * 0.07, Vector3(0.26, 0.14, 0.2), bs)
					g.box("brass", p + Vector3.UP * 0.145, Vector3(0.1, 0.012, 0.06), bs)
				else:
					g.tube("brass", p, p + Vector3.UP * 0.16, 0.06, -1.0, 8)
			elif roll < 0.45:
				var key: String = ["can_r", "can_y", "can_b"][_rng.randi() % 3]
				g.tube(key, p, p + Vector3.UP * 0.14, 0.06, -1.0, 8)
				if roll < 0.28:
					g.tube(key, p + Vector3.UP * 0.14, p + Vector3.UP * 0.28, 0.06, -1.0, 8)
			elif roll < 0.62:
				g.lathe("bottle_c", p, Geo.prof([0.0, 0.0, 0.07, 0.0, 0.08, 0.14, 0.05, 0.2, 0.05, 0.24, 0.0, 0.24]), 8)
			elif roll < 0.82:
				g.box("paper", p + Vector3.UP * 0.09, Vector3(0.24, 0.18, 0.2), bs)
			else:
				g.ball("canvas", p + Vector3.UP * 0.1, 0.14, 0.75, 8, 5)

# ================================================================= props

func _barrel(g: Geo, t: Transform3D, r: float = 0.44, h: float = 1.15, solid: bool = true) -> void:
	g.xf = t
	g.lathe("barrel", Vector3.ZERO, Geo.prof([0.0, 0.0, r * 0.8, 0.0, r * 0.93, h * 0.22, r, h * 0.5, r * 0.93, h * 0.78, r * 0.8, h, r * 0.72, h, r * 0.72, h - 0.05, 0.0, h - 0.05]), 14)
	for f: float in [0.1, 0.3, 0.7, 0.9]:
		var rr := r * (0.8 + 0.2 * sin(f * PI)) + 0.008
		g.lathe("iron", Vector3(0.0, h * f - 0.03, 0.0), Geo.prof([rr, 0.0, rr + 0.012, 0.0, rr + 0.012, 0.06, rr, 0.06]), 14)
	g.xf = Transform3D.IDENTITY
	if solid:
		_solid_cyl(t.origin + Vector3.UP * (h * 0.5), r, h)

func _crate(g: Geo, t: Transform3D, s: Vector3, solid: bool = true) -> void:
	g.xf = t
	var hy := s.y * 0.5
	var bw := 0.09
	g.box("crate", Vector3(0.0, hy, 0.0), s - Vector3(0.05, 0.05, 0.05))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			g.box("crate_d", Vector3(sx * (s.x - bw) * 0.5, hy, sz * (s.z - bw) * 0.5), Vector3(bw, s.y, bw))
		for sy: float in [-1.0, 1.0]:
			g.box("crate_d", Vector3(sx * (s.x - bw) * 0.5, hy + sy * (s.y - bw) * 0.5, 0.0), Vector3(bw, bw, s.z))
			g.box("crate_d", Vector3(0.0, hy + sy * (s.y - bw) * 0.5, sx * (s.z - bw) * 0.5), Vector3(s.x, bw, bw))
		g.beam("crate_d", Vector3(-s.x * 0.5 + bw, bw, sx * (s.z * 0.5 - 0.012)), Vector3(s.x * 0.5 - bw, s.y - bw, sx * (s.z * 0.5 - 0.012)), bw, 0.03, Vector3(0.0, 0.0, 1.0))
	g.xf = Transform3D.IDENTITY
	if solid:
		_solid_basis(t * Vector3(0.0, hy, 0.0), s, t.basis)

func _sack(g: Geo, p: Vector3, r: float = 0.38) -> void:
	g.ball("canvas", p + Vector3.UP * (r * 0.55), r, 0.6, 10, 6)
	g.tube("rope", p + Vector3(0.0, r * 1.05, 0.0), p + Vector3(0.0, r * 1.3, 0.0), r * 0.16, r * 0.28, 6)

func _chair(g: Geo, t: Transform3D) -> void:
	g.xf = t
	g.box("oak", Vector3(0.0, 0.47, 0.0), Vector3(0.44, 0.05, 0.44))
	for sx: float in [-1.0, 1.0]:
		g.box("oak", Vector3(sx * 0.19, 0.225, 0.19), Vector3(0.045, 0.45, 0.045))
		g.beam("oak", Vector3(sx * 0.19, 0.0, -0.19), Vector3(sx * 0.19, 1.02, -0.25), 0.045, 0.045, Vector3(0.0, 0.0, 1.0))
		g.box("oak", Vector3(sx * 0.19, 0.2, 0.0), Vector3(0.03, 0.03, 0.36))
	for y: float in [0.66, 0.82, 0.97]:
		g.box("oak", Vector3(0.0, y, -0.225 - (y - 0.47) * 0.06), Vector3(0.4, 0.07, 0.025))
	g.xf = Transform3D.IDENTITY

func _stool(g: Geo, p: Vector3) -> void:
	g.lathe("leather", p + Vector3.UP * 0.74, Geo.prof([0.0, 0.0, 0.2, 0.0, 0.21, 0.04, 0.17, 0.08, 0.0, 0.08]), 12)
	g.lathe("brass", p + Vector3.UP * 0.3, Geo.prof([0.15, 0.0, 0.17, 0.0, 0.17, 0.025, 0.15, 0.025]), 12)
	for i in 4:
		var a := TAU * (float(i) + 0.5) / 4.0
		g.tube("walnut", p + Vector3(cos(a) * 0.23, 0.0, sin(a) * 0.23), p + Vector3(cos(a) * 0.12, 0.74, sin(a) * 0.12), 0.022, -1.0, 6)

## Green-felt poker table with chairs, cards, chips, a bottle and a table lamp.
func _poker_table(g: Geo, t: Transform3D, chairs: int = 4) -> void:
	g.xf = t
	g.lathe("oak", Vector3.ZERO, Geo.prof([0.0, 0.0, 0.42, 0.0, 0.42, 0.05, 0.16, 0.1, 0.1, 0.3, 0.12, 0.62, 0.2, 0.7, 0.0, 0.7]), 12)
	g.lathe("oak", Vector3(0.0, 0.7, 0.0), Geo.prof([0.0, 0.0, 1.12, 0.0, 1.15, 0.03, 1.15, 0.085, 1.02, 0.1, 1.02, 0.09]), 20)
	g.lathe("felt", Vector3(0.0, 0.796, 0.0), Geo.prof([1.02, 0.0, 0.0, 0.0]), 20)
	var top := 0.8
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.4
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-dir.z, 0.0, dir.x)
		for k in 3: # a hand of cards
			g.box("ivory", dir * 0.62 + side * (float(k) - 1.0) * 0.085 + Vector3.UP * (top + 0.003 + 0.002 * float(k)), Vector3(0.07, 0.003, 0.1), Basis(Vector3.UP, -a + 0.2 * float(k - 1)))
		for k in 2: # chip stacks
			var key := "chip_r" if (i + k) % 2 == 0 else "chip_b"
			var cp := dir * 0.42 + side * (0.16 + 0.09 * float(k))
			g.tube(key, cp + Vector3.UP * top, cp + Vector3.UP * (top + 0.02 + 0.018 * float((i + k * 2) % 4)), 0.03, -1.0, 8)
	g.box("ivory", Vector3(0.12, top + 0.012, -0.08), Vector3(0.07, 0.022, 0.1), Basis(Vector3.UP, 0.5))
	g.lathe("bottle_a", Vector3(-0.2, top, 0.16), Geo.prof([0.0, 0.0, 0.045, 0.0, 0.045, 0.18, 0.017, 0.25, 0.017, 0.33, 0.0, 0.33]), 7)
	g.tube("bottle_c", Vector3(-0.32, top, 0.02), Vector3(-0.32, top + 0.07, 0.02), 0.025, 0.03, 6)
	g.lathe("brass", Vector3(0.0, top, 0.0), Geo.prof([0.0, 0.0, 0.09, 0.0, 0.1, 0.03, 0.05, 0.07, 0.04, 0.1, 0.0, 0.1]), 8)
	g.lathe("flame", Vector3(0.0, top + 0.1, 0.0), Geo.prof([0.035, 0.0, 0.06, 0.07, 0.045, 0.17, 0.02, 0.22]), 8)
	g.xf = Transform3D.IDENTITY
	_solid_cyl(t.origin + Vector3.UP * 0.42, 1.12, 0.84)
	for i in chairs:
		var a := TAU * float(i) / float(chairs) + 0.4 + PI * 0.25
		var dir := t.basis * Vector3(cos(a), 0.0, sin(a))
		_chair(g, _T(t.origin + dir * 1.62, atan2(-dir.x, -dir.z)))

func _hitch(g: Geo, a: Vector3, b: Vector3) -> void:
	for p in [a, b, (a + b) * 0.5]:
		g.tube("timber", p, p + Vector3.UP * 1.22, 0.085, 0.075, 8)
		g.lathe("timber", p + Vector3.UP * 1.22, Geo.prof([0.075, 0.0, 0.1, 0.03, 0.06, 0.1, 0.0, 0.12]), 8)
	g.tube("timber", a + Vector3.UP * 1.02, b + Vector3.UP * 1.02, 0.055, -1.0, 8)
	var pts := PackedVector3Array()
	for i in 9:
		var f := float(i) / 8.0
		pts.append(a.lerp(b, 0.12 + f * 0.36) + Vector3.UP * (1.06 - sin(f * PI) * 0.34))
	g.sweep("rope", pts, 0.018, 5)
	var mid := (a + b) * 0.5
	var d := b - a
	_solid_basis(mid + Vector3.UP * 0.6, Vector3(d.length(), 1.2, 0.2), Basis(d.normalized(), Vector3.UP, d.normalized().cross(Vector3.UP)))

func _trough(g: Geo, t: Transform3D) -> void:
	g.xf = t
	g.box("boards", Vector3(0.0, 0.3, 0.0), Vector3(0.7, 0.06, 2.2))
	for sx: float in [-1.0, 1.0]:
		g.box("boards", Vector3(sx * 0.37, 0.52, 0.0), Vector3(0.06, 0.5, 2.3), Basis(Vector3(0.0, 0.0, 1.0), -sx * 0.16))
		g.box("boards", Vector3(0.0, 0.52, sx * 1.12), Vector3(0.78, 0.5, 0.06))
		g.box("timber", Vector3(0.0, 0.14, sx * 0.8), Vector3(0.9, 0.28, 0.14))
		g.box("iron", Vector3(0.0, 0.56, sx * 0.55), Vector3(0.86, 0.05, 0.02))
	g.box("water", Vector3(0.0, 0.66, 0.0), Vector3(0.66, 0.02, 2.16))
	g.xf = Transform3D.IDENTITY
	_solid_basis(t * Vector3(0.0, 0.4, 0.0), Vector3(0.9, 0.8, 2.3), t.basis)

## Oil lantern hanging `drop` metres below `top`. Returns where its flame is.
func _lantern(g: Geo, top: Vector3, drop: float, s: float = 1.0) -> Vector3:
	var o := top + Vector3.DOWN * drop
	g.tube("iron", top, o, 0.012 + 0.006 * s, -1.0, 5, false)
	g.lathe("iron", o + Vector3.DOWN * (0.16 * s), Geo.prof([0.2, 0.0, 0.22, 0.02, 0.07, 0.13, 0.05, 0.16, 0.0, 0.16], s), 10)
	g.lathe("flame", o + Vector3.DOWN * (0.6 * s), Geo.prof([0.1, 0.0, 0.16, 0.12, 0.16, 0.32, 0.1, 0.44], s), 10)
	for i in 4:
		var a := TAU * float(i) / 4.0
		var w := Vector3(cos(a), 0.0, sin(a)) * (0.19 * s)
		g.tube("iron", o + w + Vector3.DOWN * (0.62 * s), o + w + Vector3.DOWN * (0.15 * s), 0.008 * s, -1.0, 4, false)
	g.lathe("iron", o + Vector3.DOWN * (0.74 * s), Geo.prof([0.0, 0.0, 0.17, 0.0, 0.19, 0.05, 0.19, 0.12, 0.1, 0.14, 0.0, 0.14], s), 10)
	return o + Vector3.DOWN * (0.4 * s)

func _lantern_post(g: Geo, base: Vector3, toward: Vector3, lit: bool) -> void:
	g.tube("timber", base, base + Vector3.UP * 3.7, 0.1, 0.085, 8)
	g.box("timber", base + Vector3.UP * 0.2, Vector3(0.34, 0.4, 0.34))
	var tip := base + Vector3.UP * 3.5 + toward * 1.0
	g.beam("timber", base + Vector3.UP * 3.5, tip, 0.09, 0.09)
	g.beam("timber", base + Vector3.UP * 2.8, base + Vector3.UP * 3.45 + toward * 0.65, 0.06, 0.06)
	var flame := _lantern(g, tip + toward * -0.1 + Vector3.DOWN * 0.05, 0.3, 1.2)
	if lit:
		_lamp(flame, lantern_light_energy * 0.8, 10.0)
	_solid_cyl(base + Vector3.UP * 1.8, 0.14, 3.6)

func _wheel(g: Geo, c: Vector3, r: float, axle: Vector3, spokes: int = 12) -> void:
	var u := axle.cross(Vector3.UP)
	if u.length_squared() < 0.001:
		u = axle.cross(Vector3.RIGHT)
	u = u.normalized()
	var v := axle.cross(u).normalized()
	var bs := Basis(u, axle, v)
	g.lathe("oak", c, Geo.prof([r - 0.09, -0.04, r, -0.04, r, 0.04, r - 0.09, 0.04, r - 0.09, -0.04]), 20, bs)
	g.lathe("iron", c, Geo.prof([r, -0.046, r + 0.014, -0.046, r + 0.014, 0.046, r, 0.046]), 20, bs)
	g.tube("oak", c - axle * 0.13, c + axle * 0.13, 0.1, -1.0, 10)
	g.tube("iron", c - axle * 0.15, c + axle * 0.15, 0.045, -1.0, 8)
	for i in spokes:
		var a := TAU * float(i) / float(spokes)
		var dir := u * cos(a) + v * sin(a)
		g.beam("oak", c + dir * 0.09, c + dir * (r - 0.08), 0.05, 0.045, axle)

## Stationary freight wagon (front toward +Z of `t`), loaded with crates, barrels and a tarped bundle.
func _wagon(g: Geo, t: Transform3D) -> void:
	var by := 1.05
	g.xf = t
	g.box("oak", Vector3(0.0, by, 0.0), Vector3(1.9, 0.1, 4.4))
	for sx: float in [-1.0, 1.0]:
		g.box("boards", Vector3(sx * 0.95, by + 0.38, 0.0), Vector3(0.07, 0.66, 4.4))
		g.box("boards", Vector3(0.0, by + 0.38, sx * 2.2), Vector3(1.9, 0.66, 0.07))
		for i in 4:
			g.box("timber", Vector3(sx * 1.0, by + 0.42, -1.8 + 1.2 * float(i)), Vector3(0.08, 0.9, 0.1))
		g.box("timber", Vector3(0.0, by - 0.2, sx * 1.5), Vector3(1.5, 0.22, 0.24))
		g.box("iron", Vector3(sx * 0.6, by + 0.78, 1.75), Vector3(0.05, 0.36, 0.3))
	g.tube("iron", Vector3(-1.2, 0.68, -1.5), Vector3(1.2, 0.68, -1.5), 0.05, -1.0, 8)
	g.tube("iron", Vector3(-1.2, 0.55, 1.5), Vector3(1.2, 0.55, 1.5), 0.05, -1.0, 8)
	g.beam("timber", Vector3(0.0, 0.66, -1.5), Vector3(0.0, 0.56, 1.5), 0.12, 0.12)
	for sx: float in [-1.0, 1.0]:
		_wheel(g, Vector3(sx * 1.12, 0.68, -1.5), 0.68, Vector3.RIGHT)
		_wheel(g, Vector3(sx * 1.12, 0.55, 1.5), 0.55, Vector3.RIGHT, 10)
	g.beam("timber", Vector3(0.0, 0.5, 1.6), Vector3(0.0, 0.12, 4.5), 0.1, 0.1)
	g.box("timber", Vector3(0.0, 0.36, 2.7), Vector3(1.5, 0.08, 0.1))
	g.box("oak", Vector3(0.0, by + 0.98, 1.75), Vector3(1.75, 0.07, 0.5))
	g.box("oak", Vector3(0.0, by + 1.26, 1.5), Vector3(1.75, 0.5, 0.06), Basis(Vector3.RIGHT, -0.2))
	g.box("oak", Vector3(0.0, by + 0.5, 2.35), Vector3(1.6, 0.06, 0.5), Basis(Vector3.RIGHT, -0.5))
	g.ball("canvas", Vector3(0.1, by + 0.5, -1.35), 0.85, 0.72, 12, 7)
	for z: float in [-1.75, -0.95]:
		var pts := PackedVector3Array()
		for i in 7:
			var a := PI * float(i) / 6.0
			pts.append(Vector3(0.1 + cos(a) * 0.87, by + 0.08 + sin(a) * 1.05, z))
		g.sweep("rope", pts, 0.018, 5)
	g.xf = Transform3D.IDENTITY
	_crate(g, t * _T(Vector3(-0.42, by + 0.05, 0.75), 0.1), Vector3(0.9, 0.8, 0.9), false)
	_crate(g, t * _T(Vector3(-0.4, by + 0.85, 0.7), -0.2), Vector3(0.6, 0.5, 0.6), false)
	_barrel(g, t * _T(Vector3(0.45, by + 0.05, 0.25)), 0.36, 0.95, false)
	_barrel(g, t * _T(Vector3(0.5, by + 0.05, 1.0)), 0.34, 0.9, false)
	_solid_basis(t * Vector3(0.0, 1.1, 0.0), Vector3(2.4, 2.2, 4.8), t.basis)
	_solid_basis(t * Vector3(0.0, 0.3, 3.3), Vector3(0.3, 0.6, 2.4), t.basis)

## Upright saloon piano with its stool (keyboard toward +Z of `t`).
func _piano(g: Geo, t: Transform3D) -> void:
	g.xf = t
	g.box("walnut", Vector3(0.0, 0.7, -0.1), Vector3(1.6, 1.3, 0.55))
	g.box("walnut", Vector3(0.0, 1.38, -0.08), Vector3(1.72, 0.06, 0.64))
	g.box("walnut", Vector3(0.0, 0.06, 0.02), Vector3(1.62, 0.12, 0.78))
	g.box("walnut", Vector3(0.0, 0.72, 0.3), Vector3(1.6, 0.1, 0.34))
	g.box("ivory", Vector3(0.0, 0.782, 0.35), Vector3(1.44, 0.02, 0.16))
	for i in 36:
		if i % 7 == 2 or i % 7 == 6:
			continue
		g.box("ebony", Vector3(-0.7 + 1.4 * (float(i) + 0.5) / 36.0, 0.8, 0.31), Vector3(0.018, 0.022, 0.09))
	g.box("walnut", Vector3(0.0, 0.91, 0.2), Vector3(1.5, 0.2, 0.03), Basis(Vector3.RIGHT, -0.12))
	g.box("walnut", Vector3(0.0, 1.12, 0.2), Vector3(0.9, 0.3, 0.02), Basis(Vector3.RIGHT, -0.2))
	g.box("paper", Vector3(0.0, 1.13, 0.215), Vector3(0.5, 0.24, 0.006), Basis(Vector3.RIGHT, -0.2))
	for sx: float in [-1.0, 1.0]:
		g.box("walnut", Vector3(sx * 0.74, 0.4, 0.3), Vector3(0.09, 0.62, 0.3))
		g.box("brass", Vector3(sx * 0.09, 0.07, 0.45), Vector3(0.05, 0.02, 0.12))
		g.tube("brass", Vector3(sx * 0.6, 1.05, 0.19), Vector3(sx * 0.6, 1.05, 0.3), 0.012, -1.0, 6)
		g.tube("ivory", Vector3(sx * 0.6, 1.06, 0.3), Vector3(sx * 0.6, 1.2, 0.3), 0.014, -1.0, 6)
	g.lathe("walnut", Vector3(0.0, 0.0, 0.95), Geo.prof([0.0, 0.0, 0.2, 0.0, 0.2, 0.04, 0.05, 0.08, 0.04, 0.46, 0.17, 0.5, 0.18, 0.56, 0.0, 0.56]), 12)
	g.xf = Transform3D.IDENTITY
	_solid_basis(t * Vector3(0.0, 0.7, 0.05), Vector3(1.7, 1.4, 0.8), t.basis)

func _bunk(g: Geo, t: Transform3D, blanket: String) -> void:
	g.xf = t
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			g.box("iron", Vector3(sx * 0.42, 0.3, sz * 0.98), Vector3(0.06, 0.6, 0.06))
		g.box("iron", Vector3(sx * 0.42, 0.44, 0.0), Vector3(0.05, 0.08, 2.0))
	g.box("boards", Vector3(0.0, 0.45, 0.0), Vector3(0.84, 0.04, 1.96))
	g.box("canvas", Vector3(0.0, 0.54, 0.0), Vector3(0.82, 0.14, 1.92))
	g.box(blanket, Vector3(0.0, 0.565, -0.3), Vector3(0.86, 0.12, 1.2))
	g.ball("canvas", Vector3(0.0, 0.66, 0.72), 0.24, 0.45, 8, 5)
	g.xf = Transform3D.IDENTITY
	_solid_basis(t * Vector3(0.0, 0.35, 0.0), Vector3(0.9, 0.7, 2.0), t.basis)

func _desk(g: Geo, t: Transform3D) -> void:
	g.xf = t
	g.box("walnut", Vector3(0.0, 0.8, 0.0), Vector3(1.7, 0.06, 0.85))
	for sx: float in [-1.0, 1.0]:
		g.box("walnut", Vector3(sx * 0.6, 0.4, 0.0), Vector3(0.45, 0.76, 0.76))
		for i in 3:
			g.box("oak", Vector3(sx * 0.6, 0.18 + 0.22 * float(i), 0.385), Vector3(0.38, 0.18, 0.012))
			g.tube("brass", Vector3(sx * 0.6, 0.18 + 0.22 * float(i), 0.39), Vector3(sx * 0.6, 0.18 + 0.22 * float(i), 0.42), 0.015, -1.0, 6)
	g.box("paper", Vector3(-0.3, 0.835, 0.05), Vector3(0.3, 0.008, 0.4), Basis(Vector3.UP, 0.2))
	g.box("paper", Vector3(0.1, 0.835, -0.1), Vector3(0.22, 0.006, 0.3), Basis(Vector3.UP, -0.4))
	g.lathe("brass", Vector3(0.6, 0.83, -0.15), Geo.prof([0.0, 0.0, 0.09, 0.0, 0.1, 0.03, 0.05, 0.07, 0.04, 0.1, 0.0, 0.1]), 8)
	g.lathe("flame", Vector3(0.6, 0.93, -0.15), Geo.prof([0.035, 0.0, 0.06, 0.07, 0.045, 0.17, 0.02, 0.22]), 8)
	g.xf = Transform3D.IDENTITY
	_solid_basis(t * Vector3(0.0, 0.42, 0.0), Vector3(1.7, 0.84, 0.85), t.basis)

## Lever rifle lying in the local XY plane, muzzle toward +X.
func _rifle(g: Geo, t: Transform3D) -> void:
	g.xf = t
	g.tube("iron", Vector3(0.08, 0.02, 0.0), Vector3(0.78, 0.02, 0.0), 0.014, -1.0, 6)
	g.tube("iron", Vector3(0.1, -0.012, 0.0), Vector3(0.6, -0.012, 0.0), 0.011, -1.0, 6)
	g.box("walnut", Vector3(0.28, -0.022, 0.0), Vector3(0.34, 0.045, 0.04))
	g.box("brass", Vector3.ZERO, Vector3(0.2, 0.085, 0.036))
	g.prism("walnut", Geo.prof([-0.1, 0.04, -0.1, -0.045, -0.2, -0.07, -0.52, -0.16, -0.54, -0.03, -0.3, 0.03]), 0.036, Transform3D.IDENTITY)
	g.sweep("iron", PackedVector3Array([Vector3(-0.08, -0.045, 0.0), Vector3(-0.07, -0.1, 0.0), Vector3(-0.16, -0.11, 0.0), Vector3(-0.2, -0.07, 0.0)]), 0.006, 4)
	g.xf = Transform3D.IDENTITY

## A real Six-Shooter (the weapon model) mounted on a wall, looking along `face`.
func _display_gun(pos: Vector3, face: Vector3, size: float = 1.5) -> Node3D:
	var gun := WeaponModels.build("six_shooter", Color(0.25, 0.95, 1.0), Color(0.6, 0.95, 1.0), 2.2)
	if gun == null:
		return null
	CowboyScript.merge_parts(gun, gun.get_node_or_null("Cylinder") as Node3D)
	gun.transform = Transform3D(Basis(Vector3.UP, atan2(face.x, face.z)).scaled(Vector3.ONE * size), pos)
	world_root.add_child(gun)
	return gun

func _poly3(arr: Array, sx: float, size: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(0, arr.size() - 1, 2):
		out.append(Vector3(float(arr[i]) * sx * size, float(arr[i + 1]) * size, 0.0))
	return out

## Neon bull-skull sign.
func _bull_skull(center: Vector3, face: Vector3, size: float, key: String, col: Color) -> void:
	var g := Geo.new()
	var f := face.normalized()
	g.xf = Transform3D(Basis(Vector3.UP.cross(f), Vector3.UP, f), center)
	var r := 0.03 * size
	for sx: float in [-1.0, 1.0]:
		g.sweep(key, _poly3(SKULL, sx, size), r, 6)
		g.sweep(key, _poly3(HORN, sx, size), r, 6)
		g.sweep(key, _poly3(EYE, sx, size), r * 0.8, 6, true)
		g.sweep(key, _poly3(NOSE, sx, size), r * 0.8, 6)
		for p in [Vector2(0.3, 0.3), Vector2(0.85, 0.6), Vector2(0.13, -0.5)]:
			g.tube("iron", Vector3(p.x * sx * size, p.y * size, -0.02), Vector3(p.x * sx * size, p.y * size, -0.24), 0.012, -1.0, 4)
	g.box("iron", Vector3(0.0, 0.45 * size, -0.22), Vector3(2.0 * size, 0.05, 0.03))
	g.box("iron", Vector3(0.0, 0.1 * size, -0.22), Vector3(0.05, 1.7 * size, 0.03))
	g.commit(_node("BullSkull"), _mats, false)
	_lamp(center + f * 0.9, neon_light_energy, 10.0, col)

## Small upright neon sign with lettering.
func _neon_sign(center: Vector3, face: Vector3, w: float, h: float, text: String, key: String, col: Color) -> void:
	var g := Geo.new()
	var f := face.normalized()
	g.xf = Transform3D(Basis(Vector3.UP.cross(f), Vector3.UP, f), center)
	g.box("iron", Vector3.ZERO, Vector3(w, h, 0.1))
	var hw := w * 0.5 - 0.06
	var hh := h * 0.5 - 0.06
	g.sweep(key, PackedVector3Array([Vector3(-hw, -hh, 0.08), Vector3(hw, -hh, 0.08), Vector3(hw, hh, 0.08), Vector3(-hw, hh, 0.08)]), 0.025, 6, true)
	g.commit(_node("NeonSign"), _mats, false)
	_text(text, center + f * 0.06, f, w * 0.62, h * 0.85, Color(col.r * 2.0, col.g * 2.0, col.b * 2.0))
	_lamp(center + f * 0.7, neon_light_energy * 0.6, 6.0, col)

## Pair of swinging saloon doors in a doorway `half_w` wide either side of `center`; yaw 0 = the doorway looks along Z.
func _batwing(center: Vector3, yaw: float, half_w: float, y0: float, y1: float) -> void:
	var frame := _node("SaloonDoors")
	frame.position = center
	frame.rotation.y = yaw
	var lw := half_w - 0.04
	var zax := Vector3(0.0, 0.0, 1.0)
	for sx: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.position = Vector3(sx * half_w, 0.0, 0.0)
		frame.add_child(hinge)
		var d := -sx
		var g := Geo.new()
		g.box("door", Vector3(d * 0.05, (y0 + y1) * 0.5, 0.0), Vector3(0.1, y1 - y0, 0.06))
		g.box("door", Vector3(d * (lw - 0.05), (y0 + y1 - 0.35) * 0.5, 0.0), Vector3(0.1, y1 - y0 - 0.35, 0.06))
		g.box("door", Vector3(d * lw * 0.5, y0 + 0.06, 0.0), Vector3(lw, 0.12, 0.06))
		g.beam("door", Vector3(d * 0.02, y1 - 0.06, 0.0), Vector3(d * (lw - 0.02), y1 - 0.41, 0.0), 0.12, 0.06, zax)
		for i in 8:
			var f := float(i) / 7.0
			var top := lerpf(y1 - 0.2, y1 - 0.52, 0.5)
			g.box("door", Vector3(d * lw * 0.5, lerpf(y0 + 0.2, top, f), 0.0), Vector3(lw - 0.2, 0.015, 0.11), Basis(Vector3.RIGHT, 0.6))
		g.tube("brass", Vector3(d * 0.05, y0 + 0.25, -0.05), Vector3(d * 0.05, y0 + 0.25, 0.05), 0.03, -1.0, 6)
		g.tube("brass", Vector3(d * 0.05, y1 - 0.3, -0.05), Vector3(d * 0.05, y1 - 0.3, 0.05), 0.03, -1.0, 6)
		g.commit(hinge, _mats, true)
		_doors.append({"frame": frame, "hinge": hinge, "k": -sx, "hw": half_w, "ang": 0.0, "vel": 0.0, "stiff": 1.0 + 0.12 * sx})

# ================================================================= left side: yard, stairs, saloon, card hall, back room

func _yard_left() -> void:
	var g := Geo.new()
	_crate(g, _T(Vector3(-22.6, D, 13.6), 0.2), Vector3(1.5, 1.5, 1.5))
	_crate(g, _T(Vector3(-22.5, D + 1.5, 13.5), -0.3), Vector3(1.0, 1.0, 1.0), false)
	_crate(g, _T(Vector3(-20.6, D, 14.7), 0.05), Vector3(1.2, 1.1, 1.2))
	_crate(g, _T(Vector3(-23.6, D, 9.6)), Vector3(1.8, 1.3, 1.6))
	_barrel(g, _T(Vector3(-18.4, D, 14.8)))
	_barrel(g, _T(Vector3(-17.4, D, 13.9)))
	_barrel(g, _T(Vector3(-18.3, D, 13.2)), 0.38, 1.0)
	_sack(g, Vector3(-21.6, D, 10.4))
	_sack(g, Vector3(-21.0, D, 9.7), 0.33)
	_chair(g, _T(Vector3(-19.2, D, 6.2), 0.6))
	# barrels beside and under the stair landing
	_barrel(g, _T(Vector3(-18.6, D, -19.6)))
	_barrel(g, _T(Vector3(-19.7, D, -20.4)))
	_barrel(g, _T(Vector3(-18.9, D, -21.0)), 0.4, 1.05)
	_barrel(g, _T(Vector3(-14.8, D, -20.2)), 0.4, 1.05)
	_lantern_post(g, Vector3(-13.3, D, 3.0), Vector3(1.0, 0.0, 0.0), true)
	g.commit(_node("YardLeft"), _mats, true)
	_bull_skull(Vector3(-HW + 0.5, 5.4, 2.0), Vector3(1.0, 0.0, 0.0), 2.5, "neon_c", Color(0.25, 0.95, 1.0))

func _stairs_and_balcony() -> void:
	var g := Geo.new()
	var x0 := -15.9
	var x1 := -13.3
	var xc := (x0 + x1) * 0.5
	var za := -10.0
	var zb := -18.5
	var rise := STORY - D
	var steps := 17
	for i in steps:
		var f := (float(i) + 1.0) / float(steps)
		g.box("deck", Vector3(xc, D + rise * f - 0.035, lerpf(za, zb, (float(i) + 0.5) / float(steps))), Vector3(x1 - x0, 0.07, (za - zb) / float(steps) + 0.06))
	for x: float in [x0 + 0.05, x1 - 0.05]:
		g.beam("timber", Vector3(x, D - 0.1, za + 0.2), Vector3(x, STORY - 0.2, zb), 0.1, 0.36)
		g.beam("walnut", Vector3(x, D + 1.0, za), Vector3(x, STORY + 1.05, zb), 0.1, 0.08)
		for i in 5:
			var f := float(i) / 4.0
			g.box("timber", Vector3(x, D + rise * f + 0.52, lerpf(za, zb, f)), Vector3(0.1, 1.05, 0.1))
	var slope := atan2(rise, za - zb)
	var run := Vector2(za - zb, rise).length()
	var rb := Basis(Vector3.RIGHT, slope)
	var mid := Vector3(xc, D + rise * 0.5, (za + zb) * 0.5)
	_solid_basis(mid - rb.y * 0.15, Vector3(x1 - x0, 0.3, run), rb)
	for x: float in [x0, x1]:
		_solid_basis(Vector3(x, mid.y, mid.z) + rb.y * 0.55, Vector3(0.1, 1.1, run), rb)
	# landing and the balcony along the saloon front
	var bx0 := -FRONT
	var bx1 := -12.9
	var bz1 := -64.0
	var bxm := (bx0 + bx1) * 0.5
	var bzm := (zb + bz1) * 0.5
	var bl := zb - bz1
	g.box("deck", Vector3(bxm, STORY - 0.06, bzm), Vector3(bx1 - bx0, 0.12, bl))
	g.box("timber", Vector3(bx1 - 0.07, STORY - 0.22, bzm), Vector3(0.14, 0.3, bl))
	for i in 23:
		g.box("timber", Vector3(bxm, STORY - 0.22, zb - 0.3 - 2.0 * float(i)), Vector3(bx1 - bx0, 0.2, 0.12))
	_solid(Vector3(bxm, STORY - 0.15, bzm), Vector3(bx1 - bx0, 0.3, bl))
	_railing(g, Vector3(bx1 - 0.06, STORY, zb), Vector3(bx1 - 0.06, STORY, bz1))
	_railing(g, Vector3(bx0, STORY, bz1 + 0.06), Vector3(bx1, STORY, bz1 + 0.06))
	_railing(g, Vector3(bx0 + 0.06, STORY, zb), Vector3(bx0 + 0.06, STORY, -22.0))
	_post(g, Vector3(-13.0, D, zb - 0.1), STORY + 1.1 - D, 0.24)
	_post(g, Vector3(-15.9, D, zb - 0.1), STORY - D, 0.24)
	for z: float in [-22.0, -28.0, -34.0, -40.0, -46.0, -52.0, -58.0, -64.0]:
		_post(g, Vector3(-13.0, D, z), 7.75 - D, 0.24)
	g.commit(_node("SaloonBalcony"), _mats, true)

func _saloon() -> void:
	var g := Geo.new()
	var z0 := -22.0
	var z1 := -64.0
	var zm := (z0 + z1) * 0.5
	var xf := -FRONT
	var xb := -BACK
	var xm := (xf + xb) * 0.5
	var top := 8.6
	_wall(g, "red", Vector3(xb, D, z0), Vector3(xb, D, z1), top - D)
	_wall(g, "red", Vector3(xb, D, z0), Vector3(xf, D, z0), top - D)
	_wall(g, "red", Vector3(xb, D, z1), Vector3(xf, D, z1), top - D, [[4.6, 3.4, 0.0, 3.3, 0]])
	# ground floor: open bar front, then a wall with the swinging doors
	for z: float in [-22.0, -28.0, -34.0, -40.0, -46.0, -52.0]:
		_post(g, Vector3(xf, D, z), STORY - D, 0.3)
	g.box("timber", Vector3(xf, STORY - 0.2, -37.0), Vector3(0.3, 0.4, 30.0))
	_wall(g, "red", Vector3(xf, D, -52.0), Vector3(xf, D, z1), STORY - D, [[2.2, 1.5, 1.1, 2.9, 1], [6.0, 2.6, 0.0, 3.0, 0], [9.8, 1.5, 1.1, 2.9, 1]])
	_batwing(Vector3(xf, D, -58.0), PI * 0.5, 1.2, 0.7, 2.3)
	# second floor: slab, joists, front wall with doors and lit windows, roof
	g.box("deck", Vector3(xm, STORY - 0.07, zm), Vector3(BACK - FRONT, 0.14, z0 - z1))
	for i in 15:
		g.box("timber", Vector3(xm, STORY - 0.26, z0 - 3.0 * float(i)), Vector3(BACK - FRONT, 0.24, 0.16))
	_wall(g, "red", Vector3(xf, STORY, z0), Vector3(xf, STORY, z1), top - STORY, [[3.5, 1.3, 0.9, 2.3, 1], [8.0, 1.2, 0.0, 2.4, 3], [14.5, 1.3, 0.9, 2.3, 1],
		[21.0, 1.2, 0.0, 2.4, 3], [27.5, 1.3, 0.9, 2.3, 1], [34.0, 1.2, 0.0, 2.4, 3], [38.5, 1.3, 0.9, 2.3, 1]])
	g.box("timber", Vector3(xm, top + 0.08, zm), Vector3(BACK - FRONT + 0.3, 0.16, z0 - z1 + 0.2))
	g.beam("tin", Vector3(xf + 0.05, 8.35, zm), Vector3(-12.75, 7.75, zm), z0 - z1 + 0.4, 0.05)
	g.box("timber", Vector3(-12.78, 7.62, zm), Vector3(0.07, 0.3, z0 - z1 + 0.4))
	# false front with the big sign
	_parapet(g, "red", -1.0, z0, z1, top, 10.1, "", 1.2)
	g.box("signboard", Vector3(xf + 0.12, 10.25, zm), Vector3(0.08, 2.5, 11.0))
	for e: float in [-1.0, 1.0]:
		g.box("gold", Vector3(xf + 0.15, 10.25 + e * 1.25, zm), Vector3(0.08, 0.09, 11.1))
		g.box("gold", Vector3(xf + 0.15, 10.25, zm + e * 5.5), Vector3(0.08, 2.59, 0.09))
	_text("THE LAST STOP", Vector3(xf + 0.18, 11.1, zm), Vector3(1.0, 0.0, 0.0), 9.0, 0.7, CREAM)
	_text("SALOON", Vector3(xf + 0.18, 9.9, zm), Vector3(1.0, 0.0, 0.0), 14.5, 2.5, Color(1.0, 0.8, 0.36))
	_neon_sign(Vector3(-12.72, 6.2, z0 - 0.3), Vector3(1.0, 0.0, 0.0), 0.75, 2.3, "B\nA\nR", "neon_r", Color(1.0, 0.2, 0.15))
	_neon_sign(Vector3(-12.72, 6.2, z1 + 0.3), Vector3(1.0, 0.0, 0.0), 0.75, 2.6, "O\nP\nE\nN", "neon_c", Color(0.25, 0.95, 1.0))
	# the bar: front counter with stools on the boardwalk side, back bar with mirror and bottles
	_counter(g, Vector3(xf - 1.3, D, -24.5), Vector3(xf - 1.3, D, -50.0), Vector3(1.0, 0.0, 0.0))
	_counter(g, Vector3(xf - 1.3, D, -50.0), Vector3(xf - 5.6, D, -50.0), Vector3(0.0, 0.0, -1.0))
	for i in 9:
		_stool(g, Vector3(xf - 0.4, D, -26.0 - 2.75 * float(i)))
	_bottles(g, Vector3(xf - 1.2, D + 1.14, -26.0), Vector3(xf - 1.2, D + 1.14, -48.5), 14)
	for i in 6:
		var mz := -27.4 - 4.1 * float(i)
		g.tube("bottle_c", Vector3(xf - 1.05, D + 1.14, mz), Vector3(xf - 1.05, D + 1.27, mz), 0.04, 0.045, 8)
	g.box("walnut", Vector3(xb + 0.45, D + 0.55, -37.0), Vector3(0.7, 1.1, 24.0))
	g.box("walnut", Vector3(xb + 0.47, D + 1.13, -37.0), Vector3(0.8, 0.06, 24.2))
	_solid(Vector3(xb + 0.45, D + 1.0, -37.0), Vector3(0.8, 2.0, 24.0))
	for i in 3:
		var y := D + 1.75 + 0.62 * float(i)
		g.box("walnut", Vector3(xb + 0.26, y, -37.0), Vector3(0.34, 0.045, 24.0))
		_bottles(g, Vector3(xb + 0.26, y + 0.022, -25.4), Vector3(xb + 0.26, y + 0.022, -33.2), 22)
		_bottles(g, Vector3(xb + 0.26, y + 0.022, -40.8), Vector3(xb + 0.26, y + 0.022, -48.6), 22)
	g.box("mirror", Vector3(xb + 0.12, D + 2.5, -37.0), Vector3(0.03, 1.7, 6.6))
	for e: float in [-1.0, 1.0]:
		g.box("gold", Vector3(xb + 0.14, D + 2.5 + e * 0.85, -37.0), Vector3(0.05, 0.08, 6.7))
		g.box("gold", Vector3(xb + 0.14, D + 2.5, -37.0 + e * 3.3), Vector3(0.05, 1.78, 0.08))
	for z: float in [-25.0, -33.4, -40.6, -49.0]:
		g.box("walnut", Vector3(xb + 0.3, D + 2.3, z), Vector3(0.36, 2.5, 0.3))
	g.box("walnut", Vector3(xb + 0.34, D + 3.66, -37.0), Vector3(0.6, 0.22, 24.6))
	# kegs on a rack at the end of the bar
	for i in 2:
		_barrel(g, Transform3D(Basis(Vector3(0.0, 0.0, 1.0), PI * 0.5), Vector3(xb + 1.5, D + 0.75, -52.4 - 1.0 * float(i))), 0.4, 1.0, false)
	g.box("timber", Vector3(xb + 1.0, D + 0.17, -52.9), Vector3(1.2, 0.34, 2.1))
	_solid(Vector3(xb + 1.0, D + 0.6, -52.9), Vector3(1.3, 1.2, 2.2))
	_poker_table(g, _T(Vector3(-21.2, D, -58.6), 0.3), 3)
	# wagon-wheel chandelier
	_wheel(g, Vector3(xm, 3.6, -37.0), 1.1, Vector3.UP, 8)
	g.tube("iron", Vector3(xm, 3.6, -37.0), Vector3(xm, STORY - 0.3, -37.0), 0.02, -1.0, 5, false)
	for i in 8:
		var a := TAU * float(i) / 8.0
		g.lathe("flame", Vector3(xm + cos(a) * 1.05, 3.66, -37.0 + sin(a) * 1.05), Geo.prof([0.03, 0.0, 0.06, 0.06, 0.04, 0.16, 0.0, 0.2]), 6)
	_lamp(Vector3(xm, 3.3, -37.0), lantern_light_energy * 1.1, 16.0)
	_lamp(Vector3(xm, 3.4, -57.5), lantern_light_energy * 0.8, 11.0)
	g.commit(_node("Saloon"), _mats, true)

func _card_hall() -> void:
	var g := Geo.new()
	var z0 := -64.0
	var z1 := -110.0
	_wall(g, "siding", Vector3(-BACK, D, z0), Vector3(-BACK, D, z1), STORY - D)
	_open_front(g, -1.0, z0, z1, 8)
	_ceiling(g, -1.0, z0, z1)
	_awning(g, -1.0, z0, z1)
	_parapet(g, "siding", -1.0, z0, z1, STORY, 5.8, "")
	var i := 0
	for z: float in [-70.0, -78.5, -87.0, -95.5]:
		_poker_table(g, _T(Vector3(-19.4 - 2.6 * float(i % 2), D, z), 0.5 * float(i)))
		i += 1
	_piano(g, _T(Vector3(-20.6, D, z1 + 0.6), 0.0))
	_chair(g, _T(Vector3(-23.6, D, -104.5), 0.9))
	_barrel(g, _T(Vector3(-24.4, D, -66.0)))
	for z: float in [-76.0, -92.0]:
		_lamp(_lantern(g, Vector3(-20.6, STORY - 0.36, z), 0.5, 1.2), lantern_light_energy * 0.9, 12.0)
	g.commit(_node("CardHall"), _mats, true)

## The back of the saloon: store room with the Six-Shooter strongbox.
func _back_room() -> void:
	var g := Geo.new()
	var z0 := -110.0
	var z1 := -146.0
	var xf := -FRONT
	var xb := -BACK
	_wall(g, "siding", Vector3(xb, D, z0), Vector3(xb, D, z1), STORY - D)
	_wall(g, "siding", Vector3(xb, D, z0), Vector3(xf, D, z0), STORY - D)
	_wall(g, "siding", Vector3(xb, D, z1), Vector3(xf, D, z1), STORY - D)
	_wall(g, "siding", Vector3(xf, D, z0), Vector3(xf, D, z1), STORY - D, [[6.0, 2.4, 0.0, 3.0, 0], [16.0, 1.5, 1.1, 2.8, 1], [27.0, 1.5, 1.1, 2.8, 1]])
	_batwing(Vector3(xf, D, -116.0), PI * 0.5, 1.1, 0.7, 2.3)
	_ceiling(g, -1.0, z0, z1)
	_awning(g, -1.0, z0, z1)
	_parapet(g, "siding", -1.0, z0, z1, STORY, 6.4, "BACK ROOM")
	_shelves(g, Vector3(xb + 0.1, D, -112.0), Vector3(xb + 0.1, D, -128.0), Vector3(1.0, 0.0, 0.0), 4, 1)
	_barrel(g, _T(Vector3(xb + 1.0, D, -130.4)))
	_barrel(g, _T(Vector3(xb + 1.9, D, -131.2)))
	_barrel(g, _T(Vector3(xb + 1.3, D + 1.15, -130.8)), 0.4, 1.0, false)
	_crate(g, _T(Vector3(xf - 1.4, D, -143.6), 0.1), Vector3(1.4, 1.2, 1.4))
	_crate(g, _T(Vector3(xf - 1.5, D + 1.2, -143.5), 0.4), Vector3(0.9, 0.8, 0.9), false)
	_crate(g, _T(Vector3(xf - 3.2, D, -144.2), -0.1), Vector3(1.1, 1.0, 1.1))
	_sack(g, Vector3(xb + 1.0, D, -144.4))
	_sack(g, Vector3(xb + 1.8, D, -144.8), 0.33)
	_desk(g, _T(Vector3(xf - 1.2, D, -124.0), PI * 0.5))
	_chair(g, _T(Vector3(xf - 2.3, D, -124.0), PI * 0.5))
	_lamp(_lantern(g, Vector3(-20.6, STORY - 0.36, -127.0), 0.5, 1.2), lantern_light_energy, 13.0)
	g.commit(_node("BackRoom"), _mats, true)
	_build_chest(Vector3(xb + 0.85, D, -138.0), PI * 0.5)
	# barrels and crates in the nook between the back room and the exit
	var gn := Geo.new()
	_barrel(gn, _T(Vector3(-23.6, D, -149.5)))
	_barrel(gn, _T(Vector3(-22.5, D, -150.3)))
	_crate(gn, _T(Vector3(-20.0, D, -156.4), 0.3), Vector3(1.6, 1.4, 1.6))
	_crate(gn, _T(Vector3(-22.6, D, -157.0)), Vector3(1.2, 1.0, 1.2))
	for i in 3:
		gn.box("straw", Vector3(-17.2, D + 0.3 + 0.6 * float(i / 2), -152.5 - 1.2 * float(i % 2)), Vector3(0.7, 0.6, 1.15))
	_solid(Vector3(-17.2, D + 0.6, -153.1), Vector3(0.8, 1.2, 2.4))
	_lantern_post(gn, Vector3(-13.3, D, -152.0), Vector3(1.0, 0.0, 0.0), true)
	gn.commit(_node("EndNook"), _mats, true)

# ================================================================= right side: stores, jail, freight

func _general_store() -> void:
	var g := Geo.new()
	var z0 := 2.0
	var z1 := -30.0
	_wall(g, "green", Vector3(BACK, D, z0), Vector3(BACK, D, z1), STORY - D)
	_wall(g, "green", Vector3(FRONT, D, z0), Vector3(BACK, D, z0), STORY - D)
	_wall(g, "green", Vector3(FRONT, D, z1), Vector3(BACK, D, z1), STORY - D)
	_open_front(g, 1.0, z0, z1, 5)
	_ceiling(g, 1.0, z0, z1)
	_awning(g, 1.0, z0, z1)
	_parapet(g, "green", 1.0, z0, z1, STORY, 6.6, "GENERAL STORE", 0.9)
	_counter(g, Vector3(FRONT + 1.1, D, -1.0), Vector3(FRONT + 1.1, D, -22.0), Vector3(-1.0, 0.0, 0.0))
	_shelves(g, Vector3(BACK - 0.1, D, 0.5), Vector3(BACK - 0.1, D, -28.5), Vector3(-1.0, 0.0, 0.0), 4, 0)
	_shelves(g, Vector3(FRONT + 2.5, D, z0 - 0.1), Vector3(BACK - 1.0, D, z0 - 0.1), Vector3(0.0, 0.0, -1.0), 4, 0)
	# on the counter: brass scale, till, jars, bolts of cloth
	var cy := D + 1.14
	g.lathe("brass", Vector3(FRONT + 1.1, cy, -4.0), Geo.prof([0.0, 0.0, 0.16, 0.0, 0.16, 0.03, 0.03, 0.06, 0.03, 0.42, 0.0, 0.42]), 8)
	g.box("brass", Vector3(FRONT + 1.1, cy + 0.42, -4.0), Vector3(0.03, 0.03, 0.7))
	for e: float in [-1.0, 1.0]:
		g.lathe("brass", Vector3(FRONT + 1.1, cy + 0.2, -4.0 + e * 0.33), Geo.prof([0.0, 0.0, 0.13, 0.03, 0.14, 0.05]), 8)
	g.box("iron", Vector3(FRONT + 1.1, cy + 0.2, -9.0), Vector3(0.5, 0.4, 0.45))
	g.box("brass", Vector3(FRONT + 1.02, cy + 0.46, -9.0), Vector3(0.3, 0.14, 0.4), Basis(Vector3(0.0, 0.0, 1.0), -0.5))
	_bottles(g, Vector3(FRONT + 1.2, cy, -12.0), Vector3(FRONT + 1.2, cy, -15.0), 7)
	for i in 4:
		var key := "cloth_r" if i % 2 == 0 else "cloth_b"
		g.tube(key, Vector3(FRONT + 0.8, cy + 0.09 + 0.17 * float(i / 2), -18.4 - 0.2 * float(i % 2)), Vector3(FRONT + 1.45, cy + 0.09 + 0.17 * float(i / 2), -18.4 - 0.2 * float(i % 2)), 0.09, -1.0, 8)
	# produce and sacks out on the boardwalk
	for p in [Vector3(FRONT - 1.2, D, -24.6), Vector3(FRONT - 1.1, D, -26.4)]:
		_barrel(g, _T(p), 0.42, 0.95)
		for k in 9:
			var a := TAU * float(k) / 9.0
			var rr := 0.26 if k < 6 else 0.1
			g.ball("apple", p + Vector3(cos(a) * rr, 0.93 + (0.0 if k < 6 else 0.09), sin(a) * rr), 0.085, 1.0, 6, 4)
	_sack(g, Vector3(FRONT - 1.0, D, 0.8))
	_sack(g, Vector3(FRONT - 1.5, D, 0.2), 0.34)
	_sack(g, Vector3(FRONT - 1.1, D + 0.36, 0.45), 0.32)
	_crate(g, _T(Vector3(BACK - 1.6, D, -25.5), 0.15), Vector3(1.2, 0.9, 1.2))
	_crate(g, _T(Vector3(BACK - 1.5, D + 0.9, -25.4), -0.2), Vector3(0.8, 0.6, 0.8), false)
	_lamp(_lantern(g, Vector3(20.6, STORY - 0.36, -14.0), 0.5, 1.2), lantern_light_energy, 13.0)
	g.commit(_node("GeneralStore"), _mats, true)
	# crates in the corner by the entrance
	var gy := Geo.new()
	_crate(gy, _T(Vector3(22.8, D, 13.4), -0.15), Vector3(1.6, 1.4, 1.6))
	_crate(gy, _T(Vector3(22.9, D + 1.4, 13.3), 0.25), Vector3(1.0, 0.9, 1.0), false)
	_crate(gy, _T(Vector3(20.4, D, 14.4), 0.1), Vector3(1.3, 1.1, 1.3))
	_crate(gy, _T(Vector3(23.4, D, 8.6)), Vector3(1.5, 1.2, 1.5))
	_barrel(gy, _T(Vector3(18.0, D, 14.6)))
	_sack(gy, Vector3(19.4, D, 9.4))
	gy.commit(_node("YardRight"), _mats, true)

func _gunsmith() -> void:
	var g := Geo.new()
	var z0 := -32.0
	var z1 := -60.0
	_wall(g, "tan", Vector3(BACK, D, z0), Vector3(BACK, D, z1), STORY - D)
	_wall(g, "tan", Vector3(FRONT, D, z0), Vector3(BACK, D, z0), STORY - D)
	_wall(g, "tan", Vector3(FRONT, D, z1), Vector3(BACK, D, z1), STORY - D)
	_open_front(g, 1.0, z0, z1, 5)
	_ceiling(g, 1.0, z0, z1)
	_awning(g, 1.0, z0, z1)
	_parapet(g, "tan", 1.0, z0, z1, STORY, 6.6, "GUNSMITH", 0.9)
	_counter(g, Vector3(FRONT + 1.1, D, -34.0), Vector3(FRONT + 1.1, D, -52.0), Vector3(-1.0, 0.0, 0.0))
	# rifle rack and a display board of Six-Shooters on the back wall
	g.box("walnut", Vector3(BACK - 0.12, D + 2.1, -39.0), Vector3(0.06, 2.4, 9.0))
	for i in 8:
		var rz := -36.0 - 2.0 * float(i % 4)
		var ry := D + 1.6 + 0.95 * float(i / 4)
		_rifle(g, Transform3D(Basis(Vector3(0.0, 0.0, -1.0), Vector3.UP, Vector3(1.0, 0.0, 0.0)).scaled(Vector3.ONE * 1.5), Vector3(BACK - 0.2, ry, rz)))
		for e: float in [-0.45, 0.6]:
			g.tube("brass", Vector3(BACK - 0.14, ry - 0.07, rz - e), Vector3(BACK - 0.3, ry - 0.07, rz - e), 0.015, -1.0, 6)
	g.box("felt", Vector3(BACK - 0.12, D + 2.1, -49.5), Vector3(0.06, 1.8, 5.0))
	for e: float in [-1.0, 1.0]:
		g.box("gold", Vector3(BACK - 0.14, D + 2.1 + e * 0.9, -49.5), Vector3(0.06, 0.07, 5.1))
	for i in 3:
		_display_gun(Vector3(BACK - 0.22, D + 2.15, -47.9 - 1.6 * float(i)), Vector3(-1.0, 0.0, 0.0))
	_shelves(g, Vector3(FRONT + 2.5, D, z0 - 0.1), Vector3(BACK - 1.0, D, z0 - 0.1), Vector3(0.0, 0.0, -1.0), 4, 2)
	# workbench, anvil on its stump, grindstone, powder kegs
	g.box("walnut", Vector3(21.0, D + 0.9, z1 + 0.6), Vector3(5.0, 0.1, 0.9))
	for x: float in [18.8, 23.2]:
		g.box("timber", Vector3(x, D + 0.43, z1 + 0.6), Vector3(0.14, 0.86, 0.8))
	_solid(Vector3(21.0, D + 0.5, z1 + 0.6), Vector3(5.0, 1.0, 0.9))
	g.box("iron", Vector3(19.6, D + 1.05, z1 + 0.6), Vector3(0.3, 0.2, 0.2))
	g.box("iron", Vector3(19.6, D + 1.12, z1 + 0.78), Vector3(0.24, 0.16, 0.06))
	g.tube("iron", Vector3(19.6, D + 1.05, z1 + 0.5), Vector3(19.6, D + 1.05, z1 + 1.05), 0.018, -1.0, 6)
	_bottles(g, Vector3(21.2, D + 0.95, z1 + 0.5), Vector3(22.8, D + 0.95, z1 + 0.5), 4)
	g.tube("oak", Vector3(19.0, D, -55.0), Vector3(19.0, D + 0.55, -55.0), 0.34, 0.31, 10)
	g.prism("iron", Geo.prof([-0.35, 0.0, 0.35, 0.0, 0.25, 0.08, 0.12, 0.14, 0.12, 0.3, 0.3, 0.33, 0.55, 0.42, 0.3, 0.46, -0.3, 0.46, -0.3, 0.3, -0.12, 0.3, -0.12, 0.14, -0.25, 0.08]),
		0.22, Transform3D(Basis(Vector3.UP, 0.6), Vector3(19.0, D + 0.55, -55.0)))
	_solid_cyl(Vector3(19.0, D + 0.5, -55.0), 0.4, 1.0)
	_wheel(g, Vector3(23.4, D + 0.85, -54.0), 0.45, Vector3(0.0, 0.0, 1.0), 6)
	for e: float in [-1.0, 1.0]:
		g.beam("timber", Vector3(23.4 + e * 0.5, D, -54.0 + 0.12), Vector3(23.4, D + 0.85, -54.0 + 0.12), 0.08, 0.08)
		g.beam("timber", Vector3(23.4 + e * 0.5, D, -54.0 - 0.12), Vector3(23.4, D + 0.85, -54.0 - 0.12), 0.08, 0.08)
	for p in [Vector3(BACK - 0.9, D, -57.6), Vector3(BACK - 1.7, D, -58.3), Vector3(BACK - 0.9, D, -58.9)]:
		_barrel(g, _T(p), 0.3, 0.7)
	_lamp(_lantern(g, Vector3(20.6, STORY - 0.36, -46.0), 0.5, 1.2), lantern_light_energy, 13.0)
	# barrels on the boardwalk between the stalls and the jail
	_barrel(g, _T(Vector3(FRONT + 0.9, D, -63.0)))
	_barrel(g, _T(Vector3(FRONT + 2.0, D, -63.8)))
	_barrel(g, _T(Vector3(FRONT + 1.1, D, -64.9)), 0.4, 1.05)
	g.commit(_node("Gunsmith"), _mats, true)

## Iron-bar wall from `a` to `b` (cell fronts and dividers).
func _bars(g: Geo, a: Vector3, b: Vector3, h: float = 4.1, solid: bool = true) -> void:
	var d := b - a
	var ln := d.length()
	var ax := d / ln
	var bs := Basis(ax, Vector3.UP, ax.cross(Vector3.UP))
	var n := maxi(int(ln / 0.16), 2)
	for i in n + 1:
		var p := a + ax * (ln * float(i) / float(n))
		g.tube("iron", p, p + Vector3.UP * h, 0.026, -1.0, 6, false)
	for f: float in [0.03, 0.5, 0.97]:
		g.box("iron", (a + b) * 0.5 + Vector3.UP * (h * f), Vector3(ln + 0.06, 0.07, 0.05), bs)
	if solid:
		_solid_basis((a + b) * 0.5 + Vector3.UP * (h * 0.5), Vector3(ln, h, 0.14), bs)

func _jail() -> void:
	var g := Geo.new()
	var z0 := -72.0
	var z1 := -112.0
	_wall(g, "grey", Vector3(BACK, D, z0), Vector3(BACK, D, z1), STORY - D)
	_wall(g, "grey", Vector3(FRONT, D, z0), Vector3(BACK, D, z0), STORY - D)
	_wall(g, "grey", Vector3(FRONT, D, z1), Vector3(BACK, D, z1), STORY - D)
	_wall(g, "grey", Vector3(FRONT, D, z0), Vector3(FRONT, D, z1), STORY - D, [[6.0, 1.8, 0.0, 2.9, 0], [12.0, 1.8, 1.2, 2.6, 2],
		[23.0, 1.5, 1.7, 2.7, 2], [30.3, 1.5, 1.7, 2.7, 2], [37.0, 1.5, 1.7, 2.7, 2]])
	_wall(g, "grey", Vector3(FRONT, D, -90.0), Vector3(BACK, D, -90.0), STORY - D, [[1.9, 1.7, 0.0, 2.9, 0]])
	_ceiling(g, 1.0, z0, z1)
	_awning(g, 1.0, z0, z1)
	_parapet(g, "grey", 1.0, z0, z1, STORY, 6.6, "JAIL / MARSHAL", 0.9)
	# marshal's office
	_desk(g, _T(Vector3(21.6, D, -80.0), -PI * 0.5))
	_chair(g, _T(Vector3(22.8, D, -80.0), -PI * 0.5))
	_chair(g, _T(Vector3(19.6, D, -81.2), PI * 0.4))
	g.lathe("iron", Vector3(24.2, D, -74.2), Geo.prof([0.0, 0.1, 0.28, 0.1, 0.34, 0.4, 0.36, 0.7, 0.3, 1.0, 0.2, 1.12, 0.1, 1.15, 0.0, 1.15]), 12)
	for k in 3:
		var a := TAU * float(k) / 3.0
		g.tube("iron", Vector3(24.2 + cos(a) * 0.3, D, -74.2 + sin(a) * 0.3), Vector3(24.2 + cos(a) * 0.2, D + 0.2, -74.2 + sin(a) * 0.2), 0.03, -1.0, 5)
	g.tube("iron", Vector3(24.2, D + 1.15, -74.2), Vector3(24.2, STORY - 0.1, -74.2), 0.09, -1.0, 8, false)
	g.box("flame", Vector3(23.86, D + 0.55, -74.2), Vector3(0.02, 0.14, 0.2))
	_solid_cyl(Vector3(24.2, D + 0.6, -74.2), 0.4, 1.2)
	g.box("walnut", Vector3(BACK - 0.12, D + 2.0, -86.5), Vector3(0.06, 1.3, 2.6))
	for i in 2:
		_rifle(g, Transform3D(Basis(Vector3(0.0, 0.0, -1.0), Vector3.UP, Vector3(1.0, 0.0, 0.0)).scaled(Vector3.ONE * 1.5), Vector3(BACK - 0.2, D + 1.75 + 0.5 * float(i), -86.3)))
	for i in 3:
		var pz := -77.0 - 2.4 * float(i)
		g.box("paper", Vector3(BACK - 0.1, D + 2.2, pz), Vector3(0.02, 1.1, 0.8), Basis(Vector3.RIGHT, 0.04 * float(i - 1)))
		_text("WANTED", Vector3(BACK - 0.12, D + 2.55, pz), Vector3(-1.0, 0.0, 0.0), 0.7, 0.2, Color(0.2, 0.1, 0.05), false)
		_text("ROGUE UNIT\n%d CHIPS" % (500 * (i + 1)), Vector3(BACK - 0.12, D + 1.95, pz), Vector3(-1.0, 0.0, 0.0), 0.7, 0.34, Color(0.25, 0.13, 0.07), false)
	_lamp(_lantern(g, Vector3(20.6, STORY - 0.36, -81.0), 0.5, 1.2), lantern_light_energy, 12.0)
	# cell block: three barred cells along the back, the middle door hanging open
	var cx := 20.0
	for c in 3:
		var zs := -90.1 - 7.3 * float(c)
		var ze := zs - 7.3
		_bars(g, Vector3(cx, D, zs), Vector3(cx, D, zs - 2.6))
		_bars(g, Vector3(cx, D, zs - 3.9), Vector3(cx, D, ze))
		if c == 1:
			_bars(g, Vector3(cx, D, zs - 3.9), Vector3(cx - 1.25, D, zs - 4.25), 4.0, false)
		else:
			_bars(g, Vector3(cx, D, zs - 2.6), Vector3(cx, D, zs - 3.9))
			g.box("iron", Vector3(cx - 0.06, D + 1.5, zs - 2.75), Vector3(0.08, 0.3, 0.2))
		if c > 0:
			_bars(g, Vector3(cx, D, zs), Vector3(BACK, D, zs))
		_bunk(g, _T(Vector3(BACK - 0.75, D, zs - 4.6)), "cloth_r" if c % 2 == 0 else "cloth_b")
		g.lathe("iron", Vector3(cx + 1.0, D, zs - 6.4), Geo.prof([0.0, 0.0, 0.16, 0.0, 0.2, 0.3, 0.19, 0.3, 0.15, 0.02, 0.0, 0.02]), 10)
	g.box("iron", Vector3(cx, D + 4.14, -101.05), Vector3(0.12, 0.16, 21.9))
	_lamp(_lantern(g, Vector3(18.0, STORY - 0.36, -101.0), 0.5, 1.1), lantern_light_energy * 0.8, 12.0)
	g.commit(_node("Jail"), _mats, true)

func _freight_yard() -> void:
	var g := Geo.new()
	_wagon(g, _T(Vector3(19.6, D, -128.0), 0.06))
	_crate(g, _T(Vector3(22.4, D, -142.0), 0.12), Vector3(1.9, 1.7, 1.9))
	_crate(g, _T(Vector3(22.5, D + 1.7, -141.9), -0.25), Vector3(1.2, 1.0, 1.2), false)
	_crate(g, _T(Vector3(18.6, D, -145.6), -0.1), Vector3(1.6, 1.4, 1.6))
	_crate(g, _T(Vector3(20.4, D, -147.6), 0.3), Vector3(1.2, 1.0, 1.2))
	_crate(g, _T(Vector3(23.0, D, -151.0)), Vector3(2.0, 1.8, 2.0))
	_crate(g, _T(Vector3(23.1, D + 1.8, -151.2), 0.2), Vector3(1.3, 1.1, 1.3), false)
	_crate(g, _T(Vector3(19.2, D, -154.6), -0.2), Vector3(1.5, 1.2, 1.5))
	_crate(g, _T(Vector3(17.2, D, -137.0), 0.4), Vector3(1.1, 0.9, 1.1))
	_barrel(g, _T(Vector3(17.6, D, -119.4)))
	_barrel(g, _T(Vector3(18.6, D, -120.3)))
	_barrel(g, _T(Vector3(24.0, D, -135.6)))
	_barrel(g, _T(Vector3(23.9, D, -157.2)))
	_sack(g, Vector3(21.4, D, -156.6))
	_sack(g, Vector3(22.0, D, -157.2), 0.34)
	_sack(g, Vector3(21.6, D + 0.38, -156.9), 0.32)
	_lantern_post(g, Vector3(13.3, D, -138.0), Vector3(-1.0, 0.0, 0.0), true)
	g.commit(_node("FreightYard"), _mats, true)
	_text("DEADWOOD\nFREIGHT CO.", Vector3(22.4 - 0.96, D + 0.9, -142.0), Vector3(-1.0, 0.0, 0.12), 1.5, 0.9, Color(0.16, 0.09, 0.05), false)
	_text("404", Vector3(23.0 - 1.01, D + 0.95, -151.0), Vector3(-1.0, 0.0, 0.0), 1.2, 0.8, Color(0.16, 0.09, 0.05), false)

# ================================================================= street

## Hitching rails, troughs, barrels, lantern posts and two poker tables along both kerbs (the middle stays clear).
# ================================================================= saloon patrons

## Where the saloon patrons sit: the floor point under each one, the way they face, the seat (0 keg, 1 upturned crate,
## 2 the bench along the saloon wall), their size against patron_height, their drink (0 bottle, 1 tin mug, 2 coolant can)
## and their colours (coat, hat, bandana, optics, plating).
func _patron_seats() -> Array:
	var copper := Color(0.66, 0.36, 0.2)
	var steel := Color(0.5, 0.52, 0.55)
	var brass := Color(0.68, 0.53, 0.24)
	return [
		# two across a crate table on the boardwalk, by the open bar
		{"p": Vector3(-13.85, D, -30.45), "f": Vector3(0.0, 0.0, -1.0), "kind": 0, "h": 1.0, "drink": 0, "tilt": -10.0,
			"coat": Color(0.2, 0.26, 0.33), "hat": Color(0.5, 0.4, 0.27), "scarf": Color(0.72, 0.52, 0.1), "eye": Color(0.2, 1.0, 0.8), "plate": brass},
		{"p": Vector3(-13.85, D, -32.55), "f": Vector3(0.0, 0.0, 1.0), "kind": 1, "h": 1.04, "drink": 1, "tilt": -4.0,
			"coat": Color(0.28, 0.3, 0.17), "hat": Color(0.1, 0.09, 0.09), "scarf": Color(0.76, 0.7, 0.55), "eye": Color(0.45, 1.0, 0.4), "plate": steel},
		# two on the bench under the saloon window, past the swinging doors
		{"p": Vector3(-15.4, D, -60.85), "f": Vector3(1.0, 0.0, 0.0), "kind": 2, "h": 1.0, "drink": 1, "tilt": -14.0,
			"coat": Color(0.36, 0.14, 0.12), "hat": Color(0.42, 0.4, 0.37), "scarf": Color(0.1, 0.36, 0.22), "eye": Color(0.3, 0.9, 1.0), "plate": copper},
		{"p": Vector3(-15.4, D, -62.5), "f": Vector3(1.0, 0.0, 0.0), "kind": 2, "h": 1.0, "drink": 0, "tilt": -6.0,
			"coat": Color(0.3, 0.3, 0.3), "hat": Color(0.3, 0.2, 0.12), "scarf": Color(0.12, 0.25, 0.56), "eye": Color(0.2, 1.0, 0.8), "plate": brass},
		# three around a barrel in the street, out of the way of the gunfight
		{"p": Vector3(-9.82, 0.0, -49.0), "f": Vector3(-0.87, 0.0, -0.5), "kind": 0, "h": 0.97, "drink": 2, "tilt": -8.0,
			"coat": Color(0.5, 0.38, 0.24), "hat": Color(0.22, 0.14, 0.09), "scarf": Color(0.1, 0.45, 0.48), "eye": Color(0.45, 1.0, 0.4), "plate": steel},
		{"p": Vector3(-11.58, 0.0, -49.0), "f": Vector3(0.87, 0.0, -0.5), "kind": 1, "h": 1.03, "drink": 0, "tilt": -12.0,
			"coat": Color(0.15, 0.15, 0.17), "hat": Color(0.7, 0.64, 0.5), "scarf": Color(0.42, 0.16, 0.5), "eye": Color(0.3, 0.9, 1.0), "plate": copper},
		{"p": Vector3(-10.7, 0.0, -50.52), "f": Vector3(0.0, 0.0, 1.0), "kind": 0, "h": 1.0, "drink": 1, "tilt": -5.0,
			"coat": Color(0.44, 0.24, 0.12), "hat": Color(0.36, 0.3, 0.2), "scarf": Color(0.72, 0.52, 0.1), "eye": Color(0.2, 1.0, 0.8), "plate": brass},
		# one on his own by the barrel at the saloon corner, watching the street
		{"p": Vector3(-13.92, D, -20.25), "f": Vector3(1.0, 0.0, 0.25), "kind": 0, "h": 1.02, "drink": 2, "tilt": -16.0,
			"coat": Color(0.34, 0.4, 0.33), "hat": Color(0.24, 0.2, 0.17), "scarf": Color(0.62, 0.3, 0.1), "eye": Color(0.3, 0.9, 1.0), "plate": steel},
	]

## A drinks spread on a table top at `top`: a bottle, two shot glasses, a hand of cards and a few chips.
func _table_spread(g: Geo, top: Vector3, yaw: float, lamp: bool = false) -> void:
	g.xf = _T(top, yaw)
	g.lathe("bottle_a", Vector3(-0.12, 0.0, 0.1), Geo.prof([0.0, 0.0, 0.042, 0.0, 0.044, 0.01, 0.044, 0.17, 0.017, 0.24, 0.017, 0.31, 0.021, 0.315, 0.0, 0.32]), 9)
	g.lathe("ivory", Vector3(-0.12, 0.05, 0.1), Geo.prof([0.0445, 0.0, 0.0455, 0.004, 0.0455, 0.076, 0.0445, 0.08]), 9)
	for gp in [Vector3(0.1, 0.0, 0.16), Vector3(0.17, 0.0, -0.1)]:
		g.lathe("bottle_c", gp, Geo.prof([0.0, 0.0, 0.021, 0.0, 0.026, 0.06, 0.023, 0.06, 0.019, 0.008, 0.0, 0.008]), 8)
	for k in 4:
		g.box("ivory", Vector3(-0.04 + 0.05 * float(k), 0.002 + 0.0015 * float(k), -0.13), Vector3(0.06, 0.002, 0.088), Basis(Vector3.UP, 0.5 - 0.3 * float(k)))
	g.box("ivory", Vector3(-0.2, 0.011, -0.1), Vector3(0.062, 0.022, 0.09), Basis(Vector3.UP, -0.4))
	for k in 3:
		var cp := Vector3(0.02 + 0.07 * float(k), 0.0, 0.02 - 0.04 * float(k % 2))
		g.tube("chip_r" if k % 2 == 0 else "chip_b", cp, cp + Vector3.UP * (0.012 + 0.012 * float(k)), 0.028, -1.0, 8)
	if lamp:
		g.lathe("brass", Vector3(0.2, 0.0, 0.2), Geo.prof([0.0, 0.0, 0.07, 0.0, 0.078, 0.024, 0.04, 0.055, 0.032, 0.08, 0.0, 0.08]), 8)
		g.lathe("flame", Vector3(0.2, 0.08, 0.2), Geo.prof([0.028, 0.0, 0.048, 0.055, 0.036, 0.135, 0.016, 0.175]), 8)
	g.xf = Transform3D.IDENTITY

## Low seats and tables for the saloon patrons. Their legs are shorter than a person's, so the bar stools and the
## poker chairs do not fit them: each seat is as tall as its patron needs (saloon_patron.gd seat_height_for).
func _patron_furniture() -> void:
	if not patrons_enabled:
		return
	var g := Geo.new()
	var seats := _patron_seats()
	for i in seats.size():
		var s: Dictionary = seats[i]
		var sh: float = PatronScript.seat_height_for(patron_height * float(s["h"]))
		var p: Vector3 = s["p"]
		var f: Vector3 = (s["f"] as Vector3).normalized()
		var yaw := atan2(f.x, f.z)
		match int(s["kind"]):
			0:
				_barrel(g, _T(p - f * 0.05, yaw + 0.7 * float(i)), 0.27, sh, false)
			1:
				_crate(g, _T(p - f * 0.05, yaw), Vector3(0.56, sh, 0.48), false)
		if int(s["kind"]) != 2: # the seat stays solid after its patron has got up
			_solid_cyl(p + Vector3.UP * (sh * 0.5), 0.3, sh)
	# crate table between the two on the boardwalk
	_crate(g, _T(Vector3(-13.85, D, -31.5), 0.12), Vector3(0.66, 0.5, 0.66))
	_table_spread(g, Vector3(-13.85, D + 0.5, -31.5), 0.12 + PI * 0.5)
	# barrel table of the three in the street, with their lamp
	_barrel(g, _T(Vector3(-10.7, 0.0, -49.5), 0.3), 0.4, 0.62)
	g.lathe("oak", Vector3(-10.7, 0.62, -49.5), Geo.prof([0.0, 0.0, 0.5, 0.0, 0.52, 0.012, 0.52, 0.034, 0.5, 0.046, 0.0, 0.046]), 16)
	_table_spread(g, Vector3(-10.7, 0.666, -49.5), 0.9, true)
	# the bench under the saloon window
	var bsh: float = PatronScript.seat_height_for(patron_height)
	var bx := -15.44
	var bz0 := -59.95
	var bz1 := -63.45
	var bzm := (bz0 + bz1) * 0.5
	var bl := bz0 - bz1
	for k in 2: # two seat planks with a gap, rounded front edge
		g.box("oak", Vector3(bx - 0.105 + 0.21 * float(k), D + bsh - 0.022, bzm), Vector3(0.195, 0.044, bl))
	g.tube("oak", Vector3(bx + 0.205, D + bsh - 0.022, bz0), Vector3(bx + 0.205, D + bsh - 0.022, bz1), 0.022, -1.0, 8)
	for k in 3: # trestle legs with a stretcher and a back upright
		var z := lerpf(bz0 - 0.22, bz1 + 0.22, float(k) / 2.0)
		g.beam("walnut", Vector3(bx + 0.19, D, z), Vector3(bx + 0.13, D + bsh - 0.044, z), 0.07, 0.05)
		g.beam("walnut", Vector3(bx - 0.2, D, z), Vector3(bx - 0.16, D + bsh - 0.044, z), 0.07, 0.05)
		g.box("walnut", Vector3(bx, D + bsh * 0.38, z), Vector3(0.36, 0.045, 0.045))
		g.box("walnut", Vector3(bx, D + bsh - 0.066, z), Vector3(0.4, 0.044, 0.07))
		g.beam("walnut", Vector3(bx - 0.2, D + bsh - 0.044, z), Vector3(bx - 0.31, D + bsh + 0.56, z), 0.06, 0.045)
		g.lathe("brass", Vector3(bx - 0.31, D + bsh + 0.56, z), Geo.prof([0.0, 0.0, 0.024, 0.0, 0.03, 0.02, 0.018, 0.045, 0.0, 0.05]), 8)
	for k in 3: # back slats, leaning a little
		var y := D + bsh + 0.16 + 0.15 * float(k)
		g.box("oak", Vector3(bx - 0.2 - 0.024 * float(k) - 0.055, y, bzm), Vector3(0.026, 0.11, bl), Basis(Vector3(0.0, 0.0, 1.0), 0.16))
	g.tube("iron", Vector3(bx - 0.02, D + bsh * 0.38, bz0 - 0.22), Vector3(bx - 0.02, D + bsh * 0.38, bz1 + 0.22), 0.012, -1.0, 6)
	_solid(Vector3(bx - 0.03, D + bsh * 0.5, bzm), Vector3(0.48, bsh, bl))
	# on and beside the bench: a bottle and a tin plate between the two, a brass spittoon, a keg with a lamp at the far end
	g.lathe("bottle_g", Vector3(bx + 0.02, D + bsh, -61.7), Geo.prof([0.0, 0.0, 0.04, 0.0, 0.042, 0.01, 0.042, 0.16, 0.016, 0.23, 0.016, 0.3, 0.0, 0.3]), 9)
	g.lathe("iron", Vector3(bx - 0.02, D + bsh, -60.2), Geo.prof([0.0, 0.004, 0.07, 0.004, 0.1, 0.016, 0.104, 0.016, 0.072, 0.0, 0.0, 0.0]), 10)
	g.lathe("brass", Vector3(bx + 0.08, D, -59.5), Geo.prof([0.0, 0.0, 0.1, 0.0, 0.13, 0.05, 0.12, 0.11, 0.07, 0.15, 0.075, 0.17, 0.13, 0.21, 0.12, 0.21, 0.06, 0.165, 0.0, 0.165]), 12)
	_barrel(g, _T(Vector3(bx + 0.02, D, -63.82), 0.5), 0.3, 0.56)
	g.lathe("brass", Vector3(bx + 0.02, D + 0.56, -63.82), Geo.prof([0.0, 0.0, 0.07, 0.0, 0.078, 0.024, 0.04, 0.055, 0.032, 0.08, 0.0, 0.08]), 8)
	g.lathe("flame", Vector3(bx + 0.02, D + 0.64, -63.82), Geo.prof([0.028, 0.0, 0.048, 0.055, 0.036, 0.135, 0.016, 0.175]), 8)
	# the lone one's bottle on the barrel behind him
	g.lathe("bottle_a", Vector3(-14.72, D + 1.0, -20.3), Geo.prof([0.0, 0.0, 0.042, 0.0, 0.044, 0.01, 0.044, 0.17, 0.017, 0.24, 0.017, 0.31, 0.0, 0.31]), 9)
	g.lathe("bottle_c", Vector3(-14.9, D + 1.0, -20.08), Geo.prof([0.0, 0.0, 0.021, 0.0, 0.026, 0.06, 0.023, 0.06, 0.019, 0.008, 0.0, 0.008]), 8)
	g.commit(_node("PatronFurniture"), _mats, true)

## Props every gunman of the car shares: the Six-Shooter's six rounds and the long reload.
func _gun_props() -> Dictionary:
	return {"hp": cowboy_hp, "shot_damage": cowboy_shot_damage, "cylinder_rounds": cowboy_cylinder_rounds, "reload_time": cowboy_reload_time}

func _look_props(s: Dictionary) -> Dictionary:
	return {"duster_color": s["coat"], "hat_color": s["hat"], "bandana_color": s["scarf"], "eye_color": s["eye"], "bronze_color": s["plate"],
		"hat_tilt_deg": float(s["tilt"])}

func _spawn_patrons() -> void:
	if not patrons_enabled:
		return
	var seats := _patron_seats()
	var rect := _enemy_bounds()
	for i in mini(patron_count, seats.size()):
		var s: Dictionary = seats[i]
		var f: Vector3 = s["f"]
		var props := _gun_props()
		props.merge(_look_props(s))
		props.merge({"bounds": rect, "seated": true, "patron_height": patron_height * float(s["h"]), "drink_kind": int(s["drink"]),
			"wake_range": patron_wake_range})
		_spawn_enemy(PatronScript, props, s["p"], atan2(f.x, f.z), "SaloonPatron%d" % (i + 1))

## Workers and customers inside the buildings: where each stands, the way they face, and how far they step to either
## side when the shooting starts (reach along x and z, so a worker stays behind the counter).
func _townsfolk_spots() -> Array:
	var copper := Color(0.66, 0.36, 0.2)
	var steel := Color(0.5, 0.52, 0.55)
	var brass := Color(0.68, 0.53, 0.24)
	return [
		{"n": "Barkeep", "p": Vector3(-19.7, D, -37.0), "f": Vector3(1.0, 0.0, 0.0), "reach": Vector2(0.5, 9.0), "h": 1.02, "tilt": -12.0,
			"coat": Color(0.82, 0.8, 0.74), "hat": Color(0.12, 0.11, 0.11), "scarf": Color(0.1, 0.1, 0.1), "eye": Color(1.0, 0.75, 0.2), "plate": brass},
		{"n": "BarCustomer", "p": Vector3(-15.6, D, -38.4), "f": Vector3(-1.0, 0.0, 0.0), "reach": Vector2(0.5, 4.0), "h": 0.98, "tilt": -6.0,
			"coat": Color(0.3, 0.2, 0.3), "hat": Color(0.3, 0.24, 0.16), "scarf": Color(0.7, 0.62, 0.3), "eye": Color(0.3, 0.9, 1.0), "plate": steel},
		{"n": "Shopkeeper", "p": Vector3(19.2, D, -13.6), "f": Vector3(-1.0, 0.0, 0.0), "reach": Vector2(0.4, 6.0), "h": 1.0, "tilt": -10.0,
			"coat": Color(0.2, 0.36, 0.25), "hat": Color(0.55, 0.47, 0.3), "scarf": Color(0.8, 0.78, 0.7), "eye": Color(1.0, 0.75, 0.2), "plate": copper},
		{"n": "StoreCustomer", "p": Vector3(14.6, D, -14.0), "f": Vector3(1.0, 0.0, 0.0), "reach": Vector2(0.6, 5.0), "h": 0.96, "tilt": -4.0,
			"coat": Color(0.45, 0.36, 0.2), "hat": Color(0.2, 0.16, 0.12), "scarf": Color(0.15, 0.3, 0.6), "eye": Color(0.45, 1.0, 0.4), "plate": brass},
		{"n": "Gunsmith", "p": Vector3(19.2, D, -42.0), "f": Vector3(-1.0, 0.0, 0.0), "reach": Vector2(0.4, 6.0), "h": 1.05, "tilt": -14.0,
			"coat": Color(0.24, 0.17, 0.11), "hat": Color(0.16, 0.15, 0.15), "scarf": Color(0.5, 0.3, 0.1), "eye": Color(1.0, 0.75, 0.2), "plate": steel},
		{"n": "Deputy", "p": Vector3(18.4, D, -76.2), "f": Vector3(-1.0, 0.0, 0.0), "reach": Vector2(1.0, 1.4), "h": 1.03, "tilt": -8.0,
			"coat": Color(0.16, 0.2, 0.3), "hat": Color(0.62, 0.56, 0.42), "scarf": Color(0.55, 0.08, 0.06), "eye": Color(1.0, 0.75, 0.2), "plate": brass},
	]

func _spawn_townsfolk() -> void:
	if not townsfolk_enabled:
		return
	for s: Dictionary in _townsfolk_spots():
		var p: Vector3 = s["p"]
		var f: Vector3 = s["f"]
		var reach: Vector2 = s["reach"]
		var props := _gun_props()
		props.merge(_look_props(s))
		props.merge({"bounds": Rect2(p.x - reach.x, p.z - reach.y, reach.x * 2.0, reach.y * 2.0), "seated": false,
			"patron_height": patron_height * float(s["h"]), "wake_range": townsfolk_wake_range})
		_spawn_enemy(PatronScript, props, p, atan2(f.x, f.z), str(s["n"]))

func _build_street() -> void:
	var g := Geo.new()
	for z: float in [-5.0, -41.0, -121.0]:
		_hitch(g, Vector3(-11.5, 0.0, z + 3.0), Vector3(-11.5, 0.0, z - 3.0))
	for z: float in [-9.0, -43.0, -87.0]:
		_hitch(g, Vector3(11.5, 0.0, z + 3.0), Vector3(11.5, 0.0, z - 3.0))
	_trough(g, _T(Vector3(-11.3, 0.0, -31.0)))
	_trough(g, _T(Vector3(-11.3, 0.0, -150.0)))
	_trough(g, _T(Vector3(11.3, 0.0, -64.0)))
	for p in [Vector3(-11.4, 0.0, -20.5), Vector3(-10.6, 0.0, -21.4), Vector3(-11.5, 0.0, -22.5), Vector3(-11.6, 0.0, -76.0), Vector3(-11.1, 0.0, -77.2),
			Vector3(11.4, 0.0, -22.0), Vector3(11.5, 0.0, -68.5), Vector3(10.7, 0.0, -69.6), Vector3(11.4, 0.0, 7.0), Vector3(11.3, 0.0, -110.5)]:
		_barrel(g, _T(p))
	_poker_table(g, _T(Vector3(-10.5, 0.0, -70.0), 0.2))
	_poker_table(g, _T(Vector3(-10.6, 0.0, -84.0), 0.9))
	_crate(g, _T(Vector3(-11.2, 0.0, -140.0), 0.2), Vector3(1.2, 1.0, 1.2))
	_crate(g, _T(Vector3(11.2, 0.0, -112.4), -0.3), Vector3(1.3, 1.1, 1.3))
	_crate(g, _T(Vector3(11.0, 0.0, 5.2), 0.4), Vector3(1.0, 0.9, 1.0))
	for i in 3:
		g.box("straw", Vector3(11.3, 0.3 + 0.6 * float(i / 2), -135.4 - 1.2 * float(i % 2)), Vector3(0.7, 0.6, 1.15))
	_solid(Vector3(11.3, 0.6, -136.0), Vector3(0.8, 1.2, 2.4))
	var lit := 0
	for z: float in [-14.0, -56.0, -98.0, -132.0]:
		_lantern_post(g, Vector3(-11.9, 0.0, z), Vector3(1.0, 0.0, 0.0), lit % 2 == 0)
		lit += 1
	for z: float in [2.0, -34.0, -76.0, -116.0, -150.0]:
		_lantern_post(g, Vector3(11.9, 0.0, z), Vector3(-1.0, 0.0, 0.0), lit % 2 == 0)
		lit += 1
	g.commit(_node("StreetProps"), _mats, true)

# ================================================================= swinging doors

func _update_doors(delta: float) -> void:
	var dt := minf(delta, 0.05)
	for d in _doors:
		var frame: Node3D = d["frame"]
		var push := 0.0
		var lp := frame.to_local(player.global_position)
		if absf(lp.x) < float(d["hw"]) + 0.3 and absf(lp.z) < 0.95 and lp.y > -0.6 and lp.y < 2.6:
			push = -frame.global_basis.z.dot(player.velocity) * door_push_strength
		var ang: float = d["ang"]
		var vel: float = d["vel"]
		vel += (-door_swing_stiffness * float(d["stiff"]) * ang - door_swing_damping * vel + push) * dt
		ang += vel * dt
		if absf(ang) > 1.45:
			ang = signf(ang) * 1.45
			vel = -vel * 0.3
		d["ang"] = ang
		d["vel"] = vel
		(d["hinge"] as Node3D).rotation.y = float(d["k"]) * ang

# ================================================================= tumbleweed hazard

func _tumble_mesh(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var g := Geo.new()
	for i in 34:
		var ax := Vector3(rng.randfn(), rng.randfn(), rng.randfn())
		if ax.length_squared() < 0.0001:
			ax = Vector3.UP
		ax = ax.normalized()
		var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
		var v := ax.cross(u)
		var a0 := rng.randf() * TAU
		var span := rng.randf_range(2.2, 5.2)
		var pts := PackedVector3Array()
		for k in 9:
			var a := a0 + span * float(k) / 8.0
			pts.append((u * cos(a) + v * sin(a)) * (1.0 - rng.randf() * 0.16) + ax * rng.randf_range(-0.07, 0.07))
		g.sweep("twig", pts, rng.randf_range(0.012, 0.022), 3)
		var sp := pts[rng.randi_range(1, 7)]
		g.tube("twig", sp, sp * rng.randf_range(0.55, 0.8) + ax * rng.randf_range(-0.25, 0.25), 0.012, 0.004, 3, false)
	return g.mesh("twig")

func _spawn_tumbleweed() -> void:
	var alive_now: Array = []
	for t in _tumbles:
		if is_instance_valid(t):
			alive_now.append(t)
	_tumbles = alive_now
	if _tumbles.size() >= tumbleweed_max_alive or _tumble_meshes.is_empty():
		return
	var hx := cowboy_street_half_width + 0.4
	var z_lo := EXIT_WALL_Z + 4.0
	var z_hi := ZA - 2.5
	var ang := randf() * TAU
	var p := player.global_position + Vector3(cos(ang), 0.0, sin(ang)) * randf_range(tumbleweed_spawn_min, maxf(tumbleweed_spawn_max, tumbleweed_spawn_min))
	p.x = clampf(p.x, -hx, hx)
	p.z = clampf(p.z, z_lo, z_hi)
	p.y = tumbleweed_radius
	var dir := randf() * TAU # rolls off in a random direction
	var tw := Tumbleweed.new()
	tw.name = "Tumbleweed"
	tw.vel = Vector3(cos(dir), 0.0, sin(dir)) * randf_range(tumbleweed_speed_min, maxf(tumbleweed_speed_max, tumbleweed_speed_min))
	tw.radius = tumbleweed_radius
	tw.contact_damage = tumbleweed_damage
	tw.life = tumbleweed_lifetime
	tw.half_x = hx
	tw.z_lo = z_lo
	tw.z_hi = z_hi
	var mi := MeshInstance3D.new()
	mi.mesh = _tumble_meshes[randi() % _tumble_meshes.size()]
	mi.material_override = _mats["twig"]
	mi.scale = Vector3.ONE * tumbleweed_radius
	tw.add_child(mi)
	tw.ball = mi
	tw.position = p
	add_child(tw)
	_tumbles.append(tw)

func _update_tumbleweeds(delta: float) -> void:
	_tumble_t -= delta
	if _tumble_t <= 0.0:
		_tumble_t += maxf(tumbleweed_interval, 0.2)
		_spawn_tumbleweed()
	var pp := player.global_position
	for t in _tumbles:
		if not is_instance_valid(t):
			continue
		var tw := t as Tumbleweed
		if tw.spent:
			continue
		var off := pp - tw.global_position
		if Vector2(off.x, off.z).length() < tw.radius + 0.45 and off.y > -1.9 and off.y < tw.radius + 0.4:
			tw.spent = true # one hit each; a dodge roll through it takes no damage
			_on_enemy_hit_player(tw)

# ================================================================= back-of-saloon Six-Shooter strongbox

func _build_chest(pos: Vector3, yaw: float) -> void:
	_chest = _node("SaloonChest")
	_chest.position = pos
	_chest.rotation.y = yaw
	var g := Geo.new()
	g.box("chest", Vector3(0.0, 0.1, 0.0), Vector3(1.5, 0.06, 0.9))
	for e: float in [-1.0, 1.0]:
		g.box("chest", Vector3(0.0, 0.4, e * 0.42), Vector3(1.5, 0.6, 0.06))
		g.box("chest", Vector3(e * 0.72, 0.4, 0.0), Vector3(0.06, 0.6, 0.78))
		for x: float in [-0.5, 0.0, 0.5]:
			g.box("iron", Vector3(x, 0.4, e * 0.455), Vector3(0.1, 0.62, 0.014))
			for y: float in [0.16, 0.4, 0.64]:
				g.tube("brass", Vector3(x, y, e * 0.46), Vector3(x, y, e * 0.475), 0.016, -1.0, 6)
		for z: float in [-0.36, 0.36]:
			g.box("iron", Vector3(e * 0.755, 0.4, z), Vector3(0.014, 0.62, 0.1))
			g.box("timber", Vector3(e * 0.62, 0.035, z), Vector3(0.2, 0.07, 0.16))
		g.sweep("iron", PackedVector3Array([Vector3(e * 0.76, 0.5, -0.16), Vector3(e * 0.86, 0.44, -0.16), Vector3(e * 0.86, 0.44, 0.16), Vector3(e * 0.76, 0.5, 0.16)]), 0.016, 5)
	g.box("brass", Vector3(0.0, 0.56, 0.465), Vector3(0.18, 0.22, 0.03))
	g.box("ebony", Vector3(0.0, 0.53, 0.482), Vector3(0.03, 0.07, 0.006))
	g.box("cyan", Vector3(0.0, 0.14, 0.0), Vector3(1.36, 0.01, 0.76))
	g.commit(_chest, _mats, true)
	_chest_lid = Node3D.new()
	_chest_lid.position = Vector3(0.0, 0.7, -0.45)
	_chest.add_child(_chest_lid)
	var gl := Geo.new()
	var arc := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.9, 0.0)])
	var band := PackedVector3Array()
	for i in 9:
		var a := PI * float(i) / 8.0
		if i > 0 and i < 8:
			arc.append(Vector2(0.45 + 0.45 * cos(a), 0.3 * sin(a)))
		band.append(Vector3(0.0, 0.315 * sin(a), 0.45 + 0.465 * cos(a)))
	gl.prism("chest", arc, 1.5, Transform3D(Basis(Vector3(0.0, 0.0, 1.0), Vector3.UP, Vector3.RIGHT), Vector3.ZERO))
	for x: float in [-0.5, 0.0, 0.5]:
		var pts := PackedVector3Array()
		for bp in band:
			pts.append(bp + Vector3(x, 0.0, 0.0))
		gl.sweep("iron", pts, 0.03, 4)
	gl.box("brass", Vector3(0.0, 0.03, 0.915), Vector3(0.14, 0.14, 0.03))
	gl.commit(_chest_lid, _mats, true)
	_chest_gun = WeaponModels.build("six_shooter", Color(0.25, 0.95, 1.0), Color(0.6, 0.95, 1.0), 2.4)
	if _chest_gun != null:
		CowboyScript.merge_parts(_chest_gun, _chest_gun.get_node_or_null("Cylinder") as Node3D)
		_chest_gun.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5).scaled(Vector3.ONE * 1.3), Vector3(0.15, 0.22, 0.12))
		_chest.add_child(_chest_gun)
	var t := _chest.transform
	_solid_basis(t * Vector3(0.0, 0.45, 0.0), Vector3(1.5, 0.9, 0.9), t.basis)
	_lamp(pos + Vector3(0.0, 1.5, 0.0) + t.basis.z * 0.8, 1.2, 5.0, Color(0.25, 0.95, 1.0))

## Uncommon / Rare / Epic / Legendary (tiers 1-4) at the exported odds.
func _roll_chest_tier() -> int:
	var odds := [maxf(chest_odds_uncommon, 0.0), maxf(chest_odds_rare, 0.0), maxf(chest_odds_epic, 0.0), maxf(chest_odds_legend, 0.0)]
	var total := 0.0
	for v: float in odds:
		total += v
	if total <= 0.0:
		return 1
	var r := randf() * total
	for i in 4:
		r -= float(odds[i])
		if r < 0.0:
			return i + 1
	return 4

func _open_chest() -> void:
	_chest_open = true
	if _chest_prompt:
		_chest_prompt = false
		_set_key_prompt("")
	var tier := _roll_chest_tier()
	var item: Dictionary = WeaponDrops.make_item("six_shooter")
	if not item.is_empty():
		var weights := PackedInt32Array([0, 0, 0, 0, 0])
		weights[tier] = 1
		var shop := get_node_or_null("/root/ShopManager")
		if shop != null and shop.has_method("roll_allowed_rarity"):
			shop.call("roll_allowed_rarity", item, tier, weights)
		if int(item.get("rarity", -1)) != tier:
			item["rarity"] = tier
			WeaponDrops.refit_element(item)
		WeaponDrops.refill_item_ammo(item) # full cylinder and full reserve
	var tw := create_tween()
	tw.tween_property(_chest_lid, "rotation:x", -1.9, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_drop_chest_item.bind(item))

func _drop_chest_item(item: Dictionary) -> void:
	if _chest_gun != null and is_instance_valid(_chest_gun):
		_chest_gun.queue_free()
		_chest_gun = null
	if item.is_empty() or _chest == null:
		return
	ItemPickupScript.spawn(self, _chest.global_position + Vector3(0.0, 0.9, 0.0) + _chest.global_basis.z * 0.9, item)

func _update_chest() -> void:
	if _chest == null or _chest_open:
		return
	var near := player.global_position.distance_to(_chest.global_position + Vector3(0.0, 0.5, 0.0)) <= chest_interact_range
	if near != _chest_prompt:
		_chest_prompt = near
		_set_key_prompt("E // OPEN STRONGBOX" if near else "")
	var e_down := Input.is_key_pressed(KEY_E)
	if near and e_down and not _e_was_down:
		_open_chest()
	_e_was_down = e_down

# ================================================================= Graphics Pass (visual only)

func _graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c):
		return
	var env: Environment = null
	var sun: DirectionalLight3D = null
	for ch in get_children():
		if ch is WorldEnvironment and (ch as WorldEnvironment).environment != null:
			env = (ch as WorldEnvironment).environment
		elif ch is DirectionalLight3D:
			sun = ch as DirectionalLight3D
	if env != null:
		if GKit.SDK.forward_plus() and int(c["graphics_quality_tier"]) >= 2:
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = gp_haze_density
			env.volumetric_fog_albedo = Color(1.0, 0.84, 0.62)
			env.volumetric_fog_emission = Color(0.9, 0.55, 0.25)
			env.volumetric_fog_emission_energy = 0.02
			env.volumetric_fog_length = 50.0
			env.volumetric_fog_anisotropy = 0.55
		GKit.apply_world(self, c, env, sun, {"brightness": 1.0, "contrast": 1.1, "saturation": 1.08,
			"shadow": Color(0.9, 0.88, 1.0), "high": Color(1.08, 0.96, 0.82), "fog_mul": 1.0, "god_ray": 1.6, "glow_cap": 6.0})
	GKit.cap_shadowed_lights(c, self)
	_gp_materials(c)
	_gp_scatter(c)
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPDust", "amount": 220, "extents": Vector3(10, 3.5, 10), "size": 0.06,
			"lifetime": 9.0, "color": Color(1.0, 0.82, 0.55, 0.3), "velocity": Vector3(0.1, 0.012, -0.05), "turbulence": 0.7, "range": 45.0})
	for e in enemies:
		if is_instance_valid(e):
			var nm := String(e.name)
			if nm.begins_with("RoboticCowboy"):
				GKit.apply_enemy_look(e, c, "enemy_cyber", Color(0.5, 0.85, 1.0), {"kind": "sparks", "color": Color(1.0, 0.7, 0.3), "amount": 0.5, "height": 1.4})
			else:
				GKit.apply_enemy_look(e, c, "npc_skin", Color(1.0, 0.8, 0.55), {"kind": "steam", "color": Color(0.9, 0.85, 0.8), "amount": 0.3, "height": 1.2})

## Upgrades the flat StandardMaterial3Ds in _mats to noise PBR by class (the wood / metal shader materials already are procedural).
func _gp_materials(c: Dictionary) -> void:
	var k := GKit.make_sdk(self, c)
	var classes := {
		"walnut": ["wood", {}], "oak": ["wood", {}], "barrel": ["wood", {"bump": 2.2}], "crate_d": ["wood", {}], "door": ["wood", {}],
		"chest": ["wood", {}], "straw": ["foliage", {"sss": 0.2}], "twig": ["wood", {"bump": 2.6}],
		"iron": ["rust_metal", {"chip": 0.35}], "pipe": ["rust_metal", {}], "copper": ["painted_metal", {"chip": 0.15, "rough": 0.38}],
		"brass": ["painted_metal", {"chip": 0.1, "rough": 0.3}], "gold": ["painted_metal", {"chip": 0.05, "rough": 0.28}],
		"felt": ["enemy_cloth", {"bump": 1.2}], "canvas": ["enemy_cloth", {}], "cloth_r": ["enemy_cloth", {}], "cloth_b": ["enemy_cloth", {}],
		"rope": ["enemy_cloth", {"bump": 1.8}], "leather": ["enemy_cloth", {"rough": 0.6}], "cable": ["enemy_cloth", {"rough": 0.7}],
		"ivory": ["stone", {"bump": 0.4, "rough": 0.4}], "paper": ["enemy_cloth", {"bump": 0.5}],
	}
	for key: String in classes:
		var m = _mats.get(key)
		if m is StandardMaterial3D and not (m as StandardMaterial3D).has_meta("sdk_done"):
			GKit._pbr_apply(k, m, str(classes[key][0]), classes[key][1])

## Pebbles and dry tufts on the dusty street (real floor, MultiMesh, wind sway); kept low so tumbleweeds and footing read as before.
func _gp_scatter(c: Dictionary) -> void:
	var area := Rect2(-11.0, EXIT_PORTAL_Z + 6.0, 22.0, ZA - EXIT_PORTAL_Z - 10.0)
	var pebble_mat := _m(Color(0.5, 0.4, 0.3), 0.93, 0.0)
	GKit._pbr_apply(GKit.make_sdk(self, c), pebble_mat, "stone", {"bump": 2.0})
	for v in 3:
		GKit.scatter(world_root, c, GKit.blob_mesh(procedural_seed + v, 0.08, 0.4, 0.55), pebble_mat, area, 260, procedural_seed + 10 + v, 3.0, 8.0,
			Vector2(0.5, 1.7), Callable(), true, 0.2)
	var tuft_mat := GKit.sway_material(c, Color(0.42, 0.33, 0.16), Color(0.78, 0.66, 0.35), 0.8)
	var edge_only := func(p: Vector3) -> bool:
		return absf(p.x) > 7.0
	GKit.scatter(world_root, c, GKit.grass_mesh(procedural_seed + 50, 9, 0.45, 0.045), tuft_mat, area, 160, procedural_seed + 70, 3.0, 8.0,
		Vector2(0.7, 1.3), edge_only, false, 0.12)
