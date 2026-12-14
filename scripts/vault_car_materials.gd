extends RefCounted
## Vault / Treasure Car (treasure_car_1) materials. Riveted plate steel and brass (vault_metal.gdshader over the pirate
## iron/brass PBR maps + lost-city grime), diamond tread plate, glowing cyan/gold strips, console screens, holo panels.
## Built once per car load and shared (call VaultMaterials.new() then use the fields).

const SH_DIR := "res://assets/vault_car/shaders/"
const IRON_A := "res://assets/pirate/tex/iron_a.png"
const IRON_N := "res://assets/pirate/tex/iron_n.png"
const BRASS_A := "res://assets/pirate/tex/brass_a.png"
const BRASS_N := "res://assets/pirate/tex/brass_n.png"
const GRIME := "res://assets/lost_city/tex/grime.png"

const CYAN := Color(0.3, 0.92, 1.0)
const GOLD := Color(1.0, 0.72, 0.25)
const WARM := Color(1.0, 0.78, 0.45)

var metal_shader: Shader
var tread_shader: Shader
var glow_shader: Shader
var screen_shader: Shader
var holo_shader: Shader

## Hull: grey painted plate (walls, ceiling shell via UVs, floor).
var wall: ShaderMaterial
var wall_dark: ShaderMaterial
var ceiling: ShaderMaterial
var floor_plate: ShaderMaterial
## Structure: brass pilasters, ribs, railings, trims.
var brass: ShaderMaterial
var brass_plain: ShaderMaterial
## Gunmetal for trusses, gates, turrets, consoles.
var gunmetal: ShaderMaterial
var steel_plain: ShaderMaterial
## Safe-deposit doors (no seams, light rivet-free plate).
var deposit: ShaderMaterial
var tread: ShaderMaterial
## Moving parts (object-space projection so the texture rides along).
var door_steel: ShaderMaterial
var door_brass: ShaderMaterial
var locker_body: ShaderMaterial
var locker_door: ShaderMaterial
var locker_brass: ShaderMaterial

var glow_cyan: ShaderMaterial
var glow_cyan_flow_x: ShaderMaterial
var glow_gold: ShaderMaterial
var glow_warm: ShaderMaterial
var glow_red: ShaderMaterial
var glow_green: ShaderMaterial
var lantern_glass: StandardMaterial3D
var bar_black: StandardMaterial3D
var recess: StandardMaterial3D
var rubber: StandardMaterial3D

