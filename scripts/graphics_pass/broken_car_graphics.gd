extends Node
## Graphics Pass for the Broken Car (broken_car_1, Abominable Snowman). VISUAL ONLY: no gameplay value, collision, AI or timing is touched.
## Added by one line at the end of broken_car_1._post_build(). Uses scripts/graphics_kit/graphics_kit.gd.
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")

@export_group("Graphics Pass")
@export var graphics_pass_enabled: bool = true
@export_range(0, 3) var graphics_quality_tier: int = 2
@export var enemy_pbr_enabled: bool = true
@export var enemy_rim_strength: float = 0.45
@export var enemy_sss_strength: float = 0.3
@export var enemy_emissive_scale: float = 1.3
@export var enemy_particle_amount: float = 0.5
@export var procedural_detail_density: float = 1.0
@export var procedural_seed: int = 1337
@export var foliage_density: float = 1.0
@export var foliage_fade_distance: float = 45.0
@export var volumetric_fog_scale: float = 1.0
@export var god_ray_strength: float = 0.8
@export var emissive_fake_light_strength: float = 0.5
@export var particle_quality: int = 2
@export var ambient_particle_amount: float = 1.0
@export var bloom_cap_on_telegraphs: float = 0.4
@export var color_grade_strength: float = 0.7
@export var ice_clump_count: int = 260
@export var rim_color: Color = Color(0.55, 0.78, 1.0)

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var car := get_parent()
	for i in 3:
		await get_tree().process_frame
	if car == null or not is_instance_valid(car):
		return
	var c := GKit.cfg(self)
	if not GKit.enabled(c):
		return
	# World: cold storm grade, bloom only on emissives, thin light shafts from the breach sun.
	var env: Environment = null
	for we in car.find_children("*", "WorldEnvironment", false, false):
		env = (we as WorldEnvironment).environment
	var sun: DirectionalLight3D = null
	for l in car.find_children("*", "DirectionalLight3D", false, false):
		sun = l
	GKit.apply_world(car, c, env, sun, {
		"brightness": 0.95, "contrast": 1.14, "saturation": 1.0,
		"shadow": Color(0.88, 0.96, 1.08), "high": Color(0.97, 1.0, 1.03),
		"fog_mul": 1.0, "god_ray": 1.6, "glow_cap": 6.0,
	})
	var wr = car.get("world_root")
	if wr != null:
		GKit.dress_meshes(car, c, wr, PackedStringArray(["Outside", "Snow", "GP", "Paint", "Snow"]), 80)
		_scatter_ice(car, wr, c)
	GKit.cap_shadowed_lights(c, car)
	_particles(car, c)
	_enemies(car, c)

func _scatter_ice(car: Node, wr: Node3D, c: Dictionary) -> void:
	var cm: Dictionary = {}
	var scr: Script = car.get_script()
	while scr != null: # corridor constants live in car_base.gd
		var m := scr.get_script_constant_map()
		for key in m:
			if not cm.has(key):
				cm[key] = m[key]
		scr = scr.get_base_script()
	var hw: float = float(cm.get("CORRIDOR_HALF_WIDTH", 11.0)) - 1.2
	var z0: float = float(cm.get("EXIT_Z", -90.0)) + 5.0
	var z1: float = float(cm.get("Z_MAX", 20.0)) - 1.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.82, 0.9, 0.98)
	mat.roughness = 0.35
	mat.metallic_specular = 0.7
	mat.rim_enabled = true
	mat.rim = 0.4
	mat.rim_tint = 0.6
	var k := GKit.make_sdk(car, c)
	k.apply_pbr_detail(mat, "grandstand_concrete", {"freq": 0.18, "type": "cellular", "bump": 1.5, "rough": 0.35, "rvar": 0.5})
	for kind in 2:
		var mesh := GKit.blob_mesh(procedural_seed + kind * 17, 0.28 + 0.12 * kind, 0.5, 0.55 + 0.2 * kind)
		GKit.scatter(wr, c, mesh, mat, Rect2(-hw, z0, hw * 2.0, z1 - z0), ice_clump_count / 2, procedural_seed + kind, 6.0, 12.0, Vector2(0.5, 1.4), Callable(), true, 0.2)

func _particles(car: Node, c: Dictionary) -> void:
	var pl = car.get("player")
	if pl == null or not (pl is Node3D):
		return
	GKit.ambient_particles(pl, c, {"name": "GPIceGlints", "amount": 90, "extents": Vector3(9, 3, 9), "size": 0.035, "lifetime": 6.0,
		"color": Color(0.8, 0.92, 1.0, 0.35), "additive": true, "velocity": Vector3(0.25, -0.05, 0.1), "turbulence": 0.5, "range": 28.0})

func _enemies(car: Node, c: Dictionary) -> void:
	for e in car.get("enemies"):
		if not is_instance_valid(e) or not (e is Node3D):
			continue
		var n := String(e.name)
		if n.contains("drone"):
			GKit.apply_enemy_look(e, c, "enemy_cyber", rim_color, {"kind": "sparks", "color": Color(0.7, 0.9, 1.0)})
		else:
			GKit.apply_enemy_look(e, c, "enemy_flesh", rim_color, {"kind": "steam", "color": Color(0.8, 0.9, 1.0)})
	var boss = car.get("boss")
	if boss != null and is_instance_valid(boss):
		await get_tree().process_frame
		if boss.find_children("*", "MeshInstance3D", true, false).is_empty():
			if boss.has_signal("landed"):
				await boss.landed
		if is_instance_valid(boss):
			GKit.apply_enemy_look(boss, c, "enemy_bark", rim_color, {"kind": "steam", "color": Color(0.85, 0.93, 1.0)})