func _init() -> void:
	metal_shader = load(SH_DIR + "vault_metal.gdshader")
	tread_shader = load(SH_DIR + "vault_tread.gdshader")
	glow_shader = load(SH_DIR + "vault_glow.gdshader")
	screen_shader = load(SH_DIR + "vault_screen.gdshader")
	holo_shader = load(SH_DIR + "vault_holo_panel.gdshader")
	var iron_a := _tex(IRON_A)
	var iron_n := _tex(IRON_N)
	var brass_a := _tex(BRASS_A)
	var brass_n := _tex(BRASS_N)
	var grime := _tex(GRIME)
	wall = _metal(iron_a, iron_n, grime, Color(0.5, 0.53, 0.57), 0.2, 0.6, 0.5, Vector2(1.25, 1.25), true)
	wall_dark = _metal(iron_a, iron_n, grime, Color(0.3, 0.32, 0.35), 0.2, 0.65, 0.5, Vector2(1.0, 0.8), true)
	ceiling = _metal(iron_a, iron_n, grime, Color(0.46, 0.48, 0.5), 0.2, 0.6, 0.55, Vector2(1.6, 1.5), true)
	ceiling.set_shader_parameter("projection", 2)
	ceiling.set_shader_parameter("rivet_spacing", 0.2)
	floor_plate = _metal(iron_a, iron_n, grime, Color(0.4, 0.42, 0.45), 0.18, 0.62, 0.5, Vector2(2.0, 2.0), false)
	floor_plate.set_shader_parameter("grime_amount", 0.7)
	brass = _metal(brass_a, brass_n, grime, Color(0.74, 0.6, 0.38), 0.3, 0.85, 0.36, Vector2(0.0, 0.0), false)
	brass.set_shader_parameter("tex_scale", 0.6)
	brass_plain = _metal(brass_a, brass_n, grime, Color(0.82, 0.67, 0.4), 0.25, 0.9, 0.3, Vector2(0.0, 0.0), false)
	brass_plain.set_shader_parameter("grime_amount", 0.25)
	gunmetal = _metal(iron_a, iron_n, grime, Color(0.26, 0.28, 0.31), 0.25, 0.75, 0.42, Vector2(0.9, 0.9), true)
	gunmetal.set_shader_parameter("rivet_spacing", 0.12)
	gunmetal.set_shader_parameter("rivet_radius", 0.016)
	steel_plain = _metal(iron_a, iron_n, grime, Color(0.45, 0.47, 0.5), 0.15, 0.7, 0.42, Vector2(0.0, 0.0), false)
	deposit = _metal(iron_a, iron_n, grime, Color(0.5, 0.52, 0.55), 0.12, 0.7, 0.4, Vector2(0.0, 0.0), false)
	deposit.set_shader_parameter("grime_amount", 0.35)
	deposit.set_shader_parameter("normal_strength", 0.12)
	deposit.set_shader_parameter("tex_scale", 1.1)
	tread = ShaderMaterial.new()
	tread.shader = tread_shader
	tread.set_shader_parameter("grime", grime)
	tread.set_shader_parameter("tex_n", iron_n)
	door_steel = _metal(iron_a, iron_n, grime, Color(0.52, 0.54, 0.57), 0.2, 0.7, 0.42, Vector2(1.1, 1.1), true)
	door_steel.set_shader_parameter("projection", 1)
	door_brass = _metal(brass_a, brass_n, grime, Color(0.82, 0.66, 0.38), 0.3, 0.9, 0.3, Vector2(0.0, 0.0), false)
	door_brass.set_shader_parameter("projection", 1)
	door_brass.set_shader_parameter("tex_scale", 0.8)
	locker_body = _metal(iron_a, iron_n, grime, Color(0.24, 0.27, 0.3), 0.2, 0.75, 0.42, Vector2(0.0, 0.0), false)
	locker_door = _metal(iron_a, iron_n, grime, Color(0.38, 0.41, 0.45), 0.2, 0.75, 0.38, Vector2(0.62, 0.8), true)
	locker_door.set_shader_parameter("projection", 1)
	locker_door.set_shader_parameter("rivet_spacing", 0.1)
	locker_door.set_shader_parameter("rivet_radius", 0.011)
	locker_door.set_shader_parameter("rivet_inset", 0.035)
	locker_door.set_shader_parameter("panel_offset", Vector2(0.31, 0.4))
	locker_brass = _metal(brass_a, brass_n, grime, Color(0.86, 0.68, 0.38), 0.25, 0.92, 0.28, Vector2(0.0, 0.0), false)
	locker_brass.set_shader_parameter("projection", 1)
	locker_brass.set_shader_parameter("grime_amount", 0.2)
	glow_cyan = glow(CYAN, 2.4, 1.2, 0.4)
	glow_cyan_flow_x = glow(CYAN, 2.4, 1.2, 0.4)
	glow_cyan_flow_x.set_shader_parameter("flow_axis", Vector3(1.0, 0.0, 0.0))
	glow_gold = glow(GOLD, 1.7, 0.0, 0.0)
	glow_warm = glow(WARM, 2.6, 0.0, 0.0)
	glow_red = glow(Color(1.0, 0.12, 0.08), 2.6, 0.0, 0.0)
	glow_green = glow(Color(0.25, 1.0, 0.35), 2.4, 0.0, 0.0)
	lantern_glass = StandardMaterial3D.new()
	lantern_glass.albedo_color = Color(1.0, 0.86, 0.6)
	lantern_glass.emission_enabled = true
	lantern_glass.emission = Color(1.0, 0.72, 0.38)
	lantern_glass.emission_energy_multiplier = 3.2
	lantern_glass.roughness = 0.15
	bar_black = StandardMaterial3D.new()
	bar_black.albedo_color = Color(0.07, 0.075, 0.08)
	bar_black.metallic = 0.8
	bar_black.roughness = 0.35
	recess = StandardMaterial3D.new()
	recess.albedo_color = Color(0.03, 0.035, 0.04)
	recess.roughness = 0.9
	rubber = StandardMaterial3D.new()
	rubber.albedo_color = Color(0.05, 0.05, 0.055)
	rubber.roughness = 0.85

func _tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null

func _metal(a: Texture2D, n: Texture2D, g: Texture2D, tint: Color, tex_mix: float, metal: float, rough: float, panel: Vector2, rivets: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = metal_shader
	m.set_shader_parameter("tex_a", a)
	m.set_shader_parameter("tex_n", n)
	m.set_shader_parameter("grime", g)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("tex_mix", tex_mix)
	m.set_shader_parameter("metal", metal)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("panel", panel)
	m.set_shader_parameter("rivets", 1.0 if rivets else 0.0)
	return m

func glow(col: Color, energy: float, flow_speed: float, flow_amount: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = glow_shader
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("flow_speed", flow_speed)
	m.set_shader_parameter("flow_amount", flow_amount)
	return m

func screen(seed: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = screen_shader
	m.set_shader_parameter("seed", seed)
	return m

func holo(size: Vector2) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = holo_shader
	m.set_shader_parameter("size", size)
	m.render_priority = 0
	return m
